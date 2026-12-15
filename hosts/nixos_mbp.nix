# 主机 nixos_mbp（MacBookPro14,3 / 2017 15"）专属配置。
# 共用配置见 ../configuration.nix；硬件/文件系统见 ../hardware-configuration-mbp.nix
# （其中已 import broadcom-43xx.nix，负责 BCM43602 无线网卡固件）。
# ../wifi-brcm43602.nix 补齐 Apple 板级 NVRAM 校准文件（修复连 WiFi 经常失败）。
# 与 nixos_zn 的差异：主机名不同、不启用 Steam，另加 hermes 需要的 ffmpeg。
{ pkgs, ... }:

{
  imports = [
    ../wifi-brcm43602.nix
    # T1（iBridge）触摸条：apple-ibridge + apple-ib-tb 预编译模块 + 加载服务
    ../apple-touchbar.nix
  ];

  networking.hostName = "nixos_mbp";

  # BCM43602 FEM 控制位补丁：每次加载 brcmfmac 时置位 chipcontrol bit4，
  # 修复热重启后 5GHz 关联被固件拒绝（ASSOC-REJECT status_code=16）。
  # 模块装到 updates/brcmfmac/，depmod 优先于内核自带版本。
  boot.extraModulePackages = [
    (pkgs.linuxPackages_latest.callPackage ../pkgs/brcmfmac-fem.nix { })
  ];

  # T1 触控栏（2017 MacBookPro14,3）：固件已恢复（2026-12-13），USB 05ac:8600，
  # 摄像头随 uvcvideo 一起回来，触摸条由 ../apple-touchbar.nix 启用（已实测亮起可用）。
  # 历史包袱：../pkgs/apple-ib-drv.nix 是更干净的走法（derivation + udev 规则，
  # 内核升级自动重编），但它要 kernel.dev 那棵构建树，本机 cache.nixos.org 直连
  # 只有 ~40 KB/s 拉不下来；哪天能拉到就把这里换成 extraModulePackages、删掉
  # apple-touchbar/ 的预编译 .ko。两个机制别同时启用。

  # Hermes Agent 的安装器在 NixOS 上无法自己装 ffmpeg（没有 apt / cargo 路径）：
  # ffmpeg = TTS 语音消息转码（ripgrep 已移入共用 configuration.nix）
  environment.systemPackages = with pkgs; [
    ffmpeg
    # kitty 的 terminfo：从 kitty 里 ssh 进来时 TERM=xterm-kitty，远端缺定义会在登录时报
    # "can't find terminal definition for xterm-kitty"（sshd 的 set-environment 打印）
    kitty.terminfo
  ];

  # btop 看 GPU（只在本机）：btop 1.4.7 读 AMD 只走 ROCm SMI 库（dlopen
  # librocm_smi64.so），nixpkgs 的 btop 不带它，日志里就是
  # "Failed to load librocm_smi64.so, AMD GPUs will not be detected"。
  # 和 nixos_zn 同样的 overlay：把 rocm-smi 的 lib 注入 btop 的 LD_LIBRARY_PATH。
  # 本机 GPU：AMD Radeon Pro 555（1002:67ef / gfx803，驱动内置屏幕）+ Intel HD 630。
  # 注意 gfx803 太老：RSMI 取不到温度和功耗（btop 日志两条 WARNING），利用率和显存正常。
  # Intel 那块默认不显示：i915 PMU 要 perf_event 权限，perf_event_paranoid=2 下
  # 非 root 会 "Intel GPU: Failed to initialize PMU"。把全局值降到 0（允许 CPU 级
  # perf 采样，仍不给 raw tracepoint），btop 就能读到 Intel。
  # 更保守的走法（只给 btop 加 cap_perfmon）试过：security.wrappers 要 musl 版
  # stdenv（约 250 MB），本机不在任何 binary cache 里，实测 40 KB/s 拉不动，放弃。
  boot.kernel.sysctl."kernel.perf_event_paranoid" = 0;

  nixpkgs.overlays = [
    (final: prev: {
      btop = prev.symlinkJoin {
        name = "btop";
        paths = [ prev.btop ];
        nativeBuildInputs = [ prev.makeWrapper ];
        # GPU 名字 RSMI 给不出来（缺 libdrm_amdgpu 时会退化成 "GPU0"/"0x1002"），
        # 显示名在 ~/.config/btop/btop.conf 的 custom_gpu_name0 里写死。
        postBuild = ''
          wrapProgram $out/bin/btop --prefix LD_LIBRARY_PATH : ${prev.rocmPackages.rocm-smi}/lib
        '';
      };
    })
  ];
}
