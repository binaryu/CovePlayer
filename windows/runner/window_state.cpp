#include "window_state.h"

namespace {

constexpr wchar_t kWindowStateRegistryPath[] =
    L"Software\\CovePlayer\\WindowState";
constexpr wchar_t kWindowPlacementValueName[] = L"placement";
// WINDOWPLACEMENT stores physical pixels. Keep the persisted placement at or
// above the same logical minimum enforced by WM_GETMINMAXINFO, including when
// a window is restored on a 125% or 150% monitor.
constexpr LONG kMinimumLogicalWindowWidth = 960;
constexpr LONG kMinimumLogicalWindowHeight = 600;
constexpr LONG kMinimumVisibleWidth = 64;
constexpr LONG kMinimumVisibleHeight = 32;

UINT WindowDpi(HWND window) {
  if (window == nullptr) return 96;
  const UINT dpi = GetDpiForWindow(window);
  return dpi == 0 ? 96 : dpi;
}

LONG ScaleLogicalDimension(LONG logical, UINT dpi) {
  return MulDiv(logical, static_cast<int>(dpi), 96);
}

bool IsValidPlacement(HWND window, const WINDOWPLACEMENT& placement,
                      LONG minimum_logical_width,
                      LONG minimum_logical_height) {
  const RECT& bounds = placement.rcNormalPosition;
  const LONG width = bounds.right - bounds.left;
  const LONG height = bounds.bottom - bounds.top;
  const UINT dpi = WindowDpi(window);
  if (width < ScaleLogicalDimension(minimum_logical_width, dpi) ||
      height < ScaleLogicalDimension(minimum_logical_height, dpi)) {
    return false;
  }

  // Require a useful portion of the normal frame on an active work area. A
  // one-pixel overlap is not enough to recover a window from a disconnected
  // display or a changed multi-monitor layout.
  const HMONITOR monitor = MonitorFromRect(&bounds, MONITOR_DEFAULTTONULL);
  if (monitor == nullptr) return false;
  MONITORINFO monitor_info{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(monitor, &monitor_info)) return false;
  RECT visible{};
  if (!IntersectRect(&visible, &bounds, &monitor_info.rcWork)) return false;
  return visible.right - visible.left >= kMinimumVisibleWidth &&
         visible.bottom - visible.top >= kMinimumVisibleHeight;
}

void RehomePlacement(HWND window, WINDOWPLACEMENT* placement,
                     LONG minimum_logical_width,
                     LONG minimum_logical_height) {
  if (window == nullptr || placement == nullptr) return;

  const HMONITOR monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  if (monitor == nullptr) return;
  MONITORINFO monitor_info{sizeof(MONITORINFO)};
  if (!GetMonitorInfo(monitor, &monitor_info)) return;

  const RECT& work = monitor_info.rcWork;
  const LONG work_width = work.right - work.left;
  const LONG work_height = work.bottom - work.top;
  const UINT dpi = WindowDpi(window);
  const LONG minimum_physical_width =
      ScaleLogicalDimension(minimum_logical_width, dpi);
  const LONG minimum_physical_height =
      ScaleLogicalDimension(minimum_logical_height, dpi);
  const LONG minimum_width = work_width < minimum_physical_width
                                 ? work_width
                                 : minimum_physical_width;
  const LONG minimum_height = work_height < minimum_physical_height
                                  ? work_height
                                  : minimum_physical_height;
  LONG width = placement->rcNormalPosition.right -
               placement->rcNormalPosition.left;
  LONG height = placement->rcNormalPosition.bottom -
                placement->rcNormalPosition.top;
  if (width < minimum_width) width = minimum_width;
  if (width > work_width) width = work_width;
  if (height < minimum_height) height = minimum_height;
  if (height > work_height) height = work_height;

  placement->rcNormalPosition.left =
      work.left + (work_width - width) / 2;
  placement->rcNormalPosition.top =
      work.top + (work_height - height) / 2;
  placement->rcNormalPosition.right =
      placement->rcNormalPosition.left + width;
  placement->rcNormalPosition.bottom =
      placement->rcNormalPosition.top + height;
  placement->showCmd = placement->showCmd == SW_SHOWMAXIMIZED
                           ? SW_SHOWMAXIMIZED
                           : SW_SHOWNORMAL;
  placement->flags = 0;
}

}  // namespace

void RestoreWindowPlacement(HWND window) {
  if (window == nullptr) return;

  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  DWORD size = sizeof(placement);
  const LSTATUS read_result = RegGetValue(
      HKEY_CURRENT_USER, kWindowStateRegistryPath, kWindowPlacementValueName,
      RRF_RT_REG_BINARY, nullptr, &placement, &size);
  if (read_result != ERROR_SUCCESS || size != sizeof(placement)) {
    return;
  }

  placement.length = sizeof(placement);
  if (!IsValidPlacement(window, placement, kMinimumLogicalWindowWidth,
                        kMinimumLogicalWindowHeight)) {
    RehomePlacement(window, &placement, kMinimumLogicalWindowWidth,
                    kMinimumLogicalWindowHeight);
    if (!IsValidPlacement(window, placement, kMinimumLogicalWindowWidth,
                          kMinimumLogicalWindowHeight)) {
      return;
    }
  }
  SetWindowPlacement(window, &placement);
}

bool ApplyWindowPlacement(HWND window, WINDOWPLACEMENT placement,
                          LONG minimum_logical_width,
                          LONG minimum_logical_height) {
  if (window == nullptr) return false;
  placement.length = sizeof(placement);
  if (!IsValidPlacement(window, placement, minimum_logical_width,
                        minimum_logical_height)) {
    RehomePlacement(window, &placement, minimum_logical_width,
                    minimum_logical_height);
    if (!IsValidPlacement(window, placement, minimum_logical_width,
                          minimum_logical_height)) {
      return false;
    }
  }
  return SetWindowPlacement(window, &placement) != FALSE;
}

void SaveWindowPlacement(HWND window) {
  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  if (!GetWindowPlacement(window, &placement)) {
    return;
  }

  HKEY key = nullptr;
  const LSTATUS open_result = RegCreateKeyEx(
      HKEY_CURRENT_USER, kWindowStateRegistryPath, 0, nullptr,
      REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key, nullptr);
  if (open_result != ERROR_SUCCESS) {
    return;
  }
  RegSetValueEx(key, kWindowPlacementValueName, 0, REG_BINARY,
                reinterpret_cast<const BYTE*>(&placement), sizeof(placement));
  RegCloseKey(key);
}
