-- LSP, diagnósticos y completado. Los servidores por lenguaje vienen de los extras de
-- LazyVim (lua/neon/init.lua); aquí van ajustes estéticos y servidores extra.
local neon = require("neon")
local icons = LazyVim.config.icons

-- Quita duplicados (varios extras piden lo mismo, p. ej. codelldb para Rust y C/C++;
-- LazyVim intentaría instalarlo dos veces y falla con "Package is already installing")
local function uniq(list)
  local seen, out = {}, {}
  for _, item in ipairs(list or {}) do
    if not seen[item] then
      seen[item] = true
      out[#out + 1] = item
    end
  end
  return out
end

return {
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      -- Diagnósticos como en el video 2027: "mensaje (fuente: código)"
      opts.diagnostics = vim.tbl_deep_extend("force", opts.diagnostics or {}, {
        underline = true,
        update_in_insert = false,
        severity_sort = true,
        virtual_text = {
          spacing = 4,
          source = "if_many",
          prefix = "●",
          format = function(d)
            if d.code then
              return ("%s (%s: %s)"):format(d.message, d.source or "lsp", d.code)
            end
            return d.message
          end,
        },
        float = { border = "rounded", source = true },
        signs = {
          text = {
            [vim.diagnostic.severity.ERROR] = icons.diagnostics.Error,
            [vim.diagnostic.severity.WARN] = icons.diagnostics.Warn,
            [vim.diagnostic.severity.HINT] = icons.diagnostics.Hint,
            [vim.diagnostic.severity.INFO] = icons.diagnostics.Info,
          },
        },
      })
      opts.inlay_hints = { enabled = true, exclude = { "vue", "java" } }
      opts.codelens = { enabled = false }

      opts.servers = opts.servers or {}
      if neon.has_profile("web") or neon.has_profile("mobile") then
        opts.servers.html = opts.servers.html or {}
        opts.servers.emmet_language_server = opts.servers.emmet_language_server or {}
        opts.servers.cssls = vim.tbl_deep_extend("force", opts.servers.cssls or {}, {
          settings = {
            css = { lint = { emptyRules = "ignore", unknownAtRules = "ignore" } },
            scss = { lint = { emptyRules = "ignore", unknownAtRules = "ignore" } },
            less = { lint = { emptyRules = "ignore", unknownAtRules = "ignore" } },
          },
        })
      end
      -- Swift / Objective-C: sourcekit-lsp viene con Xcode o el toolchain de swift.org
      if neon.has_profile("mobile") and vim.fn.executable("sourcekit-lsp") == 1 then
        opts.servers.sourcekit = {
          mason = false,
          filetypes = { "swift", "objc", "objcpp" },
          capabilities = { workspace = { didChangeWatchedFiles = { dynamicRegistration = true } } },
        }
      end
    end,
  },

  -- Mason: herramientas extra que no traen los extras
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ui = vim.tbl_deep_extend("force", opts.ui or {}, { border = "rounded" })
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, { "tree-sitter-cli", "shellcheck", "shfmt", "stylua", "selene" })
      if neon.has_profile("web") or neon.has_profile("mobile") then
        vim.list_extend(opts.ensure_installed, { "html-lsp", "css-lsp", "emmet-language-server", "prettierd" })
      end
      opts.ensure_installed = uniq(opts.ensure_installed)
    end,
  },

  -- Treesitter: parsers de todos los stacks
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, {
        "bash",
        "c",
        "cpp",
        "css",
        "csv",
        "diff",
        "dockerfile",
        "fish",
        "gitcommit",
        "gitignore",
        "graphql",
        "groovy",
        "html",
        "http",
        "java",
        "javascript",
        "jsdoc",
        "json",
        "kotlin",
        "lua",
        "luadoc",
        "make",
        "markdown",
        "markdown_inline",
        "powershell",
        "properties",
        "python",
        "query",
        "regex",
        "scss",
        "sql",
        "toml",
        "tsx",
        "typescript",
        "vim",
        "vimdoc",
        "xml",
        "yaml",
      })
      if neon.has_profile("mobile") then
        vim.list_extend(opts.ensure_installed, { "dart", "swift", "objc" })
      end
      opts.ensure_installed = uniq(opts.ensure_installed)
    end,
  },

  -- Completado (blink.cmp): menú sin borde como craftzdog, Enter acepta
  {
    "saghen/blink.cmp",
    opts = {
      keymap = { preset = "enter", ["<C-y>"] = { "select_and_accept" } },
      completion = {
        menu = { border = "none" },
        documentation = { auto_show = true, auto_show_delay_ms = 200, window = { border = "rounded" } },
      },
      signature = { window = { border = "rounded" } },
    },
  },

  -- Formateo extra
  {
    "stevearc/conform.nvim",
    opts = function(_, opts)
      opts.formatters_by_ft = opts.formatters_by_ft or {}
      opts.formatters_by_ft.sh = { "shfmt" }
      opts.formatters_by_ft.fish = { "fish_indent" }
      if vim.fn.executable("swift-format") == 1 then
        opts.formatters_by_ft.swift = { "swift_format" }
      elseif vim.fn.executable("swiftformat") == 1 then
        opts.formatters_by_ft.swift = { "swiftformat" }
      end
    end,
  },
}
