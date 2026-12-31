load("@bazel_skylib//rules:build_test.bzl", "build_test")

filegroup(
    name = "fuzzer_runtime",
    srcs = select({
        # 21 is the Clang version of the Swift release in MODULE.bazel.
        "@platforms//os:macos": ["@swift_toolchain_xcode//:usr/lib/clang/21/lib/darwin/libclang_rt.fuzzer_osx.a"],
        "//conditions:default": [],
    }),
)

build_test(
    name = "fuzzer_runtime_build_test",
    targets = [":fuzzer_runtime"],
)
