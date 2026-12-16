#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>

#include <vector>

#include "win32_window.h"

struct ITaskbarList3;

class PlayerHostWindow;
class WindowsOpenRequestBroker;

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project,
                         WindowsOpenRequestBroker* open_request_broker);
  virtual ~FlutterWindow();

  void RestorePlacement();
  bool SetFullscreen(bool enabled);
  bool StartWindowDrag();
  bool MinimizeWindow();
  bool ToggleMaximizeWindow();
  bool CloseWindow();
  bool SetPlayerWindowMode(const std::string& mode);
  bool SetPlayerWindowAlwaysOnTop(bool enabled);
  bool SetDimSecondaryDisplays(bool enabled);
  bool SetTaskbarPlaybackState(bool visible, bool playing, bool has_previous,
                               bool has_next);
  bool IsFullscreen() const { return fullscreen_; }

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

  private:
  void NotifyFullscreenChanged();
  void NotifyWindowStateChanged(HWND window);
  void NotifyContextMenuRequested();
  void NotifySystemMediaCommand(const char* command);
  void NotifyPlayerWindowModeChanged();
  void NotifyPlayerWindowCloseRequested();
  void NotifyOpenMediaRequestsChanged();
  bool HandlePlayerHostMessage(HWND window, UINT message, WPARAM wparam,
                               LPARAM lparam, LRESULT* result);
  void ReturnPlayerViewToMain(bool close_requested);
  void UpdateSecondaryMonitorBlackout();
  void ClearSecondaryMonitorBlackout();
  void UpdateTaskbarThumbButtons();
  void EnsureTaskbarIcons();
  void ReleaseTaskbarResources();
  bool HandleTaskbarCommand(WPARAM wparam);
  HWND ActiveWindow();

  friend class PlayerHostWindow;

  // The project to run.
  flutter::DartProject project_;
  WindowsOpenRequestBroker* open_request_broker_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_control_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      player_device_status_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      crash_diagnostics_channel_;
  bool fullscreen_ = false;
  bool system_media_command_enabled_ = false;
  enum class PlayerWindowMode { kMain, kDetached, kPictureInPicture };
  PlayerWindowMode player_window_mode_ = PlayerWindowMode::kMain;
  bool player_window_always_on_top_ = false;
  bool has_detached_placement_ = false;
  WINDOWPLACEMENT detached_placement_{sizeof(WINDOWPLACEMENT)};
  std::unique_ptr<PlayerHostWindow> player_host_;
  bool dim_secondary_displays_ = false;
  std::vector<HWND> blackout_windows_;
  ITaskbarList3* taskbar_list_ = nullptr;
  UINT taskbar_button_created_message_ = 0;
  bool main_taskbar_buttons_added_ = false;
  bool host_taskbar_buttons_added_ = false;
  bool taskbar_visible_ = false;
  bool taskbar_playing_ = false;
  bool taskbar_has_previous_ = false;
  bool taskbar_has_next_ = false;
  HICON icon_prev_ = nullptr;
  HICON icon_play_ = nullptr;
  HICON icon_pause_ = nullptr;
  HICON icon_next_ = nullptr;
  LONG_PTR windowed_style_ = 0;
  WINDOWPLACEMENT windowed_placement_{sizeof(WINDOWPLACEMENT)};
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
