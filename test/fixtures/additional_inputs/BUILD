load("@rules_cc//cc:cc_library.bzl", "cc_library")
load(
    "//swift:swift_binary.bzl",
    "swift_binary",
)
load(
    "//swift:swift_library.bzl",
    "swift_library",
)
load(
    "//swift:swift_overlay.bzl",
    "swift_overlay",
)
load(
    "//swift:swift_test.bzl",
    "swift_test",
)
load("//test/fixtures:common.bzl", "FIXTURE_TAGS")

package(
    default_visibility = ["//test:__subpackages__"],
)

licenses(["notice"])

swift_library(
    name = "lib",
    srcs = ["Empty.swift"],
    additional_compiler_inputs = ["compiler_input.txt"],
    additional_linker_inputs = ["linker_input.txt"],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath compiler_input.txt)",
    ],
    linkopts = [
        "-Xlinker",
        "$(execpath linker_input.txt)",
    ],
    tags = FIXTURE_TAGS,
)

swift_library(
    name = "mixed_lib",
    srcs = [
        "Empty.swift",
        "empty.c",
    ],
    hdrs = ["header.h"],
    additional_compiler_inputs = ["compiler_input.txt"],
    additional_linker_inputs = ["linker_input.txt"],
    c_copts = [
        "-include",
        "$(execpath compiler_input.txt)",
    ],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath compiler_input.txt)",
    ],
    linkopts = [
        "-Xlinker",
        "$(execpath linker_input.txt)",
    ],
    tags = FIXTURE_TAGS,
)

swift_binary(
    name = "binary",
    srcs = ["Empty.swift"],
    additional_compiler_inputs = ["compiler_input.txt"],
    additional_linker_inputs = ["linker_input.txt"],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath compiler_input.txt)",
    ],
    data = ["data_input.txt"],
    env = {
        "DATA_PATH": "$(rootpath data_input.txt)",
    },
    linkopts = [
        "-Xlinker",
        "$(execpath linker_input.txt)",
    ],
    tags = FIXTURE_TAGS,
)

swift_test(
    name = "test",
    srcs = ["Empty.swift"],
    additional_compiler_inputs = ["compiler_input.txt"],
    additional_linker_inputs = ["linker_input.txt"],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath compiler_input.txt)",
    ],
    data = ["data_input.txt"],
    discover_tests = False,
    env = {
        "DATA_PATH": "$(rootpath data_input.txt)",
    },
    linkopts = [
        "-Xlinker",
        "$(execpath linker_input.txt)",
    ],
    tags = FIXTURE_TAGS,
)

swift_overlay(
    name = "overlay",
    srcs = ["Empty.swift"],
    additional_compiler_inputs = ["compiler_input.txt"],
    additional_linker_inputs = ["linker_input.txt"],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath compiler_input.txt)",
    ],
    linkopts = [
        "-Xlinker",
        "$(execpath linker_input.txt)",
    ],
    tags = FIXTURE_TAGS,
)

cc_library(
    name = "cc_with_overlay",
    hdrs = ["header.h"],
    aspect_hints = [":overlay"],
    tags = FIXTURE_TAGS,
)

swift_library(
    name = "downstream_of_overlay",
    srcs = ["Empty.swift"],
    tags = FIXTURE_TAGS,
    deps = [":cc_with_overlay"],
)

swift_library(
    name = "legacy_lib",
    srcs = ["Empty.swift"],
    copts = [
        "-Xfrontend",
        "-group-info-path",
        "-Xfrontend",
        "$(execpath legacy_input.txt)",
    ],
    linkopts = [
        "-Xlinker",
        "$(execpath legacy_input.txt)",
    ],
    swiftc_inputs = ["legacy_input.txt"],
    tags = FIXTURE_TAGS,
)

swift_test(
    name = "legacy_test",
    srcs = ["Empty.swift"],
    data = ["legacy_input.txt"],
    discover_tests = False,
    env = {
        "LEGACY_PATH": "$(rootpath legacy_input.txt)",
    },
    swiftc_inputs = ["legacy_input.txt"],
    tags = FIXTURE_TAGS,
)
