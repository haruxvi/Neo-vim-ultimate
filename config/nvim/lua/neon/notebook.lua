---@class neon.notebook
--- Celdas estilo Spyder / VS Code / PyCharm ("# %%") y bloques ```python en markdown,
--- ejecutadas en un kernel Jupyter con molten-nvim (salidas inline, imágenes, etc.).
local M = {}

local percent = "^%s*[#%-/]+%s*%%%%" -- "# %%", "-- %%", "// %%"
local fence_open = "^%s*```%s*{?[%w_+-]+"
local fence_close = "^%s*```%s*$"

local function is_markdown()
  local ft = vim.bo.filetype
  return ft == "markdown" or ft == "quarto" or ft == "rmd"
end

--- Rango (1-indexed, inclusivo) de la celda bajo el cursor
---@param lnum? integer
---@return integer? start, integer? finish
function M.cell_range(lnum)
  lnum = lnum or vim.fn.line(".")
  local last = vim.fn.line("$")
  local get = function(l)
    return vim.fn.getline(l)
  end

  if is_markdown() then
    local s
    for l = lnum, 1, -1 do
      local line = get(l)
      if line:match(fence_open) then
        s = l
        break
      elseif line:match(fence_close) and l ~= lnum then
        return nil
      end
    end
    if not s then
      return nil
    end
    for l = s + 1, last do
      if get(l):match(fence_close) then
        return s + 1, l - 1
      end
    end
    return nil
  end

  local s = 1
  for l = lnum, 1, -1 do
    if get(l):match(percent) then
      s = l + 1
      break
    end
  end
  local e = last
  for l = math.max(lnum + 1, s), last do
    if get(l):match(percent) then
      e = l - 1
      break
    end
  end
  return s, e
end

---@return integer[] starts de todas las celdas del buffer
local function all_cells()
  local cells, last = {}, vim.fn.line("$")
  if is_markdown() then
    local l = 1
    while l <= last do
      if vim.fn.getline(l):match(fence_open) then
        local s, e = M.cell_range(l + 1)
        if s and e then
          cells[#cells + 1] = { s, e }
          l = e + 1
        end
      end
      l = l + 1
    end
  else
    local s = 1
    for l = 1, last do
      if vim.fn.getline(l):match(percent) then
        if l - 1 >= s then
          cells[#cells + 1] = { s, l - 1 }
        end
        s = l + 1
      end
    end
    if s <= last then
      cells[#cells + 1] = { s, last }
    end
  end
  return cells
end

local function molten_ready()
  -- Las funciones de un remote plugin se definen al primer uso (FuncUndefined), así que
  -- exists("*MoltenEvaluateRange") da 0 aunque todo esté bien: se mira el comando.
  if vim.fn.exists(":MoltenEvaluateLine") ~= 2 then
    vim.notify(
      "molten-nvim no está cargado. Ejecuta :MoltenInit (y :UpdateRemotePlugins si es la primera vez).",
      vim.log.levels.WARN
    )
    return false
  end
  return true
end

-- Si se evalúa antes de que el kernel esté listo, la salida se pierde: al conectarse,
-- molten vacía el canal IOPub (jupyter_client.wait_for_ready) y con él la salida de la
-- celda. Por eso las celdas esperan al evento MoltenKernelReady, como hace el propio
-- molten cuando inicia un kernel desde su prompt.
M.ready = {} ---@type table<string, boolean> kernel_id -> listo
local pending = {} ---@type {buf: integer, s: integer, e: integer}[]
local pending_timer ---@type uv.uv_timer_t?

local function running(buf_only)
  local ok, ks = pcall(vim.fn.MoltenRunningKernels, buf_only)
  return ok and type(ks) == "table" and ks or {}
end

--- ¿Están listos los kernels del buffer actual? Sin kernel también vale: molten pregunta
--- cuál iniciar y espera solo a que esté listo.
local function kernels_ready()
  for _, id in ipairs(running(true)) do
    if not M.ready[id] then
      return false
    end
  end
  return true
end

local function stop_timer()
  if pending_timer then
    pending_timer:stop()
    pending_timer:close()
    pending_timer = nil
  end
end

local function flush()
  local rest = {}
  for _, job in ipairs(pending) do
    local win = vim.api.nvim_buf_is_valid(job.buf) and vim.fn.bufwinid(job.buf) or -1
    if job.buf == vim.api.nvim_get_current_buf() then
      win = vim.api.nvim_get_current_win()
    end
    if win == -1 then
      vim.notify("Celda pendiente descartada: su buffer ya no está visible", vim.log.levels.WARN)
    else
      local done = false
      vim.api.nvim_win_call(win, function()
        if kernels_ready() then
          done = true
          vim.fn.MoltenEvaluateRange(job.s, job.e)
        end
      end)
      if not done then
        rest[#rest + 1] = job
      end
    end
  end
  pending = rest
  if #pending == 0 then
    stop_timer()
  end
end

--- Registra los eventos de molten. Se llama desde el `init` del plugin para no perderse
--- ningún MoltenKernelReady aunque este módulo se use más tarde.
function M.setup()
  if M._did_setup then
    return
  end
  M._did_setup = true
  local group = vim.api.nvim_create_augroup("neon_notebook", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MoltenKernelReady",
    callback = function(ev)
      local id = type(ev.data) == "table" and ev.data.kernel_id or nil
      if id then
        M.ready[id] = true
      end
      vim.schedule(flush) -- fuera de la llamada RPC de molten
    end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MoltenDeinitPost",
    callback = function()
      -- molten borra el kernel de su lista después de este evento
      vim.schedule(function()
        local alive = {}
        for _, id in ipairs(running(false)) do
          alive[id] = true
        end
        for id in pairs(M.ready) do
          if not alive[id] then
            M.ready[id] = nil
          end
        end
      end)
    end,
  })
end

local function eval_range(s, e)
  if not (s and e) or e < s then
    return vim.notify("No hay celda bajo el cursor", vim.log.levels.WARN)
  end
  if not molten_ready() then
    return
  end
  if kernels_ready() then
    return vim.fn.MoltenEvaluateRange(s, e)
  end
  if #pending == 0 then
    vim.notify("El kernel está arrancando: la celda se ejecuta apenas esté listo", vim.log.levels.INFO)
  end
  pending[#pending + 1] = { buf = vim.api.nvim_get_current_buf(), s = s, e = e }
  if not pending_timer then
    pending_timer = assert(vim.uv.new_timer())
    pending_timer:start(
      120000,
      0,
      vim.schedule_wrap(function()
        stop_timer()
        if #pending > 0 then
          pending = {}
          vim.notify(
            "El kernel no quedó listo en 2 minutos: se descartaron las celdas pendientes (revisa :MoltenInfo)",
            vim.log.levels.WARN
          )
        end
      end)
    )
  end
end

--- Reinicia el kernel del buffer (sus celdas vuelven a esperar a que esté listo)
function M.restart()
  for _, id in ipairs(running(true)) do
    M.ready[id] = nil
  end
  vim.cmd("MoltenRestart!")
end

function M.run_cell()
  eval_range(M.cell_range())
end

function M.run_cell_and_next()
  local s, e = M.cell_range()
  eval_range(s, e)
  if e then
    M.goto_cell(1, e)
  end
end

function M.run_above()
  local cur = vim.fn.line(".")
  for _, c in ipairs(all_cells()) do
    if c[1] <= cur then
      eval_range(c[1], c[2])
    end
  end
end

function M.run_all()
  for _, c in ipairs(all_cells()) do
    eval_range(c[1], c[2])
  end
end

---@param dir 1|-1
---@param from? integer
function M.goto_cell(dir, from)
  local cur = from or vim.fn.line(".")
  local cells = all_cells()
  if dir > 0 then
    for _, c in ipairs(cells) do
      if c[1] > cur then
        return vim.api.nvim_win_set_cursor(0, { c[1], 0 })
      end
    end
  else
    for i = #cells, 1, -1 do
      if cells[i][2] < cur and cells[i][1] < cur then
        return vim.api.nvim_win_set_cursor(0, { cells[i][1], 0 })
      end
    end
  end
end

function M.goto_next()
  M.goto_cell(1)
end

function M.goto_prev()
  M.goto_cell(-1)
end

--- Inserta un separador de celda nuevo debajo de la celda actual
function M.new_cell()
  local _, e = M.cell_range()
  e = e or vim.fn.line(".")
  local lines = is_markdown() and { "", "```python", "", "```" } or { "", "# %%", "" }
  vim.api.nvim_buf_set_lines(0, e, e, false, lines)
  vim.api.nvim_win_set_cursor(0, { e + (is_markdown() and 3 or 3), 0 })
  vim.cmd("startinsert")
end

--- Inicializa molten con el kernel indicado o pregunta (neon-ds es el kernel de datos de Neon)
function M.init()
  local ok, kernels = pcall(vim.fn.MoltenAvailableKernels)
  if not ok or type(kernels) ~= "table" or #kernels == 0 then
    return vim.cmd("MoltenInit")
  end
  -- el nombre va como argumento, no dentro de la línea de comando: un "|" no puede inyectar Ex
  local function init(name)
    vim.cmd({ cmd = "MoltenInit", args = { name } })
  end
  local venv = vim.env.VIRTUAL_ENV
  if venv and vim.tbl_contains(kernels, vim.fn.fnamemodify(venv, ":t")) then
    return init(vim.fn.fnamemodify(venv, ":t"))
  end
  vim.ui.select(kernels, { prompt = "Kernel Jupyter" }, function(choice)
    if choice then
      init(choice)
    end
  end)
end

return M
