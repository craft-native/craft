/**
 * Craft 120fps Virtual List & Adaptive Grid Engine
 *
 * Zero-dependency, framework-agnostic virtualization engine for rendering
 * 100,000+ rows or adaptive phone/tablet/desktop grid cards at 120fps:
 * - O(1) slice calculation when all rows have uniform height
 * - O(log n) binary-search slice calculation when rows have dynamic measured heights
 * - Adaptive `columns` support (e.g. 1 col on phone, 2–3 on tablet, 4+ on desktop)
 * - `scrollToIndex(index, align)` for exact programmatic scrolling
 *
 * @module craft-native/api/virtual-list
 */

/**
 * Alignment mode for {@link VirtualList.scrollToIndex}.
 */
export type ScrollAlignment = 'start' | 'center' | 'end' | 'auto'

/**
 * Configuration for {@link createVirtualList}.
 */
export interface VirtualListOptions {
  /** Total number of logical items */
  totalCount: number
  /** Estimated (or fixed) height of a single row in pixels */
  estimateRowHeight: number
  /** Number of extra rows to render above and below the viewport (default 4) */
  overscan?: number
  /** Number of columns per row for adaptive grids (default 1) */
  columns?: number
  /** Vertical gap between rows in pixels (default 0) */
  gap?: number
}

/**
 * A single positioned item inside the visible virtual slice.
 */
export interface VirtualItem {
  /** Logical item index (`0 .. totalCount - 1`) */
  index: number
  /** Row index (`Math.floor(index / columns)`) */
  row: number
  /** Column index (`index % columns`) */
  column: number
  /** Top offset in pixels from start of scroll container */
  top: number
  /** Measured or estimated row height in pixels */
  height: number
}

/**
 * Result returned by {@link VirtualList.getVisibleRange}.
 */
export interface VirtualRange {
  startIndex: number
  endIndex: number
  startRow: number
  endRow: number
  totalHeight: number
  items: VirtualItem[]
}

/**
 * Stateful virtual list / grid controller.
 */
export interface VirtualList {
  /** Compute the visible items for `(scrollTop, viewportHeight)`. */
  getVisibleRange(scrollTop: number, viewportHeight: number): VirtualRange
  /** Record a measured height for an individual item/row. */
  measureItem(index: number, height: number): boolean
  /** Clear all custom measured heights and return to O(1) uniform mode. */
  resetMeasurements(): void
  /** Update total item count. */
  setTotalCount(totalCount: number): void
  /** Update grid column count (e.g. when viewport changes phone -> tablet -> desktop). */
  setColumns(columns: number): void
  /** Return total scrollable height in pixels. */
  getTotalHeight(): number
  /** Compute target `scrollTop` to bring `index` into view. */
  scrollToIndex(index: number, viewportHeight: number, currentScrollTop?: number, align?: ScrollAlignment): number
}

/**
 * Create a high-performance virtual list / adaptive grid calculator.
 */
export function createVirtualList(options: VirtualListOptions): VirtualList {
  let totalCount = Math.max(0, Math.trunc(options.totalCount))
  const estimateRowHeight = Math.max(1, options.estimateRowHeight)
  const overscan = Math.max(0, Math.trunc(options.overscan ?? 4))
  let columns = Math.max(1, Math.trunc(options.columns ?? 1))
  const gap = Math.max(0, options.gap ?? 0)

  // Map from row index -> effective max measured height across columns in that row
  const measuredRows = new Map<number, number>()
  // Map from row index -> (column -> measured item height) for multi-column max tracking
  const measuredItemsByRow = new Map<number, Map<number, number>>()
  // Cached prefix sums of row start offsets (`rowOffsets[r]` = top of row `r`, length = rowCount + 1)
  let rowOffsets: Float64Array | null = null
  let offsetsDirty = true

  function rowCount(): number {
    return totalCount === 0 ? 0 : Math.ceil(totalCount / columns)
  }

  function rowHeight(row: number): number {
    return measuredRows.get(row) ?? estimateRowHeight
  }

  function ensureOffsets(): Float64Array {
    const rows = rowCount()
    if (!offsetsDirty && rowOffsets && rowOffsets.length === rows + 1) {
      return rowOffsets
    }
    const next = new Float64Array(rows + 1)
    let cursor = 0
    for (let r = 0; r < rows; r++) {
      next[r] = cursor
      cursor += rowHeight(r) + (r < rows - 1 ? gap : 0)
    }
    next[rows] = cursor
    rowOffsets = next
    offsetsDirty = false
    return next
  }

  function findRowAtOffset(offsets: Float64Array, rows: number, offset: number): number {
    if (rows === 0 || offset <= 0) return 0
    let low = 0
    let high = rows - 1
    while (low <= high) {
      const mid = (low + high) >>> 1
      if (offsets[mid] <= offset) {
        low = mid + 1
      }
      else {
        high = mid - 1
      }
    }
    return Math.max(0, Math.min(rows - 1, high))
  }

  function getTotalHeight(): number {
    const rows = rowCount()
    if (rows === 0) return 0
    if (measuredRows.size === 0) {
      return rows * estimateRowHeight + (rows - 1) * gap
    }
    return ensureOffsets()[rows]
  }

  function getRowTop(row: number): number {
    if (measuredRows.size === 0) {
      return row * (estimateRowHeight + gap)
    }
    return ensureOffsets()[row] ?? 0
  }

  function getVisibleRange(scrollTop: number, viewportHeight: number): VirtualRange {
    const rows = rowCount()
    if (rows === 0) {
      return { startIndex: 0, endIndex: -1, startRow: 0, endRow: -1, totalHeight: 0, items: [] }
    }

    const clampedScroll = Math.max(0, scrollTop)
    const clampedViewport = Math.max(0, viewportHeight)
    const stride = estimateRowHeight + gap

    let startRow: number
    let endRow: number
    let totalHeight: number
    let offsets: Float64Array | null = null

    if (measuredRows.size === 0) {
      // O(1) fast path for fixed/estimated row heights
      totalHeight = rows * estimateRowHeight + (rows - 1) * gap
      startRow = Math.max(0, Math.floor(clampedScroll / stride) - overscan)
      const visibleEnd = Math.ceil((clampedScroll + clampedViewport) / stride) - 1
      endRow = Math.min(rows - 1, Math.max(startRow, visibleEnd + overscan))
    }
    else {
      // O(log n) binary search for variable measured heights
      offsets = ensureOffsets()
      totalHeight = offsets[rows]
      const firstVisible = findRowAtOffset(offsets, rows, clampedScroll)
      const lastVisible = findRowAtOffset(offsets, rows, clampedScroll + clampedViewport)
      startRow = Math.max(0, firstVisible - overscan)
      endRow = Math.min(rows - 1, lastVisible + overscan)
    }

    const startIndex = startRow * columns
    const endIndex = Math.min(totalCount - 1, (endRow + 1) * columns - 1)
    const items: VirtualItem[] = []

    for (let r = startRow; r <= endRow; r++) {
      const top = offsets ? offsets[r] : r * stride
      const height = rowHeight(r)
      const rowFirst = r * columns
      const rowLast = Math.min(totalCount - 1, rowFirst + columns - 1)
      for (let idx = rowFirst; idx <= rowLast; idx++) {
        items.push({
          index: idx,
          row: r,
          column: idx - rowFirst,
          top,
          height,
        })
      }
    }

    return { startIndex, endIndex, startRow, endRow, totalHeight, items }
  }

  return {
    getVisibleRange,
    measureItem(index: number, height: number): boolean {
      if (!Number.isFinite(height) || height <= 0 || index < 0 || index >= totalCount) {
        return false
      }
      const row = Math.floor(index / columns)
      const col = index % columns
      let rowItems = measuredItemsByRow.get(row)
      if (!rowItems) {
        rowItems = new Map()
        measuredItemsByRow.set(row, rowItems)
      }
      if (rowItems.get(col) === height) return false
      rowItems.set(col, height)

      let maxRowHeight = 0
      for (const h of rowItems.values()) {
        if (h > maxRowHeight) maxRowHeight = h
      }
      const prevRowHeight = measuredRows.get(row)
      if (prevRowHeight === maxRowHeight) return false
      measuredRows.set(row, maxRowHeight)
      offsetsDirty = true
      return true
    },
    resetMeasurements(): void {
      measuredRows.clear()
      measuredItemsByRow.clear()
      rowOffsets = null
      offsetsDirty = true
    },
    setTotalCount(nextCount: number): void {
      const normalized = Math.max(0, Math.trunc(nextCount))
      if (normalized === totalCount) return
      totalCount = normalized
      const nextRows = rowCount()
      for (const row of measuredRows.keys()) {
        if (row >= nextRows) {
          measuredRows.delete(row)
          measuredItemsByRow.delete(row)
        }
      }
      // Prune stale columns on the partial last row when shrinking
      if (nextRows > 0) {
        const lastRow = nextRows - 1
        const lastRowItems = measuredItemsByRow.get(lastRow)
        if (lastRowItems) {
          const validCols = totalCount - lastRow * columns
          let changed = false
          for (const col of lastRowItems.keys()) {
            if (col >= validCols) {
              lastRowItems.delete(col)
              changed = true
            }
          }
          if (changed) {
            if (lastRowItems.size === 0) {
              measuredItemsByRow.delete(lastRow)
              measuredRows.delete(lastRow)
            }
            else {
              let maxH = 0
              for (const h of lastRowItems.values()) {
                if (h > maxH) maxH = h
              }
              measuredRows.set(lastRow, maxH)
            }
          }
        }
      }
      offsetsDirty = true
    },
    setColumns(nextColumns: number): void {
      const normalized = Math.max(1, Math.trunc(nextColumns))
      if (normalized === columns) return
      columns = normalized
      measuredRows.clear()
      measuredItemsByRow.clear()
      offsetsDirty = true
    },
    getTotalHeight,
    scrollToIndex(
      index: number,
      viewportHeight: number,
      currentScrollTop: number = 0,
      align: ScrollAlignment = 'auto',
    ): number {
      const rows = rowCount()
      if (rows === 0) return 0
      const clampedIndex = Math.max(0, Math.min(totalCount - 1, Math.trunc(index)))
      const row = Math.floor(clampedIndex / columns)
      const top = getRowTop(row)
      const height = rowHeight(row)
      const bottom = top + height
      const maxScroll = Math.max(0, getTotalHeight() - Math.max(0, viewportHeight))

      let target = currentScrollTop
      if (align === 'start') {
        target = top
      }
      else if (align === 'center') {
        target = top - (viewportHeight - height) / 2
      }
      else if (align === 'end') {
        target = bottom - viewportHeight
      }
      else {
        // 'auto': scroll minimally only if outside viewport
        if (top < currentScrollTop) target = top
        else if (bottom > currentScrollTop + viewportHeight) target = bottom - viewportHeight
      }

      return Math.max(0, Math.min(maxScroll, Math.round(target)))
    },
  }
}

export default createVirtualList
