#include "utils.h"

#include <flutter_windows.h>
#include <dbghelp.h>
#include <io.h>
#include <shlobj.h>
#include <stdio.h>
#include <windows.h>

#include <atomic>
#include <chrono>
#include <iostream>
#include <string>

void CreateAndAttachConsole() {
  if (::AllocConsole()) {
    FILE *unused;
    if (freopen_s(&unused, "CONOUT$", "w", stdout)) {
      _dup2(_fileno(stdout), 1);
    }
    if (freopen_s(&unused, "CONOUT$", "w", stderr)) {
      _dup2(_fileno(stdout), 2);
    }
    std::ios::sync_with_stdio();
    FlutterDesktopResyncOutputStreams();
  }
}

std::vector<std::string> GetCommandLineArguments() {
  // Convert the UTF-16 command line arguments to UTF-8 for the Engine to use.
  int argc;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv == nullptr) {
    return std::vector<std::string>();
  }

  std::vector<std::string> command_line_arguments;

  // Skip the first argument as it's the binary name.
  for (int i = 1; i < argc; i++) {
    command_line_arguments.push_back(Utf8FromUtf16(argv[i]));
  }

  ::LocalFree(argv);

  return command_line_arguments;
}

std::string Utf8FromUtf16(const wchar_t* utf16_string) {
  if (utf16_string == nullptr) {
    return std::string();
  }
  // First, find the length of the string with a safe upper bound (CWE-126).
  // UNICODE_STRING_MAX_CHARS (32767) is the maximum length of a UNICODE_STRING.
  int input_length = static_cast<int>(wcsnlen(utf16_string, UNICODE_STRING_MAX_CHARS));
  // Now use that bounded length to determine the required buffer size.
  // When an explicit length is passed, WideCharToMultiByte does not include
  // the null terminator in its returned size.
  int target_length = ::WideCharToMultiByte(
      CP_UTF8, WC_ERR_INVALID_CHARS, utf16_string,
      input_length, nullptr, 0, nullptr, nullptr);
  std::string utf8_string;
  if (target_length == 0 || static_cast<size_t>(target_length) > utf8_string.max_size()) {
    return utf8_string;
  }
  utf8_string.resize(target_length);
  int converted_length = ::WideCharToMultiByte(
      CP_UTF8, WC_ERR_INVALID_CHARS, utf16_string,
      input_length, utf8_string.data(), target_length, nullptr, nullptr);
  if (converted_length == 0) {
    return std::string();
  }
  return utf8_string;
}

namespace {

std::wstring WindowsDiagnosticsDirectory() {
  PWSTR known_folder = nullptr;
  std::wstring base;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr,
                                     &known_folder)) &&
      known_folder != nullptr) {
    base.assign(known_folder);
    CoTaskMemFree(known_folder);
  } else {
    wchar_t temporary[MAX_PATH] = {};
    const DWORD length = GetTempPathW(MAX_PATH, temporary);
    if (length == 0 || length >= MAX_PATH) return {};
    base.assign(temporary, length);
  }

  if (base.empty() || base.back() != L'\\') base.push_back(L'\\');
  base.append(L"CovePlayer");
  CreateDirectoryW(base.c_str(), nullptr);
  base.append(L"\\diagnostics");
  CreateDirectoryW(base.c_str(), nullptr);
  return base;
}

bool WriteUtf8File(const std::wstring& path, const std::string& value) {
  HANDLE file = CreateFileW(path.c_str(), GENERIC_WRITE, FILE_SHARE_READ,
                            nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL,
                            nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  const BOOL ok = WriteFile(file, value.data(),
                            static_cast<DWORD>(value.size()), &written,
                            nullptr);
  CloseHandle(file);
  return ok == TRUE && written == static_cast<DWORD>(value.size());
}

bool ReadUtf8File(const std::wstring& path, std::string* value) {
  if (value == nullptr) return false;
  HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                            nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  char buffer[512] = {};
  DWORD read = 0;
  const BOOL ok = ReadFile(file, buffer, sizeof(buffer) - 1, &read, nullptr);
  CloseHandle(file);
  if (ok != TRUE || read == 0) return false;
  value->assign(buffer, read);
  return true;
}

std::string WindowsUnixTimestampMs() {
  const auto now = std::chrono::time_point_cast<std::chrono::milliseconds>(
      std::chrono::system_clock::now());
  return std::to_string(now.time_since_epoch().count());
}

std::atomic_flag crash_handler_running = ATOMIC_FLAG_INIT;

LONG WINAPI HandleWindowsUnhandledException(EXCEPTION_POINTERS* exception) {
  if (crash_handler_running.test_and_set()) return EXCEPTION_EXECUTE_HANDLER;

  const auto directory = WindowsDiagnosticsDirectory();
  if (!directory.empty()) {
    const auto timestamp = WindowsUnixTimestampMs();
    const auto marker = directory + L"\\previous_exit.txt";
    WriteUtf8File(marker, timestamp + "\nnativeCrash\n");

    const auto dump = directory + L"\\native-crash-" +
                      std::wstring(timestamp.begin(), timestamp.end()) +
                      L".dmp";
    HANDLE dump_file = CreateFileW(
        dump.c_str(), GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_ALWAYS,
        FILE_ATTRIBUTE_NORMAL, nullptr);
    if (dump_file != INVALID_HANDLE_VALUE) {
      MINIDUMP_EXCEPTION_INFORMATION info{};
      info.ThreadId = GetCurrentThreadId();
      info.ExceptionPointers = exception;
      info.ClientPointers = FALSE;
      MiniDumpWriteDump(GetCurrentProcess(), GetCurrentProcessId(), dump_file,
                        MiniDumpWithIndirectlyReferencedMemory, &info, nullptr,
                        nullptr);
      CloseHandle(dump_file);
    }
  }
  return EXCEPTION_EXECUTE_HANDLER;
}

}  // namespace

void InitializeWindowsCrashDiagnostics() {
  SetUnhandledExceptionFilter(HandleWindowsUnhandledException);
}

bool ReadWindowsPreviousAbnormalExit(std::string* timestamp_ms,
                                     std::string* reason) {
  std::string value;
  const auto directory = WindowsDiagnosticsDirectory();
  if (directory.empty() ||
      !ReadUtf8File(directory + L"\\previous_exit.txt", &value)) {
    return false;
  }
  const auto separator = value.find('\n');
  if (separator == std::string::npos || timestamp_ms == nullptr ||
      reason == nullptr) {
    return false;
  }
  *timestamp_ms = value.substr(0, separator);
  const auto reason_start = separator + 1;
  const auto reason_end = value.find('\n', reason_start);
  *reason = value.substr(reason_start, reason_end == std::string::npos
                                      ? std::string::npos
                                      : reason_end - reason_start);
  return !timestamp_ms->empty() && !reason->empty();
}
