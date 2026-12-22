import Sums
import LeanSVM.Compiler.CertifyDriver
import LeanSVM.Verify.Hygiene

set_option autoImplicit false

namespace WordChecks

open LeanSVM LeanSVM.Verify LeanSVM.Verify.DslLoop

def words : SlotTable (Fin 1) := SlotTable.mk' 0 0 8 8
def readWord (i : Fin words.count) : Query (Fin 1) 8 UInt64 := words.word i 0

def exactBody (a : AccountView) (ix : LeanSVM.ByteSlice) (pid : Ptr) : SolanaM Unit := do
  SolanaM.require ((← AccountView.dataLen a) >= 64) Err.invalidAccountData
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let m ← loadU64 ix.ptr 0
  let total ← (words.sum readWord).run ⟨fun _ => a, ix, pid⟩
  SolanaM.require (total == m) 119

def thresholdBody (a : AccountView) (ix : LeanSVM.ByteSlice) (pid : Ptr) : SolanaM Unit := do
  SolanaM.require ((← AccountView.dataLen a) >= 64) Err.invalidAccountData
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let m ← loadU64 ix.ptr 0
  let ok ← (words.sumAtLeast m readWord).run ⟨fun _ => a, ix, pid⟩
  SolanaM.require ok 119

def exactEntry (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  unroll_loop [exactBody, words, readWord, SlotTable.sum, Query.Scalar.add,
    Query.Scalar.query] (exactBody a ix pid)

def thresholdEntry (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  unroll_loop [thresholdBody, words, readWord, SlotTable.sumAtLeast, Query.Scalar.satAdd,
    Query.Scalar.query] (thresholdBody a ix pid)

theorem exactEntry_eq (input : Ptr) :
    exactEntry input = (Input.parseStrict1 input >>= fun a => exactBody a.1 a.2.1 a.2.2) := rfl
theorem thresholdEntry_eq (input : Ptr) :
    thresholdEntry input =
      (Input.parseStrict1 input >>= fun a => thresholdBody a.1 a.2.1 a.2.2) := rfl

#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for name in [``exactEntry, ``thresholdEntry] do
    match LeanSVM.Compiler.compileEntrypointCertifiedStrict env name with
    | .error msg => Lean.logError m!"{name} failed strict compilation: {msg}"
    | .ok program =>
      unless program.lowerValid && program.optValid && program.refinementValid &&
          program.translationValid && program.lowerEvidence?.isSome do
        throwError "{name} missing strict evidence"
      unless program.heapBytes == 0 do
        throwError "{name} requested {program.heapBytes} heap bytes"
      Lean.logInfo m!"{name}: {program.insnCount} instructions, {program.heapBytes} heap bytes, strict checks passed"

#eval LeanSVM.Verify.Hygiene.auditNamespace "LeanSVM.Verify.DslLoop."
#eval LeanSVM.Verify.Hygiene.auditNamespace "WordChecks."
#print axioms SlotTable.sum_eval
#print axioms SlotTable.sumAtLeast_eval

end WordChecks
