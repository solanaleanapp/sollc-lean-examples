# Do the public key queries still agree?

[Lean SVM #161](https://github.com/aeyakovenko/lean-svm/issues/161) calls out six predicates that each read a public key before checking equality, zero or nonzero. The [proposed change](https://github.com/solanaleanapp/lean-svm/commit/7c4348e1457959f0bbde98911b122f9b96c15d3c) shares those comparisons and the four loads used by both instruction readers.

There is a useful distinction between matching definitions in Lean and compiling callers unchanged. A first refactor passed the equality checks below, but two downstream modules could no longer simplify the instruction reader with `simp only`. Using a private `abbrev` for the shared reader restored those reductions.

## What was checked

* [generate.py](generate.py) reads a pinned copy of the original module. It places the old readers, predicates and guards under a different namespace, then asks Lean to accept 15 equalities by `rfl`. Each statement compares the entire function, including the query's `run`, `eval` and `bounded` fields. Lean treats proofs of the same proposition as equal.
* A fixed reader uses the instruction length specified in its type. A dynamic reader checks the size of the actual input and that adding 32 does not wrap. The fixture preserves both contracts.
* [Emit161.lean](Emit161.lean) applies the strict compiler to four entry points on both revisions. It requires valid lowering and zero heap bytes for each entry. [compare.py](compare.py) compares the complete output files without executing them.

The following values matched on both revisions using Lean 4.36.0 on macOS arm64. [results.json](results.json) records source revisions, tool hashes and the SHA-256 digest of each matching pair.

| Entry point | ELF bytes | Instructions | Stack bytes | Heap bytes |
| --- | ---: | ---: | ---: | ---: |
| `initAdminEntry` | 1,800 | 183 | 48 | 0 |
| `updateCfgEntry` | 1,696 | 170 | 0 | 0 |
| `certGateIxSysvar` | 2,296 | 245 | 0 | 0 |
| `dslCertGateEntrypoint` | 11,856 | 1,440 | 392 | 0 |

These results apply to four programs and the two pinned source trees. They do not measure throughput or guarantee identical output for every caller.

## Reproduce

Use Git, Bash, Python 3.9+ and a working Lean 4.36.0 toolchain. Start in this directory. All output goes under a fresh temporary path. The build uses the compiler from each checkout. No wallet, deployment or RPC is involved.

```sh
set -eu
tools="$PWD"
python3 -B -m unittest -v
work="$(mktemp -d)"
base=82b05a6123e7655fecdeae77a544747364f3cfad
head=7c4348e1457959f0bbde98911b122f9b96c15d3c
git clone --no-checkout https://github.com/solanaleanapp/lean-svm.git "$work/src"
git -C "$work/src" checkout --detach "$base"
git -C "$work/src" worktree add --detach "$work/change" "$head"
git -C "$work/src" show "$base:LeanSVM/Verify/DslPubkeyQuery.lean" > "$work/original.lean"
python3 generate.py "$work/original.lean" > "$work/Compare161.lean"
```

Compile the same six targets on both revisions. Run the emitter in separate empty directories. It refuses to overwrite files.

```sh
export LEAN_NUM_THREADS=2
export ELAN_TOOLCHAIN=leanprover/lean4:v4.36.0
for name in src change
do
  out="$work/$name-output"
  mkdir "$out"
  (
    cd "$work/$name"
    lake build LeanSVM.Verify.DslPubkeyQueryTest LeanSVM.Verify.DslIxOpt \
      LeanSVM.Verify.DslFeeds LeanSVM.Verify.DslWritesExtTest \
      LeanSVM.Verify.DslB25Test Examples.DslCertGate
    cp "$tools/Emit161.lean" "$out/"
    lake env sh -ec '
      export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
      cd "$1"
      lean -DwarningAsError=true Emit161.lean
    ' sh "$out"
  )
done
python3 compare.py "$work/src-output" "$work/change-output"
```

Check the generated equalities against the changed module. The last command replays the resulting module and its imports in a fresh kernel. It can take several minutes.

```sh
(
  cd "$work/change"
  lake env sh -ec '
    export LEAN_PATH="$PWD/.lake/build/lib/lean:$LEAN_PATH"
    cd "$1"
    lean -DwarningAsError=true -o Compare161.olean Compare161.lean
    LEAN_PATH="$PWD:$LEAN_PATH" leanchecker --fresh Compare161
  ' sh "$work"
)
```

The fifteen `#print axioms` commands reported `propext`, `Classical.choice` and `Quot.sound`. The [license](../LICENSE) and [source notice](../NOTICE) cover the adapted compilation check.
