import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const source = readFileSync(join(import.meta.dir, 'verify-packaged-app.ts'), 'utf8')
const multiWindowSource = readFileSync(join(import.meta.dir, 'verify-desktop-multi-window.ts'), 'utf8')

test('installed multi-window acceptance is reported before notification checks', () => {
  const checkpoint = source.indexOf("await fetch('/multi-window-verified', { method: 'POST' })")
  const adoption = source.lastIndexOf('if (${testWindowAdoption}) {', checkpoint)
  const notification = source.indexOf('if (${testLinuxNotification}) {', checkpoint)

  expect(adoption).toBeGreaterThan(-1)
  expect(checkpoint).toBeGreaterThan(adoption)
  expect(notification).toBeGreaterThan(checkpoint)
  expect(source).toContain("request.url === '/multi-window-verified'")
  expect(source).toContain('multi-window and parent/modal smoke passed before notification checks')
  expect(source).toContain('if (testMultiWindow && !multiWindowVerified)')
})

test('Windows startup verifiers trace process lifetime, WebView2 init, and HTTP navigation without altering timeout thresholds (#668)', () => {
  // Packaged cold-link verifier keeps 20s timeout and attaches HTTP timeline, process snapshot, and startup trace.
  expect(source).toContain('Installed app did not report its cold deep link within 20 seconds${diagnostics()}`)), 20_000)')
  expect(source).toContain("process.env.CRAFT_WINDOWS_STARTUP_TRACE = '1'")
  expect(source).toContain('process.env.CRAFT_WINDOWS_STARTUP_TRACE_FILE = windowsStartupTrace')
  expect(source).toContain('function snapshotWindowsProcesses(): string')
  expect(source).toContain('function readStartupTrace(traceFile?: string): string')
  expect(source).toContain('dispatch cold Windows URI elapsed:')

  // Multi-window verifier keeps 100s timeout and attaches child PID/exit state, timestamped HTTP requests, and Windows process snapshot.
  expect(multiWindowSource).toContain('100_000')
  expect(multiWindowSource).toContain("CRAFT_WINDOWS_STARTUP_TRACE: '1'")
  expect(multiWindowSource).toContain('function snapshotWindowsProcesses(): string')
  expect(multiWindowSource).toContain('Windows processes:')
})
