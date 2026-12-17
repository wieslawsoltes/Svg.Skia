#!/usr/bin/env python3
"""Per-statement SVG 1.1 conformance gate.

`spec_statements.json` lists every normative sentence of SVG 1.1 (see
extract_spec_statements.py). `spec_statement_dispositions.json` records, for each statement
id, how Svg.Skia discharges it:

* `proved`       — `theorems` names >= 1 registered law (build/laws-manifest.json) whose
                   specRefs cite the statement id or its section.
* `out-of-scope` — `category` in OUT_OF_SCOPE and a `note` saying why the statement does not
                   constrain a static SVG renderer library (DOM API, viewer UI, ...).
* `unsupported`  — the renderer does not implement it; `issue` names the GitHub issue.

The record also stores the statement `sha`, so an edited statement invalidates its
disposition. The gate fails on any missing, stale or malformed disposition.

Usage: python3 formal/tools/check_spec_statements.py [--summary] [--json PATH]
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
OUT_OF_SCOPE = {
    "dom-api": "SVG DOM interfaces and their method/attribute semantics",
    "scripting": "script execution and event-listener semantics",
    "viewer-ui": "interactive viewer behaviour (zoom/pan, link traversal, cursors, selection UI, alerts)",
    "network": "transport and MIME/HTTP handling performed by the host",
    "authoring": "requirements on document authors or generators, not on renderers",
    "dtd-schema": "DTD, namespace extension and validation machinery",
    "editorial": "statements about the specification itself",
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--json", default=None)
    args = ap.parse_args()
    statements = json.loads((FORMAL / "spec_statements.json").read_text())["statements"]
    disp_path = FORMAL / "spec_statement_dispositions.json"
    dispositions = json.loads(disp_path.read_text())["dispositions"] if disp_path.exists() else {}
    laws = json.loads((FORMAL / "build" / "laws-manifest.json").read_text())["laws"]
    refs = {law["theorem"]: set(law.get("specRefs", [])) for law in laws}
    errors: list[str] = []
    counts: collections.Counter = collections.Counter()
    per_page: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
    known = {st["id"] for st in statements}
    for extra in sorted(set(dispositions) - known):
        errors.append(f"{extra}: disposition for unknown statement")
    for st in statements:
        sid, page = st["id"], st["section"].split(".")[0]
        d = dispositions.get(sid)
        if d is None:
            errors.append(f"{sid}: no disposition")
            counts["missing"] += 1
            per_page[page]["missing"] += 1
            continue
        if d.get("sha") != st["sha"]:
            errors.append(f"{sid}: stale disposition (statement text changed)")
        kind = d.get("disposition")
        counts[kind] += 1
        per_page[page][kind] += 1
        if kind == "proved":
            thms = d.get("theorems") or []
            if not thms:
                errors.append(f"{sid}: proved without theorems")
            for t in thms:
                if t not in refs:
                    errors.append(f"{sid}: unknown or unregistered theorem {t}")
            if thms and not any(sid in refs.get(t, ()) or st["section"] in refs.get(t, ()) for t in thms):
                errors.append(f"{sid}: none of its theorems cite {sid} or {st['section']}")
        elif kind == "out-of-scope":
            if d.get("category") not in OUT_OF_SCOPE:
                errors.append(f"{sid}: out-of-scope needs category in {sorted(OUT_OF_SCOPE)}")
            if not d.get("note"):
                errors.append(f"{sid}: out-of-scope needs a note")
        elif kind == "unsupported":
            if not str(d.get("issue", "")).isdigit():
                errors.append(f"{sid}: unsupported needs a GitHub issue number")
        else:
            errors.append(f"{sid}: unknown disposition {kind!r}")
    if args.summary or errors:
        print(f"{'page':12} {'proved':>7} {'scope':>6} {'unsup':>6} {'miss':>5}")
        for page in sorted(per_page):
            c = per_page[page]
            print(f"{page:12} {c['proved']:7} {c['out-of-scope']:6} {c['unsupported']:6} {c['missing']:5}")
    for e in errors[:200]:
        print(f"[spec-statements] {e}")
    if args.json:
        pathlib.Path(args.json).write_text(json.dumps({"total": len(statements), **counts}, indent=1))
    ok = not errors
    print(f"[spec-statements] {'PASS' if ok else 'FAIL'}: {len(statements)} normative statements — "
          f"{counts['proved']} proved, {counts['out-of-scope']} out of scope, "
          f"{counts['unsupported']} unsupported (tracked), {counts['missing']} missing, {len(errors)} errors")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
