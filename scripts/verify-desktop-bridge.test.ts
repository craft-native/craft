import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const source = readFileSync(join(import.meta.dir, 'verify-desktop-bridge.ts'), 'utf8')
const ci = Bun.YAML.parse(readFileSync(join(import.meta.dir, '../.github/workflows/ci.yml'), 'utf8')) as {
  jobs: Record<string, { steps: Array<{ name?: string, run?: string, if?: string }> }>
}

test('every bridge namespace the smoke claims is a step the page must report', () => {
  const required = source.match(/const requiredSteps = \[([^\]]+)\]/)?.[1]
  expect(required).toBeTruthy()
  const names = [...required!.matchAll(/'([^']+)'/g)].map(match => match[1]!)
  expect(names).toEqual(['surface', 'menu', 'context-menu', 'message-dialogs', 'file-dialogs', 'file-drop', 'single-instance', 'menu-cleared', 'relaunch-requested'])
  for (const name of names) expect(source).toContain(`await report('${name}')`)
  // A step that is only reported, and never required, would pass while missing.
  const reported = [...source.matchAll(/await report\('([^']+)'\)/g)].map(match => match[1]!)
  expect(new Set(reported)).toEqual(new Set(names))
})

test('the smoke only passes after the relaunch command ran for the exiting Craft process', () => {
  expect(source).toContain('CRAFT_RELAUNCH_EXECUTABLE: process.execPath')
  expect(source).toContain('relaunchedFromPid !== String(child.pid)')
  expect(source).toContain('craftExit.code !== 0')
})

test('both desktop legs of CI run the bridge smoke against the binary they built', () => {
  const linux = ci.jobs['zig-core']!.steps.find(step => step.name === 'Smoke Linux desktop bridge')
  expect(linux).toBeTruthy()
  expect(linux!.if).toBe('runner.os == \'Linux\'')
  // Inside the wrapper: its second launch needs the same display and session bus.
  expect(linux!.run).toContain('sh scripts/run-linux-with-wm.sh bun scripts/verify-desktop-bridge.ts packages/zig/zig-out/bin/craft')

  const windows = ci.jobs['windows-multi-window']!.steps.find(step => step.name === 'Smoke Windows desktop bridge')
  expect(windows).toBeTruthy()
  expect(windows!.run).toContain('bun scripts/verify-desktop-bridge.ts packages/zig/zig-out/bin/craft.exe')

  // The smoke drives real input, so its tools have to be installed first.
  const packages = ci.jobs['zig-core']!.steps.find(step => step.name === 'Install Linux dependencies')!.run!
  for (const tool of ['xdotool', 'wmctrl', 'python3-gi', 'gir1.2-gtk-3.0']) expect(packages).toContain(tool)
})

test('this test file and the support-table test are named in CI', () => {
  const lint = ci.jobs.lint!.steps.map(step => step.run ?? '').join('\n')
  expect(lint).toContain('./scripts/verify-desktop-bridge.test.ts')
  expect(lint).toContain('./scripts/platform-support.test.ts')
})

test('multi-window smoke waits for clamped max sizes to settle and retains geometry diagnostics on failure (#604)', () => {
  const multi = readFileSync(join(import.meta.dir, 'verify-desktop-multi-window.ts'), 'utf8')
  // Two-sided waits prevent maximum-size checks from returning vacuously at the
  // prior minimum size while an X11/Openbox ConfigureRequest is still in flight
  // ahead of the 700x500 restore.
  expect(multi).toContain("waitSize(size => size.width >= 580 && size.width <= 640 && size.height >= 400 && size.height <= 460, 'minimum size')")
  expect(multi).toContain("waitSize(size => size.width >= 780 && size.width <= 860 && size.height >= 580 && size.height <= 660, 'maximum size')")
  expect(multi).toContain("waitSize(size => size.width >= 630 && size.width <= 690 && size.height >= 440 && size.height <= 500, 'setMinSize alias')")
  expect(multi).toContain("waitSize(size => size.width >= 740 && size.width <= 820 && size.height >= 530 && size.height <= 610, 'setMaxSize alias')")
  expect(multi).toContain("waitSize(size => Math.abs(size.width - 700) <= 40 && Math.abs(size.height - 500) <= 40, 'restored size')")

  // Failure path retains observed bridge bounds/state and Linux X11 geometry hints.
  const waitSize = multi.slice(multi.indexOf('const waitSize = async'), multi.indexOf('const waitWindowEvent ='))
  expect(waitSize).toContain("call('getBounds')")
  expect(waitSize).toContain("call('getState')")
  expect(waitSize).toContain('/native-linux-window-geometry?title=')
  expect(multi).toContain("url.pathname === '/native-linux-window-geometry'")
  expect(multi).toContain("'WM_NORMAL_HINTS'")
  expect(multi).toContain("'_NET_WM_STATE'")
})
