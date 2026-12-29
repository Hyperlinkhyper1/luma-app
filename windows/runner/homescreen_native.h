#ifndef RUNNER_HOMESCREEN_NATIVE_H_
#define RUNNER_HOMESCREEN_NATIVE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <condition_variable>
#include <functional>
#include <memory>
#include <mutex>
#include <queue>
#include <thread>

// Runs jobs one by one on a thread of its own, with COM ready.
class HomescreenWorker {
 public:
  explicit HomescreenWorker(DWORD apartment);
  ~HomescreenWorker();
  void Add(std::function<void()> job);

 private:
  void Run(DWORD apartment);

  std::mutex mutex_;
  std::condition_variable wake_;
  std::queue<std::function<void()>> jobs_;
  bool stopping_ = false;
  std::thread thread_;
};

// What the Homescreen Editor needs from Windows ("luma/homescreen"): the song
// that is playing, the volume, installed apps, icons, open windows and how
// busy the PC is.
//
// It can also hide the desktop's own icons, and let the Windows taskbar hide
// itself or take it away. All of it is put back when luma quits.
class HomescreenNative {
 public:
  HomescreenNative(flutter::BinaryMessenger* messenger, HWND window);
  ~HomescreenNative();

  // Returns true when |message| was an answer from a worker.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  using Result = std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>;

  void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
              Result result);
  void Answer(HomescreenWorker* worker, Result result,
              std::function<flutter::EncodableValue()> job);
  flutter::EncodableValue System();

  // Takes the Windows taskbar off the main screen, or brings it back.
  void RemoveTaskbar(bool remove);

  HWND window_;
  bool icons_hidden_ = false;
  bool taskbar_changed_ = false;
  bool taskbar_removed_ = false;
  DWORD explorer_ = 0;
  HWINEVENTHOOK taskbar_hook_ = nullptr;
  ULONGLONG last_idle_ = 0;
  ULONGLONG last_total_ = 0;
  std::unique_ptr<HomescreenWorker> shell_;
  std::unique_ptr<HomescreenWorker> media_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_HOMESCREEN_NATIVE_H_
