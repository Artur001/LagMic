using LagMic.Core.Audio;
using LagMic.Core.Processing;

namespace LagMic.Core.Tests;

public sealed class LagSimulationEngineTests
{
    [Fact]
    public void CleanConfigurationIsSampleExactAcrossBlockPartitions()
    {
        var config = NeutralConfig(enabled: false);
        using var engine = new LagSimulationEngine(config, seed: 7);
        var input = MakeSignal(2_401);
        var output = new float[input.Length];
        var partitions = new[] { 1, 7, 64, 127, 480, 3, 719, 1_000 };
        var position = 0;

        foreach (var requested in partitions)
        {
            if (position >= input.Length)
            {
                break;
            }

            var count = Math.Min(requested, input.Length - position);
            engine.Process(
                input.AsSpan(position, count),
                output.AsSpan(position, count),
                new ProcessingContext(position));
            position += count;
        }

        if (position < input.Length)
        {
            engine.Process(input.AsSpan(position), output.AsSpan(position), new ProcessingContext(position));
        }

        Assert.Equal(input, output);
    }

    [Fact]
    public void ZeroMasterIntensityIsSampleExactEvenWhenLagIsEnabled()
    {
        var config = ProcessingConfig.Default with
        {
            Enabled = true,
            MasterIntensity = 0f,
            PacketLossProbability = 1f,
            StutterProbability = 1f,
            FreezeProbability = 1f,
            LatencySpikeProbability = 1f,
            BufferBurstProbability = 1f,
            ConnectionCutProbability = 1f,
            QualityLoss = 1f,
        };
        using var engine = new LagSimulationEngine(config, seed: 12);
        var input = MakeSignal(48_000);
        var output = new float[input.Length];

        engine.Process(input, output, new ProcessingContext(0));

        Assert.Equal(input, output);
        Assert.Equal(LagMic.Core.Network.NetworkConditionState.Good, engine.GetMetrics().NetworkState);
        Assert.Equal(0f, engine.GetMetrics().EffectiveDelayMs);
    }

    [Fact]
    public void SameSeedAndCommandsProduceExactlySameSamples()
    {
        var config = ProcessingConfig.Default.Normalize() with { Enabled = true, MasterIntensity = 0.8f };
        using var left = new LagSimulationEngine(config, seed: 9981);
        using var right = new LagSimulationEngine(config, seed: 9981);
        var input = MakeSignal(48_000);
        var leftOutput = new float[480];
        var rightOutput = new float[480];

        for (var offset = 0; offset < input.Length; offset += 480)
        {
            if (offset == 9_600)
            {
                Assert.True(left.TryEnqueueCommand(new(ProcessingCommandType.TriggerSevereLag)));
                Assert.True(right.TryEnqueueCommand(new(ProcessingCommandType.TriggerSevereLag)));
            }

            left.Process(input.AsSpan(offset, 480), leftOutput, new ProcessingContext(offset));
            right.Process(input.AsSpan(offset, 480), rightOutput, new ProcessingContext(offset));
            Assert.Equal(leftOutput, rightOutput);
        }

        Assert.Equal(left.GetMetrics().NetworkState, right.GetMetrics().NetworkState);
        Assert.Equal(left.GetMetrics().EffectiveDelayMs, right.GetMetrics().EffectiveDelayMs);
    }

    [Fact]
    public void ImpairedOutputIsInvariantToHostBlockPartitioning()
    {
        var config = ProcessingConfig.Default with
        {
            Enabled = true,
            MasterIntensity = 0.9f,
            PacketLossProbability = 0.8f,
            StutterProbability = 0.8f,
            FreezeProbability = 0.5f,
            LatencySpikeProbability = 0.8f,
            BufferBurstProbability = 0.8f,
            ConnectionCutProbability = 0.2f,
        };
        using var fixedBlocks = new LagSimulationEngine(config, seed: 923);
        using var irregularBlocks = new LagSimulationEngine(config, seed: 923);
        var input = MakeSignal(96_000);
        var fixedOutput = new float[input.Length];
        var irregularOutput = new float[input.Length];

        for (var offset = 0; offset < input.Length; offset += 480)
        {
            fixedBlocks.Process(
                input.AsSpan(offset, 480),
                fixedOutput.AsSpan(offset, 480),
                new ProcessingContext(offset));
        }

        var pattern = new[] { 1, 7, 31, 127, 479, 2, 883, 64 };
        var position = 0;
        var patternIndex = 0;
        while (position < input.Length)
        {
            var count = Math.Min(pattern[patternIndex++ % pattern.Length], input.Length - position);
            irregularBlocks.Process(
                input.AsSpan(position, count),
                irregularOutput.AsSpan(position, count),
                new ProcessingContext(position));
            position += count;
        }

        Assert.Equal(fixedOutput, irregularOutput);
    }

    [Fact]
    public void ConnectionCutUsesFadesAndProducesBoundedSilence()
    {
        var config = NeutralConfig(enabled: true) with
        {
            MasterIntensity = 1f,
            ConnectionCutMaxMs = 300,
            ConnectionCutMinMs = 300,
        };
        using var engine = new LagSimulationEngine(config, seed: 4);
        var input = Enumerable.Repeat(0.5f, 48_000).ToArray();
        var output = new float[input.Length];
        engine.Process(input.AsSpan(0, 480), output.AsSpan(0, 480), new ProcessingContext(0));
        Assert.True(engine.TryEnqueueCommand(new(ProcessingCommandType.TriggerConnectionCut)));

        for (var offset = 480; offset < input.Length; offset += 480)
        {
            engine.Process(input.AsSpan(offset, 480), output.AsSpan(offset, 480), new ProcessingContext(offset));
        }

        var cutStart = 480;
        Assert.InRange(output[cutStart], 0.45f, 0.5f);
        Assert.Contains(output.AsSpan(cutStart + 1_000, 5_000).ToArray(), sample => MathF.Abs(sample) < 0.0001f);
        Assert.All(output, sample => Assert.InRange(sample, -1f, 1f));
        Assert.True(MaxAdjacentDelta(output) < 0.02f);
    }

    [Fact]
    public void ReturnToCleanCannotBeLostWhenCommandQueueIsFull()
    {
        var config = NeutralConfig(enabled: true);
        using var engine = new LagSimulationEngine(config, commandCapacity: 2, seed: 4);
        Assert.True(engine.TryEnqueueCommand(new(ProcessingCommandType.TriggerSevereLag)));
        Assert.True(engine.TryEnqueueCommand(new(ProcessingCommandType.TriggerConnectionCut)));
        Assert.False(engine.TryEnqueueCommand(new(ProcessingCommandType.TriggerSevereLag)));
        engine.RequestReturnToClean();

        var input = Enumerable.Repeat(0.25f, 960).ToArray();
        var output = new float[input.Length];
        engine.Process(input, output, new ProcessingContext(0));

        Assert.True(engine.GetMetrics().CommandsRejected >= 1);
        Assert.Equal(input[^1], output[^1]);
    }

    [Fact]
    public void NonFiniteInputIsSanitizedAndOutputRemainsBounded()
    {
        using var engine = new LagSimulationEngine(NeutralConfig(enabled: false));
        var input = new[] { float.NaN, float.PositiveInfinity, float.NegativeInfinity, 4f, -4f, 0.25f };
        var output = new float[input.Length];

        engine.Process(input, output, new ProcessingContext(0));

        Assert.All(output, sample => Assert.True(float.IsFinite(sample)));
        Assert.All(output, sample => Assert.InRange(sample, -1f, 1f));
        Assert.Equal(3, engine.GetMetrics().InvalidInputSamples);
    }

    [Fact]
    public void ProcessAllocatesNoManagedMemoryAfterWarmup()
    {
        using var engine = new LagSimulationEngine(ProcessingConfig.Default with { Enabled = true }, seed: 17);
        var input = MakeSignal(480);
        var output = new float[480];
        // Exercise state transitions and let tiered JIT compilation settle before
        // measuring. A short warmup can report runtime/JIT bookkeeping as DSP work
        // when this test runs concurrently with the rest of the suite.
        const int warmupQuanta = 2_000;
        for (var index = 0; index < warmupQuanta; index++)
        {
            engine.Process(input, output, new ProcessingContext(index * 480L));
        }

        var before = GC.GetAllocatedBytesForCurrentThread();
        for (var index = 0; index < 2_000; index++)
        {
            engine.Process(input, output, new ProcessingContext((index + warmupQuanta) * 480L));
        }

        var allocated = GC.GetAllocatedBytesForCurrentThread() - before;
        Assert.Equal(0, allocated);
    }

    [Fact]
    public void LatencyBufferingPreservesPitchInsteadOfSlowingTheVoice()
    {
        var config = NeutralConfig(enabled: true) with
        {
            MasterIntensity = 1f,
            BaseLatencyMs = 400,
            MaximumLatencyMs = 400,
            LatencyEnabled = true,
        };
        using var engine = new LagSimulationEngine(config, seed: 41);
        const float toneFrequency = 1_000f;
        var input = MakeTone(48_000, toneFrequency);
        var output = new float[input.Length];

        engine.Process(input, output, new ProcessingContext(0));

        // The old variable-rate transport played this interval at 0.5x, producing
        // a strong 500 Hz tone. Packet-style buffering must retain the 1 kHz pitch.
        var bufferingInterval = output.AsSpan(960, 16_000);
        var originalPitchEnergy = ToneEnergy(bufferingInterval, toneFrequency);
        var halfPitchEnergy = ToneEnergy(bufferingInterval, toneFrequency / 2f);
        Assert.True(originalPitchEnergy > halfPitchEnergy * 25d,
            $"Expected preserved pitch; 1 kHz energy={originalPitchEnergy}, 500 Hz energy={halfPitchEnergy}.");
    }

    [Fact]
    public void LongRunMaintainsFiniteBoundedSamplesAndMetrics()
    {
        var config = ProcessingConfig.Default with
        {
            Enabled = true,
            MasterIntensity = 1f,
            PacketLossProbability = 1f,
            StutterProbability = 1f,
            FreezeProbability = 1f,
            LatencySpikeProbability = 1f,
            BufferBurstProbability = 1f,
            ConnectionCutProbability = 0.5f,
            QualityLoss = 1f,
        };
        using var engine = new LagSimulationEngine(config, seed: 1776);
        var input = MakeSignal(480);
        var output = new float[480];

        for (var quantum = 0; quantum < 20_000; quantum++)
        {
            engine.Process(input, output, new ProcessingContext(quantum * 480L));
            Assert.All(output, sample =>
            {
                Assert.True(float.IsFinite(sample));
                Assert.InRange(sample, -1f, 1f);
            });
        }

        var metrics = engine.GetMetrics();
        Assert.Equal(20_000L * 480L, metrics.ProcessedSamples);
        Assert.InRange(metrics.EffectiveDelayMs, 0f, 2_000f);
    }

    private static ProcessingConfig NeutralConfig(bool enabled) => new ProcessingConfig
    {
        Enabled = enabled,
        MasterIntensity = 0f,
        PacketLossProbability = 0f,
        StutterProbability = 0f,
        FreezeProbability = 0f,
        LatencySpikeProbability = 0f,
        BufferBurstProbability = 0f,
        ConnectionCutProbability = 0f,
        BaseLatencyMs = 0,
        MaximumLatencyMs = 0,
        JitterMs = 0,
        QualityLoss = 0f,
    };

    private static float[] MakeSignal(int length)
    {
        var result = new float[length];
        for (var index = 0; index < result.Length; index++)
        {
            result[index] = 0.42f * MathF.Sin(2f * MathF.PI * 227f * index / 48_000f);
        }

        return result;
    }

    private static float[] MakeTone(int length, float frequency)
    {
        var result = new float[length];
        for (var index = 0; index < result.Length; index++)
        {
            result[index] = 0.42f * MathF.Sin(2f * MathF.PI * frequency * index / 48_000f);
        }

        return result;
    }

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

    private static float MaxAdjacentDelta(float[] samples)
    {
        var maximum = 0f;
        for (var index = 1; index < samples.Length; index++)
        {
            maximum = Math.Max(maximum, MathF.Abs(samples[index] - samples[index - 1]));
        }

        return maximum;
    }
}
