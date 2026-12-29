#include "windows_voice_bridge.h"

#include <windows.h>
#include <mmsystem.h>

#include <array>
#include <cstdint>
#include <filesystem>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <vosk_api.h>

namespace {
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr uint32_t kSampleRate = 16000;
constexpr size_t kSamplesPerBuffer = 3200;
constexpr size_t kBufferCount = 4;

class VoiceEventStreamHandler : public flutter::StreamHandler<EncodableValue> {
 public:
  std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> OnListenInternal(
      const EncodableValue*,
      std::unique_ptr<flutter::EventSink<EncodableValue>>&& events) override {
    std::lock_guard<std::mutex> lock(mutex_);
    sink_ = std::move(events);
    return nullptr;
  }

  std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> OnCancelInternal(
      const EncodableValue*) override {
    std::lock_guard<std::mutex> lock(mutex_);
    sink_.reset();
    return nullptr;
  }

  void Emit(EncodableMap event) {
    std::lock_guard<std::mutex> lock(mutex_);
    if (sink_) sink_->Success(EncodableValue(std::move(event)));
  }

 private:
  std::mutex mutex_;
  std::unique_ptr<flutter::EventSink<EncodableValue>> sink_;
};

using ModelNewFn = VoskModel* (__cdecl*)(const char*);
using ModelFreeFn = void (__cdecl*)(VoskModel*);
using RecognizerNewFn = VoskRecognizer* (__cdecl*)(VoskModel*, float);
using RecognizerFreeFn = void (__cdecl*)(VoskRecognizer*);
using AcceptWaveformFn = int (__cdecl*)(VoskRecognizer*, const short*, int);
using ResultFn = const char* (__cdecl*)(VoskRecognizer*);
using SetLogLevelFn = void (__cdecl*)(int);

VoiceEventStreamHandler* g_events = nullptr;
HMODULE g_vosk_library = nullptr;
VoskModel* g_model = nullptr;
VoskRecognizer* g_recognizer = nullptr;
ModelNewFn g_model_new = nullptr;
ModelFreeFn g_model_free = nullptr;
RecognizerNewFn g_recognizer_new = nullptr;
RecognizerFreeFn g_recognizer_free = nullptr;
AcceptWaveformFn g_accept_waveform = nullptr;
ResultFn g_result = nullptr;
ResultFn g_partial_result = nullptr;
ResultFn g_final_result = nullptr;
SetLogLevelFn g_set_log_level = nullptr;

std::mutex g_model_mutex;
std::mutex g_capture_mutex;
bool g_listening = false;
HWAVEIN g_wave_in = nullptr;
HANDLE g_audio_event = nullptr;
HANDLE g_stop_event = nullptr;
std::thread g_capture_thread;
std::array<WAVEHDR, kBufferCount> g_headers{};
std::array<std::array<int16_t, kSamplesPerBuffer>, kBufferCount> g_audio_buffers{};
std::string g_committed_text;

void EmitEvent(const std::string& type) {
  if (!g_events) return;
  EncodableMap event;
  event[EncodableValue("type")] = EncodableValue(type);
  g_events->Emit(std::move(event));
}

void EmitEvent(const std::string& type, const std::string& key,
               const std::string& value) {
  if (!g_events) return;
  EncodableMap event;
  event[EncodableValue("type")] = EncodableValue(type);
  event[EncodableValue(key)] = EncodableValue(value);
  g_events->Emit(std::move(event));
}

std::string ToUtf8(const std::wstring& value) {
  if (value.empty()) return {};
  const int count = WideCharToMultiByte(CP_UTF8, 0, value.data(),
      static_cast<int>(value.size()), nullptr, 0, nullptr, nullptr);
  if (count <= 0) return {};
  std::string result(static_cast<size_t>(count), '\0');
  WideCharToMultiByte(CP_UTF8, 0, value.data(),
      static_cast<int>(value.size()), result.data(), count, nullptr, nullptr);
  return result;
}

std::filesystem::path ExecutableDirectory() {
  std::wstring buffer(32768, L'\0');
  const DWORD length = GetModuleFileNameW(nullptr, buffer.data(),
                                          static_cast<DWORD>(buffer.size()));
  if (length == 0 || length >= buffer.size()) return {};
  buffer.resize(length);
  return std::filesystem::path(buffer).parent_path();
}

std::string JsonStringField(const char* json, const char* field) {
  if (!json || !field) return {};
  const std::string source(json);
  const std::string marker = std::string("\"") + field + "\"";
  size_t position = source.find(marker);
  if (position == std::string::npos) return {};
  position = source.find(':', position + marker.size());
  if (position == std::string::npos) return {};
  position = source.find('"', position + 1);
  if (position == std::string::npos) return {};
  ++position;

  std::string value;
  while (position < source.size()) {
    const char current = source[position++];
    if (current == '"') break;
    if (current != '\\') {
      value.push_back(current);
      continue;
    }
    if (position >= source.size()) break;
    const char escaped = source[position++];
    switch (escaped) {
      case '"': value.push_back('"'); break;
      case '\\': value.push_back('\\'); break;
      case '/': value.push_back('/'); break;
      case 'n': value.push_back('\n'); break;
      case 'r': value.push_back('\r'); break;
      case 't': value.push_back('\t'); break;
      default: value.push_back(escaped); break;
    }
  }
  return value;
}

std::string JoinText(const std::string& first, const std::string& second) {
  if (first.empty()) return second;
  if (second.empty()) return first;
  return first + " " + second;
}

void EmitRecognizedText(const std::string& type, const std::string& text) {
  if (!text.empty()) EmitEvent(type, "text", text);
}

bool LoadVoskRuntime(std::string* error) {
  if (g_vosk_library) return true;
  const auto dll_path = ExecutableDirectory() / L"libvosk.dll";
  g_vosk_library = LoadLibraryExW(dll_path.c_str(), nullptr,
                                  LOAD_WITH_ALTERED_SEARCH_PATH);
  if (!g_vosk_library) {
    *error = "Vosk runtime DLL could not be loaded from the application folder.";
    return false;
  }

  g_model_new = reinterpret_cast<ModelNewFn>(GetProcAddress(g_vosk_library, "vosk_model_new"));
  g_model_free = reinterpret_cast<ModelFreeFn>(GetProcAddress(g_vosk_library, "vosk_model_free"));
  g_recognizer_new = reinterpret_cast<RecognizerNewFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_new"));
  g_recognizer_free = reinterpret_cast<RecognizerFreeFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_free"));
  g_accept_waveform = reinterpret_cast<AcceptWaveformFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_accept_waveform_s"));
  g_result = reinterpret_cast<ResultFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_result"));
  g_partial_result = reinterpret_cast<ResultFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_partial_result"));
  g_final_result = reinterpret_cast<ResultFn>(GetProcAddress(g_vosk_library, "vosk_recognizer_final_result"));
  g_set_log_level = reinterpret_cast<SetLogLevelFn>(GetProcAddress(g_vosk_library, "vosk_set_log_level"));

  if (!g_model_new || !g_model_free || !g_recognizer_new ||
      !g_recognizer_free || !g_accept_waveform || !g_result ||
      !g_partial_result || !g_final_result) {
    *error = "The Vosk runtime is missing one or more required API functions.";
    FreeLibrary(g_vosk_library);
    g_vosk_library = nullptr;
    return false;
  }
  if (g_set_log_level) g_set_log_level(-1);
  return true;
}

void ReleaseRecognizer() {
  if (g_recognizer && g_recognizer_free) g_recognizer_free(g_recognizer);
  g_recognizer = nullptr;
  g_committed_text.clear();
}

bool InitializeModels(std::string* error) {
  std::lock_guard<std::mutex> lock(g_model_mutex);
  if (g_model) return true;
  EmitEvent("model_loading");

  if (!LoadVoskRuntime(error)) return false;
  const auto model_dir = ExecutableDirectory() / L"models" / L"vosk-model-small-fa-0.42";
  if (!std::filesystem::exists(model_dir / L"am" / L"final.mdl") ||
      !std::filesystem::exists(model_dir / L"graph" / L"HCLr.fst")) {
    *error = "The Persian Vosk model is missing. Build the Windows app with the official model archive present in Android/app/src/main/assets.";
    return false;
  }

  const std::string model_path = ToUtf8(model_dir.wstring());
  g_model = g_model_new(model_path.c_str());
  if (!g_model) {
    *error = "Vosk could not load the Persian speech model.";
    return false;
  }
  EmitEvent("model_ready");
  return true;
}

std::string WaveError(MMRESULT code) {
  wchar_t message[256] = {};
  if (waveInGetErrorTextW(code, message, 256) == MMSYSERR_NOERROR) {
    return ToUtf8(message);
  }
  return "Windows microphone capture error " + std::to_string(code);
}

void ProcessAudio(const int16_t* samples, size_t count) {
  if (!samples || count == 0 || !g_recognizer || !g_accept_waveform) return;
  const int accepted = g_accept_waveform(
      g_recognizer, reinterpret_cast<const short*>(samples),
      static_cast<int>(count));
  if (accepted < 0) {
    EmitEvent("error", "message", "Vosk failed while processing microphone audio.");
    return;
  }

  const char* json = accepted == 1 ? g_result(g_recognizer)
                                   : g_partial_result(g_recognizer);
  const std::string text = JsonStringField(json, accepted == 1 ? "text" : "partial");
  if (accepted == 1) {
    g_committed_text = JoinText(g_committed_text, text);
    EmitRecognizedText("partial", g_committed_text);
  } else {
    EmitRecognizedText("partial", JoinText(g_committed_text, text));
  }
}

void CaptureLoop() {
  HANDLE handles[2] = {g_stop_event, g_audio_event};
  while (true) {
    const DWORD wait = WaitForMultipleObjects(2, handles, FALSE, INFINITE);
    if (wait == WAIT_OBJECT_0) break;
    if (wait != WAIT_OBJECT_0 + 1) continue;

    for (auto& header : g_headers) {
      if ((header.dwFlags & WHDR_DONE) == 0) continue;
      const size_t sample_count =
          static_cast<size_t>(header.dwBytesRecorded / sizeof(int16_t));
      if (sample_count > 0) {
        ProcessAudio(reinterpret_cast<const int16_t*>(header.lpData), sample_count);
      }
      header.dwBytesRecorded = 0;
      header.dwFlags = 0;
      const MMRESULT queued = waveInAddBuffer(g_wave_in, &header, sizeof(WAVEHDR));
      if (queued != MMSYSERR_NOERROR) {
        EmitEvent("error", "message", WaveError(queued));
        return;
      }
    }
  }
}

void FinishSession() {
  if (g_recognizer && g_final_result) {
    const std::string tail = JsonStringField(g_final_result(g_recognizer), "text");
    g_committed_text = JoinText(g_committed_text, tail);
    EmitRecognizedText("result", g_committed_text);
  }
  ReleaseRecognizer();
}

bool StartCapture(std::string* error) {
  std::lock_guard<std::mutex> lock(g_capture_mutex);
  if (g_listening) return true;
  if (!g_model || !g_recognizer_new) {
    *error = "The Persian offline speech model is not initialized.";
    return false;
  }
  if (waveInGetNumDevs() == 0) {
    *error = "No Windows microphone input device is available.";
    return false;
  }

  ReleaseRecognizer();
  g_recognizer = g_recognizer_new(g_model, static_cast<float>(kSampleRate));
  if (!g_recognizer) {
    *error = "Vosk could not create a Persian recognition session.";
    return false;
  }

  g_audio_event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  g_stop_event = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!g_audio_event || !g_stop_event) {
    *error = "Windows could not create microphone capture events.";
    if (g_audio_event) CloseHandle(g_audio_event);
    if (g_stop_event) CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    ReleaseRecognizer();
    return false;
  }

  WAVEFORMATEX format = {};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = 1;
  format.nSamplesPerSec = kSampleRate;
  format.wBitsPerSample = 16;
  format.nBlockAlign = static_cast<WORD>(format.nChannels * format.wBitsPerSample / 8);
  format.nAvgBytesPerSec = kSampleRate * format.nBlockAlign;

  MMRESULT result = waveInOpen(&g_wave_in, WAVE_MAPPER, &format,
      reinterpret_cast<DWORD_PTR>(g_audio_event), 0, CALLBACK_EVENT);
  if (result != MMSYSERR_NOERROR) {
    *error = "Windows could not open the microphone: " + WaveError(result);
    CloseHandle(g_audio_event);
    CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    g_wave_in = nullptr;
    ReleaseRecognizer();
    return false;
  }

  for (size_t i = 0; i < kBufferCount; ++i) {
    auto& header = g_headers[i];
    header = {};
    header.lpData = reinterpret_cast<LPSTR>(g_audio_buffers[i].data());
    header.dwBufferLength = static_cast<DWORD>(g_audio_buffers[i].size() * sizeof(int16_t));
    result = waveInPrepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
    if (result == MMSYSERR_NOERROR) result = waveInAddBuffer(g_wave_in, &header, sizeof(WAVEHDR));
    if (result != MMSYSERR_NOERROR) {
      *error = "Windows could not prepare microphone buffers: " + WaveError(result);
      waveInReset(g_wave_in);
      for (auto& prepared : g_headers) {
        if (prepared.dwFlags & WHDR_PREPARED) waveInUnprepareHeader(g_wave_in, &prepared, sizeof(WAVEHDR));
      }
      waveInClose(g_wave_in);
      g_wave_in = nullptr;
      CloseHandle(g_audio_event);
      CloseHandle(g_stop_event);
      g_audio_event = nullptr;
      g_stop_event = nullptr;
      ReleaseRecognizer();
      return false;
    }
  }

  result = waveInStart(g_wave_in);
  if (result != MMSYSERR_NOERROR) {
    *error = "Windows could not start microphone capture: " + WaveError(result);
    waveInReset(g_wave_in);
    for (auto& header : g_headers) {
      if (header.dwFlags & WHDR_PREPARED) waveInUnprepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
    }
    waveInClose(g_wave_in);
    g_wave_in = nullptr;
    CloseHandle(g_audio_event);
    CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    ReleaseRecognizer();
    return false;
  }

  g_listening = true;
  g_capture_thread = std::thread(CaptureLoop);
  EmitEvent("listening");
  return true;
}

void StopCapture() {
  std::lock_guard<std::mutex> lock(g_capture_mutex);
  if (!g_listening) {
    ReleaseRecognizer();
    return;
  }
  g_listening = false;
  if (g_wave_in) waveInStop(g_wave_in);
  if (g_stop_event) SetEvent(g_stop_event);
  if (g_capture_thread.joinable()) g_capture_thread.join();

  if (g_wave_in) {
    waveInReset(g_wave_in);
    for (auto& header : g_headers) {
      if (header.dwFlags & WHDR_PREPARED) waveInUnprepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
    }
    waveInClose(g_wave_in);
    g_wave_in = nullptr;
  }
  if (g_audio_event) CloseHandle(g_audio_event);
  if (g_stop_event) CloseHandle(g_stop_event);
  g_audio_event = nullptr;
  g_stop_event = nullptr;

  FinishSession();
  EmitEvent("ended");
}

}  // namespace

void RegisterWindowsVoice(flutter::BinaryMessenger* messenger) {
  static std::vector<std::unique_ptr<flutter::MethodChannel<EncodableValue>>> method_channels;
  static std::vector<std::unique_ptr<flutter::EventChannel<EncodableValue>>> event_channels;

  auto events_channel = std::make_unique<flutter::EventChannel<EncodableValue>>(
      messenger, "av/windows_voice_events", &flutter::StandardMethodCodec::GetInstance());
  auto event_handler = std::make_unique<VoiceEventStreamHandler>();
  g_events = event_handler.get();
  events_channel->SetStreamHandler(std::move(event_handler));
  event_channels.push_back(std::move(events_channel));

  auto methods_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "av/windows_voice", &flutter::StandardMethodCodec::GetInstance());
  methods_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        if (call.method_name() == "initialize") {
          std::string error;
          if (!InitializeModels(&error)) {
            EmitEvent("error", "message", error);
            result->Error("model_load_failed", error);
            return;
          }
          result->Success();
        } else if (call.method_name() == "canListenOffline") {
          result->Success(EncodableValue(g_model != nullptr));
        } else if (call.method_name() == "startListening") {
          std::string error;
          if (!StartCapture(&error)) {
            EmitEvent("error", "message", error);
            result->Error("microphone_start_failed", error);
            return;
          }
          result->Success();
        } else if (call.method_name() == "stopListening") {
          StopCapture();
          result->Success();
        } else if (call.method_name() == "speak") {
          result->Success(EncodableValue(false));
        } else if (call.method_name() == "stopSpeaking") {
          result->Success();
        } else if (call.method_name() == "getTtsStatus") {
          EncodableMap status;
          status[EncodableValue("available")] = EncodableValue(false);
          status[EncodableValue("message")] = EncodableValue("Windows Persian text-to-speech is not configured in this build.");
          result->Success(EncodableValue(std::move(status)));
        } else if (call.method_name() == "openTtsSettings") {
          result->Success(EncodableValue(false));
        } else {
          result->NotImplemented();
        }
      });
  method_channels.push_back(std::move(methods_channel));
}

void ShutdownWindowsVoice() {
  StopCapture();
  std::lock_guard<std::mutex> lock(g_model_mutex);
  if (g_model && g_model_free) g_model_free(g_model);
  g_model = nullptr;
  if (g_vosk_library) FreeLibrary(g_vosk_library);
  g_vosk_library = nullptr;
}
