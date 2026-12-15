#!/usr/bin/env bash
# ============================================================
#  FUR-602 CloseWRT 配方落地脚本
#
#  用法：
#    SRC=/path/to/wrt bash scripts/prepare.sh
#    （SRC 默认为 /mnt/build_wrt/wrt）
#
#  步骤：打补丁 -> 放 uci-defaults -> 放 luci-app-traffic
#        -> feeds -> config.seed -> 校验符号 -> rust 预编译
#  幂等：重复执行不会报错
# ============================================================

set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
RECIPE="$REPO_ROOT/recipe"
SRC="${SRC:-/mnt/build_wrt/wrt}"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '!! %s\n' "$*" >&2; exit 1; }

cd "$SRC" || die "源码目录不存在: $SRC"
[ -f rules.mk ] && [ -f scripts/feeds ] || die "$SRC 不是 OpenWrt 源码根目录"

# ---------- 1. 补丁 ----------
# feeds.conf.default 的改动由第 4 步覆盖为钉选版本，这里排除它以便重复执行
log "[1/7] 应用源码补丁（13 个文件；feeds.conf.default 由钉选文件覆盖）"
PATCH="$RECIPE/00-fur602-changes.patch"
if git apply --check --exclude=feeds.conf.default "$PATCH" 2>/dev/null; then
	git apply --exclude=feeds.conf.default "$PATCH"
	echo "ok"
elif git apply --check --reverse --exclude=feeds.conf.default "$PATCH" 2>/dev/null; then
	echo "补丁已应用过，跳过"
else
	die "补丁无法应用：源码提交需为 b69a0a5（openwrt-24.10-6.6）"
fi

# ---------- 2. uci-defaults ----------
log "[2/7] 放入 uci-defaults"
D=target/linux/mediatek/filogic/base-files/etc/uci-defaults
mkdir -p "$D"
install -m 0755 "$RECIPE/files/96-vnstat-ifaces" "$D/96-vnstat-ifaces"
install -m 0755 "$RECIPE/files/99-mtwifi-mac" "$D/99-mtwifi-mac"

# ---------- 3. luci-app-traffic ----------
log "[3/7] 放入 luci-app-traffic"
rm -rf package/luci-app-traffic
cp -a "$RECIPE/packages/luci-app-traffic" package/

# ---------- 4. feeds ----------
log "[4/7] 更新 feeds（钉选到 feeds.conf.default 中的提交）"
ENFORCE_FEED_PINS() {
	local type name src sha cur need_index=0
	while read -r type name src; do
		case "$type" in src-git|src-git-full) ;; *) continue ;; esac
		case "$src" in *\^*) ;; *) continue ;; esac
		sha=${src##*\^}
		[ -d "feeds/$name/.git" ] || continue
		cur=$(git -C "feeds/$name" rev-parse HEAD 2>/dev/null || true)
		if [ "$cur" != "$sha" ]; then
			echo "  feeds/$name: ${cur:0:12} -> ${sha:0:12}"
			git -C "feeds/$name" fetch --depth 1 origin "$sha" 2>/dev/null || \
				git -C "feeds/$name" fetch origin "$sha"
			git -C "feeds/$name" checkout -q -f "$sha"
			need_index=1
		fi
	done < feeds.conf.default
	if [ "$need_index" = 1 ]; then
		echo "  feed 目录被校正，重建索引"
		./scripts/feeds update -i -a
	fi
}
cp -f "$RECIPE/files/feeds.conf.default" feeds.conf.default
ENFORCE_FEED_PINS
./scripts/feeds update -a
./scripts/feeds install -a

# 校验每个 feed 的 HEAD 与钉选提交一致
while read -r type name src; do
	case "$type" in src-git|src-git-full) ;; *) continue ;; esac
	case "$src" in *\^*) ;; *) continue ;; esac
	sha=${src##*\^}
	actual=$(git -C "feeds/$name" rev-parse HEAD 2>/dev/null || true)
	[ "$actual" = "$sha" ] || die "feeds/$name 提交不符：actual=${actual:-无} expected=$sha"
done < feeds.conf.default
echo "所有 feed 已固定在 feeds.conf.default 指定的提交"

# ---------- 5. 配置 ----------
log "[5/7] 写入 .config 并 make defconfig"
cp -f "$RECIPE/files/config.seed" .config
make defconfig

# ---------- 6. 校验关键符号 ----------
log "[6/7] 校验关键符号"
grep -q '^CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_honor_fur-602=y' .config \
	|| die "设备符号丢失：CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_honor_fur-602"
grep -q '^CONFIG_PACKAGE_luci-app-traffic=y' .config \
	|| die "luci-app-traffic 被 defconfig 丢弃（检查 package/luci-app-traffic）"
grep -q '^CONFIG_PACKAGE_vnstat2=y' .config \
	|| die "vnstat2 被 defconfig 丢弃"
grep -qx '# CONFIG_MTK_WHNAT_SUPPORT is not set' .config \
	|| die "CONFIG_MTK_WHNAT_SUPPORT 必须关闭（MT7981 单 DMA）"
grep -q '^CONFIG_CCACHE=y' .config || echo "提示：ccache 未开启"

# ---------- 7. rust 预编译 ----------
log "[7/7] 配置 rust 预编译工具链"
bash "$REPO_ROOT/scripts/prepare-rust.sh"

cat <<'EOF'

== 准备完成：
   .config 已就绪，rust 已切换为 runner 预编译工具链。
   下一步：make download -j$(nproc) && make -j$(nproc) V=s
EOF
