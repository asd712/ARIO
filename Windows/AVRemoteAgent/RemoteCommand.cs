namespace AVRemoteAgent;

public sealed record RemoteCommand(
    string RequestId,
    string Action,
    string? AppKey,
    DateTimeOffset IssuedAtUtc,
    DateTimeOffset ExpiresAtUtc,
    string Nonce);

public sealed record RemoteSession(
    bool IsPaired,
    bool IsAuthenticated);

public sealed record CommandResponse(
    bool Success,
    string Code,
    string Message,
    object? Data = null);

public sealed record AgentStatus(
    string DeviceName,
    string OperatingSystem,
    bool Is64Bit,
    long UptimeSeconds,
    DateTimeOffset ReportedAtUtc);
