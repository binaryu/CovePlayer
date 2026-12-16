#ifndef RUNNER_WINDOWS_OPEN_REQUEST_H_
#define RUNNER_WINDOWS_OPEN_REQUEST_H_

#include <windows.h>

#include <atomic>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

constexpr UINT kCoveOpenRequestMessage = WM_APP + 0x41;

enum class WindowsInstanceLaunchResult { kPrimary, kRelayed, kError };

struct WindowsFileAssociationStatus {
  bool file_types_registered = false;
  bool protocol_registered = false;
};

class WindowsOpenRequestBroker {
 public:
  WindowsOpenRequestBroker();
  ~WindowsOpenRequestBroker();

  WindowsOpenRequestBroker(const WindowsOpenRequestBroker&) = delete;
  WindowsOpenRequestBroker& operator=(const WindowsOpenRequestBroker&) = delete;

  WindowsInstanceLaunchResult Initialize(
      const std::vector<std::string>& command_line_arguments);
  void StartServer(HWND window);
  std::vector<std::string> TakePendingRequests();

  WindowsFileAssociationStatus GetAssociationStatus() const;
  bool RegisterAssociations() const;
  bool UnregisterAssociations() const;

 private:
  bool RelayToPrimary(const std::string& request) const;
  void RunServer();
  bool HandleClient(HANDLE pipe);

  HANDLE instance_mutex_ = nullptr;
  std::wstring pipe_name_;
  std::wstring user_sid_;
  HWND window_ = nullptr;
  std::atomic<bool> stopping_{false};
  std::thread server_thread_;
  std::mutex requests_mutex_;
  std::vector<std::string> pending_requests_;
};

#endif  // RUNNER_WINDOWS_OPEN_REQUEST_H_
