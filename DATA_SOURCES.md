# Data Sources & Privacy

A plain-language guide to where `Codex-usage` gets its numbers and what stays on your phone.

## Where data comes from

| Source | What is read | Why |
| --- | --- | --- |
| `~/.codex/sessions/rollout-*.jsonl` | Event types, token counts, model/effort names, timestamps, and timing metadata | Counts your phone's AI calls, tokens, cache reuse, and turn/tool timing |
| `~/.codex/archived_sessions/rollout-*.jsonl` | Same fields as active sessions | Includes archived work without double-counting copied events |
| `~/.codex/state_5.sqlite` *(optional)* | Read-only `threads.id`, `tokens_used`, and `originator` | Flags count mismatches against Codex's own index |
| `codex app-server` | Live 5-hour/weekly quota %, reset times, plan type, and reset credits | Keeps weekly meter boundaries and capacity history accurate (remaining balance is not displayed) |
| `curl` plan limit history | Decimal account quota history (`days=7`) | Keeps model and surface breakdowns private and exports aggregate plan windows |
| `rates.json` | Manual per-million token prices (including long-input tiers) | Estimates API value and cache savings. Unpriced calls stay visible |

## Key rules

- **Local usage ≠ account limits.** Phone counts only include rollout files on this device. Account quota can include other devices or delayed reporting, so the two are kept separate.
- **No double counting.** Copied events across active and archived sessions are deduplicated in memory. Forks without a safe start boundary (`subagent_history_start_ordinal`) are excluded.
- **Cache counted once.** Cached input is priced at its own lower rate and subtracted from fresh input.
- **Missing prices stay honest.** Calls without a saved rate in `rates.json` still count toward call and token totals, and API value is labeled `priced only`.
- **Rolling 5-hour windows are not summed.** Each snapshot records the previous 5 hours. Typical and Peak use saved rolling costs from non-partial scans. The main 5h meter uses the account reset anchor when available.
- **Reporting delay.** A model cap uses only local spend through the earlier of the report cutoff and the window end. A separate account bar requires a fully reported closed cycle.
- **Timing.** Each timed reply uses the following call’s input size. The first request sets the size for first-word timing. Only single-variant tasks contribute to per-variant task duration.
- **Recovery.** Existing daily and cap rows are checked before replacement. Dates must be valid and unique in daily history. The refresh stops if an export would silently drop blocked CSV rows.

## What stays private (never committed)

- The scanner processes local records in memory and omits conversation text, arguments and raw identifiers from its reports.
- Raw logs, `history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, `account_history.json`, `allowance_estimates.csv`, `FINDINGS.md`, `archive/`, and `blood/codex_usage` are gitignored.
- Only `index.html` and sanitized aggregate files under `examples/` are exported by `codex-publish`, after passing column allowlists and blocked private/payment term checks.
- `index.html` and `examples/FINDINGS.md` omit current remaining-quota displays. `examples/history.csv` intentionally retains aggregate quota snapshot columns (`short`, `short_reset`, `week`, `week_reset`) so local history can be reconstructed safely after device recovery.
