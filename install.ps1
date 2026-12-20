<#
.SYNOPSIS
  Neon Vim Ultimate · instalador para Windows 10/11 (PowerShell 5.1 o 7+). No requiere admin.

.DESCRIPTION
  Una línea (PowerShell):
    irm https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.ps1 | iex
  Con opciones:
    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.ps1))) -Profiles web,backend,ai -Yes
  Desde el repo clonado:
    .\install.ps1 -Profiles ultimate -Yes

  Perfiles: web backend mobile data devops ai security extra  (o "ultimate": todos a la vez)
  -Opsec activa el modo OPSEC. -Only packages,python,ai,privacy,links,opsec,sync corre solo esos pasos (lo usa `neon fix`).
#>
[CmdletBinding()]
param(
  [string[]]$Profiles,
  [switch]$Yes,
  [switch]$NoPackages,
  [switch]$NoNvimSync,
  [switch]$LinkOnly,
  [switch]$SkipAgentIntegrations,
  [switch]$Opsec,
  [string[]]$Only,
  [string]$Dir = $(if ($env:NEON_DIR) { $env:NEON_DIR } else { Join-Path $HOME '.neon-vim' })
)

# Con `irm | iex` estas líneas corren en tu sesión: se restauran al terminar (ver rama del clon)
$NeonPrevEAP = $ErrorActionPreference
$NeonPrevPP = $ProgressPreference
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$NeonRepo = if ($env:NEON_REPO) { $env:NEON_REPO } else { 'https://github.com/haruxvi/Neo-vim-ultimate.git' }
$AllProfiles = @('web', 'backend', 'mobile', 'data', 'devops', 'ai', 'security', 'extra')
$DefaultProfiles = @('web', 'backend', 'mobile', 'data', 'devops', 'ai', 'security')
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$ProfilesExplicit = [bool]$Profiles
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

# Windows PowerShell 5.1 lee este archivo como ANSI (no tiene BOM: con BOM falla `irm | iex`).
# Símbolos como ━ ▸ ✔ → traen en UTF-8 bytes que en ANSI son comillas tipográficas y cortarían
# las cadenas: en el código van como [char]. En los comentarios no importa.
$NeonBar = [string][char]0x2501
$NeonArrow = [char]0x2192
function Write-Step([string]$m) { Write-Host "`n$($NeonBar * 2) $m" -ForegroundColor Magenta }
function Write-Info([string]$m) { Write-Host "$([char]0x25B8) $m" -ForegroundColor Cyan }
function Write-Ok([string]$m) { Write-Host "$([char]0x2714) $m" -ForegroundColor Green }
function Write-Warn([string]$m) { Write-Host "! $m" -ForegroundColor Yellow }
function Test-Cmd([string]$n) { [bool](Get-Command $n -ErrorAction SilentlyContinue) }
function Confirm-Neon([string]$q, [bool]$default = $true) {
  if ($Yes -or -not [Environment]::UserInteractive) { return $default }
  $hint = if ($default) { 'S/n' } else { 's/N' }
  $a = Read-Host "? $q [$hint]"
  if ([string]::IsNullOrWhiteSpace($a)) { return $default }
  return $a -match '^[sSyY]'
}
function Update-SessionPath {
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $user = [Environment]::GetEnvironmentVariable('Path', 'User')
  $env:Path = (@($env:Path -split ';') + @($user -split ';') + @($machine -split ';') | Where-Object { $_ } | Select-Object -Unique) -join ';'
  foreach ($v in 'JAVA_HOME', 'GOPATH') {
    $val = [Environment]::GetEnvironmentVariable($v, 'User')
    if ($val) { Set-Item -Path "env:$v" -Value $val }
  }
}

Update-SessionPath

# ── Repo ─────────────────────────────────────────────────────────────────────
$NeonHome = $null
# NEON_INSTALL_ROOT: la segunda etapa de `irm | iex` corre el script clonado como texto (sin $PSScriptRoot)
$NeonRoot = if ($PSScriptRoot) { $PSScriptRoot } else { $env:NEON_INSTALL_ROOT }
if ($NeonRoot -and (Test-Path (Join-Path $NeonRoot 'config\nvim'))) {
  $NeonHome = $NeonRoot
}
else {
  if (-not (Test-Cmd git)) {
    Write-Info 'Instalando Git (winget)...'
    winget install --id Git.Git -e --source winget --scope user
    Update-SessionPath
  }
  if (Test-Path (Join-Path $Dir '.git')) {
    Write-Info "Actualizando $Dir"
    git -C $Dir pull --ff-only
  }
  else {
    Write-Info "Clonando $NeonRepo $NeonArrow $Dir"
    git clone --filter=blob:none $NeonRepo $Dir
    if ($LASTEXITCODE -ne 0) { throw 'No pude clonar el repo' }
  }
  $forward = @{}
  foreach ($k in $PSBoundParameters.Keys) { if ($k -ne 'Dir') { $forward[$k] = $PSBoundParameters[$k] } }
  # Se carga como UTF-8: Windows PowerShell 5.1 leería el archivo como ANSI (acentos rotos)
  $env:NEON_INSTALL_ROOT = $Dir
  $code = [IO.File]::ReadAllText((Join-Path $Dir 'install.ps1'), [Text.Encoding]::UTF8)
  try { & ([scriptblock]::Create($code)) @forward }
  finally {
    Remove-Item Env:NEON_INSTALL_ROOT -ErrorAction SilentlyContinue
    $ErrorActionPreference = $NeonPrevEAP
    $ProgressPreference = $NeonPrevPP
  }
  return
}
$env:NEON_HOME = $NeonHome
$C = Join-Path $NeonHome 'config'

# ── Perfiles ─────────────────────────────────────────────────────────────────
# "ultimate" (o all / todo / full) = todos los perfiles a la vez: el IDE completo
function Expand-NeonProfiles([string[]]$list) {
  $out = foreach ($p in $list) { if ($p -in 'ultimate', 'all', 'todo', 'full') { $AllProfiles; 'ultimate' } else { $p } }
  @($out | Select-Object -Unique)
}
if ($Profiles) {
  $Profiles = Expand-NeonProfiles @($Profiles | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
}
elseif (-not $Yes -and -not $Only -and [Environment]::UserInteractive) {
  Write-Host @'

Perfiles disponibles
  web       TS/JS, React, Vue, Svelte, Angular, Astro, Tailwind, Prisma
  backend   Java/Spring Boot, Kotlin, Go, Python, C/C++, SQL, Docker, REST
  mobile    React Native, Flutter/Dart, Kotlin/Jetpack Compose (Android), iOS con xtool (vía WSL)
  data      Python + Jupyter (molten/jupytext), pandas/polars/sklearn, DuckDB, VisiData
  devops    Terraform, Kubernetes, Helm
  ai        Claude Code, Codex, Gemini CLI, OpenCode, Herdr
  security  nmap, wireshark, trivy, gitleaks, age, sops, mitmproxy
  extra     PHP, .NET, Ruby, Elixir, Scala, R, Julia, LaTeX, Zig, Typst, Clojure, Solidity
'@ -ForegroundColor Cyan
  Write-Host '  ultimate  TODOS los anteriores a la vez: el IDE completo, todo a mano (más descargas y espacio)' -ForegroundColor Green
  $ans = Read-Host "? Perfiles (Enter = $($DefaultProfiles -join ','), o 'ultimate')"
  if ($ans) {
    $ProfilesExplicit = $true
    $Profiles = Expand-NeonProfiles @($ans.ToLower() -split '[,\s]+' | Where-Object { $_ })
  }
  else { $Profiles = $DefaultProfiles }
}
else { $Profiles = $DefaultProfiles }
function Test-Profile([string]$p) { $Profiles -contains $p }

Write-Host "Neon Vim Ultimate · Windows · repo: $NeonHome" -ForegroundColor Cyan
Write-Info "Perfiles: $($Profiles -join ' ')"

# ── Paquetes (Scoop, sin admin) ──────────────────────────────────────────────
function Install-Scoop {
  $shims = Join-Path $HOME 'scoop\shims'
  if ((Test-Path (Join-Path $shims 'scoop.ps1')) -and (($env:Path -split ';') -notcontains $shims)) { $env:Path = "$shims;$env:Path" }
  if (Test-Cmd scoop) { return }
  Write-Step 'Scoop'
  $policy = Get-ExecutionPolicy
  if ($policy -in @('Restricted', 'AllSigned', 'Undefined')) {
    if (Confirm-Neon "Scoop necesita la política de ejecución 'RemoteSigned' para tu usuario. ¿Cambiarla?" $true) {
      Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    }
    else { throw 'Sin Scoop no puedo instalar los paquetes. Usa -NoPackages para solo enlazar configs.' }
  }
  $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  $scoopArgs = if ($isAdmin) { @('-RunAsAdmin') } else { @() } # p. ej. runners de CI
  Invoke-NeonRemoteScript 'https://get.scoop.sh' 'Scoop' $scoopArgs
  Update-SessionPath
  $shims = Join-Path $HOME 'scoop\shims'
  if ((Test-Path $shims) -and (($env:Path -split ';') -notcontains $shims)) { $env:Path = "$shims;$env:Path" }
  if (-not (Test-Cmd scoop)) { throw 'Scoop no quedó instalado' }
}

# Ejecuta un instalador oficial (irm | iex) en un proceso aparte para que un `exit` no corte este script
function Invoke-NeonRemoteScript([string]$url, [string]$name, [string[]]$scriptArgs = @()) {
  $tmp = Join-Path ([IO.Path]::GetTempPath()) ("neon-" + [guid]::NewGuid().ToString('N') + '.ps1')
  try {
    Invoke-RestMethod -Uri $url -OutFile $tmp
    $shell = if (Test-Cmd pwsh) { 'pwsh' } else { 'powershell' }
    & $shell -NoProfile -ExecutionPolicy Bypass -File $tmp @scriptArgs
    if ($LASTEXITCODE -ne 0) { Write-Warn "$name terminó con código $LASTEXITCODE" }
  }
  catch { Write-Warn "$name : $($_.Exception.Message)" }
  finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
}

function Get-ScoopInstalled { @(scoop list 6>$null | ForEach-Object { $_.Name }) }

function Install-ScoopApps([string]$label, [string[]]$apps) {
  if (-not $apps) { return }
  $installed = Get-ScoopInstalled
  $missing = @($apps | Where-Object { ($_ -split '/')[-1] -notin $installed })
  if (-not $missing) { Write-Ok "$label (ya instalado)"; return }
  Write-Info "scoop ($label): $($missing -join ' ')"
  foreach ($app in $missing) {
    Write-Host "    · $app" -ForegroundColor DarkGray
    # `| Out-Null` (no `*> $null`): evita el bug de pwsh 7.7 con post_install que llaman .exe
    try { scoop install $app 6>$null | Out-Null } catch { Write-Warn "$app : $($_.Exception.Message)" }
  }
  $installed = Get-ScoopInstalled
  $failed = @($missing | Where-Object { ($_ -split '/')[-1] -notin $installed })
  if ($failed) { Write-Warn "No se pudieron instalar ($label): $($failed -join ', '); continúo" } else { Write-Ok $label }
  Update-SessionPath
}

function Install-Packages {
  Install-Scoop
  Write-Step 'Paquetes (Scoop)'
  $buckets = @(scoop bucket list 6>$null | ForEach-Object { $_.Name })
  foreach ($b in 'main', 'extras', 'versions', 'java', 'nerd-fonts') {
    if ($b -notin $buckets) { try { scoop bucket add $b 6>$null | Out-Null } catch { Write-Warn "bucket $b" } }
  }
  $core = @('git', 'neovim', 'ripgrep', 'fd', 'fzf', 'bat', 'eza', 'zoxide', 'delta', 'lazygit', 'lazydocker', 'lazysql',
    'yazi', 'gh', 'jq', 'yq', 'starship', 'gcc', 'make', 'tree-sitter', 'unzip', '7zip', 'wget', 'tealdeer', 'glow',
    'fastfetch', 'uv', 'imagemagick', 'poppler', 'btop', 'hyperfine', 'tokei', 'dust', 'duf', 'xh',
    'versions/wezterm-nightly', 'nerd-fonts/IBMPlexMono-NF', 'nerd-fonts/JetBrainsMono-NF', 'nerd-fonts/NerdFontsSymbolsOnly')
  if (Test-Cmd git) { $core = @($core | Where-Object { $_ -ne 'git' }) }
  if (-not (Test-Cmd node)) { $core += 'nodejs-lts' }
  Install-ScoopApps 'core' $core
  if (Test-Profile 'web') { Install-ScoopApps 'web' @('pnpm', 'bun') }
  if ((Test-Profile 'backend') -or (Test-Profile 'mobile')) { Install-ScoopApps 'java' @('java/temurin21-jdk', 'java/temurin25-jdk', 'maven', 'gradle', 'kotlin') } # 25 al final: JAVA_HOME (jdtls lo necesita)
  if (Test-Profile 'backend') {
    # Rust: si ya tienes rustup se usa ese (el de Scoop cambiaría tu RUSTUP_HOME y con eso tu toolchain).
    # Si no, rustup con toolchain GNU (usa el gcc de Scoop, sin Visual Studio). Más rust-analyzer para Neovim
    $backend = @('go', 'sqlite', 'duckdb', 'grpcurl', 'protobuf', 'hurl')
    if (-not (Test-Cmd rustup)) { $backend += 'rustup-gnu' }
    Install-ScoopApps 'backend' $backend
    if (Test-Cmd rustup) {
      rustup component add rust-analyzer rust-src *> $null
      if ($LASTEXITCODE -eq 0) { Write-Ok 'Rust (GNU) + rust-analyzer' } else { Write-Warn 'rustup component add rust-analyzer' }
    }
  }
  # scrcpy: el teléfono (emulador o real) acoplado junto al código → neon phone
  if (Test-Profile 'mobile') { Install-ScoopApps 'mobile' @('extras/flutter', 'adb', 'scrcpy') }
  if (Test-Profile 'data') { Install-ScoopApps 'data' @('duckdb', 'sqlite', 'quarto') }
  if (Test-Profile 'devops') { Install-ScoopApps 'devops' @('terraform', 'kubectl', 'helm', 'k9s', 'kubectx', 'kubens', 'stern', 'kind', 'dive') }
  if (Test-Profile 'security') { Install-ScoopApps 'security' @('nmap', 'extras/wireshark', 'gping', 'doggo', 'trivy', 'gitleaks', 'age', 'sops', 'openssl', 'mitmproxy') }
  if (Test-Profile 'extra') { Install-ScoopApps 'extra' @('php', 'composer', 'ruby', 'dotnet-sdk', 'r', 'julia') }

  if ((Test-Profile 'mobile') -and -not (Test-Path "$env:ProgramFiles\Android\Android Studio")) {
    if (Confirm-Neon '¿Instalar Android Studio (SDK + emulador, ~3 GB, pide admin)?' $false) {
      winget install --id Google.AndroidStudio -e --source winget
    }
  }
  # iOS sin Mac: xtool (github.com/xtool-org/xtool) corre en Linux, así que en Windows va
  # dentro de WSL. `neon phone run` en un proyecto xtool ya lo llama vía wsl.exe.
  if (Test-Profile 'mobile') {
    $distros = @()
    if (Test-Cmd wsl.exe) {
      # sin las distros internas de Docker Desktop, Rancher Desktop o Podman: no tienen bash
      $list = @(wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", '').Trim() } |
          Where-Object { $_ -and $_ -notmatch '^(docker-desktop|rancher-desktop|podman-machine)' })
      if ($LASTEXITCODE -eq 0) { $distros = $list } # sin distros, wsl.exe imprime ayuda y sale con error
    }
    if ($distros.Count -gt 0) {
      Write-Info "iOS: xtool corre dentro de WSL ($($distros[0])). Instálalo ahí con el perfil mobile:"
      Write-Host "  wsl -d $($distros[0]) -- bash -c `"curl -fsSL https://raw.githubusercontent.com/haruxvi/Neo-vim-ultimate/main/install.sh | bash -s -- --profiles mobile --yes`"" -ForegroundColor DarkGray
      Write-Host '  y para el iPhone por USB: winget install usbipd  ·  usbipd attach --wsl --busid <id>' -ForegroundColor DarkGray
    }
    else { Write-Info 'iOS: xtool necesita una distro de WSL (la de Docker Desktop no sirve). Instálala con "wsl --install -d Ubuntu" (pide reiniciar) y corre install.sh dentro con el perfil mobile.' }
  }

  Write-Step 'Módulos de PowerShell'
  foreach ($m in 'Terminal-Icons', 'PSFzf') {
    if (Get-Module -ListAvailable -Name $m) { Write-Ok $m; continue }
    $done = $false
    $lastError = ''
    # PowerShellGet clásico primero (PSResourceGet a veces responde 404 con PSGallery)
    if (Test-Cmd Install-Module) {
      try { Install-Module -Name $m -Repository PSGallery -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop; $done = $true }
      catch { $lastError = $_.Exception.Message }
    }
    if (-not $done -and (Test-Cmd Install-PSResource)) {
      try { Install-PSResource -Name $m -Repository PSGallery -Scope CurrentUser -TrustRepository -Quiet -ErrorAction Stop; $done = $true }
      catch { $lastError = $_.Exception.Message }
    }
    if ($done) { Write-Ok $m } else { Write-Warn "Módulo $m : $lastError" }
  }
}

# Smart App Control (Windows 11) bloquea el python.exe sin firma de los venvs que crea uv. Con SAC
# encendido, los venvs nacen de un Python firmado de python.org: su python.exe también va firmado.
function Get-NeonSignedPython {
  $sac = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction SilentlyContinue).VerifiedAndReputablePolicyState
  if (-not $sac) { return $null }
  $signed = { param($p) $p -and (Test-Path $p) -and (Get-AuthenticodeSignature $p).Status -eq 'Valid' }
  if (Test-Cmd py) {
    foreach ($v in '3.13', '3.12') {
      $exe = (& py "-$v" -c 'import sys; print(sys.executable)' 2>$null | Out-String).Trim()
      if ($LASTEXITCODE -eq 0 -and (& $signed $exe)) { return $exe }
    }
  }
  # Sin uno a mano: Python 3.13 con el instalador oficial de python.org (Scoop, sin admin)
  if (Test-Cmd scoop) {
    Install-ScoopApps 'Python firmado (Smart App Control)' @('versions/python313')
    $exe = Join-Path $HOME 'scoop\apps\python313\current\python.exe'
    if (& $signed $exe) { return $exe }
  }
  Write-Warn 'Smart App Control está activo y no hay un Python firmado: los venvs pueden quedar bloqueados (neon doctor sac)'
  return $null
}

function Test-NeonPython([string]$py) {
  if (-not (Test-Path $py)) { return $false }
  try { & $py -c 'pass' 2>$null; return $LASTEXITCODE -eq 0 } catch { return $false }
}

# Crea (o rehace, si el sistema no deja correr su python.exe) un venv de Neon
function New-NeonVenv([string]$dir, [string]$python) {
  $py = Join-Path $dir 'Scripts\python.exe'
  if ((Test-Path $py) -and -not (Test-NeonPython $py)) {
    Write-Warn "El sistema bloquea $py : lo rehago"
    Remove-Item -Recurse -Force $dir
  }
  uv venv --allow-existing --python $python $dir *> $null
  return $py
}

function Install-Python {
  if (-not (Test-Cmd uv)) { Write-Warn 'uv no está instalado; omito entornos Python'; return }
  Write-Step 'Python (uv): provider de Neovim + kernel de datos'
  $data = Join-Path $env:LOCALAPPDATA 'neon'
  New-Item -ItemType Directory -Force -Path $data | Out-Null
  $signedPy = Get-NeonSignedPython
  $python = if ($signedPy) { $signedPy } else { '3.12' }
  $venv = Join-Path $data 'venv'
  $venvPy = New-NeonVenv $venv $python
  uv pip install --python $venvPy -q pynvim jupyter_client ipykernel jupytext nbformat pyperclip pillow requests websocket-client
  # molten necesita que exista el runtime dir de Jupyter (no lo crea)
  & $venvPy -c "import os; from jupyter_core.paths import jupyter_runtime_dir as d; os.makedirs(d(), exist_ok=True)" 2>$null
  Write-Ok "venv de Neovim: $venv"
  if (Test-Profile 'data') {
    $ds = Join-Path $data 'ds'
    $dsPy = New-NeonVenv $ds $python
    uv pip install --python $dsPy -q ipykernel ipython ipywidgets pandas numpy scipy matplotlib seaborn scikit-learn statsmodels polars pyarrow duckdb openpyxl plotly tqdm
    # PYTHONSTARTUP: los paneles de Spyder (variables, tablas y gráficos) desde que arranca el kernel
    $startup = Join-Path $NeonHome 'config\jupyter\neon_spyder.py'
    & $dsPy -m ipykernel install --user --name neon-ds --display-name 'Python (Neon DS)' --env PYTHONSTARTUP $startup *> $null
    foreach ($tool in 'jupyterlab', 'visidata', 'harlequin') { uv tool install -q --python $python $tool *> $null }
    Write-Ok "Kernel Jupyter 'neon-ds' + JupyterLab + VisiData + Harlequin"
  }
}

function Install-AI {
  if (-not (Test-Profile 'ai')) { return }
  Write-Step 'IA agéntica'
  if (-not (Test-Cmd claude)) {
    Write-Info 'Instalando Claude Code (instalador oficial)'
    Invoke-NeonRemoteScript 'https://claude.ai/install.ps1' 'Claude Code'
  }
  if (-not (Test-Cmd herdr)) {
    Write-Info 'Instalando Herdr (instalador oficial)'
    Invoke-NeonRemoteScript 'https://herdr.dev/install.ps1' 'Herdr'
  }
  Update-SessionPath
  if (Test-Cmd npm) {
    $npmPkgs = @()
    if (-not (Test-Cmd codex)) { $npmPkgs += '@openai/codex' }
    if (-not (Test-Cmd gemini)) { $npmPkgs += '@google/gemini-cli' }
    if (-not (Test-Cmd opencode)) { $npmPkgs += 'opencode-ai' }
    if ($npmPkgs) {
      Write-Info "npm install -g $($npmPkgs -join ' ')"
      npm install -g --silent @npmPkgs *> $null
      if ($LASTEXITCODE -ne 0) { Write-Warn 'npm: algún agente CLI falló' }
    }
  }
  if ((Test-Cmd herdr) -and -not $SkipAgentIntegrations -and (Confirm-Neon '¿Instalar integraciones de Herdr (hooks de estado/sesión) para los agentes detectados?' $true)) {
    foreach ($a in 'claude', 'codex', 'opencode') {
      if (Test-Cmd $a) { herdr integration install $a *> $null; if ($LASTEXITCODE -eq 0) { Write-Ok "herdr $([char]0x2194) $a" } else { Write-Warn "herdr integration $a" } }
    }
  }
  Write-Ok 'Agentes: claude, codex, gemini, opencode · orquestador: herdr'
}

# ── Enlaces (junctions y copias: no requiere modo desarrollador) ─────────────
function Backup-Path([string]$p) {
  if (Test-Path -LiteralPath $p) {
    $item = Get-Item -LiteralPath $p -Force
    if ($item.LinkType) {
      # Borra solo el enlace (nunca el contenido del destino)
      if ($item.PSIsContainer) { [IO.Directory]::Delete($p, $false) } else { [IO.File]::Delete($p) }
      return
    }
    $bak = "$p.bak-$Stamp"
    Move-Item -LiteralPath $p -Destination $bak
    Write-Warn "Respaldo: $bak"
  }
}
function New-NeonJunction([string]$target, [string]$path) {
  if (Test-Path -LiteralPath $path) {
    $item = Get-Item -LiteralPath $path -Force
    if ($item.LinkType -and ($item.Target -contains $target -or "$($item.Target)" -eq $target)) { return }
  }
  Backup-Path $path
  New-Item -ItemType Directory -Force -Path (Split-Path $path -Parent) | Out-Null
  New-Item -ItemType Junction -Path $path -Target $target | Out-Null
  Write-Ok ($path -replace [regex]::Escape($HOME), '~')
}
function Copy-NeonFile([string]$source, [string]$dest) {
  New-Item -ItemType Directory -Force -Path (Split-Path $dest -Parent) | Out-Null
  if ((Test-Path $dest) -and ((Get-FileHash $dest).Hash -eq (Get-FileHash $source).Hash)) { return }
  if (Test-Path $dest) { Copy-Item $dest "$dest.bak-$Stamp"; Write-Warn "Respaldo: $dest.bak-$Stamp" }
  Copy-Item $source $dest -Force
  Write-Ok ($dest -replace [regex]::Escape($HOME), '~')
}

function Set-NeonLinks {
  Write-Step 'Enlazando configuraciones'
  $nvimCfg = Join-Path $env:LOCALAPPDATA 'nvim'
  $existing = Get-Item -LiteralPath $nvimCfg -Force -ErrorAction SilentlyContinue
  if ($existing -and -not $existing.LinkType) {
    $nvimData = Join-Path $env:LOCALAPPDATA 'nvim-data'
    if (Test-Path $nvimData) { Move-Item $nvimData "$nvimData.bak-$Stamp"; Write-Warn "Respaldo: $nvimData.bak-$Stamp" }
  }
  New-NeonJunction (Join-Path $C 'nvim') $nvimCfg
  New-NeonJunction (Join-Path $C 'wezterm') (Join-Path $HOME '.config\wezterm')
  New-NeonJunction (Join-Path $C 'yazi') (Join-Path $env:APPDATA 'yazi\config')
  New-NeonJunction (Join-Path $C 'herdr\scripts') (Join-Path $env:APPDATA 'herdr\scripts')
  Copy-NeonFile (Join-Path $C 'herdr\config.windows.toml') (Join-Path $env:APPDATA 'herdr\config.toml')
  Copy-NeonFile (Join-Path $C 'lazygit\config.yml') (Join-Path $env:APPDATA 'lazygit\config.yml')
  Copy-NeonFile (Join-Path $C 'starship\starship.toml') (Join-Path $HOME '.config\starship.toml')
  Copy-NeonFile (Join-Path $C 'bat\config') (Join-Path $env:APPDATA 'bat\config')
  $wtFragments = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\Fragments\NeonVimUltimate'
  Copy-NeonFile (Join-Path $C 'windows-terminal\neon.json') (Join-Path $wtFragments 'neon.json')

  # Perfil de PowerShell 7: agrega una línea (no reemplaza tu perfil)
  $line = ". `"$(Join-Path $C 'powershell\profile.ps1')`"  # neon-vim-ultimate"
  $prof = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
  New-Item -ItemType Directory -Force -Path (Split-Path $prof -Parent) | Out-Null
  if (-not (Test-Path $prof)) { New-Item -ItemType File -Path $prof | Out-Null }
  if (-not (Select-String -Path $prof -Pattern 'neon-vim-ultimate' -SimpleMatch -Quiet)) {
    Add-Content -Path $prof -Value "`n$line"
    Write-Ok "Perfil de PowerShell: $prof"
  }

  if (Test-Cmd git) {
    $inc = (Join-Path $C 'git\neon.gitconfig') -replace '\\', '/'
    $current = @(git config --global --get-all include.path 2>$null)
    if ($current -notcontains $inc) { git config --global --add include.path $inc; Write-Ok '~/.gitconfig incluye neon.gitconfig (delta, alias)' }
  }
  if (Test-Cmd bat) { bat cache --build *> $null }
}

function Write-NeonSettings {
  $file = if ($env:NEON_SETTINGS) { $env:NEON_SETTINGS } else { Join-Path $HOME '.config\neon\settings.json' }
  New-Item -ItemType Directory -Force -Path (Split-Path $file -Parent) | Out-Null
  if ((Test-Path $file) -and -not $ProfilesExplicit) { Write-Ok "Conservo tus ajustes: $file"; return }
  $obj = if (Test-Path $file) { Get-Content $file -Raw | ConvertFrom-Json } else { [pscustomobject]@{} }
  $prof = [ordered]@{}
  foreach ($p in 'web', 'backend', 'mobile', 'data', 'devops', 'ai', 'extra', 'ultimate') { $prof[$p] = (Test-Profile $p) }
  $obj | Add-Member -NotePropertyName profiles -NotePropertyValue ([pscustomobject]$prof) -Force
  # UTF-8 sin BOM (Windows PowerShell 5.1 agrega BOM con -Encoding UTF8)
  [IO.File]::WriteAllText($file, ($obj | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding $false))
  Write-Ok "Perfiles guardados en $file"
}

function Invoke-NvimSync {
  Update-SessionPath
  if (-not (Test-Cmd nvim)) { Write-Warn 'nvim no está en el PATH; omito la sincronización'; return }
  Write-Step 'Neovim: plugins, LSPs y parsers (la primera vez tarda varios minutos)'
  $boot = (Join-Path $NeonHome 'scripts\nvim-bootstrap.lua') -replace '\\', '/'
  # stdin vacío: ningún plugin puede quedarse esperando input en modo headless.
  # NEON_SYNC=1: con el modo OPSEC, Neovim solo descarga cuando se lo pides así.
  $env:NEON_SYNC = '1'
  try { $null | nvim --headless -c "lua dofile([[$boot]])" }
  finally { Remove-Item Env:NEON_SYNC -ErrorAction SilentlyContinue }
}

# Telemetría que no se apaga con una variable de la shell (las variables del usuario de Windows,
# que PowerShell lee antes del perfil, Go, Flutter/Dart, Gemini, Codex): la lógica de `neon fix privacy`
function Set-NeonPrivacy {
  if (-not (Test-Cmd node)) { Write-Warn 'Sin Node no puedo apagar la telemetría de Go/Flutter/Gemini/Codex (luego: neon fix privacy)'; return }
  Write-Step 'Privacidad: telemetría apagada'
  & node (Join-Path $NeonHome 'lib\neon-doctor.mjs') fix privacy --yes
  if ($LASTEXITCODE -ne 0) { Write-Warn 'Revisa: neon doctor privacy' }
}

function Enable-NeonOpsec {
  if (-not (Test-Cmd node)) { Write-Warn 'El modo OPSEC necesita Node: instálalo y corre neon opsec on'; return }
  & node (Join-Path $NeonHome 'lib\neon-opsec.mjs') on
  if ($LASTEXITCODE -ne 0) { Write-Warn 'neon opsec on falló' }
}

# ── Main ─────────────────────────────────────────────────────────────────────
if ($Only) {
  foreach ($s in @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })) {
    switch ($s) {
      'packages' { Install-Packages }
      'python' { Install-Python }
      'ai' { Install-AI }
      'privacy' { Set-NeonPrivacy }
      'links' { Set-NeonLinks }
      'opsec' { Enable-NeonOpsec }
      'sync' { Invoke-NvimSync }
      default { throw "Paso desconocido: $s (packages, python, ai, privacy, links, opsec, sync)" }
    }
  }
  return
}
if (-not $NoPackages -and -not $LinkOnly) {
  Install-Packages
  Install-Python
  Install-AI
  Set-NeonPrivacy
}
Set-NeonLinks
Write-NeonSettings
$wantOpsec = $Opsec.IsPresent
if (-not $wantOpsec -and (Test-Profile 'security') -and -not $Yes -and [Environment]::UserInteractive) {
  $wantOpsec = Confirm-Neon '¿Activar el modo OPSEC (sin IA, sin descargas automáticas, git y toolchains endurecidos)?' $false
}
if ($wantOpsec) { Enable-NeonOpsec }
if (-not $NoNvimSync -and -not $LinkOnly) { Invoke-NvimSync }

Write-Host @"

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  Neon Vim Ultimate listo  (Windows, perfiles: $($Profiles -join ' '))
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  1. Abre WezTerm (o Windows Terminal → perfil "Neon · PowerShell 7")
  2. herdr          → workspace de agentes (prefix ctrl+b, ayuda prefix+?)
  3. nvim           → :LazyHealth para revisar, <leader>? atajos
  4. claude         → inicia sesión; en Herdr usa /ide para conectarlo a Neovim
  5. gh auth login  → para Octo (PRs en Neovim) y gitlinker
  Actualizar: neon update · ¿Algo falla? neon fix · Ajustes: ~/.config/neon/settings.json
"@ -ForegroundColor Cyan
