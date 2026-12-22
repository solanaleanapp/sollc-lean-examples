# Percolator UpdateOracle comparison

This directory contains the Lean proof and the local measurements for our [Op 4 proposal](https://github.com/solanaleanapp/percolator-lean/commit/394035f1d09783a1ffe709305a1d143524524118) in response to [percolator-lean #328](https://github.com/aeyakovenko/percolator-lean/issues/328). The comparison uses [Percolator 873ca01](https://github.com/aeyakovenko/percolator-lean/commit/873ca015954ed132a17692d6b263c928d115024d), Lean 4.36.0 and [lean-svm 4b6b636](https://github.com/aeyakovenko/lean-svm/commit/4b6b636d2313ca4b5a8432bec319019706cd9f06).

[Replay on 8e4303c](REPLAY.md) repeats the comparison six commits later. It includes new program hashes, same-program controls and a reversed-order run. Both revisions produced identical measurement files.

## What changes

A mark-price move and funding payment can cancel exactly. In that case the old code computed zero gains and losses and then checked two additions or subtractions of zero. The proposed branch returns the existing long and short accumulators together. It still lets the mark, oracle slot and premium update. For a nonzero net step the direction is selected once for both results.

[OracleDelta.lean](OracleDelta.lean) proves that the old and new `oracleCompute` functions have the same `Scalar.eval` value for every decoded input and slot, including errors. The proof splits on a zero net step and checks both directions. It covers the pure calculation. The instruction decoder, account writes and compiled program are exercised separately by the execution tests.

## Measurements

[op4_compare.rs](op4_compare.rs) runs the two sBPF programs in separate local LiteSVM instances with the same signers, clock, market data and instruction for each test. It uses the 258-feature configuration from the pinned upstream runner. It compares the returned status or error and the entire market account and checks expected writes. The 25 focused cases include cancellation in both directions and the adjacent one-unit steps. A grid of 2 funding signs, 7 amounts, 13 price moves and 3 open-interest configurations adds 546 cases.

| Cases | Count | Baseline CU | Proposed CU | CU saved per call |
| --- | ---: | ---: | ---: | ---: |
| Zero net, accepted | 42 | 26,222 | 24,288 | 44–47 |
| Nonzero net, accepted | 521 | 378,846 | 361,007 | 23–48 |
| Rejected | 8 | 3,958 | 3,818 | 16–20 |
| Total | 571 | 409,026 | 389,113 | 16–48 |

The total fell by 4.87% over this fixed set of cases. Real traffic has a different mix. These are compute units measured by LiteSVM. The benchmark makes no estimate of network throughput or fees.

[measurements.csv](measurements.csv) lists the case name and index, success flag, signed net step, baseline CU and proposal CU. The eight expected rejections are included in the total. Their signed steps are descriptive inputs. Each rejected transaction must leave the market unchanged.

Both builds pass the four required `--certify` stages. The compiler reports the additional `read-bounds` check as `NOT CERTIFIED` on both revisions. The Lean theorem above makes no claim about compiled memory accesses.

### Reading just the funding sign

[Sign-byte control](sign-byte.csv) keeps the original calculation and changes only the read. At the baseline commit, replace `((← Query.arg 9) &&& 0xFF).toUInt8` with `← Query.argByteAt 9` in `Percolator/Core/Impl/AdminOpsDsl.lean`. Compile that variant to a separate file and pass it as the second program to the same Rust example.

All return codes and market accounts still matched. This variant increased the ELF size by 8 bytes. It cost one extra CU on every successful call and seven of the eight rejected calls. The remaining rejection cost four extra CU. We kept the original read in the proposal.

## Reproduce it

Use a disposable checkout with Git, Python 3, the pinned Lean toolchain and Rust. The scripts use Linux paths. Keep the two certified programs in separate files. From this directory, run the following in Bash.

```bash
set -euo pipefail
here="$PWD"
work="$(mktemp -d)"
git clone https://github.com/solanaleanapp/percolator-lean.git "$work/core"
cd "$work/core"
git fetch origin 394035f1d09783a1ffe709305a1d143524524118
for revision in 873ca015954ed132a17692d6b263c928d115024d 394035f1d09783a1ffe709305a1d143524524118; do
  git switch --detach "$revision"
  lake build Percolator.Core.Dispatch lean-svm:lean-svm
  LEAN_PATH=".lake/packages/lean-svm/.lake/build/lib/lean:.lake/build/lib/lean" \
    .lake/packages/lean-svm/.lake/build/bin/lean-svm build \
      Percolator.Core.Dispatch Percolator.Core.entrypoint \
      -o "$work/$revision.so" --certify
done

lake env lean -DwarningAsError=true "$here/OracleDelta.lean"
mkdir -p svm-runner/examples
cp "$here/op4_compare.rs" svm-runner/examples/
cargo run --locked --release --manifest-path svm-runner/Cargo.toml \
  --example op4_compare -- "$work/873ca015954ed132a17692d6b263c928d115024d.so" "$work/394035f1d09783a1ffe709305a1d143524524118.so" > "$work/fresh.csv"
python3 "$here/check.py" --repo . --compare "$work/fresh.csv"
```

The Lean output lists the axioms used by both theorems. The Python check compares the reference definition against the pinned Git source, reports the totals and compares all rows. To inspect the recorded totals alone, run `python3 check.py`. Running the benchmark uses fresh, local test keys and never sends transactions to a network.

| Certified Core | Bytes | SHA-256 |
| --- | ---: | --- |
| Baseline | 131,864 | `ed537428e1941780782db85deaff4cf431f3d3d82762f61eab4238d6bd40b2f2` |
| Proposal | 131,160 | `36e92075f0fcb619e9397b201c0516915b1c00537537fc2878588e52471714ad` |

[Source and license](NOTICE)
