#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacVBox"
BUNDLE_ID="com.macvbox.vmmanager"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="$SCRIPT_DIR/${APP_NAME}.app"
INSTALL_APP="/Applications/${APP_NAME}.app"
USER_INSTALL_APP="$HOME/Applications/${APP_NAME}.app"

uninstall_app() {
    echo "╔══════════════════════════════════════════════════════╗"
    echo "║       MacVBox v2.0.0 — Complete Uninstaller          ║"
    echo "╚══════════════════════════════════════════════════════╝"
    echo ""
    echo "→ Stopping any running ${APP_NAME} instance..."
    osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
    pkill -x "$APP_NAME" 2>/dev/null || true
    sleep 0.5
    pkill -9 -x "$APP_NAME" 2>/dev/null || true

    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [ -x "$LSREG" ]; then
        "$LSREG" -u "$INSTALL_APP" >/dev/null 2>&1 || true
        "$LSREG" -u "$USER_INSTALL_APP" >/dev/null 2>&1 || true
    fi

    for target in "$INSTALL_APP" "$USER_INSTALL_APP"; do
        if [ -d "$target" ]; then
            echo "→ Removing $target..."
            rm -rf "$target" 2>/dev/null || sudo rm -rf "$target"
        fi
    done

    echo "→ Cleaning application support, caches, preferences, WebKit, logs & lockfiles..."
    rm -rf "$HOME/Library/Application Support/${APP_NAME}" \
           "$HOME/Library/Application Support/${BUNDLE_ID}" \
           "$HOME/Library/Caches/${BUNDLE_ID}" \
           "$HOME/Library/Caches/${APP_NAME}" \
           "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState" \
           "$HOME/Library/HTTPStorages/${BUNDLE_ID}" \
           "$HOME/Library/WebKit/${BUNDLE_ID}"
    rm -f  "$HOME/Library/Preferences/${BUNDLE_ID}.plist" \
           "$HOME/Library/Logs/${APP_NAME}.log" \
           "/tmp/${BUNDLE_ID}.lock" \
           "/tmp/macvbox_install_qemu.command"
    rm -f  "$HOME/Library/Application Support/CrashReporter/${APP_NAME}"*.plist 2>/dev/null || true
    defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
    rm -rf /tmp/macvbox_universal.* 2>/dev/null || true

    echo ""
    echo "✓ ${APP_NAME} has been completely uninstalled with zero leftover traces (your VM disks in ~/MacVBox VMs were preserved)."
    exit 0
}

if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" || "${1:-}" == "uninstall" ]]; then
    uninstall_app
fi

echo "╔══════════════════════════════════════════════════════╗"
echo "║     MacVBox v2.0.0 — Native macOS App Installer      ║"
echo "║   100% Pure Apple Swift + Virtualization.framework   ║"
echo "╚══════════════════════════════════════════════════════╝"
echo ""

if [ ! -d "$SRC_APP" ]; then
    echo "Error: ${SRC_APP} not found next to MacVBox.command."
    exit 1
fi

if ! command -v swiftc >/dev/null 2>&1; then
    echo "Error: Xcode Command Line Tools are required. Installing..."
    xcode-select --install || true
    exit 1
fi

echo "→ Stopping any running ${APP_NAME} instance..."
pkill -x "$APP_NAME" 2>/dev/null || true
sleep 0.5

SRC_DIR="$SRC_APP/Contents/Resources/Sources"
ENTITLEMENTS="$SRC_APP/Contents/Resources/MacVBox.entitlements"
SWIFT_FILES=(
    "$SRC_DIR/Models.swift"
    "$SRC_DIR/ModernUI.swift"
    "$SRC_DIR/Storage.swift"
    "$SRC_DIR/AppleVZBackend.swift"
    "$SRC_DIR/QEMUBackend.swift"
    "$SRC_DIR/VMManager.swift"
    "$SRC_DIR/Dialogs.swift"
    "$SRC_DIR/MainWindow.swift"
    "$SRC_DIR/MainWindowActions.swift"
    "$SRC_DIR/main.swift"
)

TMP_DIR="$(mktemp -d /tmp/macvbox_universal.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "→ Compiling pure native Swift Universal binary (arm64 + x86_64, macOS 14.0+)..."
xcrun swiftc -swift-version 5 -O -whole-module-optimization \
    -target arm64-apple-macos14.0 \
    -framework AppKit -framework Foundation -framework ImageIO -framework UniformTypeIdentifiers -framework Virtualization \
    "${SWIFT_FILES[@]}" -o "$TMP_DIR/${APP_NAME}_arm64"

xcrun swiftc -swift-version 5 -O -whole-module-optimization \
    -target x86_64-apple-macos14.0 \
    -framework AppKit -framework Foundation -framework ImageIO -framework UniformTypeIdentifiers -framework Virtualization \
    "${SWIFT_FILES[@]}" -o "$TMP_DIR/${APP_NAME}_x86_64"

lipo -create "$TMP_DIR/${APP_NAME}_arm64" "$TMP_DIR/${APP_NAME}_x86_64" -output "$TMP_DIR/${APP_NAME}"
chmod 755 "$TMP_DIR/${APP_NAME}"

echo "→ Running built-in native self-test..."
"$TMP_DIR/${APP_NAME}" --self-test

DEST_APP="$INSTALL_APP"
if [ ! -w "/Applications" ]; then
    mkdir -p "$HOME/Applications"
    DEST_APP="$USER_INSTALL_APP"
fi

echo "→ Installing ${APP_NAME}.app to ${DEST_APP}..."
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
cp "$TMP_DIR/${APP_NAME}" "$DEST_APP/Contents/MacOS/${APP_NAME}"
chmod 755 "$DEST_APP/Contents/MacOS/${APP_NAME}"

echo "→ Signing with Apple Virtualization entitlement & clearing quarantine..."
xattr -cr "$DEST_APP" 2>/dev/null || true
codesign --force --deep --entitlements "$ENTITLEMENTS" --sign - "$DEST_APP"

echo ""
echo "✓ ${APP_NAME} v2.0.0 installed successfully! Zero external dependencies required. Launching..."
open -a "$DEST_APP"
