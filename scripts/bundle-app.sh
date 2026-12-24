#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG="debug"
if [[ "${1:-}" == "--release" ]]; then
  CONFIG="release"
fi

APP_DIR="$ROOT_DIR/build/TinyNotch.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if swift package dump-package >/dev/null 2>&1; then
  echo "==> Building TinyNotchApp via SwiftPM ($CONFIG)"
  swift build -c "$CONFIG" --product TinyNotchApp
  BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
  EXECUTABLE="$BIN_DIR/TinyNotchApp"
  RESOURCE_BUNDLE="$BIN_DIR/TinyNotch_TinyNotchApp.bundle"

  cp "$EXECUTABLE" "$MACOS_DIR/TinyNotchApp"
  chmod +x "$MACOS_DIR/TinyNotchApp"

  if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$RESOURCES_DIR/"
  else
    echo "ERROR: Missing resource bundle at $RESOURCE_BUNDLE" >&2
    exit 1
  fi
else
  echo "==> SwiftPM manifest load unavailable (stale CLT PackageDescription private interface); building with swiftc ($CONFIG)"
  SDK="$(xcrun --show-sdk-path)"
  BUILD_DIR="$ROOT_DIR/.build/clt"
  rm -rf "$BUILD_DIR"
  mkdir -p "$BUILD_DIR"

  if [[ "$CONFIG" == "release" ]]; then
    OPT_FLAGS=(-O)
    TEST_FLAGS=()
  else
    OPT_FLAGS=(-Onone -g)
    TEST_FLAGS=(-enable-testing)
  fi

  CORE_SOURCES=()
  while IFS= read -r line; do CORE_SOURCES+=("$line"); done < <(find Sources/TinyNotchCore -name '*.swift' | sort)
  APP_SOURCES=()
  while IFS= read -r line; do APP_SOURCES+=("$line"); done < <(find Sources/TinyNotchApp -name '*.swift' | sort)

  echo "==> Compiling TinyNotchCore"
  swiftc -swift-version 6 -target arm64-apple-macosx14.0 -sdk "$SDK" \
    "${OPT_FLAGS[@]}" ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"} -parse-as-library -whole-module-optimization \
    -module-name TinyNotchCore \
    -emit-module -emit-module-path "$BUILD_DIR/TinyNotchCore.swiftmodule" \
    -emit-object -o "$BUILD_DIR/TinyNotchCore.o" \
    "${CORE_SOURCES[@]}"
  ar rcs "$BUILD_DIR/libTinyNotchCore.a" "$BUILD_DIR/TinyNotchCore.o"

  echo "==> Compiling TinyNotchApp"
  swiftc -swift-version 6 -target arm64-apple-macosx14.0 -sdk "$SDK" \
    "${OPT_FLAGS[@]}" -parse-as-library \
    -I "$BUILD_DIR" -L "$BUILD_DIR" -lTinyNotchCore \
    -framework Foundation -framework AppKit -framework CoreGraphics -framework ImageIO -framework QuartzCore -framework ServiceManagement \
    -o "$BUILD_DIR/TinyNotchApp" \
    "${APP_SOURCES[@]}"

  cp "$BUILD_DIR/TinyNotchApp" "$MACOS_DIR/TinyNotchApp"
  chmod +x "$MACOS_DIR/TinyNotchApp"

  BUNDLE_DIR="$RESOURCES_DIR/TinyNotch_TinyNotchApp.bundle"
  mkdir -p "$BUNDLE_DIR"
  cp -R "Sources/TinyNotchApp/Resources/Skins" "$BUNDLE_DIR/"
fi

ICON_FILE="$ROOT_DIR/Sources/TinyNotchApp/Resources/AppIcon.icns"
if [[ -f "$ICON_FILE" ]]; then
  cp "$ICON_FILE" "$RESOURCES_DIR/AppIcon.icns"
else
  echo "ERROR: Missing app icon at $ICON_FILE" >&2
  exit 1
fi

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>TinyNotchApp</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.tinynotch.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>TinyNotch</string>
  <key>CFBundleDisplayName</key>
  <string>TinyNotch</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.3</string>
  <key>CFBundleVersion</key>
  <string>4</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing $APP_DIR"
codesign --force --deep --sign - "$APP_DIR"
echo "==> Bundled $APP_DIR"
