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
  echo "==> Bundling TinyNotch.app"
  ./scripts/bundle-app.sh "$CONFIG"

  echo "==> Running Swift Testing suite via swiftc"
  SDK="$(xcrun --show-sdk-path)"
  TEST_BUILD_DIR="$ROOT_DIR/.build/clt-test"
  rm -rf "$TEST_BUILD_DIR"
  mkdir -p "$TEST_BUILD_DIR"
  CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
  CLT_USR_LIB="/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
  TESTING_PLUGIN="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"

  CORE_SOURCES=()
  while IFS= read -r line; do CORE_SOURCES+=("$line"); done < <(find Sources/TinyNotchCore -name '*.swift' | sort)

  # Always compile a dedicated testable TinyNotchCore so --release app stays free of -enable-testing.
  swiftc -swift-version 6 -target arm64-apple-macosx14.0 -sdk "$SDK" \
    -Onone -g -enable-testing -parse-as-library -whole-module-optimization \
    -module-name TinyNotchCore \
    -emit-module -emit-module-path "$TEST_BUILD_DIR/TinyNotchCore.swiftmodule" \
    -emit-object -o "$TEST_BUILD_DIR/TinyNotchCore.o" \
    "${CORE_SOURCES[@]}"
  ar rcs "$TEST_BUILD_DIR/libTinyNotchCore.a" "$TEST_BUILD_DIR/TinyNotchCore.o"

  cat > "$TEST_BUILD_DIR/TinyNotchTestRunner.swift" <<'SWIFT'
import Testing

@main
struct TinyNotchTestRunner {
    static func main() async {
        await Testing.__swiftPMEntryPoint() as Never
    }
}
SWIFT

  TEST_SOURCES=()
  while IFS= read -r line; do TEST_SOURCES+=("$line"); done < <(find Tests/TinyNotchCoreTests -name '*.swift' | sort)

  swiftc -swift-version 6 -target arm64-apple-macosx14.0 -sdk "$SDK" \
    -Onone -g -parse-as-library \
    -module-name TinyNotchCoreTests \
    -I "$TEST_BUILD_DIR" -L "$TEST_BUILD_DIR" -lTinyNotchCore \
    -I "$CLT_FRAMEWORKS" -F "$CLT_FRAMEWORKS" \
    -plugin-path "$TESTING_PLUGIN" \
    -framework Testing \
    -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$CLT_USR_LIB" \
    -o "$TEST_BUILD_DIR/TinyNotchCoreTestsRunner" \
    "$TEST_BUILD_DIR/TinyNotchTestRunner.swift" \
    "${TEST_SOURCES[@]}"

  "$TEST_BUILD_DIR/TinyNotchCoreTestsRunner"
fi

APP_DIR="$ROOT_DIR/build/TinyNotch.app"
PLIST="$APP_DIR/Contents/Info.plist"
RESOURCE_BUNDLE="$APP_DIR/Contents/Resources/TinyNotch_TinyNotchApp.bundle"
BIN="$APP_DIR/Contents/MacOS/TinyNotchApp"

echo "==> Verifying app bundle structure"
test -x "$BIN"
test -f "$PLIST"
test -d "$RESOURCE_BUNDLE"
test -f "$APP_DIR/Contents/Resources/AppIcon.icns"
grep -q "<key>CFBundleIconFile</key>" "$PLIST"
grep -q "<key>LSUIElement</key>" "$PLIST"
grep -A1 "<key>LSUIElement</key>" "$PLIST" | grep -q "<true/>"

echo "==> Running bundled --self-check"
CHECK_OUT="$("$BIN" --self-check)"
echo "$CHECK_OUT"

python3 -c '
import json, sys
data = json.loads(sys.argv[1])
assert data.get("ok") is True, f"self-check ok != true: {data}"
screens = data.get("screens") or []
if screens:
    assert data.get("placement") is not None, f"expected non-null placement when screens exist: {data}"
skin = data.get("skin") or {}
assert skin.get("id") == "mochi", f"expected mochi skin: {data}"
assert skin.get("frameCount") == 19, f"expected 19 frames: {data}"
skin_map = {s.get("id"): s for s in (data.get("availableSkins") or [])}
expected = {"mochi", "kuro", "shiba", "neko", "pudding"}
assert expected.issubset(skin_map.keys()), f"expected {expected} skins, got {set(skin_map.keys())}"
for sid in ("mochi", "kuro", "shiba"):
    assert skin_map[sid].get("rendering") == "pixel", f"expected {sid} rendering == pixel: {skin_map[sid]}"
    assert skin_map[sid].get("liveStyle") is None, f"expected {sid} liveStyle == None: {skin_map[sid]}"
    assert skin_map[sid].get("frameCount") == 19, f"expected {sid} frameCount == 19: {skin_map[sid]}"
for sid in ("neko", "pudding"):
    assert skin_map[sid].get("rendering") == "smooth", f"expected {sid} rendering == smooth: {skin_map[sid]}"
    assert skin_map[sid].get("liveStyle") == sid, f"expected {sid} liveStyle == {sid}: {skin_map[sid]}"
    assert skin_map[sid].get("frameCount") == 19, f"expected {sid} frameCount == 19: {skin_map[sid]}"
print("==> self-check JSON valid")
' "$CHECK_OUT"

echo "==> verify.sh PASSED"
