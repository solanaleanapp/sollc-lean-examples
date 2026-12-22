import test from 'node:test'
import {strict as assert} from 'node:assert'
import {readFileSync} from 'node:fs'
import {verify, capture} from './rent.mjs'

const recorded = JSON.parse(readFileSync(new URL('mainnet-rent.json', import.meta.url)))
function changed(edit) {
  const x = structuredClone(recorded)
  edit(x)
  return x
}

test('four quotes agree with the Rent account on either side', () => {
  const {rows, thresholdBits, lamportsPerByteYear, burnPercent} = verify(recorded)
  assert.equal(thresholdBits, '0x3ff0000000000000')
  assert.equal(lamportsPerByteYear, 2575)
  assert.equal(burnPercent, 50)
  assert.deepEqual(rows.map(r => [r.bytes, r.quoted, r.legacy]), [
    [0, 329600, 890880], [82, 540750, 1461600],
    [165, 754475, 2039280], [1024, 2966400, 8017920]
  ])
})

test('a later capture independently matches all four quotes and both Rent fields', () => {
  const repeat = JSON.parse(readFileSync(new URL('repeat-rent.json', import.meta.url)))
  const {slots: first, ...before} = verify(recorded)
  const {slots: second, ...after} = verify(repeat)
  assert.deepEqual(first, [484748582, 484748583])
  assert.deepEqual(second, [484761415, 484761416])
  assert(first[1] < second[0])
  assert(Date.parse(recorded.checkedUTC) < Date.parse(repeat.checkedUTC))
  assert.deepEqual(before, after)
})

test('no fallback to a previous rate or threshold', () => {
  for (const [rate, threshold] of [[3480, 2], [3480, 1], [2575, 2]]) {
    const sample = changed(x => {
      const buf = Buffer.from(x.start.data[0], 'base64')
      buf.writeBigUInt64LE(BigInt(rate), 0)
      buf.writeDoubleLE(threshold, 8)
      x.start.data[0] = x.end.data[0] = buf.toString('base64')
    })
    assert.throws(() => verify(sample), /disagree/)
  }
})

test('the historical fixture works when explicitly supplied', () => {
  const sample = changed(x => {
    const buf = Buffer.from(x.start.data[0], 'base64')
    buf.writeBigUInt64LE(3480n, 0)
    buf.writeDoubleLE(2, 8)
    x.start.data[0] = x.end.data[0] = buf.toString('base64')
    x.balances = {0: 890880, 82: 1461600, 165: 2039280, 1024: 8017920}
  })
  const old = verify(sample)
  assert.equal(old.exemptionThreshold, 2)
  assert(old.rows.every(r => r.quoted === r.legacy))
})

test('a one-lamport difference or missing quote is visible', () => {
  for (const size of [0, 82, 165, 1024]) {
    for (const delta of [-1, 1]) {
      assert.throws(() => verify(changed(x => { x.balances[size] += delta })), /disagree/)
    }
    assert.throws(() => verify(changed(x => { delete x.balances[size] })))
  }
})

test('check both sysvar reads, genesis, commitment and slot order', () => {
  const changes = [
    x => { x.address = '' }, x => { x.genesis = 'devnet' },
    x => { x.commitment = 'processed' }, x => { x.end.slot = x.start.slot - 1 },
    x => { x.end.owner = '' }, x => { x.start.executable = true },
    x => { x.end.data[1] = 'base58' }, x => { x.start.data[0] = '' },
    x => { x.end.data[0] = 'AA==' },
    x => {
      const a = Buffer.from(x.end.data[0], 'base64')
      a[16] -= 1
      x.end.data[0] = a.toString('base64')
    }
  ]
  for (const edit of changes) assert.throws(() => verify(changed(edit)))
})

test('a 165-byte account differs by 1,284,805 lamports', () => {
  const row = verify(recorded).rows.find(x => x.bytes === 165)
  assert.equal(row.legacy - row.quoted, 1_284_805)
  assert.equal((100 * (row.legacy - row.quoted) / row.legacy).toFixed(2), '63.00')
})

test('one genesis check and two account reads bracket the four quotes', async () => {
  const calls = []
  const request = async (url, options) => {
    assert.equal(url, recorded.endpoint)
    assert.equal(options.method, 'POST')
    const {method, params, id} = JSON.parse(options.body)
    calls.push(method)
    assert.equal(id, calls.length)
    let result
    if (method === 'getGenesisHash') result = recorded.genesis
    else if (method === 'getAccountInfo') {
      assert.equal(params[0], recorded.address)
      assert.equal(params[1].commitment, 'finalized')
      assert.equal(params[1].encoding, 'base64')
      assert.equal(params[1].minContextSlot, id === 2 ? undefined : recorded.start.slot)
      const {slot, ...value} = id === 2 ? recorded.start : recorded.end
      result = {context: {slot}, value}
    } else {
      assert.equal(method, 'getMinimumBalanceForRentExemption')
      assert.equal(params[1].commitment, 'finalized')
      result = recorded.balances[params[0]]
    }
    return Response.json({jsonrpc: '2.0', id, result})
  }
  const result = await capture(request)
  assert.deepEqual(verify(result), verify(recorded))
  assert.deepEqual(calls, ['getGenesisHash', 'getAccountInfo',
    ...Array(4).fill('getMinimumBalanceForRentExemption'), 'getAccountInfo'])
})

test('an unexpected genesis, RPC error or mismatched response stops the capture', async () => {
  for (const msg of [
    {jsonrpc: '2.0', id: 1, result: 'other'},
    {jsonrpc: '2.0', id: 1, error: {code: -32603}},
    {jsonrpc: '2.0', id: 2, result: recorded.genesis}
  ]) {
    let count = 0
    await assert.rejects(capture(async () => { count++; return Response.json(msg) }))
    assert.equal(count, 1)
  }
})

test('the 24-byte syscall structure and non-integral snapshots are outside this format', () => {
  for (const mutate of [
    buf => Buffer.concat([buf, Buffer.alloc(7)]),
    buf => { buf.writeDoubleLE(1.25, 8); return buf },
    buf => { buf.writeBigUInt64LE(1n << 62n, 0); return buf },
    buf => { buf[16] = 101; return buf }
  ]) {
    const sample = changed(x => {
      const b = mutate(Buffer.from(x.start.data[0], 'base64'))
      x.start.data[0] = x.end.data[0] = b.toString('base64')
    })
    assert.throws(() => verify(sample))
  }
})
