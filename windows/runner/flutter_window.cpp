#include "flutter_window.h"

#include <commctrl.h>

#include <algorithm>
#include <optional>
#include <string>
#include <vector>

#include "desktop_multi_window/desktop_multi_window_plugin.h"
#include "flutter/generated_plugin_registrant.h"

namespace {

// desktop_multi_window focuses its view on every WM_ACTIVATE, the one that
// says the window is being left included. That pulls the keyboard straight
// back from luma's main window, so this window never hears about it.
LRESULT CALLBACK LetGoOfFocus(HWND hwnd, UINT message, WPARAM wparam,
                              LPARAM lparam, UINT_PTR id, DWORD_PTR) {
  if (message == WM_ACTIVATE && LOWORD(wparam) == WA_INACTIVE) {
    return 0;
  }
  if (message == WM_NCDESTROY) {
    ::RemoveWindowSubclass(hwnd, LetGoOfFocus, id);
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

// Every engine's copy of webview_windows shares one window class, and the first
// engine to close (the pet's, after a while unused) unregisters it for all of
// them. From then on no webview in luma could open. Windows refuses to
// unregister a class that still has a window, so one stays for as long as luma
// runs.
void KeepWebviewWindowClass() {
  ::CreateWindowExW(0, L"FlutterWebviewMessage", L"", 0, 0, 0, 0, 0,
                    HWND_MESSAGE, nullptr, nullptr, nullptr);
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
  KeepWebviewWindowClass();
  // Every window desktop_multi_window opens (the luma pet) runs its own
  // engine, which starts with no plugins at all. Without this the pet's
  // window_manager calls throw and its window stays hidden forever.
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    RegisterPlugins(view_controller->engine());
    ::SetWindowSubclass(
        ::GetAncestor(view_controller->view()->GetNativeWindow(), GA_ROOT),
        LetGoOfFocus, 1, 0);
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  native_webviews_ = std::make_unique<NativeWebviewManager>(
      flutter_controller_->engine()->messenger(), GetHandle(),
      flutter_controller_->view()->GetNativeWindow());
  tray_icon_ = std::make_unique<TrayIcon>(
      flutter_controller_->engine()->messenger(), GetHandle());
  homescreen_ = std::make_unique<HomescreenNative>(
      flutter_controller_->engine()->messenger(), GetHandle());
  microphone_ = std::make_unique<DefaultMicrophone>(
      flutter_controller_->engine()->messenger());
  shortcuts_ = std::make_unique<PluginShortcuts>(
      flutter_controller_->engine()->messenger(), GetHandle(),
      PluginFromArguments(project_.dart_entrypoint_arguments()));
  show_window_message_ = ::RegisterWindowMessageW(kShowWindowMessageName);

  // Windows starts luma at sign-in with this argument (see
  // start_with_windows.dart): it then waits in the tray, unseen.
  const std::vector<std::string>& arguments =
      project_.dart_entrypoint_arguments();
  const bool start_hidden =
      std::find(arguments.begin(), arguments.end(), "--background") !=
      arguments.end();
  flutter_controller_->engine()->SetNextFrameCallback([this, start_hidden]() {
    if (!start_hidden) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  microphone_ = nullptr;
  shortcuts_ = nullptr;
  homescreen_ = nullptr;
  tray_icon_ = nullptr;
  native_webviews_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (show_window_message_ != 0 && message == show_window_message_) {
    ShowAndFocusWindow(hwnd);
    return 0;
  }
  if (message == kQuitAppMessage) {
    Destroy();
    return 0;
  }
  // Windows is shutting down or signing out, and won't wait for a tidy end.
  if (message == WM_ENDSESSION && wparam && microphone_) {
    microphone_->GiveBack();
  }
  if (tray_icon_ && tray_icon_->HandleMessage(message, wparam, lparam)) {
    return 0;
  }

  if (shortcuts_ && shortcuts_->HandleMessage(message, wparam, lparam)) {
    return TRUE;
  }

  if (homescreen_ && homescreen_->HandleMessage(message, wparam, lparam)) {
    return 0;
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
    case WM_MOVE:
    case WM_SIZE:
      if (native_webviews_) native_webviews_->OnParentMoved();
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
