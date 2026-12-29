#include "windows_voice_bridge.h"

#include <windows.h>
#include <mmsystem.h>

#include <array>
#include <atomic>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <tinyasr.h>
#include <tinylid.h>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr uint32_t kSampleRate = 16000;
constexpr size_t kSamplesPerBuffer = 3200;  // 200 ms
constexpr size_t kBufferCount = 4;
constexpr size_t kLanguageDetectionSamples = 48000;  // 3 seconds
constexpr size_t kLanguageFallbackSamples = 96000;   // 6 seconds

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
    if (sink_) {
      sink_->Success(EncodableValue(std::move(event)));
    }
  }

 private:
  std::mutex mutex_;
  std::unique_ptr<flutter::EventSink<EncodableValue>> sink_;
};

VoiceEventStreamHandler* g_events = nullptr;
tinyasr_models* g_models = nullptr;
TinylidModel* g_lid = nullptr;
tinyasr_session* g_session = nullptr;
std::vector<float> g_warmup_audio;

std::mutex g_model_mutex;
std::mutex g_capture_mutex;
std::atomic<bool> g_listening{false};
HWAVEIN g_wave_in = nullptr;
HANDLE g_audio_event = nullptr;
HANDLE g_stop_event = nullptr;
std::thread g_capture_thread;
std::array<WAVEHDR, kBufferCount> g_headers{};
std::array<std::array<int16_t, kSamplesPerBuffer>, kBufferCount> g_audio_buffers{};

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

void EmitEvent(const std::string& type, const std::string& key, bool value) {
  if (!g_events) return;
  EncodableMap event;
  event[EncodableValue("type")] = EncodableValue(type);
  event[EncodableValue(key)] = EncodableValue(value);
  g_events->Emit(std::move(event));
}

void EmitAsrEvents(const char* json, const std::string& event_type = "asr_events") {
  if (!json || !*json || !g_events) return;
  EncodableMap event;
  event[EncodableValue("type")] = EncodableValue(event_type);
  event[EncodableValue("payload")] = EncodableValue(std::string(json));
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

std::vector<uint8_t> ReadBytes(const std::filesystem::path& path) {
  std::ifstream input(path, std::ios::binary);
  if (!input) return {};
  return std::vector<uint8_t>(std::istreambuf_iterator<char>(input),
                              std::istreambuf_iterator<char>());
}

std::string WaveError(MMRESULT code) {
  wchar_t message[256] = {};
  if (waveInGetErrorTextW(code, message, 256) == MMSYSERR_NOERROR) {
    return ToUtf8(message);
  }
  return "Windows microphone capture error " + std::to_string(code);
}

bool InitializeModels(std::string* error) {
  std::lock_guard<std::mutex> lock(g_model_mutex);
  if (g_models && g_lid) return true;

  EmitEvent("model_loading");
  wchar_t local_app_data[32768] = {};
  const DWORD length = GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data,
      static_cast<DWORD>(std::size(local_app_data)));
  if (length == 0 || length >= std::size(local_app_data)) {
    *error = "مسیر پوشهٔ محلی برنامه پیدا نشد.";
    return false;
  }

  const std::filesystem::path model_dir =
      std::filesystem::path(local_app_data) / L"AVAssistant" / L"Models";
  const auto asr_path = model_dir / L"en-fa.tzf";
  const auto vad_path = model_dir / L"silero_vad.onnx";
  const auto para_path = model_dir / L"tinypar.tpar";
  const auto lid_path = model_dir / L"tinylid.bin";

  char load_error[512] = {};
  const std::string asr_utf8 = ToUtf8(asr_path.wstring());
  const std::string vad_utf8 = ToUtf8(vad_path.wstring());
  g_models = tinyasr_load_file(
      asr_utf8.c_str(), vad_utf8.c_str(), load_error, sizeof(load_error));
  if (!g_models) {
    *error = "بارگذاری مدل گفتار ناموفق بود: " + std::string(load_error);
    return false;
  }

  if (!tinyasr_set_para_file(
          g_models, ToUtf8(para_path.wstring()).c_str(),
          load_error, sizeof(load_error))) {
    *error = "مدل پاراگراف‌بندی بارگذاری نشد: " + std::string(load_error);
    tinyasr_free(g_models);
    g_models = nullptr;
    return false;
  }

  const auto lid_bytes = ReadBytes(lid_path);
  const auto vad_bytes = ReadBytes(vad_path);
  if (lid_bytes.empty() || vad_bytes.empty()) {
    *error = "فایل مدل تشخیص زبان یا VAD قابل خواندن نیست.";
    tinyasr_free(g_models);
    g_models = nullptr;
    return false;
  }

  g_lid = tinylid_load(lid_bytes.data(), lid_bytes.size());
  if (!g_lid) {
    *error = "بارگذاری مدل تشخیص زبان ناموفق بود.";
    tinyasr_free(g_models);
    g_models = nullptr;
    return false;
  }
  if (tinylid_set_vad(g_lid, vad_bytes.data(), vad_bytes.size()) != 0) {
    *error = "اتصال مدل VAD به تشخیص زبان ناموفق بود.";
    tinylid_free(g_lid);
    g_lid = nullptr;
    tinyasr_free(g_models);
    g_models = nullptr;
    return false;
  }

  tinyasr_set_threads(g_models, 4);
  tinylid_set_threads(g_lid, 2);
  EmitEvent("model_ready");
  return true;
}

bool StartSessionFromWarmup(bool force_persian) {
  if (g_session || g_warmup_audio.empty() || !g_models) return g_session != nullptr;

  std::vector<float> speech(g_warmup_audio.size());
  const int64_t speech_count = tinylid_speech(
      g_lid, g_warmup_audio.data(), g_warmup_audio.size(), speech.data());

  char language[32] = {};
  float probability = 0.0f;
  bool detected = false;
  if (speech_count >= 8000) {
    const int32_t result = tinylid_detect(
        g_lid, speech.data(), static_cast<size_t>(speech_count),
        "fa,en", language, sizeof(language), &probability);
    detected = result == 1;
  }

  if (!detected && !force_persian) return false;
  if (!detected || probability < 0.28f) {
    strcpy_s(language, "fa");
  }

  char error[512] = {};
  g_session = tinyasr_session_new(
      g_models, language, nullptr, 0, 0, error, sizeof(error));
  if (!g_session) {
    EmitEvent("error", "message",
              "ساخت نشست تشخیص گفتار ناموفق بود: " + std::string(error));
    return false;
  }

  EncodableMap language_event;
  language_event[EncodableValue("type")] = EncodableValue("language");
  language_event[EncodableValue("language")] = EncodableValue(language);
  language_event[EncodableValue("confidence")] = EncodableValue(probability);
  if (g_events) g_events->Emit(std::move(language_event));

  const char* json = tinyasr_session_push(
      g_session, g_warmup_audio.data(), g_warmup_audio.size());
  EmitAsrEvents(json);
  g_warmup_audio.clear();
  return true;
}

void ProcessAudio(const int16_t* samples, size_t count) {
  if (!samples || count == 0 || !g_models || !g_lid) return;
  std::vector<float> chunk(count);
  for (size_t i = 0; i < count; ++i) {
    chunk[i] = static_cast<float>(samples[i]) / 32768.0f;
  }

  if (!g_session) {
    g_warmup_audio.insert(g_warmup_audio.end(), chunk.begin(), chunk.end());
    if (g_warmup_audio.size() >= kLanguageDetectionSamples) {
      StartSessionFromWarmup(false);
    }
    if (!g_session && g_warmup_audio.size() >= kLanguageFallbackSamples) {
      StartSessionFromWarmup(true);
    }
    return;
  }

  const char* json = tinyasr_session_push(g_session, chunk.data(), chunk.size());
  EmitAsrEvents(json);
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
        ProcessAudio(reinterpret_cast<const int16_t*>(header.lpData),
                     sample_count);
      }
      header.dwBytesRecorded = 0;
      header.dwFlags = 0;
      const MMRESULT queued =
          waveInAddBuffer(g_wave_in, &header, sizeof(WAVEHDR));
      if (queued != MMSYSERR_NOERROR) {
        EmitEvent("error", "message", WaveError(queued));
        return;
      }
    }
  }
}

bool StartCapture(std::string* error) {
  std::lock_guard<std::mutex> lock(g_capture_mutex);
  if (g_listening) return true;
  if (!g_models || !g_lid) {
    *error = "ابتدا موتور گفتار آفلاین را آماده کن.";
    return false;
  }
  if (waveInGetNumDevs() == 0) {
    *error = "هیچ ورودی میکروفنی در ویندوز پیدا نشد.";
    return false;
  }

  g_audio_event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
  g_stop_event = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!g_audio_event || !g_stop_event) {
    *error = "ساخت رویدادهای ضبط میکروفن ناموفق بود.";
    if (g_audio_event) CloseHandle(g_audio_event);
    if (g_stop_event) CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    return false;
  }

  WAVEFORMATEX format = {};
  format.wFormatTag = WAVE_FORMAT_PCM;
  format.nChannels = 1;
  format.nSamplesPerSec = kSampleRate;
  format.wBitsPerSample = 16;
  format.nBlockAlign = static_cast<WORD>(format.nChannels * format.wBitsPerSample / 8);
  format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;

  MMRESULT result = waveInOpen(
      &g_wave_in, WAVE_MAPPER, &format,
      reinterpret_cast<DWORD_PTR>(g_audio_event), 0, CALLBACK_EVENT);
  if (result != MMSYSERR_NOERROR) {
    *error = "باز کردن میکروفن ناموفق بود: " + WaveError(result);
    CloseHandle(g_audio_event);
    CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    g_wave_in = nullptr;
    return false;
  }

  for (size_t i = 0; i < kBufferCount; ++i) {
    auto& header = g_headers[i];
    header = {};
    header.lpData = reinterpret_cast<LPSTR>(g_audio_buffers[i].data());
    header.dwBufferLength =
        static_cast<DWORD>(g_audio_buffers[i].size() * sizeof(int16_t));
    result = waveInPrepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
    if (result == MMSYSERR_NOERROR) {
      result = waveInAddBuffer(g_wave_in, &header, sizeof(WAVEHDR));
    }
    if (result != MMSYSERR_NOERROR) {
      *error = "آماده‌سازی بافر میکروفن ناموفق بود: " + WaveError(result);
      waveInReset(g_wave_in);
      for (auto& prepared : g_headers) {
        if (prepared.dwFlags & WHDR_PREPARED) {
          waveInUnprepareHeader(g_wave_in, &prepared, sizeof(WAVEHDR));
        }
      }
      waveInClose(g_wave_in);
      g_wave_in = nullptr;
      CloseHandle(g_audio_event);
      CloseHandle(g_stop_event);
      g_audio_event = nullptr;
      g_stop_event = nullptr;
      return false;
    }
  }

  g_warmup_audio.clear();
  g_listening = true;
  result = waveInStart(g_wave_in);
  if (result != MMSYSERR_NOERROR) {
    g_listening = false;
    *error = "شروع ضبط میکروفن ناموفق بود: " + WaveError(result);
    waveInReset(g_wave_in);
    for (auto& header : g_headers) {
      if (header.dwFlags & WHDR_PREPARED) {
        waveInUnprepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
      }
    }
    waveInClose(g_wave_in);
    g_wave_in = nullptr;
    CloseHandle(g_audio_event);
    CloseHandle(g_stop_event);
    g_audio_event = nullptr;
    g_stop_event = nullptr;
    return false;
  }

  g_capture_thread = std::thread(CaptureLoop);
  EmitEvent("listening");
  return true;
}

void FinishSession() {
  if (!g_session && !g_warmup_audio.empty()) {
    StartSessionFromWarmup(true);
  }
  if (g_session) {
    const char* json = tinyasr_session_finish(g_session);
    EmitAsrEvents(json, "asr_finished");
    tinyasr_session_free(g_session);
    g_session = nullptr;
  }
  g_warmup_audio.clear();
}

void StopCapture() {
  std::lock_guard<std::mutex> lock(g_capture_mutex);
  if (!g_listening) return;
  g_listening = false;
  if (g_wave_in) waveInStop(g_wave_in);
  if (g_stop_event) SetEvent(g_stop_event);
  if (g_capture_thread.joinable()) g_capture_thread.join();

  if (g_wave_in) {
    waveInReset(g_wave_in);
    for (auto& header : g_headers) {
      if (header.dwFlags & WHDR_PREPARED) {
        waveInUnprepareHeader(g_wave_in, &header, sizeof(WAVEHDR));
      }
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
  static std::vector<std::unique_ptr<
      flutter::MethodChannel<EncodableValue>>> method_channels;
  static std::vector<std::unique_ptr<
      flutter::EventChannel<EncodableValue>>> event_channels;

  auto events_channel =
      std::make_unique<flutter::EventChannel<EncodableValue>>(
          messenger, "av/windows_voice_events",
          &flutter::StandardMethodCodec::GetInstance());
  auto event_handler = std::make_unique<VoiceEventStreamHandler>();
  g_events = event_handler.get();
  events_channel->SetStreamHandler(std::move(event_handler));
  event_channels.push_back(std::move(events_channel));

  auto methods_channel =
      std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "av/windows_voice",
          &flutter::StandardMethodCodec::GetInstance());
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
          result->Success(EncodableValue(g_models && g_lid));
        } else if (call.method_name() == "startListening") {
          std::string error;
          if (!StartCapture(&error)) {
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
          status[EncodableValue("message")] =
              EncodableValue("صدای فارسی ویندوز هنوز متصل نشده است.");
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
  if (g_lid) {
    tinylid_free(g_lid);
    g_lid = nullptr;
  }
  if (g_models) {
    tinyasr_free(g_models);
    g_models = nullptr;
  }
}
