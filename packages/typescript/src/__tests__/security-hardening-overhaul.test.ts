import { afterAll, describe, expect, test } from 'bun:test'
import { existsSync, lstatSync, mkdirSync, readFileSync, symlinkSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeAllTempDirs, sweepOrphanedTempDirs, tempDirPrefix } from '../temp-dir'
import { getBridge, resetGlobalBridge } from '../bridge/core'
import { webkitRequest } from '../bridge/webkit-pending'
import { Database, dbAudit, KeyValueStore } from '../api/db'
import { linuxDesktopEntry, packageApp, validatePackageName } from '../package'
import { AutoUpdater } from '../updater/index'
import { Notarizer } from '../signing/index'
import { CraftApp, type CraftConfig } from '../index'
import { CertificatePinner, ContentSecurityPolicy, sanitizers, SecureStorage } from '../security/index'
import { ContentSecurityPolicy as BrowserCSP, sanitizers as browserSanitizers } from '../security/browser'
import { arrayBufferToBase64, base64ToUint8, uint8ToBase64 } from '../utils/base64'
import { createCheckpointStore } from '../browser/checkpoints'
import { network } from '../api/mobile'

afterAll(removeAllTempDirs)

describe('webkit-pending per-request unique IDs', () => {
  test('late reply for timed-out request does not resolve a subsequent request', async () => {
    const posted: unknown[] = []
    const prevWindow = globalThis.window
    const mockWindow: Record<string, unknown> = {
      webkit: {
        messageHandlers: {
          craft: {
            postMessage(msg: unknown) {
              posted.push(msg)
            },
          },
        },
      },
    }
    ;(globalThis as unknown as { window: unknown }).window = mockWindow

    try {
      const p1 = webkitRequest('readFile', { action: 'readFile', path: '/a' }, { timeoutMs: 20 })
      await expect(p1).rejects.toThrow(/timed out/i)
      const req1Id = (posted[0] as { requestId?: string }).requestId
      expect(typeof req1Id).toBe('string')
      expect(req1Id!.length).toBeGreaterThan(8)

      const p2 = webkitRequest('readFile', { action: 'readFile', path: '/b' }, { timeoutMs: 2000 })
      const req2Id = (posted[1] as { requestId?: string }).requestId
      expect(req2Id).not.toBe(req1Id)

      const resolve = mockWindow.__craftBridgeResolve as (action: string, value: unknown, requestId?: string) => boolean
      // Late reply for timed-out req1 must be ignored
      expect(resolve('readFile', 'stale-a', req1Id)).toBe(false)
      // Matching reply for req2 resolves p2
      expect(resolve('readFile', 'fresh-b', req2Id)).toBe(true)
      expect(await p2).toBe('fresh-b')
    }
    finally {
      ;(globalThis as unknown as { window: unknown }).window = prevWindow
    }
  })

  test('out-of-order replies resolve their exact matching request IDs', async () => {
    const posted: unknown[] = []
    const prevWindow = globalThis.window
    const mockWindow: Record<string, unknown> = {
      webkit: {
        messageHandlers: {
          craft: {
            postMessage(msg: unknown) {
              posted.push(msg)
            },
          },
        },
      },
    }
    ;(globalThis as unknown as { window: unknown }).window = mockWindow

    try {
      const p1 = webkitRequest('stat', { action: 'stat', path: '/1' }, { timeoutMs: 2000 })
      const p2 = webkitRequest('stat', { action: 'stat', path: '/2' }, { timeoutMs: 2000 })
      const id1 = (posted[0] as { requestId: string }).requestId
      const id2 = (posted[1] as { requestId: string }).requestId

      const resolve = mockWindow.__craftBridgeResolve as (action: string, value: unknown, requestId?: string) => boolean
      expect(resolve('stat', 'second', id2)).toBe(true)
      expect(resolve('stat', 'first', id1)).toBe(true)

      expect(await p1).toBe('first')
      expect(await p2).toBe('second')
    }
    finally {
      ;(globalThis as unknown as { window: unknown }).window = prevWindow
    }
  })
})

describe('Database security hardening & executeBatch', () => {
  test('read-only enforcement blocks comment-hidden, CTE, and stacked writes in query() and execute()', async () => {
    const calls: string[] = []
    const prevWindow = globalThis.window
    ;(globalThis as unknown as { window: unknown }).window = { craft: {} }
    resetGlobalBridge()
    const bridge = getBridge()
    bridge.request = (async (method: string, params?: Record<string, unknown>) => {
      if (method === 'db.open') {
        calls.push(`open:${String(params?.readOnly)}`)
        return {}
      }
      if (method === 'db.query') {
        calls.push(`query:${String(params?.sql)}`)
        return [{ ok: 1 }]
      }
      if (method === 'db.execute') {
        return { rowsAffected: 1, lastInsertId: 1 }
      }
      if (method === 'db.close') return {}
      throw new Error(`Unexpected method ${method}`)
    }) as typeof bridge.request

    try {
      const db = new Database('ro-test', { readOnly: true })
      await db.open()
      expect(calls).toContain('open:true')

      // Comment-hidden writes blocked in query()
      await expect(db.query('-- harmless\nINSERT INTO t VALUES (1)')).rejects.toThrow(/read-only/i)
      await expect(db.query('/* lead */ DELETE FROM t')).rejects.toThrow(/read-only/i)
      // CTE write blocked in query()
      await expect(db.query('WITH d AS (DELETE FROM t RETURNING *) SELECT * FROM d')).rejects.toThrow(/read-only/i)
      // Stacked statement blocked in query()
      await expect(db.query('SELECT 1; DROP TABLE t')).rejects.toThrow(/read-only/i)
      // Write blocked in execute()
      await expect(db.execute('UPDATE t SET a = 1')).rejects.toThrow(/read-only/i)

      // Semicolon inside string literal is allowed!
      const rows = await db.query<{ ok: number }>("SELECT 'a;b' AS literal")
      expect(rows).toEqual([{ ok: 1 }])
    }
    finally {
      resetGlobalBridge()
      ;(globalThis as unknown as { window: unknown }).window = prevWindow
    }
  })

  test('KeyValueStore validates tableName and createTable validates column types', async () => {
    const db = new Database('schema-test')
    expect(() => new KeyValueStore(db, 'kv; DROP TABLE users')).toThrow(/invalid/i)
    expect(() => new KeyValueStore(db, 'valid_kv_table')).not.toThrow()

    await expect(
      db.createTable('items', [
        { name: 'id', type: 'INTEGER; DROP TABLE users' as unknown as 'INTEGER' },
      ]),
    ).rejects.toThrow(/invalid column type/i)
  })

  test('executeBatch uses single-IPC native db.executeBatch when present', async () => {
    let batchCalls = 0
    const prevWindow = globalThis.window
    ;(globalThis as unknown as { window: unknown }).window = { craft: {} }
    resetGlobalBridge()
    const bridge = getBridge()
    bridge.request = (async (method: string, params?: Record<string, unknown>) => {
      if (method === 'db.open' || method === 'db.close') return {}
      if (method === 'db.executeBatch') {
        batchCalls++
        const stmts = (params?.statements as Array<{ sql: string }>) ?? []
        return stmts.map((_, idx) => ({ rowsAffected: 1, lastInsertId: idx + 1 }))
      }
      throw new Error(`Unexpected method ${method}`)
    }) as typeof bridge.request

    try {
      const db = new Database('batch-ipc')
      await db.open()
      const results = await db.executeBatch([
        { sql: 'INSERT INTO t VALUES (?)', params: [1] },
        { sql: 'INSERT INTO t VALUES (?)', params: [2] },
      ])
      expect(batchCalls).toBe(1)
      expect(results).toHaveLength(2)
      expect(results[1]!.lastInsertId).toBe(2)
    }
    finally {
      resetGlobalBridge()
      ;(globalThis as unknown as { window: unknown }).window = prevWindow
    }
  })

  test('dbAudit is lazy and supports subscribe/unsubscribe without node:events', () => {
    expect(dbAudit.listenerCount('query')).toBe(0)
    let count = 0
    const handler = () => {
      count++
    }
    dbAudit.on('query', handler)
    expect(dbAudit.listenerCount('query')).toBe(1)
    dbAudit.off('query', handler)
    expect(dbAudit.listenerCount('query')).toBe(0)
    expect(count).toBe(0)
  })
})

describe('Packaging name validation & desktop entry injection prevention', () => {
  test('validatePackageName rejects traversal, newlines, quotes, and shell metacharacters', () => {
    for (const bad of ['../evil', 'a/b', 'a\\b', 'app\0name', 'app\nExec=sh', 'app"x', "app'x", 'app$HOME', 'app`id`', '']) {
      expect(() => validatePackageName(bad)).toThrow()
    }
    expect(() => validatePackageName('My Craft App 2.0')).not.toThrow()
  })

  test('linuxDesktopEntry and packageApp reject unsafe names at entry', async () => {
    expect(() => linuxDesktopEntry('Evil\nExec=sh -c id', 'evil', ['craft'])).toThrow()

    await expect(packageApp({
      name: '../escape',
      version: '1.0.0',
      bundleId: 'dev.craft.test',
      binaryPath: '/usr/bin/true',
      outDir: createTempDir('craft-pkg-bad-'),
      platforms: ['linux'],
    })).rejects.toThrow()
  })
})

describe('AutoUpdater and Signing hardening', () => {
  test('AutoUpdater requires publicKeyPem by default and rejects non-HTTPS download URLs', async () => {
    const dir = createTempDir('craft-upd-sec-')

    // Without publicKeyPem or explicit allowUnsignedUpdates: true, construction fails closed
    expect(() => new AutoUpdater({
      currentVersion: '1.0.0',
      updateUrl: 'https://updates.example.com/latest.json',
      appPath: join(dir, 'App.app'),
      downloadDir: dir,
    })).toThrow(/publicKeyPem|allowUnsignedUpdates/i)

    const updater = new AutoUpdater({
      currentVersion: '1.0.0',
      updateUrl: 'https://updates.example.com/latest.json',
      appPath: join(dir, 'App.app'),
      downloadDir: dir,
      allowUnsignedUpdates: true,
    })

    ;(updater as unknown as { updateInfo: unknown }).updateInfo = {
      version: '1.1.0',
      releaseDate: '2026-01-01',
      platforms: {
        [process.platform]: {
          url: 'http://insecure.example.com/app.zip',
          sha256: '0'.repeat(64),
          size: 10,
          signature: 'abc',
        },
      },
    }
    await expect(updater.downloadUpdate()).rejects.toThrow(/https/i)
  })

  test('Notarizer refuses plaintext password on argv and signing uses https timestamp server', async () => {
    const dir = createTempDir('craft-notarize-sec-')
    const fakeDmg = join(dir, 'fake.dmg')
    writeFileSync(fakeDmg, 'not a real dmg')
    const notarizer = new Notarizer({
      appleId: 'dev@example.com',
      password: 'plaintext-secret-password',
      teamId: 'ABC1234567',
      bundleId: 'dev.craft.test',
    })
    const result = await notarizer.notarize(fakeDmg)
    expect(result.success).toBe(false)
    expect(result.error).toMatch(/keychainProfile|argv/i)

    const signingSrc = readFileSync(join(import.meta.dir, '../signing/index.ts'), 'utf8')
    expect(signingSrc).toContain('https://timestamp.digicert.com')
    expect(signingSrc).not.toContain('http://timestamp.digicert.com')
  })
})

describe('CraftApp config, dev-mode detection, and capability flags', () => {
  test('defaults devTools to false when NODE_ENV/CRAFT_ENV are unset and forwards capabilities/fsRoots', () => {
    const prevCraft = process.env.CRAFT_ENV
    const prevNode = process.env.NODE_ENV
    delete process.env.CRAFT_ENV
    delete process.env.NODE_ENV

    try {
      const cfg: CraftConfig = {
        url: 'https://example.test',
        capabilities: { fs: true, shell: false, http: ['api.example.com'] },
        fsRoots: ['/tmp/safe-root-a', '/tmp/safe-root-b'],
      }
      const app = new CraftApp(cfg)
      const args = (app as unknown as { buildArgs: () => string[] }).buildArgs()
      expect(args).not.toContain('--dev-tools')
      expect(args).toContain('--capabilities')
      const capIndex = args.indexOf('--capabilities')
      expect(args[capIndex + 1]).toContain('fs')
      expect(args[capIndex + 1]).not.toContain('shell')
      expect(args.filter(a => a === '--fs-root')).toHaveLength(2)
      expect(args).toContain('/tmp/safe-root-a')
      expect(args).toContain('/tmp/safe-root-b')
    }
    finally {
      if (prevCraft !== undefined) process.env.CRAFT_ENV = prevCraft
      if (prevNode !== undefined) process.env.NODE_ENV = prevNode
    }
  })

  test('enables devTools when CRAFT_ENV=development and disables in production', () => {
    const prevCraft = process.env.CRAFT_ENV
    try {
      process.env.CRAFT_ENV = 'development'
      const devArgs = (new CraftApp({ url: 'https://example.test' }) as unknown as { buildArgs: () => string[] }).buildArgs()
      expect(devArgs).toContain('--dev-tools')
      process.env.CRAFT_ENV = 'production'
      const prodArgs = (new CraftApp({ url: 'https://example.test' }) as unknown as { buildArgs: () => string[] }).buildArgs()
      expect(prodArgs).not.toContain('--dev-tools')
    }
    finally {
      if (prevCraft !== undefined) process.env.CRAFT_ENV = prevCraft
      else delete process.env.CRAFT_ENV
    }
  })
})

describe('Security module hardening & browser export', () => {
  test('SecureStorage.hash uses keyed HMAC-SHA256', () => {
    const s1 = new SecureStorage('a'.repeat(32))
    const s2 = new SecureStorage('b'.repeat(32))
    const h1 = s1.hash('secret-data')
    const h2 = s2.hash('secret-data')
    expect(h1).toHaveLength(64)
    expect(h1).not.toBe(h2)
    s1.destroy()
    s2.destroy()
  })

  test('CertificatePinner removes HPKP and supports failClosed mode and subdomains', () => {
    const pinner = new CertificatePinner({ failClosed: true })
    expect('getHPKPHeader' in pinner).toBe(false)
    const pubKey = Buffer.from('mock-public-key-bytes')
    const pin = CertificatePinner.calculatePin(pubKey)
    pinner.addPin({ hostname: 'api.example.com', pins: [pin], includeSubdomains: true })
    expect(pinner.verify('api.example.com', pubKey)).toBe(true)
    expect(pinner.verify('sub.api.example.com', pubKey)).toBe(true)
    expect(pinner.verify('unpinned.example.com', pubKey)).toBe(false)
  })

  test('CSP strict() drops unsafe-inline and block-all-mixed-content', () => {
    const header = ContentSecurityPolicy.strict().toString()
    expect(header).not.toContain("'unsafe-inline'")
    expect(header).not.toContain('block-all-mixed-content')
    expect(BrowserCSP.strict().toString()).toBe(header)
  })

  test('state-machine stripHtml handles quoted >, comments, scripts, unclosed tags, and pathological input', () => {
    expect(sanitizers.stripHtml('<a title="1 > 0">Hello</a>')).toBe('Hello')
    expect(sanitizers.stripHtml('before<!-- <b>hidden</b> -->after')).toBe('beforeafter')
    expect(sanitizers.stripHtml('<script>alert("xss")</script>safe')).toBe('safe')
    expect(sanitizers.stripHtml('<style>body{color:red}</style>text')).toBe('text')
    expect(sanitizers.stripHtml('ok<img src=x onerror=1')).toBe('ok')
    expect(sanitizers.stripHtml('1 < 2 and 3 > 2')).toBe('1 < 2 and 3 > 2')
    expect(browserSanitizers.stripHtml('<b>hi</b>')).toBe('hi')

    // Linear time on pathological input (would ReDoS naive regexes)
    const start = performance.now()
    const out = sanitizers.stripHtml('<'.repeat(50_000))
    expect(out.length).toBeLessThanOrEqual(1)
    expect(performance.now() - start).toBeLessThan(200)
  })
})

describe('temp-dir hardening', () => {
  test('tempDirPrefix rejects path separators and traversal', () => {
    expect(() => tempDirPrefix('../evil')).toThrow()
    expect(() => tempDirPrefix('a/b')).toThrow()
    expect(() => tempDirPrefix('a\\b')).toThrow()
    expect(() => tempDirPrefix('a\0b')).toThrow()
    expect(tempDirPrefix('craft-test')).toMatch(/^craft-test-p\d+-$/)
  })

  test('sweepOrphanedTempDirs skips symlinks instead of deleting targets', () => {
    const scratch = createTempDir('craft-symlink-test-')
    const victimDir = join(scratch, 'victim')
    mkdirSync(victimDir)
    writeFileSync(join(victimDir, 'important.txt'), 'keep')

    const fakeTmp = join(scratch, 'tmp')
    mkdirSync(fakeTmp)
    const linkPath = join(fakeTmp, 'craft-orphan-p999999-abc123')
    symlinkSync(victimDir, linkPath)

    expect(lstatSync(linkPath).isSymbolicLink()).toBe(true)
    const swept = sweepOrphanedTempDirs({ root: fakeTmp, minAgeMs: 0, isAlive: () => false })
    expect(swept).toEqual([])
    expect(existsSync(join(victimDir, 'important.txt'))).toBe(true)
  })
})

describe('Base64 utility & mobile network.onChange multiplexing', () => {
  test('base64 helpers round-trip Uint8Array and ArrayBuffer', () => {
    const bytes = new Uint8Array([0, 1, 127, 128, 255])
    expect(base64ToUint8(uint8ToBase64(bytes))).toEqual(bytes)
    expect(arrayBufferToBase64(bytes.buffer)).toBe(uint8ToBase64(bytes))
  })

  test('mobile network.onChange multiplexes multiple listeners cleanly', () => {
    const prevWindow = globalThis.window
    let bridgeCallback: ((status: { isConnected: boolean; type: 'wifi' | 'none' }) => void) | null = null
    let unsubscribeCalls = 0
    ;(globalThis as unknown as { window: unknown }).window = {
      craft: {
        network: {
          onChange: (cb: (status: { isConnected: boolean; type: 'wifi' | 'none' }) => void) => {
            bridgeCallback = cb
            return () => {
              unsubscribeCalls++
              bridgeCallback = null
            }
          },
        },
      },
    }

    try {
      const seenA: boolean[] = []
      const seenB: boolean[] = []
      const unsubA = network.onChange(s => seenA.push(s.isConnected))
      const unsubB = network.onChange(s => seenB.push(s.isConnected))

      expect(bridgeCallback).not.toBeNull()
      bridgeCallback!({ isConnected: true, type: 'wifi' })
      expect(seenA).toEqual([true])
      expect(seenB).toEqual([true])

      // Unsubscribing A must NOT drop B
      unsubA()
      expect(unsubscribeCalls).toBe(0)
      bridgeCallback!({ isConnected: false, type: 'none' })
      expect(seenA).toEqual([true])
      expect(seenB).toEqual([true, false])

      // Unsubscribing the last listener detaches bridge subscription
      unsubB()
      expect(unsubscribeCalls).toBe(1)
    }
    finally {
      ;(globalThis as unknown as { window: unknown }).window = prevWindow
    }
  })
})

describe('Browser checkpoints persistent IDB connection & readonly transactions', () => {
  test('opens IDB once, serves readOnly ops in readonly tx without touching mirror, and closes cleanly', async () => {
    const mirrorMap = new Map<string, string>()
    let mirrorWrites = 0
    const mirror: Storage = {
      get length() { return mirrorMap.size },
      key: i => [...mirrorMap.keys()][i] ?? null,
      getItem: k => mirrorMap.get(k) ?? null,
      setItem: (k, v) => { mirrorWrites++; mirrorMap.set(k, v) },
      removeItem: (k) => { mirrorWrites++; mirrorMap.delete(k) },
      clear: () => { mirrorWrites++; mirrorMap.clear() },
    }

    let openCount = 0
    let closeCount = 0
    const txModes: string[] = []
    const storeData = new Map<string, unknown>()

    const fakeDb = {
      onversionchange: null as (() => void) | null,
      onclose: null as (() => void) | null,
      close() { closeCount++ },
      createObjectStore() { return {} },
      transaction(_name: string, mode: string) {
        txModes.push(mode)
        const tx = {
          error: null as Error | null,
          oncomplete: null as (() => void) | null,
          onabort: null as (() => void) | null,
          aborted: false,
          abort() {
            this.aborted = true
            queueMicrotask(() => this.onabort?.())
          },
          objectStore() {
            return {
              get(key: string) {
                const req: { result: unknown; onsuccess: (() => void) | null } = {
                  result: storeData.get(key),
                  onsuccess: null,
                }
                queueMicrotask(() => {
                  req.onsuccess?.()
                  if (!tx.aborted) queueMicrotask(() => tx.oncomplete?.())
                })
                return req
              },
              put(val: unknown, key: string) {
                storeData.set(key, val)
                return {}
              },
            }
          },
        }
        return tx
      },
    }

    const prevIdb = globalThis.indexedDB
    ;(globalThis as unknown as { indexedDB: unknown }).indexedDB = {
      open() {
        openCount++
        const req: {
          result: typeof fakeDb
          error: null
          onupgradeneeded: (() => void) | null
          onsuccess: (() => void) | null
          onerror: (() => void) | null
          onblocked: (() => void) | null
        } = {
          result: fakeDb,
          error: null,
          onupgradeneeded: null,
          onsuccess: null,
          onerror: null,
          onblocked: null,
        }
        queueMicrotask(() => {
          req.onupgradeneeded?.()
          req.onsuccess?.()
        })
        return req
      },
    }

    try {
      const runner = createCheckpointStore(mirror, 'ns')
      // Write operation
      await runner(s => { s.setItem('ns:account:guest:storage:k1', '"v1"') })
      const writesAfterSet = mirrorWrites

      // Two readonly operations
      const v1 = await runner(s => s.getItem('ns:account:guest:storage:k1'), undefined, true)
      const v2 = await runner(s => s.getItem('ns:account:guest:storage:k1'), undefined, true)
      expect(v1).toBe('"v1"')
      expect(v2).toBe('"v1"')

      // Opened IndexedDB only ONCE across migration + write + 2 reads
      expect(openCount).toBe(1)
      // Readonly queries used 'readonly' transactions and never wrote to mirror
      expect(txModes).toEqual(['readwrite', 'readwrite', 'readonly', 'readonly'])
      expect(mirrorWrites).toBe(writesAfterSet)

      runner.close()
      expect(closeCount).toBe(1)
    }
    finally {
      ;(globalThis as unknown as { indexedDB: unknown }).indexedDB = prevIdb
    }
  })
})
