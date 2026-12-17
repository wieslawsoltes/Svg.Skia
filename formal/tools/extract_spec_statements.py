#!/usr/bin/env python3
"""Extract every normative statement of SVG 1.1 (Second Edition) into spec_statements.json.

A statement is a sentence of a paragraph, list item or definition that uses an RFC 2119 /
SVG conformance keyword (must, must not, shall, required, should, should not, is an error,
is in error). Each statement is attributed to the nearest preceding section anchor that is a
`spec_manifest.json` section id, and gets a stable id `<section>#<ordinal>` plus a text hash.

The W3C pages are not fetched by CI: run this locally against a cached copy of
https://www.w3.org/TR/SVG11/ (one `<page>.html` per chapter) and commit the JSON.

Usage: python3 formal/tools/extract_spec_statements.py --spec-dir <dir> [--check]
"""
from __future__ import annotations

import argparse
import hashlib
import html
import json
import pathlib
import re
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
OUT = FORMAL / "spec_statements.json"
INDEX_PAGES = {"eltindex", "attindex", "propidx", "index", "minimize", "changes", "refs", "svgdtd",
               "svgdom", "idl", "java", "escript", "mimereg", "feature", "access", "i18n", "sdom"}
KEYWORD = re.compile(r"\b(must not|must|shall|required|should not|should|is an error|is in error)\b", re.I)
SENTENCE = re.compile(r"(?<=[.!?])\s+(?=[A-Z'\"(])")


BLOCK_TAG = re.compile(r"</?(p|li|dd|dt|div|h[1-6]|td|th|tr|table|ul|ol|dl|br|blockquote)(?:\s[^>]*)?/?>", re.I)
MARK = "\x00"


def extract(spec_dir: pathlib.Path) -> list[dict]:
    manifest = json.loads((FORMAL / "spec_manifest.json").read_text())
    sections = {s["id"] for s in manifest["sections"]}
    out: list[dict] = []
    for path in sorted(spec_dir.glob("*.html")):
        page = path.stem
        if page in INDEX_PAGES:
            continue
        raw = path.read_text(encoding="utf-8", errors="replace")
        raw = re.sub(r"<(script|style|pre)[^>]*>.*?</\1>", "\n\n", raw, flags=re.S | re.I)

        def mark(m: re.Match) -> str:
            sid = f"{page}.{m.group(1)}"
            return f"{MARK}{sid}{MARK}" if sid in sections else ""

        # section markers survive tag stripping; block tags become paragraph breaks
        raw = re.sub(r"<[^>]*\b(?:id|name)=\"([^\"]+)\"[^>]*>", lambda m: mark(m) + " ", raw)
        raw = BLOCK_TAG.sub("\n\n", raw)
        raw = html.unescape(re.sub(r"<[^>]+>", " ", raw))
        section = f"{page}.Chapter"
        counters: dict[str, int] = {}
        seen: set[tuple[str, str]] = set()
        for paragraph in re.split(r"\n\s*\n", raw):
            parts = paragraph.split(MARK)
            # parts alternate text, section-id, text, ...
            for i, part in enumerate(parts):
                if i % 2 == 1:
                    section = part
                    continue
                text = " ".join(part.split())
                for sentence in SENTENCE.split(text):
                    kw = KEYWORD.search(sentence)
                    if not kw or (section, sentence) in seen:
                        continue
                    seen.add((section, sentence))
                    counters[section] = counters.get(section, 0) + 1
                    out.append({
                        "id": f"{section}#{counters[section]}",
                        "section": section,
                        "keyword": kw.group(1).lower(),
                        "text": sentence,
                        "sha": hashlib.sha256(sentence.encode()).hexdigest()[:12],
                    })
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--spec-dir", required=True, type=pathlib.Path)
    ap.add_argument("--check", action="store_true", help="fail if the committed JSON is stale")
    args = ap.parse_args()
    statements = extract(args.spec_dir)
    doc = {"spec": "SVG 1.1 (Second Edition)", "statements": statements}
    text = json.dumps(doc, indent=1, ensure_ascii=False) + "\n"
    if args.check:
        ok = OUT.exists() and OUT.read_text() == text
        print(f"[spec-statements] {'PASS' if ok else 'FAIL'}: {len(statements)} statements")
        return 0 if ok else 1
    OUT.write_text(text)
    print(f"[spec-statements] wrote {len(statements)} statements to {OUT.relative_to(FORMAL.parent)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
