#include "default_microphone.h"

#include <windows.h>

#include <flutter/standard_method_codec.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;

// Windows has no documented way to choose the default device. This is the
// interface its own Sound settings use, unchanged since Windows 7. Only the
// order of the methods matters; those luma doesn't call have no arguments.
MIDL_INTERFACE("f8679f50-850a-41cf-9c72-430f290290c8")
IPolicyConfig : public IUnknown {
 public:
  virtual HRESULT STDMETHODCALLTYPE GetMixFormat() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetDeviceFormat() = 0;
  virtual HRESULT STDMETHODCALLTYPE ResetDeviceFormat() = 0;
  virtual HRESULT STDMETHODCALLTYPE SetDeviceFormat() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetProcessingPeriod() = 0;
  virtual HRESULT STDMETHODCALLTYPE SetProcessingPeriod() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetShareMode() = 0;
  virtual HRESULT STDMETHODCALLTYPE SetShareMode() = 0;
  virtual HRESULT STDMETHODCALLTYPE GetPropertyValue() = 0;
  virtual HRESULT STDMETHODCALLTYPE SetPropertyValue() = 0;
  virtual HRESULT STDMETHODCALLTYPE SetDefaultEndpoint(PCWSTR id,
                                                       ERole role) = 0;
};

constexpr CLSID kPolicyConfigClient = {
    0x870af99c, 0x171d, 0x4f9e, {0xaf, 0x0d, 0xe6, 0x3d, 0xf4, 0x0c, 0x2b, 0xc9}};

DefaultMicrophone::Defaults ReadDefaults() {
  DefaultMicrophone::Defaults ids;
  ComPtr<IMMDeviceEnumerator> enumerator;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&enumerator)))) {
    return ids;
  }
  for (size_t role = 0; role < ids.size(); role++) {
    ComPtr<IMMDevice> device;
    LPWSTR id = nullptr;
    if (SUCCEEDED(enumerator->GetDefaultAudioEndpoint(
            eCapture, static_cast<ERole>(role), &device)) &&
        SUCCEEDED(device->GetId(&id))) {
      ids[role] = id;
      CoTaskMemFree(id);
    }
  }
  return ids;
}

bool SetDefault(const std::wstring& id, size_t role) {
  if (id.empty()) return false;
  ComPtr<IPolicyConfig> policy;
  return SUCCEEDED(CoCreateInstance(kPolicyConfigClient, nullptr, CLSCTX_ALL,
                                    IID_PPV_ARGS(&policy))) &&
         SUCCEEDED(
             policy->SetDefaultEndpoint(id.c_str(), static_cast<ERole>(role)));
}

std::wstring Wide(const std::string& text) {
  const int size = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                       static_cast<int>(text.size()), nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                      wide.data(), size);
  return wide;
}

const EncodableValue* Find(const EncodableValue* arguments, const char* key) {
  const auto* map = std::get_if<EncodableMap>(arguments);
  if (map == nullptr) return nullptr;
  const auto it = map->find(EncodableValue(key));
  return it == map->end() ? nullptr : &it->second;
}

}  // namespace

DefaultMicrophone::DefaultMicrophone(flutter::BinaryMessenger* messenger)
    : channel_(
          std::make_unique<flutter::MethodChannel<EncodableValue>>(
              messenger, "luma/microphone",
              &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "defaults") {
      EncodableList ids;
      for (const std::wstring& id : ReadDefaults()) {
        ids.push_back(EncodableValue(Utf8FromUtf16(id.c_str())));
      }
      result->Success(EncodableValue(ids));
      return;
    }
    if (method == "giveBack") {
      GiveBack();
      result->Success();
      return;
    }
    // "take" makes |id| the default. "recover" only remembers that an
    // earlier luma did, and then undoes it.
    if (method != "take" && method != "recover") {
      result->NotImplemented();
      return;
    }
    const EncodableValue* id = Find(call.arguments(), "id");
    const EncodableValue* previous = Find(call.arguments(), "previous");
    const auto* id_text = id ? std::get_if<std::string>(id) : nullptr;
    const auto* list = previous ? std::get_if<EncodableList>(previous) : nullptr;
    if (id_text == nullptr || id_text->empty() || list == nullptr ||
        list->size() != previous_.size()) {
      result->Error("bad_arguments", "Expected an id and three previous ids");
      return;
    }
    held_ = Wide(*id_text);
    for (size_t role = 0; role < previous_.size(); role++) {
      const auto* text = std::get_if<std::string>(&(*list)[role]);
      previous_[role] = text ? Wide(*text) : std::wstring();
    }
    if (method == "recover") {
      GiveBack();
      result->Success(EncodableValue(true));
      return;
    }
    bool ok = true;
    for (size_t role = 0; role < previous_.size(); role++) {
      ok = SetDefault(held_, role) && ok;
    }
    if (!ok) GiveBack();
    result->Success(EncodableValue(ok));
  });
}

DefaultMicrophone::~DefaultMicrophone() {
  channel_->SetMethodCallHandler(nullptr);
  GiveBack();
}

void DefaultMicrophone::GiveBack() {
  if (held_.empty()) return;
  const Defaults now = ReadDefaults();
  for (size_t role = 0; role < now.size(); role++) {
    if (now[role] == held_ && previous_[role] != held_) {
      SetDefault(previous_[role], role);
    }
  }
  held_.clear();
}
