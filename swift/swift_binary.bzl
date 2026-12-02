# Copyright 2018 The Bazel Authors. All rights reserved.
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

"""Implementation of the `swift_binary` rule."""

load(
    "@build_bazel_rules_swift//swift/internal:binary_attrs.bzl",
    "binary_rule_attrs",
)
load(
    "@build_bazel_rules_swift//swift/internal:compiling.bzl",
    "compile",
    "maybe_parse_as_library_copts",
)
load(
    "@build_bazel_rules_swift//swift/internal:features.bzl",
    "get_cc_feature_configuration",
)
load(
    "@build_bazel_rules_swift//swift/internal:internal_feature_names.bzl",
    "SWIFT_FEATURE__LAYERING_CHECK_ON_CODEGEN",
)
load(
    "@build_bazel_rules_swift//swift/internal:linking.bzl",
    "configure_features_for_binary",
    "create_linking_context_from_compilation_outputs",
    "entry_point_function_name",
    "extra_link_time_libraries_linking_contexts",
    "malloc_linking_context",
    "register_link_binary_action",
)
load(
    "@build_bazel_rules_swift//swift/internal:output_groups.bzl",
    "supplemental_compilation_output_groups",
)
load(
    "@build_bazel_rules_swift//swift/internal:providers.bzl",
    "SwiftCompilerPluginInfo",
)
load(
    "@build_bazel_rules_swift//swift/internal:toolchain_utils.bzl",
    "find_all_toolchains",
    "use_all_toolchains",
)
load(
    "@build_bazel_rules_swift//swift/internal:utils.bzl",
    "expand_locations",
    "get_compilation_contexts",
    "get_providers",
)
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load(
    "@rules_cc//cc/common:cc_helper.bzl",
    "cc_helper",
)
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":module_name.bzl", "derive_swift_module_name")
load(":providers.bzl", "SwiftBinaryInfo", "SwiftInfo", "SwiftOverlayInfo")

visibility("public")

def _swift_binary_impl(ctx):
    toolchains = find_all_toolchains(ctx)
    feature_configuration = configure_features_for_binary(
        ctx = ctx,
        requested_features = ctx.features + [
            # The `SwiftCompileModule` action may not run if the module output
            # of the binary is never used. Perform layering checks on the first
            # codegen action instead.
            SWIFT_FEATURE__LAYERING_CHECK_ON_CODEGEN,
        ],
        toolchains = toolchains,
        unsupported_features = ctx.disabled_features,
    )

    srcs = ctx.files.srcs
    output_groups = {}
    module_contexts = []

    # If the binary has sources, compile those first and collect the outputs to
    # be passed to the linker.
    if srcs:
        compiler_input_targets = (
            ctx.attr.additional_compiler_inputs + ctx.attr.swiftc_inputs
        )
        copts = expand_locations(ctx, ctx.attr.copts, compiler_input_targets)
        c_copts = expand_locations(ctx, ctx.attr.c_copts, compiler_input_targets)

        module_name = ctx.attr.module_name
        if not module_name:
            module_name = derive_swift_module_name(
                ctx.label,
                feature_configuration = feature_configuration,
            )
        entry_point_linkopts_provider = (
            toolchains.swift.entry_point_linkopts_provider
        )
        if entry_point_linkopts_provider:
            entry_point_name = entry_point_function_name(module_name)
            entry_point_copts = [
                # Use a custom entry point name so that the binary's code can
                # also be linked into another process (like a test executable)
                # without having its main function collide.
                "-Xfrontend",
                "-entry-point-function-name",
                "-Xfrontend",
                entry_point_name,
            ]
        else:
            # Target linkers without symbol-aliasing flags (such as `wasm-ld`)
            # emit `main` directly rather than aliasing a module-prefixed symbol.
            entry_point_name = None
            entry_point_copts = []

        parse_as_library_copts = maybe_parse_as_library_copts(srcs)

        compile_result = compile(
            actions = ctx.actions,
            additional_inputs = (
                ctx.files.additional_compiler_inputs + ctx.files.swiftc_inputs
            ),
            compilation_contexts = get_compilation_contexts(ctx.attr.deps),
            copts = parse_as_library_copts + copts + entry_point_copts,
            c_copts = c_copts,
            defines = ctx.attr.defines,
            feature_configuration = feature_configuration,
            local_defines = ctx.attr.local_defines,
            module_name = module_name,
            package_name = ctx.attr.package_name,
            plugins = get_providers(ctx.attr.plugins, SwiftCompilerPluginInfo),
            srcs = srcs,
            swift_infos = get_providers(ctx.attr.deps, SwiftInfo),
            toolchains = toolchains,
            target_name = ctx.label.name,
        )
        module_contexts.append(compile_result.module_context)
        compilation_outputs = compile_result.compilation_outputs
        supplemental_outputs = compile_result.supplemental_outputs
        output_groups = supplemental_compilation_output_groups(
            supplemental_outputs,
        )
    else:
        compile_result = None
        entry_point_name = None
        compilation_outputs = cc_common.create_compilation_outputs()

    # Apply the optional debugging outputs extension if the toolchain defines
    # one.
    debug_outputs_provider = toolchains.swift.debug_outputs_provider
    if debug_outputs_provider:
        debug_extension = debug_outputs_provider(ctx = ctx)
        additional_debug_outputs = debug_extension.additional_outputs
        variables_extension = debug_extension.variables_extension
    else:
        additional_debug_outputs = []
        variables_extension = {}

    additional_linker_inputs = (
        ctx.files.additional_linker_inputs + ctx.files.swiftc_inputs
    )
    binary_link_flags = expand_locations(
        ctx,
        ctx.attr.linkopts,
        ctx.attr.additional_linker_inputs + ctx.attr.swiftc_inputs,
    ) + ctx.fragments.cpp.linkopts

    # When linking the binary, make sure we use the correct entry point name.
    if entry_point_name:
        entry_point_linkopts = toolchains.swift.entry_point_linkopts_provider(
            entry_point_name = entry_point_name,
        ).linkopts
    else:
        entry_point_linkopts = []

    additional_linking_contexts = [malloc_linking_context(ctx)]
    additional_linking_contexts.extend(
        extra_link_time_libraries_linking_contexts(
            ctx,
            additional_linking_contexts = additional_linking_contexts,
            deps = ctx.attr.deps,
        ),
    )

    linking_outputs = register_link_binary_action(
        actions = ctx.actions,
        additional_inputs = additional_linker_inputs,
        additional_linking_contexts = additional_linking_contexts,
        additional_outputs = additional_debug_outputs,
        feature_configuration = feature_configuration,
        compilation_outputs = compilation_outputs,
        deps = ctx.attr.deps,
        label = ctx.label,
        module_contexts = module_contexts,
        output_type = "executable",
        stamp = ctx.attr.stamp,
        toolchains = toolchains,
        user_link_flags = binary_link_flags + entry_point_linkopts,
        variables_extension = variables_extension,
    )

    cc_helper.create_strip_action(
        ctx,
        toolchains.cc,
        ctx.fragments.cpp,
        input = linking_outputs.executable,
        output = ctx.outputs.stripped_binary,
        feature_configuration = get_cc_feature_configuration(
            feature_configuration,
        ),
    )

    providers = [
        DefaultInfo(
            executable = linking_outputs.executable,
            files = depset(
                [linking_outputs.executable] + additional_debug_outputs,
            ),
            runfiles = ctx.runfiles(
                collect_data = True,
                collect_default = True,
                files = ctx.files.data,
            ),
        ),
        coverage_common.instrumented_files_info(
            ctx,
            dependency_attributes = ["deps"],
            extensions = ["swift"],
            source_attributes = ["srcs"],
        ),
        OutputGroupInfo(**output_groups),
        RunEnvironmentInfo(
            environment = expand_locations(
                ctx,
                ctx.attr.env,
                ctx.attr.data + ctx.attr.swiftc_inputs,
            ),
        ),
    ]

    # Only create a linking context and propagate `SwiftBinaryInfo` if this rule
    # compiled something (i.e., it had sources). If it didn't, then there's
    # nothing to allow testing against.
    if compile_result:
        linking_context, _ = (
            create_linking_context_from_compilation_outputs(
                actions = ctx.actions,
                additional_inputs = additional_linker_inputs,
                alwayslink = True,
                compilation_outputs = compilation_outputs,
                feature_configuration = feature_configuration,
                label = ctx.label,
                linking_contexts = [
                    dep[CcInfo].linking_context
                    for dep in ctx.attr.deps
                    if CcInfo in dep
                ] + [
                    dep[SwiftOverlayInfo].linking_context
                    for dep in ctx.attr.deps
                    if SwiftOverlayInfo in dep
                ],
                module_context = compile_result.module_context,
                toolchains = toolchains,
                # Exclude the entry point linkopts from this linking context,
                # because it is meant to be used by other binary rules that
                # provide their own entry point while linking this "binary" in
                # as a library.
                user_link_flags = binary_link_flags,
            )
        )
        providers.append(SwiftBinaryInfo(
            cc_info = CcInfo(
                compilation_context = (
                    compile_result.module_context.clang.compilation_context
                ),
                linking_context = linking_context,
            ),
            swift_info = compile_result.swift_info,
        ))

    return providers

swift_binary = rule(
    attrs = binary_rule_attrs(stamp_default = -1),
    doc = """\
Compiles and links Swift code into an executable binary.

On Linux, this rule produces an executable binary for the desired target
architecture.

On Apple platforms, this rule produces a _single-architecture_ binary; it does
not produce universal binaries. As such, this rule is mainly useful for
creating Swift tools intended to run on the local build machine.

If you want to create a multi-architecture binary or a bundled application,
please use one of the platform-specific application rules in
[rules_apple](https://github.com/bazelbuild/rules_apple) instead of
`swift_binary`.

By default, Swift sources in a `swift_binary` are compiled with
`-parse-as-library` unless one of the files in `srcs` is named `main.swift`.
If your binary uses `@main` to define its entry point, no extra flags are
needed; if it uses top-level code as its entry point, name that file
`main.swift`.
""",
    exec_groups = {
        # The `plugins` attribute associates its `exec` transition with this
        # execution group. Even though the group is otherwise not used in this
        # rule, we must resolve the Swift toolchain in this execution group so
        # that the execution platform of the plugins will have the same
        # constraints as the execution platform as the other uses of the same
        # toolchain, ensuring that they don't get built for mismatched
        # platforms.
        "swift_plugins": exec_group(
            toolchains = use_all_toolchains(),
        ),
    },
    executable = True,
    fragments = ["cpp"],
    implementation = _swift_binary_impl,
    outputs = {
        "stripped_binary": "%{name}.stripped",
    },
    toolchains = use_all_toolchains(),
)
