using NAudio.Wave;

namespace LagMic.Audio.Windows.Session;

internal static class SampleConversion
{
    private static readonly Guid IeeeFloatSubFormat = new("00000003-0000-0010-8000-00aa00389b71");
    private static readonly Guid PcmSubFormat = new("00000001-0000-0010-8000-00aa00389b71");

    public static bool IsSupported(WaveFormat format)
    {
        ArgumentNullException.ThrowIfNull(format);
        var encoding = EffectiveEncoding(format);
        return format.SampleRate > 0
            && format.Channels > 0
            && (encoding == WaveFormatEncoding.IeeeFloat && format.BitsPerSample == 32
                || encoding == WaveFormatEncoding.Pcm && format.BitsPerSample is 8 or 16 or 24 or 32);
    }

    public static int ToMonoFloat(ReadOnlySpan<byte> source, WaveFormat format, Span<float> destination)
    {
        var bytesPerSample = format.BitsPerSample / 8;
        if (bytesPerSample <= 0 || format.Channels <= 0)
        {
            return 0;
        }

        var frameSize = bytesPerSample * format.Channels;
        var frameCount = Math.Min(source.Length / frameSize, destination.Length);
        var encoding = EffectiveEncoding(format);
        for (var frame = 0; frame < frameCount; frame++)
        {
            var sum = 0f;
            var frameOffset = frame * frameSize;
            for (var channel = 0; channel < format.Channels; channel++)
            {
                var offset = frameOffset + (channel * bytesPerSample);
                sum += ReadSample(source.Slice(offset, bytesPerSample), encoding, format.BitsPerSample);
            }

            destination[frame] = Math.Clamp(sum / format.Channels, -1f, 1f);
        }

        return frameCount;
    }

    private static WaveFormatEncoding EffectiveEncoding(WaveFormat format)
    {
        if (format is not WaveFormatExtensible extensible)
        {
            return format.Encoding;
        }

        // KSDATAFORMAT_SUBTYPE values use the wave-format tag as the first DWORD.
        return extensible.SubFormat == IeeeFloatSubFormat
            ? WaveFormatEncoding.IeeeFloat
            : extensible.SubFormat == PcmSubFormat
                ? WaveFormatEncoding.Pcm
                : WaveFormatEncoding.Unknown;
    }

    private static float ReadSample(ReadOnlySpan<byte> sample, WaveFormatEncoding encoding, int bits)
    {
        if (encoding == WaveFormatEncoding.IeeeFloat && bits == 32)
        {
            var value = BitConverter.Int32BitsToSingle(System.Buffers.Binary.BinaryPrimitives.ReadInt32LittleEndian(sample));
            return float.IsFinite(value) ? value : 0f;
        }

        if (encoding != WaveFormatEncoding.Pcm)
        {
            return 0f;
        }

        return bits switch
        {
            8 => (sample[0] - 128) / 128f,
            16 => System.Buffers.Binary.BinaryPrimitives.ReadInt16LittleEndian(sample) / 32768f,
            24 => ReadPcm24(sample) / 8_388_608f,
            32 => System.Buffers.Binary.BinaryPrimitives.ReadInt32LittleEndian(sample) / 2_147_483_648f,
            _ => 0f,
        };
    }

    private static int ReadPcm24(ReadOnlySpan<byte> sample)
    {
        var value = sample[0] | (sample[1] << 8) | (sample[2] << 16);
        return (value & 0x800000) == 0 ? value : value | unchecked((int)0xFF000000);
    }
}
