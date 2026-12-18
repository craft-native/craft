import { test } from 'bun:test'
import { runKotlinFixture } from './testing'

test('Android SVG parseDashArray, scalarKeyframe, and CraftNativeAnimationSpec/Keyframe execute accurately and sanitize hostile inputs (#664)', async () => {
  const template = await Bun.file(new URL('../templates/MainActivityNative.kt.template', import.meta.url)).text()

  const extractBlock = (anchor: string, endAnchor: string): string => {
    const start = template.indexOf(anchor)
    if (start < 0) throw new Error(`Missing template anchor: ${anchor}`)
    const end = template.indexOf(endAnchor, start)
    if (end < 0) throw new Error(`Missing template end anchor: ${endAnchor}`)
    return template.slice(start, end)
  }

  const svgCompanionHelpers = extractBlock(
    '        fun normalizeAnimateAttribute(raw: String?): String? = when (raw) {',
    '        /**\n         * The outline `elapsed` seconds into an `Animate`\'s repetitions,',
  )
  const keyframeAndSpec = extractBlock(
    'internal data class CraftNativeAnimationKeyframe(',
    '/**\n * Animates staying-view surface changes',
  )

  await runKotlinFixture(`
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

const val CRAFT_NATIVE_LAYOUT_LIMIT = 33_554_432f

class JSONArray(initial: List<Any?> = emptyList()) {
    private val items: MutableList<Any?> = initial.toMutableList()
    fun length(): Int = items.size
    fun opt(index: Int): Any? = items.getOrNull(index)
    fun optJSONObject(index: Int): JSONObject? = items.getOrNull(index) as? JSONObject
    fun put(value: Any?): JSONArray { items.add(value); return this }
}

class JSONObject(initial: Map<String, Any?> = emptyMap()) {
    private val values: MutableMap<String, Any?> = initial.toMutableMap()
    fun opt(name: String): Any? = values[name]
    fun has(name: String): Boolean = values.containsKey(name)
    fun isNull(name: String): Boolean = values[name] == null
    fun optJSONArray(name: String): JSONArray? = values[name] as? JSONArray
    fun put(name: String, value: Any?): JSONObject { values[name] = value; return this }
}

fun craftNativeNumber(value: Any?): Double? = when (value) {
    is Boolean, null -> null
    is Number -> value.toDouble().takeIf { it.isFinite() }
    is String -> value.trim().toDoubleOrNull()?.takeIf { it.isFinite() }
    else -> null
}

fun craftNativeOptionalString(value: Any?): String? = when (value) {
    null -> null
    is String -> value
    else -> value.toString()
}

object SvgHelpers {
${svgCompanionHelpers}
}

${keyframeAndSpec}

fun near(actual: Float?, expected: Float, tol: Float = 0.01f): Boolean =
    actual != null && abs(actual - expected) <= tol

fun main() {
    // 1. parseDashArray handles arrays, space/comma strings, "none", and hostile values.
    check(SvgHelpers.parseDashArray("24 12") == listOf(24f, 12f)) { "Space-separated dasharray failed" }
    check(SvgHelpers.parseDashArray("10, 5.5") == listOf(10f, 5.5f)) { "Comma-separated dasharray failed" }
    check(SvgHelpers.parseDashArray("none") == emptyList<Float>()) { "none dasharray failed" }
    check(SvgHelpers.parseDashArray(JSONArray(listOf(12, -4, true, Double.NaN, 6))) == listOf(12f, 6f)) { "Hostile dasharray filter failed" }

    // 2. scalarKeyframe handles stroke-dashoffset from/to, easeInOut, repeatCount, and fill=freeze.
    val dashProps = JSONObject(mapOf(
        "attributeName" to "stroke-dashoffset",
        "duration" to 2.0,
        "from" to 100,
        "to" to 0,
        "repeatCount" to 1,
        "fill" to "freeze",
        "easing" to "easeInOut",
    ))
    check(near(SvgHelpers.scalarKeyframe(dashProps, "strokeDashoffset", 0.0), 100f)) { "t=0 failed" }
    check(near(SvgHelpers.scalarKeyframe(dashProps, "strokeDashoffset", 1.0), 50f)) { "t=1 failed" }
    check(near(SvgHelpers.scalarKeyframe(dashProps, "strokeDashoffset", 0.5), 87.5f)) { "easeInOut t=0.5 failed" }
    check(near(SvgHelpers.scalarKeyframe(dashProps, "strokeDashoffset", 2.5), 0f)) { "fill=freeze failed" }
    val nonFrozen = JSONObject(mapOf(
        "attributeName" to "stroke-dashoffset",
        "duration" to 2.0,
        "from" to 100,
        "to" to 0,
        "repeatCount" to 1,
    ))
    check(SvgHelpers.scalarKeyframe(nonFrozen, "strokeDashoffset", 2.5) == null) { "Non-frozen completion must return null" }

    // 3. interpolateDashoffsetKeyframes handles custom times and clamping.
    check(near(SvgHelpers.interpolateDashoffsetKeyframes(listOf(100f, 20f, 0f), listOf(0f, 0.5f, 1f), 0.5f), 20f))
    check(near(SvgHelpers.interpolateDashoffsetKeyframes(listOf(100f, 20f, 0f), listOf(0f, 0.5f, 1f), 0.75f), 10f))

    // 4. CraftNativeAnimationSpec & Keyframe sanitize hostile values and cap stages at 32.
    val hostileFrames = JSONArray()
    for (i in 0 until 40) {
        hostileFrames.put(JSONObject(mapOf(
            "offset" to (if (i == 5) Double.NaN else i.toDouble() / 40.0),
            "scale" to (if (i == 0) true else 1.0),
            "rotate" to (if (i == 1) "0.5turn" else "45deg"),
            "opacity" to (if (i == 2) 5.0 else 0.8),
        )))
    }
    val hostileSpec = CraftNativeAnimationSpec.parse(JSONObject(mapOf(
        "duration" to Double.NaN,
        "bounce" to true,
        "curve" to "bogus",
        "testID" to "  heart  ",
        "keyframes" to hostileFrames,
    )))
    check(abs(hostileSpec.duration - 0.35) < 0.001) { "Hostile duration fallback failed" }
    check(abs(hostileSpec.bounce - 0.0) < 0.001) { "Hostile bounce fallback failed" }
    check(hostileSpec.curve == "spring") { "Hostile curve fallback failed" }
    check(hostileSpec.target == "heart") { "Target trimming failed" }
    check(hostileSpec.keyframes.size == 32) { "Keyframes cap at 32 failed: \${hostileSpec.keyframes.size}" }
    check(hostileSpec.keyframes[0].scale == null) { "Bool scale must be rejected" }
    check(near(hostileSpec.keyframes[1].rotate, 180f)) { "0.5turn angle conversion failed" }
    check(near(hostileSpec.keyframes[2].opacity, 1.0f)) { "Opacity clamp to 1.0 failed" }

    val normalized = CraftNativeAnimationKeyframe.normalizedTimes(listOf(0.2f, 0.8f, 0.5f, 0.9f))
    check(normalized == listOf(0f, 0.8f, 0.8f, 1f)) { "Monotonic keyTime normalization failed: \$normalized" }

    println("PASS Android SVG dasharray/scalarKeyframe and multi-stage animation keyframes")
}
`)
}, 60_000)
