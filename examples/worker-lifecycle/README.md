# Recover from slow local model startup

**Experiment.** See [all examples](../README.md).

Run `node --test examples/worker-lifecycle/session.test.mjs` with a current Node.js runtime. No model, listener or external service is involved.

When a user selects another item, an old shared startup promise can prevent all future checks. Starting unlimited workers instead can exhaust memory. This example gives each window a bounded number of worker slots. A newer request cancels the older wait, gets its own slot if available and can publish independently. Clear on edits, navigation or revocation. Close destroys the session logically. Always render the current `snapshot()`; an individual request returns only a status.

`open(signal)` must resolve to a distinct `{ run(input, signal), dispose() }` handle or clean up partial allocations before rejecting. `run` must stay asynchronous, return a validated nonempty string and settle only after native work drains. A failed disposal quarantines the slot. Keep manual operation available for `busy`, `unavailable` and `timeout`. Never replay work automatically. For a shared model cache, issue a separate lease per request and enforce an additional process-wide memory limit.

The [timers](https://nodejs.org/api/timers.html) release callers only when the event loop can run. They cannot interrupt a blocking native call or prove termination. A permanently hung worker still occupies a slot. Process supervision and real resource limits require separate integration tests.
