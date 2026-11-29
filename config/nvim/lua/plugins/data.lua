-- Ciencia de datos: Jupyter dentro de Neovim (molten), .ipynb editables (jupytext),
-- celdas "# %%" estilo Spyder/PyCharm, Quarto, REPL IPython (iron) y CSV como tabla.
-- Kernel listo para usar: "neon-ds" (pandas, numpy, matplotlib, seaborn, sklearn, polars...).
local neon = require("neon")

if not neon.has_profile("data") then
  return {}
end

-- Imágenes inline solo en terminales con protocolo gráfico kitty (Ghostty, kitty, WezTerm)
local term = (vim.env.TERM_PROGRAM or "") .. (vim.env.TERM or "")
local image_ok = not neon.is_win
  and (term:match("ghostty") or term:match("kitty") or term:match("WezTerm")) ~= nil
  and (vim.fn.executable("magick") == 1 or vim.fn.executable("convert") == 1)

local nb = function(fn)
  return function()
    require("neon.notebook")[fn]()
  end
end
local data_ft = { "python", "markdown", "quarto", "r", "julia" }

return {
  {
    "3rd/image.nvim",
    cond = image_ok,
    lazy = true,
    opts = {
      backend = "kitty",
      processor = "magick_cli",
      integrations = { markdown = { enabled = false } }, -- snacks.image ya pinta markdown
      max_width = 100,
      max_height = 12,
      max_height_window_percentage = math.huge,
      max_width_window_percentage = math.huge,
      window_overlap_clear_enabled = true,
      tmux_show_only_in_active_window = true,
    },
  },

  {
    "benlubas/molten-nvim",
    version = "^1.0.0",
    build = ":UpdateRemotePlugins",
    ft = data_ft,
    cmd = { "MoltenInit", "MoltenEvaluateLine", "MoltenEvaluateOperator", "MoltenEvaluateVisual", "MoltenInfo" },
    dependencies = image_ok and { "3rd/image.nvim" } or {},
    init = function()
      vim.g.molten_image_provider = image_ok and "image.nvim" or "none"
      vim.g.molten_auto_image_popup = not image_ok -- sin imágenes inline: abre el visor del SO
      vim.g.molten_output_win_max_height = 20
      vim.g.molten_output_win_border = "rounded"
      vim.g.molten_auto_open_output = false
      vim.g.molten_virt_text_output = true
      vim.g.molten_virt_lines_off_by_1 = true
      vim.g.molten_wrap_output = true
      vim.g.molten_enter_output_behavior = "open_and_enter"
      vim.g.molten_use_border_highlights = true
    end,
    keys = {
      { "<localleader>mi", nb("init"), desc = "Iniciar kernel", ft = data_ft },
      { "<localleader>c", nb("run_cell"), desc = "Ejecutar celda", ft = data_ft },
      { "<localleader>n", nb("run_cell_and_next"), desc = "Ejecutar celda y avanzar", ft = data_ft },
      { "<localleader>a", nb("run_above"), desc = "Ejecutar celdas de arriba", ft = data_ft },
      { "<localleader>A", nb("run_all"), desc = "Ejecutar todo", ft = data_ft },
      { "<localleader>N", nb("new_cell"), desc = "Nueva celda", ft = data_ft },
      { "<localleader>l", "<cmd>MoltenEvaluateLine<cr>", desc = "Ejecutar línea", ft = data_ft },
      { "<localleader>e", "<cmd>MoltenEvaluateOperator<cr>", desc = "Ejecutar operador", ft = data_ft },
      { "<localleader>r", ":<C-u>MoltenEvaluateVisual<cr>gv", mode = "x", desc = "Ejecutar selección", ft = data_ft },
      { "<localleader>rr", "<cmd>MoltenReevaluateCell<cr>", desc = "Re-ejecutar celda", ft = data_ft },
      { "<localleader>o", "<cmd>noautocmd MoltenEnterOutput<cr>", desc = "Entrar a la salida", ft = data_ft },
      { "<localleader>h", "<cmd>MoltenHideOutput<cr>", desc = "Ocultar salida", ft = data_ft },
      { "<localleader>d", "<cmd>MoltenDelete<cr>", desc = "Borrar salida de celda", ft = data_ft },
      { "<localleader>x", "<cmd>MoltenInterrupt<cr>", desc = "Interrumpir kernel", ft = data_ft },
      { "<localleader>R", "<cmd>MoltenRestart!<cr>", desc = "Reiniciar kernel", ft = data_ft },
      { "<localleader>b", "<cmd>MoltenOpenInBrowser<cr>", desc = "Abrir salida HTML en navegador", ft = data_ft },
      { "<localleader>E", "<cmd>MoltenExportOutput!<cr>", desc = "Exportar salidas a .ipynb", ft = data_ft },
      { "]x", nb("goto_next"), desc = "Celda siguiente", ft = data_ft },
      { "[x", nb("goto_prev"), desc = "Celda anterior", ft = data_ft },
    },
  },

  -- .ipynb ⇄ script "percent" (# %%) al abrir/guardar (Jupyter, Colab, Kaggle)
  {
    "GCBallesteros/jupytext.nvim",
    lazy = false,
    opts = function()
      local jt = vim.fs.joinpath(neon.paths.venv_bin, neon.is_win and "jupytext.exe" or "jupytext")
      return {
        jupytext = vim.fn.executable(jt) == 1 and jt or "jupytext",
        style = "percent",
        output_extension = "auto",
        force_ft = nil,
        custom_language_formatting = {
          python = { extension = "py", style = "percent", force_ft = "python" },
        },
      }
    end,
  },

  -- Quarto (.qmd) + otter: LSP dentro de bloques de código en markdown
  {
    "quarto-dev/quarto-nvim",
    ft = { "quarto" },
    dependencies = { "jmbuhr/otter.nvim", "nvim-treesitter/nvim-treesitter" },
    opts = {
      lspFeatures = { enabled = true, languages = { "python", "r", "julia", "bash", "lua", "sql" }, chunks = "all" },
      codeRunner = { enabled = true, default_method = "molten" },
    },
  },

  -- CSV/TSV como tabla alineada (explorar datasets rápido)
  {
    "hat0uma/csvview.nvim",
    ft = { "csv", "tsv" },
    cmd = { "CsvViewEnable", "CsvViewToggle" },
    opts = { view = { display_mode = "border" }, parser = { comments = { "#", "//" } } },
    config = function(_, opts)
      require("csvview").setup(opts)
      vim.api.nvim_create_autocmd("FileType", {
        pattern = { "csv", "tsv" },
        callback = function(ev)
          require("csvview").enable(ev.buf)
        end,
      })
      if vim.bo.filetype == "csv" or vim.bo.filetype == "tsv" then
        require("csvview").enable(0)
      end
    end,
  },

  -- REPL estilo consola de Spyder (IPython) — <localleader>s...
  {
    "Vigemus/iron.nvim",
    ft = { "python", "r", "julia", "lua", "sh" },
    config = function()
      local iron = require("iron.core")
      local view = require("iron.view")
      local ipython = vim.fn.executable("ipython") == 1 and { "ipython", "--no-autoindent" } or { "python" }
      iron.setup({
        config = {
          scratch_repl = true,
          repl_definition = {
            python = {
              command = ipython,
              format = require("iron.fts.common").bracketed_paste_python,
              block_dividers = { "# %%", "#%%" },
            },
            sh = { command = { vim.o.shell } },
          },
          repl_open_cmd = view.split.vertical.botright(0.4),
        },
        keymaps = {
          toggle_repl = "<localleader>st",
          restart_repl = "<localleader>sR",
          send_motion = "<localleader>ss",
          visual_send = "<localleader>ss",
          send_line = "<localleader>sl",
          send_file = "<localleader>sf",
          send_code_block = "<localleader>sc",
          send_code_block_and_move = "<localleader>sn",
          cr = "<localleader>s<cr>",
          interrupt = "<localleader>sx",
          exit = "<localleader>sq",
          clear = "<localleader>sC",
        },
        highlight = { italic = true },
        ignore_blank_lines = true,
      })
    end,
  },
}
