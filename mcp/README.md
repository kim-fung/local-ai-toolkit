# Use the toolkit from a coding agent (MCP server)

This small server lets a coding agent ask the Local AI Toolkit questions directly: which on-device AI approach fits, which models are in the catalog, which are already on this PC, whether a model file is the reviewed one, and what an integration would change. It uses the [Model Context Protocol](https://modelcontextprotocol.io/) (MCP), which GitHub Copilot, VS Code, Claude Code, Codex and OpenCode support.

**Every tool is read-only.** The agent can look and preview. You still run any command that writes, downloads or starts something.

Without the server, an agent has to find the right `./lait` command and parse its output. With it, the agent sees 14 described tools with checked inputs. For guidance without a server, use the [skills](../docs/cli.md#manage-one-project-skill) instead.

## Build

You need Windows x64, PowerShell 7.4+ in `Program Files\PowerShell\7`, and the .NET 10 or 11 SDK. There are no package references and nothing is downloaded. From the root of a trusted checkout:

```powershell
dotnet build ./mcp/lait-mcp.csproj -c Release --disable-build-servers
pwsh -NoProfile -NonInteractive -File ./mcp/test.ps1
```

The test takes about a minute and ends with `MCP server checks passed.` Keep `lait-mcp.exe` where the build puts it, in `mcp/bin/Release/net11.0`, or `net10.0` with the .NET 10 SDK. It only runs the `lait.ps1` in its own checkout, whatever folder the agent starts it from.

## Connect your agent

Replace `C:\work\local-ai-toolkit` with your checkout, and `net11.0` with `net10.0` if you built with the .NET 10 SDK. Your agent starts and stops the server itself. The formats below come from each vendor's documentation, checked 2026-12-23.

### GitHub Copilot CLI and VS Code

Save this as `.mcp.json` in the root of the project you are working on. Both read it. Copilot CLI asks you to trust the folder first.

```json
{
  "mcpServers": {
    "local-ai-toolkit": {
      "type": "stdio",
      "command": "C:\\work\\local-ai-toolkit\\mcp\\bin\\Release\\net11.0\\lait-mcp.exe",
      "args": [],
      "tools": ["*"]
    }
  }
}
```

To try it for one Copilot CLI session without a project file, save the same JSON elsewhere and pass it:

```powershell
copilot --additional-mcp-config '@C:\work\lait-mcp.json' --allow-tool=local-ai-toolkit
```

Sources: [Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers), [VS Code](https://code.visualstudio.com/docs/agents/reference/mcp-configuration). VS Code's older `.vscode/mcp.json` uses `servers` instead of `mcpServers`.

### Claude Code

Claude Code reads the same `.mcp.json` and asks you to approve the server. Or add it from the project folder:

```powershell
claude mcp add --transport stdio local-ai-toolkit -- 'C:\work\local-ai-toolkit\mcp\bin\Release\net11.0\lait-mcp.exe'
```

Source: [Claude Code](https://code.claude.com/docs/en/mcp).

### Codex

Add this to `.codex/config.toml` in a trusted project, or to `~/.codex/config.toml` for all projects:

```toml
[mcp_servers.local-ai-toolkit]
command = 'C:\work\local-ai-toolkit\mcp\bin\Release\net11.0\lait-mcp.exe'
```

Source: [Codex](https://developers.openai.com/codex/mcp).

### OpenCode

Add this to `opencode.jsonc` in your project:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "local-ai-toolkit": {
        "type": "local",
        "command": ["C:\\work\\local-ai-toolkit\\mcp\\bin\\Release\\net11.0\\lait-mcp.exe"]
      }
    }
  }
}
```

Source: [OpenCode](https://opencode.ai/docs/mcp-servers/).

Then ask, for example: *"Use the local-ai-toolkit tools to recommend a way to add offline search to this app, and preview the change."*

## Tools

| Tool | What it returns | Reads your files? |
|---|---|---|
| `recommend_approach` | A route to try for a goal, alternatives and a fallback | No |
| `get_setup_steps` | Prerequisites, commands to review and expected results | No |
| `list_runtimes` | Catalog runtimes and test evidence, not what is installed | No |
| `find_models` | Matching models in the local catalog | No |
| `describe_model` | Size, license and source of one model, or a comparison of two | No |
| `list_model_files` | Expected model files with sizes and SHA-256 hashes | No |
| `verify_model_file` | Whether one file matches its reviewed hash | The model file you name |
| `list_installed_models` | Models that Foundry Local, LM Studio, Ollama and Hugging Face saved on this PC, with sizes and the app that should run each | **Your model folders**: names, sizes, small settings files and the start of GGUF files |
| `use_installed_model` | Steps and code for using one of them in an app | **Your model folders**, as above |
| `inspect_project` | App type, target and AI packages | **Your project** |
| `plan_feature` | How to add, test and fall back for a feature | **Your project**, only if you give one |
| `preview_starter` | Which starter app would be created and where | No |
| `preview_integration` | The one source file that would be added or removed, with hashes and a plan ID | **Your project** |
| `read_skill_guide` | The toolkit's [skill guides](../plugins/local-ai-toolkit/skills/local-ai-toolkit/SKILL.md) | No |

"Your project" means the root file names, the single root `.csproj` or `package.json`, and for an undo preview the adapter added earlier. Project code is never built or run.

## What it can and cannot do

- **It cannot apply a change.** No tool accepts an apply, run, benchmark, test, package or hardware inspection option. Each tool fills in a fixed `./lait` command. Unknown inputs, line breaks and values that start with a dash are refused before anything starts.
- **To apply a previewed change**, review it and run the command yourself. See [integration](../docs/integration.md).
- **The server makes no network requests, but your agent might.** Tool results go to your agent, which may send them to a cloud model. Results from the project tools can include private paths, so use them only on projects you may share with that agent.
- **Your agent sees the names of your models.** `list_installed_models` leaves out folder paths, but names can still show what you work on. The result says what should run, not what was tested. See [how the list works](../docs/cli.md#find-models-already-on-this-pc).
- **It is not a sandbox.** The server runs with your permissions, and your agent's other tools can still edit files or run commands. Keep its approval prompts on.
- PowerShell may update its own startup cache in your user profile, as it does whenever it runs.
- Commands stop after 45 seconds. Set `LAIT_MCP_TIMEOUT_SECONDS` (1 to 600) in the server's environment to change that. Four commands run at once, 32 requests can be active, and output over 200,000 characters is refused.

If the agent shows no tools, run the `.exe` in a terminal. It should wait silently: press Ctrl+C to stop. Otherwise it prints what is missing.

## Protocol

The server follows MCP revision [2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28), the latest when written, over [stdio](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio). That revision has no connection handshake: each request carries its own version. For [earlier clients](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning#backward-compatibility-with-initialization-based-versions) the server also accepts `initialize` with 2025-11-25 or 2025-06-18.

It offers tools only: no resources, prompts, progress messages or tool list changes. Commands that return JSON also return it as structured content. A failed command, including a model file that does not match, is a tool result marked `isError`. A malformed request is a JSON-RPC error. Logs go to stderr and omit inputs, paths and results.

## What was tested

| Check | Result on 2026-12-23, Windows x64 |
|---|---|
| `mcp/test.ps1` over real stdio: both protocol eras, malformed input, cancellation, concurrency, timeouts, output limits and shutdown | Passed |
| Exact command for every tool, and refusal of injected options | Passed |
| A project folder and the checkout before and after every tool | Unchanged |
| `list_installed_models` and `use_installed_model`, added 2026-12-30 | Passed with a made-up model folder, on .NET 10 and 11. Not yet tried from a real agent |
| GitHub Copilot CLI 1.0.126, one prompt asking for the model files | Called `list_model_files` and reported all five names and sizes correctly |
| VS Code, Claude Code, Codex and OpenCode | **Untested.** The configuration follows their documentation only |
| Windows on Arm | **Untested** |
