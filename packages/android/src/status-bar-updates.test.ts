import { expect, test } from 'bun:test'
import { liftKotlinMember, runKotlinFixture } from './testing'

test('applies changed StatusBar props to the visible window without resetting unrelated updates', async () => {
  const template = await Bun.file(new URL('../templates/MainActivityNative.kt.template', import.meta.url)).text()
  const render = template.match(/"StatusBar" -> [^\n]+\.apply \{([\s\S]*?)\n            \}/)?.[1]
  const update = template.match(/    private fun updateStatusBarProps\(screen: Screen, props: JSONObject\) \{[\s\S]*?\n    \}/)?.[0] ?? ''
  if (!render) throw new Error('The shipped native StatusBar renderer is missing')
  await runKotlinFixture(`
class JSONObject(private val values: Map<String, Any?> = emptyMap()) {
    fun opt(name: String): Any? = values[name]
    fun has(name: String): Boolean = values.containsKey(name)
    fun isNull(name: String): Boolean = values[name] == null
}
class Screen {
    var statusBarStyle: String? = null
    var statusBarHidden: Boolean? = null
}
object View { const val GONE = 8 }
var visibility = 0
var visibleScreen: Screen? = null
val applied = mutableListOf<Pair<String?, Boolean?>>()
fun craftNativeOptionalString(value: Any?): String? = value as? String
fun craftNativeBoolean(value: Any?): Boolean = value == true
fun applyStatusBar(screen: Screen) {
    check(screen === visibleScreen)
    applied += screen.statusBarStyle to screen.statusBarHidden
}
${update}
fun renderStatusBar(screen: Screen, props: JSONObject) { ${render} }
fun main() {
    val screen = Screen()
    visibleScreen = screen
    // A full initial commit already applied the authored light-page style.
    screen.statusBarStyle = "dark-content"
    applyStatusBar(screen)
    renderStatusBar(screen, JSONObject(mapOf("barStyle" to "light-content")))
    check(applied.last() == ("light-content" to null)) { "Live dark appearance kept the previous icon contrast" }
    val count = applied.size
    renderStatusBar(screen, JSONObject(mapOf("barStyle" to "light-content")))
    check(applied.size == count) { "Unchanged props reset an imperative window appearance" }
    renderStatusBar(screen, JSONObject())
    check(applied.last() == (null to null)) { "Removing an authored override did not restore the default" }
    renderStatusBar(screen, JSONObject(mapOf("hidden" to true)))
    check(applied.last() == (null to true))
    renderStatusBar(screen, JSONObject(mapOf("hidden" to false)))
    check(applied.last() == (null to false))
    val beforeRetained = applied.size
    val retained = Screen()
    renderStatusBar(retained, JSONObject(mapOf("barStyle" to "dark-content", "hidden" to true)))
    check(retained.statusBarStyle == "dark-content" && retained.statusBarHidden == true)
    check(applied.size == beforeRetained) { "A retained screen changed the visible system bars" }
    println("PASS live StatusBar props, unchanged updates, override removal, visibility and retained isolation")
}
`)
}, 180_000)

test('syncs live device appearance and status bar contrast across coalesced Android 14 night-mode transitions (#670)', async () => {
  const template = await Bun.file(new URL('../templates/MainActivityNative.kt.template', import.meta.url)).text()
  const followingFn = template.match(/internal fun craftIsFollowingSystemNightMode\([\s\S]*?MODE_NIGHT_FOLLOW_SYSTEM\)/)?.[0]
  if (!followingFn) throw new Error('craftIsFollowingSystemNightMode is missing from MainActivityNative.kt.template')
  const syncFn = liftKotlinMember(template, 'fun syncFollowingSystemAppearance')
  expect(template).toContain('applicationContext.registerComponentCallbacks(systemAppearanceCallback)')
  expect(template).toContain('applicationContext.unregisterComponentCallbacks(systemAppearanceCallback)')
  expect(template).toContain('override fun onWindowFocusChanged(hasFocus: Boolean)')
  expect(template).toContain('visibleScreen?.let(::applyStatusBar) ?: applyDefaultStatusBar()')

  await runKotlinFixture(`
object AppCompatDelegate {
    const val MODE_NIGHT_FOLLOW_SYSTEM = -1
    const val MODE_NIGHT_NO = 1
    const val MODE_NIGHT_YES = 2
    const val MODE_NIGHT_UNSPECIFIED = -100
    var defaultMode = MODE_NIGHT_YES
    fun getDefaultNightMode(): Int = defaultMode
}
class Configuration(var uiMode: Int = 0) {
    constructor(other: Configuration) : this(other.uiMode)
    companion object {
        const val UI_MODE_NIGHT_MASK = 0x30
        const val UI_MODE_NIGHT_UNDEFINED = 0x00
        const val UI_MODE_NIGHT_NO = 0x10
        const val UI_MODE_NIGHT_YES = 0x20
    }
}
class Resources(var configuration: Configuration) {
    val displayMetrics = Any()
    fun updateConfiguration(config: Configuration, metrics: Any?) {
        configuration = Configuration(config)
    }
}
class AppContext(val resources: Resources)
class Delegate(private val host: Activity) {
    var localNightMode = AppCompatDelegate.MODE_NIGHT_UNSPECIFIED
    var effectiveNight = Configuration.UI_MODE_NIGHT_YES
    fun applyDayNight(): Boolean {
        val target = host.applicationContext.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        if (effectiveNight == target) return false
        effectiveNight = target
        val next = Configuration(host.resources.configuration)
        next.uiMode = target or (next.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv())
        host.resources.updateConfiguration(next, host.resources.displayMetrics)
        host.onConfigurationChanged(next)
        return true
    }
}
${followingFn}
class Activity {
    val applicationContext = AppContext(Resources(Configuration(Configuration.UI_MODE_NIGHT_NO)))
    // Activity launched while defaultNightMode == MODE_NIGHT_YES: resources start pinned to NIGHT_YES.
    val resources = Resources(Configuration(Configuration.UI_MODE_NIGHT_YES))
    val delegate = Delegate(this)
    var isDestroyed = false
    var isFinishing = false
    var configChangeDepth = 0
    var isAppearanceLightStatusBars = false
    var publishCount = 0

    fun onConfigurationChanged(newConfig: Configuration) {
        configChangeDepth++
        try {
            delegate.effectiveNight = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            if (configChangeDepth == 1) syncFollowingSystemAppearance()
        } finally {
            configChangeDepth--
        }
        if (configChangeDepth == 0) {
            publishCount++
            val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            isAppearanceLightStatusBars = !night
        }
    }

${syncFn}
    fun sync(config: Configuration = applicationContext.resources.configuration) = syncFollowingSystemAppearance(config)
}

fun main() {
    check(!craftIsFollowingSystemNightMode(AppCompatDelegate.MODE_NIGHT_UNSPECIFIED, AppCompatDelegate.MODE_NIGHT_YES))
    check(craftIsFollowingSystemNightMode(AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM, AppCompatDelegate.MODE_NIGHT_YES))
    check(craftIsFollowingSystemNightMode(AppCompatDelegate.MODE_NIGHT_UNSPECIFIED, AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM))
    check(!craftIsFollowingSystemNightMode(AppCompatDelegate.MODE_NIGHT_NO, AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM))

    val activity = Activity()
    // Explicit dark mode ignores system changes.
    activity.sync(Configuration(Configuration.UI_MODE_NIGHT_NO))
    check((activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES)

    // Switch to MODE_NIGHT_FOLLOW_SYSTEM and walk all three transitions: light -> dark -> light.
    activity.delegate.localNightMode = AppCompatDelegate.MODE_NIGHT_FOLLOW_SYSTEM
    for (dark in listOf(false, true, false)) {
        val target = if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
        activity.applicationContext.resources.configuration = Configuration(target)
        // Simulate ActivityThread skipping Activity.onConfigurationChanged on coalesced dark->light;
        // applicationContext ComponentCallbacks triggers sync().
        activity.sync(activity.applicationContext.resources.configuration)
        val appDark = (activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val lightIcons = !activity.isAppearanceLightStatusBars
        check(appDark == dark && lightIcons == dark) { "Failed transition dark=$dark: appDark=$appDark lightIcons=$lightIcons" }
    }

    // Even if ResourcesManager re-applies launch-time NIGHT_YES override while AppCompat cached NOTNIGHT,
    // sync() detects the divergence and restores readable dark icons for light mode.
    activity.resources.configuration = Configuration(Configuration.UI_MODE_NIGHT_YES)
    activity.isAppearanceLightStatusBars = false
    val before = activity.publishCount
    activity.sync(Configuration(Configuration.UI_MODE_NIGHT_NO))
    check((activity.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_NO)
    check(activity.isAppearanceLightStatusBars)
    check(activity.publishCount == before + 1) { "Expected single publishAppearance on fallback sync, got \${activity.publishCount - before}" }
    println("PASS Android 14 live device appearance sync and status bar contrast (#670)")
}
`)
}, 180_000)
