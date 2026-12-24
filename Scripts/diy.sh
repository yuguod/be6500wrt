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
# Docker 提升为一级菜单（2026-12-10 起，2026-12-11 修正）
# 目标：LuCI 顶部一级菜单出现 "Docker"，不再藏在"服务"下面。
#
# 关键：新版 ImmortalWrt LuCI（master / 25.12+）的 dockerman 已不是 Lua controller，
#   而是 JSON 菜单定义 + ucode：
#   - 菜单: root/usr/share/luci/menu.d/luci-app-dockerman.json
#     一级项 key = "admin/services/dockerman"，title = "Dockerman JS"（界面显示的 dockermanJS）
#   - controller: ucode/controller/docker.uc（HTTP streaming，与菜单路径无关）
#   所以必须改 JSON 才能提一级 + 改显示名；旧 Lua controller 补丁对这版无效。
#
# 本补丁按优先级处理，命中即停：
#   A) 新版 JSON menu.d —— 改 key 前缀 + title（当前主用，run37 日志证明生效路径）
#   B) 旧版 Lua controller —— 保留兼容，防止 feed 回退到 openwrt-24.10
# minimal 模式无该包则全部跳过，不报错。
# ============================================================
DOCKER_MENU="feeds/luci/applications/luci-app-dockerman/root/usr/share/luci/menu.d/luci-app-dockerman.json"

if [ -f "$DOCKER_MENU" ]; then
  # A) 新版：34 处 admin/services/dockerman（含所有子项/action path）统一提到 admin/docker
  sed -i 's#admin/services/dockerman#admin/docker#g' "$DOCKER_MENU"
  # 显示名 Dockerman JS / Docker 等统一为 Docker（纯字符串，避免语言包翻译）
  sed -i 's#"title": "Dockerman[^"]*"#"title": "Docker"#g' "$DOCKER_MENU"
  # 顶层 order 修正（2026-12-24）：原 JSON 里是字符串 "60"，而 dispatcher.uc 的
  # schema 是 order:'int'，type("60")!='int' 会被丢弃 → 前端 ui.menu.getChildren
  # 回退默认 1000，正好排在"退出"(999) 后面（实测现象：退出在 Docker 前面）。
  # 改成数值 70：在"网络"(60) 之后、"退出"(99999) 之前，成为一级菜单最后一个业务项。
  sed -i 's#"order": "60"#"order": 70#' "$DOCKER_MENU"
  echo "=== Docker 一级菜单补丁已应用(JSON menu.d) -> $DOCKER_MENU ==="
  grep -n '"admin/docker"' "$DOCKER_MENU" | head -3 || echo "!! 警告：未命中一级菜单 key，需检查 JSON 结构"
  grep -n '"title": "Docker"' "$DOCKER_MENU" | head -3 || echo "!! 警告：未命中 title"
  grep -n '"order": 70' "$DOCKER_MENU" | head -2 || echo "!! 警告：未命中 order 数值修正"
else
  # B) 旧版兼容：Lua controller
  DOCKER_CTRL=""
  for p in \
    "feeds/luci/applications/luci-app-dockerman/luasrc/controller/dockerman.lua" \
    "feeds/luci/applications/luci-app-dockerman/lua/luci/controller/dockerman.lua"; do
    if [ -f "$p" ]; then DOCKER_CTRL="$p"; break; fi
  done
  if [ -n "$DOCKER_CTRL" ]; then
    sed -i 's/{"admin", "services", "dockerman"/{"admin", "docker"/g' "$DOCKER_CTRL"
    sed -i 's/_("Docker[^"]*")/"Docker"/g' "$DOCKER_CTRL"
    echo "=== Docker 一级菜单补丁已应用(Lua controller) -> $DOCKER_CTRL ==="
    grep -n 'entry({"admin", "docker"}' "$DOCKER_CTRL" | head -3 || echo "!! 警告：未命中一级菜单 entry，需检查 controller 结构"
  else
    echo "=== 未找到 dockerman 菜单定义（JSON/Lua 均无，可能 minimal 模式无此包），跳过一级菜单补丁 ==="
  fi
fi

# ============================================================
# "退出" 固定为一级菜单最后一项（2026-12-24 起）
# 前端 ui.menu.getChildren 按 order 升序排序，未设 order 的节点回退默认 1000；
# luci-base 默认给 admin/logout 的 order=999，因此任何没写 order 的顶层菜单
# 都会排到"退出"后面。这里把"退出"的 order 提到 99999，保证以后新增任何
# 一级菜单（order ≤ 99998 即可）都不会排到退出后面。
# ============================================================
LUCI_BASE_MENU="feeds/luci/modules/luci-base/root/usr/share/luci/menu.d/luci-base.json"
if [ -f "$LUCI_BASE_MENU" ]; then
  sed -i 's#"order": 999,#"order": 99999,#' "$LUCI_BASE_MENU"
  echo "=== 退出菜单 order 已提升为 99999（固定最后）==="
  grep -n '"order": 99999' "$LUCI_BASE_MENU" | head -2 || echo "!! 警告：未命中 logout order，需检查 luci-base menu.d 结构"
else
  echo "=== 未找到 luci-base menu.d，跳过退出 order 调整 ==="
fi

# ============================================================
# shadowsocks-rust 编译修复（2026-12-24，对应 Run #41 失败）
# 上游 immortalwrt/packages 于 2026-12-23 "Merge Official Source" 后，
# net/shadowsocks-rust 的 Makefile 改为 cargo-vendor-github：
#   从 OpenWrt 镜像下载 shadowsocks-rust-1.24.0-vendor.tar.zst 并校验 PKG_HASH。
# 但各镜像目前全部缺该文件（sources.openwrt.org / immortalwrt 均 404/403），
# download.pl 回退本地 cargo vendor 生成，生成结果哈希与上游 PKG_HASH 不一致：
#   expected 27ab5b2afac5...  got 542396b6facd...
# 导致 package/feeds/packages/shadowsocks-rust/compile 失败。
# 处理：把 PKG_HASH 设为 skip（download.pl / gen-cargo-vendor-tarball.sh 均支持
# skip），允许使用本地生成的 vendor 包继续编译。上游镜像补齐该文件后本段可移除。
# ============================================================
SS_RUST_MK="feeds/packages/net/shadowsocks-rust/Makefile"
if [ -f "$SS_RUST_MK" ] && grep -q 'cargo-vendor' "$SS_RUST_MK"; then
  sed -i 's|^PKG_HASH:=.*|PKG_HASH:=skip|' "$SS_RUST_MK"
  echo "=== shadowsocks-rust PKG_HASH 已设为 skip（镜像缺 vendor 包兜底）==="
  grep -nE '^PKG_(SOURCE|SOURCE_PROTO|HASH):=' "$SS_RUST_MK" | head -6
  grep -q '^PKG_HASH:=skip' "$SS_RUST_MK" || echo "!! 警告：PKG_HASH 未改为 skip，需检查 Makefile 结构"
else
  echo "=== 未命中 shadowsocks-rust cargo-vendor Makefile（结构可能已变），跳过 ==="
fi

echo "=== diy.sh 执行完成 ==="
