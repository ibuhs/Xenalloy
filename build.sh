#!/bin/sh
# Builds librexgpu-xenos-xenalloy.dylib.   usage: build.sh mac|ios   (run fetch.sh first)
#   REXGLUE_SDK     ReXGlue 0.13.1 macOS SDK
#   REXGLUE_SOURCE  ReXGlue 0.13.1 source tree; for iOS with the runtime built in out/ios-arm64
# The library lands in out/mac or out/ios.
set -e
D=$(cd "$(dirname "$0")" && pwd); S=$D/work/XeniOS; P=$1; B=$D/work/build-$P; OBJ=$D/work/objects-$P
SDK=${REXGLUE_SDK:?set REXGLUE_SDK to the ReXGlue 0.13.1 SDK}
RS=${REXGLUE_SOURCE:?set REXGLUE_SOURCE to the ReXGlue 0.13.1 source tree}
[ -f "$S/CMakeLists.txt" ] || { echo "run ./fetch.sh first"; exit 1; }
# Xenalloy's renderer takes the place of the same files in the XeniOS tree.
rsync -a --checksum "$D/renderer/xenia/" "$S/src/xenia/"
mkdir -p "$B" "$OBJ" "$D/out/$P"
cat > "$B/version.h" <<V
#pragma once
#define XE_BUILD_BRANCH "xenalloy"
#define XE_BUILD_COMMIT "$(cat "$D/XENIOS_COMMIT")"
#define XE_BUILD_COMMIT_SHORT "$(cut -c1-9 "$D/XENIOS_COMMIT")"
#define XE_BUILD_DATE __DATE__
V
mkdir -p "$S/build"; cmp -s "$B/version.h" "$S/build/version.h" || cp "$B/version.h" "$S/build/version.h"
LIBS="xenia-gpu xenia-gpu-metal xenia-ui xenia-ui-metal xenia-base spirv2air airbc mtlb glslang-spirv fmt snappy xxhash zlib-ng"
set -- -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DXENIA_BUILD_IOS_TRACE_APP=OFF \
  -DXENIA_BUILD_MISC=OFF -DXENIA_BUILD_TESTS=OFF -DXENIA_ENABLE_LTO=OFF -DXENIA_ENABLE_PROFILER=OFF \
  -DXENIA_ENABLE_GPU_TRACE=OFF -DXENIA_DATA_REPOS_DIR="$S/build/data_repos"
case $P in
mac)
  cmake -S "$S" -B "$B" "$@" -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 > "$B/configure.log" 2>&1 || { tail -20 "$B/configure.log"; exit 1; }
  ninja -C "$B" $LIBS xenia-shader-cc > "$B/build.log" 2>&1 || { grep -m5 error "$B/build.log"; exit 1; }
  LIB=$B/obj/macOS; REX=$SDK/lib; TARGET="-mmacosx-version-min=15.0"; UI=AppKit; EXTRA= ;;
ios)
  HOST=$D/work/build-mac/host_tools/xenia-shader-cc
  [ -x "$HOST" ] || { echo "run ./build.sh mac first: it builds the shader compiler this needs"; exit 1; }
  cmake -S "$S" -B "$B" "$@" -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_DEPLOYMENT_TARGET=26.0 \
    -DXENIA_IOS_CRASH_REPORTER=OFF -DXENIA_IOS_COMPATIBILITY_DATA_DIR="$S/build/data_repos/game-compatibility" \
    -DXENIA_IOS_HOST_SHADER_COMPILER="$HOST" > "$B/configure.log" 2>&1 || { tail -20 "$B/configure.log"; exit 1; }
  ninja -C "$B" $LIBS > "$B/build.log" 2>&1 || { grep -m5 error "$B/build.log"; exit 1; }
  LIB=$B/obj/iOS; REX=$RS/out/ios-arm64; UI=UIKit; EXTRA="-fblocks"
  TARGET="-isysroot $(xcrun --sdk iphoneos --show-sdk-path) -miphoneos-version-min=26.0" ;;
*) echo "usage: build.sh mac|ios"; exit 1 ;;
esac
# The graphics sources again, against the stand-in emulator headers in driver/shim.
python3 "$D/driver/recompile.py" "$B" "$D/driver/shim" "$OBJ"
FLAGS=$(python3 "$D/driver/flags.py" "$B" xenia-gpu ucode.cc)
cd "$B"
eval /usr/bin/c++ -I$D/driver/shim $FLAGS -c $D/driver/shim/host_shim.cc -o $OBJ/host_shim.o
eval /usr/bin/cc -x c $(echo "$FLAGS" | sed 's/-std=gnu++20//') -I$S/third_party -c $D/driver/shim/stb_image_write.c -o $OBJ/stb_image_write.o
if [ $P = ios ]; then
  for f in surface_ios metal_presenter_surface_ios; do
    eval /usr/bin/c++ -x objective-c++ $EXTRA -I$D/driver/shim $FLAGS -c $S/src/xenia/ui/ios/game/$f.mm -o $OBJ/$f.o
  done
fi
eval /usr/bin/c++ -x objective-c++ $EXTRA -I$D/driver/shim $FLAGS -std=gnu++23 -I$RS/include -I$SDK/include -Wno-error -c $D/driver/metal_driver.mm -o $OBJ/metal_driver.o
eval /usr/bin/c++ -x objective-c++ $EXTRA $FLAGS -std=gnu++23 -I$D/driver -I$SDK/include -Wno-error -c $D/driver/imgui_overlay.mm -o $OBJ/imgui_overlay.o
# Only the driver's own functions are visible, so that another renderer built from the same sources
# can be loaded in the same app: the loader would share weak C++ symbols of the same name.
/usr/bin/c++ -dynamiclib -arch arm64 $TARGET -install_name @rpath/librexgpu-xenos-xenalloy.dylib \
  -Wl,-exported_symbols_list,$D/driver/exports.txt -Wl,-dead_strip -o $D/out/$P/librexgpu-xenos-xenalloy.dylib $OBJ/*.o \
  $LIB/libxenia-ui-metal.a $LIB/libxenia-ui.a $LIB/libxenia-base.a $LIB/libspirv2air.a $LIB/libairbc.a $LIB/libmtlb.a \
  $LIB/libglslang-spirv.a $LIB/libfmt.a $LIB/libsnappy.a $LIB/libxxhash.a $LIB/libzlib-ng.a \
  $REX/librexbase.dylib $REX/librexgpu.dylib \
  -framework Foundation -framework Metal -framework MetalKit -framework MetalFX -framework QuartzCore \
  -framework $UI -framework IOKit -framework CoreFoundation -framework CoreGraphics
echo "built out/$P/librexgpu-xenos-xenalloy.dylib"
