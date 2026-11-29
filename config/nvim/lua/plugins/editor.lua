-- Edición, navegación, git y pickers al estilo craftzdog.
return {
  -- flash: libera "s" (craftzdog usa ss/sv/sh/sj/sk/sl/sf) y ";" (pickers)
  {
    "folke/flash.nvim",
    opts = { modes = { char = { enabled = false } } },
    keys = {
      { "s", mode = { "n", "x", "o" }, false },
      {
        "<leader>j",
        mode = { "n", "x", "o" },
        function()
          require("flash").jump()
        end,
        desc = "Flash jump",
      },
    },
  },

  -- dial: + / - incrementan (números, fechas, true/false, &&/||...)
  {
    "monaqa/dial.nvim",
    keys = {
      { "<C-a>", false, mode = { "n", "v" } },
      { "<C-x>", false, mode = { "n", "v" } },
      { "g<C-a>", false, mode = { "n", "v" } },
      { "g<C-x>", false, mode = { "n", "v" } },
      {
        "+",
        function()
          require("dial.map").manipulate("increment", vim.fn.mode():match("[vV\22]") and "visual" or "normal")
        end,
        mode = { "n", "v" },
        desc = "Incrementar",
      },
      {
        "-",
        function()
          require("dial.map").manipulate("decrement", vim.fn.mode():match("[vV\22]") and "visual" or "normal")
        end,
        mode = { "n", "v" },
        desc = "Decrementar",
      },
    },
  },

  -- oil: explorador flotante editable como buffer (sf), maneja directorios
  {
    "stevearc/oil.nvim",
    lazy = false,
    dependencies = { "nvim-mini/mini.icons" },
    keys = {
      {
        "sf",
        function()
          require("oil").open_float(nil, { preview = {} })
        end,
        desc = "Explorador (oil)",
      },
    },
    opts = {
      default_file_explorer = true,
      columns = {
        "icon",
        { "permissions", highlight = "Type" },
        { "size", highlight = "String" },
        { "mtime", highlight = "Keyword" },
      },
      keymaps = {
        ["h"] = { "actions.parent", mode = "n" },
        ["l"] = { "actions.select", mode = "n" },
        ["q"] = { "actions.close", mode = "n" },
      },
      view_options = { show_hidden = true },
      float = { border = "rounded", max_width = 200, win_options = { winblend = 0 } },
      preview_win = { update_on_cursor_moved = true },
      lsp_file_methods = { enabled = true, timeout_ms = 1000, autosave_changes = true },
    },
  },

  -- Pickers con ";" (craftzdog) — además de los <leader>f/<leader>s de LazyVim
  {
    "folke/snacks.nvim",
    keys = {
      {
        ";f",
        function()
          Snacks.picker.files()
        end,
        desc = "Buscar archivos",
      },
      {
        ";r",
        function()
          Snacks.picker.grep()
        end,
        desc = "Live grep",
      },
      {
        ";;",
        function()
          Snacks.picker.resume()
        end,
        desc = "Reanudar picker",
      },
      {
        ";e",
        function()
          Snacks.picker.diagnostics()
        end,
        desc = "Diagnósticos",
      },
      {
        ";s",
        function()
          Snacks.picker.lsp_symbols()
        end,
        desc = "Símbolos",
      },
      {
        ";c",
        function()
          Snacks.picker.lsp_incoming_calls()
        end,
        desc = "Llamadas entrantes (LSP)",
      },
      {
        ";t",
        function()
          Snacks.picker.help()
        end,
        desc = "Ayuda",
      },
      {
        ";n",
        function()
          Snacks.picker.notifications()
        end,
        desc = "Notificaciones",
      },
      {
        ";h",
        function()
          Snacks.picker.git_diff()
        end,
        desc = "Git diff (hunks)",
      },
      {
        ";k",
        function()
          Snacks.picker.keymaps()
        end,
        desc = "Keymaps",
      },
      {
        ";g",
        function()
          Snacks.lazygit({ cwd = LazyVim.root.git() })
        end,
        desc = "Lazygit",
      },
      {
        "\\\\",
        function()
          Snacks.picker.buffers({
            confirm = function(picker, item)
              picker:close()
              if not item then
                return
              end
              vim.schedule(function()
                for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
                  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
                    if vim.api.nvim_win_get_buf(win) == item.buf then
                      vim.api.nvim_set_current_tabpage(tab)
                      vim.api.nvim_set_current_win(win)
                      return
                    end
                  end
                end
                vim.api.nvim_set_current_buf(item.buf)
              end)
            end,
          })
        end,
        desc = "Buffers (salta a la ventana)",
      },
    },
  },

  -- Overlay de diff estilo `git diff` dentro del buffer (craftzdog: mini.diff)
  -- (los atajos <leader>gd/gb/gB/gy/gY viven en config/keymaps.lua para ganarle a LazyVim)
  {
    "nvim-mini/mini.diff",
    event = "VeryLazy",
    opts = {
      view = { style = "number", overlay_style = "hunk" },
      mappings = {
        apply = "",
        reset = "",
        textobject = "",
        goto_first = "",
        goto_prev = "",
        goto_next = "",
        goto_last = "",
      },
    },
  },

  -- Diff view estilo VS Code para revisar lo que hicieron los agentes
  {
    "esmuellert/codediff.nvim",
    cmd = "CodeDiff",
    dependencies = { "MunifTanjim/nui.nvim" },
    keys = {
      { "<leader>gv", "<cmd>CodeDiff<cr>", desc = "Diff view (cambios)" },
      { "<leader>gV", "<cmd>CodeDiff history %<cr>", desc = "Historial del archivo" },
    },
    opts = {
      explorer = { width = 50, view_mode = "tree", line_stats = { enabled = true } },
      diff = { compact = true, compact_context_lines = 8 },
    },
  },

  -- Permalinks a GitHub/GitLab con rango de líneas
  {
    "linrongbin16/gitlinker.nvim",
    cmd = "GitLink",
    opts = {},
  },

  -- Colores (#hex, rgb(), hsl(), tailwind) pintados en el código
  {
    "brenoprata10/nvim-highlight-colors",
    event = "LazyFile",
    opts = {
      render = "background",
      enable_hex = true,
      enable_short_hex = true,
      enable_rgb = true,
      enable_hsl = true,
      enable_var_usage = true,
      enable_named_colors = false,
      enable_tailwind = true,
    },
  },

  -- Multi-cursor (Ctrl-n) como en el curso de Gentleman
  {
    "mg979/vim-visual-multi",
    branch = "master",
    event = "LazyFile",
    init = function()
      vim.g.VM_theme = "neon"
      vim.g.VM_show_warnings = 0
    end,
  },
}
