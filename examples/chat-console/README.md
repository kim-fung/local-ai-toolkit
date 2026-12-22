# Streaming terminal chat

Use a current Node.js release (22 or newer) from the repository root. No packages, credentials, setup scripts or model downloads are required by the client. Test without an AI service first:

```sh
node --test examples/chat-console/chat.test.mjs
node examples/chat-console/console.mjs --help
```

The tests create temporary loopback servers with synthetic data. For a real chat, choose **one** provider and replace the example model with its exact installed ID. These commands only preview the destination and exit without contacting it:

```sh
node examples/chat-console/console.mjs ollama qwen2.5:0.5b
node examples/chat-console/console.mjs llama.cpp demo http://127.0.0.1:8080
node examples/chat-console/console.mjs lm-studio local-model
```

Verify who runs the server, the binding, the model and its license. Exclude forwarding, cloud models, automatic downloads and external logging. A local address and inventory **cannot prove** local inference. Only after checking, append `--approve-local` for this session:

```sh
node examples/chat-console/console.mjs llama.cpp demo http://127.0.0.1:8080 --approve-local
```

Try `Count from one to five.` Wait for `You >` before the next message. Ctrl+C or `/cancel` stops a pending request and discards the turn, not necessarily the server's computation. `/clear` forgets context; `/quit` exits. Restart to change provider, model or port. Each turn sends the current line and up to six completed exchanges. No transcript is saved by the client. Server logs and terminal scrollback are separate. Treat replies as untrusted text.

| Provider | Default port | Inventory before each turn | Stream |
| --- | ---: | --- | --- |
| `ollama` | 11434 | `/api/tags` | `/api/chat` (NDJSON) |
| `llama.cpp` | 8080 | `/v1/models` | `/v1/chat/completions` (SSE) |
| `lm-studio` | 1234 | `/v1/models` | `/v1/chat/completions` (SSE) |

Only `http://127.0.0.1:PORT` and `http://[::1]:PORT` are accepted. No redirects or automatic fallback. Use a simple model ID or alias, not a file path. Known remote markers are rejected. Each turn has a two-minute deadline and each response a 2 MB limit. Incomplete output is not added to history.

**If the service is missing**, check the selected port and start your already approved server separately. For a missing model, verify the ID and local load state. For an authenticated service, use its approved client instead of disabling authentication. If the endpoint is remote or uncertain, quit and answer manually or use a separately verified offline application. Do not paste sensitive text into an unverified service.
