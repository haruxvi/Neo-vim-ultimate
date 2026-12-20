-- Neon Vim Ultimate · bootstrap headless de Neovim
-- Uso (lo llaman los instaladores y `neon sync`):
--   nvim --headless -c "lua dofile([[<repo>/scripts/nvim-bootstrap.lua]])"
-- Sin UI: sincroniza plugins, instala herramientas de Mason + servidores LSP de los extras
-- activos, compila parsers de Treesitter y registra los remote plugins (molten).
-- LazyVim ya autoinstala Mason/Treesitter al cargar esos plugins: aquí esperamos a que termine
-- y solo reintentamos lo que falte (en serie), para no competir por los mismos archivos.
local is_win = vim.fn.has("win32") == 1
local timeout_ms = (tonumber(vim.env.NEON_BOOTSTRAP_TIMEOUT_MIN or "") or 45) * 60 * 1000

local function log(msg)
  io.stdout:write("[neon] " .. msg .. "\n")
  io.stdout:flush()
end

local ok_lazy, lazy = pcall(require, "lazy")
if not ok_lazy or not _G.LazyVim then
  log("lazy.nvim/LazyVim no están cargados; ¿se enlazó bien la config de Neovim?")
  vim.cmd("cq")
  return
end

--- Restos de una instalación de Mason interrumpida (staging, lockfile, enlaces en bin/share/opt)
local function mason_cleanup(name, pkg)
  local root = vim.fs.joinpath(vim.fn.stdpath("data"), "mason")
  for _, p in ipairs({ vim.fs.joinpath(root, "staging", name), vim.fs.joinpath(root, "staging", name .. ".lock") }) do
    if vim.uv.fs_stat(p) then
      vim.fn.delete(p, "rf")
    end
  end
  -- destinos declarados por el paquete (p. ej. codelldb enlaza opt/lldb/)
  local spec = pkg and pkg.spec or {}
  for _, kind in ipairs({ "bin", "share", "opt" }) do
    if type(spec[kind]) == "table" then
      for dest in pairs(spec[kind]) do
        local base = vim.fs.joinpath(root, kind, (tostring(dest):gsub("/$", "")))
        local candidates = kind == "bin" and { base, base .. ".cmd", base .. ".exe", base .. ".ps1" } or { base }
        for _, candidate in ipairs(candidates) do
          if vim.uv.fs_lstat(candidate) then
            vim.fn.delete(candidate, "rf")
          end
        end
      end
    end
  end
  local bin = vim.fs.joinpath(root, "bin")
  if not vim.uv.fs_stat(bin) then
    return
  end
  local needle = "packages[/\\]" .. vim.pesc(name) .. "[/\\]"
  for entry in vim.fs.dir(bin) do
    local path = vim.fs.joinpath(bin, entry)
    local content = vim.uv.fs_readlink(path)
    if not content then
      local f = io.open(path, "r")
      content = f and f:read(4096) or ""
      if f then
        f:close()
      end
    end
    if content:find(needle) then
      vim.fn.delete(path)
    end
  end
end

--- Locks y descargas huérfanas de tree-sitter (si se cortó una compilación)
local function treesitter_cleanup(langs)
  local home = vim.uv.os_homedir() or ""
  local lock_dirs = is_win and { vim.fs.joinpath(vim.env.LOCALAPPDATA or "", "tree-sitter", "lock") }
    or {
      vim.fs.joinpath(vim.env.XDG_CACHE_HOME or vim.fs.joinpath(home, ".cache"), "tree-sitter", "lock"),
      vim.fs.joinpath(home, "Library", "Caches", "tree-sitter", "lock"),
    }
  for _, dir in ipairs(lock_dirs) do
    if vim.uv.fs_stat(dir) then
      for entry in vim.fs.dir(dir) do
        for _, lang in ipairs(langs) do
          if entry:find("^" .. vim.pesc(lang) .. "%-.*%.lock$") then
            vim.fn.delete(vim.fs.joinpath(dir, entry))
          end
        end
      end
    end
  end
  for _, lang in ipairs(langs) do
    vim.fn.delete(vim.fs.joinpath(vim.fn.stdpath("cache"), "tree-sitter-" .. lang), "rf")
    vim.fn.delete(vim.fs.joinpath(vim.fn.stdpath("cache"), "tree-sitter-" .. lang .. "-tmp"), "rf")
  end
end

--- Espera hasta que `done()` sea true durante `stable_ms` seguidos (o se agote el tiempo)
local function wait_stable(done, stable_ms, label)
  local since, last_log = nil, vim.uv.now()
  vim.wait(timeout_ms, function()
    local now = vim.uv.now()
    if now - last_log > 30000 then
      last_log = now
      log(label .. ": trabajando...")
    end
    if done() then
      since = since or now
      return now - since >= stable_ms
    end
    since = nil
    return false
  end, 1000)
end

-- Lo que falló, para `neon doctor` y `neon fix` (se escribe al final)
local status = { date = os.date("%Y-%m-%d %H:%M"), mason_failed = {}, treesitter_missing = {} }

-- 0) Plugins: instalar/actualizar/limpiar sin salir de Neovim. `neon fix` usa el modo "repair":
--    instala lo que falte sin actualizar nada (una reparación no debe cambiar versiones)
local repair = vim.env.NEON_BOOTSTRAP_MODE == "repair"
log(repair and "Plugins: instalando los que falten (sin actualizar)..." or "Plugins: sincronizando (lazy.nvim)...")
pcall(repair and lazy.install or lazy.sync, { wait = true, show = false })
log("Plugins: listo")

-- Mason bin primero en el PATH (tree-sitter-cli, etc.)
local mason_bin = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "bin")
vim.env.PATH = mason_bin .. (is_win and ";" or ":") .. vim.env.PATH

-- 1) Mason + LSP: dejar que LazyVim instale, luego reintentar lo que falte
pcall(lazy.load, { plugins = { "mason.nvim", "mason-lspconfig.nvim", "nvim-lspconfig" } })
local ok_mr, mr = pcall(require, "mason-registry")
if not ok_mr then
  log("mason.nvim no disponible; omito LSPs")
else
  local wanted = {}
  for _, name in ipairs(LazyVim.opts("mason.nvim").ensure_installed or {}) do
    wanted[name] = true
  end
  local ok_map, map = pcall(function()
    return require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package
  end)
  if not ok_map then
    ok_map, map = pcall(function()
      return require("mason-lspconfig").get_mappings().lspconfig_to_package
    end)
  end
  map = (ok_map and type(map) == "table") and map or {}
  for server, sopts in pairs(LazyVim.opts("nvim-lspconfig").servers or {}) do
    if server ~= "*" and type(sopts) == "table" and sopts.enabled ~= false and sopts.mason ~= false and map[server] then
      wanted[map[server]] = true
    end
  end
  local names = vim.tbl_keys(wanted)
  table.sort(names)
  log(("Mason: %d paquetes requeridos"):format(#names))

  local refreshed = false
  mr.refresh(function()
    refreshed = true
  end)
  local function pkg(name)
    local ok, p = pcall(mr.get_package, name)
    return ok and p or nil
  end
  local function busy()
    for _, name in ipairs(names) do
      local p = pkg(name)
      if p and p:is_installing() then
        return true
      end
    end
    return false
  end

  -- a) instalaciones que dispara LazyVim al cargar
  vim.wait(8000, function()
    return false
  end, 500)
  wait_stable(function()
    return refreshed and not busy()
  end, 5000, "Mason")

  -- b) reintento en serie de lo que falte, dos veces: las descargas grandes (jdtls, omnisharp)
  --    a veces se cortan en la primera
  -- shortcut: URLs muertas del registro de Mason (2026-12): jdtls apunta a un snapshot que Eclipse borró
  -- y omnisharp v2.0.0 renombró sus archivos. Quitar cuando el registro los corrija.
  local JDTLS_DEAD = "snapshots/jdt%-language%-server%-.-%-202610191322%.tar%.gz"
  local JDTLS_OK = "milestones/1.64.0/jdt-language-server-1.64.0-202612071418.tar.gz"
  local FALLBACK = { omnisharp = "v1.39.15" } -- versión del segundo intento
  local failed = {}
  local function install(name, p, version)
    log("Mason: instalando " .. name .. (version and " " .. version or ""))
    mason_cleanup(name, p)
    for _, d in ipairs(name == "jdtls" and vim.tbl_get(p, "spec", "source", "download") or {}) do
      local url = d.files and d.files["jdtls.tar.gz"]
      if url then
        d.files["jdtls.tar.gz"] = url:gsub(JDTLS_DEAD, JDTLS_OK)
      end
    end
    local reason
    pcall(function()
      p:install({ version = version }, function(success, err)
        reason = not success and tostring(err) or nil
      end)
    end)
    wait_stable(function()
      return not p:is_installing()
    end, 1000, "Mason " .. name)
    if reason then
      -- el final del error es lo que dice la causa (cargo, R, wget…)
      log(("Mason: %s falló: …%s"):format(name, reason:gsub("%s+", " "):sub(-400)))
    end
    return p:is_installed()
  end
  for _, name in ipairs(names) do
    local p = pkg(name)
    if not p then
      failed[#failed + 1] = name .. " (no está en el registro)"
    elseif not p:is_installed() and not install(name, p) and not install(name, p, FALLBACK[name]) then
      failed[#failed + 1] = name
    end
  end
  status.mason_failed = failed
  if #failed > 0 then
    log("Mason: no se pudieron instalar (revisa :Mason y :MasonLog): " .. table.concat(failed, ", "))
  else
    log("Mason: todo instalado ✔")
  end
end

-- 2) Treesitter (main): requiere tree-sitter CLI + compilador C
pcall(lazy.load, { plugins = { "nvim-treesitter" } })
local ok_ts, ts = pcall(require, "nvim-treesitter")
if ok_ts and type(ts.install) == "function" and type(ts.get_installed) == "function" then
  if vim.fn.executable("tree-sitter") == 0 then
    log("Treesitter: falta el CLI `tree-sitter` (Mason: tree-sitter-cli). Omito parsers.")
    status.treesitter_missing = { "todos (falta el CLI tree-sitter)" }
  else
    local wanted, seen = {}, {}
    for _, lang in ipairs(LazyVim.opts("nvim-treesitter").ensure_installed or {}) do
      if not seen[lang] then
        seen[lang] = true
        wanted[#wanted + 1] = lang
      end
    end
    local function missing()
      local have = {}
      -- solo parsers: get_installed() cuenta también las queries, que se copian antes de compilar
      for _, lang in ipairs(ts.get_installed("parsers") or {}) do
        have[lang] = true
      end
      return vim.tbl_filter(function(lang)
        return not have[lang]
      end, wanted)
    end
    -- a) LazyVim compila los faltantes al cargar, en segundo plano. Esperar a que no queden
    --    procesos hijos (curl/tar/tree-sitter/compilador) durante 10 s: así no competimos
    --    con esa compilación por el mismo directorio temporal.
    local function children_busy()
      local ok, kids = pcall(vim.api.nvim_get_proc_children, vim.fn.getpid())
      return ok and #kids > 0
    end
    local function install(langs)
      treesitter_cleanup(langs)
      local ok_task, task = pcall(ts.install, langs, { summary = true, force = true })
      if ok_task and task and task.wait then
        pcall(task.wait, task, timeout_ms)
      end
      -- wait() puede volver antes de que terminen las compilaciones (pasó en macOS con Neovim 0.13)
      wait_stable(function()
        return not children_busy()
      end, 5000, "Treesitter")
    end
    vim.wait(5000, function()
      return false
    end, 500)
    wait_stable(function()
      return #missing() == 0 or not children_busy()
    end, 10000, "Treesitter")
    -- b) reintento de los que fallaron
    local rest = missing()
    if #rest > 0 then
      log("Treesitter: reintentando " .. table.concat(rest, ", "))
      install(rest)
      rest = missing()
    end
    -- c) instalados no siempre significa cargables: un binario a medio escribir o bloqueado
    --    por Smart App Control (Windows) falla al cargarse. Se recompilan una vez.
    local reasons = {}
    local parser_dir = require("nvim-treesitter.config").get_install_dir("parser")
    local function broken()
      local bad = {}
      for _, lang in ipairs(wanted) do
        if not vim.tbl_contains(rest, lang) then
          -- por ruta y no por el rtp: si site/ no existía al arrancar, esta sesión de Neovim no busca ahí
          local path = vim.fs.joinpath(parser_dir, lang .. ".so")
          local ok_add, res, err = pcall(vim.treesitter.language.add, lang, { path = path })
          if not ok_add or not res then
            bad[#bad + 1] = lang
            reasons[lang] = tostring(err or res)
          end
        end
      end
      return bad
    end
    local bad = broken()
    if #bad > 0 then
      log(("Treesitter: no cargan, recompilando %s (%s: %s)"):format(table.concat(bad, ", "), bad[1], reasons[bad[1]]))
      install(bad)
      bad = broken()
    end
    for _, lang in ipairs(bad) do
      if (reasons[lang] or ""):find("Application Control") then
        log(("Treesitter: Windows (Smart App Control) bloquea el parser %s"):format(lang))
      end
    end
    rest = vim.list_extend(rest, bad)
    status.treesitter_missing = rest
    if #rest > 0 then
      log("Treesitter: faltan " .. table.concat(rest, ", ") .. " (reintenta con :TSInstall!)")
    else
      log(("Treesitter: %d parsers listos y verificados ✔"):format(#wanted))
    end
  end
end

-- 3) Remote plugins (molten-nvim usa el provider python3)
if require("lazy.core.config").plugins["molten-nvim"] then
  if vim.fn.has("python3") == 0 then
    -- Sin un python3 que funcione, UpdateRemotePlugins reescribiría el registro sin molten
    log("Remote plugins: el provider python3 no funciona (neon fix python); dejo el registro como estaba")
  else
    pcall(lazy.load, { plugins = { "molten-nvim" } })
    local ok_rp = pcall(vim.cmd, "UpdateRemotePlugins")
    log(ok_rp and "Remote plugins registrados (molten)" or "No pude registrar remote plugins (¿pynvim instalado?)")
  end
end

pcall(function()
  local dir = vim.fn.stdpath("state") --[[@as string]]
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ vim.json.encode(status) }, vim.fs.joinpath(dir, "neon-bootstrap.json"))
end)
log("Bootstrap de Neovim terminado")
vim.cmd("qa!")
