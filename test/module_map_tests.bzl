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

"""Tests for the paths in the module maps that the rules write."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")

# buildifier: disable=bzl-visibility
load("//swift/internal:module_maps.bzl", "write_module_map")

def _module_map_impl(ctx):
    header = ctx.actions.declare_file(ctx.label.name + "/headers/generated.h")
    ctx.actions.write(header, "")
    module_map = ctx.actions.declare_file(ctx.label.name + "/maps/module.modulemap")
    write_module_map(
        actions = ctx.actions,
        module_map_file = module_map,
        module_name = "GeneratedHeader",
        public_headers = [header],
    )
    return [DefaultInfo(files = depset([header, module_map]))]

_module_map = rule(
    implementation = _module_map_impl,
)

def _generated_header_path_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    [content] = [
        action.content
        for action in analysistest.target_actions(env)
        if action.outputs.to_list()[0].extension == "modulemap"
    ]

    # The path climbs from `<package>/<name>/maps` to the output root, and never
    # names that root.
    expected = "\"{}{}/{}/headers/generated.h\"".format(
        "../" * (len(target.label.package.split("/")) + 2),
        target.label.package,
        target.label.name,
    )
    asserts.true(
        env,
        expected in content,
        "Expected {} in the module map: {}".format(expected, content),
    )
    return analysistest.end(env)

_generated_header_path_test = analysistest.make(_generated_header_path_test_impl)

def module_map_test_suite(name, tags = []):
    """Test suite for module maps.

    Args:
        name: The base name to be used in targets created by this macro.
        tags: Additional tags to apply to each test.
    """
    all_tags = [name] + tags

    _module_map(
        name = "{}_generated_header_subject".format(name),
        tags = ["manual"],
    )

    _generated_header_path_test(
        name = "{}_generated_header_path".format(name),
        tags = all_tags,
        target_under_test = ":{}_generated_header_subject".format(name),
    )

    native.test_suite(
        name = name,
        tags = all_tags,
    )
