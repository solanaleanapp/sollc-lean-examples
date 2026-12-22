import LeanSVM.Verify.DslLoop

/-!
Two list sums for a table of account records. Only `UInt64` values occur in the
executable. The unbounded sum occurs in the specification.
-/

set_option autoImplicit false

namespace LeanSVM.Verify.DslLoop.SlotTable

open LeanSVM LeanSVM.Verify

variable {ι : Type} {l : Nat} (t : SlotTable ι)

/-- Add the values in slot order. Reject an overflowing total. -/
@[inline] def sum (read : Fin t.count → Query ι l UInt64) : Query ι l UInt64 :=
  t.foldSlots 0 fun i acc => Query.bind (read i) fun v => (Query.Scalar.add acc v).query

/-- Compare the mathematical sum to a word-sized threshold. Saturation preserves
    every such comparison, including the largest threshold. An error reading a slot
    is still a program error, even after the threshold is met. -/
@[inline] def sumAtLeast (m : UInt64) (read : Fin t.count → Query ι l UInt64) :
    Query ι l Bool :=
  Query.bind (t.foldSlots 0 fun i acc =>
    Query.bind (read i) fun v => (Query.Scalar.satAdd acc v).query) fun total =>
      Query.pure (m <= total)

variable (read : Fin t.count → Query ι l UInt64) {x : Query.Inputs ι}

theorem sum_bounded (hb : ∀ i, (read i).bounded x) :
    (t.sum read).bounded x :=
  t.foldSlots_bounded _ _ x fun i _ => ⟨hb i, fun _ _ => trivial⟩

theorem sumAtLeast_bounded (m : UInt64) (hb : ∀ i, (read i).bounded x) :
    (t.sumAtLeast m read).bounded x :=
  ⟨t.foldSlots_bounded _ _ x fun i _ => ⟨hb i, fun _ _ => trivial⟩, fun _ _ => trivial⟩

private theorem checked_fold {α : Type} (value : α → UInt64) (xs : List α) (acc : UInt64) :
    xs.foldlM (fun a i => (Query.Scalar.add a (value i)).eval) acc =
      if acc.toNat + (xs.map fun i => (value i).toNat).sum < 2 ^ 64 then
        .ok (UInt64.ofNat (acc.toNat + (xs.map fun i => (value i).toNat).sum))
      else .error Err.arithmeticOverflow := by
  induction xs generalizing acc with
  | nil =>
    have ha : acc.toNat < 2 ^ 64 := acc.toNat_lt
    simp [ha]
    rfl
  | cons i is ih =>
    rw [List.foldlM_cons, List.map_cons, List.sum_cons, ← Nat.add_assoc]
    by_cases h : acc.toNat + (value i).toNat < 2 ^ 64
    · have add : (Query.Scalar.add acc (value i)).eval = .ok (acc + value i) := ite_eq_left h
      have fit : (acc + value i).toNat = acc.toNat + (value i).toNat := by
        rw [UInt64.toNat_add, Nat.mod_eq_of_lt h]
      rw [add]
      have rest := ih (acc + value i)
      rw [fit] at rest
      exact rest
    · have err : (Query.Scalar.add acc (value i)).eval = .error Err.arithmeticOverflow :=
        ite_eq_right h
      rw [err, ite_eq_right (by omega)]
      rfl

private theorem saturated_fold {α : Type} (value : α → UInt64) (xs : List α) (acc : UInt64) :
    ∃ r, xs.foldlM (fun a i => (Query.Scalar.satAdd a (value i)).eval) acc = .ok r ∧
      r.toNat = min (acc.toNat + (xs.map fun i => (value i).toNat).sum) (2 ^ 64 - 1) := by
  induction xs generalizing acc with
  | nil =>
    refine ⟨acc, rfl, ?_⟩
    have ha : acc.toNat < 2 ^ 64 := acc.toNat_lt
    simp only [List.map_nil, List.sum_nil, Nat.add_zero]
    omega
  | cons i is ih =>
    let next := if acc.toNat + (value i).toNat < 2 ^ 64 then acc + value i else 0xffffffffffffffff
    have step : (Query.Scalar.satAdd acc (value i)).eval = .ok next := rfl
    obtain ⟨r, hfold, hval⟩ := ih next
    refine ⟨r, ?_, ?_⟩
    · rw [List.foldlM_cons, step]
      exact hfold
    · have capped : next.toNat = min (acc.toNat + (value i).toNat) (2 ^ 64 - 1) := by
        dsimp only [next]
        split
        · rename_i h
          rw [UInt64.toNat_add, Nat.mod_eq_of_lt h]
          omega
        · change 18446744073709551615 = _
          omega
      rw [hval, capped, List.map_cons, List.sum_cons]
      omega

/-- If all reads succeed, the exact sum fits if and only if addition succeeds. -/
theorem sum_eval (v : Fin t.count → UInt64) (hv : ∀ i, (read i).eval x = .ok (v i)) :
    (t.sum read).eval x =
      let n := ((List.finRange t.count).map fun i => (v i).toNat).sum
      if n < 2 ^ 64 then .ok (UInt64.ofNat n) else .error Err.arithmeticOverflow := by
  unfold sum
  rw [t.foldSlots_eval]
  have step : (fun (a : UInt64) i => (Query.bind (read i) fun b =>
      (Query.Scalar.add a b).query).eval x) =
      (fun a i => (Query.Scalar.add a (v i)).eval) := by
    funext a i
    simp only [Query.bind, hv, Bind.bind, Except.bind, Query.Scalar.query]
  rw [step, checked_fold]
  simp

/-- A successful value read at each slot suffices. No bound on the total is required. -/
theorem sumAtLeast_eval (m : UInt64) (v : Fin t.count → UInt64)
    (hv : ∀ i, (read i).eval x = .ok (v i)) :
    (t.sumAtLeast m read).eval x =
      .ok (decide (m.toNat ≤ ((List.finRange t.count).map fun i => (v i).toNat).sum)) := by
  have step : (fun (a : UInt64) i => (Query.bind (read i) fun b =>
      (Query.Scalar.satAdd a b).query).eval x) =
      (fun a i => (Query.Scalar.satAdd a (v i)).eval) := by
    funext a i
    simp only [Query.bind, hv, Bind.bind, Except.bind, Query.Scalar.query]
  obtain ⟨r, hr, hval⟩ := saturated_fold v (List.finRange t.count) 0
  change ((t.foldSlots 0 fun i acc => Query.bind (read i) fun b =>
      (Query.Scalar.satAdd acc b).query).eval x >>= fun total =>
        Except.ok (decide (m ≤ total))) = _
  rw [t.foldSlots_eval, step, hr]
  have hm : m.toNat < 2 ^ 64 := m.toNat_lt
  have cmp : (m ≤ r) ↔ m.toNat ≤ ((List.finRange t.count).map fun i =>
      (v i).toNat).sum := by
    rw [UInt64.le_iff_toNat_le]
    simp only [UInt64.toNat_zero, Nat.zero_add] at hval
    omega
  simp only [Bind.bind, Except.bind, cmp]

end LeanSVM.Verify.DslLoop.SlotTable
