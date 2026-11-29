---@class neon.agents
--- Helpers para programación agéntica:
---   * copiar rutas/@menciones/bloques/diagnósticos para pegarlos en Claude Code, OpenCode, Codex...
---   * enviar contexto directo a un agente que corre en otro panel de Herdr (herdr agent prompt)
local utils = require("neon.utils")
local M = {}

local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Neon · agentes" })
end

local function copy(text, label)
  vim.fn.setreg("+", text)
  vim.fn.setreg('"', text)
  local preview = text:gsub("\n.*", " …")
  notify(("Copiado %s: %s"):format(label, #preview > 90 and preview:sub(1, 87) .. "…" or preview))
end

--- Rango actual: selección visual (si hay) o la línea del cursor
---@return integer start, integer finish, boolean visual
local function current_range()
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    local s, e = vim.fn.line("v"), vim.fn.line(".")
    if s > e then
      s, e = e, s
    end
    vim.api.nvim_feedkeys(esc, "nx", false)
    return s, e, true
  end
  local l = vim.fn.line(".")
  return l, l, false
end

local function lines_suffix(s, e)
  return s == e and ("#L%d"):format(s) or ("#L%d-%d"):format(s, e)
end

local ft_to_lang =
  { typescriptreact = "tsx", javascriptreact = "jsx", typescript = "ts", javascript = "js", sh = "bash" }

---@param s integer
---@param e integer
local function codeblock(s, e)
  local rel = utils.relative_path() or "[sin nombre]"
  local code = vim.api.nvim_buf_get_lines(0, s - 1, e, false)
  local lang = ft_to_lang[vim.bo.filetype] or vim.bo.filetype
  local header = s == e and ("`%s` (L%d):"):format(rel, s) or ("`%s` (L%d-%d):"):format(rel, s, e)
  return table.concat(vim.list_extend({ header, "```" .. lang }, vim.list_extend(code, { "```" })), "\n")
end

function M.yank_relative_path()
  local rel = utils.relative_path()
  if not rel then
    return notify("El buffer no tiene archivo", vim.log.levels.WARN)
  end
  copy(rel .. lines_suffix(vim.fn.line("."), vim.fn.line(".")), "ruta")
end

function M.yank_absolute_path()
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    return notify("El buffer no tiene archivo", vim.log.levels.WARN)
  end
  copy(vim.fs.normalize(vim.fn.fnamemodify(name, ":p")) .. lines_suffix(vim.fn.line("."), vim.fn.line(".")), "ruta")
end

--- @mención estilo Claude Code / OpenCode: @src/app.ts#L10-20
function M.yank_mention()
  local rel = utils.relative_path()
  if not rel then
    return notify("El buffer no tiene archivo", vim.log.levels.WARN)
  end
  local s, e, visual = current_range()
  copy("@" .. rel .. (visual and lines_suffix(s, e) or ""), "mención")
end

function M.yank_codeblock()
  local s, e = current_range()
  copy(codeblock(s, e), "bloque")
end

local severity = { "ERROR", "WARN", "INFO", "HINT" }

function M.yank_diagnostics()
  local lnum = vim.fn.line(".")
  local diags = vim.diagnostic.get(0, { lnum = lnum - 1 })
  if #diags == 0 then
    return notify("Sin diagnósticos en esta línea")
  end
  local rel = utils.relative_path() or "?"
  local out = {}
  for _, d in ipairs(diags) do
    out[#out + 1] = ("%s:%d:%d: %s%s %s"):format(
      rel,
      d.lnum + 1,
      d.col + 1,
      severity[d.severity] or "?",
      d.source and (" [" .. d.source .. (d.code and (" " .. tostring(d.code)) or "") .. "]") or "",
      d.message
    )
  end
  local line = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1] or ""
  copy(table.concat(out, "\n") .. "\n\nLínea: " .. vim.trim(line), "diagnósticos")
end

-- ── Herdr ──────────────────────────────────────────────────────────────────
local function herdr_bin()
  return vim.env.HERDR_BIN_PATH or "herdr"
end

local status_icon = { working = "●", blocked = "◉", done = "✔", idle = "○", unknown = "?" }

---@param cb fun(panes: table[]?, err: string?)
local function agent_panes(cb)
  if vim.fn.executable(herdr_bin()) == 0 then
    return cb(nil, "herdr no está instalado (https://herdr.dev)")
  end
  vim.system({ herdr_bin(), "pane", "list" }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        return cb(nil, vim.trim(res.stderr or "") ~= "" and res.stderr or "herdr pane list falló")
      end
      local ok, data = pcall(vim.json.decode, res.stdout or "", { luanil = { object = true, array = true } })
      if not ok or type(data) ~= "table" or type(data.result) ~= "table" then
        return cb(nil, "respuesta inesperada de herdr")
      end
      local panes = {}
      for _, p in ipairs(data.result.panes or {}) do
        if p.agent and p.pane_id ~= vim.env.HERDR_PANE_ID then
          panes[#panes + 1] = p
        end
      end
      cb(panes)
    end)
  end)
end

local function pane_label(p)
  local who = p.display_agent or p.agent or "agente"
  local where = p.label or p.terminal_title_stripped or p.title or vim.fn.fnamemodify(p.cwd or "", ":t")
  return ("%s %s · %s · %s"):format(
    status_icon[p.agent_status or "unknown"] or "?",
    who,
    p.agent_status or "?",
    where or p.pane_id
  )
end

--- Construye el contexto a enviar ANTES de cualquier UI asíncrona
local function build_context()
  local rel = utils.relative_path()
  local s, e, visual = current_range()
  if visual then
    return codeblock(s, e), rel
  end
  return rel and ("@" .. rel .. lines_suffix(s, e)) or "", rel
end

local function send(pane_id, context)
  vim.ui.input({ prompt = "Mensaje para el agente (Enter = solo contexto): " }, function(msg)
    if msg == nil then
      return
    end
    local text = vim.trim(((msg ~= "" and (msg .. "\n\n")) or "") .. context)
    if text == "" then
      return notify("Nada que enviar", vim.log.levels.WARN)
    end
    vim.system({ herdr_bin(), "agent", "prompt", pane_id, text }, { text = true }, function(res)
      vim.schedule(function()
        if res.code == 0 then
          M._last_pane = pane_id
          notify("Enviado al agente " .. pane_id)
        else
          notify("herdr agent prompt falló: " .. vim.trim(res.stderr or ""), vim.log.levels.ERROR)
        end
      end)
    end)
  end)
end

function M.herdr_send()
  local context = build_context()
  agent_panes(function(panes, err)
    if not panes then
      return notify(err or "error", vim.log.levels.WARN)
    end
    if #panes == 0 then
      return notify("No hay agentes corriendo en Herdr (abre claude/codex/opencode en un panel)", vim.log.levels.WARN)
    end
    if #panes == 1 then
      return send(panes[1].pane_id, context)
    end
    vim.ui.select(panes, { prompt = "Agente Herdr", format_item = pane_label }, function(choice)
      if choice then
        send(choice.pane_id, context)
      end
    end)
  end)
end

function M.herdr_send_last()
  if not M._last_pane then
    return M.herdr_send()
  end
  send(M._last_pane, build_context())
end

function M.herdr_list()
  agent_panes(function(panes, err)
    if not panes then
      return notify(err or "error", vim.log.levels.WARN)
    end
    if #panes == 0 then
      return notify("No hay agentes en Herdr")
    end
    notify(table.concat(vim.tbl_map(pane_label, panes), "\n"))
  end)
end

return M
