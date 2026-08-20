namespace LagMic.Audio.Windows.Session;

/// <summary>Bounded lock-free single-producer/single-consumer float ring.</summary>
internal sealed class SpscFloatRingBuffer
{
    private readonly float[] _buffer;
    private readonly long[] _slotVersions;
    private readonly int _mask;
    private long _readPosition;
    private long _writePosition;

    public SpscFloatRingBuffer(int minimumCapacity)
    {
        if (minimumCapacity < 2 || minimumCapacity > (1 << 24))
        {
            throw new ArgumentOutOfRangeException(nameof(minimumCapacity));
        }

        var capacity = 2;
        while (capacity < minimumCapacity)
        {
            capacity <<= 1;
        }

        _buffer = new float[capacity];
        _slotVersions = new long[capacity];
        _mask = capacity - 1;
    }

    public int Capacity => _buffer.Length;

    public int Count
    {
        get
        {
            var count = Volatile.Read(ref _writePosition) - Volatile.Read(ref _readPosition);
            return (int)Math.Clamp(count, 0L, Capacity);
        }
    }

    public int Write(ReadOnlySpan<float> source)
    {
        var write = Volatile.Read(ref _writePosition);
        var available = Capacity - (int)(write - Volatile.Read(ref _readPosition));
        var count = Math.Min(source.Length, Math.Max(available, 0));
        for (var index = 0; index < count; index++)
        {
            PublishSlot(write + index, source[index]);
        }

        Volatile.Write(ref _writePosition, write + count);
        return count;
    }

    /// <summary>
    /// Writes every sample and, when necessary, discards the oldest unread samples.
    /// Returns the number of samples discarded. The per-slot versions prevent a
    /// consumer racing an overwrite from observing the new value under the old position.
    /// </summary>
    public int WriteDroppingOldest(ReadOnlySpan<float> source)
    {
        var write = Volatile.Read(ref _writePosition);
        var dropped = 0;
        for (var index = 0; index < source.Length; index++)
        {
            while (write - Volatile.Read(ref _readPosition) >= Capacity)
            {
                var read = Volatile.Read(ref _readPosition);
                if (write - read < Capacity)
                {
                    break;
                }

                if (Interlocked.CompareExchange(ref _readPosition, read + 1, read) == read)
                {
                    dropped++;
                }
            }

            PublishSlot(write, source[index]);
            write++;
        }

        Volatile.Write(ref _writePosition, write);
        return dropped;
    }

    public int Read(Span<float> destination)
    {
        var copied = 0;
        while (copied < destination.Length)
        {
            var read = Volatile.Read(ref _readPosition);
            if (read >= Volatile.Read(ref _writePosition))
            {
                break;
            }

            var slot = (int)read & _mask;
            var expectedVersion = CompletedVersion(read);
            var versionBefore = Volatile.Read(ref _slotVersions[slot]);
            if (versionBefore != expectedVersion)
            {
                Thread.SpinWait(1);
                continue;
            }

            var value = Volatile.Read(ref _buffer[slot]);
            if (Volatile.Read(ref _slotVersions[slot]) != versionBefore)
            {
                continue;
            }

            if (Interlocked.CompareExchange(ref _readPosition, read + 1, read) != read)
            {
                continue;
            }

            destination[copied++] = value;
        }

        return copied;
    }

    public void Clear() => Volatile.Write(ref _readPosition, Volatile.Read(ref _writePosition));

    private void PublishSlot(long position, float value)
    {
        var slot = (int)position & _mask;
        Volatile.Write(ref _slotVersions[slot], InProgressVersion(position));
        Volatile.Write(ref _buffer[slot], value);
        Volatile.Write(ref _slotVersions[slot], CompletedVersion(position));
    }

    private static long InProgressVersion(long position) => (position * 2) + 1;

    private static long CompletedVersion(long position) => (position * 2) + 2;
}
