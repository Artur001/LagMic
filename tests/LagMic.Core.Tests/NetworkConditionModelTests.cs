using LagMic.Core.Network;
using LagMic.Core.Processing;

namespace LagMic.Core.Tests;

public sealed class NetworkConditionModelTests
{
    [Fact]
    public void SameSeedProducesIdenticalCorrelatedPlans()
    {
        var config = ProcessingConfig.Default with { Enabled = true, MasterIntensity = 0.9f };
        var left = new NetworkConditionModel(48_000, 12345);
        var right = new NetworkConditionModel(48_000, 12345);

        for (var quantum = 0; quantum < 10_000; quantum++)
        {
            var a = left.Advance(config);
            var b = right.Advance(config);

            Assert.Equal(a.State, b.State);
            Assert.Equal(a.TargetDelayFrames, b.TargetDelayFrames);
            Assert.Equal(a.Quality, b.Quality);
            Assert.Equal(a.StartDropout, b.StartDropout);
            Assert.Equal(a.DropoutFrames, b.DropoutFrames);
            Assert.Equal(a.StartStutter, b.StartStutter);
            Assert.Equal(a.StartFreeze, b.StartFreeze);
            Assert.Equal(a.StartCut, b.StartCut);
        }
    }

    [Fact]
    public void ForceSevereMovesModelToCongestionAtNextQuantum()
    {
        var model = new NetworkConditionModel(48_000, 42);
        model.ForceSevere();

        var plan = model.Advance(ProcessingConfig.Default with { MasterIntensity = 1f });

        Assert.Equal(NetworkConditionState.Congested, plan.State);
        Assert.True(plan.TargetDelayFrames > 0f);
        Assert.True(plan.Quality > 0f);
    }
}
