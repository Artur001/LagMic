using System.Buffers.Binary;
using LagMic.Audio.Windows.Session;
using NAudio.Wave;

namespace LagMic.Audio.Windows.Tests;

public sealed class SampleConversionTests
{
    [Theory]
    [InlineData(8)]
    [InlineData(16)]
    [InlineData(24)]
    [InlineData(32)]
    public void IsSupported_AcceptsPcmBitDepths(int bitsPerSample) =>
        Assert.True(SampleConversion.IsSupported(new WaveFormat(48_000, bitsPerSample, 1)));

    [Fact]
    public void IsSupported_AcceptsIeeeFloat() =>
        Assert.True(SampleConversion.IsSupported(WaveFormat.CreateIeeeFloatWaveFormat(48_000, 2)));

    [Fact]
    public void IsSupported_RejectsUnsupportedEncoding()
    {
        var format = WaveFormat.CreateCustomFormat(WaveFormatEncoding.MuLaw, 8_000, 1, 8_000, 1, 8);

        Assert.False(SampleConversion.IsSupported(format));
    }

    [Fact]
    public void ToMonoFloat_ConvertsPcm16Extremes()
    {
        var source = new byte[6];
        BinaryPrimitives.WriteInt16LittleEndian(source.AsSpan(0), short.MinValue);
        BinaryPrimitives.WriteInt16LittleEndian(source.AsSpan(2), 0);
        BinaryPrimitives.WriteInt16LittleEndian(source.AsSpan(4), short.MaxValue);
        Span<float> destination = stackalloc float[3];

        var frames = SampleConversion.ToMonoFloat(source, new WaveFormat(48_000, 16, 1), destination);

        Assert.Equal(3, frames);
        Assert.Equal(-1f, destination[0]);
        Assert.Equal(0f, destination[1]);
        Assert.Equal(32_767f / 32_768f, destination[2]);
    }

    [Fact]
    public void ToMonoFloat_ConvertsPcm8AsUnsigned()
    {
        byte[] source = [0, 128, 255];
        Span<float> destination = stackalloc float[3];

        var frames = SampleConversion.ToMonoFloat(source, new WaveFormat(48_000, 8, 1), destination);

        Assert.Equal(3, frames);
        Assert.Equal(new float[] { -1f, 0f, 127f / 128f }, destination.ToArray());
    }

    [Fact]
    public void ToMonoFloat_SignExtendsPcm24()
    {
        byte[] source = [0x00, 0x00, 0x80, 0xFF, 0xFF, 0x7F];
        Span<float> destination = stackalloc float[2];

        var frames = SampleConversion.ToMonoFloat(source, new WaveFormat(48_000, 24, 1), destination);

        Assert.Equal(2, frames);
        Assert.Equal(-1f, destination[0]);
        Assert.Equal(8_388_607f / 8_388_608f, destination[1]);
    }

    [Fact]
    public void ToMonoFloat_ConvertsPcm32()
    {
        var source = new byte[8];
        BinaryPrimitives.WriteInt32LittleEndian(source.AsSpan(0), int.MinValue);
        BinaryPrimitives.WriteInt32LittleEndian(source.AsSpan(4), int.MaxValue);
        Span<float> destination = stackalloc float[2];

        var frames = SampleConversion.ToMonoFloat(source, new WaveFormat(48_000, 32, 1), destination);

        Assert.Equal(2, frames);
        Assert.Equal(-1f, destination[0]);
        Assert.InRange(destination[1], 0.9999999f, 1f);
    }

    [Fact]
    public void ToMonoFloat_DownmixesChannelsAndClampsTheResult()
    {
        var source = new byte[8];
        WriteFloat(source.AsSpan(0), 0.75f);
        WriteFloat(source.AsSpan(4), -0.25f);
        Span<float> destination = stackalloc float[1];

        var frames = SampleConversion.ToMonoFloat(
            source,
            WaveFormat.CreateIeeeFloatWaveFormat(48_000, 2),
            destination);

        Assert.Equal(1, frames);
        Assert.Equal(0.25f, destination[0]);
    }

    [Fact]
    public void ToMonoFloat_ReplacesNonFiniteFloatSamplesWithSilence()
    {
        var source = new byte[16];
        WriteFloat(source.AsSpan(0), float.NaN);
        WriteFloat(source.AsSpan(4), float.PositiveInfinity);
        WriteFloat(source.AsSpan(8), float.NegativeInfinity);
        WriteFloat(source.AsSpan(12), 0.5f);
        Span<float> destination = stackalloc float[4];

        var frames = SampleConversion.ToMonoFloat(
            source,
            WaveFormat.CreateIeeeFloatWaveFormat(48_000, 1),
            destination);

        Assert.Equal(4, frames);
        Assert.Equal(new float[] { 0f, 0f, 0f, 0.5f }, destination.ToArray());
    }

    [Fact]
    public void ToMonoFloat_IgnoresTrailingPartialFrameAndHonorsDestinationLength()
    {
        byte[] source = [0, 0, 0, 0, 1];
        Span<float> destination = stackalloc float[] { 9f };

        var frames = SampleConversion.ToMonoFloat(source, new WaveFormat(48_000, 16, 1), destination);

        Assert.Equal(1, frames);
        Assert.Equal(0f, destination[0]);
    }

    [Fact]
    public void ToMonoFloat_DecodesWasapiExtensibleFloatFormat()
    {
        var source = new byte[8];
        WriteFloat(source.AsSpan(0), 0.75f);
        WriteFloat(source.AsSpan(4), -0.25f);
        Span<float> destination = stackalloc float[1];

        var frames = SampleConversion.ToMonoFloat(
            source,
            new WaveFormatExtensible(48_000, 32, 2),
            destination);

        Assert.Equal(1, frames);
        Assert.Equal(0.25f, destination[0]);
    }

    [Fact]
    public void ToMonoFloat_UnsupportedEncodingProducesFiniteSilence()
    {
        var format = WaveFormat.CreateCustomFormat(WaveFormatEncoding.MuLaw, 8_000, 1, 8_000, 1, 8);
        Span<float> destination = stackalloc float[] { 9f, 9f };

        var frames = SampleConversion.ToMonoFloat(new byte[] { 0x00, 0xFF }, format, destination);

        Assert.Equal(2, frames);
        Assert.Equal(new float[] { 0f, 0f }, destination.ToArray());
    }

    private static void WriteFloat(Span<byte> destination, float value) =>
        BinaryPrimitives.WriteInt32LittleEndian(destination, BitConverter.SingleToInt32Bits(value));
}
