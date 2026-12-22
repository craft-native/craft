import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const actionsSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeActions.swift'), 'utf8')

function slice(from: string, to: string): string {
  const start = actionsSwift.indexOf(from)
  const end = actionsSwift.indexOf(to, start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return actionsSwift.slice(start, end)
}

describe('iOS fetch credentials', () => {
  it('reads `credentials` for every fetch a screen makes', () => {
    expect(slice('private static func fetch(', 'let responseHandler')).toContain('craftApplyFetchCredentials(options["credentials"], to: &request)')
  })

  it.skipIf(process.platform !== 'darwin')('omit sends no cookie and keeps none, through a redirect too; the default does both', async () => {
    const seen: string[] = []
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/moved')
          return new Response(null, { status: 307, headers: { Location: '/echo' } })
        if (pathname === '/login')
          return new Response('ok', { headers: { 'Set-Cookie': 'session=signed-in; Path=/' } })
        if (pathname === '/other')
          return new Response('ok', { headers: { 'Set-Cookie': 'other=1; Path=/' } })
        seen.push(req.headers.get('cookie') ?? '')
        return new Response('ok')
      },
    })
    const dir = mkdtempSync(join(tmpdir(), 'craft-fetch-credentials-'))
    try {
      const redirect = slice('        var forwarded = request\n', '        if !Self.sameOrigin(sourceURL, targetURL), let fields')
      const source = `import Foundation
${slice('func craftApplyFetchCredentials(', '\n}\n')}
}
final class Delegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
${redirect}
        completionHandler(forwarded)
    }
}
let session = URLSession(configuration: .ephemeral, delegate: Delegate(), delegateQueue: nil)
func send(_ path: String, _ credentials: Any?) {
    var request = URLRequest(url: URL(string: "http://127.0.0.1:${server.port}" + path)!)
    craftApplyFetchCredentials(credentials, to: &request)
    let done = DispatchSemaphore(value: 0)
    session.dataTask(with: request) { _, _, error in
        precondition(error == nil, "\\(path): \\(String(describing: error))")
        done.signal()
    }.resume()
    precondition(done.wait(timeout: .now() + 10) == .success, "\\(path) timed out")
}
send("/login", nil)
send("/other", "omit")
send("/echo", nil)
send("/echo", "same-origin")
send("/echo", "omit")
send("/moved", "omit")
send("/moved", nil)
`
      writeFileSync(join(dir, 'main.swift'), source)
      const build = Bun.spawnSync(['swiftc', '-o', join(dir, 'main'), join(dir, 'main.swift')], { stderr: 'pipe' })
      expect(build.stderr.toString().split('\n').filter(line => line.includes('error:'))).toEqual([])
      const run = Bun.spawn([join(dir, 'main')], { stderr: 'pipe' })
      expect(await run.exited).toBe(0)
      const signedIn = 'session=signed-in'
      expect(seen).toEqual([signedIn, signedIn, '', '', signedIn])
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
