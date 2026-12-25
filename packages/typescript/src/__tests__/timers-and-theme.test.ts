import { afterEach, describe, expect, it } from 'bun:test'
import { getTheme, isDark, onThemeChange } from '../api/theme.js'
import { createFrameScheduler, rafThrottle, sleep } from '../api/timers.js'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined) delete g.window
  else g.window = origWindow
})

describe('timers API', () => {
  it('validates delayMs and supports AbortSignal cancellation', async () => {
    await expect(sleep(-1)).rejects.toThrow(RangeError)
    await expect(sleep(Number.NaN)).rejects.toThrow(RangeError)

    const preAborted = new AbortController()
    preAborted.abort()
    await expect(sleep(50, { signal: preAborted.signal })).rejects.toMatchObject({ name: 'AbortError' })

    const controller = new AbortController()
    const pending = sleep(5000, { signal: controller.signal })
    controller.abort()
    await expect(pending).rejects.toMatchObject({ name: 'AbortError' })

    await expect(sleep(1)).resolves.toBeUndefined()
  })

  it('delegates sleep to window.craft.timers when available', async () => {
    const calls: number[] = []
    g.window = {
      craft: {
        timers: {
          sleep: async (ms: number) => {
            calls.push(ms)
          },
        },
      },
    }

    await sleep(25.9)
    expect(calls).toEqual([25])
  })

  it('coalesces keyed tasks in createFrameScheduler and cancels cleanly', () => {
    const scheduler = createFrameScheduler()
    const ran: string[] = []

    scheduler.schedule('resize', () => ran.push('old'))
    scheduler.schedule('resize', () => ran.push('latest'))
    scheduler.schedule('scroll', () => ran.push('scroll'))
    expect(scheduler.pendingCount()).toBe(2)

    expect(scheduler.cancel('scroll')).toBe(true)
    expect(scheduler.cancel('missing')).toBe(false)
    expect(scheduler.pendingCount()).toBe(1)

    scheduler.flush()
    expect(ran).toEqual(['latest'])
    expect(scheduler.pendingCount()).toBe(0)

    scheduler.schedule('dropped', () => ran.push('never'))
    scheduler.clear()
    scheduler.flush()
    expect(ran).toEqual(['latest'])
  })

  it('rafThrottle coalesces bursts to the latest args and honors cancel()', async () => {
    const seen: number[] = []
    const throttled = rafThrottle((n: number) => seen.push(n))
    throttled(1)
    throttled(2)
    throttled(3)
    await sleep(30)
    expect(seen).toEqual([3])

    throttled(4)
    throttled.cancel()
    await sleep(30)
    expect(seen).toEqual([3])
  })
})

describe('theme API', () => {
  it('reads craft.theme, craft.appearance, and matchMedia fallbacks cleanly', async () => {
    g.window = {
      craft: {
        theme: {
          get: async () => ({ appearance: 'dark' }),
        },
      },
    }
    expect(await getTheme()).toEqual({ appearance: 'dark', dark: true })
    expect(await isDark()).toBe(true)

    g.window = {
      craft: {
        appearance: {
          get: async () => 'light',
        },
      },
    }
    expect(await getTheme()).toEqual({ appearance: 'light', dark: false })

    let listener: ((event: MediaQueryListEvent) => void) | null = null
    let removed = false
    g.window = {
      matchMedia: () => ({
        matches: true,
        addEventListener: (_type: string, fn: (event: MediaQueryListEvent) => void) => { listener = fn },
        removeEventListener: () => { removed = true },
      }),
    }
    expect(await getTheme()).toEqual({ appearance: 'dark', dark: true })

    const updates: Array<{ appearance: string; dark: boolean }> = []
    const off = onThemeChange(info => updates.push(info))
    listener!({ matches: false } as MediaQueryListEvent)
    off()
    expect(removed).toBe(true)
    expect(updates).toEqual([{ appearance: 'light', dark: false }])
  })
})
