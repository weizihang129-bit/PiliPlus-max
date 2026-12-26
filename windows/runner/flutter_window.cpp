#include "flutter_window.h"

#include <cstdint>
#include <cwchar>
#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

constexpr UINT_PTR kSurfaceTimer = 0x504C5352;
// GUID_CONSOLE_DISPLAY_STATE (avoid an extra UUID library dependency).
constexpr GUID kConsoleDisplay = {
    0x6fe69556, 0x704a, 0x47a0, {0x8f, 0x24, 0xc2, 0x8d, 0x93, 0x6f, 0xda, 0x47}};

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int length = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (length <= 0) {
    return std::wstring();
  }
  std::wstring utf16(length, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()),
                      utf16.data(), length);
  return utf16;
}

struct ActivateByPidContext {
  DWORD pid = 0;
  HWND hwnd = nullptr;
};

BOOL CALLBACK EnumWindowsForPid(HWND hwnd, LPARAM lparam) {
  auto* context = reinterpret_cast<ActivateByPidContext*>(lparam);
  DWORD pid = 0;
  ::GetWindowThreadProcessId(hwnd, &pid);
  if (pid != context->pid) {
    return TRUE;
  }
  wchar_t class_name[256];
  if (::GetClassNameW(hwnd, class_name, 256) == 0 ||
      ::wcscmp(class_name, L"FLUTTER_RUNNER_WIN32_WINDOW") != 0) {
    return TRUE;
  }
  context->hwnd = hwnd;
  return FALSE;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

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
  RegisterPlugins(flutter_controller_->engine());

  drop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "piliplus/drop",
          &flutter::StandardMethodCodec::GetInstance());

  tray_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "piliplus/tray",
          &flutter::StandardMethodCodec::GetInstance());
  tray_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HandleTrayMethodCall(call, std::move(result));
      });

  instance_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "piliplus/instance",
          &flutter::StandardMethodCodec::GetInstance());
  instance_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        HandleInstanceMethodCall(call, std::move(result));
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  display_notification_ = ::RegisterPowerSettingNotification(
      GetHandle(), &kConsoleDisplay, DEVICE_NOTIFY_WINDOW_HANDLE);

  // flutter_controller_->engine()->SetNextFrameCallback([&]() {
  //   this->Show();
  // });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDropFiles(const std::vector<std::wstring>& paths) {
  if (!drop_channel_) {
    return;
  }
  flutter::EncodableList files;
  for (const std::wstring& path : paths) {
    files.push_back(flutter::EncodableValue(Utf8FromUtf16(path.c_str())));
  }
  drop_channel_->InvokeMethod(
      "onDropFiles",
      std::make_unique<flutter::EncodableValue>(files));
}

void FlutterWindow::HandleTrayMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "show") {
    std::wstring tooltip = L"PiliPlus max";
    std::wstring show_label = L"\u663e\u793a\u7a97\u53e3";
    std::wstring exit_label = L"\u9000\u51fa PiliPlus max";
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto read_string = [args](const char* key, std::wstring* out) {
        auto it = args->find(flutter::EncodableValue(key));
        if (it == args->end()) {
          return;
        }
        if (const auto* value = std::get_if<std::string>(&it->second)) {
          *out = Utf16FromUtf8(*value);
        }
      };
      read_string("tooltip", &tooltip);
      read_string("showLabel", &show_label);
      read_string("exitLabel", &exit_label);
    }
    if (!tray_icon_) {
      tray_icon_ = std::make_unique<WindowsTrayIcon>(
          [this](const char* event) { OnTrayEvent(event); });
    }
    tray_icon_->Show(tooltip, show_label, exit_label);
    result->Success();
    return;
  }
  if (method == "destroy") {
    if (tray_icon_) {
      tray_icon_->Destroy();
      tray_icon_.reset();
    }
    result->Success();
    return;
  }
  if (method == "balloon") {
    std::wstring title = L"PiliPlus max";
    std::wstring message;
    if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
      auto read_string = [args](const char* key, std::wstring* out) {
        auto it = args->find(flutter::EncodableValue(key));
        if (it == args->end()) {
          return;
        }
        if (const auto* value = std::get_if<std::string>(&it->second)) {
          *out = Utf16FromUtf8(*value);
        }
      };
      read_string("title", &title);
      read_string("message", &message);
    }
    if (tray_icon_ && !message.empty()) {
      tray_icon_->ShowBalloon(title, message);
    }
    result->Success();
    return;
  }
  result->NotImplemented();
}

void FlutterWindow::HandleInstanceMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() != "activatePid") {
    result->NotImplemented();
    return;
  }
  int pid = 0;
  if (const auto* value = std::get_if<int32_t>(call.arguments())) {
    pid = *value;
  } else if (const auto* value64 = std::get_if<int64_t>(call.arguments())) {
    pid = static_cast<int>(*value64);
  }
  ActivateByPidContext context;
  context.pid = static_cast<DWORD>(pid);
  if (context.pid != 0) {
    ::EnumWindows(&EnumWindowsForPid, reinterpret_cast<LPARAM>(&context));
  }
  if (context.hwnd != nullptr) {
    if (::IsIconic(context.hwnd)) {
      ::ShowWindow(context.hwnd, SW_RESTORE);
    } else {
      ::ShowWindow(context.hwnd, SW_SHOW);
    }
    ::SetForegroundWindow(context.hwnd);
    result->Success(flutter::EncodableValue(true));
    return;
  }
  result->Success(flutter::EncodableValue(false));
}

void FlutterWindow::OnTrayEvent(const char* event) {
  if (!tray_channel_) {
    return;
  }
  tray_channel_->InvokeMethod(event, nullptr);
}

void FlutterWindow::OnDestroy() {
  if (display_notification_) {
    ::UnregisterPowerSettingNotification(display_notification_);
    display_notification_ = nullptr;
  }
  if (GetHandle()) {
    ::KillTimer(GetHandle(), kSurfaceTimer);
  }
  surface_pending_ = false;
  if (tray_icon_) {
    tray_icon_->Destroy();
    tray_icon_.reset();
  }
  tray_channel_ = nullptr;
  if (instance_channel_) {
    instance_channel_->SetMethodCallHandler(nullptr);
    instance_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::QueueSurfaceRecovery(HWND hwnd) {
  surface_pending_ = true;
  if (!display_off_ && ::IsWindowVisible(hwnd) && !::IsIconic(hwnd)) {
    // Collapse the burst of resume, display and restore messages into one.
    ::SetTimer(hwnd, kSurfaceTimer, 450, nullptr);
  }
}

void FlutterWindow::RecoverSurface(HWND hwnd) {
  ::KillTimer(hwnd, kSurfaceTimer);
  if (!surface_pending_ || display_off_ || !flutter_controller_ ||
      ::IsIconic(hwnd) || !::IsWindowVisible(hwnd)) {
    return;
  }
  const HWND view = flutter_controller_->view()->GetNativeWindow();
  RECT bounds{};
  if (!::GetClientRect(view, &bounds) || bounds.right < 2 || bounds.bottom < 2) {
    return;
  }
  surface_pending_ = false;
  // ForceRedraw alone schedules a frame on the old surface. A nonzero size
  // change recreates the EGL surface. Only touch Flutter's child, never the
  // parent window, its saved geometry, z-order, focus or playback session.
  constexpr UINT flags = SWP_NOMOVE | SWP_NOACTIVATE | SWP_NOZORDER;
  if (::SetWindowPos(view, nullptr, 0, 0, bounds.right - 1, bounds.bottom, flags)) {
    RECT client{};
    if (::GetClientRect(hwnd, &client) && client.right > 0 && client.bottom > 0) {
      ::SetWindowPos(view, nullptr, 0, 0, client.right, client.bottom, flags);
    }
  }
  if (flutter_controller_) {
    flutter_controller_->ForceRedraw();
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Another copy in a different directory launched: bring this window back
  // (including hidden-to-tray) and let Dart restore opacity/playback state.
  static const UINT kActivateInstanceMessage =
      ::RegisterWindowMessageW(L"PiliPlusMax.ActivateInstance");
  if (message == kActivateInstanceMessage) {
    if (::IsIconic(hwnd)) {
      ::ShowWindow(hwnd, SW_RESTORE);
    } else {
      ::ShowWindow(hwnd, SW_SHOW);
    }
    ::SetForegroundWindow(hwnd);
    if (instance_channel_) {
      instance_channel_->InvokeMethod("activate", nullptr);
    }
    return 0;
  }

  if (message == WM_TIMER && wparam == kSurfaceTimer) {
    RecoverSurface(hwnd);
    return 0;
  }
  if (message == WM_POWERBROADCAST) {
    if (wparam == PBT_APMRESUMEAUTOMATIC || wparam == PBT_APMRESUMESUSPEND) {
      display_off_ = false;
      QueueSurfaceRecovery(hwnd);
    } else if (wparam == PBT_POWERSETTINGCHANGE && lparam) {
      const auto* setting = reinterpret_cast<const POWERBROADCAST_SETTING*>(lparam);
      if (IsEqualGUID(setting->PowerSetting, kConsoleDisplay) &&
          setting->DataLength == sizeof(DWORD)) {
        const bool was_off = display_off_;
        display_off_ = setting->Data[0] == 0;
        if (was_off && !display_off_) {
          QueueSurfaceRecovery(hwnd);
        }
      }
    }
  } else if (message == WM_DISPLAYCHANGE ||
             (surface_pending_ && ((message == WM_SHOWWINDOW && wparam) ||
               (message == WM_SIZE && wparam != SIZE_MINIMIZED) ||
               message == WM_SETFOCUS))) {
    QueueSurfaceRecovery(hwnd);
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
