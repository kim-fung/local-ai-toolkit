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

If you already have models from the Foundry Local command line, add `--cache "$env:USERPROFILE\.foundry\cache\models"` to each command, or put the model and folder in `model.json`:

```json
{ "model": "qwen3.5-2b-text-generic-cpu:1", "cache": "%USERPROFILE%\\.foundry\\cache\\models" }
```

Then `./run.ps1 check` sends one short message to it and shows the reply and time. `./lait models use` in the toolkit [does this for you](https://github.com/kim-fung/local-ai-toolkit/blob/main/docs/cli.md#create-an-app-for-a-model-you-have).

## Use a GPU or NPU

```powershell
./run.ps1 hardware                                           # what this PC is offered, downloads nothing
./run.ps1 catalog --hardware NAME                            # sets it up, then lists the models that can use it
./run.ps1 summarize sample.txt --model MODEL --hardware NAME
```

- **`--hardware NAME` is your yes.** The first time, it downloads support files from the hardware maker, under its license. Foundry Local does not give their size. On a Snapdragon PC the name should be `QNNExecutionProvider`.
- **Add it to every command that uses a GPU or NPU model.** Foundry Local forgets it when the app closes, and hides those models without it.
- **Pick a GPU or NPU model too.** `--hardware` does not move a CPU model to other hardware. `catalog` and `info` show what each model is made for. That is the catalog's label. To see what really ran, watch the NPU or GPU graph in Task Manager.

- **Check the license behind the link too.** On 31 December 2026 the catalog labeled one NPU model MIT, but the license it linked to was Apache 2.0.

This worked with an NPU on one [Snapdragon PC](#on-a-snapdragon-pc). GPUs have not been tested here.

## Use it

```powershell
$model = 'qwen3.5-2b-text-generic-cpu:1'
./run.ps1 summarize sample.txt --model $model
./run.ps1 ask 'When does the gate open?' --folder . --model $model
./run.ps1 chat --model $model
```

- **Summaries:** long text is split into parts of up to 600 characters, with one summary for each. If any part fails you get no summary, so nothing goes missing quietly. The app then lists sentences with words like "not", "if" and "unless" that look changed or missing, and any number, day or month your text does not have. This only compares words, in English.
- **Document answers:** the app finds up to four matching passages in the `.txt` and `.md` files directly inside the folder, by keyword. It shows the passage the model cited. If nothing matches or no passage is cited, it says so.
- **Chat:** it remembers up to eight turns while it is open and saves nothing.

Ctrl+C cancels. Exit codes: 0 finished, 2 wrong options or file, 3 model unknown or not downloaded, 4 failed or cut off, 5 GPU or NPU setup failed, 130 cancelled.

## Before you rely on it

- Small models make mistakes. Compare every summary and answer with the original.
- A cited passage shows where to look. It does not prove the answer is right.
- With a downloaded model the app works offline, but it still tries to reach Microsoft for the model catalog. That can add up to about 25 seconds, and prints connection errors you can ignore.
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

- **Still a problem:** the flagging is a simple word check. In this test it missed a dropped "weather permitting", which it now catches, and a summary that said Ruth had "no time for grandchildren" when they were why she was busy. Small talk is often kept, so dense or chatty text does not get much shorter.

On 30 December 2026, `catalog` listed 37 chat models, all for the CPU.

### On a Snapdragon PC

31 December 2026, beta 5 on a Surface Laptop with a Snapdragon X2 Elite and 64 GB of memory. An AI assistant ran the tests, scored the 20 short notes without seeing which model wrote each summary, and saved the scores before looking.

| | CPU: `qwen3.5-2b-text-generic-cpu:1` | NPU: `qwen2.5-1.5b-instruct-qnn-npu:3` |
|---|---:|---:|
| Right / minor problem / wrong | 15 / 4 / 1 | 9 / 5 / 6 |
| Passed the text checks | 19 of 20 | 14 of 20 |
| Middle time per note, with loading | 16.9 s | 15.1 s |
| Peak memory | 2,234 MB | 3,303 MB |

- **The NPU did real work.** Its use rose from 0% to 94% while the app wrote a long reply. The two models are different, so the times do not compare the hardware.
- **The NPU model was less reliable.** It copied `sample.txt` instead of shortening it, missed when the gate opens, and repeated one sentence 21 times in a list of 24. Choose by testing on your own text, not by hardware.
- **Scores depend on the reader.** The project's owner read ten of the hardest summaries and called all ten right. The assistant had called only one of them right.
- **It works offline since beta 6.** Foundry Local keeps one list of models, and it can be saved without NPU models. With Wi-Fi off and such a list, beta 5 could not find the NPU model it had already downloaded. The app now also looks in the model folder. In the same test it answered in chat and ran a summary, which again copied the note, and Windows showed it using the NPU. The CPU model worked offline too.

## Arm64

On a Windows on Arm PC, `./build.ps1` builds for Arm64. From an x64 PC, use `./build.ps1 -Architecture arm64`. It ran natively on one [Snapdragon PC](#on-a-snapdragon-pc).