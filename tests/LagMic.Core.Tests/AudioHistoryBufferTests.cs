using LagMic.Core.Processing;

namespace LagMic.Core.Tests;

public sealed class AudioHistoryBufferTests
{
    [Fact]
    public void WrapInvalidatesOnlyExpiredAbsolutePositions()
    {
        var ring = new AudioHistoryBuffer(4);
        for (var sample = 0; sample < 10; sample++)
        {
            ring.Write(sample);
        }

        Assert.Equal(4, ring.Capacity);
        Assert.False(ring.TryRead(5, out _));
        Assert.True(ring.TryRead(6, out var oldest));
        Assert.Equal(6f, oldest);
        Assert.True(ring.TryRead(9, out var newest));
        Assert.Equal(9f, newest);
        Assert.False(ring.TryRead(10, out _));
    }

    [Fact]
    public void FractionalReadInterpolatesAcrossPhysicalWrap()
    {
        var ring = new AudioHistoryBuffer(4);
        for (var sample = 0; sample < 9; sample++)
        {
            ring.Write(sample);
        }

        Assert.True(ring.TryReadLinear(7.5, out var value));
        Assert.Equal(7.5f, value);
    }

    [Fact]
    public void LogicalResetDoesNotExposeStaleSamples()
    {
        var ring = new AudioHistoryBuffer(4);
        ring.Write(0.75f);
        ring.ResetLogical();

        Assert.False(ring.TryRead(0, out _));
        ring.Write(-0.25f);
        Assert.True(ring.TryRead(0, out var current));
        Assert.Equal(-0.25f, current);
    }
}
