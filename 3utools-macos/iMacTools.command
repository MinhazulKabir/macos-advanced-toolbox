#!/bin/bash
set -euo pipefail

APP_NAME="iMacTools"
BUNDLE_ID="com.imactools.idevicemanager"
VERSION="3.4.0"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/${APP_NAME}.app"
DEST_APP="/Applications/${APP_NAME}.app"
SRC_DIR="$SRC_APP/Contents/Resources/Sources"
LOCK_FILE="/tmp/${BUNDLE_ID}.lock"

stop_running() {
    echo "→ Stopping any running ${APP_NAME} instance..."
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    sleep 0.3
    pkill -9 -x "$APP_NAME" >/dev/null 2>&1 || true
    pkill -9 -f "${APP_NAME}.app/Contents/MacOS/${APP_NAME}" >/dev/null 2>&1 || true
    rm -f "$LOCK_FILE"
    sleep 0.3
}

uninstall_app() {
    echo "╔══════════════════════════════════════════════════════╗"
    echo "║       ${APP_NAME} v${VERSION} — Complete Uninstaller        ║"
    echo "╚══════════════════════════════════════════════════════╝"
    echo ""
    stop_running
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [ -x "$LSREG" ]; then
        "$LSREG" -u "$DEST_APP" >/dev/null 2>&1 || true
        "$LSREG" -u "$HOME/Applications/${APP_NAME}.app" >/dev/null 2>&1 || true
    fi
    echo "→ Removing ${APP_NAME}.app..."
    rm -rf "$DEST_APP" "$HOME/Applications/${APP_NAME}.app"
    echo "→ Cleaning application support, caches, preferences, logs, saved state & lockfiles..."
    rm -rf "$HOME/Library/Application Support/${APP_NAME}" \
           "$HOME/Library/Application Support/${BUNDLE_ID}" \
           "$HOME/Library/Caches/${BUNDLE_ID}" \
           "$HOME/Library/Caches/${APP_NAME}" \
           "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState" \
           "$HOME/Library/HTTPStorages/${BUNDLE_ID}" \
           "$HOME/Library/WebKit/${BUNDLE_ID}"
    rm -f  "$HOME/Library/Preferences/${BUNDLE_ID}.plist" \
           "$HOME/Library/Logs/${APP_NAME}.log" \
           "$LOCK_FILE"
    rm -f  "$HOME/Library/Application Support/CrashReporter/${APP_NAME}"*.plist 2>/dev/null || true
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
    rm -rf "${TMPDIR:-/tmp}"/imactools_devicectl_*.json \
           "${TMPDIR:-/tmp}"/imactools_details_*.json \
           "${TMPDIR:-/tmp}"/imactools_apps_*.json \
           /tmp/imactools_build.* 2>/dev/null || true
    echo ""
    echo "✓ ${APP_NAME} has been completely uninstalled with zero leftover traces."
    echo "  (Your exported files in ~/iMacTools Exports and backups in ~/iMacTools Backups were preserved.)"
    exit 0
}

if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    uninstall_app
fi

echo "╔══════════════════════════════════════════════════════╗"
echo "║    ${APP_NAME} v${VERSION} — Native macOS App Installer       ║"
echo "║   100% Pure Apple Swift + AppKit + ImageIO + Security║"
echo "╚══════════════════════════════════════════════════════╝"
echo ""

if ! command -v swiftc >/dev/null 2>&1; then
    echo "✗ Apple Command Line Tools (swiftc) not found."
    echo "  Install them once with: xcode-select --install"
    exit 1
fi

stop_running

BUILD_DIR="$(mktemp -d /tmp/imactools_build.XXXXXX)"
trap 'rm -rf "$BUILD_DIR"' EXIT

SWIFT_FILES=(
    "$SRC_DIR/Models.swift"
    "$SRC_DIR/ModernUI.swift"
    "$SRC_DIR/Storage.swift"
    "$SRC_DIR/DeviceBridge.swift"
    "$SRC_DIR/MainWindow.swift"
    "$SRC_DIR/MainWindowActions.swift"
    "$SRC_DIR/main.swift"
)
FRAMEWORKS=(-framework AppKit -framework Foundation -framework ImageIO -framework Security -framework UniformTypeIdentifiers)

echo "→ Compiling pure native Swift Universal binary (arm64 + x86_64, macOS 14.0+)..."
if swiftc -O -suppress-warnings -target arm64-apple-macos14.0 "${SWIFT_FILES[@]}" "${FRAMEWORKS[@]}" -o "$BUILD_DIR/${APP_NAME}_arm64" 2>/dev/null \
   && swiftc -O -suppress-warnings -target x86_64-apple-macos14.0 "${SWIFT_FILES[@]}" "${FRAMEWORKS[@]}" -o "$BUILD_DIR/${APP_NAME}_x86_64" 2>/dev/null; then
    lipo -create "$BUILD_DIR/${APP_NAME}_arm64" "$BUILD_DIR/${APP_NAME}_x86_64" -output "$BUILD_DIR/${APP_NAME}"
    echo "✓ Built Universal binary (arm64 + x86_64)."
else
    HOST_ARCH="$(uname -m)"
    echo "→ Compiling native ${HOST_ARCH} binary..."
    swiftc -O -suppress-warnings -target "${HOST_ARCH}-apple-macos14.0" "${SWIFT_FILES[@]}" "${FRAMEWORKS[@]}" -o "$BUILD_DIR/${APP_NAME}"
    echo "✓ Built native ${HOST_ARCH} binary."
fi

echo "→ Installing ${APP_NAME}.app to /Applications..."
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
cp -f "$BUILD_DIR/${APP_NAME}" "$DEST_APP/Contents/MacOS/${APP_NAME}"
chmod 755 "$DEST_APP/Contents/MacOS/${APP_NAME}"

echo "→ Clearing extended attributes & applying ad-hoc macOS code signature..."
xattr -cr "$DEST_APP" >/dev/null 2>&1 || true
codesign --force --sign - "$DEST_APP"

echo "→ Running self-test..."
"$DEST_APP/Contents/MacOS/${APP_NAME}" --self-test

echo "→ Launching ${APP_NAME}..."
open "$DEST_APP" || true
sleep 1.0
if ! pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    echo "→ Starting ${APP_NAME} directly..."
    nohup "$DEST_APP/Contents/MacOS/${APP_NAME}" >/dev/null 2>&1 &
    sleep 0.8
fi

echo ""
echo "✓ ${APP_NAME} v${VERSION} installed and launched successfully!"
