#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG="${1:-}"

if swift package dump-package >/dev/null 2>&1; then
  echo "==> Running Swift Testing suite via SwiftPM"
  swift test --disable-xctest --enable-swift-testing

  echo "==> Bundling TinyNotch.app"
  ./scripts/bundle-app.sh "$CONFIG"
else
  echo "==> Bundling TinyNotch.app (also compiles TinyNotchCore for tests)"
  ./scripts/bundle-app.sh "$CONFIG"

  echo "==> Running Swift Testing suite via swiftc + swiftpm-testing-helper"
  SDK="$(xcrun --show-sdk-path)"
  BUILD_DIR="$ROOT_DIR/.build/clt"
  CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
  CLT_USR_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
  TESTING_PLUGIN="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
  TESTING_HELPER="/Library/Developer/CommandLineTools/usr/libexec/swift/pm/swiftpm-testing-helper"

  TEST_SOURCES=()
  while IFS= read -r line; do TEST_SOURCES+=("$line"); done < <(find Tests/TinyNotchCoreTests -name '*.swift' | sort)

  swiftc -swift-version 6 -target arm64-apple-macosx14.0 -sdk "$SDK" \
    -Onone -g -parse-as-library -emit-library \
    -module-name TinyNotchCoreTests \
    -I "$BUILD_DIR" -L "$BUILD_DIR" -lTinyNotchCore \
    -I "$CLT_FRAMEWORKS" -F "$CLT_FRAMEWORKS" \
    -plugin-path "$TESTING_PLUGIN" \
    -framework Testing \
    -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_USR_LIB" \
    -o "$BUILD_DIR/libTinyNotchCoreTests.dylib" \
    "${TEST_SOURCES[@]}"

  "$TESTING_HELPER" --test-bundle-path "$BUILD_DIR/libTinyNotchCoreTests.dylib"
fi

APP_DIR="$ROOT_DIR/build/TinyNotch.app"
PLIST="$APP_DIR/Contents/Info.plist"
RESOURCE_BUNDLE="$APP_DIR/Contents/Resources/TinyNotch_TinyNotchApp.bundle"
BIN="$APP_DIR/Contents/MacOS/TinyNotchApp"

echo "==> Verifying app bundle structure"
test -x "$BIN"
test -f "$PLIST"
test -d "$RESOURCE_BUNDLE"
grep -q "<key>LSUIElement</key>" "$PLIST"
grep -A1 "<key>LSUIElement</key>" "$PLIST" | grep -q "<true/>"

echo "==> Running bundled --self-check"
CHECK_OUT="$("$BIN" --self-check)"
echo "$CHECK_OUT"

python3 -c '
import json, sys
data = json.loads(sys.argv[1])
assert data.get("ok") is True, f"self-check ok != true: {data}"
print("==> self-check JSON valid")
' "$CHECK_OUT"

echo "==> verify.sh PASSED"
