-- Neon Vim Ultimate · prueba headless de la config
--   nvim --headless -c "lua dofile([[scripts/nvim-check.lua]])"
-- Abre un archivo de ejemplo por stack, deja que carguen los plugins por filetype
-- y reporta errores (notificaciones ERROR y mensajes "Error detected...").
local errors = {}
local real_notify = vim.notify
vim.notify = function(msg, level, opts)
  if level and level >= vim.log.levels.ERROR then
    errors[#errors + 1] = "[notify] " .. tostring(msg)
  end
  return real_notify(msg, level, opts)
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

local t0 = vim.uv.hrtime()
local slow = {} -- archivos que tardan en abrir (algo síncrono en un plugin o el equipo sin memoria)
for _, s in ipairs(samples) do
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

local messages = vim.api.nvim_exec2("messages", { output = true }).output or ""
for line in messages:gmatch("[^\n]+") do
  if line:match("Error detected") or line:match("^E%d+:") or line:match("stack traceback") then
    errors[#errors + 1] = "[msg] " .. line
  end
end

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
local out = vim.env.NEON_CHECK_OUT or vim.fs.joinpath(dir, "report.txt")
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
vim.cmd("qa!")
