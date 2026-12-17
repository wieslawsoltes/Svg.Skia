#!/usr/bin/env python3
"""Naming & organisation gate for SvgSkiaLean (mirrors FerroLean/ProGpuLean conventions).

Checks every `.lean` file under `SvgSkiaLean/`:
  * PascalCase path segments (letters/digits, leading capital; `SK` prefixes allowed);
  * no ad-hoc tags (`Phase*`, `Wave*`, `*Fixes`, `*Deep`, `Batch*`, `Tmp`, `Misc`);
  * line budget: proof modules <= 300 lines (generated table/catalog modules <= 600);
  * exactly one `namespace` equal to the module path (barrels excepted);
  * theorem/lemma names are lowercase snake_case;
  * every non-barrel module under Spec/Backend/Src/Performance/Interconnected defines `laws`;
  * `Src/` modules anchor at least one law to a file of their own unit (organisation-as-files);
    cross-unit anchors are allowed only alongside an own-unit anchor (e.g. a shim enum module
    also proving its `SkiaModel` conversion).
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT_DIR = FORMAL / "SvgSkiaLean"
SEGMENT = re.compile(r"^[A-Z][A-Za-z0-9]*$")
BANNED = re.compile(r"(Phase\d+|Wave\d+|^P\d+$|Fixes$|Deep$|^Batch|^Tmp|^Misc)")
THEOREM = re.compile(r"^\s*(?:private\s+|protected\s+)?(?:theorem|lemma)\s+([^\s:({]+)", re.M)
NAMESPACE = re.compile(r"^namespace\s+(\S+)", re.M)
LAWS = re.compile(r"^def laws\s*:\s*List LawEntry", re.M)
SOURCE = re.compile(r'"(src/[^"]+)"')
SNAKE = re.compile(r"^[a-z][a-z0-9_]*$")
MAX_PROOF_LINES = 300
MAX_GENERATED_LINES = 600
LAW_CATEGORIES = {"Spec", "Backend", "Src", "Performance", "Interconnected"}


def is_barrel(p: pathlib.Path) -> bool:
    return p.with_suffix("").is_dir() or p.relative_to(FORMAL).parts == ("SvgSkiaLean.lean",)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()
    manifest = json.loads((FORMAL / "codebase_manifest.json").read_text())
    unit_by_lean = {u["lean"]: u["path"] for u in manifest["units"]}
    errors: list[str] = []
    files = sorted(ROOT_DIR.rglob("*.lean"))
    for p in files:
        rel = p.relative_to(FORMAL)
        text = p.read_text(encoding="utf-8")
        generated = text.startswith("-- AUTO-GENERATED")
        for seg in rel.with_suffix("").parts:
            if not SEGMENT.match(seg):
                errors.append(f"{rel}: path segment {seg!r} is not PascalCase")
            if BANNED.search(seg):
                errors.append(f"{rel}: banned tag in segment {seg!r}")
        lines = text.count("\n") + 1
        limit = MAX_GENERATED_LINES if generated else MAX_PROOF_LINES
        if lines > limit:
            errors.append(f"{rel}: {lines} lines exceeds budget {limit}")
        if is_barrel(p) or rel.parts[1] == "Registry" or p.name == "Registry.lean":
            continue
        expected = ".".join(rel.with_suffix("").parts)
        nss = NAMESPACE.findall(text)
        if nss != [expected]:
            errors.append(f"{rel}: namespace {nss} != [{expected}]")
        for name in THEOREM.findall(text):
            if not SNAKE.match(name):
                errors.append(f"{rel}: theorem name {name!r} is not snake_case")
        category = rel.parts[1]
        if category in LAW_CATEGORIES and not LAWS.search(text):
            errors.append(f"{rel}: missing `def laws : List LawEntry`")
        if category == "Src":
            unit_lean = "/".join(rel.parts[:3])
            unit_path = unit_by_lean.get(unit_lean)
            if unit_path is None:
                errors.append(f"{rel}: unit directory {unit_lean} not in codebase_manifest.json")
            else:
                srcs = set(SOURCE.findall(text))
                if srcs and not any(src.startswith(unit_path + "/") for src in srcs):
                    errors.append(f"{rel}: no law anchored inside its own unit {unit_path}")
    for e in errors:
        print(f"[naming] {e}")
    print(f"[naming] {'PASS' if not errors else 'FAIL'}: {len(files)} files checked, {len(errors)} violations")
    return 0 if not errors else 1


if __name__ == "__main__":
    sys.exit(main())
