# 设备基线：Lenovo 小新 Pad Pro 13（TB376FC / malbec）

采集时间：2026-12-20，通过 ADB（已授权）+ fastboot（Bootloader 已解锁）读取。

## 身份与 SoC

| 项 | 值 |
|---|---|
| 型号 | Lenovo TB376FC（国行 小新 Pad Pro 13；海外兄弟机型 TB390FU Idea Tab Pro Gen 2） |
| 产品代号 | `malbec`（`ro.product.device` / `ro.product.name`；`ro.product.model=TB376FC`） |
| SoC | Qualcomm SM8735P（Snapdragon 8s Gen 4），Adreno 825 |
| 平台 | `ro.board.platform=sun`，`ro.board.platform.board=sun`；SoC 内部 machine=`TUNAP`，soc_id=694 |
| 内存 | 8 GB（MemTotal 7.78 GB） |
| 系统（解锁前） | Android 17 / ZUXOS 2.0.10.485（`.../ZUXOS_2.0.10.485_261028_PRC`） |
| 序列号 | HA2JA1Y3 |

## 处理/显示/外设

| 项 | 值 |
|---|---|
| 面板 | `csot_nt36536_144hz_vid`（`ro.boot.lcd_info`），13" 3504×2190 144 Hz |
| 触控 | 内核模块 `nvt_touch.ko`、`goodix_ts.ko`（另有 `atmel_mxt_ts.ko`） |
| Wi-Fi/BT | WCN7750（`qca_cld3_wcn7750.ko`、`cnss2.ko` 等） |
| 音频 | 四扬声器，AudioReach 栈；功放/编解码模块在 `/vendor/lib/modules` |
| GPU | `msm_kgsl.ko`（KGSL 后端）+ `msm_drm.ko` |

## Bootloader / 分区

- 已解锁：`fastboot getvar unlocked` → `yes`；`current-slot` → `a`；`is-userspace` → `no`（原生 bootloader，非 fastbootd）
- 解锁前属性：`ro.boot.flash.locked=1`、`ro.boot.vbmeta.device_state=locked`、`ro.boot.verifiedbootstate=green`（解锁后需重启才会变）
- A/B 槽位，动态分区（super），关键分区：

| 分区 | 大小 | 说明 |
|---|---|---|
| boot_a | 0x6000000 (96 MB) | 内核 Image（header v4，当前 kernel_size=36,866,560，ramdisk=0，cmdline 为空） |
| init_boot_a | 0x800000 (8 MB) | 通用 ramdisk：stock 2,458,392 字节，**lz4-legacy** 压缩（magic `02214c18`） |
| vendor_boot_a | 0x6000000 (96 MB) | header v4；vendor ramdisk 9,313,633 字节 **lz4-legacy**；DTB 段 8,235,675 字节含 **19 个 FDT**；cmdline `video=vfb:640x400,bpp=32,memsize=3072000 bootconfig` |
| dtbo_a | 48 MB | 设备树 overlay |
| super | 0x580000000 (22 GB) | system/vendor/product/odm/system_ext/vendor_dlkm 等 |
| userdata | 0x14A1A53000 (~82.6 GB) | ext4/f2fs |
| vbmeta_a | 12 KB | AVB |

- bootconfig 在 kernel cmdline 中带到：`androidboot.hardware=qcom`、`ro.boot.*` 等，解锁后仍需保留 stock vbmeta。
- 运行时内核：`Linux 6.6.127-android15-8-ga8edae281283-ab15790107-4k`（Google GKI，Kleaf/clang r510928）。
- 官方镜像包 `D:\rom\TB376_ZUXOS_2.0.10.402_Tool\image\boot.img` 的内核串与设备运行版本**完全一致**（`6.6.127-android15-8-ga8edae281283-ab15790107-4k`）。
- 恢复通道：工作区有完整官方 QFIL 线刷包（`TB376_ZUXOS_2.0.10.402_Tool`，含 `运行我，刷机.bat` / `fh_loader.exe`）和 `image/` 下的 stock boot/init_boot/vendor_boot/dtbo/vbmeta，可用 fastboot 或 QFIL 救砖。

## GKI 内核对应关系（已核实）

- 内核版本里的 commit：`a8edae281283` → `a8edae2812837a035d831f52201cff4100b43aff`
- 在 `https://android.googlesource.com/kernel/common` 的 tag 列表中对应：
  - annotated tag `android15-6.6-2026-04_r20` 的 peeled commit，即 **`android15-6.6-2026-04_r21^{}`**
- 因此移植可直接复用 yupei 的 GKI 重建方案：`KERNEL_BRANCH=android15-6.6-2026-04_r21`，clang `r510928`，`gki_defconfig` + Linux 用户态 fragment；厂商 `.ko` 预编译模块不重编，只做 KMI/CRC 校验。

## 与小米 Pad 8（yupei）的异同

同：
- 同一 SoC 家族 SM8735（`sun` 平台）、同一代 Adreno 825、WCN7750 Wi-Fi/BT、GKI 6.6 header v4 镜像体系、A/B + 动态分区、lz4-legacy vendor ramdisk、AudioReach 音频框架、Qualcomm SSC 传感器。
- 因此 yupei 仓库的构建框架（extract-stock → GKI kernel → KMI 校验 → ALARM rootfs → initramfs → mkbootimg）与大部分用户态工具（Turnip/Zink、mutter/ffmpeg 补丁、qbootctl、pd-mapper、AudioReach）可作为移植基础。

异（需要 malbec 单独适配）：
- DTB/面板：联想是 13" 3504×2190 `csot_nt36536_144hz_vid`，小米是 3200×2136 另一块双 DSI 屏；`vendor_boot` 内 19 个 FDT 是联想的，必须**原样复用 stock vendor_boot/dtbo**，不能换 yupei 的。
- 触控：联想为 `nvt_touch`/`goodix_ts`，yupei 的 `yupei-touchd` 解码的是小米 THP 触控原始帧，协议不同，需要重写/适配。
- 音频：四扬声器（JBL），功放链路与 AudioReach 配置和 yupei（SIA91xx）不同，需要按联想 stock 配置生成。
- 电源/充电/按键/LED/传感器布局同样需要按 stock 设备树与 sysfs 路径核对。
- 联想未公开内核源码（和 yupei 一样只靠 GKI + 厂商预编译模块），所以任何内核改动都必须保持 KMI（不能动导出符号/结构体布局）。
