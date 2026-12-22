# Replaying the oracle comparison on a second revision

The [original proposal](https://github.com/solanaleanapp/percolator-lean/commit/394035f1d09783a1ffe709305a1d143524524118) targets `873ca01`. This run uses [upstream 8e4303c](https://github.com/aeyakovenko/percolator-lean/commit/8e4303c5eca2b0fbf13f2b8327c49e536a0aebc6), six commits later. The pinned [lean-svm dependency](https://github.com/aeyakovenko/lean-svm/commit/4b6b636d2313ca4b5a8432bec319019706cd9f06), oracle implementation and Rust dependency lock match the original. Other Core code changed. Each pair therefore needs its own program identifiers.

## What changed on this revision

The baseline Core program grew from 131,864 to 133,304 bytes between revisions. Applying the same oracle change to the new base removed 704 bytes and 88 sBPF instructions. Both builds passed the compiler's translation, lowering, optimization and refinement checks. Neither received the additional read-bounds certificate. See the [build and execution log excerpts](build-8e4303c.txt).

On Apple Silicon, we ran the new pair twice with fresh test identities. Both runs produced the same 571 CSV rows as the [first experiment](measurements.csv), byte for byte. For each case, the program return values and the entire market account agreed. The proposal saved 16 to 48 compute units per case, 19,913 CU in total across this workload. The filtered Rust test for cancellation and adjacent price changes passed once against each program.

We also ran each program against itself, then swapped their order. In the following table A is the baseline, B is the proposal and each row covers the same 571 inputs. The difference is the first column of compute units minus the second.

| Pair | First CU | Second CU | Difference per case |
| --- | ---: | ---: | ---: |
| A / B | 409,026 | 389,113 | 16 to 48 |
| A / A | 409,026 | 409,026 | 0 |
| B / B | 389,113 | 389,113 | 0 |
| B / A | 389,113 | 409,026 | −48 to −16 |

All three controls matched the expected values in every row. These are local compute costs. They do not predict fees, production traffic or transactions per second.

## Inspect the record

From the `percolator` directory, use Python 3 and the standard library.

```sh
python3 test_check.py
python3 check.py --pin 873ca01
python3 check.py --pin 8e4303c
```

[The run index](runs.json) pins both program lengths, SHA-256 digests and the measurement file for each revision. The index helps check reproducibility. The maintainer of this repository supplies the index and measurements together. For an independent measurement, run both programs yourself.

## Build a fresh pair

Use Bash, Git, Python 3, the pinned Lean toolchain and Cargo. Start in this directory. The commands keep the checkout and generated files under a new temporary directory. The build downloads public dependencies. All execution cases run inside LiteSVM using ephemeral test identities.

```bash
set -euo pipefail
here="$PWD"
work="$(mktemp -d)"
printf 'Outputs in %s\n' "$work"
rev=8e4303c5eca2b0fbf13f2b8327c49e536a0aebc6
old=873ca015954ed132a17692d6b263c928d115024d
patch=394035f1d09783a1ffe709305a1d143524524118
git init -q "$work/core"
cd "$work/core"
git fetch --depth=1 https://github.com/aeyakovenko/percolator-lean.git "$rev"
git fetch --depth=2 https://github.com/solanaleanapp/percolator-lean.git "$patch"
test "$(git rev-parse "$patch^")" = "$old"
git switch --detach "$rev"
git diff --binary "$old" "$patch" -- \
  Percolator/Core/Impl/AdminOpsDsl.lean \
  Percolator/Core/Proofs/AdminAndOracle.lean \
  svm-runner/src/boring_tests.rs > "$work/oracle.patch"
git apply --check "$work/oracle.patch"
export LEAN_NUM_THREADS=2 CARGO_BUILD_JOBS=2
for variant in base proposal; do
  if [ "$variant" = proposal ]; then
    git apply "$work/oracle.patch"
    git diff --check
  fi
  lake build Percolator.Core.Dispatch lean-svm:lean-svm
  test "$(git -C .lake/packages/lean-svm rev-parse HEAD)" = 4b6b636d2313ca4b5a8432bec319019706cd9f06
  LEAN_PATH=".lake/packages/lean-svm/.lake/build/lib/lean:.lake/build/lib/lean" \
    .lake/packages/lean-svm/.lake/build/bin/lean-svm build \
    Percolator.Core.Dispatch Percolator.Core.entrypoint \
    -o "$work/$variant.so" --certify
done
lake build --wfail Percolator.Core.Proofs.AdminAndOracle
lake env lean -DwarningAsError=true "$here/OracleDelta.lean"
```

Applying only the three selected files keeps the newer revision's unrelated changes intact. Leave upstream's pinned certificate declarations untouched. They describe the baseline. This experiment tests the modified Core program separately.

## Compare execution

Continue in the same shell. The program order matters. Each case compares return codes and the entire market account and checks expected updates. For a rejected call it also checks that the account is unchanged.

```bash
mkdir -p svm-runner/examples build
cp "$here/op4_compare.rs" svm-runner/examples/
cargo run --locked --release --manifest-path svm-runner/Cargo.toml \
  --example op4_compare -- "$work/base.so" "$work/proposal.so" > "$work/fresh.csv"
python3 "$here/check.py" --pin 8e4303c --repo . \
  --programs "$work/base.so" "$work/proposal.so" --compare "$work/fresh.csv"
for variant in base proposal; do
  cp "$work/$variant.so" build/percolator.so
  cargo test --locked --release --manifest-path svm-runner/Cargo.toml \
    update_oracle_zero_net_delta_and_neighbors -- --test-threads=1
done
```

Check that the filtered test runs once for each program. The Python tool checks the Lean reference source at the selected revision, the local program bytes and every measurement field. A passing comparison covers this workload only. Network throughput, transaction fees, full repository verification and runtime memory bounds are outside the claim.

## Run the order controls

From the same directory, reuse the release example. The checker verifies the case label, outcome, signed input and both compute unit columns for each control.

```bash
run_pair() {
  cargo run --locked --offline --release --manifest-path svm-runner/Cargo.toml \
    --example op4_compare -- "$work/$1.so" "$work/$2.so"
}
run_pair base base > "$work/AA.csv"
run_pair proposal proposal > "$work/BB.csv"
run_pair proposal base > "$work/BA.csv"
python3 "$here/check.py" --pin 8e4303c --compare "$work/fresh.csv" \
  --controls "$work/AA.csv" "$work/BB.csv" "$work/BA.csv"
```
