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
using System.Collections.Generic;
using System.Text.RegularExpressions;

namespace Lait.Integration
{
    /// <summary>
    /// How to use an installed model. Status is starter, local_server, not_chat, untested, none or unavailable.
    /// The advice comes from the file type and the app that saved it. No model was run to write it.
    /// </summary>
    public sealed record ModelGuide(string Status, string Route, IReadOnlyList<string> Steps, IReadOnlyList<string> Files, string CSharp, string JavaScript)
    {
        /// <summary>Names come from files other people made. Replaces characters that could disturb a screen.</summary>
        public static string Clean(string text) => Regex.Replace(text, @"[\p{C}\p{Zl}\p{Zp}]", "?");

        static readonly Regex OtherKind = new(@"bert|t5encoder|(?<![a-z])(embed(ding|der)?s?|gte|bge|e5|minilm|rerank(er)?|whisper|parakeet)(?![a-z])", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

        /// <summary>False for models that only make search numbers, rank text or write down speech. Judged by name and kind, so it can be wrong.</summary>
        public static bool CanChat(InstalledModel model) => !OtherKind.IsMatch(model.Architecture) && !OtherKind.IsMatch(model.Name);

        /// <summary>One word for PowerShell. Names come from files, so anything unusual is quoted.</summary>
        public static string Quote(string text) => Regex.IsMatch(text, @"\A[\w.:/][\w.:/@-]*\z") ? text : $"'{Clean(text).Replace("'", "''")}'";

        /// <summary>
        /// Previews a new app that uses this model. Run it in a copy of Local AI Toolkit. A model outside the usual folders
        /// also needs the folder it was found in, and then has another ID.
        /// </summary>
        public static string MakeAppCommand(InstalledModel model, string folder = "") =>
            $"./lait models use --id {Quote(folder.Length > 0 && model.App != ModelScan.Other ? "other-folder:" + model.Name : model.Id)}{(folder.Length > 0 ? " --directory " + Quote(folder) : "")} --destination $HOME\\MyApp";

        static string MakeApp(InstalledModel model) => $"In a copy of Local AI Toolkit, preview a new app that uses this model: {(model.App == ModelScan.Other ? MakeAppCommand(model, "FOLDER") + " (FOLDER is the one you looked in)" : MakeAppCommand(model))}";

        static ModelGuide Only(string status, string route, params string[] steps) => new(status, route, steps, [], "", "");

        public static ModelGuide For(InstalledModel model)
        {
            if (model.Status == "online") return Only("unavailable", "Not saved on this PC. Ollama runs it online", "Choose a model whose files are saved on this PC.");
            if (model.Status != "ready") return Only("unavailable", "Files are missing or could not be read",
                $"Check this model in {(model.App == ModelScan.Other ? "the app you got it from" : model.App)}, or download it again.", "Then list your models again.");
            if (model.Format is "GGUF" or "Foundry Local" && !CanChat(model))
                return Only("not_chat", "Not a chat model. It looks made for search, ranking or speech", "Chat code will not work with it. The toolkit has no ready code for this kind of model yet.",
                    model.App is ModelScan.Ollama or ModelScan.LmStudio ? $"If it makes embeddings, {model.App} offers them at http://127.0.0.1:{(model.App == ModelScan.Ollama ? 11434 : 1234)}/v1/embeddings." : "Its publisher's page says what it needs and returns.");
            switch (model.Format)
            {
                case "Foundry Local":
                    return Only("starter", "Should run with Foundry Local", MakeApp(model),
                        $"Or, in a Foundry Local app you already made with the toolkit, add: --model {Quote(model.Name)}" +
                        (model.Cache.Length > 0 ? $" --cache \"{model.Cache}\"" : " --cache FOLDER, with the Foundry Local folder you looked in"));
                case "GGUF" when model.App is ModelScan.Ollama or ModelScan.LmStudio:
                    bool ollama = model.App == ModelScan.Ollama;
                    int port = ollama ? 11434 : 1234;
                    // LM Studio uses its own short names, which its files do not give.
                    var name = ollama ? Clean(model.Name) : "NAME";
                    var steps = new List<string>
                    {
                        MakeApp(model),
                        "Or use it in an app you already have. " + (ollama ? "Start Ollama." : "Start the server in LM Studio, on the Developer page, or in Bionic, under Settings > Local Model API."),
                        "Add one helper file to your project: LocalServer.cs for .NET 8 or later, or local-server.mjs for Node.js.",
                        ollama ? "Run the code below. It lists the models Ollama offers, then sends one message."
                            : "Run the listing part of the code below. Replace NAME with the name LM Studio shows, then send a message.",
                        $"Your code only contacts this PC, but {model.App} can be set up to use online models. Check its settings before sending private text.",
                        $"If {model.App} uses another port, change {port}."
                    };
                    return new("local_server", $"Should run in {model.App}", steps, new[] { "src/LocalServer/LocalServer.cs", "src/LocalServer/local-server.mjs" },
                        $"using var server = new Lait.Integration.LocalServer({port});\nConsole.WriteLine(string.Join(\"\\n\", await server.ListAsync()));\nConsole.WriteLine(await server.AskAsync(\"{name}\", \"Say hello.\"));",
                        $"import {{ listModels, ask }} from './local-server.mjs';\nconsole.log(await listModels({port}));\nconsole.log(await ask({port}, \"{name}\", \"Say hello.\"));");
                case "GGUF":
                    return Only("untested", "May run in llama.cpp, if it supports this kind of model",
                        "llama.cpp can open this file directly: llama-server -m FILE", "The toolkit has not tested this route.");
                case "ONNX":
                    return Only("untested", "May run with Windows ML or ONNX Runtime",
                        "Read examples/windows-ml-providers/README.md in the toolkit for running an ONNX model with Windows ML.",
                        "Find out from its publisher what the model expects as input and gives as output. The file alone does not say.");
                default:
                    return Only("none", "No ready route in this toolkit", $"The toolkit has no ready route for {model.Format} files.",
                        "Look for a GGUF or ONNX version from the same publisher.");
            }
        }
    }
}
