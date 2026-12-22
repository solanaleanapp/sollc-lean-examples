# Can a refactor prove the same thing and emit different code?

Yes. Our first shared instruction-sysvar check passed twelve equalities in Lean. The byte reader still grew from 164 to 171 instructions. One caller of the sysvar helper went from 245 to 250 instructions and a larger entrypoint grew from 1,440 to 1,443.

For [Lean SVM #162](https://github.com/aeyakovenko/lean-svm/issues/162), we changed the shared sysvar helper from `@[inline]` to `@[macro_inline]` so the check expands before lowering. All ten programs below then matched their corresponding pre-refactor ELF files byte for byte. The extra word-reader case was added for this second comparison.

## Two independent checks

[Compat162.lean](Compat162.lean) compares the refactored definitions with the original readers. Four `rfl` proofs cover the two optional field queries and the two instruction-sysvar queries. Eight more cover the `run` and `eval` projections of the U16, U32, U64 and public-key readers. The proofs quantify over offsets and defaults. The kernel replay succeeded with the standard Lean axioms.

[Emit162.lean](Emit162.lean) compiles eight small callers and two SDK examples with the strict compiler. It requires lowering evidence, the four validation flags and zero heap. The comparator checks the bytes without executing the programs.

| Entrypoint | sBPF instructions | ELF bytes | Stack bytes | Heap bytes |
| --- | ---: | ---: | ---: | ---: |
| `read16` | 47 | 712 | 0 | 0 |
| `read32` | 44 | 688 | 0 | 0 |
| `read64` | 48 | 720 | 0 | 0 |
| `readKey` | 55 | 776 | 0 | 0 |
| `query64` | 48 | 720 | 0 | 0 |
| `queryKey` | 55 | 776 | 0 | 0 |
| `queryByte` | 164 | 1,648 | 0 | 0 |
| `queryWord` | 164 | 1,648 | 0 | 0 |
| `certGateIxSysvar` | 245 | 2,296 | 0 | 0 |
| `dslCertGateEntrypoint` | 1,440 | 11,856 | 392 | 0 |

The byte and word queries have the same size and different bytes. Each one matches its own baseline. Comparing instruction counts alone would miss a change of this kind.

## Check the recording

These commands use Node.js 22 or newer without external packages. They verify the [recorded measurements](results.json) and both Lean source hashes, then test the comparator on small synthetic files. Regenerating the ten programs requires the build below.

```sh
node check.mjs
node --test check.test.mjs
```

## Rebuild the exact comparison

We used Lean 4.36.0 on macOS arm64. Start in this directory with Git, Bash, Node.js, elan and the toolchain available. The commands create two fresh checkouts in a temporary directory. They apply only the three files from [the proposed patch](https://github.com/solanaleanapp/lean-svm/commit/f8b7e3cb4acd1b9afecbe270a4533504e139e8c7) to the [tested baseline](https://github.com/aeyakovenko/lean-svm/tree/708eca6ee30aa72c0cf1cba40360d3e2231413c6). This keeps unrelated upstream changes out of the comparison. The two original files have identical contents at the parent of the patch and at the tested baseline.

```sh
set -eu
tools="$PWD"
work="$(mktemp -d)"
base=708eca6ee30aa72c0cf1cba40360d3e2231413c6
patch=f8b7e3cb4acd1b9afecbe270a4533504e139e8c7
git clone --no-checkout https://github.com/solanaleanapp/lean-svm.git "$work/base"
git -C "$work/base" checkout --detach "$base"
git -C "$work/base" worktree add --detach "$work/change" "$base"
git -C "$work/change" restore --source="$patch" --worktree -- \
  LeanSVM/Verify/DslIxOpt.lean LeanSVM/Verify/DslIxSysvar.lean LeanSVM/Verify/IxWindow.lean
node check.mjs --sources "$work/base" "$work/change"
export LEAN_NUM_THREADS=2
export ELAN_TOOLCHAIN=leanprover/lean4:v4.36.0
for side in base change
do
  out="$work/$side-output"
  mkdir "$out"
  cp "$tools/Emit162.lean" "$out/"
  (
    cd "$work/$side"
    lake build LeanSVM.Verify.DslIxOpt LeanSVM.Verify.DslIxSysvar \
      LeanSVM.Compiler.CertifyDriver Examples.DslCertGate
    lake env sh -ec '
      export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
      cd "$1"
      lean -DwarningAsError=true Emit162.lean
    ' sh "$out"
  )
done
node check.mjs --elf "$work/base-output" "$work/change-output"
```

Continue in the same shell for the reader proofs and two downstream tests. Fresh kernel replay may take several minutes.

```sh
cp "$tools/Compat162.lean" "$work/change-output/"
(
  cd "$work/change"
  lake build LeanSVM.Verify.DslB25Test LeanSVM.Svm.CheckerDeclTest
  lake env sh -ec '
    export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
    cd "$1"
    lean -DwarningAsError=true -o Compat162.olean Compat162.lean
    LEAN_PATH="$PWD:$LEAN_PATH" leanchecker --fresh Compat162
  ' sh "$work/change-output"
)
```

The check is scoped to these readers, programs and pinned sources. It does not measure transaction fees or throughput. A future compiler can produce different files for the same definitions. The comparator reports the first differing byte and requires the recorded SHA-256 for each matching pair.
