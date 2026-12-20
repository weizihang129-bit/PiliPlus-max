#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <cwctype>
#include <string>

#include "app_links/app_links_plugin_c_api.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr wchar_t kSingleInstanceMutexName[] =
    L"Local\\PiliPlusMax.SingleInstance";
constexpr wchar_t kActivateMessageName[] = L"PiliPlusMax.ActivateInstance";

std::wstring ProcessBaseNameLower(DWORD pid) {
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) {
    return std::wstring();
  }
  wchar_t buffer[MAX_PATH * 4];
  DWORD size = static_cast<DWORD>(sizeof(buffer) / sizeof(buffer[0]));
  std::wstring name;
  if (::QueryFullProcessImageNameW(process, 0, buffer, &size)) {
    std::wstring full(buffer, size);
    const size_t pos = full.find_last_of(L"\\/");
    name = pos == std::wstring::npos ? full : full.substr(pos + 1);
    for (auto& ch : name) {
      ch = static_cast<wchar_t>(::towlower(ch));
    }
  }
  ::CloseHandle(process);
  return name;
}

struct FindInstanceContext {
  DWORD self_pid = 0;
  std::wstring self_name;
  HWND same_name = nullptr;
  HWND any_piliplus = nullptr;
};

BOOL CALLBACK EnumInstanceWindows(HWND hwnd, LPARAM lparam) {
  auto* context = reinterpret_cast<FindInstanceContext*>(lparam);
  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0 || pid == context->self_pid) {
    return TRUE;
  }
  // Only Flutter runner top-level windows; hidden-to-tray windows are still
  // enumerable here (unlike FindWindow-based checks by visibility).
  wchar_t class_name[256];
  if (::GetClassNameW(hwnd, class_name, 256) == 0 ||
      ::wcscmp(class_name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }
  const std::wstring name = ProcessBaseNameLower(pid);
  if (name.empty()) {
    return TRUE;
  }
  if (!context->self_name.empty() && name == context->self_name) {
    context->same_name = hwnd;
    return FALSE;
  }
  if (name.find(L"piliplus") != std::wstring::npos &&
      context->any_piliplus == nullptr) {
    context->any_piliplus = hwnd;
  }
  return TRUE;
}

HWND FindExistingInstanceWindow() {
  FindInstanceContext context;
  context.self_pid = ::GetCurrentProcessId();
  context.self_name = ProcessBaseNameLower(context.self_pid);
  ::EnumWindows(&EnumInstanceWindows, reinterpret_cast<LPARAM>(&context));
  return context.same_name != nullptr ? context.same_name
                                      : context.any_piliplus;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (SendAppLinkToInstance()) {
    return EXIT_SUCCESS;
  }

  // Cross-path single instance: different extracted copies share the same
  // %APPDATA% data directory. A session-local named mutex lets the new launch
  // wake the existing window (even one hidden in the tray) instead of hitting
  // a Hive lock failure dialog.
  HANDLE single_instance_mutex =
      ::CreateMutexW(nullptr, TRUE, kSingleInstanceMutexName);
  if (single_instance_mutex != nullptr &&
      ::GetLastError() == ERROR_ALREADY_EXISTS) {
    const UINT activate_message = ::RegisterWindowMessageW(kActivateMessageName);
    HWND existing = nullptr;
    for (int attempt = 0; attempt < 30 && existing == nullptr; ++attempt) {
      existing = FindExistingInstanceWindow();
      if (existing == nullptr) {
        ::Sleep(100);
      }
    }
    if (existing != nullptr) {
      DWORD pid = 0;
      ::GetWindowThreadProcessId(existing, &pid);
      ::AllowSetForegroundWindow(pid);
      if (::IsIconic(existing)) {
        ::ShowWindowAsync(existing, SW_RESTORE);
      } else {
        ::ShowWindowAsync(existing, SW_SHOW);
      }
      ::PostMessageW(existing, activate_message, 0, 0);
      ::CloseHandle(single_instance_mutex);
      return EXIT_SUCCESS;
    }
    // Mutex still held but no window appeared: the old instance may be
    // starting up or stuck. Continue startup; the Dart storage-conflict
    // recovery lists the real holder and offers to end it and retry.
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  // https://github.com/flutter/flutter/issues/188635
  // https://github.com/flutter/flutter/issues/191050
  // https://github.com/flutter/flutter/issues/191069
  project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"PiliPlus max", origin, size)) {
    if (single_instance_mutex != nullptr) {
      ::CloseHandle(single_instance_mutex);
    }
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (single_instance_mutex != nullptr) {
    ::CloseHandle(single_instance_mutex);
  }
  return EXIT_SUCCESS;
}
