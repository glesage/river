#!/usr/bin/env bash
# Build the embedded Freenet node (freenet-core's crates/mobile), its Swift
# bindings and build/FreenetMobileFFI.xcframework.
#
#   scripts/build-core.sh               # iPhone and simulator
#   TARGETS=sim scripts/build-core.sh   # simulator only (or: device)
#
# The pinned Core revision is fetched into build/freenet-core. Set
# FREENET_CORE_DIR to build a checkout of your own instead.
set -euo pipefail
[ -z "${FREENET_CORE_DIR:-}" ] || FREENET_CORE_DIR="$(cd "$FREENET_CORE_DIR" && pwd)"
cd "$(dirname "$0")/.."

# crates/mobile is not in freenet/freenet-core yet, so this pins the fork that has it.
CORE_REPO=https://github.com/glesage/freenet-core.git
CORE_REV=8b064c2474ae923fbd7bfb43d100b81592ca46d3

case "${TARGETS:-all}" in
  all) targets=(aarch64-apple-ios aarch64-apple-ios-sim) ;;
  sim) targets=(aarch64-apple-ios-sim) ;;
  device) targets=(aarch64-apple-ios) ;;
  *) echo "TARGETS must be all, sim or device" >&2; exit 2 ;;
esac

out="$PWD/build"
mkdir -p "$out"
if [ -z "${FREENET_CORE_DIR:-}" ]; then
  FREENET_CORE_DIR="$out/freenet-core"
  [ -d "$FREENET_CORE_DIR/.git" ] || git init -q "$FREENET_CORE_DIR"
  if [ "$(git -C "$FREENET_CORE_DIR" rev-parse -q --verify HEAD || true)" != "$CORE_REV" ]; then
    git -C "$FREENET_CORE_DIR" fetch -q --depth=1 "$CORE_REPO" "$CORE_REV"
    git -C "$FREENET_CORE_DIR" checkout -q --detach "$CORE_REV"
  fi
fi

cd "$FREENET_CORE_DIR"
echo "Building freenet-mobile from $PWD at $(git rev-parse --short HEAD)"
export IPHONEOS_DEPLOYMENT_TARGET=16.0
target_dir="${CARGO_TARGET_DIR:-$PWD/target}"
# Core pins its own toolchain; the iOS targets go to that one.
rustup target add "${targets[@]}"

library_args=()
for target in "${targets[@]}"; do
  cargo build --locked --release -p freenet-mobile --lib --target "$target"
  library_args+=(-library "$target_dir/$target/release/libfreenet_mobile.a" -headers "$out/headers")
done

# UniFFI reads the bindings out of a library built for this Mac.
cargo build --locked --release -p freenet-mobile --lib
rm -rf "$out/bindings" "$out/headers" "$out/FreenetMobileFFI.xcframework"
mkdir -p "$out/bindings" "$out/headers"
cargo run -q --locked --release -p freenet-mobile --features bindgen-cli --bin uniffi-bindgen -- \
  generate --library "$target_dir/release/libfreenet_mobile.dylib" --language swift --out-dir "$out/bindings"
mv "$out/bindings/FreenetMobileFFI.h" "$out/headers/"
mv "$out/bindings/FreenetMobileFFI.modulemap" "$out/headers/module.modulemap"
xcodebuild -create-xcframework "${library_args[@]}" -output "$out/FreenetMobileFFI.xcframework"
