# Copyright 2020 The Bazel Authors. All rights reserved.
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

"""Tests for debugging-related command line flags under various configs."""

load(
    "@build_bazel_apple_support//xcode:xcode_version_at_least.bzl",
    "xcode_version_at_least",
)
load(
    "@build_bazel_rules_swift//test/rules:action_command_line_test.bzl",
    "make_action_command_line_test_rule",
)
load(
    "@build_bazel_rules_swift//test/rules:provider_test.bzl",
    "make_provider_test_rule",
)

visibility("private")

DBG_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "dbg",
}

DBG_EMBED_MODULE_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "dbg",
    "//command_line_option:features": [
        "-swift.no_embed_debug_module",
    ],
}

DBG_NO_EMBED_MODULE_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "dbg",
    "//command_line_option:features": [
        "swift.no_embed_debug_module",
    ],
}

CACHEABLE_DBG_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "dbg",
    "//command_line_option:features": [
        "swift.cacheable_swiftmodules",
    ],
}

FASTBUILD_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
}

FASTBUILD_DEBUG_INFO_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
    "//command_line_option:features": [
        "swift.fastbuild_debug_info",
    ],
}

FASTBUILD_NO_DEBUG_INFO_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
    "//command_line_option:features": [
        "-swift.fastbuild_debug_info",
    ],
}

FASTBUILD_ASAN_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
    "//command_line_option:features": [
        "asan",
        "-swift.fastbuild_debug_info",
    ],
}

FASTBUILD_EMBED_MODULE_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
    "//command_line_option:features": [
        "-swift.no_embed_debug_module",
    ],
}

FASTBUILD_DEBUG_INFO_EMBED_MODULE_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "fastbuild",
    "//command_line_option:features": [
        "swift.fastbuild_debug_info",
        "-swift.no_embed_debug_module",
    ],
}

FASTBUILD_FULL_DI_CONFIG_SETTINGS = {
    "//command_line_option:apple_generate_dsym": True,
    "//command_line_option:compilation_mode": "fastbuild",
}

OPT_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "opt",
}

OPT_EMBED_MODULE_CONFIG_SETTINGS = {
    "//command_line_option:compilation_mode": "opt",
    "//command_line_option:features": [
        "-swift.no_embed_debug_module",
    ],
}

OPT_FULL_DI_CONFIG_SETTINGS = {
    "//command_line_option:apple_generate_dsym": True,
    "//command_line_option:compilation_mode": "opt",
}

dbg_action_command_line_test = make_action_command_line_test_rule(
    config_settings = DBG_CONFIG_SETTINGS,
)

dbg_embed_module_action_command_line_test = make_action_command_line_test_rule(
    config_settings = DBG_EMBED_MODULE_CONFIG_SETTINGS,
)

dbg_no_embed_module_action_command_line_test = make_action_command_line_test_rule(
    config_settings = DBG_NO_EMBED_MODULE_CONFIG_SETTINGS,
)

dbg_provider_test = make_provider_test_rule(
    config_settings = DBG_CONFIG_SETTINGS,
)

dbg_embed_module_provider_test = make_provider_test_rule(
    config_settings = DBG_EMBED_MODULE_CONFIG_SETTINGS,
)

dbg_no_embed_module_provider_test = make_provider_test_rule(
    config_settings = DBG_NO_EMBED_MODULE_CONFIG_SETTINGS,
)

cacheable_dbg_action_command_line_test = make_action_command_line_test_rule(
    config_settings = CACHEABLE_DBG_CONFIG_SETTINGS,
)

fastbuild_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_CONFIG_SETTINGS,
)

fastbuild_debug_info_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_DEBUG_INFO_CONFIG_SETTINGS,
)

fastbuild_no_debug_info_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_NO_DEBUG_INFO_CONFIG_SETTINGS,
)

fastbuild_asan_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_ASAN_CONFIG_SETTINGS,
)

fastbuild_embed_module_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_EMBED_MODULE_CONFIG_SETTINGS,
)

fastbuild_embed_module_provider_test = make_provider_test_rule(
    config_settings = FASTBUILD_EMBED_MODULE_CONFIG_SETTINGS,
)

fastbuild_debug_info_embed_module_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_DEBUG_INFO_EMBED_MODULE_CONFIG_SETTINGS,
)

fastbuild_debug_info_embed_module_provider_test = make_provider_test_rule(
    config_settings = FASTBUILD_DEBUG_INFO_EMBED_MODULE_CONFIG_SETTINGS,
)

fastbuild_full_di_action_command_line_test = make_action_command_line_test_rule(
    config_settings = FASTBUILD_FULL_DI_CONFIG_SETTINGS,
)

opt_action_command_line_test = make_action_command_line_test_rule(
    config_settings = OPT_CONFIG_SETTINGS,
)

opt_embed_module_action_command_line_test = make_action_command_line_test_rule(
    config_settings = OPT_EMBED_MODULE_CONFIG_SETTINGS,
)

opt_embed_module_provider_test = make_provider_test_rule(
    config_settings = OPT_EMBED_MODULE_CONFIG_SETTINGS,
)

opt_full_di_action_command_line_test = make_action_command_line_test_rule(
    config_settings = OPT_FULL_DI_CONFIG_SETTINGS,
)

def debug_settings_test_suite(name, tags = []):
    """Test suite for serializing debugging options.

    Args:
        name: The base name to be used in targets created by this macro.
        tags: Additional tags to apply to each test.
    """
    all_tags = [name] + tags

    # Verify that `-c dbg` builds serialize debugging options, remap paths, and
    # have other appropriate debug flags.
    dbg_action_command_line_test(
        name = "{}_dbg_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            "-g",
        ],
        not_expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-gline-tables-only",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that `-c dbg` builds with `swift.cacheable_modules` do NOT
    # serialize debugging options, but are otherwise the same as regular `dbg`
    # builds.
    cacheable_dbg_action_command_line_test(
        name = "{}_cacheable_dbg_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            "-g",
        ],
        not_expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-gline-tables-only",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that `-c fastbuild` builds serialize debugging options and remap
    # paths, omitting `-gline-tables-only` by default on Apple platforms while
    # retaining it on non-Apple platforms.
    fastbuild_action_command_line_test(
        name = "{}_fastbuild_build".format(name),
        expected_argv = select({
            "@build_bazel_apple_support//constraints:apple": [
                "-DDEBUG",
                "-Xfrontend -serialize-debugging-options",
                "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            ],
            "//conditions:default": [
                "-DDEBUG",
                "-Xfrontend -serialize-debugging-options",
                "-Xwrapped-swift=-file-prefix-pwd-is-dot",
                "-gline-tables-only",
            ],
        }),
        not_expected_argv = select({
            "@build_bazel_apple_support//constraints:apple": [
                "-DNDEBUG",
                "-Xfrontend -no-serialize-debugging-options",
                "-g",
                "-gline-tables-only",
            ],
            "//conditions:default": [
                "-DNDEBUG",
                "-Xfrontend -no-serialize-debugging-options",
                "-g",
            ],
        }),
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that enabling `swift.fastbuild_debug_info` emits
    # `-gline-tables-only` on all platforms (including Apple).
    fastbuild_debug_info_action_command_line_test(
        name = "{}_fastbuild_with_debug_info_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            "-gline-tables-only",
        ],
        not_expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-g",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that disabling `swift.fastbuild_debug_info` omits
    # `-gline-tables-only` on all platforms (including non-Apple).
    fastbuild_no_debug_info_action_command_line_test(
        name = "{}_fastbuild_without_debug_info_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
        ],
        not_expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-Xfrontend -disable-readonly-static-objects",
            "-g",
            "-gline-tables-only",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that sanitizer builds in `fastbuild` still emit `-gline-tables-only`
    # even when `swift.fastbuild_debug_info` is disabled, and pass the read-only
    # static object ASan workaround flag on Apple (Xcode) toolchains.
    fastbuild_asan_action_command_line_test(
        name = "{}_fastbuild_asan_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-sanitize=address",
            "-gline-tables-only",
        ] + select({
            "@build_bazel_apple_support//constraints:apple": [
                "-Xfrontend -disable-readonly-static-objects",
            ],
            "//conditions:default": [],
        }),
        not_expected_argv = [
            "-g",
        ] + select({
            "@build_bazel_apple_support//constraints:apple": [],
            "//conditions:default": [
                "-Xfrontend -disable-readonly-static-objects",
            ],
        }),
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that `-c fastbuild` builds with `swift._full_debug_info` use `-g`
    # instead of `-gline-tables-only` (this is required for Apple dSYM support).
    fastbuild_full_di_action_command_line_test(
        name = "{}_fastbuild_full_di_build".format(name),
        expected_argv = [
            "-DDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            "-g",
        ],
        not_expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-gline-tables-only",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that `-c opt` builds do not serialize debugging options, but have
    # appropriate flags otherwise.
    opt_action_command_line_test(
        name = "{}_opt_build".format(name),
        expected_argv = [
            "-DNDEBUG",
            "-Xfrontend -no-serialize-debugging-options",
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
        ],
        not_expected_argv = [
            "-DDEBUG",
            "-Xfrontend -serialize-debugging-options",
            "-g",
            "-gline-tables-only",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # -------------------------------------------------------------------------
    # Debug module embedding tests
    # -------------------------------------------------------------------------

    apple_xcode_at_least_27_0 = "{}_apple_xcode_at_least_27_0".format(name)

    xcode_version_at_least(
        name = apple_xcode_at_least_27_0,
        constraint_values = [
            "@build_bazel_apple_support//constraints:apple",
        ],
        minimum_xcode_version = "27.0",
        tags = ["manual"],
    )

    # Verify default platform behavior in `dbg` mode: Linux and Apple with
    # Xcode 27.0+ enable `swift.no_embed_debug_module` by default, relying on
    # `-debug-module-path` in DWARF; older Xcode versions still embed
    # `.swiftmodule` files at link time.
    dbg_provider_test(
        name = "{}_dbg_default_embed_module_cc_info".format(name),
        expected_values = select({
            "@build_bazel_apple_support//constraints:apple": [
                "swiftmodule",
            ],
            ":" + apple_xcode_at_least_27_0: [
                "-swiftmodule",
            ],
            "//conditions:default": [
                "-swiftmodule",
            ],
        }),
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    dbg_action_command_line_test(
        name = "{}_dbg_default_embed_module_link".format(name),
        expected_inputs = select({
            "@build_bazel_apple_support//constraints:apple": [
                "simple.swiftmodule",
                "*",
            ],
            ":" + apple_xcode_at_least_27_0: [
                "-simple.swiftmodule",
                "*",
            ],
            "//conditions:default": [
                "-simple.swiftmodule",
                "*",
            ],
        }),
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # Verify that in `dbg` mode with `-swift.no_embed_debug_module`, the
    # `.swiftmodule` is embedded in the linking context and passed to the linker.
    dbg_embed_module_provider_test(
        name = "{}_dbg_embed_module_cc_info".format(name),
        expected_values = [
            "swiftmodule",
        ],
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    dbg_embed_module_action_command_line_test(
        name = "{}_dbg_embed_module_link".format(name),
        expected_inputs = [
            "simple.swiftmodule",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # Verify that in `fastbuild` mode with `-swift.no_embed_debug_module`, the
    # `.swiftmodule` is omitted on Apple platforms (where `fastbuild` debug info
    # is off by default) and embedded on non-Apple platforms.
    fastbuild_embed_module_provider_test(
        name = "{}_fastbuild_embed_module_cc_info".format(name),
        expected_values = select({
            "@build_bazel_apple_support//constraints:apple": [
                "-swiftmodule",
            ],
            "//conditions:default": [
                "swiftmodule",
            ],
        }),
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    fastbuild_embed_module_action_command_line_test(
        name = "{}_fastbuild_embed_module_link".format(name),
        expected_inputs = select({
            "@build_bazel_apple_support//constraints:apple": [
                "-simple.swiftmodule",
                "*",
            ],
            "//conditions:default": [
                "simple.swiftmodule",
                "*",
            ],
        }),
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # Verify that enabling `swift.fastbuild_debug_info` alongside
    # `-swift.no_embed_debug_module` embeds the `.swiftmodule` on all platforms.
    fastbuild_debug_info_embed_module_provider_test(
        name = "{}_fastbuild_with_debug_info_embed_module_cc_info".format(name),
        expected_values = [
            "swiftmodule",
        ],
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    fastbuild_debug_info_embed_module_action_command_line_test(
        name = "{}_fastbuild_with_debug_info_embed_module_link".format(name),
        expected_inputs = [
            "simple.swiftmodule",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # Verify that in `opt` mode (even with `-swift.no_embed_debug_module`), the
    # `.swiftmodule` is NOT embedded in the linking context or link inputs.
    opt_embed_module_provider_test(
        name = "{}_opt_does_not_embed_module_cc_info".format(name),
        expected_values = [
            "-swiftmodule",
        ],
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    opt_embed_module_action_command_line_test(
        name = "{}_opt_does_not_embed_module_link".format(name),
        expected_inputs = [
            "-simple.swiftmodule",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # Verify that enabling `swift.no_embed_debug_module` in `dbg` mode suppresses
    # `.swiftmodule` embedding on all platforms.
    dbg_no_embed_module_provider_test(
        name = "{}_dbg_no_embed_module_cc_info".format(name),
        expected_values = [
            "-swiftmodule",
        ],
        field = "linking_context.linker_inputs.additional_inputs.extension",
        provider = "CcInfo",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    dbg_no_embed_module_action_command_line_test(
        name = "{}_dbg_no_embed_module_link".format(name),
        expected_inputs = [
            "-simple.swiftmodule",
            "*",
        ],
        mnemonic = "CppLink",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:binary",
    )

    # -------------------------------------------------------------------------
    # Debug module path tests
    # -------------------------------------------------------------------------

    # Verify that `-debug-module-path` is emitted in `dbg` mode when supported.
    dbg_action_command_line_test(
        name = "{}_dbg_debug_module_path".format(name),
        expected_argv = [
            "-debug-module-path $(BIN_DIR)/third_party/bazel_rules/rules_swift/test/fixtures/debug_settings/simple_with_debug_module_path.swiftmodule",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that `-debug-module-path` is omitted when the toolchain feature is
    # disabled.
    dbg_action_command_line_test(
        name = "{}_dbg_no_debug_module_path".format(name),
        not_expected_argv = [
            "-debug-module-path",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_without_debug_module_path",
    )

    # Verify that `-debug-module-path` is omitted by default in `fastbuild` mode
    # on Apple platforms and emitted on non-Apple platforms when supported.
    fastbuild_action_command_line_test(
        name = "{}_fastbuild_debug_module_path".format(name),
        expected_argv = select({
            "@build_bazel_apple_support//constraints:apple": [],
            "//conditions:default": [
                "-debug-module-path $(BIN_DIR)/third_party/bazel_rules/rules_swift/test/fixtures/debug_settings/simple_with_debug_module_path.swiftmodule",
            ],
        }),
        not_expected_argv = select({
            "@build_bazel_apple_support//constraints:apple": [
                "-debug-module-path",
            ],
            "//conditions:default": [],
        }),
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that enabling `swift.fastbuild_debug_info` emits
    # `-debug-module-path` in `fastbuild` mode on all platforms when supported.
    fastbuild_debug_info_action_command_line_test(
        name = "{}_fastbuild_with_debug_info_debug_module_path".format(name),
        expected_argv = [
            "-debug-module-path $(BIN_DIR)/third_party/bazel_rules/rules_swift/test/fixtures/debug_settings/simple_with_debug_module_path.swiftmodule",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that disabling `swift.fastbuild_debug_info` omits
    # `-debug-module-path` in `fastbuild` mode on all platforms.
    fastbuild_no_debug_info_action_command_line_test(
        name = "{}_fastbuild_without_debug_info_debug_module_path".format(name),
        not_expected_argv = [
            "-debug-module-path",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that `-debug-module-path` is omitted in `opt` mode without
    # `swift._full_debug_info`.
    opt_action_command_line_test(
        name = "{}_opt_no_debug_module_path".format(name),
        not_expected_argv = [
            "-debug-module-path",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that `-debug-module-path` is emitted in `opt` mode when
    # `swift._full_debug_info` is enabled.
    opt_full_di_action_command_line_test(
        name = "{}_opt_full_di_debug_module_path".format(name),
        expected_argv = [
            "-debug-module-path $(BIN_DIR)/third_party/bazel_rules/rules_swift/test/fixtures/debug_settings/simple_with_debug_module_path.swiftmodule",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_debug_module_path",
    )

    # Verify that implicit C module compilations use an ephemeral module cache
    # and disable Clang's module-map path hash for deterministic indexstores.
    fastbuild_action_command_line_test(
        name = "{}_implicit_modules_ephemeral_cache".format(name),
        expected_argv = [
            "-Xwrapped-swift=-ephemeral-module-cache",
            "-Xcc -Xclang -Xcc -fdisable-module-hash",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_implicit_modules",
    )

    # Verify that `-Xfrontend -prefix-map-sourceinfo` is passed when declaring
    # `.swiftsourceinfo` outputs with file prefix mapping on a toolchain that
    # supports the flag, and omitted otherwise.
    fastbuild_action_command_line_test(
        name = "{}_swiftsourceinfo_prefix_map".format(name),
        expected_argv = [
            "-Xwrapped-swift=-file-prefix-pwd-is-dot",
            "-Xfrontend -prefix-map-sourceinfo",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_swiftsourceinfo",
    )

    fastbuild_action_command_line_test(
        name = "{}_swiftsourceinfo_prefix_map_unsupported".format(name),
        not_expected_argv = [
            "-prefix-map-sourceinfo",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_swiftsourceinfo_unsupported",
    )

    fastbuild_action_command_line_test(
        name = "{}_no_swiftsourceinfo_prefix_map".format(name),
        not_expected_argv = [
            "-prefix-map-sourceinfo",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    # Verify that bridging-header targets receive `-disable-bridging-pch` and
    # `-Xcc -working-directory -Xcc .` by default, while non-bridging targets
    # omit them and an explicit `-enable-bridging-pch` override is respected.
    fastbuild_action_command_line_test(
        name = "{}_bridging_header_determinism_flags".format(name),
        expected_argv = [
            "-disable-bridging-pch",
            "-Xcc -working-directory -Xcc .",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_bridging_header",
    )

    fastbuild_action_command_line_test(
        name = "{}_internal_bridging_header_determinism_flags".format(name),
        expected_argv = [
            "-disable-bridging-pch",
            "-Xcc -working-directory -Xcc .",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_internal_bridging_header",
    )

    fastbuild_action_command_line_test(
        name = "{}_bridging_header_user_overrides".format(name),
        expected_argv = [
            "-enable-bridging-pch",
            "-Xcc -working-directory -Xcc .",
        ],
        not_expected_argv = [
            "-disable-bridging-pch",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple_with_bridging_header_overrides",
    )

    fastbuild_action_command_line_test(
        name = "{}_no_bridging_header_determinism_flags".format(name),
        not_expected_argv = [
            "-disable-bridging-pch",
            "-working-directory",
        ],
        mnemonic = "SwiftCompileModule",
        tags = all_tags,
        target_under_test = "@build_bazel_rules_swift//test/fixtures/debug_settings:simple",
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
