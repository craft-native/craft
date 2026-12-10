import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const screenSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeScreen.swift'), 'utf8')

function extractImageTransferDelegate(): string {
  const start = screenSwift.indexOf('final class CraftNativeImageTransferDelegate: NSObject, URLSessionDataDelegate {')
  const end = screenSwift.indexOf('\nfinal class CraftNativeScreenController:', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return screenSwift.slice(start, end)
}

describe('iOS CraftNativeImageTransferDelegate security and size bounds', () => {
  it.skipIf(process.platform !== 'darwin')('validates HTTP headers, aborts oversized images mid-stream, blocks downgrades/loops, and strips cross-origin credentials in Swift', async () => {
    const delegateSource = extractImageTransferDelegate()

    let oversizedBytesSent = 0
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/ok.png') {
          return new Response(new Uint8Array([0x89, 0x50, 0x4E, 0x47]), {
            status: 200,
            headers: { 'Content-Type': 'image/png' },
          })
        }
        if (pathname === '/too-large-declared') {
          const payload = new Uint8Array(64 * 1024).fill(0x55)
          return new Response(payload, {
            status: 200,
            headers: { 'Content-Length': String(payload.length) },
          })
        }
        if (pathname === '/too-large-chunked') {
          return new Response(new ReadableStream({
            start(controller) {
              const chunk = new Uint8Array(8 * 1024).fill(0x66)
              let count = 0
              const timer = setInterval(() => {
                if (count >= 20) {
                  clearInterval(timer)
                  controller.close()
                  return
                }
                count += 1
                oversizedBytesSent += chunk.length
                try {
                  controller.enqueue(chunk)
                }
                catch {
                  clearInterval(timer)
                }
              }, 10)
            },
          }), { status: 200 })
        }
        if (pathname === '/loop') {
          return new Response(null, { status: 302, headers: { Location: '/loop' } })
        }
        if (pathname === '/ftp-redirect') {
          return new Response(null, { status: 302, headers: { Location: 'ftp://example.test/img.png' } })
        }
        return new Response('missing', { status: 404 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-image-sec-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

${delegateSource}

// 1. Header validation checks.
precondition(CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "Authorization", value: "Bearer abc"))
precondition(!CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "", value: "abc"))
precondition(!CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "Bad Header", value: "abc"))
precondition(!CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "X:Inject", value: "abc"))
precondition(!CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "X-Test", value: "ok\\r\\nInjected: 1"))
precondition(!CraftNativeImageTransferDelegate.isValidHTTPHeader(name: "X-Test", value: "ok\\u{0000}null"))

let delegate = CraftNativeImageTransferDelegate()
let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

func runImage(path: String, maxBytes: Int) -> (Data?, URLResponse?, Error?, Bool, Bool) {
    let sem = DispatchSemaphore(value: 0)
    var out: (Data?, URLResponse?, Error?, Bool, Bool)!
    let task = session.dataTask(with: URL(string: "${base}" + path)!)
    delegate.register(task: task, maxBytes: maxBytes) { data, response, error, tooLarge, redirectBlocked in
        out = (data, response, error, tooLarge, redirectBlocked)
        sem.signal()
    }
    task.resume()
    precondition(sem.wait(timeout: .now() + 5) == .success, "image fetch timed out for \\(path)")
    return out
}

// 2. Normal 200 image succeeds.
let ok = runImage(path: "/ok.png", maxBytes: 1024)
precondition(ok.2 == nil && !ok.3 && !ok.4 && ok.0?.count == 4)

// 3. Declared oversized image aborts with tooLarge=true.
let declaredBig = runImage(path: "/too-large-declared", maxBytes: 1024)
precondition(declaredBig.3, "Expected tooLarge=true for /too-large-declared")

// 4. Chunked oversized image aborts mid-stream with tooLarge=true.
let chunkedBig = runImage(path: "/too-large-chunked", maxBytes: 16 * 1024)
precondition(chunkedBig.3, "Expected tooLarge=true for /too-large-chunked")

// 5. Redirect loop sets redirectBlocked=true.
let loop = runImage(path: "/loop", maxBytes: 1024)
precondition(loop.4, "Expected redirectBlocked=true for /loop")

// 6. Non-http(s) redirect sets redirectBlocked=true.
let ftp = runImage(path: "/ftp-redirect", maxBytes: 1024)
precondition(ftp.4, "Expected redirectBlocked=true for /ftp-redirect")

// 7. Direct willPerformHTTPRedirection checks for HTTPS downgrade & cross-origin credential stripping.
let dummySession = URLSession(configuration: .ephemeral)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/a.png")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

let downTask = dummySession.dataTask(with: URL(string: "https://api.example.test/a.png")!)
var downOut: URLRequest? = URLRequest(url: URL(string: "http://api.example.test/a.png")!)
delegate.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: downOut!) { downOut = $0 }
precondition(downOut == nil, "HTTPS -> HTTP downgrade must be blocked")

let crossTask = dummySession.dataTask(with: URL(string: "https://api.example.test/a.png")!)
var crossReq = URLRequest(url: URL(string: "https://cdn.other.test/a.png")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("keep", forHTTPHeaderField: "X-Trace")
var crossOut: URLRequest?
delegate.urlSession(dummySession, task: crossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossOut = $0 }
precondition(crossOut != nil)
precondition(crossOut?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "X-Trace") == "keep")

let sameTask = dummySession.dataTask(with: URL(string: "https://api.example.test/a.png")!)
var sameReq = URLRequest(url: URL(string: "https://api.example.test:443/b.png")!)
sameReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
var sameOut: URLRequest?
delegate.urlSession(dummySession, task: sameTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { sameOut = $0 }
precondition(sameOut?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")

print("PASS CraftNativeImageTransferDelegate security")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const proc = Bun.spawn([bin], { stdout: 'pipe', stderr: 'pipe' })
      const [exitCode, stdout, stderr] = await Promise.all([
        proc.exited,
        new Response(proc.stdout).text(),
        new Response(proc.stderr).text(),
      ])
      expect(exitCode, stderr).toBe(0)
      expect(stdout.trim()).toBe('PASS CraftNativeImageTransferDelegate security')
      expect(oversizedBytesSent).toBeLessThan(20 * 8 * 1024)
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
