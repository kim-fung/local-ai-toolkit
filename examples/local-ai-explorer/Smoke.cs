using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class Shell
{
    async void Smoke(object sender, RoutedEventArgs args)
    {
        Nav.Loaded -= Smoke;
        bool local = Environment.GetCommandLineArgs().Contains("--local");
        string stage = "home";
        string fixture = Path.Combine(AppContext.BaseDirectory,$"log-{Guid.NewGuid():N}.txt");
        void Check(bool ok) { if (!ok) throw new InvalidOperationException(); }
        try
        {
            Check(history.Count==0 && !Manual.IsOn);
            await Capture(stage);
            stage = "file";
            Go(2);
            Draft.Text = "not-a-file";
            await ImportFile();
            Check(source==null && Status.Text.StartsWith("Could not"));
            File.WriteAllText(fixture,Log);
            Draft.Text = fixture;
            await ImportFile();
            Query.Text="departure";
            await Search(false);
            Check(Citations.Text.Contains("line 2") && Citations.Text.Contains("08:30"));
            RemoveSource();
            Check(source==null && Citations.Text=="" && File.ReadAllText(fixture)==Log);
            Draft.Text="Rain at noon.";
            UseText(); Query.Text="snow";
            await Search(false);
            Check(Citations.Text.StartsWith("No match"));
            LoadSample();
            stage = local ? "MiniLM" : "keywords";
            if (local)
            {
                Query.Text="When is the ferry departure?";
                var first=Search(true);
                await Task.Delay(350);
                Check(active!=null && Cancel.Visibility==Visibility.Visible);
                Stop();
                await first;
                Check(outcomes["MiniLM"]=="Cancelled" && Citations.Text=="");
            }
            await Search(local);
            Check(Citations.Text.Contains("08:30"));
            await Capture("knowledge");
            Check(Citations.Text.Contains("line 2") && Citations.Text.Contains("08:30"));
            stage="cancel late response";
            bool stale=false;
            var late = new TaskCompletionSource<Action>();
            var pending = Run("Test delay",false,_=>late.Task);
            Check(Cancel.Visibility==Visibility.Visible && !Scroll.IsEnabled);
            Stop(); late.SetResult(()=>stale=true);
            await pending;
            Check(!stale && history[0].Contains("Cancelled") && Scroll.IsEnabled);
            Go(1);
            stage="extract";
            Prompt.Text="Meet at the dock. Bring a map.";
            await Respond(false);
            Check(Transcript.Text.EndsWith("Meet at the dock."));
            if (local)
            {
                stage="Qwen";
                Prompt.Text="Write only the word MAPLE. No punctuation.";
                await Respond(true);
                Check(Transcript.Text.Contains("Qwen    MAPLE") && history[0].Contains("tokens"));
            }
            await Capture("chat");
            Go(3);
            stage="pixels";
            var clock=Pixels.Text;
            Choice.SelectedIndex=1;
            Check(Pixels.Text!=clock);
            if (local)
            {
                stage="MobileNet";
                Choice.SelectedIndex=0;
                await Analyze(false);
                Check(VisionResult.Text.Contains("softmax="));
                await Capture("classification");
                stage="ViT-GPT-2";
                Choice.SelectedIndex=1;
                await Analyze(true);
                Check(VisionResult.Text.Contains("stop sign",StringComparison.OrdinalIgnoreCase));
            }
            await Capture("vision");
            stage="history";
            Go(4); await Capture("models");
            Go(5); await Capture("performance");
            Check(outcomes.Count==(local ? 4 : 0) && Metrics.Text.Contains("Cancelled"));
            stage="privacy";
            Go(6);
            Manual.IsOn=true;
            Check(!Send.IsEnabled && !Rank.IsEnabled && !Describe.IsEnabled && !Classify.IsEnabled && Find.IsEnabled);
            int before=history.Count;
            await Run("Blocked test",true,_=>throw new InvalidOperationException());
            Check(history.Count==before);
            await Capture("settings");
            ClearSession();
            Check(history.Count==0 && chat.Count==0 && source==null && Prompt.Text=="" && VisionResult.Text=="");
            Environment.ExitCode=0;
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"failure.txt"),$"{stage}: {ex.GetType().Name}");
            Environment.ExitCode=1;
        }
        finally { File.Delete(fixture); Close(); }
    }

    async Task Capture(string page)
    {
        await Task.Delay(400);
        var image = new RenderTargetBitmap();
        await image.RenderAsync(Content);
        var pixels = await image.GetPixelsAsync();
        var data = new byte[pixels.Length];
        using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
        using var file = File.Create(Path.Combine(AppContext.BaseDirectory,page+".png"));
        using var output = file.AsRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId,output);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
            (uint)image.PixelWidth,(uint)image.PixelHeight,96,96,data);
        await encoder.FlushAsync();
    }
}
