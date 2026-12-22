import {test} from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {checkLog, table, totals} from './check.mjs'

const csv = readFileSync(new URL('results.csv', import.meta.url), 'utf8')
const rows = table(csv)
// Four lines from the SumBench.lean log on Lean 4.36.0 at 8f80711.
const log = `WordChecks.exactEntry, 79 insns, 0 heap bytes, CU by case [45, 45, 45, 45, 45, 26, 44, 26, 22]
WordChecks.Bench.handExact, 85 insns, 0 heap bytes, CU by case [100, 100, 100, 100, 100, 49, 97, 49, 22]
WordChecks.thresholdEntry, 96 insns, 0 heap bytes, CU by case [51, 51, 51, 51, 51, 52, 53, 59, 22]
WordChecks.Bench.handThreshold, 74 insns, 0 heap bytes, CU by case [105, 105, 105, 105, 105, 105, 105, 105, 22]`
const lines = log.split('\n')

test('the nine cases sum to the reported totals', () => {
  assert.deepEqual(totals(rows), [343, 717, 441, 862])
})

test('reports may arrive out of order, with CRLF or a diagnostic prefix', () => {
  checkLog('info: ' + [...lines].reverse().join('\r\ninfo: '), rows)
})

test('shifting CU within one column leaves the total unchanged but fails the check', () => {
  assert.throws(() => checkLog(log.replace('45, 45', '44, 46'), rows), /exactEntry\/zero/)
})

test('missing, duplicate or unknown programs cannot replace a run', () => {
  for (const bad of [lines.slice(1).join('\n'), log.replace('handExact', 'exactEntry'),
    log.replace('handThreshold', 'differentProgram'), log + '\n' + lines[0]]) {
    assert.throws(() => checkLog(bad, rows))
  }
})

test('code size, heap allocation and truncated case lists are checked', () => {
  for (const bad of [log.replace('79 insns', '80 insns'), log.replace('0 heap', '1 heap'),
    log.replace(', 22]', ']')]) assert.throws(() => checkLog(bad, rows))
})

test('reject mislabeled, partial and non-integral data', () => {
  for (const bad of [csv.replace('limit', 'last'), csv.replace('zero,45,', 'zero,'),
    csv.replace('zero,45', 'zero,4.5'), csv.replace('zero,45', 'zero,4097')]) {
    assert.throws(() => table(bad))
  }
})
