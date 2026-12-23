using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public sealed partial class Shell
{
    const string LookUpTask = "Model details", DownloadTask = "Model download";
    CatalogEntry[] catalogEntries = [];
    CatalogEntry[] candidates = [];
    Action<string> openFolder = path => Process.Start(new ProcessStartInfo(path) { UseShellExecute=true })?.Dispose();
    Func<string,long> freeSpace = path => new DriveInfo(Path.GetPathRoot(Path.GetFullPath(path))!).AvailableFreeSpace;

    // Other models Explorer can use, with the terms recorded for the pinned files.
    static (string Name,string Folder,string[] Files,string License)[] OtherModels => [
        ("MiniLM (search)",Path.Combine(Path.GetTempPath(),"local-ai-toolkit","models"),["minilm.onnx","vocab.txt"],"Apache-2.0"),
        ("MobileNetV2 (picture labels)",Path.Combine(Path.GetTempPath(),"local-ai-toolkit","models"),["mobilenetv2-12.onnx","synset.txt"],"Apache-2.0"),
        ("ViT-GPT-2 (captions)",Path.GetFullPath("../local-caption/.assets",Layout.Root),["encoder_model_quantized.onnx","decoder_model_quantized.onnx","vocab.json"],"see the local-caption README")
    ];

    void InitStorage()
    {
        ListModels.Click += async (_,_) => await ListSaved();
        LookUp.Click += async (_,_) => await LookUpDetails();
        Candidate.SelectionChanged += (_,_) => { dismissClear?.Invoke(); ShowCandidate(); };
        GetModel.Click += (_,_) => DescribeDownload();
        BindClear(GetModel,DownloadPrompt,KeepDownload,ConfirmDownload,()=>_ = DownloadModel(),GetModel);
        ShowStorage();
    }

    void ShowStorage(string? problem=null)
    {
        SavedRows.Children.Clear();
        foreach (var model in savedModels)
        {
            var entry = catalogEntries.FirstOrDefault(e=>e.Id==model.Id);
            SavedRow(model.Id,model.Folder,model.Bytes,entry!=null ? $"License: {Terms(entry)}. Download size: {Size((long)entry.SizeMb<<20)}."
                : catalogEntries.Length>0 ? "License and download size: not in the current catalog." : "License and download size: not looked up yet.");
        }
        int others = 0;
        if (listed)
            foreach (var (name,folder,files,license) in OtherModels)
            {
                var paths = files.Select(f=>new FileInfo(Path.Combine(folder,f))).ToArray();
                if (!paths.All(f=>f.Exists)) continue;
                others++;
                SavedRow(name,folder,paths.Sum(f=>f.Length),$"License: {license}, from Explorer's own records.");
            }
        StorageState.Text = problem ?? (SavedRows.Children.Count>0
            ? $"{savedModels.Length} Foundry Local and {others} other. {Size(savedModels.Sum(m=>m.Bytes))} used by Foundry Local models."
            : listed ? "No models found in this folder." : "Not looked yet. Choose List models.");
        LookUp.IsEnabled = foundryInstalled && !Manual.IsOn;
        candidates = [.. catalogEntries.Where(e=>!e.Cached && e.Task=="chat-completion" && e.Device=="CPU").OrderBy(e=>e.SizeMb)];
        Candidate.Items.Clear();
        foreach (var entry in candidates) Candidate.Items.Add($"{entry.Id} · {Size((long)entry.SizeMb<<20)}");
        Candidate.IsEnabled = candidates.Length>0;
        ShowCandidate();
    }

    static string Terms(CatalogEntry entry) => entry.License.Length==0 ? "not stated"
        : entry.LicenseText.Length==0 ? entry.License : $"{entry.License} ({entry.LicenseText.TrimEnd('.')})";

    void SavedRow(string name,string folder,long bytes,string details)
    {
        var row = new StackPanel { Spacing=4, Padding=new Thickness(18,12,18,12) };
        row.Children.Add(new TextBlock { Text=name, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
        row.Children.Add(new TextBlock { Text=$"{Size(bytes)} on disk", TextWrapping=TextWrapping.Wrap });
        row.Children.Add(new TextBlock { Text=folder, TextWrapping=TextWrapping.Wrap, IsTextSelectionEnabled=true, Style=(Style)Nav.Resources["Note"] });
        row.Children.Add(new TextBlock { Text=details, TextWrapping=TextWrapping.Wrap, IsTextSelectionEnabled=true });
        var open = new Button { Content="Open folder", Margin=new Thickness(0,4,0,0) };
        AutomationProperties.SetName(open,$"Open folder for {name}");
        open.Click += (_,_) => {
            try { openFolder(folder); Status.Text = "Folder opened in File Explorer."; }
            catch (Exception) { Status.Text = "Could not open the folder. It may have been moved or removed. List models again."; }
        };
        row.Children.Add(open);
        SavedRows.Children.Add(Card(row,$"{name}. {Size(bytes)} on disk. {details}"));
    }

    void ShowCandidate()
    {
        GetModel.IsEnabled = false;
        if (!foundryInstalled) { CandidateInfo.Text = FoundryMissing; return; }
        if (Manual.IsOn) { CandidateInfo.Text = "Manual tools only. Turn that off in Privacy & settings to get models."; return; }
        if (catalogEntries.Length==0) { CandidateInfo.Text = "Choose Look up license and size first. You can then see what is available."; return; }
        if (Candidate.SelectedIndex<0) { CandidateInfo.Text = candidates.Length==0 ? "The catalog lists no other text models for this PC's processor." : "Choose a model to see its size and license."; return; }
        var entry = candidates[Candidate.SelectedIndex];
        if (entry.SizeMb<=0 || entry.License.Length==0)
        {
            CandidateInfo.Text = "The catalog does not state a size and a license for this model, so Explorer will not download it.";
            return;
        }
        long size = (long)entry.SizeMb<<20, free;
        try { free = freeSpace(FoundryFolder.Text.Trim()); }
        catch (Exception ex) when (ex is IOException or ArgumentException or UnauthorizedAccessException) { free = 0; }
        CandidateInfo.Text = $"Download size: {Size(size)}. Free space: {Size(free)}.\nLicense: {Terms(entry)}.";
        // Leave some room for temporary files and for Windows.
        if (free<size+size/5+(1L<<30)) { CandidateInfo.Text += "\nNot enough free space. Free some up or choose a smaller model."; return; }
        GetModel.IsEnabled = true;
    }

    void DescribeDownload()
    {
        if (Candidate.SelectedIndex<0) return;
        var entry = candidates[Candidate.SelectedIndex];
        var size = Size((long)entry.SizeMb<<20);
        DownloadQuestion.Text = $"Download {entry.Id} from Microsoft?\nSize: {size}.\nLicense: {Terms(entry)}. By downloading, you accept it.\nSaved in: {FoundryFolder.Text.Trim()}";
        AutomationProperties.SetHelpText(KeepDownload,DownloadQuestion.Text);
        ConfirmDownload.Content = $"Download {size}";
    }

    async Task LookUpDetails()
    {
        if (active!=null || !LookUp.IsEnabled) return;
        if (savedModels.Length==0) await ListSaved();
        if (active!=null || closing) return;
        StorageState.Text = "Asking Foundry Local for licenses and sizes.";
        var request = new FoundryRequest("catalog",FoundryFolder.Text.Trim());
        var outcome = await Run(LookUpTask,true,async token => {
            var reply = await AskFoundry(request,_=>{},TimeSpan.FromMinutes(2),token);
            var models = reply.Models?.Where(m=>Foundry.IsId(m.Id)).ToArray();
            if (models is not { Length: >0 }) throw new Problem("Failed","The model catalog could not be reached. Your saved models still work. Check the internet connection and try again.");
            return () => catalogEntries = models;
        },busy:"Looking up licenses and download sizes.");
        ShowStorage(outcome switch { null or "Completed" => null, "Cancelled" => "Lookup cancelled. Your models are unchanged.", _ => Status.Text });
    }

    async Task DownloadModel()
    {
        if (active!=null || Manual.IsOn || Candidate.SelectedIndex<0) return;
        var entry = candidates[Candidate.SelectedIndex];
        var request = new FoundryRequest("download",FoundryFolder.Text.Trim()) { Model=entry.Id, ApprovedMb=entry.SizeMb, ApprovedLicense=entry.License };
        CandidateInfo.Text = "Starting the download.";
        var outcome = await Run(DownloadTask,true,async token => {
            await AskFoundry(request,part => {
                if (part.Percent is { } percent && double.IsFinite(percent)) OnPage(token,()=>CandidateInfo.Text = $"Downloading {entry.Id}: {Math.Clamp(percent,0,100):N0}%");
            },TimeSpan.FromHours(6),token);
            return () => {};
        },$"{DownloadTask} · {entry.Id}","Downloading. Keep Explorer open and stay on this page, or cancel.");
        var message = outcome switch {
            null => null,
            "Completed" => $"{entry.Id} is ready. Open Foundry Local (Alt+F) to use it.",
            "Cancelled" => "Download cancelled. Part of it may remain in the folder. Downloading again finishes the job.",
            _ => Status.Text
        };
        if (outcome=="Completed")
        {
            catalogEntries = [.. catalogEntries.Select(e=>e.Id==entry.Id ? e with { Cached=true } : e)];
            await ListSaved();
        }
        if (message!=null) CandidateInfo.Text = Status.Text = message;
    }
}
