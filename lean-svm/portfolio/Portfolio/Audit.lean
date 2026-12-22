import Portfolio.Impl

set_option autoImplicit false

namespace Portfolio.Audit

open LeanSVM LeanSVM.Verify LeanSVM.Verify.HandlerContract Portfolio.Impl

/-- On a complete portfolio, the read succeeds exactly for a list of flat legs. -/
def AllFlat : Prop :=
  ∀ x : Query.Inputs Role, legs.FitsTable x →
    (check.eval x = .ok () ↔
      ∀ leg ∈ (List.finRange legs.count).map (readFlags x), flat leg = true)

/-- Both outcomes occur on complete portfolios, including a failure in the last leg. -/
def AllFlatNV : Prop :=
  ∃ good bad : Query.Inputs Role, legs.FitsTable good ∧ legs.FitsTable bad ∧
    check.eval good = .ok () ∧ check.eval bad = .error 119 ∧
    flat (readFlags bad ⟨7, by decide⟩) = false

def AllPromises : Prop := AllFlat ∧ AllFlatNV

end Portfolio.Audit
