#include <winsock2.h>

#include "flutter_window.h"

#include <commctrl.h>
#include <flutter/standard_method_codec.h>
#include <ipifcons.h>
#include <netioapi.h>
#include <windowsx.h>
#include <shobjidl.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "window_state.h"
#include "windows_open_request.h"
#include "utils.h"

namespace {

constexpr UINT_PTR kFlutterViewSubclassId = 1;

bool IsResizeHitTest(LRESULT hit_test) {
  switch (hit_test) {
    case HTLEFT:
    case HTRIGHT:
    case HTTOP:
    case HTTOPLEFT:
    case HTTOPRIGHT:
    case HTBOTTOM:
    case HTBOTTOMLEFT:
    case HTBOTTOMRIGHT:
      return true;
    default:
      return false;
  }
}

flutter::EncodableValue ReadWindowsPlayerDeviceStatus() {
  flutter::EncodableMap values;

  SYSTEM_POWER_STATUS power_status{};
  if (GetSystemPowerStatus(&power_status) == TRUE &&
      power_status.BatteryLifePercent != 255) {
    values[flutter::EncodableValue("batteryPercent")] =
        flutter::EncodableValue(
            static_cast<int64_t>(power_status.BatteryLifePercent));
    values[flutter::EncodableValue("isCharging")] = flutter::EncodableValue(
        power_status.ACLineStatus == 1 || power_status.BatteryFlag == 8);
  }

  MIB_IF_TABLE2* table = nullptr;
  if (GetIfTable2(&table) == NO_ERROR && table != nullptr) {
    uint64_t received_bytes = 0;
    bool wifi = false;
    bool cellular = false;
    for (ULONG index = 0; index < table->NumEntries; ++index) {
      const auto& row = table->Table[index];
      if (row.OperStatus != IfOperStatusUp) continue;
      received_bytes += row.InOctets;
      wifi = wifi || row.Type == IF_TYPE_IEEE80211;
      cellular = cellular || row.Type == IF_TYPE_WWANPP ||
                 row.Type == IF_TYPE_WWANPP2;
    }
    FreeMibTable(table);

    static ULONGLONG previous_tick = 0;
    static uint64_t previous_bytes = 0;
    const ULONGLONG current_tick = GetTickCount64();
    if (previous_tick != 0 && current_tick > previous_tick &&
        received_bytes >= previous_bytes) {
      const auto elapsed_ms = current_tick - previous_tick;
      const auto bytes_per_second =
          (received_bytes - previous_bytes) * 1000 / elapsed_ms;
      values[flutter::EncodableValue("receiveBytesPerSecond")] =
          flutter::EncodableValue(static_cast<int64_t>(bytes_per_second));
    }
    previous_tick = current_tick;
    previous_bytes = received_bytes;
    values[flutter::EncodableValue("networkType")] = flutter::EncodableValue(
        cellular ? "cellular" : wifi ? "wifi" : "other");
  }
  return flutter::EncodableValue(values);
}

HWND TopLevelWindow(HWND child) {
  const HWND top_level = GetAncestor(child, GA_ROOT);
  return top_level == child ? nullptr : top_level;
}

bool ForwardResizeMouseDown(HWND child, LPARAM lparam) {
  const HWND top_level = TopLevelWindow(child);
  if (top_level == nullptr) return false;

  POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
  if (!ClientToScreen(child, &point)) return false;
  const LPARAM screen_position = MAKELPARAM(point.x, point.y);
  const LRESULT hit_test =
      SendMessage(top_level, WM_NCHITTEST, 0, screen_position);
  if (!IsResizeHitTest(hit_test)) return false;

  ReleaseCapture();
  SendMessage(top_level, WM_NCLBUTTONDOWN,
              static_cast<WPARAM>(hit_test), screen_position);
  return true;
}

LRESULT CALLBACK FlutterViewSubclassProc(
    HWND window, UINT message, WPARAM wparam, LPARAM lparam,
    UINT_PTR subclass_id, DWORD_PTR) {
  if (message == WM_NCHITTEST) {
    const HWND top_level = TopLevelWindow(window);
    if (top_level != nullptr) {
      const LRESULT hit_test =
          SendMessage(top_level, WM_NCHITTEST, wparam, lparam);
      if (IsResizeHitTest(hit_test)) return hit_test;
    }
  }
  if (message == WM_LBUTTONDOWN && ForwardResizeMouseDown(window, lparam)) {
    return 0;
  }
  if (message == WM_NCLBUTTONDOWN &&
      IsResizeHitTest(static_cast<LRESULT>(wparam))) {
    const HWND top_level = TopLevelWindow(window);
    if (top_level != nullptr) {
      ReleaseCapture();
      return SendMessage(top_level, message, wparam, lparam);
    }
  }
  if (message == WM_SETCURSOR &&
      IsResizeHitTest(static_cast<LRESULT>(
          static_cast<short>(LOWORD(lparam))))) {
    const HWND top_level = TopLevelWindow(window);
    if (top_level != nullptr) {
      return SendMessage(top_level, message, wparam, lparam);
    }
  }
  if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(window, FlutterViewSubclassProc, subclass_id);
  }
  return DefSubclassProc(window, message, wparam, lparam);
}

constexpr wchar_t kBlackoutWindowClassName[] = L"COVE_SECONDARY_BLACKOUT_WINDOW";
constexpr UINT kTaskbarBtnPrevious = 40001;
constexpr UINT kTaskbarBtnPlayPause = 40002;
constexpr UINT kTaskbarBtnNext = 40003;

bool EnsureBlackoutWindowClass() {
  static bool registered = false;
  if (registered) return true;
  WNDCLASSW wc{};
  wc.lpfnWndProc = DefWindowProcW;
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.lpszClassName = kBlackoutWindowClassName;
  wc.hbrBackground = static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH));
  if (RegisterClassW(&wc) == 0 &&
      GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
    return false;
  }
  registered = true;
  return true;
}

struct MonitorCollectContext {
  HMONITOR primary_monitor = nullptr;
  std::vector<RECT> rects;
};

BOOL CALLBACK CollectSecondaryMonitorRects(HMONITOR monitor, HDC, LPRECT rect,
                                           LPARAM data) {
  auto* ctx = reinterpret_cast<MonitorCollectContext*>(data);
  if (ctx != nullptr && rect != nullptr && monitor != ctx->primary_monitor) {
    ctx->rects.push_back(*rect);
  }
  return TRUE;
}

enum class TaskbarGlyphKind { kPrevious, kPlay, kPause, kNext };

HICON CreateTaskbarGlyphIcon(TaskbarGlyphKind kind) {
  constexpr int kSize = 16;
  BITMAPV5HEADER bi{};
  bi.bV5Size = sizeof(BITMAPV5HEADER);
  bi.bV5Width = kSize;
  bi.bV5Height = -kSize;
  bi.bV5Planes = 1;
  bi.bV5BitCount = 32;
  bi.bV5Compression = BI_BITFIELDS;
  bi.bV5RedMask = 0x00FF0000;
  bi.bV5GreenMask = 0x0000FF00;
  bi.bV5BlueMask = 0x000000FF;
  bi.bV5AlphaMask = 0xFF000000;

  void* bits = nullptr;
  HDC screen_dc = GetDC(nullptr);
  HBITMAP color_bitmap =
      CreateDIBSection(screen_dc, reinterpret_cast<BITMAPINFO*>(&bi),
                       DIB_RGB_COLORS, &bits, nullptr, 0);
  if (screen_dc != nullptr) ReleaseDC(nullptr, screen_dc);
  if (color_bitmap == nullptr || bits == nullptr) {
    if (color_bitmap != nullptr) DeleteObject(color_bitmap);
    return nullptr;
  }

  auto* pixels = static_cast<uint32_t*>(bits);
  std::fill(pixels, pixels + kSize * kSize, 0x00000000u);
  auto put = [pixels, kSize](int x, int y) {
    if (x >= 0 && x < kSize && y >= 0 && y < kSize) {
      pixels[y * kSize + x] = 0xFFFFFFFFu;
    }
  };
  auto fill_rect = [&put](int x0, int y0, int x1, int y1) {
    for (int y = y0; y <= y1; ++y) {
      for (int x = x0; x <= x1; ++x) put(x, y);
    }
  };

  switch (kind) {
    case TaskbarGlyphKind::kPlay:
      for (int x = 4; x <= 12; ++x) {
        const int half = ((12 - x) * 5) / 8;
        fill_rect(x, 8 - half, x, 8 + half);
      }
      break;
    case TaskbarGlyphKind::kPause:
      fill_rect(4, 3, 6, 12);
      fill_rect(9, 3, 11, 12);
      break;
    case TaskbarGlyphKind::kPrevious:
      fill_rect(3, 3, 4, 12);
      for (int x = 6; x <= 12; ++x) {
        const int half = ((x - 6) * 5) / 6;
        fill_rect(x, 8 - half, x, 8 + half);
      }
      break;
    case TaskbarGlyphKind::kNext:
      for (int x = 3; x <= 9; ++x) {
        const int half = ((9 - x) * 5) / 6;
        fill_rect(x, 8 - half, x, 8 + half);
      }
      fill_rect(11, 3, 12, 12);
      break;
  }

  HBITMAP mask_bitmap = CreateBitmap(kSize, kSize, 1, 1, nullptr);
  ICONINFO info{};
  info.fIcon = TRUE;
  info.hbmMask = mask_bitmap;
  info.hbmColor = color_bitmap;
  HICON icon = CreateIconIndirect(&info);
  DeleteObject(mask_bitmap);
  DeleteObject(color_bitmap);
  return icon;
}

}  // namespace

class PlayerHostWindow : public Win32Window {
 public:
  explicit PlayerHostWindow(FlutterWindow* owner) : owner_(owner) {}

  void SetPictureInPicture(bool enabled) { picture_in_picture_ = enabled; }

 protected:
  Size GetMinimumWindowSize() const override {
    return picture_in_picture_ ? Size(320, 220) : Size(640, 400);
  }

  LRESULT MessageHandler(HWND window, UINT const message,
                         WPARAM const wparam,
                         LPARAM const lparam) noexcept override {
    LRESULT result = 0;
    if (owner_ != nullptr && owner_->HandlePlayerHostMessage(
                                 window, message, wparam, lparam, &result)) {
      return result;
    }
    return Win32Window::MessageHandler(window, message, wparam, lparam);
  }

 private:
  FlutterWindow* owner_;
  bool picture_in_picture_ = false;
};

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             WindowsOpenRequestBroker* open_request_broker)
    : project_(project), open_request_broker_(open_request_broker) {}

FlutterWindow::~FlutterWindow() {
  ClearSecondaryMonitorBlackout();
  ReleaseTaskbarResources();
}

void FlutterWindow::RestorePlacement() {
  RestoreWindowPlacement(GetHandle());
}

bool FlutterWindow::SetFullscreen(bool enabled) {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr || enabled == fullscreen_) return hwnd != nullptr;

  if (enabled) {
    windowed_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
    windowed_placement_.length = sizeof(WINDOWPLACEMENT);
    if (!GetWindowPlacement(hwnd, &windowed_placement_)) return false;

    MONITORINFO monitor_info{sizeof(MONITORINFO)};
    HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    if (!GetMonitorInfo(monitor, &monitor_info)) return false;

    SetWindowLongPtr(
        hwnd, GWL_STYLE,
        windowed_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
    SetWindowPos(hwnd, HWND_TOP, monitor_info.rcMonitor.left,
                 monitor_info.rcMonitor.top,
                 monitor_info.rcMonitor.right - monitor_info.rcMonitor.left,
                 monitor_info.rcMonitor.bottom - monitor_info.rcMonitor.top,
                 SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
    fullscreen_ = true;
    NotifyFullscreenChanged();
    UpdateSecondaryMonitorBlackout();
    return true;
  }

  SetWindowLongPtr(hwnd, GWL_STYLE, windowed_style_);
  LONG minimum_width = 960;
  LONG minimum_height = 600;
  if (player_window_mode_ == PlayerWindowMode::kDetached) {
    minimum_width = 640;
    minimum_height = 400;
  } else if (player_window_mode_ == PlayerWindowMode::kPictureInPicture) {
    minimum_width = 320;
    minimum_height = 220;
  }
  if (!ApplyWindowPlacement(hwnd, windowed_placement_, minimum_width,
                            minimum_height)) {
    return false;
  }
  SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
               SWP_NOZORDER | SWP_NOMOVE | SWP_NOSIZE | SWP_NOOWNERZORDER |
               SWP_FRAMECHANGED);
  fullscreen_ = false;
  NotifyFullscreenChanged();
  UpdateSecondaryMonitorBlackout();
  return true;
}

void FlutterWindow::NotifyFullscreenChanged() {
  if (!window_control_channel_) return;
  window_control_channel_->InvokeMethod(
      "fullscreenChanged",
      std::make_unique<flutter::EncodableValue>(fullscreen_));
}

void FlutterWindow::NotifyWindowStateChanged(HWND window) {
  if (!window_control_channel_ || window == nullptr) return;
  const bool maximized = IsZoomed(window) != FALSE;
  window_control_channel_->InvokeMethod(
      "windowStateChanged",
      std::make_unique<flutter::EncodableValue>(maximized));
}

void FlutterWindow::NotifyContextMenuRequested() {
  if (!window_control_channel_) return;
  window_control_channel_->InvokeMethod(
      "contextMenuRequested", std::make_unique<flutter::EncodableValue>());
}

void FlutterWindow::NotifySystemMediaCommand(const char* command) {
  if (!window_control_channel_ || command == nullptr) return;
  window_control_channel_->InvokeMethod(
      "systemMediaCommand",
      std::make_unique<flutter::EncodableValue>(std::string(command)));
}

void FlutterWindow::NotifyPlayerWindowModeChanged() {
  if (!window_control_channel_) return;
  std::string mode = "main";
  if (player_window_mode_ == PlayerWindowMode::kDetached) {
    mode = "detached";
  } else if (player_window_mode_ == PlayerWindowMode::kPictureInPicture) {
    mode = "pictureInPicture";
  }
  flutter::EncodableMap state;
  state[flutter::EncodableValue("mode")] = flutter::EncodableValue(mode);
  state[flutter::EncodableValue("alwaysOnTop")] =
      flutter::EncodableValue(player_window_always_on_top_);
  window_control_channel_->InvokeMethod(
      "playerWindowModeChanged",
      std::make_unique<flutter::EncodableValue>(state));
}

void FlutterWindow::NotifyPlayerWindowCloseRequested() {
  if (!window_control_channel_) return;
  window_control_channel_->InvokeMethod(
      "playerWindowCloseRequested",
      std::make_unique<flutter::EncodableValue>());
}

void FlutterWindow::NotifyOpenMediaRequestsChanged() {
  if (!window_control_channel_) return;
  window_control_channel_->InvokeMethod(
      "openMediaRequestsChanged", std::make_unique<flutter::EncodableValue>());
}

bool FlutterWindow::HandlePlayerHostMessage(HWND window, UINT message,
                                            WPARAM wparam, LPARAM lparam,
                                            LRESULT* result) {
  if (result == nullptr) return false;
  if (message == WM_CLOSE) {
    ReturnPlayerViewToMain(true);
    *result = 0;
    return true;
  }
  if (message == WM_KEYDOWN || message == WM_SYSKEYDOWN) {
    if (wparam == VK_F11) {
      SetFullscreen(!fullscreen_);
      *result = 0;
      return true;
    }
    if (wparam == VK_ESCAPE && fullscreen_) {
      SetFullscreen(false);
      *result = 0;
      return true;
    }
  }
  if (message == WM_CONTEXTMENU && lparam == static_cast<LPARAM>(-1)) {
    NotifyContextMenuRequested();
    *result = 0;
    return true;
  }
  if (message == WM_SIZE) {
    NotifyWindowStateChanged(window);
    if (fullscreen_ && dim_secondary_displays_) {
      UpdateSecondaryMonitorBlackout();
    }
  }

  if (system_media_command_enabled_ && message == WM_APPCOMMAND) {
    const auto command = GET_APPCOMMAND_LPARAM(lparam);
    const char* media_command = nullptr;
    switch (command) {
      case APPCOMMAND_MEDIA_PLAY_PAUSE:
        media_command = "playPause";
        break;
      case APPCOMMAND_MEDIA_PLAY:
        media_command = "play";
        break;
      case APPCOMMAND_MEDIA_PAUSE:
        media_command = "pause";
        break;
      case APPCOMMAND_MEDIA_REWIND:
        media_command = "rewind";
        break;
      case APPCOMMAND_MEDIA_FAST_FORWARD:
        media_command = "fastForward";
        break;
      case APPCOMMAND_MEDIA_PREVIOUSTRACK:
        media_command = "previous";
        break;
      case APPCOMMAND_MEDIA_NEXTTRACK:
        media_command = "next";
        break;
      case APPCOMMAND_MEDIA_STOP:
        media_command = "stop";
        break;
    }
    if (media_command != nullptr) {
      NotifySystemMediaCommand(media_command);
      *result = 0;
      return true;
    }
  }

  if (taskbar_button_created_message_ != 0 &&
      message == taskbar_button_created_message_) {
    host_taskbar_buttons_added_ = false;
    UpdateTaskbarThumbButtons();
    *result = 0;
    return true;
  }
  if (message == WM_COMMAND && HandleTaskbarCommand(wparam)) {
    *result = 0;
    return true;
  }

  if (flutter_controller_) {
    std::optional<LRESULT> plugin_result =
        flutter_controller_->HandleTopLevelWindowProc(window, message, wparam,
                                                      lparam);
    if (plugin_result) {
      *result = *plugin_result;
      return true;
    }
  }
  return false;
}

bool FlutterWindow::StartWindowDrag() {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr) return false;
  ReleaseCapture();
  SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  return true;
}

bool FlutterWindow::MinimizeWindow() {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr) return false;
  ShowWindow(hwnd, SW_MINIMIZE);
  return true;
}

bool FlutterWindow::ToggleMaximizeWindow() {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr) return false;
  ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
  return true;
}

bool FlutterWindow::CloseWindow() {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr) return false;
  return PostMessage(hwnd, WM_CLOSE, 0, 0) != FALSE;
}

HWND FlutterWindow::ActiveWindow() {
  if (player_window_mode_ != PlayerWindowMode::kMain && player_host_) {
    return player_host_->GetHandle();
  }
  return GetHandle();
}

bool FlutterWindow::SetPlayerWindowMode(const std::string& mode) {
  PlayerWindowMode target;
  if (mode == "main") {
    target = PlayerWindowMode::kMain;
  } else if (mode == "detached") {
    target = PlayerWindowMode::kDetached;
  } else if (mode == "pictureInPicture") {
    target = PlayerWindowMode::kPictureInPicture;
  } else {
    return false;
  }
  if (target == player_window_mode_) return true;

  if (fullscreen_ && !SetFullscreen(false)) return false;
  if (target == PlayerWindowMode::kMain) {
    ReturnPlayerViewToMain(false);
    return true;
  }

  HWND main_window = GetHandle();
  if (main_window == nullptr || !flutter_controller_ ||
      !flutter_controller_->view()) {
    return false;
  }
  if (!player_host_) {
    player_host_ = std::make_unique<PlayerHostWindow>(this);
    if (!player_host_->Create(L"CovePlayer Player", Point(100, 100),
                              Size(960, 600))) {
      player_host_.reset();
      return false;
    }
    player_host_->SetQuitOnClose(false);
    host_taskbar_buttons_added_ = false;
  }

  HWND host = player_host_->GetHandle();
  if (host == nullptr) return false;
  if (player_window_mode_ == PlayerWindowMode::kDetached) {
    detached_placement_.length = sizeof(WINDOWPLACEMENT);
    has_detached_placement_ =
        GetWindowPlacement(host, &detached_placement_) != FALSE;
  }

  const bool picture_in_picture = target == PlayerWindowMode::kPictureInPicture;
  const bool target_always_on_top =
      picture_in_picture ||
      (target == PlayerWindowMode::kDetached &&
       player_window_mode_ == PlayerWindowMode::kDetached &&
       player_window_always_on_top_);
  int show_command = SW_SHOWNORMAL;

  if (picture_in_picture) {
    HWND reference_window =
        player_window_mode_ == PlayerWindowMode::kDetached ? host : main_window;
    HMONITOR monitor =
        MonitorFromWindow(reference_window, MONITOR_DEFAULTTONEAREST);
    MONITORINFO info{sizeof(MONITORINFO)};
    if (!GetMonitorInfo(monitor, &info)) return false;
    const UINT dpi = GetDpiForWindow(reference_window);
    const int width = MulDiv(480, dpi == 0 ? 96 : dpi, 96);
    const int height = MulDiv(320, dpi == 0 ? 96 : dpi, 96);
    const int margin = MulDiv(24, dpi == 0 ? 96 : dpi, 96);
    if (!SetWindowPos(host, HWND_TOPMOST, info.rcWork.right - width - margin,
                      info.rcWork.bottom - height - margin, width, height,
                      SWP_NOACTIVATE | SWP_FRAMECHANGED)) {
      return false;
    }
  } else if (has_detached_placement_) {
    show_command = detached_placement_.showCmd == SW_SHOWMAXIMIZED
                       ? SW_SHOWMAXIMIZED
                       : SW_SHOWNORMAL;
    WINDOWPLACEMENT hidden_placement = detached_placement_;
    hidden_placement.showCmd = SW_HIDE;
    if (!ApplyWindowPlacement(host, hidden_placement, 640, 400) ||
        !SetWindowPos(host,
                      target_always_on_top ? HWND_TOPMOST : HWND_NOTOPMOST, 0,
                      0, 0, 0,
                      SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE |
                          SWP_FRAMECHANGED)) {
      return false;
    }
  } else {
    RECT bounds{};
    if (!GetWindowRect(main_window, &bounds) ||
        !SetWindowPos(host,
                      target_always_on_top ? HWND_TOPMOST : HWND_NOTOPMOST,
                      bounds.left, bounds.top, bounds.right - bounds.left,
                      bounds.bottom - bounds.top,
                      SWP_NOACTIVATE | SWP_FRAMECHANGED)) {
      return false;
    }
  }

  player_host_->SetPictureInPicture(picture_in_picture);
  player_window_mode_ = target;
  player_window_always_on_top_ = target_always_on_top;
  player_host_->SetChildContent(
      flutter_controller_->view()->GetNativeWindow());
  ShowWindow(host, show_command);
  ShowWindow(main_window, SW_HIDE);
  SetForegroundWindow(host);
  NotifyPlayerWindowModeChanged();
  NotifyWindowStateChanged(host);
  UpdateSecondaryMonitorBlackout();
  UpdateTaskbarThumbButtons();
  return true;
}

bool FlutterWindow::SetPlayerWindowAlwaysOnTop(bool enabled) {
  if (player_window_mode_ == PlayerWindowMode::kMain || !player_host_) {
    return false;
  }
  if (player_window_mode_ == PlayerWindowMode::kPictureInPicture && !enabled) {
    NotifyPlayerWindowModeChanged();
    return false;
  }
  HWND host = player_host_->GetHandle();
  if (host == nullptr) return false;
  if (!SetWindowPos(host, enabled ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                    SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE)) {
    return false;
  }
  player_window_always_on_top_ = enabled;
  NotifyPlayerWindowModeChanged();
  return true;
}

void FlutterWindow::ReturnPlayerViewToMain(bool close_requested) {
  if (player_window_mode_ == PlayerWindowMode::kMain) return;
  if (fullscreen_) SetFullscreen(false);
  HWND main_window = GetHandle();
  HWND host = player_host_ ? player_host_->GetHandle() : nullptr;
  if (main_window == nullptr || !flutter_controller_ ||
      !flutter_controller_->view()) {
    return;
  }
  if (player_window_mode_ == PlayerWindowMode::kDetached && host != nullptr) {
    detached_placement_.length = sizeof(WINDOWPLACEMENT);
    has_detached_placement_ =
        GetWindowPlacement(host, &detached_placement_) != FALSE;
  }
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  if (host != nullptr) {
    ShowWindow(host, SW_HIDE);
    SetWindowPos(host, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  }
  player_window_mode_ = PlayerWindowMode::kMain;
  player_window_always_on_top_ = false;
  ShowWindow(main_window, IsZoomed(main_window) ? SW_SHOWMAXIMIZED
                                                : SW_SHOWNORMAL);
  SetForegroundWindow(main_window);
  NotifyPlayerWindowModeChanged();
  NotifyWindowStateChanged(main_window);
  UpdateSecondaryMonitorBlackout();
  UpdateTaskbarThumbButtons();
  if (close_requested) NotifyPlayerWindowCloseRequested();
}

void FlutterWindow::ClearSecondaryMonitorBlackout() {
  for (HWND wnd : blackout_windows_) {
    if (wnd != nullptr && IsWindow(wnd)) {
      DestroyWindow(wnd);
    }
  }
  blackout_windows_.clear();
}

void FlutterWindow::UpdateSecondaryMonitorBlackout() {
  ClearSecondaryMonitorBlackout();
  if (!fullscreen_ || !dim_secondary_displays_) return;
  HWND active = ActiveWindow();
  if (active == nullptr || IsIconic(active)) return;
  if (!EnsureBlackoutWindowClass()) return;

  MonitorCollectContext ctx;
  ctx.primary_monitor = MonitorFromWindow(active, MONITOR_DEFAULTTONEAREST);
  EnumDisplayMonitors(nullptr, nullptr, CollectSecondaryMonitorRects,
                      reinterpret_cast<LPARAM>(&ctx));
  for (const RECT& rect : ctx.rects) {
    const int width = rect.right - rect.left;
    const int height = rect.bottom - rect.top;
    if (width <= 0 || height <= 0) continue;
    HWND blackout = CreateWindowExW(
        WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST,
        kBlackoutWindowClassName, L"", WS_POPUP, rect.left, rect.top, width,
        height, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    if (blackout != nullptr) {
      ShowWindow(blackout, SW_SHOWNOACTIVATE);
      blackout_windows_.push_back(blackout);
    }
  }
}

bool FlutterWindow::SetDimSecondaryDisplays(bool enabled) {
  dim_secondary_displays_ = enabled;
  UpdateSecondaryMonitorBlackout();
  return true;
}

void FlutterWindow::EnsureTaskbarIcons() {
  if (icon_prev_ == nullptr) {
    icon_prev_ = CreateTaskbarGlyphIcon(TaskbarGlyphKind::kPrevious);
  }
  if (icon_play_ == nullptr) {
    icon_play_ = CreateTaskbarGlyphIcon(TaskbarGlyphKind::kPlay);
  }
  if (icon_pause_ == nullptr) {
    icon_pause_ = CreateTaskbarGlyphIcon(TaskbarGlyphKind::kPause);
  }
  if (icon_next_ == nullptr) {
    icon_next_ = CreateTaskbarGlyphIcon(TaskbarGlyphKind::kNext);
  }
}

void FlutterWindow::ReleaseTaskbarResources() {
  if (taskbar_list_ != nullptr) {
    taskbar_list_->Release();
    taskbar_list_ = nullptr;
  }
  if (icon_prev_ != nullptr) {
    DestroyIcon(icon_prev_);
    icon_prev_ = nullptr;
  }
  if (icon_play_ != nullptr) {
    DestroyIcon(icon_play_);
    icon_play_ = nullptr;
  }
  if (icon_pause_ != nullptr) {
    DestroyIcon(icon_pause_);
    icon_pause_ = nullptr;
  }
  if (icon_next_ != nullptr) {
    DestroyIcon(icon_next_);
    icon_next_ = nullptr;
  }
  main_taskbar_buttons_added_ = false;
  host_taskbar_buttons_added_ = false;
}

void FlutterWindow::UpdateTaskbarThumbButtons() {
  HWND hwnd = ActiveWindow();
  if (hwnd == nullptr || !IsWindow(hwnd)) return;
  if (taskbar_list_ == nullptr) {
    ITaskbarList3* list = nullptr;
    const HRESULT hr = CoCreateInstance(
        CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&list));
    if (FAILED(hr) || list == nullptr) return;
    if (FAILED(list->HrInit())) {
      list->Release();
      return;
    }
    taskbar_list_ = list;
  }
  EnsureTaskbarIcons();

  bool& added = (hwnd == GetHandle()) ? main_taskbar_buttons_added_
                                      : host_taskbar_buttons_added_;

  THUMBBUTTON buttons[3]{};
  buttons[0].dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
  buttons[0].iId = kTaskbarBtnPrevious;
  buttons[0].hIcon = icon_prev_;
  wcscpy_s(buttons[0].szTip, L"上一集");
  buttons[0].dwFlags = !taskbar_visible_
                           ? THBF_HIDDEN
                           : (taskbar_has_previous_ ? THBF_ENABLED
                                                    : THBF_DISABLED);

  buttons[1].dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
  buttons[1].iId = kTaskbarBtnPlayPause;
  buttons[1].hIcon = taskbar_playing_ ? icon_pause_ : icon_play_;
  wcscpy_s(buttons[1].szTip, taskbar_playing_ ? L"暂停" : L"播放");
  buttons[1].dwFlags = taskbar_visible_ ? THBF_ENABLED : THBF_HIDDEN;

  buttons[2].dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
  buttons[2].iId = kTaskbarBtnNext;
  buttons[2].hIcon = icon_next_;
  wcscpy_s(buttons[2].szTip, L"下一集");
  buttons[2].dwFlags = !taskbar_visible_
                           ? THBF_HIDDEN
                           : (taskbar_has_next_ ? THBF_ENABLED : THBF_DISABLED);

  if (!added) {
    if (SUCCEEDED(taskbar_list_->ThumbBarAddButtons(hwnd, 3, buttons))) {
      added = true;
    }
  } else {
    taskbar_list_->ThumbBarUpdateButtons(hwnd, 3, buttons);
  }
}

bool FlutterWindow::SetTaskbarPlaybackState(bool visible, bool playing,
                                            bool has_previous,
                                            bool has_next) {
  taskbar_visible_ = visible;
  taskbar_playing_ = playing;
  taskbar_has_previous_ = has_previous;
  taskbar_has_next_ = has_next;
  UpdateTaskbarThumbButtons();
  return true;
}

bool FlutterWindow::HandleTaskbarCommand(WPARAM wparam) {
  if (HIWORD(wparam) != THBN_CLICKED) return false;
  switch (LOWORD(wparam)) {
    case kTaskbarBtnPrevious:
      NotifySystemMediaCommand("previous");
      return true;
    case kTaskbarBtnPlayPause:
      NotifySystemMediaCommand("playPause");
      return true;
    case kTaskbarBtnNext:
      NotifySystemMediaCommand("next");
      return true;
    default:
      return false;
  }
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  HWND flutter_view = flutter_controller_->view()->GetNativeWindow();
  if (!SetWindowSubclass(flutter_view, FlutterViewSubclassProc,
                         kFlutterViewSubclassId, 0)) {
    return false;
  }
  window_control_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "cove_player/window_control",
          &flutter::StandardMethodCodec::GetInstance());
  window_control_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "setFullscreen") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          if (enabled == nullptr) {
            result->Error("invalid_arguments",
                          "setFullscreen requires a boolean");
            return;
          }
          result->Success(flutter::EncodableValue(SetFullscreen(*enabled)));
          return;
        }
        if (call.method_name() == "startDrag") {
          result->Success(flutter::EncodableValue(StartWindowDrag()));
          return;
        }
        if (call.method_name() == "minimize") {
          result->Success(flutter::EncodableValue(MinimizeWindow()));
          return;
        }
        if (call.method_name() == "toggleMaximize") {
          result->Success(flutter::EncodableValue(ToggleMaximizeWindow()));
          return;
        }
        if (call.method_name() == "close") {
          result->Success(flutter::EncodableValue(CloseWindow()));
          return;
        }
        if (call.method_name() == "setPlayerWindowMode") {
          const auto* mode = std::get_if<std::string>(call.arguments());
          if (mode == nullptr) {
            result->Error("invalid_arguments",
                          "setPlayerWindowMode requires a string");
            return;
          }
          result->Success(
              flutter::EncodableValue(SetPlayerWindowMode(*mode)));
          return;
        }
        if (call.method_name() == "setPlayerWindowAlwaysOnTop") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          if (enabled == nullptr) {
            result->Error(
                "invalid_arguments",
                "setPlayerWindowAlwaysOnTop requires a boolean");
            return;
          }
          result->Success(flutter::EncodableValue(
              SetPlayerWindowAlwaysOnTop(*enabled)));
          return;
        }
        if (call.method_name() == "setSystemMediaCommandEnabled") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          if (enabled == nullptr) {
            result->Error("invalid_arguments",
                          "setSystemMediaCommandEnabled requires a boolean");
            return;
          }
          system_media_command_enabled_ = *enabled;
          result->Success();
          return;
        }
        if (call.method_name() == "setDimSecondaryDisplays") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          if (enabled == nullptr) {
            result->Error("invalid_arguments",
                          "setDimSecondaryDisplays requires a boolean");
            return;
          }
          result->Success(
              flutter::EncodableValue(SetDimSecondaryDisplays(*enabled)));
          return;
        }
        if (call.method_name() == "setTaskbarPlaybackState") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (args == nullptr) {
            result->Error("invalid_arguments",
                          "setTaskbarPlaybackState requires a map");
            return;
          }
          auto read_bool = [args](const char* key) {
            const auto it = args->find(flutter::EncodableValue(key));
            if (it == args->end()) return false;
            const auto* val = std::get_if<bool>(&it->second);
            return val != nullptr && *val;
          };
          result->Success(flutter::EncodableValue(SetTaskbarPlaybackState(
              read_bool("visible"), read_bool("playing"),
              read_bool("hasPrevious"), read_bool("hasNext"))));
          return;
        }
        if (call.method_name() == "takePendingOpenRequests") {
          flutter::EncodableList values;
          if (open_request_broker_ != nullptr) {
            for (const auto& request :
                 open_request_broker_->TakePendingRequests()) {
              values.emplace_back(request);
            }
          }
          result->Success(flutter::EncodableValue(values));
          return;
        }
        if (call.method_name() == "getOpenMediaAssociationStatus") {
          const auto status = open_request_broker_ == nullptr
                                  ? WindowsFileAssociationStatus{}
                                  : open_request_broker_->GetAssociationStatus();
          flutter::EncodableMap values;
          values[flutter::EncodableValue("fileTypesRegistered")] =
              flutter::EncodableValue(status.file_types_registered);
          values[flutter::EncodableValue("protocolRegistered")] =
              flutter::EncodableValue(status.protocol_registered);
          result->Success(flutter::EncodableValue(values));
          return;
        }
        if (call.method_name() == "registerOpenMediaAssociations") {
          result->Success(flutter::EncodableValue(
              open_request_broker_ != nullptr &&
              open_request_broker_->RegisterAssociations()));
          return;
        }
        if (call.method_name() == "unregisterOpenMediaAssociations") {
          result->Success(flutter::EncodableValue(
              open_request_broker_ != nullptr &&
              open_request_broker_->UnregisterAssociations()));
          return;
        }
        result->NotImplemented();
      });
  player_device_status_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "cove_player/player_device_status",
          &flutter::StandardMethodCodec::GetInstance());
  player_device_status_channel_->SetMethodCallHandler(
      [](const auto& call, auto result) {
        if (call.method_name() == "read") {
          result->Success(ReadWindowsPlayerDeviceStatus());
          return;
        }
        result->NotImplemented();
      });
  crash_diagnostics_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "cove_player/crash_diagnostics",
          &flutter::StandardMethodCodec::GetInstance());
  crash_diagnostics_channel_->SetMethodCallHandler(
      [](const auto& call, auto result) {
        if (call.method_name() == "previousAbnormalExit") {
          std::string timestamp;
          std::string reason;
          if (!ReadWindowsPreviousAbnormalExit(&timestamp, &reason)) {
            result->Success();
            return;
          }
          char* end = nullptr;
          const auto timestamp_ms = std::strtoll(timestamp.c_str(), &end, 10);
          if (end != nullptr && end != timestamp.c_str() && *end == '\0') {
            flutter::EncodableMap values;
            values[flutter::EncodableValue("timestampMs")] =
                flutter::EncodableValue(timestamp_ms);
            values[flutter::EncodableValue("reason")] =
                flutter::EncodableValue(reason);
            result->Success(flutter::EncodableValue(values));
          } else {
            result->Success();
          }
          return;
        }
        result->NotImplemented();
      });
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_view);
  NotifyWindowStateChanged(GetHandle());
  taskbar_button_created_message_ = RegisterWindowMessageW(L"TaskbarButtonCreated");

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  ClearSecondaryMonitorBlackout();
  ReleaseTaskbarResources();
  if (player_window_mode_ != PlayerWindowMode::kMain && flutter_controller_ &&
      flutter_controller_->view() && GetHandle() != nullptr) {
    SetChildContent(flutter_controller_->view()->GetNativeWindow());
  }
  window_control_channel_.reset();
  player_device_status_channel_.reset();
  crash_diagnostics_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }
  player_host_.reset();

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kCoveOpenRequestMessage) {
    HWND active = ActiveWindow();
    if (active != nullptr) {
      if (IsIconic(active)) ShowWindow(active, SW_RESTORE);
      ShowWindow(active, SW_SHOW);
      SetForegroundWindow(active);
    }
    NotifyOpenMediaRequestsChanged();
    return 0;
  }
  if (message == WM_KEYDOWN || message == WM_SYSKEYDOWN) {
    if (wparam == VK_F11) {
      SetFullscreen(!fullscreen_);
      return 0;
    }
    if (wparam == VK_ESCAPE && fullscreen_) {
      SetFullscreen(false);
      return 0;
    }
  }

  // Windows sends WM_CONTEXTMENU with -1 coordinates for the keyboard Menu
  // key. Forward only that form to the focused Flutter context-menu target;
  // pointer right-clicks keep their normal Flutter gesture path.
  if (message == WM_CONTEXTMENU && lparam == static_cast<LPARAM>(-1)) {
    NotifyContextMenuRequested();
    return 0;
  }

  // The Flutter view fills the custom frame, so keep resize hit testing and
  // the resulting non-client drag in the native window message path.
  if (message == WM_NCHITTEST) {
    const LRESULT hit_test =
        Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    if (IsResizeHitTest(hit_test)) return hit_test;
  }
  if (message == WM_SETCURSOR &&
      IsResizeHitTest(static_cast<LRESULT>(
          static_cast<short>(LOWORD(lparam))))) {
    return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }
  if (message == WM_NCLBUTTONDOWN &&
      IsResizeHitTest(static_cast<LRESULT>(wparam))) {
    return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }

  if (message == WM_SIZE) {
    NotifyWindowStateChanged(hwnd);
    if (fullscreen_ && dim_secondary_displays_) {
      UpdateSecondaryMonitorBlackout();
    }
  }

  if (system_media_command_enabled_ && message == WM_APPCOMMAND) {
    const auto command = GET_APPCOMMAND_LPARAM(lparam);
    const char* media_command = nullptr;
    switch (command) {
      case APPCOMMAND_MEDIA_PLAY_PAUSE:
        media_command = "playPause";
        break;
      case APPCOMMAND_MEDIA_PLAY:
        media_command = "play";
        break;
      case APPCOMMAND_MEDIA_PAUSE:
        media_command = "pause";
        break;
      case APPCOMMAND_MEDIA_REWIND:
        media_command = "rewind";
        break;
      case APPCOMMAND_MEDIA_FAST_FORWARD:
        media_command = "fastForward";
        break;
      case APPCOMMAND_MEDIA_PREVIOUSTRACK:
        media_command = "previous";
        break;
      case APPCOMMAND_MEDIA_NEXTTRACK:
        media_command = "next";
        break;
      case APPCOMMAND_MEDIA_STOP:
        media_command = "stop";
        break;
    }
    if (media_command != nullptr) {
      NotifySystemMediaCommand(media_command);
      return 0;
    }
  }

  if (message == WM_CLOSE || (message == WM_ENDSESSION && wparam != FALSE)) {
    SetFullscreen(false);
    SaveWindowPlacement(hwnd);
  }

  if (taskbar_button_created_message_ != 0 &&
      message == taskbar_button_created_message_) {
    main_taskbar_buttons_added_ = false;
    UpdateTaskbarThumbButtons();
    return 0;
  }
  if (message == WM_COMMAND && HandleTaskbarCommand(wparam)) {
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
