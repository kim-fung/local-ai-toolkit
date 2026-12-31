# Summaries, chat and document answers with Foundry Local

A .NET console app that runs a language model on this PC. All the model code is in `LocalFoundry.cs`, which you can copy into another app.

You need Windows and the .NET 10 or 11 SDK. The first build downloads about 270 MB of packages. No model is included, and none is downloaded unless you say `--yes`.

## Build it and try the sample

```powershell
./lait build --apply
./lait run --run-local       # built-in example, no model
./lait test --apply
```

To build without the internet, pass a folder of packages with `--feed PATH`. The app targets .NET 10 and also runs on .NET 11. With only the .NET 11 SDK, the first build also downloads the .NET 10 build files. A folder made for an older version of this app may be missing a few packages.

## Pick a model

```powershell
./run.ps1 models                                             # models this app already has
./run.ps1 catalog                                            # chat models you could download, with size and license
./run.ps1 info qwen3.5-2b-text-generic-cpu:1                 # size and license
./run.ps1 download qwen3.5-2b-text-generic-cpu:1             # shows them again, downloads nothing
./run.ps1 download qwen3.5-2b-text-generic-cpu:1 --yes       # downloads it
```

If you already have models from the Foundry Local command line, add `--cache "$env:USERPROFILE\.foundry\cache\models"` to each command.

## Use a GPU or NPU

```powershell
./run.ps1 hardware                                           # what this PC is offered, downloads nothing
./run.ps1 catalog --hardware NAME                            # sets it up, then lists the models that can use it
./run.ps1 summarize sample.txt --model MODEL --hardware NAME
```

- **`--hardware NAME` is your yes.** The first time, it downloads support files from the hardware maker, under its license. Foundry Local does not give their size. On a Snapdragon PC the name should be `QNNExecutionProvider`.
- **Add it to every command that uses a GPU or NPU model.** Foundry Local forgets it when the app closes, and hides those models without it.
- **Pick a GPU or NPU model too.** `--hardware` does not move a CPU model to other hardware. `catalog` and `info` show what each model is made for. That is the catalog's label. To see what really ran, watch the NPU or GPU graph in Task Manager.

On this project's test PC, which has neither, `hardware` lists nothing. Setting one up has **not** been tested.

## Use it

```powershell
$model = 'qwen3.5-2b-text-generic-cpu:1'
./run.ps1 summarize sample.txt --model $model
./run.ps1 ask 'When does the gate open?' --folder . --model $model
./run.ps1 chat --model $model
```

- **Summaries:** long text is split into parts of up to 600 characters, with one summary for each. If any part fails you get no summary, so nothing goes missing quietly. The app then compares each sentence containing words like "not", "if" and "unless" with the summary, and lists the ones that look changed or missing.
- **Document answers:** the app finds up to four matching passages in the `.txt` and `.md` files directly inside the folder, by keyword. It shows the passage the model cited. If nothing matches or no passage is cited, it says so.
- **Chat:** it remembers up to eight turns while it is open and saves nothing.

Ctrl+C cancels. Exit codes: 0 finished, 2 wrong options or file, 3 model unknown or not downloaded, 4 failed or cut off, 5 GPU or NPU setup failed, 130 cancelled.

## Before you rely on it

- Small models make mistakes. Compare every summary and answer with the original.
- A cited passage shows where to look. It does not prove the answer is right.
- With a downloaded model the app works offline, but it still tries to reach Microsoft for the model catalog.
- Anyone who can run the app can ask about every file in the folder you give it.

To compare models on your own notes, run this from the toolkit checkout:

```powershell
./lait evaluate summarize --project PATH --model MODEL --other MODEL --notes FOLDER --run-local
```

Add `--hardware NAME` to compare GPU or NPU models.

## What was tested

23 December 2026, one Windows x64 virtual machine, CPU only, `qwen3.5-2b-text-generic-cpu:1`. An AI assistant wrote the inputs and judged the results.

- **Document answers:** six questions about two short files. All three answerable ones were right with the right source, and the other three were declined.
- **Chat:** it remembered a name until `/clear`.
- **Short notes:** 19 of [20 tricky notes](https://github.com/kim-fung/local-ai-toolkit/tree/main/examples/foundry-local-starter/summary-test) passed the text checks. The other one turned "if the council pays half" into "council pays half", and the app flagged it. `qwen2.5-0.5b-instruct-generic-cpu:4` passed 13.
- **Longer notes:** two dense notes of about 1,650 characters were kept back until the instructions were final. Compared with the earlier instructions:

| | Earlier | Now |
|---|---:|---:|
| Wrong statements | 3 | 2, both flagged by the app |
| Facts left out | about 17 | about 5 |
| Length compared with the original | 74% | 75% |

- **Still a problem:** the flagging is a simple word check. It missed a dropped "weather permitting", and a summary that said Ruth had "no time for grandchildren" when they were why she was busy. Small talk is often kept, so dense or chatty text does not get much shorter.

On 30 December 2026, `catalog` listed 37 chat models, all for the CPU. No GPU or NPU was tested.

## Arm64

On a Windows on Arm PC, `./build.ps1` builds for Arm64. From an x64 PC, use `./build.ps1 -Architecture arm64`. That build has never been run on an Arm PC.