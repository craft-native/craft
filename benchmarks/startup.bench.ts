#!/usr/bin/env bun

/**
 * Startup Time Benchmark
 *
 * Measures real cold-start time for Hello World apps across frameworks.
 *
 * Methodology:
 *   Each app is launched in benchmark mode and auto-quits after initialization.
 *   We measure wall-clock time from spawn to exit.
 *
 *   - Craft (--benchmark):      bare window creation, skips bridge setup, exits immediately
 *   - Craft (--benchmark-load): realistic full load, waits for didFinishNavigation / first paint
 *   - Electron:                 BENCHMARK=1 env: quits after `did-finish-load` (HTML fully parsed)
 *   - Tauri:                    BENCHMARK=1 env: quits ~50ms after setup() (window created)
 *   - Electrobun:               BENCHMARK=1 env: quits ~50ms after window creation
 *   - React Native:             BENCHMARK=1 env: quits ~100ms after applicationDidFinishLaunching
 */
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import {
  checkFrameworks,
  findCraftBinary,
  findElectrobunApp,
  findRNMacOSBinary,
  findTauriBinary,
  header,
} from './utils'

const APPS = join(import.meta.dir, 'apps')
const ITERATIONS = 10

header('Hello World Startup Time')

const frameworks = checkFrameworks()
const available = frameworks.filter(f => f.available)
const missing = frameworks.filter(f => !f.available)

if (missing.length > 0) {
  console.log('  Skipping (not installed):')
  for (const f of missing) {
    console.log(`    ${f.name}: ${f.reason}`)
  }
  console.log()
}

if (available.length === 0) {
  console.log('  No frameworks available. Install at least one to benchmark.\n')
  process.exit(0)
}

console.log(`  Benchmarking: ${available.map(f => f.name).join(', ')}`)
console.log(`  Iterations: ${ITERATIONS}\n`)

// ---------------------------------------------------------------------------
// Measurement helpers
// ---------------------------------------------------------------------------

interface TimingResult {
  framework: string
  times: number[]
  note?: string
}

/**
 * Measure startup by spawning a process that auto-quits.
 * Measures wall-clock time from Bun.spawn() to process exit.
 * Returns null if the process exits with a non-zero exit code on the first probe.
 */
async function measureAutoQuit(
  framework: string,
  cmd: string[],
  opts: { cwd?: string; env?: Record<string, string>; note?: string } = {},
): Promise<TimingResult | null> {
  const times: number[] = []

  for (let i = 0; i < ITERATIONS; i++) {
    const start = performance.now()

    const proc = Bun.spawn({
      cmd,
      cwd: opts.cwd,
      env: { ...process.env, ...opts.env },
      stdout: 'pipe',
      stderr: 'pipe',
    })

    // Safety timeout in case the app doesn't quit
    const timeout = setTimeout(() => proc.kill(), 15_000)
    const exitCode = await proc.exited
    clearTimeout(timeout)

    if (exitCode !== 0) {
      if (i === 0) {
        return null
      }
      continue
    }

    times.push(performance.now() - start)
  }

  if (times.length === 0) return null
  return { framework, times, note: opts.note }
}

function stats(times: number[]) {
  const sorted = [...times].sort((a, b) => a - b)
  const avg = times.reduce((a, b) => a + b, 0) / times.length
  return {
    avg,
    min: sorted[0],
    max: sorted[sorted.length - 1],
    p50: sorted[Math.floor(sorted.length * 0.5)],
    p95: sorted[Math.floor(sorted.length * 0.95)],
  }
}

function fmtMs(ms: number): string {
  return `${ms.toFixed(2)} ms`
}

// ---------------------------------------------------------------------------
// Run measurements
// ---------------------------------------------------------------------------
const results: TimingResult[] = []

// --- Craft (bare window creation + realistic full-load) ---
const craftBin = findCraftBinary()
if (craftBin) {
  const html = readFileSync(join(APPS, 'hello.html'), 'utf-8')

  console.log('  Measuring Craft (window creation, --benchmark)...')
  const bareResult = await measureAutoQuit(
    'Craft (window ready)',
    [craftBin, '--html', html, '--title', 'Bench', '--width', '400', '--height', '300', '--benchmark'],
    { note: '--benchmark: bare window creation without bridge/navigation wait' },
  )
  if (bareResult) results.push(bareResult)

  console.log('  Measuring Craft (full load, --benchmark-load)...')
  const loadResult = await measureAutoQuit(
    'Craft (full load)',
    [craftBin, '--html', html, '--title', 'Bench', '--width', '400', '--height', '300', '--benchmark-load'],
    { note: '--benchmark-load: waits for didFinishNavigation / first paint with bridge active' },
  )
  if (loadResult) {
    results.push(loadResult)
  }
  else {
    console.log('  Note: --benchmark-load not supported by current Craft binary; rebuild packages/zig for full-load timing.')
  }
}

// --- Electron ---
const electronInfo = frameworks.find(f => f.name === 'Electron')
if (electronInfo?.available) {
  console.log('  Measuring Electron...')
  const electronBin = join(APPS, 'electron/node_modules/.bin/electron')
  const r = await measureAutoQuit('Electron', [electronBin, '.'], {
    cwd: join(APPS, 'electron'),
    env: { BENCHMARK: '1' },
    note: 'quits after did-finish-load (HTML parsed)',
  })
  if (r) results.push(r)
}

// --- Tauri ---
const tauriBin = findTauriBinary()
if (tauriBin) {
  console.log('  Measuring Tauri...')
  const r = await measureAutoQuit('Tauri', [tauriBin], {
    env: { BENCHMARK: '1' },
    note: 'quits ~50ms after setup()',
  })
  if (r) results.push(r)
}

// --- Electrobun ---
const electrobunBin = findElectrobunApp()
if (electrobunBin) {
  console.log('  Measuring Electrobun...')
  const r = await measureAutoQuit('Electrobun', [electrobunBin], {
    env: { BENCHMARK: '1' },
    note: 'quits ~50ms after window creation',
  })
  if (r) results.push(r)
}

// --- React Native macOS ---
const rnBin = findRNMacOSBinary()
if (rnBin) {
  console.log('  Measuring React Native macOS...')
  const r = await measureAutoQuit('React Native', [rnBin], {
    env: { BENCHMARK: '1' },
    note: 'quits ~100ms after applicationDidFinishLaunching',
  })
  if (r) results.push(r)
}

// ---------------------------------------------------------------------------
// Report
// ---------------------------------------------------------------------------
console.log()

if (results.length === 0) {
  console.log('  No results collected.\n')
  process.exit(0)
}

const maxName = Math.max(...results.map(r => r.framework.length))

console.log(`${'Framework'.padEnd(maxName)}    avg          p50          p95          min          max`)
console.log('-'.repeat(maxName + 65))

for (const r of results) {
  const s = stats(r.times)
  console.log(
    `${r.framework.padEnd(maxName)}    ${fmtMs(s.avg).padStart(10)}   ${fmtMs(s.p50).padStart(10)}   ${fmtMs(s.p95).padStart(10)}   ${fmtMs(s.min).padStart(10)}   ${fmtMs(s.max).padStart(10)}`,
  )
  if (r.note) {
    console.log(`${''.padEnd(maxName)}    * ${r.note}`)
  }
}

// Comparison
if (results.length >= 2) {
  console.log()
  console.log('Comparison:')
  const fastest = results.reduce((a, b) =>
    stats(a.times).p50 < stats(b.times).p50 ? a : b,
  )
  for (const r of results) {
    if (r === fastest) continue
    const ratio = (stats(r.times).p50 / stats(fastest.times).p50).toFixed(1)
    console.log(`  ${fastest.framework} is ${ratio}x faster than ${r.framework} (p50)`)
  }
}

console.log()
