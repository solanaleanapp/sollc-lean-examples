import LeanSVM.Verify.DslIxOpt
import LeanSVM.Verify.DslIxSysvar

/- Compatibility checks generated from 708eca6ee30aa72c0cf1cba40360d3e2231413c6. -/
set_option autoImplicit false

namespace Compatibility162

open LeanSVM LeanSVM.Verify LeanSVM.Verify.Query LeanSVM.Verify.DslPubkeyQuery
open LeanSVM.Verify.DslIxOpt LeanSVM.Verify.DslIxSysvar

variable {ι : Type} {l : Nat}

private def baseline_ixOptU64 (off default : UInt64) : Query ι l UInt64 :=
  Query.ixLen >>= fun len =>
    Query.branch (off <= off + 8 && off + 8 <= len)
      (Query.argAt off)
      (Pure.pure default)

theorem ixOptU64_eq (off default : UInt64) :
    ixOptU64 (ι := ι) (l := l) off default = baseline_ixOptU64 off default := rfl

private def baseline_ixOptPubkey (off : UInt64) (default : Pubkey) : Query ι l Pubkey :=
  Query.ixLen >>= fun len =>
    Query.branch (off <= off + 32 && off + 32 <= len)
      (argPubkeyAt off)
      (Pure.pure default)

theorem ixOptPubkey_eq (off : UInt64) (default : Pubkey) :
    ixOptPubkey (ι := ι) (l := l) off default = baseline_ixOptPubkey off default := rfl

private def baseline_queryIxSysvarDataByte (i : ι) (e : IxSysvarEntry) (relOff : UInt64)
    (err : UInt64 := Err.invalidInstructionData) : Query ι l UInt8 := do
  let sz ← Query.size i
  Query.check (relOff < e.dataLen.toUInt64 && e.dataOff <= e.dataOff + relOff &&
    e.dataOff + relOff + 1 <= sz && e.dataOff + relOff < e.dataOff + relOff + 1) err
  Query.byte i (e.dataOff + relOff)

theorem queryIxSysvarDataByte_eq (i : ι) (e : IxSysvarEntry) (relOff : UInt64)
    (err : UInt64) :
    queryIxSysvarDataByte (ι := ι) (l := l) i e relOff err = baseline_queryIxSysvarDataByte i e relOff err := rfl

private def baseline_queryIxSysvarDataWord (i : ι) (e : IxSysvarEntry) (relOff : UInt64)
    (err : UInt64 := Err.invalidInstructionData) : Query ι l UInt64 := do
  let sz ← Query.size i
  Query.check (relOff + 8 <= e.dataLen.toUInt64 && relOff <= relOff + 8 &&
    e.dataOff <= e.dataOff + relOff && e.dataOff + relOff + 8 <= sz &&
    e.dataOff + relOff < e.dataOff + relOff + 8) err
  Query.word i (e.dataOff + relOff)

theorem queryIxSysvarDataWord_eq (i : ι) (e : IxSysvarEntry) (relOff : UInt64)
    (err : UInt64) :
    queryIxSysvarDataWord (ι := ι) (l := l) i e relOff err = baseline_queryIxSysvarDataWord i e relOff err := rfl

theorem U16_run (off : UInt64) (default : UInt16) :
    (IxReader.optU16 off default).run =
    (fun sl =>
      if off <= off + 2 && off + 2 <= sl.len then do
        let b0 ← loadU8 sl.ptr off
        let b1 ← loadU8 sl.ptr (off + 1)
        Pure.pure (b0.toUInt16 ||| (b1.toUInt16 <<< 8))
      else Pure.pure default) := rfl

theorem U16_eval (off : UInt64) (default : UInt16) :
    (IxReader.optU16 off default).eval =
    (fun ix => .ok (if off.toNat + 2 ≤ ix.size then
       (byteArrayRead ix off.toNat).toUInt16 ||| ((byteArrayRead ix (off.toNat + 1)).toUInt16 <<< 8)
     else default)) := rfl

theorem U32_run (off : UInt64) (default : UInt32) :
    (IxReader.optU32 off default).run =
    (fun sl => if off <= off + 4 && off + 4 <= sl.len then loadU32 sl.ptr off else Pure.pure default) := rfl

theorem U32_eval (off : UInt64) (default : UInt32) :
    (IxReader.optU32 off default).eval =
    (fun ix => .ok (if off.toNat + 4 ≤ ix.size then byteArrayReadU32 ix off.toNat else default)) := rfl

theorem U64_run (off default : UInt64) :
    (IxReader.optU64 off default).run =
    (fun sl => if off <= off + 8 && off + 8 <= sl.len then loadU64 sl.ptr off else Pure.pure default) := rfl

theorem U64_eval (off default : UInt64) :
    (IxReader.optU64 off default).eval =
    (fun ix => .ok (if off.toNat + 8 ≤ ix.size then byteArrayReadU64 ix off.toNat else default)) := rfl

theorem Pubkey_run (off : UInt64) (default : Pubkey) :
    (IxReader.optPubkey off default).run =
    (fun sl =>
      if off <= off + 32 && off + 32 <= sl.len then do
        let w0 ← loadU64 sl.ptr off
        let w1 ← loadU64 sl.ptr (off + 8)
        let w2 ← loadU64 sl.ptr (off + 16)
        let w3 ← loadU64 sl.ptr (off + 24)
        Pure.pure ⟨w0, w1, w2, w3⟩
      else Pure.pure default) := rfl

theorem Pubkey_eval (off : UInt64) (default : Pubkey) :
    (IxReader.optPubkey off default).eval =
    (fun ix => .ok (if off.toNat + 32 ≤ ix.size then byteArrayReadPubkey ix off.toNat else default)) := rfl

end Compatibility162

#eval LeanSVM.Verify.Hygiene.auditNamespace "Compatibility162."
