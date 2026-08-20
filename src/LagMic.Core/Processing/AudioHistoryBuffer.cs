namespace LagMic.Core.Processing;

internal sealed class AudioHistoryBuffer
{
    private readonly float[] _samples;
    private readonly int _mask;

    public AudioHistoryBuffer(int minimumCapacity)
    {
        if (minimumCapacity <= 0 || minimumCapacity > (1 << 24))
        {
            throw new ArgumentOutOfRangeException(nameof(minimumCapacity));
        }

        var capacity = 1;
        while (capacity < minimumCapacity)
        {
            capacity <<= 1;
        }

        _samples = new float[capacity];
        _mask = capacity - 1;
    }

    public int Capacity => _samples.Length;

    public long WritePosition { get; private set; }

    public long OldestPosition => Math.Max(0, WritePosition - Capacity);

    public void Write(float sample)
    {
        _samples[(int)WritePosition & _mask] = sample;
        WritePosition++;
    }

    public bool TryRead(long absolutePosition, out float sample)
    {
        if (absolutePosition < OldestPosition || absolutePosition >= WritePosition)
        {
            sample = 0f;
            return false;
        }

        sample = _samples[(int)absolutePosition & _mask];
        return true;
    }

    public bool TryReadLinear(double absolutePosition, out float sample)
    {
        var firstPosition = (long)Math.Floor(absolutePosition);
        if (!TryRead(firstPosition, out var first))
        {
            sample = 0f;
            return false;
        }

        var fraction = (float)(absolutePosition - firstPosition);
        if (fraction <= 0f || !TryRead(firstPosition + 1, out var second))
        {
            sample = first;
            return true;
        }

        sample = first + ((second - first) * fraction);
        return true;
    }

    public void ResetLogical() => WritePosition = 0;
}
