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

#ifndef BUILD_BAZEL_RULES_SWIFT_TOOLS_WORKER_SWIFT_RUNNER_H_
#define BUILD_BAZEL_RULES_SWIFT_TOOLS_WORKER_SWIFT_RUNNER_H_

#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "absl/container/flat_hash_map.h"
#include "tools/common/bazel_substitutions.h"
#include "tools/common/temp_file.h"

// Returns true if the given command line argument enables whole-module
// optimization in the compiler.
extern bool ArgumentEnablesWMO(const std::string& arg);

// Quotes an argument for a response file. On Windows the Swift tools use the
// Microsoft C runtime rules, where a backslash only escapes before a quote.
std::string QuoteForResponseFile(const std::string& arg);

// Handles spawning the Swift compiler driver, making any required substitutions
// of the command line arguments (for example, Bazel's magic Xcode placeholder
// strings).
//
// The first argument in the list passed to the spawner should be the Swift
// tool that should be invoked (for example, "swiftc"). This spawner also
// recognizes special arguments of the form `-Xwrapped-swift=<arg>`. Arguments
// of this form are consumed entirely by this wrapper and are not passed down to
// the Swift tool (however, they may add normal arguments that will be passed).
//
// The following spawner-specific arguments are supported:
//
// -Xwrapped-swift=-debug-prefix-pwd-is-dot
//     When specified, the Swift compiler will be directed to remap the current
//     directory's path to the string "." in debug info. This remapping must be
//     applied here because we do not know the current working directory at
//     analysis time when the argument list is constructed.
//
// -Xwrapped-swift=-file-prefix-pwd-is-dot
//     When specified, the Swift compiler will be directed to remap the current
//     directory's path to the string "." in debug, coverage, and index info.
//     This remapping must be applied here because we do not know the current
//     working directory at analysis time when the argument list is constructed.
//
// -Xwrapped-swift=-resource-dir=<path>
//     Passes the resource directory as an absolute path, resolved against the
//     execution root, to work around
//     https://github.com/swiftlang/swift/pull/92879
//
// -Xwrapped-swift=-sdk=<path>
//     Passes the SDK root as an absolute path, resolved against the execution
//     root, after applying placeholder substitutions.
//
// -Xwrapped-swift=-ephemeral-module-cache
//     When specified, the spawner will create a new temporary directory, pass
//     that to the Swift compiler using `-module-cache-path`, and then delete
//     the directory afterwards. This should resolve issues where the module
//     cache state is not refreshed correctly in all situations, which
//     sometimes results in hard-to-diagnose crashes in `swiftc`.
//
// -Xwrapped-swift=-enable-incremental-file-hashing
//     Indicates that the toolchain supports incremental file hashing. The
//     persistent worker enables it only for incremental compilations. Other
//     invocations consume this argument.
class SwiftRunner {
 public:
  // Create a new spawner that launches a Swift tool with the given arguments.
  // The first argument is assumed to be that tool. If force_response_file is
  // true, then readable response files are flattened so their arguments are
  // written into the response file created when the job is spawned.
  SwiftRunner(const std::vector<std::string>& args,
              std::string index_import_path, bool force_response_file = false);

  // Run the Swift compiler, redirecting stderr to the specified stream. If
  // stdout_to_stderr is true, then stdout is also redirected to that stream.
  int Run(std::ostream* stderr_stream, bool stdout_to_stderr = false);

  // The following members are only public for testing purposes.
  const std::vector<std::string>& GetArgs() const { return args_; }
  const std::map<std::string, std::string>& GetJobEnv() const {
    return job_env_;
  }

 private:
  // Processes an argument that looks like it might be a response file (i.e., it
  // begins with '@') and returns true if the argument(s) passed to the consumer
  // were different than "arg").
  //
  // If the argument is not actually a response file (i.e., it begins with '@'
  // but the file cannot be read), then it is passed directly to the consumer
  // and this method returns false. Otherwise, if the response file could be
  // read, this method's behavior depends on a few factors:
  //
  // - If the spawner is forcing response files, then the arguments in this
  //   response file are read and processed and sent directly to the consumer.
  //   In other words, they will be rewritten into that new response file
  //   directly, rather than being kept in their own separate response file.
  //   This is because there is no reason to maintain the original and multiple
  //   response files at this stage of processing. In this case, the function
  //   returns true.
  //
  // - If the spawner is not forcing response files, then the arguments in this
  //   response file are read, processed, and sent directly to the consumer.
  //   The method returns true if any argument changed.
  bool ProcessPossibleResponseFile(
      const std::string& arg, std::function<void(const std::string&)> consumer);

  // Applies substitutions for a single argument and passes the new arguments
  // (or the original, if no substitution was needed) to the consumer. Returns
  // true if any substitutions were made (that is, if the arguments passed to
  // the consumer were anything different than "arg").
  //
  // This method has file system side effects, creating temporary files and
  // directories as needed for a particular substitution.
  bool ProcessArgument(std::vector<std::string>::const_iterator& itr,
                       const std::string& arg,
                       std::function<void(const std::string&)> consumer);

  // Collects state before rewriting arguments so later flags can affect
  // earlier ones, such as -dump-ast disabling whole-module optimization.
  void ParseArguments(const std::vector<std::string>& args);

  // Applies substitutions to the given command line arguments and populates the
  // `tool_args_` and `args_` vectors.
  void ProcessArguments(const std::vector<std::string>& args);

  void AddOriginalDeveloperDirPrefixMaps();

  // Spawns the generated header rewriter to perform any desired transformations
  // on the Clang header emitted from a Swift compilation.
  int PerformGeneratedHeaderRewriting(std::ostream& stderr_stream,
                                      bool stdout_to_stderr);

  // Performs a layering check for the compilation, comparing the modules that
  // were imported by Swift code being compiled to the list of dependencies
  // declared in the build graph.
  int PerformLayeringCheck(std::ostream& stderr_stream, bool stdout_to_stderr);

  // A mapping of Bazel placeholder strings to the actual paths that should be
  // substituted for them. Supports Xcode resolution on Apple OSes.
  bazel_rules_swift::BazelPlaceholderSubstitutions
      bazel_placeholder_substitutions_;

  // The portion of the command line that indicates which tool should be
  // spawned; that is, the name/path of the binary, possibly preceded by `xcrun`
  // on Apple platforms. This part of the path should never be written into a
  // response file.
  std::vector<std::string> tool_args_;

  // The arguments, post-substitution, passed to the spawner. This does not
  // include the binary path, and may be written into a response file.
  std::vector<std::string> args_;

  // The environment that should be passed to the original job (but not to other
  // jobs spawned by the worker, such as the generated header rewriter or the
  // emit-imports job).
  std::map<std::string, std::string> job_env_;

  // The un-canonicalized `DEVELOPER_DIR` value from the incoming job
  // environment, preserved so prefix-map flags can remap both the canonical
  // path and any symlinked spelling when they differ.
  std::string original_developer_dir_;

  // The path to the index-import binary.
  std::string index_import_path_;

  // Temporary files (e.g., rewritten response files) that should be cleaned up
  // after the driver has terminated.
  std::vector<std::unique_ptr<TempFile>> temp_files_;

  // Temporary directories (e.g., ephemeral module cache) that should be cleaned
  // up after the driver has terminated.
  std::vector<std::unique_ptr<TempDirectory>> temp_directories_;

  // Whether readable input response files should be flattened into the response
  // file created when spawning the Swift job.
  bool force_response_file_;

  // Whether the invocation is being used to dump ast files.
  // This is used to avoid implicitly adding incompatible flags.
  bool is_dump_ast_;

  // Whether this is a frontend diagnostic verification invocation.
  bool is_verify_;

  // Whether `-file-prefix-map PWD=.` is set.
  bool file_prefix_pwd_is_dot_;

  // The path to the generated header rewriter tool, if one is being used for
  // this compilation.
  std::string generated_header_rewriter_path_;

  // A map containing arguments that should be passed through to additional
  // tools that support them. Each key in the map represents the name of a
  // recognized tool.
  absl::flat_hash_map<std::string, std::vector<std::string>>
      passthrough_tool_args_;

  // The Bazel target label that spawned the worker request, which can be used
  // in custom diagnostic messages printed by the worker.
  std::string target_label_;

  // The path to a file generated by the build rules that contains the list of
  // module names and Bazel labels for dependencies of the compiled code. This
  // is used by layering checks to determine the set of modules that the code is
  // actually allowed to import.
  std::string deps_modules_path_;

  // The name of the module currently being compiled.
  std::string module_name_;

  // Inverse mapping of module aliases passed to the compiler. `-module-alias`
  // takes an argument of the form `source=alias`; layering checks report the
  // resolved alias, but diagnostics should print the source name users import.
  absl::flat_hash_map<std::string, std::string> alias_to_source_mapping_;

  // The path of the output map file
  std::string output_file_map_path_;

  // The path where the Swift module will be written.
  std::string emit_module_path_;

  // The index store path argument passed to the runner
  std::string index_store_path_;

  // The target triple of the current compilation.
  std::string target_triple_;

  // The path to either the `.swiftinterface` file to compile or to a
  // `.swiftmodule` directory in which the worker will infer the interface file
  // to compile.
  std::string module_or_interface_path_;

  // The path of the global index store  when using
  // swift.use_global_index_store. When set, this is passed to `swiftc` as the
  // `-index-store-path`. After running `swiftc` `index-import` copies relevant
  // index outputs into the `index_store_path` to integrate outputs with Bazel.
  std::string global_index_store_import_path_;

  // Whether `-Xwrapped-swift=-hermetic-pcm` was passed
  bool hermetic_pcm_;

  // Whether `-v` was passed.
  bool verbose_;
};

#endif  // BUILD_BAZEL_RULES_SWIFT_TOOLS_WORKER_SWIFT_RUNNER_H_
