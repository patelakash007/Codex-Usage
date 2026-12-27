# AGENTS.md

Read this first before making any change to `Codex-usage`.

## Context & Audience
- Personal project for a **non-coder on Android Termux (`android-arm64`)**.
- The user’s entire workflow is **two things**: run `codex-publish`, then open the **GitHub Pages** dashboard (`index.html`) in Android Chrome.
- Keep replies **plain, short, and human** — avoid unnecessary jargon.

## Architecture (`v1.0.0`, Native Blood)
- **`codex-publish`** — the only user-facing command (symlinked to `~/.local/bin/codex-publish`). Runs `blood/codex_usage <root> <stage_dir>`, atomically moves the 5 allowlisted public files (`index.html`, `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`), commits on `main`, and pushes to GitHub Pages.
- **`blood/`** — 7 focused modules + `package.blood`:
  1. `csv.blood` (`.Early`) — single RFC-4180 CSV reader, `HistoryData` I/O, and display formatters.
  2. `privacy.blood` (`.Early`) — blocked private/payment term matcher, column allowlists, `FINDINGS.md` marker guard, and fail-closed `write_public_stage`.
  3. `scanner.blood` (`.Early`) — `Window`/`Meter`, `TokenCounts`, `ReferencePrice` (`rates.json`), event reconciliation, activity timing, read-only rollout scanner, and optional `sqlite3` index check.
  4. `analyze.blood` (`.Early`) — usage summaries, daily breakdown, 7-day trend, saved 5-hour distribution, reset counts, and chart windows.
  5. `account.blood` (`.Early`) — live quota (`codex app-server`), decimal plan history (`curl`), and comparable cap intervals.
  6. `dashboard.blood` — zero-JS **Sketchbook × Neobrutalism** mobile HTML renderer (`render_mobile_dashboard`) with 6 CSS radio tabs (`All`, `Home`, `Quota`, `Daily`, `Models`, `Speed`), pure-CSS `◐ Theme` toggle, and all 8 cards wired.
  7. `main.blood` — single `codex-publish` entry point.
- **Intentionally excluded:** no offline `report.html`, no `blood/wasm/`, no JavaScript, no `retest.blood`, no `billing.blood`, and no extra CLI subcommands or flags.

## Rules (Non-Negotiable)
- **Single CSV reader:** add parsing fixes or new fields in `blood/csv.blood`; do not duplicate CSV loops.
- **Ownership & lint:** mark small value-only structs `@derive(Copy)`; keep `blood lint` at **`ok: 0 lint findings`**.
- **Privacy & safety:** never read or publish prompts, replies, tool arguments, raw IDs, emails, credentials, payment amounts, or `FINDINGS.md` content below `<!-- end automatic summary -->`. Never commit `blood/codex_usage` or any gitignored personal file.
- **Keep `index.html` zero-JS** and mobile-friendly (`360px`–`390px`, light & dark mode).
- **Use `command -v clang`** instead of `which clang` on Termux.

## Verification Before Committing
```sh
export BLOOD_CC="$(command -v clang)"

cd blood
blood lint       # must print: ok: 0 lint findings
blood check      # must print: ok: check
blood test --engine vm
blood build --release --target android-arm64 -o codex_usage
cd ..

./scripts/check.sh   # must pass all checks
```
