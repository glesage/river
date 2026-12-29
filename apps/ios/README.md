# River for iOS

An iPhone app that runs a Freenet node (Freenet Core) inside itself and shows River's web UI from that node in a web view. Nothing else needs to be installed.

- The node starts when the app opens and stops when it goes to the background. On return, River reconnects.
- The web UI is the published one, from the network, at the address in [`published-contract/contract-id.txt`](../../published-contract/contract-id.txt). A change in `ui/` reaches the app when it is published, not when the app is built.
- The first start needs a network connection and can take a minute. Later starts open River from the phone's own copy.

## Build

Needs a Mac with Apple silicon, Xcode (built and tested with 27.3), [rustup](https://rustup.rs), and a freenet-core checkout beside this repository, on a branch that has `crates/mobile` (it is not in `freenet/freenet-core` yet).

Build the node first, and again whenever freenet-core changes. The first build takes about ten minutes. From `apps/ios`:

```bash
out="$PWD/build"
cd ../../../freenet-core
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
export IPHONEOS_DEPLOYMENT_TARGET=16.0
cargo build --locked --release -p freenet-mobile --lib --target aarch64-apple-ios --target aarch64-apple-ios-sim

# The Swift bindings are read out of a library built for this Mac.
cargo build --locked --release -p freenet-mobile --lib
rm -rf "$out/bindings" "$out/headers" "$out/FreenetMobileFFI.xcframework"
mkdir -p "$out/headers"
cargo run --locked --release -p freenet-mobile --features bindgen-cli --bin uniffi-bindgen -- \
  generate --library target/release/libfreenet_mobile.dylib --language swift --out-dir "$out/bindings"
mv "$out/bindings/FreenetMobileFFI.h" "$out/headers/"
mv "$out/bindings/FreenetMobileFFI.modulemap" "$out/headers/module.modulemap"
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/libfreenet_mobile.a -headers "$out/headers" \
  -library target/aarch64-apple-ios-sim/release/libfreenet_mobile.a -headers "$out/headers" \
  -output "$out/FreenetMobileFFI.xcframework"
```

Then open `River.xcodeproj`, choose a simulator or an iPhone, and press Run. An iPhone needs your team under Signing & Capabilities.

## Test

```bash
xcodebuild test -project River.xcodeproj -scheme River -derivedDataPath build/DerivedData \
  -destination 'platform=iOS Simulator,name=iPhone 17e' CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual \
  -only-testing:RiverTests
```

`RiverTests` covers the link and network rules. `RiverUITests` uses River as a person would, **on the public Freenet network**: it creates private rooms with test messages. Run its tests one at a time with `-only-testing:RiverUITests/RiverFlowTests/<test>`, `testRoomAndMessages` first, because the others use the room it leaves open. `testJoinByInvitation` needs a second simulator and an invitation code in `TEST_RUNNER_RIVER_INVITATION`; `testCopyInvitation` leaves one on the first simulator's clipboard (`xcrun simctl pbpaste <device>`).

CI does not build this app.

## Limits

- No messages arrive and no notifications appear while the app is in the background.
- Files cannot be downloaded from River.
- iPhone only, iOS 16 or later. There is no App Store packaging.
