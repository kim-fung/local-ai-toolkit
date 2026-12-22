using System;
using System.IO;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.ApplicationModel.DataTransfer;

namespace Desk;

public sealed partial class Shell
{
    Func<string,bool> copyText = text => {
        var data = new DataPackage();
        data.SetText(text);
        return Clipboard.SetContentWithOptions(data,new ClipboardContentOptions {
            IsAllowedInHistory=false, IsRoamable=false
        });
    };

    void CopyPreview(bool commandOnly=false)
    {
        var text=commandOnly ? PreviewCommand.Text : Guide.Text;
        if (!(commandOnly ? CopyCommand : CopyGuide).IsEnabled || text.Length==0) return;
        bool copied;
        try { copied=copyText(text); }
        catch (Exception) { copied=false; }
        Status.Text=commandOnly
            ? copied ? "Preview command copied. Nothing ran." : "Could not copy the command. Retry or type the preview line in PowerShell 7.4+."
            : copied ? "Guide copied to the clipboard." : "Could not copy the guide. Try again or save the guide.";
    }

    static string Selected(ComboBox box) => (string)((ComboBoxItem)box.SelectedItem).Content;

    void GenerateGuide()
    {
        var framework = Selected(Framework);
        var goal = Selected(Capability);
        var runtime = Selected(RuntimeChoice);
        Guide.Text = PreviewCommand.Text = NextSteps.Text = "";
        CommandPanel.Visibility=Visibility.Collapsed;
        CopyCommand.IsEnabled = CopyGuide.IsEnabled = SaveGuide.IsEnabled = false;
        if (framework is "Python" or "TypeScript" or "C++")
        {
            if (goal!="search" || runtime!="Built-in rules")
            {
                RouteStatus.Text=$"For {framework}, choose search and Built-in rules to preview a standalone example.";
                return;
            }
            var (file,commandLine)=framework switch {
                "Python" => ("search.py","Python 3.13: python search.py"),
                "TypeScript" => ("search.ts","Node 26: node search.ts (execution only, no type check)"),
                _ => ("search.cpp","MSVC x64 developer shell: cl /EHsc /std:c++17 search.cpp, then run .\\search.exe")
            };
            RouteStatus.Text="Standalone offline example with checks. Not a CLI starter or model integration.";
            try
            {
                Guide.Text=$"# {framework} / search / Built-in rules\n\nSave the code as {file} in an empty scratch directory. {commandLine}.\n\nExpect [A] Ferry at noon. Missing and blank queries must return No match. This is case-sensitive substring search. Preserve the notice ID when replacing the fixture with approved text.\n"+Excerpt(file,"preview");
                CopyGuide.IsEnabled=SaveGuide.IsEnabled=true;
                NextSteps.Text=$"Save just the code as {file} in an empty folder. {commandLine}. Expect [A] Ferry at noon.";
            }
            catch (IOException) { RouteStatus.Text="Example missing. Rebuild Explorer from the trusted checkout."; }
            return;
        }
        if (goal=="search" && runtime!="Built-in rules")
        {
            RouteStatus.Text="Search uses deterministic matching only. Choose Built-in rules to preview this starter.";
            return;
        }
        if (runtime == "ONNX Runtime" || (framework != "winui" && goal == "ocr") ||
            (framework == "electron" && goal is not ("chat" or "search")))
        {
            RouteStatus.Text = runtime == "ONNX Runtime"
                ? "No ONNX Runtime starter. Explorer’s CPU workers are not bundled. Choose built-in rules or Ollama."
                : $"No {framework} starter for {goal}. Choose winui or switch to chat or search.";
            return;
        }

        var (source, test, integration) = framework switch {
            "winui" => ("Providers.cs", "Smoke.cs", "Implement IProvider.AnswerAsync in Providers.cs and wire the opt-in handler in App.xaml.cs. Keep Rules available and discard cancelled replies. Requires Windows x64, SDK 11.0.101 and the eight reviewed feed.csv archives."),
            "dotnet" => ("Program.cs", "", "Move the goal switch and request in Program.cs behind your console command. Pass the question explicitly and preserve the labeled fallback. Requires .NET SDK 9+ with matching runtime and reference pack."),
            _ => ("desk.cjs", "test.cjs", "Call answer from main.cjs only. Preserve sender checks and the isolated preload. Run tests with Node 22+; they simulate responses without starting Electron.")
        };
        var build = framework == "winui" ? "./winai build --project $app --feed (Resolve-Path ./examples/winui-local-ai/.local/feed).Path --apply\n" : "";
        var retest = framework == "winui" ? """
            After editing, use the generated project's scripts. The checkout CLI checks pristine starter inputs, and test.ps1 runs the existing binary without rebuilding. Rebuild first and stop if the build fails:

            ```powershell
            $app = Read-Host 'Absolute path to the generated project'
            $feed = Read-Host 'Absolute path to the approved WinUI feed'
            pwsh -NoProfile -File "$app/build.ps1" -Feed $feed
            if ($LASTEXITCODE -ne 0) { throw 'Build failed. Do not smoke-test an older binary.' }
            pwsh -NoProfile -File "$app/test.ps1"
            ```
            """ : "After editing, rerun the generated project's test.ps1 directly.";
        var preview = $"./winai new {goal} --framework {framework}";
        var command = preview+" --destination $app";
        var requirements = framework switch {
            "winui" => "Windows x64, .NET SDK 11.0.101, matching runtime and eight reviewed feed.csv archives. Rebuild before testing changes to Providers.cs.",
            "dotnet" => "Stable .NET SDK 9+, matching runtime and reference pack. Test the console app before adapting Program.cs.",
            _ => "Windows and Node 22+ for tests. Adapt desk.cjs in the main process. Set WINAI_ELECTRON to a trusted electron.exe path for a window."
        };
        var check = (framework,goal) switch {
            ("electron",_) => "The built-in question should return ‘Printing is on level two’. Search for parking and expect no match.",
            ("dotnet","chat") => "The offline greeting should begin with ‘Welcome!’.",
            ("dotnet","knowledge") => "The returns answer should start with ‘Source: [A] Returns’.",
            ("dotnet","vision") => "The known fixture label should begin with ‘Red’. This is not a prediction.",
            ("dotnet",_) => "The printing query should return ‘[B] Printing’.",
            (_,"knowledge") => "Ask about hours. Verify that the answer cites Notice 1.",
            (_,"vision") => "Switch to Back door and check for a red label.",
            (_,"ocr") => "Switch to Back door and expect EXIT. This uses fixed masks, not general OCR.",
            (_,"chat") => "Ask about returns and check for the blue box.",
            _ => "Search for printing and expect the printing notice. Search for printing returns and expect no match."
        };
        if (goal=="search") integration=$"Adapt the matching rules in {source}. Keep only notices containing all query terms. Return the original text, not a generated answer.";
        var live = runtime == "Ollama";
        var launch = goal=="search" ? "Run the generated run.ps1 with built-in rules. Search is deterministic and has no model route." : live ? """
            Optional after offline tests: independently verify a local-only, non-forwarding service on 127.0.0.1:11434 and an installed model (image-capable for vision or OCR). Review logging. Use synthetic data only. In a fresh shell:

            ```powershell
            $app = Read-Host 'Absolute path to the generated project'
            $env:WINAI_MODEL = Read-Host 'Installed name:tag'
            pwsh -NoProfile -File "$app/run.ps1" -RunLocal
            ```
            Check the model label, not just exit status. A rules fallback is not inference. In WinUI select Ask model.
            """ : "Run the generated run.ps1 without -RunLocal. The optional service code stays inactive. Rules are not predictions.";
        RouteStatus.Text = live ? "Test offline first. For Ollama, verify a local-only service and installed model. Explorer won't contact it." : "Offline rules. No service or model needed.";
        try
        {
            var guide = $"""
                # {framework} / {goal} / {runtime}

                To build and test: {requirements}

                From a trusted checkout in PowerShell 7.4+, choose a new private local folder outside the checkout with an existing writable parent. Run one line at a time. Review the preview before --apply. Stop on errors.

                ```powershell
                $app = Read-Host 'New absolute folder path'
                {command}
                {command} --apply
                ./winai validate --project $app
                {build}pwsh -NoProfile -File "$app/test.ps1"
                ```

                {integration}

                The CLI sets capability.txt to {goal}. Test the unchanged starter first. Smoke checks offline behavior, not model quality.

                Offline acceptance check: {check}

                {retest}

                {launch}

                """;
            // Shared framework sources also contain model paths for other tasks.
            if (goal!="search") guide += "\n## Starter excerpts (build-time snapshot; generate the complete project with the CLI)\n"
                + Excerpt(source) + Excerpt("test.ps1") + (test.Length==0 ? "" : Excerpt(test));
            Guide.Text=guide;
            CopyGuide.IsEnabled = SaveGuide.IsEnabled = true;
            NextSteps.Text=$"To build and test: {requirements}\nReview the dry run, then use the full guide to choose a private folder and validate the starter.";
            PreviewCommand.Text=preview;
            CopyCommand.IsEnabled=true;
            CommandPanel.Visibility=Visibility.Visible;
        }
        catch (IOException) { RouteStatus.Text = "Starter files missing. Rebuild Explorer from the trusted checkout."; }

        string Excerpt(string file,string? folder=null)
        {
            using var reader = new StreamReader(typeof(Shell).Assembly.GetManifestResourceStream((folder ?? framework)+"/"+file) ?? throw new FileNotFoundException());
            return $"\n## {file}\n\n```\n{reader.ReadToEnd()}\n```\n";
        }
    }

    static void Export(TextBox destination, string content, TextBlock status)
    {
        try
        {
            var path = destination.Text;
            if (content.Length==0 || path.Length<6 || !char.IsAsciiLetter(path[0]) || path[1..3]!=":\\" ||
                path[3..].Contains(':') || path.Contains('/') || !path.EndsWith(".md",StringComparison.OrdinalIgnoreCase) ||
                new DriveInfo(path[..3]).DriveType!=DriveType.Fixed) throw new InvalidDataException();
            var parts = path[3..].Split('\\');
            var parent = path[..3];
            foreach (var part in parts.SkipLast(1))
            {
                if (part.Length==0 || part.EndsWith('.') || part.EndsWith(' ')) throw new InvalidDataException();
                parent = Path.Combine(parent,part);
                if ((File.GetAttributes(parent) & (FileAttributes.ReparsePoint | FileAttributes.Offline))!=0) throw new InvalidDataException();
            }
            var stem = parts[^1].Split('.')[0].TrimEnd().ToUpperInvariant();
            if (stem is "" or "CON" or "AUX" or "PRN" or "NUL" or "CONIN$" or "CONOUT$" ||
                (stem.Length==4 && (stem.StartsWith("COM") || stem.StartsWith("LPT")))) throw new InvalidDataException();
            using var writer = new StreamWriter(new FileStream(path,FileMode.CreateNew,FileAccess.Write,FileShare.None));
            writer.Write(content);
            status.Text = "Saved a new Markdown file.";
        }
        catch (Exception ex) when (ex is InvalidDataException or IOException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
        {
            status.Text = "Could not save. Choose a new .md name in an existing, writable local folder without links. Check for a partial file before retrying.";
        }
    }
}
