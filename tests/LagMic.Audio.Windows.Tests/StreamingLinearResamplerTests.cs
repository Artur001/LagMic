using LagMic.Audio.Windows.Session;

namespace LagMic.Audio.Windows.Tests;

public sealed class StreamingLinearResamplerTests
{
    [Theory]
    [InlineData(0, 48_000)]
    [InlineData(-1, 48_000)]
    [InlineData(48_000, 0)]
    [InlineData(48_000, -1)]
    public void Constructor_RejectsInvalidRates(int inputRate, int outputRate) =>
        Assert.Throws<ArgumentOutOfRangeException>(() => new StreamingLinearResampler(inputRate, outputRate));

    [Fact]
    public void Process_AtEqualRatesIsSampleExactAcrossCalls()
    {
        var resampler = new StreamingLinearResampler(48_000, 48_000);
        Span<float> first = stackalloc float[3];
        Span<float> second = stackalloc float[2];

        Assert.Equal(3, resampler.Process(new float[] { -1f, -0.5f, 0f }, first));
        Assert.Equal(2, resampler.Process(new float[] { 0.5f, 1f }, second));

        Assert.Equal(new float[] { -1f, -0.5f, 0f }, first.ToArray());
        Assert.Equal(new float[] { 0.5f, 1f }, second.ToArray());
    }

    [Fact]
    public void Process_UpsamplesWithLinearInterpolation()
    {
        var resampler = new StreamingLinearResampler(24_000, 48_000);
        Span<float> output = stackalloc float[8];

        var written = resampler.Process(new float[] { 0f, 1f, 2f }, output);

        Assert.Equal(5, written);
        Assert.Equal(new float[] { 0f, 0.5f, 1f, 1.5f, 2f }, output[..written].ToArray());
    }

    [Fact]
    public void Process_DownsamplesAtTheCorrectPositions()
    {
        var resampler = new StreamingLinearResampler(48_000, 24_000);
        Span<float> output = stackalloc float[8];

        var written = resampler.Process(new float[] { 0f, 1f, 2f, 3f, 4f }, output);

        Assert.Equal(3, written);
        Assert.Equal(new float[] { 0f, 2f, 4f }, output[..written].ToArray());
    }

    [Fact]
    public void Process_IsInvariantToInputPacketPartitioning()
    {
        var input = Enumerable.Range(0, 1_000).Select(index => MathF.Sin(index * 0.031f)).ToArray();
        var whole = new StreamingLinearResampler(44_100, 48_000);
        var partitioned = new StreamingLinearResampler(44_100, 48_000);
        var wholeOutput = new float[2_000];
        var partitionedOutput = new float[2_000];

        var wholeCount = whole.Process(input, wholeOutput);
        var inputOffset = 0;
        var outputOffset = 0;
        int[] packetSizes = [1, 7, 64, 13, 127, 3, 89];
        var packet = 0;
        while (inputOffset < input.Length)
        {
            var count = Math.Min(packetSizes[packet++ % packetSizes.Length], input.Length - inputOffset);
            outputOffset += partitioned.Process(input.AsSpan(inputOffset, count), partitionedOutput.AsSpan(outputOffset));
            inputOffset += count;
        }

        Assert.Equal(wholeCount, outputOffset);
        Assert.Equal(wholeOutput.AsSpan(0, wholeCount).ToArray(), partitionedOutput.AsSpan(0, outputOffset).ToArray());
    }

    [Fact]
    public void Process_WithEmptyInputWritesNothing()
    {
        var resampler = new StreamingLinearResampler(48_000, 48_000);
        Span<float> output = stackalloc float[] { 9f };

        Assert.Equal(0, resampler.Process(ReadOnlySpan<float>.Empty, output));
        Assert.Equal(9f, output[0]);
    }
}
