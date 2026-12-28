# River for iOS

An iPhone app that runs a Freenet node (Freenet Core) inside itself and shows River's web UI from that node in a web view. Nothing else needs to be installed.

- The node starts when the app opens and stops when it goes to the background. On return, River reconnects.
- The web UI is the published one, from the network, at the address in [`published-contract/contract-id.txt`](../../published-contract/contract-id.txt). A change in `ui/` reaches the app when it is published, not when the app is built.
- The first start needs a network connection and can take a minute. Later starts open River from the phone's own copy.

## Build

Needs a Mac with Apple silicon, Xcode (built and tested with 27.3), and [rustup](https://rustup.rs).

```bash
cd apps/ios
scripts/build-app.sh                       # simulator, Release
DEVELOPMENT_TEAM=XXXXXXXXXX scripts/build-app.sh device
```

The first build also builds the node (`scripts/build-core.sh`), which takes about ten minutes. After that you can work in `River.xcodeproj`. To use a freenet-core checkout of your own, run `FREENET_CORE_DIR=/path/to/freenet-core scripts/build-core.sh`.

The node comes from `crates/mobile`, which is not in `freenet/freenet-core` yet, so `build-core.sh` pins a commit of a fork.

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
