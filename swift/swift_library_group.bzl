# Copyright 2024 The Bazel Authors. All rights reserved.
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

"""Implementation of the `swift_library_group` rule."""

load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_cc//cc/common:objc_info.bzl", "ObjcInfo", "new_objc_provider")
load("//swift/internal:attrs.bzl", "swift_deps_attr")
load(
    "//swift/internal:feature_names.bzl",
    "SWIFT_FEATURE_LAYERING_CHECK_FOR_C_DEPS",
    "SWIFT_FEATURE_LAYERING_CHECK_SWIFT",
    "SWIFT_FEATURE_NO_TOOLCHAIN_IMPLICIT_DEPS",
)
load(
    "//swift/internal:features.bzl",
    "configure_features",
    "is_feature_enabled",
)
load(
    "//swift/internal:toolchain_utils.bzl",
    "find_all_toolchains",
    "use_all_toolchains",
)
load(
    "//swift/internal:utils.bzl",
    "get_providers",
    "toolchain_implicit_deps_providers",
)
load(":providers.bzl", "SwiftInfo")
load(":swift_clang_module_aspect.bzl", "swift_clang_module_aspect")

def _swift_info(feature_configuration, implicit_deps_providers, deps):
    # Re-exporting every dep SwiftInfo as *direct* (upstream b054a972) is only
    # needed so the Swift layering check can see through the group.
    # `_swift_info_init` materializes each direct provider's `direct_modules`
    # into a fresh per-node list, so chains of groups snowball analysis time
    # and memory at monorepo scale. Keep the direct pass-through only where a
    # layering-check feature can consume it.
    if is_feature_enabled(
        feature_configuration = feature_configuration,
        feature_name = SWIFT_FEATURE_LAYERING_CHECK_SWIFT,
    ) or is_feature_enabled(
        feature_configuration = feature_configuration,
        feature_name = SWIFT_FEATURE_LAYERING_CHECK_FOR_C_DEPS,
    ):
        return SwiftInfo(
            direct_swift_infos = get_providers(deps, SwiftInfo),
            swift_infos = implicit_deps_providers.swift_infos,
        )
    return SwiftInfo(
        swift_infos = (get_providers(deps, SwiftInfo) +
                       implicit_deps_providers.swift_infos),
    )

def _swift_library_group_impl(ctx):
    toolchains = find_all_toolchains(ctx)

    deps = ctx.attr.deps

    feature_configuration = configure_features(
        ctx = ctx,
        swift_toolchain = toolchains.swift,
        requested_features = ctx.features,
        unsupported_features = ctx.disabled_features,
    )
    implicit_deps_providers = toolchain_implicit_deps_providers(
        no_toolchain_implicit_deps = is_feature_enabled(
            feature_configuration = feature_configuration,
            feature_name = SWIFT_FEATURE_NO_TOOLCHAIN_IMPLICIT_DEPS,
        ),
        swift_toolchain = toolchains.swift,
    )

    return [
        DefaultInfo(),
        cc_common.merge_cc_infos(
            cc_infos = ([dep[CcInfo] for dep in deps if CcInfo in dep] +
                        implicit_deps_providers.cc_infos),
        ),
        coverage_common.instrumented_files_info(
            ctx,
            dependency_attributes = ["deps"],
        ),
        _swift_info(feature_configuration, implicit_deps_providers, deps),
        # Propagate an `ObjcInfo` provider with linking info about the
        # library so that linking with Apple Starlark APIs/rules works
        # correctly.
        # TODO(b/171413861): This can be removed when the Obj-C rules are
        # migrated to use `CcLinkingContext`.
        new_objc_provider(
            providers = get_providers(deps, ObjcInfo),
        ),
    ]

swift_library_group = rule(
    attrs = {
        "deps": swift_deps_attr(
            aspects = [swift_clang_module_aspect],
            doc = "A list of targets that should be included in the group.",
        ),
    },
    doc = """\
Groups Swift compatible libraries (e.g. `swift_library` and `objc_library`).
The target can be used anywhere a `swift_library` can be used. It behaves
similar to source-less `{cc,obj}_library` targets.

A new module isn't created for this target, you need to import the grouped
libraries directly.
""",
    fragments = ["cpp"],
    implementation = _swift_library_group_impl,
    toolchains = use_all_toolchains(),
)
