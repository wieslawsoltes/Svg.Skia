#!/usr/bin/env python3
"""W3C SVG 1.1 + resvg test-corpus feature coverage gate.

Maps every W3C SVG 1.1 test (`externals/W3C_SVG_11_TestSuite/.../svg/<chapter>-<feature>-NN-x.svg`)
to its spec chapter, and every resvg feature directory (`externals/resvg/crates/resvg/tests/tests/
<area>/<feature>/`) to element/property/attribute catalog ids (automatic name match, then
`corpus_overrides.json`). A corpus group is *covered* when all of its mapped spec ids are
discharged by audited laws. SVG 2 / CSS groups outside SVG 1.1 are listed separately.

Optionally ingests a TRX file of the corpus test run (`--trx`) to report pass/skip/fail per group.
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT = FORMAL.parent
W3C = ROOT / "externals/W3C_SVG_11_TestSuite/W3C_SVG_11_TestSuite/svg"
RESVG = ROOT / "externals/resvg/crates/resvg/tests/tests"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--trx", default=None)
    ap.add_argument("--json", default=str(FORMAL / "build" / "corpus-coverage.json"))
    ap.add_argument("--allow-uncovered", action="store_true")
    args = ap.parse_args()
    manifest = json.loads((FORMAL / "spec_manifest.json").read_text())
    overrides = json.loads((FORMAL / "corpus_overrides.json").read_text())
    pages = {s["page"] for s in manifest["sections"]}
    ids_by_page: dict[str, list[str]] = collections.defaultdict(list)
    for s in manifest["sections"]:
        ids_by_page[s["page"]].append(s["id"])
    names = {}
    all_ids = {s["id"] for s in manifest["sections"]}
    for k in ("elements", "properties", "attributes"):
        for e in manifest[k]:
            names.setdefault(e["name"], e["id"])
            all_ids.add(e["id"])
    laws = json.loads((FORMAL / "build" / "laws-manifest.json").read_text())["laws"]
    covered = collections.defaultdict(list)
    for law in laws:
        for r in law.get("specRefs", []):
            covered[r].append(law["theorem"])

    results = {}
    if args.trx and pathlib.Path(args.trx).exists():
        ns = {"t": "http://microsoft.com/schemas/VisualStudio/TeamTest/2010"}
        tree = ET.parse(args.trx)
        for r in tree.getroot().iterfind(".//t:UnitTestResult", ns):
            results[r.get("testName")] = r.get("outcome")

    groups = []
    errors = []
    # W3C tests → chapter pages.
    w3c = collections.defaultdict(list)
    for f in sorted(W3C.glob("*.svg")):
        prefix = f.stem.split("-")[0]
        page = overrides["w3cPrefixToPage"].get(prefix, prefix)
        if page not in pages:
            errors.append(f"W3C test {f.name}: no spec page for prefix {prefix!r}")
            continue
        w3c[page].append(f.stem)
    for page, tests in sorted(w3c.items()):
        ids = ids_by_page[page]
        cov = [i for i in ids if i in covered]
        groups.append({"corpus": "w3c", "group": page, "tests": len(tests), "specIds": len(ids),
                       "coveredIds": len(cov), "covered": len(cov) == len(ids)})
    # resvg feature directories → catalog ids.
    for d in sorted(p for p in RESVG.glob("*/*") if p.is_dir()):
        key = f"{d.parent.name}/{d.name}"
        tests = len(list(d.glob("*.svg")))
        if key in overrides["resvg"]:
            ids = overrides["resvg"][key]
        elif d.name in names:
            ids = [names[d.name]]
        elif key in overrides["beyond11"]:
            groups.append({"corpus": "resvg", "group": key, "tests": tests, "beyond11": overrides["beyond11"][key]})
            continue
        else:
            errors.append(f"resvg group {key}: no mapping (add to corpus_overrides.json)")
            continue
        for i in ids:
            if i not in all_ids:
                errors.append(f"resvg group {key}: unknown spec id {i}")
        cov = [i for i in ids if i in covered]
        groups.append({"corpus": "resvg", "group": key, "tests": tests, "specIds": len(ids),
                       "coveredIds": len(cov), "covered": len(cov) == len(ids), "ids": ids})

    in_scope = [g for g in groups if "beyond11" not in g]
    tests_total = sum(g["tests"] for g in in_scope)
    tests_cov = sum(g["tests"] for g in in_scope if g["covered"])
    for corpus in ("w3c", "resvg"):
        gs = [g for g in in_scope if g["corpus"] == corpus]
        t = sum(g["tests"] for g in gs)
        c = sum(g["tests"] for g in gs if g["covered"])
        print(f"[corpus] {corpus:5}: {sum(1 for g in gs if g['covered'])}/{len(gs)} groups, {c}/{t} tests in fully covered groups")
    beyond = [g for g in groups if "beyond11" in g]
    print(f"[corpus] beyond SVG 1.1: {len(beyond)} resvg groups, {sum(g['tests'] for g in beyond)} tests (tracked separately)")
    if results:
        outcome = collections.Counter(results.values())
        print(f"[corpus] test run: {dict(outcome)}")
    out = {"groups": groups, "testsInScope": tests_total, "testsInCoveredGroups": tests_cov,
           "testOutcomes": dict(collections.Counter(results.values())) if results else None, "errors": errors}
    pathlib.Path(args.json).parent.mkdir(parents=True, exist_ok=True)
    pathlib.Path(args.json).write_text(json.dumps(out, indent=1))
    for e in errors:
        print(f"[corpus] {e}")
    ok = not errors and (tests_cov == tests_total or args.allow_uncovered)
    print(f"[corpus] {'PASS' if ok else 'FAIL'}: {tests_cov}/{tests_total} in-scope corpus tests map to fully proved spec groups, {len(errors)} mapping errors")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
