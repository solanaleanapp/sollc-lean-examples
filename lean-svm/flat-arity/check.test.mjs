import {test} from 'node:test'
import {strict as assert} from 'node:assert'
import {createHash} from 'node:crypto'
import {mkdtempSync, readFileSync, writeFileSync, unlinkSync, rmdirSync} from 'node:fs'
import {join} from 'node:path'
import {tmpdir} from 'node:os'
import {verifyManifest, verifyPair, results, compare} from './check.mjs'

const sha = bytes => createHash('sha256').update(bytes).digest('hex')

// Synthetic bytes exercise comparison and diagnostics only.
function fixture(t) {
  const path = mkdtempSync(join(tmpdir(), 'flat-arity-'))
  const a = join(path, 'first.bin')
  const b = join(path, 'second.bin')
  const bytes = Buffer.alloc(128, 0)
  bytes.writeUInt32BE(0x7f454c46)
  writeFileSync(a, bytes)
  writeFileSync(b, bytes)
  t.after(() => {
    unlinkSync(a)
    unlinkSync(b)
    rmdirSync(path)
  })
  const expected = {entry: 'fixture', elfBytes: bytes.length, sha256: sha(bytes)}
  return {a, b, bytes, expected, path}
}

test('records the twelve expected entries and both Lean source hashes', () => {
  assert.equal(verifyManifest(), 12)
  const compatibility = readFileSync(new URL('./Compat163B.lean', import.meta.url), 'utf8')
  assert.equal(compatibility.match(/^theorem /gm)?.length, 18)
  assert.equal(compatibility.match(/:= rfl$/gm)?.length, 10)
  assert.equal(compatibility.match(/^#guard_msgs in$/gm)?.length, 2)
})

test('a missing row, duplicate name or changed input never passes', () => {
  for (const mutate of [
    x => x.programs.pop(),
    x => { x.programs[0].entry = x.programs[1].entry },
    x => { x.programs[0].heapBytes = 8 },
    x => { x.harness['Emit163.lean'] = '0'.repeat(64) }
  ]) {
    const x = structuredClone(results)
    mutate(x)
    assert.throws(() => verifyManifest(x))
  }
})

test('equal copies of the recorded bytes pass', t => {
  const {a, b, expected} = fixture(t)
  assert.equal(verifyPair(a, b, expected).sha256, expected.sha256)
})

test('one file read twice cannot be used for a comparison', t => {
  const {a, expected} = fixture(t)
  assert.throws(() => verifyPair(a, a, expected), /independent ELF/)
})

test('the first different byte and a shorter file are reported precisely', t => {
  const {a, b, bytes, expected} = fixture(t)
  bytes[73] = 9
  writeFileSync(b, bytes)
  assert.throws(() => verifyPair(a, b, expected), /differs at byte 73/)
  writeFileSync(b, bytes.subarray(0, 70))
  assert.throws(() => verifyPair(a, b, expected), /differs at byte 70/)
})

test('matching each other is insufficient if both differ from the recording', t => {
  const {a, b, bytes, expected} = fixture(t)
  bytes[119] = 4
  writeFileSync(a, bytes)
  writeFileSync(b, bytes)
  assert.throws(() => verifyPair(a, b, expected), /differ from the recorded output/)
})

test('reject a missing header or absent output on either side', t => {
  const {a, b, path, expected} = fixture(t)
  writeFileSync(b, Buffer.alloc(128))
  assert.throws(() => verifyPair(a, b, expected), /Missing ELF header/)
  assert.throws(() => compare(path, path), /ENOENT/)
})

test('identical size alone cannot distinguish reads of the first and last slots', () => {
  const a = results.programs.find(p => p.entry === 'FlatDispatchTests.slot5at0')
  const b = results.programs.find(p => p.entry === 'FlatDispatchTests.slot5at4')
  assert.equal(a.instructions, b.instructions)
  assert.equal(a.elfBytes, b.elfBytes)
  assert.notEqual(a.sha256, b.sha256)
})
