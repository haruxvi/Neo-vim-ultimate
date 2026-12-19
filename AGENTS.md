# AGENTS.md — guía para agentes de IA que modifiquen este setup

Este repo es un setup de dotfiles multiplataforma (macOS, Linux/WSL y Windows) llamado **Neon Vim Ultimate**.
Si el usuario te pide cambiar algo de su editor o su terminal, este es el mapa.

## Dónde está cada cosa

- `config/nvim/` — Neovim (LazyVim). Se enlaza a `~/.config/nvim` o `%LOCALAPPDATA%\nvim`.
  - `lua/neon/init.lua`: ajustes del usuario (`~/.config/neon/settings.json`) y **qué extras de LazyVim se importan según los perfiles**. Si quieres agregar soporte de un lenguaje con extra de LazyVim, va aquí.
  - `lua/plugins/*.lua`: specs de lazy.nvim por área (ui, editor, lsp, ai, backend, mobile, data, tools).
  - `lua/config/keymaps.lua`: atajos globales. Va aquí todo lo que deba ganarle a un default de LazyVim (se carga después).
  - `lua/neon/agents.lua`: copiar contexto y enviar prompts a agentes de Herdr (`herdr pane list` y `herdr agent prompt`).
  - `lua/neon/notebook.lua`: celdas `# %%` y bloques de markdown que se ejecutan con molten. Las celdas esperan a `MoltenKernelReady`; si no, se pierde la salida.
  - `lua/neon/web.lua` y `lua/neon/mobile.lua`: atajos `<leader>W` y `<leader>M`. Solo llaman a los scripts de `lib/`.
  - `lua/neon/conflicts.lua`: conflictos de merge estilo VS Code (`<leader>gx…`). No uses git-conflict.nvim: en Windows no reconoce buffers abiertos con `/` y sus watchers cuelgan la salida.
  - `lua/plugins/ide.lua`: lo "tipo VS Code" (dropbar, live-preview, teclas F de depuración).
- `lib/neon-web.mjs`, `lib/neon-mobile.mjs` y `lib/neon-dock.mjs`: navegador y teléfono acoplados junto a la terminal (`neon web`, `neon phone`). Los usan Neovim, Herdr y las shells. Son Node sin dependencias.
  - `lib/neon-dock.ps1`: mueve ventanas en Windows (user32, PowerShell 5.1).
- `lib/neon-doctor.mjs`: `neon doctor`, `neon fix`, `:checkhealth neon` y `:NeonFix`. Cada problema común es una entrada de `CHECKS` con su arreglo. Para instalar, reutiliza los pasos de los instaladores (`install.sh --only` / `install.ps1 -Only`) en vez de duplicarlos. Pruébalo con `neon fix --dry-run --json`.
- `lib/neon-opsec.mjs`: modo OPSEC (`neon opsec on|off`). Escribe `~/.config/neon/opsec.env`, que cargan las shells. En Neovim lo leen `neon.opsec` y `neon.offline()` (`lua/neon/init.lua`); `lua/neon/health.lua` es `:checkhealth neon`.
  - Pruébalos con `--dry-run --json`, que no abre nada.
- `config/herdr/config.toml` (Unix) y `config.windows.toml` (Windows). Mantén ambos sincronizados. En Windows los comandos corren con `cmd.exe` (`%VAR%`).
- `config/herdr/scripts/neon-herdr.mjs`: acciones de los atajos de Herdr. Es Node y corre en los tres sistemas.
- `config/{ghostty,wezterm,windows-terminal}`: terminales. La paleta *Neon Osaka* está repetida en cada una; si cambias un color, cámbialo en todas.
- `config/{fish,zsh,bash,powershell}`: shells. Las funciones `y`, `aic`, `wt`, `web` y `phone` existen en todas; mantenlas equivalentes.
- `packages/Brewfile.*`: paquetes de Homebrew por perfil. En Windows, las listas de Scoop están en `install.ps1`, en `Install-Packages`.
- `install.sh` / `install.ps1`: instaladores. Deben ser idempotentes y no destructivos: respaldan como `*.bak-<fecha>` y solo agregan una línea a los rc.

## Reglas

1. No pongas secretos ni datos personales en el repo. Lo local va en `~/.config/neon/*.local*` o en `~/.config/fish/conf.d/zz-local.fish`.
2. Si cambias un atajo, actualiza `docs/KEYMAPS.md` y la tabla del README.
3. Antes de agregar un atajo con `<leader>`, revisa que no choque con LazyVim: `:lua Snacks.picker.keymaps()`.
4. Para probar la config de Neovim sin abrir la UI: `nvim --headless -c "lua dofile([[scripts/nvim-check.lua]])" </dev/null`. Abre un archivo por stack y escribe el reporte en `~/.cache/nvim/neon-check/report.txt`. Usa siempre stdin vacío: si un plugin pide input, el proceso se cuelga.
5. Bash compatible con 3.2 (macOS). PowerShell compatible con 5.1 en `install.ps1` y `lib/neon-dock.ps1`.
6. Suites: `bash tests/unix.sh` y `pwsh -File tests\windows.ps1`. Con `NEON_TEST_GUI=1`, la de Windows abre Edge de verdad y lo acopla.
7. Nada nuevo puede mandar telemetría ni buscar actualizaciones solo. Si algo descarga al abrir Neovim o ejecuta código del proyecto (configs JS, build scripts), apágalo cuando `neon.offline()` o `neon.opsec` lo indiquen.
8. Si agregas un problema común a "Problemas comunes" del README, agrégalo también a `CHECKS` en `lib/neon-doctor.mjs`, con su arreglo.
