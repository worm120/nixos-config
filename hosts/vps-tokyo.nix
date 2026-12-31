# Vultr 东京代理 VPS（vps-tokyo，vc2-1c-1gb）
# 独立最小系统：不 import 桌面共享的 configuration.nix / home.nix。
# Reality 私钥不进本仓库、不进 nix store：配置在 /var/lib/xray/config.json（root:root 0600），
# 由 nixos-anywhere --extra-files 或装完 scp 带过去。
{ pkgs, ... }:

let
  xray = pkgs.callPackage ../pkgs/xray-1.8.24.nix { };
in
{
  imports = [ ./vps-tokyo/disko.nix ];

  system.stateVersion = "26.11";
  networking.hostName = "vps-tokyo";
  time.timeZone = "Asia/Tokyo";

  # 不写死网卡名（Ubuntu 上是 enp1s0，换内核后 predictable name 可能变）；单网卡直接全接口 DHCP。
  networking.useDHCP = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # 虚拟机磁盘/网卡驱动必须在 initrd 里，否则装完起不来内核挂根。
  boot.initrd.availableKernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_scsi"
    "virtio_net"
    "sd_mod"
  ];

  # SSH：只留密钥登录（本机 ~/.ssh/id_ed25519.pub）
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "prohibit-password";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIG83Rkt1xWfVxyc71qrjGm9Hi2CH4reyNU9Nvf/peJtZ zn@nixoszn"
  ];

  networking.firewall.allowedTCPPorts = [
    22
    443
  ];

  # BBR + fq（服务端只影响上行，本机已开）
  boot.kernelModules = [ "tcp_bbr" ];
  boot.kernel.sysctl = {
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.core.default_qdisc" = "fq";
  };

  # 配置放 /var/lib/xray 而不是 /etc（nix store 是全局可读的）
  systemd.tmpfiles.rules = [ "d /var/lib/xray 0700 root root -" ];

  systemd.services.xray = {
    description = "Xray VLESS+Reality";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      ExecStart = "${xray}/bin/xray run -c /var/lib/xray/config.json";
      Environment = "XRAY_LOCATION_ASSET=${xray}/share/xray";
      Restart = "on-failure";
      RestartSec = 3;
      LimitNOFILE = 1000000;

      # 原 Ubuntu unit 是 User=nobody + CAP_NET_ADMIN/CAP_NET_BIND_SERVICE；
      # 这里用 root + 仅保留绑定 443 的能力，并锁文件系统。
      NoNewPrivileges = true;
      CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
      AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadOnlyPaths = [ "/var/lib/xray" ];
      PrivateTmp = true;
    };
  };

  environment.systemPackages = with pkgs; [ curl jq ];

  # 25G 盘：自动 GC，防 rebuild 撑爆
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };
  nix.settings.auto-optimise-store = true;
}
