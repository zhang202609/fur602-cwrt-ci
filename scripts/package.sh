#!/usr/bin/env bash
# ============================================================
#  把编译产物打包成 3 个 zip（每个含 bin + README + DTS + SHA256）
#
#  环境变量：
#    SRC      源码根目录（默认 /mnt/build_wrt/wrt）
#    OUT      输出目录（默认 /mnt/build_wrt/upload）
#    VERSION  版本标识（默认 v5）
#    TAG      日期/构建标识（默认当前时间）
# ============================================================

set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SRC="${SRC:-/mnt/build_wrt/wrt}"
OUT="${OUT:-/mnt/build_wrt/upload}"
VERSION="${VERSION:-v5}"
TAG="${TAG:-$(TZ=Asia/Shanghai date +%y.%m.%d-%H.%M)}"

die() { printf '!! %s\n' "$*" >&2; exit 1; }

cd "$SRC" || die "源码目录不存在: $SRC"
BIN_DIR=bin/targets/mediatek/filogic
[ -d "$BIN_DIR" ] || die "找不到产物目录 $BIN_DIR"

SYS=$(ls "$BIN_DIR"/*squashfs-sysupgrade.bin 2>/dev/null | head -1 || true)
FAC=$(ls "$BIN_DIR"/*squashfs-factory.bin    2>/dev/null | head -1 || true)
INI=$(ls "$BIN_DIR"/*initramfs-kernel.bin    2>/dev/null | head -1 || true)
[ -n "$SYS" ] || die "缺少 squashfs-sysupgrade.bin"
[ -n "$FAC" ] || die "缺少 squashfs-factory.bin"
[ -n "$INI" ] || die "缺少 initramfs-kernel.bin"

README="$REPO_ROOT/recipe/README-firmware.md"
DTS="$REPO_ROOT/recipe/files/mt7981b-honor-fur-602.dts"
[ -f "$README" ] || die "缺少 $README"
[ -f "$DTS" ]    || die "缺少 $DTS"

rm -rf "$OUT"
mkdir -p "$OUT"

pack() {
	local kind=$1 bin=$2
	local name="FUR602_CWRT_${VERSION}_traffic_${kind}.zip"
	local stage
	stage=$(mktemp -d)
	cp "$bin" "$stage/"
	cp "$README" "$stage/README.md"
	cp "$DTS" "$stage/mt7981b-honor-fur-602.dts"
	( cd "$stage" && sha256sum "$(basename "$bin")" > SHA256SUMS.txt )
	( cd "$stage" && zip -q -j "$OUT/$name" "$(basename "$bin")" README.md SHA256SUMS.txt mt7981b-honor-fur-602.dts )
	rm -rf "$stage"
	unzip -tq "$OUT/$name" >/dev/null
	echo "  $name  $(du -h "$OUT/$name" | cut -f1)"
}

echo "== 打包 $VERSION ($TAG)"
pack sysupgrade "$SYS"
pack factory    "$FAC"
pack initramfs  "$INI"

{
	echo "FUR602 CloseWRT ${VERSION} traffic build ${TAG}"
	echo "source: ${SOURCE_REPO:-unknown} @ $(git rev-parse HEAD 2>/dev/null || echo unknown)"
	echo
	sha256sum "$OUT"/*.zip
} > "$OUT/SHA256SUMS.txt"

echo "== 完成，输出目录: $OUT"
ls -lh "$OUT"
