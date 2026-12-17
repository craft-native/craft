import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const servicesSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeServices.swift'), 'utf8')

function extractEventStreamsClass(): string {
  const start = servicesSwift.indexOf('final class CraftNativeEventStreams: NSObject, URLSessionDataDelegate {')
  const end = servicesSwift.indexOf('\n// MARK: - Push', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return servicesSwift.slice(start, end)
}

describe('iOS CraftNativeEventStreams security and parity', () => {
  it.skipIf(process.platform !== 'darwin')('validates inputs, blocks downgrades/redirects, strips cross-origin credentials, and flushes trailing UTF-8 bytes in Swift', async () => {
    const classSource = extractEventStreamsClass()
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/utf8-stream') {
          // Send "hi " + first 2 bytes of 🚀 (F0 9F 9A 80), then remaining 2 bytes + dangling 2-byte UTF-8 prefix (F0 9F).
          const chunk1 = new Uint8Array([0x68, 0x69, 0x20, 0xF0, 0x9F])
          const chunk2 = new Uint8Array([0x9A, 0x80, 0xF0, 0x9F])
          return new Response(new ReadableStream({
            start(controller) {
              controller.enqueue(chunk1)
              setTimeout(() => {
                controller.enqueue(chunk2)
                controller.close()
              }, 20)
            },
          }), {
            status: 200,
            headers: { 'Content-Type': 'text/event-stream' },
          })
        }
        if (pathname === '/loop') {
          return new Response(null, { status: 302, headers: { Location: '/loop' } })
        }
        if (pathname === '/bad-scheme') {
          return new Response(null, { status: 302, headers: { Location: 'ftp://example.com/secret' } })
        }
        if (pathname === '/hold') {
          return new Response(new ReadableStream({
            start(controller) {
              controller.enqueue(new TextEncoder().encode('open'))
              setTimeout(() => controller.close(), 300)
            },
          }), { status: 200 })
        }
        if (pathname === '/slow-head') {
          return new Promise<Response>((resolve) => {
            const timer = setTimeout(() => resolve(new Response('late', { status: 200 })), 5000)
            req.signal.addEventListener('abort', () => {
              clearTimeout(timer)
              resolve(new Response('', { status: 499 }))
            }, { once: true })
          })
        }
        return new Response('ok', { status: 200 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-event-streams-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

struct CraftNativeActionError: Error {
    let code: String
    let message: String
}

${classSource}

func expectSyncFailure(
    _ streams: CraftNativeEventStreams,
    id: String,
    options: [String: Any],
    code: String,
    message: String,
    label: String
) {
    var got: CraftNativeActionError?
    streams.open(id: id, options: options) { result in
        if case .failure(let error) = result { got = error }
    }
    precondition(got?.code == code, "\\(label): expected code \\(code), got \\(String(describing: got))")
    precondition(got?.message == message, "\\(label): expected message '\\(message)', got '\\(got?.message ?? "nil")'")
}

let streams = CraftNativeEventStreams()

// 1. Input validation parity with Android CraftNativeEventStreams & iOS Network.fetch.
expectSyncFailure(streams, id: "   ", options: ["url": "${base}/utf8-stream"], code: "INVALID_ARGUMENT", message: "A streaming fetch needs an id and an absolute http or https URL", label: "blank id")
expectSyncFailure(streams, id: "s1", options: ["url": "file:///etc/passwd"], code: "INVALID_ARGUMENT", message: "A streaming fetch needs an id and an absolute http or https URL", label: "non-http scheme")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "method": "GET\\r\\n"], code: "INVALID_ARGUMENT", message: "fetch method must be an HTTP token", label: "bad method")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "method": 123], code: "INVALID_ARGUMENT", message: "fetch method must be an HTTP token", label: "non-string method")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "headers": ["X-Test": 123]], code: "INVALID_ARGUMENT", message: "fetch header values must be strings", label: "non-string header")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "headers": ["Bad Header": "v"]], code: "INVALID_ARGUMENT", message: "Invalid HTTP header name", label: "bad header name")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "headers": ["X-Test": "ok\\r\\nInjected: 1"]], code: "INVALID_ARGUMENT", message: "Invalid HTTP header value", label: "CRLF header value")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "headers": ["X-Test": "ok\\u{0000}null"]], code: "INVALID_ARGUMENT", message: "Invalid HTTP header value", label: "NUL header value")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "method": "POST", "body": ["k": "v"]], code: "INVALID_ARGUMENT", message: "fetch body must be a string", label: "non-string body")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "method": "GET", "body": "hello"], code: "INVALID_ARGUMENT", message: "A GET or HEAD request cannot have a body", label: "GET body")
expectSyncFailure(streams, id: "s1", options: ["url": "${base}/utf8-stream", "method": "HEAD", "body": "hello"], code: "INVALID_ARGUMENT", message: "A GET or HEAD request cannot have a body", label: "HEAD body")

// 2. Direct willPerformHTTPRedirection guard checks.
let dummySession = URLSession(configuration: .ephemeral)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/stream")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

// 2a. HTTPS -> HTTP downgrade and non-http(s) redirects must be blocked.
let downgradeTask = dummySession.dataTask(with: URL(string: "https://api.example.test/stream")!)
var downgradeReq = URLRequest(url: URL(string: "http://api.example.test/plain")!)
downgradeReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
var downgradeOut: URLRequest? = downgradeReq
streams.urlSession(dummySession, task: downgradeTask, willPerformHTTPRedirection: httpsResp, newRequest: downgradeReq) { downgradeOut = $0 }
precondition(downgradeOut == nil, "HTTPS -> HTTP redirect downgrade must be blocked")

let fileTask = dummySession.dataTask(with: URL(string: "https://api.example.test/stream")!)
let fileReq = URLRequest(url: URL(string: "file:///etc/passwd")!)
var fileOut: URLRequest? = fileReq
streams.urlSession(dummySession, task: fileTask, willPerformHTTPRedirection: httpsResp, newRequest: fileReq) { fileOut = $0 }
precondition(fileOut == nil, "file:// redirect must be blocked")

// 2b. Cross-origin HTTPS redirect must strip Authorization, Cookie, and Proxy-Authorization.
let crossTask = dummySession.dataTask(with: URL(string: "https://api.example.test/stream")!)
var crossReq = URLRequest(url: URL(string: "https://other.example.test/events")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
crossReq.setValue("sid=abc", forHTTPHeaderField: "Cookie")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("keep-me", forHTTPHeaderField: "X-Trace")
var crossOut: URLRequest?
streams.urlSession(dummySession, task: crossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossOut = $0 }
precondition(crossOut != nil, "Cross-origin HTTPS redirect should proceed without credentials")
precondition(crossOut?.value(forHTTPHeaderField: "Authorization") == nil, "Authorization must be stripped cross-origin")
precondition(crossOut?.value(forHTTPHeaderField: "Cookie") == nil, "Cookie must be stripped cross-origin")
precondition(crossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil, "Proxy-Authorization must be stripped cross-origin")
precondition(crossOut?.value(forHTTPHeaderField: "X-Trace") == "keep-me", "Non-credential header must be preserved")

// 2c. Same-origin HTTPS redirect (including explicit :443) preserves credentials.
let sameTask = dummySession.dataTask(with: URL(string: "https://api.example.test/stream")!)
var sameReq = URLRequest(url: URL(string: "https://api.example.test:443/events-v2")!)
sameReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
sameReq.setValue("sid=abc", forHTTPHeaderField: "Cookie")
var sameOut: URLRequest?
streams.urlSession(dummySession, task: sameTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { sameOut = $0 }
precondition(sameOut?.value(forHTTPHeaderField: "Authorization") == "Bearer secret", "Same-origin Authorization should be preserved")
precondition(sameOut?.value(forHTTPHeaderField: "Cookie") == "sid=abc", "Same-origin Cookie should be preserved")

// 2d. Max redirects cap (10 allowed, 11th rejected).
let capTask = dummySession.dataTask(with: URL(string: "https://api.example.test/stream")!)
for hop in 1...CraftNativeEventStreams.maxRedirects {
    var out: URLRequest?
    streams.urlSession(dummySession, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { out = $0 }
    precondition(out != nil, "Hop \\(hop) should be allowed")
}
var eleventh: URLRequest? = sameReq
streams.urlSession(dummySession, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { eleventh = $0 }
precondition(eleventh == nil, "11th redirect must be rejected")

// 3. Real localhost URLSession checks: UTF-8 carry flush, duplicate ID, redirect loop, blocked redirect scheme.
var utf8Chunks: [String] = []
var utf8Done = false
var utf8HeadOk = false
var loopError: CraftNativeActionError?
var badSchemeError: CraftNativeActionError?
var holdHeadDone = false

streams.emit = { payload in
    guard let id = payload["id"] as? String else { return }
    if id == "utf8" {
        if let chunk = payload["chunk"] as? String { utf8Chunks.append(chunk) }
        if payload["done"] as? Bool == true { utf8Done = true }
    }
}

streams.open(id: "utf8", options: ["url": "${base}/utf8-stream"]) { result in
    if case .success(let head as [String: Any]) = result, head["status"] as? Int == 200 {
        utf8HeadOk = true
    }
}

streams.open(id: "loop", options: ["url": "${base}/loop"]) { result in
    if case .failure(let error) = result { loopError = error }
}

streams.open(id: "bad-scheme", options: ["url": "${base}/bad-scheme"]) { result in
    if case .failure(let error) = result { badSchemeError = error }
}

streams.open(id: "dup", options: ["url": "${base}/hold"]) { _ in
    holdHeadDone = true
}
expectSyncFailure(streams, id: "dup", options: ["url": "${base}/hold"], code: "INVALID_ARGUMENT", message: "A stream with this id is already open", label: "duplicate open id")

let deadline = Date().addingTimeInterval(5.0)
while !(utf8Done && loopError != nil && badSchemeError != nil && holdHeadDone) && Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
}

precondition(utf8HeadOk, "UTF-8 stream head should resolve with status 200")
precondition(utf8Done, "UTF-8 stream should finish")
let joined = utf8Chunks.joined()
precondition(joined == "hi \\u{1F680}\\u{FFFD}", "Expected split emoji + flushed trailing U+FFFD, got \\(joined.debugDescription)")
precondition(loopError?.code == "NETWORK_ERROR" && loopError?.message == "Too many redirects", "Expected Too many redirects, got \\(String(describing: loopError))")
precondition(badSchemeError?.code == "NETWORK_ERROR" && badSchemeError?.message == "Blocked or invalid redirect target", "Expected Blocked or invalid redirect target, got \\(String(describing: badSchemeError))")

// 4. Closing the screen settles in-flight pending heads and rejects late open() calls with HOST_CLOSED.
var pendingCloseError: CraftNativeActionError?
streams.open(id: "slow-head", options: ["url": "${base}/slow-head"]) { result in
    if case .failure(let error) = result { pendingCloseError = error }
}
streams.close()
precondition(pendingCloseError?.code == "HOST_CLOSED", "close() must settle pending heads with HOST_CLOSED, got \\(String(describing: pendingCloseError))")
expectSyncFailure(streams, id: "after-close", options: ["url": "${base}/utf8-stream"], code: "HOST_CLOSED", message: "The screen is closed", label: "after close")

print("PASS CraftNativeEventStreams security")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', '-warnings-as-errors', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const proc = Bun.spawn([bin], { stdout: 'pipe', stderr: 'pipe' })
      const [exitCode, stdout, stderr] = await Promise.all([
        proc.exited,
        new Response(proc.stdout).text(),
        new Response(proc.stderr).text(),
      ])
      expect(exitCode, stderr).toBe(0)
      expect(stdout.trim()).toBe('PASS CraftNativeEventStreams security')
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
