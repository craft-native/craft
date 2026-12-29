import { expect, test } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

test.skipIf(process.platform !== 'darwin')('custom traffic light insets retain AppKit spacing through repeated layouts', () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftMacApplication.swift'), 'utf8')
  const method = source.match(/^    func placeTrafficLights\(\) \{[\s\S]+?^    \}/m)?.[0]
  expect(method).toBeDefined()
  const dir = mkdtempSync(join(tmpdir(), 'craft-button-spacing-'))
  try {
    const fixture = join(dir, 'check.swift')
    writeFileSync(fixture, `
import AppKit
_ = NSApplication.shared
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
window.titlebarAppearsTransparent = true
window.titleVisibility = .hidden
window.layoutIfNeeded()
let controls = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].map { window.standardWindowButton($0)! }
let offsets = controls.map { $0.frame.minX - controls[0].frame.minX }
var trafficLights: CGPoint?
${method}
for inset in [18, 18, 12] {
    trafficLights = CGPoint(x: inset, y: 18)
    placeTrafficLights()
    let positions = controls.map { $0.frame.minX }
    guard positions == offsets.map({ $0 + CGFloat(inset) }) else {
        print("AppKit offsets", offsets, "inset", inset, "positions", positions)
        exit(1)
    }
}
`)
    const result = Bun.spawnSync(['xcrun', 'swift', fixture], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
    expect({ code: result.exitCode, message: result.stdout.toString() + result.stderr.toString() }).toMatchObject({ code: 0 })
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 65_000)

test.skipIf(process.platform !== 'darwin')('a packaged app places its traffic lights from the JSON it ships with', () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftMacApplication.swift'), 'utf8')
  const parse = source.match(/^ {8}func trafficLightInset\([\s\S]+?^ {8}\}/m)?.[0]
  expect(parse).toBeDefined()
  expect(source).toContain('packaged: packaged["trafficLights"]')
  const dir = mkdtempSync(join(tmpdir(), 'craft-button-inset-'))
  try {
    const fixture = join(dir, 'check.swift')
    writeFileSync(fixture, `
import Foundation
${parse}
let json = try! JSONSerialization.jsonObject(with: Data(#"{"trafficLights":[16,17.5],"short":[16]}"#.utf8)) as! [String: Any]
func pair(_ flag: String, _ value: Any?) -> [Double]? { trafficLightInset(flag: flag, packaged: value) as? [Double] }
precondition(pair("", json["trafficLights"]) == [16, 17.5], "packaged array")
precondition(pair("18, 20", json["trafficLights"]) == [18, 20], "the flag wins")
precondition(pair("[18,20]", nil) == [18, 20], "bracketed flag")
precondition(pair("", nil) == nil && pair("", json["short"]) == nil && pair("nonsense", nil) == nil, "no inset")
`)
    const result = Bun.spawnSync(['xcrun', 'swift', fixture], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
    expect({ code: result.exitCode, message: result.stdout.toString() + result.stderr.toString() }).toMatchObject({ code: 0 })
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 65_000)
