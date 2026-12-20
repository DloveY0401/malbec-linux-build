#!/usr/bin/env python3
"""Convert extracted stock .ko modules into a text KMI baseline (JSON).

This lets the GitHub Actions workflow verify KMI without pushing the 146 MB
binary vendor_dlkm.img (over GitHub's 100 MB single-file limit). The JSON holds
exactly the three things check-kmi.py needs per module:
  - vermagic (version string is ignored by same_magic(); we keep the suffix)
  - __versions  -> {symbol: crc}
  - __ksymtab_strings -> symbols exported by vendor modules to each other

usage: dump-baseline.py STOCK_MODULES_DIR BASELINE.json
"""
import glob
import json
import os
import sys
from importlib.machinery import SourceFileLoader

_HERE = os.path.dirname(os.path.abspath(__file__))
_ck = SourceFileLoader("check_kmi", os.path.join(_HERE, "check-kmi.py")).load_module()
sections, versions, modinfo = _ck.sections, _ck.versions, _ck.modinfo


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    root, out = sys.argv[1], sys.argv[2]
    modules = []
    for p in sorted(glob.glob(os.path.join(root, "**", "*.ko"), recursive=True)):
        s = sections(p)
        magic = modinfo(s, "vermagic") or ""
        suffix = magic.split(" ", 1)[1] if " " in magic else magic
        vers = {sym: crc for sym, crc in versions(s)}
        exports = [x.decode() for x in s.get("__ksymtab_strings", b"").split(b"\0") if x]
        modules.append({
            "name": os.path.basename(p),
            "vermagic_suffix": suffix,
            "versions": vers,
            "exports": exports,
        })
    with open(out, "w", encoding="utf-8") as f:
        json.dump({"modules": modules}, f, separators=(",", ":"), sort_keys=True)
    print(f"wrote {out}: {len(modules)} modules, "
          f"{sum(len(m['versions']) for m in modules)} CRC entries")


if __name__ == "__main__":
    main()
