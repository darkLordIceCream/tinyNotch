#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-0.1.3}"
VERSION="${VERSION#v}"

echo "==> Running release verification for v$VERSION"
./scripts/verify.sh --release

APP_DIR="$ROOT_DIR/build/TinyNotch.app"
PLIST="$APP_DIR/Contents/Info.plist"
ICON_FILE="$ROOT_DIR/Sources/TinyNotchApp/Resources/AppIcon.icns"
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")"
if [[ "$PLIST_VERSION" != "$VERSION" ]]; then
  echo "ERROR: Info.plist version ($PLIST_VERSION) does not match requested version ($VERSION)" >&2
  exit 1
fi
test -f "$ICON_FILE"

RELEASE_DIR="$ROOT_DIR/build/release"
STAGING_DIR="$ROOT_DIR/build/dmg-staging"
MOUNT_DIR="$ROOT_DIR/build/dmg-mount"
RW_DMG="$ROOT_DIR/build/TinyNotch-rw.dmg"
rm -rf "$RELEASE_DIR" "$STAGING_DIR" "$MOUNT_DIR" "$RW_DMG"
mkdir -p "$RELEASE_DIR" "$STAGING_DIR" "$MOUNT_DIR"

cleanup() {
  if mount | grep -q "on $MOUNT_DIR "; then
    hdiutil detach "$MOUNT_DIR" -force -quiet || true
  fi
  rm -rf "$STAGING_DIR" "$MOUNT_DIR" "$RW_DMG"
}
trap cleanup EXIT

ZIP_NAME="TinyNotch-v${VERSION}-macos-arm64.zip"
DMG_NAME="TinyNotch-v${VERSION}-macos-arm64.dmg"

echo "==> Creating $ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$RELEASE_DIR/$ZIP_NAME"

echo "==> Creating $DMG_NAME (with custom Mochi volume icon)"
cp -R "$APP_DIR" "$STAGING_DIR/TinyNotch.app"
ln -s /Applications "$STAGING_DIR/Applications"
cp "$ICON_FILE" "$STAGING_DIR/.VolumeIcon.icns"

hdiutil create \
  -volname "TinyNotch" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDRW \
  "$RW_DMG" >/dev/null

hdiutil attach "$RW_DMG" -mountpoint "$MOUNT_DIR" -nobrowse -noverify -quiet
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a C "$MOUNT_DIR"
elif xcrun -f SetFile >/dev/null 2>&1; then
  xcrun SetFile -a C "$MOUNT_DIR"
fi
hdiutil detach "$MOUNT_DIR" -quiet

hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -ov \
  -o "$RELEASE_DIR/$DMG_NAME" >/dev/null

echo "==> Writing SHA256SUMS.txt"
(
  cd "$RELEASE_DIR"
  shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $RELEASE_DIR"
ls -lh "$RELEASE_DIR"
cat "$RELEASE_DIR/SHA256SUMS.txt"
