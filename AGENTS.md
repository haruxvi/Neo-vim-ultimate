# AGENTS.md — guía para agentes de IA que modifiquen este setup

Este repo es un setup de dotfiles multiplataforma (macOS, Linux/WSL y Windows) llamado **Neon Vim Ultimate**.
Si el usuario te pide cambiar algo de su editor o su terminal, este es el mapa.

## Dónde está cada cosa

- `config/nvim/` — Neovim (LazyVim). Se enlaza a `~/.config/nvim` o `%LOCALAPPDATA%\nvim`.
  - `lua/neon/init.lua`: ajustes del usuario (`~/.config/neon/settings.json`) y **qué extras de LazyVim se importan según los perfiles**. Si quieres agregar soporte de un lenguaje con extra de LazyVim, va aquí.
  - `lua/plugins/*.lua`: specs de lazy.nvim por área (ui, editor, lsp, ai, backend, mobile, data, tools).
  - `lua/config/keymaps.lua`: atajos globales. Va aquí todo lo que deba ganarle a un default de LazyVim (se carga después).
  - `lua/neon/agents.lua`: copiar contexto y enviar prompts a agentes de Herdr (`herdr pane list` y `herdr agent prompt`).
  - `lua/neon/notebook.lua`: celdas `# %%` y bloques de markdown que se ejecutan con molten.
- `config/herdr/config.toml` (Unix) y `config.windows.toml` (Windows). Mantén ambos sincronizados. En Windows los comandos corren con `cmd.exe` (`%VAR%`).
- `config/herdr/scripts/neon-herdr.mjs`: acciones de los atajos de Herdr. Es Node y corre en los tres sistemas.
- `config/{ghostty,wezterm,windows-terminal}`: terminales. La paleta *Neon Osaka* está repetida en cada una; si cambias un color, cámbialo en todas.
- `config/{fish,zsh,bash,powershell}`: shells. Las funciones `y`, `aic` y `wt` existen en todas; mantenlas equivalentes.
- `packages/Brewfile.*`: paquetes de Homebrew por perfil. En Windows, las listas de Scoop están en `install.ps1`, en `Install-Packages`.
- `install.sh` / `install.ps1`: instaladores. Deben ser idempotentes y no destructivos: respaldan como `*.bak-<fecha>` y solo agregan una línea a los rc.

## Reglas

1. No pongas secretos ni datos personales en el repo. Lo local va en `~/.config/neon/*.local*` o en `~/.config/fish/conf.d/zz-local.fish`.
2. Si cambias un atajo, actualiza `docs/KEYMAPS.md` y la tabla del README.
3. Antes de agregar un atajo con `<leader>`, revisa que no choque con LazyVim: `:lua Snacks.picker.keymaps()`.
4. Para probar la config de Neovim sin abrir la UI: `nvim --headless -c "lua dofile([[scripts/nvim-check.lua]])" </dev/null`. Abre un archivo por stack y escribe el reporte en `~/.cache/nvim/neon-check/report.txt`. Usa siempre stdin vacío: si un plugin pide input, el proceso se cuelga.
5. Bash compatible con 3.2 (macOS). PowerShell compatible con 5.1 en `install.ps1`.
