# ── Neon Vim Ultimate · acopla ventanas junto a la terminal (Windows) ─────
# Lo usa lib/neon-dock.mjs para dejar el navegador o el teléfono al lado del código,
# como el navegador de Wave o el simulador acoplado en VS Code. Responde con JSON.
# Compatible con Windows PowerShell 5.1 (arranca más rápido que pwsh).
#
#   info                         monitor y ventana de la terminal
#   launch  -Exe -ArgB64 ...     abre un programa y acopla su ventana nueva
#   place   -Process ...         acopla una ventana nueva de un proceso ya abierto
#   close   -Hwnd                cierra una ventana (WM_CLOSE, sin matar el proceso)
#   restore -Hwnd -Rect [-Max]   devuelve la terminal a su tamaño anterior
# Los argumentos del programa llegan en base64 (-ArgB64): con -File, un valor que empieza
# con "-" (como --new-window) se confundiría con un parámetro de este script.
[CmdletBinding()]
param(
  [ValidateSet('info', 'launch', 'place', 'close', 'restore')] [string]$Action = 'info',
  [string]$Exe = '',
  [string]$ArgB64 = '',
  [string]$Process = '',
  [ValidateSet('right', 'left', 'full')] [string]$Side = 'right',
  [int]$Percent = 40,
  [int]$Width = 0,
  [double]$Aspect = 0,
  [switch]$Tile,
  [switch]$TopMost,
  [long]$Terminal = 0,
  [long]$Hwnd = 0,
  [int]$OwnerPid = 0, # close/restore: solo si la ventana sigue siendo de ese proceso (los hwnd se reciclan)
  [string]$Rect = '',
  [switch]$Max,
  [int]$Timeout = 25
)
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class NeonDock {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; }
  public delegate bool EnumProc(IntPtr h, IntPtr l);

  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
  [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int idx);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
  [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
  [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
  [DllImport("user32.dll")] static extern IntPtr GetWindowDpiAwarenessContext(IntPtr h);
  [DllImport("user32.dll")] static extern int GetAwarenessFromDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromRect(ref RECT r, uint flags);

  // Ventanas sin soporte de DPI: si invaden un monitor con otra escala, Windows las reescala
  static bool Unaware(IntPtr hw) {
    try { return GetAwarenessFromDpiAwarenessContext(GetWindowDpiAwarenessContext(hw)) == 0; } catch (Exception) { return false; }
  }

  // Coordenadas en píxeles físicos en todos los monitores (si no, Windows las escala)
  public static void DpiAware() {
    try { if (SetProcessDpiAwarenessContext(new IntPtr(-4))) return; } catch (Exception) { }
    try { SetProcessDPIAware(); } catch (Exception) { }
  }

  public static long Foreground() { return GetForegroundWindow().ToInt64(); }

  // Área de trabajo (sin barra de tareas) del monitor de la ventana: [x, y, w, h]
  public static int[] WorkArea(long hwnd) {
    IntPtr mon = MonitorFromWindow(new IntPtr(hwnd), 2); // MONITOR_DEFAULTTONEAREST
    MONITORINFO mi = new MONITORINFO();
    mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
    GetMonitorInfo(mon, ref mi);
    RECT r = mi.rcWork;
    return new int[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
  }

  public static int[] Bounds(long hwnd) {
    RECT r;
    GetWindowRect(new IntPtr(hwnd), out r);
    return new int[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
  }

  public static string Title(long hwnd) {
    StringBuilder sb = new StringBuilder(512);
    GetWindowText(new IntPtr(hwnd), sb, sb.Capacity);
    return sb.ToString();
  }

  public static string ClassName(long hwnd) {
    StringBuilder sb = new StringBuilder(256);
    GetClassName(new IntPtr(hwnd), sb, sb.Capacity);
    return sb.ToString();
  }

  // Ventanas principales visibles de los procesos indicados, en orden Z (la de arriba primero)
  public static List<long> Windows(string[] names) {
    HashSet<string> wanted = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    foreach (string n in names) wanted.Add(n.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? n.Substring(0, n.Length - 4) : n);
    Dictionary<uint, string> cache = new Dictionary<uint, string>();
    List<long> found = new List<long>();
    EnumWindows(delegate (IntPtr h, IntPtr l) {
      if (!IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true; // GW_OWNER: diálogos
      if ((GetWindowLong(h, -20) & 0x80) != 0) return true;                      // WS_EX_TOOLWINDOW
      RECT r;
      GetWindowRect(h, out r);
      if (r.Right - r.Left < 120 || r.Bottom - r.Top < 120) return true;
      uint pid;
      GetWindowThreadProcessId(h, out pid);
      string name;
      if (!cache.TryGetValue(pid, out name)) {
        try { name = Process.GetProcessById((int)pid).ProcessName; } catch (Exception) { name = ""; }
        cache[pid] = name;
      }
      if (wanted.Contains(name)) found.Add(h.ToInt64());
      return true;
    }, IntPtr.Zero);
    return found;
  }

  public static int Pid(long hwnd) {
    uint pid;
    GetWindowThreadProcessId(new IntPtr(hwnd), out pid);
    return (int)pid;
  }

  // Borde invisible (sombra de redimensionado) entre GetWindowRect y el marco visible. Justo
  // después de mover una ventana de otro proceso, DWM puede informar un marco a medio
  // actualizar: se reintenta hasta tener valores sensatos.
  static bool Insets(IntPtr hw, out int dl, out int dt, out int dr, out int db) {
    dl = dt = dr = db = 0;
    for (int i = 0; i < 24; i++) {
      RECT wr, er;
      GetWindowRect(hw, out wr);
      if (DwmGetWindowAttribute(hw, 9, out er, Marshal.SizeOf(typeof(RECT))) != 0) return false; // DWMWA_EXTENDED_FRAME_BOUNDS
      dl = er.Left - wr.Left; dt = er.Top - wr.Top; dr = wr.Right - er.Right; db = wr.Bottom - er.Bottom;
      if (dl >= 0 && dl <= 40 && dt >= 0 && dt <= 40 && dr >= 0 && dr <= 40 && db >= 0 && db <= 40) return true;
      System.Threading.Thread.Sleep(25);
    }
    return false;
  }

  // Marco visible [x, y, w, h] (lo que se ve en pantalla, sin el borde invisible)
  public static int[] Frame(long hwnd) {
    IntPtr hw = new IntPtr(hwnd);
    RECT er;
    if (DwmGetWindowAttribute(hw, 9, out er, Marshal.SizeOf(typeof(RECT))) == 0)
      return new int[] { er.Left, er.Top, er.Right - er.Left, er.Bottom - er.Top };
    return Bounds(hwnd);
  }

  // Deja el marco visible exactamente en (x, y, w, h). Se mide el borde después de mover,
  // porque cambia con el DPI del monitor de destino.
  public static void Place(long hwnd, int x, int y, int w, int h, bool topMost) {
    IntPtr hw = new IntPtr(hwnd);
    if (IsZoomed(hw) || IsIconic(hw)) ShowWindow(hw, 9); // SW_RESTORE
    uint flags = 0x0040 | 0x0010;                         // SWP_SHOWWINDOW | SWP_NOACTIVATE
    IntPtr after = topMost ? new IntPtr(-1) : IntPtr.Zero;
    if (!topMost) flags |= 0x0004;                        // SWP_NOZORDER
    bool unaware = Unaware(hw);
    int dl = 0, dt = 0, dr = 0, db = 0;
    for (int pass = 0; pass < 3; pass++) {
      SetWindowPos(hw, after, x - dl, y - dt, w + dl + dr, h + dt + db, flags);
      int nl, nt, nr, nb;
      if (!Insets(hw, out nl, out nt, out nr, out nb)) return;
      if (unaware) { // el borde invisible no debe cruzar al monitor vecino
        RECT target; target.Left = x; target.Top = y; target.Right = x + w; target.Bottom = y + h;
        MONITORINFO mi = new MONITORINFO();
        mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
        GetMonitorInfo(MonitorFromRect(ref target, 2), ref mi);
        nl = Math.Min(nl, Math.Max(0, x - mi.rcMonitor.Left));
        nt = Math.Min(nt, Math.Max(0, y - mi.rcMonitor.Top));
        nr = Math.Min(nr, Math.Max(0, mi.rcMonitor.Right - (x + w)));
        nb = Math.Min(nb, Math.Max(0, mi.rcMonitor.Bottom - (y + h)));
      }
      if (nl == dl && nt == dt && nr == dr && nb == db) return;
      dl = nl; dt = nt; dr = nr; db = nb;
    }
  }

  public static void Maximize(long hwnd) { ShowWindow(new IntPtr(hwnd), 3); }
  public static void Front(long hwnd) { SetForegroundWindow(new IntPtr(hwnd)); }
  public static void Close(long hwnd) { PostMessage(new IntPtr(hwnd), 0x0010, IntPtr.Zero, IntPtr.Zero); }
}
'@

[NeonDock]::DpiAware()

function Write-Result($obj) { $obj | ConvertTo-Json -Compress -Depth 5 }

function Get-DockLayout([long]$term) {
  $work = [NeonDock]::WorkArea($term)
  $wx, $wy, $ww, $wh = $work
  $w = if ($Width -gt 0) { $Width } elseif ($Aspect -gt 0) { [int][Math]::Round($wh / $Aspect) } else { [int][Math]::Round($ww * $Percent / 100) }
  $w = [Math]::Min([Math]::Max($w, 240), $ww)
  switch ($Side) {
    'left' { $dock = @($wx, $wy, $w, $wh); $rest = @(($wx + $w), $wy, ($ww - $w), $wh) }
    'full' { $dock = @($wx, $wy, $ww, $wh); $rest = $null }
    default { $dock = @(($wx + $ww - $w), $wy, $w, $wh); $rest = @($wx, $wy, ($ww - $w), $wh) }
  }
  @{ work = $work; dock = $dock; rest = $rest }
}

function Wait-NewWindow([string[]]$names, [long[]]$before, [int]$seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    foreach ($h in [NeonDock]::Windows($names)) {
      if ($before -notcontains $h -and [NeonDock]::Title($h)) { return $h }
    }
    Start-Sleep -Milliseconds 150
  }
  return 0
}

$term = if ($Terminal -ne 0) { $Terminal } else { [NeonDock]::Foreground() }

switch ($Action) {
  'info' {
    $layout = Get-DockLayout $term
    Write-Result @{ terminal = $term; title = [NeonDock]::Title($term); class = [NeonDock]::ClassName($term); work = $layout.work; dock = $layout.dock; rest = $layout.rest }
  }
  { $_ -in 'launch', 'place' } {
    $names = @($Process -split ',' | Where-Object { $_ })
    if ($names.Count -eq 0 -and $Exe) { $names = @([IO.Path]::GetFileNameWithoutExtension($Exe)) }
    $before = @([NeonDock]::Windows($names))
    $layout = Get-DockLayout $term
    $termRect = [NeonDock]::Frame($term)
    $termMax = [NeonDock]::IsZoomed([IntPtr]$term)
    $proc = $null
    if ($Action -eq 'launch') {
      $startArgs = @{ FilePath = $Exe; PassThru = $true }
      if ($ArgB64) { $startArgs.ArgumentList = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($ArgB64)) }
      $proc = Start-Process @startArgs
    }
    $win = Wait-NewWindow $names $before $Timeout
    if ($win -eq 0) {
      Write-Result @{ placed = $false; pid = $(if ($proc) { $proc.Id } else { 0 }); terminal = $term; reason = 'no apareció una ventana nueva' }
      return
    }
    $x, $y, $w, $h = $layout.dock
    [NeonDock]::Place($win, $x, $y, $w, $h, [bool]$TopMost)
    $tiled = $false
    if ($Tile -and $layout.rest -and $term -ne 0 -and $term -ne $win -and [NeonDock]::IsWindow([IntPtr]$term)) {
      $rx, $ry, $rw, $rh = $layout.rest
      [NeonDock]::Place($term, $rx, $ry, $rw, $rh, $false)
      $tiled = $true
    }
    if ($term -ne 0) { [NeonDock]::Front($term) } # el foco vuelve al código
    Write-Result @{
      placed = $true; hwnd = $win; pid = [NeonDock]::Pid($win); title = [NeonDock]::Title($win); rect = $layout.dock
      terminal = $term; terminalPid = $(if ($term -ne 0) { [NeonDock]::Pid($term) } else { 0 })
      terminalRect = $termRect; terminalMax = [bool]$termMax; tiled = $tiled
    }
  }
  { $_ -in 'close', 'restore' } {
    # Un hwnd guardado puede ser ya de otra ventana: solo se toca si sigue siendo del mismo proceso
    $alive = $Hwnd -ne 0 -and [NeonDock]::IsWindow([IntPtr]$Hwnd) -and ($OwnerPid -eq 0 -or [NeonDock]::Pid($Hwnd) -eq $OwnerPid)
    if ($Action -eq 'close') {
      if ($alive) { [NeonDock]::Close($Hwnd) }
      Write-Result @{ closed = [bool]$alive }
      return
    }
    if (-not $alive) { Write-Result @{ restored = $false }; return }
    if ($Max) { [NeonDock]::Maximize($Hwnd) }
    elseif ($Rect) {
      $x, $y, $w, $h = $Rect.Split(',') | ForEach-Object { [int]$_ }
      [NeonDock]::Place($Hwnd, $x, $y, $w, $h, $false)
    }
    Write-Result @{ restored = $true }
  }
}
