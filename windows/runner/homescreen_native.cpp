#include "homescreen_native.h"

#include <dwmapi.h>
#include <endpointvolume.h>
#include <flutter/standard_method_codec.h>
#include <mmdeviceapi.h>
#include <propkey.h>
#include <propsys.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <algorithm>
#include <chrono>
#include <string>
#include <utility>
#include <vector>

#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Media.h>
#include <winrt/Windows.Storage.Streams.h>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using namespace winrt::Windows::Media::Control;

constexpr UINT kAnswerMessage = WM_APP + 3;
constexpr uint64_t kMaxCoverBytes = 8 * 1024 * 1024;

struct PendingAnswer {
  std::unique_ptr<flutter::MethodResult<EncodableValue>> result;
  EncodableValue value;
};

std::string Utf8(const wchar_t* text, int length = -1) {
  if (text == nullptr || length == 0) return std::string();
  const int size = ::WideCharToMultiByte(CP_UTF8, 0, text, length, nullptr, 0,
                                         nullptr, nullptr);
  if (size <= 0) return std::string();
  std::string result(size, '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, text, length, result.data(), size, nullptr,
                        nullptr);
  if (length < 0) result.pop_back();
  return result;
}

std::string Utf8(const winrt::hstring& text) {
  return Utf8(text.c_str(), static_cast<int>(text.size()));
}

std::wstring Utf16(const std::string& text) {
  if (text.empty()) return std::wstring();
  const int size = ::MultiByteToWideChar(
      CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring result(size, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        result.data(), size);
  return result;
}

const EncodableValue* Find(const EncodableValue* arguments, const char* key) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  if (map == nullptr) return nullptr;
  const auto found = map->find(EncodableValue(key));
  return found == map->end() ? nullptr : &found->second;
}

std::string StringOf(const EncodableValue* arguments, const char* key) {
  const auto* value = Find(arguments, key);
  const auto* text =
      value == nullptr ? nullptr : std::get_if<std::string>(value);
  return text == nullptr ? std::string() : *text;
}

double DoubleOf(const EncodableValue* arguments, const char* key) {
  const auto* value = Find(arguments, key);
  const auto* number = value == nullptr ? nullptr : std::get_if<double>(value);
  return number == nullptr ? 0 : *number;
}

bool BoolOf(const EncodableValue* arguments, const char* key) {
  const auto* value = Find(arguments, key);
  const auto* flag = value == nullptr ? nullptr : std::get_if<bool>(value);
  return flag != nullptr && *flag;
}

// A player that hangs may not hold the others, or luma's quitting, up.
template <typename Operation>
auto Await(const Operation& operation) {
  using winrt::Windows::Foundation::AsyncStatus;
  if (operation.wait_for(std::chrono::seconds(2)) != AsyncStatus::Completed) {
    operation.Cancel();
    winrt::throw_hresult(HRESULT_FROM_WIN32(ERROR_TIMEOUT));
  }
  return operation.GetResults();
}

GlobalSystemMediaTransportControlsSession CurrentSession() {
  const auto manager = Await(
      GlobalSystemMediaTransportControlsSessionManager::RequestAsync());
  return manager.GetCurrentSession();
}

std::vector<uint8_t> ReadCover(
    const winrt::Windows::Storage::Streams::IRandomAccessStreamReference&
        reference) {
  using namespace winrt::Windows::Storage::Streams;
  const auto stream = Await(reference.OpenReadAsync());
  const auto size = stream.Size();
  if (size == 0 || size > kMaxCoverBytes) return {};
  const DataReader reader(stream.GetInputStreamAt(0));
  const auto loaded = Await(reader.LoadAsync(static_cast<uint32_t>(size)));
  std::vector<uint8_t> bytes(loaded);
  reader.ReadBytes(bytes);
  return bytes;
}

EncodableValue ReadMedia(const std::string& known_cover) {
  const auto session = CurrentSession();
  if (!session) return EncodableValue();
  const auto song = Await(session.TryGetMediaPropertiesAsync());
  const auto playback = session.GetPlaybackInfo();
  const auto timeline = session.GetTimelineProperties();
  const bool playing =
      playback.PlaybackStatus() ==
      GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing;

  using std::chrono::duration_cast;
  using std::chrono::milliseconds;
  auto position =
      duration_cast<milliseconds>(timeline.Position() - timeline.StartTime())
          .count();
  const auto length =
      duration_cast<milliseconds>(timeline.EndTime() - timeline.StartTime())
          .count();
  if (playing && length > 0) {
    const auto since = duration_cast<milliseconds>(winrt::clock::now() -
                                                   timeline.LastUpdatedTime())
                           .count();
    if (since > 0 && since < length) position += since;
    position = std::min(position, length);
  }

  const auto shuffle = playback.IsShuffleActive();
  const auto repeat = playback.AutoRepeatMode();
  const std::string key = Utf8(song.Title()) + "\n" + Utf8(song.Artist()) +
                          "\n" + Utf8(song.AlbumTitle()) +
                          (song.Thumbnail() ? "\n1" : "\n0");
  EncodableMap map{
      {EncodableValue("title"), EncodableValue(Utf8(song.Title()))},
      {EncodableValue("artist"), EncodableValue(Utf8(song.Artist()))},
      {EncodableValue("playing"), EncodableValue(playing)},
      {EncodableValue("position"),
       EncodableValue(static_cast<int64_t>(position))},
      {EncodableValue("length"), EncodableValue(static_cast<int64_t>(length))},
      {EncodableValue("shuffle"), EncodableValue(shuffle && shuffle.Value())},
      {EncodableValue("repeat"),
       EncodableValue(
           repeat &&
           repeat.Value() !=
               winrt::Windows::Media::MediaPlaybackAutoRepeatMode::None)},
      {EncodableValue("coverKey"), EncodableValue(key)},
  };
  if (key != known_cover && song.Thumbnail()) {
    try {
      map[EncodableValue("cover")] =
          EncodableValue(ReadCover(song.Thumbnail()));
    } catch (...) {
    }
  }
  return EncodableValue(map);
}

void ControlMedia(const std::string& action, double position) {
  const auto session = CurrentSession();
  if (!session) return;
  if (action == "toggle") {
    Await(session.TryTogglePlayPauseAsync());
  } else if (action == "next") {
    Await(session.TrySkipNextAsync());
  } else if (action == "previous") {
    Await(session.TrySkipPreviousAsync());
  } else if (action == "shuffle") {
    const auto active = session.GetPlaybackInfo().IsShuffleActive();
    Await(session.TryChangeShuffleActiveAsync(!(active && active.Value())));
  } else if (action == "repeat") {
    using winrt::Windows::Media::MediaPlaybackAutoRepeatMode;
    const auto mode = session.GetPlaybackInfo().AutoRepeatMode();
    const bool on = mode && mode.Value() != MediaPlaybackAutoRepeatMode::None;
    Await(session.TryChangeAutoRepeatModeAsync(
        on ? MediaPlaybackAutoRepeatMode::None
           : MediaPlaybackAutoRepeatMode::List));
  } else if (action == "seek") {
    const auto start = session.GetTimelineProperties().StartTime();
    // Milliseconds to the 100 ns ticks Windows counts in.
    Await(session.TryChangePlaybackPositionAsync(
        start.count() + static_cast<int64_t>(position * 10000)));
  }
}

winrt::com_ptr<IAudioEndpointVolume> Speakers() {
  winrt::com_ptr<IMMDeviceEnumerator> devices;
  winrt::check_hresult(::CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                                          CLSCTX_ALL,
                                          IID_PPV_ARGS(devices.put())));
  winrt::com_ptr<IMMDevice> device;
  winrt::check_hresult(
      devices->GetDefaultAudioEndpoint(eRender, eMultimedia, device.put()));
  winrt::com_ptr<IAudioEndpointVolume> volume;
  winrt::check_hresult(device->Activate(__uuidof(IAudioEndpointVolume),
                                        CLSCTX_ALL, nullptr, volume.put_void()));
  return volume;
}

EncodableValue ReadVolume() {
  const auto speakers = Speakers();
  float level = 0;
  BOOL muted = FALSE;
  winrt::check_hresult(speakers->GetMasterVolumeLevelScalar(&level));
  winrt::check_hresult(speakers->GetMute(&muted));
  return EncodableValue(muted ? 0.0 : static_cast<double>(level));
}

void SetVolume(double level) {
  const auto speakers = Speakers();
  speakers->SetMasterVolumeLevelScalar(
      static_cast<float>(std::clamp(level, 0.0, 1.0)), nullptr);
  speakers->SetMute(level <= 0, nullptr);
}

EncodableValue ListApps() {
  winrt::com_ptr<IShellItem> folder;
  winrt::check_hresult(::SHGetKnownFolderItem(
      FOLDERID_AppsFolder, KF_FLAG_DEFAULT, nullptr,
      IID_PPV_ARGS(folder.put())));
  winrt::com_ptr<IEnumShellItems> items;
  winrt::check_hresult(folder->BindToHandler(nullptr, BHID_EnumItems,
                                             IID_PPV_ARGS(items.put())));
  EncodableList apps;
  while (true) {
    winrt::com_ptr<IShellItem> item;
    if (items->Next(1, item.put(), nullptr) != S_OK) break;
    PWSTR name = nullptr;
    PWSTR id = nullptr;
    if (SUCCEEDED(item->GetDisplayName(SIGDN_NORMALDISPLAY, &name)) &&
        SUCCEEDED(item->GetDisplayName(SIGDN_PARENTRELATIVEPARSING, &id))) {
      apps.push_back(EncodableValue(EncodableMap{
          {EncodableValue("name"), EncodableValue(Utf8(name))},
          {EncodableValue("target"),
           EncodableValue("shell:AppsFolder\\" + Utf8(id))},
      }));
    }
    ::CoTaskMemFree(name);
    ::CoTaskMemFree(id);
  }
  return EncodableValue(apps);
}

// The icon Windows shows for a file, folder or app, as premultiplied BGRA.
EncodableValue ReadIcon(const std::string& target, int size) {
  winrt::com_ptr<IShellItemImageFactory> factory;
  winrt::check_hresult(::SHCreateItemFromParsingName(
      Utf16(target).c_str(), nullptr, IID_PPV_ARGS(factory.put())));
  HBITMAP bitmap = nullptr;
  winrt::check_hresult(
      factory->GetImage({size, size}, SIIGBF_ICONONLY, &bitmap));
  BITMAP info = {};
  ::GetObjectW(bitmap, sizeof(info), &info);
  const int width = info.bmWidth;
  const int height = std::abs(info.bmHeight);
  std::vector<uint8_t> pixels(static_cast<size_t>(width) * height * 4);
  BITMAPINFO format = {};
  format.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  format.bmiHeader.biWidth = width;
  format.bmiHeader.biHeight = -height;
  format.bmiHeader.biPlanes = 1;
  format.bmiHeader.biBitCount = 32;
  format.bmiHeader.biCompression = BI_RGB;
  const HDC screen = ::GetDC(nullptr);
  const int lines = ::GetDIBits(screen, bitmap, 0, height, pixels.data(),
                                &format, DIB_RGB_COLORS);
  ::ReleaseDC(nullptr, screen);
  ::DeleteObject(bitmap);
  if (lines != height) return EncodableValue();
  return EncodableValue(EncodableMap{
      {EncodableValue("width"), EncodableValue(width)},
      {EncodableValue("height"), EncodableValue(height)},
      {EncodableValue("pixels"), EncodableValue(std::move(pixels))},
  });
}

std::wstring ProgramOf(HWND window) {
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(window, &process_id);
  const HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  if (process == nullptr) return std::wstring();
  wchar_t path[1024];
  DWORD length = ARRAYSIZE(path);
  const BOOL found = ::QueryFullProcessImageNameW(process, 0, path, &length);
  ::CloseHandle(process);
  return found ? std::wstring(path, length) : std::wstring();
}

// Store apps all run inside ApplicationFrameHost.exe; their id tells which.
std::wstring StoreAppOf(HWND window) {
  winrt::com_ptr<IPropertyStore> properties;
  if (FAILED(::SHGetPropertyStoreForWindow(window,
                                           IID_PPV_ARGS(properties.put())))) {
    return std::wstring();
  }
  PROPVARIANT value;
  ::PropVariantInit(&value);
  std::wstring id;
  if (SUCCEEDED(properties->GetValue(PKEY_AppUserModel_ID, &value)) &&
      value.vt == VT_LPWSTR) {
    id = value.pwszVal;
  }
  ::PropVariantClear(&value);
  return id.empty() ? id : L"shell:AppsFolder\\" + id;
}

bool BelongsOnTaskbar(HWND window) {
  if (!::IsWindowVisible(window)) return false;
  const LONG_PTR style = ::GetWindowLongPtrW(window, GWL_EXSTYLE);
  if (style & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE)) return false;
  if (::GetWindow(window, GW_OWNER) != nullptr && !(style & WS_EX_APPWINDOW)) {
    return false;
  }
  DWORD cloaked = 0;
  ::DwmGetWindowAttribute(window, DWMWA_CLOAKED, &cloaked, sizeof(cloaked));
  if (cloaked != 0) return false;
  wchar_t name[64] = {};
  ::GetClassNameW(window, name, ARRAYSIZE(name));
  return wcscmp(name, L"Progman") != 0 && wcscmp(name, L"WorkerW") != 0;
}

EncodableValue ListWindows() {
  EncodableList windows;
  ::EnumWindows(
      [](HWND window, LPARAM list) -> BOOL {
        if (!BelongsOnTaskbar(window)) return TRUE;
        wchar_t title[256] = {};
        // This asks Windows, not the program, so one that hangs can't block it.
        ::InternalGetWindowText(window, title, ARRAYSIZE(title));
        if (title[0] == L'\0') return TRUE;
        std::wstring program = ProgramOf(window);
        const std::wstring host = L"ApplicationFrameHost.exe";
        if (program.size() >= host.size() &&
            program.compare(program.size() - host.size(), host.size(), host) ==
                0) {
          const std::wstring app = StoreAppOf(window);
          if (!app.empty()) program = app;
        }
        reinterpret_cast<EncodableList*>(list)->push_back(
            EncodableValue(EncodableMap{
                {EncodableValue("handle"),
                 EncodableValue(static_cast<int64_t>(
                     reinterpret_cast<intptr_t>(window)))},
                {EncodableValue("title"), EncodableValue(Utf8(title))},
                {EncodableValue("program"),
                 EncodableValue(Utf8(program.c_str()))},
                {EncodableValue("active"),
                 EncodableValue(::GetForegroundWindow() == window)},
            }));
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&windows));
  return EncodableValue(windows);
}

HWND DesktopIconList() {
  HWND view = ::FindWindowExW(::FindWindowW(L"Progman", nullptr), nullptr,
                              L"SHELLDLL_DefView", nullptr);
  // With some wallpapers the icons live in one of the WorkerW windows.
  for (HWND worker = nullptr; view == nullptr;) {
    worker = ::FindWindowExW(nullptr, worker, L"WorkerW", nullptr);
    if (worker == nullptr) break;
    view = ::FindWindowExW(worker, nullptr, L"SHELLDLL_DefView", nullptr);
  }
  return view == nullptr
             ? nullptr
             : ::FindWindowExW(view, nullptr, L"SysListView32", nullptr);
}

void ShowDesktopIcons(bool visible) {
  const HWND icons = DesktopIconList();
  if (icons == nullptr || (::IsWindowVisible(icons) != FALSE) == visible) {
    return;
  }
  ::ShowWindowAsync(icons, visible ? SW_SHOWNA : SW_HIDE);
}

HWND WindowsTaskbar() { return ::FindWindowW(L"Shell_TrayWnd", nullptr); }

bool TaskbarHidesItself() {
  APPBARDATA data = {sizeof(APPBARDATA)};
  return (::SHAppBarMessage(ABM_GETSTATE, &data) & ABS_AUTOHIDE) != 0;
}

void LetTaskbarHide(bool hide) {
  APPBARDATA data = {sizeof(APPBARDATA)};
  data.hWnd = WindowsTaskbar();
  data.lParam = hide ? ABS_AUTOHIDE : ABS_ALWAYSONTOP;
  ::SHAppBarMessage(ABM_SETSTATE, &data);
}


void ShowTaskbar(bool visible) {
  const HWND taskbar = WindowsTaskbar();
  if (taskbar == nullptr || (::IsWindowVisible(taskbar) != FALSE) == visible) {
    return;
  }
  ::ShowWindowAsync(taskbar, visible ? SW_SHOWNA : SW_HIDE);
}

// Windows shows its taskbar again by itself, for example with the Start menu.
void CALLBACK OnWindowShown(HWINEVENTHOOK, DWORD, HWND window, LONG object,
                            LONG, DWORD, DWORD) {
  if (object == OBJID_WINDOW && window != nullptr &&
      window == WindowsTaskbar()) {
    ShowTaskbar(false);
  }
}

ULONGLONG Ticks(const FILETIME& time) {
  return (static_cast<ULONGLONG>(time.dwHighDateTime) << 32) |
         time.dwLowDateTime;
}

}  // namespace

HomescreenWorker::HomescreenWorker(DWORD apartment)
    : thread_([this, apartment] { Run(apartment); }) {}

HomescreenWorker::~HomescreenWorker() {
  {
    const std::lock_guard<std::mutex> lock(mutex_);
    stopping_ = true;
    jobs_ = {};
  }
  wake_.notify_one();
  thread_.join();
}

void HomescreenWorker::Add(std::function<void()> job) {
  {
    const std::lock_guard<std::mutex> lock(mutex_);
    jobs_.push(std::move(job));
  }
  wake_.notify_one();
}

void HomescreenWorker::Run(DWORD apartment) {
  const bool ready = SUCCEEDED(::CoInitializeEx(nullptr, apartment));
  while (true) {
    std::function<void()> job;
    {
      std::unique_lock<std::mutex> lock(mutex_);
      wake_.wait(lock, [this] { return stopping_ || !jobs_.empty(); });
      if (stopping_) break;
      job = std::move(jobs_.front());
      jobs_.pop();
    }
    job();
  }
  if (ready) ::CoUninitialize();
}

HomescreenNative::HomescreenNative(flutter::BinaryMessenger* messenger,
                                   HWND window)
    : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "luma/homescreen",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    Handle(call, std::move(result));
  });
}

HomescreenNative::~HomescreenNative() {
  channel_->SetMethodCallHandler(nullptr);
  shell_ = nullptr;
  media_ = nullptr;
  if (icons_hidden_) ShowDesktopIcons(true);
  RemoveTaskbar(false);
  if (taskbar_changed_) LetTaskbarHide(false);
}

void HomescreenNative::RemoveTaskbar(bool remove) {
  if (!remove && !taskbar_removed_) return;
  taskbar_removed_ = remove;
  DWORD explorer = 0;
  if (remove) ::GetWindowThreadProcessId(WindowsTaskbar(), &explorer);
  if (explorer != explorer_) {
    if (taskbar_hook_ != nullptr) ::UnhookWinEvent(taskbar_hook_);
    taskbar_hook_ =
        explorer == 0
            ? nullptr
            : ::SetWinEventHook(EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW, nullptr,
                                OnWindowShown, explorer, 0,
                                WINEVENT_OUTOFCONTEXT);
    explorer_ = explorer;
  }
  ShowTaskbar(!remove);
}

void HomescreenNative::Answer(HomescreenWorker* worker, Result result,
                              std::function<EncodableValue()> job) {
  // Jobs are copied by std::function, which a unique_ptr can't be.
  auto shared = std::make_shared<Result>(std::move(result));
  worker->Add([window = window_, shared, job = std::move(job)] {
    auto answer = std::make_unique<PendingAnswer>();
    answer->result = std::move(*shared);
    try {
      answer->value = job();
    } catch (...) {
      answer->value = EncodableValue();
    }
    // Channels may only be answered on the window's own thread.
    if (::PostMessageW(window, kAnswerMessage, 0,
                       reinterpret_cast<LPARAM>(answer.get()))) {
      answer.release();
    }
  });
}

bool HomescreenNative::HandleMessage(UINT message, WPARAM, LPARAM lparam) {
  if (message != kAnswerMessage) return false;
  const std::unique_ptr<PendingAnswer> answer(
      reinterpret_cast<PendingAnswer*>(lparam));
  answer->result->Success(answer->value);
  return true;
}

EncodableValue HomescreenNative::System() {
  EncodableMap map;
  FILETIME idle, kernel, user;
  if (::GetSystemTimes(&idle, &kernel, &user)) {
    const ULONGLONG total = Ticks(kernel) + Ticks(user);
    const ULONGLONG passed = total - last_total_;
    if (last_total_ != 0 && passed > 0) {
      const double resting =
          static_cast<double>(Ticks(idle) - last_idle_) / passed;
      map[EncodableValue("cpu")] =
          EncodableValue(std::clamp(1 - resting, 0.0, 1.0));
    }
    last_total_ = total;
    last_idle_ = Ticks(idle);
  }
  MEMORYSTATUSEX memory = {sizeof(MEMORYSTATUSEX)};
  if (::GlobalMemoryStatusEx(&memory)) {
    map[EncodableValue("memory")] = EncodableValue(memory.dwMemoryLoad / 100.0);
  }
  SYSTEM_POWER_STATUS power;
  // 128 means there is no battery, 255 that nobody knows.
  if (::GetSystemPowerStatus(&power) && (power.BatteryFlag & 128) == 0 &&
      power.BatteryLifePercent <= 100) {
    map[EncodableValue("battery")] =
        EncodableValue(power.BatteryLifePercent / 100.0);
    map[EncodableValue("charging")] = EncodableValue(power.ACLineStatus == 1);
  }
  return EncodableValue(map);
}

void HomescreenNative::Handle(
    const flutter::MethodCall<EncodableValue>& call, Result result) {
  const std::string& method = call.method_name();
  const EncodableValue* arguments = call.arguments();
  if (!shell_) {
    shell_ = std::make_unique<HomescreenWorker>(COINIT_APARTMENTTHREADED);
    media_ = std::make_unique<HomescreenWorker>(COINIT_MULTITHREADED);
  }

  if (method == "media") {
    const std::string cover = StringOf(arguments, "coverKey");
    Answer(media_.get(), std::move(result), [cover] { return ReadMedia(cover); });
  } else if (method == "controlMedia") {
    const std::string action = StringOf(arguments, "action");
    const double position = DoubleOf(arguments, "position");
    Answer(media_.get(), std::move(result), [action, position] {
      ControlMedia(action, position);
      return EncodableValue();
    });
  } else if (method == "volume") {
    Answer(media_.get(), std::move(result), [] { return ReadVolume(); });
  } else if (method == "setVolume") {
    const double level = DoubleOf(arguments, "level");
    Answer(media_.get(), std::move(result), [level] {
      SetVolume(level);
      return EncodableValue();
    });
  } else if (method == "apps") {
    Answer(shell_.get(), std::move(result), [] { return ListApps(); });
  } else if (method == "icon") {
    const std::string target = StringOf(arguments, "target");
    Answer(shell_.get(), std::move(result),
           [target] { return ReadIcon(target, 256); });
  } else if (method == "windows") {
    Answer(shell_.get(), std::move(result), [] { return ListWindows(); });
  } else if (method == "system") {
    result->Success(System());
  } else if (method == "hideDesktopIcons") {
    const bool hide = BoolOf(arguments, "hide");
    if (hide || icons_hidden_) ShowDesktopIcons(!hide);
    icons_hidden_ = hide;
    result->Success();
  } else if (method == "hideTaskbar") {
    // |ours| says luma already changed it, in case it never got to undo that.
    const bool hide = BoolOf(arguments, "hide");
    if (BoolOf(arguments, "ours")) taskbar_changed_ = true;
    if (hide && !TaskbarHidesItself()) {
      LetTaskbarHide(true);
      taskbar_changed_ = true;
    } else if (!hide && taskbar_changed_) {
      LetTaskbarHide(false);
      taskbar_changed_ = false;
    }
    // It also hides itself while it is gone, or Windows keeps its room free.
    RemoveTaskbar(BoolOf(arguments, "remove"));
    result->Success(EncodableValue(taskbar_changed_));
  } else {
    result->NotImplemented();
  }
}
