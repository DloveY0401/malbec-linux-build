# malbec-linux-build — Linux on Lenovo Xiaoxin Pad Pro 13 (TB376FC / malbec)

GitHub Actions pipeline that builds a GKI kernel for the Lenovo TB376FC (SM8735P / Snapdragon 8s Gen 4)
and verifies, offline, that the stock Lenovo vendor modules can load it (KMI/CRC check).
Ported from the approach of [KoryoSony/arch-xiaomi-pad8](https://github.com/KoryoSony/arch-xiaomi-pad8) (Xiaomi Pad 8 / yupei).

## Status (2026-12-20)

- Bootloader: **unlocked** (`fastboot getvar unlocked` -> `yes`, slot `a`).
- Stock kernel (ZUXOS 2.0.10.402/.485 `boot.img`): `6.6.127-android15-8-ga8edae281283-ab15790107-4k`.
  - Commit `a8edae2812837a035d831f52201cff4100b43aff` = tag **`android15-6.6-2026-04_r21`**.
- Previous pipeline run (50517170133) built `android15-6.6-2025-05_r13` (6.6.87) and KMI check passed
  against all 622 stock vendor modules (35983 CRCs) — CRC stability inside KMI gen 8 confirmed.
- This update pins the build to the exact running-stock tag `android15-6.6-2026-04_r21`
  and publishes kernel outputs + KMI report as a prerelease (`kernel-build-<run>`).

See [device-facts.md](device-facts.md) and [PORTING-PLAN.md](PORTING-PLAN.md) for the port baseline and roadmap.

## Layout

| Path | Purpose |
|---|---|
| `config.sh` | Device + kernel tag settings (`DEVICE=malbec`, `KERNEL_BRANCH=android15-6.6-2026-04_r21`) |
| `kernel/malbec-linux.fragment` | KMI-neutral options for a systemd userspace (DEVTMPFS, FHANDLE, ...) |
| `scripts/build-kernel.sh` | Clone tag, build `Image modules`, stage modules |
| `scripts/check-kmi.py` | Offline CRC + vermagic check against `vendor-stock/kmi-baseline.json` |
| `scripts/extract-stock.sh`, `extract-stock` helpers | Build the baseline from stock `vendor_dlkm.img` |
| `.github/workflows/build-kernel.yml` | Build + KMI gate + artifact upload + Release publish (only if KMI passes) |
| `vendor-stock/kmi-baseline.json` | Pure-text baseline: 622 stock modules / 35983 CRCs |
| `doc` | device-facts.md, PORTING-PLAN.md |

## Next steps after a green kernel build

1. Download `Image` / `Module.symvers` / `kernel.release` from the prerelease.
2. Build a minimal busybox initramfs and `boot.img` / `init_boot.img` (header v4, lz4-legacy).
3. Flash `boot_a` / `init_boot_a` to slot a (stock `vendor_boot`, `dtbo`, `vbmeta` untouched),
   boot, look for the USB NCM shell (`telnet 172.16.42.1`).
4. Arch Linux ARM rootfs on `userdata`, then display/touch (nvt_touch), Wi-Fi/BT, GPU, audio.

Recovery: stock images in `D:/rom/TB376_ZUXOS_2.0.10.402_Tool/image/` or the full QFIL package.
