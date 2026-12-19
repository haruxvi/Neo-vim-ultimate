-- Opciones (se cargan antes de lazy.nvim). Defaults de LazyVim:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
local neon = require("neon")
local opt = vim.opt

vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- LazyVim
vim.g.lazyvim_picker = "snacks"
vim.g.lazyvim_cmp = "blink.cmp"
vim.g.lazyvim_python_lsp = "basedpyright"
vim.g.lazyvim_python_ruff = "ruff"
vim.g.lazyvim_ts_lsp = "vtsls"
vim.g.root_spec = { "lsp", { ".git", "lua", "pom.xml", "build.gradle", "build.gradle.kts", "pubspec.yaml" }, "cwd" }
vim.g.snacks_animate = true

-- Estilo craftzdog
opt.title = true
opt.titlestring = "%{fnamemodify(getcwd(), ':t')} — nvim"
opt.scrolloff = 10
opt.sidescrolloff = 8
opt.wrap = false
-- Seguridad: las modelines (`vim: set ...` dentro de un archivo) son un vector de ataque
-- clásico al abrir archivos ajenos; exrc ya viene apagado en Neovim
opt.modeline = false
opt.inccommand = "split"
opt.swapfile = false
opt.writebackup = false
opt.undofile = true
opt.cmdheight = 0
opt.laststatus = 3
opt.winborder = "rounded"
opt.pumheight = 10
opt.pumblend = 10
opt.winblend = 0
opt.conceallevel = 0 -- ver comillas en JSON; render-markdown maneja su propio conceal
opt.splitbelow = true
opt.splitright = true
opt.splitkeep = "cursor"
opt.ignorecase = true
opt.smartcase = true
opt.updatetime = 200
opt.timeoutlen = 400
opt.exrc = not neon.opsec -- .nvim.lua del proyecto (Neovim pide confirmarlo); con OPSEC, nunca
-- OPSEC: formatear al guardar ejecuta configs del proyecto (prettier.config.js...); a mano sí (<leader>cf)
if neon.opsec then
  vim.g.autoformat = false
end
opt.iskeyword:append("-")
opt.path:append("**")
-- Sin *.jar ni *.class: wildignore también filtra expand()/glob() y rompería jdtls
-- (lombok.jar, bundles de debug/test) y Spring Boot LS.
opt.wildignore:append({ "*/node_modules/*", "*.o", "*.obj", "*.pyc" })
opt.fillchars:append({ diff = "╱" })
opt.mouse = "a"
opt.guicursor =
  "n-v-c:block,i-ci-ve:ver25,r-cr:hor20,o:hor50,a:blinkwait700-blinkoff400-blinkon250-Cursor/lCursor,sm:block-blinkwait175-blinkoff150-blinkon175"

-- Providers: python3 apunta al venv de Neon (pynvim + jupyter_client para molten)
if vim.fn.executable(neon.paths.python) == 1 then
  vim.g.python3_host_prog = neon.paths.python
end
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0

-- Herramientas del venv (jupytext, etc.) visibles desde Neovim
if vim.fn.isdirectory(neon.paths.venv_bin) == 1 then
  local sep = neon.is_win and ";" or ":"
  vim.env.PATH = vim.env.PATH .. sep .. neon.paths.venv_bin
end

-- Windows: PowerShell 7 como shell (:!, terminales, overseer).
-- El pwsh de la Microsoft Store es un alias de 0 bytes en WindowsApps: executable() no lo
-- detecta, pero Neovim sí puede ejecutarlo. Se busca también ahí.
if neon.is_win then
  local store_pwsh = vim.fs.joinpath(vim.env.LOCALAPPDATA or "", "Microsoft", "WindowsApps", "pwsh.exe")
  local has_pwsh = vim.fn.executable("pwsh") == 1 or vim.uv.fs_lstat(store_pwsh) ~= nil
  if has_pwsh or vim.fn.executable("powershell") == 1 then
    LazyVim.terminal.setup("pwsh") -- flags de PowerShell (UTF-8, redirecciones)
    if has_pwsh then
      vim.o.shell = "pwsh"
    end
  end
end
