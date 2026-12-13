# 三台机器共用的 home 配置（nixos_nuc / nixos_zn / nixos_mbp 完全一致，不按主机分支）。
{
  config,
  lib,
  osConfig,
  pkgs,
  pkgs-unstable,
  ...
}:

let
  npmPrefix = "${config.home.homeDirectory}/.npm-global";
  # Steam 自启动用的启动器：等 mihomo 的 7890 端口能连上再 exec steam。
  # 登录后 mihomo 通常 1 秒内就绪，所以实际上几乎不延迟；最多等 20s 兜底，
  # 超时（比如 mihomo 没起来）也照常启动 Steam，不卡住自启动。
  steamAutostart = pkgs.writeShellScript "steam-autostart" ''
    i=0
    while [ "$i" -lt 40 ]; do
      if (exec 3<>"/dev/tcp/127.0.0.1/7890") 2>/dev/null; then
        break
      fi
      i=$((i + 1))
      ${pkgs.coreutils}/bin/sleep 0.5
    done
    exec steam -silent
  '';
in
{
  imports = [
    ./fcitx5.nix
    ./hyprland.nix # Hyprland 桌面；只在 NixOS 侧开了 programs.hyprland 的主机上生效（见文件内 osConfig 判断）
    ./wezterm.nix # wezterm 终端配置（显式中文回退字体，见文件内说明）
    ./opencode.nix # OpenCode CLI 配置（模型/权限对齐 hermes，见文件内说明）
  ];

  home = {
    username = "zn";
    homeDirectory = "/home/zn";
    stateVersion = "25.11";

    packages = [
      pkgs.blender
      pkgs.godot
      # wechat：26.05 的 nixpkgs 固定点（2026-09-18）里还是 4.1.1.4，登录被提示“版本过低”，
      # 所以用 pkgs/wechat 下从 nixpkgs nixos-26.11（ff8c1669）取的打包脚本（4.1.13.29）。
      # 等 flake 的 nixpkgs 固定点追上来后，删掉 pkgs/wechat 换回 pkgs.wechat 即可。
      (pkgs.callPackage ./pkgs/wechat/package.nix { })
      pkgs.wezterm
      pkgs.telegram-desktop # Telegram 官方桌面客户端
      pkgs.home-manager
      pkgs.zsh-powerlevel10k
      pkgs.rustup
      pkgs.tree # 目录树
      pkgs.kdePackages.kmines # KDE 扫雷
      pkgs-unstable.opencode # OpenCode CLI（原先靠 npm 全局装 opencode-ai）
      pkgs.tree-sitter # nvim-treesitter 编译/安装 parser 需要（:TSInstall 依赖它）
      pkgs.nixd # Nix LSP（nixd 2.7.0）
      pkgs.nixfmt # nix 格式化（LazyVim nix extra -> conform.nvim；26.05 起 nixfmt-rfc-style 已合并入 nixfmt）
      pkgs.statix # nix lint（LazyVim nix extra -> nvim-lint）
      pkgs.glsl_analyzer # GLSL LSP（.glsl/.vert/.frag/.comp…，nvim 侧 opts.servers.glsl_analyzer）
      (pkgs.callPackage ./pkgs/glsld.nix { }) # GLSL 语义高亮（semanticTokens/references，nvim 侧 opts.servers.glsld）
      (pkgs.callPackage ./pkgs/shader-language-server.nix { }) # GLSL 诊断（glslang 校验，nvim 侧 opts.servers.shader_language_server）
      pkgs.uv # Python 依赖/环境管理：解释器与 venv 都归 uv，nix 只提供这个二进制本身
      pkgs.emacs-pgtk # Emacs 30（纯 GTK：Wayland 原生，无 XWayland 缩放模糊/输入法问题）
      # tree-sitter 语法包给 Emacs 内置 treesit 用；顶层 pkgs.treesit-grammars 在 26.05 不存在
      (let ep = pkgs.emacsPackagesFor pkgs.emacs-pgtk; in ep.treesit-grammars.with-all-grammars)
    ]
    # Emacs elisp 包必须用 emacsPackagesFor 绑定 pgtk 变体，否则 native-comp(eln) 的 ABI/缓存路径对不上
    ++ (with pkgs.emacsPackagesFor pkgs.emacs-pgtk; [
      magit # git 前端
      vertico
      orderless
      consult
      marginalia # minibuffer 四件套
      corfu
      cape # 缓冲区内补全
      which-key
      diff-hl
      apheleia # 按键提示 / 行内 git 改动 / 保存时格式化
      nix-ts-mode
      cmake-mode
      glsl-mode # 实际会写的语言
      eat # 纯 elisp 终端
      doom-modeline
      nerd-icons
    ]);

    sessionVariables = {
      NPM_CONFIG_PREFIX = npmPrefix;
      GTK_IM_MODULE = "fcitx";
      QT_IM_MODULE = "fcitx";
      QT_WAYLAND_IM_MODULE = "fcitx";
      SDL_IM_MODULE = "fcitx";
      XMODIFIERS = "@im=fcitx";
      https_proxy = "http://127.0.0.1:7890";
      http_proxy = "http://127.0.0.1:7890";
      SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    };

    sessionPath = [
      "${npmPrefix}/bin"
      "${config.home.homeDirectory}/.local/bin"
      "${config.home.homeDirectory}/.cargo/bin"
      "${config.home.homeDirectory}/LLVM-22.1.0-Linux-X64/bin"
    ];

    file = {
      ".npmrc".text = ''
        prefix=${npmPrefix}
      '';
      # Violentmonkey 用户脚本：源文件在 /etc/nixos/userscripts/，部署到 ~/scripts。
      # 下面的 userscripts 服务把 ~/scripts 挂在 127.0.0.1:8787，脚本的 @updateURL/@downloadURL 指向它。
      "scripts/bilibili-toggle-speed.user.js".source = ./userscripts/bilibili-toggle-speed.user.js;
      # 清理 NixOS 系统代（保留最新 N 个 + 顺手清失效启动项 + GC）：源文件在 /etc/nixos/scripts/，装进 ~/.local/bin。
      ".local/bin/prune-nixos-generations.sh" = {
        source = ./scripts/prune-nixos-generations.sh;
        executable = true;
      };
      # 构建 /etc/nixos 配置（默认只 build 看差异，--switch 才生效），自动带代理。
      ".local/bin/nixos-build.sh" = {
        source = ./scripts/nixos-build.sh;
        executable = true;
      };
      ".local/share/fonts/0xProto" = {
        source = ./assets/fonts/0xProto;
        recursive = true;
      };
    };

    activation = {
      # Neovim 配置（LazyVim）：nix 管理"来源 + 首次落地"，首次 clone 到 ~/.config/nvim 后
      # 保持为本地可写 git 仓库。更新配置：git -C ~/.config/nvim pull（或直接改文件后 commit）。
      # 目录已存在且 origin 就是该仓库时不做任何事；origin 不是它（例如上游 LazyVim/starter 副本）
      # 则先备份为 nvim.bak-<时间戳> 再 clone。
      cloneNvimConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        export HOME="${config.home.homeDirectory}"
        nvimConfigDir="$HOME/.config/nvim"
        nvimConfigSsh="git@github.com:worm120/nvimConfig.git"
        nvimConfigHttps="https://github.com/worm120/nvimConfig.git"

        if [ -d "$nvimConfigDir/.git" ] \
          && ${pkgs.git}/bin/git -C "$nvimConfigDir" remote get-url origin 2>/dev/null | grep -qF "worm120/nvimConfig"; then
          : # 已是你的仓库，保持现状
        else
          if [ -e "$nvimConfigDir" ]; then
            mv "$nvimConfigDir" "$nvimConfigDir.bak-$(date +%Y%m%d%H%M%S)"
          fi
          mkdir -p "$HOME/.config"
          # SSH 走 ~/.ssh/config 里声明的 mihomo ProxyCommand（programs.ssh，见本文件下方）；
          # 无可用 SSH key 时退回 https（仓库公开）克隆，再把 origin 改回 SSH 以便 push。
          if ${pkgs.git}/bin/git clone --branch main "$nvimConfigSsh" "$nvimConfigDir"; then
            :
          elif ${pkgs.git}/bin/git -c http.proxy=http://127.0.0.1:7890 clone --branch main "$nvimConfigHttps" "$nvimConfigDir"; then
            ${pkgs.git}/bin/git -C "$nvimConfigDir" remote set-url origin "$nvimConfigSsh"
          else
            echo "[cloneNvimConfig] 警告: nvim 配置 clone 失败，下次 nixos-rebuild switch 会重试" >&2
          fi
        fi
      '';

      refreshUserFontCache = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        ${pkgs.fontconfig}/bin/fc-cache -f "$HOME/.local/share/fonts/0xProto"
      '';
    };
  };

  # Steam 登录后自启动。NixOS 的 programs.steam 没有 autoStart 选项（实测本 flake 锁定的 nixpkgs 里那份
  # steam.nix 只有 enable/package/extraPackages/fontPackages/remotePlay/dedicatedServer/
  # gamescopeSession/protontricks），所以走桌面自启动：由 home-manager 生成
  # ~/.config/autostart/steam.desktop：Plasma 6 的 plasma-workspace.target 会拉 systemd 的
  # xdg-desktop-autostart.target，由 systemd-xdg-autostart-generator 把它变成 app-steam@autostart.service。
  # （Hyprland 会话不实现 XDG autostart，那边要在 hyprland.lua 里 exec-once 加。）
  # Exec 指向 steamAutostart（见上面 let）：等 mihomo 端口就绪再 steam -silent，
  # 避免抢在代理前面直连失败弹网络错误；-silent 只驻留托盘，不弹主窗口。
  # 用 osConfig 判断，没装 steam 的机器（nixos_nuc / nixos_mbp）不会生成这个文件。
  xdg.configFile = lib.mkIf osConfig.programs.steam.enable {
    "autostart/steam.desktop".text = ''
      [Desktop Entry]
      Type=Application
      Name=Steam
      Comment=Start Steam -silent after login (wait until mihomo port 7890 is up)
      Exec=${steamAutostart}
      Icon=steam
      Terminal=false
      Categories=Network;FileTransfer;Game;
      StartupNotify=false
      X-GNOME-Autostart-enabled=true
    '';
  };

  fonts.fontconfig.enable = true;

  programs = {
    home-manager.enable = true;

    # kitty 终端：启用 home-manager 模块（自动安装 kitty 并生成
    # ~/.config/kitty/kitty.conf）。字体与 Konsole/wezterm 保持一致。
    kitty = {
      enable = true;
      font = {
        name = "0xProto Nerd Font";
        size = 14;
      };
    };

    # direnv：按目录自动切换环境。项目里放 .envrc 后，cd 进去自动激活 .venv、
    # 出来自动还原，各项目互不干扰（即「自动指定几个环境」的机制）。
    # 日志默认开着（"direnv: export +VIRTUAL_ENV ..." 就是生效凭据）；嫌吵加 silent = true。
    direnv = {
      enable = true;
      enableZshIntegration = true;
      # nix-direnv：.envrc 里 `use flake` / `use nix` 的持久化缓存实现
      nix-direnv.enable = true;
    };

    plasma = {
      enable = true;
      krunner = {
        position = "top";
        historyBehavior = "enableSuggestions";
      };
      configFile = {
        "kdeglobals"."Translations" = {
          Language = "zh_CN";
        };
        "plasma-localerc"."Formats" = {
          LANG = "zh_CN.UTF-8";
        };
        "plasma-localerc"."Translations" = {
          LANGUAGE = "zh_CN";
        };
      };
      fonts = {
        general = {
          family = "0xProto Nerd Font";
          pointSize = 10;
        };
        fixedWidth = {
          family = "0xProto Nerd Font Mono";
          pointSize = 10;
          fixedPitch = true;
        };
        small = {
          family = "0xProto Nerd Font";
          pointSize = 8;
        };
        toolbar = {
          family = "0xProto Nerd Font";
          pointSize = 10;
        };
        menu = {
          family = "0xProto Nerd Font";
          pointSize = 10;
        };
        windowTitle = {
          family = "0xProto Nerd Font";
          pointSize = 10;
        };
      };
    };

    zsh = {
      enable = true;
      autosuggestion.enable = true;
      syntaxHighlighting.enable = true;
      oh-my-zsh.enable = true;
      initContent = ''
        source ${pkgs.zsh-powerlevel10k}/share/zsh/themes/powerlevel10k/powerlevel10k.zsh-theme
        [[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh
        [[ -f ~/config/zsh/local.zsh ]] && source ~/config/zsh/local.zsh

        # hermes 启动时剥离所有代理环境变量（直连），不走上面的全局 http(s)_proxy
        # 例外：update / pm 要下 npm、ripgrep 等二进制，直连时 registry.npmjs.org 被
        # DNS 污染（证书域名不匹配 -> SSL CERTIFICATE_VERIFY_FAILED），故这两个子命令走 mihomo。
        hermes() {
          case "$1" in
            update|pm|install)
              env http_proxy=http://127.0.0.1:7890 https_proxy=http://127.0.0.1:7890 \
                  HTTP_PROXY=http://127.0.0.1:7890 HTTPS_PROXY=http://127.0.0.1:7890 \
                  no_proxy=127.0.0.1,localhost \
                  ${config.home.homeDirectory}/.local/bin/hermes "$@"
              ;;
            *)
              env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy \
                  ${config.home.homeDirectory}/.local/bin/hermes "$@"
              ;;
          esac
        }
      '';
    };

    ssh = {
      enable = true;
      enableDefaultConfig = false;
      # 26.05 起用 settings（matchBlocks/extraOptions 已弃用）；键名是 OpenSSH 原生指令名
      settings."github.com" = {
        HostName = "github.com";
        User = "git";
        ProxyCommand = "${pkgs.netcat}/bin/nc -X connect -x 127.0.0.1:7890 %h %p";
        ServerAliveInterval = 30;
      };
    };

    # tmux：包在 configuration.nix 的 systemPackages，配置在这里声明式管理
    # （生成 ~/.config/tmux/tmux.conf；剪贴板走 set-clipboard + wezterm OSC52，无需 xclip）
    tmux = {
      enable = true;
      terminal = "tmux-256color";
      keyMode = "vi";
      mouse = true;
      historyLimit = 50000;
      baseIndex = 1;
      clock24 = true;
      escapeTime = 10;
      aggressiveResize = true;
      sensibleOnTop = true;
      extraConfig = ''
        # 真彩色：wezterm 支持 RGB，直接透传
        set -as terminal-features ",*:RGB"
        set -g set-clipboard on
        set -g focus-events on
        setw -g mode-keys vi

        # 状态栏：底部、左对齐、暗色（贴近 LazyVim 的配色）
        set -g status-position bottom
        set -g status-justify left
        set -g status-style "bg=default,fg=#abb2bf"
        set -g status-left-length 30
        set -g status-left " #[bold]#S "
        set -g status-right "#[fg=#98c379]#{?client_prefix,PREFIX ,}#[fg=#abb2bf]%m-%d %H:%M "
        set -g window-status-current-style "fg=#98c379,bold"
        set -g pane-border-style "fg=#3e4451"
        set -g pane-active-border-style "fg=#98c379"
        set -g message-style "bg=#3e4451,fg=#abb2bf"

        # nvim 里 C-h/j/k/l 留给编辑器本身，不映射成 tmux 窗格跳转
      '';
    };
  };

  # Violentmonkey 装/更新脚本用的只读静态服务（仅 127.0.0.1:8787）。
  # Violentmonkey 的数据存在浏览器 profile 的 IndexedDB 里，nix 无法直接写入；
  # 所以脚本源文件归 nix，浏览器侧按 URL 安装/检查更新（@updateURL 指向这里）。
  systemd.user.services.userscripts = {
    Unit.Description = "Userscripts static server (loopback only, for Violentmonkey)";
    Service = {
      ExecStart = "${pkgs.python3}/bin/python3 -m http.server 8787 --bind 127.0.0.1 --directory ${config.home.homeDirectory}/scripts";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.mihomo = {
    Unit = {
      Description = "Mihomo proxy (Clash Meta)";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.mihomo}/bin/mihomo -d /home/zn/.config/clash";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };
}
