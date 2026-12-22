import LeanSVM.Verify.DslSpecN
import LeanSVM.Verify.DslAccountsMacroTest

/-!
Exercise both public wrappers on the same seven named account slots.

The parser supplies distinct vault and pool keys to the safety statement.
Only the source/destination check appears in the runtime list. The last
theorem compares proposed writes before any event or CPI executes.
-/
set_option autoImplicit false

namespace DepositPair
open LeanSVM LeanSVM.Verify LeanSVM.Verify.Query LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.VerifiedHandler LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.DslAccountsMacroTest LeanSVM.Verify.DslSplForward LeanSVM.Verify.DslSpecN

def cpi : VerifiedCpiHandler2 (Fin DepositV1.count) 8 (UInt64 × UInt64 × UInt64) (UInt64 × UInt64) :=
  { depositNamedHandler with distinct := [(DepositV1.src, DepositV1.dst)] }

def plain : VerifiedHandler2 (Fin DepositV1.count) 8 (UInt64 × UInt64 × UInt64) (UInt64 × UInt64) where
  first := cpi.first
  second := cpi.second
  specs := cpi.specs
  distinct := cpi.distinct
  errAlias := cpi.errAlias
  read := cpi.read
  compute := cpi.compute
  fields₁ := cpi.fields₁
  fields₂ := cpi.fields₂
  event := fun _ slot b => ⟨0, slot, b.1, b.2, 0⟩

theorem pair_not_checked : (cpi.first, cpi.second) ∉ cpi.distinct := by decide

private theorem fits (v slot : UInt64) :
    Contract.Fits 24 (Writes.put 8 v (Writes.put 16 slot Writes.nil)).words := by
  intro f hf
  simp only [Writes.put, Writes.nil, List.mem_cons, List.not_mem_nil, or_false] at hf
  rcases hf with rfl | rfl
  all_goals dsimp only
  all_goals decide

theorem plain_safe : SafeDistinctUpdate2 plain.toUpdate2 :=
  VerifiedHandler2.safeDistinct plain
    (spec₁ := mkVaultSpec DepositV1.count) (spec₂ := mkPoolSpec DepositV1.count)
    (by simp [plain, cpi, depositNamedHandler]) rfl rfl
    (by simp [plain, cpi, depositNamedHandler]) rfl rfl
    (fun _ _ _ _ _ _ _ _ _ _ => ⟨fits _ _, fits _ _⟩)

theorem cpi_safe : SafeDistinct cpi.toCpiUpdate2 :=
  VerifiedCpiHandler2.safeDistinct cpi
    (spec₁ := mkVaultSpec DepositV1.count) (spec₂ := mkPoolSpec DepositV1.count)
    (by simp [cpi, depositNamedHandler]) rfl rfl
    (by simp [cpi, depositNamedHandler]) rfl rfl
    (fun _ _ _ _ _ _ _ _ _ _ => ⟨fits _ _, fits _ _⟩)

theorem same_proposed_writes (x : Query.Inputs (Fin DepositV1.count)) (slot : UInt64)
    (fs₁ fs₂ : Contract.Words) :
    plain.toUpdate2.eval x slot = .ok (fs₁, fs₂) ↔
    ∃ a b, cpi.toCpiUpdate2.eval x slot = .ok (a, b, fs₁, fs₂) := by
  rw [plain.toUpdate2.eval_ok]
  constructor
  · rintro ⟨hIx, a, hR, b, hC, h1, h2⟩
    exact ⟨a, b, (cpi.toCpiUpdate2.eval_ok x slot a b fs₁ fs₂).mpr ⟨hIx, hR, hC, h1, h2⟩⟩
  · rintro ⟨a, b, h⟩
    obtain ⟨hIx, hR, hC, h1, h2⟩ := (cpi.toCpiUpdate2.eval_ok x slot a b fs₁ fs₂).mp h
    exact ⟨hIx, a, hR, b, hC, h1, h2⟩

#print axioms pair_not_checked
#print axioms plain_safe
#print axioms cpi_safe
#print axioms same_proposed_writes

end DepositPair
