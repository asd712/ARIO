# AV Windows Automation Bridge

## Current capability

The Windows runner registers the Flutter method channel `av/windows_automation`.
It remembers the most recently foregrounded non-AV window and can inspect it
through Microsoft UI Automation.

The inspection response includes:
- Foreground application executable name and process ID.
- Window title and native window class.
- Up to 100 visible UI Automation descendants with their accessible name,
  AutomationId, control type, and enabled state.

## Privacy boundary

The bridge does not read edit-field values, document contents, browser page
contents, clipboard data, or password fields. It does not record keystrokes,
send shortcuts, click controls, or modify the target application. Window title
and accessible control labels are returned only to the AV UI for the explicit
inspection request; they are not written to logs or skill history.

## Limitations

- This feature is Windows-only.
- Applications that do not expose UI Automation metadata may return few or no
  controls.
- Elevated or protected windows may restrict inspection.
- The current implementation is read-only. Semantic control invocation and
  explicit shortcut learning are separate future capabilities.

## Build

From the Flutter app directory:

```powershell
dart format lib\main.dart lib\services\windows_automation_bridge.dart
flutter build windows --debug
```
