# Message to send the team

Copy/paste this after replacing the repository URL:

> We now have a Windows bootstrap for our Claude Code + Codex worker setup. Clone the private repo, open PowerShell in it, and run `.\setup.cmd`. You will be asked for your own Anthropic Console API key (hidden input) and then taken through your own Codex browser login. Do not share credentials or config files. When setup finishes, open a new terminal and run `claudex`; use `claudeluna`, `claudeterra`, or `claudesol` when you want an explicit tier. The installer only enables model/effort combinations that pass a real request for your account, and it limits parallel workers based on currently available RAM. If setup fails, run `.\doctor.cmd` and send the output—not your auth/config files—to the repo owner.

If the team has explicitly approved the experimental subscription-OAuth route, replace `.\setup.cmd` with:

```powershell
.\setup.cmd -AuthMode SubscriptionOAuthExperimental
```

Do not advertise that experimental command as the default; the provider-policy warning in `SECURITY.md` is there for a reason.
