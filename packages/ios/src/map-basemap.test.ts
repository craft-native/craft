import { describe, expect, it } from 'bun:test'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

/*
 * `<Map basemap="...">` is drawn by the host, as well as each platform can.
 * These pin the shape of that on both: the presets, the tile cache, the
 * layering that keeps routes above the topography, and direction marks that
 * thin themselves instead of stacking over the line.
 */
const ios = readFileSync(join(import.meta.dir, '../templates/CraftNativeScreen.swift'), 'utf8')
const mac = readFileSync(join(import.meta.dir, '../../macos/templates/CraftMacMap.swift'), 'utf8')
const android = readFileSync(join(import.meta.dir, '../../android/templates/CraftNativeMapLibre.kt.template'), 'utf8')

describe('native map basemaps', () => {
  it('draws Apple\'s map with real terrain on iOS, and topography over a muted map for outdoors', () => {
    expect(ios).toContain('enum CraftBasemap: String {')
    expect(ios).toContain('case .satellite: preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)')
    expect(ios).toContain('case .hybrid: preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic)')
    expect(ios).toContain('case .standard: preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic)')
    expect(ios).toContain('case .outdoors: preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)')
    // The topography covers the map, not replaces it: no empty grid while tiles load.
    expect(ios).toContain('configureTiles(basemap == .outdoors ? ["urlTemplate": CraftBasemap.outdoorTiles, "attribution": CraftBasemap.outdoorCredit] : nil, replacesMap: false)')
  })

  it('keeps tiles on disk, and routes above the topography', () => {
    expect(ios).toContain('final class CraftCachedTileOverlay: MKTileOverlay {')
    expect(ios).toContain('configuration.requestCachePolicy = .returnCacheDataElseLoad')
    expect(ios).toContain('insertOverlay(overlay, at: 0, level: replacesMap ? .aboveRoads : .aboveLabels)')
    expect(ios).toContain('addOverlay(overlay, level: .aboveLabels)')
    expect(ios).toContain('addOverlay(polygon, level: .aboveLabels)')
  })

  it('draws direction as small chevrons that MapKit thins by zoom', () => {
    expect(ios).toContain('private static func directionImage(color: UIColor, key: NSString) -> UIImage {')
    expect(ios).toContain('view.displayPriority = .defaultLow')
    expect(ios).toContain('view.collisionMode = .circle')
    expect(ios).toContain('view.displayPriority = .required')
  })

  it('uses a vector style for Android\'s standard basemap, not openstreetmap.org raster tiles', () => {
    expect(android).toContain('"standard" -> {')
    expect(android).toContain('return vectorStylePrefix + "https://tiles.openfreemap.org/styles/liberty"')
    expect(android).toContain('Style.Builder().fromUri(nextStyle.removePrefix(vectorStylePrefix))')
    for (const preset of ['"outdoors"', '"satellite"', '"hybrid"']) expect(android).toContain(`${preset} -> return rasterStyle(`)
  })

  it.skipIf(process.platform !== 'darwin')('keeps tile requestHeaders on the tile origin, blocks non-HTTPS/userinfo redirects, and aborts oversized tiles mid-stream on iOS and macOS', async () => {
    const iosStart = ios.indexOf('final class CraftTileOverlayDelegate: NSObject, URLSessionDataDelegate {')
    const iosEnd = ios.indexOf('\nfinal class CraftCachedTileOverlay:', iosStart)
    const macStart = mac.indexOf('final class CraftMacTileOverlayDelegate: NSObject, URLSessionDataDelegate {')
    const macEnd = mac.indexOf('\n/// Tiles kept on disk', macStart)
    expect(iosStart).toBeGreaterThan(0)
    expect(iosEnd).toBeGreaterThan(iosStart)
    expect(macStart).toBeGreaterThan(0)
    expect(macEnd).toBeGreaterThan(macStart)
    const iosDelegate = ios.slice(iosStart, iosEnd)
    const macDelegate = mac.slice(macStart, macEnd)

    let oversizedBytesSent = 0
    const server = Bun.serve({
      hostname: '127.0.0.1',
      port: 0,
      fetch(req) {
        const { pathname } = new URL(req.url)
        if (pathname === '/tile.png') {
          return new Response(new Uint8Array([0x89, 0x50, 0x4E, 0x47]), { status: 200 })
        }
        if (pathname === '/too-large-chunked') {
          return new Response(new ReadableStream({
            start(controller) {
              const chunk = new Uint8Array(8 * 1024).fill(0x55)
              let count = 0
              const timer = setInterval(() => {
                if (count >= 20) {
                  clearInterval(timer)
                  controller.close()
                  return
                }
                count += 1
                oversizedBytesSent += chunk.length
                try {
                  controller.enqueue(chunk)
                }
                catch {
                  clearInterval(timer)
                }
              }, 10)
            },
          }), { status: 200 })
        }
        return new Response('missing', { status: 404 })
      },
    })

    const dir = mkdtempSync(join(tmpdir(), 'craft-tile-overlay-sec-'))
    try {
      const swiftFile = join(dir, 'check.swift')
      const bin = join(dir, 'check')
      const base = `http://127.0.0.1:${server.port}`
      writeFileSync(swiftFile, `
import Foundation

${iosDelegate}

${macDelegate}

func checkRedirects<D: URLSessionTaskDelegate>(
    delegate: D,
    register: (URLSessionDataTask, Set<String>) -> Void,
    maxRedirects: Int,
    label: String
) {
    let dummy = URLSession(configuration: .ephemeral)
    let httpsResp = HTTPURLResponse(url: URL(string: "https://tiles.example.test/1/2/3.png")!, statusCode: 302, httpVersion: nil, headerFields: nil)!

    // 1. HTTPS -> HTTP downgrade must be blocked.
    let downTask = dummy.dataTask(with: URL(string: "https://tiles.example.test/1/2/3.png")!)
    register(downTask, ["authorization", "x-api-key"])
    var downOut: URLRequest? = URLRequest(url: URL(string: "http://tiles.example.test/1/2/3.png")!)
    delegate.urlSession?(dummy, task: downTask, willPerformHTTPRedirection: httpsResp, newRequest: downOut!) { downOut = $0 }
    precondition(downOut == nil, "\\(label): HTTPS -> HTTP downgrade must be blocked")

    // 2. Credentialed userinfo redirect must be blocked.
    let userTask = dummy.dataTask(with: URL(string: "https://tiles.example.test/1/2/3.png")!)
    register(userTask, ["x-api-key"])
    var userOut: URLRequest? = URLRequest(url: URL(string: "https://user:pass@tiles.example.test/1/2/3.png")!)
    delegate.urlSession?(dummy, task: userTask, willPerformHTTPRedirection: httpsResp, newRequest: userOut!) { userOut = $0 }
    precondition(userOut == nil, "\\(label): userinfo redirect must be blocked")

    // 3. Cross-origin HTTPS redirect strips custom requestHeaders (X-API-Key) plus Authorization/Cookie/Proxy-Authorization.
    let crossTask = dummy.dataTask(with: URL(string: "https://tiles.example.test/1/2/3.png")!)
    register(crossTask, ["authorization", "x-api-key"])
    var crossReq = URLRequest(url: URL(string: "https://cdn.other.test/1/2/3.png")!)
    crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
    crossReq.setValue("secret-key", forHTTPHeaderField: "X-API-Key")
    crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
    crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
    crossReq.setValue("keep", forHTTPHeaderField: "Accept")
    var crossOut: URLRequest?
    delegate.urlSession?(dummy, task: crossTask, willPerformHTTPRedirection: httpsResp, newRequest: crossReq) { crossOut = $0 }
    precondition(crossOut != nil, "\\(label): cross-origin HTTPS redirect should proceed stripped")
    precondition(crossOut?.value(forHTTPHeaderField: "Authorization") == nil)
    precondition(crossOut?.value(forHTTPHeaderField: "X-API-Key") == nil)
    precondition(crossOut?.value(forHTTPHeaderField: "Cookie") == nil)
    precondition(crossOut?.value(forHTTPHeaderField: "Proxy-Authorization") == nil)
    precondition(crossOut?.value(forHTTPHeaderField: "Accept") == "keep")

    // 4. Same-origin HTTPS redirect (including explicit :443) preserves requestHeaders.
    let sameTask = dummy.dataTask(with: URL(string: "https://tiles.example.test/1/2/3.png")!)
    register(sameTask, ["authorization", "x-api-key"])
    var sameReq = URLRequest(url: URL(string: "https://tiles.example.test:443/v2/1/2/3.png")!)
    sameReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
    sameReq.setValue("secret-key", forHTTPHeaderField: "X-API-Key")
    var sameOut: URLRequest?
    delegate.urlSession?(dummy, task: sameTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { sameOut = $0 }
    precondition(sameOut?.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
    precondition(sameOut?.value(forHTTPHeaderField: "X-API-Key") == "secret-key")

    // 5. Redirect cap enforces maxRedirects.
    let capTask = dummy.dataTask(with: URL(string: "https://tiles.example.test/1/2/3.png")!)
    register(capTask, [])
    for _ in 1...maxRedirects {
        var out: URLRequest?
        delegate.urlSession?(dummy, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { out = $0 }
        precondition(out != nil)
    }
    var over: URLRequest? = sameReq
    delegate.urlSession?(dummy, task: capTask, willPerformHTTPRedirection: httpsResp, newRequest: sameReq) { over = $0 }
    precondition(over == nil, "\\(label): redirect above cap must be blocked")
}

let iosDel = CraftTileOverlayDelegate()
checkRedirects(delegate: iosDel, register: { task, names in iosDel.register(task: task, sentHeaderNames: names) { _, _, _, _, _ in } }, maxRedirects: CraftTileOverlayDelegate.maxRedirects, label: "iOS")

let macDel = CraftMacTileOverlayDelegate()
checkRedirects(delegate: macDel, register: { task, names in macDel.register(task: task, sentHeaderNames: names) { _, _, _, _, _ in } }, maxRedirects: CraftMacTileOverlayDelegate.maxRedirects, label: "macOS")

// 6. Live loopback mid-stream size abort check.
let liveSession = URLSession(configuration: .ephemeral, delegate: iosDel, delegateQueue: nil)
let okSem = DispatchSemaphore(value: 0)
var okRes: (Data?, Bool, Bool) = (nil, false, false)
let okTask = liveSession.dataTask(with: URL(string: "${base}/tile.png")!)
iosDel.register(task: okTask, maxBytes: 1024) { data, _, _, tooLarge, blocked in
    okRes = (data, tooLarge, blocked)
    okSem.signal()
}
okTask.resume()
precondition(okSem.wait(timeout: .now() + 5) == .success && okRes.0?.count == 4 && !okRes.1 && !okRes.2)

let bigSem = DispatchSemaphore(value: 0)
var bigTooLarge = false
let bigTask = liveSession.dataTask(with: URL(string: "${base}/too-large-chunked")!)
iosDel.register(task: bigTask, maxBytes: 16 * 1024) { _, _, _, tooLarge, _ in
    bigTooLarge = tooLarge
    bigSem.signal()
}
bigTask.resume()
precondition(bigSem.wait(timeout: .now() + 5) == .success && bigTooLarge, "Oversized tile must abort mid-stream")

print("PASS CraftTileOverlayDelegate & CraftMacTileOverlayDelegate security")
`)
      const compiled = Bun.spawnSync(['swiftc', '-swift-version', '5', swiftFile, '-o', bin], { stdout: 'pipe', stderr: 'pipe', timeout: 60_000 })
      expect(compiled.exitCode, compiled.stderr.toString()).toBe(0)
      const proc = Bun.spawn([bin], { stdout: 'pipe', stderr: 'pipe' })
      const [exitCode, stdout, stderr] = await Promise.all([
        proc.exited,
        new Response(proc.stdout).text(),
        new Response(proc.stderr).text(),
      ])
      expect(exitCode, stderr).toBe(0)
      expect(stdout.trim()).toBe('PASS CraftTileOverlayDelegate & CraftMacTileOverlayDelegate security')
      expect(oversizedBytesSent).toBeLessThan(20 * 8 * 1024)
    }
    finally {
      server.stop(true)
      rmSync(dir, { recursive: true, force: true })
    }
  }, 60_000)
})
