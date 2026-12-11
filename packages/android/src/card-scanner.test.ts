import { afterAll, describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { init } from './index'
import { runKotlinFixture } from './testing'
import { createTempDir, removeAllTempDirs } from '../../typescript/src/temp-dir'

const TEMPLATES_DIR = join(import.meta.dir, '..', 'templates')

afterAll(removeAllTempDirs)

function extractKotlinCardParser(): string {
  const source = readFileSync(join(TEMPLATES_DIR, 'CraftNativeCapabilities.kt.template'), 'utf8')
  const start = source.indexOf('internal object CraftCardTextParser {')
  const end = source.indexOf('\n// CRAFT_CARD_SCANNER_CLASS_START')
  if (start === -1 || end === -1 || end <= start) {
    throw new Error('Could not locate CraftCardTextParser in CraftNativeCapabilities.kt.template')
  }
  return source.slice(start, end)
}

describe('Android native camera card scanner (#662)', () => {
  it('compiles and executes the shipped Kotlin CraftCardTextParser for PAN, expiry, deliberate back-side CVC, and result shaping', async () => {
    const parserSource = extractKotlinCardParser()
    await runKotlinFixture(`
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

${parserSource}

fun main() {
    check(CraftCardTextParser.isValidLuhn("4242424242424242")) { "valid Visa PAN" }
    check(CraftCardTextParser.isValidLuhn("378282246310005")) { "valid Amex PAN" }
    check(!CraftCardTextParser.isValidLuhn("4242424242424243")) { "invalid Luhn" }
    check(!CraftCardTextParser.isValidLuhn("123456")) { "short PAN rejected" }

    check(CraftCardTextParser.expectedCvcLength("378282246310005") == 4) { "Amex 4-digit CVC" }
    check(CraftCardTextParser.expectedCvcLength("4242424242424242") == 3) { "Visa 3-digit CVC" }

    val groupedPan = CraftCardTextParser.extractCardNumber(listOf("VISA", "4242 4242 4242 4242", "VALID THRU 08/29"))
    check(groupedPan == "4242424242424242") { "groupedPan=$groupedPan" }
    val stackedPan = CraftCardTextParser.extractCardNumber(listOf("4242", "4242", "4242", "4242"))
    check(stackedPan == "4242424242424242") { "stackedPan=$stackedPan" }
    check(CraftCardTextParser.extractCardNumber(listOf("4242 4242 4242 4243")) == null) { "reject invalid PAN" }

    val exp = CraftCardTextParser.extractCardExpiry(listOf("MEMBER SINCE 01/21", "VALID THRU 08/29"), 2026)
    check(exp == (8 to 2029)) { "exp=$exp" }
    val exp4 = CraftCardTextParser.extractCardExpiry(listOf("EXP 12/2031"), 2026)
    check(exp4 == (12 to 2031)) { "exp4=$exp4" }

    check(CraftCardTextParser.extractBackSideCvc(listOf("AUTHORIZED SIGNATURE", "4242 731"), groupedPan) == "731")
    check(CraftCardTextParser.extractBackSideCvc(listOf("SECURITY CODE: 914"), groupedPan) == "914")
    check(CraftCardTextParser.extractBackSideCvc(listOf("CID 8412"), "378282246310005") == "8412")
    check(CraftCardTextParser.extractBackSideCvc(listOf("CALL 800-555-0199", "08/29", "4242"), groupedPan) == null)

    val complete = CraftCardTextParser.buildResult(groupedPan, 8, 2029, "731", captureCvc = true)
    check(!complete.getBoolean("cancelled"))
    check(!complete.getBoolean("partial"))
    check(complete.getJSONArray("capturedFields").length() == 3)
    check(complete.getString("cvc") == "731")

    val frontOnly = CraftCardTextParser.buildResult(groupedPan, 8, 2029, null, captureCvc = true)
    check(frontOnly.getBoolean("partial"))
    check(frontOnly.getJSONArray("capturedFields").length() == 2)
    check(!frontOnly.has("cvc"))

    val noCvcRequested = CraftCardTextParser.buildResult(groupedPan, 8, 2029, "731", captureCvc = false)
    check(!noCvcRequested.getBoolean("partial"))
    check(!noCvcRequested.has("cvc"))

    val manual = CraftCardTextParser.buildResult(null, null, null, null, captureCvc = false, cancelled = true, manualFallback = true)
    check(manual.getBoolean("cancelled"))
    check(manual.getBoolean("manualFallback"))
    check(manual.getJSONArray("capturedFields").length() == 0)
}
`, ['org.json:json:20240303'])
  }, 30_000)

  it('gates CAMERA permission, CameraX/ML Kit Gradle dependencies, FLAG_SECURE scanner, and JS bridge on enableCardScanner', async () => {
    const onDir = createTempDir('craft-android-card-on-')
    const offDir = createTempDir('craft-android-card-off-')

    await init({
      name: 'CardOn',
      packageName: 'dev.craft.cardon',
      output: onDir,
      runtimeDir: null,
      config: { renderer: 'native', enableCardScanner: true },
    })
    await init({
      name: 'CardOff',
      packageName: 'dev.craft.cardoff',
      output: offDir,
      runtimeDir: null,
      config: { renderer: 'native', enableCardScanner: false },
    })

    const manifestOn = readFileSync(join(onDir, 'app/src/main/AndroidManifest.xml'), 'utf8')
    const manifestOff = readFileSync(join(offDir, 'app/src/main/AndroidManifest.xml'), 'utf8')
    expect(manifestOn).toContain('android.permission.CAMERA')
    expect(manifestOn).toContain('android.hardware.camera')
    expect(manifestOff).not.toContain('android.permission.CAMERA')
    expect(manifestOff).not.toContain('android.hardware.camera')

    const gradleOn = readFileSync(join(onDir, 'app/build.gradle.kts'), 'utf8')
    const gradleOff = readFileSync(join(offDir, 'app/build.gradle.kts'), 'utf8')
    expect(gradleOn).toContain('androidx.camera:camera-core:1.4.2')
    expect(gradleOn).toContain('androidx.camera:camera-camera2:1.4.2')
    expect(gradleOn).toContain('androidx.camera:camera-lifecycle:1.4.2')
    expect(gradleOn).toContain('androidx.camera:camera-view:1.4.2')
    expect(gradleOn).toContain('com.google.mlkit:text-recognition:16.0.1')
    expect(gradleOff).not.toContain('androidx.camera:camera-')
    expect(gradleOff).not.toContain('com.google.mlkit:text-recognition')

    const capsOn = readFileSync(join(onDir, 'app/src/main/java/dev/craft/cardon/CraftNativeCapabilities.kt'), 'utf8')
    const capsOff = readFileSync(join(offDir, 'app/src/main/java/dev/craft/cardoff/CraftNativeCapabilities.kt'), 'utf8')
    expect(capsOn).toContain('if (config.optBoolean("enableCardScanner")) put("cardScanner")')
    expect(capsOn).toContain('class CraftNativeCardScannerSession')
    expect(capsOn).toContain('WindowManager.LayoutParams.FLAG_SECURE')
    expect(capsOn).toContain('clearSensitiveState()')
    expect(capsOn).toContain('interruptForBackground()')
    // Ensure scanner code never logs OCR text, PAN, or CVC
    const scannerBlock = capsOn.slice(capsOn.indexOf('internal object CraftCardTextParser {'))
    expect(scannerBlock).not.toMatch(/android\.util\.Log\.|Log\.[dviwe]\s*\(|println\s*\(/)

    // Disabled builds strip CameraX/ML Kit imports and scanner session class cleanly
    expect(capsOff).not.toContain('import androidx.camera.')
    expect(capsOff).not.toContain('import com.google.mlkit.vision.text.')
    expect(capsOff).not.toContain('class CraftNativeCardScannerSession')
    expect(capsOff).toContain('Card scanner is disabled')
    expect(capsOff).toContain('fun onCardScannerPermissions(')
    expect(capsOff).toContain('fun onActivityBackgrounded()')

    const shellOn = readFileSync(join(onDir, 'app/src/main/java/dev/craft/cardon/CraftNativeShell.kt'), 'utf8')
    expect(shellOn).toContain("__stxNativeBridge.capabilities.indexOf('cardScanner') >= 0")
    expect(shellOn).toContain("nativeRequest('CardScanner', 'isSupported'")
    expect(shellOn).toContain("nativeRequest('CardScanner', 'scan'")

    const activityOn = readFileSync(join(onDir, 'app/src/main/java/dev/craft/cardon/MainActivity.kt'), 'utf8')
    expect(activityOn).toContain('capabilities.onActivityBackgrounded()')
    expect(activityOn).toContain('capabilities.onCardScannerPermissions(requestCode)')
  })
})
