"""Tests for swift toolchain."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("//swift:providers.bzl", "SwiftToolchainInfo")
load("//test/fixtures:common.bzl", "FIXTURE_TAGS")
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

_STATIC_MSVC_RUNTIME_FEATURES = ["-dynamic_link_msvcrt", "static_link_msvcrt"]

debug_msvc_runtime_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:compilation_mode": "dbg",
    },
)

static_msvc_runtime_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:features": _STATIC_MSVC_RUNTIME_FEATURES,
    },
)

static_debug_msvc_runtime_test = make_action_command_line_test_rule(
    config_settings = {
        "//command_line_option:compilation_mode": "dbg",
        "//command_line_option:features": _STATIC_MSVC_RUNTIME_FEATURES,
    },
)

_RELEASE_DLL_CRT_NODEFAULTLIBS = [
    "-NODEFAULTLIB:msvcrt.lib",
    "-NODEFAULTLIB:msvcprt.lib",
]

_DLL_CRT_NODEFAULTLIBS = _RELEASE_DLL_CRT_NODEFAULTLIBS + [
    "-NODEFAULTLIB:msvcrtd.lib",
    "-NODEFAULTLIB:msvcprtd.lib",
]

def _exec_swift_toolchain_impl(ctx):
    return [ctx.attr.toolchain[SwiftToolchainInfo]]

# Forwards the Swift toolchain resolved for an exec tool, such as
# `//tools/test_discoverer`.
_exec_swift_toolchain = rule(
    implementation = _exec_swift_toolchain_impl,
    attrs = {
        "toolchain": attr.label(
            cfg = "exec",
            mandatory = True,
            providers = [SwiftToolchainInfo],
        ),
    },
)

def _dll_crt_link_flags_test_impl(ctx):
    env = analysistest.begin(ctx)
    swift_toolchain = analysistest.target_under_test(env)[SwiftToolchainInfo]
    ignored = [
        flag
        for cc_info in swift_toolchain.implicit_deps_providers.cc_infos
        for linker_input in cc_info.linking_context.linker_inputs.to_list()
        for flag in linker_input.user_link_flags
        if flag.startswith("-NODEFAULTLIB:")
    ]
    asserts.equals(
        env,
        ctx.attr.expected_ignored,
        ignored,
        "DLL CRT libraries that the Swift link flags ignore",
    )
    return analysistest.end(env)

def _make_dll_crt_link_flags_test_rule(config_settings):
    return analysistest.make(
        _dll_crt_link_flags_test_impl,
        attrs = {
            "expected_ignored": attr.string_list(mandatory = True),
        },
        config_settings = config_settings,
    )

debug_msvc_runtime_link_flags_test = _make_dll_crt_link_flags_test_rule({
    "//command_line_option:compilation_mode": "dbg",
})

static_msvc_runtime_link_flags_test = _make_dll_crt_link_flags_test_rule({
    "//command_line_option:features": _STATIC_MSVC_RUNTIME_FEATURES,
})

static_debug_msvc_runtime_link_flags_test = _make_dll_crt_link_flags_test_rule({
    "//command_line_option:compilation_mode": "dbg",
    "//command_line_option:features": _STATIC_MSVC_RUNTIME_FEATURES,
})

exec_static_msvc_runtime_link_flags_test = _make_dll_crt_link_flags_test_rule({
    "//command_line_option:host_features": _STATIC_MSVC_RUNTIME_FEATURES,
})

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

    # Swift objects must request the same MSVC runtime library as the C/C++
    # code they are linked with.
    action_command_line_test(
        name = "{}_windows_dynamic_msvc_runtime".format(name),
        expected_argv = ["-libc MD"],
        mnemonic = "SwiftCompile",
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/basic:first",
    )

    debug_msvc_runtime_test(
        name = "{}_windows_debug_dynamic_msvc_runtime".format(name),
        expected_argv = ["-libc MDd"],
        mnemonic = "SwiftCompile",
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/basic:first",
    )

    static_msvc_runtime_test(
        name = "{}_windows_static_msvc_runtime".format(name),
        expected_argv = ["-libc MT"],
        mnemonic = "SwiftCompile",
        not_expected_argv = ["-libc MD"],
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/basic:first",
    )

    static_debug_msvc_runtime_test(
        name = "{}_windows_static_debug_msvc_runtime".format(name),
        expected_argv = ["-libc MTd"],
        mnemonic = "SwiftCompile",
        not_expected_argv = ["-libc MDd"],
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/basic:first",
    )

    # Objects from the Swift SDK, such as `swiftrt.obj`, name the release DLL
    # CRT as a default library, so every link that does not use it must ignore
    # it, and a static CRT link must ignore the debug DLL CRT too.
    debug_msvc_runtime_link_flags_test(
        name = "{}_windows_debug_dynamic_msvc_runtime_link_flags".format(name),
        expected_ignored = _RELEASE_DLL_CRT_NODEFAULTLIBS,
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/toolchains:resolved_swift_toolchain",
    )

    static_msvc_runtime_link_flags_test(
        name = "{}_windows_static_msvc_runtime_link_flags".format(name),
        expected_ignored = _DLL_CRT_NODEFAULTLIBS,
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/toolchains:resolved_swift_toolchain",
    )

    static_debug_msvc_runtime_link_flags_test(
        name = "{}_windows_static_debug_msvc_runtime_link_flags".format(name),
        expected_ignored = _DLL_CRT_NODEFAULTLIBS,
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "//test/fixtures/toolchains:resolved_swift_toolchain",
    )

    _exec_swift_toolchain(
        name = "{}_exec_swift_toolchain".format(name),
        tags = FIXTURE_TAGS,
        target_compatible_with = ["@platforms//os:windows"],
        toolchain = "//test/fixtures/toolchains:resolved_swift_toolchain",
    )

    exec_static_msvc_runtime_link_flags_test(
        name = "{}_windows_exec_static_msvc_runtime_link_flags".format(name),
        expected_ignored = _DLL_CRT_NODEFAULTLIBS,
        tags = all_tags,
        target_compatible_with = ["@platforms//os:windows"],
        target_under_test = "{}_exec_swift_toolchain".format(name),
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
