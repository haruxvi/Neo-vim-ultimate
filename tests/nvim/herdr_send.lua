-- Helper de pruebas: simula <leader>ah (enviar contexto a un agente de Herdr) sin UI.
-- Lo usan tests/windows.ps1 y tests/unix.sh con una sesión de Herdr aislada.
--   NEON_TEST_FILE  archivo a abrir        NEON_TEST_PANE  pane_id del agente esperado
--   NEON_TEST_MSG   mensaje del "usuario"
vim.ui.input = function(_, cb)
  cb(vim.env.NEON_TEST_MSG or "hola agente")
end
local result = false
vim.ui.select = function(items, _, cb)
  for _, item in ipairs(items) do
    if item.pane_id == vim.env.NEON_TEST_PANE then
      return cb(item)
    end
  end
  -- sin respaldo a items[1]: sería otro agente (p. ej. un Claude esperando input)
  result = "pane esperado no listado"
end
local real_notify = vim.notify
vim.notify = function(msg, level, opts)
  local m = tostring(msg)
  if m:find("Enviado al agente") or m:find("falló") or m:find("No hay agentes") or m:find("no está instalado") then
    result = m
  end
  return real_notify(msg, level, opts)
end

vim.cmd.edit(vim.fn.fnameescape(vim.env.NEON_TEST_FILE))
vim.api.nvim_win_set_cursor(0, { 1, 0 })
require("neon.agents").herdr_send()
vim.wait(30000, function()
  return result ~= false
end, 100)
io.stdout:write("RESULT=" .. tostring(result) .. "\n")
io.stdout:flush()
vim.cmd("qall!")
