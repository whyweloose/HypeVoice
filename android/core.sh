#!/bin/bash
set -eu
cd "$(dirname "$0")"
ndk=${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/27.3.13750724}
args=(-DANDROID_STL=c++_static)
if [ -n "${OPUS_SOURCE:-}" ]; then args+=("-DFETCHCONTENT_SOURCE_DIR_OPUS=$OPUS_SOURCE"); fi
for abi in ${HV_ABIS:-arm64-v8a armeabi-v7a x86_64 x86}; do
  dir="build/native/$abi"
  cmake -G Ninja -S ../core -B "$dir" -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
      -DCMAKE_BUILD_TYPE=Release -DANDROID_ABI="$abi" -DANDROID_PLATFORM=android-26 "${args[@]}"
  cmake --build "$dir" --target hypevoice -j 6
  mkdir -p "build/lib/$abi"
  cp "$dir/libhypevoice.so" "build/lib/$abi/"
done
