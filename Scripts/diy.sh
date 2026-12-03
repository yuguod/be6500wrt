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

echo "=== diy.sh 执行完成 ==="
