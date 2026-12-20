#!/usr/bin/env bash
# Extract stock vendor modules (.ko) from a vendor_dlkm.img to provide the
# KMI baseline for check-kmi.py. Runs on the Linux CI host.
# Handles BOTH ext4 (stock ZUI super_8.img) and erofs (third-party ROMs).
# Input image is supplied as a release asset / Actions artifact (never committed).
set -euo pipefail
. "$(dirname "$0")/../config.sh"

IMG=${1:-$TOP/vendor-stock/vendor_dlkm.img}
DEST=${2:-$STOCK/modules}
mkdir -p "$DEST"

# Detect filesystem from the superblock magic.
# ext4: 0xEF53 at byte 1024+56; erofs: 0xE0F5E1F2 at byte 1024.
python3 - "$IMG" <<'PY'
import struct, sys
d = open(sys.argv[1], "rb").read(2048)
ext4 = len(d) >= 1080 and struct.unpack_from("<H", d, 1024 + 56)[0] == 0xEF53
erofs = len(d) >= 1028 and d[1024:1028] == bytes.fromhex("f2e1f5e0")
print("ext4" if ext4 else ("erofs" if erofs else "unknown"))
PY
FSTYPE=$(python3 - "$IMG" <<'PY'
import struct, sys
d = open(sys.argv[1], "rb").read(2048)
if len(d) >= 1080 and struct.unpack_from("<H", d, 1024 + 56)[0] == 0xEF53:
    print("ext4")
elif len(d) >= 1028 and d[1024:1028] == bytes.fromhex("f2e1f5e0"):
    print("erofs")
else:
    print("unknown")
PY
)
echo "detected filesystem: $FSTYPE"

case "$FSTYPE" in
  ext4)
    # Prefer the dependency-free pure-Python extractor (works on any host).
    python3 "$TOP/scripts/ext4extract.py" "$IMG" "$DEST"
    ;;
  erofs)
    command -v fsck.erofs >/dev/null || { echo "fsck.erofs not found (apt install erofs-utils)" >&2; exit 1; }
    fsck.erofs --extract="$DEST" "$IMG" >/dev/null 2>&1 || true
    if [ ! -d "$DEST/lib/modules" ] && [ ! -d "$DEST/modules" ]; then
        fsck.erofs -T --extract="$DEST" "$IMG" >/dev/null 2>&1 || true
    fi
    ;;
  *)
    echo "unknown filesystem for $IMG" >&2
    exit 1
    ;;
esac

# Locate all .ko files wherever they landed and collect distinct vermagic.
mapfile -t KOS < <(find "$DEST" -name '*.ko' -type f)
if [ "${#KOS[@]}" -eq 0 ]; then
    echo "no .ko extracted from $IMG" >&2
    exit 1
fi
echo "extracted ${#KOS[@]} stock modules"
for f in "${KOS[@]:0:3}"; do
    strings "$f" 2>/dev/null | grep -m1 '^vermagic=' || true
done

# check-kmi.py walks dirs recursively, so DEST is enough.
echo "STOCK_DIR=$DEST"
