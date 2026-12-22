# Security

Windows Local AI `0.59.0-preview.1` is a preview. There is currently no channel for reporting security concerns, and no response or fix timeline is offered. Do not post suspected vulnerabilities, credentials or private data in a public or shared place.

If something behaves unexpectedly, such as an unplanned file write, network access or model download:

1. Stop the operation. Do not repeat it to confirm the effect.
2. If a credential or private data may be exposed, follow your organization's incident process and rotate the credential.
3. Keep your notes private and remove personal data, paths and machine identifiers from them.

## Using the toolkit safely

- Review scripts, previews and generated code before approving execution or changes.
- Verify model files and check the licenses and sources of third-party components.
- Your coding agent has its own data policies. Local app inference does not make the agent local.
- Treat model output as untrusted until a person has checked it.
