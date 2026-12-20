-- Móvil: Flutter/Dart (flutter-tools), Swift/iOS (sourcekit + xcodebuild.nvim en macOS),
-- Kotlin/Jetpack Compose y Java Android (extras lang.kotlin / lang.java),
-- React Native (extras lang.typescript + tailwind para NativeWind).
local neon = require("neon")

if not neon.has_profile("mobile") then
  return {}
end

return {
  -- Flutter: dartls, hot reload al guardar, dispositivos, emuladores, DevTools, logs
  {
    "nvim-flutter/flutter-tools.nvim",
    ft = "dart",
    dependencies = { "nvim-lua/plenary.nvim" },
    opts = function()
      return {
        -- FVM: el SDK de .fvm/flutter_sdk del proyecto. Solo si existe: sin .fvm, flutter-tools falla al buscarlo
        fvm = vim.fs.find(".fvm", { upward = true, type = "directory" })[1] ~= nil,
        ui = { border = "rounded", notification_style = "plugin" },
        decorations = { statusline = { app_version = true, device = true, project_config = true } },
        widget_guides = { enabled = true },
        closing_tags = { highlight = "Comment", prefix = "  ", enabled = true },
        dev_log = { enabled = true, notify_errors = false, open_cmd = "botright 12split" },
        debugger = { enabled = LazyVim.has("nvim-dap") },
        lsp = {
          -- Neovim 0.12 ya pinta los colores del LSP (si se le pasa `color`, flutter-tools avisa
          -- que está obsoleta al abrir cada .dart); en 0.11 los pinta flutter-tools
          color = vim.fn.has("nvim-0.12") == 0 and { enabled = true, background = false, virtual_text = true } or nil,
          on_attach = vim.fn.has("nvim-0.12") == 1 and function(_, buf)
            vim.lsp.document_color.enable(true, { bufnr = buf }, { style = "virtual" })
          end or nil,
          capabilities = function(config)
            local ok, blink = pcall(require, "blink.cmp")
            return ok and blink.get_lsp_capabilities(config) or config
          end,
          settings = {
            showTodos = true,
            completeFunctionCalls = true,
            renameFilesWithClasses = "prompt",
            enableSnippets = true,
            updateImportsOnRename = true,
          },
        },
      }
    end,
    config = function(_, opts)
      require("flutter-tools").setup(opts)
      -- Hot reload al guardar, como VS Code y Android Studio (flutter-tools no lo hace solo)
      vim.api.nvim_create_autocmd("BufWritePost", {
        group = vim.api.nvim_create_augroup("neon_flutter_reload", { clear = true }),
        pattern = "*.dart",
        callback = function()
          local commands = require("flutter-tools.commands")
          if commands.is_running() then
            commands.reload(true)
          end
        end,
      })
    end,
    keys = {
      { "<leader>Fr", "<cmd>FlutterRun<cr>", desc = "Flutter run", ft = "dart" },
      { "<leader>Fd", "<cmd>FlutterDevices<cr>", desc = "Dispositivos", ft = "dart" },
      { "<leader>Fe", "<cmd>FlutterEmulators<cr>", desc = "Emuladores", ft = "dart" },
      { "<leader>Fh", "<cmd>FlutterReload<cr>", desc = "Hot reload", ft = "dart" },
      { "<leader>FR", "<cmd>FlutterRestart<cr>", desc = "Hot restart", ft = "dart" },
      { "<leader>Fq", "<cmd>FlutterQuit<cr>", desc = "Detener app", ft = "dart" },
      { "<leader>Ft", "<cmd>FlutterDevTools<cr>", desc = "DevTools", ft = "dart" },
      { "<leader>Fl", "<cmd>FlutterLogToggle<cr>", desc = "Logs", ft = "dart" },
      { "<leader>Fo", "<cmd>FlutterOutlineToggle<cr>", desc = "Árbol de widgets", ft = "dart" },
      { "<leader>Fp", "<cmd>FlutterPubGet<cr>", desc = "pub get", ft = "dart" },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = { formatters_by_ft = { dart = { "dart_format" } } },
  },
  {
    "nvim-neotest/neotest",
    optional = true,
    dependencies = { "sidlatau/neotest-dart" },
    opts = { adapters = { ["neotest-dart"] = { command = "flutter" } } },
  },

  -- iOS (solo macOS): build, run, test, debug y simuladores sin abrir Xcode
  {
    "wojciech-kulik/xcodebuild.nvim",
    cond = neon.is_mac,
    ft = { "swift", "objc" },
    dependencies = { "folke/snacks.nvim", "MunifTanjim/nui.nvim" },
    opts = {},
    keys = {
      { "<leader>X", "", desc = "+xcode", ft = "swift" },
      { "<leader>Xb", "<cmd>XcodebuildBuild<cr>", desc = "Build", ft = "swift" },
      { "<leader>Xr", "<cmd>XcodebuildBuildRun<cr>", desc = "Build & Run", ft = "swift" },
      { "<leader>Xt", "<cmd>XcodebuildTest<cr>", desc = "Tests", ft = "swift" },
      { "<leader>Xd", "<cmd>XcodebuildSelectDevice<cr>", desc = "Elegir simulador", ft = "swift" },
      { "<leader>Xp", "<cmd>XcodebuildPicker<cr>", desc = "Acciones Xcode", ft = "swift" },
      { "<leader>Xl", "<cmd>XcodebuildToggleLogs<cr>", desc = "Logs", ft = "swift" },
    },
  },
}
