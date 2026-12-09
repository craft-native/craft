import { afterAll, expect, test } from 'bun:test'
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import process from 'node:process'
import { buildMacOSNative } from './index'

/*
 * Status items and global shortcuts through the real host: a menu-bar-only app
 * declared in craft-app.json, driven through the test driver's action files.
 * The screen speaks the raw bridge protocol, so the host is tested alone: each
 * desktop command it hears is a JSON request it sends on, and it draws a log of
 * every answer and status-item and shortcut event into a Text node.
 */
const scratch = mkdtempSync(join(tmpdir(), 'craft-macos-menubar-'))
afterAll(() => {
  Bun.spawnSync(['pkill', '-f', scratch])
  rmSync(scratch, { recursive: true, force: true })
}, 30_000)

const screen = `
var log = { route: __stxNativeRoute, results: {}, events: [], capabilities: __stxNativeBridge.capabilities };
var pending = {};
function post(type, payload, id) { __stxNativeBridge.postMessage(JSON.stringify({ id: id || String(Math.random()), type: type, payload: payload })); }
function draw() {
  post('RENDER', { document: { id: 'root', type: 'View', style: { flexGrow: 1 }, props: {}, children: [
    { id: 'log', type: 'Text', style: {}, props: { testID: 'log', text: JSON.stringify(log) }, children: [] }
  ] } });
}
__stxNativeBridge.onMessage(function (text) {
  var message = JSON.parse(text);
  if (message.type === 'API_RESPONSE' && pending[message.payload.requestId]) { log.results[pending[message.payload.requestId]] = { data: message.payload.data }; draw(); return; }
  if (message.type === 'API_ERROR' && pending[message.payload.requestId]) { log.results[pending[message.payload.requestId]] = { error: message.payload.code, message: message.payload.message }; draw(); return; }
  if (message.type !== 'CRAFT_EVENT') return;
  var event = message.payload.event, detail = message.payload.detail;
  if (event === 'craftStatusItem') { log.events.push(detail.type + ':' + detail.id); draw(); return; }
  if (event === 'craftGlobalShortcut') { log.events.push('shortcut:' + detail.id); draw(); return; }
  if (event !== 'craftDesktopCommand') return;
  var call = JSON.parse(detail.id), id = 'call-' + call.key;
  pending[id] = call.key;
  post('API_REQUEST', { version: 1, module: call.module, method: call.method, args: call.args }, id);
});
draw();
`

interface Snapshot {
  activationPolicy: string
  menu: Array<{ id?: string, label?: string, separator?: boolean }>
  statusItems: Array<{ id: string, title: string, tooltip: string, template: boolean, visible: boolean, menu: number, popover: string | null, shown: boolean, pinned: boolean }>
  shortcuts: Array<{ id: string, accelerator: string, registered: boolean, error?: string }>
  windows: Array<{ name: string, shown: boolean, panel: boolean, nodes: Array<{ id: string, value?: string }> }>
}
interface ScreenLog { route: string, results: Record<string, { data?: unknown, error?: string, message?: string }>, events: string[], capabilities: string[] }

// Every modifier, so no app or system shortcut on the machine running the test already holds it.
const summon = 'ctrl+alt+cmd+shift+g'

function infoPlist(identifier: string): string {
  return `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>${identifier}</string>
<key>CFBundleName</key><string>Menubar</string>
<key>CFBundleExecutable</key><string>Menubar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>LSUIElement</key><true/>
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

  log(window = 'statusItem:geocode'): ScreenLog | null {
    const text = this.state()?.windows.find(entry => entry.name === window)?.nodes.find(node => node.id === 'log')?.value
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

  /** A request from the popover's screen, through a desktop command; resolves with its logged answer. */
  async call(key: string, module: string, method: string, args: unknown[]): Promise<{ data?: unknown, error?: string, message?: string }> {
    await this.act({ action: 'command', window: 'statusItem:geocode', id: JSON.stringify({ key, module, method, args }) })
    return this.until(() => this.log()?.results[key], `the answer to ${key}`)
  }

  async quit(): Promise<void> {
    const number = ++this.actions
    writeFileSync(join(this.directory, `action-${number}.json`), JSON.stringify({ action: 'quit' }))
    const deadline = Date.now() + 10_000
    while (this.child.exitCode === null && Date.now() < deadline) await Bun.sleep(50)
    if (this.child.exitCode === null) this.child.kill()
    await this.child.exited
  }
}

test.skipIf(process.platform !== 'darwin')('a menu-bar app shows a status item with a popover screen, a menu and global shortcuts', async () => {
  const bundleSource = join(scratch, 'native-screen.js')
  writeFileSync(bundleSource, screen)
  const host = await buildMacOSNative({ outdir: join(scratch, 'host'), nativeBundle: bundleSource, minimumSystemVersion: '13.0', testDriver: true })
  const buildVersion = Bun.spawnSync(['xcrun', 'vtool', '-show-build', host.executable])
  expect(buildVersion.exitCode).toBe(0)
  expect(buildVersion.stdout.toString()).toMatch(/\bminos 13\.0\s/)

  const app = join(scratch, 'Menubar.app')
  mkdirSync(join(app, 'Contents/MacOS'), { recursive: true })
  mkdirSync(join(app, 'Contents/Resources'), { recursive: true })
  cpSync(host.executable, join(app, 'Contents/MacOS/Menubar'))
  writeFileSync(join(app, 'Contents/Info.plist'), infoPlist('dev.craft.menubar-fixture'))
  writeFileSync(join(app, 'Contents/Resources/native-screen.js'), screen)
  writeFileSync(join(app, 'Contents/Resources/craft-app.json'), JSON.stringify({
    apiUrl: 'http://127.0.0.1:9',
    title: 'Menubar',
    route: 'Main',
    session: false,
    menuBarOnly: true,
    statusItems: [{
      id: 'geocode',
      icon: 'mappin.and.ellipse',
      tooltip: 'Quick geocode',
      popover: { route: 'Popover', width: 300, height: 200 },
      menu: [{ id: 'open-studio', label: 'Open Studio' }, { separator: true }, { id: 'quit', label: 'Quit' }],
    }],
    globalShortcuts: [{ id: 'summon', accelerator: summon }],
  }))
  const executable = join(app, 'Contents/MacOS/Menubar')

  const first = new Driver(join(scratch, 'first'), executable)
  let second: Driver | null = null
  let third: Driver | null = null
  try {
    // Menu-bar-only: no Dock icon, no window, the declared item and shortcut in place.
    const launched = await first.until(() => first.state()?.statusItems.length ? first.state() : null, 'the status item')
    expect(launched.activationPolicy).toBe('accessory')
    expect(launched.windows).toEqual([])
    expect(launched.statusItems[0]).toMatchObject({ id: 'geocode', tooltip: 'Quick geocode', template: true, visible: true, menu: 3, popover: 'Popover', shown: false, pinned: false })
    expect(launched.shortcuts).toEqual([{ id: 'summon', accelerator: summon, registered: true }])

    // A left click opens the popover, holding its own screen in a panel.
    await first.act({ action: 'statusItemClick', id: 'geocode' })
    const opened = await first.until(() => first.log(), 'the popover screen')
    expect(opened.route).toBe('Popover')
    expect(opened.capabilities).toEqual(expect.arrayContaining(['statusItem', 'globalShortcuts', 'crypto', 'secureStorage', 'secureStorageSetIfAbsent']))
    const firstId = (await first.call('first-uuid', 'Crypto', 'randomUUID', [])).data as string
    const secondId = (await first.call('second-uuid', 'Crypto', 'randomUUID', [])).data as string
    const uuidV4 = /^[a-f\d]{8}-[a-f\d]{4}-4[a-f\d]{3}-[89ab][a-f\d]{3}-[a-f\d]{12}$/
    expect(firstId).toMatch(uuidV4)
    expect(secondId).toMatch(uuidV4)
    expect(firstId).not.toBe(secondId)
    const guestKey = `guest-session-fixture-${crypto.randomUUID()}`
    try {
      const [left, right] = await Promise.all([
        first.call('insert-first', 'SecureStorage', 'setIfAbsent', [guestKey, firstId]),
        first.call('insert-second', 'SecureStorage', 'setIfAbsent', [guestKey, secondId]),
      ])
      expect([left.data, right.data].sort()).toEqual([false, true])
      expect(await first.call('read-guest', 'SecureStorage', 'get', [guestKey])).toEqual({ data: left.data === true ? firstId : secondId })
      expect((await first.call('blank-secure-key', 'SecureStorage', 'get', ['   '])).error).toBe('INVALID_ARGUMENT')
    }
    finally {
      await first.call('remove-guest', 'SecureStorage', 'remove', [guestKey])
    }
    const storagePrefix = `fixture-${crypto.randomUUID()}`
    const zetaKey = `${storagePrefix}-zeta`
    const alphaKey = `${storagePrefix}-alpha`
    try {
      // JSON objects containing null fields and top-level null must persist without crashing UserDefaults.
      expect(await first.call('storage-set-nested-null', 'Storage', 'set', [zetaKey, { note: null, step: 2 }])).toEqual({ data: true })
      expect(await first.call('storage-get-nested-null', 'Storage', 'get', [zetaKey])).toEqual({ data: { note: null, step: 2 } })
      expect(await first.call('storage-set-null', 'Storage', 'set', [alphaKey, null])).toEqual({ data: true })
      expect(await first.call('storage-get-null', 'Storage', 'get', [alphaKey])).toEqual({ data: null })
      const storedKeys = (await first.call('storage-keys', 'Storage', 'keys', [])).data as string[]
      expect(storedKeys.filter(name => name.startsWith(storagePrefix))).toEqual([alphaKey, zetaKey])
      expect((await first.call('storage-blank-key', 'Storage', 'set', ['   ', 1])).error).toBe('INVALID_ARGUMENT')
      expect((await first.call('storage-bad-arity', 'Storage', 'set', [alphaKey])).error).toBe('INVALID_ARGUMENT')
      expect(await first.call('storage-remove', 'Storage', 'remove', [alphaKey])).toEqual({ data: true })
      expect(await first.call('storage-clear', 'Storage', 'clear', [])).toEqual({ data: true })
      expect(await first.call('storage-keys-after-clear', 'Storage', 'keys', [])).toEqual({ data: [] })
      expect((await first.call('clipboard-non-string', 'Clipboard', 'write', [42])).error).toBe('INVALID_ARGUMENT')
      expect((await first.call('clipboard-unknown', 'Clipboard', 'bogus', [])).error).toBe('UNKNOWN_ACTION')
      expect((await first.call('dialog-unknown', 'Dialog', 'bogus', [{}])).error).toBe('UNKNOWN_ACTION')
      expect((await first.call('linking-unknown', 'Linking', 'bogus', ['https://example.test'])).error).toBe('UNKNOWN_ACTION')
      expect((await first.call('browser-unknown', 'Browser', 'bogus', ['https://example.test'])).error).toBe('UNKNOWN_ACTION')
      const snapKey = `snap-${crypto.randomUUID()}`
      try {
        // String snapshot values like "42" must round-trip as strings, not numbers.
        expect(await first.call('snap-set-str', 'Snapshots', 'set', [snapKey, '42'])).toEqual({ data: true })
        expect(await first.call('snap-get-str', 'Snapshots', 'get', [snapKey])).toEqual({ data: '42' })
      }
      finally {
        await first.call('snap-remove-str', 'Snapshots', 'remove', [snapKey])
      }
    }
    finally {
      await first.call('storage-cleanup-a', 'Storage', 'remove', [alphaKey])
      await first.call('storage-cleanup-z', 'Storage', 'remove', [zetaKey])
    }
    const state = first.state()!
    expect(state.statusItems[0].shown).toBe(true)
    expect(state.windows.find(window => window.name === 'statusItem:geocode')).toMatchObject({ shown: true, panel: true })

    // Escape closes it, and so does a click outside it; each is reported.
    await first.act({ action: 'escape', window: 'statusItem:geocode' })
    await first.until(() => first.log()?.events.includes('popoverHide:geocode'), 'popoverHide after Escape')
    expect(first.state()!.statusItems[0].shown).toBe(false)
    await first.act({ action: 'statusItemClick', id: 'geocode' })
    await first.until(() => first.log()?.events.includes('popoverShow:geocode'), 'popoverShow')
    await first.act({ action: 'outsideClick', id: 'geocode' })
    await first.until(() => first.log()?.events.filter(event => event === 'popoverHide:geocode').length === 2, 'popoverHide after an outside click')

    // Pinned, it stays open through both; unpinned, Escape closes it again.
    await first.act({ action: 'statusItemClick', id: 'geocode' })
    expect(await first.call('pin', 'StatusItem', 'setPinned', ['geocode', true])).toEqual({ data: true })
    await first.act({ action: 'outsideClick', id: 'geocode' })
    await first.act({ action: 'escape', window: 'statusItem:geocode' })
    expect(first.state()!.statusItems[0]).toMatchObject({ shown: true, pinned: true })
    expect(await first.call('unpin', 'StatusItem', 'setPinned', ['geocode', false])).toEqual({ data: false })
    await first.act({ action: 'escape', window: 'statusItem:geocode' })
    await first.until(() => first.state()?.statusItems[0].shown === false, 'the unpinned popover to close')

    // A right click opens the menu (its choices are desktop commands) and is reported.
    await first.act({ action: 'statusItemClick', id: 'geocode', button: 'right' })
    await first.until(() => first.log()?.events.includes('rightClick:geocode'), 'rightClick')
    expect(first.state()!.menu.map(item => item.id ?? (item.separator ? '-' : ''))).toEqual(['open-studio', '-', 'quit'])
    expect(first.log()!.events).toContain('click:geocode')

    // Update and remove; a second item with only a title.
    expect((await first.call('update', 'StatusItem', 'update', [{ id: 'geocode', title: 'Geo', tooltip: 'Geocode' }])).data).toMatchObject({ title: 'Geo', tooltip: 'Geocode', template: true, popover: 'Popover' })
    expect((await first.call('create', 'StatusItem', 'create', [{ id: 'two', title: 'Two' }])).data).toMatchObject({ id: 'two', title: 'Two', popover: null, menu: 0 })
    expect(first.state()!.statusItems.map(item => item.id)).toEqual(['geocode', 'two'])
    expect(await first.call('remove', 'StatusItem', 'remove', ['two'])).toEqual({ data: true })
    expect(first.state()!.statusItems.map(item => item.id)).toEqual(['geocode'])
    expect((await first.call('missing', 'StatusItem', 'update', [{ id: 'two', title: 'Gone' }])).error).toBe('NOT_FOUND')

    // The declared shortcut's press reaches the screen.
    expect(await first.act({ action: 'globalShortcut', id: 'summon' })).toEqual({ ok: true })
    await first.until(() => first.log()?.events.includes('shortcut:summon'), 'the summon press')

    // Conflicts and bad accelerators reject with a reason; unregister stops delivery at once.
    const taken = await first.call('dup', 'Shortcuts', 'register', [{ id: 'dup', accelerator: 'CommandOrControl+Alt+Ctrl+Shift+G' }])
    expect(taken.error).toBe('SHORTCUT_TAKEN')
    expect(taken.message).toContain('"summon"')
    expect((await first.call('modifier', 'Shortcuts', 'register', [{ id: 'bad', accelerator: 'cmd+hyper+k' }])).error).toBe('INVALID_ACCELERATOR')
    expect((await first.call('bare', 'Shortcuts', 'register', [{ id: 'bad', accelerator: 'k' }])).error).toBe('INVALID_ACCELERATOR')
    expect((await first.call('other', 'Shortcuts', 'register', [{ id: 'other', accelerator: 'ctrl+alt+cmd+shift+h' }])).data).toEqual({ id: 'other', accelerator: 'ctrl+alt+cmd+shift+h' })
    expect(await first.call('registered', 'Shortcuts', 'isRegistered', ['other'])).toEqual({ data: true })
    expect(await first.call('unregister', 'Shortcuts', 'unregister', ['other'])).toEqual({ data: true })
    expect(await first.act({ action: 'globalShortcut', id: 'other' })).toEqual({ ok: false })
    expect(await first.call('gone', 'Shortcuts', 'isRegistered', ['other'])).toEqual({ data: false })

    // Another app holding the shortcut: a second copy cannot register it, and says why.
    second = new Driver(join(scratch, 'second'), executable)
    const refused = await second.until(() => second!.state()?.shortcuts.length ? second!.state()!.shortcuts[0] : null, 'the second copy\'s shortcuts')
    expect(refused).toMatchObject({ id: 'summon', registered: false })
    expect(refused.error).toContain('another app')
    await second.quit()
    second = null

    // Quitting releases it: a copy launched afterwards registers it from the config.
    await first.quit()
    third = new Driver(join(scratch, 'third'), executable)
    const relaunched = await third.until(() => third!.state()?.shortcuts.length ? third!.state()!.shortcuts[0] : null, 'the relaunched shortcuts')
    expect(relaunched).toEqual({ id: 'summon', accelerator: summon, registered: true })
  }
  finally {
    for (const driver of [first, second, third]) {
      if (driver && driver.child.exitCode === null) driver.child.kill()
    }
  }
}, 600_000)
