using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.Win32;

namespace Desk;

public sealed partial class Shell
{
    sealed record PcReading(string Processor,int Threads,ulong MemoryBytes,ulong FreeMemoryBytes,int Build,long FreeDiskBytes);
    // Task, model name and time only. Text, answers and paths are never kept here.
    sealed record PastRun(string Label,string Outcome,TimeSpan Time,DateTime End);

    Func<CancellationToken,Task<Adapter[]>> listAdapters = Adapters.Ask;
    Func<PcReading> readPc = ReadPc;
    readonly List<PastRun> runs = [];

    void InitMachine()
    {
        CheckPc.Click += async (_,_) => await CheckMachine();
        ClearRuns.Click += async (_,_) => {
            if (!await Ask("Clear this list?","This removes the names and times of what you ran. It cannot be undone.","Clear") || active!=null) return;
            runs.Clear();
            ShowRuns();
            Refresh();
        };
        ResetMachine();
        ShowRuns();
    }

    void ResetMachine()
    {
        PcFacts.Children.Clear();
        PcSummary.Text = "Find out what size of model fits";
        PcState.Text = "Looks at the processor, memory, graphics card and NPU. Nothing is run on them.";
        PcCaution.Visibility = Visibility.Collapsed;
        CheckPc.Content = "Check this PC";
        CheckPc.Style = Look("AccentButtonStyle");
    }

    async Task CheckMachine()
    {
        if (active!=null) return;
        ResetMachine();
        await Run("Checking this PC.",null,async token => {
            var facts = await Task.Run(readPc,token);
            Adapter[]? adapters = null;
            // The rest is still useful if a driver ends the child process.
            try { adapters = await listAdapters(token); }
            catch (Exception) when (!token.IsCancellationRequested) { }
            return () => ShowMachine(facts,adapters);
        });
    }

    void ShowMachine(PcReading pc,Adapter[]? adapters)
    {
        const long GB = 1L<<30;
        var room = (long)(pc.FreeMemoryBytes/2);
        bool tight = pc.FreeMemoryBytes<2*GB;
        PcSummary.Text = tight ? "Very little memory is free. Close other apps before you try a model."
            : $"Rough limit for a model: {Size(room)}";
        PcState.Text = $"Half of the memory that is free now. Speed and memory use differ by model. Checked at {DateTime.Now:t}.";
        CheckPc.Content = "Check again";
        CheckPc.Style = Look("DefaultButtonStyle");
        Fact("\uE950","Processor",$"{pc.Processor}, {pc.Threads} threads","Explorer runs its own models on this. Ollama and LM Studio choose for themselves.");
        Fact("\uE964","Memory",$"{Size((long)pc.FreeMemoryBytes)} free of {Size((long)pc.MemoryBytes)}",tight ? "Models that do not fit can stop or become very slow." : "Bigger models may stop, and large ones can be slow even when they fit.");
        Fact("\uEDA2","Disk",$"{Size(pc.FreeDiskBytes)} free","Language models take from about 1 GB to more than 10 GB each.");
        Fact("\uE7F4","Graphics card (GPU)",Describe("GPU"),Meaning("GPU","Models use the processor instead. Small ones still work, just more slowly."));
        Fact("\uE99A","AI processor (NPU)",Describe("NPU"),Meaning("NPU","Features made only for Copilot+ PCs will not work here. Explorer does not need one."));
        Fact("\uE770","Windows",$"Build {pc.Build}",pc.Build>=26100 ? "New enough for Windows to supply GPU and NPU add-ons to apps that ask."
            : "Too old for Windows to supply GPU and NPU add-ons to apps. That needs build 26100 or later.");
        Arrange(Pages.ActualWidth);
        PcCaution.Visibility = Visibility.Visible;

        string Describe(string kind)
        {
            if (adapters==null) return "Could not check";
            var names = adapters.Where(a=>a.Real && a.Kind==kind).Select(a=>a.Name.Length==0 ? "Unnamed device" : a.Name).ToArray();
            return names.Length==0 ? "None found" : string.Join(", ",names);
        }
        string Meaning(string kind,string without) => adapters==null ? "The check stopped or took too long, possibly because of a driver. Models can still use the processor."
            : adapters.Any(a=>a.Real && a.Kind==kind) ? "Some apps can use it to run models faster. Explorer's own models use the processor." : without;
    }

    void Fact(string glyph,string title,string value,string meaning)
    {
        var body = new StackPanel { Spacing=4 };
        var head = new StackPanel { Orientation=Orientation.Horizontal, Spacing=10 };
        head.Children.Add(Icon(glyph));
        head.Children.Add(new TextBlock { Text=title, Style=Look("Note"), VerticalAlignment=VerticalAlignment.Center });
        body.Children.Add(head);
        body.Children.Add(new TextBlock { Text=value, Style=Look("Strong"), FontSize=16, Margin=new(0,6,0,0), IsTextSelectionEnabled=true });
        body.Children.Add(new TextBlock { Text=meaning, Style=Look("Note") });
        var card = Card(body,$"{title}. {value}. {meaning}");
        card.Padding = new(16);
        PcFacts.Children.Add(card);
    }

    static string Seconds(TimeSpan time) => $"{time.TotalSeconds.ToString(time.TotalSeconds<10 ? "N1" : "N0")} seconds";

    void Record(string label,string outcome,TimeSpan time)
    {
        runs.Insert(0,new(label,outcome,time,DateTime.Now));
        if (runs.Count>20) runs.RemoveAt(20);
        ShowRuns();
    }

    void ShowRuns()
    {
        Runs.Children.Clear();
        RunsState.Text = runs.Count==0 ? "Nothing yet. Runs of a model are listed here until you close Explorer." : "Times include loading the model. Your text and the answers are not kept here.";
        foreach (var run in runs)
        {
            var detail = $"{run.Outcome}  \u00B7  {Seconds(run.Time)}  \u00B7  {run.End:t}";
            Runs.Children.Add(Card(Row(run.Outcome switch { "Completed" => Icon("\uE73E"), "Cancelled" => Icon("\uE711","QuietIcon"), _ => Icon("\uE7BA","CautionIcon") },run.Label,detail),$"{run.Label}. {detail}"));
        }
    }

    static PcReading ReadPc()
    {
        var memory = new MemoryStatus { Length=(uint)Marshal.SizeOf<MemoryStatus>() };
        if (!GlobalMemoryStatusEx(ref memory)) throw new IOException();
        using var key = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\CentralProcessor\0");
        var name = (key?.GetValue("ProcessorNameString") as string)?.Trim();
        var home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        return new(string.IsNullOrEmpty(name) ? "Unknown processor" : name,Environment.ProcessorCount,memory.Total,memory.Free,
            Environment.OSVersion.Version.Build,new DriveInfo(Path.GetPathRoot(home)!).AvailableFreeSpace);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MemoryStatus
    {
        public uint Length, Load;
        public ulong Total, Free, TotalPageFile, FreePageFile, TotalVirtual, FreeVirtual, FreeExtendedVirtual;
    }

    [DllImport("kernel32.dll",SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);
}
