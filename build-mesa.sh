#!/bin/bash
# Cross-build Mesa freedreno for the UNO Q (Adreno 702) with the Android NDK.
#
# AOSP's external/mesa3d knows the A702 but its Android.bp only builds
# lavapipe, so Mesa is built with meson + NDK instead. The NDK build uses
# Mesa's android stubs (no IMapper), so the gralloc backend is "cros": the
# consuming product needs to install gralloc.minigbm for it.
#
# Usage: build-mesa.sh <aosp-root> <destdir> [work-dir]
# Needs: NDK r28+ ($NDK, default ~/android-ndk-r28c), meson >= 1.4, mako,
#        packaging, ply, pyyaml (PYTHONPATH ok), glslang >= 12.2
#        (glslangValidator in PATH), bison, flex, a host C/C++ compiler.
#
# Output in <destdir>: lib64/libgallium_dri.so, lib64/egl/{libEGL_mesa,
# libGLESv1_CM_mesa,libGLESv2_mesa}.so, lib64/hw/vulkan.freedreno.so,
# LICENSE, VERSION. Matches the srcs paths in Android.bp -- drop this
# destdir's contents straight into a consumer's mesa/ directory alongside
# that Android.bp.
set -euo pipefail

AOSP=$(realpath "${1:?usage: $0 <aosp-root> <destdir> [work-dir]}")
D=$(realpath -m "${2:?usage: $0 <aosp-root> <destdir> [work-dir]}")
WORK=${3:-$HOME/mesa-build}
NDK=${NDK:-$HOME/android-ndk-r28c}
API=35
BIN=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
export PATH=$AOSP/prebuilts/build-tools/linux-x86/bin:$PATH

mkdir -p "$WORK"
rsync -a --delete --exclude .git "$AOSP/external/mesa3d/" "$WORK/src/"

# Linker-only flags (-static-libstdc++) must not go on the compiler line:
# meson's flag probes would then fail and silently drop Mesa's own C++ flags
# (e.g. -DFD_BO_NO_HARDPIN=1 -> "Hardpin unsupported").
cat > "$WORK/android-aarch64.cross" <<EOF
[binaries]
ar = '$BIN/llvm-ar'
c = ['$BIN/aarch64-linux-android$API-clang']
cpp = ['$BIN/aarch64-linux-android$API-clang++']
c_ld = 'lld'
cpp_ld = 'lld'
strip = '$BIN/llvm-strip'
pkg-config = ['/usr/bin/false']

[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8'
endian = 'little'

[built-in options]
cpp_link_args = ['-static-libstdc++']
EOF

cd "$WORK"
rm -rf out
meson setup out src --cross-file android-aarch64.cross \
    --buildtype=release -Db_ndebug=true -Dstrip=true \
    -Dplatforms=android -Dandroid-stub=true -Dplatform-sdk-version=$API \
    -Dandroid-strict=false -Dandroid-libbacktrace=disabled \
    -Dgallium-drivers=freedreno -Dvulkan-drivers=freedreno -Dfreedreno-kmds=msm \
    -Degl=enabled -Dgles1=enabled -Dgles2=enabled -Dopengl=true \
    -Dglx=disabled -Dgbm=disabled -Dllvm=disabled -Dxmlconfig=disabled \
    -Dzstd=disabled -Dvalgrind=disabled -Dlibunwind=disabled -Dperfetto=false \
    -Dgallium-va=disabled -Dgallium-rusticl=false -Dvideo-codecs= \
    -Dbuild-tests=false -Dtools= \
    -Degl-lib-suffix=_mesa -Dgles-lib-suffix=_mesa -Dallow-fallback-for=libdrm
ninja -C out

rm -rf "$D/lib64"
mkdir -p "$D/lib64/egl" "$D/lib64/hw"
cp out/src/gallium/targets/dri/libgallium_dri.so "$D/lib64/"
cp out/src/egl/libEGL_mesa.so out/src/mesa/glapi/es1api/libGLESv1_CM_mesa.so \
   out/src/mesa/glapi/es2api/libGLESv2_mesa.so "$D/lib64/egl/"
cp out/src/freedreno/vulkan/libvulkan_freedreno.so "$D/lib64/hw/vulkan.freedreno.so"
cp src/docs/license.rst "$D/LICENSE"
echo "Mesa $(cat src/VERSION) from external/mesa3d, NDK $(basename "$NDK") API $API" > "$D/VERSION"
find "$D" -type f | sort
