using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class Shell
{
    // Pictures for the website and README. The answers come from real runs, with made-up text and made-up model folders.
    async void Shots(object sender,RoutedEventArgs args)
    {
        Nav.Loaded -= Shots;
        try
        {
            string Option(string name) => Environment.GetCommandLineArgs().SkipWhile(a=>a!=name).ElementAtOrDefault(1) ?? throw new ArgumentException($"Add {name}.");
            var suffix = Environment.GetCommandLineArgs().Contains("--dark") ? "dark" : "light";
            var (models,cache,run) = (Option("--models"),Option("--foundry-cache"),Option("--foundry-model"));
            // Lay the page out at twice the size, so text is drawn sharp instead of stretched.
            var (width,height) = (Root.ActualWidth,Root.ActualHeight);
            Content = null;
            (Root.Width,Root.Height) = (width,height);
            Content = new Viewbox { Child=Root };
            AppWindow.Resize(new((int)width*2+16,(int)height*2+9));
            await Task.Delay(500);
            // Moving the page leaves the menu drawn closed, so open it again.
            Nav.IsPaneOpen = false;
            await Task.Delay(500);
            Nav.IsPaneOpen = true;
            await Task.Delay(700);
            await Capture($"shot-home-{suffix}");

            // The names of saved models can be private, so the lists come from a made-up folder.
            modelFolders = () => [new(ModelScan.Foundry,Path.Combine(models,"foundry")),new(ModelScan.LmStudio,Path.Combine(models,"lm-studio")),
                new(ModelScan.Ollama,Path.Combine(models,"ollama")),new(ModelScan.HuggingFace,Path.Combine(models,"hugging-face"))];
            StorageFolder.Text = Path.Combine(models,"foundry");
            await FindMyModels();
            await Capture($"shot-found-{suffix}");
            Go(ModelsItem);
            await Capture($"shot-models-{suffix}");

            modelFolders = () => [new(ModelScan.Foundry,cache)];
            StorageFolder.Text = cache;
            await FindMyModels();
            chosen = Runnable.Single(m=>m.Name==run);
            Go(TryItem);
            Input.Text = SampleNote;
            await Task.Delay(300);
            await RunSummary();
            if (runs[0].Outcome!="Completed") throw new InvalidOperationException(First.ResultNote.Text);
            Summarize.Focus(FocusState.Pointer);
            await Capture($"shot-try-{suffix}");

            Go(TryItem,2);
            (Fields.Text,Input.Text) = (SampleFields,SampleOrder);
            await Task.Delay(300);
            await RunSummary();
            if (runs[0].Outcome!="Completed") throw new InvalidOperationException(First.ResultNote.Text);
            Summarize.Focus(FocusState.Pointer);
            await Capture($"shot-fields-{suffix}");
            Environment.ExitCode = 0;
        }
        catch (Exception ex) { File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"failure.txt"),ex.ToString()); }
        finally { Close(); }
    }

    async Task Capture(string page,UIElement? part=null)
    {
        await Task.Delay(400);
        var image = new RenderTargetBitmap();
        await image.RenderAsync(part ?? Content);
        var pixels = await image.GetPixelsAsync();
        var data = new byte[pixels.Length];
        using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
        using var file = File.Create(Path.Combine(AppContext.BaseDirectory,page+".png"));
        using var output = file.AsRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId,output);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8,BitmapAlphaMode.Premultiplied,(uint)image.PixelWidth,(uint)image.PixelHeight,96,96,data);
        await encoder.FlushAsync();
    }
}
