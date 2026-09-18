#!/usr/bin/env node
/**
 * What is untested, asked the right way for each half of a component.
 *
 * Here rather than copied into each project, because it is the same in all
 * of them. Run it from a project root once the tests have written their
 * counters, or hand it the directory:
 *
 *     node src/fzzzy-compys/scripts/gaps.mjs
 *     node src/fzzzy-compys/scripts/gaps.mjs ../.nyc_output
 *
 * It takes `istanbul-lib-coverage` and `istanbul-lib-source-maps` from the
 * consuming project rather than carrying its own: they have to agree with
 * whatever wrote the coverage, and the consumer is what decides that.
 *
 * A `.vue` file is two languages in one and they fail differently.
 *
 * In `<script>`, a statement is the unit: either it ran or it did not, and
 * an uncovered statement is a thing you can go and write a test for. A
 * statement rather than a line because two of them can share a line, and the
 * coarser question would then miss one.
 *
 * In `<template>`, a line is the wrong unit. Most template lines compile to
 * render code that always runs -- `<div>` is executed whenever the component
 * renders -- so counting them tells you nothing and dilutes everything. And
 * the lines that *do* represent untested behaviour are invisible as lines:
 * a `v-else` that never renders has no line entry at all, only a branch that
 * was never taken. Same for a handler nobody fired, which is a function that
 * was never called.
 *
 * So: lines for script, branches and functions for template. Both come from
 * the same coverage; this only asks each half the question it can answer.
 */
import fs from 'node:fs'
import path from 'node:path'
import libCoverage from 'istanbul-lib-coverage'
import { createSourceMapStore } from 'istanbul-lib-source-maps'

/**
 * Where the coverage is: given as an argument, or found by walking up from
 * wherever this was run. A consumer keeps `.nyc_output` at its own root,
 * which is several levels above this file inside the submodule -- so the
 * path cannot be written down here.
 */
function findCoverage(from) {
  let at = path.resolve(from)
  for (;;) {
    const here = path.join(at, '.nyc_output')
    if (fs.existsSync(here)) return { dir: here, root: at }
    const up = path.dirname(at)
    if (up === at) return null
    at = up
  }
}

const given = process.argv[2]
const found = given
  ? { dir: path.resolve(given), root: path.dirname(path.resolve(given)) }
  : findCoverage(process.cwd())

if (!found || !fs.existsSync(found.dir)) {
  console.error(
    'No .nyc_output found. Run the tests first, or say where it is:\n' +
      '  node <path to>/gaps.mjs path/to/.nyc_output'
  )
  process.exit(1)
}
const { dir, root } = found

/** Where each block of an SFC begins and ends. A plain file is all script. */
function blocks(source) {
  const lines = source.split('\n')
  const found = []
  let open = null
  lines.forEach((text, i) => {
    const start = /^<(template|script|style)\b/.exec(text)
    if (start && !open) {
      open = { kind: start[1], from: i + 1 }
      return
    }
    if (open && new RegExp(`^</${open.kind}>`).test(text)) {
      found.push({ ...open, to: i + 1 })
      open = null
    }
  })
  return found.length > 0 ? found : [{ kind: 'script', from: 1, to: lines.length }]
}

const map = libCoverage.createCoverageMap({})
for (const n of fs.readdirSync(dir)) {
  if (n.endsWith('.json')) map.merge(JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8')))
}
const out = await createSourceMapStore().transformCoverage(map)
const remapped = out.map ?? out

let gaps = 0
for (const file of remapped.files().sort()) {
  const fc = remapped.fileCoverageFor(file)
  const data = fc.toJSON()
  const source = fs.readFileSync(file, 'utf8')
  const lines = source.split('\n')
  const where = blocks(source)
  const kindAt = (line) => where.find((b) => line >= b.from && line <= b.to)?.kind ?? 'script'
  const show = (n) => (lines[n - 1] ?? '').trim().slice(0, 48)

  const found = []

  // Script: a statement that never ran.
  for (const [id, count] of Object.entries(data.s)) {
    if (count !== 0) continue
    const line = data.statementMap[id].start.line
    if (kindAt(line) !== 'script') continue
    found.push({ line, what: 'statement never run' })
  }

  // Template: a branch never taken, or a handler never called.
  for (const [id, counts] of Object.entries(data.b)) {
    const branch = data.branchMap[id]
    counts.forEach((n, i) => {
      if (n !== 0) return
      const loc = branch.locations?.[i]
      const line = loc?.start?.line
      if (line === undefined || kindAt(line) !== 'template') return
      found.push({ line, what: `${branch.type} never taken` })
    })
  }
  for (const [id, n] of Object.entries(data.f)) {
    if (n !== 0) continue
    const fn = data.fnMap[id]
    const line = (fn.decl ?? fn.loc).start.line
    if (kindAt(line) !== 'template') continue
    found.push({ line, what: 'never called (handler or slot)' })
  }

  if (found.length === 0) continue
  gaps += found.length
  console.log(path.relative(root, file))
  const seen = new Set()
  for (const f of found.sort((a, b) => a.line - b.line)) {
    const key = `${f.line}:${f.what}`
    if (seen.has(key)) continue
    seen.add(key)
    console.log(`  line ${String(f.line).padStart(3)}  ${f.what}`)
    console.log(`            ${show(f.line)}`)
  }
}
console.log(gaps === 0 ? '\nNothing untested.' : `\n${gaps} untested place${gaps === 1 ? '' : 's'}.`)
