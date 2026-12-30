#!/usr/bin/env sh
set -eu

# Unified repository check script for Codex-usage.
# Usage:
#   ./scripts/check.sh                   # Full checks
#   ./scripts/check.sh --staged          # Pre-commit checks against git index
#   ./scripts/check.sh --require-blood   # Fail if Blood compiler is unavailable

MODE="full"
REQUIRE_BLOOD=0
if [ "${CI:-}" = "true" ] || [ "${CI:-}" = "1" ]; then
  REQUIRE_BLOOD=1
fi
for arg in "$@"; do
  case "$arg" in
    --staged) MODE="staged" ;;
    --require-blood) REQUIRE_BLOOD=1 ;;
    -h|--help) printf 'Usage: %s [--staged] [--require-blood]\n' "$0"; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROOT="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/codex-usage-check.XXXXXX")"
cleanup() {
  if [ -n "${TMP_DIR:-}" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT INT TERM

ERRORS=0
fail() { printf '[FAIL] %s\n' "$1" >&2; ERRORS=$((ERRORS + 1)); }
pass() { printf '[OK]   %s\n' "$1"; }
info() { printf '[INFO] %s\n' "$1"; }

materialize_path() {
  mp_rel="$1"
  mp_allow_wt_fallback="${2:-0}"
  MATERIALIZED_PATH=""
  if [ "$MODE" = "staged" ]; then
    if git cat-file -e ":$mp_rel" 2>/dev/null; then
      mp_dest="$TMP_DIR/index/$mp_rel"
      mkdir -p "$(dirname -- "$mp_dest")"
      git show ":$mp_rel" > "$mp_dest"
      MATERIALIZED_PATH="$mp_dest"
      return 0
    fi
    if [ "$mp_allow_wt_fallback" = "1" ] && [ -f "$ROOT/$mp_rel" ]; then
      MATERIALIZED_PATH="$ROOT/$mp_rel"
      return 0
    fi
    return 1
  fi
  if [ -f "$ROOT/$mp_rel" ]; then
    MATERIALIZED_PATH="$ROOT/$mp_rel"
    return 0
  fi
  return 1
}

check_shell_scripts() {
  sh_ok=1
  has_shellcheck=0
  if command -v shellcheck >/dev/null 2>&1; then has_shellcheck=1; fi
  for rel in codex-publish scripts/check.sh .githooks/pre-commit; do
    if ! materialize_path "$rel" 1; then
      fail "Shell script missing: $rel"; sh_ok=0; continue
    fi
    if ! sh -n "$MATERIALIZED_PATH"; then
      fail "Shell syntax failed (sh -n): $rel"; sh_ok=0
    fi
    if [ "$has_shellcheck" -eq 1 ]; then
      if ! shellcheck "$MATERIALIZED_PATH"; then
        fail "shellcheck failed: $rel"; sh_ok=0
      fi
    fi
  done
  if [ "$sh_ok" -eq 1 ]; then pass "Shell scripts passed"; fi
}

is_forbidden_path() {
  case "$1" in
    .blood-account-scope|blood/codex_usage|blood/codex_usage.*|*.o|.blood|.blood/*|*/.blood|*/.blood/*|\
    history.csv|daily_history.csv|cap_history.csv|plan_history.csv|plan_breakdown.csv|\
    account_daily.csv|account_history.json|allowance_estimates.csv|billing_history.csv|\
    change_journal.csv|model_reference_journal.csv|performance_journal.csv|\
    quota_ratios.csv|quota_windows.csv|FINDINGS.md|report.html|archive|archive/*)
      return 0 ;;
    *) return 1 ;;
  esac
}

check_forbidden_files() {
  forb_ok=1
  list_file="$TMP_DIR/git_paths.txt"
  if [ "$MODE" = "staged" ]; then
    { git diff --cached --name-only --diff-filter=ACMR; git ls-files --cached; } | sort -u > "$list_file"
  else
    git ls-files --cached | sort -u > "$list_file"
  fi
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    if is_forbidden_path "$rel"; then
      fail "Forbidden binary or private file tracked/staged: $rel"
      forb_ok=0
    fi
  done < "$list_file"
  if [ "$forb_ok" -eq 1 ]; then pass "No forbidden binaries or private files tracked/staged"; fi
}

check_privacy_terms() {
  priv_ok=1
  terms_file="$TMP_DIR/blocked_terms.txt"
  cat <<'EOF' > "$terms_file"
paid_inr
paid-inr
paid inr
inr/usd
inr per usd
usd_per_inr
usd-per-inr
usd/inr
usd per inr
total_paid
total paid
paid_usd
paid-usd
rupee
₹
name="private-report"
Manual bill period
Bearer 
sk-proj-
sk-ant-
ghp_
gho_
github_pat_
thread_id
turn_id
conversation_id
session_id
@gmail.
@outlook.
private-note
private_user_text
private_tool_arguments
EOF
  exact_terms_file="$TMP_DIR/blocked_exact_terms.txt"
  cat <<'EOF' > "$exact_terms_file"
AIza
AKIA
EOF
  for rel in index.html examples/history.csv examples/daily_history.csv examples/plan_history.csv examples/FINDINGS.md; do
    if ! materialize_path "$rel" 0; then
      fail "Public file missing for privacy scan: $rel"; priv_ok=0; continue
    fi
    if grep -i -F -n -f "$terms_file" "$MATERIALIZED_PATH" >/dev/null 2>&1 \
      || grep -F -n -f "$exact_terms_file" "$MATERIALIZED_PATH" >/dev/null 2>&1 \
      || grep -i -E -n '(^|[^[:alnum:]_])rs\.' "$MATERIALIZED_PATH" >/dev/null 2>&1; then
      fail "Blocked private term found in public file: $rel"
      priv_ok=0
    fi
  done
  for rel in index.html examples/FINDINGS.md; do
    if materialize_path "$rel" 0; then
      for phrase in 'Five-hour used' 'Weekly used' 'Quota left' 'Cache saved' 'vs 0%' 'Compactions' 'Before cache'; do
        if grep -iqF "$phrase" "$MATERIALIZED_PATH"; then
          fail "Banned public phrase '$phrase' found in $rel"
          priv_ok=0
        fi
      done
    fi
  done
  if [ "$priv_ok" -eq 1 ]; then pass "Public files free of blocked private/payment terms"; fi
}

# Check exported CSV headers against Blood's allowlist AND validate quote-aware
# row structure (no empty/whitespace rows, unclosed quotes, or column-count drift).
check_public_headers() {
  if ! materialize_path blood/privacy/allowlist.blood 0; then
    fail "Missing public CSV allowlists"
    return
  fi
  allow_file="$MATERIALIZED_PATH"
  csv_ok=1
  for kind in history daily plan; do
    case "$kind" in
      history) rel=examples/history.csv ;;
      daily) rel=examples/daily_history.csv ;;
      plan) rel=examples/plan_history.csv ;;
    esac
    if ! materialize_path "$rel" 0; then fail "Missing $rel"; csv_ok=0; continue; fi
    if [ ! -s "$MATERIALIZED_PATH" ]; then fail "CSV file is empty: $rel"; csv_ok=0; continue; fi
    if ! awk -v kind="$kind" -v fname="$rel" '
      function count_csv_cols(line,   i, n, c, next_c, in_quote, cols) {
        in_quote = 0
        cols = 1
        n = length(line)
        for (i = 1; i <= n; i++) {
          c = substr(line, i, 1)
          if (in_quote) {
            if (c == "\"") {
              next_c = substr(line, i + 1, 1)
              if (next_c == "\"") {
                i++
              } else {
                in_quote = 0
              }
            }
          } else {
            if (c == "\"") {
              in_quote = 1
            } else if (c == ",") {
              cols++
            }
          }
        }
        if (in_quote) return -1
        return cols
      }
      NR==FNR {
        if ($2 == kind "_allowlist()") active=1
        if ($1 == "}") active=0
        if (active && $1 ~ /^cols[.]push/) { split($1, part, /"/); allowed[part[2]]=1 }
        next
      }
      {
        line = $0
        sub(/\r$/, "", line)
        if (line ~ /^[ \t]*$/) {
          printf "%s:%d: whitespace-only row\n", fname, FNR > "/dev/stderr"
          bad = 1
          next
        }
      }
      FNR==1 {
        expected_cols = count_csv_cols(line)
        if (expected_cols < 1) {
          printf "%s:1: unclosed quote in header\n", fname > "/dev/stderr"
          bad = 1
          next
        }
        n = split(line, header, ",")
        if (n != expected_cols) {
          printf "%s:1: unexpected quoted header\n", fname > "/dev/stderr"
          bad = 1
        }
        for (i = 1; i <= n; i++) {
          if (!(header[i] in allowed) || seen[header[i]]++) {
            printf "%s:1: disallowed or duplicate column %s\n", fname, header[i] > "/dev/stderr"
            bad = 1
          }
        }
        next
      }
      {
        cols = count_csv_cols(line)
        if (cols < 0) {
          printf "%s:%d: unclosed quote in CSV row\n", fname, FNR > "/dev/stderr"
          bad = 1
        } else if (cols != expected_cols) {
          printf "%s:%d: expected %d columns, got %d\n", fname, FNR, expected_cols, cols > "/dev/stderr"
          bad = 1
        }
      }
      END {
        if (FNR < 2) {
          printf "%s: expected header plus at least one data row\n", fname > "/dev/stderr"
          bad = 1
        }
        if (bad) exit 1
      }
    ' "$allow_file" "$MATERIALIZED_PATH"; then
      fail "Public CSV schema or row validation failed: $rel"
      csv_ok=0
    fi
  done
  if [ "$csv_ok" -eq 1 ]; then pass "Public CSV schemas and row integrity verified"; fi
}

check_html_dashboard() {
  if ! materialize_path "index.html" 0 || [ ! -s "$MATERIALIZED_PATH" ]; then
    fail "index.html missing or empty"
    return 0
  fi
  html_ok=1
  for bad in '<script' '<table' '<details' 'Quota left' 'Cache saved' 'vs 0%' 'Compactions' 'Before cache'; do
    if grep -iqF "$bad" "$MATERIALIZED_PATH"; then
      fail "index.html contains banned token: $bad"
      html_ok=0
    fi
  done
  if ! awk '
    {
      s = $0
      while (match(s, /--[A-Za-z0-9_-]+:/)) {
        defined[substr(s, RSTART, RLENGTH - 1)] = 1
        s = substr(s, RSTART + RLENGTH)
      }
      s = $0
      while (match(s, /var\(--[A-Za-z0-9_-]+/)) {
        used[substr(s, RSTART + 4, RLENGTH - 4)] = 1
        s = substr(s, RSTART + RLENGTH)
      }
    }
    END {
      bad = 0
      for (v in used) {
        if (!(v in defined)) {
          printf "index.html references undefined CSS variable: %s\n", v > "/dev/stderr"
          bad = 1
        }
      }
      if (bad) exit 1
    }
  ' "$MATERIALIZED_PATH"; then
    fail "index.html contains undefined CSS custom properties"
    html_ok=0
  fi
  if [ "$html_ok" -eq 1 ]; then pass "Zero-JS, table-free, quota-free HTML dashboard check passed"; fi
}

check_blood() {
  blood_bin=""
  if [ -n "${BLOOD_BIN:-}" ]; then
    if command -v "$BLOOD_BIN" >/dev/null 2>&1 || [ -x "$BLOOD_BIN" ]; then
      blood_bin="$BLOOD_BIN"
    else
      fail "BLOOD_BIN='$BLOOD_BIN' not found or not executable"
      return 0
    fi
  elif command -v blood-android-arm64 >/dev/null 2>&1; then
    blood_bin="blood-android-arm64"
  elif command -v blood >/dev/null 2>&1; then
    blood_bin="blood"
  else
    if [ "$REQUIRE_BLOOD" -eq 1 ]; then
      fail "Blood compiler not found on PATH (required)"
    else
      info "Blood compiler not found on PATH; skipping Blood checks"
    fi
    return 0
  fi
  blood_dir="$ROOT/blood"
  blood_db_flag=""
  if [ "$MODE" = "staged" ]; then
    staged_list="$TMP_DIR/blood_staged_paths.txt"
    git ls-files --cached -- blood fixtures > "$staged_list"
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      if ! materialize_path "$rel" 0; then
        fail "Failed to materialize staged path: $rel"
        return 0
      fi
    done < "$staged_list"
    blood_dir="$TMP_DIR/index/blood"
    blood_db_flag="$TMP_DIR/blood-staged.db"
  fi
  blood_ok=1
  info "Running Blood checks with $blood_bin in $blood_dir"
  if [ -n "$blood_db_flag" ]; then
    if ! (cd "$blood_dir" && "$blood_bin" --db "$blood_db_flag" lint); then fail "Blood lint failed"; blood_ok=0; fi
    dead_out=""
    if ! dead_out="$(cd "$blood_dir" && "$blood_bin" --db "$blood_db_flag" lint --dead --entry codex_usage.main 2>&1)"; then
      fail "Blood dead-code lint failed"
      blood_ok=0
    elif ! printf '%s\n' "$dead_out" | grep -q 'total: 0 dead'; then
      fail "Blood dead-code lint found dead definitions"
      printf '%s\n' "$dead_out" >&2
      blood_ok=0
    fi
    if ! (cd "$blood_dir" && "$blood_bin" --db "$blood_db_flag" check); then fail "Blood check failed"; blood_ok=0; fi
    if ! (cd "$blood_dir" && "$blood_bin" --db "$blood_db_flag" test --engine vm); then fail "Blood VM tests failed"; blood_ok=0; fi
  else
    if ! (cd "$blood_dir" && "$blood_bin" lint); then fail "Blood lint failed"; blood_ok=0; fi
    dead_out=""
    if ! dead_out="$(cd "$blood_dir" && "$blood_bin" lint --dead --entry codex_usage.main 2>&1)"; then
      fail "Blood dead-code lint failed"
      blood_ok=0
    elif ! printf '%s\n' "$dead_out" | grep -q 'total: 0 dead'; then
      fail "Blood dead-code lint found dead definitions"
      printf '%s\n' "$dead_out" >&2
      blood_ok=0
    fi
    if ! (cd "$blood_dir" && "$blood_bin" check); then fail "Blood check failed"; blood_ok=0; fi
    if ! (cd "$blood_dir" && "$blood_bin" test --engine vm); then fail "Blood VM tests failed"; blood_ok=0; fi
  fi
  if [ "$blood_ok" -eq 1 ]; then pass "Blood lint, dead-code, check, and VM tests passed"; fi
}

check_fixtures() {
  fix_ok=1
  for rel in fixtures/rollout-0.174.jsonl fixtures/rollout-0.179.jsonl; do
    if ! materialize_path "$rel" 0 || [ ! -s "$MATERIALIZED_PATH" ]; then
      fail "Synthetic rollout fixture missing or empty: $rel"
      fix_ok=0
      continue
    fi
    if ! grep -q '"session_meta"' "$MATERIALIZED_PATH" || ! grep -q '"token_count"' "$MATERIALIZED_PATH"; then
      fail "Synthetic rollout fixture missing required events: $rel"
      fix_ok=0
    fi
  done
  if [ "$fix_ok" -eq 1 ]; then pass "Synthetic rollout fixtures verified"; fi
}

info "Running Codex-usage checks (mode: $MODE)"
check_shell_scripts
check_forbidden_files
check_privacy_terms
check_public_headers
check_html_dashboard
check_fixtures
check_blood

if [ "$ERRORS" -gt 0 ]; then
  printf 'Checks failed with %d error(s).\n' "$ERRORS" >&2
  exit 1
fi
pass "All Codex-usage checks passed"
