#!/bin/bash
# ============================================================
# diy.sh - 在 make defconfig 之后、编译之前执行的自定义脚本
# 可用于：补充 sed 修改、注入额外文件、修正配置等
# ============================================================
set -e

echo "=== diy.sh 开始执行 ==="

# 示例：如需修改默认 IP（与 files/etc/config/network 冲突时，二选一）
# 注意：默认 IP 已在 files/etc/uci-defaults/99-custom-init 中设置，
#       如需在此用 sed 直接改 target 默认值，可取消注释：
# sed -i "s/192.168.1.1/192.168.10.1/g" package/base-files/files/bin/config_generate

# 示例：修改固件默认主机名
# sed -i "s/OpenWrt/BE6500/g" package/base-files/files/bin/config_generate

# 示例：调整内核版本（如需）
# echo "CONFIG_KERNEL_VERSION=6.18" >> .config

# ============================================================
# 中文语言包：对齐官方 CI Scripts/Settings.sh 第 29 行
# 官方顺序是 cat 配置 -> 追加 CONFIG_LUCI_LANG_zh_Hans -> make defconfig，
# defconfig 会自动把源码里可用的 luci-i18n-*-zh-cn 全部选中。
# 我们的 workflow 是先 defconfig 再跑本脚本，所以这里补完要再跑一次 defconfig。
# ============================================================
echo "CONFIG_LUCI_LANG_zh_Hans=y" >> ./.config
echo "CONFIG_PACKAGE_luci-i18n-base-zh-cn=y" >> ./.config
make defconfig

echo "=== 中文语言包配置检查 ==="
if grep -E "CONFIG_LUCI_LANG_zh_Hans|CONFIG_PACKAGE_luci-i18n-.*-zh-cn" .config; then
	echo "=== 中文语言包已写入 .config ==="
else
	echo "!! 警告：.config 中未找到中文语言配置"
fi

echo "=== diy.sh 执行完成 ==="
