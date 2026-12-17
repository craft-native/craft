import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runKotlinFixture } from './testing'

const crashKt = readFileSync(join(import.meta.dir, '../templates/CraftCrashReporter.kt.template'), 'utf8')

function extractCrashHttpObject(): string {
  const start = crashKt.indexOf('internal object CraftCrashReporterHttp {')
  const end = crashKt.indexOf('\nclass CraftCrashReporterInit', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)
  return crashKt.slice(start, end)
}

describe('Android CraftCrashReporterHttp transport security', () => {
  it('validates endpoint URLs and keys, refuses redirects, and always disconnects on JVM', async () => {
    const httpObject = extractCrashHttpObject()
    await runKotlinFixture(`
import com.sun.net.httpserver.HttpServer
import java.io.IOException
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.URL
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger

${httpObject}

fun main() {
    // 1. Key validation rejects blank, CR, LF, and NUL.
    check(CraftCrashReporterHttp.isValidKey("bughq_live_123"))
    check(!CraftCrashReporterHttp.isValidKey(""))
    check(!CraftCrashReporterHttp.isValidKey("   "))
    check(!CraftCrashReporterHttp.isValidKey("key\\r\\nX-Injected: 1"))
    check(!CraftCrashReporterHttp.isValidKey("key\\u0000null"))

    // 2. Endpoint validation allows HTTPS and loopback HTTP, rejects remote HTTP, file://, and userinfo.
    check(CraftCrashReporterHttp.validatedEndpointUrl(null, "errors")?.toString() == "https://bughq.org/errors")
    check(CraftCrashReporterHttp.validatedEndpointUrl("https://crash.example.test///", "sessions")?.toString() == "https://crash.example.test/sessions")
    check(CraftCrashReporterHttp.validatedEndpointUrl("http://10.0.2.2:8080", "errors")?.toString() == "http://10.0.2.2:8080/errors")
    check(CraftCrashReporterHttp.validatedEndpointUrl("http://evil.example.test", "errors") == null)
    check(CraftCrashReporterHttp.validatedEndpointUrl("file:///etc/passwd", "errors") == null)
    check(CraftCrashReporterHttp.validatedEndpointUrl("https://user:pass@bughq.org", "errors") == null)

    // 3. Real dual-origin POST to 307 redirect must NOT follow the redirect or leak X-BugHQ-Key.
    val leakHits = AtomicInteger(0)
    val serverB = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    serverB.createContext("/leaked") { ex ->
        leakHits.incrementAndGet()
        ex.sendResponseHeaders(200, -1)
        ex.close()
    }
    serverB.start()

    val serverA = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    serverA.createContext("/errors") { ex ->
        ex.requestBody.use { it.readBytes() }
        ex.responseHeaders.add("Location", "http://127.0.0.1:\${serverB.address.port}/leaked")
        ex.sendResponseHeaders(307, -1)
        ex.close()
    }
    serverA.start()

    try {
        val url = CraftCrashReporterHttp.validatedEndpointUrl("http://127.0.0.1:\${serverA.address.port}", "errors")!!
        val status = CraftCrashReporterHttp.post(url, "bughq_secret", "{}".toByteArray(Charsets.UTF_8))
        check(status == 307) { "Expected 307 without following redirect, got \$status" }
        check(leakHits.get() == 0) { "Redirect target should never receive X-BugHQ-Key, got \${leakHits.get()} hits" }
    } finally {
        serverA.stop(0)
        serverB.stop(0)
    }

    // 4. Connection is always disconnected in finally even if write throws.
    var disconnected = false
    var threw = false
    try {
        CraftCrashReporterHttp.post(URL("https://bughq.org/errors"), "bughq_secret", "{}".toByteArray(Charsets.UTF_8)) { target ->
            object : HttpURLConnection(target) {
                override fun connect() {}
                override fun disconnect() { disconnected = true }
                override fun usingProxy(): Boolean = false
                override fun getOutputStream(): OutputStream = throw IOException("simulated write failure")
            }
        }
    } catch (_: IOException) {
        threw = true
    }
    check(threw && disconnected) { "Expected IOException and disconnect() in finally" }

    println("PASS CraftCrashReporterHttp security")
}
`)
  }, 180_000)

  it('lazily starts HandlerThread, writes breadcrumbs/outbox atomically with .tmp cleanup, and iterates flush without recursion', () => {
    expect(crashKt).toContain('private val thread by lazy { HandlerThread("craft-crash-reporter").apply { start() } }')
    expect(crashKt).toContain('private val breadcrumbsDirty = java.util.concurrent.atomic.AtomicBoolean(false)')
    expect(crashKt).toContain('val temp = File(directory, "breadcrumbs.json.tmp")')
    expect(crashKt).toContain('if (!temp.renameTo(File(outbox, name))) {\n                temp.delete()')
    expect(crashKt).toContain('outbox.listFiles { file -> file.name.endsWith(".tmp") }?.forEach')
    expect(crashKt).toContain('handler.removeCallbacks(retryFlush)')
    expect(crashKt).toContain('for (candidate in candidates) {')
  })
})
