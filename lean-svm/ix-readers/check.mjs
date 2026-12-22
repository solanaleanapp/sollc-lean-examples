// Compare compiler artifacts as data. No emitted program is loaded or executed.
import {strict as assert} from 'node:assert'
import {createHash} from 'node:crypto'
import {existsSync, readFileSync, realpathSync, statSync} from 'node:fs'
import {join} from 'node:path'
import {pathToFileURL} from 'node:url'

const digest = data => createHash('sha256').update(data).digest('hex')
export const results = JSON.parse(readFileSync(new URL('./results.json', import.meta.url)))
const expected = [
  ...['read16', 'read32', 'read64', 'readKey', 'query64', 'queryKey', 'queryByte', 'queryWord']
    .map(name => 'ReaderChecks.' + name),
  'Examples.DslCertGate.certGateIxSysvar',
  'Examples.DslCertGate.dslCertGateEntrypoint'
]

function separate(a, b) {
  const left = statSync(a, {bigint: true})
  const right = statSync(b, {bigint: true})
  assert(left.isFile() && right.isFile(), 'Expected regular files')
  assert(realpathSync(a) !== realpathSync(b) && (left.dev !== right.dev || left.ino !== right.ino),
    'Expected independent ELF files for ' + a)
}

export function verifyPair(a, b, expected) {
  separate(a, b)
  const left = readFileSync(a)
  const right = readFileSync(b)
  const entry = expected.entry
  for (const data of [left, right]) {
    assert(data.length >= 64 && data.readUInt32BE(0) === 0x7f454c46,
      'Missing ELF header for ' + entry)
  }
  if (!left.equals(right)) {
    const common = Math.min(left.length, right.length)
    let index = 0
    while (index < common && left[index] === right[index]) index++
    throw Error(entry + ' differs at byte ' + index + ' (' + left.length + ' and ' + right.length + ' bytes)')
  }
  assert.equal(left.length, expected.elfBytes, 'Unexpected size for ' + entry)
  assert.equal(digest(left), expected.sha256, 'Both artifacts differ from the recorded output for ' + entry)
  return {entry, bytes: left.length, sha256: expected.sha256}
}

export function verifyManifest(record = results) {
  assert.deepEqual(record.programs.map(p => p.entry), expected)
  for (const p of record.programs) {
    assert.match(p.sha256, /^[a-f0-9]{64}$/)
    assert(Number.isSafeInteger(p.elfBytes) && p.elfBytes >= 64)
    assert(Number.isSafeInteger(p.instructions) && p.instructions > 0)
    assert(Number.isSafeInteger(p.stackBytes) && p.stackBytes >= 0)
    assert.equal(p.heapBytes, 0)
  }
  assert.equal(Object.keys(record.harness).length, 2)
  for (const file of ['Emit162.lean', 'Compat162.lean']) {
    const body = readFileSync(new URL('./' + file, import.meta.url))
    assert.equal(digest(body), record.harness[file], 'Changed harness ' + file)
  }
  return expected.length
}

export function checkSources(before, after) {
  assert.notEqual(realpathSync(before), realpathSync(after), 'Expected separate source trees')
  for (const [file, original, revised] of results.sources) {
    if (original === null) {
      assert(!existsSync(join(before, file)), 'Expected a new file at ' + file)
    } else {
      assert.equal(digest(readFileSync(join(before, file))), original, 'Unexpected baseline for ' + file)
    }
    assert.equal(digest(readFileSync(join(after, file))), revised, 'Unexpected revision for ' + file)
  }
}

export function compare(before, after) {
  verifyManifest()
  return results.programs.map(entry => {
    const name = entry.entry + '.so'
    return verifyPair(join(before, name), join(after, name), entry)
  })
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [mode, before, after] = process.argv.slice(2)
  const count = verifyManifest()
  if (process.argv.length === 2) {
    console.log('Recorded ' + count + ' pairs. Both Lean harness hashes match. No local ELF files checked.')
  } else {
    assert(process.argv.length === 5 && ['--sources', '--elf'].includes(mode),
      'Usage: node check.mjs [--sources BASE_SDK NEW_SDK | --elf BASE_OUTPUT NEW_OUTPUT]')
    if (mode === '--sources') {
      checkSources(before, after)
      console.log('The three SDK source paths match the recorded patch.')
    } else {
      console.table(compare(before, after))
    }
  }
}
