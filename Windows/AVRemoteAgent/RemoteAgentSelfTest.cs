using System.Security.Cryptography;

namespace AVRemoteAgent;

public static class RemoteAgentSelfTest
{
    public static async Task RunAsync()
    {
        var dispatcher = new CommandDispatcher();
        var now = DateTimeOffset.UtcNow;
        var pairedSession = new RemoteSession(true, true);

        var statusCommand = new RemoteCommand(
            "self-test-1",
            "get_status",
            null,
            now,
            now.AddSeconds(20),
            "self-test-nonce-0001");

        var status = await dispatcher.DispatchAsync(statusCommand, pairedSession);
        Ensure(status.Success && status.Data is AgentStatus, "Authenticated status request");

        var unauthenticated = await dispatcher.DispatchAsync(
            statusCommand with { RequestId = "self-test-2", Nonce = "self-test-nonce-0002" },
            new RemoteSession(true, false));
        Ensure(!unauthenticated.Success && unauthenticated.Code == "UNAUTHENTICATED",
            "Unauthenticated session rejection");

        var oversizedRequest = await dispatcher.DispatchAsync(
            statusCommand with
            {
                RequestId = new string('x', 129),
                Nonce = "self-test-nonce-oversized"
            },
            pairedSession);
        Ensure(!oversizedRequest.Success && oversizedRequest.Code == "INVALID_REQUEST",
            "Oversized request identifier rejection");

        var controlCharacterRequest = await dispatcher.DispatchAsync(
            statusCommand with
            {
                RequestId = "self-test-invalid\nrequest",
                Nonce = "self-test-nonce-control-0001"
            },
            pairedSession);
        Ensure(!controlCharacterRequest.Success && controlCharacterRequest.Code == "INVALID_REQUEST",
            "Control character request identifier rejection");

        var nullCommand = await dispatcher.DispatchAsync(null!, pairedSession);
        Ensure(!nullCommand.Success && nullCommand.Code == "INVALID_REQUEST",
            "Null command rejection");
        var replay = await dispatcher.DispatchAsync(statusCommand, pairedSession);
        Ensure(!replay.Success && replay.Code == "REPLAY_DETECTED", "Replay rejection");

        var unknownAction = await dispatcher.DispatchAsync(
            statusCommand with
            {
                RequestId = "self-test-3",
                Action = "run_shell",
                Nonce = "self-test-nonce-0003"
            },
            pairedSession);
        Ensure(!unknownAction.Success && unknownAction.Code == "ACTION_NOT_ALLOWED",
            "Unknown action rejection");

        var unknownApp = await dispatcher.DispatchAsync(
            statusCommand with
            {
                RequestId = "self-test-4",
                Action = "launch_app",
                AppKey = "arbitrary-path",
                Nonce = "self-test-nonce-0004"
            },
            pairedSession);
        Ensure(!unknownApp.Success && unknownApp.Code == "APP_NOT_ALLOWED",
            "Non-allowlisted application rejection");

        var expired = await dispatcher.DispatchAsync(
            statusCommand with
            {
                RequestId = "self-test-5",
                IssuedAtUtc = now.AddMinutes(-2),
                ExpiresAtUtc = now.AddMinutes(-1),
                Nonce = "self-test-nonce-0005"
            },
            pairedSession);
        Ensure(!expired.Success && expired.Code == "EXPIRED", "Expired command rejection");

        var vaultPath = Path.Combine(Path.GetTempPath(), "av-pairing-selftest-" + Guid.NewGuid().ToString("N"), "pairings.dat");
        var vault = new PairingCredentialStore(vaultPath);
        var testKey = RandomNumberGenerator.GetBytes(32);
        const string testDevice = "self-test-device";
        vault.PairDevice(testDevice, "Self Test Phone", testKey);
        Ensure(vault.IsPaired(testDevice), "Device pairing persisted");

        var signedCommand = statusCommand with
        {
            RequestId = "self-test-signed-1",
            Nonce = "self-test-signed-nonce-0001"
        };
        var envelope = SignedCommandEnvelope.Create(testDevice, signedCommand, testKey);
        var signedResult = await dispatcher.DispatchSignedAsync(envelope, vault);
        Ensure(signedResult.Success, "Valid HMAC-signed command accepted");

        var tampered = envelope with
        {
            Command = envelope.Command with { Action = "run_shell" }
        };
        var tamperedResult = await dispatcher.DispatchSignedAsync(tampered, vault);
        Ensure(!tamperedResult.Success && tamperedResult.Code == "INVALID_SIGNATURE",
            "Tampered signed command rejected");

        Ensure(vault.RevokeDevice(testDevice) && !vault.IsPaired(testDevice),
            "Device pairing revocation");
        var revokedResult = await dispatcher.DispatchSignedAsync(envelope, vault);
        Ensure(!revokedResult.Success && revokedResult.Code == "INVALID_SIGNATURE",
            "Revoked device rejected");

        CryptographicOperations.ZeroMemory(testKey);
        try { Directory.Delete(Path.GetDirectoryName(vaultPath)!, true); } catch { }
        Console.WriteLine("AV Remote Agent core self-test passed: 14 checks.");
    }

    private static void Ensure(bool condition, string check)
    {
        if (!condition)
        {
            throw new InvalidOperationException($"Self-test failed: {check}");
        }

        Console.WriteLine($"PASS: {check}");
    }
}
