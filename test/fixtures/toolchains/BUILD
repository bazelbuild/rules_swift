load(
    "//swift/toolchains:swift_toolchain.bzl",
    "swift_toolchain",
)
load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("//test/fixtures:common.bzl", "FIXTURE_TAGS", "forward_swift_toolchain_info")

exports_files(["fake_swift_driver.sh"])

swift_toolchain(
    name = "_toolchain_macos_arm64_with_sdkroot",
    arch = "arm64",
    os = "macos",
    parsed_version = "6.3",
    root = ".",
    sdkroot = "testpath",
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
)

toolchain(
    name = "toolchain_macos_arm64_with_sdkroot",
    toolchain = ":_toolchain_macos_arm64_with_sdkroot",
    toolchain_type = "//toolchains:toolchain_type",
)

# A library the toolchain below adds to every Swift target, as an SDK's
# libraries are. Its define shows up in the compile's command line.
cc_library(
    name = "toolchain_implicit_dep",
    defines = ["TOOLCHAIN_IMPLICIT_DEP"],
    tags = FIXTURE_TAGS,
)

swift_toolchain(
    name = "_toolchain_macos_arm64_with_implicit_deps",
    arch = "arm64",
    implicit_deps = [":toolchain_implicit_dep"],
    os = "macos",
    parsed_version = "6.3",
    root = ".",
    sdkroot = "testpath",
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
)

toolchain(
    name = "toolchain_macos_arm64_with_implicit_deps",
    toolchain = ":_toolchain_macos_arm64_with_implicit_deps",
    toolchain_type = "//toolchains:toolchain_type",
)

swift_toolchain(
    name = "_toolchain_windows_x86_64_with_sdkroot",
    arch = "x86_64",
    env = {"Path": ""},
    linker_inputs = ["fake_sdk.lib"],
    os = "windows",
    parsed_version = "6.3",
    root = ".",
    sdkroot = "testpath",
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
    xctest_version = "development",
)

toolchain(
    name = "toolchain_windows_x86_64_with_sdkroot",
    toolchain = ":_toolchain_windows_x86_64_with_sdkroot",
    toolchain_type = "//toolchains:toolchain_type",
)

swift_toolchain(
    name = "toolchain_with_custom_driver",
    arch = "arm64",
    os = "macos",
    parsed_version = "6.3",
    root = ".",
    sdkroot = "testpath",
    swift_executable = ":fake_swift_driver.sh",
    tags = FIXTURE_TAGS,
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
)

forward_swift_toolchain_info(
    name = "resolved_swift_toolchain",
    tags = FIXTURE_TAGS,
    visibility = ["//test:__subpackages__"],
)
