# malbec（小新 Pad Pro 13 / TB376FC）Linux 移植方案

目标：参考 `KoryoSony/arch-xiaomi-pad8`（yupei）的架构，在联想 TB376FC 上运行 **Arch Linux ARM**（GKI 内核自建 + ALARM rootfs），逐步打通显示/触控/Wi-Fi/蓝牙/音频/GPU。
前提：Bootloader 已解锁（已确认 `unlocked: yes`，slot `a`）。**刷机测试会擦除/覆盖 Android；恢复用工作区 QFIL 官方包或 fastboot 镜像。**

## 架构（与 yupei 相同）

```
ABL
 ├── boot.img        ← 我们重编的 GKI Image（cmdline 加 firmware_class.path、printk 等）
 ├── init_boot.img   ← 我们的 initramfs（busybox sh /init，lz4-legacy）
 ├── vendor_boot.img ← 保持 stock：联想 DTB（19 FDT）+ 第一级 vendor 模块 ramdisk
 ├── dtbo.img        ← 保持 stock
 ├── vbmeta.img     ← 保持 stock（解锁状态下接受未签名 boot/init_boot）
 └── userdata        ← ext4 Arch rootfs（fastboot 刷入稀疏镜像）
```

关键点（来自 yupei 移植笔记，全部适用）：
1. 内核用 Google GKI 对应 tag `android15-6.6-2026-04_r21` 重建；厂商 `.ko`（vendor_dlkm + vendor_boot ramdisk）不重编，用 `tools/check-kmi.py` 校验 CRC/符号，出现 mismatch 就说明 tag/配置不匹配。
2. initramfs 必须 lz4-legacy；vendor ramdisk 会被 bootloader 拼到我们 ramdisk 前面，`/init` 可直接加载 `/lib/modules` 里的第一级模块。
3. 模块加载需自己按 `modules.dep` 依赖闭包 + `softdep pre:` + cmdline 里的 `<module>.<param>=` 来做，不能用 `modules.load` 的顺序。
4. `fastboot boot` 只会替换内核，ramdisk 始终取 init_boot 分区 → 测试 initramfs 需要 `fastboot flash init_boot`。
5. USB gadget：`dwc3-msm` 需强制 peripheral（写 `/sys/.../*.ssusb/mode`），启动 ADSP 后才能稳定用 UDC。
6. GKI 缺 `DEVTMPFS/FHANDLE/AUTOFS/AF_ALG`，需用内核 fragment 打开（不改导出符号），不能开 user namespaces / SysV IPC / nftables。
7. 调试没串口：用 USB NCM gadget 起 `telnet 172.16.42.1` shell，或 pstore/ramoops 取 boot 日志。

## 与小米 Pad 8 需要重做的设备适配

| 子模块 | yupei 做法 | malbec 需要做的 |
|---|---|---|
| DTB/面板 | 复用小米 stock DTB，双 DSI split-scanout 补丁 + mutter 8bpc 补丁 | 复用**联想 stock DTB**；面板是 `csot_nt36536_144hz_vid` 13" 3504×2190，需重新确认 dual-DSI/DSC 模式与 `msm_drm` 下 KMS 行为 |
| 触控 | `yupei-touchd` 解码小米 THP 原始帧 | 联想是 `nvt_touch`（Novatek NT36536），从 stock HAL/内核接口抓取原始帧并重写解码/Linux 输入注入 |
| 音频 | AudioReach + SIA91xx 四喇叭 | 联想 JBL 四喇叭；需从 stock 提取 AudioReach/PAL/AGM 配置生成 device-config |
| 按键/LED/传感器/充电/背光 | `yupei-led`、`yupei-powerkey` 等按 sysfs 写 | 按联想 sysfs 路径与 LED/按键/传感器布局重新确认与改名（`/etc/yupei/*` → `/etc/malbec/*`） |
| Wi-Fi/BT | WCN7750：`hci_qca` 补丁 + cnss/qca_cld3 | 相同芯片，大概率可直接复用蓝牙补丁与固件路径，仍需实测 |
| GPU | Mesa Turnip（KGSL）+ Zink，Adreno 825 | 同 GPU，Mesa 补丁可复用 |

## 里程碑

- **M0 基线/救援**（完成）：设备信息、分区、内核 tag、官方恢复包确认；fastboot/adb 可用。
- **M1 内核 + 最小 initramfs**：
  - 在 Linux 构建环境用 `android15-6.6-2026-04_r21` 构建 GKI Image + 用户态 fragment；
  - 用 stock `.ko` 跑 KMI 校验；
  - 制作 busybox initramfs（lz4-legacy），加载第一级模块 + 强制 USB peripheral + NCM/telnet shell；
  - `fastboot flash boot/init_boot` 到 slot a 测试，见 USB shell 即成功；失败可随时刷回 stock `boot.img`/`init_boot.img`。
- **M2 Arch rootfs 启动**：ALARM aarch64 bootstrap → ext4（8G+ 自动扩到 userdata）→ initramfs 中 `switch_root` → systemd + USB SSH（`ssh alarm@172.16.42.1`）。移植 `init` 中模块加载、pstore 日志、flight recorder。
- **M3 显示与触控**：KMS/双 DSI 面板点亮、背光、sway/gnome 输出、联想触控解码注入。
- **M4 外设**：Wi-Fi/BT（WCN7750）、GPU（Turnip/Zink）、传感器、电池/充电、按键/LED、音频（AudioReach）。
- **M5 打包**：生成 `boot.img`/`init_boot.img`/`userdata.part*.img` + 安装脚本（校验 `product=malbec` 与解锁状态），并提供恢复说明。

## 当前构建环境缺口

本机是 Windows（无 Docker，WSL 被安全策略禁用），无法编译 arm64 Linux 内核/构建 ALARM rootfs。可选：
1. **GitHub Actions**（已连接 GitHub 账号 `DloveY0401`）：建一个仓库放移植工程 + workflow，用 `ubuntu-latest` 构建内核/镜像并上传 artifact，本机只负责 fastboot 刷写。需要你同意创建仓库（建议私有或公开均可，注意不要放个人固件敏感数据）。
2. **你提供一台 Linux 机器/虚拟机**：按 `docker/build-image.sh` 流程本地构建。

## 立即可以做的低风险步骤（待确认）

- 备份/确认恢复路径：保存当前 fastboot 变量与 stock 镜像位置；必要时先把 stock `boot_a`/`init_boot_a` 留在 `D:\rom\TB376_ZUXOS_2.0.10.402_Tool\image`。
- 搭移植工程骨架（从 yupei 仓库 fork/改造：`config.sh` 改 `DEVICE=malbec`、`KERNEL_BRANCH=android15-6.6-2026-04_r21`，`yupei`→`malbec` 命名与路径，保留待改的触控/音频占位）。
- 需要你确认：同意刷写测试镜像（仅 boot/init_boot，不动 super），以及选择构建渠道（GitHub Actions 或 Linux 机器）。
