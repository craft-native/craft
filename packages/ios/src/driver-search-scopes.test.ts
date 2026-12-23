import { expect, test } from 'bun:test'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'

test.skipIf(process.platform !== 'darwin')('looks for a label in the presented alert or sheet before the screen behind it', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const start = template.indexOf('    func searchScopes<Scope>(')
  const end = template.indexOf('    func presentedScopes(', start)
  const lateStart = template.indexOf('    func passwordPromptDismissalAllowed(')
  const lateEnd = template.indexOf('    func armDeferredPasswordDismissal(', lateStart)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  expect(lateStart).toBeGreaterThan(0)
  expect(lateEnd).toBeGreaterThan(lateStart)
  // Exact selection prefers the modal; dismissal excludes the body altogether.
  expect(template).toContain('for scope in presentedScopes(matching: label)')
  expect(template).toContain('self.presentedScopes().filter { $0.elementType == .alert || $0.elementType == .sheet }')
  expect(template).toContain('scope.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex')
  const dir = createTempDir('craft-driver-scopes-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
${template.slice(start, end)}
${template.slice(lateStart, lateEnd)}
// Me's "Sign out" row stays hittable behind its own "Sign out?" sheet.
precondition(searchScopes(alerts: [String](), sheets: ["sign-out-sheet"], app: "app") == ["sign-out-sheet", "app"])
precondition(searchScopes(alerts: ["alert"], sheets: ["sheet"], app: "app") == ["alert", "sheet", "app"])
precondition(searchScopes(alerts: ["older", "newest"], sheets: [String](), app: "app") == ["newest", "app"])
precondition(searchScopes(alerts: [String](), sheets: [String](), app: "app") == ["app"])
precondition(passwordPromptDismissalAllowed(label: "Not Now", title: "Save Password?", pending: true))
precondition(!passwordPromptDismissalAllowed(label: "Not Now", title: "Save Password?", pending: false))
precondition(!passwordPromptDismissalAllowed(label: "Save", title: "Save Password?", pending: true))
precondition(!passwordPromptDismissalAllowed(label: "Allow", title: "Save Password?", pending: true))
precondition(!passwordPromptDismissalAllowed(label: "Not Now", title: "Delete workout?", pending: true))
print("driver search scopes passed")
`)
    const child = Bun.spawn(['swift', source], { stdout: 'pipe', stderr: 'pipe' })
    const [stdout, stderr, code] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text(), child.exited])
    expect(code, stdout + stderr).toBe(0)
    expect(stdout).toContain('driver search scopes passed')
  }
  finally { removeTempDir(dir) }
}, 60_000)

test.skipIf(process.platform !== 'darwin')('a closing remote browser cannot trigger live dialog queries before the native label returns', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const start = template.indexOf('    func searchScopes<Scope>(')
  const end = template.indexOf('    func exact(', start)
  const dir = createTempDir('craft-dismissed-browser-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
enum Role { case app, webView, staticText, alert, sheet, keyboard }
struct XCUIElementSnapshot {
    var elementType: Role
    var label = ""
    var children: [XCUIElementSnapshot] = []
}
class XCUIElement {
    var exists = true
    var tree: XCUIElementSnapshot?
    func snapshot() throws -> XCUIElementSnapshot {
        guard let tree else { throw NSError(domain: "detached", code: 1) }
        return tree
    }
    var alerts: XCUIElement { fatalError("unexpected live alert query") }
    var sheets: XCUIElement { fatalError("unexpected live sheet query") }
    var allElementsBoundByIndex: [XCUIElement] { [] }
}
let app = XCUIElement()
var liveWebLabel: String?
func remoteBrowserContains(_ label: String) -> Bool {
    guard let liveWebLabel else { fatalError("unexpected web query") }
    return label == liveWebLabel
}
${template.slice(start, end)}
// An attached Safari surface may be absent from the app snapshot entirely.
app.tree = XCUIElementSnapshot(elementType: .app)
liveWebLabel = "Pay in test mode"
let remote = presentedScopes(matching: "Pay in test mode")
precondition(remote.count == 1 && remote[0] === app)
precondition(presentedScopes(matching: "Pay").isEmpty)
// Safari may expose a button to a live query while omitting its label from
// the app snapshot during editing. Never query dialogs for this missing label.
app.tree = XCUIElementSnapshot(elementType: .app, children: [
    XCUIElementSnapshot(elementType: .webView),
    XCUIElementSnapshot(elementType: .keyboard)
])
let editing = presentedScopes(matching: "Pay in test mode")
precondition(editing.count == 1 && editing[0] === app)
liveWebLabel = nil
for blocker in [Role.alert, Role.sheet] {
    app.tree?.children.append(XCUIElementSnapshot(elementType: blocker))
    precondition(presentedScopes(matching: "Pay in test mode").isEmpty)
    app.tree?.children.removeLast()
}
liveWebLabel = ""
app.tree = XCUIElementSnapshot(elementType: .app, children: [XCUIElementSnapshot(elementType: .keyboard)])
precondition(presentedScopes(matching: "Pay in test mode").isEmpty)
for label in ["Your order was updated.", "Tip for your courier · €2.00"] {
    app.tree = nil
    precondition(presentedScopes(matching: label).isEmpty)
    app.tree = XCUIElementSnapshot(elementType: .webView, label: "payment")
    precondition(presentedScopes(matching: label).isEmpty)
    app.tree = XCUIElementSnapshot(elementType: .app, children: [
        XCUIElementSnapshot(elementType: .staticText, label: label)
    ])
    let scopes = presentedScopes(matching: label)
    precondition(scopes.count == 1 && scopes[0] === app)
}
`)
    const child = Bun.spawn(['swift', source], { stdout: 'pipe', stderr: 'pipe' })
    const [stderr, code] = await Promise.all([new Response(child.stderr).text(), child.exited])
    expect(code, stderr).toBe(0)
  }
  finally { removeTempDir(dir) }
}, 60_000)

test.skipIf(process.platform !== 'darwin')('exact label lookup skips unlaid-out or replaced matches before asking XCTest for a hit point', async () => {
  const template = readFileSync(join(import.meta.dir, '../templates/testing/DriverTests.swift.template'), 'utf8')
  const start = template.indexOf('    func exactCandidate(')
  const end = template.indexOf('    func poll(', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  expect(template).toContain('if exactCandidate(candidate, label: label) { return candidate }')
  const dir = createTempDir('craft-exact-frame-')
  try {
    const source = join(dir, 'main.swift')
    writeFileSync(source, `import Foundation
import CoreGraphics
struct Snapshot {
    var frame: CGRect
    var label: String
}
class XCUIElement {
    var current: Snapshot?
    var hittable = false
    var queries = 0
    func snapshot() throws -> Snapshot {
        guard let current else { throw NSError(domain: "detached", code: 1) }
        return current
    }
    var isHittable: Bool { queries += 1; return hittable }
}
${template.slice(start, end)}
let label = "Restaurant"
let candidate = XCUIElement()
precondition(!exactCandidate(candidate, label: label))
for frame in [CGRect.zero, .null, .infinite, CGRect(x: CGFloat.nan, y: 12, width: 10, height: 10),
              CGRect(x: 0, y: 0, width: 20, height: 0)] {
    candidate.current = Snapshot(frame: frame, label: label)
    precondition(!exactCandidate(candidate, label: label))
}
let visible = CGRect(x: 16, y: 80, width: 200, height: 36)
candidate.current = Snapshot(frame: visible, label: "Replaced")
precondition(!exactCandidate(candidate, label: label))
precondition(candidate.queries == 0)
candidate.current = Snapshot(frame: visible, label: label)
precondition(!exactCandidate(candidate, label: label))
candidate.hittable = true
precondition(exactCandidate(candidate, label: label))
precondition(candidate.queries == 2)
`)
    const child = Bun.spawn(['swift', source], { stdout: 'pipe', stderr: 'pipe' })
    const [stderr, code] = await Promise.all([new Response(child.stderr).text(), child.exited])
    expect(code, stderr).toBe(0)
  }
  finally { removeTempDir(dir) }
}, 60_000)
