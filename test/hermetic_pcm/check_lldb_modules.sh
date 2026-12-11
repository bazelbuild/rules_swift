#!/usr/bin/env bash

set -euo pipefail

readonly binary="$1"
readonly module_map="$PWD/lldb-module-map.json"
readonly stage="$TEST_TMPDIR/debugger"
readonly logs="$TEST_UNDECLARED_OUTPUTS_DIR"
mkdir -p "$stage"

cp -RL lldb-fixture/. "$stage/"
cd "$stage"

# Xcode ships some Swift modules as part of the toolchain. Use the compiler's
# own map to expose those individual files at their recorded paths.
sdk_modules=$(jq -r '.[].modulePath // empty | select(startswith("__bazel_developer_dir_"))' "$module_map")
while IFS= read -r path; do
  [[ -n "$path" ]] || continue
  mkdir -p "$(dirname "$path")"
  cp "$DEVELOPER_DIR/${path#*/}" "$path"
done <<< "$sdk_modules"

# A symlink to the whole Developer directory would also expose SDK headers.
assert_no_developer_dir_symlink() {
  local path
  for path in __bazel_developer_dir*; do
    if [[ -L "$path" ]]; then
      echo "Unexpected developer-directory symlink: $path" >&2
      exit 1
    fi
  done
}
assert_no_developer_dir_symlink

cat > commands.lldb <<EOF
settings set symbols.clang-modules-cache-path "$TEST_TMPDIR/module-cache"
settings set target.source-map /PLACEHOLDER_DEVELOPER_DIR "$DEVELOPER_DIR"
settings set target.experimental.swift-allow-explicit-modules true
settings set target.experimental.swift-allow-implicit-modules false
settings set target.experimental.swift-allow-implicit-module-loader false
log enable -f "$logs/lldb-types.log" lldb types
target create "$binary"
breakpoint set --name pcmBreakpoint
run
frame variable value range
expression -- lldb_sum(value.squared(), NSRange(range).length)
continue
EOF

if ! xcrun lldb --no-lldbinit --batch --source commands.lldb > "$logs/lldb.log" 2>&1; then
  cat "$logs/lldb.log" >&2
  tail -120 "$logs/lldb-types.log" >&2
  exit 1
fi
cat "$logs/lldb.log"
grep -Fq 'stop reason = breakpoint' "$logs/lldb.log"
grep -Eq '^\(Int\) [$]R[0-9]+ = 42$' "$logs/lldb.log"
grep -Fq 'exited with status = 0' "$logs/lldb.log"
# The expression evaluator can recover types from the dSYM. Require an import
# from each staged artifact as well as a successful expression.
assert_project_module_loaded() {
  local module="$1" field="$2" destination
  destination=$(jq -er --arg module "$module" --arg field "$field" \
    '.[] | select(.moduleName == $module and .isSystem == false) | .[$field] // empty' "$module_map")
  if [[ "$destination" != bazel-out/* || ! -f "$destination" ]] || ! awk \
    -v module="Module import remark: loaded module '$module'" \
    -v path="loaded: '$destination'" \
    '/SwiftASTContextForExpressions/ && index($0, module) && index($0, path) { found = 1 }
     END { exit !found }' "$logs/lldb-types.log"; then
    echo "LLDB did not load $module from $destination" >&2
    exit 1
  fi
}
assert_project_module_loaded ToyModule modulePath
assert_project_module_loaded LLDBClang clangModulePath
grep -Eq "Module import remark: loaded module .*loaded: '.*MacOSX_Darwin_clang.swift.pcm'" "$logs/lldb-types.log"
if grep -Eq '(^|[[:space:]])error:|unable to load swift module|Could not import Swift modules' "$logs/lldb.log"; then
  echo 'LLDB could not import the explicit modules cleanly' >&2
  exit 1
fi
assert_no_developer_dir_symlink
