local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "No pude clonar lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPresiona una tecla para salir..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

local neon = require("neon")

require("lazy").setup({
  spec = {
    -- 1) LazyVim (base IDE)
    {
      "LazyVim/LazyVim",
      import = "lazyvim.plugins",
      opts = {
        colorscheme = neon.settings.colorscheme,
        news = { lazyvim = true, neovim = false },
      },
    },
    -- 2) Extras de LazyVim según tus perfiles (web, backend, mobile, data, devops, ai...)
    neon.extras(),
    -- 3) Capa Neon: estética craftzdog + lenguajes extra + IA + data science
    { import = "plugins" },
  },
  defaults = {
    lazy = false,
    version = false, -- usar el último commit (LazyVim lo recomienda)
  },
  -- Privacidad: nada consulta GitHub en segundo plano; se actualiza a mano con `neon update`.
  -- En modo OPSEC tampoco se instala nada al abrir Neovim (solo con `neon sync`).
  checker = { enabled = false },
  install = {
    missing = not (neon.settings.security.opsec and vim.env.NEON_SYNC ~= "1"),
    colorscheme = { neon.settings.colorscheme, "tokyonight", "habamax" },
  },
  change_detection = { notify = false },
  ui = { border = "rounded" },
  performance = {
    rtp = {
      disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
})
