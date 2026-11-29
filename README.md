<div align="center">

```
███╗   ██╗███████╗ ██████╗ ███╗   ██╗   ██╗   ██╗██╗███╗   ███╗
████╗  ██║██╔════╝██╔═══██╗████╗  ██║   ██║   ██║██║████╗ ████║
██╔██╗ ██║█████╗  ██║   ██║██╔██╗ ██║   ██║   ██║██║██╔████╔██║
██║╚██╗██║██╔══╝  ██║   ██║██║╚██╗██║   ╚██╗ ██╔╝██║██║╚██╔╝██║
██║ ╚████║███████╗╚██████╔╝██║ ╚████║    ╚████╔╝ ██║██║ ╚═╝ ██║
╚═╝  ╚═══╝╚══════╝ ╚═════╝ ╚═╝  ╚═══╝     ╚═══╝  ╚═╝╚═╝     ╚═╝
```

**Neovim + terminal + agentes de IA. Un solo setup para macOS, Linux y Windows.**

Estética *Solarized Osaka* de craftzdog · base LazyVim · Herdr + Claude Code · backend, móvil, web y data science

</div>

---

## Qué es

Un entorno de desarrollo completo armado a partir de lo que se ve en estos videos:

| Video | Qué se tomó |
|---|---|
| devaslife: *Effective Neovim setup for agentic coding towards 2027* | Solarized Osaka *vivid* transparente, pickers `;f ;r \\`, oil (`sf`), splits `ss/sv`, overlay de diff, codediff, lazygit, copiar rutas para agentes, Herdr |
| devaslife: *Effective Neovim setup for web development towards 2024* | LazyVim, incline, tabs, noice, inc-rename, "Hold it Cowboy!", logo propio en el dashboard |
| Gentleman Programming: *NVIM curso completo 2025* | Instalador automático, WezTerm, tmux, zoxide, atuin, fish/zsh + Starship, oil, multicursor, vim-be-good, which-key |
| Gentleman Programming: *El workspace perfecto para IA en la terminal* | Herdr como multiplexer de agentes, notificaciones de estado, gentle-ai y engram |
| Alpaca Tech: *Así programo con IA tras +500 horas* | Flujo agéntico con Claude Code en modo headless (`aic`), specs y revisión |
| Fazt Code: *Varios agentes a la par (Herdr + Claude Code)* y *Mi setup real de Herdr* | Git worktrees por agente (`wt`), Neovim/lazygit/yazi dentro de Herdr, layout IDE |

Lo que agrega este repo encima: soporte completo para Java/Spring Boot, Kotlin, Go, Rust, Python, C/C++, SQL, Docker, React Native, Flutter, Jetpack Compose, Swift, todo el ecosistema web, notebooks Jupyter dentro de Neovim y herramientas de terminal para redes y seguridad. Funciona igual en los tres sistemas.

## Instalación

**macOS · Linux · WSL**

```bash
curl -fsSL https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.sh | bash
```

**Windows (PowerShell, sin admin)**

```powershell
irm https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.ps1 | iex
```

El instalador pregunta qué perfiles quieres. Para hacerlo sin preguntas:

```bash
curl -fsSL https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.sh | bash -s -- --profiles all --yes
```

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.ps1))) -Profiles all -Yes
```

Qué hace, en orden:

1. Instala los paquetes con **Homebrew** (macOS y Linux) o **Scoop** (Windows, sin permisos de admin).
2. Instala los runtimes: JDK 21, Maven y Gradle con **mise**; Rust con rustup; Flutter; Python con **uv**.
3. Crea un venv para Neovim (pynvim y Jupyter) y un kernel de datos llamado `neon-ds`.
4. Instala los agentes: Claude Code, Codex, Gemini CLI, OpenCode y **Herdr**.
5. Enlaza las configuraciones. Lo que ya existía se respalda como `*.bak-<fecha>`. En tu `.zshrc`, `$PROFILE` y `.gitconfig` solo agrega una línea, sin reemplazar nada.
6. Sincroniza Neovim: plugins, LSPs con Mason y parsers de Treesitter.

| Opción (`install.sh` / `install.ps1`) | Para qué |
|---|---|
| `--profiles` / `-Profiles` | `web,backend,mobile,data,devops,ai,security,extra`, `all`, o `none` (solo el núcleo: Neovim, terminal y CLI) |
| `--yes` / `-Yes` | sin preguntas |
| `--link-only` / `-LinkOnly` | solo enlazar configs, sin instalar paquetes |
| `--no-packages` / `-NoPackages` | no instalar paquetes |
| `--no-nvim-sync` / `-NoNvimSync` | no sincronizar Neovim |
| `--shell fish` | (Unix) cambiar la shell por defecto |
| `-SkipAgentIntegrations` | (Windows) no instalar los hooks de Herdr en los agentes |

### Perfiles

| Perfil | Neovim | Terminal |
|---|---|---|
| `web` | vtsls, ESLint, Prettier, Tailwind, Vue, Svelte, Angular, Astro, Prisma, Emmet, HTML/CSS | node, pnpm, bun |
| `backend` | **Java + Spring Boot** (jdtls, Lombok, debug, tests, Spring Boot LS), Kotlin, Go, Rust, Python, C/C++, CMake, SQL (dadbod), Docker, APIs REST/GraphQL (Hurl) | JDK 21, Maven, Gradle, Go, Rust, SQLite, DuckDB, psql, grpcurl, hurl |
| `mobile` | **Flutter** (flutter-tools), **Kotlin/Jetpack Compose**, Java Android, **React Native** (TS + NativeWind), **Swift** (sourcekit + xcodebuild.nvim en macOS) | Flutter, adb, watchman, CocoaPods |
| `data` | **Jupyter en Neovim** (molten), `.ipynb` editables (jupytext), celdas `# %%` como en Spyder, REPL IPython, Quarto, CSV como tabla | kernel `neon-ds` (pandas, polars, numpy, sklearn, seaborn...), JupyterLab, VisiData, Harlequin, DuckDB |
| `devops` | Docker, Terraform, Helm, Ansible, YAML/K8s | terraform, kubectl, helm, k9s, dive |
| `ai` | claudecode.nvim, sidekick.nvim, envío a agentes de Herdr | Claude Code, Codex, Gemini CLI, OpenCode, Herdr, engram, gentle-ai |
| `security` | — | nmap, wireshark/tshark, mtr, gping, doggo, bandwhich, trivy, gitleaks, age, sops, mitmproxy |
| `extra` | PHP, .NET, Ruby, Elixir, Scala, R, Julia, LaTeX | runtimes de esos lenguajes |

Puedes cambiar los perfiles después en `~/.config/neon/settings.json`. Reinicia Neovim para aplicarlos.

```json
{
  "profiles": { "web": true, "backend": true, "mobile": true, "data": true, "devops": true, "ai": true, "extra": false },
  "colorscheme": "solarized-osaka",
  "osaka_style": "vivid",
  "transparent": true,
  "ai": { "claudecode": true, "sidekick": true, "copilot": false, "avante": false },
  "ui": { "discipline": true, "smear_cursor": false, "treesitter_context": true }
}
```

## El flujo de trabajo

```
┌──────────────────────── Herdr (prefix ctrl+b) ────────────────────────┐
│ sidebar: agentes ● working ◉ blocked ✔ done │                         │
│─────────────────────────────────────────────┤  claude / codex /       │
│  nvim  (Solarized Osaka)                    │  opencode               │
│   ;f archivos  ;r grep  \\ buffers          │  (/ide → conectado      │
│   <leader>ah → manda selección al agente    │   a Neovim)             │
│─────────────────────────────────────────────┤                         │
│  shell: git status, tests, servidor         │                         │
└──────────────────────────────────────────────────────────────────────┘
```

1. Abre **Ghostty** (macOS y Linux) o **WezTerm** (cualquier sistema) y escribe `herdr`. Usa un *space* por repo y un *tab* por tarea.
2. `prefix+i` arma el layout IDE: Neovim, un agente y una shell.
3. En el panel del agente corre `claude` y escribe `/ide`. Claude Code queda conectado a Neovim con claudecode.nvim: ve lo que seleccionas y te propone diffs que aceptas con `<leader>aa` o rechazas con `<leader>ad`.
4. Para hablar con cualquier agente desde Neovim:
   - `<leader>ah` envía la selección o el archivo (como `@ruta#L10-20`) al agente de Herdr que elijas, con un mensaje opcional.
   - `<leader>ya` copia una `@mención`, `<leader>yc` copia un bloque de código y `<leader>yd` copia los diagnósticos.
5. Para que varios agentes trabajen en paralelo sin pisarse, usa `wt feature/login`: crea un worktree y entra a él. También puedes usar `prefix+shift+g` en Herdr.
6. Revisa lo que hicieron los agentes con `<leader>gd` (overlay de diff), `<leader>gv` (diff estilo VS Code) y `;g` (lazygit).
7. `aic` genera el mensaje de commit con Claude Code a partir de lo que está en stage.

## Atajos esenciales

`<leader>` = `Espacio` · `<localleader>` = `\` · todos los atajos con `<leader>?` o `;k`. La lista completa está en [docs/KEYMAPS.md](docs/KEYMAPS.md).

| Atajo | Acción | | Atajo | Acción |
|---|---|---|---|---|
| `;f` | buscar archivos | | `ss` / `sv` | split horizontal / vertical |
| `;r` | live grep | | `sh sj sk sl` | moverse entre ventanas |
| `\\` | buffers | | `sf` | explorador oil (flotante) |
| `;;` | reanudar picker | | `te` / `Tab` | nueva tab / siguiente |
| `;e` | diagnósticos | | `<C-j>` | siguiente diagnóstico |
| `;g` | lazygit | | `+` / `-` | incrementar / decrementar |
| `;d` `;q` `;y` | lazydocker · lazysql · yazi | | `<leader>j` | saltar con flash |
| `<leader>ac` | Claude Code | | `<leader>ah` | enviar a agente de Herdr |
| `<leader>at` | agente CLI (sidekick) | | `<leader>ya` | copiar `@ruta#Lx-y` |
| `<leader>gd` | overlay de diff | | `<leader>gv` | diff view |
| `<leader>D` | bases de datos (dadbod) | | `<leader>Rs` | enviar request (archivos `.hurl`) |
| `\c` | ejecutar celda Jupyter | | `\mi` | iniciar kernel |

**Herdr** (prefix `ctrl+b`): `g` lazygit · `e` nvim · `f` yazi lateral · `i` layout IDE · `s` lazysql · `d` lazydocker · `t` terminal popup · `u` ir a agente o sesión · `v` / `-` splits · `h j k l` moverse entre paneles · `z` zoom · `q` detach · `?` ayuda.

## Lenguajes

| Stack | LSP / herramientas | Debug | Tests |
|---|---|---|---|
| Java / Spring Boot | jdtls + Lombok, Spring Boot LS (completado de `application.yml`, beans), organize imports, extract method | java-debug | java-test (`<leader>t`) |
| Kotlin / Jetpack Compose | kotlin-language-server, ktlint | kotlin-debug-adapter | neotest |
| TypeScript / React / RN | vtsls, ESLint, Prettier, Tailwind (NativeWind) | js-debug-adapter | neotest |
| Flutter / Dart | dartls vía flutter-tools (hot reload, dispositivos, DevTools) | Dart DAP | neotest-dart |
| Swift / iOS | sourcekit-lsp, xcodebuild.nvim (build, run, simuladores) | xcodebuild | xcodebuild |
| Python / datos | basedpyright, ruff, venv-selector, molten, jupytext | debugpy | neotest-python |
| Go · Rust · C/C++ | gopls · rust-analyzer (rustaceanvim) · clangd | delve · codelldb | neotest |
| SQL | sqlfluff, vim-dadbod + UI + completado | — | — |
| Docker · Terraform · Helm · YAML · TOML · Markdown | dockerls, compose, hadolint, terraform-ls, helm-ls, yamlls con schemas, taplo, marksman, render-markdown | — | — |

¿Quieres algo más? `:LazyExtras` activa cualquier extra de LazyVim con un toque.

## Data science (Jupyter, Colab, Spyder y PyCharm)

- **Notebooks `.ipynb`** (Jupyter, Google Colab, Kaggle): ábrelos directo con `nvim notebook.ipynb`. jupytext los convierte en un script con celdas `# %%` y al guardar los vuelve a `.ipynb`.
- **Ejecutar como en Spyder o PyCharm**: `\mi` elige el kernel (`neon-ds` ya viene listo), `\c` ejecuta la celda, `\n` ejecuta y avanza, `\A` ejecuta todo y `]x`/`[x` navegan entre celdas. Las salidas aparecen inline. En Ghostty, WezTerm o kitty también ves los gráficos; en Windows se abren en el visor del sistema.
- **Consola IPython** al lado: `\st`. Envías código con `\sc` (celda), `\sl` (línea) o `\ss` (selección).
- **Google Colab**: descarga el `.ipynb` y edítalo aquí. Para usar la GPU de Colab desde Neovim, conecta molten a un servidor Jupyter remoto con `:MoltenInit http://host:8888?token=...`.
- **Explorar datos**: los CSV se ven como tabla (csvview). En la terminal tienes `vd datos.csv` (VisiData), `harlequin` (IDE SQL con DuckDB) y `jupyter lab` cuando quieras la interfaz web.

## Terminal

- **Ghostty** (macOS y Linux) y **WezTerm** (Windows, macOS y Linux) usan la paleta *Neon Osaka*, idéntica a la de Neovim, con transparencia, blur y la fuente **BlexMono Nerd Font**. En Windows Terminal se agregan el perfil *Neon · PowerShell 7* y el esquema de colores sin tocar tu `settings.json`.
- **Herdr**: workspaces de agentes con sesiones persistentes y estados working, blocked y done. Sus atajos abren lazygit, nvim y yazi en el proyecto del panel activo.
- **tmux**: queda para servidores y SSH. Usa el mismo prefix (`C-b`), atajos tipo vim, popups para lazygit, yazi y sesiones, y passthrough de imágenes.
- **Shells**: fish, zsh y bash en Unix; PowerShell 7 en Windows con Terminal-Icons, PSReadLine y PSFzf. Todas usan el mismo prompt de **Starship**, más zoxide, fzf, atuin, eza y bat.
- **CLI modernas**: ripgrep, fd, fzf, bat, eza, zoxide, delta, lazygit, lazydocker, lazysql, yazi, btop, glow, tealdeer, xh, dust, duf, hyperfine, tokei, fastfetch, gh, jq y yq.
- **Funciones**: `y` (yazi y se queda en la carpeta donde saliste), `aic` (commit con IA), `wt` (worktree para un agente), `cpwd` (copia el directorio actual), `ide` (layout de trabajo).

## Mantenimiento

```bash
neon update     # git pull, re-enlaza y sincroniza Neovim
neon sync       # plugins, LSPs y parsers
neon doctor     # revisa herramientas, fuentes y el venv
neon settings   # edita perfiles, IA y UI
```

Para tus ajustes personales sin tocar el repo: `~/.config/fish/conf.d/zz-local.fish`, `~/.config/neon/local.zsh`, `~/.config/neon/profile.local.ps1` y `~/.config/tmux/local.conf`.

## Estructura

```
install.sh · install.ps1           instaladores (Unix / Windows)
bin/                               neon, neon.ps1, ide
packages/Brewfile.*                paquetes por perfil (Homebrew)
scripts/nvim-bootstrap.lua         instala Mason y Treesitter sin abrir la UI
config/
  nvim/                            LazyVim + capa Neon
    lua/neon/                      ajustes, perfiles, agentes/Herdr, celdas Jupyter, cowboy
    lua/plugins/                   ui, editor, lsp, ai, backend, mobile, data, tools
  ghostty/ wezterm/ windows-terminal/
  herdr/                           config Unix/Windows y scripts Node multiplataforma
  tmux/ fish/ zsh/ bash/ powershell/ starship/
  lazygit/ yazi/ bat/ git/
docs/KEYMAPS.md
AGENTS.md                          guía para que tu agente de IA modifique este setup
```

## Problemas comunes

- **Los íconos se ven como cuadrados**: elige *BlexMono Nerd Font* en tu terminal.
- **Treesitter no compila en Windows**: hace falta `gcc` (lo instala Scoop) y el CLI `tree-sitter`. Revisa con `neon doctor` y luego corre `:TSUpdate`.
- **jdtls no arranca**: necesita Java 21 o superior en el `PATH` o en `JAVA_HOME`. `java -version` debe responder.
- **molten dice "No such kernel"**: corre `neon sync`, que registra los remote plugins, y elige `neon-ds` en `\mi`.
- **Claude no aparece conectado**: en el panel de Claude escribe `/ide` y elige *Neovim*.

## Créditos

- [craftzdog/dotfiles](https://github.com/craftzdog/dotfiles) y [Solarized Osaka](https://github.com/craftzdog/solarized-osaka.nvim) de Takuya Matsuyama (devaslife)
- [Gentleman.Dots](https://github.com/Gentleman-Programming/Gentleman.Dots), [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai) y [engram](https://github.com/Gentleman-Programming/engram) de Gentleman Programming
- [fazt/dotfiles](https://github.com/fazt/dotfiles) de Fazt Code, y Alpaca Tech
- [LazyVim](https://github.com/LazyVim/LazyVim), [Herdr](https://herdr.dev) y todos los autores de los plugins

Las configuraciones de este repo están escritas desde cero, inspiradas en esos proyectos. Licencia MIT.
