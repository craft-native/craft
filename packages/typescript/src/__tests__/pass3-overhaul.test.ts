import { afterEach, describe, expect, it } from 'bun:test'
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { Database, isMutatingSql } from '../api/db.js'
import { copy, fs as craftFs, move } from '../api/fs.js'
import { HttpClient, WebSocketClient } from '../api/http.js'
import { createNavigationStack } from '../api/navigation.js'
import { notifications, pushNotifications } from '../api/notifications.js'
import { createOfflineQueue } from '../api/offline-queue.js'
import { onReady } from '../api/runtime.js'
import { openExternal, system } from '../api/shell.js'
import { SystemTray } from '../api/tray.js'
import { createVirtualList } from '../api/virtual-list.js'
import { Window } from '../api/window.js'
import { registerBridgeInvoker } from '../bridge/invoke.js'
import { createSplitView } from '../components/native.js'
import { Sidebar } from '../components/sidebar.js'
import { createDevServerFetchHandler } from '../cli-helpers.js'
import { DevToolsServer } from '../dev/devtools.js'
import { ErrorOverlay } from '../dev/error-overlay.js'
import { createHmrClient, HotReloadServer } from '../dev/hot-reload.js'
import { renderWixSource } from '../package.js'
import { PluginManager, safeExtractTar, validatePluginName } from '../plugins/index.js'
import { ContentSecurityPolicy, CORSHandler, sanitizers, validators } from '../security/browser.js'
import { CertificatePinner, SecureStorage } from '../security/index.js'
import { getFullPageHTML, renderArcSidebar, renderOrbStackSidebar, renderTahoeSidebar } from '../styles/sidebar-templates.js'
import { createTempDir, removeTempDir } from '../temp-dir.js'
import { assertSafeZipArchive, AutoUpdater } from '../updater/index.js'

const tempDirs: string[] = []
function makeTemp(prefix: string): string {
  const dir = createTempDir(prefix)
  tempDirs.push(dir)
  return dir
}

const g = globalThis as Record<string, any>
const origWindow = g.window
const origDocument = g.document
const origFetch = globalThis.fetch
const origWebSocket = g.WebSocket

afterEach(() => {
  while (tempDirs.length > 0) {
    removeTempDir(tempDirs.pop()!)
  }
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
  if (origDocument === undefined) delete g.document
  else g.document = origDocument
  globalThis.fetch = origFetch
  if (origWebSocket === undefined) delete g.WebSocket
  else g.WebSocket = origWebSocket
  registerBridgeInvoker(null)
})

function buildMinimalZipWithComment(entries: Array<{ name: string; data: Uint8Array }>, comment: Buffer): Buffer {
  const locals: Buffer[] = []
  const centrals: Buffer[] = []
  let offset = 0
  for (const entry of entries) {
    const nameBytes = Buffer.from(entry.name, 'utf8')
    const lfh = Buffer.alloc(30)
    lfh.writeUInt32LE(0x04034B50, 0)
    lfh.writeUInt16LE(20, 4)
    lfh.writeUInt32LE(entry.data.length, 18)
    lfh.writeUInt32LE(entry.data.length, 22)
    lfh.writeUInt16LE(nameBytes.length, 26)
    locals.push(lfh, nameBytes, Buffer.from(entry.data))

    const cdh = Buffer.alloc(46)
    cdh.writeUInt32LE(0x02014B50, 0)
    cdh.writeUInt16LE(20, 4)
    cdh.writeUInt16LE(20, 6)
    cdh.writeUInt32LE(entry.data.length, 20)
    cdh.writeUInt32LE(entry.data.length, 24)
    cdh.writeUInt16LE(nameBytes.length, 28)
    cdh.writeUInt32LE(offset, 42)
    centrals.push(cdh, nameBytes)

    offset += lfh.length + nameBytes.length + entry.data.length
  }
  const cdBuf = Buffer.concat(centrals)
  const eocd = Buffer.alloc(22)
  eocd.writeUInt32LE(0x06054B50, 0)
  eocd.writeUInt16LE(entries.length, 8)
  eocd.writeUInt16LE(entries.length, 10)
  eocd.writeUInt32LE(cdBuf.length, 12)
  eocd.writeUInt32LE(offset, 16)
  eocd.writeUInt16LE(comment.length, 20)
  return Buffer.concat([...locals, cdBuf, eocd, comment])
}

describe('Pass 3 A: Plugins security (name validation, tar-slip, hooks, HTTPS)', () => {
  it('validates plugin names strictly and prevents traversal in uninstall/enable/disable', async () => {
    expect(() => validatePluginName('valid-plugin_1.0')).not.toThrow()
    for (const bad of ['..', '../victim', 'a/b', 'a\\b', '.hidden', 'UPPER', '', 'a'.repeat(65)]) {
      expect(() => validatePluginName(bad)).toThrow(/Invalid plugin name/)
    }

    const root = makeTemp('craft-plugin-sec-')
    const victimDir = join(root, 'victim')
    mkdirSync(victimDir, { recursive: true })
    writeFileSync(join(victimDir, 'keep.txt'), 'safe')

    const manager = new PluginManager(root)
    await expect(manager.uninstall('../../victim')).rejects.toThrow(/Invalid plugin name/)
    expect(() => manager.enable('../bad')).toThrow(/Invalid plugin name/)
    expect(() => manager.disable('../bad')).toThrow(/Invalid plugin name/)
    expect(existsSync(join(victimDir, 'keep.txt'))).toBe(true)
  })

  it('rejects hook paths escaping pluginDir in runHook', async () => {
    const root = makeTemp('craft-plugin-hook-')
    const pluginDir = join(root, '.craft', 'plugins', 'good-plugin')
    mkdirSync(pluginDir, { recursive: true })
    writeFileSync(join(root, '.craft', 'plugins.json'), JSON.stringify({
      plugins: { 'good-plugin': { version: '1.0.0', enabled: true } },
      registry: 'https://plugins.craft.dev',
    }))
    writeFileSync(join(pluginDir, 'craft-plugin.json'), JSON.stringify({
      name: 'good-plugin',
      version: '1.0.0',
      description: 'test',
      main: 'index.js',
      permissions: [],
      hooks: { build: '../../../evil.js' },
    }))
    const manager = new PluginManager(root)
    await expect(manager.runHook('build', {})).rejects.toThrow(/escapes allowed directory/)
  })

  it('safeExtractTar handles filenames with spaces and rejects symlinks/traversal', () => {
    const work = makeTemp('craft-tar-test-')
    const src = join(work, 'src')
    const dest = join(work, 'dest')
    mkdirSync(src, { recursive: true })
    mkdirSync(dest, { recursive: true })

    // Safe tarball with spaces in filename
    writeFileSync(join(src, 'my file with spaces.txt'), 'ok')
    const safeTar = join(work, 'safe.tgz')
    execFileSync('tar', ['-czf', safeTar, '-C', src, 'my file with spaces.txt'])
    safeExtractTar(safeTar, dest)
    expect(readFileSync(join(dest, 'my file with spaces.txt'), 'utf-8')).toBe('ok')

    // Hostile tarball containing a symlink
    const symSrc = join(work, 'sym-src')
    mkdirSync(symSrc, { recursive: true })
    symlinkSync('/etc/passwd', join(symSrc, 'escape'))
    const symTar = join(work, 'sym.tgz')
    execFileSync('tar', ['-czf', symTar, '-C', symSrc, 'escape'])
    expect(() => safeExtractTar(symTar, dest)).toThrow(/disallowed entry type/)
  }, 30_000)

  it('enforces https: including redirect target URLs in installFromUrl', async () => {
    const root = makeTemp('craft-plugin-https-')
    const manager = new PluginManager(root)
    await expect(manager.install('http://example.com/plugin.tgz')).rejects.toThrow(/must use https:/)

    globalThis.fetch = (async () => {
      const res = new Response(new Uint8Array([1, 2, 3]), { status: 200 })
      Object.defineProperty(res, 'url', { value: 'http://evil.example/downgraded.tgz' })
      return res
    }) as unknown as typeof fetch

    await expect(manager.install('https://example.com/plugin.tgz')).rejects.toThrow(/must use https:/)
  }, 30_000)
})

describe('Pass 3 B: Sidebar templates XSS & CDN removal', () => {
  it('HTML-escapes all interpolated fields, sanitizes item.color, and omits tailwind CDN', () => {
    const xss = `"><script>alert(1)</script>'`
    const html = renderTahoeSidebar({
      header: { title: xss, subtitle: xss, avatar: xss },
      showSearch: true,
      searchPlaceholder: xss,
      sections: [{
        id: xss,
        title: xss,
        items: [{
          id: xss,
          label: xss,
          badge: xss,
          color: 'red; background-image: url(javascript:alert(1))',
        }, {
          id: 'ok',
          label: 'Safe',
          color: '#3b82f6',
        }],
      }],
    })
    expect(html).not.toContain('<script>alert(1)</script>')
    expect(html).not.toContain('background-image')
    expect(html).toContain(`style='color: #3b82f6'`)

    const arc = renderArcSidebar({ sections: [{ id: xss, title: xss, items: [{ id: xss, label: xss }] }] })
    expect(arc).not.toContain('<script>alert(1)</script>')

    const orb = renderOrbStackSidebar({
      header: { title: xss },
      items: [{ id: xss, label: xss, status: xss as any }],
    })
    expect(orb).not.toContain('<script>alert(1)</script>')

    const page = getFullPageHTML(html, 'tahoe')
    expect(page).not.toContain('cdn.tailwindcss.com')
  })
})

describe('Pass 3 B: Security index.ts & browser.ts hardening', () => {
  it('CertificatePinner normalizes trailing dots on FQDNs', () => {
    const pubKey = Buffer.from('test-public-key')
    const pin = CertificatePinner.calculatePin(pubKey)
    const pinner = new CertificatePinner({ failClosed: true })
    pinner.addPin({ hostname: 'Example.COM.', pins: [pin], includeSubdomains: true })

    expect(pinner.verify('example.com', pubKey)).toBe(true)
    expect(pinner.verify('example.com.', pubKey)).toBe(true)
    expect(pinner.verify('api.example.com.', pubKey)).toBe(true)
    expect(pinner.verify('example.com.', Buffer.from('wrong-key'))).toBe(false)
  })

  it('SecureStorage.decrypt validates strict hex and iv length', () => {
    const storage = new SecureStorage('secret-pass', { iterations: 1000 })
    const valid = storage.encrypt('hello')
    expect(storage.decrypt(valid)).toBe('hello')

    // Invalid hex in iv
    expect(() => storage.decrypt(JSON.stringify({ iv: 'zzzzzzzzzzzzzzzzzzzzzzzz', data: '', tag: '00'.repeat(16) }))).toThrow(/hex/)
    // Odd-length hex in data
    expect(() => storage.decrypt(JSON.stringify({ iv: '00'.repeat(12), data: 'abc', tag: '00'.repeat(16) }))).toThrow(/hex/)
    // Wrong iv length
    expect(() => storage.decrypt(JSON.stringify({ iv: '00'.repeat(8), data: '', tag: '00'.repeat(16) }))).toThrow(/iv length/)
    storage.destroy()
  })

  it('CSP & CORS reject header injection chars and reset RegExp lastIndex', () => {
    expect(() => new ContentSecurityPolicy({ 'script-src': ['\'self\'; object-src *'] })).toThrow(/disallowed/)
    const csp = ContentSecurityPolicy.strict()
    expect(() => csp.addSource('img-src', 'https://a.com\r\nX-Evil: 1')).toThrow(/disallowed/)
    expect(() => ContentSecurityPolicy.strict({ nonce: 'abc\ndef' })).toThrow(/disallowed/)
    expect(() => ContentSecurityPolicy.strict({ nonce: 'abc\'def' })).toThrow(/disallowed/)

    const globalRe = /^https:\/\/app\.example\.com$/g
    const cors = new CORSHandler({ origin: globalRe })
    expect(cors.getHeaders('https://app.example.com')['Access-Control-Allow-Origin']).toBe('https://app.example.com')
    // Second call with stateful /g regex must still match
    expect(cors.getHeaders('https://app.example.com')['Access-Control-Allow-Origin']).toBe('https://app.example.com')
    // Injection attempt rejected
    expect(cors.getHeaders('https://app.example.com\r\nSet-Cookie: a=b')['Access-Control-Allow-Origin']).toBeUndefined()
  })

  it('stripHtml handles Unicode \\u0130 expansion and </scripture> boundary correctly', () => {
    // \u0130 ('İ') expands to 2 chars under .toLowerCase()
    const input = `\u0130\u0130\u0130<script>alert("</scripture>");</script>safe`
    expect(sanitizers.stripHtml(input)).toBe('\u0130\u0130\u0130safe')
  })

  it('validators.integer rejects empty and whitespace-only strings', () => {
    expect(validators.integer('')).toBe(false)
    expect(validators.integer('   ')).toBe(false)
    expect(validators.integer('42')).toBe(true)
    expect(validators.integer(-7)).toBe(true)
    expect(validators.integer('3.14')).toBe(false)
  })
})

describe('Pass 3 B: Updater redirect downgrade, ZIP EOCD spoofing & URL building', () => {
  it('rejects ZIP EOCD comment spoofing where fake EOCD sits inside comment', async () => {
    const dir = makeTemp('craft-zip-eocd-')
    const zipPath = join(dir, 'spoof.zip')
    // Real archive contains a traversal entry `../evil.txt`, but appends a fake EOCD inside its comment
    // claiming 0 entries at offset 0.
    const fakeEocd = Buffer.alloc(22)
    fakeEocd.writeUInt32LE(0x06054B50, 0)
    fakeEocd.writeUInt16LE(0, 8)
    fakeEocd.writeUInt16LE(0, 10)
    fakeEocd.writeUInt32LE(0, 12)
    fakeEocd.writeUInt32LE(0, 16)
    fakeEocd.writeUInt16LE(99, 20) // mismatched comment length!

    const buf = buildMinimalZipWithComment([{ name: '../evil.txt', data: new Uint8Array([1]) }], fakeEocd)
    writeFileSync(zipPath, buf)
    await expect(assertSafeZipArchive(zipPath, dir)).rejects.toThrow(/traversal/)
  })

  it('builds check URL with searchParams and rejects HTTPS->HTTP redirect downgrade', async () => {
    let requestedUrl = ''
    globalThis.fetch = (async (url: string | URL | Request) => {
      requestedUrl = String(url)
      const res = new Response(JSON.stringify({ version: '2.0.0', releaseDate: '2026-01-01', platforms: {} }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      })
      Object.defineProperty(res, 'url', { value: 'http://downgraded.example.com/manifest.json' })
      Object.defineProperty(res, 'redirected', { value: true })
      return res
    }) as unknown as typeof fetch

    const updater = new AutoUpdater({
      updateUrl: 'https://updates.example.com/feed?existing=1',
      currentVersion: '1.0.0',
      appPath: '/tmp/app',
      allowUnsignedUpdates: true,
      autoDownload: false,
    })

    const res = await updater.checkForUpdates()
    expect(res).toBeNull()
    expect(requestedUrl).toContain('existing=1')
    expect(requestedUrl).toContain('v=1.0.0')
    expect(updater.getLastError()?.message).toMatch(/must use https:/)
  })
})

describe('Pass 3 B: Dev servers (hot-reload, devtools, error-overlay)', () => {
  it('createHmrClient serializes origin with JSON.stringify and rejects non-http protocols', () => {
    const snippet = createHmrClient('http://localhost:3001/some/path')
    expect(snippet).toContain(`"http://localhost:3001" + '/hmr-runtime.js'`)
    expect(() => createHmrClient('javascript:alert(1)')).toThrow(/Invalid HMR server URL protocol/)
  })

  it('HotReloadServer enforces realpath containment, blocks dotfiles & directories, and uses bound port', async () => {
    const root = makeTemp('craft-hmr-sec-')
    const outside = makeTemp('craft-hmr-outside-')
    writeFileSync(join(root, 'app.js'), 'console.log(1)')
    writeFileSync(join(root, '.env'), 'SECRET=1')
    mkdirSync(join(root, 'subdir'))
    writeFileSync(join(outside, 'secret.txt'), 'nope')
    symlinkSync(join(outside, 'secret.txt'), join(root, 'leak.js'))

    const hmr = new HotReloadServer({ port: 0, watchDir: root })
    hmr.start()
    try {
      const base = `http://127.0.0.1:${hmr.port}`
      expect(hmr.port).toBeGreaterThan(0)

      const runtimeRes = await fetch(`${base}/hmr-runtime.js`)
      expect(await runtimeRes.text()).toContain(`ws://localhost:${hmr.port}`)

      expect((await fetch(`${base}/hmr-module/app.js`)).status).toBe(200)
      expect((await fetch(`${base}/hmr-module/.env`)).status).toBe(403)
      expect((await fetch(`${base}/hmr-module/subdir`)).status).toBe(403)
      expect((await fetch(`${base}/hmr-module/leak.js`)).status).toBe(403)
    }
    finally {
      await hmr.stop()
    }
  })

  it('DevToolsServer validates Host header, uses bound port, and caps networkRequests', async () => {
    const devtools = new DevToolsServer({ port: 0 })
    devtools.start()
    try {
      const base = `http://127.0.0.1:${devtools.port}`
      expect(devtools.port).toBeGreaterThan(0)

      const okRes = await fetch(`${base}/json`)
      expect(okRes.status).toBe(200)
      const list = await okRes.json() as Array<{ webSocketDebuggerUrl: string }>
      expect(list[0]!.webSocketDebuggerUrl).toBe(`ws://localhost:${devtools.port}`)

      // DNS rebinding Host header rejected
      const rebindRes = await fetch(`${base}/json`, { headers: { Host: 'evil.attacker.com' } })
      expect(rebindRes.status).toBe(403)

      // Cap networkRequests at 1000 via FIFO eviction
      for (let i = 0; i < 1050; i++) {
        devtools.logNetworkRequest({
          id: `req-${i}`,
          url: `https://example.com/${i}`,
          method: 'GET',
          headers: {},
          startTime: Date.now(),
        })
      }
      const netRes = await fetch(`${base}/api/network`)
      const requests = await netRes.json() as Array<{ id: string }>
      expect(requests.length).toBe(1000)
      expect(requests[0]!.id).toBe('req-50')
    }
    finally {
      devtools.stop()
    }
  })

  it('ErrorOverlay wires Close and backdrop click via addEventListener with no inline <script>', () => {
    const listeners = new Map<string, Array<(e: any) => void>>()
    let appendedEl: any = null
    let removed = false

    const makeBtn = (id: string) => {
      const cbs: Array<(e: any) => void> = []
      listeners.set(id, cbs)
      return {
        id,
        textContent: '',
        addEventListener: (ev: string, fn: (e: any) => void) => {
          if (ev === 'click') cbs.push(fn)
        },
      }
    }

    const closeBtn = makeBtn('craft-error-close')
    const copyBtn = makeBtn('craft-error-copy')
    const reloadBtn = makeBtn('craft-error-reload')
    const overlayEl = {
      id: 'craft-error-overlay',
      querySelector: (sel: string) => {
        if (sel === '#craft-error-close') return closeBtn
        if (sel === '#craft-error-copy') return copyBtn
        if (sel === '#craft-error-reload') return reloadBtn
        return null
      },
      addEventListener: (ev: string, fn: (e: any) => void) => {
        const list = listeners.get(`overlay:${ev}`) ?? []
        list.push(fn)
        listeners.set(`overlay:${ev}`, list)
      },
      remove: () => { removed = true },
    }

    let capturedHtml = ''
    g.document = {
      getElementById: (id: string) => (id === 'craft-error-overlay' && appendedEl && !removed ? overlayEl : null),
      createElement: () => ({
        set innerHTML(html: string) { capturedHtml = html },
        get firstElementChild() { return overlayEl },
      }),
      body: {
        appendChild: (el: any) => { appendedEl = el },
      },
    }

    const overlay = new ErrorOverlay({ enableConsole: false, enableOverlay: true })
    overlay.show(new Error('Boom'))
    expect(capturedHtml).not.toContain('<script>')
    expect(listeners.get('craft-error-close')!.length).toBe(1)

    // Clicking Close hides & removes the overlay
    listeners.get('craft-error-close')![0]!({})
    expect(removed).toBe(true)
    expect(overlay.getCurrentError()).toBeNull()
  })
})

describe('Pass 3 B: Wire protocol, APIs & leak fixes', () => {
  it('shell.openExternal enforces allowlist and system.accentColor unwraps { color }/{ value }', async () => {
    await expect(openExternal('javascript:alert(1)')).rejects.toThrow(/blocked disallowed protocol/)
    await expect(openExternal('file:///etc/passwd')).rejects.toThrow(/blocked disallowed protocol/)

    const opened: string[] = []
    g.window = {
      craft: {
        shell: { openExternal: async (url: string) => { opened.push(url) } },
        system: {
          accentColor: async () => ({ color: '#007aff' }),
          language: async () => ({ value: 'en-US' }),
        },
      },
    }
    await openExternal('https://craft.dev/docs')
    expect(opened).toEqual(['https://craft.dev/docs'])
    expect(await system.accentColor()).toBe('#007aff')
    expect(await system.language()).toBe('en-US')
  })

  it('db validates database name in constructor and flags ANALYZE as mutating', () => {
    expect(() => new Database('../escape')).toThrow(/Invalid database name/)
    expect(isMutatingSql('ANALYZE')).toBe(true)
    expect(isMutatingSql('SELECT * FROM users')).toBe(false)
  })

  it('notifications & pushNotifications work standalone from api/notifications.ts', async () => {
    const shown: any[] = []
    g.window = {
      craft: {
        notifications: { show: async (opts: any) => { shown.push(opts) } },
        registerPush: async () => 'tok-123',
      },
    }
    await notifications.show({ title: 'Hi', body: 'There' })
    expect(shown).toEqual([{ title: 'Hi', body: 'There' }])
    expect(await pushNotifications.register()).toBe('tok-123')
  })

  it('Sidebar, Native components, and SystemTray use { t, a, d, i } WKWebView protocol & clean up listeners', async () => {
    const posted: any[] = []
    const added: Array<{ type: string; fn: any }> = []
    const removed: Array<{ type: string; fn: any }> = []

    g.window = {
      addEventListener: (type: string, fn: any) => { added.push({ type, fn }) },
      removeEventListener: (type: string, fn: any) => { removed.push({ type, fn }) },
      webkit: {
        messageHandlers: {
          craft: {
            postMessage: (msg: any) => {
              posted.push(msg)
              if (msg.a === 'getBounds' && msg.i !== undefined) {
                queueMicrotask(() => g.window.__craftBridgeResolve('tray.getBounds', { x: 10, y: 20, width: 30, height: 22 }, msg.i))
              }
              if (msg.a === 'getPosition' && msg.i !== undefined) {
                queueMicrotask(() => g.window.__craftBridgeResolve('splitView.getPosition', 240, msg.i))
              }
            },
          },
        },
      },
    }

    const sidebar = new Sidebar({ style: 'tahoe' })
    expect(added.length).toBe(13)
    await sidebar.collapse()
    expect(posted[0]).toMatchObject({ t: 'sidebar', a: 'collapse' })
    expect(typeof posted[0].d).toBe('string')
    await sidebar.destroy()
    expect(removed.length).toBe(13)

    const tray = new SystemTray('main')
    const bounds = await tray.getBounds()
    expect(bounds).toEqual({ x: 10, y: 20, width: 30, height: 22 })
    const boundsMsg = posted.find(m => m.t === 'tray' && m.a === 'getBounds')
    expect(typeof boundsMsg?.i).toBe('number')

    const split = await createSplitView({ id: 'sv1' })
    const pos = await split.getPosition()
    expect(pos).toBe(240)
    await split.destroy()
  })

  it('Window.close() detaches all 4 lifecycle DOM listeners', async () => {
    const added: string[] = []
    const removed: string[] = []
    g.window = {
      addEventListener: (type: string) => { added.push(type) },
      removeEventListener: (type: string) => { removed.push(type) },
      craft: { invoke: async () => undefined },
    }
    const win = new Window('w1')
    expect(added.length).toBe(4)
    await win.close()
    expect(removed.length).toBe(4)
    expect(win.isClosed).toBe(true)
  })

  it('offline-queue deduplicates hydration, removes by id, and does not re-persist on clear', async () => {
    const store = new Map<string, string>()
    let getCalls = 0
    let setCalls = 0
    let removeCalls = 0

    const storage = {
      getItem: async (k: string) => {
        getCalls++
        await new Promise(r => setTimeout(r, 10))
        return store.get(k) ?? null
      },
      setItem: async (k: string, v: string) => {
        setCalls++
        store.set(k, v)
      },
      removeItem: async (k: string) => {
        removeCalls++
        store.delete(k)
      },
    }

    const executed: string[] = []
    const queue = createOfflineQueue({
      name: 'test-q',
      storage,
      autoFlush: false,
      executor: async (action) => {
        executed.push(action.id)
      },
    })

    // Concurrent hydrate calls share a single storage.getItem
    await Promise.all([queue.hydrate(), queue.hydrate(), queue.hydrate()])
    expect(getCalls).toBe(1)

    await queue.enqueue('create', { n: 1 })
    const setsBeforeClear = setCalls
    await queue.clear()
    expect(removeCalls).toBe(1)
    expect(setCalls).toBe(setsBeforeClear)
    expect(store.size).toBe(0)
    queue.destroy()
  })

  it('navigation serializes concurrent pop() transitions and never empties stack', async () => {
    const nav = createNavigationStack({ initialPath: '/', bindBackButton: false })
    nav.push('/step-1')
    nav.onBeforePop(async () => {
      await new Promise(r => setTimeout(r, 15))
      return true
    })

    const [r1, r2] = await Promise.all([nav.pop(), nav.pop()])
    expect([r1, r2]).toEqual([true, false])
    expect(nav.stack().length).toBe(1)
    expect(nav.current().path).toBe('/')
    nav.destroy()
  })

  it('virtual-list tracks max height per multi-column row and prunes stale rows on shrink', () => {
    const list = createVirtualList({ totalCount: 10, estimateRowHeight: 50, columns: 2 })
    // Row 0 has indices 0 and 1
    expect(list.measureItem(0, 120)).toBe(true)
    expect(list.measureItem(1, 80)).toBe(false) // row max stays 120
    const range = list.getVisibleRange(0, 300)
    expect(range.items[0]!.height).toBe(120)
    expect(range.items[1]!.height).toBe(120)

    // Measure row 4 (index 8), then shrink totalCount to 4 (2 rows)
    expect(list.measureItem(8, 200)).toBe(true)
    list.setTotalCount(4)
    expect(list.getTotalHeight()).toBe(120 + 50)
  })

  it('runtime.onReady cancels pending microtask when unsubscribed', async () => {
    g.window = { craft: {} }
    let called = false
    const off = onReady(() => { called = true })
    off()
    await Promise.resolve()
    expect(called).toBe(false)
  })

  it('WebSocketClient rejects pending connect() on disconnect() and HttpClient skips retries for ReadableStream', async () => {
    class MockWebSocket {
      static OPEN = 1
      readyState = 0
      onopen: (() => void) | null = null
      onerror: ((e: any) => void) | null = null
      onclose: (() => void) | null = null
      onmessage: ((e: any) => void) | null = null
      close() { this.readyState = 3 }
    }
    g.WebSocket = MockWebSocket

    const ws = new WebSocketClient('ws://localhost:9999')
    const connectPromise = ws.connect()
    ws.disconnect()
    await expect(connectPromise).rejects.toThrow(/disconnected before connection opened/)

    // ReadableStream body should NOT be retried even when retries: 2
    let attempts = 0
    globalThis.fetch = (async () => {
      attempts++
      return new Response('err', { status: 503 })
    }) as unknown as typeof fetch

    const client = new HttpClient({ retries: 2, retryDelay: 1 })
    const stream = new ReadableStream({
      start(controller) {
        controller.enqueue(new Uint8Array([1, 2, 3]))
        controller.close()
      },
    })
    const res = await client.post('https://example.com/upload', stream)
    expect(res.status).toBe(503)
    expect(attempts).toBe(1)
  })

  it('renderWixSource escapes [ and ] in WiX Formatted registry/launch strings', () => {
    const wxs = renderWixSource({
      name: 'My [App]',
      version: '1.0.0',
      manufacturer: 'Craft',
      architecture: 'x64',
      urlSchemes: ['myapp'],
      launchUrl: 'https://example.com/path?a=[1]',
    }, 'My [App].exe')
    expect(wxs).toContain('URL:My [\\[]App[\\]] Protocol')
    expect(wxs).toContain('[\\[]1[\\]]')
    // Real WiX file reference stays intact
    expect(wxs).toContain('[#')
  })

  it('cli-helpers dev server invalidates tsCache when a transitive local import changes', async () => {
    const dir = makeTemp('craft-dev-cache-')
    mkdirSync(join(dir, 'src'), { recursive: true })
    writeFileSync(join(dir, 'index.html'), '<!doctype html><html><body></body></html>')
    writeFileSync(join(dir, 'src/helper.ts'), 'export const VALUE = "v1"\n')
    writeFileSync(join(dir, 'src/main.ts'), 'import { VALUE } from "./helper.js"\nconsole.log(VALUE)\n')

    const handler = createDevServerFetchHandler(dir, 'index.html')
    const r1 = await handler(new Request('http://127.0.0.1:3000/src/main.ts', { headers: { Host: '127.0.0.1:3000' } }))
    expect(await r1.text()).toContain('v1')

    await new Promise(r => setTimeout(r, 20))
    writeFileSync(join(dir, 'src/helper.ts'), 'export const VALUE = "v2-updated"\n')

    const r2 = await handler(new Request('http://127.0.0.1:3000/src/main.ts', { headers: { Host: '127.0.0.1:3000' } }))
    expect(await r2.text()).toContain('v2-updated')
  })

  it('fs.ts wire contract sends { path, data }, { from, to }, and unwraps { exists: false }', async () => {
    const calls: Array<{ method: string; params: any }> = []
    g.window = {
      craft: {
        invoke: async (method: string, params: any) => {
          calls.push({ method, params })
          if (method === 'fs.exists') return { exists: false }
          return undefined
        },
      },
    }

    expect(await craftFs.exists('/missing.txt')).toBe(false)
    await craftFs.writeFile('/a.txt', 'hello')
    await copy('/a.txt', '/b.txt')
    await move('/b.txt', '/c.txt')
    await craftFs.mkdir('/dir/sub', { recursive: false })

    expect(calls.find(c => c.method === 'fs.writeFile')?.params).toEqual({ path: '/a.txt', data: 'hello' })
    expect(calls.find(c => c.method === 'fs.copy')?.params).toEqual({ from: '/a.txt', to: '/b.txt' })
    expect(calls.find(c => c.method === 'fs.move')?.params).toEqual({ from: '/b.txt', to: '/c.txt' })
    expect(calls.find(c => c.method === 'fs.mkdir')?.params).toEqual({ path: '/dir/sub', recursive: false })
  })
})
