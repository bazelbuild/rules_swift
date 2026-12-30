# Copyright 2023 The Bazel Authors. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#    http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Test rule for verifying output of Swift binaries."""

load("@bazel_skylib//lib:shell.bzl", "shell")

# buildifier: disable=bzl-visibility
load(
    "//swift/internal:toolchain_utils.bzl",
    "find_all_toolchains",
    "use_all_toolchains",
)

def _swift_shell_test_impl(ctx):
    """Implementation of the swift_shell_test rule."""
    toolchains = find_all_toolchains(ctx)

    test_executable = ctx.attr.target_under_test.files_to_run.executable

    runfiles = ctx.runfiles(
        files = [test_executable],
    ).merge_all([
        ctx.attr.target_under_test.default_runfiles,
        ctx.attr._tool.default_runfiles,
    ])

    output_script = ctx.actions.declare_file("{}_test_script".format(ctx.label.name))
    ctx.actions.expand_template(
        template = ctx.file._runner_template,
        output = output_script,
        substitutions = {
            "%executable%": ctx.workspace_name + "/" + test_executable.short_path,
            "%expected_logs%": shell.array_literal(ctx.attr.expected_logs),
            "%expected_premature_exit%": str(ctx.attr.expected_premature_exit).lower(),
            "%expected_return_code%": str(ctx.attr.expected_return_code),
            "%not_expected_logs%": shell.array_literal(ctx.attr.not_expected_logs),
        },
        is_executable = True,
    )

    return [
        DefaultInfo(
            executable = output_script,
            runfiles = runfiles,
        ),
        ctx.attr.target_under_test[OutputGroupInfo],
        testing.ExecutionInfo(
            toolchains.swift.test_configuration.execution_requirements,
        ),
        testing.TestEnvironment(toolchains.swift.test_configuration.env),
    ]

swift_shell_test = rule(
    attrs = {
        "expected_logs": attr.string_list(
            mandatory = False,
            doc = "Logs that are expected to be emitted",
        ),
        "expected_premature_exit": attr.bool(
            doc = "Whether the target under test should leave the premature exit file behind",
        ),
        "expected_return_code": attr.int(
            doc = "The expected return code from the target under test",
        ),
        "not_expected_logs": attr.string_list(
            mandatory = False,
            doc = "Logs that are not expected to be emitted",
        ),
        "target_under_test": attr.label(
            mandatory = True,
            doc = "The Swift binary whose outputs to test.",
            providers = [DefaultInfo],
        ),
        "_runner_template": attr.label(
            allow_single_file = True,
            default = Label("//test/rules:swift_shell_runner.sh.template"),
        ),
        "_tool": attr.label(
            default = Label("@bazel_tools//tools/bash/runfiles"),
        ),
    },
    implementation = _swift_shell_test_impl,
    test = True,
    toolchains = use_all_toolchains(),
)
