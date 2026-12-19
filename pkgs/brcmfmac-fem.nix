# BCM43602（MacBookPro14,x）brcmfmac 驱动补丁：每次驱动加载时把 ChipCommon
# chipcontrol 的 bit4（discrete FEM control mode）置位。
#
# 为什么需要：2016/2017 款 MBP 的 5GHz 走离散前端引脚，这一位只由 EFI 在真正
# 冷上电时设置；芯片上电复位（热重启、驱动重载、休眠唤醒重载）会清掉它，
# 固件 7.35.177.61 和原版 brcmfmac 都不会补设。位为 0 时所有 5GHz 关联在发出
# 帧之前就失败，wpa_supplicant 报 CTRL-EVENT-ASSOC-REJECT ... status_code=16。
# 补丁位置：brcmf_pcie_enter_download_state() 开头调用
# brcmf_pcie_43602_apple_femctrl()，只对 Apple 子系统（106b）的 43602 生效。
#
# 源码：Linux 7.3.9 的 drivers/net/wireless/broadcom/brcm80211/{brcmfmac,include}
# （从 kernel.org 官方 tarball 取出，仅此两目录）＋ bcm43602-apple-femctrl.patch。
# 只对这棵源码 build 出的模块，版本必须与内核一致；换内核后 nixpkgs 会重编
# （kernel.dev 需在 store 里，首次会从 cache 拉 ~240MB，直连慢时给 nix-daemon 开代理）。
{ lib, stdenv, kernel, kernelModuleMakeFlags }:

stdenv.mkDerivation rec {
  pname = "brcmfmac-fem";
  version = "unstable-2026-12-19-${kernel.version}";
  name = "${pname}-${version}";

  src = ./brcmfmac-fem-src;

  hardeningDisable = [ "pic" ];
  nativeBuildInputs = kernel.moduleBuildDependencies;

  makeFlags = kernelModuleMakeFlags ++ [
    "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
  ];

  installPhase = ''
    runHook preInstall
    d=$out/lib/modules/${kernel.modDirVersion}/updates/brcmfmac
    install -D -m444 brcm80211/brcmfmac/brcmfmac.ko "$d/brcmfmac.ko"
    install -D -m444 brcm80211/brcmfmac/wcc/brcmfmac-wcc.ko "$d/wcc/brcmfmac-wcc.ko"
    install -D -m444 brcm80211/brcmfmac/cyw/brcmfmac-cyw.ko "$d/cyw/brcmfmac-cyw.ko"
    install -D -m444 brcm80211/brcmfmac/bca/brcmfmac-bca.ko "$d/bca/brcmfmac-bca.ko"
    runHook postInstall
  '';

  meta = {
    description = "Patched brcmfmac with Apple BCM43602 FEM control bit fix";
    license = lib.licenses.gpl2Only;
    platforms = [ "x86_64-linux" ];
  };
}
