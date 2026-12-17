#!/usr/bin/env python3
"""Shipped-code change-proof gate.

For every production `.cs` file of a unit in `codebase_manifest.json` changed between
`--base-ref` and `--head-ref`, the same diff must include at least one of:
  1. a changed `.lean` proof module that registers a law anchored to that file
     (`sourceFile` in build/laws-manifest.json),
  2. a changed `formal/contracts.json` contract whose `file` is that file, or
  3. a new/updated entry in `formal/proof_attestations.json` listing that file (pure refactors).
"""
from __future__ import annotations

import argparse
import fnmatch
import json
import pathlib
import subprocess
import sys

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT = FORMAL.parent


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, check=True, capture_output=True, text=True).stdout


def changed(base: str, head: str) -> list[str]:
    return [l for l in git("diff", "--name-only", f"{base}...{head}").splitlines() if l]


def json_at(ref: str, path: str) -> dict | None:
    try:
        return json.loads(git("show", f"{ref}:{path}"))
    except Exception:
        return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-ref", required=True)
    ap.add_argument("--head-ref", default="HEAD")
    args = ap.parse_args()
    manifest = json.loads((FORMAL / "codebase_manifest.json").read_text())
    excluded = manifest.get("excludedFiles", {})
    units = [u["path"] + "/" for u in manifest["units"]]
    files = changed(args.base_ref, args.head_ref)
    shipped = [f for f in files if f.endswith(".cs") and any(f.startswith(u) for u in units)
               and not any(fnmatch.fnmatch(f, p) for p in excluded) and "/obj/" not in f and "/bin/" not in f]
    if not shipped:
        print("[change-gate] PASS: no shipped production files changed")
        return 0
    laws = json.loads((FORMAL / "build" / "laws-manifest.json").read_text())["laws"]
    changed_lean = {f for f in files if f.endswith(".lean")}
    proved = {l["sourceFile"] for l in laws if l.get("leanFile") in changed_lean}
    head_c = json_at(args.head_ref, "formal/contracts.json") or {"contracts": []}
    base_c = json_at(args.base_ref, "formal/contracts.json") or {"contracts": []}
    base_set = {json.dumps(c, sort_keys=True) for c in base_c["contracts"]}
    contracted = {c["file"] for c in head_c["contracts"] if json.dumps(c, sort_keys=True) not in base_set}
    head_a = json_at(args.head_ref, "formal/proof_attestations.json") or {"attestations": []}
    base_a = json_at(args.base_ref, "formal/proof_attestations.json") or {"attestations": []}
    base_aset = {json.dumps(a, sort_keys=True) for a in base_a["attestations"]}
    attested = {f for a in head_a["attestations"] if json.dumps(a, sort_keys=True) not in base_aset for f in a.get("files", [])}
    missing = [f for f in shipped if f not in proved | contracted | attested]
    for f in missing:
        print(f"[change-gate] UNPROVED change: {f} (update a proof anchored to it, a contract, or add an attestation)")
    ok = not missing
    print(f"[change-gate] {'PASS' if ok else 'FAIL'}: {len(shipped)} shipped files changed, {len(missing)} without proof update")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
