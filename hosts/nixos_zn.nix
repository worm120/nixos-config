# 主机 nixos_zn（本机，AMD 桌面机）专属配置。
# 共用配置见 ../configuration.nix；硬件/文件系统见 ../hardware-configuration.nix。
{ pkgs-unstable, ... }:

{
  networking.hostName = "nixos_zn";

  programs.steam = {
    enable = true;
    package = pkgs-unstable.steam;
  };

  # Hyprland：与 Plasma 并存（SDDM 里多一个会话）。
  # 用户侧配置见 /etc/nixos/hyprland.nix（home-manager, Lua 配置）；
  # 这里只做系统级的事：session 文件、portal、polkit、xwayland。
  # 用 nixpkgs 自带的 hyprland 0.55.4（不引入 hyprland flake），
  # 免得它带的 mesa 和系统的 mesa 不一致——RDNA4 上会掉帧。
  programs.hyprland = {
    enable = true;
    xwayland.enable = true;
  };

  # Electron / Chromium 系走 Wayland（Chrome、VSCode 等）
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # btop 看 GPU（只在本机）：btop 1.4.7 读 AMD 显卡只走 ROCm SMI 库
  # （dlopen librocm_smi64.so），nixpkgs 的 btop 没带它，于是日志里是
  # "Failed to initialize ROCm SMI, AMD GPUs will not be detected"、GPU 盒子永远是空的。
  # 这里用 overlay 把 rocm-smi 的 lib 注入 btop 的 LD_LIBRARY_PATH：
  # configuration.nix 里的 btop 条目不用改，nixos_nuc / nixos_mbp 也不受影响。
  nixpkgs.overlays = [
    (final: prev: {
      btop = prev.symlinkJoin {
        name = "btop";
        paths = [ prev.btop ];
        nativeBuildInputs = [ prev.makeWrapper ];
        # GPU 名字 RSMI 给不出来（缺 libdrm_amdgpu 时会退化成 "GPU0"/"0x1002"），
        # 显示名在 ~/.config/btop/btop.conf 的 custom_gpu_name0/1 里写死。
        postBuild = ''
          wrapProgram $out/bin/btop --prefix LD_LIBRARY_PATH : ${prev.rocmPackages.rocm-smi}/lib
        '';
      };
    })
  ];
}
