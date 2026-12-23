import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runKotlinFixture } from './testing'

const shellTemplate = readFileSync(join(import.meta.dir, '../templates/CraftNativeShell.kt.template'), 'utf8')

function extractResumableDownloadClass(): string {
  const match = shellTemplate.match(/internal class CraftResumableDownload[\s\S]*?\n\}/)
  expect(match?.[0]).toBeTruthy()
  return match![0]
}

describe('Android CraftNativeMedia and CraftResumableDownload security', () => {
  it('validates media.keep HTTP headers and disables background retries on redirect policy failures', () => {
    const keepStart = shellTemplate.indexOf('fun keep(context: Context, source: String, headers: JSONObject')
    const keepEnd = shellTemplate.indexOf('private fun queued(', keepStart)
    expect(keepStart).toBeGreaterThan(0)
    expect(keepEnd).toBeGreaterThan(keepStart)
    const keepBody = shellTemplate.slice(keepStart, keepEnd)
    expect(keepBody).toContain('media.keep header values must be strings')
    expect(keepBody).toContain('Invalid HTTP header name')
    expect(keepBody).toContain('Invalid HTTP header value')

    expect(shellTemplate).toContain('val redirectPolicyError = error is java.io.IOException &&')
    expect(shellTemplate).toContain('error.message == "Too many redirects" || error.message == "Blocked or invalid redirect target"')
  })

  it('strips cross-origin credentials, preserves same-origin credentials, blocks downgrades/non-http schemes, and enforces 10-hop redirect cap on JVM', async () => {
    const downloadClass = extractResumableDownloadClass()
    await runKotlinFixture(`
import com.sun.net.httpserver.HttpServer
import java.io.ByteArrayInputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

${downloadClass}

private fun expectIoFailure(expected: String, label: String, block: () -> Unit) {
    try {
        block()
        error("\$label: expected IOException('\$expected') but succeeded")
    } catch (error: IOException) {
        check(error.message == expected) { "\$label: expected '\$expected', got '\${error.message}'" }
    }
}

fun main() {
    val observed = ConcurrentHashMap<String, Map<String, String>>()
    val body = "media-payload-bytes".toByteArray(Charsets.UTF_8)

    val serverB = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    serverB.createContext("/target") { ex ->
        val seen = linkedMapOf<String, String>()
        for (name in listOf("Authorization", "Cookie", "Proxy-Authorization", "X-Trace")) {
            ex.requestHeaders.getFirst(name)?.let { seen[name] = it }
        }
        observed["cross"] = seen
        ex.sendResponseHeaders(200, body.size.toLong())
        ex.responseBody.use { it.write(body) }
    }
    serverB.start()

    val serverA = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    serverA.createContext("/same-start") { ex ->
        ex.responseHeaders.add("Location", "/same-target")
        ex.sendResponseHeaders(302, -1)
        ex.close()
    }
    serverA.createContext("/same-target") { ex ->
        val seen = linkedMapOf<String, String>()
        for (name in listOf("Authorization", "Cookie", "Proxy-Authorization", "X-Trace")) {
            ex.requestHeaders.getFirst(name)?.let { seen[name] = it }
        }
        observed["same"] = seen
        ex.sendResponseHeaders(200, body.size.toLong())
        ex.responseBody.use { it.write(body) }
    }
    serverA.createContext("/cross-start") { ex ->
        ex.responseHeaders.add("Location", "http://127.0.0.1:\${serverB.address.port}/target")
        ex.sendResponseHeaders(302, -1)
        ex.close()
    }
    serverA.createContext("/loop") { ex ->
        ex.responseHeaders.add("Location", "/loop")
        ex.sendResponseHeaders(302, -1)
        ex.close()
    }
    serverA.createContext("/file-redirect") { ex ->
        ex.responseHeaders.add("Location", "file:///etc/passwd")
        ex.sendResponseHeaders(302, -1)
        ex.close()
    }
    serverA.start()

    val tempDir = File(System.getProperty("java.io.tmpdir"), "craft-resumable-sec-\${System.nanoTime()}").apply { mkdirs() }
    try {
        val baseA = "http://127.0.0.1:\${serverA.address.port}"
        val headers = mapOf(
            "Authorization" to "Bearer secret",
            "Cookie" to "sid=abc",
            "Proxy-Authorization" to "Basic proxy",
            "X-Trace" to "keep-me",
        )

        // 1. Same-origin redirect preserves credentials.
        val samePart = File(tempDir, "same.part")
        val sameRes = CraftResumableDownload().fetch("\$baseA/same-start", headers, samePart) { false }
        check(sameRes == CraftResumableDownload.Fetched.Complete(body.size.toLong())) { "same-origin failed: \$sameRes" }
        val sameSeen = observed["same"] ?: error("same-origin target never hit")
        check(sameSeen["Authorization"] == "Bearer secret") { "Authorization missing on same-origin: \$sameSeen" }
        check(sameSeen["Cookie"] == "sid=abc") { "Cookie missing on same-origin: \$sameSeen" }
        check(sameSeen["X-Trace"] == "keep-me") { "X-Trace missing on same-origin: \$sameSeen" }

        // 1b. Verify Proxy-Authorization is preserved same-origin and stripped cross-origin at the request-property boundary
        // (JDK HttpURLConnection drops Proxy-Authorization on direct non-proxied sockets).
        val recordedHops = mutableListOf<Pair<String, Map<String, String>>>()
        val recordingDownload = CraftResumableDownload { raw ->
            val sent = linkedMapOf<String, String>()
            recordedHops += raw to sent
            object : HttpURLConnection(URL(raw)) {
                override fun setRequestProperty(key: String?, value: String?) {
                    if (key != null && value != null) sent[key] = value
                }
                override fun connect() {}
                override fun disconnect() {}
                override fun usingProxy(): Boolean = false
                override fun getResponseCode(): Int = when (raw) {
                    "https://api.example.test/start" -> 302
                    "https://api.example.test:443/same" -> 302
                    else -> 200
                }
                override fun getHeaderField(name: String?): String? = when {
                    name.equals("Location", ignoreCase = true) && raw == "https://api.example.test/start" -> "https://api.example.test:443/same"
                    name.equals("Location", ignoreCase = true) && raw == "https://api.example.test:443/same" -> "https://cdn.other.test/final"
                    else -> null
                }
                override fun getContentLengthLong(): Long = body.size.toLong()
                override fun getInputStream(): InputStream = ByteArrayInputStream(body)
            }
        }
        val recRes = recordingDownload.fetch("https://api.example.test/start", headers, File(tempDir, "rec.part")) { false }
        check(recRes == CraftResumableDownload.Fetched.Complete(body.size.toLong())) { "recording redirect failed: \$recRes" }
        check(recordedHops.size == 3) { "expected 3 hops, got \${recordedHops.size}" }
        check(recordedHops[1].second["Proxy-Authorization"] == "Basic proxy") { "same-origin Proxy-Authorization dropped: \${recordedHops[1]}" }
        check(recordedHops[2].second["Authorization"] == null) { "cross-origin Authorization leaked: \${recordedHops[2]}" }
        check(recordedHops[2].second["Cookie"] == null) { "cross-origin Cookie leaked: \${recordedHops[2]}" }
        check(recordedHops[2].second["Proxy-Authorization"] == null) { "cross-origin Proxy-Authorization leaked: \${recordedHops[2]}" }
        check(recordedHops[2].second["X-Trace"] == "keep-me") { "cross-origin X-Trace dropped: \${recordedHops[2]}" }

        // 2. Cross-origin redirect strips Authorization, Cookie, Proxy-Authorization while keeping X-Trace.
        val crossPart = File(tempDir, "cross.part")
        val crossRes = CraftResumableDownload().fetch("\$baseA/cross-start", headers, crossPart) { false }
        check(crossRes == CraftResumableDownload.Fetched.Complete(body.size.toLong())) { "cross-origin failed: \$crossRes" }
        val crossSeen = observed["cross"] ?: error("cross-origin target never hit")
        check(crossSeen["Authorization"] == null) { "Authorization leaked cross-origin: \$crossSeen" }
        check(crossSeen["Cookie"] == null) { "Cookie leaked cross-origin: \$crossSeen" }
        check(crossSeen["Proxy-Authorization"] == null) { "Proxy-Authorization leaked cross-origin: \$crossSeen" }
        check(crossSeen["X-Trace"] == "keep-me") { "X-Trace was dropped: \$crossSeen" }

        // 3. Redirect loop fails after MAX_REDIRECTS (10) hops.
        expectIoFailure("Too many redirects", "redirect loop") {
            CraftResumableDownload().fetch("\$baseA/loop", headers, File(tempDir, "loop.part")) { false }
        }

        // 4. Non-HTTP(S) redirect is blocked.
        expectIoFailure("Blocked or invalid redirect target", "file redirect") {
            CraftResumableDownload().fetch("\$baseA/file-redirect", headers, File(tempDir, "file.part")) { false }
        }

        // 5. HTTPS -> HTTP redirect downgrade is blocked via fake HttpURLConnection.
        val downgradeDownload = CraftResumableDownload { raw ->
            object : HttpURLConnection(URL(raw)) {
                override fun connect() {}
                override fun disconnect() {}
                override fun usingProxy(): Boolean = false
                override fun getResponseCode(): Int = 302
                override fun getHeaderField(name: String?): String? =
                    if (name.equals("Location", ignoreCase = true)) "http://api.example.test/plain.mp4" else null
                override fun getInputStream(): InputStream = ByteArrayInputStream(ByteArray(0))
            }
        }
        expectIoFailure("Blocked or invalid redirect target", "https downgrade") {
            downgradeDownload.fetch("https://api.example.test/video.mp4", headers, File(tempDir, "down.part")) { false }
        }

        // 6. Origin helper handles default ports and case-insensitive hosts.
        check(CraftResumableDownload.sameOrigin(URL("https://API.example.test/a"), URL("https://api.example.test:443/b")))
        check(!CraftResumableDownload.sameOrigin(URL("https://api.example.test/a"), URL("http://api.example.test/b")))
        check(!CraftResumableDownload.sameOrigin(URL("https://api.example.test/a"), URL("https://api.example.test:8443/b")))

        // 7. Stopping mid-transfer keeps the opened part file, and stopping during a redirect aborts before the next hop.
        val stoppedPart = File(tempDir, "stopped.part")
        val stoppedRes = CraftResumableDownload().fetch("\$baseA/same-target", emptyMap(), stoppedPart) { true }
        check(stoppedRes == CraftResumableDownload.Fetched.Stopped) { "stopped transfer returned \$stoppedRes" }
        check(stoppedPart.exists()) { "stopped transfer must keep its part file" }

        var redirectChecks = 0
        val stoppedRedirect = CraftResumableDownload().fetch("\$baseA/same-start", emptyMap(), File(tempDir, "redir-stop.part")) {
            redirectChecks += 1
            true
        }
        check(stoppedRedirect == CraftResumableDownload.Fetched.Stopped) { "stopped redirect returned \$stoppedRedirect" }
        check(redirectChecks == 1) { "expected redirect loop to abort at hop 1, checks=\$redirectChecks" }

        println("PASS CraftResumableDownload security")
    } finally {
        serverA.stop(0)
        serverB.stop(0)
        tempDir.deleteRecursively()
    }
}
`)
  }, 180_000)
})
