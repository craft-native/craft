// Shared by the iOS and macOS hosts, with CraftVectorTiles.swift: each gives it a `CraftMapTiles` to load through.
#if CRAFT_MAPS || CRAFT_FEATURE_MAPS
import Foundation
import MapKit

/// Vector tiles drawn with a style (craft#682): MapKit asks for a picture of each tile, and this draws it from the
/// vector tile, off the main thread. MapKit keeps the camera, the markers and accessibility.
final class CraftVectorTileOverlay: MKTileOverlay {
    let style: CraftVectorStyle
    /// The headers for a URL, empty for a host the map's own sources do not name.
    var headers: (URL) -> [String: String] = { _ in [:] }
    var onFailure: ((String) -> Void)?
    /// Decoded tiles: past the source's `maxzoom` one is drawn many times over.
    private let decoded: NSCache<NSString, Decoded> = { let cache = NSCache<NSString, Decoded>(); cache.countLimit = 24; return cache }()
    private final class Decoded { let tile: CraftVectorTile; init(_ tile: CraftVectorTile) { self.tile = tile } }
    /// The draws that wait for a tile on its way, by its key. Past `maxzoom` MapKit asks for several cut from one at
    /// once: one request serves them all, since a host may count each.
    private var waiting: [String: [(Result<CraftVectorTile?, Error>) -> Void]] = [:]
    private let waitingLock = NSLock()
    /// Loads one tile; a test stands in for the network here.
    var load: (URL, [String: String], ((String) -> Void)?, @escaping (Data?, Error?) -> Void) -> Void = { CraftMapTiles.fetch($0, headers: $1, onFailure: $2, result: $3) }
    private static let drawing: OperationQueue = {
        let queue = OperationQueue(); queue.name = "craft-vector-tiles"; queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount - 2))
        return queue
    }()

    init(style: CraftVectorStyle) {
        self.style = style
        super.init(urlTemplate: nil)
        fit(screenScale: 2)
        canReplaceMapContent = true
        maximumZ = 20
    }

    /// Asks for the tiles of a screen of this scale; only while no map shows them. Whether they changed.
    @discardableResult func fit(screenScale: Double) -> Bool {
        let side = CraftVectorRenderer.tileSize(screenScale: screenScale)
        guard tileSize.width != side else { return false }
        tileSize = CGSize(width: side, height: side)
        return true
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let group = DispatchGroup(), lock = NSLock(), least = Double(tileSize.width)
        var tiles: [String: (CraftVectorTile, CraftVectorTileAddress)] = [:], failure: Error?
        for (name, layers) in style.wanted {
            guard let source = style.sources[name], let address = CraftVectorTileAddress(z: path.z, x: path.x, y: path.y, source: source), !source.tiles.isEmpty,
                  let url = Self.url(source.tiles[(address.x + address.y) % source.tiles.count], address) else { continue }
            group.enter()
            sourceTile(url, key: "\(name) \(url.absoluteString)", layers: layers) { answer in
                lock.lock()
                switch answer {
                case .success(let tile): if let tile { tiles[name] = (tile, address) }
                case .failure(let error): failure = error
                }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .global(qos: .userInitiated)) { [style] in
            if let failure { result(nil, failure); return }
            Self.drawing.addOperation {
                let image = CraftVectorRenderer(style: style).image(z: path.z, tiles: tiles, scale: Double(path.contentScaleFactor), least: least)
                result(image.flatMap(CraftVectorRenderer.png), nil)
            }
        }
    }

    /// One of the source's tiles, decoded: a kept one, or one request for everyone who asks before it is answered.
    /// Nil is the edge of a tileset, which draws the style's background; a failed tile stays empty, so MapKit asks again.
    private func sourceTile(_ url: URL, key: String, layers: Set<String>, done: @escaping (Result<CraftVectorTile?, Error>) -> Void) {
        waitingLock.lock()
        if let known = decoded.object(forKey: key as NSString) { waitingLock.unlock(); done(.success(known.tile)); return }
        let asked = waiting[key] != nil
        waiting[key, default: []].append(done)
        waitingLock.unlock()
        if asked { return }
        let failed = onFailure
        load(url, headers(url), failed) { [self] data, error in
            let answer: Result<CraftVectorTile?, Error>
            if let error {
                answer = (error as? URLError)?.code == .fileDoesNotExist ? .success(nil) : .failure(error)
            } else {
                do { answer = .success(try CraftVectorTile(data: data ?? Data(), layers: layers)) } catch {
                    let reason = (error as? CraftVectorError)?.message ?? "The tile could not be read"
                    DispatchQueue.main.async { failed?(reason) }
                    answer = .failure(error)
                }
            }
            waitingLock.lock()
            if case .success(let tile?) = answer { decoded.setObject(Decoded(tile), forKey: key as NSString) }
            let all = waiting.removeValue(forKey: key) ?? []
            waitingLock.unlock()
            for done in all { done(answer) }
        }
    }

    static func url(_ template: String, _ address: CraftVectorTileAddress) -> URL? {
        guard let url = URL(string: template.replacingOccurrences(of: "{z}", with: "\(address.z)").replacingOccurrences(of: "{x}", with: "\(address.x)").replacingOccurrences(of: "{y}", with: "\(address.y)")),
              CraftVectorMap.isAllowed(url) else { return nil }
        return url
    }
}

/// Reads a map's `styleUrl` or `vectorTiles` into a style with its sources' tiles known.
enum CraftVectorMap {
    static func isAllowed(_ url: URL) -> Bool { url.scheme?.lowercased() == "https" && url.host?.isEmpty == false && url.user == nil && url.password == nil }
    private static func address(_ raw: Any?) -> URL? { (raw as? String).flatMap(URL.init(string:)).flatMap { isAllowed($0) ? $0 : nil } }
    private static func isTemplate(_ raw: String) -> Bool { ["{z}", "{x}", "{y}"].allSatisfy(raw.contains) && address(raw.replacingOccurrences(of: "[{}]", with: "", options: .regularExpression)) != nil }

    enum Request { case style(URL), json([String: Any], hosts: Set<String>) }
    struct Problem: Error { let code: String; let message: String; let url: String? }

    /// What the props ask for: nil for no vector source.
    static func request(_ props: [String: Any], dark: Bool) throws -> Request? {
        if let raw = (props["styleUrl"] as? String)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty {
            guard let url = address(raw) else { throw Problem(code: "INVALID_SOURCE", message: "styleUrl must be an https URL", url: raw) }
            return .style(url)
        }
        guard let options = props["vectorTiles"] as? [String: Any] else { return nil }
        let raw = (options["url"] as? String).flatMap { $0.isEmpty ? nil : $0 }, templates = (options["tiles"] as? [Any] ?? []).compactMap { $0 as? String }
        if raw == nil, templates.isEmpty { throw Problem(code: "INVALID_SOURCE", message: "vectorTiles needs a TileJSON url or tiles templates", url: nil) }
        if let raw, address(raw) == nil { throw Problem(code: "INVALID_SOURCE", message: "vectorTiles URLs must be https", url: raw) }
        if let bad = templates.first(where: { !isTemplate($0) }) { throw Problem(code: "INVALID_SOURCE", message: "vectorTiles tiles templates must be https and need {z}, {x} and {y}", url: bad) }
        var source: [String: Any] = ["type": "vector"]
        if let raw { source["url"] = raw } else { source["tiles"] = templates }
        for name in ["minzoom", "maxzoom", "attribution"] { source[name] = options[name] }
        let authored = (options["layers"] as? [[String: Any]] ?? []).map { layer in
            layer["type"] as? String == "background" || layer["source"] != nil ? layer : layer.merging(["source": "vector"]) { $1 }
        }
        let layers = authored.isEmpty ? CraftVectorStyle.openMapTilesLayers(dark: dark) : authored
        return .json(["version": 8, "sources": ["vector": source], "layers": layers], hosts: Set(([raw].compactMap { $0 } + templates).compactMap { URL(string: $0.replacingOccurrences(of: "[{}]", with: "", options: .regularExpression))?.host?.lowercased() }))
    }

    /// Loads the style, then each source's TileJSON. Answers on the main queue.
    static func load(_ request: Request, headers: [String: String], done: @escaping (Result<(CraftVectorStyle, (URL) -> [String: String]), Problem>) -> Void) {
        func answer(_ result: Result<(CraftVectorStyle, (URL) -> [String: String]), Problem>) { DispatchQueue.main.async { done(result) } }
        func json(_ url: URL, _ headers: [String: String], _ next: @escaping (Result<[String: Any], Problem>) -> Void) {
            // A tile never changes under its URL; a style does, so its host's own cache rules hold.
            CraftMapTiles.fetch(url, headers: headers, policy: .useProtocolCachePolicy, onFailure: nil) { data, error in
                guard let data, error == nil else { next(.failure(Problem(code: "STYLE_LOAD_FAILED", message: "The map style did not load: \(error?.localizedDescription ?? "no answer")", url: url.absoluteString))); return }
                guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { next(.failure(Problem(code: "STYLE_LOAD_FAILED", message: "The map style is not JSON", url: url.absoluteString))); return }
                next(.success(object))
            }
        }
        func read(_ object: [String: Any], hosts: Set<String>, from: URL?) {
            // Only the hosts the map's own props name get its key, not every host a style points at.
            let sent: (URL) -> [String: String] = { url in url.host.map { hosts.contains($0.lowercased()) } == true ? headers : [:] }
            let style: CraftVectorStyle
            do { style = try CraftVectorStyle(json: object) } catch { answer(.failure(Problem(code: "STYLE_LOAD_FAILED", message: "The map style did not load: \((error as? CraftVectorError)?.message ?? "unreadable")", url: from?.absoluteString))); return }
            var pending = style.wanted.keys.sorted().filter { style.sources[$0]?.tiles.isEmpty == true }
            func next() {
                guard let name = pending.popLast() else {
                    guard let bad = style.wanted.keys.sorted().compactMap({ style.sources[$0]?.tiles.first { !isTemplate($0) } }).first else { answer(.success((style, sent))); return }
                    answer(.failure(Problem(code: "INVALID_SOURCE", message: "The style's tiles must be https and need {z}, {x} and {y}", url: bad))); return
                }
                guard let raw = style.sources[name]?.url, let url = URL(string: raw, relativeTo: from)?.absoluteURL, isAllowed(url) else {
                    answer(.failure(Problem(code: "INVALID_SOURCE", message: "The style's source \"\(name)\" has no https URL", url: style.sources[name]?.url))); return
                }
                json(url, sent(url)) { result in
                    switch result {
                    case .failure(let problem): answer(.failure(problem))
                    case .success(let tileJSON):
                        style.updateSource(name, tileJSON: tileJSON)
                        if style.sources[name]?.tiles.isEmpty == true { answer(.failure(Problem(code: "STYLE_LOAD_FAILED", message: "The TileJSON names no tiles", url: url.absoluteString))) } else { next() }
                    }
                }
            }
            next()
        }
        switch request {
        case .json(let object, let hosts): read(object, hosts: hosts, from: nil)
        case .style(let url):
            let hosts = Set([url.host?.lowercased()].compactMap { $0 })
            json(url, headers) { result in switch result { case .failure(let problem): answer(.failure(problem)); case .success(let object): read(object, hosts: hosts, from: url) } }
        }
    }
}

/// The vector source of one mounted map: loads it, puts its overlay in place and keeps its credit. Main queue only.
final class CraftVectorMapSource {
    private weak var map: MKMapView?
    private let report: (_ code: String, _ message: String, _ url: String?) -> Void
    /// The credit changed, or the overlay came or went.
    private let changed: () -> Void
    private(set) var overlay: CraftVectorTileOverlay?
    /// What the loaded style's sources ask to be credited with.
    private(set) var credit = ""
    /// The source shown or being loaded; a change of it starts over.
    private var key: String?
    private var placed = false

    init(map: MKMapView, report: @escaping (_ code: String, _ message: String, _ url: String?) -> Void, changed: @escaping () -> Void) {
        self.map = map; self.report = report; self.changed = changed
    }

    /// `styleUrl` or `vectorTiles`, drawn in place of the platform's map and any raster tiles. The map under it stays
    /// until the source has loaded, and stays when it does not. `raster`: the raster tiles shown, and whether they
    /// lie over the platform's labels, as a basemap's topography does.
    func configure(_ props: [String: Any], headers: [String: String], dark: Bool, raster: (overlay: MKTileOverlay, aboveLabels: Bool)?) {
        let request: CraftVectorMap.Request?
        do { request = try CraftVectorMap.request(props, dark: dark) } catch {
            if let problem = error as? CraftVectorMap.Problem { report(problem.code, problem.message, problem.url) }
            request = nil
        }
        // Without `layers` the plain style follows light and dark; every other source is the same in both.
        let plain = request != nil && props["vectorTiles"] != nil && ((props["vectorTiles"] as? [String: Any])?["layers"] as? [Any] ?? []).isEmpty && (props["styleUrl"] as? String ?? "").isEmpty
        let authored = ["styleUrl": props["styleUrl"] ?? "", "vectorTiles": props["vectorTiles"] ?? "", "headers": headers, "dark": plain && dark] as [String: Any]
        let next = request == nil ? nil : (try? JSONSerialization.data(withJSONObject: authored, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) }
        self.raster = raster
        guard next != key else { place(); return }
        key = next
        guard let request else { remove(); changed(); return }
        let styleUrl = props["styleUrl"] as? String
        CraftVectorMap.load(request, headers: headers) { [weak self] result in
            guard let self, self.key == next else { return }
            self.remove()
            switch result {
            case .failure(let problem): self.report(problem.code, problem.message, problem.url)
            case .success((let style, let sent)):
                let overlay = CraftVectorTileOverlay(style: style)
                overlay.headers = sent
                overlay.onFailure = { [weak self] reason in self?.report("TILE_LOAD_FAILED", reason, nil) }
                self.overlay = overlay; self.credit = style.attribution
                self.place()
                if !style.unsupported.isEmpty { self.report("UNSUPPORTED_STYLE", "Not drawn: \(style.unsupported.joined(separator: "; "))", styleUrl) }
            }
            self.changed()
        }
    }
    /// The map is going away or starting over: nothing more is loaded, drawn or reported.
    func clear() { key = nil; raster = nil; remove() }

    private var raster: (overlay: MKTileOverlay, aboveLabels: Bool)?
    /// Over the platform's labels, which are part of the map the source replaces and have no place on its streets;
    /// over the raster tiles, under the screen's own lines and polygons. Placed again when the map's screen has other
    /// pixels than the last, which is for the map to say.
    func place() {
        guard let overlay, let map else { return }
        let scale = Self.screenScale(map)
        if placed {
            guard CraftVectorRenderer.tileSize(screenScale: scale) != Double(overlay.tileSize.width) else { return }
            map.removeOverlay(overlay)
        }
        overlay.fit(screenScale: scale)
        map.insertOverlay(overlay, at: raster?.aboveLabels == true ? 1 : 0, level: .aboveLabels)
        placed = true
    }
    /// Two pixels a point until the map is on a screen.
    private static func screenScale(_ map: MKMapView) -> Double {
        #if os(macOS)
        return Double(map.window?.backingScaleFactor ?? 2)
        #else
        return map.traitCollection.displayScale > 0 ? Double(map.traitCollection.displayScale) : 2
        #endif
    }
    private func remove() {
        if let overlay { overlay.onFailure = nil; map?.removeOverlay(overlay) }
        overlay = nil; placed = false; credit = ""
    }
}
#endif
