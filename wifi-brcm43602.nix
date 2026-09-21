# MacBookPro14,3（Broadcom BCM43602 / brcmfmac）无线网卡修复
#
# 故障现象：
#   - 连 WiFi 经常失败，NetworkManager 反复要求输入密码
#   - 内核日志：brcmf_c_process_clm_blob: no clm_blob available (err=-2)
#   - wpa_supplicant：CTRL-EVENT-ASSOC-REJECT bssid=00:00:00:00:00:00 status_code=16
#   - 网卡硬件 MAC 是占位地址 00:90:4c:0d:f4:3e，phy 只有 2.4GHz 频点
#
# 原因：Apple 的板级 NVRAM 校准文件（brcmfmac43602-pcie.txt）不在 linux-firmware 中，
# 缺失时固件只能用占位 MAC + 最低功率运行、频段只剩 2.4GHz，发给 AP 的关联请求
# AP 收不到 → 关联超时失败（NetworkManager 误报成密码错误）。
#
# 本模块做的事：把社区提取的 NVRAM 校准文件放进内核固件搜索路径，
# 关掉固件自带漫游，显式指定管制域，并关掉 NetworkManager 的 WiFi 省电与扫描随机 MAC。
# 参考：https://github.com/DeyAgrO/macbook-pro-13-2-linux
#
# 注意：assets/brcmfmac43602-pcie.txt 里的 macaddr= 就是本机要使用的 MAC，
# 换机器/想改 MAC 时只改那一行。
{ pkgs, lib, ... }:

let
  nvram = ./assets/brcmfmac43602-pcie.txt;

  # brcmfmac 对每个固件先尝试 <文件名>.<DMI 机型>.<后缀>，再回退到 <文件名>.<后缀>
  # （见 drivers/net/wireless/broadcom/brcm80211/brcmfmac/pcie.c / firmware.c）。
  # 名称含空格（"Apple Inc.-…"），生成脚本里必须加引号。
  names = [
    "brcmfmac43602-pcie"
    "brcmfmac43602-pcie.Apple Inc.-MacBookPro14,3"
    "brcmfmac43602-pcie.Apple Inc.-MacBookPro14,2"
  ];

  brcmfmac-nvram = pkgs.runCommand "brcmfmac43602-pcie-nvram" { } (
    lib.concatMapStrings (n: ''
      mkdir -p "$out/lib/firmware/brcm"
      cp ${nvram} "$out/lib/firmware/brcm/${n}.txt"
    '') names
  );
in
{
  # 会合并进 /nix/store/<hash>-firmware/lib/firmware/，也就是内核的 firmware_class.path
  hardware.firmware = [ brcmfmac-nvram ];

  # roamoff=1：关掉固件内部漫游（多 BSSID/mesh 环境下容易乱跳导致掉线）
  # ieee80211_regdom=CN：内核默认 "00"（world）对 5GHz 过于保守，显式设为中国
  # 注：7.2.6 内核的 brcmfmac 已没有 feature_disable 参数，故不再设置
  boot.extraModprobeConfig = ''
    options brcmfmac roamoff=1
    options cfg80211 ieee80211_regdom=CN
  '';

  # NetworkManager：关闭 WiFi 省电（2=disable），关闭扫描时随机 MAC
  environment.etc."NetworkManager/conf.d/30-brcm43602.conf".text = ''
    [connection]
    wifi.powersave=2

    [device]
    wifi.scan-rand-mac-address=no
  '';
}
