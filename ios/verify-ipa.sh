#!/bin/bash
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
unzip -q "$1" -d "$tmp"
app="$tmp/Payload/HypeVoice.app"
panel="$app/PlugIns/VoicePanel.appex"
codesign --verify --strict --deep --verbose "$app"
codesign --verify --strict --verbose "$panel"
for mode in audio; do
    plutil -extract UIBackgroundModes json -o - "$app/Info.plist" | grep -q "\"$mode\"" || {
        echo "Missing required background mode $mode" >&2
        exit 1
    }
done
for key in CFBundleVersion CFBundleShortVersionString; do
    test "$(plutil -extract "$key" raw "$app/Info.plist")" = "$(plutil -extract "$key" raw "$panel/Info.plist")"
done
for bundle in "$app" "$panel"; do
    test -s "$bundle/embedded.mobileprovision"
    grep -q ConnectVoice "$bundle/Metadata.appintents/extract.actionsdata"
done
plutil -extract CFBundleShortVersionString raw "$app/Info.plist"
plutil -extract UIBackgroundModes json -o - "$app/Info.plist"
