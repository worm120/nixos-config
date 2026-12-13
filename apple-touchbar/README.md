# T1 (iBridge) Touch Bar 驱动：apple-ibridge + apple-ib-tb

MacBookPro14,3 / iBridge `05ac:8600`。这台机器不是 T2：`tiny-dfr`、`appletbdrm`、
`hid-appletb-kbd`、`hid-appletb-bl` 全都只匹配 `05ac:8302`，对这台机器永远不会生效。
iBridge 自己跑界面（Esc / 亮度 / 键盘背光 / 媒体键），Linux 侧只需要 USB HID 通道 + 参数。

## 目录结构

```
/etc/nixos/apple-touchbar/
├── README.md                ← 本文件
├── src/                     ← 打补丁后的驱动源码（上游整棵，含不编的 als / applespi）
├── build.sh                 ← 内核升级后重编 .ko
├── apple-ibridge.ko         ← 预编译，随配置一起管理（git 里约 1.3 MB）
├── apple-ib-tb.ko
├── 0001-kernel-7.x.patch    ← 相对上游 ddfbc77 的完整 diff（src/ 里已应用）
└──（上层）/etc/nixos/apple-touchbar.nix   ← environment.etc + apple-touchbar.service
```

`build/`（中间文件）不入库。除这两个 `.ko` 与内核版本绑定外，其它都可复现。

## 来源

- 上游：`github.com/roadrunner2/macbook12-spi-driver`，commit `ddfbc77`（2019-08-26，最后一版）
- `src/` = 上游这棵树 + `0001-kernel-7.x.patch`（补丁已应用，可直接编）
- 只编 `apple-ibridge` + `apple-ib-tb`：
  - `applespi` 会遮蔽内核 in-tree 版（键盘/触控板正在用），**不编**
  - `apple-ib-als`（环境光）撞上新 IIO API 编不过，且与触摸条无关，**不编**

## 为什么这里是预编译 .ko 而不是 nix derivation

外部模块要 `kernel.dev` 里那棵「配好的」内核树（要有 `include/config/auto.conf`、
`scripts/mod/modpost`、`Module.symvers`），而这台机器的 cache.nixos.org 直连只有 ~40 KB/s
（242 MiB 要一小时），代理只对 `curl` 有效——`nix` 的下载在 daemon 里做，`http_proxy` 传不进去
（NixOS 的 `/etc/systemd/system` 只读，加不了 drop-in）。手工把 NAR 拉下来之后，
`nix copy --from file://…` 又过不了 reference/签名校验，路径进不了 store DB。

所以这两个 `.ko` 是**在同一内核 7.2.6 的构建树里编出来的**，vermagic 与 `uname -r` 一致。
代价：**内核升级后必须重编**（见下）。

## 三个必需的补丁（kernel 6.x / 7.x）

见 `0001-kernel-7.x.patch`：

1. `apple-ibridge.c`：`appleib_report_fixup()` 返回类型 `__u8 *` → `const __u8 *`
2. `apple-ibridge.c`：`struct acpi_driver` 删掉 `.owner`（6.x 起已移除）
3. `apple-ibridge.c` / `apple-ib-tb.c` / `apple-ib-als.c`：`.remove` 回调改成 `void` 返回

## 重新编译（内核升级后）

```bash
# 1) 拿与当前内核匹配的构建树（慢；用 curl 走代理手工拉 NAR 最快，见上节）
nix build --impure --no-link --print-out-paths --expr \
  'let f = builtins.getFlake "/etc/nixos"; in f.nixosConfigurations.nixos_mbp.config.boot.kernelPackages.kernel.dev'

# 2) 编译并自检 vermagic（产物直接覆盖本目录的两个 .ko）
cd /etc/nixos/apple-touchbar
sudo ./build.sh /nix/store/<...>-linux-7.2.6-dev/lib/modules/$(uname -r)/build

# 3) 生效
sudo nixos-rebuild switch --flake /etc/nixos#nixos_mbp
```

`build.sh` 只编 bridge + tb，中间文件丢进 `build/`（不入库），最后用 `modinfo` 校验
vermagic 必须等于 `uname -r`。

## 加载顺序（错一步就静默失败）

```
insmod apple-ibridge.ko        → .0001 自动重绑到 apple-ibridge-hid
把 0003:05AC:8600.* 里不是 apple-ibridge-hid 的接口 unbind 再 bind
insmod apple-ib-tb.ko fnmode=1 idle_timeout=-1 dim_timeout=-1   ← 必须最后
```

头号坑：`.0002` 默认被 `hid-sensor-hub` 抢走。抢走了**不报任何错**，屏幕只是黑的。
先 insmod tb 再绑接口、或者绑完接口不重载 tb，`appletb_probe()` 根本不跑，同样静默黑屏。
这套顺序由 `apple-touchbar.service` 做（`multi-user.target` 之后，避免阻塞 `sysinit.target`；
脚本幂等，先查接口归属再决定要不要重载）。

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

## 触摸条跟随熄屏（DPMS）

驱动自带的 `idle_timeout` 只按**触摸条空闲**计时，完全不知道内屏被 DPMS 关掉了，所以自动熄屏 /
合盖后触摸条会一直亮着。由 `apple-touchbar-dpms.service`（上层 `apple-touchbar.nix`）补上：

- 每秒读内屏（`/sys/class/drm/card*-eDP-*/` 里 `status=connected` 那个）的 `dpms`
- `Off`，或者没有可用的内屏 → 写 `idle_timeout=0`（mode 保持、显示关）
- `On` → 写回 `-1`（常亮，驱动默认值）
- 只在状态跳变时写一次；`Restart=always`；sysfs 不存在（模块没绑上）就什么都不做

为什么轮询：`dpms` 属性变化不保证有 udev uevent，各合成器也没有统一的“熄屏”信号；1 Hz 读一个
sysfs 文件的开销可忽略，换桌面环境不用改。

`apple-ib-tb.c`（`appletb_update_touchbar_no_lock()`）里 `idle_timeout` 的语义：

| idle_timeout | 效果 |
| --- | --- |
| `-2` | mode 和显示一起关 |
| `-1` | 常亮 |
| `0` | mode 开、显示关 |
| `>0` | 空闲 N 秒后显示关 |

显示关状态下触摸条被触碰时，驱动会发 dummy 事件**唤醒屏幕**（`appletb_handle_tb_report()`），
屏幕亮 → 服务写回 `-1` → 触摸条随之点亮。

验收：

```bash
systemctl status apple-touchbar-dpms
journalctl -u apple-touchbar-dpms -f    # 熄屏时出现 "touch bar display -> off (panel dpms=Off)"
cat /sys/bus/hid/devices/0003:05AC:8600.0001/idle_timeout   # 熄屏 0 / 亮屏 -1
```

坑：`/sys/class/drm/<conn>/dpms` 在这台内核上是**只读**（`-r--r--r--`），不能手写它来模拟测试；
Plasma 6 的 `ScreenBrightnessControl` DBus 对象也没有可用方法。想看效果就让屏自然熄一次。
