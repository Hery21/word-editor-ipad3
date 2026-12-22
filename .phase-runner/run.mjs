#!/usr/bin/env node
/**
 * phase-runner v2.3 — executes a declarative "phase plan" against the current git repo.
 * Zero dependencies (Node 18+ built-ins only). One file: no fsSteps.mjs or other helper needed.
 *
 * v2.3 (merges run 1 / run 2 / the v1.0 runner into one file):
 *   - move / remove steps built in (file or whole folder), dry-run aware, rolled back on failure.
 *   - jsonMerge step (deep merge, keeps key order and indentation, optional `remove` keys).
 *   - v1.0 plans still run: write / command / check / path / label / paths / as / message are translated.
 *   - Every step is validated BEFORE anything is edited (unknown type, missing field = stop at step 0).
 *   - Unknown flags are refused (a typo such as --dryrun no longer runs the plan for real).
 *   - git is called without a shell, so commit messages with quotes, $ or backticks are safe.
 *   - UTF-8 BOM is kept, rollback is byte-exact (binary files too) and runs newest-change-first.
 *   - Ctrl+C rolls back uncommitted edits and still writes the report.
 *   - --from=N recovers {{hash.<id>}} of skipped commit steps from git log.
 *   - replace no longer skips just because the replacement text already exists somewhere else.
 *   - removeLine / insertInBlock `optional` use the same tolerant matching as every other anchor.
 * v2.2: a markdown heading anchor ('### Phase 7') matches the same heading at any depth ('## Phase 7'), and a new
 *   `progress` entry takes the heading depth of its neighbours. `expect` checks do the same.
 * v2.1: line anchors also match with invisible/odd whitespace or different case; failed anchors list the closest
 *   lines with non-ASCII characters spelled out.
 *
 * Usage (from the repo root):
 *   node .phase-runner/run.mjs .phase-runner/plans/<plan>.plan.mjs [flags]
 *
 * Flags:
 *   --dry-run        Validate every edit in memory. Writes no source files, runs nothing, commits nothing.
 *   --no-verify      Skip "format", "run" and "verify" steps but still edit and commit.
 *   --from=N         Start at step N (1-based).
 *   --allow-dirty    Do not require a clean working tree at start.
 *   --keep           On failure keep the edited files instead of rolling them back.
 *   --full           verify runs the whole project (all tests, lint, format:check) instead of only changed files.
 *   --set=name=value Preset a {{name}} placeholder (repeatable).
 *   --help           Show usage.
 *
 * Step types (every step may also have `title`):
 *   expect        {file, exists?, contains?, notContains?}          precondition; failing stops the run
 *   note          {text}                                             print a message
 *   snapshot      {file, pattern?, context?=6, maxLines?=80}         copy code into the report
 *   create        {file, content, overwrite?}
 *   replace       {file, find, with, all?, optional?}                with: '' deletes
 *   replaceRegex  {file, pattern, flags?, with, optional?}
 *   insertAfter   {file, anchor, text, skipIfContains?, extraIndent?, optional?}
 *   insertBefore  {file, anchor, text, skipIfContains?, extraIndent?, optional?}
 *   insertInBlock {file, block, text, skipIfContains?, optional?}    insert at the end of a { … } block
 *   append        {file, text, skipIfContains?}
 *   moveLine      {file, line, after | before}
 *   removeLine    {file, line}
 *   addImport     {file, from, names?, default?, typeOnly?}
 *   jsonMerge     {file, value, remove?: ['a.b', …]}                 deep merge into a JSON file
 *   move          {from, to, overwrite?, optional?}                  file or folder
 *   remove        {file}                                             file or folder
 *   format        {}                                                 prettier (or plan.formatCommand) on changed files
 *   run           {cmd, tail?=6, failOn?, capture?, optional?}
 *   verify        {commands?}                                        scoped checks; --full / plan.verify for all
 *   progress      {file, entry?, before?, orAppend?}                 PROGRESS.md date, test counts, entry
 *   commit        {id?, files, message, allowEmpty?}                 stages ONLY `files`
 *
 * Placeholders: {{today}} {{startHead}} {{startedAt}} {{hash.<id>}} {{tests}} {{testFiles}}, plan.vars, --set.
 * Plan options: name, steps, vars, verify, formatCommand, commitTypes.
 *
 * Output: .phase-runner/logs/<plan>-<time>.log   (human readable)
 *         .phase-runner/reports/<plan>-<time>.json (send this back to the assistant)
 *
 * Safety: edits are idempotent (already applied = SKIP). A failed step stops the run and restores every file
 * changed since the last commit. Commits stage ONLY the files you list and abort if anything else is staged.
 */
import fs from 'node:fs'
import path from 'node:path'
import { spawnSync } from 'node:child_process'
import { pathToFileURL } from 'node:url'

const VERSION = '2.3'

// ───────────────────────── CLI ─────────────────────────
const USAGE =
  'Usage: node .phase-runner/run.mjs <plan.mjs> [--dry-run] [--no-verify] [--from=N] [--allow-dirty] [--keep] [--full] [--set=k=v]'
const argv = process.argv.slice(2)
const has = (f) => argv.includes(f)
if (has('--help') || has('-h')) {
  console.log(`${USAGE}\n\nThe header of run.mjs lists every flag, step type and placeholder.`)
  process.exit(0)
}
const KNOWN_FLAGS = new Set(['--dry-run', '--no-verify', '--allow-dirty', '--keep', '--full'])
const badFlags = argv.filter(
  (a) => a.startsWith('-') && !KNOWN_FLAGS.has(a) && !a.startsWith('--from=') && !a.startsWith('--set='),
)
if (badFlags.length) {
  console.error(`Unknown flag(s): ${badFlags.join(' ')}\n${USAGE}`)
  process.exit(2)
}
const planPath = argv.find((a) => !a.startsWith('-'))
const DRY = has('--dry-run')
const NO_VERIFY = has('--no-verify')
const ALLOW_DIRTY = has('--allow-dirty')
const KEEP = has('--keep')
const FULL = has('--full')
const fromArg = argv.find((a) => a.startsWith('--from='))
const FROM = fromArg ? Number(fromArg.slice('--from='.length)) : 1
const SETS = argv.filter((a) => a.startsWith('--set=')).map((a) => a.slice(6))
if (!planPath) {
  console.error(USAGE)
  process.exit(2)
}
if (!Number.isInteger(FROM) || FROM < 1) {
  console.error(`--from must be a whole number of 1 or more (got "${fromArg}")`)
  process.exit(2)
}
if (!fs.existsSync(path.resolve(planPath))) {
  console.error(`Plan file not found: ${planPath}`)
  process.exit(2)
}

// ───────────────────────── Output, log file, report ─────────────────────────
const ROOT = process.cwd()
const startedAt = new Date()
const stamp = startedAt.toISOString().replace(/[:.]/g, '-')
const planName = path.basename(planPath).replace(/\.m?js$/, '')
const logDir = path.join(ROOT, '.phase-runner', 'logs')
const reportDir = path.join(ROOT, '.phase-runner', 'reports')
fs.mkdirSync(logDir, { recursive: true })
fs.mkdirSync(reportDir, { recursive: true })
const logFile = path.join(logDir, `${planName}-${stamp}${DRY ? '-dry' : ''}.log`)
const reportFile = path.join(reportDir, `${planName}-${stamp}${DRY ? '-dry' : ''}.json`)
const C = { g: '\x1b[32m', r: '\x1b[31m', y: '\x1b[33m', c: '\x1b[36m', d: '\x1b[2m', x: '\x1b[0m' }
const strip = (s) => String(s).replace(/\x1b\[[0-9;]*m/g, '')
function out(msg = '') {
  console.log(msg)
  fs.appendFileSync(logFile, strip(msg) + '\n')
}
const report = {
  plan: planName,
  runner: VERSION,
  mode: DRY ? 'dry-run' : NO_VERIFY ? 'no-verify' : 'full',
  startedAt: startedAt.toISOString(),
  status: 'running',
  startHead: null,
  endHead: null,
  failed: null,
  steps: [],
  vars: {},
  changedFiles: [],
  snapshots: [],
  git: '',
}
let reportWritten = false
function writeReport(status) {
  report.status = status
  report.durationSeconds = Math.round((Date.now() - startedAt.getTime()) / 1000)
  report.vars = Object.fromEntries(vars)
  report.changedFiles = [...allChanged].sort()
  if (!DRY) {
    report.git = git('log', '--oneline', '-n', '8').out.trim()
    report.endHead = git('rev-parse', '--short', 'HEAD').out.trim()
  }
  fs.writeFileSync(reportFile, JSON.stringify(report, null, 2))
  reportWritten = true
  out(`${C.d}  report: ${path.relative(ROOT, reportFile)}${C.x}`)
}

// ───────────────────────── Helpers ─────────────────────────
class StopError extends Error {}
const stop = (m) => {
  throw new StopError(m)
}
/** Strip common indentation + leading/trailing blank lines from multi-line template literals. */
function dedent(s) {
  if (typeof s !== 'string' || !s.includes('\n')) return s
  const lines = s.replace(/\r\n/g, '\n').split('\n')
  while (lines.length && !lines[0].trim()) lines.shift()
  while (lines.length && !lines[lines.length - 1].trim()) lines.pop()
  const ind = Math.min(...lines.filter((l) => l.trim()).map((l) => l.match(/^ */)[0].length))
  return lines.map((l) => l.slice(Number.isFinite(ind) ? ind : 0)).join('\n')
}
const squash = (s) => s.replace(/\s+/g, ' ').trim()
const indentOf = (line) => line.match(/^[ \t]*/)[0]
const count = (hay, needle) => (needle ? hay.split(needle).length - 1 : 0)
const pad = (n) => String(n).padStart(2, '0')
const today = `${startedAt.getFullYear()}-${pad(startedAt.getMonth() + 1)}-${pad(startedAt.getDate())}`
// {{today}}, {{startHead}}, {{startedAt}}, {{hash.<id>}}, {{tests}}, {{testFiles}}, plan.vars, --set
const vars = new Map([
  ['today', today],
  ['startedAt', startedAt.toISOString()],
])
function fill(v) {
  if (typeof v === 'string') {
    return v.replace(/\{\{\s*([\w.-]+)\s*\}\}/g, (m, k) => {
      if (vars.has(k)) return String(vars.get(k))
      if (DRY) return `<${k}>`
      return stop(`Unresolved placeholder ${m}`)
    })
  }
  if (Array.isArray(v)) return v.map(fill)
  if (v && typeof v === 'object' && !(v instanceof RegExp))
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, fill(x)]))
  return v
}
function sh(cmd) {
  const r = spawnSync(cmd, { shell: true, cwd: ROOT, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
  return { code: r.status ?? 1, out: `${r.stdout ?? ''}${r.stderr ?? ''}` }
}
/** git without a shell: arguments are passed as-is, so quotes, $ and backticks need no escaping. */
function git(...args) {
  const r = spawnSync('git', args, { cwd: ROOT, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
  return { code: r.status ?? 1, out: `${r.stdout ?? ''}${r.stderr ?? ''}`, stdout: r.stdout ?? '' }
}
const lines0 = (s) =>
  s
    .split('\n')
    .map((x) => x.trim())
    .filter(Boolean)
const tail = (s, n) => strip(s).trimEnd().split('\n').slice(-n).join('\n')
const q = (f) => `"${f}"`
function findCommit(message) {
  const hit = git('log', '--format=%h%x09%s', '-n', '200')
    .stdout.split('\n')
    .find((l) => l.split('\t')[1] === message)
  return hit ? hit.split('\t')[0] : null
}

// ───────────────────────── File layer (LF in memory, original EOL + BOM on disk, dry-run overlay) ─────────────────────────
const overlay = new Map() // dry-run only: abs -> {text, eol, bom}
const removed = new Set() // dry-run only: abs paths a move or remove has taken away
const touched = new Map() // abs -> original bytes (Buffer) | null (did not exist). Entries leave on commit.
const changedFiles = new Set() // repo-relative paths changed since the last commit (format / verify / commit)
const allChanged = new Set() // every repo-relative path this run changed (for the report)
const abs = (f) => path.resolve(ROOT, f)
const rel = (p) => path.relative(ROOT, p).split(path.sep).join('/')
const norm = (f) => rel(abs(f))
const isFileOnDisk = (p) => {
  try {
    return fs.statSync(p).isFile()
  } catch {
    return false
  }
}
const isDirOnDisk = (p) => {
  try {
    return fs.statSync(p).isDirectory()
  } catch {
    return false
  }
}
const existsFile = (f) => overlay.has(abs(f)) || (!removed.has(abs(f)) && isFileOnDisk(abs(f)))
/** Repo-relative paths of every file inside folder `f` (dry-run aware). */
function filesUnder(f) {
  const root = abs(f)
  const found = new Set()
  const walk = (d) => {
    let entries
    try {
      entries = fs.readdirSync(d, { withFileTypes: true })
    } catch {
      return
    }
    for (const e of entries) {
      if (e.name === '.git') continue
      const p = path.join(d, e.name)
      if (e.isDirectory()) walk(p)
      else if (!removed.has(p)) found.add(p)
    }
  }
  if (isDirOnDisk(root)) walk(root)
  for (const k of overlay.keys()) if (k.startsWith(root + path.sep)) found.add(k)
  return [...found].sort().map(rel)
}
const isDir = (f) => filesUnder(f).length > 0 || (!DRY && isDirOnDisk(abs(f)))
const exists = (f) => existsFile(f) || isDir(f)
function markChanged(f) {
  const r = norm(f)
  changedFiles.add(r)
  allChanged.add(r)
}
function read(f) {
  const p = abs(f)
  if (overlay.has(p)) return overlay.get(p)
  if (removed.has(p) || !isFileOnDisk(p)) stop(`File not found: ${f}`)
  let raw = fs.readFileSync(p, 'utf8')
  const bom = raw.charCodeAt(0) === 0xfeff
  if (bom) raw = raw.slice(1)
  return { text: raw.replace(/\r\n/g, '\n'), eol: raw.includes('\r\n') ? '\r\n' : '\n', bom }
}
/** Remember a file's original bytes the first time this run changes it. */
function remember(p, asMissing = false) {
  if (!touched.has(p)) touched.set(p, !asMissing && isFileOnDisk(p) ? fs.readFileSync(p) : null)
}
/** `fmt` is the object read() returned (keeps EOL and BOM); omit it for a new LF file. */
function write(f, text, fmt = {}) {
  const p = abs(f)
  markChanged(f)
  const eol = fmt.eol ?? '\n'
  if (DRY) {
    removed.delete(p)
    overlay.set(p, { text, eol, bom: Boolean(fmt.bom) })
    return
  }
  remember(p)
  fs.mkdirSync(path.dirname(p), { recursive: true })
  fs.writeFileSync(p, (fmt.bom ? '\uFEFF' : '') + text.replace(/\n/g, eol))
}
/** Remove `dir` and every parent that is now empty, never going above the repo root. */
function pruneEmptyDirs(dir) {
  let d = dir
  while (d.startsWith(ROOT + path.sep)) {
    try {
      if (fs.readdirSync(d).length) break
      fs.rmdirSync(d)
    } catch {
      break
    }
    d = path.dirname(d)
  }
}
function moveFile(a, b) {
  const pa = abs(a)
  const pb = abs(b)
  markChanged(a)
  markChanged(b)
  if (DRY) {
    overlay.set(pb, read(a))
    overlay.delete(pa)
    removed.add(pa)
    removed.delete(pb)
    return
  }
  const caseOnly = pa.toLowerCase() === pb.toLowerCase() // Windows / macOS rename of letter case only
  remember(pa)
  remember(pb, caseOnly)
  fs.mkdirSync(path.dirname(pb), { recursive: true })
  fs.renameSync(pa, pb)
  pruneEmptyDirs(path.dirname(pa))
}
function deleteFile(f) {
  const p = abs(f)
  markChanged(f)
  if (DRY) {
    overlay.delete(p)
    removed.add(p)
    return
  }
  remember(p)
  fs.rmSync(p, { force: true })
  pruneEmptyDirs(path.dirname(p))
}
/** Restore every file changed since the last commit, newest change first. */
function rollback() {
  for (const [p, original] of [...touched].reverse()) {
    try {
      if (original === null) {
        fs.rmSync(p, { force: true })
        pruneEmptyDirs(path.dirname(p))
      } else {
        fs.mkdirSync(path.dirname(p), { recursive: true }) // a move or remove may have taken the folder away
        fs.writeFileSync(p, original)
      }
    } catch (e) {
      out(`${C.r}   could not restore ${rel(p)}: ${e.message}${C.x}`)
    }
  }
  touched.clear()
}

// ───────────────────────── Text helpers ─────────────────────────
/** Index of the `}` closing the first `{` at or after `from`. Skips comments and string literals. */
function findBlockEnd(src, from) {
  let depth = 0
  for (let i = from; i < src.length; i++) {
    const ch = src[i]
    const nx = src[i + 1]
    if (ch === '/' && nx === '/') {
      i = src.indexOf('\n', i)
      if (i < 0) break
      continue
    }
    if (ch === '/' && nx === '*') {
      i = src.indexOf('*/', i + 2)
      if (i < 0) break
      i++
      continue
    }
    if (ch === '`') {
      i++
      while (i < src.length && src[i] !== '`') {
        if (src[i] === '\\') i++
        i++
      }
      continue
    }
    if (ch === "'" || ch === '"') {
      // A quote cannot span lines, so a stray apostrophe in JSX text only hides the rest of its own line.
      i++
      while (i < src.length && src[i] !== ch && src[i] !== '\n') {
        if (src[i] === '\\') i++
        i++
      }
      continue
    }
    if (ch === '{') depth++
    else if (ch === '}') {
      depth--
      if (depth === 0) return i
    }
  }
  return -1
}
/** Lower-case, with every kind of odd or invisible space (non-breaking, zero-width, BOM) folded to one space. */
const fold = (s) =>
  s
    .replace(/[\u00a0\u1680\u2000-\u200b\u202f\u205f\u3000\ufeff]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase()
/** Non-ASCII characters written out as \uXXXX, so an invisible character shows up in an error message. */
const spellOut = (s) =>
  `"${s.replace(/[^\x20-\x7e]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, '0')}`).replace(/"/g, '\\"')}"`
/** The text of a markdown heading line without its leading hashes, folded; null when the line is not a heading. */
const headingText = (line) => {
  const m = line.match(/^\s*#{1,6}\s+(.*)$/)
  return m ? fold(m[1]) : null
}
/** Line indexes that contain the needle. Tried in order, stopping at the first that finds anything:
 *  exact text; text with odd or doubled spaces and different case ignored; and, when the needle is itself a
 *  markdown heading, any heading with the same words at ANY depth ('### Phase 7' finds '## Phase 7 — x'). */
function locate(lines, needle) {
  const exact = lines.map((l, i) => (l.includes(needle) ? i : -1)).filter((i) => i >= 0)
  if (exact.length) return { hits: exact, how: 'exact' }
  const f = fold(needle)
  if (!f) return { hits: [], how: 'exact' }
  const folded = lines.map((l, i) => (fold(l).includes(f) ? i : -1)).filter((i) => i >= 0)
  if (folded.length) return { hits: folded, how: 'folded' }
  const wanted = headingText(needle)
  if (wanted) {
    const word = /[a-z0-9]/
    const headings = lines
      .map((l, i) => {
        const h = headingText(l)
        return h !== null && h.startsWith(wanted) && !word.test(h[wanted.length] ?? '') ? i : -1
      })
      .filter((i) => i >= 0)
    if (headings.length) return { hits: headings, how: 'heading' }
  }
  return { hits: [], how: 'folded' }
}
const found = (lines, needle) => locate(lines, needle).hits.length > 0
/** True when `needle` is in `text`, using the same tolerant matching as the line anchors. */
const hasText = (text, needle) => text.includes(needle) || (!needle.includes('\n') && found(text.split('\n'), needle))
/** Re-levels the markdown headings of `entry` so its first heading has `level` hashes; the others move with it. */
function shiftHeadings(entry, level) {
  const lines = entry.split('\n')
  const first = lines.map((l) => l.match(/^(#{1,6})\s/)).find(Boolean)
  if (!first) return entry
  const delta = level - first[1].length
  return lines
    .map((l) => {
      const m = l.match(/^(#{1,6})(\s.*)$/)
      return m ? `${'#'.repeat(Math.min(6, Math.max(1, m[1].length + delta)))}${m[2]}` : l
    })
    .join('\n')
}
/** A hint listing the lines that contain the needle's longest word, with odd characters spelled out. */
function nearLines(lines, needle) {
  const word = (fold(needle).match(/[a-z0-9]{3,}/g) ?? []).sort((a, b) => b.length - a.length)[0]
  if (!word) return ''
  const shown = lines
    .map((l, i) => ({ l, i }))
    .filter((x) => fold(x.l).includes(word))
    .slice(0, 6)
    .map((x) => `\n      line ${x.i + 1}: ${spellOut(x.l.slice(0, 120))}`)
  return shown.length
    ? `\n   Closest lines containing "${word}":${shown.join('')}`
    : `\n   No line contains "${word}" at all.`
}
function uniqueLine(lines, needle, what) {
  const { hits } = locate(lines, needle)
  if (hits.length === 0) stop(`${what}: no line contains «${needle}»${nearLines(lines, needle)}`)
  if (hits.length > 1)
    stop(
      `${what}: «${needle}» matches ${hits.length} lines (lines ${hits.map((i) => i + 1).join(', ')}) — make the anchor more specific`,
    )
  return hits[0]
}
const reindent = (text, indent) =>
  text
    .split('\n')
    .map((l) => (l.trim() ? indent + l : ''))
    .join('\n')
/** Line indexes where the needle lines match the file lines ignoring indentation. */
function looseLocate(lines, needleLines) {
  const hits = []
  for (let i = 0; i + needleLines.length <= lines.length; i++) {
    if (needleLines.every((n, j) => lines[i + j].trim() === n.trim())) hits.push(i)
  }
  return hits
}
/** True when `needle` occurs in `hay` as a whole token sequence (not as part of a longer word). */
function containsBounded(hay, needle) {
  if (!needle) return true
  const word = /[A-Za-z0-9_$]/
  for (let at = hay.indexOf(needle); at >= 0; at = hay.indexOf(needle, at + 1)) {
    const before = hay[at - 1]
    const after = hay[at + needle.length]
    if (word.test(needle[0]) && before && word.test(before)) continue
    if (word.test(needle[needle.length - 1]) && after && word.test(after)) continue
    return true
  }
  return false
}
function alreadyThere(text, s) {
  if (s.skipIfContains) return text.includes(s.skipIfContains)
  // Whitespace-insensitive, so it still matches after prettier re-wraps the code.
  return containsBounded(squash(text), squash(s.text))
}
function insertRelative(s, offset) {
  const f = read(s.file)
  if (alreadyThere(f.text, s)) return 'SKIP already present'
  const lines = f.text.split('\n')
  if (s.optional && !found(lines, s.anchor)) return 'SKIP anchor not found (optional)'
  const i = uniqueLine(lines, s.anchor, `${s.file} anchor`)
  const body = reindent(s.text, indentOf(lines[i]) + (s.extraIndent ?? ''))
  lines.splice(i + offset, 0, ...body.split('\n'))
  write(s.file, lines.join('\n'), f)
  return offset ? 'inserted after anchor' : 'inserted before anchor'
}
const isPlainObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)
/** Objects merge key by key (existing order kept, new keys appended); arrays and scalars are replaced. */
function deepMerge(base, patch) {
  if (!isPlainObject(base) || !isPlainObject(patch)) return structuredClone(patch)
  const outObj = structuredClone(base)
  for (const [k, v] of Object.entries(patch)) outObj[k] = deepMerge(base[k], v)
  return outObj
}
function unsetPath(obj, dotted) {
  const keys = dotted.split('.')
  const last = keys.pop()
  const parent = keys.reduce((o, k) => (isPlainObject(o) ? o[k] : undefined), obj)
  if (isPlainObject(parent)) delete parent[last]
}

// ───────────────────────── Step handlers ─────────────────────────
// Each returns a short status string; "SKIP …" means nothing needed doing.
const handlers = {
  /** Precondition (your "STEP 0"): {file, exists?, contains?, notContains?} — failing STOPs the run. */
  expect(s) {
    if (s.exists !== undefined && exists(s.file) !== s.exists)
      stop(`Expected ${s.file} ${s.exists ? 'to exist' : 'not to exist'}`)
    if (s.contains || s.notContains) {
      const { text } = read(s.file)
      for (const c of [].concat(s.contains ?? [])) if (!hasText(text, c)) stop(`${s.file} is missing expected text: ${c}`)
      for (const c of [].concat(s.notContains ?? [])) if (text.includes(c)) stop(`${s.file} unexpectedly contains: ${c}`)
    }
    return 'ok'
  },
  /** Print a message. */
  note(s) {
    return String(s.text)
  },
  /** Copy code into the report so the assistant can read it without you pasting files.
   *  {file, pattern?: string|RegExp, context?: 6, maxLines?: 80} — with a pattern, up to max(maxLines, 200) lines. */
  snapshot(s) {
    const { text } = read(s.file)
    const lines = text.split('\n')
    const max = s.maxLines ?? 80
    let picked
    if (s.pattern) {
      const ctx = s.context ?? 6
      const keep = new Set()
      const re = s.pattern instanceof RegExp ? new RegExp(s.pattern.source, s.pattern.flags.replace('g', '')) : null
      lines.forEach((l, i) => {
        if (re ? re.test(l) : l.includes(s.pattern))
          for (let k = Math.max(0, i - ctx); k <= Math.min(lines.length - 1, i + ctx); k++) keep.add(k)
      })
      picked = [...keep].sort((a, b) => a - b).map((i) => `${i + 1}: ${lines[i]}`)
      picked = picked.slice(0, Math.max(max, 200))
    } else picked = lines.slice(0, max).map((l, i) => `${i + 1}: ${l}`)
    report.snapshots.push({ file: s.file, pattern: s.pattern ? String(s.pattern) : null, text: picked.join('\n') })
    return `captured ${picked.length} line(s) of ${s.file}`
  },
  /** {file, content, overwrite?} */
  create(s) {
    const lf = s.content.replace(/\r\n/g, '\n')
    const content = s._raw ? lf : lf.replace(/\n*$/, '\n')
    if (isDir(s.file) && !existsFile(s.file)) stop(`${s.file} is a folder, not a file`)
    if (existsFile(s.file)) {
      const cur = read(s.file)
      if (cur.text === content) return 'SKIP identical file exists'
      if (!s.overwrite) stop(`${s.file} already exists with different content (set overwrite: true to replace)`)
      write(s.file, content, cur)
      return 'overwritten'
    }
    write(s.file, content, { eol: s.eol ?? '\n' })
    return 'created'
  },
  /** {file, find, with, all?, optional?} — exact text. A multi-line `find` also matches when only the
   *  indentation differs. `with: ''` deletes. */
  replace(s) {
    const f = read(s.file)
    const lines = f.text.split('\n')
    const n = count(f.text, s.find)
    const withCount = s.with.trim() ? count(f.text, s.with) : 0
    const inner = s.with ? count(s.with, s.find) : 0 // `find` occurring inside `with`, e.g. find 'a' with 'a b'
    if (inner > 0 && withCount > 0) {
      if (n - withCount * inner <= 0) return 'SKIP replacement already present'
      stop(`${s.file}: replacement is already present but «${s.find}» also occurs elsewhere — make it more specific`)
    }
    if (n === 0) {
      if (withCount > 0) return 'SKIP replacement already present'
      if (s.find.includes('\n')) {
        const needle = s.find.split('\n')
        const hits = looseLocate(lines, needle)
        if (hits.length === 1) {
          const at = hits[0]
          const body = s.with === '' ? [] : reindent(s.with, indentOf(lines[at])).split('\n')
          lines.splice(at, needle.length, ...body)
          write(s.file, lines.join('\n'), f)
          return 'replaced 1× (matched ignoring indentation)'
        }
        if (hits.length > 1)
          stop(`${s.file}: multi-line text matches ${hits.length} places — make it more specific:\n${s.find}`)
        if (s.with.trim() && looseLocate(lines, s.with.split('\n')).length) return 'SKIP replacement already present'
      }
      if (s.with === '') return 'SKIP already removed'
      if (s.optional) return 'SKIP text not found (optional)'
      stop(`${s.file}: text to replace not found:\n${s.find}`)
    }
    if (n > 1 && !s.all)
      stop(`${s.file}: text to replace matches ${n} times (set all:true or make it more specific):\n${s.find}`)
    write(s.file, f.text.split(s.find).join(s.with), f)
    return `replaced ${n}×`
  },
  /** {file, pattern: RegExp|string, flags?, with, optional?} — regex replace ($1 allowed in `with`). */
  replaceRegex(s) {
    const f = read(s.file)
    const re = s.pattern instanceof RegExp ? s.pattern : new RegExp(s.pattern, s.flags ?? 'm')
    if (!new RegExp(re.source, re.flags.replace('g', '')).test(f.text)) {
      if (s.optional) return 'SKIP pattern not found (optional)'
      stop(`${s.file}: pattern not found: ${re}`)
    }
    const next = f.text.replace(re, s.with)
    if (next === f.text) return 'SKIP already up to date'
    write(s.file, next, f)
    return 'replaced via regex'
  },
  /** {file, anchor, text, skipIfContains?, optional?} — insert after the single line containing `anchor`. */
  insertAfter(s) {
    return insertRelative(s, 1)
  },
  insertBefore(s) {
    return insertRelative(s, 0)
  },
  /** Insert at the END of a `{ … }` block, e.g. tests into describe('x', …). {file, block, text, skipIfContains?} */
  insertInBlock(s) {
    const f = read(s.file)
    if (alreadyThere(f.text, s)) return 'SKIP already present'
    const lines = f.text.split('\n')
    if (s.optional && !found(lines, s.block)) return 'SKIP block not found (optional)'
    const li = uniqueLine(lines, s.block, `${s.file} block`)
    const lineStart = lines.slice(0, li).join('\n').length + (li ? 1 : 0)
    const close = f.text.indexOf('{', lineStart) < 0 ? -1 : findBlockEnd(f.text, lineStart)
    if (close < 0) stop(`${s.file}: could not find the end of block «${s.block}»`)
    const closeLineStart = f.text.lastIndexOf('\n', close) + 1
    const before = f.text.slice(0, closeLineStart)
    const prevLine = before.trimEnd().split('\n').pop()
    const sep = prevLine.trimEnd().endsWith('{') ? '' : '\n'
    const body = reindent(s.text, indentOf(lines[li]) + '  ')
    write(s.file, `${before}${sep}${body}\n${f.text.slice(closeLineStart)}`, f)
    return 'inserted into block'
  },
  /** Append to the end of a file. {file, text, skipIfContains?} */
  append(s) {
    const f = read(s.file)
    if (alreadyThere(f.text, s)) return 'SKIP already present'
    write(s.file, s._raw ? f.text + s.text : `${f.text.replace(/\n*$/, '\n')}${s.text}\n`, f)
    return 'appended'
  },
  /** Move one line next to another. {file, line, after | before} */
  moveLine(s) {
    const f = read(s.file)
    const lines = f.text.split('\n')
    const from = uniqueLine(lines, s.line, `${s.file} line to move`)
    const moving = lines[from]
    const rest = lines.filter((_, i) => i !== from)
    const ai = uniqueLine(rest, s.after ?? s.before, `${s.file} move target`)
    rest.splice(s.after ? ai + 1 : ai, 0, moving)
    if (rest.join('\n') === f.text) return 'SKIP already in place'
    write(s.file, rest.join('\n'), f)
    return 'moved'
  },
  /** Delete the single line containing `line`. SKIP when none contains it. {file, line} */
  removeLine(s) {
    const f = read(s.file)
    const lines = f.text.split('\n')
    if (!found(lines, s.line)) return 'SKIP line not present'
    const at = uniqueLine(lines, s.line, `${s.file} line to remove`)
    lines.splice(at, 1)
    write(s.file, lines.join('\n'), f)
    return 'removed'
  },
  /** {file, from, names?: [], default?: 'X', typeOnly?: true} — merges into a matching import or adds one.
   *  A `import type {}` is only merged with typeOnly:true; a value import only with typeOnly unset. */
  addImport(s) {
    const f = read(s.file)
    const names = s.names ?? []
    const esc = s.from.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
    const re = new RegExp(
      `^import\\s+(type\\s+)?(?:([\\w$]+)\\s*,?\\s*)?(?:\\{([^}]*)\\})?\\s*from\\s*['"]${esc}['"];?[ \\t]*$`,
      'gm',
    )
    const plain = (n) => n.replace(/^type\s+/, '')
    const m = [...f.text.matchAll(re)].find((x) => Boolean(x[1]) === Boolean(s.typeOnly))
    if (m) {
      const have = (m[3] ?? '')
        .split(',')
        .map((x) => x.trim())
        .filter(Boolean)
      const missing = names.filter((n) => !have.some((h) => plain(h) === plain(n)))
      const needDefault = s.default && m[2] !== s.default
      if (!missing.length && !needDefault) return 'SKIP import already present'
      if (needDefault && m[2]) stop(`${s.file}: ${s.from} already has a different default import`)
      const all = [...have, ...missing]
      const semi = m[0].trim().endsWith(';') ? ';' : ''
      const def = needDefault ? s.default : m[2]
      const line = `import ${m[1] ?? ''}${def ? def + (all.length ? ', ' : '') : ''}${all.length ? `{ ${all.join(', ')} }` : ''} from '${s.from}'${semi}`
      write(s.file, f.text.replace(m[0], line), f)
      return 'merged into existing import'
    }
    const semi = /;\s*$/m.test(f.text.split('\n').find((l) => l.startsWith('import ')) ?? '') ? ';' : ''
    const line = `import ${s.typeOnly ? 'type ' : ''}${s.default ?? ''}${s.default && names.length ? ', ' : ''}${names.length ? `{ ${names.join(', ')} }` : ''} from '${s.from}'${semi}`
    const lines = f.text.split('\n')
    let last = -1
    lines.forEach((l, i) => {
      if (/^import\s/.test(l) || /^\}\s*from\s/.test(l)) last = i
    })
    lines.splice(last + 1, 0, line)
    write(s.file, lines.join('\n'), f)
    return 'import added'
  },
  /** Deep-merge `value` into a JSON file; `remove` lists dotted keys to delete. {file, value, remove?} */
  jsonMerge(s) {
    const f = read(s.file)
    let data
    try {
      data = JSON.parse(f.text)
    } catch (e) {
      stop(`${s.file} is not valid JSON (${e.message}) — JSON with comments cannot be merged; use replace`)
    }
    const next = deepMerge(data, s.value ?? {})
    for (const k of [].concat(s.remove ?? [])) unsetPath(next, k)
    if (JSON.stringify(next) === JSON.stringify(data)) return 'SKIP already up to date'
    const indent = (f.text.match(/^([ \t]+)"/m) ?? [null, '  '])[1]
    write(s.file, `${JSON.stringify(next, null, indent)}\n`, f)
    return 'merged'
  },
  /** Move or rename a file or a whole folder. {from, to, overwrite?, optional?} */
  move(s) {
    const from = norm(s.from)
    const to = norm(s.to)
    if (from === to) stop(`move: from and to are the same path (${from})`)
    const srcFile = existsFile(from)
    const srcDir = !srcFile && isDir(from)
    if (!srcFile && !srcDir) {
      if (exists(to)) return 'SKIP already moved'
      if (s.optional) return 'SKIP source not found (optional)'
      stop(`move: ${s.from} not found`)
    }
    if (srcDir && (to + '/').startsWith(from + '/')) stop(`move: cannot move ${from} into itself`)
    if (srcFile && isDir(to)) stop(`move: ${to} is a folder — give the full target file path`)
    const pairs = srcFile ? [[from, to]] : filesUnder(from).map((f) => [f, to + f.slice(from.length)])
    const caseOnly = from.toLowerCase() === to.toLowerCase()
    const clash = caseOnly ? [] : pairs.filter(([, b]) => existsFile(b))
    if (clash.length && !s.overwrite)
      stop(`move: target already exists: ${clash.map(([, b]) => b).join(', ')} (set overwrite: true to replace)`)
    for (const [a, b] of pairs) moveFile(a, b)
    return srcFile ? `moved to ${to}` : `moved ${pairs.length} file(s) to ${to}/`
  },
  /** Delete a file or a whole folder. SKIP when it is already gone. {file} */
  remove(s) {
    const f = norm(s.file)
    const files = existsFile(f) ? [f] : filesUnder(f)
    if (!files.length) return 'SKIP already removed'
    for (const x of files) deleteFile(x)
    return files.length === 1 && files[0] === f ? 'removed' : `removed ${files.length} file(s)`
  },
  /** Run prettier (or plan.formatCommand) on files changed since the last commit. */
  format(s, plan) {
    const files = [...changedFiles].filter((f) => existsFile(f) && /\.(tsx?|jsx?|mjs|cjs|json|css|md)$/.test(f))
    if (!files.length) return 'SKIP nothing to format'
    if (DRY) return `would format ${files.length} file(s)`
    if (NO_VERIFY) return 'SKIP --no-verify'
    const r = sh(`${plan.formatCommand ?? 'npx prettier --write'} ${files.map(q).join(' ')}`)
    if (r.code) stop(`Format failed:\n${tail(r.out, 30)}`)
    return `formatted ${files.length} file(s)`
  },
  /** Run one command. {cmd, tail?: 6, failOn?: RegExp, capture?: {name, regex} | [{name, regex}], optional?} */
  run(s) {
    if (DRY) return 'dry-run: not executed'
    if (NO_VERIFY) return 'SKIP --no-verify'
    const r = sh(s.cmd)
    if (r.code) {
      if (s.optional) return `exit ${r.code} (optional)`
      stop(`Command failed (exit ${r.code}): ${s.cmd}\n${tail(r.out, 40)}`)
    }
    const text = strip(r.out)
    if (s.failOn && s.failOn.test(text)) stop(`Output of "${s.cmd}" matched ${s.failOn}:\n${tail(r.out, 40)}`)
    for (const c of [].concat(s.capture ?? [])) {
      const m = text.match(c.regex)
      if (m) vars.set(c.name, m[1] ?? m[0])
      else out(`${C.y}    (could not capture "${c.name}")${C.x}`)
    }
    return `ok\n${C.d}${tail(r.out, s.tail ?? 6).replace(/^/gm, '      ')}${C.x}`
  },
  /** Run the plan's checks and capture {{tests}} / {{testFiles}}.
   *  Default = scoped to files changed since the last commit (+ full tsc). --full, plan.verify or step.commands
   *  run whole-project checks. Fails on a non-zero exit or on any "Unhandled Rejection/Error" in the output. */
  verify(s, plan) {
    if (DRY) return 'dry-run: not executed'
    if (NO_VERIFY) return 'SKIP --no-verify'
    const scoped = !FULL && !s.commands && !plan.verify
    const changed = [...changedFiles].filter((f) => existsFile(f))
    const code = changed.filter((f) => /\.(tsx?|jsx?)$/.test(f))
    const fmt = changed.filter((f) => /\.(tsx?|jsx?|mjs|cjs|json|css|md)$/.test(f))
    const list = (a) => a.map(q).join(' ')
    const cmds = scoped
      ? [
          ...(code.length ? [`npx vitest related --run --passWithNoTests --maxWorkers=2 ${list(code)}`] : []),
          ...(code.length ? [`npx eslint ${list(code)}`] : []),
          ...(fmt.length ? [`npx prettier --check ${list(fmt)}`] : []),
          'npx tsc -b',
        ]
      : (s.commands ?? plan.verify ?? ['npm test -- --maxWorkers=2', 'npm run lint', 'npm run format:check', 'npx tsc -b'])
    if (scoped) out(`${C.d}      scoped to ${changed.length} changed file(s); --full runs everything${C.x}`)
    for (const cmd of cmds) {
      const r = sh(cmd)
      const text = strip(r.out)
      if (r.code) stop(`Check failed (exit ${r.code}): ${cmd}\n${tail(r.out, 60)}`)
      const unhandled = text.match(
        /^.*(?:Vitest caught \d+ unhandled|[⎯=_-]{3,}\s*Unhandled (?:Rejection|Errors?)\s*[⎯=_-]{3,}).*$/im,
      )
      if (unhandled)
        stop(`"${cmd}" reported an unhandled error (matched: ${unhandled[0].trim()}):\n${tail(r.out, 60)}`)
      // A scoped run counts only some tests, so it must not overwrite the project totals in PROGRESS.md.
      if (scoped) continue
      const files = text.match(/Test Files\s+(?:\d+ failed \| )?(\d+) passed/)
      const tests = text.match(/Tests\s+(?:\d+ failed \| )?(\d+) passed/)
      if (files) vars.set('testFiles', files[1])
      if (tests) vars.set('tests', tests[1])
    }
    return scoped
      ? `ok  scoped (${code.length} code file(s), ${fmt.length} formatted file(s)) + full tsc`
      : `ok  ${vars.get('testFiles') ?? '?'} files / ${vars.get('tests') ?? '?'} tests`
  },
  /** Update docs/PROGRESS.md: today's date, test counts, and insert a new entry once.
   *  {file, entry, before: 'anchor' | ['anchor', …]}  — `entry` is markdown whose first line identifies it;
   *  `before` is the line (or a list of alternatives, tried in order) the entry is inserted above.
   *  When none of them exist the entry is appended at the end of the file (set `orAppend: false` to stop instead). */
  progress(s) {
    const f = read(s.file)
    let t = f.text
    t = t.replace(/^(\s*(?:[-*]\s+)?Last updated:\s*).*$/m, `$1${vars.get('today')}`)
    if (vars.has('tests')) t = t.replace(/^(\s*(?:[-*]\s+)?Total tests passing:\s*).*$/m, `$1${vars.get('tests')}`)
    if (vars.has('testFiles')) t = t.replace(/^(\s*(?:[-*]\s+)?Test files:\s*).*$/m, `$1${vars.get('testFiles')}`)
    let note = ''
    if (s.entry) {
      const marker = s.entry.split('\n')[0].trim()
      const markerText = headingText(marker)
      const already =
        t.includes(marker) || (markerText !== null && t.split('\n').some((l) => headingText(l) === markerText))
      if (!already) {
        const lines = t.split('\n')
        const anchors = [].concat(s.before ?? [])
        let at = -1
        for (const a of anchors) {
          const { hits } = locate(lines, a)
          if (hits.length > 1)
            stop(
              `${s.file}: «${a}» matches ${hits.length} lines (lines ${hits.map((i) => i + 1).join(', ')}) — make the anchor more specific`,
            )
          if (hits.length === 1) {
            at = hits[0]
            break
          }
        }
        if (at >= 0) {
          // The entry's headings sit one level below the heading it is inserted above, as its neighbours do.
          const anchorLevel = lines[at].match(/^\s*(#{1,6})\s/)
          const entry = anchorLevel ? shiftHeadings(s.entry, anchorLevel[1].length + 1) : s.entry
          lines.splice(at, 0, ...entry.split('\n'), '')
          t = lines.join('\n')
          note = anchorLevel ? ` (entry added at heading depth ${anchorLevel[1].length + 1})` : ' (entry added)'
        } else if (s.orAppend === false) {
          stop(
            `${s.file} entry anchor: none of ${anchors.map((a) => `«${a}»`).join(', ')} found${nearLines(lines, anchors[0] ?? '')}`,
          )
        } else {
          t = `${t.replace(/\n*$/, '\n')}\n${s.entry}\n`
          note = ` (entry APPENDED at the end of the file: no anchor found${nearLines(lines, anchors[0] ?? '').replace(/\n/g, ' ')})`
        }
      }
    }
    if (t === f.text) return 'SKIP already up to date'
    write(s.file, t, f)
    return `updated${note}`
  },
  /** Stage ONLY the listed files (deleted / moved paths included) and commit. {id, files: [], message, allowEmpty?}
   *  v1.0 plans without `files` stage every change except .phase-runner/. */
  commit(s, plan) {
    if (!s._legacy) {
      const allowed = plan.commitTypes ?? ['feat', 'fix', 'refactor', 'test']
      const mm = s.message.match(/^(\w+)(\([^)]+\))?!?: .+/)
      if (!mm || !allowed.includes(mm[1]))
        stop(`Commit message must start with one of ${allowed.join('/')}: «${s.message}»`)
    }
    const files = s.files ? [...new Set(s.files.map(norm))] : null
    if (DRY) {
      if (s.id) vars.set(`hash.${s.id}`, `<hash.${s.id}>`)
      return `would commit ${files ? `${files.length} path(s)` : 'all changes'}: ${s.message}`
    }
    let unstage
    if (files) {
      // A path that no longer exists can only be staged when git tracks it (a deletion or the old side of a move).
      const tracked = lines0(git('ls-files', '--', ...files).stdout)
      const addable = files.filter(
        (f) => fs.existsSync(abs(f)) || tracked.some((t) => t === f || t.startsWith(f + '/')),
      )
      if (addable.length) {
        const add = git('add', '-A', '--', ...addable)
        if (add.code) stop(`git add failed:\n${add.out}`)
      }
      unstage = () => addable.length && git('reset', '-q', '--', ...addable)
    } else {
      const add = git('add', '-A', '--', '.', ':(exclude).phase-runner')
      if (add.code) stop(`git add failed:\n${add.out}`)
      unstage = () => git('reset', '-q')
    }
    const staged = lines0(git('diff', '--cached', '--name-only', '--no-renames').stdout)
    if (files) {
      const wanted = (f) => files.some((w) => f === w || f.startsWith(w + '/'))
      const extra = staged.filter((f) => !wanted(f))
      if (extra.length) {
        unstage() // a rollback must leave git exactly as it found it
        stop(`Refusing to commit: other files are staged: ${extra.join(', ')}`)
      }
    }
    if (!staged.length && !s.allowEmpty) {
      const hit = findCommit(s.message)
      if (hit) {
        if (s.id) vars.set(`hash.${s.id}`, hit)
        return `SKIP already committed (${hit})`
      }
      if (s._legacy) return 'SKIP nothing to commit'
      stop(`Nothing to commit for «${s.message}» and no matching commit found`)
    }
    const c = staged.length ? git('commit', '-m', s.message) : git('commit', '--allow-empty', '-m', s.message)
    if (c.code) {
      unstage()
      stop(`git commit failed:\n${tail(c.out, 30)}`)
    }
    const hash = git('rev-parse', '--short', 'HEAD').stdout.trim()
    if (s.id) vars.set(`hash.${s.id}`, hash)
    // Only the committed files stop being rollback candidates; other pending edits stay protected.
    if (files) {
      const inside = (r) => files.some((w) => r === w || r.startsWith(w + '/'))
      for (const p of [...touched.keys()]) if (inside(rel(p))) touched.delete(p)
      for (const r of [...changedFiles]) if (inside(r)) changedFiles.delete(r)
    } else {
      touched.clear()
      changedFiles.clear()
    }
    return `committed ${hash}`
  },
}

// ───────────────────────── Plan loading: v1.0 translation + up-front validation ─────────────────────────
/** Translates a v1.0 step (write/command/check, path, label, paths, as, message, replace) to the v2 shape. */
function fromLegacy(raw) {
  const s = { ...raw }
  const legacy =
    ['write', 'command', 'check'].includes(s.type) ||
    ('path' in s && !('file' in s)) ||
    ('label' in s && !('title' in s)) ||
    (s.type === 'commit' && ('paths' in s || 'as' in s || !('files' in s))) ||
    (s.type === 'note' && 'message' in s && !('text' in s)) ||
    (s.type === 'replace' && 'replace' in s && !('with' in s))
  if (!legacy) return s
  s._legacy = true
  s._raw = true // v1.0 wrote text exactly as given (no dedent)
  if (s.label !== undefined && s.title === undefined) s.title = s.label
  if (s.path !== undefined && s.file === undefined) s.file = s.path
  switch (s.type) {
    case 'write':
      return s.mode === 'append'
        ? { ...s, type: 'append', text: s.content ?? '' }
        : { ...s, type: 'create', overwrite: true }
    case 'replace':
      if (s.with === undefined) s.with = s.replace
      if (s.once === false) s.all = true
      break
    case 'command':
    case 'check':
      s.type = 'run'
      s.cmd = s.command
      break
    case 'commit':
      if (s.paths && !s.files) s.files = s.paths
      if (s.as && !s.id) s.id = s.as
      break
    case 'note':
      if (s.text === undefined) s.text = s.message
      break
  }
  return s
}
const REQUIRED = {
  expect: ['file'],
  note: ['text'],
  snapshot: ['file'],
  create: ['file', 'content'],
  replace: ['file', 'find', 'with'],
  replaceRegex: ['file', 'pattern', 'with'],
  insertAfter: ['file', 'anchor', 'text'],
  insertBefore: ['file', 'anchor', 'text'],
  insertInBlock: ['file', 'block', 'text'],
  append: ['file', 'text'],
  moveLine: ['file', 'line'],
  removeLine: ['file', 'line'],
  addImport: ['file', 'from'],
  jsonMerge: ['file', 'value'],
  move: ['from', 'to'],
  remove: ['file'],
  format: [],
  run: ['cmd'],
  verify: [],
  progress: ['file'],
  commit: ['message'],
}
function validate(steps) {
  const problems = []
  steps.forEach((s, i) => {
    const where = `step ${i + 1}${s.title ? ` (${s.title})` : ''}`
    if (!s || typeof s !== 'object') return problems.push(`${where}: not an object`)
    if (!(s.type in REQUIRED)) return problems.push(`${where}: unknown type «${s.type}»`)
    for (const k of REQUIRED[s.type]) if (s[k] === undefined) problems.push(`${where}: ${s.type} needs «${k}»`)
    if (s.type === 'moveLine' && s.after === undefined && s.before === undefined)
      problems.push(`${where}: moveLine needs «after» or «before»`)
    if (s.type === 'commit' && !s._legacy && !Array.isArray(s.files))
      problems.push(`${where}: commit needs «files» (the exact paths to stage)`)
  })
  if (problems.length) stop(`Plan is invalid — nothing was changed:\n   ${problems.join('\n   ')}`)
}
const TEXT_FIELDS = ['find', 'with', 'text', 'content', 'anchor', 'line', 'after', 'before', 'block', 'skipIfContains', 'entry']

// ───────────────────────── Main ─────────────────────────
function finishFailure(n, label, e) {
  const message = e instanceof StopError ? e.message : String(e?.stack ?? e)
  out(`${C.r}${n ? `${String(n).padStart(2)}. ✘ ${label}` : '✘ runner'}${C.x}`)
  out(`${C.r}   STOP: ${message}${C.x}`)
  if (n) report.steps.push({ n, label, status: 'failed', detail: message })
  report.failed = { step: n ?? null, label: label ?? 'runner', message }
  if (!DRY && !KEEP && touched.size) {
    rollback()
    out(`${C.y}   Rolled back uncommitted file changes. (Commits already made are kept.)${C.x}`)
  } else if (KEEP && touched.size) out(`${C.y}   --keep: edited files were left in place for inspection.${C.x}`)
  process.exitCode = 1
  try {
    writeReport('failed')
  } catch {}
}
process.on('SIGINT', () => {
  out(`\n${C.r}✘ Interrupted (Ctrl+C)${C.x}`)
  if (!DRY && !KEEP && touched.size) {
    rollback()
    out(`${C.y}   Rolled back uncommitted file changes. (Commits already made are kept.)${C.x}`)
  }
  report.failed = { step: null, label: 'interrupted', message: 'Interrupted by Ctrl+C' }
  if (!reportWritten) {
    try {
      writeReport('interrupted')
    } catch {}
  }
  process.exit(130)
})

async function main() {
  const mod = await import(pathToFileURL(path.resolve(planPath)).href)
  const plan = mod.default
  if (!Array.isArray(plan?.steps) || !plan.steps.length) stop('Plan must export default { name, steps: [...] }')
  const steps = plan.steps.map(fromLegacy)
  const legacyCount = steps.filter((s) => s._legacy).length
  for (const [k, v] of Object.entries(plan.vars ?? {})) vars.set(k, String(v))
  for (const kv of SETS) {
    const i = kv.indexOf('=')
    if (i > 0) vars.set(kv.slice(0, i), kv.slice(i + 1))
  }
  out(`${C.c}▶ ${plan.name ?? planPath}${C.x}  ${DRY ? '(DRY RUN)' : ''}${NO_VERIFY ? '(no-verify)' : ''}`)
  out(`${C.d}  phase-runner v${VERSION}  log: ${path.relative(ROOT, logFile)}${C.x}`)
  if (legacyCount) out(`${C.d}  ${legacyCount} v1.0-style step(s) translated${C.x}`)
  validate(steps)
  if (FROM > steps.length) stop(`--from=${FROM} but the plan has only ${steps.length} step(s)`)
  if (!fs.existsSync(path.join(ROOT, '.git'))) stop('Run from the repo root (no .git here).')
  if (!ALLOW_DIRTY && !DRY) {
    const dirty = git('status', '--porcelain')
      .stdout.split('\n')
      .filter((l) => l.trim() && !l.slice(3).replace(/^"/, '').startsWith('.phase-runner/'))
    if (dirty.length) stop(`Working tree is not clean (use --allow-dirty to override):\n${dirty.join('\n')}`)
  }
  report.startHead = DRY ? null : git('rev-parse', '--short', 'HEAD').stdout.trim() || null
  if (report.startHead) {
    vars.set('startHead', report.startHead)
    out(`${C.d}  starting at HEAD ${report.startHead}${C.x}`)
  } else vars.set('startHead', DRY ? '<startHead>' : '')
  let n = 0
  for (const raw of steps) {
    n++
    const label = raw.title ?? `${raw.type} ${raw.file ?? raw.from ?? raw.cmd ?? ''}`.trim()
    if (n < FROM) {
      // Recover {{hash.<id>}} of a commit made by an earlier run, so later steps can still use it.
      if (!DRY && raw.type === 'commit' && raw.id && typeof raw.message === 'string' && !raw.message.includes('{{')) {
        const h = findCommit(raw.message)
        if (h) vars.set(`hash.${raw.id}`, h)
      }
      out(`${C.d}${String(n).padStart(2)}. ${label}  (skipped: --from)${C.x}`)
      report.steps.push({ n, label, status: 'skipped', detail: '--from' })
      continue
    }
    try {
      const step = fill(raw)
      if (!step._raw)
        for (const k of TEXT_FIELDS)
          if (k in step) step[k] = Array.isArray(step[k]) ? step[k].map(dedent) : dedent(step[k])
      const res = String(handlers[step.type](step, plan))
      const skipped = res.startsWith('SKIP')
      out(`${skipped ? C.y : C.g}${String(n).padStart(2)}. ${skipped ? '↷' : '✔'}${C.x} ${label}  ${C.d}${res}${C.x}`)
      report.steps.push({ n, label, status: skipped ? 'skipped' : 'ok', detail: strip(res) })
    } catch (e) {
      finishFailure(n, label, e)
      return
    }
  }
  out('')
  out(`${C.g}✔ Plan complete${C.x}${DRY ? ' (dry run — nothing was written)' : ''}`)
  if (!DRY) for (const [k, v] of vars) out(`  ${k}: ${v}`)
  if (!DRY) out(`  ${git('log', '--oneline', '-n', '5').stdout.trim().replace(/\n/g, '\n  ')}`)
  writeReport(DRY ? 'dry-run-ok' : 'ok')
}
main().catch((e) => {
  finishFailure(null, 'runner', e)
  process.exit(1)
})
