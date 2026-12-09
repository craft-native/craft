import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { createBrowserPlatform } from '../browser'

async function fixture(run: (platform: Awaited<ReturnType<typeof createBrowserPlatform>>) => Promise<void>, extra: Record<string, unknown> = {}) {
  const data = new Map<string, string>()
  const saved = new Map<string, PropertyDescriptor | undefined>()
  const globals: Record<string, unknown> = {
    localStorage: { get length() { return data.size }, getItem: (key: string) => data.get(key) ?? null, setItem: (key: string, value: string) => data.set(key, value), removeItem: (key: string) => data.delete(key), key: (i: number) => [...data.keys()][i] ?? null },
    window: { addEventListener() {}, removeEventListener() {} },
    location: { origin: 'https://fixture.invalid', href: 'https://fixture.invalid/m' },
    navigator: { language: 'en', userAgent: 'Fixture' },
    ...extra,
  }
  for (const [key, value] of Object.entries(globals)) {
    saved.set(key, Object.getOwnPropertyDescriptor(globalThis, key))
    Object.defineProperty(globalThis, key, { configurable: true, writable: true, value })
  }
  let platform: Awaited<ReturnType<typeof createBrowserPlatform>> | undefined
  try { platform = await createBrowserPlatform({ namespace: 'fixture', tokenKey: 'auth_token' }); await run(platform) }
  finally {
    platform?.dispose()
    for (const [key, descriptor] of saved) { if (descriptor) Object.defineProperty(globalThis, key, descriptor); else Reflect.deleteProperty(globalThis, key) }
  }
}

describe('browser files across the JSON capability protocol', () => {
  it('writes what the shared files.write cases say and refuses the rest, as the native hosts do', async () => {
    // The same table the Android and UIKit tests run: the arguments as they
    // cross the bridge, and the bytes written, or null where the call rejects.
    // This host wrote "42", "null" and "[object Object]" as files, took any
    // encoding it did not know for utf8, and let a bad base64 payload escape
    // as a DOMException with no code.
    const { cases } = JSON.parse(readFileSync(join(import.meta.dir, '../../../android/src/files-write-cases.json'), 'utf8')) as { cases: { label: string, args: unknown[], bytes: string | null }[] }
    expect(cases.length).toBeGreaterThan(20)
    await fixture(async (platform) => {
      const signal = new AbortController().signal
      const wrong: string[] = []
      for (const row of cases) {
        const expected = row.bytes === null ? 'INVALID_ARGUMENT' : `wrote ${row.bytes}`
        let got: string
        try {
          const written = platform.resolveFile(await platform.call('Files', 'write', row.args, signal)) as File
          got = `wrote ${[...new Uint8Array(await written.arrayBuffer())].map(byte => byte.toString(16).padStart(2, '0')).join('')}`
        }
        catch (error) { got = String((error as { code?: unknown }).code ?? `${(error as Error).name} with no code`) }
        if (got !== expected) wrong.push(`${row.label}: expected ${expected}, browser ${got}`)
      }
      expect(wrong).toEqual([])
    })
  })

  it('materializes a descriptor back into a real File with unchanged bytes for multipart', async () => {
    await fixture(async (platform) => {
      const descriptor = await platform.call('Files', 'write', ['route.gpx', '<gpx/>', { type: 'application/gpx+xml' }], new AbortController().signal)
      const returned = platform.resolveFile(JSON.parse(JSON.stringify(descriptor))) as File
      expect(returned).toBeInstanceOf(File)
      expect(returned.name).toBe('route.gpx')
      expect(await returned.text()).toBe('<gpx/>')
      const form = new FormData(); form.append('file', returned)
      expect((form.get('file') as File).name).toBe('route.gpx')
      expect(await (form.get('file') as File).text()).toBe('<gpx/>')
    })
  })

  it('forgets prior account file handles and rejects work after disposal or cancellation', async () => {
    await fixture(async (platform) => {
      const signal = new AbortController().signal
      await platform.call('SecureStorage', 'set', ['auth.token', 'ava'], signal)
      const descriptor = await platform.call('Files', 'write', ['private.txt', 'private', {}], signal)
      await platform.call('SecureStorage', 'set', ['auth.token', 'ben'], signal)
      expect(platform.resolveFile(descriptor)).not.toBeInstanceOf(File)
      const aborted = new AbortController(); aborted.abort()
      await expect(platform.call('Files', 'write', ['cancelled.txt', 'no', {}], aborted.signal)).rejects.toMatchObject({ name: 'AbortError' })
      platform.dispose()
      await expect(platform.call('Files', 'write', ['disposed.txt', 'no', {}], signal)).rejects.toMatchObject({ name: 'AbortError' })
      expect(platform.capabilities).not.toContain('health')
      expect(platform.capabilities).not.toContain('push')
    })
  })

  it('clears cached browser videos and rejects downloads that settle after the clear', async () => {
    const entries = new Map<string, Response>()
    let holdCommit = false
    let committing = false
    let releaseCommit!: () => void
    const cache = {
      match: async (key: string | Request) => entries.get(typeof key === 'string' ? key : key.url)?.clone(),
      put: async (key: string, value: Response) => {
        if (holdCommit) {
          holdCommit = false
          committing = true
          await new Promise<void>(resolve => { releaseCommit = resolve })
        }
        entries.set(key, value)
      },
      keys: async () => [...entries.keys()].map(url => new Request(url)),
      delete: async (key: Request) => entries.delete(key.url),
    }
    const caches = { open: async () => cache, delete: async () => { entries.clear(); return true } }
    let release!: (value: Response) => void
    let held = false
    await fixture(async (platform) => {
      const signal = new AbortController().signal
      const url = 'https://fixture.invalid/video.mp4'
      entries.set(url, new Response('old video'))
      expect(await platform.call('Media', 'clear', [], signal)).toBe(1)
      expect(await platform.call('Media', 'path', [url], signal)).toBeNull()
      const old = platform.call('Media', 'keep', [url, {}], signal)
      while (!held) await Bun.sleep(1)
      expect(await platform.call('Media', 'clear', [], signal)).toBe(0)
      release(new Response('cancelled download'))
      await expect(old).rejects.toMatchObject({ name: 'AbortError' })
      expect(entries.size).toBe(0)
      expect(await platform.call('Media', 'keep', [url, {}], signal)).toMatchObject({ ok: true })
      expect(await entries.get(url)?.text()).toBe('new video')
      // Cache.put is not abortable: the clear must wait for it, and the
      // replacement transfer must commit after the clear finishes.
      holdCommit = true
      const nextUrl = 'https://fixture.invalid/committing.mp4'
      const oldCommit = platform.call('Media', 'keep', [nextUrl, {}], signal)
      while (!committing) await Bun.sleep(1)
      const clearing = platform.call('Media', 'clear', [], signal)
      const replacement = platform.call('Media', 'keep', [nextUrl, {}], signal)
      releaseCommit()
      await expect(oldCommit).rejects.toMatchObject({ name: 'AbortError' })
      expect(await clearing).toBe(2)
      expect(await replacement).toMatchObject({ ok: true })
      expect([...entries.keys()]).toEqual([nextUrl])
      let reading = false
      let releaseBlob!: (value: Blob) => void
      const pendingBlob = new Promise<Blob>(resolve => { releaseBlob = resolve })
      entries.set(url, Object.assign(new Response(), { clone: () => ({ blob: async () => { reading = true; return pendingBlob } }) as Response }))
      const oldPlayback = platform.resolveMedia(url)
      while (!reading) await Bun.sleep(1)
      await platform.call('Media', 'clear', [], signal)
      releaseBlob(new Blob(['old playable bytes']))
      expect(await oldPlayback).toBe(url)
    }, {
      window: { addEventListener() {}, removeEventListener() {}, caches }, caches,
      fetch: async () => {
        if (!held) { held = true; return new Promise<Response>(resolve => { release = resolve }) }
        return new Response('new video')
      },
    })
  })

  it('enforces Files.download URL/maxBytes validation, filename fallback order, and Media.usage/keep parity (#397)', async () => {
    const entries = new Map<string, Response>()
    const cache = {
      match: async (key: string | Request) => entries.get(typeof key === 'string' ? key : key.url)?.clone(),
      put: async (key: string, value: Response) => { entries.set(key, value) },
      keys: async () => [...entries.keys()].map(url => new Request(url)),
      delete: async (key: Request) => entries.delete(key.url),
    }
    const caches = { open: async () => cache, delete: async () => { entries.clear(); return true } }
    let nextResponse: () => Response = () => new Response('csv-body', { status: 200, headers: { 'content-type': 'text/csv' } })

    await fixture(async (platform) => {
      const signal = new AbortController().signal

      // Invalid download URLs and maxBytes reject with INVALID_ARGUMENT.
      for (const badUrl of ['', '   ', null, 42, 'javascript:alert(1)', 'file:///etc/passwd']) {
        await expect(platform.call('Files', 'download', [badUrl, {}], signal)).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }
      for (const badMax of [0, -1, 1.5, Number.NaN, '100', true]) {
        await expect(platform.call('Files', 'download', ['https://fixture.invalid/a.csv', { maxBytes: badMax }], signal))
          .rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }

      // Oversized declared Content-Length and oversized body reject with RESPONSE_TOO_LARGE.
      nextResponse = () => new Response('ok', { status: 200, headers: { 'content-length': '2048' } })
      await expect(platform.call('Files', 'download', ['https://fixture.invalid/big.bin', { maxBytes: 1024 }], signal))
        .rejects.toMatchObject({ code: 'RESPONSE_TOO_LARGE' })

      nextResponse = () => new Response('0123456789abcdef', { status: 200 })
      await expect(platform.call('Files', 'download', ['https://fixture.invalid/big.bin', { maxBytes: 8 }], signal))
        .rejects.toMatchObject({ code: 'RESPONSE_TOO_LARGE' })

      // Filename fallback order: explicit name > Content-Disposition > URL basename > 'download'.
      nextResponse = () => new Response('a,b\n1,2', { status: 200, headers: { 'content-type': 'text/csv' } })
      const fromUrl = await platform.call('Files', 'download', ['https://fixture.invalid/exports/route%20export.csv', {}], signal) as { ok: boolean, status: number, name: string, path: string }
      expect(fromUrl).toMatchObject({ ok: true, status: 200, name: 'route export.csv' })
      expect(await platform.call('Files', 'remove', [fromUrl.path], signal)).toBe(true)
      expect(await platform.call('Files', 'remove', [fromUrl.path], signal)).toBe(false)
      expect(await platform.call('Files', 'remove', [undefined], signal)).toBe(false)

      nextResponse = () => new Response('a,b', {
        status: 200,
        headers: { 'content-disposition': 'attachment; filename*=UTF-8\'\'track%20data.csv' },
      })
      const fromHeader = await platform.call('Files', 'download', ['https://fixture.invalid/exports/fallback.csv', {}], signal) as { name: string }
      expect(fromHeader.name).toBe('track data.csv')

      const fromOption = await platform.call('Files', 'download', ['https://fixture.invalid/exports/fallback.csv', { name: 'custom.csv' }], signal) as { name: string }
      expect(fromOption.name).toBe('custom.csv')

      // Media.keep non-2xx includes `url`, and Media.usage includes `files` + `bytes` matching iOS/Android.
      nextResponse = () => new Response('missing', { status: 404 })
      expect(await platform.call('Media', 'keep', ['https://fixture.invalid/missing.mp4', {}], signal))
        .toEqual({ ok: false, url: 'https://fixture.invalid/missing.mp4', status: 404 })

      nextResponse = () => new Response('hello media', { status: 200 })
      expect(await platform.call('Media', 'keep', ['https://fixture.invalid/clip.mp4', {}], signal))
        .toMatchObject({ ok: true, url: 'https://fixture.invalid/clip.mp4', size: 11 })
      expect(await platform.call('Media', 'usage', [], signal)).toEqual({ files: 1, bytes: 11, count: 1 })
    }, {
      window: { addEventListener() {}, removeEventListener() {}, caches },
      caches,
      fetch: async () => nextResponse(),
    })
  })
})
