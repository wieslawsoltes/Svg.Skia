#!/usr/bin/env python3
"""Method depth ratchet (#612).

A method with branches is *deep* when at least one quantified `.impl`/`.backend` law (a theorem
that holds for every input, not a worked example) is anchored to a line range overlapping it.
`formal/method_depth_baseline.json` records, per source file, how many such methods are deep; this
gate fails when a file drops below its baseline, so deepening proofs (worked examples lifted to
general theorems) cannot silently regress.

  python3 formal/tools/check_method_depth.py [--summary] [--update-baseline] [--file PATH] [--json OUT]

`--file` lists the methods of one source file that are covered only by worked examples or by
nothing quantified, most branches first: the next candidates for general theorems.
"""
from __future__ import annotations

import argparse
import collections
import json
import re
import sys
from pathlib import Path

FORMAL = Path(__file__).resolve().parents[1]


def load_laws():
    data = json.loads((FORMAL / "build" / "laws-manifest.json").read_text())
    return data["laws"] if isinstance(data, dict) and "laws" in data else data


def load_inventory():
    raw = json.loads((FORMAL / "method_inventory.json").read_text())
    return raw["files"] if isinstance(raw, dict) and "files" in raw else raw


def depth(laws, inventory):
    ranges = collections.defaultdict(list)
    for law in laws:
        if law.get("kind") not in ("impl", "backend"):
            continue
        m = re.match(r"L(\d+)-L(\d+)", law.get("sourceLines") or "")
        if m:
            ranges[law["sourceFile"]].append((int(m.group(1)), int(m.group(2)), bool(law.get("quantified"))))
    result = {}
    for path, info in inventory.items():
        deep, shallow = 0, []
        for method in info.get("methods", []):
            if method.get("decisions", 0) == 0:
                continue
            hits = [r for r in ranges[path] if r[0] <= method["end"] and r[1] >= method["start"]]
            if any(r[2] for r in hits):
                deep += 1
            else:
                shallow.append((method["name"], method["decisions"], method["start"], method["end"]))
        result[path] = {"deep": deep, "shallow": shallow}
    return result


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--update-baseline", action="store_true")
    ap.add_argument("--file", default=None)
    ap.add_argument("--json", default=None)
    args = ap.parse_args()

    result = depth(load_laws(), load_inventory())
    baseline_path = FORMAL / "method_depth_baseline.json"
    baseline = json.loads(baseline_path.read_text()) if baseline_path.exists() else {}

    if args.file:
        rows = sorted(result.get(args.file, {"shallow": []})["shallow"], key=lambda r: -r[1])
        for name, decisions, start, end in rows:
            print(f"{decisions:3}  L{start}-L{end}  {name}")
        return 0

    if args.update_baseline:
        baseline = {p: r["deep"] for p, r in sorted(result.items()) if r["deep"]}
        baseline_path.write_text(json.dumps(baseline, indent=1, sort_keys=True) + "\n")

    errors = [f"{p}: method depth regressed ({result.get(p, {'deep': 0})['deep']} < baseline {n})"
              for p, n in baseline.items() if result.get(p, {"deep": 0})["deep"] < n]
    deep = sum(r["deep"] for r in result.values())
    total = deep + sum(len(r["shallow"]) for r in result.values())

    if args.summary:
        worst = sorted(result.items(), key=lambda kv: -len(kv[1]["shallow"]))[:15]
        for path, r in worst:
            print(f"{len(r['shallow']):4} shallow  {r['deep']:4} deep  {path}")
    if args.json:
        Path(args.json).write_text(json.dumps({"deep": deep, "total": total,
            "files": {p: {"deep": r["deep"], "shallow": len(r["shallow"])} for p, r in result.items()}}, indent=1))
    for e in errors:
        print(f"[method-depth] {e}")
    status = "FAIL" if errors else "PASS"
    print(f"[method-depth] {status}: {deep}/{total} methods with branches have a quantified law ({100 * deep / max(total, 1):.1f}%), {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
