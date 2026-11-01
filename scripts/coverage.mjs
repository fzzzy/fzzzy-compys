/**
 * Coverage from any number of runs, each mapped back to the source and then
 * merged by where things start in it. Shared by gaps.mjs and remap.mjs.
 *
 * Merged raw, as nyc and istanbul-lib-coverage do it, the counters of two
 * runs that compiled a file differently -- vitest and the browser make
 * different code of one .vue -- number different code, and the counts of one
 * land on the other's statements, against the wrong lines. So each run is
 * mapped back first.
 *
 * Mapped back, the two still need not agree on where a thing ends: one
 * compiler's source map can stop short of the end of a handler the other
 * maps in full, and istanbul, keying on the whole range, takes them for two
 * functions, one never called. So the merge here keys on where each starts
 * -- a statement, a function or a branch at one place in the source is the
 * same one, however much of it a map reached -- and keeps the fuller range.
 */
import fs from 'node:fs'
import path from 'node:path'
import libCoverage from 'istanbul-lib-coverage'
import { createSourceMapStore } from 'istanbul-lib-source-maps'

const at = (loc) => `${loc.start.line}:${loc.start.column}`
const fuller = (a, b) =>
  a.end?.column == null && b.end?.column != null ? b : a

/** Merge one remapped file's data into the union kept for its path. */
function add(union, data) {
  const into = (union[data.path] ??= {
    statements: new Map(),
    fns: new Map(),
    branches: new Map(),
  })
  for (const [id, loc] of Object.entries(data.statementMap)) {
    const key = at(loc)
    const was = into.statements.get(key)
    into.statements.set(key, {
      loc: was ? fuller(was.loc, loc) : loc,
      count: (was?.count ?? 0) + data.s[id],
    })
  }
  for (const [id, fn] of Object.entries(data.fnMap)) {
    const key = at(fn.loc)
    const was = into.fns.get(key)
    into.fns.set(key, {
      fn: was ? { ...was.fn, loc: fuller(was.fn.loc, fn.loc) } : fn,
      count: (was?.count ?? 0) + data.f[id],
    })
  }
  for (const [id, branch] of Object.entries(data.branchMap)) {
    const counts = data.b[id]
    const key = `${at(branch.loc)}:${branch.type}:${counts.length}`
    const was = into.branches.get(key)
    into.branches.set(key, {
      branch: was?.branch ?? branch,
      counts: was ? was.counts.map((n, i) => n + counts[i]) : [...counts],
    })
  }
}

/** The union as istanbul's own coverage data, one entry per file. */
function toCoverage(union) {
  const out = {}
  for (const [file, { statements, fns, branches }] of Object.entries(union)) {
    const data = {
      path: file,
      statementMap: {},
      s: {},
      fnMap: {},
      f: {},
      branchMap: {},
      b: {},
    }
    ;[...statements.values()].forEach(({ loc, count }, i) => {
      data.statementMap[i] = loc
      data.s[i] = count
    })
    ;[...fns.values()].forEach(({ fn, count }, i) => {
      data.fnMap[i] = fn
      data.f[i] = count
    })
    ;[...branches.values()].forEach(({ branch, counts }, i) => {
      data.branchMap[i] = branch
      data.b[i] = counts
    })
    out[file] = data
  }
  return libCoverage.createCoverageMap(out)
}

/** Every .json run in dir, each mapped back to the source, merged by start. */
export async function sourceCoverage(dir) {
  const union = {}
  for (const n of fs.readdirSync(dir)) {
    if (!n.endsWith('.json')) continue
    const raw = libCoverage.createCoverageMap(
      JSON.parse(fs.readFileSync(path.join(dir, n), 'utf8'))
    )
    const out = await createSourceMapStore().transformCoverage(raw)
    const mapped = out.map ?? out
    for (const file of mapped.files())
      add(union, mapped.fileCoverageFor(file).toJSON())
  }
  return toCoverage(union)
}
