import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

const template = readFileSync(join(import.meta.dir, '../templates/CraftNativeScreen.swift'), 'utf8')

test('page sheets support the content-sized fit detent with dynamic invalidation and surface colour sync', () => {
  expect(template).toContain('static let fitDetentIdentifier = UISheetPresentationController.Detent.Identifier("craft.fit")')
  expect(template).toContain('let order: [String: Int] = ["fit": 0, "medium": 1, "large": 2]')
  expect(template).toContain('case "fit":')
  expect(template).toContain('.custom(identifier: Self.fitDetentIdentifier)')
  expect(template).toContain('func fitContentHeight(forWidth width: CGFloat, maxHeight: CGFloat) -> CGFloat')
  expect(template).toContain('func updateSheetDetentIfNeeded()')
  expect(template).toContain('sheet.animateChanges { sheet.invalidateDetents() }')
  expect(template).toContain('if let sheet = ancestor.next as? CraftNativeSheetController { sheet.scheduleFitDetentUpdate() }')
  expect(template).toContain('func syncSheetSurfaceColor()')
})

test('rounded rectangles use iOS continuous squircle corners while circles and pills stay circular', () => {
  expect(template).toContain('let curve: CALayerCornerCurve = (radius > 0 && (limit <= 0 || radius < limit - 0.5)) ? .continuous : .circular')
  expect(template).toContain('let curve: CALayerCornerCurve = (clamped > 0 && (limit <= 0 || clamped < limit - 0.5)) ? .continuous : .circular')
  expect(template).toContain('if layer.cornerCurve != curve { layer.cornerCurve = curve }')
  expect(template).toContain('layer.cornerCurve == .continuous && cornerRadius > 0')
  expect(template).toContain('UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath')
})

test('solid switch emits light impact haptic feedback on tap and midpoint drag crossing', () => {
  expect(template).toContain('private let toggleHaptic = UIImpactFeedbackGenerator(style: .light)')
  expect(template).toContain('toggleHaptic.prepare()')
  expect(template).toContain('toggleHaptic.impactOccurred()')
})

test('touch-down press highlight applies immediately and fades smoothly on release', () => {
  const from = template.indexOf('private func setPressFeedback(_ on: Bool, on view: UIView) {')
  expect(from).toBeGreaterThan(0)
  const block = template.slice(from, template.indexOf('\n    /// A pressable drawn only by its content:', from))
  expect(block).toContain('CATransaction.setAnimationDuration(0.15)')
  const disableAt = block.indexOf('CATransaction.setDisableActions(true)')
  const opacityAt = block.indexOf('highlight.opacity = 1')
  const commitAt = block.lastIndexOf('CATransaction.commit()')
  expect(disableAt).toBeGreaterThan(0)
  expect(opacityAt).toBeGreaterThan(disableAt)
  expect(opacityAt).toBeLessThan(commitAt)
})

test('pulse prop drives a Reduce Motion aware native skeleton animation', () => {
  expect(template).toContain('applyPulseAnimation(props["pulse"], to: result)')
  expect(template).toContain('let key = "craft.pulse"')
  expect(template).toContain('CABasicAnimation(keyPath: "opacity")')
  expect(template).toContain('!UIAccessibility.isReduceMotionEnabled')
})

test('splash dismissal honours Reduce Motion and smoothly lifts away', () => {
  const appTemplate = readFileSync(join(import.meta.dir, '../templates/CraftApp.swift'), 'utf8')
  expect(appTemplate).toContain('withAnimation(Self.motion(.easeOut(duration: 0.28))) { splashVisible = false }')
  // Reduce Motion fades; otherwise the splash lifts away, and a folded launch's
  // mark grows as it goes.
  expect(appTemplate).toContain('.transition(UIAccessibility.isReduceMotionEnabled ? .opacity\n                    : lockup != nil ? .opacity.combined(with: .scale(scale: 1.6))\n                    : .opacity.combined(with: .scale(scale: 1.03)))')
})
