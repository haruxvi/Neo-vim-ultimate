-- Backend: Java/Spring Boot sobre el extra lang.java (nvim-jdtls + Lombok + debug + tests),
-- APIs REST/GraphQL con Hurl (archivos .hurl, con asserts), SQL (vim-dadbod vía extra lang.sql).
local neon = require("neon")

if not (neon.has_profile("backend") or neon.has_profile("mobile")) then
  return {}
end

return {
  -- Spring Boot Language Server: completado de application.yml/properties, beans,
  -- @Value, navegación de endpoints (:SpringBoot*). Se cuelga de jdtls.
  {
    "JavaHello/spring-boot.nvim",
    ft = { "java", "yaml", "jproperties" },
    dependencies = { "mfussenegger/nvim-jdtls" },
    opts = {},
  },
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "vscode-spring-boot-tools" } },
  },
  {
    "mfussenegger/nvim-jdtls",
    opts = function(_, opts)
      local previous = opts.jdtls
      opts.jdtls = function(config)
        if type(previous) == "function" then
          config = previous(config) or config
        elseif type(previous) == "table" then
          config = vim.tbl_deep_extend("force", config, previous)
        end
        local ok, spring = pcall(require, "spring_boot")
        if ok and type(spring.java_extensions) == "function" then
          config.init_options = config.init_options or {}
          config.init_options.bundles = config.init_options.bundles or {}
          vim.list_extend(config.init_options.bundles, spring.java_extensions())
        end
        return config
      end
      opts.settings = vim.tbl_deep_extend("force", opts.settings or {}, {
        java = {
          configuration = { updateBuildConfiguration = "interactive" },
          eclipse = { downloadSources = true },
          maven = { downloadSources = true },
          references = { includeDecompiledSources = true },
          implementationsCodeLens = { enabled = true },
          referencesCodeLens = { enabled = true },
          signatureHelp = { enabled = true },
          format = { enabled = true },
          completion = {
            favoriteStaticMembers = {
              "org.junit.jupiter.api.Assertions.*",
              "org.assertj.core.api.Assertions.*",
              "org.mockito.Mockito.*",
              "org.mockito.ArgumentMatchers.*",
              "org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*",
              "org.springframework.test.web.servlet.result.MockMvcResultMatchers.*",
            },
            importOrder = { "java", "javax", "jakarta", "org", "com", "" },
          },
          sources = { organizeImports = { starThreshold = 9999, staticStarThreshold = 9999 } },
        },
      })
    end,
  },

  -- Cliente REST/GraphQL: Hurl (CLI open source, sirve también en CI) dentro de Neovim
  {
    "jellydn/hurl.nvim",
    cond = vim.fn.executable("hurl") == 1,
    ft = "hurl",
    dependencies = { "MunifTanjim/nui.nvim", "nvim-lua/plenary.nvim" },
    opts = { mode = "split", split_position = "right", split_size = "45%", show_notification = false },
    keys = {
      { "<leader>R", "", desc = "+rest (hurl)", ft = "hurl" },
      { "<leader>Rs", "<cmd>HurlRunnerAt<cr>", desc = "Enviar request bajo el cursor", ft = "hurl" },
      { "<leader>Rs", ":HurlRunner<cr>", mode = "x", desc = "Enviar selección", ft = "hurl" },
      { "<leader>RA", "<cmd>HurlRunner<cr>", desc = "Enviar todo el archivo", ft = "hurl" },
      { "<leader>Re", "<cmd>HurlRunnerToEntry<cr>", desc = "Ejecutar hasta esta entrada", ft = "hurl" },
      { "<leader>Rv", "<cmd>HurlVerbose<cr>", desc = "Modo verbose", ft = "hurl" },
      { "<leader>Rm", "<cmd>HurlToggleMode<cr>", desc = "Split / popup", ft = "hurl" },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "hurl" } },
  },

  -- SQL: dadbod-ui (extra lang.sql). <leader>D abre la UI de bases de datos.
  {
    "kristijanhusak/vim-dadbod-ui",
    optional = true,
    init = function()
      vim.g.db_ui_use_nerd_fonts = 1
      vim.g.db_ui_show_database_icon = 1
      vim.g.db_ui_win_position = "left"
      vim.g.db_ui_winwidth = 35
    end,
  },
}
