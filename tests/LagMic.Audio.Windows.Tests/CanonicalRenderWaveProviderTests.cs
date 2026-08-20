using System.Buffers.Binary;
using LagMic.Audio.Windows.Session;
using NAudio.Wave;

namespace LagMic.Audio.Windows.Tests;

public sealed class CanonicalRenderWaveProviderTests
{
    [Fact]
    public void Constructor_RejectsUnsupportedRenderEncoding()
    {
        var ring = new SpscFloatRingBuffer(8);
        var format = WaveFormat.CreateCustomFormat(WaveFormatEncoding.MuLaw, 8_000, 1, 8_000, 1, 8);

        var exception = Assert.Throws<NotSupportedException>(() => new CanonicalRenderWaveProvider(ring, format));

        Assert.Contains("render endpoint", exception.Message, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Read_DuplicatesMonoFloatAcrossChannels()
    {
        var (provider, _) = CreateProvider(WaveFormat.CreateIeeeFloatWaveFormat(48_000, 2), 0.5f);
        var output = new byte[8];

        Assert.Equal(output.Length, provider.Read(output, 0, output.Length));

        Assert.Equal(0.5f, ReadFloat(output.AsSpan(0, 4)));
        Assert.Equal(0.5f, ReadFloat(output.AsSpan(4, 4)));
    }

    [Theory]
    [InlineData(8)]
    [InlineData(16)]
    [InlineData(24)]
    [InlineData(32)]
    public void Read_ConvertsAndClipsPcmFormats(int bitsPerSample)
    {
        var format = new WaveFormat(48_000, bitsPerSample, 1);
        var (provider, _) = CreateProvider(format, 2f);
        var output = new byte[bitsPerSample / 8];

        provider.Read(output, 0, output.Length);

        switch (bitsPerSample)
        {
            case 8:
                Assert.Equal(255, output[0]);
                break;
            case 16:
                Assert.Equal(short.MaxValue, BinaryPrimitives.ReadInt16LittleEndian(output));
                break;
            case 24:
                Assert.Equal(new byte[] { 0xFF, 0xFF, 0x7F }, output);
                break;
            case 32:
                Assert.Equal(int.MaxValue, BinaryPrimitives.ReadInt32LittleEndian(output));
                break;
        }
    }

    [Theory]
    [InlineData(16)]
    [InlineData(32)]
    public void Read_SupportsWasapiExtensibleFormats(int bitsPerSample)
    {
        var format = new WaveFormatExtensible(48_000, bitsPerSample, 2);
        var (provider, _) = CreateProvider(format, 0.5f);
        var output = new byte[format.BlockAlign];

        provider.Read(output, 0, output.Length);

        if (bitsPerSample == 16)
        {
            Assert.Equal(16_384, BinaryPrimitives.ReadInt16LittleEndian(output.AsSpan(0, 2)));
            Assert.Equal(16_384, BinaryPrimitives.ReadInt16LittleEndian(output.AsSpan(2, 2)));
        }
        else
        {
            Assert.Equal(0.5f, ReadFloat(output.AsSpan(0, 4)));
            Assert.Equal(0.5f, ReadFloat(output.AsSpan(4, 4)));
        }
    }

    [Fact]
    public void Read_UnderflowFillsSilenceAndIncrementsMetric()
    {
        var ring = new SpscFloatRingBuffer(8);
        var provider = new CanonicalRenderWaveProvider(ring, WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1));
        var output = Enumerable.Repeat((byte)0xFF, 64).ToArray();

        Assert.Equal(output.Length, provider.Read(output, 0, output.Length));

        Assert.All(output, value => Assert.Equal(0, value));
        Assert.True(provider.Underruns > 0);
    }

    [Fact]
    public void Read_ClockCorrectionStaysWithinOneThousandPpm()
    {
        var ring = new SpscFloatRingBuffer(16_384);
        var source = Enumerable.Repeat(0.25f, 16_000).ToArray();
        Assert.Equal(source.Length, ring.Write(source));
        var provider = new CanonicalRenderWaveProvider(ring, WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1));
        var output = new byte[10_000 * 4];

        provider.Read(output, 0, output.Length);

        var consumed = source.Length - ring.Count;
        Assert.InRange(consumed, 10_000, 10_012);
        Assert.Equal(0, provider.Underruns);
    }

    [Fact]
    public void StartupFillFrames_MatchesTheClockControllerTargetAndAvoidsInitialUnderflow()
    {
        var ring = new SpscFloatRingBuffer(16_384);
        var provider = new CanonicalRenderWaveProvider(
            ring,
            WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1));
        var prefill = Enumerable.Repeat(0.25f, provider.StartupFillFrames).ToArray();
        Assert.Equal(prefill.Length, ring.Write(prefill));
        var output = new byte[480 * sizeof(float)];

        provider.Read(output, 0, output.Length);

        Assert.Equal(1_920, provider.StartupFillFrames);
        Assert.Equal(0, provider.Underruns);
    }

    [Fact]
    public void Read_ClearsTrailingPartialFrame()
    {
        var (provider, _) = CreateProvider(WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1), 0.5f);
        var output = Enumerable.Repeat((byte)0xFF, 6).ToArray();

        Assert.Equal(output.Length, provider.Read(output, 0, output.Length));

        Assert.Equal(0.5f, ReadFloat(output.AsSpan(0, 4)));
        Assert.Equal(0, output[4]);
        Assert.Equal(0, output[5]);
    }

    [Fact]
    public void Read_SanitizesNonFiniteSamplesAtTheDeviceBoundary()
    {
        var (provider, _) = CreateProvider(WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1), float.NaN);
        var output = new byte[4];

        provider.Read(output, 0, output.Length);

        Assert.Equal(0f, ReadFloat(output));
    }

    private static (CanonicalRenderWaveProvider Provider, SpscFloatRingBuffer Ring) CreateProvider(
        WaveFormat format,
        float value)
    {
        var ring = new SpscFloatRingBuffer(8);
        Assert.Equal(8, ring.Write(Enumerable.Repeat(value, 8).ToArray()));
        return (new CanonicalRenderWaveProvider(ring, format), ring);
    }

    private static float ReadFloat(ReadOnlySpan<byte> source) =>
        BitConverter.Int32BitsToSingle(BinaryPrimitives.ReadInt32LittleEndian(source));
}
