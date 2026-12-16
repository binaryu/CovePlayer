#ifndef RUNNER_WINDOW_STATE_H_
#define RUNNER_WINDOW_STATE_H_

#include <windows.h>

// Restores a previously saved placement when it is still usable on an active
// display. Invalid or off-screen values leave the caller's default unchanged.
void RestoreWindowPlacement(HWND window);

// Applies a placement, moving it onto the nearest active work area when the
// original monitor is no longer available (for example after unplugging a
// display while the player is fullscreen).
bool ApplyWindowPlacement(HWND window, WINDOWPLACEMENT placement,
                          LONG minimum_logical_width,
                          LONG minimum_logical_height);

// Persists the normal window bounds and maximized state for the next launch.
void SaveWindowPlacement(HWND window);

#endif  // RUNNER_WINDOW_STATE_H_
