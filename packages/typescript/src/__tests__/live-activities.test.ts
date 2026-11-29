import { describe, expect, it } from 'bun:test'
import { liveActivities } from '../api/mobile'

describe('browser-safe Live Activity handles', () => {
  it('keeps updates and endings scoped to the activity that created each handle', async () => {
    const root = globalThis as any
    const hadWindow = Object.hasOwn(root, 'window')
    const previousWindow = root.window
    const updates: Array<[string, Record<string, unknown>]> = []
    const endings: Array<[string, Record<string, unknown> | undefined]> = []

    root.window = {
      ...(previousWindow ?? {}),
      craft: {
        liveActivity: {
          start: async (options: { activityId: string }) => ({ id: `native-${options.activityId}` }),
          update: async (id: string, state: Record<string, unknown>) => {
            updates.push([id, state])
          },
          end: async (id: string, finalState?: Record<string, unknown>) => {
            endings.push([id, finalState])
          },
        },
      },
    }

    try {
      const hike = await liveActivities.start({ activityId: 'hike', title: 'Morning hike' })
      const run = await liveActivities.start({ activityId: 'run', title: 'Evening run' })

      expect(hike.id).toBe('native-hike')
      expect(run.id).toBe('native-run')

      await hike.update({ distanceMeters: 1200 })
      await run.update({ distanceMeters: 5000 })
      await hike.end({ status: 'Saved' })
      await run.end()

      expect(updates).toEqual([
        ['native-hike', { distanceMeters: 1200 }],
        ['native-run', { distanceMeters: 5000 }],
      ])
      expect(endings).toEqual([
        ['native-hike', { status: 'Saved' }],
        ['native-run', undefined],
      ])
    }
    finally {
      if (hadWindow) root.window = previousWindow
      else delete root.window
    }
  })

  it('retains the deprecated singleton calls for one-release migration', async () => {
    const root = globalThis as any
    const hadWindow = Object.hasOwn(root, 'window')
    const previousWindow = root.window
    const calls: unknown[][] = []

    root.window = {
      ...(previousWindow ?? {}),
      craft: {
        liveActivity: {
          start: async () => ({ id: 'unused' }),
          update: async (...args: unknown[]) => { calls.push(['update', ...args]) },
          end: async (...args: unknown[]) => { calls.push(['end', ...args]) },
        },
      },
    }

    try {
      await liveActivities.update({ progress: 0.5 })
      await liveActivities.end()
      expect(calls).toEqual([
        ['update', { progress: 0.5 }],
        ['end'],
      ])
    }
    finally {
      if (hadWindow) root.window = previousWindow
      else delete root.window
    }
  })
})


describe('Live Activity availability', () => {
  it('checks real authorization and lists existing activities without fabricating handles', async () => {
    const root = globalThis as any
    const previous = root.window
    root.window = { craft: { liveActivity: { isAvailable: async () => true, list: async () => [{ id: 'native', activityId: 'workout', title: 'Run' }] } } }
    try {
      expect(await liveActivities.isAvailable()).toBe(true)
      expect(await liveActivities.list()).toEqual([{ id: 'native', activityId: 'workout', title: 'Run' }])
      root.window = {}
      expect(await liveActivities.isAvailable()).toBe(false)
      expect(await liveActivities.list()).toEqual([])
      await expect(liveActivities.start({ activityId: 'none', title: 'No host' })).rejects.toThrow('unavailable')
    }
    finally { if (previous === undefined) delete root.window; else root.window = previous }
  })
})

describe('staged Live Activities', () => {
  it('sends the stages, the trailing text and the actions as given, and reads the push token of its own activity', async () => {
    const root = globalThis as any
    const previous = root.window
    const started: Record<string, unknown>[] = []
    const updates: Array<[string, Record<string, unknown>]> = []
    const asked: Array<string | undefined> = []
    root.window = {
      craft: {
        liveActivity: {
          start: async (options: Record<string, unknown>) => { started.push(options); return { id: `native-${options.activityId}` } },
          update: async (id: string, state: Record<string, unknown>) => { updates.push([id, state]) },
          end: async () => {},
          pushToken: async (id?: string) => { asked.push(id); return id === 'native-order-42' ? 'a1b2c3' : '' },
        },
      },
    }
    try {
      const order = await liveActivities.start({
        activityId: 'order-42',
        title: 'Lupes Burritos',
        status: 'Preparing your order',
        detail: 'Arrives 12:09-12:36 PM',
        symbol: 'bag.fill',
        tint: '#b45309',
        deepLink: 'myapp://orders/42',
        steps: 5,
        step: 2,
        stepProgress: 0.4,
        trailingText: '49-76 min',
        actions: [
          { label: 'Add items', deepLink: 'myapp://orders/42/items' },
          { label: 'Edit address', deepLink: 'myapp://orders/42/address' },
        ],
        remoteUpdates: true,
      })
      expect(started[0]).toMatchObject({ steps: 5, step: 2, stepProgress: 0.4, trailingText: '49-76 min', remoteUpdates: true })
      expect((started[0]!.actions as unknown[]).length).toBe(2)

      await order.update({ status: 'Heading your way', step: 4, stepProgress: null, actions: null })
      expect(updates).toEqual([['native-order-42', { status: 'Heading your way', step: 4, stepProgress: null, actions: null }]])

      expect(await order.pushToken()).toBe('a1b2c3')
      expect(await liveActivities.pushToken('native-other')).toBeNull()
      expect(asked).toEqual(['native-order-42', 'native-other'])
    }
    finally { if (previous === undefined) delete root.window; else root.window = previous }
  })

  it('passes an accent and a rating through, and ends at once unless asked to linger', async () => {
    const root = globalThis as any
    const previous = root.window
    const updates: Array<[string, Record<string, unknown>]> = []
    const ends: unknown[][] = []
    root.window = {
      craft: {
        liveActivity: {
          start: async (options: Record<string, unknown>) => ({ id: `native-${options.activityId}` }),
          update: async (id: string, state: Record<string, unknown>) => { updates.push([id, state]) },
          end: async (...args: unknown[]) => { ends.push(args) },
        },
      },
    }
    try {
      const order = await liveActivities.start({ activityId: 'order-42', title: 'Lupes Burritos', steps: 5, step: 3 })

      await order.update({ status: 'Almost here!', detail: 'Arriving now', detailAccent: 'On-time', detailAccentTone: 'positive', step: 5, stepProgress: 0.5 })
      expect(updates[0]).toEqual(['native-order-42', { status: 'Almost here!', detail: 'Arriving now', detailAccent: 'On-time', detailAccentTone: 'positive', step: 5, stepProgress: 0.5 }])

      // The last word stays readable for half an hour, with stars in place of the bar.
      const delivered = { status: 'Order delivered at 12:27 PM', detail: 'Tap to rate Lupes Burritos', detailAccent: null, rating: { max: 5 }, actions: null }
      await order.end(delivered, { dismissAfterSeconds: 1800 })
      // Beside the state for the web view's bridge, and inside it for a native screen's, which forwards two arguments.
      expect(ends[0]).toEqual(['native-order-42', { ...delivered, dismissAfterSeconds: 1800 }, { dismissAfterSeconds: 1800 }])

      // No option, or one that asks for nothing, is the call older hosts know.
      await order.end({ status: 'Saved' })
      await liveActivities.end('native-order-42', { status: 'Saved' }, { dismissAfterSeconds: 0 })
      await liveActivities.end('native-order-42', undefined, { dismissAfterSeconds: Number.NaN })
      expect(ends.slice(1)).toEqual([
        ['native-order-42', { status: 'Saved' }],
        ['native-order-42', { status: 'Saved' }],
        ['native-order-42', undefined],
      ])
    }
    finally { if (previous === undefined) delete root.window; else root.window = previous }
  })

  it('answers no push token on a host that has no way to give one', async () => {
    const root = globalThis as any
    const previous = root.window
    root.window = { craft: { liveActivity: { start: async () => ({ id: 'native' }) } } }
    try {
      const activity = await liveActivities.start({ activityId: 'a', title: 'A' })
      expect(await activity.pushToken()).toBeNull()
      root.window = {}
      expect(await liveActivities.pushToken('native')).toBeNull()
    }
    finally { if (previous === undefined) delete root.window; else root.window = previous }
  })
})
