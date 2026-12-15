# Local prebuilt rust (mirrors CloseWRT-CI prepare-rust.sh / rust-prebuilt.mk)
# Use the system rustup toolchain instead of source-bootstrapping rustc.
CI_RUST_ROOT:=/root/.rustup/toolchains/stable-x86_64-unknown-linux-gnu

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
	ln -sfn "$(CI_RUST_ROOT)/bin/cargo" "$(STAGING_DIR_HOSTPKG)/bin/cargo"
	ln -sfn "$(CI_RUST_ROOT)/bin/rustc" "$(STAGING_DIR_HOSTPKG)/bin/rustc"
	ln -sfn "$(CI_RUST_ROOT)/bin/rustdoc" "$(STAGING_DIR_HOSTPKG)/bin/rustdoc"
endef

define Host/Uninstall
	rm -f $(addprefix $(STAGING_DIR_HOSTPKG)/bin/,cargo rustc rustdoc)
endef
