# wezterm 终端配置（三台机共用的 home.nix 里 import）。
#
# 字体与 KDE 的 Konsole 对齐（Konsole 默认方案：0xProto Nerd Font Mono 14）。
#
# 为什么必须显式写字体回退链：wezterm 没有配置文件时，拉丁字形用**内置**的
# JetBrains Mono，其余码位一律交给 fontconfig 兜底。NixOS + zh_CN 环境下
# fontconfig 的兜底会挑到不适合终端的字体，中文因此“发虚”：
#
#   $ wezterm ls-fonts --text "字体模糊"        # 修之前
#     字/体 → Noto Fangsong KSS Rotated（韩文仿宋，笔画细）
#     模/糊 → Unifont（.otb 点阵位图字体，2x 下被放大 → 糊）
#   而且字宽不齐：Fangsong x_adv=16、Unifont x_adv=21.12（正常 2 格应为 20）
#
#   $ wezterm ls-fonts --text "字体模糊"        # 修之后
#     全部 → Noto Sans Mono CJK SC（等宽 CJK，x_adv=16 = 正好 2 格）
{
  ...
}:

{
  xdg.configFile."wezterm/wezterm.lua".text = ''
    -- 由 home-manager 生成（源文件 /etc/nixos/wezterm.nix）
    -- 改完 nixos-rebuild switch 后 wezterm 会自动重载（不用重开窗口）
    local wezterm = require 'wezterm'

    return {
      -- 显式回退链，顺序即优先级，按码位逐个回退：
      font = wezterm.font_with_fallback {
        -- 拉丁：与 Konsole 同款（0xProto Nerd Font Mono，KDE 里装在
        -- ~/.local/share/fonts/0xProto；机器上没有这个字体时 wezterm 会退到
        -- 下一项，所以把内置的 JetBrains Mono 放在后面兜底）
        "0xProto Nerd Font Mono",
        "JetBrains Mono",
        -- 中文：等宽 CJK，宽度正好 2 格。少了这一项，fontconfig 兜底会挑到
        -- Fangsong / Unifont —— 就是中文发虚的根源。
        "Noto Sans Mono CJK SC",
      },
      -- 与 Konsole 方案一致：14pt。wezterm 的 font_size 是 pt，2x 屏下按
      -- 192dpi 算 = 37px em，与 Konsole 14pt@192dpi 完全一样大。
      font_size = 14.0,

      -- Alt+1..9 切到第 1..9 个标签，Alt+0 切到第 10 个；Ctrl+数字 同样有效。
      -- ActivateTab 序号从 0 开始；标签不足时该键无动作，不会报错。
      keys = (function()
        local keys = {}
        for _, mods in ipairs { 'ALT', 'CTRL' } do
          for i = 1, 9 do
            keys[#keys + 1] = {
              key = tostring(i),
              mods = mods,
              action = wezterm.action.ActivateTab(i - 1),
            }
          end
          keys[#keys + 1] = {
            key = '0',
            mods = mods,
            action = wezterm.action.ActivateTab(9),
          }
        end
        return keys
      end)(),
    }
  '';
}
