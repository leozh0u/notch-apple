#!/bin/bash
set -euo pipefail
notch_root="$(cd "$(dirname "$0")/.." && pwd)"
notch_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/notch-recents-tests.XXXXXX")"
trap 'rm -rf "$notch_test_dir"' EXIT
swiftc -parse-as-library "$notch_root"/boringNotch/components/Recents/{ClipboardHistory,QuitApps}.swift "$notch_root/Tests/RecentsChecks.swift" -o "$notch_test_dir/checks"
"$notch_test_dir/checks"
