import { afterEach, describe, expect, it } from 'bun:test'
import { Database } from '../api/db'
import { createClient, HttpError } from '../api/http'

const g = globalThis as Record<string, any>
const origFetch = globalThis.fetch
const origWindow = g.window

afterEach(() => {
  globalThis.fetch = origFetch
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('HttpClient AbortSignal, retries, and interceptors', () => {
  it('distinguishes caller abort (ABORTED) from timeout (TIMEOUT)', async () => {
    delete g.window
    globalThis.fetch = ((_url: any, init?: RequestInit) => new Promise((_resolve, reject) => {
      init?.signal?.addEventListener('abort', () => {
        const err = new Error('aborted')
        err.name = 'AbortError'
        reject(err)
      })
    })) as unknown as typeof fetch

    const client = createClient({ baseUrl: 'https://api.example.com', timeout: 5000 })
    const controller = new AbortController()
    const pending = client.get('/items', { signal: controller.signal })
    controller.abort()

    let caught: unknown
    try {
      await pending
    }
    catch (err) {
      caught = err
    }

    expect(caught).toBeInstanceOf(HttpError)
    expect((caught as HttpError).code).toBe('ABORTED')
  })

  it('retries transient 503 responses and runs request/response interceptors', async () => {
    delete g.window
    let attempts = 0
    let seenAuth = ''
    globalThis.fetch = (async (_url: any, init?: RequestInit) => {
      attempts++
      const headers = init?.headers as Record<string, string>
      seenAuth = headers?.Authorization ?? ''
      if (attempts < 3) {
        return new Response('unavailable', { status: 503, headers: { 'content-type': 'text/plain' } })
      }
      return new Response(JSON.stringify({ ok: true, attempt: attempts }), {
        status: 200,
        headers: { 'content-type': 'application/json' },
      })
    }) as unknown as typeof fetch

    const client = createClient({
      baseUrl: 'https://api.example.com',
      retries: 2,
      retryDelay: 5,
    })

    const offReq = client.onRequest((ctx) => {
      ctx.headers.Authorization = 'Bearer secret'
    })
    const offRes = client.onResponse((res) => ({
      ...res,
      data: { ...(res.data as Record<string, unknown>), intercepted: true },
    }))

    const res = await client.get<{ ok: boolean, attempt: number, intercepted: boolean }>('/health')
    offReq()
    offRes()

    expect(attempts).toBe(3)
    expect(seenAuth).toBe('Bearer secret')
    expect(res.data).toEqual({ ok: true, attempt: 3, intercepted: true })
  })
})

describe('Database executeBatch and migrate', () => {
  it('runs executeBatch in a single atomic transaction', async () => {
    const executed: string[] = []
    const db = new Database('batch-test')
    // Stub execute directly to verify atomic transaction framing without native SQLite
    ;(db as any).isOpen = true
    ;(db as any).execute = async (sql: string) => {
      executed.push(sql)
      return { rowsAffected: 1, lastInsertId: executed.length }
    }

    const results = await db.executeBatch([
      { sql: 'INSERT INTO notes (title) VALUES (?)', params: ['A'] },
      { sql: 'INSERT INTO notes (title) VALUES (?)', params: ['B'] },
    ])

    expect(results).toHaveLength(2)
    expect(executed).toEqual([
      'BEGIN TRANSACTION',
      'INSERT INTO notes (title) VALUES (?)',
      'INSERT INTO notes (title) VALUES (?)',
      'COMMIT',
    ])
  })

  it('applies only pending schema migrations in version order', async () => {
    const appliedVersions = new Set<number>([1])
    const statements: string[] = []
    const db = new Database('migrate-test')
    ;(db as any).isOpen = true
    ;(db as any).query = async () => [...appliedVersions].map(version => ({ version }))
    ;(db as any).execute = async (sql: string, params?: unknown[]) => {
      statements.push(sql)
      if (sql.startsWith('INSERT INTO _craft_migrations') && params) {
        appliedVersions.add(Number(params[0]))
      }
      return { rowsAffected: 1, lastInsertId: 1 }
    }

    const res = await db.migrate([
      { version: 3, name: 'add_index', up: 'CREATE INDEX idx_tasks ON tasks(done)' },
      { version: 1, name: 'init', up: 'CREATE TABLE tasks (id INTEGER PRIMARY KEY)' },
      { version: 2, name: 'add_done', up: ['ALTER TABLE tasks ADD COLUMN done INTEGER DEFAULT 0'] },
    ])

    expect(res).toEqual({ applied: [2, 3], currentVersion: 3 })
    expect(statements.includes('CREATE TABLE tasks (id INTEGER PRIMARY KEY)')).toBe(false)
    expect(statements.indexOf('ALTER TABLE tasks ADD COLUMN done INTEGER DEFAULT 0')).toBeLessThan(
      statements.indexOf('CREATE INDEX idx_tasks ON tasks(done)'),
    )
  })
})
