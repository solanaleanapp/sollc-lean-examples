"""Emit a Lean comparison with the original definitions from lean-svm #161."""

from hashlib import sha256
from pathlib import Path
import sys

BASE = "6f8f9b9f198104a4fac79398801bb14f03aa97dd333e5cf728b0673ef0fdb394"
NAMES = (
    "pubkeyField", "argPubkey", "argPubkeyAt",
    "pubkeyFieldEqConst", "pubkeyFieldIsZero", "pubkeyFieldNonZero",
    "keyEqConst", "keyIsZero", "keyNonZero",
    "requirePubkeyFieldEqConst", "requirePubkeyFieldIsZero", "requirePubkeyFieldNonZero",
    "requireKeyEqConst", "requireKeyIsZero", "requireKeyNonZero",
)


def generate(data):
    data = data.replace(b"\r\n", b"\n")
    if sha256(data).hexdigest() != BASE:
        raise ValueError("Expected DslPubkeyQuery.lean at lean-svm 82b05a6")
    body = data.decode("utf-8")
    left = body.index("namespace LeanSVM.Verify.DslPubkeyQuery")
    right = body.index("end PubkeyQueries\n", left)
    old = body[left:right].replace("namespace LeanSVM.Verify.DslPubkeyQuery",
                                   "namespace LeanSVM.Verify.Before161", 1)
    out = ["import LeanSVM.Verify.DslPubkeyQuery", "set_option autoImplicit false",
           "", old.rstrip(), "end PubkeyQueries", "end LeanSVM.Verify.Before161", "",
           "namespace LeanSVM.Verify.Compatibility161", ""]
    for name in NAMES:
        out.extend([f"theorem {name}_same :",
                    f"    @Before161.{name} = @DslPubkeyQuery.{name} := rfl", ""])
    out.extend(f"#print axioms {name}_same" for name in NAMES)
    out.extend(["", "end LeanSVM.Verify.Compatibility161", ""])
    return "\n".join(out).encode("utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 generate.py ORIGINAL_DslPubkeyQuery.lean")
    try:
        sys.stdout.buffer.write(generate(Path(sys.argv[1]).read_bytes()))
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
