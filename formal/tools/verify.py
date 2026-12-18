#!/usr/bin/env python3
"""SvgSkiaLean formal verification pipeline.

  python3 formal/tools/verify.py --all [--kernel-check] [--base-ref origin/master]

Steps: generated-file freshness (barrels/registry, enum/LUT/style-name proofs) → `lake build
--wfail` → kernel axiom audit (`Audit.lean`, writes build/laws-manifest.json) → optional
independent kernel replay (`leanchecker`) → conformance zero-drift → source contracts → 100%
codebase coverage → spec coverage → spec statements → corpus coverage → naming/organisation → change-proof gate.
"""
from __future__ import annotations

import argparse
import pathlib
import shutil
import subprocess
import sys
import time

FORMAL = pathlib.Path(__file__).resolve().parent.parent
ROOT = FORMAL.parent
TOOLS = FORMAL / "tools"
PY = sys.executable


def run(label: str, cmd: list[str], cwd: pathlib.Path = FORMAL) -> None:
    t = time.time()
    print(f"==> {label}: {' '.join(cmd)}", flush=True)
    r = subprocess.run(cmd, cwd=cwd)
    if r.returncode != 0:
        print(f"!! {label} FAILED ({time.time() - t:.1f}s)")
        sys.exit(r.returncode)
    print(f"<== {label} ok ({time.time() - t:.1f}s)")


def conformance() -> None:
    out = subprocess.run(["lake", "exe", "export_conformance"], cwd=FORMAL, capture_output=True, text=True, check=True).stdout
    committed = (FORMAL / "conformance_vectors.json").read_text()
    if out != committed:
        print("!! conformance_vectors.json drifted: run `lake exe export_conformance --write conformance_vectors.json`")
        sys.exit(1)
    print("<== conformance vectors: zero drift")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--build", action="store_true")
    ap.add_argument("--audit", action="store_true")
    ap.add_argument("--kernel-check", action="store_true")
    ap.add_argument("--conformance", action="store_true")
    ap.add_argument("--gates", action="store_true", help="contracts, coverage, naming")
    ap.add_argument("--allow-spec-gaps", action="store_true", help="report spec/corpus gaps without failing")
    ap.add_argument("--base-ref", default=None)
    ap.add_argument("--head-ref", default="HEAD")
    ap.add_argument("--clean", action="store_true")
    a = ap.parse_args()
    if a.clean:
        shutil.rmtree(FORMAL / ".lake", ignore_errors=True)
        shutil.rmtree(FORMAL / "build", ignore_errors=True)
        return 0
    everything = a.all
    if everything or a.build:
        for gen in ("gen_index.py", "gen_enum_proofs.py", "gen_lut_proofs.py", "gen_style_names_proofs.py"):
            run(f"freshness {gen}", [PY, str(TOOLS / gen), "--check"])
        run("lake build", ["lake", "build", "--wfail"])
    if everything or a.audit:
        run("axiom audit", ["lake", "env", "lean", "--run", "Audit.lean", "write"])
    if a.kernel_check:
        run("kernel replay", ["lake", "env", "leanchecker", "--fresh", "SvgSkiaLean"])
    if everything or a.conformance:
        conformance()
    if everything or a.gates:
        gaps = ["--allow-uncovered"] if a.allow_spec_gaps else []
        run("contracts", [PY, str(TOOLS / "check_contracts.py")])
        run("codebase coverage", [PY, str(TOOLS / "check_codebase_coverage.py"), "--json", str(FORMAL / "build" / "codebase-coverage.json")])
        run("spec coverage", [PY, str(TOOLS / "check_spec_coverage.py"), "--json", str(FORMAL / "build" / "spec-coverage.json"), *gaps])
        run("spec statements", [PY, str(TOOLS / "check_spec_statements.py"), "--json", str(FORMAL / "build" / "spec-statements.json")])
        run("method coverage", [PY, str(TOOLS / "check_method_coverage.py"), "--json", str(FORMAL / "build" / "method-coverage.json")])
        run("method depth", [PY, str(TOOLS / "check_method_depth.py"), "--json", str(FORMAL / "build" / "method-depth.json")])
        run("corpus coverage", [PY, str(TOOLS / "check_corpus_coverage.py"), *gaps])
        run("naming & organisation", [PY, str(TOOLS / "check_naming_and_organization.py")])
    if a.base_ref:
        run("change-proof gate", [PY, str(TOOLS / "check_change_proof_gate.py"), "--base-ref", a.base_ref, "--head-ref", a.head_ref])
    print("SvgSkiaLean verification: ALL REQUESTED STEPS PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
