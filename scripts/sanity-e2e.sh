#!/usr/bin/env bash
# Copyright (C) 2026 SquareFit contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/SquareFit.xcodeproj"
SCHEME="SquareFit"
SIMULATOR_NAME="${SIMULATOR_NAME:-iPhone 17}"
SIMULATOR_ID="${SIMULATOR_ID:-$SIMULATOR_NAME}"
DERIVED_DATA="$(mktemp -d "${TMPDIR:-/tmp}/squarefit-e2e-derived.XXXXXX")"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/build/e2e}"
SCREENSHOT_PATH="$ARTIFACT_DIR/sanity-launch.png"

cleanup() {
    if [[ -n "${BUNDLE_ID:-}" ]]; then
        xcrun simctl terminate "$SIMULATOR_ID" "$BUNDLE_ID" >/dev/null 2>&1 || true
    fi
    rm -rf "$DERIVED_DATA"
}
trap cleanup EXIT

mkdir -p "$ARTIFACT_DIR"

echo "Booting simulator: $SIMULATOR_ID"
xcrun simctl boot "$SIMULATOR_ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$SIMULATOR_ID" -b

echo "Building $SCHEME"
xcodebuild \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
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

BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Info.plist")"

echo "Installing $APP_PATH"
xcrun simctl install "$SIMULATOR_ID" "$APP_PATH"

echo "Launching $BUNDLE_ID"
xcrun simctl launch "$SIMULATOR_ID" "$BUNDLE_ID"
sleep 3

xcrun simctl get_app_container "$SIMULATOR_ID" "$BUNDLE_ID" app >/dev/null
xcrun simctl io "$SIMULATOR_ID" screenshot "$SCREENSHOT_PATH" >/dev/null

if [[ ! -s "$SCREENSHOT_PATH" ]]; then
    echo "Launch screenshot was not created: $SCREENSHOT_PATH" >&2
    exit 1
fi

SCREENSHOT_WIDTH="$(sips -g pixelWidth "$SCREENSHOT_PATH" | awk '/pixelWidth/ { print $2 }')"
SCREENSHOT_HEIGHT="$(sips -g pixelHeight "$SCREENSHOT_PATH" | awk '/pixelHeight/ { print $2 }')"

if [[ -z "$SCREENSHOT_WIDTH" || -z "$SCREENSHOT_HEIGHT" ||
      "$SCREENSHOT_WIDTH" -le 0 || "$SCREENSHOT_HEIGHT" -le 0 ]]; then
    echo "Launch screenshot has invalid dimensions: $SCREENSHOT_PATH" >&2
    exit 1
fi

echo "Sanity e2e passed. Screenshot: $SCREENSHOT_PATH (${SCREENSHOT_WIDTH}x${SCREENSHOT_HEIGHT})"
