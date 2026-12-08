# Copyright 2022 The Bazel Authors. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#    http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Utility functions to inspect and manipulate target triples."""

load("@build_bazel_apple_support//lib:apple_support.bzl", "apple_support")

visibility([
    "@build_bazel_rules_swift//swift/...",
    "@build_bazel_rules_swift//test/...",
])

type TargetTriple = struct[{
    "cpu": str,
    "environment": str | None,
    "os": str,
    "vendor": str,
}]

_IOS_SIM_ARM64_MIN_OS_VERSION = apple_common.dotted_version("14.0")

# Canonical LLVM triple OS names that contain digits as part of the OS
# identifier itself rather than a trailing version suffix (from LLVM's
# `llvm/TargetParser/TripleName.def`). Any version suffix on these platforms
# begins after the OS prefix.
_OS_PREFIXES_WITH_DIGITS: tuple[str, ...] = (
    "h2",
    "lv2",
    "mesa3d",
    "ps4",
    "ps5",
    "wasip1",
    "wasip2",
    "wasip3",
    "win32",
)

# Maps (operating system, environment) pairs from target triples to
# `apple_support.platform` values.
_TRIPLE_OS_TO_PLATFORM: dict[tuple[str, str | None], Any] = {
    ("ios", None): apple_support.platform.ios_device,
    ("ios", "simulator"): apple_support.platform.ios_simulator,
    ("macos", None): apple_support.platform.macos,
    ("tvos", None): apple_support.platform.tvos_device,
    ("tvos", "simulator"): apple_support.platform.tvos_simulator,
    ("watchos", None): apple_support.platform.watchos_device,
    ("watchos", "simulator"): apple_support.platform.watchos_simulator,
    ("xros", None): apple_support.platform.visionos_device,
    ("xros", "simulator"): apple_support.platform.visionos_simulator,
}

def _bazel_apple_platform(target_triple: TargetTriple) -> Any:
    """Returns the `apple_support.platform` value for the given target triple."""
    return _TRIPLE_OS_TO_PLATFORM[(
        _unversioned_os(target_triple),
        target_triple.environment,
    )]

def _make(
        *,
        cpu: str,
        vendor: str,
        os: str,
        environment: str | None = None) -> TargetTriple:
    """Creates a target triple struct from the given values.

    Args:
        cpu: The CPU of the triple (e.g., `x86_64` or `arm`).
        vendor: The vendor component of the triple (e.g., `apple` or
            `unknown`).
        os: The operating system or platform name of the triple (e.g., `macos`
            or `linux`).
        environment: The environment or ABI component of the triple, if it was
            present. If this argument is omitted, it defaults to `None`.

    Returns:
        A `struct` containing the fields `cpu`, `vendor`, `os`, and
        `environment` which correspond to the arguments passed to this function.
    """
    if not cpu or not vendor or not os:
        fail("A triple must have a non-empty CPU, vendor, and OS.")

    return struct(
        cpu = cpu,
        vendor = vendor,
        os = os,
        environment = environment,
    )

def _normalize_apple_cpu(cpu: str) -> str:
    """Normalizes the CPU component of an Apple target triple.

    This function is equivalent to `getArchForAppleTargetSpecificModuleTrple` in
    https://github.com/apple/swift/blob/main/lib/Basic/Platform.cpp.
    """
    if cpu in ("arm64", "aarch64"):
        return "arm64"
    if cpu in ("arm64_32", "aarch64_32"):
        return "arm64_32"
    if cpu in ("x86_64", "amd64"):
        return "x86_64"
    if cpu in ("i386", "i486", "i586", "i686", "i786", "i886", "i986"):
        return "i386"
    if not cpu:
        return "unknown"
    return cpu

def _normalize_apple_environment(environment: str | None) -> str | None:
    """Normalizes the environment component of an Apple target triple.

    This function is equivalent to
    `getEnvironmentForAppleTargetSpecificModuleTriple` in
    https://github.com/apple/swift/blob/main/lib/Basic/Platform.cpp.
    """
    if environment == "unknown" or not environment:
        return None
    return environment

def _normalize_apple_os(os: str, *, unversioned: bool = False) -> str:
    """Normalizes the OS component of an Apple target triple.

    This function is equivalent to `getOSForAppleTargetSpecificModuleTriple` in
    https://github.com/apple/swift/blob/main/lib/Basic/Platform.cpp.
    """
    os_name, version = _split_os_version(os)
    if os_name in ("macos", "macosx", "darwin"):
        os_name = "macos"
    elif not os_name:
        os_name = "unknown"
    return os_name if unversioned else (os_name + version)

def _normalize_for_swift(
        triple: TargetTriple,
        *,
        unversioned: bool = False) -> TargetTriple:
    """Normalizes a target triple for use with the Swift compiler.

    This function performs that normalization, as well as other normalization
    implemented in
    https://github.com/apple/swift/blob/main/lib/Basic/Platform.cpp. It is named
    _specifically_ `normalize_for_swift` to differentiate it from the behavior
    defined in the `llvm::Triple::normalize` method, which has slightly
    different semantics.

    Args:
        triple: A target triple struct, as returned by `target_triples.make` or
            `target_triples.parse`.
        unversioned: A Boolean value indicating whether any OS version number
            component should be removed from the triple, if present.

    Returns:
        A target triple struct containing the normalized triple.
    """
    os = _normalize_apple_os(triple.os, unversioned = unversioned)

    if os.startswith(("ios", "macos", "tvos", "xros", "watchos")):
        environment = _normalize_apple_environment(triple.environment)
        cpu = _normalize_apple_cpu(triple.cpu)

        # If the target triple is like `arm64-apple-ios<version>-simulator` and
        # version is <14, raise the min version to 14 to match the first
        # supported simulator version. Based on
        # `getSwiftRuntimeCompatibilityVersionForTarget` from
        # https://github.com/apple/swift/blob/main/lib/Basic/Platform.cpp
        if os.startswith("ios") and cpu == "arm64" and environment == "simulator":
            os_name, version = _split_os_version(os)
            target_version = apple_common.dotted_version(version)
            if target_version.compare_to(_IOS_SIM_ARM64_MIN_OS_VERSION) == -1:
                version = "14.0"
                os = os_name + version
        return _make(
            cpu = cpu,
            vendor = "apple",
            os = os,
            environment = environment,
        )

    return triple

def _parse(triple_string: str) -> TargetTriple:
    """Parses a target triple string and returns its fields as a struct.

    Args:
        triple_string: A string representing a target triple.

    Returns:
        A `struct` containing the following fields:

        *   `cpu`: The CPU of the triple (e.g., `x86_64` or `arm`).
        *   `vendor`: The vendor component of the triple (e.g., `apple` or
            `unknown`).
        *   `os`: The operating system or platform name of the triple (e.g.,
            `darwin` or `linux`).
        *   `environment`: The environment or ABI component of the triple, if
            it was present. This component may be `None`.
    """
    components = triple_string.split("-")
    if len(components) == 2:
        # Two-component triples such as `wasm32-wasip2` omit the vendor, which
        # LLVM normalizes to `unknown`.
        return _make(
            cpu = components[0],
            vendor = "unknown",
            os = components[1],
            environment = None,
        )
    return _make(
        cpu = components[0],
        vendor = components[1],
        os = components[2],
        environment = components[3] if len(components) > 3 else None,
    )

def _platform_name_for_swift(triple: TargetTriple) -> str:
    """Returns the platform name used by Swift to refer to the triple.

    The platform name is used as the name of the subdirectory under the Swift
    resource directory where libraries and modules are stored. On some
    platforms, such as Apple operating systems, this name encodes both OS and
    environment information from the triple: for example,
    `x86_64-apple-ios-simulator` has a platform name of `iphonesimulator`
    (matching the platform name from Xcode).

    Args:
        triple: A target triple struct, as returned by `target_triples.make` or
            `target_triples.parse`.

    Returns:
        A string representing the platform name.
    """
    os = _normalize_apple_os(_unversioned_os(triple), unversioned = True)
    if os == "macos":
        return "macosx"

    is_simulator = (triple.environment == "simulator")
    if os == "ios":
        return "iphonesimulator" if is_simulator else "iphoneos"
    if os == "tvos":
        return "appletvsimulator" if is_simulator else "appletvos"
    if os == "watchos":
        return "watchsimulator" if is_simulator else "watchos"
    if os == "xros":
        return "xrsimulator" if is_simulator else "xros"
    if os == "wasip1":
        # Matches `getPlatformNameForTriple` in `lib/Basic/Platform.cpp`, which
        # maps `WASIp1` to `"wasi"` (whereas `WASIp2` and `WASIp3` remain
        # `"wasip2"` and `"wasip3"`).
        return "wasi"

    # Fall back to the operating system name if we aren't one of the cases
    # covered above. If more platforms need to be supported in the future, add
    # them here.
    return os

def _str(triple: TargetTriple) -> str:
    """Returns the string representation of the target triple.

    Args:
        triple: A target triple struct, as returned by `target_triples.make` or
            `target_triples.parse`.

    Returns:
        The string representation of the target triple.
    """
    result = "{}-{}-{}".format(triple.cpu, triple.vendor, triple.os)
    if triple.environment:
        result += "-{}".format(triple.environment)
    return result

def _split_os_version(os: str) -> tuple[str, str]:
    """Splits the OS version number from the end of the given component.

    Args:
        os: The OS component of a target triple.

    Returns:
        A tuple containing two elements: the operating system name and the
        version number. If there was no version number, then the second element
        will be the empty string.
    """
    start_index = 0
    for prefix in _OS_PREFIXES_WITH_DIGITS:
        if os.startswith(prefix):
            start_index = len(prefix)
            break

    for index in range(start_index, len(os)):
        if os[index].isdigit():
            return (os[:index], os[index:])
    return (os, "")

def _unversioned_os(triple: TargetTriple) -> str:
    """Returns the operating system of the triple without the version number."""
    return _split_os_version(triple.os)[0]

target_triples = struct(
    bazel_apple_platform = _bazel_apple_platform,
    make = _make,
    normalize_for_swift = _normalize_for_swift,
    parse = _parse,
    platform_name_for_swift = _platform_name_for_swift,
    str = _str,
    unversioned_os = _unversioned_os,
)
