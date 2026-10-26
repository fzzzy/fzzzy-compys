#!/usr/bin/env node
/**
 * What is untested, and where.
 *
 * Run it from a project root once the tests have written their counters, or
 * hand it the directory:
 *
 *     node src/fzzzy-compys/scripts/gaps.mjs
 *     node src/fzzzy-compys/scripts/gaps.mjs ../.nyc_output
 *
 * It takes `istanbul-lib-coverage` and `istanbul-lib-source-maps` from the
 * consuming project rather than carrying its own: they have to agree with
 * whatever wrote the coverage, and the consumer is what decides that.
 *
 * It reports every kind of hole istanbul counts -- statements, branches and
 * functions -- because those are what the thresholds enforce. A report that
 * asks about only some of them can print "Nothing untested" while the check
 * beside it fails on a branch, which is worse than no report at all: it is a
 * report that lies.
 *
 * But only the outermost hole in any one place. A function that was never
 * called contains statements that never ran and branches never taken, and
 * listing all of them is one hole reported twenty times -- so anything whose
 * line falls inside something already reported is left out, functions first,
 * then branches, then statements.
 *
 * That rule is also what makes a `.vue` file readable, which used to need a
 * rule of its own. A template compiles to a render function, and most of what
 * it compiles to always runs -- `<div>` executes whenever the component
 * renders. The template lines that *do* mean something untested are a
 * `v-else` that never rendered, which is a branch, and a handler nobody
 * pressed or a `v-for` body over an empty list, which are functions. The
 * statements inside those sit within them and drop out on their own. Nothing
 * here has to know which half of the file it is looking at to get that right.
 *
 * The one thing the block still decides is wording: an uncovered function in
 * a template is a handler or a slot and has no name worth printing, and in a
 * script it has a name and that name is the whole of what you need to know.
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

/** How a never-taken branch of each kind is worth describing. */
const BRANCHES = {
  'default-arg': 'default value never needed',
  'binary-expr': 'one side of &&, || or ?? never evaluated',
  'cond-expr': 'one side of a conditional never taken',
  if: 'one way through an if never taken',
  switch: 'a case never reached',
}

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
  return found.length > 0
    ? found
    : [{ kind: 'script', from: 1, to: lines.length }]
}

const map = libCoverage.createCoverageMap({})
for (const n of fs.readdirSync(dir)) {
  if (n.endsWith('.json'))
    map.merge(JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8')))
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
  const kindAt = (line) =>
    where.find((b) => line >= b.from && line <= b.to)?.kind ?? 'script'
  const show = (n) => (lines[n - 1] ?? '').trim().slice(0, 48)

  // Everything uncovered, whichever half of the file it is in and whichever
  // of the three counters noticed. `rank` is what survives when two of them
  // notice the same hole: the function that was never called says more than
  // the statements inside it that consequently never ran.
  const found = []
  const add = (rank, loc, what) => {
    const line = loc.start.line
    found.push({ rank, line, to: Math.max(loc.end?.line ?? line, line), what })
  }

  for (const [id, n] of Object.entries(data.f)) {
    if (n !== 0) continue
    const fn = data.fnMap[id]
    const where = kindAt((fn.decl ?? fn.loc).start.line)
    add(
      0,
      fn.decl ?? fn.loc,
      where === 'template'
        ? 'never called (handler or slot)'
        : `${fn.name} never called`
    )
    // The body, so that everything inside an uncovered function drops out.
    found[found.length - 1].to = Math.max(
      found[found.length - 1].to,
      fn.loc.end?.line ?? found[found.length - 1].to
    )
  }

  for (const [id, counts] of Object.entries(data.b)) {
    const branch = data.branchMap[id]
    counts.forEach((n, i) => {
      if (n !== 0) return
      // The else an `if` doesn't have is recorded with an empty location,
      // {start: {}, end: {}}: it is the `if` itself that was half taken.
      const own = branch.locations?.[i]
      const loc = own?.start?.line === undefined ? branch.loc : own
      if (loc?.start?.line === undefined) return
      add(1, loc, BRANCHES[branch.type] ?? `${branch.type} never taken`)
    })
  }

  for (const [id, count] of Object.entries(data.s)) {
    if (count !== 0) continue
    add(2, data.statementMap[id], 'statement never run')
  }

  // Outermost first: by kind, then down the file, then widest of the ones
  // that start together.
  found.sort((a, b) => a.rank - b.rank || a.line - b.line || b.to - a.to)
  const kept = []
  for (const gap of found) {
    if (kept.some((k) => gap.line >= k.line && gap.line <= k.to)) continue
    kept.push(gap)
  }

  if (kept.length === 0) continue
  gaps += kept.length
  console.log(path.relative(root, file))
  const seen = new Set()
  for (const f of kept.sort((a, b) => a.line - b.line)) {
    const key = `${f.line}:${f.what}`
    if (seen.has(key)) continue
    seen.add(key)
    console.log(`  line ${String(f.line).padStart(3)}  ${f.what}`)
    console.log(`            ${show(f.line)}`)
  }
}
console.log(
  gaps === 0
    ? '\nNothing untested.'
    : `\n${gaps} untested place${gaps === 1 ? '' : 's'}.`
)
