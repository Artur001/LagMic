namespace LagMic.Core.Network;

internal struct DeterministicRandom
{
    private uint _state;

    public DeterministicRandom(int seed)
    {
        _state = unchecked((uint)seed);
        if (_state == 0)
        {
            _state = 0xA341_316Cu;
        }
    }

    public uint NextUInt32()
    {
        var value = _state;
        value ^= value << 13;
        value ^= value >> 17;
        value ^= value << 5;
        _state = value;
        return value;
    }

    public float NextUnitFloat() => (NextUInt32() >> 8) * (1f / 16_777_216f);

    public float NextSignedFloat() => (NextUnitFloat() * 2f) - 1f;

    public int NextInclusive(int minimum, int maximum)
    {
        if (maximum <= minimum)
        {
            return minimum;
        }

        var range = (uint)(maximum - minimum + 1);
        return minimum + (int)(NextUInt32() % range);
    }
}
