import Portfolio.Proofs
import LeanSVM.Verify.Hygiene
import LeanSVM.Compiler.CertifyDriver

/-!
Two read-only examples using the layout at Percolator d0b39c8.
Only the predicates, data sizes and field locations are drawn from that tree.
-/

set_option autoImplicit false

namespace ListReads.Examples

open LeanSVM LeanSVM.Verify LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.DslLoop LeanSVM.Verify.DslTrailAndMatcher

open Portfolio.Impl Portfolio.Proofs

theorem all_flat {x : Query.Inputs Role} {p : Query.Cursor Role} {s : SvmState}
    (hd : Query.Decodes 0 x p s) (ht : legs.FitsTable x) :
    (legs.allSlotsPred queryFlat 119).run p s = .ok () s ↔
      ∀ row ∈ rows legs (readFlags x), flat row = true := by
  apply all_iff legs (readFlags x) flat queryFlat 119 hd _ (queryFlat_eval x)
  intro i
  exact ⟨legs.byte_bounded ht i (by decide), fun _ _ =>
    ⟨legs.byte_bounded ht i (by decide), fun _ _ => trivial⟩⟩

/-- The duplicate marker occupies a list position but never matchesKey. -/
def visibleKey (a : SerializedAccSpec) : Option Pubkey :=
  if a.isDup then none else some a.key

def matchesKey (key : Pubkey) : Option Pubkey → Bool
  | none => false
  | some candidate => decide (candidate = key)

def firstMarket (key : Pubkey) (keys : List (Option Pubkey)) : Option Nat :=
  keys.findIdx? (matchesKey key)

theorem lookup_result {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    {n r : UInt64} {start : Nat} (hv : ValidSerializedInput s input specs n)
    (hb : start + r.toNat ≤ specs.length) (keyPtr : Ptr) :
    trailFindByKeyPtr (nthCursorAt input specs start) r keyPtr s =
      .ok (((firstMarket (memReadPubkey s.mem keyPtr)
        (((specs.drop start).take r.toNat).map visibleKey)).map fun j =>
          nthCursorAt input specs (start + j)).getD 0) s := by
  let keys := ((specs.drop start).take r.toNat).map visibleKey
  have hlen : r.toNat = keys.length := by
    simp only [keys, List.length_map, List.length_take, List.length_drop]
    omega
  have he := find_eq hv (TrailPred.keyEq keyPtr) (matchesKey (memReadPubkey s.mem keyPtr)) keys
    (offset := start) hlen (by omega) (by
      intro j hj
      simp only [keys, List.getElem_map, List.getElem_take, List.getElem_drop,
        TrailPred.keyEq, visibleKey]
      cases hdup : (specs[start + j]'(by omega)).isDup <;> simp [matchesKey])
  rw [trailFindByKeyPtr_eq]
  simp only [Bind.bind, SolanaM.bind, he]
  rfl

def checkBody (account : AccountView) (ix : LeanSVM.ByteSlice) (pid : Ptr) : SolanaM Unit := do
  SolanaM.require ((← AccountView.dataLen account) >= 976) Err.invalidAccountData
  check.run ⟨fun _ => account, ix, pid⟩

def checkEntry (input : Ptr) : SolanaM Unit := do
  let (account, ix, pid) ← Input.parseStrict1 input
  unroll_loop [checkBody, check, legs, queryFlat] (checkBody account ix pid)

theorem checkEntry_eq (input : Ptr) :
    checkEntry input = (Input.parseStrict1 input >>= fun a => checkBody a.1 a.2.1 a.2.2) := rfl

/-- Use the market key stored in the first leg of the portfolio. -/
def findEntry (input : Ptr) : SolanaM Unit := do
  let (account, start, count, _, _) ← parseStrict1Trail input
  SolanaM.require ((← AccountView.dataLen account) >= 976) Err.invalidAccountData
  let ptr := AccountView.dataPtr account + 160
  let found ← trailFindByKeyPtr start count ptr
  SolanaM.require (found != 0) Err.invalidAccountData

example : flat ⟨0, 0⟩ = true := rfl
example : flat ⟨1, 0⟩ = false := rfl
example : flat ⟨0, 1⟩ = false := rfl
def k : Pubkey := ⟨7, 0, 0, 0⟩
def other : Pubkey := ⟨8, 0, 0, 0⟩
example : firstMarket k [] = none := by decide
example : firstMarket k [none, some other] = none := by decide
example : firstMarket k [some k, some k] = some 0 := by decide
example : firstMarket k [none, some other, some k, some k] = some 2 := by decide

#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for name in [``checkEntry, ``findEntry] do
    match LeanSVM.Compiler.compileEntrypointCertifiedStrict env name with
    | .error msg => Lean.logError m!"{name} failed strict compilation: {msg}"
    | .ok program =>
      unless program.lowerValid && program.optValid && program.refinementValid &&
          program.translationValid && program.lowerEvidence?.isSome do
        throwError "{name} missing strict evidence"
      unless program.heapBytes == 0 do
        throwError "{name} requested {program.heapBytes} heap bytes"
      Lean.logInfo m!"{name}: {program.insnCount} instructions, {program.heapBytes} heap bytes, strict checks passed"

#eval LeanSVM.Verify.Hygiene.auditNamespace "ListReads."
#print axioms ListReads.all_iff
#print axioms ListReads.fold_eq
#print axioms ListReads.find_eq
#print axioms all_flat
#print axioms lookup_result

end ListReads.Examples
