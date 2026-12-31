/*
MIT License

Copyright (c) 2026 Local AI Toolkit contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32.SafeHandles;

namespace Lait.Integration
{
    /// <summary>A folder to look in. App is one of the names in <see cref="ModelScan"/>. A guess is reported only if it holds models.</summary>
    public sealed record ModelFolder(string App, string Path, bool Guess = false);

    /// <summary>One file. Identity is shared by hard links and links to the same data.</summary>
    public sealed record ModelFile(string Path, string Identity, long Bytes);

    /// <summary>Status is ready, incomplete, unreadable or online. Cache is the Foundry Local folder, starting with $HOME, or empty if it is elsewhere.</summary>
    public sealed record InstalledModel(string Id, string App, string Name, string Format, string Status,
        string Architecture, string Folder, long Bytes, IReadOnlyList<ModelFile> Files, string Cache = "");

    /// <summary>Status is found, empty, not_found, blocked or limit.</summary>
    public sealed record FolderReport(string App, string Path, string Status, int Skipped);

    public sealed record ScanReport(IReadOnlyList<InstalledModel> Models, IReadOnlyList<FolderReport> Folders)
    {
        /// <summary>Counts data shared by several models once.</summary>
        public long Bytes => Models.SelectMany(m => m.Files).DistinctBy(f => f.Identity).Sum(f => f.Bytes);
    }

    public sealed record DuplicateGroup(long Bytes, IReadOnlyList<ModelFile> Copies, IReadOnlyList<string> ModelIds)
    {
        public long ExtraBytes => Bytes * (Copies.Count - 1);
    }

    public sealed record DuplicateReport(IReadOnlyList<DuplicateGroup> Groups, int Unreadable);

    /// <summary>
    /// Lists AI models that apps have saved on this PC. Read-only: it opens no network connection,
    /// starts no app, loads no model and changes no file. Call it off the UI thread. Windows only.
    /// </summary>
    public static class ModelScan
    {
        public const string Foundry = "Foundry Local", LmStudio = "LM Studio", Ollama = "Ollama",
            HuggingFace = "Hugging Face", Other = "Other folder";

        const int MaxEntries = 50_000, MaxDepth = 12, MaxJson = 1 << 20;
        // Offline, recall on open and recall on data access: reading these can start a download.
        const FileAttributes OnlineOnly = FileAttributes.Offline | (FileAttributes)0x40000 | (FileAttributes)0x400000;
        static readonly EnumerationOptions Everything = new() { AttributesToSkip = 0, IgnoreInaccessible = false };
        static readonly Regex Digest = new(@"\Asha256:[0-9a-f]{64}\z", RegexOptions.CultureInvariant);
        static readonly Regex Split = new(@"\A(.+)-(\d{5})-of-(\d{5})\.gguf\z", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);

        static string? Setting(string name) => Environment.GetEnvironmentVariable(name) is { } v && v.Trim().Length > 0 ? v.Trim().Trim('"') : null;
        static string Home => Path.TrimEndingDirectorySeparator(Path.GetFullPath(Setting("USERPROFILE") ?? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)));

        /// <summary>The usual folders, moved by the same settings each app reads.</summary>
        public static ModelFolder[] DefaultFolders()
        {
            var home = Home;
            var hub = Setting("HF_HUB_CACHE") ?? Setting("HUGGINGFACE_HUB_CACHE") ??
                (Setting("HF_HOME") is { } hf ? Path.Combine(hf, "hub") : Path.Combine(home, ".cache", "huggingface", "hub"));
            var folders = new List<ModelFolder>
            {
                new(Foundry, Path.Combine(home, ".foundry", "cache", "models")),
                new(LmStudio, Path.Combine(home, ".lmstudio", "models")),
                new(Ollama, Setting("OLLAMA_MODELS") ?? Path.Combine(home, ".ollama", "models")),
                new(HuggingFace, hub)
            };
            // llama.cpp uses the Hugging Face folder unless this names another one.
            if (Setting("LLAMA_CACHE") is { } llama && !llama.Equals(hub, StringComparison.OrdinalIgnoreCase)) folders.Add(new(HuggingFace, llama));
            // Each app built with the Foundry Local SDK keeps its own models in ~/.AppName/cache/models.
            try
            {
                foreach (var app in Directory.EnumerateDirectories(home, ".*", Everything).Order(StringComparer.OrdinalIgnoreCase).Take(500))
                    if (Regex.IsMatch(Path.GetFileName(app), @"\A\.[\w.-]+\z") && Path.Combine(app, "cache", "models") is var path && Directory.Exists(path) && !folders.Any(f => f.Path.Equals(path, StringComparison.OrdinalIgnoreCase)))
                        folders.Add(new(Foundry, path, true));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
            return [.. folders];
        }

        public static ScanReport Scan(IEnumerable<ModelFolder> folders, CancellationToken cancellation = default)
        {
            var models = new List<InstalledModel>();
            var reports = new List<FolderReport>();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var folder in folders)
            {
                cancellation.ThrowIfCancellationRequested();
                var root = OpenRoot(folder.Path, out var problem);
                if (root == null) { if (!folder.Guess) reports.Add(new(folder.App, folder.Path, problem, 0)); continue; }
                if (!seen.Add(root)) continue;
                var reader = new Reader(folder.App, root, cancellation);
                var found = folder.App switch
                {
                    Foundry => reader.ReadFoundry(),
                    Ollama => reader.ReadOllama(),
                    HuggingFace => reader.ReadHuggingFace(),
                    _ => reader.ReadFolders()
                };
                if (folder.Guess && found.Count == 0) continue;
                var cache = Path.GetFullPath(folder.Path) is var full && full.StartsWith(Home + '\\', StringComparison.OrdinalIgnoreCase) ? "$HOME" + full[Home.Length..].TrimEnd('\\') : "";
                models.AddRange(found.Select(m => m.Format == "Foundry Local" ? m with { Cache = cache } : m));
                reports.Add(new(folder.App, folder.Path, reader.Limited ? "limit" : found.Count > 0 ? "found" : "empty", reader.Skipped));
            }
            // Two copies of one Foundry Local model have the same name, so add where each one is.
            foreach (var same in models.GroupBy(m => m.Id).Where(g => g.Count() > 1).ToArray())
                foreach (var (model, n) in same.Select((m, n) => (m, n)).ToArray())
                    models[models.IndexOf(model)] = model with { Id = $"{model.Id}@{n + 1}" };
            return new(models.OrderBy(m => m.App, StringComparer.Ordinal).ThenBy(m => m.Name, StringComparer.OrdinalIgnoreCase).ToArray(), reports);
        }

        /// <summary>
        /// Reads whole files, so this can take minutes. Compares sizes first and then content.
        /// Files that already share their data are one copy. Progress gives bytes read and bytes to read.
        /// </summary>
        public static DuplicateReport FindDuplicates(IEnumerable<InstalledModel> models, Action<long, long>? progress = null, CancellationToken cancellation = default)
        {
            var uses = models.SelectMany(m => m.Files, (m, f) => (Model: m.Id, File: f)).Where(u => u.File.Bytes >= 1 << 20).ToArray();
            var candidates = uses.DistinctBy(u => u.File.Identity).GroupBy(u => u.File.Bytes).Where(g => g.Count() > 1).ToArray();
            long total = candidates.Sum(g => g.Key * g.Count()), read = 0;
            int unreadable = 0;
            var groups = new List<DuplicateGroup>();
            var buffer = new byte[1 << 20];
            foreach (var size in candidates)
            {
                var hashes = new List<(string Hash, ModelFile File)>();
                foreach (var (_, file) in size)
                {
                    using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
                    long length = 0;
                    try
                    {
                        using var stream = new FileStream(file.Path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1);
                        for (int n; (n = stream.Read(buffer)) > 0;)
                        {
                            cancellation.ThrowIfCancellationRequested();
                            hash.AppendData(buffer, 0, n);
                            length += n;
                            progress?.Invoke(read += n, total);
                        }
                    }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { unreadable++; continue; }
                    // A file that changed since the scan is not safe to compare.
                    if (length != file.Bytes) { unreadable++; continue; }
                    hashes.Add((Convert.ToHexString(hash.GetHashAndReset()), file));
                }
                foreach (var same in hashes.GroupBy(h => h.Hash).Where(g => g.Count() > 1))
                {
                    var copies = same.Select(s => s.File).ToArray();
                    var ids = copies.Select(c => c.Identity).ToHashSet();
                    groups.Add(new(size.Key, copies, uses.Where(u => ids.Contains(u.File.Identity)).Select(u => u.Model).Distinct().Order(StringComparer.Ordinal).ToArray()));
                }
            }
            return new(groups.OrderByDescending(g => g.ExtraBytes).ToArray(), unreadable);
        }

        static string? OpenRoot(string path, out string problem)
        {
            problem = "blocked";
            try
            {
                if (!Path.IsPathFullyQualified(path) || path.StartsWith(@"\\", StringComparison.Ordinal) || path.StartsWith("//", StringComparison.Ordinal)) return null;
                var full = Path.GetFullPath(path);
                if (new DriveInfo(Path.GetPathRoot(full)!).DriveType is DriveType.Network or DriveType.NoRootDirectory) return null;
                if (!Directory.Exists(full)) { problem = "not_found"; return null; }
                // The folder itself may be a link, for example to another drive.
                var final = Inspect(full, true)?.Path;
                return final == null || final.StartsWith(@"\\", StringComparison.Ordinal) ? null : Path.TrimEndingDirectorySeparator(final);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or ArgumentException) { return null; }
        }

        sealed class Reader(string app, string root, CancellationToken cancellation)
        {
            int entries;
            public int Skipped { get; private set; }
            public bool Limited { get; private set; }
            readonly string slug = app.ToLowerInvariant().Replace(' ', '-');

            // Files below a folder. Never enters a linked folder or returns an online-only file.
            List<FileInfo> Walk(string start, int depth)
            {
                var files = new List<FileInfo>();
                var waiting = new Stack<(DirectoryInfo At, int Depth)>();
                waiting.Push((new DirectoryInfo(start), 0));
                while (waiting.TryPop(out var next))
                {
                    try
                    {
                        foreach (var entry in next.At.EnumerateFileSystemInfos("*", Everything))
                        {
                            cancellation.ThrowIfCancellationRequested();
                            if (++entries > MaxEntries) { Limited = true; return files; }
                            if ((entry.Attributes & OnlineOnly) != 0) { Skipped++; continue; }
                            if (entry is FileInfo file) { files.Add(file); continue; }
                            if ((entry.Attributes & FileAttributes.ReparsePoint) != 0) Skipped++;
                            else if (next.Depth < depth) waiting.Push(((DirectoryInfo)entry, next.Depth + 1));
                        }
                    }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Skipped++; }
                }
                files.Sort((a, b) => string.CompareOrdinal(a.FullName, b.FullName));
                return files;
            }

            // Null for a missing file, or a link that is broken or leaves the folder being read.
            ModelFile? Open(string path)
            {
                try
                {
                    var file = new FileInfo(path);
                    if (!file.Exists || (file.Attributes & OnlineOnly) != 0) return null;
                    bool linked = (file.Attributes & FileAttributes.ReparsePoint) != 0;
                    if (linked && file.LinkTarget == null) return null;
                    if (Inspect(path, false) is not { } data || !data.Path.StartsWith(root + '\\', StringComparison.OrdinalIgnoreCase)) return null;
                    if (linked && (File.GetAttributes(data.Path) & OnlineOnly) != 0) return null;
                    return new(data.Path, data.Identity, data.Bytes);
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { return null; }
            }

            string Relative(string path) => Path.GetRelativePath(root, path).Replace('\\', '/');

            InstalledModel Model(string id, string name, string format, string folder, IEnumerable<string> paths, bool complete = true)
            {
                var files = new List<ModelFile>();
                foreach (var path in paths)
                {
                    if (Open(path) is { } file) files.Add(file);
                    else { complete = false; Skipped++; }
                }
                var status = complete && files.Count > 0 ? "ready" : "incomplete";
                var architecture = "";
                if (format == "GGUF" && files.Count > 0)
                {
                    var (valid, kind) = ReadGguf(files[0].Path);
                    if (!valid) status = "unreadable";
                    architecture = kind;
                }
                return new($"{slug}:{id}", app, name, format, status, architecture, folder, files.DistinctBy(f => f.Identity).Sum(f => f.Bytes), files);
            }

            public List<InstalledModel> ReadFoundry() => FoundryModels(Walk(root, 4));

            List<InstalledModel> FoundryModels(IEnumerable<FileInfo> files)
            {
                var found = new List<InstalledModel>();
                foreach (var file in files.Where(f => f.Name == "inference_model.json"))
                {
                    if (ReadJson(file.FullName) is not { ValueKind: JsonValueKind.Object } json || Text(json, "Name") is not { Length: > 0 } name) { Skipped++; continue; }
                    var folder = file.DirectoryName!;
                    var paths = Walk(folder, 4).Select(f => f.FullName).ToArray();
                    bool complete = paths.Any(p => p.EndsWith(".onnx", StringComparison.OrdinalIgnoreCase));
                    found.Add(Model(name, name, "Foundry Local", folder, paths, complete));
                }
                return found;
            }

            public List<InstalledModel> ReadFolders()
            {
                var files = Walk(root, MaxDepth);
                var found = FoundryModels(files);
                var known = found.Select(m => m.Folder + '\\').ToArray();
                found.AddRange(Group([.. files.Where(f => !known.Any(k => f.FullName.StartsWith(k, StringComparison.OrdinalIgnoreCase)))], root, "", file => file.Length > 0 ? file : Path.GetFileName(root)));
                return found;
            }

            public List<InstalledModel> ReadHuggingFace()
            {
                var found = new List<InstalledModel>();
                string[] repos;
                try { repos = [.. Directory.EnumerateDirectories(root, "models--*", Everything).Order(StringComparer.Ordinal)]; }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Skipped++; return found; }
                foreach (var repo in repos)
                {
                    cancellation.ThrowIfCancellationRequested();
                    var name = Path.GetFileName(repo)["models--".Length..].Replace("--", "/");
                    var snapshots = Path.Combine(repo, "snapshots");
                    if (!Directory.Exists(snapshots) || (File.GetAttributes(repo) & FileAttributes.ReparsePoint) != 0) continue;
                    var known = new HashSet<string>();
                    DirectoryInfo[] versions;
                    try { versions = [.. new DirectoryInfo(snapshots).EnumerateDirectories("*", Everything).OrderByDescending(d => d.LastWriteTimeUtc)]; }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { Skipped++; continue; }
                    foreach (var version in versions)
                    {
                        if ((version.Attributes & FileAttributes.ReparsePoint) != 0) { Skipped++; continue; }
                        foreach (var model in Group(Walk(version.FullName, MaxDepth), version.FullName, name + "/", file => file.Length > 0 ? $"{name}: {file}" : name))
                        {
                            // Two versions often link to the same data. List that once.
                            if (model.Files.Count > 0 && !known.Add(string.Join('|', model.Files.Select(f => f.Identity)))) continue;
                            bool repeat = found.Any(m => m.Id == model.Id);
                            var tag = version.Name[..Math.Min(8, version.Name.Length)];
                            found.Add(repeat ? model with { Id = $"{model.Id}@{tag}", Name = $"{model.Name} ({tag})" } : model);
                        }
                    }
                }
                return found;
            }

            // Turns weight files into models: split parts, separate data files and vision add-ons belong together.
            List<InstalledModel> Group(List<FileInfo> files, string start, string prefix, Func<string, string> title)
            {
                var found = new List<InstalledModel>();
                foreach (var folder in files.GroupBy(f => f.DirectoryName!))
                {
                    var here = Path.GetRelativePath(start, folder.Key).Replace('\\', '/');
                    string Id(string leaf) => prefix + (here == "." ? leaf : leaf.Length == 0 ? here : $"{here}/{leaf}");
                    IEnumerable<FileInfo> Ending(params string[] ends) => folder.Where(f => ends.Any(e => f.Name.EndsWith(e, StringComparison.OrdinalIgnoreCase)));

                    var gguf = Ending(".gguf").ToArray();
                    var addOns = gguf.Where(f => f.Name.StartsWith("mmproj", StringComparison.OrdinalIgnoreCase)).ToArray();
                    foreach (var model in gguf.Except(addOns).GroupBy(f => Split.Match(f.Name) is { Success: true } m ? $"{m.Groups[1].Value}|{m.Groups[3].Value}" : f.Name))
                    {
                        var parts = model.ToArray();
                        var split = Split.Match(parts[0].Name);
                        // Every part from 1 to the total must be there, once.
                        bool complete = !split.Success || int.Parse(split.Groups[3].Value) == parts.Length && parts.Select(p => int.Parse(Split.Match(p.Name).Groups[2].Value)).Order().SequenceEqual(Enumerable.Range(1, parts.Length));
                        var leaf = split.Success ? split.Groups[1].Value : Path.GetFileNameWithoutExtension(parts[0].Name);
                        found.Add(Model(Id(parts[0].Name), title(leaf), "GGUF", folder.Key, parts.Concat(addOns).Select(f => f.FullName), complete));
                    }

                    var onnx = Ending(".onnx").ToArray();
                    if (onnx.Length > 0 && folder.Any(f => f.Name == "genai_config.json"))
                        found.Add(Model(Id(""), title(here == "." ? "" : here), "ONNX", folder.Key, folder.Where(f => f.Name.Contains(".onnx", StringComparison.OrdinalIgnoreCase)).Select(f => f.FullName)));
                    else foreach (var graph in onnx)
                        found.Add(Model(Id(graph.Name), title(Path.GetFileNameWithoutExtension(graph.Name)), "ONNX", folder.Key,
                            folder.Where(f => f == graph || f.Name.StartsWith(graph.Name + ".", StringComparison.OrdinalIgnoreCase) || f.Name.StartsWith(graph.Name + "_", StringComparison.OrdinalIgnoreCase)).Select(f => f.FullName)));

                    var tensors = Ending(".safetensors").ToArray();
                    if (tensors.Length > 0) found.Add(Model(Id("safetensors"), title(here == "." ? "" : here), "Safetensors", folder.Key, tensors.Select(f => f.FullName)));
                    var torch = Ending(".pt", ".pth", ".ckpt").Concat(folder.Where(f => f.Name.StartsWith("pytorch_model", StringComparison.OrdinalIgnoreCase) && f.Extension == ".bin")).ToArray();
                    if (torch.Length > 0) found.Add(Model(Id("pytorch"), title(here == "." ? "" : here), "PyTorch", folder.Key, torch.Select(f => f.FullName)));
                }
                return found;
            }

            public List<InstalledModel> ReadOllama()
            {
                var found = new Dictionary<string, InstalledModel>(StringComparer.OrdinalIgnoreCase);
                // The newer folder wins. Older models can still be only in the other one.
                foreach (var store in new[] { "manifests-v2", "manifests" })
                {
                    var start = Path.Combine(root, store);
                    if (!Directory.Exists(start) || (File.GetAttributes(start) & FileAttributes.ReparsePoint) != 0) continue;
                    foreach (var file in Walk(start, 3))
                    {
                        var parts = Path.GetRelativePath(start, file.FullName).Split('\\');
                        if (parts.Length != 4) continue;
                        var host = parts[0].Replace("%3A", ":", StringComparison.OrdinalIgnoreCase);
                        var name = $"{parts[2]}:{parts[3]}";
                        if (host is "registry.ollama.ai" or "ollama.com") { if (parts[1] != "library") name = $"{parts[1]}/{name}"; }
                        else name = $"{host}/{parts[1]}/{name}";
                        if (found.ContainsKey(name)) continue;
                        found[name] = Open(file.FullName) is { } manifest && ReadOllamaManifest(manifest.Path) is { } json ? OllamaModel(name, json)
                            : new($"{slug}:{name}", app, name, "Unknown", "unreadable", "", root, 0, []);
                    }
                }
                return [.. found.Values];
            }

            string Blob(string digest) => Path.Combine(root, "blobs", digest.Replace(':', '-'));

            JsonElement? ReadOllamaManifest(string path)
            {
                if (ReadJson(path) is not { ValueKind: JsonValueKind.Object } json) return null;
                if (!json.TryGetProperty("manifests", out var list)) return json;
                if (list.ValueKind != JsonValueKind.Array) return null;
                // A list offers the same model for several engines. MLX is only for Apple computers.
                foreach (var entry in list.EnumerateArray().Take(16).Where(e => e.ValueKind == JsonValueKind.Object).OrderBy(e => Text(e, "runner") == "mlx" ? 1 : 0))
                {
                    if (Text(entry, "digest") is not { } digest || !Digest.IsMatch(digest) || Open(Blob(digest)) is not { } file) continue;
                    if (ReadJson(file.Path) is { ValueKind: JsonValueKind.Object } child && !child.TryGetProperty("manifests", out _)) return child;
                }
                return null;
            }

            InstalledModel OllamaModel(string name, JsonElement json)
            {
                var weights = new List<string>();
                bool complete = true, tensors = false;
                if (json.TryGetProperty("layers", out var layers) && layers.ValueKind == JsonValueKind.Array)
                    foreach (var layer in layers.EnumerateArray().Take(10_000))
                    {
                        if (layer.ValueKind != JsonValueKind.Object || Text(layer, "mediaType") is not { } type || !type.StartsWith("application/vnd.ollama.image.", StringComparison.Ordinal)) continue;
                        var kind = type[(type.LastIndexOf('.') + 1)..];
                        if (kind is not ("model" or "projector" or "adapter" or "draft" or "tensor")) continue;
                        if (Text(layer, "digest") is not { } digest || !Digest.IsMatch(digest)) { complete = false; continue; }
                        tensors |= kind == "tensor";
                        // The language model comes first, because its header names the architecture.
                        if (kind == "model") weights.Insert(0, Blob(digest)); else weights.Add(Blob(digest));
                    }
                // An online model has a name and settings here, but no weights.
                if (weights.Count == 0 && complete) return new($"{slug}:{name}", app, name, "None", "online", "", root, 0, []);
                bool safetensors = tensors || Text(json, "format") == "safetensors";
                return Model(name, name, safetensors ? "Safetensors" : "GGUF", Path.Combine(root, "blobs"), weights, complete);
            }
        }

        static string? Text(JsonElement json, string name) => json.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String ? value.GetString() : null;

        static JsonElement? ReadJson(string path)
        {
            try
            {
                if (new FileInfo(path).Length > MaxJson) return null;
                using var json = JsonDocument.Parse(File.ReadAllBytes(path));
                return json.RootElement.Clone();
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException) { return null; }
        }

        // Reads at most 64 KB. The architecture is normally the first setting in the file.
        static (bool Valid, string Architecture) ReadGguf(string path)
        {
            var bytes = new byte[1 << 16];
            int length;
            try
            {
                using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1);
                length = stream.ReadAtLeast(bytes, bytes.Length, false);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { return (false, ""); }
            if (length < 24 || !bytes.AsSpan(0, 4).SequenceEqual("GGUF"u8)) return (false, "");
            int at = 24;
            ulong settings = BitConverter.ToUInt64(bytes, 16);
            string? Read()
            {
                if (at + 8 > length) return null;
                ulong size = BitConverter.ToUInt64(bytes, at);
                at += 8;
                if (size > (ulong)(length - at)) return null;
                var text = Encoding.UTF8.GetString(bytes, at, (int)size);
                at += (int)size;
                return text;
            }
            for (ulong i = 0; i < Math.Min(settings, 64); i++)
            {
                if (Read() is not { } key || at + 4 > length) break;
                uint type = BitConverter.ToUInt32(bytes, at);
                at += 4;
                if (type == 8)
                {
                    if (Read() is not { } value) break;
                    if (key == "general.architecture") return (true, Regex.IsMatch(value, @"\A[\w.-]{1,40}\z") ? value : "");
                    continue;
                }
                int size = type switch { 0 or 1 or 7 => 1, 2 or 3 => 2, 4 or 5 or 6 => 4, 10 or 11 or 12 => 8, _ => 0 };
                if (size == 0) break;
                at += size;
            }
            return (true, "");
        }

        // Pack 4: Windows stores these times as pairs of 32-bit values.
        [StructLayout(LayoutKind.Sequential, Pack = 4)]
        struct FileDetails
        {
            public uint Attributes;
            public long Created, Accessed, Written;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "CreateFileW")]
        static extern SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr security, uint mode, uint flags, IntPtr template);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "GetFinalPathNameByHandleW")]
        static extern uint GetFinalPathName(SafeFileHandle file, StringBuilder path, uint size, uint flags);
        [DllImport("kernel32.dll", SetLastError = true, EntryPoint = "GetFileInformationByHandle")]
        static extern bool GetFileDetails(SafeFileHandle file, out FileDetails details);

        // Follows links and names the real file. Asks for no read or write access to its content.
        static (string Path, string Identity, long Bytes)? Inspect(string path, bool folder)
        {
            const uint shareAll = 7, openExisting = 3, folderAccess = 0x02000000;
            // This prefix allows paths over 260 characters, which model caches can reach.
            using var handle = CreateFile(@"\\?\" + Path.GetFullPath(path), 0, shareAll, IntPtr.Zero, openExisting, folder ? folderAccess : 0, IntPtr.Zero);
            if (handle.IsInvalid || !GetFileDetails(handle, out var details)) return null;
            var text = new StringBuilder(32_768);
            uint length = GetFinalPathName(handle, text, (uint)text.Capacity, 0);
            if (length == 0 || length >= text.Capacity) return null;
            var final = text.ToString();
            if (final.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) final = @"\\" + final[8..];
            else if (final.StartsWith(@"\\?\", StringComparison.Ordinal)) final = final[4..];
            return (final, $"{details.Volume:X8}-{details.IndexHigh:X8}{details.IndexLow:X8}", ((long)details.SizeHigh << 32) | details.SizeLow);
        }
    }
}
