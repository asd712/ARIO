using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;

namespace AVRemoteAgent;

public sealed class ArioWebSocketServer
{
    private const int Port = 45871;
    private static readonly byte[] Entropy =
        Encoding.UTF8.GetBytes("AVRemoteAgent.TLS.Certificate.v1");

    public static X509Certificate2 LoadOrCreateCertificate()
    {
        var directory = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "AV", "RemoteAgent");

        Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, "ario-server.pfx.dpapi");

        if (File.Exists(path))
        {
            var encrypted = File.ReadAllBytes(path);
            var pfx = ProtectedData.Unprotect(
                encrypted, Entropy, DataProtectionScope.CurrentUser);

            try
            {
                return X509CertificateLoader.LoadPkcs12(
                    pfx, null, X509KeyStorageFlags.DefaultKeySet);
            }
            finally
            {
                CryptographicOperations.ZeroMemory(pfx);
            }
        }

        using var rsa = RSA.Create(2048);
        var request = new CertificateRequest(
            $"CN={Environment.MachineName}",
            rsa,
            HashAlgorithmName.SHA256,
            RSASignaturePadding.Pkcs1);

        request.CertificateExtensions.Add(
            new X509BasicConstraintsExtension(false, false, 0, true));

        request.CertificateExtensions.Add(
            new X509KeyUsageExtension(
                X509KeyUsageFlags.DigitalSignature |
                X509KeyUsageFlags.KeyEncipherment, true));

        request.CertificateExtensions.Add(
            new X509EnhancedKeyUsageExtension(
                new OidCollection
                {
                    new Oid("1.3.6.1.5.5.7.3.1")
                }, true));

        var san = new SubjectAlternativeNameBuilder();
        san.AddDnsName(Environment.MachineName);
        request.CertificateExtensions.Add(san.Build());

        using var generated = request.CreateSelfSigned(
            DateTimeOffset.UtcNow.AddMinutes(-5),
            DateTimeOffset.UtcNow.AddYears(3));

        var rawPfx = generated.Export(X509ContentType.Pfx);
        try
        {
            var encrypted = ProtectedData.Protect(
                rawPfx, Entropy, DataProtectionScope.CurrentUser);

            var temporary = path + ".tmp";
            File.WriteAllBytes(temporary, encrypted);
            File.Move(temporary, path, true);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(rawPfx);
        }

        var saved = ProtectedData.Unprotect(
            File.ReadAllBytes(path), Entropy, DataProtectionScope.CurrentUser);

        try
        {
            return X509CertificateLoader.LoadPkcs12(
                saved, null, X509KeyStorageFlags.DefaultKeySet);
        }
        finally
        {
            CryptographicOperations.ZeroMemory(saved);
        }
    }

    internal static async Task RunAsync(CancellationToken cancellationToken)
    {
        using var certificate = LoadOrCreateCertificate();

        var fingerprint = Convert.ToHexString(
            SHA256.HashData(certificate.RawData));

        var builder = WebApplication.CreateBuilder();
        builder.WebHost.ConfigureKestrel(options =>
        {
            options.ListenLocalhost(Port, listen =>
                listen.UseHttps(certificate));
        });

        var app = builder.Build();

        app.UseWebSockets();

        app.MapGet("/health", () => Results.Json(new
        {
            service = "ario.remote",
            protocol = "ario.remote.v1",
            version = 1,
            transport = "wss",
            status = "ready"
        }));

        app.Map("/ario/v1", async context =>
        {
            if (!context.WebSockets.IsWebSocketRequest)
            {
                context.Response.StatusCode = 400;
                return;
            }

            using var socket = await context.WebSockets.AcceptWebSocketAsync();

            var ready = Encoding.UTF8.GetBytes(
                """{"type":"transport.ready","protocol":"ario.remote.v1","version":1}""");

            await socket.SendAsync(
                new ArraySegment<byte>(ready),
                WebSocketMessageType.Text,
                true,
                cancellationToken);

            var buffer = new byte[4096];

            while (!cancellationToken.IsCancellationRequested &&
                   socket.State == WebSocketState.Open)
            {
                var received = await socket.ReceiveAsync(
                    new ArraySegment<byte>(buffer), cancellationToken);

                if (received.MessageType == WebSocketMessageType.Close)
                    break;

                if (received.Count > buffer.Length || !received.EndOfMessage)
                {
                    await socket.CloseAsync(
                        WebSocketCloseStatus.MessageTooBig,
                        "Message limit exceeded",
                        cancellationToken);
                    break;
                }

                // No commands are executed in this transport-only stage.
            }

            if (socket.State == WebSocketState.Open ||
                socket.State == WebSocketState.CloseReceived)
            {
                await socket.CloseAsync(
                    WebSocketCloseStatus.NormalClosure,
                    "Connection closed",
                    CancellationToken.None);
            }
        });



        Console.WriteLine("========== ARIO TLS SERVER ==========");
        Console.WriteLine($"Machine: {Environment.MachineName}");
        Console.WriteLine($"Port: {Port}");
        Console.WriteLine("Path: /ario/v1");
        Console.WriteLine($"TLS SHA256: {fingerprint}");
        Console.WriteLine("Commands: DISABLED (transport test only)");

        await app.RunAsync(cancellationToken);
    }
}
