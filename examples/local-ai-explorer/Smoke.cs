using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class Shell
{
    async void Smoke(object sender, RoutedEventArgs args)
    {
        Nav.Loaded -= Smoke;
        copyText=_=>throw new InvalidOperationException("No system clipboard in smoke tests");
        bool local = Environment.GetCommandLineArgs().Contains("--local");
        string stage = "home";
        string fixture = Path.Combine(AppContext.BaseDirectory,$"log-{Guid.NewGuid():N}.txt");
        void Check(bool ok) { if (!ok) throw new InvalidOperationException(); }
        bool HasFocus(object target) => Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(Nav.XamlRoot)==target;
        async Task Click(Microsoft.UI.Xaml.Controls.Button button)
        {
            var peer = new Microsoft.UI.Xaml.Automation.Peers.ButtonAutomationPeer(button);
            ((Microsoft.UI.Xaml.Automation.Provider.IInvokeProvider)peer).Invoke();
            await Task.Yield();
        }
        try
        {
            Check(history.Count==0 && !Manual.IsOn);
            string? Option(string name) => Environment.GetCommandLineArgs().SkipWhile(a=>a!=name).ElementAtOrDefault(1);
            async Task RealFoundry()
            {
                if (Option("--foundry-model") is { } model)
                    await CheckRealFoundry(s=>stage=s,Option("--foundry-cache") ?? Foundry.DefaultFolder,model);
            }
            if (Layout.Packaged)
            {
                await Capture(stage);
                await CheckPackaged(s=>stage=s);
                await CheckPages(s=>stage=s);
                await RealFoundry();
                Environment.ExitCode=0;
                return;
            }
            Check(AutomationProperties.GetHeadingLevel(Heading)==AutomationHeadingLevel.Level1);
            await Capture(stage);
            stage="empty guide destination";
            Export(GuidePath,Guide.Text,Status);
            Check(Status.Text.StartsWith("Could not save"));
            stage="relative report destination";
            ReportPath.Text="relative.md";
            Status.Text="";
            Export(ReportPath,"Synthetic attempt",Status);
            Check(Status.Text.StartsWith("Could not save"));
            ReportPath.Text="";
            stage="failed worker scratch cleanup";
            string? name=null;
            bool failed=false;
            try { await Semantic.Run("scratch-probe.ps1","{}",TimeSpan.FromSeconds(12),default,s=>name=s); }
            catch (InvalidDataException) { failed=true; }
            Check(failed && name!=null && name.StartsWith("run-") && Guid.TryParseExact(name[4..],"D",out _));
            var probe=Path.GetFullPath("../../../.local/"+name,AppContext.BaseDirectory);
            Check(!Directory.Exists(probe));
            stage="successful worker scratch cleanup";
            var scratch=await WorkerScratch.WithDirectory(path=>{
                Directory.CreateDirectory(path);
                File.WriteAllText(Path.Combine(path,"probe.txt"),"synthetic");
                return Task.FromResult(path);
            });
            Check(!Directory.Exists(scratch));
            // Missing optional models are skipped and reported. A damaged or unreadable set still fails.
            var present = new HashSet<string>();
            if (local)
            {
                stage="which models are here";
                await CheckModels();
                Check(readiness.Count==5 && readiness.Values.All(v=>v is "Files verified" or "Missing files"));
                present = [.. readiness.Where(r=>r.Value=="Files verified").Select(r=>r.Key)];
                File.WriteAllLines(Path.Combine(AppContext.BaseDirectory,"models-run.txt"),readiness.Select(r=>$"{r.Key}={(present.Contains(r.Key) ? "ran" : "missing")}"));
            }
            await CheckStaleDrafts();
            stage = "file";
            Go(2);
            await CheckKnowledgeBounds("first entry",true);
            Draft.Text = "Pending draft";
            await ImportFile();
            Check(sources.Count==0 && Status.Text.StartsWith("Enter a local"));
            SourcePath.Text = "not-a-file";
            await ImportFile();
            Check(sources.Count==0 && Status.Text.StartsWith("Could not") && SourcePath.Text=="not-a-file" && Draft.Text=="Pending draft");
            File.WriteAllText(fixture,Log);
            SourcePath.Text = fixture;
            await ImportFile();
            Check(Draft.Text=="Pending draft" && SourcePath.Text=="" && sources.Count==1);
            Query.Text="departure";
            await Search(false);
            Check(Citations.Text.Contains("line 2") && Citations.Text.Contains("08:30"));
            stage="collection clear, keep, leave and confirm";
            SourcePath.Text="pending.txt";
            await Click(Delete);
            Check(HasFocus(KeepCollection) && sources.Count==1);
            await Click(KeepCollection);
            Check(HasFocus(Delete) && Draft.Text=="Pending draft" && SourcePath.Text=="pending.txt");
            await Click(Delete);
            Go(0); Go(2);
            Check(CollectionClearPrompt.Visibility==Visibility.Collapsed && Query.Text=="departure" && Citations.Text.Contains("08:30"));
            await Click(Delete);
            await Click(ConfirmCollection);
            Check(HasFocus(Draft) && Draft.Text=="" && SourcePath.Text=="" && Query.Text=="" && sources.Count==0 && Citations.Text=="" && File.ReadAllText(fixture)==Log);
            stage="keyword across passage split";
            var row = new string('x',217) + "FerryDock" + new string('y',260);
            File.WriteAllText(fixture,"Header\r\n" + row + "\r\nNext");
            SourcePath.Text=fixture;
            await ImportFile();
            Query.Text="ferrydock";
            await Search(false);
            var quote = Citations.Text.Split('\n').Last();
            Check(Citations.Text.Contains("line 2") && quote.Contains("FerryDock") && quote.Length<=220 && row.Contains(quote));
            var ranked = LineSearch.Find(new Source("Log.txt","dock\n"+row+" noon\nFerry\nDock"),"dock noon DOCK");
            Check(ranked.Length==3 && ranked[0].Line==2 && ranked[0].Text.Contains("Dock"));
            Check(ranked[0].Source.Text.Substring(ranked[0].Offset,ranked[0].Text.Length)==ranked[0].Text);
            Check(LineSearch.Find(new Source("Log.txt","Ferry\nDock"),"FerryDock").Length==0);
            RemoveSource();
            Draft.Text="Rain at noon.";
            SourcePath.Text="pending.txt";
            UseText(); Query.Text="snow";
            Check(SourcePath.Text=="pending.txt" && sources.Single().Text=="Rain at noon.");
            SourcePath.Text="";
            await Search(false);
            Check(Citations.Text.StartsWith("No match"));
            stage="sample preserves unsaved draft";
            Draft.Text="Unsubmitted synthetic note";
            LoadSample();
            Check(Draft.Text=="Unsubmitted synthetic note" && sources.Count==2 && sources[1].Text==Log);
            Draft.Text="";
            Query.Text="rain departure";
            await Search(false);
            Check(Citations.Text.Contains("[1] Pasted text") && Citations.Text.Contains("[2] Field log.txt"));
            Query.Text="departure";
            bool rank = present.Contains("MiniLM");
            stage = rank ? "MiniLM" : "keywords";
            if (rank)
            {
                Query.Text="When is the ferry departure?";
                var first=Search(true);
                await Task.Delay(350);
                Check(active!=null && Cancel.Visibility==Visibility.Visible);
                Stop();
                await first;
                Check(outcomes["MiniLM"]=="Cancelled" && Citations.Text=="");
            }
            await Search(rank);
            if (rank) Check(Citations.Text.Split("Keywords")[0].Contains("08:30") && history[0].Detail.Contains("Keywords"));
            Check(Citations.Text.Contains("08:30"));
            await Capture("knowledge");
            await CheckKnowledgeBounds("populated",true);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            await Capture("knowledge-narrow");
            await CheckKnowledgeBounds("resize narrow",false);
            await Click(Delete);
            Scroll.ChangeView(null,Scroll.ScrollableHeight,null,true);
            await Capture("knowledge-confirm");
            await CheckKnowledgeBounds("confirm narrow",false);
            await Click(KeepCollection);
            foreach (var (index,page) in new[] { (0,"home"),(3,"vision"),(4,"models"),(6,"settings") })
            {
                Go(index);
                await Capture(page+"-narrow");
            }
            await Click(ClearAll);
            Check(HasFocus(KeepSession));
            await Capture("session-confirm-narrow");
            Go(2);
            Check(SessionClearPrompt.Visibility==Visibility.Collapsed);
            await CheckKnowledgeBounds("reenter narrow",false);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
            await CheckKnowledgeBounds("resize wide",true);
            Go(0);
            await Task.Delay(400);
            Go(2);
            await CheckKnowledgeBounds("reenter wide",true);
            Check(Citations.Text.Contains("line 2") && Citations.Text.Contains("08:30"));
            stage="cancel late response";
            bool stale=false;
            var late = new TaskCompletionSource<Action>();
            var pending = Run("Test delay",false,_=>late.Task);
            Check(Cancel.Visibility==Visibility.Visible && !Scroll.IsEnabled);
            Stop(); late.SetResult(()=>stale=true);
            await pending;
            Check(!stale && history[0].Outcome=="Cancelled" && Scroll.IsEnabled);
            Go(1);
            stage="extract";
            Prompt.Text="Meet at the dock. Bring a map.";
            await Respond(false);
            Check(Transcript.Text.EndsWith("Meet at the dock."));
            if (present.Contains("Qwen"))
            {
                stage="Qwen";
                Prompt.Text="Write only the word MAPLE. No punctuation.";
                int frames=0;
                var property=Microsoft.UI.Xaml.Controls.TextBlock.TextProperty;
                var observer=PartialReply.RegisterPropertyChangedCallback(property,(_,_)=>{
                    if (PartialReply.Text.Length>0 && active!=null) frames++;
                });
                await Respond(true);
                PartialReply.UnregisterPropertyChangedCallback(property,observer);
                Check(Transcript.Text.Contains("Qwen    MAPLE") && history[0].Detail.Contains("tokens") && PartialReply.Text=="");
                stage="Qwen streaming";
                Check(frames>=2);
                stage="bounded follow-up";
                UseContext.IsChecked=true;
                Prompt.Text="Repeat the previous word only.";
                Check(WithContext(Prompt.Text,out var count).Contains("Assistant: MAPLE") && count==1);
                await Respond(true);
                Check(turns.Count==2 && history[0].Detail.Contains("Prior turns: 1") && history[0].Detail.Contains("First sentence"));
                Check(turns[0].Contains("Assistant: MAPLE"));
                Check(WithContext(new string('x',360),out count).Length==360 && count==0);
            }
            await Capture("chat");
            stage="chat clear, keep, leave and confirm";
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            Prompt.Text="Synthetic draft";
            var savedChat=Transcript.Text;
            await Click(ClearChat);
            Check(HasFocus(KeepChat) && Prompt.Text=="Synthetic draft" && Transcript.Text==savedChat);
            await Capture("chat-narrow");
            await Click(KeepChat);
            Check(HasFocus(ClearChat));
            await Click(ClearChat);
            Go(2); Go(1);
            Check(ChatClearPrompt.Visibility==Visibility.Collapsed && Prompt.Text=="Synthetic draft" && Transcript.Text==savedChat);
            await Click(ClearChat);
            await Click(ConfirmChat);
            Check(HasFocus(Prompt) && chat.Count==0 && turns.Count==0 && Prompt.Text=="" && sources.Count==2);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
            stage="playground";
            Go(8);
            var prior=history.Count;
            Example.SelectedIndex=2; LoadExample();
            Check(LabPrompt.Text.Contains("08:30"));
            LabPrompt.Text=""; await RunLab();
            Check(Status.Text.StartsWith("Enter") && history.Count==prior);
            Example.SelectedIndex=0; LoadExample();
            Threads.SelectedIndex=1; TokenLimit.SelectedIndex=0;
            await Task.Delay(100);
            Check(history.Count==prior && MediumReply.Text=="Not run");
            if (present.Contains(Small) && !present.Contains("Qwen"))
            {
                TargetModel.SelectedIndex=2;
                await RunLab();
                Check(SmallReply.Text=="Maple" && history.Count==prior+1);
                TargetModel.SelectedIndex=0;
            }
            if (present.Contains(Small) && present.Contains("Qwen"))
            {
                await RunLab();
                // Preserve the known case miss from cached-qwen rather than normalizing the response.
                Check(MediumReply.Text=="MAPLE" && SmallReply.Text=="Maple" && history.Count==prior+2);
                Check(MediumStats.Text.StartsWith("Exact match") && SmallStats.Text.StartsWith("Not an exact match"));
                Check(MediumStats.Text.Contains("first token") && SmallStats.Text.Contains("characters") && history[0].Detail.Contains("cap 16 · 2 CPU threads"));
            }
            await Capture("playground");
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            await Task.Delay(300);
            Scroll.ChangeView(null,Scroll.ScrollableHeight,null,true);
            await Capture("playground-narrow");
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
            TargetModel.SelectedIndex=2;
            Check(MediumReply.Text=="Not run" && SmallStats.Text=="");
            Go(3);
            stage="pixels";
            var clock=Pixels.Text;
            Check(AutomationProperties.GetName(Preview).Contains("3:00"));
            Choice.SelectedIndex=1;
            Check(Pixels.Text!=clock && AutomationProperties.GetName(Preview).Contains("STOP sign"));
            if (present.Contains("MobileNet"))
            {
                stage="MobileNet";
                Choice.SelectedIndex=0;
                await Analyze(false);
                Check(VisionResult.Text.Contains("softmax="));
                await Capture("classification");
            }
            if (present.Contains(CaptionModel))
            {
                stage="ViT-GPT-2";
                Choice.SelectedIndex=1;
                await Analyze(true);
                Check(VisionResult.Text.Contains("stop sign",StringComparison.OrdinalIgnoreCase));
            }
            await Capture("vision");
            stage="history";
            Go(4);
            Check(readiness.Count==0);
            if (local)
            {
                stage="file readiness";
                await CheckModels();
            }
            await Capture("models");
            if (local)
            {
                stage=$"file readiness ({readiness.Count} statuses, {sizes.Count} sizes)";
                Check(readiness.Count==5 && sizes.Count==present.Count && present.All(sizes.ContainsKey));
            }
            stage="catalog filter";
            Filter.SelectedIndex=1;
            Check(Models.Children.Count==2);
            StorageModel.SelectedIndex=0;
            PreviewStorage(false); Check(PlanText.Text.Contains("Acquisition preview"));
            StorageModel.SelectedIndex=1;
            Check(PlanText.Text=="");
            PreviewStorage(true); Check(PlanText.Text.Contains("Cleanup preview") && PlanText.Text.Contains("Small"));
            await Capture("storage");
            stage="performance";
            Go(5); await Capture("performance");
            Check(outcomes.Count==present.Count && outcomes.Values.All(o=>o=="Completed") && Report().Contains("Cancelled"));
            stage="starter previews and exports";
            Go(7);
            Check(Guide.Text.Contains("IProvider") && Guide.Text.Contains("Smoke.cs") && Guide.Text.Contains("cites Notice 1"));
            stage="WinUI rebuild before post-edit smoke";
            var rebuild=Guide.Text.IndexOf("\"$app/build.ps1\" -Feed $feed",StringComparison.Ordinal);
            Check(rebuild>=0 && Guide.Text.IndexOf("\"$app/test.ps1\"",rebuild,StringComparison.Ordinal)>rebuild);
            int writes=0;
            string copied="";
            copyText=text=>{
                if (++writes is 1 or 4) throw new UnauthorizedAccessException();
                if (writes is 2 or 5) return false;
                copied=text;
                return true;
            };
            GenerateGuide();
            await Capture("developer");
            CheckDeveloperBounds(1100);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            await Capture("developer-narrow");
            CheckDeveloperBounds(480);
            stage="explicit preview command denied and retried";
            Check(writes==0 && NextSteps.Text.Contains("11.0.101") && CopyCommand.Focus(FocusState.Keyboard));
            await Click(CopyCommand);
            Check(Status.Text.StartsWith("Could not copy the command") && HasFocus(CopyCommand) && SaveGuide.IsEnabled);
            await Capture("command-denied");
            await Click(CopyCommand);
            Check(Status.Text.StartsWith("Could not copy") && copied=="" && HasFocus(CopyCommand));
            await Click(CopyCommand);
            Check(Status.Text.StartsWith("Preview command copied") && copied=="./lait new knowledge --framework winui" && copied==PreviewCommand.Text && writes==3);
            Check(Guide.Text.Contains("./lait validate --project $app") && Guide.Text.Contains("./lait build --project $app --feed"));
            stage="explicit guide copy denied and retried";
            Check(CopyGuide.IsEnabled && CopyGuide.Focus(FocusState.Keyboard));
            await Click(CopyGuide);
            Check(Status.Text.StartsWith("Could not copy") && SaveGuide.IsEnabled && HasFocus(CopyGuide));
            await Capture("copy-denied");
            await Click(CopyGuide);
            Check(Status.Text.StartsWith("Could not copy") && copied==PreviewCommand.Text);
            await Click(CopyGuide);
            Check(Status.Text.StartsWith("Guide copied") && copied==Guide.Text && writes==6);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
            Framework.SelectedIndex=2;
            CopyPreview();
            CopyPreview(commandOnly:true);
            Check(!CopyGuide.IsEnabled && !SaveGuide.IsEnabled && Guide.Text=="" && writes==6);
            Check(!CopyCommand.IsEnabled && PreviewCommand.Text=="" && NextSteps.Text=="" && Status.Text.StartsWith("Selection changed"));
            Capability.SelectedIndex=1;
            RuntimeChoice.SelectedIndex=1;
            Check(writes==6 && NextSteps.Text.Contains("Node 22+") && CopyCommand.IsEnabled);
            await Click(CopyCommand);
            Check(writes==7 && copied=="./lait new chat --framework electron" && copied==PreviewCommand.Text);
            Check(Guide.Text.Contains("test.cjs") && Guide.Text.Contains("LAIT_MODEL"));
            stage="Ollama shell initializes project path";
            var sections=Guide.Text.Split("In a fresh shell:");
            Check(sections.Length==2);
            var fresh=sections[1];
            var project=fresh.IndexOf("$app = Read-Host",StringComparison.Ordinal);
            Check(project>=0 && fresh.IndexOf("\"$app/run.ps1\" -RunLocal",StringComparison.Ordinal)>project);
            Framework.SelectedIndex=1;
            Check(Guide.Text.Contains("Program.cs") && Guide.Text.Contains("new chat --framework dotnet"));
            Check(NextSteps.Text.Contains("SDK 9 or later") && Status.Text.StartsWith("Selection changed"));
            await Click(CopyCommand);
            Check(writes==8 && copied=="./lait new chat --framework dotnet");
            RuntimeChoice.SelectedIndex=2;
            Check(!SaveGuide.IsEnabled && Guide.Text=="" && !CopyCommand.IsEnabled && PreviewCommand.Text=="");
            RuntimeChoice.SelectedIndex=0;
            Capability.SelectedIndex=2;
            await Click(CopyCommand);
            Check(writes==9 && copied=="./lait new search --framework dotnet");
            stage="rules-only search starters";
            foreach (int framework in new[]{0,2,1})
            {
                Framework.SelectedIndex=framework;
                Check(Guide.Text.Contains("PowerShell 7.4+") && Guide.Text.Contains("deterministic") && !Guide.Text.Contains("-RunLocal"));
                foreach (int runtime in new[]{1,2})
                {
                    RuntimeChoice.SelectedIndex=runtime;
                    CopyPreview(); CopyPreview(commandOnly:true);
                    Check(RouteStatus.Text.Contains("Built-in rules") && Guide.Text=="" && PreviewCommand.Text=="" && writes==9);
                    Check(!CopyCommand.IsEnabled && !CopyGuide.IsEnabled && !SaveGuide.IsEnabled);
                }
                RuntimeChoice.SelectedIndex=0;
            }
            for (int index=3; index<=5; index++)
            {
                Framework.SelectedIndex=index;
                CopyPreview(commandOnly:true);
                Check(!CopyCommand.IsEnabled && PreviewCommand.Text=="" && writes==9 && NextSteps.Text.Contains(new[]{"Python 3.13","Node 26","MSVC"}[index-3]));
                Check(Guide.Text.Contains("[A] Ferry at noon") && Guide.Text.Contains("No match") && SaveGuide.IsEnabled);
                RuntimeChoice.SelectedIndex=1;
                Check(!SaveGuide.IsEnabled && Guide.Text=="");
                RuntimeChoice.SelectedIndex=0;
            }
            await Capture("snippet");
            var export=Path.ChangeExtension(fixture,".md");
            GuidePath.Text=ReportPath.Text=export;
            try
            {
                Export(GuidePath,Guide.Text,Status);
                Check(File.ReadAllText(export)==Guide.Text);
                Export(ReportPath,Report(),Status);
                Check(Status.Text.StartsWith("Could not") && File.ReadAllText(export)==Guide.Text);
                ReportPath.Text=export+".md";
                Export(ReportPath,Report(),Status);
                var report=File.ReadAllText(ReportPath.Text);
                Check(report.Contains("Cancelled") && !report.Contains("MAPLE") && !report.Contains("dock") && !report.Contains(fixture));
            }
            finally { File.Delete(export); File.Delete(export+".md"); }
            stage="privacy";
            Go(6);
            Manual.IsOn=true;
            Check(!Compare.IsEnabled);
            Check(!VerifyFiles.IsEnabled && !Send.IsEnabled && !Rank.IsEnabled && !Describe.IsEnabled && !Classify.IsEnabled && Find.IsEnabled);
            int before=history.Count;
            await Run("Blocked test",true,_=>throw new InvalidOperationException());
            Check(history.Count==before);
            await Capture("settings");
            stage="session keep and reentry";
            var savedReport=Report();
            Check(ClearAll.Focus(FocusState.Keyboard));
            await Click(ClearAll);
            Check(HasFocus(KeepSession) && before>0 && Report()==savedReport);
            await Capture("session-confirm");
            await Click(KeepSession);
            Check(HasFocus(ClearAll) && Report()==savedReport && sources.Count==2);
            await Click(ClearAll);
            Go(0); Go(6);
            await Click(ConfirmSession);
            Check(SessionClearPrompt.Visibility==Visibility.Collapsed && Report()==savedReport && sources.Count==2);
            await Click(ClearAll);
            await Click(ConfirmSession);
            Check(HasFocus(ClearAll) && Manual.IsOn && AutomationProperties.GetName(Preview).Contains("3:00"));
            Check(LabPrompt.Text=="" && sizes.Count==0 && PlanText.Text=="");
            Check(ReportPath.Text=="" && GuidePath.Text=="" && !SaveReport.IsEnabled);
            Check(history.Count==0 && readiness.Count==0 && chat.Count==0 && turns.Count==0 && sources.Count==0 && Prompt.Text=="" && VisionResult.Text=="");
            await CheckPerformance();
            await CheckRecovery();
            await CheckPages(s=>stage=s);
            await RealFoundry();
            if (Option("--picture") is { } picture) await CheckRealPicture(s=>stage=s,picture);
            stage="residual scratch warning";
            await CheckLockedScratch();
            Environment.ExitCode=0;
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"failure.txt"),$"{stage}: {ex.GetType().Name} {ex.Message}");
            Environment.ExitCode=1;
        }
        finally { File.Delete(fixture); Close(); }

        async Task CheckPerformance()
        {
            bool Focused(object target) => Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(Nav.XamlRoot)==target;
            stage="empty performance";
            Go(5);
            Check(!SaveReport.IsEnabled && !AttemptPicker.IsEnabled && Report()=="" && counts.Count==0);
            await Capture("performance-empty");
            stage="performance retention and exclusions";
            for (int i=0;i<17;i++) RecordAttempt("Keywords","Keywords","Completed",50,"");
            RecordAttempt("Qwen","Chat · Qwen3 · Prior turns: 0","Completed",500,"");
            RecordAttempt("Qwen","Playground · Qwen3 · cap 16 · 2 CPU threads","Completed",900,"");
            RecordAttempt("Qwen","Playground · Qwen3 · cap 32 · 2 CPU threads","Token cap reached",1000,"");
            RecordAttempt("MiniLM","MiniLM","Completed",20,"");
            RecordAttempt("MiniLM","MiniLM","Completed",10,"");
            RecordAttempt("MiniLM","MiniLM","Cancelled",700,"");
            RecordAttempt("MiniLM","MiniLM","Timed out",800,"");
            RecordAttempt("MiniLM","MiniLM","Failed",600,"");
            Check(history.Count==20 && SessionCounts.Text.Contains("25 total") && counts["Completed"]==21);
            Check(OperationFilter.Items.Count==6 && !Latency.Text.Contains("Mean"));
            stage="keyboard focus and filtered report";
            Check(Microsoft.UI.Xaml.Automation.AutomationProperties.GetName(OperationFilter).Contains("task"));
            Check(Microsoft.UI.Xaml.Automation.AutomationProperties.GetName(AttemptPicker).Contains("attempt"));
            Check(OperationFilter.Focus(FocusState.Keyboard) && Focused(OperationFilter));
            OperationFilter.SelectedIndex=2;
            Check(Latency.Text.StartsWith("No completed") && Advice.Text.Contains("shorter"));
            OperationFilter.SelectedIndex=1;
            Check(Focused(OperationFilter) && Latency.Text.StartsWith($"Mean {15d:N1} ms") && ScopeNote.Text.Contains("3 incomplete"));
            Check(!Report().Contains("Qwen") && Report().Contains("Cancelled") && visible.Length==5);
            Check((string)SaveReport.Content=="Save report (5)");
            Check(AttemptPicker.Focus(FocusState.Keyboard) && Focused(AttemptPicker));
            AttemptPicker.SelectedIndex=1;
            Check(Metrics.Text.Contains("Timed out") && Advice.Text.Contains("shorter"));
            AttemptPicker.SelectedIndex=0;
            Check(Focused(AttemptPicker) && Advice.Text.Contains("Explorer tools"));
            await Capture("performance-detail");
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            await Capture("performance-narrow");
            stage="filtered save and confirmation";
            string snapshot=Report();
            Check(snapshot.StartsWith("#25 ") && snapshot.Contains("#21 ") && !snapshot.Contains("25 total"));
            Scroll.ChangeView(null,Scroll.ScrollableHeight,null,true);
            await Capture("performance-save");
            await Click(ClearRuns);
            Check(Focused(KeepRuns) && Report()==snapshot && counts.Values.Sum()==25);
            await Task.Delay(150);
            Scroll.ChangeView(null,Scroll.ScrollableHeight,null,true);
            await Capture("performance-confirm");
            await Click(KeepRuns);
            await Click(ConfirmClear);
            Check(Report()==snapshot && ClearRuns.Visibility==Visibility.Visible);
            stage="model failure touch route in manual mode";
            Check(ReviewFiles.Visibility==Visibility.Visible && ReviewFiles.Focus(FocusState.Keyboard));
            OpenModelsReview();
            Check(Focused(StorageModel) && StorageModel.SelectedIndex==2 && !VerifyFiles.IsEnabled && Status.Text.Contains("Manual tools"));
            Go(5);
            stage="manual recovery from performance";
            Check(ManualRoute.Focus(FocusState.Keyboard) && Focused(ManualRoute));
            OpenManualRoute();
            Check(Focused(Sample) && Manual.IsOn && active==null && !Rank.IsEnabled && history.Count==20);
            Go(5);
            await Click(ClearRuns);
            await Click(ConfirmClear);
            Check(!SaveReport.IsEnabled && Metrics.Text=="" && Report()=="" && counts.Count==0 && Focused(ManualRoute));
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
        }

        async Task CheckRecovery()
        {
            bool Focused(object target) => Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(Nav.XamlRoot)==target;
            stage="manual mode fallback";
            Go(4);
            StorageModel.SelectedIndex=2;
            Check(Recovery.Text.StartsWith("Manual tools") && Fallback.IsEnabled);
            OpenFallback();
            Check(Focused(Sample) && sources.Count==0 && history.Count==0);
            Go(6);
            Manual.IsOn=false;
            Go(4);
            stage="reject invalid inventory";
            const string inventory="""{"Qwen":"Files verified|1048576","Qwen2.5":"Cannot verify","MiniLM":"Hash mismatch","MobileNet":"Missing files","Caption":"Not local"}""";
            await Run(Inventory,true,_=>Task.FromResult(InventoryResult(inventory.Replace("1048576","-1"))));
            Check(Status.Text.StartsWith("File check failed") && sizes.Count==0 && readiness.Count==0);
            stage="file check performance route";
            Go(5);
            Check(ManualRoute.Visibility==Visibility.Collapsed && ReviewFiles.Visibility==Visibility.Visible && Advice.Text.Contains("PowerShell"));
            await Capture("performance-inventory");
            OpenModelsReview();
            Check(Focused(VerifyFiles) && active==null && history.Count==1 && Status.Text.Contains("No check started"));
            OpenRoute(8,Small);
            Check(Focused(Prompt) && Status.Text.Contains("File check incomplete"));
            Go(4);
            Check(CheckedAt.Text.StartsWith("File check failed"));
            stage="synthetic inventory retry";
            await Run(Inventory,true,_=>Task.FromResult(InventoryResult(inventory)));
            Check(CheckedAt.Text.Contains("1 of 5") && sizes["Qwen"]==1048576);
            Go(5);
            Check(ManualRoute.Visibility==Visibility.Collapsed && Advice.Text.Contains("individual"));
            OpenModelsReview();
            Check(Focused(VerifyFiles) && history.Count==2 && active==null);
            OpenRoute(1,"Qwen");
            Check(Focused(Send) && Status.Text.Contains("Files verified"));
            Go(4);
            stage="failed file check must not focus a model action";
            OpenRoute(2,"MiniLM");
            Check(Focused(Sample) && !Focused(Rank));
            Go(4);
            await Run("MiniLM",true,_=>throw new InvalidDataException());
            Check(ReadinessSummary.Text.Contains("Hash mismatch") && ReadinessSummary.Text.Contains("Failed") && Recovery.Text.Contains("Do not use"));
            Check(Recovery.FontWeight.Equals(ReadinessSummary.FontWeight));
            await Capture("recovery");
            AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
            await Capture("recovery-narrow");
            Check(NextActions.Orientation==Microsoft.UI.Xaml.Controls.Orientation.Vertical);
            AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
            stage="keyword recovery preserves input";
            Draft.Text="Pending note";
            OpenFallback();
            Check(Focused(Draft) && Draft.Text=="Pending note" && sources.Count==0);
            LoadSample();
            Go(4);
            OpenFallback();
            Check(Focused(Find) && Query.Text=="departure" && Citations.Text=="");
            await Search(false);
            Check(Citations.Text.Contains("08:30"));
            var attempts=history.Count;
            Prompt.Text="Ferry. Dock.";
            LabPrompt.Text="Separate draft";
            var oldTarget=TargetModel.SelectedIndex;
            stage="negative catalog routes preserve drafts and target";
            foreach (var entry in Catalog.Skip(1))
            {
                Go(4);
                OpenRoute(entry.Page,entry.Key);
                Check(Focused(entry.Category==1 ? Extract : entry.Category==2 ? Find : Choice));
                Check(Status.Text.Contains(readiness[entry.Key]) && Status.Text.Contains("Alt+M"));
                Check(TargetModel.SelectedIndex==oldTarget && history.Count==attempts && active==null);
            }
            Framework.SelectedIndex=3;
            RuntimeChoice.SelectedIndex=2;
            foreach (var (index,goal) in new[]{(0,"chat"),(1,"chat"),(2,"search"),(3,"vision"),(4,"vision")})
            {
                stage=$"fallback and guide {index}";
                Go(4);
                StorageModel.SelectedIndex=index;
                Check(ReadinessSummary.Text.Contains(readiness[Catalog[index].Key]));
                OpenFallback();
                Check(Focused(goal=="chat" ? Extract : goal=="search" ? Find : Choice));
                Check(Prompt.Text=="Ferry. Dock." && LabPrompt.Text=="Separate draft" && Draft.Text=="Pending note");
                Go(4);
                OpenRulesGuide();
                Check(Focused(Guide) && Guide.Text.StartsWith($"# winui / {goal} / Built-in rules"));
                Check(Status.Text.Contains($"WinUI {goal}") && Status.Text.Contains("Nothing saved") && Status.Text.Contains("Alt+M"));
                Check(history.Count==attempts && active==null && chat.Count==0 && sources.Count==1);
            }
            stage="run recovery guidance";
            Go(4);
            await Run("Qwen",true,_=>throw new OutputLimit());
            Check(Recovery.Text.Contains("shorter answer") && ReadinessSummary.Text.Contains("Token cap reached"));
            outcomes["Qwen"]="Cleanup incomplete";
            Refresh();
            Check(Recovery.Text.Contains("Close Explorer"));
            ClearSession();
            Check(ReadinessSummary.Text.Contains("Unchecked") && CheckedAt.Text=="" && outcomes.Count==0);
        }

        async Task CheckLockedScratch()
        {
            string? file=null;
            FileStream? held=null;
            try
            {
                Check(CleanupWarning.Visibility==Visibility.Collapsed);
                bool delivered=false;
                await Run("Cleanup test",false,async _=>{
                    await WorkerScratch.WithDirectory(path=>{
                        Directory.CreateDirectory(path);
                        file=Path.Combine(path,"locked.txt");
                        held=new FileStream(file,FileMode.CreateNew,FileAccess.Write,FileShare.None);
                        ClearSession();
                        return Task.FromResult("synthetic");
                    });
                    return ()=>delivered=true;
                });
                Check(!delivered && file!=null && File.Exists(file));
                Go(0);
                Check(CleanupWarning.Visibility==Visibility.Visible && !CleanupWarning.Text.Contains(file!));
                Check(history.Count==0 && Scroll.IsEnabled);
            }
            finally
            {
                if (held!=null)
                {
                    held.Dispose();
                    File.Delete(file!);
                    Directory.Delete(Path.GetDirectoryName(file!)!);
                }
            }
        }

        void CheckDeveloperBounds(int width)
        {
            double X(FrameworkElement element) => element.TransformToVisual(Nav).TransformPoint(new()).X;
            var left=X(Scroll);
            var right=left+Scroll.ViewportWidth;
            stage=$"Developer {width}: scale={Nav.XamlRoot.RasterizationScale} viewport={left}..{right}";
            Check(AppWindow.Size.Width==width && Scroll.HorizontalOffset==0 && CommandPanel.Visibility==Visibility.Visible);
            foreach (var field in new FrameworkElement[] {Framework,Capability,RuntimeChoice,RouteStatus,NextSteps,PreviewCommand,CopyCommand,Guide,CopyGuide,GuidePath,SaveGuide})
            {
                var x=X(field);
                stage+=$" {field.Name}={x}..{x+field.ActualWidth}";
                Check(field.ActualWidth>0 && x>=left && x+field.ActualWidth<=right);
            }
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,$"developer-{width}.txt"),stage);
        }

        async Task CheckKnowledgeBounds(string step,bool wide)
        {
            await Task.Delay(400);
            double X(FrameworkElement element) => element.TransformToVisual(Nav).TransformPoint(new()).X;
            var left=X(Scroll);
            var right=left+Scroll.ViewportWidth;
            stage=$"Knowledge {step}: scale={Nav.XamlRoot.RasterizationScale} viewport={left}..{right}";
            Check(AppWindow.Size.Width==(wide ? 1100 : 480) && Scroll.HorizontalOffset==0);
            foreach (var field in new[] { Draft,SourcePath,Query })
            {
                var x=X(field);
                stage+=$" {field.Name}={x}..{x+field.ActualWidth}";
                Check(field.ActualWidth>0 && x>=left && x+field.ActualWidth<=right);
            }
        }

        async Task CheckStaleDrafts()
        {
            Go(1);
            stage="navigate during draft";
            bool stale=false;
            var delayed = new TaskCompletionSource<Action>();
            var work = Run("Draft test",false,_=>delayed.Task);
            var old = active!.Token;
            ShowPreview(old,"Provisional");
            Check(PartialReply.Text.Contains("Provisional"));
            Go(0);
            Check(old.IsCancellationRequested && PartialReply.Text=="");
            delayed.SetResult(()=>stale=true);
            await work;
            Go(1);
            stage="cancel then clear draft in settings";
            Prompt.Text="Private synthetic draft";
            delayed = new TaskCompletionSource<Action>();
            work = Run("Clear test",false,_=>delayed.Task);
            ShowPreview(old,"Obsolete");
            Check(PartialReply.Text=="");
            var current=active!.Token;
            ShowPreview(current,"New draft");
            Check(HasFocus(Cancel));
            await Click(Cancel);
            Check(current.IsCancellationRequested && PartialReply.Text=="" && !Scroll.IsEnabled);
            ShowPreview(current,"Late draft");
            delayed.SetResult(()=>stale=true);
            await work;
            Check(Status.Text.Contains("Alt+S") && history[0].Outcome=="Cancelled" && Prompt.Text=="Private synthetic draft");
            Go(6);
            await Click(ClearAll);
            Check(HasFocus(KeepSession) && Prompt.Text=="Private synthetic draft");
            await Click(ConfirmSession);
            Check(!stale && history.Count==0 && PartialReply.Text=="" && Prompt.Text=="" && chat.Count==0);
        }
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
