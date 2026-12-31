# Local AI Toolkit roadmap

This is not a schedule or a promise.

## What this is for

**Help developers build Windows apps with AI that runs on the PC.** The easiest way in is [a model you already have](README.md#use-a-model-you-already-have). From there, we want to make it easy to try [other options](README.md#ways-to-run-ai-on-windows), including Foundry Local, Windows ML and Windows AI APIs, and to see which one works best for your app. No option is the default answer. We publish results even when they are poor.

## Next

1. Three to five developers who have not seen the project create an app on their own PCs. We fix what stops them.
2. A first real run of the [Windows AI APIs code](examples/windows-ai-operations/README.md) on a Copilot+ PC, starting with reading text in a picture. It stays experimental until then.
3. Windows ML runs on Intel and AMD NPUs. If you have one, [please try it](examples/windows-ml-providers/README.md).
4. Fewer examples and guides, so the useful ones are easier to find.

What we learn from those developers decides what comes after. Two ideas are waiting: one report that compares Foundry Local, Ollama and LM Studio on your own notes, and an example with `Microsoft.Extensions.AI`.

Not planned: more Explorer pages, a bigger model catalog, or our own way to run models.

## Limitations

- This is a preview. Interfaces and generated output can change.
- Models, runtimes and datasets are not bundled and have their own terms.
- Support differs by operation and target. Installed delivery, disconnected use, Arm64, GPU and NPU behavior are not broadly verified. See [compatibility](docs/compatibility.md).
- Small sample checks are not accuracy estimates. Search can return a related passage that does not answer the question, and transcription or captions can be wrong.
- A skill appearing in a coding agent does not prove it was loaded or that its advice is correct.

## Before a stable release

- People outside the project have finished the main path, and what stopped them is fixed.
- Someone has edited an app the toolkit created, upgraded, and lost nothing.
- Every claim about hardware or quality says who tested it and on what.
- License notices are reviewed for everything a release includes.

Tell us where you got stuck in [Discussions](https://github.com/kim-fung/local-ai-toolkit/discussions). For a reproducible problem, [open an issue](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose) with fictional inputs. Follow [Security](SECURITY.md) for anything sensitive.
