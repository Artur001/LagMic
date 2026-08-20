using LagMic.Core.Processing;

namespace LagMic.Core.Tests;

public sealed class ProcessingConfigTests
{
    [Fact]
    public void NormalizeClampsMalformedValuesAndOrderedRanges()
    {
        var malformed = new ProcessingConfig
        {
            MasterIntensity = float.NaN,
            PacketLossProbability = -2f,
            DropoutMinMs = -20,
            DropoutMaxMs = -1,
            StutterRepeatMin = 99,
            StutterRepeatMax = -4,
            BaseLatencyMs = 9_000,
            MaximumLatencyMs = 8_000,
            QualityLoss = float.PositiveInfinity,
        };

        var normalized = malformed.Normalize(2_000);

        Assert.Equal(0f, normalized.MasterIntensity);
        Assert.Equal(0f, normalized.PacketLossProbability);
        Assert.True(normalized.DropoutMinMs >= 1);
        Assert.True(normalized.DropoutMaxMs >= normalized.DropoutMinMs);
        Assert.Equal(32, normalized.StutterRepeatMin);
        Assert.Equal(32, normalized.StutterRepeatMax);
        Assert.Equal(2_000, normalized.MaximumLatencyMs);
        Assert.Equal(2_000, normalized.BaseLatencyMs);
        Assert.Equal(0f, normalized.QualityLoss);
    }
}
