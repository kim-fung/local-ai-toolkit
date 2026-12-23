using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Windows.ApplicationModel.DataTransfer;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class Shell
{
    const string PictureTask = "Picture";
    const int Side = 224;
    byte[]? ownPicture;
    Func<Task<string?>> pickPicture = () => Task.FromResult<string?>(null);
    Func<Task<Stream?>> pastePicture = ReadClipboard;

    void InitPictures()
    {
        pickPicture = async () => {
            var picker = new Microsoft.Windows.Storage.Pickers.FileOpenPicker(AppWindow.Id) { CommitButtonText="Use picture" };
            foreach (var type in new[]{".jpg",".jpeg",".png",".bmp",".gif",".webp"}) picker.FileTypeFilter.Add(type);
            return (await picker.PickSingleFileAsync())?.Path;
        };
        PickPicture.Click += async (_,_) => await UsePicture(false);
        PastePicture.Click += async (_,_) => await UsePicture(true);
    }

    async Task UsePicture(bool paste)
    {
        if (active!=null) return;
        string? path = null;
        if (!paste)
        {
            PickPicture.IsEnabled = false;
            try { path = await pickPicture(); }
            catch (Exception) { Status.Text = "Could not open the file window. Copy the picture and choose Paste picture instead."; return; }
            finally { PickPicture.IsEnabled = true; }
            if (path==null) { Status.Text = "No picture chosen. The current one is unchanged."; return; }
        }
        await Run(PictureTask,false,async token => {
            using var source = paste ? await pastePicture() ?? throw new Problem("Failed","No picture on the clipboard. Copy a picture first, then choose Paste picture.")
                : await Task.Run(()=>Pictures.Open(path!),token);
            var pixels = await Task.Run(()=>Pictures.Square(source,Side,token),token);
            return () => {
                ownPicture = pixels;
                OwnChoice.IsEnabled = true;
                if (Choice.SelectedIndex==2) Draw(); else Choice.SelectedIndex=2;
            };
        });
    }

    void ForgetPicture()
    {
        ownPicture = null;
        Choice.SelectedIndex = 0;
        OwnChoice.IsEnabled = false;
        Draw();
    }

    static async Task<Stream?> ReadClipboard()
    {
        var data = Clipboard.GetContent();
        if (!data.Contains(StandardDataFormats.Bitmap)) return null;
        return (await (await data.GetBitmapAsync()).OpenReadAsync()).AsStreamForRead();
    }
}

// Decodes in this process with Windows' own image codecs. The original is only read.
static class Pictures
{
    const long MaxBytes = 25L<<20, MaxPixels = 60_000_000;

    public static Stream Open(string path)
    {
        try { return new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        { throw new Problem("Failed","Could not open that file. Check that it still exists and that you can open it, then try again."); }
    }

    // Returns the middle square as packed RGB, the same shape the drawings use.
    public static async Task<byte[]> Square(Stream source,int side,CancellationToken token)
    {
        using var memory = new MemoryStream();
        var buffer = new byte[81920];
        int read;
        while ((read=await source.ReadAsync(buffer,token))>0)
        {
            memory.Write(buffer,0,read);
            if (memory.Length>MaxBytes) throw new Problem("Failed","That picture is larger than 25 MB. Choose a smaller one.");
        }
        memory.Position = 0;
        uint width, height, wide, high;
        byte[] bgra;
        try
        {
            var decoder = await BitmapDecoder.CreateAsync(memory.AsRandomAccessStream()).AsTask(token);
            (width,height) = (decoder.PixelWidth,decoder.PixelHeight);
            if (width==0 || height==0 || (long)width*height>MaxPixels) throw new Problem("Failed","That picture has more than 60 million pixels. Choose a smaller one.");
            if (Math.Max(width,height)>20L*Math.Min(width,height)) throw new Problem("Failed","That picture is too long and thin. Crop it closer to a square and try again.");
            double scale = (double)side/Math.Min(width,height);
            (wide,high) = ((uint)Math.Max(side,Math.Round(width*scale)),(uint)Math.Max(side,Math.Round(height*scale)));
            var transform = new BitmapTransform { ScaledWidth=wide, ScaledHeight=high, InterpolationMode=BitmapInterpolationMode.Fant };
            var data = await decoder.GetPixelDataAsync(BitmapPixelFormat.Bgra8,BitmapAlphaMode.Premultiplied,transform,
                ExifOrientationMode.RespectExifOrientation,ColorManagementMode.ColorManageToSRgb).AsTask(token);
            bgra = data.DetachPixelData();
            // Scaling happens before a camera's rotation, which can swap the sides.
            if (decoder.OrientedPixelWidth!=width) (wide,high) = (high,wide);
        }
        catch (Exception ex) when (ex is not (Problem or OperationCanceledException))
        { throw new Problem("Failed","Windows could not read that as a picture. Try a JPEG or PNG file."); }
        if (bgra.Length!=wide*high*4) throw new Problem("Failed","Windows could not read that as a picture. Try a JPEG or PNG file.");
        var rgb = new byte[side*side*3];
        int left = ((int)wide-side)/2, top = ((int)high-side)/2;
        for (int y=0,o=0; y<side; y++)
        for (int x=0; x<side; x++)
        {
            int i = ((top+y)*(int)wide+left+x)*4, white = 255-bgra[i+3];
            for (int c=2; c>=0; c--) rgb[o++] = (byte)Math.Min(255,bgra[i+c]+white);
        }
        return rgb;
    }
}
