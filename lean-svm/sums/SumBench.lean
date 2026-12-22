import SumStrict
import LeanSVM.SBPF.V3Machine

/-!
Compare the certified programs on the same eight-word account, serialized by Verify.World.
The handwritten controls use a counted loop with eight reads. The numerical reference uses
Nat and a comparison, independently of either word-level implementation.
-/

set_option autoImplicit false

namespace WordChecks.Bench

open LeanSVM LeanSVM.Verify LeanSVM.SBPF LeanSVM.SBPF.V3Machine
open LeanSVM.SBPF.RequisiteVerifier

def exactLoop (cursor : Ptr) (left acc : UInt64) : SolanaM UInt64 := do
  if h : left = 0 then return acc
  else
    let w ← loadU64 cursor
    let next ← checkedAdd64 acc w
    exactLoop (cursor + 8) (left - 1) next
termination_by left.toNat
decreasing_by
  have nz : left.toNat ≠ 0 := fun hz => h (UInt64.toNat_inj.mp (by rw [hz]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (left - 1).toNat < left.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

def thresholdLoop (cursor : Ptr) (left acc : UInt64) : SolanaM UInt64 := do
  if h : left = 0 then return acc
  else
    let w ← loadU64 cursor
    let next := acc + w
    thresholdLoop (cursor + 8) (left - 1) (if next >= acc then next else 0xffffffffffffffff)
termination_by left.toNat
decreasing_by
  have nz : left.toNat ≠ 0 := fun hz => h (UInt64.toNat_inj.mp (by rw [hz]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (left - 1).toNat < left.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

def handExact (input : Ptr) : SolanaM Unit := do
  let (a, ix, _) ← Input.parseStrict1 input
  SolanaM.require ((← AccountView.dataLen a) >= 64) Err.invalidAccountData
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let m ← loadU64 ix.ptr 0
  let got ← exactLoop (AccountView.dataPtr a) 8 0
  SolanaM.require (got == m) 119

def handThreshold (input : Ptr) : SolanaM Unit := do
  let (a, ix, _) ← Input.parseStrict1 input
  SolanaM.require ((← AccountView.dataLen a) >= 64) Err.invalidAccountData
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let m ← loadU64 ix.ptr 0
  let got ← thresholdLoop (AccountView.dataPtr a) 8 0
  SolanaM.require (m ≤ got) 119

private structure Scenario where
  name : String
  words : List UInt64
  target : UInt64

private def casesToRun : List Scenario :=
  let top : UInt64 := 0xffffffffffffffff
  [⟨"zero", List.replicate 8 0, 0⟩,
   ⟨"equal", [1,2,3,4,5,6,7,8], 36⟩,
   ⟨"above", [1,2,3,4,5,6,7,8], 35⟩,
   ⟨"below", [1,2,3,4,5,6,7,8], 37⟩,
   ⟨"limit", [top-1,0,0,0,0,0,0,1], top⟩,
   ⟨"early", [top,1,0,0,0,0,0,0], top⟩,
   ⟨"last", [top,0,0,0,0,0,0,1], top⟩,
   ⟨"repeat", List.replicate 8 top, top⟩,
   ⟨"short", List.replicate 7 0, 0⟩]

private def expected (s : Scenario) (threshold : Bool) : UInt64 :=
  let n := (s.words.map UInt64.toNat).sum
  if s.words.length < 8 then Err.invalidAccountData
  else if threshold then if s.target.toNat ≤ n then 0 else 119
  else if n ≥ 2^64 then Err.arithmeticOverflow
  else if n = s.target.toNat then 0 else 119

private def initial (s : Scenario) : V3MachineState :=
  let key : Pubkey := ⟨1,2,3,4⟩
  let pid : Pubkey := ⟨5,6,7,8⟩
  let data := ByteArray.mk (s.words.flatMap LeanSVM.Verify.u64ToLeBytes).toArray
  let c : Chain :=
    { accts := fun k => some { key := k, owner := pid, lamports := 1000000, data := data }
      keysConsistent := by intro k a h; cases h; rfl }
  let ix := ByteArray.mk (LeanSVM.Verify.u64ToLeBytes s.target).toArray
  let state := serializeTx c [⟨key, false⟩] [] ix pid
  { pc := 0, cuRemaining := 4096, status := .running, frames := [], host := state.toMeta
    regs := fun r => if r == .r1 then ACC_MEM_LO else if r == .r10 then 0x200001000 else 0
    mem := state.mem, regions := defaultRegions 0 0 0x200000000 262144 0x300000000 0 ACC_MEM_LO 16384
    rodataBase := 0, textBase := 0 }

#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for (name, threshold) in [(``exactEntry, false), (``handExact, false),
      (``thresholdEntry, true), (``handThreshold, true)] do
    let .ok p := LeanSVM.Compiler.compileEntrypointCertifiedStrict env name
      | throwError "{name} failed strict compilation"
    unless p.lowerValid && p.optValid && p.refinementValid && p.translationValid &&
        p.lowerEvidence?.isSome && p.heapBytes == 0 && p.rodataBytes == 0 do
      throwError "{name} did not meet the compilation checks"
    let .ok asm := assemble p.insns | throwError "{name} assembly error"
    unless asm.bytes == p.elfBytes.extract 120 (120 + p.textBytes) do
      throwError "{name} text differs from the certified image"
    let .ok () := verifyProgram asm.bytes | throwError "{name} rejected by VM verifier"
    let mut prices := #[]
    for c in casesToRun do
      let vs := initial c
      let result := v3MachineRun asm.bytes 4096 vs
      let target := expected c threshold
      unless result.status == .halted && result.regs .r0 == target do
        throwError "{name}/{c.name} expected {target}, got {result.regs .r0}, {repr result.status}"
      prices := prices.push (vs.cuRemaining - result.cuRemaining)
    Lean.logInfo m!"{name}, {p.insnCount} insns, {p.heapBytes} heap bytes, CU by case {prices}"

end WordChecks.Bench
