"""Check the Op 4 benchmark record and its optional upstream reference."""

import argparse
import csv
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PIN = "873ca015954ed132a17692d6b263c928d115024d"
IMPL = "Percolator/Core/Impl/AdminOpsDsl.lean"


def check_reference(repo):
    source = subprocess.check_output(
        ["git", "-C", str(repo), "show", f"{PIN}:{IMPL}"], text=True
    )
    start = source.index("def oracleCompute :")
    end = source.index("/-- Op 4 (", start)
    expected = source[start:end].replace("def oracleCompute :", "def before :", 1)
    proof = (ROOT / "OracleDelta.lean").read_text(encoding="utf-8")
    actual = proof[proof.index("def before :"):proof.index("theorem addZero")]
    if actual.strip() != expected.strip():
        raise ValueError("The old definition differs from the pinned oracleCompute")
    print(f"Reference matches {PIN[:7]}.")


def load_rows(path):
    with path.open(encoding="utf-8", newline="") as stream:
        table = csv.reader(stream)
        if next(table) != ["case", "success", "net", "cu_0", "cu_1"]:
            raise ValueError(f"Expected two ELF columns in {path}")
        rows = []
        for key, ok, delta, old, new in table:
            if ok not in ("true", "false") or key.rsplit("-", 1)[-1] != str(len(rows)):
                raise ValueError(f"Unexpected case: {key}")
            rows.append((key, ok == "true", int(delta), int(old), int(new)))
    return rows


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
    parser.add_argument("--repo", type=Path, help="percolator-lean checkout with the base commit")
    parser.add_argument("--compare", type=Path, help="new CSV emitted by the two-ELF example")
    args = parser.parse_args()
    rows = load_rows(ROOT / "measurements.csv")
    summarize(rows)
    if args.repo:
        check_reference(args.repo)
    if args.compare:
        new_rows = load_rows(args.compare)
        if new_rows != rows:
            for recorded, fresh in zip(rows, new_rows):
                if recorded != fresh:
                    raise ValueError(f"First mismatch: {recorded} vs {fresh}")
            raise ValueError("Different row counts")
        print("All measurement rows match.")


if __name__ == "__main__":
    main()
