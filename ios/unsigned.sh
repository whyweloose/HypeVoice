#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p ../release
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcodebuild -project HypeVoice.xcodeproj -scheme HypeVoice -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$work/build" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
mkdir "$work/Payload"
ditto "$work/build/Build/Products/Release-iphoneos/HypeVoice.app" "$work/Payload/HypeVoice.app"
version=$(plutil -extract CFBundleShortVersionString raw "$work/Payload/HypeVoice.app/Info.plist")
ditto -ck --norsrc --noextattr --keepParent "$work/Payload" "../release/HypeVoice-$version-unsigned.ipa"
