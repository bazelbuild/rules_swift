#!/usr/bin/env bash

set -euo pipefail

# Only the response file passed to the compiler should exist during the job.
params=("$TMPDIR"/swiftc_params.*)
if [[ "${#params[@]}" -ne 1 || ! "${params[0]}" -ef "${1#@}" ]]; then
	echo "Expected only $1, found ${params[*]}" >&2
	exit 1
fi

# Observe the worker's invalidation decisions before Swift updates its records.
mkdir -p observed_dependencies
for dependency in "$INCREMENTAL_DIR"/*.swiftdeps "$INCREMENTAL_DIR"/*.priors; do
	if [[ -f "$dependency" ]]; then
		cp "$dependency" observed_dependencies/
	fi
done

# Forward Swift's response file unchanged, including its argument quoting.
if [[ "$OSTYPE" == darwin* ]]; then
	exec /usr/bin/xcrun "$WORKER_TEST_COMPILER" "$@"
fi
exec "$WORKER_TEST_COMPILER" "$@"
