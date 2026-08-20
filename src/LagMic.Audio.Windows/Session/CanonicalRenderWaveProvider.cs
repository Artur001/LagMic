using System.Buffers.Binary;
using NAudio.Wave;

namespace LagMic.Audio.Windows.Session;

/// <summary>
/// Pull adapter from the canonical ring to the render endpoint's exact mix format.
/// Its slow occupancy controller compensates independent capture/render clocks.
/// </summary>
internal sealed class CanonicalRenderWaveProvider : IWaveProvider
{
    private static readonly Guid IeeeFloatSubFormat = new("00000003-0000-0010-8000-00aa00389b71");
    private static readonly Guid PcmSubFormat = new("00000001-0000-0010-8000-00aa00389b71");
    private readonly SpscFloatRingBuffer _source;
    private readonly int _targetFill;
    private readonly double _nominalStep;
    private readonly WaveFormatEncoding _encoding;
    private double _integral;
    private double _phase;
    private float _current;
    private float _next;
    private bool _primed;
    private long _underruns;

    public CanonicalRenderWaveProvider(SpscFloatRingBuffer source, WaveFormat format)
    {
        ArgumentNullException.ThrowIfNull(source);
        ArgumentNullException.ThrowIfNull(format);
        if (!SampleConversion.IsSupported(format))
        {
            throw new NotSupportedException(
                $"The render endpoint mix format '{format}' is unsupported. " +
                "LagMic supports 8/16/24/32-bit PCM and 32-bit IEEE float audio.");
        }

        _source = source;
        WaveFormat = format;
        _nominalStep = 48_000d / format.SampleRate;
        _targetFill = Math.Min(source.Capacity / 2, 480 * 4);
        _encoding = EffectiveEncoding(format);
    }

    public WaveFormat WaveFormat { get; }

    public long Underruns => Interlocked.Read(ref _underruns);

    public int StartupFillFrames => _targetFill;

    public int Read(byte[] buffer, int offset, int count)
    {
        var bytesPerSample = WaveFormat.BitsPerSample / 8;
        var blockAlign = bytesPerSample * WaveFormat.Channels;
        var frames = count / blockAlign;
        var destination = buffer.AsSpan(offset, frames * blockAlign);

        var normalizedError = (_source.Count - _targetFill) / (double)_source.Capacity;
        _integral = Math.Clamp(_integral + (normalizedError * 0.00001d), -0.0005d, 0.0005d);
        var correction = Math.Clamp((normalizedError * 0.001d) + _integral, -0.001d, 0.001d);
        var step = _nominalStep * (1d + correction);

        if (!_primed)
        {
            _current = ReadOne();
            _next = ReadOne();
            _primed = true;
        }

        for (var frame = 0; frame < frames; frame++)
        {
            var sample = Math.Clamp(_current + ((_next - _current) * (float)_phase), -1f, 1f);
            for (var channel = 0; channel < WaveFormat.Channels; channel++)
            {
                WriteSample(destination.Slice((frame * blockAlign) + (channel * bytesPerSample), bytesPerSample), sample);
            }

            _phase += step;
            while (_phase >= 1d)
            {
                _phase -= 1d;
                _current = _next;
                _next = ReadOne();
            }
        }

        var written = frames * blockAlign;
        buffer.AsSpan(offset + written, count - written).Clear();
        return count;
    }

    private float ReadOne()
    {
        Span<float> value = stackalloc float[1];
        if (_source.Read(value) == 1)
        {
            return float.IsFinite(value[0]) ? value[0] : 0f;
        }

        Interlocked.Increment(ref _underruns);
        return 0f;
    }

    private void WriteSample(Span<byte> destination, float sample)
    {
        if (_encoding == WaveFormatEncoding.IeeeFloat && WaveFormat.BitsPerSample == 32)
        {
            BinaryPrimitives.WriteInt32LittleEndian(destination, BitConverter.SingleToInt32Bits(sample));
            return;
        }

        if (_encoding != WaveFormatEncoding.Pcm)
        {
            destination.Clear();
            return;
        }

        switch (WaveFormat.BitsPerSample)
        {
            case 8:
                destination[0] = (byte)Math.Clamp((int)MathF.Round((sample * 127f) + 128f), 0, 255);
                break;
            case 16:
                BinaryPrimitives.WriteInt16LittleEndian(destination, (short)Math.Clamp((int)MathF.Round(sample * 32767f), short.MinValue, short.MaxValue));
                break;
            case 24:
                var pcm24 = Math.Clamp((int)MathF.Round(sample * 8_388_607f), -8_388_608, 8_388_607);
                destination[0] = (byte)pcm24;
                destination[1] = (byte)(pcm24 >> 8);
                destination[2] = (byte)(pcm24 >> 16);
                break;
            case 32:
                BinaryPrimitives.WriteInt32LittleEndian(destination, (int)Math.Clamp(Math.Round(sample * 2_147_483_647d), int.MinValue, int.MaxValue));
                break;
            default:
                destination.Clear();
                break;
        }
    }

    private static WaveFormatEncoding EffectiveEncoding(WaveFormat format)
    {
        if (format is not WaveFormatExtensible extensible)
        {
            return format.Encoding;
        }

        return extensible.SubFormat == IeeeFloatSubFormat
            ? WaveFormatEncoding.IeeeFloat
            : extensible.SubFormat == PcmSubFormat
                ? WaveFormatEncoding.Pcm
                : WaveFormatEncoding.Unknown;
    }
}
