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

- **Ollama and LM Studio:** open the app first. In LM Studio, also start the server on its Developer page. If its name for your model is not clear, Explorer asks you to choose. Each question stands alone.
- **Foundry Local:** Explorer runs the model in a [separate program](Workers/Foundry/Program.cs) that ends after each answer. Questions include up to three earlier ones with their answers.

**Check the sentences under each summary.** They are copied from your text because they have words such as "not", "if" or "unless", which small models get wrong. Ones that look changed or missing come first. Numbers, days and months that your text does not have are listed too. This only compares English words, so it misses mistakes such as swapped names.

**Fill in fields** takes up to five names, such as "customer, order number, delivery date". Each value is shown with the sentence it came from, or marked if your text does not have it in the same words. Part of a number does not count, so 42.50 is marked if your text says -42.50. **A value from your text can still be in the wrong field**, and an empty one can be a miss. Explorer refuses a reply that is not the form it asked for. Small models often miss fields.

To see two models side by side, choose **Compare with another model** under **Summarize** or **Fill in fields**. They run one after the other on the same text, and each gets its own summary, time, things to check and **Use in my app**. Explorer does not pick a winner. If one fails, the other still runs. A model that is already loaded answers faster, so the times are only a guide.

To try something else with your text, choose **Use your own instruction** under **Summarize**, such as "List only the tasks, one per line". It works with one model or two. Explorer can only check summaries and fields, so compare these answers with your text yourself. The model gets the whole text at once, not in parts.

For Ollama and LM Studio, **Use in my app** shows code for what you just did: the same instruction or fields, your model's name and, for a summary or fields in C#, the same check. Your text is not in it. For Foundry Local it gives a command that makes an app, where you can put your own instruction, and a C# file to add for fields. **Wrong or slow?** beside an answer says what to try next.

Ollama drops the start of a text that is over its limit. Explorer shows no answer if that probably happened. It judges by the number of tokens Ollama reports, so it can miss a case or, rarely, be wrong. We have not checked what LM Studio does.

An answer that is cut off or cancelled is thrown away, because half an answer can lose a "not". Your text stays in the box. Foundry Local gets long text in parts of up to 600 characters. If one part fails, there is no summary.

## Get another model

In **My models**, open **Get from Foundry Local** and choose **Look up models**. This asks the Foundry Local catalog, or uses its last saved copy when offline. The list has text models for the processor only.

Explorer shows the size, license and folder, and starts only after you agree. It refuses if the size or license is missing or has changed, or if space is short. A cancelled download can leave part of the model behind.

## Other pages

- **Examples** (Alt+E): **Search text** finds words in your text with no model. **Pictures** shows a small drawing or your own picture. Both can also use [example models](#add-the-example-models).
- **This PC** (Alt+P): your processor, memory, disk space, GPU, NPU and Windows version, and what you ran this session. Finding a GPU or NPU does not prove that a model works on it.
- **Privacy** (Alt+I): what stays on this PC, and **Clear session**.

Alt+X cancels what is running.

## Your data

- Your text, pictures and answers stay in memory and are gone when you close Explorer. They are not saved.
- Foundry Local can contact Microsoft for its model list and send a small usage event without your text.
- Ollama and LM Studio can be set up to use online models or other computers. Check their settings before you use private text.
- Pictures and text files are only read, never changed.
- Clearing the session does not clear the clipboard.
- The example models use temporary copies in `.local/run-*` folders. Explorer warns you if it cannot remove them. Close Explorer before you look there.

Each model runs in its own process, so a crash does not close the window. This is not a security sandbox.

## Add the example models

The **Examples** page can run three small models. They are optional, run only from the source code and are not downloaded by Explorer. They also need .NET SDK 11.0.101 with runtime 11.0.1, and the cached packages checked by [ort-runtime.ps1](../ort-runtime.ps1).

| Model | Used for | Files | How to get them |
|---|---|---|---|
| MiniLM | Finding lines with a similar meaning | `minilm.onnx` and `vocab.txt` in `%TEMP%\local-ai-toolkit\models` | [`Retrieval` task](../pretrained/acquisition.md), about 91 MB |
| MobileNetV2 | Naming what is in a picture | `mobilenetv2-12.onnx` and `synset.txt` in the same folder | [`Vision` task](../pretrained/acquisition.md), about 14 MB |
| ViT-GPT-2 | Describing a picture | Six files in `examples/local-caption/.assets` | [Caption example](../local-caption/README.md), about 245 MB |

Explorer checks the files before each run and refuses ones it does not expect. MiniLM compares up to 128 pieces of text. A long line counts as several. Pictures can be JPEG, PNG, BMP, GIF or WebP, up to 25 MB and 60 million pixels. The models see only the middle square, at 224 x 224. They often get pictures wrong, and they do not read text in them.

## Make a ZIP to run elsewhere

After building, preview and then write a ZIP outside the toolkit:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1 -Destination C:\work\explorer.zip -Apply
```

The ZIP is about 90 MB and includes .NET. Unzip it to a folder you can write to and open `Explorer.exe`.

- **It is not signed.** Windows may warn about it or block it.
- **It has no models.** It finds the ones on that PC. The example models are off.
- Review the `licenses` folder before you share it. The script publishes nothing.

## Test it

Build first, then run these on a PC where you are signed in. Each one opens and closes a window and uses made-up text. **No test downloads a model.**

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -RunLocal
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -FoundryModel qwen3.5-2b-text-generic-cpu:1
```

The first needs no models. It opens every page at two sizes with stand-ins for Foundry Local, downloads and an Ollama or LM Studio server. The second adds the example models, and says so if one is missing. The third runs a Foundry Local model you already have. Add `-OtherModel` with the ID of a second one to compare them.

Add `-Dark` for dark mode, `-Picture C:\path\photo.jpg` to try your own picture, `-FoundryCache` for another model folder, or `-App` with a folder to test an unzipped copy. The tests save pictures of each page beside `Explorer.exe`. They can show details of your PC, so look before you share them.

Results on one Windows x64 virtual machine without a GPU or NPU:

| Check | Result |
|---|---|
| Every page, in light and dark mode | Passed on 31 December 2026, with stand-ins |
| Summary, questions and cancel with `qwen3.5-2b-text-generic-cpu:1` | Ran on 31 December 2026. Nobody scored the answers |
| Comparing it with `qwen2.5-0.5b-instruct-generic-cpu:4` on one short note | Ran on 31 December 2026. The smaller model copied the note, and Explorer said so |
| The instruction "List only the tasks in this text, one per line" with both models | Ran on 31 December 2026. The smaller model listed tasks. The larger one listed keywords |
| Five fields from a made-up order with both models | Ran on 31 December 2026. The larger model found all five. The smaller one left all five empty |
| Code to copy for a summary, a question and fields | Ran in C# and Node.js on 31 December 2026, against a made-up server. The Foundry Local code for fields ran in a newly made app with Qwen3.5 2B |
| Noticing that Ollama dropped the start of a text | **Simulated only**, based on how Ollama 0.40 works |
| MiniLM, MobileNet and ViT-GPT-2 on the built-in samples | Ran on 31 December 2026 |
| Unzipped copy with its own .NET | Passed on the same PC, with stand-ins. **Not tried on a PC without .NET** |
| Three pictures that come with Windows | Ran on 23 December 2026 in an earlier version. A lake got `lakeside`. Two abstract pictures got poor labels, such as `Windsor tie` for folded blue shapes |
| Ollama and LM Studio | **Simulated in Explorer.** The [same code](../../src/LocalServer/LocalServer.cs) was tested with both apps outside it |
| Downloading a model, a GPU or NPU, screen readers and high contrast | **Not tested** |
