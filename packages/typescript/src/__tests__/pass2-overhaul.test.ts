import { afterEach, describe, expect, it } from 'bun:test'
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { spawnSync } from 'node:child_process'
import {
  buildPreviewSpawnArgs,
  bundleWebEntryToHtml,
  computeCspSha256Hash,
  createDevServerFetchHandler,
  mergeCspHashes,
  replaceTemplateVars,
  validateInitProjectName,
} from '../cli-helpers.js'
import { clipboard } from '../api/clipboard.js'
import { dialog } from '../api/dialog.js'
import { app } from '../api/app.js'
import { readBinaryFile, validatePath, writeBinaryFile } from '../api/fs.js'
import { openDatabase, openDatabaseReadOnly } from '../api/db.js'
import { HttpClient, WebSocketClient } from '../api/http.js'
import { randomString } from '../api/crypto.js'
import { NativeBridge } from '../bridge/core.js'
import { CORSHandler, sanitizers, validators } from '../security/browser.js'
import { SecureStorage } from '../security/index.js'
import { assertSafeZipArchive, compareSemver } from '../updater/index.js'
import { normalizeLinuxArch } from '../package.js'
import { HotReloadServer } from '../dev/hot-reload.js'
import { DevToolsServer } from '../dev/devtools.js'
import { createTempDir, removeTempDir } from '../temp-dir.js'

const tempDirs: string[] = []
function makeTemp(prefix: string): string {
  const dir = createTempDir(prefix)
  tempDirs.push(dir)
  return dir
}

const g = globalThis as Record<string, any>
const origWindow = g.window
const origFetch = globalThis.fetch

afterEach(() => {
  while (tempDirs.length > 0) {
    removeTempDir(tempDirs.pop()!)
  }
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
  globalThis.fetch = origFetch
})

function buildTestZip(entries: Array<{ name: string; data: Uint8Array; unixMode?: number }>): Buffer {
  const locals: Buffer[] = []
  const centrals: Buffer[] = []
  let offset = 0
  for (const entry of entries) {
    const nameBytes = Buffer.from(entry.name, 'utf8')
    const lfh = Buffer.alloc(30)
    lfh.writeUInt32LE(0x04034B50, 0)
    lfh.writeUInt16LE(20, 4)
    lfh.writeUInt16LE(0, 8) // store
    lfh.writeUInt32LE(entry.data.length, 18)
    lfh.writeUInt32LE(entry.data.length, 22)
    lfh.writeUInt16LE(nameBytes.length, 26)
    locals.push(lfh, nameBytes, Buffer.from(entry.data))

    const cdh = Buffer.alloc(46)
    cdh.writeUInt32LE(0x02014B50, 0)
    cdh.writeUInt16LE(entry.unixMode !== undefined ? (3 << 8) | 20 : 20, 4)
    cdh.writeUInt16LE(20, 6)
    cdh.writeUInt32LE(entry.data.length, 20)
    cdh.writeUInt32LE(entry.data.length, 24)
    cdh.writeUInt16LE(nameBytes.length, 28)
    if (entry.unixMode !== undefined) {
      cdh.writeUInt32LE((entry.unixMode << 16) >>> 0, 38)
    }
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
  return Buffer.concat([...locals, cdBuf, eocd])
}

describe('P0: craft build bundler CSP, replacers, LFI & CSS minification', () => {
  it('preserves $& / $$ / $` / $\' sequences and merges exact SHA-256 CSP hashes', async () => {
    const dir = makeTemp('craft-build-')
    mkdirSync(join(dir, 'src'), { recursive: true })
    writeFileSync(
      join(dir, 'src/app.ts'),
      `export const tricky = "$& $$ $\` $'"; console.log(tricky);\n`,
    )
    writeFileSync(
      join(dir, 'src/style.css'),
      `/* comment */ body { background: url("data:image/svg+xml;utf8,/*keep*/<svg></svg>"); content: "$& $$"; }\n`,
    )
    writeFileSync(
      join(dir, 'index.html'),
      `<!DOCTYPE html>
<html>
<head>
  <meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none'">
  <link rel="stylesheet" href="./src/style.css">
</head>
<body>
  <div id="app"></div>
  <script type="module" src="./src/app.ts"></script>
</body>
</html>`,
    )

    const out = await bundleWebEntryToHtml('./index.html', dir, true)
    expect(out).toContain(`$& $$ $\` $'`)
    expect(out).toContain('/*keep*/')

    const scriptMatch = out.match(/<script type="module">([\s\S]*?)<\/script>/)
    const styleMatch = out.match(/<style>([\s\S]*?)<\/style>/)
    expect(scriptMatch).not.toBeNull()
    expect(styleMatch).not.toBeNull()

    const expectedScriptHash = computeCspSha256Hash(scriptMatch![1]!)
    const expectedStyleHash = computeCspSha256Hash(styleMatch![1]!)
    expect(out).toContain(`script-src 'self' ${expectedScriptHash}`)
    expect(out).toContain(`style-src 'self' ${expectedStyleHash}`)
  })

  it('emits strict CSP with exact script SHA-256 hash when entry is a raw .ts file', async () => {
    const dir = makeTemp('craft-build-ts-')
    writeFileSync(join(dir, 'entry.ts'), 'console.log("hello $$ $&");\n')
    const out = await bundleWebEntryToHtml('./entry.ts', dir, true)
    const scriptMatch = out.match(/<script type="module">([\s\S]*?)<\/script>/)
    expect(scriptMatch).not.toBeNull()
    const hash = computeCspSha256Hash(scriptMatch![1]!)
    expect(out).toContain(`http-equiv="Content-Security-Policy"`)
    expect(out).toContain(`script-src 'self' ${hash}`)
  })

  it('blocks LFI traversal and symlink escapes outside projectDir', async () => {
    const dir = makeTemp('craft-build-lfi-')
    const outside = makeTemp('craft-outside-')
    const secretFile = join(outside, 'secret.css')
    writeFileSync(secretFile, 'body { color: red; }')

    writeFileSync(
      join(dir, 'index.html'),
      `<!DOCTYPE html><html><head><link rel="stylesheet" href="../../../../etc/passwd"></head></html>`,
    )
    await expect(bundleWebEntryToHtml('./index.html', dir, false)).rejects.toThrow(/outside project root/)

    symlinkSync(secretFile, join(dir, 'escaped.css'))
    writeFileSync(
      join(dir, 'index.html'),
      `<!DOCTYPE html><html><head><link rel="stylesheet" href="./escaped.css"></head></html>`,
    )
    await expect(bundleWebEntryToHtml('./index.html', dir, false)).rejects.toThrow(/outside project root/)
  })

  it('merges CSP hashes cleanly without corrupting existing directives', () => {
    const html = `<meta http-equiv="Content-Security-Policy" content="default-src 'self'; object-src 'none'">`
    const merged = mergeCspHashes(html, ['\'sha256-abc\''], ['\'sha256-def\''])
    expect(merged).toContain(`script-src 'self' 'sha256-abc'`)
    expect(merged).toContain(`style-src 'self' 'sha256-def'`)
  })
})

describe('P0: craft dev, craft init, craft preview, HMR, and DevTools hardening', () => {
  it('enforces Host allowlist, dotfile blocking, symlink containment, security headers, and TS build cache', async () => {
    const dir = makeTemp('craft-dev-')
    const outside = makeTemp('craft-dev-out-')
    writeFileSync(join(dir, 'index.html'), '<h1>Hello</h1>')
    writeFileSync(join(dir, '.env'), 'SECRET=1')
    mkdirSync(join(dir, '.git'), { recursive: true })
    writeFileSync(join(dir, '.git/config'), '[core]')
    mkdirSync(join(dir, 'sub'), { recursive: true })
    writeFileSync(join(dir, 'main.ts'), 'export const x: number = 42;\n')
    writeFileSync(join(outside, 'leak.txt'), 'TOP_SECRET')
    symlinkSync(join(outside, 'leak.txt'), join(dir, 'link.txt'))

    const handler = createDevServerFetchHandler(dir, join(dir, 'index.html'))

    // DNS rebinding host rejected
    const badHost = await handler(new Request('http://127.0.0.1:3000/', { headers: { host: 'evil.com:3000' } }))
    expect(badHost.status).toBe(403)

    // Allowed host serves index with security headers
    const ok = await handler(new Request('http://127.0.0.1:3000/', { headers: { host: '127.0.0.1:3000' } }))
    expect(ok.status).toBe(200)
    expect(ok.headers.get('X-Content-Type-Options')).toBe('nosniff')
    expect(ok.headers.get('Cross-Origin-Resource-Policy')).toBe('same-origin')

    // Dotfiles blocked
    expect((await handler(new Request('http://127.0.0.1:3000/.env', { headers: { host: 'localhost:3000' } }))).status).toBe(403)
    expect((await handler(new Request('http://127.0.0.1:3000/.git/config', { headers: { host: 'localhost:3000' } }))).status).toBe(403)

    // Directory reads blocked
    expect((await handler(new Request('http://127.0.0.1:3000/sub', { headers: { host: 'localhost:3000' } }))).status).toBe(403)

    // Symlink escape blocked
    expect((await handler(new Request('http://127.0.0.1:3000/link.txt', { headers: { host: 'localhost:3000' } }))).status).toBe(403)

    // Concurrent TS build requests share in-flight build & cache by mtime
    const [r1, r2] = await Promise.all([
      handler(new Request('http://127.0.0.1:3000/main.ts', { headers: { host: 'localhost:3000' } })),
      handler(new Request('http://127.0.0.1:3000/main.ts', { headers: { host: 'localhost:3000' } })),
    ])
    expect(r1.status).toBe(200)
    expect(r2.status).toBe(200)
    expect(await r1.text()).toContain('42')
    expect(await r2.text()).toContain('42')
  })

  it('validates craft init project names and escapes template variables', () => {
    expect(() => validateInitProjectName('MyApp')).not.toThrow()
    expect(() => validateInitProjectName('my-cool_app')).not.toThrow()
    expect(() => validateInitProjectName('../escape')).toThrow()
    expect(() => validateInitProjectName('a/b')).toThrow()
    expect(() => validateInitProjectName('.hidden')).toThrow()
    expect(() => validateInitProjectName('foo;rm -rf /')).toThrow()
    expect(() => validateInitProjectName('foo\0bar')).toThrow()

    const html = replaceTemplateVars('<title>{{APP_NAME}}</title>', {
      name: 'A & B <test>',
      appNameSlug: 'a-b',
      bundleId: 'com.example.ab',
    }, '.html')
    expect(html).toBe('<title>A &amp; B &lt;test&gt;</title>')

    const preview = buildPreviewSpawnArgs(undefined, 3456, './dist')
    expect(preview.host).toBe('127.0.0.1')
    expect(preview.bunxArgs).toContain('tcp://127.0.0.1:3456')
    expect(preview.pythonArgs).toContain('--bind')
    expect(preview.pythonArgs).toContain('127.0.0.1')
  })

  it('rejects untrusted WebSocket origins in HotReloadServer and null origin in DevToolsServer', async () => {
    const dir = makeTemp('craft-hmr-origin-')
    const hmr = new HotReloadServer({ watchDir: dir, port: 0 })
    hmr.start()
    try {
      const res = await fetch(`http://127.0.0.1:${hmr.port}/`, {
        headers: {
          Upgrade: 'websocket',
          Connection: 'Upgrade',
          'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==',
          'Sec-WebSocket-Version': '13',
          Origin: 'https://evil.example.com',
        },
      })
      expect(res.status).toBe(403)
    }
    finally {
      await hmr.stop()
    }

    const dt = new DevToolsServer({ port: 0 })
    const isAllowed = (dt as unknown as { isAllowedOrigin(o: string): boolean }).isAllowedOrigin.bind(dt)
    expect(isAllowed('null')).toBe(false)
    expect(isAllowed('http://127.0.0.1:3000')).toBe(true)
    expect(isAllowed('https://evil.example.com')).toBe(false)
  })
})

describe('P0: create-craft templates work cleanly under strict CSP and craft build', () => {
  for (const template of ['minimal', 'full-featured', 'todo-app'] as const) {
    it(`scaffolds ${template} with ./index.html entry, zero inline assets, and bundles cleanly with SHA-256 CSP hashes`, async () => {
      const parentDir = makeTemp(`create-craft-${template}-`)
      const cliPath = join(import.meta.dir, '../../../create-craft/bin/cli.ts')
      const res = spawnSync('bun', [cliPath, 'demo-app', '--template', template, '--skip-install'], {
        cwd: parentDir,
        encoding: 'utf-8',
      })
      expect(res.status).toBe(0)

      const appDir = join(parentDir, 'demo-app')
      const cfg = readFileSync(join(appDir, 'craft.config.ts'), 'utf-8')
      expect(cfg).toContain(`entry: './index.html'`)

      const indexHtml = readFileSync(join(appDir, 'index.html'), 'utf-8')
      expect(indexHtml).toContain(`http-equiv="Content-Security-Policy"`)
      expect(indexHtml).not.toContain('<style>')
      expect(indexHtml).not.toMatch(/<script(?![^>]*\bsrc=)/i)

      const bundled = await bundleWebEntryToHtml('./index.html', appDir, true)
      const styleMatch = bundled.match(/<style>([\s\S]*?)<\/style>/)
      expect(styleMatch).not.toBeNull()
      expect(bundled).toContain(computeCspSha256Hash(styleMatch![1]!))

      if (template === 'todo-app') {
        expect(existsSync(join(appDir, 'src/main.ts'))).toBe(true)
        const scriptMatch = bundled.match(/<script type="module">([\s\S]*?)<\/script>/)
        expect(scriptMatch).not.toBeNull()
        expect(bundled).toContain(computeCspSha256Hash(scriptMatch![1]!))
      }
    }, 30_000)
  }
})

describe('P0: clipboard, dialog, and app prefer window.craft and use {t,a,d,i} WKWebView fallback', () => {
  it('prefers window.craft.clipboard / window.craft.invoke over raw webkit.messageHandlers', async () => {
    const webkitPosted: unknown[] = []
    const nativeCalls: string[] = []
    g.window = {
      webkit: { messageHandlers: { craft: { postMessage: (m: unknown) => webkitPosted.push(m) } } },
      craft: {
        clipboard: {
          writeText: async (text: string) => { nativeCalls.push(`writeText:${text}`) },
          readText: async () => 'from-native',
        },
        invoke: async (method: string) => {
          nativeCalls.push(`invoke:${method}`)
          return { canceled: false, filePaths: ['/tmp/a.txt'] }
        },
      },
    }

    await clipboard.writeText('hi')
    expect(await clipboard.readText()).toBe('from-native')
    const opened = await dialog.openFile()
    expect(opened.filePaths).toEqual(['/tmp/a.txt'])
    expect(webkitPosted).toHaveLength(0)
    expect(nativeCalls).toEqual(['writeText:hi', 'invoke:dialog.openFile'])
  })

  it('uses compact { t, a, d, i } envelope when falling back to bare WKWebView', async () => {
    const posted: Array<Record<string, unknown>> = []
    g.window = {
      webkit: { messageHandlers: { craft: { postMessage: (m: Record<string, unknown>) => posted.push(m) } } },
    }

    await clipboard.writeText('compact')
    expect(posted[0]).toMatchObject({ t: 'clipboard', a: 'writeText', d: JSON.stringify({ text: 'compact' }) })
    expect(typeof posted[0]!.i).toBe('number')

    const infoPromise = app.getInfo()
    const last = posted.at(-1)!
    expect(last).toMatchObject({ t: 'app', a: 'getInfo' })
    expect(typeof last.i).toBe('number')
    expect(g.window.__craftBridgeResolve('app.getInfo', { name: 'Demo', version: '1.0.0' }, last.i)).toBe(true)
    expect((await infoPromise).name).toBe('Demo')
  })
})

describe('P1: security, updater, API & packaging hardening', () => {
  it('SecureStorage.decrypt rejects non-string fields and truncated auth tags', () => {
    const s = new SecureStorage('pw', { salt: Buffer.from('0123456789abcdef0123456789abcdef'), iterations: 1000 })
    const valid = JSON.parse(s.encrypt('secret'))
    expect(s.decrypt(JSON.stringify(valid))).toBe('secret')
    expect(() => s.decrypt(JSON.stringify({ iv: 123, data: valid.data, tag: valid.tag }))).toThrow(/must be strings/)
    expect(() => s.decrypt(JSON.stringify({ ...valid, tag: valid.tag.slice(0, 8) }))).toThrow(/auth tag length/)
    s.destroy()
  })

  it('CORSHandler, validators.url, validators.noScript, and stripHtmlStateMachine are hardened', () => {
    const cors = new CORSHandler({ origin: /^https:\/\/.*\.example\.com$/, credentials: true })
    expect(cors.getHeaders('https://app.example.com')['Access-Control-Allow-Origin']).toBe('https://app.example.com')
    expect(cors.getHeaders('https://app.example.com')['Vary']).toBe('Origin')
    expect(cors.getHeaders('https://evil.org')['Access-Control-Allow-Origin']).toBeUndefined()

    expect(validators.url('https://example.com')).toBe(true)
    expect(validators.url('javascript:alert(1)')).toBe(false)
    expect(validators.url('file:///etc/passwd')).toBe(false)
    expect(validators.url('mailto:a@b.com', ['mailto:'])).toBe(true)

    expect(validators.noScript('<img/onerror=alert(1)>')).toBe(false)
    expect(validators.noScript('<svg/onload=x()>')).toBe(false)
    expect(validators.noScript('Hello world')).toBe(true)

    const manyScripts = '<script>a</script>'.repeat(2000) + 'ok'
    expect(sanitizers.stripHtml(manyScripts)).toBe('ok')
  })

  it('compareSemver handles pre-releases and assertSafeZipArchive blocks Zip-Slip & symlinks', async () => {
    expect(compareSemver('1.2.3', '1.2.3-beta.1')).toBe(1)
    expect(compareSemver('1.2.3-beta.1', '1.2.3')).toBe(-1)
    expect(compareSemver('1.2.3-beta.10', '1.2.3-beta.2')).toBe(1)
    expect(compareSemver('1.2.3-beta.1', '1.2.3-alpha.9')).toBe(1)
    expect(compareSemver('1.2.3+build.1', '1.2.3+build.2')).toBe(0)

    const dir = makeTemp('craft-zip-')
    const safeZip = join(dir, 'safe.zip')
    writeFileSync(safeZip, buildTestZip([{ name: 'app/index.html', data: new TextEncoder().encode('ok') }]))
    await expect(assertSafeZipArchive(safeZip, dir)).resolves.toBeUndefined()

    const slipZip = join(dir, 'slip.zip')
    writeFileSync(slipZip, buildTestZip([{ name: '../escape.exe', data: new Uint8Array([1]) }]))
    await expect(assertSafeZipArchive(slipZip, dir)).rejects.toThrow(/path traversal/)

    const driveZip = join(dir, 'drive.zip')
    writeFileSync(driveZip, buildTestZip([{ name: 'C:/Windows/evil.dll', data: new Uint8Array([1]) }]))
    await expect(assertSafeZipArchive(driveZip, dir)).rejects.toThrow(/absolute path/)

    const linkZip = join(dir, 'link.zip')
    writeFileSync(linkZip, buildTestZip([{ name: 'evil-link', data: new TextEncoder().encode('/etc/passwd'), unixMode: 0o120777 }]))
    await expect(assertSafeZipArchive(linkZip, dir)).rejects.toThrow(/symlink/)
  })

  it('HttpClient reads malformed JSON body once without crashing and builds URLs strictly', async () => {
    const requestedUrls: string[] = []
    globalThis.fetch = (async (url: string) => {
      requestedUrls.push(String(url))
      return new Response('not-json', {
        status: 200,
        headers: { 'content-type': 'application/json' },
      })
    }) as unknown as typeof fetch

    const client = new HttpClient({ baseUrl: 'https://api.example.com' })
    const res = await client.get<string>('/http-status')
    expect(res.data).toBe('not-json')
    expect(requestedUrls[0]).toBe('https://api.example.com/http-status')

    const ws = new WebSocketClient('ws://127.0.0.1:1')
    const off = ws.on('ping', () => {})
    off()
    expect((ws as unknown as { handlers: Map<string, Set<unknown>> }).handlers.has('ping')).toBe(false)
  })

  it('randomString handles charset.length > 256 without hanging', async () => {
    let bigCharset = ''
    for (let i = 0; i < 300; i++) {
      bigCharset += String.fromCharCode(0x0100 + i)
    }
    const str = await randomString(32, bigCharset)
    expect(str).toHaveLength(32)
    for (const ch of str) {
      expect(bigCharset.includes(ch)).toBe(true)
    }
  })

  it('fs validates % filenames & routes binary read/write through window.craft.fs; db rejects slashes and %2e', async () => {
    expect(() => validatePath('/docs/100% done.txt')).not.toThrow()
    expect(() => validatePath('/docs/%2e%2e/secret')).toThrow(/traversal/)
    expect(() => validatePath('/docs/%252e%252e/secret')).toThrow(/traversal/)

    let writtenBytes: Uint8Array | null = null
    g.window = {
      craft: {
        fs: {
          writeBinaryFile: async (_path: string, data: Uint8Array) => { writtenBytes = data },
          readBinaryFile: async () => ({ data: Buffer.from([1, 2, 3]).toString('base64') }),
        },
      },
    }
    await writeBinaryFile('/tmp/bin.dat', new Uint8Array([9, 8, 7]))
    expect(Array.from(writtenBytes!)).toEqual([9, 8, 7])
    expect(Array.from(await readBinaryFile('/tmp/bin.dat'))).toEqual([1, 2, 3])

    await expect(openDatabase('/etc/passwd')).rejects.toThrow(/Invalid database name/)
    await expect(openDatabase('sub/db')).rejects.toThrow(/Invalid database name/)
    await expect(openDatabase('sub\\db')).rejects.toThrow(/Invalid database name/)
    await expect(openDatabaseReadOnly('%2e%2e')).rejects.toThrow(/Invalid database name/)
  })

  it('NativeBridge.stream drains buffered data before firing onEnd', () => {
    const listeners = new Map<string, Set<EventListener>>()
    const sent: Array<Record<string, unknown>> = []
    g.window = {
      addEventListener: (type: string, fn: EventListener) => {
        if (!listeners.has(type)) listeners.set(type, new Set())
        listeners.get(type)!.add(fn)
      },
      removeEventListener: (type: string, fn: EventListener) => {
        listeners.get(type)?.delete(fn)
      },
      webkit: { messageHandlers: { craft: { postMessage: (m: Record<string, unknown>) => sent.push(m) } } },
    }
    const bridge = new NativeBridge()
    const stream = bridge.stream<number>('test.stream')
    const streamId = sent[0]!.streamId as string
    const dispatch = (detail: Record<string, unknown>) => {
      for (const fn of listeners.get('craft-bridge-message') ?? []) {
        fn({ detail } as unknown as Event)
      }
    }

    const events: string[] = []
    // Register onEnd BEFORE data arrives and BEFORE onData is registered
    stream.onEnd(() => events.push('end'))
    dispatch({ id: 'e1', type: 'stream', streamId, streamEvent: 'data', result: 1 })
    dispatch({ id: 'e2', type: 'stream', streamId, streamEvent: 'data', result: 2 })
    dispatch({ id: 'e3', type: 'stream', streamId, streamEvent: 'end' })

    // End must NOT have fired while buffered data is unread
    expect(events).toEqual([])
    stream.onData(v => events.push(`data:${v}`))
    expect(events).toEqual(['data:1', 'data:2', 'end'])
    bridge.destroy()
  })

  it('normalizeLinuxArch maps arm64/aarch64 and amd64/x86_64 cleanly', () => {
    expect(normalizeLinuxArch('arm64')).toEqual({ debArch: 'arm64', rpmArch: 'aarch64', appImageArch: 'aarch64' })
    expect(normalizeLinuxArch('aarch64')).toEqual({ debArch: 'arm64', rpmArch: 'aarch64', appImageArch: 'aarch64' })
    expect(normalizeLinuxArch('x64')).toEqual({ debArch: 'amd64', rpmArch: 'x86_64', appImageArch: 'x86_64' })
    expect(normalizeLinuxArch('amd64')).toEqual({ debArch: 'amd64', rpmArch: 'x86_64', appImageArch: 'x86_64' })
  })
})

describe('createHash sanity', () => {
  it('matches computeCspSha256Hash', () => {
    const body = 'console.log(1)'
    expect(computeCspSha256Hash(body)).toBe(`'sha256-${createHash('sha256').update(body, 'utf8').digest('base64')}'`)
  })
})
