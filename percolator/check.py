"""Check the Op 4 benchmark record and its optional upstream reference."""

import argparse
import csv
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEFAULT = "873ca01"
RUNS = json.loads((ROOT / "runs.json").read_text(encoding="utf-8"))
IMPL = "Percolator/Core/Impl/AdminOpsDsl.lean"


def check_reference(repo, revision):
    source = subprocess.check_output(
        ["git", "-C", str(repo), "show", f"{revision}:{IMPL}"], text=True, encoding="utf-8"
    )
    start = source.index("def oracleCompute :")
    end = source.index("/-- Op 4 (", start)
    expected = source[start:end].replace("def oracleCompute :", "def before :", 1)
    proof = (ROOT / "OracleDelta.lean").read_text(encoding="utf-8")
    actual = proof[proof.index("def before :"):proof.index("theorem addZero")]
    if actual.strip() != expected.strip():
        raise ValueError("The old definition differs from the pinned oracleCompute")
    print(f"Reference matches {revision[:7]}.")


def load_rows(path):
    with path.open(encoding="utf-8", newline="") as stream:
        table = csv.reader(stream)
        if next(table, None) != ["case", "success", "net", "cu_0", "cu_1"]:
            raise ValueError(f"Expected two ELF columns in {path}")
        rows = []
        for key, ok, delta, old, new in table:
            label, separator, index = key.rpartition("-")
            if not label or not separator or index != str(len(rows)) or ok not in ("true", "false"):
                raise ValueError(f"Unexpected case: {key}")
            if int(old) <= 0 or int(new) <= 0:
                raise ValueError(f"Expected positive compute units at {key}")
            rows.append((key, ok == "true", int(delta), int(old), int(new)))
    return rows


def compare_rows(recorded, fresh):
    if len(recorded) != len(fresh):
        raise ValueError(f"Expected {len(recorded)} rows, got {len(fresh)}")
    for old, new in zip(recorded, fresh):
        if old != new:
            raise ValueError(f"First mismatch: {old} vs {new}")


def check_control(rows, observed, order):
    expected = [(key, ok, net, a if order[0] == "A" else b, a if order[1] == "A" else b)
                for key, ok, net, a, b in rows]
    compare_rows(expected, observed)


def check_program(path, expected):
    data = path.read_bytes()
    if len(data) != expected["bytes"] or hashlib.sha256(data).hexdigest() != expected["sha256"]:
        raise ValueError(f"Program size or SHA-256 differs from the recorded build: {path}")


def recorded_rows(run):
    path = ROOT / run["measurements"]
    # Git on Windows may translate the LF endings of these text files.
    data = path.read_text(encoding="utf-8").encode("utf-8")
    if hashlib.sha256(data).hexdigest() != run["csv_sha256"]:
        raise ValueError("The recorded measurements have changed")
    return load_rows(path)


def summarize(rows):
    zero = [r for r in rows if r[1] and r[2] == 0]
    moving = [r for r in rows if r[1] and r[2] != 0]
    rejected = [r for r in rows if not r[1]]
    if (len(zero), len(moving), len(rejected)) != (42, 521, 8):
        raise ValueError("Case counts changed")
    for name, subset in [
        ("zero", zero), ("nonzero", moving), ("rejected", rejected), ("total", rows)
    ]:
        before = sum(r[3] for r in subset)
        after = sum(r[4] for r in subset)
        gains = [r[3] - r[4] for r in subset]
        print(
            f"{name:>8}  {len(subset):3} cases  {before:6} -> {after:6} CU  "
            f"{100 * (before - after) / before:.2f}% saved  "
            f"range {min(gains)}..{max(gains)} CU"
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pin", choices=sorted(RUNS), default=DEFAULT, help="recorded upstream revision")
    parser.add_argument("--repo", type=Path, help="upstream checkout containing the selected base commit")
    parser.add_argument("--compare", type=Path, help="new CSV emitted by the two-ELF example")
    parser.add_argument("--programs", nargs=2, metavar=("BASE", "PATCH"), type=Path,
                        help="check the byte lengths and SHA-256 hashes of both local programs")
    parser.add_argument("--controls", nargs=3, metavar=("AA", "BB", "BA"), type=Path,
                        help="compare two same-program controls and a reversed pair against the record")
    args = parser.parse_args()
    run = RUNS[args.pin]
    try:
        rows = recorded_rows(run)
        if args.repo:
            check_reference(args.repo, run["revision"])
        if args.programs:
            for path, key in zip(args.programs, ("baseline", "proposal")):
                check_program(path, run[key])
            print("Both program sizes and SHA-256 hashes match.")
        if args.compare:
            compare_rows(rows, load_rows(args.compare))
            print("All measurement rows match.")
        if args.controls:
            for order, path in zip(("AA", "BB", "BA"), args.controls):
                check_control(rows, load_rows(path), order)
            print("A/A, B/B and B/A match every recorded case and compute unit count.")
        print(f"Recorded run for {run['revision']}")
        summarize(rows)
    except (ValueError, OSError, csv.Error, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
