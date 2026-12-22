-- SPDX-License-Identifier: Apache-2.0
-- Side-payment comparison adapted from Percolator Core at 873ca01.
import Percolator.Core.Impl.AdminOpsDsl

namespace Op4Comparison
open Percolator.Core.Impl
open LeanSVM LeanSVM.Verify.Query LeanSVM.Verify.DslBranch LeanSVM.Verify.DslArith
open Percolator

/-- The original side-payment step with the direction and premium supplied. -/
def oldTail (netLong : Bool) (netDelta oiL oiS rL rS kL kS premium : UInt64) :
    Scalar (UInt64 × UInt64 × UInt64) := do
    let oiW := if netLong then oiL else oiS
    let rW := if netLong then rL else rS
    let oiLs := if netLong then oiS else oiL
    let rLs := if netLong then rS else rL
    let dK ← condScalar (netDelta > 0) (checkedMul netDelta K_SCALE Err.arithmeticOverflow) (Scalar.pure 0)
    let g ← condScalar (netDelta == 0) (Scalar.pure 0)
      (condScalar (rW == 0 || oiW >= rW) (Scalar.pure dK) (Scalar.mulDiv oiW dK rW))
    let l ← condScalar (netDelta == 0) (Scalar.pure 0)
      (condScalar (rLs == 0) (Scalar.pure dK) (mulDivCeil oiLs dK rLs))
    let kL' ← condScalar netLong (Scalar.add kL g) (Scalar.sub kL l)
    let kS' ← condScalar netLong (Scalar.sub kS l) (Scalar.add kS g)
    return (kL', kS', premium)

/-- Select both new K values together, or preserve them on a zero net step. -/
def newTail (netLong : Bool) (netDelta oiL oiS rL rS kL kS premium : UInt64) :
    Scalar (UInt64 × UInt64 × UInt64) := do
    let ks ← condScalar (netDelta == 0) (Scalar.pure (kL, kS)) do
      let oiW := if netLong then oiL else oiS
      let rW := if netLong then rL else rS
      let oiLs := if netLong then oiS else oiL
      let rLs := if netLong then rS else rL
      let dK ← checkedMul netDelta K_SCALE Err.arithmeticOverflow
      let g ← condScalar (rW == 0 || oiW >= rW) (Scalar.pure dK) (Scalar.mulDiv oiW dK rW)
      let l ← condScalar (rLs == 0) (Scalar.pure dK) (mulDivCeil oiLs dK rLs)
      condScalar netLong
        (do return (← Scalar.add kL g, ← Scalar.sub kS l))
        (do return (← Scalar.sub kL l, ← Scalar.add kS g))
    return (ks.1, ks.2, premium)

/-- Unmodified `oracleCompute` at 873ca01 with the declaration renamed. -/
def before : OracleRead → UInt64 → Scalar (UInt64 × UInt64 × UInt64)
  | ((newP, fSign, fE6), (lastS, oldP, rawMax, fCfg), (oiL, oiS, rL, rS), (kL, kS, prem)), curS => do
    Scalar.require (curS > lastS) PErr.oracleSameSlot
    Scalar.require (newP > 0 && newP <= MAX_PRICE) PErr.invalidParams
    let diff := if newP >= oldP then newP - oldP else oldP - newP
    let isEmpty := oiL == 0 && oiS == 0 && rL == 0 && rS == 0
    condScalar isEmpty (Scalar.require (fSign == 0 && fE6 == 0) PErr.oracleClamp) do
      let effMax := if curS == lastS + 1 && rawMax > 1 then rawMax >>> 1 else rawMax
      let maxA ← Scalar.mulDiv oldP effMax BPS_DEN
      Scalar.require (diff <= maxA) PErr.oracleClamp
      condScalar (fCfg == 0) (Scalar.require (fSign == 0 && fE6 == 0) PErr.oracleClamp) do
        let remB := maxA - diff
        let dt := curS - lastS
        let dtC := if dt < SLOTS_PER_8H * 10 then dt else SLOTS_PER_8H * 10
        let maxFD ← condScalar (dtC == 0 || remB == 0) (Scalar.pure 0)
          (Scalar.mulDiv oldP (((fCfg >>> 32) &&& 0xFFFF) * 100 * dtC) (POS_SCALE * SLOTS_PER_8H))
        Scalar.require (fSign <= 1 && fE6 <= (if maxFD < remB then maxFD else remB)) PErr.oracleClamp
    let maxOi := if oiL > oiS then oiL else oiS
    condScalar (maxOi > 0) (do
      Scalar.require ((← mulDivCeil maxOi newP POS_SCALE) <= MAX_MKT_NOTIONAL) PErr.oiLimitExceeded) (Scalar.pure ())
    let netLong : Bool :=
      if newP > oldP then fE6 == 0 || fSign != 0 || diff >= fE6
      else if oldP > newP then fE6 != 0 && fSign != 0 && diff < fE6 else fSign != 0
    let netDelta : UInt64 :=
      if newP > oldP then
        if fE6 == 0 then diff else if fSign != 0 then diff + fE6 else if diff >= fE6 then diff - fE6 else fE6 - diff
      else if oldP > newP then
        if fE6 == 0 then diff else if fSign == 0 then diff + fE6 else if diff >= fE6 then diff - fE6 else fE6 - diff
      else fE6
    let oiW := if netLong then oiL else oiS
    let rW := if netLong then rL else rS
    let oiLs := if netLong then oiS else oiL
    let rLs := if netLong then rS else rL
    let dK ← condScalar (netDelta > 0) (checkedMul netDelta K_SCALE Err.arithmeticOverflow) (Scalar.pure 0)
    let g ← condScalar (netDelta == 0) (Scalar.pure 0)
      (condScalar (rW == 0 || oiW >= rW) (Scalar.pure dK) (Scalar.mulDiv oiW dK rW))
    let l ← condScalar (netDelta == 0) (Scalar.pure 0)
      (condScalar (rLs == 0) (Scalar.pure dK) (mulDivCeil oiLs dK rLs))
    let kL' ← condScalar netLong (Scalar.add kL g) (Scalar.sub kL l)
    let kS' ← condScalar netLong (Scalar.sub kS l) (Scalar.add kS g)
    return (kL', kS', oraclePremiumPure isEmpty fCfg (curS - lastS) prem)

theorem addZero (v : UInt64) : (Scalar.add v 0).eval = .ok v := by
  have h : v.toNat < 2^64 := v.toNat_lt
  simp [Scalar.add, h]

theorem subZero (v : UInt64) : (Scalar.sub v 0).eval = .ok v := by
  simp [Scalar.sub]

theorem choose (c : Bool) {α : Type} (a b : Scalar α) :
    (condScalar c a b).eval = if c then a.eval else b.eval := rfl

theorem okBind {α β : Type} (a : α) (f : α → Except UInt64 β) :
    (Except.ok a >>= f) = f a := rfl

/-- On a zero step, checked additions and subtractions with zero always succeed.
    On a nonzero step both branches still use the same checked operations in order. -/
theorem tail_equivalent (longSide : Bool) (delta oiL oiS rL rS kL kS prem : UInt64) :
    (oldTail longSide delta oiL oiS rL rS kL kS prem).eval =
    (newTail longSide delta oiL oiS rL rS kL kS prem).eval := by
  by_cases hz : delta = 0
  · subst delta
    cases longSide <;>
      simp [oldTail, newTail, choose, Scalar.eval_pure, Scalar.pure,
        addZero, subZero, Bind.bind, Except.bind, Scalar.bind]
  · have hp : 0 < delta := by
      apply UInt64.lt_iff_toNat_lt.mpr
      exact Nat.pos_of_ne_zero (fun h => hz (UInt64.toNat_inj.mp h))
    cases longSide <;>
      simp [oldTail, newTail, Scalar.eval_bind, choose, Scalar.eval_pure, hp, hz, bind_assoc, okBind]

#print axioms tail_equivalent

private theorem common {α β : Type} {v : Scalar α} {f g : α → Scalar β}
    (h : ∀ x, (f x).eval = (g x).eval) :
    (v >>= f).eval = (v >>= g).eval := by
  simp only [Scalar.eval_bind, h]

-- Apply the same four guards to both sides. The result includes error codes.
set_option maxHeartbeats 1500000 in
theorem updateOracle_compute_equivalent (r : OracleRead) (slot : UInt64) :
    (before r slot).eval = (oracleCompute r slot).eval := by
  rcases r with ⟨⟨p, sign, fund⟩, ⟨last, op, mx, cfg⟩, ⟨ol, os, rl, rs⟩, ⟨kl, ks, prem⟩⟩
  unfold before oracleCompute
  iterate 4
    apply common
    intro _
  exact tail_equivalent _ _ _ _ _ _ _ _ _

#print axioms updateOracle_compute_equivalent

end Op4Comparison
