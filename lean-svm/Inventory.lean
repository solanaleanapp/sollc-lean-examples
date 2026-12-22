import Lean
import LeanSVM.Verify.DslSpecN
import LeanSVM.Verify.DslSplForward
open Lean Elab Command

run_cmd do
  let env := (← getEnv).setExporting false
  let mut lines : Array String := #[]
  for (name, ci) in env.constants do
    if let .thmInfo info := ci then
      let userName := (privateToUserName? name).getD name
      if userName.toString.startsWith "LeanSVM.Verify.DslSpecN." ||
          userName.toString.startsWith "LeanSVM.Verify.DslSplForward." then
        let vis := if (privateToUserName? name).isSome then "private"
          else if name.isInternal then "internal" else "public"
        let raw := (toJson (reprStr info.type)).compress
        lines := lines.push s!"{vis}\t{name}\t{userName}\t{hash info.type}\t{raw}"
  for line in lines.qsort (· < ·) do
    IO.println line
