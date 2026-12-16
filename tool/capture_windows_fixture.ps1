param(
  [string]$OutputDirectory = "artifacts/windows_ui_fixture",
  [string]$ExecutablePath = "",
  [int]$Width = 1280,
  [int]$Height = 720,
  [int]$OriginX = -1,
  [int]$OriginY = -1,
  [string]$Page = "home",
  [string]$State = "online",
  [string]$Theme = "light",
  [int]$ExpectedDpi = 0,
  [int]$ExpectedMonitorCount = 0,
  [int]$ScrollTicks = 0,
  [switch]$EnableSoftwareRendering
)

$ErrorActionPreference = "Stop"
$exe = if ([string]::IsNullOrWhiteSpace($ExecutablePath)) {
  Join-Path $PSScriptRoot "..\build\windows\x64\runner\Release\CovePlayer.exe"
} else {
  (Resolve-Path -LiteralPath $ExecutablePath -ErrorAction Stop).Path
}
if (-not (Test-Path -LiteralPath $exe)) {
  throw "Windows fixture executable not found: $exe"
}

Add-Type -AssemblyName System.Drawing
$drawingAssembly = [System.Drawing.Bitmap].Assembly.Location
$drawingPrimitivesAssembly = [System.Drawing.Color].Assembly.Location
$gdiAssembly = Join-Path $PSHOME "System.Private.Windows.GdiPlus.dll"
$windowsCoreAssembly = Join-Path $PSHOME "System.Private.Windows.Core.dll"
Add-Type -TypeDefinition @"
using System;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;

public static class CoveFixtureCapture {
  public const int SwRestore = 9;
  public const uint GwChild = 5;
  public const uint MouseWheel = 0x020A;
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int x, int y, int width, int height, bool repaint);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int command);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hWnd, uint command);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, uint message, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);

  public static void WheelWindow(IntPtr hWnd, int x, int y, int delta) {
    var target = GetWindow(hWnd, GwChild);
    if (target == IntPtr.Zero) target = hWnd;
    SetCursorPos(x, y);
    var wheel = unchecked((uint)(delta & 0xFFFF) << 16);
    var coordinates = ((long)(y & 0xFFFF) << 16) | (uint)(x & 0xFFFF);
    SendMessage(target, MouseWheel, new UIntPtr(wheel), new IntPtr(coordinates));
  }

  public static bool HasVisiblePixels(string path) {
    if (!File.Exists(path)) return false;
    using (var bitmap = new Bitmap(path)) {
      int stepX = Math.Max(1, bitmap.Width / 24);
      int stepY = Math.Max(1, bitmap.Height / 18);
      for (int y = 0; y < bitmap.Height; y += stepY) {
        for (int x = 0; x < bitmap.Width; x += stepX) {
          var pixel = bitmap.GetPixel(x, y);
          if (pixel.R > 12 || pixel.G > 12 || pixel.B > 12) return true;
        }
      }
    }
    return false;
  }
}
"@ -ReferencedAssemblies @($drawingAssembly, $drawingPrimitivesAssembly, $gdiAssembly, $windowsCoreAssembly)

function Request-FlutterFrameCapture {
  param(
    [string]$RequestPath,
    [string]$Path,
    [int]$TimeoutMilliseconds = 12000
  )

  $fullPath = [System.IO.Path]::GetFullPath($Path)
  $errorPath = "$fullPath.error.txt"
  Remove-Item -LiteralPath $fullPath -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $errorPath -Force -ErrorAction SilentlyContinue
  [System.IO.File]::WriteAllText(
    $RequestPath,
    $fullPath,
    [System.Text.UTF8Encoding]::new($false)
  )
  $deadline = [DateTime]::UtcNow.AddMilliseconds(
    [Math]::Max(1000, $TimeoutMilliseconds)
  )
  do {
    if (Test-Path -LiteralPath $errorPath) {
      throw "Windows fixture frame capture failed: $(Get-Content -LiteralPath $errorPath -Raw)"
    }
    if ((Test-Path -LiteralPath $fullPath) -and
        [CoveFixtureCapture]::HasVisiblePixels($fullPath)) {
      return $fullPath
    }
    Start-Sleep -Milliseconds 100
  } while ([DateTime]::UtcNow -lt $deadline)
  if (Test-Path -LiteralPath $fullPath) {
    throw "Windows fixture Flutter frame did not contain visible pixels"
  }
  throw "Windows fixture did not produce a Flutter frame capture"
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$probePath = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-windows-fixture-$PID-$([Guid]::NewGuid().ToString('N')).ready"
)
$captureRequestPath = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-windows-fixture-$PID-$([Guid]::NewGuid().ToString('N')).capture"
)
$processEnvironment = @{
  COVE_FIXTURE_PAGE = $Page
  COVE_FIXTURE_STATE = $State
  COVE_FIXTURE_THEME = $Theme
  COVE_WINDOWS_FIXTURE_PROBE_PATH = $probePath
  COVE_WINDOWS_FIXTURE_CAPTURE_REQUEST_PATH = $captureRequestPath
}
if ($EnableSoftwareRendering) {
  $processEnvironment['FLUTTER_ENGINE_SWITCHES'] = '1'
  $processEnvironment['FLUTTER_ENGINE_SWITCH_1'] = 'enable-software-rendering=true'
}
$process = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe) -PassThru -WindowStyle Normal -Environment $processEnvironment
try {
  $handle = [IntPtr]::Zero
  for ($attempt = 0; $attempt -lt 80 -and $handle -eq [IntPtr]::Zero; $attempt++) {
    Start-Sleep -Milliseconds 250
    $process.Refresh()
    $handle = $process.MainWindowHandle
  }
  if ($handle -eq [IntPtr]::Zero) { throw "Fixture window did not appear" }
  $probeDeadline = [DateTime]::UtcNow.AddSeconds(12)
  while (-not (Test-Path -LiteralPath $probePath) -and
      [DateTime]::UtcNow -lt $probeDeadline) {
    if ($process.HasExited) { throw "Windows fixture exited before writing its startup probe" }
    Start-Sleep -Milliseconds 100
  }
  if (-not (Test-Path -LiteralPath $probePath)) {
    throw "Windows fixture startup probe was not written; refusing to capture an unknown executable"
  }
  $originX = if ($OriginX -ge 0) { $OriginX } elseif ($Width -ge 1800) { 0 } else { 20 }
  $originY = if ($OriginY -ge 0) { $OriginY } elseif ($Width -ge 1800) { 0 } else { 20 }
  [CoveFixtureCapture]::ShowWindow($handle, [CoveFixtureCapture]::SwRestore) | Out-Null
  if (-not [CoveFixtureCapture]::MoveWindow(
      $handle,
      $originX,
      $originY,
      $Width,
      $Height,
      $true
    )) {
    throw "Failed to resize the Windows fixture before capture"
  }
  [CoveFixtureCapture]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 1200
  $windowDpi = [CoveFixtureCapture]::GetDpiForWindow($handle)
  $activeMonitorCount = [CoveFixtureCapture]::GetSystemMetrics(80)
  if ($ExpectedDpi -gt 0 -and $windowDpi -ne $ExpectedDpi) {
    throw "Expected Windows DPI $ExpectedDpi but observed $windowDpi"
  }
  if ($ExpectedMonitorCount -gt 0 -and
      $activeMonitorCount -ne $ExpectedMonitorCount) {
    throw "Expected $ExpectedMonitorCount active monitor(s) but observed $activeMonitorCount"
  }
  if ($ScrollTicks -ne 0) {
    $scrollX = $originX + [Math]::Round($Width / 2)
    $scrollY = $originY + [Math]::Round($Height / 2)
    $wheelDelta = if ($ScrollTicks -gt 0) { -120 } else { 120 }
    for ($tick = 0; $tick -lt [Math]::Abs($ScrollTicks); $tick++) {
      [CoveFixtureCapture]::WheelWindow(
        $handle,
        $scrollX,
        $scrollY,
        $wheelDelta
      )
      Start-Sleep -Milliseconds 50
    }
    Start-Sleep -Milliseconds 500
  }
  $scrollSuffix = if ($ScrollTicks -eq 0) { "" } else { "_scroll${ScrollTicks}" }
  $name = "fluent_${Page}_${State}_${Theme}_${Width}x${Height}${scrollSuffix}.png"
  $path = Join-Path $OutputDirectory $name
  $capturedPath = Request-FlutterFrameCapture $captureRequestPath $path
  Write-Output $capturedPath
} finally {
  if (-not $process.HasExited) {
    Stop-Process -Id $process.Id -Force
    $process.WaitForExit()
  }
  if (Test-Path -LiteralPath $probePath) {
    Remove-Item -LiteralPath $probePath -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $captureRequestPath) {
    Remove-Item -LiteralPath $captureRequestPath -Force -ErrorAction SilentlyContinue
  }
}
