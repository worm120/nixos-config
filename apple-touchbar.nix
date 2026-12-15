# T1（iBridge）MacBook 触摸条驱动：apple-ibridge + apple-ib-tb。
#
# 这是 2019 年的 out-of-tree 驱动，只编 bridge + tb 两个模块（ALS 撞新 IIO API，且与触摸条无关）。
# 为什么用预编译 .ko 而不是 nix derivation、三个必需补丁、内核升级后怎么重编、加载顺序与验收判据，
# 全部写在 ./apple-touchbar/README.md —— 动这里之前先读那份，尤其「加载顺序错一步就静默黑屏」那节。
{ config, lib, pkgs, ... }:

let
  dir = ./apple-touchbar;
in
{
  # .ko 放进 /etc/apple-touchbar/，由下面的服务 insmod（相对路径指向 nix store 里的副本）
  environment.etc = {
    "apple-touchbar/apple-ibridge.ko".source = "${dir}/apple-ibridge.ko";
    "apple-touchbar/apple-ib-tb.ko".source = "${dir}/apple-ib-tb.ko";
    "apple-touchbar/README.md".source = "${dir}/README.md";
    "apple-touchbar/0001-kernel-7.x.patch".source = "${dir}/0001-kernel-7.x.patch";
  };

  # 不要放 /etc/modules-load.d/：模块在 sysinit 阶段卡住会阻塞 sysinit.target，登录界面永远不出现。
  # 放 multi-user.target 之后，并且服务本身幂等（先查接口归属，不重复加载）。
  systemd.services.apple-touchbar = {
    description = "Load apple-ibridge / apple-ib-tb for the T1 (iBridge) Touch Bar";
    wantedBy = [ "multi-user.target" ];
    # 注意：不能写 after = [ "multi-user.target" ] —— 它本身 wantedBy multi-user.target，
    # 再反过来排在其后会和 apple-touchbar-dpms 构成 ordering cycle，
    # systemd 会直接删掉本 unit 的 start job，模块不加载、触摸条黑屏。
    # 只在真机器上跑（ConditionPathExists 属于 [Unit]，必须放 unitConfig）
    unitConfig.ConditionPathExists = "/sys/firmware/acpi/tables/DSDT";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = with pkgs; [ kmod coreutils gnugrep bash ];
    script = ''
      set -u
      BT=/etc/apple-touchbar

      # iBridge 的 HID 接口晚于 USB 枚举出现，最多等 60 s。
      # 注意：不要用 compgen（systemd 的 script 不是 bash），用 glob + -e 判断。
      found=0
      for _ in $(seq 1 60); do
        for d in /sys/bus/hid/devices/0003:05AC:8600.*; do
          [ -e "$d" ] && { found=1; break; }
        done
        [ "$found" = 1 ] && break
        sleep 1
      done
      [ "$found" = 1 ] || {
        echo "iBridge (05ac:8600) HID interfaces not present — touch bar left untouched"
        exit 0
      }

      # 幂等：已经按正确顺序加载过就直接退出（重载 tb 会多留一个残留 input 设备）
      if grep -qs apple_ib_tb /proc/modules &&
         [ "$(basename "$(readlink -f /sys/bus/hid/devices/0003:05AC:8600.0002/driver 2>/dev/null)")" = "apple-ibridge-hid" ]; then
        echo "apple-ibridge already active"
        exit 0
      fi

      # 用 rmmod 而不是 modprobe -r：这两个模块不在内核模块树里，modprobe 找不到名字
      rmmod apple_ib_tb 2>/dev/null || true
      rmmod apple_ibridge 2>/dev/null || true
      insmod "$BT/apple-ibridge.ko" || exit 1
      sleep 1

      # 头号坑：.0002 默认被 hid-sensor-hub 抢走，抢走了不报错、屏幕只是不亮
      for d in /sys/bus/hid/devices/0003:05AC:8600.*; do
        id=$(basename "$d")
        cur=$(basename "$(readlink -f "$d/driver" 2>/dev/null)")
        [ "$cur" = "apple-ibridge-hid" ] && continue
        if [ -n "$cur" ] && [ "$cur" != "." ]; then
          echo -n "$id" > "/sys/bus/hid/drivers/$cur/unbind" 2>/dev/null || true
        fi
        echo -n "$id" > /sys/bus/hid/drivers/apple-ibridge-hid/bind 2>/dev/null || true
      done

      # 必须最后加载 tb：先 load 再绑接口，appletb_probe() 不会跑
      insmod "$BT/apple-ib-tb.ko" fnmode=1 idle_timeout=-1 dim_timeout=-1 || exit 1
    '';
  };

  # 触摸条显示跟随内屏熄屏（DPMS）。
  #
  # 驱动自己的 idle_timeout 只按「触摸条空闲」计时，完全不知道内屏是被 DPMS 关掉的，
  # 所以合盖/自动熄屏时触摸条会一直亮着。idle_timeout 的语义（apple-ib-tb.c）是：
  #   -1  mode 开 + 显示常亮      0  mode 开 + 显示关
  #   >0  mode 开 + 空闲 N 秒后关 -2  mode 和显示一起关
  # 于是这里只做一件事：内屏 dpms 变 Off（或没有点亮的 eDP）就写 0，回 On 就写回 -1。
  # 前提是 idle_timeout=-1 由上面 insmod 参数设定（开机默认常亮），本服务只在其上覆盖。
  #
  # 为什么轮询而不是事件：DPMS 属性变化不保证有 udev uevent，各合成器也没有统一的“熄屏”
  # 信号；1 Hz 读一个 sysfs 文件的开销可以忽略，换桌面环境也不用改。
  # 触摸条在 disp off 状态下被触碰时，驱动会发 dummy 事件唤醒屏幕（见 appletb_handle_tb_report），
  # 屏幕回来 → 本服务把 idle_timeout 写回 -1 → 触摸条随之点亮。
  systemd.services.apple-touchbar-dpms = {
    description = "Blank the T1 Touch Bar display together with the internal panel DPMS";
    wantedBy = [ "multi-user.target" ];
    after = [ "apple-touchbar.service" ];
    requires = [ "apple-touchbar.service" ];
    # 模块没绑上时也不写（找不到 idle_timeout 就跳过），且只在真机器上跑
    unitConfig.ConditionPathExists = "/sys/firmware/acpi/tables/DSDT";
    path = with pkgs; [ coreutils ];
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      RestartSec = 3;
      Nice = 10;
    };
    script = ''
      set -u
      state=""
      while :; do
        dpms=""
        for d in /sys/class/drm/card*-eDP-*/; do
          [ -e "$d/status" ] || continue
          [ "$(cat "$d/status" 2>/dev/null)" = "connected" ] || continue
          dpms=$(cat "$d/dpms" 2>/dev/null)
          break
        done

        case "''${dpms:-Off}" in
          Off|off) want=0 ;;   # 内屏灭了 / 没有可用的内屏 → 触摸条显示关掉
          *)       want=-1 ;;  # 内屏亮着 → 恢复常亮（驱动默认值）
        esac

        if [ "$want" != "$state" ]; then
          for f in /sys/bus/hid/devices/0003:05AC:8600.*/idle_timeout; do
            [ -e "$f" ] || continue
            if printf '%s' "$want" > "$f" 2>/dev/null; then
              echo "touch bar display -> $([ "$want" = 0 ] && echo off || echo on) (panel dpms=''${dpms:-none})"
            else
              echo "write $f failed (driver not bound yet?)"
            fi
          done
          state=$want
        fi

        sleep 1
      done
    '';
  };
}
