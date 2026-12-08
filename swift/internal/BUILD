load("@bazel_skylib//:bzl_library.bzl", "bzl_library")
load("@rules_cc//cc:cc_library.bzl", "cc_library")

licenses(["notice"])

exports_files(
    [
        "swift_toolchain_tool.bat.tpl",
        "swift_toolchain_tool.sh.tpl",
    ],
    visibility = ["//visibility:public"],
)

# Indirection needed to prevent using `objc_library` outside of macOS
alias(
    name = "swizzle_absolute_xcttestsourcelocation",
    actual = select({
        "@apple_support//configs:apple": (
            "@apple_support//lib:swizzle_absolute_xcttestsourcelocation"
        ),
        "//conditions:default": ":dummy_swizzle_absolute_xcttestsourcelocation",
    }),
    visibility = ["//visibility:public"],
)

cc_library(
    name = "dummy_swizzle_absolute_xcttestsourcelocation",
)

# Starlark libraries

bzl_library(
    name = "actions",
    srcs = ["actions.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":features",
        "//swift/toolchains/config:action_config",
        "@bazel_skylib//lib:types",
    ],
)

bzl_library(
    name = "attrs",
    srcs = ["attrs.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = [
        ":providers",
        "@bazel_skylib//lib:dicts",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "autolinking",
    srcs = ["autolinking.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":action_names",
        ":actions",
        "//swift/toolchains/config:action_config",
    ],
)

bzl_library(
    name = "binary_attrs",
    srcs = ["binary_attrs.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":attrs",
        "//swift:swift_clang_module_aspect",
        "@bazel_skylib//lib:dicts",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "build_settings",
    srcs = ["build_settings.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = ["@bazel_skylib//rules:common_settings"],
)

bzl_library(
    name = "compiling",
    srcs = ["compiling.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = [
        ":action_names",
        ":actions",
        ":attrs",
        ":debugging",
        ":explicit_module_map_file",
        ":feature_names",
        ":features",
        ":module_maps",
        ":utils",
        ":wmo",
        "//swift:providers",
        "@bazel_features//:features",
        "@bazel_skylib//lib:paths",
        "@bazel_skylib//lib:sets",
        "@rules_cc//cc/common:cc_common",
    ],
)

bzl_library(
    name = "debugging",
    srcs = ["debugging.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":action_names",
        ":actions",
        ":feature_names",
        ":features",
        "@bazel_skylib//lib:paths",
        "@rules_cc//cc/common:cc_common",
    ],
)

bzl_library(
    name = "developer_dirs",
    srcs = ["developer_dirs.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = ["@bazel_skylib//lib:paths"],
)

bzl_library(
    name = "features",
    srcs = ["features.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = [
        ":feature_names",
        ":package_specs",
        ":target_triples",
        "@bazel_skylib//lib:collections",
        "@bazel_skylib//lib:new_sets",
        "@bazel_skylib//rules:common_settings",
        "@rules_cc//cc/common:cc_common",
    ],
)

bzl_library(
    name = "interface_synthesizing",
    srcs = ["interface_synthesizing.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":action_names",
        ":actions",
        ":features",
        ":toolchain_utils",
        ":utils",
        "//swift:providers",
    ],
)

bzl_library(
    name = "linking",
    srcs = ["linking.bzl"],
    visibility = [
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = [
        ":action_names",
        ":actions",
        ":autolinking",
        ":debugging",
        ":developer_dirs",
        ":feature_names",
        ":features",
        ":toolchain_utils",
        ":utils",
        "//swift:providers",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "module_maps",
    srcs = ["module_maps.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = ["@bazel_skylib//lib:paths"],
)

bzl_library(
    name = "swift_autoconfiguration",
    srcs = ["swift_autoconfiguration.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":toolchain_utils",
        "//swift/internal:feature_names",
    ],
)

bzl_library(
    name = "swift_symbol_graph_aspect",
    srcs = ["swift_symbol_graph_aspect.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":features",
        ":providers",
        ":symbol_graph_extracting",
        ":toolchain_utils",
        ":utils",
        "//swift:providers",
        "//swift:swift_clang_module_aspect",
        "@bazel_skylib//lib:dicts",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "symbol_graph_extracting",
    srcs = ["symbol_graph_extracting.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":action_names",
        ":actions",
        ":features",
        ":toolchain_utils",
        ":utils",
        "//swift:providers",
    ],
)

bzl_library(
    name = "toolchain_utils",
    srcs = ["toolchain_utils.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = ["@rules_cc//cc:find_cc_toolchain"],
)

bzl_library(
    name = "utils",
    srcs = ["utils.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
    deps = [
        ":providers",
        "@bazel_features//:features",
        "@bazel_skylib//lib:paths",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "wmo",
    srcs = ["wmo.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":feature_names",
    ],
)

# keep
bzl_library(
    name = "feature_names",
    srcs = ["feature_names.bzl"],
    visibility = [
        "//mixed_language:__subpackages__",
        "//swift:__subpackages__",
    ],
)

# keep
bzl_library(
    name = "output_groups",
    srcs = ["output_groups.bzl"],
    visibility = [
        "//proto:__subpackages__",
        "//swift:__subpackages__",
    ],
)

bzl_library(
    name = "system_clang_module",
    srcs = ["system_clang_module.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        "//swift:providers",
        "//swift:swift_common",
        "//swift/internal:compiling",
        "//swift/internal:feature_names",
        "//swift/internal:system_module_transition",
        "//swift/internal:toolchain_utils",
        "@bazel_skylib//lib:dicts",
        "@bazel_skylib//lib:paths",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "system_module_group",
    srcs = ["system_module_group.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":utils",
        "//swift:providers",
        "//swift/internal:system_module_transition",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "system_swiftmodule",
    srcs = ["system_swiftmodule.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        ":utils",
        "//swift:providers",
        "//swift/internal:system_module_transition",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "system_swiftinterface",
    srcs = ["system_swiftinterface.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        "//swift:providers",
        "//swift:swift_common",
        "//swift/internal:compiling",
        "//swift/internal:feature_names",
        "//swift/internal:toolchain_utils",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "explicit_module_map_file",
    srcs = ["explicit_module_map_file.bzl"],
    visibility = ["//swift:__subpackages__"],
    deps = [
        "@bazel_features//:features",
        "@bazel_skylib//lib:paths",
    ],
)

bzl_library(
    name = "action_names",
    srcs = ["action_names.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "env_expansion",
    srcs = ["env_expansion.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "package_specs",
    srcs = ["package_specs.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "providers",
    srcs = ["providers.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "swift_interop_info",
    srcs = ["swift_interop_info.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "system_module_transition",
    srcs = ["system_module_transition.bzl"],
    visibility = ["//swift:__subpackages__"],
)

bzl_library(
    name = "target_triples",
    srcs = ["target_triples.bzl"],
    visibility = ["//swift:__subpackages__"],
)
