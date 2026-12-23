import LeanSVM.Verify.DslSpecN
import LeanSVM.Compiler.CertifyDriver
import Examples.DslCertGate

/- Build this unchanged module against both revisions. The emitted programs are
   data for byte comparison. They are never deployed or executed. -/

set_option autoImplicit false

namespace FlatDispatchTests

open LeanSVM LeanSVM.Verify Examples.DslCertGate

def slot2at0 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot2 input (input + 16) 0) Err.invalidAccountData

def slot2at1 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot2 input (input + 16) 1) Err.invalidAccountData

def slot3at0 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot3 input (input + 16) (input + 32) 0) Err.invalidAccountData

def slot3at2 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot3 input (input + 16) (input + 32) 2) Err.invalidAccountData

def slot4at0 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot4 input (input + 16) (input + 32) (input + 48) 0) Err.invalidAccountData

def slot4at3 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot4 input (input + 16) (input + 32) (input + 48) 3) Err.invalidAccountData

def slot5at0 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot5 input (input + 16) (input + 32) (input + 48) (input + 64) 0) Err.invalidAccountData

def slot5at4 (input : Ptr) : SolanaM Unit :=
  AccountView.requireWritable (DslEvent.slot5 input (input + 16) (input + 32) (input + 48) (input + 64) 4) Err.invalidAccountData

def flat6 (input : Ptr) : SolanaM Unit :=
  DslSpecN.unpack6 input Err.invalidAccountData fun a0 a1 a2 a3 a4 a5 ix _pid => do
    AccountView.requireSigner (DslSpecN.slot6 a0 a1 a2 a3 a4 a5 0) Err.missingRequiredSignature
    AccountView.requireWritable (DslSpecN.slot6 a0 a1 a2 a3 a4 a5 5) Err.invalidAccountData
    SolanaM.require (ix.len == 4) Err.invalidInstructionData

def flat7 (input : Ptr) : SolanaM Unit :=
  DslSpecN.unpack7 input Err.invalidAccountData fun a0 a1 a2 a3 a4 a5 a6 ix _pid => do
    AccountView.requireSigner (DslSpecN.slot7 a0 a1 a2 a3 a4 a5 a6 0) Err.missingRequiredSignature
    AccountView.requireWritable (DslSpecN.slot7 a0 a1 a2 a3 a4 a5 a6 6) Err.invalidAccountData
    SolanaM.require (ix.len == 4) Err.invalidInstructionData

def flat8 (input : Ptr) : SolanaM Unit :=
  DslSpecN.unpack8 input Err.invalidAccountData fun a0 a1 a2 a3 a4 a5 a6 a7 ix _pid => do
    AccountView.requireSigner (DslSpecN.slot8 a0 a1 a2 a3 a4 a5 a6 a7 0) Err.missingRequiredSignature
    AccountView.requireWritable (DslSpecN.slot8 a0 a1 a2 a3 a4 a5 a6 a7 7) Err.invalidAccountData
    SolanaM.require (ix.len == 4) Err.invalidInstructionData

#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for nm in [``slot2at0, ``slot2at1, ``slot3at0, ``slot3at2, ``slot4at0, ``slot4at3,
      ``slot5at0, ``slot5at4, ``flat6, ``flat7, ``flat8, ``dslCertGateEntrypoint] do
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

end FlatDispatchTests
