# Recover from slow local model startup

Run `node --test examples/worker-lifecycle/session.test.mjs` with a current Node.js runtime. No model, listener or external service is involved.

When a user selects another item, an old shared startup promise can prevent all future checks. Starting unlimited workers instead can exhaust memory. This example gives each window a bounded number of worker slots. A newer request cancels the older wait, gets its own slot if available and can publish independently. Clear on edits, navigation or revocation. Close destroys the session logically. Always render the current `snapshot()`; an individual request returns only a status.

The [timers](https://nodejs.org/api/timers.html) release callers only when the event loop can run. They cannot interrupt a blocking native call or prove termination. A permanently hung worker still occupies a slot. Process supervision and real resource limits require separate integration tests.
