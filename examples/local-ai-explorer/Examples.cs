using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media.Imaging;

namespace Desk;

// Search text and Pictures. Three small models run from PowerShell scripts in the source code.
public sealed partial class Shell
{
    const string FieldLog = "North ridge field station\nThe ferry departure is at 08:30 from the east dock.\nCollect the weather sensors before noon.\nBoots and maps are in the blue cabinet.";
    const string NotIncluded = "This copy has no example models. Run Explorer from the source code to use them.";
    const string PictureEmpty = "Choose a button to see what a small model makes of this picture.";
    byte[] shown = [];
    // Text that came from the sample or a file can be replaced without asking.
    string loaded = "";
    Func<string,string,TimeSpan,CancellationToken,Task<string>> runScript = Semantic.Run;
    Func<Task<string?>> pickText = () => Task.FromResult<string?>(null);

    void InitExamples()
    {
        pickText = () => PickFile("Open",".txt",".md");
        OpenText.Click += async (_,_) => await ReadTextFile();
        SampleText.Click += (_,_) => UseFieldLog();
        SearchText.TextChanged += (_,_) => ShowHits();
        Query.TextChanged += (_,_) => ShowHits();
        Rank.Click += async (_,_) => await SearchByMeaning();
        Choice.SelectionChanged += (_,_) => Draw();
        Classify.Click += async (_,_) => await Examine(false);
        Describe.Click += async (_,_) => await Examine(true);
        ResetExamples();
    }

    void ResetExamples()
    {
        SearchText.Text = Query.Text = loaded = "";
        ShowHits();
        ForgetPicture();
    }

    void ShowExamples()
    {
        bool idle = active==null && !Layout.Packaged;
        Rank.IsEnabled = idle && SearchText.Text.Trim().Length>0 && Query.Text.Trim().Length>0;
        Classify.IsEnabled = Describe.IsEnabled = idle;
        RankHint.Text = Layout.Packaged ? NotIncluded : "Uses MiniLM, a separate download of about 90 MB. The README says how to get it.";
        VisionHint.Text = Layout.Packaged ? NotIncluded : "Uses MobileNet or ViT-GPT-2, which are separate downloads. The README says how to get them.";
        SampleText.Visibility = SearchText.Text.Length==0 ? Visibility.Visible : Visibility.Collapsed;
    }

    async Task<string?> PickFile(string button,params string[] types)
    {
        var picker = new Microsoft.Windows.Storage.Pickers.FileOpenPicker(AppWindow.Id) { CommitButtonText=button };
        foreach (var type in types) picker.FileTypeFilter.Add(type);
        return (await picker.PickSingleFileAsync())?.Path;
    }

    void UseFieldLog()
    {
        SearchText.Text = FieldLog;
        loaded = SearchText.Text;
        if (Query.Text.Length==0) Query.Text = "ferry";
    }

    async Task ReadTextFile()
    {
        if (active!=null) return;
        if (SearchText.Text.Trim().Length>0 && SearchText.Text!=loaded)
        {
            if (!await Ask("Replace your text?","The file you open takes the place of the text on this page.","Replace") || active!=null) return;
        }
        string? path;
        OpenText.IsEnabled = false;
        try { path = await pickText(); }
        catch (Exception) { Say("Could not open the file window. Copy the text and paste it instead.",true); return; }
        finally { OpenText.IsEnabled = true; }
        if (path==null) return;
        await Run("Reading the file.",null,async token => {
            Source file;
            try { file = await Task.Run(()=>Source.Read(path),token); }
            catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException or ArgumentException)
            { throw new Problem("Failed","Could not read that file. Use a .txt or .md file of up to 256 KB that is saved on this PC."); }
            return () => { SearchText.Text = file.Text; loaded = SearchText.Text; };
        });
    }

    Source SearchSource => new("Text",SearchText.Text.ReplaceLineEndings("\n"));

    // Runs as you type. Clearing the hits also removes what a model found for older words.
    void ShowHits()
    {
        Hits.Children.Clear();
        var query = Query.Text.Trim();
        if (SearchText.Text.Trim().Length==0) SearchState.Text = "Add some text to search, or use the sample.";
        else if (query.Length==0) SearchState.Text = "Type a word to find the lines that have it.";
        else
        {
            var found = LineSearch.Find(SearchSource,query);
            bool several = query.Any(char.IsWhiteSpace);
            SearchState.Text = found.Length switch { 0 => "No matching line.", 1 => "1 matching line.", 10 => "The 10 best matches.", _ => $"{found.Length} matching lines." } + (several && found.Length>0 ? " Each has at least one of these words." : "");
            AddHits(found,query);
        }
        ShowExamples();
    }

    void AddHits(IEnumerable<Passage> found,string? query)
    {
        foreach (var hit in found)
        {
            var text = new StackPanel { Spacing=2 };
            text.Children.Add(new TextBlock { Text=$"Line {hit.Line}", Style=Look("Small") });
            text.Children.Add(query==null ? new TextBlock { Text=hit.Text, Style=Look("Text"), IsTextSelectionEnabled=true } : Mark(new TextBlock { Style=Look("Text"), IsTextSelectionEnabled=true },hit.Text,query));
            Hits.Children.Add(Card(text,$"Line {hit.Line}. {hit.Text}"));
        }
    }

    async Task SearchByMeaning()
    {
        var query = Query.Text.Trim();
        if (active!=null || !Rank.IsEnabled) return;
        var source = SearchSource;
        var passages = source.Passages().Take(129).ToArray();
        if (passages.Length>128) { Say("That is too much text for the search model. Use fewer or shorter lines.",true); return; }
        await Run("The search model is reading each line.","Search \u00B7 MiniLM",async token => {
            Passage[] ranked;
            try { ranked = await Semantic.Rank(passages,query,token); }
            catch (Exception ex) when (WorkerFailed(ex)) { throw await ModelProblem("MiniLM",token); }
            return () => {
                ShowHits();
                Hits.Children.Insert(0,new TextBlock { Text="Keyword matches", Style=Look("Section") });
                Hits.Children.Add(new TextBlock { Text="Similar lines, by MiniLM", Style=Look("Section") });
                if (ranked.Length==0) Hits.Children.Add(new TextBlock { Text="No line is close enough.", Style=Look("Note") });
                AddHits(ranked,null);
            };
        });
    }

    // A warning about leftover files goes on to Run, which shows it.
    static bool WorkerFailed(Exception ex) => ex is IOException or InvalidDataException or JsonException && ex is not ScratchCleanupException;

    // Says whether the files are the reason. A full check of them is slow, so it only happens after a failure.
    async Task<Problem> ModelProblem(string model,CancellationToken token)
    {
        string? state = null;
        try { state = JsonSerializer.Deserialize<Dictionary<string,string>>(await runScript("readiness.ps1","{}",TimeSpan.FromSeconds(60),token))?.GetValueOrDefault(model); }
        catch (Exception ex) when (WorkerFailed(ex)) { }
        return new("Failed",state switch {
            "Missing files" => $"{model} is not on this PC. The README says how to get it.",
            "Hash mismatch" => $"The {model} files are not the ones Explorer expects, so it did not use them. Get them again.",
            "Not local" => $"The {model} files are online-only. Make them available on this PC, then try again.",
            _ => $"{model} could not run. Check that PowerShell 7 is installed, then try again."
        });
    }

    void Draw()
    {
        int choice = Choice.Items.IndexOf(Choice.SelectedItem);
        if (choice<0) return;
        ShowPicture(PictureEmpty);
        var rgb = shown = choice==2 && ownPicture!=null ? ownPicture : Drawing.Pixels(choice==0);
        var bitmap = new WriteableBitmap(224,224);
        var bgra = new byte[224*224*4];
        for (int i=0,j=0; i<rgb.Length; i+=3,j+=4) (bgra[j],bgra[j+1],bgra[j+2],bgra[j+3]) = (rgb[i+2],rgb[i+1],rgb[i],255);
        using (var stream = bitmap.PixelBuffer.AsStream()) stream.Write(bgra);
        bitmap.Invalidate();
        Preview.Source = bitmap;
        AutomationProperties.SetName(Preview,choice==2 ? "The middle square of your picture, as the models see it"
            : choice==0 ? "Drawing of a black and white wall clock showing 3:00" : "Drawing of a red octagonal STOP sign against a blue sky");
    }

    void ShowPicture(string note)
    {
        VisionResult.Children.Clear();
        VisionResult.Children.Add(new TextBlock { Text=note, Style=Look("Note") });
    }

    async Task Examine(bool caption)
    {
        if (active!=null || !Describe.IsEnabled) return;
        var input = JsonSerializer.Serialize(shown);
        string model = caption ? "ViT-GPT-2" : "MobileNet";
        ShowPicture("Working.");
        await Run($"{model} is looking at the picture.",$"Picture \u00B7 {model}",async token => {
            string output;
            try { output = (await runScript(caption ? "caption.ps1" : "vision.ps1",input,TimeSpan.FromSeconds(60),token)).Trim(); }
            catch (Exception ex) when (WorkerFailed(ex)) { throw await ModelProblem(model,token); }
            if (caption)
            {
                var text = JsonSerializer.Deserialize<string>(output.Split('\n').Last());
                return string.IsNullOrWhiteSpace(text) ? throw FoundryProblem("empty") : () => {
                    ShowPicture($"{model} describes it as");
                    VisionResult.Children.Add(new TextBlock { Text=text, Style=Look("Result") });
                    VisionResult.Children.Add(new TextBlock { Text="It often names things that are not there.", Style=Look("Small") });
                };
            }
            var labels = Regex.Matches(output,@"^\[\d+\] (.+) softmax=([\d.]+)%\r?$",RegexOptions.Multiline)
                .Select(m=>(Name: m.Groups[1].Value,Score: double.Parse(m.Groups[2].Value,CultureInfo.InvariantCulture))).ToArray();
            return labels.Length!=5 ? throw new InvalidDataException() : () => ShowLabels(model,labels);
        },ShowPicture);
    }

    void ShowLabels(string model,(string Name,double Score)[] labels)
    {
        ShowPicture($"{model} thinks this is");
        foreach (var (name,score) in labels)
        {
            // Each label starts with a code such as n03196217.
            var label = Regex.Replace(name,@"^n\d+ ","");
            var row = new Grid { ColumnSpacing=12, RowSpacing=4 };
            row.ColumnDefinitions.Add(new() { Width=new(1,GridUnitType.Star) });
            row.ColumnDefinitions.Add(new() { Width=GridLength.Auto });
            row.RowDefinitions.Add(new() { Height=GridLength.Auto });
            row.RowDefinitions.Add(new() { Height=GridLength.Auto });
            row.Children.Add(new TextBlock { Text=label, Style=Look("Text") });
            var number = new TextBlock { Text=$"{score:N0}%", Style=Look("Note") };
            Grid.SetColumn(number,1);
            row.Children.Add(number);
            var bar = new ProgressBar { Value=score, Maximum=100 };
            AutomationProperties.SetName(bar,label);
            Grid.SetRow(bar,1);
            Grid.SetColumnSpan(bar,2);
            row.Children.Add(bar);
            VisionResult.Children.Add(row);
        }
        VisionResult.Children.Add(new TextBlock { Text="A high number means the model is sure, not that it is right.", Style=Look("Small") });
    }
}
