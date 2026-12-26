#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>
#include <vector>

#include "tray_icon.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;
  void OnDropFiles(const std::vector<std::wstring>& paths) override;

 private:
  void QueueSurfaceRecovery(HWND hwnd);
  void RecoverSurface(HWND hwnd);
  HPOWERNOTIFY display_notification_ = nullptr;
  bool display_off_ = false;
  bool surface_pending_ = false;

  void HandleTrayMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleInstanceMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnTrayEvent(const char* event);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Sends dropped file paths to Dart: MethodChannel('piliplus/drop')
  // method 'onDropFiles' with List<String> argument.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      drop_channel_;

  // Native system tray icon (MethodChannel('piliplus/tray')). Replaces
  // tray_manager on Windows because cnativeapi's GDI+ GetHICON adds dark
  // fringes to the icon's anti-aliased corners.
  std::unique_ptr<WindowsTrayIcon> tray_icon_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      tray_channel_;

  // Single-instance activation channel: MethodChannel('piliplus/instance').
  // Native -> Dart 'activate' when another copy launches and wakes this window;
  // Dart -> Native 'activatePid' to bring a given process's window to front.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      instance_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
