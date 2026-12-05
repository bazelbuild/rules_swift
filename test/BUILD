load("@bazel_skylib//:bzl_library.bzl", "bzl_library")
load(":additional_inputs_tests.bzl", "additional_inputs_test_suite")
load(":cc_library_tests.bzl", "cc_library_test_suite")
load(":compiler_plugin_tests.bzl", "compiler_plugin_test_suite")
load(":debug_settings_tests.bzl", "debug_settings_test_suite")
load(":embedded_tests.bzl", "embedded_test_suite")
load(":environment_tests.bzl", "environment_test_suite")
load(":generated_header_tests.bzl", "generated_header_test_suite")
load(":implementation_deps_tests.bzl", "implementation_deps_test_suite")
load(":interop_hints_tests.bzl", "interop_hints_test_suite")
load(":label_module_name_tests.bzl", "label_module_name_test_suite")
load(":layering_check_tests.bzl", "layering_check_test_suite")
load(":local_defines_tests.bzl", "local_defines_test_suite")
load(":lto_tests.bzl", "lto_test_suite")
load(":module_interface_tests.bzl", "module_interface_test_suite")
load(":module_mapping_tests.bzl", "module_mapping_test_suite")
load(":overlay_tests.bzl", "overlay_test_suite")
load(":package_configuration_tests.bzl", "package_configuration_test_suite")
load(":parallel_compilation_tests.bzl", "parallel_compilation_test_suite")
load(":proto_tests.bzl", "proto_test_suite")
load(":swift_test_and_binary_tests.bzl", "swift_test_and_binary_test_suite")
load(":swift_through_non_swift_tests.bzl", "swift_through_non_swift_test_suite")
load(":symbol_graphs_tests.bzl", "symbol_graphs_test_suite")
load(":synthesize_interface_tests.bzl", "synthesize_interface_test_suite")
load(":target_triples_tests.bzl", "target_triples_test_suite")
load(":tree_artifact_tests.bzl", "tree_artifact_test_suite")
load(":warnings_as_errors_tests.bzl", "warnings_as_errors_test_suite")

licenses(["notice"])

additional_inputs_test_suite(
    name = "additional_inputs",
)

cc_library_test_suite(
    name = "cc_library",
)

compiler_plugin_test_suite(
    name = "compiler_plugin",
)

debug_settings_test_suite(
    name = "debug_settings",
)

embedded_test_suite(
    name = "embedded",
)

environment_test_suite(
    name = "environment",
)

generated_header_test_suite(
    name = "generated_header",
)

implementation_deps_test_suite(
    name = "implementation_deps",
)

interop_hints_test_suite(
    name = "interop_hints",
)

label_module_name_test_suite(
    name = "label_module_name",
)

layering_check_test_suite(
    name = "layering_check",
)

local_defines_test_suite(
    name = "local_defines",
)

lto_test_suite(
    name = "lto",
)

module_interface_test_suite(
    name = "module_interface",
)

module_mapping_test_suite(
    name = "module_mapping",
)

overlay_test_suite(
    name = "overlay",
)

package_configuration_test_suite(
    name = "package_configuration",
)

parallel_compilation_test_suite(
    name = "parallel_compilation",
)

proto_test_suite(
    name = "proto",
)

swift_test_and_binary_test_suite(
    name = "swift_test_and_binary",
)

swift_through_non_swift_test_suite(
    name = "swift_through_non_swift",
)

symbol_graphs_test_suite(
    name = "symbol_graphs",
)

synthesize_interface_test_suite(
    name = "synthesize_interface",
)

target_triples_test_suite(
    name = "target_triples",
)

tree_artifact_test_suite(
    name = "tree_artifact",
)

warnings_as_errors_test_suite(
    name = "warnings_as_errors",
)

test_suite(
    name = "all_tests",
)

bzl_library(
    name = "starlark_tests_bzls",
    srcs = glob(["*.bzl"]),
    deps = [
        "//swift:module_name",
        "//swift:providers",
        "//swift:swift_clang_module_aspect",
        "//swift:swift_common",
        "//swift:swift_module_mapping_test",
        "//swift/internal:package_specs",
        "//swift/internal:target_triples",
        "//swift/toolchains/config:compile_config",
        "//test/rules:starlark_tests_bzls",
        "@bazel_skylib//lib:unittest",
        "@bazel_skylib//rules:build_test",
        "@build_bazel_apple_support//xcode:xcode_version_at_least",
    ],
)
