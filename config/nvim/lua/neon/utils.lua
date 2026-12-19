---@class neon.utils
local M = {}

local root_markers = {
  ".git",
  "package.json",
  "pom.xml",
  "build.gradle",
  "build.gradle.kts",
  "pubspec.yaml",
  "Cargo.toml",
  "go.mod",
  "pyproject.toml",
  "Makefile",
}

--- Raíz del proyecto del buffer actual
---@param buf? integer
---@return string
function M.root(buf)
  buf = buf or 0
  local name = vim.api.nvim_buf_get_name(buf)
  local start = name ~= "" and vim.fs.dirname(name) or vim.uv.cwd()
  local found = vim.fs.root(start, root_markers)
  return vim.fs.normalize(found or vim.uv.cwd() or ".")
end

--- Ruta del buffer relativa a la raíz del proyecto (con / en todos los SO)
---@param buf? integer
---@return string?
function M.relative_path(buf)
  local name = vim.api.nvim_buf_get_name(buf or 0)
  if name == "" then
    return nil
  end
  local abs = vim.fs.normalize(vim.fn.fnamemodify(name, ":p"))
  local root = M.root(buf)
  if abs:sub(1, #root + 1):lower() == (root .. "/"):lower() then
    return abs:sub(#root + 2)
  end
  return vim.fn.fnamemodify(name, ":~:.")
end

--- Abre el package.json del proyecto en una ventana flotante (craftzdog)
function M.open_package_json()
  local file = vim.fs.joinpath(M.root(), "package.json")
  if vim.fn.filereadable(file) == 0 then
    vim.notify("No hay package.json en " .. M.root(), vim.log.levels.WARN)
    return
  end
  local width, height = math.floor(vim.o.columns * 0.8), math.floor(vim.o.lines * 0.8)
  local buf = vim.fn.bufadd(file)
  vim.fn.bufload(buf)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((vim.o.columns - width) / 2),
    row = math.floor((vim.o.lines - height) / 2),
    style = "minimal",
    border = "rounded",
    title = " package.json ",
    title_pos = "center",
  })
  vim.wo[win].cursorline = true
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, function()
      pcall(vim.api.nvim_win_close, win, true)
    end, { buffer = buf, silent = true })
  end
end

--- Cierra todos los buffers que no se ven en ninguna ventana (craftzdog)
function M.delete_hidden_buffers()
  local visible = {}
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    visible[vim.api.nvim_win_get_buf(win)] = true
  end
  local deleted, skipped = 0, 0
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and not visible[buf] then
      if vim.bo[buf].modified then
        skipped = skipped + 1
      else
        pcall(vim.api.nvim_buf_delete, buf, {})
        deleted = deleted + 1
      end
    end
  end
  local msg = ("Cerrados %d buffers ocultos"):format(deleted)
  if skipped > 0 then
    msg = msg .. (" (%d con cambios sin guardar)"):format(skipped)
  end
  vim.notify(msg)
end

--- Activa/desactiva format-on-save en el buffer actual
function M.toggle_formatter()
  local b = vim.b[0]
  b.autoformat = b.autoformat == false and true or false
  vim.notify(b.autoformat and "Format-on-save ON (buffer)" or "Format-on-save OFF (buffer)")
end

-- Windows: código de salida de un programa que Smart App Control / Device Guard no deja correr
-- (ERROR_SYSTEM_INTEGRITY_POLICY_VIOLATION)
M.SAC_EXIT = 4551
local blocked = {}

--- ¿El sistema bloquea este ejecutable? (Smart App Control / Device Guard en Windows).
--- Se prueba una sola vez por sesión con `--version` (sin efectos) y avisa una vez.
---@param cmd string
---@return boolean
function M.blocked_by_os(cmd)
  if vim.fn.has("win32") == 0 then
    return false
  end
  if blocked[cmd] == nil then
    blocked[cmd] = false
    local exe = vim.fn.exepath(cmd)
    if exe ~= "" then
      local okk, res = pcall(function()
        return vim.system({ exe, "--version" }, { stdin = "", text = true }):wait(5000)
      end)
      if not okk then
        -- Windows no dejó ni crear el proceso: libuv no conoce ese error y lo llama UNKNOWN
        blocked[cmd] = tostring(res):find("UNKNOWN", 1, true) ~= nil
      else
        local out = (res.stdout or "") .. (res.stderr or "")
        blocked[cmd] = res.code == M.SAC_EXIT
          or out:find("Device Guard", 1, true) ~= nil
          or out:find("Application Control", 1, true) ~= nil
          or out:find("Control de aplicaciones", 1, true) ~= nil
      end
      if blocked[cmd] then
        vim.schedule(function()
          vim.notify(
            ("Windows (Smart App Control) bloquea %s por no tener firma: se omite. Mira README › Problemas comunes."):format(
              vim.fn.fnamemodify(cmd, ":t")
            ),
            vim.log.levels.WARN,
            { title = "Neon" }
          )
        end)
      end
    end
  end
  return blocked[cmd]
end

return M
