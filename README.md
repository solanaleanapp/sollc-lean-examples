# Solana Lean Classic validator examples

Run three small pieces of the Lean 4 validator logic locally. The examples cover the Proof of History work budget, tick validation during replay and the boundary of a vote lockout. The file uses Lean's standard environment and runs offline after you install the toolchain.

## Try it

Install [Lean with elan](https://lean-lang.org/install/). From this repository, run the following commands.

```sh
lean --version
lean Examples.lean
lean --run Examples.lean
```

The `lean-toolchain` file pins Lean 4.36.0. The second command checks two theorems and fourteen executable examples. The last command prints the following output.

```text
Slot budget (hashes)    800000
Final hash remaining    1
Complete tick accepted  true
Empty tick accepted     false
Locked at slot 104      true
Locked at slot 105      false
```

## Read the rules

| Definition | Where it applies | Example |
| --- | --- | --- |
| `hashesLeft` | Remaining work in the current slot | At the beginning of a slot, 64 ticks times 12,500 hashes gives a budget of 800,000. The last hash of the last tick leaves one operation to perform. |
| `validTick` | The entry that closes a tick during replay | A cumulative count of 12,500 is accepted only if the closing entry has a nonzero length. |
| `locked` | Whether a vote still covers a candidate slot | Two confirmations extend the vote at slot 100 through slot 104. It expires at slot 105. |
| `bump` | Updating a vote's confirmation count | At index 1 with two confirmations, a depth of 3 leaves the count unchanged. A depth of 4 increases it to 3. |

These are unsigned 64-bit operations. `hashesLeft` expects a nonzero power-of-two tick count, a valid remaining budget and a slot budget that fits in a word. The vote helper `satAdd` caps an overflowing sum at the largest word.

Try changing the final input of `validTick 12500 12500 1` to zero in the positive `#guard` example. Lean will report that the check failed. Restore the input before running the rest of the examples.

## What is proved

`empty_entry_rejected` and `valid_tick_iff` are theorems about the extracted tick predicate for all 64-bit inputs. The other checks exercise specific values. The examples do not verify the full validator, the cryptographic hash sequence, native bindings, network finality or consensus safety.

The definitions were extracted from the validator engine used for the Lean Classic build. See [NOTICE](NOTICE) for source provenance and changes. For a separate tool that reads finalized blocks from the public RPC, see [Mainnet Observer](https://github.com/solanaleanapp/sollc-mainnet-observer).

## Percolator oracle comparison

[UpdateOracle](percolator/) pairs a Lean 4 equivalence proof with a two-program LiteSVM comparison. Reproduce the compute unit measurements for 571 cases, including those where funding exactly offsets a price change.

## Lean SVM handlers

[Compare a local update and a cross-program call](lean-svm/). Run the same named-account deposit example on two revisions and inspect which theorem types changed.

[Compare public key readers](lean-svm/pubkeys/). Ask Lean to check fifteen complete definitions against a pinned source revision. Compile four example programs and compare the resulting bytes offline.

[Check eight portfolio legs and find a trailing account](lean-svm/portfolio/). Follow a single byte from the last leg into a Lean promise, inspect both success and failure witnesses, and replay two strictly compiled examples.

[Compare checked sums and threshold queries](lean-svm/sums/). Run four sBPF programs over nine inputs and see why an overflowing total can still answer a threshold question exactly.

[Check two mainnet rent samples](lean-svm/rent/). Compare four rent-exemption quotes with the serialized Rent account and see how the VM writes those fields to memory.

[Compare ten compiled instruction readers and callers](lean-svm/ix-readers/). Reproduce twelve Lean equalities and see why an inlining change mattered for three generated programs.

[Generate flat account readers](lean-svm/flat-arity/). Reproduce 18 Lean proofs and compare twelve compiled ELF files byte for byte.

[Check conditional transfers](lean-svm/conditional-transfers/). Replay eleven equivalence and safety proofs and compare the static instruction counts for six compiled SPL Token and Token-2022 callers.

## Hybrid transaction verification

[Verify both signatures on one finalized SOLLC payment](hybrid/README.md). The example contains a 215-byte transaction, a separate ML-DSA-44 proof, and a Lean 4 model of signer order. Run `node hybrid/verify.mjs` with a Node.js 24.6+ build that supports ML-DSA. This check works offline without a wallet or package install.

## Token-2022 metadata

[Check a metadata iterator against a Lean model](pinocchio/). Reproduce Pinocchio issue 486 across 289 inputs and compare the original reader with the proposed `.fuse()` change.
