# Claudex Team Bootstrap

Windows bootstrap for a local Claude Code + CLIProxyAPI setup that can route verified `codex--*` and `claude--*` aliases, generate worker profiles, and keep worker spawning inside a RAM-aware safety policy.

This repository contains no credentials, tokens, OAuth callbacks, installed binaries, or populated capability reports. Every person signs in to their own accounts on their own machine.

## Subscription setup: Claude + Codex

Use this command if you intend to use your own Claude subscription and your own ChatGPT/Codex account through the local proxy:

```powershell
git clone https://github.com/Kuu44/claudex-team-bootstrap.git
cd claudex-team-bootstrap
.\setup.cmd -AuthMode SubscriptionOAuthExperimental
```

The script asks you to type an acknowledgement, then starts the interactive Codex browser login and the interactive Claude browser login. Do not use another person's browser session, credentials, or auth files.

After setup finishes, open a new terminal and run:

```powershell
claudex
```

Useful explicit launchers are `claudeluna`, `claudeterra`, `claudesol`, `claudehaiku`, `claudesonnet`, `claudeopus`, and `claudefable`. A launcher only works when that model family and effort level passed the setup's real request check for the current account.

## Important policy and security note

The subscription command above is an explicit, per-user local opt-in. It is not an officially supported Anthropic team integration. Anthropic says third-party developers may not offer Claude.ai login or route Free, Pro, or Max credentials on behalf of users. Do not make this a shared gateway, managed service, hosted endpoint, or credential-collection workflow. Read [Anthropic's authentication and credential-use policy](https://code.claude.com/docs/en/legal-and-compliance#authentication-and-credential-use) before running it.

The CLIProxyAPI Codex OAuth route is also third-party; OpenAI documents ChatGPT sign-in for official Codex clients, not this proxy. Use individual accounts only. See [OpenAI Codex CLI](https://github.com/openai/codex#installing-and-running-codex-cli).

If you want the API-key alternative instead, run `./setup.cmd` without the `-AuthMode` flag. It is optional; it is not needed for the subscription setup above.

## Commands and flags

| Command | Purpose |
|---|---|
| `./setup.cmd -AuthMode SubscriptionOAuthExperimental` | First-time per-user Claude subscription + Codex OAuth setup. |
| `./setup.cmd -AuthMode SubscriptionOAuthExperimental -Reauth` | Re-run the interactive authentication flows and real-request verification. |
| `./setup.cmd -DryRun` | Print the plan without changing the machine or launching a browser. |
| `./setup.cmd -Port 8318` | Use another local port when 8317 is already occupied by a trusted process. |
| `./doctor.cmd` | Inspect the installed proxy, owned listener, credentials, and capability files. |
| `./doctor.cmd -RepairSlots` | Clear stale worker/Sol locks only after all Claudex work has stopped. |
| `./update.cmd` | Redeploy owned launchers, hooks, and profiles without redoing OAuth. |
| `./uninstall.cmd` | Remove only generated settings, profiles, hooks, and PATH entries; preserve credentials. |
| `./uninstall.cmd -RemoveCredentials` | Also remove the local credentials and config. |

Do not put `-AcceptProviderTermsRisk` in team copy/paste instructions. Leaving it out requires each person to read and type the acknowledgement. Do not use `-SkipAuth` for a first installation. Do not use `-SkipVerification` as a way to force unsupported model/effort combinations.

## What not to do

- Never commit, send, or copy `%USERPROFILE%\.claude\claudex\proxy\auth` or `%USERPROFILE%\.claude\claudex\proxy\config.yaml`.
- Do not bind the proxy to a network interface or forward its port. It is deliberately localhost-only.
- Do not set the proxy gateway environment variables globally. The `claudex*` wrappers scope them to their own process; ordinary `claude` retains its native authentication.
- Do not run setup as a shared Windows account or Administrator for multiple people.
- Do not assume a model exists because its launcher name exists. Inspect `%USERPROFILE%\.claude\claudex\verified-capabilities.json`.
- Do not use `doctor.cmd -RepairSlots` while workers are active.

## Model routing and worker limits

The installer uses explicit aliases, avoiding ambiguous provider routing:

| Family | Alias |
|---|---|
| Codex Luna | `codex--luna` |
| Codex Terra | `codex--terra` |
| Codex Sol | `codex--sol` |
| Claude Haiku/Sonnet/Opus/Fable | `claude--haiku`, `claude--sonnet`, `claude--opus`, `claude--fable` |

Only aliases discovered for the current account are installed. The worker guard uses currently available Windows physical RAM:

| Available RAM | New worker limit |
|---|---:|
| 12 GB or more | 3 |
| 8 to under 12 GB | 2 |
| 6 to under 8 GB | 1 verified Luna/lightweight worker only |
| Under 6 GB | 0 |

Browser, Docker, or local-development-server pressure of 2 GB or more downgrades one tier. Sol `xhigh`/`max` has a separate global one-at-a-time lock.

## Verification and privacy

The bootstrap pins CLIProxyAPI `7.2.99`, verifies reviewed archive and executable SHA-256 hashes, binds the proxy to `127.0.0.1`, disables remote management/debug/request logging, and uses a per-user local token.

A passing capability means the pinned proxy accepted a small real request and returned the requested provider-qualified alias or exact model. The report records the evidence it can observe; it does not claim access to private upstream internals. See [CLIProxyAPI's Claude OAuth instructions](https://help.router-for.me/configuration/provider/claude-code) and the [pinned release](https://github.com/router-for-me/CLIProxyAPI/releases/tag/v7.2.99).

Run the repository checks before changing or contributing:

```powershell
.\test.cmd
```

See [SECURITY.md](SECURITY.md) for the local storage and supply-chain details.
