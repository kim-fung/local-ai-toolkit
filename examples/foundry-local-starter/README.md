# Foundry Local starter

**Featured example.** See [all examples](../README.md).

**Want a fuller app?** `./lait new summarize` creates one with summaries, chat, document answers, and size and license checks before a download. This sample is the shortest version to read.

Summarize a text file with a language model running on your PC. A small .NET console app to copy and change, using the [Foundry Local C# SDK](https://learn.microsoft.com/azure/foundry-local/reference/reference-sdk-current) 2.5.0.

You need Windows, the .NET 10 or 11 SDK and access to a NuGet feed. The first build downloads about 270 MB of packages. No model is included.

## Run it

From this folder:

```powershell
dotnet build -c Release
dotnet run -c Release -- list
```

`list` shows model IDs you have already downloaded for this app. To use models in another Foundry Local cache, add its folder:

```powershell
$cache = "$env:USERPROFILE\.foundry\cache\models"
dotnet run -c Release -- list --cache $cache
dotnet run -c Release -- summarize sample.txt --model qwen3.5-2b-text-generic-cpu:1 --cache $cache
```

On a Windows on Arm PC it builds for Arm64, which has not been run yet. This sample uses CPU models only. For a GPU or NPU, use the [full app](../../templates/foundry/README.md#use-a-gpu-or-npu), which has run on a Snapdragon PC.

If the model is not there, the app shows its size and license from the catalog and stops. If either is missing, it says so. Add `--download` to accept them and fetch the model. Text files can be up to 8,000 characters. The summary goes to standard output and everything else to standard error.

| Exit code | Meaning |
|---|---|
| 0 | Finished |
| 2 | Wrong options or unusable file |
| 3 | Model unknown or not downloaded |
| 4 | Foundry Local failed, or the summary was cut off |
| 130 | Cancelled with Ctrl+C |

## Before you rely on it

- **Check every summary.** Small models invent details. Choose a model by testing it on your own examples.
- **It works offline once the model is downloaded, but it still tries to connect.** The SDK asks Microsoft for its model catalog at startup and can send a small telemetry event. If your app must make no network attempts, block them and check. See the [build notes](../../docs/foundry-build.md).
- **Keep a path without AI** in your app for when the model is missing or stops early.

## What was tested

22 December 2026, one connected Windows x64 virtual machine, CPU only, models already downloaded, using [sample.txt](sample.txt):

| Model | Result |
|---|---|
| `qwen3.5-2b-text-generic-cpu:1` | Accurate summary in about 12 s, without Tomas's name |
| `qwen3-1.7b-generic-cpu:2` | No complete summary (exit 4) |
| `qwen2.5-0.5b-instruct-generic-cpu:4` | Wrong facts, including an invented date |

Bad options, a missing file, an unknown model and a model that was not downloaded all stopped with the codes above.

`--download` fetched the 0.5B model (837 MB) into an empty folder and then summarized. Ctrl+C stopped both a summary and a download with exit 130, within about 7 seconds. After a cancelled download, `list` did not show the model, its partial files stayed on disk, and running the command again finished the job. GPU and NPU were **not** tested.

**Offline:** Windows Firewall blocked outbound traffic from `Starter.exe` and `foundry-local-host.exe`. The rest of the PC stayed connected. The 2B model was already in the cache.

| Case | Result |
|---|---|
| Summary after a connected run | Same text as when connected, about 22 s instead of 13 s |
| Summary with no saved app data | Same text, 23 s |
| `list` | Showed all three downloaded models |
| Download into an empty folder | Failed with exit 3 and "Model ID not found in the catalog" |

The SDK retried its catalog request before carrying on, and printed connection errors that you can ignore when the model is already downloaded. A fully disconnected PC was not tested. The offline summary was still imperfect: it said no time was agreed for opening the gate "at 7 am".

## Test a model on 20 tricky notes

[summary-test/notes.json](summary-test/notes.json) holds made-up notes with changed dates, similar names, negations and conditions. Build the app, then run this from the starter folder:

```powershell
$app = Get-ChildItem bin -Recurse -Filter Starter.exe | Select-Object -First 1
./summary-test/run.ps1 -App $app.FullName -Model qwen3.5-2b-text-generic-cpu:1 -Cache $cache -Report results.json
```

The script flags summaries that miss an expected word or contain a forbidden one. **It cannot tell whether a summary is right**, so read the report. On 22 December 2026:

| Model | Passed the text checks | Fully right when read | Typical time per note | Peak memory |
|---|---|---|---|---|
| `qwen3.5-2b-text-generic-cpu:1` | 17 of 20 | 16 of 20 | 13 s | 2,468 MB |
| `qwen2.5-0.5b-instruct-generic-cpu:4` | 11 of 20 | 6 of 20 | 6 s | 1,414 MB |

Time includes starting the app and loading the model. Both were measured on 23 December 2026, when the text check scores were the same.

To use your own notes, pass `-Notes` with a folder of `.txt` files. With an app from `./lait new summarize`, `./lait evaluate summarize` does the same.

[summary-test/long](summary-test/long) has four longer notes with about 16 easy mistakes to make in each. They have no text checks, so read the results yourself. The [full app's README](../../templates/foundry/README.md#what-was-tested) shows how it did.

An AI assistant wrote the notes and read the summaries; nobody checked its reading independently. The notes are short, and the 2B model often stayed close to the original wording, so expect worse on long text. Its mistakes were:

- **Wrong:** "The walk goes ahead on Sunday unless it rains. Kofi decides by 8 am" became "Kofi decides by 8 am unless it rains."
- **Wrong:** "If the council pays half, we replace the fence" became "The council will pay half the cost".
- **Slightly off:** it called an order "rejected" and left out the quantities, and turned "someone still needs to bring a projector" into a condition of meeting.

**Conditions are the weak spot.** Do not rely on these summaries for anything with "if" or "unless" without checking.

To change the task, edit the prompt in `Summarize` in [Program.cs](Program.cs). For a version with simulated failure tests, see [Foundry Local notes](../foundry-local-notes/README.md).
