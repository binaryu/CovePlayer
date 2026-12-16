#include "windows_open_request.h"

#include <sddl.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>

#include <algorithm>
#include <cctype>
#include <cstdint>
#include <cstring>
#include <optional>
#include <string_view>
#include <vector>

namespace {

constexpr uint32_t kPacketMagic = 0x43564f50;
constexpr uint32_t kAckMagic = 0x4341434b;
constexpr size_t kMaximumRequestBytes = 32 * 1024;
constexpr wchar_t kPlayableExtensionsCsv[] =
    L"avi;flv;m4v;mkv;mov;mp4;mpeg;mpg;ts;webm;wmv;"
    L"aac;alac;flac;m4a;mp3;ogg;opus;wav;wma";
constexpr wchar_t kMediaProgId[] = L"CovePlayer.Media";
constexpr wchar_t kCapabilitiesPath[] = L"Software\\CovePlayer\\Capabilities";

struct PacketHeader {
  uint32_t magic;
  uint32_t payload_bytes;
};

std::wstring Utf16FromUtf8(const std::string& value) {
  if (value.empty()) return std::wstring();
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                       value.data(),
                                       static_cast<int>(value.size()), nullptr,
                                       0);
  if (size <= 0) return std::wstring();
  std::wstring result(size, L'\0');
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                          static_cast<int>(value.size()), result.data(), size) !=
      size) {
    return std::wstring();
  }
  return result;
}

std::string Utf8FromUtf16Value(const std::wstring& value) {
  if (value.empty()) return std::string();
  const int size = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS,
                                       value.data(),
                                       static_cast<int>(value.size()), nullptr,
                                       0, nullptr, nullptr);
  if (size <= 0) return std::string();
  std::string result(size, '\0');
  if (WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value.data(),
                          static_cast<int>(value.size()), result.data(), size,
                          nullptr, nullptr) != size) {
    return std::string();
  }
  return result;
}

std::wstring Lowercase(std::wstring value) {
  std::transform(value.begin(), value.end(), value.begin(),
                 [](wchar_t character) {
                   return static_cast<wchar_t>(towlower(character));
                 });
  return value;
}

bool StartsWithInsensitive(const std::wstring& value,
                           const std::wstring& prefix) {
  if (value.size() < prefix.size()) return false;
  return Lowercase(value.substr(0, prefix.size())) == Lowercase(prefix);
}

bool IsDriveAbsolutePath(const std::wstring& value) {
  return value.size() >= 3 &&
         ((value[0] >= L'a' && value[0] <= L'z') ||
          (value[0] >= L'A' && value[0] <= L'Z')) &&
         value[1] == L':' && (value[2] == L'\\' || value[2] == L'/');
}

std::optional<std::wstring> DecodeUrlComponent(const std::wstring& value) {
  if (value.empty() || value.size() > UNICODE_STRING_MAX_CHARS) {
    return std::nullopt;
  }
  std::vector<wchar_t> buffer(value.begin(), value.end());
  buffer.push_back(L'\0');
  DWORD length = static_cast<DWORD>(value.size());
  if (FAILED(UrlUnescapeW(buffer.data(), nullptr, &length,
                          URL_UNESCAPE_INPLACE))) {
    return std::nullopt;
  }
  return std::wstring(buffer.data(), length);
}

std::optional<std::wstring> PathFromFileUrl(const std::wstring& value) {
  if (!StartsWithInsensitive(value, L"file:") ||
      value.find_first_of(L"?#") != std::wstring::npos) {
    return std::nullopt;
  }
  std::vector<wchar_t> path(UNICODE_STRING_MAX_CHARS + 1, L'\0');
  DWORD length = static_cast<DWORD>(path.size());
  if (FAILED(PathCreateFromUrlW(value.c_str(), path.data(), &length, 0))) {
    return std::nullopt;
  }
  std::wstring result(path.data());
  if (!IsDriveAbsolutePath(result) || PathIsUNCW(result.c_str())) {
    return std::nullopt;
  }
  return result;
}

std::optional<std::wstring> PathFromRequest(const std::wstring& request) {
  if (request.empty() || request.size() > UNICODE_STRING_MAX_CHARS ||
      request.find(L'\0') != std::wstring::npos) {
    return std::nullopt;
  }
  if (IsDriveAbsolutePath(request)) return request;
  if (StartsWithInsensitive(request, L"file:")) {
    return PathFromFileUrl(request);
  }

  const std::wstring lower = Lowercase(request);
  const std::wstring prefix = L"coveplayer://open?file=";
  const std::wstring slash_prefix = L"coveplayer://open/?file=";
  size_t value_offset = std::wstring::npos;
  if (lower.rfind(prefix, 0) == 0) {
    value_offset = prefix.size();
  } else if (lower.rfind(slash_prefix, 0) == 0) {
    value_offset = slash_prefix.size();
  }
  if (value_offset == std::wstring::npos) return std::nullopt;
  const std::wstring encoded = request.substr(value_offset);
  if (encoded.find_first_of(L"&#") != std::wstring::npos) {
    return std::nullopt;
  }
  const auto nested = DecodeUrlComponent(encoded);
  return nested ? PathFromFileUrl(*nested) : std::nullopt;
}

std::vector<std::wstring> PlayableExtensions() {
  std::vector<std::wstring> result;
  const std::wstring csv(kPlayableExtensionsCsv);
  size_t start = 0;
  while (start < csv.size()) {
    const size_t end = csv.find(L';', start);
    result.push_back(csv.substr(start, end - start));
    if (end == std::wstring::npos) break;
    start = end + 1;
  }
  return result;
}

bool HasPlayableExtension(const std::wstring& path) {
  const size_t separator = path.find_last_of(L"\\/");
  const size_t dot = path.find_last_of(L'.');
  if (dot == std::wstring::npos ||
      (separator != std::wstring::npos && dot < separator) ||
      dot + 1 >= path.size()) {
    return false;
  }
  const std::wstring extension = Lowercase(path.substr(dot + 1));
  const std::wstring csv = L";" + std::wstring(kPlayableExtensionsCsv) + L";";
  return csv.find(L";" + extension + L";") != std::wstring::npos;
}

bool IsExistingRegularFile(const std::wstring& path) {
  HANDLE file = CreateFileW(path.c_str(), FILE_READ_ATTRIBUTES,
                            FILE_SHARE_READ | FILE_SHARE_WRITE |
                                FILE_SHARE_DELETE,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                            nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  BY_HANDLE_FILE_INFORMATION information{};
  const bool valid = GetFileType(file) == FILE_TYPE_DISK &&
                     GetFileInformationByHandle(file, &information) != FALSE &&
                     (information.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ==
                         0;
  CloseHandle(file);
  return valid;
}

bool IsValidOpenRequest(const std::string& request) {
  if (request.empty() || request.size() > kMaximumRequestBytes ||
      request.find('\0') != std::string::npos) {
    return false;
  }
  const std::wstring wide = Utf16FromUtf8(request);
  if (wide.empty()) return false;
  const auto path = PathFromRequest(wide);
  return path && HasPlayableExtension(*path) && IsExistingRegularFile(*path);
}

std::string FirstValidRequest(const std::vector<std::string>& arguments) {
  for (const auto& argument : arguments) {
    if (IsValidOpenRequest(argument)) return argument;
  }
  return std::string();
}

bool CurrentUserSid(std::wstring* result) {
  if (result == nullptr) return false;
  HANDLE token = nullptr;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return false;
  DWORD size = 0;
  GetTokenInformation(token, TokenUser, nullptr, 0, &size);
  std::vector<uint8_t> buffer(size);
  const bool queried = size > 0 &&
                       GetTokenInformation(token, TokenUser, buffer.data(), size,
                                           &size) != FALSE;
  CloseHandle(token);
  if (!queried) return false;
  const auto* user = reinterpret_cast<const TOKEN_USER*>(buffer.data());
  wchar_t* sid = nullptr;
  if (!ConvertSidToStringSidW(user->User.Sid, &sid)) return false;
  *result = sid;
  LocalFree(sid);
  return !result->empty();
}

bool CreateCurrentUserSecurity(const std::wstring& sid,
                               SECURITY_ATTRIBUTES* attributes,
                               PSECURITY_DESCRIPTOR* descriptor) {
  if (attributes == nullptr || descriptor == nullptr || sid.empty()) {
    return false;
  }
  const std::wstring sddl =
      L"D:P(A;;GA;;;SY)(A;;GA;;;" + sid + L")";
  if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
          sddl.c_str(), SDDL_REVISION_1, descriptor, nullptr)) {
    return false;
  }
  attributes->nLength = sizeof(SECURITY_ATTRIBUTES);
  attributes->lpSecurityDescriptor = *descriptor;
  attributes->bInheritHandle = FALSE;
  return true;
}

std::wstring ModulePath() {
  std::vector<wchar_t> buffer(UNICODE_STRING_MAX_CHARS + 1, L'\0');
  const DWORD length = GetModuleFileNameW(
      nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
  if (length == 0 || length >= buffer.size()) return std::wstring();
  return std::wstring(buffer.data(), length);
}

bool SetRegistryString(const std::wstring& path, const wchar_t* name,
                       const std::wstring& value) {
  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, path.c_str(), 0, nullptr,
                      REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key,
                      nullptr) != ERROR_SUCCESS) {
    return false;
  }
  const LSTATUS status = RegSetValueExW(
      key, name, 0, REG_SZ, reinterpret_cast<const BYTE*>(value.c_str()),
      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
  RegCloseKey(key);
  return status == ERROR_SUCCESS;
}

bool SetRegistryMarker(const std::wstring& path, const std::wstring& name) {
  HKEY key = nullptr;
  if (RegCreateKeyExW(HKEY_CURRENT_USER, path.c_str(), 0, nullptr,
                      REG_OPTION_NON_VOLATILE, KEY_SET_VALUE, nullptr, &key,
                      nullptr) != ERROR_SUCCESS) {
    return false;
  }
  const LSTATUS status =
      RegSetValueExW(key, name.c_str(), 0, REG_NONE, nullptr, 0);
  RegCloseKey(key);
  return status == ERROR_SUCCESS;
}

bool ReadRegistryString(const std::wstring& path, const wchar_t* name,
                        std::wstring* value) {
  if (value == nullptr) return false;
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, path.c_str(), 0, KEY_QUERY_VALUE, &key) !=
      ERROR_SUCCESS) {
    return false;
  }
  DWORD type = 0;
  DWORD bytes = 0;
  LSTATUS status = RegQueryValueExW(key, name, nullptr, &type, nullptr, &bytes);
  if (status != ERROR_SUCCESS || type != REG_SZ || bytes < sizeof(wchar_t)) {
    RegCloseKey(key);
    return false;
  }
  std::vector<wchar_t> buffer(bytes / sizeof(wchar_t), L'\0');
  status = RegQueryValueExW(key, name, nullptr, &type,
                            reinterpret_cast<BYTE*>(buffer.data()), &bytes);
  RegCloseKey(key);
  if (status != ERROR_SUCCESS) return false;
  *value = buffer.data();
  return true;
}

bool RegistryValueExists(const std::wstring& path, const std::wstring& name) {
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, path.c_str(), 0, KEY_QUERY_VALUE, &key) !=
      ERROR_SUCCESS) {
    return false;
  }
  const LSTATUS status =
      RegQueryValueExW(key, name.c_str(), nullptr, nullptr, nullptr, nullptr);
  RegCloseKey(key);
  return status == ERROR_SUCCESS;
}

bool DeleteRegistryValue(const std::wstring& path, const std::wstring& name) {
  HKEY key = nullptr;
  const LSTATUS opened = RegOpenKeyExW(HKEY_CURRENT_USER, path.c_str(), 0,
                                       KEY_SET_VALUE, &key);
  if (opened == ERROR_FILE_NOT_FOUND) return true;
  if (opened != ERROR_SUCCESS) return false;
  const LSTATUS status = RegDeleteValueW(key, name.c_str());
  RegCloseKey(key);
  return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
}

bool DeleteRegistryTree(const std::wstring& path) {
  const LSTATUS status = RegDeleteTreeW(HKEY_CURRENT_USER, path.c_str());
  return status == ERROR_SUCCESS || status == ERROR_FILE_NOT_FOUND;
}

void NotifyAssociationChanged() {
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);
}

}  // namespace

WindowsOpenRequestBroker::WindowsOpenRequestBroker() = default;

WindowsOpenRequestBroker::~WindowsOpenRequestBroker() {
  stopping_ = true;
  if (server_thread_.joinable()) {
    // Cancel a blocking ConnectNamedPipe or ReadFile before joining. A wake-up
    // client alone can miss the short interval between pipe instances.
    CancelSynchronousIo(server_thread_.native_handle());
    if (!pipe_name_.empty()) {
      HANDLE pipe = CreateFileW(pipe_name_.c_str(), GENERIC_READ | GENERIC_WRITE,
                                0, nullptr, OPEN_EXISTING, 0, nullptr);
      if (pipe != INVALID_HANDLE_VALUE) CloseHandle(pipe);
    }
    server_thread_.join();
  }
  if (instance_mutex_ != nullptr) {
    ReleaseMutex(instance_mutex_);
    CloseHandle(instance_mutex_);
  }
}

WindowsInstanceLaunchResult WindowsOpenRequestBroker::Initialize(
    const std::vector<std::string>& command_line_arguments) {
  if (!CurrentUserSid(&user_sid_)) return WindowsInstanceLaunchResult::kError;
  DWORD session_id = 0;
  if (!ProcessIdToSessionId(GetCurrentProcessId(), &session_id)) {
    return WindowsInstanceLaunchResult::kError;
  }
  const std::wstring suffix =
      std::to_wstring(session_id) + L"_" + user_sid_;
  pipe_name_ = L"\\\\.\\pipe\\CovePlayer_" + suffix;

  SECURITY_ATTRIBUTES attributes{};
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (!CreateCurrentUserSecurity(user_sid_, &attributes, &descriptor)) {
    return WindowsInstanceLaunchResult::kError;
  }
  const std::wstring mutex_name = L"Local\\CovePlayer_" + suffix;
  instance_mutex_ = CreateMutexW(&attributes, TRUE, mutex_name.c_str());
  const DWORD mutex_error = GetLastError();
  LocalFree(descriptor);
  if (instance_mutex_ == nullptr) return WindowsInstanceLaunchResult::kError;
  if (mutex_error == ERROR_ALREADY_EXISTS) {
    CloseHandle(instance_mutex_);
    instance_mutex_ = nullptr;
    return RelayToPrimary(FirstValidRequest(command_line_arguments))
               ? WindowsInstanceLaunchResult::kRelayed
               : WindowsInstanceLaunchResult::kError;
  }

  const std::string initial = FirstValidRequest(command_line_arguments);
  if (!initial.empty()) pending_requests_.push_back(initial);
  return WindowsInstanceLaunchResult::kPrimary;
}

void WindowsOpenRequestBroker::StartServer(HWND window) {
  if (window == nullptr || server_thread_.joinable()) return;
  window_ = window;
  server_thread_ = std::thread(&WindowsOpenRequestBroker::RunServer, this);
}

std::vector<std::string> WindowsOpenRequestBroker::TakePendingRequests() {
  std::lock_guard<std::mutex> lock(requests_mutex_);
  std::vector<std::string> result;
  result.swap(pending_requests_);
  return result;
}

bool WindowsOpenRequestBroker::RelayToPrimary(
    const std::string& request) const {
  if (request.size() > kMaximumRequestBytes) return false;
  HANDLE pipe = INVALID_HANDLE_VALUE;
  for (int attempt = 0; attempt < 40; ++attempt) {
    pipe = CreateFileW(pipe_name_.c_str(), GENERIC_READ | GENERIC_WRITE, 0,
                       nullptr, OPEN_EXISTING, 0, nullptr);
    if (pipe != INVALID_HANDLE_VALUE) break;
    if (GetLastError() != ERROR_PIPE_BUSY &&
        GetLastError() != ERROR_FILE_NOT_FOUND) {
      return false;
    }
    WaitNamedPipeW(pipe_name_.c_str(), 100);
  }
  if (pipe == INVALID_HANDLE_VALUE) return false;

  PacketHeader header{kPacketMagic, static_cast<uint32_t>(request.size())};
  std::vector<uint8_t> packet(sizeof(header) + request.size());
  std::memcpy(packet.data(), &header, sizeof(header));
  if (!request.empty()) {
    std::memcpy(packet.data() + sizeof(header), request.data(), request.size());
  }
  DWORD written = 0;
  const bool sent = WriteFile(pipe, packet.data(),
                              static_cast<DWORD>(packet.size()), &written,
                              nullptr) != FALSE &&
                    written == packet.size();
  uint32_t response = 0;
  DWORD read = 0;
  const bool acknowledged =
      sent && ReadFile(pipe, &response, sizeof(response), &read, nullptr) !=
                  FALSE &&
      read == sizeof(response) && response == kAckMagic;
  CloseHandle(pipe);
  return acknowledged;
}

void WindowsOpenRequestBroker::RunServer() {
  while (!stopping_) {
    SECURITY_ATTRIBUTES attributes{};
    PSECURITY_DESCRIPTOR descriptor = nullptr;
    if (!CreateCurrentUserSecurity(user_sid_, &attributes, &descriptor)) return;
    HANDLE pipe = CreateNamedPipeW(
        pipe_name_.c_str(), PIPE_ACCESS_DUPLEX,
        PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE | PIPE_WAIT |
            PIPE_REJECT_REMOTE_CLIENTS,
        1, sizeof(uint32_t),
        static_cast<DWORD>(sizeof(PacketHeader) + kMaximumRequestBytes), 0,
        &attributes);
    LocalFree(descriptor);
    if (pipe == INVALID_HANDLE_VALUE) return;
    if (stopping_) {
      CloseHandle(pipe);
      break;
    }
    const bool connected = ConnectNamedPipe(pipe, nullptr) != FALSE ||
                           GetLastError() == ERROR_PIPE_CONNECTED;
    if (connected && !stopping_) HandleClient(pipe);
    DisconnectNamedPipe(pipe);
    CloseHandle(pipe);
  }
}

bool WindowsOpenRequestBroker::HandleClient(HANDLE pipe) {
  std::vector<uint8_t> packet(sizeof(PacketHeader) + kMaximumRequestBytes);
  DWORD read = 0;
  if (!ReadFile(pipe, packet.data(), static_cast<DWORD>(packet.size()), &read,
                nullptr) ||
      read < sizeof(PacketHeader)) {
    return false;
  }
  PacketHeader header{};
  std::memcpy(&header, packet.data(), sizeof(header));
  if (header.magic != kPacketMagic ||
      header.payload_bytes > kMaximumRequestBytes ||
      read != sizeof(PacketHeader) + header.payload_bytes) {
    return false;
  }
  std::string request(
      reinterpret_cast<const char*>(packet.data() + sizeof(PacketHeader)),
      header.payload_bytes);
  if (!request.empty() && !IsValidOpenRequest(request)) return false;
  if (!request.empty()) {
    std::lock_guard<std::mutex> lock(requests_mutex_);
    pending_requests_.push_back(request);
  }
  if (window_ != nullptr) PostMessageW(window_, kCoveOpenRequestMessage, 0, 0);
  DWORD written = 0;
  const uint32_t response = kAckMagic;
  return WriteFile(pipe, &response, sizeof(response), &written, nullptr) !=
             FALSE &&
         written == sizeof(response);
}

WindowsFileAssociationStatus
WindowsOpenRequestBroker::GetAssociationStatus() const {
  const std::wstring executable = ModulePath();
  const std::wstring command = L"\"" + executable + L"\" \"%1\"";
  std::wstring value;
  WindowsFileAssociationStatus result;
  result.file_types_registered =
      !executable.empty() &&
      ReadRegistryString(L"Software\\Classes\\CovePlayer.Media\\shell\\open\\command",
                         nullptr, &value) &&
      value == command &&
      ReadRegistryString(L"Software\\RegisteredApplications", L"CovePlayer",
                         &value) &&
      value == kCapabilitiesPath;
  for (const auto& extension : PlayableExtensions()) {
    if (!result.file_types_registered) break;
    result.file_types_registered =
        RegistryValueExists(L"Software\\Classes\\." + extension +
                                L"\\OpenWithProgids",
                            kMediaProgId) &&
        ReadRegistryString(std::wstring(kCapabilitiesPath) +
                               L"\\FileAssociations",
                           (L"." + extension).c_str(), &value) &&
        value == kMediaProgId;
  }
  result.protocol_registered =
      !executable.empty() &&
      ReadRegistryString(L"Software\\Classes\\coveplayer\\shell\\open\\command",
                         nullptr, &value) &&
      value == command;
  return result;
}

bool WindowsOpenRequestBroker::RegisterAssociations() const {
  const std::wstring executable = ModulePath();
  if (executable.empty()) return false;
  const std::wstring command = L"\"" + executable + L"\" \"%1\"";
  bool success = true;
  success &= SetRegistryString(L"Software\\Classes\\CovePlayer.Media", nullptr,
                               L"CovePlayer media");
  success &= SetRegistryString(
      L"Software\\Classes\\CovePlayer.Media\\DefaultIcon", nullptr,
      L"\"" + executable + L"\",0");
  success &= SetRegistryString(
      L"Software\\Classes\\CovePlayer.Media\\shell\\open\\command", nullptr,
      command);
  success &= SetRegistryString(kCapabilitiesPath, L"ApplicationName",
                               L"CovePlayer");
  success &= SetRegistryString(kCapabilitiesPath, L"ApplicationDescription",
                               L"CovePlayer media player");
  for (const auto& extension : PlayableExtensions()) {
    success &= SetRegistryMarker(L"Software\\Classes\\." + extension +
                                     L"\\OpenWithProgids",
                                 kMediaProgId);
    success &= SetRegistryString(std::wstring(kCapabilitiesPath) +
                                     L"\\FileAssociations",
                                 (L"." + extension).c_str(), kMediaProgId);
  }
  success &= SetRegistryString(L"Software\\RegisteredApplications",
                               L"CovePlayer", kCapabilitiesPath);
  success &= SetRegistryString(L"Software\\Classes\\coveplayer", nullptr,
                               L"URL:CovePlayer Protocol");
  success &= SetRegistryString(L"Software\\Classes\\coveplayer",
                               L"URL Protocol", L"");
  success &= SetRegistryString(
      L"Software\\Classes\\coveplayer\\DefaultIcon", nullptr,
      L"\"" + executable + L"\",0");
  success &= SetRegistryString(
      L"Software\\Classes\\coveplayer\\shell\\open\\command", nullptr,
      command);
  NotifyAssociationChanged();
  return success;
}

bool WindowsOpenRequestBroker::UnregisterAssociations() const {
  bool success = true;
  success &= DeleteRegistryValue(L"Software\\RegisteredApplications",
                                 L"CovePlayer");
  for (const auto& extension : PlayableExtensions()) {
    success &= DeleteRegistryValue(L"Software\\Classes\\." + extension +
                                       L"\\OpenWithProgids",
                                   kMediaProgId);
  }
  success &= DeleteRegistryTree(L"Software\\CovePlayer\\Capabilities");
  success &= DeleteRegistryTree(L"Software\\Classes\\CovePlayer.Media");
  success &= DeleteRegistryTree(L"Software\\Classes\\coveplayer");
  NotifyAssociationChanged();
  return success;
}
