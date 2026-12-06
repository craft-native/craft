import { afterAll, describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { init } from './index'
import { renderAndroidPromiseRuntime } from './promise-runtime'
import { createTempDir, removeAllTempDirs } from '../../typescript/src/temp-dir'

afterAll(removeAllTempDirs)

describe('Android WebView WebMessageListener channel isolation', () => {
  it('activates WebMessageListener gating on MainActivity and blocks privileged @JavascriptInterface calls when active', async () => {
    const output = createTempDir('craft-android-wml-')
    await init({
      name: 'WmlApp',
      packageName: 'dev.craft.wmlapp',
      output,
      runtimeDir: null,
      config: { enableSecureStorage: true, enableBiometric: true, enableLocalDatabase: true, enableFileDownload: true },
    })

    const activity = readFileSync(join(output, 'app/src/main/java/dev/craft/wmlapp/MainActivity.kt'), 'utf8')
    const bridge = readFileSync(join(output, 'app/src/main/java/dev/craft/wmlapp/CraftBridge.kt'), 'utf8')

    expect(activity).toContain('val webMessageSupported = WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)')
    expect(activity).toContain('craftBridge.setWebMessageListenerActive(webMessageSupported)')

    expect(bridge).toContain('private var webMessageListenerActive = false')
    expect(bridge).toContain('private val webMessageInvocationDepth = ThreadLocal.withInitial { 0 }')
    expect(bridge).toContain('fun setWebMessageListenerActive(active: Boolean)')
    expect(bridge).toContain('private fun requireMainFrameChannel(call: String): Boolean')
    expect(bridge).toContain('"secureGet" -> {')
    expect(bridge).toContain('resolveSecureStoreMessage(msg.optInt("id", 0), value)')

    for (const method of [
      'secureSet',
      'secureGet',
      'secureRemove',
      'secureClear',
      'authenticate',
      'biometricCredential',
      'registerPush',
      'pickFile',
      'downloadFile',
      'saveFile',
      'setSharedItem',
      'getSharedItem',
      'removeSharedItem',
      'dbExecute',
      'dbQuery',
      'setAuthPersistence',
      'checkAuthPersistence',
      'clearAuthPersistence',
    ]) {
      expect(bridge).toContain(`if (!requireMainFrameChannel("${method}"))`)
    }
  })

  it('routes privileged page-script calls through CraftAndroidMessage when WebMessageListener is present', async () => {
    const template = readFileSync(join(import.meta.dir, '../templates/CraftBridge.kt.template'), 'utf8')
    const opening = '        val script = """\n'
    const start = template.indexOf(opening)
    const end = template.indexOf('\n        """.trimIndent()', start)
    const script = template
      .slice(start + opening.length, end)
      .replace(/\{\{PROMISE_RUNTIME\}\}/g, () => renderAndroidPromiseRuntime('            '))
      .replace(/\{\{ENABLE_[A-Z_]+\}\}/g, 'true')
      .replace('${SpeechRecognizer.isRecognitionAvailable(activity)}', 'true')
      .replace('${isBiometricAvailable()}', 'true')
      .replace(/\$\{(?:[^{}]|\{[^{}]*\})*\}/g, 'false')

    const bridgeCalls: string[] = []
    const postedMessages: Record<string, unknown>[] = []
    const page: Record<string, any> = {
      addEventListener() {},
      removeEventListener() {},
      dispatchEvent() { return true },
      location: { href: 'https://appassets.androidplatform.net/index.html' },
      CraftAndroidMessage: {
        postMessage(raw: string) {
          postedMessages.push(JSON.parse(raw))
        },
      },
    }
    page.window = page
    const CraftAndroid = new Proxy({}, {
      get: (_, name: string) => () => {
        bridgeCalls.push(name)
        return null
      },
    })
    class CustomEvent {
      type: string
      detail: unknown
      constructor(type: string, options?: { detail?: unknown }) {
        this.type = type
        this.detail = options?.detail
      }
    }
    const quiet = { log() {}, warn() {}, error() {}, info() {}, debug() {} }
    const doc = { addEventListener() {}, removeEventListener() {}, visibilityState: 'visible', readyState: 'complete' }

    // eslint-disable-next-line no-new-func
    new Function('window', 'document', 'CraftAndroid', 'CustomEvent', 'console', script)(page, doc, CraftAndroid, CustomEvent, quiet)

    const getPromise = page.craft.secureStorage.get('session.token')
    const setPromise = page.craft.secureStorage.set('session.token', 'abc123')
    const clearPromise = page.craft.secureStorage.clear()
    void page.craft.authenticate('Unlock')
    void page.craft.registerPush()
    void page.craft.downloadFile('https://example.com/a.pdf', 'a.pdf')
    await new Promise(resolve => setTimeout(resolve, 10))

    // None of the privileged operations should invoke CraftAndroid directly
    expect(bridgeCalls).toEqual([])
    const actions = postedMessages.map(m => m.action)
    expect(actions).toContain('secureGet')
    expect(actions).toContain('secureSet')
    expect(actions).toContain('secureClear')
    expect(actions).toContain('authenticate')
    expect(actions).toContain('registerPush')
    expect(actions).toContain('downloadFile')

    const getMsg = postedMessages.find(m => m.action === 'secureGet')!
    const setMsg = postedMessages.find(m => m.action === 'secureSet')!
    const clearMsg = postedMessages.find(m => m.action === 'secureClear')!
    page.__craftSecureStoreResult(getMsg.id, { value: 'tok-xyz' })
    page.__craftSecureStoreResult(setMsg.id, { value: true })
    page.__craftSecureStoreResult(clearMsg.id, { value: true })

    expect(await getPromise).toBe('tok-xyz')
    expect(await setPromise).toBe(true)
    expect(await clearPromise).toBe(true)
  })
})

describe('Android 14+ LocationRecordingService foreground promotion and copy', () => {
  it('promotes foreground in onStartCommand after permission check with FOREGROUND_SERVICE_TYPE_LOCATION and configurable copy', async () => {
    const output = createTempDir('craft-android-loc-fg-')
    await init({
      name: 'RouteApp',
      packageName: 'dev.craft.routeapp',
      output,
      runtimeDir: null,
      config: { enableBackgroundLocation: true },
    })

    const service = readFileSync(join(output, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'), 'utf8')

    // onCreate must NOT call startForeground
    const onCreateBody = service.slice(service.indexOf('override fun onCreate()'), service.indexOf('private fun hasForegroundLocationPermission()'))
    expect(onCreateBody).not.toContain('startForeground(')

    // No hardcoded activity-specific copy
    expect(service).not.toContain('Recording your activity')

    // Foreground promotion happens via ServiceCompat with FOREGROUND_SERVICE_TYPE_LOCATION after permission check
    expect(service).toContain('private fun promoteForeground(intent: Intent?): Boolean')
    expect(service).toContain('if (!hasForegroundLocationPermission())')
    expect(service).toContain('ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION')
    expect(service).toContain('ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, type)')
    expect(service).toContain('catch (error: SecurityException)')
    expect(service).toContain('ForegroundServiceStartNotAllowedException')
    expect(service).toContain('packageManager.getLaunchIntentForPackage(packageName)')
    expect(service).toContain('setContentIntent(contentIntent)')
    expect(service).toContain('EXTRA_NOTIFICATION_TITLE')
    expect(service).toContain('EXTRA_NOTIFICATION_TEXT')
    expect(service).toContain('setNotificationCopy(context, notificationTitle, notificationText)')
  })
})

describe('Android 12+ MainActivityNative SplashScreen hold', () => {
  it('installs AndroidX SplashScreen, holds until first render with 2s failsafe, and includes core-splashscreen dependency', async () => {
    const nativeDir = createTempDir('craft-android-splash-hold-')
    await init({
      name: 'SplashHold',
      packageName: 'dev.craft.splashhold',
      output: nativeDir,
      runtimeDir: null,
      config: { renderer: 'native' },
    })

    const activity = readFileSync(join(nativeDir, 'app/src/main/java/dev/craft/splashhold/MainActivity.kt'), 'utf8')
    const gradle = readFileSync(join(nativeDir, 'app/build.gradle.kts'), 'utf8')

    expect(gradle).toContain('implementation("androidx.core:core-splashscreen:1.0.1")')
    expect(activity).toContain('import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen')
    expect(activity).toContain('val splashScreen = installSplashScreen()')
    expect(activity).toContain('splashScreen.setKeepOnScreenCondition { !firstFrameRendered }')
    expect(activity).toContain('private const val SPLASH_FAILSAFE_TIMEOUT_MS = 2_000L')
    expect(activity).toContain('splashTimeoutHandler.postDelayed(splashTimeoutRunnable, SPLASH_FAILSAFE_TIMEOUT_MS)')
    expect(activity).toContain('if (screen !== appScreen) markFirstFrameRendered()')

    // WebView app does not pull in extra native splash dependency needlessly
    const webDir = createTempDir('craft-android-splash-web-')
    await init({
      name: 'SplashWeb',
      packageName: 'dev.craft.splashweb',
      output: webDir,
      runtimeDir: null,
    })
    const webGradle = readFileSync(join(webDir, 'app/build.gradle.kts'), 'utf8')
    expect(webGradle).not.toContain('androidx.core:core-splashscreen')
  })
})
