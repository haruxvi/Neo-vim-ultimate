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
    -- Sin `cmd = {...}`: los comandos :Molten* los registra el manifest de remote plugins
    -- al arrancar; si lazy.nvim los declarara, al cargar el plugin borraría los reales.
    dependencies = image_ok and { "3rd/image.nvim" } or {},
    init = function()
      -- molten escribe el archivo de conexión del kernel en el runtime dir de Jupyter, pero
      -- no lo crea: si falta, MoltenInit falla con "No such file or directory".
      local home = vim.uv.os_homedir() or ""
      local runtime = vim.env.JUPYTER_RUNTIME_DIR
        or (neon.is_win and vim.fs.joinpath(vim.env.APPDATA or home, "jupyter", "runtime"))
        or (neon.is_mac and vim.fs.joinpath(home, "Library", "Jupyter", "runtime"))
        or (vim.env.XDG_RUNTIME_DIR and vim.fs.joinpath(vim.env.XDG_RUNTIME_DIR, "jupyter"))
        or vim.fs.joinpath(vim.env.XDG_DATA_HOME or vim.fs.joinpath(home, ".local", "share"), "jupyter", "runtime")
      pcall(vim.fn.mkdir, runtime, "p")
      require("neon.notebook").setup() -- las celdas esperan a MoltenKernelReady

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
      { "<localleader>R", nb("restart"), desc = "Reiniciar kernel", ft = data_ft },
      { "<localleader>b", "<cmd>MoltenOpenInBrowser<cr>", desc = "Abrir salida HTML en navegador", ft = data_ft },
      { "<localleader>E", "<cmd>MoltenExportOutput!<cr>", desc = "Exportar salidas a .ipynb", ft = data_ft },
      -- Paneles de Spyder
      { "<localleader>v", nb("variables"), desc = "Explorador de variables", ft = data_ft },
      { "<localleader>V", nb("view_data"), desc = "Ver la variable bajo el cursor como tabla", ft = data_ft },
      { "<localleader>p", nb("plots"), desc = "Gráficos de la sesión", ft = data_ft },
      { "]x", nb("goto_next"), desc = "Celda siguiente", ft = data_ft },
      { "[x", nb("goto_prev"), desc = "Celda anterior", ft = data_ft },
    },
  },

  -- .ipynb ⇄ script "percent" (# %%) al abrir/guardar (Jupyter, Colab, Kaggle)
  {
    "GCBallesteros/jupytext.nvim",
    lazy = false,
    opts = function()
      return {
        style = "percent",
        output_extension = "auto",
        force_ft = nil,
        custom_language_formatting = {
          python = { extension = "py", style = "percent", force_ft = "python" },
        },
      }
    end,
    config = function(_, opts)
      -- Parche: jupytext.nvim lee el .ipynb con io.open() sin cerrarlo. En Windows ese
      -- archivo abierto impide que jupytext lo reemplace al guardar (Acceso denegado).
      -- readfile() cierra el archivo; además no falla si el notebook no trae kernelspec
      -- (pasa con algunos exportados de Colab/Kaggle).
      local utils = require("jupytext.utils")
      local extensions = { python = "py", julia = "jl", r = "r", R = "r", bash = "sh" }
      utils.get_ipynb_metadata = function(filename)
        local ok, nb = pcall(vim.json.decode, table.concat(vim.fn.readfile(filename), "\n"))
        local ks = (ok and type(nb) == "table" and type(nb.metadata) == "table" and nb.metadata.kernelspec) or {}
        local language = ks.language or (ks.name == "python3" and "python") or "python"
        return { language = language, extension = extensions[language] or "py" }
      end
      -- Parche: jupytext.nvim arma "jupytext <archivo>" como texto para la shell. Aquí corre como
      -- módulo del Python de Neon con argumentos en lista: sirve con rutas con espacios y sin el
      -- jupytext.exe sin firma, que Smart App Control puede bloquear.
      local function unquote(arg) -- deshace el shellescape() con que el plugin pasa las rutas
        local q = arg:sub(1, 1)
        if (q == "'" or q == '"') and arg:sub(-1) == q and #arg >= 2 then
          return (arg:sub(2, -2):gsub("'\\''", "'"):gsub(q .. q, q))
        end
        return arg
      end
      require("jupytext.commands").run_jupytext_command = function(input_file, options)
        local python = vim.fn.executable(neon.paths.python) == 1 and neon.paths.python
          or (neon.is_win and "python" or "python3")
        local cmd = { python, "-m", "jupytext", unquote(input_file) }
        for name, value in pairs(options) do
          cmd[#cmd + 1] = value ~= "" and (name .. "=" .. unquote(value)) or name
        end
        local res = vim.system(cmd, { text = true }):wait(60000)
        if res.code ~= 0 then
          vim.notify(
            ("jupytext falló (%s): %s"):format(res.code, vim.trim((res.stderr or "") .. (res.stdout or ""))),
            vim.log.levels.ERROR
          )
        end
      end
      require("jupytext").setup(opts)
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
      -- 1) venv activo del proyecto, 2) ipython del PATH, 3) IPython del kernel neon-ds, 4) python.
      -- El de neon-ds va como módulo (python -m IPython): sin el ipython.exe sin firma, que Smart
      -- App Control puede bloquear.
      local bin = neon.is_win and "Scripts" or "bin"
      local ds_python = vim.fs.joinpath(neon.paths.data, "ds", bin, neon.is_win and "python.exe" or "python")
      local venv_ipython = vim.env.VIRTUAL_ENV
        and vim.fs.joinpath(vim.env.VIRTUAL_ENV, bin, neon.is_win and "ipython.exe" or "ipython")
      local ipython = { "python" }
      if venv_ipython and vim.fn.executable(venv_ipython) == 1 then
        ipython = { venv_ipython, "--no-autoindent" }
      elseif vim.fn.executable("ipython") == 1 then
        ipython = { "ipython", "--no-autoindent" }
      elseif vim.fn.executable(ds_python) == 1 then
        ipython = { ds_python, "-m", "IPython", "--no-autoindent" }
      end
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
