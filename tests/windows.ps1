<#
  Neon Vim Ultimate · pruebas de uso en Windows: PowerShell, git, terminal, CLI, Herdr e instalador.
    pwsh -NoProfile -File tests\windows.ps1 [-Filter texto] [-SkipInstaller] [-SkipHerdr]
  Herdr se prueba en una sesión aislada ("neontest"): no toca tus sesiones.
#>
param([string]$Filter, [switch]$SkipInstaller, [switch]$SkipHerdr)

$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Profile7 = Join-Path $Repo 'config\powershell\profile.ps1'
$env:Path = (@($env:Path -split ';') + @([Environment]::GetEnvironmentVariable('Path', 'User') -split ';') +
  @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';') | Where-Object { $_ } | Select-Object -Unique) -join ';'
if (-not $env:JAVA_HOME) { $env:JAVA_HOME = [Environment]::GetEnvironmentVariable('JAVA_HOME', 'User') }
$Tmp = Join-Path ([IO.Path]::GetTempPath()) ("neon-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $Tmp | Out-Null

$script:Pass = 0; $script:Fail = 0; $script:Skip = 0; $script:Failed = @()
class SkipTest : Exception { SkipTest([string]$m) : base($m) { } }
function Skip([string]$why) { throw [SkipTest]::new($why) }
function Assert([bool]$cond, [string]$msg) { if (-not $cond) { throw $msg } }
function Section([string]$t) { Write-Host "`n▌ $t" -ForegroundColor Magenta }
function Need([string]$bin) { if (-not (Get-Command $bin -ErrorAction SilentlyContinue)) { Skip "$bin no está instalado" } }
function Test-Case([string]$Name, [scriptblock]$Body) {
  if ($Filter -and $Name -notmatch [regex]::Escape($Filter)) { return }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try {
    $null = & $Body
    $script:Pass++
    Write-Host ("  ✔ {0}  ({1} ms)" -f $Name, $sw.ElapsedMilliseconds) -ForegroundColor Green
  }
  catch {
    if ($_.Exception -is [SkipTest]) { $script:Skip++; Write-Host "  ○ $Name — omitido: $($_.Exception.Message)" -ForegroundColor DarkGray }
    else {
      $script:Fail++; $script:Failed += $Name; Write-Host "  ✘ $Name`n      $($_.Exception.Message)" -ForegroundColor Red
      # En GitHub Actions el fallo queda como anotación (legible sin bajar los logs)
      if ($env:GITHUB_ACTIONS -eq 'true') {
        $msg = ("$($_.Exception.Message)" -replace '%', '%25' -replace "`r", '' -replace "`n", '%0A')
        Write-Host ("::error title=Windows · {0}::{1}" -f ($Name -replace '[:,]', ' '), $msg.Substring(0, [Math]::Min(1500, $msg.Length)))
      }
    }
  }
}
# Ejecuta código en un pwsh nuevo con el perfil de Neon cargado (como una terminal real)
function Invoke-WithProfile([string]$code, [hashtable]$envVars = @{}) {
  $file = Join-Path $Tmp ("p-" + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.ps1')
  Set-Content -Path $file -Value ". '$Profile7' 2>`$null`n$code" -Encoding utf8
  $saved = @{}
  foreach ($k in $envVars.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $envVars[$k]) }
  try { (pwsh -NoProfile -File $file 2>&1 | Out-String) }
  finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
}
function New-TestRepo([string]$name) {
  $dir = Join-Path $Tmp $name
  New-Item -ItemType Directory -Path $dir | Out-Null
  git -C $dir init -q -b main 2>&1 | Out-Null
  git -C $dir config user.name 'neon-test'; git -C $dir config user.email 'neon-test@example.invalid'
  Set-Content -Path (Join-Path $dir 'README.md') -Value '# demo'
  git -C $dir add -A; git -C $dir commit -q -m 'init: demo' 2>&1 | Out-Null
  return $dir
}

Write-Host "Neon Vim Ultimate · pruebas Windows · $(Get-Date -Format 'yyyy-MM-dd HH:mm')" -ForegroundColor Cyan
Write-Host "repo: $Repo · temporal: $Tmp" -ForegroundColor DarkGray

# ═════════════════════════════════════════════════════════════════════════════
Section 'PowerShell 7 con el perfil de Neon'

Test-Case 'el perfil carga sin errores' {
  $o = Invoke-WithProfile '($Error | Where-Object { $_.Exception.Message -notmatch "predictive|virtual terminal" }).Count'
  Assert ($o.Trim() -eq '0') "errores al cargar el perfil: $o"
}
Test-Case 'el perfil carga en menos de 2,5 s' {
  $o = pwsh -NoProfile -Command "`$sw=[Diagnostics.Stopwatch]::StartNew(); . '$Profile7' 2>`$null; `$sw.ElapsedMilliseconds"
  $ms = [int]($o | Select-Object -Last 1)
  Write-Host "      carga: $ms ms" -ForegroundColor DarkGray
  Assert ($ms -lt 2500) "carga lenta: $ms ms"
}
Test-Case 'funciones y alias disponibles' {
  $o = Invoke-WithProfile '"y","aic","wt","cpwd","which","ll","la","lt","v","vim","g","lg","ld","h","web","phone" | ForEach-Object { if (-not (Get-Command $_ -ErrorAction SilentlyContinue)) { "FALTA:$_" } }'
  Assert ($o -notmatch 'FALTA') $o
}
Test-Case 'variables de entorno (NEON_HOME, EDITOR, YAZI_FILE_ONE, FZF)' {
  $o = Invoke-WithProfile '"$env:NEON_HOME|$env:EDITOR|$(Test-Path $env:YAZI_FILE_ONE)|$($env:FZF_DEFAULT_OPTS -match "f8579a")"'
  Assert ($o.Trim() -eq "$Repo|nvim|True|True") "obtenido: $o"
}
Test-Case 'Starship activo en el prompt' {
  $o = Invoke-WithProfile '"$env:STARSHIP_SHELL"'
  Assert ($o.Trim() -eq 'pwsh') "STARSHIP_SHELL=$o"
}
Test-Case 'ls usa eza con íconos y carpetas primero' {
  Need eza
  New-Item -ItemType Directory -Path (Join-Path $Tmp 'eza\zcarpeta') -Force | Out-Null
  Set-Content (Join-Path $Tmp 'eza\a.txt') 'x'
  $o = Invoke-WithProfile "Set-Location '$Tmp\eza'; ls | Out-String"
  Assert ($o -match 'zcarpeta' -and $o -match 'a\.txt') "salida: $o"
  Assert ($o.IndexOf('zcarpeta') -lt $o.IndexOf('a.txt')) 'las carpetas no van primero'
}
Test-Case 'zoxide: z salta a una carpeta visitada' {
  Need zoxide
  $target = Join-Path $Tmp 'proyecto-zoxide'
  New-Item -ItemType Directory -Path $target | Out-Null
  $o = Invoke-WithProfile "zoxide add '$target'; z proyecto-zoxide; (Get-Location).Path" @{ _ZO_DATA_DIR = (Join-Path $Tmp 'zo') }
  Assert ($o.Trim() -eq $target) "z llevó a: $o"
}
Test-Case 'wt crea un worktree para un agente y entra' {
  $repo = New-TestRepo 'wt-repo'
  $o = Invoke-WithProfile "Set-Location '$repo'; wt feature/login *> `$null; (Get-Location).Path"
  $expected = Join-Path $Tmp 'wt-repo-feature-login'
  Assert ($o.Trim() -eq $expected) "quedó en: $o"
  Assert ((git -C $repo worktree list | Out-String) -match 'feature/login') 'el worktree no aparece en git'
}
Test-Case 'aic sin cambios en stage avisa (no llama a la IA)' {
  $repo = New-TestRepo 'aic-repo'
  $o = Invoke-WithProfile "Set-Location '$repo'; aic"
  Assert ($o -match 'No hay cambios en stage') "salida: $o"
}
Test-Case 'cpwd copia la carpeta actual al portapapeles' {
  if ($env:CI) { Skip 'sin portapapeles en CI' }
  Set-Clipboard -Value 'neon-prueba'
  if ((Get-Clipboard) -ne 'neon-prueba') { Skip 'el portapapeles de Windows no responde ahora (otra app lo tiene tomado)' }
  $o = Invoke-WithProfile "Set-Location '$Tmp'; cpwd *> `$null; Get-Clipboard"
  Assert ($o.Trim() -eq $Tmp) "portapapeles: $o"
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Git + delta'

Test-Case 'neon.gitconfig incluido una sola vez' {
  $inc = @(git config --global --get-all include.path | Where-Object { $_ -match 'neon.gitconfig' })
  Assert ($inc.Count -eq 1) "includes: $($inc -join ', ')"
}
Test-Case 'delta como pager y editor nvim' {
  Assert ((git config core.pager) -eq 'delta') "core.pager=$(git config core.pager)"
  Assert ((git config core.editor) -eq 'nvim') "core.editor=$(git config core.editor)"
}
Test-Case 'alias git lg / st funcionan' {
  $repo = New-TestRepo 'alias-repo'
  Assert ((git -C $repo --no-pager lg -1 2>&1 | Out-String) -match 'init: demo') 'git lg sin el commit'
  Assert ((git -C $repo st 2>&1 | Out-String) -match '## main') 'git st no muestra la rama'
}
Test-Case 'delta renderiza un diff' {
  Need delta
  $repo = New-TestRepo 'delta-repo'
  Add-Content (Join-Path $repo 'README.md') 'nueva línea neon'
  $o = git -C $repo -c color.ui=always diff | delta --paging=never 2>&1 | Out-String
  Assert ($o -match 'nueva línea neon') "delta: $o"
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Terminal y estética'

Test-Case 'WezTerm carga la config y usa BlexMono Nerd Font' {
  Need wezterm
  $o = wezterm ls-fonts --text 'Neon' 2>&1 | Out-String
  if ($o -match 'Application Control|Control de aplicaciones|Could not create process') { Skip 'Windows (Smart App Control) bloquea wezterm' }
  Assert ($o -match 'BlexMono') "fuente: $o"
}
Test-Case 'Nerd Fonts instaladas (BlexMono, JetBrainsMono, Symbols)' {
  $fonts = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\Windows\Fonts", "$env:WINDIR\Fonts" -ErrorAction SilentlyContinue | ForEach-Object Name) -join "`n"
  foreach ($f in 'BlexMono', 'JetBrainsMono', 'SymbolsNerdFont') { Assert ($fonts -match $f) "falta la fuente $f" }
}
Test-Case 'fragmento de Windows Terminal con esquema Neon Osaka' {
  $frag = "$env:LOCALAPPDATA\Microsoft\Windows Terminal\Fragments\NeonVimUltimate\neon.json"
  Assert (Test-Path $frag) 'no existe el fragmento'
  $j = Get-Content $frag -Raw | ConvertFrom-Json
  Assert ($j.schemes[0].name -eq 'Neon Osaka') 'esquema distinto'
  Assert ($j.profiles.Count -ge 2) 'faltan perfiles'
}
Test-Case 'config de Neovim enlazada (junction) al repo' {
  $item = Get-Item "$env:LOCALAPPDATA\nvim" -Force
  Assert ($item.LinkType -eq 'Junction') "LinkType=$($item.LinkType)"
  Assert ("$($item.Target)" -like '*\config\nvim') "apunta a: $($item.Target)"
  Assert (Test-Path "$env:LOCALAPPDATA\nvim\lua\neon\init.lua") 'la junction no expone la config'
}
Test-Case 'starship, lazygit, bat y yazi con la config de Neon' {
  Assert (Test-Path "$HOME\.config\starship.toml") 'falta starship.toml'
  Assert ((Get-Content "$env:APPDATA\lazygit\config.yml" -Raw) -match 'diffRenderers') 'lazygit sin delta'
  Assert ((Get-Content "$env:APPDATA\bat\config" -Raw) -match 'Solarized') 'bat sin tema'
  Assert (Test-Path "$env:APPDATA\yazi\config\theme.toml") 'yazi sin tema'
}
Test-Case 'bat tiene el tema Solarized (dark)' {
  Need bat
  Assert ((bat --list-themes 2>&1 | Out-String) -match 'Solarized \(dark\)') 'falta el tema'
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Herramientas de terminal: uso real'

Test-Case 'ripgrep encuentra texto en el repo' { Need rg; Assert ((rg -l 'Hold it Cowboy' $Repo | Out-String) -match 'discipline.lua') 'rg no encontró' }
Test-Case 'fd encuentra archivos por patrón' { Need fd; Assert ((fd -e toml . (Join-Path $Repo 'config') | Out-String) -match 'starship.toml') 'fd no encontró' }
Test-Case 'fzf filtra (modo no interactivo)' { Need fzf; Assert (('alpha', 'neon', 'beta' | fzf --filter=neo | Out-String).Trim() -eq 'neon') 'fzf' }
Test-Case 'jq y yq transforman JSON/YAML' {
  Need jq; Need yq
  Assert (('{"a":{"b":42}}' | jq '.a.b').Trim() -eq '42') 'jq'
  Assert (('a:' + "`n" + '  b: 42' | yq '.a.b').Trim() -eq '42') 'yq'
}
Test-Case 'sqlite3 y duckdb ejecutan SQL' {
  Need sqlite3; Need duckdb
  Assert ((sqlite3 ':memory:' 'select 40+2;').Trim() -eq '42') 'sqlite3'
  Assert ((duckdb -csv -noheader -c 'select 40+2' | Out-String).Trim() -eq '42') 'duckdb'
}
Test-Case 'hurl hace un request real (servidor local)' {
  Need hurl
  $port = Get-Random -Minimum 18100 -Maximum 18999
  Set-Content (Join-Path $Tmp 'index.html') 'hola neon'
  $srv = Start-Process python -ArgumentList '-m', 'http.server', $port, '--bind', '127.0.0.1', '--directory', $Tmp -PassThru -WindowStyle Hidden
  try {
    Start-Sleep -Milliseconds 1800
    $file = Join-Path $Tmp 'req.hurl'
    Set-Content $file "GET http://127.0.0.1:$port/index.html`nHTTP 200`n[Asserts]`nbody contains `"neon`""
    $o = hurl --test $file 2>&1 | Out-String
    Assert ($LASTEXITCODE -eq 0) "hurl: $o"
  }
  finally { Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue }
}
Test-Case 'age cifra y descifra' {
  Need age; Need age-keygen
  $key = Join-Path $Tmp 'key.txt'
  age-keygen -o $key 2>&1 | Out-Null
  $recipient = (Select-String -Path $key -Pattern 'public key: (\S+)').Matches[0].Groups[1].Value
  Set-Content (Join-Path $Tmp 'secreto.txt') 'neon-secret'
  age -r $recipient -o (Join-Path $Tmp 'secreto.age') (Join-Path $Tmp 'secreto.txt')
  Assert ((age -d -i $key (Join-Path $Tmp 'secreto.age')).Trim() -eq 'neon-secret') 'no descifró'
}
Test-Case 'gitleaks: el repo no tiene secretos' {
  Need gitleaks
  $o = gitleaks detect --no-banner --source $Repo --redact 2>&1 | Out-String
  Assert ($LASTEXITCODE -eq 0) "gitleaks encontró algo: $o"
}
Test-Case 'openssl genera bytes aleatorios' { Need openssl; Assert ((openssl rand -hex 8).Trim().Length -eq 16) 'openssl' }

# herramienta → @(argumentos de versión, perfil que la instala; core = siempre)
$versions = [ordered]@{
  nvim = @('--version', 'core'); git = @('--version', 'core'); gh = @('--version', 'core'); lazygit = @('--version', 'core')
  lazydocker = @('--version', 'core'); lazysql = @('--version', 'core'); yazi = @('--version', 'core'); eza = @('--version', 'core')
  bat = @('--version', 'core'); delta = @('--version', 'core'); zoxide = @('--version', 'core'); starship = @('--version', 'core')
  btop = @('--version', 'core'); glow = @('--version', 'core'); tldr = @('--version', 'core'); xh = @('--version', 'core')
  dust = @('--version', 'core'); duf = @('--version', 'core'); hyperfine = @('--version', 'core'); tokei = @('--version', 'core')
  fastfetch = @('--version', 'core'); uv = @('--version', 'core'); 'tree-sitter' = @('--version', 'core'); gcc = @('--version', 'core')
  make = @('--version', 'core'); node = @('--version', 'core'); wezterm = @('--version', 'core')
  pnpm = @('--version', 'web'); bun = @('--version', 'web')
  java = @('-version', 'backend'); mvn = @('--version', 'backend'); gradle = @('--version', 'backend'); go = @('version', 'backend')
  cargo = @('--version', 'backend'); 'rust-analyzer' = @('--version', 'backend'); kotlin = @('-version', 'backend')
  sqlite3 = @('--version', 'backend'); duckdb = @('--version', 'backend'); hurl = @('--version', 'backend')
  flutter = @('--version', 'mobile'); dart = @('--version', 'mobile')
  terraform = @('-version', 'devops'); kubectl = @('version --client', 'devops'); helm = @('version', 'devops'); k9s = @('version', 'devops')
  claude = @('--version', 'ai'); codex = @('--version', 'ai'); gemini = @('--version', 'ai'); opencode = @('--version', 'ai'); herdr = @('--version', 'ai')
  'jupyter-lab' = @('--version', 'data'); vd = @('--version', 'data'); harlequin = @('--version', 'data')
  nmap = @('--version', 'security'); trivy = @('--version', 'security'); doggo = @('--version', 'security'); gping = @('--version', 'security')
}
$settingsFile = "$HOME\.config\neon\settings.json"
$enabled = @('core')
if (Test-Path $settingsFile) {
  $p = (Get-Content $settingsFile -Raw | ConvertFrom-Json).profiles
  foreach ($prop in $p.PSObject.Properties) { if ($prop.Value) { $enabled += $prop.Name } }
}
# 'security' no se guarda en settings.json: sus herramientas se verifican solo si están instaladas
Test-Case ("herramientas de los perfiles activos responden ({0} en catálogo)" -f $versions.Count) {
  $bad = @(); $blocked = @(); $checked = 0
  foreach ($k in $versions.Keys) {
    $args_, $profile_ = $versions[$k]
    $present = [bool](Get-Command $k -ErrorAction SilentlyContinue)
    if (-not $present) { if ($enabled -contains $profile_) { $bad += "$k (no instalado, perfil $profile_)" }; continue }
    $checked++
    $global:LASTEXITCODE = 0
    $text = try { & $k @($args_ -split ' ') 2>&1 | Out-String } catch { $_.Exception.Message }
    if ($text -match 'Application Control|Control de aplicaciones|Could not create process') { $blocked += $k }
    elseif ($text -match 'Unknown binary|is not installed for the toolchain') {
      # rustup deja el proxy de rust-analyzer aunque el componente no esté (pasa en el runner de GitHub)
      $checked--
      if ($enabled -contains $profile_) { $bad += "$k (falta: rustup component add $k)" }
    }
    elseif ($LASTEXITCODE -ne 0) { $bad += "$k (exit $LASTEXITCODE)" }
  }
  Write-Host "      $checked herramientas verificadas (perfiles: $($enabled -join ', '))" -ForegroundColor DarkGray
  if ($blocked) { Write-Host "      ⚠ bloqueadas por Smart App Control de Windows: $($blocked -join ', ')" -ForegroundColor Yellow }
  Assert ($bad.Count -eq 0) ("fallaron: " + ($bad -join ', '))
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Herdr (sesión aislada "neontest")'

if ($SkipHerdr) { Write-Host '  ○ omitido por -SkipHerdr' -ForegroundColor DarkGray }
else {
  $herdrOk = [bool](Get-Command herdr -ErrorAction SilentlyContinue)
  if ($herdrOk) {
    $sess = (herdr session list --json | ConvertFrom-Json).sessions | Where-Object name -eq 'neontest'
    if (-not ($sess -and $sess.running)) {
      Start-Process -FilePath (Get-Command herdr).Source -ArgumentList '--session', 'neontest', 'server' -WindowStyle Hidden
      Start-Sleep -Milliseconds 2500
      $sess = (herdr session list --json | ConvertFrom-Json).sessions | Where-Object name -eq 'neontest'
    }
    $env:HERDR_SOCKET_PATH = $sess.socket_path
    $env:HERDR_BIN_PATH = (Get-Command herdr).Source
  }
  $hrepo = New-TestRepo 'herdr-repo'
  $script:ws = $null; $script:root = $null

  Test-Case 'servidor aislado responde' {
    if (-not $herdrOk) { Skip 'herdr no está instalado' }
    $r = herdr workspace create --cwd $hrepo --label neontest --no-focus | ConvertFrom-Json
    $script:ws = $r.result.workspace.workspace_id; $script:root = $r.result.root_pane.pane_id
    Assert ($script:ws -and $script:root) "respuesta: $($r | ConvertTo-Json -Depth 5)"
  }
  function Get-TabPanes { @((herdr pane list | ConvertFrom-Json).result.panes | Where-Object { $_.workspace_id -eq $script:ws }) }
  $node = Join-Path $Repo 'config\herdr\scripts\neon-herdr.mjs'

  Test-Case 'prefix+f: abre el panel lateral de yazi y lo cierra (toggle)' {
    if (-not $script:root) { Skip 'sin workspace de prueba' }
    $env:HERDR_ACTIVE_PANE_ID = $script:root; $env:HERDR_ACTIVE_PANE_CWD = $hrepo
    node $node files
    Start-Sleep -Milliseconds 800
    $panes = Get-TabPanes
    Assert ($panes.Count -eq 2) "paneles tras abrir: $($panes.Count)"
    Assert (@($panes | Where-Object label -eq 'neon-files').Count -eq 1) 'sin panel neon-files'
    node $node files
    Start-Sleep -Milliseconds 800
    Assert ((Get-TabPanes).Count -eq 1) 'el toggle no cerró el panel'
  }
  Test-Case 'prefix+i: layout IDE (nvim + agente + shell)' {
    if (-not $script:root) { Skip 'sin workspace de prueba' }
    $env:HERDR_ACTIVE_PANE_ID = $script:root; $env:HERDR_ACTIVE_PANE_CWD = $hrepo
    node $node ide
    Start-Sleep -Milliseconds 1500
    Assert ((Get-TabPanes).Count -eq 3) "paneles del layout: $((Get-TabPanes).Count)"
  }
  Test-Case '<leader>ah: Neovim envía contexto a un agente de Herdr' {
    if (-not $script:root) { Skip 'sin workspace de prueba' }
    $split = herdr pane split $script:root --direction down --ratio 0.6 --cwd $hrepo --no-focus | ConvertFrom-Json
    $agentPane = $split.result.pane.pane_id
    Start-Sleep -Milliseconds 1500
    # Herdr reconoce un agente por el proceso en primer plano del panel (y no acepta prompts si no
    # lo es). El doble de prueba es un cmd.exe llamado claude.exe: firmado por Microsoft, así que
    # Smart App Control lo deja correr, y ejecuta lo que le escriben como haría un agente.
    $fakeAgent = Join-Path $Tmp 'agente\claude.exe'
    New-Item -ItemType Directory -Force (Split-Path $fakeAgent) | Out-Null
    Copy-Item "$env:WINDIR\System32\cmd.exe" $fakeAgent -Force
    herdr pane run $agentPane "& '$fakeAgent'" 2>&1 | Out-Null
    $detected = $null
    for ($i = 0; $i -lt 20 -and -not $detected; $i++) {
      Start-Sleep -Milliseconds 500
      $detected = (herdr agent list | ConvertFrom-Json).result.agents | Where-Object pane_id -eq $agentPane
    }
    Assert ($null -ne $detected) "Herdr no detectó el agente de prueba en $agentPane"
    $file = Join-Path $hrepo 'README.md'
    $env:NEON_TEST_FILE = $file; $env:NEON_TEST_PANE = $agentPane; $env:NEON_TEST_MSG = 'echo NEONTEST_OK'
    $o = $null | nvim --headless -c "lua dofile([[$((Join-Path $Repo 'tests\nvim\herdr_send.lua') -replace '\\','/')]])" 2>&1 | Out-String
    Assert ($o -match 'RESULT=Enviado al agente') "Neovim: $o"
    # La shell del panel puede tardar en mostrarlo si el equipo está ocupado (starship, git):
    # se relee la pantalla hasta 20 s
    $screen = ''
    for ($i = 0; $i -lt 20 -and $screen -notmatch 'NEONTEST_OK'; $i++) {
      Start-Sleep -Seconds 1
      $screen = herdr pane read $agentPane --source recent --lines 60 | Out-String
    }
    Assert ($screen -match 'NEONTEST_OK') "el agente no recibió el mensaje: $screen"
    Assert ($screen -match '@README\.md#L1') "el agente no recibió la @mención: $screen"
  }
  if ($herdrOk) {
    if ($script:ws) { herdr workspace close $script:ws 2>&1 | Out-Null }
    herdr session stop neontest 2>&1 | Out-Null
    herdr session delete neontest 2>&1 | Out-Null
    Remove-Item Env:HERDR_SOCKET_PATH, Env:HERDR_ACTIVE_PANE_ID, Env:HERDR_ACTIVE_PANE_CWD -ErrorAction SilentlyContinue
  }
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Instaladores y utilidades'

Test-Case 'install.ps1 -LinkOnly es idempotente (sin respaldos nuevos al repetir)' {
  if ($SkipInstaller) { Skip '-SkipInstaller' }
  $roots = "$env:LOCALAPPDATA", "$env:APPDATA", "$HOME\.config", (Split-Path $PROFILE -Parent)
  $count = { @(Get-ChildItem $roots -Filter '*.bak-*' -Depth 2 -ErrorAction SilentlyContinue).Count }
  # La 1ª corrida pone al día las copias (Herdr, lazygit, Windows Terminal...) si el repo
  # cambió, y respalda las viejas: eso es lo esperado. Desde la 2ª no debe cambiar nada.
  foreach ($i in 1..3) {
    if ($i -eq 2) { $before = & $count }
    $o = pwsh -NoProfile -File (Join-Path $Repo 'install.ps1') -LinkOnly -Yes 2>&1 | Out-String
    Assert ($LASTEXITCODE -eq 0) "corrida $i falló: $o"
  }
  Assert ((& $count) -eq $before) 'se crearon respaldos nuevos al repetir: no es idempotente'
  $lines = @(Select-String -Path (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1') -Pattern 'neon-vim-ultimate')
  Assert ($lines.Count -eq 1) "líneas de Neon en el perfil: $($lines.Count)"
}
Test-Case 'install.ps1 -Profiles ultimate guarda todos los perfiles' {
  if ($SkipInstaller) { Skip '-SkipInstaller' }
  $file = Join-Path $Tmp 'settings-ultimate.json'
  $saved = $env:NEON_SETTINGS; $env:NEON_SETTINGS = $file
  try { $o = pwsh -NoProfile -File (Join-Path $Repo 'install.ps1') -Profiles ultimate -LinkOnly -Yes 2>&1 | Out-String }
  finally { $env:NEON_SETTINGS = $saved }
  Assert ($LASTEXITCODE -eq 0) "falló: $o"
  $p = (Get-Content $file -Raw | ConvertFrom-Json).profiles
  foreach ($k in 'web', 'backend', 'mobile', 'data', 'devops', 'ai', 'extra', 'ultimate') { Assert ($p.$k -eq $true) "perfil $k no quedó activo: $($p | ConvertTo-Json -Compress)" }
}
Test-Case 'install.ps1 -Only corre pasos sueltos (los usa neon fix)' {
  if ($SkipInstaller) { Skip '-SkipInstaller' }
  $o = pwsh -NoProfile -File (Join-Path $Repo 'install.ps1') -Only nada -Yes 2>&1 | Out-String
  Assert ($LASTEXITCODE -ne 0 -and $o -match 'Paso desconocido') "aceptó un paso que no existe: $o"
  $o = pwsh -NoProfile -File (Join-Path $Repo 'install.ps1') -Only links -Profiles none -Yes 2>&1 | Out-String
  Assert ($LASTEXITCODE -eq 0) "-Only links falló: $o"
}
Test-Case 'settings.json en UTF-8 sin BOM y válido' {
  $f = "$HOME\.config\neon\settings.json"
  $bytes = [IO.File]::ReadAllBytes($f)
  Assert (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB)) 'tiene BOM'
  $j = Get-Content $f -Raw | ConvertFrom-Json
  Assert ($null -ne $j.profiles.backend) 'sin perfiles'
}
Test-Case 'neon doctor funciona' {
  $o = pwsh -NoProfile -File (Join-Path $Repo 'bin\neon.ps1') doctor 2>&1 | Out-String
  Assert ($o -match '✔ nvim' -and $o -match 'BlexMono') "doctor: $o"
}
Test-Case 'neon doctor: cada problema común trae cómo arreglarlo' {
  Need node
  $o = node (Join-Path $Repo 'lib\neon-doctor.mjs') doctor --json | Out-String | ConvertFrom-Json
  $ids = @($o.checks | ForEach-Object id)
  foreach ($id in 'settings', 'links', 'nvim', 'font', 'treesitter', 'sac', 'privacy', 'opsec', 'neovim') { Assert ($ids -contains $id) "falta el chequeo $id" }
  $bare = @($o.checks | Where-Object { $_.status -eq 'fail' -and -not $_.fix.label } | ForEach-Object id)
  Assert ($bare.Count -eq 0) "fallan sin decir cómo arreglarlo: $($bare -join ', ')"
}
Test-Case 'neon fix repara un settings.json roto y deja respaldo' {
  Need node
  $file = Join-Path $Tmp 'fix-settings.json'
  [IO.File]::WriteAllText($file, "{`n  // mis perfiles`n  `"profiles`": { `"web`": `"si`", `"backed`": true, },`n}`n")
  $saved = $env:NEON_SETTINGS
  $env:NEON_SETTINGS = $file
  try { node (Join-Path $Repo 'lib\neon-doctor.mjs') fix settings --yes | Out-Null; $code = $LASTEXITCODE }
  finally { $env:NEON_SETTINGS = $saved }
  Assert ($code -eq 0) "neon fix salió con $code"
  $p = (Get-Content $file -Raw | ConvertFrom-Json).profiles
  Assert ($p.web -eq $true -and $p.backend -eq $true -and $p.PSObject.Properties.Name -notcontains 'backed') "quedó: $($p | ConvertTo-Json -Compress)"
  Assert (@(Get-ChildItem "$file.bak-*").Count -eq 1) 'sin respaldo .bak'
}
Test-Case 'OPSEC: un .git/config ajeno no ejecuta nada (fsmonitor, hooks) y se apaga limpio' {
  Need node; Need git
  $home2 = Join-Path $Tmp 'opsec-home'
  New-Item -ItemType Directory -Force -Path $home2 | Out-Null
  $settings = Join-Path $home2 'settings.json'
  $opsec = Join-Path $Repo 'lib\neon-opsec.mjs'
  # os.homedir() de Node usa USERPROFILE: así neon opsec escribe en la carpeta de prueba
  $invoke = {
    param([string]$action)
    $saved = @($env:USERPROFILE, $env:NEON_SETTINGS)
    $env:USERPROFILE = $home2; $env:NEON_SETTINGS = $settings
    try { node $opsec $action | Out-Null; $LASTEXITCODE }
    finally { $env:USERPROFILE = $saved[0]; $env:NEON_SETTINGS = $saved[1] }
  }
  Assert ((& $invoke 'on') -eq 0) 'neon opsec on falló'
  $envFile = Join-Path $home2 '.config\neon\opsec.env'
  Assert (Test-Path $envFile) 'no creó opsec.env'
  Assert ((Get-Content $settings -Raw) -match '"opsec": true') 'settings.json sin security.opsec'
  $repo = New-TestRepo 'opsec-evil'
  $pwned = (Join-Path $Tmp 'opsec-pwned') -replace '\\', '/'
  # Un .git/config ajeno que ejecuta un comando en cada git status, y un hook que corre al commitear
  git -C $repo config core.fsmonitor "echo x > '$pwned.fsmonitor'; false"
  [IO.File]::WriteAllText((Join-Path $repo '.git\hooks\pre-commit'), "#!/bin/sh`necho x > '$pwned.hook'`n")
  Push-Location $repo
  try {
    git status *> $null
    if (-not (Test-Path "$pwned.fsmonitor")) { Skip 'control: este git no ejecutó core.fsmonitor ni sin OPSEC' }
    Remove-Item "$pwned.fsmonitor"
    # Las mismas variables que carga el perfil de PowerShell desde opsec.env
    $before = @{}
    foreach ($line in Get-Content $envFile) {
      if ($line -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        $before[$Matches[1]] = [Environment]::GetEnvironmentVariable($Matches[1])
        [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2])
      }
    }
    try { git status *> $null; git commit -q --allow-empty -m opsec *> $null }
    finally { foreach ($k in $before.Keys) { [Environment]::SetEnvironmentVariable($k, $before[$k]) } }
    Assert (-not (Test-Path "$pwned.fsmonitor")) 'con OPSEC, git status ejecutó el core.fsmonitor del repo'
    Assert (-not (Test-Path "$pwned.hook")) 'con OPSEC, git commit ejecutó el hook del repo'
  }
  finally { Pop-Location }
  if (Get-Command starship -ErrorAction SilentlyContinue) {
    $env:STARSHIP_CONFIG = Join-Path $home2 '.config\neon\starship-opsec.toml'
    try { $err = starship print-config 2>&1 | Where-Object { $_ -is [Management.Automation.ErrorRecord] } | Out-String }
    finally { Remove-Item Env:STARSHIP_CONFIG -ErrorAction SilentlyContinue }
    Assert (-not $err.Trim()) "starship-opsec.toml: $err"
  }
  Assert ((& $invoke 'off') -eq 0) 'neon opsec off falló'
  Assert (-not (Test-Path $envFile)) 'neon opsec off no borró opsec.env'
  Assert ((Get-Content $settings -Raw) -match '"opsec": false') 'settings.json sigue con OPSEC'
}
Test-Case 'neon sin argumentos muestra la ayuda' {
  $o = pwsh -NoProfile -File (Join-Path $Repo 'bin\neon.ps1') 2>&1 | Out-String
  Assert ($o -match 'update' -and $o -match 'doctor') "ayuda: $o"
}
Test-Case 'install.sh rechaza Git Bash/MSYS con un mensaje claro' {
  $bash = "$env:ProgramFiles\Git\bin\bash.exe"
  if (-not (Test-Path $bash)) { Skip 'Git Bash no está instalado' }
  $o = & $bash (Join-Path $Repo 'install.sh') --link-only 2>&1 | Out-String
  Assert ($LASTEXITCODE -ne 0 -and $o -match 'install.ps1') "salida: $o"
}
Test-Case 'install.sh --help muestra las opciones' {
  $bash = "$env:ProgramFiles\Git\bin\bash.exe"
  if (-not (Test-Path $bash)) { Skip 'Git Bash no está instalado' }
  $o = & $bash (Join-Path $Repo 'install.sh') --help 2>&1 | Out-String
  Assert ($o -match '--profiles' -and $o -match '--link-only') "ayuda: $o"
}
Test-Case 'neon-herdr.mjs: sintaxis y uso' {
  Need node
  node --check (Join-Path $Repo 'config\herdr\scripts\neon-herdr.mjs')
  Assert ($LASTEXITCODE -eq 0) 'error de sintaxis'
  $o = node (Join-Path $Repo 'config\herdr\scripts\neon-herdr.mjs') 2>&1 | Out-String
  Assert ($o -match 'uso:' -and $o -match 'web\|phone') "sin ayuda (o sin web/phone): $o"
}

# ═════════════════════════════════════════════════════════════════════════════
Section 'Navegador y teléfono acoplados (neon web / neon phone)'

$Web = Join-Path $Repo 'lib\neon-web.mjs'
$Phone = Join-Path $Repo 'lib\neon-mobile.mjs'
Test-Case 'lib/*.mjs: sintaxis' {
  Need node
  foreach ($f in Get-ChildItem (Join-Path $Repo 'lib') -Filter *.mjs) { node --check $f.FullName; Assert ($LASTEXITCODE -eq 0) "error de sintaxis en $($f.Name)" }
}
Test-Case 'detecta los navegadores instalados (Edge siempre está en Windows)' {
  Need node
  $list = node $Web --list --json | ConvertFrom-Json
  Assert (@($list).id -contains 'edge') "lista: $(@($list).id -join ', ')"
  Assert (@($list | Where-Object default).Count -eq 1) 'debe haber exactamente un navegador por defecto'
}
Test-Case 'resuelve puerto, localhost, dominio, archivo y búsqueda' {
  Need node
  $cases = [ordered]@{ '5173' = 'http://localhost:5173'; ':8080/api' = 'http://localhost:8080/api'; 'localhost:3000' = 'http://localhost:3000'; 'react.dev' = 'https://react.dev'; 'como usar useEffect' = 'https://duckduckgo.com/?q=como%20usar%20useEffect' }
  foreach ($k in $cases.Keys) {
    $url = (node $Web $k --dry-run --json | ConvertFrom-Json).url
    Assert ($url -eq $cases[$k]) "'$k' → $url (esperaba $($cases[$k]))"
  }
  $readme = (node $Web (Join-Path $Repo 'README.md') --dry-run --json | ConvertFrom-Json).url
  Assert ($readme -like 'file:///*README.md') "archivo → $readme"
}
Test-Case 'Chromium usa un perfil de desarrollo aislado; Firefox/Zen tu ventana' {
  Need node
  $edge = node $Web 3000 -b edge --dry-run --json | ConvertFrom-Json
  Assert ($edge.args -match '^--user-data-dir=' -and $edge.args -contains '--new-window') "args edge: $($edge.args -join ' ')"
  $def = node $Web 3000 -b edge --profile default --private --dry-run --json | ConvertFrom-Json
  Assert (-not ($def.args -match '^--user-data-dir=') -and $def.args -contains '--inprivate') "perfil normal/privado: $($def.args -join ' ')"
  $gecko = (node $Web --list --json | ConvertFrom-Json) | Where-Object family -eq 'gecko' | Select-Object -First 1
  if ($gecko) {
    $g = node $Web 3000 -b $gecko.id --dry-run --json | ConvertFrom-Json
    Assert ($g.args -contains '-new-window') "args $($gecko.id): $($g.args -join ' ')"
  }
}
Test-Case 'navegador inexistente o no instalado: error claro' {
  Need node
  $o = node $Web x -b no-existe --dry-run 2>&1 | Out-String
  Assert ($LASTEXITCODE -ne 0 -and $o -match 'desconocido') "salida: $o"
  $missing = @('safari', 'arc', 'orion') | Select-Object -First 1
  $o = node $Web x -b $missing --dry-run 2>&1 | Out-String
  Assert ($LASTEXITCODE -ne 0 -and $o -match 'no está instalado') "salida: $o"
}
Test-Case 'URL con & ; $( ) llega intacta a la shell del panel (sin inyección)' {
  Need node
  $url = 'https://x.dev/?a=1&b=2;$(whoami)`n'''
  $env:NEON_URL = $url; $env:NEON_WEB = $Web
  $line = node -e "import(require('url').pathToFileURL(process.env.NEON_WEB).href).then(m => console.log(m.shellLine(['Write-Output', process.env.NEON_URL], true)))"
  Remove-Item Env:NEON_URL, Env:NEON_WEB
  $o = (pwsh -NoProfile -Command $line | Out-String).Trim()
  Assert ($o -eq $url) "la shell recibió: $o (línea: $line)"
}
Test-Case 'neon web --default no pisa un settings.json con errores' {
  Need node
  $file = Join-Path $Tmp 'settings-roto.json'
  Set-Content $file '{ "profiles": { "web": true }, }' -NoNewline
  $saved = $env:NEON_SETTINGS; $env:NEON_SETTINGS = $file
  try { $o = node $Web --default edge 2>&1 | Out-String } finally { $env:NEON_SETTINGS = $saved }
  Assert ($LASTEXITCODE -ne 0 -and $o -match 'no es JSON') "salida: $o"
  Assert ((Get-Content $file -Raw) -eq '{ "profiles": { "web": true }, }') 'el archivo fue modificado'
}
Test-Case 'dev servers: detecta uno real con su título' {
  Need node
  $py = Join-Path $env:LOCALAPPDATA 'neon\venv\Scripts\python.exe'
  $runs = (Test-Path $py) -and $(try { & $py -c 'pass' 2>$null; $LASTEXITCODE -eq 0 } catch { $false })
  # Smart App Control puede bloquear el python.exe sin firma del venv: cualquier Python sirve para el servidor
  if (-not $runs) { $py = (Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
  if (-not $py) { Skip 'sin un python que pueda correr' }
  $dir = Join-Path $Tmp 'devsrv'; New-Item -ItemType Directory -Path $dir | Out-Null
  Set-Content (Join-Path $dir 'index.html') '<html><head><title>Neon Dev</title></head></html>'
  $srv = Start-Process $py -ArgumentList '-m', 'http.server', '4321', '--bind', '127.0.0.1', '--directory', $dir -PassThru -WindowStyle Hidden
  try {
    $hit = $null
    for ($i = 0; $i -lt 10 -and -not $hit; $i++) { Start-Sleep -Milliseconds 700; $hit = (node $Web --servers --json | ConvertFrom-Json) | Where-Object port -eq 4321 }
    Assert ($hit -and $hit.title -eq 'Neon Dev') "detectado: $($hit | ConvertTo-Json -Compress)"
  }
  finally { taskkill /PID $srv.Id /T /F *> $null }
}
Test-Case 'neon web / web / phone desde la terminal (perfil cargado)' {
  $o = Invoke-WithProfile 'web 5173 --dry-run --json; neon web --list --json | Out-Null; "code=$LASTEXITCODE"'
  Assert ($o -match '"url":"http://localhost:5173"' -and $o -match 'code=0') "salida: $o"
  $o = Invoke-WithProfile 'phone help'
  Assert ($o -match 'list' -and $o -match 'mirror') "ayuda de phone: $o"
}
Test-Case 'el helper de ventanas responde (monitor y terminal)' {
  $o = powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $Repo 'lib\neon-dock.ps1') -Action info | ConvertFrom-Json
  Assert ($o.work.Count -eq 4 -and $o.work[2] -gt 300 -and $o.dock[2] -lt $o.work[2]) "info: $($o | ConvertTo-Json -Compress)"
}
Test-Case 'acopla Edge al lado de una "terminal", reutiliza y restaura (NEON_TEST_GUI=1)' {
  if ($env:NEON_TEST_GUI -ne '1') { Skip 'abre ventanas reales: corre con NEON_TEST_GUI=1' }
  Add-Type -Name F -Namespace NeonTest -MemberDefinition @'
[DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(System.IntPtr h, int a, out RECT r, int s);
[DllImport("user32.dll")] public static extern bool IsWindow(System.IntPtr h);
[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(System.IntPtr c);
public struct RECT { public int L, T, R, B; }
'@
  [NeonTest.F]::SetProcessDpiAwarenessContext([IntPtr]-4) | Out-Null
  function Get-Frame([long]$h) { $r = New-Object NeonTest.F+RECT; [NeonTest.F]::DwmGetWindowAttribute([IntPtr]$h, 9, [ref]$r, 16) | Out-Null; @($r.L, $r.T, ($r.R - $r.L), ($r.B - $r.T)) }
  $dummy = Start-Process powershell.exe -PassThru -ArgumentList '-NoProfile', '-Command', "Add-Type -AssemblyName System.Windows.Forms; `$f = New-Object Windows.Forms.Form; `$f.Text = 'neon-dock-test'; `$f.Width = 700; `$f.Height = 500; [void]`$f.ShowDialog()"
  $hwnd = 0
  for ($i = 0; $i -lt 60 -and $hwnd -eq 0; $i++) { Start-Sleep -Milliseconds 200; $dummy.Refresh(); $hwnd = $dummy.MainWindowHandle.ToInt64() }
  $before = Get-Frame $hwnd
  $saved = @{ NEON_DOCK_TERMINAL = $env:NEON_DOCK_TERMINAL; NEON_STATE_DIR = $env:NEON_STATE_DIR }
  $env:NEON_DOCK_TERMINAL = "$hwnd"; $env:NEON_STATE_DIR = Join-Path $Tmp 'dock-state'
  try {
    $r = node $Web 'https://example.com' -b edge --json | ConvertFrom-Json
    Assert ($r.placed -and $r.tiled) "no se acopló: $($r | ConvertTo-Json -Compress)"
    $browser = Get-Frame $r.hwnd; $term = Get-Frame $hwnd
    Assert (($browser -join ',') -eq ($r.rect -join ',')) "navegador en $($browser -join ',') (esperado $($r.rect -join ','))"
    Assert ([Math]::Abs(($term[0] + $term[2]) - $browser[0]) -le 1) "la terminal ($($term -join ',')) no quedó pegada al navegador ($($browser -join ','))"
    $again = node $Web 'https://example.org' -b edge --json | ConvertFrom-Json
    Assert ($again.reused) 'la segunda URL debería ir como pestaña a la ventana acoplada'
    node $Web --close | Out-Null
    Start-Sleep -Seconds 2
    Assert (-not [NeonTest.F]::IsWindow([IntPtr]$r.hwnd)) 'la ventana acoplada sigue abierta'
    $after = Get-Frame $hwnd
    Assert (($after -join ',') -eq ($before -join ',')) "la terminal no volvió a su tamaño: $($after -join ',') vs $($before -join ',')"
  }
  finally {
    Stop-Process -Id $dummy.Id -Force -ErrorAction SilentlyContinue
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  }
}
Test-Case 'neon phone: emuladores, teléfonos y simuladores (SDK simulado)' {
  Need node
  $sdk = Join-Path $Tmp 'fake-sdk'
  New-Item -ItemType Directory -Force "$sdk\emulator", "$sdk\platform-tools", "$sdk\bin" | Out-Null
  Set-Content "$sdk\emulator\emulator.cmd" -Encoding ascii -Value "@echo off`r`nif `"%1`"==`"-list-avds`" (`r`n  echo INFO    ^| Storing crashdata`r`n  echo Pixel_8_API_35`r`n  echo Small_Phone`r`n)"
  Set-Content "$sdk\platform-tools\adb.cmd" -Encoding ascii -Value "@echo off`r`nif `"%1`"==`"devices`" (`r`n  echo List of devices attached`r`n  echo emulator-5554          device product:sdk model:sdk_gphone64 device:emu transport_id:1`r`n  echo R58N12345XY            device usb:1-1 product:o1s model:SM_G991B device:o1s transport_id:2`r`n  goto :eof`r`n)`r`nif `"%3`"==`"emu`" ( echo Pixel_8_API_35& echo OK& goto :eof )`r`nif `"%4`"==`"wm`" ( echo Physical size: 1080x2400& goto :eof )"
  Set-Content "$sdk\bin\scrcpy.cmd" -Encoding ascii -Value '@echo off'
  $saved = @{ ANDROID_HOME = $env:ANDROID_HOME; PATH = $env:PATH }
  $env:ANDROID_HOME = $sdk; $env:PATH = "$sdk\bin;$env:PATH"
  try {
    $list = node $Phone list --json | ConvertFrom-Json
    $kinds = @($list | ForEach-Object { "$($_.kind):$($_.name)" })
    Assert ($kinds -contains 'android-running:Pixel_8_API_35' -and $kinds -contains 'android-avd:Small_Phone' -and $kinds -contains 'android-device:SM G991B') "lista: $($kinds -join ' | ')"
    $plan = node $Phone start Small --dry-run --json | ConvertFrom-Json
    Assert ($plan.emulator -contains '-no-window' -and $plan.mirror -contains '--always-on-top') "plan: $($plan | ConvertTo-Json -Compress)"
    $plan = node $Phone mirror R58N --dry-run --json | ConvertFrom-Json
    Assert ($null -eq $plan.emulator -and $plan.mirror -contains 'R58N12345XY') "mirror: $($plan | ConvertTo-Json -Compress)"
    $o = node $Phone start Nokia3310 --dry-run 2>&1 | Out-String
    Assert ($LASTEXITCODE -ne 0 -and $o -match 'Nada coincide') "nombre inexistente: $o"
  }
  finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
}
Test-Case 'neon phone run: detecta Flutter, Expo, React Native, Android, KMP y Capacitor' {
  Need node
  $cases = [ordered]@{
    xtool          = @{ 'xtool.yml' = "version: 1`nbundleID: com.example.Hello"; 'Package.swift' = '// swift-tools-version: 6.0' }
    flutter        = @{ 'pubspec.yaml' = 'name: demo' }
    expo           = @{ 'package.json' = '{"dependencies":{"expo":"~52.0.0"}}' }
    'react-native' = @{ 'package.json' = '{"dependencies":{"react-native":"0.76.0"}}' }
    capacitor      = @{ 'package.json' = '{"dependencies":{"@capacitor/core":"6.0.0"}}' }
    android        = @{ 'gradlew.bat' = '@echo off'; 'app\build.gradle.kts' = 'android { defaultConfig { applicationId = "com.neon.demo" } }' }
    kmp            = @{ 'gradlew.bat' = '@echo off'; 'composeApp\build.gradle.kts' = 'applicationId = "com.neon.kmp"' }
  }
  foreach ($kind in $cases.Keys) {
    $dir = Join-Path $Tmp "mob-$kind"
    foreach ($f in $cases[$kind].Keys) { $p = Join-Path $dir $f; New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; Set-Content $p $cases[$kind][$f] }
    Push-Location $dir
    try { $plan = node $Phone run --dry-run --json | ConvertFrom-Json } finally { Pop-Location }
    Assert ($plan.type -eq $kind) "$kind → $($plan | ConvertTo-Json -Compress)"
    # iOS sin Mac: en Windows xtool corre dentro de WSL con shell de login
    if ($kind -eq 'xtool') { Assert ($plan.cmd[0] -eq 'wsl.exe' -and $plan.cmd[-1] -eq 'xtool dev') "xtool → $($plan.cmd -join ' ')" }
  }
  Assert ($plan.launch -eq 'com.neon.kmp') "applicationId no leído: $($plan.launch)"
}
Test-Case 'xtool usa tu distro de WSL, no la interna de Docker Desktop' {
  Need node
  $url = ([Uri](Join-Path $Repo 'lib\neon-mobile.mjs')).AbsoluteUri
  $code = "import('$url').then((m) => console.log([m.userDistro('docker-desktop\r\nUbuntu-24.04\r\n'), m.userDistro('docker-desktop\n')].join('|')))"
  $got = node -e $code
  Assert ($got -eq 'Ubuntu-24.04|') "obtenido: $got"
}
Test-Case 'Herdr: atajos de navegador (prefix+shift+o) y teléfono (prefix+m)' {
  foreach ($cfg in 'config.toml', 'config.windows.toml') {
    $t = Get-Content (Join-Path $Repo "config\herdr\$cfg") -Raw
    Assert ($t -match 'key = "prefix\+shift\+o"' -and $t -match 'neon-herdr\.mjs" web' -and $t -match 'key = "prefix\+m"' -and $t -match 'neon-herdr\.mjs" phone') "faltan atajos en $cfg"
  }
}

# ── Resultado ────────────────────────────────────────────────────────────────
Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
Write-Host ("`nResultado: {0} ✔  ·  {1} ✘  ·  {2} omitidos" -f $script:Pass, $script:Fail, $script:Skip) -ForegroundColor Cyan
if ($script:Failed) { Write-Host ("Fallaron: " + ($script:Failed -join ' · ')) -ForegroundColor Red }
exit $script:Fail
