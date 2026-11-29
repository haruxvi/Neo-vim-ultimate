-- Autocmds (cargados en VeryLazy). Defaults de LazyVim:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
local augroup = function(name)
  return vim.api.nvim_create_augroup("neon_" .. name, { clear = true })
end

-- Cursorline solo en la ventana activa (craftzdog)
local cl = augroup("cursorline")
vim.api.nvim_create_autocmd({ "VimEnter", "WinEnter", "BufWinEnter" }, {
  group = cl,
  callback = function()
    if vim.bo.buftype == "" then
      vim.wo.cursorline = true
    end
  end,
})
vim.api.nvim_create_autocmd("WinLeave", {
  group = cl,
  callback = function()
    vim.wo.cursorline = false
  end,
})

-- Tipos de archivo extra
vim.filetype.add({
  extension = {
    mdx = "markdown",
    mjml = "html",
    http = "http",
    rest = "http",
    jsonl = "jsonl",
    gradle = "groovy",
  },
  filename = {
    ["Jenkinsfile"] = "groovy",
    [".env"] = "sh",
    ["docker-compose.yml"] = "yaml.docker-compose",
    ["docker-compose.yaml"] = "yaml.docker-compose",
    ["compose.yml"] = "yaml.docker-compose",
    ["compose.yaml"] = "yaml.docker-compose",
  },
  pattern = {
    ["%.env%.[%w_.-]+"] = "sh",
    [".*/application.*%.properties"] = "jproperties",
  },
})

-- Recargar archivos cambiados por agentes (Claude Code/OpenCode editan en disco)
vim.api.nvim_create_autocmd({ "FocusGained", "TermClose", "TermLeave", "BufEnter", "CursorHold" }, {
  group = augroup("agent_autoread"),
  callback = function()
    if vim.o.buftype ~= "nofile" and vim.fn.getcmdwintype() == "" then
      vim.cmd("checktime")
    end
  end,
})
