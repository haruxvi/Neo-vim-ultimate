-- ███╗   ██╗███████╗ ██████╗ ███╗   ██╗   ██╗   ██╗██╗███╗   ███╗
-- Neon Vim Ultimate — LazyVim + estética/flujo de craftzdog + IDE completo + IA agéntica
-- Configuración del usuario (perfiles, IA, UI): ~/.config/neon/settings.json
if vim.loader then
  vim.loader.enable()
end

require("config.lazy")
