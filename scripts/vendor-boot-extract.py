#!/usr/bin/env python3
"""Extract files (modules) from an Android vendor_boot.img (header v4).

vendor_ramdisk is LZ4 legacy-frame compressed CPIO (newc) on this device;
this implements a minimal pure-Python LZ4 block decoder + newc cpio reader so
no external lz4/erofs tools are needed (Windows / CI friendly).

usage: vendor-boot-extract.py VENDOR_BOOT.img OUT_DIR [filter-substr]
"""
import os
import struct
import sys


def lz4_block(src, out_cap):
    """Decompress one raw LZ4 block into bytes."""
    out = bytearray()
    i = 0
    n = len(src)
    while i < n:
        token = src[i]
        i += 1
        lit_len = token >> 4
        if lit_len == 15:
            while True:
                b = src[i]; i += 1
                lit_len += b
                if b != 255:
                    break
        out += src[i:i + lit_len]
        i += lit_len
        if i >= n:
            break
        offset = src[i] | (src[i + 1] << 8)
        i += 2
        if offset == 0:
            raise ValueError("invalid lz4 offset 0")
        match_len = token & 0x0F
        if match_len == 15:
            while True:
                b = src[i]; i += 1
                match_len += b
                if b != 255:
                    break
        match_len += 4
        start = len(out) - offset
        if start < 0:
            raise ValueError("invalid lz4 match offset")
        for k in range(match_len):
            out.append(out[start + k])
    return bytes(out)


def lz4_legacy_decompress(data):
    """Decode LZ4 legacy frame (magic 0x184C2102) into concatenated blocks."""
    if data[:4] != b"\x02\x21\x4c\x18":
        return None
    i = 4
    out = bytearray()
    while i + 4 <= len(data):
        bsize = struct.unpack_from("<I", data, i)[0]
        i += 4
        if bsize == 0:
            break
        blk = data[i:i + bsize]
        i += bsize
        out += lz4_block(blk, 8 * 1024 * 1024)
    return bytes(out)


def iter_cpio(blob):
    """Yield (name, data) from a newc cpio archive."""
    i = 0
    n = len(blob)
    while i + 110 <= n:
        if blob[i:i + 6] not in (b"070701", b"070702"):
            break
        hdr = blob[i:i + 110]
        try:
            fields = [int(hdr[6 + 8 * k:6 + 8 * (k + 1)], 16) for k in range(13)]
        except ValueError:
            break
        filesize = fields[6]
        mode = fields[1]
        namesize = fields[11]
        name = blob[i + 110:i + 110 + namesize - 1].decode("utf-8", "replace")
        pos = i + 110 + namesize
        pos = (pos + 3) & ~3
        data = blob[pos:pos + filesize]
        pos = (pos + filesize + 3) & ~3
        if name == "TRAILER!!!":
            break
        if (mode & 0o170000) == 0o100000:  # regular files only (skip symlinks/dirs/nodes)
            yield name, data
        i = pos


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    img, outdir = sys.argv[1], sys.argv[2]
    filt = sys.argv[3] if len(sys.argv) > 3 else ""
    d = open(img, "rb").read()
    if d[:8] != b"VNDRBOOT":
        sys.exit("not a vendor_boot image")
    page = struct.unpack_from("<I", d, 12)[0]
    vrsize = struct.unpack_from("<I", d, 24)[0]
    rd = d[page:page + vrsize]
    if rd[:4] == b"\x02\x21\x4c\x18":
        rd = lz4_legacy_decompress(rd)
    elif rd[:2] == b"\x1f\x8b":
        import gzip
        rd = gzip.decompress(rd)
    elif rd[:4] != b"070701":
        sys.exit(f"unknown vendor_ramdisk format: {rd[:4].hex()}")

    os.makedirs(outdir, exist_ok=True)
    count = 0
    total = 0
    for name, data in iter_cpio(rd):
        total += 1
        if filt and filt not in name:
            continue
        rel = name.lstrip("./").replace("../", "")
        dest = os.path.join(outdir, rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f:
            f.write(data)
        count += 1
    print(f"vendor_ramdisk cpio entries={total} extracted={count} (filter={filt!r}) -> {outdir}")


if __name__ == "__main__":
    main()
