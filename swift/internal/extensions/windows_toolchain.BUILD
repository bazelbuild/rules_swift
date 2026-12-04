# The swift.org Windows toolchain, unpacked from its installer by
# extract_windows_installer.ps1:
#
#   usr/                        The toolchain (usr/bin/swiftc.exe, clang, lld).
#   Runtimes/usr/               The Swift runtime DLLs that the toolchain's own
#                               executables and the programs it builds load.
#   Platforms/Windows.platform/ The Windows SDK (Developer/SDKs/Windows.sdk)
#                               and XCTest and Testing (Developer/Library).

load("@rules_swift//swift/toolchains:swift_toolchain.bzl", "swift_toolchain")
load("@rules_swift//swift/toolchains:swift_tools.bzl", "swift_tools")

package(default_visibility = ["//visibility:public"])

exports_files([".swift-version"] + glob([
    "usr/bin/*.exe",
    "usr/lib/clang/*/lib/*/*.lib",
]))

filegroup(
    name = "files",
    srcs = glob(
        include = ["**/*"],
        exclude = ["BUILD.bazel"],
    ),
)

# The DLLs that programs built with the toolchain load at run time.
filegroup(
    name = "runtime_dlls",
    srcs = glob([
        "Runtimes/usr/bin/*.dll",
        "Platforms/Windows.platform/Developer/Library/XCTest-{xctest_version}/usr/{bindir}/*.dll",
        "Platforms/Windows.platform/Developer/Library/Testing-{swift_testing_version}/usr/{bindir}/*.dll",
    ]),
)

filegroup(
    name = "link_inputs",
    srcs = glob(
        [
            "Platforms/Windows.platform/Developer/SDKs/Windows.sdk/usr/lib/swift/windows/**",
            "Platforms/Windows.platform/Developer/Library/XCTest-{xctest_version}/usr/lib/swift/windows/**",
            "Platforms/Windows.platform/Developer/Library/Testing-{swift_testing_version}/usr/lib/swift/windows/**",
        ],
        exclude = ["**/*.pdb"],
    ),
)

swift_tools(
    name = "tools",
    additional_inputs = glob(
        [
            "usr/**",
            "Runtimes/**",
            "Platforms/**",
        ],
        exclude = ["**/*.pdb"],
    ),
    # Windows doesn't use swift-autolink-extract.
    swift_autolink_extract = "usr/bin/swiftc.exe",
    swift_driver = "usr/bin/swiftc.exe",
    swift_symbolgraph_extract = "usr/bin/swift-symbolgraph-extract.exe",
)

swift_toolchain(
    name = "swift_toolchain_exec",
    arch = "{cpu}",
    # The toolchain's executables find the runtime as side-by-side assemblies;
    # the programs it builds and runs, like test runners, need it on Path.
    env = {
        "PATH": "{runtime_path}",
        "Path": "{runtime_path}",
    },
    features = [
        "swift._supports_upcoming_features",
        "swift.module_map_no_private_headers",
        "swift.no_embed_debug_module",
    ],
    linker_inputs = [":link_inputs"],
    os = "windows",
    parsed_version = "{swift_version}",
    sdkroot = "{root}/Platforms/Windows.platform/Developer/SDKs/Windows.sdk",
    swift_testing_version = "{swift_testing_version}",
    swift_tools = ":tools",
    tool_executable_suffix = ".exe",
    version_file = ".swift-version",
    xctest_version = "{xctest_version}",
)
