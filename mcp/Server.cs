using System.Collections.Concurrent;
using System.Reflection;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Lait.Mcp;

/// <summary>
/// MCP over stdio. Serves revision 2026-07-28 statelessly from per-request metadata, and earlier
/// clients after an initialize handshake. Both can share one process.
/// </summary>
sealed class Server(Toolkit toolkit, Stream input, Stream output)
{
    const string Modern = "2026-07-28";
    static readonly string[] Legacy = ["2025-11-25", "2025-06-18"];
    const string Meta = "io.modelcontextprotocol/";
    const int MaxMessageBytes = 1 << 20;
    const int MaxActive = 32;
    const int ParseError = -32700, InvalidRequest = -32600, MethodNotFound = -32601, InvalidParams = -32602,
        InternalError = -32603, UnsupportedVersion = -32022;
    const string Instructions =
        "Read-only access to the Local AI Toolkit checkout on this PC: choose an on-device AI approach, runtime and model for a Windows app, " +
        "check a model file against its reviewed hash, and preview starters or project changes. No tool writes files, downloads, installs, " +
        "launches or runs a model. Previews name follow-up commands: show them to the user and never run them without approval. " +
        "Start with recommend_approach or read_skill_guide.";

    static readonly JsonSerializerOptions Compact = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    static readonly string Version =
        typeof(Server).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;

    // A null source marks a subscription, which has no work to cancel.
    readonly ConcurrentDictionary<RequestId, CancellationTokenSource?> active = new();
    readonly CancellationTokenSource stopping = new();
    readonly TaskCompletionSource disconnected = new(TaskCreationOptions.RunContinuationsAsynchronously);
    readonly Lock writing = new();
    bool initialized;

    public async Task RunAsync()
    {
        // Do not wait for a blocked stdin read when the client has already closed stdout.
        await Task.WhenAny(Task.Run(ReadAsync), disconnected.Task);
        foreach (var (id, source) in active)
            if (source is null) Reply(id, Subscription(id), true);
        // Cancellation kills each child tree. KillOnParentExit, or a job on .NET 10, covers a server that is terminated.
        stopping.Cancel();
    }

    async Task ReadAsync()
    {
        var chunk = new byte[16384];
        using var line = new MemoryStream();
        var oversized = false;
        try
        {
            for (int count; (count = await input.ReadAsync(chunk)) > 0;)
            {
                var rest = chunk.AsMemory(0, count);
                while (!rest.IsEmpty)
                {
                    var end = rest.Span.IndexOf((byte)'\n');
                    var part = end < 0 ? rest : rest[..end];
                    if (line.Length + part.Length > MaxMessageBytes) oversized = true;
                    if (!oversized) line.Write(part.Span);
                    if (end < 0) break;
                    rest = rest[(end + 1)..];
                    if (oversized) Error(null, InvalidRequest, "Message exceeds 1 MiB");
                    else Accept(line.GetBuffer().AsMemory(0, (int)line.Length));
                    line.SetLength(0);
                    oversized = false;
                }
            }
        }
        catch (IOException) { Log("input closed unexpectedly"); }
    }

    void Accept(ReadOnlyMemory<byte> line)
    {
        if (line.Span.StartsWith("\uFEFF"u8)) line = line[3..];
        if (line.Span.Trim(" \t\r"u8).IsEmpty) return;
        JsonDocument document;
        try { document = JsonDocument.Parse(line); }
        catch (JsonException) { Error(null, ParseError, "Parse error"); return; }
        using (document)
        {
            RequestId? id = null;
            try
            {
                var root = document.RootElement;
                if (root.ValueKind != JsonValueKind.Object) { Error(null, InvalidRequest, "Expected one JSON-RPC object per line"); return; }
                var hasId = root.TryGetProperty("id", out var rawId);
                id = hasId ? RequestId.Read(rawId) : null;
                var method = Text(root, "method");
                if (method is null && (root.TryGetProperty("result", out _) || root.TryGetProperty("error", out _))) return;
                if (Text(root, "jsonrpc") != "2.0" || method is null || (hasId && id is null))
                {
                    Error(id, InvalidRequest, "Invalid JSON-RPC 2.0 request");
                    return;
                }
                var hasParams = root.TryGetProperty("params", out var parameters);
                if (id is not { } request)
                {
                    if (method == "notifications/cancelled") Cancel(parameters);
                }
                else if (hasParams && parameters.ValueKind != JsonValueKind.Object) Error(id, InvalidParams, "params must be an object");
                else Dispatch(request, method, parameters);
            }
            catch (Exception error)
            {
                Log($"request failed ({error.GetType().Name})");
                Error(id, InternalError, "Internal error");
            }
        }
    }

    void Dispatch(RequestId id, string method, JsonElement parameters)
    {
        var modern = false;
        if (Property(parameters, "_meta") is { ValueKind: JsonValueKind.Object } meta &&
            meta.TryGetProperty(Meta + "protocolVersion", out _))
        {
            modern = true;
            var version = Text(meta, Meta + "protocolVersion");
            if (version is null) { Error(id, InvalidParams, "protocolVersion must be a string"); return; }
            if (version != Modern)
            {
                Error(id, UnsupportedVersion, "Unsupported protocol version",
                    new JsonObject { ["supported"] = new JsonArray(Modern), ["requested"] = version });
                return;
            }
            if (Property(meta, Meta + "clientCapabilities") is not { ValueKind: JsonValueKind.Object })
            {
                Error(id, InvalidParams, $"Missing _meta {Meta}clientCapabilities");
                return;
            }
        }
        else if (method == "initialize") { Initialize(id, parameters); return; }
        else if (method == "ping") { Reply(id, [], false); return; }
        else if (!initialized)
        {
            Error(id, InvalidParams, $"Missing _meta {Meta}protocolVersion ({Modern}). Earlier clients must send initialize first.");
            return;
        }

        if (active.ContainsKey(id)) { Error(id, InvalidRequest, "Request ID is already in use"); return; }
        switch (method)
        {
            case "server/discover" when modern:
                Reply(id, Cacheable(new JsonObject
                {
                    ["supportedVersions"] = new JsonArray(Modern),
                    ["capabilities"] = Capabilities(),
                    ["instructions"] = Instructions
                }), true);
                break;
            case "tools/list":
                // The list fits one page, so no cursor was ever issued.
                if (Property(parameters, "cursor") is not null) { Error(id, InvalidParams, "Unknown cursor"); break; }
                var list = new JsonObject { ["tools"] = new JsonArray([.. Tools.All.Select(tool => tool.Describe())]) };
                Reply(id, modern ? Cacheable(list) : list, modern);
                break;
            case "tools/call":
                Call(id, parameters, modern);
                break;
            case "subscriptions/listen" when modern:
                if (Property(parameters, "notifications") is not { ValueKind: JsonValueKind.Object }) { Error(id, InvalidParams, "Missing notifications filter"); break; }
                if (active.Count >= MaxActive) { Error(id, InternalError, "Too many active requests"); break; }
                active[id] = null;
                // Nothing here changes while the process runs, so no notification type is honored.
                var accepted = Subscription(id);
                accepted["notifications"] = new JsonObject();
                Send(new JsonObject { ["jsonrpc"] = "2.0", ["method"] = "notifications/subscriptions/acknowledged", ["params"] = accepted });
                break;
            default:
                Error(id, MethodNotFound, "Method not found");
                break;
        }
    }

    void Initialize(RequestId id, JsonElement parameters)
    {
        if (Text(parameters, "protocolVersion") is not { } requested) { Error(id, InvalidParams, "Missing protocolVersion"); return; }
        initialized = true;
        Reply(id, new JsonObject
        {
            ["protocolVersion"] = Legacy.Contains(requested) ? requested : Legacy[0],
            ["capabilities"] = Capabilities(),
            ["serverInfo"] = Identity(),
            ["instructions"] = Instructions
        }, false);
    }

    void Call(RequestId id, JsonElement parameters, bool modern)
    {
        if (Text(parameters, "name") is not { } name) { Error(id, InvalidParams, "Missing tool name"); return; }
        if (Tools.All.FirstOrDefault(item => item.Name == name) is not { } tool) { Error(id, InvalidParams, "Unknown tool"); return; }
        var arguments = Property(parameters, "arguments");
        if (arguments is { ValueKind: not JsonValueKind.Object }) { Error(id, InvalidParams, "arguments must be an object"); return; }
        var values = tool.Bind(arguments, out var problem);
        if (values is null) { Reply(id, Content(new(problem, null, true)), modern); return; }
        if (active.Count >= MaxActive) { Reply(id, Content(new("Too many active requests. Wait for one to finish and retry.", null, true)), modern); return; }
        var source = CancellationTokenSource.CreateLinkedTokenSource(stopping.Token);
        active[id] = source;
        _ = Task.Run(async () =>
        {
            Outcome outcome;
            try { outcome = await toolkit.RunAsync(tool, values, source.Token); }
            catch (OperationCanceledException) { outcome = new("Cancelled.", null, true); }
            catch (Exception error)
            {
                Log($"{tool.Name} failed ({error.GetType().Name})");
                outcome = new("The toolkit command could not be run.", null, true);
            }
            // Whoever removes the entry decides: after a cancellation nothing more is sent.
            var answer = active.TryRemove(new(id, source)) && !stopping.IsCancellationRequested;
            source.Dispose();
            if (answer) Reply(id, Content(outcome), modern);
        });
    }

    void Cancel(JsonElement parameters)
    {
        if (Property(parameters, "requestId") is not { } raw || RequestId.Read(raw) is not { } id || !active.TryRemove(id, out var source)) return;
        try { source?.Cancel(); }
        catch (ObjectDisposedException) { } // The request finished at the same moment.
    }

    static JsonObject Content(Outcome outcome)
    {
        var result = new JsonObject
        {
            ["content"] = new JsonArray(new JsonObject { ["type"] = "text", ["text"] = outcome.Text }),
            ["isError"] = outcome.IsError
        };
        if (outcome.Structured is not null) result["structuredContent"] = outcome.Structured;
        return result;
    }

    static JsonObject Capabilities() => new() { ["tools"] = new JsonObject() };

    static JsonObject Identity() => new() { ["name"] = "local-ai-toolkit", ["title"] = "Local AI Toolkit", ["version"] = Version };

    static JsonObject Subscription(RequestId id) => new() { ["_meta"] = new JsonObject { [Meta + "subscriptionId"] = id.ToNode() } };

    static JsonObject Cacheable(JsonObject result)
    {
        result["ttlMs"] = 3600000;
        result["cacheScope"] = "public";
        return result;
    }

    void Reply(RequestId id, JsonObject result, bool modern)
    {
        if (modern)
        {
            result["resultType"] = "complete";
            if (result["_meta"] is not JsonObject meta) result["_meta"] = meta = [];
            meta[Meta + "serverInfo"] = Identity();
        }
        Send(new JsonObject { ["jsonrpc"] = "2.0", ["id"] = id.ToNode(), ["result"] = result });
    }

    void Error(RequestId? id, int code, string message, JsonObject? data = null)
    {
        var error = new JsonObject { ["code"] = code, ["message"] = message };
        if (data is not null) error["data"] = data;
        var response = new JsonObject { ["jsonrpc"] = "2.0" };
        if (id is { } known) response["id"] = known.ToNode();
        response["error"] = error;
        Send(response);
    }

    void Send(JsonObject message)
    {
        // JSON escapes line breaks inside strings, so each message stays on one line.
        byte[] bytes = [.. JsonSerializer.SerializeToUtf8Bytes(message, Compact), (byte)'\n'];
        try
        {
            lock (writing) { output.Write(bytes); output.Flush(); }
        }
        catch (IOException) { disconnected.TrySetResult(); }
    }

    static JsonElement? Property(JsonElement element, string name) =>
        element.ValueKind == JsonValueKind.Object && element.TryGetProperty(name, out var value) ? value : null;

    static string? Text(JsonElement element, string name) => Property(element, name) is { } value ? Tool.ReadText(value) : null;

    // Never log arguments, paths or tool output.
    static void Log(string message) => Console.Error.WriteLine($"lait-mcp: {message}");
}

/// <summary>A JSON-RPC ID. The string "1" and the number 1 are different requests.</summary>
readonly record struct RequestId(string? Name, long Number)
{
    public static RequestId? Read(JsonElement value) =>
        Tool.ReadText(value) is { } name ? new(name, 0)
        : value.ValueKind == JsonValueKind.Number && value.TryGetInt64(out var number) ? new(null, number)
        : null;

    public JsonNode ToNode() => Name is null ? JsonValue.Create(Number) : JsonValue.Create(Name);
}
