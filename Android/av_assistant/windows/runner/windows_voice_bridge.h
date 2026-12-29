#ifndef RUNNER_WINDOWS_VOICE_BRIDGE_H_
#define RUNNER_WINDOWS_VOICE_BRIDGE_H_

#include <flutter/binary_messenger.h>

void RegisterWindowsVoice(flutter::BinaryMessenger* messenger);
void ShutdownWindowsVoice();

#endif  // RUNNER_WINDOWS_VOICE_BRIDGE_H_
