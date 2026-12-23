// Copyright 2026 The Bazel Authors. All rights reserved.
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

#include <sys/stat.h>
#include <unistd.h>

#include <fstream>
#include <iterator>
#include <memory>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include "testing/base/public/gmock.h"
#include "testing/base/public/gunit.h"
#include "absl/container/flat_hash_map.h"
#include "absl/strings/str_cat.h"
#include "absl/strings/string_view.h"
#include "tools/common/file_system.h"
#include "tools/common/temp_file.h"

namespace bazel_rules_swift {
namespace {

using ::testing::Contains;
using ::testing::ElementsAre;
using ::testing::Eq;
using ::testing::HasSubstr;
using ::testing::Not;
using ::testing::Pair;
using ::testing::StartsWith;
using ::testing::UnorderedElementsAre;

std::string GetCurrentDirectoryForTest() { return "/execroot"; }

constexpr char kFallbackTmpDir[] = "bazel-out/_swift_worker_tmp";
constexpr char kEphemeralModuleCacheDir[] =
    "bazel-out/_swift_worker_module_cache";

absl::flat_hash_map<std::string, std::string> GetJobEnvForTest() {
  return {{"DEVELOPER_DIR", "/developer"}, {"SDKROOT", "/sdk"}};
}

TEST(SwiftRunnerTest, ToolArgs) {
  SwiftRunner runner({"swiftc", "main.swift"});
  EXPECT_THAT(runner.GetToolArgs(), ElementsAre(
#if __APPLE__
                                        "/usr/bin/xcrun",
#endif
                                        "swiftc"));
}

TEST(SwiftRunnerTest, ArgsProcessingToolsDirectory) {
  SwiftRunner runner({"swiftc", "-tools-directory", "some/relative/path"},
                     /*force_response_file=*/false,
                     /*get_current_directory=*/GetCurrentDirectoryForTest);
  EXPECT_THAT(runner.GetArgs(),
              ElementsAre("-tools-directory", "/execroot/some/relative/path"));
}

TEST(SwiftRunnerTest, ArgsProcessingTarget) {
  SwiftRunner runner({"swiftc", "-target", "arm64-apple-macos26.0"});
  EXPECT_THAT(runner.GetTargetTriple(), Eq("arm64-apple-macos26.0"));
}

TEST(SwiftRunnerTest, ArgsProcessingModuleName) {
  SwiftRunner runner({"swiftc", "-module-name", "MyModule"});
  EXPECT_THAT(runner.GetModuleName(), Eq("MyModule"));
}

TEST(SwiftRunnerTest, ArgsProcessingModuleAlias) {
  SwiftRunner runner({"swiftc", "-module-alias", "source=alias",
                      "-module-alias", "other_source=other_alias"});
  EXPECT_THAT(runner.GetAliasToSourceMapping(),
              UnorderedElementsAre(Pair("alias", "source"),
                                   Pair("other_alias", "other_source")));
}

TEST(SwiftRunnerTest, ArgsProcessingBazelTargetLabel) {
  SwiftRunner runner(
      {"swiftc", "-Xwrapped-swift=-bazel-target-label=//some:target"});
  EXPECT_THAT(runner.GetTargetLabel(), Eq("//some:target"));
}

TEST(SwiftRunnerTest, ArgsProcessingDebugPrefixPwdIsDot) {
  SwiftRunner runner({"swiftc", "-Xwrapped-swift=-debug-prefix-pwd-is-dot"},
                     /*force_response_file=*/false,
                     /*get_current_directory=*/GetCurrentDirectoryForTest,
                     /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(runner.GetArgs(),
              ElementsAre("-debug-prefix-map", "/execroot=."
#if __APPLE__
                          ,
                          "-debug-prefix-map", "/developer=/DEVELOPER_DIR"
#endif
                          ));
}

TEST(SwiftRunnerTest, ArgsProcessingFilePrefixPwdIsDot) {
  SwiftRunner runner({"swiftc", "-Xwrapped-swift=-file-prefix-pwd-is-dot"},
                     /*force_response_file=*/false,
                     /*get_current_directory=*/GetCurrentDirectoryForTest,
                     /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(runner.GetArgs(),
              ElementsAre("-file-prefix-map", "/execroot=."
#if __APPLE__
                          ,
                          "-file-prefix-map", "/developer=/DEVELOPER_DIR"
#endif
                          ));
}

TEST(SwiftRunnerTest,
     CanonicalizesSymlinkedDeveloperDirAndSdkRootInEnvArgsAndPrefixMap) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("runner_symlink_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string real_developer_dir =
      absl::StrCat(temp_dir->GetPath(), "/Xcode_27.1.0.app/Contents/Developer");
  std::string real_sdk_root =
      absl::StrCat(real_developer_dir, "/Platforms/MacOSX.platform/MacOSX.sdk");
  ASSERT_TRUE(MakeDirs(real_sdk_root, S_IRWXU).ok());

  std::string symlink_xcode_app =
      absl::StrCat(temp_dir->GetPath(), "/Xcode_27.1.0.27A9275.app");
  std::filesystem::create_directory_symlink(
      absl::StrCat(temp_dir->GetPath(), "/Xcode_27.1.0.app"),
      symlink_xcode_app);

  std::string symlink_developer_dir =
      absl::StrCat(symlink_xcode_app, "/Contents/Developer");
  std::string symlink_sdk_root = absl::StrCat(
      symlink_developer_dir, "/Platforms/MacOSX.platform/MacOSX.sdk");

  std::string canonical_developer_dir =
      std::filesystem::canonical(real_developer_dir).string();
  std::string canonical_sdk_root =
      std::filesystem::canonical(real_sdk_root).string();

  absl::flat_hash_map<std::string, std::string> env = {
      {"DEVELOPER_DIR", symlink_developer_dir},
      {"SDKROOT", symlink_sdk_root},
  };
  SwiftRunner runner(
      {
          "swiftc",
          "-Xwrapped-swift=-file-prefix-pwd-is-dot",
          "__BAZEL_XCODE_DEVELOPER_DIR__/Toolchains",
          "-sdk",
          "__BAZEL_XCODE_SDKROOT__",
      },
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/env);

  EXPECT_THAT(runner.GetJobEnv(),
              Contains(Pair("DEVELOPER_DIR", canonical_developer_dir)));
  EXPECT_THAT(runner.GetJobEnv(),
              Contains(Pair("SDKROOT", canonical_sdk_root)));
  EXPECT_THAT(
      runner.GetArgs(),
      ElementsAre("-file-prefix-map", "/execroot=.",
#if __APPLE__
                  "-file-prefix-map",
                  absl::StrCat(canonical_developer_dir, "=/DEVELOPER_DIR"),
                  "-file-prefix-map",
                  absl::StrCat(symlink_developer_dir, "=/DEVELOPER_DIR"),
#endif
                  absl::StrCat(canonical_developer_dir, "/Toolchains"), "-sdk",
                  canonical_sdk_root));
}

TEST(SwiftRunnerTest, ArgsProcessingMacroExpansionDir) {
  SwiftRunner runner(
      {"swiftc", "-Xwrapped-swift=-macro-expansion-dir=some/relative/path"},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(runner.GetJobEnv(),
              Contains(Pair("TMPDIR", "/execroot/some/relative/path")));
  EXPECT_THAT(runner.GetMacroExpansionDir(), Eq("some/relative/path"));
}

TEST(SwiftRunnerTest, JobEnvTmpdirWithMacroExpansionDir) {
  SwiftRunner runner(
      {"swiftc", "-Xwrapped-swift=-macro-expansion-dir=foo"},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(runner.GetJobEnv(), Contains(Pair("TMPDIR", "/execroot/foo")));
  EXPECT_THAT(runner.GetMacroExpansionDir(), Eq("foo"));
}

TEST(SwiftRunnerTest, JobEnvTmpdirWithoutMacroExpansionDir) {
  SwiftRunner runner(
      {"swiftc", "main.swift"},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(
      runner.GetJobEnv(),
      Contains(Pair("TMPDIR", absl::StrCat("/execroot/", kFallbackTmpDir))));
  EXPECT_THAT(runner.GetMacroExpansionDir(), Eq(""));
}

TEST(SwiftRunnerTest, JobEnvTmpdirOverridesHostTmpdirWhenMacroExpansionDirOmitted) {
  absl::flat_hash_map<std::string, std::string> env = {
      {"TMPDIR", "/var/folders/host_tmp"}};
  SwiftRunner runner(
      {"swiftc", "main.swift"},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/env);
  EXPECT_THAT(
      runner.GetJobEnv(),
      Contains(Pair("TMPDIR", absl::StrCat("/execroot/", kFallbackTmpDir))));
}

TEST(SwiftRunnerTest, RemapMacroExpansionPathsReplacesCwdWithDot) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("macro_expansion_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string sub_dir = absl::StrCat(temp_dir->GetPath(), "/sub/dir");
  ASSERT_TRUE(MakeDirs(sub_dir, S_IRWXU).ok());

  std::string file1_path = absl::StrCat(temp_dir->GetPath(), "/file1.swift");
  std::string file1_content =
      "// original-source-range: /execroot/bazel-out/foo/bar.swift:1:2\n";
  {
    std::ofstream f(file1_path);
    f << file1_content;
  }

  std::string file2_path = absl::StrCat(sub_dir, "/file2.swift");
  std::string file2_content =
      "// original-source-range: some/relative/path.swift:10:20\n";
  {
    std::ofstream f(file2_path);
    f << file2_content;
  }

  std::string file3_path = absl::StrCat(sub_dir, "/file3.swift");
  std::string file3_content = "prefix /execroot/a middle /execroot/b suffix\n";
  {
    std::ofstream f(file3_path);
    f << file3_content;
  }

  SwiftRunner runner(
      {"swiftc", absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                              temp_dir->GetPath())},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());

  runner.RemapMacroExpansionPaths();

  auto ReadFile = [](const std::string& path) {
    std::ifstream f(path);
    return std::string((std::istreambuf_iterator<char>(f)),
                       std::istreambuf_iterator<char>());
  };

  EXPECT_EQ(ReadFile(file1_path),
            "// original-source-range: ./bazel-out/foo/bar.swift:1:2\n");
  EXPECT_EQ(ReadFile(file2_path), file2_content);
  EXPECT_EQ(ReadFile(file3_path), "prefix ./a middle ./b suffix\n");
}

TEST(SwiftRunnerTest,
     CleanMacroExpansionDirRemovesNonGeneratedSourcesEntries) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("macro_expansion_clean_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string generated_dir =
      absl::StrCat(temp_dir->GetPath(), "/swift-generated-sources");
  ASSERT_TRUE(MakeDirs(generated_dir, S_IRWXU).ok());
  std::string macro_file =
      absl::StrCat(generated_dir, "/@__swiftmacro_foo.swift");
  {
    std::ofstream f(macro_file);
    f << "// expanded macro\n";
  }

  std::string leaked_tmp_dir =
      absl::StrCat(temp_dir->GetPath(), "/TemporaryDirectory.dmUrYM");
  ASSERT_TRUE(MakeDirs(leaked_tmp_dir, S_IRWXU).ok());
  {
    std::ofstream f(absl::StrCat(leaked_tmp_dir, "/supplementaryOutputs-1"));
    f << "outputs\n";
  }

  std::string stray_file = absl::StrCat(temp_dir->GetPath(), "/stray.tmp");
  {
    std::ofstream f(stray_file);
    f << "scratch\n";
  }

  SwiftRunner runner(
      {"swiftc", absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                              temp_dir->GetPath())},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());

  runner.CleanMacroExpansionDir();

  EXPECT_TRUE(PathExists(temp_dir->GetPath()));
  EXPECT_TRUE(PathExists(generated_dir));
  EXPECT_TRUE(PathExists(macro_file));
  EXPECT_FALSE(PathExists(leaked_tmp_dir));
  EXPECT_FALSE(PathExists(stray_file));
}

TEST(CompilationPlanTest, ModuleJobs) {
  std::string driver_output =
      "swift-frontend -emit-module -o MyModule.swiftmodule MyModule.swift\n"
      "swift-frontend -c -o MyModule.o MyModule.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(plan.ModuleJobs(),
              ElementsAre("swift-frontend -emit-module -o MyModule.swiftmodule "
                          "MyModule.swift"));
}

TEST(CompilationPlanTest,
     ModuleJobsStripsSkipNonInlinableFunctionBodiesWhenRequested) {
  std::string driver_output =
      "swift-frontend -frontend -emit-module "
      "-experimental-skip-non-inlinable-function-bodies-without-types "
      "-o Swift.swiftmodule Swift.swift\n"
      "swift-frontend -frontend -c -o Swift.o Swift.swift\n";
  CompilationPlan default_plan(driver_output);
  EXPECT_THAT(
      default_plan.ModuleJobs(),
      ElementsAre("swift-frontend -frontend -emit-module "
                  "-experimental-skip-non-inlinable-function-bodies-without-"
                  "types -o Swift.swiftmodule Swift.swift"));

  CompilationPlan stripped_plan(
      driver_output, /*disable_skip_non_inlinable_function_bodies=*/true);
  EXPECT_THAT(stripped_plan.ModuleJobs(),
              ElementsAre("swift-frontend -frontend -emit-module -o "
                          "Swift.swiftmodule Swift.swift"));
}

TEST(SwiftRunnerTest,
     ArgsProcessingDisableSkipNonInlinableFunctionBodiesWithoutTypes) {
  SwiftRunner default_runner({"swiftc", "main.swift"});
  EXPECT_FALSE(default_runner.GetDisableSkipNonInlinableFunctionBodies());

  SwiftRunner disabled_runner(
      {"swiftc",
       "-Xwrapped-swift=-disable-experimental-skip-non-inlinable-function-"
       "bodies-without-types",
       "main.swift"});
  EXPECT_TRUE(disabled_runner.GetDisableSkipNonInlinableFunctionBodies());
  EXPECT_THAT(disabled_runner.GetArgs(), ElementsAre("main.swift"));
}

TEST(CompilationPlanTest, CodegenJobsEmptyReturnsAll) {
  std::string driver_output =
      "swift-frontend -emit-module -o MyModule.swiftmodule MyModule.swift\n"
      "swift-frontend -c -o MyModule.o MyModule.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(plan.CodegenJobsForOutputs({}),
              ElementsAre("swift-frontend -c -o MyModule.o MyModule.swift"));
}

TEST(CompilationPlanTest, CodegenJobsForOutputs_ExactMatch) {
  std::string driver_output =
      "swift-frontend -c -o path/to/a.o a.swift\n"
      "swift-frontend -c -o path/to/b.o b.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(plan.CodegenJobsForOutputs({"path/to/a.o"}),
              ElementsAre("swift-frontend -c -o path/to/a.o a.swift"));
}

TEST(CompilationPlanTest, CodegenJobsForOutputs_DirectoryMatch) {
  std::string driver_output =
      "swift-frontend -c -o path/to/dir.o/a.o a.swift\n"
      "swift-frontend -c -o path/to/dir.o/b.o b.swift\n"
      "swift-frontend -c -o path/to/other.o other.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(
      plan.CodegenJobsForOutputs({"path/to/dir.o"}),
      UnorderedElementsAre("swift-frontend -c -o path/to/dir.o/a.o a.swift",
                           "swift-frontend -c -o path/to/dir.o/b.o b.swift"));
}

TEST(CompilationPlanTest, CodegenJobsForOutputs_DirectoryMatchTrailingSlash) {
  std::string driver_output =
      "swift-frontend -c -o path/to/dir.o/a.o a.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(plan.CodegenJobsForOutputs({"path/to/dir.o/"}),
              ElementsAre("swift-frontend -c -o path/to/dir.o/a.o a.swift"));
}

TEST(CompilationPlanTest, CodegenJobsForOutputs_DirectorySubstringProtection) {
  std::string driver_output =
      "swift-frontend -c -o path/to/dir.o/a.o a.swift\n"
      "swift-frontend -c -o path/to/dir.o_other/b.o b.swift\n"
      "swift-frontend -c -o path/to_dir.o/c.o c.swift\n";
  CompilationPlan plan(driver_output);

  EXPECT_THAT(plan.CodegenJobsForOutputs({"dir.o"}),
              ElementsAre("swift-frontend -c -o path/to/dir.o/a.o a.swift"));
}

TEST(CompilationPlanTest,
     StripsResponseFileExpansionCommentsAndHandlesQuotedAndSilIrOutputs) {
  std::string driver_output =
      "swift-frontend @/tmp/module.resp # -emit-module -o MyMod.swiftmodule\n"
      "swift-frontend @/tmp/codegen1.resp # -c -o 'dir with spaces/a.o' "
      "a.swift\n"
      "swift-frontend -emit-sil -sil-output-path out/b.sil b.swift\n"
      "swift-frontend -emit-ir -ir-output-path out/c.ll c.swift\n";
  CompilationPlan plan(driver_output);
  EXPECT_THAT(plan.ModuleJobs(),
              ElementsAre("swift-frontend @/tmp/module.resp"));
  EXPECT_THAT(plan.CodegenJobsForOutputs({"dir with spaces/a.o"}),
              ElementsAre("swift-frontend @/tmp/codegen1.resp"));
  EXPECT_THAT(
      plan.CodegenJobsForOutputs({"out/b.sil"}),
      ElementsAre(
          "swift-frontend -emit-sil -sil-output-path out/b.sil b.swift"));
  EXPECT_THAT(
      plan.CodegenJobsForOutputs({"out/c.ll"}),
      ElementsAre("swift-frontend -emit-ir -ir-output-path out/c.ll c.swift"));
}

TEST(SwiftRunnerTest, ArgsProcessingAdditionalWrapperFlagsAndPlaceholders) {
  std::string cache_dir_path;
  {
    SwiftRunner runner(
        {
            "swiftc",
            "-Xwrapped-swift=-warning-as-error=diag_one",
            "-Xwrapped-swift=-warning-as-error=diag_two",
            "-Xwrapped-swift=-layering-check-deps-modules=pkg/tgt.deps-modules",
            "-Xwrapped-swift=-generated-header-rewriter=bin/rewriter",
            "-Xwrapped-swift=-tool-arg=generated_header_rewriter=--rewrite-foo",
            "-Xwrapped-swift=-tool-arg=generated_header_rewriter=--rewrite-bar",
            "-Xwrapped-swift=-ephemeral-module-cache",
            "__BAZEL_XCODE_DEVELOPER_DIR__/Toolchains",
            "-sdk",
            "__BAZEL_XCODE_SDKROOT__",
        },
        /*force_response_file=*/false,
        /*get_current_directory=*/GetCurrentDirectoryForTest,
        /*job_env=*/GetJobEnvForTest());

    EXPECT_THAT(runner.GetWarningsAsErrors(),
                UnorderedElementsAre("diag_one", "diag_two"));
    EXPECT_THAT(runner.GetDepsModulesPath(), Eq("pkg/tgt.deps-modules"));
    EXPECT_THAT(runner.GetGeneratedHeaderRewriterPath(), Eq("bin/rewriter"));
    EXPECT_THAT(runner.GetPassthroughToolArgs(),
                UnorderedElementsAre(
                    Pair("generated_header_rewriter",
                         ElementsAre("--rewrite-foo", "--rewrite-bar"))));

    ASSERT_THAT(runner.GetArgs().size(), Eq(5));
    EXPECT_THAT(runner.GetArgs()[0], Eq("-module-cache-path"));
    cache_dir_path = runner.GetArgs()[1];
    EXPECT_THAT(cache_dir_path,
                StartsWith(absl::StrCat(kEphemeralModuleCacheDir, "/")));
    EXPECT_THAT(runner.GetArgs()[2], Eq("/developer/Toolchains"));
    EXPECT_THAT(runner.GetArgs()[3], Eq("-sdk"));
    EXPECT_THAT(runner.GetArgs()[4], Eq("/sdk"));
  }
  EXPECT_FALSE(PathExists(cache_dir_path));
}

TEST(SwiftRunnerTest, EphemeralModuleCachePathIsDeterministicPerAction) {
  std::vector<std::string> args_a = {
      "swiftc", "-Xwrapped-swift=-ephemeral-module-cache",
      "@bazel-out/k8-fastbuild/bin/pkg/a.params"};
  std::vector<std::string> args_b = {
      "swiftc", "-Xwrapped-swift=-ephemeral-module-cache",
      "@bazel-out/k8-fastbuild/bin/pkg/b.params"};

  SwiftRunner runner_a1(args_a, /*force_response_file=*/false,
                        /*get_current_directory=*/GetCurrentDirectoryForTest,
                        /*job_env=*/GetJobEnvForTest());
  SwiftRunner runner_a2(args_a, /*force_response_file=*/false,
                        /*get_current_directory=*/GetCurrentDirectoryForTest,
                        /*job_env=*/GetJobEnvForTest());
  SwiftRunner runner_b(args_b, /*force_response_file=*/false,
                       /*get_current_directory=*/GetCurrentDirectoryForTest,
                       /*job_env=*/GetJobEnvForTest());

  ASSERT_THAT(runner_a1.GetArgs().size(), Eq(3));
  ASSERT_THAT(runner_a2.GetArgs().size(), Eq(3));
  ASSERT_THAT(runner_b.GetArgs().size(), Eq(3));

  EXPECT_THAT(runner_a1.GetArgs()[1], Eq(runner_a2.GetArgs()[1]));
  EXPECT_NE(runner_a1.GetArgs()[1], runner_b.GetArgs()[1]);
  EXPECT_THAT(runner_a1.GetArgs()[1],
              StartsWith(absl::StrCat(kEphemeralModuleCacheDir, "/")));
}

TEST(SwiftRunnerTest, ResponseFileProcessingForcedAndUnforced) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("resp_file_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string forced_resp_path =
      absl::StrCat(temp_dir->GetPath(), "/forced.params");
  {
    std::ofstream out(forced_resp_path);
    out << "\"-module-name\"\n"
        << "\"My\\\"Quoted\\\\Mod\"\n"
        << "\"-tools-directory\"\n"
        << "\"rel/tools\"\n"
        << "\"-Xwrapped-swift=-warning-as-error=forced_diag\"\n"
        << "file\\ with\\ spaces.swift\n";
  }

  SwiftRunner forced_runner(
      {"swiftc", absl::StrCat("@", forced_resp_path)},
      /*force_response_file=*/true,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(forced_runner.GetModuleName(), Eq("My\"Quoted\\Mod"));
  EXPECT_THAT(forced_runner.GetWarningsAsErrors(), ElementsAre("forced_diag"));
  EXPECT_THAT(forced_runner.GetArgs(),
              ElementsAre("-module-name", "My\"Quoted\\Mod", "-tools-directory",
                          "/execroot/rel/tools", "file with spaces.swift"));

  std::string unforced_resp_path =
      absl::StrCat(temp_dir->GetPath(), "/unforced.params");
  {
    std::ofstream out(unforced_resp_path);
    out << "-module-name\n"
        << "UnforcedMod\n"
        << "-tools-directory\n"
        << "rel/tools\n"
        << "-Xwrapped-swift=-bazel-target-label=//pkg:unforced\n"
        << "main.swift\n";
  }

  SwiftRunner unforced_runner(
      {"swiftc", absl::StrCat("@", unforced_resp_path),
       "@/nonexistent/response_file.params"},
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(unforced_runner.GetModuleName(), Eq("UnforcedMod"));
  EXPECT_THAT(unforced_runner.GetTargetLabel(), Eq("//pkg:unforced"));
  EXPECT_THAT(unforced_runner.GetArgs(),
              ElementsAre("-module-name", "UnforcedMod", "-tools-directory",
                          "/execroot/rel/tools", "main.swift",
                          "@/nonexistent/response_file.params"));
}

TEST(SwiftRunnerTest, CompileModuleFromInterfaceDirectAndInferred) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("swiftinterface_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string swiftmodule_dir =
      absl::StrCat(temp_dir->GetPath(), "/Foo.swiftmodule");
  ASSERT_TRUE(MakeDirs(swiftmodule_dir, S_IRWXU).ok());

  std::string arm64e_interface =
      absl::StrCat(swiftmodule_dir, "/arm64e-apple-macos.swiftinterface");
  {
    std::ofstream out(arm64e_interface);
    out << "// swift-interface-format-version: 1.0\n"
        << "// swift-module-flags: -target arm64e-apple-macos13.0 "
           "-enable-library-evolution -O -module-name Foo\n"
        << "import Swift\n";
  }

  // Test arm64 -> arm64e fallback when only arm64e-apple-macos.swiftinterface
  // exists in the .swiftmodule directory, and verify -target from interface
  // flags is stripped.
  SwiftRunner fallback_runner(
      {
          "swiftc",
          "-target",
          "arm64-apple-macos14.0",
          "-compile-module-from-interface",
          absl::StrCat(
              "-Xwrapped-swift=-explicit-compile-module-from-interface=",
              swiftmodule_dir),
      },
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(
      fallback_runner.GetArgs(),
      ElementsAre("-target", "arm64-apple-macos14.0",
                  "-compile-module-from-interface", arm64e_interface,
                  "-enable-library-evolution", "-O", "-module-name", "Foo"));

  // Now create arm64-apple-macos.swiftinterface and verify exact arch match is
  // preferred over arm64e fallback, and also test direct .swiftinterface path.
  std::string arm64_interface =
      absl::StrCat(swiftmodule_dir, "/arm64-apple-macos.swiftinterface");
  {
    std::ofstream out(arm64_interface);
    out << "// swift-interface-format-version: 1.0\n"
        << "// swift-module-flags: -target x86_64-apple-macos12.0 "
           "-enable-library-evolution -module-name FooExact\n";
  }

  SwiftRunner exact_runner(
      {
          "swiftc",
          "-target",
          "arm64-apple-macos14.0",
          absl::StrCat(
              "-Xwrapped-swift=-explicit-compile-module-from-interface=",
              swiftmodule_dir),
      },
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(
      exact_runner.GetArgs(),
      ElementsAre("-target", "arm64-apple-macos14.0", arm64_interface,
                  "-enable-library-evolution", "-module-name", "FooExact"));

  SwiftRunner direct_runner(
      {
          "swiftc",
          "-target",
          "arm64-apple-macos14.0",
          absl::StrCat(
              "-Xwrapped-swift=-explicit-compile-module-from-interface=",
              arm64_interface),
      },
      /*force_response_file=*/false,
      /*get_current_directory=*/GetCurrentDirectoryForTest,
      /*job_env=*/GetJobEnvForTest());
  EXPECT_THAT(
      direct_runner.GetArgs(),
      ElementsAre("-target", "arm64-apple-macos14.0", arm64_interface,
                  "-enable-library-evolution", "-module-name", "FooExact"));
}

std::string WriteExecutableScript(absl::string_view dir, absl::string_view name,
                                  absl::string_view body) {
  std::string path = absl::StrCat(dir, "/", name);
  {
    std::ofstream out(path);
    out << "#!/bin/sh\n" << body;
  }
  chmod(path.c_str(), S_IRWXU);
  return path;
}

std::string ReadFileContents(const std::string& path) {
  std::ifstream in(path);
  return std::string((std::istreambuf_iterator<char>(in)),
                     std::istreambuf_iterator<char>());
}

TEST(SwiftRunnerTest, RunProcessDiagnosticsUpgradesRequestedWarningsToErrors) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("diag_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      "printf 'foo.swift:1:2: warning: bad thing [upgraded_diag]\\n' >&2\n"
      "printf 'foo.swift:3:4: warning: minor thing [kept_diag]\\n' >&2\n"
      "printf '\\033[1;35mwarning: \\033[0mcolored [color_diag]\\033[0m\\n' "
      ">&2\n"
      "exit 0\n");

  {
    SwiftRunner failing_runner(
        {
            mock_swiftc,
            "-Xwrapped-swift=-warning-as-error=upgraded_diag",
            "-Xwrapped-swift=-warning-as-error=color_diag",
            "-Xwrapped-swift=-macro-expansion-dir=" +
                absl::StrCat(temp_dir->GetPath(), "/macros"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    int exit_code = failing_runner.Run(stdout_stream, stderr_stream);
    EXPECT_THAT(exit_code, Eq(1));
    EXPECT_THAT(stderr_stream.str(),
                HasSubstr("foo.swift:1:2: error (upgraded from warning): bad "
                          "thing [upgraded_diag]"));
    EXPECT_THAT(stderr_stream.str(),
                HasSubstr("foo.swift:3:4: warning: minor thing [kept_diag]"));
    EXPECT_THAT(
        stderr_stream.str(),
        HasSubstr("\x1b[1;31merror (upgraded from warning): \x1b[0mcolored "
                  "[color_diag]\x1b[0m"));
  }

  {
    SwiftRunner passing_runner(
        {
            mock_swiftc,
            "-Xwrapped-swift=-warning-as-error=unrelated_diag",
            "-Xwrapped-swift=-macro-expansion-dir=" +
                absl::StrCat(temp_dir->GetPath(), "/macros2"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    int exit_code = passing_runner.Run(stdout_stream, stderr_stream);
    EXPECT_THAT(exit_code, Eq(0));
    EXPECT_THAT(stderr_stream.str(),
                Not(HasSubstr("error (upgraded from warning)")));
    EXPECT_THAT(stderr_stream.str(),
                HasSubstr("foo.swift:1:2: warning: bad thing [upgraded_diag]"));
  }
}

TEST(SwiftRunnerTest, RunPerformLayeringCheckDetectsViolationsAndMapsAliases) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("layering_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string deps_modules_path =
      absl::StrCat(temp_dir->GetPath(), "/target.deps-modules");
  std::string imported_modules_path =
      absl::StrCat(temp_dir->GetPath(), "/target.imported-modules");
  {
    std::ofstream out(deps_modules_path);
    out << "AllowedMod\n";
  }

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      absl::StrCat("params_file=\"${1#@}\"\n"
                   "if grep -q -- '-emit-imported-modules' \"$params_file\"; "
                   "then\n"
                   "  if grep -qE -- "
                   "'(-import-underlying-module|"
                   "-emit-private-module-interface-path|"
                   "-emit-package-module-interface-path)' "
                   "\"$params_file\"; then\n"
                   "    exit 1\n"
                   "  fi\n"
                   "  cat << 'EOF' > '",
                   imported_modules_path,
                   "'\n"
                   "AllowedMod\n"
                   "SelfMod\n"
                   "Swift\n"
                   "_Concurrency\n"
                   "PhysicalDisallowedMod\n"
                   "DirectDisallowedMod\n"
                   "EOF\n"
                   "elif ! grep -q -- '-import-underlying-module' "
                   "\"$params_file\" || ! grep -q -- "
                   "'-emit-private-module-interface-path' "
                   "\"$params_file\" || ! grep -q -- "
                   "'-emit-package-module-interface-path' "
                   "\"$params_file\"; then\n"
                   "  exit 1\n"
                   "fi\n"
                   "exit 0\n"));

  {
    SwiftRunner failing_runner(
        {
            mock_swiftc,
            "-import-underlying-module",
            "-emit-private-module-interface-path",
            "out/SelfMod.private.swiftinterface",
            "-emit-package-module-interface-path",
            "out/SelfMod.package.swiftinterface",
            "-module-name",
            "SelfMod",
            "-module-alias",
            "LogicalDisallowedMod=PhysicalDisallowedMod",
            "-Xwrapped-swift=-bazel-target-label=//some/pkg:my_target",
            absl::StrCat("-Xwrapped-swift=-layering-check-deps-modules=",
                         deps_modules_path),
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    int exit_code = failing_runner.Run(stdout_stream, stderr_stream);
    EXPECT_THAT(exit_code, Eq(1));
    EXPECT_THAT(stderr_stream.str(), HasSubstr("Layering violation in "));
    EXPECT_THAT(stderr_stream.str(), HasSubstr("//some/pkg:my_target"));
    EXPECT_THAT(
        stderr_stream.str(),
        HasSubstr("    DirectDisallowedMod\n    LogicalDisallowedMod\n"));
    EXPECT_THAT(stderr_stream.str(), Not(HasSubstr("AllowedMod")));
    EXPECT_THAT(stderr_stream.str(), Not(HasSubstr("SelfMod")));
    EXPECT_THAT(stderr_stream.str(), Not(HasSubstr("PhysicalDisallowedMod")));
  }

  // Now add the missing physical modules to deps-modules and verify layering
  // check succeeds.
  {
    std::ofstream out(deps_modules_path);
    out << "AllowedMod\n"
        << "PhysicalDisallowedMod\n"
        << "DirectDisallowedMod\n";
  }
  {
    SwiftRunner passing_runner(
        {
            mock_swiftc,
            "-import-underlying-module",
            "-emit-private-module-interface-path",
            "out/SelfMod.private.swiftinterface",
            "-emit-package-module-interface-path",
            "out/SelfMod.package.swiftinterface",
            "-module-name",
            "SelfMod",
            "-module-alias",
            "LogicalDisallowedMod=PhysicalDisallowedMod",
            "-Xwrapped-swift=-bazel-target-label=//some/pkg:my_target",
            absl::StrCat("-Xwrapped-swift=-layering-check-deps-modules=",
                         deps_modules_path),
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros2"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    int exit_code = passing_runner.Run(stdout_stream, stderr_stream);
    EXPECT_THAT(exit_code, Eq(0));
    EXPECT_THAT(stderr_stream.str(), Eq(""));
  }
}

TEST(SwiftRunnerTest, RunPerformJsonAstDumpWritesFallbackOnCrash) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("ast_dump_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string mock_swiftc =
      WriteExecutableScript(temp_dir->GetPath(), "mock_swiftc.sh",
                            "params_file=\"${1#@}\"\n"
                            "if grep -q -- '-dump-ast' \"$params_file\"; then\n"
                            "  exit 1\n"
                            "fi\n"
                            "exit 0\n");

  // Case 1: Explicit comma-separated AST paths via -emit-json-ast=<paths>.
  std::string ast1_path = absl::StrCat(temp_dir->GetPath(), "/a.ast.json");
  std::string ast2_path = absl::StrCat(temp_dir->GetPath(), "/b.ast.json");
  {
    SwiftRunner runner(
        {
            mock_swiftc,
            absl::StrCat("-Xwrapped-swift=-emit-json-ast=", ast1_path, ",",
                         ast2_path),
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros1"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
    EXPECT_THAT(ReadFileContents(ast1_path), Eq("{}\n"));
    EXPECT_THAT(ReadFileContents(ast2_path), Eq("{}\n"));
  }

  // Case 2: Unqualified -emit-json-ast reading paths from -output-file-map.
  std::string map_ast_path =
      absl::StrCat(temp_dir->GetPath(), "/from_map.ast.json");
  std::string output_file_map_path =
      absl::StrCat(temp_dir->GetPath(), "/output_file_map.json");
  {
    std::ofstream out(output_file_map_path);
    out << "{\n"
        << "  \"foo.swift\": {\"ast-dump\": \"" << map_ast_path << "\"},\n"
        << "  \"bar.swift\": {\"object\": \"bar.o\"}\n"
        << "}\n";
  }
  {
    SwiftRunner runner(
        {
            mock_swiftc,
            "-output-file-map",
            output_file_map_path,
            "-Xwrapped-swift=-emit-json-ast",
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros2"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
    EXPECT_THAT(ReadFileContents(map_ast_path), Eq("{}\n"));
  }
}

TEST(SwiftRunnerTest, RunPerformJsonAstDumpStripsWarningGroupFlags) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("ast_dump_args_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  // The mock compiler saves the params of the compilation and of the AST dump
  // to separate files so that each can be inspected.
  std::string compile_params_path =
      absl::StrCat(temp_dir->GetPath(), "/compile.params");
  std::string ast_dump_params_path =
      absl::StrCat(temp_dir->GetPath(), "/ast_dump.params");
  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      absl::StrCat("params_file=\"${1#@}\"\n"
                   "if grep -q -- '-dump-ast' \"$params_file\"; then\n"
                   "  cp \"$params_file\" '",
                   ast_dump_params_path,
                   "'\n"
                   "else\n"
                   "  cp \"$params_file\" '",
                   compile_params_path,
                   "'\n"
                   "fi\n"
                   "exit 0\n"));

  std::string output_file_map_path =
      absl::StrCat(temp_dir->GetPath(), "/output_file_map.json");
  {
    std::ofstream out(output_file_map_path);
    out << "{}\n";
  }

  SwiftRunner runner(
      {
          mock_swiftc,
          "-module-name",
          "TestMod",
          "-output-file-map",
          output_file_map_path,
          "-Werror",
          "DeprecatedDeclaration",
          "-Wwarning",
          "ImplementationOnlyDeprecated",
          "main.swift",
          "-Xwrapped-swift=-emit-json-ast",
          absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                       temp_dir->GetPath(), "/macros"),
      },
      /*force_response_file=*/false);
  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));

  // The compilation itself keeps the warning group flags.
  std::string compile_params = ReadFileContents(compile_params_path);
  EXPECT_THAT(compile_params,
              HasSubstr("\"-Werror\"\n\"DeprecatedDeclaration\""));
  EXPECT_THAT(compile_params,
              HasSubstr("\"-Wwarning\"\n\"ImplementationOnlyDeprecated\""));

  // The AST dump adds `-suppress-warnings`, so it has to drop them.
  EXPECT_THAT(ReadFileContents(ast_dump_params_path),
              Eq(absl::StrCat("\"-module-name\"\n"
                              "\"TestMod\"\n"
                              "\"-output-file-map\"\n"
                              "\"",
                              output_file_map_path,
                              "\"\n"
                              "\"main.swift\"\n"
                              "\"-dump-ast\"\n"
                              "\"-dump-ast-format\"\n"
                              "\"json\"\n"
                              "\"-suppress-warnings\"\n")));
}

TEST(SwiftRunnerTest, RunPerformGeneratedHeaderRewriting) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("header_rewriter_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string mock_swiftc =
      WriteExecutableScript(temp_dir->GetPath(), "mock_swiftc.sh", "exit 0\n");
  std::string mock_rewriter = WriteExecutableScript(
      temp_dir->GetPath(), "mock_rewriter.sh", "echo \"rewriter: $*\"\n");

  SwiftRunner runner(
      {
          mock_swiftc,
          "-module-name",
          "HeaderMod",
          absl::StrCat("-Xwrapped-swift=-generated-header-rewriter=",
                       mock_rewriter),
          "-Xwrapped-swift=-tool-arg=generated_header_rewriter=--custom-flag",
          absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                       temp_dir->GetPath(), "/macros"),
      },
      /*force_response_file=*/false);
  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
  EXPECT_THAT(stdout_stream.str(),
              HasSubstr(absl::StrCat("rewriter: --custom-flag -- ", mock_swiftc,
                                     " @")));
}

TEST(SwiftRunnerTest, ArgsProcessingWrappedSwiftModuleFileCreatesSymlinks) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("wrapped_module_file_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string pkg_dir = absl::StrCat(temp_dir->GetPath(), "/pkg");
  ASSERT_TRUE(MakeDirs(pkg_dir, S_IRWXU).ok());

  std::string mod_a_path = absl::StrCat(pkg_dir, "/target_a.swiftmodule");
  std::string doc_a_path = absl::StrCat(pkg_dir, "/target_a.swiftdoc");
  std::string info_a_path = absl::StrCat(pkg_dir, "/target_a.swiftsourceinfo");
  std::string mod_b_path = absl::StrCat(pkg_dir, "/target_b.swiftmodule");
  {
    std::ofstream(mod_a_path) << "mod_a";
    std::ofstream(doc_a_path) << "doc_a";
    std::ofstream(info_a_path) << "info_a";
    std::ofstream(mod_b_path) << "mod_b";
  }

  std::string symlinks_dir;
  {
    SwiftRunner runner(
        {
            "swift-symbolgraph-extract",
            "-Xwrapped-swift=-swift-module-file=ModA=pkg/target_a.swiftmodule",
            absl::StrCat("-Xwrapped-swift=-swift-module-file=ModB=",
                         mod_b_path),
        },
        /*force_response_file=*/false,
        /*get_current_directory=*/
        [&]() { return std::string(temp_dir->GetPath()); },
        /*job_env=*/GetJobEnvForTest());

    ASSERT_THAT(runner.GetArgs().size(), Eq(2));
    EXPECT_THAT(runner.GetArgs()[0], Eq("-I"));
    symlinks_dir = runner.GetArgs()[1];
    EXPECT_TRUE(PathExists(symlinks_dir));

    EXPECT_EQ(ReadFileContents(absl::StrCat(symlinks_dir, "/ModA.swiftmodule")),
              "mod_a");
    EXPECT_EQ(ReadFileContents(absl::StrCat(symlinks_dir, "/ModA.swiftdoc")),
              "doc_a");
    EXPECT_EQ(
        ReadFileContents(absl::StrCat(symlinks_dir, "/ModA.swiftsourceinfo")),
        "info_a");
    EXPECT_EQ(ReadFileContents(absl::StrCat(symlinks_dir, "/ModB.swiftmodule")),
              "mod_b");
    EXPECT_FALSE(PathExists(absl::StrCat(symlinks_dir, "/ModB.swiftdoc")));
  }
  EXPECT_FALSE(PathExists(symlinks_dir));
}

TEST(SwiftRunnerTest,
     LayeringCheckPreservesWmoForEmbeddedSwiftWhileAstDumpSkipsIt) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("embedded_wmo_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string deps_modules_path =
      absl::StrCat(temp_dir->GetPath(), "/target.deps-modules");
  std::string imported_modules_path =
      absl::StrCat(temp_dir->GetPath(), "/target.imported-modules");
  std::string ast_path = absl::StrCat(temp_dir->GetPath(), "/target.ast.json");
  {
    std::ofstream out(deps_modules_path);
    out << "AllowedMod\n";
  }

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      absl::StrCat(
          "params_file=\"${1#@}\"\n"
          "if grep -q -- '-emit-imported-modules' \"$params_file\"; then\n"
          "  if grep -q -- '\"Embedded\"' \"$params_file\" && "
          "     ! grep -q -- '-disable-experimental-feature' \"$params_file\"; "
          "then\n"
          "    grep -qE -- '(-wmo|-whole-module-optimization)' \"$params_file\""
          " || exit 1\n"
          "  else\n"
          "    grep -qE -- '(-wmo|-whole-module-optimization)' \"$params_file\""
          " && exit 1\n"
          "  fi\n"
          "  printf 'AllowedMod\\n' > '",
          imported_modules_path,
          "'\n"
          "elif grep -q -- '-dump-ast' \"$params_file\"; then\n"
          "  grep -qE -- '(-wmo|-whole-module-optimization)' \"$params_file\" "
          "&& exit 1\n"
          "  printf '{}\\n' > '",
          ast_path,
          "'\n"
          "fi\n"
          "exit 0\n"));

  // Embedded Swift enabled: layering check keeps `-whole-module-optimization`,
  // while `-dump-ast` still strips it to avoid driver warnings.
  {
    SwiftRunner embedded_runner(
        {
            mock_swiftc,
            "-enable-experimental-feature",
            "Embedded",
            "-whole-module-optimization",
            "-module-name",
            "EmbeddedMod",
            absl::StrCat("-Xwrapped-swift=-layering-check-deps-modules=",
                         deps_modules_path),
            absl::StrCat("-Xwrapped-swift=-emit-json-ast=", ast_path),
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros1"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    EXPECT_THAT(embedded_runner.Run(stdout_stream, stderr_stream), Eq(0));
  }

  // Embedded Swift enabled then disabled: layering check strips `-wmo` again.
  {
    SwiftRunner disabled_runner(
        {
            mock_swiftc,
            "-enable-experimental-feature",
            "Embedded",
            "-disable-experimental-feature",
            "Embedded",
            "-wmo",
            "-module-name",
            "NonEmbeddedMod",
            absl::StrCat("-Xwrapped-swift=-layering-check-deps-modules=",
                         deps_modules_path),
            absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                         temp_dir->GetPath(), "/macros2"),
        },
        /*force_response_file=*/false);
    std::ostringstream stdout_stream;
    std::ostringstream stderr_stream;
    EXPECT_THAT(disabled_runner.Run(stdout_stream, stderr_stream), Eq(0));
  }
}

class ScopedCurrentDirectory {
 public:
  explicit ScopedCurrentDirectory(const std::string& new_dir)
      : previous_dir_(GetCurrentDirectory()),
        changed_(chdir(new_dir.c_str()) == 0) {}

  ~ScopedCurrentDirectory() {
    if (changed_) {
      int ignored = chdir(previous_dir_.c_str());
      (void)ignored;
    }
  }

  bool ok() const { return changed_; }

 private:
  std::string previous_dir_;
  bool changed_;
};

class ScopedModeRestore {
 public:
  ScopedModeRestore(std::string path, mode_t mode)
      : path_(std::move(path)), mode_(mode) {}

  ~ScopedModeRestore() { chmod(path_.c_str(), mode_); }

 private:
  std::string path_;
  mode_t mode_;
};

TEST(SwiftRunnerTest,
     RunCreatesFallbackTmpdirUnderOutputTreeAndIgnoresReadOnlyRootTmp) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("fallback_tmp_ok.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string readonly_root_tmp =
      absl::StrCat(temp_dir->GetPath(), "/readonly_root_tmp");
  ASSERT_TRUE(MakeDirs(readonly_root_tmp, S_IRWXU).ok());
  ASSERT_EQ(chmod(readonly_root_tmp.c_str(), S_IRUSR | S_IXUSR), 0);
  ScopedModeRestore restore_mode(readonly_root_tmp, S_IRWXU);

  std::string root_tmp_link = absl::StrCat(temp_dir->GetPath(), "/_tmp");
  ASSERT_EQ(symlink(readonly_root_tmp.c_str(), root_tmp_link.c_str()), 0);

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      "printf '%s\\n' \"$TMPDIR\"\n"
      "probe=$(mktemp -d \"$TMPDIR/probe.XXXXXX\") || exit 1\n"
      "rmdir \"$probe\"\n");

  ScopedCurrentDirectory scoped_cwd(std::string(temp_dir->GetPath()));
  ASSERT_TRUE(scoped_cwd.ok());
  std::string cwd = GetCurrentDirectory();

  SwiftRunner runner({mock_swiftc}, /*force_response_file=*/false,
                     /*get_current_directory=*/GetCurrentDirectory,
                     /*job_env=*/{{"TMPDIR", "/var/folders/host_tmp"}});
  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
  EXPECT_THAT(stdout_stream.str(),
              Eq(absl::StrCat(cwd, "/", kFallbackTmpDir, "\n")));
  EXPECT_THAT(stderr_stream.str(), Eq(""));
}

TEST(SwiftRunnerTest,
     RunFailsWithDiagnosticWhenFallbackTmpdirSymlinkIsReadOnly) {
  if (geteuid() == 0) {
    GTEST_SKIP() << "root bypasses directory permission checks";
  }

  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("fallback_tmp_ro.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string readonly_target =
      absl::StrCat(temp_dir->GetPath(), "/readonly_target");
  ASSERT_TRUE(MakeDirs(readonly_target, S_IRWXU).ok());

  absl::string_view fallback_view(kFallbackTmpDir);
  absl::string_view output_root =
      fallback_view.substr(0, fallback_view.find('/'));
  ASSERT_TRUE(
      MakeDirs(absl::StrCat(temp_dir->GetPath(), "/", output_root), S_IRWXU)
          .ok());

  std::string fallback_link =
      absl::StrCat(temp_dir->GetPath(), "/", kFallbackTmpDir);
  ASSERT_EQ(symlink(readonly_target.c_str(), fallback_link.c_str()), 0);
  ASSERT_EQ(chmod(readonly_target.c_str(), S_IRUSR | S_IXUSR), 0);
  ScopedModeRestore restore_mode(readonly_target, S_IRWXU);

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh", "printf 'should not run\\n'\n");

  ScopedCurrentDirectory scoped_cwd(std::string(temp_dir->GetPath()));
  ASSERT_TRUE(scoped_cwd.ok());
  std::string cwd = GetCurrentDirectory();

  SwiftRunner runner({mock_swiftc}, /*force_response_file=*/false,
                     /*get_current_directory=*/GetCurrentDirectory,
                     /*job_env=*/GetJobEnvForTest());
  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(1));
  EXPECT_THAT(stdout_stream.str(), Eq(""));
  EXPECT_THAT(stderr_stream.str(),
              HasSubstr(absl::StrCat(cwd, "/", kFallbackTmpDir)));
  EXPECT_THAT(stderr_stream.str(), HasSubstr("is not writable"));
}

TEST(SwiftRunnerTest, RunCleansAndRemapsMacroExpansionDir) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("macro_expansion_run_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      "mkdir -p \"$TMPDIR/swift-generated-sources\"\n"
      "printf '// original-source-range: %s/pkg/Foo.swift:1:2\\n' "
      "\"$(pwd -P)\""
      " > \"$TMPDIR/swift-generated-sources/@__swiftmacro_Foo.swift\"\n"
      "mkdir -p \"$TMPDIR/TemporaryDirectory.1gbKUd\"\n"
      "printf 'scratch\\n' > "
      "\"$TMPDIR/TemporaryDirectory.1gbKUd/supplementaryOutputs-1\"\n");

  ScopedCurrentDirectory scoped_cwd(std::string(temp_dir->GetPath()));
  ASSERT_TRUE(scoped_cwd.ok());

  std::string macro_dir = "macros.macro-expansions";
  SwiftRunner runner(
      {mock_swiftc, absl::StrCat("-Xwrapped-swift=-macro-expansion-dir=",
                                 macro_dir)},
      /*force_response_file=*/false);

  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
  EXPECT_THAT(stderr_stream.str(), Eq(""));

  std::string macro_file = absl::StrCat(
      macro_dir, "/swift-generated-sources/@__swiftmacro_Foo.swift");
  EXPECT_TRUE(PathExists(macro_file));
  EXPECT_FALSE(
      PathExists(absl::StrCat(macro_dir, "/TemporaryDirectory.1gbKUd")));

  std::ifstream in(macro_file);
  std::string content((std::istreambuf_iterator<char>(in)),
                      std::istreambuf_iterator<char>());
  EXPECT_THAT(content, Eq("// original-source-range: ./pkg/Foo.swift:1:2\n"));
}

TEST(SwiftRunnerTest, RunCreatesClearsAndRemovesEphemeralModuleCache) {
  std::unique_ptr<TempDirectory> temp_dir =
      TempDirectory::Create("ephemeral_cache_run_test.XXXXXX");
  ASSERT_NE(temp_dir, nullptr);

  std::string mock_swiftc = WriteExecutableScript(
      temp_dir->GetPath(), "mock_swiftc.sh",
      "params_file=\"${1#@}\"\n"
      "cache_dir=$(awk '/^\"-module-cache-path\"$/ {getline; gsub(/^\"|\"$/, "
      "\"\"); print; exit}' \"$params_file\")\n"
      "test -d \"$cache_dir\" || exit 2\n"
      "test ! -e \"$cache_dir/stale.pcm\" || exit 3\n"
      "printf 'fresh' > \"$cache_dir/fresh.pcm\"\n"
      "printf '%s\\n' \"$cache_dir\"\n");

  ScopedCurrentDirectory scoped_cwd(std::string(temp_dir->GetPath()));
  ASSERT_TRUE(scoped_cwd.ok());

  SwiftRunner runner({mock_swiftc, "-Xwrapped-swift=-ephemeral-module-cache"},
                     /*force_response_file=*/false);

  ASSERT_THAT(runner.GetArgs().size(), Eq(2));
  std::string cache_dir = runner.GetArgs()[1];
  ASSERT_THAT(cache_dir,
              StartsWith(absl::StrCat(kEphemeralModuleCacheDir, "/")));

  // Seed a stale file at the deterministic path to verify `Run()` clears it
  // before invoking the compiler.
  ASSERT_TRUE(MakeDirs(cache_dir, S_IRWXU).ok());
  {
    std::ofstream stale(absl::StrCat(cache_dir, "/stale.pcm"));
    stale << "stale";
  }

  std::ostringstream stdout_stream;
  std::ostringstream stderr_stream;
  EXPECT_THAT(runner.Run(stdout_stream, stderr_stream), Eq(0));
  EXPECT_THAT(stdout_stream.str(), Eq(absl::StrCat(cache_dir, "\n")));
  EXPECT_THAT(stderr_stream.str(), Eq(""));
  EXPECT_FALSE(PathExists(cache_dir));
}

}  // namespace
}  // namespace bazel_rules_swift
