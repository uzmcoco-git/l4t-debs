#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(realpath "$1")
out=$(realpath -m "$2")
mkdir -p "$out/modules" "$out/dtbs"
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION=""
export KCFLAGS="-march=armv8-a+simd+crypto+crc -mtune=cortex-a57 --param=l1-cache-line-size=64 --param=l1-cache-size=32 --param=l2-cache-size=2048"
export KBUILD_BUILD_USER=switch-kernel KBUILD_BUILD_HOST=ci KBUILD_BUILD_VERSION=1
test "$(aarch64-linux-gnu-gcc -dumpfullversion)" = 7.5.0
cd "$root/kernel-4.9"
git config --global --add safe.directory "$root/kernel-4.9"
test "$(git write-tree)" = 61c844ef2d1ad1c93b8b09c8738a5fcb5e83a53c
cp "$here/kernel.config" .config
scripts/config --enable HARDEN_BRANCH_PREDICTOR --enable MITIGATE_SPECTRE_BRANCH_HISTORY
make olddefconfig
test "$(make -s kernelrelease)" = 4.9.337-l4t
grep '^CONFIG_HARDEN_BRANCH_PREDICTOR=y' .config
grep '^CONFIG_MITIGATE_SPECTRE_BRANCH_HISTORY=y' .config
make prepare
make modules_prepare
make -j"$(nproc)" tegra-dtstree="../hardware/nvidia"
make modules_install INSTALL_MOD_PATH="$out/modules"
make firmware_install INSTALL_MOD_PATH="$out/modules" INSTALL_FW_PATH="$out/modules/lib/firmware"
for m in build source; do
 test ! -L "$out/modules/lib/modules/4.9.337-l4t/$m" || unlink "$out/modules/lib/modules/4.9.337-l4t/$m"
done
cp .config "$out/kernel.config"
cp arch/arm64/boot/zImage "$out/zImage"
cp arch/arm64/boot/Image "$out/Image"
for model in tegra210-odin tegra210b01-odin tegra210b01-vali tegra210b01-fric; do
  cp "arch/arm64/boot/dts/$model.dtb" "$out/dtbs/$model.dtb"
  fdtget -t s "$out/dtbs/$model.dtb" / compatible
done
readelf -h vmlinux | grep -E 'Machine: +AArch64'
# Avoid SIGPIPE from early-exiting grep under pipefail; still require a real module.
first_module=$(find "$out/modules" -type f -name '*.ko' -print -quit)
test -n "$first_module"
printf 'Verified kernel module: %s\n' "$first_module"
aarch64-linux-gnu-gcc --version > "$out/compiler.txt"
# R32 module is main; additionally build R35/36 for future driver compatibility.
make -j"$(nproc)" M="../nvgpu-r36/drivers/gpu/nvgpu" srctree.nvgpu=../nvgpu-r36 srctree.nvidia="$root/nvidia" CONFIG_NVGPU_IVM_BUILD=n modules
install -D -m644 ../nvgpu-r36/drivers/gpu/nvgpu/nvgpu.ko "$out/modules/lib/modules/4.9.337-l4t/nvgpu-r36/nvgpu.ko.r36"
find "$out/modules" -type f \( -name '*.ko' -o -name '*.ko.r36' \) -exec aarch64-linux-gnu-strip --strip-debug {} \;
# No installer, BSP package, or production distribution deployment.
cd "$out"
find . -type f -print0 | sort -z | xargs -0 sha256sum > "$root/artifact-SHA256SUMS"
cp "$root/artifact-SHA256SUMS" SHA256SUMS
