// Verify a recorded Solana Rent account against four balance quotes.
// The default mode reads a local file. Only --live contacts the public RPC.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const endpoint = 'https://api.mainnet-beta.solana.com'
const genesis = '5eykt4UsFv8P8NJdTREpY1vzqKqZKvdpKuc147dw2N9d'
const address = 'SysvarRent111111111111111111111111111111111'
const owner = 'Sysvar1111111111111111111111111111111111111'
const commitment = 'finalized'
const sizes = [0, 82, 165, 1024]

function decode(account) {
  assert.equal(account.owner, owner)
  assert.equal(account.executable, false)
  assert(Array.isArray(account.data) && account.data.length === 2)
  const [base64, encoding] = account.data
  assert.equal(encoding, 'base64')
  const bytes = Buffer.from(base64, 'base64')
  assert.equal(bytes.length, 17, 'Expected the serialized Rent account')
  assert.equal(bytes.toString('base64'), base64)
  const rate = Number(bytes.readBigUInt64LE(0))
  const threshold = bytes.readDoubleLE(8)
  const burn = bytes.readUInt8(16)
  assert(Number.isSafeInteger(rate) && rate > 0)
  assert([1, 2].includes(threshold), 'Only the two documented whole-number thresholds are supported')
  assert(burn <= 100)
  return {
    lamportsPerByteYear: rate,
    exemptionThreshold: threshold,
    thresholdBits: '0x' + bytes.readBigUInt64LE(8).toString(16),
    burnPercent: burn
  }
}

export function verify(x) {
  assert.equal(x.endpoint, endpoint)
  assert.equal(x.genesis, genesis)
  assert.equal(x.address, address)
  assert.equal(x.commitment, commitment)
  for (const slot of [x.start.slot, x.end.slot]) assert(Number.isSafeInteger(slot) && slot > 0)
  assert(x.start.slot <= x.end.slot, 'Slot order reversed')
  const actual = decode(x.start)
  assert.deepEqual(decode(x.end), actual, 'Rent changed during capture')
  assert.equal(x.start.data[0], x.end.data[0])
  assert.equal(typeof x.checkedUTC, 'string')
  assert.equal(new Date(x.checkedUTC).toISOString(), x.checkedUTC)
  assert.deepEqual(Object.keys(x.balances), sizes.map(String))
  const rows = sizes.map(size => {
    const quoted = x.balances[size]
    const expected = (size + 128) * actual.lamportsPerByteYear * actual.exemptionThreshold
    assert(Number.isSafeInteger(expected))
    assert.equal(quoted, expected, 'RPC and Rent sysvar disagree for ' + size + ' bytes')
    return {bytes: size, quoted, legacy: (size + 128) * 3480 * 2}
  })
  return {slots: [x.start.slot, x.end.slot], ...actual, rows}
}

export async function capture(request = fetch) {
  let id = 0
  async function rpc(method, params) {
    const res = await request(endpoint, {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(12000),
      headers: {'content-type': 'application/json'},
      body: JSON.stringify({jsonrpc: '2.0', id: ++id, method, params})
    })
    if (!res.ok) throw Error('RPC HTTP ' + res.status)
    const j = await res.json()
    assert.equal(j.jsonrpc, '2.0')
    assert.equal(j.id, id)
    if (j.error) throw Error('RPC ' + method + ' error ' + j.error.code)
    return j.result
  }

  const observedGenesis = await rpc('getGenesisHash', [])
  assert.equal(observedGenesis, genesis, 'Expected Solana mainnet-beta')
  async function read(minContextSlot) {
    const j = await rpc('getAccountInfo', [address, {commitment, encoding: 'base64', minContextSlot}])
    const {owner, executable, data} = j.value
    return {slot: j.context.slot, owner, executable, data}
  }
  const start = await read()
  const balances = {}
  for (const size of sizes) {
    balances[size] = await rpc('getMinimumBalanceForRentExemption', [size, {commitment}])
  }
  const end = await read(start.slot)
  const x = {
    endpoint, commitment, address, genesis: observedGenesis,
    start, end, balances, checkedUTC: new Date().toISOString()
  }
  verify(x)
  return x
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const args = process.argv.slice(2)
  if (args.length === 1 && args[0] === '--live') {
    console.log(JSON.stringify(await capture(), null, 2))
  } else {
    assert(args.length === 0 || (args.length === 2 && args[0] === '--check'),
      'usage: node rent.mjs [--live | --check FILE]')
    const path = args[1] ?? new URL('mainnet-rent.json', import.meta.url)
    console.log(JSON.stringify(verify(JSON.parse(readFileSync(path, 'utf8'))), null, 2))
  }
}
