# FUR-602 CloseWRT 云编译（GitHub Actions）

把荣耀 FUR-602（MT7981B + MT7531 + 闭源 `mt_wifi`）的 CloseWRT 流量统计版固件，
做成一键云编译：推送到 GitHub 后，在 Actions 页面点一下就会自动拉源码、打补丁、
配 feeds、编译、打包并发布 Release。

配方对应已交付的 **v5**（= `FUR602_CWRT_v4_traffic` 的全部特性：WAN 口重排、以太网 MAC 修正、
双频 MAC 派生、`luci-app-traffic` + `vnstat2`，再加上 12-13 上游的 10 个提交与 saenguine 安全修复）。

## 目录结构

```
.github/workflows/build.yml   GitHub Actions 工作流（手动触发）
scripts/
  prepare.sh                  打补丁 / 放文件 / feeds / .config / 校验 / rust 预编译
  prepare-rust.sh             用 runner 的 rustup 工具链替代源码自举
  rust-prebuilt.mk            rust host 构建的最小替代规则
  package.sh                  生成 3 个 zip + SHA256
recipe/
  00-fur602-changes.patch     14 个源码文件改动
  BUILD.md                    完整手工编译手册与排错
  README-firmware.md          随固件分发的说明（刷机方式、校验）
  files/
    config.seed               完整 .config（v5 实测通过，582 包）
    feeds.conf.default        7 个 feed 全部钉到提交（^commit），含额外源 passwall2 / passwall_packages / istore
    96-vnstat-ifaces          uci-defaults：预置 vnstat 接口
    99-mtwifi-mac             uci-defaults：双频 MAC 派生
    mt7981b-honor-fur-602.dts 设备树（同时随固件打包）
    package-list.manifest     成品包清单，可核对
   packages/luci-app-traffic/  流量统计插件 1.0.3（patch 抓不到，单独放）
```

## 用法

1. 在 GitHub 新建一个仓库（公开仓库的 Actions 分钟数不限；私有仓库免费 2000 分钟/月）。
2. 把本目录全部文件推上去（保持 `.github/workflows/build.yml` 路径不变）。
3. 打开仓库 **Actions → Build FUR-602 CloseWRT → Run workflow**：
   - `source_commit`：默认 `b69a0a5426ff34a993f25ae629ef6c391dd6fe30`（完整 40 位 SHA，本配方验证过的提交，**不要随意改**）
   - `version`：默认 `v5`，决定压缩包名与 Release 标签
   - `make_jobs`：默认 `4`（runner 4 核 16GB）
4. 等编译结束（首次约 1.5–3 小时，命中缓存后更快），在 **Releases** 下载，或在本次
   workflow 页面底部 **Artifacts** 下载。

产出：

| 压缩包 | 用途 |
|---|---|
| `FUR602_CWRT_<version>_traffic_sysupgrade.zip` | Web 后台升级 / `sysupgrade`，**日常升级用这个** |
| `FUR602_CWRT_<version>_traffic_factory.zip` | U-Boot 首次刷机 / 恢复 |
| `FUR602_CWRT_<version>_traffic_initramfs.zip` | initramfs 救砖 |

每个 zip 内含：固件 bin、`README.md`、`mt7981b-honor-fur-602.dts`、`SHA256SUMS.txt`。

## 工作流做了什么

1. 释放 runner 磁盘（删除 dotnet/android 等），安装编译依赖
2. 在 `/mnt/build_wrt/wrt` 拉取源码（`Yuzhii0718/immortalwrt-mt798x-6.6-padavanonly`，
   按 `source_commit` 深度 1 拉取），并移除源码里的国内镜像
3. 恢复工具链/ccache 缓存（按提交与配方哈希）
4. `scripts/prepare.sh`：
   - `git apply` 14 个文件补丁（含 `041-fix-saeinstance-entry-prototype.patch`）
   - 放入 `96-vnstat-ifaces`、`99-mtwifi-mac` 两个 uci-defaults
   - 放入 `luci-app-traffic` 1.0.3
   - 覆盖 `feeds.conf.default`（**7 个 feed 都钉到具体提交**），`feeds update -a && feeds install -a`，
     并逐个核对 HEAD 与钉选 SHA 一致
   - 写入 `config.seed`，`make defconfig`
   - 校验 4 个关键符号（设备、traffic、vnstat2、WHNAT 关闭），缺一个直接失败
   - 把 rust 切到 runner 预编译工具链（避免 1 小时以上的 rust 自举）
5. `make download -j4`（失败单线程重试）
6. `make -j4 V=s`（失败自动退回 `-j1 V=s` 继续，防 OOM）
7. `scripts/package.sh` 打包 3 个 zip，上传 Artifacts，并创建 Release

失败时本次运行的 **build-log** Artifact 会保留编译日志，便于定位。

## 可复现性：钉了什么、没钉什么

`recipe/files/feeds.conf.default` 里 7 个 feed 全部用 OpenWrt 的 `^<commit>` 语法钉死（与 v5 成品
`feeds.buildinfo` 完全一致），`scripts/feeds` 遇到 `^commit` 会直接 checkout 该提交且不再 `pull`：

| feed | 钉选提交 |
|---|---|
| packages | `e6b6f0a1f46e72d2c4973dac3909dca63f347a94` |
| luci | `cc142cd196d425d9f14f9c18f072913730b642ce` |
| routing | `6310a34d521da859ad577ab734afef85304c25d8` |
| telephony | `695f4f4a733dfaf10922d24bf9dbdfd509b8a6d4` |
| passwall2 | `47d9e2846ae5721525f2e36486469bc76d7a904f` |
| passwall_packages | `248d0b43f9d15b62394094fe99ed9b3db8819506` |
| istore | `a97ace34f2da358a015b094d326bba2697697f2e` |

再加上源码 commit、仓库内的 `00-fur602-changes.patch`、`config.seed`、`luci-app-traffic 1.0.3`
都随本仓库提交固定，`prepare.sh` 还会强制校验 feed HEAD，所以**源码与包定义层面是可复现的**：
任何时候重跑，输入完全一致。

仍有几处不是逐字节可复现的，按影响排序：

| 项 | 影响 | 现状 / 建议 |
|---|---|---|
| runner 镜像 | host gcc/binutils/rust 小版本随镜像每周更新，编出的二进制不保证逐字节相同（功能等价） | 已把 `runs-on` 固定为 `ubuntu-22.04`；要逐字节复现需改用固定 digest 的容器并锁 rust 版本 |
| `dl/` 源码包 | 内容由 feeds 里的 `PKG_HASH` 校验，上游重打包或链接失效会**明确报错**，不会静默换包 | 想长期离线复现，可把构建后的 `dl/` 目录归档（数 GB） |
| GitHub Actions 版本 | `actions/*@v4` 等 tag 会移动，只影响运行环境不影响固件逻辑 | 供应链要求高时改成 `@<40位SHA>` |
| C 编译器细节 | 目标工具链由同一套源码+host 工具链现场构建，host 变了产物会有微小差异 | 同上，属于"功能等价、非 bit-identical" |

升级到新提交时的正确做法：改 `source_commit`，重编一次后把
`bin/targets/mediatek/filogic/feeds.buildinfo`（OpenWrt 自动生成的钉选列表）整个贴回
`recipe/files/feeds.conf.default`，作为新的一组钉选提交。

## 配方要点（与手工编译一致）

- 目标 `mediatek/filogic`，设备 `honor_fur-602`，默认地址 `192.168.10.1`，hostname `CWRT`
- 默认 WiFi：`CWRT-2.4G` / `CWRT-5G`，密码 `12345678`
- `CONFIG_MTK_WHNAT_SUPPORT` 必须关闭（MT7981 单 DMA，否则 `MTK_WDMA1_BASE` 未定义）
- `wpad` 冲突：只保留 `wpad-openssl`，`wpad-basic-mbedtls` 保持关闭
- `luci-app-traffic` 不在 patch 里（上游 `.gitignore` 忽略 `package/*`），由 `prepare.sh` 单独拷入；
  若漏拷，`make defconfig` 会静默删掉符号、固件里没有菜单——所以第 6 步做了强制校验

## 常见问题

| 现象 | 原因 / 处理 |
|---|---|
| 第 1 步报「补丁无法应用」 | `source_commit` 不是验证过的提交。改回默认；换新提交需同步重生成补丁 |
| 拉取源码报 `couldn't find remote ref` | `source_commit` 必须填**完整 40 位 SHA**，短 SHA 无法 `git fetch --depth 1` |
| 编译到一半超时 | 免费 runner 单任务 6 小时上限，本工作流设 350 分钟。可把 `make_jobs` 调 4，或删减 `config.seed` 里的可选插件 |
| rust 卡很久 | 确认 `prepare-rust.sh` 执行成功（日志里有 `Rust toolchain: ...`） |
| 构建被 OOM kill | 日志突然中断无 Error。把 `make_jobs` 降到 2，工作流会自动 `-j1` 重试 |
| 改了 `config.seed` 后插件没了 | `make defconfig` 会删掉无包定义的符号；看 `prepare.sh` 第 6 步的报错 |
| 想本地跑同一套 | `SRC=/path/to/wrt bash scripts/prepare.sh`，剩下 `make download && make` |

## 刷机与升级

- v4 → v5 同分支同包集，可以勾「保留配置」；异常时 `sysupgrade -n` 干净重刷
- 闭源 ↔ 开源固件互刷**不要**保留配置
- 刷完地址 http://192.168.10.1，WiFi `CWRT-2.4G` / `CWRT-5G`（`12345678`）

更细的原理、排错和已知坑见 [`recipe/BUILD.md`](recipe/BUILD.md)。
