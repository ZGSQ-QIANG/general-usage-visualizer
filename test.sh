#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path "$PWD/build/module-cache" core/settings/FrontendSettings.swift providers/codex/Quota.swift core/overlay/PawStatus.swift tests/main.swift -o build/check-port
build/check-port
node tests/dom-layout.cjs
node tests/check-dismiss.cjs
