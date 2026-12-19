-- UI estilo devaslife/craftzdog: incline, tabs, dashboard propio, notificaciones, picker grande.
local neon = require("neon")

local logo = [[
███╗   ██╗███████╗ ██████╗ ███╗   ██╗   ██╗   ██╗██╗███╗   ███╗
████╗  ██║██╔════╝██╔═══██╗████╗  ██║   ██║   ██║██║████╗ ████║
██╔██╗ ██║█████╗  ██║   ██║██╔██╗ ██║   ██║   ██║██║██╔████╔██║
██║╚██╗██║██╔══╝  ██║   ██║██║╚██╗██║   ╚██╗ ██╔╝██║██║╚██╔╝██║
██║ ╚████║███████╗╚██████╔╝██║ ╚████║    ╚████╔╝ ██║██║ ╚═╝ ██║
╚═╝  ╚═══╝╚══════╝ ╚═════╝ ╚═╝  ╚═══╝     ╚═══╝  ╚═╝╚═╝     ╚═╝
                 U L T I M A T E  ·  agentic IDE                ]]

return {
  -- Nombre de archivo flotante en cada ventana (incline, craftzdog)
  {
    "b0o/incline.nvim",
    event = "BufReadPre",
    priority = 1200,
    config = function()
      local ok, osaka = pcall(require, "solarized-osaka.colors")
      local c = ok and osaka.setup() or {}
      require("incline").setup({
        highlight = {
          groups = {
            InclineNormal = { guibg = c.magenta500 or "#d33682", guifg = c.base04 or "#001014" },
            InclineNormalNC = { guifg = c.violet500 or "#6c71c4", guibg = c.base03 or "#002b36" },
          },
        },
        window = { margin = { vertical = 0, horizontal = 1 }, zindex = 10 },
        hide = { cursorline = true },
        render = function(props)
          local filename = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(props.buf), ":t")
          if filename == "" then
            filename = "[sin nombre]"
          end
          if vim.bo[props.buf].modified then
            filename = "[+] " .. filename
          end
          local icon, hl = require("mini.icons").get("file", filename)
          return { { icon, group = hl }, { " " }, { filename } }
        end,
      })
    end,
  },

  -- Tabs arriba (bufferline en modo tabs, como en el video 2024)
  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        mode = "tabs",
        show_buffer_close_icons = false,
        show_close_icon = false,
        separator_style = "slant",
        always_show_bufferline = false,
      },
    },
  },

  -- Mensajes: filtra ruido, notifica al SO cuando Neovim no tiene foco (Linux)
  {
    "folke/noice.nvim",
    opts = function(_, opts)
      opts.routes = opts.routes or {}
      table.insert(
        opts.routes,
        { filter = { event = "notify", find = "No information available" }, opts = { skip = true } }
      )
      -- pyright/basedpyright avisan con nivel ERROR al abrir un segundo buffer sin nombre
      -- (misma URI file:///): es inofensivo, el servidor solo ignora la copia
      table.insert(opts.routes, {
        filter = { event = "notify", find = "Received redundant open text document command" },
        opts = { skip = true },
      })
      table.insert(opts.routes, { filter = { event = "msg_show", find = "written" }, opts = { skip = true } })
      if vim.fn.executable("notify-send") == 1 then
        local focused = true
        vim.api.nvim_create_autocmd("FocusGained", {
          callback = function()
            focused = true
          end,
        })
        vim.api.nvim_create_autocmd("FocusLost", {
          callback = function()
            focused = false
          end,
        })
        table.insert(opts.routes, 1, {
          filter = {
            cond = function()
              return not focused
            end,
          },
          view = "notify_send",
          opts = { stop = false },
        })
      end
      opts.commands = { all = { view = "split", opts = { enter = true, format = "details" }, filter = {} } }
      opts.presets = vim.tbl_extend("force", opts.presets or {}, { lsp_doc_border = true })
    end,
  },

  -- Snacks: dashboard, picker 90%, notificaciones, imágenes, lazygit con tema
  {
    "folke/snacks.nvim",
    opts = {
      dashboard = {
        preset = {
          header = logo,
          keys = {
            { icon = " ", key = "f", desc = "Buscar archivo", action = ":lua Snacks.dashboard.pick('files')" },
            { icon = " ", key = "n", desc = "Nuevo archivo", action = ":ene | startinsert" },
            { icon = " ", key = "g", desc = "Buscar texto", action = ":lua Snacks.dashboard.pick('live_grep')" },
            { icon = " ", key = "r", desc = "Recientes", action = ":lua Snacks.dashboard.pick('oldfiles')" },
            { icon = " ", key = "p", desc = "Proyectos", action = ":lua Snacks.picker.projects()" },
            { icon = "󰊢 ", key = "G", desc = "Lazygit", action = ":lua Snacks.lazygit()" },
            {
              icon = "󰚩 ",
              key = "a",
              desc = "Claude Code",
              action = ":ClaudeCode",
              enabled = neon.has_ai("claudecode") and vim.fn.executable("claude") == 1,
            },
            {
              icon = " ",
              key = "c",
              desc = "Config",
              action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})",
            },
            { icon = " ", key = "s", desc = "Restaurar sesión", section = "session" },
            { icon = " ", key = "x", desc = "Lazy Extras", action = ":LazyExtras" },
            { icon = "󰒲 ", key = "l", desc = "Lazy", action = ":Lazy" },
            { icon = " ", key = "q", desc = "Salir", action = ":qa" },
          },
        },
      },
      notifier = { timeout = 5000, style = "compact" },
      scroll = { enabled = false },
      indent = { enabled = true },
      words = { enabled = true },
      statuscolumn = { enabled = true },
      image = { enabled = not neon.is_win and not neon.opsec }, -- OPSEC: sin ImageMagick ni imágenes remotas (píxeles de rastreo)
      explorer = { replace_netrw = false }, -- oil.nvim maneja directorios
      picker = {
        sources = {
          files = { hidden = true },
          grep = { hidden = true },
          explorer = { hidden = true },
        },
        layouts = {
          default = { layout = { width = 0.9, height = 0.9 } },
        },
      },
      lazygit = {
        configure = true,
        theme = { activeBorderColor = { fg = "WarningMsg", bold = true } },
      },
    },
  },

  -- which-key: nombres de grupos propios
  {
    "folke/which-key.nvim",
    opts = {
      preset = "helix",
      spec = {
        { ";", group = "pickers/herramientas" },
        { "<leader>y", group = "copiar para agentes", icon = "󰆏" },
        { "<leader>a", group = "ai / agentes", icon = "󰚩" },
        { "<localleader>m", group = "molten (jupyter)" },
        { "<leader>F", group = "flutter", icon = "" },
      },
    },
  },

  -- Statusline: añade el estado de Claude Code si está conectado
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, 1, {
        function()
          return "󰚩 claude"
        end,
        cond = function()
          local ok, cc = pcall(require, "claudecode")
          return ok and type(cc.is_claude_connected) == "function" and cc.is_claude_connected() or false
        end,
        color = function()
          return { fg = Snacks.util.color("Special") }
        end,
      })
    end,
  },
}
