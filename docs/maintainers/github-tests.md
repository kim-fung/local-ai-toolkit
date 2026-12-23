# Run the tests on GitHub (draft)

**This workflow has never run on GitHub.** GitHub Actions is off for this repository. This page holds a draft for the owner to turn on later. Nothing here runs by itself.

The commands passed on one Windows PC in a fresh copy of the repository. [See what ran](#what-it-checks). That does not prove they pass on GitHub's machines.

## What it costs

GitHub says standard runners are [free and unlimited for public repositories](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#standard-github-hosted-runners-for-public-repositories). This draft uses one, `windows-latest`. Larger runners cost money, even for public repositories. If this repository becomes private, runs count against the plan's [included usage](https://docs.github.com/en/billing/concepts/product-billing/github-actions). Checked 23 December 2026.

## The workflow

```yaml
name: Tests

on:
  pull_request:
  push:
    branches: [main]

permissions:
  contents: read

concurrency:
  group: tests-${{ github.ref }}
  cancel-in-progress: true

env:
  DOTNET_CLI_TELEMETRY_OPTOUT: '1'
  DOTNET_NOLOGO: '1'

defaults:
  run:
    shell: pwsh

jobs:
  repository:
    name: Docs, skills and file checks
    runs-on: windows-latest
    timeout-minutes: 15
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - run: pwsh -NoProfile -File tools/check-docs.ps1
      - run: pwsh -NoProfile -File tools/test-docs.ps1
      - run: pwsh -NoProfile -File tools/check-source-tree.ps1
      - run: pwsh -NoProfile -File tools/test-source-tree.ps1
      - run: pwsh -NoProfile -File tools/check-skill.ps1
      - run: pwsh -NoProfile -File tools/check-preview.ps1
      - run: pwsh -NoProfile -File tools/test-preview.ps1

  command-line:
    name: Command line and starters
    runs-on: windows-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-dotnet@0f4a354dd5547a28c70b7853dbd95d5b67886e73 # v6.1.0
        with:
          dotnet-version: '11.0.101'
          check-latest: false
      - run: pwsh -NoProfile -File tools/test-cli.ps1
      - run: pwsh -NoProfile -File tools/test-starter.ps1

  code:
    name: .NET and Node code
    runs-on: windows-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-dotnet@0f4a354dd5547a28c70b7853dbd95d5b67886e73 # v6.1.0
        with:
          dotnet-version: '11.0.101'
          check-latest: false
      - uses: actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce # v7.2.0
        with:
          node-version: '24'
          package-manager-cache: false
      - run: pwsh -NoProfile -File src/test.ps1 -WithNode
      - run: pwsh -NoProfile -File tools/test-generated.ps1
      - run: pwsh -NoProfile -File tools/test-integration.ps1 -BuildFixtures
      - run: pwsh -NoProfile -File examples/node-semantic/test.ps1
```

Keep `pwsh -NoProfile -File` on each line. Some passing tests check that a command is refused with exit 2. Without the separate process, GitHub can read that leftover 2 as a failure.

## What it checks

| Job | Checks | Time on the test PC |
|---|---|---:|
| Docs, skills and file checks | Links between pages, unwanted files, skill layout, and matching versions and licenses | 36 seconds |
| Command line and starters | `lait` commands with made-up data, and creating starter projects without opening them | 5.5 minutes |
| .NET and Node code | Building and running the shared code, building new projects, and adding and removing search in sample apps | 2.6 minutes |

All 13 commands exited 0 on 23 December 2026. They ran in a new copy with only the latest commit, as GitHub's checkout does. The PC used Windows x64, PowerShell 7, .NET SDK 11.0.101 and Node 26.15.1. The package folder started empty and web proxy settings pointed nowhere, so normal package downloads would have failed. The setup steps, time limits and Node 24 were not tested. A YAML parser read the draft without errors, but only GitHub can check that the workflow itself is valid.

These checks need no model, private package feed, GPU, NPU or secret.

**Not covered:** real models, WinUI and WPF windows, a packaged Electron app, GPU and NPU use, other PCs and coding agents. A green result does not mean an app is ready to ship.

**Left out on purpose:** [`check-distribution.ps1`](../../tools/check-distribution.ps1). It exits 2 while a release is on hold, which is expected. It also reports drift when a reviewed file changes. That needs a maintainer's decision, not an automatic pass or fail.

## Turn it on

Turning on Actions is the owner's decision.

1. Check that the [action versions](#check-the-pinned-actions) and the [installed tools](#what-the-runner-provides) below are still right.
2. In the repository, open **Settings > Actions > General**. GitHub explains each choice in [Managing Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository).
3. Choose the option that allows your own actions and selected others. Then allow only actions created by GitHub.
4. Turn on **Require actions to be pinned to a full-length commit SHA**.
5. Under workflow permissions, choose read access. Do not let Actions create or approve pull requests.
6. For pull requests from forks, choose **Require approval for all external contributors**.
7. The commit guard rejects files in `.github/workflows/`. Change that rule on purpose, in its own reviewed commit. Do not skip the guard.
8. Save the YAML above as `.github/workflows/tests.yml` on a branch and open a pull request.
9. Read the full log of the first run. Fix problems before you make these checks required for merging.

To stop it, turn Actions off in the same settings page or delete the file.

## Risks

- **Pull requests run other people's code.** They can change the scripts and the workflow itself. Read the changes, including `.github/`, before you approve a run. The code runs on a temporary GitHub machine with internet access.
- **Never switch to `pull_request_target`.** It runs with the main repository's trust and can expose secrets or write access to a pull request.
- **Add no secrets.** These tests do not need any. The workflow can only read the repository, and checkout does not leave its token in the Git settings.
- **Do not use your own PC as a runner.** A pull request could run code on it.
- **`windows-latest` changes over time.** A test can start failing with no change in this repository.
- **GitHub's machines differ from the test PC.** Expect possible problems with short temporary folder names, a different drive, slower CPUs and Node 24 instead of Node 26.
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

A version tag can be moved. A full commit ID cannot, so the workflow uses IDs and keeps the version in a comment. On 23 December 2026 each ID matched its tag in the official repository:

| Action | Version | Release |
|---|---|---|
| `actions/checkout` | v7.0.1 | [Release](https://github.com/actions/checkout/releases/tag/v7.0.1) |
| `actions/setup-dotnet` | v6.1.0 | [Release](https://github.com/actions/setup-dotnet/releases/tag/v6.1.0) |
| `actions/setup-node` | v7.2.0 | [Release](https://github.com/actions/setup-node/releases/tag/v7.2.0) |

Check again before use:

```powershell
git ls-remote https://github.com/actions/checkout refs/tags/v7.0.1
git ls-remote https://github.com/actions/setup-dotnet refs/tags/v6.1.0
git ls-remote https://github.com/actions/setup-node refs/tags/v7.2.0
```

If a line ending in `^{}` also appears, use that ID. To update, read the release notes, then change the ID and the comment together.
