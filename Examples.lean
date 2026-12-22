/-
  Solana Lean Classic | Validator rule examples
  Pure definitions extracted from Engine.lean, based on Agave 4.4.2.
  Changes for this file are described in NOTICE.
-/
namespace Sollc.Validator

abbrev Word := UInt64
abbrev maxWord : Word := 0xffffffffffffffff
abbrev history : Word := 31

@[inline] def satAdd (a b : Word) : Word :=
  if a + b < a then maxWord else a + b

/-- The host supplies a power-of-two number of ticks per slot and a valid
    remaining budget. The low bits of tick give the offset in the slot. -/
def hashesLeft (ticksPerSlot perTick left tick : Word) : Word :=
  (ticksPerSlot - 1 - (tick &&& (ticksPerSlot - 1))) * perTick + left

/-- Replay checks the cumulative count when the entry closes a tick. -/
def validTick (perTick cumulative entryLen : Word) : Bool :=
  entryLen != 0 && cumulative == perTick

/-- A vote expires strictly after the last locked slot. -/
@[inline] def locked (slot confirmations candidate : Word) : Bool :=
  candidate <= satAdd slot (1 <<< min confirmations history)

/-- Double a lockout only after enough newer votes have accumulated. -/
@[inline] def bump (depth i confirmations : Word) : Word :=
  if depth > i + confirmations then confirmations + 1 else confirmations

-- The examples and theorems below are independent of the native ABI.

/-- An empty entry cannot validate a tick, even at the correct count. -/
theorem empty_entry_rejected (perTick cumulative : Word) :
    validTick perTick cumulative 0 = false := by
  simp [validTick]

/-- State precisely which conditions the tick predicate enforces. -/
theorem valid_tick_iff (perTick cumulative entryLen : Word) :
    validTick perTick cumulative entryLen = true ↔
      entryLen ≠ 0 ∧ cumulative = perTick := by
  simp [validTick]

-- Example parameters are the Lean Classic 64-tick, 12,500-hash configuration.
#guard hashesLeft 64 12500 12500 0 == 800000
#guard hashesLeft 64 12500 12500 1 == 787500
#guard hashesLeft 64 12500 1 63 == 1
#guard hashesLeft 64 12500 12500 64 == 800000
#guard validTick 12500 12500 1
#guard !(validTick 12500 12499 1)
#guard !(validTick 12500 12501 1)
#guard !(validTick 12500 12500 0)

-- A vote at slot 100 with two confirmations remains locked through 104.
#guard locked 100 2 104
#guard !(locked 100 2 105)
#guard satAdd (maxWord - 1) 2 == maxWord
#guard locked (maxWord - 1) 2 maxWord
#guard bump 3 1 2 == 2
#guard bump 4 1 2 == 3

end Sollc.Validator

open Sollc.Validator

def main : IO Unit := do
  IO.println s!"Slot budget (hashes)    {hashesLeft 64 12500 12500 0}"
  IO.println s!"Final hash remaining    {hashesLeft 64 12500 1 63}"
  IO.println s!"Complete tick accepted  {validTick 12500 12500 1}"
  IO.println s!"Empty tick accepted     {validTick 12500 12500 0}"
  IO.println s!"Locked at slot 104      {locked 100 2 104}"
  IO.println s!"Locked at slot 105      {locked 100 2 105}"
