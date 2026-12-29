# AGENTS.md

Read this before changing anything in `Codex-usage`.
Before editing any dashboard UI or tab layout, also read `DESIGN.md`.

## Audience & Communication
- Personal project for a **non-coder on Android Termux (`android-arm64`)**.
- The user's entire workflow is **two steps**: run `codex-publish`, then open the **GitHub Pages** dashboard (`index.html`) in Android Chrome.
- Keep replies **plain, short, and human**—avoid unnecessary jargon.

---

## Runtime Pipeline
- **`codex-publish`** (symlinked at `~/.local/bin/codex-publish`) is the single user-facing command.
  1. Verifies `blood/codex_usage` exists (building it if missing) and the repo is on `main`.
  2. Runs `blood/codex_usage <repo_root> <stage_dir>`.
  3. `blood/codex_usage` acquires `.refresh.lock`, scans `~/.codex/sessions/rollout-*.jsonl` and `~/.codex/archived_sessions/rollout-*.jsonl` read-only (metadata only), cross-checks `~/.codex/state_5.sqlite` when present, loads `rates.json`, reads local CSVs, probes `codex app-server` + decimal plan limit history via `curl` (falling back gracefully when offline), merges `daily_history.csv`, appends to `history.csv`, updates `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, refreshes `FINDINGS.md` above `<!-- end automatic summary -->`, renders `index.html`, and writes strictly sanitized public outputs into `<stage_dir>`.
  4. `codex-publish` moves only the 5 public files (`index.html`, `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`), commits them on `main`, and pushes to GitHub Pages.

---

## Architecture (`v1.0.0`, Native Blood)

### Current Layout (8 modules in `blood/`)
1. `csv.blood` (`.Early`) — single RFC-4180 CSV reader, `HistoryData` atomic I/O, and display formatters.
2. `privacy.blood` (`.Early`) — blocked private/payment term matcher, column allowlists (`37` / `19` / `11`), `FINDINGS.md` marker guard, and fail-closed `write_public_stage`.
3. `scanner.blood` (`.Early`) — `Window`/`Meter`, `TokenCounts`, `ReferencePrice` (`rates.json` with 272k long-input tier), rollout event reconciliation (dedup, forks, post-compaction zero-delta snapshots), turn/tool activity timing, read-only rollout scanner, and optional `sqlite3` index check.
4. `analyze.blood` (`.Early`) — usage summaries, daily merge, 7-day bridge, saved 5-hour distribution, reset counts, and chart windows.
5. `account.blood` (`.Early`) — live quota (`codex app-server`), decimal plan history (`curl`), account-scope switching, and comparable cap intervals (`cap_history.csv`).
6. `insights.blood` (`.Early`) — per-model & effort stats, single-model task costs, meter-aligned weekly comparisons, workload-adjusted behavior shifts, IST peak vs. off-peak bands, 28-day heatmap, tool reliability, and subscription capacity.
7. `dashboard.blood` — zero-JS mobile HTML renderer (`render_mobile_dashboard`).
8. `main.blood` — single `codex-publish` entry point.

### Target Modular Architecture (Match `Agy-usage`)
When refactoring or expanding `blood/`, split into small, focused modules grouped into 10 batches:
- `core/` — exact fixed-point integer math, adaptive formatters, IST/local time helpers.
- `csv/` — single RFC-4180 CSV reader & typed table loaders (`history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`).
- `privacy/` — blocked payment/secret terms, column allowlists, fail-closed CSV & `FINDINGS.md` sanitizers.
- `scan/` — read-only JSONL rollout scanner, compaction/fork reconciliation, `rates.json` pricing, tool/turn activity, optional `state_5.sqlite` cross-check.
- `live/` — `codex app-server` JSON-RPC probe, `curl` decimal plan history, quota snapshot parsing.
- `analyze/` — exact integer CSV summaries, rolling 7d bridges, chart windows, 5h distributions.
- `insights/` — slices, models, meter weeks, behavior shifts, rhythm, capacity, 3-way variant comparison (Cache TTL + weekly-only Practically Unlimited), tools, tasks, coverage, discoveries (cache vs. lifetime average, cache-after-breaks, cap watch), and bundle.
- `store/` — daily merge, history append, cap builder, plan history/scope storage, `FINDINGS.md` updater.
- `dashboard/` — `html.blood`, `shell.blood`, `page.blood`, `charts/graphics.blood`, and 5 modular tab files under `tabs/` (`overview.blood`, `usage.blood`, `behaviour.blood`, `pattern.blood`, `model.blood`).
- `app/` — I/O helpers & single `main.blood` entry point.

### Intentionally Excluded
- No JavaScript (`<script>` is forbidden in `index.html`) and no `<table>` layouts.
- No offline `report.html`, no `blood/wasm/`, no extra CLI flags/subcommands, and no shell wrapper around `codex`.
- No current remaining-quota balance anywhere on `index.html` or `examples/FINDINGS.md`.
- No `vs 0%`, `Before cache`, or vs-zero-cache `"Cache saved"` displays anywhere in the dashboard, `FINDINGS.md`, or `codex-publish` output.

---

## Where to Edit

| Task | Current File(s) *(Target Modular Path)* |
|---|---|
| Update Codex API prices or add models | `rates.json` and `blood/scanner.blood` *(`blood/scan/`)* |
| Fix rollout parsing, compaction, forks, or tool categories | `blood/scanner.blood` *(`blood/scan/`)* |
| Change number, dollar, percentage, or duration formatting | `blood/csv.blood` *(`blood/core/format.blood`)* |
| Parse a new CSV column or fix CSV parsing | `blood/csv.blood` *(`blood/csv/`)* |
| Fix live `codex app-server`, `curl` plan history, or `cap_history.csv` | `blood/account.blood` *(`blood/live/` & `blood/store/caps.blood`)* |
| Change daily merge, 7d bridge, or 5h stats | `blood/analyze.blood` *(`blood/analyze/` & `blood/store/`)* |
| Change model comparison, Cache TTL, Practically Unlimited, behavior, or patterns | `blood/insights.blood` *(`blood/insights/`)* |
| Change dashboard tabs, SVG charts, or light/dark theme | `blood/dashboard.blood` *(`blood/dashboard/tabs/`, `charts/`, `shell.blood`)* (follow `DESIGN.md`) |
| Change `FINDINGS.md` quick status | `blood/main.blood` *(`blood/store/findings.blood`)* |
| Change what may be published publicly | `blood/privacy.blood` *(`blood/privacy/`)* (keep `scripts/check.sh` in sync) |

---

## Non-Negotiable Rules

1. **Exact fixed-point integer math only (no floats):** Target scaled integers throughout (USD `×10,000`, micro-USD `×1,000,000`, quota fractions, cap ratios `×100,000`, percentages `×10`) with half-up rounding—avoid introducing new `f64` math and migrate existing float calculations to exact integers when refactoring.
2. **Model variants always carry reasoning effort:** Always display model + reasoning effort (e.g., `gpt-6-luna (xhigh)`)—never bare base model names without effort in comparisons or picks.
3. **Cache comparisons are strictly vs. lifetime average:** Never show `vs 0%`, `Before cache`, or vs-zero `"Cache saved"` figures in `index.html`, `FINDINGS.md`, or CLI output. *(Keep existing CSV columns in `daily_history.csv` / `history.csv` solely for schema compatibility.)*
4. **Formatting & time-window rules:**
   - **Time windows (never conflate):** `All` = lifetime; `7d` = rolling 7 days (prior 7d vs current 7d); `Wk` = real Codex weekly meter cycle (**never** call `7d` "weekly"); `5h` = speed breaker (real limit is weekly only); `Mo` = monthly.
   - **Precision & brevity:** Billions to 2 decimals (`1.22B`), `M`/`K` to 1 decimal (`566.9M`, `48.4K`), hours `≥24h` as days+hours (`4d 17h`), minutes `1–9m` with seconds (`1m 52s`), non-zero costs `<$0.05` to 3 decimals (`$0.007`), totals `≥$100` as whole dollars (`$164`), speeds `≥100 tok/s` and deltas `≥100%` as whole numbers, counts `≥10,000` compacted (`13.3K`), low-sample/derived items labeled **`Est.`**, and **`Memory cleanups`** everywhere (never `Compactions`).
5. **Scanner future-proofing:** Keep rollout `.jsonl` scanning resilient to new event fields, post-compaction zero-delta snapshots, and fork boundaries (`subagent_history_start_ordinal`), and map new Codex tool item types cleanly so observed tools do not disappear.
6. **Dashboard design rules (see `DESIGN.md`):** Keep `index.html` zero-JS, mobile-first (`360px`–`390px`), **light & dark mode**, **crisp inline SVGs**, **smooth CSS animations**, **always modular per tab** (`blood/dashboard/tabs/`, `charts/`, `shell.blood`, `html.blood`), 100% live via `codex-publish`, and free of current remaining-quota displays. Keep the UI joyful, colourful, minimal, and skimmable — **no tables, no sentences, no raw data dumps, no collapsibles, no long lists**.
7. **100% native Blood & modular architecture:** Keep the entire application **100% native Blood** (no Python/Node/JS runtime added to `codex-publish`; only the thin POSIX shell runner + `sqlite3` + `curl` + `codex`). Keep the repo strictly modular—small, focused files grouped cleanly by concern so any piece can be tested and edited independently.
8. **Single CSV reader & single privacy boundary:** Keep all table CSV parsing in one RFC-4180 reader and all public export filtering in `privacy` (fail-closed on malformed rows, disallowed columns, or blocked terms).
9. **Blood ownership & lint hygiene:** Mark small value-only structs `@derive(Copy)` (≤ 64 bytes). Keep `blood lint` at **`ok: 0 lint findings`** and `blood lint --dead --entry codex_usage.main` at **`0 dead`**.
10. **Privacy & git safety:** Never read or publish prompts, replies, tool arguments, raw IDs, emails, auth tokens, payment amounts, or `FINDINGS.md` lines below `<!-- end automatic summary -->`. Never commit `blood/codex_usage`, `*.o`, `.blood/`, `archive/`, or local CSV/private files.
11. **Termux & release hygiene:** Use `command -v clang` (not `which clang`). Never overwrite `~/.local/bin/codex`. Whenever moving a release tag (`git tag -f v1.0.0 && git push -f origin v1.0.0`), also update the GitHub Release target with `gh release edit v1.0.0 --target "$(git rev-parse HEAD)"`.
12. **Real bugs only — no over-engineering:** Focus reviews and fixes on actual working behavior, exact math, calculation accuracy, live data logic, and privacy/data-loss safety. Ignore 1-in-a-million theoretical edge cases and cosmetic churn. If nothing real is broken, say **"No real bugs found"** plainly—never invent issues just to look thorough. Keep code minimal, simple, and direct.
13. **Never lose CSVs (safe recovery):** Never wipe, truncate, or drop rows from `history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, or private `FINDINGS.md` notes; always back up before any manual repair. If local data is missing or corrupted, reconstruct it safely from GitHub `examples/*.csv` plus read-only scanning (Python or SQLite/JSONL) of `~/.codex/sessions`, `~/.codex/archived_sessions`, and `~/.codex/state_5.sqlite` (metadata only—never prompts/replies), preserving higher historical totals. *(Note: private `FINDINGS.md` notes and local-only breakdowns cannot be recovered from GitHub.)*
14. **Verify against live data & real screens:** Unit tests alone are not enough for analytics or UI changes—cross-check key output numbers against live local data and inspect mobile screenshots (`390px`, light & dark) after UI edits.
15. **Read-only reviews stay read-only:** When asked to review or audit, do not modify repo files or expose private local files (local CSVs, private `FINDINGS.md` notes, or chat text).
16. **Keep docs in sync:** Whenever tabs, file layout, pricing/rate IDs, or rules change, update `AGENTS.md`, `DESIGN.md`, and `README.md` in the same commit.

---

## Verification Gate (Required Before Committing)

```sh
export BLOOD_CC="$(command -v clang)"

cd blood
blood lint                                            # must print: ok: 0 lint findings
blood lint --dead --entry codex_usage.main            # must print: 0 dead
blood check                                           # must print: ok: check
blood test --engine vm
blood build --release --target android-arm64 -o codex_usage
cd ..

./scripts/check.sh   # shell, forbidden files, privacy terms, zero-JS HTML, Blood checks
```

CI (`.github/workflows/ci.yml`) runs `./scripts/check.sh` on every push to `main` and every pull request. Local pre-commit checks can be enabled with `git config core.hooksPath .githooks`.
