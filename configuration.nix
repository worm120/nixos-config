# 三台机器共用系统配置。
# 每台机器的硬件/文件系统与主机专属设置放在 hosts/<主机名>.nix，由 flake.nix 组合；
# 本文件里不要出现只对某台机器成立的设置。
{
  lib,
  pkgs,
  pkgs-unstable,
  ...
}:

{
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # 国内镜像加速：USTC 主镜像 → TUNA 备用 → 官方兜底（narinfo 签名仍是 cache.nixos.org-1）
    substituters = [
      "https://mirrors.ustc.edu.cn/nix-channels/store"
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://cache.nixos.org/"
    ];
  };

  # nix-daemon 以 root 运行，看不到 zn 会话里的 http(s)_proxy，而只在 daemon 里发生的
  # 下载（cache.nixos.org 回源、GitHub 源码包等 fixed-output derivation）需要走 mihomo。
  # 国内镜像直连更快，用 no_proxy 排除；cache.nixos.org 则走代理。
  # 坑：mihomo 是 zn 的用户级服务，登录前 127.0.0.1:7890 不监听，此时需翻墙的 FOD 会失败。
  systemd.services.nix-daemon.environment = {
    http_proxy = "http://127.0.0.1:7890";
    https_proxy = "http://127.0.0.1:7890";
    HTTP_PROXY = "http://127.0.0.1:7890";
    HTTPS_PROXY = "http://127.0.0.1:7890";
    no_proxy = "localhost,127.0.0.1,::1,mirrors.ustc.edu.cn,mirrors.tuna.tsinghua.edu.cn";
    NO_PROXY = "localhost,127.0.0.1,::1,mirrors.ustc.edu.cn,mirrors.tuna.tsinghua.edu.cn";
  };

  nixpkgs.config.allowUnfree = true;

  hardware = {
    graphics = {
      enable = true;
      enable32Bit = true;
    };
    bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };

  boot = {
    loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
      timeout = 10;
    };
    kernelPackages = pkgs.linuxPackages_latest;
    # BBR：跨境/长肥管道（如香港 VPS 代理）下比 cubic 更能跑满带宽；
    # bbr 在多数内核里编成模块，先 boot.kernelModules 加载再设 sysctl，否则 sysctl 落不下去。
    kernelModules = [ "tcp_bbr" ];
    kernel.sysctl = {
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
    };
  };

  networking = {
    networkmanager.enable = true;
    # mihomo (Clash Meta) 监听 7890(mixed) / 7891(socks)；
    # allow-lan 打开后需要放行这两个端口，局域网其他设备才能使用代理
    firewall = {
      allowedTCPPorts = [
        7890
        7891
      ];
      allowedUDPPorts = [
        7890
        7891
      ];
    };
  };

  # Tailscale：三台机器（nuc / zn / mbp）共用这份配置，统一接入同一个 tailnet。
  # 认证不进 nix：首次起服务后在本机跑 `sudo tailscale up` 走浏览器登录（或用 authKeyFile）。
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client"; # 客户端用；反向路径过滤放宽为 loose，exit node / 子网路由能过
    openFirewall = true; # 放行 UDP 41641，允许对端直连而不是全走 DERP 中继
  };

  time.timeZone = "Asia/Shanghai";

  i18n = {
    defaultLocale = "zh_CN.UTF-8";
    supportedLocales = [
      "en_US.UTF-8/UTF-8"
      "zh_CN.UTF-8/UTF-8"
    ];
    extraLocaleSettings = {
      LC_CTYPE = "zh_CN.UTF-8";
      LC_MESSAGES = "zh_CN.UTF-8";
    };

    inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5 = {
        addons =
          with pkgs.qt6Packages;
          [
            fcitx5-configtool
          ]
          ++ [
            pkgs.fcitx5-rime
            pkgs.fcitx5-material-color
          ];
        # KDE Plasma 6 Wayland：由 KWin 通过 kwinrc [Wayland] InputMethod 拉起
        # fcitx5-wayland-launcher（见 fcitx5.nix 的 setKwinrcInputMethod）。
        # waylandFrontend 保留给 Hyprland 会话（那里用 fcitx5 自带的 wayland 前端）。
        waylandFrontend = true;
      };
    };
  };

  environment = {
    sessionVariables = {
      LANG = "zh_CN.UTF-8";
    };
    # fcitx5 on Wayland: don't set GTK/QT im-module globally, avoid fcitx5 warning
    # XWayland apps can set them individually (see https://fcitx-im.org/wiki/Using_Fcitx_5_on_Wayland)
    variables = {
      GTK_IM_MODULE = lib.mkForce "";
      QT_IM_MODULE = lib.mkForce "";
      SDL_IM_MODULE = lib.mkForce "";
    };

    systemPackages = with pkgs; [
      bluez
      bluez-tools
      btop
      vscode
      llvm
      xmake
      mpv
      mihomo
      clang
      clang-tools
      lld
      lldb
      bubblewrap
      coreutils
      curl
      fastfetch
      flameshot
      gcc
      git
      gnumake
      google-chrome
      inetutils
      net-tools
      pkgs-unstable.neovim
      nodejs_24
      python3 # 系统级脚本用；项目依赖走 uv（见 home.nix），不要再给它 pip install
      ripgrep
      unzip
      tmux
      typst
      vim
      wget
      zsh
    ];
  };

  services = {
    xserver.enable = true;
    displayManager.sddm.enable = true;
    desktopManager.plasma6.enable = true;
    blueman.enable = true;

    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = true;
        PermitRootLogin = "no";
      };
    };

    pipewire = {
      enable = true;
      alsa = {
        enable = true;
        support32Bit = true;
      };
      pulse.enable = true;

      # 蓝牙 A2DP sink 节点始终保持运行。否则：没有音频时节点挂起/暂停 ->
      # A2DP transport 释放 -> ACL 链路空闲进入 Sniff(62.5ms) -> 音箱在 Sniff
      # 下不应答 -> 监督超时 Disconnect 0x08 -> 因 Trusted 自动重连，每 32 秒一轮。
      #   session.suspend-timeout-seconds=0 : WirePlumber suspend-node.lua 不再挂起节点
      #   node.always-process=true          : 节点建好即 running，即使从未播放过也不释放
      wireplumber.extraConfig."51-bluez-nosuspend" = {
        "monitor.bluez.rules" = [
          {
            matches = [
              { "node.name" = "~bluez_output.*"; }
            ];
            actions = {
              update-props = {
                "session.suspend-timeout-seconds" = 0;
                "node.always-process" = true;
              };
            };
          }
        ];
      };
    };
  };

  security.rtkit.enable = true;

  # 三台机器共用：wheel 组（含 zn）sudo 免密
  security.sudo.wheelNeedsPassword = false;

  fonts.packages = with pkgs; [
    noto-fonts
    noto-fonts-cjk-sans
  ];

  users.users = {
    zn = {
      isNormalUser = true;
      description = "zn";
      extraGroups = [
        "networkmanager"
        "wheel"
      ];
      initialPassword = "zning";
      shell = pkgs.zsh;
    };
    root.initialPassword = "zning";
  };

  programs = {
    zsh.enable = true;

    # atop 模块：自带 atopacctd（进程统计）+ atop.service/atop-rotate.timer（每日轮转历史日志）
    atop.enable = true;
    nix-ld.enable = true;

    firefox = {
      enable = true;
      # 用企业策略下发偏好，避免用户 profile 里再被改回去：
      # 启动时恢复上次的标签页，并关掉“按需恢复”让标签页立即加载
      policies.Preferences = {
        "browser.startup.page" = {
          Value = 3;
          Status = "default";
        };
        "browser.sessionstore.restore_on_demand" = {
          Value = false;
          Status = "default";
        };
        # 全屏时保留标签页/地址栏（F11，以及 Hyprland ALT+F 触发的合成器全屏）
        "browser.fullscreen.autohide" = {
          Value = false;
          Status = "default";
        };
      };

      # 声明式管理 Firefox 插件：启动时按 ID 自动安装/更新（来源 AMO）
      # 注意：UUID 形式的 ID 要带花括号；normal_installed = 用户可在 about:addons 里禁用
      policies.ExtensionSettings = {
        "{aecec67f-0d10-4fa7-b7c7-609a2db280cf}" = {
          installation_mode = "normal_installed";
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/violentmonkey/latest.xpi";
        };
      };
    };
  };

  system.stateVersion = "25.11";
}
