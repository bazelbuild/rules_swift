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

"""Detection and validation helpers for Swift bridging header compiler flags."""

visibility([
    "@build_bazel_rules_swift//swift/...",
])

# Compiler flags that import an Objective-C/C bridging header.
_BRIDGING_HEADER_FLAGS = (
    "-import-objc-header",
    "-import-bridging-header",
    "-internal-import-bridging-header",
)

def find_bridging_header_flag(flags):
    """Returns the first bridging header import flag in `flags`, or `None`.

    Args:
        flags: A list of compiler flags to scan.

    Returns:
        The first matching bridging header import flag string, or `None` if no
        such flag is present.
    """
    for flag in flags:
        if flag in _BRIDGING_HEADER_FLAGS:
            return flag
    return None

def has_bridging_header_flag(flags):
    """Returns `True` if `flags` contains a bridging header import flag.

    Args:
        flags: A list of compiler flags to scan.

    Returns:
        `True` if any bridging header import flag is present in `flags`,
        otherwise `False`.
    """
    return bool(find_bridging_header_flag(flags))

def has_bridging_pch_flag(flags):
    """Returns `True` if `flags` explicitly enables or disables bridging PCH.

    Args:
        flags: A list of compiler flags to scan.

    Returns:
        `True` if `-enable-bridging-pch` or `-disable-bridging-pch` is present
        in `flags`, otherwise `False`.
    """
    for flag in flags:
        if flag == "-enable-bridging-pch" or flag == "-disable-bridging-pch":
            return True
    return False

def validate_bridging_header_flags(
        copts,  # @unused
        *,
        feature_configuration = None):  # @unused
    """Validates bridging header flags in `copts` against workspace policies.

    Args:
        copts: The list of compiler flags passed to the Swift compile action.
        feature_configuration: The Swift feature configuration for the target
            being compiled.
    """

    return
