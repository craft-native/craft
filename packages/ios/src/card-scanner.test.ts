import { afterAll, describe, expect, it } from 'bun:test'
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { init } from './index'
import { iosFeatures, iosPermissions } from './runtime-profile'

const TEMPLATES_DIR = join(import.meta.dir, '..', 'templates')
const tempDirs: string[] = []

function makeTempDir(prefix: string): string {
  const dir = mkdtempSync(join(tmpdir(), prefix))
  tempDirs.push(dir)
  return dir
}

afterAll(() => {
  for (const dir of tempDirs) {
    rmSync(dir, { recursive: true, force: true })
  }
})

function extractSwiftCardParser(): string {
  const source = readFileSync(join(TEMPLATES_DIR, 'CraftNativeActions.swift'), 'utf8')
  const start = source.indexOf('enum CraftCardTextParser {')
  const end = source.indexOf('\n#if CRAFT_PERMISSION_CAMERA && CRAFT_FEATURE_ML\n/// Native camera payment-card scanner')
  if (start === -1 || end === -1 || end <= start) {
    throw new Error('Could not locate CraftCardTextParser in CraftNativeActions.swift')
  }
  return source.slice(start, end)
}

describe('iOS native camera card scanner (#662)', () => {
  it.skipIf(process.platform !== 'darwin')('executes the shipped Swift CraftCardTextParser for PAN, expiry, deliberate back-side CVC, and redaction-safe results', () => {
    const parserSource = extractSwiftCardParser()
    const dir = makeTempDir('craft-ios-card-parser-')
    const harness = join(dir, 'main.swift')
    writeFileSync(harness, `
import Foundation

${parserSource}

func assertTrue(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \\(msg)\\n", stderr)
        exit(1)
    }
}

// Luhn validation
assertTrue(CraftCardTextParser.isValidLuhn("4242424242424242"), "valid Visa PAN")
assertTrue(CraftCardTextParser.isValidLuhn("378282246310005"), "valid Amex 15-digit PAN")
assertTrue(!CraftCardTextParser.isValidLuhn("4242424242424243"), "invalid Luhn checksum")
assertTrue(!CraftCardTextParser.isValidLuhn("123456"), "too short PAN")

// CVC length rules
assertTrue(CraftCardTextParser.expectedCvcLength(for: "378282246310005") == 4, "Amex uses 4-digit CVC")
assertTrue(CraftCardTextParser.expectedCvcLength(for: "4242424242424242") == 3, "Visa uses 3-digit CVC")

// Front-side number & stacked 4x4 layout extraction
let groupedPan = CraftCardTextParser.extractCardNumber(from: ["VISA", "4242 4242 4242 4242", "VALID THRU 08/29"])
assertTrue(groupedPan == "4242424242424242", "grouped Visa PAN")
let stackedPan = CraftCardTextParser.extractCardNumber(from: ["4242", "4242", "4242", "4242"])
assertTrue(stackedPan == "4242424242424242", "vertical 4x4 PAN")
let rejectedPan = CraftCardTextParser.extractCardNumber(from: ["4242 4242 4242 4243"])
assertTrue(rejectedPan == nil, "reject non-Luhn PAN")

// Expiry extraction prefers VALID THRU / EXP over MEMBER SINCE / VALID FROM
let expiry = CraftCardTextParser.extractCardExpiry(from: ["MEMBER SINCE 01/21", "VALID THRU 08/29"], referenceYear: 2026)
assertTrue(expiry?.month == 8 && expiry?.year == 2029, "prefer explicit VALID THRU expiry")
let fourDigitExpiry = CraftCardTextParser.extractCardExpiry(from: ["EXP 12/2031"], referenceYear: 2026)
assertTrue(fourDigitExpiry?.month == 12 && fourDigitExpiry?.year == 2031, "4-digit expiry year")

// Deliberate back-side CVC extraction
assertTrue(CraftCardTextParser.extractBackSideCvc(from: ["AUTHORIZED SIGNATURE", "4242 731"], cardNumber: groupedPan) == "731", "signature strip CVC")
assertTrue(CraftCardTextParser.extractBackSideCvc(from: ["SECURITY CODE: 914"], cardNumber: groupedPan) == "914", "labelled 3-digit CVC")
assertTrue(CraftCardTextParser.extractBackSideCvc(from: ["CID 8412"], cardNumber: "378282246310005") == "8412", "labelled Amex 4-digit CVC")
assertTrue(CraftCardTextParser.extractBackSideCvc(from: ["CALL 800-555-0199", "08/29", "4242"], cardNumber: groupedPan) == nil, "ignore phone, date, and PAN suffix")

// Result building & partial / manualFallback / captureCvc gating
let fullWithCvc = CraftCardTextParser.buildResult(number: groupedPan, expiryMonth: 8, expiryYear: 2029, cvc: "731", captureCvc: true)
assertTrue((fullWithCvc["cancelled"] as? Bool) == false, "not cancelled")
assertTrue((fullWithCvc["partial"] as? Bool) == false, "complete with CVC")
assertTrue((fullWithCvc["capturedFields"] as? [String]) == ["number", "expiry", "cvc"], "all 3 fields")
assertTrue((fullWithCvc["cvc"] as? String) == "731", "cvc included when captureCvc=true")

let frontOnlyWhenCvcRequested = CraftCardTextParser.buildResult(number: groupedPan, expiryMonth: 8, expiryYear: 2029, cvc: nil, captureCvc: true)
assertTrue((frontOnlyWhenCvcRequested["partial"] as? Bool) == true, "partial when CVC requested but skipped")
assertTrue((frontOnlyWhenCvcRequested["capturedFields"] as? [String]) == ["number", "expiry"], "front fields only")

let cvcSuppressedWhenNotRequested = CraftCardTextParser.buildResult(number: groupedPan, expiryMonth: 8, expiryYear: 2029, cvc: "731", captureCvc: false)
assertTrue(cvcSuppressedWhenNotRequested["cvc"] == nil, "CVC dropped when captureCvc=false")
assertTrue((cvcSuppressedWhenNotRequested["partial"] as? Bool) == false, "complete front-only scan")

let manual = CraftCardTextParser.buildResult(number: nil, expiryMonth: nil, expiryYear: nil, cvc: nil, captureCvc: false, cancelled: true, manualFallback: true)
assertTrue((manual["cancelled"] as? Bool) == true, "manual fallback cancelled")
assertTrue((manual["manualFallback"] as? Bool) == true, "manualFallback flag set")
assertTrue((manual["capturedFields"] as? [String])?.isEmpty == true, "no fields on manual fallback")

print("SWIFT_CARD_PARSER_OK")
`)
    const output = execFileSync('swift', [harness], { encoding: 'utf8' })
    expect(output.trim()).toBe('SWIFT_CARD_PARSER_OK')
  }, 120_000)

  it('gates camera/ML runtime profile, Info.plist usage string, and scanner bridge on enableCardScanner', async () => {
    const permsOn = iosPermissions({ enableCardScanner: true })
    const permsOff = iosPermissions({ enableCardScanner: false })
    const featsOn = iosFeatures({ enableCardScanner: true })
    const featsOff = iosFeatures({ enableCardScanner: false })

    expect(permsOn).toContain('camera')
    expect(featsOn).toContain('ml')
    expect(permsOff).not.toContain('camera')
    expect(featsOff).not.toContain('ml')

    const onDir = makeTempDir('craft-ios-card-on-')
    const offDir = makeTempDir('craft-ios-card-off-')

    await init({
      name: 'CardOn',
      bundleId: 'dev.craft.cardon',
      output: onDir,
      config: { renderer: 'native', enableCardScanner: true },
    })
    await init({
      name: 'CardOff',
      bundleId: 'dev.craft.cardoff',
      output: offDir,
      config: { renderer: 'native', enableCardScanner: false },
    })

    const plistOn = readFileSync(join(onDir, 'Info.plist'), 'utf8')
    const plistOff = readFileSync(join(offDir, 'Info.plist'), 'utf8')
    expect(plistOn).toContain('NSCameraUsageDescription')
    expect(plistOff).not.toContain('NSCameraUsageDescription')

    const configOn = JSON.parse(readFileSync(join(onDir, 'craft.config.json'), 'utf8'))
    const configOff = JSON.parse(readFileSync(join(offDir, 'craft.config.json'), 'utf8'))
    expect(configOn.enableCardScanner).toBe(true)
    expect(configOff.enableCardScanner).toBe(false)

    const actions = readFileSync(join(onDir, 'Sources', 'CraftNativeActions.swift'), 'utf8')
    const screen = readFileSync(join(onDir, 'Sources', 'CraftNativeScreen.swift'), 'utf8')
    expect(actions).toContain('if config.enableCardScanner { values.append("cardScanner") }')
    expect(actions).toContain('case ("CardScanner", "isSupported"):')
    expect(actions).toContain('case ("CardScanner", "scan"):')
    expect(actions).toContain('VNRecognizeTextRequest')
    expect(actions).toContain('clearSensitiveState()')
    expect(actions).toContain('willResignActiveNotification')
    expect(actions).toContain('didEnterBackgroundNotification')
    // Ensure sensitive card values are never printed or NSLogged
    const scannerBlock = actions.slice(actions.indexOf('enum CraftCardTextParser {'))
    expect(scannerBlock).not.toMatch(/\b(?:print|NSLog|os_log)\s*\(/)

    expect(screen).toContain("bridge.capabilities.indexOf('cardScanner') >= 0")
    expect(screen).toContain("request('CardScanner', 'isSupported'")
    expect(screen).toContain("request('CardScanner', 'scan'")
  })
})
