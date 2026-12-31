# DESIGN.md — Dashboard Blueprint

Read this alongside `AGENTS.md` before designing, editing, or rebuilding the `Codex-usage` dashboard (`index.html` and `blood/dashboard/`).

> **Status:** Fully implemented and live in the 5-tab Blood renderer (`blood/dashboard/`). Treat this file as the permanent UI contract for all future dashboard edits.

---

## 1. Visual Philosophy & Purpose

- **Feel:** Clear, concise, clean, cool fonts, minimal-looking yet **colourful, joyful, and enjoyable** on mobile (`360px`–`390px`), in both **Light and Dark mode**, with **crisp inline SVGs**, **smooth CSS animations**, and a distinct Codex **teal/emerald** palette.
- **The 4-Way Story:** Summarize what **I**, **My Plan / API Value**, **Codex CLI**, and **OpenAI** each do and give — at a glance, not as a spreadsheet. *(Keep all private payment/billing details strictly off public output per `AGENTS.md`.)*
- **Building Blocks:** Built mainly from **pills, cards, SVGs, pie/ring charts, graphs, visual bars/gauges, big numbers, and symbols** (`↑ ↓ → ⚡ ✓ ✕ ~`).
  - Use **cards** for grouped topics.
  - Use **two-number comparison pills** (`Prior → Now`) for shifts and deltas.
  - Use **SVGs / charts / heatmaps / bars** for distributions and trends.
- **Hard Bans (Never Use):**
  - No `<table>` layouts
  - No sentences, paragraphs, or footnotes
  - No raw data dumps (use `613.6M`, `1.22B`, `$183`, `96.8%` — never raw 10-digit integers or zero-noise diagnostics)
  - No collapsibles (`<details>`, accordions, `+` drawers)
  - No long lists (keep cards tightly capped and skimmable)
  - No JavaScript (`<script>` is forbidden)
  - No current remaining-quota balance and no `vs 0%` / `Before cache` / vs-zero `"Cache saved"` displays
- **Always Modular & Always Live:**
  - The dashboard is **always modular** in native Blood: each tab lives in its own file under `blood/dashboard/tabs/`, shared SVG visuals in `blood/dashboard/charts/`, shared theme & smooth animations in `blood/dashboard/shell.blood`, and shared building blocks in `blood/dashboard/html.blood`.
  - Every number and visual refreshes automatically via `codex-publish` — nothing hardcoded or stale.

---

## 2. Exact Time-Window & Label Rules

Never blur these windows together:

| Badge | Meaning | Notes |
|---|---|---|
| **`All`** | Lifetime | All-time totals, shares, averages, patterns |
| **`7d`** | Rolling 7 days | Current 7 days vs. Prior 7 days — **never** call this "weekly" |
| **`Wk`** | Account weekly meter | Real Codex weekly quota cycle (supports shortened reset-credit windows via `plan_history.csv`) — the **real limit** |
| **`5h`** | 5-hour quota window | Treated explicitly as a **speed breaker**, not the real limit |
| **`Mo`** | Monthly | Month-to-date & monthly pace |
| **`Est.`** | Estimated / low data | Short badge for low-sample models, unmeasured per-model caps (e.g., before `plan_breakdown.csv` catches up past its `data_as_of` delay), or derived token budgets |

Additional precision rules (implemented in `blood/core/format.blood`):
- Billions: 2 decimals (`1.22B`, `1.13B`) · Millions/Thousands: 1 decimal (`613.6M`, `48.4K`)
- Hours `≥ 24h`: days + hours (`4d 17h`) · Minutes `1–9m`: include seconds (`1m 52s`)
- Money: non-zero `< $0.05` → 3 decimals (`$0.007`); `$0.05–$99.99` → 2 decimals (`$0.27`, `$18.33`); `≥ $100` → whole dollars (`$109`, `$183`)
- Speeds `≥ 100 tok/s` and deltas `≥ 100%` → whole numbers (`235 tok/s`, `+174%`)
- Counts `≥ 10,000` → compact (`13.3K`, `16.2K`)
- Model variants always include reasoning effort (`gpt-6.3-astra (high)`, `gpt-6-luna (xhigh)`, `gpt-6.2-sol (default)`), never bare base names
- Use **`Memory cleanups`** consistently (never `Compactions`)

---

## 3. Codex-Specific Data & Calculation Contract

Because OpenAI Codex differs from Antigravity, the UI must honor these exact mechanics:
- **API value pricing:** Use the verified short or long-context price tier for every listed model; include cached input when testing the 272K threshold.
- **Per-model caps, boosts & traps stay live (never hardcoded):** `gpt-6.3-astra` (~3× boost), `Sol` / `5.6-luna`, `6-luna`, and trap models (`gpt-6.1-terra`, `gpt-6.2-astra`) all have different real API-dollar caps inside the same `codex` meter. Every cap is measured live from `plan_breakdown.csv` (`[start_utc, min(end_utc, as_of_utc)]`, filtering out `>15%` off-device surface windows).
- **Reporting lag handled gracefully:** Because `plan_breakdown.csv` lags by several hours (`data_as_of` UTC midnight), any newly used model with no breakdown yet shows `—` / `Est.` instead of inheriting another model's boosted cap.
- **Account isolation:** A detected account switch archives and clears the previous account's cached tables even when new history is unavailable. Later offline runs must not restore the previous account's measurements.
- **Model-weighted `Usage`:** Weekly limit, 5h speed breaker, Month to date, Token budget, and Closed cycles weight each model's local spend against its own measured cap to estimate local use. The phone estimate can differ from account use. Show a dash for missing caps on priced spend.
- **Distinct reply vs. task timing:** `Time / reply` uses `AgentMessage` streaming duration, while `Time / task` uses `task_complete` full turn duration.

---

## 4. Minimum 5-Tab Architecture

### Tab 1 — `Overview` (`All` · Lifetime)
- Lifetime hero: **Total Tokens** (`613.6M` → `1.xxB` once in billions), API value, tasks, and calls. Mark API value `priced only` when prices are missing.
- **Token shares** (donut / ring + pills): Cached, Fresh input, Visible, Thinking (+ visible vs. thinking reply bar).
- **Top 3 model share** (horizontal bars across `model (effort)` variants by calls).
- **Cache hit rate**: Lifetime average vs. Today (`+pts` & dollar delta vs. lifetime average — shown when today has activity).
- Compact 4-way summary strip (`Me · Plan · Codex CLI · OpenAI` + 7d share bar).

### Tab 2 — `Usage` (`Wk · 5h · Mo` · Model-Weighted)
- **Weekly limit (`Wk` — Real Limit):** Visual utilization meter against the current cycle's **model-weighted cap**, elapsed cycle time (`12h in`), and comparison with the prior closed cycle at the same elapsed time. Show its API value and utilization at its own model mix. Use direct quota fractions for Wk and 5h. Hide dollar spend when all calls in a window lack prices.
- **Speed breaker (`5h`):** Compact burst utilization against the 5h model-weighted cap, plus Typical and Peak last-5h pills.
- **Month to date (`Mo`):** Utilization and monthly pace against the model-weighted monthly cap.
- **Token budget (`Used / Est.`):** Visual comparison of estimated total token allowance vs. tokens actually used across `All`, `Mo`, `Wk`, and `5h`. Count all tokens used. Estimate tokens per dollar from priced calls in the same period. Use the lifetime blend only for idle periods.
- **Closed cycles (`Wk · vs cap`):** Real non-overlapping closed cycles from `plan_history.csv` (`start_utc..end_utc`, respecting shortened reset-credit windows) with phone spend, the effective cap for that cycle’s model mix and estimated utilization. A separate account bar appears only when accounting covers the full closed cycle.
- **Cap watch (`Wk · 5h`):** Historical limit-change check (`Earlier 5 → Latest 5`), weekly limit hits, reset credits, refills (`Est.`), and weekly cap checks. Select non-overlapping measurements for each meter.

### Tab 3 — `Behaviour` (`Prior 7d` vs. `Now 7d` · Gut-Feeling Tester)
- **Per-model shift cards (`Prior 7d → Now 7d`):** Native variant selector + two-number comparison pills with directional symbols for every active `model (effort)` variant:
  - Speed (`tok/s`, matched on 12 bands using the same input ranges as Pattern), First word (TTFT on the first request, labeled `IST` when matched only by traffic band), Thinking (matched on 12 bands), Output / call, Input / call, Cache hit, **`Time / reply`** (`AgentMessage`), **`Time / task`** (`task_complete`), API value, and Cost / task.
  - Check API value and single-variant task price coverage independently on each side. Use the same speed shift calculation for the badge and highlight.
  - Badge: `✓ STEADY`, `⚡ SHIFT`, `Mix shift`, or `Est.` when matched coverage is limited.
- **Traffic bands (`All · IST`):** Clearly separates `US peak (18–04)`, `India day (09–18)`, and `Off-peak (04–09)` first-word latency and streaming speed.

### Tab 4 — `Pattern` (`All` · 100% Lifetime Workload & Insights)
- **Workload direction (`↑ Growing` / `↓ Lighter`):** 14-day pulse bars (`Prior 7d` vs. `Now 7d`), daily means (tokens, tasks, calls), rolling 7d tasks & tokens/task, and Prior Mo vs. Mo to date.
- **Activity visuals:** 28-day token heatmap, overnight-safe active streak & best streak, and 7d-block multi-week arc.
- **Daily rhythm:** 24-hour 12-bucket rhythm bars (`Night %`, `20–04 IST`) and Weekday vs. Weekend average pills.
- **Work mix:** 4-bucket input size mix (`<50K`, `50–100K`, `100–200K`, `200K+`) and 5-level Codex reasoning-effort mix (`Low`, `Med`, `High`, `XHigh`, `Max`) plus a separate `Default` cell.
- **Cache after breaks:** Decay bars across `<1m`, `1–5m`, `5–30m`, `30m+`, and variant `Switch`.
- **Reliability:** Call and task success rates for recorded outcomes only, tool success rates, sessions, typical session duration, peak day, top task, `Memory cleanups`, and `Spike days` (`> p90 && ≥ 2× median`).

### Tab 5 — `Model` (`A · B · C` Comparison + Practically Unlimited)
- **3 Selector Boxes (`A`, `B`, `C`) at the top:**
  - Default on load to the **Top 3 most-used `model (effort)`** variants.
  - Tap any box to pick *any* model + *any* reasoning effort to compare side-by-side (zero JS, zero collapsible).
- **Practically Unlimited Verdict (Hidden Under-the-Hood Logic · Per-Model Weekly Limit Only):**
  - Evaluated **strictly against each model's own measured weekly cap (`Wk`)** from `plan_breakdown.csv` — never assuming Astra's 3× boost for other models (`5h` is a speed breaker, not the real limit).
  - A partial scan or fewer than two direct weekly samples gives `Est.`. Otherwise the verdict checks ≥2× lifetime weekly task fit using the unrounded pace plus Codex-calibrated cache, context, cost/call, thinking/headroom, streaming speed/TTFT, and turn duration. Apply the cache and thinking thresholds to raw counts before rounding percentages.
  - On screen, shows only a clean verdict pill (**`✓ YES`**, **`✕ NO`**, or **`Est.`**) + estimated weekly tasks (`tasks / Wk`) — never exposing messy rule formulas.
- **Visual 3-Way Comparison Cards Below (`A` vs. `B` vs. `C` bars & pills):**
  - Share a scale across all selectable variants for each metric. Use 100% for percentages and the largest observed value for other bars.
  - **API value:** Cost / task, Cost / call, Cost / 1M tokens, **`Wk cap · measured`** and **`5h cap · Est.`**. Each comes from its own window.
  - **Response:** Streaming speed (`tok/s`), First word, Time / task.
  - **Output:** Output / call, Output / task, Thinking tokens, Thinking share.
  - **Cache & tools:** Hit rate (`↑`/`↓`), observed Cache TTL (`Est.`), Tools / task (`↑`/`↓`), and Top tools. Include child-session tool events on their root task and exclude mixed-variant tasks.

---

## 5. User's Original Description

> Dashboard should be clear, concise, clean, well designed, cool fonts, minimal looking, colourful, joyful, enjoyable.
>
> Made up of mainly: Pills, cards, charts, pie chart, graphs, visuals, visualizations, numbers, symbols.
>
> It should be summary of my dashboard, something like what does I, my Money, plan, Codex CLI and OpenAI does and give.
>
> Not a spreadsheet, not every Data needed to be shown, it just need to be understood.
>
> No table, no sentence, no raw data dump, no collapsible and long list.
>
> All clean, purposeful, beautiful and skimmable.
>
> It should have atleast Five tabs at minimum and atleast:
> 1. Overview (lifetime everything, Tokens, thinking share, input share, output share, Cache hit share, Cache hit rate, top three model share),
> 2. Usage ( meter based, quota utilisation, API equivalent cap, how much I utilise in week or 5 hour or month, total Token I get overall and used overall, weekly quota, 5 hour quota and month).
> 3. Behaviour or Gut feeling tester (past 7 days vs currently model, speed, latency, thinking, output, cost, cost per task, using more Tokens, time per tasks, Cache, and etc which I can know if model behaviour have changed from last 7 days or not, peak and off peak taken care).
> 4. Pattern (my workload, using more or less, Tokens used, is working getting huge or less, any insights, patterns, here everything should be lifetime, it will show how much work I do daily or in 7 days or in month or any insights, hidden pattern or anything).
> 5. Model and is it practically unlimited (here comparison of models and thinking should happen, like comparing any model with any thinking effort vs any model vs any thing effort, Cache improving or not, Tool use, which tools it was using does, it increased or decreased it, should have three boxes in which I will choose the three model with reasoning effort, default screen UI should show to three most use models, bottom of them will show comparison like cost per task or call, output per task or call, thinking Tokens used, Cache hit rate, Cache TTL, any etc, which can help me understand which model or which effort I will choose).
>
> Somewhere cards will be useful, somewhere two numbers comparison in pills will be useful, somewhere graphs and visualizations, somewhere etc and etc.
>
> Everything should be based and updated with repo with `codex-publish`, nothing should be stale, as we are collecting, scanning and tracking Data.
>
> Dashboard and my each tabs should be modular, just like my repo is. I mean it is so easy to check, make, test, verify and edit.
>
> Is it practically unlimited verdict, show have some hidden and underhood calculation and logic, which should judge everything based on lifetime and average, Cache, context, cost per tasks, cost per call and etc relevant and useful ones, for weekly limit only, as 5 hour is not a limit, it is speed breaker, real limit is only weekly limits.
>
> Lifetime means everything, all, average and etc, 7 days means prior 7 days, week means the weekly limits timing of my account.
>
> Weekly shouldn't mean 7 days here, so it wouldn't be confusing to see how past days gone and how past weekly quota is gone.
>
> Some models shouldn't have been used my me so much times, it should have less Data to do such calculations accurately, just mention estimated in abbreviation in Est.
>
> I know it is hard for some things and super easy for few, we have Data, it is been over one month, so we can establish things.
>
> I don't know how to design them, what to add or remove or what UI will look like.
