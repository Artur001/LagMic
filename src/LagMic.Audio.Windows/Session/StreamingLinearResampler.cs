namespace LagMic.Audio.Windows.Session;

/// <summary>Allocation-free streaming mono resampler used at the capture boundary.</summary>
internal sealed class StreamingLinearResampler
{
    private readonly double _outputStep;
    private long _sourcePosition;
    private double _nextOutputPosition;
    private float _previous;
    private bool _started;

    public StreamingLinearResampler(int inputSampleRate, int outputSampleRate)
    {
        if (inputSampleRate <= 0 || outputSampleRate <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(inputSampleRate));
        }

        _outputStep = (double)inputSampleRate / outputSampleRate;
    }

    public int Process(ReadOnlySpan<float> input, Span<float> output)
    {
        var written = 0;
        foreach (var current in input)
        {
            if (!_started)
            {
                _started = true;
                _previous = current;
                _sourcePosition = 0;
                _nextOutputPosition = 0d;
            }

            while (_nextOutputPosition <= _sourcePosition && written < output.Length)
            {
                var intervalStart = Math.Max(0L, _sourcePosition - 1);
                var fraction = Math.Clamp(_nextOutputPosition - intervalStart, 0d, 1d);
                output[written++] = _previous + ((current - _previous) * (float)fraction);
                _nextOutputPosition += _outputStep;
            }

            _previous = current;
            _sourcePosition++;
        }

        return written;
    }
}
