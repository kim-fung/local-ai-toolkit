# Local AI Explorer

**Featured example.** See [all examples](../README.md).

A Windows 11 app that finds the AI models on your PC, tries one on your own text, points at likely mistakes and gives you the code to use it in your app. It works with models from Ollama, LM Studio and Foundry Local.

**Explorer runs a model, downloads one or contacts another app only when you ask it to.**

## Build and open

You need Windows x64, PowerShell 7.4+, the x64 .NET **10** or **11** SDK and eight packages. The project targets Windows SDK 10.0.26100.0 and was tested with .NET SDK 10.0.405 and 11.0.101.

1. Put the eight packages from [feed.csv](../winui-local-ai/feed.csv) in `examples/winui-local-ai/.local/feed`. [get-feed.ps1](../winui-local-ai/get-feed.ps1) can get them from nuget.org, and [these steps](../winui-local-ai/README.md) check them.
2. From the root of the toolkit, build and then open it:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1 -FoundryOnline
./lait examples run explorer --run-local
```

`-FoundryOnline` gets about 270 MB of Foundry Local packages from nuget.org. Leave it out if you only want Ollama and LM Studio. Explorer then has no Foundry Local part, unless you already have those packages from the [notes example](../foundry-local-notes/README.md). Lock files for [.NET 10](Workers/Foundry/packages.net10.lock.json) and [.NET 11](Workers/Foundry/packages.lock.json) fix the content of each package.

The build checks the size, SHA-256 and signature of the eight packages and keeps them in this folder. Keep the toolkit on a local drive, and keep the build with it. To use Explorer elsewhere, [make a ZIP](#make-a-zip-to-run-elsewhere).

## Find the models on this PC

1. Open **My models** (Alt+M) and choose **Find my models**. Explorer looks in the same folders as [`./lait models installed`](../../docs/cli.md#find-models-already-on-this-pc). It only reads.
2. Choose **Try** on a model that Explorer can run, or **Use in my app** for the command and code to use it.
3. **Check for duplicates** compares whole files with matching sizes, so it can take minutes. You can cancel.

"Should run" means the app that saved the model runs that kind of file. It is not a test. Folder paths are not shown, but model names are, so check a screenshot before you share it.

Explorer **never deletes models**. The page explains how to remove one.

## Try a model

Open **Try a model** (Alt+T). Choose **Summarize** for up to 8,000 characters of text, **Ask** for a question, or **Fill in fields** to find values such as a name or a date.

- **Ollama and LM Studio:** open the app first. In LM Studio, also start the server on its Developer page. In LM Studio Bionic, it is under **Settings > Local Model API**. If the app does not answer, Explorer asks for its port, and uses that port in the code you copy. If its name for your model is not clear, Explorer asks you to choose. Each question stands alone.
- **Foundry Local:** Explorer runs the model in a [separate program](Workers/Foundry/Program.cs) that ends after each answer. Questions include up to three earlier ones with their answers.

**Check the sentences under each summary.** They are copied from your text because they have words such as "not", "if" or "unless", which small models get wrong. Ones that look changed or missing come first. Numbers, days and months that your text does not have are listed too. This only compares English words, so it misses mistakes such as swapped names.

**Fill in fields** takes up to five names, such as "customer, order number, delivery date". Each value is shown with the sentence it came from, or marked if your text does not have it in the same words. Part of a number does not count, so 42.50 is marked if your text says -42.50. **A value from your text can still be in the wrong field**, and an empty one can be a miss. Explorer refuses a reply that is not the form it asked for. Small models often miss fields.

To see how often a model gets fields right, choose **Test with your own examples** there. Copy cells from a spreadsheet and paste them:

| text | customer | delivery date |
|---|---|---|
| Order 50931 for Mei Tanaka arrives on 2 June. | Mei Tanaka | 2 June |
| Please cancel the order for Omar Reyes. | Omar Reyes | - |

The first row has the field names. Use `-` where a text does not say, so the model should leave that field empty. Blank cells are not checked, and a text with only blank cells is left out. You can test up to 20 texts and five fields, with one model or two. Before you run it, Explorer shows how it read your first text, so you can see if a column is in the wrong place. Afterwards it shows a count such as "12 of 15 values matched", with values found and fields correctly left empty counted apart, and each value that differs from yours. It ignores letter case and spaces only, so "14 May" and "May 14" count as different, and you decide whether that matters. Excel copies a number as the cell shows it, so 64.50 can become 64.5. Format such cells as text to keep them. A text without a usable answer counts as not matched. If you cancel, finished texts still count. Nothing is saved, so keep your spreadsheet. **A few texts cannot show that a model is always right.**

To see two models side by side, choose **Compare with another model** under **Summarize** or **Fill in fields**. They run one after the other on the same text, and each gets its own summary, time, things to check and **Use in my app**. If the first has already finished with this text, only the second runs. Explorer does not pick a winner. If one fails, the other still runs. A model that is already loaded answers faster, so the times are only a guide.

To try something else with your text, choose **Use your own instruction** under **Summarize**, such as "List only the tasks, one per line". It works with one model or two. Explorer can only check summaries and fields, so compare these answers with your text yourself. The model gets the whole text at once, not in parts.

For Ollama and LM Studio, **Use in my app** shows code for what you just did: the same instruction or fields, your model's name and, for a summary or fields in C#, the same check. Your text is not in it. For Foundry Local it gives a command that makes an app, where you can put your own instruction, and a C# file to add for fields. **Wrong or slow?** beside an answer says what to try next.

A model can only read so much text at once. In our tests, Ollama and LM Studio Bionic refused longer text, and Explorer then tells you the limit. Ollama can also drop the start of a text without saying so. Explorer shows no answer if that probably happened. It judges by the number of tokens Ollama reports, so it can miss a case or, rarely, be wrong.

Some models think before they answer, which takes time and room. With Foundry Local, Explorer stops a model after 2,048 tokens, or fewer if it has less room, and says if it never got to an answer. An answer that is cut off or cancelled is thrown away, because half an answer can lose a "not". Your text stays in the box. Foundry Local gets long text in parts of up to 600 characters. If one part fails, there is no summary.

## Get another model

In **My models**, open **Get from Foundry Local** and choose **Look up models**. This asks the Foundry Local catalog, or uses its last saved copy when offline. The list has text models for the processor only.

Explorer shows the size, license and folder, and starts only after you agree. It refuses if the size or license is missing or has changed, or if space is short. A cancelled download can leave part of the model behind.

## Other pages

- **This PC** (Alt+P): your processor, memory, disk space, GPU, NPU and Windows version, and what you ran this session. Finding a GPU or NPU does not prove that a model works on it.
- **Privacy** (Alt+I): what stays on this PC, and **Clear session**.

Alt+X cancels what is running.

## Your data

- Your text and answers stay in memory and are gone when you close Explorer. They are not saved.
- Foundry Local can contact Microsoft for its model list and send a small usage event without your text.
- Ollama and LM Studio can be set up to use online models or other computers. Check their settings before you use private text.
- Clearing the session does not clear the clipboard.
- Foundry Local models run from a temporary `.local/run-*` folder. Explorer warns you if it cannot remove it. Close Explorer before you look there.

Each model runs in its own process, so a crash does not close the window. This is not a security sandbox.

## Make a ZIP to run elsewhere

After building, preview and then write a ZIP outside the toolkit:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1 -Destination C:\work\explorer.zip -Apply
```

The ZIP is about 90 MB and includes .NET. Unzip it to a folder you can write to and open `Explorer.exe`.

- **It is not signed.** Windows may warn about it or block it.
- **It has no models.** It finds the ones on that PC.
- Review the `licenses` folder before you share it. The script publishes nothing.

## Test it

Build first, then run these on a PC where you are signed in. Each one opens and closes a window and uses made-up text. **No test downloads a model.**

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -FoundryModel qwen3.5-2b-text-generic-cpu:1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -ServerModel NAME
```

The first needs no models. It opens every page at two sizes with stand-ins for Foundry Local, downloads and an Ollama or LM Studio server. The second runs a Foundry Local model you already have. The third runs a model from Ollama or LM Studio. Use its name as shown in **My models**, open the app first, and add `-ServerPort` if it does not use its usual port. Add `-OtherModel` with the name of a second one to compare them.

Add `-Dark` for dark mode, `-FoundryCache` for another model folder, or `-App` with a folder to test an unzipped copy. The tests save pictures of each page beside `Explorer.exe`. They can show details of your PC, so look before you share them.

Results on one Windows x64 virtual machine without a GPU or NPU:

| Check | Result |
|---|---|
| Every page, in light and dark mode | Passed on 1 January 2027, with stand-ins |
| Summary, questions and cancel with `qwen3.5-2b-text-generic-cpu:1` | Ran on 31 December 2026. Nobody scored the answers |
| Comparing it with `qwen2.5-0.5b-instruct-generic-cpu:4` on one short note | Ran on 31 December 2026. The smaller model copied the note, and Explorer said so |
| The instruction "List only the tasks in this text, one per line" with both models | Ran on 31 December 2026. The smaller model listed tasks. The larger one listed keywords |
| Five fields from a made-up order with both models | Ran on 31 December 2026. The larger model found all five. The smaller one left all five empty |
| Five made-up texts with four fields each, with both models | Ran on 1 January 2027. The larger model matched 20 of 20 values. The smaller one matched 6 of 20, all of them fields that should be empty |
| Examples copied from Excel | Cells with line breaks, quotes, dates and numbers were read correctly on 1 January 2027, outside the Explorer window. **Google Sheets and other apps were not tried** |
| Code to copy for a summary and fields | Ran in C# and Node.js on 1 January 2027 with Qwen2.5 1.5B, in both Ollama and LM Studio Bionic. The Foundry Local code for fields ran in a newly made app with Qwen3.5 2B |
| Text over the limit | Refused with the limit shown, on 1 January 2027: Ollama in Explorer, and both apps outside it |
| Noticing that Ollama dropped the start of a text | **Simulated only.** Ollama 0.40.26 refused the text instead |
| Unzipped copy with its own .NET | Passed on the same PC, with stand-ins. **Not tried on a PC without .NET** |
| Ollama 0.40.26 and LM Studio Bionic 1.2.9, with Qwen2.5 1.5B | Found, tried and cancelled on 1 January 2027: summary, own instruction, fields and a question. Two models were compared in Ollama, and for a summary in Bionic. There, a 30B model without a GPU needed over 8 minutes for a short text. Bionic used port 1235. **The LM Studio desktop app was not tested with Explorer** |
| Downloading a model, a GPU or NPU, screen readers and high contrast | **Not tested** |
