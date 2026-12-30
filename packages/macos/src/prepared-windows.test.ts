import { expect, test } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const application = readFileSync(join(import.meta.dir, '../templates/CraftMacApplication.swift'), 'utf8')
const runtime = readFileSync(join(import.meta.dir, '../templates/CraftMacRuntime.swift'), 'utf8')

test.skipIf(process.platform !== 'darwin')('a preloaded window opens as made for it, and is kept ready after it closes (#695)', () => {
  const store = application.match(/^struct CraftMacPreparedWindows<Prepared: AnyObject> \{[\s\S]+?^\}/m)?.[0]
  expect(store).toBeDefined()
  const dir = mkdtempSync(join(tmpdir(), 'craft-prepared-windows-'))
  try {
    const fixture = join(dir, 'check.swift')
    const executable = join(dir, 'check')
    writeFileSync(fixture, `import Foundation
${store}
final class Window { let label: String; init(_ label: String) { self.label = label } }
var windows = CraftMacPreparedWindows<Window>()
var log: [String] = []
func show(_ window: Window?) -> String { window?.label ?? "-" }

// Asked for: one window to make, and only one.
log.append(show(windows.want("settings", route: "Settings", options: ["params": ["pane": "general"]])))
log.append(windows.toStart("settings")?.route ?? "-")
windows.store("settings", Window("a"))
log.append(windows.toStart("settings")?.route ?? "-")
// A window never asked for has nothing waiting and nothing to start.
log.append(show(windows.take("about", route: "About", options: [:]).prepared))
log.append(windows.toStart("about")?.route ?? "-")
// Opening with the same route and params takes it; nothing is left waiting.
log.append(show(windows.take("settings", route: "Settings", options: ["params": ["pane": "general"], "width": 715]).prepared))
log.append(show(windows.take("settings", route: "Settings", options: ["params": ["pane": "general"]]).prepared))
// After the window closes, the same one is made again.
log.append(windows.toStart("settings")?.route ?? "-")
windows.store("settings", Window("b"))
// Opening with other params does not take it: it comes back to be discarded.
let other = windows.take("settings", route: "Settings", options: ["params": ["pane": "themes"]])
log.append(show(other.prepared) + "/" + show(other.stale))
// Asking again with other params hands back the window made for the old ones.
windows.store("settings", Window("c"))
log.append(show(windows.want("settings", route: "Settings", options: ["params": ["pane": "themes"]])))
log.append((windows.toStart("settings")?.options["params"] as? [String: String])?["pane"] ?? "-")
windows.store("settings", Window("d"))
log.append(windows.prepared.map(\\.label).joined())
log.append(windows.removeAll().map(\\.label).joined())
log.append("\\(windows.prepared.count)|" + (windows.toStart("settings")?.route ?? "-"))
print(log.joined(separator: ","))
`)
    const build = Bun.spawnSync(['swiftc', '-swift-version', '5', fixture, '-o', executable], { stderr: 'pipe' })
    expect(build.stderr.toString()).not.toContain('error:')
    expect(Bun.spawnSync([executable]).stdout.toString().trim())
      .toBe('-,Settings,-,-,-,a,-,Settings,-/b,c,themes,d,d,0|-')
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 60_000)

test('openWindow shows a window made ahead of time, preloadWindow makes one hidden, and the host says it can', () => {
  const open = application.match(/^ {4}func open\(name: String, route: String, options: \[String: Any\]\) \{[\s\S]+?^ {4}\}/m)?.[0]
  expect(open).toContain('preparedWindows.take(name, route: route, options: options)')
  expect(open).toContain('taken.stale?.discard()')
  expect(open).toMatch(/scenes\[name\] = scene\s+scene\.reveal\(\)\s+return/)
  expect(application).toMatch(/case "preloadWindow":[\s\S]+?preloadWindow\(name: name, route: route, options: options\)/)
  // Every runtime the app knows hears app-wide events and is torn down at quit.
  expect(application).toContain('preparedWindows.store(name, CraftMacScene(name: name, route: wanted.route, options: wanted.options, application: self, hidden: true))')
  // A hidden window is shown only by open, never when its screen first draws.
  expect(application).toContain('if !hidden { reveal() }')
  expect(application).toContain('scenes.values.map(\\.runtime) + preparedWindows.prepared.map(\\.runtime)')
  expect(application).toContain('preparedWindows.removeAll().forEach { $0.discard() }')
  expect(application).toContain('for scene in Array(scenes.values) + preparedWindows.prepared {')
  // A closed window starts its next screen.
  const willClose = application.match(/^ {4}func windowWillClose\(_ notification: Notification\) \{[\s\S]+?^ {4}\}/m)?.[0]
  expect(willClose).toContain('CraftMacApplication.shared.prepareWindow(name)')
  expect(runtime).toMatch(/"window", "preloadWindow"\]/)
})
