#!/usr/bin/env bash
# Builds "Copy as Markdown.app" straight from the Swift package. No Xcode project involved.
#
# Environment overrides:
#   CONFIGURATION=debug      build configuration (default release)
#   ARCH_FLAGS="--arch arm64" architectures (default universal: arm64 + x86_64)
#   SIGN_IDENTITY="Developer ID Application: …"  codesign identity (default "-", ad-hoc)
#   BUILD_NUMBER=42          CFBundleVersion (default: commit count)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
CONFIGURATION="${CONFIGURATION:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
read -r -a ARCH_FLAGS <<< "${ARCH_FLAGS:---arch arm64 --arch x86_64}"
APP_NAME="Copy as Markdown"
APP="build/$APP_NAME.app"

echo "▸ swift build ($CONFIGURATION ${ARCH_FLAGS[*]})"
swift build -c "$CONFIGURATION" "${ARCH_FLAGS[@]}" --product CopyAsMarkdown
BIN_DIR="$(swift build -c "$CONFIGURATION" "${ARCH_FLAGS[@]}" --product CopyAsMarkdown --show-bin-path)"

echo "▸ assembling $APP (version $VERSION, build $BUILD_NUMBER)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/CopyAsMarkdown" "$APP/Contents/MacOS/CopyAsMarkdown"
sed -e "s/@VERSION@/$VERSION/g" -e "s/@BUILD@/$BUILD_NUMBER/g" Packaging/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# SwiftPM resource bundles (KeyboardShortcuts ships localized strings) are looked up
# through Bundle.main, so they go inside the app bundle.
for bundle in "$BIN_DIR"/*.bundle; do
  [ -d "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done
[ -f Packaging/AppIcon.icns ] && cp Packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Localized Services menu titles (ServicesMenu.strings) per language.
for lproj in Packaging/*.lproj; do
  [ -d "$lproj" ] && cp -R "$lproj" "$APP/Contents/Resources/"
done

echo "▸ codesign ($SIGN_IDENTITY)"
if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --deep --sign - "$APP"
else
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --deep --strict "$APP"
echo "✓ $APP"
