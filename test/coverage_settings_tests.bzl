"""Tests for coverage-related command line flags under various configs."""

load(
    "//test/rules:action_command_line_test.bzl",
    "make_action_command_line_test_rule",
)

default_coverage_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
    },
)

filtered_coverage_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
        "//command_line_option:instrumentation_filter": "-.*",
    },
)

dependency_coverage_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
        "//command_line_option:instrumentation_filter": "//test/fixtures/debug_settings:simple$",
    },
)

root_toolchain_dependency_coverage_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
        "//command_line_option:extra_toolchains": ["//test/fixtures/toolchains:toolchain_linux_x86_64_with_root"],
        "//command_line_option:instrumentation_filter": "//test/fixtures/debug_settings:simple$",
    },
)

disabled_coverage_prefix_map_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
        "//command_line_option:features": [
            "-swift.coverage_prefix_map",
        ],
    },
)

coverage_xcode_prefix_map_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:collect_code_coverage": "true",
        "//command_line_option:features": [
            "swift.remap_xcode_path",
        ],
    },
)

def coverage_settings_test_suite(name, tags = []):
    """Test suite for coverage options.

    Args:
        name: The base name to be used in things created by this macro.
        tags: Additional tags to apply to each test.
    """
    all_tags = [name] + tags

    default_coverage_test(
        name = "{}_default_coverage".format(name),
        tags = all_tags,
        expected_argv = [
            "-profile-generate",
            "-profile-coverage-mapping",
            "-Xwrapped-swift=-coverage-prefix-pwd-is-dot",
        ],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/debug_settings:simple",
    )

    for target in ["simple", "binary"]:
        filtered_coverage_test(
            name = "{}_filtered_{}".format(name, target),
            tags = all_tags,
            not_expected_argv = [
                "-profile-generate",
                "-profile-coverage-mapping",
                "-Xwrapped-swift=-coverage-prefix-pwd-is-dot",
                "-coverage-prefix-map",
            ],
            mnemonic = "SwiftCompile",
            target_under_test = "//test/fixtures/debug_settings:" + target,
        )

    dependency_coverage_test(
        name = "{}_selected_dependency".format(name),
        tags = all_tags,
        expected_argv = [
            "-profile-generate",
            "-profile-coverage-mapping",
            "-Xwrapped-swift=-coverage-prefix-pwd-is-dot",
        ],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/debug_settings:simple",
    )

    # Swift instrumentation follows the filter for the target itself, even
    # when one of its dependencies is instrumented.
    dependency_coverage_test(
        name = "{}_filtered_binary_with_instrumented_dependency".format(name),
        tags = all_tags,
        not_expected_argv = [
            "-profile-generate",
            "-profile-coverage-mapping",
            "-Xwrapped-swift=-coverage-prefix-pwd-is-dot",
            "-coverage-prefix-map",
        ],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/debug_settings:module_path_binary",
    )

    dependency_coverage_test(
        name = "{}_filtered_binary_runtime".format(name),
        tags = all_tags,
        expected_argv = ["-fprofile-instr-generate"],
        mnemonic = "CppLink",
        target_compatible_with = ["@platforms//os:macos"],
        target_under_test = "//test/fixtures/debug_settings:module_path_binary",
    )

    # On Linux the profile runtime comes from the Swift toolchain, not from the
    # C++ toolchain's driver, whose LLVM may write another profile version.
    for cpu in ["aarch64", "x86_64"]:
        dependency_coverage_test(
            name = "{}_filtered_binary_swift_profile_runtime_{}".format(name, cpu),
            tags = all_tags,
            expected_argv = [
                "-u__llvm_profile_runtime",
                "/lib/swift/clang/lib/linux/libclang_rt.profile-{}.a".format(cpu),
            ],
            not_expected_argv = ["-fprofile-instr-generate"],
            mnemonic = "CppLink",
            target_compatible_with = [
                "@platforms//cpu:{}".format(cpu),
                "@platforms//os:linux",
            ],
            target_under_test = "//test/fixtures/debug_settings:module_path_binary",
        )

    # A toolchain whose files aren't inputs can't be checked for the runtime,
    # so it keeps linking the C++ toolchain's.
    root_toolchain_dependency_coverage_test(
        name = "{}_filtered_binary_root_toolchain_runtime".format(name),
        tags = all_tags,
        expected_argv = ["-fprofile-instr-generate"],
        not_expected_argv = ["-u__llvm_profile_runtime"],
        mnemonic = "CppLink",
        target_compatible_with = ["@platforms//os:linux"],
        target_under_test = "//test/fixtures/debug_settings:module_path_binary",
    )

    disabled_coverage_prefix_map_test(
        name = "{}_prefix_map".format(name),
        tags = all_tags,
        expected_argv = [
            "-profile-generate",
            "-profile-coverage-mapping",
        ],
        not_expected_argv = [
            "-Xwrapped-swift=-coverage-prefix-pwd-is-dot",
            "-coverage-prefix-map",
        ],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/debug_settings:simple",
    )

    coverage_xcode_prefix_map_test(
        name = "{}_xcode_prefix_map".format(name),
        tags = all_tags,
        expected_argv = [
            "-coverage-prefix-map",
            "__BAZEL_XCODE_DEVELOPER_DIR__=/PLACEHOLDER_DEVELOPER_DIR",
        ],
        target_compatible_with = ["@platforms//os:macos"],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/debug_settings:simple",
    )

    coverage_xcode_prefix_map_test(
        name = "{}_xcode_prefix_map_unsupported_developer_dir".format(name),
        tags = all_tags,
        not_expected_argv = [
            "__BAZEL_XCODE_DEVELOPER_DIR__=/PLACEHOLDER_DEVELOPER_DIR",
        ],
        target_compatible_with = ["@platforms//os:macos"],
        mnemonic = "SwiftCompile",
        target_under_test = "//test/fixtures/internal_feature_command_lines:unsupported_developer_dir",
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
