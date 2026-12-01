import { expect, test } from 'bun:test'
import { join } from 'node:path'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'
import { init } from './index'
import { liftKotlinMember, runKotlinFixture } from './testing'

test('both generated Android renderers include the shared navigation bar protection', async () => {
  const root = createTempDir('craft-system-bars-')
  try {
    for (const renderer of ['web', 'native'] as const) {
      const output = join(root, renderer)
      await init({ name: 'System bars', packageName: 'org.craft.systembars', output, config: { renderer } })
      const source = await Bun.file(join(output, 'app/src/main/java/org/craft/systembars/CraftSystemBars.kt')).text()
      expect(source).toContain('internal class CraftNavigationBarProtection')
    }
  }
  finally { removeTempDir(root) }
})

test('keeps WebView system bar glyphs readable in light and dark appearance', async () => {
  const activity = await Bun.file(new URL('../templates/MainActivity.kt.template', import.meta.url)).text()
  const shared = await Bun.file(new URL('../templates/CraftSystemBars.kt.template', import.meta.url)).text()
  expect(activity).toMatch(/setDecorFitsSystemWindows\(window, false\)\s+applySystemBarAppearance\(\)\s+setContentView/u)
  expect(activity).toContain('getInsets(WindowInsetsCompat.Type.tappableElement())')
  expect(activity).toContain('decor.overlay.add(navigationBarProtection)')
  expect(activity).toContain('ViewCompat.getRootWindowInsets(decor)')
  expect(activity).not.toContain('setOnApplyWindowInsetsListener')
  expect(shared).toContain('Resources.getSystem().configuration.uiMode')
  expect(shared).toContain('android.R.color.system_neutral1_900 else android.R.color.system_neutral1_50')
  const applySystemBarAppearance = liftKotlinMember(activity, 'fun applySystemBarAppearance')
  await runKotlinFixture(`
object Build { object VERSION { var SDK_INT = 34 } }
object R { object color { const val background = 1 } }
object Color {
    const val TRANSPARENT = 0
    fun luminance(color: Int): Float = if (color == 1) 0.96f else 0.03f
}
data class Insets(val left: Int, val right: Int, val bottom: Int) {
    companion object { val NONE = Insets(0, 0, 0) }
}
class NavigationBarProtection {
    var plate: Pair<Int, Insets>? = null
    fun update(color: Int, left: Int, right: Int, bottom: Int) {
        plate = color to Insets(left, right, bottom)
    }
}
class Window {
    var statusBarColor = 0
    var navigationBarColor = -1
    var isNavigationBarContrastEnforced = true
    val decorView = Any()
    val controller = InsetsController()
}
class InsetsController {
    var isAppearanceLightStatusBars = false
    var isAppearanceLightNavigationBars = false
}
object WindowCompat {
    fun getInsetsController(window: Window, view: Any): InsetsController {
        check(view === window.decorView)
        return window.controller
    }
}
fun craftNavigationButtonColor(activity: Activity) = activity.systemBackground
class Activity {
    var background = 1
    var systemBackground = 1
    val navigationBarProtection = NavigationBarProtection()
    val window = Window()
    fun getColor(resource: Int): Int {
        check(resource == R.color.background)
        return background
    }
${applySystemBarAppearance}
    fun apply(insets: Insets = Insets.NONE) = applySystemBarAppearance(insets)
}
fun main() {
    val activity = Activity()
    activity.apply()
    check(activity.window.controller.isAppearanceLightStatusBars)
    check(activity.window.controller.isAppearanceLightNavigationBars)
    check(activity.window.statusBarColor == 1 && activity.window.navigationBarColor == 1)
    activity.background = 2
    activity.apply()
    check(!activity.window.controller.isAppearanceLightStatusBars)
    check(!activity.window.controller.isAppearanceLightNavigationBars)
    check(activity.window.statusBarColor == 2 && activity.window.navigationBarColor == 2)

    Build.VERSION.SDK_INT = 35
    val edgeToEdge = Activity()
    edgeToEdge.apply(Insets.NONE)
    check(edgeToEdge.navigationBarProtection.plate == 1 to Insets.NONE)
    check(edgeToEdge.window.controller.isAppearanceLightStatusBars)
    check(edgeToEdge.window.statusBarColor == 0 && edgeToEdge.window.navigationBarColor == 0)
    check(!edgeToEdge.window.isNavigationBarContrastEnforced)

    // The app theme and the system navigation glyphs can use opposite appearances.
    edgeToEdge.systemBackground = 2
    edgeToEdge.apply(Insets(0, 0, 48))
    check(edgeToEdge.navigationBarProtection.plate == 2 to Insets(0, 0, 48))
    check(edgeToEdge.window.controller.isAppearanceLightStatusBars)
    check(!edgeToEdge.window.controller.isAppearanceLightNavigationBars)

    edgeToEdge.background = 2
    edgeToEdge.systemBackground = 1
    edgeToEdge.apply(Insets(24, 0, 0))
    check(edgeToEdge.navigationBarProtection.plate == 1 to Insets(24, 0, 0))
    check(!edgeToEdge.window.controller.isAppearanceLightStatusBars)
    check(edgeToEdge.window.controller.isAppearanceLightNavigationBars)
}
`)
}, 180_000)
