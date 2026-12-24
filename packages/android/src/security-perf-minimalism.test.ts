import { afterAll, describe, expect, it } from 'bun:test'
import { existsSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { init, renderAndroidQueries, renderAndroidUsesFeatures } from './index'
import { runKotlinFixture } from './testing'
import { createTempDir, removeAllTempDirs } from '../../typescript/src/temp-dir'

afterAll(removeAllTempDirs)

describe('Android security hardening', () => {
  it('enforces main-frame trusted origin checks, WebMessageListener, and capability gates in CraftBridge', async () => {
    const output = createTempDir('craft-android-sec-bridge-')
    await init({ name: 'SecApp', packageName: 'dev.craft.secapp', output, runtimeDir: null })

    const activity = readFileSync(join(output, 'app/src/main/java/dev/craft/secapp/MainActivity.kt'), 'utf8')
    const bridge = readFileSync(join(output, 'app/src/main/java/dev/craft/secapp/CraftBridge.kt'), 'utf8')

    // WebViewCompat.addWebMessageListener + main-frame & trusted origin guard
    expect(activity).toContain('WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)')
    expect(activity).toContain('WebViewCompat.addWebMessageListener(')
    expect(activity).toContain('if (!isMainFrame || !isTrustedUrl(sourceOrigin.toString())) return@addWebMessageListener')
    expect(activity).toContain('craftBridge.updatePageTrust(url != null && isTrustedUrl(url))')

    // External navigation requires main-frame + scheme allowlist
    expect(activity).toContain('if (request.isForMainFrame && isAllowedExternalUrl(url))')
    expect(activity).toContain('private val DEFAULT_EXTERNAL_SCHEMES = setOf("https", "http", "mailto", "tel")')
    expect(activity).toContain('private val BLOCKED_EXTERNAL_SCHEMES = setOf("intent", "content", "file", "javascript", "data", "blob", "about")')

    // Capability flags and trusted-origin checks inside CraftBridge
    expect(bridge).toContain('private val secureStorageEnabled = false')
    expect(bridge).toContain('private val localDatabaseEnabled = false')
    expect(bridge).toContain('private val fileDownloadEnabled = false')
    for (const method of ['secureSet', 'secureGet', 'secureRemove', 'secureClear', 'dbExecute', 'dbQuery', 'downloadFile', 'saveFile', 'setSharedItem', 'getSharedItem', 'removeSharedItem', 'openURL']) {
      expect(bridge).toContain(`if (!requireTrustedPage("${method}"))`)
    }
    expect(bridge).toContain('if (!isAllowedExternalUrl(url)) return false')
  })

  it('prevents path traversal, arbitrary download URLs, and plaintext sharedKeychain storage', async () => {
    const output = createTempDir('craft-android-sec-storage-')
    await init({
      name: 'StoreApp',
      packageName: 'dev.craft.storeapp',
      output,
      runtimeDir: null,
      config: { enableSecureStorage: true, enableFileDownload: true, enableLocalDatabase: true },
    })

    const bridge = readFileSync(join(output, 'app/src/main/java/dev/craft/storeapp/CraftBridge.kt'), 'utf8')

    // Capability flags enabled when configured
    expect(bridge).toContain('private val secureStorageEnabled = true')
    expect(bridge).toContain('private val localDatabaseEnabled = true')
    expect(bridge).toContain('private val fileDownloadEnabled = true')

    // Download URL & safeFileName / ownedFile canonical path checks
    expect(bridge).toContain('private fun isAllowedDownloadUrl(raw: String): Boolean')
    expect(bridge).toContain('private fun safeFileName(raw: String): String?')
    expect(bridge).toContain('private fun ownedFile(baseDir: File?, filename: String): File?')
    expect(bridge).toContain('!candidate.path.startsWith(root.path + File.separator) || candidate.parentFile != root')
    expect(bridge).toContain('Unsupported download URL scheme')

    // Native Android Keystore AES-256-GCM preferences + strict group validation for sharedKeychain
    expect(bridge).toContain('private val validSharedGroupPattern = Regex("^[A-Za-z0-9._-]{1,64}$")')
    expect(bridge).toContain('private fun encryptedSharedPrefs(group: String): android.content.SharedPreferences?')
    expect(bridge).toContain('CraftSecurePreferences.create(activity, name)')
    expect(bridge).not.toContain('activity.getSharedPreferences(prefsName, Context.MODE_PRIVATE)')
    expect(bridge).not.toContain('androidx.security.crypto')

    const securePrefs = readFileSync(join(output, 'app/src/main/java/dev/craft/storeapp/CraftSecurePreferences.kt'), 'utf8')
    expect(securePrefs).toContain('AndroidKeyStore')
    expect(securePrefs).toContain('AES/GCM/NoPadding')
    expect(securePrefs).toContain('setKeySize(256)')
  })

  it('scopes HTTP devServerURL via network_security_config.xml, emits data extraction rules, caches configJson, and throttles motion sensors', async () => {
    const output = createTempDir('craft-android-sec-manifest-')
    await init({
      name: 'DevSecApp',
      packageName: 'dev.craft.devsec',
      output,
      runtimeDir: null,
      config: { devServerURL: 'http://10.0.2.2:3000' },
    })

    const manifest = readFileSync(join(output, 'app/src/main/AndroidManifest.xml'), 'utf8')
    const dataRules = readFileSync(join(output, 'app/src/main/res/xml/data_extraction_rules.xml'), 'utf8')
    const backupRules = readFileSync(join(output, 'app/src/main/res/xml/backup_rules.xml'), 'utf8')
    const netSec = readFileSync(join(output, 'app/src/main/res/xml/network_security_config.xml'), 'utf8')
    const activity = readFileSync(join(output, 'app/src/main/java/dev/craft/devsec/MainActivity.kt'), 'utf8')
    const bridge = readFileSync(join(output, 'app/src/main/java/dev/craft/devsec/CraftBridge.kt'), 'utf8')
    const craftNative = readFileSync(join(output, 'app/src/main/java/com/craft/runtime/CraftNative.kt'), 'utf8')
    const proguard = readFileSync(join(output, 'app/proguard-rules.pro'), 'utf8')

    // Global cleartext stays false even with http:// devServerURL; cleartext is scoped strictly to dev host
    expect(manifest).toContain('android:usesCleartextTraffic="false"')
    expect(manifest).toContain('android:networkSecurityConfig="@xml/network_security_config"')
    expect(manifest).toContain('android:dataExtractionRules="@xml/data_extraction_rules"')
    expect(manifest).toContain('android:fullBackupContent="@xml/backup_rules"')
    expect(netSec).toContain('<base-config cleartextTrafficPermitted="false" />')
    expect(netSec).toContain('<domain includeSubdomains="false">10.0.2.2</domain>')
    expect(dataRules).toContain('craft_secure_prefs.xml')
    expect(backupRules).toContain('domain="sharedpref"')

    // Cached configJson, throttled sensors, and narrow ProGuard rules
    expect(activity).toContain('private val cachedConfigJson: JSONObject? by lazy')
    expect(bridge).toContain('android.os.SystemClock.elapsedRealtime()')
    expect(craftNative).toContain('android.os.SystemClock.elapsedRealtime()')
    expect(proguard).not.toContain('-keep class dev.craft.devsec.CraftBridge { *; }')
    expect(proguard).toContain('-keepclassmembers class dev.craft.devsec.CraftBridge')
  })
})

describe('Android performance optimizations', () => {
  it('uses copy-on-write staging, lazy document materialization, and warm V8 isolate pooling', async () => {
    const output = createTempDir('craft-android-perf-')
    await init({ name: 'PerfApp', packageName: 'dev.craft.perfapp', output, runtimeDir: null, config: { renderer: 'native' } })

    const mutation = readFileSync(join(output, 'app/src/main/java/dev/craft/perfapp/CraftNativeMutation.kt'), 'utf8')
    const activity = readFileSync(join(output, 'app/src/main/java/dev/craft/perfapp/MainActivity.kt'), 'utf8')

    // No O(N) JSON stringification round-trip per node
    expect(mutation).not.toContain('JSONObject(props.toString())')
    expect(mutation).not.toContain('JSONObject(style.toString())')
    expect(mutation).not.toContain('JSONObject(events.toString())')
    expect(mutation).toContain('private class StagedNodes')
    expect(mutation).toContain('var reshaped = false')
    expect(mutation).toContain('val document: JSONObject? by lazy(LazyThreadSafetyMode.NONE)')

    // Warm V8 isolate pooling
    expect(activity).toContain('private val warmIsolates = ArrayDeque<JavaScriptIsolate>()')
    expect(activity).toContain('val isolate = acquireIsolate(engine)')
    expect(activity).toContain('drainWarmIsolates()')
  })

  it('compiles and executes copy-on-write CraftNativeMutationDocument with atomic rollback and lazy document', async () => {
    const mutationSource = readFileSync(join(import.meta.dir, '../templates/CraftNativeMutation.kt.template'), 'utf8')
      .replace(/^package \{\{PACKAGE_NAME\}\}\n/, '')
      .replace(/^import org\.json\.(?:JSONArray|JSONObject)\n/gm, '')

    await runKotlinFixture(`
class JSONArray {
    private val items = mutableListOf<Any?>()
    fun length(): Int = items.size
    fun opt(index: Int): Any? = items.getOrNull(index)
    fun put(value: Any?): JSONArray { items.add(value); return this }
}

class JSONObject {
    companion object {
        val NULL = Any()
    }
    private val values = linkedMapOf<String, Any?>()
    fun has(key: String): Boolean = values.containsKey(key)
    fun keys(): Iterator<String> = values.keys.iterator()
    fun opt(key: String): Any? = values[key]
    fun optString(key: String, fallback: String = ""): String = (values[key] as? String) ?: fallback
    fun optJSONArray(key: String): JSONArray? = values[key] as? JSONArray
    fun getJSONObject(key: String): JSONObject = values[key] as JSONObject
    fun getJSONArray(key: String): JSONArray = values[key] as JSONArray
    fun getString(key: String): String = values[key] as String
    fun put(key: String, value: Any?): JSONObject { values[key] = value; return this }
    fun remove(key: String): Any? = values.remove(key)
    override fun toString(): String = throw AssertionError("JSONObject.toString() must not be called in copy-on-write mutation path")
}

${mutationSource}

fun main() {
    val doc = CraftNativeMutationDocument()
    val children = JSONArray()
    for (i in 0 until 200) {
        children.put(JSONObject()
            .put("id", "item-\$i")
            .put("type", "Text")
            .put("props", JSONObject().put("text", "Item \$i"))
            .put("style", JSONObject().put("padding", i))
            .put("events", JSONObject())
            .put("children", JSONArray().put("Item \$i")))
    }
    doc.replace(JSONObject()
        .put("id", "root")
        .put("type", "View")
        .put("props", JSONObject())
        .put("style", JSONObject())
        .put("events", JSONObject())
        .put("children", children))

    // Single updateNode uses copy-on-write without reshaping and zero JSONObject.toString()
    val update = doc.apply(JSONObject()
        .put("batchId", "b1")
        .put("version", 1)
        .put("baseRevision", 0)
        .put("revision", 1)
        .put("operations", JSONArray().put(
            JSONObject()
                .put("op", "updateNode")
                .put("id", "item-42")
                .put("patch", JSONObject().put("props", JSONObject().put("text", "Updated 42")))
        )))
    check(update.revision == 1)
    check(update.updatedNodeIds == listOf("item-42"))
    check(!update.requiresFullRender)
    check(doc.node("item-42")!!.getJSONObject("props").getString("text") == "Updated 42")
    check(doc.node("item-41")!!.getJSONObject("props").getString("text") == "Item 41")

    // Atomic rollback on mid-batch failure leaves committed state untouched
    var failed = false
    try {
        doc.apply(JSONObject()
            .put("batchId", "b2")
            .put("version", 1)
            .put("baseRevision", 1)
            .put("revision", 2)
            .put("operations", JSONArray()
                .put(JSONObject().put("op", "updateNode").put("id", "item-42").put("patch", JSONObject().put("props", JSONObject().put("text", "Should Rollback"))))
                .put(JSONObject().put("op", "updateNode").put("id", "missing-node").put("patch", JSONObject()))
            ))
    } catch (e: CraftNativeMutationFailure) {
        failed = e.code == "UNKNOWN_NODE" && e.operationIndex == 1
    }
    check(failed) { "Expected atomic batch failure at index 1" }
    check(doc.revision == 1)
    check(doc.node("item-42")!!.getJSONObject("props").getString("text") == "Updated 42")

    // Structural operations (createNode + insertChild + moveChild + removeNode) still validate tree integrity
    val create = doc.apply(JSONObject()
        .put("batchId", "b3")
        .put("version", 1)
        .put("baseRevision", 1)
        .put("revision", 2)
        .put("operations", JSONArray()
            .put(JSONObject().put("op", "createNode").put("id", "item-new").put("node", JSONObject().put("type", "Text").put("text", "Fresh")))
            .put(JSONObject().put("op", "insertChild").put("parentId", "root").put("childId", "item-new").put("index", 0))
            .put(JSONObject().put("op", "moveChild").put("parentId", "root").put("childId", "item-new").put("index", 2))
            .put(JSONObject().put("op", "removeNode").put("id", "item-0"))
        ))
    check(create.revision == 2)
    check(!doc.containsNode("item-0"))
    check(doc.containsNode("item-new"))
    check(create.document!!.getJSONArray("children").length() == 200)
    println("PASS copy-on-write Android CraftNativeMutationDocument")
}
`)
  }, 180_000)

  it('passes NativeMutationTest and field-level CoW / incremental reachability edge cases on real org.json', async () => {
    const mutationSource = readFileSync(join(import.meta.dir, '../templates/CraftNativeMutation.kt.template'), 'utf8')
      .replace(/^package \{\{PACKAGE_NAME\}\}\n/, '')
    const nativeMutationTest = readFileSync(join(import.meta.dir, '../fixtures/native-navigation/NativeMutationTest.kt'), 'utf8')
      .replace(/^package [^\n]+\n/, '')

    await runKotlinFixture(`
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.fail
import org.junit.Test

${mutationSource.replace(/^import org\.json\.(?:JSONArray|JSONObject)\n/gm, '')}

${nativeMutationTest.replace(/^import [^\n]+\n/gm, '')}

fun main() {
    val suite = NativeMutationTest()
    suite.materializesTheCommittedRootWithoutAssumingItsProtocolId()
    suite.appliesAllOperationsWithStableOrdering()
    suite.preservesAuthoredKeysAcrossImportCreationUpdatesAndMoves()
    suite.reparentsChildAcrossParentsAtomically()
    suite.replacesKeyedListChildrenAtomically()
    suite.reparentingRetainsThePopupSubtreeAndAuthoredKeys()
    suite.rejectsWholeBatchWithDeterministicFailure()
    suite.rejectsInvalidTreeShapesWithoutAdvancingRevision()
    suite.keepsMapOverlayParentsAddressableForTargetedUpdates()

    // Adversarial edge cases for single-slot staging, field-level CoW, and O(1) incremental reachability
    val doc = CraftNativeMutationDocument()
    doc.replace(JSONObject("""
        {"id":"root","type":"View","props":{"role":"root"},"style":{"padding":4},"events":{"onLayout":"l"},"children":[
          {"id":"mid","type":"View","props":{"tag":"mid"},"style":{"margin":2},"children":[
            {"id":"a","type":"Text","props":{"text":"A"},"style":{"fontSize":12},"events":{"onPress":"pa"},"children":["A"]},
            {"id":"b","type":"Text","props":{"text":"B"},"style":{"fontSize":14},"children":["B"]}
          ]}
        ]}
    """.trimIndent()))

    fun batch(rev: Int, ops: String) = JSONObject("""
        {"version":1,"batchId":"edge-$rev","baseRevision":${'$'}{rev - 1},"revision":$rev,"operations":$ops}
    """.trimIndent())

    // 1. Field-level CoW rollback: mutate props, style, events, children across multiple ops then fail
    val beforeA = doc.node("a")!!
    var rolledBack = false
    try {
        doc.apply(batch(1, """[
            {"op":"updateNode","id":"a","patch":{"props":{"text":"Mutated"}}},
            {"op":"updateNode","id":"a","patch":{"style":{"fontSize":99},"events":{"onPress":"changed"},"children":["Mutated"]}},
            {"op":"updateNode","id":"b","patch":{"props":{"text":"B2"}}},
            {"op":"updateNode","id":"missing","patch":{"props":{}}}
        ]"""))
    } catch (e: CraftNativeMutationFailure) {
        rolledBack = e.code == "UNKNOWN_NODE" && e.operationIndex == 3
    }
    check(rolledBack)
    check(doc.node("a")!!.getJSONObject("props").getString("text") == "A")
    check(doc.node("a")!!.getJSONObject("style").getInt("fontSize") == 12)
    check(doc.node("a")!!.getJSONObject("events").getString("onPress") == "pa")
    check(doc.node("a")!!.getJSONArray("children").getString(0) == "A")
    check(beforeA.getJSONObject("props").getString("text") == "A")

    // 2. Detached 2-node subtree (parent+child created and linked, but never attached to root)
    var detachedSubtreeRejected = false
    try {
        doc.apply(batch(1, """[
            {"op":"createNode","id":"orphan-p","node":{"type":"View"}},
            {"op":"createNode","id":"orphan-c","node":{"type":"Text","text":"Hi"}},
            {"op":"insertChild","parentId":"orphan-p","childId":"orphan-c","index":0}
        ]"""))
    } catch (e: CraftNativeMutationFailure) {
        detachedSubtreeRejected = e.code == "INVALID_TREE" && e.operationIndex == null
    }
    check(detachedSubtreeRejected)
    check(!doc.containsNode("orphan-p") && !doc.containsNode("orphan-c"))

    // 3. Detached node + removeNode(root) must fail with MISSING_ROOT
    var missingRootRejected = false
    try {
        doc.apply(batch(1, """[
            {"op":"createNode","id":"orphan","node":{"type":"Text"}},
            {"op":"removeNode","id":"root"}
        ]"""))
    } catch (e: CraftNativeMutationFailure) {
        missingRootRejected = e.code == "MISSING_ROOT"
    }
    check(missingRootRejected)
    check(doc.containsNode("root"))

    // 4. replaceChildren cycle precedence: ancestor with non-null parent must fail with CYCLE (not NODE_ATTACHED)
    doc.apply(batch(1, """[
        {"op":"createNode","id":"leaf-container","node":{"type":"View"}},
        {"op":"insertChild","parentId":"mid","childId":"leaf-container","index":2}
    ]"""))
    var cyclePrecedence = false
    try {
        doc.apply(batch(2, """[
            {"op":"replaceChildren","parentId":"leaf-container","children":["mid"]}
        ]"""))
    } catch (e: CraftNativeMutationFailure) {
        cyclePrecedence = e.code == "CYCLE" && e.operationIndex == 0
    }
    check(cyclePrecedence)

    // 5. Remove + recreate same ID in one batch (attached succeeds; unattached fails with INVALID_TREE)
    var reuseUnattachedFailed = false
    try {
        doc.apply(batch(2, """[
            {"op":"removeNode","id":"b"},
            {"op":"createNode","id":"b","node":{"type":"Text","text":"Detached B"}}
        ]"""))
    } catch (e: CraftNativeMutationFailure) {
        reuseUnattachedFailed = e.code == "INVALID_TREE"
    }
    check(reuseUnattachedFailed)
    check(doc.node("b")!!.getJSONArray("children").getString(0) == "B")

    val vRootBefore = doc.nodeVersion("root")!!
    val vMidBefore = doc.nodeVersion("mid")!!
    doc.apply(batch(2, """[
        {"op":"removeNode","id":"b"},
        {"op":"createNode","id":"b","node":{"type":"Text","text":"Reborn B"}},
        {"op":"replaceChildren","parentId":"mid","children":["b","a","leaf-container"]}
    ]"""))
    check(doc.node("b")!!.getJSONArray("children").getString(0) == "Reborn B")
    check(doc.nodeVersion("root")!! > vRootBefore)
    check(doc.nodeVersion("mid")!! > vMidBefore)
    check(doc.nodeVersion("b")!! == doc.nodeVersion("root")!!)

    // 6. Pure reorder + double replaceChildren in one batch + ancestor version bump on multi-sibling update
    val vRootBefore3 = doc.nodeVersion("root")!!
    doc.apply(batch(3, """[
        {"op":"replaceChildren","parentId":"mid","children":["leaf-container","a","b"]},
        {"op":"replaceChildren","parentId":"mid","children":["a","b"]}
    ]"""))
    check(!doc.containsNode("leaf-container"))
    check(doc.nodeVersion("root")!! > vRootBefore3)
    val midKids = doc.node("mid")!!.getJSONArray("children")
    check(midKids.length() == 2 && midKids.getJSONObject(0).getString("id") == "a" && midKids.getJSONObject(1).getString("id") == "b")

    println("PASS NativeMutationTest + adversarial CoW/reachability edge cases")
}
`, ['org.json:json:20240303', 'junit:junit:4.13.2'])
  }, 180_000)
})

describe('Android minimalism', () => {
  it('omits heavy Gradle dependencies, optional Kotlin files, and unused manifest entries by default', async () => {
    const webDir = createTempDir('craft-android-min-web-')
    await init({ name: 'LeanWeb', packageName: 'dev.craft.leanweb', output: webDir, runtimeDir: null })

    const webGradle = readFileSync(join(webDir, 'app/build.gradle.kts'), 'utf8')
    const webManifest = readFileSync(join(webDir, 'app/src/main/AndroidManifest.xml'), 'utf8')
    const webJava = join(webDir, 'app/src/main/java/dev/craft/leanweb')

    // Heavy dependencies omitted when disabled
    for (const dep of [
      'com.android.billingclient:billing',
      'com.google.android.gms:play-services-location',
      'com.google.android.play:review',
      'androidx.biometric:biometric',
      'com.google.mlkit:',
      'play-services-maps',
      'org.maplibre.gl:android-sdk',
    ]) {
      expect(webGradle).not.toContain(dep)
    }
    expect(webGradle).toContain('androidx.webkit:webkit:1.12.1')

    // Optional Kotlin files omitted when disabled
    expect(existsSync(join(webJava, 'CraftHeartRate.kt'))).toBe(false)
    expect(existsSync(join(webJava, 'CraftHeartRateCore.kt'))).toBe(false)
    expect(existsSync(join(webJava, 'CraftBiometricVault.kt'))).toBe(false)
    expect(existsSync(join(webJava, 'CraftCrashReporter.kt'))).toBe(false)
    expect(existsSync(join(webDir, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'))).toBe(false)

    // Manifest omits unused queries, uses-feature, and crash reporter provider
    expect(webManifest).not.toContain('<queries>')
    expect(webManifest).not.toContain('android.hardware.camera')
    expect(webManifest).not.toContain('android.hardware.location.gps')
    expect(webManifest).not.toContain('CraftCrashReporterInit')

    // [C2] Zero dangling imports/references to pruned Gradle SDKs in minimal WebView and Native Kotlin files
    expect(webGradle).not.toContain('androidx.security:security-crypto')
    const webBridge = readFileSync(join(webJava, 'CraftBridge.kt'), 'utf8')
    const webCraftNative = readFileSync(join(webDir, 'app/src/main/java/com/craft/runtime/CraftNative.kt'), 'utf8')
    for (const forbidden of [
      'androidx.biometric.',
      'com.google.android.gms.location.',
      'com.google.android.gms.common.',
      'com.google.android.play.core.review.',
      'com.android.billingclient.',
      'com.google.mlkit.',
      'androidx.security.crypto.',
      'CraftBiometricVault',
    ]) {
      expect(webBridge).not.toContain(forbidden)
      expect(webCraftNative).not.toContain(forbidden)
    }

    // Native minimal app also omits androidx.webkit, CraftBluetooth, CraftNativeMotion, CraftNativeSounds, and pruned SDK imports
    const nativeDir = createTempDir('craft-android-min-native-')
    await init({ name: 'LeanNative', packageName: 'dev.craft.leannative', output: nativeDir, runtimeDir: null, config: { renderer: 'native' } })
    const nativeGradle = readFileSync(join(nativeDir, 'app/build.gradle.kts'), 'utf8')
    const nativeJava = join(nativeDir, 'app/src/main/java/dev/craft/leannative')
    const nativeCaps = readFileSync(join(nativeJava, 'CraftNativeCapabilities.kt'), 'utf8')
    expect(nativeGradle).not.toContain('androidx.webkit:webkit')
    expect(nativeGradle).not.toContain('androidx.security:security-crypto')
    expect(nativeCaps).not.toContain('androidx.biometric.')
    expect(nativeCaps).not.toContain('CraftBiometricVault')
    expect(nativeCaps).not.toContain('androidx.security.crypto.')
    expect(existsSync(join(nativeJava, 'CraftBluetooth.kt'))).toBe(false)
    expect(existsSync(join(nativeJava, 'CraftNativeMotion.kt'))).toBe(false)
    expect(existsSync(join(nativeJava, 'CraftNativeSounds.kt'))).toBe(false)

    // Helper functions emit entries only when configured
    expect(renderAndroidQueries({ appName: 'A', packageName: 'a.b' })).toBe('')
    expect(renderAndroidQueries({ appName: 'A', packageName: 'a.b', enableTextToSpeech: true })).toContain('TTS_SERVICE')
    // A native app always offers `speech`, so it always declares the engine query.
    expect(renderAndroidQueries({ appName: 'A', packageName: 'a.b', renderer: 'native' })).toContain('TTS_SERVICE')
    expect(renderAndroidUsesFeatures({ appName: 'A', packageName: 'a.b' })).toBe('')
    expect(renderAndroidUsesFeatures({ appName: 'A', packageName: 'a.b', enableCamera: true, enableGeolocation: true })).toContain('android.hardware.camera')
    expect(renderAndroidUsesFeatures({ appName: 'A', packageName: 'a.b', enableCamera: true, enableGeolocation: true })).toContain('android.hardware.location.gps')
  })

  it('includes gated Gradle dependencies and optional Kotlin files when features are enabled', async () => {
    const fullDir = createTempDir('craft-android-full-')
    await init({
      name: 'FullApp',
      packageName: 'dev.craft.fullapp',
      output: fullDir,
      runtimeDir: null,
      config: {
        enableBiometric: true,
        enableGeolocation: true,
        enableInAppPurchase: true,
        enableAppReview: true,
        enableMLKit: true,
        enableHeartRate: true,
        crashReporting: { key: 'bughq_test' },
      },
    })
    const gradle = readFileSync(join(fullDir, 'app/build.gradle.kts'), 'utf8')
    const java = join(fullDir, 'app/src/main/java/dev/craft/fullapp')
    expect(gradle).toContain('androidx.biometric:biometric:1.1.0')
    expect(gradle).toContain('com.google.android.gms:play-services-location:21.1.0')
    expect(gradle).toContain('com.google.android.play:review:2.0.1')
    expect(gradle).toContain('com.android.billingclient:billing:6.1.0')
    expect(gradle).toContain('com.google.mlkit:barcode-scanning:17.3.0')
    expect(existsSync(join(java, 'CraftBiometricVault.kt'))).toBe(true)
    expect(existsSync(join(java, 'CraftHeartRate.kt'))).toBe(true)
    expect(existsSync(join(java, 'CraftHeartRateCore.kt'))).toBe(true)
    expect(existsSync(join(java, 'CraftCrashReporter.kt'))).toBe(true)
    expect(existsSync(join(fullDir, 'app/src/main/java/com/craft/runtime/LocationRecordingService.kt'))).toBe(true)
    const fullBridge = readFileSync(join(java, 'CraftBridge.kt'), 'utf8')
    expect(fullBridge).toContain('import androidx.biometric.BiometricPrompt')
    expect(fullBridge).toContain('import com.google.android.gms.location.LocationServices')
    expect(fullBridge).toContain('import com.google.android.play.core.review.ReviewManagerFactory')
    expect(fullBridge).toContain('import com.android.billingclient.api.*')
    expect(fullBridge).toContain('import com.google.mlkit.vision.label.ImageLabeling')
  })

  it('carries v0.0.565 secure values over only in apps with secure storage', async () => {
    // fixtures/native-navigation/NativeSecureStorageMigrationTest.kt seeds the
    // real v0.0.565 format on a device; this checks what each app is given.
    const on = createTempDir('craft-android-secure-migration-on-')
    await init({ name: 'SecureOn', packageName: 'dev.craft.secureon', output: on, runtimeDir: null, config: { enableSecureStorage: true } })
    const onPrefs = readFileSync(join(on, 'app/src/main/java/dev/craft/secureon/CraftSecurePreferences.kt'), 'utf8')
    expect(readFileSync(join(on, 'app/build.gradle.kts'), 'utf8')).toContain('implementation("androidx.security:security-crypto:1.1.0-alpha06")')
    expect(onPrefs).toContain('androidx.security.crypto.EncryptedSharedPreferences.create(')
    expect(onPrefs).toContain('also { migrateLegacy(appContext, prefsName, prefs, it) }')
    expect(onPrefs).toContain('"__androidx_security_crypto_encrypted_prefs_key_keyset__"')
    const onBridge = readFileSync(join(on, 'app/src/main/java/dev/craft/secureon/CraftBridge.kt'), 'utf8')
    expect(onBridge).toContain('"craft_shared_$group" else "craft_shared"')
    expect(onBridge).toContain('if (editor.commit()) plain.edit().clear().commit()')

    const off = createTempDir('craft-android-secure-migration-off-')
    await init({ name: 'SecureOff', packageName: 'dev.craft.secureoff', output: off, runtimeDir: null, config: { renderer: 'native' } })
    const offPrefs = readFileSync(join(off, 'app/src/main/java/dev/craft/secureoff/CraftSecurePreferences.kt'), 'utf8')
    expect(readFileSync(join(off, 'app/build.gradle.kts'), 'utf8')).not.toContain('androidx.security:security-crypto')
    expect(offPrefs).not.toContain('androidx.security.crypto')
    expect(offPrefs).toContain('private fun readLegacy(context: Context, prefsName: String): Map<String, *>? = null')
    expect(offPrefs).not.toContain('CRAFT_SECURE_MIGRATION')
  })

  it('stands an inert stub in for every pruned class the always-emitted host still names', async () => {
    const java = (dir: string, pkg: string) => join(dir, 'app/src/main/java', ...pkg.split('.'))
    const runtime = (dir: string) => join(dir, 'app/src/main/java/com/craft/runtime')
    // Every class the host, services, capabilities or bridge name, and the
    // generated sources must declare it: the minimal apps compiled only on a
    // runtime flag before, and failed to compile once the files were pruned.
    const names = ['CraftCrashReporter', 'CraftHeartRate', 'CraftHeartRateException', 'CraftBluetooth', 'CraftNativeSounds', 'CraftNativeMotion',
      'CraftNativeBarometer', 'CraftNativePedometer', 'CraftAndroidMotionSource', 'CraftLocationRecordingStore', 'LocationRecordingService',
      'CraftRecordingException', 'CraftNativeMapView']
    const sources = (dir: string) => [...new Bun.Glob('**/*.kt').scanSync({ cwd: join(dir, 'app/src/main/java'), absolute: true })]
      .map(path => readFileSync(path, 'utf8')).join('\n')
    const declares = (source: string, name: string) => new RegExp(`\\b(?:class|object|interface) ${name}\\b`).test(source)
    const uses = (source: string, name: string) => source.split('\n').some(line => !/^\s*(?:\/\/|\*|\/\*)/.test(line) && new RegExp(`\\b${name}\\b`).test(line.replace(/\/\/.*$/, '')))
    const real = ['CraftBluetooth.kt', 'CraftNativeMotion.kt', 'CraftNativeSounds.kt', 'CraftCrashReporter.kt', 'CraftHeartRate.kt']

    const off = createTempDir('craft-android-stubs-off-')
    // Maps are the one feature a native app has unless it says otherwise.
    await init({ name: 'StubsOff', packageName: 'dev.craft.stubsoff', output: off, runtimeDir: null, config: { renderer: 'native', enableMaps: false } })
    const offJava = java(off, 'dev.craft.stubsoff')
    const offGradle = readFileSync(join(off, 'app/build.gradle.kts'), 'utf8')
    const offSources = sources(off)
    for (const file of real) expect(existsSync(join(offJava, file))).toBe(false)
    expect(existsSync(join(runtime(off), 'LocationRecordingService.kt'))).toBe(false)
    expect(existsSync(join(runtime(off), 'CraftRecordingPressure.kt'))).toBe(false)
    // Results the stubs return are refusals, not silent successes.
    const featureStubs = readFileSync(join(offJava, 'CraftFeatureStubs.kt'), 'utf8')
    for (const message of ['Bluetooth is disabled', 'Motion sensors are disabled', 'Sounds are disabled', 'Heart rate is disabled'])
      expect(featureStubs).toContain(message)
    expect(featureStubs).toContain('"CAPABILITY_DISABLED"')
    expect(readFileSync(join(runtime(off), 'CraftRuntimeStubs.kt'), 'utf8')).toContain('CAPABILITY_DISABLED')
    expect(readFileSync(join(offJava, 'CraftNativeServices.kt'), 'utf8')).toContain('done(failure("CAPABILITY_DISABLED", "Location is disabled"))')
    // No SDK behind a disabled feature, and no source that still needs one.
    for (const dep of ['play-services-location', 'play-services-maps', 'org.maplibre.gl']) expect(offGradle).not.toContain(dep)
    for (const sdk of ['com.google.android.gms.location', 'com.google.android.gms.maps', 'org.maplibre.android']) expect(offSources).not.toContain(sdk)
    expect(readFileSync(join(off, 'app/src/main/AndroidManifest.xml'), 'utf8')).not.toContain('CraftCrashReporterInit')
    for (const name of names) if (uses(offSources, name)) expect({ name, declared: declares(offSources, name) }).toEqual({ name, declared: true })

    // A native app that sets no map flag keeps the map host it had in v0.0.565.
    const plain = createTempDir('craft-android-maps-default-')
    await init({ name: 'MapsDefault', packageName: 'dev.craft.mapsdefault', output: plain, runtimeDir: null, config: { renderer: 'native' } })
    expect(readFileSync(join(plain, 'app/build.gradle.kts'), 'utf8')).toContain('play-services-maps')
    expect(sources(plain)).toContain('com.google.android.gms.maps')

    // A barometer without location records no route, so it has no pressure journal to keep.
    const baro = createTempDir('craft-android-stubs-barometer-')
    await init({ name: 'StubsBaro', packageName: 'dev.craft.stubsbaro', output: baro, runtimeDir: null, config: { renderer: 'native', enableBarometer: true } })
    expect(existsSync(join(runtime(baro), 'CraftRecordingPressure.kt'))).toBe(false)
    const baroSources = sources(baro)
    for (const name of names) if (uses(baroSources, name)) expect({ name, declared: declares(baroSources, name) }).toEqual({ name, declared: true })

    const web = createTempDir('craft-android-stubs-web-')
    await init({ name: 'StubsWeb', packageName: 'dev.craft.stubsweb', output: web, runtimeDir: null })
    const webSources = sources(web)
    expect(readFileSync(join(java(web, 'dev.craft.stubsweb'), 'CraftFeatureStubs.kt'), 'utf8')).toContain('internal object CraftCrashReporter')
    for (const name of names) if (uses(webSources, name)) expect({ name, declared: declares(webSources, name) }).toEqual({ name, declared: true })

    const on = createTempDir('craft-android-stubs-on-')
    await init({ name: 'StubsOn', packageName: 'dev.craft.stubson', output: on, runtimeDir: null, config: {
      renderer: 'native', enableBluetooth: true, enableMotionSensors: true, enableSounds: true, enableHeartRate: true, enableGeolocation: true,
      mapProvider: 'maplibre', crashReporting: { key: 'bughq_test' },
    } })
    const onJava = java(on, 'dev.craft.stubson')
    for (const file of real) expect(existsSync(join(onJava, file))).toBe(true)
    expect(existsSync(join(onJava, 'CraftFeatureStubs.kt'))).toBe(false)
    expect(existsSync(join(runtime(on), 'CraftRuntimeStubs.kt'))).toBe(false)
    expect(existsSync(join(runtime(on), 'LocationRecordingService.kt'))).toBe(true)
    expect(existsSync(join(runtime(on), 'CraftRecordingPressure.kt'))).toBe(true)
    const onGradle = readFileSync(join(on, 'app/build.gradle.kts'), 'utf8')
    expect(onGradle).toContain('com.google.android.gms:play-services-location')
    expect(onGradle).toContain('org.maplibre.gl:android-sdk')
    expect(readFileSync(join(onJava, 'MainActivity.kt'), 'utf8')).toContain('import org.maplibre.android.maps.MapView')
    expect(readFileSync(join(onJava, 'CraftNativeServices.kt'), 'utf8')).toContain('locationClient.requestLocationUpdates')
  })

  it('enforces Pass 3 security, SQLite, networking, thread pool, bitmap, and APK minimalism hardening', async () => {
    const webDir = createTempDir('craft-android-pass3-web-')
    await init({ name: 'Pass3Web', packageName: 'dev.craft.pass3web', output: webDir, runtimeDir: null })
    const webJava = join(webDir, 'app/src/main/java/dev/craft/pass3web')
    const webBridge = readFileSync(join(webJava, 'CraftBridge.kt'), 'utf8')
    const webActivity = readFileSync(join(webJava, 'MainActivity.kt'), 'utf8')
    const webAppLinks = readFileSync(join(webJava, 'CraftAppLinks.kt'), 'utf8')
    const webSecurePrefs = readFileSync(join(webJava, 'CraftSecurePreferences.kt'), 'utf8')
    const webGradle = readFileSync(join(webDir, 'app/build.gradle.kts'), 'utf8')
    const webGradleProps = readFileSync(join(webDir, 'gradle.properties'), 'utf8')

    // CraftSecurePreferences: empty-string fix, v2 AAD key-binding, v1 fallback, cached SecretKey
    expect(webSecurePrefs).toContain('if (payload.size < GCM_IV_LENGTH + GCM_TAG_BYTES)')
    expect(webSecurePrefs).not.toContain('if (payload.size <= GCM_IV_LENGTH + GCM_TAG_BYTES)')
    expect(webSecurePrefs).toContain('cipher.updateAAD(aad.toByteArray(Charsets.UTF_8))')
    expect(webSecurePrefs).toContain('"$prefsName:$key"')
    expect(webSecurePrefs).toContain('private const val VALUE_PREFIX_V2 = "v2:"')
    expect(webSecurePrefs).toContain('private const val VALUE_PREFIX_V1 = "v1:"')
    expect(webSecurePrefs).toContain('@Volatile\n    private var cachedKey: SecretKey? = null')
    expect(webSecurePrefs).toContain('synchronized(keyLock)')

    // requireTrustedPage across ALL sensitive @JavascriptInterface methods
    for (const method of [
      'authenticate', 'biometricCredential', 'clipboardRead', 'clipboardWrite',
      'getContacts', 'addContact', 'pickContact', 'getCalendarEvents',
      'createCalendarEvent', 'deleteCalendarEvent', 'getCurrentPosition',
      'watchPosition', 'startLocationRecording', 'readLocationRecording',
      'recordingAction', 'openCamera', 'pickImage', 'pickFile',
      'startAudioRecording', 'startVideoRecording', 'takeScreenshot',
      'startBluetoothScan', 'heartRate', 'requestFitnessAuthorization',
      'getFitnessData', 'saveHealthWorkout', 'purchase', 'getProducts',
      'restorePurchases', 'setAuthPersistence', 'openPDF', 'getInitialURL',
      'classifyImage', 'detectObjects', 'recognizeText', 'share',
      'requestReview', 'setFlashlight', 'startMotionUpdates',
    ]) {
      expect(webBridge).toContain(`if (!requireTrustedPage("${method}"))`)
    }

    // CraftBridge SQLite hardening & serialized access + typed columns
    expect(webBridge).toContain('private fun validateSqlStatement(sql: String): String?')
    expect(webBridge).toContain('enableWriteAheadLogging()')
    expect(webBridge).toContain('PRAGMA busy_timeout = 5000')
    expect(webBridge).toContain('private const val DB_MAX_ROWS = 10_000')
    expect(webBridge).toContain('private const val DB_MAX_BYTES = 16 * 1024 * 1024')
    expect(webBridge).toContain('Cursor.FIELD_TYPE_BLOB')
    expect(webBridge).toContain('sharedDatabaseExecutor().execute')

    // MainActivity removes OnGlobalLayoutListener in onDestroy
    expect(webActivity).toContain('private var decorGlobalLayoutListener: ViewTreeObserver.OnGlobalLayoutListener? = null')
    expect(webActivity).toContain('removeOnGlobalLayoutListener(listener)')

    // Minimal WebView APK reductions
    expect(webGradle).not.toContain('viewBinding = true')
    expect(webGradle).not.toContain('androidx.recyclerview:recyclerview:1.3.2')
    expect(webGradle).not.toContain('androidx.browser:browser:1.8.0')
    expect(webGradle).toContain('META-INF/*.kotlin_module')
    expect(webGradle).toContain('DebugProbesKt.bin')
    expect(webGradleProps).toContain('android.enableR8.fullMode=true')
    expect(webAppLinks).not.toContain('androidx.browser.')
    expect(existsSync(join(webJava, 'CraftNativeNotificationReceiver.kt'))).toBe(false)
    expect(existsSync(join(webDir, 'app/src/main/java/com/craft/runtime/CraftRecordingPressure.kt'))).toBe(false)

    // Full WebView build reuses vaultExecutor & downsamples ML Kit bitmaps
    const fullWebDir = createTempDir('craft-android-pass3-fullweb-')
    await init({
      name: 'Pass3Full',
      packageName: 'dev.craft.pass3full',
      output: fullWebDir,
      runtimeDir: null,
      config: { enableBiometric: true, enableMLKit: true, enableBrowser: true },
    })
    const fullBridge = readFileSync(join(fullWebDir, 'app/src/main/java/dev/craft/pass3full/CraftBridge.kt'), 'utf8')
    const fullCraftNative = readFileSync(join(fullWebDir, 'app/src/main/java/com/craft/runtime/CraftNative.kt'), 'utf8')
    const fullGradle = readFileSync(join(fullWebDir, 'app/build.gradle.kts'), 'utf8')
    expect(fullGradle).toContain('androidx.browser:browser:1.8.0')
    expect(fullBridge).toContain('sharedVaultExecutor().execute')
    expect(fullBridge).not.toContain('Executors.newSingleThreadExecutor().let')
    expect(fullBridge).toContain('private fun decodeBoundedMlBitmap(imageBase64: String): Bitmap')
    expect(fullCraftNative).toContain('private fun decodeBoundedMlBitmap(imageBase64: String): Bitmap')

    // Native app: bounded ThreadPoolExecutor, hardened SQLite, redirect/CRLF/size caps, bounded icon loader, pruned files
    const nativeDir = createTempDir('craft-android-pass3-native-')
    await init({ name: 'Pass3Native', packageName: 'dev.craft.pass3native', output: nativeDir, runtimeDir: null, config: { renderer: 'native' } })
    const nativeJava = join(nativeDir, 'app/src/main/java/dev/craft/pass3native')
    const nativeCaps = readFileSync(join(nativeJava, 'CraftNativeCapabilities.kt'), 'utf8')
    const nativeShell = readFileSync(join(nativeJava, 'CraftNativeShell.kt'), 'utf8')
    const nativeGradle = readFileSync(join(nativeDir, 'app/build.gradle.kts'), 'utf8')

    expect(nativeGradle).toContain('androidx.recyclerview:recyclerview:1.3.2')
    expect(nativeGradle).toContain('androidx.browser:browser:1.8.0')
    expect(existsSync(join(nativeJava, 'CraftHealthConnect.kt'))).toBe(false)
    expect(existsSync(join(nativeDir, 'app/src/main/java/com/craft/runtime/CraftRecordingPressure.kt'))).toBe(false)

    expect(nativeCaps).not.toContain('Executors.newCachedThreadPool()')
    expect(nativeCaps).toContain('ThreadPoolExecutor(')
    expect(nativeCaps).toContain('LinkedBlockingQueue(256)')
    // More than two requests at once: a pool only grows past its core when the queue is full.
    expect(nativeCaps).toContain('private val networkExecutor = ThreadPoolExecutor(\n        16,\n        16,')
    expect(nativeCaps).toContain('allowCoreThreadTimeOut(true)')
    expect(nativeCaps).toContain('instanceFollowRedirects = false')
    expect(nativeCaps).not.toContain('instanceFollowRedirects = true')
    expect(nativeCaps).toContain('private const val CRAFT_NATIVE_MAX_REDIRECTS = 5')
    expect(nativeCaps).toContain('private const val CRAFT_NATIVE_DOWNLOAD_MAX_BYTES = 100L * 1024 * 1024')
    expect(nativeCaps).toContain('private fun validateHttpHeader(name: String, value: String): String?')
    expect(nativeCaps).toContain('isSensitiveRedirectHeader(name)')
    expect(nativeCaps).toContain('private fun validateSqlStatement(sql: String): String?')
    expect(nativeCaps).toContain('enableWriteAheadLogging()')
    expect(nativeCaps).toContain('PRAGMA busy_timeout = 5000')
    expect(nativeCaps).toContain('private const val CRAFT_NATIVE_DB_MAX_ROWS = 10_000')
    expect(nativeCaps).toContain('private const val CRAFT_NATIVE_DB_MAX_BYTES = 16 * 1024 * 1024')

    expect(nativeShell).toContain('private val craftTabIconExecutor = ThreadPoolExecutor(')
    expect(nativeShell).toContain('CRAFT_TAB_ICON_MAX_BYTES')
    expect(nativeShell).toContain('inJustDecodeBounds = true')
    expect(nativeShell).toContain('inSampleSize = sample')
    expect(nativeShell).toContain('if (scaled !== bitmap) bitmap.recycle()')
    expect(nativeShell).not.toContain('androidx.security.crypto')
    expect(nativeShell).toContain('CraftSecurePreferences.create(appContext, "craft_secure_prefs")')
    expect(nativeShell).toContain('if (!parsed.protocol.equals("https", true) || parsed.host.isNullOrBlank() || !parsed.userInfo.isNullOrEmpty())')
    expect(nativeShell).toContain('if (!staging.renameTo(target) && !(target.delete() && staging.renameTo(target)))')

    expect(fullBridge).toContain('if (scheme == "https") return uri.userInfo.isNullOrEmpty()')
    expect(fullBridge).toContain('tempFile = File.createTempFile(".craft-save-", ".tmp", parentDir)')
    expect(fullBridge).toContain('private fun releaseAudioRecorder(deleteFile: Boolean)')
    expect(fullBridge).toContain('releaseAudioRecorder(deleteFile = true)')
    expect(fullBridge).toContain('recorded?.delete()')
  })
})
