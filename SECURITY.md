# Security and provider policy

## Credential rules

- Every teammate authenticates their own account. Never commit, zip, email, or share `%USERPROFILE%\.claude\claudex\proxy\auth` or `config.yaml`.
- The recommended Anthropic path uses a Console API key. The key is stored in the local proxy config because CLIProxyAPI needs it; the installer restricts the whole install tree to the current user, SYSTEM, and local Administrators.
- The local proxy uses a random bearer token, binds only to `127.0.0.1`, and refuses to reuse a port owned by another executable.
- Raw request logging, debug logging, usage statistics, remote management, and the control panel are disabled.
- `NO_PROXY=127.0.0.1,localhost` is scoped to the `claudex*` wrapper process.
- Merging hooks reserializes settings.json; the installer compares the parsed SessionStart value before and after and aborts if it changes. Existing SessionStart commands are not edited, but whitespace/key formatting elsewhere in the JSON file may change.

## Unsupported authentication warning

`SubscriptionOAuthExperimental` exists only because some users explicitly asked for both browser flows. It is not the recommended team deployment. Anthropic's published terms prohibit third parties from offering Claude.ai subscription login or routing those subscription credentials. CLIProxyAPI is also not an official OpenAI Codex client. Get approval from your organization's legal and security owners before using this mode.

## Supply chain

CLIProxyAPI is pinned in `config/bootstrap.json`. The installer downloads the matching GitHub release asset and `checksums.txt`, verifies SHA-256, and only then extracts it. Updating the pin requires reviewing the upstream release and rerunning all tests.

Claude Code is installed with Anthropic's official Windows installer only when `claude` is absent.

## Reporting

Report security issues privately to the repository owner. Do not include credentials, OAuth callback URLs, raw config files, or prompt contents in an issue.
