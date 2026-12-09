import { expect, test } from 'bun:test'
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'

/**
 * A link that names a parameter twice opens the app; it does not close it.
 *
 * A deep link is whatever its sender wrote: a web page, another app, a QR
 * code. `DeepLinkManager.describe` (delegated by `CraftNativeActions.deepLinkData`)
 * describes one for both native screens and the page bridge. Previously,
 * `deepLinkData` built `queryParams` with `Dictionary(uniqueKeysWithValues:)`,
 * trapping on a repeated key (`myapp://open?tag=a&tag=b`), while the page
 * bridge kept the last value or omitted `queryParams` altogether (#395).
 *
 * The shipped describer is compiled against real Foundation. Each link is
 * described in a process of its own, so one that traps is seen as one that
 * trapped.
 */
const app = readFileSync(join(import.meta.dir, '../templates/CraftApp.swift'), 'utf8')
const actions = readFileSync(join(import.meta.dir, '../templates/CraftNativeActions.swift'), 'utf8')

function extractMethod(source: string, signature: string): string {
  const start = source.indexOf(signature)
  expect(start, `${signature} must still be here to test`).toBeGreaterThan(0)
  const end = source.indexOf('\n    }\n', start)
  expect(end, `${signature} closing brace must exist`).toBeGreaterThan(start)
  return source.slice(start, end + '\n    }\n'.length)
}

interface ExpectedLink {
  scheme: string
  host: string
  path: string
  query: string
  queryParams: Record<string, string>
}

const links: [string, ExpectedLink][] = [
  ['myapp://open?tag=a&id=7', { scheme: 'myapp', host: 'open', path: '', query: 'tag=a&id=7', queryParams: { tag: 'a', id: '7' } }],
  // The link that closed the app, and its relatives.
  ['myapp://open?tag=a&tag=b', { scheme: 'myapp', host: 'open', path: '', query: 'tag=a&tag=b', queryParams: { tag: 'a' } }],
  ['myapp://open?tag=a&id=7&tag=b&tag=c&id=8', { scheme: 'myapp', host: 'open', path: '', query: 'tag=a&id=7&tag=b&tag=c&id=8', queryParams: { tag: 'a', id: '7' } }],
  ['myapp://open?a&a', { scheme: 'myapp', host: 'open', path: '', query: 'a&a', queryParams: { a: '' } }],
  ['myapp://open?a=&a=1', { scheme: 'myapp', host: 'open', path: '', query: 'a=&a=1', queryParams: { a: '' } }],
  ['myapp://open?q=a%20b&q=c', { scheme: 'myapp', host: 'open', path: '', query: 'q=a%20b&q=c', queryParams: { q: 'a b' } }],
  [
    'myapp://open?redirect=https%3A%2F%2Fa.com%2F%3Fx%3D1%26y%3D2&k=v',
    {
      scheme: 'myapp',
      host: 'open',
      path: '',
      query: 'redirect=https%3A%2F%2Fa.com%2F%3Fx%3D1%26y%3D2&k=v',
      queryParams: { redirect: 'https://a.com/?x=1&y=2', k: 'v' },
    },
  ],
  // And the ordinary ones always carry `queryParams`, even when empty.
  ['myapp://open', { scheme: 'myapp', host: 'open', path: '', query: '', queryParams: {} }],
  ['myapp://open?', { scheme: 'myapp', host: 'open', path: '', query: '', queryParams: {} }],
  ['myapp://open?a=1&b=', { scheme: 'myapp', host: 'open', path: '', query: 'a=1&b=', queryParams: { a: '1', b: '' } }],
  ['https://example.com/m/workout/42?from=push#top', { scheme: 'https', host: 'example.com', path: '/m/workout/42', query: 'from=push', queryParams: { from: 'push' } }],
  ['myapp:open?x=1&x=2&name=a%20b#top', { scheme: 'myapp', host: '', path: 'open', query: 'x=1&x=2&name=a%20b', queryParams: { x: '1', name: 'a b' } }],
  ['myapp:a%20b?x=1', { scheme: 'myapp', host: '', path: 'a b', query: 'x=1', queryParams: { x: '1' } }],
  ['mailto:someone@example.com', { scheme: 'mailto', host: '', path: 'someone@example.com', query: '', queryParams: {} }],
]

test('iOS page bridge and native screens share one link describer', () => {
  expect(actions).toContain('static func deepLinkData(_ url: URL) -> [String: Any] {\n        DeepLinkManager.describe(url)\n    }')
  expect(app.match(/DeepLinkManager\.describe\(url\)/g)?.length).toBe(3)
})

test.skipIf(process.platform !== 'darwin')('UIKit describes every link consistently without trapping on repeated parameters', () => {
  const dir = createTempDir('craft-deep-link-')
  try {
    const probe = join(dir, 'main.swift'), binary = join(dir, 'probe')
    writeFileSync(probe, `import Foundation
class DeepLinkManager {
${extractMethod(app, '    static func describe(_ url: URL) -> [String: Any] {')}}
enum CraftNativeActions {
${extractMethod(actions, '    static func deepLinkData(_ url: URL) -> [String: Any] {')}}
let url = URL(string: CommandLine.arguments[1])!
let described = CraftNativeActions.deepLinkData(url)
let viaManager = DeepLinkManager.describe(url)
let a = String(decoding: try! JSONSerialization.data(withJSONObject: described, options: [.sortedKeys]), as: UTF8.self)
let b = String(decoding: try! JSONSerialization.data(withJSONObject: viaManager, options: [.sortedKeys]), as: UTF8.self)
assert(a == b, "native actions and page bridge describers diverged")
print(a)
`)
    const build = Bun.spawnSync(['swiftc', probe, '-o', binary], { stdout: 'pipe', stderr: 'pipe', timeout: 180_000 })
    expect(build.exitCode, build.stderr.toString()).toBe(0)
    const wrong: string[] = []
    for (const [link, expected] of links) {
      const run = Bun.spawnSync([binary, link], { stdout: 'pipe', stderr: 'pipe', timeout: 30_000 })
      const expectedFull = {
        host: expected.host,
        path: expected.path,
        query: expected.query,
        queryParams: Object.fromEntries(Object.entries(expected.queryParams).sort(([a], [b]) => a < b ? -1 : 1)),
        scheme: expected.scheme,
        url: link,
      }
      const want = JSON.stringify(expectedFull)
      const got = run.exitCode === 0 ? JSON.stringify(JSON.parse(run.stdout.toString())) : `the process ended (${run.signalCode ?? run.exitCode}): ${run.stderr.toString().split('\n')[0]}`
      if (got !== want) wrong.push(`${link}: expected ${want}, UIKit ${got}`)
    }
    expect(wrong).toEqual([])
  }
  finally { removeTempDir(dir) }
}, 300_000)
