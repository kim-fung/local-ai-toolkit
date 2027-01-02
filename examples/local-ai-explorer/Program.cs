using System;
using System.IO;
using System.Linq;
using System.Threading;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;

namespace Desk;

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        // Hardware drivers can end a process without an exception, so the window starts itself again for this.
        if (args.Contains("--list-adapters")) return Adapters.Child();
        WinRT.ComWrappersSupport.InitializeComWrappers();
        Application.Start(_ => {
            SynchronizationContext.SetSynchronizationContext(new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
            new App();
        });
        return Environment.ExitCode;
    }
}

// The ZIP made by package.ps1 keeps everything in one folder. A build in the source code does not.
static class Layout
{
    public static readonly bool Packaged = File.Exists(Path.Combine(AppContext.BaseDirectory,"packaged.txt"));
    public static string Root => Path.GetFullPath(Packaged ? "." : "../../..",AppContext.BaseDirectory);
}

// A failure whose message is already written for the person using the app.
sealed class Problem(string outcome,string message,bool oneText=false) : Exception(message)
{
    public string Outcome => outcome;
    // Another text may still work with the same model.
    public bool OneText => oneText;
}
