import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runKotlinFixture } from './testing'

const nativeActivity = readFileSync(join(import.meta.dir, '../templates/MainActivityNative.kt.template'), 'utf8')

function extractImageHttpObject(): string {
  const start = nativeActivity.indexOf('internal object CraftNativeImageHttp {')
  expect(start).toBeGreaterThan(0)
  // The object alone: what follows it in the file needs Android to compile.
  const end = nativeActivity.indexOf('\n}\n', start)
  expect(end).toBeGreaterThan(start)
  return nativeActivity.slice(start, end + 3)
}

describe('Android CraftNativeImageHttp security and size bounds', () => {
  it('validates headers, bounds response size, blocks downgrades/loops, and strips cross-origin credentials on JVM', async () => {
    const objectSource = extractImageHttpObject()
    await runKotlinFixture(`
import com.sun.net.httpserver.HttpServer
import java.io.ByteArrayInputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.URL
import java.util.concurrent.ConcurrentHashMap

${objectSource}

fun main() {
    val observed = ConcurrentHashMap<String, Map<String, String>>()
    val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47)
    val oversized = ByteArray(48 * 1024) { 0x41 }

    val serverB = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
    serverB.createContext("/img.png") { ex ->
        val seen = linkedMapOf<String, String>()
        for (name in listOf("Authorization", "Cookie", "Proxy-Authorization", "X-Trace")) {
            ex.requestHeaders.getFirst(name)?.let { seen[name] = it }
        }
        observed["cross"] = seen
        ex.sendResponseHeaders(200, png.size.toLong())
        ex.responseBody.use { it.write(png) }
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
        for (name in listOf("Authorization", "Cookie", "X-Trace")) {
            ex.requestHeaders.getFirst(name)?.let { seen[name] = it }
        }
        observed["same"] = seen
        ex.sendResponseHeaders(200, png.size.toLong())
        ex.responseBody.use { it.write(png) }
    }
    serverA.createContext("/cross-start") { ex ->
        ex.responseHeaders.add("Location", "http://127.0.0.1:\${serverB.address.port}/img.png")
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
    serverA.createContext("/too-large") { ex ->
        ex.sendResponseHeaders(200, oversized.size.toLong())
        ex.responseBody.use { it.write(oversized) }
    }
    serverA.createContext("/too-large-chunked") { ex ->
        ex.sendResponseHeaders(200, 0)
        ex.responseBody.use { it.write(oversized) }
    }
    serverA.createContext("/missing") { ex ->
        ex.sendResponseHeaders(404, -1)
        ex.close()
    }
    serverA.start()

    try {
        val baseA = "http://127.0.0.1:\${serverA.address.port}"
        val headers = mapOf(
            "Authorization" to "Bearer secret",
            "Cookie" to "sid=abc",
            "Proxy-Authorization" to "Basic proxy",
            "X-Trace" to "keep-me",
        )

        // 1. Header validation rejects CRLF, NUL, and malformed names.
        check(CraftNativeImageHttp.fetch("\$baseA/same-target", mapOf("Bad Header" to "v")) == null)
        check(CraftNativeImageHttp.fetch("\$baseA/same-target", mapOf("X-Test" to "ok\\r\\nEvil: 1")) == null)
        check(CraftNativeImageHttp.fetch("\$baseA/same-target", mapOf("X-Test" to "ok\\u0000null")) == null)

        // 2. Same-origin redirect preserves credentials.
        val sameRes = CraftNativeImageHttp.fetch("\$baseA/same-start", headers)
        check(sameRes != null && sameRes.statusCode == 200 && sameRes.bytes.contentEquals(png))
        val sameSeen = observed["same"] ?: error("same-origin target never hit")
        check(sameSeen["Authorization"] == "Bearer secret")
        check(sameSeen["Cookie"] == "sid=abc")
        check(sameSeen["X-Trace"] == "keep-me")

        // 3. Cross-origin redirect strips Authorization, Cookie, Proxy-Authorization while preserving X-Trace.
        val crossRes = CraftNativeImageHttp.fetch("\$baseA/cross-start", headers)
        check(crossRes != null && crossRes.statusCode == 200 && crossRes.bytes.contentEquals(png))
        val crossSeen = observed["cross"] ?: error("cross-origin target never hit")
        check(crossSeen["Authorization"] == null)
        check(crossSeen["Cookie"] == null)
        check(crossSeen["Proxy-Authorization"] == null)
        check(crossSeen["X-Trace"] == "keep-me")

        // 4. Redirect loop & non-http(s) redirects return null.
        check(CraftNativeImageHttp.fetch("\$baseA/loop", headers) == null)
        check(CraftNativeImageHttp.fetch("\$baseA/file-redirect", headers) == null)

        // 5. Declared & chunked oversized responses return null.
        check(CraftNativeImageHttp.fetch("\$baseA/too-large", emptyMap(), maxBytes = 8 * 1024) == null)
        check(CraftNativeImageHttp.fetch("\$baseA/too-large-chunked", emptyMap(), maxBytes = 8 * 1024) == null)

        // 6. Non-2xx returns status code so caller can evict stale public cache entries.
        val missing = CraftNativeImageHttp.fetch("\$baseA/missing", emptyMap())
        check(missing != null && missing.statusCode == 404)

        // 7. HTTPS -> HTTP redirect downgrade is blocked, and Proxy-Authorization is stripped cross-origin at setRequestProperty boundary.
        val downgrade = CraftNativeImageHttp.fetch("https://api.example.test/a.png", headers) { raw ->
            object : HttpURLConnection(URL(raw)) {
                override fun connect() {}
                override fun disconnect() {}
                override fun usingProxy(): Boolean = false
                override fun getResponseCode(): Int = 302
                override fun getHeaderField(name: String?): String? =
                    if (name.equals("Location", ignoreCase = true)) "http://api.example.test/a.png" else null
                override fun getInputStream(): InputStream = ByteArrayInputStream(ByteArray(0))
            }
        }
        check(downgrade == null)

        val hops = mutableListOf<Map<String, String>>()
        val crossStub = CraftNativeImageHttp.fetch("https://api.example.test/start.png", headers) { raw ->
            val sent = linkedMapOf<String, String>()
            hops += sent
            object : HttpURLConnection(URL(raw)) {
                override fun setRequestProperty(key: String?, value: String?) {
                    if (key != null && value != null) sent[key] = value
                }
                override fun connect() {}
                override fun disconnect() {}
                override fun usingProxy(): Boolean = false
                override fun getResponseCode(): Int = if (raw.endsWith("/start.png")) 302 else 200
                override fun getHeaderField(name: String?): String? =
                    if (name.equals("Location", ignoreCase = true) && raw.endsWith("/start.png")) "https://cdn.other.test/end.png" else null
                override fun getContentLengthLong(): Long = png.size.toLong()
                override fun getInputStream(): InputStream = ByteArrayInputStream(png)
            }
        }
        check(crossStub != null && crossStub.statusCode == 200 && hops.size == 2)
        check(hops[0]["Proxy-Authorization"] == "Basic proxy")
        check(hops[1]["Authorization"] == null && hops[1]["Cookie"] == null && hops[1]["Proxy-Authorization"] == null)
        check(hops[1]["X-Trace"] == "keep-me")

        println("PASS CraftNativeImageHttp security")
    } finally {
        serverA.stop(0)
        serverB.stop(0)
    }
}
`)
  }, 180_000)
})
