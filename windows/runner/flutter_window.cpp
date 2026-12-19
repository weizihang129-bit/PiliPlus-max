#include "flutter_window.h"

#include <optional>
#include <utility>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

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

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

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
  result->NotImplemented();
}

void FlutterWindow::OnTrayEvent(const char* event) {
  if (!tray_channel_) {
    return;
  }
  tray_channel_->InvokeMethod(event, nullptr);
}

void FlutterWindow::OnDestroy() {
  if (tray_icon_) {
    tray_icon_->Destroy();
    tray_icon_.reset();
  }
  tray_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
