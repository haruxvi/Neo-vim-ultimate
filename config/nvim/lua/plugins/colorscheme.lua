-- Solarized Osaka (craftzdog) — transparente y "vivid" como en el video 2027.
-- Cambia de tema con <leader>uC o en ~/.config/neon/settings.json ("colorscheme").
local neon = require("neon")

return {
  {
    "craftzdog/solarized-osaka.nvim",
    lazy = false,
    priority = 1000,
    opts = function()
      local transparent = neon.settings.transparent
      return {
        style = neon.settings.osaka_style == "vivid" and "vivid" or "",
        transparent = transparent,
        terminal_colors = true,
        styles = {
          comments = { italic = true },
          keywords = { italic = true },
          sidebars = transparent and "transparent" or "dark",
          floats = transparent and "transparent" or "dark",
        },
        sidebars = { "qf", "help", "terminal", "snacks_terminal", "trouble" },
        on_highlights = function(hl, c)
          hl.FloatBorder = { fg = c.cyan500, bg = c.none }
          hl.WinSeparator = { fg = c.base01, bg = c.none }
          hl.CursorLineNr = { fg = c.yellow500, bold = true }
          hl.SnacksPickerBorder = { fg = c.cyan500 }
          hl.SnacksDashboardHeader = { fg = c.cyan500 }
          hl.SnacksDashboardKey = { fg = c.magenta500 }
          hl.MoltenOutputBorder = { fg = c.violet500 }
        end,
      }
    end,
  },
  -- Alternativas (carga diferida, aparecen en <leader>uC)
  { "rebelot/kanagawa.nvim", lazy = true }, -- favorito de Gentleman Programming
  { "scottmckendry/cyberdream.nvim", lazy = true, opts = { transparent = true } }, -- modo neón
  { "catppuccin/nvim", name = "catppuccin", lazy = true },
}
