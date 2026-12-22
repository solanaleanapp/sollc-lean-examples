import Sums
import LeanSVM.Verify.DslLoopTest

set_option autoImplicit false

namespace LeanSVM.Verify.DslLoopTest

open LeanSVM LeanSVM.Verify LeanSVM.Verify.DslLoop LeanSVM.Verify.HandlerContract
open LeanSVM.Svm.WitnessKit

/-- Omit inactive legs, including the nonzero margin in sample leg 4. -/
def activeMargin (i : Fin legsTable.count) : Query Role 8 UInt64 :=
  Query.bind (legsTable.byte i LEG_ACTIVE_OFF) fun active =>
    Query.branch (active == 1) (legsTable.word i LEG_MARGIN_OFF) (Query.pure 0)

theorem activeMargin_bounded {x : Query.Inputs Role} (ht : legsTable.FitsTable x)
    (i : Fin legsTable.count) : (activeMargin i).bounded x := by
  refine ⟨legsTable.byte_bounded ht i (by decide), fun act _ => ?_⟩
  simp only [Query.branch]
  cases act == 1 with
  | true => exact legsTable.word_bounded ht i (by decide)
  | false => trivial

theorem activeMargin_eval (x : Query.Inputs Role) (i : Fin legsTable.count) :
    (activeMargin i).eval x = .ok (accumLegSpec x i (0, 0)).2 := by
  have ha : legsTable.acct = ROLE_PORTFOLIO := rfl
  have hf := legsTable.fieldOff_toNat (off := LEG_ACTIVE_OFF) (width := 1) i.isLt (by decide)
  have hm := legsTable.fieldOff_toNat (off := LEG_MARGIN_OFF) (width := 8) i.isLt (by decide)
  simp only [activeMargin, accumLegSpec, SlotTable.byte, SlotTable.word, Query.bind,
    Query.branch, Query.pure, Query.byte, Query.word, Bind.bind, Except.bind, ha, hf, hm]
  cases (byteArrayRead (x.acct ROLE_PORTFOLIO).data (legsTable.fieldOffNat i.val LEG_ACTIVE_OFF) == 1)
  · rfl
  · simp

theorem witness_active_margin_sum :
    (legsTable.sum activeMargin).eval (mkInputs samplePortfolioData keyMarketB) = .ok 750 ∧
    (legsTable.sumAtLeast 750 activeMargin).eval (mkInputs samplePortfolioData keyMarketB) = .ok true ∧
    (legsTable.sumAtLeast 751 activeMargin).eval (mkInputs samplePortfolioData keyMarketB) = .ok false := by
  let x := mkInputs samplePortfolioData keyMarketB
  let v := fun i => (accumLegSpec x i (0, 0)).2
  have h : ((List.finRange legsTable.count).map fun i => (v i).toNat).sum = 750 := by
    simp only [v, x, accumLegSpec, mkInputs, samplePortfolioData, byteArrayReadU64,
      byteArrayRead_patchFieldList]
    decide +kernel
  rw [legsTable.sum_eval _ v (activeMargin_eval x), legsTable.sumAtLeast_eval _ 750 v
    (activeMargin_eval x), legsTable.sumAtLeast_eval _ 751 v (activeMargin_eval x)]
  simp only [h]
  exact ⟨rfl, rfl, rfl⟩

section

private def pair : SlotTable Role := SlotTable.mk' ROLE_PORTFOLIO 0 8 2
private def values (a b : UInt64) (i : Fin pair.count) : Query Role 8 UInt64 :=
  Query.pure (if i.val == 0 then a else b)

variable (x : Query.Inputs Role)

example : (pair.sum (values 10 20)).eval x = .ok 30 := rfl
example : (pair.sumAtLeast 30 (values 10 20)).eval x = .ok true := rfl
example : (pair.sumAtLeast 31 (values 10 20)).eval x = .ok false := rfl
example : (pair.sumAtLeast 0 (values 0 0)).eval x = .ok true := rfl

example : (pair.sum (values 0xfffffffffffffffe 1)).eval x = .ok 0xffffffffffffffff := rfl
example : (pair.sum (values 0xffffffffffffffff 1)).eval x = .error Err.arithmeticOverflow := rfl
example : (pair.sumAtLeast 0xffffffffffffffff (values 0xffffffffffffffff 1)).eval x =
    .ok true := rfl
example : (legsTable.sumAtLeast 0xffffffffffffffff (l := 8)
    (fun _ => Query.pure 0xffffffffffffffff)).eval x = .ok true := rfl

private def badLast (i : Fin pair.count) : Query Role 8 UInt64 :=
  if i.val == 0 then Query.pure 1 else queryFail 119

example : (pair.sum badLast).eval x = .error 119 := rfl
example : (pair.sumAtLeast 1 badLast).eval x = .error 119 := rfl

private def emptyTable : SlotTable Role := SlotTable.mk' ROLE_PORTFOLIO 0 8 0

example : (emptyTable.sum (l := 8) fun _ => queryFail 119).eval x = .ok 0 := rfl
example : (emptyTable.sumAtLeast 0 (l := 8) fun _ => queryFail 119).eval x = .ok true := rfl
example : (emptyTable.sumAtLeast 1 (l := 8) fun _ => queryFail 119).eval x = .ok false := rfl

end

end LeanSVM.Verify.DslLoopTest

#eval LeanSVM.Verify.Hygiene.auditNamespace "LeanSVM.Verify.DslLoop."
#eval LeanSVM.Verify.Hygiene.auditNamespace "LeanSVM.Verify.DslLoopTest."
#print axioms LeanSVM.Verify.DslLoop.SlotTable.sum_eval
#print axioms LeanSVM.Verify.DslLoop.SlotTable.sumAtLeast_eval
#print axioms LeanSVM.Verify.DslLoopTest.witness_active_margin_sum
