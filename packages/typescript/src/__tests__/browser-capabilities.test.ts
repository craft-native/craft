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

  it('aligns Dialog alert/confirm/actionSheet return values, okLabel, destructive styling, and unsupported kinds (#397)', async () => {
    // DOM-free host rejects cleanly with UNSUPPORTED instead of throwing ReferenceError.
    await fixture(async (platform) => {
      await expect(platform.call('Dialog', 'alert', [{ title: 'Notice' }], signal())).rejects.toMatchObject({ code: 'UNSUPPORTED' })
      await expect(platform.call('Dialog', 'prompt', [{ title: 'Ask' }], signal())).rejects.toMatchObject({ code: 'UNSUPPORTED' })
    })

    // Minimal DOM stub for <dialog> / <button>.
    interface FakeEl {
      tag: string
      id: string
      type: string
      textContent: string
      style: { cssText: string }
      attrs: Record<string, string>
      children: FakeEl[]
      listeners: Record<string, ((event: { preventDefault: () => void }) => void)[]>
      closed: boolean
      removed: boolean
      shownModal: boolean
      onclick: (() => void) | null
      setAttribute: (k: string, v: string) => void
      append: (...nodes: FakeEl[]) => void
      addEventListener: (name: string, fn: (event: { preventDefault: () => void }) => void) => void
      close: () => void
      remove: () => void
      showModal: () => void
    }
    const makeEl = (tag: string): FakeEl => {
      const el: FakeEl = {
        tag,
        id: '',
        type: '',
        textContent: '',
        style: { cssText: '' },
        attrs: {},
        children: [],
        listeners: {},
        closed: false,
        removed: false,
        shownModal: false,
        onclick: null,
        setAttribute(k, v) { el.attrs[k] = v },
        append(...nodes) { el.children.push(...nodes) },
        addEventListener(name, fn) { (el.listeners[name] ??= []).push(fn) },
        close() { el.closed = true },
        remove() { el.removed = true },
        showModal() { el.shownModal = true },
      }
      return el
    }
    const body = makeEl('body')
    let focusedPrevious = 0
    const savedDoc = Object.getOwnPropertyDescriptor(globalThis, 'document')
    Object.defineProperty(globalThis, 'document', {
      configurable: true,
      writable: true,
      value: {
        hidden: false,
        addEventListener() {},
        removeEventListener() {},
        activeElement: { focus() { focusedPrevious += 1 } },
        body,
        createElement: makeEl,
      },
    })
    try {
      await fixture(async (platform) => {
        // 1. alert honors okLabel and resolves null (matching iOS/Android).
        const alertPromise = platform.call('Dialog', 'alert', [{ title: 'Done', message: 'Saved', okLabel: 'Got it' }], signal())
        const alertDialog = body.children.at(-1)!
        const alertControls = alertDialog.children.at(-1)!
        expect(alertControls.children).toHaveLength(1)
        expect(alertControls.children[0]!.textContent).toBe('Got it')
        alertControls.children[0]!.onclick!()
        expect(await alertPromise).toBeNull()
        expect(alertDialog.closed && alertDialog.removed).toBe(true)

        // 2. confirm supports destructive styling and Escape -> false.
        const confirmPromise = platform.call('Dialog', 'confirm', [{ title: 'Delete?', confirmLabel: 'Remove', destructive: true }], signal())
        const confirmDialog = body.children.at(-1)!
        const confirmControls = confirmDialog.children.at(-1)!
        expect(confirmControls.children[0]!.textContent).toBe('Remove')
        expect(confirmControls.children[0]!.style.cssText).toContain('#e11d48')
        confirmDialog.listeners.cancel?.[0]?.({ preventDefault() {} })
        expect(await confirmPromise).toBe(false)

        // 3. actionSheet falls back id to title and cancel resolves null.
        const pickPromise = platform.call('Dialog', 'actionSheet', [{ title: 'Choose', actions: [{ title: 'Export CSV' }, { title: 'Dismiss', style: 'cancel' }] }], signal())
        const pickDialog = body.children.at(-1)!
        const pickControls = pickDialog.children.at(-1)!
        expect(pickControls.children[0]!.textContent).toBe('Export CSV')
        expect(pickControls.children[1]!.textContent).toBe('Dismiss')
        pickControls.children[0]!.onclick!()
        expect(await pickPromise).toBe('Export CSV')

        const cancelSheetPromise = platform.call('Dialog', 'actionSheet', [{ title: 'Choose', actions: [{ id: 'a', title: 'A' }] }], signal())
        const cancelSheet = body.children.at(-1)!
        cancelSheet.children.at(-1)!.children[1]!.onclick!()
        expect(await cancelSheetPromise).toBeNull()

        expect(focusedPrevious).toBe(4)
      })
    }
    finally {
      if (savedDoc) Object.defineProperty(globalThis, 'document', savedDoc)
      else Reflect.deleteProperty(globalThis, 'document')
    }
  })

  it('validates browser snapshot names, preserves string JSON types, and sorts snapshot keys (#396)', async () => {
    await fixture(async (platform) => {
      const snapshots = platform.craft.snapshots as {
        get: (name: string) => unknown
        set: (name: string, value: unknown) => Promise<boolean>
        keys: () => string[]
      }
      for (const bad of ['', '.lead', 'has space', 'has/slash', 'a'.repeat(129)]) {
        await expect(snapshots.set(bad, { ok: true })).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })
        expect(snapshots.get(bad)).toBeNull()
      }
      await expect(snapshots.set('valid', undefined)).rejects.toMatchObject({ code: 'INVALID_ARGUMENT' })

      expect(await snapshots.set('zeta', '42')).toBe(true)
      expect(await snapshots.set('alpha:slot', 'true')).toBe(true)
      expect(snapshots.get('zeta')).toBe('42')
      expect(snapshots.get('alpha:slot')).toBe('true')
      expect(snapshots.keys()).toEqual(['alpha:slot', 'zeta'])
    })
  })
})
