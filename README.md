# Claudex Team Bootstrap

One Windows command installs Claude Code and a pinned, checksum-verified CLIProxyAPI, runs per-user authentication, discovers the models actually exposed by the account, verifies model/effort combinations with tiny real requests, and installs provider-qualified launchers plus RAM-safe worker profiles.

It does **not** copy credentials between teammates, overwrite official Codex credentials, or touch existing Claude Code `SessionStart` hooks.

## Quick start

Requirements: Windows 10/11, PowerShell 5.1+, internet access, a ChatGPT plan that can authenticate Codex, and either an Anthropic Console API key or an explicitly accepted experimental Claude subscription-OAuth path.

Open PowerShell in this folder and run:

```powershell
.\setup.cmd
```

The recommended team path prompts for an Anthropic Console API key with hidden input, then opens the CLIProxyAPI Codex OAuth flow. Each person authenticates their own accounts. After success, open a new terminal and run:

```powershell
claudex
```

Other launchers include `claudeluna`, `claudeterra`, `claudesol`, `claudehaiku`, `claudesonnet`, `claudeopus`, and `claudefable`. A launcher fails clearly when its model family or requested effort did not pass a real request for that account.

## Both browser OAuth flows (experimental)

This single command launches Codex OAuth and then Claude subscription OAuth:

```powershell
.\setup.cmd -AuthMode SubscriptionOAuthExperimental
```

That path is deliberately gated. Anthropic states that third parties may not offer Claude.ai subscription login or route Free/Pro/Max credentials on users' behalf. Use the Console API-key path for a company deployment unless your legal/security owner approves otherwise. OpenAI documents ChatGPT sign-in for official Codex clients, not CLIProxyAPI, so the proxy Codex OAuth path is also third-party and unsupported by OpenAI.

Primary references:

- [Claude Code installation](https://code.claude.com/docs/en/installation)
- [Anthropic authentication and credential-use policy](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use)
- [Claude Code LLM gateway configuration](https://code.claude.com/docs/en/llm-gateway)
- [OpenAI Codex CLI installation and sign-in](https://github.com/openai/codex#installing-and-running-codex-cli)
- [CLIProxyAPI Claude login flags](https://help.router-for.me/configuration/provider/claude-code)
- [Pinned CLIProxyAPI release](https://github.com/router-for-me/CLIProxyAPI/releases/tag/v7.2.74)

## What setup changes

- Installs Claude Code from Anthropic if missing.
- Downloads CLIProxyAPI `7.2.74` from its GitHub release and verifies hard-coded reviewed archive/executable SHA-256 hashes and cross-checks the upstream checksum manifest.
- Stores per-user proxy credentials under `%USERPROFILE%\.claude\claudex\proxy\auth` with a restricted Windows ACL.
- Binds the proxy only to `127.0.0.1`; disables remote management, request logs, debug logs, and usage statistics.
- Uses explicit aliases (`codex--luna`, `codex--terra`, `codex--sol`, `claude--haiku`, and so on) to prevent provider-name collisions.
- Writes a structured verification report and capability manifest under `%USERPROFILE%\.claude\claudex`.
- Creates only worker profiles whose exact model ID and effort passed a real request.
- Adds a marked block to `%USERPROFILE%\.claude\CLAUDE.md` and merges owned hooks into `settings.json` without modifying `SessionStart`.
- Adds `%USERPROFILE%\.claude\claudex\bin` to the user PATH.

Plain `claude` keeps its native authentication and is not pointed at the proxy. The `claudex*` wrappers set gateway variables only for their own process.

A passing capability means the pinned proxy accepted a real request and returned the requested provider-qualified alias or exact model. The report labels provider and effort evidence explicitly. Raw request/debug logs stay disabled, so the installer does not pretend it observed private upstream internals that the proxy does not expose.

## RAM and concurrency policy

The PreToolUse hook checks **available physical RAM** immediately before every Agent/Task spawn:

| Available RAM | New-worker limit |
|---|---:|
| 12 GB or more | 3 |
| 8 to under 12 GB | 2 |
| 6 to under 8 GB | 1 Luna/lightweight worker only |
| Under 6 GB | 0 |

If browsers, Docker, or recognizable local dev servers use at least 2 GB combined, the hook applies the next stricter tier. These are admission limits, not memory reservations. Sol xhigh/max has a separate global one-at-a-time lock.

## Operations

```powershell
.\doctor.cmd
.\doctor.cmd -RepairSlots   # explicitly clears stale worker and Sol locks
.\update.cmd               # redeploy managed files; does not rerun OAuth
.\setup.cmd -Reauth        # rerun authentication and real-request verification
.\uninstall.cmd
.\uninstall.cmd -RemoveCredentials
```

`uninstall.cmd` removes only manifest-owned hooks, profiles, PATH entry, and the marked CLAUDE.md block. Credentials are preserved unless `-RemoveCredentials` is explicitly supplied.

## Publish this repo

Do not run setup before committing; runtime credentials live outside the repo, but keeping publishing and installation separate is cleaner.

With GitHub CLI:

```powershell
git init
git add .
git commit -m "Add Claudex team bootstrap"
gh repo create YOUR-ORG/claudex-team-bootstrap --private --source . --remote origin --push
```

Without GitHub CLI, create an empty private repo in GitHub, then:

```powershell
git init
git add .
git commit -m "Add Claudex team bootstrap"
git branch -M main
git remote add origin https://github.com/YOUR-ORG/claudex-team-bootstrap.git
git push -u origin main
```

Before pushing, run `.\test.cmd` and review [SECURITY.md](SECURITY.md).
