"""Repository rule for downloading and extracting standalone Swift toolchains.

This module provides the `standalone_toolchain` repository rule which downloads
Swift toolchains from swift.org and extracts them for use in Bazel builds.
Supports macOS (.pkg), Linux (.tar.gz) and Windows (.exe installer) toolchain
formats, with automatic platform detection and appropriate extraction methods.
"""

load("@bazel_skylib//lib:paths.bzl", "paths")

# The Windows platforms, keyed like the others after the `dir` and arch of
# https://www.swift.org/api/v1/install/releases.json, with the CPU their
# toolchain runs on and builds for. swift.org only publishes an installer for
# them, which `extract_windows_installer.ps1` unpacks.
WINDOWS_PLATFORMS = {
    "windows10": "x86_64",
    "windows10-arm64": "aarch64",
}

# The tools that unpack the Windows installer, by the `os.arch` of the Windows
# host that fetches the toolchain. 7zr.exe only reads .7z archives, so it
# unpacks the full 7-Zip, which reads the installer's cabinets and MSIs, from
# the 7-Zip installer.
_WINDOWS_EXTRACT_TOOLS = {
    "aarch64": struct(
        pwsh_sha256 = "2157fb002178e606c2a5532c56647118d90d029742f04d4900a71e3b478c2363",
        pwsh_url = "https://github.com/PowerShell/PowerShell/releases/download/v7.6.9/PowerShell-7.6.9-win-arm64.zip",
        seven_zip_sha256 = "036a00d478ef81f4b4b85fb37b0f934d558341f3f51aa7d36d2a26454740e625",
        seven_zip_url = "https://github.com/ip7z/7zip/releases/download/26.06/7z2606-arm64.exe",
    ),
    "amd64": struct(
        pwsh_sha256 = "ce7484804c0f0ad4dda10c958e71acdaf7eebfb22505c1b480f89e0e9f1da94d",
        pwsh_url = "https://github.com/PowerShell/PowerShell/releases/download/v7.6.9/PowerShell-7.6.9-win-x64.zip",
        seven_zip_sha256 = "9b697f65ecc2d9b0152f5ee96d72dde522a7827690349d9307935dacf40f42ec",
        seven_zip_url = "https://github.com/ip7z/7zip/releases/download/26.06/7z2606-x64.exe",
    ),
}

_SEVEN_ZIP_REDUCED_SHA256 = "e80db2dad715a6c5adabe292d31ed54e11f4e9b99ca349827b50573b175891bc"
_SEVEN_ZIP_REDUCED_URL = "https://github.com/ip7z/7zip/releases/download/26.06/7zr.exe"

# The extraction only needs the tools it is given, so it runs without the
# host's Path, PowerShell modules or Windows directory.
_WINDOWS_EXTRACT_ENVIRONMENT = {
    "PATH": None,
    "PSModulePath": None,
    "Path": None,
    "SYSTEMROOT": None,
    "SystemRoot": None,
    "WINDIR": None,
    "windir": None,
    "POWERSHELL_TELEMETRY_OPTOUT": "1",
    "POWERSHELL_UPDATECHECK": "Off",
}

# Download URLs are documented in the OpenAPI spec here:
# https://github.com/swiftlang/swiftly/blob/20ceb4748fd55a7e0574cf426b70f978a2636418/Sources/SwiftlyDownloadAPI/openapi.yaml
# They're of the form: https://download.swift.org/{category}/{platform}/{version}/{file}
# To understand what category / platform / version and file refer to, we have to look at the swiftly source:
# https://github.com/swiftlang/swiftly/blob/655f8e2a1ac0bc073a5d4d2e65f6c72334d22ca4/Sources/Swiftly/Install.swift#L280
# The functions below replicate some of the logic in swiftly's Install.execute() method
def _get_filename(version, platform_name_full):
    if platform_name_full == "xcode":
        return version + "-osx.pkg"
    if platform_name_full in WINDOWS_PLATFORMS:
        return "{}-{}.exe".format(version, platform_name_full)
    return "{}-{}.tar.gz".format(version, platform_name_full)

def _swiftly_to_openapi_version(swiftly_version):
    if "-snapshot-" in swiftly_version:
        (branch, _, version) = swiftly_version.split("-", 2)
        if branch == "main":
            return "swift-DEVELOPMENT-SNAPSHOT-{}-a".format(version)
        return "swift-{}-DEVELOPMENT-SNAPSHOT-{}-a".format(branch, version)
    return "swift-{}-RELEASE".format(swiftly_version)

def _swiftly_version_to_category(swiftly_version):
    if "-snapshot-" in swiftly_version:
        (branch, _) = swiftly_version.split("-", 1)
        if branch == "main":
            return "development"
        return "swift-{}-branch".format(branch)
    return "swift-{}-release".format(swiftly_version)

def _get_download_url(category, platform, version, filename):
    return "https://download.swift.org/{category}/{platform}/{version}/{filename}".format(
        category = category,
        platform = platform,
        version = version,
        filename = filename,
    )

def get_download_url(swift_version, platform):
    category = _swiftly_version_to_category(swift_version)
    version = _swiftly_to_openapi_version(swift_version)
    filename = _get_filename(version, platform)
    return _get_download_url(category, platform.replace(".", ""), version, filename)

def _run(repository_ctx, command, timeout = 600, environment = {}):
    result = repository_ctx.execute(command, timeout = timeout, environment = environment)

    if result.return_code:
        fail("Command failed with return code {}:\ncommand: {}\nstdout: {}\nstderr: {}".format(
            result.return_code,
            " ".join(command),
            result.stdout,
            result.stderr,
        ))

    return result.stdout.strip()

def _extract_windows_installer(repository_ctx, installer, cpu):
    if not repository_ctx.os.name.startswith("windows"):
        fail("The Swift Windows toolchain can only be extracted on a Windows host")
    host_arch = repository_ctx.os.arch
    if host_arch not in _WINDOWS_EXTRACT_TOOLS:
        fail("The Swift Windows toolchain can't be extracted on a {} host".format(host_arch))
    tools = _WINDOWS_EXTRACT_TOOLS[host_arch]

    repository_ctx.download(
        url = _SEVEN_ZIP_REDUCED_URL,
        sha256 = _SEVEN_ZIP_REDUCED_SHA256,
        output = "_tools/7zr.exe",
        executable = True,
    )
    repository_ctx.download(
        url = tools.seven_zip_url,
        sha256 = tools.seven_zip_sha256,
        output = "_tools/7z-installer.exe",
    )
    _run(repository_ctx, [
        str(repository_ctx.path("_tools/7zr.exe")),
        "x",
        "-y",
        "-bd",
        "-t7z",
        "-o" + str(repository_ctx.path("_tools/7z")),
        "-i!7z.exe",
        "-i!7z.dll",
        str(repository_ctx.path("_tools/7z-installer.exe")),
    ])
    repository_ctx.download_and_extract(
        url = tools.pwsh_url,
        sha256 = tools.pwsh_sha256,
        output = "_tools/pwsh",
    )

    _run(
        repository_ctx,
        [
            str(repository_ctx.path("_tools/pwsh/pwsh.exe")),
            "-NoProfile",
            "-NonInteractive",
            "-ExecutionPolicy",
            "Bypass",
            "-File",
            str(repository_ctx.path(repository_ctx.attr._extract_windows_installer)),
            "-Installer",
            str(repository_ctx.path(installer)),
            "-Out",
            str(repository_ctx.path(".")),
            "-Work",
            str(repository_ctx.path("_work")),
            "-SevenZip",
            str(repository_ctx.path("_tools/7z/7z.exe")),
            "-Cpu",
            cpu,
        ],
        environment = _WINDOWS_EXTRACT_ENVIRONMENT,
        # The installers are about 2 GB.
        timeout = 3600,
    )
    repository_ctx.delete(installer)
    repository_ctx.delete("_tools")

def _library_version(repository_ctx, library, prefix):
    versions = [
        entry.basename.removeprefix(prefix)
        for entry in repository_ctx.path(library).readdir()
        if entry.basename.startswith(prefix)
    ]
    if len(versions) != 1:
        fail("Expected one {}* in {}, found: {}".format(prefix, library, versions))
    return versions[0]

def _windows_toolchain(repository_ctx, installer):
    cpu = WINDOWS_PLATFORMS[repository_ctx.attr.platform]
    _extract_windows_installer(repository_ctx, installer, cpu)
    repository_ctx.file(".swift-version", repository_ctx.attr.swift_version)

    # swift_test runs from its runfiles directory, so the runtime paths must be absolute.
    root = str(repository_ctx.path(".")).replace("\\", "/")
    library = "Platforms/Windows.platform/Developer/Library"
    repository_ctx.template(
        "BUILD.bazel",
        repository_ctx.attr._windows_build_template,
        substitutions = {
            "{bindir}": {"aarch64": "bin64a", "x86_64": "bin64"}[cpu],
            "{cpu}": cpu,
            "{root}": root,
            "{runtime_path}": (root + "/Runtimes/usr/bin").replace("/", "\\\\"),
            "{swift_testing_version}": _library_version(repository_ctx, library, "Testing-"),
            "{swift_version}": repository_ctx.attr.swift_version,
            "{xctest_version}": _library_version(repository_ctx, library, "XCTest-"),
        },
    )
    return None

def _standalone_toolchain_impl(repository_ctx):
    url = get_download_url(repository_ctx.attr.swift_version, repository_ctx.attr.platform)
    filename = paths.basename(url)
    repository_ctx.download(
        url = url,
        sha256 = repository_ctx.attr.sha256,
        output = filename,
    )

    if repository_ctx.attr.platform in WINDOWS_PLATFORMS:
        return _windows_toolchain(repository_ctx, filename)

    if filename.endswith(".pkg"):
        # .pkg file extraction can only be done on MacOS, so we will error out if the user tries to use
        # an Xcode toolchain on Linux.
        if repository_ctx.os.name != "mac os x":
            fail("Swift MacOS toolchain cannot be extracted on Linux")

        _run(repository_ctx, [
            "pkgutil",
            "--expand",
            filename,
            "tmp",
        ])
        payload_path = "tmp/{}/Payload".format(filename.replace(".pkg", "-package.pkg"))
        _run(repository_ctx, [
            "sh",
            "-c",
            "gunzip -c {} | cpio -idm".format(payload_path),
        ])
    else:
        repository_ctx.extract(
            archive = filename,
            strip_prefix = filename.removesuffix(".tar.gz"),
        )

    # llvm-objcopy and llvm-strip are provided by the same multicall binary,
    # but standalone Swift toolchains do not include the llvm-strip symlink.
    if not repository_ctx.path("usr/bin/llvm-strip").exists:
        repository_ctx.symlink("usr/bin/llvm-objcopy", "usr/bin/llvm-strip")

    repository_ctx.file(".swift-version", repository_ctx.attr.swift_version)

    linux_sysroot_version = "22.04"
    for version in ["24.04", "26.04"]:
        if repository_ctx.attr.platform.startswith("ubuntu" + version):
            linux_sysroot_version = version
    repository_ctx.template(
        "BUILD.bazel",
        repository_ctx.attr._build_template,
        substitutions = {
            "{linux_sysroot_version}": linux_sysroot_version,
            "{swift_version}": repository_ctx.attr.swift_version,
        },
    )
    if hasattr(repository_ctx, "repo_metadata"):
        # A `.pkg` is extracted with tools of the host, and a download without
        # a checksum can change, so neither is reproducible.
        reproducible = not filename.endswith(".pkg") and bool(repository_ctx.attr.sha256)
        return repository_ctx.repo_metadata(reproducible = reproducible)
    return None

standalone_toolchain = repository_rule(
    implementation = _standalone_toolchain_impl,
    attrs = {
        "platform": attr.string(
            doc = "The host platform name in the swift package download URL",
            mandatory = True,
        ),
        "sha256": attr.string(
            doc = "The expected SHA-256 of the file downloaded. This must match the SHA-256 of the file downloaded.",
        ),
        "swift_version": attr.string(
            doc = "Version of the swift toolchain to be installed.",
            mandatory = True,
        ),
        "_build_template": attr.label(
            default = "//swift/internal/extensions:toolchain.BUILD",
        ),
        "_extract_windows_installer": attr.label(
            default = "//swift/internal/extensions:extract_windows_installer.ps1",
        ),
        "_windows_build_template": attr.label(
            default = "//swift/internal/extensions:windows_toolchain.BUILD",
        ),
    },
)
