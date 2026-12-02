# Copyright 2026 The Bazel Authors. All rights reserved.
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

"""Tests for `additional_compiler_inputs` and `additional_linker_inputs`."""

load(
    "@build_bazel_rules_swift//swift:swift_clang_module_aspect.bzl",
    "swift_clang_module_aspect",
)
load(
    "@build_bazel_rules_swift//test/rules:action_command_line_test.bzl",
    "action_command_line_test",
    "make_action_command_line_test_rule",
)
load(
    "@build_bazel_rules_swift//test/rules:provider_test.bzl",
    "provider_test",
)

visibility("private")

_FIXTURE_PREFIX = "test/fixtures/additional_inputs"
_PLUGIN_FIXTURE_PREFIX = "test/fixtures/compiler_plugin"

_SWIFT_COMPILE_MNEMONIC = select({
    "@build_bazel_apple_support//constraints:apple": "SwiftCompile",
    "//conditions:default": "SwiftCompileModule",
})

_aspect_action_command_line_test = make_action_command_line_test_rule(
    extra_target_under_test_aspects = [swift_clang_module_aspect],
)

def additional_inputs_test_suite(name, tags = []):
    """Test suite for `additional_compiler_inputs` and `additional_linker_inputs`.

    Args:
        name: The base name to be used in targets created by this macro.
        tags: Additional tags to apply to each test.
    """
    all_tags = [name] + tags

    # -------------------------------------------------------------------------
    # `swift_library`
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_lib_compile_inputs_and_copts".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/compiler_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/compiler_input.txt",
            "-test/fixtures/additional_inputs/linker_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:lib",
    )

    provider_test(
        name = "{}_lib_linker_inputs".format(name),
        expected_files = [
            "test/fixtures/additional_inputs/linker_input.txt",
            "-test/fixtures/additional_inputs/compiler_input.txt",
            "*",
        ],
        field = "linking_context.linker_inputs.additional_inputs",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:lib",
    )

    provider_test(
        name = "{}_lib_linkopts".format(name),
        expected_values = [
            "{}/linker_input.txt".format(_FIXTURE_PREFIX),
            "*",
        ],
        field = "linking_context.linker_inputs.user_link_flags",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:lib",
    )

    # -------------------------------------------------------------------------
    # Mixed-language `swift_library` (`c_copts` + C/ObjC compile inputs)
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_mixed_lib_c_compile_inputs_and_c_copts".format(name),
        expected_argv = [
            "-include {}/compiler_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/compiler_input.txt",
            "-test/fixtures/additional_inputs/linker_input.txt",
            "*",
        ],
        mnemonic = "CppCompile",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:mixed_lib",
    )

    # -------------------------------------------------------------------------
    # `swift_binary`
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_binary_compile_inputs_and_copts".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/compiler_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/compiler_input.txt",
            "-test/fixtures/additional_inputs/linker_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:binary",
    )

    action_command_line_test(
        name = "{}_binary_link_inputs_and_linkopts".format(name),
        expected_argv = [
            "-Xlinker {}/linker_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/linker_input.txt",
            "-test/fixtures/additional_inputs/compiler_input.txt",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:binary",
    )

    provider_test(
        name = "{}_binary_swift_binary_info_linker_inputs".format(name),
        expected_files = [
            "test/fixtures/additional_inputs/linker_input.txt",
            "-test/fixtures/additional_inputs/compiler_input.txt",
            "*",
        ],
        field = "cc_info.linking_context.linker_inputs.additional_inputs",
        provider = "SwiftBinaryInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:binary",
    )

    provider_test(
        name = "{}_binary_env_expands_data".format(name),
        expected_values = [
            "DATA_PATH={}/data_input.txt".format(_FIXTURE_PREFIX),
        ],
        field = "environment",
        provider = "RunEnvironmentInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:binary",
    )

    # -------------------------------------------------------------------------
    # `swift_test`
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_test_compile_inputs_and_copts".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/compiler_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/compiler_input.txt",
            "-test/fixtures/additional_inputs/linker_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:test",
    )

    action_command_line_test(
        name = "{}_test_link_inputs_and_linkopts".format(name),
        expected_argv = [
            "-Xlinker {}/linker_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/linker_input.txt",
            "-test/fixtures/additional_inputs/compiler_input.txt",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:test",
    )

    provider_test(
        name = "{}_test_env_expands_data".format(name),
        expected_values = [
            "DATA_PATH={}/data_input.txt".format(_FIXTURE_PREFIX),
            "*",
        ],
        field = "environment",
        provider = "RunEnvironmentInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:test",
    )

    # -------------------------------------------------------------------------
    # `swift_compiler_plugin`
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_plugin_compile_inputs_and_copts".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/compiler_input.txt".format(_PLUGIN_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/compiler_plugin/compiler_input.txt",
            "-test/fixtures/compiler_plugin/linker_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/compiler_plugin:plugin_with_additional_inputs",
    )

    action_command_line_test(
        name = "{}_plugin_link_inputs_and_linkopts".format(name),
        expected_argv = [
            "-Xlinker {}/linker_input.txt".format(_PLUGIN_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/compiler_plugin/linker_input.txt",
            "-test/fixtures/compiler_plugin/compiler_input.txt",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/compiler_plugin:plugin_with_additional_inputs",
    )

    provider_test(
        name = "{}_plugin_swift_binary_info_linker_inputs".format(name),
        expected_files = [
            "test/fixtures/compiler_plugin/linker_input.txt",
            "-test/fixtures/compiler_plugin/compiler_input.txt",
            "*",
        ],
        field = "cc_info.linking_context.linker_inputs.additional_inputs",
        provider = "SwiftBinaryInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/compiler_plugin:plugin_with_additional_inputs",
    )

    provider_test(
        name = "{}_plugin_swift_binary_info_linkopts".format(name),
        expected_values = [
            "{}/linker_input.txt".format(_PLUGIN_FIXTURE_PREFIX),
            "*",
        ],
        field = "cc_info.linking_context.linker_inputs.user_link_flags",
        provider = "SwiftBinaryInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/compiler_plugin:plugin_with_additional_inputs",
    )

    # -------------------------------------------------------------------------
    # `swift_overlay`
    # -------------------------------------------------------------------------

    _aspect_action_command_line_test(
        name = "{}_overlay_compile_inputs_and_copts".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/compiler_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/compiler_input.txt",
            "-test/fixtures/additional_inputs/linker_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:cc_with_overlay",
    )

    provider_test(
        name = "{}_overlay_downstream_linker_inputs".format(name),
        expected_files = [
            "test/fixtures/additional_inputs/linker_input.txt",
            "-test/fixtures/additional_inputs/compiler_input.txt",
            "*",
        ],
        field = "linking_context.linker_inputs.additional_inputs",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:downstream_of_overlay",
    )

    provider_test(
        name = "{}_overlay_downstream_linkopts".format(name),
        expected_values = [
            "{}/linker_input.txt".format(_FIXTURE_PREFIX),
            "*",
        ],
        field = "linking_context.linker_inputs.user_link_flags",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:downstream_of_overlay",
    )

    # -------------------------------------------------------------------------
    # Legacy `swiftc_inputs` compatibility (during migration)
    # -------------------------------------------------------------------------

    action_command_line_test(
        name = "{}_legacy_lib_compile_inputs".format(name),
        expected_argv = [
            "-group-info-path",
            "-Xfrontend {}/legacy_input.txt".format(_FIXTURE_PREFIX),
        ],
        expected_inputs = [
            "test/fixtures/additional_inputs/legacy_input.txt",
            "*",
        ],
        mnemonic = _SWIFT_COMPILE_MNEMONIC,
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:legacy_lib",
    )

    provider_test(
        name = "{}_legacy_lib_linker_inputs".format(name),
        expected_files = [
            "test/fixtures/additional_inputs/legacy_input.txt",
            "*",
        ],
        field = "linking_context.linker_inputs.additional_inputs",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:legacy_lib",
    )

    provider_test(
        name = "{}_legacy_test_overlapping_data_and_swiftc_inputs_env".format(name),
        expected_values = [
            "LEGACY_PATH={}/legacy_input.txt".format(_FIXTURE_PREFIX),
            "*",
        ],
        field = "environment",
        provider = "RunEnvironmentInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/additional_inputs:legacy_test",
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
