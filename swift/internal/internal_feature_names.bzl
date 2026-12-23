# Copyright 2026 The Bazel Authors. All rights reserved.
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

"""Constants defining internal feature names used by the rules and toolchains."""

visibility([
    "@build_bazel_rules_swift//swift/...",
])

# These `swift._*` features are implementation details of `rules_swift` and its
# toolchains. They are set programmatically by rule implementations or
# toolchains and are rejected by `configure_features` if requested or disabled
# directly on targets, packages, or the command line. User-facing features live
# in `feature_names.bzl`.

# These features correspond to the current Bazel compilation mode. Exactly one
# of them will be enabled by the toolchain. (We define our own because we cannot
# depend on the equivalent C++ features being enabled if the toolchain does not
# require them for any of its behavior.)
SWIFT_FEATURE__DBG = "swift._dbg"
SWIFT_FEATURE__FASTBUILD = "swift._fastbuild"
SWIFT_FEATURE__OPT = "swift._opt"

# This feature is enabled if coverage collection is enabled for the build. (See
# the note above about not depending on the C++ features.)
SWIFT_FEATURE__COVERAGE = "swift._coverage"

# If enabled, builds will use the `-file-prefix-map` feature to remap the
# current working directory to `.`, which permits debugging remote or sandboxed
# builds as well as hermetic index and coverage information. This requires
# Xcode 14 or newer.
SWIFT_FEATURE__FILE_PREFIX_MAP = "swift._file_prefix_map"

# If enabled, C and Objective-C libraries that are direct or transitive
# dependencies of a Swift library will emit explicit precompiled modules that
# are compatible with Swift's ClangImporter and propagate them up the build
# graph.
SWIFT_FEATURE__EMIT_C_MODULE = "swift._emit_c_module"

# If enabled, the layering check will be performed during the
# `SwiftCompileCodegen` action (specifically the first batch) instead of the
# `SwiftCompileModule` action. This is necessary for targets like terminal
# binaries where the module action might be pruned by Bazel when its output is
# not used downstream.
SWIFT_FEATURE__LAYERING_CHECK_ON_CODEGEN = "swift._layering_check_on_codegen"

# If enabled, the C or Objective-C target should be compiled as a system module.
SWIFT_FEATURE__SYSTEM_MODULE = "swift._system_module"

# If enabled, Swift compilation actions will use batch mode by passing
# `-enable-batch-mode` to `swiftc`. This is a new compilation mode as of
# Swift 4.2 that is intended to speed up non-incremental non-WMO builds by
# invoking a smaller number of frontend processes and passing them batches of
# source files.
SWIFT_FEATURE__ENABLE_BATCH_MODE = "swift._enable_batch_mode"

# If enabled, full debug info should be generated instead of line-tables-only.
# This is required when dSYMs are requested via the `--apple_generate_dsym` flag
# but the compilation mode is `fastbuild`, because `dsymutil` emits spurious
# warnings otherwise.
SWIFT_FEATURE__FULL_DEBUG_INFO = "swift._full_debug_info"

# If enabled, paths embedded into precompiled Clang modules will be relative to
# the workspace, not to the modulemap file location. Paths in the module maps
# themselves will still be treated as modulemap-relative.
SWIFT_FEATURE__MODULE_HOME_IS_CWD = "swift._module_home_is_cwd"

# If enabled, compilation actions and module map generation will assume that the
# header paths in module maps are relative to the current working directory
# (i.e., the workspace root); if disabled, header paths in module maps are
# relative to the location of the module map file.
SWIFT_FEATURE__MODULE_MAP_HOME_IS_CWD = "swift._module_map_home_is_cwd"

# When code is compiled with ASAN enabled, a reference to a versioned symbol is
# emitted that ensures that the object files are linked to a version of the ASAN
# runtime library that is known to be compatible. If this feature is enabled,
# the versioned symbol reference will be omitted, allowing the object files to
# link to any version of the ASAN runtime library.
SWIFT_FEATURE__NO_ASAN_VERSION_CHECK = "swift._no_asan_version_check"

# If enabled, and if the toolchain specifies a generated header rewriting tool,
# that tool will be invoked after compilation to rewrite the generated header in
# place.
SWIFT_FEATURE__REWRITE_GENERATED_HEADER = "swift._rewrite_generated_header"

# If enabled, Swift compiler invocations will use precompiled modules from
# dependencies instead of module maps and headers, if those dependencies provide
# them.
SWIFT_FEATURE__USE_C_MODULES = "swift._use_c_modules"

# If enabled, Swift modules for dependencies will be passed to the compiler
# using a JSON file instead of `-I` search paths.
SWIFT_FEATURE__USE_EXPLICIT_SWIFT_MODULE_MAP = "swift._use_explicit_swift_module_map"

# If enabled, requests the `-enable-library-evolution` swiftc flag which is
# required for newer features like swiftinterface file generation.
SWIFT_FEATURE__ENABLE_LIBRARY_EVOLUTION = "swift._enable_library_evolution"

# If enabled, requests the swiftinterface file to be built on the swiftc
# invocation.
SWIFT_FEATURE__EMIT_SWIFTINTERFACE = "swift._emit_swiftinterface"

# If enabled, declare `.swiftsourceinfo` files as outputs that Bazel will track.
# When `swift._file_prefix_map` and `swift._supports_prefix_map_sourceinfo` are
# also enabled, the rules pass `-Xfrontend -prefix-map-sourceinfo` so paths are
# workspace-relative and `LastModified` timestamps are zeroed for deterministic
# builds.
SWIFT_FEATURE__DECLARE_SWIFTSOURCEINFO = "swift._declare_swiftsourceinfo"

# A private feature that is set by the toolchain if a flag enabling WMO was
# passed on the command line using `--swiftcopt`. Users should never manually
# enable, disable, or query this feature.
SWIFT_FEATURE__WMO_IN_SWIFTCOPTS = "swift._wmo_in_swiftcopts"

# A private feature that is set by the toolchain if the flags `-num-threads 1`
# were passed on the command line using `--swiftcopt`. Users should never
# manually enable, disable, or query this feature.
SWIFT_FEATURE__NUM_THREADS_1_IN_SWIFTCOPTS = "swift._num_threads_1_in_swiftcopts"

# A private feature that is set by the toolchain if an optimization flag in the
# `-O` flag group was passed on the command line using `--swiftcopt`. Users
# should never manually enable, disable, or query this feature.
SWIFT_FEATURE__OPT_IN_SWIFTCOPTS = "swift._opt_in_swiftcopts"

# If enabled, allow public symbols to be internalized at link time to support
# better dead-code stripping. This assumes that all clients of public types are
# part of the same link unit or that public symbols linked into frameworks are
# explicitly exported via `-exported_symbols_list`.
SWIFT_FEATURE__INTERNALIZE_AT_LINK = "swift._internalize_at_link"

# A private feature that is set by the toolchain if it supports the
# `-const-gather-protocols-list` driver flag (Swift 6.4 and above). Users should
# never manually enable, disable, or query this feature.
SWIFT_FEATURE__SUPPORTS_CONST_GATHER_PROTOCOLS_LIST = "swift._supports_const_gather_protocols_list"

# A private feature that is set by the toolchain if it supports the
# `-debug-module-path` driver flag (Swift 6.4 and above). Users should never
# manually enable, disable, or query this feature.
SWIFT_FEATURE__SUPPORTS_DEBUG_MODULE_PATH = "swift._supports_debug_module_path"

# A private feature that is set by the toolchain if it supports the
# `-prefix-map-sourceinfo` frontend flag. Users should never manually enable,
# disable, or query this feature.
SWIFT_FEATURE__SUPPORTS_PREFIX_MAP_SOURCEINFO = "swift._supports_prefix_map_sourceinfo"

# If enabled, passes `-Xcc -std=gnu2x` to actions that invoke ClangImporter so
# C and Objective-C headers are parsed in C23 (`gnu2x`) mode.
SWIFT_FEATURE__STD_GNU2X = "swift._std_gnu2x"

# If enabled, adds coverage-guided fuzzing instrumentation during compilation
# without linking a fuzzing engine runtime (matching `-sanitize=fuzzer-no-link`
# semantics).
SWIFT_FEATURE__FUZZER_NO_LINK = "swift._fuzzer_no_link"
