# Security and privacy

Local AI Toolkit `1.0.0-beta.1` is a source-only beta candidate. Include the affected version or revision in any private report. See the [support matrix](docs/compatibility.md) for tested scope. No response time, fix deadline or backport is promised.

## If something unexpected happens

1. Stop the operation. Do not repeat an unexpected write, network call, device inspection or model download to confirm it.
2. If data or credentials may have been exposed, follow your organization's incident process and revoke or rotate affected credentials.
3. Keep notes private. Never put suspected vulnerabilities in issues, discussions, comments, public forks, commits or pull requests.

## Reporting privately

GitHub private vulnerability reporting is enabled. Sign in and [report a vulnerability privately](https://github.com/kim-fung/local-ai-toolkit/security/advisories/new), or choose **Security > Advisories > Report a vulnerability** in the official repository. End-to-end delivery and notifications have not been independently tested.

If the repository is private, the button is missing or the form fails, keep the information private and try again later. Do not open an issue, even to request contact. There is no alternative project reporting channel.

Give the affected component, revision, likely impact and safe observations using fictional data. Keep follow-up in the private GitHub report. Never send credentials, real prompts, documents, machine identifiers, personal paths, screenshots or raw logs.

## Using the toolkit safely

- Review scripts, previews and generated code before authorizing changes. Planning does not authorize device inspection, file access, downloads or inference.
- Keep execution policy intact. If blocked, follow your organization's approved process. See [installation options](docs/install.md).
- Verify model sources and files and review third-party licenses. Treat model output as untrusted until reviewed.
- Local app inference does not make your coding agent local. Check its data policies separately.
