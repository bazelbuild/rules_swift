load(
    "@apple_support//configs:platforms.bzl",
    "APPLE_PLATFORMS_CONSTRAINTS",
)
load("@bazel_skylib//:bzl_library.bzl", "bzl_library")
load("@bazel_skylib//rules:common_settings.bzl", "bool_flag")
load("@rules_cc//cc/toolchains:feature.bzl", "cc_feature")
load("@rules_swift//swift/toolchains:xcode_swift_toolchain.bzl", "xcode_swift_toolchain")
load(
    "//swift/internal:feature_names.bzl",
    "SWIFT_FEATURE_MODULE_MAP_NO_PRIVATE_HEADERS",
)

licenses(["notice"])

cc_feature(
    name = "default_linux_sysroot_feature",
    feature_name = "rules_swift_default_linux_sysroot",
)

label_flag(
    name = "linux_sysroot_feature",
    build_setting_default = ":default_linux_sysroot_feature",
    visibility = ["//visibility:public"],
)

config_setting(
    name = "linux_sysroot_feature_is_default",
    flag_values = {
        ":linux_sysroot_feature": ":default_linux_sysroot_feature",
    },
    visibility = ["//visibility:public"],
)

# Whether the toolchains autoconfigured from the host (`@rules_swift_local_config`, which
# finds `swiftc` on the host's PATH at fetch time) take part in toolchain resolution. A build that
# registers its own Swift toolchain for Linux or Windows, and must not fall back to whatever the
# host has, sets `--@rules_swift//swift/toolchains:local_toolchains=false`.
bool_flag(
    name = "local_toolchains",
    build_setting_default = True,
    visibility = ["//visibility:public"],
)

config_setting(
    name = "local_toolchains_enabled",
    flag_values = {":local_toolchains": "true"},
    visibility = ["//visibility:public"],
)

toolchain(
    name = "linux-swift-toolchain_x86_64",
    exec_compatible_with = [
        "@platforms//os:linux",
        "@platforms//cpu:x86_64",
    ],
    target_compatible_with = [
        "@platforms//os:linux",
        "@platforms//cpu:x86_64",
    ],
    target_settings = [":local_toolchains_enabled"],
    toolchain = "@rules_swift_local_config//:linux-toolchain",
    toolchain_type = "//toolchains:toolchain_type",
    visibility = ["//visibility:public"],
)

toolchain(
    name = "linux-swift-toolchain_aarch64",
    exec_compatible_with = [
        "@platforms//os:linux",
        "@platforms//cpu:aarch64",
    ],
    target_compatible_with = [
        "@platforms//os:linux",
        "@platforms//cpu:aarch64",
    ],
    target_settings = [":local_toolchains_enabled"],
    toolchain = "@rules_swift_local_config//:linux-toolchain",
    toolchain_type = "//toolchains:toolchain_type",
    visibility = ["//visibility:public"],
)

_XCODE_FEATURE_VALUES = [
    # TODO: This should be removed so that private headers can be used with
    # explicit modules, but the build targets for CgRPC need to be cleaned
    # up first because they contain C++ code.
    SWIFT_FEATURE_MODULE_MAP_NO_PRIVATE_HEADERS,
]

xcode_swift_toolchain(
    name = "xcode-sdk-toolchain",
    features = _XCODE_FEATURE_VALUES,
    tags = ["manual"],
)

xcode_swift_toolchain(
    name = "xcode-toolchain",
    cross_import_overlays = ["@system_sdk//:all_cross_import_overlays"],
    features = _XCODE_FEATURE_VALUES,
    implicit_system_modules = "@system_sdk//:implicit_modules",
    system_modules = "@system_sdk//:all_modules",
    tags = ["manual"],
)

[
    toolchain(
        name = "xcode-sdk-toolchain-" + arch,
        exec_compatible_with = [
            "@platforms//os:macos",
        ],
        target_compatible_with = constraints,
        toolchain = ":xcode-sdk-toolchain",
        toolchain_type = "//toolchains:sdk_toolchain_type",
        visibility = ["//visibility:public"],
    )
    for arch, constraints in APPLE_PLATFORMS_CONSTRAINTS.items()
]

[
    toolchain(
        name = "xcode-toolchain-" + arch,
        exec_compatible_with = [
            "@platforms//os:macos",
        ],
        target_compatible_with = constraints,
        toolchain = ":xcode-toolchain",
        toolchain_type = "//toolchains:toolchain_type",
        visibility = ["//visibility:public"],
    )
    for arch, constraints in APPLE_PLATFORMS_CONSTRAINTS.items()
]

toolchain(
    name = "windows-swift-toolchain-x86_64",
    exec_compatible_with = [
        "@platforms//os:windows",
        "@platforms//cpu:x86_64",
    ],
    target_compatible_with = [
        "@platforms//os:windows",
        "@platforms//cpu:x86_64",
    ],
    target_settings = [":local_toolchains_enabled"],
    toolchain = "@rules_swift_local_config//:windows-toolchain",
    toolchain_type = "//toolchains:toolchain_type",
    visibility = ["//visibility:public"],
)

toolchain(
    name = "windows-swift-toolchain-aarch64",
    exec_compatible_with = [
        "@platforms//os:windows",
        "@platforms//cpu:aarch64",
    ],
    target_compatible_with = [
        "@platforms//os:windows",
        "@platforms//cpu:aarch64",
    ],
    target_settings = [":local_toolchains_enabled"],
    toolchain = "@rules_swift_local_config//:windows-toolchain",
    toolchain_type = "//toolchains:toolchain_type",
    visibility = ["//visibility:public"],
)

bzl_library(
    name = "swift_toolchain",
    srcs = ["swift_toolchain.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        "//swift:providers",
        "//swift/internal:action_names",
        "//swift/internal:attrs",
        "//swift/internal:autolinking",
        "//swift/internal:debugging",
        "//swift/internal:feature_names",
        "//swift/internal:features",
        "//swift/internal:providers",
        "//swift/internal:target_triples",
        "//swift/internal:utils",
        "//swift/internal:wmo",
        "//swift/toolchains/config:action_config",
        "//swift/toolchains/config:all_actions_config",
        "//swift/toolchains/config:compile_config",
        "//swift/toolchains/config:symbol_graph_config",
        "//swift/toolchains/config:synthesize_interface_config",
        "//swift/toolchains/config:tool_config",
        "@bazel_skylib//lib:dicts",
        "@bazel_skylib//lib:paths",
        "@bazel_skylib//rules:common_settings",
        "@rules_cc//cc:find_cc_toolchain",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_tools",
    srcs = ["swift_tools.bzl"],
    visibility = ["//visibility:public"],
    deps = ["//swift:providers"],
)

bzl_library(
    name = "xcode_swift_toolchain",
    srcs = ["xcode_swift_toolchain.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        "//swift:providers",
        "//swift/internal:action_names",
        "//swift/internal:attrs",
        "//swift/internal:feature_names",
        "//swift/internal:features",
        "//swift/internal:providers",
        "//swift/internal:target_triples",
        "//swift/internal:utils",
        "//swift/internal:wmo",
        "//swift/toolchains/config:action_config",
        "//swift/toolchains/config:all_actions_config",
        "//swift/toolchains/config:compile_config",
        "//swift/toolchains/config:compile_module_interface_config",
        "//swift/toolchains/config:symbol_graph_config",
        "//swift/toolchains/config:synthesize_interface_config",
        "//swift/toolchains/config:tool_config",
        "@bazel_skylib//lib:dicts",
        "@bazel_skylib//lib:paths",
        "@bazel_skylib//rules:common_settings",
        "@rules_cc//cc:find_cc_toolchain",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)
