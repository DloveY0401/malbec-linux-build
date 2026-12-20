#!/usr/bin/env python3
"""Minimal read-only ext4 extractor (extents + dir tree) for vendor_dlkm.img.

No external tools needed. Supports the feature set used by Android vendor_dlkm
images: 4K blocks, extents, filetype, 64-bit descriptors, dir_index not needed
for linear traversal.
"""
import os
import struct
import sys


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


class Ext4:
    def __init__(self, path):
        self.data = open(path, "rb").read()
        sb = self.data[1024:2048]
        assert u16(sb, 56) == 0xEF53, "not ext4"
        self.inodes_count = u32(sb, 0)
        self.blocks_count = u32(sb, 4)
        self.log_bs = u32(sb, 24)
        self.bs = 1024 << self.log_bs
        self.bpg = u32(sb, 32)
        self.ipg = u32(sb, 40)  # s_inodes_per_group (36 is s_clusters_per_group)
        self.isize = u16(sb, 88) or 128
        self.incompat = u32(sb, 96)
        self.desc_size = u16(sb, 254) if (self.incompat & 0x80) else 32
        self.first_data = 1 if self.bs == 1024 else 0
        self.ngroups = -(-self.blocks_count // self.bpg)
        gd = (self.first_data + 1) * self.bs
        self.groups = []
        for g in range(self.ngroups):
            e = self.data[gd + g * self.desc_size: gd + (g + 1) * self.desc_size]
            tbl = u32(e, 8)
            if self.incompat & 0x80:  # 64BIT
                tbl |= u32(e, 40) << 32
            self.groups.append({"inode_table": tbl})

    def inode(self, num):
        n = num - 1
        g, idx = divmod(n, self.ipg)
        off = self.groups[g]["inode_table"] * self.bs + idx * self.isize
        raw = self.data[off:off + self.isize]
        mode = u16(raw, 0)
        flags = u32(raw, 32)
        size = u32(raw, 4) | (u32(raw, 108) << 32 if (mode & 0xF000) == 0x8000 else 0)
        return {"num": num, "mode": mode, "size": size, "flags": flags,
                "block": raw[40:100], "raw": raw}

    def block_map(self, inode):
        """Return dict logical_block -> physical_block (extent tree)."""
        m = {}
        ib = inode["block"]
        # ext4_extent_header: magic@0, entries@2, max@4, depth@6, generation@8
        if u16(ib, 0) != 0xF30A:
            # legacy direct blocks (unlikely for these images)
            for i in range(12):
                b = u32(ib, i * 4)
                if b:
                    m[i] = b
            return m
        stack = [(ib, 12, u16(ib, 2), u16(ib, 6))]
        while stack:
            buf, eo, num, depth = stack.pop()
            for i in range(num):
                e = buf[eo + i * 12: eo + i * 12 + 12]
                if depth == 0:
                    ee_block = u32(e, 0)
                    ee_len = u16(e, 4)
                    start = u32(e, 8) | (u16(e, 6) << 32)
                    for j in range(ee_len):
                        m[ee_block + j] = start + j
                else:
                    # ext4_extent_idx: ei_block@0, ei_leaf_lo@4, ei_leaf_hi@8
                    leaf = u32(e, 4) | (u16(e, 8) << 32)
                    child = self.data[leaf * self.bs:(leaf + 1) * self.bs]
                    stack.append((child, 12, u16(child, 2), u16(child, 6)))
        return m

    def read_file(self, inode):
        # allow regular files and directories (dirs are read by readdir)
        if (inode["mode"] & 0xF000) not in (0x8000, 0x4000):
            return b""
        m = self.block_map(inode)
        nblocks = (inode["size"] + self.bs - 1) // self.bs
        out = bytearray()
        for lb in range(nblocks):
            pb = m.get(lb)
            out += self.data[pb * self.bs:(pb + 1) * self.bs] if pb else b"\0" * self.bs
        return bytes(out[:inode["size"]])

    def readdir(self, inode):
        data = self.read_file(inode)
        pos = 0
        while pos + 8 <= len(data):
            ino = u32(data, pos)
            rec_len = u16(data, pos + 4)
            if rec_len == 0:
                break
            name_len = data[pos + 6]
            ftype = data[pos + 7]
            name = data[pos + 8:pos + 8 + name_len].decode("utf-8", "replace")
            if ino and name not in (".", ".."):
                yield name, ino, ftype
            pos += rec_len

    def walk(self, path="/", root=2):
        stack = [(path, root)]
        while stack:
            path, ino = stack.pop()
            inode = self.inode(ino)
            if (inode["mode"] & 0xF000) == 0x4000:
                for name, child, _ in self.readdir(inode):
                    stack.append((path.rstrip("/") + "/" + name, child))
            elif (inode["mode"] & 0xF000) == 0x8000:
                yield path, inode

    def find(self, name):
        for path, inode in self.walk():
            if path.endswith("/" + name):
                return path, inode
        return None


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    img, outdir = sys.argv[1], sys.argv[2]
    fs = Ext4(img)
    print(f"ext4: bs={fs.bs} groups={fs.ngroups} inodes={fs.inodes_count} "
          f"incompat={fs.incompat:#x} desc_size={fs.desc_size}")
    os.makedirs(outdir, exist_ok=True)
    count = 0
    for path, inode in fs.walk():
        if not path.endswith(".ko"):
            continue
        rel = path.lstrip("/").replace("/", os.sep)
        dest = os.path.join(outdir, rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f:
            f.write(fs.read_file(inode))
        count += 1
    print(f"extracted {count} .ko modules to {outdir}")


if __name__ == "__main__":
    main()
