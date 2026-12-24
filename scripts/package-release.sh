#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-0.1.0}"
VERSION="${VERSION#v}"

echo "==> Running release verification for v$VERSION"
./scripts/verify.sh --release

APP_DIR="$ROOT_DIR/build/TinyNotch.app"
PLIST="$APP_DIR/Contents/Info.plist"
PLIST_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")"
if [[ "$PLIST_VERSION" != "$VERSION" ]]; then
  echo "ERROR: Info.plist version ($PLIST_VERSION) does not match requested version ($VERSION)" >&2
  exit 1
fi

RELEASE_DIR="$ROOT_DIR/build/release"
STAGING_DIR="$ROOT_DIR/build/dmg-staging"
rm -rf "$RELEASE_DIR" "$STAGING_DIR"
mkdir -p "$RELEASE_DIR" "$STAGING_DIR"

ZIP_NAME="TinyNotch-v${VERSION}-macos-arm64.zip"
DMG_NAME="TinyNotch-v${VERSION}-macos-arm64.dmg"

echo "==> Creating $ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$RELEASE_DIR/$ZIP_NAME"

echo "==> Creating $DMG_NAME"
cp -R "$APP_DIR" "$STAGING_DIR/TinyNotch.app"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create \
  -volname "TinyNotch" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$RELEASE_DIR/$DMG_NAME" >/dev/null
rm -rf "$STAGING_DIR"

echo "==> Writing SHA256SUMS.txt"
(
  cd "$RELEASE_DIR"
  shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $RELEASE_DIR"
ls -lh "$RELEASE_DIR"
cat "$RELEASE_DIR/SHA256SUMS.txt"
