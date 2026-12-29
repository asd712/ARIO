using System.Collections.Concurrent;
using System.Diagnostics;

namespace AVRemoteAgent;

public sealed class CommandDispatcher
{
    private static readonly IReadOnlyDictionary<string, string> AllowedApps =
        new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["notepad"] = "notepad.exe",
            ["calculator"] = "calc.exe",
            ["paint"] = "mspaint.exe",
            ["explorer"] = "explorer.exe"
        };

    private readonly ConcurrentDictionary<string, DateTimeOffset> _seenNonces = new();
    private int _commandsSinceCleanup;

    public Task<CommandResponse> DispatchSignedAsync(
        SignedCommandEnvelope envelope,
        PairingCredentialStore credentials,
        CancellationToken cancellationToken = default)
    {
        if (envelope is null || credentials is null || !envelope.Verify(credentials))
        {
            return Task.FromResult(new CommandResponse(
                false, "INVALID_SIGNATURE", "The device signature is invalid or the pairing was revoked."));
        }

        return DispatchAsync(envelope.Command, new RemoteSession(true, true), cancellationToken);
    }

    internal Task<CommandResponse> DispatchAsync(
        RemoteCommand command,
        RemoteSession session,
        CancellationToken cancellationToken = default)
    {
        cancellationToken.ThrowIfCancellationRequested();

        if (!session.IsPaired || !session.IsAuthenticated)
        {
            return Task.FromResult(new CommandResponse(
                false, "UNAUTHENTICATED", "The remote session is not paired and authenticated."));
        }

        if (command is null
            || string.IsNullOrWhiteSpace(command.RequestId)
            || command.RequestId.Length > 128
            || command.RequestId.Any(char.IsControl)
            || string.IsNullOrWhiteSpace(command.Action)
            || command.Action.Length > 64
            || command.Action.Any(char.IsControl)
            || string.IsNullOrWhiteSpace(command.Nonce)
            || command.Nonce.Length is < 16 or > 128
            || command.Nonce.Any(char.IsControl)
            || (command.AppKey is not null && (command.AppKey.Length > 64 || command.AppKey.Any(char.IsControl))))
        {
            return Task.FromResult(new CommandResponse(
                false, "INVALID_REQUEST", "The command envelope is invalid."));
        }

        var now = DateTimeOffset.UtcNow;
        if (command.IssuedAtUtc < now.AddSeconds(-30)
            || command.IssuedAtUtc > now.AddSeconds(10)
            || command.ExpiresAtUtc <= now
            || command.ExpiresAtUtc <= command.IssuedAtUtc
            || command.ExpiresAtUtc > now.AddMinutes(1))
        {
            return Task.FromResult(new CommandResponse(
                false, "EXPIRED", "The command is outside its permitted time window."));
        }

        if (!_seenNonces.TryAdd(command.Nonce, command.ExpiresAtUtc))
        {
            return Task.FromResult(new CommandResponse(
                false, "REPLAY_DETECTED", "This command has already been received."));
        }

        CleanupExpiredNonces(now);

        return command.Action switch
        {
            "get_status" => Task.FromResult(GetStatus()),
            "launch_app" => Task.FromResult(LaunchAllowedApp(command.AppKey)),
            _ => Task.FromResult(new CommandResponse(
                false, "ACTION_NOT_ALLOWED", "This action is not in the remote agent allowlist."))
        };
    }

    private static CommandResponse GetStatus()
    {
        var status = new AgentStatus(
            Environment.MachineName,
            Environment.OSVersion.VersionString,
            Environment.Is64BitOperatingSystem,
            Environment.TickCount64 / 1000,
            DateTimeOffset.UtcNow);

        return new CommandResponse(true, "OK", "Status collected.", status);
    }

    private static CommandResponse LaunchAllowedApp(string? appKey)
    {
        if (string.IsNullOrWhiteSpace(appKey)
            || !AllowedApps.TryGetValue(appKey, out var executable))
        {
            return new CommandResponse(
                false, "APP_NOT_ALLOWED", "The requested application is not allowlisted.");
        }

        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = executable,
                UseShellExecute = true
            });

            return new CommandResponse(true, "OK", "The approved application was started.");
        }
        catch
        {
            return new CommandResponse(
                false, "APP_START_FAILED", "Windows could not start the approved application.");
        }
    }

    private void CleanupExpiredNonces(DateTimeOffset now)
    {
        if (Interlocked.Increment(ref _commandsSinceCleanup) % 64 != 0)
        {
            return;
        }

        foreach (var entry in _seenNonces)
        {
            if (entry.Value <= now)
            {
                _seenNonces.TryRemove(entry.Key, out _);
            }
        }
    }
}
