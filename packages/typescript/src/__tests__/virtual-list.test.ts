import { describe, expect, it } from 'bun:test'
import { createVirtualList } from '../api/virtual-list.js'

describe('createVirtualList', () => {
  it('computes O(1) uniform ranges with gap and overscan', () => {
    const list = createVirtualList({
      totalCount: 1000,
      estimateRowHeight: 40,
      gap: 10,
      overscan: 2,
    })

    expect(list.getTotalHeight()).toBe(1000 * 40 + 999 * 10)

    const top = list.getVisibleRange(0, 150)
    expect(top.startIndex).toBe(0)
    expect(top.endIndex).toBe(4)
    expect(top.items.map(i => i.top)).toEqual([0, 50, 100, 150, 200])

    const mid = list.getVisibleRange(500, 150)
    expect(mid.startRow).toBe(8)
    expect(mid.endRow).toBe(14)
    expect(mid.items[0]!.top).toBe(400)
  })

  it('switches to O(log n) binary search for variable heights and tracks multi-column row max', () => {
    const list = createVirtualList({
      totalCount: 10,
      estimateRowHeight: 50,
      columns: 2,
      gap: 4,
      overscan: 0,
    })

    // 5 rows * 50 + 4 gaps * 4 = 266
    expect(list.getTotalHeight()).toBe(266)

    // Invalid measurements are rejected
    expect(list.measureItem(-1, 80)).toBe(false)
    expect(list.measureItem(10, 80)).toBe(false)
    expect(list.measureItem(0, 0)).toBe(false)
    expect(list.measureItem(0, Number.NaN)).toBe(false)

    // Row 0 has items 0 (col 0) and 1 (col 1): row height tracks the taller column
    expect(list.measureItem(0, 90)).toBe(true)
    expect(list.measureItem(0, 90)).toBe(false)
    expect(list.measureItem(1, 60)).toBe(false)
    expect(list.getTotalHeight()).toBe(306)

    const range = list.getVisibleRange(95, 60)
    expect(range.startRow).toBe(1)
    expect(range.items[0]).toEqual({ index: 2, row: 1, column: 0, top: 94, height: 50 })
    expect(range.items[1]).toEqual({ index: 3, row: 1, column: 1, top: 94, height: 50 })

    // Shrinking prunes stale partial-row columns and updates height cleanly
    expect(list.measureItem(9, 120)).toBe(true)
    expect(list.getTotalHeight()).toBe(376)
    list.setTotalCount(9)
    expect(list.getTotalHeight()).toBe(306)

    // Changing columns clears measurements back to uniform estimate
    list.setColumns(3)
    expect(list.getTotalHeight()).toBe(3 * 50 + 2 * 4)

    list.measureItem(0, 75)
    list.resetMeasurements()
    expect(list.getTotalHeight()).toBe(3 * 50 + 2 * 4)
  })

  it('handles scrollToIndex alignments and empty lists cleanly', () => {
    const empty = createVirtualList({ totalCount: 0, estimateRowHeight: 40 })
    expect(empty.getVisibleRange(0, 200)).toEqual({
      startIndex: 0,
      endIndex: -1,
      startRow: 0,
      endRow: -1,
      totalHeight: 0,
      items: [],
    })
    expect(empty.scrollToIndex(5, 200)).toBe(0)

    const list = createVirtualList({ totalCount: 20, estimateRowHeight: 50 })
    expect(list.scrollToIndex(10, 200, 0, 'start')).toBe(500)
    expect(list.scrollToIndex(10, 200, 0, 'center')).toBe(425)
    expect(list.scrollToIndex(10, 200, 0, 'end')).toBe(350)
    // auto leaves already-visible items in place and scrolls minimally for offscreen items
    expect(list.scrollToIndex(1, 200, 0, 'auto')).toBe(0)
    expect(list.scrollToIndex(10, 200, 0, 'auto')).toBe(350)
    expect(list.scrollToIndex(2, 200, 500, 'auto')).toBe(100)
  })
})
