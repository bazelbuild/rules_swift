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

"""Definitions for bzlmod module extensions."""

load("//swift/internal/extensions:standalone_toolchain.bzl", "standalone_toolchain")
load("//swift/internal/extensions:swift_sdk_releases.bzl", "swift_sdk_download_url")
load(
    "//swift/internal/extensions:swift_sdks.bzl",
    "swift_android_sdk_repository",
    "swift_wasm_sdk_repository",
    "swift_windows_sdk_repository",
)
load(
    "//swift/internal/extensions:toolchains.bzl",
    "android_sdk_toolchains_for_platform",
    "toolchains_for_platform",
    "toolchains_repository",
    "wasm_sdk_toolchains_for_platform",
    "windows_sdk_toolchains_for_platform",
)
load("//tools/explicit_modules:extensions.bzl", _system_sdk = "system_sdk")

system_sdk = _system_sdk

def _known_sdk_versions(swift_sdk_releases, sdk):
    return [
        version
        for version in swift_sdk_releases
        if sdk in swift_sdk_releases[version]
    ]

def _setup_android_sdk(*, tag, toolchain_name, swift_version, platforms, swift_sdk_releases):
    """Creates the repositories for a `swift.android_sdk` tag.

    Args:
        tag: The `android_sdk` tag.
        toolchain_name: The name of the `swift.toolchain` tag the SDK extends.
        swift_version: The Swift release version of that toolchain.
        platforms: The host platforms the toolchain was created for.
        swift_sdk_releases: Bundled Swift SDK checksum metadata by release.

    Returns:
        BUILD file content with the `toolchain` declarations to add to the
        toolchains hub repository.
    """
    url = tag.url
    sha256 = tag.sha256
    if url and not sha256:
        fail("`swift.android_sdk` with an explicit `url` also requires `sha256`.")

    if not url:
        url = swift_sdk_download_url(swift_version, "android")
    if not sha256:
        if swift_version not in swift_sdk_releases or "android" not in swift_sdk_releases[swift_version]:
            fail("No known Android Swift SDK for version `{}`. Please choose one of {}, or provide the SDK's sha256.".format(
                swift_version,
                _known_sdk_versions(swift_sdk_releases, "android"),
            ))
        sha256 = swift_sdk_releases[swift_version]["android"]

    build_file_content = ""
    for platform in platforms:
        repository_name = "{}_android_sdk_{}".format(toolchain_name, platform)
        swift_android_sdk_repository(
            name = repository_name,
            paired_swiftc = "@{}_{}//:usr/bin/swiftc".format(toolchain_name, platform),
            sha256 = sha256,
            swift_version = swift_version,
            toolchain_repo = "{}_{}".format(toolchain_name, platform),
            url = url,
        )
        build_file_content += android_sdk_toolchains_for_platform(
            platform = platform,
            sdk_repository = repository_name,
        )
    return build_file_content

def _setup_wasm_sdk(*, tag, toolchain_name, swift_version, platforms, swift_sdk_releases):
    """Creates the repositories for a `swift.wasm_sdk` tag.

    Args:
        tag: The `wasm_sdk` tag.
        toolchain_name: The name of the `swift.toolchain` tag the SDK extends.
        swift_version: The Swift release version of that toolchain.
        platforms: The host platforms the toolchain was created for.
        swift_sdk_releases: Bundled Swift SDK checksum metadata by release.

    Returns:
        BUILD file content with the `toolchain` declarations to add to the
        toolchains hub repository.
    """
    sha256 = tag.sha256
    if not sha256:
        if swift_version not in swift_sdk_releases or "wasm" not in swift_sdk_releases[swift_version]:
            fail("No known WebAssembly Swift SDK for version `{}`. Please choose one of {}, or provide the SDK's sha256.".format(
                swift_version,
                _known_sdk_versions(swift_sdk_releases, "wasm"),
            ))
        sha256 = swift_sdk_releases[swift_version]["wasm"]

    build_file_content = ""
    for platform in platforms:
        repository_name = "{}_wasm_sdk_{}".format(toolchain_name, platform)
        swift_wasm_sdk_repository(
            name = repository_name,
            sha256 = sha256,
            swift_version = swift_version,
            toolchain_repo = "{}_{}".format(toolchain_name, platform),
            url = swift_sdk_download_url(swift_version, "wasm"),
        )
        build_file_content += wasm_sdk_toolchains_for_platform(
            platform = platform,
            sdk_repository = repository_name,
        )
    return build_file_content

def _setup_windows_sdk(*, tag, toolchain_name, swift_version, platforms):
    """Creates the repositories for a `swift.windows_sdk` tag.

    Args:
        tag: The `windows_sdk` tag.
        toolchain_name: The name of the `swift.toolchain` tag the SDK extends.
        swift_version: The Swift release version of that toolchain.
        platforms: The host platforms the toolchain was created for.

    Returns:
        BUILD file content with the `toolchain` declarations to add to the
        toolchains hub repository.
    """
    build_file_content = ""
    for platform in platforms:
        repository_name = "{}_windows_sdk_{}".format(toolchain_name, platform)
        swift_windows_sdk_repository(
            name = repository_name,
            msvc_sha256 = tag.msvc_sha256,
            msvc_url = tag.msvc_url,
            paired_swiftc = "@{}_{}//:usr/bin/swiftc".format(toolchain_name, platform),
            sha256 = tag.sha256,
            swift_version = swift_version,
            toolchain_repo = "{}_{}".format(toolchain_name, platform),
            url = tag.url,
        )
        build_file_content += windows_sdk_toolchains_for_platform(
            platform = platform,
            sdk_repository = repository_name,
        )
    return build_file_content

def _single_sdk_tag(tags, kind):
    """Returns the SDK tag if present, rejecting duplicates."""
    sdk_tag = None
    for tag in tags:
        if sdk_tag != None:
            fail("Only one `{}` tag may be used.".format(kind))
        sdk_tag = tag
    return sdk_tag

def _standalone_toolchain_impl(module_ctx):
    root_module = None
    for mod in module_ctx.modules:
        if not mod.is_root:
            tags = mod.tags.toolchain + mod.tags.android_sdk + mod.tags.wasm_sdk
            for tag in tags:
                if not module_ctx.is_dev_dependency(tag):
                    fail("Only the root module can use the 'swift' extension. Packages meant to be used as deps should use dev_dependency = True")
            continue
        root_module = mod

    if not root_module:
        fail("Could not find a root module. This should never happen.")

    swift_release_metadata = json.decode(
        module_ctx.read(Label("//swift/internal/extensions:swift_release_metadata.json"), watch = "yes"),
    )
    swift_releases = swift_release_metadata["toolchains"]
    swift_sdk_releases = swift_release_metadata["sdks"]

    android_sdk_tag = _single_sdk_tag(
        root_module.tags.android_sdk,
        "android_sdk",
    )
    wasm_sdk_tag = _single_sdk_tag(
        root_module.tags.wasm_sdk,
        "wasm_sdk",
    )
    windows_sdk_tag = _single_sdk_tag(
        root_module.tags.windows_sdk,
        "windows_sdk",
    )

    if len(root_module.tags.toolchain) > 1:
        fail("swift.toolchain() can currently only be called once. Please file an issue if you need multiple toolchains in a single module.")

    if not root_module.tags.toolchain:
        if android_sdk_tag:
            fail("The `android_sdk` tag requires a `toolchain` tag.")
        if wasm_sdk_tag:
            fail("The `wasm_sdk` tag requires a `toolchain` tag.")
        if windows_sdk_tag:
            fail("The `windows_sdk` tag requires a `toolchain` tag.")

    toolchains_build_file_content = ""
    for toolchain in root_module.tags.toolchain:
        if toolchain.swift_version and toolchain.swift_version_file:
            fail("Cannot use both swift_version and swift_version_file together. Please choose one.")

        if not toolchain.swift_version and not toolchain.swift_version_file:
            fail("Neither `swift_version` nor `swift_version_file` are set. Please use one to select the version.")

        swift_version = toolchain.swift_version
        if toolchain.swift_version_file:
            swift_version = module_ctx.read(toolchain.swift_version_file, watch = "yes").strip()

        if not toolchain.platform_sha256 and swift_version not in swift_releases:
            fail("Version `{}` is not supported by this version of rules_swift. Please choose one of: {}".format(
                swift_version,
                swift_releases.keys(),
            ))

        toolchain_releases = toolchain.platform_sha256.items() or swift_releases[swift_version].items()
        for platform, sha256 in toolchain_releases:
            repository_name = toolchain.name + "_{}".format(platform)
            standalone_toolchain(
                name = repository_name,
                sha256 = sha256,
                platform = platform,
                swift_version = swift_version,
            )
            toolchains_build_file_content += toolchains_for_platform(
                platform = platform,
                toolchain_repository = repository_name,
            )

        platforms = [platform for platform, _ in toolchain_releases]
        if android_sdk_tag:
            toolchains_build_file_content += _setup_android_sdk(
                tag = android_sdk_tag,
                toolchain_name = toolchain.name,
                swift_version = swift_version,
                platforms = platforms,
                swift_sdk_releases = swift_sdk_releases,
            )
        if wasm_sdk_tag:
            toolchains_build_file_content += _setup_wasm_sdk(
                tag = wasm_sdk_tag,
                toolchain_name = toolchain.name,
                swift_version = swift_version,
                platforms = platforms,
                swift_sdk_releases = swift_sdk_releases,
            )
        if windows_sdk_tag:
            toolchains_build_file_content += _setup_windows_sdk(
                tag = windows_sdk_tag,
                toolchain_name = toolchain.name,
                swift_version = swift_version,
                platforms = [platform for platform in platforms if platform != "xcode"],
            )

        toolchains_repository(
            name = toolchain.name,
            build_file_content = toolchains_build_file_content,
        )

    return module_ctx.extension_metadata(reproducible = True)

_android_sdk = tag_class(
    attrs = {
        "sha256": attr.string(
            doc = """\
The expected SHA-256 of the SDK artifact bundle. May be omitted for Swift
versions known to this version of rules_swift, but is required when `url` is
set.
""",
        ),
        "url": attr.string(
            doc = """\
Overrides the SDK bundle URL derived from the Swift version. Requires `sha256`.
""",
        ),
    },
    doc = """\
Downloads the Android Swift SDK matching a `toolchain` tag's Swift version and
defines Swift toolchains targeting Android.
""",
)

_wasm_sdk = tag_class(
    attrs = {
        "sha256": attr.string(
            doc = """\
The expected SHA-256 of the SDK artifact bundle. May be omitted for Swift
versions known to this version of rules_swift.
""",
        ),
    },
    doc = """\
Downloads the WebAssembly Swift SDK matching a `toolchain` tag's Swift version
and defines Swift and C++ toolchains targeting `wasm32-unknown-wasip1`.
""",
)

_windows_sdk = tag_class(
    attrs = {
        "msvc_sha256": attr.string(
            doc = "The expected SHA-256 of the MSVC sysroot archive.",
            mandatory = True,
        ),
        "msvc_url": attr.string(
            doc = """\
The URL of the builder's MSVC sysroot archive: the Windows SDK's and MSVC's
headers and import libraries, made by `tools/windows_sdk/make_msvc_sysroot.sh`.
Microsoft's license doesn't allow redistributing them, so each builder makes
and hosts their own.
""",
            mandatory = True,
        ),
        "sha256": attr.string(
            doc = "The expected SHA-256 of the Windows Swift SDK archive.",
            mandatory = True,
        ),
        "url": attr.string(
            doc = """\
The URL of a Windows Swift SDK archive for the toolchain's Swift version, made
from swift.org's Windows toolchain installer by
`tools/windows_sdk/make_swift_sdk.sh`.
""",
            mandatory = True,
        ),
    },
    doc = """\
Defines Swift and C/C++ toolchains targeting Windows (`aarch64` and `x86_64`)
from a Linux host, with a Windows Swift SDK and an MSVC sysroot the builder
supplies (see `tools/windows_sdk/README.md`).
""",
)

_toolchain = tag_class(attrs = {
    "name": attr.string(
        doc = "Repository name of the generated toolchain",
        mandatory = True,
    ),
    "platform_sha256": attr.string_dict(
        doc = """A string dictionary of platforms and the corresponding SHA256 of their toolchain archive.

Use the `swift-releases` utility to download swift archives for a given version and calculate
their hashes. For instance:
`bazel run @rules_swift//tools/swift-releases -- list 6.2.4`
""",
    ),
    "swift_version": attr.string(doc = "Version of the swift toolchain to be installed. Cannot be used concurrently with `swift_version_file`"),
    "swift_version_file": attr.label(doc = "A label to the .swift_version file to use. Cannot be used concurrently with `swift_version`"),
})

swift = module_extension(
    implementation = _standalone_toolchain_impl,
    tag_classes = {
        "android_sdk": _android_sdk,
        "toolchain": _toolchain,
        "wasm_sdk": _wasm_sdk,
        "windows_sdk": _windows_sdk,
    },
)
