using AVRemoteAgent;

if (args.Contains("--self-test", StringComparer.OrdinalIgnoreCase))
{
    await RemoteAgentSelfTest.RunAsync();
    return;
}

var builder = Host.CreateApplicationBuilder(args);
builder.Services.AddSingleton<CommandDispatcher>();
builder.Services.AddHostedService<Worker>();

var host = builder.Build();
await host.RunAsync();
