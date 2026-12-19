-- Keymaps (cargados en VeryLazy). Defaults de LazyVim:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Inspirados en craftzdog (devaslife) + helpers para trabajar con agentes de IA.
local map = vim.keymap.set
local neon_utils = require("neon.utils")
local agents = require("neon.agents")

-- ── Sin ensuciar registros ────────────────────────────────────────────────
map("n", "x", '"_x', { desc = "Borrar char (sin yank)" })
map({ "n", "x" }, "<leader>p", '"0p', { desc = "Pegar último yank" })
map("n", "<leader>P", '"0P', { desc = "Pegar último yank (antes)" })

-- ── Edición ───────────────────────────────────────────────────────────────
map("n", "<C-a>", "gg<S-v>G", { desc = "Seleccionar todo" })
-- (+ / - incrementan/decrementan con dial.nvim, ver plugins/editor.lua)

-- ── Tabs, splits y ventanas (craftzdog) ──────────────────────────────────
map("n", "te", "<cmd>tabedit<cr>", { desc = "Nueva tab" })
map("n", "<tab>", "<cmd>tabnext<cr>", { desc = "Tab siguiente", silent = true })
map("n", "<s-tab>", "<cmd>tabprev<cr>", { desc = "Tab anterior", silent = true })
map("n", "ss", "<cmd>split<cr>", { desc = "Split horizontal", silent = true })
map("n", "sv", "<cmd>vsplit<cr>", { desc = "Split vertical", silent = true })
map("n", "sh", "<C-w>h", { desc = "Ventana izquierda" })
map("n", "sj", "<C-w>j", { desc = "Ventana abajo" })
map("n", "sk", "<C-w>k", { desc = "Ventana arriba" })
map("n", "sl", "<C-w>l", { desc = "Ventana derecha" })
map("n", "<C-w><left>", "<C-w><", { desc = "Achicar ancho" })
map("n", "<C-w><right>", "<C-w>>", { desc = "Agrandar ancho" })
map("n", "<C-w><up>", "<C-w>+", { desc = "Agrandar alto" })
map("n", "<C-w><down>", "<C-w>-", { desc = "Achicar alto" })

-- ── Diagnósticos / LSP ────────────────────────────────────────────────────
map("n", "<C-j>", function()
  vim.diagnostic.jump({ count = 1, float = true })
end, { desc = "Siguiente diagnóstico" })
map("n", "<leader>i", function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = 0 }), { bufnr = 0 })
end, { desc = "Toggle inlay hints" })

-- ── Git (craftzdog) — aquí para sobreescribir los defaults de LazyVim ─────
map("n", "<leader>gb", function()
  require("gitsigns").blame_line({ full = true })
end, { desc = "Blame línea (popup)" })
map("n", "<leader>gB", function()
  require("gitsigns").blame()
end, { desc = "Blame buffer" })
map("n", "<leader>gd", function()
  require("mini.diff").toggle_overlay(0)
end, { desc = "Overlay de diff (mini.diff)" })
map({ "n", "x" }, "<leader>gy", "<cmd>GitLink<cr>", { desc = "Copiar permalink" })
map({ "n", "x" }, "<leader>gY", "<cmd>GitLink!<cr>", { desc = "Abrir permalink" })

-- ── Helpers ───────────────────────────────────────────────────────────────
map("n", "<leader>bh", neon_utils.delete_hidden_buffers, { desc = "Cerrar buffers ocultos" })
map("n", "<leader>cj", neon_utils.open_package_json, { desc = "Abrir package.json flotante" })
map("n", "<leader>z", function()
  Snacks.zen()
end, { desc = "Zen mode" })
vim.api.nvim_create_user_command(
  "ToggleFormatter",
  neon_utils.toggle_formatter,
  { desc = "Toggle format-on-save del buffer" }
)

-- ── Problemas comunes: diagnóstico y arreglo automático (lib/neon-doctor.mjs) ──
vim.api.nvim_create_user_command("NeonFix", function(o)
  local cmd = vim.list_extend({ "node", require("neon.web").script("neon-doctor.mjs"), "fix" }, o.fargs)
  Snacks.terminal(cmd, { win = { position = "float" }, auto_close = false })
end, { nargs = "*", desc = "Neon: arreglar solo los problemas comunes (neon fix)" })
vim.api.nvim_create_user_command("NeonDoctor", "checkhealth neon", { desc = "Neon: diagnóstico (:checkhealth neon)" })
require("neon.containers").setup() -- :Compose up|down|logs|ps|restart|build

-- ── Copiar contexto para agentes (Claude Code / OpenCode / Codex) ────────
map("n", "<leader>yf", agents.yank_relative_path, { desc = "Copiar ruta relativa#Llínea" })
map("n", "<leader>yp", agents.yank_absolute_path, { desc = "Copiar ruta absoluta#Llínea" })
map({ "n", "x" }, "<leader>ya", agents.yank_mention, { desc = "Copiar @mención (ruta#Lx-y)" })
map("x", "<leader>yc", agents.yank_codeblock, { desc = "Copiar como bloque de código" })
map("n", "<leader>yd", agents.yank_diagnostics, { desc = "Copiar diagnósticos de la línea" })

-- ── Herdr: enviar contexto a un agente que corre en otro panel ───────────
map({ "n", "x" }, "<leader>ah", agents.herdr_send, { desc = "Enviar a agente Herdr (elegir)" })
map({ "n", "x" }, "<leader>aH", agents.herdr_send_last, { desc = "Enviar a último agente Herdr" })
map("n", "<leader>al", agents.herdr_list, { desc = "Estado de agentes Herdr" })

-- ── Navegador a elección acoplado (como Wave / el navegador de VS Code) ──
local web = require("neon.web")
web.setup() -- markdown-preview y gx usan el navegador que elijas
map({ "n", "x" }, "<leader>Wo", web.open_prompt, { desc = "Abrir URL / puerto / búsqueda (acoplado)" })
map("n", "<leader>Wb", web.open_with, { desc = "Abrir con otro navegador…" })
map("n", "<leader>WB", web.set_default, { desc = "Navegador por defecto" })
map("n", "<leader>Wd", web.dev_servers, { desc = "Dev servers en localhost" })
map({ "n", "x" }, "<leader>Ws", web.search, { desc = "Buscar en la web" })
map("n", "<leader>Wp", web.preview, { desc = "Vista previa en vivo (HTML/Markdown/SVG)" })
map("n", "<leader>Wt", web.terminal, { desc = "Navegador dentro de la terminal" })
map("n", "<leader>Wx", web.close, { desc = "Cerrar navegador acoplado" })

-- ── Teléfono acoplado junto al código (emulador, simulador o real) ───────
local mobile = function(fn)
  return function()
    require("neon.mobile")[fn]()
  end
end
map("n", "<leader>Me", mobile("start"), { desc = "Emulador / simulador junto al código" })
map("n", "<leader>Mm", mobile("mirror"), { desc = "Reflejar teléfono real (scrcpy)" })
map("n", "<leader>Mr", mobile("run"), { desc = "Correr la app en el teléfono (iOS con xtool, Flutter, RN...)" })
map("n", "<leader>Mb", mobile("build"), { desc = "Compilar la app sin instalar" })
map("n", "<leader>Ml", mobile("logs"), { desc = "Logs del teléfono" })
map("n", "<leader>Ms", mobile("shot"), { desc = "Captura de pantalla del teléfono" })
map("n", "<leader>Mx", mobile("stop"), { desc = "Cerrar teléfono acoplado" })

-- ── Conflictos de merge estilo VS Code (actual / entrante / ambos / ninguno) ──
-- En un archivo con conflictos: <leader>gxo · gxt · gxb · gx0 y ]x / [x (ver neon/conflicts.lua)
local conflicts = require("neon.conflicts")
conflicts.setup()
map("n", "<leader>gxl", conflicts.list, { desc = "Archivos en conflicto (quickfix)" })
map("n", "<leader>gxr", function()
  local n = #conflicts.refresh(0)
  vim.notify(n == 0 and "Sin conflictos en este archivo" or (n .. " conflicto(s) en este archivo"))
end, { desc = "Releer conflictos del archivo" })

-- ── Teclas de VS Code (las de depurar F5/F9/F10/F11 están en plugins/ide.lua) ──
map("n", "<C-p>", function()
  LazyVim.pick("files")()
end, { desc = "Abrir archivo (Quick Open)" })
map("n", "<F12>", function()
  Snacks.picker.lsp_definitions()
end, { desc = "Ir a definición" })
map("n", "<S-F12>", function()
  Snacks.picker.lsp_references()
end, { desc = "Referencias" })
if LazyVim.has("inc-rename.nvim") then
  map("n", "<F2>", function()
    return ":IncRename " .. vim.fn.expand("<cword>")
  end, { desc = "Renombrar símbolo", expr = true })
else
  map("n", "<F2>", vim.lsp.buf.rename, { desc = "Renombrar símbolo" })
end
map("n", "<C-LeftMouse>", "<LeftMouse><cmd>lua vim.lsp.buf.definition()<cr>", { desc = "Ctrl+clic: ir a definición" })

-- Clic derecho: acciones del LSP y de Neon junto a las de Neovim (Go to definition, etc.)
vim.cmd([[
  anoremenu PopUp.-neon-1- <Nop>
  anoremenu PopUp.Referencias <Cmd>lua Snacks.picker.lsp_references()<CR>
  anoremenu PopUp.Renombrar\ símbolo <Cmd>lua vim.lsp.buf.rename()<CR>
  anoremenu PopUp.Acción\ de\ código <Cmd>lua vim.lsp.buf.code_action()<CR>
  anoremenu PopUp.Formatear\ documento <Cmd>lua LazyVim.format({ force = true })<CR>
  anoremenu PopUp.-neon-2- <Nop>
  anoremenu PopUp.Copiar\ @mención\ para\ agente <Cmd>lua require('neon.agents').yank_mention()<CR>
  anoremenu PopUp.Abrir\ en\ navegador\ acoplado <Cmd>lua require('neon.web').open_prompt()<CR>
]])

-- ── Jupyter / notebooks (molten) ─────────────────────────────────────────
-- ver plugins/data.lua (<localleader> = \)

-- ── "Hold it Cowboy!" (va al final para ganarle a los j/k de LazyVim) ────
if require("neon").settings.ui.discipline then
  require("neon.discipline").cowboy()
end
