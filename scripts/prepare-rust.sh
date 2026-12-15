#!/usr/bin/env bash
# ============================================================
#  把系统 rustup 的预编译工具链接进 OpenWrt 的 rust host 构建
#  移植自 VIKINGYFY/CloseWRT-CI .github/scripts/prepare-rust.sh（MIT）
#
#  执行目录：OpenWrt 源码根目录（需已执行 feeds install）
# ============================================================

set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RUST_FEED="$PWD/feeds/packages/lang/rust"
RUST_MAKEFILE="$RUST_FEED/Makefile"

die() { printf '!! %s\n' "$*" >&2; exit 1; }
[ -f "$RUST_MAKEFILE" ] || die "找不到 $RUST_MAKEFILE（feeds 未安装？）"

# rust 目标三元组（与 OpenWrt 构建系统保持一致）
RUST_TARGET=$(make --no-print-directory -s -f - TOPDIR="$PWD" ci-rust-target <<'MAKE'
include $(TOPDIR)/rules.mk
include $(TOPDIR)/feeds/packages/lang/rust/rust-values.mk
.PHONY: ci-rust-target
ci-rust-target:
	@printf '%s\n' '$(RUSTC_TARGET_ARCH)'
MAKE
) || true
[ -n "$RUST_TARGET" ] || RUST_TARGET=aarch64-unknown-linux-musl

# 定位 rustup
RUSTUP_BIN=$(command -v rustup || true)
if [ -z "$RUSTUP_BIN" ]; then
	for candidate in "$HOME/.cargo/bin/rustup" /usr/bin/rustup; do
		if [ -x "$candidate" ]; then RUSTUP_BIN=$candidate; break; fi
	done
fi
[ -n "$RUSTUP_BIN" ] || die "runner 上没有 rustup，请先安装 rust 工具链"
export PATH="$(dirname "$RUSTUP_BIN"):$PATH"

TOOLCHAIN=$(rustup show active-toolchain | awk '{print $1}')
printf 'Rust toolchain: %s\nRust target: %s\n' "$TOOLCHAIN" "$RUST_TARGET"

rustup target add --toolchain "$TOOLCHAIN" "$RUST_TARGET"
RUST_ROOT=$(rustup run "$TOOLCHAIN" rustc --print sysroot)
[ -d "$RUST_ROOT/lib/rustlib/$RUST_TARGET/lib" ] || die "rust target 未安装成功: $RUST_TARGET"
for tool in cargo rustc rustdoc; do
	[ -x "$RUST_ROOT/bin/$tool" ] || die "缺少 $RUST_ROOT/bin/$tool"
done

{
	printf '# 由 scripts/prepare-rust.sh 生成：使用系统 rustup 工具链\n'
	printf 'CI_RUST_ROOT:=%s\n\n' "$RUST_ROOT"
	cat "$SCRIPT_DIR/rust-prebuilt.mk"
} > "$RUST_FEED/ci-prebuilt.mk"

# 在 $(eval $(call HostBuild)) 之前引入，替换源码自举
grep -q '^include \./ci-prebuilt.mk$' "$RUST_MAKEFILE" || \
	sed -i '/^\$(eval \$(call HostBuild))$/i include ./ci-prebuilt.mk' "$RUST_MAKEFILE"
grep -q '^include \./ci-prebuilt.mk$' "$RUST_MAKEFILE" || die "无法把 ci-prebuilt.mk 接入 rust Makefile"

echo "Rust: $("$RUST_ROOT/bin/rustc" --version) -> $RUST_ROOT"
