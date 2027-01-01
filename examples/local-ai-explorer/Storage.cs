using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public sealed partial class Shell
{
    CatalogEntry[] catalogEntries = [];
    CatalogEntry[] candidates = [];
    Func<string,long> freeSpace = path => new DriveInfo(Path.GetPathRoot(Path.GetFullPath(path))!).AvailableFreeSpace;

    void InitStorage()
    {
        LookUp.Click += async (_,_) => await LookUpDetails();
        // What was looked up belongs to one folder.
        StorageFolder.TextChanged += (_,_) => { catalogEntries = []; ShowCatalog(); };
        ResetStorage();
    }

    void ResetStorage()
    {
        catalogEntries = [];
        StorageFolder.Text = Foundry.DefaultFolder;
        ShowCatalog();
    }

    static string Terms(CatalogEntry entry) => entry.License.Length==0 ? "not stated"
        : entry.LicenseText.Length==0 ? entry.License : $"{entry.License} ({entry.LicenseText.TrimEnd('.')})";

    void ShowCatalog(string? problem=null)
    {
        CatalogRows.Children.Clear();
        candidates = [.. catalogEntries.Where(e=>!e.Cached && e.Task=="chat-completion" && e.Device=="CPU").OrderBy(e=>e.SizeMb)];
        StorageState.Text = problem ?? (!foundryInstalled ? FoundryMissing
            : catalogEntries.Length==0 ? "Asks Microsoft for the list. Nothing is downloaded until you choose a model."
            : candidates.Length==0 ? "There are no other text models for this PC's processor."
            : $"{candidates.Length:N0} text models that run on this PC's processor, smallest first.");
        if (candidates.Length==0) return;
        long free;
        try { free = freeSpace(StorageFolder.Text.Trim()); }
        catch (Exception ex) when (ex is IOException or ArgumentException or UnauthorizedAccessException) { free = 0; }
        foreach (var entry in candidates)
        {
            long size = (long)entry.SizeMb<<20;
            bool stated = entry.SizeMb>0 && entry.License.Length>0;
            // Leave some room for temporary files and for Windows.
            bool fits = free>=size+size/5+(1L<<30);
            var detail = !stated ? "The list gives no size or license for this one, so Explorer will not download it."
                : $"{Size(size)}  \u00B7  License: {entry.License}{(fits ? "" : "\nNot enough free space for this one.")}";
            Button? get = null;
            if (stated && fits)
            {
                get = new Button { Content="Download" };
                AutomationProperties.SetName(get,$"Download {entry.Id}");
                get.Click += async (_,_) => await DownloadModel(entry);
            }
            CatalogRows.Children.Add(Card(Row(Badge(Lait.Integration.ModelScan.Foundry),entry.Id,detail,get),$"{entry.Id}. {detail}"));
        }
    }

    async Task LookUpDetails()
    {
        if (active!=null || !foundryInstalled) return;
        var request = new FoundryRequest("catalog",StorageFolder.Text.Trim());
        string? problem = null;
        var outcome = await Run("Asking Foundry Local for its model list.",null,async token => {
            var reply = await AskFoundry(request,_=>{},TimeSpan.FromMinutes(2),token);
            var models = reply.Models?.Where(m=>Foundry.IsId(m.Id)).ToArray();
            if (models is not { Length: >0 }) throw new Problem("Failed","The model list could not be reached. Your saved models still work. Check the internet connection and try again.");
            return () => catalogEntries = models;
        },message=>problem = message);
        if (outcome==null) return;
        ShowCatalog(problem);
        // Saved models can now show their license.
        if (outcome=="Completed") ShowMyModels();
    }

    async Task DownloadModel(CatalogEntry entry)
    {
        if (active!=null) return;
        var folder = StorageFolder.Text.Trim();
        var size = Size((long)entry.SizeMb<<20);
        if (!await Ask($"Download {entry.Id}?",$"Size: {size}\nLicense: {Terms(entry)}\nFrom: Microsoft\nSaved in: {folder}\n\nBy downloading, you accept the license.",$"Download {size}")) return;
        // The page can change while the question is open.
        if (active!=null || GetModelPage.Visibility!=Visibility.Visible || !candidates.Contains(entry) || StorageFolder.Text.Trim()!=folder) return;
        var request = new FoundryRequest("download",folder) { Model=entry.Id, ApprovedMb=entry.SizeMb, ApprovedLicense=entry.License };
        var outcome = await Run($"Starting the download of {entry.Id}. Stay on this page until it is done.",$"Download \u00B7 {entry.Id}",async token => {
            await AskFoundry(request,part => {
                if (part.Percent is { } percent && double.IsFinite(percent)) OnPage(token,()=>Status.Text = $"Downloading {entry.Id}: {Math.Clamp(percent,0,100):N0}%");
            },TimeSpan.FromHours(6),token);
            return () => {};
        },message=>Say(message.StartsWith("Cancelled") ? "Download cancelled. Part of it may remain in the folder. Downloading again finishes the job." : message,true));
        if (outcome!="Completed") return;
        catalogEntries = [.. catalogEntries.Select(e=>e.Id==entry.Id ? e with { Cached=true } : e)];
        ShowCatalog();
        // The same model can also be saved in another folder.
        var copy = await FindMyModels() ? Runnable.FirstOrDefault(m=>m.Name==entry.Id && Within(m,folder)) : null;
        if (copy==null) { Say($"{entry.Id} was downloaded, but it is not in the list yet. Look for your models again."); return; }
        chosen = copy;
        Refresh();
        Say($"{entry.Id} is saved. Choose Try a model to use it.");
    }
}
