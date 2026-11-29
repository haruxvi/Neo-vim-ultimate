---@class neon.discipline
--- "Hold it Cowboy!" — idea de craftzdog: si presionas h/j/k/l más de 10 veces
--- seguidas te detiene para que uses movimientos con conteo (5j), búsquedas, flash, etc.
--- Desactívalo con "ui": { "discipline": false } en ~/.config/neon/settings.json
local M = {}

function M.cowboy()
  for _, key in ipairs({ "h", "j", "k", "l" }) do
    local count = 0
    local timer = assert(vim.uv.new_timer())
    -- j/k → gj/gk sin conteo (igual que LazyVim, respeta líneas con wrap)
    local motion = (key == "j" or key == "k") and ("g" .. key) or key
    vim.keymap.set("n", key, function()
      if vim.v.count > 0 or vim.bo.buftype ~= "" then
        count = 0
        return key
      end
      if count >= 10 then
        local ok =
          pcall(vim.notify, "Hold it Cowboy! 🤠  usa 5" .. key .. ", /, f, % o <leader>j", vim.log.levels.WARN, {
            id = "neon_cowboy",
            title = "Disciplina",
            keep = function()
              return count >= 10
            end,
          })
        if not ok then
          return motion
        end
      else
        count = count + 1
        timer:stop()
        timer:start(2000, 0, function()
          count = 0
        end)
        return motion
      end
    end, { expr = true, silent = true, desc = "Cowboy " .. key })
  end
end

return M
