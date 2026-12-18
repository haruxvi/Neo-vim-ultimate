---@class neon.mobile
--- Teléfono acoplado junto al código, como el simulador en VS Code: emuladores Android
--- (headless + scrcpy), teléfonos reales y simuladores iOS (macOS). La lógica vive en
--- lib/neon-mobile.mjs, la misma que usan `neon phone` y Herdr.
local web = require("neon.web")
local M = {}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Neon · teléfono" })
end

local kinds = {
  ["android-avd"] = "emulador Android",
  ["android-running"] = "emulador encendido",
  ["android-device"] = "teléfono conectado",
  ["ios-sim"] = "simulador iOS",
  ["ios-device"] = "iPhone conectado",
}

---@param filter? fun(d: table): boolean
---@param cb fun(device: table)
local function pick(filter, cb)
  web.node("neon-mobile.mjs", { "list", "--json" }, function(res)
    if res.code ~= 0 then
      return notify(vim.trim(res.stderr or ""), vim.log.levels.ERROR)
    end
    local ok, list = pcall(vim.json.decode, res.stdout or "[]", { luanil = { object = true, array = true } })
    list = ok and vim.tbl_filter(filter or function()
      return true
    end, list or {}) or {}
    if #list == 0 then
      return notify(
        "No hay emuladores, simuladores ni teléfonos. Crea uno en Android Studio (Device Manager) o Xcode",
        vim.log.levels.WARN
      )
    end
    if #list == 1 then
      return cb(list[1])
    end
    vim.ui.select(list, {
      prompt = "Teléfono",
      format_item = function(d)
        local extra = d.runtime and (" " .. d.runtime) or ""
        return ("%s  ·  %s%s"):format(d.name, kinds[d.kind] or d.kind, extra)
      end,
    }, function(choice)
      if choice then
        cb(choice)
      end
    end)
  end)
end

local function launch(cmd, d)
  notify(("Abriendo %s junto al código..."):format(d.name))
  web.node("neon-mobile.mjs", { cmd, d.serial or d.udid or d.avd or d.name })
end

--- <leader>Me: arranca un emulador/simulador y lo acopla
function M.start()
  pick(function(d)
    -- los teléfonos reales no se arrancan: Android se refleja (<leader>Mm), iPhone se usa con xtool (<leader>Mr)
    return d.kind ~= "android-device" and d.kind ~= "ios-device"
  end, function(d)
    launch("start", d)
  end)
end

--- <leader>Mm: refleja un Android real (USB/Wi-Fi) con scrcpy
function M.mirror()
  pick(function(d)
    return d.kind == "android-device" or d.kind == "android-running"
  end, function(d)
    launch("mirror", d)
  end)
end

--- <leader>Mx: cierra el teléfono acoplado
function M.stop()
  web.node("neon-mobile.mjs", { "stop" })
end

---@param args string[]
---@param opts? table
local function in_terminal(args, opts)
  local cmd = vim.list_extend({ "node", web.script("neon-mobile.mjs") }, args)
  Snacks.terminal(
    cmd,
    vim.tbl_deep_extend("force", { cwd = LazyVim.root(), win = { position = "bottom", height = 0.3 } }, opts or {})
  )
end

--- <leader>Mr: compila y corre la app en el teléfono acoplado. Flutter va por flutter-tools
--- (hot reload al guardar); el resto (Expo, React Native, Android, KMP, Capacitor) en una terminal.
function M.run()
  local root = LazyVim.root()
  if vim.uv.fs_stat(vim.fs.joinpath(root, "pubspec.yaml")) and vim.fn.exists(":FlutterRun") == 2 then
    return vim.cmd("FlutterRun")
  end
  in_terminal({ "run" })
end

--- <leader>Mb: solo compilar (xtool dev build, flutter build, gradlew assembleDebug...)
function M.build()
  in_terminal({ "build" })
end

--- <leader>Ml: logcat / log del simulador
function M.logs()
  in_terminal({ "logs" }, { win = { position = "right", width = 0.45 } })
end

--- <leader>Ms: captura de pantalla a ./screenshots/
function M.shot()
  local root = LazyVim.root()
  vim.system(
    { "node", web.script("neon-mobile.mjs"), "shot" },
    { text = true, cwd = root, env = { NO_COLOR = "1" } },
    function(res)
      vim.schedule(function()
        notify(
          vim.trim(res.code == 0 and res.stdout or res.stderr),
          res.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
        )
      end)
    end
  )
end

return M
