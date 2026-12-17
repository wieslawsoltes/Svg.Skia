#!/usr/bin/env python3
"""Source-contract drift gate: every contract regex must match its C# file (after stripping
line comments), the first capture group must equal `expected` when given, and the linked law
must exist in build/laws-manifest.json."""
from __future__ import annotations
import json, pathlib, re, sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT = FORMAL.parent
ID = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$")


def strip_comments(text: str) -> str:
    return re.sub(r"(?m)^\s*//.*$", "", text)


def main() -> int:
    contracts = json.loads((FORMAL / "contracts.json").read_text())["contracts"]
    laws = {l["theorem"] for l in json.loads((FORMAL / "build" / "laws-manifest.json").read_text())["laws"]}
    errors = []
    seen = set()
    for c in contracts:
        cid = c["id"]
        if not ID.match(cid):
            errors.append(f"{cid}: id must be dotted lowercase snake_case")
        if cid in seen:
            errors.append(f"{cid}: duplicate id")
        seen.add(cid)
        path = ROOT / c["file"]
        if not path.exists():
            errors.append(f"{cid}: missing file {c['file']}")
            continue
        m = re.search(c["pattern"], strip_comments(path.read_text(encoding="utf-8-sig")), re.S)
        if not m:
            errors.append(f"{cid}: pattern not found in {c['file']}")
        elif "expected" in c and (m.group(1) if m.groups() else m.group(0)) != c["expected"]:
            errors.append(f"{cid}: expected {c['expected']!r}, found {m.group(1)!r}")
        if c["law"] not in laws:
            errors.append(f"{cid}: law {c['law']} not in laws-manifest")
    for e in errors:
        print(f"[contracts] {e}")
    print(f"[contracts] {'PASS' if not errors else 'FAIL'}: {len(contracts)} contracts, {len(errors)} errors")
    return 0 if not errors else 1


if __name__ == "__main__":
    sys.exit(main())
