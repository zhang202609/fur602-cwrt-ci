# 由 scripts/prepare-rust.sh 生成，移植自 CloseWRT-CI（MIT）
# 跳过 OpenWrt 对 rust 源码的自举，直接链接 runner 的 rustup 工具链。

PKG_SOURCE:=
PKG_SOURCE_URL:=

define Host/Prepare
endef

define Host/Configure
endef

define Host/Compile
	"$(CI_RUST_ROOT)/bin/rustc" --version
endef

define Host/Install
	$(INSTALL_DIR) $(STAGING_DIR_HOSTPKG)/bin
	ln -sfn "$(CI_RUST_ROOT)/bin/cargo" $(STAGING_DIR_HOSTPKG)/bin/cargo
	ln -sfn "$(CI_RUST_ROOT)/bin/rustc" $(STAGING_DIR_HOSTPKG)/bin/rustc
	ln -sfn "$(CI_RUST_ROOT)/bin/rustdoc" $(STAGING_DIR_HOSTPKG)/bin/rustdoc
endef

define Host/Uninstall
	rm -f $(addprefix $(STAGING_DIR_HOSTPKG)/bin/,cargo rustc rustdoc)
endef
