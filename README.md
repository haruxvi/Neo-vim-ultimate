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

Estética *Solarized Osaka* de craftzdog · base LazyVim · Herdr + Claude Code · backend, móvil, web y data science ·
navegador a elección y teléfono acoplados junto al código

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
2. Instala los runtimes: JDK 25 y 21, Maven y Gradle con **mise** (Scoop en Windows); Rust con rustup (si ya tienes uno, usa el tuyo); Flutter; Python con **uv**.
3. Crea un venv para Neovim (pynvim y Jupyter) y un kernel de datos llamado `neon-ds`.
4. Instala los agentes: Claude Code, Codex, Gemini CLI, OpenCode y **Herdr**.
5. Enlaza las configuraciones. Lo que ya existía se respalda como `*.bak-<fecha>`. En tu `.zshrc`, `$PROFILE` y `.gitconfig` solo agrega una línea, sin reemplazar nada.
6. Sincroniza Neovim: plugins, LSPs con Mason y parsers de Treesitter.

| Opción (`install.sh` / `install.ps1`) | Para qué |
|---|---|
| `--profiles` / `-Profiles` | `web,backend,mobile,data,devops,ai,security,extra`, `ultimate` (todos), o `none` (solo el núcleo: Neovim, terminal y CLI) |
| `--yes` / `-Yes` | sin preguntas |
| `--link-only` / `-LinkOnly` | solo enlazar configs, sin instalar paquetes |
| `--no-packages` / `-NoPackages` | no instalar paquetes |
| `--no-nvim-sync` / `-NoNvimSync` | no sincronizar Neovim |
| `--opsec` / `-Opsec` | activar el [modo OPSEC](#privacidad-y-opsec) (con el perfil `security`, el instalador te lo ofrece) |
| `--only` / `-Only` | solo esos pasos (`packages`, `python`, `links`, `privacy`, `sync`...): lo usa `neon fix` |
| `--shell fish` | (Unix) cambiar la shell por defecto |
| `-SkipAgentIntegrations` | (Windows) no instalar los hooks de Herdr en los agentes |

### Perfiles

| Perfil | Neovim | Terminal |
|---|---|---|
| `web` | vtsls, ESLint, Prettier, Tailwind, Vue, Svelte, Angular, Astro, Prisma, Emmet, HTML/CSS, vista previa en vivo | node, pnpm, bun, carbonyl (navegador en la terminal; macOS/Linux) |
| `backend` | **Java + Spring Boot** (jdtls, Lombok, debug, tests, Spring Boot LS), Kotlin, Go, Rust, Python, C/C++, CMake, SQL (dadbod), Docker, APIs REST/GraphQL (Hurl) | JDK 25 + 21, Maven, Gradle, Go, Rust, SQLite, DuckDB, psql, grpcurl, hurl |
| `mobile` | **Flutter** (flutter-tools), **Kotlin/Jetpack Compose**, Java Android, **React Native** (TS + NativeWind), **Swift/iOS** (sourcekit, xcodebuild.nvim en macOS, **xtool** sin Mac), teléfono acoplado | Flutter, adb, **scrcpy**, **xtool** + Swift + usbmuxd (Linux/WSL), watchman, CocoaPods |
| `data` | **Jupyter en Neovim** (molten), `.ipynb` editables (jupytext), celdas `# %%` y paneles de Spyder (variables, tablas, gráficos), REPL IPython, Quarto, CSV como tabla | kernel `neon-ds` (pandas, polars, numpy, sklearn, seaborn...), JupyterLab, VisiData, Harlequin, DuckDB |
| `devops` | Docker, Terraform, Helm, Ansible, manifiestos de Kubernetes validados en yamlls, contenedores con sus logs (`;D`), compose (`<leader>k`), k9s (`;K`) | terraform, kubectl, helm, k9s, kubectx/kubens, stern, kind, dive |
| `ai` | claudecode.nvim, sidekick.nvim, envío a agentes de Herdr | Claude Code, Codex, Gemini CLI, OpenCode, Herdr, engram, gentle-ai |
| `security` | — | nmap, wireshark/tshark, mtr, gping, doggo, bandwhich, trivy, gitleaks, age, sops, mitmproxy |
| `extra` | PHP, .NET, Ruby, Elixir, Scala, R, Julia, LaTeX, Zig, Typst, Clojure, Solidity, Nix (macOS/Linux) | runtimes de esos lenguajes |
| **`ultimate`** | **todos los perfiles anteriores a la vez**: el IDE completo, con todo a mano | todo lo anterior (más descargas y espacio en disco) |

Puedes cambiar los perfiles después en `~/.config/neon/settings.json`. Reinicia Neovim para aplicarlos.

```json
{
  "profiles": { "web": true, "backend": true, "mobile": true, "data": true, "devops": true, "ai": true, "extra": false },
  "colorscheme": "solarized-osaka",
  "osaka_style": "vivid",
  "transparent": true,
  "ai": { "claudecode": true, "sidekick": true, "copilot": false, "avante": false },
  "ui": { "discipline": true, "smear_cursor": false, "treesitter_context": true, "breadcrumbs": true },
  "browser": { "default": "auto", "side": "right", "width": 40, "tile": true, "profile": "neon", "gx": "tab" },
  "mobile": { "side": "right", "tile": true, "top": true, "android": "scrcpy" }
}
```

`browser.default` acepta `auto` (el del sistema) o `brave`, `chrome`, `chromium`, `edge`, `vivaldi`, `opera`, `operagx`, `arc`, `thorium`, `firefox`, `firefox-dev`, `librewolf`, `zen`, `floorp`, `waterfox`, `mullvad`, `tor`, `safari`, `orion`, `carbonyl`, `browsh`, `w3m` o `lynx`. También lo puedes cambiar con `neon web --default <id>` o `<leader>WB`.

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
8. Mira el resultado sin salir del flujo: `<leader>Wd` abre tu dev server en el navegador acoplado y `<leader>Me` deja el teléfono al lado del código.

## Navegador, teléfono e IDE (lo que hace un VS Code)

Una terminal no puede meter dentro una ventana gráfica (Wave lo logra porque es una app Electron). Neon hace lo mismo que se ve en los videos de VS Code con el simulador al lado: abre **ventanas reales pegadas a un costado de la pantalla** y achica la terminal para que el código quede al lado. `neon web --close` o `neon phone stop` las cierran y devuelven la terminal a su tamaño.

### Navegador a elección (como el bloque web de Wave)

```bash
web 5173                         # tu dev server (puerto, localhost:3000/api, archivo o URL)
web -b librewolf docs.rs         # con otro navegador
web -b tor check.torproject.org  # Tor Browser, Mullvad, Brave --tor, ventanas privadas (--private)
web "como usar useEffect"        # búsqueda (DuckDuckGo, configurable)
web --list · web --servers       # navegadores instalados · dev servers escuchando en localhost
web --close                      # cerrar el acoplado y restaurar la terminal
```

- Detecta **Brave, Chrome, Chromium, Edge, Vivaldi, Opera / GX, Arc, Thorium, Firefox (y Developer Edition), LibreWolf, Zen, Floorp, Waterfox, Mullvad Browser, Tor Browser, Safari y Orion**. Usa los que tengas instalados, con el del sistema por defecto. También funcionan **carbonyl** (Chromium completo dentro de la terminal), browsh, w3m y lynx: se abren en un panel de Herdr, tmux, WezTerm o kitty.
- Los navegadores Chromium se abren con un **perfil de desarrollo aislado**: tu sesión personal queda aparte, y una segunda URL entra como pestaña en la misma ventana. Con `--profile default` usan tu perfil. Firefox, LibreWolf, Zen y similares abren una ventana nueva de tu perfil.
- En Neovim: `<leader>Wo` abre la URL bajo el cursor (o pregunta), `<leader>Wd` lista los dev servers con su `<title>` (Vite, Next, Angular, Spring...), `<leader>Wp` hace la **vista previa en vivo** de HTML, Markdown y SVG, `<leader>Ws` busca la palabra en la web, `<leader>Wt` usa el navegador de terminal. En Herdr es `prefix+shift+o`.

### Teléfono junto al código (Android e iOS)

```bash
phone                 # elegir emulador Android, simulador iOS o teléfono conectado y acoplarlo
phone mirror          # reflejar tu Android real (USB o Wi-Fi) con scrcpy
phone run             # compilar y correr la app del proyecto en ese teléfono (iOS con xtool incluido)
phone build           # solo compilar
phone logs · phone shot · phone stop
```

- **Android**: el emulador arranca sin ventana y **scrcpy** muestra solo el teléfono, siempre visible y acoplado. Con el mouse lo controlas como una pantalla táctil, y sirve igual para un teléfono real. Necesitas un AVD creado en Android Studio (Device Manager). scrcpy y adb los instala el perfil `mobile`. Con `--window` se usa la ventana propia del emulador.
- **iOS** (macOS): arranca el simulador de Xcode y lo pega al costado.
- **iOS sin Mac, con [xtool](https://github.com/xtool-org/xtool)**:
  - El perfil `mobile` lo instala con Swift y usbmuxd en Linux y WSL, y con Homebrew en macOS.
  - Configuración, una sola vez: baja `Xcode.xip` con tu Apple ID en developer.apple.com y corre `xtool setup`.
  - Después: `xtool new MiApp`, y dentro del proyecto `phone run` (o `<leader>Mr`) compila, firma e instala en tu iPhone conectado por USB. `phone build` (`<leader>Mb`) solo compila.
  - En Windows corre dentro de WSL: Neon lo llama por ti, y el iPhone se conecta con `usbipd attach --wsl`.
  - sourcekit-lsp lee la configuración del proyecto desde `.bsp/xtool.json`.
- `phone run` detecta **Flutter, Expo, React Native, Android nativo / Jetpack Compose, Kotlin Multiplatform y Capacitor**. En Neovim: `<leader>Me` teléfono, `<leader>Mr` correr (Flutter usa flutter-tools con hot reload), `<leader>Ml` logs, `<leader>Ms` captura, `<leader>Mx` cerrar. En Herdr es `prefix+m`.

### De VS Code a Neon

| VS Code | Neon |
|---|---|
| Ctrl+P · Ctrl+Shift+P · Ctrl+Shift+F | `Ctrl+P` o `;f` · `<leader>sC` o `:` · `;r` |
| F5 · F9 · F10 · F11 · Shift+F11 · Shift+F5 | iguales (depurador DAP) · `Ctrl+F5` ejecuta una tarea sin depurar |
| F2 · F12 · Shift+F12 · Ctrl+clic | renombrar · definición · referencias · definición |
| Clic derecho | menú con definición, referencias, renombrar, acción de código, formatear, copiar `@mención` y abrir en el navegador |
| Breadcrumbs · Outline · Code lens | barra superior (dropbar, `<leader>;`) · `<leader>cs` · activos |
| Problems · Testing · Terminal | `<leader>xx` · `<leader>t` · `Ctrl+/` |
| Source Control · Merge conflicts | `;g`, `<leader>gv` · *actual / entrante / ambos* con `<leader>gxo` `gxt` `gxb` `gx0` |
| Live Server · Simple Browser · emulador | `<leader>Wp` · `<leader>Wo` · `<leader>Me` |
| Extensiones · Settings | `:Lazy`, `:Mason`, `:LazyExtras` · `neon settings` |

Límites honestos:
- En **GNOME o KDE con Wayland** las apps no pueden mover ventanas de otras. La ventana se abre y la acoplas con `Super+→`. En Hyprland, sway, i3 o niri el gestor la pone al lado solo, y en X11 se usa xdotool.
- En **macOS**, Chromium y Safari se acoplan sin permisos. Firefox y sus derivados, Orion, el simulador de iOS y achicar la terminal necesitan permiso de *Accesibilidad* para tu terminal.
- **Tor Browser** no abre `localhost`, por diseño: todo pasa por Tor.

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
| `;D` | contenedores (shell, logs, puertos) | | `;K` / `<leader>ku` | k9s · docker compose up |
| `<leader>ac` | Claude Code | | `<leader>ah` | enviar a agente de Herdr |
| `<leader>at` | agente CLI (sidekick) | | `<leader>ya` | copiar `@ruta#Lx-y` |
| `<leader>gd` | overlay de diff | | `<leader>gv` | diff view |
| `<leader>D` | bases de datos (dadbod) | | `<leader>Rs` | enviar request (archivos `.hurl`) |
| `\c` | ejecutar celda Jupyter | | `\mi` | iniciar kernel |
| `<leader>Wo` / `<leader>Wd` | navegador acoplado / dev servers | | `<leader>Me` | teléfono junto al código |
| `Ctrl+P` · `F12` · `F2` | abrir archivo · definición · renombrar | | `F5` `F9` `F10` `F11` | depurar como en VS Code |

**Herdr** (prefix `ctrl+b`): `g` lazygit · `e` nvim · `f` yazi lateral · `i` layout IDE · `s` lazysql · `d` lazydocker · `t` terminal popup · `u` ir a agente o sesión · `v` / `-` splits · `h j k l` moverse entre paneles · `z` zoom · `q` detach · `?` ayuda.

## Lenguajes

| Stack | LSP / herramientas | Debug | Tests |
|---|---|---|---|
| Java / Spring Boot | jdtls + Lombok, Spring Boot LS (completado de `application.yml`, beans), organize imports, extract method | java-debug | java-test (`<leader>t`) |
| Kotlin / Jetpack Compose | kotlin-lsp (oficial de JetBrains), ktlint | kotlin-debug-adapter | neotest |
| TypeScript / React / RN | vtsls, ESLint, Prettier, Tailwind (NativeWind) | js-debug-adapter | neotest |
| Flutter / Dart | dartls vía flutter-tools (hot reload al guardar, dispositivos, DevTools, FVM) | Dart DAP | neotest-dart |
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
- **Los paneles de Spyder**: `\v` abre el explorador de variables con nombre, tipo, tamaño y valor. `\V` muestra el DataFrame, array o lista bajo el cursor como tabla en VisiData. `\p` reúne los gráficos de la sesión: cada figura que muestra el kernel queda guardada, como en el panel *Plots*.
- **Google Colab**: descarga el `.ipynb` y edítalo aquí. Para usar la GPU de Colab desde Neovim, conecta molten a un servidor Jupyter remoto con `:MoltenInit http://host:8888?token=...`.
- **Explorar datos**: los CSV se ven como tabla (csvview). En la terminal tienes `vd datos.csv` (VisiData), `harlequin` (IDE SQL con DuckDB) y `jupyter lab` cuando quieras la interfaz web.

## Terminal

- **Ghostty** (macOS y Linux) y **WezTerm** (Windows, macOS y Linux) usan la paleta *Neon Osaka*, idéntica a la de Neovim, con transparencia, blur y la fuente **BlexMono Nerd Font**. En Windows Terminal se agregan el perfil *Neon · PowerShell 7* y el esquema de colores sin tocar tu `settings.json`.
- **Herdr**: workspaces de agentes con sesiones persistentes y estados working, blocked y done. Sus atajos abren lazygit, nvim y yazi en el proyecto del panel activo.
- **tmux**: queda para servidores y SSH. Usa el mismo prefix (`C-b`), atajos tipo vim, popups para lazygit, yazi y sesiones, y passthrough de imágenes.
- **Shells**: fish, zsh y bash en Unix; PowerShell 7 en Windows con Terminal-Icons, PSReadLine y PSFzf. Todas usan el mismo prompt de **Starship**, más zoxide, fzf, atuin, eza y bat.
- **CLI modernas**: ripgrep, fd, fzf, bat, eza, zoxide, delta, lazygit, lazydocker, lazysql, yazi, btop, glow, tealdeer, xh, dust, duf, hyperfine, tokei, fastfetch, gh, jq y yq.
- **Funciones**: `y` (yazi y se queda en la carpeta donde saliste), `aic` (commit con IA), `wt` (worktree para un agente), `cpwd` (copia el directorio actual), `web` (navegador acoplado), `phone` (teléfono acoplado), `ide` (layout de trabajo).

## Mantenimiento

```bash
neon update     # git pull, re-enlaza y sincroniza Neovim
neon sync       # plugins, LSPs y parsers
neon doctor     # herramientas y problemas comunes: qué está bien, qué falla y cómo se arregla
neon fix        # arregla solo los problemas comunes (neon fix --dry-run: qué haría)
neon opsec on   # modo OPSEC (neon opsec: estado · neon opsec off: apagarlo)
neon settings   # edita perfiles, IA, UI, navegador y teléfono
neon web --help # navegador acoplado (alias: web)
neon phone help # teléfono acoplado (alias: phone)
```

Para tus ajustes personales sin tocar el repo: `~/.config/fish/conf.d/zz-local.fish`, `~/.config/neon/local.zsh`, `~/.config/neon/profile.local.ps1` y `~/.config/tmux/local.conf`.

## Estructura

```
install.sh · install.ps1           instaladores (Unix / Windows)
bin/                               neon, neon.ps1, ide
lib/                               neon-web.mjs (navegador), neon-mobile.mjs (teléfono), neon-dock.mjs/.ps1 (acoplar ventanas),
                                   neon-doctor.mjs (neon doctor / neon fix), neon-opsec.mjs (modo OPSEC)
packages/Brewfile.*                paquetes por perfil (Homebrew)
scripts/nvim-bootstrap.lua         instala Mason y Treesitter sin abrir la UI (y repara instalaciones cortadas)
tests/                             suite de Neovim + pruebas de shell/terminal para Windows y Unix
config/
  nvim/                            LazyVim + capa Neon
    lua/neon/                      ajustes, perfiles, agentes/Herdr, celdas Jupyter, navegador, teléfono, conflictos, cowboy
    lua/plugins/                   ui, editor, lsp, ai, backend, mobile, data, tools, ide
  ghostty/ wezterm/ windows-terminal/
  herdr/                           config Unix/Windows y scripts Node multiplataforma
  tmux/ fish/ zsh/ bash/ powershell/ starship/
  lazygit/ yazi/ bat/ git/
docs/KEYMAPS.md
AGENTS.md                          guía para que tu agente de IA modifique este setup
```

## Problemas comunes

**`neon fix` los arregla solo.** Revisa todo, te muestra cada comando antes de correrlo y pregunta una sola vez. Si no quieres tocar nada, `neon fix --dry-run` te muestra qué haría. En Neovim tienes lo mismo con `:NeonFix` y `:checkhealth neon`.

```bash
neon doctor          # qué está bien, qué falla y cómo se arregla
neon fix             # lo arregla
neon fix font java   # solo esos problemas (los nombres salen en neon doctor)
```

| Síntoma | Qué hace `neon fix` |
|---|---|
| Los íconos se ven como cuadrados | Instala *BlexMono Nerd Font*. Si tu terminal no es WezTerm, Ghostty ni Windows Terminal, elígela en sus ajustes |
| `settings.json` con errores | Lo repara y deja un respaldo `.bak`: comas de más, comentarios, comillas simples, `"si"`/`"no"` y perfiles mal escritos (`backed` → `backend`, `ia` → `ai`) |
| Sin resaltado: Treesitter no compila | Instala el compilador de C y el CLI `tree-sitter`, y recompila los parsers |
| jdtls (Java) no arranca | Instala Java 25, que jdtls necesita para correr. Tus proyectos pueden seguir en 17 o 21 |
| molten dice "No such kernel" | Rehace el Python de Neovim y el kernel `neon-ds`, y registra molten |
| Windows: molten y los notebooks no arrancan ("bloqueado por una directiva de Control de aplicaciones") | Smart App Control bloquea el `python.exe` sin firma de los venvs: los rehace desde un Python firmado de python.org (si no tienes uno, instala Python 3.13 con Scoop) |
| Faltan plugins, LSPs o parsers | Instala lo que falte **sin actualizar** nada |
| No copia ni pega con el sistema (Linux/WSL) | Instala `wl-clipboard` o `xclip` |
| El navegador o el teléfono no se acoplan | En macOS abre el panel de *Accesibilidad* para que actives tu terminal. En X11 instala `xdotool` y `wmctrl`. En Wayland (GNOME/KDE) acopla con `Super+←/→` |
| Neovim muy antiguo (el de `apt` es 0.9) | Lo instala o actualiza: LazyVim necesita 0.11.2 o más |
| Tu shell no carga Neon | Vuelve a enlazar las configs (con respaldo) y te pide abrir una terminal nueva |
| Telemetría encendida | La apaga: ver [Privacidad y OPSEC](#privacidad-y-opsec) |

Lo que no se arregla solo, `neon fix` te lo explica:

- **Claude no aparece conectado**: en el panel de Claude escribe `/ide` y elige *Neovim*.
- **Windows dice "An Application Control policy has blocked this file"** (o "bloqueado por la directiva de Device Guard"): es Smart App Control, que bloquea binarios sin firma ni reputación. `neon doctor` te dice cuáles bloquea. `neon fix` recompila los parsers bloqueados, y el binario nuevo suele pasar. Si bloquea un formateador (`gofumpt`, `goimports`...), Neon lo salta con un solo aviso y usa el siguiente. Si bloquea un servidor LSP, como `gopls` (Go), te avisa por qué. Si bloquea WezTerm, usa Windows Terminal con el perfil «Neon · PowerShell 7»: el instalador lo deja listo. Smart App Control no permite excepciones por programa. Puedes convivir con esos bloqueos o desactivarlo en *Seguridad de Windows → Control de aplicaciones*. Revisa antes cómo funciona en tu versión de Windows: en muchas, volver a activarlo exige reinstalar.

## Privacidad y OPSEC

**Telemetría cero por defecto.** Las CLIs reciben sus opt-outs desde `config/privacy.env`, que cargan fish, zsh, bash y PowerShell: Claude Code, gh, Homebrew, .NET, PowerShell, Next, Nuxt, Astro, Angular, Expo, Yarn, Terraform, pip, Hugging Face y más. En Windows además quedan como variables de tu usuario, porque PowerShell las lee antes de cargar el perfil. Lo que no se apaga con una variable lo apagan el instalador y `neon fix privacy`: Homebrew, Go, Flutter/Dart, Gemini CLI, Codex y atuin. Ni Neovim, ni WezTerm, ni Ghostty, ni lazygit, ni Herdr buscan actualizaciones por su cuenta: actualizas con `neon update`.

**Superficie mínima siempre**: modelines apagadas, sin el servidor MCP de Spring Boot, git con `fsckObjects` y `safe.bareRepository`, y los comandos que empiezan con un espacio no quedan en el historial.

**Modo OPSEC**: nada se ejecuta ni sale de tu equipo sin que lo pidas. Se activa con `neon opsec on` o con `--opsec` / `-Opsec` al instalar (el perfil `security` te lo ofrece). `neon opsec` muestra el estado y `neon opsec off` lo apaga.

| Con OPSEC | |
|---|---|
| IA | Apagada (Claude Code, Copilot, sidekick, avante): tu código no sale del equipo |
| Al abrir Neovim | No descarga plugins, LSPs, parsers ni el binario de blink, y no consulta GitHub. `neon sync` sí instala |
| Al abrir un proyecto ajeno | No ejecuta su código: sin `.nvim.lua` (exrc) y sin formatear al guardar. Quedan apagados ESLint, Tailwind, Svelte y Kotlin LSP, que ejecutan configs JS o Gradle. rust-analyzer va sin `build.rs` ni macros, jdtls sin importar Gradle ni Maven, gopls sin bajar módulos y vtsls sin `@types` automáticos. Tampoco se muestran imágenes, porque pasarían por ImageMagick y podrían ser píxeles de rastreo |
| git | Un `.git/config` ajeno no puede ejecutar nada: `GIT_CONFIG_*` fija `core.fsmonitor`, `hooksPath`, `sshCommand`, `pager`, `editor`, los helpers de credenciales y prohíbe `git://` |
| Toolchains y paquetes | `GOTOOLCHAIN=local` y `RUSTUP_AUTO_INSTALL=0`. npm no corre `postinstall`: si lo necesitas, `npm rebuild <paquete>`. Homebrew no se autoactualiza |
| Prompt e historiales | starship sin los módulos que ejecutan el toolchain del proyecto. Sin historial de less, node ni psql (ni de sqlite y python en macOS/Linux) |

Lo que el modo OPSEC no cubre: un `.git/config` ajeno todavía puede pedir otras cosas, como filtros (`filter.*`). En Windows no se fijan los helpers de credenciales, porque Windows no admite variables vacías. Para código realmente hostil, usa una VM o un contenedor.

## Pruebas

El repo trae más de 100 casos de uso real que el CI corre en Ubuntu, macOS y Windows. Abren proyectos de ejemplo y verifican que cada LSP detecte errores de verdad, que formateen y linteen, los atajos, Jupyter de punta a punta, Herdr con un agente simulado y la idempotencia de los instaladores.

```bash
nvim --headless -c "lua dofile([[tests/nvim/neon_spec.lua]])" </dev/null   # Neovim (todos los SO)
bash tests/unix.sh                                                        # shells, tmux, git, Herdr (macOS/Linux)
```

```powershell
pwsh -File tests\windows.ps1                                              # PowerShell, terminal, CLI, Herdr, instalador
```

`NEON_TEST_FILTER=java` corre solo los casos que coinciden (`java|kotlin` para varios) y `NEON_TEST_FAST=1` omite los servidores lentos (jdtls, Kotlin, Dart). En Windows, `NEON_TEST_GUI=1` agrega la prueba que abre Edge de verdad, lo acopla junto a una ventana de prueba y verifica las posiciones al píxel.

## Créditos

- [craftzdog/dotfiles](https://github.com/craftzdog/dotfiles) y [Solarized Osaka](https://github.com/craftzdog/solarized-osaka.nvim) de Takuya Matsuyama (devaslife)
- [Gentleman.Dots](https://github.com/Gentleman-Programming/Gentleman.Dots), [gentle-ai](https://github.com/Gentleman-Programming/gentle-ai) y [engram](https://github.com/Gentleman-Programming/engram) de Gentleman Programming
- [fazt/dotfiles](https://github.com/fazt/dotfiles) de Fazt Code, y Alpaca Tech
- [LazyVim](https://github.com/LazyVim/LazyVim), [Herdr](https://herdr.dev) y todos los autores de los plugins

Las configuraciones de este repo están escritas desde cero, inspiradas en esos proyectos. Licencia MIT.
