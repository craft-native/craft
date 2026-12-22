import { mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { init, type CraftAndroidConfig } from '../src/index'
import { createTempDir, keepTempDir, removeTempDir } from '../../typescript/src/temp-dir'

interface CompileFixture {
  config?: Partial<CraftAndroidConfig>
  directoryName: string
  name: string
  packageName: string
}

const scriptDirectory = dirname(fileURLToPath(import.meta.url))
const packageDirectory = dirname(scriptDirectory)
const compileFixtureDirectory = join(packageDirectory, 'compile-fixtures')
const compileTestTemplates = readdirSync(compileFixtureDirectory, { withFileTypes: true })
  .filter(entry => entry.isFile() && entry.name.endsWith('Test.kt'))
  .map(entry => ({
    name: entry.name,
    // Native-only support types are not emitted into WebView projects.
    nativeOnly: entry.name.startsWith('CraftNative'),
    source: readFileSync(join(compileFixtureDirectory, entry.name), 'utf8'),
  }))
const gradleExecutable = process.env.GRADLE_EXECUTABLE || 'gradle'
const keepProjects = process.argv.includes('--keep')
const workspace = createTempDir('craft-android-templates-')

const fixtures: CompileFixture[] = [
  {
    // Compile the key-free engine in both Debug and minified Release, with
    // real MapLibre and location APIs resolved from the published SDK.
    directoryName: 'native-maplibre',
    name: 'CraftNativeMapLibre',
    packageName: 'dev.craft.fixture.maplibre',
    config: { renderer: 'native', mapProvider: 'maplibre', enableGeolocation: true },
  },
  {
    directoryName: 'native',
    name: 'CraftNativeTemplate',
    packageName: 'dev.craft.fixture.nativeapp',
    config: { renderer: 'native' },
  },
  {
    // The native app shell: tabs, routes, the app script, background
    // refresh and Health Connect (CraftNativeShell/Services/Background/Health).
    directoryName: 'native-shell',
    name: 'CraftNativeShell',
    packageName: 'dev.craft.fixture.nativeshell',
    config: {
      renderer: 'native',
      enableHealthConnect: true,
      // Compile the retained Android Health Services owner in CI, not only
      // the generator's source-string test.
      enableHealthServices: true,
      // A native screen's HeartRate module (CraftHeartRate.kt).
      enableHeartRate: true,
      enableHaptics: true,
      enableShare: true,
      enableSecureStorage: true,
      enableKeepAwake: true,
      enableDeepLinks: true,
      urlSchemes: ['craft-shell'],
      healthConnect: { read: ['workouts', 'sleep', 'mindful', 'dietaryEnergy'], write: ['workouts', 'mindful'], background: true, history: true },
      nativeScreens: { '/': 'Home', '/details/:id': 'Details' },
      tabs: [{ id: '/', title: 'Home', symbol: 'house' }],
      nativeApp: '__app',
      backgroundRefresh: { enabled: true, minimumIntervalMinutes: 30 },
      // The push service and the tinted notification glyph every builder uses.
      enablePushNotifications: true,
      notificationColor: '#2F63FF',
    },
  },
  {
    directoryName: 'minimal',
    name: 'Craft & "Kotlin" $Build',
    packageName: 'dev.craft.fixture.minimal',
  },
  {
    directoryName: 'caros-headunit',
    name: 'CraftCarOsHeadUnit',
    packageName: 'dev.craft.fixture.caros',
    config: {
      minSdk: 29,
      enableGeolocation: true,
      locationProvider: 'aosp',
      edgeToEdge: false,
      respectSystemBars: true,
    },
  },
  {
    directoryName: 'capabilities',
    name: 'CraftTemplateCapabilities',
    packageName: 'dev.craft.fixture.capabilities',
    config: {
      enableBackgroundLocation: true,
      enableBiometric: true,
      enableCamera: true,
      enableDeepLinks: true,
      enableGeolocation: true,
      enableHaptics: true,
      enableHealthConnect: true,
      // The page's craft.heartRate and its foreground service.
      enableHeartRate: true,
      enableKeepAwake: true,
      enablePushNotifications: true,
      enableSecureStorage: true,
      enableShare: true,
      enableSpeechRecognition: true,
      trustedOrigins: ['https://fixture.craft.dev'],
      urlSchemes: ['craft-fixture'],
    },
  },
]

function writeGoogleServicesFixture(path: string, packageName: string): void {
  writeFileSync(path, JSON.stringify({
    client: [{
      api_key: [{ current_key: 'fixture-api-key' }],
      client_info: {
        android_client_info: { package_name: packageName },
        mobilesdk_app_id: '1:123456789:android:0123456789abcdef',
      },
    }],
    configuration_version: '1',
    project_info: {
      project_id: 'craft-template-fixture',
      project_number: '123456789',
      storage_bucket: 'craft-template-fixture.appspot.com',
    },
  }, null, 2))
}

try {
  for (const fixture of fixtures) {
    const output = join(workspace, fixture.directoryName)
    const config = { ...fixture.config }

    if (config.enablePushNotifications) {
      const googleServicesFile = join(workspace, `${fixture.directoryName}-google-services.json`)
      writeGoogleServicesFixture(googleServicesFile, fixture.packageName)
      config.googleServicesFile = googleServicesFile
    }
    if (fixture.directoryName === 'caros-headunit') {
      const extensionPath = join(workspace, 'CarTelemetryExtension.kt')
      writeFileSync(extensionPath, `package ${fixture.packageName}

import org.json.JSONObject

class CarTelemetryExtension : CraftBridgeExtension {
    override val name: String = "carTelemetry"

    override fun handleAction(action: String, payload: JSONObject, host: CraftBridgeExtensionHost): String? = when (action) {
        "snapshot" -> JSONObject().put("speedKmh", 0.0).put("gear", "P").toString()
        else -> null
    }
}
`)
      config.bridgeExtensions = [
        {
          name: 'carTelemetry',
          className: 'CarTelemetryExtension',
          sourcePath: extensionPath,
        },
      ]
    }

    await init({
      name: fixture.name,
      output,
      packageName: fixture.packageName,
      config,
    })

    const testDirectory = join(
      output,
      'app/src/test/java',
      fixture.packageName.replaceAll('.', '/'),
    )
    mkdirSync(testDirectory, { recursive: true })
    for (const testTemplate of compileTestTemplates) {
      if (testTemplate.nativeOnly && config.renderer !== 'native') continue
      // Bundled-page fallback and WebView bridge extensions belong to the WebView
      // activity, not the native STX activity. The other bridge policy tests apply to both renderers.
      if (config.renderer === 'native' && (testTemplate.name === 'CraftLoadFailureTest.kt' || testTemplate.name === 'CraftCarOsBridgeTest.kt')) continue
      writeFileSync(
        join(testDirectory, testTemplate.name),
        testTemplate.source.replaceAll('{{PACKAGE_NAME}}', fixture.packageName),
      )
    }

    console.log(`\nCompiling generated Android fixture: ${fixture.name}`)
    const result = Bun.spawnSync([
      gradleExecutable,
      '--no-daemon',
      '--stacktrace',
      ':app:assembleDebug',
      ':app:assembleRelease',
      ':app:testDebugUnitTest',
    ], {
      cwd: output,
      env: process.env,
      stderr: 'inherit',
      stdout: 'inherit',
    })

    if (result.exitCode !== 0) {
      throw new Error(`${fixture.name} Gradle build exited with ${result.exitCode}`)
    }

    if (config.locationProvider === 'aosp') {
      const deps = Bun.spawnSync([
        gradleExecutable,
        '--no-daemon',
        ':app:dependencies',
        '--configuration',
        'releaseRuntimeClasspath',
      ], {
        cwd: output,
        env: process.env,
        stderr: 'pipe',
        stdout: 'pipe',
      })
      if (deps.exitCode !== 0) {
        throw new Error(`${fixture.name} dependency audit exited with ${deps.exitCode}: ${deps.stderr.toString()}`)
      }
      const graph = deps.stdout.toString()
      for (const forbidden of ['com.google.android.gms', 'com.google.android.play', 'com.google.firebase']) {
        if (graph.includes(forbidden)) {
          throw new Error(`${fixture.name} (locationProvider: 'aosp') unexpectedly resolved ${forbidden}`)
        }
      }
    }
  }
}
finally {
  if (keepProjects) {
    keepTempDir(workspace)
    console.log(`\nGenerated Android fixtures kept at ${workspace}`)
  }
  else {
    removeTempDir(workspace)
  }
}
