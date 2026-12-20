# Stock vendor modules (KMI baseline)

原厂模块镜像与解出的 `.ko` 放这里，**不提交到 git**（`.gitignore` 已排除 `*.img`
与 `modules*/`）；提交的是由它们生成的纯文本基准 `kmi-baseline.json`。

设备需要两组原厂模块，缺一不可：

| 模块来源 | 分区 | 模块数 | 本地路径 | 提取脚本 |
|---|---|---|---|---|
| `vendor_dlkm` | `super_8.img`（ext4, 145 MB） | 300 | `vendor-stock/modules/lib/modules/` | `scripts/ext4extract.py` |
| `vendor_boot` ramdisk | `vendor_boot.img`（LZ4 legacy + cpio, 9.3 MB ramdisk） | 322 | `vendor-stock/modules-vendor-boot/` | `scripts/vendor-boot-extract.py` |

> 只拿 `vendor_dlkm` 的 300 个模块做校验会误报 602 条 `MISSING`（230 个唯一符号，全是
> `qcom_*` / `clk_*` / `crm_*` / `msm_gpio_*` 等高通平台符号）——这些符号正是由
> `vendor_boot` ramdisk 里的 322 个模块导出的。**两组一起才是完整基线**：
> `vendor-stock/kmi-baseline.json`（622 模块 / 35983 CRC，1.3 MB）。

## 来源（已纠正）

**`vendor_dlkm` 在 `super_8.img`，不在 `super_4.img`。** 早前笔记把分区片段号搞错了。
用 `super_1.img` 里的 logical-partition metadata（LP metadata，header magic `0x41504c30`，
14 个分区、7 个 extent）解出的精确映射如下（extent 的 512B sector 偏移 ÷ 8 = 4K sector，
与 `rawprogram_unsparse0.xml` 的每个片段 start 完全吻合）：

| Logical partition | 片段 | 大小 |
|---|---|---|
| product_a | `super_3.img` | 2.4 GB |
| **system_a** | **`super_4.img`** | **12 GB** |
| system_dlkm_a | `super_5.img` | 11.8 MB |
| system_ext_a | `super_6.img` | 639 MB |
| vendor_a | `super_7.img` | 2.4 GB |
| **vendor_dlkm_a** | **`super_8.img`** | **145 MB** |

来源：`D:\rom\TB376_ZUXOS_2.0.10.402_Tool\image\super_8.img`
（物理 super 分区在 LUN0 LBA 308616..6075783；片段写在 LBA 4645000，37154 个 4K sector）。

## 镜像格式（已纠正）

`super_8.img` 是 **ext4**（不是 erofs）：4K block，volume label `vendor_dlkm`，
`feature_incompat=0x42`（filetype + extents），352 inodes / 36547 blocks。
早期笔记里"erofs / 58 MB / 289 模块"描述的是第三方 `uwuAOSP` 的 `vendor_dlkm.img`，
不是这个原厂包。

`vendor_boot.img` 是 vendor_boot **header v4**：page 4096，`vendor_ramdisk` 9,313,633 字节，
位于 offset 4096，是 **LZ4 legacy frame**（magic `02 21 4c 18`，每块 4 字节小端长度 +
LZ4 block）压缩的 newc cpio（330 个条目，322 个 `.ko` 在 `/lib/modules/`）。

## 提取方法（无外部工具，纯 Python）

```sh
# 1) vendor_dlkm（ext4）
python3 scripts/ext4extract.py vendor-stock/vendor_dlkm.img vendor-stock/modules

# 2) vendor_boot ramdisk（LZ4 legacy + cpio）
python3 scripts/vendor-boot-extract.py \
    "D:/rom/TB376_ZUXOS_2.0.10.402_Tool/image/vendor_boot.img" \
    "D:/rom/malbec-out/vramdisk"
cp D:/rom/malbec-out/vramdisk/lib/modules/*.ko vendor-stock/modules-vendor-boot/

# 3) 合并生成文本基准（先放进同一目录树，再 dump）
python3 scripts/dump-baseline.py vendor-stock/modules vendor-stock/kmi-baseline.json
```

- `scripts/ext4extract.py`：只读 ext4 解析器（extent tree + 目录树），不需要 debugfs/WSL/root。
- `scripts/vendor-boot-extract.py`：vendor_boot v4 头解析 + 纯 Python LZ4 legacy block 解码
  + newc cpio 读取（只导出普通文件，跳过 symlink 避免路径冲突）。
- `dump-baseline.py` 的 `name` 取 basename，校验时按模块名展示，重名不影响结果。

## 校验结果（2026-12-20）

第一次编译（run `50514536572`，commit `aadb8f8`，tag `android15-6.6-2025-05_r13`）：

- 内核 `kernel.release` = `6.6.87-4k-arch+`（`CONFIG_LOCALVERSION="-4k-arch"` + git
  未打 tag 自动加 `+`）。
- **只对 300 个 `vendor_dlkm` 模块**跑 `check-kmi.py`：`602 problem(s)`，全是 `MISSING`
  （230 个唯一符号），**0 个 CRC 不符、0 个 VERMAGIC 不符**。
- 这 230 个符号 100% 由 `vendor_boot` ramdisk 的 322 个模块导出（实测覆盖率 100%）。
  另外当时工作流 `python ... | tee` 没开 `pipefail`，退出码被 `tee` 的 0 掩盖，所以步骤显示成功——已在工作流里补上 `set -o pipefail`。

### 合并后的权威结果

```
checked 622 stock modules (35983 CRCs) against 16734 exported symbols: OK
```

- 622 个原厂模块（300 `vendor_dlkm` + 322 `vendor_boot`）、35983 条 `__versions` CRC、
  16734 个内核导出符号：**0 CRC 不符 / 0 VERMAGIC 不符 / 0 MISSING**，退出码 0。
- 完整报告：`vendor-stock/kmi-report.txt`（提交进仓库，3 行以内，默认全过时只有最后一行）。
- `vermagic`（两组模块一致，2 种分布）：
  - 294 + 322 × `6.6.127-android15-8-maybe-dirty-4k SMP preempt mod_unload modversions aarch64`
  - 6 × `6.6.127-4k-g4673357cb7e8 SMP preempt mod_unload modversions aarch64`
- 关键硬件模块齐全：`nvt_touch.ko`（触控）、`qca_cld3_wcn7750.ko`（Wi-Fi）、
  `wcd939x*.ko` / `wsa883x*.ko`（音频）、`msm_kgsl.ko`（GPU）等。

### 为什么 6.6.127 模块能给 6.6.87 内核加载

原厂 QFIL 包（ZUXOS 2.0.10.402）比设备上现装的 ZUI 18.0.10.335 新，模块 vermagic 是
`6.6.127`，设备 `uname` 报 `6.6.87`。二者**同属 `6.6-android15-8` KMI generation**；
且 `CONFIG_MODVERSIONS=y` 时内核 `same_magic()` 会跳过 vermagic 第一个空格之前的版本串，
只比较后缀（`SMP preempt mod_unload modversions aarch64`）和 `__versions` CRC。实测两者
全部匹配，所以模块可以直接在 `6.6.87-4k-arch+` 上加载。

## 下一步

1. 用产物里的 `out/Image` 打包可启动 `boot.img`（复用原厂 header v4 / cmdline，或加一步
   在 CI 里用 `mkbootimg` 生成）。
2. `fastboot boot` 做 RAM 验证（不写分区）。
