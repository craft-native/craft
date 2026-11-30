import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const template = readFileSync(join(import.meta.dir, '../templates/MainActivityNative.kt.template'), 'utf8')

test('Android page sheets accept the content-sized fit detent and measure intrinsic body height', () => {
  expect(template).toContain('filter { it == "fit" || it == "medium" || it == "large" }')
  expect(template).toContain('val supportsFit = "fit" in detents')
  expect(template).toContain('val fitHeight = if (fit && viewportWidth > 0 && viewportHeight > 0)')
  expect(template).toContain('MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)')
  expect(template).toContain('(body.measuredHeight + topMarginPx + keyboard).coerceIn(dp(44), max(dp(44), maxPanelHeight))')
  expect(template).toContain('if (sheetDetents != null && "fit" in sheetDetents) requestLayout()')
})
