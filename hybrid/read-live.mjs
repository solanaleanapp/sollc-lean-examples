// Optional, read-only comparison to the public RPC. No wallet or signing.
import { fixture, verifyReceipt } from './verify.mjs'
import assert from 'node:assert/strict'

const example = fixture()
const result = verifyReceipt(example)
async function read(method, params) {
  assert(['getGenesisHash', 'getTransaction'].includes(method))
  const r = await fetch('https://rpc.solanalean.app/', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    credentials: 'omit', redirect: 'error', signal: AbortSignal.timeout(12_000),
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params })
  })
  assert.equal(r.status, 200, 'Could not read the public RPC')
  const body = await r.json()
  assert(body.id === 1 && body.jsonrpc === '2.0' && !body.error, 'RPC read failed')
  return body.result
}

assert.equal(await read('getGenesisHash', []), example.genesis)
const receipt = await read('getTransaction', [result.signature, {
  commitment: 'finalized', encoding: 'base64', maxSupportedTransactionVersion: 0
}])
assert(receipt, 'The RPC no longer serves this transaction. You can still check the saved fixture offline.')
assert.equal(receipt.slot, result.slot)
assert.deepEqual(receipt.transaction, [example.wire, 'base64'])
assert.equal(receipt.meta.err, null)
const { fee, preBalances, postBalances } = receipt.meta
assert.equal(fee, 5000)
for (const x of [...preBalances, ...postBalances]) assert(Number.isSafeInteger(x))
assert.equal(preBalances[0] - postBalances[0], Number(result.lamports) + fee)
assert.equal(postBalances[1] - preBalances[1], Number(result.lamports))
console.log('RPC returned the same 215 bytes for slot 410555. Finalized, 995000 lamports sent, 5000 fee.')
