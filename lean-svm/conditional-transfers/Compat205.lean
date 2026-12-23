import LeanSVM.Verify.DslCpiMintBurn
import LeanSVM.Verify.Hygiene

/-!
Independent compatibility, safety-preservation, and equivalence verification for Issue #205.
Intended for compilation against the patched `LeanSVM.Verify.DslCpiMintBurn` and kernel replay
with `leanchecker --fresh Compat205`.
-/
set_option autoImplicit false

namespace LeanSVM.Verify.Compat205

open LeanSVM LeanSVM.Token2022 LeanSVM.Verify LeanSVM.Verify.Query LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.VerifiedHandler LeanSVM.Verify.VerifiedCpiHandler LeanSVM.Verify.Token2022Specs
open LeanSVM.Verify.DslCpiEffect LeanSVM.Verify.DslCpiMintBurn

section DirectSafetyPreserved
variable {ι α β : Type}

/-- Direct `splTransferCalleeSpec.invoke` is preserved unchanged and still calls `call.run`. -/
theorem splTransferCalleeSpec_invoke_eq (call : SplTransferCall ι α β)
    (prog : AccountView) (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι) :
    (splTransferCalleeSpec call).invoke prog a slot b cur = call.run a b cur := rfl

/-- Direct `splTransferCalleeSpec.invoke` still rejects unallowed programs (never weakened). -/
theorem splTransferCalleeSpec_invoke_rejects_other (call : SplTransferCall ι α β)
    (prog : AccountView) (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι) (s : SvmState)
    (hOther : call.programs.allows (accKey s (cur.slot call.tokProg)) = false) :
    (splTransferCalleeSpec call).invoke prog a slot b cur s = .err Err.incorrectProgramId s :=
  call.run_other_program hOther

/-- Direct `splTransfer2022CalleeSpec.invoke` is preserved unchanged and still calls `runSplTransfer2022`. -/
theorem splTransfer2022CalleeSpec_invoke_eq (call : SplTransferCall ι α β) (allowKyc : Bool)
    (prog : AccountView) (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι) :
    (splTransfer2022CalleeSpec call allowKyc).invoke prog a slot b cur =
      CpiEffect.runSplTransfer2022 call allowKyc a b cur := rfl

/-- Direct `splTransfer2022CalleeSpec.invoke` still rejects `PermanentDelegate` for both `allowKyc`. -/
theorem splTransfer2022CalleeSpec_invoke_rejects_permDelegate (call : SplTransferCall ι α β)
    (allowKyc : Bool) (prog : AccountView) (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι)
    {mid post : SvmState} {payload : UInt64}
    (hLong : mid.readU64 (cur.slot call.mint + ABI.accDataLenOffset) ≠ BASE_MINT_SIZE)
    (hExt : ExtensionAt mid (AccountView.dataPtr (cur.slot call.mint)) ExtensionType.PermanentDelegate
      (mid.readU64 (cur.slot call.mint + ABI.accDataLenOffset) - TLV_START_OFF) TLV_START_OFF payload) :
    (splTransfer2022CalleeSpec call allowKyc).invoke prog a slot b cur mid ≠ .ok () post :=
  CpiEffect.runSplTransfer2022_rejects_permanentDelegate allowKyc hLong hExt

end DirectSafetyPreserved

section WhenCpiEffectEquivalence
variable {ι α β : Type}

/-- Exact `toAfter` equivalence for conditional SPL Token transfer (all states, auth, programs, errors). -/
theorem compat_whenCpiEffect_splTransfer (cond : α → β → Bool) (scopeActive : Query.Inputs ι → Bool)
    (call : SplTransferCall ι α β) (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι)
    (s : SvmState) :
    (whenCpiEffect cond scopeActive (.splTransfer call)).toAfter a slot b cur s =
      (CpiEffect.calleeCall call.tokProg [call.src, call.dst]
        (whenCalleeSpec cond scopeActive (splTransferCalleeSpec call))).toAfter a slot b cur s :=
  whenCpiEffect_splTransfer_toAfter_eq cond scopeActive call a slot b cur s

/-- Exact `toAfter` equivalence for conditional Token-2022 transfer (all `allowKyc`, states, auth, programs, errors). -/
theorem compat_whenCpiEffect_splTransfer2022 (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β) (allowKyc : Bool)
    (a : α) (slot : UInt64) (b : β) (cur : Query.Cursor ι) (s : SvmState) :
    (whenCpiEffect cond scopeActive (.splTransfer2022 call allowKyc)).toAfter a slot b cur s =
      (CpiEffect.calleeCall call.tokProg [call.src, call.dst]
        (whenCalleeSpec cond scopeActive (splTransfer2022CalleeSpec call allowKyc))).toAfter
        a slot b cur s :=
  whenCpiEffect_splTransfer2022_toAfter_eq cond scopeActive call allowKyc a slot b cur s

/-- Exact definitional model preservation for conditional SPL Token transfer. -/
theorem compat_whenCpiEffect_splTransfer_model {len : UInt64}
    (h : VerifiedCpiEffectHandler ι len α β) (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β)
    (x : Query.Inputs ι) (slot : UInt64) (db : AccountDb) :
    ({ h with effect := whenCpiEffect cond scopeActive (.splTransfer call) }).model x slot db =
      ({ h with effect := (CpiEffect.calleeCall call.tokProg [call.src, call.dst]
          (whenCalleeSpec cond scopeActive (splTransferCalleeSpec call))) }).model x slot db := by
  simp only [VerifiedCpiEffectHandler.model, VerifiedCpiEffectHandler.toCpiHandler,
    VerifiedCpiEffectHandler.eval, VerifiedCpiEffectHandler.localModel,
    VerifiedCpiHandler2.cpiModel, VerifiedCpiHandler2.eval, VerifiedCpiHandler2.localModel,
    VerifiedCpiHandler2.toCpiUpdate2, Query.CpiUpdate2.eval, Query.CpiUpdate2.localModel,
    whenCpiEffect, whenCalleeSpec, splTransferCalleeSpec]

/-- Exact definitional model preservation for conditional Token-2022 transfer (both `allowKyc`). -/
theorem compat_whenCpiEffect_splTransfer2022_model {len : UInt64}
    (h : VerifiedCpiEffectHandler ι len α β) (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β) (allowKyc : Bool)
    (x : Query.Inputs ι) (slot : UInt64) (db : AccountDb) :
    ({ h with effect := whenCpiEffect cond scopeActive (.splTransfer2022 call allowKyc) }).model x slot db =
      ({ h with effect := (CpiEffect.calleeCall call.tokProg [call.src, call.dst]
          (whenCalleeSpec cond scopeActive (splTransfer2022CalleeSpec call allowKyc))) }).model x slot db := by
  simp only [VerifiedCpiEffectHandler.model, VerifiedCpiEffectHandler.toCpiHandler,
    VerifiedCpiEffectHandler.eval, VerifiedCpiEffectHandler.localModel,
    VerifiedCpiHandler2.cpiModel, VerifiedCpiHandler2.eval, VerifiedCpiHandler2.localModel,
    VerifiedCpiHandler2.toCpiUpdate2, Query.CpiUpdate2.eval, Query.CpiUpdate2.localModel,
    whenCpiEffect, whenCalleeSpec, splTransfer2022CalleeSpec]

/-- When `whenCpiEffect` gates `.splTransfer`, skipping (`cond a b = false`) still requires `splTokenProgId`
    and leaves `post = mid` and `cpiTrace` unchanged. -/
theorem compat_whenCpiEffect_splTransfer_skip (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β)
    {a : α} {slot : UInt64} {b : β} {cur : Query.Cursor ι} {s post : SvmState}
    (hSkip : cond a b = false)
    (hOk : (whenCpiEffect cond scopeActive (.splTransfer call)).toAfter a slot b cur s = .ok () post) :
    accKey s (cur.slot call.tokProg) = splTokenProgId ∧ post = s ∧ post.cpiTrace = s.cpiTrace := by
  have hPost := CpiEffect.afterPost_of_toAfter _ hOk
  rw [CpiEffect.AfterPost.eq_def] at hPost
  dsimp only [whenCpiEffect] at hPost
  obtain ⟨hKey, hInv⟩ := hPost
  obtain ⟨hEq, hTr⟩ := whenCalleeSpec_skip_post cond scopeActive _ hSkip hInv
  exact ⟨hKey, hEq, hTr⟩

/-- When `whenCpiEffect` gates `.splTransfer2022`, skipping (`cond a b = false`) still requires
    `splToken2022ProgId` and leaves `post = mid` and `cpiTrace` unchanged. -/
theorem compat_whenCpiEffect_splTransfer2022_skip (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β) (allowKyc : Bool)
    {a : α} {slot : UInt64} {b : β} {cur : Query.Cursor ι} {s post : SvmState}
    (hSkip : cond a b = false)
    (hOk : (whenCpiEffect cond scopeActive (.splTransfer2022 call allowKyc)).toAfter a slot b cur s = .ok () post) :
    accKey s (cur.slot call.tokProg) = splToken2022ProgId ∧ post = s ∧ post.cpiTrace = s.cpiTrace := by
  have hPost := CpiEffect.afterPost_of_toAfter _ hOk
  rw [CpiEffect.AfterPost.eq_def] at hPost
  dsimp only [whenCpiEffect] at hPost
  obtain ⟨hKey, hInv⟩ := hPost
  obtain ⟨hEq, hTr⟩ := whenCalleeSpec_skip_post cond scopeActive _ hSkip hInv
  exact ⟨hKey, hEq, hTr⟩

/-- Active `.splTransfer2022` under `whenCpiEffect` still rejects `PermanentDelegate` for both `allowKyc`. -/
theorem compat_whenCpiEffect_splTransfer2022_rejects_permDelegate (cond : α → β → Bool)
    (scopeActive : Query.Inputs ι → Bool) (call : SplTransferCall ι α β) (allowKyc : Bool)
    {a : α} {slot : UInt64} {b : β} {cur : Query.Cursor ι} {s post : SvmState} {payload : UInt64}
    (hRun : cond a b = true)
    (hLong : s.readU64 (cur.slot call.mint + ABI.accDataLenOffset) ≠ BASE_MINT_SIZE)
    (hExt : ExtensionAt s (AccountView.dataPtr (cur.slot call.mint)) ExtensionType.PermanentDelegate
      (s.readU64 (cur.slot call.mint + ABI.accDataLenOffset) - TLV_START_OFF) TLV_START_OFF payload) :
    (whenCpiEffect cond scopeActive (.splTransfer2022 call allowKyc)).toAfter a slot b cur s ≠ .ok () post := by
  rw [whenCpiEffect_splTransfer2022_toAfter_eq]
  intro hOk
  have hPost := CpiEffect.afterPost_of_toAfter _ hOk
  rw [CpiEffect.AfterPost.eq_def] at hPost
  dsimp only [whenCalleeSpec, splTransfer2022CalleeSpec] at hPost
  simp only [hRun, ↓reduceIte] at hPost
  exact CpiEffect.runSplTransfer2022_rejects_permanentDelegate allowKyc hLong hExt hPost.2

end WhenCpiEffectEquivalence

#print axioms splTransferCalleeSpec_invoke_eq
#print axioms splTransferCalleeSpec_invoke_rejects_other
#print axioms splTransfer2022CalleeSpec_invoke_eq
#print axioms splTransfer2022CalleeSpec_invoke_rejects_permDelegate
#print axioms compat_whenCpiEffect_splTransfer
#print axioms compat_whenCpiEffect_splTransfer2022
#print axioms compat_whenCpiEffect_splTransfer_model
#print axioms compat_whenCpiEffect_splTransfer2022_model
#print axioms compat_whenCpiEffect_splTransfer_skip
#print axioms compat_whenCpiEffect_splTransfer2022_skip
#print axioms compat_whenCpiEffect_splTransfer2022_rejects_permDelegate

#eval LeanSVM.Verify.Hygiene.auditNamespace "LeanSVM.Verify.Compat205."

end LeanSVM.Verify.Compat205
