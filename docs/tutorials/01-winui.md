# 1. Build a first WinUI app: Office guide

Start with a question that has a known answer. You can finish the keyword path without a model.

**Checked — preview only:**

```powershell
./winai guide -Goal winui
./winai examples run winui
./winai new search --framework winui
```

The second command previews launching the existing example. The third previews creating a separate starter if you prefer your own project. Leave it in preview for this exercise: the example launcher targets the checkout, not a generated project.

1. On Windows x64, review the [Office guide build](../../examples/winui-local-ai/README.md) and [eight archive pins](../../examples/winui-local-ai/feed.csv). With build approval and the listed SDK, .NET runtime and archives already available, follow the local feed and Release build steps there. Skip the direct launch if using the CLI. Keep the whole output tree; app-local Windows App SDK files don't replace the required .NET runtime.
2. Return to the checkout root. After reviewing the executable and approving launch, run `./winai examples run winui -RunLocal`. A successful launch isn't a search test.
3. Leave MiniLM off. Choose the electric car question, then **Find notice**. Expect **Parking garage**. Switch to the pool question: the previous result must clear and a fresh search must find no curated notice.
4. For your own version, trace the preset selection in [App.xaml.cs](../../examples/winui-local-ai/App.xaml.cs) to [ISearch](../../examples/winui-local-ai/Search.cs). Keep the request identity check when replacing the provider. Reject a result that arrives after switching questions.

**Example evidence:** the project records keyword and cached MiniLM smoke passes, not installed-app or accessibility acceptance. Stay with keywords if the pack isn't available. Next: [compare ranking methods](02-search.md).
