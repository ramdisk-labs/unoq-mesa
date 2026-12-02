# unoq-mesa

Mesa freedreno (GLES) + Turnip (Vulkan) build for the Arduino UNO Q's Adreno
702 GPU, built separately from the main `unoq-aosp`/kernel pipeline (same
reasoning as `unoq-kernel` being its own repo: produce the artifact once,
let the AOSP build just consume it, instead of rebuilding it inline on
every run).

## Why a separate build

AOSP's own `external/mesa3d` carries the real Mesa source (same code,
pulled in by any normal platform `repo sync`), but its own `Android.bp`
only wires up `lavapipe` (software renderer). It doesn't build freedreno
or Turnip for this GPU. `build-mesa.sh` cross-builds those two drivers
with meson + the Android NDK directly, outside Soong, then this repo's
`Android.bp` wires the resulting `.so` files back in as ordinary
`cc_prebuilt_library_shared` prebuilts.

## Usage

```
./build-mesa.sh <aosp-root> <destdir> [work-dir]
```

- `<aosp-root>`: an already `repo sync`'d AOSP platform checkout (needs
  `external/mesa3d/` and `prebuilts/build-tools/`). This script does not
  sync AOSP itself -- point it at an existing checkout (e.g. the one the
  `aosp-build` Jenkins job already maintains).
- `<destdir>`: where the build output lands -- copy this repo's
  `Android.bp` alongside it and that's a complete `mesa/` directory for
  a device tree to reference directly.
- `[work-dir]`: scratch directory for the meson/ninja build itself
  (defaults to `~/mesa-build`).

Needs on the host: NDK r28+ (`$NDK` env var, defaults to
`~/android-ndk-r28c`), meson >= 1.4 with mako/packaging/ply/pyyaml on
`PYTHONPATH`, glslang >= 12.2 (`glslangValidator` in `PATH`), bison,
flex, a host C/C++ compiler.

## Output

```
lib64/libgallium_dri.so
lib64/egl/libEGL_mesa.so
lib64/egl/libGLESv1_CM_mesa.so
lib64/egl/libGLESv2_mesa.so
lib64/hw/vulkan.freedreno.so
LICENSE          (Mesa's own license text)
VERSION          (Mesa version + NDK + API level used for this build)
```

## Consuming this from a device tree

Drop `destdir`'s contents plus this repo's `Android.bp` into the device
tree's `mesa/` directory, then in `device.mk`:

```
PRODUCT_PACKAGES += \
    libEGL_mesa \
    libGLESv1_CM_mesa \
    libGLESv2_mesa \
    libgallium_dri \
    vulkan.freedreno
```

`unoq-aosp`'s `device/qualcomm/unoq/mesa/` is the reference consumer --
its own CI job runs this script against its already-synced AOSP checkout
and copies the output in, instead of building Mesa inline on every
`aosp-build` run.
