import { describe, expect, it } from 'bun:test'
import {
  AnimationMonitor,
  FrameScheduler,
  LRUCache,
  MemoryOptimizer,
  ReduceMotion,
} from '../performance/runtime'

describe('performance/runtime fixes', () => {
  it('FrameScheduler drains by priority and auto-stops when idle', async () => {
    const scheduler = new FrameScheduler({ frameDeadlineMs: 50 })
    const order: string[] = []

    scheduler.schedule(() => order.push('low'), 'low')
    scheduler.schedule(() => order.push('normal'), 'normal')
    scheduler.schedule(() => order.push('high'), 'high')

    expect(scheduler.pendingCount()).toBe(3)
    expect(scheduler.isRunning()).toBe(true)

    await new Promise(resolve => setTimeout(resolve, 40))

    expect(order).toEqual(['high', 'normal', 'low'])
    expect(scheduler.pendingCount()).toBe(0)
    // Critical battery-saver invariant: no idle 60fps spin after queue empties!
    expect(scheduler.isRunning()).toBe(false)
  })

  it('MemoryOptimizer starts polling lazily and cleans up on unsubscribe/destroy', () => {
    const opt = new MemoryOptimizer({ pollIntervalMs: 5000 })
    expect((opt as any).pressureTimer).toBeNull()

    const off = opt.onMemoryPressure(() => {})
    expect((opt as any).pressureTimer).not.toBeNull()

    off()
    expect((opt as any).pressureTimer).toBeNull()

    // Safe outside browser (no ReferenceError on window.gc)
    expect(() => opt.requestGC()).not.toThrow()
    opt.destroy()
  })

  it('AnimationMonitor computes FPS, dropped frames, and jank using fixed ring buffer', () => {
    const monitor = new AnimationMonitor()
    monitor.recordFrame(16.67)
    monitor.recordFrame(16.67)
    monitor.recordFrame(60)

    const metrics = monitor.getMetrics()
    expect(metrics.droppedFrames).toBe(1)
    expect(metrics.fps).toBeGreaterThan(20)
    expect(metrics.jank).toBeGreaterThan(10)

    monitor.reset()
    expect(monitor.getMetrics()).toEqual({ fps: 60, frameTime: 16.67, droppedFrames: 0, jank: 0 })
  })

  it('LRUCache evicts least-recently-used entries and ReduceMotion is SSR-safe', () => {
    const cache = new LRUCache<string, number>(2)
    cache.set('a', 1)
    cache.set('b', 2)
    expect(cache.get('a')).toBe(1)
    cache.set('c', 3)
    expect(cache.has('b')).toBe(false)
    expect(cache.get('a')).toBe(1)
    expect(cache.get('c')).toBe(3)

    expect(typeof ReduceMotion.isEnabled()).toBe('boolean')
    expect(ReduceMotion.getDuration(300, 0)).toBeGreaterThanOrEqual(0)
  })
})
