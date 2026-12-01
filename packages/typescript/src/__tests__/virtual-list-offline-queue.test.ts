import { describe, expect, it } from 'bun:test'
import { createOfflineQueue, type OfflineQueueStorage } from '../api/offline-queue'
import { createVirtualList } from '../api/virtual-list'

describe('createVirtualList (120fps list & adaptive grid engine)', () => {
  it('handles 100,000 rows in O(1) fixed-height mode with overscan and scrollToIndex', () => {
    const start = performance.now()
    const list = createVirtualList({
      totalCount: 100_000,
      estimateRowHeight: 48,
      overscan: 3,
    })

    const range = list.getVisibleRange(48_000, 480)
    const elapsed = performance.now() - start

    expect(elapsed).toBeLessThan(20)
    expect(range.totalHeight).toBe(4_800_000)
    expect(range.startIndex).toBe(997)
    expect(range.endIndex).toBe(1012)
    expect(range.items.length).toBe(16)
    expect(range.items[0]).toEqual({ index: 997, row: 997, column: 0, top: 997 * 48, height: 48 })

    expect(list.scrollToIndex(500, 480, 0, 'start')).toBe(500 * 48)
    expect(list.scrollToIndex(500, 480, 0, 'center')).toBe(500 * 48 - 216)
  })

  it('supports variable measured heights and adaptive tablet/desktop multi-column grids', () => {
    const grid = createVirtualList({
      totalCount: 25,
      estimateRowHeight: 100,
      columns: 3,
      gap: 10,
      overscan: 0,
    })

    expect(grid.getTotalHeight()).toBe(9 * 100 + 8 * 10)
    expect(grid.measureItem(0, 150)).toBe(true)
    expect(grid.getTotalHeight()).toBe(150 + 8 * 100 + 8 * 10)

    const slice = grid.getVisibleRange(0, 260)
    expect(slice.startRow).toBe(0)
    expect(slice.items.slice(0, 3).map(i => [i.index, i.column, i.top, i.height])).toEqual([
      [0, 0, 0, 150],
      [1, 1, 0, 150],
      [2, 2, 0, 150],
    ])
    expect(slice.items[3].top).toBe(160)

    // Switch to phone 1-column layout
    grid.setColumns(1)
    expect(grid.getTotalHeight()).toBe(25 * 100 + 24 * 10)
  })
})

describe('createOfflineQueue (offline-first persistent outbox)', () => {
  function memoryStorage(): OfflineQueueStorage {
    const map = new Map<string, string>()
    return {
      getItem: k => map.get(k) ?? null,
      setItem: (k, v) => { map.set(k, v) },
      removeItem: (k) => { map.delete(k) },
    }
  }

  it('persists actions across restart, deduplicates by idempotencyKey, and flushes FIFO', async () => {
    const storage = memoryStorage()
    const sent: Array<{ type: string, payload: any }> = []

    const q1 = createOfflineQueue<{ id: string, title: string }>({
      name: 'notes',
      storage,
      autoFlush: false,
      executor: async () => {
        throw new Error('offline')
      },
    })

    await q1.enqueue('save', { id: '1', title: 'Draft 1' }, { idempotencyKey: 'note-1' })
    await q1.enqueue('save', { id: '1', title: 'Draft 2' }, { idempotencyKey: 'note-1' })
    await q1.enqueue('delete', { id: '2', title: 'Old' })
    expect(q1.getPending()).toHaveLength(2)
    q1.destroy()

    // Simulate app restart with the same persistent storage
    const q2 = createOfflineQueue<{ id: string, title: string }>({
      name: 'notes',
      storage,
      autoFlush: false,
      executor: async (action) => {
        sent.push({ type: action.type, payload: action.payload })
      },
    })

    const restored = await q2.hydrate()
    expect(restored).toHaveLength(2)
    expect(restored[0].payload.title).toBe('Draft 2')

    const res = await q2.flush()
    expect(res).toEqual({ succeeded: 2, failed: 0, remaining: 0 })
    expect(sent).toEqual([
      { type: 'save', payload: { id: '1', title: 'Draft 2' } },
      { type: 'delete', payload: { id: '2', title: 'Old' } },
    ])
    q2.destroy()
  })

  it('routes permanently failing items to onDeadLetter after maxRetries', async () => {
    const storage = memoryStorage()
    const deadLetters: string[] = []

    const queue = createOfflineQueue<string>({
      name: 'dlq-test',
      storage,
      autoFlush: false,
      maxRetries: 2,
      baseDelayMs: 0,
      executor: async () => {
        throw new Error('500 internal')
      },
      onDeadLetter: (action) => {
        deadLetters.push(action.payload)
      },
    })

    await queue.enqueue('sync', 'bad-item')
    await queue.flush()
    expect(queue.getPending()).toHaveLength(1)

    await queue.flush()
    expect(queue.getPending()).toHaveLength(0)
    expect(deadLetters).toEqual(['bad-item'])
    queue.destroy()
  })
})
