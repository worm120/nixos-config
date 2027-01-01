# 主机 nixos_nuc（本机，Intel NUC）专属配置。
# 与 nixos_zn 保持一致，唯一差别是不启用 Steam；
# 共用配置见 ../configuration.nix，硬件/文件系统见 ../hardware-configuration.nix。
{ ... }:

{
  networking.hostName = "nixos_nuc";

  # 仅本机：TP-LINK TL-WDN5200H 免驱版（RTL8811CU）插入后先是 0bda:1a2b 光驱模式，
  # 需要 usb_modeswitch 切成 0bda:c811 的 WiFi 模式，之后主线 rtw88_8821cu 驱动接管。
  hardware.usb-modeswitch.enable = true;
}
