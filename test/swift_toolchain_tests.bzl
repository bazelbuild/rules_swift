"""Tests for swift toolchain."""

load(
    "//test/rules:action_command_line_test.bzl",
    "action_command_line_test",
    "make_action_command_line_test_rule",
)

toolchain_macos_arm64_with_sdkroot_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:extra_toolchains": ["//test/fixtures/toolchains:toolchain_macos_arm64_with_sdkroot"],
    },
)

toolchain_windows_x86_64_with_sdkroot_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:extra_toolchains": ["//test/fixtures/toolchains:toolchain_windows_x86_64_with_sdkroot"],
    },
)

toolchain_with_implicit_deps_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:extra_toolchains": ["//test/fixtures/toolchains:toolchain_macos_arm64_with_implicit_deps"],
    },
)

toolchain_with_implicit_deps_opted_out_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:extra_toolchains": ["//test/fixtures/toolchains:toolchain_macos_arm64_with_implicit_deps"],
        "//command_line_option:features": ["swift.no_toolchain_implicit_deps"],
    },
)

def swift_toolchain_test_suite(name, tags = []):
    """Test suite for swift_toolchain's provider.

    Args:
        name: The base name to be used in targets created by this macro.
        tags: Additional tags to apply to each test.
    """
    all_tags = [name] + tags

    # Make sure the -sdk argument is appended
    toolchain_macos_arm64_with_sdkroot_test(
        name = "{}_with_sdkroot".format(name),
        expected_argv = ["-target", "-sdk", "testpath"],
        mnemonic = "SwiftCompile",
        tags = all_tags,
        target_under_test = "//test/fixtures/basic:first",
    )

    # On Windows the SDK path goes through the worker, which makes it absolute
    toolchain_windows_x86_64_with_sdkroot_test(
        name = "{}_windows_with_sdkroot".format(name),
        expected_argv = ["-Xwrapped-swift=-sdk=testpath"],
        mnemonic = "SwiftCompile",
        not_expected_argv = ["-sdk testpath"],
        tags = all_tags,
        target_under_test = "//test/fixtures/basic:first",
    )

    # The toolchain's implicit_deps reach every Swift compile...
    toolchain_with_implicit_deps_test(
        name = "{}_implicit_deps".format(name),
        expected_argv = ["-Xcc -DTOOLCHAIN_IMPLICIT_DEP"],
        mnemonic = "SwiftCompile",
        tags = all_tags,
        target_under_test = "//test/fixtures/basic:first",
    )

    # ...except a target's with swift.no_toolchain_implicit_deps.
    toolchain_with_implicit_deps_opted_out_test(
        name = "{}_no_toolchain_implicit_deps".format(name),
        expected_argv = ["-target"],
        mnemonic = "SwiftCompile",
        not_expected_argv = ["-Xcc -DTOOLCHAIN_IMPLICIT_DEP"],
        tags = all_tags,
        target_under_test = "//test/fixtures/basic:first",
    )

    action_command_line_test(
        name = "{}_linux_sdk_from_cc_sysroot".format(name),
        expected_argv = ["-sdk", "swift_ubuntu22.04_amd64_sysroot"],
        mnemonic = "SwiftCompile",
        tags = all_tags,
        target_compatible_with = [
            "@platforms//cpu:x86_64",
            "@platforms//os:linux",
        ],
        target_under_test = "//test/fixtures/basic:first",
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
