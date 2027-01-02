#include "plugin_shortcuts.h"

#include <flutter/standard_method_codec.h>
#include <propkey.h>
#include <propsys.h>
#include <propvarutil.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <algorithm>
#include <filesystem>
#include <system_error>
#include <thread>

#include "taskbar_pin.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;

constexpr char kOpenPluginArgument[] = "--open-plugin=";
constexpr char kPinPluginArgument[] = "--pin-plugin=";
constexpr UINT kAnswerMessage = WM_APP + 4;
constexpr DWORD kPinHelperMs = 150000;
constexpr ULONG_PTR kOpenPluginData = 0x6C756D61;
constexpr size_t kMaxIdLength = 64;

// The list of pinned items behind the taskbar. Windows has no documented way
// for an unpackaged program to pin a shortcut before 2026; this is the interface
// Chromium and Firefox used. Newer versions answer that it worked and do
// nothing, so it only comes after RequestTaskbarPin, and whoever calls it looks
// whether the pin is really there afterwards.
constexpr GUID kTaskbandPin = {
    0x90aa3a4e,
    0x1cba,
    0x4233,
    {0xb8, 0xbb, 0x53, 0x57, 0x73, 0xd4, 0x84, 0x49}};
constexpr int kModifyCallerExplorer = 4;

MIDL_INTERFACE("0DD79AE2-D156-45D4-9EEB-3B549769E940")
IPinnedList3 : public IUnknown {
 public:
  virtual HRESULT STDMETHODCALLTYPE EnumObjects() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetPinnableInfo() = 0;
  virtual HRESULT STDMETHODCALLTYPE IsPinnable() = 0;
  virtual HRESULT STDMETHODCALLTYPE Resolve() = 0;
  virtual HRESULT STDMETHODCALLTYPE LegacyModify() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetChangeCount() = 0;
  virtual HRESULT STDMETHODCALLTYPE IsPinned(PCIDLIST_ABSOLUTE) = 0;
  virtual HRESULT STDMETHODCALLTYPE GetPinnedItem() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetAppIDForPinnedItem() = 0;
  virtual HRESULT STDMETHODCALLTYPE ItemChangeNotify() = 0;
  virtual HRESULT STDMETHODCALLTYPE UpdateForRemovedItemsAsNecessary() = 0;
  virtual HRESULT STDMETHODCALLTYPE PinShellLink() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetPinnedItemForAppID() = 0;
  virtual HRESULT STDMETHODCALLTYPE Modify(PCIDLIST_ABSOLUTE unpin,
                                           PCIDLIST_ABSOLUTE pin,
                                           int caller) = 0;
};

struct PendingAnswer {
  std::unique_ptr<flutter::MethodResult<EncodableValue>> result;
  EncodableValue value;
};

struct PluginLink {
  std::string id;
  std::filesystem::path path;
};

bool IsPluginId(const std::string& id) {
  return !id.empty() && id.size() <= kMaxIdLength &&
         std::all_of(id.begin(), id.end(), [](char c) {
           return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
                  c == ':' || c == '-' || c == '_';
         });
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

std::string StringOf(const EncodableValue* arguments, const char* key) {
  const auto* map =
      arguments == nullptr ? nullptr : std::get_if<EncodableMap>(arguments);
  if (map == nullptr) return std::string();
  const auto found = map->find(EncodableValue(key));
  if (found == map->end()) return std::string();
  const auto* text = std::get_if<std::string>(&found->second);
  return text == nullptr ? std::string() : *text;
}

std::filesystem::path KnownFolder(REFKNOWNFOLDERID id) {
  PWSTR path = nullptr;
  std::filesystem::path result;
  if (SUCCEEDED(::SHGetKnownFolderPath(id, 0, nullptr, &path))) result = path;
  ::CoTaskMemFree(path);
  return result;
}

std::filesystem::path DesktopFolder() { return KnownFolder(FOLDERID_Desktop); }

std::filesystem::path TaskbarFolder() {
  const auto roaming = KnownFolder(FOLDERID_RoamingAppData);
  if (roaming.empty()) return roaming;
  return roaming / L"Microsoft" / L"Internet Explorer" / L"Quick Launch" /
         L"User Pinned" / L"TaskBar";
}

// Next to luma's own entry. Windows only pins what is in the Start menu, and
// takes the pin away once its entry there is gone.
std::filesystem::path StartMenuFolder() {
  const auto programs = KnownFolder(FOLDERID_Programs);
  return programs.empty() ? programs : programs / L"luma";
}

// All plugin shortcuts start the same program. Without an id of its own
// Windows takes a second one on the taskbar for the first.
std::wstring AppId(const std::string& id) {
  std::string app_id = "Luma.Plugin." + id;
  std::replace(app_id.begin(), app_id.end(), ':', '.');
  return Utf16(app_id);
}

std::string PluginAfter(const std::string& prefix,
                        const std::vector<std::string>& arguments) {
  for (const auto& argument : arguments) {
    if (argument.rfind(prefix, 0) != 0) continue;
    const std::string id = argument.substr(prefix.size());
    if (IsPluginId(id)) return id;
  }
  return std::string();
}

std::wstring ProgramPath() {
  std::wstring path(32768, L'\0');
  const DWORD length = ::GetModuleFileNameW(nullptr, path.data(),
                                            static_cast<DWORD>(path.size()));
  path.resize(length);
  return path;
}

// The plugin |path| opens, or an empty string when it isn't one of luma's.
std::string PluginOfLink(const std::filesystem::path& path) {
  ComPtr<IShellLinkW> link;
  ComPtr<IPersistFile> file;
  if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&link))) ||
      FAILED(link.As(&file)) || FAILED(file->Load(path.c_str(), STGM_READ))) {
    return std::string();
  }
  wchar_t target[MAX_PATH] = {};
  link->GetPath(target, MAX_PATH, nullptr, SLGP_RAWPATH);
  const std::wstring program =
      std::filesystem::path(ProgramPath()).filename().wstring();
  if (_wcsicmp(std::filesystem::path(target).filename().c_str(),
               program.c_str()) != 0) {
    return std::string();
  }
  wchar_t arguments[256] = {};
  link->GetArguments(arguments, 256);
  std::string text;
  for (const wchar_t* c = arguments; *c != L'\0'; ++c) {
    if (*c > 127) return std::string();
    text.push_back(static_cast<char>(*c));
  }
  return PluginFromArguments({text});
}

std::vector<PluginLink> LinksIn(const std::filesystem::path& folder) {
  std::vector<PluginLink> links;
  if (folder.empty()) return links;
  std::error_code error;
  for (std::filesystem::directory_iterator it(folder, error), end;
       !error && it != end; it.increment(error)) {
    if (_wcsicmp(it->path().extension().c_str(), L".lnk") != 0) continue;
    std::string id = PluginOfLink(it->path());
    if (!id.empty()) links.push_back({std::move(id), it->path()});
  }
  return links;
}

bool HasLink(const std::filesystem::path& folder, const std::string& id) {
  const auto links = LinksIn(folder);
  return std::any_of(links.begin(), links.end(),
                     [&](const PluginLink& link) { return link.id == id; });
}

EncodableValue IdsIn(const std::filesystem::path& folder) {
  EncodableList ids;
  for (const auto& link : LinksIn(folder)) ids.emplace_back(link.id);
  return EncodableValue(std::move(ids));
}

bool SaveLink(const std::filesystem::path& path, const std::string& id,
              const std::wstring& name, const std::wstring& icon) {
  ComPtr<IShellLinkW> link;
  ComPtr<IPropertyStore> properties;
  ComPtr<IPersistFile> file;
  if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&link))) ||
      FAILED(link.As(&properties)) || FAILED(link.As(&file))) {
    return false;
  }
  const std::wstring program = ProgramPath();
  if (FAILED(link->SetPath(program.c_str())) ||
      FAILED(link->SetArguments(Utf16(kOpenPluginArgument + id).c_str()))) {
    return false;
  }
  link->SetWorkingDirectory(
      std::filesystem::path(program).parent_path().c_str());
  link->SetDescription(name.c_str());
  if (!icon.empty()) link->SetIconLocation(icon.c_str(), 0);

  PROPVARIANT value;
  if (SUCCEEDED(::InitPropVariantFromString(AppId(id).c_str(), &value))) {
    properties->SetValue(PKEY_AppUserModel_ID, value);
    properties->Commit();
    ::PropVariantClear(&value);
  }
  return SUCCEEDED(file->Save(path.c_str(), TRUE));
}

std::wstring FileName(const std::string& name) {
  std::wstring result = Utf16(name);
  for (wchar_t& c : result) {
    if (c < 32 || wcschr(L"<>:\"/\\|?*", c) != nullptr) c = L' ';
  }
  while (!result.empty() && (result.back() == L' ' || result.back() == L'.')) {
    result.pop_back();
  }
  return result.empty() ? L"luma" : result.substr(0, 80);
}

// Never the name of a file that is there: it may be the user's own.
std::filesystem::path FreePath(const std::filesystem::path& folder,
                               const std::wstring& name) {
  std::error_code error;
  auto path = folder / (name + L".lnk");
  for (int i = 2; std::filesystem::exists(path, error); ++i) {
    path = folder / (name + L" (" + std::to_wstring(i) + L").lnk");
  }
  return path;
}

bool AddToDesktop(const std::string& id, const std::string& name,
                  const std::string& icon) {
  const auto folder = DesktopFolder();
  if (folder.empty()) return false;
  if (HasLink(folder, id)) return true;
  const auto path = FreePath(folder, FileName(name));
  if (!SaveLink(path, id, Utf16(name), Utf16(icon))) return false;
  ::SHChangeNotify(SHCNE_CREATE, SHCNF_PATHW, path.c_str(), nullptr);
  return true;
}

bool RemoveLinks(const std::filesystem::path& folder, const std::string& id) {
  bool removed = true;
  for (const auto& link : LinksIn(folder)) {
    if (link.id != id) continue;
    std::error_code error;
    if (std::filesystem::remove(link.path, error)) {
      ::SHChangeNotify(SHCNE_DELETE, SHCNF_PATHW, link.path.c_str(), nullptr);
    } else {
      removed = false;
    }
  }
  return removed;
}

void ModifyPins(const std::filesystem::path& path, bool pin) {
  ComPtr<IPinnedList3> pins;
  if (FAILED(::CoCreateInstance(kTaskbandPin, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&pins)))) {
    return;
  }
  PIDLIST_ABSOLUTE item = nullptr;
  if (FAILED(::SHParseDisplayName(path.c_str(), nullptr, &item, 0, nullptr))) {
    return;
  }
  pins->Modify(pin ? nullptr : item, pin ? item : nullptr,
               kModifyCallerExplorer);
  ::CoTaskMemFree(item);
}

// Where the shortcut that gets pinned is kept: a folder for each plugin, so
// the file can carry the plugin's plain name.
std::filesystem::path KeptLink(const std::string& folder,
                               const std::string& name) {
  return std::filesystem::path(Utf16(folder)) / (FileName(name) + L".lnk");
}

// Explorer changes the taskbar's folder a moment later.
bool WaitForPin(const std::string& id, bool pinned) {
  for (int i = 0; i < 25; ++i) {
    if (HasLink(TaskbarFolder(), id) == pinned) return true;
    ::Sleep(200);
  }
  return false;
}

TaskbarPin AskInHelper(const std::string& id) {
  const std::wstring program = ProgramPath();
  std::wstring command =
      L"\"" + program + L"\" " + Utf16(kPinPluginArgument + id);
  STARTUPINFOW startup = {sizeof(STARTUPINFOW)};
  PROCESS_INFORMATION process = {};
  if (!::CreateProcessW(program.c_str(), command.data(), nullptr, nullptr,
                        FALSE, 0, nullptr, nullptr, &startup, &process)) {
    return TaskbarPin::kUnavailable;
  }
  ::AllowSetForegroundWindow(process.dwProcessId);
  DWORD code = static_cast<DWORD>(TaskbarPin::kUnavailable);
  if (::WaitForSingleObject(process.hProcess, kPinHelperMs) == WAIT_OBJECT_0) {
    ::GetExitCodeProcess(process.hProcess, &code);
  } else {
    ::TerminateProcess(process.hProcess, code);
  }
  ::CloseHandle(process.hThread);
  ::CloseHandle(process.hProcess);
  if (code == static_cast<DWORD>(TaskbarPin::kPinned)) {
    return TaskbarPin::kPinned;
  }
  return code == static_cast<DWORD>(TaskbarPin::kDeclined)
             ? TaskbarPin::kDeclined
             : TaskbarPin::kUnavailable;
}

// "done", "declined" when the user said no to Windows, or "failed".
std::string PinToTaskbar(const std::string& id, const std::string& name,
                         const std::string& icon, const std::string& folder) {
  if (HasLink(TaskbarFolder(), id)) return "done";
  const auto kept = KeptLink(folder, name);
  if (!SaveLink(kept, id, Utf16(name), Utf16(icon))) return "failed";

  const auto menu = StartMenuFolder();
  if (!menu.empty()) {
    std::error_code error;
    std::filesystem::create_directories(menu, error);
    RemoveLinks(menu, id);
    const auto entry = FreePath(menu, FileName(name));
    if (SaveLink(entry, id, Utf16(name), Utf16(icon))) {
      ::SHChangeNotify(SHCNE_CREATE, SHCNF_PATHW, entry.c_str(), nullptr);
      const TaskbarPin answer = AskInHelper(id);
      if (answer == TaskbarPin::kPinned) {
        return WaitForPin(id, true) ? "done" : "failed";
      }
      RemoveLinks(menu, id);
      if (answer == TaskbarPin::kDeclined) return "declined";
    }
  }
  ModifyPins(kept, true);
  return HasLink(TaskbarFolder(), id) ? "done" : "failed";
}

bool UnpinFromTaskbar(const std::string& id) {
  const bool had_entry = HasLink(StartMenuFolder(), id);
  RemoveLinks(StartMenuFolder(), id);
  if (had_entry && WaitForPin(id, false)) return true;
  for (const auto& link : LinksIn(TaskbarFolder())) {
    if (link.id == id) ModifyPins(link.path, false);
  }
  return !HasLink(TaskbarFolder(), id);
}

bool ShowInExplorer(const std::filesystem::path& path) {
  PIDLIST_ABSOLUTE item = nullptr;
  if (FAILED(::SHParseDisplayName(path.c_str(), nullptr, &item, 0, nullptr))) {
    return false;
  }
  const HRESULT shown = ::SHOpenFolderAndSelectItems(item, 0, nullptr, 0);
  ::CoTaskMemFree(item);
  return SUCCEEDED(shown);
}

}  // namespace

std::string PluginFromArguments(const std::vector<std::string>& arguments) {
  return PluginAfter(kOpenPluginArgument, arguments);
}

std::string PinFromArguments(const std::vector<std::string>& arguments) {
  return PluginAfter(kPinPluginArgument, arguments);
}

int AskToPin(const std::string& plugin_id) {
  return static_cast<int>(RequestTaskbarPin(AppId(plugin_id)));
}

void SendPluginToWindow(HWND window, const std::string& plugin_id) {
  COPYDATASTRUCT data = {};
  data.dwData = kOpenPluginData;
  data.cbData = static_cast<DWORD>(plugin_id.size());
  data.lpData = const_cast<char*>(plugin_id.data());
  DWORD_PTR answer = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                        reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                        5000, &answer);
}

void RemoveAllPluginShortcuts() {
  for (const auto& link : LinksIn(TaskbarFolder())) UnpinFromTaskbar(link.id);
  for (const auto& folder : {StartMenuFolder(), DesktopFolder()}) {
    for (const auto& link : LinksIn(folder)) RemoveLinks(folder, link.id);
  }
}

PluginShortcuts::PluginShortcuts(flutter::BinaryMessenger* messenger,
                                 HWND window,
                                 std::string launch_plugin)
    : window_(window), launch_plugin_(std::move(launch_plugin)) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "luma/shortcuts",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "takeLaunchPlugin") {
      dart_ready_ = true;
      result->Success(launch_plugin_.empty() ? EncodableValue()
                                             : EncodableValue(launch_plugin_));
      launch_plugin_.clear();
      return;
    }
    if (method == "list") {
      result->Success(EncodableValue(EncodableMap{
          {EncodableValue("desktop"), IdsIn(DesktopFolder())},
          {EncodableValue("taskbar"), IdsIn(TaskbarFolder())},
      }));
      return;
    }
    const std::string id = StringOf(call.arguments(), "id");
    const std::string name = StringOf(call.arguments(), "name");
    const std::string icon = StringOf(call.arguments(), "icon");
    const std::string folder = StringOf(call.arguments(), "folder");
    if (!IsPluginId(id)) {
      result->Error("bad_id", "Not a plugin id");
    } else if (method == "addDesktop") {
      result->Success(EncodableValue(AddToDesktop(id, name, icon)));
    } else if (method == "removeDesktop") {
      result->Success(EncodableValue(RemoveLinks(DesktopFolder(), id)));
    } else if (method == "addTaskbar") {
      Answer(std::move(result), [id, name, icon, folder] {
        return EncodableValue(PinToTaskbar(id, name, icon, folder));
      });
    } else if (method == "removeTaskbar") {
      Answer(std::move(result),
             [id] { return EncodableValue(UnpinFromTaskbar(id)); });
    } else if (method == "showForTaskbar") {
      result->Success(EncodableValue(ShowInExplorer(KeptLink(folder, name))));
    } else {
      result->NotImplemented();
    }
  });
}

PluginShortcuts::~PluginShortcuts() { channel_->SetMethodCallHandler(nullptr); }

void PluginShortcuts::Answer(Result result,
                             std::function<EncodableValue()> job) {
  std::thread([window = window_, job = std::move(job),
               result = std::move(result)]() mutable {
    auto answer = std::make_unique<PendingAnswer>();
    answer->result = std::move(result);
    if (SUCCEEDED(::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) {
      answer->value = job();
      ::CoUninitialize();
    }
    // Channels may only be answered on the window's own thread.
    if (::PostMessageW(window, kAnswerMessage, 0,
                       reinterpret_cast<LPARAM>(answer.get()))) {
      answer.release();
    }
  }).detach();
}

bool PluginShortcuts::HandleMessage(UINT message, WPARAM wparam,
                                    LPARAM lparam) {
  if (message == kAnswerMessage) {
    const std::unique_ptr<PendingAnswer> answer(
        reinterpret_cast<PendingAnswer*>(lparam));
    answer->result->Success(answer->value);
    return true;
  }
  if (message != WM_COPYDATA) return false;
  const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
  if (data == nullptr || data->dwData != kOpenPluginData ||
      data->lpData == nullptr || data->cbData > kMaxIdLength) {
    return false;
  }
  const std::string id(static_cast<const char*>(data->lpData), data->cbData);
  if (!IsPluginId(id)) return false;
  if (dart_ready_) {
    channel_->InvokeMethod("openPlugin", std::make_unique<EncodableValue>(id));
  } else {
    launch_plugin_ = id;
  }
  return true;
}
