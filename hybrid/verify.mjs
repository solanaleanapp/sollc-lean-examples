// Verify one already-public payment, without a network connection.
// This deliberately decodes only the fixed, one-signer transfer in receipt.json.
import { createHash, createPublicKey, verify } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { pathToFileURL } from 'node:url'

const genesis = '8v1BASPP7BPrjjbzCxoNKMzoo3JtLK14ErtbWcP8EKoQ'
const wireDigest = '879f41c11b04651e2104b7c330b5d77d242dcd1d22d8242aade33e7b8c94a644'
const mlKeyDigest = 'df83a2ca169f4b528a174f89098b05c6dc67726966e1609fbbdb5a0664f07f50'
const alphabet = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'
const digest = bytes => createHash('sha256').update(bytes).digest('hex')
const check = (ok, message) => { if (!ok) throw new Error(message) }

function base58(bytes) {
  let n = BigInt('0x' + bytes.toString('hex')), text = ''
  while (n > 0n) {
    text = alphabet[Number(n % 58n)] + text
    n /= 58n
  }
  for (const byte of bytes) {
    if (byte !== 0) break
    text = '1' + text
  }
  return text
}

function binary(text, length) {
  check(typeof text === 'string' && text.length === Math.ceil(length / 3) * 4, 'Unexpected field length')
  const bytes = Buffer.from(text, 'base64')
  check(bytes.length === length && bytes.toString('base64') === text, 'Expected canonical base64')
  return bytes
}

// Standard SubjectPublicKeyInfo headers for the two fixed raw public key lengths.
// All signature checks use Node's built-in verifier.
function spki(prefix, raw) {
  const key = Buffer.concat([Buffer.from(prefix, 'hex'), raw])
  return createPublicKey({ key, format: 'der', type: 'spki' })
}

export const fixture = () => JSON.parse(readFileSync(new URL('receipt.json', import.meta.url), 'utf8'))

export function verifyReceipt(record) {
  const [major, minor] = process.versions.node.split('.').map(Number)
  check(major > 24 || (major === 24 && minor >= 6), 'Use Node.js 24.6+ with ML-DSA support')
  check(record.network === 'Solana Lean Classic Mainnet' && record.genesis === genesis &&
    record.slot === 410555, 'Unexpected network or slot')
  const wire = binary(record.wire, 215)
  const mlKey = binary(record.mlPublicKey, 1312)
  const proof = binary(record.mlSignature, 2420)
  check(digest(wire) === wireDigest && digest(mlKey) === mlKeyDigest, 'Unexpected example or verification key')

  // One signature, followed by the entire legacy message.
  const signature = wire.subarray(1, 65)
  check(wire[0] === 1 && base58(signature) === record.signature, 'Transaction ID mismatch')
  const msg = wire.subarray(65)
  check(msg.subarray(0, 4).equals(Buffer.from([1, 0, 1, 3])), 'Unexpected message header')
  const sender = msg.subarray(4, 36)
  const recipient = msg.subarray(36, 68)
  const system = msg.subarray(68, 100)
  // Message bytes 100 through 131 contain the recent blockhash.
  check(system.equals(Buffer.alloc(32)), 'Expected the System Program')
  check(msg.subarray(132, 138).equals(Buffer.from([1, 2, 2, 0, 1, 12])) &&
    msg.readUInt32LE(138) === 2, 'Expected one System Program transfer')
  const lamports = msg.readBigUInt64LE(142)
  check(lamports === 995000n, 'Unexpected amount')

  const ed = spki('302a300506032b6570032100', sender)
  const ml = spki('30820532300b06096086480165030403110382052100', mlKey)
  check(ed.asymmetricKeyType === 'ed25519' && ml.asymmetricKeyType === 'ml-dsa-44',
    'The runtime must support Ed25519 and ML-DSA-44')
  const domain = Buffer.from('SOLLC/tx/ML-DSA-44/v1\0' + genesis + '\0', 'utf8')
  const detachedMessage = Buffer.concat([domain, sender, msg])
  check(verify(null, msg, ed, signature), 'Ed25519 signature did not verify')
  check(verify(null, detachedMessage, ml, proof), 'ML-DSA-44 signature did not verify')
  return {
    signature: record.signature, slot: record.slot, from: base58(sender), to: base58(recipient),
    lamports: String(lamports), wireBytes: wire.length, messageBytes: msg.length,
    ed25519Bytes: signature.length, mlDsa44Bytes: proof.length, detachedMessageBytes: detachedMessage.length,
    messageSha256: digest(msg), ed25519: true, mlDsa44: true
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  console.log(JSON.stringify(verifyReceipt(fixture()), null, 2))
}
