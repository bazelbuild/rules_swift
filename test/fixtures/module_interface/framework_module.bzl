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

"""Exposes a built library as a framework module for import tests."""

load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//swift:providers.bzl", "SwiftInfo", "create_swift_module_context")

def _framework_module_impl(ctx):
    library = ctx.attr.library
    module = library[SwiftInfo].direct_modules[0]
    return [
        library[CcInfo],
        SwiftInfo(modules = [create_swift_module_context(
            name = module.name,
            is_framework = True,
            clang = module.clang,
            swift = module.swift,
        )]),
    ]

framework_module = rule(
    implementation = _framework_module_impl,
    attrs = {
        "library": attr.label(mandatory = True, providers = [SwiftInfo, CcInfo]),
    },
)
