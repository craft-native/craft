import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const crashSwift = readFileSync(join(import.meta.dir, '../templates/CraftCrashReporter.swift'), 'utf8')

function extractDelegateSource(): string {
  const start = crashSwift.indexOf('final class CraftCrashReporterSessionDelegate: NSObject, URLSessionTaskDelegate {')
  const end = crashSwift.indexOf('\nfinal class CraftCrashReporter:', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return crashSwift.slice(start, end)
}

describe('iOS CraftCrashReporter transport security', () => {
  it.skipIf(process.platform !== 'darwin')('validates endpoint URLs and keys and refuses redirects so X-BugHQ-Key never leaks in Swift', async () => {
    const delegateSource = extractDelegateSource()

    let leakHits = 0
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/errors') {
          return new Response(null, {
            status: 307,
            headers: { Location: `http://127.0.0.1:${server.port}/leaked` },
          })
        }
        if (pathname === '/leaked') {
          leakHits += 1
          return new Response('leaked', { status: 200 })
        }
        return new Response('ok', { status: 200 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-crash-sec-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

${delegateSource}

// 1. Key validation rejects blank, CR, LF, and NUL.
precondition(CraftCrashReporterSessionDelegate.isValidKey("bughq_live_123"))
precondition(!CraftCrashReporterSessionDelegate.isValidKey(""))
precondition(!CraftCrashReporterSessionDelegate.isValidKey("   "))
precondition(!CraftCrashReporterSessionDelegate.isValidKey("key\\r\\nX-Injected: 1"))
precondition(!CraftCrashReporterSessionDelegate.isValidKey("key\\u{0000}null"))

// 2. Endpoint validation allows HTTPS and loopback HTTP, rejects remote HTTP, file://, and userinfo.
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: nil, endpoint: "errors")?.absoluteString == "https://bughq.org/errors")
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "https://crash.example.test///", endpoint: "sessions")?.absoluteString == "https://crash.example.test/sessions")
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "${base}", endpoint: "errors")?.absoluteString == "${base}/errors")
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "http://evil.example.test", endpoint: "errors") == nil)
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "file:///etc/passwd", endpoint: "errors") == nil)
precondition(CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "https://user:pass@bughq.org", endpoint: "errors") == nil)

// 3. Live POST with X-BugHQ-Key to 307 redirect must NOT follow the redirect.
let delegate = CraftCrashReporterSessionDelegate()
let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
var req = URLRequest(url: CraftCrashReporterSessionDelegate.validatedEndpointURL(host: "${base}", endpoint: "errors")!)
req.httpMethod = "POST"
req.setValue("application/json", forHTTPHeaderField: "Content-Type")
req.setValue("bughq_secret", forHTTPHeaderField: "X-BugHQ-Key")
req.httpBody = Data("{}".utf8)

let sem = DispatchSemaphore(value: 0)
var status = 0
session.dataTask(with: req) { _, response, error in
    precondition(error == nil, "Unexpected error: \\(String(describing: error))")
    status = (response as? HTTPURLResponse)?.statusCode ?? 0
    sem.signal()
}.resume()
precondition(sem.wait(timeout: .now() + 5) == .success)
precondition(status == 307, "Expected 307 without following redirect, got \\(status)")

print("PASS CraftCrashReporterSessionDelegate security")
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
      expect(stdout.trim()).toBe('PASS CraftCrashReporterSessionDelegate security')
      expect(leakHits).toBe(0)
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)

  it('iterates malformed outbox entries without recursion and deduplicates retry work items', () => {
    expect(crashSwift).toContain('private var retryWork: DispatchWorkItem?')
    expect(crashSwift).toContain('self.retryWork?.cancel()\n                    self.retryWork = nil')
    expect(crashSwift).toContain('for next in files {')
    expect(crashSwift).toContain('let work = DispatchWorkItem { [weak self] in')
  })
})
