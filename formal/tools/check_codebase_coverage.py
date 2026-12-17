#!/usr/bin/env python3
"""100% per-file codebase coverage gate.

Every production `.cs` file of every unit in `codebase_manifest.json` must be the
`sourceFile` of at least one audited law in `build/laws-manifest.json` (written by
`lake env lean --run Audit.lean write`). Also checks that every law's `sourceFile`
exists on disk (zero stale proof pointers).

Usage: python3 formal/tools/check_codebase_coverage.py [--summary] [--uncovered]
"""
from __future__ import annotations

import argparse
import fnmatch
import json
import pathlib
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT = FORMAL.parent
SKIP = {"bin", "obj"}


def production_files(unit: str, excluded: dict) -> list[str]:
    base = ROOT / unit
    out = []
    for p in sorted(base.rglob("*.cs")):
        rel = p.relative_to(ROOT).as_posix()
        if SKIP & set(p.relative_to(base).parts):
            continue
        if any(fnmatch.fnmatch(rel, pat) for pat in excluded):
            continue
        out.append(rel)
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--uncovered", action="store_true")
    ap.add_argument("--json", default=None, help="write coverage JSON here")
    args = ap.parse_args()
    manifest = json.loads((FORMAL / "codebase_manifest.json").read_text())
    laws_path = FORMAL / "build" / "laws-manifest.json"
    if not laws_path.exists():
        print("[codebase-coverage] missing build/laws-manifest.json (run Audit.lean write)")
        return 2
    laws = json.loads(laws_path.read_text())["laws"]
    by_file: dict[str, int] = {}
    stale = []
    for law in laws:
        src = law["sourceFile"]
        if src.startswith("spec:"):
            continue
        by_file[src] = by_file.get(src, 0) + 1
        if not (ROOT / src).exists():
            stale.append((law["theorem"], src))
    total = covered = 0
    rows = []
    uncovered = []
    for unit in manifest["units"]:
        files = production_files(unit["path"], manifest.get("excludedFiles", {}))
        cov = [f for f in files if f in by_file]
        total += len(files)
        covered += len(cov)
        rows.append((unit["path"], len(cov), len(files), sum(by_file.get(f, 0) for f in files)))
        uncovered += [f for f in files if f not in by_file]
    if args.summary or not args.uncovered:
        print(f"{'unit':40} {'files':>12} {'laws':>6}")
        for path, c, n, l in rows:
            pct = 100.0 * c / n if n else 100.0
            print(f"{path:40} {c:5}/{n:<5} {pct:5.1f}% {l:6}")
        print(f"{'TOTAL':40} {covered:5}/{total:<5} {100.0 * covered / max(total, 1):5.1f}%")
    if args.uncovered:
        for f in uncovered:
            print(f"UNCOVERED {f}")
    if args.json:
        pathlib.Path(args.json).write_text(json.dumps({"covered": covered, "total": total,
            "units": [{"path": p, "covered": c, "total": n, "laws": l} for p, c, n, l in rows],
            "uncovered": uncovered}, indent=1))
    for thm, src in stale:
        print(f"[codebase-coverage] STALE pointer: {thm} -> {src}")
    ok = not stale and covered == total
    print(f"[codebase-coverage] {'PASS' if ok else 'FAIL'}: {covered}/{total} production files covered, {len(stale)} stale pointers")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
