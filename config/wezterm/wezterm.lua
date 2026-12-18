-- ── Neon Vim Ultimate · WezTerm (Windows / macOS / Linux) ─────────────────
-- Terminal GPU, multiplataforma, con protocolo gráfico kitty (imágenes en Neovim/molten).
-- Docs: https://wezterm.org/config/files.html
local wezterm = require("wezterm")
local act = wezterm.action
local config = wezterm.config_builder()

local triple = wezterm.target_triple
local is_win = triple:find("windows") ~= nil
local is_mac = triple:find("darwin") ~= nil

-- Paleta Neon Osaka (igual a Ghostty y a solarized-osaka.nvim vivid)
config.color_schemes = {
  ["Neon Osaka"] = {
    foreground = "#91a8aa",
    background = "#031219",
    cursor_bg = "#32b9aa",
    cursor_fg = "#002831",
    cursor_border = "#32b9aa",
    selection_bg = "#0b3a47",
    selection_fg = "#c7d6d6",
    scrollbar_thumb = "#0b3a47",
    split = "#0b3a47",
    ansi = { "#002831", "#f86265", "#94b109", "#d49a0a", "#529ef9", "#f8579a", "#32b9aa", "#f0ebdc" },
    brights = { "#6e8b95", "#fb5c41", "#a3c41a", "#e6ae2a", "#73b3ff", "#8987d3", "#5fd4c6", "#fdf7e7" },
    tab_bar = {
      background = "#031219",
      active_tab = { bg_color = "#32b9aa", fg_color = "#031219", intensity = "Bold" },
      inactive_tab = { bg_color = "#002831", fg_color = "#6e8b95" },
      inactive_tab_hover = { bg_color = "#0b3a47", fg_color = "#c7d6d6" },
      new_tab = { bg_color = "#031219", fg_color = "#6e8b95" },
      new_tab_hover = { bg_color = "#0b3a47", fg_color = "#f8579a" },
    },
  },
}
config.color_scheme = "Neon Osaka"
-- Privacidad: WezTerm no consulta GitHub por versiones nuevas
config.check_for_updates = false
config.show_update_window = false

config.font = wezterm.font_with_fallback({
  "BlexMono Nerd Font",
  "JetBrainsMono Nerd Font",
  "Symbols Nerd Font Mono",
})
config.font_size = is_mac and 14 or 11.5
config.line_height = 1.05

config.window_background_opacity = 0.88
config.window_padding = { left = 8, right = 8, top = 8, bottom = 4 }
config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = true
config.hide_tab_bar_if_only_one_tab = true
config.default_cursor_style = "BlinkingBlock"
config.audible_bell = "Disabled"
config.max_fps = 120
config.scrollback_lines = 20000

-- Teclado moderno: distingue <C-i>/<Tab>, Shift+Enter, etc. (Neovim y agentes)
config.enable_kitty_keyboard = true
config.enable_kitty_graphics = true

if is_win then
  config.default_prog = { "pwsh.exe", "-NoLogo" }
  config.win32_system_backdrop = "Acrylic"
  config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
  config.launch_menu = {
    { label = "Herdr (agentes)", args = { "herdr" } },
    { label = "PowerShell 7", args = { "pwsh.exe", "-NoLogo" } },
    { label = "WSL", args = { "wsl.exe", "--cd", "~" } },
    { label = "Git Bash", args = { "C:\\Program Files\\Git\\bin\\bash.exe", "-l" } },
  }
elseif is_mac then
  config.macos_window_background_blur = 20
  config.window_decorations = "RESIZE"
  config.send_composed_key_when_left_alt_is_pressed = false
  config.launch_menu = { { label = "Herdr (agentes)", args = { "herdr" } } }
else
  config.window_decorations = "RESIZE"
  config.launch_menu = { { label = "Herdr (agentes)", args = { "herdr" } } }
end

config.keys = {
  -- Lanzador (Herdr, pwsh, WSL...)
  { key = "l", mods = "CTRL|SHIFT", action = act.ShowLauncher },
  -- Pantalla completa sin chocar con Alt+Enter de las apps
  { key = "Enter", mods = "ALT", action = act.DisableDefaultAssignment },
  { key = "F11", action = act.ToggleFullScreen },
}

return config
