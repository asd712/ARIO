# ARIO Integration Gap — Android Client vs Windows Agent

**Status:** Integration is not operational yet. This document records the verified source-level mismatch; it does not enable remote access.

## Android side

The Flutter client is in `Android/av_assistant/lib/services/remote/ario_remote_client.dart`.

It currently expects:
- UDP discovery on port `45870` using `ARIO_DISCOVER_V1`.
- Discovery replies identifying service `ario.remote`, protocol `ario.remote.v1`, and version `1`.
- A WebSocket Secure endpoint at `wss://<address>:<port>/ario/v1`.
- Pairing/authentication messages such as `pair.request`, `pair.accepted`, `auth.start`, `auth.challenge`, `auth.proof`, and `auth.accepted`.
- Signed command messages of type `command.execute` with a free-text `text` field, and `command.result` replies.

## Windows side

The companion project is `Windows/AVRemoteAgent`.

Verified current behavior:
- `Worker.cs` only checks whether a WSS relay URL is configured, logs that transport/pairing are not implemented, and then waits.
- `appsettings.json` has an empty `Remote:RelayEndpoint`.
- There is no UDP discovery responder or WSS listener/client in the current worker.
- `CommandDispatcher.cs` accepts structured actions `get_status` and `launch_app`; it does not accept the Android free-text `command.execute` envelope.
- The Windows project has a credential store and command-signature primitives, but these are not wired to a network transport or Android pairing flow.

## Consequence

Chrome Remote Desktop being Online does not satisfy this protocol. The Android ARIO client cannot discover, pair with, or send commands to this Windows worker in its current state.

## Safe implementation order

1. Define one versioned protocol contract shared by both projects (discovery, pairing, authentication, status, command schema, errors).
2. Implement Windows-side local-network discovery and authenticated WSS transport, without exposing a shell or arbitrary file paths.
3. Align Android command payloads with a strict Windows allowlist; do not pass arbitrary free-text to a command executor.
4. Require explicit pairing approval and explicit confirmation for any action with side effects.
5. Add protocol contract tests and integration tests before enabling the service.
6. Verify on a test device and the Windows host; only then describe remote control as operational.

## Safety boundary

Do not configure router port forwarding, expose a general-purpose shell, or enable unattended destructive actions. The current Windows agent intentionally remains non-networked.
