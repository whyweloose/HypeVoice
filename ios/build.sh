#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p ../dist
xcodebuild -project HypeVoice.xcodeproj -scheme HypeVoice -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build DEVELOPMENT_TEAM="${TEAM_ID:?Set TEAM_ID}" -allowProvisioningUpdates build
rm -rf build/Payload/HypeVoice.app
mkdir -p build/Payload
ditto build/Build/Products/Release-iphoneos/HypeVoice.app build/Payload/HypeVoice.app
codesign --verify --deep --strict build/Payload/HypeVoice.app
(cd build && ditto -ck --norsrc --noextattr --keepParent Payload ../../dist/HypeVoice.ipa)
bash verify-ipa.sh ../dist/HypeVoice.ipa
