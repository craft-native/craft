import { expect, test } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

test.skipIf(process.platform !== 'darwin')('prepares the first screen in the appearance the app was left in', () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftMacApplication.swift'), 'utf8')
  const key = source.match(/^    private let appearanceKey = .+$/m)?.[0]
  const members = ['preferredAppearance', 'launchColorScheme'].map(name => source.match(new RegExp(`^    private var ${name}: String \\{[\\s\\S]+?^    \\}`, 'm'))?.[0])
  expect([key, ...members].every(Boolean)).toBe(true)
  expect(source).toContain('preparedColorScheme = launchColorScheme')
  const dir = mkdtempSync(join(tmpdir(), 'craft-launch-appearance-'))
  try {
    const fixture = join(dir, 'check.swift')
    const executable = join(dir, 'check')
    writeFileSync(fixture, `import Foundation\nstruct App {\n${[key, ...members].join('\n')}\n    var result: String { launchColorScheme }\n}\nprint(App().result)\n`)
    const build = Bun.spawnSync(['swiftc', '-swift-version', '5', fixture, '-o', executable], { stderr: 'pipe' })
    expect(build.stderr.toString()).not.toContain('error:')
    // Launch arguments are the first place UserDefaults looks, so nothing is written to this Mac.
    const launch = (system: string, app: string) => Bun.spawnSync([executable, '-AppleInterfaceStyle', system, '-CraftAppAppearance', app]).stdout.toString().trim()
    expect(launch('Dark', 'light')).toBe('light')
    expect(launch('Light', 'dark')).toBe('dark')
    expect(launch('Dark', 'system')).toBe('dark')
    expect(launch('Light', 'system')).toBe('light')
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 60_000)

test.skipIf(process.platform !== 'darwin')('tells a screen of an appearance only when it differs from the one it has', () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftMacRuntime.swift'), 'utf8')
  const method = source.match(/^    func announce\(colorScheme: String\) \{[\s\S]+?^    \}/m)?.[0]
  expect(method).toBeDefined()
  const dir = mkdtempSync(join(tmpdir(), 'craft-announce-appearance-'))
  try {
    const fixture = join(dir, 'check.swift')
    const executable = join(dir, 'check')
    writeFileSync(fixture, `final class Runtime {
    var announcedColorScheme = "light"
    var told: [String] = []
    func evaluate(_ script: String) {}
    func send(_ type: String, _ payload: [String: Any]) { told.append(payload["colorScheme"] as! String) }
${method}
}
let runtime = Runtime()
for scheme in ["light", "dark", "dark", "light"] { runtime.announce(colorScheme: scheme) }
print(runtime.told.joined(separator: ","))
`)
    const build = Bun.spawnSync(['swiftc', '-swift-version', '5', fixture, '-o', executable], { stderr: 'pipe' })
    expect(build.stderr.toString()).not.toContain('error:')
    expect(Bun.spawnSync([executable]).stdout.toString().trim()).toBe('dark,light')
  }
  finally {
    rmSync(dir, { recursive: true, force: true })
  }
}, 60_000)
