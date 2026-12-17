#!/usr/bin/env python3
"""W3C SVG 1.1 spec catalog coverage gate.

* Every id in `spec_manifest.json` (sections, elements, properties, attributes) must be listed in
  the `specRefs` of at least one audited law (`build/laws-manifest.json`).
* Every `specRefs` entry used by a law must exist in the manifest (no typos / stale anchors).

Usage: python3 formal/tools/check_spec_coverage.py [--uncovered] [--unknown] [--json PATH]
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent


def manifest_ids() -> dict[str, str]:
    m = json.loads((FORMAL / "spec_manifest.json").read_text(encoding="utf-8"))
    ids: dict[str, str] = {}
    for s in m["sections"]:
        ids[s["id"]] = f"section:{s['page']}"
    for k in ("elements", "properties", "attributes"):
        for e in m[k]:
            ids[e["id"]] = k
    return ids


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--uncovered", action="store_true")
    ap.add_argument("--unknown", action="store_true")
    ap.add_argument("--json", default=None)
    ap.add_argument("--allow-uncovered", action="store_true", help="report only (do not fail on gaps)")
    args = ap.parse_args()
    ids = manifest_ids()
    laws = json.loads((FORMAL / "build" / "laws-manifest.json").read_text())["laws"]
    covered: dict[str, list[str]] = collections.defaultdict(list)
    unknown: dict[str, list[str]] = collections.defaultdict(list)
    stmt_path = FORMAL / "spec_statements.json"
    statements = ({st["id"]: st["section"] for st in json.loads(stmt_path.read_text())["statements"]}
                  if stmt_path.exists() else {})
    for law in laws:
        for r in law.get("specRefs", []):
            if r in ids:
                covered[r].append(law["theorem"])
            elif r in statements:
                # statement-level refs (`<section>#<n>`, see spec_statements.json) credit their section
                covered[statements[r]].append(law["theorem"])
            else:
                unknown[r].append(law["theorem"])
    groups: dict[str, list[int]] = collections.defaultdict(lambda: [0, 0])
    for i, g in ids.items():
        groups[g][1] += 1
        if i in covered:
            groups[g][0] += 1
    total = len(ids)
    cov = sum(1 for i in ids if i in covered)
    for g in sorted(groups):
        c, n = groups[g]
        print(f"{g:28} {c:4}/{n:<4} {100.0 * c / n:6.1f}%")
    print(f"{'TOTAL':28} {cov:4}/{total:<4} {100.0 * cov / total:6.1f}%")
    if args.uncovered:
        for i in ids:
            if i not in covered:
                print(f"UNCOVERED {i}")
    if args.unknown or unknown:
        for r, ts in sorted(unknown.items()):
            print(f"UNKNOWN specRef {r!r} used by {ts[0]}{' (+%d)' % (len(ts) - 1) if len(ts) > 1 else ''}")
    if args.json:
        pathlib.Path(args.json).write_text(json.dumps({"covered": cov, "total": total,
            "groups": {g: {"covered": c, "total": n} for g, (c, n) in groups.items()},
            "uncovered": [i for i in ids if i not in covered], "unknown": sorted(unknown)}, indent=1))
    ok = not unknown and (cov == total or args.allow_uncovered)
    print(f"[spec-coverage] {'PASS' if ok else 'FAIL'}: {cov}/{total} spec ids covered, {len(unknown)} unknown specRefs")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
