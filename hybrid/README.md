# Verify two signatures on a real SOLLC transfer

The [transfer at slot 410,555](https://solanalean.app/explorer?q=3K6DAn38mVpHB1RcL86BoWqnmHK9D4dLvwWf7QJfKJJEL9FCAb8tSJU9ymULZPCJtoU8NA2Ht18wkGPHuqJVrEU7) sent 0.000995 native SOLLC on Solana Lean Classic Mainnet. Solana Explorer shows a [215-byte transaction](https://explorer.solana.com/tx/3K6DAn38mVpHB1RcL86BoWqnmHK9D4dLvwWf7QJfKJJEL9FCAb8tSJU9ymULZPCJtoU8NA2Ht18wkGPHuqJVrEU7?cluster=custom&customUrl=https%3A%2F%2Frpc.solanalean.app) when connected to our custom RPC. Where does a 2,420-byte ML-DSA-44 signature fit?

The public RPC carries it alongside the transaction. This example includes both public artifacts so you can check the two signatures yourself.

## Try it offline

Use a Node.js build with ML-DSA support, available from [Node.js 24.6](https://nodejs.org/docs/latest-v24.x/api/crypto.html#cryptoverifyalgorithm-data-key-signature-callback). Run from the repository root. There are no npm dependencies, keys to generate, or funds to send.

```sh
node hybrid/verify.mjs
node --test hybrid/verify.test.mjs
```

Look for both `ed25519` and `mlDsa44` equal to `true`. The checker decodes one fixed legacy System Program transfer. It checks its ID, instruction, amount and the two signatures. It intentionally supports just this example.

| Component | Bytes | Where to find it |
| --- | ---: | --- |
| Signature count | 1 | First byte of the transaction |
| Ed25519 signature | 64 | Bytes 1 through 64 of the transaction |
| Serialized message | 150 | Remaining transaction bytes |
| ML-DSA-44 signature | 2,420 | Separate proof in `receipt.json` |
| ML-DSA-44 public key | 1,312 | Public verification material in `receipt.json` |

The first three rows add up to 215. The detached signature and ML-DSA public key are raw byte counts before base64. They are not included in that total.

Ed25519 signs the 150-byte message. For ML-DSA-44, the verifier prepends a 67-byte network prefix and the 32-byte signer address to that same message. The result is 249 bytes. The [public RPC guide](https://solanalean.app/docs#transactions) specifies the encoding. The example uses [Node’s built-in verifier](https://nodejs.org/docs/latest-v24.x/api/crypto.html) for both checks. The wallet generated its signatures using a separate implementation.

## Compare with a live read

The optional command below calls `getGenesisHash` and `getTransaction` at `https://rpc.solanalean.app`. The RPC can see the request and your network address. The command requires the same wire bytes, successful execution, slot, fee and balance changes. The saved fixture continues to work offline if the RPC eventually stops serving historical data.

```sh
node hybrid/read-live.mjs
```

We checked the saved example on 22 December 2026 UTC with Node.js 24.22.3 and OpenSSL 3.5.9. Both signatures verified, all seven tests passed, and the live read returned the same bytes. The sender paid 5,000 lamports in addition to the 995,000 transferred. One SOLLC is one billion lamports.

## What gets paired in Lean 4?

For multiple signers, the RPC checks their proofs in the order specified by the message. [SignerOrder.lean](SignerOrder.lean) models this pairing with symbolic addresses and Boolean results. It proves the acceptance conditions and the exact number of entries required. Eight executable examples cover a matching pair, swapped order, missing or extra entries, duplicates, either failed signature and the empty case.

```sh
lean -DwarningAsError=true hybrid/SignerOrder.lean
```

To run a fresh kernel check with Lean 4.36.0, work inside the example directory after installing the pinned toolchain.

```sh
cd hybrid
lean -DwarningAsError=true -o SignerOrder.olean SignerOrder.lean
LEAN_PATH=. leanchecker --fresh SignerOrder
```

## What the result establishes

The offline result establishes that the two supplied signatures verify against the supplied public keys and the specified messages. The source pins the expected transaction and ML-DSA public key by SHA-256. Use a trusted revision of the repository.

The standard transaction response has no detached proof or enrollment record. This fixture supplies the network operator’s public key record for the test wallet. It does not independently establish the original enrollment, how validators obtained the proof, finality, decentralization or the security of the entire network. The Lean model covers ordering and Boolean checks only. See [FIPS 204](https://csrc.nist.gov/pubs/fips/204/final) for the signature standard.

These are Solana Lean Classic network rules. The example makes no claim that the same transaction format is accepted on Solana Mainnet.
