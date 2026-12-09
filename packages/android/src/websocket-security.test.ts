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

    println("CraftNativeWebSockets RFC 6455 checks passed")
}
`)
}, 180_000)
