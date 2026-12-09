import { describe, expect, it } from 'bun:test'
import { createBrowserPlatform } from '../browser'

interface Harness {
  clipboardWrites: string[]
  navigations: string[]
  popups: { url: string | null, opener: unknown }[]
  spoken: { text: string, lang: string, rate: number, pitch: number }[]
  cancels: number
}

async function fixture(
  run: (platform: Awaited<ReturnType<typeof createBrowserPlatform>>, harness: Harness) => Promise<void>,
  options: { allowPopups?: boolean, urlSchemes?: string[] } = {},
) {
  const data = new Map<string, string>()
  const harness: Harness = { clipboardWrites: [], navigations: [], popups: [], spoken: [], cancels: 0 }
  const saved = new Map<string, PropertyDescriptor | undefined>()

  class FakeUtterance {
    lang = ''
    rate = 1
    pitch = 1
    onend: (() => void) | null = null
    onerror: ((event: { error: string }) => void) | null = null
    constructor(public text: string) {}
  }

  const speechSynthesis = {
    cancel() { harness.cancels += 1 },
    speak(utterance: FakeUtterance) {
      harness.spoken.push({ text: utterance.text, lang: utterance.lang, rate: utterance.rate, pitch: utterance.pitch })
      utterance.onend?.()
    },
  }

  const globals: Record<string, unknown> = {
    localStorage: {
      get length() { return data.size },
      getItem: (key: string) => data.get(key) ?? null,
      setItem: (key: string, value: string) => { data.set(key, value) },
      removeItem: (key: string) => { data.delete(key) },
      key: (index: number) => [...data.keys()][index] ?? null,
    },
    window: {
      addEventListener() {},
      removeEventListener() {},
      speechSynthesis,
      open() {
        if (options.allowPopups === false) return null
        const entry = { url: null as string | null, opener: 'parent' as unknown }
        harness.popups.push(entry)
        return {
          set opener(value: unknown) { entry.opener = value },
          location: { replace(url: string) { entry.url = url } },
        }
      },
    },
    speechSynthesis,
    SpeechSynthesisUtterance: FakeUtterance,
    location: {
      origin: 'https://fixture.invalid',
      href: 'https://fixture.invalid/m',
      assign(url: string) { harness.navigations.push(url) },
      replace(url: string) { harness.navigations.push(url) },
    },
    navigator: {
      language: 'en-US',
      userAgent: 'Fixture',
      clipboard: {
        async writeText(text: string) { harness.clipboardWrites.push(text) },
        async readText() { return harness.clipboardWrites.at(-1) ?? '' },
      },
    },
  }

  for (const [key, value] of Object.entries(globals)) {
    saved.set(key, Object.getOwnPropertyDescriptor(globalThis, key))
    Object.defineProperty(globalThis, key, { configurable: true, writable: true, value })
  }
  let platform: Awaited<ReturnType<typeof createBrowserPlatform>> | undefined
  try {
    platform = await createBrowserPlatform({ urlSchemes: options.urlSchemes })
    await run(platform, harness)
  }
  finally {
    platform?.dispose()
    for (const [key, descriptor] of saved) {
      if (descriptor) Object.defineProperty(globalThis, key, descriptor)
      else Reflect.deleteProperty(globalThis, key)
    }
  }
}

describe('browser portable capability argument contracts (#395)', () => {
  const signal = () => new AbortController().signal

  it('rejects non-string Clipboard.write values with INVALID_ARGUMENT instead of stringifying them', async () => {
    await fixture(async (platform, harness) => {
      for (const bad of [undefined, null, 42, true, { a: 1 }]) {
        await expect(platform.call('Clipboard', 'write', [bad], signal())).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }
      expect(harness.clipboardWrites).toEqual([])
      expect(await platform.call('Clipboard', 'write', ['hello'], signal())).toBe(true)
      expect(await platform.call('Clipboard', 'read', [], signal())).toBe('hello')
    })
  })

  it('rejects blank, schemeless, or non-string Linking URLs with INVALID_ARGUMENT and respects allowed schemes', async () => {
    await fixture(async (platform, harness) => {
      for (const bad of ['', '   ', '/relative', undefined, null, 42, '://bad']) {
        await expect(platform.call('Linking', 'canOpenURL', [bad], signal())).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
        await expect(platform.call('Linking', 'openURL', [bad], signal())).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }
      expect(await platform.call('Linking', 'canOpenURL', ['javascript:alert(1)'], signal())).toBe(false)
      expect(await platform.call('Linking', 'openURL', ['javascript:alert(1)'], signal())).toBe(false)
      expect(await platform.call('Linking', 'canOpenURL', ['myapp://open?x=1'], signal())).toBe(true)
      expect(await platform.call('Linking', 'openURL', ['https://example.test/docs'], signal())).toBe(true)
      expect(harness.navigations).toEqual(['https://example.test/docs'])
    }, { urlSchemes: ['myapp'] })
  })

  it('requires explicit HTTP(S) string URLs on Browser.open and detaches opener on opened popups', async () => {
    await fixture(async (platform, harness) => {
      for (const bad of ['', '   ', '/relative', undefined, null, 42, 'javascript:alert(1)', 'file:///etc/passwd', 'mailto:a@b.test']) {
        await expect(platform.call('Browser', 'open', [bad], signal())).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }
      expect(harness.popups).toEqual([])
      expect(await platform.call('Browser', 'open', ['HTTPS://example.test/help'], signal())).toEqual({ opened: true })
      expect(harness.popups).toEqual([{ url: 'https://example.test/help', opener: null }])
    })
    await fixture(async (platform) => {
      await expect(platform.call('Browser', 'open', ['https://example.test/help'], signal())).rejects.toMatchObject({ code: 'POPUP_BLOCKED' })
    }, { allowPopups: false })
  })

  it('validates Speech.speak text, clamps rate/pitch, and honors interrupt default like native hosts', async () => {
    await fixture(async (platform, harness) => {
      for (const bad of ['', '   ', undefined, null, 42, {}]) {
        await expect(platform.call('Speech', 'speak', [bad, {}], signal())).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
      }
      expect(harness.spoken).toEqual([])

      expect(await platform.call('Speech', 'speak', ['Ready', { rate: 5, pitch: 0.1, language: 'de-DE' }], signal())).toBe(true)
      expect(harness.cancels).toBe(1)
      expect(harness.spoken[0]).toEqual({ text: 'Ready', lang: 'de-DE', rate: 2, pitch: 0.5 })

      expect(await platform.call('Speech', 'speak', ['Next', { interrupt: false, rate: Number.NaN }], signal())).toBe(true)
      expect(harness.cancels).toBe(1)
      expect(harness.spoken[1]).toEqual({ text: 'Next', lang: 'en-US', rate: 1, pitch: 1 })
    })
  })
})
