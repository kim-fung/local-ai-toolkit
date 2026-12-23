# Third-party notices

The [project MIT license](LICENSE) covers original contributions. When redistributing an example, keep the applicable notices with it. The [shared notice](NOTICE.md) contains the Microsoft copyright and permission notices for the following code references. The links identify the versions reviewed, including possible sources for earlier implementations.

| Example | Code and terms | Differences from reference |
|---|---|---|
| Foundry Local | [Streaming sample](https://github.com/microsoft-foundry/foundry-samples/blob/88729d176db386f94617669a0dff48f9ba69f322/samples/csharp/foundry-local/native-chat-completions/Program.cs#L85-L108) · [MIT](https://github.com/microsoft-foundry/foundry-samples/blob/88729d176db386f94617669a0dff48f9ba69f322/LICENSE) | Bounded summarization request and separate response collector. |
| Windows ML and modern OCR | [Tensor example](https://github.com/MicrosoftDocs/windows-ai-docs/blob/0483b2b4b5d6dc0d70a985b6a553bf30b2cc62e4/docs/models/get-started-onnx-winui.md), [recognition](https://github.com/MicrosoftDocs/windows-ai-docs/blob/0483b2b4b5d6dc0d70a985b6a553bf30b2cc62e4/docs/apis/text-recognition.md), [registration](https://github.com/MicrosoftDocs/windows-ai-docs/blob/1255c193d5325791c2b31a742564e56b31ffc34f/docs/new-windows-ml/register-execution-providers.md), [selection](https://github.com/MicrosoftDocs/windows-ai-docs/blob/fc47ed0858a47312b57935a5e29681c58ad959ee/docs/new-windows-ml/select-execution-providers.md) · [MIT for code](https://github.com/MicrosoftDocs/windows-ai-docs/blob/0483b2b4b5d6dc0d70a985b6a553bf30b2cc62e4/LICENSE-CODE) | Output validation, provider filtering and asynchronous recognition with readiness checks. |
| Classic OCR | [File recognition](https://github.com/microsoft/Windows-universal-samples/blob/4eb2fcb499c5bc549e918920cfd2b64396a650d9/Samples/OCR/cs/OcrFileImage.xaml.cs) · [MIT](https://github.com/microsoft/Windows-universal-samples/blob/4eb2fcb499c5bc549e918920cfd2b64396a650d9/LICENSE) | Preserve recognized lines in local results. |
| ONNX Runtime | [v1.30.1 MIT](https://github.com/microsoft/onnxruntime/blob/411c70686dda07704aa1cb99f72ac8b7b6b8b0b0/LICENSE) | Reference for tensor scoring. Check separate terms for third-party components before bundling a runtime. |

The byte mapping in `examples/cached-qwen/Tokenizer.cs` and `examples/local-caption/Caption.cs` follows the [OpenAI GPT-2 convention](https://github.com/openai/gpt-2/blob/9b63575ef42771a015060c964af2c3da4cf7c8ab/src/encoder.py). Keep the [OpenAI Modified MIT license](docs/gpt2-license.txt) with either implementation.

## Historical Qwen tokenizer expression

The earlier split expression in `examples/cached-qwen/Tokenizer.cs` (commit `ce381f4`) corresponds to the [Qwen2 pre-tokenizer expression in Transformers](https://github.com/huggingface/transformers/blob/a30413b78feed68da5c486746f745db092bfdf9a/src/transformers/models/qwen2/tokenization_qwen2.py), modified to use ASCII letter and digit classes in C#. Commit `862632d` replaced the expression with a fixture-specific scanner. Keep the following credit and [Apache License 2.0](docs/transformers-license.txt) with copies of the earlier expression.

Copyright 2024 The Qwen team, Alibaba Group and The HuggingFace Inc. team. All rights reserved.

## External dependencies

The source archive excludes downloaded dependencies, model weights, datasets and runtime binaries. Review the [package register](docs/package-licenses.md) and [dependency inventory](docs/dependency-notices.md) before obtaining or redistributing external components. A code license does not cover all material published on the same website.
