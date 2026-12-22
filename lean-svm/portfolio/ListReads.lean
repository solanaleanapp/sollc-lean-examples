import LeanSVM.Verify.DslLoop
import LeanSVM.Verify.DslTrailAndMatcher

/-!
Read-only list specifications for two existing Lean-SVM execution paths.
The rows and projections occur in proofs only. Neither executable traverses
a second list or allocates rows to compute its result.
-/

set_option autoImplicit false

namespace ListReads

open LeanSVM LeanSVM.Verify LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.DslLoop LeanSVM.Verify.DslTrailAndMatcher

section Slots

variable {ι α β : Type} {l : Nat} {x : Query.Inputs ι} {p : Query.Cursor ι} {s : SvmState}

/-- The program supplies the decoded record it wants to reason about. -/
def rows (table : SlotTable ι) (read : Fin table.count → α) : List α :=
  (List.finRange table.count).map read

/-- A pointer-free meaning suitable for an audited promise. -/
theorem all_eval_iff (table : SlotTable ι) (read : Fin table.count → α) (test : α → Bool)
    (q : Fin table.count → Query ι l Bool) (err : UInt64)
    (he : ∀ i, (q i).eval x = .ok (test (read i))) :
    (table.allSlotsPred q err).eval x = .ok () ↔
      ∀ a ∈ rows table read, test a = true := by
  rw [table.allSlotsPred_eval_ok_iff q err (fun i => test (read i)) x he]
  constructor
  · intro hh a ha
    obtain ⟨i, _, rfl⟩ := List.mem_map.mp ha
    exact hh i
  · exact fun hh i => hh _ (List.mem_map.mpr ⟨i, List.mem_finRange i, rfl⟩)

/-- The check succeeds exactly when every logical record passes. -/
theorem all_iff (table : SlotTable ι) (read : Fin table.count → α) (test : α → Bool)
    (q : Fin table.count → Query ι l Bool) (err : UInt64)
    (hd : Query.Decodes l x p s) (hb : ∀ i, (q i).bounded x)
    (he : ∀ i, (q i).eval x = .ok (test (read i))) :
    (table.allSlotsPred q err).run p s = .ok () s ↔
      ∀ a ∈ rows table read, test a = true := by
  rw [(table.allSlotsPred q err).valid hd (table.allSlotsPred_bounded q err x hb)]
  rw [← all_eval_iff table read test q err he]
  cases (table.allSlotsPred q err).eval x with
  | error e => simp [Query.result]
  | ok a => cases a; simp [Query.result]

/-- Keep the error and the fold order, including the step that first overflows. -/
theorem fold_eq (table : SlotTable ι) (read : Fin table.count → α)
    (step : β → α → Except UInt64 β) (init : β)
    (q : Fin table.count → β → Query ι l β)
    (hd : Query.Decodes l x p s) (hb : ∀ i b, (q i b).bounded x)
    (he : ∀ i b, (q i b).eval x = step b (read i)) :
    (table.foldSlots init q).run p s = Query.result s ((rows table read).foldlM step init) := by
  rw [table.foldSlots_valid init q hd hb]
  unfold rows
  congr 1
  simp only [he]
  induction (List.finRange table.count) generalizing init with
  | nil => rfl
  | cons i rest ih =>
    simp only [List.map_cons, List.foldlM_cons]
    cases step init (read i) with
    | error e => rfl
    | ok next => exact ih next

end Slots

section Trail

variable {α : Type} {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec} {ixLen : UInt64}

/-- `offset` stays fixed while `seen` advances. The result index is relative
to the original trail, even if the first full record is preceded by duplicates. -/
private theorem find_go (hv : ValidSerializedInput s input specs ixLen)
    (offset : Nat) (pred : TrailPred) (test : α → Bool) :
    ∀ (xs : List α) (seen : Nat) (r : UInt64), r.toNat = xs.length →
      ∀ (hb : offset + seen + xs.length ≤ specs.length),
      (∀ j : Nat, ∀ hj : j < xs.length,
        pred.eval (specs[offset + seen + j]'(by omega)) s.mem
          (nthCursorAt input specs (offset + seen + j)) = test (xs[j]'hj)) →
      findInTrail (nthCursorAt input specs (offset + seen)) r pred.run s =
        .ok ((List.findIdx?.go test xs seen).map fun j => nthCursorAt input specs (offset + j)) s
  | [], _, r, hr, _, _ => by
    obtain rfl : r = 0 := UInt64.toNat_inj.mp hr
    rw [findInTrail.eq_def]
    rfl
  | a :: rest, seen, r, hr, hb, hp => by
    simp only [List.length_cons] at hr hb
    have hne : r ≠ 0 := by intro hz; simp [hz] at hr
    have hsub : (r - 1).toNat = rest.length := by
      have h1 : (1 : UInt64).toNat = 1 := rfl
      rw [UInt64.toNat_sub_of_le r 1 (UInt64.le_iff_toNat_le.mpr (by omega)), h1]
      omega
    have hi : offset + seen < specs.length := by omega
    have hhead : pred.eval (specs[offset + seen]'hi) s.mem
        (nthCursorAt input specs (offset + seen)) = test a := hp 0 (by simp)
    rw [findInTrail.eq_def]
    simp only [hne, ↓reduceDIte, Bind.bind, SolanaM.bind, pred.valid hi hv, hhead, List.findIdx?.go]
    cases test a with
    | true => rfl
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, SolanaM.bind, hv.nextCursor_at hi]
      apply find_go hv offset pred test rest (seen + 1) (r - 1) hsub (by omega)
      intro j hj
      have ht := hp (j + 1) (by simp [hj])
      have hcons : (a :: rest)[j + 1]'(by simp [hj]) = rest[j] := rfl
      rw [hcons] at ht
      simpa only [Nat.add_assoc, Nat.add_comm 1 j] using ht

/-- Total result and unchanged state. Missing keys produce `none`. No premise
assumes the program already succeeded or that a matching record exists. -/
theorem find_eq (hv : ValidSerializedInput s input specs ixLen)
    (pred : TrailPred) (test : α → Bool) (xs : List α) {offset : Nat} {r : UInt64}
    (hr : r.toNat = xs.length) (hb : offset + xs.length ≤ specs.length)
    (he : ∀ j : Nat, ∀ hj : j < xs.length,
      pred.eval (specs[offset + j]'(by omega)) s.mem
        (nthCursorAt input specs (offset + j)) = test (xs[j]'hj)) :
    trailFind pred ⟨nthCursorAt input specs offset, r⟩ s =
      .ok ((xs.findIdx? test).map fun j => nthCursorAt input specs (offset + j)) s :=
  find_go hv offset pred test xs 0 r hr hb he

end Trail

end ListReads
