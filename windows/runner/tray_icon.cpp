#include "tray_icon.h"

#include <windowsx.h>

#include <utility>

#include "resource.h"

namespace {

constexpr wchar_t kTrayHostClassName[] = L"PiliPlusMaxTrayHost";
constexpr wchar_t kTrayCallbackMessageName[] = L"PiliPlusMaxTrayCallback";

}  // namespace

WindowsTrayIcon::WindowsTrayIcon(EventCallback on_event)
    : on_event_(std::move(on_event)) {}

WindowsTrayIcon::~WindowsTrayIcon() {
  Destroy();
}

bool WindowsTrayIcon::EnsureHostWindow() {
  if (host_) {
    return true;
  }
  HINSTANCE instance = GetModuleHandleW(nullptr);
  WNDCLASSEXW window_class{};
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = &WindowsTrayIcon::HostWndProc;
  window_class.hInstance = instance;
  window_class.lpszClassName = kTrayHostClassName;
  RegisterClassExW(&window_class);  // Already registered is fine.
  host_ = CreateWindowExW(0, kTrayHostClassName, L"", WS_OVERLAPPEDWINDOW,
                          0, 0, 0, 0, nullptr, nullptr, instance, this);
  return host_ != nullptr;
}

void WindowsTrayIcon::UpdateIcon() {
  const int width = GetSystemMetrics(SM_CXSMICON);
  const int height = GetSystemMetrics(SM_CYSMICON);
  // LoadImage picks the ICO frame that matches the requested size (for
  // example the 32x32 frame at 200% scaling) and keeps the straight alpha
  // channel intact, unlike GDI+'s Bitmap::GetHICON.
  HICON icon = static_cast<HICON>(LoadImageW(
      GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      width, height, LR_DEFAULTCOLOR));
  if (!icon) {
    icon = static_cast<HICON>(LoadImageW(GetModuleHandleW(nullptr),
                                         MAKEINTRESOURCEW(IDI_APP_ICON),
                                         IMAGE_ICON, 0, 0, LR_DEFAULTCOLOR));
  }
  if (!icon) {
    return;
  }
  if (icon_) {
    DestroyIcon(icon_);
  }
  icon_ = icon;
  icon_width_ = width;
  icon_height_ = height;
}

void WindowsTrayIcon::Show(const std::wstring& tooltip,
                           const std::wstring& show_label,
                           const std::wstring& exit_label) {
  tooltip_ = tooltip;
  show_label_ = show_label;
  exit_label_ = exit_label;
  if (!EnsureHostWindow()) {
    return;
  }
  if (callback_message_ == 0) {
    callback_message_ = RegisterWindowMessageW(kTrayCallbackMessageName);
  }
  if (taskbar_created_message_ == 0) {
    taskbar_created_message_ = RegisterWindowMessageW(L"TaskbarCreated");
  }
  UpdateIcon();
  if (!icon_) {
    return;
  }
  nid_ = {};
  nid_.cbSize = sizeof(NOTIFYICONDATAW);
  nid_.hWnd = host_;
  nid_.uID = kIconId;
  nid_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  nid_.uCallbackMessage = callback_message_;
  nid_.hIcon = icon_;
  wcsncpy_s(nid_.szTip, tooltip_.c_str(), _TRUNCATE);
  wanted_ = true;
  if (added_) {
    added_ = Shell_NotifyIconW(NIM_MODIFY, &nid_) == TRUE;
  }
  if (!added_) {
    added_ = Shell_NotifyIconW(NIM_ADD, &nid_) == TRUE;
  }
}

void WindowsTrayIcon::ShowBalloon(const std::wstring& title,
                                  const std::wstring& info) {
  if (!added_ || !host_) {
    return;
  }
  NOTIFYICONDATAW nid = nid_;
  nid.uFlags = NIF_INFO;
  nid.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
  wcsncpy_s(nid.szInfoTitle, title.c_str(), _TRUNCATE);
  wcsncpy_s(nid.szInfo, info.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &nid);
}

void WindowsTrayIcon::Destroy() {
  wanted_ = false;
  if (added_ && host_) {
    NOTIFYICONDATAW nid = nid_;
    Shell_NotifyIconW(NIM_DELETE, &nid);
  }
  added_ = false;
  if (host_) {
    SetWindowLongPtrW(host_, GWLP_USERDATA, 0);
    DestroyWindow(host_);
    host_ = nullptr;
  }
  if (icon_) {
    DestroyIcon(icon_);
    icon_ = nullptr;
  }
  nid_ = {};
  callback_message_ = 0;
  taskbar_created_message_ = 0;
}

void WindowsTrayIcon::ShowContextMenu() {
  if (!host_) {
    return;
  }
  HMENU menu = CreatePopupMenu();
  if (!menu) {
    return;
  }
  AppendMenuW(menu, MF_STRING, kShowCommand, show_label_.c_str());
  SetMenuDefaultItem(menu, kShowCommand, FALSE);
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kExitCommand, exit_label_.c_str());

  POINT cursor{};
  GetCursorPos(&cursor);
  // The owner must be foreground so the menu closes when clicking elsewhere.
  SetForegroundWindow(host_);
  const UINT command = TrackPopupMenuEx(
      menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY, cursor.x, cursor.y,
      host_, nullptr);
  PostMessageW(host_, WM_NULL, 0, 0);
  DestroyMenu(menu);

  if (command == kShowCommand) {
    if (on_event_) {
      on_event_("show");
    }
  } else if (command == kExitCommand) {
    if (on_event_) {
      on_event_("exit");
    }
  }
}

std::optional<LRESULT> WindowsTrayIcon::HandleHostMessage(
    HWND hwnd,
    UINT message,
    WPARAM wparam,
    LPARAM lparam) {
  if (callback_message_ != 0 && message == callback_message_) {
    if (wparam != kIconId) {
      return std::nullopt;
    }
    switch (LOWORD(lparam)) {
      case WM_LBUTTONUP:
        if (suppress_next_lbutton_up_) {
          suppress_next_lbutton_up_ = false;
          break;
        }
        if (on_event_) {
          on_event_("click");
        }
        break;
      case WM_LBUTTONDBLCLK:
        // A double click sends WM_LBUTTONUP twice; keep it to one toggle.
        suppress_next_lbutton_up_ = true;
        break;
      case WM_RBUTTONUP:
        ShowContextMenu();
        break;
      default:
        break;
    }
    return 0;
  }
  if (taskbar_created_message_ != 0 && message == taskbar_created_message_) {
    // Explorer restarted: add the icon back.
    if (wanted_ && host_) {
      added_ = false;
      added_ = Shell_NotifyIconW(NIM_ADD, &nid_) == TRUE;
    }
    return 0;
  }
  if (message == WM_SETTINGCHANGE && added_) {
    const int width = GetSystemMetrics(SM_CXSMICON);
    const int height = GetSystemMetrics(SM_CYSMICON);
    if (width != icon_width_ || height != icon_height_) {
      UpdateIcon();
      if (icon_) {
        nid_.hIcon = icon_;
        Shell_NotifyIconW(NIM_MODIFY, &nid_);
      }
    }
    return std::nullopt;
  }
  return std::nullopt;
}

// static
LRESULT CALLBACK WindowsTrayIcon::HostWndProc(HWND hwnd,
                                              UINT message,
                                              WPARAM wparam,
                                              LPARAM lparam) {
  WindowsTrayIcon* self = nullptr;
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    self = static_cast<WindowsTrayIcon*>(create->lpCreateParams);
    SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->host_ = hwnd;
  } else {
    self = reinterpret_cast<WindowsTrayIcon*>(
        GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  }
  if (self) {
    std::optional<LRESULT> result =
        self->HandleHostMessage(hwnd, message, wparam, lparam);
    if (result.has_value()) {
      return *result;
    }
  }
  return DefWindowProcW(hwnd, message, wparam, lparam);
}
