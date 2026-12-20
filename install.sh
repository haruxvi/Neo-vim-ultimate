#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  Neon Vim Ultimate · instalador para macOS, Linux y WSL
#
#  curl -fsSL https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.sh | bash
#  ./install.sh --profiles web,backend,data --yes
#
#  Perfiles: web backend mobile data devops ai security extra   (o "ultimate": todos)
#  Opciones: --yes  --no-packages  --no-gui  --no-nvim-sync  --link-only  --opsec
#            --shell fish|zsh|bash|keep  --dir RUTA  --help
#            --only PASO[,PASO]  solo esos pasos (lo usa `neon fix`): prereqs packages runtimes
#                                xtool fonts python ai privacy links opsec sync
# ─────────────────────────────────────────────────────────────────────────────
set -Eeuo pipefail

NEON_REPO="${NEON_REPO:-https://github.com/haruxvi/Neo-vim-ultimate.git}"
NEON_BRANCH="${NEON_BRANCH:-main}"
NEON_DIR="${NEON_DIR:-$HOME/.neon-vim}"
ALL_PROFILES="web backend mobile data devops ai security extra"
DEFAULT_PROFILES="web backend mobile data devops ai security"
ORIG_ARGS=("$@")

PROFILES=""
PROFILES_EXPLICIT=0
ASSUME_YES=0
DO_PACKAGES=1
DO_GUI=1
DO_SYNC=1
LINK_ONLY=0
ONLY=""
OPSEC=0
LOGIN_SHELL=""
TS="$(date +%Y%m%d-%H%M%S)"

c_cyan=$'\e[36m' c_mag=$'\e[35m' c_yel=$'\e[33m' c_red=$'\e[31m' c_grn=$'\e[32m' c_dim=$'\e[2m' c_rst=$'\e[0m'
info() { printf '%s▸%s %s\n' "$c_cyan" "$c_rst" "$*"; }
ok() { printf '%s✔%s %s\n' "$c_grn" "$c_rst" "$*"; }
warn() { printf '%s!%s %s\n' "$c_yel" "$c_rst" "$*" >&2; }
die() { printf '%s✘%s %s\n' "$c_red" "$c_rst" "$*" >&2; exit 1; }
step() { printf '\n%s━━ %s %s\n' "$c_mag" "$*" "$c_rst"; }
has() { command -v "$1" >/dev/null 2>&1; }

usage() {
  sed -n '2,13p' "${BASH_SOURCE[0]:-$0}" 2>/dev/null | sed 's/^# \{0,1\}//' || true
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profiles) PROFILES="${2:-}"; PROFILES_EXPLICIT=1; shift 2 ;;
    --profiles=*) PROFILES="${1#*=}"; PROFILES_EXPLICIT=1; shift ;;
    -y | --yes) ASSUME_YES=1; shift ;;
    --no-packages) DO_PACKAGES=0; shift ;;
    --no-gui) DO_GUI=0; shift ;;
    --no-nvim-sync) DO_SYNC=0; shift ;;
    --link-only) LINK_ONLY=1; DO_PACKAGES=0; DO_SYNC=0; shift ;;
    --only) ONLY="${2:-}"; shift 2 ;;
    --only=*) ONLY="${1#*=}"; shift ;;
    --opsec) OPSEC=1; shift ;;
    --shell) LOGIN_SHELL="${2:-}"; shift 2 ;;
    --dir) NEON_DIR="${2:-}"; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    *) die "Opción desconocida: $1 (usa --help)" ;;
  esac
done

# ── Prompts (funcionan también con curl | bash) ───────────────────────────────
TTY=/dev/tty
can_prompt() { [[ $ASSUME_YES -eq 0 ]] && { : >"$TTY"; } 2>/dev/null; }
ask() {
  local q="$1" def="${2:-y}" ans hint="S/n"
  [[ $def == n ]] && hint="s/N"
  if ! can_prompt; then [[ $def == y ]]; return; fi
  printf '%s?%s %s [%s] ' "$c_yel" "$c_rst" "$q" "$hint" >"$TTY"
  read -r ans <"$TTY" || ans=""
  ans="${ans:-$def}"
  [[ $ans =~ ^[sSyY] ]]
}

# ── Sistema ───────────────────────────────────────────────────────────────────
OS="$(uname -s)"
ARCH="$(uname -m)"
IS_WSL=0
DISTRO=""
case "$OS" in
  Darwin) OS=macos ;;
  Linux)
    OS=linux
    grep -qi microsoft /proc/version 2>/dev/null && IS_WSL=1
    [[ -r /etc/os-release ]] && DISTRO="$(. /etc/os-release && echo "${ID:-}")"
    ;;
  *) die "Sistema no soportado: $OS. En Windows usa install.ps1" ;;
esac
[[ $IS_WSL -eq 1 ]] && DO_GUI=0

SUDO=""
if [[ $EUID -ne 0 ]] && has sudo; then SUDO="sudo"; fi

PKG=""
if [[ $OS == linux ]]; then
  if has apt-get; then PKG=apt
  elif has dnf; then PKG=dnf
  elif has pacman; then PKG=pacman
  elif has zypper; then PKG=zypper
  fi
fi

linux_install() {
  case "$PKG" in
    apt) $SUDO apt-get update -qq && $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@" ;;
    dnf) $SUDO dnf install -y -q "$@" ;;
    pacman) $SUDO pacman -Sy --needed --noconfirm "$@" ;;
    zypper) $SUDO zypper --non-interactive install "$@" ;;
    *) warn "No reconozco el gestor de paquetes; instala a mano: $*"; return 1 ;;
  esac
}

base_prereqs() {
  step "Prerrequisitos del sistema"
  if [[ $OS == macos ]]; then
    if ! xcode-select -p >/dev/null 2>&1; then
      info "Instalando Xcode Command Line Tools (acepta el diálogo)..."
      xcode-select --install || true
      until xcode-select -p >/dev/null 2>&1; do sleep 5; done
    fi
    ok "Xcode CLT"
    return
  fi
  [[ -n ${NEON_PREREQS_DONE:-} ]] && return 0
  case "$PKG" in
    apt) linux_install build-essential curl git file procps unzip zip xz-utils ca-certificates fontconfig zsh || warn "apt falló" ;;
    dnf) $SUDO dnf group install -y development-tools >/dev/null 2>&1 || true
         linux_install gcc gcc-c++ make curl git file procps-ng unzip zip xz ca-certificates fontconfig zsh || warn "dnf falló" ;;
    pacman) linux_install base-devel curl git file procps-ng unzip zip xz ca-certificates fontconfig zsh || warn "pacman falló" ;;
    zypper) $SUDO zypper --non-interactive install -t pattern devel_basis || true
            linux_install curl git file procps unzip zip xz ca-certificates fontconfig zsh || warn "zypper falló" ;;
    *) warn "Gestor de paquetes desconocido: asegúrate de tener git, curl, gcc y make" ;;
  esac
  export NEON_PREREQS_DONE=1
  ok "Paquetes base"
}

# ── Repo ──────────────────────────────────────────────────────────────────────
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
if [[ -n $SCRIPT_DIR && -d "$SCRIPT_DIR/config/nvim" ]]; then
  NEON_HOME="$SCRIPT_DIR"
else
  [[ $DO_PACKAGES -eq 1 ]] && base_prereqs
  has git || die "Necesito git para clonar el repo"
  if [[ -d "$NEON_DIR/.git" ]]; then
    info "Actualizando $NEON_DIR"
    git -C "$NEON_DIR" pull --ff-only || warn "No pude actualizar (sigo con la copia local)"
  else
    info "Clonando $NEON_REPO → $NEON_DIR"
    git clone --filter=blob:none -b "$NEON_BRANCH" "$NEON_REPO" "$NEON_DIR"
  fi
  exec bash "$NEON_DIR/install.sh" ${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}
fi
export NEON_HOME

# ── Perfiles ──────────────────────────────────────────────────────────────────
# "ultimate" (o all / todo / full) = todos los perfiles a la vez: el IDE completo
expand_profiles() {
  local p out=""
  for p in ${1//,/ }; do
    case "$p" in
      ultimate | all | todo | full) out="$out $ALL_PROFILES ultimate" ;;
      *) out="$out $p" ;;
    esac
  done
  printf '%s' "${out# }"
}

choose_profiles() {
  if [[ -n $PROFILES ]]; then
    PROFILES="$(expand_profiles "$PROFILES")"
    return
  fi
  PROFILES="$DEFAULT_PROFILES"
  if [[ -z $ONLY ]] && can_prompt; then
    cat >"$TTY" <<EOF

${c_cyan}Perfiles disponibles${c_rst}
  web       TS/JS, React, Vue, Svelte, Angular, Astro, Tailwind, Prisma
  backend   Java/Spring Boot, Kotlin, Go, Rust, Python, C/C++, SQL, Docker, REST
  mobile    React Native, Flutter/Dart, Kotlin/Compose, Swift/iOS (Xcode en macOS, xtool en Linux/WSL)
  data      Python + Jupyter (molten/jupytext), pandas/polars/sklearn, DuckDB, VisiData
  devops    Terraform, Kubernetes, Helm, Ansible
  ai        Claude Code, Codex, Gemini CLI, OpenCode, Herdr, engram, gentle-ai
  security  nmap, wireshark/tshark, mtr, trivy, gitleaks, age, sops, mitmproxy
  extra     PHP, .NET, Ruby, Elixir, Scala, R, Julia, LaTeX, Zig, Typst, Clojure, Solidity, Nix
  ${c_grn}ultimate  TODOS los anteriores a la vez: el IDE completo, todo a mano (más descargas y espacio)${c_rst}
${c_dim}Enter = ${DEFAULT_PROFILES}${c_rst}
EOF
    printf '%s?%s Perfiles (ej: web,backend,ai | ultimate): ' "$c_yel" "$c_rst" >"$TTY"
    local ans=""
    read -r ans <"$TTY" || true
    if [[ -n $ans ]]; then
      PROFILES_EXPLICIT=1
      PROFILES="$(expand_profiles "$ans")"
    fi
  fi
}
has_profile() { [[ " $PROFILES " == *" $1 "* ]]; }

# ── Homebrew ──────────────────────────────────────────────────────────────────
load_brew() {
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
    if [[ -x $b ]]; then eval "$("$b" shellenv)"; return 0; fi
  done
  return 1
}

ensure_brew() {
  has brew || load_brew || true
  if ! has brew; then
    step "Homebrew"
    [[ -n $SUDO ]] && { $SUDO -v || die "Se necesita sudo para instalar Homebrew"; }
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    load_brew || die "Homebrew no quedó disponible"
  fi
  export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ANALYTICS=1
  brew analytics off >/dev/null 2>&1 || true # persistente: también fuera de las shells de Neon
  ok "Homebrew $(brew --version | head -1 | awk '{print $2}')"
}

bundle() {
  local file="$NEON_HOME/packages/$1"
  [[ -f $file ]] || return 0
  info "brew bundle ($1)"
  # Homebrew ya no instala fórmulas de taps de terceros sin `brew trust`: solo las que pide este Brewfile
  local formula
  for formula in $(sed -n 's|^brew "\([^"/]*/[^"/]*/[^"/]*\)".*|\1|p' "$file"); do
    brew trust --formula "$formula" >/dev/null 2>&1 || true
  done
  brew bundle --file="$file" --no-upgrade || warn "Algunos paquetes de $1 fallaron (continúo)"
}

install_packages() {
  ensure_brew
  step "Paquetes (Homebrew)"
  bundle Brewfile.core
  [[ $OS == macos && $DO_GUI -eq 1 ]] && bundle Brewfile.macos
  has_profile web && { brew install pnpm >/dev/null 2>&1 || true; brew install oven-sh/bun/bun >/dev/null 2>&1 || true; }
  # carbonyl: Chromium completo DENTRO de la terminal (neon web -b carbonyl · <leader>Wt en Neovim)
  has_profile web && has npm && { npm install -g --silent carbonyl >/dev/null 2>&1 || warn "carbonyl"; }
  has_profile backend && { bundle Brewfile.backend; brew install go >/dev/null 2>&1 || warn "go"; }
  has_profile data && bundle Brewfile.data
  [[ $OS == macos ]] && has_profile data && bundle Brewfile.macos-data
  has_profile devops && bundle Brewfile.devops
  has_profile ai && bundle Brewfile.ai
  has_profile security && bundle Brewfile.security
  [[ $OS == macos ]] && has_profile mobile && bundle Brewfile.macos-mobile
  if has_profile mobile; then
    # scrcpy: el teléfono (emulador o real) acoplado junto al código → neon phone
    brew install scrcpy >/dev/null 2>&1 || warn "scrcpy"
    if [[ $OS == macos ]]; then
      brew install --cask android-platform-tools >/dev/null 2>&1 || warn "android-platform-tools (adb)"
    elif ! has adb; then
      if [[ $PKG == apt ]]; then linux_install adb; else linux_install android-tools; fi || warn "adb"
    fi
  fi
  if has_profile extra; then
    brew install php composer ruby elixir r julia dotnet >/dev/null 2>&1 || warn "Algún paquete de 'extra' falló"
  fi
  ok "Paquetes instalados"
}

install_runtimes() {
  step "Runtimes (mise / rustup / flutter)"
  if has mise && { has_profile backend || has_profile mobile; }; then
    # JDK 25 por defecto (jdtls lo necesita para ejecutarse) + JDK 21 para proyectos que lo pidan
    mise use -g --yes java@temurin-25 maven@latest gradle@latest || warn "mise: java/maven/gradle"
    mise install --yes java@temurin-21 >/dev/null 2>&1 || warn "mise: java 21"
    ok "JDK 25 + 21 (Temurin), Maven y Gradle vía mise"
  fi
  if has_profile backend && ! has rustup && ! [[ -x "$HOME/.cargo/bin/rustup" ]]; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile default || warn "rustup"
  fi
  local rup
  rup="$(command -v rustup 2>/dev/null || echo "$HOME/.cargo/bin/rustup")" # el de Homebrew o el de rustup.rs
  if has_profile backend && [[ -x $rup ]]; then
    # el rustup de Homebrew no trae toolchain: sin una por defecto no hay cargo ni rust-analyzer
    "$rup" default >/dev/null 2>&1 || "$rup" default stable >/dev/null 2>&1 || warn "rustup default stable"
    "$rup" component add rust-analyzer rust-src >/dev/null 2>&1 && ok "Rust + rust-analyzer" || warn "rust-analyzer"
  fi
  if has_profile mobile && [[ $OS == linux ]] && ! has flutter; then
    local fl="$HOME/.local/share/flutter"
    if [[ ! -d $fl ]]; then
      info "Clonando Flutter stable (~1 GB)..."
      git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$fl" || warn "flutter"
    fi
    mkdir -p "$HOME/.local/bin"
    ln -sf "$fl/bin/flutter" "$HOME/.local/bin/flutter"
    ln -sf "$fl/bin/dart" "$HOME/.local/bin/dart"
  fi
  # Flutter en Linux: lo que pide `flutter doctor` para compilar apps de escritorio (WSL las abre con WSLg)
  if has_profile mobile && [[ $OS == linux ]]; then
    case "$PKG" in
      apt) linux_install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev ;;
      dnf) linux_install clang cmake ninja-build pkgconf-pkg-config gtk3-devel xz-devel libstdc++-devel ;;
      pacman) linux_install clang cmake ninja pkgconf gtk3 xz ;;
      zypper) linux_install clang cmake ninja pkg-config gtk3-devel xz-devel libstdc++-devel ;;
    esac || warn "Dependencias de Flutter para Linux (escritorio)"
  fi
  if [[ $OS == macos ]] && has_profile mobile && [[ $DO_GUI -eq 1 ]]; then
    if [[ ! -d "/Applications/Android Studio.app" ]] && ask "¿Instalar Android Studio (SDK + emulador, ~3 GB)?" n; then
      brew install --cask android-studio || warn "android-studio"
    fi
  fi
}

# xtool (github.com/xtool-org/xtool): compila, firma e instala apps de iOS con SwiftPM en
# Linux y WSL, sin Xcode. En macOS convive con Xcode. Una vez: `xtool setup` (Apple ID y
# Xcode.xip, que se baja con tu cuenta en developer.apple.com).
install_xtool() {
  has_profile mobile || return 0
  step "iOS sin Xcode: xtool"
  if [[ $OS == macos ]]; then
    has xtool || brew install xtool-org/tap/xtool >/dev/null 2>&1 || warn "xtool (brew install xtool-org/tap/xtool)"
    has xtool && ok "xtool"
    return 0
  fi
  if ! has swift && ! [[ -x "$HOME/.local/share/swiftly/bin/swift" ]]; then
    info "Swift con swiftly, el instalador oficial de swift.org (~1 GB)..."
    local tmp
    tmp="$(mktemp -d)"
    if curl -fsSL "https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz" -o "$tmp/swiftly.tar.gz" &&
      tar -xzf "$tmp/swiftly.tar.gz" -C "$tmp" &&
      "$tmp/swiftly" init --assume-yes --quiet-shell-followup </dev/null >/dev/null 2>&1; then
      ok "Swift (swiftly)"
    else
      warn "Swift: instálalo con swiftly (https://swift.org/install/linux) y vuelve a correr el instalador"
    fi
    rm -rf "$tmp"
  fi
  # usbmuxd vive en /usr/sbin, que no siempre está en el PATH de un usuario normal
  if ! has usbmuxd && [[ ! -x /usr/sbin/usbmuxd && ! -x /sbin/usbmuxd ]]; then
    if [[ $PKG == pacman ]]; then linux_install usbmuxd libimobiledevice; else linux_install usbmuxd libimobiledevice-utils; fi || warn "usbmuxd"
  fi
  local dir="$HOME/.local/share/neon/xtool"
  mkdir -p "$dir" "$HOME/.local/bin"
  if [[ ! -x $dir/xtool.AppImage ]]; then
    if curl -fsSL "https://github.com/xtool-org/xtool/releases/latest/download/xtool-$(uname -m).AppImage" -o "$dir/xtool.AppImage.part"; then
      mv "$dir/xtool.AppImage.part" "$dir/xtool.AppImage" && chmod +x "$dir/xtool.AppImage"
    else
      rm -f "$dir/xtool.AppImage.part"
      warn "xtool: no pude descargar el AppImage"
      return 0
    fi
  fi
  # Lanzador: sin libfuse2 (WSL, contenedores, distros nuevas) el AppImage se extrae al vuelo
  cat >"$HOME/.local/bin/xtool" <<EOF
#!/bin/sh
img="$dir/xtool.AppImage"
if { ldconfig -p 2>/dev/null || /sbin/ldconfig -p 2>/dev/null; } | grep -q 'libfuse.so.2'; then exec "\$img" "\$@"; fi
APPIMAGE_EXTRACT_AND_RUN=1 exec "\$img" "\$@"
EOF
  chmod +x "$HOME/.local/bin/xtool"
  ok "xtool · falta una sola vez: xtool setup (Apple ID + Xcode.xip)"
  [[ $IS_WSL -eq 1 ]] && info "WSL: conecta el iPhone desde Windows con usbipd (winget install usbipd; usbipd attach --wsl --busid <id>)"
  return 0
}

install_python() {
  has uv || { warn "uv no está instalado; omito entornos Python"; return 0; }
  step "Python (uv): provider de Neovim + kernel de datos"
  local data="${XDG_DATA_HOME:-$HOME/.local/share}/neon"
  mkdir -p "$data"
  uv venv --allow-existing --python 3.12 "$data/venv" >/dev/null
  uv pip install --python "$data/venv/bin/python" -q pynvim jupyter_client ipykernel jupytext nbformat pyperclip pillow requests websocket-client
  # molten necesita que exista el runtime dir de Jupyter (no lo crea)
  "$data/venv/bin/python" -c "import os; from jupyter_core.paths import jupyter_runtime_dir as d; os.makedirs(d(), exist_ok=True)" 2>/dev/null || true
  ok "venv de Neovim: $data/venv"
  if has_profile data; then
    uv venv --allow-existing --python 3.12 "$data/ds" >/dev/null
    uv pip install --python "$data/ds/bin/python" -q ipykernel ipython ipywidgets pandas numpy scipy matplotlib seaborn \
      scikit-learn statsmodels polars pyarrow duckdb openpyxl plotly tqdm
    # PYTHONSTARTUP: los paneles de Spyder (variables, tablas y gráficos) desde que arranca el kernel
    "$data/ds/bin/python" -m ipykernel install --user --name neon-ds --display-name "Python (Neon DS)" \
      --env PYTHONSTARTUP "$NEON_HOME/config/jupyter/neon_spyder.py" >/dev/null
    uv tool install -q jupyterlab || true
    uv tool install -q visidata || true
    uv tool install -q harlequin || true
    ok "Kernel Jupyter 'neon-ds' + JupyterLab + VisiData + Harlequin"
  fi
  # mitmproxy dejó de ser fórmula de Homebrew (en macOS es cask): con uv sirve igual en macOS y Linux
  if has_profile security; then uv tool install -q mitmproxy && ok "mitmproxy" || warn "mitmproxy"; fi
}

install_ai() {
  has_profile ai || return 0
  step "IA agéntica"
  if ! has claude; then
    info "Instalando Claude Code (instalador oficial)"
    curl -fsSL https://claude.ai/install.sh | bash || warn "Claude Code"
  fi
  if has npm; then
    npm install -g --silent @openai/codex @google/gemini-cli opencode-ai >/dev/null 2>&1 || warn "npm: codex/gemini/opencode"
  fi
  if has herdr && ask "¿Instalar integraciones de Herdr (hooks de estado/sesión) para los agentes detectados?" y; then
    local a
    for a in claude codex opencode; do
      has "$a" && { herdr integration install "$a" >/dev/null 2>&1 && ok "herdr ↔ $a" || warn "herdr integration $a"; }
    done
  fi
  ok "Agentes: claude, codex, gemini, opencode · orquestador: herdr"
}

install_fonts_linux() {
  [[ $OS == linux && $IS_WSL -eq 0 && $DO_GUI -eq 1 ]] || return 0
  local dir="$HOME/.local/share/fonts/NerdFonts"
  if compgen -G "$dir/BlexMono*" >/dev/null; then return 0; fi
  step "Nerd Fonts"
  mkdir -p "$dir"
  local tmp f
  tmp="$(mktemp -d)"
  for f in IBMPlexMono JetBrainsMono NerdFontsSymbolsOnly; do
    curl -fsSL -o "$tmp/$f.tar.xz" "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$f.tar.xz" &&
      tar -xJf "$tmp/$f.tar.xz" -C "$dir" || warn "fuente $f"
  done
  rm -rf "$tmp"
  has fc-cache && fc-cache -f "$dir" >/dev/null
  ok "BlexMono / JetBrainsMono Nerd Font"
}

install_ghostty_linux() {
  [[ $OS == linux && $DO_GUI -eq 1 ]] || return 0
  has ghostty && return 0
  step "Ghostty"
  case "$DISTRO" in
    arch | endeavouros | manjaro | cachyos) linux_install ghostty || warn "ghostty" ;;
    fedora) { $SUDO dnf copr enable -y scottames/ghostty && $SUDO dnf install -y ghostty; } || warn "ghostty" ;;
    opensuse*) linux_install ghostty || warn "ghostty" ;;
    *) if has snap; then $SUDO snap install ghostty --classic || warn "ghostty"; else
         warn "Instala Ghostty a mano: https://ghostty.org/docs/install/binary (o usa WezTerm)"; fi ;;
  esac
}

# ── Enlaces ───────────────────────────────────────────────────────────────────
link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ -L $dst ]]; then
    [[ "$(readlink "$dst")" == "$src" ]] && return 0
    rm -f "$dst"
  elif [[ -e $dst ]]; then
    mv "$dst" "$dst.bak-$TS"
    warn "Respaldo: $dst.bak-$TS"
  fi
  ln -s "$src" "$dst"
  ok "${dst/#$HOME/~}"
}

append_once() {
  local file="$1" line="$2"
  touch "$file"
  grep -qF "# neon-vim-ultimate" "$file" || printf '\n%s  # neon-vim-ultimate\n' "$line" >>"$file"
}

link_configs() {
  step "Enlazando configuraciones"
  local C="$NEON_HOME/config" X="${XDG_CONFIG_HOME:-$HOME/.config}"
  if [[ -e "$X/nvim" && ! -L "$X/nvim" ]]; then
    local d
    for d in "${XDG_DATA_HOME:-$HOME/.local/share}/nvim" "${XDG_STATE_HOME:-$HOME/.local/state}/nvim" "${XDG_CACHE_HOME:-$HOME/.cache}/nvim"; do
      [[ -e $d ]] && mv "$d" "$d.bak-$TS" && warn "Respaldo: $d.bak-$TS"
    done
  fi
  link "$C/nvim" "$X/nvim"
  link "$C/ghostty/config" "$X/ghostty/config"
  link "$C/ghostty/themes/neon-osaka" "$X/ghostty/themes/neon-osaka"
  link "$C/wezterm/wezterm.lua" "$X/wezterm/wezterm.lua"
  link "$C/tmux/tmux.conf" "$X/tmux/tmux.conf"
  link "$C/starship/starship.toml" "$X/starship.toml"
  link "$C/lazygit/config.yml" "$X/lazygit/config.yml"
  [[ $OS == macos ]] && link "$C/lazygit/config.yml" "$HOME/Library/Application Support/lazygit/config.yml"
  link "$C/yazi/yazi.toml" "$X/yazi/yazi.toml"
  link "$C/yazi/theme.toml" "$X/yazi/theme.toml"
  link "$C/bat/config" "$X/bat/config"
  link "$C/herdr/config.toml" "$X/herdr/config.toml"
  link "$C/herdr/scripts" "$X/herdr/scripts"
  link "$C/fish/neon.fish" "$X/fish/conf.d/neon.fish"
  local f
  for f in "$NEON_HOME"/bin/*; do
    [[ $f == *.ps1 ]] && continue
    chmod +x "$f"
    link "$f" "$HOME/.local/bin/$(basename "$f")"
  done
  append_once "$HOME/.zshrc" "[ -r \"$C/zsh/neon.zsh\" ] && source \"$C/zsh/neon.zsh\""
  append_once "$HOME/.bashrc" "[ -r \"$C/bash/neon.bash\" ] && source \"$C/bash/neon.bash\""
  if has git && ! git config --global --get-all include.path 2>/dev/null | grep -qF "$C/git/neon.gitconfig"; then
    git config --global --add include.path "$C/git/neon.gitconfig"
    ok ".gitconfig incluye neon.gitconfig (delta, alias)"
  fi
  has bat && bat cache --build >/dev/null 2>&1 || true
}

write_settings() {
  local file="${NEON_SETTINGS:-$HOME/.config/neon/settings.json}" first=1 p
  mkdir -p "$(dirname "$file")"
  if [[ -f $file && $PROFILES_EXPLICIT -eq 0 ]]; then
    ok "Conservo tus ajustes: ${file/#$HOME/~}"
    return
  fi
  local profiles=""
  for p in web backend mobile data devops ai extra ultimate; do
    [[ $first -eq 1 ]] && first=0 || profiles+=", "
    profiles+="\"$p\": $(has_profile "$p" && echo true || echo false)"
  done
  # Se mezcla con lo que ya tengas (navegador, UI, IA...): nunca se pisa el archivo entero
  if [[ ! -f $file ]]; then
    printf '{\n  "profiles": { %s }\n}\n' "$profiles" >"$file"
  elif has jq; then
    jq ".profiles = {${profiles}}" "$file" >"$file.tmp" && mv "$file.tmp" "$file" ||
      { rm -f "$file.tmp"; warn "No pude leer ${file/#$HOME/~} (¿JSON con errores?): no lo toqué"; return 0; }
  elif has node; then
    node -e 'const fs=require("fs"),[f,p]=process.argv.slice(1);const s=JSON.parse(fs.readFileSync(f,"utf8").replace(/^﻿/,""));s.profiles=JSON.parse(p);fs.writeFileSync(f,JSON.stringify(s,null,2)+"\n")' \
      "$file" "{${profiles}}" || { warn "No pude leer ${file/#$HOME/~} (¿JSON con errores?): no lo toqué"; return 0; }
  else
    warn "Sin jq ni node no puedo mezclar ${file/#$HOME/~}: cambia \"profiles\" a mano"
    return 0
  fi
  ok "Perfiles guardados en ${file/#$HOME/~}"
}

maybe_chsh() {
  local target="$LOGIN_SHELL"
  if [[ -z $target ]] && can_prompt && has fish && [[ "${SHELL:-}" != *fish ]]; then
    ask "¿Usar fish como shell por defecto (como craftzdog)?" n && target=fish
  fi
  [[ -z $target || $target == keep ]] && return 0
  local path
  path="$(command -v "$target")" || { warn "$target no está instalado"; return 0; }
  grep -qxF "$path" /etc/shells 2>/dev/null || echo "$path" | $SUDO tee -a /etc/shells >/dev/null
  chsh -s "$path" && ok "Shell por defecto: $target (abre una terminal nueva)" || warn "chsh falló"
}

nvim_sync() {
  load_brew || true
  export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
  has mise && eval "$(mise activate bash --shims)" || true
  has nvim || { warn "nvim no está en el PATH; omito la sincronización"; return 0; }
  step "Neovim: plugins, LSPs y parsers (la primera vez tarda varios minutos)"
  # NEON_SYNC=1: con el modo OPSEC, Neovim solo descarga cuando se lo pides así
  NEON_SYNC=1 nvim --headless -c "lua dofile([[$NEON_HOME/scripts/nvim-bootstrap.lua]])" </dev/null ||
    warn "Bootstrap de Neovim con errores (reintenta: neon sync)"
}

# Telemetría que no se apaga con una variable (Homebrew, Go, Flutter/Dart, Gemini, Codex, atuin):
# la misma lógica que `neon fix privacy`
apply_privacy() {
  has node || { warn "Sin Node no puedo apagar la telemetría de Go/Flutter/Gemini/Codex (luego: neon fix privacy)"; return 0; }
  step "Privacidad: telemetría apagada"
  node "$NEON_HOME/lib/neon-doctor.mjs" fix privacy --yes || warn "Revisa: neon doctor privacy"
}

maybe_opsec() {
  if [[ $OPSEC -eq 0 ]] && has_profile security && can_prompt &&
    ask "¿Activar el modo OPSEC (sin IA, sin descargas automáticas, git y toolchains endurecidos)?" n; then
    OPSEC=1
  fi
  [[ $OPSEC -eq 1 ]] || return 0
  has node || { warn "El modo OPSEC necesita Node: instálalo y corre neon opsec on"; return 0; }
  node "$NEON_HOME/lib/neon-opsec.mjs" on || warn "neon opsec on falló"
}

# --only: pasos sueltos (los usa `neon fix`)
run_steps() {
  load_brew || true
  local s
  for s in ${1//,/ }; do
    case "$s" in
      prereqs) base_prereqs ;;
      packages) base_prereqs; install_packages ;;
      runtimes) install_runtimes ;;
      xtool) install_xtool ;;
      fonts) install_fonts_linux ;;
      python) install_python ;;
      ai) install_ai ;;
      privacy) apply_privacy ;;
      links) link_configs ;;
      opsec) OPSEC=1; maybe_opsec ;;
      sync) nvim_sync ;;
      *) die "Paso desconocido: $s (prereqs, packages, runtimes, xtool, fonts, python, ai, privacy, links, opsec, sync)" ;;
    esac
  done
}

summary() {
  cat <<EOF

${c_mag}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${c_rst}
${c_cyan}  Neon Vim Ultimate listo${c_rst}  (${OS}$([[ $IS_WSL -eq 1 ]] && echo " · WSL"), perfiles: ${PROFILES})
${c_mag}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${c_rst}
  1. Abre Ghostty o WezTerm (fuente: BlexMono Nerd Font)
  2. ${c_cyan}herdr${c_rst}          → workspace de agentes (prefix ctrl+b, ayuda prefix+?)
  3. ${c_cyan}nvim${c_rst}           → :LazyHealth para revisar, <leader>? atajos
  4. ${c_cyan}claude${c_rst}         → inicia sesión; en Herdr usa /ide para conectarlo a Neovim
  5. ${c_cyan}gh auth login${c_rst}  → para Octo (PRs en Neovim) y gitlinker
  Actualizar: ${c_cyan}neon update${c_rst} · ¿Algo falla? ${c_cyan}neon fix${c_rst} · Ajustes: ~/.config/neon/settings.json
EOF
}

# ── Main ──────────────────────────────────────────────────────────────────────
main() {
  printf '%s\n' "${c_cyan}Neon Vim Ultimate${c_rst} · ${OS}/${ARCH}${DISTRO:+ · $DISTRO}${c_dim} · repo: $NEON_HOME${c_rst}"
  choose_profiles
  info "Perfiles: $PROFILES"
  if [[ -n $ONLY ]]; then
    run_steps "$ONLY"
    return
  fi
  if [[ $DO_PACKAGES -eq 1 ]]; then
    base_prereqs
    install_packages
    install_runtimes
    install_xtool
    install_fonts_linux
    install_ghostty_linux
    install_python
    install_ai
    apply_privacy
  fi
  link_configs
  write_settings
  maybe_opsec
  [[ $LINK_ONLY -eq 0 ]] && maybe_chsh
  [[ $DO_SYNC -eq 1 ]] && nvim_sync
  summary
}

main
