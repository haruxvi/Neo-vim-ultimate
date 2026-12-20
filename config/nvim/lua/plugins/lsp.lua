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
      -- pip crea basedpyright-langserver.exe sin firma y Smart App Control puede bloquearlo;
      -- el python.exe del venv de Mason sí está firmado y arranca el mismo servidor
      local venv_py = vim.fn.stdpath("data") .. "/mason/packages/basedpyright/venv/Scripts/python.exe"
      if neon.is_win and type(opts.servers.basedpyright) == "table" and vim.uv.fs_stat(venv_py) then
        opts.servers.basedpyright.cmd =
          { venv_py, "-c", "import sys; from basedpyright.langserver import main; sys.exit(main())", "--stdio" }
      end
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

      -- Kubernetes: los manifiestos de las carpetas de siempre se validan con su esquema en yamlls
      if neon.has_profile("devops") and opts.servers.yamlls then
        local k8s = { "*.k8s.yaml", "*.k8s.yml" }
        for _, dir in ipairs({ "k8s", "kubernetes", "kube", "manifests" }) do
          vim.list_extend(k8s, { dir .. "/**/*.yaml", dir .. "/**/*.yml" })
        end
        local own = type(opts.servers.yamlls) == "table" and opts.servers.yamlls or {}
        opts.servers.yamlls =
          vim.tbl_deep_extend("force", own, { settings = { yaml = { schemas = { kubernetes = k8s } } } })
      end

      -- OPSEC: abrir un proyecto no ejecuta su código ni baja sus dependencias
      if neon.opsec then
        -- cargan y ejecutan configs del proyecto: eslint.config.js, tailwind.config.js, svelte.config.js, Gradle
        for _, name in ipairs({ "eslint", "tailwindcss", "svelte", "kotlin_lsp" }) do
          if opts.servers[name] ~= nil then
            opts.servers[name] = { enabled = false }
          end
        end
        local function settings(name, extra)
          if opts.servers[name] ~= nil then
            local own = type(opts.servers[name]) == "table" and opts.servers[name] or {}
            opts.servers[name] = vim.tbl_deep_extend("force", own, { settings = extra })
          end
        end
        settings("vtsls", { typescript = { disableAutomaticTypeAcquisition = true } }) -- sin bajar @types de npm
        settings("gopls", { gopls = { env = { GOPROXY = "off", GOTOOLCHAIN = "local" } } }) -- ni módulos ni toolchains
        -- JSON/YAML: sin esquemas de SchemaStore ni de Kubernetes, que se descargan de internet al abrir
        for _, name in ipairs({ "jsonls", "yamlls" }) do
          if type(opts.servers[name]) == "table" then
            opts.servers[name].before_init = function() end
          end
        end
        settings("yamlls", { yaml = { schemaDownload = { enable = false } } })
      end
    end,
  },

  -- OPSEC: LazyVim instala con mason-lspconfig los servidores que falten al abrir Neovim; aquí no
  {
    "mason-org/mason-lspconfig.nvim",
    optional = true,
    config = neon.offline() and function()
      local mlsp = require("mason-lspconfig")
      local setup = mlsp.setup
      mlsp.setup = function(o)
        return setup(vim.tbl_extend("force", o or {}, { ensure_installed = {} }))
      end
    end or nil,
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
      -- shortcut: en macOS el registro de Mason pide netcoredbg-osx-amd64.tar.gz, que netcoredbg 3.2
      -- ya no publica (solo osx-arm64.zip), así que siempre falla. Quitarlo cuando el registro se corrija.
      if neon.is_mac then
        opts.ensure_installed = vim.tbl_filter(function(name)
          return name ~= "netcoredbg"
        end, opts.ensure_installed)
      end
      opts.ensure_installed = neon.offline() and {} or uniq(opts.ensure_installed)
    end,
    -- OPSEC: sin mason-registry.refresh() (consulta GitHub una vez al día) ni instalaciones al abrir
    config = neon.offline() and function(_, opts)
      require("mason").setup(opts)
    end or nil,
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
      opts.ensure_installed = neon.offline() and {} or uniq(opts.ensure_installed) -- OPSEC: sin compilar al abrir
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
      -- OPSEC: el binario de búsqueda difusa no se descarga al abrir (lo trae `neon sync`)
      fuzzy = neon.offline() and { prebuilt_binaries = { download = false } } or nil,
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
