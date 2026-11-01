#!/usr/bin/env node
/**
 * Coverage mapped back to the source, then merged: one file nyc can report.
 *
 *     node src/fzzzy-compys/scripts/remap.mjs ../.nyc_output ../.nyc_output_remapped
 *     npx nyc report --temp-dir ../.nyc_output_remapped ...
 *
 * nyc merges the raw counters first and maps the result afterwards, which is
 * right only while every run compiled each file the same way. Two that did
 * not -- vitest and the browser make different code of one .vue -- number
 * different code with the same counters: merged raw, the counts of one land
 * on the other's statements, against the wrong lines. coverage.mjs maps each
 * run back to the source first, and merges by position there. What this
 * writes has no source maps left in it, so nyc reports it as it is.
 *
 * Like gaps.mjs, it takes istanbul-lib-coverage and istanbul-lib-source-maps
 * from the consuming project.
 */
import fs from 'node:fs'
import path from 'node:path'
import { sourceCoverage } from './coverage.mjs'

const [from, to] = process.argv.slice(2)
if (!from || !to) {
  console.error('usage: remap.mjs <raw coverage dir> <output dir>')
  process.exit(1)
}

const merged = await sourceCoverage(from)

fs.rmSync(to, { recursive: true, force: true })
fs.mkdirSync(to, { recursive: true })
fs.writeFileSync(
  path.join(to, 'coverage.json'),
  JSON.stringify(merged.toJSON())
)
