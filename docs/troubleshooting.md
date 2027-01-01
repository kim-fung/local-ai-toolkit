# Diagnose a local AI failure

Start with one synthetic input and the first step that differs from expectation. Record the build, OS, process architecture, package and model revisions, active settings, expected result and actual stage of failure. Use existing evidence and doubles first. Get scoped approval before inspecting a device, tracing, running live inference or changing setup. Keep private input, paths and raw logs out of the report.

## Ollama or LM Studio does not answer

These messages come from the app made by `./lait models use`. Explorer says the same in similar words.

| You see | Try this |
|---|---|
| "did not answer the way" | Another app may use that port. Check which port Ollama or LM Studio shows. If LM Studio asks for a key, turn that off, or add the key to your own code. |
| "did not answer on port" | Open Ollama. In LM Studio, start the server on the Developer page. In Bionic, it is under Settings > Local Model API. If the app shows another port, change `port` in `model.json`. |
| "does not list" the model | Run `./run.ps1 models` and copy the exact name to `model.json`. Ollama may be using another folder, or the model was removed. |
| "Choose one of these names" | The app could not match your model file to one of LM Studio's names. Put the right one in `model.json`. |
| "The server used ... instead" | LM Studio has another model loaded. Unload it there, then try again. |
| "No complete reply" or "No complete summary" | The server did not return a complete answer, so it was thrown away. Use shorter text or another model. |
| It takes minutes | The first answer includes loading the model. Run `check` again. If it is still slow, try a smaller model. |
| "longer than the model's limit" | The model can only read so much at once. Use shorter text, or raise the context length in Ollama or LM Studio, which needs more memory. |
| "probably dropped the start of the text" | Ollama reads only so much at once, often 4,096 tokens. Use shorter text, or raise the context length in its settings, which needs more memory. |
| The summary is wrong | `./run.ps1 sample` shows how one word, "unless" changed to "if", reverses the meaning. Compare the listed sentences with your text, and try a larger model. |

## The skill is listed but a guide is missing or outdated

1. Check which copy won. A standalone entry ends in `skills/local-ai-toolkit/SKILL.md`; look for a nested folder or a second plugin or project copy. [Both tested clients](maintainers/host-lifecycle.md) listed the skill with a missing guide.
2. From a trusted matching checkout, follow [folder verification](install.md#project-local-folders). Compare all files, including `references/selection.md`. A file count alone misses stale content.
3. Preserve edits outside discovery roots. Restore the complete reviewed folder, repeat verification and start a fresh session. Confirm the selected path and ask the agent to read the guide before retrying the original prompt.

## A generated answer looks correct but automation rejected it

Separate factual meaning from the exact output contract. In [the Qwen exercise](../examples/cached-qwen/README.md), `Maple` conveyed the word but failed the case-sensitive `MAPLE` request. One accurate summary also exceeded its sentence limit. Check completion, casing, length, negation and unsupported facts independently. Never pass generated output to an action handler without validation. Keep the user's original work and provide a review or manual path.

## Search gives an answer to every question

Test questions with no relevant document separately from answerable questions. [The larger search fixture](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/document-search/README.md) shows how an apparently strong first result can still be irrelevant. Inspect site-name overlap, duplicate records and the score margin. Select a cutoff on a separate calibration set. A more restrictive cutoff can reject correct results too. Check the active encoder and catalog with [the lifecycle example](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/model-lifecycle/README.md); never restore a stale catalog to fix relevance.

## The app uses the wrong provider

Follow one request from the saved preference through active flags, eligibility checks, adapter creation and the actual call. Compare with the [selection guide](../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/selection.md). If a working route was explicitly requested, identify the first override before proposing a switch.

**Replay:** In a double, make the selected provider unavailable. Count calls to each route. With mandatory acceleration, expect explicit unavailability and zero CPU retries. With local-only input, expect zero remote calls. For the [Electron example](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/electron-image-service/README.md), lose the worker after selection: expect `unavailable` and no second delivery of the image. Check actual hardware separately below.

## The model disappears after restart

Compare setup and launch accounts, exact model ID and revision, catalog entry, readable assets and any external weights. Separate a missing registration from missing bytes. In [Foundry Local notes](../examples/foundry-local-notes/README.md), a previous confirmation alone cannot authenticate the model.

**Replay:** Simulate interrupted registration, then a stale confirmation. Preserve the note and report the blocked stage. After separately approved repair, require a fresh disconnected launch under the intended account and check distinct facts for `garden` and `orbit`. Record native behavior as pending until observed.

## Acquisition was denied

Stop at the denied operation. Distinguish setup permission, registration, model acquisition and provider provisioning. Preserve input and offer manual work or an already approved route that meets the same policy. Keep repair separate from ordinary launch.

**Replay:** Start with an empty simulated cache, decline setup, then reopen. Assert zero acquisition attempts, zero remote submissions and an actionable unavailable state on both starts. Record the missing approval or IT-staged asset as a blocker. Follow the relevant [Foundry Local](../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/foundry-local.md) or [Windows ML](../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ml.md) setup guidance.

## x64 works but Arm64 fails to load

Compare the failing **process** architecture with its published runtime, native libraries, worker or sidecar and packaged graph assets. Check the installed relative paths against the release manifest. A graph can be present while its external data is absent.

**Replay:** In the [fleet exercise](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/deployment-preflight/README.md), `failed-update` should leave x64 eligible and block Arm64 on graph, assets, update space and rollback. These are fictional policies. Keep the prior complete bundle until the replacement loads, returns the expected output and survives an offline rollback on each target.

## OCR or captions fail only in the installed app

Check package identity in the process doing inference. For [Windows.Media.Ocr](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/desktop-ocr/README.md), keep manual entry available if identity is absent. With identity confirmed, check the requested language and image dimensions. For the [Windows AI caption adapter](../examples/windows-ai-operations/README.md), inspect the shipped manifest, runtime initialization and feature readiness independently.

**Replay:** Exercise each failed gate separately with doubles. Expect no inference after a failed prerequisite. For installed OCR acceptance, launch through the intended shortcut, compare a printed `12.50` with the result and try a blank receipt. Record any packaging change as a separate decision.

## Cancel causes disposed buffers, stale results or a stuck retry

Log request IDs and the order of cancellation, worker completion, disposal and publication. Invalidate the old request immediately. Keep borrowed input alive until the task settles and release capacity only after cleanup. Check ownership again when publishing.

**Replay:** [Hold A, select B](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/frameworks.md#reproduce-a-late-result), then complete A with success and again in a separate run with an error. Neither may change B. In desktop OCR, retry after A drains. In the [notes workflow](../examples/foundry-local-notes/README.md), count one unload per successful load and withhold the summary on cleanup failure.

## The NPU looks busy but the app is slow

1. **Check output first.** In the [RGB smoke test](../examples/windows-ml-smoke/README.md), `804000` should yield `RED` with scores `0.75, 0, -0.75`. A reversed result warrants checking channel order before timing.
2. **Establish placement.** Match the request and graph partitions to runtime traces. Separate CPU preprocessing from graph work. A requested provider or busy device leaves placement unknown. Report mixed execution when supported by the trace. See [evidence requirements](../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/proof.md).
3. **Compare equivalent work.** Hold input, quality and device constant. Compare the incumbent and permitted CPU baseline. Separate cold load from warm runs; include queueing, copies and rendering. For streaming, split first-token delay from throughput. Record failures and peak memory alongside latency. The [performance lab](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/performance-lab/README.md) uses synthetic timings.

Close each case in the [verification worksheet](../plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/references/verification.md) with **passed, failed, blocked or skipped**, the evidence level from the [matrix](compatibility.md), and the next unresolved check. A timeout is a failure; missing permission is a blocker.
