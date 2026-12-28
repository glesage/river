#!/usr/bin/env bash
# Build River.app for the simulator (default) or an iPhone.
#
#   scripts/build-app.sh [simulator|device] [Debug|Release]
#
# A device build needs DEVELOPMENT_TEAM=<Apple team ID>.
set -euo pipefail
cd "$(dirname "$0")/.."
kind="${1:-simulator}"
config="${2:-Release}"
case "$kind" in
  simulator)
    sdk=iphonesimulator
    slice=ios-arm64-simulator
    # Signed to run locally: the Keychain refuses an unsigned app.
    settings=(-destination 'generic/platform=iOS Simulator' CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual)
    ;;
  device)
    sdk=iphoneos
    slice=ios-arm64
    settings=(-destination 'generic/platform=iOS' -allowProvisioningUpdates
      "DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM:?set DEVELOPMENT_TEAM to your Apple team ID}")
    ;;
  *) echo "usage: $0 [simulator|device] [Debug|Release]" >&2; exit 2 ;;
esac
[ -d "build/FreenetMobileFFI.xcframework/$slice" ] || scripts/build-core.sh
xcodebuild -quiet -project River.xcodeproj -scheme River -configuration "$config" \
  -derivedDataPath build/DerivedData "${settings[@]}" build
echo "$PWD/build/DerivedData/Build/Products/$config-$sdk/River.app"
