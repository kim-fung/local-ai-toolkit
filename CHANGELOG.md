# Changelog

## Unreleased

**Use a model you already have**

- Create an app for a model already on your PC with `./lait models use --id ID --destination PATH`. It works for models from Ollama, LM Studio and Foundry Local, and the app is already set to that model. `./run.ps1 check` in the new app sends one short message to show that the model runs.
- Add a small starter for Ollama and LM Studio, `server`, with no packages. It was tested with a real model in both.
- Redesign [Local AI Explorer](examples/local-ai-explorer/README.md) around the same steps: find a model, try it, check the result and take the code. It now has five pages instead of eleven, and light and dark themes.
- Try Ollama and LM Studio models in Explorer, not only Foundry Local ones. Words such as "unless" and "not" are highlighted in the sentences to check.
- Compare two models on the same text in Explorer, side by side, each with its own sentences to check.
- Test one or two models in Explorer with your own examples. Paste up to 20 texts with the values you expect from a spreadsheet, and see how many matched and which did not.
- Find up to five fields in a text in Explorer, such as a name and a date. Each value is shown with its sentence, or marked if the text does not have it. [FieldCheck.cs](src/FieldCheck/FieldCheck.cs) does the same in your app.
- Try your own instruction on your text in Explorer, with one model or two side by side.
- Copy code from Explorer that does what you just tried, with the same instruction and check.
- Ask for the port in Explorer when Ollama or LM Studio does not answer, and use it in the code to copy. LM Studio Bionic can use another port than LM Studio.
- Give Foundry Local models more room to answer, in Explorer and in `LocalFoundry.cs`: 2,048 tokens instead of 512, or 256 for a summary in Explorer. A model with less room gets a lower limit. Models that think first could run out before they answered, and Explorer now says when there was no answer yet.
- Say how long a text can be when Ollama or LM Studio refuses it for being too long. Before, the message was only "The server answered 400".
- Refuse an answer when Ollama probably dropped the start of a long text, in Explorer and in the C# and JavaScript code. Before, the model could answer from the rest without a warning.
- Add next steps for a wrong or slow answer, and for a PC with no model that Explorer can run.
- Show the next command for each model in `./lait models installed --inspect`.
- Remove Explorer's Examples page, with its word search, pictures and three optional models. `./lait demo` still searches text without a model, and the separate samples for [searching by meaning](examples/knowledge-explorer/README.md) and [describing pictures](examples/local-caption/README.md) stay.
- Remove Explorer's Playground, Qwen chat, Developer and Performance pages, its report export and the manual mode switch. [Beta 6](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/local-ai-explorer) still has them.
- Rewrite the README and website. They start with the models you have, then compare other ways to run AI on Windows, including Foundry Local, Windows ML and Windows AI APIs.

**Fixes to the model list**

- Find models saved by apps built with the Foundry Local SDK. Each app has its own folder, and the list missed them.
- Give two copies of one Foundry Local model different IDs, ending in `@1` and `@2`.
- Notice when part of a split GGUF model is missing.
- Stop suggesting chat code for search, ranking and speech models.
- Explain how to remove a Foundry Local model without naming a command that may not be installed.

**Fixes to summaries and comparisons**

- Point at more likely mistakes in a summary, such as "if" in place of "unless", and numbers, days and months that are not in your text. It compares English words only, so it still misses mistakes such as swapped names.
- Keep your notes, summaries and file names out of `./lait evaluate summarize` reports. Add `--show-text` to include them.

**Fixes to apps you create or change**

- Build and run a created app after you edit it. Only `./lait validate` still compares it with the original.
- Make the .NET starter an ordinary project that Visual Studio and `./lait add` can open.
- Say which folder is missing when you create an app in a folder that does not exist.
- Name the model LM Studio used when it is not the one you asked for, and accept its fuller name for the same model.
- Refuse to add Foundry Local code to a project that already has `LocalFoundry.cs`.
- Stop the C# and JavaScript code for Ollama and LM Studio after 10 minutes, and refuse replies over 4 MB.

**Fewer examples and guides**

- Move 27 older examples, the tutorials and several guides out of the project. [The archive](ARCHIVE.md) links to each one in beta 6.
- `examples run assistant`, `examples run studio`, `examples run documents`, `evaluate retrieval`, `evaluate generation`, `benchmark` and `benchmark local` now only say where the archived example is, and exit with 2.
- Rewrite the [comparison guide](docs/providers.md) in plain language.

**Other changes**

- Build [Local AI Explorer](examples/local-ai-explorer/README.md) with the .NET 10 or .NET 11 SDK. The app is now built in `bin/Release/app`. Its MiniLM, MobileNet and ViT-GPT-2 examples still need .NET SDK 11.0.101.
- Test the C# and JavaScript code for Ollama and LM Studio with the real apps for the first time: Ollama 0.40.26 and LM Studio's background app 0.1.6.
- Fix a wrong answer from LM Studio. If you choose a model that cannot chat, such as an embedding model, LM Studio replies with whichever model is loaded. The code now stops with an error. To update an existing app, replace its `LocalServer.cs` or `local-server.mjs`.
- Stop `src/test.ps1` from adding a folder to your Windows PATH. If you ran it before, you can remove the entry ending in `src/.local\.dotnet\tools`.

## 1.0.0-beta.6 - source beta

- List the models already saved on your PC by Foundry Local, LM Studio, Ollama, Hugging Face and llama.cpp with `./lait models installed --inspect`. It is read-only, and `--duplicates` finds copies that waste space.
- Show how to use one of them in your app with `./lait models use`, including C# and JavaScript code for Ollama and LM Studio. That code has only been tested with a made-up server. [How it works](docs/cli.md#find-models-already-on-this-pc).
- Add a **My models** page to [Local AI Explorer](examples/local-ai-explorer/README.md#find-the-models-on-this-pc) with the same list, duplicate check and code. The old Models page is now called **Model check**.
- Let coding agents see the models on your PC, without folder paths, using `list_installed_models` and `use_installed_model` in the [MCP server](mcp/README.md#tools).
- Support .NET 10 as well as .NET 11 in the app from `./lait new summarize`, the Windows ML and short Foundry Local samples, the `lait` .NET tool and the MCP server. With the .NET 10 SDK, the MCP server is built in `mcp/bin/Release/net10.0`, so use that path in your agent's settings. Building Local AI Explorer still needs .NET 11, and its ZIP includes .NET.
- Test on a real [Snapdragon PC](templates/foundry/README.md#on-a-snapdragon-pc) for the first time. The Windows ML sample and the Foundry Local app both ran natively on Arm64 and used the NPU. The NPU language model made more mistakes than the CPU one.
- Fix a downloaded NPU model that could not be found without internet. It now works on a Snapdragon NPU with Wi-Fi off. To update an existing app, replace its `LocalFoundry.cs`.
- Say when a summary is no shorter than the original, and that a small model can miss an answer that is there.
- Let you pipe text into `./run.ps1 chat`, show when Windows ML hardware support is prepared, and let the project's tests run without .NET 8 build files.

## 1.0.0-beta.5 - source beta

- List the chat models Foundry Local offers your PC, with size, license and CPU, GPU or NPU, using `catalog` in the app from `./lait new summarize`.
- Add `hardware` and `--hardware NAME` to the same app, to set up and use a GPU or NPU. `./lait evaluate summarize` accepts it too. Not yet tested on a real GPU or NPU.
- Add `--install` and `--strict` to the [Windows ML hardware sample](examples/windows-ml-providers/README.md): offer to install missing GPU or NPU support, and refuse to run quietly on the CPU.
- Build the Windows ML and short Foundry Local samples for Arm64 on a Windows on Arm PC. Neither has been run there yet.
- Make Foundry Local summaries more reliable in the app from `./lait new summarize` and in Explorer. On two unseen notes, facts left out fell from about 17 to 5. Sentences that look changed or missing are now flagged. [Results and limits](templates/foundry/README.md#what-was-tested).
- Show a model's size and license in the short [Foundry Local starter](examples/foundry-local-starter/README.md) before a download.
- Redesign Local AI Explorer with a Windows 11 look, a new logo and a clearer home page.
- Add a [website](site/index.html). The offline guide moved to [docs/guide](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/guide/index.html).
- Run a set of [tests on GitHub](docs/maintainers/github-tests.md) for pull requests and pushes to `main`, including the MCP server.

## 1.0.0-beta.4 - source beta

- Add a working [Foundry Local app](docs/starters.md#generate-a-foundry-local-app): `./lait new summarize` creates one with summaries, chat and answers from your documents. It shows a model's size and license before a download, splits longer text, and lists sentences to check for mistakes.
- Add `--provider foundry` to put the same code in an existing .NET app, with a preview and undo.
- Add `./lait evaluate summarize` to compare one or two models on 20 tricky notes or your own.
- Extend [Local AI Explorer](examples/local-ai-explorer/README.md) with Foundry Local summaries and chat, a model storage page, a check of what your PC can run, and your own pictures. You can also make an unsigned ZIP that includes .NET.
- Add a read-only [MCP server](mcp/README.md) so coding agents can look up models and preview changes.
- Add scripts that [pack `lait` as a .NET tool](docs/compiled-cli.md#install-as-a-net-tool). It is not on NuGet.org.
- [Feature eight examples](examples/README.md) and group the rest as experiments. Every example now says how far it was tested.
- Draft [GitHub tests](docs/maintainers/github-tests.md). They are not turned on.
- Record the Foundry Local starter summarizing with its internet access blocked, using a model already downloaded. The SDK still tries to connect.

## 1.0.0-beta.3 - source beta

- Add a [Foundry Local starter](examples/foundry-local-starter/README.md) that summarizes a text file on the CPU, with opt-in model download.
- Add 20 tricky notes for testing summary models, and publish the results: 16 of 20 fully right with a 2B model, 6 of 20 with a 0.5B model.
- Add a [Windows ML hardware sample](examples/windows-ml-providers/README.md) that tests an NPU or GPU in a separate process and falls back to the CPU.
- Record GitHub Copilot CLI loading all three skills from ordinary requests.
- Fix README and starter steps where a newcomer could get stuck. The package preview now exits 0.
- Check the compiled launcher and generated starter versions before a release. Show how to use a starter folder with spaces in its name.
- Move maintainer records to [docs/maintainers](docs/maintainers/README.md).

## 1.0.0-beta.2 - source beta

- Rewrite the [README](README.md) around developer tasks, list every product and skill, and cover Windows ML, Foundry Local and Windows AI APIs.
- Adopt a new project mark and social preview.
- Add `examples/winui-local-ai/get-feed.ps1`, an opt-in download of the pinned Explorer packages that checks size and SHA-256.
- Record a real Foundry Local CPU run. Its [fact checks failed](examples/foundry-local-notes/README.md#observed-run-22-december-2026) with the small test model.
- Show a real Explorer search result in the README and offline guide.

## 1.0.0-beta.1 — source beta

- **Breaking:** use `./lait` or `./local-ai-toolkit`. Older launchers are retired. Skill IDs, history paths, environment variables, JSON schemas, namespaces and project markers changed. [Migrate manually](docs/upgrade.md#existing-checkouts-and-skills) with a separate checkout.

- Prepare a source-only beta for Windows x64. Start with the [offline demo](README.md#try-offline-search-without-a-model), [edit a .NET search starter](docs/starters.md) or [review a search integration](docs/integration.md).
- The Electron starter waits for desktop exit and rejects chat model names marked `remote` or `cloud`. The .NET vision example includes a reproducible red test image.
- The Windows ML and Foundry guides separate setup from request handling. The cached Qwen example uses an explicit scanner for its limited ASCII fixtures.
- Treat the version as a candidate identifier. Distribution remains subject to [review and approval](docs/distribution.md).

## 0.99.0-preview.1

- Start with [offline search](README.md#try-offline-search-without-a-model), edit a .NET starter and check a real miss. Search results stay tied to original notices.
- Rebuild the generated .NET console after editing its source. The runner checks the source and DLL against the last successful build before reuse.
- Check `minilm-avx2.onnx` with `./lait models verify --model compact --path FILE`. Verify its shared vocabulary and processor requirements separately.
- Compare generated files with a new checkout before upgrading. Validation recognizes the 0.89 launcher and keeps older inputs out of automatic execution.
- Review the [package license evidence](docs/package-licenses.md) separately from the files actually shipped. Publication remains blocked.
- Compose cancellable asynchronous embeddings with [.NET passage search](docs/components.md). Search rechecks current access before encoding each passage and before returning a match.
- Review the previous revision’s catalog binding separately from active model integrity in the [model lifecycle example](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/model-lifecycle/README.md).
- Check receipt text line by line with the [OCR guide](plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ai-apis.md). See [binding evidence](docs/maintainers/binding-checks.md) for the exact compilation scope.
- Use the [offline field guide](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/guide/index.html) in light or dark mode. Read failure counts separately from pass counts.
- Explorer now asks before clearing a whole session. Cancel an active operation without deleting previous results, then use Privacy & settings if you also want to clear the session.

## 0.89.0-preview.1

- Choose a setup goal from the [CLI](docs/cli.md) before installing tools or building a starter.
- Identify projects with the 0.79 launcher when comparing a generated starter with the current checkout.
- Copy a preview command separately from the full guide on [Explorer’s Developer page](examples/local-ai-explorer/README.md).
- Rehearse standalone archive installation in a disposable project and check [locked dependency versions](docs/maintainers/notice-inventory.md) before reviewing notices.
- In the [Node search example](examples/node-semantic/README.md), review a candidate passage and explicitly choose a supported field. The example rechecks access before displaying the source and quote.

## 0.79.0-preview.1

- Follow the [quick start](README.md#try-offline-search-without-a-model) to run a keyword search, then choose a project skill, an app integration or Local AI Explorer.
- Keep all three Knowledge inputs inside the Explorer window when navigating or resizing.
- Recognize the 0.69 starter launcher during validation. Keep the original project and compare it with a freshly generated copy before upgrading.
- Check a [managed skill change](docs/project-manager.md) against its reviewed preview with `--apply --expected-plan ID`. Earlier `--apply` commands remain available without that comparison.
- Compare [ranked passages and reviewed quotes](examples/node-semantic/README.md) on a small local catalog. The optional filter can decline valid paraphrases; the existing search defaults are unchanged.
- Review the [distribution inventory](docs/distribution.md) and [permissions](SECURITY.md) before sharing or running a copy.

## 0.69.0-preview.1

- Try the [offline demo](README.md#try-offline-search-without-a-model), then preview a .NET search project. Search starters now require all terms in a single notice, including short terms.
- Choose [managed or manual installation](docs/install.md). Managed editor routes share the Copilot project folder. Review older starter files before upgrading.
- Copy the [source libraries](docs/components.md) with their declared dependencies. JavaScript keyword search now matches both lowercase forms of Greek sigma. Undo still recognizes the previous unmodified adapter.
- Check [model evidence](docs/catalog.md) separately from runtime readiness. A cached model alone cannot establish zero-network startup.
- Review the [WinUI prerequisites](examples/winui-local-ai/README.md) before building and check [distribution restrictions](docs/distribution.md) before sharing.

## 0.59.0-preview.1

- Start with a model-free keyword search and compare the actual output with the [quick start](README.md#try-offline-search-without-a-model).
- Try the [.NET and JavaScript readers](docs/components.md) for bounded search that rechecks access and returns the whole matching passage. These are source-level preview APIs. Existing single-file adapters remain available.
- Check local model packs and review runtime options before starting an inference workload. File integrity and runtime execution are separate checks.
- Compare activity in Local AI Explorer and use the offline guide to choose a working example.
- Keep caption suggestions separate from saved text. The manual fallback requires an explicit unavailable result and current permission.

## 0.49.0-preview.1

Preview release under the [MIT License](LICENSE).

- Coding agent skills for planning, verifying and migrating local AI features.
- A PowerShell CLI with a model-free keyword demo, project previews and local model file verification.
- Reversible search and feature adapters for existing .NET and Node projects.
- WinUI 3, .NET and Electron starters.
- Sample applications, including Local AI Explorer, tutorials and an offline guide.

See [compatibility](docs/compatibility.md) for what has been checked and [scope and limitations](ROADMAP.md) before relying on a feature. If you customized a generated project or integration, keep your copy and review a fresh preview before updating it.
