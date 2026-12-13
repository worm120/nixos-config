# MacBookPro14,3 触摸条（T1/iBridge）诊断与恢复方案

- 机器：`nixos_mbp` = MacBookPro14,3（2017 15" 带 Touch Bar），板号 `Mac-551B86E5744E2388`
- 系统：NixOS 26.05，kernel 7.2.6，flake 在 `/etc/nixos`，host 配置 `hosts/nixos_mbp.nix`
- 写这份文档的日期：2026-12-13（只做了只读诊断，**没有动固件**）

---

## 1. 一句话结论

触摸条黑、摄像头不出、Touch ID 不可用，是**同一个故障**：T1/iBridge 的固件数据
（`EFI/APPLE/EMBEDDEDOS/`）已经不在这块盘的 ESP 上了，T1 每次上电找不到固件就停在
USB recovery（DFU）里。**驱动层现在做什么都没用**，必须先让固件回来。

## 2. 证据（本次实测）

| 检查 | 结果 | 含义 |
|---|---|---|
| `lsusb` / sysfs `idProduct` | `05ac:1281` "Apple Mobile Device (Recovery Mode)" | iBridge 在 DFU，正常应为 `05ac:8600` |
| DFU 序列号 | `CPID:8002 CPRV:10 CPFM:03 SCEP:01 BDID:12 ECID:...` | CPID 0x8002 = T1 芯片，确认是 iBridge 而非插着的 iPhone |
| USB 接口类 | `1-3:1.0` class `fe/01/02`（DFU）、`1-3:1.1` class `ff/51` | 只有 DFU + Apple 控制口，没有任何 HID 接口 |
| `/dev/hidraw*` | 不存在 | 触摸条/ALS 的 HID 通道根本没枚举出来 |
| `/sys/bus/hid/devices` | 空 | 同上 |
| `/boot/EFI/APPLE/` | 只有 `LOG/`，**没有 `EMBEDDEDOS/`** | 固件数据丢失，直接原因 |
| 分区 | 只有 `nvme0n1p1`(512M vfat, /boot) + `nvme0n1p2`(ext4, /) | 全盘 Linux，没有 macOS 分区可借 |
| 内核模块 | 有 `hid-appletb-kbd` / `hid-appletb-bl` / `appletbdrm` / `applespi` | 这些是 **T2**（05ac:8302）用的，对 T1 无效 |
| 键盘/触控板 | `Apple SPI Keyboard` / `Apple SPI Touchpad` 正常 | 说明 applespi 这条 SPI 通路没问题，坏的只是 T1 |
| 电池 | 0%，charging | 任何固件操作前必须 100% + 接电源 |

## 3. 为什么是这样

T1 没有自己的 boot ROM。macOS 会把固件写到 **Apple 自己的那个 EFI 分区**：
`EFI/APPLE/EMBEDDEDOS/combined.memboot`（+ `FDRData`、`version.plist`），Apple 的
固件在每次开机时把它加载进 T1。数据是按本机 ECID / 指纹传感器序列号签名的。

这台机器的 ESP 被装 Linux 时重建过（现在 512M、只有 systemd-boot + NixOS 内核），
Apple 的那份数据就没了 → T1 每次上电都停 iBoot recovery → 触摸条黑、摄像头和
Touch ID 一起失效（后两者的数据也在这份 EMBEDDEDOS 里）。

## 4. 不要浪费时间的路（已确认无效）

- **Apple Configurator revive/restore**：只支持 Apple Silicon 和 T2，Intel 从 2018 + iMac Pro 起才有。
- **`idevicerestore` 公开的 IPSW**：不存在 iBridge1,1 的可下载 restore 镜像。
- **从别的 Mac 拷 `EFI/APPLE`**：按 ECID 签名，Secure Enclave 会拒绝，而且会带别人的身份信息。
- **装 `tiny-dfr` / 调 `hid-appletb-*`**：那些是 T2 的，T1 的触摸条是 05ac:8600，永远匹配不上。
- **只装驱动**：iBridge 在 DFU 里没有 HID 接口，`apple_ib_tb` 连 probe 都进不去。

## 5. 方案 A（推荐）：`t1-revive` 让 T1 自己找 Apple 取签名数据

工具：https://github.com/niconistal/t1-revive （MIT，2026-09 起，14,3 上有一次干净 ESP 的成功记录）

原理：驱动 Apple 自己的 EmbeddedOS restore 协议，让芯片向 Apple 的 TSS / FDR 服务
要回本机专属的签名数据，boot 起 T1，把结果写回 ESP 的 `EFI/APPLE/EMBEDDEDOS/`。
**不绕过任何签名校验**，和一次 macOS reinstall 走的是同一套接口。
`regenerate` 本身是发行版中立的；只有它的"装包层"写死了 Arch，所以 NixOS 上要绕。

### 5.1 先解决网络：`gs.apple.com` 必须真的能连

**2026-12-13 实跑结论：`gs.apple.com` 必须直连，绝不能丢给节点。** 两端实测：

| 目标 | 结果 |
|---|---|
| 直连 `https://gs.apple.com/TSS/controller?action=2`（POST，带 Apple CA bundle） | **200 + `STATUS=…`**（TSS 正常应答） |
| 直连明文 `http://…` | 200 + `STATUS=98`（空 plist 的预期拒绝） |
| 经 `127.0.0.1:7890` → 东京节点 | **401 `Authorization Required`**（Akamai 把节点出口挡了，http/https 一样） |
| 境外 vantage（check-host.net，EU/IN/MD） | 200，`Server: Apple` |

教训：**401 不是“通了”**。第一版规则写成 `DOMAIN,gs.apple.com,PROXY` 是错的——libtatsu
连 6 个候选 URL（https/http × gs.apple.com / .akadns.net / .v.aaplimg.com）全都只拿到 401 墙，
报 `ERROR: Unable to send TSS request`，provision 直接失败。

现在的规则（两台机 `config.yaml` md5 一致）：

```yaml
  - "DOMAIN,gs.apple.com,DIRECT"
  - "DOMAIN,gs.apple.com.akadns.net,DIRECT"
  - "DOMAIN,gs.apple.com.v.aaplimg.com,DIRECT"
```

跑工具时再加 `NO_PROXY`（libtatsu 会自己换 http/https、还会撞 CNAME 变体，全都要绕开代理）：

```bash
sudo env https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890 \
  NO_PROXY=gs.apple.com,gs.apple.com.akadns.net,gs.apple.com.v.aaplimg.com \
  no_proxy=gs.apple.com,gs.apple.com.akadns.net,gs.apple.com.v.aaplimg.com \
  CURL_CA_BUNDLE=/home/zn/certs/apple-tss-bundle.pem \
  SSL_CERT_FILE=/home/zn/certs/apple-tss-bundle.pem \
  bin/t1-revive regenerate
```

#### 证书链（直连也一样要）

直连能握手，但校验会失败：链是
`CN=gs.apple.com` ← `CN=Apple Server Authentication CA` ← **自签的 `CN=Apple Root CA`**，
而 nixpkgs 的 cacert（nss-cacert 3.126）里一条 Apple 根都没有（`grep -c Apple` = 0）→
`error 60: self-signed certificate in certificate chain`。已备好：

```
~/certs/apple-root-ca.pem        1700B   只有 Apple 根
~/certs/apple-tss-bundle.pem     474KB   系统 CA + Apple 根
```

验证要“真应答”，不是状态码：

```bash
curl -s --noproxy '*' --cacert ~/certs/apple-tss-bundle.pem \
  -H 'Content-Type: text/xml' -d '<plist/>' \
  'https://gs.apple.com/TSS/controller?action=2'
# 期望 STATUS=98&MESSAGE=...（空请求的正常拒绝）；出现 401 = 撞上 Akamai 墙
```

重建 bundle（Apple 官网 `.cer` 从本网络下载 403，直接从握手链导更快）：

```bash
openssl s_client -showcerts -connect gs.apple.com:443 -servername gs.apple.com \
  </dev/null 2>/dev/null > chain.txt      # 直连即可，不需要 -proxy
# 拆出每张证书，取最后那张（depth=2，subject 含 CN=Apple Root CA），与系统 CA 拼接
cat /etc/ssl/certs/ca-certificates.crt apple-root-ca.pem > apple-tss-bundle.pem
```

### 5.2 在 NixOS 上把工具编出来

`build.sh` 会把 vendor 里 patch 过的 libimobiledevice 工具链编到 `prefix/`，依赖清单
（从脚本里读出来的）：`autoconf automake libtool pkgconf make cc patch` +
`libzip libusb1 openssl curl zlib readline`，全部在 nixpkgs 里。

**两个坑（2026-12-13 实际踩到，都已解决）：**

1. `nix shell` 不跑 setup hook → `pkg-config --exists libzip ...` 全部报缺库。要用
   `nix develop` + `mkShell`（`buildInputs` 会自动生成 `PKG_CONFIG_PATH`）。已备好
   `~/t1-shell.nix`（用 `/etc/nixos` 里那份 nixpkgs，库版本与系统一致）。
2. `build.sh` 自己 `export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig`，但 nix 的 pkg-config
   wrapper 会用 `PKG_CONFIG_PATH_x86_64_unknown_linux_gnu` **覆盖**它 → 编到第二个组件
   （libimobiledevice-glue）就报 `No package 'libplist-2.0' found`。解法是在外面把这个变量
   一起设上：

```bash
git clone https://github.com/niconistal/t1-revive ~/t1-revive && cd ~/t1-revive
nix develop --impure -f ~/t1-shell.nix -c bash -c \
  "export PKG_CONFIG_PATH_x86_64_unknown_linux_gnu=\$PWD/prefix/lib/pkgconfig:\$PKG_CONFIG_PATH; bash build.sh"
sudo LD_LIBRARY_PATH=$PWD/prefix/lib bin/t1-revive version    # 0.1.5 = prefix 可用
```

产物：`prefix/bin/{idevicerestore,irecovery,plistutil}` + `prefix/sbin/usbmuxd`（都是打过
T1 补丁的）。

### 5.3 `acpi_call`（`reset` 步骤要用）

`regenerate` 用 ACPI 的 `FRST` 方法把 T1 打回 recovery，靠 `acpi_call` 调（找不到 FRST 会
`exit 4`）。NixOS 没有 dkms，直接从系统 flake 里 build 然后 `insmod`，不用 rebuild/重启：

```bash
nix build --impure --no-link --print-out-paths --expr \
  'let f = builtins.getFlake "/etc/nixos"; in f.nixosConfigurations.nixos_mbp.config.boot.kernelPackages.acpi_call'
sudo insmod <out>/lib/modules/$(uname -r)/misc/acpi_call.ko
ls -l /proc/acpi/call        # 出现了就绪
# 实测一次 FRST（会把 T1 重置回 recovery，本来就要做）：
echo '\_SB.PCI0.XHC1.RHUB.ASOC.FRST' | sudo tee /proc/acpi/call; sudo cat /proc/acpi/call   # 0x0
```

**FRST 不在 DSDT 里，在 SSDT8**：`strings /sys/firmware/acpi/tables/DSDT | grep -c FRST` 会
给 0（第一次就是这么误判的）。用工具自己的 walker 扫全表才看得到：

```bash
sudo python3 ~/t1-revive/tools/acpi-method-path.py \
  /sys/firmware/acpi/tables/DSDT /sys/firmware/acpi/tables/SSDT*
# \_SB.PCI0.XHC1.RHUB.ASOC.FRST   (SSDT8)
```

（是否把 `acpi_call` 写进 `boot.extraModulePackages` 只影响下次开机的便利性；恢复本身不需要。）

### 5.4 按顺序跑

```bash
cd ~/t1-revive
sudo bin/t1-revive status                      # 只读：ESP 候选、T1 状态、FRST
sudo bin/t1-revive preflight                   # 只读；非 Arch 会报 2 个 package 层 NO，可忽略
sudo bin/t1-revive backup --to ~/t1-backup/t1-before.tar
sudo bin/t1-revive regenerate                  # provision→reset-1→personalize→reset-2→boot→stage→handover
```

实战用的是（非交互 + 只直连 TSS + 带 Apple CA）：

```bash
sudo env https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890 \
  NO_PROXY=gs.apple.com,gs.apple.com.akadns.net,gs.apple.com.v.aaplimg.com \
  no_proxy=gs.apple.com,gs.apple.com.akadns.net,gs.apple.com.v.aaplimg.com \
  CURL_CA_BUNDLE=/home/zn/certs/apple-tss-bundle.pem \
  SSL_CERT_FILE=/home/zn/certs/apple-tss-bundle.pem \
  bin/t1-revive regenerate --from provision --no-confirm
```

要点：

- **接电源**，人守在旁边；全程约 5 分钟、零重启。
- `--confirm-each` 每步都问；`--no-confirm` 全不问；`--demo` 干跑（但 provision 那步仍会
  真的跟 Apple 打交道，所以它不是“纯 dry run”）。
- 失败可续：`--from provision|reset-1|personalize|reset-2|boot|stage|handover`；provision 的
  结果留在 `/var/lib/t1-revive`，不用再跟 Apple 重新谈。
- 只有一个 ESP 且此前不含 `EFI/APPLE` 属于上游“未测试布局”；报 `ESP ambiguous` 就在
  `/etc/t1-revive/t1-revive.conf` 写 `T1R_ESP_DEV=/dev/nvme0n1p1`。本机没报，直接选了 /boot。
- 退出码 6 = `gs.apple.com` 不通 → 回到 5.1（多半是又被丢给代理了）。
- 想防睡眠：`systemd-inhibit` 在非交互 SSH 下会因 polkit 拒绝而直接不执行命令，改用
  `sudo systemctl mask sleep.target suspend.target`（本机这两个是 systemd 自带示例 symlink，
  mask 会失败，可忽略——机器是插电的）。

### 5.5 成功标志（本机 2026-12-13 实测结果）

```
/boot/EFI/APPLE/EMBEDDEDOS/
  combined.memboot   30667296 B
  FDRData              152816 B        ← 本机专属身份数据，来自 Apple FDR 服务
  version.plist           517 B
USB: 05ac:8600 iBridge                  ← 不再是 1281
/dev/hidraw0 /dev/hidraw1 出现；/sys/bus/hid/devices 有 0003:05AC:8600.0001/.0002
```

耗时：provision 126 s / reset-1 15 s / personalize 111 s / reset-2 15 s / boot 41 s /
stage 1 s / handover 0 s = **5 min 9 s**。

**立刻离线备份（已做，两份）：**

```bash
sudo tar -C /boot -cf ~/t1-backup/EFI-APPLE-$(date +%F).tar EFI/APPLE
sha256sum ~/t1-backup/EFI-APPLE-2026-12-13.tar
# e7f566f09a5616ed021357f162b0ba54418ab7bf6a9c5b08eb2b381d878bfa7a  (30 MB)
```

一份在机器 `~/t1-backup/`，一份已拉到桌面机 `~/t1-backup-offsite/`（sha256 相同）。
**这是 Apple 停签后唯一能救回触摸条/摄像头/Touch ID 的副本**，别再让它只躺在这块盘上。

## 6. 方案 B：装一次 macOS，让它自己重建固件

Apple 官方路径，成功率最高，但代价大：需要重新分区/腾空间、macOS 完成一次**完整首启**
（只进 Recovery 不行）才会写入本机的 EMBEDDEDOS/FDRData，之后立刻备份 `EFI/APPLE` 再回
Linux。**装 macOS 可能擦掉现有 NixOS**，动手前把 `/home` 和 `/etc/nixos` 备份出来。
两份成功记录都在 14,3 上，属于现实可行的 fallback。

## 7. 固件回来后：驱动 + 配置（这才是"配置 touchbar"）

T1 的触摸条**不是** T2 那种"宿主渲每一像素"的显示器，而是 iBridge 自己跑一套界面
（Esc / 亮度 / 键盘背光 / 媒体键），Linux 侧只是提供一个 USB HID 通道 + 参数。
所以需要的是 `apple-ibridge` 三件套，而**不是** `tiny-dfr`。

### 7.1 树外驱动

源码：https://github.com/roadrunner2/macbook12-spi-driver（`apple-ibridge/` 目录）

- `apple-ibridge`：USB 主驱动，把 iBridge 的两个 HID 接口接管过来
- `apple-ib-tb`：触摸条显示 + 触摸输入
- `apple-ib-als`：环境光传感器
- **不要**再编同仓库的 `applespi`：内核已有 in-tree 版本（本机正在用），编了会互相遮蔽

NixOS 里用 `kernelModuleMakeFlags` + `kernel.dev` 打成一个 derivation，挂到
`boot.extraModulePackages`。加载顺序：`apple-ib-tb` 依赖 `apple-ibridge` 先 probe。

### 7.2 必须知道的坑：`hid-sensor-hub` 会抢走触摸条接口

iBridge 暴露两个 HID 接口，启动时 generic 驱动两个都拿：

```
hid-generic    0003:05AC:8600.0001
hid-generic    0003:05AC:8600.0002
hid-sensor-hub 0003:05AC:8600.0002   <- 这个会一直占着
```

`apple-ibridge` 只抢回 `.0001`，`.0002`（触摸条 + ALS 的报文在这里）被
`hid-sensor-hub` 占着 → `appletb_probe()` 找不到设备 → **没有任何报错，屏幕就是黑的**。
把 `.0002` 解绑后重载 `apple-ib-tb` 才会亮：

```bash
sudo sh -c 'echo 0003:05AC:8600.0002 | tee /sys/bus/hid/drivers/hid-sensor-hub/unbind'
sudo rmmod apple_ib_tb && sudo insmod .../apple-ib-tb.ko
```

自检（两个接口都必须归 `apple-ibridge-hid`）：

```bash
for d in /sys/bus/hid/devices/*05AC*8600*; do
  printf '%s -> %s\n' "$(basename "$d")" "$(basename "$(readlink -f "$d/driver")")"
done
```

### 7.3 参数（写 HID 设备目录，不是 `/sys/module/.../parameters`，后者 0444 只读）

```bash
D=$(readlink -f /sys/bus/hid/devices/0003:05AC:8600.0001)
printf '%s' '1'  | sudo tee "$D/fnmode"        # 媒体键；按住 Fn 是 F1–F12
printf '%s' '-1' | sudo tee "$D/idle_timeout"  # 永不熄灭
printf '%s' '-1' | sudo tee "$D/dim_timeout"   # 永不调暗
```

`fnmode`：0=Esc+F1..F12 常显 / 1=媒体键(推荐) / 2=F 键 / 3=只有媒体键。
注意 `printf '%s' '-1'`，别写 `printf -1`（会被当选项）。

### 7.4 落地方式（systemd 单元，别用 modules-load.d）

- 这些模块**不要**放 `/etc/modules-load.d/`：一旦 wedged 会卡住 `sysinit.target`，
  登录界面永远不出现，只能强制断电。放在 `multi-user.target` 之后跑服务，失败最多是触摸条不亮。
- 用 `insmod` 而不是 `modprobe`，配合内核参数 `modprobe.blacklist=apple_ibridge,apple_ib_tb`
  留一个"不许早期自动加载"的闸门，由服务显式打开。
- 模块参数在加载时给：`insmod apple-ib-tb.ko fnmode=1 idle_timeout=-1 dim_timeout=-1`。
- 服务要幂等：先看模块是否已加载、`.0002` 归谁，再决定动作。

### 7.5 备选：`t1bridge`

https://github.com/standardagents/t1bridge — 现代方案，把触摸条渲染、摄像头（UVC + H.264）、
Touch ID（fprintd/PAM）都做了，还带可自定义 renderer。**但只发 Arch/Omarchy 的签名包
（systemd ≥256）**，NixOS 上要么从源码打包、要么放 Arch 容器里跑，工作量比 7.1 大得多。
Touch ID 在 14,3 上官方也只到"能注册、覆盖面未确认"。

## 8. 风险与注意事项

- `regenerate` 会**往 T1 里写新的工厂数据**，没有"撤销"，只能再跑一次或还原之前的
  `EFI/APPLE` 备份（这台机器目前没有可还原的备份）。
- 依赖 Apple 的 `swcdn.apple.com`（下固件包）和 `gs.apple.com`（TSS 签名），断网/被墙就停在
  provision/personalize；provision 结果有缓存，可以 `--from` 续跑。
- 电池现在 0%，务必先充满再接电源；中途断电最坏结果是 T1 仍停 recovery（不比现在更差）。
- 过程中会短暂重置 T1（ACPI `FRST`），屏幕可能闪一下，属正常。
- 成功后**第一件事**是离线备份 `EFI/APPLE`，第二件事才是装驱动。

## 9. 参考

- t1-revive（含 `docs/troubleshooting.md`、`docs/how-it-works.md`、`docs/firmware.md`）
  https://github.com/niconistal/t1-revive
- T1Bridge（触摸条/摄像头/Touch ID 用户态栈）https://github.com/standardagents/t1bridge
- apple-ibridge 三件套源码 https://github.com/roadrunner2/macbook12-spi-driver
- MacBookPro14,2 Arch Wiki（T1 与 T2 的区别、两种 USB 配置）https://wiki.archlinux.org/title/MacBookPro14,2
- 一份同类机器的工作记录（含 `hid-sensor-hub` 抢占、死锁细节）
  https://github.com/projectmushroom/macbookpro143-linux-fixes/blob/main/drivers/appleibridge/WORKING-RECIPE.md
