param(
  [string]$OutputDirectory = "artifacts/windows_ui_fixture",
  [string]$ExecutablePath = "",
  [int]$Width = 1280,
  [int]$Height = 720,
  [int]$OriginX = 20,
  [int]$OriginY = 20,
  [int]$ExpectedDpi = 0,
  [int]$ExpectedMonitorCount = 0,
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
$drawingPrimitivesAssembly = Join-Path $PSHOME "System.Drawing.Primitives.dll"
$gdiAssembly = Join-Path $PSHOME "System.Private.Windows.GdiPlus.dll"
$windowsCoreAssembly = Join-Path $PSHOME "System.Private.Windows.Core.dll"
Add-Type -TypeDefinition @"
using System;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;

public static class CoveFixtureInteraction {
  public const uint KeyUp = 0x0002;
  public const uint KeyExtended = 0x0001;
  public const uint MouseLeftDown = 0x0002;
  public const uint MouseLeftUp = 0x0004;
  public const uint MouseRightDown = 0x0008;
  public const uint MouseRightUp = 0x0010;
  public const uint MouseWheel = 0x0800;
  public const uint InputKeyboard = 1;
  public const uint KeyUnicode = 0x0004;
  public const int SwRestore = 9;
  public const byte F11 = 0x7A;
  public const byte F10 = 0x79;
  public const byte ContextMenu = 0x5D;
  public const byte Shift = 0x10;
  public const byte Escape = 0x1B;
  public const byte Tab = 0x09;
  public const byte Enter = 0x0D;
  public const byte Space = 0x20;
  public const byte Left = 0x25;
  public const byte Right = 0x27;

  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int x, int y, int width, int height, bool repaint);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int command);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hWnd, uint command);
  [DllImport("user32.dll")] public static extern bool ScreenToClient(IntPtr hWnd, ref POINT point);
  [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFO info);
  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hWnd, uint flags);
  [DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint mapType);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, uint message, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, int data, UIntPtr extra);
  [DllImport("user32.dll", SetLastError = true)] public static extern uint SendInput(uint count, INPUT[] inputs, int size);
  [DllImport("kernel32.dll")] public static extern void Sleep(uint milliseconds);

  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int Size; public RECT Monitor; public RECT Work; public uint Flags; }
  [StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint Type; public INPUTUNION Data; }
  [StructLayout(LayoutKind.Explicit)] public struct INPUTUNION {
    [FieldOffset(0)] public MOUSEINPUT Mouse;
    [FieldOffset(0)] public KEYBDINPUT Keyboard;
    [FieldOffset(0)] public HARDWAREINPUT Hardware;
  }
  [StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT {
    public int X;
    public int Y;
    public uint MouseData;
    public uint Flags;
    public uint Time;
    public UIntPtr ExtraInfo;
  }
  [StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT {
    public ushort VirtualKey;
    public ushort ScanCode;
    public uint Flags;
    public uint Time;
    public UIntPtr ExtraInfo;
  }
  [StructLayout(LayoutKind.Sequential)] public struct HARDWAREINPUT {
    public uint Message;
    public ushort ParamLow;
    public ushort ParamHigh;
  }

  public static void Key(byte key) {
    var scan = (byte)MapVirtualKey(key, 0);
    var flags = key == ContextMenu ? KeyExtended : 0;
    keybd_event(key, scan, flags, UIntPtr.Zero);
    keybd_event(key, scan, flags | KeyUp, UIntPtr.Zero);
  }

  public static void ShiftKey(byte key) {
    var shiftScan = (byte)MapVirtualKey(Shift, 0);
    keybd_event(Shift, shiftScan, 0, UIntPtr.Zero);
    Key(key);
    keybd_event(Shift, shiftScan, KeyUp, UIntPtr.Zero);
  }

  public static void WindowKey(IntPtr hWnd, byte key) {
    SendMessage(hWnd, 0x0100, (UIntPtr)key, IntPtr.Zero);
    SendMessage(hWnd, 0x0101, (UIntPtr)key, IntPtr.Zero);
  }

  public static void TypeText(IntPtr hWnd, string value) {
    SetForegroundWindow(hWnd);
    foreach (var character in value) {
      var inputs = new INPUT[] {
        new INPUT {
          Type = InputKeyboard,
          Data = new INPUTUNION {
            Keyboard = new KEYBDINPUT {
              ScanCode = (ushort)character,
              Flags = KeyUnicode
            }
          }
        },
        new INPUT {
          Type = InputKeyboard,
          Data = new INPUTUNION {
            Keyboard = new KEYBDINPUT {
              ScanCode = (ushort)character,
              Flags = KeyUnicode | KeyUp
            }
          }
        }
      };
      if (SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(INPUT))) != inputs.Length) {
        throw new InvalidOperationException("Failed to send fixture text input");
      }
    }
  }

  public static void RightClick(int x, int y) {
    SetCursorPos(x, y);
    mouse_event(MouseRightDown, 0, 0, 0, UIntPtr.Zero);
    Sleep(30);
    mouse_event(MouseRightUp, 0, 0, 0, UIntPtr.Zero);
  }

  public static void Click(int x, int y) {
    SetCursorPos(x, y);
    mouse_event(MouseLeftDown, 0, 0, 0, UIntPtr.Zero);
    Sleep(30);
    mouse_event(MouseLeftUp, 0, 0, 0, UIntPtr.Zero);
  }

  public static void ClickFlutterWindow(IntPtr hWnd, int x, int y) {
    var target = GetWindow(hWnd, 5);
    if (target == IntPtr.Zero) target = hWnd;
    var point = new POINT { X = x, Y = y };
    if (!ScreenToClient(target, ref point)) {
      throw new InvalidOperationException("Failed to map the fixture hit target");
    }
    var position = new IntPtr((point.Y << 16) | (point.X & 0xFFFF));
    SendMessage(target, 0x0200, UIntPtr.Zero, position);
    SendMessage(target, 0x0201, (UIntPtr)1, position);
    Sleep(30);
    SendMessage(target, 0x0202, UIntPtr.Zero, position);
  }

  public static void Wheel(int x, int y, int delta) {
    SetCursorPos(x, y);
    mouse_event(MouseWheel, 0, 0, delta, UIntPtr.Zero);
  }

  public static void CaptureForegroundWindow(IntPtr hWnd, string path) {
    if (GetForegroundWindow() != hWnd) {
      throw new InvalidOperationException("Fixture window is not in the foreground");
    }
    RECT rect;
    if (!GetWindowRect(hWnd, out rect)) {
      throw new InvalidOperationException("Failed to resolve fixture window bounds");
    }
    var width = rect.Right - rect.Left;
    var height = rect.Bottom - rect.Top;
    if (File.Exists(path)) File.Delete(path);
    using (var bitmap = new Bitmap(width, height))
    using (var graphics = Graphics.FromImage(bitmap)) {
      graphics.CopyFromScreen(
        rect.Left,
        rect.Top,
        0,
        0,
        new Size(width, height),
        CopyPixelOperation.SourceCopy
      );
      bitmap.Save(path);
    }
  }

  public static bool IsFullscreen(IntPtr hWnd) {
    RECT rect;
    if (!GetWindowRect(hWnd, out rect)) return false;
    IntPtr monitor = MonitorFromWindow(hWnd, 2);
    MONITORINFO info = new MONITORINFO();
    info.Size = Marshal.SizeOf(typeof(MONITORINFO));
    if (!GetMonitorInfo(monitor, ref info)) return false;
    return rect.Left == info.Monitor.Left && rect.Top == info.Monitor.Top &&
      rect.Right == info.Monitor.Right && rect.Bottom == info.Monitor.Bottom;
  }

  public static uint WindowDpi(IntPtr hWnd) => GetDpiForWindow(hWnd);

  public static int ActiveMonitorCount() => GetSystemMetrics(80);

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

  public static bool HasDifferentContent(string firstPath, string secondPath, int top) {
    using (var first = new Bitmap(firstPath))
    using (var second = new Bitmap(secondPath)) {
      if (first.Width != second.Width || first.Height != second.Height) return true;
      var startY = Math.Max(0, Math.Min(top, first.Height));
      var differences = 0;
      for (var y = startY; y < first.Height; y++) {
        for (var x = 0; x < first.Width; x++) {
          if (first.GetPixel(x, y).ToArgb() == second.GetPixel(x, y).ToArgb()) continue;
          if (++differences > 64) return true;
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
      throw "Windows interaction frame capture failed: $(Get-Content -LiteralPath $errorPath -Raw)"
    }
    if ((Test-Path -LiteralPath $fullPath) -and
        [CoveFixtureInteraction]::HasVisiblePixels($fullPath)) {
      return $fullPath
    }
    Start-Sleep -Milliseconds 100
  } while ([DateTime]::UtcNow -lt $deadline)
  if (Test-Path -LiteralPath $fullPath) {
    throw "Windows interaction Flutter frame did not contain visible pixels"
  }
  throw "Windows interaction did not produce a Flutter frame capture"
}

function Invoke-TitleBarMaximizeButton {
  param([IntPtr]$Handle)

  $rect = New-Object CoveFixtureInteraction+RECT
  if (-not [CoveFixtureInteraction]::GetWindowRect($Handle, [ref]$rect)) {
    throw "Failed to resolve the fixture title-bar button position"
  }
  $scale = [CoveFixtureInteraction]::WindowDpi($Handle) / 96.0
  $x = $rect.Right - [Math]::Round(54 * $scale)
  $y = $rect.Top + [Math]::Round(24 * $scale)
  [CoveFixtureInteraction]::SetForegroundWindow($Handle) | Out-Null
  Start-Sleep -Milliseconds 100
  [CoveFixtureInteraction]::ClickFlutterWindow($Handle, $x, $y)
}

function Set-TitleBarMaximizedState {
  param(
    [IntPtr]$Handle,
    [bool]$Maximized
  )

  for ($attempt = 0; $attempt -lt 2; $attempt++) {
    Invoke-TitleBarMaximizeButton $Handle
    for ($poll = 0; $poll -lt 8; $poll++) {
      Start-Sleep -Milliseconds 100
      if ([CoveFixtureInteraction]::IsZoomed($Handle) -eq $Maximized) {
        return $true
      }
    }
  }
  return $false
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$probePath = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-windows-fixture-interaction-$PID-$([Guid]::NewGuid().ToString('N')).ready"
)
$captureRequestPath = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-windows-fixture-interaction-$PID-$([Guid]::NewGuid().ToString('N')).capture"
)
$processEnvironment = @{
  COVE_FIXTURE_PAGE = "home"
  COVE_FIXTURE_STATE = "online"
  COVE_FIXTURE_THEME = "light"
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
    throw "Windows fixture startup probe was not written; refusing to interact with an unknown executable"
  }
  [CoveFixtureInteraction]::ShowWindow(
    $handle,
    [CoveFixtureInteraction]::SwRestore
  ) | Out-Null
  if (-not [CoveFixtureInteraction]::MoveWindow(
      $handle,
      $OriginX,
      $OriginY,
      $Width,
      $Height,
      $true
    )) {
    throw "Failed to resize the Windows fixture before interaction"
  }
  [CoveFixtureInteraction]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 500

  $initialFullscreen = [CoveFixtureInteraction]::IsFullscreen($handle)
  $windowDpi = [CoveFixtureInteraction]::WindowDpi($handle)
  $activeMonitorCount = [CoveFixtureInteraction]::ActiveMonitorCount()
  if ($ExpectedDpi -gt 0 -and $windowDpi -ne $ExpectedDpi) {
    throw "Expected Windows DPI $ExpectedDpi but observed $windowDpi"
  }
  if ($ExpectedMonitorCount -gt 0 -and
      $activeMonitorCount -ne $ExpectedMonitorCount) {
    throw "Expected $ExpectedMonitorCount active monitor(s) but observed $activeMonitorCount"
  }
  [CoveFixtureInteraction]::WindowKey($handle, [CoveFixtureInteraction]::F11)
  Start-Sleep -Milliseconds 500
  $fullscreenAfterF11 = [CoveFixtureInteraction]::IsFullscreen($handle)
  [CoveFixtureInteraction]::WindowKey($handle, [CoveFixtureInteraction]::Escape)
  Start-Sleep -Milliseconds 500
  $fullscreenAfterEscape = [CoveFixtureInteraction]::IsFullscreen($handle)
  if (-not $fullscreenAfterF11 -or $fullscreenAfterEscape) {
    throw "Windows shell F11/Esc state transition failed"
  }

  $maximizedAfterTitlebarClick = Set-TitleBarMaximizedState $handle $true
  $maximizedPath = Join-Path $OutputDirectory "interaction_maximized.png"
  $maximizedPath = Request-FlutterFrameCapture $captureRequestPath $maximizedPath

  $restoredAfterTitlebarClick = Set-TitleBarMaximizedState $handle $false
  $restoredPath = Join-Path $OutputDirectory "interaction_restored.png"
  $restoredPath = Request-FlutterFrameCapture $captureRequestPath $restoredPath
  if (-not $maximizedAfterTitlebarClick -or -not $restoredAfterTitlebarClick) {
    throw "Windows shell maximize/restore state transition failed (maximized=$maximizedAfterTitlebarClick, restored=$restoredAfterTitlebarClick)"
  }

  $windowRect = New-Object CoveFixtureInteraction+RECT
  if (-not [CoveFixtureInteraction]::GetWindowRect($handle, [ref]$windowRect)) {
    throw "Failed to resolve the fixture server target position"
  }
  $scale = $windowDpi / 96.0

  $serverX = $windowRect.Left + [Math]::Round(
    $(if ($Width -lt 1100) { 24 } else { 100 }) * $scale
  )
  $serverY = $windowRect.Top + [Math]::Round(227 * $scale)
  [CoveFixtureInteraction]::RightClick($serverX, $serverY)
  Start-Sleep -Milliseconds 400
  $menuPath = Join-Path $OutputDirectory "interaction_right_click_server.png"
  $menuPath = Request-FlutterFrameCapture $captureRequestPath $menuPath
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Escape)
  Start-Sleep -Milliseconds 250

  # The preceding secondary click leaves the server target focused.
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::ContextMenu)
  Start-Sleep -Milliseconds 400
  $keyboardMenuPath = Join-Path $OutputDirectory "interaction_keyboard_context_menu.png"
  $keyboardMenuPath = Request-FlutterFrameCapture $captureRequestPath $keyboardMenuPath
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Escape)
  Start-Sleep -Milliseconds 250

  [CoveFixtureInteraction]::ShiftKey([CoveFixtureInteraction]::F10)
  Start-Sleep -Milliseconds 400
  $shiftF10MenuPath = Join-Path $OutputDirectory "interaction_shift_f10_context_menu.png"
  $shiftF10MenuPath = Request-FlutterFrameCapture $captureRequestPath $shiftF10MenuPath
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Escape)
  Start-Sleep -Milliseconds 350
  $restoredHash = (Get-FileHash -LiteralPath $restoredPath -Algorithm SHA256).Hash
  foreach ($contextMenuPath in @($menuPath, $keyboardMenuPath, $shiftF10MenuPath)) {
    if ((Get-FileHash -LiteralPath $contextMenuPath -Algorithm SHA256).Hash -eq $restoredHash) {
      throw "Windows context-menu interaction did not change the captured Flutter frame"
    }
  }

  $searchX = [Math]::Round(($windowRect.Left + $windowRect.Right) / 2)
  $searchY = $windowRect.Top + [Math]::Round(24 * $scale)
  $neutralX = $windowRect.Right - [Math]::Round(40 * $scale)
  $neutralY = $windowRect.Top + [Math]::Round(300 * $scale)
  [CoveFixtureInteraction]::SetForegroundWindow($handle) | Out-Null
  [CoveFixtureInteraction]::Click($neutralX, $neutralY)
  Start-Sleep -Milliseconds 150
  $searchBaselinePath = Join-Path $OutputDirectory "interaction_search_baseline.png"
  $searchBaselinePath = [System.IO.Path]::GetFullPath($searchBaselinePath)
  [CoveFixtureInteraction]::CaptureForegroundWindow($handle, $searchBaselinePath)
  $searchBaselineHash = (Get-FileHash -LiteralPath $searchBaselinePath -Algorithm SHA256).Hash
  [CoveFixtureInteraction]::Click($searchX, $searchY)
  Start-Sleep -Milliseconds 150
  [CoveFixtureInteraction]::TypeText($handle, "fixture")
  [CoveFixtureInteraction]::Click($neutralX, $neutralY)
  Start-Sleep -Milliseconds 250
  $searchInputPath = Join-Path $OutputDirectory "interaction_search_input.png"
  $searchInputPath = [System.IO.Path]::GetFullPath($searchInputPath)
  [CoveFixtureInteraction]::CaptureForegroundWindow($handle, $searchInputPath)
  $searchInputHash = (Get-FileHash -LiteralPath $searchInputPath -Algorithm SHA256).Hash
  if ($searchInputHash -eq $searchBaselineHash) {
    throw "Windows title-bar search did not render the typed input"
  }

  [CoveFixtureInteraction]::Click($searchX, $searchY)
  Start-Sleep -Milliseconds 150
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Tab)
  Start-Sleep -Milliseconds 100
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Space)
  Start-Sleep -Milliseconds 500
  $searchSubmittedPath = Join-Path $OutputDirectory "interaction_search_submitted.png"
  $searchSubmittedPath = Request-FlutterFrameCapture $captureRequestPath $searchSubmittedPath
  if (-not [CoveFixtureInteraction]::HasDifferentContent(
      $restoredPath,
      $searchSubmittedPath,
      48
    )) {
    throw "Windows title-bar search submission did not navigate the fixture content"
  }
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Escape)
  Start-Sleep -Milliseconds 250

  [CoveFixtureInteraction]::Wheel(500, 520, -480)
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Tab)
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Right)
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Enter)
  [CoveFixtureInteraction]::Key([CoveFixtureInteraction]::Space)

  [pscustomobject]@{
    InitialFullscreen = $initialFullscreen
    FullscreenAfterF11 = $fullscreenAfterF11
    FullscreenAfterEscape = $fullscreenAfterEscape
    MaximizedAfterTitlebarClick = $maximizedAfterTitlebarClick
    RestoredAfterTitlebarClick = $restoredAfterTitlebarClick
    WindowDpi = $windowDpi
    ActiveMonitorCount = $activeMonitorCount
    MaximizedScreenshot = $maximizedPath
    RestoredScreenshot = $restoredPath
    RightClickScreenshot = $menuPath
    KeyboardContextMenuScreenshot = $keyboardMenuPath
    ShiftF10ContextMenuScreenshot = $shiftF10MenuPath
    SearchBaselineScreenshot = $searchBaselinePath
    SearchInputScreenshot = $searchInputPath
    SearchSubmittedScreenshot = $searchSubmittedPath
    KeyboardContextMenuSent = $true
    SearchInputChanged = $true
    SearchSubmitted = $true
    KeyboardAndWheelSent = $true
  } | ConvertTo-Json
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
