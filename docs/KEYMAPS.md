# Atajos de Neon Vim Ultimate

`<leader>` = `Espacio` · `<localleader>` = `\` · `<leader>?` muestra los atajos del buffer · `;k` busca entre todos.
Se suman a los de [LazyVim](https://www.lazyvim.org/keymaps). Donde chocan, gana el de esta tabla.

## Navegación y ventanas (estilo craftzdog)

| Atajo | Acción |
|---|---|
| `ss` / `sv` | split horizontal / vertical |
| `sh` `sj` `sk` `sl` | moverse a la ventana izquierda, abajo, arriba o derecha |
| `<C-w>` + flechas | cambiar el tamaño de la ventana |
| `te` | nueva tab |
| `Tab` / `S-Tab` | tab siguiente / anterior |
| `sf` | explorador oil flotante (`h` sube, `l` abre, `q` cierra). Lo editas como un buffer |
| `<leader>e` | explorador lateral (snacks) |
| `<leader>fy` / `;y` | yazi |
| `<leader>j` | flash jump (salto a cualquier parte de la pantalla) |
| `S` | selección por treesitter (flash) |
| `<leader>h` / `<leader>H` / `<leader>1-9` | harpoon: menú, marcar archivo, ir al archivo N |

## Pickers (`;`)

| Atajo | Acción | Atajo | Acción |
|---|---|---|---|
| `;f` | archivos | `;r` | live grep |
| `\\` | buffers (salta a la ventana donde ya está) | `;;` | reanudar el último picker |
| `;e` | diagnósticos | `;s` | símbolos LSP |
| `;c` | llamadas entrantes (LSP) | `;t` | ayuda |
| `;n` | notificaciones | `;h` | hunks de git |
| `;k` | keymaps | `;g` | lazygit |
| `;d` | lazydocker | `;q` | lazysql |
| `;b` | btop | `;x` | terminal flotante |

## Edición

| Atajo | Acción |
|---|---|
| `x` | borrar un carácter sin copiarlo al registro |
| `<leader>p` / `<leader>P` | pegar el último yank (sin lo que se borró después) |
| `+` / `-` | incrementar o decrementar números, fechas, true/false, `&&`/`||` (dial) |
| `<C-a>` | seleccionar todo |
| `<C-n>` | multicursor (vim-visual-multi) |
| `gsa` `gsd` `gsr` | agregar, borrar o reemplazar "surround" |
| `<leader>cr` | renombrar con preview (inc-rename) |
| `<leader>ca` | code actions |
| `<leader>cf` | formatear |
| `<leader>i` | mostrar u ocultar inlay hints |
| `<C-j>` | siguiente diagnóstico (con flotante) |
| `<leader>cj` | package.json flotante |
| `<leader>bh` | cerrar buffers ocultos |
| `<leader>z` | modo zen |
| `:ToggleFormatter` | activar o desactivar format-on-save en el buffer |

## Git y revisión de código de agentes

| Atajo | Acción |
|---|---|
| `;g` / `<leader>gg` | lazygit |
| `<leader>gd` | overlay de diff dentro del buffer (mini.diff) |
| `<leader>gv` | diff view estilo VS Code (codediff) |
| `<leader>gV` | historial del archivo |
| `<leader>gb` / `<leader>gB` | blame de la línea (popup) / blame del buffer |
| `<leader>gy` / `<leader>gY` | copiar / abrir el permalink (GitHub/GitLab) con rango de líneas |
| `]h` / `[h` | hunk siguiente / anterior |
| `<leader>ghs` / `<leader>ghr` | stage / reset del hunk |
| `<leader>gi` / `<leader>gp` | issues / PRs de GitHub (octo, requiere `gh auth login`) |

## IA y agentes

| Atajo | Acción |
|---|---|
| `<leader>ac` | abrir o cerrar Claude Code (claudecode.nvim) |
| `<leader>af` | enfocar Claude |
| `<leader>ar` / `<leader>aC` | retomar / continuar la sesión |
| `<leader>am` | elegir modelo |
| `<leader>ab` | agregar el buffer al contexto |
| `<leader>as` | enviar la selección (visual) o el archivo (en el explorador) |
| `<leader>aa` / `<leader>ad` | aceptar / rechazar el diff propuesto |
| `<leader>at` / `<C-.>` | agente CLI (sidekick) |
| `<leader>aS` | elegir agente CLI instalado |
| `<leader>ao` `<leader>ax` `<leader>ag` | OpenCode · Codex · Gemini |
| `<leader>ap` | biblioteca de prompts (sidekick) |
| `<leader>aw` / `<leader>aF` / `<leader>av` | enviar "esto", el archivo o la selección al agente CLI |
| `<leader>ah` | **enviar a un agente de Herdr** (otro panel) con un mensaje opcional |
| `<leader>aH` | enviar al último agente de Herdr |
| `<leader>al` | estado de los agentes de Herdr |
| `<leader>yf` / `<leader>yp` | copiar la ruta relativa / absoluta con `#Llínea` |
| `<leader>ya` | copiar una `@mención` (`@src/app.ts#L10-20`) |
| `<leader>yc` | copiar la selección como bloque de código con ruta y líneas |
| `<leader>yd` | copiar los diagnósticos de la línea (para pegárselos al agente) |

Con Claude Code corriendo en un panel de Herdr, escribe `/ide` y conéctalo a Neovim.

## Backend

| Atajo | Acción |
|---|---|
| `<leader>D` | interfaz de bases de datos (vim-dadbod-ui) |
| `<leader>Rs` | enviar el request bajo el cursor o la selección (archivos `.hurl`, con Hurl) |
| `<leader>RA` / `<leader>Re` | enviar todo el archivo / ejecutar hasta esta entrada |
| `<leader>Rv` / `<leader>Rm` | modo verbose / resultado en split o popup |
| `<leader>co` | organizar imports (Java) |
| `<leader>cxv` / `<leader>cxc` / `<leader>cxm` | extraer variable, constante o método (Java) |
| `<leader>tt` `<leader>tr` `<leader>tT` | tests: archivo, el más cercano, todos (neotest) |
| `<leader>db` / `<leader>dc` | breakpoint / continuar (DAP) |
| `<leader>ow` / `<leader>oo` | tareas: lista / ejecutar (overseer) |

## Móvil

| Atajo | Acción |
|---|---|
| `<leader>Fr` | Flutter run |
| `<leader>Fh` / `<leader>FR` | hot reload / hot restart |
| `<leader>Fd` / `<leader>Fe` | dispositivos / emuladores |
| `<leader>Ft` / `<leader>Fl` / `<leader>Fo` | DevTools · logs · árbol de widgets |
| `<leader>Xb` `<leader>Xr` `<leader>Xt` | Xcode: build · build & run · tests (macOS) |
| `<leader>Xd` | elegir simulador iOS |

## Data science (`\` = localleader)

| Atajo | Acción |
|---|---|
| `\mi` | iniciar el kernel Jupyter (`neon-ds` u otro) |
| `\c` / `\n` | ejecutar la celda / ejecutar y avanzar |
| `\a` / `\A` | ejecutar las celdas de arriba / todo |
| `\l` / `\e` / `\r` (visual) | ejecutar la línea / un operador / la selección |
| `\rr` | re-ejecutar la celda |
| `\o` / `\h` | entrar a la salida / ocultarla |
| `\x` / `\R` | interrumpir / reiniciar el kernel |
| `\b` | abrir la salida HTML en el navegador |
| `\E` | exportar las salidas a `.ipynb` |
| `\N` | nueva celda |
| `]x` / `[x` | celda siguiente / anterior |
| `\st` | consola IPython (iron) |
| `\sc` `\sl` `\ss` | enviar celda, línea o selección a la consola |

## Herdr (prefix `ctrl+b`)

| Tecla | Acción | Tecla | Acción |
|---|---|---|---|
| `g` | lazygit | `e` | nvim en el proyecto |
| `f` | yazi lateral (toggle) | `i` | layout IDE |
| `s` | lazysql | `d` | lazydocker |
| `t` | terminal popup | `u` | ir a un agente o terminal |
| `c` | nueva tab | `n` / `p` | tab siguiente / anterior |
| `v` · `\|` | split a la derecha | `-` · `_` | split abajo |
| `h j k l` | moverse entre paneles | `;` | último panel |
| `z` | zoom | `x` | cerrar panel |
| `r` | modo resize | `[` | copy mode |
| `b` | sidebar | `w` | workspaces |
| `shift+g` | nuevo worktree | `alt+g` / `alt+d` | abrir / quitar worktree |
| `q` | detach (todo sigue corriendo) | `?` | ayuda |

## tmux (prefix `C-b`)

`|` `\` `-` splits · `h j k l` moverse · `H J K L` cambiar tamaño · `g` lazygit · `y` yazi · `f` sesiones (fzf) · `i` layout IDE · `r` recargar
