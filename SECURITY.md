# Security

Local AI Toolkit `1.0.0-beta.1` is an unreleased source candidate. **There is currently no active reporting channel.** No response or fix timeline is promised.

The planned channel is GitHub private vulnerability reporting. Once enabled and verified, use **Security → Advisories → Report a vulnerability** on the official repository. If that option is unavailable, keep details private. Never disclose security concerns through Issues, Discussions, pull requests or public comments. GitHub `noreply` addresses are for commit attribution and cannot receive reports.

If something behaves unexpectedly, such as an unplanned file write, network access or model download:

1. Stop the operation. Do not repeat it to confirm the effect.
2. If a credential or private data may be exposed, follow your organization's incident process and rotate the credential.
3. Keep your notes private and remove personal data, paths and machine identifiers from them.

## Using the toolkit safely

- Review scripts, previews and generated code before approving execution or changes.
- Give separate permission for device inspection. A request to plan an integration does not authorize reading device inventory or starting a model.
- Keep your execution policy intact. If a script is blocked, stop and follow your organization's approved process. See [installation options](docs/install.md).
- Verify model files and check the licenses and sources of third-party components.
- Your coding agent has its own data policies. Local app inference does not make the agent local.
- Treat model output as untrusted until a person has checked it.
