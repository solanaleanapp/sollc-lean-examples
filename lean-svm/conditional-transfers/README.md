# Conditional transfers in Lean SVM

[Issue #205](https://github.com/aeyakovenko/lean-svm/issues/205) points out a repeated token program check in `whenCpiEffect`. These fixtures exercise the original and proposed implementations with the same inputs. They also check that direct callers still reject a wrong program ID.

- Upstream `https://github.com/aeyakovenko/lean-svm` (`9648c750ae8007cfc23e5b0ef298027a1334fff7`)
- Candidate `https://github.com/solanaleanapp/lean-svm` (`60e2a318e8b7ae51f4eede138f5f27c5b0c62b74`)
- Toolchain `leanprover/lean4:v4.36.0` (no packages)

## Reproduction

Run from the root of `https://github.com/solanaleanapp/sollc-lean-examples` with Lean `4.36.0` on `PATH`.

```sh
set -eu
FIX="$(pwd)/lean-svm/conditional-transfers"
W="$(mktemp -d)"
B="9648c750ae8007cfc23e5b0ef298027a1334fff7"
C="60e2a318e8b7ae51f4eede138f5f27c5b0c62b74"
F="LeanSVM/Verify/DslCpiMintBurn.lean"
export GIT_TERMINAL_PROMPT=0
h256() { (sha256sum "$1" 2>/dev/null || shasum -a 256 "$1") | awk '{print $1}'; }

mkdir -p "$W/base"
(
  cd "$W/base"
  git init -q
  git -c credential.helper= fetch --depth=1 https://github.com/aeyakovenko/lean-svm.git "$B"
  git checkout -q --detach "$B"
  test "$(h256 "$F")" = "616d91a44b89b1487f01de066b5c65119fdcb9d4e2a549a83195aa49862efd3e"
  lake build LeanSVM.Verify.DslCpiMintBurn LeanSVM.Verify.DslGenericEntry LeanSVM.Compiler.CertifyDriver LeanSVM.Svm.Checker
)

cp -R "$W/base" "$W/cand"
(
  cd "$W/cand"
  git -c credential.helper= fetch --depth=1 https://github.com/solanaleanapp/lean-svm.git "$C"
  git show "$C:$F" > "$F"
  test "$(h256 "$F")" = "aa68637af2088497abd2a89df893f180f5afb579c27143170cfd5f396076cee1"
  lake build LeanSVM.Verify.DslCpiMintBurn LeanSVM.Verify.DslCpiMintBurnTest LeanSVM.Verify.DslCpiSignedBurnStage LeanSVM.Verify.DslCpiBurnBackward LeanSVM.Verify.DslCpiBurnSigned LeanSVM.Verify.DslCpiBurnCommit LeanSVM.Verify.DslCpiBurnSignedTest LeanSVM.Verify.DslSplProgramCheckTest LeanSVM.Svm.CheckerSplSendTest
  lake env lean -DwarningAsError=true "$FIX/Checker205Test.lean"
)

mkdir -p "$W/compat"
cp "$W/cand/lean-toolchain" "$FIX/Compat205.lean" "$W/compat/"
LP="$(cd "$W/cand" && lake env printenv LEAN_PATH)"
(
  cd "$W/compat"
  LEAN_PATH=".:$LP" lean -DwarningAsError=true -o Compat205.olean Compat205.lean
  LEAN_PATH=".:$LP" leanchecker --fresh Compat205
)

(cd "$W/base" && lake env lean -DwarningAsError=true "$FIX/Compare205.lean")
(cd "$W/cand" && lake env lean -DwarningAsError=true "$FIX/Compare205.lean")
```

## Measured counts on `9648c750`

Both builds passed 19 `#guard` checks, 26 theorem hygiene checks and six strict certifications (`lower`, `opt`, `refinement`, `translation`, `lowerEvidence`, `heap = 0`) in `Compare205.lean`.

| Caller | Case | Instructions, before/after | Delta | ELF bytes, before/after | Stack bytes, before/after | Heap bytes |
|---|---|---:|---:|---:|---:|---:|
| `entrySplSigner` | Valid (SPL, signer, `.tokenOr2022`) | 544/450 | -94 | 4688/3936 | 392/392 | 0 |
| `entrySplPda` | Valid (SPL, PDA, `.tokenOr2022`) | 566/472 | -94 | 4864/4112 | 392/392 | 0 |
| `entrySplSignerClassic` | Valid (SPL, signer, `.classic`) | 486/450 | -36 | 4224/3936 | 392/392 | 0 |
| `entryT22SignerNoKyc` | Valid (T22, `allowKyc=false`, signer) | 958/863 | -95 | 8000/7240 | 392/392 | 0 |
| `entryT22PdaKyc` | Valid (T22, `allowKyc=true`, PDA) | 974/879 | -95 | 8128/7368 | 392/392 | 0 |
| `entryT22SignerClassic` | Rejection-only synthetic (T22+`.classic`) | 900/713 | -187 | 7536/6040 | 392/56 | 0 |

`entryT22SignerClassic` is rejection-only (`.splTransfer2022` + `.classic`), rejecting active calls with `Err.incorrectProgramId` after Token-2022 guards and skipping at `amount = 0`. Its 187 fewer instructions and the drop from 392 to 56 stack bytes reflect dead CPI staging removal. Exclude this case when comparing successful transfers.

## Direct calls

`splTransferCalleeSpec`, `splTransfer2022CalleeSpec`, `SplTransferCall.run`, `SplTransferCall.after`, and `CpiEffect.runSplTransfer2022` are untouched. `Compat205.lean` (11 theorems, `leanchecker --fresh` exit `0`), `DslSplProgramCheckTest`, `CheckerSplSendTest`, and `Checker205Test.lean` verify direct checks stay intact and `Checker` still rejects direct `SplTransferCall.send`.

## Scope

- Static instruction, ELF, stack, and heap counts only, no CU claims.
- ELFs stay in memory and are never written, deployed, or executed.
- Allow several minutes for `leanchecker --fresh`. The two checkouts and generated files stay under the temporary directory `$W`.
