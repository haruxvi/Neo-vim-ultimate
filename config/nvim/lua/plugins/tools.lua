-- Herramientas de terminal dentro de Neovim (flotantes de snacks) + yazi + práctica.
local function float_tool(cmd, title)
  return function()
    local bin = type(cmd) == "table" and cmd[1] or cmd
    if vim.fn.executable(bin) == 0 then
      return vim.notify(bin .. " no está instalado", vim.log.levels.WARN)
    end
    Snacks.terminal(cmd, {
      cwd = LazyVim.root(),
      win = { style = "float", border = "rounded", title = " " .. title .. " ", width = 0.9, height = 0.9 },
    })
  end
end

return {
  {
    "folke/snacks.nvim",
    keys = {
      { ";d", float_tool("lazydocker", "lazydocker"), desc = "Lazydocker" },
      {
        ";D",
        function()
          require("neon.containers").containers()
        end,
        desc = "Contenedores (shell, logs, puertos)",
      },
      { ";K", float_tool("k9s", "k9s · Kubernetes"), desc = "k9s (Kubernetes)" },
      {
        "<leader>ku",
        function()
          require("neon.containers").compose("up")
        end,
        desc = "compose up -d",
      },
      {
        "<leader>kd",
        function()
          require("neon.containers").compose("down")
        end,
        desc = "compose down",
      },
      {
        "<leader>kl",
        function()
          require("neon.containers").compose("logs")
        end,
        desc = "compose logs",
      },
      {
        "<leader>kp",
        function()
          require("neon.containers").compose("ps")
        end,
        desc = "compose ps",
      },
      { ";q", float_tool("lazysql", "lazysql"), desc = "Lazysql (bases de datos)" },
      { ";b", float_tool("btop", "btop"), desc = "btop (procesos)" },
      { ";x", float_tool({ vim.o.shell }, "terminal"), desc = "Terminal flotante" },
    },
  },

  -- yazi: explorador de archivos de terminal ultra rápido (también en Herdr: prefix+f)
  {
    "mikavilpas/yazi.nvim",
    cond = vim.fn.executable("yazi") == 1,
    cmd = "Yazi",
    dependencies = { "nvim-lua/plenary.nvim" },
    keys = {
      { ";y", "<cmd>Yazi<cr>", desc = "Yazi (archivo actual)" },
      { "<leader>fy", "<cmd>Yazi cwd<cr>", desc = "Yazi (cwd)" },
    },
    opts = {
      open_for_directories = false,
      floating_window_scaling_factor = 0.9,
      yazi_floating_window_border = "rounded",
      keymaps = { show_help = "<f1>" },
    },
  },

  -- Practicar movimientos de Vim (:VimBeGood)
  { "ThePrimeagen/vim-be-good", cmd = "VimBeGood" },
}
