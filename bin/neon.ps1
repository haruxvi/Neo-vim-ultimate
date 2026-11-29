<#
  neon — utilidades de Neon Vim Ultimate (Windows)
    neon update     git pull + re-enlazar + sincronizar Neovim
    neon sync       plugins + LSPs (Mason) + parsers (Treesitter)
    neon doctor     revisa herramientas, versiones y fuentes
    neon settings   edita ~/.config/neon/settings.json (perfiles, IA, UI)
    neon install    re-ejecuta el instalador completo (con opciones: & "$env:NEON_HOME\install.ps1" -Profiles ...)
#>
param([Parameter(Position = 0)][string]$Command = 'help')

$NeonHome = if ($env:NEON_HOME) { $env:NEON_HOME } else { (Resolve-Path (Join-Path $PSScriptRoot '..')).Path }
$Settings = Join-Path $HOME '.config\neon\settings.json'

function Invoke-Sync {
  $boot = (Join-Path $NeonHome 'scripts\nvim-bootstrap.lua') -replace '\\', '/'
  $null | nvim --headless -c "lua dofile([[$boot]])"
}

function Invoke-Doctor {
  Write-Host "Neon Vim Ultimate · $NeonHome`n" -ForegroundColor Cyan
  $tools = 'nvim', 'git', 'gh', 'herdr', 'pwsh', 'wezterm', 'starship', 'lazygit', 'lazydocker', 'lazysql', 'yazi', 'rg', 'fd',
  'fzf', 'bat', 'eza', 'zoxide', 'delta', 'tree-sitter', 'gcc', 'node', 'npm', 'uv', 'python', 'java', 'mvn', 'gradle', 'go',
  'kotlin', 'flutter', 'dart', 'sqlite3', 'duckdb', 'docker', 'claude', 'codex', 'gemini', 'opencode', 'nmap', 'trivy', 'gitleaks'
  foreach ($t in $tools) {
    $cmd = Get-Command $t -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) {
      $v = ''
      try { $v = (& $t --version 2>$null | Select-Object -First 1) -as [string] } catch { }
      if ($v.Length -gt 60) { $v = $v.Substring(0, 60) }
      Write-Host ('  ✔ {0,-12} {1}' -f $t, $v) -ForegroundColor Green
    }
    else { Write-Host ('  · {0,-12} (no instalado)' -f $t) -ForegroundColor Yellow }
  }
  $fonts = @(Get-ChildItem "$env:LOCALAPPDATA\Microsoft\Windows\Fonts", "$env:WINDIR\Fonts" -ErrorAction SilentlyContinue | Where-Object Name -match 'BlexMono')
  if ($fonts) { Write-Host '  ✔ fuente BlexMono Nerd Font' -ForegroundColor Green } else { Write-Host '  ✘ fuente BlexMono Nerd Font no encontrada' -ForegroundColor Red }
  $venv = Join-Path $env:LOCALAPPDATA 'neon\venv\Scripts\python.exe'
  if (Test-Path $venv) { Write-Host '  ✔ venv python3 de Neovim' -ForegroundColor Green } else { Write-Host '  ✘ venv python3 de Neovim (neon install -NoNvimSync)' -ForegroundColor Red }
  if (Test-Path $Settings) { Write-Host "  ✔ ajustes: $Settings" -ForegroundColor Green }
  Write-Host "`nDentro de Neovim: :LazyHealth  ·  :checkhealth  ·  :Mason"
}

switch ($Command) {
  'update' {
    git -C $NeonHome pull --ff-only
    & (Join-Path $NeonHome 'install.ps1') -LinkOnly
    Invoke-Sync
  }
  'sync' { Invoke-Sync }
  'doctor' { Invoke-Doctor }
  'settings' { nvim $Settings }
  'install' { & (Join-Path $NeonHome 'install.ps1') }
  default { Get-Content $PSCommandPath -TotalCount 8 | Select-Object -Skip 1 | ForEach-Object { $_.TrimStart() } }
}
