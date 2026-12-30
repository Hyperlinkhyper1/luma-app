#ifndef RUNNER_DEFAULT_MICROPHONE_H_
#define RUNNER_DEFAULT_MICROPHONE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <array>
#include <memory>
#include <string>

// Makes luma's microphone the Windows default while Audio Tools runs
// ("luma/microphone"), so games and Discord pick it up by themselves.
//
// It lives here rather than in Dart because the player's own microphone has
// to come back on every way out: without luma running, its microphone is
// silent.
class DefaultMicrophone {
 public:
  // One device id for each of Windows' roles: console, multimedia and
  // communications.
  using Defaults = std::array<std::wstring, 3>;

  explicit DefaultMicrophone(flutter::BinaryMessenger* messenger);
  ~DefaultMicrophone();

  // Puts the previous defaults back, except where the user has since picked
  // another microphone. Does nothing when luma's isn't the default.
  void GiveBack();

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::wstring held_;
  Defaults previous_;
};

#endif  // RUNNER_DEFAULT_MICROPHONE_H_
