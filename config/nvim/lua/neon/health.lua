--- :checkhealth neon — el mismo diagnóstico de `neon doctor` más lo que solo se ve desde Neovim
--- (servidores LSP, parsers, Mason, molten). Arreglo automático: :NeonFix.
local M = {}

local function system_checks(h)
  h.start("Neon Vim Ultimate: sistema (neon doctor)")
  if vim.fn.executable("node") == 0 then
    return h.error("falta Node.js: lo usan neon doctor, neon fix, neon web y neon phone", { "neon install lo instala" })
  end
  local script = require("neon.web").script("neon-doctor.mjs")
  local res = vim.system({ "node", script, "doctor", "--json" }, { text = true, env = { NO_COLOR = "1" } }):wait(90000)
  local ok, data = pcall(vim.json.decode, res.stdout or "")
  if not ok or type(data) ~= "table" or type(data.checks) ~= "table" then
    return h.error("neon doctor falló: " .. vim.trim(res.stderr or ""))
  end
  for _, c in ipairs(data.checks) do
    local msg = ("%s: %s"):format(c.title, c.detail)
    local advice = {}
    if type(c.fix) == "table" then
      advice[#advice + 1] = (c.fix.auto and (":NeonFix " .. c.id .. " → ") or "") .. c.fix.label
      if type(c.fix.manual) == "string" then
        advice[#advice + 1] = c.fix.manual
      end
    end
    if c.status == "ok" then
      h.ok(msg)
    elseif c.status == "warn" then
      h.warn(msg, advice)
    elseif c.status == "fail" then
      h.error(msg, advice)
    else
      h.info(msg)
    end
  end
end

local function nvim_checks(h)
  local neon = require("neon")
  h.start("Neon Vim Ultimate: Neovim por dentro")
  if neon.offline() then
    h.info("OPSEC: Neovim no instala nada al abrir; `neon sync` (o :NeonFix neovim) instala lo que falte")
  end

  -- Servidores LSP activos cuyo ejecutable no existe (Mason los deja en su bin/, que no siempre está en el PATH aún)
  local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data") --[[@as string]], "mason", "bin")
  local function installed(bin)
    if vim.fn.executable(bin) == 1 then
      return true
    end
    for _, ext in ipairs(neon.is_win and { ".cmd", ".exe", "" } or { "" }) do
      if vim.uv.fs_stat(vim.fs.joinpath(mason_bin, bin .. ext)) then
        return true
      end
    end
    return false
  end
  local missing = {}
  for name, sopts in pairs(LazyVim.opts("nvim-lspconfig").servers or {}) do
    if name ~= "*" and sopts and (type(sopts) ~= "table" or sopts.enabled ~= false) then
      local okc, cfg = pcall(function()
        return vim.lsp.config[name]
      end)
      local cmd = okc and cfg and cfg.cmd
      if type(cmd) == "table" and type(cmd[1]) == "string" and not installed(cmd[1]) then
        missing[#missing + 1] = name
      end
    end
  end
  table.sort(missing)
  if #missing == 0 then
    h.ok("servidores LSP de tus perfiles instalados")
  else
    h.error("servidores LSP sin instalar: " .. table.concat(missing, ", "), { ":NeonFix neovim (o :Mason)" })
  end

  -- Herramientas de Mason (formateadores, linters, debuggers)
  local tools = LazyVim.opts("mason.nvim").ensure_installed or {}
  local okr, registry = pcall(require, "mason-registry")
  if okr and #tools > 0 then
    local absent = vim.tbl_filter(function(name)
      return not registry.is_installed(name)
    end, tools)
    if #absent == 0 then
      h.ok(("Mason: %d herramientas instaladas"):format(#tools))
    else
      h.error("Mason: faltan " .. table.concat(absent, ", "), { ":NeonFix neovim (o :MasonLog para ver por qué)" })
    end
  end

  -- Parsers de Treesitter que faltan o no cargan (un binario a medio compilar o bloqueado por Windows)
  local broken = {}
  for _, lang in ipairs(LazyVim.opts("nvim-treesitter").ensure_installed or {}) do
    local okp, res = pcall(vim.treesitter.language.add, lang)
    if not okp or not res then
      broken[#broken + 1] = lang
    end
  end
  if #broken == 0 then
    h.ok("parsers de Treesitter cargan")
  else
    h.error("parsers que faltan o no cargan: " .. table.concat(broken, ", "), { ":NeonFix treesitter neovim" })
  end

  if neon.has_profile("data") then
    if vim.fn.has("python3") == 0 then
      h.error("sin provider python3: molten y los notebooks no funcionan", { ":NeonFix python" })
    elseif vim.fn.exists(":MoltenInit") ~= 2 then
      h.error("molten no está registrado (comandos Molten* faltan)", { ":NeonFix neovim" })
    else
      h.ok("molten y el provider python3")
    end
  end
  h.info("Arreglo automático: :NeonFix (o `neon fix` en una terminal) · simulación: :NeonFix --dry-run")
end

function M.check()
  local h = vim.health
  system_checks(h)
  nvim_checks(h)
end

return M
