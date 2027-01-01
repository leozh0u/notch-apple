#!/bin/bash
set -euo pipefail
notch_root="$(cd "$(dirname "$0")/.." && pwd)"
notch_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/notch-agents-tests.XXXXXX")"
trap 'rm -rf "$notch_test_dir"' EXIT
swiftc -parse-as-library "$notch_root/boringNotch/components/Agents/AgentSession.swift" "$notch_root/Tests/AgentSessionChecks.swift" -o "$notch_test_dir/checks"
"$notch_test_dir/checks"
python3 "$notch_root/Tests/check-agent-hook.py"
