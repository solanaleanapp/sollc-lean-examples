import Portfolio.Audit
import ListReads

set_option autoImplicit false

namespace Portfolio.Proofs

open LeanSVM LeanSVM.Verify LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.DslLoop Portfolio Portfolio.Impl

theorem queryFlat_eval (x : Query.Inputs Role) (i : Fin legs.count) :
    (queryFlat i).eval x = .ok (flat (readFlags x i)) := by
  have h0 := legs.fieldOff_toNat (off := 0) (width := 1) i.isLt (by decide)
  have h1 := legs.fieldOff_toNat (off := 1) (width := 1) i.isLt (by decide)
  simp only [queryFlat, SlotTable.byte, Query.bind, Query.byte, Query.pure, Bind.bind, Except.bind, h0, h1]
  rfl

def input (flag : UInt8) : Query.Inputs Role :=
  let k : Pubkey := ⟨7, 0, 0, 0⟩
  let bytes : ByteArray := ⟨(Array.replicate 976 0).set! 872 flag⟩
  let acc : ChainAcct := { key := k, owner := k, lamports := 1, data := bytes }
  { key := fun _ => k, acct := fun _ => acc, signer := fun _ => false,
    writable := fun _ => false, ix := ⟨#[]⟩, pid := k }

set_option maxRecDepth 4096 in
set_option maxHeartbeats 800000 in
theorem audit_complete : Audit.AllPromises := by
  constructor
  · intro x _
    exact ListReads.all_eval_iff legs (readFlags x) flat queryFlat 119 (queryFlat_eval x)
  · refine ⟨input 0, input 1, ?_, ?_, ?_, ?_, ?_⟩
    · unfold SlotTable.FitsTable
      exact ⟨by decide +kernel, by decide +kernel⟩
    · unfold SlotTable.FitsTable
      exact ⟨by decide +kernel, by decide +kernel⟩
    · rfl
    · rfl
    · rfl

end Portfolio.Proofs
