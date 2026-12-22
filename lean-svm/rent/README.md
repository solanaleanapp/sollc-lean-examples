# A rent quote you can reproduce

A 165-byte account needed **754,475 lamports** for rent exemption in both Solana mainnet-beta samples below. Using the historical test parameters gives 2,039,280 lamports for the same account. That is a difference of 1,284,805 lamports.

The difference comes from two inputs. The historical fixture uses 3,480 lamports per byte-year and an exemption threshold of 2.0. Both recorded Rent accounts gave 2,575 and 1.0. They also reported a burn percentage of 50, which does not enter this calculation.

| Account data in bytes | Historical fixture in lamports | Both RPC samples in lamports |
| ---: | ---: | ---: |
| 0 | 890,880 | 329,600 |
| 82 | 1,461,600 | 540,750 |
| 165 | 2,039,280 | 754,475 |
| 1,024 | 8,017,920 | 2,966,400 |

Rent exemption is a balance requirement. It is separate from the network fee for submitting a transaction. These samples are from Solana mainnet-beta and say nothing about current rates on other networks.

## Run locally

Use Node.js 22 or newer in this directory. These commands run offline with no package install or wallet.

```sh
node rent.mjs
node rent.mjs --check repeat-rent.json
node --test rent.test.mjs
```

The first two commands check the recorded quotes and print the decoded fields. The tests also change one lamport, the account owner, the slot order, the encoding and the cluster ID to make sure inconsistent records are rejected.

## Repeat the measurement

The optional live command makes seven read-only requests to the public Solana endpoint. Redirect the output to a new file to keep the two fixtures unchanged.

```sh
node rent.mjs --live > fresh-rent.json
node rent.mjs --check fresh-rent.json
```

1. Check the mainnet-beta genesis hash.
2. Read the finalized Rent sysvar with `getAccountInfo`.
3. Ask `getMinimumBalanceForRentExemption` for each of the four sizes.
4. Read the same sysvar again with the starting slot as the minimum context. Require identical bytes, then compare each quote to the decoded formula.

| Capture on 22 December 2026 (UTC) | First finalized slot | Last finalized slot |
| --- | ---: | ---: |
| [21:26:04](mainnet-rent.json) | 484,748,582 | 484,748,583 |
| [22:12:20](repeat-rent.json) | 484,761,415 | 484,761,416 |

The balance RPC returns a number without a context slot. The slot pairs belong to the two sysvar reads around each set of quotes. The checks establish agreement within each recorded sample. They cannot pin each quote to a specific slot or authenticate a saved JSON file. Both runs used the same public endpoint.

## What the test covers

The account holds 17 bytes. Decode the little-endian 64-bit rate at offset 0, the 64-bit floating-point threshold at offset 8 and the burn byte at offset 16. For the two integral thresholds here, the formula is `(128 + data bytes) × rate × threshold`. The checker rejects fractional thresholds and unsafe integer products. It does not model general floating-point rounding.

A program calling `sol_get_rent_sysvar` receives a 24-byte memory layout with seven bytes of padding. [Lean SVM pull request #201](https://github.com/aeyakovenko/lean-svm/pull/201) tests that layout in a five-instruction program with two explicit host states. It checks funding at the exact minimum and one lamport below it for a transition from an empty account.

To examine the corresponding [Lean fixture](https://github.com/solanaleanapp/lean-svm/blob/4c185f9c6a0d6c088976ee1ecce8976396aed5ff/LeanSVM/Svm/RentSnapshotTest.lean) in a separate checkout with Lean and Lake available, run

```sh
git clone --branch proof/test-rent-snapshots https://github.com/solanaleanapp/lean-svm.git rent-vm
cd rent-vm
git checkout --detach 4c185f9c6a0d6c088976ee1ecce8976396aed5ff
lake build LeanSVM.Svm.RentSnapshotTest LeanSVM.Svm.CloseRevivalTest
lake env leanchecker --fresh LeanSVM.Svm.RentSnapshotTest
```

See also the [threshold-one theorem](https://github.com/aeyakovenko/lean-svm/commit/b1e824316389600485c32e31cbaec4722300088c) and Solana's [balance RPC reference](https://solana.com/docs/rpc/http/getminimumbalanceforrentexemption).
