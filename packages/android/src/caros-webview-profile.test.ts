import { describe, expect, it } from 'bun:test'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { init } from './index'
import { liftKotlinMember, runKotlinFixture } from './testing'

const SAMPLE_TELEMETRY_EXTENSION = `package dev.craft.caros

import org.json.JSONObject

class CarTelemetryExtension : CraftBridgeExtension {
    override val name: String = "carTelemetry"
    private var attachedHost: CraftBridgeExtensionHost? = null

    override fun onAttach(host: CraftBridgeExtensionHost) {
        attachedHost = host
    }

    override fun handleAction(action: String, payload: JSONObject, host: CraftBridgeExtensionHost): String? = when (action) {
        "snapshot" -> JSONObject()
            .put("speedKmh", 62.5)
            .put("gear", "D")
            .put("unit", payload.optString("unit", "kph"))
            .toString()
        "emitSample" -> {
            val event = JSONObject().put("speedKmh", 71.0).put("source", "canbus")
            host.emitEvent("caros:telemetry", event)
            JSONObject().put("emitted", true).toString()
        }
        else -> throw IllegalArgumentException("Unsupported telemetry action: $action")
    }

    override fun onDestroy() {
        attachedHost = null
    }
}
`

describe('CarOS Android automotive head-unit WebView profile (#680)', () => {
  it('generates a zero-GMS AOSP WebView project with LocationManager and no Play Services references', async () => {
    const output = mkdtempSync(join(tmpdir(), 'craft-android-caros-aosp-'))
    try {
      await init({
        name: 'CarOS Dashboard',
        packageName: 'dev.craft.caros',
        output,
        runtimeDir: null,
        config: {
          minSdk: 29,
          enableGeolocation: true,
          enableBackgroundLocation: true,
          locationProvider: 'aosp',
        },
      })

      const projectGradle = readFileSync(join(output, 'build.gradle.kts'), 'utf8')
      const appGradle = readFileSync(join(output, 'app/build.gradle.kts'), 'utf8')
      const bridge = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridge.kt'), 'utf8')
      const nativeBridge = readFileSync(join(output, 'app/src/main/java/com/craft/runtime/CraftNative.kt'), 'utf8')
      const recordingService = readFileSync(join(output, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'), 'utf8')
      const manifest = readFileSync(join(output, 'app/src/main/AndroidManifest.xml'), 'utf8')

      for (const content of [projectGradle, appGradle, bridge, nativeBridge, recordingService]) {
        expect(content).not.toContain('com.google.android.gms')
        expect(content).not.toContain('com.google.android.play')
        expect(content).not.toContain('com.google.firebase')
        expect(content).not.toContain('play-services-location')
      }

      expect(appGradle).toContain('minSdk = 29')
      expect(bridge).toContain('import android.location.LocationListener')
      expect(bridge).toContain('import android.location.LocationManager')
      expect(bridge).toContain('private val locationProviderMode = "aosp"')
      expect(bridge).toContain('locationProvider: ${jsQuote(locationProviderMode)}')
      expect(bridge).toContain('private fun getCurrentPositionAosp(')
      expect(bridge).toContain('private fun watchPositionAosp(')
      expect(nativeBridge).toContain('private const val LOCATION_PROVIDER_MODE = "aosp"')
      expect(nativeBridge).toContain('private fun requestCurrentPositionAosp(')
      expect(recordingService).toContain('private fun startAospUpdates(')
      expect(recordingService).toContain('manager.isProviderEnabled(LocationManager.GPS_PROVIDER)')
      expect(manifest).toContain('android.permission.ACCESS_FINE_LOCATION')
      expect(manifest).toContain('android.permission.ACCESS_COARSE_LOCATION')
      expect(manifest).toContain('android.hardware.location.gps')
    }
    finally {
      rmSync(output, { recursive: true, force: true })
    }
  })

  it('supports locationProvider auto fallback and validates invalid locationProvider configurations', async () => {
    const autoDir = mkdtempSync(join(tmpdir(), 'craft-android-caros-auto-'))
    const invalidDir = mkdtempSync(join(tmpdir(), 'craft-android-caros-invalid-'))
    try {
      await init({
        name: 'Auto Fallback',
        packageName: 'dev.craft.autofallback',
        output: autoDir,
        runtimeDir: null,
        config: {
          enableGeolocation: true,
          locationProvider: 'auto',
        },
      })

      const appGradle = readFileSync(join(autoDir, 'app/build.gradle.kts'), 'utf8')
      const bridge = readFileSync(join(autoDir, 'app/src/main/java/dev/craft/autofallback/CraftBridge.kt'), 'utf8')
      const nativeBridge = readFileSync(join(autoDir, 'app/src/main/java/com/craft/runtime/CraftNative.kt'), 'utf8')
      const recordingService = readFileSync(join(autoDir, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'), 'utf8')

      expect(appGradle).toContain('com.google.android.gms:play-services-location:21.1.0')
      expect(bridge).toContain('private val locationProviderMode = "auto"')
      expect(bridge).toContain('if (locationProviderMode == "auto")')
      expect(bridge).toContain('getCurrentPositionAosp(')
      expect(bridge).toContain('watchPositionAosp(')
      expect(nativeBridge).toContain('if (LOCATION_PROVIDER_MODE == "auto")')
      expect(recordingService).toContain('if (!CraftLocationRecordingStore.hasPlayServicesLocation(this))')
      expect(recordingService).toContain('return startAospUpdates(id, saver)')

      await expect(init({
        name: 'Bad Provider',
        packageName: 'dev.craft.badprovider',
        output: join(invalidDir, 'bad'),
        runtimeDir: null,
        config: {
          // @ts-expect-error testing runtime config validation
          locationProvider: 'huawei',
        },
      })).rejects.toThrow('Unknown Android locationProvider')

      await expect(init({
        name: 'Native AOSP',
        packageName: 'dev.craft.nativeaosp',
        output: join(invalidDir, 'native-aosp'),
        runtimeDir: null,
        config: {
          renderer: 'native',
          enableGeolocation: true,
          locationProvider: 'aosp',
        },
      })).rejects.toThrow('locationProvider: "aosp" is currently supported for WebView builds')
    }
    finally {
      rmSync(autoDir, { recursive: true, force: true })
      rmSync(invalidDir, { recursive: true, force: true })
    }
  })

  it('respects head-unit system bar dock insets and maps offline 3D/font/WASM asset MIME types', async () => {
    const dockDir = mkdtempSync(join(tmpdir(), 'craft-android-caros-dock-'))
    const defaultDir = mkdtempSync(join(tmpdir(), 'craft-android-caros-default-'))
    try {
      await init({
        name: 'CarOS Dock',
        packageName: 'dev.craft.carosdock',
        output: dockDir,
        runtimeDir: null,
        config: {
          minSdk: 29,
          edgeToEdge: false,
          respectSystemBars: true,
        },
      })
      await init({
        name: 'Phone Default',
        packageName: 'dev.craft.phonedefault',
        output: defaultDir,
        runtimeDir: null,
      })

      const dockActivity = readFileSync(join(dockDir, 'app/src/main/java/dev/craft/carosdock/MainActivity.kt'), 'utf8')
      const dockBridge = readFileSync(join(dockDir, 'app/src/main/java/dev/craft/carosdock/CraftBridge.kt'), 'utf8')
      const dockHtml = readFileSync(join(dockDir, 'app/src/main/assets/index.html'), 'utf8')
      const dockRuntimeConfig = JSON.parse(readFileSync(join(dockDir, 'app/src/main/assets/craft.config.json'), 'utf8'))
      const defaultHtml = readFileSync(join(defaultDir, 'app/src/main/assets/index.html'), 'utf8')
      const defaultBridge = readFileSync(join(defaultDir, 'app/src/main/java/dev/craft/phonedefault/CraftBridge.kt'), 'utf8')

      expect(dockRuntimeConfig.edgeToEdge).toBe(false)
      expect(dockRuntimeConfig.respectSystemBars).toBe(true)
      expect(dockActivity).toContain('private fun shouldRespectSystemBars(): Boolean')
      expect(dockActivity).toContain('WindowCompat.setDecorFitsSystemWindows(window, true)')
      expect(dockActivity).toContain('WindowInsetsCompat.Type.systemBars()')
      expect(dockActivity).toContain('"glb" -> "model/gltf-binary"')
      expect(dockActivity).toContain('"gltf" -> "model/gltf+json"')
      expect(dockActivity).toContain('"woff2" -> "font/woff2"')
      expect(dockActivity).toContain('"woff" -> "font/woff"')
      expect(dockActivity).toContain('"wasm" -> "application/wasm"')
      expect(dockActivity).toContain('craftBridge.onResume()')
      expect(dockActivity).toContain('craftBridge.onPause()')
      expect(dockBridge).toContain('edgeToEdge: false')
      expect(dockBridge).toContain('respectSystemBars: true')
      expect(dockHtml).not.toContain('viewport-fit=cover')

      expect(defaultBridge).toContain('edgeToEdge: true')
      expect(defaultBridge).toContain('respectSystemBars: false')
      expect(defaultHtml).toContain('viewport-fit=cover')
    }
    finally {
      rmSync(dockDir, { recursive: true, force: true })
      rmSync(defaultDir, { recursive: true, force: true })
    }
  })

  it('wires custom Kotlin bridge extensions, permissions, and R8 keep rules while stripping host sourcePath from APK assets', async () => {
    const root = mkdtempSync(join(tmpdir(), 'craft-android-caros-ext-'))
    const output = join(root, 'web-app')
    const nativeOutput = join(root, 'native-app')
    const extensionFile = join(root, 'CarTelemetryExtension.kt')
    writeFileSync(extensionFile, SAMPLE_TELEMETRY_EXTENSION)

    try {
      await init({
        name: 'CarOS Extensions',
        packageName: 'dev.craft.caros',
        output,
        runtimeDir: null,
        config: {
          minSdk: 29,
          enableGeolocation: true,
          locationProvider: 'aosp',
          edgeToEdge: false,
          bridgeExtensions: [
            {
              name: 'carTelemetry',
              className: 'CarTelemetryExtension',
              sourcePath: extensionFile,
              permissions: ['android.car.permission.CAR_SPEED'],
            },
          ],
        },
      })

      const copiedExtension = join(output, 'app/src/main/java/dev/craft/caros/CarTelemetryExtension.kt')
      const extensionContract = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridgeExtension.kt'), 'utf8')
      const generatedExtensions = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridgeExtensionsGenerated.kt'), 'utf8')
      const manifest = readFileSync(join(output, 'app/src/main/AndroidManifest.xml'), 'utf8')
      const proguard = readFileSync(join(output, 'app/proguard-rules.pro'), 'utf8')
      const projectConfig = JSON.parse(readFileSync(join(output, 'craft.config.json'), 'utf8'))
      const runtimeConfig = JSON.parse(readFileSync(join(output, 'app/src/main/assets/craft.config.json'), 'utf8'))

      expect(existsSync(copiedExtension)).toBe(true)
      expect(readFileSync(copiedExtension, 'utf8')).toContain('class CarTelemetryExtension : CraftBridgeExtension')
      expect(extensionContract).toContain('interface CraftBridgeExtensionHost')
      expect(extensionContract).toContain('object CraftBridgeExtensionRegistry')
      expect(generatedExtensions).toContain('CarTelemetryExtension()')
      expect(manifest).toContain('<uses-permission android:name="android.car.permission.CAR_SPEED" />')
      expect(proguard).toContain('-keep class * implements dev.craft.caros.CraftBridgeExtension')
      expect(proguard).toContain('-keep class dev.craft.caros.CraftBridgeExtensionsGenerated { *; }')
      expect(projectConfig.bridgeExtensions[0].sourcePath).toBe(extensionFile)
      expect(runtimeConfig.bridgeExtensions[0].sourcePath).toBeUndefined()
      expect(runtimeConfig.bridgeExtensions[0].name).toBe('carTelemetry')

      // Native builds omit WebView extension files and reject bridgeExtensions config.
      await init({
        name: 'Native Clean',
        packageName: 'dev.craft.nativeclean',
        output: nativeOutput,
        runtimeDir: null,
        config: { renderer: 'native' },
      })
      expect(existsSync(join(nativeOutput, 'app/src/main/java/dev/craft/nativeclean/CraftBridgeExtension.kt'))).toBe(false)
      expect(existsSync(join(nativeOutput, 'app/src/main/java/dev/craft/nativeclean/CraftBridgeExtensionsGenerated.kt'))).toBe(false)

      await expect(init({
        name: 'Native With Extensions',
        packageName: 'dev.craft.nativeext',
        output: join(root, 'native-ext'),
        runtimeDir: null,
        config: {
          renderer: 'native',
          bridgeExtensions: [{ name: 'carTelemetry', className: 'CarTelemetryExtension' }],
        },
      })).rejects.toThrow('bridgeExtensions is currently supported for WebView builds')

      await expect(init({
        name: 'Dup Ext',
        packageName: 'dev.craft.dupext',
        output: join(root, 'dup-ext'),
        runtimeDir: null,
        config: {
          bridgeExtensions: [
            { name: 'telemetry', className: 'TelemetryA' },
            { name: 'Telemetry', className: 'TelemetryB' },
          ],
        },
      })).rejects.toThrow('Duplicate Android bridge extension name')

      await expect(init({
        name: 'Bad Perm',
        packageName: 'dev.craft.badperm',
        output: join(root, 'bad-perm'),
        runtimeDir: null,
        config: {
          bridgeExtensions: [
            { name: 'telemetry', className: 'TelemetryA', permissions: ['" /><injected'] },
          ],
        },
      })).rejects.toThrow('Invalid Android permission')

      const collisionFile = join(root, 'CraftBridge.kt')
      writeFileSync(collisionFile, 'package dev.craft.collide\n')
      await expect(init({
        name: 'Collide File',
        packageName: 'dev.craft.collide',
        output: join(root, 'collide'),
        runtimeDir: null,
        config: {
          bridgeExtensions: [
            { name: 'telemetry', className: 'TelemetryA', sourcePath: collisionFile },
          ],
        },
      })).rejects.toThrow('collides with generated file')
    }
    finally {
      rmSync(root, { recursive: true, force: true })
    }
  })

  it('executes the injected WebView bridge in legacy Chrome 74 (@JavascriptInterface-only) mode without WEB_MESSAGE_LISTENER', async () => {
    const output = mkdtempSync(join(tmpdir(), 'craft-android-caros-chrome74-'))
    try {
      await init({
        name: 'CarOS Legacy WebView',
        packageName: 'dev.craft.caros74',
        output,
        runtimeDir: null,
        config: {
          minSdk: 29,
          enableGeolocation: true,
          locationProvider: 'aosp',
          edgeToEdge: false,
          respectSystemBars: true,
        },
      })

      const bridgeKt = readFileSync(join(output, 'app/src/main/java/dev/craft/caros74/CraftBridge.kt'), 'utf8')
      const startMarker = '        val script = """\n'
      const endMarker = '\n        """.trimIndent()'
      const startIndex = bridgeKt.indexOf(startMarker)
      const endIndex = bridgeKt.indexOf(endMarker, startIndex)
      expect(startIndex).toBeGreaterThan(-1)
      expect(endIndex).toBeGreaterThan(startIndex)

      const modeMatch = bridgeKt.match(/private val locationProviderMode = "([^"]+)"/)
      expect(modeMatch?.[1]).toBe('aosp')
      const rawScript = bridgeKt
        .slice(startIndex + startMarker.length, endIndex)
        .replaceAll('${jsQuote(locationProviderMode)}', JSON.stringify(modeMatch![1]))
        .replaceAll('${SpeechRecognizer.isRecognitionAvailable(activity)}', 'false')
        .replaceAll('${isBiometricAvailable()}', 'false')
        .replaceAll('${CraftNative.supportsRecordingOwnership()}', 'true')
        .replaceAll('${CraftNative.supportsRecordingIntentIdentity()}', 'true')
        .replaceAll('${CraftNative.supportsRecordingPowerMode()}', 'true')
        .replaceAll('${hasFlashlight()}', 'false')
        .replaceAll('${CraftCrashReporter.enabled}', 'false')
        .replaceAll('${extensionNamesJson()}', '["carTelemetry"]')

      // Verify zero post-Chrome-74 syntax slipped into the injected WebView script.
      expect(rawScript).not.toMatch(/\?\./u)
      expect(rawScript).not.toMatch(/\?\?/u)
      expect(rawScript).not.toContain('.replaceAll(')
      expect(rawScript).not.toContain('Object.hasOwn(')
      expect(rawScript).not.toContain('Promise.allSettled(')
      expect(rawScript).not.toContain('structuredClone(')

      // Execute the real generated bridge script in a simulated Chrome 74 environment
      // with CraftAndroidMessage completely absent (WEB_MESSAGE_LISTENER unavailable).
      const listeners = new Map<string, Set<(event: { type: string, detail: unknown }) => void>>()
      const dispatched: Array<{ type: string, detail: unknown }> = []
      let watchCounter = 0
      const clearedWatches: number[] = []

      const fakeWindow: Record<string, any> = {
        addEventListener(type: string, handler: (event: { type: string, detail: unknown }) => void) {
          let set = listeners.get(type)
          if (!set) {
            set = new Set()
            listeners.set(type, set)
          }
          set.add(handler)
        },
        removeEventListener(type: string, handler: (event: { type: string, detail: unknown }) => void) {
          listeners.get(type)?.delete(handler)
        },
        dispatchEvent(event: { type: string, detail: unknown }) {
          dispatched.push(event)
          for (const handler of listeners.get(event.type) ?? []) handler(event)
          return true
        },
      }
      const fakeDocument = {
        visibilityState: 'visible',
        addEventListener() {},
        removeEventListener() {},
      }
      class FakeCustomEvent {
        type: string
        detail: unknown
        constructor(type: string, init?: { detail?: unknown }) {
          this.type = type
          this.detail = init?.detail
        }
      }
      const fakeCraftAndroid = {
        listExtensions: () => '["carTelemetry"]',
        invokeExtension(id: number, moduleName: string, action: string, payloadJson: string) {
          const payload = JSON.parse(payloadJson)
          if (moduleName === 'carTelemetry' && action === 'snapshot') {
            fakeWindow.__craftExtensionResult(id, { speedKmh: 58, unit: payload.unit, via: 'JavascriptInterface' })
            return
          }
          fakeWindow.__craftExtensionError(id, `Unknown action: ${action}`, 'EXTENSION_ERROR')
        },
        getCurrentPosition(optionsJson: string) {
          const parsed = JSON.parse(optionsJson)
          fakeWindow._craftLocationResolve({
            latitude: 37.3346,
            longitude: -122.009,
            accuracy: 4.5,
            provider: 'gps',
            maximumAgeSeen: parsed.maximumAge,
          })
        },
        watchPosition() {
          watchCounter += 1
          return watchCounter
        },
        clearWatch(id: number) {
          clearedWatches.push(id)
        },
      }

      // eslint-disable-next-line no-new-func
      const evaluate = new Function(
        'window',
        'document',
        'CustomEvent',
        'CraftAndroid',
        'console',
        rawScript,
      )
      evaluate(fakeWindow, fakeDocument, FakeCustomEvent, fakeCraftAndroid, { log() {}, warn() {}, error() {} })

      expect(fakeWindow.CraftAndroidMessage).toBeUndefined()
      expect(dispatched.some(event => event.type === 'craftReady')).toBe(true)
      expect(fakeWindow.craft.capabilities.locationProvider).toBe('aosp')
      expect(fakeWindow.craft.capabilities.edgeToEdge).toBe(false)
      expect(fakeWindow.craft.capabilities.respectSystemBars).toBe(true)
      expect(fakeWindow.craft.capabilities.extensions).toEqual(['carTelemetry'])

      // Geolocation over @JavascriptInterface-only
      const position = await fakeWindow.craft.getCurrentPosition({ maximumAge: 5000 })
      expect(position.provider).toBe('gps')
      expect(position.maximumAgeSeen).toBe(5000)

      const watchUpdates: any[] = []
      const watchId = fakeWindow.craft.watchPosition((loc: any) => watchUpdates.push(loc), { intervalMs: 500 })
      expect(watchId).toBe(1)
      fakeWindow[`_craftLocationWatch_${watchId}`]({ latitude: 37.335, longitude: -122.01, provider: 'gps' })
      expect(watchUpdates).toHaveLength(1)
      fakeWindow.craft.clearWatch(watchId)
      expect(clearedWatches).toEqual([1])
      expect(fakeWindow[`_craftLocationWatch_${watchId}`]).toBeUndefined()

      // Custom extensions over @JavascriptInterface-only
      expect(fakeWindow.craft.extensions.list()).toEqual(['carTelemetry'])
      const snapshot = await fakeWindow.craft.extensions.call('carTelemetry', 'snapshot', { unit: 'mph' })
      expect(snapshot).toEqual({ speedKmh: 58, unit: 'mph', via: 'JavascriptInterface' })

      let caughtError: any = null
      try {
        await fakeWindow.craft.extensions.call('carTelemetry', 'unsupported', {})
      }
      catch (error) {
        caughtError = error
      }
      expect(caughtError).not.toBeNull()
      expect(caughtError.code).toBe('EXTENSION_ERROR')

      const receivedTelemetry: any[] = []
      const off = fakeWindow.craft.extensions.on('caros:telemetry', (detail: any) => receivedTelemetry.push(detail))
      fakeWindow.dispatchEvent(new FakeCustomEvent('caros:telemetry', { detail: { speedKmh: 88, gear: 'D' } }))
      off()
      fakeWindow.dispatchEvent(new FakeCustomEvent('caros:telemetry', { detail: { speedKmh: 95, gear: 'D' } }))
      expect(receivedTelemetry).toEqual([{ speedKmh: 88, gear: 'D' }])
    }
    finally {
      rmSync(output, { recursive: true, force: true })
    }
  })

  it('compiles and executes the lifted AOSP LocationManager, dock inset policy, and bridge extension Kotlin code', async () => {
    const root = mkdtempSync(join(tmpdir(), 'craft-android-caros-kt-'))
    const output = join(root, 'project')
    const extensionFile = join(root, 'CarTelemetryExtension.kt')
    writeFileSync(extensionFile, SAMPLE_TELEMETRY_EXTENSION)

    try {
      await init({
        name: 'CarOS Kotlin Test',
        packageName: 'dev.craft.caros',
        output,
        runtimeDir: null,
        config: {
          minSdk: 29,
          enableGeolocation: true,
          locationProvider: 'aosp',
          edgeToEdge: false,
          respectSystemBars: true,
          bridgeExtensions: [
            { name: 'carTelemetry', className: 'CarTelemetryExtension', sourcePath: extensionFile },
          ],
        },
      })

      const mainActivity = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/MainActivity.kt'), 'utf8')
      const craftBridge = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridge.kt'), 'utf8')
      const extensionContract = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridgeExtension.kt'), 'utf8')
        .replace(/^package .*\n/m, '')
        .replace(/^import android\..*\n/gm, '')
        .replace(/^import org\.json\..*\n/gm, '')
      const generatedExtensions = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CraftBridgeExtensionsGenerated.kt'), 'utf8')
        .replace(/^package .*\n/m, '')
      const sampleExtension = readFileSync(join(output, 'app/src/main/java/dev/craft/caros/CarTelemetryExtension.kt'), 'utf8')
        .replace(/^package .*\n/m, '')
        .replace(/^import org\.json\..*\n/gm, '')
      const junitCompileFixture = readFileSync(join(import.meta.dir, '..', 'compile-fixtures/CraftCarOsBridgeTest.kt'), 'utf8')
        .replace(/^package .*\n/m, '')
        .replace(/^import android\..*\n/gm, '')
        .replace(/^import org\.json\..*\n/gm, '')
        .replace(/^import org\.junit\..*\n/gm, '')

      const shouldRespectSystemBars = liftKotlinMember(mainActivity, 'fun shouldRespectSystemBars')
      const normalizeJsonLiteral = liftKotlinMember(craftBridge, 'fun normalizeJsonLiteral')
      const locationToJson = liftKotlinMember(craftBridge, 'fun locationToJson')
      const aospLocationManager = liftKotlinMember(craftBridge, 'fun aospLocationManager')
      const enabledAospProviders = liftKotlinMember(craftBridge, 'fun enabledAospProviders')
      const bestLastKnownAospLocation = liftKotlinMember(craftBridge, 'fun bestLastKnownAospLocation')
      const getCurrentPositionAosp = liftKotlinMember(craftBridge, 'fun getCurrentPositionAosp')
      const clearAospOneShotListener = liftKotlinMember(craftBridge, 'fun clearAospOneShotListener')
      const watchPositionAosp = liftKotlinMember(craftBridge, 'fun watchPositionAosp')

      const kotlin = `
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class Bundle
open class Context {
    open fun getSystemService(@Suppress("UNUSED_PARAMETER") name: String): Any? = null
    companion object {
        const val LOCATION_SERVICE = "location"
    }
}
class Activity(private val locationManager: LocationManager? = null) : Context() {
    override fun getSystemService(name: String): Any? = if (name == LOCATION_SERVICE) locationManager else null
}
class Looper {
    companion object {
        private val main = Looper()
        fun getMainLooper(): Looper = main
    }
}
class Handler(@Suppress("UNUSED_PARAMETER") looper: Looper) {
    val delayed = mutableListOf<Runnable>()
    fun postDelayed(runnable: Runnable, @Suppress("UNUSED_PARAMETER") delayMs: Long) { delayed.add(runnable) }
    fun removeCallbacks(runnable: Runnable) { delayed.remove(runnable) }
}
class Location(val provider: String?) {
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var accuracy: Float = 0f
    var altitude: Double = 0.0
    var speed: Float = 0f
    var bearing: Float = 0f
    var time: Long = 0L
}
interface LocationListener {
    fun onLocationChanged(location: Location)
    @Deprecated("compat")
    fun onStatusChanged(provider: String?, status: Int, extras: Bundle?)
    fun onProviderEnabled(provider: String)
    fun onProviderDisabled(provider: String)
}
class LocationManager {
    val enabled = mutableSetOf<String>()
    val lastKnown = mutableMapOf<String, Location>()
    val activeRequests = mutableListOf<Triple<String, Long, LocationListener>>()
    val removedListeners = mutableListOf<LocationListener>()

    fun isProviderEnabled(provider: String): Boolean = provider in enabled
    fun getLastKnownLocation(provider: String): Location? = lastKnown[provider]
    fun requestLocationUpdates(
        provider: String,
        minTimeMs: Long,
        @Suppress("UNUSED_PARAMETER") minDistanceM: Float,
        listener: LocationListener,
        @Suppress("UNUSED_PARAMETER") looper: Looper
    ) {
        activeRequests.add(Triple(provider, minTimeMs, listener))
    }
    fun removeUpdates(listener: LocationListener) {
        removedListeners.add(listener)
        activeRequests.removeAll { it.third === listener }
    }
    companion object {
        const val GPS_PROVIDER = "gps"
        const val NETWORK_PROVIDER = "network"
        const val PASSIVE_PROVIDER = "passive"
    }
}

${extensionContract}
${sampleExtension}
${generatedExtensions}
${junitCompileFixture}

class DockInsetHarness(private val config: JSONObject?) {
    private fun configJson(): JSONObject? = config
${shouldRespectSystemBars}
    fun respectsBars(): Boolean = shouldRespectSystemBars()
}

class AospBridgeHarness(private val activity: Activity) {
    private val aospLocationLock = Any()
    private val aospWatchListeners = mutableMapOf<Int, LocationListener>()
    private val aospOneShotListeners = mutableSetOf<LocationListener>()
    private val aospOneShotTimeouts = mutableMapOf<LocationListener, Runnable>()
    private val oneShotLocationHandler = Handler(Looper.getMainLooper())
    private val currentPositionSequence = java.util.concurrent.atomic.AtomicLong(1)
    private var watchId = 0
    val evaluatedScripts = mutableListOf<String>()
    private fun evaluateJavascriptUnlessClosed(script: String) { evaluatedScripts.add(script) }
    companion object {
        private const val LOCATION_REQUEST_TIMEOUT_MS = 15_000L
    }
${normalizeJsonLiteral.replace('private fun', 'fun')}
${locationToJson.replace('private fun', 'fun')}
${aospLocationManager}
${enabledAospProviders.replace('private fun', 'fun')}
${bestLastKnownAospLocation.replace('private fun', 'fun')}
${getCurrentPositionAosp.replace('@android.annotation.SuppressLint("MissingPermission")', '').replace('private fun', 'fun')}
${clearAospOneShotListener}
${watchPositionAosp.replace('@android.annotation.SuppressLint("MissingPermission")', '').replace('private fun', 'fun')}
    fun activeOneShotCount(): Int = aospOneShotListeners.size
    fun pendingTimeoutCount(): Int = oneShotLocationHandler.delayed.size
}

fun main() {
    // 1. Dock inset config policy
    check(!DockInsetHarness(null).respectsBars()) { "default null config should stay edge-to-edge" }
    check(!DockInsetHarness(JSONObject()).respectsBars()) { "empty config should stay edge-to-edge" }
    check(!DockInsetHarness(JSONObject().put("edgeToEdge", true)).respectsBars()) { "edgeToEdge=true should not respectSystemBars" }
    check(DockInsetHarness(JSONObject().put("edgeToEdge", false)).respectsBars()) { "edgeToEdge=false must enable respectSystemBars" }
    check(DockInsetHarness(JSONObject().put("respectSystemBars", true)).respectsBars()) { "respectSystemBars=true must enable respectSystemBars" }

    // 2. Generated extension + registry + host event dispatch
    val created = CraftBridgeExtensionsGenerated.create()
    check(created.size == 1 && created[0].name == "carTelemetry") { "expected generated CarTelemetryExtension" }
    val emitted = mutableListOf<Pair<String, String>>()
    val host = object : CraftBridgeExtensionHost {
        override val activity: Activity = Activity()
        override val context: Context = activity
        override fun emitEvent(eventName: String, payload: JSONObject) { emitEvent(eventName, payload.toString()) }
        override fun emitEvent(eventName: String, payloadJson: String) { emitted.add(eventName to payloadJson) }
    }
    created[0].onAttach(host)
    val snapshot = JSONObject(created[0].handleAction("snapshot", JSONObject().put("unit", "mph"), host)!!)
    check(snapshot.getDouble("speedKmh") == 62.5 && snapshot.getString("unit") == "mph") { "unexpected telemetry snapshot: $snapshot" }
    val emitResult = JSONObject(created[0].handleAction("emitSample", JSONObject(), host)!!)
    check(emitResult.getBoolean("emitted") && emitted.size == 1 && emitted[0].first == "caros:telemetry") { "expected caros:telemetry event" }

    CraftBridgeExtensionRegistry.clear()
    CraftBridgeExtensionRegistry.register(created[0])
    check(CraftBridgeExtensionRegistry.registeredNames() == listOf("carTelemetry"))
    check(CraftBridgeExtensionRegistry.snapshot().size == 1)
    CraftBridgeExtensionRegistry.unregister("carTelemetry")
    check(CraftBridgeExtensionRegistry.snapshot().isEmpty())

    // 3. normalizeJsonLiteral strips trailing script injection payloads
    val manager = LocationManager()
    val harness = AospBridgeHarness(Activity(manager))
    check(harness.normalizeJsonLiteral("{\\"ok\\":true}; alert(1)") == "{\\"ok\\":true}") { "trailing script must be dropped" }
    check(harness.normalizeJsonLiteral(null) == "null")
    check(harness.normalizeJsonLiteral("42") == "42")

    // 4. Pure AOSP LocationManager one-shot cached, stale->live, and watchPosition
    val now = System.currentTimeMillis()
    manager.enabled.add(LocationManager.GPS_PROVIDER)
    manager.lastKnown[LocationManager.GPS_PROVIDER] = Location(LocationManager.GPS_PROVIDER).apply {
        latitude = 35.6762
        longitude = 139.6503
        accuracy = 3.0f
        time = now - 2_000L
    }
    var cachedResolved: Location? = null
    harness.getCurrentPositionAosp("{}", 1L, { cachedResolved = it }, { error("unexpected reject: $it") })
    check(cachedResolved != null && cachedResolved!!.provider == "gps") { "expected fresh cached GPS fix" }

    // Stale fix (> maximumAge) triggers live requestLocationUpdates and unregisters once delivered
    manager.lastKnown[LocationManager.GPS_PROVIDER] = Location(LocationManager.GPS_PROVIDER).apply {
        latitude = 1.0
        longitude = 1.0
        time = now - 120_000L
    }
    var liveResolved: Location? = null
    harness.getCurrentPositionAosp("{\\"maximumAge\\": 5000, \\"gpsOnly\\": true}", 1L, { liveResolved = it }, { error("unexpected reject: $it") })
    check(manager.activeRequests.size == 1 && manager.activeRequests[0].first == LocationManager.GPS_PROVIDER) { "expected active GPS request" }
    check(harness.activeOneShotCount() == 1 && harness.pendingTimeoutCount() == 1)
    val liveFix = Location(LocationManager.GPS_PROVIDER).apply {
        latitude = 37.7749
        longitude = -122.4194
        speed = 18.5f
        time = now
    }
    manager.activeRequests[0].third.onLocationChanged(liveFix)
    check(liveResolved != null && liveResolved!!.latitude == 37.7749) { "expected live GPS resolution" }
    check(harness.activeOneShotCount() == 0 && harness.pendingTimeoutCount() == 0) { "one-shot listener and timeout must clean up" }

    // Continuous AOSP watchPosition streams fixes to JS callback
    val watchId = harness.watchPositionAosp("{\\"intervalMs\\": 500, \\"gpsOnly\\": true}")
    check(watchId == 1 && manager.activeRequests.size == 1 && manager.activeRequests[0].second == 500L)
    manager.activeRequests[0].third.onLocationChanged(liveFix)
    check(harness.evaluatedScripts.size == 1 && harness.evaluatedScripts[0].contains("_craftLocationWatch_1") && harness.evaluatedScripts[0].contains("\\"provider\\":\\"gps\\""))
    // 5. Compile-fixture JUnit tests execute cleanly against the generated contract
    val junitTest = CraftCarOsBridgeTest()
    junitTest.bridgeExtensionRegistrySupportsRegistrationLifecycle()
    junitTest.tearDown()
    junitTest.generatedExtensionsExposeValidNonBlankModuleNames()
    junitTest.tearDown()
}
`
      await runKotlinFixture(kotlin, ['org.json:json:20240303', 'junit:junit:4.13.2'])
    }
    finally {
      rmSync(root, { recursive: true, force: true })
    }
  }, 60_000)
})
