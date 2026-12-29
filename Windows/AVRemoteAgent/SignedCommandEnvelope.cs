using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace AVRemoteAgent;

public sealed record SignedCommandEnvelope(
    string DeviceId,
    RemoteCommand Command,
    string SignatureBase64)
{
    public static string BuildCanonicalPayload(string deviceId, RemoteCommand command)
    {
        var fields = new[]
        {
            deviceId,
            command.RequestId,
            command.Action,
            command.AppKey ?? "",
            command.IssuedAtUtc.ToUnixTimeMilliseconds().ToString(
                System.Globalization.CultureInfo.InvariantCulture),
            command.ExpiresAtUtc.ToUnixTimeMilliseconds().ToString(
                System.Globalization.CultureInfo.InvariantCulture),
            command.Nonce
        };
        return string.Join("\n", fields);
    }

    public bool Verify(PairingCredentialStore credentials)
    {
        if (credentials is null || Command is null || string.IsNullOrWhiteSpace(DeviceId) ||
            DeviceId.Length > 128 || DeviceId.Any(char.IsControl) ||
            string.IsNullOrWhiteSpace(SignatureBase64) || SignatureBase64.Length > 128)
            return false;

        return credentials.VerifySignature(
            DeviceId, BuildCanonicalPayload(DeviceId, Command), SignatureBase64);
    }

    public static SignedCommandEnvelope Create(
        string deviceId, RemoteCommand command, byte[] key)
    {
        var payload = BuildCanonicalPayload(deviceId, command);
        return new SignedCommandEnvelope(
            deviceId, command, PairingCredentialStore.CreateSignature(key, payload));
    }
}
