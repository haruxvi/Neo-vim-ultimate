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
  if vim.fn.exists("*MoltenEvaluateRange") == 0 then
    vim.notify(
      "molten-nvim no está cargado. Ejecuta :MoltenInit (y :UpdateRemotePlugins si es la primera vez).",
      vim.log.levels.WARN
    )
    return false
  end
  return true
end

local function eval_range(s, e)
  if not (s and e) or e < s then
    return vim.notify("No hay celda bajo el cursor", vim.log.levels.WARN)
  end
  if molten_ready() then
    vim.fn.MoltenEvaluateRange(s, e)
  end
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
  local venv = vim.env.VIRTUAL_ENV
  if venv and vim.tbl_contains(kernels, vim.fn.fnamemodify(venv, ":t")) then
    return vim.cmd("MoltenInit " .. vim.fn.fnamemodify(venv, ":t"))
  end
  vim.ui.select(kernels, { prompt = "Kernel Jupyter" }, function(choice)
    if choice then
      vim.cmd("MoltenInit " .. choice)
    end
  end)
end

return M
