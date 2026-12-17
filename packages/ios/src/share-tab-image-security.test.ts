import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const servicesSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeServices.swift'), 'utf8')
const appSwift = readFileSync(join(import.meta.dir, '../templates/CraftApp.swift'), 'utf8')

function extractShareImageDelegate(): string {
  const start = servicesSwift.indexOf('final class CraftNativeShareImageDelegate: NSObject, URLSessionDataDelegate {')
  const end = servicesSwift.indexOf('\n/// `craft.share` on a native screen:', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return servicesSwift.slice(start, end)
}

function extractTabPictureDelegate(): string {
  const start = appSwift.indexOf('final class CraftTabPictureSessionDelegate: NSObject, URLSessionDataDelegate {')
  const end = appSwift.indexOf('\n/// A tab\'s picture', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return appSwift.slice(start, end)
}

describe('iOS CraftNativeShareImageDelegate and CraftTabPictureSessionDelegate security', () => {
  it.skipIf(process.platform !== 'darwin')('aborts oversized share and tab images mid-stream, blocks downgrades/loops/userinfo, and strips cross-origin credentials in Swift', async () => {
    const shareDelegateSource = extractShareImageDelegate()
    const tabDelegateSource = extractTabPictureDelegate()

    let oversizedBytesSent = 0
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/ok.png') {
          return new Response(new Uint8Array([0x89, 0x50, 0x4E, 0x47]), { status: 200 })
        }
        if (pathname === '/too-large-chunked') {
          return new Response(new ReadableStream({
            start(controller) {
              const chunk = new Uint8Array(8 * 1024).fill(0x77)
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
        if (pathname === '/bad-scheme') {
          return new Response(null, { status: 302, headers: { Location: 'ftp://example.test/x.png' } })
        }
        return new Response('missing', { status: 404 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-share-tab-sec-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

${shareDelegateSource}

${tabDelegateSource}

// 1. CraftNativeShareImageDelegate: live loopback tests.
let shareDelegate = CraftNativeShareImageDelegate()
let shareSession = URLSession(configuration: .ephemeral, delegate: shareDelegate, delegateQueue: nil)

func runShare(path: String, maxBytes: Int) -> (Data?, URLResponse?, Error?, Bool, Bool) {
    let sem = DispatchSemaphore(value: 0)
    var out: (Data?, URLResponse?, Error?, Bool, Bool)!
    let task = shareSession.dataTask(with: URL(string: "${base}" + path)!)
    shareDelegate.register(task: task, maxBytes: maxBytes) { data, response, error, tooLarge, redirectBlocked in
        out = (data, response, error, tooLarge, redirectBlocked)
        sem.signal()
    }
    task.resume()
    precondition(sem.wait(timeout: .now() + 5) == .success, "share fetch timed out for \\(path)")
    return out
}

let shareOk = runShare(path: "/ok.png", maxBytes: 1024)
precondition(shareOk.2 == nil && !shareOk.3 && !shareOk.4 && shareOk.0?.count == 4)

let shareTooLarge = runShare(path: "/too-large-chunked", maxBytes: 16 * 1024)
precondition(shareTooLarge.3, "Share image must abort mid-stream on overflow")

let shareLoop = runShare(path: "/loop", maxBytes: 1024)
precondition(shareLoop.4, "Share image must reject redirect loop")

let shareBadScheme = runShare(path: "/bad-scheme", maxBytes: 1024)
precondition(shareBadScheme.4, "Share image must reject non-http(s) redirect")

// 2. Direct redirect checks for both delegates: HTTPS -> HTTP downgrade & cross-origin credential stripping.
let dummySession = URLSession(configuration: .ephemeral)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/pic.png")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

let shareDownTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var shareDownOut: URLRequest? = URLRequest(url: URL(string: "http://api.example.test/pic.png")!)
shareDelegate.urlSession(dummySession, task: shareDownTask, willPerformHTTPRedirection: httpsResp, newRequest: shareDownOut!) { shareDownOut = $0 }
precondition(shareDownOut == nil, "Share delegate must block HTTPS -> HTTP downgrade")

let shareCredsTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var shareCredsOut: URLRequest? = URLRequest(url: URL(string: "https://user:pass@api.example.test/pic.png")!)
shareDelegate.urlSession(dummySession, task: shareCredsTask, willPerformHTTPRedirection: httpsResp, newRequest: shareCredsOut!) { shareCredsOut = $0 }
precondition(shareCredsOut == nil, "Share delegate must block userinfo redirects")

// Pre-resume cancellation must clean up registered state and prevent stale completion callbacks.
let cancelledTask = shareSession.dataTask(with: URL(string: "${base}/ok.png")!)
var cancelledCalled = false
shareDelegate.register(task: cancelledTask, maxBytes: 1024) { _, _, _, _, _ in
    cancelledCalled = true
}
shareDelegate.unregister(task: cancelledTask)
cancelledTask.cancel()
shareDelegate.urlSession(shareSession, task: cancelledTask, didCompleteWithError: URLError(.cancelled))
precondition(!cancelledCalled, "Unregistered share task must not invoke its completion callback")

var crossReq = URLRequest(url: URL(string: "https://cdn.other.test/pic.png")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("keep", forHTTPHeaderField: "X-Trace")
let shareCrossTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var shareCrossOut: URLRequest?
shareDelegate.urlSession(dummySession, task: shareCrossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { shareCrossOut = $0 }
precondition(shareCrossOut != nil)
precondition(shareCrossOut?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(shareCrossOut?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(shareCrossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(shareCrossOut?.value(forHTTPHeaderField: "X-Trace") == "keep")

// 3. CraftTabPictureSessionDelegate: rejects userinfo, blocks HTTPS -> HTTP downgrade, strips cross-origin credentials, caps redirects at 5, and fetches ok.
let tabDelegate = CraftTabPictureSessionDelegate()
let tabTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var tabDownOut: URLRequest? = URLRequest(url: URL(string: "http://api.example.test/pic.png")!)
tabDelegate.urlSession(dummySession, task: tabTask, willPerformHTTPRedirection: httpsResp, newRequest: tabDownOut!) { tabDownOut = $0 }
precondition(tabDownOut == nil, "Tab delegate must block HTTPS -> HTTP downgrade")

let userInfoTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var userInfoOut: URLRequest? = URLRequest(url: URL(string: "https://user:pass@api.example.test/pic.png")!)
tabDelegate.urlSession(dummySession, task: userInfoTask, willPerformHTTPRedirection: httpsResp, newRequest: userInfoOut!) { userInfoOut = $0 }
precondition(userInfoOut == nil, "Tab delegate must block userinfo redirects")

let tabCrossTask = dummySession.dataTask(with: URL(string: "https://api.example.test/pic.png")!)
var tabCrossOut: URLRequest?
tabDelegate.urlSession(dummySession, task: tabCrossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { tabCrossOut = $0 }
precondition(tabCrossOut != nil)
precondition(tabCrossOut?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(tabCrossOut?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(tabCrossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(tabCrossOut?.value(forHTTPHeaderField: "X-Trace") == "keep")

// Sync fetch rejects file:// and userinfo URLs upfront.
let fileSem = DispatchSemaphore(value: 0)
var fileData: Data? = Data([1])
CraftTabPictureSessionDelegate.fetch(URL(string: "file:///etc/passwd")!) { fileData = $0; fileSem.signal() }
precondition(fileSem.wait(timeout: .now() + 2) == .success && fileData == nil)

let okSem = DispatchSemaphore(value: 0)
var okData: Data?
CraftTabPictureSessionDelegate.fetch(URL(string: "${base}/ok.png")!) { okData = $0; okSem.signal() }
precondition(okSem.wait(timeout: .now() + 5) == .success && okData?.count == 4)

let loopSem = DispatchSemaphore(value: 0)
var loopData: Data? = Data([1])
CraftTabPictureSessionDelegate.fetch(URL(string: "${base}/loop")!) { loopData = $0; loopSem.signal() }
precondition(loopSem.wait(timeout: .now() + 5) == .success && loopData == nil)

print("PASS CraftNativeShareImageDelegate & CraftTabPictureSessionDelegate security")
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
      expect(stdout.trim()).toBe('PASS CraftNativeShareImageDelegate & CraftTabPictureSessionDelegate security')
      expect(oversizedBytesSent).toBeLessThan(20 * 8 * 1024)
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
