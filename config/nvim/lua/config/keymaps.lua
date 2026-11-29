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

-- ── Jupyter / notebooks (molten) ─────────────────────────────────────────
-- ver plugins/data.lua (<localleader> = \)

-- ── "Hold it Cowboy!" (va al final para ganarle a los j/k de LazyVim) ────
if require("neon").settings.ui.discipline then
  require("neon.discipline").cowboy()
end
