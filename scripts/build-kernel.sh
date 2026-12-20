#!/usr/bin/env bash
# Build the GKI kernel (Image + modules) from the pinned android15-6.6 tag,
# with the Linux-userspace fragment applied. Vendor modules are NOT rebuilt.
set -euo pipefail
. "$(dirname "$0")/../config.sh"

SRC=$WORK/kernel
KOUT=$WORK/kernel-out
mkdir -p "$WORK" "$OUT"

if [ ! -d "$SRC/.git" ]; then
    echo "cloning $KERNEL_REPO @ $KERNEL_BRANCH"
    git clone --depth 1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$SRC"
fi

# Bluetooth patches for the WCN7750 combo chip (Qualcomm "Orne" BT core driven
# over a plain UART line discipline, plus the NVM device address / no-sleep
# options). Same patches as arch-xiaomi-pad8. Applied once.
for p in "$TOP"/kernel/patches/*.patch; do
    if git -C "$SRC" apply --check "$p" 2>/dev/null; then
        git -C "$SRC" apply "$p"
        echo "applied $(basename "$p")"
    elif ! git -C "$SRC" apply --check -R "$p" 2>/dev/null; then
        echo "kernel patch does not apply: $p" >&2; exit 1
    fi
done

# Toolchain: use Google's pinned clang only if it was already unpacked into
# $WORK; otherwise use the distro clang/lld/llvm installed by the workflow
# (Ubuntu 24.04 ships clang-18, the r522817 generation that Android 15 GKI
# 6.6 builds later moved to). The old gitiles archive URL for r510928 now
# returns HTTP 400 because that directory was dropped from refs/heads/main.
TC=$WORK/clang-$CLANG_VERSION
if [ -x "$TC/bin/clang" ]; then
    export PATH=$TC/bin:$PATH
fi
command -v clang >/dev/null || { echo "no clang found (install clang/lld/llvm)" >&2; exit 1; }
echo "using $(command -v clang): $(clang --version | head -1)"

# Host-only flag: newer glibc makes strchr() const-correct, which libbpf
# (resolve_btfids) turns into an error. Kernel objects are unaffected.
MAKE=(make -C "$SRC" O="$KOUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 -j"$(nproc)"
      HOSTCFLAGS="-Wno-error=incompatible-pointer-types-discards-qualifiers")

"${MAKE[@]}" gki_defconfig
"$SRC/scripts/kconfig/merge_config.sh" -m -O "$KOUT" "$KOUT/.config" \
    "$TOP/kernel/malbec-linux.fragment"
"${MAKE[@]}" olddefconfig

# merge_config silently drops options with unmet dependencies; fail instead.
while IFS= read -r line; do
    case $line in CONFIG_*=*) ;; *) continue ;; esac
    grep -qxF "$line" "$KOUT/.config" || { echo "fragment option not applied: $line" >&2; exit 1; }
done < "$TOP/kernel/malbec-linux.fragment"

if [ "${KERNEL_NO_WERROR:-0}" = 1 ]; then
    "$SRC/scripts/config" --file "$KOUT/.config" --disable WERROR
    "${MAKE[@]}" olddefconfig
fi

"${MAKE[@]}" Image modules

STAGE=$WORK/kernel-stage
rm -rf "$STAGE"
KVER=$(cat "$KOUT/include/config/kernel.release")
"${MAKE[@]}" INSTALL_MOD_PATH="$STAGE" INSTALL_MOD_STRIP=1 modules_install
rm -f "$STAGE/lib/modules/$KVER/build" "$STAGE/lib/modules/$KVER/source"

cp "$KOUT/arch/arm64/boot/Image" "$OUT/Image"
cp "$KOUT/Module.symvers" "$OUT/Module.symvers"
cp "$KOUT/.config" "$OUT/kernel.config"
echo "$KVER" > "$OUT/kernel.release"
echo "kernel $KVER built: $OUT/Image"
