import LeanSVM.Verify.DslLoop

set_option autoImplicit false

namespace Portfolio.Impl

open LeanSVM LeanSVM.Verify LeanSVM.Verify.HandlerContract
open LeanSVM.Verify.DslLoop

abbrev Role := Fin 1

def legs : SlotTable Role := SlotTable.mk' 0 144 104 8

example : legs.totalSize = 976 := rfl

structure Flags where
  active : UInt8
  side : UInt8

def flat (row : Flags) : Bool := row.active == 0 && row.side == 0

def readFlags (x : Query.Inputs Role) (i : Fin legs.count) : Flags :=
  let data := (x.acct 0).data
  ⟨byteArrayRead data (144 + i.val * 104), byteArrayRead data (144 + i.val * 104 + 1)⟩

def queryFlat (i : Fin legs.count) : Query Role 0 Bool :=
  Query.bind (legs.byte i 0) fun active =>
    Query.bind (legs.byte i 1) fun side => Query.pure (active == 0 && side == 0)

def check : Query Role 0 Unit := legs.allSlotsPred queryFlat 119

end Portfolio.Impl
