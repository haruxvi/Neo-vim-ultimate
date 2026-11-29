-- Programación agéntica:
--   * claudecode.nvim: protocolo IDE oficial de Claude Code (diffs en Neovim, selección, @menciones).
--     Con Herdr: corre `claude` en otro panel y escribe /ide para conectarlo a este Neovim.
--   * sidekick.nvim: cualquier agente CLI (Codex, OpenCode, Gemini, Copilot CLI...) en un split.
--   * Copilot/NES y Avante son opcionales (~/.config/neon/settings.json → "ai").
--   * Herdr: <leader>ah envía selección/archivo a un agente de otro panel (lua/neon/agents.lua).
local neon = require("neon")

if not neon.has_profile("ai") then
  return {}
end

return {
  -- Claude Code (extra ai.claudecode + ajustes)
  {
    "coder/claudecode.nvim",
    enabled = neon.has_ai("claudecode"),
    event = "VeryLazy", -- arranca el servidor WebSocket al abrir Neovim (para /ide desde Herdr)
    opts = {
      auto_start = true,
      track_selection = true,
      terminal = {
        split_side = "right",
        split_width_percentage = 0.40,
        provider = "snacks",
      },
      diff_opts = {
        layout = "vertical",
        open_in_new_tab = false,
        keep_terminal_focus = false,
      },
    },
    keys = {
      { "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Elegir modelo de Claude" },
    },
  },

  -- Sidekick: agentes CLI dentro de Neovim (atajos que no chocan con claudecode)
  {
    "folke/sidekick.nvim",
    enabled = neon.has_ai("sidekick"),
    event = "VeryLazy",
    opts = {
      nes = { enabled = neon.has_ai("copilot") },
      cli = {
        watch = true,
        win = { layout = "right", split = { width = 90 } },
        mux = { backend = "tmux", enabled = vim.env.TMUX ~= nil },
      },
    },
    keys = {
      {
        "<c-.>",
        function()
          require("sidekick.cli").toggle()
        end,
        mode = { "n", "t", "i", "x" },
        desc = "Sidekick: mostrar/ocultar agente",
      },
      {
        "<leader>at",
        function()
          require("sidekick.cli").toggle()
        end,
        desc = "Agente CLI (toggle)",
      },
      {
        "<leader>aS",
        function()
          require("sidekick.cli").select({ filter = { installed = true } })
        end,
        desc = "Elegir agente CLI",
      },
      {
        "<leader>ap",
        function()
          require("sidekick.cli").prompt()
        end,
        mode = { "n", "x" },
        desc = "Biblioteca de prompts",
      },
      {
        "<leader>aw",
        function()
          require("sidekick.cli").send({ msg = "{this}" })
        end,
        mode = { "n", "x" },
        desc = "Enviar esto al agente",
      },
      {
        "<leader>aF",
        function()
          require("sidekick.cli").send({ msg = "{file}" })
        end,
        desc = "Enviar archivo al agente",
      },
      {
        "<leader>av",
        function()
          require("sidekick.cli").send({ msg = "{selection}" })
        end,
        mode = { "x" },
        desc = "Enviar selección al agente",
      },
      {
        "<leader>ao",
        function()
          require("sidekick.cli").toggle({ name = "opencode", focus = true })
        end,
        desc = "OpenCode",
      },
      {
        "<leader>ax",
        function()
          require("sidekick.cli").toggle({ name = "codex", focus = true })
        end,
        desc = "Codex",
      },
      {
        "<leader>ag",
        function()
          require("sidekick.cli").toggle({ name = "gemini", focus = true })
        end,
        desc = "Gemini CLI",
      },
    },
  },
}
