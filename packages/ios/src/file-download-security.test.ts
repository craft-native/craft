import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const actionsSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeActions.swift'), 'utf8')
const appSwift = readFileSync(join(import.meta.dir, '../templates/CraftApp.swift'), 'utf8')

function extractFetchDelegate(): string {
  const start = actionsSwift.indexOf('private final class CraftNativeFetchDelegate:')
  const end = actionsSwift.indexOf('\n/// The stage an iOS native `Network.fetch`', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return actionsSwift.slice(start, end).replace('private final class CraftNativeFetchDelegate:', 'final class CraftNativeFetchDelegate:')
}

function extractDownloadSessionDelegate(): string {
  const start = appSwift.indexOf('        private final class CraftDownloadSessionDelegate:')
  const end = appSwift.indexOf('\n        private func isAllowedDownloadURL(', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return appSwift
    .slice(start, end)
    .replace('        private final class CraftDownloadSessionDelegate:', 'final class CraftDownloadSessionDelegate:')
}

describe('iOS file download delegate security and size bounds', () => {
  it.skipIf(process.platform !== 'darwin')('aborts oversized downloads mid-stream, surfaces redirect errors, cleans up state, and guards CraftApp downloadFile redirects in Swift', async () => {
    const fetchDelegateSource = extractFetchDelegate()
    const appDownloadDelegateSource = extractDownloadSessionDelegate()

    let oversizedBytesSent = 0
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/ok') {
          return new Response('hello-download', {
            status: 200,
            headers: { 'Content-Type': 'text/plain' },
          })
        }
        if (pathname === '/refused') {
          return new Response('not-found-body', { status: 404 })
        }
        if (pathname === '/too-large-declared') {
          const payload = new Uint8Array(64 * 1024).fill(0x61)
          return new Response(payload, {
            status: 200,
            headers: { 'Content-Length': String(payload.length) },
          })
        }
        if (pathname === '/too-large-chunked') {
          return new Response(new ReadableStream({
            start(controller) {
              const chunk = new Uint8Array(8 * 1024).fill(0x62)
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
          return new Response(null, { status: 302, headers: { Location: 'ftp://example.test/file.bin' } })
        }
        return new Response('unknown', { status: 404 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-download-sec-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

let craftNativeFetchMaxResponseBytes = 1024 * 1024

struct CraftNativeActionError: Error {
    let code: String
    let message: String
}

enum CraftNativeFetchDiagnostics {
    static let shared = CraftNativeFetchDiagnosticsBox()
}

final class CraftNativeFetchDiagnosticsBox {
    func recordTaskMetrics(task: URLSessionTask, metrics: URLSessionTaskMetrics) {}
}

enum CraftNativeFiles {
    static func downloadExceedsLimit(at location: URL, response: HTTPURLResponse, maxBytes: Int64) -> Bool {
        if response.expectedContentLength > maxBytes { return true }
        if let size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value,
           size > maxBytes { return true }
        return false
    }
    static func keepDownload(at location: URL, response: HTTPURLResponse, name: String?, maxBytes: Int64) -> Result<Any, CraftNativeActionError> {
        if downloadExceedsLimit(at: location, response: response, maxBytes: maxBytes) {
            return .failure(CraftNativeActionError(code: "RESPONSE_TOO_LARGE", message: "too large"))
        }
        let body = (try? String(contentsOf: location, encoding: .utf8)) ?? ""
        return .success(["ok": true, "status": response.statusCode, "body": body, "name": name ?? ""])
    }
    static func refusedDownload(at location: URL?, response: HTTPURLResponse) -> [String: Any] {
        let body = location.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return ["ok": false, "status": response.statusCode, "body": body]
    }
}

${fetchDelegateSource}

${appDownloadDelegateSource}

let delegate = CraftNativeFetchDelegate()
let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)

func runDownload(path: String, maxBytes: Int64) -> (Result<Any, CraftNativeActionError>?, URLResponse?, Error?, Bool, Bool, Bool) {
    let sem = DispatchSemaphore(value: 0)
    var out: (Result<Any, CraftNativeActionError>?, URLResponse?, Error?, Bool, Bool, Bool)!
    let task = session.downloadTask(with: URL(string: "${base}" + path)!)
    delegate.registerDownload(task: task, maxBytes: maxBytes, name: "file.txt") { result, response, error, tooLarge, redirectBlocked, tooManyRedirects in
        out = (result, response, error, tooLarge, redirectBlocked, tooManyRedirects)
        sem.signal()
    }
    task.resume()
    precondition(sem.wait(timeout: .now() + 5) == .success, "download timed out for \\(path)")
    return out
}

// 1. Normal 2xx download succeeds.
let ok = runDownload(path: "/ok", maxBytes: 1024)
precondition(!ok.3 && !ok.4 && !ok.5 && ok.2 == nil)
if case .success(let dict as [String: Any]) = ok.0 {
    precondition(dict["ok"] as? Bool == true && dict["body"] as? String == "hello-download")
} else {
    preconditionFailure("Expected success for /ok, got \\(String(describing: ok.0))")
}

// 2. Non-2xx refused download resolves refusedDownload even if maxBytes is tiny.
let refused = runDownload(path: "/refused", maxBytes: 4)
precondition(!refused.3 && !refused.4 && !refused.5 && refused.2 == nil)
if case .success(let dict as [String: Any]) = refused.0 {
    precondition(dict["ok"] as? Bool == false && dict["status"] as? Int == 404 && dict["body"] as? String == "not-found-body")
} else {
    preconditionFailure("Expected refusedDownload for /refused, got \\(String(describing: refused.0))")
}

// 3. Declared oversized response aborts with tooLarge.
let declaredBig = runDownload(path: "/too-large-declared", maxBytes: 1024)
precondition(declaredBig.3, "Expected tooLarge=true for /too-large-declared")

// 4. Chunked oversized response aborts mid-stream with tooLarge.
let chunkedBig = runDownload(path: "/too-large-chunked", maxBytes: 16 * 1024)
precondition(chunkedBig.3, "Expected tooLarge=true for /too-large-chunked")

// 5. Redirect loop sets tooManyRedirects=true.
let loop = runDownload(path: "/loop", maxBytes: 1024)
precondition(loop.5, "Expected tooManyRedirects=true for /loop")

// 6. Non-http(s) redirect sets redirectBlocked=true.
let ftp = runDownload(path: "/ftp-redirect", maxBytes: 1024)
precondition(ftp.4, "Expected redirectBlocked=true for /ftp-redirect")

// 7. CraftDownloadSessionDelegate blocks HTTPS -> HTTP downgrades, non-loopback HTTP, >10 redirects, and strips cross-origin credentials.
let allowed: (URL) -> Bool = { url in
    guard let scheme = url.scheme?.lowercased() else { return false }
    if scheme == "https" { return url.host?.isEmpty == false }
    if scheme == "http" { return url.user == nil && url.password == nil && (url.host == "127.0.0.1" || url.host == "localhost") }
    return false
}
let appDelegate = CraftDownloadSessionDelegate(isAllowed: allowed)
let dummySession = URLSession(configuration: .ephemeral)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/a.pdf")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

// 7a. HTTPS -> HTTP (even loopback) is blocked as downgrade.
let downTask = dummySession.dataTask(with: URL(string: "https://api.example.test/a.pdf")!)
var downOut: URLRequest? = URLRequest(url: URL(string: "http://127.0.0.1/a.pdf")!)
appDelegate.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: downOut!) { downOut = $0 }
precondition(downOut == nil && appDelegate.redirectError == "Blocked or invalid redirect target")

// 7b. Cross-origin HTTPS redirect strips Authorization, Cookie, Proxy-Authorization.
let appDelegate2 = CraftDownloadSessionDelegate(isAllowed: allowed)
var crossReq = URLRequest(url: URL(string: "https://cdn.other.test/a.pdf")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("keep", forHTTPHeaderField: "X-Trace")
var crossOut: URLRequest?
appDelegate2.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossOut = $0 }
precondition(crossOut != nil)
precondition(crossOut?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "X-Trace") == "keep")

// 7c. Non-loopback HTTP redirect from loopback HTTP is blocked.
let appDelegate3 = CraftDownloadSessionDelegate(isAllowed: allowed)
let loopbackResp = HTTPURLResponse(url: URL(string: "http://127.0.0.1/a.pdf")!, statusCode: 302, httpVersion: nil, headerFields: nil)!
var remoteHttp: URLRequest? = URLRequest(url: URL(string: "http://evil.example.test/a.pdf")!)
appDelegate3.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: loopbackResp, newRequest: remoteHttp!) { remoteHttp = $0 }
precondition(remoteHttp == nil && appDelegate3.redirectError == "Blocked or invalid redirect target")

// 7d. Exceeding 10 hops sets Too many redirects.
let appDelegate4 = CraftDownloadSessionDelegate(isAllowed: allowed)
let sameReq = URLRequest(url: URL(string: "https://api.example.test/next.pdf")!)
for _ in 1...CraftDownloadSessionDelegate.maxRedirects {
    var out: URLRequest?
    appDelegate4.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { out = $0 }
    precondition(out != nil)
}
var eleventh: URLRequest? = sameReq
appDelegate4.urlSession(dummySession, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { eleventh = $0 }
precondition(eleventh == nil && appDelegate4.redirectError == "Too many redirects")

// 8. Live CraftDownloadSessionDelegate download: atomic overwrite over existing file and mid-stream RESPONSE_TOO_LARGE abort leaving existing file intact.
func runAppDownload(path: String, maxBytes: Int64, destination: URL) -> Result<String, CraftDownloadSessionDelegate.Failure> {
    let sem = DispatchSemaphore(value: 0)
    var outcome: Result<String, CraftDownloadSessionDelegate.Failure>!
    let appDel = CraftDownloadSessionDelegate(isAllowed: allowed, maxBytes: maxBytes, destinationURL: destination) { result in
        outcome = result
        sem.signal()
    }
    let appSession = URLSession(configuration: .ephemeral, delegate: appDel, delegateQueue: nil)
    let task = appSession.downloadTask(with: URL(string: "${base}" + path)!)
    task.resume()
    appSession.finishTasksAndInvalidate()
    precondition(sem.wait(timeout: .now() + 5) == .success, "app download timed out for \\(path)")
    return outcome
}

let destFile = URL(fileURLWithPath: "${dir}/downloaded.txt")
try! Data("prior-content".utf8).write(to: destFile)
let appOk = runAppDownload(path: "/ok", maxBytes: 1024, destination: destFile)
guard case .success(let saved) = appOk, saved == destFile.path else {
    preconditionFailure("Expected atomic overwrite success, got \\(appOk)")
}
precondition((try? String(contentsOf: destFile, encoding: .utf8)) == "hello-download")

let appOversized = runAppDownload(path: "/too-large-chunked", maxBytes: 16 * 1024, destination: destFile)
guard case .failure(let bigErr) = appOversized, bigErr.code == "RESPONSE_TOO_LARGE" else {
    preconditionFailure("Expected RESPONSE_TOO_LARGE, got \\(appOversized)")
}
precondition((try? String(contentsOf: destFile, encoding: .utf8)) == "hello-download", "Failed oversized download must leave prior file intact")

let app404 = runAppDownload(path: "/refused", maxBytes: 1024, destination: destFile)
guard case .failure(let err404) = app404, err404.code == "NETWORK_ERROR" else {
    preconditionFailure("Expected NETWORK_ERROR for 404, got \\(app404)")
}

print("PASS CraftNativeFetchDelegate & CraftDownloadSessionDelegate security")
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
      expect(stdout.trim()).toBe('PASS CraftNativeFetchDelegate & CraftDownloadSessionDelegate security')
      expect(oversizedBytesSent).toBeLessThan(20 * 8 * 1024)
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
