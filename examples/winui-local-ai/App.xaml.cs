using System;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;

namespace Desk;

public partial class App : Application
{
    GuideWindow? window;
    public App() => InitializeComponent();

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new GuideWindow();
        window.Activate();
    }
}

public sealed partial class GuideWindow : Window
{
    readonly Lookup lookup;
    public GuideWindow()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(760, 680));
        lookup = new(new Guide(), Render);
        foreach (var topic in Guide.Topics) Questions.Items.Add(topic.Question);
        Questions.SelectedIndex = 0;
        Questions.SelectionChanged += (_, _) => Reset();
        Model.Click += (_, _) => Reset();
        Cancel.Click += (_, _) => Stop();
        Find.Click += async (_, _) => await Search();
        Closed += (_, _) => lookup.Stop();
        Reset();
        if (Array.IndexOf(Environment.GetCommandLineArgs(), "--smoke") >= 0)
        {
            Environment.ExitCode = 1;
            Find.Loaded += Smoke;
        }
    }

    Task Search() => lookup.Start(Guide.Topics[Questions.SelectedIndex], Model.IsChecked == true);
    void Stop()
    {
        lookup.Stop();
        Render("Search cancelled. You can try again.", null, false);
    }
    void Reset()
    {
        lookup.Stop();
        Render(Model.IsChecked == true ? "MiniLM files will be checked when you search. No downloads." :
            "Keyword lookup is ready. No model required.", null, false);
    }
    void Render(string status, Passage? note, bool busy)
    {
        Status.Text = status;
        Headline.Text = note?.Title ?? "";
        Excerpt.Text = note?.Text ?? "";
        Cancel.IsEnabled = busy;
        Find.IsEnabled = !busy;
    }
}
