-- Neon Vim Ultimate · suite de pruebas headless (uso real, sin UI)
--
--   nvim --headless -c "lua dofile([[tests/nvim/neon_spec.lua]])" </dev/null
--
-- Variables de entorno:
--   NEON_TEST_FILTER=texto   solo corre los casos cuyo nombre contenga ese texto (a|b|c: cualquiera)
--   NEON_TEST_OUT=ruta       archivo del reporte (por defecto ~/.cache/nvim/neon-test/report.txt)
--   NEON_TEST_FAST=1         omite los servidores lentos (jdtls, kotlin, dart)
--
-- Crea proyectos de ejemplo en una carpeta temporal, abre archivos reales y comprueba que
-- los LSP den errores reales, que formateen/linteen, que funcionen los atajos, Jupyter, etc.
-- Los casos de un perfil desactivado o sin la herramienta instalada se marcan como omitidos.
local neon = require("neon")
local is_win = neon.is_win
local filter = vim.env.NEON_TEST_FILTER
local fast = vim.env.NEON_TEST_FAST == "1"
local report_path = vim.env.NEON_TEST_OUT or vim.fs.joinpath(vim.fn.stdpath("cache"), "neon-test", "report.txt")

local stats = { pass = 0, fail = 0, skip = 0 }
local report, failures = {}, {}
local function out(s)
  report[#report + 1] = s
  io.stdout:write(s .. "\n")
  io.stdout:flush()
end

-- Notificaciones: se registran todas (algunos casos las revisan) y los ERROR aparte
local notes, error_notes = {}, {}
local current_test = "arranque"
-- Se muestran como el vim.notify de Neovim, sin encadenar al anterior: al arrancar es la cola de
-- LazyVim, que reenvía sus avisos a vim.notify; si se los devolviera, no se vaciaría nunca.
vim.notify = function(msg, level)
  level = level or vim.log.levels.INFO
  notes[#notes + 1] = { msg = tostring(msg), level = level }
  if level >= vim.log.levels.ERROR then
    error_notes[#error_notes + 1] = ("[%s] %s"):format(current_test, tostring(msg))
  end
  local hl = level >= vim.log.levels.ERROR and "ErrorMsg" or level == vim.log.levels.WARN and "WarningMsg" or nil
  pcall(vim.api.nvim_echo, { { tostring(msg), hl } }, true, {})
end

-- Vigilante: si algo se cuelga, escribe el reporte y sale con código 3
local watchdog = assert(vim.uv.new_timer())
watchdog:start((tonumber(vim.env.NEON_TEST_TIMEOUT_MIN or "") or 25) * 60 * 1000, 0, function()
  vim.schedule(function()
    out("✘ TIMEOUT global de la suite")
    vim.fn.mkdir(vim.fs.dirname(report_path), "p")
    vim.fn.writefile(report, report_path)
    vim.cmd("3cquit!")
  end)
end)

-- ── mini framework ─────────────────────────────────────────────────────────
local function skip(reason)
  error({ skip = reason }, 0)
end

-- Buffers sin nombre de cada caso (scratch): se borran al terminarlo. Dos buffers sin
-- nombre del mismo filetype llegan al LSP con la misma URI (file:///) y el servidor se queja.
local scratch_bufs = {}

-- Una ventana flotante (oil, picker, popup) que deja una prueba no debe recibir los :edit
-- de la siguiente: en CI eso dejó a la prueba de Lua editando dentro de oil
local function close_floats()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(w).relative ~= "" then
      pcall(vim.api.nvim_win_close, w, true)
    end
  end
end

local function section(title)
  out("\n▌ " .. title)
end

local function test(name, fn)
  if filter then
    local hit = false
    for part in filter:lower():gmatch("[^|]+") do
      hit = hit or name:lower():find(vim.trim(part), 1, true) ~= nil
    end
    if not hit then
      return
    end
  end
  current_test = name
  local t0 = vim.uv.hrtime()
  local ok, err = xpcall(fn, function(e)
    if type(e) == "table" then
      return e
    end
    return debug.traceback(tostring(e), 2)
  end)
  local ms = math.floor((vim.uv.hrtime() - t0) / 1e6)
  if ok then
    stats.pass = stats.pass + 1
    out(("  ✔ %s  (%d ms)"):format(name, ms))
  elseif type(err) == "table" and err.skip then
    stats.skip = stats.skip + 1
    out(("  ○ %s — omitido: %s"):format(name, err.skip))
  else
    stats.fail = stats.fail + 1
    failures[#failures + 1] = name
    out(("  ✘ %s\n      %s"):format(name, (tostring(err):gsub("\n", "\n      "))))
    -- En GitHub Actions el fallo queda como anotación (legible sin bajar los logs)
    if vim.env.GITHUB_ACTIONS == "true" then
      local msg = tostring(err):gsub("%%", "%%25"):gsub("\r", ""):gsub("\n", "%%0A"):sub(1, 1500)
      io.stdout:write(("::error title=Neovim · %s::%s\n"):format(name:gsub("[:,]", " "), msg))
    end
  end
  pcall(vim.cmd, "silent! stopinsert")
  close_floats()
  pcall(vim.cmd, "silent! only!")
  pcall(vim.cmd, "silent! tabonly!")
  for _, b in ipairs(scratch_bufs) do
    pcall(vim.api.nvim_buf_delete, b, { force = true })
  end
  scratch_bufs = {}
end

local function eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      ("%s\n esperado: %s\n obtenido: %s"):format(
        msg or "valores distintos",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      0
    )
  end
end
local function ok(v, msg)
  if not v then
    error(msg or "se esperaba verdadero", 0)
  end
end
local function contains(text, needle, msg)
  if not tostring(text):find(needle, 1, true) then
    error(("%s\n buscaba: %s\n en: %s"):format(msg or "texto no encontrado", needle, tostring(text):sub(1, 600)), 0)
  end
end

-- ── helpers ────────────────────────────────────────────────────────────────
local function has(bin)
  return vim.fn.executable(bin) == 1
end
local function need(bin)
  if not has(bin) then
    skip(bin .. " no está instalado")
  end
end
local function need_profile(p)
  if not neon.has_profile(p) then
    skip("perfil '" .. p .. "' desactivado")
  end
end
local function wait(ms, cond)
  return vim.wait(ms, cond or function()
    return false
  end, 50)
end
local function load(...)
  require("lazy").load({ plugins = { ... } })
end
local function feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mx", false)
end
local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf or 0, 0, -1, false)
end
local function text(buf)
  return table.concat(lines(buf), "\n")
end

local tmp = vim.fs.normalize(vim.fn.tempname() .. "-neon")
vim.fn.mkdir(tmp, "p")
local function write(rel, content)
  local p = vim.fs.joinpath(tmp, rel)
  vim.fn.mkdir(vim.fs.dirname(p), "p")
  vim.fn.writefile(vim.split(content, "\n", { plain = true }), p)
  return p
end
local function open(path)
  close_floats()
  vim.cmd.edit(vim.fn.fnameescape(path))
  -- el buffer del archivo y no "el actual": en el CI de Windows la ventana quedó con un buffer de oil
  local buf = vim.fn.bufadd(path)
  if vim.api.nvim_get_current_buf() ~= buf then
    vim.api.nvim_win_set_buf(0, buf)
  end
  return buf
end
local function scratch(content, ft)
  vim.cmd("enew!")
  local buf = vim.api.nvim_get_current_buf()
  scratch_bufs[#scratch_bufs + 1] = buf
  vim.bo[buf].buftype = ""
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(content, "\n", { plain = true }))
  if ft then
    vim.bo[buf].filetype = ft
  end
  return buf
end
local function client(buf, pattern, ms)
  local found
  wait(ms or 60000, function()
    for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
      if c.name:find(pattern) then
        found = c
        return true
      end
    end
    return false
  end)
  if not found then
    -- En CI no hay logs a mano: el fallo trae lo necesario para saber por qué
    local names = vim.tbl_map(function(c)
      return c.name
    end, vim.lsp.get_clients({ bufnr = buf }))
    local log = vim.fn.readfile(vim.lsp.get_log_path(), "", -2000)
    local hits = vim.tbl_filter(function(l)
      return l:find(pattern, 1, true) ~= nil and (l:find("ERROR", 1, true) or l:find("WARN", 1, true))
    end, log)
    for _, l in ipairs(hits) do
      if
        l:find("Control de aplicaciones", 1, true)
        or l:find("Application Control", 1, true)
        or l:find("Device Guard", 1, true)
      then
        skip("Windows (Smart App Control) bloquea un archivo de " .. pattern .. " (mira :checkhealth neon)")
      end
    end
    -- sin líneas del servidor en el log: puede que ni arrancó (ejecutable que Mason sigue instalando)
    local installing = {}
    pcall(function()
      for _, p in ipairs(require("mason-registry").get_all_packages()) do
        if p:is_installing() then
          installing[#installing + 1] = p.name
        end
      end
    end)
    local tail = #hits > 0 and vim.list_slice(hits, math.max(1, #hits - 2)) or vim.list_slice(log, #log - 1)
    error(
      ("%s no se conectó · %s · ft=%s · clientes=%s · Mason instalando: %s · log: %s"):format(
        pattern,
        vim.api.nvim_buf_get_name(buf),
        vim.bo[buf].filetype,
        table.concat(names, ","),
        #installing > 0 and table.concat(installing, ",") or "nada",
        table.concat(tail, " | "):sub(1, 600)
      ),
      0
    )
  end
  return found
end
local function diag(buf, pattern, ms)
  local found
  wait(ms or 60000, function()
    for _, d in ipairs(vim.diagnostic.get(buf)) do
      if d.message:find(pattern) or tostring(d.code or ""):find(pattern) then
        found = d
        return true
      end
    end
    return false
  end)
  return found
end
local function diags_text(buf)
  return table.concat(
    vim.tbl_map(function(d)
      return ("[%s] %s"):format(d.source or "?", d.message)
    end, vim.diagnostic.get(buf)),
    " | "
  )
end
local function format_file(rel, content)
  local buf = open(write(rel, content))
  require("conform").format({ bufnr = buf, async = false, timeout_ms = 45000, lsp_format = "fallback" })
  return text(buf), buf
end
local function run(cmd, opts)
  local okk, res = pcall(function()
    return vim.system(cmd, vim.tbl_extend("force", { text = true }, opts or {})):wait(120000)
  end)
  return okk and res or { code = -1, stdout = "", stderr = tostring(res) }
end

--- Windows con Smart App Control / Device Guard: los binarios compilados localmente sin
--- firma (gopls de Mason, gofumpt, lazygit...) pueden quedar bloqueados por el sistema.
local function sac_blocked(bin)
  pcall(require("lazy").load, { plugins = { "mason.nvim" } }) -- mason/bin en el PATH
  return require("neon.utils").blocked_by_os(bin)
end

-- Sin UI no existe el evento UIEnter, y lazy.nvim dispara VeryLazy desde ahí: es cuando
-- LazyVim carga keymaps/autocmds/lualine. Se simula lo que pasa al abrir una terminal.
if not vim.g.did_very_lazy then
  vim.api.nvim_exec_autocmds("UIEnter", { modeline = false })
end
local ready = wait(20000, function()
  return vim.fn.maparg("<leader>yf", "n") ~= "" and package.loaded["lualine"] ~= nil
end)
if not ready then
  io.stdout:write("[aviso] VeryLazy no terminó en 20 s\n")
end
wait(500)
local startup_messages = vim.api.nvim_exec2("messages", { output = true }).output or ""
out(("Neon Vim Ultimate · pruebas · Neovim %s · %s"):format(tostring(vim.version()), os.date("%Y-%m-%d %H:%M")))
out("carpeta temporal: " .. tmp)

-- ═══════════════════════════════════════════════════════════════════════════
section("Arranque y ajustes")

test("arranque sin errores en :messages", function()
  for line in startup_messages:gmatch("[^\n]+") do
    if line:match("Error") or line:match("^E%d+:") then
      error("mensaje de error al arrancar: " .. line, 0)
    end
  end
end)

test("lazy.nvim: todos los plugins instalados", function()
  local missing = {}
  for name, p in pairs(require("lazy.core.config").plugins) do
    if not (p._ and p._.installed) and p.enabled ~= false and p.cond ~= false then
      missing[#missing + 1] = name
    end
  end
  eq(missing, {}, "plugins sin instalar")
  -- Con todos los perfiles apagados (CI: --profiles none) queda solo el núcleo
  local any = false
  for _, on in pairs(neon.settings.profiles) do
    any = any or on == true
  end
  local min = any and 80 or 50
  ok(require("lazy").stats().count >= min, ("menos de %d plugins: %d"):format(min, require("lazy").stats().count))
end)

test("tiempo de arranque razonable (< 400 ms)", function()
  local st = require("lazy").stats().startuptime
  -- Sin UI, lazy.nvim a veces no alcanza a medir (0) y con el equipo ocupado esta instancia
  -- no es representativa: se mide en Neovims limpios con --startuptime y vale el mejor de 3
  if st <= 0 or st >= 400 then
    local best
    for _ = 1, 3 do
      local log = vim.fn.tempname()
      run({ vim.v.progpath, "--headless", "--startuptime", log, "-c", "qa!" }, { stdin = "" })
      for _, line in ipairs(vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {}) do
        local ms = tonumber(line:match("^(%d+%.%d+)%s+%d+%.%d+:%s+%-%-%- NVIM STARTED %-%-%-"))
        if ms then
          best = math.min(best or ms, ms)
        end
      end
    end
    ok(best, "no pude medir el arranque con --startuptime")
    st = best
  end
  out(("      arranque: %.0f ms"):format(st))
  ok(st < 400, ("arranque lento: %.0f ms"):format(st))
end)

test("colorscheme Solarized Osaka transparente", function()
  eq(vim.g.colors_name, "solarized-osaka")
  local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
  eq(normal.bg, nil, "Normal debería no tener fondo (transparente)")
  ok(vim.api.nvim_get_hl(0, { name = "FloatBorder" }).fg ~= nil, "FloatBorder sin color")
end)

test("settings.json leído con perfiles", function()
  local s = neon.settings
  eq(type(s.profiles), "table")
  for _, p in ipairs({ "web", "backend", "mobile", "data", "devops", "ai", "extra" }) do
    eq(type(s.profiles[p]), "boolean", "perfil " .. p)
  end
  eq(s.colorscheme, "solarized-osaka")
end)

test("perfil ultimate: enciende todos los perfiles y sus extras", function()
  local expanded = neon.expand_profiles({ ultimate = true })
  for name in pairs(neon.defaults.profiles) do
    eq(expanded[name], true, "ultimate no encendió " .. name)
  end
  local saved = neon.settings.profiles
  neon.settings.profiles = expanded
  local okk, specs = pcall(neon.extras)
  neon.settings.profiles = saved
  ok(okk, tostring(specs))
  local imports = vim.tbl_map(function(s)
    return s.import
  end, specs)
  for _, extra in ipairs({
    "lang.java",
    "lang.typescript",
    "lang.python",
    "lang.php",
    "lang.zig",
    "lang.terraform",
    "editor.refactoring",
  }) do
    ok(vim.tbl_contains(imports, "lazyvim.plugins.extras." .. extra), "ultimate sin " .. extra)
  end
end)

test("extras de LazyVim según perfiles", function()
  local imports = vim.tbl_map(function(spec)
    return spec.import
  end, neon.extras())
  local set = {}
  for _, i in pairs(imports) do -- pairs: los fragmentos sin import (nvim-lint junto a lang.elixir) dejan huecos
    set[i:gsub("^lazyvim%.plugins%.extras%.", "")] = true
  end
  for _, core in ipairs({ "dap.core", "test.core", "lang.markdown", "lang.json", "editor.overseer" }) do
    ok(set[core], "falta extra núcleo " .. core)
  end
  if neon.has_profile("backend") then
    for _, e in ipairs({ "lang.java", "lang.python", "lang.go", "lang.sql", "lang.docker" }) do
      ok(set[e], "falta extra backend " .. e)
    end
  end
  if neon.has_profile("web") then
    ok(set["lang.typescript"] and set["lang.tailwind"], "faltan extras web")
  end
  if neon.has_ai("claudecode") then
    ok(set["ai.claudecode"], "falta ai.claudecode")
  end
  ok(not set["util.rest"], "util.rest (kulala, con licencia) no debería importarse")
  if not neon.has_profile("extra") then
    ok(not set["lang.php"], "lang.php importado con perfil extra desactivado")
  end
end)

test("opciones estilo craftzdog", function()
  eq(vim.g.mapleader, " ")
  eq(vim.g.maplocalleader, "\\")
  eq(vim.o.scrolloff, 10)
  eq(vim.o.cmdheight, 0)
  eq(vim.o.laststatus, 3)
  eq(vim.o.swapfile, false)
  eq(vim.o.undofile, true)
  eq(vim.o.title, true)
  eq(vim.o.winborder, "rounded")
  eq(vim.o.inccommand, "split")
end)

test("provider python3 apunta al venv de Neon (pynvim)", function()
  ok(vim.fn.executable(neon.paths.python) == 1, "no existe " .. neon.paths.python)
  eq(vim.g.python3_host_prog, neon.paths.python)
  if sac_blocked(neon.paths.python) then
    skip("Windows (Smart App Control) bloquea " .. neon.paths.python .. ": neon fix python lo rehace")
  end
  local res = run({ neon.paths.python, "-c", "import pynvim, jupyter_client, jupytext; print('ok')" })
  contains(res.stdout, "ok", "faltan paquetes en el venv: " .. (res.stderr or ""))
end)

if is_win then
  test("Windows: shell de Neovim es PowerShell 7", function()
    ok(vim.o.shell:find("pwsh"), "shell = " .. vim.o.shell)
  end)
end

-- ═══════════════════════════════════════════════════════════════════════════
section("Atajos (existen y apuntan a lo correcto)")

local expected_maps = {
  { "n", ";f" },
  { "n", ";r" },
  { "n", ";;" },
  { "n", ";e" },
  { "n", ";s" },
  { "n", ";c" },
  { "n", ";g" },
  { "n", ";h" },
  { "n", ";k" },
  { "n", ";d" },
  { "n", ";D" },
  { "n", ";K" },
  { "n", "<leader>ku" },
  { "n", "<leader>kd" },
  { "n", "<leader>kl" },
  { "n", "<leader>kp" },
  { "n", ";q" },
  { "n", ";b" },
  { "n", ";x" },
  { "n", "\\\\" },
  { "n", "ss" },
  { "n", "sv" },
  { "n", "sh" },
  { "n", "sj" },
  { "n", "sk" },
  { "n", "sl" },
  { "n", "sf" },
  { "n", "te" },
  { "n", "<Tab>" },
  { "n", "<S-Tab>" },
  { "n", "+" },
  { "n", "-" },
  { "n", "<C-a>" },
  { "n", "<C-j>" },
  { "n", "x" },
  { "n", "<leader>p" },
  { "n", "<leader>i" },
  { "n", "<leader>j" },
  { "n", "<leader>z" },
  { "n", "<leader>bh" },
  { "n", "<leader>cj" },
  { "n", "<leader>yf" },
  { "n", "<leader>yp" },
  { "n", "<leader>ya" },
  { "x", "<leader>ya" },
  { "x", "<leader>yc" },
  { "n", "<leader>yd" },
  { "n", "<leader>ah" },
  { "x", "<leader>ah" },
  { "n", "<leader>aH" },
  { "n", "<leader>al" },
  { "n", "<leader>gd" },
  { "n", "<leader>gb" },
  { "n", "<leader>gB" },
  { "n", "<leader>gy" },
  { "n", "<leader>gY" },
  { "n", "<leader>gv" },
  { "n", "<leader>gV" },
}
if neon.has_ai("claudecode") then
  vim.list_extend(expected_maps, { { "n", "<leader>ac" }, { "n", "<leader>af" }, { "n", "<leader>am" } })
end
if neon.has_ai("sidekick") then
  vim.list_extend(expected_maps, {
    { "n", "<leader>at" },
    { "n", "<leader>aS" },
    { "n", "<leader>ao" },
    { "n", "<leader>ax" },
    { "n", "<leader>ag" },
  })
end

test(("%d atajos definidos"):format(#expected_maps), function()
  local missing = {}
  for _, m in ipairs(expected_maps) do
    local def = vim.fn.maparg(m[2], m[1], false, true)
    if vim.tbl_isempty(def) then
      missing[#missing + 1] = m[1] .. " " .. m[2]
    end
  end
  eq(missing, {}, "atajos faltantes")
end)

test("x borra sin copiar al registro", function()
  eq(vim.fn.maparg("x", "n"), '"_x')
end)

test("flash ya no usa 's' (libre para splits de craftzdog)", function()
  local def = vim.fn.maparg("s", "n", false, true)
  ok(vim.tbl_isempty(def) or not (def.desc or ""):lower():find("flash"), "s sigue mapeado a flash")
end)

test("los atajos de git ganan a los de LazyVim", function()
  contains(vim.fn.maparg("<leader>gd", "n", false, true).desc or "", "diff")
  contains(vim.fn.maparg("<leader>gb", "n", false, true).desc or "", "Blame")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Edición: uso real con teclas")

test("cowboy: 10× j se mueve, la 11ª se frena", function()
  if not neon.settings.ui.discipline then
    skip("ui.discipline desactivado")
  end
  wait(2200) -- deja que se reinicie el contador
  scratch(table.concat(vim.tbl_map(tostring, vim.fn.range(1, 40)), "\n"))
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local before = #notes
  for _ = 1, 11 do
    feed("j")
  end
  eq(vim.fn.line("."), 11, "línea tras 11 j")
  local warned = false
  for i = before + 1, #notes do
    if notes[i].msg:find("Cowboy") then
      warned = true
    end
  end
  ok(warned, "no apareció 'Hold it Cowboy!'")
  feed("5j")
  eq(vim.fn.line("."), 16, "con conteo (5j) siempre se permite")
end)

test("x no pisa el registro sin nombre", function()
  scratch("keep\nabc")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal! yy")
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  feed("x")
  eq(lines()[2], "bc")
  eq(vim.fn.getreg('"'), "keep\n")
end)

test("<leader>p pega el último yank aunque hayas borrado después", function()
  scratch("yanked\ndeleted")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal! yy")
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  vim.cmd("normal! dd")
  feed("<leader>p")
  eq(lines(), { "yanked", "yanked" })
end)

test("dial: + incrementa números y alterna true/false", function()
  load("dial.nvim")
  scratch("x = 41\nflag = true")
  vim.api.nvim_win_set_cursor(0, { 1, 4 })
  feed("+")
  eq(lines()[1], "x = 42")
  vim.api.nvim_win_set_cursor(0, { 2, 7 })
  feed("+")
  eq(lines()[2], "flag = false")
  vim.api.nvim_win_set_cursor(0, { 1, 4 })
  feed("-")
  eq(lines()[1], "x = 41")
end)

test("<C-a> selecciona todo el buffer", function()
  scratch("a\nb\nc\nd")
  feed("<C-a>")
  eq(vim.fn.mode(), "V")
  eq({ vim.fn.line("v"), vim.fn.line(".") }, { 1, 4 })
  feed("<Esc>")
end)

test("ss / sv dividen y sh/sl navegan", function()
  scratch("hola")
  local n = #vim.api.nvim_tabpage_list_wins(0)
  feed("ss")
  feed("sv")
  eq(#vim.api.nvim_tabpage_list_wins(0), n + 2)
  local w = vim.api.nvim_get_current_win()
  feed("sh")
  ok(vim.api.nvim_get_current_win() ~= w, "sh no cambió de ventana")
end)

test("te abre tab nueva y <Tab> cicla", function()
  local n = vim.fn.tabpagenr("$")
  feed("te")
  eq(vim.fn.tabpagenr("$"), n + 1)
  local cur = vim.fn.tabpagenr()
  feed("<Tab>")
  ok(vim.fn.tabpagenr() ~= cur, "<Tab> no cambió de tab")
end)

test('surround: gsaiw" envuelve la palabra', function()
  load("mini.surround")
  scratch("hola mundo")
  vim.api.nvim_win_set_cursor(0, { 1, 1 })
  feed('gsaiw"')
  eq(lines()[1], '"hola" mundo')
end)

test("comentar con gcc (lua)", function()
  scratch("local a = 1", "lua")
  feed("gcc")
  eq(lines()[1], "-- local a = 1")
end)

test("oil abre directorios y sf abre el flotante", function()
  load("oil.nvim")
  vim.cmd("Oil " .. vim.fn.fnameescape(tmp))
  wait(3000, function()
    return vim.bo.filetype == "oil"
  end)
  eq(vim.bo.filetype, "oil")
  vim.cmd("enew!")
  feed("sf")
  local floating = wait(3000, function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      if vim.api.nvim_win_get_config(w).relative ~= "" then
        return true
      end
    end
    return false
  end)
  ok(floating, "sf no abrió ventana flotante")
  -- oil carga los directorios en segundo plano. Si termina con su ventana ya cerrada, corre
  -- BufReadPost en la ventana actual y le pone ft=oil al archivo abierto ahí (pasaba en el CI de
  -- Windows con la prueba siguiente). Se espera a que termine y sus buffers se borran.
  local loading = require("oil.loading")
  local function oil_bufs()
    return vim.tbl_filter(function(b)
      return vim.api.nvim_buf_get_name(b):find("^oil://") ~= nil
    end, vim.api.nvim_list_bufs())
  end
  wait(15000, function()
    return not vim.iter(oil_bufs()):any(loading.is_loading)
  end)
  pcall(require("oil").close)
  for _, b in ipairs(oil_bufs()) do
    pcall(vim.api.nvim_buf_delete, b, { force = true })
  end
end)

test("<leader>i alterna inlay hints sin error", function()
  scratch("x", "lua")
  feed("<leader>i")
  feed("<leader>i")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Agentes: copiar contexto y Herdr")

local agents = require("neon.agents")
local proj = vim.fs.joinpath(tmp, "proj")
vim.fn.mkdir(vim.fs.joinpath(proj, ".git"), "p")
local app = write("proj/src/app.lua", "local M = {}\nfunction M.suma(a, b)\n  return a + b\nend\nreturn M")

test("<leader>yf copia ruta relativa con línea", function()
  open(app)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  agents.yank_relative_path()
  eq(vim.fn.getreg('"'), "src/app.lua#L3")
end)

test("<leader>yp copia ruta absoluta con línea", function()
  open(app)
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  agents.yank_absolute_path()
  local reg = vim.fn.getreg('"')
  ok(reg:find("src/app.lua#L2", 1, true), reg)
  ok(reg:sub(1, 1) == "/" or reg:match("^%a:"), "no es absoluta: " .. reg)
end)

test("<leader>ya en visual copia @mención con rango", function()
  open(app)
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  feed("Vjj")
  agents.yank_mention()
  eq(vim.fn.getreg('"'), "@src/app.lua#L2-4")
end)

test("<leader>yc copia bloque de código con ruta y líneas", function()
  open(app)
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  feed("Vj")
  agents.yank_codeblock()
  local reg = vim.fn.getreg('"')
  contains(reg, "`src/app.lua` (L2-3):")
  contains(reg, "```lua\nfunction M.suma(a, b)\n  return a + b\n```")
end)

test("<leader>yd copia diagnósticos de la línea", function()
  local buf = open(app)
  local ns = vim.api.nvim_create_namespace("neon-test")
  vim.diagnostic.set(ns, buf, {
    {
      lnum = 2,
      col = 2,
      message = "boom",
      severity = vim.diagnostic.severity.ERROR,
      source = "neon-test",
      code = "E42",
    },
  })
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  agents.yank_diagnostics()
  contains(vim.fn.getreg('"'), "src/app.lua:3:3: ERROR [neon-test E42] boom")
  vim.diagnostic.reset(ns, buf)
end)

test("el portapapeles del sistema recibe la copia", function()
  if not vim.g.clipboard and vim.fn.has("clipboard") == 0 then
    skip("sin proveedor de portapapeles")
  end
  open(app)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  agents.yank_relative_path()
  eq(vim.fn.getreg("+"), "src/app.lua#L1")
end)

test("herdr_list sin agentes avisa sin romperse", function()
  need("herdr")
  local before = #notes
  agents.herdr_list()
  local got = wait(15000, function()
    return #notes > before
  end)
  ok(got, "herdr_list no respondió")
  local msg = notes[#notes].msg
  ok(msg:find("agente") or msg:find("herdr") or msg:find("●") or msg:find("○"), "respuesta rara: " .. msg)
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Celdas tipo Spyder / Jupyter (neon.notebook)")

local nb = require("neon.notebook")

test("celdas # %% en python", function()
  scratch("import os\n# %%\na = 1\nb = 2\n# %%\nc = 3", "python")
  eq({ nb.cell_range(1) }, { 1, 1 })
  eq({ nb.cell_range(3) }, { 3, 4 })
  eq({ nb.cell_range(4) }, { 3, 4 })
  eq({ nb.cell_range(6) }, { 6, 6 })
end)

test("bloques ``` en markdown y quarto", function()
  scratch("# T\n\n```python\nx = 1\ny = 2\n```\ntexto\n```{r}\n1 + 1\n```", "markdown")
  eq({ nb.cell_range(4) }, { 4, 5 })
  eq({ nb.cell_range(9) }, { 9, 9 })
  eq(nb.cell_range(7), nil, "fuera de un bloque no hay celda")
end)

test("navegar entre celdas ]x / [x", function()
  scratch("import os\n# %%\na = 1\n# %%\nb = 2", "python")
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  nb.goto_next()
  eq(vim.fn.line("."), 3)
  nb.goto_next()
  eq(vim.fn.line("."), 5)
  nb.goto_prev()
  eq(vim.fn.line("."), 3)
end)

test("nueva celda debajo de la actual", function()
  scratch("# %%\na = 1", "python")
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  nb.new_cell()
  vim.cmd("stopinsert")
  eq(lines(), { "# %%", "a = 1", "", "# %%", "" })
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Treesitter")

local parsers = {
  "lua",
  "python",
  "java",
  "javascript",
  "typescript",
  "tsx",
  "go",
  "rust",
  "kotlin",
  "dart",
  "sql",
  "json",
  "yaml",
  "toml",
  "markdown",
  "markdown_inline",
  "bash",
  "powershell",
  "dockerfile",
  "terraform",
  "hurl",
  "http",
  "csv",
  "groovy",
  "xml",
  "html",
  "css",
  "c",
  "cpp",
  "regex",
  "vim",
  "vimdoc",
  "gitcommit",
  "diff",
  "properties",
  "graphql",
}

test("todos los parsers pedidos por la config cargan", function()
  load("nvim-treesitter")
  local wanted = LazyVim.opts("nvim-treesitter").ensure_installed or {}
  local bad, seen = {}, {}
  for _, lang in ipairs(wanted) do
    if not seen[lang] then
      seen[lang] = true
      local okk, res = pcall(vim.treesitter.language.add, lang)
      if not okk or not res then
        bad[#bad + 1] = lang
      end
    end
  end
  out(("      %d parsers verificados"):format(vim.tbl_count(seen)))
  eq(bad, {}, "parsers que no cargan")
end)

test(("parsers de los stacks del setup (%d)"):format(#parsers), function()
  local wanted = {}
  for _, lang in ipairs(LazyVim.opts("nvim-treesitter").ensure_installed or {}) do
    wanted[lang] = true
  end
  local missing = vim.tbl_filter(function(lang)
    return not wanted[lang]
  end, parsers)
  if #missing == #parsers then
    skip("perfil mínimo")
  end
  local bad = {}
  for _, lang in ipairs(parsers) do
    if wanted[lang] then
      local okk, res = pcall(vim.treesitter.language.add, lang)
      if not okk or not res then
        bad[#bad + 1] = lang
      end
    end
  end
  eq(bad, {}, "parsers que no cargan")
end)

test("resaltado treesitter activo al abrir un archivo", function()
  local buf = open(write("ts/hl.py", "def f(x):\n    return x * 2\n"))
  wait(3000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
  ok(vim.treesitter.highlighter.active[buf], "sin highlighter en python")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("LSP: servidores reales con errores reales")

test("Lua (lua_ls): diagnóstico + ir a definición", function()
  local buf = open(
    write("lsp/lua/main.lua", "local function suma(a, b)\n  return a + b\nend\nprint(suma(1, 2))\nprint(noExiste)\n")
  )
  local c = client(buf, "lua_ls", 60000)
  ok(c, "lua_ls no se conectó")
  -- lua_ls publica diagnósticos tras una edición posterior a cargar su workspace:
  -- se edita cada pocos segundos, como alguien escribiendo
  local found
  for i = 1, 12 do
    vim.api.nvim_buf_set_lines(buf, -1, -1, false, { "-- edición " .. i })
    vim.cmd("silent write")
    found = diag(buf, "noExiste", 8000)
    if found then
      break
    end
  end
  ok(found, "sin diagnóstico de global indefinida: " .. diags_text(buf))
  local params = vim.lsp.util.make_position_params(0, c.offset_encoding)
  params.position = { line = 3, character = 7 }
  local res = vim.lsp.buf_request_sync(buf, "textDocument/definition", params, 10000) or {}
  local target
  for _, r in pairs(res) do
    local loc = r.result and (r.result[1] or r.result)
    -- Location ({uri, range}) o LocationLink ({targetUri, targetRange, ...}): Neovim
    -- anuncia linkSupport, así que lua_ls responde con LocationLink
    local range = type(loc) == "table" and (loc.targetSelectionRange or loc.targetRange or loc.range)
    if range then
      target = range.start.line
    end
  end
  eq(target, 0, "la definición de suma está en la línea 1 (respuesta: " .. vim.inspect(res):sub(1, 300) .. ")")
end)

test("Python (basedpyright + ruff): error real y completado", function()
  need_profile("backend")
  local buf =
    open(write("lsp/py/app.py", "import os\n\nprint(os.path.join('a', 'b'))\nprint(variable_inexistente)\nos.pa"))
  ok(client(buf, "basedpyright", 60000), "basedpyright no se conectó")
  ok(client(buf, "ruff", 30000), "ruff no se conectó")
  ok(diag(buf, "variable_inexistente", 60000), "sin error de nombre indefinido: " .. diags_text(buf))
  local c = vim.lsp.get_clients({ bufnr = buf, name = "basedpyright" })[1]
  local params = vim.lsp.util.make_position_params(0, c.offset_encoding)
  params.position = { line = 4, character = 5 }
  local res = vim.lsp.buf_request_sync(buf, "textDocument/completion", params, 15000) or {}
  local labels = {}
  for _, r in pairs(res) do
    local items = r.result and (r.result.items or r.result) or {}
    for _, it in ipairs(items) do
      labels[it.label] = true
    end
  end
  ok(labels["path"], "el completado de os.pa no ofrece 'path'")
end)

test("TypeScript (vtsls): error de tipos", function()
  need_profile("web")
  write("lsp/ts/package.json", '{ "name": "demo", "version": "1.0.0", "type": "module" }')
  write("lsp/ts/tsconfig.json", '{ "compilerOptions": { "strict": true, "target": "ES2022", "module": "ESNext" } }')
  local buf =
    open(write("lsp/ts/src/index.ts", 'const n: number = "texto";\nexport const doble = (x: number) => x * 2;\n'))
  ok(client(buf, "vtsls", 90000), "vtsls no se conectó")
  ok(diag(buf, "not assignable", 90000), "sin error TS2322: " .. diags_text(buf))
end)

test("Go (gopls): variable sin usar", function()
  need_profile("backend")
  need("go")
  write("lsp/go/go.mod", "module demo\n\ngo 1.22\n")
  if sac_blocked("gopls") then
    skip("Smart App Control bloquea gopls.exe (binario compilado sin firma); ver README › Smart App Control")
  end
  local buf = open(write("lsp/go/main.go", "package main\n\nfunc main() {\n\tx := 1\n}\n"))
  ok(client(buf, "gopls", 90000), "gopls no se conectó")
  ok(diag(buf, "declared and not used", 90000), "sin error de variable sin usar: " .. diags_text(buf))
end)

test("Rust (rust-analyzer): tipos incompatibles", function()
  need_profile("backend")
  need("cargo")
  write("lsp/rust/Cargo.toml", '[package]\nname = "demo"\nversion = "0.1.0"\nedition = "2021"\n')
  local buf = open(write("lsp/rust/src/main.rs", 'fn main() {\n    let x: i32 = "texto";\n    println!("{x}");\n}\n'))
  ok(client(buf, "rust", 120000), "rust-analyzer no se conectó")
  ok(diag(buf, "mismatched types", 180000) or diag(buf, "expected", 5000), "sin error de tipos: " .. diags_text(buf))
end)

test("Rust: depurador codelldb apunta a la liblldb del sistema", function()
  need_profile("backend")
  need("cargo")
  load("mason.nvim") -- agrega mason/bin al PATH
  if vim.fn.executable("codelldb") == 0 then
    skip("codelldb no está instalado (Mason)")
  end
  load("rustaceanvim")
  local args = vim.tbl_get(vim.g.rustaceanvim or {}, "dap", "adapter", "executable", "args") or {}
  local lib
  for i, a in ipairs(args) do
    if a == "--liblldb" then
      lib = args[i + 1]
    end
  end
  ok(lib and vim.uv.fs_stat(lib), "liblldb no existe: " .. tostring(lib) .. " · args: " .. vim.inspect(args))
end)

test("Java (jdtls + Lombok): Type mismatch", function()
  need_profile("backend")
  need("java")
  if fast then
    skip("NEON_TEST_FAST")
  end
  write(
    "lsp/java/pom.xml",
    [[<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>demo</groupId>
  <artifactId>demo</artifactId>
  <version>1.0</version>
  <properties>
    <maven.compiler.source>21</maven.compiler.source>
    <maven.compiler.target>21</maven.compiler.target>
  </properties>
</project>]]
  )
  local buf = open(
    write(
      "lsp/java/src/main/java/demo/App.java",
      'package demo;\n\npublic class App {\n  public static void main(String[] args) {\n    int x = "texto";\n  }\n}\n'
    )
  )
  ok(client(buf, "jdtls", 180000), "jdtls no se conectó")
  ok(diag(buf, "Type mismatch", 240000), "sin error de jdtls: " .. diags_text(buf))
end)

test("Spring Boot: extensiones de jdtls disponibles", function()
  need_profile("backend")
  load("spring-boot.nvim")
  local jars = require("spring_boot").java_extensions()
  ok(type(jars) == "table" and #jars > 0, "sin jars de Spring Boot (¿vscode-spring-boot-tools en Mason?)")
end)

test("Kotlin (kotlin-lsp de JetBrains) se conecta", function()
  need_profile("backend")
  need("java")
  if fast then
    skip("NEON_TEST_FAST")
  end
  write("lsp/kotlin/settings.gradle.kts", 'rootProject.name = "demo"')
  local buf = open(write("lsp/kotlin/Main.kt", 'fun main() {\n    val x: Int = "texto"\n    println(x)\n}\n'))
  ok(client(buf, "kotlin", 240000), "kotlin_language_server no se conectó")
end)

test("Dart / Flutter (dartls vía flutter-tools)", function()
  need_profile("mobile")
  need("flutter")
  if fast then
    skip("NEON_TEST_FAST")
  end
  write("lsp/dart/pubspec.yaml", "name: demo\nenvironment:\n  sdk: '>=3.0.0 <4.0.0'\n")
  local buf = open(write("lsp/dart/lib/main.dart", 'void main() {\n  int x = "texto";\n  print(x);\n}\n'))
  ok(client(buf, "dart", 240000), "dartls no se conectó")
  ok(diag(buf, "can't be assigned", 120000), "sin error de dart: " .. diags_text(buf))
end)

-- { nombre, archivo, contenido, patrón del cliente, servidor en lspconfig }
local simple_servers = {
  { "JSON", "lsp/misc/data.json", '{ "a": 1 }', "jsonls", "jsonls" },
  { "YAML", "lsp/misc/conf.yaml", "a: 1\n", "yamlls", "yamlls" },
  { "TOML", "lsp/misc/conf.toml", 'a = "b"\n', "taplo", "taplo" },
  { "Markdown", "lsp/misc/README.md", "# Hola\n", "marksman", "marksman" },
  { "Dockerfile", "lsp/misc/Dockerfile", "FROM alpine:3.20\n", "docker", "dockerls" },
  { "Bash", "lsp/misc/run.sh", "#!/usr/bin/env bash\necho hola\n", "bashls", "bashls" },
  { "HTML", "lsp/web/index.html", "<!doctype html>\n<html><body></body></html>\n", "html", "html" },
  { "CSS", "lsp/web/style.css", "body { color: red; }\n", "cssls", "cssls" },
  { "Terraform", "lsp/infra/main.tf", 'resource "null_resource" "x" {}\n', "terraform", "terraformls" },
}
for _, s in ipairs(simple_servers) do
  test(("%s (%s) se conecta"):format(s[1], s[4]), function()
    local servers = LazyVim.opts("nvim-lspconfig").servers or {}
    local conf = servers[s[5]]
    if conf == nil or conf == false or (type(conf) == "table" and conf.enabled == false) then
      skip(s[5] .. " no está configurado en los perfiles activos")
    end
    local buf = open(write(s[2], s[3]))
    ok(client(buf, s[4], 60000), s[4] .. " no se conectó; clientes: " .. table.concat(
      vim.tbl_map(function(c)
        return c.name
      end, vim.lsp.get_clients({ bufnr = buf })),
      ","
    ))
  end)
end

-- ═══════════════════════════════════════════════════════════════════════════
section("Formateo (conform)")

local format_cases = {
  { "Lua · stylua", "fmt/a.lua", "local x={1,2}", "local x = { 1, 2 }", "stylua" },
  { "Python · ruff", "fmt/a.py", "x=1\ndef f( a ):\n  return a", "x = 1", "ruff", "backend" },
  { "TypeScript · prettier", "fmt/a.ts", "const a={b:1}", "const a = { b: 1 };", "prettier", "web" },
  { "JSON · prettier", "fmt/a.json", '{"a":1,"b":[1,2]}', '{ "a": 1, "b": [1, 2] }', "prettier", "web" },
  { "Go · gofumpt/goimports", "fmt/go/main.go", "package main\nfunc main(){}", "func main() {}", "go", "backend" },
  { "Shell · shfmt", "fmt/a.sh", "if true;then echo hi;fi", "if true; then", "shfmt" },
  { "Dart · dart format", "fmt/a.dart", "void main(){print(1);}", "void main() {", "dart", "mobile" },
  { "Terraform · terraform fmt", "fmt/a.tf", 'resource "a" "b" {\nx=1\n}', "  x = 1", "terraform", "devops" },
}
for _, f in ipairs(format_cases) do
  test(f[1], function()
    if f[6] then
      need_profile(f[6])
    end
    load("conform.nvim")
    local bin = f[5]
    local mason = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin", bin .. (is_win and ".cmd" or ""))
    if not has(bin) and vim.fn.filereadable(mason) == 0 then
      skip(bin .. " no está instalado")
    end
    -- Go: goimports y gofumpt son binarios sin firma; si Windows bloquea los dos no hay con qué
    if bin == "go" and sac_blocked("goimports") and sac_blocked("gofumpt") then
      skip("Smart App Control bloquea goimports y gofumpt")
    end
    local result = format_file(f[2], f[3])
    contains(result, f[4], "no formateó como se esperaba")
  end)
end

-- ═══════════════════════════════════════════════════════════════════════════
section("Linters (nvim-lint)")

--- Corre los linters del buffer y espera el diagnóstico `code` (o uno que diga `word`). Si no llega,
--- el fallo trae el error de try_lint, lo que imprime el linter solo y los avisos (en CI no hay más)
local function lint_check(buf, cmd, code, word)
  local ft = vim.bo[buf].filetype
  local by_ft = require("lint").linters_by_ft[ft]
  ok(
    vim.tbl_contains(by_ft or {}, cmd),
    ("nvim-lint no tiene %s para %s (tiene %s)"):format(cmd, ft, vim.inspect(by_ft))
  )
  local okl, err = pcall(require("lint").try_lint)
  if diag(buf, code, 30000) or diag(buf, word, 5000) then
    return
  end
  local r = run({ cmd, vim.api.nvim_buf_get_name(buf) })
  local warns = {}
  for _, n in ipairs(vim.list_slice(notes, math.max(1, #notes - 10))) do
    if n.level >= vim.log.levels.WARN then
      warns[#warns + 1] = n.msg
    end
  end
  error(
    ("%s no reportó · try_lint: %s · %s · código %s: %s · avisos: %s"):format(
      cmd,
      okl and "ok" or tostring(err),
      vim.fn.exepath(cmd),
      tostring(r.code),
      ((r.stdout or "") .. (r.stderr or "")):gsub("%s+", " "):sub(1, 300),
      table.concat(warns, " | ")
    ),
    0
  )
end

test("Dockerfile · hadolint marca imagen sin tag", function()
  need_profile("devops")
  load("nvim-lint")
  lint_check(open(write("lint/Dockerfile", "FROM ubuntu\nRUN apt-get install -y curl\n")), "hadolint", "DL3006", "tag")
end)

test("Markdown · markdownlint marca encabezado sin espacio", function()
  load("nvim-lint")
  lint_check(open(write("lint/notas.md", "#Titulo\n\nTexto\n")), "markdownlint-cli2", "MD018", "space")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Data science: Jupyter, notebooks, CSV")

local ds_python =
  vim.fs.joinpath(neon.paths.data, "ds", is_win and "Scripts" or "bin", is_win and "python.exe" or "python")
--- Smart App Control puede bloquear un python.exe sin firma: esas pruebas se omiten con el motivo
local function need_python(...)
  for _, py in ipairs({ ... }) do
    if sac_blocked(py) then
      skip("Windows (Smart App Control) bloquea " .. py .. ": neon fix python lo rehace")
    end
  end
end

test("kernel neon-ds registrado", function()
  need_profile("data")
  need_python(neon.paths.python)
  local res = run({
    neon.paths.python,
    "-c",
    "from jupyter_client.kernelspec import KernelSpecManager as K; print(sorted(K().find_kernel_specs()))",
  })
  contains(res.stdout, "neon-ds", "kernelspecs: " .. res.stdout .. res.stderr)
end)

test("kernel neon-ds ejecuta pandas de verdad", function()
  need_profile("data")
  need_python(neon.paths.python, ds_python)
  local code = [[
from jupyter_client.manager import start_new_kernel
km, kc = start_new_kernel(kernel_name="neon-ds", startup_timeout=120)
mid = kc.execute("import pandas as pd, numpy as np; print(pd.DataFrame({'a': [1, 2, 39]}).a.sum() + int(np.zeros(1)[0]))")
out = ""
while True:
    m = kc.get_iopub_msg(timeout=120)
    if m["parent_header"].get("msg_id") != mid:
        continue
    if m["msg_type"] == "stream":
        out += m["content"]["text"]
    if m["msg_type"] == "error":
        out += "ERR:" + m["content"]["evalue"]
    if m["msg_type"] == "status" and m["content"]["execution_state"] == "idle":
        break
print("OUT=" + out.strip())
kc.stop_channels()
km.shutdown_kernel(now=True)
]]
  local res = run({ neon.paths.python, "-c", code })
  contains(res.stdout, "OUT=42", "salida del kernel: " .. res.stdout .. res.stderr)
end)

test("molten: MoltenInit + ejecutar celda en Neovim", function()
  need_profile("data")
  need_python(neon.paths.python, ds_python)
  load("molten-nvim")
  ok(vim.fn.exists(":MoltenInit") == 2, "molten no registró sus comandos (UpdateRemotePlugins)")
  local buf = open(write("nb/celda.py", "x = 20 + 22\nprint(x)\n"))
  vim.cmd("MoltenInit neon-ds")
  ok(
    wait(90000, function()
      local okk, ks = pcall(vim.fn.MoltenRunningKernels, true)
      return okk and type(ks) == "table" and #ks > 0
    end),
    "el kernel no arrancó"
  )
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  -- lo mismo que \c justo después de \mi: la celda espera a que el kernel esté listo
  require("neon.notebook").run_cell()
  local save = vim.fs.joinpath(tmp, "nb", "salida.json")
  local found = vim.wait(90000, function()
    pcall(vim.cmd, "MoltenSave " .. vim.fn.fnameescape(save))
    local f = io.open(save, "r")
    if not f then
      return false
    end
    local data = f:read("*a")
    f:close()
    return data:find("42", 1, true) ~= nil
  end, 1000)
  ok(found, "la celda no devolvió 42")
  pcall(vim.cmd, "MoltenDeinit")
  vim.api.nvim_buf_delete(buf, { force = true })
end)

test("jupytext: .ipynb se edita como script # %% y se guarda", function()
  need_profile("data")
  need_python(neon.paths.python)
  local nbjson = vim.json.encode({
    nbformat = 4,
    nbformat_minor = 5,
    metadata = { kernelspec = { name = "python3", display_name = "Python 3", language = "python" } },
    cells = {
      { cell_type = "markdown", metadata = vim.empty_dict(), source = { "# Análisis" } },
      {
        cell_type = "code",
        metadata = vim.empty_dict(),
        execution_count = vim.NIL,
        outputs = {},
        source = { "print(42)" },
      },
    },
  })
  local path = vim.fs.joinpath(tmp, "nb", "demo.ipynb")
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile({ nbjson }, path)
  local buf = open(path)
  wait(5000, function()
    return text(buf):find("# %%", 1, true) ~= nil
  end)
  local t = text(buf)
  contains(t, "# %%")
  contains(t, "print(42)")
  eq(vim.bo[buf].filetype, "python")
  local l = lines(buf)
  for i, line in ipairs(l) do
    if line == "print(42)" then
      vim.api.nvim_buf_set_lines(buf, i - 1, i, false, { "print(43)" })
    end
  end
  vim.cmd("silent write")
  local saved = table.concat(vim.fn.readfile(path), "\n")
  contains(saved, "print(43)", "el .ipynb no se actualizó")
  local decoded = vim.json.decode(saved)
  eq(decoded.nbformat, 4, "el archivo dejó de ser un notebook")
end)

test("csvview muestra CSV como tabla", function()
  need_profile("data")
  local buf = open(write("data/ventas.csv", "producto,unidades,precio\nteclado,3,25.5\nmouse,10,9.9\n"))
  load("csvview.nvim")
  wait(3000, function()
    return require("csvview").is_enabled(buf)
  end)
  ok(require("csvview").is_enabled(buf), "csvview no se activó")
end)

test("iron: la consola usa IPython de neon-ds", function()
  need_profile("data")
  open(write("nb/repl.py", "x = 1\n"))
  load("iron.nvim")
  local cmd = require("iron.config").repl_definition.python.command
  ok(table.concat(cmd, " "):lower():find("ipython"), "REPL de python = " .. vim.inspect(cmd))
end)

test("paneles de Spyder en un kernel real: variables, tabla CSV y gráficos", function()
  need_profile("data")
  ok(vim.fn.executable(ds_python) == 1, "falta el venv neon-ds")
  ok(vim.fn.executable(neon.paths.python) == 1, "falta el venv de Neovim (jupyter_client)")
  need_python(neon.paths.python, ds_python)
  local plots = vim.fs.joinpath(tmp, "spyder", "plots")
  local csv = vim.fs.joinpath(tmp, "spyder", "df.csv")
  local script = write(
    "spyder/run.py",
    ([==[
import os
from jupyter_client.manager import start_new_kernel
os.environ["NEON_PLOTS_DIR"] = r"%s"
os.environ["PYTHONSTARTUP"] = r"%s"
km, kc = start_new_kernel(kernel_name="neon-ds")
def run(code):
    mid = kc.execute(code)
    out = []
    while True:
        msg = kc.get_iopub_msg(timeout=60)
        if msg["parent_header"].get("msg_id") != mid:
            continue
        t, c = msg["msg_type"], msg["content"]
        if t == "stream":
            out.append(c["text"])
        elif t == "error":
            out.append("ERROR " + c["ename"])
        elif t == "status" and c["execution_state"] == "idle":
            return "".join(out)
try:
    run("import pandas as pd\nimport matplotlib.pyplot as plt\ndf = pd.DataFrame({'a': [1, 2]})")
    print(run("_neon.variables()"))
    print(run("_neon.export(df, r'%s')"))
    print(run("plt.plot([1, 2, 3]); plt.show()"))
finally:
    kc.stop_channels()
    km.shutdown_kernel(now=True)
]==]):format(plots, vim.fs.joinpath(require("neon.web").root(), "config", "jupyter", "neon_spyder.py"), csv)
  )
  local res = run({ neon.paths.python, script }, { env = { PYTHONIOENCODING = "utf-8" } })
  local out = (res.stdout or "") .. (res.stderr or "")
  contains(out, "DataFrame", "el explorador no listó df")
  ok(vim.uv.fs_stat(csv), "no exportó el CSV: " .. out)
  local pngs = vim.fn.glob(vim.fs.joinpath(plots, "*.png"), true, true)
  eq(#pngs, 1, "gráficos guardados: " .. out)
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Backend: APIs, bases de datos, debug, tests")

test("Hurl: request real contra servidor local", function()
  need_profile("backend")
  need("hurl")
  need("node") -- python -m http.server no alcanzaba a arrancar en 30 s en el runner de macOS
  local port = 18000 + math.random(1, 999)
  local listening, server_err = false, ""
  local server = vim.system({
    "node",
    "-e",
    ("require('http').createServer((q, r) => r.end('hola neon')).listen(%d, '127.0.0.1', () => console.log('listo'))"):format(
      port
    ),
  }, {
    stdout = function(_, data)
      listening = listening or (data or ""):find("listo", 1, true) ~= nil
    end,
    stderr = function(_, data)
      server_err = server_err .. (data or "")
    end,
  })
  local okk, res = pcall(function()
    local up = wait(30000, function()
      return listening
    end)
    ok(up, "el servidor de prueba (node) no arrancó: " .. server_err)
    local hurl = write(
      "api/test.hurl",
      ('GET http://127.0.0.1:%d/index.html\nHTTP 200\n[Asserts]\nbody contains "neon"\n'):format(port)
    )
    return run({ "hurl", "--test", hurl })
  end)
  server:kill(9)
  ok(okk, tostring(res))
  eq(res.code, 0, "hurl falló: " .. (res.stdout or "") .. (res.stderr or ""))
end)

test("hurl.nvim: comandos disponibles en .hurl", function()
  need_profile("backend")
  need("hurl")
  open(write("api/demo.hurl", "GET http://127.0.0.1:1/\nHTTP 200\n"))
  wait(2000, function()
    return vim.fn.exists(":HurlRunnerAt") == 2
  end)
  eq(vim.fn.exists(":HurlRunnerAt"), 2)
  eq(vim.bo.filetype, "hurl")
end)

test("vim-dadbod: consulta real a SQLite", function()
  need_profile("backend")
  need("sqlite3")
  load("vim-dadbod")
  local db = vim.fs.joinpath(tmp, "demo.sqlite"):gsub("\\", "/")
  local res = run({ "sqlite3", db, "create table t(a int); insert into t values (40), (2);" })
  eq(res.code, 0, res.stderr)
  vim.cmd("DB sqlite:" .. db .. " select sum(a) as total from t;")
  local found = wait(15000, function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) and text(b):find("42", 1, true) and text(b):find("total", 1, true) then
        return true
      end
    end
    return false
  end)
  ok(found, "no apareció el resultado 42")
end)

test("DAP: adaptadores de Python y codelldb", function()
  need_profile("backend")
  load("nvim-dap", "nvim-dap-python")
  ok(require("dap").adapters.python, "falta adaptador python (debugpy)")
  local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
  ok(
    vim.fn.filereadable(vim.fs.joinpath(mason_bin, "codelldb" .. (is_win and ".cmd" or ""))) == 1,
    "codelldb no está en Mason"
  )
end)

test("Mason: todos los paquetes requeridos instalados", function()
  load("mason.nvim")
  local mr = require("mason-registry")
  local missing = {}
  for _, name in ipairs(LazyVim.opts("mason.nvim").ensure_installed or {}) do
    local okk, p = pcall(mr.get_package, name)
    if not okk or not p:is_installed() then
      missing[#missing + 1] = name
    end
  end
  eq(missing, {}, "paquetes de Mason faltantes")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("IA y agentes")

test("CLIs de agentes instaladas", function()
  need_profile("ai")
  local missing = {}
  for _, bin in ipairs({ "claude", "codex", "gemini", "opencode", "herdr" }) do
    if not has(bin) then
      missing[#missing + 1] = bin
    end
  end
  eq(missing, {}, "agentes faltantes")
end)

test("claudecode: servidor IDE activo para /ide", function()
  if not neon.has_ai("claudecode") then
    skip("claudecode desactivado")
  end
  load("claudecode.nvim")
  local dir = vim.fs.joinpath(vim.env.CLAUDE_CONFIG_DIR or vim.fs.joinpath(vim.uv.os_homedir(), ".claude"), "ide")
  local pid = vim.fn.getpid()
  local found = wait(15000, function()
    if vim.fn.isdirectory(dir) == 0 then
      return false
    end
    for name in vim.fs.dir(dir) do
      if name:match("%.lock$") then
        local f = io.open(vim.fs.joinpath(dir, name), "r")
        local data = f and f:read("*a") or ""
        if f then
          f:close()
        end
        local okk, j = pcall(vim.json.decode, data)
        if okk and type(j) == "table" and tonumber(j.pid) == pid then
          return true
        end
      end
    end
    return false
  end)
  ok(found, "no encontré el lock file de este Neovim en " .. dir)
end)

test("sidekick: conoce las CLIs instaladas", function()
  if not neon.has_ai("sidekick") then
    skip("sidekick desactivado")
  end
  load("sidekick.nvim")
  local tools = require("sidekick.config").cli.tools or {}
  for _, name in ipairs({ "claude", "codex", "gemini", "opencode" }) do
    ok(tools[name], "sidekick no tiene la herramienta " .. name)
  end
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("UI")

test("dashboard con el logo NEON VIM", function()
  load("snacks.nvim")
  Snacks.dashboard.open()
  local found = wait(5000, function()
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].filetype == "snacks_dashboard" and text(b):find("U L T I M A T E", 1, true) then
        return true
      end
    end
    return false
  end)
  ok(found, "no se dibujó el dashboard con el logo")
end)

test("statusline, tabs e incline cargan sin errores", function()
  local before = #error_notes
  load("lualine.nvim", "bufferline.nvim", "incline.nvim", "noice.nvim", "which-key.nvim")
  open(app)
  wait(500)
  eq(#error_notes, before, "errores: " .. table.concat(error_notes, " | "))
end)

test("snacks picker abre y cierra (;f)", function()
  vim.cmd("cd " .. vim.fn.fnameescape(proj))
  local picker = Snacks.picker.files()
  wait(1500)
  ok(picker, "no abrió el picker")
  picker:close()
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("IDE: navegador acoplado, teléfono y teclas de VS Code")

---@return any data, vim.SystemCompleted res
local function node_json(script, args, opts)
  local res = run(vim.list_extend({ "node", require("neon.web").script(script) }, args), opts)
  local okk, data = pcall(vim.json.decode, res.stdout or "", { luanil = { object = true, array = true } })
  return okk and data or nil, res
end

test("neon.web encuentra lib/ del repo (config enlazada)", function()
  local web = require("neon.web")
  ok(vim.uv.fs_stat(web.script("neon-web.mjs")), "no existe " .. web.script("neon-web.mjs"))
  ok(vim.uv.fs_stat(web.script("neon-mobile.mjs")), "no existe " .. web.script("neon-mobile.mjs"))
  ok(vim.uv.fs_stat(web.script("neon-dock.mjs")), "no existe " .. web.script("neon-dock.mjs"))
end)

test("atajos: navegador, teléfono y teclas de VS Code", function()
  local keys = { "<leader>Wo", "<leader>Wb", "<leader>WB", "<leader>Wd", "<leader>Ws", "<leader>Wp", "<leader>Wt" }
  vim.list_extend(keys, { "<leader>Wx", "<leader>Me", "<leader>Mm", "<leader>Mr", "<leader>Ml", "<leader>Ms" })
  vim.list_extend(keys, { "<leader>Mx", "<C-p>", "<F2>", "<F12>", "<S-F12>", "<C-LeftMouse>", "<F5>", "<F9>" })
  vim.list_extend(keys, { "<F10>", "<F11>", "<S-F11>", "<S-F5>", "<C-F5>", "<leader>cs", "<leader>gxl" })
  for _, lhs in ipairs(keys) do
    ok(vim.fn.maparg(lhs, "n") ~= "", "falta el atajo " .. lhs)
  end
end)

test("neon web: navegadores en JSON y URL / puerto / búsqueda", function()
  need("node")
  local list, res = node_json("neon-web.mjs", { "--list", "--json" })
  ok(type(list) == "table", "--list --json no devolvió JSON: " .. (res.stdout or "") .. (res.stderr or ""))
  local plan = node_json("neon-web.mjs", { "5173", "--dry-run", "--json" })
  eq(plan and plan.url, "http://localhost:5173", "puerto → localhost")
  plan = node_json("neon-web.mjs", { "localhost:3000/api", "--dry-run", "--json" })
  eq(plan and plan.url, "http://localhost:3000/api")
  plan = node_json("neon-web.mjs", { "react.dev", "--dry-run", "--json" })
  eq(plan and plan.url, "https://react.dev")
  plan = node_json("neon-web.mjs", { "como", "usar", "useEffect", "--dry-run", "--json" })
  ok(plan and plan.url:find("duckduckgo.com/?q=como%20usar%20useEffect", 1, true), "búsqueda: " .. vim.inspect(plan))
  local _, bad = node_json("neon-web.mjs", { "x", "--browser", "navegador-que-no-existe", "--dry-run" })
  ok(
    bad.code ~= 0 and (bad.stderr or ""):find("desconocido", 1, true),
    "un navegador inválido debería fallar con mensaje"
  )
end)

test("neon web: encuentra un dev server real con su <title>", function()
  need("node")
  local py = neon.paths.python
  if vim.fn.executable(py) == 0 or sac_blocked(py) then
    py = vim.fn.exepath(is_win and "python" or "python3") -- cualquier Python sirve para el servidor
  end
  if py == "" then
    skip("sin un python que pueda correr")
  end
  write("devsrv/index.html", "<html><head><title>Neon Dev Server</title></head><body>ok</body></html>")
  local server = vim.system({
    py,
    "-m",
    "http.server",
    "5174",
    "--bind",
    "127.0.0.1",
    "--directory",
    vim.fs.joinpath(tmp, "devsrv"),
  })
  local found, list
  local okk, err = pcall(function()
    -- hasta 30 s: el primer arranque de un python nuevo en macOS pasa por la verificación del sistema
    for _ = 1, 30 do
      wait(1000)
      list = node_json("neon-web.mjs", { "--servers", "--json" }) or {}
      found = vim.iter(list):find(function(s)
        return s.port == 5174
      end)
      if found then
        break
      end
    end
  end)
  server:kill(9)
  if not found then
    local res = server:wait(5000)
    err = ("servidor: código %s · %s · --servers: %s"):format(
      tostring(res.code),
      vim.trim((res.stderr or "") .. (res.stdout or "")):sub(1, 400),
      vim.inspect(list):sub(1, 200)
    )
    okk = false
  end
  ok(okk, tostring(err))
  ok(found, "no detectó el servidor en :5174")
  eq(found.title, "Neon Dev Server", "no leyó el <title>")
end)

test("markdown-preview y live-preview abren en el navegador de Neon", function()
  eq(vim.g.mkdp_browserfunc, "NeonOpenBrowser")
  eq(vim.fn.exists("*NeonOpenBrowser"), 1)
  load("live-preview.nvim")
  local web = require("neon.web")
  local real, opened = web.open, nil
  web.open = function(url)
    opened = url
  end
  local okk, err = pcall(require("livepreview.utils").open_browser, "http://127.0.0.1:5500/x.html", "default")
  web.open = real
  ok(okk, tostring(err))
  eq(opened, "http://127.0.0.1:5500/x.html", "live-preview no usó el navegador de Neon")
end)

test("neon phone: dispositivos en JSON y detección de proyectos móviles", function()
  need("node")
  local list, res = node_json("neon-mobile.mjs", { "list", "--json" })
  ok(type(list) == "table", "list --json no devolvió JSON: " .. (res.stdout or "") .. (res.stderr or ""))
  local cases = {
    xtool = { "xtool.yml", "version: 1\nbundleID: com.example.Hello\n" }, -- iOS sin Xcode
    flutter = { "pubspec.yaml", "name: demo\n" },
    expo = { "package.json", '{"dependencies":{"expo":"~52.0.0","react-native":"0.76.0"}}' },
    ["react-native"] = { "package.json", '{"dependencies":{"react-native":"0.76.0"}}' },
    capacitor = { "package.json", '{"dependencies":{"@capacitor/core":"6.0.0"}}' },
  }
  for kind, f in pairs(cases) do
    write("mob/" .. kind .. "/" .. f[1], f[2])
    local plan = node_json(
      "neon-mobile.mjs",
      { "run", "--dry-run", "--json" },
      { cwd = vim.fs.joinpath(tmp, "mob", kind) }
    )
    eq(plan and plan.type, kind, "proyecto " .. kind)
  end
end)

test("breadcrumbs (dropbar) arriba de la ventana", function()
  if neon.settings.ui.breadcrumbs == false then
    skip("breadcrumbs desactivados en settings.json")
  end
  open(app)
  ok(
    wait(8000, function()
      return (vim.wo.winbar or ""):find("dropbar", 1, true) ~= nil
    end),
    "winbar sin dropbar: " .. tostring(vim.wo.winbar)
  )
end)

test("outline de símbolos y code lens", function()
  load("outline.nvim")
  eq(vim.fn.exists(":Outline"), 2, "falta :Outline")
  if vim.fn.has("nvim-0.12") == 1 then
    ok(vim.lsp.codelens.is_enabled(), "code lens apagado (vim.lsp.codelens.enable)")
  else
    eq(LazyVim.opts("nvim-lspconfig").codelens.enabled, true, "code lens apagado")
  end
end)

test("conflicto de merge real: se marca y se resuelve como en VS Code", function()
  need("git")
  local repo = vim.fs.joinpath(tmp, "conflict")
  vim.fn.mkdir(repo, "p")
  local function git(...)
    return run(
      vim.list_extend({ "git", "-C", repo, "-c", "commit.gpgsign=false", "-c", "core.autocrlf=false" }, { ... })
    )
  end
  git("init", "-q", "-b", "main")
  git("config", "user.email", "test@neon.local")
  git("config", "user.name", "neon-test")
  write("conflict/a.txt", "base\n")
  git("add", ".")
  git("commit", "-qm", "base")
  git("checkout", "-qb", "rama")
  write("conflict/a.txt", "de la rama\n")
  git("commit", "-qam", "rama")
  git("checkout", "-q", "main")
  write("conflict/a.txt", "de main\n")
  git("commit", "-qam", "main")
  local merge = git("merge", "rama")
  ok(merge.code ~= 0, "el merge debía chocar: " .. (merge.stdout or ""))
  -- abierto como lo abren los pickers en Windows (con "/"), que es donde fallaba git-conflict.nvim
  local buf = open(vim.fs.joinpath(repo, "a.txt"))
  eq(vim.b[buf].neon_conflicts, 1, "no marcó el conflicto al abrir")
  ok(#vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, {}) > 0, "sin resaltado del conflicto")
  ok(vim.fn.maparg("<leader>gxt", "n") ~= "", "falta <leader>gxt en el buffer con conflicto")
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  feed("<leader>gxt") -- quedarse con lo entrante (la rama)
  ok(
    text(buf):find("de la rama", 1, true) ~= nil and text(buf):find("<<<<<<<", 1, true) == nil,
    "no resolvió el conflicto: " .. text(buf)
  )
  eq(vim.b[buf].neon_conflicts, 0, "siguen marcados conflictos")
  eq(vim.fn.maparg("<leader>gxt", "n"), "", "los atajos del conflicto deberían desaparecer")
  -- la lista de archivos en conflicto sale de git
  vim.cmd("cd " .. vim.fn.fnameescape(repo))
  require("neon.conflicts").list()
  ok(#vim.fn.getqflist() == 1, "quickfix sin el archivo en conflicto")
  vim.cmd("cclose")
  vim.cmd("cd -")
  vim.api.nvim_buf_delete(buf, { force = true })
end)

test("conflictos: al resolver vuelven los atajos que tapaban (]x de las celdas)", function()
  local conflicts = require("neon.conflicts")
  local buf = scratch("# %%\nx = 1\n<<<<<<< HEAD\na = 1\n=======\na = 2\n>>>>>>> rama\n", "python")
  vim.keymap.set("n", "]x", "<Nop>", { buffer = buf, desc = "celda siguiente (prueba)" })
  eq(#conflicts.refresh(buf), 1)
  eq(vim.fn.maparg("]x", "n", false, true).desc, "Conflicto siguiente")
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  conflicts.choose("ours")
  eq(vim.fn.maparg("]x", "n", false, true).desc, "celda siguiente (prueba)", "no devolvió el ]x anterior")
  ok(not text(buf):find("<<<<<<<", 1, true), "no resolvió: " .. text(buf))
end)

test("menú del clic derecho con acciones del LSP y de Neon", function()
  ok(not vim.tbl_isempty(vim.fn.menu_info("PopUp.Referencias")), "falta PopUp.Referencias")
end)

test("contenedores: puertos publicados, :Compose y proyecto sin compose", function()
  local c = require("neon.containers")
  eq(c.port({ ports = "0.0.0.0:8080->80/tcp, :::8080->80/tcp" }), "8080")
  eq(c.port({ ports = "" }), nil)
  eq(vim.fn.exists(":Compose"), 2, "falta :Compose")
  eq(vim.fn.getcompletion("Compose ", "cmdline")[1] ~= nil, true, ":Compose sin completado")
  local warned
  local real = vim.notify
  vim.notify = function(msg)
    warned = msg
  end
  local okk, err = pcall(c.compose, "up")
  vim.notify = real
  ok(okk, tostring(err))
  contains(warned or "", "compose", "sin aviso de que falta el compose")
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Problemas comunes (neon doctor / neon fix) y modo OPSEC")

test("neon doctor: cada problema común trae cómo arreglarlo", function()
  need("node")
  local data, res = node_json("neon-doctor.mjs", { "doctor", "--json" })
  ok(data and data.checks, "JSON inválido: " .. (res.stderr or ""))
  local ids = vim.tbl_map(function(c)
    return c.id
  end, data.checks)
  for _, id in ipairs({
    "settings",
    "links",
    "nvim",
    "font",
    "treesitter",
    "java",
    "python",
    "privacy",
    "opsec",
    "neovim",
  }) do
    ok(vim.tbl_contains(ids, id), "falta el chequeo " .. id)
  end
  for _, c in ipairs(data.checks) do
    if c.status == "fail" then
      ok(c.fix and c.fix.label, c.id .. " falla sin decir cómo arreglarlo")
    end
  end
end)

test("neon fix repara un settings.json roto y deja respaldo", function()
  need("node")
  local file = write("fix/settings.json", '{\n  // mis perfiles\n  "profiles": { "web": "si", "backed": true, },\n}\n')
  local data, res = node_json(
    "neon-doctor.mjs",
    { "fix", "settings", "--yes", "--json" },
    { env = { NEON_SETTINGS = file } }
  )
  eq(res.code, 0, (res.stderr or "") .. (res.stdout or ""))
  eq(data and data.actions[1].result, "fixed")
  local fixed = vim.json.decode(table.concat(vim.fn.readfile(file), "\n"))
  eq(fixed.profiles.web, true, '"si" → true')
  eq(fixed.profiles.backend, true, '"backed" → "backend"')
  eq(fixed.profiles.backed, nil)
  eq(#vim.fn.glob(file .. ".bak-*", true, true), 1, "sin respaldo .bak")
end)

test("neon fix --dry-run no cambia nada", function()
  need("node")
  local file = write("dry/settings.json", '{ "profiles": { "web": "si", }, }')
  local before = table.concat(vim.fn.readfile(file), "\n")
  local data, res = node_json(
    "neon-doctor.mjs",
    { "fix", "settings", "--dry-run", "--json" },
    { env = { NEON_SETTINGS = file } }
  )
  ok(data and data.dryRun, "sin plan: " .. (res.stderr or ""))
  eq(data.actions[1].result, "planned")
  eq(table.concat(vim.fn.readfile(file), "\n"), before, "--dry-run modificó el archivo")
end)

test(":checkhealth neon y :NeonFix", function()
  need("node")
  eq(vim.fn.exists(":NeonFix"), 2, "falta :NeonFix")
  vim.cmd("checkhealth neon")
  -- el buffer de salud por su filetype (en el CI no siempre queda como el actual) y ya lleno
  local body = ""
  local health = function()
    return vim.tbl_filter(function(b)
      return vim.bo[b].filetype == "checkhealth"
    end, vim.api.nvim_list_bufs())
  end
  wait(90000, function()
    for _, b in ipairs(health()) do
      body = text(b)
      if body:find("Neovim por dentro", 1, true) then
        return true
      end
    end
    return false
  end)
  wait(200) -- LazyVim agrega `q` al buffer de salud con vim.schedule: se borra después
  for _, b in ipairs(health()) do
    pcall(vim.api.nvim_buf_delete, b, { force = true })
  end
  contains(body, "Neon Vim Ultimate: sistema")
  contains(body, "Neovim por dentro")
  ok(not body:find("Failed to run healthcheck", 1, true), body)
end)

test("modo OPSEC: sin IA, sin descargas al abrir y LSP sin ejecutar código del proyecto", function()
  local file =
    write("opsec/settings.json", vim.json.encode({ profiles = neon.settings.profiles, security = { opsec = true } }))
  local probe = write(
    "opsec/probe.lua",
    [==[
local neon = require("neon")
local srv = LazyVim.opts("nvim-lspconfig").servers
io.stdout:write(vim.json.encode({
  offline = neon.offline(),
  ai = neon.has_profile("ai"),
  claude = LazyVim.has("claudecode.nvim"),
  exrc = vim.o.exrc,
  autoformat = vim.g.autoformat,
  mason = #(LazyVim.opts("mason.nvim").ensure_installed or {}),
  ts = #(LazyVim.opts("nvim-treesitter").ensure_installed or {}),
  missing = require("lazy.core.config").options.install.missing,
  eslint = vim.tbl_get(srv, "eslint", "enabled"),
  ata = vim.tbl_get(srv, "vtsls", "settings", "typescript", "disableAutomaticTypeAcquisition"),
}) .. "\n")
vim.cmd("qa!")
]==]
  )
  local res = run(
    { vim.v.progpath, "--headless", "-c", "lua dofile([[" .. probe .. "]])" },
    { stdin = "", env = { NEON_SETTINGS = file } }
  )
  local okk, o = pcall(vim.json.decode, (res.stdout or ""):match("{.*}") or "")
  ok(okk, "el Neovim con OPSEC no respondió: " .. (res.stderr or "") .. (res.stdout or ""))
  eq(o.offline, true)
  eq(o.ai, false, "la IA sigue encendida")
  eq(o.claude, false, "claudecode sigue cargado")
  eq(o.exrc, false, "exrc encendido")
  eq(o.autoformat, false, "formatea al guardar")
  eq(o.mason, 0, "Mason instalaría al abrir")
  eq(o.ts, 0, "Treesitter compilaría al abrir")
  eq(o.missing, false, "lazy.nvim instalaría plugins al abrir")
  if neon.has_profile("web") then
    eq(o.eslint, false, "eslint ejecuta eslint.config.js del proyecto")
    eq(o.ata, true, "vtsls bajaría @types de npm")
  end
end)

-- ═══════════════════════════════════════════════════════════════════════════
section("Salud general")

test("sin notificaciones de ERROR durante toda la suite", function()
  local relevant = vim.tbl_filter(function(m)
    return not m:find("neon%-test") and not m:find("No information available")
  end, error_notes)
  eq(relevant, {}, "notificaciones de error")
end)

-- ── Reporte ────────────────────────────────────────────────────────────────
watchdog:stop()
out(("\nResultado: %d ✔  ·  %d ✘  ·  %d omitidos"):format(stats.pass, stats.fail, stats.skip))
if #failures > 0 then
  out("Fallaron: " .. table.concat(failures, " · "))
end
vim.fn.mkdir(vim.fs.dirname(report_path), "p")
vim.fn.writefile(report, report_path)
-- Apagado ordenado (shutdown/exit) antes de forzar: en Windows varios servidores corren
-- detrás de un lanzador (python → java en jdtls) y matarlo deja el proceso real huérfano
for _, c in ipairs(vim.lsp.get_clients()) do
  pcall(c.stop, c)
end
vim.wait(10000, function()
  return #vim.lsp.get_clients() == 0
end, 100)
for _, c in ipairs(vim.lsp.get_clients()) do
  pcall(c.stop, c, true)
end
vim.wait(2000, function()
  return #vim.lsp.get_clients() == 0
end, 100)
-- Salida directa, sin el apagado de Neovim: en Windows ese apagado puede colgarse para siempre con
-- lo que los plugins dejan abierto sobre los repos de prueba (pasó con el merge real + :checkhealth).
-- Los servidores ya se pararon arriba; la carpeta temporal la borra la suite, no Neovim.
vim.fn.delete(tmp, "rf")
io.stdout:flush()
os.exit(stats.fail > 0 and 1 or 0)
