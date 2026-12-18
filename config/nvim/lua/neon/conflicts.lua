---@class neon.conflicts
--- Conflictos de merge al estilo VS Code: resalta el cambio actual (HEAD) y el entrante,
--- muestra las acciones arriba de cada conflicto y los resuelve con una tecla.
---   <leader>gxo actual · <leader>gxt entrante · <leader>gxb ambos · <leader>gx0 ninguno
---   ]x / [x conflicto siguiente / anterior · <leader>gxl todos los archivos en conflicto
--- (Reemplaza a git-conflict.nvim, que en Windows no reconoce los buffers abiertos con "/".)
local M = {}

local ns = vim.api.nvim_create_namespace("neon_conflicts")
local OURS, BASE, MID, THEIRS = "^<<<<<<<", "^|||||||", "^=======\r?$", "^>>>>>>>"
local MAX_LINES = 50000

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Neon · conflictos" })
end

---@class neon.Conflict
---@field start integer  línea de <<<<<<< (1-indexed)
---@field base? integer  línea de ||||||| (merge diff3)
---@field mid integer    línea de =======
---@field finish integer línea de >>>>>>>

--- Conflictos del buffer, en orden
---@param buf? integer
---@return neon.Conflict[]
function M.find(buf)
  buf = buf or 0
  if vim.api.nvim_buf_line_count(buf) > MAX_LINES then
    return {}
  end
  local list, cur = {}, nil
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:match(OURS) then
      cur = { start = i }
    elseif cur and not cur.mid and line:match(BASE) then
      cur.base = i
    elseif cur and not cur.mid and line:match(MID) then
      cur.mid = i
    elseif cur and cur.mid and line:match(THEIRS) then
      cur.finish = i
      list[#list + 1] = cur
      cur = nil
    end
  end
  return list
end

local function set_hl()
  for name, link in pairs({
    NeonConflictOurs = "DiffAdd",
    NeonConflictTheirs = "DiffText",
    NeonConflictBase = "DiffChange",
    NeonConflictMarker = "Title",
    NeonConflictHint = "Comment",
  }) do
    vim.api.nvim_set_hl(0, name, { link = link, default = true })
  end
end

local function line_hl(buf, from, to, group)
  for l = from, to do
    vim.api.nvim_buf_set_extmark(buf, ns, l - 1, 0, { line_hl_group = group, priority = 200 })
  end
end

local keys = {
  { "<leader>gxo", "ours", "Conflicto: quedarse con el actual" },
  { "<leader>gxt", "theirs", "Conflicto: quedarse con el entrante" },
  { "<leader>gxb", "both", "Conflicto: ambos" },
  { "<leader>gx0", "none", "Conflicto: ninguno" },
}

-- Atajos del buffer que se taparon mientras había conflictos (p. ej. ]x/[x de las celdas
-- de notebook): se devuelven al resolver el último
local covered = {} ---@type table<integer, table<string, table|false>>

local function set_buffer_keys(buf, on)
  local maps = {
    {
      "]x",
      function()
        M.jump(1)
      end,
      "Conflicto siguiente",
    },
    {
      "[x",
      function()
        M.jump(-1)
      end,
      "Conflicto anterior",
    },
  }
  for _, k in ipairs(keys) do
    maps[#maps + 1] = {
      k[1],
      function()
        M.choose(k[2])
      end,
      k[3],
    }
  end
  covered[buf] = covered[buf] or {}
  for _, m in ipairs(maps) do
    local lhs = m[1]
    if on then
      if covered[buf][lhs] == nil then
        local prev = vim.api.nvim_buf_call(buf, function()
          return vim.fn.maparg(lhs, "n", false, true)
        end)
        covered[buf][lhs] = prev.buffer == 1 and prev or false
      end
      vim.keymap.set("n", lhs, m[2], { buffer = buf, desc = m[3] })
    else
      pcall(vim.keymap.del, "n", lhs, { buffer = buf })
      local prev = covered[buf][lhs]
      if prev then
        vim.api.nvim_buf_call(buf, function()
          vim.fn.mapset("n", false, prev)
        end)
      end
      covered[buf][lhs] = nil
    end
  end
end

--- Resalta los conflictos del buffer, activa sus atajos y devuelve la lista
---@param buf? integer
---@return neon.Conflict[]
function M.refresh(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return {}
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local list = M.find(buf)
  for _, c in ipairs(list) do
    local ours_end = (c.base or c.mid) - 1
    line_hl(buf, c.start, c.start, "NeonConflictMarker")
    line_hl(buf, c.start + 1, ours_end, "NeonConflictOurs")
    if c.base then
      line_hl(buf, c.base, c.mid - 1, "NeonConflictBase")
    end
    line_hl(buf, c.mid, c.mid, "NeonConflictMarker")
    line_hl(buf, c.mid + 1, c.finish - 1, "NeonConflictTheirs")
    line_hl(buf, c.finish, c.finish, "NeonConflictMarker")
    vim.api.nvim_buf_set_extmark(buf, ns, c.start - 1, 0, {
      virt_lines_above = true,
      virt_lines = {
        {
          {
            "  actual <leader>gxo · entrante <leader>gxt · ambos <leader>gxb · ninguno <leader>gx0",
            "NeonConflictHint",
          },
        },
      },
    })
  end
  local had = (vim.b[buf].neon_conflicts or 0) > 0
  vim.b[buf].neon_conflicts = #list
  if (#list > 0) ~= had then
    set_buffer_keys(buf, #list > 0)
    -- los diagnósticos de un archivo con marcadores de conflicto son ruido (como hace VS Code)
    pcall(vim.diagnostic.enable, #list == 0, { bufnr = buf })
  end
  return list
end

---@param list neon.Conflict[]
---@param row integer
local function at(list, row)
  for _, c in ipairs(list) do
    if row >= c.start and row <= c.finish then
      return c
    end
  end
end

--- Resuelve el conflicto bajo el cursor
---@param side "ours"|"theirs"|"both"|"none"
function M.choose(side)
  local buf = vim.api.nvim_get_current_buf()
  local c = at(M.find(buf), vim.api.nvim_win_get_cursor(0)[1])
  if not c then
    return notify("No hay un conflicto bajo el cursor (usa ]x)", vim.log.levels.WARN)
  end
  local get = function(from, to)
    return to >= from and vim.api.nvim_buf_get_lines(buf, from - 1, to, false) or {}
  end
  local ours = get(c.start + 1, (c.base or c.mid) - 1)
  local theirs = get(c.mid + 1, c.finish - 1)
  local lines = ({
    ours = ours,
    theirs = theirs,
    both = vim.list_extend(vim.deepcopy(ours), theirs),
    none = {},
  })[side]
  vim.api.nvim_buf_set_lines(buf, c.start - 1, c.finish, false, lines)
  vim.api.nvim_win_set_cursor(0, { math.min(c.start, vim.api.nvim_buf_line_count(buf)), 0 })
  if #M.refresh(buf) == 0 then
    notify("Sin conflictos en este archivo: guárdalo y haz git add")
  end
end

---@param dir 1|-1
function M.jump(dir)
  local list = M.find(0)
  if #list == 0 then
    return notify("No hay conflictos en este archivo", vim.log.levels.WARN)
  end
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local target
  if dir > 0 then
    target = vim.iter(list):find(function(c)
      return c.start > row
    end) or list[1]
  else
    target = vim.iter(list):rev():find(function(c)
      return c.start < row
    end) or list[#list]
  end
  vim.api.nvim_win_set_cursor(0, { target.start, 0 })
end

--- Archivos en conflicto del repo (git diff --diff-filter=U) → quickfix
function M.list()
  local root = vim.fs.root(0, ".git") or vim.uv.cwd()
  local res = vim.system({ "git", "-C", root, "diff", "--name-only", "--diff-filter=U" }, { text = true }):wait()
  local items = {}
  for _, rel in ipairs(vim.split(vim.trim(res.stdout or ""), "\n", { trimempty = true })) do
    local file = vim.fs.joinpath(root, rel)
    local lnum = 1
    for i, line in ipairs(vim.fn.readfile(file, "", MAX_LINES)) do
      if line:match(OURS) then
        lnum = i
        break
      end
    end
    items[#items + 1] = { filename = file, lnum = lnum, text = "conflicto de merge" }
  end
  if #items == 0 then
    return notify("No hay archivos en conflicto")
  end
  vim.fn.setqflist(items, "r")
  vim.fn.setqflist({}, "a", { title = "Conflictos de merge" })
  vim.cmd("botright copen")
end

function M.setup()
  set_hl()
  local group = vim.api.nvim_create_augroup("neon_conflicts", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_hl })
  local timers = {}
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "FileChangedShellPost" }, {
    group = group,
    callback = function(ev)
      M.refresh(ev.buf)
    end,
  })
  -- al editar: solo en buffers que ya tenían conflictos, con un pequeño retraso
  vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
    group = group,
    callback = function(ev)
      if (vim.b[ev.buf].neon_conflicts or 0) == 0 then
        return
      end
      timers[ev.buf] = timers[ev.buf] or assert(vim.uv.new_timer())
      timers[ev.buf]:start(
        200,
        0,
        vim.schedule_wrap(function()
          M.refresh(ev.buf)
        end)
      )
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      if timers[ev.buf] then
        timers[ev.buf]:close()
        timers[ev.buf] = nil
      end
      covered[ev.buf] = nil
    end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      M.refresh(buf)
    end
  end
end

return M
