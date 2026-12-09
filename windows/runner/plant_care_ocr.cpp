#include <objbase.h>

#include <algorithm>
#include <cstdint>
#include <cstring>

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

namespace {

using winrt::Windows::Globalization::Language;
using namespace winrt::Windows::Graphics::Imaging;
using winrt::Windows::Media::Ocr::OcrEngine;
using winrt::Windows::Storage::FileAccessMode;
using winrt::Windows::Storage::StorageFile;

class WinRtApartment {
 public:
  WinRtApartment() { winrt::init_apartment(); }
  ~WinRtApartment() { winrt::uninit_apartment(); }
};

OcrEngine ChooseEngine(const wchar_t* language_tag) {
  if (*language_tag != L'\0') {
    const Language requested(language_tag);
    auto engine = OcrEngine::TryCreateFromLanguage(requested);
    if (engine) return engine;
  }
  auto engine = OcrEngine::TryCreateFromUserProfileLanguages();
  if (engine) return engine;
  const auto installed = OcrEngine::AvailableRecognizerLanguages();
  if (installed.Size() > 0) {
    return OcrEngine::TryCreateFromLanguage(installed.GetAt(0));
  }
  return nullptr;
}

winrt::hstring Recognize(const wchar_t* path, const OcrEngine& engine) {
  const auto file = StorageFile::GetFileFromPathAsync(path).get();
  const auto stream = file.OpenAsync(FileAccessMode::Read).get();
  const auto decoder = BitmapDecoder::CreateAsync(stream).get();
  const auto max_dimension = OcrEngine::MaxImageDimension();
  const auto width = decoder.PixelWidth();
  const auto height = decoder.PixelHeight();
  const auto longest_dimension = std::max(width, height);
  BitmapTransform transform;
  if (longest_dimension > max_dimension) {
    const auto scaled = [=](std::uint32_t dimension) {
      const auto size = static_cast<std::uint64_t>(dimension) * max_dimension;
      return std::max(1u, static_cast<std::uint32_t>(size / longest_dimension));
    };
    transform.ScaledWidth(scaled(width));
    transform.ScaledHeight(scaled(height));
  }
  const auto bitmap =
      decoder
          .GetSoftwareBitmapAsync(BitmapPixelFormat::Bgra8,
                                  BitmapAlphaMode::Ignore, transform,
                                  ExifOrientationMode::RespectExifOrientation,
                                  ColorManagementMode::DoNotColorManage)
          .get();
  return engine.RecognizeAsync(bitmap).get().Text();
}

}

// Called on a Dart worker isolate. The caller frees the returned UTF-16 text
// with CoTaskMemFree. Null reports an unreadable image or unavailable OCR.
extern "C" __declspec(dllexport) wchar_t* PlantCareRecognizeLabel(
    const wchar_t* path, const wchar_t* language_tag) {
  try {
    const WinRtApartment apartment;
    const auto engine = ChooseEngine(language_tag);
    if (!engine) return nullptr;
    const auto text = Recognize(path, engine);
    const auto bytes = (static_cast<size_t>(text.size()) + 1) * sizeof(wchar_t);
    const auto result = static_cast<wchar_t*>(CoTaskMemAlloc(bytes));
    if (result != nullptr) std::memcpy(result, text.c_str(), bytes);
    return result;
  } catch (...) {
    return nullptr;
  }
}
