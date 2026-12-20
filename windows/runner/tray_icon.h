#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <shellapi.h>

#include <functional>
#include <optional>
#include <string>

// Native Windows notification-area (system tray) icon owned by the runner.
//
// The tray icon that tray_manager draws on Windows goes through cnativeapi's
// GDI+ Bitmap::GetHICON path, which multiplies straight alpha into the colour
// channels a second time and leaves dark fringes around the rounded corners
// of the app icon. Loading the icon directly from the executable's
// IDI_APP_ICON resource with LoadImage keeps the straight alpha intact.
class WindowsTrayIcon {
 public:
  // |on_event| receives one of "click", "show" or "exit".
  using EventCallback = std::function<void(const char* event)>;

  explicit WindowsTrayIcon(EventCallback on_event);
  ~WindowsTrayIcon();

  WindowsTrayIcon(const WindowsTrayIcon&) = delete;
  WindowsTrayIcon& operator=(const WindowsTrayIcon&) = delete;

  // Adds (or replaces) the icon in the notification area.
  void Show(const std::wstring& tooltip, const std::wstring& show_label,
            const std::wstring& exit_label);

  // Shows a tray balloon tip (used to tell the user the app still runs in tray).
  void ShowBalloon(const std::wstring& title, const std::wstring& info);

  // Removes the icon and releases the HICON and host window.
  void Destroy();

 private:
  static constexpr UINT kIconId = 1;
  static constexpr UINT kShowCommand = 1;
  static constexpr UINT kExitCommand = 2;

  static LRESULT CALLBACK HostWndProc(HWND hwnd, UINT message, WPARAM wparam,
                                      LPARAM lparam);

  bool EnsureHostWindow();
  void UpdateIcon();
  void ShowContextMenu();
  std::optional<LRESULT> HandleHostMessage(HWND hwnd, UINT message,
                                           WPARAM wparam, LPARAM lparam);

  EventCallback on_event_;

  // Hidden top-level window that owns the notification icon. Keeping it
  // separate from the Flutter window lets the context menu open without
  // activating the app window.
  HWND host_ = nullptr;

  NOTIFYICONDATAW nid_{};
  HICON icon_ = nullptr;
  UINT callback_message_ = 0;
  UINT taskbar_created_message_ = 0;
  int icon_width_ = 0;
  int icon_height_ = 0;
  std::wstring tooltip_;
  std::wstring show_label_;
  std::wstring exit_label_;
  bool wanted_ = false;
  bool added_ = false;
  bool suppress_next_lbutton_up_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_
