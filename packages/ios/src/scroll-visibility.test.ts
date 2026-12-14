import { expect, test } from 'bun:test'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'

test.skipIf(process.platform !== 'darwin')('keeps Safari page gestures and controls outside its browser bars', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const contentStart = template.indexOf('    func isFiniteRect(')
  const contentEnd = template.indexOf('    func scrollViewport(', contentStart)
  const visibleStart = template.indexOf('    func visibleScrollFrame(')
  const visibleEnd = template.indexOf('    func scrollTargetVisible(', visibleStart)
  const dragStart = template.indexOf('    func scrollDragEndpoints(')
  const dragEnd = template.indexOf('    @discardableResult\n    func scrollPage(', dragStart)
  expect(contentStart).toBeGreaterThan(0)
  expect(contentEnd).toBeGreaterThan(contentStart)
  expect(dragStart).toBeGreaterThan(0)
  expect(dragEnd).toBeGreaterThan(dragStart)
  const dir = createTempDir('craft-browser-scroll-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
import CoreGraphics
${template.slice(contentStart, contentEnd)}
${template.slice(visibleStart, visibleEnd)}
${template.slice(dragStart, dragEnd)}
// Recorded from an actual SFSafariViewController on a 375x667 phone.
let web = CGRect(x: 0, y: 40, width: 375, height: 627)
let topBar = CGRect(x: 0, y: 40, width: 375, height: 70)
let bottomBar = CGRect(x: 7, y: 591, width: 361, height: 48)
let content = browserContentFrame(web, topBar: topBar, bottomBar: bottomBar)
precondition(content == CGRect(x: 0, y: 110, width: 375, height: 481))
// XCTest can call a field hittable when Safari's chrome still covers it.
precondition(!visibleScrollFrame(CGRect(x: 24, y: 80, width: 327, height: 44), in: content))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 580, width: 327, height: 44), in: content))
precondition(visibleScrollFrame(CGRect(x: 24, y: 200, width: 327, height: 44), in: content))
// The old app-relative drag started at y=100, inside the top bar.
let upper = content.minY + content.height * 0.15
let lower = content.minY + content.height * 0.55
precondition(upper > topBar.maxY && lower < bottomBar.minY)
precondition(browserContentFrame(web, topBar: nil, bottomBar: nil) == web)
// A side toolbar does not obscure this vertical gesture's center line.
precondition(browserContentFrame(web, topBar: CGRect(x: 0, y: 40, width: 30, height: 70), bottomBar: nil) == web)
// #630: the native Account screen extended below its UITabBar.
let app = CGRect(x: 0, y: 0, width: 402, height: 874)
let nativeBar = CGRect(x: 0, y: 791, width: 402, height: 83)
let nativeContent = browserContentFrame(app, topBar: nil, bottomBar: nativeBar)
precondition(nativeContent.maxY == 791)
precondition(!visibleScrollFrame(CGRect(x: 24, y: 831.3, width: 354, height: 44), in: nativeContent))
// Even a hittable center above the bar must not accept a clipped lower edge.
precondition(!visibleScrollFrame(CGRect(x: 24, y: 761, width: 354, height: 44), in: nativeContent))
precondition(visibleScrollFrame(CGRect(x: 24, y: 700, width: 354, height: 44), in: nativeContent))
precondition(browserContentFrame(app, topBar: CGRect(x: 0, y: 59, width: 402, height: 44), bottomBar: nativeBar).minY == 103)
precondition(browserContentFrame(app, topBar: nil, bottomBar: .zero) == app)
precondition(browserContentFrame(app, topBar: nil, bottomBar: CGRect(x: 0, y: 900, width: 402, height: 83)) == app)
// #649: atomic snapshot viewport falls back to native chrome when Safari detaches or slides off-screen.
precondition(resolvedScrollViewport(appFrame: web, webView: web, topBrowserBar: topBar, bottomBrowserBar: bottomBar, navigationBar: nil, tabBar: nil) == content)
precondition(resolvedScrollViewport(appFrame: app, webView: app, topBrowserBar: CGRect(x: 0, y: 900, width: 402, height: 70), bottomBrowserBar: nil, navigationBar: CGRect(x: 0, y: 59, width: 402, height: 44), tabBar: nativeBar) == CGRect(x: 0, y: 103, width: 402, height: 688))
precondition(resolvedScrollViewport(appFrame: app, webView: nil, topBrowserBar: nil, bottomBrowserBar: nil, navigationBar: nil, tabBar: nativeBar) == nativeContent)
precondition(resolvedScrollViewport(appFrame: app, webView: CGRect(x: 0, y: 900, width: 402, height: 600), topBrowserBar: topBar, bottomBrowserBar: nil, navigationBar: nil, tabBar: nativeBar) == nativeContent)
// #650: reject null, infinite, NaN, and overflowing scroll frames after app reactivation.
precondition(browserContentFrame(.null, topBar: nil, bottomBar: nil) == .zero)
precondition(browserContentFrame(.infinite, topBar: nil, bottomBar: nil) == .zero)
precondition(scrollDragEndpoints(towardTop: false, in: .null) == nil)
precondition(scrollDragEndpoints(towardTop: false, in: .infinite) == nil)
precondition(scrollDragEndpoints(towardTop: false, in: CGRect(x: CGFloat.greatestFiniteMagnitude, y: 0, width: CGFloat.greatestFiniteMagnitude, height: 800)) == nil)
precondition(scrollDragEndpoints(towardTop: false, in: CGRect(x: 0, y: CGFloat.nan, width: 400, height: 800)) == nil)
// Non-finite keyboard frame must not corrupt a valid viewport drag.
let safeDrag = scrollDragEndpoints(towardTop: false, in: nativeContent, keyboard: .infinite)
precondition(safeDrag != nil && safeDrag!.from.dx.isFinite && safeDrag!.from.dy.isFinite && safeDrag!.to.dy.isFinite && safeDrag!.from.dy > safeDrag!.to.dy)
let upDrag = scrollDragEndpoints(towardTop: true, in: nativeContent, keyboard: nil)
precondition(upDrag != nil && upDrag!.from.dy < upDrag!.to.dy)
// Non-finite target or viewport never counts as visible.
precondition(!visibleScrollFrame(.infinite, in: nativeContent))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 200, width: 354, height: 44), in: .infinite))
// #653: distant targets get a longer bounded stroke, and stalled drags switch columns.
let distantAbove = CGRect(x: 24, y: -3687, width: 354, height: 44)
let nearbyBelow = CGRect(x: 24, y: 831.3, width: 354, height: 44)
precondition(needsLongScrollStroke(target: distantAbove, in: nativeContent))
precondition(!needsLongScrollStroke(target: nearbyBelow, in: nativeContent))
let shortUp = scrollDragEndpoints(towardTop: true, in: nativeContent, xFraction: 0.5, longStroke: false)!
let longUp = scrollDragEndpoints(towardTop: true, in: nativeContent, xFraction: 0.12, longStroke: true)!
precondition((longUp.to.dy - longUp.from.dy) > (shortUp.to.dy - shortUp.from.dy) * 1.5)
precondition(abs(longUp.from.dx - (nativeContent.minX + nativeContent.width * 0.12)) < 0.01)
precondition(longUp.from.dy >= nativeContent.minY && longUp.to.dy <= nativeContent.maxY)
// Long stroke still stops above a visible keyboard.
let keyboard = CGRect(x: 0, y: 520, width: 402, height: 354)
let longAboveKeyboard = scrollDragEndpoints(towardTop: true, in: nativeContent, keyboard: keyboard, xFraction: 0.5, longStroke: true)!
precondition(longAboveKeyboard.to.dy <= keyboard.minY - 24)
// Stalled / absorbed drag (< 15% of drag span) advances column; real movement keeps it.
let dragSpan = longUp.to.dy - longUp.from.dy
precondition(shouldAdvanceScrollColumn(previous: distantAbove, current: distantAbove, towardTop: true, dragSpan: dragSpan))
precondition(shouldAdvanceScrollColumn(previous: distantAbove, current: CGRect(x: 24, y: -3670, width: 354, height: 44), towardTop: true, dragSpan: dragSpan))
precondition(!shouldAdvanceScrollColumn(previous: distantAbove, current: CGRect(x: 24, y: -3100, width: 354, height: 44), towardTop: true, dragSpan: dragSpan))
print("browser scroll viewport passed")
`)
    const child = Bun.spawn(['swift', source], { stdout: 'pipe', stderr: 'pipe' })
    const [stdout, stderr, code] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text(), child.exited])
    expect(code, stdout + stderr).toBe(0)
    expect(stdout).toContain('browser scroll viewport passed')
  }
  finally { removeTempDir(dir) }
}, 60_000)

test.skipIf(process.platform !== 'darwin')('runs the generated Swift visibility rule against clipped native controls', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const start = template.indexOf('    func visibleScrollFrame(')
  const end = template.indexOf('    func scrollTargetVisible(', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  const dir = createTempDir('craft-scroll-visibility-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
import CoreGraphics
${template.slice(start, end)}
let viewport = CGRect(x: 0, y: 74, width: 375, height: 510)
// Captured from a real recorder: XCTest called this clipped control hittable.
precondition(!visibleScrollFrame(CGRect(x: 24, y: 549.5, width: 327, height: 52), in: viewport))
precondition(visibleScrollFrame(CGRect(x: 24, y: 400, width: 327, height: 52), in: viewport))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 60, width: 327, height: 52), in: viewport))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 600, width: 327, height: 52), in: viewport))
precondition(visibleScrollFrame(CGRect(x: 24, y: 0, width: 327, height: 700), in: viewport))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 400, width: 327, height: 700), in: viewport))
precondition(!visibleScrollFrame(.zero, in: viewport))
precondition(!visibleScrollFrame(CGRect(x: 24, y: 400, width: 327, height: 52), in: .zero))
// The final pickup slot was on screen, with its bottom flush against a fractional viewport.
let slots = CGRect(x: 16, y: 204.3, width: 370, height: 593.7)
precondition(visibleScrollFrame(CGRect(x: 16, y: 751.7, width: 370, height: 46.3), in: slots))
precondition(visibleScrollFrame(CGRect(x: 16, y: 751.6666666666667, width: 370, height: 46.333333333333336), in: slots))
precondition(!visibleScrollFrame(CGRect(x: 16, y: 751.8, width: 370, height: 46.3), in: slots))
print("native scroll visibility passed")
`)
    const child = Bun.spawn(['swift', source], { stdout: 'pipe', stderr: 'pipe' })
    const [stdout, stderr, code] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text(), child.exited])
    expect(code, stdout + stderr).toBe(0)
    expect(stdout).toContain('native scroll visibility passed')
  }
  finally { removeTempDir(dir) }
}, 60_000)
