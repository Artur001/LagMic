namespace LagMic.Core.Processing;

internal sealed class SpscCommandQueue
{
    private readonly ProcessingCommand[] _items;
    private readonly int _mask;
    private long _readPosition;
    private long _writePosition;

    public SpscCommandQueue(int capacity)
    {
        if (capacity < 2 || (capacity & (capacity - 1)) != 0)
        {
            throw new ArgumentOutOfRangeException(nameof(capacity), "Capacity must be a power of two.");
        }

        _items = new ProcessingCommand[capacity];
        _mask = capacity - 1;
    }

    public bool TryEnqueue(ProcessingCommand command)
    {
        var write = Volatile.Read(ref _writePosition);
        if (write - Volatile.Read(ref _readPosition) >= _items.Length)
        {
            return false;
        }

        _items[(int)write & _mask] = command;
        Volatile.Write(ref _writePosition, write + 1);
        return true;
    }

    public bool TryDequeue(out ProcessingCommand command)
    {
        var read = Volatile.Read(ref _readPosition);
        if (read >= Volatile.Read(ref _writePosition))
        {
            command = default;
            return false;
        }

        command = _items[(int)read & _mask];
        Volatile.Write(ref _readPosition, read + 1);
        return true;
    }

    public void Clear() => Volatile.Write(ref _readPosition, Volatile.Read(ref _writePosition));
}
