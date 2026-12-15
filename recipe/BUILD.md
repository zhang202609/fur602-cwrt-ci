# 荣耀 FUR-602 固件编译手册

面向 ClosedWRT-CI 配方（闭源 `mt_wifi` `7.6.6.1` + Linux `6.6.x`）的可复现编译流程。
本文对应交付固件 **v5**（含 `luci-app-traffic` + `vnstat2`，上游基线 `b69a0a5`）。

---

## 1. 设备信息

| 项目 | 值 |
|---|---|
| 型号 | 荣耀 FUR-602（HONOR FUR-602） |
| SoC | MT7981B（Cortex-A53 ×2） |
| 交换芯片 | MT7531（5 口千兆，DSA 驱动） |
| 无线 | MT7976（2.4G + 5G，DBDC 单芯片） |
| Flash | 128 MB SPI-NAND，114M 分区布局 |
| 镜像格式 | `bin`（UBI），`IMAGE_SIZE := 116736k` |
| 默认管理地址 | `192.168.10.1` |
| 默认 WiFi | `CWRT-2.4G` / `CWRT-5G`，`12345678` |

UBI 参数：`UBINIZE_OPTS := -E 5`、`BLOCKSIZE 128k`、`PAGESIZE 2048`、`KERNEL_IN_UBI 1`。

---

## 2. 编译环境

Ubuntu 22.04 / Debian 12，建议 **8 核 + 16 GB 内存 + 40 GB 磁盘**（首次全量约 25–35 分钟，含 rust）。

```sh
sudo apt update
sudo apt install -y build-essential clang flex bison g++ gawk gcc-multilib g++-multilib \
  gettext git libncurses-dev libssl-dev python3-distutils rsync unzip zlib1g-dev \
  file wget libelf-dev ecj fastjar java-propose-classpath
```

不要用 root 以外的低权限用户跑，`feeds` 里有需要写 `staging_dir` 的步骤。

---

## 3. 取源码

```sh
git clone -b openwrt-24.10-6.6 \
  https://github.com/Yuzhii0718/immortalwrt-mt798x-6.6-padavanonly.git fur602
cd fur602
```

> 仓库名里带 `-6.6`，但 `2410` 分支其实是 5.4 内核。**必须用 `openwrt-24.10-6.6`**，
> 这个分支才是 6.6 内核（随上游滚动；本版基于 `b69a0a5`，内核 6.6.164）。

---

## 4. 应用改动

> **懒人通道**：`./apply.sh /path/to/fur602` 会一次做完 4.1 + 4.2 + 4.3，
> 且幂等（重复执行不会报错）。想看每一步做了什么就往下读。

### 4.1 打 patch（已跟踪文件）

```sh
git apply --stat /path/to/00-fur602-changes.patch     # 先看清单
git apply        /path/to/00-fur602-changes.patch     # 有 1 行 trailing whitespace 警告，可忽略
```

patch 覆盖 14 个文件，见第 6 节清单。

### 4.2 放 uci-defaults（patch 不含，因为上游没有这两个文件）

```sh
D=target/linux/mediatek/filogic/base-files/etc/uci-defaults
cp /path/to/files/96-vnstat-ifaces $D/
cp /path/to/files/99-mtwifi-mac    $D/
chmod +x $D/96-vnstat-ifaces $D/99-mtwifi-mac
```

### 4.3 放 luci-app-traffic 插件源码

```sh
rm -rf package/luci-app-traffic
cp -a /path/to/packages/luci-app-traffic package/
```

这个插件**不在 patch 里**，原因是上游 `.gitignore` 第 47 行有 `/package/*`，
未跟踪的 `package/` 目录被整体忽略，`git diff` 抓不到它。所以源码单独放在 `packages/` 下
（v5 对应 `1.0.3`）。

放完可以用 `git status --porcelain --ignored | grep luci-app-traffic` 确认，
或者直接看 `make menuconfig` → LuCI → Applications 里有没有它。

> 想装得更新一点，也可以 `git clone https://github.com/shb110119/luci-app-traffic.git package/luci-app-traffic`，
> 但新版本可能改名或改依赖，与本文的 `config.seed` 不一定对得上。要复现 v5 请用包内这份。

---

## 5. 配置与编译

### 5.1 feeds

```sh
cp /path/to/files/feeds.conf.default .
./scripts/feeds update -a
./scripts/feeds install -a
```

`feeds.conf.default` 相比上游多了三个源：`passwall2`、`passwall_packages`、`istore`。

> **可复现版本**：`files/feeds.conf.default` 里 7 个 feed 均写成 `url^<commit>`（源自 v5 的
> `feeds.buildinfo`），`scripts/feeds` 会直接 checkout 该提交且不再 pull；`../scripts/prepare.sh`
> 还会逐个核对 HEAD。若想跟随上游最新，把 `^<commit>` 改回 `;分支名` 即可，但产物不再可复现。

### 5.2 配置

```sh
cp /path/to/files/config.seed .config
make defconfig
```

`config.seed` 就是 v5 的完整 `.config`（约 8800 行），直接覆盖即可，包含：

- 目标：`mediatek` / `filogic`，设备 `honor_fur-602`
- 包：`luci-app-homeproxy`、`luci-app-passwall2`、`luci-app-openclash`、`luci-app-store`、
  `luci-app-mtwifi-cfg`、`luci-app-turboacc-mtk`、`luci-app-eqos-mtk`、`luci-app-traffic`、`vnstat2`
- 主题：`luci-theme-vantage`（默认）、`argon`、`bootstrap`
- **`# CONFIG_MTK_WHNAT_SUPPORT is not set`** ← 必须保持关闭，见第 7 节

### 5.3 rust（可选，强烈建议）

上游 `feeds/packages/lang/rust` 会从源码自举 `rustc`，单核要 1 小时以上。
用系统 rustup 的预编译工具链可以省掉这一步：

```sh
# 先装一个可用的 rust
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
. "$HOME/.cargo/env"

# 套用加速脚本（注意改里面的 CI_RUST_ROOT 路径）
cp /path/to/files/ci-prebuilt.mk feeds/packages/lang/rust/
sed -i "s|^CI_RUST_ROOT:=.*|CI_RUST_ROOT:=$HOME/.rustup/toolchains/stable-x86_64-unknown-linux-gnu|" \
  feeds/packages/lang/rust/ci-prebuilt.mk

grep -q ci-prebuilt feeds/packages/lang/rust/Makefile || \
  sed -i '/^\$(eval \$(call HostBuild))/i include ./ci-prebuilt.mk' \
  feeds/packages/lang/rust/Makefile
```

### 5.4 编译

```sh
make -j$(nproc) V=s 2>&1 | tee build.log
```

内存 ≤ 8 GB 时把 `-j$(nproc)` 降成 `-j4`，否则 `gcc` 会被 OOM kill，
表现为日志突然断掉、没有 `Error`。

---

## 6. 改了哪些、为什么

| 文件 | 改动 | 原因 |
|---|---|---|
| `target/linux/mediatek/dts/mt7981b-honor-fur-602.dts` | `gmac0` 绑 `0x24`、`gmac1` 绑 `0x2a`；`&hnat` 使能；`switch` 端口重排为 `port0=wan`、`port1..3=lan1..3`；`&wifi` 加 `band@0/1` | 以太网 MAC 与机身标签一致；WAN 口是 `port0`（实测 `bridge fdb` 确认） |
| `target/linux/mediatek/filogic/base-files/etc/board.d/02_network` | fur-602 单独分支：`ucidef_set_interfaces_lan_wan "lan1 lan2 lan3" wan` | 上游把它和十几个机型塞在同一个 `... eth1` 分支，WAN 指向不存在的内置 PHY |
| `target/linux/mediatek/image/filogic.mk` | `DEVICE_MODEL := FUR-602`；`DEVICE_PACKAGES := kmod-mt_wifi mtwifi-cfg wifi-dats` | 原模板是 `A10` + 开源 `kmod-mt7915e`，要换成闭源无线栈 |
| `target/linux/mediatek/filogic/config-6.6` | 追加 `CONFIG_NET_MEDIATEK_HNAT=m` | 否则 `mtk_eth_soc.c` 报 `HIT_BIND_FORCE_TO_CPU` 等符号未定义 |
| `feeds.conf.default` | 加 `passwall2` / `passwall_packages` / `istore` | 需要 PassWall2 与 iStore |
| `package/base-files/files/bin/config_generate` | 默认 IP `192.168.6.1` → `192.168.10.1`；hostname `ImmortalWrt` → `CWRT` | 出厂默认值 |
| `package/mtk/applications/mtwifi-cfg/files/mtwifi.sh` | SSID 改 `CWRT-2.4G/5G`；默认加密 `psk2+ccmp` / `12345678` | 出厂即开加密，避免裸奔 |
| `package/mtk/drivers/mt_wifi/Makefile` | 去掉 `mtk_warp_proxy.ko`、`kmod-warp` 依赖 | 该模块在 6.6 上编不过，且非必需 |
| `.../mt_wifi/src/mt_wifi_ap/Makefile` | 注释 `PRE_CAL_TRX_SET1/2_SUPPORT` | 6.6 树里没有预校准镜像 blob |
| `.../embedded/common/eeprom.c` | 顶部 `#define DISABLE_PRECAL_IMAGE_LOAD`；删除残缺的 `RTMPGetMacFromDT()` | 前者解决预校准加载；后者引用了**从未定义**的 `mt_wifi_get_band_mac()`，会链接失败 |
| `.../embedded/mcu/andes_mt.c` | 补 `PRECALPART_OFFSET` 兜底宏 | 芯片头文件在新内核里不再导出该宏 |
| `.../embedded/common/sniffer_radiotap.c`、`os/linux/rt_profile.c` | `netif_rx_ni()` → `netif_rx()` | 6.6 移除 `netif_rx_ni()` |
| 新增 `99-mtwifi-mac` | 按 `eth0` MAC 派生并写入 `dat` 的 `MacAddress=` | 闭源驱动只读 eeprom `0x04`，两个 band 共用基址 |
| 新增 `96-vnstat-ifaces` | 预置 vnstat 监控 `eth0` / `wan` / `br-lan` | 否则 `luci-app-traffic` 下拉为空 |
| 新增 `package/luci-app-traffic` | 流量统计插件 `1.0.3`（含 `98-vnstat-persist`） | 实时曲线 + vnStat 历史；纯资源包，`PKGARCH:=all`，不含 C 代码 |
| 新增 `.../patches/041-fix-saeinstance-entry-prototype.patch` | 给 `sae.h` 补 `delete_saeinstance_entry()` 原型 | 上游 022 安全补丁只定义未声明，本配方开了 `CONFIG_MTK_WPA3_SUPPORT=y` 会因隐式声明报错 |

---

## 7. 已知坑

### 7.1 `CONFIG_MTK_WHNAT_SUPPORT` 必须关闭

MT7981 是**单 DMA** 芯片，无线硬件 NAT 需要 DMA1，而 `woe_mt7981.h` 引用的 DMA1 符号不存在。
打开后 `mt_wifi` 编译报：

```
error: 'MTK_WDMA1_BASE' undeclared
```

在 `.config` 里：

```
# CONFIG_MTK_WHNAT_SUPPORT is not set
```

保存后 `make defconfig` 再编，不要手动 `echo` 追加（会被 Kconfig 覆盖）。

### 7.2 `wpad` 冲突

`mt_wifi` 自带 hostapd，和 `wpad-basic-mbedtls` 抢 `hostapd` 二进制，打包时报冲突。保持：

```
CONFIG_PACKAGE_wpad-basic-mbedtls is not set
CONFIG_PACKAGE_wpad-openssl=y
```

### 7.3 rust 自举过慢

见 5.3。不做加速的话，`make` 会卡在 `package/feeds/packages/rust/host/compile` 一小时以上，
不是死机。

### 7.4 国外源下载卡住

`boost`、`samba4`、`stuntman`、`kmod-ovpn-backports` 走 sourceforge / 官方源时经常只有十几 KB/s。
本配置里已移除 `stuntman-client`、`samba4-*`、`kmod-ovpn-backports`，需要时再 `opkg install`。

### 7.5 SSH / 沙箱断线导致中断

`make` 被 SIGHUP 杀掉后日志末尾没有 `EXIT=`。用 `tmux` 或 `nohup` 跑：

```sh
tmux new -s build
make -j$(nproc) V=s 2>&1 | tee build.log
```

断了重新进 `tmux attach -t build` 即可；再次 `make` 会增量继续。

### 7.6 插件源码没放 → 编译不报错，但固件里没菜单

`.config` 里写着 `CONFIG_PACKAGE_luci-app-traffic=y`，但如果 `package/luci-app-traffic`
不存在，`make defconfig` 会**静默删掉这个符号**（找不到包定义），然后照常编完，
进了系统才发现「状态」菜单下没有「网络流量」。

每次 `make defconfig` 之后检查一遍：

```sh
grep -cE "^CONFIG_PACKAGE_luci-app-traffic=y" .config    # 期望 1，0 就是漏了
ls package/luci-app-traffic/Makefile                    # 没有就回到 4.3
```

---

## 8. 验证产物

```sh
# 配置里插件确实被选中（漏放源码时这里会是 0）
grep -E "^CONFIG_PACKAGE_(luci-app-traffic|vnstat2)=y" .config

# dtb 里的端口标签与 MAC 绑定
dtc -I dtb -O dts build_dir/target-*/linux-mediatek_filogic/image-mt7981b-honor-fur-602.dtb \
  | grep -E 'label = "(lan|wan)|mac@[01]' -A3

# 包是否进 rootfs
grep -E "^Package: (luci-app-traffic|vnstat2|mt_wifi)" \
  build_dir/target-*/root-mediatek/usr/lib/opkg/status

# 产物
ls -lh bin/targets/mediatek/filogic/*honor*
```

期望 `label` 顺序为 `wan → lan1 → lan2 → lan3`，`mac@0` 指向 `macaddr@24`。

---

## 9. 刷机

| 文件 | 用途 |
|---|---|
| `*-squashfs-sysupgrade.bin` | LuCI「系统 → 备份/升级」上传，或 `sysupgrade -n` |
| `*-squashfs-factory.bin` | U-Boot 恢复 / 首次刷 |
| `*-initramfs-kernel.bin` | 内存运行，重启还原，用于救砖排查 |

跨固件来源（闭源 ↔ 开源）切换时**不要保留配置**。

---

## 10. 改用 GitHub Actions（CloseWRT-CI）

不想本地编译，可以套 [VIKINGYFY/CloseWRT-CI](https://github.com/VIKINGYFY/CloseWRT-CI)：

1. fork 一份，把本项目的 `.config` 片段并进 `Config/MT7981.txt` 与 `Config/GENERAL.txt`；
2. 把第 4 节的 patch 放到 workflow 的 `prepare` 步骤里 `git apply`；
3. 关键一行是设备符号，**必须带 `TARGET_DEVICE_` 前缀**：

```sh
echo "CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_honor_fur-602=y" >> .config
```

只写 `CONFIG_TARGET_mediatek_filogic_DEVICE_honor_fur-602=y` 不生效（多设备符号），
编出来只有默认机型。

---

## 11. 文件清单

```
apply.sh                       一键落地 4.1–4.3（可重复执行）
00-fur602-changes.patch        源码改动（git apply，14 个文件）
BUILD.md                       本手册
SHA256SUMS.txt                 校验和
files/
  mt7981b-honor-fur-602.dts    改后的设备树
  02_network                   改后的接口定义
  96-vnstat-ifaces             预置 vnstat 接口
  99-mtwifi-mac                无线 MAC 派生
  ci-prebuilt.mk               rust 预编译加速
  config.seed                  v5 完整 .config（8829 行）
  feeds.conf.default           额外 feed 源（passwall2 / istore）
  package-list.manifest        成品软件包清单（582 项），可逐条核对
packages/
  luci-app-traffic/            流量统计插件 1.0.3（patch 抓不到，单独放）
```

---

## 12. 仍未闭环的一点

`rax0`（5G）的 MAC 目前是 `2.4G 的基址 | 本地管理位`（`30:…:62` → `32:…:62`），
不是理想的 `…:63`。

原因：闭源驱动在 DBDC 下只有一份 `pAd->CurrentAddress`，`b1.dat` 的 `MacAddress`
不参与派生；上游 `eeprom.c` 里那段 `RTMPGetMacFromDT()` 本想从 DTS `band@1` 取值，
但它调用的 `mt_wifi_get_band_mac()` 在任何文件里都没有实现，留着会链接失败，所以被删了。

要做成 `…:62 / …:63`，需要在 `mt_wifi` 里自己实现该函数（`of_parse_phandle` 读
`/wifi/band@1` 的 `nvmem-cells`），或者改用开源 `mt76`（它原生按 `band@0/1` 取 MAC）。

---

## 13. 设备符号的两个坑

`.config` 里会同时出现这两行，属于正常：

```
# CONFIG_TARGET_mediatek_filogic_DEVICE_honor_fur-602 is not set
CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_honor_fur-602=y
```

生效的是**后者**（多设备符号）。如果 `make defconfig` 之后后者消失了，手动补回：

```sh
echo "CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_honor_fur-602=y" >> .config
make defconfig
```

验证是否选中：

```sh
grep -c "DEVICE_honor_fur-602=y" .config     # 期望 1
```
