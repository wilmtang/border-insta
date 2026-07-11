#!/usr/bin/env bash
# Copyright (C) 2026 SquareFit contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/SquareFit.xcodeproj"
SCHEME="SquareFit"
SIMULATOR_NAME="${SIMULATOR_NAME:-iPhone 17 Pro}"
SIMULATOR_ID="${SIMULATOR_ID:-$SIMULATOR_NAME}"
DERIVED_DATA="${DERIVED_DATA:-$(mktemp -d "${TMPDIR:-/tmp}/squarefit-maestro-derived.XXXXXX")}"
KEEP_DERIVED_DATA="${KEEP_DERIVED_DATA:-0}"

cleanup() {
    if [[ "$KEEP_DERIVED_DATA" != "1" ]]; then
        rm -rf "$DERIVED_DATA"
    fi
}
trap cleanup EXIT

if ! command -v maestro >/dev/null 2>&1; then
    cat >&2 <<'MESSAGE'
Maestro is not installed.

Install it from https://docs.maestro.dev/ and re-run:
  scripts/maestro-e2e.sh
MESSAGE
    exit 127
fi

echo "Booting simulator: $SIMULATOR_ID"
xcrun simctl boot "$SIMULATOR_ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$SIMULATOR_ID" -b

echo "Building $SCHEME for $SIMULATOR_NAME"
xcodebuild \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration Debug \
    -destination "platform=iOS Simulator,name=$SIMULATOR_NAME" \
    -derivedDataPath "$DERIVED_DATA" \
    build

APP_PATH="$(
    find "$DERIVED_DATA/Build/Products/Debug-iphonesimulator" \
        -maxdepth 2 \
        -type d \
        -name "$SCHEME.app" \
        -print \
        -quit
)"

if [[ -z "$APP_PATH" ]]; then
    echo "Could not find built app for $SCHEME" >&2
    exit 1
fi

echo "Installing $APP_PATH"
xcrun simctl install "$SIMULATOR_ID" "$APP_PATH"

echo "Running Maestro flows"
maestro test "$ROOT_DIR/.maestro"
