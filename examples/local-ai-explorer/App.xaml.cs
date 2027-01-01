using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.ApplicationModel.DataTransfer;

namespace Desk;

public partial class App : Application
{
    Shell? shell;
    public App()
    {
        InitializeComponent();
        if (Environment.GetCommandLineArgs().Contains("--dark")) RequestedTheme = ApplicationTheme.Dark;
    }
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        shell = new Shell();
        shell.Activate();
    }
}

public sealed partial class Shell : Window
{
    sealed record Place(NavigationViewItem Item,string Title,string Lead,SelectorBar? Tabs,FrameworkElement[] Pages);

    Place[] places = [];
    CancellationTokenSource? active;
    bool closing, closeAfterCleanup, discardRun;
    Control[] actions = [];
    TextBox[] writing = [];
    Microsoft.UI.System.ThemeSettings? contrast;
    Func<string,string,string,Task<bool>>? confirm;
    Func<string,bool> copyText = text => {
        var data = new DataPackage();
        data.SetText(text);
        return Clipboard.SetContentWithOptions(data,new ClipboardContentOptions { IsAllowedInHistory=false, IsRoamable=false });
    };
    Action<string> openFolder = path => Process.Start(new ProcessStartInfo(path) { UseShellExecute=true })?.Dispose();

    public Shell()
    {
        InitializeComponent();
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppBar);
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory,"app.ico"));
        AppBar.PaneToggleRequested += (_,_) => Nav.IsPaneOpen = !Nav.IsPaneOpen;
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1180,820));
        AppWindow.Closing += (_,e) => {
            if (active==null) return;
            e.Cancel = true;
            closeAfterCleanup = true;
            Stop();
        };
        Closed += (_,_) => { closing = true; active?.Cancel(); };
        contrast = Microsoft.UI.System.ThemeSettings.CreateForWindowId(AppWindow.Id);
        contrast.Changed += (sender,_) => ColorMarks(sender.HighContrast);
        ColorMarks(contrast.HighContrast);
        places = [
            new(HomeItem,"","",null,[HomePage]),
            new(ModelsItem,"My models","Models that apps on this PC have saved, and more you can get.",ModelTabs,[ModelsPage,GetModelPage]),
            new(TryItem,"Try a model","",TryTabs,[TryPage,TryPage,TryPage]),
            new(ExamplesItem,"Examples","A simple text search, and three small models you can add.",ExampleTabs,[SearchPage,PicturesPage]),
            new(ThisPcItem,"This PC","What this PC can run, and what you ran so far.",null,[ThisPcPage]),
            new(PrivacyItem,"Privacy","Where your text and pictures go.",null,[PrivacyPage])];
        actions = [HomeMain,HomeSecond,ModelSearch,AppFilter,ScanModels,ScanCopies,StorageFolder,LookUp,FindHere,ChooseModel,ServerName,Summarize,UseSample,EditPrompt,ResetPrompt,UseInApp,AddOther,ChangeOther,RemoveOther,First.UseResult,First.CopyResult,Second.UseResult,Second.CopyResult,Send,ClearTry,
            OpenText,SampleText,Rank,Choice,PickPicture,PastePicture,Classify,Describe,CheckPc,ClearRuns,ClearAll];
        writing = [Input,Prompt,Fields,Question,SearchText,Query];
        foreach (var place in places.Where(p=>p.Tabs!=null))
        {
            place.Tabs!.SelectedItem = place.Tabs.Items[0];
            place.Tabs.SelectionChanged += (_,_) => { if (ReferenceEquals(Nav.SelectedItem,place.Item)) Show(); };
        }
        Nav.SelectionChanged += (_,_) => Show();
        Pages.SizeChanged += (_,e) => Arrange(e.NewSize.Width);
        Scroll.SizeChanged += (_,e) => { PageBody.Padding = e.NewSize.Width<600 ? new(20,20,20,28) : new(36,28,36,36); FitTalk(); };
        PageBody.SizeChanged += (_,_) => FitTalk();
        Cancel.Click += (_,_) => Stop();
        Dismiss.Click += (_,_) => HideStatus();
        ClearAll.Click += async (_,_) => {
            if (await Ask("Clear this session?","This removes your text, answers, picture and run times from Explorer. Your files and models are not touched.","Clear session")) ClearSession();
        };
        InitMyModels();
        InitStorage();
        InitTry();
        InitExamples();
        InitPictures();
        InitMachine();
        InitHome();
        HideStatus();
        Go(HomeItem);
        if (Environment.GetCommandLineArgs().Contains("--smoke"))
        {
            copyText = _ => false;
            // A capture has no window behind it to show through.
            Root.Background = (Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["SolidBackgroundFillColorBaseBrush"];
            Environment.ExitCode = 1;
            Nav.IsHitTestVisible = false;
            Nav.PreviewKeyDown += (_,e) => e.Handled=true;
            Nav.Loaded += Environment.GetCommandLineArgs().Contains("--shots") ? Shots : Smoke;
        }
    }

    static int Tab(Place place) => place.Tabs is { } tabs ? Math.Max(0,tabs.Items.IndexOf(tabs.SelectedItem)) : 0;

    void Go(NavigationViewItem item,int tab=0)
    {
        if (places.First(p=>p.Item==item).Tabs is { } tabs) tabs.SelectedItem = tabs.Items[tab];
        Nav.SelectedItem = item;
    }

    void Show()
    {
        if (places.FirstOrDefault(p=>ReferenceEquals(p.Item,Nav.SelectedItem)) is not { } place) return;
        Stop();
        HideStatus();
        var page = place.Pages[Tab(place)];
        foreach (var other in Pages.Children) other.Visibility = other==page ? Visibility.Visible : Visibility.Collapsed;
        foreach (var other in places) if (other.Tabs is { } tabs) tabs.Visibility = other==place ? Visibility.Visible : Visibility.Collapsed;
        PageTitle.Visibility = place.Title.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        Heading.Text = place.Title;
        Lead.Text = place.Lead;
        Lead.Visibility = place.Lead.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        SummaryView.Visibility = Asking ? Visibility.Collapsed : Visibility.Visible;
        AskView.Visibility = Asking ? Visibility.Visible : Visibility.Collapsed;
        Scroll.ChangeView(null,0,null,true);
        Refresh();
    }

    void Arrange(double width)
    {
        // Below this, side-by-side boxes are too narrow to read.
        bool wide = width>=700, roomy = width>=520;
        wideRows = wide;
        foreach (var row in MyModelRows.Children.Concat(HomeModels.Children)) if (row is Border { Tag: Action<bool> fit }) fit(wide);
        foreach (var pair in new[]{HeroColumns,SearchPage,PicturesPage}) Pair(pair,wide);
        ArrangeCards();
        foreach (var head in new[]{ModelsHead,ModelBar,OtherBar,PcHead,ClearHead}) head.RowSpacing = roomy ? 0 : 12;
        HeroColumns.Padding = roomy ? new(36,32,36,32) : new(20,24,20,20);
        foreach (var (part,column,below) in new (FrameworkElement,int,int)[]{(MyModelActions,1,0),(ModelActions,2,1),(OtherActions,2,1),(CheckPc,2,1),(ClearAll,2,1)})
        {
            Grid.SetColumn(part,roomy ? column : below);
            Grid.SetRow(part,roomy ? 0 : 1);
        }
        StorageLegend.Orientation = roomy ? Orientation.Horizontal : Orientation.Vertical;
        StorageLegend.Spacing = roomy ? 20 : 4;
        Columns(PcFacts,wide ? 3 : roomy ? 2 : 1);
    }

    static void Pair(Grid pair,bool beside)
    {
        for (int i=0; i<2; i++)
        {
            var part = (FrameworkElement)pair.Children[i];
            Grid.SetColumnSpan(part,beside ? 1 : 2);
            Grid.SetColumn(part,beside ? i : 0);
            Grid.SetRow(part,beside ? 0 : i);
        }
        // An empty second row would still take its spacing.
        pair.RowSpacing = beside || pair.Children[1].Visibility==Visibility.Collapsed ? 0 : 20;
    }

    // Two summaries need the full width, so the text goes above them.
    void ArrangeCards()
    {
        Pair(SummaryView,wideRows && other==null);
        Pair(Cards,wideRows && other!=null);
        Input.Height = other!=null ? 160 : Filling ? 210 : 280;
    }

    // The talk scrolls by itself, so the question box stays in view.
    void FitTalk()
    {
        if (!Asking || Scroll.ActualHeight==0) return;
        var room = Math.Max(160,Math.Floor(Scroll.ActualHeight-(PageBody.DesiredSize.Height-TalkScroll.DesiredSize.Height)));
        if (Math.Abs(TalkScroll.MaxHeight-room)>=1) TalkScroll.MaxHeight = room;
    }

    static void Columns(Grid grid,int columns)
    {
        grid.ColumnDefinitions.Clear();
        grid.RowDefinitions.Clear();
        for (int i=0; i<columns; i++) grid.ColumnDefinitions.Add(new() { Width=new(1,GridUnitType.Star) });
        for (int i=0; i<grid.Children.Count; i++)
        {
            if (i%columns==0) grid.RowDefinitions.Add(new() { Height=GridLength.Auto });
            Grid.SetColumn((FrameworkElement)grid.Children[i],i%columns);
            Grid.SetRow((FrameworkElement)grid.Children[i],i/columns);
        }
    }

    // Puts every button and hint in line with the current state.
    void Refresh()
    {
        bool busy = active!=null;
        foreach (var box in writing) box.IsReadOnly = busy;
        foreach (var action in actions) action.IsEnabled = !busy;
        foreach (var rows in new[]{MyModelRows,HomeModels,CatalogRows}) foreach (var button in Inside<Button>(rows)) button.IsEnabled = !busy;
        ShowTry();
        ShowExamples();
        ScanCopies.IsEnabled &= Saved>1;
        LookUp.IsEnabled &= foundryInstalled;
        ClearRuns.IsEnabled &= runs.Count>0;
    }

    void Say(string text,bool problem=false)
    {
        Status.Text = text;
        StatusIcon.Glyph = problem ? "\uE7BA" : "\uE73E";
        StatusIcon.Style = Look(problem ? "CautionIcon" : "AccentIcon");
        StatusIcon.FontSize = 16;
        StatusIcon.Visibility = Dismiss.Visibility = StatusCard.Visibility = Visibility.Visible;
        Progress.Visibility = Cancel.Visibility = Visibility.Collapsed;
        Announce(text);
    }

    void HideStatus()
    {
        if (active!=null) return;
        StatusCard.Visibility = Visibility.Collapsed;
        Status.Text = "";
    }

    void Announce(string text) => FrameworkElementAutomationPeer.CreatePeerForElement(Heading)
        .RaiseNotificationEvent(AutomationNotificationKind.ActionCompleted,AutomationNotificationProcessing.ImportantMostRecent,text,"explorer");

    void SetBusy(bool busy,string text="")
    {
        Progress.IsActive = busy;
        Progress.Visibility = Cancel.Visibility = StatusCard.Visibility = busy ? Visibility.Visible : Visibility.Collapsed;
        StatusIcon.Visibility = Dismiss.Visibility = Visibility.Collapsed;
        Status.Text = text;
        Refresh();
        if (busy) Cancel.Focus(FocusState.Programmatic);
    }

    void Stop()
    {
        if (active==null) return;
        Status.Text = "Stopping.";
        active.Cancel();
    }

    // Work returns its change to the page, so cancelling also discards a result that arrives late.
    // Problems go to the page if it has a place for them, or to the status line. Only runs with a label are listed on This PC.
    async Task<string?> Run(string busy,string? label,Func<CancellationToken,Task<Action>> execute,Action<string>? report=null)
    {
        if (active!=null) return null;
        using var request = new CancellationTokenSource();
        active = request;
        discardRun = false;
        var previous = FocusManager.GetFocusedElement(Nav.XamlRoot) as Control;
        SetBusy(true,busy);
        var watch = Stopwatch.StartNew();
        string result = "Failed", message = "";
        try
        {
            var render = await execute(request.Token);
            request.Token.ThrowIfCancellationRequested();
            render();
            result = "Completed";
        }
        catch (ScratchCleanupException)
        {
            // This warning must survive cancelling, changing page and clearing the session.
            closeAfterCleanup = false;
            CleanupWarning.Visibility = Visibility.Visible;
            (result,message) = (request.IsCancellationRequested ? "Cancelled" : "Failed","A temporary folder could not be removed, so the result was discarded. See the note at the top.");
        }
        catch (Exception) when (request.IsCancellationRequested) { (result,message) = ("Cancelled","Cancelled. The unfinished work was discarded."); }
        catch (OperationCanceledException) { (result,message) = ("Timed out","This took too long, so it was stopped. Try again, or use less text."); }
        catch (Problem problem) { (result,message) = (problem.Outcome,problem.Message); }
        catch (Exception) { message = "Something went wrong. Nothing was changed. Try again."; }
        finally
        {
            active = null;
            if (!closing)
            {
                SetBusy(false);
                if (!discardRun)
                {
                    if (label!=null) Record(label,result,watch.Elapsed);
                    if (message.Length==0) Announce(label==null ? "Done." : $"{label}. Done.");
                    else if (report==null) Say(message,result!="Cancelled");
                    else { report(message); Announce(message); }
                }
                Refresh();
                // On a page that was left, this does nothing.
                previous?.Focus(FocusState.Programmatic);
                if (closeAfterCleanup) Close();
            }
        }
        return closing || discardRun ? null : result;
    }

    // Late output must not reach a page after cancelling, leaving or closing.
    void OnPage(CancellationToken token,Action change) => DispatcherQueue.TryEnqueue(()=>{
        if (!closing && !token.IsCancellationRequested && active?.Token==token) change();
    });

    // Enter and Escape both keep things as they are.
    async Task<bool> Ask(string title,string text,string yes)
    {
        if (confirm!=null) return await confirm(title,text,yes);
        return await Dialog(title,new TextBlock { Text=text, Style=Look("Text") },yes,"Cancel").ShowAsync()==ContentDialogResult.Primary;
    }

    ContentDialog Dialog(string title,object content,string yes,string no) => new() {
        XamlRoot=Nav.XamlRoot, Style=Look("DefaultContentDialogStyle"),
        Title=title, Content=content, PrimaryButtonText=yes, CloseButtonText=no, DefaultButton=ContentDialogButton.Close };

    bool Copy(string text,string what)
    {
        bool copied;
        try { copied = copyText(text); }
        catch (Exception) { copied = false; }
        Say(copied ? $"{what} copied." : "Could not copy. Try again.",!copied);
        return copied;
    }

    void ClearSession()
    {
        Stop();
        discardRun = true;
        runs.Clear();
        ShowRuns();
        ResetMyModels();
        ResetStorage();
        (shownId,other,naming) = (null,null,null);
        serverNames.Clear();
        ClearTryText();
        ResetExamples();
        ResetMachine();
        ShowHome();
        Refresh();
        Say("Session cleared.");
    }
}
