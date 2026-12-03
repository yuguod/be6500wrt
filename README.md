# BE6500wrt

京东云赵云 **BE6500**（`jdcloud_re-cs-06`）的 ImmortalWrt 云编译仓库，基于 [VIKINGYFY/immortalwrt](https://github.com/VIKINGYFY/immortalwrt)（`owrt` 分支）通过 GitHub Actions 自动编译。

## 设备信息

| 项目 | 值 |
|------|-----|
| 处理器 | Qualcomm **IPQ5322**（WiFi7，64 位） |
| 内存 | 1GB DDR4 |
| 闪存 | 128GB eMMC |
| 网口 | 4 × 2.5GbE |
| USB | USB 3.0 |
| 目标平台 | `qualcommbe` / `ipq53xx` |
| 设备 Profile | `jdcloud_re-cs-06` |

## 集成插件

- 科学上网：passwall、OpenClash
- IPTV 组播转 HTTP：rtp2httpd
- 内网穿透：ZeroTier、frp
- 其他：UPnP、自动重启、磁盘管理

## 使用方法

1. **Fork 本仓库**（或手动 push 到你的 GitHub）。

2. **开启 Actions**：进入仓库 `Settings -> Actions -> General`，确认 Workflow 权限为 `Read and write permissions`（用于自动发布 Release）。

3. **触发编译**：进入 `Actions` 页，选择 `Build BE6500 Firmware`，点击 `Run workflow` 手动触发；或等待每日 04:00（北京时间）自动编译。

4. **下载固件**：编译完成后，在 `Releases` 页或 `Actions` 的 Artifact 中下载。

## 目录结构

```
BE6500wrt/
├── .github/workflows/build-be6500.yml   # 云编译工作流
├── Config/IPQ53XX-BE6500.txt            # 赵云 BE6500 编译配置（种子）
├── Scripts/diy.sh                       # 自定义后处理脚本
├── feeds.conf.default                   # feeds 源配置
└── files/                               # 定制文件（打进固件）
    └── etc/
        └── uci-defaults/99-custom-init  # 首次启动初始化
```

## 刷机说明

赵云 BE6500 目前刷机需**拆机 + TTL 串口**，要点：

1. TTL 接线：GND-GND、TX-RX、RX-TX（交叉），波特率 115200。
2. 打断 U-Boot 密码：`jdqca`。
3. 先刷新版 U-Boot（旧版可能因 eMMC 支持问题启动失败）。
4. 刷完用 `cfdisk /dev/mmcblk0` 做大分区扩容。
5. 首次刷入**不要勾选保留配置**。

详细流程见恩山帖子 `thread-8496973`。

## 默认配置

- 管理 IP：`192.168.10.1`
- 用户名：`root`，默认无密码
- WiFi SSID：`JDCloud-2G` / `JDCloud-5G`（密码 `12345678`）

## 免责声明

本仓库仅供学习与个人自用。刷机有风险，请提前备份，因操作不当导致的变砖后果自负。
