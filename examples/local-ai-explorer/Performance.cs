using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.UI.Xaml;

namespace Desk;

public sealed partial class Shell
{
    // Only fixed task labels, settings and numeric measurements enter the report.
    sealed record Attempt(int Number, DateTime End, string Name, string Operation, string Outcome, double Ms, string Timing)
    {
        public string Label => $"#{Number}   {End:HH:mm:ss}   {Outcome}   ·   {Name}";
        public string Detail => $"#{Number}   {End:HH:mm:ss}   {Operation}   ·   {Outcome}   ·   {Duration(Ms)} ms wall time{Timing}";
    }

    static string Duration(double ms) => ms switch {
        <0.01 => "<0.01", <1 => ms.ToString("N2"), <100 => ms.ToString("N1"), _ => ms.ToString("N0")
    };

    readonly List<Attempt> history = [];
    readonly Dictionary<string,int> counts = new();
    Attempt[] visible = [];
    Attempt? CurrentAttempt => visible.ElementAtOrDefault(AttemptPicker.SelectedIndex);

    void RecordAttempt(string name,string operation,string outcome,double ms,string timing)
    {
        counts[outcome]=counts.GetValueOrDefault(outcome)+1;
        history.Insert(0,new(counts.Values.Sum(),DateTime.Now,name,operation,outcome,ms,timing));
        if (history.Count>20) history.RemoveAt(20);
        ResetPerformance();
    }

    void ResetPerformance()
    {
        SessionCounts.Text=history.Count==0 ? "No attempts this session."
            : $"This session (since last clear): {counts.Values.Sum()} total\n" +
              string.Join("    ·    ",counts.Select(pair=>$"{pair.Key}: {pair.Value}"));
        OperationFilter.Items.Clear();
        OperationFilter.Items.Add("All tasks");
        foreach (var task in history.Select(a=>a.Operation).Distinct()) OperationFilter.Items.Add(task);
        OperationFilter.IsEnabled=ClearRuns.IsEnabled=history.Count>0;
        OperationFilter.SelectedIndex=0;
    }

    void ShowAttempts()
    {
        if (OperationFilter.SelectedIndex<0) return;
        visible=history.Where(a=>OperationFilter.SelectedIndex==0 || a.Operation==(string)OperationFilter.SelectedItem).ToArray();
        var times=visible.Where(a=>a.Outcome=="Completed").Select(a=>a.Ms).ToArray();
        int excluded=visible.Length-times.Length;
        bool mixed=visible.Select(a=>a.Operation).Distinct().Count()>1;
        Latency.Text=visible.Length==0 ? "Try First sentence only in Chat to record a time."
            : mixed ? "Choose one task to see its wall time summary."
            : times.Length==0 ? "No completed attempts for this task."
            : $"Mean {Duration(times.Average())} ms   ·   Range {Duration(times.Min())}–{Duration(times.Max())} ms";
        ScopeNote.Text=visible.Length==0 ? "No model needed."
            : $"{visible.Length} of {history.Count} recent   ·   {times.Length} completed   ·   Excluded from summary: {excluded} incomplete. " +
              "Wall time includes startup and cleanup. Inputs can differ.";
        AttemptPicker.Items.Clear();
        foreach (var attempt in visible) AttemptPicker.Items.Add(attempt.Label);
        SaveReport.IsEnabled=AttemptPicker.IsEnabled=visible.Length>0;
        SaveReport.Content=visible.Length==0 ? "Save report" : $"Save report ({visible.Length})";
        if (visible.Length>0) AttemptPicker.SelectedIndex=0;
        else ShowAttempt();
    }

    string Report() => string.Join("\n\n",visible.Select(a=>a.Detail));

    void AskClear(bool confirm)
    {
        ClearPrompt.Visibility=confirm ? Visibility.Visible : Visibility.Collapsed;
        ClearRuns.Visibility=confirm ? Visibility.Collapsed : Visibility.Visible;
        if (confirm) KeepRuns.Focus(FocusState.Programmatic);
    }

    void ConfirmActivityClear()
    {
        if (ClearPrompt.Visibility!=Visibility.Visible) return;
        ClearActivity();
        ManualRoute.Focus(FocusState.Programmatic);
    }

    int ManualPage => CurrentAttempt?.Name switch {
        "Keywords" or "File import" or "MiniLM" => 2,
        "MobileNet" or CaptionModel => 3,
        _ => 1
    };

    void ShowAttempt()
    {
        AskClear(false);
        var attempt=CurrentAttempt;
        Metrics.Text=attempt?.Detail ?? "";
        Advice.Text=attempt?.Outcome switch {
            "Cleanup incomplete" => "Result discarded. Close Explorer before inspecting temporary worker files.",
            "Cancelled" => "No result saved. Return to the task to retry when ready.",
            "Token cap reached" => "Reply discarded. Ask for a shorter answer or raise the Playground cap if available.",
            "Timed out" when attempt.Name!=Inventory => "Try a shorter input or use a manual tool.",
            "Failed" or "Timed out" when attempt.Name==Inventory => "Check PowerShell 7 and the checkout layout, then retry in Models.",
            "Failed" when attempt.Name=="File import" => "Paste the text or choose an unlinked local UTF-8 file.",
            "Failed" => "Review local files and runtime in Models (Alt+M), or continue without a model.",
            "Completed" when attempt.Name==Inventory => "Check finished. Review individual file results in Models (Alt+M).",
            _ => ""
        };
        Metrics.Visibility=attempt==null ? Visibility.Collapsed : Visibility.Visible;
        Advice.Visibility=Advice.Text.Length==0 ? Visibility.Collapsed : Visibility.Visible;
        ManualRoute.Visibility=attempt?.Name==Inventory ? Visibility.Collapsed : Visibility.Visible;
        ReviewFiles.Visibility=attempt!=null && (attempt.Name==Inventory ||
            (attempt.Outcome!="Completed" && Catalog.Any(entry=>entry.Key==attempt.Name))) ? Visibility.Visible : Visibility.Collapsed;
        ManualRoute.Content=ManualPage switch { 2=>"Open keyword search", 3=>"Open pixel check", _=>"Open sentence extraction" };
    }

    void OpenModelsReview()
    {
        if (active!=null || CurrentAttempt is not { } attempt) return;
        if (attempt.Name!=Inventory) SelectModel(attempt.Name);
        Go(4);
        Status.Text=Manual.IsOn ? "Manual tools only. Review model details here. File checks are off in Privacy & settings."
            : "Review the latest file status or choose Check local files. No check started.";
        if (Manual.IsOn) StorageModel.Focus(FocusState.Programmatic);
        else VerifyFiles.Focus(FocusState.Programmatic);
    }

    void OpenManualRoute()
    {
        if (active!=null) return;
        Go(ManualPage);
        FocusFallback(ManualPage);
    }
}
