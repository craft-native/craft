import { expect, test } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { liftKotlinMember, runKotlinFixture } from './testing'

/**
 * #614: a streaming fetch sends each piece of the body as text as it
 * arrives, and the network splits bytes wherever it likes. A character cut
 * across two pieces must not reach the screen as two U+FFFD halves: the
 * bytes that only begin a character wait for the next piece, as on iOS
 * (CraftNativeEventStreams.decodeUTF8). The function under test is the
 * shipped one, lifted from the template.
 */
const capabilities = readFileSync(join(import.meta.dir, '../templates/CraftNativeCapabilities.kt.template'), 'utf8')

test('a character split across two pieces is sent whole, with the next piece', async () => {
  const streams = capabilities.slice(capabilities.indexOf('internal class CraftNativeEventStreams'))
  expect(streams.length, 'CraftNativeEventStreams must still be here to test').toBeGreaterThan(0)
  const decode = liftKotlinMember(streams, 'decodeUtf8')
  await runKotlinFixture(`
object Streams {
${decode}
}

fun pieces(text: String, cuts: List<Int>): List<String> {
    val bytes = text.toByteArray(Charsets.UTF_8)
    val out = mutableListOf<String>()
    var carry = ByteArray(0)
    var at = 0
    for (cut in cuts + bytes.size) {
        val (decoded, rest) = Streams.decodeUtf8(carry + bytes.copyOfRange(at, cut))
        carry = rest
        out += decoded
        at = cut
    }
    check(carry.isEmpty()) { "bytes were left over: " + carry.size }
    return out
}

fun main() {
    val frame = "data: café ☕ 🚚\\n\\n"
    val bytes = frame.toByteArray(Charsets.UTF_8)
    // Every place the network could cut it, one cut at a time.
    for (cut in 1 until bytes.size) {
        val sent = pieces(frame, listOf(cut))
        check(sent.joinToString("") == frame) { "cut at " + cut + " sent " + sent }
        check(sent.none { it.contains('\\uFFFD') }) { "cut at " + cut + " sent a broken character: " + sent }
    }
    // One byte at a time.
    check(pieces(frame, (1 until bytes.size).toList()).joinToString("") == frame) { "byte by byte lost text" }
    // Bytes that are not UTF-8 at all still read, as U+FFFD, and nothing is held back forever.
    val (bad, rest) = Streams.decodeUtf8(byteArrayOf(0x61, 0xFF.toByte(), 0x62))
    check(bad == "a\\uFFFDb" && rest.isEmpty()) { "invalid bytes read as " + bad }
    // The start of a four-byte character waits, whole, for the rest.
    val (head, held) = Streams.decodeUtf8("ok🚚".toByteArray(Charsets.UTF_8).copyOf(4))
    check(head == "ok" && held.size == 2) { "a cut emoji gave " + head + " and held " + held.size }
    println("event stream utf8 fixture passed")
}
`, [])
}, 300_000)
