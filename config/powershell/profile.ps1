# ── Neon Vim Ultimate · PowerShell 7 (Windows) ────────────────────────────
# Se carga desde tu $PROFILE con:  . "<repo>\config\powershell\profile.ps1"
# Ajustes propios: ~/.config/neon/profile.local.ps1

$env:NEON_HOME = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$env:EDITOR = 'nvim'
$env:VISUAL = 'nvim'

# Telemetría cero (config\privacy.env) y, si activaste `neon opsec on`, git endurecido
foreach ($f in (Join-Path $env:NEON_HOME 'config\privacy.env'), (Join-Path $HOME '.config\neon\opsec.env')) {
  if (-not (Test-Path $f)) { continue }
  foreach ($line in Get-Content $f) {
    if ($line -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') { Set-Item -Path "env:$($Matches[1])" -Value $Matches[2] }
  }
}

foreach ($p in @("$HOME\.local\bin", "$env:NEON_HOME\bin", "$HOME\go\bin", "$HOME\.cargo\bin", "$env:APPDATA\npm", "$HOME\.bun\bin")) {
  if ((Test-Path $p) -and (($env:PATH -split ';') -notcontains $p)) { $env:PATH = "$p;$env:PATH" }
}

# yazi necesita `file` para previsualizar (viene con Git for Windows)
if (-not $env:YAZI_FILE_ONE) {
  $gitFile = Join-Path $env:ProgramFiles 'Git\usr\bin\file.exe'
  if (Test-Path $gitFile) { $env:YAZI_FILE_ONE = $gitFile }
}

function Test-Cmd([string]$Name) { [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

# Prompt (misma config de Starship que fish/zsh)
if (Test-Cmd starship) { Invoke-Expression (& starship init powershell --print-full-init | Out-String) }

# Iconos en Get-ChildItem (craftzdog). Si hay eza, `ls` ya muestra íconos y nos ahorramos ~1 s.
if (-not (Test-Cmd eza)) { Import-Module Terminal-Icons -ErrorAction SilentlyContinue }

# PSReadLine: predicciones, colores Neon Osaka, historial
if (Get-Module -Name PSReadLine) {
  try {
    Set-PSReadLineOption -EditMode Emacs -BellStyle None -HistoryNoDuplicates
    # OPSEC: un comando que empieza con espacio no queda en el historial (como bash/zsh/fish).
    # Se encadena con el filtro de PSReadLine, que ya deja fuera del archivo líneas con secretos.
    Set-PSReadLineOption -AddToHistoryHandler {
      param($line)
      if ($line.StartsWith(' ')) { return $false }
      if ([Microsoft.PowerShell.PSConsoleReadLine].GetMethod('GetDefaultAddToHistoryOption')) {
        return [Microsoft.PowerShell.PSConsoleReadLine]::GetDefaultAddToHistoryOption($line)
      }
      $true
    }
    Set-PSReadLineKeyHandler -Chord 'Ctrl+d' -Function DeleteChar
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineOption -Colors @{
      Command = '#32b9aa'; Parameter = '#8987d3'; String = '#94b109'; Operator = '#f8579a'
      Variable = '#d49a0a'; Number = '#fb5c41'; Comment = '#6e8b95'
    }
    # PSReadLine 2.2+ (PowerShell 7): predicciones en lista
    Set-PSReadLineOption -PredictionSource HistoryAndPlugin -PredictionViewStyle ListView
    Set-PSReadLineOption -Colors @{ InlinePrediction = '#6e8b95' }
  }
  catch { }
}

# fzf (Ctrl+f archivos, Ctrl+r historial)
$env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --follow --exclude .git'
$env:FZF_DEFAULT_OPTS = '--height 45% --layout=reverse --border rounded --info inline --color=bg+:#0b3a47,fg:#91a8aa,fg+:#fdf7e7,hl:#f8579a,hl+:#f8579a,info:#d49a0a,prompt:#32b9aa,pointer:#f8579a,marker:#94b109,spinner:#529ef9,header:#8987d3,border:#0b3a47'
if (Test-Cmd fzf) {
  # PSFzf se carga cuando la consola queda libre (el prompt aparece al instante)
  $null = Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -Action {
    Import-Module PSFzf -Global -ErrorAction SilentlyContinue
    if (Get-Command Set-PsFzfOption -ErrorAction SilentlyContinue) {
      Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+f' -PSReadlineChordReverseHistory 'Ctrl+r'
    }
  }
}

# zoxide (z / zi)
if (Test-Cmd zoxide) { Invoke-Expression (& { (zoxide init powershell | Out-String) }) }

# Alias
Set-Alias -Name vim -Value nvim
Set-Alias -Name v -Value nvim
Set-Alias -Name g -Value git
Set-Alias -Name lg -Value lazygit
Set-Alias -Name ld -Value lazydocker
Set-Alias -Name h -Value herdr
if (Test-Cmd eza) {
  # eza sin rutas lee de stdin cuando no es una terminal (scripts): se pasa "." en ese caso
  function Get-NeonPathArgs($a) { if (@($a | Where-Object { $_ -notlike '-*' }).Count -eq 0) { @($a) + '.' } else { @($a) } }
  function Invoke-NeonLs { eza --icons=auto --group-directories-first @(Get-NeonPathArgs $args) }
  function ll { eza -l --icons=auto --git --group-directories-first @(Get-NeonPathArgs $args) }
  function la { eza -la --icons=auto --git --group-directories-first @(Get-NeonPathArgs $args) }
  function lt { eza --tree --level=2 --icons=auto @(Get-NeonPathArgs $args) }
  Set-Alias -Name ls -Value Invoke-NeonLs -Option AllScope -Force
}

function which([string]$Command) {
  Get-Command -Name $Command -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue
}

# yazi + cd al salir
function y {
  $tmp = (New-TemporaryFile).FullName
  yazi @args --cwd-file="$tmp"
  $cwd = Get-Content -Path $tmp -Encoding UTF8 -ErrorAction SilentlyContinue
  if (-not [string]::IsNullOrEmpty($cwd) -and $cwd -ne $PWD.Path) {
    Set-Location -LiteralPath (Resolve-Path -LiteralPath $cwd).Path
  }
  Remove-Item -Path $tmp -ErrorAction SilentlyContinue
}

# Commit con IA (Claude Code headless) para lo que está en stage
function aic {
  $staged = git diff --cached --name-only 2>$null
  if (-not $staged) { Write-Host 'No hay cambios en stage (usa git add).'; return }
  if (-not (Test-Cmd claude)) { Write-Host 'Necesitas Claude Code (claude).'; return }
  $msg = (git diff --cached | claude -p 'Write a Conventional Commits message for this diff: imperative title of 72 chars max, optional bullet body. Reply ONLY with the message.') -join "`n"
  if ($msg) { git commit -e -m $msg }
}

# Worktree para un agente: wt <rama> [base]  →  ..\<repo>-<rama>
function wt([string]$Branch, [string]$Base) {
  if (-not $Branch) { Write-Host 'uso: wt <rama> [base]'; return }
  $root = git rev-parse --show-toplevel 2>$null
  if (-not $root) { Write-Host 'No estás en un repo git'; return }
  $dir = Join-Path (Split-Path $root -Parent) ((Split-Path $root -Leaf) + '-' + ($Branch -replace '/', '-'))
  git -C $root show-ref --verify --quiet "refs/heads/$Branch"
  if ($LASTEXITCODE -eq 0) { git -C $root worktree add $dir $Branch }
  elseif ($Base) { git -C $root worktree add -b $Branch $dir $Base }
  else { git -C $root worktree add -b $Branch $dir }
  if ($LASTEXITCODE -eq 0) { Set-Location $dir }
}

function cpwd { (Get-Location).Path | Set-Clipboard; Write-Host "Copiado: $((Get-Location).Path)" }

# Navegador a elección acoplado (web 5173 · web -b librewolf docs.rs · web --close) y
# teléfono junto al código (phone · phone mirror · phone run · phone stop)
function web { & (Join-Path $env:NEON_HOME 'bin\neon.ps1') web @args }
function phone { & (Join-Path $env:NEON_HOME 'bin\neon.ps1') phone @args }

$neonLocal = Join-Path $HOME '.config\neon\profile.local.ps1'
if (Test-Path $neonLocal) { . $neonLocal }
