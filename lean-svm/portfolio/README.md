# What happens when the last leg is still open?

Consider a portfolio account with eight legs. Seven are flat. Changing byte 872 from zero to one marks the last leg as active. A check that stops after seven records would still succeed. Our example returns error 119.

[Lean SVM issue 188](https://github.com/aeyakovenko/lean-svm/issues/188) asks how authors can reason about lists of records without putting cursor arithmetic in every promise. This experiment starts with [two loops in Percolator](INVENTORY.md) and gives them list specifications using the existing Lean SVM readers.

## Read the promise

[Portfolio/Audit.lean](Portfolio/Audit.lean) states that on complete input, the check succeeds exactly when every leg is flat. The example looks at two fields per leg, `active` and `side`. Both must be zero.

| Example | Expected outcome |
| --- | --- |
| All 976 bytes are zero | The portfolio check succeeds. |
| Only byte 872 is set | The check returns error 119. Leg 7 fails the predicate. |
| Looking for K in [marker, J, K, K] | The first matching record is at index 2. |
| Looking for K in [marker, J] | There is no match. |

[The proof](Portfolio/Proofs.lean) supplies both portfolio witnesses and proves the statement for arbitrary inputs under the table bounds. The address of the last active flag is `144 + 7 × 104`. [ListReads.lean](ListReads.lean) relates the read-only checks to `List.map`, ordered folds to `List.foldlM`, and trailing lookup to `List.findIdx?`. The run theorems specify the original state on return. The lookup theorem requires a valid serialized input and an in-bounds segment.

## What was checked

Using Lean 4.36.0 on macOS ARM64 at [lean-svm 8f80711](https://github.com/aeyakovenko/lean-svm/tree/8f80711c023554af468b1df9f304cf8e9b8cb327), `#audit_check Portfolio` accepted the one promise and its witnesses. [Examples.lean](Examples.lean) compiled both programs with `compileEntrypointCertifiedStrict`. A fresh kernel replay of the combined imports passed.

| Entrypoint | sBPF instructions | Heap bytes |
| --- | ---: | ---: |
| `checkEntry` | 184 | 0 |
| `findEntry` | 114 | 0 |

The two programs perform separate operations. The second looks up a single key from the first leg. A missing key becomes the zero pointer in the underlying lookup and an error in the example entrypoint. The reader at this revision skips duplicate markers and retains their positions. [The upstream decision](https://github.com/aeyakovenko/lean-svm/issues/188#issuecomment-7966497974) calls for rejecting repeated accounts. That rule, owner and tag validation, and a combined search for every active leg remain outside this example. Instruction counts here are separate from compute units.

## Reproduce the checks

Use a separate, clean checkout of the linked SDK. The commands below are for a POSIX shell with Lean 4.36.0, Lake, Python 3 and Git. Start in this directory. Building the SDK for the first time and replaying its imports can take several minutes.

```sh
EXAMPLE="$PWD"
BUILD=$(mktemp -d)
git clone https://github.com/aeyakovenko/lean-svm.git "$BUILD/sdk"
cd "$BUILD/sdk"
git checkout --detach 8f80711c023554af468b1df9f304cf8e9b8cb327
lake build LeanSVM.Verify.DslLoop LeanSVM.Verify.DslTrailAndMatcher \
  LeanSVM.Verify.Hygiene LeanSVM.Compiler.CertifyDriver LeanSVM.Svm.Checker
SDK_PATH=$(lake env printenv LEAN_PATH | python3 -c 'import os,sys
print(os.pathsep.join(os.path.abspath(p) for p in sys.stdin.read().strip().split(os.pathsep) if p))')
cd "$EXAMPLE"
export LEAN_PATH="$EXAMPLE:$SDK_PATH"
lean -o ListReads.olean ListReads.lean
lean -o Portfolio/Impl.olean Portfolio/Impl.lean
lean -o Portfolio/Audit.olean Portfolio/Audit.lean
lean -o Portfolio/Proofs.olean Portfolio/Proofs.lean
lean -o PortfolioCheck.olean PortfolioCheck.lean
lean -o Examples.olean Examples.lean
lean -o Replay.olean Replay.lean
leanchecker --fresh Replay
```

Each step should exit successfully. Run the commands from the example directory so the audit checker can read the source modules. The `#print axioms` commands make the theorem dependencies visible.

## How we chose the loops

[The inventory](INVENTORY.md) assigns one primary role to each of 49 candidates across 57 files at [Percolator d0b39c8](https://github.com/aeyakovenko/percolator-lean/tree/d0b39c8ac7a48785b199b035ffb547e222d28caa). The scan includes helpers, generators and alternative implementations, so its counts depend on the scope. Two useful starting points were [checkAllLegsFlatLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L693-L714) and [findMktInTrailLoop](https://github.com/aeyakovenko/percolator-lean/blob/d0b39c8ac7a48785b199b035ffb547e222d28caa/Percolator/Core/Kernels.lean#L360-L374).

To check the inventory, run the commands below from this directory. The scanner reads pinned Git blobs and checks the committed report against the manual catalogue.

```sh
python3 -B -m unittest test_inventory.py
SOURCE=$(mktemp -d)
git clone https://github.com/aeyakovenko/percolator-lean.git "$SOURCE/percolator"
python3 -B inventory.py "$SOURCE/percolator"
```
