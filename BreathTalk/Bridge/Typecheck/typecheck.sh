#!/bin/bash
# Type-checks the Bridge app's sources on a Mac without Xcode, against a stand-in for the SDK's published interface
# (SensorBioSDK.swift here). Catches most mistakes; only a real Xcode build proves the iOS app.
#   cd BreathTalk && Bridge/Typecheck/typecheck.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
swift build --target BreathLink >/dev/null
# Older SwiftPM puts modules in <bin>/Modules, the newer build system right in <bin>; search both.
bin=$(swift build --show-bin-path)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
target=arm64-apple-macos15
# Build the stand-in with library evolution, like the real binary framework, so missing @unknown defaults show up.
swiftc -emit-module -module-name SensorBioSDK -enable-library-evolution -target "$target" \
  -emit-module-path "$out/SensorBioSDK.swiftmodule" Bridge/Typecheck/SensorBioSDK.swift
swiftc -typecheck -swift-version 5 -target "$target" -I "$out" -I "$bin" -I "$bin/Modules" Bridge/Sources/*.swift
echo "Bridge sources type-check against the SDK 7.0.0 interface."
