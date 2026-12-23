#!/bin/bash
set -euo pipefail

APP_NAME="LocalAIOlla"
APP_VERSION="3.2.0"
BUNDLE_ID="com.localaiolla.desktop"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/${APP_NAME}.app"
DEST_APP="/Applications/${APP_NAME}.app"
SOURCES_DIR="$SRC_APP/Contents/Resources/Sources"

if [[ "${1:-}" == "--uninstall" ]]; then
  echo "╔════════════════════════════════════════════════════════╗"
  echo "║    ${APP_NAME} v${APP_VERSION} — Complete Zero-Trace Uninstaller    ║"
  echo "╚════════════════════════════════════════════════════════╝"
  echo ""
  echo "→ Stopping any running ${APP_NAME} instance..."
  pkill -x "${APP_NAME}" 2>/dev/null || true
  sleep 0.5

  echo "→ Removing ${DEST_APP}..."
  if [[ -d "$DEST_APP" ]]; then
    rm -rf "$DEST_APP" 2>/dev/null || sudo rm -rf "$DEST_APP"
  fi

  echo "→ Cleaning Application Support, Caches, Preferences & Lockfiles..."
  rm -rf "$HOME/Library/Application Support/${APP_NAME}"
  rm -rf "$HOME/Library/Caches/${BUNDLE_ID}"
  rm -rf "$HOME/Library/Preferences/${BUNDLE_ID}.plist"
  rm -rf "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState"
  rm -rf "/tmp/${BUNDLE_ID}.lock" "/tmp/LocalAIOlla-native-bin" "/tmp/localaiolla-ollama.log"

  echo ""
  echo "✓ ${APP_NAME} has been completely uninstalled (zero leftover traces)."
  exit 0
fi

echo "╔════════════════════════════════════════════════════════╗"
echo "║      ${APP_NAME} v${APP_VERSION} — Native macOS App Installer      ║"
echo "╚════════════════════════════════════════════════════════╝"
echo ""

if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Error: Xcode Command Line Tools (swiftc) not found."
  echo "Install them with: xcode-select --install"
  exit 1
fi

echo "→ Stopping any running ${APP_NAME} instance..."
pkill -x "${APP_NAME}" 2>/dev/null || true
sleep 0.4

BUILD_TMP="$(mktemp -d /tmp/localaiolla_build.XXXXXX)"
trap 'rm -rf "$BUILD_TMP"' EXIT

SWIFT_FILES=("$SOURCES_DIR"/*.swift)
FRAMEWORKS=(-framework AppKit -framework Foundation -framework ImageIO -framework UniformTypeIdentifiers)

echo "→ Compiling native Swift Universal binary (arm64 + x86_64, macOS 14.0+)..."
xcrun swiftc -swift-version 5 -O -whole-module-optimization \
  -target arm64-apple-macos14.0 \
  "${FRAMEWORKS[@]}" \
  "${SWIFT_FILES[@]}" \
  -o "$BUILD_TMP/${APP_NAME}_arm64"

xcrun swiftc -swift-version 5 -O -whole-module-optimization \
  -target x86_64-apple-macos14.0 \
  "${FRAMEWORKS[@]}" \
  "${SWIFT_FILES[@]}" \
  -o "$BUILD_TMP/${APP_NAME}_x86_64"

lipo -create \
  "$BUILD_TMP/${APP_NAME}_arm64" \
  "$BUILD_TMP/${APP_NAME}_x86_64" \
  -output "$BUILD_TMP/${APP_NAME}"

chmod 755 "$BUILD_TMP/${APP_NAME}"

echo "→ Running built-in self-test..."
"$BUILD_TMP/${APP_NAME}" --self-test

echo "→ Assembling ${DEST_APP}..."
STAGE_APP="$BUILD_TMP/${APP_NAME}.app"
cp -R "$SRC_APP" "$STAGE_APP"
cp "$BUILD_TMP/${APP_NAME}" "$STAGE_APP/Contents/MacOS/${APP_NAME}"
chmod 755 "$STAGE_APP/Contents/MacOS/${APP_NAME}"

echo "→ Ad-hoc signing & clearing quarantine attributes..."
xattr -cr "$STAGE_APP" 2>/dev/null || true
codesign --force --deep --sign - "$STAGE_APP"

if [[ -d "$DEST_APP" ]]; then
  rm -rf "$DEST_APP" 2>/dev/null || sudo rm -rf "$DEST_APP"
fi
cp -R "$STAGE_APP" "$DEST_APP" 2>/dev/null || sudo cp -R "$STAGE_APP" "$DEST_APP"

APP_SIZE="$(du -sh "$DEST_APP" | awk '{print $1}')"
echo ""
echo "✓ Installed ${APP_NAME} v${APP_VERSION} to ${DEST_APP} (${APP_SIZE})"
echo "→ Launching ${APP_NAME}..."
open "$DEST_APP"
