import { expect, test } from 'bun:test'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'

test.skipIf(process.platform !== 'darwin')('keeps Safari page gestures and controls outside its browser bars', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const contentStart = template.indexOf('    func browserContentFrame(')
  const contentEnd = template.indexOf('    func scrollViewport(', contentStart)
  const visibleStart = template.indexOf('    func visibleScrollFrame(')
  const visibleEnd = template.indexOf('    func scrollTargetVisible(', visibleStart)
  expect(contentStart).toBeGreaterThan(0)
  expect(contentEnd).toBeGreaterThan(contentStart)
  const dragStart = template.indexOf('    func scrollDrag(')
  const dragEnd = template.indexOf('    /// Whether', dragStart)
  expect(template).toContain('let viewport = unobscuredContent(content, keyboard: keyboard)')
  const dir = createTempDir('craft-browser-scroll-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
import CoreGraphics
enum Role { case keyboard, scrollView, other }
struct XCUIElementSnapshot {
    let elementType: Role
    let frame: CGRect
    var identifier = ""
    var children: [XCUIElementSnapshot] = []
}
${template.slice(contentStart, contentEnd)}
// iOS 27.2 exposes the typing tutorial in the keyboard container, above the keys.
let screen = CGRect(x: 0, y: 0, width: 393, height: 852)
let keys = XCUIElementSnapshot(elementType: .keyboard, frame: CGRect(x: 0, y: 568, width: 393, height: 226))
let dock = XCUIElementSnapshot(elementType: .other, frame: CGRect(x: 0, y: 483, width: 393, height: 369), children: [keys])
let system = XCUIElementSnapshot(elementType: .other, frame: screen, children: [dock])
let obstruction = keyboardFrame(in: system, window: screen)
precondition(obstruction == dock.frame)
let visible = unobscuredContent(screen, keyboard: obstruction)
precondition(visible.maxY == 483)
// ZIP completion can hand focus to an email field while XCTest resolves Pay.
let initial = unobscuredContent(screen, keyboard: keys.frame)
let pay = CGRect(x: 32, y: 514, width: 150, height: 47)
precondition(visibleScrollFrame(pay, in: initial))
precondition(!confirmedScrollTarget(pay, measuredIn: initial, current: visible))
precondition(!confirmedScrollTarget(pay, measuredIn: initial, current: nil))
precondition(confirmedScrollTarget(pay, measuredIn: initial, current: initial))
precondition(!confirmedScrollTarget(pay, measuredIn: visible, current: visible))
precondition(!visibleScrollFrame(CGRect(x: 32, y: 514, width: 150, height: 47), in: visible))
precondition(visibleScrollFrame(CGRect(x: 32, y: 340, width: 150, height: 47), in: visible))
precondition(keyboardFrame(in: XCUIElementSnapshot(elementType: .other, frame: screen), window: screen) == nil)
precondition(unobscuredContent(screen, keyboard: nil) == screen)
precondition(unobscuredContent(screen, keyboard: CGRect(x: 70, y: 330, width: 240, height: 220)) == screen)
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
// No XCTest gesture can start from a missing window or off-screen web view.
precondition(scrollDrag(in: .null, window: app, keyboard: nil) == nil)
precondition(scrollDrag(in: .infinite, window: .infinite, keyboard: nil) == nil)
precondition(scrollDrag(in: app, window: .zero, keyboard: nil) == nil)
precondition(scrollDrag(in: app.offsetBy(dx: app.width + 1, dy: 0), window: app, keyboard: nil) == nil)
precondition(scrollDrag(in: app, window: app, keyboard: CGRect(x: 0, y: 45, width: 402, height: 400)) == nil)
let offsetWindow = app.offsetBy(dx: 60, dy: 30)
let drag = scrollDrag(in: nativeContent.offsetBy(dx: 60, dy: 30), window: offsetWindow, keyboard: nil)!
precondition(drag.upper.dx == 0.5 && drag.lower.dx == 0.5)
precondition(0 < drag.upper.dy && drag.upper.dy < drag.lower.dy && drag.lower.dy < 1)
let distant = CGRect(x: 16, y: -3400, width: 180, height: 44)
let long = scrollDrag(in: nativeContent, window: app, keyboard: nil, target: distant)!
let short = scrollDrag(in: nativeContent, window: app, keyboard: nil)!
precondition(abs(long.upper.dy - short.upper.dy) < 0.001)
precondition(long.lower.dy - long.upper.dy > short.lower.dy - short.upper.dy)
precondition(long.lower.dy * app.height < nativeBar.minY)
// The restaurant ends above a fixed basket button. The window has no tab bar.
let restaurant = CGRect(x: 0, y: 0, width: 402, height: 730)
let guest = CGRect(x: 32, y: 1977.7, width: 338, height: 58)
let row = XCUIElementSnapshot(elementType: .other, frame: guest, identifier: "guest")
let menu = XCUIElementSnapshot(elementType: .scrollView, frame: restaurant, children: [row])
let other = XCUIElementSnapshot(elementType: .other, frame: guest, identifier: "other")
let sibling = XCUIElementSnapshot(elementType: .scrollView, frame: CGRect(x: 0, y: 100, width: 402, height: 80), children: [other])
let page = XCUIElementSnapshot(elementType: .other, frame: app, children: [sibling, menu])
let pageContent = CGRect(x: 0, y: 103, width: 402, height: 771)
let region = scrollGestureFrame(in: page, viewport: pageContent, target: guest, identifier: "guest")
precondition(region == pageContent.intersection(restaurant))
precondition(scrollGestureFrame(in: page, viewport: pageContent, target: .null, identifier: "") == pageContent)
precondition(scrollGestureFrame(in: page, viewport: pageContent, target: distant, identifier: "missing") == pageContent)
let covered = XCUIElementSnapshot(elementType: .scrollView, frame: guest.insetBy(dx: -8, dy: -8), children: [row])
let nested = XCUIElementSnapshot(elementType: .scrollView, frame: restaurant, children: [covered])
precondition(scrollGestureFrame(in: nested, viewport: pageContent, target: guest, identifier: "guest") == region)
for column: CGFloat in [0.5, 0.12, 0.88] {
    let gesture = scrollDrag(in: region, window: app, keyboard: nil, column: column, target: guest)!
    precondition(gesture.lower.dy * app.height < restaurant.maxY)
    precondition(gesture.upper.dy * app.height > pageContent.minY)
}
let keyboard = CGRect(x: 0, y: 510, width: 402, height: 364)
let aboveKeyboard = scrollDrag(in: nativeContent, window: app, keyboard: keyboard, target: distant)!
precondition(aboveKeyboard.lower.dy * app.height <= keyboard.minY - 24)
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
