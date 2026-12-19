-- Lo que le faltaba a la terminal para sentirse como un IDE completo (VS Code / JetBrains):
--   · navegador a elección acoplado junto al código (como Wave) ......... <leader>W
--   · teléfono acoplado: emulador Android, simulador iOS o teléfono real .. <leader>M
--   · vista previa en vivo de HTML/Markdown/SVG en ese navegador
--   · breadcrumbs (dropbar), outline de símbolos, code lens
--   · conflictos de merge estilo VS Code (lua/neon/conflicts.lua)
--   · teclas de VS Code: F5/F9/F10/F11 depurar, F2 renombrar, F12 definición, Ctrl+P, Ctrl+clic
--   · menú del clic derecho con acciones del LSP
-- Los atajos globales (<leader>W, <leader>M, Ctrl+P, F2, F12...) están en lua/config/keymaps.lua.
local neon = require("neon")

return {
  -- ── navegador y teléfono ───────────────────────────────────────────────
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader>W", group = "web / navegador", icon = { icon = "󰖟 ", color = "cyan" } },
        { "<leader>M", group = "móvil / teléfono", icon = { icon = "󰄜 ", color = "green" } },
        { "<leader>gx", group = "conflictos", icon = { icon = " ", color = "red" } },
        { "<leader>k", group = "contenedores (compose)", icon = { icon = " ", color = "blue" } },
      },
    },
  },
  -- Vista previa en vivo (HTML, Markdown, AsciiDoc, SVG) servida desde Neovim, sin Node
  {
    "brianhuster/live-preview.nvim",
    cmd = "LivePreview",
    opts = function()
      return {
        port = 5500,
        browser = "default",
        dynamic_root = false,
        sync_scroll = true,
      }
    end,
    config = function(_, opts)
      require("livepreview.config").set(opts)
      -- Se abre en el navegador acoplado de Neon en vez del predeterminado del sistema
      local ok, utils = pcall(require, "livepreview.utils")
      if ok and type(utils.open_browser) == "function" then
        utils.open_browser = function(url)
          require("neon.web").open(url)
        end
      end
    end,
  },

  -- ── IDE ───────────────────────────────────────────────────────────────
  -- Breadcrumbs estilo VS Code: ruta › clase › función (clic para navegar)
  {
    "Bekaboo/dropbar.nvim",
    cond = neon.settings.ui.breadcrumbs ~= false,
    event = "LazyFile",
    keys = {
      {
        "<leader>;",
        function()
          require("dropbar.api").pick()
        end,
        desc = "Breadcrumbs: saltar a un símbolo",
      },
    },
    opts = {},
  },

  -- (conflictos de merge estilo VS Code: lua/neon/conflicts.lua, atajos <leader>gx en keymaps.lua)

  -- (code lens: se activa en plugins/lsp.lua con la API nueva de Neovim 0.12)

  -- Teclas de VS Code: depurar con F5/F9/F10/F11 y abrir archivos con Ctrl+P
  {
    "mfussenegger/nvim-dap",
    optional = true,
    keys = {
      {
        "<F5>",
        function()
          require("dap").continue()
        end,
        desc = "Depurar: continuar / iniciar",
      },
      {
        "<S-F5>",
        function()
          require("dap").terminate()
        end,
        desc = "Depurar: detener",
      },
      {
        "<F9>",
        function()
          require("dap").toggle_breakpoint()
        end,
        desc = "Breakpoint",
      },
      {
        "<F10>",
        function()
          require("dap").step_over()
        end,
        desc = "Depurar: paso por encima",
      },
      {
        "<F11>",
        function()
          require("dap").step_into()
        end,
        desc = "Depurar: entrar",
      },
      {
        "<S-F11>",
        function()
          require("dap").step_out()
        end,
        desc = "Depurar: salir",
      },
    },
  },
  {
    "stevearc/overseer.nvim",
    optional = true,
    keys = {
      { "<C-F5>", "<cmd>OverseerRun<cr>", desc = "Ejecutar tarea (sin depurar)" },
    },
  },
}
