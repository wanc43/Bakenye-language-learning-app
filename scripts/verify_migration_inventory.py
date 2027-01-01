from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
RECONCILIATION = ROOT / "docs" / "supabase-migration-reconciliation.md"
EXPECTED_COUNT = 101
FILENAME = re.compile(r"^(\d{14})_.+\.sql$")
INVENTORY_ROW = re.compile(r"^\|\s*(\d{14})\s*\|\s*`([^\`]+)`\s*\|", re.MULTILINE)


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


files = sorted(MIGRATIONS.glob("*.sql"))
parsed: dict[str, Path] = {}
for path in files:
    match = FILENAME.fullmatch(path.name)
    if not match:
        fail(f"Unexpected migration filename: {path.name}")
    version = match.group(1)
    if version in parsed:
        fail(f"Duplicate migration version {version}: {parsed[version].name}, {path.name}")
    parsed[version] = path

if len(files) != EXPECTED_COUNT:
    fail(f"Expected {EXPECTED_COUNT} SQL migration files, found {len(files)}")

doc = RECONCILIATION.read_text(encoding="utf-8")
if "## Recovery inventory" not in doc:
    fail("Recovery inventory section is missing")
inventory_section = doc.split("## Recovery inventory", 1)[1]
manifest = INVENTORY_ROW.findall(inventory_section)
manifest_versions = [version for version, _ in manifest]
if len(manifest) != EXPECTED_COUNT:
    fail(f"Expected {EXPECTED_COUNT} inventory rows, found {len(manifest)}")
if len(set(manifest_versions)) != len(manifest_versions):
    fail("The reconciliation inventory contains duplicate production versions")

file_versions = set(parsed)
production_versions = set(manifest_versions)
missing = sorted(production_versions - file_versions)
unexpected = sorted(file_versions - production_versions)
if missing or unexpected:
    fail(f"Migration inventory mismatch. Missing files: {missing}; unexpected files: {unexpected}")

print(f"PASS: {len(files)} migration files")
print(f"PASS: {len(parsed)} unique 14-digit versions")
print("PASS: file versions match all 101 production inventory versions")
print("PASS: no duplicate, missing, or unexpected migration versions")
