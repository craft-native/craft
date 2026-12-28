import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { runKotlinFixture } from './testing'

test('CraftNativeWebSockets validates RFC 6455 accept keys, subprotocols, and close reason byte limits', async () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftNativeCapabilities.kt.template'), 'utf8')
  const start = source.indexOf('internal class CraftNativeWebSockets {')
  expect(start).toBeGreaterThan(0)
  const companionStart = source.indexOf('    private companion object {', start)
  const companionEnd = source.indexOf('\n    }\n', companionStart)
  expect(companionStart).toBeGreaterThan(start)
  expect(companionEnd).toBeGreaterThan(companionStart)
  const companionBody = source
    .slice(companionStart, companionEnd + '\n    }\n'.length)
    .replace('private companion object {', 'object WebSocketHelpers {')

  await runKotlinFixture(`
object Base64 {
    const val NO_WRAP = 2
    fun encodeToString(bytes: ByteArray, flags: Int): String =
        java.util.Base64.getEncoder().encodeToString(bytes)
}

${companionBody}

fun main() {
    // Official RFC 6455 section 1.3 handshake vector.
    val expected = WebSocketHelpers.expectedAccept("dGhlIHNhbXBsZSBub25jZQ==")
    check(expected == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") { "RFC 6455 accept mismatch: \$expected" }

    // Subprotocol token validation prevents CRLF header injection and delimiters.
    check(WebSocketHelpers.isValidSubprotocol("chat"))
    check(WebSocketHelpers.isValidSubprotocol("v1.craft+json"))
    check(!WebSocketHelpers.isValidSubprotocol(""))
    check(!WebSocketHelpers.isValidSubprotocol("chat\\r\\nX-Injected: yes"))
    check(!WebSocketHelpers.isValidSubprotocol("chat, superchat"))
    check(!WebSocketHelpers.isValidSubprotocol("bad space"))

    // Close frame reasons stay within RFC 6455's 123-byte limit without splitting multi-byte UTF-8.
    val ascii = "a".repeat(200)
    val cappedAscii = WebSocketHelpers.boundedCloseReason(ascii)
    check(cappedAscii.size == 123) { "expected 123 ASCII bytes, got \${cappedAscii.size}" }

    val emoji = "😀".repeat(40) // 4 bytes each = 160 bytes
    val cappedEmoji = WebSocketHelpers.boundedCloseReason(emoji)
    check(cappedEmoji.size == 120) { "expected 120 bytes (30 whole 4-byte codepoints), got \${cappedEmoji.size}" }
    check(String(cappedEmoji, Charsets.UTF_8) == "😀".repeat(30)) { "multi-byte UTF-8 was corrupted" }

    // A screen's own headers cannot replace the handshake's or start a second one.
    check(WebSocketHelpers.headerProblem("Authorization", "Bearer token") == null)
    for (name in listOf("Host", "connection", "Upgrade", "Sec-WebSocket-Key", "sec-websocket-accept", "Content-Length", "bad name", "bad:name", "")) {
        check(WebSocketHelpers.headerProblem(name, "value") != null) { "Accepted header \$name" }
    }
    for (value in listOf("one\\r\\nX-Injected: yes", "one\\nX-Injected: yes", "nul\\u0000", "caf\\u00e9")) {
        check(WebSocketHelpers.headerProblem("Authorization", value) != null) { "Accepted an unsafe header value" }
    }

    println("CraftNativeWebSockets RFC 6455 checks passed")
}
`)
}, 180_000)

test('CraftNativeWebSockets guards post-closeAll calls, defers send until handshake completes, and suppresses late open on early close', async () => {
  const source = readFileSync(join(import.meta.dir, '../templates/CraftNativeCapabilities.kt.template'), 'utf8')
  const start = source.indexOf('internal class CraftNativeWebSockets {')
  const end = source.indexOf('\n/**\n * Pure on-device OCR parser', start)
  expect(start).toBeGreaterThan(0)
  expect(end).toBeGreaterThan(start)

  const wsClass = source
    .slice(start, end)
    .replace(
      'private val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())',
      'private val mainHandler = ImmediateHandler()',
    )

  await runKotlinFixture(`
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

object Base64 {
    const val NO_WRAP = 2
    fun encodeToString(bytes: ByteArray, flags: Int): String =
        java.util.Base64.getEncoder().encodeToString(bytes)
}

class ImmediateHandler {
    fun post(action: () -> Unit): Boolean {
        action()
        return true
    }
}

data class CraftNativeCapabilityResult(
    val data: Any? = null,
    val code: String? = null,
    val message: String? = null,
)

class JSONObject {
    private val map = LinkedHashMap<String, Any?>()
    fun put(key: String, value: Any?): JSONObject {
        map[key] = value
        return this
    }
    fun opt(key: String): Any? = map[key]
    fun keys(): Iterator<String> = map.keys.iterator()
    fun optString(key: String, fallback: String = ""): String = map[key]?.toString() ?: fallback
    fun optInt(key: String, fallback: Int = 0): Int = (map[key] as? Number)?.toInt() ?: fallback
    fun optJSONArray(key: String): JSONArray? = map[key] as? JSONArray
    companion object { val NULL = Any() }
}

class JSONArray(private val items: MutableList<Any?> = mutableListOf()) {
    fun put(value: Any?): JSONArray {
        items.add(value)
        return this
    }
    fun length(): Int = items.size
    fun opt(index: Int): Any? = items.getOrNull(index)
    fun optJSONObject(index: Int): JSONObject? = items.getOrNull(index) as? JSONObject
    fun optString(index: Int, fallback: String = ""): String = items.getOrNull(index)?.toString() ?: fallback
    fun optInt(index: Int, fallback: Int = 0): Int = (items.getOrNull(index) as? Number)?.toInt() ?: fallback
}

${wsClass}

private fun readClientTextFrame(input: java.io.InputStream): String {
    val b0 = input.read()
    val b1 = input.read()
    check(b0 >= 0 && b1 >= 0) { "Unexpected EOF reading client frame header" }
    val masked = (b1 and 0x80) != 0
    check(masked) { "Client frame must be masked per RFC 6455" }
    val len = b1 and 0x7F
    check(len < 126) { "Unexpected frame length \$len" }
    val mask = ByteArray(4)
    var got = 0
    while (got < 4) {
        val n = input.read(mask, got, 4 - got)
        check(n > 0) { "EOF reading mask" }
        got += n
    }
    val payload = ByteArray(len)
    got = 0
    while (got < len) {
        val n = input.read(payload, got, len - got)
        check(n > 0) { "EOF reading payload" }
        got += n
    }
    for (i in payload.indices) payload[i] = (payload[i].toInt() xor mask[i and 3].toInt()).toByte()
    return String(payload, Charsets.UTF_8)
}

private fun writeServerTextFrame(output: java.io.OutputStream, text: String) {
    val bytes = text.toByteArray(Charsets.UTF_8)
    output.write(0x81)
    output.write(bytes.size)
    output.write(bytes)
    output.flush()
}

private fun acceptKey(wsKey: String): String {
    val digest = java.security.MessageDigest.getInstance("SHA-1")
        .digest((wsKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").toByteArray(Charsets.US_ASCII))
    return java.util.Base64.getEncoder().encodeToString(digest)
}

fun main() {
    val server = ServerSocket(0, 10, InetAddress.getByName("127.0.0.1"))
    val port = server.localPort
    val ws1HandshakeSeen = CountDownLatch(1)
    val ws1AllowUpgrade = CountDownLatch(1)
    val ws1ServerEchoed = CountDownLatch(1)
    val ws2HandshakeSeen = CountDownLatch(1)
    val ws2AllowUpgrade = CountDownLatch(1)
    var ws1ClientText: String? = null
    var ws1Authorization: String? = null

    val serverThread = Thread {
        // Connection 1: normal handshake (paused) + echo
        val s1 = server.accept()
        Thread {
            s1.use { sock ->
                val reader = java.io.BufferedReader(java.io.InputStreamReader(sock.getInputStream(), Charsets.ISO_8859_1))
                var key = ""
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isEmpty()) break
                    if (line.startsWith("Sec-WebSocket-Key:", ignoreCase = true)) {
                        key = line.substringAfter(':').trim()
                    }
                    if (line.startsWith("Authorization:", ignoreCase = true)) {
                        ws1Authorization = line.substringAfter(':').trim()
                    }
                }
                ws1HandshakeSeen.countDown()
                ws1AllowUpgrade.await(5, TimeUnit.SECONDS)
                val response = "HTTP/1.1 101 Switching Protocols\\r\\nUpgrade: websocket\\r\\nConnection: Upgrade\\r\\nSec-WebSocket-Accept: \${acceptKey(key)}\\r\\nSec-WebSocket-Protocol: chat\\r\\n\\r\\n"
                sock.getOutputStream().write(response.toByteArray(Charsets.US_ASCII))
                sock.getOutputStream().flush()
                ws1ClientText = readClientTextFrame(sock.getInputStream())
                writeServerTextFrame(sock.getOutputStream(), "world craft")
                ws1ServerEchoed.countDown()
                // Hold open until client closeAll() tears down the socket.
                runCatching { sock.getInputStream().read() }
            }
        }.start()

        // Connection 2: client closes during handshake before HTTP 101 arrives.
        val s2 = server.accept()
        Thread {
            s2.use { sock ->
                val reader = java.io.BufferedReader(java.io.InputStreamReader(sock.getInputStream(), Charsets.ISO_8859_1))
                var key = ""
                while (true) {
                    val line = reader.readLine() ?: break
                    if (line.isEmpty()) break
                    if (line.startsWith("Sec-WebSocket-Key:", ignoreCase = true)) {
                        key = line.substringAfter(':').trim()
                    }
                }
                ws2HandshakeSeen.countDown()
                ws2AllowUpgrade.await(5, TimeUnit.SECONDS)
                runCatching {
                    val response = "HTTP/1.1 101 Switching Protocols\\r\\nUpgrade: websocket\\r\\nConnection: Upgrade\\r\\nSec-WebSocket-Accept: \${acceptKey(key)}\\r\\n\\r\\n"
                    sock.getOutputStream().write(response.toByteArray(Charsets.US_ASCII))
                    sock.getOutputStream().flush()
                }
            }
        }.start()
    }
    serverThread.isDaemon = true
    serverThread.start()

    try {
        val ws = CraftNativeWebSockets()
        val events = CopyOnWriteArrayList<JSONObject>()
        val ws1OpenLatch = CountDownLatch(1)
        val ws1MessageLatch = CountDownLatch(1)
        ws.emit = { payload ->
            events.add(payload)
            if (payload.optString("id") == "ws-1" && payload.optString("event") == "open") ws1OpenLatch.countDown()
            if (payload.optString("id") == "ws-1" && payload.optString("event") == "message") ws1MessageLatch.countDown()
        }

        // Open ws-1 and verify send() is rejected before HTTP 101 completes.
        var openRes: CraftNativeCapabilityResult? = null
        ws.open(
            JSONArray().put(
                JSONObject()
                    .put("id", "ws-1")
                    .put("url", "ws://127.0.0.1:\$port/chat")
                    .put("protocols", JSONArray().put("chat"))
                    .put("headers", JSONObject().put("Authorization", "Bearer craft")),
            ),
        ) { openRes = it }
        check(openRes?.data == true) { "Expected ws-1 open ack, got \$openRes" }
        check(ws1HandshakeSeen.await(5, TimeUnit.SECONDS)) { "Server did not receive ws-1 handshake" }

        check(ws1Authorization == "Bearer craft") { "Expected the screen's header, got \$ws1Authorization" }

        for (headers in listOf<Any>("Bearer craft", JSONObject().put("Host", "other.example"), JSONObject().put("X-Count", 1))) {
            var refused: CraftNativeCapabilityResult? = null
            ws.open(JSONArray().put(JSONObject().put("id", "ws-bad").put("url", "ws://127.0.0.1:\$port/bad").put("headers", headers))) { refused = it }
            check(refused?.code == "INVALID_ARGUMENT") { "Expected INVALID_ARGUMENT, got \$refused" }
        }

        var earlySendRes: CraftNativeCapabilityResult? = null
        ws.send(JSONArray().put("ws-1").put("too-early")) { earlySendRes = it }
        check(earlySendRes?.code == "UNAVAILABLE") { "Expected UNAVAILABLE during handshake, got \$earlySendRes" }

        // Release HTTP 101 and verify open + bidirectional message exchange.
        ws1AllowUpgrade.countDown()
        check(ws1OpenLatch.await(5, TimeUnit.SECONDS)) { "ws-1 never received open event" }
        val openEvent = events.first { it.optString("id") == "ws-1" && it.optString("event") == "open" }
        check(openEvent.optString("protocol") == "chat") { "Expected protocol chat, got \${openEvent.optString("protocol")}" }

        val sendLatch = CountDownLatch(1)
        var sendRes: CraftNativeCapabilityResult? = null
        ws.send(JSONArray().put("ws-1").put("hello craft")) {
            sendRes = it
            sendLatch.countDown()
        }
        check(sendLatch.await(5, TimeUnit.SECONDS)) { "ws-1 send did not complete" }
        check(sendRes?.data == true) { "Expected ws-1 send success, got \$sendRes" }
        check(ws1ServerEchoed.await(5, TimeUnit.SECONDS)) { "Server did not echo ws-1 message" }
        check(ws1ClientText == "hello craft") { "Expected server to read 'hello craft', got '\$ws1ClientText'" }
        check(ws1MessageLatch.await(5, TimeUnit.SECONDS)) { "ws-1 did not receive echoed message" }
        val msgEvent = events.first { it.optString("id") == "ws-1" && it.optString("event") == "message" }
        check(msgEvent.optString("data") == "world craft") { "Unexpected echoed data: \${msgEvent.optString("data")}" }

        // Open ws-2, close it during handshake, and verify no open event is emitted.
        var open2Res: CraftNativeCapabilityResult? = null
        ws.open(
            JSONArray().put(
                JSONObject()
                    .put("id", "ws-2")
                    .put("url", "ws://127.0.0.1:\$port/early"),
            ),
        ) { open2Res = it }
        check(open2Res?.data == true) { "Expected ws-2 open ack, got \$open2Res" }
        check(ws2HandshakeSeen.await(5, TimeUnit.SECONDS)) { "Server did not receive ws-2 handshake" }
        ws.close(JSONArray().put("ws-2").put(1000).put("cancelled-early"))
        ws2AllowUpgrade.countDown()
        Thread.sleep(150)
        check(events.none { it.optString("id") == "ws-2" && it.optString("event") == "open" }) {
            "ws-2 emitted open event after early close"
        }

        // closeAll() must be idempotent, clear emit, and prevent RejectedExecutionException on subsequent calls.
        ws.closeAll()
        ws.closeAll()
        check(ws.emit == null) { "closeAll() must clear emit callback" }
        val countAfterCloseAll = events.size

        var postOpenRes: CraftNativeCapabilityResult? = null
        ws.open(
            JSONArray().put(
                JSONObject()
                    .put("id", "ws-after")
                    .put("url", "ws://127.0.0.1:\$port/after"),
            ),
        ) { postOpenRes = it }
        check(postOpenRes?.code == "HOST_CLOSED") { "Expected HOST_CLOSED on open after closeAll, got \$postOpenRes" }

        var postSendRes: CraftNativeCapabilityResult? = null
        ws.send(JSONArray().put("ws-1").put("late")) { postSendRes = it }
        check(postSendRes?.code == "HOST_CLOSED") { "Expected HOST_CLOSED on send after closeAll, got \$postSendRes" }

        ws.close(JSONArray().put("ws-1").put(1000).put("late"))
        check(events.size == countAfterCloseAll) { "No events should emit after closeAll()" }

        println("CraftNativeWebSockets lifecycle checks passed")
    } finally {
        runCatching { server.close() }
    }
}
`)
}, 180_000)
