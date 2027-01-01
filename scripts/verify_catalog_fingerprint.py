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


def collect_differences(expected: object, actual: object, path: str = "") -> list[str]:
    if isinstance(expected, dict) and isinstance(actual, dict):
        differences: list[str] = []
        for key in sorted(set(expected) | set(actual)):
            child = f"{path}.{key}" if path else str(key)
            if key not in expected:
                differences.append(f"{child}: unexpected object")
            elif key not in actual:
                differences.append(f"{child}: missing from replay")
            else:
                differences.extend(collect_differences(expected[key], actual[key], child))
        return differences
    if expected != actual:
        return [f"{path}: expected {expected!r}, actual {actual!r}"]
    return []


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

differences = collect_differences(expected, actual)
if differences:
    fail(
        "Production catalog fingerprint mismatch. Differences:\n"
        + "\n".join(differences[:80])
    )

for name, details in actual.items():
    count = details.get("count", "present" if details.get("present") else "missing")
    print(f"PASS: {name} matches production baseline ({count})")

print("PASS: replayed catalog matches the captured production catalog fingerprint")
