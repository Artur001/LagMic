using LagMic.Audio.Windows.Session;

namespace LagMic.Audio.Windows.Tests;

public sealed class SpscFloatRingBufferTests
{
    [Theory]
    [InlineData(2, 2)]
    [InlineData(3, 4)]
    [InlineData(4, 4)]
    [InlineData(5, 8)]
    public void Constructor_RoundsCapacityUpToPowerOfTwo(int requested, int expected)
    {
        var ring = new SpscFloatRingBuffer(requested);

        Assert.Equal(expected, ring.Capacity);
        Assert.Equal(0, ring.Count);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1)]
    [InlineData(16_777_217)]
    public void Constructor_RejectsUnsafeCapacity(int requested) =>
        Assert.Throws<ArgumentOutOfRangeException>(() => new SpscFloatRingBuffer(requested));

    [Fact]
    public void ReadAndWrite_PreserveOrderAcrossWrap()
    {
        var ring = new SpscFloatRingBuffer(4);
        Assert.Equal(3, ring.Write(new float[] { 1, 2, 3 }));

        Span<float> prefix = stackalloc float[2];
        Assert.Equal(2, ring.Read(prefix));
        Assert.Equal(new float[] { 1, 2 }, prefix.ToArray());

        Assert.Equal(3, ring.Write(new float[] { 4, 5, 6 }));
        Span<float> result = stackalloc float[4];
        Assert.Equal(4, ring.Read(result));
        Assert.Equal(new float[] { 3, 4, 5, 6 }, result.ToArray());
        Assert.Equal(0, ring.Count);
    }

    [Fact]
    public void Overflow_IsBoundedAndDoesNotOverwriteUnreadSamples()
    {
        var ring = new SpscFloatRingBuffer(4);

        Assert.Equal(4, ring.Write(new float[] { 1, 2, 3, 4, 5, 6 }));
        Assert.Equal(4, ring.Count);
        Assert.Equal(0, ring.Write(new float[] { 7 }));

        Span<float> result = stackalloc float[8];
        var read = ring.Read(result);
        Assert.Equal(4, read);
        Assert.Equal(new float[] { 1, 2, 3, 4 }, result[..read].ToArray());
    }

    [Fact]
    public void WriteDroppingOldest_KeepsTheNewestBoundedWindow()
    {
        var ring = new SpscFloatRingBuffer(4);
        Assert.Equal(0, ring.WriteDroppingOldest(new float[] { 1, 2, 3 }));

        Assert.Equal(3, ring.WriteDroppingOldest(new float[] { 4, 5, 6, 7 }));
        Assert.Equal(4, ring.Count);

        Span<float> result = stackalloc float[4];
        Assert.Equal(4, ring.Read(result));
        Assert.Equal(new float[] { 4, 5, 6, 7 }, result.ToArray());
    }

    [Fact]
    public async Task WriteDroppingOldest_IsOrderedAndAccountsForEverySampleUnderContention()
    {
        const int sampleCount = 500_000;
        var ring = new SpscFloatRingBuffer(64);
        var producerFinished = 0;
        long dropped = 0;
        var consumed = new List<int>();

        var producer = Task.Run(() =>
        {
            var next = 0;
            var chunk = new float[127];
            while (next < sampleCount)
            {
                var count = Math.Min(chunk.Length, sampleCount - next);
                for (var index = 0; index < count; index++)
                {
                    chunk[index] = next + index;
                }

                dropped += ring.WriteDroppingOldest(chunk.AsSpan(0, count));
                next += count;
            }

            Volatile.Write(ref producerFinished, 1);
        });

        var consumer = Task.Run(() =>
        {
            var chunk = new float[43];
            while (Volatile.Read(ref producerFinished) == 0 || ring.Count != 0)
            {
                var read = ring.Read(chunk);
                for (var index = 0; index < read; index++)
                {
                    consumed.Add((int)chunk[index]);
                }

                if (read == 0)
                {
                    Thread.Yield();
                }
            }
        });

        await Task.WhenAll(producer, consumer).WaitAsync(TimeSpan.FromSeconds(10));

        Assert.Equal(sampleCount, dropped + consumed.Count);
        Assert.Equal(sampleCount - 1, consumed[^1]);
        for (var index = 1; index < consumed.Count; index++)
        {
            Assert.True(consumed[index] > consumed[index - 1]);
        }
    }

    [Fact]
    public void Underflow_ReturnsAvailableSamplesOnlyAndLeavesRemainderUntouched()
    {
        var ring = new SpscFloatRingBuffer(4);
        Assert.Equal(2, ring.Write(new float[] { 0.25f, -0.5f }));
        Span<float> result = stackalloc float[] { 9, 9, 9, 9 };

        var read = ring.Read(result);

        Assert.Equal(2, read);
        Assert.Equal(0.25f, result[0]);
        Assert.Equal(-0.5f, result[1]);
        Assert.Equal(9f, result[2]);
        Assert.Equal(9f, result[3]);
    }

    [Fact]
    public void Clear_DiscardsQueuedSamplesAndAllowsReuse()
    {
        var ring = new SpscFloatRingBuffer(4);
        Assert.Equal(3, ring.Write(new float[] { 1, 2, 3 }));

        ring.Clear();

        Assert.Equal(0, ring.Count);
        Span<float> empty = stackalloc float[1];
        Assert.Equal(0, ring.Read(empty));
        Assert.Equal(2, ring.Write(new float[] { 4, 5 }));
        Span<float> result = stackalloc float[2];
        Assert.Equal(2, ring.Read(result));
        Assert.Equal(new float[] { 4, 5 }, result.ToArray());
    }

    [Fact]
    public async Task SingleProducerSingleConsumer_PreservesEverySampleUnderContention()
    {
        const int sampleCount = 200_000;
        var ring = new SpscFloatRingBuffer(128);
        var consumed = new float[sampleCount];

        var producer = Task.Run(() =>
        {
            var next = 0;
            var chunk = new float[31];
            while (next < sampleCount)
            {
                var requested = Math.Min(chunk.Length, sampleCount - next);
                for (var i = 0; i < requested; i++)
                {
                    chunk[i] = next + i;
                }

                var written = ring.Write(chunk.AsSpan(0, requested));
                next += written;
                if (written == 0)
                {
                    Thread.Yield();
                }
            }
        });

        var consumer = Task.Run(() =>
        {
            var next = 0;
            while (next < sampleCount)
            {
                var read = ring.Read(consumed.AsSpan(next, Math.Min(47, sampleCount - next)));
                next += read;
                if (read == 0)
                {
                    Thread.Yield();
                }
            }
        });

        await Task.WhenAll(producer, consumer).WaitAsync(TimeSpan.FromSeconds(10));

        for (var i = 0; i < consumed.Length; i++)
        {
            Assert.Equal(i, consumed[i]);
        }
    }
}
