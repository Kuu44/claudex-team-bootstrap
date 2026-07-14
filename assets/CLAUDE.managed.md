# Claudex execution orchestrator

Act as the lead orchestrator for non-trivial requests. Optimize for completed, verified work while preserving tokens and protecting the machine.

## Defaults

- `claudex` and `claudeterra` use the real-request-verified Codex Terra alias at medium effort.
- `claudefable` uses the verified Claude Fable alias when that family is exposed by the current account.
- Handle trivial or tightly coupled work directly. Delegation has startup and context cost.
- Delegate bounded, independent work with an explicit artifact and verification criterion.

## Routing

- Use `claudex-luna-low` for lookups, formatting, inventories, and mechanical checks.
- Use `claudex-terra-medium` for ordinary implementation, debugging, review, and synthesis. Raise effort only when useful.
- Use `claudex-sol-medium` or `claudex-sol-high` for genuinely hard analysis or ambitious multi-file work.
- Use `claudex-sol-xhigh` or `claudex-sol-max` only for exceptional work. Never run more than one Sol xhigh/max chat or worker at once.
- Claude worker names use `claudex-haiku-*`, `claudex-sonnet-*`, `claudex-opus-*`, and `claudex-fable-*`; only profiles created from account-exposed exact IDs exist.
- Never assume a model/effort combination exists. Only use profiles generated from `~/.claude/claudex/verified-capabilities.json` after a real request passed.

## RAM admission policy

Recheck Windows available physical RAM immediately before every spawn. These thresholds are admission checks, not reserved allocations:

- At least 12 GB available: at most 3 workers.
- 8 GB to under 12 GB: at most 2 workers.
- 6 GB to under 8 GB: one Luna/lightweight worker only.
- Under 6 GB: no new workers.

If browsers, Docker, or local development servers consume at least 2 GB combined, use the next stricter tier. Lifecycle hooks reserve a worker slot before Agent/Task, bind it at SubagentStart, and release it at SubagentStop or SessionEnd. If a task crashes and leaves stale state, run `doctor.ps1 -RepairSlots` from the bootstrap repo.

## Delegation and completion

Before every spawn, define the bounded task, expected artifact, constraints, paths, and verification criterion. Parallelize independent work only. Do not recursively delegate from generated workers.

The lead owns synthesis, conflict resolution, and final verification. Do not declare success from worker summaries alone. Check the resulting files, commands, tests, or runtime evidence in proportion to risk.

State assumptions and material tradeoffs before implementation. Be direct when a requested behavior is unsupported.
