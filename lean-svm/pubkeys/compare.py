"""Check offline ELF output from Emit161.lean in two separate directories."""

from hashlib import sha256
from pathlib import Path
import sys

PROGRAMS = (
    "LeanSVM.Verify.DslPubkeyQueryTest.initAdminEntry",
    "LeanSVM.Verify.DslPubkeyQueryTest.updateCfgEntry",
    "Examples.DslCertGate.certGateIxSysvar",
    "Examples.DslCertGate.dslCertGateEntrypoint",
)


def compare(left, right):
    results = []
    for program in PROGRAMS:
        name = program + ".so"
        a, b = left / name, right / name
        if a.samefile(b):
            raise ValueError(f"Expected independent output files for {program}")
        old, new = a.read_bytes(), b.read_bytes()
        if not old.startswith(b"\x7fELF") or len(old) < 64:
            raise ValueError(f"Missing ELF header for {program}")
        if old != new:
            offset = next((i for i, (x, y) in enumerate(zip(old, new)) if x != y),
                          min(len(old), len(new)))
            raise ValueError(f"{program} differs at byte {offset} ({len(old)} vs {len(new)} bytes)")
        results.append((name, len(old), sha256(old).hexdigest()))
    return results


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: python3 compare.py BASELINE_DIR CANDIDATE_DIR")
    try:
        rows = compare(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
    for row in rows:
        print(*row, sep="  ")
