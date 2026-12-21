#!/bin/bash
set -eu
cd "$(dirname "$0")"
sdk=${PLATFORM_NAME:-iphoneos}
archs=${ARCHS:-arm64}
out="build/native/$sdk"
mkdir -p "$out"
args=(-DOPUS_BUILD_PROGRAMS=OFF)
if [ -n "${OPUS_SOURCE:-}" ]; then args+=("-DFETCHCONTENT_SOURCE_DIR_OPUS=$OPUS_SOURCE"); fi
for arch in $archs; do
  dir="$out/$arch"
  cmake -G Ninja -S ../core -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS \
    -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_SYSROOT="$(xcrun --sdk "$sdk" --show-sdk-path)" \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=16.0 "${args[@]}"
  cmake --build "$dir" --target hvcore -j 4
  xcrun libtool -static -o "$dir/libvoice.a" "$dir/libhvcore.a" "$dir/_deps/opus-build/libopus.a"
done
inputs=()
for arch in $archs; do inputs+=("$out/$arch/libvoice.a"); done
xcrun lipo -create "${inputs[@]}" -output "$out/libvoice.a"
