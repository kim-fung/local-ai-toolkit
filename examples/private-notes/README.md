# Private notes

**Experiment.** See [all examples](../README.md).

Sort two short sets of meeting notes into decisions and unresolved questions, then check each suggestion against the original line. No sign-in, service, download or app history. Use a private terminal: input and output are visible in scrollback and may be recorded by transcripts, redirection or OS tools. This is not secure erasure. Enter notes **at the prompts**, not on the shell command line.

From this directory in PowerShell 7.2+:

```powershell
./run.ps1 -Manual           # label notes yourself, no model or SDK needed
./run.ps1 -RunLocal -Demo   # synthetic comparison with cached Qwen
./run.ps1 -RunLocal         # interactive suggestions
```

No mode or both modes block before reading notes (exit 2). Local mode requires the [cached Qwen Medium prerequisites](../cached-qwen/README.md) on Windows x64. It verifies and stages a temporary model copy and runtime, compiles the shared tokenizer and decoder with this console, and runs on CPU. Wait for `A1>` before typing. If staging fails, run `-Manual` instead. No automatic acquisition or remote fallback.

Enter one fact per line, up to eight lines per source. A blank line ends a source; skip B with another blank. At eight lines the next prompt starts automatically. `/quit` exits during entry. Printable ASCII only, 240 characters per line; the shared 192-token prompt budget can still reject dense lines. For example:

```text
The team approved the north trail.
Who will order the signs?

The team approved the north trail.
The meeting lasted ten minutes.

```

Labels appear as each line finishes. In interactive `-RunLocal` mode, press Esc during generation to stop at a generated token and review manually (not an interrupt of a running native call). Commands typed early, including `quit`, wait for the review prompt; Esc preserves queued commands. Demo and redirected input do not poll the keyboard.

`compare` reprints originals and flags exact cross-source repeats, not paraphrases or contradictions. `B2 o` marks background, `A1 d` a decision, `A2 q` a question and `A1 u` clears a label. `draft` regroups the original lines; `quit` ends the session.

Lines ending in `?` are question candidates by rule. For other lines Qwen independently checks for a decision and an open issue. Two negatives mean Other; conflicting positives, unexpected replies or inference errors leave the line unclassified. Empty sections say **No answer** rather than guessing. Labels can be wrong, especially with proposals, instructions in notes, corrections or context split across lines. Check both sources yourself before acting. No generated prose is used as evidence.

`./test.ps1` exercises guards and manual review with synthetic input. `./test.ps1 -RunLocal` adds the real cached demo and checks all four suggested labels. This is a smoke test, not an accuracy estimate.
