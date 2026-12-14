#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path "$PWD/build/module-cache" providers/codex/Trust.swift providers/codex/Quota.swift core/overlay/PawStatus.swift tests/main.swift -o build/check-security
build/check-security
node tests/dom-layout.cjs
node tests/check-dismiss.cjs
