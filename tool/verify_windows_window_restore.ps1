param(
  [Parameter(Mandatory = $true)]
  [string]$ExecutablePath,
  [string]$OutputDirectory = "artifacts/windows_window_restore",
  [int]$ExpectedMonitorCount = 2,
  [int]$TargetMonitorIndex = 1,
  [switch]$EnableSoftwareRendering
)

$ErrorActionPreference = "Stop"
$exe = (Resolve-Path -LiteralPath $ExecutablePath -ErrorAction Stop).Path

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class CoveWindowRestoreProbe {
  public const uint MonitorDefaultToNearest = 2;
  public const int SwRestore = 9;
  public const uint WmClose = 0x0010;

  [StructLayout(LayoutKind.Sequential)]
  public struct RECT {
    public int Left;
    public int Top;
    public int Right;
    public int Bottom;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct MONITORINFO {
    public int Size;
    public RECT Monitor;
    public RECT Work;
    public uint Flags;
  }

  [UnmanagedFunctionPointer(CallingConvention.Winapi)]
  private delegate bool MonitorEnumProc(
      IntPtr monitor, IntPtr hdc, ref RECT monitorRect, IntPtr data);

  [DllImport("user32.dll")]
  private static extern bool EnumDisplayMonitors(
      IntPtr hdc, IntPtr clip, MonitorEnumProc callback, IntPtr data);
  [DllImport("user32.dll")]
  private static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint flags);
  [DllImport("user32.dll")]
  private static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFO info);
  [DllImport("user32.dll")]
  public static extern bool GetWindowRect(IntPtr hwnd, out RECT rect);
  [DllImport("user32.dll")]
  public static extern bool MoveWindow(
      IntPtr hwnd, int x, int y, int width, int height, bool repaint);
  [DllImport("user32.dll")]
  public static extern bool SetForegroundWindow(IntPtr hwnd);
  [DllImport("user32.dll")]
  public static extern IntPtr PostMessage(
      IntPtr hwnd, uint message, UIntPtr wparam, IntPtr lparam);
  [DllImport("user32.dll")]
  public static extern uint GetDpiForWindow(IntPtr hwnd);

  public static List<MONITORINFO> Monitors() {
    var result = new List<MONITORINFO>();
    MonitorEnumProc callback = (IntPtr monitor, IntPtr hdc, ref RECT rect, IntPtr data) => {
      var info = new MONITORINFO();
      info.Size = Marshal.SizeOf(typeof(MONITORINFO));
      if (GetMonitorInfo(monitor, ref info)) result.Add(info);
      return true;
    };
    EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, callback, IntPtr.Zero);
    GC.KeepAlive(callback);
    return result;
  }

  public static MONITORINFO WindowMonitor(IntPtr hwnd) {
    var monitor = MonitorFromWindow(hwnd, MonitorDefaultToNearest);
    var info = new MONITORINFO();
    info.Size = Marshal.SizeOf(typeof(MONITORINFO));
    if (monitor == IntPtr.Zero || !GetMonitorInfo(monitor, ref info)) {
      throw new InvalidOperationException("Could not read the window monitor");
    }
    return info;
  }

  public static bool SameRect(RECT left, RECT right) {
    return left.Left == right.Left && left.Top == right.Top &&
        left.Right == right.Right && left.Bottom == right.Bottom;
  }
}
"@

function Start-Fixture {
  param([string]$ProbePath)
  $arguments = if ($EnableSoftwareRendering) { @('--enable-software-rendering') } else { @() }
  return Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory (Split-Path $exe) -PassThru -WindowStyle Normal -Environment @{
    COVE_FIXTURE_PAGE = "home"
    COVE_FIXTURE_STATE = "online"
    COVE_FIXTURE_THEME = "light"
    COVE_WINDOWS_FIXTURE_PROBE_PATH = $ProbePath
  }
}

function Wait-FixtureWindow {
  param(
    [System.Diagnostics.Process]$Process,
    [string]$ProbePath
  )
  $deadline = [DateTime]::UtcNow.AddSeconds(15)
  do {
    Start-Sleep -Milliseconds 200
    $Process.Refresh()
    if ($Process.HasExited) {
      throw "Fixture exited before its window or startup probe appeared"
    }
  } while ($Process.MainWindowHandle -eq [IntPtr]::Zero -and [DateTime]::UtcNow -lt $deadline)
  if ($Process.MainWindowHandle -eq [IntPtr]::Zero) {
    throw "Fixture window did not appear"
  }
  while (-not (Test-Path -LiteralPath $ProbePath) -and [DateTime]::UtcNow -lt $deadline) {
    if ($Process.HasExited) {
      throw "Fixture exited before writing its startup probe"
    }
    Start-Sleep -Milliseconds 100
  }
  if (-not (Test-Path -LiteralPath $ProbePath)) {
    throw "Fixture startup probe was not written; refusing to inspect an unknown executable"
  }
  return $Process.MainWindowHandle
}

function Stop-Fixture {
  param([System.Diagnostics.Process]$Process)
  if ($null -eq $Process -or $Process.HasExited) {
    return
  }
  [CoveWindowRestoreProbe]::PostMessage(
    $Process.MainWindowHandle,
    [CoveWindowRestoreProbe]::WmClose,
    [UIntPtr]::Zero,
    [IntPtr]::Zero
  ) | Out-Null
  try {
    if (-not $Process.WaitForExit(10000)) {
      Stop-Process -Id $Process.Id -Force
    }
  } catch {
    Stop-Process -Id $Process.Id -Force
  }
}

function Remove-Probe {
  param([string]$Path)
  if (Test-Path -LiteralPath $Path) {
    Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
  }
}

$monitors = [CoveWindowRestoreProbe]::Monitors()
if ($monitors.Count -lt $ExpectedMonitorCount) {
  throw "Expected at least $ExpectedMonitorCount active monitors, observed $($monitors.Count). Run this check on a real multi-monitor Windows setup."
}
if ($TargetMonitorIndex -lt 0 -or $TargetMonitorIndex -ge $monitors.Count) {
  throw "TargetMonitorIndex $TargetMonitorIndex is outside the enumerated monitor range"
}

$target = $monitors[$TargetMonitorIndex]
$targetWork = $target.Work
$output = Join-Path $OutputDirectory "window_restore.json"
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

$firstProcess = $null
$secondProcess = $null
$firstProbe = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-window-restore-$PID-$([Guid]::NewGuid().ToString('N')).first.ready"
)
$secondProbe = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-window-restore-$PID-$([Guid]::NewGuid().ToString('N')).second.ready"
)

try {
  $firstProcess = Start-Fixture $firstProbe
  $firstHandle = Wait-FixtureWindow $firstProcess $firstProbe
  [CoveWindowRestoreProbe]::SetForegroundWindow($firstHandle) | Out-Null
  Start-Sleep -Milliseconds 500

  $originalRect = New-Object CoveWindowRestoreProbe+RECT
  if (-not [CoveWindowRestoreProbe]::GetWindowRect($firstHandle, [ref]$originalRect)) {
    throw "Could not read the initial window rectangle"
  }
  $originalMonitor = [CoveWindowRestoreProbe]::WindowMonitor($firstHandle)
  $targetWidth = [Math]::Min(1280, $targetWork.Right - $targetWork.Left - 20)
  $targetHeight = [Math]::Min(720, $targetWork.Bottom - $targetWork.Top - 20)
  if ($targetWidth -lt 640 -or $targetHeight -lt 480) {
    throw "Target monitor work area is too small for the Windows fixture"
  }
  [CoveWindowRestoreProbe]::MoveWindow(
    $firstHandle,
    $targetWork.Left + 10,
    $targetWork.Top + 10,
    $targetWidth,
    $targetHeight,
    $true
  ) | Out-Null
  [CoveWindowRestoreProbe]::SetForegroundWindow($firstHandle) | Out-Null
  Start-Sleep -Milliseconds 700
  $movedMonitor = [CoveWindowRestoreProbe]::WindowMonitor($firstHandle)
  if (-not [CoveWindowRestoreProbe]::SameRect($movedMonitor.Monitor, $target.Monitor)) {
    throw "Fixture did not move to the requested target monitor"
  }
  Stop-Fixture $firstProcess
  $firstProcess = $null
  Remove-Probe $firstProbe

  $secondProcess = Start-Fixture $secondProbe
  $secondHandle = Wait-FixtureWindow $secondProcess $secondProbe
  [CoveWindowRestoreProbe]::SetForegroundWindow($secondHandle) | Out-Null
  Start-Sleep -Milliseconds 700
  $restoredMonitor = [CoveWindowRestoreProbe]::WindowMonitor($secondHandle)
  $restored = [CoveWindowRestoreProbe]::SameRect($restoredMonitor.Monitor, $target.Monitor)
  if (-not $restored) {
    throw "Fixture did not restore its saved placement on the target monitor"
  }

  # Return the fixture to its original rectangle before closing so this
  # diagnostic does not leave the user's window state on the test monitor.
  [CoveWindowRestoreProbe]::MoveWindow(
    $secondHandle,
    $originalRect.Left,
    $originalRect.Top,
    $originalRect.Right - $originalRect.Left,
    $originalRect.Bottom - $originalRect.Top,
    $true
  ) | Out-Null
  [CoveWindowRestoreProbe]::SetForegroundWindow($secondHandle) | Out-Null
  Start-Sleep -Milliseconds 300
  $restoredOriginal = [CoveWindowRestoreProbe]::SameRect(
    ([CoveWindowRestoreProbe]::WindowMonitor($secondHandle)).Monitor,
    $originalMonitor.Monitor
  )
  $windowDpi = [CoveWindowRestoreProbe]::GetDpiForWindow($secondHandle)
  Stop-Fixture $secondProcess
  $secondProcess = $null
  Remove-Probe $secondProbe

  [pscustomobject]@{
    MonitorCount = $monitors.Count
    TargetMonitorIndex = $TargetMonitorIndex
    TargetMonitor = $target.Monitor
    RestoredOnTargetMonitor = $restored
    ReturnedToOriginalMonitor = $restoredOriginal
    WindowDpi = $windowDpi
    ScreenshotDirectory = (Resolve-Path $OutputDirectory).Path
  } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $output -Encoding utf8
  Get-Content -Raw $output
} finally {
  Stop-Fixture $firstProcess
  Stop-Fixture $secondProcess
  Remove-Probe $firstProbe
  Remove-Probe $secondProbe
}
