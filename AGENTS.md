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
  1. Verifies `blood/codex_usage` exists (building it if missing or older than Blood sources) and the repo is on `main`.
  2. Runs `blood/codex_usage <repo_root> <stage_dir>`.
  3. `blood/codex_usage` acquires `.refresh.lock`, pre-checks the `<!-- end automatic summary -->` marker in `FINDINGS.md`, loads `rates.json` and local CSVs by header name, scans `~/.codex/sessions/rollout-*.jsonl` and `~/.codex/archived_sessions/rollout-*.jsonl` read-only (metadata only), cross-checks `~/.codex/state_5.sqlite` when present, probes `codex app-server` + decimal `plan_limit_history?days=7` via `curl` (falling back gracefully when offline), **prepares and re-parses the merged history and daily rows in memory** so all downstream stats use the fresh same-run snapshot, rebuilds `cap_history.csv` (single-model rollout intervals + sanity floors), prepares `plan_history.csv`, `plan_breakdown.csv`, and `account_daily.csv`, measures live per-model caps from `plan_breakdown.csv`, refreshes `FINDINGS.md` above `<!-- end automatic summary -->`, renders `index.html`, validates public outputs before replacing local files, and writes sanitized outputs into `<stage_dir>`.
  4. `codex-publish` moves only the 5 public files (`index.html`, `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`), commits them on `main`, and pushes to GitHub Pages.

---

## Why Codex Is Different From Antigravity (Critical Domain Rules)

Never port assumptions blindly from `Agy-usage`. OpenAI Codex behaves differently in five fundamental ways:

1. **Per-model quota caps, boosts, and hidden traps (NOT one flat dollar cap):**
   - Every Codex model shares the same `codex` meter, **but OpenAI assigns completely different API-dollar caps per model family** (e.g., `gpt-6.3-astra` has shown a ~3× boost `~$17.50/5h` / `~$110/wk`, standard `Sol` / `5.6-luna` sit around `~$7.50–$9.50/5h` / `~$50–$57/wk`, `gpt-6-luna` sits much lower, and trap models like `gpt-6.1-terra` and `gpt-6.2-astra` burn ~2×–3.5× faster per API dollar than `6.3-astra`).
   - **Never hardcode multipliers or trap lists** in `rates.json` or Blood code—OpenAI can change them silently at any time.
   - Instead, keep `rates.json` on pure public API prices and **measure every model's real 5h and weekly cap live from `plan_breakdown.csv` + local rollouts** (`build_model_caps`). Use each model's own measured cap for `Practically unlimited`, `tasks / Wk`, `Wk cap · measured`, and model-weighted `Usage` / `Closed cycles`. Use only direct measurements for each window. Never derive a weekly cap from 5h or vice versa. A partial scan or fewer than two weekly samples keeps the verdict at `Est.`. Models without a measured weekly cap stay `Est.`—never let them inherit Astra's 3× boosted cap.

2. **`plan_breakdown.csv` & `plan_history.csv` have a multi-hour reporting lag (`data_as_of`):**
   - OpenAI's `plan_limit_history?days=7` endpoint only accounts through `data_as_of` (typically UTC midnight / `05:30 IST`—**several hours behind real time**, and up to ~24 hours before a brand-new model or session appears).
   - Always slice local rollout spend strictly inside **`[start_utc, min(end_utc, as_of_utc)]`** when dividing by `plan_breakdown.csv` points—matching across the full `end_utc` when `as_of_utc < end_utc` silently inflates measured caps.
   - Always deduplicate same-window rows by `(window, start_hour, dimension, category)` keeping the **latest `as_of_utc`**, because OpenAI updates or shortens open windows as new snapshots arrive.

3. **Shortened weekly cycles (reset credits / early resets) & multi-device sharing:**
   - OpenAI shares one ChatGPT Plus quota across Termux CLI, ChatGPT Web (`work_web`), Android remote (`work_mobile`), Desktop (`desktop_app`), and Cloud. Filter out `plan_breakdown.csv` windows where off-device surfaces exceed `15%` of total surface points so remote usage never drags phone-measured caps down.
   - Weekly windows can end early (e.g., 15h–20h cycles after reset credits). Show account utilization separately only for closed cycles with complete accounting through the end. Use direct model-weighted fractions for Wk and 5h utilization. For pool medians and Cap watch, retain non-overlapping intervals per meter in end-time order and preserve all source rows on disk. Always read real `start_utc..end_utc` from `plan_history.csv`—never assume every weekly reset lasted 7 full days (`end - 7d`).

4. **Reasoning efforts & Codex variants:**
   - Codex exposes **5 reasoning efforts** (`low`, `medium`, `high`, `xhigh`, `max`) plus `(default)` when absent in `turn_context`, along with internal/fallback slugs (`codex-auto-review`, `gpt-reserve`).
   - Always display `model (effort)`. Show `Default` and track `Max` explicitly—never lump `(default)` calls into `Max`. Keep unpriced models visible in call/token counts and mark dollar totals `priced only`. Estimate token budgets using matched priced tokens and micro-USD spend. Use the lifetime mix only for idle windows. Compute whole tasks per week from single-variant task spend in micro-USD. Test the 2× and 5× thresholds against the unrounded weekly task pace. Use raw token counts for the cache and thinking thresholds. Track price coverage independently for calls and single-variant tasks in each 7d period.

5. **Per-call vs. per-message vs. per-turn telemetry:**
   - Link tool events and calls to the same root task across child sessions before excluding mixed variants. Use the local turn outcome for call reliability and the root turn outcome for task reliability. Exclude unresolved outcomes from both rates.
   - Share `prompt_stratum` between Behaviour and Pattern for 50K, 100K and 200K input boundaries.
   - `token_count` events are per **API call** (tokens, cache, thinking, per-call `rate_limits`).
   - `item_completed` (`AgentMessage`) carries `content_token_count` + `started_at_ms`/`completed_at_ms` → true streaming **`tok/s`** and **`Time / reply`** (never use turn wall time for streaming speed).
   - `task_complete` carries `time_to_first_token_ms` and `duration_ms` at **turn/task level** (~8× sparser than calls!). Match a timed message to its following token count in the same turn and first-word latency to the initial request. Because turns are sparse, `Behaviour` matches calls (`≥3`) and messages (`≥2`) on 12 bands (`4 input sizes × 3 IST bands`) and falls back turn TTFT to the 3 IST traffic bands when 12-band turn weight `< 4`—and `Time / reply` (`AgentMessage.gen_ms`) must stay distinct from `Time / task` (`task_complete.wall_ms`).

---

## Architecture (Native Blood)

`blood/` contains `package.blood` plus **50 source files across 10 batches**:

1. **`core/` (`.Early`, 4 files)** — `math.blood` (exact fixed-point arithmetic, overflow-safe `mul_div_u64`, medians, percentiles, micro-USD pricing), `format.blood` (adaptive money, compact tokens/counts, percentages, durations, hours, fractions), `time.blood` (IST day boundaries, 3 traffic bands, 4 prompt-size strata, calendar helpers), `jsontext.blood` (exact non-float JSON number/scientific-notation/object/array extractors).
2. **`csv/` (`.Early`, 2 files)** — `reader.blood` (single RFC-4180 CSV reader, exact scaled-integer decimal parser, `HistoryData` atomic I/O), `tables.blood` (header-name-based typed parsers for `daily_history.csv`, `history.csv`, `cap_history.csv`, `plan_history.csv`, and `plan_breakdown.csv`).
3. **`privacy/` (`.Early`, 4 files)** — `blocked_terms.blood` (case-insensitive payment/secret/ID blocker), `allowlist.blood` (`37` / `19` / `11` public CSV column allowlists), `sanitize_csv.blood`, `sanitize_findings.blood` (strict fail-closed sanitizers; strips current quota lines, banned cache phrases, and everything from `<!-- end automatic summary -->` downward).
4. **`scan/` (`.Early`, 5 files)** — `types.blood`, `rates.blood` (exact integer `rates.json` loader + 272k long-input tier), `events.blood` (token reconciliation, post-compaction zero-delta snapshots, `AgentMessage` timing, `task_complete` timing, future-proof tool categorization), `rollout.blood` (read-only recursive `~/.codex/{sessions,archived_sessions}` scanner with dedup, fork boundary enforcement, turn linking, and per-call `rate_limits`), `sqlite.blood` (optional read-only `state_5.sqlite` cross-check).
5. **`live/` (`.Early`, 3 files)** — `json.blood`, `probe.blood` (`codex app-server` JSON-RPC + `codex --version` + authenticated `curl` `plan_limit_history?days=7` where tokens stay in memory), `plan.blood` (decimal plan-period, breakdown, and `account_daily.csv` ingestion with account-scope isolation).
6. **`analyze/` (`.Early`, 3 files)** — `types.blood`, `summaries.blood` (exact integer summaries, 5h window stats, `check_fields`, saved history meter), `trends.blood` (7-day bridge, reset-credit increases, per-day buckets).
7. **`insights/` (`.Early`, 13 files)** — `types.blood`, `slices.blood`, `models.blood`, `meter.blood` (non-overlapping `plan_history` weekly cycles + model-weighted utilization), `capacity.blood` (pool medians + live per-model caps from `plan_breakdown.csv` + `weighted_quota_usage`), `behavior.blood` (12-band + 3-band Codex shift detector + Peak/Off-Peak IST bands), `rhythm.blood` (12-bucket rhythm, 28d heatmap, 7d anchor weeks), `tasks.blood` (task counts, failures, `> p90 && ≥ 2× p50` spike days), `coverage.blood` (session clustering, overnight-safe streaks, 5 explicit effort shares plus Default and any other efforts), `tools.blood`, `comparison.blood` (single-model tasks, observed Cache TTL, per-model weekly-only `weekly_fit`), `discoveries.blood` (exact per-call cache vs. lifetime average, cache-after-breaks, cap watch, refills), and `bundle.blood`.
8. **`store/` (`.Early`, 5 files)** — `daily.blood` (monotone daily merge preserving older higher totals + archiving diffs), `history.blood` (dedup append), `caps.blood` (single-model rollout + history cap builder with `$10/5h` and `$40/wk` sanity floors for pool analytics only, preserving older rows on disk), `plans.blood` (atomic plan/breakdown/account-daily persistence + account-switch archive, including switches with unavailable history probes), `findings.blood` (`FINDINGS.md` updater preserving private notes below `<!-- end automatic summary -->`).
9. **`dashboard/` (9 files)** — `html.blood`, `shell.blood`, `page.blood`, `charts/graphics.blood`, and five modular tab files under `tabs/` (`overview.blood`, `usage.blood`, `behaviour.blood`, `pattern.blood`, `model.blood`).
10. **`app/` (2 files)** — `io.blood` (`CODEX_HOME`, `CODEX_NOW`, `CODEX_NOW_SEC`) and `main.blood` (single entry point).

### Intentionally Excluded
- No JavaScript (`<script>` is forbidden in `index.html`) and no `<table>` layouts.
- No hardcoded model quota multipliers or trap tables anywhere in code or `rates.json`.
- No offline `report.html`, no `blood/wasm/`, no extra CLI flags/subcommands, and no shell wrapper around `codex`.
- No current remaining-quota balance anywhere on `index.html` or `examples/FINDINGS.md`.
- No `vs 0%`, `Before cache`, or vs-zero-cache `"Cache saved"` displays anywhere in the dashboard, `FINDINGS.md`, or `codex-publish` output.

---

## Where to Edit

| Task | File(s) |
|---|---|
| Update Codex API prices or add models | `rates.json` and `blood/scan/rates.blood` (keep short/long tiers complete for every model) |
| Fix rollout parsing, compaction, forks, or tool categories | `blood/scan/{rollout,events,sqlite}.blood` |
| Change number, dollar, percentage, or duration formatting | `blood/core/format.blood` |
| Fix exact integer math, `mul_div_u64`, or IST time logic | `blood/core/{math,time,jsontext}.blood` |
| Parse a new CSV column or fix CSV parsing | `blood/csv/{reader,tables}.blood` |
| Fix live `codex app-server`, `curl` plan history, or `cap_history.csv` | `blood/live/{probe,plan,json}.blood` and `blood/store/{caps,plans}.blood` |
| Change per-model caps (`plan_breakdown.csv`) or model-weighted utilization | `blood/insights/{capacity,meter,bundle}.blood` |
| Change `Practically unlimited`, Cache TTL, or single-model tasks | `blood/insights/{comparison,models}.blood` and `blood/dashboard/tabs/model.blood` |
| Change `Behaviour` 12-band / 3-band shift detection or `Pattern` logic | `blood/insights/{behavior,rhythm,tasks,coverage,tools,discoveries}.blood` |
| Change daily merge, history append, or `FINDINGS.md` quick status | `blood/store/{daily,history,findings}.blood` and `blood/analyze/` |
| Change one dashboard tab, SVG chart, or light/dark theme | `blood/dashboard/{tabs/,charts/,shell.blood,html.blood}` (follow `DESIGN.md`) |
| Change what may be published publicly | `blood/privacy/` only (keep `scripts/check.sh` in sync) |

---

## Non-Negotiable Rules

1. **Exact fixed-point integer math only (zero floats):** Use scaled integers everywhere (USD `×10,000`, micro-USD `×1,000,000`, quota fractions & decimal points `×10⁸`, percentages `×10`) with half-up rounding and overflow-safe `mul_div_u64`. Use nearest-rank percentiles and count all qualifying spike days. Never introduce `f64`/`f32`.
2. **Calculation, math, and logic rigor:** Verify every formula's units, scale factors, denominators, time cutoffs (`min(end_utc, as_of_utc)`), edge conditions (e.g., `n ≤ 20` percentiles, post-midnight `0`-call days, shortened cycles, mixed-model tasks), and ordering (`main.blood` must prepare & re-parse fresh history/daily data *before* computing downstream summaries, bridges, caps, and insights). Never let stale previous-run numbers leak into the dashboard.
3. **Never hardcode model traps or quota multipliers:** Measure each model's true 5h and weekly API-dollar caps live from `plan_breakdown.csv` + local rollouts (filtering out `>15%` off-device windows and respecting `data_as_of` lag). Keep `rates.json` strictly on public API list prices.
4. **Model variants always carry reasoning effort:** Always display `model (effort)` (e.g., `gpt-6.3-astra (high)`, `gpt-6-luna (xhigh)`, `gpt-6.2-sol (default)`)—never bare base names in comparisons or picks.
5. **Cache comparisons are strictly vs. lifetime average:** Never show `vs 0%`, `Before cache`, or vs-zero `"Cache saved"` figures in `index.html`, `FINDINGS.md`, or CLI output. *(Keep `cache_saved` in `daily_history.csv` / `history.csv` solely for CSV schema compatibility.)*
6. **Formatting & time-window rules:**
   - **Time windows (never conflate):** `All` = lifetime; `7d` = rolling 7 days (prior 7d vs current 7d); `Wk` = real Codex weekly meter cycle (**never** call `7d` "weekly"); `5h` = speed breaker (real limit is weekly only); `Mo` = monthly.
   - **Precision & brevity:** Billions to 2 decimals (`1.22B`), `M`/`K` to 1 decimal (`613.6M`, `48.4K`), hours `≥24h` as days+hours (`4d 17h`), minutes `1–9m` with seconds (`1m 52s`), non-zero costs `<$0.05` to 3 decimals (`$0.007`), totals `≥$100` as whole dollars (`$183`), speeds `≥100 tok/s` and deltas `≥100%` as whole numbers, counts `≥10,000` compacted (`13.3K`), low-sample/unmeasured items labeled **`Est.`**, and **`Memory cleanups`** everywhere (never `Compactions`).
7. **Scanner future-proofing:** Keep rollout `.jsonl` scanning resilient to new fields, post-compaction zero-delta snapshots, and fork boundaries (`subagent_history_start_ordinal`), and map new Codex tool item types cleanly so observed tools never disappear.
8. **Dashboard design rules (see `DESIGN.md`):** Keep `index.html` zero-JS, mobile-first (`360px`–`390px`), **light & dark mode**, **crisp inline SVGs**, **smooth CSS animations**, **always modular per tab** (`blood/dashboard/tabs/`, `charts/`, `shell.blood`, `html.blood`), 100% live via `codex-publish`, and free of current remaining-quota displays. Keep the UI joyful, colourful, minimal, and skimmable — **no tables, no sentences, no raw data dumps, no collapsibles, no long lists**.
9. **100% native Blood & modular architecture:** Keep the entire application **100% native Blood** (no Python/Node/JS runtime added to `codex-publish`; only the thin POSIX shell runner + `sqlite3` + `curl` + `codex`). Keep the repo strictly modular—small, focused files grouped cleanly by concern.
10. **Header-name CSV reader & single privacy boundary:** Keep all table CSV parsing in `blood/csv/` looking up columns **by header name** (never hardcoded indices, so recovery from `examples/history.csv` or fresh installs never scramble columns) and all public export filtering in `blood/privacy/` (fail-closed on malformed quotes, disallowed columns, or blocked terms).
11. **Blood ownership & lint hygiene:** Mark small value-only structs `@derive(Copy)` (≤ 64 bytes). Keep `blood lint` at **`ok: 0 lint findings`** and `blood lint --dead --entry codex_usage.main` at **`0 dead`**.
12. **Privacy & git safety:** Never read or publish prompts, replies, tool arguments, raw IDs, emails, auth tokens, payment amounts, or `FINDINGS.md` lines below `<!-- end automatic summary -->`. Never commit `blood/codex_usage`, `*.o`, `.blood/`, `archive/`, or local CSV/private files.
13. **Termux & repo hygiene:** Use `command -v clang` (not `which clang`). Never overwrite `~/.local/bin/codex`. Use `lock_path("${root}/refresh")` (produces `.refresh.lock`, not `..refresh.lock.lock`). Keep this personal dashboard repo free of version strings, Git tags, and GitHub Releases (`main` is the single live branch for GitHub Pages).
14. **Real bugs only — no over-engineering:** Focus reviews and fixes on actual working behavior, fixed-point math, calculation accuracy, live data logic, and privacy/data-loss safety. Ignore 1-in-a-million theoretical edge cases and cosmetic churn. If nothing real is broken, say **"No real bugs found"** plainly—never invent issues just to look thorough.
15. **Never lose CSVs (safe recovery):** Never wipe, truncate, or drop rows from `history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, or private `FINDINGS.md` notes; always back up before any manual repair. If local data is missing or corrupted, reconstruct it safely from GitHub `examples/*.csv` plus read-only scanning of `~/.codex/sessions`, `~/.codex/archived_sessions`, and `~/.codex/state_5.sqlite` (metadata only—never prompts/replies), preserving higher historical totals. *(Note: private `FINDINGS.md` notes and local-only breakdowns cannot be recovered from GitHub.)*
16. **Verify against live data & real screens:** Unit tests alone are never enough for analytics or UI changes—cross-check key output numbers (per-model caps, model-weighted cycles vs. `plan_history.csv`, verdicts, streaks, spikes) against live local data and inspect mobile screenshots (`390px`, light & dark) in Blood Browser after UI edits.
17. **Read-only reviews stay read-only:** When asked to review or audit, do not modify repo files or expose private local files (local CSVs, private `FINDINGS.md` notes, or chat text).
18. **Keep docs in sync:** Whenever tabs, file layout, pricing/rate IDs, cap logic, or rules change, update `AGENTS.md`, `DESIGN.md`, and `README.md` in the same commit.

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
python3 scripts/test-account-switch.py blood/codex_usage  # synthetic native account-switch/offline regression
```

CI (`.github/workflows/ci.yml`) installs the verified Blood compiler and runs `./scripts/check.sh` on every push to `main` and every pull request. Local pre-commit checks can be enabled with `git config core.hooksPath .githooks`.
