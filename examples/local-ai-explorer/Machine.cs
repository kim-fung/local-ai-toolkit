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
    const string PcCheck = "PC check";
    sealed record PcFacts(string Processor,int Threads,ulong MemoryBytes,ulong FreeMemoryBytes,int Build,long FreeDiskBytes);

    Func<CancellationToken,Task<Adapter[]>> listAdapters = Adapters.Ask;
    Func<PcFacts> readPc = ReadPc;

    void InitMachine()
    {
        CheckPc.Click += async (_,_) => await CheckMachine();
        ResetMachine();
    }

    void ResetMachine()
    {
        PcFactsList.Children.Clear();
        PcState.Text = "Not checked yet. Choose Check this PC.";
        PcSummary.Text = "";
        PcSummary.Visibility = PcCaution.Visibility = Visibility.Collapsed;
    }

    async Task CheckMachine()
    {
        if (active!=null) return;
        ResetMachine();
        PcState.Text = "Checking.";
        var outcome = await Run(PcCheck,false,async token => {
            var facts = await Task.Run(readPc,token);
            Adapter[]? adapters = null;
            // The rest is still useful if a driver ends the child process.
            try { adapters = await listAdapters(token); }
            catch (Exception) when (!token.IsCancellationRequested) { }
            return () => ShowMachine(facts,adapters);
        });
        if (outcome is null or "Completed") return;
        PcState.Text = outcome=="Cancelled" ? "Check cancelled. Choose Check this PC to try again." : "Could not check this PC. Try again.";
    }

    void ShowMachine(PcFacts pc,Adapter[]? adapters)
    {
        const long GB = 1L<<30;
        PcState.Text = $"Checked at {DateTime.Now:T}. Nothing was run on the graphics card or NPU.";
        var room = (long)(pc.FreeMemoryBytes/2);
        PcFact("Processor",$"{pc.Processor}, {pc.Threads} threads",
            "All of Explorer's models use this. More threads usually mean faster answers.");
        PcFact("Memory",$"{Size((long)pc.MemoryBytes)} in total, {Size((long)pc.FreeMemoryBytes)} free now",
            pc.FreeMemoryBytes<2*GB ? "Very little is free. Close other apps before trying a language model."
            : $"As a rough guide, choose language models of up to about {Size(room)} on disk. Bigger ones may stop, and large ones can be slow even when they fit.");
        PcFact("Free disk space",Size(pc.FreeDiskBytes),"Language models take from about 1 GB to more than 10 GB each. This is the drive that holds your user folder.");
        PcFact("Graphics card (GPU)",Describe("GPU"),Meaning("GPU","Without one, models use the processor. Small ones still work, just more slowly."));
        PcFact("AI processor (NPU)",Describe("NPU"),Meaning("NPU","Features made only for Copilot+ PCs will not work here. Explorer does not need an NPU."));
        PcFact("Windows",$"Build {pc.Build}",pc.Build>=26100
            ? "New enough for Windows to supply GPU and NPU add-ons to apps that ask for them."
            : "Too old for Windows to supply GPU and NPU add-ons to apps. Those need build 26100 or later. Models on the processor are not affected.");
        PcSummary.Text = pc.FreeMemoryBytes<2*GB ? "Try sentence extraction, keyword search and the smallest models."
            : room<4*GB ? "Good for small language models, search and pictures. Large language models are likely to be too big."
            : "Enough free memory for small and medium language models, as well as search and pictures.";
        PcSummary.Visibility = PcCaution.Visibility = Visibility.Visible;

        string Describe(string kind)
        {
            if (adapters==null) return "Could not check";
            var names = adapters.Where(a=>a.Real && a.Kind==kind).Select(a=>a.Name.Length==0 ? "Unnamed device" : a.Name).ToArray();
            return names.Length==0 ? "None found" : string.Join(", ",names);
        }
        string Meaning(string kind,string without) => adapters==null ? "The check stopped or took too long, possibly because of a driver. Explorer can still use the processor."
            : adapters.Any(a=>a.Real && a.Kind==kind) ? "Some apps can use it to run models faster. Explorer uses the processor." : without;
    }

    void PcFact(string title,string value,string meaning)
    {
        var row = new StackPanel { Spacing=2, Padding=new Thickness(18,12,18,12) };
        row.Children.Add(new TextBlock { Text=title, Style=(Style)Nav.Resources["Note"] });
        row.Children.Add(new TextBlock { Text=value, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap, IsTextSelectionEnabled=true });
        row.Children.Add(new TextBlock { Text=meaning, TextWrapping=TextWrapping.Wrap });
        PcFactsList.Children.Add(Card(row,$"{title}. {value}. {meaning}"));
    }

    static Border Card(UIElement content,string name)
    {
        var card = new Border { Child=content, CornerRadius=new CornerRadius(8), BorderThickness=new Thickness(1),
            Background=(Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["CardBackgroundFillColorDefaultBrush"],
            BorderBrush=(Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["CardStrokeColorDefaultBrush"] };
        AutomationProperties.SetName(card,name);
        return card;
    }

    static string Size(long bytes) => bytes>=1L<<30 ? $"{bytes/1073741824d:#,0.#} GB" : $"{bytes/1048576d:N0} MB";

    static PcFacts ReadPc()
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
