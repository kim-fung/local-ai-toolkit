# Changelog

## 0.69.0-preview.1

- Try the [offline demo](README.md#try-offline-search-without-a-model), then preview a .NET search project. Search starters now require all terms in a single notice, including short terms.
- Choose [managed or manual installation](docs/install.md). Managed editor routes share the Copilot project folder. Review older starter files before upgrading.
- Copy the [source libraries](docs/components.md) with their declared dependencies. JavaScript keyword search now matches both lowercase forms of Greek sigma. Undo still recognizes the previous unmodified adapter.
- Check [model evidence](docs/catalog.md) separately from runtime readiness. A cached model alone cannot establish zero-network startup.
- Review the [WinUI prerequisites](examples/winui-local-ai/README.md) before building and check [distribution restrictions](docs/distribution.md) before sharing.

## 0.59.0-preview.1

- Start with a model-free keyword search and compare the actual output with the [quick start](README.md#try-offline-search-without-a-model).
- Try the [.NET and JavaScript readers](docs/components.md) for bounded search that rechecks access and returns the whole matching passage. These are source-level preview APIs. Existing single-file adapters remain available.
- Check local model packs and review runtime options before starting an inference workload. File integrity and runtime execution are separate checks.
- Compare activity in Local AI Explorer and use the offline guide to choose a working example.
- Keep caption suggestions separate from saved text. The manual fallback requires an explicit unavailable result and current permission.

## 0.49.0-preview.1

Preview release under the [MIT License](LICENSE).

- Coding agent skills for planning, verifying and migrating local AI features.
- A PowerShell CLI with a model-free keyword demo, project previews and local model file verification.
- Reversible search and feature adapters for existing .NET and Node projects.
- WinUI 3, .NET and Electron starters.
- Sample applications, including Local AI Explorer, tutorials and an offline guide.

See [compatibility](docs/compatibility.md) for what has been checked and [scope and limitations](ROADMAP.md) before relying on a feature. If you customized a generated project or integration, keep your copy and review a fresh preview before updating it.
