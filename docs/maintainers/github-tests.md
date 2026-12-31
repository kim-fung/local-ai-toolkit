# Tests on GitHub

GitHub runs [this workflow](../../.github/workflows/tests.yml) for every pull request and every push to `main`. See the [latest results](https://github.com/kim-fung/local-ai-toolkit/actions/workflows/tests.yml).

A pull request from outside the project waits until a maintainer approves the run. A passing run covers only [the checks below](#what-it-checks).

## What it costs

GitHub says standard runners are [free and unlimited for public repositories](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#standard-github-hosted-runners-for-public-repositories). This workflow uses one, `windows-latest`. Larger runners cost money, even for public repositories. If this repository becomes private, runs count against the plan's [included usage](https://docs.github.com/en/billing/concepts/product-billing/github-actions). Checked 23 December 2026.

## Editing the workflow

Keep `pwsh -NoProfile -File` on each line. Some passing tests check that a command is refused with exit 2. Without the separate process, GitHub can read that leftover 2 as a failure.

## What it checks

| Job | Checks | Time on the test PC |
|---|---|---:|
| Docs, skills and file checks | Links between pages, unwanted files, skill layout, and matching versions and licenses | 36 seconds |
| Command line and starters | `lait` commands with made-up data, and creating starter projects without opening them | 5.5 minutes |
| .NET and Node code | Building and running the shared code, building new projects, adding and removing search in sample apps, and the MCP server | 2.6 minutes |
| .NET 10 | The `lait` tool, MCP server, two hardware samples, Local AI Explorer and the Foundry Local app built with the .NET 10 SDK. Explorer is not opened | Not timed |

The times come from one Windows PC on 23 December 2026, before the workflow first ran on GitHub. They leave out the MCP server and the .NET 10 job, added later. All 13 commands exited 0 in a new copy with only the latest commit, as GitHub's checkout does. The PC used Windows x64, PowerShell 7, .NET SDK 11.0.101 and Node 26.15.1. The package folder started empty and web proxy settings pointed nowhere, so normal package downloads would have failed.

These checks need no model, private package feed, GPU, NPU or secret.

**Not covered:** real models, WinUI and WPF windows, a packaged Electron app, GPU and NPU use, other PCs and coding agents. A green result does not mean an app is ready to ship.

**Left out on purpose:** [`check-distribution.ps1`](../../tools/check-distribution.ps1). It exits 2 while a release is on hold, which is expected. It also reports drift when a reviewed file changes. That needs a maintainer's decision, not an automatic pass or fail.

## Repository settings

In **Settings > Actions > General**, the workflow relies on these choices:

- Only actions created by GitHub can run, and each must use a full commit ID.
- The workflow token can only read the repository, and Actions cannot create or approve pull requests.
- Runs from every outside contributor need approval.

To stop the tests, turn Actions off on that page or delete the workflow file. GitHub explains each choice in [Managing Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository).

## The website

A second [workflow](../../.github/workflows/pages.yml) publishes the `site` folder with GitHub Pages when a push to `main` changes it. It never runs for pull requests. Unlike the tests, it can write to Pages, but not to the repository. In **Settings > Pages**, the source must be **GitHub Actions**. Only the `site` folder and the social image are published, so its links to the docs go to GitHub.

## Risks

- **Pull requests run other people's code.** They can change the scripts and the workflow itself. Read the changes, including `.github/`, before you approve a run. The code runs on a temporary GitHub machine with internet access.
- **Never switch to `pull_request_target`.** It runs with the main repository's trust and can expose secrets or write access to a pull request.
- **Add no secrets.** These tests do not need any. The test workflow can only read the repository, and checkout does not leave its token in the Git settings.
- **Do not use your own PC as a runner.** A pull request could run code on it.
- **`windows-latest` changes over time.** A test can start failing with no change in this repository.
- **GitHub's machines differ from the test PC.** They have short temporary folder names, a different drive, slower CPUs and Node 24 instead of Node 26.
- **A newer push cancels the older run** for the same branch or pull request. A quick second push to `main` can leave the first commit untested.

## What the runner provides

From GitHub's [`windows-latest` software list](https://github.com/actions/runner-images/blob/main/images/windows/Windows2025-VS2026-Readme.md), image 20261213.340.1, read on 23 December 2026:

| Tool | On the image | This repository needs |
|---|---|---|
| PowerShell | 7.6.11 | 7.4 or later |
| .NET SDK | 11.0.101, among others | 11.0.101 |
| Node.js | 22.24.0 by default, 24.24.0 cached | 22 or later |

The setup steps should reuse these copies. If a future image drops one, the step downloads it from its official source.

## Check the pinned actions

A version tag can be moved. A full commit ID cannot, so the workflows use IDs and keep the version in a comment. On 23 December 2026 (30 December for the two Pages actions) each ID matched its tag in the official repository:

| Action | Version | Release |
|---|---|---|
| `actions/checkout` | v7.0.1 | [Release](https://github.com/actions/checkout/releases/tag/v7.0.1) |
| `actions/setup-dotnet` | v6.1.0 | [Release](https://github.com/actions/setup-dotnet/releases/tag/v6.1.0) |
| `actions/setup-node` | v7.2.0 | [Release](https://github.com/actions/setup-node/releases/tag/v7.2.0) |
| `actions/upload-pages-artifact` | v5.0.1 | [Release](https://github.com/actions/upload-pages-artifact/releases/tag/v5.0.1) |
| `actions/deploy-pages` | v5.0.1 | [Release](https://github.com/actions/deploy-pages/releases/tag/v5.0.1) |

Check again before use:

```powershell
git ls-remote https://github.com/actions/checkout refs/tags/v7.0.1
git ls-remote https://github.com/actions/setup-dotnet refs/tags/v6.1.0
git ls-remote https://github.com/actions/setup-node refs/tags/v7.2.0
git ls-remote https://github.com/actions/upload-pages-artifact refs/tags/v5.0.1
git ls-remote https://github.com/actions/deploy-pages refs/tags/v5.0.1
```

If a line ending in `^{}` also appears, use that ID. To update, read the release notes, then change the ID and the comment together.
