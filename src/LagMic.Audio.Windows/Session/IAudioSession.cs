using LagMic.Core.Processing;

namespace LagMic.Audio.Windows.Session;

public interface IAudioSession : IAsyncDisposable
{
    AudioSessionState State { get; }

    AudioSessionMetrics GetMetrics();

    Task StartAsync(AudioRoute route, CancellationToken cancellationToken = default);

    Task StopAsync(CancellationToken cancellationToken = default);

    void PublishConfig(ProcessingConfig config);

    bool TrySendCommand(ProcessingCommand command);
}
