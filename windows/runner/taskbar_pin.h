#ifndef RUNNER_TASKBAR_PIN_H_
#define RUNNER_TASKBAR_PIN_H_

#include <windows.h>

#include <string>

enum class TaskbarPin { kPinned = 0, kDeclined = 1, kUnavailable = 2 };

// Has Windows ask the user whether the Start menu entry with |app_id| may be
// pinned to the taskbar. Windows only pins the program that asks, so this runs
// in a luma.exe of its own that takes on that id. Needs a program in front.
TaskbarPin RequestTaskbarPin(const std::wstring& app_id);

#endif  // RUNNER_TASKBAR_PIN_H_
