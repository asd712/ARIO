#include "windows_automation_bridge.h"

#include <windows.h>
#include <UIAutomation.h>
#include <oleauto.h>

#include <algorithm>
#include <string>
#include <vector>

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

namespace {

HWINEVENTHOOK g_foreground_hook = nullptr;
HWND g_last_external_foreground = nullptr;

void CALLBACK OnForegroundChanged(HWINEVENTHOOK, DWORD, HWND window, LONG,
                                  LONG, DWORD, DWORD) {
  if (!window || !IsWindow(window)) return;
  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (process_id != 0 && process_id != GetCurrentProcessId()) {
    g_last_external_foreground = window;
  }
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

std::wstring ReadWindowText(HWND window) {
  const int length = GetWindowTextLengthW(window);
  if (length <= 0 || length > 4096) return {};
  std::wstring value(static_cast<size_t>(length) + 1, L'\0');
  const int copied = GetWindowTextW(window, value.data(), length + 1);
  value.resize(copied > 0 ? static_cast<size_t>(copied) : 0);
  return value;
}

std::string ReadProcessName(DWORD process_id) {
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  if (!process) return {};
  std::vector<wchar_t> path(32768, L'\0');
  DWORD length = static_cast<DWORD>(path.size());
  const BOOL ok = QueryFullProcessImageNameW(process, 0, path.data(), &length);
  CloseHandle(process);
  if (!ok || length == 0) return {};
  std::wstring full(path.data(), length);
  const size_t slash = full.find_last_of(L"\\/");
  return ToUtf8(slash == std::wstring::npos ? full : full.substr(slash + 1));
}

std::string ControlTypeName(CONTROLTYPEID type) {
  switch (type) {
    case UIA_ButtonControlTypeId: return "button";
    case UIA_CheckBoxControlTypeId: return "checkbox";
    case UIA_ComboBoxControlTypeId: return "combobox";
    case UIA_EditControlTypeId: return "edit";
    case UIA_HyperlinkControlTypeId: return "link";
    case UIA_ListControlTypeId: return "list";
    case UIA_ListItemControlTypeId: return "listitem";
    case UIA_MenuItemControlTypeId: return "menuitem";
    case UIA_RadioButtonControlTypeId: return "radio";
    case UIA_TabItemControlTypeId: return "tab";
    case UIA_TextControlTypeId: return "text";
    case UIA_ToolBarControlTypeId: return "toolbar";
    case UIA_TreeItemControlTypeId: return "treeitem";
    case UIA_WindowControlTypeId: return "window";
    default: return "other";
  }
}

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

void Put(EncodableMap& map, const char* key, EncodableValue value) {
  map[EncodableValue(key)] = std::move(value);
}

EncodableValue InspectForegroundWindow() {
  HWND window = g_last_external_foreground;
  if (!window || !IsWindow(window)) {
    return EncodableValue(EncodableMap{
      {EncodableValue("error"), EncodableValue(
        "ابتدا پنجرهٔ برنامهٔ موردنظر را فعال کن؛ سپس از AV آن را بررسی کن.")}
    });
  }

  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  EncodableMap response;
  Put(response, "windowTitle", EncodableValue(ToUtf8(ReadWindowText(window))));
  Put(response, "processName", EncodableValue(ReadProcessName(process_id)));
  Put(response, "processId", EncodableValue(static_cast<int64_t>(process_id)));

  wchar_t class_name[256] = {};
  const int class_length = GetClassNameW(window, class_name, 256);
  Put(response, "windowClass", EncodableValue(
      class_length > 0 ? ToUtf8(std::wstring(class_name, class_length)) : ""));

  IUIAutomation* automation = nullptr;
  HRESULT hr = CoCreateInstance(CLSID_CUIAutomation, nullptr,
      CLSCTX_INPROC_SERVER, IID_IUIAutomation,
      reinterpret_cast<void**>(&automation));
  if (FAILED(hr) || !automation) {
    Put(response, "controls", EncodableList{});
    Put(response, "automationAvailable", EncodableValue(false));
    return EncodableValue(std::move(response));
  }

  IUIAutomationElement* root = nullptr;
  IUIAutomationCondition* condition = nullptr;
  IUIAutomationElementArray* elements = nullptr;
  EncodableList controls;

  hr = automation->ElementFromHandle(window, &root);
  if (SUCCEEDED(hr) && root &&
      SUCCEEDED(automation->CreateTrueCondition(&condition)) && condition &&
      SUCCEEDED(root->FindAll(TreeScope_Descendants, condition, &elements)) &&
      elements) {
    int count = 0;
    elements->get_Length(&count);
    const int limit = std::min(count, 100);
    for (int i = 0; i < limit; ++i) {
      IUIAutomationElement* element = nullptr;
      if (FAILED(elements->GetElement(i, &element)) || !element) continue;

      BSTR name = nullptr;
      BSTR automation_id = nullptr;
      CONTROLTYPEID control_type = UIA_CustomControlTypeId;
      BOOL enabled = FALSE;
      BOOL offscreen = TRUE;
      element->get_CurrentName(&name);
      element->get_CurrentAutomationId(&automation_id);
      element->get_CurrentControlType(&control_type);
      element->get_CurrentIsEnabled(&enabled);
      element->get_CurrentIsOffscreen(&offscreen);

      const std::wstring name_value = name ? std::wstring(name, SysStringLen(name)) : L"";
      const std::wstring id_value = automation_id
          ? std::wstring(automation_id, SysStringLen(automation_id)) : L"";
      if (!offscreen && (!name_value.empty() || !id_value.empty())) {
        EncodableMap item;
        Put(item, "name", EncodableValue(ToUtf8(name_value)));
        Put(item, "automationId", EncodableValue(ToUtf8(id_value)));
        Put(item, "controlType", EncodableValue(ControlTypeName(control_type)));
        Put(item, "enabled", EncodableValue(enabled == TRUE));
        controls.emplace_back(std::move(item));
      }
      if (name) SysFreeString(name);
      if (automation_id) SysFreeString(automation_id);
      element->Release();
    }
  }

  if (elements) elements->Release();
  if (condition) condition->Release();
  if (root) root->Release();
  automation->Release();

  Put(response, "controls", EncodableValue(std::move(controls)));
  Put(response, "automationAvailable", EncodableValue(true));
  return EncodableValue(std::move(response));
}

}  // namespace

void RegisterWindowsAutomation(flutter::BinaryMessenger* messenger) {
  if (!g_last_external_foreground) {
    HWND current = GetForegroundWindow();
    DWORD process_id = 0;
    if (current) GetWindowThreadProcessId(current, &process_id);
    if (process_id != 0 && process_id != GetCurrentProcessId()) {
      g_last_external_foreground = current;
    }
  }
  if (!g_foreground_hook) {
    g_foreground_hook = SetWinEventHook(
        EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
        OnForegroundChanged, 0, 0,
        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
  }

  auto channel =
      std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "av/windows_automation",
          &flutter::StandardMethodCodec::GetInstance());

  channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        if (call.method_name() == "inspectForegroundWindow") {
          result->Success(InspectForegroundWindow());
        } else {
          result->NotImplemented();
        }
      });
  // The channel is retained for the lifetime of the process.
  static std::vector<std::unique_ptr<
      flutter::MethodChannel<EncodableValue>>> channels;
  channels.push_back(std::move(channel));
}
