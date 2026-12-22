# Two handlers, the same proposed writes

[Lean SVM issue 164](https://github.com/aeyakovenko/lean-svm/issues/164) points to a repeated proof. Both two-target handlers need permission to write, program ownership and enough space for each set of words. One handler emits an event. The other calls a program. The two forms of successful evaluation return different data.

[DepositPair.lean](DepositPair.lean) uses the seven named slots from [DepositV1](https://github.com/aeyakovenko/lean-svm/blob/0f6f9dd417b0765fb1e43f6056ebaed7bc0a9c9f/LeanSVM/Verify/DslAccountsMacroTest.lean). The runtime distinctness list contains just the source and destination. The caller supplies the separate vault and pool key inequality to each safety theorem. This exercises a proof that would be weaker if it required that pair in the list.

| Declaration | What Lean checks |
| --- | --- |
| `pair_not_checked` | The vault and pool pair is absent from the runtime list. |
| `plain_safe`, `cpi_safe` | Each handler justifies its two writes under the parse-level premise. |
| `same_proposed_writes` | For every input, slot and two word lists, local evaluation proposes those writes exactly when the CPI form proposes them for some read and compute results. |

The equivalence ends before the event or cross-program call runs. It says nothing about a token transfer succeeding or a transaction settling. No RPC or wallet is required.

## Reproduce with Lean 4.36.0

Start in this directory on a machine with Git, Bash and the Lean toolchain. Use a fresh directory for the checkout. The code below checks out the upstream baseline, runs the examples, applies [the proposed two-file change](https://github.com/solanaleanapp/lean-svm/commit/22966a5ef9b8915ee6f58cb628ef7d960573841a) there, and repeats the checks. Dependencies may require network access on the first build.

```bash
set -euo pipefail
fixtures="$PWD"
work="$(mktemp -d)"
git clone --quiet https://github.com/aeyakovenko/lean-svm.git "$work/svm"
cd "$work/svm"
git switch --detach 0f6f9dd417b0765fb1e43f6056ebaed7bc0a9c9f
git fetch --no-tags https://github.com/solanaleanapp/lean-svm.git 22966a5ef9b8915ee6f58cb628ef7d960573841a
git show --format= --full-index 22966a5ef9b8915ee6f58cb628ef7d960573841a > "$work/guarded.patch"
export LEAN_NUM_THREADS=2
probe() {
  lake build LeanSVM.Verify.DslSpecN LeanSVM.Verify.DslSplForward \
    LeanSVM.Verify.DslAccountsMacroTest LeanSVM.Verify.DslB25Test \
    LeanSVM.Verify.DslSplForwardCall
  for name in Public164 DepositPair Inventory; do
    lake env lean "$fixtures/$name.lean" > "$work/$1-$name.txt"
  done
}
probe base
git apply --check "$work/guarded.patch"
git apply "$work/guarded.patch"
probe patched
cmp "$work/base-Public164.txt" "$work/patched-Public164.txt"
cmp "$work/base-DepositPair.txt" "$work/patched-DepositPair.txt"
cut -f1-4 "$work/base-Inventory.txt" > "$work/base.names"
cut -f1-4 "$work/patched-Inventory.txt" > "$work/patched.names"
diff -U0 "$work/base.names" "$work/patched.names" || test "$?" -eq 1
lake env leanchecker --fresh LeanSVM.Verify.DslSpecN
```

## Results at this pin

Both comparisons with `cmp` were silent. [Public164.lean](Public164.lean) prints six types and their axioms. The four example proofs and those six declarations used only `propext`, `Classical.choice` and `Quot.sound`. The kernel replay passed on the patched module.

[Inventory.lean](Inventory.lean) lists theorem declarations from the imported `DslSpecN` and `DslSplForward` namespaces. Each row includes visibility, internal name, user-facing name, a type hash and a JSON string of the Lean type expression. The short diff above omits the last column for readability. This inventory includes generated declarations and can exceed a module's in-file audit count.

We compared the full type representations as well as the hashes. All 837 common entries matched, including 237 public theorems. Lean dropped two generated `safeDistinct._proof_1_1` constants and added the public `guardedRead_writeTargets` theorem. This is a comparison of theorem statements at two specific revisions. The proof terms themselves change.
