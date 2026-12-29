# AV Remote Agent

A Windows companion service for the AV Android application. This is an early-stage security prototype, not a production-ready remote-control product.

## Security state

**Remote transport is hard-disabled. No network listener is started by the Worker service.**

The WebSocket prototype is retained as inactive development code and binds to loopback only as defense in depth. It has no authenticated device handshake, no completed pairing protocol, and no end-to-end approval flow. Do not expose it or enable remote command execution.

## Implemented security building blocks

- .NET Worker Service targeting `.NET 10 (Windows)`.
- Strict command allowlist:
  - `get_status`
  - `launch_app` for Notepad, Calculator, Paint, and File Explorer.
- Per-device pairing credential storage encrypted with Windows DPAPI (CurrentUser scope).
- HMAC-SHA256 command signatures with constant-time comparison.
- Pairing revocation.
- Short command lifetimes and nonce-based replay rejection.
- Bounded request identifiers, actions, nonces, and app keys; control characters are rejected.
- Sensitive temporary key/signature buffers are cleared where managed code permits.
- Direct unauthenticated dispatcher entry is internal to the assembly.

## Important limitations / not implemented

- A secure one-time pairing protocol with explicit user confirmation.
- Authenticated device identity at the transport boundary.
- A trusted client certificate/fingerprint enrollment and rotation protocol.
- Android-side key storage using Android Keystore.
- Authenticated relay/client integration.
- End-to-end user approval, permission scopes, and security audit trail.
- Rate limits and abuse controls for a future authenticated transport.
- Integration tests for real Android-to-Windows communication.
- A complete threat model, independent security review, and release signing pipeline.

The current core self-test validates dispatcher and credential primitives only. It does not prove end-to-end transport security.

## Build and test

From the repository root:

```powershell
dotnet restore .\AVRemoteAgent.csproj
dotnet build .\AVRemoteAgent.csproj --no-restore
dotnet .\bin\Debug\net10.0-windows\AVRemoteAgent.dll --self-test
```

The current development environment has .NET 11 runtime available and did not have the native .NET 10 runtime installed. Self-tests were run using `DOTNET_ROLL_FORWARD=Major`. This is a development verification workaround, not a substitute for testing on the target .NET 10 runtime.

## Security principles for future work

1. Keep remote transport disabled until pairing, authentication, authorization, replay protection, and approval are implemented and covered by integration tests.
2. Prefer outbound authenticated `wss://` relay connections; do not require router port forwarding.
3. Require explicit user confirmation for pairing and destructive or privacy-sensitive actions.
4. Use device-specific credentials protected by Windows DPAPI and Android Keystore.
5. Enforce expiry, replay protection, revocation, rate limits, and auditable security events.
6. Never expose a general-purpose shell, arbitrary script execution, or unrestricted file paths.
7. Keep secrets, private keys, certificates, logs, local stores, and build outputs out of version control.
8. Add automated dependency, static-analysis, and secret-scanning checks to CI before public release.

## Project status

Early prototype. Not ready for public release or production use.


## Android companion compatibility

The related Android client currently expects a UDP discovery and WebSocket pairing/authentication/command protocol that this Windows project does not implement. The Windows transport is intentionally hard-disabled. Do not attempt to connect the Android client to this prototype or enable remote command execution until a shared protocol specification, mutual authentication, explicit approval, and end-to-end integration tests are completed.
