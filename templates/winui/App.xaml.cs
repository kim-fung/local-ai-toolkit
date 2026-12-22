using System;
using System.IO;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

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
    readonly string goal = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "capability.txt")).TrimEnd('\r', '\n');
    readonly Rules rules = new();
    CancellationTokenSource? current;
    Sign? sign;

    static bool AllowModel(bool smoke, bool local, string? model) =>
        !smoke && local && model is not null &&
        Regex.IsMatch(model, @"\A[a-zA-Z0-9][a-zA-Z0-9._-]*:[a-zA-Z0-9][a-zA-Z0-9._-]*\z") &&
        !model.Contains("cloud", StringComparison.OrdinalIgnoreCase) &&
        !model.Contains("remote", StringComparison.OrdinalIgnoreCase);

    public GuideWindow()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(740, 740));
        var (title, action, example) = goal switch
        {
            "knowledge" => ("Ask the library", "Find answer", "When does the library open?"),
            "search" => ("Search notices", "Search", "Printing"),
            "chat" => ("Library chat", "Reply", "Hello"),
            "vision" => ("Describe a sign", "Describe", ""),
            "ocr" => ("Read a sign", "Read text", ""),
            _ => throw new InvalidDataException("Unknown capability")
        };
        Title = $"Library desk • {goal}";
        Heading.Text = title;
        Find.Content = action;
        if (goal is "vision" or "ocr")
        {
            Intro.Text = "Choose a generated library sign. No camera or files needed.";
            Question.Visibility = Visibility.Collapsed;
            Sample.Visibility = Preview.Visibility = Visibility.Visible;
            Sample.SelectionChanged += (_, _) => {
                sign = new Sign(Sample.SelectedIndex == 1);
                Preview.Source = sign.Preview();
                Reset();
            };
            Sample.SelectedIndex = 0;
        }
        else
        {
            Intro.Text = "Try the fictional library’s hours, returns or printing. Use sample text only.";
            Question.Header = goal switch { "search" => "Keywords", "chat" => "Message", _ => "Question" };
            Question.Text = example;
            Question.TextChanging += (_, _) => Reset();
        }
        var args = Environment.GetCommandLineArgs();
        bool smoke = Array.IndexOf(args, "--smoke") >= 0;
        bool local = Array.IndexOf(args, "--local") >= 0;
        var model = Environment.GetEnvironmentVariable("WINAI_MODEL");
        Mode.Text = "Built-in rules only. No model or network.";
        if (goal == "search" && local && !smoke)
            Mode.Text = "Local inference unavailable for search. Only built-in rules are used.";
        else if (goal != "search" && AllowModel(smoke, local, model))
        {
            Mode.Text = $"{action} uses rules. Ask model sends the sample to {model} on 127.0.0.1:11434.";
            Local.Visibility = Visibility.Visible;
            Local.Click += async (_, _) => await Run(new Ollama(model!));
        }
        Find.Click += async (_, _) => await Run(rules);
        Cancel.Click += (_, _) => Reset("Cancelled");
        Closed += (_, _) => Stop();
        Reset();
        if (smoke)
        {
            Environment.ExitCode = 1;
            Find.Loaded += Smoke;
        }
    }

    void Stop()
    {
        var old = current;
        current = null;
        old?.Cancel();
    }

    void Reset(string status = "Ready")
    {
        Stop();
        Render(status, $"Choose {Find.Content} to try the built-in rules.");
    }

    void Render(string status, string text)
    {
        Status.Text = status;
        Result.Text = text;
        Find.IsEnabled = current is null;
        Local.IsEnabled = current is null && Local.Visibility == Visibility.Visible;
        Cancel.Visibility = current is null ? Visibility.Collapsed : Visibility.Visible;
    }

    Task Run(IProvider provider)
    {
        if (goal == "search" && provider != rules)
        {
            Reset("Local inference unavailable for search");
            return Task.CompletedTask;
        }
        return RunCore(provider);
    }

    async Task RunCore(IProvider provider)
    {
        Stop();
        if (sign is null && string.IsNullOrWhiteSpace(Question.Text))
        {
            Render("Enter some text", "Try printing.");
            return;
        }
        using var source = new CancellationTokenSource();
        current = source;
        Render("Working…", "Edit the sample or choose Cancel to stop.");
        string status, text;
        try
        {
            text = await provider.AnswerAsync(new(goal, Question.Text.Trim(), sign), source.Token);
            status = provider == rules ? "Built-in result" : "Model response · Check for errors";
        }
        catch (Exception)
        {
            status = "Provider unavailable";
            text = $"Check the local model and retry, or choose {Find.Content} for built-in rules.";
        }
        if (current != source) return;
        current = null;
        Render(status, text);
    }
}
