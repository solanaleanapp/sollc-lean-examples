import LeanSVM.Verify.DslCpiMintBurn
import LeanSVM.Verify.DslGenericEntry
import LeanSVM.Compiler.CertifyDriver
import LeanSVM.Verify.Hygiene

/-!
Unchanged strict-compiler & behavioral comparison harness for Issue #205.
Compile this identical file against baseline and candidate `DslCpiMintBurn` overlays.
Emitted ELFs are never written to disk, deployed, or executed.
-/
set_option autoImplicit false

namespace LeanSVM.Verify.Issue205Compare

open LeanSVM LeanSVM.Token2022 LeanSVM.Verify LeanSVM.Verify.Query LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.VerifiedHandler LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.DslCpiEffect LeanSVM.Verify.DslCpiMintBurn LeanSVM.Verify.DslGenericEntry

abbrev Slot7 := Fin 7
abbrev sCfg  : Slot7 := ⟨0, by decide⟩
abbrev sUser : Slot7 := ⟨1, by decide⟩
abbrev sProg : Slot7 := ⟨2, by decide⟩
abbrev sSrc  : Slot7 := ⟨3, by decide⟩
abbrev sMint : Slot7 := ⟨4, by decide⟩
abbrev sDst  : Slot7 := ⟨5, by decide⟩
abbrev sAuth : Slot7 := ⟨6, by decide⟩

def specs7 : List (Slot7 × AccountSpec Slot7) :=
  [ (sCfg,  { writable := true, owner := .program, minSize := 16 })
  , (sUser, { writable := true, owner := .program, minSize := 16 }) ]

def readAmt : Query Slot7 8 (UInt64 × UInt64 × UInt64) := do
  let c0 ← Query.word sCfg 0
  let u0 ← Query.word sUser 0
  let amt ← Query.arg 0
  return (c0, u0, amt)

def ixNonZero (x : Query.Inputs Slot7) : Bool :=
  byteArrayReadU64 x.ix 0 != 0

def amtNonZero (_ : UInt64 × UInt64 × UInt64) (amt : UInt64) : Bool :=
  amt != 0

def signerCall (progs : TokenPrograms) :
    SplTransferCall Slot7 (UInt64 × UInt64 × UInt64) UInt64 where
  tokProg  := sProg
  src      := sSrc
  mint     := sMint
  dst      := sDst
  auth     := .signer sAuth
  amount   := fun _ amt => amt
  decimals := fun _ => 6
  programs := progs

def pdaCall (progs : TokenPrograms) :
    SplTransferCall Slot7 (UInt64 × UInt64 × UInt64) UInt64 where
  tokProg  := sProg
  src      := sSrc
  mint     := sMint
  dst      := sDst
  auth     := .pda sAuth 0x5641554C sCfg (fun _ => 254)
  amount   := fun _ amt => amt
  decimals := fun _ => 6
  programs := progs

def mkHandler (eff : CpiEffect Slot7 (UInt64 × UInt64 × UInt64) UInt64) :
    VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 where
  first := sCfg
  second := sUser
  specs := specs7
  distinct := [(sCfg, sUser)]
  read := readAmt
  compute := fun a _ => Scalar.pure a.2.2
  fields₁ := fun a _ amt => Writes.put 0 (a.1 + amt) Writes.nil
  fields₂ := fun a _ amt => Writes.put 0 (a.2.1 + amt) Writes.nil
  effect := whenCpiEffect amtNonZero ixNonZero eff

def hSplSigner : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer (signerCall .tokenOr2022))

def hSplPda : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer (pdaCall .tokenOr2022))

def hSplSignerClassic : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer (signerCall .classic))

def hT22SignerNoKyc : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer2022 (signerCall .tokenOr2022) false)

def hT22PdaKyc : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer2022 (pdaCall .tokenOr2022) true)

def hT22SignerClassic : VerifiedCpiEffectHandler Slot7 8 (UInt64 × UInt64 × UInt64) UInt64 :=
  mkHandler (.splTransfer2022 (signerCall .classic) false)

def entrySplSigner (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hSplSigner, mkHandler, signerCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransferCalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hSplSigner.entry noClock Err.invalidAccountData input)

def entrySplPda (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hSplPda, mkHandler, pdaCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransferCalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hSplPda.entry noClock Err.invalidAccountData input)

def entrySplSignerClassic (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hSplSignerClassic, mkHandler, signerCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransferCalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hSplSignerClassic.entry noClock Err.invalidAccountData input)

def entryT22SignerNoKyc (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hT22SignerNoKyc, mkHandler, signerCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransfer2022CalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hT22SignerNoKyc.entry noClock Err.invalidAccountData input)

def entryT22PdaKyc (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hT22PdaKyc, mkHandler, pdaCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransfer2022CalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hT22PdaKyc.entry noClock Err.invalidAccountData input)

def entryT22SignerClassic (input : Ptr) : SolanaM Unit :=
  unroll_entry
    [hT22SignerClassic, mkHandler, signerCall, amtNonZero, whenCpiEffect, whenCalleeSpec,
     splTransfer2022CalleeSpec, CpiEffect.toAfter, requirePubkeyEq,
     sCfg, sUser, sProg, sSrc, sMint, sDst, sAuth]
    (hT22SignerClassic.entry noClock Err.invalidAccountData input)

/-! ### Concrete Runtime `#guard` Suite (Both Token Types, `allowKyc`, Errors, Skip, Order) -/

private def slotAddr (i : Slot7) : AccountView := 0x400000008 + UInt64.ofNat i.val * 10336
private def testCur : Query.Cursor Slot7 :=
  { slot := slotAddr, ix := ⟨0x400020000, 0⟩, pid := 0x400020100 }
private def otherProg : Pubkey := ⟨9, 9, 9, 9⟩

private def putBytes (m : UInt64 → UInt8) (p : UInt64) (bs : List UInt8) : UInt64 → UInt8 :=
  fun x =>
    if p ≤ x ∧ x < p + UInt64.ofNat bs.length then bs[(x - p).toNat]! else m x

private def putU64 (m : UInt64 → UInt8) (p v : UInt64) : UInt64 → UInt8 :=
  putBytes m p (u64ToLeBytes v)

/-- Build a state with `prog` in `sProg`, optional valid 165B token accounts in `sSrc`/`sDst`
    owned by `acctOwner`, and an 82B mint in `sMint` owned by `mintOwner` with `decimals = 6`,
    initialized = 1, and `freezeOpt` (`0` or `1` for KYC freeze authority). -/
private def mkState (prog acctOwner mintOwner : Pubkey) (freezeOpt : UInt32 := 0) : SvmState :=
  let m0 : UInt64 → UInt8 := fun _ => 0
  let m1 := (List.finRange 7).foldl
    (fun m i => putBytes m (slotAddr i + 8) (pubkeyToBytes ⟨100 + UInt64.ofNat i.val, 1, 1, 1⟩)) m0
  let m2 := putBytes m1 (slotAddr sProg + 8) (pubkeyToBytes prog)
  let m3 := putBytes m2 (slotAddr sAuth + 8)
    (pdaDerive (pda3SeedsBytes 0x5641554C ⟨100, 1, 1, 1⟩ 254) (List.replicate 32 0))
  -- Writable + signer flags on all slots
  let m4 := fun x =>
    if (List.finRange 7).any (fun i => x == slotAddr i + 1 || x == slotAddr i + 2) then 1 else m3 x
  -- sSrc & sDst: owner = acctOwner, dataLen = 165
  let m5 := putBytes m4 (slotAddr sSrc + 40) (pubkeyToBytes acctOwner)
  let m6 := putU64 m5 (slotAddr sSrc + ABI.accDataLenOffset) BASE_ACCOUNT_SIZE
  let m7 := putBytes m6 (slotAddr sDst + 40) (pubkeyToBytes acctOwner)
  let m8 := putU64 m7 (slotAddr sDst + ABI.accDataLenOffset) BASE_ACCOUNT_SIZE
  -- sMint: owner = mintOwner, dataLen = 82, decimals (44) = 6, initialized (45) = 1, freezeOpt (46)
  let m9 := putBytes m8 (slotAddr sMint + 40) (pubkeyToBytes mintOwner)
  let m10 := putU64 m9 (slotAddr sMint + ABI.accDataLenOffset) BASE_MINT_SIZE
  let dpMint := AccountView.dataPtr (slotAddr sMint)
  let m11 := putBytes m10 (dpMint + 44) [6, 1]
  let m12 := putBytes m11 (dpMint + 46) (u32ToLeBytes freezeOpt)
  { (SvmState.empty : SvmState) with
    mem := m12, stackSp := STACK_MEM_HI, cpiHandler := fun m _ => (0, m) }

private def runRes (eff : CpiEffect Slot7 (UInt64 × UInt64 × UInt64) UInt64)
    (amt : UInt64) (st : SvmState) : UInt64 × Nat :=
  match eff.toAfter (0, 0, amt) 0 amt testCur st with
  | .ok _ t => (0, t.cpiTrace.length)
  | .err e t => (e, t.cpiTrace.length)

-- SPL Token (signer & PDA, .tokenOr2022 & .classic):
-- valid SPL -> ok (1 CPI); skip amt=0 -> ok (0 CPI); Token-2022 or other -> Err.incorrectProgramId (0 CPI)
#guard runRes hSplSigner.effect 5 (mkState splTokenProgId splTokenProgId splTokenProgId) == (0, 1)
#guard runRes hSplSigner.effect 0 (mkState splTokenProgId splTokenProgId splTokenProgId) == (0, 0)
#guard runRes hSplSigner.effect 5 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId) == (Err.incorrectProgramId, 0)
#guard runRes hSplSigner.effect 0 (mkState otherProg otherProg otherProg) == (Err.incorrectProgramId, 0)
#guard runRes hSplPda.effect 5 (mkState splTokenProgId splTokenProgId splTokenProgId) == (0, 1)
#guard runRes hSplPda.effect 0 (mkState splTokenProgId splTokenProgId splTokenProgId) == (0, 0)
#guard runRes hSplPda.effect 5 (mkState otherProg otherProg otherProg) == (Err.incorrectProgramId, 0)
#guard runRes hSplSignerClassic.effect 5 (mkState splTokenProgId splTokenProgId splTokenProgId) == (0, 1)

-- Token-2022 (allowKyc = false vs true, .tokenOr2022 vs .classic, errors & order):
#guard runRes hT22SignerNoKyc.effect 5 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 0) == (0, 1)
#guard runRes hT22SignerNoKyc.effect 0 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 0) == (0, 0)
-- allowKyc = false rejects freeze authority (Err.invalidArgument); allowKyc = true accepts it!
#guard runRes hT22SignerNoKyc.effect 5 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 1) == (Err.invalidArgument, 0)
#guard runRes hT22PdaKyc.effect 5 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 1) == (0, 1)
#guard runRes hT22PdaKyc.effect 0 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 1) == (0, 0)
-- Wrong program ID rejected before account checks even when amt=0
#guard runRes hT22SignerNoKyc.effect 5 (mkState splTokenProgId splTokenProgId splTokenProgId 0) == (Err.incorrectProgramId, 0)
#guard runRes hT22SignerNoKyc.effect 0 (mkState otherProg otherProg otherProg 0) == (Err.incorrectProgramId, 0)
-- Wrong account owner returns Err.illegalOwner before mint check / CPI
#guard runRes hT22SignerNoKyc.effect 5 (mkState splToken2022ProgId otherProg splToken2022ProgId 0) == (Err.illegalOwner, 0)
-- Token-2022 with call.programs = .classic:
--   wrong account owner STILL fails with Err.illegalOwner first (order preserved!);
--   valid accounts/mint fail with Err.incorrectProgramId (0 CPI);
--   amt = 0 skips with (0, 0).
#guard runRes hT22SignerClassic.effect 5 (mkState splToken2022ProgId otherProg splToken2022ProgId 0) == (Err.illegalOwner, 0)
#guard runRes hT22SignerClassic.effect 5 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 0) == (Err.incorrectProgramId, 0)
#guard runRes hT22SignerClassic.effect 0 (mkState splToken2022ProgId splToken2022ProgId splToken2022ProgId 0) == (0, 0)

-- Strict compiler certification on all 6 conditional transfer callers:
#eval show Lean.Elab.Command.CommandElabM Unit from do
  let env ← Lean.getEnv
  for nm in [``entrySplSigner, ``entrySplPda, ``entrySplSignerClassic,
      ``entryT22SignerNoKyc, ``entryT22PdaKyc, ``entryT22SignerClassic] do
    match LeanSVM.Compiler.compileEntrypointCertifiedStrict env nm with
    | .ok p =>
      unless p.lowerValid && p.optValid && p.refinementValid && p.translationValid &&
          p.lowerEvidence?.isSome && p.heapBytes == 0 do
        throwError "{nm}: strict certification failed (lower={p.lowerValid} opt={p.optValid} ref={p.refinementValid} trans={p.translationValid} ev={p.lowerEvidence?.isSome} heap={p.heapBytes})"
      Lean.logInfo m!"[COMPARE205] {nm} insns={p.insnCount} elf={p.elfBytes.size} stack={p.stackBytes} heap={p.heapBytes} lower={p.lowerValid} opt={p.optValid} ref={p.refinementValid} trans={p.translationValid}"
    | .error msg =>
      throwError "{nm}: compileEntrypointCertifiedStrict failed: {msg}"

#eval LeanSVM.Verify.Hygiene.auditNamespace "LeanSVM.Verify.Issue205Compare."

end LeanSVM.Verify.Issue205Compare
