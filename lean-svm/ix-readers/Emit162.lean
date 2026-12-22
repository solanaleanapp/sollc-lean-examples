import LeanSVM.Verify.DslIxOpt
import LeanSVM.Verify.DslIxSysvar
import LeanSVM.Compiler.CertifyDriver
import Examples.DslCertGate

/- Compile this same module in separate directories against each SDK checkout.
   Check the complete ELF for each entrypoint even if another entrypoint fails. -/

set_option autoImplicit false

namespace ReaderChecks

open LeanSVM LeanSVM.Verify LeanSVM.Verify.DslIxOpt LeanSVM.Verify.DslIxSysvar
open Examples.DslCertGate

def read16 (input : Ptr) : SolanaM Unit := do
  let (_, ix, _) ← Input.parseStrict1 input
  let v ← (IxReader.optU16 1 42).run ix
  SolanaM.require (v == 0x1234) 119

def read32 (input : Ptr) : SolanaM Unit := do
  let (_, ix, _) ← Input.parseStrict1 input
  let v ← (IxReader.optU32 3 42).run ix
  SolanaM.require (v == 0x12345678) 119

def read64 (input : Ptr) : SolanaM Unit := do
  let (_, ix, _) ← Input.parseStrict1 input
  let v ← (IxReader.optU64 7 42).run ix
  SolanaM.require (v == 0x1234567801234567) 119

@[inline] def checkKey (p : Pubkey) : SolanaM Unit := do
  SolanaM.require (p.w0 == 1 && p.w1 == 2 && p.w2 == 3 && p.w3 == 4) 119

def readKey (input : Ptr) : SolanaM Unit := do
  let (_, ix, _) ← Input.parseStrict1 input
  checkKey (← (IxReader.optPubkey 15 Pubkey.zero).run ix)

def query64 (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  let cur : Query.Cursor (Fin 1) := ⟨fun _ => a, ix, pid⟩
  let v ← (ixOptU64 (l := 0) 7 42).run cur
  SolanaM.require (v == 0x1234567801234567) 119

def queryKey (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  let cur : Query.Cursor (Fin 1) := ⟨fun _ => a, ix, pid⟩
  checkKey (← (ixOptPubkey (l := 0) 15 Pubkey.zero).run cur)

def queryByte (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  let cur : Query.Cursor (Fin 1) := ⟨fun _ => a, ix, pid⟩
  let (_, entry) ← (queryIxSysvarCurrentEntry (l := 0) 0 Err.invalidAccountData).run cur
  let b ← (queryIxSysvarDataByte (l := 0) 0 entry 1 Err.invalidInstructionData).run cur
  SolanaM.require (b == 42) 119

def queryWord (input : Ptr) : SolanaM Unit := do
  let (a, ix, pid) ← Input.parseStrict1 input
  let cur : Query.Cursor (Fin 1) := ⟨fun _ => a, ix, pid⟩
  let (_, entry) ← (queryIxSysvarCurrentEntry (l := 0) 0 Err.invalidAccountData).run cur
  let b ← (queryIxSysvarDataWord (l := 0) 0 entry 3 Err.invalidInstructionData).run cur
  SolanaM.require (b == 42) 119

#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for nm in [``read16, ``read32, ``read64, ``readKey, ``query64, ``queryKey, ``queryByte, ``queryWord,
      ``certGateIxSysvar, ``dslCertGateEntrypoint] do
    match LeanSVM.Compiler.compileEntrypointCertifiedStrict env nm with
    | .ok p =>
      unless p.lowerValid && p.optValid && p.refinementValid && p.translationValid &&
          p.lowerEvidence?.isSome && p.heapBytes == 0 do
        Lean.logError m!"{nm}: missing evidence or nonzero heap"
      let dest : System.FilePath := nm.toString ++ ".so"
      if ← dest.pathExists then
        throwError "Refusing to overwrite {dest}"
      IO.FS.writeBinFile dest p.elfBytes
      Lean.logInfo m!"{nm} insns={p.insnCount} elf={p.elfBytes.size} stack={p.stackBytes} heap={p.heapBytes}"
    | .error msg => Lean.logError m!"{nm}: {msg}"

end ReaderChecks
