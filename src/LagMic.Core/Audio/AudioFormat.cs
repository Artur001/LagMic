namespace LagMic.Core.Audio;

/// <summary>Describes PCM presented to a core processor.</summary>
public readonly record struct AudioFormat(int SampleRate, int Channels)
{
    public static AudioFormat Canonical { get; } = new(48_000, 1);

    public void Validate()
    {
        if (SampleRate <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(SampleRate));
        }

        if (Channels <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(Channels));
        }
    }
}
