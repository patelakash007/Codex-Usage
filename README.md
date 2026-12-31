# Codex-usage

A fast, privacy-first **Codex CLI (`codex`)** usage tracker and zero-JavaScript mobile dashboard built in **Native Blood** for **Android Termux**, published directly to **GitHub Pages**.

Live dashboard: **https://patelakash007.github.io/Codex-Usage/**

---

## Daily Workflow

Run one command from anywhere in Termux:

```sh
codex-publish
```

Then open **https://patelakash007.github.io/Codex-Usage/** in Android Chrome.

No flags, subcommands, or background daemons to manage.

---

## What `codex-publish` Does

The command builds `blood/codex_usage` if it is missing or a Blood source file is newer. The binary then performs the following steps.

1. **Scans local sessions (read-only metadata only).** Reads `~/.codex/sessions/rollout-*.jsonl` and `~/.codex/archived_sessions/rollout-*.jsonl` to collect numeric metadata: model + reasoning effort (`low`, `medium`, `high`, `xhigh`, `max`, or `default`), fresh input, cache read, visible output, hidden thinking, `AgentMessage` streaming speed & reply time, `task_complete` first-word latency (TTFT) & task duration, task links, tool categories, `ContextCompaction` (`Memory cleanups`), and per-call `rate_limits`. Deduplicates copied events, handles post-compaction zero-delta snapshots, enforces fork boundaries (`subagent_history_start_ordinal`), and cross-checks totals against `~/.codex/state_5.sqlite` when present. The scanner parses rollout records locally and extracts usage metadata only.
2. **Probes live quota & decimal plan history.** Queries `codex app-server` for live 5-hour/weekly quota meters, reset credits, and account daily buckets, and fetches OpenAI's decimal 7-day plan history (`plan_limit_history?days=7`) via `curl` into `plan_history.csv`, `plan_breakdown.csv`, and `account_daily.csv`. Falls back cleanly to saved CSVs when offline. A detected account switch archives the previous account and clears its cached tables even if fresh history is unavailable.
3. **Prepares the new snapshot.** Validates saved CSVs and dates, merges daily records while retaining higher totals, then calculates trends and caps from the new rows in memory. After the privacy checks pass, it archives changed daily files under `archive/days/` and writes each file atomically.
4. **Measures per-model & pool caps live.** Rebuilds `cap_history.csv` from compatible single-model rollout intervals and live history readings (with sanity floors), and measures **each model's own real 5-hour and weekly API-dollar cap directly from `plan_breakdown.csv` + local rollouts**—respecting OpenAI's `data_as_of` reporting delay and filtering out windows with `>15%` off-device web/mobile/desktop usage.
5. **Refreshes `FINDINGS.md`.** Updates the automatic summary header while keeping personal notes below `<!-- end automatic summary -->` untouched.
6. **Renders `index.html`.** Generates a zero-JS, mobile-first HTML/CSS/SVG dashboard with exact fixed-point integer math, light & dark mode, and no current remaining-quota balance.
7. **Sanitizes & publishes.** Passes public files through strict column allowlists (`37` / `19` / `11` columns) and a payment/secret blocker (fail-closed), commits only the 5 public outputs (`index.html` + `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`) on `main`, and pushes to GitHub Pages.

---

## How Codex Billing Differs (Model Boosts, Traps & Reporting Delay)

OpenAI Codex behaves differently from flat-cap plans in ways the tracker accounts for automatically:

- **One meter, different costs.** A dollar of API value can use different amounts of quota depending on the model. Past boosts and unusually fast quota use can change. The dashboard reports observed values for this account.
- **Zero hardcoded multipliers or trap lists.** OpenAI can change boosts or traps silently at any time. `rates.json` includes verified short and long-context API prices for every listed model, while `Codex-usage` measures every model's real weekly cap live from `plan_breakdown.csv` and surfaces it right on the **Model** tab (`Wk cap · measured`).
- **`plan_breakdown.csv` has a multi-hour reporting delay (`data_as_of`).** OpenAI's plan-limit history API reports through `data_as_of` (typically UTC midnight / `05:30 IST`, several hours behind real time, and up to ~24 hours for brand-new models). Local rollout spend is matched strictly inside `[start_utc, min(end_utc, as_of_utc)]` and deduplicated by latest `as_of_utc` so delayed snapshots never distort caps.
- **Shortened weekly cycles & shared account quota.** Reset credits can end a weekly window early (15h–20h instead of 7 days), and ChatGPT Web/Mobile/Desktop/Cloud share the same account meter. Closed cycles use exact `start_utc..end_utc` from `plan_history.csv` (never overlapping fake 7-day spans), and multi-device windows (`>15%` off-device surface points) are excluded from phone cap measurements.

---

## What the Dashboard Tracks

Built for mobile screens (`360px`–`390px`), zero JavaScript, light & dark modes, crisp inline SVGs, smooth CSS animations, and **no current remaining-quota balance** on public pages.

- **Overview** shows lifetime tokens, API value, tasks and calls, token mix, the top three model + effort variants by calls, and today's cache performance against the lifetime average.
- **Usage** separates the Codex weekly meter (**Wk**) from the five-hour speed breaker (**5h**), using **model-weighted caps** measured live from `plan_breakdown.csv`. It includes month-to-date use (**Mo**), estimated token budgets, non-overlapping closed cycles, and cap watch.
- **Behaviour** compares the current seven IST dates with the previous seven (**7d**). Pick any active model + reasoning effort variant. Thinking (`≥3` calls) and streaming speed (`≥2` messages) match across 12 strata (`4 input sizes × 3 IST traffic bands`), using the same 50K, 100K and 200K input boundaries as Pattern. Turn-level first-word wait falls back to the 3 IST traffic bands when turns are sparse, and `Time / reply` (`AgentMessage`) stays separate from `Time / task` (`task_complete`). Small or unmatched samples carry **Est.**
- **Pattern** shows lifetime workload direction, daily means, activity by date and time (14-day pulse, 28-day heatmap, 24-hour rhythm), overnight-safe streaks, input size and reasoning effort (`Low`, `Med`, `High`, `XHigh`, `Max`, and `Default` for missing effort), cache reuse after breaks, sessions, spike days (`> p90 && ≥ 2× median`), and tool reliability.
- **Model** opens with the three most-used model + effort variants by calls. Tap A, B, or C to swap any column. Comparisons cover cost, each model’s independently measured weekly and five-hour caps, streaming speed, first word, task duration, output, thinking, cache + TTL, tools, and the weekly-only **Practically unlimited** estimate.

### Reading the estimates

**Usage** divides each priced model’s spend by its own measured cap and adds those fractions. A missing cap for a priced model leaves that window’s utilization blank. An idle window can use the pool median for reference. The pool reference and Cap watch use the current price revision and filter out intervals below $10 per five hours or $40 per week. Overlapping rollout and history measurements count once per meter. The calculation takes the earliest finishing compatible intervals and keeps every row in the saved history. These filters never apply to individual model measurements.

**Closed cycles** shows phone spend, the effective cap for that cycle’s model mix, estimated utilization and, when reporting is complete through the end of that cycle, a separate account percentage. Other devices and local estimation error can cause a gap. The same-time comparison uses each cycle’s own model mix to show API value and estimated utilization. The prior comparison stays blank if the previous cycle ended before the same elapsed time.

**Token budget** counts all tokens used. Each estimate uses tokens and API spend from the same priced calls. Idle windows use the lifetime blend. Active windows without priced usage show a dash. Monthly and lifetime estimates prorate the weighted weekly cap over calendar days. Missing prices reduce coverage. The seven-day trend uses seven IST calendar dates including today.

The **Practically unlimited** estimate uses the weekly limit only. Weekly capacity counts whole tasks using the unrounded spend of tasks handled by a single model and effort. Both headroom checks use the exact lifetime task pace. The 90% cache and 55% thinking thresholds use token counts before display rounding. The dashboard shows **Est.** for partial scans and models with fewer than two direct weekly measurements. A positive verdict requires at least 2× your lifetime weekly task pace inside that model's weekly cap plus at least four of six Codex-calibrated checks (cache hit rate, fresh/total input size, per-call cost fit, thinking share or ≥5× headroom, streaming speed/TTFT, and turn duration). Mixed-variant tasks are excluded from per-variant task costs, task durations and tool attribution. Child-session tools follow the same root task as their calls. First-word comparisons use the first request size. Streaming comparisons pair each timed reply with its following token count in the same turn.

**Behaviour** checks prices independently in each seven-day period. API value requires all calls in that period to be priced. Cost per task requires prices for the single-variant tasks that started in that period.

**Reliability** uses calls in turns with a recorded outcome and tasks with a recorded root outcome. Aborted and errored turns count as failures. Open tasks still contribute to workload and spend.

**Cache TTL** is an observed reuse estimate showing the longest sampled break band (`<1m`, `1–5m`, `5–30m`, `30m+`, ≥5 calls per band) holding at least 80% of the under-one-minute cache hit rate. The estimate describes these calls only.

---

## Formatting & Math Guarantees

- **Exact integer math only (zero floats):** Scaled integers throughout (USD `×10,000`, micro-USD `×1,000,000`, quota fractions & decimal points `×10⁸`, percentages `×10`) with half-up rounding and overflow-safe `mul_div_u64`.
- **Readable adaptive precision:** Billions to 2 decimals (`1.22B`), `M`/`K` to 1 decimal (`613.6M`, `48.4K`), hours `≥24h` as `4d 17h`, minutes `1–9m` as `1m 52s`, non-zero costs `<$0.05` to 3 decimals (`$0.007`), totals `≥$100` as whole dollars (`$183`), speeds `≥100 tok/s` and deltas `≥100%` as whole numbers, counts `≥10,000` compacted (`13.3K`), low-sample/unmeasured items labeled **`Est.`**, and **`Memory cleanups`** everywhere (never `Compactions`).
- **Cache vs. lifetime average:** Today’s cache performance is compared against your own lifetime average cache hit rate, computed per call at each model's exact `rates.json` tier—never `vs 0%`, `Before cache`, or vs-zero `"Cache saved"`.
- **Models always include effort:** Tracked with explicit reasoning effort (`gpt-6.3-astra (high)`, `gpt-6-luna (xhigh)`, `gpt-6.2-sol (default)`) priced from `rates.json` (including the 272k long-input tier). The long tier starts above 272,000 input tokens. If that tier is missing, the call stays unpriced. Calls without a saved rate stay visible in call/token counts and mark dollar totals `priced only`.

---

## Privacy by Design

- **Local processing.** The dashboard and exports contain aggregate usage. They omit prompts, replies, tool arguments and raw session identifiers.
- **Never published:** Local CSVs (`history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, `account_history.json`, `allowance_estimates.csv`, and legacy journals), local `FINDINGS.md`, `archive/`, and `blood/codex_usage` are gitignored and blocked by `scripts/check.sh`.
- **Fail-closed sanitizers:** Public exports in `examples/` enforce strict column allowlists (`37` / `19` / `11` columns), strip current quota lines and personal notes below `<!-- end automatic summary -->`, and abort publishing if any blocked payment or secret term appears.

See [DATA_SOURCES.md](DATA_SOURCES.md) for the full source-by-source privacy breakdown.

---

## Repository Layout

Native Blood: **10 batches**, **50 source files**, compiled into one `android-arm64` binary.

```text
codex-publish                 Single publish command (stages & pushes only public files)
AGENTS.md                     Repo engineering rules, Codex domain math & verification gate
DESIGN.md                     Five-tab mobile dashboard blueprint
DATA_SOURCES.md               Plain-language guide to data sources & privacy
rates.json                    Public API list prices (standard + 272k long-input tiers)
blood/
  package.blood               Blood manifest (10 batches)
  core/         (4 files)     Exact integer math, formatters, IST time & JSON text helpers
  csv/          (2 files)     Single RFC-4180 CSV reader & header-name table parsers
  privacy/      (4 files)     Column allowlists, term blocker & fail-closed sanitizers
  scan/         (5 files)     Read-only rollout scanner, events, pricing & sqlite cross-check
  live/         (3 files)     `codex app-server` probe, decimal plan history & JSON helpers
  analyze/      (3 files)     Exact integer summaries, 7d bridge & history meter
  insights/    (13 files)     Per-model caps, meter cycles, behavior, rhythm, tasks,
                              sessions, tools, comparison, discoveries & bundle
  store/        (5 files)     Daily merge, history append, single-model caps, plans & FINDINGS
  dashboard/    (9 files)     Zero-JS HTML/CSS/SVG renderer & 5 modular tab modules
  app/          (2 files)     Environment helpers & single entry point (`main.blood`)
fixtures/                     Synthetic rollout test fixtures
scripts/
  check.sh                    Full check suite (shell, privacy, forbidden files, zero-JS HTML, Blood)
  test-account-switch.py      Native account-switch and offline-isolation regression
index.html                    Generated zero-JS GitHub Pages dashboard
examples/                     Sanitized public CSVs & `FINDINGS.md`
```

---

## Build & Verify on Termux

Requires Termux (`android-arm64`) with `clang`, `sqlite3`, `curl`, `git`, and `blood` (`codex` is optional for offline runs).

```sh
export BLOOD_CC="$(command -v clang)"

cd blood
blood lint                                            # ok: 0 lint findings
blood lint --dead --entry codex_usage.main            # 0 dead
blood check                                           # ok: check
blood test --engine vm                                # all unit tests
blood build --release --target android-arm64 -o codex_usage
cd ..

./scripts/check.sh                                    # full repo verification
python3 scripts/test-account-switch.py blood/codex_usage # synthetic account-switch regression
```

Optional shortcuts:

```sh
ln -sf "$PWD/codex-publish" "$HOME/.local/bin/codex-publish"  # run codex-publish anywhere
git config core.hooksPath .githooks                           # enable pre-commit checks
```

---

## License

MIT — see [LICENSE](LICENSE).
