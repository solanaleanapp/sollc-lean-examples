import { test } from 'node:test'
import assert from 'node:assert/strict'
import { fixture, verifyReceipt } from './verify.mjs'

test('the example verifies with native Ed25519 and ML-DSA-44', () => {
  const r = verifyReceipt(fixture())
  assert(r.ed25519 && r.mlDsa44)
  assert.equal(r.from, '41tWoe137guxHw5xGE5Ybrv2Zvr78iZUXv2Sh42FFBQx')
  assert.equal(r.to, 'BGaqgQx9gQTSTd7tmQ8cCUcrvHgmBXa668iCTd3MNa7V')
  assert.equal(r.slot, 410555)
  assert.equal(r.signature, '3K6DAn38mVpHB1RcL86BoWqnmHK9D4dLvwWf7QJfKJJEL9FCAb8tSJU9ymULZPCJtoU8NA2Ht18wkGPHuqJVrEU7')
  assert.equal(r.lamports, '995000')
  assert.equal(r.messageSha256, 'e19a48cb689ae9ab25b0c2c27170951ae62c2ba7a52dfdd2840444f49a0a3c83')
})
test('the detached proof is measured separately from the on-chain bytes', () => {
  const r = verifyReceipt(fixture())
  assert.equal(r.messageBytes, 150)
  assert.equal(r.ed25519Bytes, 64)
  assert.equal(r.wireBytes, 1 + r.ed25519Bytes + r.messageBytes)
  assert.equal(r.mlDsa44Bytes, 2420)
  assert.equal(r.detachedMessageBytes, 32 + r.messageBytes + Buffer.byteLength(
    'SOLLC/tx/ML-DSA-44/v1\0' + fixture().genesis + '\0'))
})
for (const [name, patch] of [
  ['missing proof', { mlSignature: '' }],
  ['missing verification key', { mlPublicKey: '' }],
  ['different receipt', { signature: 'unknown' }],
  ['wrong network', { genesis: 'wrong cluster' }],
  ['unrelated proof', { mlSignature: Buffer.alloc(2420).toString('base64') }]
]) {
  test(name + ' cannot produce a successful verification', () => {
    assert.throws(() => verifyReceipt({ ...fixture(), ...patch }))
  })
}
