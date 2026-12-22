# When a total overflows, a comparison can still be exact

Suppose one slot contains `2^64 − 1` and the next contains `1`. The total no longer fits in a `UInt64`. A caller asking whether the total reaches `2^64 − 1` can still get the exact answer, **yes**. Wrapping the sum to zero would give the wrong answer.

This standalone experiment implements the two operations from [Lean SVM issue 188](https://github.com/aeyakovenko/lean-svm/issues/188#issuecomment-7966497974) on the existing fixed-size `SlotTable` interface. It leaves trailing-account lookup and duplicate handling to separate work.

## What the proofs say

* [Sums.lean](Sums.lean) proves that when all reads succeed, `sum` returns the natural-number total if it fits and reports `arithmeticOverflow` otherwise. `sumAtLeast m` compares the natural-number total with `m` for any word-sized threshold, even after repeated overflow. The executable saturates its accumulator. Only the specification sums unbounded natural numbers.
* The two boundedness lemmas require each slot reader to be bounded. The threshold operation visits later slots even after reaching its target. A later read error still propagates.
* [SumTest.lean](SumTest.lean) uses an eight-leg portfolio with nonzero margin in an inactive leg. The active legs sum to 750. Threshold 750 passes and 751 fails. The file also covers empty tables, the largest word, overflow and a failing last read.

## What the VM measured

[SumStrict.lean](SumStrict.lean) compiles the two table programs. [SumBench.lean](SumBench.lean) compares them with two handwritten counted loops. Each program reads eight consecutive little-endian words, with the target in the instruction. The exact program checks equality to the target. The threshold program checks whether the total reaches it. The portfolio witness above is a separate test.

| Program | Function | Static instructions | Heap bytes | Total CU across nine inputs |
| --- | --- | ---: | ---: | ---: |
| Exact, table | `exactEntry` | 79 | 0 | 343 |
| Exact, counted | `handExact` | 85 | 0 | 717 |
| Threshold, table | `thresholdEntry` | 96 | 0 | 441 |
| Threshold, counted | `handThreshold` | 74 | 0 | 862 |

The unrolled exact program used 52.16% fewer compute units across this set. The unrolled comparison used 48.84% fewer, at the cost of **22 more static instructions**. All four programs spent 22 CU on the short account. The figures apply to this eight-word layout and these nine equally weighted inputs in the Lean sBPF v3 model. A different table size, loop implementation or input mix can change the result. No transaction was sent to a cluster.

| Case | Input and target | Exact | Threshold |
| --- | --- | --- | --- |
| zero | Eight zeros, target 0 | Pass | Pass |
| equal | 1 through 8, target 36 | Pass | Pass |
| above | 1 through 8, target 35 | Error 119 | Pass |
| below | 1 through 8, target 37 | Error 119 | Error 119 |
| limit | Maximum minus 1 plus a final 1, target maximum | Pass | Pass |
| early | Maximum plus 1 in the first two slots, target maximum | Overflow | Pass |
| last | Maximum plus 1 in the first and last slots, target maximum | Overflow | Pass |
| repeat | Eight maximum words, target maximum | Overflow | Pass |
| short | Only seven words, target 0 | Invalid account data | Invalid account data |

Each program passed strict compilation. The benchmark compares the assembled bytes to the certified ELF text and runs the VM verifier before executing. It requires a halted machine with the return code from a separate reference calculation for all 36 runs. The VM measurements are an executable check on these cases. The mathematical theorems concern query evaluation.

## Check the published totals

From this directory, use Node.js 22 or later. The checker reads [results.csv](results.csv) without a network connection or dependencies. These commands check the arithmetic and the parser. The next section reruns the actual programs.

```sh
node --test check.test.mjs
node check.mjs
```

## Run the programs

The recorded build used Lean 4.36.0 on macOS ARM64 with [Lean SVM 8f80711](https://github.com/aeyakovenko/lean-svm/tree/8f80711c023554af468b1df9f304cf8e9b8cb327). Use Git, elan, Python 3 and Node.js in a POSIX shell. Start in this directory. Building the SDK for the first time can take several minutes.

```sh
set -eu
EXAMPLE="$PWD"
BUILD=$(mktemp -d)
git clone https://github.com/aeyakovenko/lean-svm.git "$BUILD/sdk"
cd "$BUILD/sdk"
git checkout --detach 8f80711c023554af468b1df9f304cf8e9b8cb327
lake build LeanSVM.Verify.DslLoopTest LeanSVM.Compiler.CertifyDriver \
  LeanSVM.SBPF.V3Machine LeanSVM.Verify.Hygiene
SDK_PATH=$(lake env printenv LEAN_PATH | python3 -c 'import os,sys
print(os.pathsep.join(os.path.abspath(p) for p in sys.stdin.read().strip().split(os.pathsep) if p))')
cd "$EXAMPLE"
export LEAN_PATH="$EXAMPLE:$SDK_PATH"
lean --version
lean -DwarningAsError=true -o Sums.olean Sums.lean
lean -DwarningAsError=true -o SumTest.olean SumTest.lean
lean -DwarningAsError=true -o SumStrict.olean SumStrict.lean
lean -DwarningAsError=true -o SumBench.olean SumBench.lean > "$BUILD/SumBench.log" 2>&1
node check.mjs "$BUILD/SumBench.log"
```

A successful comparison checks each case in order, all four instruction counts and zero heap use. If Lean exits with an error, inspect `$BUILD/SumBench.log` before comparing costs.
