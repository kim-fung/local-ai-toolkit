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

## Session contract

Each `session()` allows one pending `send(text, write, signal)` at a time. A second send rejects before inventory lookup rather than queuing. `clear()` (or `/clear` in the console) immediately forgets history and aborts the pending turn. Buffered frames cannot produce further writes or restore old history. Text already displayed remains visible. Wait for the pending promise to settle, or for `You >`, before sending again. Aborting just the caller's signal keeps earlier completed turns.

## Previous live check

The original C1 smoke test (before the concurrency fix) used Node.js 26.15.1 on Windows with a temporary CPU-only llama.cpp server at `http://127.0.0.1:50163`, model alias `c1`. For the synthetic prompt `Count from one to five in English. Only output the five words.` the console streamed `One, two, three, four, five.` and exited with code 0. The server was terminated and the isolated download directory removed. This was not a live test of Ollama or LM Studio. The concurrency checks use synthetic loopback fixtures only.

Both files matched their published SHA-256 values before use:

| Artifact | Revision and license | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `llama-b9000-bin-win-cpu-x64.zip` (release asset `410348868`) | [llama.cpp b9000](https://github.com/ggml-org/llama.cpp/tree/1a03cf47f67be591699d1f0f7ca28e1ed6eb8c7e), MIT | 15,918,662 | `8294e287933d3212aa93a32e1ceb800722bede14d9692d405679d4ba77cf05db` |
| `qwen2.5-0.5b-instruct-q4_k_m.gguf` | [Qwen2.5-0.5B-Instruct-GGUF](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/tree/9217f5db79a29953eb74d5343926648285ec7e67), Apache-2.0 | 491,400,032 | `74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db` |

Including metadata, measured downloads were 16,277,643 dependency bytes and 491,409,185 model bytes, with no retries.
