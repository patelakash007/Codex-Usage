# Codex-usage

A fast, privacy-first **Codex CLI (`codex`)** usage tracker and zero-JavaScript mobile dashboard built in **Native Blood** (`v1.0.0`) for **Android Termux**, published directly to **GitHub Pages**.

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

Each run invokes the native Blood binary (`blood/codex_usage`) end-to-end:

1. **Scans local sessions (read-only metadata only).** Reads `~/.codex/sessions/rollout-*.jsonl` and `~/.codex/archived_sessions/rollout-*.jsonl` to collect numeric metadata: model + reasoning effort, fresh input, cache read, visible output, hidden thinking, `AgentMessage` streaming speed, first-word latency (TTFT), turn duration, task links, tool action categories, and per-call `rate_limits`. Deduplicates copied events, handles post-compaction zero-delta snapshots, excludes unsafe forks, and cross-checks counts against `~/.codex/state_5.sqlite` when present. Never reads prompts, replies, or tool arguments.
2. **Merges daily totals.** Updates `daily_history.csv` (and archives prior snapshots under `archive/days/`) while keeping any older higher counts intact so pruning old rollouts never erases history.
3. **Probes live quota & plan history.** Queries `codex app-server` for live 5-hour/weekly meter readings and fetches decimal 7-day plan history via `curl` into `plan_history.csv`, `plan_breakdown.csv`, and `account_daily.csv`. Appends a reading to `history.csv` and falls back cleanly to saved CSVs when offline.
4. **Measures plan limits.** Rebuilds `cap_history.csv` from compatible live readings in `history.csv` and continuous per-session rollout `rate_limits` progressions to estimate 5-hour and weekly API-equivalent limits—automatically skipping resets, price-schedule changes, partial scans, unpriced-model changes, and off-device/Cloud jumps (with conservative sanity floors).
5. **Refreshes `FINDINGS.md`.** Updates the automatic summary header while keeping personal notes below `<!-- end automatic summary -->` untouched.
6. **Renders `index.html`.** Generates a zero-JS, mobile-first HTML/CSS/SVG dashboard with light & dark mode support and no current remaining-quota balance.
7. **Sanitizes & publishes.** Passes public files through strict column allowlists and a payment/secret blocker (fail-closed), commits only the 5 public outputs (`index.html` + `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`) on `main`, and pushes to GitHub Pages.

---

## What the Dashboard Tracks

Designed around the permanent 5-tab mobile blueprint in [DESIGN.md](DESIGN.md) for mobile screens (`360px`–`390px`), zero JavaScript, light & dark modes, crisp inline SVGs, smooth CSS animations, and **no current remaining-quota balance** on public pages.

- **Overview** shows lifetime tokens, API value, tasks and calls, token mix, the top three model + effort variants by calls, and today's cache performance against the lifetime average.
- **Usage** separates the Codex weekly meter (**Wk**) from the five-hour speed breaker (**5h**), using model-weighted caps measured directly from `plan_breakdown.csv` + local rollouts. It includes month-to-date use (**Mo**), estimated token budgets, non-overlapping closed cycles, and cap watch.
- **Behaviour** compares the current seven IST dates with the previous seven (**7d**). Pick an active model + reasoning effort variant. Thinking and streaming speed compare matched input sizes and IST time bands (Peak vs. Off-Peak), and turn-level first-word wait falls back to IST traffic bands when turn counts are sparse. Small or unmatched samples carry **Est.**
- **Pattern** shows lifetime workload direction, daily means, activity by date and time (14-day pulse, 28-day heatmap, 24-hour rhythm), effort and prompt-size mix, cache reuse after breaks, sessions, and tool reliability.
- **Model** opens with the three most-used model + effort variants by calls. Tap A, B, or C to swap any column. The comparisons cover cost, **each model's own measured weekly cap** (so boosts and quota traps show up live without hardcoding multipliers), speed, output, thinking, cache + TTL, tools, and the weekly-only **Practically unlimited** estimate.

### Reading the estimates

Usage compares locally observed API value against **per-model caps measured live from `plan_breakdown.csv`** (filtering out off-device web/mobile/desktop windows), falling back to median pool caps when a model has no breakdown yet. It can go above 100% when observed costs exceed the estimate. Monthly and lifetime budgets prorate the model-weighted weekly cap over calendar days, and estimated token budgets use the lifetime blended API value per token.

The **Practically unlimited** estimate evaluates strictly against **each model's own measured weekly limit (`Wk`)**—the 5-hour window is treated as a speed breaker, not the real limit, and models without a measured weekly cap stay `Est.` instead of inheriting another model's boosted cap. It checks whether that model's weekly cap covers at least 2× your lifetime task pace alongside cache hit rate, context size, cost per call, thinking share, Codex responsiveness, and task time. Mixed-model tasks are excluded from per-variant task costs and tool attribution.

**Cache TTL** is an observed reuse estimate showing how long cached input stays warm across break bands (`<1m`, `1–5m`, `5–30m`, `30m+`), labeled **`Est.`** when sample counts are low. It measures observed reuse rather than server-side TTL guarantees.

---

## Formatting & Math Guarantees

- **Exact integer math target:** Fixed-point scaled integer arithmetic throughout (USD `×10,000`, micro-USD `×1,000,000`, quota fractions, cap ratios, percentages `×10`) with half-up rounding—no floats.
- **Readable adaptive precision:** Billions to 2 decimals (`1.22B`), `M`/`K` to 1 decimal (`566.9M`, `48.4K`), hours `≥24h` as `4d 17h`, minutes `1–9m` as `1m 52s`, non-zero costs `<$0.05` to 3 decimals (`$0.007`), totals `≥$100` as whole dollars (`$164`), speeds `≥100 tok/s` and deltas `≥100%` as whole numbers, counts `≥10,000` compacted (`13.3K`), low-sample items labeled **`Est.`**, and **`Memory cleanups`** everywhere (never `Compactions`).
- **Cache vs. lifetime average:** Cache performance is compared against your own lifetime average cache hit rate—never `vs 0%`, `Before cache`, or vs-zero `"Cache saved"`.
- **Models always include effort:** Tracked with explicit reasoning effort (e.g., `gpt-6-luna (xhigh)`) priced from `rates.json` (including the 272k long-input tier). Calls without a saved rate stay visible in token/call counts and are marked `priced only` in dollar totals.
- **Multi-device & Cloud aware:** Because OpenAI shares Codex account quota across devices and Cloud tasks while rollout logs stay local, off-device meter jumps are filtered out of `cap_history.csv`.

---

## Privacy by Design

- **Never read:** Conversation prompts, replies, tool arguments, and file contents never leave memory or appear in outputs.
- **Never published:** Local CSVs (`history.csv`, `daily_history.csv`, `cap_history.csv`, `plan_history.csv`, `plan_breakdown.csv`, `account_daily.csv`, `account_history.json`, `allowance_estimates.csv`, and legacy journals), local `FINDINGS.md`, `archive/`, and `blood/codex_usage` are gitignored and blocked by `scripts/check.sh`.
- **Fail-closed sanitizers:** Public exports in `examples/` enforce strict column allowlists (`37` / `19` / `11` columns), strip personal notes below `<!-- end automatic summary -->`, and abort publishing if any blocked payment or secret term appears.

See [DATA_SOURCES.md](DATA_SOURCES.md) for the full source-by-source privacy breakdown.

---

## Repository Layout

Native Blood (`v1.0.0`), compiled into one `android-arm64` binary. See [AGENTS.md](AGENTS.md) for the 10-batch module map.

```text
codex-publish               Single publish command (stages & pushes only public files)
AGENTS.md                   Repo engineering rules & verification gate
DESIGN.md                   Five-tab dashboard design blueprint
DATA_SOURCES.md             Plain-language guide to data sources & privacy
rates.json                  Reference API pricing (standard + 272k long-input tiers)
blood/
  package.blood             Blood manifest (v1.0.0), 10 batches
  core/                     Fixed-point math, formatters, IST time, exact JSON text
  csv/                      RFC-4180 reader, decimal parser, typed tables
  privacy/                  Blocked terms, allowlists, CSV/FINDINGS sanitizers
  scan/                     Rollout scanner, events, pricing, sqlite check, types
  live/                     app-server probe, plan history, JSON helpers
  analyze/                  Summaries, trends, types
  insights/                 Models, meter, capacity, behavior, rhythm, tasks,
                            coverage, tools, comparison, discoveries, bundle
  store/                    Daily merge, history append, caps, plans, findings
  dashboard/                html, shell, page, charts/graphics,
                            tabs/{overview,usage,behaviour,pattern,model}
  app/                      I/O helpers and the single main entry point
fixtures/                   Synthetic rollout test fixtures
scripts/
  check.sh                  Full check suite (shell, privacy, forbidden files, zero-JS HTML, Blood)
index.html                  Generated zero-JS GitHub Pages dashboard
examples/                   Sanitized public CSVs & `FINDINGS.md`
```


---

## Build & Verify on Termux

Requires Termux (`android-arm64`) with `clang`, `sqlite3`, `curl`, `git`, and `blood` (`codex` is optional for offline runs).

```sh
export BLOOD_CC="$(command -v clang)"

cd blood
blood lint                                            # ok: 0 lint findings
blood check                                           # ok: check
blood test --engine vm                                # all unit tests
blood build --release --target android-arm64 -o codex_usage
cd ..

./scripts/check.sh                                    # full repo verification
```

Optional shortcuts:

```sh
ln -sf "$PWD/codex-publish" "$HOME/.local/bin/codex-publish"  # run codex-publish anywhere
git config core.hooksPath .githooks                           # enable pre-commit checks
```

---

## License

MIT — see [LICENSE](LICENSE).
