#!/usr/bin/env python3
"""Per-statement SVG 1.1 conformance gate, on two axes.

`spec_statements.json` lists every normative sentence of SVG 1.1 (see
extract_spec_statements.py).

Spec axis (all statements, no exceptions): every statement must be formalized by >= 1
registered `.spec` law (build/laws-manifest.json) whose specRefs cite the statement's exact id,
and at least one of those citing laws must be *quantified* (manifest field `quantified`, set by
Audit.lean: the theorem is a pi type with an explicit/implicit binder over data, i.e. a general
theorem rather than a closed proposition about literals). A statement cited only by closed
examples is an error.

Implementation axis: `spec_statement_dispositions.json` records, for each statement id, how the
Svg.Skia core and rendering libraries discharge it:

* `implemented`  — `theorems` names >= 1 registered `.impl`/`.backend` law, anchored to a
                   shipped source file, whose specRefs cite the statement's exact id.
* `out-of-scope` — `category` in OUT_OF_SCOPE and a `note` saying why the statement does not
                   constrain the core/rendering libraries (DOM API, viewer UI, ...).
* `chrome-aligned` — the libraries deliberately follow Chrome where Chrome departs from the
                   SVG 1.1 sentence (AGENTS.md: prefer Chrome alignment). Needs `issue`, a
                   `chrome` field recording the behaviour verified in Chrome over HTTP, and
                   `theorems` naming >= 1 registered `.impl`/`.backend` law citing the exact id
                   that proves what Svg.Skia does. Reported separately; never counted as met.
* `unsupported`  — the libraries do not meet it; `issue` names the GitHub issue tracking it.
                   An optional `basis` ("svg2", "css", "browser") marks a deliberate deviation.

The record also stores the statement `sha`, so an edited statement invalidates its
disposition. The gate fails on any missing, stale or malformed disposition, and on any
statement without an exact-id spec law.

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
    kinds = {law["theorem"]: law.get("kind") for law in laws}
    spec_cited: set[str] = set()
    spec_quantified: set[str] = set()
    for law in laws:
        if law.get("kind") == "spec":
            spec_cited.update(law.get("specRefs", []))
            if law.get("quantified") is True:
                spec_quantified.update(law.get("specRefs", []))
    errors: list[str] = []
    counts: collections.Counter = collections.Counter()
    per_page: dict[str, collections.Counter] = collections.defaultdict(collections.Counter)
    known = {st["id"] for st in statements}
    for extra in sorted(set(dispositions) - known):
        errors.append(f"{extra}: disposition for unknown statement")
    spec_missing = 0
    spec_closed_only = 0
    for st in statements:
        sid, page = st["id"], st["section"].split(".")[0]
        if sid not in spec_cited:
            errors.append(f"{sid}: no .spec law cites this statement id (spec axis)")
            spec_missing += 1
            per_page[page]["nospec"] += 1
        elif sid not in spec_quantified:
            errors.append(f"{sid}: only closed (unquantified) .spec laws cite this statement id (spec axis)")
            spec_closed_only += 1
            per_page[page]["closed"] += 1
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
        if kind in ("implemented", "chrome-aligned"):
            if kind == "chrome-aligned":
                if not str(d.get("issue", "")).isdigit() or int(d["issue"]) <= 0:
                    errors.append(f"{sid}: chrome-aligned needs a GitHub issue number")
                if len(str(d.get("chrome", "")).strip()) < 20:
                    errors.append(f"{sid}: chrome-aligned needs the verified Chrome behaviour in 'chrome'")
            thms = d.get("theorems") or []
            if not thms:
                errors.append(f"{sid}: {kind} without theorems")
            for t in thms:
                if t not in refs:
                    errors.append(f"{sid}: unknown or unregistered theorem {t}")
                elif kinds.get(t) not in ("impl", "backend"):
                    errors.append(f"{sid}: {t} is a {kinds.get(t)} law, not an implementation law")
                elif sid not in refs[t]:
                    errors.append(f"{sid}: {t} does not cite {sid}")
        elif kind == "out-of-scope":
            if d.get("category") not in OUT_OF_SCOPE:
                errors.append(f"{sid}: out-of-scope needs category in {sorted(OUT_OF_SCOPE)}")
            if not d.get("note"):
                errors.append(f"{sid}: out-of-scope needs a note")
        elif kind == "unsupported":
            if not str(d.get("issue", "")).isdigit() or int(d["issue"]) <= 0:
                errors.append(f"{sid}: unsupported needs a GitHub issue number")
            if d.get("basis") not in (None, "svg2", "css", "browser"):
                errors.append(f"{sid}: unknown deviation basis {d.get('basis')!r}")
        else:
            errors.append(f"{sid}: unknown disposition {kind!r}")
    if args.summary or errors:
        print(f"{'page':12} {'impl':>6} {'chrome':>6} {'scope':>6} {'unsup':>6} {'miss':>5} {'nospec':>7} {'closed':>7}")
        for page in sorted(per_page):
            c = per_page[page]
            print(f"{page:12} {c['implemented']:6} {c['chrome-aligned']:6} {c['out-of-scope']:6} {c['unsupported']:6} {c['missing']:5} {c['nospec']:7} {c['closed']:7}")
    for e in errors[:1000]:
        print(f"[spec-statements] {e}")
    if args.json:
        pathlib.Path(args.json).write_text(json.dumps(
            {"total": len(statements), "specFormalized": len(statements) - spec_missing,
             "specQuantified": len(statements) - spec_missing - spec_closed_only, **counts}, indent=1))
    ok = not errors
    print(f"[spec-statements] {'PASS' if ok else 'FAIL'}: {len(statements)} normative statements — "
          f"spec axis {len(statements) - spec_missing}/{len(statements)} formalized "
          f"({len(statements) - spec_missing - spec_closed_only} with quantified theorems); implementation axis "
          f"{counts['implemented']} implemented (proved), {counts['chrome-aligned']} Chrome-aligned deviations (proved), "
          f"{counts['out-of-scope']} out of scope, "
          f"{counts['unsupported']} unsupported (tracked), {counts['missing']} missing; {len(errors)} errors")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
