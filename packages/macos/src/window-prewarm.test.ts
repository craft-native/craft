import { afterAll, expect, test } from 'bun:test'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import process from 'node:process'
import { buildMacOSNative } from './index'

/*
 * Secondary-window prewarming and reuse through the real AppKit host (#693, #695):
 * declarative `prewarmWindows` in craft-app.json, imperative `Desktop.preloadWindow`,
 * `Window.preload`, and `Desktop.preloadScreen`, keep-alive hide/reopen without
 * re-evaluating the bundle or hitting a blank `firstTreeGrace` flash, and explicit
 * opt-out via `closeBehavior: 'dispose'` / `closeWindow({ force: true })`.
 */
const scratch = mkdtempSync(join(tmpdir(), 'craft-macos-prewarm-'))
afterAll(() => {
  Bun.spawnSync(['pkill', '-f', scratch])
  rmSync(scratch, { recursive: true, force: true })
}, 30_000)

const screen = `
var bootToken = __stxNativeRoute + '-' + Math.random().toString(36).slice(2);
var evalCount = 1;
var clicks = 0;
var log = {
  route: __stxNativeRoute,
  bootToken: bootToken,
  evalCount: evalCount,
  clicks: clicks,
  results: {},
  closed: [],
  reopened: [],
  capabilities: __stxNativeBridge.capabilities
};
var pending = {};
function post(type, payload, id) {
  __stxNativeBridge.postMessage(JSON.stringify({ id: id || String(Math.random()), type: type, payload: payload }));
}
function draw() {
  log.clicks = clicks;
  post('RENDER', {
    document: {
      id: 'root',
      type: 'View',
      style: { flexGrow: 1, padding: 12 },
      props: {},
      children: [
        { id: 'log', type: 'Text', style: {}, props: { testID: 'log', text: JSON.stringify(log) }, children: [] },
        { id: 'inc', type: 'Button', style: { height: 28 }, props: { testID: 'inc', title: 'Increment' }, events: { onPress: 'inc-handler' }, children: [] }
      ]
    }
  });
}
__stxNativeBridge.onMessage(function (text) {
  var message = JSON.parse(text);
  if (message.type === 'EVENT' && message.payload.handlerId === 'inc-handler') {
    clicks += 1;
    draw();
    return;
  }
  if (message.type === 'API_RESPONSE' && pending[message.payload.requestId]) {
    log.results[pending[message.payload.requestId]] = { data: message.payload.data };
    draw();
    return;
  }
  if (message.type === 'API_ERROR' && pending[message.payload.requestId]) {
    log.results[pending[message.payload.requestId]] = { error: message.payload.code, message: message.payload.message };
    draw();
    return;
  }
  if (message.type !== 'CRAFT_EVENT') return;
  var event = message.payload.event;
  var detail = message.payload.detail || {};
  if (event === 'craftDesktopWindowClosed') {
    log.closed.push(detail.name);
    draw();
    return;
  }
  if (event === 'craftDesktopWindowReopened') {
    log.reopened.push(detail);
    draw();
    return;
  }
  if (event !== 'craftDesktopCommand') return;
  var call = JSON.parse(detail.id);
  var id = 'call-' + call.key;
  pending[id] = call.key;
  post('API_REQUEST', { version: 1, module: call.module, method: call.method, args: call.args }, id);
});
draw();
`

interface WindowSnapshot {
  name: string
  title: string
  route: string
  shown: boolean
  panel: boolean
  hasDrawn: boolean
  keepAlive: boolean
  prewarmed: boolean
  showWasImmediate: boolean
  runtimeId: number
  errors: string[]
  nodes: Array<{ id: string, value?: string }>
}

interface Snapshot {
  windows: WindowSnapshot[]
}

interface ScreenLog {
  route: string
  bootToken: string
  evalCount: number
  clicks: number
  results: Record<string, { data?: unknown, error?: string, message?: string }>
  closed: string[]
  reopened: Array<{ name: string, route: string, params: Record<string, unknown> }>
  capabilities: string[]
}

function infoPlist(identifier: string): string {
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>${identifier}</string>
<key>CFBundleName</key><string>PrewarmFixture</string>
<key>CFBundleExecutable</key><string>PrewarmFixture</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
`
}

class Driver {
  private actions = 0
  readonly child: ReturnType<typeof Bun.spawn>

  constructor(readonly directory: string, executable: string) {
    mkdirSync(directory, { recursive: true })
    this.child = Bun.spawn([executable, '--test-dir', directory], { stdout: 'ignore', stderr: 'ignore' })
  }

  state(): Snapshot | null {
    try { return JSON.parse(readFileSync(join(this.directory, 'state.json'), 'utf8')) as Snapshot }
    catch { return null }
  }

  window(name: string): WindowSnapshot | undefined {
    return this.state()?.windows.find(entry => entry.name === name)
  }

  log(name: string): ScreenLog | null {
    const text = this.window(name)?.nodes.find(node => node.id === 'log')?.value
    return text ? JSON.parse(text) as ScreenLog : null
  }

  async until<T>(read: () => T | null | undefined | false, what: string, timeout = 30_000): Promise<T> {
    const deadline = Date.now() + timeout
    while (Date.now() < deadline) {
      const value = read()
      if (value) return value
      await Bun.sleep(50)
    }
    throw new Error(`Timed out waiting for ${what}: ${JSON.stringify(this.state())}`)
  }

  async act(action: Record<string, unknown>): Promise<Record<string, unknown>> {
    const number = ++this.actions
    writeFileSync(join(this.directory, `action-${number}.json`), JSON.stringify(action))
    return this.until(() => {
      try { return JSON.parse(readFileSync(join(this.directory, `result-${number}.json`), 'utf8')) as Record<string, unknown> }
      catch { return null }
    }, `action ${JSON.stringify(action)}`)
  }

  async call(windowName: string, key: string, module: string, method: string, args: unknown[]): Promise<{ data?: unknown, error?: string, message?: string }> {
    await this.act({ action: 'command', window: windowName, id: JSON.stringify({ key, module, method, args }) })
    return this.until(() => this.log(windowName)?.results[key], `the answer to ${key}`)
  }

  async quit(): Promise<number> {
    const number = ++this.actions
    writeFileSync(join(this.directory, `action-${number}.json`), JSON.stringify({ action: 'quit' }))
    const deadline = Date.now() + 10_000
    while (this.child.exitCode === null && Date.now() < deadline) await Bun.sleep(50)
    if (this.child.exitCode === null) this.child.kill()
    return await this.child.exited
  }
}

test.skipIf(process.platform !== 'darwin')('resolveKeepAlive respects closeBehavior, keepAlive, prewarmed, and Settings defaults', () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftMacApplication.swift'), 'utf8')
  const match = source.match(/    static func resolveKeepAlive\([\s\S]+?\n    \}/)
  expect(match?.[0]).toBeDefined()
  const dir = mkdtempSync(join(tmpdir(), 'craft-keepalive-policy-'))
  try {
    const fixture = join(dir, 'check.swift')
    const bin = join(dir, 'check')
    writeFileSync(fixture, `import Foundation
enum Policy {
${match![0]}
}
precondition(Policy.resolveKeepAlive(name: "main", isPanel: false, hasStatusItem: false, prewarmed: false, options: [:]) == true)
precondition(Policy.resolveKeepAlive(name: "settings", isPanel: false, hasStatusItem: false, prewarmed: false, options: [:]) == true)
precondition(Policy.resolveKeepAlive(name: "Settings", isPanel: false, hasStatusItem: false, prewarmed: false, options: [:]) == true)
precondition(Policy.resolveKeepAlive(name: "settings", isPanel: false, hasStatusItem: false, prewarmed: true, options: ["closeBehavior": "dispose"]) == false)
precondition(Policy.resolveKeepAlive(name: "settings", isPanel: false, hasStatusItem: false, prewarmed: true, options: ["keepAlive": false]) == false)
precondition(Policy.resolveKeepAlive(name: "inspector", isPanel: false, hasStatusItem: false, prewarmed: false, options: [:]) == false)
precondition(Policy.resolveKeepAlive(name: "inspector", isPanel: false, hasStatusItem: false, prewarmed: true, options: [:]) == true)
precondition(Policy.resolveKeepAlive(name: "inspector", isPanel: false, hasStatusItem: false, prewarmed: false, options: ["closeBehavior": "hide"]) == true)
precondition(Policy.resolveKeepAlive(name: "inspector", isPanel: false, hasStatusItem: false, prewarmed: false, options: ["keepAlive": true]) == true)
print("PASS keepAlive policy")
`)
    const build = Bun.spawnSync(['swiftc', '-swift-version', '5', fixture, '-o', bin], { stderr: 'pipe' })
    expect(build.exitCode, build.stderr.toString()).toBe(0)
    const run = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe' })
    expect(run.exitCode, run.stderr.toString()).toBe(0)
    expect(run.stdout.toString().trim()).toBe('PASS keepAlive policy')
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 60_000)

test.skipIf(process.platform !== 'darwin')('prewarms secondary windows off-screen, reuses warm runtimes across close/reopen, and disposes on opt-out or quit', async () => {
  const bundleSource = join(scratch, 'native-screen.js')
  writeFileSync(bundleSource, screen)
  const host = await buildMacOSNative({ outdir: join(scratch, 'host'), nativeBundle: bundleSource, minimumSystemVersion: '13.0', testDriver: true })

  const app = join(scratch, 'PrewarmFixture.app')
  mkdirSync(join(app, 'Contents/MacOS'), { recursive: true })
  mkdirSync(join(app, 'Contents/Resources'), { recursive: true })
  cpSync(host.executable, join(app, 'Contents/MacOS/PrewarmFixture'))
  writeFileSync(join(app, 'Contents/Info.plist'), infoPlist('dev.craft.prewarm-fixture'))
  writeFileSync(join(app, 'Contents/Resources/native-screen.js'), screen)
  writeFileSync(join(app, 'Contents/Resources/craft-app.json'), JSON.stringify({
    apiUrl: 'http://127.0.0.1:9',
    title: 'PrewarmFixture',
    route: 'Main',
    session: false,
    routes: {
      '/': 'Main',
      '/settings': 'Settings',
      '/help': 'Help',
      '/about': 'About',
    },
    prewarmWindows: [
      { name: 'settings', route: 'Settings', title: 'Settings', width: 520, height: 360 },
    ],
  }))

  const driver = new Driver(join(scratch, 'run'), join(app, 'Contents/MacOS/PrewarmFixture'))
  try {
    // 1. Main opens normally and advertises preloadWindow capability.
    const mainLog = await driver.until(() => {
      const win = driver.window('main')
      return win?.shown ? driver.log('main') : null
    }, 'main window to open')
    expect(mainLog.route).toBe('Main')
    expect(mainLog.capabilities).toContain('preloadWindow')

    // 2. Declarative prewarmWindows renders Settings off-screen without showing it.
    const prewarmedSettings = await driver.until(() => {
      const win = driver.window('settings')
      return win && win.hasDrawn && driver.log('settings') ? win : null
    }, 'prewarmed settings scene to render off-screen')
    expect(prewarmedSettings.shown).toBe(false)
    expect(prewarmedSettings.prewarmed).toBe(true)
    expect(prewarmedSettings.hasDrawn).toBe(true)
    expect(prewarmedSettings.keepAlive).toBe(true)
    const initialSettingsLog = driver.log('settings')!
    expect(initialSettingsLog.route).toBe('Settings')
    const initialSettingsRuntimeId = prewarmedSettings.runtimeId
    const initialSettingsBootToken = initialSettingsLog.bootToken

    // 3. Opening Settings reuses the warmed runtime with zero bundle re-evaluation and no blank grace wait.
    await driver.call('main', 'open-settings-1', 'Desktop', 'openWindow', [{ name: 'settings', route: 'Settings' }])
    const openedSettings = await driver.until(() => {
      const win = driver.window('settings')
      return win?.shown ? win : null
    }, 'settings window to become visible')
    expect(openedSettings.runtimeId).toBe(initialSettingsRuntimeId)
    expect(openedSettings.showWasImmediate).toBe(true)
    expect(driver.log('settings')?.bootToken).toBe(initialSettingsBootToken)

    // 4. Mutate in-memory JS state inside Settings, close it, and verify it stays warm (orderOut) rather than disposing.
    await driver.act({ action: 'press', window: 'settings', target: 'inc' })
    await driver.until(() => driver.log('settings')?.clicks === 1, 'settings click counter to increment')

    await driver.act({ action: 'close', window: 'settings' })
    const hiddenSettings = await driver.until(() => {
      const win = driver.window('settings')
      return win && !win.shown ? win : null
    }, 'settings window to hide on close')
    expect(hiddenSettings.runtimeId).toBe(initialSettingsRuntimeId)
    expect(driver.log('main')?.closed).not.toContain('settings')

    // 5. Reopening Settings (even omitting route) brings back the exact warmed runtime and state.
    await driver.call('main', 'open-settings-2', 'Desktop', 'openWindow', [{ name: 'settings', params: { pane: 'general' } }])
    const reopenedSettings = await driver.until(() => {
      const win = driver.window('settings')
      return win?.shown ? win : null
    }, 'settings window to reopen')
    expect(reopenedSettings.runtimeId).toBe(initialSettingsRuntimeId)
    expect(reopenedSettings.showWasImmediate).toBe(true)
    const reopenedLog = await driver.until(() => {
      const value = driver.log('settings')
      return value && value.reopened.length > 0 ? value : null
    }, 'settings reopened event')
    expect(reopenedLog.bootToken).toBe(initialSettingsBootToken)
    expect(reopenedLog.clicks).toBe(1)
    expect(reopenedLog.reopened[0]?.params).toEqual({ pane: 'general' })

    // 6. Imperative Desktop.preloadWindow, Window.preload, and Desktop.preloadScreen warm scenes off-screen.
    const preloadPalette = await driver.call('main', 'preload-palette', 'Desktop', 'preloadWindow', [
      { name: 'palette', route: 'Palette', title: 'Palette', width: 420, height: 280 },
    ])
    expect(preloadPalette.data).toMatchObject({ name: 'palette', prewarmed: true, hasDrawn: true })
    const warmedPalette = driver.window('palette')!
    expect(warmedPalette.shown).toBe(false)
    expect(warmedPalette.prewarmed).toBe(true)
    const paletteBootToken = driver.log('palette')!.bootToken
    const paletteRuntimeId = warmedPalette.runtimeId

    await driver.call('main', 'open-palette', 'Desktop', 'openWindow', [{ name: 'palette' }])
    const openedPalette = await driver.until(() => {
      const win = driver.window('palette')
      return win?.shown ? win : null
    }, 'palette window to open')
    expect(openedPalette.runtimeId).toBe(paletteRuntimeId)
    expect(openedPalette.showWasImmediate).toBe(true)
    expect(driver.log('palette')?.bootToken).toBe(paletteBootToken)

    const preloadHelp = await driver.call('main', 'preload-help', 'Window', 'preload', [
      { name: 'help', url: '/help', title: 'Help', width: 400, height: 260 },
    ])
    expect(preloadHelp.data).toMatchObject({ name: 'help', prewarmed: true, hasDrawn: true })
    expect(driver.window('help')?.route).toBe('Help')
    expect(driver.window('help')?.shown).toBe(false)

    const preloadAbout = await driver.call('main', 'preload-about', 'Desktop', 'preloadScreen', ['/about'])
    expect(preloadAbout.data).toBe(true)
    expect(driver.window('about')?.route).toBe('About')
    expect(driver.window('about')?.shown).toBe(false)

    // 7. Opting out with closeBehavior: 'dispose' disposes on close and notifies main.
    await driver.call('main', 'open-ephemeral-1', 'Desktop', 'openWindow', [
      { name: 'ephemeral', route: 'Ephemeral', title: 'Ephemeral', closeBehavior: 'dispose', width: 380, height: 240 },
    ])
    const ephemeralFirst = await driver.until(() => {
      const win = driver.window('ephemeral')
      return win?.shown && driver.log('ephemeral') ? win : null
    }, 'ephemeral window to open')
    expect(ephemeralFirst.keepAlive).toBe(false)
    const ephemeralFirstRuntimeId = ephemeralFirst.runtimeId
    const ephemeralFirstBootToken = driver.log('ephemeral')!.bootToken

    await driver.act({ action: 'close', window: 'ephemeral' })
    await driver.until(() => !driver.window('ephemeral'), 'ephemeral window to dispose on close')
    await driver.until(() => driver.log('main')?.closed.includes('ephemeral'), 'main to receive craftDesktopWindowClosed for ephemeral')

    await driver.call('main', 'open-ephemeral-2', 'Desktop', 'openWindow', [
      { name: 'ephemeral', route: 'Ephemeral', title: 'Ephemeral', closeBehavior: 'dispose', width: 380, height: 240 },
    ])
    const ephemeralSecond = await driver.until(() => {
      const win = driver.window('ephemeral')
      return win?.shown && driver.log('ephemeral') ? win : null
    }, 'ephemeral window to reopen cold')
    expect(ephemeralSecond.runtimeId).not.toBe(ephemeralFirstRuntimeId)
    expect(driver.log('ephemeral')?.bootToken).not.toBe(ephemeralFirstBootToken)

    // 8. Forced disposal tears down even a keepAlive window cleanly.
    await driver.call('main', 'force-close-settings', 'Desktop', 'closeWindow', [{ name: 'settings', force: true }])
    await driver.until(() => !driver.window('settings'), 'settings window to dispose on force close')
    await driver.until(() => driver.log('main')?.closed.includes('settings'), 'main to receive craftDesktopWindowClosed for settings')

    // 9. App terminates cleanly with prewarmed hidden windows still active.
    const exitCode = await driver.quit()
    expect(exitCode).toBe(0)
  }
  finally {
    if (driver.child.exitCode === null) driver.child.kill()
    await driver.child.exited
  }
}, 240_000)
