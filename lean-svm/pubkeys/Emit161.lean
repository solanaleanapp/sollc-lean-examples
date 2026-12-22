import LeanSVM.Verify.DslPubkeyQueryTest
import Examples.DslCertGate

set_option autoImplicit false

open LeanSVM.Verify.DslPubkeyQueryTest Examples.DslCertGate

-- Run offline in a fresh output directory for each checkout.
#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for nm in [``initAdminEntry, ``updateCfgEntry, ``certGateIxSysvar, ``dslCertGateEntrypoint] do
    match LeanSVM.Compiler.compileEntrypointCertifiedStrict env nm with
    | .ok res =>
      if !res.lowerValid || res.heapBytes != 0 then
        throwError "Unexpected lowering or heap usage for {nm}"
      let path : System.FilePath := nm.toString ++ ".so"
      if ← path.pathExists then
        throwError "File already exists: {path}"
      IO.FS.writeBinFile path res.elfBytes
      Lean.logInfo m!"{nm} elf={res.elfBytes.size} insns={res.insnCount} stack={res.stackBytes} heap={res.heapBytes}"
    | .error err =>
      throwError "Strict compilation failed for {nm}: {err}"
