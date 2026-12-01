import { afterEach, describe, expect, it } from 'bun:test'
import { audio } from '../api/audio'
import { createFrameScheduler, rafThrottle, timers } from '../api/timers'
import { classifySizeClass, detectFormFactor, viewport } from '../api/viewport'

const g = globalThis as Record<string, any>
const origWindow = g.window
const origNavigator = g.navigator

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
  if (origNavigator === undefined)
    delete g.navigator
  else
    g.navigator = origNavigator
})

describe('viewport adaptive layout API', () => {
  it('classifies size classes and form factors across phone, tablet, and desktop', () => {
    delete g.window
    expect(classifySizeClass(390)).toBe('compact')
    expect(classifySizeClass(768)).toBe('regular')
    expect(classifySizeClass(1440)).toBe('expanded')

    expect(detectFormFactor(390, 844, true)).toBe('phone')
    expect(detectFormFactor(820, 1180, true)).toBe('tablet')
    expect(detectFormFactor(1440, 900, false)).toBe('desktop')

    // Native iOS/Android host detection overrides pointer heuristics
    g.window = { craft: { getPlatform: () => 'ios' } }
    expect(detectFormFactor(393, 852, false)).toBe('phone')
    expect(detectFormFactor(834, 1194, false)).toBe('tablet')

    g.window = { craft: { getPlatform: () => 'macos' } }
    expect(detectFormFactor(500, 600, true)).toBe('desktop')
  })

  it('reads metrics, detects virtual keyboard height, and selects adaptive values', () => {
    g.window = {
      innerWidth: 390,
      innerHeight: 844,
      devicePixelRatio: 3,
      visualViewport: { height: 520, offsetTop: 0 },
      craft: {
        getPlatform: () => 'ios',
        windowControls: { side: 'none', width: 0, height: 0 },
      },
    }

    const metrics = viewport.getMetrics()
    expect(metrics.formFactor).toBe('phone')
    expect(metrics.sizeClass).toBe('compact')
    expect(metrics.orientation).toBe('portrait')
    expect(metrics.keyboardHeight).toBe(324)
    expect(metrics.isKeyboardVisible).toBe(true)

    expect(viewport.select({ phone: 'tabs', tablet: 'split', desktop: 'sidebar' }, metrics)).toBe('tabs')
    expect(viewport.matchSizeClass({ compact: 1, regular: 2, expanded: 3 }, metrics)).toBe(1)
  })
})

describe('timers and frame scheduler API', () => {
  it('delegates timers.sleep to window.craft.timers.sleep when present and respects AbortSignal', async () => {
    let calledMs = -1
    g.window = {
      craft: {
        timers: {
          sleep: async (ms: number) => {
            calledMs = ms
          },
        },
      },
    }
    await timers.sleep(250)
    expect(calledMs).toBe(250)

    delete g.window
    const controller = new AbortController()
    const pending = timers.sleep(5000, { signal: controller.signal })
    controller.abort()
    await expect(pending).rejects.toThrow(/aborted/i)
  })

  it('coalesces duplicate keyed tasks in createFrameScheduler and cancels cleanly in rafThrottle', () => {
    const scheduler = createFrameScheduler()
    const log: number[] = []

    scheduler.schedule('scroll', () => log.push(1))
    scheduler.schedule('scroll', () => log.push(2))
    scheduler.schedule('header', () => log.push(10))
    expect(scheduler.pendingCount()).toBe(2)

    scheduler.flush()
    expect(log).toEqual([2, 10])
    expect(scheduler.pendingCount()).toBe(0)

    const seen: number[] = []
    const throttled = rafThrottle((n: number) => seen.push(n))
    throttled(1)
    throttled(2)
    throttled.cancel()
    expect(seen).toEqual([])
  })
})

describe('audio API', () => {
  it('delegates playback and recording to window.craft.audio', async () => {
    let playing = false
    let recording = false
    let lastSound = ''

    g.window = {
      craft: {
        audio: {
          play: async () => {
            playing = true
            return true
          },
          playSystemSound: async (name: string) => {
            lastSound = name
            return true
          },
          stop: async () => {
            playing = false
          },
          isPlaying: async () => playing,
          startRecording: async () => {
            recording = true
            return true
          },
          stopRecording: async () => {
            recording = false
          },
          isRecording: async () => recording,
        },
      },
    }

    expect(await audio.play('/sounds/chime.wav', { volume: 0.8 })).toBe(true)
    expect(await audio.isPlaying()).toBe(true)
    await audio.stop()
    expect(await audio.isPlaying()).toBe(false)

    expect(await audio.playSystemSound('Glass')).toBe(true)
    expect(lastSound).toBe('Glass')

    expect(await audio.startRecording('/tmp/voice.m4a', { sampleRate: 44100 })).toBe(true)
    expect(await audio.isRecording()).toBe(true)
    await audio.stopRecording()
    expect(await audio.isRecording()).toBe(false)
  })
})
