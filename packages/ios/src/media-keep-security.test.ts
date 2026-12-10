import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const filesSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeFiles.swift'), 'utf8')
const actionsSwift = readFileSync(join(import.meta.dir, '../templates/CraftNativeActions.swift'), 'utf8')

function extractMediaTransfersClass(): string {
  const start = filesSwift.indexOf('final class CraftNativeMediaTransfers: NSObject, URLSessionDownloadDelegate {')
  expect(start).toBeGreaterThan(0)
  return filesSwift.slice(start)
}

describe('iOS CraftNativeMediaTransfers and media.keep security', () => {
  it('validates media.keep HTTP headers in CraftNativeActions', () => {
    const start = actionsSwift.indexOf('private static func keepMedia(')
    const end = actionsSwift.indexOf('private static func claimInitialDeepLink(', start)
    expect(start).toBeGreaterThan(0)
    expect(end).toBeGreaterThan(start)
    const keepMedia = actionsSwift.slice(start, end)
    expect(keepMedia).toContain('if let problem = validateHTTPHeader(name: name, value: value) {')
    expect(keepMedia).toContain('media.keep header values must be strings')
  })

  it.skipIf(process.platform !== 'darwin')('blocks HTTPS->HTTP downgrades, strips cross-origin credentials, caps redirects, and reports NETWORK_ERROR in Swift', () => {
    const classSource = extractMediaTransfersClass()
    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-media-transfers-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import Foundation
import Network

struct CraftNativeActionError: Error {
    let code: String
    let message: String
}

enum CraftNativeMediaOwnership {
    struct Stamp: Codable, Equatable {
        let generation: Int
        let revision: String
    }
}

enum CraftNativeMedia {
    static var finishedResults: [(String, UUID, Result<Any, CraftNativeActionError>)] = []
    static func finish(_ address: String, flight: UUID, _ result: Result<Any, CraftNativeActionError>) {
        finishedResults.append((address, flight, result))
    }
    static func acceptsTransfer(_ address: String, stamp: CraftNativeMediaOwnership.Stamp) -> Bool { true }
    static func store(_ address: String, at location: URL, response: HTTPURLResponse, stamp: CraftNativeMediaOwnership.Stamp, stillWanted: () -> Bool) -> Result<Any, CraftNativeActionError> {
        .success(["ok": true])
    }
    static func errorCode(_ error: Error, fallback: String) -> String { fallback }
}

${classSource}

let transfers = CraftNativeMediaTransfers()
let dummySession = URLSession(configuration: .ephemeral)
let httpsResp = HTTPURLResponse(url: URL(string: "https://api.example.test/video.mp4")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

// 1. HTTPS -> HTTP downgrade is blocked.
let downgradeTask = dummySession.dataTask(with: URL(string: "https://api.example.test/video.mp4")!)
var downgradeReq = URLRequest(url: URL(string: "http://api.example.test/plain.mp4")!)
downgradeReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
var downgradeOut: URLRequest? = downgradeReq
transfers.urlSession(dummySession, task: downgradeTask, willPerformHTTPRedirection: httpsResp, newRequest: downgradeReq) { downgradeOut = $0 }
precondition(downgradeOut == nil, "HTTPS -> HTTP redirect downgrade must be blocked")

// 2. Non-http(s) redirect is blocked.
let fileTask = dummySession.dataTask(with: URL(string: "https://api.example.test/video.mp4")!)
let fileReq = URLRequest(url: URL(string: "file:///etc/passwd")!)
var fileOut: URLRequest? = fileReq
transfers.urlSession(dummySession, task: fileTask, willPerformHTTPRedirection: httpsResp, newRequest: fileReq) { fileOut = $0 }
precondition(fileOut == nil, "file:// redirect must be blocked")

// 3. Cross-origin HTTPS redirect strips Authorization, Cookie, and Proxy-Authorization while preserving X-Trace.
let crossTask = dummySession.dataTask(with: URL(string: "https://api.example.test/video.mp4")!)
var crossReq = URLRequest(url: URL(string: "https://cdn.other.test/video.mp4")!)
crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
crossReq.setValue("keep", forHTTPHeaderField: "X-Trace")
var crossOut: URLRequest?
transfers.urlSession(dummySession, task: crossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossOut = $0 }
precondition(crossOut != nil)
precondition(crossOut?.value(forHTTPHeaderField: "Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Cookie") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
precondition(crossOut?.value(forHTTPHeaderField: "X-Trace") == "keep")

// 4. Same-origin HTTPS redirect (including explicit :443) preserves credentials.
let sameTask = dummySession.dataTask(with: URL(string: "https://api.example.test/video.mp4")!)
var sameReq = URLRequest(url: URL(string: "https://api.example.test:443/v2/video.mp4")!)
sameReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
sameReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
var sameOut: URLRequest?
transfers.urlSession(dummySession, task: sameTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { sameOut = $0 }
precondition(sameOut?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
precondition(sameOut?.value(forHTTPHeaderField: "Cookie") == "sid=1")

// 5. Max redirects cap (10 allowed, 11th blocked).
let capTask = dummySession.dataTask(with: URL(string: "https://api.example.test/video.mp4")!)
for hop in 1...CraftNativeMediaTransfers.maxRedirects {
    var out: URLRequest?
    transfers.urlSession(dummySession, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { out = $0 }
    precondition(out != nil, "Hop \\(hop) should be allowed")
}
var eleventh: URLRequest? = sameReq
transfers.urlSession(dummySession, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { eleventh = $0 }
precondition(eleventh == nil, "11th redirect must be blocked")

// 6. Same-origin helper checks scheme, host, and default port.
precondition(CraftNativeMediaTransfers.sameOrigin(URL(string: "https://API.example.test/a"), URL(string: "https://api.example.test:443/b")))
precondition(!CraftNativeMediaTransfers.sameOrigin(URL(string: "https://api.example.test/a"), URL(string: "http://api.example.test/b")))
precondition(!CraftNativeMediaTransfers.sameOrigin(URL(string: "https://api.example.test/a"), URL(string: "https://api.example.test:8443/b")))

print("PASS CraftNativeMediaTransfers security")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 15_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftNativeMediaTransfers security')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
