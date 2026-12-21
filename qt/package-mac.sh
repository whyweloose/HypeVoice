#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build dist
work=$(mktemp -d "$PWD/build/pack.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
app="$work/HypeVoice.app"
ditto build/qt/HypeVoice.app "$app"
macdeployqt "$app" -always-overwrite
# Homebrew's Qt 5 deployment tool can miss transitive @rpath dependencies.
libs="$app/Contents/Frameworks"
if [[ -f "$libs/libbrotlidec.1.dylib" && ! -f "$libs/libbrotlicommon.1.dylib" ]]; then
    cp -L "$(brew --prefix brotli)/lib/libbrotlicommon.1.dylib" "$libs/"
fi
if [[ -f "$libs/libwebp.7.dylib" && ! -f "$libs/libsharpyuv.0.dylib" ]]; then
    cp -L "$(brew --prefix webp)/lib/libsharpyuv.0.dylib" "$libs/"
fi
test -f "$app/Contents/PlugIns/audio/libqtaudio_coreaudio.dylib"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -ck --norsrc --noextattr --keepParent "$app" "dist/HypeVoice-2.0-beta1-macOS-$(uname -m).zip"
