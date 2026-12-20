/**
 * Keep a test's own deadline larger than the deadlines it asserts about.
 *
 * Several of this repository's tests drive a real subprocess through a bounded
 * command helper — `nativeFixtureCommand`, `NativeFixtureCommandScope.run`,
 * `retainNativeNavigationEvidence` — and pass it an explicit `timeoutMs`. That
 * inner budget is the thing under test: when it elapses, the helper kills the
 * process group and returns a receipt that now records `timedOut`, `elapsedMs`
 * and `msSinceLastOutput`, which is what separates a starved run from a stalled
 * one (#447).
 *
 * None of that can happen if the enclosing test is allowed to expire first.
 * Bun's per-test default is 5000 ms, and a test that exceeds it is aborted
 * where it stands: the failure is the bare line `this test timed out after
 * 5000ms`, the helper never reports, and — measured, not assumed — the test
 * body's own `finally` does not run, so its temporary directory and its
 * assertion that the owned process group was disposed are both skipped.
 *
 * So an inner budget at or above the enclosing budget is not a tight deadline
 * to be loosened; it is a deadline that can never be observed. #490 recorded
 * `real compiler failure preserves exit status and full log without starting
 * an emulator` failing at 5000.43 ms, which is Bun's cap to the millisecond
 * rather than that test's 10000 ms command budget.
 *
 * This derives the rule from the source instead of listing the files that
 * happen to break it today, so a new bounded test cannot quietly reintroduce
 * it. `scripts/native/windows-command.test.ts` is the shape that passes: every
 * bounded test there carries its own larger timeout.
 */

/** Bun's per-test timeout when a test declares none. */
export const bunDefaultTestTimeoutMs = 5000

/** How much room a test needs beyond the budget it is asserting about. */
export const requiredHeadroomMs = 1000

export interface DeadlineBudgetConflict {
  file: string
  test: string
  /** The enclosing test's timeout, explicit or Bun's default. */
  testTimeoutMs: number
  /** Whether that timeout was written down or inherited. */
  declared: boolean
  /** The largest inner command budget the test passes. */
  budgetMs: number
}

interface TestBlock { name: string, body: string, timeoutMs: number | null, start: number, end: number }

/**
 * Find each `test(...)`/`it(...)` call, its body and its trailing timeout.
 *
 * Deliberately a scanner rather than a parser: it tracks strings, template
 * literals and comments so that braces and parens inside them — this suite's
 * fixtures embed whole scripts in template literals — do not end a block
 * early.
 */
export function readTestBlocks(source: string): TestBlock[] {
  return readBlocks(source, /\b(?:test|it)(?:\.\w+)*\s*\(/g)
}

/**
 * The same for lifecycle hooks, which take a budget the same way and inherit
 * the same default when they do not.
 *
 * A hook that exceeds it fails its whole block as one unnamed test reporting
 * `a beforeEach/afterEach hook timed out`, naming neither the hook nor what it
 * was doing. `packages/ios/src/hybrid.test.ts` compiled a Swift probe in a
 * `beforeAll` for exactly the right reason — so a host without `swiftc` never
 * pays for it — and `swiftc` takes far longer than 5000 ms, so the block
 * failed on every macOS machine while CI ran that package on ubuntu and
 * skipped it. Declaring the hook's budget recovered seven tests that had never
 * passed anywhere.
 */
export function readHookBlocks(source: string): TestBlock[] {
  return readBlocks(source, /\b(?:beforeAll|beforeEach|afterAll|afterEach)\s*\(/g)
}

function readBlocks(source: string, opening: RegExp): TestBlock[] {
  const blocks: TestBlock[] = []
  // Openings are located in blanked source so a `beforeAll(` or `test(` quoted
  // inside a fixture — including this rule's own test fixtures — is not read as
  // a real one. Offsets are preserved, so the body and name still come from
  // the original text.
  const code = blankLiterals(source)
  let match: RegExpExecArray | null
  while ((match = opening.exec(code)) !== null) {
    const open = match.index + match[0].length - 1
    if (blocks.some(block => open > block.start && open < block.end)) continue
    const end = matchingParen(source, open)
    if (end === null) continue
    const inside = source.slice(open + 1, end)
    const name = /^\s*(['"`])((?:\\.|(?!\1).)*)\1/.exec(inside)?.[2] ?? ''
    const trailing = /,\s*([0-9][0-9_]*)\s*$/.exec(inside)
    blocks.push({ name, body: inside, timeoutMs: trailing ? Number(trailing[1]!.replace(/_/g, '')) : null, start: open, end })
    opening.lastIndex = end
  }
  return blocks
}

// Last character of a comment or regex. A slash after an operand is
// division: keep scanning its right-hand side for calls and budgets.
function slashEnd(source: string, start: number): number {
  if (source[start + 1] === '/') {
    const end = source.indexOf('\n', start + 2)
    return (end < 0 ? source.length : end) - 1
  }
  if (source[start + 1] === '*') {
    const end = source.indexOf('*/', start + 2)
    return end < 0 ? source.length - 1 : end + 1
  }
  let before = start - 1
  while (before >= 0 && /\s/.test(source[before]!)) before--
  if (before >= 0 && !'=([{,:;!?&|>'.includes(source[before]!)
    && !/\b(?:return|throw|case|yield)$/.test(source.slice(Math.max(0, before - 7), before + 1))) return start

  let inClass = false
  for (let index = start + 1; index < source.length; index++) {
    const char = source[index]
    if (char === '\n' || char === '\r') break
    if (char === '\\') { index++; continue }
    if (char === '[') inClass = true
    else if (char === ']') inClass = false
    else if (char === '/' && !inClass) return index
  }
  return start
}

function matchingParen(source: string, open: number): number | null {
  let depth = 0
  for (let index = open; index < source.length; index++) {
    const character = source[index]!
    if (character === '/') { index = slashEnd(source, index); continue }
    if (character === '\'' || character === '"' || character === '`') { index = skipString(source, index); continue }
    if (character === '(' || character === '[' || character === '{') depth++
    else if (character === ')' || character === ']' || character === '}') {
      depth--
      if (depth === 0) return character === ')' ? index : null
    }
  }
  return null
}

function skipString(source: string, start: number, blank?: (from: number, to: number) => void): number {
  const quote = source[start]!
  let text = start + 1
  for (let index = text; index < source.length; index++) {
    const character = source[index]!
    if (character === '\\') { index++; continue }
    if (quote === '`' && character === '$' && source[index + 1] === '{') {
      blank?.(text, index)
      let depth = 1
      index += 2
      for (; index < source.length && depth > 0; index++) {
        const char = source[index]
        if (char === '{') depth++
        else if (char === '}') depth--
        else if (char === '\'' || char === '"' || char === '`') index = skipString(source, index, blank)
        else if (char === '/') {
          const end = slashEnd(source, index)
          if (end > index) blank?.(index, end + 1)
          index = end
        }
      }
      text = index
      index--
      continue
    }
    if (character === quote) {
      blank?.(text, index)
      return index
    }
  }
  blank?.(text, source.length)
  return source.length
}

/**
 * Blank out comments and string contents, keeping the source's length and its
 * template interpolations, which are code.
 *
 * A budget only counts when the test actually passes it. This suite's fixtures
 * embed whole scripts — and this rule's own tests embed sample test sources —
 * so a `timeoutMs:` inside a literal is text about a deadline, not a deadline.
 */
export function blankLiterals(source: string): string {
  const out = source.split('')
  const blank = (from: number, to: number) => {
    for (let index = from; index < Math.min(to, out.length); index++) if (out[index] !== '\n') out[index] = ' '
  }
  for (let index = 0; index < source.length; index++) {
    const character = source[index]!
    if (character === '/') {
      const end = slashEnd(source, index)
      if (end > index) blank(index, end + 1)
      index = end
    }
    else if (character === '\'' || character === '"' || character === '`') {
      index = skipString(source, index, blank)
    }
  }
  return out.join('')
}

/** Every inner command budget a test body declares. */
export function readBudgets(body: string): number[] {
  return [...blankLiterals(body).matchAll(/\btimeoutMs:\s*([0-9][0-9_]*)\b/g)].map(found => Number(found[1]!.replace(/_/g, '')))
}

/**
 * The budget a test that drives real subprocesses declares.
 *
 * Not invented: 38 of this suite's spawning tests now carry one, and 30000 is
 * the figure most of them already used before this rule was written down.
 */
export const spawningTestTimeoutMs = 30_000

/** Ways a test body starts a real process without importing anything. */
const spawnCalls = /\bBun\.(?:spawnSync|spawn)\b|\bBun\.\$|\b(?:spawnSync|execFileSync|execSync)\b/

/** `child_process`, with or without the `node:` prefix. */
const processModule = /^(?:node:)?child_process$/

/**
 * The names *this file* can start a process with, derived from its imports.
 *
 * The list above used to be the whole rule, and a list is the wrong shape here
 * twice over. It missed `execFile`, `exec`, `fork`, node's bare `spawn` and
 * `Bun.$`, so a test using any of them ran under the inherited default again.
 * And it cannot simply be extended, because `\bexec\b` matches every
 * `RegExp.prototype.exec` in the repository and `exec` is far more often a
 * regex than a subprocess.
 *
 * A bare name is a spawn only when the file imported it from `child_process`,
 * so that is what decides it. Aliases are followed (`spawn as launch`), and
 * both spellings of the specifier count — `updater-macos-bundle.test.ts`
 * imports `execFileSync` from `'child_process'` with no `node:` prefix, so a
 * rule keyed on the prefixed form alone would miss the file that produced the
 * 30002 ms occurrence in #490.
 */
export function spawnNames(source: string): string[] {
  // Comments only: blanking string literals would blank the specifier being
  // matched here, which is inside one.
  const code = source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/[^\n]*$/gm, '')
  const names = new Set<string>()
  for (const found of code.matchAll(/import\s*(?:type\s*)?\{([^}]*)\}\s*from\s*['"]([^'"]+)['"]/g)) {
    if (!processModule.test(found[2]!)) continue
    for (const part of found[1]!.split(','))
      // `spawn as launch` binds `launch`; the local name is what appears in
      // the body.
      names.add(part.trim().split(/\s+as\s+/).pop()!.trim())
  }
  // A namespace or default import, and the require form: any member call on
  // the binding starts a process as far as this rule is concerned.
  for (const pattern of [/import\s+(?:\*\s*as\s+)?(\w+)\s*from\s*['"]([^'"]+)['"]/g, /(?:const|let|var)\s+(\w+)\s*=\s*require\(\s*['"]([^'"]+)['"]\s*\)/g]) {
    for (const found of code.matchAll(pattern))
      if (processModule.test(found[2]!)) names.add(`${found[1]!}.`)
  }
  // `import { $ } from 'bun'` is a shell, and a shell runs processes.
  for (const found of code.matchAll(/import\s*\{([^}]*)\}\s*from\s*['"]bun['"]/g))
    for (const part of found[1]!.split(','))
      if (part.trim().split(/\s+as\s+/).pop()!.trim() === '$') names.add('$')
  return [...names].filter(name => name.length > 0).sort()
}

/**
 * Whether a test body starts a real process.
 *
 * Read off blanked source, so a spawn named inside a fixture's embedded script
 * is not mistaken for one the test performs. `names` are the file's own
 * process-starting bindings from `spawnNames`.
 */
export function spawnsRealProcess(body: string, names: readonly string[] = []): boolean {
  const code = blankLiterals(body)
  if (spawnCalls.test(code)) return true
  return names.some(name => name.endsWith('.')
    // A namespace binding: any member call on it.
    ? new RegExp(`\\b${name.slice(0, -1)}\\.\\w+\\s*\\(`).test(code)
    : name === '$'
      // The shell is a tag, not a call.
      ? /(?<![\w.$])\$\s*`/.test(code)
      : new RegExp(`(?<![\\w.])${name}\\s*\\(`).test(code))
}

/**
 * Tests that drive a real subprocess under Bun's inherited default.
 *
 * The companion rule to the one above, for a budget that is never written
 * down. A spawning test cannot predict its own duration on a shared host: the
 * same `macOS signing reads credentials…` check that costs 2.2 s idle took
 * 111 s under this suite's own load, and the symptom was not a slow test but
 * `expected 0, received null` — Bun had killed the child on the 5000 ms cap,
 * so `exitCode` was null because the process died by signal.
 *
 * Nothing here asserts a duration, so declaring a budget changes no
 * expectation; it only decides whether a loaded host reports what happened or
 * reports a bare timeout and a null exit status.
 */
export function findUndeclaredSpawnBudgets(file: string, source: string): { file: string, test: string }[] {
  // A hook has no name, so say which kind it is and where, rather than
  // whatever text happens to precede it.
  const named = (block: TestBlock) => block.name
    || `${/(beforeAll|beforeEach|afterAll|afterEach)\s*\($/.exec(source.slice(0, block.start + 1))?.[1] ?? 'hook'}() at line ${source.slice(0, block.start).split('\n').length}`
  return [...readTestBlocks(source), ...readHookBlocks(source)]
    .filter(block => block.timeoutMs === null && spawnsRealProcess(block.body, spawnNames(source)))
    .map(block => ({ file, test: named(block) }))
}

/** The body of a function or arrow constant named `name` in `source`. */
function declaredBody(source: string, name: string): string | null {
  const code = blankLiterals(source)
  const declared = new RegExp(`(?:^|[^\\w.])(?:async\\s+)?function\\s*\\*?\\s*${name}\\s*[(<]|(?:const|let|var)\\s+${name}\\s*(?::[^=]+)?=\\s*(?:async\\s*)?(?:\\(|[\\w$]+\\s*=>)`).exec(code)
  if (!declared) return null
  // The parameter list can hold braces of its own (destructuring, default
  // objects), so the body starts at the first brace after it closes.
  const params = code.indexOf('(', declared.index)
  let at = params < 0 ? declared.index : params
  if (params >= 0) {
    for (let depth = 0; at < code.length; at++) {
      if (code[at] === '(') depth++
      else if (code[at] === ')' && --depth === 0) break
    }
  }
  const open = code.indexOf('{', at)
  if (open < 0) return null
  for (let depth = 0, index = open; index < code.length; index++) {
    if (code[index] === '{') depth++
    else if (code[index] === '}' && --depth === 0) return source.slice(open, index + 1)
  }
  return null
}

/**
 * Whether calling `name` from `source` can start a real process.
 *
 * By default this asks only whether the function's own body does. With
 * `throughHelpers` it also follows the helpers that body calls in the same
 * module, which is the stricter question and deliberately not the enforced
 * one: measured on this repository it takes the finding from 51 tests to 133,
 * and 77 of the extra ones are `init(...)`, which reaches `lipo` only through
 * `installRuntime`'s two-slice branch — a branch the suite's own fixture
 * avoids by being single-slice. A budget declared on 77 tests that never
 * spawn says less than no budget at all.
 */
export function functionSpawns(source: string, name: string, throughHelpers = false, seen: Set<string> = new Set()): boolean {
  if (seen.has(name)) return false
  seen.add(name)
  const body = declaredBody(source, name)
  if (body === null) return false
  if (spawnsRealProcess(body, spawnNames(source))) return true
  if (!throughHelpers) return false
  const code = blankLiterals(body)
  const called = new Set([...code.matchAll(/(?<![\w.$])([A-Za-z_$][\w$]*)\s*(?:<[^<>()]*>)?\(/g)].map(found => found[1]!))
  for (const helper of called)
    if (helper !== name && functionSpawns(source, helper, true, seen)) return true
  return false
}

/**
 * Tests that reach a real process through a function they import.
 *
 * `findUndeclaredSpawnBudgets` reads the test's own body, so a test that
 * calls `installRuntime(...)` looked like one that spawns nothing — while
 * `installRuntime` runs `lipo`. On a cold macOS runner `/usr/bin/lipo` is the
 * Xcode shim, its first `xcrun` resolution took nine seconds, and
 * `keeps installed archives when merging replacement simulator slices fails`
 * was killed at Bun's inherited 5000 ms. That failed v0.0.491's source
 * acceptance gate on a commit that changed nothing but version numbers
 * (#506). Reproduced by putting a nine-second `lipo` first on PATH: the same
 * test reports `timed out after 5000ms` at 9708 ms.
 *
 * So the question is asked of the imported function's own source, one module
 * away. It is not a call graph, and the edges are stated rather than hidden:
 * a function that spawns on one branch counts whichever branch the test
 * takes, which is deliberate — declaring a budget asserts no duration, so a
 * false positive costs one number and the false negative cost a release. A
 * spawn reached through a further helper is *not* followed; see
 * `functionSpawns` for the measurement behind that, and for the flag that
 * follows it when the trade changes.
 *
 * `load` returns the source of a relative import, or null for anything that
 * is not this repository's code.
 */
export function findIndirectSpawnBudgets(
  file: string,
  source: string,
  load: (specifier: string) => string | null,
): { file: string, test: string, via: string, line: number }[] {
  // Comments only: blanking literals would blank the specifiers.
  const code = source.replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/[^\n]*$/gm, '')
  const imported: { local: string, exported: string, specifier: string }[] = []
  for (const found of code.matchAll(/import\s*\{([^}]*)\}\s*from\s*['"]([^'"]+)['"]/g)) {
    if (!found[2]!.startsWith('.')) continue
    for (const part of found[1]!.split(',')) {
      const [exported, local] = part.trim().replace(/^type\s+/, '').split(/\s+as\s+/)
      if (exported) imported.push({ local: (local ?? exported).trim(), exported: exported.trim(), specifier: found[2]! })
    }
  }
  const verdicts = new Map<string, boolean>()
  const spawning = (entry: { exported: string, specifier: string }): boolean => {
    const key = `${entry.specifier}#${entry.exported}`
    if (!verdicts.has(key)) {
      const module = load(entry.specifier)
      verdicts.set(key, module !== null && functionSpawns(module, entry.exported))
    }
    return verdicts.get(key)!
  }
  const direct = spawnNames(source)
  const found: { file: string, test: string, via: string, line: number }[] = []
  for (const block of [...readTestBlocks(source), ...readHookBlocks(source)]) {
    // A declared budget settles it, and a direct spawn is the other rule's.
    if (block.timeoutMs !== null || spawnsRealProcess(block.body, direct)) continue
    const body = blankLiterals(block.body)
    const via = imported.find(entry => new RegExp(`(?<![\\w.$])${entry.local.replace(/\$/g, '\\$')}\\s*(?:<[^<>()]*>)?\\(`).test(body) && spawning(entry))
    const line = source.slice(0, block.start).split('\n').length
    if (via) found.push({ file, test: block.name || `hook at line ${line}`, via: via.exported, line })
  }
  return found
}

/** Tests whose own deadline leaves no room for the deadline they assert about. */
export function findDeadlineBudgetConflicts(file: string, source: string): DeadlineBudgetConflict[] {
  return readTestBlocks(source).flatMap((block) => {
    const budgets = readBudgets(block.body)
    if (!budgets.length) return []
    const budgetMs = Math.max(...budgets)
    const testTimeoutMs = block.timeoutMs ?? bunDefaultTestTimeoutMs
    if (testTimeoutMs >= budgetMs + requiredHeadroomMs) return []
    return [{ file, test: block.name, testTimeoutMs, declared: block.timeoutMs !== null, budgetMs }]
  })
}

/** One line per conflict, saying what to write down rather than what to loosen. */
export function describeConflict(conflict: DeadlineBudgetConflict): string {
  const own = conflict.declared ? `its own ${conflict.testTimeoutMs} ms timeout` : `Bun's default ${conflict.testTimeoutMs} ms timeout`
  return `${conflict.file} › ${conflict.test}: asserts a ${conflict.budgetMs} ms command budget under ${own}; give the test at least ${conflict.budgetMs + requiredHeadroomMs} ms so the budget can report instead of being cut off.`
}
