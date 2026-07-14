---
name: setup-claudex-team
description: Install, verify, update, diagnose, or remove the Windows Claudex Team Bootstrap that connects Claude Code to provider-qualified Codex and Claude models through a local CLIProxyAPI. Use when asked to set up the team launcher, run both provider auth flows, inspect verified model/effort capabilities, repair worker locks, or audit this repository.
---

# Set up Claudex Team

Use the repository scripts; do not hand-copy credentials or generate ad hoc proxy configs.

## Choose the authentication path

1. Read the root `SECURITY.md` before authentication work.
2. Prefer `AnthropicApiKey` for team deployment. Run `setup.cmd`; it prompts for a per-user Console API key and launches CLIProxyAPI Codex OAuth.
3. Use `SubscriptionOAuthExperimental` only when the user explicitly requests both browser OAuth flows and accepts the provider-policy warning. Run `setup.cmd -AuthMode SubscriptionOAuthExperimental`.
4. Never automate browser consent, collect credentials, or move one person's auth files to another machine.

## Install and verify

1. Run `setup.cmd` from the repository root.
2. Let the script discover `/v1/models`; do not invent Claude model IDs.
3. Let every requested Codex effort run as a tiny real request. Failed combinations must remain absent from generated worker profiles.
4. Confirm `doctor.cmd` reports installed files, an owned listening proxy, and expected credential counts.
5. Inspect `%USERPROFILE%\.claude\claudex\verification-report.json` when exact model/provider evidence is needed. Do not expose config or auth files.

## Preserve user configuration

The installer owns only marked/generated artifacts. Preserve existing `SessionStart` hooks byte-for-byte at the JSON value level. Do not repair unrelated GSD/Codex hooks without separate authorization.

## Maintain the repository

Run `test.cmd` and the skill validator after every change. Keep CLIProxyAPI pinned and checksum-verified. Use explicit `codex--*` and `claude--*` aliases to prevent provider collisions. Read `references/operations.md` for update, recovery, and uninstall details.
