# Does generating the account readers change the program?

[lean-svm issue 163](https://github.com/aeyakovenko/lean-svm/issues/163) calls for one way to write a family of account readers while keeping the emitted code unrolled. [The patch](https://github.com/solanaleanapp/lean-svm/commit/33a018e2026d705561d312fc2bfb92902044a20a) uses a Lean command to emit a fixed match for each slot table and a sequence of cursor advances for each reader.

Two seven-instruction programs in this example have exactly the same file size. One checks the first account and one checks the last. Their bytes differ. A size comparison alone would miss that distinction.

## What we checked

- [Compat163B.lean](Compat163B.lean) compares the original seven slot functions and three unpackers to the generated definitions with `rfl`. It generates all eight reader sizes in a separate namespace and proves agreement with the strict prefix parser. Two negative cases exercise the bounds at 0 and 9.
- [Emit163.lean](Emit163.lean) compiles the first and last slot accesses for widths 2 through 5, three flat readers and an existing certificate gate. It requires compiler evidence and zero heap usage. The files are compared as data and never executed.
- With Lean 4.36.0 on macOS arm64, all 18 theorems passed fresh kernel replay. All 12 ELF pairs matched byte for byte. [results.json](results.json) records the hashes. These results cover the listed programs only.

| Program | Instructions | ELF bytes | Stack bytes |
| --- | ---: | ---: | ---: |
| First or last slot, widths 2 through 5 | 7 | 392 | 0 |
| Six accounts | 93 | 1,080 | 0 |
| Seven accounts | 100 | 1,136 | 0 |
| Eight accounts | 107 | 1,192 | 0 |
| Certificate gate | 1,546 | 12,704 | 392 |

## Reproduce

Start in this directory with Node.js 22+, Git and Lean 4.36.0. Select LF line endings when checking out both repositories. These first two commands check the manifest and exercise the comparator on synthetic data. They do not compile Lean.

```sh
node check.mjs
node --test check.test.mjs
```

The patch was published on top of `0299a2d7`. For a controlled comparison we used `85af7334` on both sides, restoring just the three files under review. This keeps unrelated compiler and example changes out of the comparison. Use a POSIX shell with network access to fetch the repository and its dependencies. Keep the output directories separate and empty for each run.

```sh
set -eu
tools="$PWD"
work="$(mktemp -d)"
base=85af7334e62507e7d179b66b8715b0cbefe66bce
patch=33a018e2026d705561d312fc2bfb92902044a20a
git clone --no-checkout https://github.com/solanaleanapp/lean-svm.git "$work/base"
git -C "$work/base" checkout --detach "$base"
git -C "$work/base" worktree add --detach "$work/change" "$base"
git -C "$work/change" restore --source="$patch" --worktree -- \
  LeanSVM/Verify/DslEvent.lean LeanSVM/Verify/DslFlatArity.lean LeanSVM/Verify/DslSpecN.lean
node check.mjs --sources "$work/base" "$work/change"
export LEAN_NUM_THREADS=2
export ELAN_TOOLCHAIN=leanprover/lean4:v4.36.0
for side in base change
do
  out="$work/$side-output"
  mkdir "$out"
  cp "$tools/Emit163.lean" "$out/"
  (
    cd "$work/$side"
    lake build LeanSVM.Verify.DslEvent LeanSVM.Verify.DslSpecN \
      LeanSVM.Compiler.CertifyDriver Examples.DslCertGate
    lake env sh -ec '
      export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
      cd "$1"
      lean -DwarningAsError=true Emit163.lean
    ' sh "$out"
  )
done
node check.mjs --elf "$work/base-output" "$work/change-output"
```

Run the proofs and a fresh kernel replay in the same shell. The latter took about four minutes on our test machine.

```sh
cp "$tools/Compat163B.lean" "$work/change-output/"
(
  cd "$work/change"
  lake env sh -ec '
    export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
    cd "$1"
    lean -DwarningAsError=true -o Compat163B.olean Compat163B.lean
    LEAN_PATH="$PWD:$LEAN_PATH" leanchecker --fresh Compat163B
  ' sh "$work/change-output"
)
```

The comparator checks the two copies against each other and the published digest. If both sides agree but the recorded digest differs, check the pinned source, toolchain and build inputs before drawing conclusions.
