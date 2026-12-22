/-
The RPC orders proofs by the signers in the transaction message.
This file models the pairing step after a verifier supplies Boolean results.
It does not model the signature algorithms, the key registry or consensus.
-/
import Std
set_option autoImplicit false

namespace SignerOrder

structure Checked (α : Type) where
  address : α
  ed25519 : Bool
  mlDsa44 : Bool
deriving Repr, DecidableEq

variable {α : Type} [DecidableEq α]

def passes (p : Checked α) : Bool := p.ed25519 && p.mlDsa44

/-- Only matching positions can advance, and both lists must end together. -/
def pair : List α → List (Checked α) → Bool
  | [], [] => true
  | a :: as, p :: ps => decide (a = p.address) && passes p && pair as ps
  | _, _ => false

/-- The model also rejects an empty signer set or repeated required signer. -/
def accepts (required : List α) (proofs : List (Checked α)) : Bool :=
  !required.isEmpty && decide required.Nodup && pair required proofs

theorem pair_iff (required : List α) (proofs : List (Checked α)) :
    pair required proofs = true ↔
    required = proofs.map Checked.address ∧ ∀ p ∈ proofs, passes p = true := by
  induction required generalizing proofs with
  | nil => cases proofs <;> simp [pair]
  | cons a as ih =>
    cases proofs with
    | nil => simp [pair]
    | cons p ps =>
      simp only [pair, Bool.and_eq_true, decide_eq_true_eq, ih, List.map_cons,
        List.cons.injEq, List.forall_mem_cons]
      exact ⟨fun ⟨⟨eq, ok⟩, tail, all⟩ => ⟨⟨eq, tail⟩, ok, all⟩,
        fun ⟨⟨eq, tail⟩, ok, all⟩ => ⟨⟨eq, ok⟩, tail, all⟩⟩

theorem accepts_iff (required : List α) (proofs : List (Checked α)) :
    accepts required proofs = true ↔
      required ≠ [] ∧ required.Nodup ∧ required = proofs.map Checked.address ∧
      ∀ p ∈ proofs, p.ed25519 = true ∧ p.mlDsa44 = true := by
  simp [accepts, pair_iff, passes, and_assoc]

theorem exact_count {required : List α} {proofs : List (Checked α)}
    (h : accepts required proofs = true) : required.length = proofs.length := by
  have same := ((accepts_iff required proofs).mp h).2.2.1
  rw [same, List.length_map]

private def good (s : Nat) : Checked Nat := ⟨s, true, true⟩

example : accepts [7, 12] [good 7, good 12] = true := by decide
example : accepts [7, 12] [good 12, good 7] = false := by decide
example : accepts [7, 12] [good 7] = false := by decide
example : accepts [7] [good 7, good 12] = false := by decide
example : accepts [7, 7] [good 7, good 7] = false := by decide
example : accepts [7] [⟨7, true, false⟩] = false := by decide
example : accepts [7] [⟨7, false, true⟩] = false := by decide
example : accepts ([] : List Nat) [] = false := by decide

#print axioms pair_iff
#print axioms accepts_iff
#print axioms exact_count

end SignerOrder
