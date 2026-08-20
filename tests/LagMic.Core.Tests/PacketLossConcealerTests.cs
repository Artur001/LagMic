using LagMic.Core.Processing;

namespace LagMic.Core.Tests;

public sealed class PacketLossConcealerTests
{
    [Fact]
    public void LostSpeechIsPitchMatchedAndPacketAlignedInsteadOfMuted()
    {
        const float frequency = 200f;
        var concealer = new PacketLossConcealer();
        concealer.Reset(83);

        for (var index = 0; index < PacketLossConcealer.PacketFrames * 3; index++)
        {
            concealer.Process(Tone(index, frequency));
        }

        // A partial request represents a whole lost encoded packet on the wire.
        concealer.Start(PacketLossConcealer.PacketFrames + 1);
        var output = new float[PacketLossConcealer.PacketFrames * 2];
        for (var index = 0; index < output.Length; index++)
        {
            output[index] = concealer.Process(Tone(index, 733f));
            Assert.True(float.IsFinite(output[index]));
            if (index < output.Length - 1)
            {
                Assert.True(concealer.IsConcealing);
            }
        }

        Assert.False(concealer.IsConcealing);
        var originalPitch = ToneEnergy(output, frequency);
        var halfPitch = ToneEnergy(output, frequency / 2f);
        Assert.True(originalPitch > halfPitch * 25d,
            $"Expected pitch-matched concealment; 200 Hz={originalPitch}, 100 Hz={halfPitch}.");
        Assert.True(Rms(output) > 0.05f, "Packet loss should be concealed, not replaced by hard silence.");
    }

    [Fact]
    public void ConsecutiveLostPacketsDecayAndMergeBackIntoDecodedSpeech()
    {
        var concealer = new PacketLossConcealer();
        concealer.Reset(17);
        for (var index = 0; index < PacketLossConcealer.PacketFrames * 3; index++)
        {
            concealer.Process(Tone(index, 180f));
        }

        concealer.Start(PacketLossConcealer.PacketFrames * 4);
        var packets = new float[4][];
        for (var packet = 0; packet < packets.Length; packet++)
        {
            packets[packet] = new float[PacketLossConcealer.PacketFrames];
            for (var index = 0; index < packets[packet].Length; index++)
            {
                packets[packet][index] = concealer.Process(0.35f);
            }
        }

        Assert.True(Rms(packets[3]) < Rms(packets[0]) * 0.6f);

        var recovery = new float[240];
        for (var index = 0; index < recovery.Length; index++)
        {
            recovery[index] = concealer.Process(0.35f);
        }

        Assert.False(concealer.IsActive);
        Assert.InRange(recovery[^1], 0.345f, 0.355f);
        var (maximumDelta, maximumDeltaIndex) = MaxAdjacentDelta(recovery);
        Assert.True(maximumDelta < 0.02f,
            $"Recovery delta was {maximumDelta} at frame {maximumDeltaIndex}.");
    }

    private static float Tone(int frame, float frequency) =>
        0.4f * MathF.Sin(2f * MathF.PI * frequency * frame / 48_000f);

    private static double ToneEnergy(ReadOnlySpan<float> samples, float frequency)
    {
        var real = 0d;
        var imaginary = 0d;
        for (var index = 0; index < samples.Length; index++)
        {
            var phase = 2d * Math.PI * frequency * index / 48_000d;
            real += samples[index] * Math.Cos(phase);
            imaginary -= samples[index] * Math.Sin(phase);
        }

        return (real * real) + (imaginary * imaginary);
    }

    private static float Rms(ReadOnlySpan<float> samples)
    {
        var energy = 0d;
        foreach (var sample in samples)
        {
            energy += sample * sample;
        }

        return (float)Math.Sqrt(energy / samples.Length);
    }

    private static (float Delta, int Index) MaxAdjacentDelta(ReadOnlySpan<float> samples)
    {
        var maximum = 0f;
        var maximumIndex = 0;
        for (var index = 1; index < samples.Length; index++)
        {
            var delta = MathF.Abs(samples[index] - samples[index - 1]);
            if (delta > maximum)
            {
                maximum = delta;
                maximumIndex = index;
            }
        }

        return (maximum, maximumIndex);
    }
}
