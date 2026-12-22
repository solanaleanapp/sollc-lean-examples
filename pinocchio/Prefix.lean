/-!
A specification for a reader that stops at the first undecodable field.
UTF-8 validation is outside this model. Each field is already some value
or none. The Rust test exercises decoding on the original bytes.
-/

set_option autoImplicit false

namespace Metadata

variable {α : Type}

abbrev Record (α : Type) := Option α × Option α

def valid (p : α × α) : Record α := (some p.1, some p.2)

def read : List (Record α) → List (α × α)
  | (some key, some value) :: rest => (key, value) :: read rest
  | _ => []

theorem read_valid_append (before : List (α × α)) (rest : List (Record α)) :
    read (before.map valid ++ rest) = before ++ read rest := by
  induction before with
  | nil => rfl
  | cons p ps ih =>
    obtain ⟨k, v⟩ := p
    change (k, v) :: read (ps.map valid ++ rest) = (k, v) :: (ps ++ read rest)
    rw [ih]

/-- An invalid key or value has the same stopping rule, whatever follows it. -/
theorem exact_prefix (before : List (α × α)) (broken : Record α)
    (bad : broken.1 = none ∨ broken.2 = none) (after : List (Record α)) :
    read (before.map valid ++ broken :: after) = before := by
  rw [read_valid_append]
  rcases broken with ⟨k, v⟩
  cases k <;> cases v <;> simp_all [read]

/-- A consumer can keep polling after the failure without seeing any later record. -/
theorem exhausted (before : List (α × α)) (broken : Record α)
    (bad : broken.1 = none ∨ broken.2 = none) (after : List (Record α))
    (i : Nat) (hi : before.length ≤ i) :
    (read (before.map valid ++ broken :: after))[i]? = none := by
  rw [exact_prefix before broken bad after]
  exact List.getElem?_eq_none hi

/-- Model a single missing field. The sentinel 2 * count leaves every row valid. -/
def sample (count bad : Nat) : List (Record Nat) :=
  let field := fun j => if j = bad then none else some j
  (List.range count).map fun i => (field (2 * i), field (2 * i + 1))

example : read (sample 3 0) = [] := by decide
example : read (sample 3 3) = [(0, 1)] := by decide
example : read (sample 3 6) = [(0, 1), (2, 3), (4, 5)] := by decide

end Metadata

def main : IO Unit := do
  for count in [0:17] do
    for bad in [0:2 * count + 1] do
      let pairs := Metadata.read (Metadata.sample count bad)
      IO.println s!"{count},{bad},{pairs.length}"
