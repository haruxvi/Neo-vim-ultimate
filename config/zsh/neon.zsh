# ── Neon Vim Ultimate · zsh ───────────────────────────────────────────────
# Se carga desde ~/.zshrc con: source "<repo>/config/zsh/neon.zsh"
[[ -o interactive ]] || return 0

export EDITOR=nvim VISUAL=nvim XDG_CONFIG_HOME="$HOME/.config"
export NEON_HOME="${${(%):-%x}:A:h:h:h}"

# Telemetría cero (config/privacy.env) y, si activaste `neon opsec on`, git endurecido
for f in "$NEON_HOME/config/privacy.env" "$HOME/.config/neon/opsec.env"; do
  [[ -r $f ]] || continue
  while IFS='=' read -r k v; do
    [[ $k =~ '^[A-Za-z_][A-Za-z0-9_]*$' ]] && export "$k=$v"
  done <"$f"
done

for brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
  [[ -x $brew ]] && { eval "$($brew shellenv)"; break; }
done
typeset -U path
path=("$HOME/.local/bin" "$HOME/bin" "$HOME/go/bin" "$HOME/.cargo/bin" "$HOME/.bun/bin" "$NEON_HOME/bin" $path)

# Historial y opciones
HISTFILE="$HOME/.zsh_history"; HISTSIZE=100000; SAVEHIST=100000
# hist_ignore_space: un comando que empieza con espacio no queda en el historial (OPSEC)
setopt share_history hist_ignore_all_dups hist_reduce_blanks inc_append_history hist_ignore_space
setopt auto_cd interactive_comments no_beep
bindkey -e
autoload -Uz compinit && compinit -C
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'

# Plugins (Homebrew o paquetes del sistema)
for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
  for dir in "${HOMEBREW_PREFIX:-/opt/homebrew}/share/$plugin" "/usr/share/$plugin" "/usr/share/zsh/plugins/$plugin"; do
    [[ -r "$dir/$plugin.zsh" ]] && { source "$dir/$plugin.zsh"; break; }
  done
done
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#6e8b95'

# Herramientas
(( $+commands[mise] )) && eval "$(mise activate zsh)"
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
(( $+commands[starship] )) && eval "$(starship init zsh)"
(( $+commands[fzf] )) && source <(fzf --zsh)
(( $+commands[atuin] )) && eval "$(atuin init zsh --disable-up-arrow)"
(( $+commands[direnv] )) && eval "$(direnv hook zsh)"

export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_DEFAULT_OPTS='--height 45% --layout=reverse --border rounded --info inline --color=bg+:#0b3a47,fg:#91a8aa,fg+:#fdf7e7,hl:#f8579a,hl+:#f8579a,info:#d49a0a,prompt:#32b9aa,pointer:#f8579a,marker:#94b109,spinner:#529ef9,header:#8987d3,border:#0b3a47'

# Alias
if (( $+commands[eza] )); then
  alias ls='eza --icons=auto --group-directories-first'
  alias ll='eza -l --icons=auto --git --group-directories-first'
  alias la='eza -la --icons=auto --git --group-directories-first'
  alias lt='eza --tree --level=2 --icons=auto'
fi
(( $+commands[bat] )) && alias cat='bat --paging=never'
alias g=git lg=lazygit ld=lazydocker v=nvim vim=nvim h=herdr

y() {
  local tmp cwd
  tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
  yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  [[ -n "$cwd" && "$cwd" != "$PWD" ]] && builtin cd -- "$cwd"
  rm -f -- "$tmp"
}

aic() {
  [[ -z "$(git diff --cached --name-only 2>/dev/null)" ]] && { echo "No hay cambios en stage (usa git add)."; return 1; }
  (( $+commands[claude] )) || { echo "Necesitas Claude Code (claude)."; return 1; }
  local msg
  msg="$(git diff --cached | claude -p 'Write a Conventional Commits message for this diff: imperative title of 72 chars max, optional bullet body. Reply ONLY with the message.')"
  [[ -n "$msg" ]] && git commit -e -m "$msg"
}

wt() {
  [[ -z "$1" ]] && { echo "uso: wt <rama> [base]"; return 1; }
  local root dir
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "No estás en un repo git"; return 1; }
  dir="${root:h}/${root:t}-${1//\//-}"
  if git -C "$root" show-ref --verify --quiet "refs/heads/$1"; then
    git -C "$root" worktree add "$dir" "$1"
  else
    git -C "$root" worktree add -b "$1" "$dir" ${2:+"$2"}
  fi && cd "$dir"
}

# Navegador a elección acoplado (web 5173 · web -b librewolf docs.rs · web --close) y
# teléfono junto al código (phone · phone mirror · phone run · phone stop)
web() { neon web "$@"; }
phone() { neon phone "$@"; }

[[ -r "$HOME/.config/neon/local.zsh" ]] && source "$HOME/.config/neon/local.zsh"
