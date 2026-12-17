import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const template = readFileSync(join(import.meta.dir, '../templates/MainActivityNative.kt.template'), 'utf8')

test('Android native renderer animates pulse skeleton placeholders while honouring animator settings', () => {
  expect(template).toContain('applyNativePulse(control, props.opt("pulse"))')
  expect(template).toContain('craftNativeBoolean(raw) && ValueAnimator.areAnimatorsEnabled()')
  expect(template).toContain('android.animation.ObjectAnimator.ofFloat(view, View.ALPHA, 1f, 0.42f)')
  expect(template).toContain('repeatMode = ValueAnimator.REVERSE')
})

test('Android native renderer supports directional gradient shimmer while honouring animator settings and detach (#667)', () => {
  expect(template).toContain('applyNativeShimmer(control, props.opt("pulse"), props.opt("shimmer"))')
  expect(template).toContain('internal class CraftNativeShimmerDrawable(private val target: View) : Drawable()')
  expect(template).toContain('onViewDetachedFromWindow(v: View) = stop()')
  expect(template).toContain('ValueAnimator.areAnimatorsEnabled()')
})
