---@class neon
--- Núcleo de Neon Vim Ultimate: detección de SO, rutas, ajustes del usuario y
--- selección de "extras" de LazyVim según los perfiles elegidos en el instalador.
--- No depende de ningún plugin (se carga antes que lazy.nvim).
local M = {}

M.is_win = vim.fn.has("win32") == 1
M.is_mac = vim.fn.has("mac") == 1
M.is_wsl = vim.fn.has("wsl") == 1
M.is_linux = not M.is_win and not M.is_mac

local home = vim.uv.os_homedir() or vim.fn.expand("~")
local data_root = M.is_win and (vim.env.LOCALAPPDATA or home)
  or (vim.env.XDG_DATA_HOME or vim.fs.joinpath(home, ".local", "share"))

M.paths = {
  -- NEON_SETTINGS apunta a otro archivo (pruebas, perfiles alternativos); lib/*.mjs lo respeta igual
  settings = vim.env.NEON_SETTINGS or vim.fs.joinpath(home, ".config", "neon", "settings.json"),
  data = vim.fs.joinpath(data_root, "neon"),
}
-- venv dedicado al provider python3 de Neovim (pynvim, jupyter_client, jupytext...)
M.paths.venv = vim.fs.joinpath(M.paths.data, "venv")
M.paths.venv_bin = M.is_win and vim.fs.joinpath(M.paths.venv, "Scripts") or vim.fs.joinpath(M.paths.venv, "bin")
M.paths.python = vim.fs.joinpath(M.paths.venv_bin, M.is_win and "python.exe" or "python")

M.defaults = {
  -- Packs de lenguajes y herramientas. El instalador escribe tu elección en
  -- ~/.config/neon/settings.json; puedes editarlo y reiniciar Neovim.
  profiles = {
    web = true, -- TS/JS, React, Vue, Svelte, Angular, Astro, Tailwind, Prisma, Emmet
    backend = true, -- Java/Spring Boot, Kotlin, Go, Rust, Python, C/C++, SQL, Docker, REST
    mobile = true, -- React Native, Flutter/Dart, Kotlin/Jetpack Compose, Swift (macOS)
    data = true, -- Python + Jupyter (molten/jupytext/quarto), CSV, SQL
    devops = true, -- Docker, Terraform, Helm, Ansible
    ai = true, -- Claude Code, agentes CLI (sidekick), integración con Herdr
    extra = false, -- PHP, .NET, Ruby, Elixir, Scala, R, Julia, LaTeX, Zig, Typst, Clojure, Solidity, Nix
    ultimate = false, -- TODOS los perfiles a la vez: el IDE completo (más descargas y espacio)
  },
  colorscheme = "solarized-osaka",
  osaka_style = "vivid", -- "" (clásico) | "vivid" (el del video 2027)
  transparent = true,
  ai = {
    claudecode = true, -- coder/claudecode.nvim (protocolo IDE oficial de Claude Code)
    sidekick = true, -- folke/sidekick.nvim (Claude, Codex, OpenCode, Gemini... en un panel)
    copilot = false, -- completado inline + NES con copilot-language-server (requiere cuenta)
    avante = false, -- avante.nvim (chat estilo Cursor; necesita API key)
  },
  ui = {
    discipline = true, -- "Hold it Cowboy!": te frena si abusas de hjkl
    smear_cursor = false, -- animación del cursor
    treesitter_context = true, -- muestra la función/clase actual arriba
    breadcrumbs = true, -- ruta › clase › función arriba de cada ventana (como VS Code)
  },
  -- Modo OPSEC (`neon opsec on`): nada sale de tu equipo sin que lo pidas. Sin IA en la
  -- nube, sin descargas al abrir Neovim, sin formatear al guardar con binarios del proyecto
  -- y sin funciones de LSP que ejecutan código del proyecto (build scripts, configs JS).
  security = {
    opsec = false,
  },
  -- Navegador acoplado (neon web, <leader>W). El resto de opciones (side, width, tile,
  -- profile, search) las lee lib/neon-web.mjs de este mismo archivo.
  browser = {
    default = "auto", -- "auto" (el del sistema) | brave | chrome | edge | vivaldi | firefox | librewolf | zen | mullvad | tor | safari...
    gx = "tab", -- gx y enlaces: "tab" (pestaña en tu navegador) | "dock" (acoplado)
  },
}

local function read_settings()
  local path = M.paths.settings
  if vim.fn.filereadable(path) == 0 then
    return {}
  end
  local ok, decoded = pcall(function()
    local text = table.concat(vim.fn.readfile(path), "\n"):gsub("^\239\187\191", "") -- sin BOM
    return vim.json.decode(text, { luanil = { object = true, array = true } })
  end)
  if not ok or type(decoded) ~= "table" then
    vim.schedule(function()
      vim.notify("Neon: no pude leer " .. path .. " (JSON inválido). Uso valores por defecto.", vim.log.levels.WARN)
    end)
    return {}
  end
  return decoded
end

--- "ultimate" enciende todos los perfiles: el IDE completo con todo a mano
---@param profiles table<string, boolean>
---@return table<string, boolean>
function M.expand_profiles(profiles)
  if profiles.ultimate then
    for name in pairs(M.defaults.profiles) do
      profiles[name] = true
    end
  end
  return profiles
end

M.settings = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), read_settings())
M.expand_profiles(M.settings.profiles)

--- Modo OPSEC (`neon opsec on`): nada se ejecuta ni sale de tu equipo sin que lo pidas
M.opsec = type(M.settings.security) == "table" and M.settings.security.opsec == true
if M.opsec then
  M.settings.profiles.ai = false -- la IA manda tu código a la nube: se apaga aunque el perfil esté activo
end

--- OPSEC sin un `neon sync` en curso: al abrir Neovim no se descarga nada (plugins, LSPs, parsers)
function M.offline()
  return M.opsec and vim.env.NEON_SYNC ~= "1"
end

---@param name string
function M.has_profile(name)
  return M.settings.profiles[name] == true
end

---@param name string
function M.has_ai(name)
  return M.settings.profiles.ai == true and M.settings.ai[name] == true
end

---@param bin string
function M.executable(bin)
  return vim.fn.executable(bin) == 1
end

--- Lista de extras de LazyVim a importar según perfiles/ajustes.
---@return LazySpec[]
function M.extras()
  local s, p = M.settings, M.settings.profiles
  local list = {
    -- Núcleo IDE (siempre)
    "coding.mini-surround",
    "editor.inc-rename",
    "editor.dial",
    "editor.overseer",
    "editor.harpoon2",
    "editor.outline", -- panel de símbolos (<leader>cs), como el Outline de VS Code
    "editor.refactoring", -- refactorizaciones de IDE: extraer función/variable/bloque, inline (<leader>r)
    "coding.neogen", -- generar Javadoc / JSDoc / docstrings / LuaDoc (<leader>cn)
    "dap.core",
    "test.core",
    "lang.markdown",
    "lang.json",
    "lang.yaml",
    "lang.toml",
    "lang.git",
    "util.project",
    "util.dot",
    "util.octo",
    "util.startuptime",
  }
  local function add(...)
    vim.list_extend(list, { ... })
  end
  if s.ui.treesitter_context then
    add("ui.treesitter-context")
  end
  if s.ui.smear_cursor then
    add("ui.smear-cursor")
  end
  if p.web or p.mobile then
    add("lang.typescript", "lang.tailwind", "linting.eslint", "formatting.prettier")
  end
  if p.web then
    add("lang.vue", "lang.svelte", "lang.angular", "lang.astro", "lang.prisma")
  end
  if p.backend then
    add("lang.java", "lang.kotlin", "lang.go", "lang.python", "lang.sql", "lang.docker", "lang.clangd", "lang.cmake")
    -- rustaceanvim falla si no hay toolchain: solo con rustup/cargo instalados
    if M.executable("rust-analyzer") or M.executable("cargo") then
      add("lang.rust")
    end
  end
  if p.mobile then
    add("lang.kotlin", "lang.java") -- Android (Flutter/Swift se configuran en plugins/mobile.lua)
  end
  if p.data then
    add("lang.python", "lang.sql")
  end
  if p.devops then
    add("lang.docker", "lang.terraform", "lang.helm")
    if not M.is_win then
      add("lang.ansible") -- ansible no corre nativo en Windows
    end
  end
  if p.extra then
    add("lang.php", "lang.dotnet", "lang.ruby", "lang.elixir", "lang.scala", "lang.r", "lang.julia", "lang.tex")
    -- Sus servidores vienen como binarios en Mason para los tres sistemas
    add("lang.zig", "lang.typst", "lang.clojure", "lang.solidity")
    if not M.is_win then
      add("lang.nix") -- nil/nixd no existen para Windows
    end
  end
  if p.ai then
    if s.ai.claudecode then
      add("ai.claudecode")
    end
    if s.ai.copilot then
      add("ai.copilot-native")
    end
    if s.ai.avante then
      add("ai.avante")
    end
  end

  -- lang.elixir reemplaza linters_by_ft/linters de nvim-lint en vez de sumarse (se perdían markdownlint,
  -- hadolint, eslint…): un fragmento antes los guarda y otro después los repone
  local saved = {}
  local before = {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, o)
      saved = { by_ft = o.linters_by_ft or {}, linters = o.linters or {} }
    end,
  }
  local after = {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, o)
      o.linters_by_ft = vim.tbl_extend("keep", o.linters_by_ft or {}, saved.by_ft)
      o.linters = vim.tbl_extend("keep", o.linters or {}, saved.linters)
    end,
  }
  local seen, specs = {}, {}
  for _, extra in ipairs(list) do
    if not seen[extra] then
      seen[extra] = true
      local spec = { import = "lazyvim.plugins.extras." .. extra }
      vim.list_extend(specs, extra == "lang.elixir" and { before, spec, after } or { spec })
    end
  end
  return specs
end

return M
