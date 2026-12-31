"""Native account-switch regression; uses synthetic files and an offline RPC stub."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    binary = Path(sys.argv[1]).resolve(strict=True)
    root = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="codex-account-") as temp:
        work = Path(temp)
        repo, stage, home, commands = (work / name for name in ("repo", "stage", "home", "bin"))
        for directory in (repo, stage, home / "sessions", commands):
            directory.mkdir(parents=True)
        shutil.copyfile(root / "rates.json", repo / "rates.json")
        shutil.copyfile(root / "fixtures/rollout-0.174.jsonl", home / "sessions/rollout-fixture.jsonl")
        stub = commands / "codex"
        stub.write_text(f"#!{sys.executable}\n" + '''import json, os, sys
if sys.argv[1:] == ["--version"]:
    print("codex synthetic")
    sys.exit(0)
if os.environ.get("TEST_OFFLINE"):
    sys.exit(1)
for line in sys.stdin:
    request = json.loads(line)
    if "id" not in request:
        continue
    if request["method"] == "account/rateLimits/read":
        result = {"accountId": "synthetic-new-account", "rateLimits": {
            "planType": "plus",
            "primary": {"usedPercent": 10, "resetsAt": 2000000000, "windowDurationMins": 300},
            "secondary": {"usedPercent": 20, "resetsAt": 2000500000, "windowDurationMins": 10080}}}
        reply = {"id": request["id"], "result": result}
    elif request["method"] == "initialize":
        reply = {"id": request["id"], "result": {}}
    else:
        reply = {"id": request["id"], "error": {"code": -32000, "message": "Synthetic history outage"}}
    print(json.dumps(reply), flush=True)
''')
        stub.chmod(0o700)
        old_files = {
            "plan_history.csv": "window,plan,start,end,as_of,start_utc,end_utc,as_of_utc,status,used_pct,accounting_complete\nWeekly,plus,a,b,c,2026-01-01T00:00:00Z,2026-01-08T00:00:00Z,2026-01-09T00:00:00Z,Ended,42,True\n",
            "plan_breakdown.csv": "window,plan,start,end,as_of,start_utc,end_utc,as_of_utc,status,dimension,category,points\nWeekly,plus,a,b,c,2026-01-01T00:00:00Z,2026-01-08T00:00:00Z,2026-01-09T00:00:00Z,Ended,model,fixture-model,42\n",
            "account_daily.csv": "day_utc,tokens\n2026-01-01,9999\n",
            "quota_ratios.csv": "synthetic old ratios\n",
            "account_history.json": '{"scope":"synthetic-old-scope"}\n',
        }
        for name, content in old_files.items():
            (repo / name).write_text(content)
        marker = repo / ".blood-account-scope"
        marker.write_text("synthetic-old-scope\n")
        env = dict(os.environ, HOME=str(work), CODEX_HOME=str(home), PATH=str(commands),
                   CODEX_NOW="2026-02-01 06:00:00", CODEX_NOW_SEC="1769905800")
        env.pop("TEST_OFFLINE", None)

        def run(offline=False):
            run_env = dict(env)
            if offline:
                run_env["TEST_OFFLINE"] = "1"
            result = subprocess.run([binary, repo, stage], env=run_env, text=True,
                                    capture_output=True, timeout=30)
            assert result.returncode == 0, result.stderr
            assert (stage / "index.html").stat().st_size > 0

        run()
        expected_scope = hashlib.sha256(b"usage-v1:synthetic-new-account").hexdigest()[:20]
        assert marker.read_text().strip() == expected_scope, "Account switch was not persisted"
        archives = list((repo / "archive/accounts").iterdir())
        assert len(archives) == 1
        for name, content in old_files.items():
            assert (archives[0] / name).read_text() == content, f"Lost old {name}"
        cleared = {name: (repo / name).read_bytes()
                   for name in ("plan_history.csv", "plan_breakdown.csv", "account_daily.csv")}
        assert all(len(content.splitlines()) == 1 for content in cleared.values())
        for offline in (True, False):
            run(offline)
            assert marker.read_text().strip() == expected_scope
            assert {name: (repo / name).read_bytes() for name in cleared} == cleared
            assert len(list((repo / "archive/accounts").iterdir())) == 1
        print("Account switch: history outage archives old data, resets tables, and stays isolated offline")


if __name__ == "__main__":
    main()
