#!/usr/bin/env bash
# Build the Rust FFI library for iOS and package it as an XCFramework that the
# CocoaPods podspec in mobile/app/ios/RustFFI links into Runner.
#
# macOS only: the iOS targets need Apple's SDK and linker, so this cannot run on
# Windows. CI (.github/workflows/mobile.yml) is the verification path.
#
# Usage: ./build-ios.sh [--debug]
set -euo pipefail

PROFILE="release"
if [[ "${1:-}" == "--debug" ]]; then
  PROFILE="debug"
fi

FFI_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$FFI_DIR/../app/ios/RustFFI"
TARGETS=(aarch64-apple-ios aarch64-apple-ios-sim)

for target in "${TARGETS[@]}"; do
  rustup target add "$target"
done

cd "$FFI_DIR"
for target in "${TARGETS[@]}"; do
  echo "==> Building $target ($PROFILE)"
  if [[ "$PROFILE" == "release" ]]; then
    cargo build --locked --release --target "$target"
  else
    cargo build --locked --target "$target"
  fi
done

FRAMEWORK="$OUT_DIR/ytm_mobile_ffi.xcframework"
rm -rf "$FRAMEWORK"
mkdir -p "$OUT_DIR"

ARGS=()
for target in "${TARGETS[@]}"; do
  ARGS+=(-library "target/$target/$PROFILE/libytm_mobile_ffi.a" -headers "include")
done

echo "==> Creating $FRAMEWORK"
xcodebuild -create-xcframework "${ARGS[@]}" -output "$FRAMEWORK"

echo "Done. Run 'flutter build ios' from mobile/app (CocoaPods links the XCFramework)."
