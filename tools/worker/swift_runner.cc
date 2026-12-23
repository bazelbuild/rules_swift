// Copyright 2019 The Bazel Authors. All rights reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//    http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

#include "tools/worker/swift_runner.h"

#include <fcntl.h>
#include <unistd.h>

#include <cerrno>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <memory>
#include <optional>
#include <ostream>
#include <sstream>
#include <string>
#include <system_error>
#include <utility>
#include <vector>

#include "absl/base/nullability.h"
#include "absl/container/btree_set.h"
#include "absl/container/flat_hash_map.h"
#include "absl/container/flat_hash_set.h"
#include "absl/status/status.h"
#include "absl/status/statusor.h"
#include "absl/strings/match.h"
#include "absl/strings/str_cat.h"
#include "absl/strings/str_replace.h"
#include "absl/strings/str_split.h"
#include "absl/strings/string_view.h"
#include "absl/strings/strip.h"
#include "absl/strings/substitute.h"
#include "tools/common/color.h"
#include "tools/common/file_system.h"
#include "tools/common/path_utils.h"
#include "tools/common/process.h"
#include "tools/common/target_triple.h"
#include "tools/common/temp_file.h"
#include "third_party/json/src/json.hpp"
#include "re2/re2.h"

namespace bazel_rules_swift {

namespace {

// Fallback `TMPDIR` relative to the execution root when
// `-Xwrapped-swift=-macro-expansion-dir=` is omitted. Placed under the writable
// output tree rather than top-level `_tmp` so it does not collide with
// read-only source-tree symlinks, test temp roots, or a read-only sandbox
// execroot, while keeping a fixed path under `${CWD}` for `-file-prefix-map`.
constexpr char kFallbackTmpDir[] = "bazel-out/_swift_worker_tmp";
constexpr char kEphemeralModuleCacheDir[] =
    "bazel-out/_swift_worker_module_cache";

// Computes a deterministic 64-bit FNV-1a hex digest of the raw incoming
// command-line arguments so each action receives a unique, reproducible
// ephemeral module cache directory.
std::string HashRawArgs(const std::vector<std::string>& args) {
  constexpr uint64_t kFnvOffsetBasis = 14695981039346656037ULL;
  constexpr uint64_t kFnvPrime = 1099511628211ULL;
  uint64_t hash = kFnvOffsetBasis;
  for (const std::string& arg : args) {
    for (unsigned char ch : arg) {
      hash ^= ch;
      hash *= kFnvPrime;
    }
    hash ^= 0xff;
    hash *= kFnvPrime;
  }
  return absl::StrCat(absl::Hex(hash, absl::kZeroPad16));
}

// Creates a temporary file and writes the given arguments to it, one per line.
static std::unique_ptr<TempFile> WriteResponseFile(
    const std::vector<std::string>& args) {
  std::unique_ptr<TempFile> response_file =
      TempFile::Create("swiftc_params.XXXXXX");
  std::ofstream response_file_stream(std::string(response_file->GetPath()));

  for (absl::string_view arg : args) {
    // When Clang/Swift write out a response file to communicate from driver to
    // frontend, they just quote every argument to be safe; we duplicate that
    // instead of trying to be "smarter" and only quoting when necessary.
    response_file_stream << '"';
    for (char ch : arg) {
      if (ch == '"' || ch == '\\') {
        response_file_stream << '\\';
      }
      response_file_stream << ch;
    }
    response_file_stream << "\"\n";
  }

  response_file_stream.close();
  return response_file;
}

// Creates a temporary file and writes the given command line string to it
// without any additional processing.
static std::unique_ptr<TempFile> WriteDirectResponseFile(
    absl::string_view args) {
  std::unique_ptr<TempFile> response_file =
      TempFile::Create("swiftc_params.XXXXXX");
  std::ofstream response_file_stream(std::string(response_file->GetPath()));
  response_file_stream << args;
  response_file_stream.close();
  return response_file;
}

// Consumes and returns a single argument from the given command line (skipping
// any leading whitespace and also handling quoted/escaped arguments), advancing
// the view to the end of the argument in a similar fashion to
// `absl::ConsumePrefix()`.
static std::optional<std::string> ConsumeArg(
    absl::string_view* absl_nonnull line) {
  size_t whitespace_count = 0;
  size_t length = line->size();
  while (whitespace_count < length && (*line)[whitespace_count] == ' ') {
    whitespace_count++;
  }
  if (whitespace_count > 0) {
    line->remove_prefix(whitespace_count);
  }

  if (line->empty()) {
    return std::nullopt;
  }

  std::string result;
  length = line->size();
  size_t i = 0;
  for (i = 0; i < length; ++i) {
    char ch = (*line)[i];

    if (ch == ' ') {
      break;
    }

    // If it's a backslash, consume it and append the character that follows.
    if (ch == '\\' && i + 1 < length) {
      ++i;
      result.push_back((*line)[i]);
      continue;
    }

    // If it's a quote, process everything up to the matching quote, unescaping
    // backslashed characters as needed.
    if (ch == '"' || ch == '\'') {
      char quote = ch;
      ++i;
      while (i != length && (*line)[i] != quote) {
        if ((*line)[i] == '\\' && i + 1 < length) {
          ++i;
        }
        result.push_back((*line)[i]);
        ++i;
      }
      if (i == length) {
        break;
      }
      continue;
    }

    // It's a regular character.
    result.push_back(ch);
  }

  line->remove_prefix(i);
  return result;
}

// Unescape and unquote an argument read from a line of a response file.
static std::string Unescape(absl::string_view arg) {
  return ConsumeArg(&arg).value_or("");
}

// Reads the list of module names that are direct dependencies of the code being
// compiled.
absl::btree_set<std::string> ReadDepsModules(absl::string_view path) {
  absl::btree_set<std::string> deps_modules;
  std::ifstream deps_file_stream(std::string(path.data(), path.size()));
  std::string line;
  while (std::getline(deps_file_stream, line)) {
    deps_modules.insert(std::string(line));
  }
  return deps_modules;
}

#if __APPLE__
// Returns true if the given argument list starts with an invocation of `xcrun`.
bool StartsWithXcrun(const std::vector<std::string>& args) {
  return !args.empty() && Basename(args[0]) == "xcrun";
}
#endif

// Spawns an executable, constructing the command line by writing `args` to a
// response file and concatenating that after `tool_args` (which are passed
// outside the response file).
int SpawnJob(const std::vector<std::string>& tool_args,
             const std::vector<std::string>& args,
             const absl::flat_hash_map<std::string, std::string>* env,
             std::ostream& stdout_stream, std::ostream& stderr_stream) {
  std::unique_ptr<TempFile> response_file = WriteResponseFile(args);

  std::vector<std::string> spawn_args(tool_args);
  spawn_args.push_back(absl::StrCat("@", response_file->GetPath()));
  return RunSubProcess(spawn_args, env, stdout_stream, stderr_stream);
}

// Logs an internal error message that occurred during compilation planning and
// provides users with a workaround.
void LogCompilePlanError(std::ostream& stderr_stream,
                         absl::string_view message) {
  WithColor(stderr_stream, Color::kBoldRed) << "Internal planning error: ";
  WithColor(stderr_stream, Color::kBold) << message << std::endl;
  WithColor(stderr_stream, Color::kBold)
      << "You can work around this bug by adding `features = "
         "[\"-swift.compile_in_parallel\"] to the affected target until the "
         "bug is fixed."
      << std::endl;
}

// Executes the module-wide jobs in a compilation plan.
int SpawnCompileModuleStep(
    const CompilationPlan& plan, CompileStep compile_step,
    const absl::flat_hash_map<std::string, std::string>* env,
    std::ostream& stdout_stream, std::ostream& stderr_stream) {
  // If we're trying to execute a SwiftCompileModule step but there aren't any
  // module jobs, then there was a bug in the planning phase.
  if (plan.ModuleJobs().empty()) {
    LogCompilePlanError(stderr_stream,
                        "Attempting to execute a SwiftCompileModule step but "
                        "there are no module-wide jobs.");
    return 1;
  }

  // Run module jobs sequentially, in case later ones have dependencies on the
  // outputs of earlier ones.
  for (absl::string_view job : plan.ModuleJobs()) {
    std::pair<absl::string_view, absl::string_view> tool_and_args =
        absl::StrSplit(job, absl::MaxSplits(' ', 1));
    std::vector<std::string> step_args{std::string(tool_and_args.first)};

    // We can write the rest of the string out to a response file directly;
    // there is no need to split it into individual arguments (and in fact,
    // doing so would need to be quotation-aware, since the driver will quote
    // arguments that contain spaces).
    std::unique_ptr<TempFile> response_file =
        WriteDirectResponseFile(tool_and_args.second);
    step_args.push_back(absl::StrCat("@", response_file->GetPath()));
    int exit_code = RunSubProcess(step_args, env, stdout_stream, stderr_stream);
    if (exit_code != 0) {
      return exit_code;
    }
  }
  return 0;
}

// Executes the codegen jobs in a compilation plan.
int SpawnCompileCodegenStep(
    const CompilationPlan& plan, CompileStep compile_step,
    const absl::flat_hash_map<std::string, std::string>* env,
    std::ostream& stdout_stream, std::ostream& stderr_stream) {
  // Run codegen jobs in parallel, since they should be independent of each
  // other and they are slower so they benefit more from parallelism.
  std::vector<std::unique_ptr<AsyncProcess>> processes;
  std::vector<std::string> jobs = plan.CodegenJobsForOutputs(
      // Work around awkward legacy behavior in absl::StrSplit() that causes an
      // empty string to be split into a single empty string instead of an empty
      // array.
      compile_step.output.empty() ? std::vector<absl::string_view>()
                                  : absl::StrSplit(compile_step.output, ','));
  if (jobs.empty()) {
    LogCompilePlanError(
        stderr_stream,
        absl::Substitute("Could not find the frontend command for action $0 "
                         "for some requested output in $1.",
                         compile_step.action, compile_step.output));
    return 1;
  }
  for (absl::string_view job : jobs) {
    std::pair<absl::string_view, absl::string_view> tool_and_args =
        absl::StrSplit(job, absl::MaxSplits(' ', 1));
    std::vector<std::string> step_args{std::string(tool_and_args.first)};

    // We can write the rest of the string out to a response file directly;
    // there is no need to split it into individual arguments (and in fact,
    // doing so would need to be quotation-aware, since the driver will quote
    // arguments that contain spaces).
    std::unique_ptr<TempFile> response_file =
        WriteDirectResponseFile(absl::StrCat(tool_and_args.second));
    absl::StatusOr<std::unique_ptr<AsyncProcess>> process =
        AsyncProcess::Spawn(step_args, std::move(response_file), env);
    if (!process.ok()) {
      LogCompilePlanError(
          stderr_stream,
          absl::Substitute("Could not spawn subprocess: $0.",
                           process.status().ToString(
                               absl::StatusToStringMode::kWithEverything)));
      return 1;
    }
    processes.emplace_back(std::move(*process));
  }

  int any_failing_exit_code = 0;
  for (std::unique_ptr<AsyncProcess>& process : processes) {
    absl::StatusOr<AsyncProcess::Result> result = process->WaitForTermination();
    if (!result.ok()) {
      LogCompilePlanError(
          stderr_stream,
          absl::Substitute("Error waiting for subprocess: $0.",
                           result.status().ToString(
                               absl::StatusToStringMode::kWithEverything)));
      return 1;
    }
    stdout_stream << result->stdout;
    stderr_stream << result->stderr;
    if (result->exit_code != 0) {
      // Don't return early if the job failed; if we have multiple jobs in the
      // batch, we want the user to see possible diagnostics from all of them.
      any_failing_exit_code = result->exit_code;
    }
  }
  return any_failing_exit_code;
}

// Spawns a single step in a parallelized compilation by getting a list of
// frontend jobs that the driver would normally spawn and then running the one
// that emits the output file for the requested plan step.
int SpawnPlanStep(const std::vector<std::string>& tool_args,
                  const std::vector<std::string>& args,
                  const absl::flat_hash_map<std::string, std::string>* env,
                  CompileStep compile_step,
                  bool disable_skip_non_inlinable_function_bodies,
                  std::ostream& stdout_stream, std::ostream& stderr_stream) {
  // Add `-driver-print-jobs` to the command line, which will cause the driver
  // to print the command lines of the frontend jobs it would normally spawn and
  // then exit without running them.
  std::vector<std::string> print_jobs_args(args);
  print_jobs_args.push_back("-driver-print-jobs");
  // Ensure that the default TMPDIR is used by the driver for this job, not the
  // one used to write macro expansions (which may not be accessible when that
  // directory is not a declared output of the action in Bazel).
  absl::flat_hash_map<std::string, std::string> print_jobs_env(*env);
  print_jobs_env.erase("TMPDIR");
  std::ostringstream captured_stdout_stream;
  int exit_code = SpawnJob(tool_args, print_jobs_args, &print_jobs_env,
                           captured_stdout_stream, stderr_stream);
  if (exit_code != 0) {
    return exit_code;
  }

  CompilationPlan plan(captured_stdout_stream.str(),
                       disable_skip_non_inlinable_function_bodies);
  if (compile_step.action == "SwiftCompileModule") {
    return SpawnCompileModuleStep(plan, compile_step, env, stdout_stream,
                                  stderr_stream);
  }
  if (compile_step.action == "SwiftCompileCodegen") {
    return SpawnCompileCodegenStep(plan, compile_step, env, stdout_stream,
                                   stderr_stream);
  }

  LogCompilePlanError(
      stderr_stream,
      absl::Substitute("Unrecognized plan step $0 with output $1.",
                       compile_step.action, compile_step.output));
  return 1;
}

// Indicates which driver mode we are invoking as an additional invocation,
// which may require special handling of arguments.
enum class IncompatibleArgMode {
  kLayeringCheck,
  kJsonAst,
};

// Returns true if Embedded Swift is enabled in `args`, respecting the last
// `-enable-experimental-feature` or `-disable-experimental-feature` flag in the
// same way as the Swift frontend.
bool IsEmbeddedSwiftEnabled(const std::vector<std::string>& args) {
  bool is_embedded = false;
  for (size_t i = 0; i < args.size(); ++i) {
    if (args[i] != "-enable-experimental-feature" &&
        args[i] != "-disable-experimental-feature") {
      continue;
    }
    const bool enable = (args[i] == "-enable-experimental-feature");
    size_t value_index = i + 1;
    if (value_index < args.size() && args[value_index] == "-Xfrontend") {
      ++value_index;
    }
    if (value_index < args.size()) {
      absl::string_view feature = args[value_index];
      if (feature == "Embedded" || absl::StartsWith(feature, "Embedded:")) {
        is_embedded = enable;
      }
      i = value_index;
    }
  }
  return is_embedded;
}

// Returns a value indicating whether an argument on the Swift command line
// should be skipped because it is incompatible with specific driver modes that
// we invoke as additional invocations. The given iterator is also advanced if
// necessary past any additional flags (e.g., a path following a flag).
bool SkipIncompatibleArgs(IncompatibleArgMode mode, bool is_embedded,
                          std::vector<std::string>::iterator& it) {
  if (*it == "-emit-module" || *it == "-emit-module-interface" ||
      *it == "-emit-object" || *it == "-emit-objc-header" ||
      *it == "-emit-const-values" || *it == "-warnings-as-errors") {
    // Skip just this argument.
    return true;
  }
  if (*it == "-wmo" || *it == "-whole-module-optimization") {
    // Embedded Swift requires whole-module optimization during
    // `-emit-imported-modules` (layering check), whereas `-dump-ast` ignores
    // `-wmo` with a warning even when Embedded Swift is enabled.
    return !(mode == IncompatibleArgMode::kLayeringCheck && is_embedded);
  }
  if (*it == "-o" || *it == "-emit-module-path" ||
      *it == "-emit-module-interface-path" ||
      *it == "-emit-private-module-interface-path" ||
      *it == "-emit-package-module-interface-path" ||
      *it == "-emit-objc-header-path" || *it == "-emit-clang-header-path" ||
      *it == "-emit-const-values-path" || *it == "-num-threads") {
    // This flag has a value after it that we also need to skip.
    ++it;
    return true;
  }

  // Some flags we only want to skip when dumping the JSON AST. That invocation
  // adds `-suppress-warnings`, which the driver rejects when it is combined
  // with `-Werror <group>` or `-Wwarning <group>`.
  if (mode == IncompatibleArgMode::kJsonAst) {
    if (*it == "-Werror" || *it == "-Wwarning") {
      // This flag has a value after it that we also need to skip.
      ++it;
      return true;
    }
  }

  // Some flags we only want to skip when doing a layering check, but we still
  // need them for JSON AST dumps.
  if (mode == IncompatibleArgMode::kLayeringCheck) {
    if (*it == "-import-underlying-module") {
      // Skip just this argument. With `-import-underlying-module`,
      // `-emit-imported-modules` loads the underlying Clang module and reports
      // all of its header `#import`s as imported modules, which are already
      // layering-checked during C/Objective-C compilation.
      return true;
    }
    if (*it == "-output-file-map") {
      // This flag has a value after it that we also need to skip.
      ++it;
      return true;
    }
  }

  // Don't skip the flag.
  return false;
}

// Modules that can be imported without an explicit dependency. Specifically,
// the standard library is always provided, along with other modules that are
// distributed as part of the standard library even though they are separate
// modules.
static const absl::flat_hash_set<absl::string_view>
    kModulesIgnorableForLayeringCheck = {
        "Builtin",      "Swift",        "SwiftOnoneSupport",
        "_Backtracing", "_Concurrency", "_StringProcessing",
    };

// Returns true if the module can be ignored for the purposes of layering check
// (that is, it does not need to be in `deps` even if imported).
bool IsModuleIgnorableForLayeringCheck(absl::string_view module_name) {
  return kModulesIgnorableForLayeringCheck.contains(module_name);
}

// Infers the path to the `.swiftinterface` file inside a `.swiftmodule`
// directory based on the given target triple.
//
// This roughly mirrors the logic in the Swift frontend's
// `forEachTargetModuleBasename` function at
// https://github.com/swiftlang/swift/blob/d36b06747a54689a09ca6771b04798fc42b3e701/lib/Serialization/SerializedModuleLoader.cpp#L55.
std::optional<std::string> InferInterfacePath(
    absl::string_view module_path, absl::string_view target_triple_string) {
  std::optional<TargetTriple> parsed_triple =
      TargetTriple::Parse(target_triple_string);
  if (!parsed_triple.has_value()) {
    return std::nullopt;
  }

  // The target triple passed to us by the build rules has already been
  // normalized (e.g., `macos` instead of `macosx`), so we don't have to do as
  // much work here as the frontend normally would.
  TargetTriple normalized_triple = parsed_triple->WithoutOSVersion();

  // First, try the triple we were given.
  std::string attempt = absl::Substitute("$0/$1.swiftinterface", module_path,
                                         normalized_triple.TripleString());
  if (PathExists(attempt)) {
    return attempt;
  }

  // Next, if the target triple is `arm64`, we can also load an `arm64e`
  // interface, so try that.
  if (normalized_triple.Arch() == "arm64") {
    TargetTriple arm64e_triple = normalized_triple.WithArch("arm64e");
    attempt = absl::Substitute("$0/$1.swiftinterface", module_path,
                               arm64e_triple.TripleString());
    if (PathExists(attempt)) {
      return attempt;
    }
  }

  return std::nullopt;
}

// Extracts flags from the given `.swiftinterface` file and passes them to the
// given consumer.
void ExtractFlagsFromInterfaceFile(
    absl::string_view module_or_interface_path, absl::string_view target_triple,
    std::function<void(absl::string_view)> consumer) {
  std::string interface_path;
  if (absl::EndsWith(module_or_interface_path, ".swiftinterface")) {
    interface_path = std::string(module_or_interface_path);
  } else {
    std::optional<std::string> inferred_path =
        InferInterfacePath(module_or_interface_path, target_triple);
    if (!inferred_path.has_value()) {
      return;
    }
    interface_path = *inferred_path;
  }

  // Add the path to the interface file as a source file argument, then extract
  // the flags from it and add them as well.
  consumer(interface_path);

  std::ifstream interface_file{std::string(interface_path)};
  std::string line;
  while (std::getline(interface_file, line)) {
    absl::string_view line_view = line;
    if (absl::ConsumePrefix(&line_view, "// swift-module-flags: ")) {
      bool skip_next = false;
      while (std::optional<std::string> flag = ConsumeArg(&line_view)) {
        if (skip_next) {
          skip_next = false;
        } else if (*flag == "-target") {
          // We have to skip the target triple in the interface file because it
          // might be slightly different from the one the rest of our
          // dependencies were compiled with. For example, if we are targeting
          // `arm64-apple-macos`, that is the architecture that any Clang
          // module dependencies will have used. If the module uses
          // `arm64e-apple-macos` instead, then it will not be compatible with
          // those Clang modules.
          skip_next = true;
        } else {
          consumer(*flag);
        }
      }
      return;
    }
  }
}

}  // namespace

CompilationPlan::CompilationPlan(
    absl::string_view print_jobs_output,
    bool disable_skip_non_inlinable_function_bodies) {
  // Looks for the `-o` flags in the command line and captures the path to that
  // file. This captures both regular paths (group 2) and single-quoted paths
  // (group 1).
  RE2 output_pattern(
      "\\s(?:-o|-sil-output-path|-ir-output-path)\\s+(?:'((?:\\'|[^'])*)'|("
      "\\S+))");

  // Looks for output-producing compiler modes in the command line. This is a
  // subset of the `ModeOpt` flags from Swift's Options.td.
  RE2 codegen_pattern(
      "\\s(?:-S|-c|-dump-ast|-emit-assembly|-emit-bc|-emit-ir|-emit-irgen|"
      "-emit-lowered-sil|-emit-object|-emit-sil|-emit-silgen)\\b");

  for (absl::string_view command_line :
       absl::StrSplit(print_jobs_output, '\n')) {
    if (command_line.empty()) {
      continue;
    }

    // If the driver created a response file for the frontend invocation, then
    // it prints the actual arguments with a shell comment-like notation. This
    // is good for job scanning because we don't have to read the response files
    // to find the invocations for various output files, but when we invoke it
    // we need to strip that off because we aren't spawning like a shell; it
    // would interpret the `#` and everything that follows as regular arguments.
    // If the comment marker isn't there, then this logic also works because
    // `first` will be the same as the original string.
    std::pair<absl::string_view, absl::string_view> possible_response_file =
        absl::StrSplit(command_line, absl::MaxSplits(" # ", 1));
    absl::string_view command_line_without_expansions =
        possible_response_file.first;

    if (RE2::PartialMatch(command_line, codegen_pattern)) {
      int index = codegen_jobs_.size();
      codegen_jobs_.push_back(std::string(command_line_without_expansions));

      // When threaded WMO is enabled, a single invocation might emit multiple
      // object files. Associate them with the same command line so that they
      // are deduplicated.
      std::string quoted_path, normal_path;
      absl::string_view anchor = command_line;
      while (RE2::FindAndConsume(&anchor, output_pattern, &quoted_path,
                                 &normal_path)) {
        codegen_job_indices_by_output_[!quoted_path.empty() ? quoted_path
                                                            : normal_path] =
            index;
      }
    } else {
      std::string module_job(command_line_without_expansions);
      if (disable_skip_non_inlinable_function_bodies) {
        absl::StrReplaceAll(
            {{" -experimental-skip-non-inlinable-function-bodies-without-types",
              ""}},
            &module_job);
      }
      module_jobs_.push_back(std::move(module_job));
    }
  }
}

std::vector<std::string> CompilationPlan::CodegenJobsForOutputs(
    std::vector<absl::string_view> outputs) const {
  // Fast-path: If there is only one batch, there's no reason to iterate over
  // all of these. The build rules use an empty string to represent this case.
  if (outputs.empty()) {
    return codegen_jobs_;
  }

  absl::btree_set<int> indices;
  for (absl::string_view desired_output : outputs) {
    // Strip trailing slash if present to normalize directory paths.
    if (absl::EndsWith(desired_output, "/")) {
      desired_output.remove_suffix(1);
    }

    bool found_exact = false;
    for (const auto& [output, index] : codegen_job_indices_by_output_) {
      // We need to do a suffix search here because the driver may have
      // realpath-ed the output argument, giving us something like
      // `<path to work area>/bazel-out/...` when we're just expecting
      // `bazel-out/...`.
      if (absl::EndsWith(output, desired_output)) {
        indices.insert(index);
        found_exact = true;
        break;
      }
    }

    if (!found_exact) {
      // If we didn't find an exact match, then `desired_output` must be the
      // path to a directory. The codegen jobs will refer to the files in that
      // directory, so we need to match any output that is contained in that
      // directory.
      for (const auto& [output, index] : codegen_job_indices_by_output_) {
        if (size_t pos = output.find(desired_output);
            pos != std::string::npos) {
          size_t end_pos = pos + desired_output.length();

          // end_pos should never be output.length() here because if it was, we
          // would have had an exact match above and not reached here. Likewise,
          // pos should never be 0 in any realistic situation. Keep the checks
          // for safety since we index based on those boundaries.
          if ((pos == 0 || output[pos - 1] == '/') &&
              (end_pos == output.length() || output[end_pos] == '/')) {
            indices.insert(index);
          }
        }
      }
    }
  }

  std::vector<std::string> jobs;
  jobs.reserve(indices.size());
  for (int index : indices) {
    jobs.push_back(codegen_jobs_[index]);
  }
  return jobs;
}

SwiftRunner::SwiftRunner(
    const std::vector<std::string>& args, bool force_response_file,
    std::function<std::string()> get_current_directory,
    const absl::flat_hash_map<std::string, std::string>& job_env)
    : bazel_placeholder_substitutions_(job_env),
      job_env_(job_env),
      force_response_file_(force_response_file),
      last_flag_was_module_name_(false),
      last_flag_was_tools_directory_(false),
      last_flag_was_target_(false),
      last_flag_was_module_alias_(false),
      disable_skip_non_inlinable_function_bodies_(false),
      get_current_directory_(std::move(get_current_directory)) {
  // Canonicalize `DEVELOPER_DIR` and `SDKROOT` in the subprocess environment to
  // match the symlink-resolved placeholder substitutions, while preserving the
  // original `DEVELOPER_DIR` spelling so `-file-prefix-map` and
  // `-debug-prefix-map` can remap both forms if they differ.
  if (auto it = job_env_.find("DEVELOPER_DIR");
      it != job_env_.end() && !it->second.empty()) {
    original_developer_dir_ = it->second;
    std::string canonical_developer_dir(
        BazelPlaceholderSubstitutions::kBazelXcodeDeveloperDir);
    if (bazel_placeholder_substitutions_.Apply(canonical_developer_dir)) {
      it->second = std::move(canonical_developer_dir);
    }
  }
  if (auto it = job_env_.find("SDKROOT");
      it != job_env_.end() && !it->second.empty()) {
    std::string canonical_sdk_root(
        BazelPlaceholderSubstitutions::kBazelXcodeSdkRoot);
    if (bazel_placeholder_substitutions_.Apply(canonical_sdk_root)) {
      it->second = std::move(canonical_sdk_root);
    }
  }

  ProcessArguments(args);

  // Ensure that `TMPDIR` is always redirected to a deterministic path within
  // the current working directory, so temporary files created by the compiler
  // (such as macro expansion buffers emitted during IRGen debug info generation
  // or indexing) are captured under the workspace root and remapped by
  // `-file-prefix-map`. When `-macro-expansion-dir=` is omitted, default to
  // `${CWD}/<kFallbackTmpDir>`; `Run()` creates the directory and checks
  // writability before spawning the tool.
  if (macro_expansion_dir_.empty()) {
    job_env_["TMPDIR"] =
        absl::StrCat(get_current_directory_(), "/", kFallbackTmpDir);
  }
}

int SwiftRunner::Run(std::ostream& stdout_stream, std::ostream& stderr_stream) {
  if (macro_expansion_dir_.empty()) {
    const std::string& fallback_tmp_dir = job_env_["TMPDIR"];
    if (absl::Status status = MakeDirs(kFallbackTmpDir, S_IRWXU);
        !status.ok()) {
      stderr_stream << "error: failed to create fallback TMPDIR '"
                    << fallback_tmp_dir << "': " << status.message() << '\n';
      return 1;
    }
    // `MakeDirs` follows symlinks via `stat()` and returns OK for an existing
    // read-only directory (for example, a symlink into a read-only tree).
    // Verify writability up front so failures report the path instead of a
    // generic compiler `permissionDenied` error.
    if (access(kFallbackTmpDir, W_OK | X_OK) != 0) {
      const int err = errno;
      stderr_stream << "error: fallback TMPDIR '" << fallback_tmp_dir
                    << "' is not writable: " << std::strerror(err) << '\n';
      return 1;
    }
  }

  struct ScopedDirRemoval {
    std::string path;
    ~ScopedDirRemoval() {
      if (!path.empty()) {
        std::error_code ec;
        std::filesystem::remove_all(path, ec);
      }
    }
  };
  ScopedDirRemoval ephemeral_cache_cleanup;
  if (!ephemeral_module_cache_dir_.empty()) {
    // Clear any stale cache left by an interrupted prior local invocation so
    // the module cache always starts fresh.
    std::error_code ec;
    std::filesystem::remove_all(ephemeral_module_cache_dir_, ec);
    if (absl::Status status = MakeDirs(ephemeral_module_cache_dir_, S_IRWXU);
        !status.ok()) {
      stderr_stream << "error: failed to create ephemeral module cache '"
                    << ephemeral_module_cache_dir_
                    << "': " << status.message() << '\n';
      return 1;
    }
    if (access(ephemeral_module_cache_dir_.c_str(), W_OK | X_OK) != 0) {
      const int err = errno;
      stderr_stream << "error: ephemeral module cache '"
                    << ephemeral_module_cache_dir_
                    << "' is not writable: " << std::strerror(err) << '\n';
      return 1;
    }
    ephemeral_cache_cleanup.path = ephemeral_module_cache_dir_;
  }

  int exit_code = 0;

  // Do the layering check before compilation. This gives a better error message
  // in the event a Swift module is being imported that depends on a Clang
  // module that isn't already in the transitive closure, because that will fail
  // to compile ("cannot load underlying module for '...'").
  //
  // Note that this also means we have to do the layering check for all
  // compilation actions (module and codegen). Otherwise, since they can be
  // scheduled in either order, doing it only in one could cause error messages
  // to differ if there are layering violations.
  if (!deps_modules_path_.empty()) {
    exit_code = PerformLayeringCheck(stdout_stream, stderr_stream);
    if (exit_code != 0) {
      return exit_code;
    }
  }

  bool should_rewrite_header = false;

  // Spawn the originally requested job with its full argument list. Capture
  // stderr in a string stream, which we post-process to upgrade warnings to
  // errors if requested.
  if (compile_step_.has_value()) {
    std::ostringstream captured_stderr_stream;
    exit_code = SpawnPlanStep(tool_args_, args_, &job_env_, *compile_step_,
                              disable_skip_non_inlinable_function_bodies_,
                              stdout_stream, captured_stderr_stream);
    ProcessDiagnostics(captured_stderr_stream.str(), stderr_stream, exit_code);
    if (exit_code != 0) {
      return exit_code;
    }

    // Handle post-processing for specific kinds of actions.
    if (compile_step_->action == "SwiftCompileModule") {
      should_rewrite_header = true;
    }
  } else {
    std::ostringstream captured_stderr_stream;
    exit_code = SpawnJob(tool_args_, args_, &job_env_, stdout_stream,
                         captured_stderr_stream);
    ProcessDiagnostics(captured_stderr_stream.str(), stderr_stream, exit_code);
    if (exit_code != 0) {
      return exit_code;
    }
    should_rewrite_header = true;
  }

  if (should_rewrite_header && !generated_header_rewriter_path_.empty()) {
    exit_code = PerformGeneratedHeaderRewriting(stdout_stream, stderr_stream);
    if (exit_code != 0) {
      return exit_code;
    }
  }

  if (emit_json_ast_.has_value()) {
    PerformJsonAstDump(emit_json_ast_.value(), stdout_stream, stderr_stream);
  }

  if (!macro_expansion_dir_.empty()) {
    CleanMacroExpansionDir();
    RemapMacroExpansionPaths();
  }

  return exit_code;
}

bool SwiftRunner::ProcessPossibleResponseFile(
    absl::string_view arg, std::function<void(absl::string_view)> consumer) {
  absl::string_view path = arg.substr(1);
  std::ifstream original_file((std::string(path)));
  // If we couldn't open it, maybe it's not a file; maybe it's just some other
  // argument that starts with "@". (Unlikely, but it's safer to check.)
  if (!original_file.good()) {
    consumer(arg);
    return false;
  }

  // If we're forcing response files, process and send the arguments from this
  // file directly to the consumer; they'll all get written to the same response
  // file at the end of processing all the arguments.
  if (force_response_file_) {
    std::string arg_from_file;
    while (std::getline(original_file, arg_from_file)) {
      // Arguments in response files might be quoted/escaped, so we need to
      // unescape them ourselves.
      ProcessArgument(Unescape(arg_from_file), consumer);
    }
    return true;
  }

  // Otherwise, open the file and process the arguments.
  bool changed = false;
  std::string arg_from_file;

  while (std::getline(original_file, arg_from_file)) {
    changed |= ProcessArgument(arg_from_file, consumer);
  }

  return changed;
}

bool SwiftRunner::ProcessArgument(
    absl::string_view arg, std::function<void(absl::string_view)> consumer) {
  if (arg[0] == '@') {
    return ProcessPossibleResponseFile(arg, consumer);
  }

  // Helper function for adding path remapping flags that depend on information
  // only known at execution time.
  auto add_prefix_map_flags = [&](absl::string_view flag) {
    // Get the actual current working directory (the execution root), which
    // we didn't know at analysis time.
    consumer(flag);
    consumer(absl::StrCat(get_current_directory_(), "=."));

#if __APPLE__
    std::string developer_dir(
        BazelPlaceholderSubstitutions::kBazelXcodeDeveloperDir);
    if (bazel_placeholder_substitutions_.Apply(developer_dir)) {
      consumer(flag);
      consumer(absl::StrCat(developer_dir, "=/DEVELOPER_DIR"));
      if (!original_developer_dir_.empty() &&
          original_developer_dir_ != developer_dir) {
        consumer(flag);
        consumer(absl::StrCat(original_developer_dir_, "=/DEVELOPER_DIR"));
      }
    }
#endif
  };

  absl::string_view trimmed_arg = arg;
  if (last_flag_was_module_name_) {
    module_name_ = std::string(trimmed_arg);
    last_flag_was_module_name_ = false;
  } else if (last_flag_was_tools_directory_) {
    // Make the value of `-tools-directory` absolute, otherwise swift-driver
    // will ignore it.
    std::string tools_directory = std::string(trimmed_arg);
    consumer(absl::StrCat(get_current_directory_(), "/", tools_directory));
    last_flag_was_tools_directory_ = false;
    return true;
  } else if (last_flag_was_target_) {
    target_triple_ = std::string(trimmed_arg);
    last_flag_was_target_ = false;
  } else if (last_flag_was_module_alias_) {
    std::pair<absl::string_view, absl::string_view> source_and_alias =
        absl::StrSplit(trimmed_arg, '=');
    alias_to_source_mapping_[source_and_alias.second] = source_and_alias.first;
    last_flag_was_module_alias_ = false;
  } else if (trimmed_arg == "-module-name") {
    last_flag_was_module_name_ = true;
  } else if (trimmed_arg == "-tools-directory") {
    last_flag_was_tools_directory_ = true;
  } else if (trimmed_arg == "-target") {
    last_flag_was_target_ = true;
  } else if (trimmed_arg == "-module-alias") {
    last_flag_was_module_alias_ = true;
  } else if (absl::ConsumePrefix(&trimmed_arg, "-Xwrapped-swift=")) {
    if (trimmed_arg == "-debug-prefix-pwd-is-dot") {
      add_prefix_map_flags("-debug-prefix-map");
      return true;
    }

    if (trimmed_arg == "-file-prefix-pwd-is-dot") {
      add_prefix_map_flags("-file-prefix-map");
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-macro-expansion-dir=")) {
      std::string temp_dir = std::string(trimmed_arg);

      // We don't have a clean way to report an error out of this function. If
      // creating the directory fails, then the compiler will fail later
      // anyway.
      MakeDirs(temp_dir, S_IRWXU).IgnoreError();

      macro_expansion_dir_ = temp_dir;

      // By default, the compiler creates a `swift-generated-sources` directory
      // under the system temp directory to hold macro expansions. The
      // underlying LLVM API lets us customize this location by setting `TMPDIR`
      // in the environment, so this lets us redirect those files to a
      // deterministic location. A pull request like
      // https://github.com/apple/swift/pull/67184 would let us do the same
      // thing without this trick, but it hasn't been merged.
      //
      // Because `swift-driver` also creates its own scratch directories under
      // `TMPDIR` (and skips removing them when it `exec()`s a single-job
      // compilation in place), `CleanMacroExpansionDir()` strips anything other
      // than `swift-generated-sources` after the compiler exits.
      job_env_["TMPDIR"] =
          absl::StrCat(get_current_directory_(), "/", temp_dir);
      return true;
    }

    if (trimmed_arg == "-ephemeral-module-cache") {
      // Use a deterministic per-action path under the output tree rather than a
      // randomized system temp directory so implicit Clang module paths and
      // their derived PCM hashes remain deterministic across remote workers
      // while avoiding collisions between concurrent local actions. `Run()`
      // creates and cleans up this directory around the compiler invocation.
      if (ephemeral_module_cache_dir_.empty()) {
        ephemeral_module_cache_dir_ =
            absl::StrCat(kEphemeralModuleCacheDir, "/", raw_args_hash_);
      }
      consumer("-module-cache-path");
      consumer(ephemeral_module_cache_dir_);
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-generated-header-rewriter=")) {
      generated_header_rewriter_path_ = std::string(trimmed_arg);
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-tool-arg=")) {
      std::pair<std::string, std::string> arg_and_value =
          absl::StrSplit(trimmed_arg, absl::MaxSplits('=', 1));
      passthrough_tool_args_[arg_and_value.first].push_back(
          std::string(arg_and_value.second));
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-bazel-target-label=")) {
      target_label_ = std::string(trimmed_arg);
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-layering-check-deps-modules=")) {
      deps_modules_path_ = std::string(trimmed_arg);
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-warning-as-error=")) {
      warnings_as_errors_.insert(std::string(trimmed_arg));
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-compile-step=")) {
      std::pair<std::string, std::string> action_and_output =
          absl::StrSplit(trimmed_arg, absl::MaxSplits('=', 1));
      compile_step_ =
          CompileStep{action_and_output.first, action_and_output.second};
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg,
                            "-explicit-compile-module-from-interface=")) {
      module_or_interface_path_ = std::string(trimmed_arg);
      bazel_placeholder_substitutions_.Apply(module_or_interface_path_);
      return true;
    }

    if (trimmed_arg == "-emit-json-ast") {
      emit_json_ast_ = JsonAstOptions{};
      return true;
    }
    if (absl::ConsumePrefix(&trimmed_arg, "-emit-json-ast=")) {
      emit_json_ast_ = JsonAstOptions{std::string(trimmed_arg)};
      return true;
    }

    if (trimmed_arg ==
        "-disable-experimental-skip-non-inlinable-function-bodies-without-"
        "types") {
      disable_skip_non_inlinable_function_bodies_ = true;
      return true;
    }

    if (absl::ConsumePrefix(&trimmed_arg, "-swift-module-file=")) {
      // Auxiliary tools like `swift-symbolgraph-extract`,
      // `swift-synthesize-interface`, and `swift-api-digester` do not natively
      // accept `-swift-module-file=<name>=<path>`; they can only discover
      // modules named `<module_name>.swiftmodule` along `-I` search paths.
      // Because the build rules name module outputs after the target name
      // (`<target_name>.swiftmodule`) rather than the module name, we create an
      // ephemeral directory containing `<module_name>.swiftmodule` (and
      // companion `.swiftdoc`/`.swiftsourceinfo`) symlinks and pass it via
      // `-I`.
      std::pair<absl::string_view, absl::string_view> name_and_path =
          absl::StrSplit(trimmed_arg, absl::MaxSplits('=', 1));
      if (!name_and_path.first.empty() && !name_and_path.second.empty()) {
        if (module_files_dir_ == nullptr) {
          std::unique_ptr<TempDirectory> dir =
              TempDirectory::Create("swift_module_files.XXXXXX");
          module_files_dir_ = dir.get();
          temp_directories_.push_back(std::move(dir));
          consumer("-I");
          consumer(module_files_dir_->GetPath());
        }
        std::string module_path(name_and_path.second);
        bazel_placeholder_substitutions_.Apply(module_path);
        std::string abs_path =
            absl::StartsWith(module_path, "/")
                ? module_path
                : absl::StrCat(get_current_directory_(), "/", module_path);
        std::error_code ec;
        std::filesystem::create_symlink(
            abs_path,
            absl::StrCat(module_files_dir_->GetPath(), "/", name_and_path.first,
                         ".swiftmodule"),
            ec);
        absl::string_view abs_stem = abs_path;
        if (absl::ConsumeSuffix(&abs_stem, ".swiftmodule")) {
          for (absl::string_view ext : {".swiftdoc", ".swiftsourceinfo"}) {
            std::string companion_path = absl::StrCat(abs_stem, ext);
            if (PathExists(companion_path)) {
              std::filesystem::create_symlink(
                  companion_path,
                  absl::StrCat(module_files_dir_->GetPath(), "/",
                               name_and_path.first, ext),
                  ec);
            }
          }
        }
      }
      return true;
    }

    // TODO(allevato): Report that an unknown wrapper arg was found and give
    // the caller a way to exit gracefully.
    return true;
  }

  // Apply any other text substitutions needed in the argument (i.e., for
  // Apple toolchains).
  //
  // Bazel doesn't quote arguments in multi-line params files, so we need to
  // ensure that our defensive quoting kicks in if an argument contains a
  // space, even if no other changes would have been made.
  std::string new_arg(arg);
  bool changed = bazel_placeholder_substitutions_.Apply(new_arg) ||
                 absl::StrContains(new_arg, ' ');
  consumer(new_arg);
  return changed;
}

void SwiftRunner::ProcessArguments(const std::vector<std::string>& args) {
  raw_args_hash_ = HashRawArgs(args);

#if __APPLE__
  // On Apple platforms, inject `/usr/bin/xcrun` in front of our command
  // invocation.
  tool_args_.push_back("/usr/bin/xcrun");
#endif

  // The tool is assumed to be the first argument. Push it directly.
  auto it = args.begin();
  tool_args_.push_back(*it++);

  auto consumer = [&](absl::string_view arg) {
    args_.push_back(std::string(arg));
  };
  while (it != args.end()) {
    ProcessArgument(*it, consumer);
    ++it;
  }

  // If we're doing an explicit interface build, we need to extract the flags
  // from the .swiftinterface file as well.
  if (!module_or_interface_path_.empty()) {
    ExtractFlagsFromInterfaceFile(module_or_interface_path_, target_triple_,
                                  consumer);
  }
}

int SwiftRunner::PerformGeneratedHeaderRewriting(std::ostream& stdout_stream,
                                                 std::ostream& stderr_stream) {
#if __APPLE__
  // Skip the `xcrun` argument that's added when running on Apple platforms,
  // since the header rewriter doesn't need it.
  int tool_binary_index = StartsWithXcrun(tool_args_) ? 1 : 0;
#else
  int tool_binary_index = 0;
#endif

  std::vector<std::string> rewriter_tool_args;
  rewriter_tool_args.push_back(generated_header_rewriter_path_);
  const std::vector<std::string>& passthrough_args =
      passthrough_tool_args_["generated_header_rewriter"];
  rewriter_tool_args.insert(rewriter_tool_args.end(), passthrough_args.begin(),
                            passthrough_args.end());
  rewriter_tool_args.push_back("--");
  rewriter_tool_args.push_back(tool_args_[tool_binary_index]);

  return SpawnJob(rewriter_tool_args, args_, /*env=*/nullptr, stdout_stream,
                  stderr_stream);
}

int SwiftRunner::PerformLayeringCheck(std::ostream& stdout_stream,
                                      std::ostream& stderr_stream) {
  // Run the compiler again, this time using `-emit-imported-modules` to
  // override whatever other behavior was requested and get the list of imported
  // modules.
  std::string imported_modules_path =
      ReplaceExtension(deps_modules_path_, ".imported-modules",
                       /*all_extensions=*/true);

  const bool is_embedded = IsEmbeddedSwiftEnabled(args_);
  std::vector<std::string> emit_imports_args;
  for (auto it = args_.begin(); it != args_.end(); ++it) {
    if (!SkipIncompatibleArgs(IncompatibleArgMode::kLayeringCheck, is_embedded,
                              it)) {
      emit_imports_args.push_back(*it);
    }
  }

  emit_imports_args.push_back("-emit-imported-modules");
  emit_imports_args.push_back("-o");
  emit_imports_args.push_back(imported_modules_path);
  int exit_code = SpawnJob(tool_args_, emit_imports_args, /*env=*/nullptr,
                           stdout_stream, stderr_stream);
  if (exit_code != 0) {
    return exit_code;
  }

  absl::btree_set<std::string> deps_modules =
      ReadDepsModules(deps_modules_path_);

  // Use a `btree_set` so that the output is automatically sorted
  // lexicographically.
  absl::btree_set<std::string> missing_deps;
  std::ifstream imported_modules_stream(imported_modules_path);
  std::string module_name;
  while (std::getline(imported_modules_stream, module_name)) {
    // We have to ignore the name of the module being compiled as well, because
    // a Swift module can `@_exported import` itself to import its underlying
    // Clang module.
    if (module_name != module_name_ &&
        !IsModuleIgnorableForLayeringCheck(module_name) &&
        !deps_modules.contains(module_name)) {
      // The module names that the build rules write into the direct
      // dependencies file are the "physical" names of the module, which will be
      // different than what is written in source if the module is aliased. This
      // matches what the `-emit-imported-modules` output will show. We look up
      // the name among all the known aliases so that we can print the original
      // module name (as would be written in source) to the user.
      if (auto alias_and_source_name =
              alias_to_source_mapping_.find(module_name);
          alias_and_source_name != alias_to_source_mapping_.end()) {
        missing_deps.insert(alias_and_source_name->second);
      } else {
        missing_deps.insert(module_name);
      }
    }
  }

  if (!missing_deps.empty()) {
    stderr_stream << std::endl;
    WithColor(stderr_stream, Color::kBoldRed) << "error: ";
    WithColor(stderr_stream, Color::kBold) << "Layering violation in ";
    WithColor(stderr_stream, Color::kBoldGreen) << target_label_ << std::endl;
    stderr_stream
        << "The following modules were imported, but they are not direct "
        << "dependencies of the target or they are misspelled:" << std::endl
        << std::endl;

    for (const std::string& module_name : missing_deps) {
      stderr_stream << "    " << module_name << std::endl;
    }
    stderr_stream << std::endl;

    WithColor(stderr_stream, Color::kBold)
        << "Please add the correct 'deps' to " << target_label_
        << " to import those modules." << std::endl;
    return 1;
  }

  return 0;
}

int SwiftRunner::PerformJsonAstDump(JsonAstOptions json_opts,
                                    std::ostream& stdout_stream,
                                    std::ostream& stderr_stream) {
  // It is assumed that the Bazel caller spawning this action has already
  // populated the output file map with `ast-dump` keys that represent the
  // per-source-file outputs.
  const bool is_embedded = IsEmbeddedSwiftEnabled(args_);
  std::vector<std::string> ast_dump_args;
  bool last_arg_was_output_file_map = false;
  std::string output_file_map_path;
  for (auto it = args_.begin(); it != args_.end(); ++it) {
    if (!SkipIncompatibleArgs(IncompatibleArgMode::kJsonAst, is_embedded, it)) {
      ast_dump_args.push_back(*it);

      if (last_arg_was_output_file_map) {
        output_file_map_path = *it;
        last_arg_was_output_file_map = false;
      } else if (*it == "-output-file-map") {
        last_arg_was_output_file_map = true;
      }
    }
  }

  ast_dump_args.push_back("-dump-ast");
  ast_dump_args.push_back("-dump-ast-format");
  ast_dump_args.push_back("json");
  // If there were warnings emitted by the actual compilation, we don't need to
  // see them again via the AST dump.
  ast_dump_args.push_back("-suppress-warnings");

  int exit_code;
  if (compile_step_.has_value()) {
    // Need to use codegen to run the actions to create the specific AST files.
    // When the caller didn't specify any specific AST outputs, this will run
    // all jobs to generate all possible AST files.
    CompileStep ast_step("SwiftCompileCodegen", json_opts.output);
    exit_code = SpawnPlanStep(tool_args_, ast_dump_args, &job_env_, ast_step,
                              disable_skip_non_inlinable_function_bodies_,
                              stdout_stream, stderr_stream);
  } else {
    // If the caller requested a subset of AST files but is not using
    // `-compile-step`, this will write *ALL* AST files which isn't right. The
    // alternatives would be to:
    // - Use SpawnPlanStep to execute specific frontend actions for the desired
    //   outputs. It's unclear if this is safe when not otherwise using
    //   `-compile-step` already.
    // - Write the compiler outputs to a scratch space and copy over
    //   specifically the files the caller wanted.
    //
    // Keep this as-is for now because there's no use case for emitting a subset
    // of ASTs while building a full module.
    exit_code = SpawnJob(tool_args_, ast_dump_args, /*env=*/nullptr,
                         stdout_stream, stderr_stream);
  }

  if (exit_code == 0) {
    return 0;
  }

  // If the dump failed, it likely did so because of a crash (there are known
  // crashing bugs in the JSON AST dump in Swift 6.1). If this happens, read the
  // output file map to determine which files were expected and write dummy
  // files so that Bazel is happy.

  if (!json_opts.output.empty()) {
    // Only write the AST files that were requested.
    auto requested_ast_paths = absl::StrSplit(json_opts.output, ',');
    for (absl::string_view ast_dump_path : requested_ast_paths) {
      if (ast_dump_path.empty()) {
        continue;
      }
      std::string path = std::string(ast_dump_path);
      std::ofstream ast_dump_file(path);
      ast_dump_file << "{}" << std::endl;
    }
  } else {
    // Write all AST files from the output map.
    std::ifstream stream((std::string(output_file_map_path)));
    if (!stream.is_open()) {
      // Never fail compilation because of AST files.
      return 0;
    }
    nlohmann::json output_file_map;
    stream >> output_file_map;

    for (auto& [src, outputs] : output_file_map.items()) {
      if (auto ast_dump_path = outputs.find("ast-dump");
          ast_dump_path != outputs.end()) {
        std::ofstream ast_dump_file(ast_dump_path->get<std::string>());
        ast_dump_file << "{}" << std::endl;
      }
    }
  }

  // We still return success here so that a bad JSON AST dump doesn't cause the
  // whole build to fail.
  return 0;
}

void SwiftRunner::ProcessDiagnostics(absl::string_view stderr_output,
                                     std::ostream& stderr_stream,
                                     int& exit_code) const {
  if (stderr_output.empty()) {
    // Nothing to do if there was no output.
    return;
  }

  // Match the "warning: " prefix on a message, also capturing the preceding
  // ANSI color sequence if present.
  RE2 warning_pattern("((\\x1b\\[(?:\\d+)(?:;\\d+)*m)?warning:\\s)");
  // When `-debug-diagnostic-names` is enabled, names are printed as identifiers
  // in square brackets, either at the end of the string (modulo another escape
  // sequence like 'reset'), or when followed by a semicolon (for wrapped
  // diagnostics). Nothing guarantees this for the wrapped case -- it is just
  // observed convention -- but it is sufficient while the compiler doesn't give
  // us a more proper way to detect these.
  RE2 diagnostic_name_pattern("\\[([_A-Za-z][_A-Za-z0-9]*)\\](;|$|\\x1b)");

  for (absl::string_view line : absl::StrSplit(stderr_output, '\n')) {
    std::unique_ptr<std::string> modified_line;

    absl::string_view warning_label;
    std::optional<absl::string_view> ansi_sequence;
    if (RE2::PartialMatch(line, warning_pattern, &warning_label,
                          &ansi_sequence)) {
      absl::string_view diagnostic_name;
      absl::string_view line_cursor = line;

      // Search the diagnostic line for all possible diagnostic names surrounded
      // by square brackets.
      while (RE2::FindAndConsume(&line_cursor, diagnostic_name_pattern,
                                 &diagnostic_name)) {
        if (warnings_as_errors_.contains(diagnostic_name)) {
          modified_line = std::make_unique<std::string>(line);
          std::ostringstream error_label;
          if (ansi_sequence.has_value()) {
            error_label << Color(Color::kBoldRed);
          }
          error_label << "error (upgraded from warning): ";
          modified_line->replace(warning_label.data() - line.data(),
                                 warning_label.length(), error_label.str());
          if (exit_code == 0) {
            exit_code = 1;
          }

          // In the event that there are multiple diagnostics on the same line
          // (this is the case, for example, with "this is an error in Swift 6"
          // messages), we can stop after we find the first match; the whole
          // line will become an error.
          break;
        }
      }
    }
    if (modified_line) {
      stderr_stream << *modified_line << std::endl;
    } else {
      stderr_stream << line << std::endl;
    }
  }
}

void SwiftRunner::CleanMacroExpansionDir() {
  if (macro_expansion_dir_.empty()) {
    return;
  }

  std::error_code ec;
  if (!std::filesystem::exists(macro_expansion_dir_, ec) || ec) {
    return;
  }

  // Collect entries before removing them so we don't mutate the directory while
  // iterating it.
  std::vector<std::filesystem::path> entries_to_remove;
  for (std::filesystem::directory_iterator it(macro_expansion_dir_, ec), end;
       it != end && !ec; it.increment(ec)) {
    if (ec) {
      break;
    }
    if (it->path().filename() != "swift-generated-sources") {
      entries_to_remove.push_back(it->path());
    }
  }

  for (const std::filesystem::path& entry : entries_to_remove) {
    ec.clear();
    std::filesystem::remove_all(entry, ec);
  }
}

void SwiftRunner::RemapMacroExpansionPaths() {
  if (macro_expansion_dir_.empty()) {
    return;
  }
  std::string cwd = get_current_directory_();
  if (cwd.empty() || cwd == "/") {
    return;
  }

  std::error_code ec;
  if (!std::filesystem::exists(macro_expansion_dir_, ec) || ec) {
    return;
  }

  for (std::filesystem::recursive_directory_iterator
           it(macro_expansion_dir_, ec),
       end;
       it != end && !ec; it.increment(ec)) {
    if (ec) {
      break;
    }
    if (!it->is_regular_file(ec) || ec) {
      continue;
    }

    std::string file_path = it->path().string();
    std::ifstream input_file(file_path, std::ios::binary);
    if (!input_file) {
      continue;
    }
    std::string content((std::istreambuf_iterator<char>(input_file)),
                        std::istreambuf_iterator<char>());
    input_file.close();

    if (content.find(cwd) == std::string::npos) {
      continue;
    }

    std::string updated_content = absl::StrReplaceAll(content, {{cwd, "."}});

    std::ofstream output_file(file_path, std::ios::binary | std::ios::trunc);
    if (output_file) {
      output_file.write(updated_content.data(), updated_content.size());
    }
  }
}

}  // namespace bazel_rules_swift
