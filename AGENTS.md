# AGENTS.md

Read this first before making any change to `Codex-usage`.

## Context & Audience
- Personal project for a **non-coder on Android Termux (`android-arm64`)**.
- The user’s entire workflow is **two things**: run `codex-publish`, then open the **GitHub Pages** dashboard (`index.html`) in Android Chrome.
- Keep replies **plain, short, and human**.

## Architecture (`v1.0.0`, Native Blood)
- **`codex-publish`** — single user-facing command (symlinked to `~/.local/bin/codex-publish`). Runs `blood/codex_usage <root> <stage_dir>`, atomically moves `index.html` and sanitized `examples/{history.csv,daily_history.csv,plan_history.csv,FINDINGS.md}`, and commits/pushes on `main` when `origin` is configured.
- **`blood/`** — 7 focused modules + `package.blood`:
  1. `csv.blood` (`.Early`) — single RFC-4180 CSV parser, `HistoryData` I/O, formatting helpers.
  2. `privacy.blood` (`.Early`) — blocked private/payment term matcher, column allowlists, `FINDINGS.md` marker guard, fail-closed `write_public_stage`.
  3. `scanner.blood` (`.Early`) — `Window`/`Meter`, `TokenCounts`, `ReferencePrice` (`rates.json`), event reconciliation, activity timing, read-only rollout scanner + optional `sqlite3` index check.
  4. `analyze.blood` (`.Early`) — usage summaries, daily breakdown, 7-day trend, saved 5-hour distribution, reset count, chart windows.
  5. `account.blood` (`.Early`) — live quota (`codex app-server`), decimal plan history (`curl`), comparable cap intervals.
  6. `dashboard.blood` — zero-JS mobile light/dark HTML renderer (`render_mobile_dashboard`) with inline CSS.
  7. `main.blood` — single `codex-publish` entry point.
- **Intentionally excluded:** no offline `report.html`, no `blood/wasm/`, no JS, no `retest.blood`, no extra CLI subcommands or flags.

## Rules
- Keep prompts, replies, tool arguments, raw IDs, emails, credentials, and private payment details out of outputs and Git.
- Never commit `blood/codex_usage` or any gitignored personal CSV/JSON/archive file.
- Preserve `FINDINGS.md` content below `<!-- end automatic summary -->`.
- Keep `index.html` zero-JS and mobile-friendly (`360px`–`390px`, light & dark mode).
- Always run `blood lint`, `blood check`, `blood test --engine vm`, and `./scripts/check.sh` before committing.
