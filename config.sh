# Shared settings for every build step. Sourced, not executed.
# Device: Lenovo Xiaoxin Pad Pro 13 (TB376FC), codename malbec, SoC SM8735P (tuna platform).

DEVICE=malbec

# ---------------------------------------------------------------------------
# Kernel source selection
# ---------------------------------------------------------------------------
# Stock ZUXOS 2.0.10.402 / .485 boot.img runs:
#   Linux version 6.6.127-android15-8-ga8edae281283-ab15790107-4k  (KMI gen 8)
# The stock kernel commit a8edae2812837a035d831f52201cff4100b43aff is the peeled
# commit of tag android15-6.6-2026-04_r21 (verified 2026-12-20 in gitiles refs):
#   a8edae2812837a035d831f52201cff4100b43aff refs/tags/android15-6.6-2026-04_r21^{}
# Building exactly this tag reproduces the stock symbol CRCs for the Lenovo
# prebuilt vendor modules (KMI gen 8: 6.6-android15-8).
#
# Earlier note: a previous build (run 50517170133) used android15-6.6-2025-05_r13
# (6.6.87, commit c2569c3b141c) and passed KMI check too (622 modules OK), which
# confirms CRC stability inside KMI gen 8. We now pin the exact stock tag.
KERNEL_REPO=https://android.googlesource.com/kernel/common
KERNEL_BRANCH=android15-6.6-2026-04_r21     # HEAD commit == a8edae281283 (SUBLEVEL 127)
KERNEL_SERIES=6.6

# Google's pinned clang. NOTE: r510928 is pinned by the 2026-01 tag, but its
# gitiles archive URL under refs/heads/main now returns HTTP 400 (the older
# clang-* directories are dropped from main), so build-kernel.sh only uses a
# pre-unpacked $WORK/clang-$CLANG_VERSION if present and otherwise falls back
# to the distro clang/lld/llvm installed by the workflow (Ubuntu 24.04 ships
# clang-18 = the r522817 generation used by later Android 15 GKI 6.6 builds).
# check-kmi.py is the authoritative gate either way.
CLANG_VERSION=r510928
CLANG_URL=https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/main/clang-${CLANG_VERSION}.tar.gz

# Arch Linux ARM rootfs (only needed for the full rootfs build, not KMI check).
ALARM_ROOTFS_URL=https://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz
ROOTFS_IMAGE_SIZE=8G

TOP=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
WORK=${WORK:-$TOP/work}
OUT=${OUT:-$TOP/out}
STOCK=${STOCK:-$TOP/vendor-stock}   # extracted stock .ko modules (KMI baseline)
