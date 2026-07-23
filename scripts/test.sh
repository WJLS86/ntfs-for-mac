#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/tests"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

mkdir -p "$BUILD_DIR"

swiftc \
  -swift-version 6 \
  -strict-concurrency=complete \
  -target arm64-apple-macosx13.0 \
  -sdk "$SDK_PATH" \
  -module-cache-path "$ROOT_DIR/.build/module-cache" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/Models.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/SafetyModels.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/ServiceProtocols.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/MountPointResolver.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/NTFS3GCommandBuilder.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/VolumeHealthInterpreter.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/DiagnosticReportBuilder.swift" \
  "$ROOT_DIR/Sources/MacNTFSAssistant/Shell.swift" \
  "$ROOT_DIR/Tests/main.swift" \
  -o "$BUILD_DIR/MacNTFSTests"

"$BUILD_DIR/MacNTFSTests"
