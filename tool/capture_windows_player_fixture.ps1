param(
  [string]$OutputDirectory = "artifacts/windows_ui_fixture",
  [string]$ExecutablePath = "",
  [string]$MediaPath = "artifacts/windows_ui_fixture/windows_player_fixture.mkv",
  [string]$SubtitlePath = "test/fixtures/windows_player_fixture.srt",
  [int]$Width = 1280,
  [int]$Height = 720,
  [ValidateSet("light", "dark")]
  [string]$Theme = "dark",
  [int]$OriginX = 20,
  [int]$OriginY = 20,
  [switch]$CompletionOnly,
  [switch]$ErrorOnly,
  [switch]$FocusOnly,
  [switch]$DanmakuOnly,
  [switch]$MediaCommandOnly,
  [int]$FocusTabCount = 12,
  [int]$ErrorWaitMilliseconds = 700,
  [int]$CompletionWaitSeconds = 10,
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
  throw "Windows player fixture executable not found: $exe"
}
if (-not (Test-Path -LiteralPath $MediaPath)) {
  throw "Windows player fixture media not found: $MediaPath"
}

Add-Type -AssemblyName System.Drawing
$drawingAssembly = [System.Drawing.Bitmap].Assembly.Location
$drawingPrimitivesAssembly = [System.Drawing.Color].Assembly.Location
$gdiAssembly = Join-Path $PSHOME "System.Private.Windows.GdiPlus.dll"
$windowsCoreAssembly = Join-Path $PSHOME "System.Private.Windows.Core.dll"
Add-Type -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class CovePlayerFixtureWindow {
  public const int SwRestore = 9;
  public static readonly IntPtr HwndTopmost = new IntPtr(-1);
  public const uint SwpNoSize = 0x0001;
  public const uint SwpNoMove = 0x0002;
  public const uint SwpShowWindow = 0x0040;
  public const byte Escape = 0x1B;
  public const byte F11 = 0x7A;
  public const byte Space = 0x20;
  public const byte Tab = 0x09;
  public const byte Enter = 0x0D;
  public const byte Right = 0x27;
  public const byte Left = 0x25;
  public const byte Up = 0x26;
  public const byte Down = 0x28;
  public const uint KeyUp = 0x0002;
  public const uint MouseLeftDown = 0x0002;
  public const uint MouseLeftUp = 0x0004;
  public const uint MouseRightDown = 0x0008;
  public const uint MouseRightUp = 0x0010;
  public const uint MouseWheel = 0x0800;
  public const uint WmAppCommand = 0x0319;
  public const int AppCommandMediaPlay = 46;
  public const int AppCommandMediaPause = 47;
  public const int AppCommandMediaRewind = 50;
  public const int AppCommandMediaFastForward = 49;
  public const int AppCommandMediaPreviousTrack = 12;
  public const int AppCommandMediaNextTrack = 11;
  public const int AppCommandMediaStop = 13;
  public const int AppCommandMediaPlayPause = 14;

  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr insertAfter, int x, int y, int width, int height, uint flags);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr hWnd, int x, int y, int width, int height, bool repaint);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr hWnd, ref POINT point);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hWnd, uint flags);
  [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFO info);
  [DllImport("user32.dll")] public static extern int GetSystemMetrics(int index);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, uint message, UIntPtr wParam, IntPtr lParam);
  [DllImport("user32.dll")] public static extern void keybd_event(byte key, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, int data, UIntPtr extra);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct MONITORINFO { public int Size; public RECT Monitor; public RECT Work; public uint Flags; }

  public static void WindowKey(IntPtr hWnd, byte key) {
    SendMessage(hWnd, 0x0100, (UIntPtr)key, IntPtr.Zero);
    SendMessage(hWnd, 0x0101, (UIntPtr)key, IntPtr.Zero);
  }
  public static void SendMediaCommand(IntPtr hWnd, int command) {
    SendMessage(
      hWnd,
      WmAppCommand,
      (UIntPtr)hWnd.ToInt64(),
      (IntPtr)(command << 16)
    );
  }
  public static void Key(byte key) {
    keybd_event(key, 0, 0, UIntPtr.Zero);
    keybd_event(key, 0, KeyUp, UIntPtr.Zero);
  }
  public static void Click(int x, int y) {
    SetCursorPos(x, y);
    mouse_event(MouseLeftDown, 0, 0, 0, UIntPtr.Zero);
    mouse_event(MouseLeftUp, 0, 0, 0, UIntPtr.Zero);
  }
  public static void RightClick(int x, int y) {
    SetCursorPos(x, y);
    mouse_event(MouseRightDown, 0, 0, 0, UIntPtr.Zero);
    mouse_event(MouseRightUp, 0, 0, 0, UIntPtr.Zero);
  }
  public static void Wheel(int x, int y, int delta) {
    SetCursorPos(x, y);
    mouse_event(MouseWheel, 0, 0, delta, UIntPtr.Zero);
  }

  public static uint WindowDpi(IntPtr hWnd) => GetDpiForWindow(hWnd);

  public static bool IsFullscreen(IntPtr hWnd) {
    if (IsZoomed(hWnd)) return false;
    RECT rect;
    if (!GetWindowRect(hWnd, out rect)) return false;
    IntPtr monitor = MonitorFromWindow(hWnd, 2);
    MONITORINFO info = new MONITORINFO();
    info.Size = Marshal.SizeOf(typeof(MONITORINFO));
    if (!GetMonitorInfo(monitor, ref info)) return false;
    return rect.Left == info.Monitor.Left && rect.Top == info.Monitor.Top &&
      rect.Right == info.Monitor.Right && rect.Bottom == info.Monitor.Bottom;
  }

  public static int ActiveMonitorCount() => GetSystemMetrics(80);
  public static void Capture(IntPtr hWnd, string path) {
    RECT rect;
    if (!GetClientRect(hWnd, out rect)) throw new InvalidOperationException("GetClientRect failed");
    int width = rect.Right - rect.Left;
    int height = rect.Bottom - rect.Top;
    using (var bitmap = new Bitmap(width, height, PixelFormat.Format32bppArgb)) {
      using (var graphics = Graphics.FromImage(bitmap)) {
        IntPtr hdc = graphics.GetHdc();
        try {
          if (!PrintWindow(hWnd, hdc, 2)) throw new InvalidOperationException("PrintWindow failed");
        } finally { graphics.ReleaseHdc(hdc); }
      }
      bitmap.Save(path, ImageFormat.Png);
      if (HasVisiblePixels(path)) return;

      if (!SetWindowPos(
          hWnd,
          HwndTopmost,
          0,
          0,
          0,
          0,
          SwpNoMove | SwpNoSize | SwpShowWindow)) {
        throw new InvalidOperationException("SetWindowPos failed before screen capture fallback");
      }
      SetForegroundWindow(hWnd);
      if (GetForegroundWindow() != hWnd) {
        throw new InvalidOperationException(
          "Fixture window is not foreground; refusing CopyFromScreen capture");
      }

      POINT clientOrigin = new POINT();
      if (!ClientToScreen(hWnd, ref clientOrigin)) {
        throw new InvalidOperationException("ClientToScreen failed");
      }
      using (var graphics = Graphics.FromImage(bitmap)) {
        graphics.CopyFromScreen(
          clientOrigin.X,
          clientOrigin.Y,
          0,
          0,
          new Size(width, height),
          CopyPixelOperation.SourceCopy);
      }
      bitmap.Save(path, ImageFormat.Png);
      if (!HasVisiblePixels(path)) {
        throw new InvalidOperationException("CopyFromScreen fallback remained black");
      }
    }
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

  public static bool HasVisibleRegion(
      string path, int left, int top, int width, int height) {
    if (!File.Exists(path)) return false;
    using (var bitmap = new Bitmap(path)) {
      var right = Math.Min(bitmap.Width, Math.Max(left, left + width));
      var bottom = Math.Min(bitmap.Height, Math.Max(top, top + height));
      left = Math.Max(0, left);
      top = Math.Max(0, top);
      for (int y = top; y < bottom; y += 2) {
        for (int x = left; x < right; x += 2) {
          var pixel = bitmap.GetPixel(x, y);
          if (pixel.R > 28 || pixel.G > 28 || pixel.B > 28) return true;
        }
      }
    }
    return false;
  }

  public static int ChangedPixels(string leftPath, string rightPath) {
    if (!File.Exists(leftPath) || !File.Exists(rightPath)) return 0;
    using (var left = new Bitmap(leftPath))
    using (var right = new Bitmap(rightPath)) {
      if (left.Width != right.Width || left.Height != right.Height) return 0;
      var changed = 0;
      for (int y = 0; y < left.Height; y += 4) {
        for (int x = 0; x < left.Width; x += 4) {
          var a = left.GetPixel(x, y);
          var b = right.GetPixel(x, y);
          if (Math.Abs(a.R - b.R) + Math.Abs(a.G - b.G) +
              Math.Abs(a.B - b.B) > 72) {
            changed++;
          }
        }
      }
      return changed;
    }
  }
}
"@ -ReferencedAssemblies @($drawingAssembly, $drawingPrimitivesAssembly, $gdiAssembly, $windowsCoreAssembly)

function Wait-ForRenderedWindow {
  param(
    [IntPtr]$Handle,
    [string]$Path,
    [int]$TimeoutMilliseconds = 12000
  )

  $deadline = [DateTime]::UtcNow.AddMilliseconds(
    [Math]::Max(1000, $TimeoutMilliseconds)
  )
  do {
    try {
      [CovePlayerFixtureWindow]::Capture($Handle, $Path)
      if ([CovePlayerFixtureWindow]::HasVisiblePixels($Path)) {
        return $true
      }
    } catch {
      # The Flutter surface can be between native resize frames. Retry until
      # the bounded deadline instead of recording a false black state.
    }
    Start-Sleep -Milliseconds 250
  } while ([DateTime]::UtcNow -lt $deadline)
  return $false
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$probePath = Join-Path ([System.IO.Path]::GetTempPath()) (
  "cove-player-fixture-$PID-$([Guid]::NewGuid().ToString('N')).ready"
)
$processArguments = if ($EnableSoftwareRendering) {
  @('--enable-software-rendering')
} else {
  @()
}
$process = Start-Process -FilePath $exe -ArgumentList $processArguments -WorkingDirectory (Split-Path $exe) -PassThru -WindowStyle Normal -Environment @{
  COVE_PLAYER_FIXTURE_MEDIA = (Resolve-Path $MediaPath).Path
  COVE_PLAYER_FIXTURE_SUBTITLE = (Resolve-Path $SubtitlePath).Path
  COVE_PLAYER_FIXTURE_DANMAKU = if ($DanmakuOnly) { "true" } else { "false" }
  COVE_PLAYER_FIXTURE_ERROR = if ($ErrorOnly) { "true" } else { "false" }
  COVE_PLAYER_FIXTURE_MEDIA_COMMAND_DIAGNOSTIC = if ($MediaCommandOnly) { "true" } else { "false" }
  COVE_PLAYER_FIXTURE_PROBE_PATH = $probePath
  COVE_FIXTURE_THEME = $Theme
}
try {
  $handle = [IntPtr]::Zero
  for ($attempt = 0; $attempt -lt 100 -and $handle -eq [IntPtr]::Zero; $attempt++) {
    Start-Sleep -Milliseconds 300
    $process.Refresh()
    $handle = $process.MainWindowHandle
  }
  if ($handle -eq [IntPtr]::Zero) { throw "Player fixture window did not appear" }
  $probeDeadline = [DateTime]::UtcNow.AddSeconds(12)
  while (-not (Test-Path -LiteralPath $probePath) -and
      [DateTime]::UtcNow -lt $probeDeadline) {
    if ($process.HasExited) { throw "Player fixture exited before writing its startup probe" }
    Start-Sleep -Milliseconds 100
  }
  if (-not (Test-Path -LiteralPath $probePath)) {
    throw "Player fixture startup probe was not written; refusing to capture an unknown executable"
  }
  [CovePlayerFixtureWindow]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Seconds 3
  # Establish a deterministic windowed baseline before recording state. A
  # persisted normal placement can fill a monitor without being fullscreen.
  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)
  Start-Sleep -Milliseconds 500
  [CovePlayerFixtureWindow]::MoveWindow($handle, $OriginX, $OriginY, $Width, $Height, $true) | Out-Null
  [CovePlayerFixtureWindow]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 500
  $windowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
  $activeMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
  if ($ExpectedDpi -gt 0 -and $windowDpi -ne $ExpectedDpi) {
    throw "Expected Windows DPI $ExpectedDpi but observed $windowDpi"
  }
  if ($ExpectedMonitorCount -gt 0 -and
      $activeMonitorCount -ne $ExpectedMonitorCount) {
    throw "Expected $ExpectedMonitorCount active monitor(s) but observed $activeMonitorCount"
  }
  $renderProbePath = Join-Path $OutputDirectory "player_render_probe.png"
  if (-not (Wait-ForRenderedWindow $handle $renderProbePath)) {
    throw "Windows player fixture did not render a visible frame before the bounded deadline"
  }
  $fullScreenInitially = $false
  $rect = New-Object CovePlayerFixtureWindow+RECT
  $fullScreenInitially = [CovePlayerFixtureWindow]::IsFullscreen($handle)
  $initialPath = Join-Path $OutputDirectory "player_fullscreen_initial.png"
  [CovePlayerFixtureWindow]::Capture($handle, $initialPath)

  if ($ErrorOnly) {
    Start-Sleep -Milliseconds ([Math]::Max(0, $ErrorWaitMilliseconds))
    $statePath = Join-Path $OutputDirectory "player_error_state.png"
    if (-not (Wait-ForRenderedWindow $handle $statePath)) {
      throw "Windows player fixture error state remained black"
    }
    $errorRegionWidth = [Math]::Min(460, [Math]::Max(1, $Width - 20))
    $errorRegionLeft = $Width - $errorRegionWidth - 10
    if (-not [CovePlayerFixtureWindow]::HasVisibleRegion(
        $statePath,
        $errorRegionLeft,
        40,
        $errorRegionWidth,
        120
      )) {
      throw "Windows player fixture error InfoBar region was not visible"
    }
    [pscustomobject]@{
      State = "error"
      InitialFullscreen = $fullScreenInitially
      WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
      ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
      Screenshot = $statePath
      MediaPath = (Resolve-Path $MediaPath).Path
    } | ConvertTo-Json
    return
  }

  if ($CompletionOnly) {
    [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)
    Start-Sleep -Milliseconds 700
    [CovePlayerFixtureWindow]::MoveWindow($handle, $OriginX, $OriginY, $Width, $Height, $true) | Out-Null
    [CovePlayerFixtureWindow]::SetForegroundWindow($handle) | Out-Null
    # Let the short clip reach its natural completion callback. Seeking to the
    # exact duration is not equivalent for every MPV/media_kit backend.
    Start-Sleep -Seconds ([Math]::Max(1, $CompletionWaitSeconds))
    $statePath = Join-Path $OutputDirectory "player_completion_state.png"
    if (-not (Wait-ForRenderedWindow $handle $statePath)) {
      throw "Windows player fixture completion state remained black"
    }
    [pscustomobject]@{
      State = "completion"
      InitialFullscreen = $fullScreenInitially
      WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
      ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
      Screenshot = $statePath
      MediaPath = (Resolve-Path $MediaPath).Path
    } | ConvertTo-Json
    return
  }

  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)
  Start-Sleep -Milliseconds 700
  [CovePlayerFixtureWindow]::MoveWindow($handle, $OriginX, $OriginY, $Width, $Height, $true) | Out-Null
  [CovePlayerFixtureWindow]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 500
  $windowedPath = Join-Path $OutputDirectory "player_windowed_ready.png"
  [CovePlayerFixtureWindow]::Capture($handle, $windowedPath)

  if ($FocusOnly) {
    # Freeze the video so focus-ring screenshots differ only by keyboard
    # traversal, not by changing frames or moving danmaku.
    [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Space)
    Start-Sleep -Milliseconds 700
    $focusPaths = @()
    $focusCount = [Math]::Max(1, $FocusTabCount)
    $focusChangedTransitions = 0
    [CovePlayerFixtureWindow]::SetCursorPos(640, 420) | Out-Null
    for ($focusIndex = 1; $focusIndex -le $focusCount; $focusIndex++) {
      [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Tab)
      [CovePlayerFixtureWindow]::SetCursorPos(640 + ($focusIndex % 2), 420) | Out-Null
      Start-Sleep -Milliseconds 250
      $focusPath = Join-Path $OutputDirectory ("player_keyboard_focus_{0:D2}.png" -f $focusIndex)
      [CovePlayerFixtureWindow]::Capture($handle, $focusPath)
      if (-not [CovePlayerFixtureWindow]::HasVisiblePixels($focusPath)) {
        throw "Windows player focus capture $focusIndex was blank"
      }
      if ($focusPaths.Count -gt 0 -and
          [CovePlayerFixtureWindow]::ChangedPixels(
            $focusPaths[$focusPaths.Count - 1],
            $focusPath
          ) -gt 0) {
        $focusChangedTransitions++
      }
      $focusPaths += $focusPath
    }
    if ($focusCount -gt 1 -and $focusChangedTransitions -eq 0) {
      throw "Windows player Tab traversal produced no visible focus changes"
    }
    [pscustomobject]@{
      State = "focus"
      InitialFullscreen = $fullScreenInitially
      WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
      ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
      FocusScreenshots = $focusPaths
      FocusTabCount = $focusCount
      FocusChangedTransitions = $focusChangedTransitions
      MediaPath = (Resolve-Path $MediaPath).Path
    } | ConvertTo-Json
    return
  }

  if ($DanmakuOnly) {
    # The media may finish opening before the controller is attached. Rewind
    # through the desktop shortcut so the fixture comments are fed from zero.
    [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Left)
    Start-Sleep -Milliseconds 1200
    $danmakuPath = Join-Path $OutputDirectory "player_danmaku_visible.png"
    if (-not (Wait-ForRenderedWindow $handle $danmakuPath)) {
      throw "Windows player fixture danmaku state remained black"
    }
    [pscustomobject]@{
      State = "danmaku"
      InitialFullscreen = $fullScreenInitially
      WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
      ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
      Screenshot = $danmakuPath
      MediaPath = (Resolve-Path $MediaPath).Path
    } | ConvertTo-Json
    return
  }

  if ($MediaCommandOnly) {
    # Freeze the clip first so the first before/after pair isolates the
    # simulated WM_APPCOMMAND transition from normal playback motion.
    [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Space)
    Start-Sleep -Milliseconds 700
    $beforePath = Join-Path $OutputDirectory "player_media_command_before.png"
    [CovePlayerFixtureWindow]::Capture($handle, $beforePath)
    [CovePlayerFixtureWindow]::SendMediaCommand(
      $handle,
      [CovePlayerFixtureWindow]::AppCommandMediaPlayPause
    )
    Start-Sleep -Milliseconds 700
    $afterPath = Join-Path $OutputDirectory "player_media_command_after.png"
    [CovePlayerFixtureWindow]::Capture($handle, $afterPath)
    if ([CovePlayerFixtureWindow]::ChangedPixels($beforePath, $afterPath) -eq 0) {
      throw "Simulated WM_APPCOMMAND play/pause produced no visible state change"
    }

    # The diagnostic InfoBar renders the last command, so the remaining
    # command paths can be checked without depending on video-frame timing.
    $commandCases = @(
      [pscustomobject]@{ Name = "play"; Value = [CovePlayerFixtureWindow]::AppCommandMediaPlay },
      [pscustomobject]@{ Name = "pause"; Value = [CovePlayerFixtureWindow]::AppCommandMediaPause },
      [pscustomobject]@{ Name = "rewind"; Value = [CovePlayerFixtureWindow]::AppCommandMediaRewind },
      [pscustomobject]@{ Name = "fastForward"; Value = [CovePlayerFixtureWindow]::AppCommandMediaFastForward },
      [pscustomobject]@{ Name = "previous"; Value = [CovePlayerFixtureWindow]::AppCommandMediaPreviousTrack },
      [pscustomobject]@{ Name = "next"; Value = [CovePlayerFixtureWindow]::AppCommandMediaNextTrack }
    )
    $commandScreenshots = [ordered]@{
      playPause = $afterPath
    }
    $previousPath = $afterPath
    foreach ($commandCase in $commandCases) {
      [CovePlayerFixtureWindow]::SendMediaCommand($handle, $commandCase.Value)
      Start-Sleep -Milliseconds 500
      $commandPath = Join-Path $OutputDirectory ("player_media_command_{0}.png" -f $commandCase.Name)
      if (-not (Wait-ForRenderedWindow $handle $commandPath)) {
        throw "Simulated WM_APPCOMMAND $($commandCase.Name) did not render a visible state"
      }
      if ([CovePlayerFixtureWindow]::ChangedPixels($previousPath, $commandPath) -eq 0) {
        throw "Simulated WM_APPCOMMAND $($commandCase.Name) produced no visible state change"
      }
      $commandScreenshots[$commandCase.Name] = $commandPath
      $previousPath = $commandPath
    }

    # Stop is intentionally sent last because it leaves the player route. The
    # normal cleanup below still owns process shutdown if the route remains.
    [CovePlayerFixtureWindow]::SendMediaCommand(
      $handle,
      [CovePlayerFixtureWindow]::AppCommandMediaStop
    )
    Start-Sleep -Milliseconds 500
    [pscustomobject]@{
      State = "media-command-simulated"
      Command = "APPCOMMAND_MEDIA_PLAY_PAUSE"
      Commands = @(
        "APPCOMMAND_MEDIA_PLAY_PAUSE",
        "APPCOMMAND_MEDIA_PLAY",
        "APPCOMMAND_MEDIA_PAUSE",
        "APPCOMMAND_MEDIA_REWIND",
        "APPCOMMAND_MEDIA_FAST_FORWARD",
        "APPCOMMAND_MEDIA_PREVIOUSTRACK",
        "APPCOMMAND_MEDIA_NEXTTRACK",
        "APPCOMMAND_MEDIA_STOP"
      )
      Simulated = $true
      InitialFullscreen = $fullScreenInitially
      WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
      ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
      BeforeScreenshot = $beforePath
      AfterScreenshot = $afterPath
      CommandScreenshots = $commandScreenshots
      MediaPath = (Resolve-Path $MediaPath).Path
    } | ConvertTo-Json
    return
  }

  # Capture track pickers before the short fixture reaches its completion queue.
  Start-Sleep -Seconds 2
  $audioX = 0
  $subtitleX = 0
  $controlsY = 0
  if ([CovePlayerFixtureWindow]::GetWindowRect($handle, [ref]$rect)) {
    $audioX = $rect.Left + 34
    $subtitleX = $rect.Left + 80
    $controlsY = $rect.Top + $Height - 34
    [CovePlayerFixtureWindow]::SetCursorPos($audioX, $controlsY) | Out-Null
    Start-Sleep -Milliseconds 700
    [CovePlayerFixtureWindow]::Click($audioX, $controlsY)
    Start-Sleep -Milliseconds 500
  }
  $audioPath = Join-Path $OutputDirectory "player_audio_tracks.png"
  [CovePlayerFixtureWindow]::Capture($handle, $audioPath)
  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)

  # Select the second audio row, reopen the picker, and capture its selected state.
  $audioSelectedPath = Join-Path $OutputDirectory "player_audio_track_selected.png"
  if ([CovePlayerFixtureWindow]::GetWindowRect($handle, [ref]$rect)) {
    [CovePlayerFixtureWindow]::Click($rect.Right - 180, $rect.Top + 415)
    Start-Sleep -Milliseconds 500
    [CovePlayerFixtureWindow]::SetCursorPos($audioX, $controlsY) | Out-Null
    Start-Sleep -Milliseconds 700
    [CovePlayerFixtureWindow]::Click($audioX, $controlsY)
    Start-Sleep -Milliseconds 500
  }
  [CovePlayerFixtureWindow]::Capture($handle, $audioSelectedPath)
  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)

  if ([CovePlayerFixtureWindow]::GetWindowRect($handle, [ref]$rect)) {
    [CovePlayerFixtureWindow]::SetCursorPos($subtitleX, $controlsY) | Out-Null
    Start-Sleep -Milliseconds 700
    [CovePlayerFixtureWindow]::Click($subtitleX, $controlsY)
    Start-Sleep -Milliseconds 500
  }
  $subtitlePath = Join-Path $OutputDirectory "player_subtitle_tracks.png"
  [CovePlayerFixtureWindow]::Capture($handle, $subtitlePath)
  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)

  $maximizedAfterTitlebarClick = $false
  $restoredAfterTitlebarClick = $false
  if ([CovePlayerFixtureWindow]::GetWindowRect($handle, [ref]$rect)) {
    [CovePlayerFixtureWindow]::Click($rect.Right - 54, $rect.Top + 22)
    Start-Sleep -Milliseconds 700
    $maximizedAfterTitlebarClick = [CovePlayerFixtureWindow]::IsZoomed($handle)
    if ($maximizedAfterTitlebarClick -and
        [CovePlayerFixtureWindow]::GetWindowRect($handle, [ref]$rect)) {
      [CovePlayerFixtureWindow]::Click($rect.Right - 54, $rect.Top + 22)
      Start-Sleep -Milliseconds 700
      $restoredAfterTitlebarClick = -not [CovePlayerFixtureWindow]::IsZoomed($handle)
    }
  }

  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::F11)
  Start-Sleep -Milliseconds 700
  $fullScreenAfterF11 = $false
  $fullScreenAfterF11 = [CovePlayerFixtureWindow]::IsFullscreen($handle)
  $fullScreenAfterF11Path = Join-Path $OutputDirectory "player_fullscreen_after_f11.png"
  [CovePlayerFixtureWindow]::Capture($handle, $fullScreenAfterF11Path)

  [CovePlayerFixtureWindow]::WindowKey($handle, [CovePlayerFixtureWindow]::Escape)
  Start-Sleep -Milliseconds 700
  $windowedAfterEscape = $false
  $windowedAfterEscape = -not [CovePlayerFixtureWindow]::IsFullscreen($handle)
  $windowedAfterEscapePath = Join-Path $OutputDirectory "player_windowed_after_escape.png"
  [CovePlayerFixtureWindow]::Capture($handle, $windowedAfterEscapePath)

  [CovePlayerFixtureWindow]::Wheel(640, 420, -480)
  Start-Sleep -Milliseconds 500
  [CovePlayerFixtureWindow]::RightClick(640, 420)
  Start-Sleep -Milliseconds 400
  $contextPath = Join-Path $OutputDirectory "player_context_menu.png"
  [CovePlayerFixtureWindow]::Capture($handle, $contextPath)
  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Escape)

  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Tab)
  Start-Sleep -Milliseconds 500
  $focusPath = Join-Path $OutputDirectory "player_keyboard_focus.png"
  [CovePlayerFixtureWindow]::Capture($handle, $focusPath)
  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Space)
  Start-Sleep -Milliseconds 500
  $pausedPath = Join-Path $OutputDirectory "player_after_keyboard_pause.png"
  [CovePlayerFixtureWindow]::Capture($handle, $pausedPath)

  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Right)
  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Up)
  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Left)
  [CovePlayerFixtureWindow]::Key([CovePlayerFixtureWindow]::Down)
  Start-Sleep -Milliseconds 500
  $arrowPath = Join-Path $OutputDirectory "player_after_arrow_keys.png"
  [CovePlayerFixtureWindow]::Capture($handle, $arrowPath)

  # The complete interaction flow can outlive the first queued item. Use the
  # dedicated -CompletionOnly mode for a deterministic completion screenshot;
  # do not label a later second-item frame as the completion state here.
  $completionPath = $null

  [pscustomobject]@{
    InitialFullscreen = $fullScreenInitially
    WindowDpi = [CovePlayerFixtureWindow]::WindowDpi($handle)
    ActiveMonitorCount = [CovePlayerFixtureWindow]::ActiveMonitorCount()
    FullscreenAfterF11 = $fullScreenAfterF11
    WindowedAfterEscape = $windowedAfterEscape
    MaximizedAfterTitlebarClick = $maximizedAfterTitlebarClick
    RestoredAfterTitlebarClick = $restoredAfterTitlebarClick
    InitialScreenshot = $initialPath
    WindowedScreenshot = $windowedPath
    FullscreenAfterF11Screenshot = $fullScreenAfterF11Path
    WindowedAfterEscapeScreenshot = $windowedAfterEscapePath
    ContextMenuScreenshot = $contextPath
    AudioTracksScreenshot = $audioPath
    AudioSelectedScreenshot = $audioSelectedPath
    SubtitleTracksScreenshot = $subtitlePath
    KeyboardFocusScreenshot = $focusPath
    KeyboardPauseScreenshot = $pausedPath
    ArrowKeysScreenshot = $arrowPath
    CompletionScreenshot = $completionPath
    CompletionCaptureMode = "CompletionOnly"
    MediaPath = (Resolve-Path $MediaPath).Path
  } | ConvertTo-Json
} finally {
  if (-not $process.HasExited) {
    Stop-Process -Id $process.Id -Force
    $process.WaitForExit()
  }
  if (Test-Path -LiteralPath $probePath) {
    Remove-Item -LiteralPath $probePath -Force -ErrorAction SilentlyContinue
  }
}
