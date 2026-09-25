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
      -- HDMI-A-1 = AOC 3840x2160 27"（EDID 报 60x34cm → PPI≈162）。
      -- 这里**不能**用 scale = "auto"：Hyprland 的 auto 是 PPI 启发式
      -- （>200 → 2，>140 → 1.5，否则 1），本屏 162 会落到 1.5 分数缩放 →
      -- 逻辑分辨率 3840/1.5 = 2560，界面比 Plasma 小一圈，且非整数缩放要被合成器
      -- 重采样，字就发虚。钉死整数 2（与 KDE 的缩放一致）= 1920x1080 逻辑，锐利。
      -- 临时改（不用 rebuild）：hyprctl keyword monitor HDMI-A-1,preferred,0x0,2
      hl.monitor({ output = "HDMI-A-1", mode = "preferred", position = "0x0", scale = 2 })
      -- 没写规则的输出（外接显示器）走 Hyprland 默认：preferred + auto scale

      -- ---------- X11 / XWayland：与 KDE 同一套做法（应用自己按 2x 渲染）----------
      -- 默认（force_zero_scaling=false）时 Hyprland 把 X11 画面整体拉伸 scale 倍：
      -- X 屏幕只有 1920x1080（≈81dpi），字必然糊。KDE 的等价设置是 kwinrc 里的
      -- [Xwayland] Scale=2（系统设置 → 显示 → 传统应用(X11) = 应用自己缩放）。
      hl.config({ xwayland = { force_zero_scaling = true } })
      -- 应用自己缩放之后就得知晓"缩放多少"，KDE 是分两路喂的，这里照抄：
      --   Xft.dpi  → krdb 写进 X 资源库（本文件下面 exec-once 的 xrdb -merge）
      --   GDK 缩放 → kde-gtk-config 起的 xsettingsd（本文件下面 exec-once 的 xsettingsd）

      -- ---------- 环境变量 ----------
      -- XCURSOR_SIZE 是给 X11 应用用的，force_zero_scaling 之后它们直接在
      -- 3840x2160 上渲染，光标要按物理像素给（KDE 的 Gtk/CursorThemeSize 也是 48）；
      -- HYPRCURSOR_SIZE 是 Hyprland 自己的逻辑尺寸（24 × scale 2 = 48 物理）。
      hl.env("XCURSOR_SIZE", "48")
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
          hl.exec_cmd("xrdb -merge $HOME/.config/hypr/xresources")         -- X11 的 Xft.dpi=192（KDE 里是 krdb 干的）
          hl.exec_cmd("xsettingsd -c $HOME/.config/xsettingsd/xsettingsd-hyprland.conf") -- X11 的 GTK：GDK 缩放=2（KDE 里是 kde-gtk-config 的 xsettingsd）
          hl.exec_cmd("fcitx5 -d --replace")                              -- 输入法（wayland 前端）
          hl.exec_cmd("${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent")   -- polkit 认证代理
          -- 通知改由 HyprPanel 的 astal notifd 提供（mako 会和它抢
          -- org.freedesktop.Notifications，所以这里不再自启 mako；mako/config 仍留着方便回退）
          hl.exec_cmd("wl-clip-persist --clipboard regular")               -- 剪贴板内容跨应用保留
          hl.exec_cmd("wl-paste --type text --watch cliphist store")       -- 剪贴板历史（文本）
          hl.exec_cmd("wl-paste --type image --watch cliphist store")      -- 剪贴板历史（图片）
          -- 刻意不启 blueman-applet：它的托盘图标左键=弹 blueman 窗口（容易和 HyprPanel
          -- 自带的蓝牙面板搞混），状态栏上只留 HyprPanel 那个蓝牙模块。要配对新设备时
          -- 手动跑 blueman-manager 即可（包还在）。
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
      -- ALT+F：真全屏。Chromium 系（Chrome/Chromium）在被**合成器**设为全屏时会
      -- 自己收起标签页/地址栏（Chromium v79 起的行为；那个“鼠标撞顶滑出工具栏”的
      -- immersive 模式只有 ChromeOS/macOS 有实现，Linux 上没有 pref/flag/扩展可改），
      -- 所以 Chrome 不走 maximized（会留 gaps_out 10 + border 2 = 12 逻辑
      -- = 24 物理 px 的缝），改用“浮动 + 精确铺满工作区”：浮动窗口不吃 gaps_out
      -- （general.float_gaps 未设 = 0），能真正贴边铺满且标签栏保留。
      -- Firefox 走真全屏，标签页由 programs.firefox 下发的
      -- browser.fullscreen.autohide=false 保住（见 configuration.nix）。
      local chrome_family = { "google-chrome", "chromium" }
      local function is_chrome_family(cls)
        for _, c in ipairs(chrome_family) do
          if cls == c or cls:sub(1, #c + 1) == c .. "-" then return true end
        end
        return false
      end

      -- 工作区上沿 = 状态栏（HyprPanel 的 bar-0，独占区）下沿。Monitor 结构里没有
      -- reserved/work-area 字段，所以从同名 layer surface 的 y+h 取（本机 44）。
      local function work_top()
        local top = 0
        for _, l in ipairs(hl.get_layers({ namespace = "bar-0" })) do
          if l.y == 0 and l.y + l.h > top then top = l.y + l.h end
        end
        return top
      end

      -- w.at / w.size 在 Lua 里可能是 {x=,y=}、{[1],[2]} 或 "0,44" 字符串
      local function rc(v, i)
        if type(v) == "number" then return v end
        if type(v) == "table" then return v[i] or v[i == "x" and 1 or 2] end
        if type(v) == "string" then
          local a, b = v:match("(%-?%d+)[,%sx]+(%-?%d+)")
          return tonumber(i == "x" and a or b)
        end
        return nil
      end

      hl.bind(mod .. " + F", function()
        local w = hl.get_active_window()
        if not w then return end
        local mon = w.monitor
        if w.fullscreen ~= 0 then                        -- 1 = maximized，2 = 真全屏
          hl.dispatch(hl.dsp.window.fullscreen({
            mode = w.fullscreen == 2 and "fullscreen" or "maximized",
            action = "unset",
          }))
        elseif is_chrome_family(w.class) and mon then
          local top = work_top()
          local ax, ay = rc(w.at, "x"), rc(w.at, "y")
          local sw, sh = rc(w.size, "x"), rc(w.size, "y")
          local known = ax and ay and sw and sh
          local filled = known
            and ax <= mon.x + 1 and ay <= mon.y + top + 1
            and sw >= mon.width - 2 and sh >= mon.height - top - 2
          if w.floating and (filled or not known) then
            hl.dispatch(hl.dsp.window.float({ action = "unset" }))   -- 回平铺
          else
            -- 必须先 float 再 resize/move：tiled/maximized 状态下 move/resize 被忽略，
            -- 而且顺序必须是先 resize 后 move（反了会算出负坐标）。
            hl.dispatch(hl.dsp.window.float({ action = "set" }))
            hl.dispatch(hl.dsp.window.resize({ x = mon.width, y = mon.height - top }))
            hl.dispatch(hl.dsp.window.move({ x = mon.x, y = mon.y + top }))
          end
        else
          hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set" }))
        end
      end)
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

      -- 循环切窗口（ALT+Tab 下一个 / ALT+SHIFT+Tab 上一个，类似 alt-tab）
      hl.bind(mod .. " + Tab",         hl.dsp.window.cycle_next())
      hl.bind(mod .. " + SHIFT + Tab", hl.dsp.window.cycle_next({ next = false }))
      -- ALT+N：切通知 DND（临时恢复/再静音）；ALT+SHIFT+N：清掉当前所有
      -- ALT+N：开/关 HyprPanel 的通知中心（DND 开关、清空按钮都在面板里；
      -- 原 mako 的 ALT+SHIFT+N 清空通知已并入该面板，故删掉）
      hl.bind(mod .. " + N",         hl.dsp.exec_cmd("${pkgs.astal.io}/bin/astal -i hyprpanel -t notificationsmenu"))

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

  # X11(XWayland) 应用的 X 资源 —— KDE 那边由 krdb 写同样的内容（plasma-workspace
  # 的 krdb.cpp：把字体 DPI 落到 X 资源库的 Xft.dpi）。force_zero_scaling=true 后
  # X11 应用直接在 3840x2160 上渲染，必须告诉它们 DPI=192，否则按 EDID 的 163dpi
  # 算出来的又是分数缩放，白改。
  xdg.configFile."hypr/xresources".text = ''
    Xft.dpi: 192
    Xft.antialias: 1
    Xft.hinting: 1
    Xft.hintstyle: hintslight
    Xft.rgba: none
    Xft.lcdfilter: lcddefault
  '';

  # X11 的 GTK 应用靠 XSETTINGS 才知道缩放因子/字体 DPI —— KDE 里跑的是
  # kde-gtk-config 的 xsettingsd（配置在 ~/.config/xsettingsd/xsettingsd.conf，
  # 键值就是下面这份）。Hyprland 会话里没有它，所以自己起一个。
  # 注意用单独的文件路径：**不要**占 ~/.config/xsettingsd/xsettingsd.conf，
  # 那是 Plasma 会话里 KDE 自己写的，抢过来会让 KDE 改缩放时写不进去。
  xdg.configFile."xsettingsd/xsettingsd-hyprland.conf".text = ''
    Gdk/WindowScalingFactor 2
    Gdk/UnscaledDPI 98304
    Xft/DPI 196608
    Gtk/CursorThemeName "breeze_cursors"
    Gtk/CursorThemeSize 48
    Gtk/FontName "0xProto Nerd Font,  10"
  '';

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

  # 通知：mako（由 hyprland.lua 里的 exec_cmd 启动）。需求是"右上角别弹提示"：
  # mako 的 invisible 只能写在 criteria 段里，所以全局保留显示能力，用
  # do-not-disturb 模式把通知全部隐身，hyprland.lua 启动 mako 后立刻
  # makoctl mode -a do-not-disturb。ALT+N 切 DND（临时恢复/再静音），
  # ALT+SHIFT+N 清掉当前所有通知。
  xdg.configFile."mako/config".text = ''
    anchor=top-right
    layer=top
    max-visible=5
    default-timeout=8000

    [mode=do-not-disturb]
    invisible=1
  '';

  # ---------- HyprPanel（替代 waybar 的整套 bar/控制中心）----------
  # 试用阶段：waybar 配置先留着（nix 里没删），需要时 `systemctl --user start waybar` 即可回退。
  programs.hyprpanel = {
    enable = true;

    # 刻意**不用** HM 的 settings：那会把 config.json 做成 /nix/store 的只读软链，
    # HyprPanel 自己保存设置时报「符号链接的层数过多」。改成一次性种子：
    # 首次激活落一份真实的 config.json，之后由 HyprPanel 自己的设置界面读写，
    # 改完不用 rebuild（改回 nix 管理也能随时切回来）。
    # mkForce {} 是必须的：HM 模块会给 settings 塞 bar.customModules.hypridle.*，
    # 只要 settings 非空它就会把 config.json 做成 store 软链（进而每次 rebuild
    # 覆盖掉 GUI 里改的设置）。mkForce {} → 不再生成该文件，交给 HyprPanel 自己管。
    settings = lib.mkForce { };
  };

  home.activation.hyprpanelSeed = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    cfg="$HOME/.config/hyprpanel/config.json"
    if [ ! -e "$cfg" ] || [ -L "$cfg" ]; then
      run mkdir -p "$(dirname "$cfg")"
      run cp -f ${pkgs.writeText "hyprpanel-seed.json" (builtins.toJSON {
        # 必须显式写 hyprland：默认值 'gdk' 只有在会话里设了 GDK_SCALE 时才正确。
        # 本会话没设 GDK_SCALE → HyprPanel 把 3840(物理) 当逻辑宽度算下拉菜单位置，
        # 最右侧模块（时钟）的日历菜单会越出屏幕右边被裁掉（显示不全）。
        scalingPriority = "hyprland";
        bar = {
          location = "top";
          clock.format = "%m-%d %H:%M";
          bluetooth.label = false;
          network.label = false;
          volume.label = true;
          layouts."*" = {
            left = [ "dashboard" "workspaces" "windowtitle" ];
            middle = [ "media" ];
            right = [ "volume" "network" "bluetooth" "cpu" "ram" "systray" "notifications" "clock" ];
          };
        };
      })} "$cfg"
      run chmod u+w "$cfg"
    fi
  '';

  # HM 的 hyprpanel 模块把单元挂在 wayland.systemd.target（= graphical-session.target）上，
  # 那样 Plasma 会话里也会冒出一条 bar；这里强制改挂 hyprland-session.target，
  # 与 waybar / hypridle 的做法保持一致。
  systemd.user.services.hyprpanel = {
    Unit.PartOf = lib.mkForce [ "hyprland-session.target" ];
    Unit.After = lib.mkForce [ "hyprland-session.target" ];
    Unit.ConditionEnvironment = lib.mkForce "WAYLAND_DISPLAY";
    Install.WantedBy = lib.mkForce [ "hyprland-session.target" ];
  };

  # 状态栏：HM 模块负责配置 + 包；systemd 单元挂 hyprland-session.target，
  # 所以只在 Hyprland 会话里启动，不会在 Plasma 里冒出来
  # waybar 蓝牙模块用的 GTK 菜单（原生方案，当前未启用：见 bluetooth 模块注释）
  xdg.configFile."waybar/bt-menu.xml".text = ''
    <?xml version="1.0" encoding="UTF-8"?>
    <interface>
      <object class="GtkMenu" id="menu">
        <child>
          <object class="GtkMenuItem" id="connect">
            <property name="label">连接音箱（JBL Flip Essential）</property>
          </object>
        </child>
        <child>
          <object class="GtkMenuItem" id="disconnect">
            <property name="label">断开音箱</property>
          </object>
        </child>
        <child>
          <object class="GtkSeparatorMenuItem" id="sep1"/>
        </child>
        <child>
          <object class="GtkMenuItem" id="power_on">
            <property name="label">蓝牙 开</property>
          </object>
        </child>
        <child>
          <object class="GtkMenuItem" id="power_off">
            <property name="label">蓝牙 关</property>
          </object>
        </child>
        <child>
          <object class="GtkSeparatorMenuItem" id="sep2"/>
        </child>
        <child>
          <object class="GtkMenuItem" id="blueman">
            <property name="label">打开 blueman（配对新设备）</property>
          </object>
        </child>
      </object>
    </interface>
  '';

  # 已改用 HyprPanel（见上）。切回 waybar：把 enable 改回 true + rebuild。
  programs.waybar = {
    enable = false;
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
        "bluetooth"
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
      # 蓝牙：状态显示 + 点击/右键操作（blueman 提供配对/连接的窗口；右键切换开关）
      bluetooth = {
        format = " 蓝牙";
        format-on = " 蓝牙";
        format-connected = " {device_alias}";
        format-off = " 蓝牙关";
        format-disabled = " 蓝牙关";
        format-no-controller = " 无蓝牙";
        max-length = 24;
        tooltip-format = "{controller_alias}  {controller_address}";
        tooltip-format-connected = "{controller_alias}  {controller_address}\n已连接：\n{device_enumerate}";
        tooltip-format-enumerate-connected = "  {device_alias}  {device_address}";
        # 左键弹下拉面板：bt-menu = fuzzel 顶部右侧弹出（方向键选、回车执行、Esc 取消）
        # （waybar 原生 GTK 菜单也配过 —— waybar/bt-menu.xml + menu/menu-file/menu-actions，
        #  但在这台机上弹出后会被合成器/r 立即收掉，所以改用 fuzzel 面板。）
        on-click = "bt-menu";
        # 右键仍然是一键开关适配器（不想开菜单时用）
        on-click-right = "sh -c 'bluetoothctl show | grep -q \"Powered: yes\" && bluetoothctl power off || bluetoothctl power on'";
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
      #bluetooth,
      #battery,
      #tray,
      #submap {
        padding: 0 8px;
        color: #abb2bf;
      }

      #clock {
        color: #98c379;
      }

      #bluetooth.connected {
        color: #98c379;
      }

      menu {
        background: rgba(20, 22, 26, 0.95);
        border: 1px solid #3c4048;
        padding: 4px;
        color: #abb2bf;
      }

      menuitem {
        padding: 4px 10px;
      }

      menuitem:hover {
        background: #3c4048;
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
    xsettingsd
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

    # 蓝牙下拉面板：waybar 蓝牙模块左键调用，fuzzel 从状态栏右上角弹出
    (writeShellScriptBin "bt-menu" ''
      set -eu
      mac="04:CB:88:B8:E8:E5"   # JBL Flip Essential
      pick=$(printf '%s\n' \
        "连接音箱（JBL Flip Essential）" \
        "断开音箱" \
        "蓝牙 开" \
        "蓝牙 关" \
        "打开 blueman（配对新设备）" |
        fuzzel --dmenu --prompt="蓝牙> " --lines=5 --width=34 \
               --anchor=top-right --x-margin=8 --y-margin=36 \
               --background-color=14161ae6 --text-color=abb2bfff --prompt-color=98c379ff \
               --selection-color=3c4048ff --selection-text-color=98c379ff \
               --border-color=3c4048ff --border-width=1 --border-radius=6) || exit 0
      [ -n "$pick" ] || exit 0
      case "$pick" in
        连接*)   exec ${bluez}/bin/bluetoothctl connect "$mac" ;;
        断开*)   exec ${bluez}/bin/bluetoothctl disconnect "$mac" ;;
        "蓝牙 开") exec ${bluez}/bin/bluetoothctl power on ;;
        "蓝牙 关") exec ${bluez}/bin/bluetoothctl power off ;;
        打开*)   exec ${blueman}/bin/blueman-manager ;;
      esac
    '')
  ];
}
