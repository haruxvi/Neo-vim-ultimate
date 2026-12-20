#!/usr/bin/env bash
# Neon Vim Ultimate · pruebas de uso en macOS / Linux / WSL: shells, git, tmux, CLI, Herdr.
#   bash tests/unix.sh
# Herdr se prueba en una sesión aislada ("neontest").
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/neon-test.XXXXXX")"
PASS=0 FAIL=0 SKIP=0
FAILED=()
for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew "$HOME/.linuxbrew/bin/brew"; do
  [[ -x $b ]] && { eval "$("$b" shellenv)"; break; }
done
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

section() { printf '\n▌ %s\n' "$1"; }
has() { command -v "$1" >/dev/null 2>&1; }
t() { # t "nombre" comando...
  local name="$1"
  shift
  local out rc
  out="$("$@" 2>&1)"
  rc=$?
  if [[ $rc -eq 0 ]]; then
    PASS=$((PASS + 1))
    printf '  ✔ %s\n' "$name"
  elif [[ $rc -eq 77 ]]; then
    SKIP=$((SKIP + 1))
    printf '  ○ %s — omitido: %s\n' "$name" "${out:-}"
  else
    FAIL=$((FAIL + 1))
    FAILED+=("$name")
    printf '  ✘ %s\n%s\n' "$name" "$(printf '%s' "$out" | head -20 | sed 's/^/      /')"
    # En GitHub Actions el fallo queda como anotación (legible sin bajar los logs)
    if [[ ${GITHUB_ACTIONS:-} == true ]]; then
      printf '::error title=Shell · %s::%s\n' "${name//[:,]/ }" "$(printf '%s' "$out" | head -20 | sed 's/%/%25/g' | awk '{printf "%s%%0A", $0}')"
    fi
  fi
}
need() { has "$1" || { echo "$1 no está instalado"; exit 77; }; }

new_repo() {
  local dir="$TMP/$1"
  mkdir -p "$dir" && git -C "$dir" init -q -b main
  git -C "$dir" config user.name neon-test
  git -C "$dir" config user.email neon-test@example.invalid
  echo "# demo" >"$dir/README.md"
  git -C "$dir" add -A && git -C "$dir" commit -q -m "init: demo"
  echo "$dir"
}

echo "Neon Vim Ultimate · pruebas Unix · $(uname -s) · $(date '+%Y-%m-%d %H:%M')"

# ═════════════════════════════════════════════════════════════════════════════
section "Shells"

case_bash() {
  bash -n "$REPO/config/bash/neon.bash" || exit 1
  local out
  out="$(bash -i -c "source '$REPO/config/bash/neon.bash'; type y aic wt web phone >/dev/null && alias v && echo \$NEON_HOME" 2>/dev/null)"
  [[ $out == *"$REPO"* && $out == *nvim* ]] || { echo "bash: $out"; exit 1; }
}
t "bash: neon.bash carga (y, aic, wt, web, phone, alias, NEON_HOME)" case_bash

case_zsh() {
  need zsh
  zsh -n "$REPO/config/zsh/neon.zsh" || exit 1
  local out
  out="$(zsh -i -c "source '$REPO/config/zsh/neon.zsh'; whence -w y aic wt web phone; echo \$NEON_HOME" 2>/dev/null)"
  [[ $out == *"y: function"* && $out == *"wt: function"* && $out == *"web: function"* && $out == *"phone: function"* && $out == *"$REPO"* ]] ||
    { echo "zsh: $out"; exit 1; }
}
t "zsh: neon.zsh carga (y, aic, wt, web, phone)" case_zsh

case_fish() {
  need fish
  fish -n "$REPO/config/fish/neon.fish" || exit 1
  local out
  out="$(fish -i -c "source '$REPO/config/fish/neon.fish'; functions -q y aic wt cpwd web phone; and echo FUNCIONES_OK; echo \$NEON_HOME" 2>/dev/null)"
  [[ $out == *FUNCIONES_OK* && $out == *"$REPO"* ]] || { echo "fish: $out"; exit 1; }
}
t "fish: neon.fish carga (y, aic, wt, cpwd, web, phone)" case_fish

case_wt() {
  need zsh
  local repo out
  repo="$(new_repo wt-repo)"
  out="$(cd "$repo" && zsh -i -c "source '$REPO/config/zsh/neon.zsh'; wt feature/login >/dev/null 2>&1; pwd -P" 2>/dev/null)"
  # rutas físicas: en macOS /var es un enlace a /private/var
  [[ $out == "$(cd "$TMP" && pwd -P)/wt-repo-feature-login" ]] || { echo "quedó en: $out"; exit 1; }
}
t "wt crea un worktree para un agente y entra" case_wt

case_starship() {
  need starship
  local out
  out="$(STARSHIP_CONFIG="$REPO/config/starship/starship.toml" starship prompt 2>&1)"
  [[ $out != *WARN* && $out != *ERROR* ]] || { echo "$out"; exit 1; }
}
t "starship: config sin avisos" case_starship

# ═════════════════════════════════════════════════════════════════════════════
section "Terminal"

case_tmux() {
  need tmux
  tmux -L neontest -f "$REPO/config/tmux/tmux.conf" new-session -d -s neon "sleep 5" || exit 1
  local prefix
  prefix="$(tmux -L neontest show -g prefix)"
  tmux -L neontest kill-server
  [[ $prefix == *C-b* ]] || { echo "prefix: $prefix"; exit 1; }
}
t "tmux carga la config (prefix C-b)" case_tmux

case_ghostty() {
  need ghostty
  ghostty +validate-config --config-file="$REPO/config/ghostty/config"
}
t "ghostty: config válida" case_ghostty

case_links() {
  local X="${XDG_CONFIG_HOME:-$HOME/.config}"
  for f in nvim starship.toml herdr/config.toml fish/conf.d/neon.fish lazygit/config.yml tmux/tmux.conf; do
    [[ -L "$X/$f" ]] || { echo "no es symlink: $X/$f"; exit 1; }
  done
}
t "configs enlazadas con symlinks" case_links

# ═════════════════════════════════════════════════════════════════════════════
section "Git y herramientas"

case_git() {
  local repo
  repo="$(new_repo git-repo)"
  [[ "$(git config core.pager)" == delta ]] || { echo "pager: $(git config core.pager)"; exit 1; }
  git -C "$repo" --no-pager lg -1 | grep -q "init: demo" || exit 1
}
t "git: delta + alias lg" case_git

case_cli() {
  need rg
  need fd
  need jq
  rg -q "Hold it Cowboy" "$REPO/config/nvim" || exit 1
  fd -e toml . "$REPO/config" | grep -q starship.toml || exit 1
  [[ "$(echo '{"a":{"b":42}}' | jq '.a.b')" == 42 ]] || exit 1
  [[ "$(printf 'alpha\nneon\nbeta\n' | fzf --filter=neo)" == neon ]] || exit 1
}
t "ripgrep, fd, jq y fzf: uso real" case_cli

case_versions() {
  local bad=() b
  for b in nvim git gh herdr lazygit lazydocker yazi eza bat delta zoxide starship tmux fish btop glow uv tree-sitter mise node; do
    has "$b" || { bad+=("$b"); continue; }
    if [[ $b == tmux ]]; then tmux -V >/dev/null 2>&1 || bad+=("$b(exit)"); continue; fi # tmux no tiene --version
    "$b" --version >/dev/null 2>&1 || bad+=("$b(exit)")
  done
  [[ ${#bad[@]} -eq 0 ]] || { echo "fallaron: ${bad[*]}"; exit 1; }
}
t "herramientas del núcleo responden" case_versions

# ═════════════════════════════════════════════════════════════════════════════
section "Herdr (sesión aislada)"

case_herdr() {
  need herdr
  need node
  need jq
  herdr --session neontest server >/dev/null 2>&1 &
  local tries=0
  until herdr session list --json 2>/dev/null | jq -e '.sessions[] | select(.name == "neontest" and .running)' >/dev/null; do
    tries=$((tries + 1))
    [[ $tries -gt 20 ]] && { echo "el servidor de herdr no arrancó"; exit 1; }
    sleep 0.5
  done
  export HERDR_SOCKET_PATH
  HERDR_SOCKET_PATH="$(herdr session list --json | jq -r '.sessions[] | select(.name == "neontest") | .socket_path')"
  local repo ws root n
  repo="$(new_repo herdr-repo)"
  ws="$(herdr workspace create --cwd "$repo" --label neontest --no-focus)"
  root="$(echo "$ws" | jq -r '.result.root_pane.pane_id')"
  export HERDR_ACTIVE_PANE_ID="$root" HERDR_ACTIVE_PANE_CWD="$repo"
  node "$REPO/config/herdr/scripts/neon-herdr.mjs" files
  sleep 1
  n="$(herdr pane list | jq --arg w "$(echo "$ws" | jq -r '.result.workspace.workspace_id')" '[.result.panes[] | select(.workspace_id == $w)] | length')"
  node "$REPO/config/herdr/scripts/neon-herdr.mjs" files
  herdr workspace close "$(echo "$ws" | jq -r '.result.workspace.workspace_id')" >/dev/null 2>&1
  herdr session stop neontest >/dev/null 2>&1
  herdr session delete neontest >/dev/null 2>&1
  [[ $n == 2 ]] || { echo "paneles tras prefix+f: $n"; exit 1; }
}
t "Herdr: panel lateral de yazi (prefix+f)" case_herdr

# ═════════════════════════════════════════════════════════════════════════════
section "Instalador"

case_idempotent() {
  local before after
  before="$(find "$HOME" -maxdepth 3 -name '*.bak-*' 2>/dev/null | wc -l)"
  bash "$REPO/install.sh" --link-only --yes >/dev/null 2>&1 || exit 1
  bash "$REPO/install.sh" --link-only --yes >/dev/null 2>&1 || exit 1
  after="$(find "$HOME" -maxdepth 3 -name '*.bak-*' 2>/dev/null | wc -l)"
  [[ $before == "$after" ]] || { echo "respaldos nuevos: $before → $after"; exit 1; }
  [[ "$(grep -c neon-vim-ultimate "$HOME/.zshrc")" == 1 ]] || { echo "líneas en .zshrc duplicadas"; exit 1; }
}
t "install.sh --link-only es idempotente" case_idempotent

case_ultimate() {
  local file="$TMP/settings-ultimate.json" p
  NEON_SETTINGS="$file" bash "$REPO/install.sh" --profiles ultimate --link-only --yes >/dev/null 2>&1 || exit 1
  for p in web backend mobile data devops ai extra ultimate; do
    grep -q "\"$p\": true" "$file" || { echo "perfil $p no quedó activo: $(cat "$file")"; exit 1; }
  done
}
t "install.sh --profiles ultimate guarda todos los perfiles" case_ultimate

case_only() {
  local out
  out="$(bash "$REPO/install.sh" --only nada --yes 2>&1)" && { echo "aceptó un paso que no existe"; exit 1; }
  [[ $out == *"Paso desconocido"* ]] || { echo "$out"; exit 1; }
  bash "$REPO/install.sh" --only links --profiles none --yes >/dev/null 2>&1 || { echo "--only links falló"; exit 1; }
}
t "install.sh --only corre pasos sueltos (los usa neon fix)" case_only

case_doctor() {
  # sin tubería a grep -q: cortaría la salida y con pipefail la prueba fallaría por eso
  local out
  out="$(bash "$REPO/bin/neon" doctor)" || exit 1
  [[ $out == *nvim* ]] || { echo "$out"; exit 1; }
}
t "neon doctor" case_doctor

# ═════════════════════════════════════════════════════════════════════════════
section "Problemas comunes (neon doctor / neon fix) y modo OPSEC"

DOCTOR="$REPO/lib/neon-doctor.mjs"
OPSEC="$REPO/lib/neon-opsec.mjs"

case_doctor_json() {
  need node
  node "$DOCTOR" doctor --json | node -e '
let s = "";
process.stdin.on("data", (d) => (s += d)).on("end", () => {
  const o = JSON.parse(s);
  const ids = o.checks.map((c) => c.id);
  const lack = ["settings", "links", "nvim", "font", "treesitter", "clipboard", "dock", "privacy", "opsec", "neovim"].filter((id) => !ids.includes(id));
  const bare = o.checks.filter((c) => c.status === "fail" && !(c.fix && c.fix.label)).map((c) => c.id);
  if (lack.length || bare.length) {
    console.log("faltan:", lack.join(" "), "· fallan sin arreglo:", bare.join(" "));
    process.exit(1);
  }
});'
}
t "neon doctor: cada problema común trae cómo arreglarlo" case_doctor_json

case_fix_settings() {
  need node
  local file="$TMP/fix-settings.json"
  printf '{\n  // mis perfiles\n  "profiles": { "web": "si", "backed": true, },\n}\n' >"$file"
  NEON_SETTINGS="$file" node "$DOCTOR" fix settings --yes >/dev/null || { echo "neon fix falló"; exit 1; }
  node -e '
const p = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).profiles;
if (p.web !== true || p.backend !== true || "backed" in p) { console.log(JSON.stringify(p)); process.exit(1); }' "$file" || exit 1
  compgen -G "$file.bak-*" >/dev/null || { echo "sin respaldo .bak"; exit 1; }
}
t "neon fix repara un settings.json roto y deja respaldo" case_fix_settings

case_fix_privacy_dart() {
  need node
  [[ $(uname -s) == MINGW* || $(uname -s) == MSYS* ]] && { echo "solo macOS/Linux (en Windows toca el registro)"; exit 77; }
  local home="$TMP/privacy-home" bin="$TMP/privacy-bin" out
  mkdir -p "$home" "$bin"
  # flutter y dart que no guardan nada, como los de verdad en CI (se creen un bot)
  printf '#!/bin/sh\nexit 0\n' >"$bin/flutter"
  cp "$bin/flutter" "$bin/dart"
  chmod +x "$bin/flutter" "$bin/dart"
  out="$(HOME="$home" USERPROFILE="$home" PATH="$bin:$PATH" node "$DOCTOR" fix privacy --yes 2>&1)"
  grep -qx 'reporting=0' "$home/.dart-tool/dart-flutter-telemetry.config" 2>/dev/null || { echo "no quedó reporting=0: $out"; exit 1; }
}
t "neon fix privacy apaga Flutter/Dart aunque flutter no lo guarde" case_fix_privacy_dart

case_opsec_git() {
  need node
  need git
  local home="$TMP/opsec-home" repo pwned="$TMP/opsec-pwned" err
  mkdir -p "$home"
  # USERPROFILE: en Git Bash (Windows) Node toma la carpeta personal de ahí, no de HOME
  HOME="$home" USERPROFILE="$home" NEON_SETTINGS="$home/settings.json" node "$OPSEC" on >/dev/null || { echo "neon opsec on falló"; exit 1; }
  grep -q '"opsec": true' "$home/settings.json" || { echo "settings.json sin security.opsec"; exit 1; }
  repo="$(new_repo opsec-evil)"
  # Un .git/config ajeno que ejecuta un comando en cada git status, y un hook que corre al commitear
  git -C "$repo" config core.fsmonitor "touch '$pwned.fsmonitor'; false"
  printf '#!/bin/sh\ntouch "%s.hook"\n' "$pwned" >"$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  (cd "$repo" && git status >/dev/null 2>&1)
  [[ -e $pwned.fsmonitor ]] || { echo "control: este git no ejecutó core.fsmonitor ni sin OPSEC"; exit 77; }
  rm -f "$pwned.fsmonitor"
  # Una shell de verdad con neon.bash, que carga ~/.config/neon/opsec.env
  HOME="$home" bash -i -c "source '$REPO/config/bash/neon.bash'; cd '$repo' && git status && git commit -q --allow-empty -m opsec" >/dev/null 2>&1
  [[ ! -e $pwned.fsmonitor ]] || { echo "con OPSEC, git status ejecutó el core.fsmonitor del repo"; exit 1; }
  [[ ! -e $pwned.hook ]] || { echo "con OPSEC, git commit ejecutó el hook del repo"; exit 1; }
  if has starship; then
    err="$(STARSHIP_CONFIG="$home/.config/neon/starship-opsec.toml" starship print-config 2>&1 >/dev/null)"
    [[ -z $err ]] || { echo "starship-opsec.toml: $err"; exit 1; }
  fi
  HOME="$home" USERPROFILE="$home" NEON_SETTINGS="$home/settings.json" node "$OPSEC" off >/dev/null || { echo "neon opsec off falló"; exit 1; }
  [[ ! -e $home/.config/neon/opsec.env ]] || { echo "neon opsec off no borró opsec.env"; exit 1; }
  grep -q '"opsec": false' "$home/settings.json" || { echo "settings.json sigue con OPSEC"; exit 1; }
}
t "OPSEC: un .git/config ajeno no ejecuta nada (fsmonitor, hooks) y se apaga limpio" case_opsec_git

# ═════════════════════════════════════════════════════════════════════════════
section "Navegador y teléfono acoplados (neon web / neon phone)"

WEB="$REPO/lib/neon-web.mjs"
PHONE="$REPO/lib/neon-mobile.mjs"
json_field() { node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const o=JSON.parse(s);const v=process.argv[1].split(".").reduce((a,k)=>a?.[k],o);console.log(Array.isArray(v)?v.join(" "):v)})' "$1"; }

case_lib_syntax() {
  need node
  local f
  for f in "$REPO"/lib/*.mjs; do node --check "$f" || { echo "sintaxis: $f"; exit 1; }; done
}
t "lib/*.mjs: sintaxis" case_lib_syntax

case_web_urls() {
  need node
  local pair input want got
  for pair in "5173|http://localhost:5173" ":8080/api|http://localhost:8080/api" "localhost:3000|http://localhost:3000" \
    "react.dev|https://react.dev" "como usar useEffect|https://duckduckgo.com/?q=como%20usar%20useEffect"; do
    input="${pair%%|*}" want="${pair#*|}"
    got="$(node "$WEB" "$input" --dry-run --json | json_field url)"
    [[ $got == "$want" ]] || { echo "'$input' → $got (esperaba $want)"; exit 1; }
  done
  got="$(node "$WEB" "$REPO/README.md" --dry-run --json | json_field url)"
  [[ $got == file://*README.md ]] || { echo "archivo → $got"; exit 1; }
}
t "neon web: puerto, localhost, dominio, archivo y búsqueda" case_web_urls

case_web_list() {
  need node
  local out
  out="$(node "$WEB" --list --json)" || exit 1
  printf '%s' "$out" | node -e 'JSON.parse(require("fs").readFileSync(0,"utf8"))' || { echo "JSON inválido: $out"; exit 1; }
  echo "$out" | grep -q '"id"' || echo "(sin navegadores gráficos en este equipo)"
  out="$(node "$WEB" x -b no-existe --dry-run 2>&1)" && { echo "debió fallar"; exit 1; }
  [[ $out == *desconocido* ]] || { echo "sin mensaje claro: $out"; exit 1; }
}
t "neon web: navegadores en JSON y error claro si no existe" case_web_list

case_web_shell_quote() {
  need node
  local url='https://x.dev/?a=1&b=2;$(whoami) `id` '"'"'q' line got
  line="$(NEON_URL="$url" node -e "import('$WEB').then(m => console.log(m.shellLine(['printf', '%s', process.env.NEON_URL], false)))")"
  got="$(sh -c "$line")"
  [[ $got == "$url" ]] || { echo "la shell recibió: $got (línea: $line)"; exit 1; }
}
t "neon web: URL con & ; \$( ) llega intacta a la shell (sin inyección)" case_web_shell_quote

case_web_settings_guard() {
  need node
  local file="$TMP/settings-roto.json" out
  printf '{ "profiles": { "web": true }, }' >"$file"
  out="$(NEON_SETTINGS="$file" node "$WEB" --default firefox 2>&1)" && { echo "debió fallar"; exit 1; }
  [[ $out == *"no es JSON"* && "$(cat "$file")" == '{ "profiles": { "web": true }, }' ]] || { echo "salida: $out"; exit 1; }
}
t "neon web --default no pisa un settings.json con errores" case_web_settings_guard

case_web_servers() {
  need node
  need python3
  mkdir -p "$TMP/devsrv" && echo '<html><head><title>Neon Dev</title></head></html>' >"$TMP/devsrv/index.html"
  python3 -m http.server 4321 --bind 127.0.0.1 --directory "$TMP/devsrv" >/dev/null 2>&1 &
  local pid=$! title=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 0.7
    title="$(node "$WEB" --servers --json | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const x=JSON.parse(s).find(v=>v.port===4321);console.log(x?x.title:"")})')"
    [[ -n $title ]] && break
  done
  kill "$pid" 2>/dev/null
  [[ $title == "Neon Dev" ]] || { echo "no detectó el dev server (título: '$title')"; exit 1; }
}
t "neon web: detecta un dev server real con su título" case_web_servers

case_phone() {
  need node
  local sdk="$TMP/fake-sdk" out
  mkdir -p "$sdk/emulator" "$sdk/platform-tools" "$sdk/bin"
  printf '#!/bin/sh\n[ "$1" = "-list-avds" ] && printf "INFO    | crashdata\\nPixel_8_API_35\\nSmall_Phone\\n"\nexit 0\n' >"$sdk/emulator/emulator"
  cat >"$sdk/platform-tools/adb" <<'ADB'
#!/bin/sh
case "$*" in
  "devices -l") printf 'List of devices attached\nemulator-5554 device product:sdk model:sdk_gphone64 device:emu transport_id:1\nR58N12345XY device usb:1-1 product:o1s model:SM_G991B device:o1s transport_id:2\n' ;;
  *"emu avd name"*) printf 'Pixel_8_API_35\nOK\n' ;;
  *"wm size"*) printf 'Physical size: 1080x2400\n' ;;
esac
ADB
  printf '#!/bin/sh\nexit 0\n' >"$sdk/bin/scrcpy"
  chmod +x "$sdk/emulator/emulator" "$sdk/platform-tools/adb" "$sdk/bin/scrcpy"
  out="$(ANDROID_HOME="$sdk" PATH="$sdk/bin:$PATH" node "$PHONE" list --json)" || exit 1
  [[ $out == *'"android-running"'* && $out == *Small_Phone* && $out == *R58N12345XY* ]] || { echo "lista: $out"; exit 1; }
  out="$(ANDROID_HOME="$sdk" PATH="$sdk/bin:$PATH" node "$PHONE" start Small --dry-run --json)" || exit 1
  [[ $out == *-no-window* && $out == *--always-on-top* ]] || { echo "plan: $out"; exit 1; }
}
t "neon phone: emuladores y teléfonos (SDK simulado)" case_phone

case_phone_projects() {
  need node
  local kind dir got
  for kind in xtool flutter expo react-native capacitor; do
    dir="$TMP/mob-$kind" && mkdir -p "$dir"
    case $kind in
      xtool) printf 'version: 1\nbundleID: com.example.Hello\n' >"$dir/xtool.yml" ;;
      flutter) echo "name: demo" >"$dir/pubspec.yaml" ;;
      expo) echo '{"dependencies":{"expo":"~52.0.0"}}' >"$dir/package.json" ;;
      react-native) echo '{"dependencies":{"react-native":"0.76.0"}}' >"$dir/package.json" ;;
      capacitor) echo '{"dependencies":{"@capacitor/core":"6.0.0"}}' >"$dir/package.json" ;;
    esac
    got="$(cd "$dir" && node "$PHONE" run --dry-run --json | json_field type)"
    [[ $got == "$kind" ]] || { echo "$kind → $got"; exit 1; }
  done
  got="$(cd "$TMP/mob-xtool" && node "$PHONE" build --dry-run --json | json_field cmd)"
  [[ $got == "xtool dev build" ]] || { echo "xtool build → $got"; exit 1; }
  dir="$TMP/mob-android" && mkdir -p "$dir/app" && touch "$dir/gradlew"
  echo 'android { defaultConfig { applicationId = "com.neon.demo" } }' >"$dir/app/build.gradle.kts"
  got="$(cd "$dir" && node "$PHONE" run --dry-run --json | json_field launch)"
  [[ $got == com.neon.demo ]] || { echo "android → $got"; exit 1; }
}
t "neon phone run: Flutter, Expo, React Native, Capacitor y Android" case_phone_projects

case_neon_cli() {
  local out
  out="$(bash "$REPO/bin/neon" web 5173 --dry-run --json)" || exit 1
  [[ $out == *'"url":"http://localhost:5173"'* ]] || { echo "neon web: $out"; exit 1; }
  bash "$REPO/bin/neon" phone help | grep -q mirror || { echo "neon phone help sin 'mirror'"; exit 1; }
}
t "neon web / neon phone desde la CLI" case_neon_cli

rm -rf "$TMP"
printf '\nResultado: %d ✔  ·  %d ✘  ·  %d omitidos\n' "$PASS" "$FAIL" "$SKIP"
[[ $FAIL -eq 0 ]] || printf 'Fallaron: %s\n' "${FAILED[*]}"
exit "$FAIL"
