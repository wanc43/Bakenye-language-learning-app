from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SQL_FILE = ROOT / "supabase" / "tests" / "production_catalog_fingerprint.sql"
SNAPSHOT_FILE = ROOT / "supabase" / "tests" / "production_catalog_fingerprint.json"


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


database_url = os.environ.get("DATABASE_URL")
if not database_url:
    fail("DATABASE_URL is required")

psql = shutil.which("psql")
if not psql:
    fail("psql was not found on PATH")

completed = subprocess.run(
    [
        psql,
        "-X",
        "-A",
        "-t",
        "-v",
        "ON_ERROR_STOP=1",
        "-d",
        database_url,
        "-f",
        str(SQL_FILE),
    ],
    check=False,
    capture_output=True,
    text=True,
)
if completed.returncode != 0:
    fail(f"Catalog fingerprint query failed:\n{completed.stderr.strip()}")

try:
    actual = json.loads(completed.stdout.strip())
    expected_document = json.loads(SNAPSHOT_FILE.read_text(encoding="utf-8"))
    expected = expected_document["fingerprints"]
except (json.JSONDecodeError, KeyError, OSError) as exc:
    fail(f"Could not read or parse catalog fingerprint data: {exc}")

if actual != expected:
    keys = sorted(set(actual) | set(expected))
    differences = [
        f"{key}: expected={expected.get(key)!r}, actual={actual.get(key)!r}"
        for key in keys
        if actual.get(key) != expected.get(key)
    ]
    fail("Production catalog fingerprint mismatch:\n" + "\n".join(differences))

for name, details in actual.items():
    count = details.get("count", "present" if details.get("present") else "missing")
    print(f"PASS: {name} matches production baseline ({count})")

print("PASS: replayed catalog matches the captured production catalog fingerprint")
