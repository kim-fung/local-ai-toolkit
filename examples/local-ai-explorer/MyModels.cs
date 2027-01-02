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
    const int MostRows = 200;
    Func<ModelFolder[]> modelFolders = ModelScan.DefaultFolders;
    ScanReport? scan;
    bool fillingFilter, wideRows = true;
    // A Foundry Local folder that only Explorer was told about.
    string ownFolder = "";

    // Models that Try a model can run. Judged by file and name, so a run can still fail.
    InstalledModel[] Runnable => [.. (scan?.Models ?? []).Where(CanTry)];
    bool CanTry(InstalledModel model) => ModelGuide.For(model).Status switch { "local_server" => true, "starter" => foundryInstalled && Foundry.IsId(model.Name), _ => false };
    // Ollama also lists models that it only runs online.
    int Saved => scan?.Models.Count(m=>m.Status!="online") ?? 0;

    void InitMyModels()
    {
        ScanModels.Click += async (_,_) => await FindMyModels();
        ScanCopies.Click += async (_,_) => await FindCopies();
        AppFilter.SelectionChanged += (_,_) => { if (!fillingFilter) ShowMyModels(); };
        ModelSearch.TextChanged += (_,_) => { if (!fillingFilter) ShowMyModels(); };
        ResetMyModels();
    }

    void ResetMyModels()
    {
        scan = null;
        chosen = null;
        ownFolder = "";
        CopyRows.Children.Clear();
        MyModelsState.Text = "Find the models on this PC";
        Note("Explorer looks where Foundry Local, LM Studio, Ollama and Hugging Face save theirs. It only reads, and sends nothing anywhere.");
        FillFilter();
        ShowMyModels();
    }

    void Note(string text)
    {
        MyModelsNote.Text = text;
        MyModelsNote.Visibility = text.Length>0 ? Visibility.Visible : Visibility.Collapsed;
    }

    void FillFilter()
    {
        fillingFilter = true;
        AppFilter.Items.Clear();
        AppFilter.Items.Add("All apps");
        foreach (var app in (scan?.Models ?? []).Select(m=>m.App).Distinct()) AppFilter.Items.Add(app);
        AppFilter.SelectedIndex = 0;
        ModelSearch.Text = "";
        fillingFilter = false;
        bool any = scan?.Models.Count>0;
        ModelFilters.Visibility = scan?.Models.Count>4 ? Visibility.Visible : Visibility.Collapsed;
        RemoveHelp.Visibility = Storage.Visibility = ScanCopies.Visibility = any ? Visibility.Visible : Visibility.Collapsed;
        ScanModels.Content = scan==null ? "Find my models" : "Look again";
        // The first search is the main action. Later ones are not.
        ScanModels.Style = scan==null ? Look("AccentButtonStyle") : Look("DefaultButtonStyle");
        ShowStorageBar();
    }

    void ShowStorageBar()
    {
        StorageBar.Children.Clear();
        StorageBar.ColumnDefinitions.Clear();
        StorageLegend.Children.Clear();
        foreach (var app in (scan?.Models ?? []).GroupBy(m=>m.App))
        {
            var bytes = app.SelectMany(m=>m.Files).DistinctBy(f=>f.Identity).Sum(f=>f.Bytes);
            if (bytes==0) continue;
            var fill = new SolidColorBrush(AppMark(app.Key).Color);
            var part = new Border { Background=fill };
            Grid.SetColumn(part,StorageBar.ColumnDefinitions.Count);
            StorageBar.ColumnDefinitions.Add(new() { Width=new(bytes,GridUnitType.Star), MinWidth=4 });
            StorageBar.Children.Add(part);
            var key = new StackPanel { Orientation=Orientation.Horizontal, Spacing=8 };
            key.Children.Add(new Border { Width=10, Height=10, CornerRadius=new(3), Background=fill, VerticalAlignment=VerticalAlignment.Center });
            key.Children.Add(new TextBlock { Text=$"{app.Key}  {Size(bytes)}", Style=Look("Small") });
            StorageLegend.Children.Add(key);
        }
    }

    async Task<bool> FindMyModels()
    {
        if (active!=null) return false;
        var (keep,keepOther) = (chosen?.Id,other?.Id);
        ResetMyModels();
        var outcome = await Run("Looking in the folders these apps use.",null,async token => {
            var folders = modelFolders();
            var own = StorageFolder.Text.Trim();
            // A folder typed under Get a model counts too.
            bool added = Path.IsPathFullyQualified(own) && !folders.Any(f=>f.Path.TrimEnd('\\').Equals(own.TrimEnd('\\'),StringComparison.OrdinalIgnoreCase));
            if (added) folders = [.. folders,new(ModelScan.Foundry,own,true)];
            var report = await Task.Run(()=>ModelScan.Scan(folders,token),token);
            return () => {
                scan = report;
                ownFolder = added ? own : "";
                int count = Saved, online = report.Models.Count-count;
                MyModelsState.Text = count==0 ? "No models found" : $"{count:N0} {(count==1 ? "model" : "models")}, {Size(report.Bytes)}";
                Note(string.Join("\n",new[]{ online==0 ? "" : $"{online:N0} more {(online==1 ? "runs" : "run")} online and {(online==1 ? "is" : "are")} not saved here.", FolderNote(report) }.Where(s=>s.Length>0)));
                chosen = Runnable.FirstOrDefault(m=>m.Id==keep);
                other = Runnable.FirstOrDefault(m=>m.Id==keepOther);
                FillFilter();
                ShowMyModels();
            };
        });
        ShowHome();
        return outcome=="Completed";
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
        var find = ModelSearch.Text.Trim();
        var models = (scan?.Models ?? []).Where(m=>(app==null || m.App==app) && m.Name.Contains(find,StringComparison.OrdinalIgnoreCase)).ToArray();
        // Models that can be tried come first within each app.
        foreach (var group in models.OrderByDescending(CanTry).Take(MostRows).GroupBy(m=>m.App).OrderBy(g=>g.Key))
        {
            MyModelRows.Children.Add(new TextBlock { Text=$"{group.Key} ({models.Count(m=>m.App==group.Key):N0})", Style=Look("Section") });
            foreach (var model in group) MyModelRows.Children.Add(ModelRow(model));
        }
        if (models.Length>MostRows) MyModelRows.Children.Add(new TextBlock { Text=$"Showing {MostRows} of {models.Length:N0}. Search or choose one app to see others.", Style=Look("Note") });
        if (models.Length==0 && scan?.Models.Count>0) MyModelRows.Children.Add(new TextBlock { Text="No model matches that search.", Style=Look("Note") });
    }

    static bool Within(InstalledModel model,string folder) => model.Folder.StartsWith(folder.TrimEnd('\\')+'\\',StringComparison.OrdinalIgnoreCase);

    static string Facts(InstalledModel model) => string.Join("  \u00B7  ",new[]{ model.Bytes>0 ? Size(model.Bytes) : "",
        model.Format is "None" or "Unknown" || model.Format==model.App ? "" : model.Format, model.Architecture }.Where(s=>s.Length>0));

    // Two saved copies of one Foundry Local model differ only in the end of their ID.
    static string NameOf(InstalledModel model)
    {
        var copy = System.Text.RegularExpressions.Regex.Match(model.Id,@"@(\d+)\z");
        return ModelGuide.Clean(model.Name)+(copy.Success && !model.Name.EndsWith(copy.Value) ? $" (copy {copy.Groups[1].Value})" : "");
    }

    Border ModelRow(InstalledModel model)
    {
        var name = NameOf(model);
        var guide = ModelGuide.For(model);
        var facts = Facts(model);
        var spoken = $"{name}, {model.App}";
        // A reason only where the model cannot be tried here.
        var detail = CanTry(model) ? facts : string.Join("\n",new[]{ facts, guide.Status=="starter" ? "Explorer was built without Foundry Local, but your app can use it." : guide.Route+"." }.Where(s=>s.Length>0));
        if (model.Format=="Foundry Local" && catalogEntries.FirstOrDefault(e=>e.Id==model.Name) is { } entry) detail += $"  \u00B7  License: {(entry.License.Length==0 ? "not stated" : entry.License)}";
        var buttons = new StackPanel { Orientation=Orientation.Horizontal, Spacing=4 };
        if (CanTry(model))
        {
            var attempt = new Button { Content="Try" };
            AutomationProperties.SetName(attempt,$"Try {spoken}");
            attempt.Click += (_,_) => { if (active==null) { chosen = model; Go(TryItem,Math.Max(0,Tab(places[2]))); } };
            buttons.Children.Add(attempt);
        }
        var menu = new MenuFlyout { Placement=Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.BottomEdgeAlignedRight };
        MenuFlyoutItem Item(string text,string glyph,Action act)
        {
            var item = new MenuFlyoutItem { Text=text, Icon=new FontIcon { Glyph=glyph } };
            item.Click += (_,_) => act();
            menu.Items.Add(item);
            return item;
        }
        var what = guide.Files.Count>0 || guide.Status=="starter" ? "Use in my app" : "What to do";
        var use = new Button { Content=what };
        AutomationProperties.SetName(use,$"{what}: {spoken}");
        use.Click += async (_,_) => { if (active==null) await ShowUse(model); };
        buttons.Children.Add(use);
        var useItem = Item(what,"\uE943",()=>_ = ShowUse(model));
        if (model.Files.Count>0) Item("Open folder","\uE838",()=>OpenModelFolder(model));
        var more = new Button { Content=new FontIcon { Glyph="\uE712", FontSize=14 }, Flyout=menu, Background=new SolidColorBrush(Microsoft.UI.Colors.Transparent), BorderThickness=new(0), Padding=new(9) };
        AutomationProperties.SetName(more,$"More for {spoken}");
        buttons.Children.Add(more);
        var card = Card(Row(Badge(model.App),name,detail,buttons),$"{name}. {detail}");
        // A narrow window has no room for the second button, so it moves into the menu.
        Action<bool> fit = wide => {
            use.Visibility = wide ? Visibility.Visible : Visibility.Collapsed;
            useItem.Visibility = wide ? Visibility.Collapsed : Visibility.Visible;
            more.Visibility = wide && model.Files.Count==0 ? Visibility.Collapsed : Visibility.Visible;
        };
        card.Tag = fit;
        fit(wideRows);
        return card;
    }

    void OpenModelFolder(InstalledModel model)
    {
        try { openFolder(model.Folder); }
        catch (Exception) { Say("Could not open the folder. It may have been moved or removed. Look for your models again.",true); }
    }

    // What the person just did with a model, so the code can do the same. A question has no job.
    sealed record Tried(Job? Job,string? ServerName=null,int? Port=null)
    {
        public bool Summary => Job?.Result=="summary";
        public bool Own => Job?.Result=="answer";
        public bool Form => Job?.Fields!=null;
        public string? Instruction => Summary ? Prompts.Shorten : Job?.Instruction;
        // The C# file that checks the result, if there is one.
        public string? Check => Summary ? "SummaryCheck.cs" : Form ? "FieldCheck.cs" : null;
    }

    async Task ShowUse(InstalledModel model,Tried? tried=null)
    {
        var guide = ModelGuide.For(model);
        var dialog = Dialog(guide.Status is "starter" or "local_server" ? "Use in my app" : "What to do",UseSteps(model,guide,tried),"","Close");
        dialog.Resources["ContentDialogMaxWidth"] = 720d;
        // Closing loses nothing, so it does not need to stand out.
        dialog.DefaultButton = ContentDialogButton.None;
        await dialog.ShowAsync();
    }

    ScrollViewer UseSteps(InstalledModel model,ModelGuide guide,Tried? tried)
    {
        var panel = new StackPanel { Spacing=12, Padding=new(0,0,12,0) };
        StackPanel create = new() { Spacing=12 }, add = new() { Spacing=12 };
        var state = new TextBlock { Style=Look("Small") };
        void Text(StackPanel to,string text,string look="Text") => to.Children.Add(new TextBlock { Text=text, Style=Look(look), IsTextSelectionEnabled=true });
        Text(panel,$"{NameOf(model)}  \u00B7  {model.App}","Note");
        // The first step of a ready route is the command, which is easier to copy from its own box.
        bool ready = guide.Status is "starter" or "local_server";
        int port = tried?.Port ?? PortOf(model.App);
        if (ready)
        {
            var kind = new SelectorBar { Margin=new(-12,-4,0,0) };
            AutomationProperties.SetName(kind,"Kind of app");
            kind.Items.Add(new() { Text="New app" });
            kind.Items.Add(new() { Text="An app I have" });
            // A new app does not fill in fields, so after that the code comes first.
            bool code = tried is { Form: true };
            kind.SelectedItem = kind.Items[code ? 1 : 0];
            (create.Visibility,add.Visibility) = code ? (Visibility.Collapsed,Visibility.Visible) : (Visibility.Visible,Visibility.Collapsed);
            kind.SelectionChanged += (_,_) => {
                bool first = kind.SelectedItem==kind.Items[0];
                create.Visibility = first ? Visibility.Visible : Visibility.Collapsed;
                add.Visibility = first ? Visibility.Collapsed : Visibility.Visible;
                state.Text = "";
            };
            panel.Children.Add(kind);
            panel.Children.Add(create);
            Text(create,"Open PowerShell in your copy of Local AI Toolkit and paste this. It shows what it will make. Add --apply to make it. The app can answer questions and summarize a text file, with the same instruction as Explorer."
                +(tried is { Own: true } ? " To use yours, replace the one in its code that starts with \u201CShorten this text\u201D. The app still treats the result as a summary"+(UsesServer(model) ? "." : ", and splits long text into parts.")
                : tried is { Form: true } ? " It does not fill in fields yet. The other tab has the code to add." : ""));
            var command = CodeText(create,ModelGuide.MakeAppCommand(model,ownFolder.Length>0 && Within(model,ownFolder) ? ownFolder : ""));
            if (UsesServer(model) && port!=UsualPort(model.App)) Text(create,$"Your {model.App} uses port {port}, so put that in the new app's model.json.");
            var copy = new Button { Content="Copy command", Style=Look("AccentButtonStyle") };
            copy.Click += (_,_) => { Copy(command.Text,"Command"); state.Text = Status.Text; };
            var copies = Buttons();
            copies.Children.Add(copy);
            if (tried is { Own: true, Instruction: { } own })
            {
                var copyOwn = new Button { Content="Copy my instruction" };
                copyOwn.Click += (_,_) => { Copy(own,"Instruction"); state.Text = Status.Text; };
                copies.Children.Add(copyOwn);
            }
            create.Children.Add(copies);
        }
        panel.Children.Add(add);
        var steps = guide.Steps.Skip(ready ? 1 : 0).Select(s=>ready && s.StartsWith("Or ") ? s[(s.IndexOf(guide.Files.Count>0 ? ". " : ", ",StringComparison.Ordinal)+2)..] : s).Select(s=>char.ToUpperInvariant(s[0])+s[1..]).ToArray();
        if (guide.Status=="starter") steps = [.. steps,"To add Foundry Local to another .NET app, preview it in your copy of the toolkit: ./lait add summarize --project PATH --integrate --provider foundry --plan"];
        if (guide.Status=="starter" && tried is { Form: true }) steps = ["Use an app made with the command under New app, or add Foundry Local to another .NET app: ./lait add summarize --project PATH --integrate --provider foundry --plan","Add FieldCheck.cs to the project. It asks for the fields and looks for each value in your text.","Save the code below as FindFields.cs in the project.","Put your text in notes.txt, in the folder you run the app from.",
            "In an app made with the command under New app, add this line to Program.cs after the one that starts with await local.LoadAsync: if (command == \"check\") { await FindFields.RunAsync(local, stop.Token); return 0; }","Run ./run.ps1 check. It now fills in the fields instead of sending its test message. The other commands stay the same. In another app, call FindFields.RunAsync after it has loaded the model."];
        if (guide.Files.Count>0 && tried!=null) steps = TriedSteps(model,tried);
        // The code already has another port.
        if (port!=UsualPort(model.App)) steps = [.. steps.Where(s=>!s.EndsWith($"uses another port, change {UsualPort(model.App)}."))];
        for (int i=0; i<steps.Length; i++)
        {
            var step = new Grid { ColumnSpacing=10 };
            step.ColumnDefinitions.Add(new() { Width=GridLength.Auto });
            step.ColumnDefinitions.Add(new() { Width=new(1,GridUnitType.Star) });
            if (steps.Length>1) step.Children.Add(new TextBlock { Text=$"{i+1}.", Style=Look("Note") });
            var text = new TextBlock { Text=steps[i], Style=Look("Text"), IsTextSelectionEnabled=true };
            Grid.SetColumn(text,1);
            step.Children.Add(text);
            add.Children.Add(step);
        }
        if (guide.Status=="starter" && tried is { Form: true }) AddFormCode(add,model,tried,state);
        if (guide.Files.Count>0) AddCode(add,guide,model,state,tried,port);
        if (ready) Text(panel,UsesServer(model) ? $"People who use your app also need {model.App} and this model." : $"The app brings Foundry Local with it. Each PC needs its own copy of the model, {Size(model.Bytes)}.","Note");
        AutomationProperties.SetLiveSetting(state,Microsoft.UI.Xaml.Automation.Peers.AutomationLiveSetting.Polite);
        panel.Children.Add(state);
        return new() { Content=panel, HorizontalContentAlignment=HorizontalAlignment.Stretch };
    }

    // Side by side, three of them do not fit in a narrow window.
    StackPanel Buttons() => new() { Orientation=wideRows ? Orientation.Horizontal : Orientation.Vertical, Spacing=8 };

    // An answer keeps the name it came from, even if another one is chosen later.
    string? NameFor(InstalledModel model,Tried? tried) => tried?.ServerName ?? serverNames.GetValueOrDefault(model.Id);

    // JSON text is also valid in C# and JavaScript.
    static string Quoted(string text) => System.Text.Json.JsonSerializer.Serialize(text,new System.Text.Json.JsonSerializerOptions { Encoder=System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping });

    string[] TriedSteps(InstalledModel model,Tried tried) => [
        model.App==ModelScan.Ollama ? "Start Ollama." : "Start the server in LM Studio, on the Developer page, or in Bionic, under Settings > Local Model API.",
        "Add the helper to your project: LocalServer.cs for .NET 8 or later, or local-server.mjs for Node.js."+(tried.Summary ? " For C#, also add SummaryCheck.cs, which finds the sentences to check." : tried.Form ? " For C#, also add FieldCheck.cs, which looks for each value in your text." : ""),
        (tried.Job!=null ? $"Put your text in notes.txt, then run the code below. It uses the {(tried.Form ? "fields" : "instruction")} you tried." : "Run the code below with your own question.")
            +(model.App==ModelScan.LmStudio && NameFor(model,tried)==null ? " Replace NAME with the name LM Studio shows." : ""),
        $"Your code only contacts this PC, but {model.App} can be set up to use online models. Check its settings before sending private text."];

    const string ReadForm = "foreach (var field in FieldCheck.Read(fields, text, reply))\n    Console.WriteLine($\"{field.Name}: {field.Value ?? \"(empty)\"}{(field.Value != null && field.Source == null ? \" (not in the text)\" : \"\")}\");";

    // A file of its own, so its names cannot clash with the app's.
    static string FormFile(Job job) => "using System.IO;\nusing Lait.Integration;\n\nstatic class FindFields\n{\n    public static async Task RunAsync(LocalFoundry local, CancellationToken stop = default)\n    {\n" +
        $"        string[] fields = [{string.Join(", ",job.Names.Select(Quoted))}];\n        var text = File.ReadAllText(\"notes.txt\");\n" +
        "        local.ClearChat();\n        var reply = await local.ReplyAsync(FieldCheck.Ask(fields, text), stop);\n        local.ClearChat();\n" +
        "        if (reply is null) throw new InvalidDataException(\"No complete reply. Try shorter text or another model.\");\n" +
        "        "+ReadForm.Replace("\n","\n        ")+"\n    }\n}";

    void AddFormCode(StackPanel panel,InstalledModel model,Tried tried,TextBlock state)
    {
        var code = CodeText(panel,FormFile(tried.Job!));
        var copy = new Button { Content="Copy code" };
        copy.Click += (_,_) => { Copy(code.Text,"Code"); state.Text = Status.Text; };
        var check = new Button { Content="Copy FieldCheck.cs" };
        check.Click += (_,_) => CopyFile("FieldCheck.cs",state);
        var buttons = Buttons();
        buttons.Children.Add(copy);
        buttons.Children.Add(check);
        panel.Children.Add(buttons);
    }

    void CopyFile(string file,TextBlock state)
    {
        using var reader = new StreamReader(typeof(Shell).Assembly.GetManifestResourceStream("server/"+file)!);
        Copy(reader.ReadToEnd(),$"All of {file}");
        state.Text = Status.Text;
    }

    static (string CSharp,string JavaScript) TriedCode(InstalledModel model,Tried tried,string? serverName,int port)
    {
        bool ollama = model.App==ModelScan.Ollama;
        var name = Quoted(ollama ? model.Name : serverName ?? "NAME");
        const string Fence = ".replace(/^```(?:json)?\\s*|\\s*```$/gi, '')";
        const string Clean = ".replace(/^\\s*<think>[\\s\\S]*?<\\/think>/, '').trim()";
        if (tried is { Form: true, Job: { } job })
        {
            var names = string.Join(", ",job.Names.Select(Quoted));
            return ($"using Lait.Integration;\n\nstring[] fields = [{names}];\nvar text = File.ReadAllText(\"notes.txt\");\nusing var server = new LocalServer({port});\nvar reply = LocalServer.WithoutThinking(await server.AskAsync({name}, FieldCheck.Ask(fields, text)));\n"+ReadForm,
                $"import {{ readFileSync }} from 'node:fs';\nimport {{ ask }} from './local-server.mjs';\n\nconst fields = [{names}];\nconst text = readFileSync('notes.txt', 'utf8').trim();\nconst form = `{{${{fields.map(name => `${{JSON.stringify(name)}}: null`).join(', ')}}}}`;\n" +
                $"const reply = await ask({port}, {name},\n  `Text: ${{text}}\\n\\n{FieldCheck.Instruction}\\n${{form}}`);\nconsole.log(JSON.parse(reply{Clean}{Fence}));\n// Looking for each value in the text is only in C#.");
        }
        return tried.Instruction is not { } instruction
            ? ($"using Lait.Integration;\n\nusing var server = new LocalServer({port});\nvar reply = await server.AskAsync({name}, \"Your question\");\nConsole.WriteLine(LocalServer.WithoutThinking(reply));",
               $"import {{ ask }} from './local-server.mjs';\n\nconst reply = await ask({port}, {name}, 'Your question');\nconsole.log(reply{Clean});")
            : ($"using Lait.Integration;\n\nvar text = File.ReadAllText(\"notes.txt\");\nusing var server = new LocalServer({port});\nvar reply = await server.AskAsync({name},\n    {Quoted(instruction+Prompts.BeforeText)} + text);\n" +
               (tried.Summary ? "var summary = LocalServer.WithoutThinking(reply);\nConsole.WriteLine(summary);\n\n// Sentences to compare with the summary yourself\nforeach (var line in SummaryCheck.Describe(text, summary)) Console.WriteLine(line);"
                   : "Console.WriteLine(LocalServer.WithoutThinking(reply));"),
               $"import {{ readFileSync }} from 'node:fs';\nimport {{ ask }} from './local-server.mjs';\n\nconst text = readFileSync('notes.txt', 'utf8');\nconst reply = await ask({port}, {name},\n  {Quoted(instruction+Prompts.BeforeText)} + text);\nconsole.log(reply{Clean});"+(tried.Summary ? "\n// The check for changed sentences is only in C#." : ""));
    }

    static TextBlock CodeText(StackPanel panel,string text)
    {
        var code = new TextBlock { Text=text, Style=Look("Text"), FontFamily=new("Cascadia Mono, Consolas"), FontSize=13, IsTextSelectionEnabled=true, Tag="code" };
        panel.Children.Add(new Border { Style=Look("Code"), Child=code });
        return code;
    }

    void AddCode(StackPanel panel,ModelGuide guide,InstalledModel model,TextBlock state,Tried? tried,int port)
    {
        var language = new SelectorBar { Margin=new(-12,0,0,0) };
        AutomationProperties.SetName(language,"Language");
        language.Items.Add(new() { Text="C#" });
        language.Items.Add(new() { Text="JavaScript" });
        language.SelectedItem = language.Items[0];
        int Chosen() => Math.Max(0,language.Items.IndexOf(language.SelectedItem));
        string Helper() => Path.GetFileName(guide.Files[Chosen()]);
        // The name the server accepted is better than the placeholder in the guide.
        var name = NameFor(model,tried);
        int usual = UsualPort(model.App);
        string Named(string code) => code.Replace($"Server({usual})",$"Server({port})").Replace($"listModels({usual})",$"listModels({port})").Replace($"ask({usual},",$"ask({port},").Replace("\"NAME\"",Quoted(name ?? "NAME"));
        var (csharp,javascript) = tried==null ? (Named(guide.CSharp),Named(guide.JavaScript)) : TriedCode(model,tried,name,port);
        string Code() => Chosen()==0 ? csharp : javascript;
        panel.Children.Add(language);
        var code = CodeText(panel,Code());
        var copy = new Button { Content="Copy code" };
        var helper = new Button { Content=$"Copy {Helper()}" };
        var check = new Button { Content=$"Copy {tried?.Check}", Visibility=tried?.Check!=null ? Visibility.Visible : Visibility.Collapsed };
        language.SelectionChanged += (_,_) => {
            code.Text = Code();
            helper.Content = $"Copy {Helper()}";
            check.Visibility = tried?.Check!=null && Chosen()==0 ? Visibility.Visible : Visibility.Collapsed;
            state.Text = "";
        };
        copy.Click += (_,_) => { Copy(Code(),"Code"); state.Text = Status.Text; };
        helper.Click += (_,_) => CopyFile(Helper(),state);
        check.Click += (_,_) => CopyFile(tried!.Check!,state);
        var buttons = Buttons();
        buttons.Children.Add(copy);
        buttons.Children.Add(helper);
        buttons.Children.Add(check);
        panel.Children.Add(buttons);
    }

    async Task FindCopies()
    {
        if (active!=null || scan is not { } report) return;
        CopyRows.Children.Clear();
        await Run("Comparing files with matching sizes. This can take a few minutes.",null,async token => {
            long shown = 0;
            var found = await Task.Run(()=>ModelScan.FindDuplicates(report.Models,(read,total)=>{
                var percent = total>0 ? read*100/total : 0;
                if (percent<shown+5) return;
                shown = percent;
                OnPage(token,()=>Status.Text = $"Comparing files with matching sizes: {percent}%");
            },token),token);
            return () => ShowCopies(report,found);
        });
    }

    void ShowCopies(ScanReport report,DuplicateReport found)
    {
        void Line(string text) => CopyRows.Children.Add(new TextBlock { Text=text, Style=Look("Note") });
        CopyRows.Children.Add(new TextBlock { Text="Duplicates", Style=Look("Section") });
        if (found.Groups.Count==0) Line("No duplicate model files found.");
        else Line($"Extra copies use {Size(found.Groups.Sum(g=>g.ExtraBytes))}. Nothing was changed. To free space, remove a model in the app it belongs to.");
        foreach (var group in found.Groups)
        {
            var title = $"{group.Copies.Count} copies of one {Size(group.Bytes)} file";
            var names = string.Join("\n",report.Models.Where(m=>group.ModelIds.Contains(m.Id)).Select(m=>$"{m.App}: {ModelGuide.Clean(m.Name)}"));
            CopyRows.Children.Add(Card(Row(Icon("\uE8C8"),title,names),$"{title}. {names}"));
        }
        if (found.Unreadable>0) Line($"{found.Unreadable:N0} {(found.Unreadable==1 ? "file" : "files")} could not be compared.");
    }
}
