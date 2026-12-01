import { expect, test } from 'bun:test'
import { liftKotlinMember, runKotlinFixture } from './testing'

test('keeps WebView status icons readable against the configured shell background', async () => {
  const activity = await Bun.file(new URL('../templates/MainActivity.kt.template', import.meta.url)).text()
  expect(activity).toMatch(/setDecorFitsSystemWindows\(window, false\)\s+applyStatusBarAppearance\(\)\s+setContentView/u)
  const applyStatusBarAppearance = liftKotlinMember(activity, 'fun applyStatusBarAppearance')
  await runKotlinFixture(`
object Build { object VERSION { var SDK_INT = 34 } }
object R { object color { const val background = 1 } }
object Color {
    fun luminance(color: Int): Float = if (color == 1) 0.96f else 0.03f
}
class Window {
    var statusBarColor = 0
    val decorView = Any()
    val controller = InsetsController()
}
class InsetsController {
    var isAppearanceLightStatusBars = false
}
object WindowCompat {
    fun getInsetsController(window: Window, view: Any): InsetsController {
        check(view === window.decorView)
        return window.controller
    }
}
class Activity {
    var background = 1
    val window = Window()
    fun getColor(resource: Int): Int {
        check(resource == R.color.background)
        return background
    }
${applyStatusBarAppearance}
    fun apply() = applyStatusBarAppearance()
}
fun main() {
    val activity = Activity()
    activity.apply()
    check(activity.window.controller.isAppearanceLightStatusBars)
    check(activity.window.statusBarColor == 1)
    activity.background = 2
    activity.apply()
    check(!activity.window.controller.isAppearanceLightStatusBars)
    check(activity.window.statusBarColor == 2)
    Build.VERSION.SDK_INT = 35
    val edgeToEdge = Activity()
    edgeToEdge.apply()
    check(edgeToEdge.window.controller.isAppearanceLightStatusBars)
    check(edgeToEdge.window.statusBarColor == 0)
    edgeToEdge.background = 2
    edgeToEdge.apply()
    check(!edgeToEdge.window.controller.isAppearanceLightStatusBars)
    check(edgeToEdge.window.statusBarColor == 0)
}
`)
}, 180_000)
