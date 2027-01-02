#include "taskbar_pin.h"

#include <shobjidl.h>

#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Shell.h>

namespace {

using winrt::Windows::ApplicationModel::LimitedAccessFeatures;
using winrt::Windows::ApplicationModel::LimitedAccessFeatureStatus;
using winrt::Windows::Foundation::AsyncStatus;
using winrt::Windows::Foundation::IAsyncOperation;
using winrt::Windows::UI::Shell::ITaskbarManagerDesktopAppSupportStatics;
using winrt::Windows::UI::Shell::TaskbarManager;

constexpr wchar_t kWindowClass[] = L"LumaTaskbarPin";

// Windows refuses for the first seconds after the Start menu entry was made.
constexpr ULONGLONG kUntilAllowedMs = 12000;
constexpr ULONGLONG kUntilAnsweredMs = 120000;

// A refusal faster than this was never put to the user.
constexpr ULONGLONG kFastestAnswerMs = 800;

void Pump(DWORD milliseconds) {
  const ULONGLONG end = ::GetTickCount64() + milliseconds;
  while (::GetTickCount64() < end) {
    MSG message;
    while (::PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
      ::TranslateMessage(&message);
      ::DispatchMessageW(&message);
    }
    ::MsgWaitForMultipleObjects(0, nullptr, FALSE, 20, QS_ALLINPUT);
  }
}

bool Wait(const IAsyncOperation<bool>& operation, ULONGLONG milliseconds) {
  const ULONGLONG end = ::GetTickCount64() + milliseconds;
  while (operation.Status() == AsyncStatus::Started &&
         ::GetTickCount64() < end) {
    Pump(20);
  }
  return operation.Status() == AsyncStatus::Completed &&
         operation.GetResults();
}

bool IsAvailable() {
  if (!winrt::try_get_activation_factory<
          TaskbarManager, ITaskbarManagerDesktopAppSupportStatics>()) {
    return false;
  }
  const auto status = LimitedAccessFeatures::TryUnlockFeature(
                          L"com.microsoft.windows.taskbar.pin", L"", L"")
                          .Status();
  return status == LimitedAccessFeatureStatus::Available ||
         status == LimitedAccessFeatureStatus::AvailableWithoutToken;
}

TaskbarPin Ask(HWND window, HWND luma) {
  const auto taskbar = TaskbarManager::GetDefault();
  if (!taskbar || !taskbar.IsSupported()) return TaskbarPin::kUnavailable;
  if (Wait(taskbar.IsCurrentAppPinnedAsync(), 5000)) return TaskbarPin::kPinned;

  const ULONGLONG end = ::GetTickCount64() + kUntilAllowedMs;
  while (::GetTickCount64() < end) {
    // Never taken from another program the user went to meanwhile.
    if (::GetForegroundWindow() == luma) ::SetForegroundWindow(window);
    if (::GetForegroundWindow() == window && taskbar.IsPinningAllowed()) {
      const ULONGLONG asked = ::GetTickCount64();
      if (Wait(taskbar.RequestPinCurrentAppAsync(), kUntilAnsweredMs)) {
        return TaskbarPin::kPinned;
      }
      if (::GetTickCount64() - asked > kFastestAnswerMs) {
        return TaskbarPin::kDeclined;
      }
    }
    Pump(400);
  }
  return TaskbarPin::kUnavailable;
}

}  // namespace

TaskbarPin RequestTaskbarPin(const std::wstring& app_id) {
  try {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    if (FAILED(::SetCurrentProcessExplicitAppUserModelID(app_id.c_str())) ||
        !IsAvailable()) {
      return TaskbarPin::kUnavailable;
    }
    const HWND luma = ::GetForegroundWindow();
    WNDCLASSW window_class = {};
    window_class.lpfnWndProc = ::DefWindowProcW;
    window_class.hInstance = ::GetModuleHandleW(nullptr);
    window_class.lpszClassName = kWindowClass;
    ::RegisterClassW(&window_class);
    RECT place = {};
    ::GetWindowRect(luma, &place);
    const HWND window = ::CreateWindowExW(
        WS_EX_TOOLWINDOW, kWindowClass, L"", WS_POPUP | WS_VISIBLE,
        (place.left + place.right) / 2, (place.top + place.bottom) / 2, 1, 1,
        nullptr, nullptr, window_class.hInstance, nullptr);
    if (window == nullptr) return TaskbarPin::kUnavailable;
    ::SetForegroundWindow(window);
    const TaskbarPin answer = Ask(window, luma);
    ::DestroyWindow(window);
    return answer;
  } catch (...) {
    return TaskbarPin::kUnavailable;
  }
}
