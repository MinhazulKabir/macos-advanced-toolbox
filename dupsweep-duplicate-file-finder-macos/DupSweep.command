#!/usr/bin/env bash
set -euo pipefail

APP_NAME="DupSweep"
BUNDLE_ID="com.dupsweep.mac"
VERSION="2.1.0"
INSTALL_PATH="/Applications/${APP_NAME}.app"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_APP="${SCRIPT_DIR}/${APP_NAME}.app"
SRC_DIR="${SRC_APP}/Contents/Resources/Sources"

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

print_header() {
    echo ""
    echo -e "${BLUE}${BOLD}╔══════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}${BOLD}║     DupSweep v${VERSION} — Native macOS App Installer     ║${NC}"
    echo -e "${BLUE}${BOLD}╚══════════════════════════════════════════════════════╝${NC}"
    echo ""
}

uninstall_app() {
    print_header
    echo -e "${YELLOW}Uninstalling ${APP_NAME} (zero-trace cleanup)...${NC}"

    # Stop any running instance
    osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
    sleep 0.5
    pkill -x "${APP_NAME}" >/dev/null 2>&1 || true
    pkill -x "${APP_NAME}Bin" >/dev/null 2>&1 || true
    sleep 0.2
    pkill -9 -x "${APP_NAME}" >/dev/null 2>&1 || true

    # Unregister from LaunchServices
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [[ -x "${LSREG}" ]]; then
        "${LSREG}" -u "${INSTALL_PATH}" >/dev/null 2>&1 || true
        "${LSREG}" -u "$HOME/Applications/${APP_NAME}.app" >/dev/null 2>&1 || true
    fi

    # Remove app bundle
    for target in "${INSTALL_PATH}" "$HOME/Applications/${APP_NAME}.app"; do
        if [[ -d "${target}" ]]; then
            rm -rf "${target}" 2>/dev/null || sudo rm -rf "${target}"
            echo -e "  ${GREEN}✓${NC} Removed ${target}"
        fi
    done

    # Remove optional CLI symlink
    if [[ -L "/usr/local/bin/dupsweep" || -f "/usr/local/bin/dupsweep" ]]; then
        rm -f "/usr/local/bin/dupsweep" 2>/dev/null || sudo rm -f "/usr/local/bin/dupsweep" || true
        echo -e "  ${GREEN}✓${NC} Removed /usr/local/bin/dupsweep"
    fi

    # Remove all user data, caches, preferences, logs, saved state & lock files
    rm -rf "$HOME/Library/Application Support/${APP_NAME}" \
           "$HOME/Library/Application Support/${BUNDLE_ID}" \
           "$HOME/Library/Caches/${APP_NAME}" \
           "$HOME/Library/Caches/${BUNDLE_ID}" \
           "$HOME/Library/Saved Application State/${BUNDLE_ID}.savedState" \
           "$HOME/Library/HTTPStorages/${BUNDLE_ID}" \
           "$HOME/Library/WebKit/${BUNDLE_ID}"
    rm -f  "$HOME/Library/Preferences/${BUNDLE_ID}.plist" \
           "$HOME/Library/Logs/${APP_NAME}.log" \
           "/tmp/dupsweep.lock"
    rm -f  "$HOME/Library/Application Support/CrashReporter/${APP_NAME}"*.plist 2>/dev/null || true
    defaults delete "${BUNDLE_ID}" >/dev/null 2>&1 || true
    rm -rf /tmp/dupsweep_build.* 2>/dev/null || true

    echo -e "  ${GREEN}✓${NC} Cleaned LaunchServices, Application Support, Caches, Preferences, WebKit, logs & lock files"
    echo ""
    echo -e "${GREEN}${BOLD}✅ ${APP_NAME} has been completely uninstalled!${NC}"
    echo ""
}

install_app() {
    print_header

    if [[ ! -d "${SRC_DIR}" ]]; then
        echo -e "${RED}Error: ${APP_NAME}.app/Contents/Resources/Sources not found next to this script.${NC}"
        exit 1
    fi

    if ! command -v swiftc >/dev/null 2>&1; then
        echo -e "${YELLOW}Apple Command Line Tools (swiftc) not found. Launching installer...${NC}"
        xcode-select --install || true
        echo -e "${RED}Please finish installing Command Line Tools, then re-run DupSweep.command.${NC}"
        exit 1
    fi

    echo -e "${BLUE}→${NC} Stopping any running ${APP_NAME} instance..."
    osascript -e "tell application \"${APP_NAME}\" to quit" >/dev/null 2>&1 || true
    sleep 0.4
    pkill -x "${APP_NAME}" >/dev/null 2>&1 || true
    pkill -x "${APP_NAME}Bin" >/dev/null 2>&1 || true

    BUILD_TMP="$(mktemp -d /tmp/dupsweep_build.XXXXXX)"
    trap 'rm -rf "$BUILD_TMP"' EXIT

    SWIFT_FILES=("${SRC_DIR}"/*.swift)
    FRAMEWORKS=(-framework AppKit -framework ImageIO -framework UniformTypeIdentifiers -framework PDFKit -framework QuickLookUI)

    echo -e "${BLUE}→${NC} Compiling native Swift Universal binary (arm64 + x86_64, macOS 14.0+)..."
    ARM_BIN="${BUILD_TMP}/${APP_NAME}_arm64"
    X64_BIN="${BUILD_TMP}/${APP_NAME}_x86_64"
    FINAL_BIN="${BUILD_TMP}/${APP_NAME}"

    ARM_OK=0
    X64_OK=0

    if swiftc -O -whole-module-optimization -target arm64-apple-macos14.0 "${FRAMEWORKS[@]}" "${SWIFT_FILES[@]}" -o "${ARM_BIN}" 2>"${BUILD_TMP}/arm.err"; then
        ARM_OK=1
    fi
    if swiftc -O -whole-module-optimization -target x86_64-apple-macos14.0 "${FRAMEWORKS[@]}" "${SWIFT_FILES[@]}" -o "${X64_BIN}" 2>"${BUILD_TMP}/x64.err"; then
        X64_OK=1
    fi

    if [[ $ARM_OK -eq 1 && $X64_OK -eq 1 ]]; then
        lipo -create -output "${FINAL_BIN}" "${ARM_BIN}" "${X64_BIN}"
        echo -e "  ${GREEN}✓${NC} Built Universal binary (Apple Silicon + Intel)"
    elif [[ $ARM_OK -eq 1 ]]; then
        cp "${ARM_BIN}" "${FINAL_BIN}"
        echo -e "  ${GREEN}✓${NC} Built Apple Silicon (arm64) native binary"
    elif [[ $X64_OK -eq 1 ]]; then
        cp "${X64_BIN}" "${FINAL_BIN}"
        echo -e "  ${GREEN}✓${NC} Built Intel (x86_64) native binary"
    else
        echo -e "${RED}Compilation failed:${NC}"
        cat "${BUILD_TMP}/arm.err" "${BUILD_TMP}/x64.err" 2>/dev/null || true
        exit 1
    fi

    chmod +x "${FINAL_BIN}"

    echo -e "${BLUE}→${NC} Installing to ${INSTALL_PATH}..."
    STAGE_APP="${BUILD_TMP}/${APP_NAME}.app"
    ditto "${SRC_APP}" "${STAGE_APP}"
    cp -f "${FINAL_BIN}" "${STAGE_APP}/Contents/MacOS/${APP_NAME}"
    chmod +x "${STAGE_APP}/Contents/MacOS/${APP_NAME}"

    # Clear quarantine and ad-hoc sign for smooth macOS Gatekeeper launch
    xattr -cr "${STAGE_APP}" >/dev/null 2>&1 || true
    codesign --force --deep --sign - "${STAGE_APP}" >/dev/null 2>&1 || true

    if [[ -d "${INSTALL_PATH}" ]]; then
        rm -rf "${INSTALL_PATH}" 2>/dev/null || sudo rm -rf "${INSTALL_PATH}"
    fi
    mv "${STAGE_APP}" "${INSTALL_PATH}" 2>/dev/null || sudo mv "${STAGE_APP}" "${INSTALL_PATH}"
    xattr -cr "${INSTALL_PATH}" >/dev/null 2>&1 || true

    # Best-effort CLI symlink
    if [[ -d "/usr/local/bin" && -w "/usr/local/bin" ]]; then
        ln -sf "${INSTALL_PATH}/Contents/MacOS/${APP_NAME}" "/usr/local/bin/dupsweep"
        echo -e "  ${GREEN}✓${NC} Linked CLI command: dupsweep"
    fi

    # Refresh LaunchServices registration
    LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    if [[ -x "${LSREG}" ]]; then
        "${LSREG}" -f "${INSTALL_PATH}" >/dev/null 2>&1 || true
    fi

    echo ""
    echo -e "${GREEN}${BOLD}✅ ${APP_NAME} v${VERSION} installed successfully!${NC}"
    echo -e "   App location: ${INSTALL_PATH}"
    echo -e "   Uninstall anytime: ./DupSweep.command --uninstall"
    echo ""
    echo -e "${BLUE}→${NC} Launching ${APP_NAME}..."
    open "${INSTALL_PATH}"
}

case "${1:-}" in
    --uninstall|-u|uninstall)
        uninstall_app
        ;;
    *)
        install_app
        ;;
esac
