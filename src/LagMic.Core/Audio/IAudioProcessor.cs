namespace LagMic.Core.Audio;

/// <summary>A single-owner, non-blocking real-time audio processor.</summary>
public interface IAudioProcessor : IDisposable
{
    void Reset(AudioFormat format, int seed);

    void Process(
        ReadOnlySpan<float> input,
        Span<float> output,
        in ProcessingContext context);
}
