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
    after = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # 只在真机器上跑
      ConditionPathExists = "/sys/firmware/acpi/tables/DSDT";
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
}
