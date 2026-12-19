<#
  neon — utilidades de Neon Vim Ultimate (Windows)
    neon update     git pull + re-enlazar + sincronizar Neovim
    neon sync       plugins + LSPs (Mason) + parsers (Treesitter)
    neon doctor     revisa herramientas y problemas comunes (y cómo se arreglan)
    neon fix        arregla solo los problemas comunes (neon fix --dry-run: qué haría)
    neon opsec      modo OPSEC: nada se ejecuta ni sale de tu equipo sin que lo pidas (on|off)
    neon settings   edita ~/.config/neon/settings.json (perfiles, IA, UI)
    neon install    re-ejecuta el instalador completo (con opciones: & "$env:NEON_HOME\install.ps1" -Profiles ...)
    neon web        navegador a elección acoplado junto a la terminal (neon web --help)
    neon phone      emulador / simulador / teléfono acoplado junto al código (neon phone help)
#>
# Sin bloque param: así opciones como --browser llegan tal cual a los scripts de Node
$Command = if ($args.Count -gt 0) { [string]$args[0] } else { 'help' }
$Rest = @(if ($args.Count -gt 1) { $args[1..($args.Count - 1)] })

$NeonHome = if ($env:NEON_HOME) { $env:NEON_HOME } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$Settings = if ($env:NEON_SETTINGS) { $env:NEON_SETTINGS } else { Join-Path $HOME '.config\neon\settings.json' }

function Invoke-Sync {
  $boot = (Join-Path $NeonHome 'scripts\nvim-bootstrap.lua') -replace '\\', '/'
  # NEON_SYNC=1: también con el modo OPSEC, que no descarga nada al abrir Neovim
  $env:NEON_SYNC = '1'
  try { $null | nvim --headless -c "lua dofile([[$boot]])" }
  finally { Remove-Item Env:NEON_SYNC -ErrorAction SilentlyContinue }
}

function Invoke-NeonNode([string]$script, [object[]]$argv) {
  if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Write-Host "neon $Command necesita Node.js: instálalo (scoop install nodejs-lts) o corre neon install" -ForegroundColor Red
    exit 1
  }
  & node (Join-Path $NeonHome "lib\$script") @argv
  exit $LASTEXITCODE
}

switch ($Command) {
  'update' {
    git -C $NeonHome pull --ff-only
    & (Join-Path $NeonHome 'install.ps1') -LinkOnly
    Invoke-Sync
  }
  'sync' { Invoke-Sync }
  { $_ -in 'doctor', 'fix' } { Invoke-NeonNode 'neon-doctor.mjs' (@($Command) + $Rest) }
  'opsec' { Invoke-NeonNode 'neon-opsec.mjs' $Rest }
  'settings' { nvim $Settings }
  'install' { & (Join-Path $NeonHome 'install.ps1') }
  'web' { Invoke-NeonNode 'neon-web.mjs' $Rest }
  { $_ -in 'phone', 'mobile' } { Invoke-NeonNode 'neon-mobile.mjs' $Rest }
  default { Get-Content $PSCommandPath -TotalCount 11 -Encoding UTF8 | Select-Object -Skip 1 | ForEach-Object { $_.TrimStart() } }
}
