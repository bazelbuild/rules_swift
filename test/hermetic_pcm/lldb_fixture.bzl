"""Exposes the binary's compiler inputs at their exec paths in test runfiles."""

def _debug_transition_impl(settings, _attr):
    return {
        "//command_line_option:apple_generate_dsym": True,
        "//command_line_option:compilation_mode": "dbg",
        "//command_line_option:features": settings["//command_line_option:features"] + [
            "swift.use_c_modules",
            "swift.emit_c_module",
            "swift.use_explicit_swift_module_map",
            "-swift.add_default_precompiled_modules",
        ],
    }

_debug_transition = transition(
    implementation = _debug_transition_impl,
    inputs = ["//command_line_option:features"],
    outputs = [
        "//command_line_option:apple_generate_dsym",
        "//command_line_option:compilation_mode",
        "//command_line_option:features",
    ],
)

def _lldb_fixture_impl(ctx):
    binary = ctx.attr.binary[0]
    files = binary[DefaultInfo].files.to_list()
    runfiles = {}
    for action in binary.actions:
        if action.mnemonic in ["SwiftCompile", "SwiftDeriveFiles"]:
            for f in action.inputs.to_list() + action.outputs.to_list():
                if f.extension in ["pcm", "swiftmodule", "swiftdoc", "swiftsourceinfo"]:
                    files.append(f)
                elif f.basename.endswith(".swift-explicit-module-map.json"):
                    runfiles["lldb-module-map.json"] = f
    runfiles.update({"lldb-fixture/" + f.path: f for f in files})
    return [DefaultInfo(
        files = depset([binary[DefaultInfo].files_to_run.executable]),
        runfiles = ctx.runfiles(symlinks = runfiles),
    )]

lldb_fixture = rule(
    implementation = _lldb_fixture_impl,
    attrs = {
        "binary": attr.label(cfg = _debug_transition, mandatory = True),
    },
)
