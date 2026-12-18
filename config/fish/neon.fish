# ── Neon Vim Ultimate · fish ──────────────────────────────────────────────
# Enlazado en ~/.config/fish/conf.d/neon.fish (tu config.fish no se toca).
# Ajustes propios: ~/.config/fish/conf.d/zz-local.fish
status is-interactive; or return 0

set -g fish_greeting ""
set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx XDG_CONFIG_HOME $HOME/.config
set -gx NEON_HOME (path resolve (status --current-filename) | path dirname | path dirname | path dirname)

# Telemetría cero (config/privacy.env) y, si activaste `neon opsec on`, git endurecido.
# (fish ya no guarda en el historial los comandos que empiezan con espacio)
for f in $NEON_HOME/config/privacy.env $HOME/.config/neon/opsec.env
    test -r $f; or continue
    for line in (string match -r '^[A-Za-z_][A-Za-z0-9_]*=.*$' <$f)
        set -l kv (string split -m1 = -- $line)
        set -gx $kv[1] $kv[2]
    end
end

# Homebrew (macOS Apple Silicon / Linuxbrew)
for brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew $HOME/.linuxbrew/bin/brew
    if test -x $brew
        $brew shellenv | source
        break
    end
end
fish_add_path -g $HOME/.local/bin $HOME/bin $HOME/go/bin $HOME/.cargo/bin $HOME/.bun/bin $NEON_HOME/bin

# Herramientas
type -q mise; and mise activate fish | source
type -q zoxide; and zoxide init fish | source
type -q starship; and starship init fish | source
type -q fzf; and fzf --fish | source
type -q atuin; and atuin init fish --disable-up-arrow | source
type -q direnv; and direnv hook fish | source

set -gx FZF_DEFAULT_COMMAND 'fd --type f --hidden --follow --exclude .git'
set -gx FZF_DEFAULT_OPTS '--height 45% --layout=reverse --border rounded --info inline --color=bg+:#0b3a47,fg:#91a8aa,fg+:#fdf7e7,hl:#f8579a,hl+:#f8579a,info:#d49a0a,prompt:#32b9aa,pointer:#f8579a,marker:#94b109,spinner:#529ef9,header:#8987d3,border:#0b3a47'

# Alias
if type -q eza
    alias ls 'eza --icons=auto --group-directories-first'
    alias ll 'eza -l --icons=auto --git --group-directories-first'
    alias la 'eza -la --icons=auto --git --group-directories-first'
    alias lt 'eza --tree --level=2 --icons=auto'
end
type -q bat; and alias cat 'bat --paging=never'
alias g git
alias lg lazygit
alias ld lazydocker
alias v nvim
alias vim nvim
alias h herdr

# yazi que deja la shell en el directorio donde saliste
function y --description "yazi + cd"
    set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
    yazi $argv --cwd-file="$tmp"
    if read -z cwd <"$tmp"; and test -n "$cwd"; and test "$cwd" != "$PWD"
        builtin cd -- "$cwd"
    end
    rm -f -- "$tmp"
end

# Commit con IA (Claude Code headless) para lo que está en stage
function aic --description "Mensaje de commit con IA para lo staged"
    set -l staged (git diff --cached --name-only 2>/dev/null)
    if test (count $staged) -eq 0
        echo "No hay cambios en stage (usa git add)."
        return 1
    end
    if not type -q claude
        echo "Necesitas Claude Code (claude)."
        return 1
    end
    set -l msg (git diff --cached | claude -p "Write a Conventional Commits message for this diff: imperative title of 72 chars max, optional bullet body. Reply ONLY with the message." | string collect)
    test -n "$msg"; or return 1
    git commit -e -m "$msg"
end

# Worktree para un agente: wt <rama> [base]  → ../<repo>-<rama>
function wt --description "git worktree para trabajar con un agente en paralelo"
    if test (count $argv) -lt 1
        echo "uso: wt <rama> [base]"
        return 1
    end
    set -l root (git rev-parse --show-toplevel 2>/dev/null)
    or begin
        echo "No estás en un repo git"
        return 1
    end
    set -l dir (path dirname $root)/(path basename $root)-(string replace -a / - $argv[1])
    if git -C $root show-ref --verify --quiet refs/heads/$argv[1]
        git -C $root worktree add $dir $argv[1]
    else if test (count $argv) -ge 2
        git -C $root worktree add -b $argv[1] $dir $argv[2]
    else
        git -C $root worktree add -b $argv[1] $dir
    end
    and cd $dir
end

# Copiar el directorio actual (craftzdog: cpwd)
function cpwd --description "Copiar pwd al portapapeles"
    if type -q pbcopy
        pwd | tr -d '\n' | pbcopy
    else if type -q wl-copy
        pwd | tr -d '\n' | wl-copy
    else if type -q xclip
        pwd | tr -d '\n' | xclip -selection clipboard
    else if type -q clip.exe
        pwd | tr -d '\n' | clip.exe
    end
    echo "Copiado: "(pwd)
end

# Navegador a elección acoplado (web 5173 · web -b librewolf docs.rs · web --close) y
# teléfono junto al código (phone · phone mirror · phone run · phone stop)
function web --description "Navegador acoplado junto a la terminal (neon web)"
    neon web $argv
end

function phone --description "Emulador/teléfono acoplado junto al código (neon phone)"
    neon phone $argv
end
