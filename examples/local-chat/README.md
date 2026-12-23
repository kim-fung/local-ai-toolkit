# Local chat: classify a synthetic support ticket

**Experiment.** See [all examples](../README.md).

Run from the repository root in PowerShell with a current Node.js installation:

```powershell
node --test examples/local-chat/chat.test.mjs
```

The tests inject in-memory replies. They need no packages, ports, model files or server. Importing `chat.mjs` does no I/O. The adapter uses standard JavaScript modules and web primitives; only the test file imports Node modules.

## Start offline

```js
import { classify } from './examples/local-chat/chat.mjs';

const result = await classify('printer', { vendor: 'deterministic' });
// { ok: true, vendor: 'deterministic', label: 'support' }
```

The only input IDs are `printer` and `invoice`. Each selects fixed synthetic text. The deterministic fallback returns the corresponding known label (`support` or `billing`) without inference. Select it explicitly when local execution is unavailable or unapproved. No provider discovery, implicit default or automatic failover occurs.

## Review a support queue without committing a routing decision

Use one session per review batch. This extends the one-ticket example above; `classify` remains stateless. Try the same two synthetic tickets from the repository root:

```powershell
node --input-type=module -e "import { createTicketSession } from './examples/local-chat/chat.mjs'; const batch = createTicketSession({vendor:'deterministic'}); for (const id of ['printer','invoice']) { const result = await batch.send(id); if (!result.ok) { console.error(result.stage, result.code); break; } } console.table(batch.history())"
```

Expect `printer → support`, then `invoice → billing`. For the existing server caller below, pass the same trusted options **without** `signal` to `createTicketSession` instead. Use `batch.cancel()` to stop a turn or `batch.clear()` to discard the batch and cancel pending work. Never mix unrelated users in one batch: prior successful prompts and normalized labels are sent to that same provider. A wrong label can influence later suggestions.

- `await batch.send(id)` returns the same result shape as `classify`. Only success changes history. A second in-flight send returns `busy` without dispatch. A cancelled result cannot overwrite a newer turn. Stop the queue on failure; leave that ticket unassigned.
- `batch.history()` returns a copy of recent suggestions, not a durable queue. A second constructor argument `{ maxTurns: 6, maxBytes: 1024 }` sets the defaults. Retain 1–12 completed turns. For server requests, limit the serialized POST body to 1–4096 bytes, dropping oldest complete pairs first. If the current prompt alone exceeds the budget, `request-too-large` stops before inventory. This is not a token, header or response limit.
- Only after an inventory `model-missing`, `transport-error` or `timeout`, an operator can explicitly call `batch.recoverOffline()` once. It returns the ticket and deterministic suggestion without sending anything or adding it to model history. Starting another turn, cancelling or clearing expires that option. Otherwise it returns `recovery-unavailable`. Refusals, HTTP errors, trust failures and **all** post-dispatch failures end the turn without replay or automatic fallback.

  An observed redirect is a trust failure. If the transport rejects a redirect without returning a response, the client sees only `transport-error`. The operator can still choose a deterministic suggestion for an inventory failure. This choice never contacts the endpoint. Recheck the destination independently before making another network request.

### Try manual recovery without a server

Run from the checkout root in PowerShell. The in-memory transport returns an empty inventory. Keep the injected function in place; this fixture's approval applies only to synthetic data in memory.

```powershell
@'
import { createTicketSession } from './examples/local-chat/chat.mjs';
const calls = [];
const batch = createTicketSession({
  vendor: 'ollama', origin: 'http://127.0.0.1:11434', model: 'demo/toy:small',
  localOnlyVerified: true,
  transport: async (url, init) => {
    calls.push(init.method);
    return {status: 200, json: async () => ({models: []})};
  }
});
console.log(await batch.send('invoice')); // model-missing, inventory
console.log(batch.recoverOffline());      // deterministic billing suggestion
console.log(batch.recoverOffline());      // recovery-unavailable
console.log(calls, batch.history());      // one GET, empty history
'@ | node --input-type=module
```

## Integrate an existing user-managed server

Choose **one** vendor and verify the specific origin, transport, server process and model ID together before setting `localOnlyVerified: true`. Keep those choices in trusted developer configuration. Never take approval or routing settings from a ticket, model output or an untrusted caller.

| `vendor` | Example origin | Inventory | Chat |
| --- | --- | --- | --- |
| `ollama` | `http://127.0.0.1:11434` | `GET /api/tags` → `models[].name` | `POST /api/chat` → `message.content` |
| `llama.cpp` | `http://127.0.0.1:8080` | `GET /v1/models` → `data[].id` | `POST /v1/chat/completions` → `choices[0].message.content` |
| `lm-studio` | `http://127.0.0.1:1234` | same compatible inventory | same compatible chat |

1. Confirm the server is bound only to loopback and the model is already present, approved and served locally. Exclude tunnels, proxies, cloud aliases, remote backends, automatic acquisition and external logging. Check network policy separately. [Ollama cloud models](https://docs.ollama.com/cloud) can run through the local API. An inventory match alone cannot establish locality. If uncertain, stay offline.
2. Use a bare HTTP origin with literal `127.0.0.1` or `[::1]` and explicit port 1–65535. DNS names (including `localhost`), paths, trailing slashes, credentials and query strings are rejected. Supply the exact listed identifier, including tag if present. Use a simple local alias for path-like IDs with spaces or drive letters. The adapter conservatively rejects names containing `cloud` or `remote` and advertised remote markers, including Ollama's `remote_host` and `remote_model`. These checks can reject legitimate names and cannot detect disguised forwarding.
3. Inject a trusted Fetch-compatible function that honors abort, disables redirects, omits credentials and never retries or forwards requests. Verify the runtime's proxy and network behavior. This example targets a trusted local process with small JSON responses; it buffers replies and provides no authentication, isolation or response size limit. Keep required server safeguards enabled; use deterministic mode if these assumptions do not hold.

Example host integration (definition only; invoking it with an approved real transport can perform inference):

```js
import { classify } from './examples/local-chat/chat.mjs';

function classifyDemo(approvedServer, transport, signal) {
  const { vendor, origin, model, localOnlyVerified } = approvedServer;
  return classify('invoice', {
    vendor, origin, model, localOnlyVerified, transport, signal, timeoutMs: 15000,
  });
}
```

`transport(url, init)` receives the fixed path, method, shared abort signal and Fetch options. It returns a response with `status` and async `json()`. See `fixture()` in [chat.test.mjs](./chat.test.mjs) for the offline implementation. Only an exact, unique inventory match permits a POST with `{ model, messages: [{ role: 'user', content }], stream: false }`. The adapter never starts a service, pulls a model, executes tools or changes server configuration. A server may load an existing model into memory, consume resources or retain logs. LM Studio's visible list can include downloaded models with just-in-time loading enabled.

## Results and recovery

- Success: `{ ok: true, vendor, label }`. The assistant must finish normally and supply a JSON object with exactly one parsed field, `label`, equal to `billing` or `support`. Output validation is client-side. A valid label may still be wrong.
- Failure: `{ ok: false, code, stage }`. `setup` means no request; `inventory` means no chat; `chat` means inference may already have run. Configuration and trust failures stop before dispatch or at inventory. `model-missing` means the exact ID was absent. Check the approved configuration manually. HTTP failures, including 404 after inventory, return `http-error`; exceptions from the transport return `transport-error`. Malformed envelopes and unusable completions return `invalid-response` or `invalid-output`. Raw errors, server text and model lists are omitted.
- Pass an `AbortController`'s `signal` for `cancelled`. One deadline (`timeoutMs`, integer 1–120000, default 15000) covers both requests and body reads. `timeout` and cancellation stop waiting and signal the transport. Neither guarantees server-side cancellation. **Do not replay a failed chat automatically.** Inspect its outcome before any new action.

## Contract references

- Ollama [list models](https://docs.ollama.com/api/tags) and [chat](https://docs.ollama.com/api/chat).
- llama.cpp [server API](https://github.com/ggml-org/llama.cpp/blob/master/tools/server/README.md), OpenAI-compatible models and chat sections.
- LM Studio [models](https://lmstudio.ai/docs/developer/openai-compat/models) and [chat completions](https://lmstudio.ai/docs/developer/openai-compat/chat-completions); OpenAI [model list](https://platform.openai.com/docs/api-reference/models/list) and [chat](https://platform.openai.com/docs/api-reference/chat) wire format.

Offline fixtures exercise the documented subset. They cannot establish compatibility with a particular server build, model behavior, network isolation, latency or Windows hardware acceleration.
