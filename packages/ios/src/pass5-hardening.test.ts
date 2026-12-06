import { afterAll, describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { init } from './index'
import { createTempDir, removeAllTempDirs } from '../../typescript/src/temp-dir'

afterAll(removeAllTempDirs)

describe('iOS CraftLiveActivities continuous pushTokenUpdates and list metadata', () => {
  it('persists remote activity IDs, observes pushTokenUpdates continuously, and includes state and staleDate in list()', async () => {
    const output = createTempDir('craft-ios-live-activities-')
    await init({
      runtimeDir: null,
      name: 'LiveApp',
      bundleId: 'dev.craft.liveapp',
      output,
      config: { enableLiveActivities: true, enablePushNotifications: true },
    })

    const activities = readFileSync(join(output, 'Sources', 'CraftLiveActivities.swift'), 'utf8')
    expect(activities).toContain('private static var tokenWatching: [String: Task<Void, Never>] = [:]')
    expect(activities).toContain('private static let remoteStorageKey = "craft.liveActivities.remoteIds"')
    expect(activities).toContain('UserDefaults.standard.stringArray(forKey: remoteStorageKey)')
    expect(activities).toContain('private static func watchPushTokens(_ activity: Activity<CraftActivityAttributes>)')
    expect(activities).toContain('for await tokenData in activity.pushTokenUpdates')
    expect(activities).toContain('CraftEventManager.shared.sendToWeb("craftLiveActivityPushToken"')
    expect(activities).toContain('"state": stateName(activity.activityState)')
    expect(activities).toContain('"staleDate": activity.content.staleDate.map { $0.timeIntervalSince1970 * 1000 } ?? NSNull()')
    expect(activities).toContain('tokenWatching.removeValue(forKey: activity.id)?.cancel()')
  })
})

describe('iOS CraftApp two-step location permission escalation', () => {
  it('requests WhenInUse for foreground requests and only escalates to Always and enables background updates during active recording', async () => {
    const output = createTempDir('craft-ios-loc-escalation-')
    await init({
      runtimeDir: null,
      name: 'LocApp',
      bundleId: 'dev.craft.locapp',
      output,
      config: { enableGeolocation: true, enableBackgroundLocation: true },
    })

    const swift = readFileSync(join(output, 'Sources', 'LocAppApp.swift'), 'utf8')
    expect(swift).toContain('private func requestLocationAuthorization(background: Bool = false)')
    expect(swift).toContain('let requiresAlways = permission == "locationAlways"')
    expect(swift).toContain('if requiresAlways && status == .authorizedWhenInUse {')
    expect(swift).toContain('requestLocationAuthorization(background: false)')
    expect(swift).toContain('requestLocationAuthorization(background: true)')
    expect(swift).toContain('let shouldEnableBackground = config.enableBackgroundLocation && isRecordingLocation && !isLocationRecordingPaused')
    expect(swift).toContain('locationManager?.allowsBackgroundLocationUpdates = shouldEnableBackground')
    expect(swift).toContain('if status == .authorizedWhenInUse && ((isRecordingLocation && !isLocationRecordingPaused && config.enableBackgroundLocation) || locationPermissionRequiresAlways)')
  })
})

describe('iOS CraftHybrid deep link site-origin validation', () => {
  it('requires isAllowedDeepLink (isSite for http/https) before matching native routes', async () => {
    const output = createTempDir('craft-ios-hybrid-origin-')
    await init({
      runtimeDir: null,
      name: 'HybridApp',
      bundleId: 'dev.craft.hybridapp',
      output,
      config: { renderer: 'native', devServerURL: 'https://app.example.com', nativeScreens: { '/': 'Home', '/places/:slug': 'PlaceDetail' } },
    })

    const hybrid = readFileSync(join(output, 'Sources', 'CraftHybrid.swift'), 'utf8')
    expect(hybrid).toContain('static func isAllowedDeepLink(_ url: URL, site: URL?) -> Bool')
    expect(hybrid).toContain('guard CraftHybridRoutes.isAllowedDeepLink(url, site: siteURL) else { return false }')

    const handleStart = hybrid.indexOf('func handleDeepLink(_ url: URL, initial: Bool = false) -> Bool')
    const handleBody = hybrid.slice(handleStart, hybrid.indexOf('\n    }', handleStart))
    expect(handleBody.indexOf('isAllowedDeepLink(url, site: siteURL)')).toBeLessThan(handleBody.indexOf('routes.match(path)'))

    const prepStart = hybrid.indexOf('func prepareInitialDeepLink(_ url: URL)')
    const prepBody = hybrid.slice(prepStart, hybrid.indexOf('\n    }', prepStart))
    expect(prepBody).toContain('CraftHybridRoutes.isAllowedDeepLink(url, site: siteURL)')
  })

  it.skipIf(process.platform !== 'darwin')('executes CraftHybridRoutes.isAllowedDeepLink in Swift to reject foreign http(s) origins while allowing same-site and custom schemes', () => {
    const hybrid = readFileSync(join(import.meta.dir, '../templates/CraftHybrid.swift'), 'utf8')
    const structStart = hybrid.indexOf('struct CraftHybridRoutes {')
    const structEnd = hybrid.indexOf('\n/// What the page\'s `craftHybrid` channel says.', structStart)
    const routesSource = hybrid.slice(structStart, structEnd)

    const dir = mkdtempSync(join(tmpdir(), 'craft-ios-deeplink-swift-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      writeFileSync(swiftFile, `
import Foundation

${routesSource}

let site = URL(string: "https://app.example.com")!
let routes = CraftHybridRoutes(["/places/:slug": "PlaceDetail"])

func check(_ raw: String, expectedAllowed: Bool, expectedMatch: Bool) {
    let url = URL(string: raw)!
    let allowed = CraftHybridRoutes.isAllowedDeepLink(url, site: site)
    precondition(allowed == expectedAllowed, "Unexpected allowed=\\(allowed) for \\(raw)")
    let matched = allowed && routes.match(CraftHybridRoutes.appPath(of: url)) != nil
    precondition(matched == expectedMatch, "Unexpected matched=\\(matched) for \\(raw)")
}

// Same-site https link is allowed and matches native route
check("https://app.example.com/places/kyoto", expectedAllowed: true, expectedMatch: true)
// Foreign https origin is rejected BEFORE route matching
check("https://evil.example.net/places/kyoto", expectedAllowed: false, expectedMatch: false)
// Protocol downgrade or wrong port is rejected
check("http://app.example.com/places/kyoto", expectedAllowed: false, expectedMatch: false)
check("https://app.example.com:8443/places/kyoto", expectedAllowed: false, expectedMatch: false)
// Custom URL scheme passes through and matches
check("tipami://places/kyoto", expectedAllowed: true, expectedMatch: true)
// Nil site rejects all http(s) URLs
precondition(!CraftHybridRoutes.isAllowedDeepLink(URL(string: "https://app.example.com/places/kyoto")!, site: nil))
print("PASS CraftHybridRoutes.isAllowedDeepLink")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const ran = Bun.spawnSync([bin], { stdout: 'pipe', stderr: 'pipe', timeout: 10_000 })
      expect(ran.exitCode, ran.stderr.toString()).toBe(0)
      expect(ran.stdout.toString().trim()).toBe('PASS CraftHybridRoutes.isAllowedDeepLink')
    }
    finally {
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
