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
      -- Un servidor que Smart App Control bloquea (p. ej. gopls) sale con 4551: se explica por
      -- qué, en vez de dejar solo "Client X quit with exit code 4551"
      if neon.is_win and vim.lsp.config then
        vim.lsp.config("*", {
          on_exit = function(code, _, client_id)
            if code == require("neon.utils").SAC_EXIT then
              local client = vim.lsp.get_client_by_id(client_id)
              vim.schedule(function()
                vim.notify(
                  ("Windows (Smart App Control) bloqueó el servidor %s por no tener firma. Mira README › Problemas comunes."):format(
                    client and client.name or "LSP"
                  ),
                  vim.log.levels.WARN,
                  { title = "Neon · LSP" }
                )
              end)
            end
          end,
        })
      end
      -- Code lens (referencias, "run test", etc. como en VS Code). Neovim 0.12 los
      -- refresca solo con vim.lsp.codelens.enable(); el refresh() que usa LazyVim quedó
      -- obsoleto y avisa en cada buffer, así que ahí se apaga el de LazyVim.
      if vim.lsp.codelens and vim.lsp.codelens.enable and vim.fn.has("nvim-0.12") == 1 then
        opts.codelens = { enabled = false }
        vim.lsp.codelens.enable(true)
      else
        opts.codelens = { enabled = true }
      end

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
      -- Kotlin: servidor oficial de JetBrains (kotlin-lsp, trae su propio runtime).
      -- kotlin-language-server (fwcd) está abandonado y se cae con los JDK actuales
      -- (no entiende versiones como 25.0.5.1).
      if opts.servers.kotlin_language_server ~= nil then
        opts.servers.kotlin_language_server = { enabled = false }
        opts.servers.kotlin_lsp = opts.servers.kotlin_lsp or {}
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

      -- Smart App Control / Device Guard (Windows) bloquea binarios sin firma: gofumpt,
      -- goimports... Un formateador bloqueado se salta con un solo aviso (conform sigue con el
      -- siguiente o con el LSP) en vez de "Formatter failed" en cada guardado.
      if neon.is_win then
        opts.formatters = opts.formatters or {}
        local names = {}
        local function collect(list) -- también grupos anidados: { { "prettierd", "prettier" } }
          for _, item in ipairs(list) do
            if type(item) == "string" then
              names[item] = true
            elseif type(item) == "table" then
              collect(item)
            end
          end
        end
        for _, list in pairs(opts.formatters_by_ft) do
          if type(list) == "table" then
            collect(list)
          end
        end
        for name in pairs(names) do
          local f = opts.formatters[name]
          if f == nil or type(f) == "table" then
            f = f or {}
            local condition = f.condition
            f.condition = function(self, ctx)
              local cmd = self.command
              if type(cmd) == "function" then
                local okk, value = pcall(cmd, self, ctx)
                cmd = okk and value or nil
              end
              if type(cmd) == "string" and require("neon.utils").blocked_by_os(cmd) then
                return false
              end
              if type(condition) == "function" then
                return condition(self, ctx)
              end
              return condition ~= false
            end
            opts.formatters[name] = f
          end
        end
      end
    end,
  },
}
