namespace AVRemoteAgent;

public sealed class Worker : BackgroundService
{
    private readonly ILogger<Worker> _logger;

    public Worker(ILogger<Worker> logger)
    {
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogWarning(
            "Remote transport is hard-disabled. Pairing, client authentication, and approval " +
            "protocols are not complete; no network listener will be started.");

        await Task.Delay(Timeout.Infinite, stoppingToken);
    }
}
