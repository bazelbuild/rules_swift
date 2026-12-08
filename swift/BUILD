load("@bazel_skylib//:bzl_library.bzl", "bzl_library")
load("@bazel_skylib//rules:common_settings.bzl", "bool_flag")
load(
    "//swift/internal:build_settings.bzl",
    "per_module_swiftcopt_flag",
    "repeatable_string_flag",
    "universal_label_flag",
)
load(":swift_interop_hint.bzl", "swift_interop_hint")
load(":swift_module_mapping.bzl", "swift_module_mapping")

package(default_visibility = ["//visibility:public"])

exports_files(
    ["providers.bzl"],
    visibility = ["//doc:__pkg__"],
)

licenses(["notice"])

bzl_library(
    name = "extensions",
    srcs = ["extensions.bzl"],
    deps = [
        "//swift/internal/extensions:standalone_toolchain",
        "//swift/internal/extensions:swift_sdk_releases",
        "//swift/internal/extensions:toolchains",
    ],
)

bzl_library(
    name = "module_name",
    srcs = ["module_name.bzl"],
    deps = [
        "@bazel_skylib//lib:types",
    ],
)

bzl_library(
    name = "providers",
    srcs = ["providers.bzl"],
    deps = [
        "@bazel_skylib//lib:sets",
        "@bazel_skylib//lib:types",
    ],
)

bzl_library(
    name = "swift_binary",
    srcs = ["swift_binary.bzl"],
    deps = [
        ":module_name",
        ":providers",
        "//swift/internal:binary_attrs",
        "//swift/internal:compiling",
        "//swift/internal:feature_names",
        "//swift/internal:features",
        "//swift/internal:linking",
        "//swift/internal:providers",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@bazel_skylib//lib:paths",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_helper",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_clang_module_aspect",
    srcs = ["swift_clang_module_aspect.bzl"],
    deps = [
        ":module_name",
        ":providers",
        ":swift_interop_info",
        "//swift/internal:compiling",
        "//swift/internal:feature_names",
        "//swift/internal:features",
        "//swift/internal:linking",
        "//swift/internal:module_maps",
        "//swift/internal:output_groups",
        "//swift/internal:providers",
        "//swift/internal:swift_interop_info",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
        "@rules_cc//cc/common:objc_info",
    ],
)

bzl_library(
    name = "swift_common",
    srcs = ["swift_common.bzl"],
    deps = [
        "//swift/internal:actions",
        "//swift/internal:attrs",
        "//swift/internal:compiling",
        "//swift/internal:features",
        "//swift/internal:interface_synthesizing",
        "//swift/internal:linking",
        "//swift/internal:symbol_graph_extracting",
        "//swift/internal:toolchain_utils",
    ],
)

bzl_library(
    name = "swift_compiler_plugin",
    srcs = ["swift_compiler_plugin.bzl"],
    deps = [
        ":module_name",
        ":providers",
        "//swift/internal:binary_attrs",
        "//swift/internal:compiling",
        "//swift/internal:linking",
        "//swift/internal:output_groups",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@apple_support//lib:apple_support",
        "@apple_support//lib:lipo",
        "@apple_support//lib:transitions",
        "@bazel_skylib//lib:dicts",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_compiler_plugin_import",
    srcs = ["swift_compiler_plugin_import.bzl"],
    deps = [
        "//swift/internal:providers",
    ],
)

bzl_library(
    name = "swift_cross_import_overlay",
    srcs = ["swift_cross_import_overlay.bzl"],
    deps = [
        ":providers",
        "//swift/internal:providers",
    ],
)

bzl_library(
    name = "swift_extract_symbol_graph",
    srcs = ["swift_extract_symbol_graph.bzl"],
    deps = [
        ":providers",
        ":swift_symbol_graph_aspect",
    ],
)

bzl_library(
    name = "swift_feature_allowlist",
    srcs = ["swift_feature_allowlist.bzl"],
    deps = [
        ":providers",
        "//swift/internal:package_specs",
    ],
)

bzl_library(
    name = "swift_import",
    srcs = ["swift_import.bzl"],
    deps = [
        ":providers",
        ":swift_clang_module_aspect",
        "//swift/internal:attrs",
        "//swift/internal:compiling",
        "//swift/internal:features",
        "//swift/internal:providers",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@bazel_skylib//lib:dicts",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_interop_hint",
    srcs = ["swift_interop_hint.bzl"],
    deps = [
        ":swift_interop_info",
    ],
)

bzl_library(
    name = "swift_interop_info",
    srcs = ["swift_interop_info.bzl"],
    deps = [
        "//swift/internal:swift_interop_info",
    ],
)

bzl_library(
    name = "swift_library",
    srcs = ["swift_library.bzl"],
    deps = [
        ":module_name",
        ":providers",
        ":swift_clang_module_aspect",
        "//swift/internal:attrs",
        "//swift/internal:build_settings",
        "//swift/internal:compiling",
        "//swift/internal:feature_names",
        "//swift/internal:features",
        "//swift/internal:linking",
        "//swift/internal:output_groups",
        "//swift/internal:providers",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@bazel_skylib//lib:dicts",
        "@bazel_skylib//lib:sets",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_library_group",
    srcs = ["swift_library_group.bzl"],
    deps = [
        ":providers",
        ":swift_clang_module_aspect",
        "//swift/internal:attrs",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
        "@rules_cc//cc/common:objc_info",
    ],
)

bzl_library(
    name = "swift_module_mapping",
    srcs = ["swift_module_mapping.bzl"],
    deps = [
        "//swift/internal:providers",
    ],
)

bzl_library(
    name = "swift_module_mapping_test",
    srcs = ["swift_module_mapping_test.bzl"],  # keep
    deps = [
        ":providers",
        "//swift/internal:providers",
    ],
)

bzl_library(
    name = "swift_overlay",
    srcs = ["swift_overlay.bzl"],
    deps = [
        ":providers",
        ":swift_clang_module_aspect",
        "//swift/internal:attrs",
        "//swift/internal:feature_names",
        "//swift/internal:providers",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_overlay_helpers",
    srcs = ["swift_overlay_helpers.bzl"],
    deps = [
        "//swift/internal:providers",
    ],
)

bzl_library(
    name = "swift_package_configuration",
    srcs = ["swift_package_configuration.bzl"],
    deps = [
        ":providers",
        "//swift/internal:package_specs",
    ],
)

bzl_library(
    name = "swift_symbol_graph_aspect",
    srcs = ["swift_symbol_graph_aspect.bzl"],
    deps = [
        "//swift/internal:swift_symbol_graph_aspect",
        "//swift/internal:toolchain_utils",
        "@bazel_skylib//lib:dicts",
    ],
)

bzl_library(
    name = "swift_synthesize_interface_aspect",
    srcs = ["swift_synthesize_interface_aspect.bzl"],
    deps = [
        ":providers",
        ":swift_clang_module_aspect",
        "//swift/internal:features",
        "//swift/internal:interface_synthesizing",
        "//swift/internal:toolchain_utils",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift_toolchain_tool",
    srcs = ["swift_toolchain_tool.bzl"],
    deps = [
        "//swift/internal:toolchain_utils",
        "@bazel_skylib//lib:shell",
    ],
)

bzl_library(
    name = "swift_test",
    srcs = ["swift_test.bzl"],  # keep
    deps = [
        ":module_name",
        ":providers",
        "//swift/internal:binary_attrs",
        "//swift/internal:compiling",
        "//swift/internal:env_expansion",
        "//swift/internal:feature_names",
        "//swift/internal:interface_synthesizing",
        "//swift/internal:linking",
        "//swift/internal:output_groups",
        "//swift/internal:providers",
        "//swift/internal:swift_symbol_graph_aspect",
        "//swift/internal:symbol_graph_extracting",
        "//swift/internal:toolchain_utils",
        "//swift/internal:utils",
        "@bazel_skylib//lib:dicts",
        "@bazel_skylib//lib:paths",
        "@rules_cc//cc/common:cc_common",
        "@rules_cc//cc/common:cc_info",
    ],
)

bzl_library(
    name = "swift",
    srcs = ["swift.bzl"],
    deps = [
        ":providers",
        ":swift_binary",
        ":swift_clang_module_aspect",
        ":swift_common",
        ":swift_compiler_plugin",
        ":swift_compiler_plugin_import",
        ":swift_cross_import_overlay",
        ":swift_extract_symbol_graph",
        ":swift_feature_allowlist",
        ":swift_import",
        ":swift_interop_hint",
        ":swift_interop_info",
        ":swift_library",
        ":swift_library_group",
        ":swift_module_mapping",
        ":swift_module_mapping_test",
        ":swift_overlay",
        ":swift_overlay_helpers",
        ":swift_package_configuration",
        ":swift_symbol_graph_aspect",
        ":swift_synthesize_interface_aspect",
        ":swift_test",
        ":swift_toolchain_tool",
        "//swift/internal:system_clang_module",
        "//swift/internal:system_module_group",
        "//swift/internal:system_swiftinterface",
        "//swift/internal:system_swiftmodule",
    ],
)

# Additional Swift compiler flags that will be applied to all `SwiftCompile`
# actions in non-execution configurations (but not module interface compile
# actions or Clang module compile actions).
repeatable_string_flag(
    name = "copt",
    build_setting_default = [],
    visibility = ["//visibility:public"],
)

# Additional Swift compiler flags that will be applied to all `SwiftCompile`
# actions in execution configurations (but not module interface compile
# actions or Clang module compile actions).
repeatable_string_flag(
    name = "exec_copt",
    build_setting_default = [],
    visibility = ["//visibility:public"],
)

# An aspect hint that enables module map generation for a non-Swift,
# non-Objective-C target, deriving the module name automatically based on the
# hinted target's label.
swift_interop_hint(
    name = "auto_module",
)

# An aspect hint that suppresses generation of a module for a non-Swift target
# that would otherwise generate one by default, like an `objc_library`.
swift_interop_hint(
    name = "no_module",
    suppressed = True,
)

# User settable flag that specifies additional Swift copts on a per-swiftmodule basis.
per_module_swiftcopt_flag(
    name = "per_module_swiftcopt",
    build_setting_default = [],
)

# NOTE: Enabling this flag will transition --proto_compiler to
# //tools/protoc_wrapper:protoc for swift_grpc_library and swift_proto_library,
# unless you set --proto_compiler manually.
# If you use this flag, we recommend to also set
# --proto_compiler=@rules_swift//tools/protoc_wrapper:protoc to
# ensure that the same proto compiler is used across your builds.
bool_flag(
    name = "universal_tools",
    build_setting_default = False,
)

# Use the protobuf persistent worker protocol instead of JSON.
bool_flag(
    name = "use_proto_worker",
    build_setting_default = False,
)

config_setting(
    name = "use_proto_worker_enabled",
    flag_values = {":use_proto_worker": "true"},
    visibility = ["//tools/worker:__pkg__"],
)

config_setting(
    name = "universal_tools_config",
    flag_values = {
        "//swift:universal_tools": "true",
    },
)

# Allows a user to override the default Swift driver during a build, if the
# toolchain is using the default.
universal_label_flag(
    name = "default_swift_executable",
    build_setting_default = ":empty",
    visibility = ["//visibility:public"],
)

# Empty filegroup used as the default value for `:default_swift_executable`
# since the `build_setting_default` value is required.
filegroup(
    name = "empty",
    visibility = ["//visibility:private"],
)

# Provides the mapping that will be passed to the compiler as module aliases.
label_flag(
    name = "module_mapping",
    build_setting_default = ":empty_module_mapping",
    visibility = ["//visibility:public"],
)

# The default empty module mapping used when the `:module_mapping` flag is not
# set.
swift_module_mapping(
    name = "empty_module_mapping",
    aliases = {},
    visibility = ["//visibility:private"],
)
