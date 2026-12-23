import LeanSVM.Svm.Checker
import LeanSVM.Verify.DslCpiMintBurn

/-!
Verify that `Checker.collectAuditErrors` accepts `whenCpiEffect` on `.splTransfer` and
`.splTransfer2022` (both `allowKyc = false` and `true`) while continuing to reject direct
`SplTransferCall.send`.
-/
set_option autoImplicit false

namespace LeanSVM.Svm.Checker205Test

open LeanSVM LeanSVM.Verify LeanSVM.Verify.Query LeanSVM.Verify.VerifiedCpiHandler
  LeanSVM.Verify.DslCpiEffect LeanSVM.Verify.DslCpiMintBurn

namespace Program

def Impl.transfer : SplTransferCall (Fin 7) UInt64 UInt64 where
  tokProg := 2
  src := 3
  mint := 4
  dst := 5
  auth := .pda 6 1 0 fun _ => 255
  amount := fun _ amount => amount
  decimals := fun _ => 6

@[reducible] def Impl.mkH (eff : CpiEffect (Fin 7) UInt64 UInt64) :
    VerifiedCpiEffectHandler (Fin 7) 8 UInt64 UInt64 where
  first := 0
  second := 1
  specs := []
  distinct := [(0, 1)]
  read := Query.arg 0
  compute := fun amount _ => Scalar.pure amount
  fields₁ := fun _ _ _ => .nil
  fields₂ := fun _ _ _ => .nil
  effect := eff

def Impl.whenSpl := Impl.mkH (whenCpiEffect (fun _ a => a != 0) (fun _ => true) (.splTransfer Impl.transfer))
def Impl.whenT22NoKyc := Impl.mkH (whenCpiEffect (fun _ a => a != 0) (fun _ => true) (.splTransfer2022 Impl.transfer false))
def Impl.whenT22Kyc := Impl.mkH (whenCpiEffect (fun _ a => a != 0) (fun _ => true) (.splTransfer2022 Impl.transfer true))
def Impl.directSend : VerifiedCpiHandler2 (Fin 7) 8 UInt64 UInt64 where
  first := 0
  second := 1
  specs := []
  distinct := [(0, 1)]
  read := Query.arg 0
  compute := fun amount _ => Scalar.pure amount
  fields₁ := fun _ _ _ => .nil
  fields₂ := fun _ _ _ => .nil
  after := fun a _ b cur => Impl.transfer.send a b cur

def Audit.FirstSlots : Prop :=
  Impl.whenSpl.first = 0 ∧ Impl.whenT22NoKyc.first = 0 ∧ Impl.whenT22Kyc.first = 0 ∧ Impl.directSend.first = 0

end Program

open LeanSVM.Svm.Checker in
#eval show Lean.Elab.Command.CommandElabM Unit from do
  let errors ← collectAuditErrors `LeanSVM.Svm.Checker205Test.Program
  let has (msg : String) := errors.any fun e => (e.splitOn msg).length > 1
  unless has "Impl.directSend reaches forbidden constant LeanSVM.Verify.VerifiedCpiHandler.SplTransferCall.send" do
    throwError "expected directSend rejection, got {errors}"
  for allowed in ["Impl.whenSpl", "Impl.whenT22NoKyc", "Impl.whenT22Kyc"] do
    if has s!"{allowed} reaches" then
      throwError "{allowed} must be allowed, got {errors}"
  Lean.logInfo "[CHECKER205] OK: whenSpl, whenT22NoKyc, whenT22Kyc allowed; directSend rejected"

end LeanSVM.Svm.Checker205Test
