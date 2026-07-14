# Team message

Copy/paste:

> We are using the public Claudex bootstrap: https://github.com/Kuu44/claudex-team-bootstrap
>
> In PowerShell, run:
>
> ```powershell
> git clone https://github.com/Kuu44/claudex-team-bootstrap.git
> cd claudex-team-bootstrap
> .\setup.cmd -AuthMode SubscriptionOAuthExperimental
> ```
>
> This opens your own Codex login and your own Claude subscription login. Read the acknowledgement and complete it yourself. Do not share credentials, browser sessions, `%USERPROFILE%\.claude\claudex\proxy\auth`, `config.yaml`, verification reports, or screenshots containing them. When setup completes, open a new terminal and run `claudex` (or `claudeterra`, `claudesol`, `claudehaiku`, etc.).
>
> Do not add `-AcceptProviderTermsRisk` to the command: everyone must acknowledge the warning individually. Do not use `-SkipAuth` on a first install, do not expose port 8317, and do not run the setup on a shared Windows account. If something fails, run `./doctor.cmd` and send the output to the maintainer—never the auth/config files.

Useful follow-ups:

```powershell
.\setup.cmd -AuthMode SubscriptionOAuthExperimental -Reauth
.\doctor.cmd
.\doctor.cmd -RepairSlots  # only after all Claudex workers have stopped
.\update.cmd
```

This is a local, per-user opt-in configuration. It is not an officially supported Anthropic shared/team subscription gateway; read the policy notice in `README.md` before use.
