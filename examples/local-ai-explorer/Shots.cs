using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public sealed partial class Shell
{
    const string ShotNote = "Garden club, Tuesday. The plant sale is on 14 May at the town hall. Priya will book the tables by Friday. " +
        "We will not sell the old tools. If it rains, the sale moves indoors. Nobody has offered to run the tea stall yet.";

    // Pictures for the website and README. The answers come from real runs, with made-up text.
    async void Shots(object sender,RoutedEventArgs args)
    {
        Nav.Loaded -= Shots;
        try
        {
            string? Option(string name) => Environment.GetCommandLineArgs().SkipWhile(a=>a!=name).ElementAtOrDefault(1);
            var suffix = Environment.GetCommandLineArgs().Contains("--dark") ? "dark" : "light";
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

            Go(2);
            LoadSample();
            await Search(false);
            Find.Focus(FocusState.Pointer);
            await Capture($"shot-knowledge-{suffix}");

            Go(9);
            FoundryFolder.Text = Option("--foundry-cache") ?? Foundry.DefaultFolder;
            await Task.Delay(300);
            await ListSaved();
            FoundryModel.SelectedItem = Option("--foundry-model");
            FoundryText.Text = ShotNote;
            await Task.Delay(300);
            await RunFoundry();
            if (history[0].Outcome!="Completed") throw new InvalidOperationException(FoundryDraft.Text);
            FoundryRun.Focus(FocusState.Pointer);
            await Task.Delay(300);
            // Start below the folder box, which can hold a user name.
            PageBody.Padding = new Thickness(36,28,36,80);
            await Task.Delay(200);
            var top = FoundryText.TransformToVisual(PageBody).TransformPoint(new()).Y;
            Scroll.ChangeView(null,top-32,null,true);
            await Capture($"shot-foundry-{suffix}");

            // Only a made-up folder, because the names of saved models can be private.
            if (Option("--models") is { } models)
            {
                PageBody.Padding = new Thickness(36,28,36,32);
                modelFolders = () => [new(ModelScan.Foundry,Path.Combine(models,"foundry")),new(ModelScan.LmStudio,Path.Combine(models,"lm-studio")),
                    new(ModelScan.Ollama,Path.Combine(models,"ollama")),new(ModelScan.HuggingFace,Path.Combine(models,"hugging-face"))];
                Go(12);
                await FindMyModels();
                AppFilter.SelectedItem = ModelScan.Ollama;
                await Task.Delay(300);
                var row = (StackPanel)MyModelRows.Children.OfType<Border>().First().Child;
                await Press((Button)row.Children.OfType<StackPanel>().First().Children[0]);
                await Task.Delay(500);
                Scroll.ChangeView(null,MyModelRows.TransformToVisual(PageBody).TransformPoint(new()).Y-12,null,true);
                await Task.Delay(300);
                await Capture($"shot-models-{suffix}");
            }
            Environment.ExitCode = 0;
        }
        catch (Exception ex) { File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"failure.txt"),ex.Message); }
        finally { Close(); }
    }
}