import LeanSVM.Verify.DslSpecN
import LeanSVM.Verify.DslFlatArity
set_option autoImplicit false

namespace LeanSVM.Verify.ArityProof
open LeanSVM LeanSVM.Verify LeanSVM.Verify.DslGenericEntry LeanSVM.Verify.VerifiedHandler
open scoped LeanSVM.Verify.DslFlatArity

namespace Original
@[inline] def slot2 (a0 a1 : AccountView) (i : Fin 2) : AccountView :=
  match i.val with
  | 0 => a0
  | _ => a1

@[inline] def slot3 (a0 a1 a2 : AccountView) (i : Fin 3) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | _ => a2

@[inline] def slot4 (a0 a1 a2 a3 : AccountView) (i : Fin 4) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | 2 => a2
  | _ => a3

@[inline] def slot5 (a0 a1 a2 a3 a4 : AccountView) (i : Fin 5) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | 2 => a2
  | 3 => a3
  | _ => a4

@[inline] def slot6 (a0 a1 a2 a3 a4 a5 : AccountView) (i : Fin 6) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | 2 => a2
  | 3 => a3
  | 4 => a4
  | _ => a5

@[inline] def slot7 (a0 a1 a2 a3 a4 a5 a6 : AccountView) (i : Fin 7) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | 2 => a2
  | 3 => a3
  | 4 => a4
  | 5 => a5
  | _ => a6

@[inline] def slot8 (a0 a1 a2 a3 a4 a5 a6 a7 : AccountView) (i : Fin 8) : AccountView :=
  match i.val with
  | 0 => a0
  | 1 => a1
  | 2 => a2
  | 3 => a3
  | 4 => a4
  | 5 => a5
  | 6 => a6
  | _ => a7

@[inline] def unpack6 {α : Type} (input : Ptr) (dupErr : UInt64 := Err.invalidAccountData)
    (kont : AccountView → AccountView → AccountView → AccountView →
            AccountView → AccountView → ByteSlice → Ptr → SolanaM α) : SolanaM α := do
  let num ← Input.numAccounts input
  SolanaM.require (num >= 6) Err.notEnoughAccountKeys
  let a0 := Input.firstAccount input
  AccountView.requireNonDup a0 dupErr
  let a1 ← AccountView.nextCursor a0
  AccountView.requireNonDup a1 dupErr
  let a2 ← AccountView.nextCursor a1
  AccountView.requireNonDup a2 dupErr
  let a3 ← AccountView.nextCursor a2
  AccountView.requireNonDup a3 dupErr
  let a4 ← AccountView.nextCursor a3
  AccountView.requireNonDup a4 dupErr
  let a5 ← AccountView.nextCursor a4
  AccountView.requireNonDup a5 dupErr
  let cur ← AccountView.nextCursor a5
  let after ← Input.skipAccounts cur (num - 6)
  let ixLen ← rawLoadU64 after
  let ixPtr := after + 8
  kont a0 a1 a2 a3 a4 a5 { ptr := ixPtr, len := ixLen } (ixPtr + ixLen)

/-- Unpack 7 non-duplicate accounts, instruction slice, and program ID in a SINGLE flat CPS frame. -/
@[inline] def unpack7 {α : Type} (input : Ptr) (dupErr : UInt64 := Err.invalidAccountData)
    (kont : AccountView → AccountView → AccountView → AccountView →
            AccountView → AccountView → AccountView → ByteSlice → Ptr → SolanaM α) : SolanaM α := do
  let num ← Input.numAccounts input
  SolanaM.require (num >= 7) Err.notEnoughAccountKeys
  let a0 := Input.firstAccount input
  AccountView.requireNonDup a0 dupErr
  let a1 ← AccountView.nextCursor a0
  AccountView.requireNonDup a1 dupErr
  let a2 ← AccountView.nextCursor a1
  AccountView.requireNonDup a2 dupErr
  let a3 ← AccountView.nextCursor a2
  AccountView.requireNonDup a3 dupErr
  let a4 ← AccountView.nextCursor a3
  AccountView.requireNonDup a4 dupErr
  let a5 ← AccountView.nextCursor a4
  AccountView.requireNonDup a5 dupErr
  let a6 ← AccountView.nextCursor a5
  AccountView.requireNonDup a6 dupErr
  let cur ← AccountView.nextCursor a6
  let after ← Input.skipAccounts cur (num - 7)
  let ixLen ← rawLoadU64 after
  let ixPtr := after + 8
  kont a0 a1 a2 a3 a4 a5 a6 { ptr := ixPtr, len := ixLen } (ixPtr + ixLen)

/-- Unpack 8 non-duplicate accounts, instruction slice, and program ID in a SINGLE flat CPS frame. -/
@[inline] def unpack8 {α : Type} (input : Ptr) (dupErr : UInt64 := Err.invalidAccountData)
    (kont : AccountView → AccountView → AccountView → AccountView →
            AccountView → AccountView → AccountView → AccountView → ByteSlice → Ptr → SolanaM α) :
    SolanaM α := do
  let num ← Input.numAccounts input
  SolanaM.require (num >= 8) Err.notEnoughAccountKeys
  let a0 := Input.firstAccount input
  AccountView.requireNonDup a0 dupErr
  let a1 ← AccountView.nextCursor a0
  AccountView.requireNonDup a1 dupErr
  let a2 ← AccountView.nextCursor a1
  AccountView.requireNonDup a2 dupErr
  let a3 ← AccountView.nextCursor a2
  AccountView.requireNonDup a3 dupErr
  let a4 ← AccountView.nextCursor a3
  AccountView.requireNonDup a4 dupErr
  let a5 ← AccountView.nextCursor a4
  AccountView.requireNonDup a5 dupErr
  let a6 ← AccountView.nextCursor a5
  AccountView.requireNonDup a6 dupErr
  let a7 ← AccountView.nextCursor a6
  AccountView.requireNonDup a7 dupErr
  let cur ← AccountView.nextCursor a7
  let after ← Input.skipAccounts cur (num - 8)
  let ixLen ← rawLoadU64 after
  let ixPtr := after + 8
  kont a0 a1 a2 a3 a4 a5 a6 a7 { ptr := ixPtr, len := ixLen } (ixPtr + ixLen)

end Original
theorem sameSlot2 : @DslEvent.slot2 = @Original.slot2 := rfl
theorem sameSlot3 : @DslEvent.slot3 = @Original.slot3 := rfl
theorem sameSlot4 : @DslEvent.slot4 = @Original.slot4 := rfl
theorem sameSlot5 : @DslEvent.slot5 = @Original.slot5 := rfl
theorem sameSlot6 : @DslSpecN.slot6 = @Original.slot6 := rfl
theorem sameSlot7 : @DslSpecN.slot7 = @Original.slot7 := rfl
theorem sameSlot8 : @DslSpecN.slot8 = @Original.slot8 := rfl
theorem sameUnpack6 : @DslSpecN.unpack6 = @Original.unpack6 := rfl
theorem sameUnpack7 : @DslSpecN.unpack7 = @Original.unpack7 := rfl
theorem sameUnpack8 : @DslSpecN.unpack8 = @Original.unpack8 := rfl

namespace Coverage

/-- error: expected an account count from 1 to 8 -/
#guard_msgs in
declare_flat_arity 0

/-- error: expected an account count from 1 to 8 -/
#guard_msgs in
declare_flat_arity 9 with_unpack

declare_flat_arity 1 with_unpack

theorem strict1 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 1) → SolanaM α) :
    unpack1 input dupErr (fun a0 ix pid =>
      kont (Query.Cursor.fixed (slot1 a0) ix pid)) =
      (parsePrefixStrict 1 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack1 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 1 = 1 from rfl, fin_cases_eq_slot1]

declare_flat_arity 2 with_unpack

theorem strict2 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 2) → SolanaM α) :
    unpack2 input dupErr (fun a0 a1 ix pid =>
      kont (Query.Cursor.fixed (slot2 a0 a1) ix pid)) =
      (parsePrefixStrict 2 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack2 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 2 = 2 from rfl, fin_cases_eq_slot2]

declare_flat_arity 3 with_unpack

theorem strict3 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 3) → SolanaM α) :
    unpack3 input dupErr (fun a0 a1 a2 ix pid =>
      kont (Query.Cursor.fixed (slot3 a0 a1 a2) ix pid)) =
      (parsePrefixStrict 3 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack3 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 3 = 3 from rfl, fin_cases_eq_slot3]

declare_flat_arity 4 with_unpack

theorem strict4 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 4) → SolanaM α) :
    unpack4 input dupErr (fun a0 a1 a2 a3 ix pid =>
      kont (Query.Cursor.fixed (slot4 a0 a1 a2 a3) ix pid)) =
      (parsePrefixStrict 4 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack4 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 4 = 4 from rfl, fin_cases_eq_slot4]

declare_flat_arity 5 with_unpack

theorem strict5 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 5) → SolanaM α) :
    unpack5 input dupErr (fun a0 a1 a2 a3 a4 ix pid =>
      kont (Query.Cursor.fixed (slot5 a0 a1 a2 a3 a4) ix pid)) =
      (parsePrefixStrict 5 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack5 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 5 = 5 from rfl, fin_cases_eq_slot5]

declare_flat_arity 6 with_unpack

theorem strict6 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 6) → SolanaM α) :
    unpack6 input dupErr (fun a0 a1 a2 a3 a4 a5 ix pid =>
      kont (Query.Cursor.fixed (slot6 a0 a1 a2 a3 a4 a5) ix pid)) =
      (parsePrefixStrict 6 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack6 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 6 = 6 from rfl, fin_cases_eq_slot6]

declare_flat_arity 7 with_unpack

theorem strict7 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 7) → SolanaM α) :
    unpack7 input dupErr (fun a0 a1 a2 a3 a4 a5 a6 ix pid =>
      kont (Query.Cursor.fixed (slot7 a0 a1 a2 a3 a4 a5 a6) ix pid)) =
      (parsePrefixStrict 7 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack7 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 7 = 7 from rfl, fin_cases_eq_slot7]

declare_flat_arity 8 with_unpack

theorem strict8 {α : Type} (input : Ptr) (dupErr : UInt64)
    (kont : Query.Cursor (Fin 8) → SolanaM α) :
    unpack8 input dupErr (fun a0 a1 a2 a3 a4 a5 a6 a7 ix pid =>
      kont (Query.Cursor.fixed (slot8 a0 a1 a2 a3 a4 a5 a6 a7) ix pid)) =
      (parsePrefixStrict 8 input dupErr >>= kont) := by
  rw [← withPrefixFlat_eq_parsePrefixStrict]
  unfold unpack8 withPrefixFlat
  dsimp only [parseSlotsFlat]
  simp only [show UInt64.ofNat 8 = 8 from rfl, fin_cases_eq_slot8]

end Coverage
#print axioms sameSlot2
#print axioms sameSlot3
#print axioms sameSlot4
#print axioms sameSlot5
#print axioms sameSlot6
#print axioms sameSlot7
#print axioms sameSlot8
#print axioms sameUnpack6
#print axioms sameUnpack7
#print axioms sameUnpack8
#print axioms Coverage.strict1
#print axioms Coverage.strict2
#print axioms Coverage.strict3
#print axioms Coverage.strict4
#print axioms Coverage.strict5
#print axioms Coverage.strict6
#print axioms Coverage.strict7
#print axioms Coverage.strict8

end LeanSVM.Verify.ArityProof
