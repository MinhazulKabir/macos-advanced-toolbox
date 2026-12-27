#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
fail() { printf 'SiteMirror: %s\n' "$*" >&2; exit 1; }
[[ "$(uname -s)" == Darwin ]] || fail 'Please use a Mac with macOS 14 or later.'
os="$(sw_vers -productVersion)"
[[ "${os%%.*}" -ge 14 ]] || fail 'macOS Sonoma 14 or later is required.'
xcrun --sdk macosx --find swiftc >/dev/null 2>&1 || fail 'Run xcode-select --install and retry after installation.'
sdk="$(xcrun --sdk macosx --show-sdk-path)"
arch="$(uname -m)"
case "$arch" in arm64|x86_64) ;; *) fail "Unsupported architecture $arch" ;; esac
src="$PWD/SiteMirror.app/Contents"
res="$src/Resources"
plutil -lint "$src/Info.plist"
for file in AppIcon.icns SiteMirror.swift MirrorEngine.swift ArchiveDelete.swift ArchiveFiles.c ArchiveFiles.h Archive.js; do
  [[ -s "$res/$file" ]] || fail "Missing $file. Extract the entire ZIP."
done
base="$HOME/Applications"
mkdir -p "$base"
dest="$base/SiteMirror.app"
stage="$(mktemp -d "$base/.SiteMirror.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
app="$stage/SiteMirror.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$src/Info.plist" "$app/Contents/"
cp "$res/AppIcon.icns" "$res/Archive.js" "$app/Contents/Resources/"
printf 'Compiling SiteMirror Pro 3.3 for %s…\n' "$arch"
xcrun --sdk macosx clang -std=c11 -Os -isysroot "$sdk" -target "$arch-apple-macosx14.0" -c "$res/ArchiveFiles.c" -o "$stage/ArchiveFiles.o"
xcrun --sdk macosx swiftc -import-objc-header "$res/ArchiveFiles.h" -swift-version 5 -parse-as-library -Osize -whole-module-optimization \
  -sdk "$sdk" -target "$arch-apple-macosx14.0" -Xlinker -dead_strip \
  -framework AppKit -framework WebKit -framework Foundation -framework CryptoKit \
  "$res/SiteMirror.swift" "$res/MirrorEngine.swift" "$res/ArchiveDelete.swift" "$stage/ArchiveFiles.o" -o "$app/Contents/MacOS/SiteMirror"
chmod 755 "$app/Contents/MacOS/SiteMirror"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--check" ]]; then
  xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -sdk "$sdk" -target "$arch-apple-macosx14.0" -import-objc-header "$res/ArchiveFiles.h" "$res/ArchiveDelete.swift" "$res/DeletionTests.swift" "$stage/ArchiveFiles.o" -o "$stage/DeletionTests"
  "$stage/DeletionTests"
  echo 'Local compile, deletion tests and signature check passed. No app installed.' 
  exit 0
fi
backup=""
if [[ -e "$dest" || -L "$dest" ]]; then
  [[ ! -L "$dest" && -d "$dest" ]] || fail "Unexpected destination $dest"
  old="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dest/Contents/Info.plist")"
  [[ "$old" == com.sitemirror.pro ]] || fail "Another app has this name. No changes made."
  backup="$(mktemp -d "$base/SiteMirror-Backup.XXXXXXXX")"
  mv "$dest" "$backup/"
  echo "Previous version saved in $backup"
fi
if ! mv "$app" "$dest"; then
  if [[ -n "$backup" ]]; then mv "$backup/SiteMirror.app" "$dest"; fi
  fail 'Installation failed.'
fi
echo "Installed in $dest"
open "$dest" || echo "Open the installed application from Finder."
