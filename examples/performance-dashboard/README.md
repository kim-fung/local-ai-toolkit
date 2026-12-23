# Offline MiniLM performance lab

**Experiment.** See [all examples](../README.md).

Open `index.html` directly in a modern browser with JavaScript enabled. Keep this folder together. No install, server, model access or device inspection. The initial view uses a validated copy of [the recorded worker rows](../inference-bench/workers.txt), not the streaming lab's synthetic fixture.

1. Choose a warm input length and concurrency limit. Compare the two exports on the same row. Each line runs from zero to the larger maximum for that metric. End marks span the four worker values; a single mark represents a single value.
2. Switch to a numbered pair to check how much of a difference persists between adjacent workers. Check observed concurrency before interpreting throughput. Cold time and memory belong to the whole worker, not a warm case.
3. For example, inspect Compact throughput at 10 tokens and limit two: the saved workers span 513.05–713.37 requests/s. A single observation hides this spread. These are descriptive ranges, not error bounds or release criteria. See [measurement boundaries and limitations](../inference-bench/README.md).

## Reproduce an import

Use **Open worker file** with `../inference-bench/workers.txt` to reproduce the initial numbers, or select an approved local UTF-8 text report from the same benchmark protocol. Supply only the 48 `pair=` rows in original execution order (64 KiB maximum). Never select raw logs, private inputs or paths to synced or remote files. Do not combine runs. The dashboard reads the selected file in memory, validates all eight worker blocks and checks warm percentiles against sorted samples. It cannot authenticate results. Invalid input leaves the current comparison intact. Restore the recorded run or reload to discard imported results.

## Maintainer check

From the repository root, `node examples/performance-dashboard/test.cjs` tests the parser and verifies the bundled snapshot against the committed input. After a reviewed benchmark update, reconcile the pinned ranges, environment and documentation, then run the same command with `--refresh` to rebuild `recorded.js` from that fixed path. Never embed local reports.
