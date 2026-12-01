# Copyright 2020 The Bazel Authors. All rights reserved.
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

"""Constants defining user-facing feature names used throughout the build rules."""

visibility([
    "@build_bazel_rules_swift//swift/...",
])

# We use the following constants within the rule definitions to prevent the
# possibility of typos when referring to them as part of the implementation, but
# we explicitly do not export them since it's not a common practice to use them
# that way in BUILD files; the expectation is that the actual string literals
# would be used there. (There is also no good way to generate documentation yet
# for constants since they don't have "doc" attributes, so exposing them in a
# more structured way doesn't provide a benefit there either.)
#
# Internal (`swift._*`) features that are not user-facing live in
# `internal_feature_names.bzl`.

# If this feature is enabled, the toolchain should enable the features that are
# available in Swift 6 language mode. If the toolchain supports
# `-swift-version 6`, it will do so using that flag. If it is older, it will
# enable the set of upcoming features that will be on by default in Swift 6,
# allowing users to prepare their code base by opting in to the full set of
# Swift 6 features even before switching to a Swift 6 compiler.
SWIFT_FEATURE_ENABLE_V6 = "swift.enable_v6"

# If enabled, C and Objective-C libraries that are direct or transitive
# dependencies of a Swift library will emit explicit precompiled modules that
# are compatible with Swift's ClangImporter and propagate them up the build
# graph.
SWIFT_FEATURE_EMIT_C_MODULE = "swift.emit_c_module"

# If enabled, when compiling an explicit C or Objectve-C module, every header
# included by the module being compiled must belong to one of the modules listed
# in its dependencies. This is ignored for system modules.
SWIFT_FEATURE_LAYERING_CHECK_FOR_C_DEPS = "swift.layering_check_for_c_deps"

# If enabled, an error will be emitted when compiling Swift code if it imports
# any module that is not listed among the direct dependencies of the target.
SWIFT_FEATURE_LAYERING_CHECK_SWIFT = "swift.layering_check_swift"

# If enabled, Swift compilation actions will use batch mode by passing
# `-enable-batch-mode` to `swiftc`. This is a new compilation mode as of
# Swift 4.2 that is intended to speed up non-incremental non-WMO builds by
# invoking a smaller number of frontend processes and passing them batches of
# source files.
SWIFT_FEATURE_ENABLE_BATCH_MODE = "swift.enable_batch_mode"

# If enabled, Swift compilation actions will pass the `-enable-testing` flag
# that modifies visibility controls to let a module be imported with the
# `@testable` attribute. This feature will be enabled by default for
# dbg/fastbuild builds and disabled by default for opt builds.
SWIFT_FEATURE_ENABLE_TESTING = "swift.enable_testing"

# If enabled, line-tables-only debug info (`-gline-tables-only`), debug module
# paths (`-debug-module-path`), and debug module embedding are enabled in
# `fastbuild` compilations (unless overridden by `swift._full_debug_info`).
# Enabled by default on non-Apple toolchains and disabled by default on Apple
# toolchains to match Apple C++ toolchains' `-g0` `fastbuild` default.
SWIFT_FEATURE_FASTBUILD_DEBUG_INFO = "swift.fastbuild_debug_info"

# If enabled alongside `swift.experimental.Embedded`, passes
# `-Xfrontend -no-allocations` to diagnose any heap allocations as compile-time
# errors and avoid linking allocating runtime functions. Has no effect when
# Embedded Swift is not enabled.
SWIFT_FEATURE_NO_ALLOCATIONS = "swift.no_allocations"

# If enabled, builds using the "opt" compilation mode will invoke `swiftc` with
# the `-whole-module-optimization` flag (in addition to `-O`).
SWIFT_FEATURE_OPT_USES_WMO = "swift.opt_uses_wmo"

# If enabled, builds using the "opt" compilation mode will invoke `swiftc` with
# the `-Osize` flag instead of `-O`.
SWIFT_FEATURE_OPT_USES_OSIZE = "swift.opt_uses_osize"

# If enabled, compilations that are using whole-module optimization and also
# request optimizations via the `-O` flag group will have cross-module
# optimization performed. This is the default behavior for the Swift compiler
# and for these build rules, with one exception: because CMO prevents
# parallelized compilation, we unconditionally disable CMO for targets built in
# an `exec` configuration under the presumption that build speed is more
# important than runtime performance for build tools.
SWIFT_FEATURE_OPT_USES_CMO = "swift.opt_uses_cmo"

# If enabled, Swift compiler invocations will use precompiled modules from
# dependencies instead of module maps and headers, if those dependencies provide
# them.
SWIFT_FEATURE_USE_C_MODULES = "swift.use_c_modules"

# If enabled, builds using the "dbg" compilation mode will explicitly disable
# swiftc from producing swiftmodules containing embedded file paths, which are
# inherently non-portable across machines.
#
# To used these modules from lldb, target settings must be correctly populated.
# For example:
#     target.swift-module-search-paths
#     target.swift-framework-search-paths
#     target.swift-extra-clang-flags
SWIFT_FEATURE_CACHEABLE_SWIFTMODULES = "swift.cacheable_swiftmodules"

# If enabled, the .swiftmodule file for the affected target will not be
# embedded in debug info and propagated to the linker.
#
# The name of this feature is negative because it is meant to be a temporary
# workaround until ld64 is fixed (in Xcode 12) so that builds that pass large
# numbers of `-Wl,-add_ast_path,<path>` flags to the linker do not overrun the
# system command line limit.
SWIFT_FEATURE_NO_EMBED_DEBUG_MODULE = "swift.no_embed_debug_module"

# If enabled, requests the `-disable-availability-checking` frontend flag.
# This disables checking for potentially unavailable APIs.
SWIFT_FEATURE_DISABLE_AVAILABILITY_CHECKING = "swift.disable_availability_checking"

# If enabled, requests the `-strict-memory-safety` compiler flag.
SWIFT_FEATURE_STRICT_MEMORY_SAFETY = "swift.strict_memory_safety"

# If enabled, parallelize the compilation of Swift modules and their object
# files by registering separate actions for each.
SWIFT_FEATURE_COMPILE_IN_PARALLEL = "swift.compile_in_parallel"

# If enabled, the Bazel label itself will be used as the module name for the
# target. This is only supported by Swift 6.2 and above.
SWIFT_FEATURE_LABEL_AS_MODULE_NAME = "swift.label_as_module_name"

# Enables Embedded Swift (`-enable-experimental-feature Embedded`), along with
# whole-module optimization across all compilation modes. This can be enabled
# globally via the `//.../swift:embedded` build setting, by toolchains targeting
# Embedded-only platforms, or directly via `swift.experimental.Embedded`.
SWIFT_FEATURE_EXPERIMENTAL_EMBEDDED = "swift.experimental.Embedded"

# If enabled, emits LLVM bitcode for Full Link-Time Optimization
# (`-lto=llvm-full`). If `swift.lto_thin` is also enabled, `swift.lto_thin`
# takes precedence.
SWIFT_FEATURE_LTO_FULL = "swift.lto_full"

# If enabled, emits LLVM bitcode for Thin Link-Time Optimization
# (`-lto=llvm-thin`).
SWIFT_FEATURE_LTO_THIN = "swift.lto_thin"
