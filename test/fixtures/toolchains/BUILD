load(
    "//swift/toolchains:swift_toolchain.bzl",
    "swift_toolchain",
)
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
    name = "_toolchain_linux_x86_64",
    arch = "x86_64",
    os = "linux",
    parsed_version = "6.3",
    root = ".",
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
)

toolchain(
    name = "toolchain_linux_x86_64",
    toolchain = ":_toolchain_linux_x86_64",
    toolchain_type = "//toolchains:toolchain_type",
)

swift_toolchain(
    name = "_toolchain_linux_x86_64_with_sdkroot",
    arch = "x86_64",
    linker_inputs = ["fake_sdk.so"],
    os = "linux",
    parsed_version = "6.3",
    root = ".",
    sdkroot = "testpath",
    version_file = ".swift_version",
    visibility = ["//test:__subpackages__"],
)

toolchain(
    name = "toolchain_linux_x86_64_with_sdkroot",
    toolchain = ":_toolchain_linux_x86_64_with_sdkroot",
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
