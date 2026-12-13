# T1 (iBridge) Touch Bar 驱动：apple-ibridge + apple-ib-tb

MacBookPro14,3 / iBridge `05ac:8600`。这家机器不是 T2：`tiny-dfr`、`appletbdrm`、
`hid-appletb-kbd`、`hid-appletb-bl` 全都只匹配 `05ac:8302`，对这台机器永远不会生效。
iBridge 自己跑界面（Esc / 亮度 / 键盘背光 / 媒体键），Linux 侧只需要 USB HID 通道 + 参数。

## 来源

- 上游：`github.com/roadrunner2/macbook12-spi-driver`
- commit：`ddfbc77`（2019-08-26，最后一版）
- 只编 `apple-ibridge` + `apple-ib-tb`：
  - `applespi` 会遮蔽内核 in-tree 版（键盘/触控板正在用），**不编**
  - `apple-ib-als`（环境光）撞上新 IIO API 编不过，且与触摸条无关，**不编**

## 为什么这里是预编译 .ko 而不是 nix derivation

外部模块要 `kernel.dev` 里那棵「配好的」内核树（要有 `include/config/auto.conf`、
`scripts/mod/modpost`、`Module.symvers`），而这台机器的 cache.nixos.org 直连只有 ~40 KB/s
（242 MiB 要一小时），代理只对 `curl` 有效——`nix` 的下载在 daemon 里做，`http_proxy` 传不进去
（NixOS 的 `/etc/systemd/system` 只读，加不了 drop-in）。手工把 NAR 拉下来之后，
`nix copy --from file://…` 又过不了 reference/签名校验，路径进不了 store DB。

所以这两个 `.ko` 是**在 `~/kdev`（同一内核 7.2.6 的构建树）里编出来的**，vermagic 与
`uname -r` 一致。代价：**内核升级后必须重新编**（见下）。

## 三个必需的补丁（kernel 6.x/7.x）

见 `0001-kernel-7.x.patch`：

1. `apple-ibridge.c`：`appleib_report_fixup()` 返回类型 `__u8 *` → `const __u8 *`
2. `apple-ibridge.c`：`struct acpi_driver` 删掉 `.owner`（6.x 起已移除）
3. `apple-ibridge.c` / `apple-ib-tb.c` / `apple-ib-als.c`：`.remove` 回调改成 `void` 返回

## 重新编译（内核升级后）

```bash
# 1) 拿与当前内核匹配的构建树（慢，见上；最快是 curl 走代理）
nix build --impure --no-link --print-out-paths --expr \
  'let f = builtins.getFlake "/etc/nixos"; in f.nixosConfigurations.nixos_mbp.config.boot.kernelPackages.kernel.dev'

# 2) 打补丁后编译（make/gcc 用系统的即可）
cd ~/macbook12-spi-driver
git checkout -- . && git apply /etc/nixos/apple-touchbar/0001-kernel-7.x.patch
make -C <kernel-tree>/lib/modules/$(uname -r)/build \
     M=$PWD obj-m="apple-ibridge.o apple-ib-tb.o" modules
modinfo ./apple-ib-tb.ko | grep vermagic     # 必须等于 uname -r

# 3) 覆盖这里的 .ko，然后
sudo nixos-rebuild switch --flake /etc/nixos#nixos_mbp
```

## 加载顺序（错一步就静默失败）

```
insmod apple-ibridge.ko        → .0001 自动重绑到 apple-ibridge-hid
把 0003:05AC:8600.* 里不是 apple-ibridge-hid 的接口 unbind 再 bind
insmod apple-ib-tb.ko fnmode=1 idle_timeout=-1 dim_timeout=-1   ← 必须最后
```

头号坑：`.0002` 默认被 `hid-sensor-hub` 抢走。抢走了**不报任何错**，屏幕只是黑的。
先 insmod tb 再绑接口、或者绑完接口不重载 tb，`appletb_probe()` 根本不跑，同样静默黑屏。
由 `apple-touchbar.service` 按这个顺序做（`multi-user.target` 之后，避免阻塞 `sysinit.target`）。

## 验收

```bash
sudo dmesg | grep -i touchbar                    # tb: Touchbar activated
ls /sys/bus/hid/devices/0003:05AC:8600.0001/     # 有 fnmode idle_timeout dim_timeout
for d in /sys/bus/hid/devices/0003:05AC:8600.*; do
  printf '%s -> %s\n' "$(basename $d)" "$(basename $(readlink -f $d/driver))"; done
# 两条都应是 apple-ibridge-hid
```

`apple-ib-touchbar` 是 apple-ibridge 的内部子驱动，**不会**出现在 `/sys/bus/hid/drivers/`；
`/sys/bus/platform/devices/apple-ib-als` 存在但没有 driver，都正常。

运行时调参数（写 HID 设备目录，不是 `/sys/module/.../parameters/`，后者只读）：

```bash
printf '%s' 1 | sudo tee /sys/bus/hid/devices/0003:05AC:8600.0001/fnmode
# 0=Esc+F1..F12  1=媒体键  2=F 键  3=只有媒体键
```
