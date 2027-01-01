# An app for a model in Ollama or LM Studio

A .NET console app that asks a model you already have to answer questions and shorten text. It has no packages and downloads nothing.

You need the .NET SDK 9 or later, and Ollama or LM Studio with a chat model.

## Try it

```powershell
./run.ps1                          # built-in example, no model
./run.ps1 check                    # sends one short message to your model and shows the time
./run.ps1 ask "Name three herbs."
./run.ps1 summarize sample.txt
./run.ps1 models                   # the names Ollama or LM Studio offers
```

Start Ollama first, or start the server on LM Studio's Developer page. In Bionic, it is under Settings > Local Model API. Loading a large model can take minutes. Ctrl+C cancels.

## Choose the model

`model.json` holds the app, its port and the model name:

```json
{ "app": "Ollama", "port": 11434, "model": "qwen3:1.7b", "file": "" }
```

LM Studio uses its own short names and the port is usually 1234. If the app shows another one, put it in `port`. If `model` is empty, the app looks for the LM Studio name that matches `file`, including the version, such as `@q4_k_m`. If it is not sure, it lists the names and stops.

If you see "The server used ... instead", LM Studio already has another model loaded. Unload it in LM Studio and try again.

## Change it

- `Program.cs` is the app. `./run.ps1` rebuilds it after an edit.
- `LocalServer.cs` talks to Ollama or LM Studio. It only contacts this PC, never uses a proxy, stops after 10 minutes, and refuses cut-off replies and replies from a different model.
- `SummaryCheck.cs` compares a summary with your text and points at likely mistakes. It is English only and only compares words, so it can miss mistakes.

You can copy the last two files into another .NET 8 or later app.

## Before you rely on it

- Small models make mistakes. Compare every summary and answer with the original.
- Text files can have up to 8,000 characters. A model can have a lower limit. In our tests, Ollama and LM Studio Bionic then refused the text, and the app says so. Ollama could also drop the start. The app refuses the answer if that probably happened, but it can miss a case.
- Ollama and LM Studio can also be set up to use online models. Check their settings before sending private text.

Exit codes: 0 finished, 2 wrong options or file, 3 app not running or model unknown, 4 no complete reply, 5 the request failed, 130 cancelled.
