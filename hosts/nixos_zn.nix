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
}
