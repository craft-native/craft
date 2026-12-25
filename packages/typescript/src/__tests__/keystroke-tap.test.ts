import { afterEach, describe, expect, it } from 'bun:test'
import { keystrokeTap, type NativeKeystrokeEvent } from '../api/keystroke-tap.js'

const originalWindow = globalThis.window

afterEach(() => {
  if (originalWindow === undefined) {
    delete (globalThis as Record<string, unknown>).window
  }
  else {
    globalThis.window = originalWindow
  }
})

describe('keystrokeTap API', () => {
  it('returns safe unavailable responses outside a Craft host', async () => {
    delete (globalThis as Record<string, unknown>).window

    const started = await keystrokeTap.start()
    expect(started.ok).toBe(false)
    expect(started.active).toBe(false)
    expect(typeof started.reason).toBe('string')
    expect((started.reason ?? '').length).toBeGreaterThan(0)

    await expect(keystrokeTap.stop()).resolves.toBeUndefined()

    const st = await keystrokeTap.status()
    expect(st).toEqual({
      active: false,
      available: false,
      sandboxed: false,
      accessibilityGranted: false,
      inputMonitoringGranted: false,
      secureInput: false,
    })

    const off = keystrokeTap.onKeystroke(() => {})
    expect(typeof off).toBe('function')
    off()
  })

  it('delegates start, stop, status, and onKeystroke to window.craft.keystrokeTap', async () => {
    let active = false
    const listeners = new Set<(event: NativeKeystrokeEvent) => void>()

    ;(globalThis as Record<string, unknown>).window = {
      craft: {
        keystrokeTap: {
          start: async () => {
            active = true
            return { ok: true, active: true }
          },
          stop: async () => {
            active = false
          },
          status: async () => ({
            active,
            available: true,
            sandboxed: false,
            accessibilityGranted: true,
            inputMonitoringGranted: true,
            secureInput: false,
          }),
          onKeystroke: (cb: (event: NativeKeystrokeEvent) => void) => {
            listeners.add(cb)
            return () => {
              listeners.delete(cb)
            }
          },
        },
      },
    }

    const received: NativeKeystrokeEvent[] = []
    const off = keystrokeTap.onKeystroke(event => received.push(event))

    expect(await keystrokeTap.start()).toEqual({ ok: true, active: true })
    expect(await keystrokeTap.status()).toMatchObject({
      active: true,
      available: true,
      sandboxed: false,
      accessibilityGranted: true,
      inputMonitoringGranted: true,
      secureInput: false,
    })

    for (const listener of listeners) {
      listener({
        key: ';',
        keyCode: 0x29,
        modifiers: { cmd: false, ctrl: false, alt: false, shift: false },
        synthetic: false,
        secureInput: false,
        timestamp: 1730000000000,
      })
      listener({
        key: '',
        synthetic: false,
        secureInput: true,
        timestamp: 1730000000050,
      })
    }

    expect(received).toHaveLength(2)
    expect(received[0]).toMatchObject({ key: ';', keyCode: 0x29, synthetic: false, secureInput: false })
    expect(received[1]).toEqual({ key: '', synthetic: false, secureInput: true, timestamp: 1730000000050 })

    off()
    for (const listener of listeners) {
      listener({ key: 'x', synthetic: true, secureInput: false })
    }
    expect(received).toHaveLength(2)

    await keystrokeTap.stop()
    expect((await keystrokeTap.status()).active).toBe(false)
  })

  it('falls back to listening on window craft:keystroke DOM events when native onKeystroke is absent', () => {
    const domListeners = new Map<string, Set<(event: Event) => void>>()
    ;(globalThis as Record<string, unknown>).window = {
      addEventListener: (name: string, fn: (event: Event) => void) => {
        const set = domListeners.get(name) ?? new Set()
        set.add(fn)
        domListeners.set(name, set)
      },
      removeEventListener: (name: string, fn: (event: Event) => void) => {
        domListeners.get(name)?.delete(fn)
      },
    }

    const received: NativeKeystrokeEvent[] = []
    const off = keystrokeTap.onKeystroke(event => received.push(event))

    const detail: NativeKeystrokeEvent = {
      key: 'Backspace',
      keyCode: 0x33,
      modifiers: { cmd: false, ctrl: false, alt: false, shift: false },
      synthetic: false,
      secureInput: false,
      timestamp: 1730000000100,
    }
    for (const fn of domListeners.get('craft:keystroke') ?? []) {
      fn({ detail } as unknown as Event)
    }

    expect(received).toEqual([detail])
    off()
    for (const fn of domListeners.get('craft:keystroke') ?? []) {
      fn({ detail: { key: 'a' } } as unknown as Event)
    }
    expect(received).toHaveLength(1)
  })
})
