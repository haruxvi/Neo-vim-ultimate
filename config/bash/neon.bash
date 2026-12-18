# ── Neon Vim Ultimate · bash (Linux / WSL / Git Bash) ─────────────────────
# Se carga desde ~/.bashrc con: source "<repo>/config/bash/neon.bash"
[[ $- == *i* ]] || return 0

export EDITOR=nvim VISUAL=nvim XDG_CONFIG_HOME="$HOME/.config"
NEON_HOME="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../.." && pwd)"
export NEON_HOME

# Telemetría cero (config/privacy.env) y, si activaste `neon opsec on`, git endurecido
for f in "$NEON_HOME/config/privacy.env" "$HOME/.config/neon/opsec.env"; do
  [[ -r $f ]] || continue
  while IFS='=' read -r k v; do
    [[ $k =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && export "$k=$v"
  done <"$f"
done

for brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
  [[ -x $brew ]] && { eval "$($brew shellenv)"; break; }
done
for p in "$NEON_HOME/bin" "$HOME/.bun/bin" "$HOME/.cargo/bin" "$HOME/go/bin" "$HOME/bin" "$HOME/.local/bin"; do
  [[ -d $p && ":$PATH:" != *":$p:"* ]] && PATH="$p:$PATH"
done
export PATH

HISTSIZE=100000; HISTFILESIZE=100000; HISTCONTROL=ignoreboth:erasedups
shopt -s histappend checkwinsize autocd 2>/dev/null

command -v mise >/dev/null && eval "$(mise activate bash)"
command -v zoxide >/dev/null && eval "$(zoxide init bash)"
command -v starship >/dev/null && eval "$(starship init bash)"
command -v fzf >/dev/null && eval "$(fzf --bash 2>/dev/null)"
command -v direnv >/dev/null && eval "$(direnv hook bash)"

export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_DEFAULT_OPTS='--height 45% --layout=reverse --border rounded --info inline --color=bg+:#0b3a47,fg:#91a8aa,fg+:#fdf7e7,hl:#f8579a,hl+:#f8579a,info:#d49a0a,prompt:#32b9aa,pointer:#f8579a,marker:#94b109,spinner:#529ef9,header:#8987d3,border:#0b3a47'

if command -v eza >/dev/null; then
  alias ls='eza --icons=auto --group-directories-first'
  alias ll='eza -l --icons=auto --git --group-directories-first'
  alias la='eza -la --icons=auto --git --group-directories-first'
  alias lt='eza --tree --level=2 --icons=auto'
fi
command -v bat >/dev/null && alias cat='bat --paging=never'
alias g=git lg=lazygit ld=lazydocker v=nvim vim=nvim h=herdr

y() {
  local tmp cwd
  tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
  yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  if [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then builtin cd -- "$cwd" || return; fi
  rm -f -- "$tmp"
}

# Commit con IA (Claude Code headless) para lo que está en stage
aic() {
  [[ -z "$(git diff --cached --name-only 2>/dev/null)" ]] && { echo "No hay cambios en stage (usa git add)."; return 1; }
  command -v claude >/dev/null || { echo "Necesitas Claude Code (claude)."; return 1; }
  local msg
  msg="$(git diff --cached | claude -p 'Write a Conventional Commits message for this diff: imperative title of 72 chars max, optional bullet body. Reply ONLY with the message.')"
  [[ -n "$msg" ]] && git commit -e -m "$msg"
}

# Worktree para un agente: wt <rama> [base]  → ../<repo>-<rama>
wt() {
  [[ -z "$1" ]] && { echo "uso: wt <rama> [base]"; return 1; }
  local root dir
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "No estás en un repo git"; return 1; }
  dir="$(dirname "$root")/$(basename "$root")-${1//\//-}"
  if git -C "$root" show-ref --verify --quiet "refs/heads/$1"; then
    git -C "$root" worktree add "$dir" "$1"
  else
    git -C "$root" worktree add -b "$1" "$dir" ${2:+"$2"}
  fi && cd "$dir" || return
}

# Navegador a elección acoplado (web 5173 · web -b librewolf docs.rs · web --close) y
# teléfono junto al código (phone · phone mirror · phone run · phone stop)
web() { neon web "$@"; }
phone() { neon phone "$@"; }

[[ -r "$HOME/.config/neon/local.bash" ]] && source "$HOME/.config/neon/local.bash"
