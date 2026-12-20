-- Neon Vim Ultimate · prueba headless de la config
--   nvim --headless -c "lua dofile([[scripts/nvim-check.lua]])"
-- Abre un archivo de ejemplo por stack, deja que carguen los plugins por filetype
-- y reporta errores (notificaciones ERROR y mensajes "Error detected...").
local errors = {}
-- Sin encadenar al vim.notify anterior: al arrancar es la cola de LazyVim, que reenvía sus avisos
-- a vim.notify. Si este los volviera a encolar, la cola no se vaciaría nunca (en CI llenó la memoria).
vim.notify = function(msg, level)
  level = level or vim.log.levels.INFO
  if level >= vim.log.levels.ERROR then
    errors[#errors + 1] = "[notify] " .. tostring(msg)
  end
  if level >= vim.log.levels.WARN then
    io.stdout:write(("[notify] %s\n"):format(tostring(msg)))
  end
end

local dir = vim.fs.joinpath(vim.fn.stdpath("cache"), "neon-check")
vim.fn.mkdir(dir, "p")
local samples = {
  { "App.java", { "public class App {", "  public static void main(String[] a) { System.out.println(1); }", "}" } },
  { "main.ts", { "const x: number = 1;", "console.log(x);" } },
  { "App.tsx", { "export const App = () => <div className='p-4'>hola</div>;" } },
  { "app.py", { "# %%", "import math", "print(math.pi)", "# %%", "x = 2" } },
  { "main.go", { "package main", "", "func main() {}" } },
  { "Main.kt", { "fun main() {}" } },
  { "main.dart", { "void main() {}" } },
  { "lib.rs", { "pub fn add(a: i32, b: i32) -> i32 { a + b }" } },
  { "q.sql", { "select 1;" } },
  { "data.csv", { "a,b", "1,2" } },
  { "api.http", { "GET https://example.com" } },
  { "api.hurl", { "GET https://example.com", "HTTP 200" } },
  { "notes.md", { "# Hola", "", "```python", "print(1)", "```" } },
  { "Dockerfile", { "FROM alpine:3" } },
  { "main.tf", { 'resource "null_resource" "x" {}' } },
  { "init.lua", { "local x = 1", "return x" } },
}

-- Errores en :messages. Se lee después de cada archivo: el historial guarda 500 mensajes y el
-- progreso de los LSP lo llena, así que un error del principio ya no estaría al final.
local seen = {}
local function scan_messages()
  local lines = vim.split(vim.api.nvim_exec2("messages", { output = true }).output or "", "\n", { plain = true })
  for i, line in ipairs(lines) do
    local err = (line:match("Error detected") or line:match("^E%d+:")) and line
    if line:match("^stack traceback") and i > 1 then
      -- el error es la línea anterior (o las dos, como en "Lua callback:" + el mensaje)
      local head = lines[i - 2] or ""
      err = (head:match(":$") and not head:match("^stack traceback") and head .. " " or "") .. lines[i - 1]
    end
    if err and not seen[err] then
      seen[err] = true
      errors[#errors + 1] = "[msg] " .. err
    end
  end
end

local out = vim.env.NEON_CHECK_OUT or vim.fs.joinpath(dir, "report.txt")
local t0 = vim.uv.hrtime()
local slow = {} -- archivos que tardan en abrir (algo síncrono en un plugin o el equipo sin memoria)
for _, s in ipairs(samples) do
  scan_messages()
  -- si Neovim se cuelga y lo cortan, el reporte queda diciendo en qué archivo iba
  vim.fn.writefile({ ("en curso: %s (a los %.0f s)"):format(s[1], (vim.uv.hrtime() - t0) / 1e9) }, out)
  local path = vim.fs.joinpath(dir, s[1])
  vim.fn.writefile(s[2], path)
  local t = vim.uv.hrtime()
  local ok, err = pcall(vim.cmd.edit, vim.fn.fnameescape(path))
  if not ok then
    errors[#errors + 1] = s[1] .. ": " .. tostring(err)
  end
  vim.wait(1200, function()
    return false
  end, 100)
  local secs = (vim.uv.hrtime() - t) / 1e9
  if secs > 6 then
    slow[#slow + 1] = ("%s %.1fs"):format(s[1], secs)
  end
end

-- Módulos propios
for _, mod in ipairs({ "neon", "neon.utils", "neon.agents", "neon.notebook", "neon.discipline" }) do
  local ok, err = pcall(require, mod)
  if not ok then
    errors[#errors + 1] = "require " .. mod .. ": " .. tostring(err)
  end
end

scan_messages()

local stats = require("lazy").stats()
local report = {
  ("Neovim %s · plugins: %d instalados, %d cargados · %.1fs"):format(
    tostring(vim.version()),
    stats.count,
    stats.loaded,
    (vim.uv.hrtime() - t0) / 1e9
  ),
  ("Colorscheme: %s · LSP activos: %s"):format(
    vim.g.colors_name or "?",
    table.concat(
      vim.tbl_map(function(c)
        return c.name
      end, vim.lsp.get_clients()),
      ", "
    )
  ),
}
if #errors == 0 then
  report[#report + 1] = "OK: sin errores"
else
  report[#report + 1] = ("ERRORES (%d):"):format(#errors)
  vim.list_extend(report, errors)
end
if #slow > 0 then
  report[#report + 1] = "Lentos al abrir: " .. table.concat(slow, ", ")
end
vim.fn.writefile(report, out)
io.stdout:write(table.concat(report, "\n") .. "\n")
-- En GitHub Actions, como anotaciones: se leen sin bajar los logs
if vim.env.GITHUB_ACTIONS == "true" then
  local function annotate(kind, title, msg)
    msg = tostring(msg):gsub("%%", "%%25"):gsub("\r", ""):gsub("\n", "%%0A"):sub(1, 1500)
    io.stdout:write(("::%s title=%s::%s\n"):format(kind, title, msg))
  end
  annotate("notice", "nvim-check", report[1] .. "\n" .. report[2])
  for _, e in ipairs(errors) do
    annotate("error", "nvim-check", e)
  end
  if #slow > 0 then
    annotate("warning", "nvim-check lento", table.concat(slow, ", "))
  end
end
io.stdout:flush() -- con stdout en una tubería (CI), si la salida se cuelga lo escrito se perdería
vim.cmd("qa!")
