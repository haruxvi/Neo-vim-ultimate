---@class neon.web
--- Navegador a elección acoplado junto al código (como el bloque web de Wave o el navegador
--- de VS Code): Brave, Chrome, Edge, Vivaldi, Opera, Arc, Firefox, LibreWolf, Zen, Mullvad,
--- Tor, Safari... La lógica vive en lib/neon-web.mjs, la misma que usan `neon web` y Herdr.
local M = {}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Neon · web" })
end

--- Raíz del repo de Neon (la config de Neovim es un enlace a <repo>/config/nvim)
function M.root()
  local env = vim.env.NEON_HOME
  if env and vim.uv.fs_stat(vim.fs.joinpath(env, "lib", "neon-web.mjs")) then
    return env
  end
  local cfg = vim.fn.stdpath("config") --[[@as string]]
  local real = vim.uv.fs_realpath(cfg) or cfg
  return vim.fs.dirname(vim.fs.dirname(real))
end

---@param name string
function M.script(name)
  return vim.fs.joinpath(M.root(), "lib", name)
end

--- Corre lib/<script> con Node sin bloquear Neovim
---@param script string
---@param args string[]
---@param cb? fun(res: vim.SystemCompleted)
---@return vim.SystemObj?
function M.node(script, args, cb)
  if vim.fn.executable("node") == 0 then
    notify("Falta Node.js (lo instala el perfil base de Neon)", vim.log.levels.ERROR)
    return nil
  end
  local cmd = vim.list_extend({ "node", M.script(script) }, args)
  return vim.system(cmd, { text = true, env = { NO_COLOR = "1" } }, function(res)
    vim.schedule(function()
      if cb then
        return cb(res)
      end
      local out = vim.trim((res.code ~= 0 and res.stderr ~= "") and res.stderr or res.stdout or "")
      if out ~= "" then
        notify(out, res.code ~= 0 and vim.log.levels.ERROR or vim.log.levels.INFO)
      end
    end)
  end)
end

---@param res vim.SystemCompleted
local function json(res)
  if res.code ~= 0 then
    notify(vim.trim(res.stderr or ""), vim.log.levels.ERROR)
    return nil
  end
  local ok, data = pcall(vim.json.decode, res.stdout or "", { luanil = { object = true, array = true } })
  return ok and data or nil
end

--- Abre una URL, puerto ("5173"), archivo o búsqueda en el navegador acoplado
---@param target string
---@param opts? {browser?: string, tab?: boolean, private?: boolean, devtools?: boolean}
function M.open(target, opts)
  opts = opts or {}
  local args = { target }
  if opts.browser then
    vim.list_extend(args, { "--browser", opts.browser })
  end
  for _, flag in ipairs({ "tab", "private", "devtools" }) do
    if opts[flag] then
      args[#args + 1] = "--" .. flag
    end
  end
  return M.node("neon-web.mjs", args)
end

--- URL bajo el cursor o en la selección (http, localhost:3000, archivo...)
---@return string?
function M.target_under_cursor()
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" then
    local text = table.concat(vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos(".")), " ")
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    return vim.trim(text) ~= "" and vim.trim(text) or nil
  end
  local ok, urls = pcall(vim.ui._get_urls) -- links de markdown, URLs del LSP/treesitter
  if ok and type(urls) == "table" and urls[1] and urls[1]:match("^%a[%w+.-]*:") then
    return urls[1]
  end
  local cfile = vim.fn.expand("<cfile>")
  if cfile:match("^%a[%w+.-]*://") or cfile:match("^localhost:%d+") or cfile:match("^127%.0%.0%.1:%d+") then
    return cfile
  end
  return nil
end

--- <leader>Wo: abre lo que hay bajo el cursor o pregunta qué abrir
function M.open_prompt()
  local target = M.target_under_cursor()
  if target then
    return M.open(target)
  end
  vim.ui.input({ prompt = "URL, puerto o búsqueda: ", default = "localhost:" }, function(input)
    if input and vim.trim(input) ~= "" then
      M.open(vim.trim(input))
    end
  end)
end

--- Lista de navegadores instalados → elegir uno
---@param cb fun(browser: {id: string, name: string, family: string, default: boolean})
function M.pick_browser(cb)
  M.node("neon-web.mjs", { "--list", "--json" }, function(res)
    local list = json(res)
    if not list or #list == 0 then
      return notify("No encontré navegadores instalados", vim.log.levels.WARN)
    end
    vim.ui.select(list, {
      prompt = "Navegador",
      format_item = function(b)
        return ("%s%s  ·  %s"):format(b.default and "● " or "  ", b.name, b.family)
      end,
    }, function(choice)
      if choice then
        cb(choice)
      end
    end)
  end)
end

--- <leader>Wb: elegir navegador para esta vez
function M.open_with()
  M.pick_browser(function(b)
    local target = M.target_under_cursor()
    if target then
      return M.open(target, { browser = b.id })
    end
    vim.ui.input({ prompt = b.name .. " → URL, puerto o búsqueda: ", default = "localhost:" }, function(input)
      if input and vim.trim(input) ~= "" then
        M.open(vim.trim(input), { browser = b.id })
      end
    end)
  end)
end

--- <leader>WB: navegador por defecto (se guarda en ~/.config/neon/settings.json)
function M.set_default()
  M.pick_browser(function(b)
    M.node("neon-web.mjs", { "--default", b.id })
  end)
end

--- <leader>Wd: servidores de desarrollo escuchando en localhost (Vite, Next, Angular, Spring...)
function M.dev_servers()
  M.node("neon-web.mjs", { "--servers", "--json" }, function(res)
    local list = json(res)
    if not list then
      return
    end
    if #list == 0 then
      return notify("No hay servidores de desarrollo escuchando en localhost", vim.log.levels.WARN)
    end
    if #list == 1 then
      return M.open(list[1].url)
    end
    vim.ui.select(list, {
      prompt = "Servidor de desarrollo",
      format_item = function(s)
        local extra = s.title ~= "" and s.title or s.server
        return extra ~= "" and ("%s  ·  %s"):format(s.url, extra) or s.url
      end,
    }, function(choice)
      if choice then
        M.open(choice.url)
      end
    end)
  end)
end

--- <leader>Ws: busca en la web la selección o la palabra bajo el cursor (con el lenguaje)
function M.search()
  local target = M.target_under_cursor()
  local word = target or vim.fn.expand("<cword>")
  local lang = vim.bo.filetype ~= "" and (vim.bo.filetype .. " ") or ""
  vim.ui.input({ prompt = "Buscar en la web: ", default = word ~= "" and (lang .. word) or "" }, function(input)
    if input and vim.trim(input) ~= "" then
      M.open(vim.trim(input))
    end
  end)
end

--- <leader>Wp: vista previa en vivo del archivo (Markdown, HTML, SVG, AsciiDoc) en el navegador
function M.preview()
  local ft = vim.bo.filetype
  if ft == "markdown" and vim.fn.exists(":MarkdownPreviewToggle") == 2 then
    return vim.cmd("MarkdownPreviewToggle")
  end
  if vim.fn.exists(":LivePreview") == 2 then
    return vim.cmd("LivePreview start")
  end
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    return notify("Guarda el archivo para previsualizarlo", vim.log.levels.WARN)
  end
  M.open(file)
end

local term_browsers = { "carbonyl", "browsh", "w3m", "lynx" }

--- <leader>Wt: navegador DENTRO de la terminal (carbonyl renderiza Chromium completo)
function M.terminal()
  local bin
  for _, b in ipairs(term_browsers) do
    if vim.fn.executable(b) == 1 then
      bin = b
      break
    end
  end
  if not bin then
    return notify(
      "Instala un navegador de terminal: carbonyl (npm i -g carbonyl), browsh, w3m o lynx",
      vim.log.levels.WARN
    )
  end
  local function launch(url)
    local cmd = bin == "browsh" and { bin, "--startup-url", url } or { bin, url }
    Snacks.terminal(cmd, { win = { position = "right", width = 0.45 }, auto_close = true })
  end
  local target = M.target_under_cursor()
  if target then
    return launch(target)
  end
  vim.ui.input({ prompt = bin .. " → URL: ", default = "https://" }, function(input)
    if input and vim.trim(input) ~= "" then
      launch(vim.trim(input))
    end
  end)
end

--- <leader>Wx: cierra el navegador acoplado y devuelve la terminal a su tamaño
function M.close()
  M.node("neon-web.mjs", { "--close" })
end

--- markdown-preview.nvim abre su vista previa en el navegador acoplado, y gx / los enlaces
--- de los plugins usan el navegador que elegiste (si elegiste uno en vez del del sistema)
function M.setup()
  vim.cmd([[
    function! NeonOpenBrowser(url) abort
      call v:lua.require'neon.web'.open(a:url)
    endfunction
  ]])
  vim.g.mkdp_browserfunc = "NeonOpenBrowser"

  local browser = require("neon").settings.browser or {}
  if M._ui_open or browser.default == nil or browser.default == "auto" or browser.default == "system" then
    return
  end
  M._ui_open = vim.ui.open
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.open = function(path, opt)
    if type(path) == "string" and path:match("^https?://") then
      local obj = M.open(path, { tab = browser.gx ~= "dock" })
      if obj then
        return obj, nil
      end
    end
    return M._ui_open(path, opt)
  end
end

return M
