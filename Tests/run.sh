#!/bin/zsh
# Build and run the model checks with the Xcode toolchain; no project or test target needed.
set -e
cd "${0:A:h}/.."
out="${TMPDIR:-/tmp}/ntfyme-checks"
xcrun swiftc -default-isolation MainActor -parse-as-library \
  ntfyme/Models.swift Tests/ModelsChecks.swift -o "$out" "$@"
"$out"
