using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Desk;

public sealed partial class Shell
{
    const string ModelSearch = "Model search", CopySearch = "Duplicate check";
    const int MostRows = 200;
    Func<ModelFolder[]> modelFolders = ModelScan.DefaultFolders;
    ScanReport? scan;
    bool fillingFilter;

    void InitMyModels()
    {
        ScanModels.Click += async (_,_) => await FindMyModels();
        ScanCopies.Click += async (_,_) => await FindCopies();
        AppFilter.SelectionChanged += (_,_) => { if (!fillingFilter) ShowMyModels(); };
        MyModelsNote.RegisterPropertyChangedCallback(TextBlock.TextProperty,(_,_) => MyModelsNote.Visibility = MyModelsNote.Text.Length>0 ? Visibility.Visible : Visibility.Collapsed);
        ResetMyModels();
    }

    void ResetMyModels()
    {
        scan = null;
        CopyRows.Children.Clear();
        MyModelsState.Text = "Not looked yet. Choose Find models.";
        MyModelsNote.Text = "Checking for duplicates also reads whole files, which can take minutes. You can cancel at any time.";
        FillFilter();
        ShowMyModels();
    }

    void FillFilter()
    {
        fillingFilter = true;
        AppFilter.Items.Clear();
        AppFilter.Items.Add("All apps");
        foreach (var app in (scan?.Models ?? []).Select(m=>m.App).Distinct()) AppFilter.Items.Add(app);
        AppFilter.SelectedIndex = 0;
        AppFilter.Visibility = AppFilter.Items.Count>2 ? Visibility.Visible : Visibility.Collapsed;
        fillingFilter = false;
        ScanCopies.IsEnabled = scan?.Models.Count>1;
    }

    async Task FindMyModels()
    {
        if (active!=null) return;
        ResetMyModels();
        MyModelsState.Text = "Looking.";
        var outcome = await Run(ModelSearch,false,async token => {
            var report = await Task.Run(()=>ModelScan.Scan(modelFolders(),token),token);
            return () => {
                scan = report;
                int count = report.Models.Count;
                MyModelsState.Text = count==0 ? "No models found in the usual folders." : $"{count:N0} {(count==1 ? "model" : "models")}, {Size(report.Bytes)} in total.";
                MyModelsNote.Text = FolderNote(report);
                FillFilter();
                ShowMyModels();
            };
        },busy:"Looking in the folders these apps use.");
        if (outcome is null or "Completed") return;
        MyModelsState.Text = outcome=="Cancelled" ? "Search cancelled. Choose Find models to try again." : "Could not look for models. Try again.";
    }

    static string FolderNote(ScanReport report)
    {
        string Apps(string status) => string.Join(", ",report.Folders.Where(f=>f.Status==status).Select(f=>f.App).Distinct());
        var lines = new List<string>();
        if (Apps("not_found") is { Length: >0 } missing) lines.Add($"No folder in the usual place: {missing}.");
        if (Apps("empty") is { Length: >0 } empty) lines.Add($"Folder found, but no models: {empty}.");
        if (Apps("blocked") is { Length: >0 } blocked) lines.Add($"Could not open the folder, or it is on a network drive: {blocked}.");
        if (Apps("limit") is { Length: >0 } limit) lines.Add($"Too many files to read them all, so the list may be incomplete: {limit}.");
        if (report.Folders.Sum(f=>f.Skipped) is > 0 and var skipped) lines.Add($"Skipped {skipped:N0} {(skipped==1 ? "item" : "items")} that could not be read, are online-only or link elsewhere.");
        return string.Join("\n",lines);
    }

    void ShowMyModels()
    {
        MyModelRows.Children.Clear();
        var app = AppFilter.SelectedIndex>0 ? (string)AppFilter.SelectedItem : null;
        var models = (scan?.Models ?? []).Where(m=>app==null || m.App==app).ToArray();
        foreach (var group in models.Take(MostRows).GroupBy(m=>m.App))
        {
            MyModelRows.Children.Add(new TextBlock { Text=$"{group.Key} ({models.Count(m=>m.App==group.Key):N0})", Style=(Style)Nav.Resources["Section"] });
            foreach (var model in group) MyModelRow(model);
        }
        if (models.Length>MostRows) MyModelRows.Children.Add(new TextBlock { Text=$"Showing the first {MostRows} of {models.Length:N0}. Choose one app above, or use ./lait models installed to list them all.", TextWrapping=TextWrapping.Wrap });
    }

    void MyModelRow(InstalledModel model)
    {
        var name = ModelGuide.Clean(model.Name);
        var guide = ModelGuide.For(model);
        var facts = string.Join("  \u00B7  ",new[]{ model.Bytes>0 ? Size(model.Bytes) : "", model.Format is "None" or "Unknown" || model.Format==model.App ? "" : model.Format, model.Architecture }.Where(s=>s.Length>0));
        var row = new StackPanel { Spacing=4, Padding=new Thickness(18,14,18,16) };
        row.Children.Add(new TextBlock { Text=name, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
        if (facts.Length>0) row.Children.Add(new TextBlock { Text=facts, Style=(Style)Nav.Resources["Note"] });
        row.Children.Add(new TextBlock { Text=guide.Route+".", TextWrapping=TextWrapping.Wrap });
        if (model.Format=="Foundry Local" && catalogEntries.FirstOrDefault(e=>e.Id==model.Name) is { } entry)
            row.Children.Add(new TextBlock { Text=$"License: {Terms(entry)}.", TextWrapping=TextWrapping.Wrap, IsTextSelectionEnabled=true });
        var actions = new StackPanel { Orientation=Orientation.Horizontal, Spacing=8, Margin=new Thickness(0,8,0,0) };
        string closed = guide.Status is "unavailable" or "none" or "not_chat" ? "What to do" : "Use in my app";
        var use = new Button { Content=closed };
        AutomationProperties.SetName(use,$"{closed}: {name}");
        StackPanel? steps = null;
        use.Click += (_,_) => {
            if (steps==null) row.Children.Add(steps = UseSteps(model,guide));
            else { row.Children.Remove(steps); steps = null; }
            use.Content = steps==null ? closed : "Hide steps";
            AutomationProperties.SetName(use,$"{use.Content}: {name}");
        };
        actions.Children.Add(use);
        if (model.Files.Count>0)
        {
            var open = new Button { Content="Open folder" };
            AutomationProperties.SetName(open,$"Open folder for {name}");
            open.Click += (_,_) => {
                try { openFolder(model.Folder); Status.Text = "Folder opened in File Explorer."; }
                catch (Exception) { Status.Text = "Could not open the folder. It may have been moved or removed. Find models again."; }
            };
            actions.Children.Add(open);
        }
        row.Children.Add(actions);
        MyModelRows.Children.Add(Card(row,$"{name}. {facts}. {guide.Route}."));
    }

    StackPanel UseSteps(InstalledModel model,ModelGuide guide)
    {
        var panel = new StackPanel { Spacing=10, Margin=new Thickness(0,12,0,0) };
        panel.Children.Add(new TextBlock { Text=string.Join("\n",guide.Steps.Select((s,i)=>$"{i+1}. {s}")), TextWrapping=TextWrapping.Wrap, IsTextSelectionEnabled=true });
        if (model.Format=="Foundry Local" && guide.Status=="starter")
        {
            var attempt = new Button { Content="Try it in Explorer" };
            attempt.Click += async (_,_) => await TryInFoundry(model);
            panel.Children.Add(attempt);
        }
        if (guide.Files.Count==0) return panel;
        var language = new ComboBox { Header="Language", MinWidth=160 };
        language.Items.Add("C#");
        language.Items.Add("JavaScript");
        var code = new TextBox { Header="Code", IsReadOnly=true, AcceptsReturn=true, MaxHeight=170, TextWrapping=TextWrapping.Wrap, FontFamily=new FontFamily("Consolas"),
            HeaderTemplate=(DataTemplate)Nav.Resources["CodeHeader"] };
        var copy = new Button { Content="Copy code" };
        var helper = new Button();
        string Helper() => Path.GetFileName(guide.Files[language.SelectedIndex]);
        language.SelectionChanged += (_,_) => {
            code.Text = language.SelectedIndex==0 ? guide.CSharp : guide.JavaScript;
            helper.Content = $"Copy {Helper()}";
        };
        language.SelectedIndex = 0;
        copy.Click += (_,_) => CopyText(language.SelectedIndex==0 ? guide.CSharp : guide.JavaScript,"Code");
        helper.Click += (_,_) => {
            using var reader = new StreamReader(typeof(Shell).Assembly.GetManifestResourceStream("server/"+Helper())!);
            CopyText(reader.ReadToEnd(),$"All of {Helper()}");
        };
        panel.Children.Add(language);
        panel.Children.Add(code);
        // Stacked, because the names are too long for one line in a narrow window.
        panel.Children.Add(copy);
        panel.Children.Add(helper);
        return panel;
    }

    void CopyText(string text,string what)
    {
        bool copied;
        try { copied = copyText(text); }
        catch (Exception) { copied = false; }
        Status.Text = copied ? $"{what} copied." : "Could not copy. Try again.";
    }

    async Task TryInFoundry(InstalledModel model)
    {
        if (active!=null) return;
        // The model can be in another app's folder.
        if (scan?.Folders.FirstOrDefault(f=>f.App==model.App && model.Folder.StartsWith(f.Path.TrimEnd('\\')+'\\',StringComparison.OrdinalIgnoreCase)) is { } home) FoundryFolder.Text = home.Path;
        Go(9);
        await ListSaved();
        if (FoundryModel.Items.Contains(model.Name)) { FoundryModel.SelectedItem = model.Name; FoundryText.Focus(FocusState.Programmatic); Status.Text = "Model chosen. Add some text to try it."; }
        else FoundryState.Text = Status.Text = "That model is not in the folder chosen here. Check the folder and choose Find my models.";
    }

    async Task FindCopies()
    {
        if (active!=null || scan is not { } report) return;
        CopyRows.Children.Clear();
        var before = MyModelsNote.Text;
        MyModelsNote.Text = "Comparing files with matching sizes.";
        var outcome = await Run(CopySearch,false,async token => {
            long shown = 0;
            var found = await Task.Run(()=>ModelScan.FindDuplicates(report.Models,(read,total)=>{
                var percent = total>0 ? read*100/total : 0;
                if (percent<shown+5) return;
                shown = percent;
                OnPage(token,()=>MyModelsNote.Text = $"Comparing files with matching sizes: {percent}%");
            },token),token);
            return () => ShowCopies(report,found);
        },busy:"Comparing files. This can take a few minutes. You can cancel.");
        MyModelsNote.Text = before;
        if (outcome is null or "Completed") return;
        CopyNote(outcome=="Cancelled" ? "Duplicate check cancelled. Nothing was changed." : "Could not finish the duplicate check. Nothing was changed.");
    }

    void CopyNote(string text) => CopyRows.Children.Add(new TextBlock { Text=text, TextWrapping=TextWrapping.Wrap });

    void ShowCopies(ScanReport report,DuplicateReport found)
    {
        CopyRows.Children.Add(new TextBlock { Text="Duplicates", Style=(Style)Nav.Resources["Section"] });
        if (found.Groups.Count==0) CopyNote("No duplicate model files found.");
        else CopyNote($"Extra copies use {Size(found.Groups.Sum(g=>g.ExtraBytes))}. Nothing was changed. To free space, remove a model in the app it belongs to.");
        foreach (var group in found.Groups)
        {
            var title = $"{group.Copies.Count} copies of one {Size(group.Bytes)} file";
            var names = string.Join("\n",report.Models.Where(m=>group.ModelIds.Contains(m.Id)).Select(m=>$"{m.App}: {ModelGuide.Clean(m.Name)}"));
            var row = new StackPanel { Spacing=4, Padding=new Thickness(18,14,18,16) };
            row.Children.Add(new TextBlock { Text=title, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
            row.Children.Add(new TextBlock { Text=names, TextWrapping=TextWrapping.Wrap });
            CopyRows.Children.Add(Card(row,$"{title}. {names}"));
        }
        if (found.Unreadable>0) CopyNote($"{found.Unreadable:N0} {(found.Unreadable==1 ? "file" : "files")} could not be compared.");
    }
}
