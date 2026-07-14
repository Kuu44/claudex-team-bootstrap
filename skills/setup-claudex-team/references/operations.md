# Operations reference

## Commands

```powershell
.\setup.cmd
.\setup.cmd -AuthMode SubscriptionOAuthExperimental
.\setup.cmd -Reauth
.\doctor.cmd
.\doctor.cmd -RepairSlots
.\update.cmd
.\uninstall.cmd
.\uninstall.cmd -RemoveCredentials
```

`-RepairSlots` explicitly clears all generated worker-slot records and the Sol-heavy lock. Use it only when no Claudex worker is running.

## Evidence files

- `~/.claude/claudex/verified-capabilities.json`: aliases, exact IDs, and only passing efforts.
- `~/.claude/claudex/verification-report.json`: status and returned model for every tiny request.
- `~/.claude/claudex/install-state.json`: generated files and owned hook commands for scoped uninstall.
- `~/.claude/claudex/state.json`: proxy binary, config, port, and Claude executable paths.

Treat `proxy/config.yaml` and everything under `proxy/auth` as secrets.

## Failure handling

- Unknown process owns the configured port: stop or reconfigure that process; never bypass the ownership check.
- Required Codex exact ID absent: the account does not expose the pinned family; stop rather than silently substitute.
- Claude family absent: do not create that worker or launcher capability.
- Effort request fails: keep that effort hidden.
- Existing SessionStart hook fails: report its exact command and recommend a Windows/Git-Bash-safe repair, but do not edit it without separate authorization.
