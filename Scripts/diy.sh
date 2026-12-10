#!/bin/bash
# ============================================================
# diy.sh - 在 make defconfig 之后、编译之前执行的自定义脚本
# 可用于：补充 sed 修改、注入额外文件、修正配置等
# ============================================================
set -e

echo "=== diy.sh 开始执行 ==="

# ============================================================
# 编译标识（2026-12-10 起）：后台版本号显示编译日期，固件文件名带编译时间
# workflow 已设 TZ=Asia/Shanghai，date 取北京时间。
#
# 1) 后台版本号：把 VERSION_NUMBER 默认回退值 SNAPSHOT 改为 SNAPSHOT-YYYYMMDD。
#    影响 /etc/openwrt_release 的 DISTRIB_RELEASE 与 DISTRIB_DESCRIPTION，
#    以及 /etc/banner，LuCI 后台"系统状态"里显示的固件版本随之带日期。
#    保留 $(if ...) 结构，若 .config 显式设了 CONFIG_VERSION_NUMBER 则以它为准。
# 2) 固件文件名：用 IMG_PREFIX_EXTRA 注入 YYYYMMDD-HHMM，
#    例：immortalwrt-20261210-1245-qualcommbe-ipq53xx-jdcloud_re-cs-06-squashfs-factory.bin
# ============================================================
BUILD_DATE=$(date +%Y%m%d)
BUILD_STAMP=$(date +%Y%m%d-%H%M)
sed -i "s|VERSION_NUMBER:=.*SNAPSHOT)|VERSION_NUMBER:=\$(if \$(VERSION_NUMBER),\$(VERSION_NUMBER),SNAPSHOT-${BUILD_DATE})|" include/version.mk
sed -i "s|^IMG_PREFIX_EXTRA:=.*|IMG_PREFIX_EXTRA:=${BUILD_STAMP}-|" include/image.mk

echo "=== 编译标识：后台版本 SNAPSHOT-${BUILD_DATE} / 文件名前缀 ${BUILD_STAMP} ==="
grep -n "VERSION_NUMBER:=" include/version.mk || echo "!! 警告：版本号注入未命中"
grep -n "IMG_PREFIX_EXTRA:=" include/image.mk || echo "!! 警告：文件名前缀注入未命中"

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

# defconfig 会因 zh_Hans 把所有 zh-cn 语言包拉回，包括与 OpenClash 冲突的 argon-config。
# 这里在 defconfig 之后显式写成 =n（不能用注释：oldconfig 对“未设置”符号会取 Kconfig 默认值，
# 反而被 zh_Hans 重新拉回），确保主程序与语言包都不进固件。
sed -i 's/^CONFIG_PACKAGE_luci-app-argon-config=y/CONFIG_PACKAGE_luci-app-argon-config=n/' .config
sed -i 's/^CONFIG_PACKAGE_luci-i18n-argon-config-zh-cn=y/CONFIG_PACKAGE_luci-i18n-argon-config-zh-cn=n/' .config

echo "=== 中文语言包配置检查 ==="
if grep -E "CONFIG_LUCI_LANG_zh_Hans|CONFIG_PACKAGE_luci-i18n-.*-zh-cn" .config; then
	echo "=== 中文语言包已写入 .config ==="
else
	echo "!! 警告：.config 中未找到中文语言配置"
fi

echo "=== Argon config 关闭状态 ==="
grep -i "argon-config" .config || echo "(argon-config 已完全关闭)"

echo "=== Docker 配置检查 ==="
grep -E "CONFIG_PACKAGE_luci-app-dockerman|CONFIG_PACKAGE_dockerd|CONFIG_PACKAGE_docker=|CONFIG_PACKAGE_compose|CONFIG_PACKAGE_containerd" .config || echo "!! 警告：未找到 Docker 相关配置"

# ============================================================
# Docker 提升为一级菜单（2026-12-10 起）
# 目标：LuCI 顶部一级菜单出现 "Docker"，不再藏在"服务"下面。
# 说明：
#  - 官方 openwrt-24.10 的 controller 一级项路径是 {"admin","docker"}，
#    但显示名是 "Docker"；旧版/第三方源可能是 {"admin","services","dockerman"}。
#  - 本补丁兼容两种情况：先统一路径到一级，再把显示名强制为纯字符串 "Docker"
#    （不用 _() 包裹，避免中文语言包把它翻译掉）。
#  - diy.sh 在 feeds install 之后执行，controller 源码已就位；此处直接改源码，
#    编译进固件后即生效。minimal 模式若该包不存在则跳过，不报错。
# 路径候选：24.10 用 luasrc/，新版 LuCI 用 lua/luci/，两个都试。
# ============================================================
DOCKER_CTRL=""
for p in \
  "feeds/luci/applications/luci-app-dockerman/luasrc/controller/dockerman.lua" \
  "feeds/luci/applications/luci-app-dockerman/lua/luci/controller/dockerman.lua"; do
  if [ -f "$p" ]; then DOCKER_CTRL="$p"; break; fi
done

if [ -n "$DOCKER_CTRL" ]; then
  # 1) 路径归一化：services 下的 dockerman 提到一级（含全部子项路径一起改）
  sed -i 's/{"admin", "services", "dockerman"/{"admin", "docker"/g' "$DOCKER_CTRL"
  # 2) 显示名强制为 Docker：兼容 _("Docker") / _("Docker Container") 等写法
  sed -i 's/_("Docker[^"]*")/"Docker"/g' "$DOCKER_CTRL"
  echo "=== Docker 一级菜单补丁已应用 -> $DOCKER_CTRL ==="
  grep -n 'entry({"admin", "docker"}' "$DOCKER_CTRL" | head -3 || echo "!! 警告：未命中一级菜单 entry，需检查 controller 结构"
else
  echo "=== 未找到 dockerman controller（可能 minimal 模式无此包），跳过一级菜单补丁 ==="
fi

echo "=== diy.sh 执行完成 ==="
