using System;
using System.IO;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading.Tasks;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

// A tiny fixed-grid font. Both providers use the same pixels as the preview.
public sealed class Sign
{
    const int Width = 320, Height = 144, Scale = 16;
    static readonly string[] Masks = ["111101101101111", "110101110101110", "111100110100111",
        "101101110101101", "101101010101101", "111010010010111", "111010010010010"];
    const string Alphabet = "OBEKXIT";
    readonly byte[] pixels = new byte[Width * Height * 4];

    public Sign(bool exit)
    {
        var word = exit ? "EXIT" : "BOOK";
        for (int y = 0; y < Height; y++)
        for (int x = 0; x < Width; x++)
        {
            int col = (x - 40) / Scale, row = y / Scale - 2;
            bool ink = x >= 40 && col < 15 && col % 4 < 3 && row >= 0 && row < 5 &&
                Masks[Alphabet.IndexOf(word[col / 4])][row * 3 + col % 4] == '1';
            int i = (y * Width + x) * 4;
            pixels[i] = ink ? (byte)255 : exit ? (byte)50 : (byte)155;
            pixels[i+1] = ink ? (byte)255 : exit ? (byte)42 : (byte)75;
            pixels[i+2] = ink ? (byte)255 : exit ? (byte)165 : (byte)19;
            pixels[i+3] = 255;
        }
    }

    public string Describe() => pixels[0] > pixels[2] ? "Blue sign with white lettering" : "Red sign with white lettering";
    public string Read()
    {
        string result = "";
        for (int cell = 0; cell < 4; cell++)
        {
            string mask = "";
            for (int n = 0; n < 15; n++)
            {
                int x = 48 + (4 * cell + n % 3) * Scale, y = 40 + n / 3 * Scale;
                mask += pixels[(y * Width + x) * 4] == 255 ? '1' : '0';
            }
            int index = Array.IndexOf(Masks, mask);
            result += index < 0 ? '?' : Alphabet[index];
        }
        return result;
    }

    public WriteableBitmap Preview()
    {
        var bitmap = new WriteableBitmap(Width, Height);
        using var output = bitmap.PixelBuffer.AsStream();
        output.Write(pixels);
        return bitmap;
    }

    public async Task<byte[]> PngAsync()
    {
        using var stream = new InMemoryRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, stream);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Ignore, Width, Height, 96, 96, pixels);
        await encoder.FlushAsync();
        stream.Seek(0);
        using var input = stream.AsStreamForRead();
        var bytes = new byte[stream.Size];
        await input.ReadExactlyAsync(bytes);
        return bytes;
    }
}
