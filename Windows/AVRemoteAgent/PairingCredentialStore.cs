using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace AVRemoteAgent;

public sealed class PairingCredentialStore
{
    private static readonly byte[] Entropy = Encoding.UTF8.GetBytes("AVRemoteAgent.Pairing.v1");
    private readonly string _storePath;
    private readonly object _sync = new();

    public PairingCredentialStore(string? storePath = null)
    {
        _storePath = storePath ?? Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "AV", "RemoteAgent", "pairings.dat");
    }

    public string PairDevice(string deviceId, string deviceName, byte[] sharedKey)
    {
        if (string.IsNullOrWhiteSpace(deviceId) || deviceId.Length > 128)
            throw new ArgumentException("A valid device ID is required.", nameof(deviceId));
        if (string.IsNullOrWhiteSpace(deviceName) || deviceName.Length > 128)
            throw new ArgumentException("A valid device name is required.", nameof(deviceName));
        if (sharedKey is null || sharedKey.Length != 32)
            throw new ArgumentException("The pairing key must contain exactly 32 bytes.", nameof(sharedKey));

        lock (_sync)
        {
            var entries = Load();
            entries.RemoveAll(x => string.Equals(x.DeviceId, deviceId, StringComparison.Ordinal));
            entries.Add(new PairingEntry(deviceId, deviceName, Convert.ToBase64String(sharedKey),
                DateTimeOffset.UtcNow, null));
            Save(entries);
        }

        return deviceId;
    }

    public bool IsPaired(string deviceId)
    {
        if (string.IsNullOrWhiteSpace(deviceId))
            return false;

        lock (_sync)
            return Load().Any(x => x.DeviceId == deviceId && x.RevokedAtUtc is null);
    }

    public bool RevokeDevice(string deviceId)
    {
        if (string.IsNullOrWhiteSpace(deviceId))
            return false;

        lock (_sync)
        {
            var entries = Load();
            var index = entries.FindIndex(x => x.DeviceId == deviceId && x.RevokedAtUtc is null);
            if (index < 0) return false;
            entries[index] = entries[index] with { RevokedAtUtc = DateTimeOffset.UtcNow };
            Save(entries);
            return true;
        }
    }

    public bool VerifySignature(string deviceId, string payload, string signatureBase64)
    {
        if (string.IsNullOrWhiteSpace(deviceId) || payload is null ||
            string.IsNullOrWhiteSpace(signatureBase64))
            return false;

        lock (_sync)
        {
            var entry = Load().FirstOrDefault(x =>
                x.DeviceId == deviceId && x.RevokedAtUtc is null);
            if (entry is null) return false;

            byte[]? key = null;
            byte[]? supplied = null;
            byte[]? expected = null;

            try
            {
                key = Convert.FromBase64String(entry.KeyBase64);
                if (key.Length != 32)
                    return false;

                supplied = Convert.FromBase64String(signatureBase64);
                if (supplied.Length != 32)
                    return false;

                expected = HMACSHA256.HashData(key, Encoding.UTF8.GetBytes(payload));
                return CryptographicOperations.FixedTimeEquals(supplied, expected);
            }
            catch (FormatException)
            {
                return false;
            }
            finally
            {
                if (key is not null) CryptographicOperations.ZeroMemory(key);
                if (supplied is not null) CryptographicOperations.ZeroMemory(supplied);
                if (expected is not null) CryptographicOperations.ZeroMemory(expected);
            }
        }
    }

    public static string CreateSignature(byte[] key, string payload)
    {
        if (key is null || key.Length != 32)
            throw new ArgumentException("The signing key must contain exactly 32 bytes.", nameof(key));
        ArgumentNullException.ThrowIfNull(payload);

        var signature = HMACSHA256.HashData(key, Encoding.UTF8.GetBytes(payload));
        try
        {
            return Convert.ToBase64String(signature);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(signature);
        }
    }

    private List<PairingEntry> Load()
    {
        if (!File.Exists(_storePath)) return new List<PairingEntry>();

        var encrypted = File.ReadAllBytes(_storePath);
        byte[]? clear = null;
        try
        {
            clear = ProtectedData.Unprotect(encrypted, Entropy, DataProtectionScope.CurrentUser);
            return JsonSerializer.Deserialize<List<PairingEntry>>(clear) ?? new List<PairingEntry>();
        }
        finally
        {
            CryptographicOperations.ZeroMemory(encrypted);
            if (clear is not null) CryptographicOperations.ZeroMemory(clear);
        }
    }

    private void Save(List<PairingEntry> entries)
    {
        var directory = Path.GetDirectoryName(_storePath)
            ?? throw new InvalidOperationException("The credential store directory is invalid.");
        Directory.CreateDirectory(directory);

        var clear = JsonSerializer.SerializeToUtf8Bytes(entries);
        byte[]? encrypted = null;
        var temporaryPath = _storePath + "." + Guid.NewGuid().ToString("N") + ".tmp";

        try
        {
            encrypted = ProtectedData.Protect(clear, Entropy, DataProtectionScope.CurrentUser);
            using (var stream = new FileStream(
                temporaryPath, FileMode.CreateNew, FileAccess.Write, FileShare.None,
                4096, FileOptions.WriteThrough))
            {
                stream.Write(encrypted);
                stream.Flush(true);
            }

            File.Move(temporaryPath, _storePath, true);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(clear);
            if (encrypted is not null) CryptographicOperations.ZeroMemory(encrypted);
            try
            {
                if (File.Exists(temporaryPath))
                    File.Delete(temporaryPath);
            }
            catch
            {
                // Best-effort cleanup; the encrypted store remains protected by DPAPI.
            }
        }
    }

    private sealed record PairingEntry(
        string DeviceId,
        string DeviceName,
        string KeyBase64,
        DateTimeOffset PairedAtUtc,
        DateTimeOffset? RevokedAtUtc);
}
