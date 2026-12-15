# FUR-602 CloseWRT-CI v5（流量统计版 · 上游安全更新）

在 v4（WAN 端口重排、以太网 MAC 修正、2.4G/5G MAC、luci-app-traffic + vnstat2）基础上，
跟随上游更新重新编译。

## 上游变化

基线由 `e4a6d95`（2026-11-28）前移到 **`b69a0a5`（2026-12-13）**，共 10 个提交：

| 提交 | 内容 |
|---|---|
| `b69a0a5` | mtwifi: refresh patches for v7661 |
| `adf3a68` | mt_wifi: 修复 saenguine 漏洞（AP 侧 SAE/管理帧处理） |
| `ff1bbe0` | mt_wifi: 从 chasey-dev/immortalwrt-mt798x-rebase 导入补丁 |
| `17b3746` / `a39522c` | 内核 6.6.163 → **6.6.164**，刷新补丁 |
| `7e69ade` | generic: 回移 skbuff shared-skb BUG 修复 |
| `e92a4d1` | 补 EN8811H PHY 驱动 Debugfs 配置 |
| 其余 3 个 | mac80211: realtek 8822B EDCCA / USB TX report 修复 |

## 本地额外修改（上游未包含）

`package/mtk/drivers/mt_wifi/patches/041-fix-saeinstance-entry-prototype.patch`

上游 022 补丁在 `mgmt_entrytb.c` 中调用 `delete_saeinstance_entry()`，但只改了
`sae.c` 定义、漏了 `sae.h` 声明。本固件因 `CONFIG_MTK_WPA3_SUPPORT=y`（SAE 启用）
而编译失败，此补丁在 `sae.h` 补上函数原型。

## 保持不变的 FUR-602 适配

- DSA 端口重排：port0=wan，port1/2/3=lan3/lan2/lan1；gmac0=0x24（LAN MAC）、gmac1=0x2a（WAN MAC）
- 闭源 mt_wifi，`/etc/uci-defaults/99-mtwifi-mac` 派生双频 MAC
- `luci-app-traffic` 1.0.3 + `vnstat2` 2.12，预置接口与持久化（`96-vnstat-ifaces`）
- 默认 IP **192.168.10.1**

## 刷机

- **sysupgrade.bin**：Web 后台升级。v4 → v5 同分支同包集，可勾「保留配置」；若刷后异常再用 `sysupgrade -n` 干净重刷
- **factory.bin**：uboot 首次刷机
- **initramfs-kernel.bin**：临时启动 / 救砖

## 校验

见 `SHA256SUMS.txt`，`sha256sum -c SHA256SUMS.txt` 可核对。

## 对照

| 项 | v4 | v5 |
|---|---|---|
| 上游基线 | e4a6d95 | b69a0a5 |
| 内核 | 6.6.163 | 6.6.164 |
| 软件包数 | — | 582 |
| mt_wifi | 旧补丁集 | 含 saenguine 安全修复 |
