// Read either the published measurements or a new SumBench.lean log.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const programs = ['exactEntry', 'handExact', 'thresholdEntry', 'handThreshold']
const instructions = [79, 85, 96, 74]
const cases = ['zero', 'equal', 'above', 'below', 'limit', 'early', 'last', 'repeat', 'short']

function cu(value) {
  assert.match(value, /^[1-9]\d*$/)
  assert(Number(value) <= 4096, 'price exceeds the initial CU budget')
  return Number(value)
}

export function table(csv) {
  const [header, ...rows] = csv.trimEnd().split(/\r?\n/)
  assert.equal(header, ['case', ...programs].join(','))
  assert.equal(rows.length, cases.length)
  return rows.map((line, i) => {
    const [name, ...prices] = line.split(',')
    assert.equal(name, cases[i])
    assert.equal(prices.length, programs.length)
    return prices.map(cu)
  })
}

export function checkLog(log, rows) {
  const seen = new Set()
  const lines = log.split(/\r?\n/).filter(line => line.includes('CU by case'))
  assert.equal(lines.length, programs.length, 'expected four program reports')
  for (const line of lines) {
    const match = line.match(/\b(\w+), (\d+) insns, (\d+) heap bytes, CU by case #?\[([0-9, ]+)\]\s*$/)
    assert(match, 'unexpected report: ' + line)
    const [, name, size, heap, list] = match
    const p = programs.indexOf(name)
    assert(p >= 0 && !seen.has(name), 'unknown or repeated program: ' + name)
    seen.add(name)
    assert.equal(size, String(instructions[p]), name + ' instruction count')
    assert.equal(heap, '0', name + ' heap')
    const values = list.split(',').map(x => cu(x.trim()))
    assert.equal(values.length, cases.length)
    values.forEach((cost, i) => assert.equal(cost, rows[i][p], name + '/' + cases[i]))
  }
}

export function totals(rows) {
  return programs.map((_, p) => rows.reduce((total, row) => total + row[p], 0))
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  assert(process.argv.length <= 3, 'usage: node check.mjs [SumBench.log]')
  const rows = table(readFileSync(new URL('results.csv', import.meta.url), 'utf8'))
  const sums = totals(rows)
  assert.deepEqual(sums, [343, 717, 441, 862])
  if (process.argv[2]) {
    checkLog(readFileSync(process.argv[2], 'utf8'), rows)
    console.log('Log matches all 36 CU measurements, all instruction counts and heap sizes.')
  } else {
    console.log('Reading published measurements only. Pass a Lean log to compare a new run.')
  }
  for (const p of [0, 2]) {
    const change = 100 * (sums[p] / sums[p + 1] - 1)
    console.log(programs[p], sums[p], 'CU vs', programs[p + 1], sums[p + 1], 'CU', change.toFixed(2) + '%')
  }
}
