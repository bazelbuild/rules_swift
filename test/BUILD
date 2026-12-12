load("@bazel_skylib//rules:build_test.bzl", "build_test")
load("@bazel_skylib//rules:common_settings.bzl", "bool_flag")
load("//test/hermetic_pcm:xcode_version_at_least.bzl", "xcode_version_at_least")
load(":additional_linker_inputs_tests.bzl", "additional_linker_inputs_test_suite")
load(":android_tests.bzl", "android_test_suite")
load(":aspect_tests.bzl", "aspect_tests")
load(":ast_file_tests.bzl", "ast_file_test_suite")
load(":bzl_test.bzl", "bzl_test")
load(":cc_library_tests.bzl", "cc_library_test_suite")
load(":compiler_arguments_tests.bzl", "compiler_arguments_test_suite")
load(":const_values_tests.bzl", "const_values_test_suite")
load(":coverage_settings_tests.bzl", "coverage_settings_test_suite")
load(":custom_swift_driver_tests.bzl", "custom_swift_driver_test_suite")
load(":custom_toolchain_linking_tests.bzl", "custom_toolchain_linking_test_suite")
load(":debug_settings_tests.bzl", "debug_settings_test_suite")
load(":environment_tests.bzl", "environment_test_suite")
load(":features_tests.bzl", "features_test_suite")
load(":generated_header_tests.bzl", "generated_header_test_suite")
load(":header_pruning_tests.bzl", "header_pruning_test_suite")
load(":imported_framework_tests.bzl", "imported_framework_test_suite")
load(":index_store_compress_tests.bzl", "index_store_compress_test_suite")
load(":interop_hints_tests.bzl", "interop_hints_test_suite")
load(":layering_check_tests.bzl", "layering_check_test_suite")
load(":local_defines_tests.bzl", "local_defines_test_suite")
load(":localized_strings_tests.bzl", "localized_strings_test_suite")
load(":macro_plugin_tests.bzl", "macro_plugin_test_suite")
load(":mainattr_tests.bzl", "mainattr_test_suite")
load(":mixed_language_tests.bzl", "mixed_language_test_suite")
load(":module_cache_settings_tests.bzl", "module_cache_settings_test_suite")
load(":module_interface_tests.bzl", "module_interface_test_suite")
load(":module_mapping_tests.bzl", "module_mapping_test_suite")
load(":output_file_map_tests.bzl", "output_file_map_test_suite")
load(":package_interface_tests.bzl", "package_interface_test_suite")
load(":pch_output_dir_tests.bzl", "pch_output_dir_test_suite")
load(":precompiled_modules_tests.bzl", "precompiled_modules_test_suite")
load(":private_deps_tests.bzl", "private_deps_test_suite")
load(":private_swiftinterface_tests.bzl", "private_swiftinterface_test_suite")
load(":runtime_deps_tests.bzl", "runtime_deps_test_suite")
load(":split_derived_files_tests.bzl", "split_derived_files_test_suite")
load(":swift_binary_linking_tests.bzl", "swift_binary_linking_test_suite")
load(":swift_through_non_swift_tests.bzl", "swift_through_non_swift_test_suite")
load(":swift_toolchain_tests.bzl", "swift_toolchain_test_suite")
load(":symbol_graphs_tests.bzl", "symbol_graphs_test_suite")
load(":synthesize_interface_tests.bzl", "synthesize_interface_test_suite")
load(":target_triples_tests.bzl", "target_triples_test_suite")
load(":tree_artifact_tests.bzl", "tree_artifact_test_suite")
load(":utils_tests.bzl", "utils_test_suite")
load(":warnings_as_errors_tests.bzl", "warnings_as_errors_test_suite")
load(":xctest_runner_tests.bzl", "xctest_runner_test_suite")

licenses(["notice"])

xcode_version_at_least(
    name = "xcode_at_least_26_4",
    minimum_version = "26.4",
    visibility = ["//test:__subpackages__"],
)

xcode_version_at_least(
    name = "xcode_at_least_27_0",
    minimum_version = "27.0",
    visibility = ["//test:__subpackages__"],
)

config_setting(
    name = "xcode_27_0_or_newer",
    flag_values = {":xcode_at_least_27_0": "True"},
    visibility = ["//test:__subpackages__"],
)

additional_linker_inputs_test_suite(name = "additional_linker_inputs")

android_test_suite(name = "android")

aspect_tests(name = "aspect_tests")

ast_file_test_suite(name = "ast_file")

cc_library_test_suite(name = "cc_library")

compiler_arguments_test_suite(name = "compiler_arguments")

const_values_test_suite(name = "const_values")

coverage_settings_test_suite(name = "coverage_settings")

custom_swift_driver_test_suite(name = "custom_swift_driver")

custom_toolchain_linking_test_suite(name = "custom_toolchain_linking")

debug_settings_test_suite(name = "debug_settings")

environment_test_suite(name = "environment")

features_test_suite(name = "features")

generated_header_test_suite(name = "generated_header")

header_pruning_test_suite(name = "header_pruning")

imported_framework_test_suite(name = "imported_framework")

index_store_compress_test_suite(name = "index_store_compress")

interop_hints_test_suite(name = "interop_hints")

layering_check_test_suite(name = "layering_check")

local_defines_test_suite(name = "local_defines")

localized_strings_test_suite(name = "localized_strings")

macro_plugin_test_suite(name = "macro_plugin")

mainattr_test_suite(name = "mainattr")

mixed_language_test_suite(name = "mixed_language")

module_cache_settings_test_suite(name = "module_cache_settings")

module_interface_test_suite(name = "module_interface")

module_mapping_test_suite(name = "module_mapping")

output_file_map_test_suite(name = "output_file_map")

private_deps_test_suite(name = "private_deps")

split_derived_files_test_suite(name = "split_derived_files")

swift_binary_linking_test_suite(name = "swift_binary_rules")

swift_through_non_swift_test_suite(name = "swift_through_non_swift")

swift_toolchain_test_suite(name = "swift_toolchain")

symbol_graphs_test_suite(name = "symbol_graphs")

synthesize_interface_test_suite(
    name = "synthesize_interface",
    # Don't run this on CI until Xcode 16.3 is available.
    tags = [
        "manual",
    ],
)

package_interface_test_suite(name = "package_interface")

pch_output_dir_test_suite(name = "pch_output_dir_settings")

precompiled_modules_test_suite(name = "precompiled_modules")

private_swiftinterface_test_suite(name = "private_swiftinterface")

target_triples_test_suite(name = "target_triples")

tree_artifact_test_suite(name = "tree_artifact")

utils_test_suite(name = "utils")

xctest_runner_test_suite(name = "xctest_runner")

runtime_deps_test_suite(name = "runtime_deps")

warnings_as_errors_test_suite(name = "warnings_as_errors")

test_suite(
    name = "all_tests",
)

bzl_test(
    name = "swift_bzl_test",
    src = "swift_bzl_macro.bzl",
    deps = ["//swift:providers"],
)

bool_flag(
    name = "apple_build_tests",
    build_setting_default = True,
)

config_setting(
    name = "apple_build_tests_enabled",
    flag_values = {":apple_build_tests": "True"},
    visibility = ["//visibility:public"],
)

# A non-root module can declare its own standalone toolchain.
build_test(
    name = "non_root_toolchain_test",
    targets = ["@rules_swift_non_root_toolchain_test//:swift_toolchain_exec"],
)

# A non-root module can reuse the root module's toolchain name.
build_test(
    name = "same_name_toolchain_test",
    targets = ["@rules_swift_same_name_toolchain_test//:swift_toolchain_exec"],
)
