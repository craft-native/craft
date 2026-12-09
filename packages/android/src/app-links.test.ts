import { expect, test } from 'bun:test'
import { runKotlinFixture } from './testing'

test('matches association path wildcards without treating regex syntax as patterns', async () => {
  const template = await Bun.file(new URL('../templates/CraftAppLinks.kt.template', import.meta.url)).text()
  const helper = template.match(/internal fun craftAppLinkPathMatches\([\s\S]*?\n\}/)?.[0]
  if (!helper) throw new Error('Craft Android App Link matcher is missing')
  const fixture = await Bun.file(new URL('./fixtures/app-links.kt', import.meta.url)).text()
  await runKotlinFixture(`${helper}\n${fixture}`)
}, 180_000)

test('describes hierarchical and opaque links with raw percent-encoded query and decoded first-value queryParams (#395)', async () => {
  const template = await Bun.file(new URL('../templates/CraftAppLinks.kt.template', import.meta.url)).text()
  const start = template.indexOf('    fun describe(uri: Uri): JSONObject {')
  expect(start).toBeGreaterThan(0)
  const end = template.indexOf('\n    }\n', start)
  expect(end).toBeGreaterThan(start)
  const describeFn = template.slice(start, end + '\n    }\n'.length)

  await runKotlinFixture(`
import java.net.URLDecoder
import java.nio.charset.StandardCharsets

class JSONObject {
    val map = linkedMapOf<String, Any>()
    fun put(key: String, value: Any): JSONObject {
        map[key] = value
        return this
    }
    fun getString(key: String): String = map[key] as String
    fun getJSONObject(key: String): JSONObject = map[key] as JSONObject
}

class Uri private constructor(
    private val raw: String,
    val scheme: String?,
    val isOpaque: Boolean,
    val encodedSchemeSpecificPart: String?,
    val host: String?,
    val path: String?,
    val encodedQuery: String?,
) {
    val query: String? get() = encodedQuery?.let { decode(it) }
    val queryParameterNames: Set<String>
        get() {
            if (isOpaque) throw UnsupportedOperationException("This isn't a hierarchical URI.")
            val q = encodedQuery ?: return emptySet()
            // Faithful to Android Uri: empty query "" returns a set containing "" when asked.
            if (q.isEmpty()) return linkedSetOf("")
            return q.split('&').mapTo(linkedSetOf()) { decode(it.substringBefore('=')) }
        }
    fun getQueryParameter(key: String): String? {
        if (isOpaque) throw UnsupportedOperationException("This isn't a hierarchical URI.")
        val q = encodedQuery ?: return null
        for (part in q.split('&')) {
            val name = decode(part.substringBefore('='))
            if (name == key) {
                return if ('=' in part) decode(part.substringAfter('=')) else ""
            }
        }
        return null
    }
    override fun toString(): String = raw

    companion object {
        fun decode(value: String): String = URLDecoder.decode(value.replace("+", "%2B"), StandardCharsets.UTF_8.name())
        fun parse(raw: String): Uri {
            val withoutFragment = raw.substringBefore('#')
            val colon = withoutFragment.indexOf(':')
            val scheme = if (colon > 0) withoutFragment.substring(0, colon) else null
            val ssp = if (colon > 0) withoutFragment.substring(colon + 1) else withoutFragment
            val opaque = scheme != null && !ssp.startsWith("/")
            if (opaque) {
                return Uri(raw, scheme, true, ssp, null, null, null)
            }
            val qIdx = ssp.indexOf('?')
            val beforeQ = if (qIdx >= 0) ssp.substring(0, qIdx) else ssp
            val encQuery = if (qIdx >= 0) ssp.substring(qIdx + 1) else null
            val (host, path) = if (beforeQ.startsWith("//")) {
                val afterSlashes = beforeQ.substring(2)
                val slash = afterSlashes.indexOf('/')
                if (slash >= 0) afterSlashes.substring(0, slash) to decode(afterSlashes.substring(slash))
                else afterSlashes to ""
            } else {
                null to decode(beforeQ)
            }
            return Uri(raw, scheme, false, ssp, host, path, encQuery)
        }
    }
}

object CraftAppLinks {
${describeFn}
}

fun paramsOf(obj: JSONObject): Map<String, String> =
    obj.getJSONObject("queryParams").map.mapValues { it.value as String }

fun main() {
    val encoded = CraftAppLinks.describe(Uri.parse("myapp://open?q=a%20b&q=c"))
    check(encoded.getString("query") == "q=a%20b&q=c") { "expected raw query, got \${encoded.getString("query")}" }
    check(paramsOf(encoded) == mapOf("q" to "a b")) { "expected first decoded value, got \${paramsOf(encoded)}" }

    val nested = CraftAppLinks.describe(Uri.parse("myapp://open?redirect=https%3A%2F%2Fa.com%2F%3Fx%3D1%26y%3D2&k=v"))
    check(nested.getString("query") == "redirect=https%3A%2F%2Fa.com%2F%3Fx%3D1%26y%3D2&k=v")
    check(paramsOf(nested) == mapOf("redirect" to "https://a.com/?x=1&y=2", "k" to "v"))

    val empty = CraftAppLinks.describe(Uri.parse("myapp://open?"))
    check(empty.getString("query") == "")
    check(paramsOf(empty).isEmpty()) { "trailing ? must not produce an empty parameter" }

    val opaque = CraftAppLinks.describe(Uri.parse("myapp:open?x=1&x=2&name=a%20b#top"))
    check(opaque.getString("scheme") == "myapp")
    check(opaque.getString("host") == "")
    check(opaque.getString("path") == "open")
    check(opaque.getString("query") == "x=1&x=2&name=a%20b") { "opaque query must stay percent-encoded: \${opaque.getString("query")}" }
    check(paramsOf(opaque) == mapOf("x" to "1", "name" to "a b"))

    val opaqueSpace = CraftAppLinks.describe(Uri.parse("myapp:a%20b?x=1"))
    check(opaqueSpace.getString("path") == "a b")
    check(opaqueSpace.getString("query") == "x=1")
    check(paramsOf(opaqueSpace) == mapOf("x" to "1"))

    println("Android CraftAppLinks.describe: passed")
}
`)
}, 180_000)
