#ifndef RUNNER_PLUGIN_SHORTCUTS_H_
#define RUNNER_PLUGIN_SHORTCUTS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <string>
#include <vector>

// The plugin a shortcut asks for in |arguments|, or an empty string.
std::string PluginFromArguments(const std::vector<std::string>& arguments);

// Hands |plugin_id| to the luma that is already running in |window|.
void SendPluginToWindow(HWND window, const std::string& plugin_id);

// Takes every plugin shortcut off the desktop and the taskbar, for when luma
// is uninstalled. Needs COM.
void RemoveAllPluginShortcuts();

// Shortcuts that open luma on one plugin ("luma/shortcuts").
//
// The .lnk files themselves are the record: a shortcut the user renamed is
// still found by its argument, and one they deleted is simply gone.
class PluginShortcuts {
 public:
  PluginShortcuts(flutter::BinaryMessenger* messenger,
                  std::string launch_plugin);
  ~PluginShortcuts();

  // Returns true when |message| brought a plugin from a second luma.exe.
  bool HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  // Waits here until Dart has asked for it.
  std::string launch_plugin_;
  bool dart_ready_ = false;
};

#endif  // RUNNER_PLUGIN_SHORTCUTS_H_
