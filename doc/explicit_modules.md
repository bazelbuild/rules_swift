# Explicit modules

This document covers how to use explicit modules in Swift with bazel.
See [background](#background) for more details on why you might want
this.

# Usage

To opt in to explicit modules add this in your `.bazelrc`:

```
build --features=swift.emit_c_module --host_features=swift.emit_c_module
build --features=swift.use_c_modules --host_features=swift.use_c_modules
```

If possible you should also enable this feature (currently this might
negatively impact the IDE experience, more testing is needed):

```
build --features=swift.use_explicit_swift_module_map --host_features=swift.use_explicit_swift_module_map
```

## Optional: Header pruning

With explicit modules enabled as above, you can optionally reduce PCM
compilation inputs by pruning redundant transitive C/Objective-C headers.
To enable this optimization, add this to your `.bazelrc`:

```
build --features=swift.layering_check_for_c_deps --host_features=swift.layering_check_for_c_deps
```

This enables Clang layering checks, so targets must declare direct
dependencies on the modules their headers include. Required headers are
retained automatically. If you have enabled
`swift.headers_always_action_inputs` (disabled by default), disable it
to allow pruning.

## Debugging

In order to debug your application built with explicit modules in `lldb`
you do need to correctly set the source map so that it can discover the
correct Xcode path (this is done automatically if you're debugging with
[`rules_xcodeproj`](https://github.com/MobileNativeFoundation/rules_xcodeproj)):

```
settings set target.source-map /PLACEHOLDER_DEVELOPER_DIR /Applications/Xcode-26.4.0-RC1.app/Contents/Developer
```

This must have the actual user-local path to Xcode, even if that differs
from where it was built. It is still up to you to make sure the versions
are compatible.

NOTE: Until Swift 6.3 / Xcode 26.4, with Swift macros absolute paths
would still be embedded in the swiftmodule files. This means debugging
in `lldb` with explicit modules would not work with cached swiftmodules
and is therefore disabled.

### Module tracking in debug info

With Swift 6.4 / Xcode 27 and newer, `swift.debug_module_path` is enabled by default
for Xcode toolchains.
In this mode the compiler writes the `.swiftmodule` path into each object file's
debug information using `-debug-module-path`. Each explicit module also
records its dependencies. LLDB uses these paths to find the module files
it needs for expression evaluation, replacing the previous `-add_ast_path`
or module-wrapping mechanism. See
[Module Tracking in Swift Debug Info](https://www.swift.org/blog/module-tracking-in-debug-info/)
for more details.

Expression evaluation still requires the `.swiftmodule` and `.pcm`
files at their original or remapped locations. Your build or debugger
integration must make these files available locally.

## Using explicit dependencies

By default we implicitly add all possible precompiled modules to the
dependencies of every `swift_*` target. This allows the easiest
onboarding to explicit modules, but also means you're doing more work
than you need to for your build. This extra work is especially
noticeable for clean builds, since we're building more PCMs than needed,
and for remote execution where you will upload / download more PCMs than
you need.

If you would like to manage these dependencies yourself, add this to
your `.bazelrc`:

```
build --features=-swift.add_default_precompiled_modules --host_features=-swift.add_default_precompiled_modules
```

Then add this to your `MODULE.bazel`:

```bzl
system_sdk = use_extension("@rules_swift//swift:extensions.bzl", "system_sdk")
use_repo(system_sdk, "system_sdk")
```

Now you are responsible for manually adding system dependencies to your
targets' `deps`, for example:

```bzl
swift_binary(
    name = "foo",
    srcs = ["main.swift"],
    deps = ["@system_sdk//:SwiftUI"],
)
```

```bzl
objc_library(
    name = "lib",
    srcs = ["lib.m"],
    hdrs = ["lib.h"],
    aspect_hints = [":lib_hint"],
    deps = ["@system_sdk//:Foundation"],
)
```

## Configuring what SDKs are available

By default only the macOS and iOS SDKs are added to the `@system_sdk`
repository, which saves time generating the underlying `BUILD` file. If
you build for more Apple platforms, configure them in your
`MODULE.bazel`:

```bzl
system_sdk = use_extension("@rules_swift//swift:extensions.bzl", "system_sdk")
system_sdk.configure_sdks(names = [
    "MacOSX",
    "iPhoneOS",
    "iPhoneSimulator",
    "WatchOS",
    "WatchSimulator",
])
use_repo(system_sdk, "system_sdk")
```

Alternatively you can include all SDKs with:

```bzl
system_sdk = use_extension("@rules_swift//swift:extensions.bzl", "system_sdk")
system_sdk.configure_sdks(include_all = True)
use_repo(system_sdk, "system_sdk")
```

## Ignoring broken SDK modules

If you're using the implicitly added deps, `rules_swift` builds every
module it finds. In this case if the SDK has any modules that are
broken, you need to disable discovering  them. To do this add something
like this to your `MODULE.bazel`:

```bzl
system_sdk.configure_sdks(
    exclude_modules = {
        "WatchOS": [
            "BrowserEngineKit",
        ],
        "WatchSimulator": [
            "BrowserEngineKit",
            "CoreAudio_Private",
        ],
        "iPhoneSimulator": [
            "CoreAudio_Private",
        ],
    },
)
```

To do this when vendoring your SDK, pass `--exclude-module
WatchOS:BrowserEngineKit` etc to the scan script.

## Providing a precomputed BUILD file

By default the `@system_sdk` module extension scans all local Xcode
versions and provides the SDK for whichever is chosen with
`--xcode_version`. If you have a configuration where you do not want
this local scanning to happen, you can provide the computed `BUILD` file
yourself:

```bzl
system_sdk = use_extension("@rules_swift//swift:extensions.bzl", "system_sdk")
system_sdk.configure_xcode(
    build_file = "//path/to/vendored.BUILD",
    version = "26.4.0.17E192",
)
use_repo(system_sdk, "system_sdk")
```

This is useful if you trigger remote macOS builds from Linux hosts. It
is up to you to generate the file with whatever SDKs you need.

If you want to have a vendored BUILD file, but still allow discovering
other Xcode versions on macOS (which is potentially useful for beta
Xcode version support), set
`RULES_SWIFT_SYSTEM_SDK_INCLUDE_LOCAL_XCODES=1` in the environment or add
`common --repo_env=RULES_SWIFT_SYSTEM_SDK_INCLUDE_LOCAL_XCODES=1` to your
`.bazelrc.

The vendored file is always used for the configured version. Other
installed Xcode versions are generated using the SDK selection from
`configure_sdks`.

This file can be generated with this helper:

```sh
bazel run -- \
 @rules_swift//tools/explicit_modules:scan \
 --output \
 vendored.BUILD \
 --developer-dir \
 /Applications/Xcode-26.4.0-RC1.app/Contents/Developer \
 MacOSX iPhoneOS iPhoneSimulator
```

NOTE: The format of this `BUILD` file isn't considered stable, so if you
choose to vendor it yourself you should regenerate it whenever you
update `rules_swift`.

### Generating a BUILD file on platforms where Xcode cannot run

If your build runs remotely on macOS, you can generate the `BUILD`
file on a different platform using an extracted copy of Xcode and a
compatible Swift toolchain for the host.

For example, on Linux, set `DEVELOPER_DIR` to the extracted
`Xcode.app/Contents/Developer` directory and `SWIFT_TOOLCHAIN` to the
root of your Linux Swift toolchain. You can then generate a `BUILD`
file for the iOS device SDK with the following command.

```sh
platforms="$DEVELOPER_DIR/Platforms"
resources="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift"
bazel run -- \
 @rules_swift//tools/explicit_modules:scan \
 --output \
 vendored.BUILD \
 --developer-dir \
 "$DEVELOPER_DIR" \
 --xcode-version \
 26.4.0.17E192 \
 --sdk-path \
 "iPhoneOS=$platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS26.4.sdk" \
 --swiftc \
 "$SWIFT_TOOLCHAIN/usr/bin/swiftc" \
 --swiftc-arg=-resource-dir \
 --swiftc-arg="$resources" \
 iPhoneOS
```

Without `xcodebuild`, you need to pass the full Xcode version,
including the build number, to `--xcode-version`. Use the same version
you pass to `system_sdk.configure_xcode` in your `MODULE.bazel`.

Without `xcrun`, you need to pass the path to the host compiler to
`--swiftc` and specify `--sdk-path` for each SDK you want to scan. Use
the versioned SDK directory under `DEVELOPER_DIR` since the scanner
preserves its name in the generated file.

Include the SDK names at the end of the command. If you omit them,
the scanner tries to scan all supported SDKs, even if you only pass
one `--sdk-path`.

In this example, `-resource-dir` tells the host compiler where to find
Xcode's Swift standard library modules for iOS. Each `--swiftc-arg`
passes one argument to the compiler in order. Use `--swiftc-arg=VALUE`
for arguments starting with a dash.

## Handling `-application-extension`

Currently only 1 variant of PCMs are produced. These PCMs do not pass
`-application-extension` and therefore are not produced with that
enabled. This can cause build failures for `swift_library` targets that
pass this manually that look like this:

```
<unknown>:0: error: Objective-C App Extension was disabled in PCH file but is currently enabled
<unknown>:0: error: module file bazel-out/...swift.pcm cannot be loaded due to a configuration mismatch with the current compilation
```

To work around this you can change your `copts` to this:

```bzl
copts = [
    "-application-extension",
    "-Xcc",
    "-fno-application-extension",
],
```

This _should_ be harmless because Swift still validates application
extension usage when type checking.

## Handling frameworks with missing dependencies

When using explicit modules, precompiled frameworks are evaluated at a
different time than they are with implicit modules. Specifically the
`modulemap` or `swiftinterface` files are compiled in the context of
their own target, instead of in the context of the importing target.

This means any dependencies the precompiled framework has, likely on
other precompiled frameworks, have to be correctly defined in the
`BUILD` file.

Currently Swift Package Manager doesn't support dependencies on
`binaryTarget`s, which means if you're using
[`rules_swift_package_manager`](https://github.com/cgrindel/rules_swift_package_manager),
you have to manually add the dependencies through your `MODULE.bazel`
file. The build failures do not always indicate exactly what
dependencies are missing, but the end result will look something like
this:

```bzl
swift_deps.configure_package(
    name = "swiftpkg_facebook_ios_sdk",
    target_deps = {
        "FBAEMKit": [":FBSDKCoreKit_Basics"],
        "FBSDKCoreKit": [
            ":FBAEMKit",
            ":FBSDKCoreKit_Basics",
        ],
        "FBSDKGamingServicesKit": [
            ":FBSDKCoreKit",
            ":FBSDKCoreKit_Basics",
            ":FBSDKShareKit",
        ],
        "FBSDKLoginKit": [
            ":FBSDKCoreKit",
            ":FBSDKCoreKit_Basics",
        ],
        "FBSDKShareKit": [
            ":FBSDKCoreKit",
            ":FBSDKCoreKit_Basics",
        ],
    },
)
```

# Background

## Implicit modules

Previously when you had a trivial Swift file that imported a non-Swift
system framework, such as `Foundation` (for now):

```swift
import Foundation

let str: NSString = "Hello, World!"
print(str)
```

The Swift compiler would implicitly create an underlying precompiled
module (`.pcm` file) for `Foundation` in order for Swift to interact
with non-Swift APIs. Practically speaking implicit modules have a few
issues:

- These PCM files are non-hermetic, so it is possible you can get into
  bad states where the implicit modules are somehow not cache
  invalidated, leading to surprising build failures. This primarily
  happens with Xcode and not bazel, but is still possible and very hard
  to debug.
- The modules were not shared with remote execution / remote caching or
  between parallel bazel compile sandboxes. This means we end up doing
  tons of duplicate work building the identical PCMs for different
  compile actions.
- The same PCMs you need for compilation are also needed by `lldb`, but
  they might have be shared, which means `lldb` could also end up
  compiling the PCMs, leading to more duplicate work.

## Explicit modules

Explicit modules moves the concern of how PCMs are produced, and which
PCMs are used to the build system. In bazel's case this means that we
define a target for creating every possible system framework's PCM file,
and we propagate those downstream to the `swift_library` targets. Then
we pass some various compiler flags to make sure that the Swift compiler
uses our precompiled modules instead of trying to create the implicit
ones it previously would have.

This allows us to share PCMs across machines, and with compilation and
`lldb`.

## Differences from Xcode

Unlike bazel, Xcode doesn't require you strictly define your
dependencies. For explicit modules support, Xcode scans all the source
files being built, and builds only the necessary PCMs "just in time."
Bazel doesn't support this type of dynamic dependencies, so all system
modules have to be understood ahead of time, which is why we generate
the `@system_sdk` repository, and require you add them to your `deps`
(or implicitly do that for you).

Xcode also doesn't attempt to produce portable PCMs, which we do in
bazel.
