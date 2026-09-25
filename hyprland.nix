# Hyprland 桌面（用户侧）。三台机器的 home.nix 共用本文件，但整份配置被
# osConfig.programs.hyprland.enable 包住：只有 hosts/<主机>.nix 里打开了
# programs.hyprland 的机器（当前只有 nixos_zn）才会生成配置、才会拉起这些服务，
# 纯 Plasma 的机器上不会多出 waybar / hypridle。
#
# 配置语言：Hyprland 0.55 起官方配置语言是 Lua（~/.config/hypr/hyprland.lua），
# 这里用 home-manager 的 configType = "lua" 生成该文件；内容全部写在 extraConfig 里，
# 与官方 wiki 示例一一对应，方便直接照文档改。
{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:

let
  hyprEnable = osConfig.programs.hyprland.enable;
in
lib.mkIf hyprEnable {
  wayland.windowManager.hyprland = {
    enable = true;

    # Hyprland 与 xdg-desktop-portal-hyprland 都用 NixOS module
    # （hosts/nixos_zn.nix 的 programs.hyprland）装的那一份：package = null
    # 让 HM 只生成配置、不再装第二份，避免版本/mesa 不一致
    # （RDNA4 对 mesa 版本敏感，混版会掉帧）。
    package = null;
    portalPackage = null;

    # home.stateVersion 是 25.11，按 stateVersion 推断出的默认值仍是 hyprlang，
    # 所以必须显式指定 lua。
    configType = "lua";

    xwayland.enable = true;

    # systemd.enable 保持默认 true：生成的 Lua 里会加上
    # hl.on("hyprland.start", ...) → dbus-update-activation-environment + 启动
    # hyprland-session.target。waybar / hypridle 都挂在 hyprland-session.target 上，
    # 这样它们只在 Hyprland 会话里启动（Plasma 会话里 graphical-session.target 是
    # 活动的，直接挂 graphical-session.target 会让 Plasma 里也冒出 waybar）。

    extraConfig = ''
      -- ============================================================
      -- Hyprland Lua 配置（由 home-manager 生成，源文件 /etc/nixos/hyprland.nix）
      -- 改完 nixos-rebuild switch 后，在 Hyprland 里执行 hyprctl reload 生效
      -- 文档：https://wiki.hypr.land/
      -- ============================================================

      -- ---------- 常用程序 ----------
      -- 主修饰键：ALT。注意鼠标拖拽/缩放仍留在 SUPER（Windows 键）上——
      -- ALT + 左键 在 Blender 里是旋转视图、ALT + 右键 是缩放，不能让 WM 抢走。
      local mod         = "ALT"
      local terminal    = "wezterm"
      local menu        = "fuzzel"
      local fileManager = "dolphin"
      local browser     = "google-chrome"

      -- ---------- 显示器 ----------
      -- 这台机只有 HDMI-A-1：让 Hyprland 自己挑模式、位置和缩放。
      -- 想钉死就写 hl.monitor({ output = "HDMI-A-1", mode = "2560x1440@144", position = "0x0", scale = 1 })
      hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

      -- ---------- 环境变量 ----------
      hl.env("XCURSOR_SIZE", "24")
      hl.env("HYPRCURSOR_SIZE", "24")

      -- ---------- 外观 ----------
      hl.config({
          general = {
              gaps_in  = 5,
              gaps_out = 10,
              border_size = 2,
              col = {
                  active_border   = { colors = { "rgba(33ccffee)", "rgba(00ff99ee)" }, angle = 45 },
                  inactive_border = "rgba(595959aa)",
              },
              resize_on_border = true,
              allow_tearing    = false,
              layout           = "dwindle",
          },

          decoration = {
              rounding         = 8,
              rounding_power   = 2,
              active_opacity   = 1.0,
              inactive_opacity = 0.97,
              shadow = { enabled = true, range = 6, render_power = 3, color = 0xee1a1a1a },
              blur   = { enabled = true, size = 4, passes = 2, vibrancy = 0.1696 },
          },

          animations = { enabled = true },

          dwindle = { preserve_split = true },
          master  = { new_status = "master" },

          misc = {
              force_default_wallpaper = -1,    -- 想纯色背景就改成 0 或 1
              disable_hyprland_logo   = false,
          },

          input = {
              kb_layout    = "us",             -- 中文交给 fcitx5，键盘布局保持 us
              follow_mouse = 1,
              sensitivity  = 0,
              touchpad = { natural_scroll = false },
          },
      })

      -- 动画曲线 + 动画（官方默认值；想更“跟手”就调大 speed）
      hl.curve("easeOutQuint",   { type = "bezier", points = { { 0.23, 1 },    { 0.32, 1 } } })
      hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
      hl.curve("linear",         { type = "bezier", points = { { 0, 0 },       { 1, 1 } } })
      hl.curve("almostLinear",   { type = "bezier", points = { { 0.5, 0.5 },   { 0.75, 1 } } })
      hl.curve("quick",          { type = "bezier", points = { { 0.15, 0 },    { 0.1, 1 } } })
      hl.curve("easy",           { type = "spring", mass = 1, stiffness = 71.2633, dampening = 15.8273644 })

      hl.animation({ leaf = "global",        enabled = true, speed = 10,   bezier = "default" })
      hl.animation({ leaf = "border",        enabled = true, speed = 5.39, bezier = "easeOutQuint" })
      hl.animation({ leaf = "windows",       enabled = true, speed = 4.79, spring = "easy" })
      hl.animation({ leaf = "windowsIn",     enabled = true, speed = 4.1,  spring = "easy", style = "popin 87%" })
      hl.animation({ leaf = "windowsOut",    enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
      hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.73, bezier = "almostLinear" })
      hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.46, bezier = "almostLinear" })
      hl.animation({ leaf = "fade",          enabled = true, speed = 3.03, bezier = "quick" })
      hl.animation({ leaf = "layers",        enabled = true, speed = 3.81, bezier = "easeOutQuint" })
      hl.animation({ leaf = "layersIn",      enabled = true, speed = 4,    bezier = "easeOutQuint", style = "fade" })
      hl.animation({ leaf = "layersOut",     enabled = true, speed = 1.5,  bezier = "linear", style = "fade" })
      hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.79, bezier = "almostLinear" })
      hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
      hl.animation({ leaf = "workspaces",    enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" })
      hl.animation({ leaf = "workspacesIn",  enabled = true, speed = 1.21, bezier = "almostLinear" })
      hl.animation({ leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear" })
      hl.animation({ leaf = "zoomFactor",    enabled = true, speed = 7,    bezier = "quick" })

      -- ---------- 自启动（有 home-manager 模块的都不在这里：waybar/hypridle 走 systemd）----------
      hl.on("hyprland.start", function()
          hl.exec_cmd("fcitx5 -d --replace")                              -- 输入法（wayland 前端）
          hl.exec_cmd("${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent")   -- polkit 认证代理
          hl.exec_cmd("mako")                                             -- 通知
          hl.exec_cmd("wl-clip-persist --clipboard regular")               -- 剪贴板内容跨应用保留
          hl.exec_cmd("wl-paste --type text --watch cliphist store")       -- 剪贴板历史（文本）
          hl.exec_cmd("wl-paste --type image --watch cliphist store")      -- 剪贴板历史（图片）
      end)

      -- ---------- 快捷键 ----------
      hl.bind(mod .. " + Return",    hl.dsp.exec_cmd(terminal))
      hl.bind(mod .. " + Q",         hl.dsp.window.close())
      hl.bind(mod .. " + R",         hl.dsp.exec_cmd(menu))
      hl.bind(mod .. " + E",         hl.dsp.exec_cmd(fileManager))
      hl.bind(mod .. " + B",         hl.dsp.exec_cmd(browser))
      hl.bind(mod .. " + L",         hl.dsp.exec_cmd("hyprlock"))
      hl.bind(mod .. " + M",         hl.dsp.exit())
      hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("hyprctl reload"))

      -- 窗口：浮动 / 伪平铺 / 全屏 / 最大化 / 分割方向
      hl.bind(mod .. " + SHIFT + V", hl.dsp.window.float({ action = "toggle" }))
      hl.bind(mod .. " + P",         hl.dsp.window.pseudo())
      hl.bind(mod .. " + F",         hl.dsp.window.fullscreen({ action = "toggle" }))
      hl.bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
      hl.bind(mod .. " + J",         hl.dsp.layout("togglesplit"))

      -- 焦点（方向键 + hjkl；L 让给了右边，见下）
      hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
      hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
      hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
      hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
      hl.bind(mod .. " + H",     hl.dsp.focus({ direction = "left" }))
      hl.bind(mod .. " + K",     hl.dsp.focus({ direction = "up" }))
      hl.bind(mod .. " + CTRL + J", hl.dsp.focus({ direction = "down" }))

      -- 工作区 1..10；加 SHIFT 是“把当前窗口丢过去”
      for i = 1, 10 do
          local key = i % 10
          hl.bind(mod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
          hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
      end

      -- 鼠标滚轮切工作区
      hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
      hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

      -- 临时窗口（scratchpad）
      hl.bind(mod .. " + S",         hl.dsp.workspace.toggle_special("magic"))
      hl.bind(mod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

      -- 交换窗口 / 居中放置
      hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.swap({ direction = "left" }))
      hl.bind(mod .. " + SHIFT + right", hl.dsp.window.swap({ direction = "right" }))
      hl.bind(mod .. " + C",             hl.dsp.window.center())

      -- 鼠标拖拽移动 / 缩放窗口（用 SUPER，避开 Blender 的 ALT+鼠标）
      hl.bind("SUPER + mouse:272", hl.dsp.window.drag(),   { mouse = true })
      hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

      -- 剪贴板历史（fuzzel 选完直接进剪贴板）
      hl.bind(mod .. " + V", hl.dsp.exec_cmd("cliphist list | fuzzel --dmenu | cliphist decode | wl-copy"))

      -- 截图：整屏 / 选区，存 ~/Pictures/Screenshots 并同时进剪贴板
      hl.bind(mod .. " + Print",
          hl.dsp.exec_cmd('mkdir -p "$HOME/Pictures/Screenshots" && f="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png" && grim "$f" && wl-copy < "$f" && notify-send -i "$f" 截图 "$f"'))
      hl.bind(mod .. " + SHIFT + Print",
          hl.dsp.exec_cmd('mkdir -p "$HOME/Pictures/Screenshots" && f="$HOME/Pictures/Screenshots/$(date +%F_%H-%M-%S).png" && grim -g "$(slurp)" "$f" && wl-copy < "$f" && notify-send -i "$f" 截图 "$f"'))

      -- 音量 / 播放 / 亮度（锁屏时也生效）
      hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
      hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),        { locked = true, repeating = true })
      hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),       { locked = true, repeating = true })
      hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),     { locked = true, repeating = true })
      hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
      hl.bind("XF86AudioPause",       hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
      hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("playerctl next"),       { locked = true })
      hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
      hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), { locked = true, repeating = true })
      hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), { locked = true, repeating = true })

      -- ---------- 窗口规则 ----------
      -- 不理会应用的最大化请求（要最大化用 mod+SHIFT+F）
      hl.window_rule({
          name  = "suppress-maximize-events",
          match = { class = ".*" },
          suppress_event = "maximize",
      })

      -- XWayland 拖拽补丁（官方示例）
      hl.window_rule({
          name  = "fix-xwayland-drags",
          match = {
              class      = "^$",
              title      = "^$",
              xwayland   = true,
              float      = true,
              fullscreen = false,
              pin        = false,
          },
          no_focus = true,
      })

      -- 常见设置窗口浮动 + 居中
      hl.window_rule({
          name  = "float-settings",
          match = { class = "^(pavucontrol|blueman-manager|nm-connection-editor|org.pulseaudio.pavucontrol)$" },
          float  = true,
          size   = { "900", "640" },   -- Lua 里 size 是表达式表，不是 "900 640"
          center = true,
      })
    '';
  };

  # 让 nvim 的 lua-language-server 认识 hl.* API（Hyprland 自带 lua stub）
  xdg.configFile."hypr/.luarc.json".text = builtins.toJSON {
    workspace.library = [ "${pkgs.hyprland}/share/hypr/stubs" ];
    diagnostics.globals = [ "hl" ];
  };

  # 锁屏：hyprlock 找不到配置会直接报错退出，所以必须给一份
  xdg.configFile."hypr/hyprlock.conf".text = ''
    # 参考 hyprlock 自带示例；字体用已装的 0xProto
    $font = 0xProto Nerd Font Mono

    general {
        hide_cursor = true
    }

    animations {
        enabled = true
        bezier = linear, 1, 1, 0, 0
        animation = fadeIn, 1, 5, linear
        animation = fadeOut, 1, 5, linear
        animation = inputFieldDots, 1, 2, linear
    }

    background {
        monitor =
        path = screenshot
        blur_passes = 3
    }

    input-field {
        monitor =
        size = 20%, 5%
        outline_thickness = 3
        inner_color = rgba(0, 0, 0, 0.0)
        outer_color = rgba(33ccffee) rgba(00ff99ee) 45deg
        check_color = rgba(00ff99ee) rgba(ff6633ee) 120deg
        fail_color = rgba(ff6633ee) rgba(ff0066ee) 40deg
        font_color = rgb(143, 143, 143)
        fade_on_empty = false
        rounding = 15
        font_family = $font
        placeholder_text = 输入密码...
        fail_text = $PAMFAIL
        dots_spacing = 0.3
        position = 0, -20
        halign = center
        valign = center
    }

    label {
        monitor =
        text = $TIME
        font_size = 90
        font_family = $font
        position = -30, 0
        halign = right
        valign = top
    }

    label {
        monitor =
        text = cmd[update:60000] date +"%Y-%m-%d %A"
        font_size = 25
        font_family = $font
        position = -30, -150
        halign = right
        valign = top
    }
  '';

  # 状态栏：HM 模块负责配置 + 包；systemd 单元挂 hyprland-session.target，
  # 所以只在 Hyprland 会话里启动，不会在 Plasma 里冒出来
  programs.waybar = {
    enable = true;
    systemd = {
      enable = true;
      targets = [ "hyprland-session.target" ];
    };

    settings.mainBar = {
      layer = "top";
      position = "top";
      height = 32;
      spacing = 6;
      modules-left = [
        "hyprland/workspaces"
        "hyprland/submap"
      ];
      modules-center = [ "hyprland/window" ];
      modules-right = [
        "pulseaudio"
        "network"
        "cpu"
        "memory"
        "battery"
        "tray"
        "clock"
      ];

      "hyprland/workspaces" = {
        disable-scroll = true;
        all-outputs = true;
        on-click = "activate";
        format = "{id}";
      };
      "hyprland/window" = {
        max-length = 60;
        separate-outputs = true;
      };
      "hyprland/submap" = {
        format = "  {}";
        tooltip = false;
      };
      pulseaudio = {
        format = " {volume}%";
        format-muted = " 已静音";
        on-click = "pavucontrol";
      };
      network = {
        format-wifi = " {essid} {signalStrength}%";
        format-ethernet = " {ifname}";
        format-disconnected = " 无网络";
        tooltip-format = "{ifname}: {ipaddr}";
      };
      cpu = {
        format = " {usage}%";
        interval = 5;
      };
      memory = {
        format = " {used:0.1f}G";
        interval = 10;
      };
      battery = {
        format = "{capacity}%";
      };
      tray = {
        spacing = 10;
      };
      clock = {
        format = "{:%m-%d %H:%M}";
        format-alt = "{:%Y-%m-%d %A %H:%M}";
        tooltip-format = "<tt>{calendar}</tt>";
      };
    };

    style = ''
      * {
        font-family: "0xProto Nerd Font", "Noto Sans CJK SC", sans-serif;
        font-size: 12px;
        border: none;
        border-radius: 0;
        min-height: 0;
      }

      window#waybar {
        background: rgba(20, 22, 26, 0.85);
        color: #abb2bf;
      }

      #workspaces button {
        padding: 0 8px;
        color: #5c6370;
        background: transparent;
      }

      #workspaces button.active {
        color: #98c379;
      }

      #workspaces button.urgent {
        color: #e06c75;
      }

      #window,
      #clock,
      #cpu,
      #memory,
      #network,
      #pulseaudio,
      #battery,
      #tray,
      #submap {
        padding: 0 8px;
        color: #abb2bf;
      }

      #clock {
        color: #98c379;
      }

      #battery.warning {
        color: #e5c07b;
      }

      #battery.critical {
        color: #e06c75;
      }
    '';
  };

  # 空闲动作：5 分钟关屏、10 分钟锁屏。systemd 单元挂 hyprland-session.target，
  # 同样只在 Hyprland 会话里跑。
  services.hypridle = {
    enable = true;
    systemdTarget = "hyprland-session.target";
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "hyprctl dispatch dpms on";
        ignore_dbus_inhibit = false;
      };
      listener = [
        {
          timeout = 300;
          on-timeout = "hyprctl dispatch dpms off";
          on-resume = "hyprctl dispatch dpms on";
        }
        {
          timeout = 600;
          on-timeout = "hyprlock";
        }
      ];
    };
  };

  home.packages = with pkgs; [
    fuzzel
    hyprlock
    hyprpolkitagent
    mako
    cliphist
    wl-clipboard
    wl-clip-persist
    grim
    slurp
    brightnessctl
    playerctl
  ];
}
