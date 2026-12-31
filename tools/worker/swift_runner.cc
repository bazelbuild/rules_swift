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

#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <nlohmann/json.hpp>
#include <optional>
#include <utility>
#include <vector>

#include "absl/container/btree_set.h"
#include "absl/container/flat_hash_set.h"
#include "absl/strings/match.h"
#include "absl/strings/str_split.h"
#include "absl/strings/string_view.h"
#include "absl/strings/strip.h"
#include "absl/strings/substitute.h"
#include "tools/common/bazel_substitutions.h"
#include "tools/common/color.h"
#include "tools/common/file_system.h"
#include "tools/common/path_utils.h"
#include "tools/common/process.h"
#include "tools/common/target_triple.h"
#include "tools/common/temp_file.h"
#include "tools/worker/hermetic_symlink.h"
#include "tools/worker/output_file_map.h"
#include "tools/worker/pcm_hermetic_runner.h"

std::string QuoteForResponseFile(const std::string& arg) {
  std::string result = "\"";
#if defined(_WIN32)
  size_t backslashes = 0;
  for (auto ch : arg) {
    if (ch == '"') {
      result.append(backslashes + 1, '\\');
    }
    backslashes = ch == '\\' ? backslashes + 1 : 0;
    result.push_back(ch);
  }
  result.append(backslashes, '\\');
#else
  for (auto ch : arg) {
    if (ch == '"' || ch == '\\') {
      result.push_back('\\');
    }
    result.push_back(ch);
  }
#endif
  result.push_back('"');
  return result;
}

bool ArgumentEnablesWMO(const std::string& arg) {
  return arg == "-wmo" || arg == "-whole-module-optimization" ||
         arg == "-force-single-frontend-invocation";
}

namespace {

using namespace bazel_rules_swift;

// Creates a temporary file and writes the given arguments to it, one per line.
// A leading -frontend is passed outside the response file by
// ArgsWithResponseFile because some swift-driver versions select the invocation
// mode before expanding response files.
//
// Returns null and prints an error to `stderr_stream` if the file could not be
// created or written completely, for example because the disk is full.
static std::unique_ptr<TempFile> WriteResponseFile(
    const std::vector<std::string>& args, std::ostream& stderr_stream) {
  auto response_file = TempFile::Create("swiftc_params.XXXXXX");
  if (!response_file) {
    stderr_stream << "swift_worker: Could not create a response file in the "
                     "temporary directory\n";
    return nullptr;
  }
  std::ofstream response_file_stream(response_file->GetPath());

  auto it = args.begin();
  if (it != args.end() && *it == "-frontend") {
    ++it;
  }
  for (; it != args.end(); ++it) {
    const auto& arg = *it;
    // When Clang/Swift write out a response file to communicate from driver to
    // frontend, they just quote every argument to be safe; we duplicate that
    // instead of trying to be "smarter" and only quoting when necessary.
    response_file_stream << QuoteForResponseFile(arg) << '\n';
  }

  response_file_stream.close();
  if (!response_file_stream) {
    stderr_stream << "swift_worker: Could not write response file "
                  << response_file->GetPath() << "\n";
    return nullptr;
  }
  return response_file;
}

// Unescape and unquote an argument read from a line of a response file.
static std::string Unescape(const std::string& arg) {
  std::string result;
  auto length = arg.size();
  for (size_t i = 0; i < length; ++i) {
    auto ch = arg[i];

    // If it's a backslash, consume it and append the character that follows.
    if (ch == '\\' && i + 1 < length) {
      ++i;
      result.push_back(arg[i]);
      continue;
    }

    // If it's a quote, process everything up to the matching quote, unescaping
    // backslashed characters as needed.
    if (ch == '"' || ch == '\'') {
      auto quote = ch;
      ++i;
      while (i != length && arg[i] != quote) {
        if (arg[i] == '\\' && i + 1 < length) {
          ++i;
        }
        result.push_back(arg[i]);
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

  return result;
}

// Consumes and returns a single argument from the given command line (skipping
// any leading whitespace and also handling quoted/escaped arguments), advancing
// the view to the end of the argument in a similar fashion to
// `absl::ConsumePrefix()`.
static std::optional<std::string> ConsumeArg(absl::string_view* line) {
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
    std::function<std::string()> developer_dir_supplier,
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

  std::filesystem::path source{std::string(interface_path)};
  if (source.is_absolute()) {
    std::cerr << "error: swiftinterface compile paths must be relative for "
                 "hermetic builds: "
              << source << "\n";
    std::exit(EXIT_FAILURE);
  }

  // Add the path to the interface file as a source file argument, then extract
  // the flags from it and add them as well.
  consumer(interface_path);
  std::ifstream interface_file{interface_path};
  std::string line;
  while (std::getline(interface_file, line)) {
    absl::string_view line_view = line;
    if (absl::ConsumePrefix(&line_view, "// swift-module-flags: ")) {
      while (std::optional<std::string> flag = ConsumeArg(&line_view)) {
        consumer(*flag);
      }
      return;
    }
  }
}

std::string ShellQuote(const std::string& arg) {
  if (arg.empty()) {
    return "''";
  }

  if (arg.find_first_not_of(
          "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"
          "-+=.,/:@%") == std::string::npos) {
    return arg;
  }

  std::string result = "'";
  for (auto ch : arg) {
    if (ch == '\'') {
      result.append("'\\''");
    } else {
      result.push_back(ch);
    }
  }
  result.push_back('\'');
  return result;
}

std::vector<std::string> ExpandTopLevelResponseFilesForDisplay(
    const std::vector<std::string>& args) {
  std::vector<std::string> display_args;
  for (const auto& arg : args) {
    if (arg.size() > 1 && arg[0] == '@') {
      std::ifstream response_file(arg.substr(1));
      if (response_file.good()) {
        for (std::string line; std::getline(response_file, line);) {
          display_args.push_back(Unescape(line));
        }
        continue;
      }
    }
    display_args.push_back(arg);
  }
  return display_args;
}

void PrintVerboseInvocation(const std::vector<std::string>& args,
                            std::ostream* stderr_stream) {
  bool first = true;
  for (const auto& arg : ExpandTopLevelResponseFilesForDisplay(args)) {
    if (!first) {
      (*stderr_stream) << ' ';
    }
    (*stderr_stream) << ShellQuote(arg);
    first = false;
  }
  (*stderr_stream) << '\n';
}

// `swiftc -frontend -verify` validates diagnostics without emitting the
// compilation outputs that Bazel declared. Create those outputs after a
// successful invocation so this works with every execution strategy.
bool CreateVerifyOutputs(const std::string& output_file_map_path,
                         const std::string& emit_module_path,
                         std::ostream* stderr_stream) {
  if (!output_file_map_path.empty()) {
    OutputFileMap output_file_map;
    output_file_map.ReadFromPath(output_file_map_path);
    for (const auto& [declared_path, incremental_path] :
         output_file_map.incremental_outputs()) {
      if (!TouchFile(declared_path, stderr_stream)) {
        return false;
      }
    }
  }

  if (!emit_module_path.empty()) {
    if (!TouchFile(emit_module_path, stderr_stream)) {
      return false;
    }
    std::filesystem::path swiftdoc_path =
        std::filesystem::path(emit_module_path).replace_extension(".swiftdoc");
    if (!TouchFile(swiftdoc_path, stderr_stream)) {
      return false;
    }
  }
  return true;
}

struct LayeringCheckModules {
  absl::btree_set<std::string> direct_modules;
  std::vector<absl::btree_set<std::string>> direct_module_groups_to_check;
  absl::btree_set<std::string> transitive_modules;
  std::map<std::string, absl::btree_set<std::string>> labels;
};

// Reads the direct and transitive dependency modules of the code being
// compiled. Transitive entries also contain the module's owning Bazel label.
LayeringCheckModules ReadLayeringCheckModules(absl::string_view path) {
  LayeringCheckModules modules;
  std::ifstream deps_file_stream(std::string(path.data(), path.size()));
  std::string line;
  while (std::getline(deps_file_stream, line)) {
    absl::string_view value = line;
    if (absl::ConsumePrefix(&value, "direct:")) {
      modules.direct_modules.insert(std::string(value));
      modules.transitive_modules.insert(std::string(value));
    } else if (absl::ConsumePrefix(&value, "transitive:")) {
      std::pair<std::string, std::string> module_and_label =
          absl::StrSplit(value, absl::MaxSplits('\t', 1));
      modules.transitive_modules.insert(module_and_label.first);
      if (!module_and_label.second.empty()) {
        modules.labels[module_and_label.first].insert(module_and_label.second);
      }
    } else if (absl::ConsumePrefix(&value, "unused-check:")) {
      absl::btree_set<std::string> direct_module_group;
      for (absl::string_view module_name : absl::StrSplit(value, ',')) {
        if (!module_name.empty()) {
          direct_module_group.insert(std::string(module_name));
        }
      }
      if (!direct_module_group.empty()) {
        modules.direct_module_groups_to_check.push_back(
            std::move(direct_module_group));
      }
    }
  }
  return modules;
}

#if __APPLE__
// Returns true if the given argument list starts with an invocation of `xcrun`.
bool StartsWithXcrun(const std::vector<std::string>& args) {
  return !args.empty() && Basename(args[0]) == "xcrun";
}
#endif

bool SupportsResponseFileInvocation(const std::vector<std::string>& args) {
  return args.empty() || args.front() != "-modulewrap";
}

std::vector<std::string> ArgsWithResponseFile(
    const std::vector<std::string>& tool_args,
    const std::vector<std::string>& args, const TempFile& response_file) {
  std::vector<std::string> spawn_args(tool_args);
  if (!args.empty() && args.front() == "-frontend") {
    spawn_args.push_back(args.front());
  }
  spawn_args.push_back("@" + response_file.GetPath());
  return spawn_args;
}

// Spawns an executable, constructing the command line by writing `args` to a
// response file when the Swift invocation mode supports it and concatenating
// that after `tool_args` (which are passed outside the response file).
int SpawnJob(const std::vector<std::string>& tool_args,
             const std::vector<std::string>& args,
             std::map<std::string, std::string>* env,
             std::ostream* stderr_stream, bool stdout_to_stderr) {
  std::vector<std::string> spawn_args(tool_args);
  if (SupportsResponseFileInvocation(args)) {
    auto response_file = WriteResponseFile(args, *stderr_stream);
    if (!response_file) {
      return EXIT_FAILURE;
    }
    spawn_args = ArgsWithResponseFile(tool_args, args, *response_file);
    return RunSubProcess(spawn_args, env, stderr_stream, stdout_to_stderr);
  }

  spawn_args.insert(spawn_args.end(), args.begin(), args.end());
  return RunSubProcess(spawn_args, env, stderr_stream, stdout_to_stderr);
}

std::vector<std::string> FullArgsForDisplay(
    const std::vector<std::string>& tool_args,
    const std::vector<std::string>& args) {
  std::vector<std::string> display_args(tool_args);
  display_args.insert(display_args.end(), args.begin(), args.end());
  return display_args;
}

// Returns a value indicating whether an argument on the Swift command line
// should be skipped because it is incompatible with the
// `-emit-imported-modules` flag used for layering checks. The given iterator is
// also advanced if necessary past any additional flags (e.g., a path following
// a flag).
bool SkipLayeringCheckIncompatibleArgs(std::vector<std::string>::iterator& it) {
  static const absl::flat_hash_set<absl::string_view> kFlagsToSkip = {
      "-emit-module", "-emit-module-interface", "-emit-objc-header",
      "-emit-object", "-incremental",           "-whole-module-optimization",
  };
  static const absl::flat_hash_set<absl::string_view> kFlagsWithValuesToSkip = {
      "-o",
      "-output-file-map",
      "-emit-module-path",
      "-emit-module-interface-path",
      "-emit-objc-header-path",
      "-emit-clang-header-path",
      "-emit-const-values-path",
      "-num-threads",
  };

  if (kFlagsToSkip.contains(*it)) {
    // Skip just this argument.
    return true;
  }
  if (kFlagsWithValuesToSkip.contains(*it)) {
    // This flag has a value after it that we also need to skip.
    ++it;
    return true;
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
        "Builtin",           "Swift",
        "SwiftOnoneSupport", "SwiftShims",
        "_Backtracing",      "_Concurrency",
        "_StringProcessing", "_SwiftConcurrencyShims",
};

// Returns true if the module can be ignored for the purposes of layering check
// (that is, it does not need to be in `deps` even if imported).
bool IsModuleIgnorableForLayeringCheck(absl::string_view module_name) {
  return kModulesIgnorableForLayeringCheck.contains(module_name);
}

}  // namespace

SwiftRunner::SwiftRunner(const std::vector<std::string>& args,
                         std::string index_import_path,
                         bool force_response_file)
    : job_env_(GetCurrentEnvironment()),
      index_import_path_(index_import_path),
      force_response_file_(force_response_file),
      is_dump_ast_(false),
      is_verify_(false),
      file_prefix_pwd_is_dot_(false),
      hermetic_pcm_(false),
      verbose_(false) {
  // Canonicalize `DEVELOPER_DIR` and `SDKROOT` in the subprocess environment to
  // match the symlink-resolved placeholder substitutions, while preserving the
  // original `DEVELOPER_DIR` spelling so `-file-prefix-map` and
  // `-debug-prefix-map` can remap both forms if they differ.
  if (auto it = job_env_.find("DEVELOPER_DIR");
      it != job_env_.end() && !it->second.empty()) {
    original_developer_dir_ = it->second;
    std::string canonical_developer_dir = "__BAZEL_XCODE_DEVELOPER_DIR__";
    if (bazel_placeholder_substitutions_.Apply(canonical_developer_dir)) {
      it->second = std::move(canonical_developer_dir);
    }
    if (!EnsureDeveloperDirSymlink(it->second)) {
      std::exit(EXIT_FAILURE);
    }
  }
  if (auto it = job_env_.find("SDKROOT");
      it != job_env_.end() && !it->second.empty()) {
    std::string canonical_sdk_root = "__BAZEL_XCODE_SDKROOT__";
    if (bazel_placeholder_substitutions_.Apply(canonical_sdk_root)) {
      it->second = std::move(canonical_sdk_root);
    }
  }
  ProcessArguments(args);
}

int SwiftRunner::Run(std::ostream* stderr_stream, bool stdout_to_stderr) {
  int exit_code = 0;

  // Do the layering check before compilation. This gives a better error
  // message if a Swift module imports a module that depends on a Clang module
  // outside the transitive closure; otherwise the compile can fail first with
  // "cannot load underlying module for '...'."
  if (!deps_modules_path_.empty()) {
    exit_code = PerformLayeringCheck(*stderr_stream, stdout_to_stderr);
    if (exit_code != 0) {
      return exit_code;
    }
  }

  if (hermetic_pcm_) {
    auto response_file = WriteResponseFile(args_, *stderr_stream);
    if (!response_file) {
      return EXIT_FAILURE;
    }
    std::vector<std::string> spawn_args =
        ArgsWithResponseFile(tool_args_, args_, *response_file);
    exit_code = RunHermeticPcm(spawn_args, &job_env_, stderr_stream);
  } else {
    exit_code =
        SpawnJob(tool_args_, args_, &job_env_, stderr_stream, stdout_to_stderr);
  }

  if (verbose_) {
    PrintVerboseInvocation(FullArgsForDisplay(tool_args_, args_),
                           stderr_stream);
  }

  if (exit_code != 0) {
    return exit_code;
  }

  if (is_verify_ && !CreateVerifyOutputs(output_file_map_path_,
                                         emit_module_path_, stderr_stream)) {
    return EXIT_FAILURE;
  }

  if (!generated_header_rewriter_path_.empty()) {
    exit_code =
        PerformGeneratedHeaderRewriting(*stderr_stream, stdout_to_stderr);
    if (exit_code != 0) {
      return exit_code;
    }
  }

  auto enable_global_index_store = global_index_store_import_path_ != "";
  if (enable_global_index_store) {
    if (index_import_path_.empty()) {
      (*stderr_stream) << "Failed to find index-import path from runfiles\n";
      return EXIT_FAILURE;
    }

    std::ifstream output_file_map_stream(output_file_map_path_);
    nlohmann::json output_file_map;
    output_file_map_stream >> output_file_map;

    std::vector<std::string> ii_args;
    ii_args.push_back(index_import_path_);

    if (file_prefix_pwd_is_dot_) {
      ii_args.push_back("-file-prefix-map");
      ii_args.push_back(std::filesystem::current_path().string() + "=.");
    }

    for (const auto& outputs : output_file_map) {
      if (auto path = outputs.find("index-unit-output-path");
          path != outputs.end()) {
        ii_args.push_back("-import-output-file");
        ii_args.push_back(path->get<std::string>());
      }
    }

    const std::filesystem::path& exec_root = std::filesystem::current_path();
    // Copy back from the global index store to bazel's index store
    ii_args.push_back((exec_root / global_index_store_import_path_).string());
    ii_args.push_back((exec_root / index_store_path_).string());
    exit_code = RunSubProcess(ii_args, /*env=*/nullptr, stderr_stream,
                              /*stdout_to_stderr=*/true);
  }
  return exit_code;
}

bool SwiftRunner::ProcessPossibleResponseFile(
    const std::string& arg, std::function<void(const std::string&)> consumer) {
  auto path = arg.substr(1);
  std::ifstream original_file(path);

  // If we couldn't open it, maybe it's not a file; maybe it's just some other
  // argument that starts with "@" such as "@loader_path/..."
  if (!original_file.good()) {
    consumer(arg);
    return false;
  }

  std::vector<std::string> args;
  for (std::string arg_from_file; std::getline(original_file, arg_from_file);) {
    // Arguments in response files might be quoted/escaped. When forcing
    // response files, unescape them before storing them in the processed
    // argument vector.
    args.push_back(force_response_file_ ? Unescape(arg_from_file)
                                        : arg_from_file);
  }

  ParseArguments(args);
  bool changed = false;
  for (auto it = args.cbegin(); it != args.cend(); ++it) {
    changed |= ProcessArgument(it, *it, consumer);
  }

  return force_response_file_ || changed;
}

bool SwiftRunner::ProcessArgument(
    std::vector<std::string>::const_iterator& itr, const std::string& arg,
    std::function<void(const std::string&)> consumer) {
  // Response files are expanded and their contents processed recursively.
  if (arg[0] == '@') {
    return ProcessPossibleResponseFile(arg, consumer);
  }

  // Helper function for adding path remapping flags that depend on information
  // only known at execution time.
  auto add_prefix_map_flags = [&](const std::string& flag,
                                  const std::string& new_path = ".") {
    // Get the actual current working directory (the execution root), which
    // we didn't know at analysis time.
    consumer(flag);
    consumer(std::filesystem::current_path().string() + "=" + new_path);
  };

  // `-Xwrapped-swift=` arguments are consumed entirely by the worker and are
  // not passed on to the Swift tool. The flags handled below either expand
  // into real compiler flags or have execution-time side effects; flags that
  // only record state are recognized in `ParseArguments` and dropped by the
  // catch-all at the end of this block.
  absl::string_view wrapped_arg = arg;
  if (absl::ConsumePrefix(&wrapped_arg, "-Xwrapped-swift=")) {
    if (wrapped_arg == "-debug-prefix-pwd-is-dot") {
      // Replace the $PWD with . to make the paths relative to the workspace
      // without breaking hermiticity.
      add_prefix_map_flags("-debug-prefix-map");
      return true;
    }
    if (wrapped_arg == "-coverage-prefix-pwd-is-dot") {
      // Replace the $PWD with . to make the paths relative to the workspace
      // without breaking hermiticity.
      add_prefix_map_flags("-coverage-prefix-map");
      return true;
    }
    if (wrapped_arg == "-coverage-prefix-pwd-is-canonical") {
      // Replace the $PWD with the canonical (resolved) path to the source
      // root. The bazel execroot is a normal directory, but inside of it
      // there are symlinks to our source tree. This fetches the true path of
      // a known directory in order to get the actual source root of the
      // project. This should only work with sandboxing disabled.
      auto cwd = std::filesystem::current_path();
      auto target_path =
          std::filesystem::canonical(cwd / "BUILD.bazel").parent_path();
      add_prefix_map_flags("-coverage-prefix-map", target_path.string());
      return true;
    }
    if (wrapped_arg == "-file-prefix-pwd-is-dot") {
      // Replace the $PWD with . to make the paths relative to the workspace
      // without breaking hermiticity.
      file_prefix_pwd_is_dot_ = true;
      add_prefix_map_flags("-file-prefix-map");
      return true;
    }
    if (absl::ConsumePrefix(&wrapped_arg, "-resource-dir=")) {
      std::string resource_dir(wrapped_arg);
      bazel_placeholder_substitutions_.Apply(resource_dir);
      // https://github.com/swiftlang/swift/pull/92879
      consumer("-resource-dir");
      consumer(std::filesystem::absolute(resource_dir).string());
      return true;
    }
    if (absl::ConsumePrefix(&wrapped_arg, "-sdk=")) {
      std::string sdk(wrapped_arg);
      bazel_placeholder_substitutions_.Apply(sdk);
      consumer("-sdk");
      consumer(std::filesystem::absolute(sdk).string());
      return true;
    }
    if (absl::ConsumePrefix(&wrapped_arg, "-macro-expansion-dir=")) {
      std::string macro_expansion_dir(wrapped_arg);
      std::filesystem::create_directories(macro_expansion_dir);
#if __APPLE__
      job_env_["TMPDIR"] = macro_expansion_dir;
#else
      // TEMPDIR is read by C++ but not Swift. Swift requires the temprorary
      // directory to be an absolute path and otherwise fails (or ignores it
      // silently on macOS) so we need to set one that Swift does not read.
      // C++ prioritizes TMPDIR over TEMPDIR so we need to wipe out the other
      // one. The downside is that anything else reading TMPDIR will not use
      // the one potentially set by the user.
      job_env_["TEMPDIR"] = macro_expansion_dir;
      job_env_.erase("TMPDIR");
#endif
      return true;
    }
    if (wrapped_arg == "-ephemeral-module-cache") {
      // Create a temporary directory to hold the module cache, which will be
      // deleted after compilation is finished.
      auto module_cache_dir =
          TempDirectory::Create("swift_module_cache.XXXXXX");
      consumer("-module-cache-path");
      consumer(module_cache_dir->GetPath());
      temp_directories_.push_back(std::move(module_cache_dir));
      return true;
    }

    // Any other `-Xwrapped-swift=` flag was recognized for its side effects in
    // `ParseArguments` and is dropped here.
    //
    // TODO(allevato): Report that an unknown wrapper arg was found and give
    // the caller a way to exit gracefully.
    return true;
  }

  std::string new_arg = arg;
  bool changed = false;
  if (arg == "-index-store-path") {
    consumer("-index-store-path");
    ++itr;
    index_store_path_ = *itr;

    // If there was a global index store set, pass that to swiftc.
    // Otherwise, pass the users. We later copy index data onto the users.
    new_arg = global_index_store_import_path_.empty()
                  ? index_store_path_
                  : global_index_store_import_path_;
    changed = true;
  } else if (is_dump_ast_ && ArgumentEnablesWMO(arg)) {
    // WMO is invalid for -dump-ast,
    // so omit the argument that enables WMO
    return true;  // return to avoid consuming the arg
  }

  // Apply any other text substitutions needed in the argument (i.e., for
  // Apple toolchains).
  //
  // Bazel doesn't quote arguments in multi-line params files, so we need
  // to ensure that our defensive quoting kicks in if an argument contains
  // a space, even if no other changes would have been made.
  changed = bazel_placeholder_substitutions_.Apply(new_arg) || changed ||
            new_arg.find_first_of(' ') != std::string::npos;
  consumer(new_arg);
  return changed;
}

void SwiftRunner::ParseArguments(const std::vector<std::string>& args) {
  for (auto it = args.begin(); it != args.end(); ++it) {
    const std::string& arg = *it;
    absl::string_view value = arg;
    if (absl::ConsumePrefix(&value, "-Xwrapped-swift=")) {
      if (absl::ConsumePrefix(&value, "-global-index-store-import-path=")) {
        global_index_store_import_path_ = std::string(value);
      } else if (absl::ConsumePrefix(&value, "-generated-header-rewriter=")) {
        generated_header_rewriter_path_ = std::string(value);
      } else if (absl::ConsumePrefix(&value, "-tool-arg=")) {
        std::pair<std::string, std::string> arg_and_value =
            absl::StrSplit(value, absl::MaxSplits('=', 1));
        passthrough_tool_args_[arg_and_value.first].push_back(
            arg_and_value.second);
      } else if (absl::ConsumePrefix(&value, "-bazel-target-label=")) {
        target_label_ = std::string(value);
      } else if (absl::ConsumePrefix(&value, "-layering-check-deps-modules=")) {
        deps_modules_path_ = std::string(value);
      } else if (value == "-hermetic-pcm") {
        hermetic_pcm_ = true;
      } else if (absl::ConsumePrefix(
                     &value, "-explicit-compile-module-from-interface=")) {
        module_or_interface_path_ = std::string(value);
        bazel_placeholder_substitutions_.Apply(module_or_interface_path_);
      }
    } else if (arg == "-output-file-map") {
      ++it;
      output_file_map_path_ = *it;
    } else if (arg == "-dump-ast") {
      is_dump_ast_ = true;
    } else if (arg == "-verify") {
      is_verify_ = true;
    } else if (arg == "-emit-module-path") {
      ++it;
      emit_module_path_ = *it;
    } else if (arg == "-module-name") {
      ++it;
      module_name_ = *it;
    } else if (arg == "-module-alias") {
      ++it;
      std::pair<std::string, std::string> source_and_alias =
          absl::StrSplit(*it, absl::MaxSplits('=', 1));
      alias_to_source_mapping_[source_and_alias.second] =
          source_and_alias.first;
    } else if (arg == "-target") {
      ++it;
      target_triple_ = *it;
    } else if (arg == "-v") {
      verbose_ = true;
    }
  }
}

void SwiftRunner::AddOriginalDeveloperDirPrefixMaps() {
  auto developer_dir = job_env_.find("DEVELOPER_DIR");
  if (developer_dir == job_env_.end() || original_developer_dir_.empty() ||
      original_developer_dir_ == developer_dir->second) {
    return;
  }

  const std::string canonical_map =
      developer_dir->second + "=/PLACEHOLDER_DEVELOPER_DIR";
  const std::string original_map =
      original_developer_dir_ + "=/PLACEHOLDER_DEVELOPER_DIR";
  std::vector<std::string> rewritten_args;
  rewritten_args.reserve(args_.size() + 2);
  for (size_t i = 0; i < args_.size(); ++i) {
    const std::string& arg = args_[i];
    rewritten_args.push_back(arg);
    if ((arg == "-file-prefix-map" || arg == "-debug-prefix-map" ||
         arg == "-coverage-prefix-map") &&
        i + 1 < args_.size() && args_[i + 1] == canonical_map) {
      rewritten_args.push_back(args_[++i]);
      rewritten_args.push_back(arg);
      rewritten_args.push_back(original_map);
    }
  }
  args_ = std::move(rewritten_args);
}

void SwiftRunner::ProcessArguments(const std::vector<std::string>& args) {
#if __APPLE__
  // On Apple platforms, inject `/usr/bin/xcrun` in front of our command
  // invocation.
  tool_args_.push_back("/usr/bin/xcrun");
#endif

  ParseArguments(args);

  // The tool is assumed to be the first argument. Push it directly.
  auto it = args.begin();
  tool_args_.push_back(*it++);

  while (it != args.end()) {
    ProcessArgument(it, *it,
                    [&](const std::string& arg) { args_.push_back(arg); });
    ++it;
  }

#if __APPLE__
  AddOriginalDeveloperDirPrefixMaps();
#endif

  if (!module_or_interface_path_.empty()) {
    ExtractFlagsFromInterfaceFile(
        module_or_interface_path_, target_triple_,
        [&]() {
          const char* developer_dir = std::getenv("DEVELOPER_DIR");
          if (developer_dir != nullptr) return std::string(developer_dir);
          return std::string();
        },
        [&](absl::string_view arg) { args_.push_back(std::string(arg)); });
  }
}

int SwiftRunner::PerformGeneratedHeaderRewriting(std::ostream& stderr_stream,
                                                 bool stdout_to_stderr) {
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

  return SpawnJob(rewriter_tool_args, args_, /*env=*/nullptr, &stderr_stream,
                  stdout_to_stderr);
}

int SwiftRunner::PerformLayeringCheck(std::ostream& stderr_stream,
                                      bool stdout_to_stderr) {
  // Run the compiler again, this time using `-emit-imported-modules` to
  // override whatever other behavior was requested and get the list of imported
  // modules.
  // Replace only the last extension: targets named `Foo.Bar` and `Foo.Baz` in
  // the same package must not share `Foo.imported-modules`.
  std::string imported_modules_path =
      ReplaceExtension(deps_modules_path_, ".imported-modules",
                       /*all_extensions=*/false);

  std::vector<std::string> emit_imports_args;
  for (auto it = args_.begin(); it != args_.end(); ++it) {
    if (!SkipLayeringCheckIncompatibleArgs(it)) {
      emit_imports_args.push_back(*it);
    }
  }

  emit_imports_args.push_back("-emit-imported-modules");
  emit_imports_args.push_back("-o");
  emit_imports_args.push_back(imported_modules_path);
  int exit_code = SpawnJob(tool_args_, emit_imports_args, &job_env_,
                           &stderr_stream, stdout_to_stderr);
  if (exit_code != 0) {
    WithColor(stderr_stream, Color::kBoldRed) << std::endl << "error: ";
    WithColor(stderr_stream, Color::kBold)
        << "Swift compilation succeeded, but an unexpected compiler error "
           "occurred when performing the layering check.";
    stderr_stream << std::endl << std::endl;
    return exit_code;
  }

  LayeringCheckModules layering_check_modules =
      ReadLayeringCheckModules(deps_modules_path_);

  // Use a `btree_set` so that the output is automatically sorted
  // lexicographically.
  absl::btree_set<std::string> missing_deps;
  absl::btree_set<std::string> imported_modules;
  std::ifstream imported_modules_stream(imported_modules_path);
  std::string module_name;
  auto diagnostic_module_name = [this](const std::string& module_name) {
    // Swift's `-emit-imported-modules` output reports resolved aliased module
    // names. Map them back to the names users write in source before reporting
    // diagnostics.
    if (auto alias_and_source_name = alias_to_source_mapping_.find(module_name);
        alias_and_source_name != alias_to_source_mapping_.end()) {
      return alias_and_source_name->second;
    }
    return module_name;
  };

  while (std::getline(imported_modules_stream, module_name)) {
    imported_modules.insert(module_name);

    // A module can import itself when the Swift module has an underlying Clang
    // module, such as with `@_exported import X` in a Swift overlay for X.
    if (module_name != module_name_ &&
        !IsModuleIgnorableForLayeringCheck(module_name) &&
        layering_check_modules.transitive_modules.contains(module_name) &&
        !layering_check_modules.direct_modules.contains(module_name)) {
      auto labels = layering_check_modules.labels.find(module_name);
      if (labels != layering_check_modules.labels.end()) {
        for (const std::string& label : labels->second) {
          missing_deps.insert(absl::Substitute(
              "$0 ($1)", diagnostic_module_name(module_name), label));
        }
      } else {
        missing_deps.insert(diagnostic_module_name(module_name));
      }
    }
  }

  absl::btree_set<std::string> unused_deps;
  for (const auto& direct_module_group :
       layering_check_modules.direct_module_groups_to_check) {
    bool has_checkable_module = false;
    bool has_imported_module = false;
    absl::btree_set<std::string> unused_modules_in_group;
    for (const std::string& module_name : direct_module_group) {
      if (module_name == module_name_ ||
          IsModuleIgnorableForLayeringCheck(module_name)) {
        continue;
      }

      has_checkable_module = true;
      unused_modules_in_group.insert(diagnostic_module_name(module_name));
      if (imported_modules.contains(module_name)) {
        has_imported_module = true;
      }
    }

    if (has_checkable_module && !has_imported_module) {
      unused_deps.insert(unused_modules_in_group.begin(),
                         unused_modules_in_group.end());
    }
  }

  if (!missing_deps.empty()) {
    stderr_stream << std::endl;
    WithColor(stderr_stream, Color::kBoldRed) << "error: ";
    WithColor(stderr_stream, Color::kBold) << "Layering violation in ";
    WithColor(stderr_stream, Color::kBoldGreen) << target_label_ << std::endl;
    stderr_stream
        << "The following modules were imported, but they are not direct "
        << "dependencies of the target:" << std::endl
        << std::endl;

    for (const std::string& module_name : missing_deps) {
      stderr_stream << "    " << module_name << std::endl;
    }
    stderr_stream << std::endl;

    WithColor(stderr_stream, Color::kBold)
        << "Please add the correct 'deps' to " << target_label_
        << " to import those modules." << std::endl;
  }

  if (!unused_deps.empty()) {
    stderr_stream << std::endl;
    WithColor(stderr_stream, Color::kBoldRed) << "error: ";
    WithColor(stderr_stream, Color::kBold) << "Unused dependencies in ";
    WithColor(stderr_stream, Color::kBoldGreen) << target_label_ << std::endl;
    stderr_stream
        << "The following modules are provided by direct dependencies, but "
        << "they were not imported:" << std::endl
        << std::endl;

    for (const std::string& module_name : unused_deps) {
      stderr_stream << "    " << module_name << std::endl;
    }
    stderr_stream << std::endl;

    WithColor(stderr_stream, Color::kBold)
        << "Please remove the unused 'deps' from " << target_label_ << "."
        << std::endl;
  }

  if (!missing_deps.empty() || !unused_deps.empty()) {
    return 1;
  }

  return 0;
}
