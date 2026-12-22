using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

public partial class Explorer
{
    static string CapturePath => Path.Combine(AppContext.BaseDirectory, "smoke.png");
    static string AnswerCapturePath => Path.Combine(AppContext.BaseDirectory, "answer-smoke.png");

    async Task Capture(string path)
    {
        await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
        var panel = (FrameworkElement)Content;
        panel.UpdateLayout();
        var image = new RenderTargetBitmap((int)panel.ActualWidth, (int)panel.ActualHeight, 96, 96, PixelFormats.Pbgra32);
        image.Render(panel);
        var pixels = new int[image.PixelWidth * image.PixelHeight];
        image.CopyPixels(pixels, image.PixelWidth * 4, 0);
        if (pixels.Distinct().Take(50).Count() < 50)
        {
            Console.Error.WriteLine("WARNING: blank WPF capture; visual verification pending.");
            return;
        }
        var png = new PngBitmapEncoder();
        png.Frames.Add(BitmapFrame.Create(image));
        using var stream = new MemoryStream();
        png.Save(stream);
        File.WriteAllBytes(path, stream.ToArray());
        Console.WriteLine("PASS nonblank minimum-size render: " + Path.GetFileName(path));
    }

    static async Task CheckWorkerLifetime(string file, bool closeWindow)
    {
        var ready = new TaskCompletionSource<(Process Parent, Process Child)>(TaskCreationOptions.RunContinuationsAsynchronously);
        var test = new Explorer();
        test.Show();
        try
        {
            test.ImportFiles(file);
            test.Model.IsChecked = true;
            test.Query.Text = "charging";
            test.rank = async (passages, _, token) =>
            {
                try
                {
                    await Semantic.Run("delayed-worker.ps1", closeWindow ? "hold" : "exit",
                        TimeSpan.FromSeconds(closeWindow ? 20 : 4), token,
                        (pid, child) => ready.SetResult((Process.GetProcessById(pid), Process.GetProcessById(child))));
                }
                catch (Exception) when (token.IsCancellationRequested)
                {
                    // Simulate a ranker returning late success despite cancellation.
                }
                return passages;
            };
            var started = Stopwatch.StartNew();
            var pending = test.Search();
            var (parent, child) = await ready.Task.WaitAsync(TimeSpan.FromSeconds(6));
            using (parent)
            using (child)
            {
                if (child.HasExited || pending.IsCompleted) throw new InvalidOperationException("Worker did not delay");
                if (closeWindow)
                {
                    var status = test.Status.Text;
                    started.Restart();
                    test.Close();
                    // Intentionally withhold dispatcher turns: shutdown must not need a UI continuation.
                    if (!parent.WaitForExit(1500) || !child.WaitForExit(1500) || started.ElapsedMilliseconds > 3000)
                        throw new InvalidOperationException("Worker tree survived close");
                    await pending.WaitAsync(TimeSpan.FromSeconds(2));
                    if (test.Results.Items.Count != 0 || test.Status.Text != status)
                        throw new InvalidOperationException("Late results after close");
                    Console.WriteLine("PASS close cancels delayed worker tree without UI continuation or late results");
                }
                else
                {
                    await parent.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(2));
                    if (child.HasExited || pending.IsCompleted) throw new InvalidOperationException("Missing pipe holder");
                    await pending.WaitAsync(TimeSpan.FromSeconds(6));
                    if (started.ElapsedMilliseconds is < 3800 or > 6500 || !child.WaitForExit(1500) ||
                        !test.Status.Text.StartsWith("Keyword fallback"))
                        throw new InvalidOperationException("Unbounded stream drain");
                    Console.WriteLine("PASS deadline covers inherited output pipes and removes surviving child");
                }
            }
        }
        finally { if (test.IsVisible) test.Close(); }
    }

    async Task Smoke(bool semantic, bool qwen)
    {
        static void Check(bool ok, string test)
        {
            if (!ok) throw new InvalidOperationException(test);
            Console.WriteLine("PASS " + test);
        }
        static void Click(Button button) => button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        string dir = Directory.CreateTempSubdirectory("explorer-test-").FullName;
        try
        {
            Width = MinWidth; Height = MinHeight;
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            Check(!Remove.IsEnabled && Hint.Text.Contains("Import"), "empty onboarding");
            string file = Path.Combine(dir, "Travel.md"), other = Path.Combine(dir, "Office.txt");
            File.WriteAllBytes(other, [0xff]);
            ImportFiles(other);
            Check(Sources.Items.Count == 0 && Status.Text.Contains("Skipped: 1"), "invalid UTF-8");
            const string charging = "Electric vehicle charging stations are in the garage.";
            File.WriteAllText(file, "Parking information.\r\n" + charging);
            File.WriteAllText(other, "The printer is jammed.");
            ImportFiles(file, other, file);
            Check(Sources.Items.Count == 2, "recovery and duplicate import");
            Query.Text = "GARAGE printer charging";
            Click(Find);
            Check(Results.Items.Count == 2 && Preview.SelectedText == charging && TitleLine.Text.EndsWith("line 2"), "ranking, citation and exact selection");
            Results.SelectedIndex = 1;
            Check(Location.Text == other && Preview.SelectedText.Contains("printer"), "inspect second source");
            Sources.SelectedIndex = 0;
            Check(Results.SelectedIndex == -1 && Location.Text == file && TitleLine.Text == "Travel.md" &&
                Preview.SelectionLength == 0 && Preview.Text.Contains(charging) && !Ask.IsEnabled, "browse clears passage but keeps new source");
            Query.Text = "absent";
            Click(Find);
            Check(Results.Items.Count == 0 && Hint.Text.Contains("No matches"), "no match recovery");
            Click(Clear);
            Click(NewBase);
            Check(Preview.Text == "" && Sources.Items.Count == 0 && Query.Text == "", "knowledge base isolation");
            Bases.SelectedIndex = 0;
            Click(NewBase);
            const string fact = "The garden workshop is in Maple Hall.";
            string notice = Path.Combine(dir, "Notice.txt");
            var real = generate;
            const string where = "Where is the workshop?", when = "When does the workshop start?";
            var failures = new System.Collections.Generic.List<string>();
            foreach (var (question, statement, expected) in new[] {
                (where, "The workshop is on Monday.", false),
                (when, "The workshop starts at Maple Hall.", false),
                (where, "The workshop is in June.", false),
                (where, "The workshop is at noon.", false),
                (where, "The workshop is in Maple Hall or Cedar Hall.", false),
                (when, "The workshop starts at 25:61.", false),
                (when, "The workshop starts at noon or midnight.", false),
                (when, "The workshop starts at noon.", true),
                (when, "The workshop starts at 09:30.", true),
                (where, "The workshop is in Room 12.", true)
            })
            {
                File.WriteAllText(notice, statement);
                ImportFiles(notice);
                Query.Text = question;
                Click(Find);
                int invoked = 0;
                generate = (_, _) => { invoked++; return Task.FromResult(System.Text.Json.JsonSerializer.Serialize(statement)); };
                await AskSelected();
                if (Preview.SelectedText != statement || invoked != (expected ? 1 : 0) ||
                    (expected ? !Answer.Text.EndsWith(statement) : Answer.Text != "" || !Status.Text.StartsWith("No answer")))
                    failures.Add(statement);
            }
            Results.SelectedIndex = -1;
            if (Answer.Text != "" || Ask.IsEnabled || TitleLine.Text != "Notice.txt" || Preview.SelectionLength != 0 ||
                !Status.Text.StartsWith("Select a passage") || Location.Text != notice || Preview.Text == "")
                failures.Add("deselection");
            if (failures.Count != 0) throw new InvalidOperationException(string.Join("; ", failures));
            Console.WriteLine("PASS 10 location/time cases and deselection");
            Results.SelectedIndex = 0;
            Check(Ask.IsEnabled && Preview.SelectedText == "The workshop is in Room 12." && TitleLine.Text.EndsWith("line 1"), "reselect restores citation and highlight");
            File.WriteAllText(notice, "Events.\r\n" + fact);
            ImportFiles(notice);
            Query.Text = "Where is the garden workshop?";
            int calls = 0;
            generate = (_, _) => { calls++; return Task.FromResult("\"Invented [1]\""); };
            Click(Find);
            Check(Ask.IsEnabled && calls == 0 && Preview.SelectedText == fact, "search never invokes Qwen");
            await AskSelected();
            Check(calls == 1 && Answer.Text == "" && Status.Text.StartsWith("No answer"), "reject forged output");
            Query.Text = "When does the garden workshop start?";
            Click(Find);
            await AskSelected();
            Check(calls == 1 && Status.Text.StartsWith("No answer"), "unsupported attribute abstains before generation");
            Query.Text = "Where is the garden workshop?";
            Click(Find);
            var ready = new TaskCompletionSource<(Process, Process)>(TaskCreationOptions.RunContinuationsAsynchronously);
            generate = (_, token) => Semantic.Run("delayed-worker.ps1", "hold", TimeSpan.FromSeconds(20), token,
                (pid, child) => ready.SetResult((Process.GetProcessById(pid), Process.GetProcessById(child))));
            var running = AskSelected();
            var (parent, descendant) = await ready.Task.WaitAsync(TimeSpan.FromSeconds(6));
            using (parent)
            using (descendant)
            {
                Click(Ask);
                await running.WaitAsync(TimeSpan.FromSeconds(2));
                Check(parent.WaitForExit(1500) && descendant.WaitForExit(1500) && Status.Text.StartsWith("Cancelled"),
                    "cancel button stops answer worker and child");
            }
            var delayed = new TaskCompletionSource<string>();
            System.Threading.CancellationToken observed = default;
            generate = (_, token) => { observed = token; return delayed.Task; };
            var pending = AskSelected();
            Click(Ask);
            Check(observed.IsCancellationRequested && Status.Text.StartsWith("Cancelled"), "cancel answer");
            var revoked = AskSelected();
            Click(Remove);
            delayed.SetResult(System.Text.Json.JsonSerializer.Serialize(fact));
            await Task.WhenAll(pending, revoked);
            Check(observed.IsCancellationRequested && !Ask.IsEnabled && Answer.Text == "" && Status.Text.StartsWith("Removed"), "revocation discards late exact output");
            ImportFiles(notice);
            Model.IsChecked = semantic;
            await Search();
            if (semantic) Check(Status.Text.StartsWith("MiniLM"), "MiniLM question retrieval");
            generate = qwen ? real : (_, _) => delayed.Task;
            await AskSelected();
            Check(Answer.Text.EndsWith("[8,45)\n" + fact) && Answer.Text.Contains("Notice.txt") && Preview.SelectedText == fact,
                (qwen ? "real Qwen" : "synthetic") + " exact quote, offset and recovery: " + Status.Text);
            if (qwen) await Capture(AnswerCapturePath);
            ImportFiles(notice);
            Check(Answer.Text == "" && !Ask.IsEnabled, "snapshot refresh clears answer");
            generate = real;
            Bases.SelectedIndex = 0;
            Model.IsChecked = true;
            if (semantic)
            {
                Query.Text = "Where can I recharge my car?";
                await Search();
                Check(Status.Text.StartsWith("MiniLM") && Preview.SelectedText == charging, "verified CPU semantic retrieval");
            }
            File.WriteAllText(other, string.Concat(Enumerable.Repeat("Printer.\n", 129)));
            ImportFiles(other);
            Query.Text = "charging";
            await Search();
            Check(Status.Text.StartsWith("Keyword fallback") && Preview.SelectedText == charging, "offline fallback");
            await Capture(CapturePath);
            Click(Remove);
            Check(File.Exists(file) && !Preview.Text.Contains(charging) && Results.Items.Count == 0, "revocation and original preservation");
            Model.IsChecked = false;
            Click(Find);
            Check(Results.Items.Count == 0, "removed passage excluded");
            Click(Remove);
            Check(!Remove.IsEnabled && Preview.Text == "" && Location.Text == "", "last removal clears preview");
            await CheckWorkerLifetime(file, true);
            await CheckWorkerLifetime(file, false);
        }
        finally { Directory.Delete(dir, true); }
    }
}
