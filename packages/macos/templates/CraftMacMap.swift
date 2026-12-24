#if CRAFT_MAPS
import AppKit
import CoreLocation
import MapKit

// `Map`, `MapMarker`, `MapPolyline` and `MapPolygon` on the Mac: MapKit's MKMapView with the props, children
// and event payloads of the iOS host's CraftNativeMapView, so one screen draws the same map on both. The map
// takes its marker, line and polygon children itself (they have no views of their own), and is compiled in
// only when the host is built with `maps: true`, so an app without a map links no MapKit.

/// A map pin that answers being activated (VoiceOver, a UI test) as it answers a click.
final class CraftMacMarkerAnnotationView: MKAnnotationView {
    var onActivate: (() -> Void)?
    override func accessibilityPerformPress() -> Bool {
        guard let onActivate else { return super.accessibilityPerformPress() }
        onActivate(); return true
    }
    override func prepareForReuse() { super.prepareForReuse(); onActivate = nil; frameCenterRotation = 0 }
}

/// Bounded, redirect-safe delegate for `CraftMacCachedTileOverlay` (craft#621):
/// keeps `requestHeaders` on the tile template's own origin, rejects non-HTTPS
/// or credentialed redirects, caps redirect hops, and aborts oversized tiles mid-stream.
final class CraftMacTileOverlayDelegate: NSObject, URLSessionDataDelegate {
    static let maxTileBytes = 8 * 1024 * 1024
    static let maxRedirects = 5

    private final class TaskState {
        let maxBytes: Int
        let sentHeaderNames: Set<String>
        var buffer = Data()
        var response: URLResponse?
        var tooLarge = false
        var redirectBlocked = false
        let completion: (Data?, URLResponse?, Error?, Bool, Bool) -> Void

        init(
            maxBytes: Int,
            sentHeaderNames: Set<String>,
            completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool) -> Void
        ) {
            self.maxBytes = maxBytes
            self.sentHeaderNames = sentHeaderNames
            self.completion = completion
        }
    }

    private let lock = NSLock()
    private var states = [Int: TaskState]()
    private var redirectCounts = [Int: Int]()

    static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b,
              let schemeA = a.scheme?.lowercased(), let schemeB = b.scheme?.lowercased(),
              let hostA = a.host?.lowercased(), let hostB = b.host?.lowercased() else { return false }
        let portA = a.port ?? (schemeA == "https" ? 443 : 80)
        let portB = b.port ?? (schemeB == "https" ? 443 : 80)
        return schemeA == schemeB && hostA == hostB && portA == portB
    }

    func register(
        task: URLSessionDataTask,
        maxBytes: Int = maxTileBytes,
        sentHeaderNames: Set<String> = [],
        completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool) -> Void
    ) {
        lock.lock()
        states[task.taskIdentifier] = TaskState(maxBytes: maxBytes, sentHeaderNames: sentHeaderNames, completion: completion)
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        lock.lock()
        let count = (redirectCounts[task.taskIdentifier] ?? 0) + 1
        redirectCounts[task.taskIdentifier] = count
        let state = states[task.taskIdentifier]
        lock.unlock()

        if count > Self.maxRedirects {
            state?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }
        guard let targetURL = request.url,
              targetURL.scheme?.lowercased() == "https",
              targetURL.host?.isEmpty == false,
              targetURL.user == nil, targetURL.password == nil else {
            state?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }
        let sourceURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
        var forwarded = request
        if !Self.sameOrigin(sourceURL, targetURL), let fields = forwarded.allHTTPHeaderFields {
            let stripNames = state?.sentHeaderNames ?? []
            for key in fields.keys {
                let lower = key.lowercased()
                if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization" || stripNames.contains(lower) {
                    forwarded.setValue(nil, forHTTPHeaderField: key)
                }
            }
        }
        completionHandler(forwarded)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        lock.lock()
        let state = states[dataTask.taskIdentifier]
        lock.unlock()
        guard let state else {
            completionHandler(.allow)
            return
        }
        state.response = response
        if response.expectedContentLength > Int64(state.maxBytes) {
            state.tooLarge = true
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        let state = states[dataTask.taskIdentifier]
        lock.unlock()
        guard let state else { return }
        if state.buffer.count + data.count > state.maxBytes {
            state.tooLarge = true
            dataTask.cancel()
            return
        }
        state.buffer.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let state = states.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        guard let state else { return }
        state.completion(state.buffer, state.response ?? task.response, error, state.tooLarge, state.redirectBlocked)
    }
}

/// Tiles kept on disk (Caches/craft-map-tiles): ground seen before draws at once and offline.
final class CraftMacCachedTileOverlay: MKTileOverlay {
    private static let tileDelegate = CraftMacTileOverlayDelegate()
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("craft-map-tiles", isDirectory: true)
        configuration.urlCache = URLCache(memoryCapacity: 48 << 20, diskCapacity: 512 << 20, directory: directory)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.httpMaximumConnectionsPerHost = 8
        return URLSession(configuration: configuration, delegate: tileDelegate, delegateQueue: nil)
    }()
    /// The map's `requestHeaders`, sent to this template's own host only (craft#621).
    var headers: [String: String] = [:]
    /// A tile that failed: the reason, on the main queue.
    var onFailure: ((String) -> Void)?

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        Self.fetch(url(forTilePath: path), headers: headers, onFailure: onFailure, result: result)
    }

    /// One tile, style or TileJSON through the shared cache. `onFailure` hears why it failed, on the main queue; a
    /// missing one (404, 204) is the edge of the tileset, an error to `result` alone.
    @discardableResult
    static func fetch(_ url: URL, headers: [String: String], policy: URLRequest.CachePolicy = .returnCacheDataElseLoad, onFailure failed: ((String) -> Void)?, result: @escaping (Data?, Error?) -> Void) -> URLSessionDataTask {
        var request = URLRequest(url: url, cachePolicy: policy, timeoutInterval: 20)
        var sentNames = Set<String>()
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
            sentNames.insert(name.lowercased())
        }
        let task = session.dataTask(with: request)
        tileDelegate.register(task: task, maxBytes: CraftMacTileOverlayDelegate.maxTileBytes, sentHeaderNames: sentNames) { data, response, error, tooLarge, redirectBlocked in
            if tooLarge {
                DispatchQueue.main.async { failed?("A tile exceeded the 8 MiB limit") }
                result(nil, URLError(.dataLengthExceedsMaximum))
                return
            }
            if redirectBlocked {
                DispatchQueue.main.async { failed?("A tile redirect was blocked") }
                result(nil, URLError(.noPermissionsToReadFile))
                return
            }
            if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) || status == 204 {
                // A missing tile is the edge of the tileset, not a failure.
                if status != 404 && status != 204 { DispatchQueue.main.async { failed?("The tile host answered \(status)") } }
                result(nil, error ?? URLError(status == 404 || status == 204 ? .fileDoesNotExist : .badServerResponse))
                return
            }
            if let error, (error as? URLError)?.code != .cancelled { DispatchQueue.main.async { failed?("A tile did not load: \(error.localizedDescription)") } }
            result(data, error)
        }
        task.resume()
        return task
    }
}

/// Vector tiles drawn with a style (craft#682): MapKit asks for a picture of each tile, and this draws it from the
/// vector tile, off the main thread. MapKit keeps the camera, the markers and accessibility.
final class CraftMacVectorTileOverlay: MKTileOverlay {
    let style: CraftVectorStyle
    /// The headers for a URL, empty for a host the map's own sources do not name.
    var headers: (URL) -> [String: String] = { _ in [:] }
    var onFailure: ((String) -> Void)?
    /// Decoded tiles: past the source's `maxzoom` one is drawn many times over.
    private let decoded: NSCache<NSString, Decoded> = { let cache = NSCache<NSString, Decoded>(); cache.countLimit = 24; return cache }()
    private final class Decoded { let tile: CraftVectorTile; init(_ tile: CraftVectorTile) { self.tile = tile } }
    private static let drawing: OperationQueue = {
        let queue = OperationQueue(); queue.name = "craft-vector-tiles"; queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(2, min(4, ProcessInfo.processInfo.activeProcessorCount - 2))
        return queue
    }()

    init(style: CraftVectorStyle) {
        self.style = style
        super.init(urlTemplate: nil)
        tileSize = CGSize(width: CraftVectorRenderer.tileSize, height: CraftVectorRenderer.tileSize)
        canReplaceMapContent = true
        maximumZ = 20
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let group = DispatchGroup(), lock = NSLock(), failed = onFailure
        var tiles: [String: (CraftVectorTile, CraftVectorTileAddress)] = [:], failure: Error?
        for (name, layers) in style.wanted {
            guard let source = style.sources[name], let address = CraftVectorTileAddress(z: path.z, x: path.x, y: path.y, source: source), !source.tiles.isEmpty,
                  let url = Self.url(source.tiles[(address.x + address.y) % source.tiles.count], address) else { continue }
            let key = "\(name) \(url.absoluteString)" as NSString
            if let known = decoded.object(forKey: key) { lock.lock(); tiles[name] = (known.tile, address); lock.unlock(); continue }
            group.enter()
            CraftMacCachedTileOverlay.fetch(url, headers: headers(url), onFailure: failed) { [decoded] data, error in
                defer { group.leave() }
                if let error {
                    // The edge of a tileset draws the style's background; a failed tile stays empty, so MapKit asks again.
                    if (error as? URLError)?.code != .fileDoesNotExist { lock.lock(); failure = error; lock.unlock() }
                    return
                }
                do {
                    let tile = try CraftVectorTile(data: data ?? Data(), layers: layers)
                    decoded.setObject(Decoded(tile), forKey: key)
                    lock.lock(); tiles[name] = (tile, address); lock.unlock()
                } catch {
                    let reason = (error as? CraftVectorError)?.message ?? "The tile could not be read"
                    DispatchQueue.main.async { failed?(reason) }
                    lock.lock(); failure = error; lock.unlock()
                }
            }
        }
        group.notify(queue: .global(qos: .userInitiated)) { [style] in
            if let failure { result(nil, failure); return }
            Self.drawing.addOperation {
                let image = CraftVectorRenderer(style: style).image(z: path.z, tiles: tiles, scale: Double(path.contentScaleFactor))
                result(image.flatMap(CraftVectorRenderer.png), nil)
            }
        }
    }

    static func url(_ template: String, _ address: CraftVectorTileAddress) -> URL? {
        guard let url = URL(string: template.replacingOccurrences(of: "{z}", with: "\(address.z)").replacingOccurrences(of: "{x}", with: "\(address.x)").replacingOccurrences(of: "{y}", with: "\(address.y)")),
              CraftMacVectorMap.isAllowed(url) else { return nil }
        return url
    }
}

/// Reads a map's `styleUrl` or `vectorTiles` into a style with its sources' tiles known.
enum CraftMacVectorMap {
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
            CraftMacCachedTileOverlay.fetch(url, headers: headers, policy: .useProtocolCachePolicy, onFailure: nil) { data, error in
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

/// The `basemap` presets, as on iOS: Apple's map for standard, imagery and hybrid; topography over a muted map for outdoors.
enum CraftMacBasemap: String {
    case standard, outdoors, satellite, hybrid
    static let outdoorTiles = "https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}"
    static let outdoorCredit = "Topography: Esri, USGS, NOAA, OpenStreetMap contributors"
}

/// Marker photos follow only bounded HTTPS redirects, strip cross-origin credentials,
/// and abort streaming transfers above 8 MiB before buffering into memory.
private final class CraftMacMarkerPhotoRedirects {
    static let maxPhotoBytes = 8 * 1024 * 1024
    static let delegate = CraftMacTileOverlayDelegate()
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }()
}

final class CraftMacMapView: MKMapView, MKMapViewDelegate {
    weak var box: CraftMacBox?
    private var annotationsByID: [String: MKPointAnnotation] = [:]
    private var overlaysByID: [String: MKPolyline] = [:]
    private var overlayCoordinatesByID: [String: [CLLocationCoordinate2D]] = [:]
    private var overlayColors: [ObjectIdentifier: NSColor] = [:]
    private var overlayWidths: [ObjectIdentifier: CGFloat] = [:]
    private var polygonsByID: [String: MKPolygon] = [:]
    private var polygonCoordinatesByID: [String: [CLLocationCoordinate2D]] = [:]
    private var polygonFills: [ObjectIdentifier: NSColor] = [:]
    private var polygonStrokes: [ObjectIdentifier: NSColor] = [:]
    private var polygonWidths: [ObjectIdentifier: CGFloat] = [:]
    private var initialCameraKey: String?
    private var pendingFitKey: String?
    private var pendingRegion: MKCoordinateRegion?
    /// Each marker's own `onPress` (or `onMarkerPress`) handler, by marker id.
    private(set) var markerHandlers: [String: String] = [:]
    private var authoredPitch: Double?
    private var authoredHeading: Double?
    private var edgePadding = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
    private var markerBearings: [String: Double] = [:]
    private var markerPinColors: [String: NSColor] = [:]
    private struct MarkerPhoto: Equatable {
        let url: URL; let size: CGFloat; let circle: Bool
        init?(_ props: [String: Any]) {
            guard let raw = props["image"] as? String, let url = URL(string: raw), url.scheme?.lowercased() == "https",
                  let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
            self.url = url
            let value = CraftMacMapView.numeric(props["imageSize"] ?? props["imagesize"] ?? props["image-size"]) ?? 30
            size = CGFloat(min(96, max(16, value)))
            circle = (props["imageShape"] ?? props["imageshape"] ?? props["image-shape"]) as? String != "square"
        }
    }
    private var markerPhotos: [String: MarkerPhoto] = [:]
    private var markerPhotoImages: [String: NSImage] = [:]
    private var markerPhotoTasks: [String: URLSessionDataTask] = [:]
    private var markerPhotoRequests: [String: UUID] = [:]
    private var tileOverlay: MKTileOverlay?
    private var tileTemplate: String?
    private var tileReplacesMap = true
    private var appliedBasemap: CraftMacBasemap?
    private var tileHeaders: [String: String] = [:]
    private(set) var vectorOverlay: CraftMacVectorTileOverlay?
    /// The vector source shown or being loaded; a change of it starts over.
    private var vectorKey: String?
    private var vectorCredit = ""
    private var configuredProps: [String: Any] = [:]
    private var reportedErrors: Set<String> = []
    /// `onError({ code, message, url? })`, once for each distinct problem (craft#621).
    private func reportError(_ code: String, _ message: String, url: String? = nil) {
        let key = "\(code)|\(url ?? "")|\(message)"
        // Two problems can take turns, so remembering the last alone would report both on every render.
        guard reportedErrors.count < 256, reportedErrors.insert(key).inserted else { return }
        var event: [String: Any] = ["code": code, "message": message]
        if let url { event["url"] = url }
        fire("onError", event)
    }
    let attribution: NSTextField = {
        let label = NSTextField(labelWithString: "")
        label.font = .systemFont(ofSize: 9); label.textColor = .secondaryLabelColor
        label.drawsBackground = true; label.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.85)
        label.maximumNumberOfLines = 2; label.isHidden = true
        return label
    }()

    // Camera moves: who made the one under way, and the screen's own animated ones.
    /// A person is panning, zooming or rotating: set by their events, cleared when the region settles.
    private var userInteracting = false
    private var userChangingCamera = false
    /// A move the screen asked for (`flyTo`, an animated `region`): reported once, when it ends, as `source: 'api'`.
    private var programmaticMove = false
    private var moveGeneration = 0
    private var regionReportPending = false

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        delegate = self
        showsCompass = false; showsScale = false; isRotateEnabled = false
        showsZoomControls = false
        addSubview(attribution)
        let click = NSClickGestureRecognizer(target: self, action: #selector(clickedMap(_:)))
        // Alongside MapKit's own handling, so a click on a pin still selects it.
        click.delaysPrimaryMouseButtonEvents = false
        addGestureRecognizer(click)
    }
    required init?(coder: NSCoder) { fatalError("Native maps are created from STX") }

    // MARK: Props and children

    func configure(props: [String: Any], children: [Any]) {
        isScrollEnabled = props["scrollEnabled"] as? Bool ?? true
        isZoomEnabled = props["zoomEnabled"] as? Bool ?? true
        isRotateEnabled = props["rotateEnabled"] as? Bool ?? false
        isPitchEnabled = props["pitchEnabled"] as? Bool ?? true
        if let basemap = (props["basemap"] as? String).flatMap({ CraftMacBasemap(rawValue: $0.lowercased()) }) {
            applyBasemap(basemap)
        } else {
            appliedBasemap = nil
            mapType = Self.mapType(props["mapType"] as? String)
            let (headers, problem) = Self.requestHeaders(props["requestHeaders"])
            if let problem { reportError("INVALID_HEADERS", problem) }
            configureTiles(props["tileOverlay"] as? [String: Any], headers: headers)
        }
        configuredProps = props
        configureVectorTiles(props)
        showsCompass = props["showsCompass"] as? Bool ?? false
        showsScale = props["showsScale"] as? Bool ?? false
        showsZoomControls = props["showsZoomControls"] as? Bool ?? false
        authoredPitch = Self.numeric(props["cameraPitch"])
        authoredHeading = Self.numeric(props["cameraHeading"])
        let padding = props["edgePadding"] as? [String: Any]
        func inset(_ name: String) -> CGFloat {
            guard let value = Self.numeric(padding?[name]) else { return 24 }
            return CGFloat(min(10_000, max(0, value)))
        }
        edgePadding = NSEdgeInsets(top: inset("top"), left: inset("left"), bottom: inset("bottom"), right: inset("right"))
        // The user's dot only once location access is already granted: a render never prompts.
        showsUserLocation = props["showsUserLocation"] as? Bool == true && Self.locationPermissionGranted()

        var nextBearings: [String: Double] = [:]
        var nextPinColors: [String: NSColor] = [:]
        var nextPhotos: [String: MarkerPhoto] = [:]
        var nextMarkers: [String: (coordinate: CLLocationCoordinate2D, title: String?, subtitle: String?)] = [:]
        var nextHandlers: [String: String] = [:]
        var nextPolylines: [String: (coordinates: [CLLocationCoordinate2D], color: NSColor, width: CGFloat)] = [:]
        var nextPolylineIDs: [String] = []
        var nextPolygons: [String: (coordinates: [CLLocationCoordinate2D], fill: NSColor, stroke: NSColor, width: CGFloat)] = [:]
        func marker(_ id: String, _ values: [String: Any], _ point: CLLocationCoordinate2D) {
            nextMarkers[id] = (point, values["title"] as? String, values["subtitle"] as? String ?? values["description"] as? String)
            nextPhotos[id] = MarkerPhoto(values)
            if let color = values["pinColor"] as? String { nextPinColors[id] = Self.color(color) }
            if let bearing = Self.numeric(values["bearing"]) { nextBearings[id] = bearing.truncatingRemainder(dividingBy: 360) }
        }
        func polyline(_ id: String, _ values: [String: Any], _ points: [CLLocationCoordinate2D]) {
            let width = CGFloat(Self.numeric(values["strokeWidth"]) ?? 3)
            guard points.count > 1, width > 0 else { return }
            if nextPolylines[id] == nil { nextPolylineIDs.append(id) }
            nextPolylines[id] = (points, Self.color(values["strokeColor"] as? String), width)
        }
        for overlay in props["polylines"] as? [[String: Any]] ?? [] {
            guard let id = (overlay["id"] as? CustomStringConvertible)?.description else { continue }
            polyline(id, overlay, Self.coordinates(overlay["geometry"]))
        }
        for overlay in props["markers"] as? [[String: Any]] ?? [] {
            guard let id = (overlay["id"] as? CustomStringConvertible)?.description, let point = Self.coordinates(overlay["geometry"]).first else { continue }
            marker(id, overlay, point)
        }
        for (index, child) in children.enumerated() {
            guard let node = child as? [String: Any], let rawType = node["type"] as? String else { continue }
            let type = rawType.lowercased()
            let childProps = node["props"] as? [String: Any] ?? [:]
            let childEvents = node["events"] as? [String: String] ?? [:]
            let id = (childProps["id"] as? CustomStringConvertible)?.description ?? (node["id"] as? String) ?? "overlay-\(index)"
            let points = Self.coordinates(childProps["geometry"] ?? Self.coordinateProp(childProps["coordinate"]))
            if type == "mapmarker" || type == "marker" {
                guard let point = points.first else { continue }
                marker(id, childProps, point)
                if let handler = Self.handler(childEvents["onPress"]) ?? Self.handler(childEvents["onMarkerPress"]) { nextHandlers[id] = handler }
            } else if type == "mappolyline" || type == "polyline" {
                polyline(id, childProps, Self.coordinates(childProps["geometry"] ?? Self.coordinateList(childProps["coordinates"])))
            } else if type == "mappolygon" || type == "polygon" {
                let ring = Self.coordinates(childProps["geometry"] ?? Self.coordinateList(childProps["coordinates"]))
                let width = CGFloat(Self.numeric(childProps["strokeWidth"]) ?? 2)
                guard ring.count > 2, width > 0 else { continue }
                nextPolygons[id] = (ring, Self.color(childProps["fillColor"] as? String).withAlphaComponent(0.28), Self.color(childProps["strokeColor"] as? String), width)
            }
        }

        markerBearings = nextBearings
        markerPinColors = nextPinColors
        for id in markerPhotos.keys where markerPhotos[id] != nextPhotos[id] {
            markerPhotoTasks.removeValue(forKey: id)?.cancel()
            markerPhotoRequests.removeValue(forKey: id)
            markerPhotoImages.removeValue(forKey: id)
        }
        markerPhotos = nextPhotos
        let staleMarkers = annotationsByID.keys.filter { nextMarkers[$0] == nil }
        removeAnnotations(staleMarkers.compactMap { annotationsByID.removeValue(forKey: $0) })
        for (id, value) in nextMarkers {
            if let annotation = annotationsByID[id] {
                annotation.coordinate = value.coordinate; annotation.title = value.title; annotation.subtitle = value.subtitle
                if let view = view(for: annotation) { configureMarkerView(view, id: id) }
            } else {
                let annotation = MKPointAnnotation()
                annotation.coordinate = value.coordinate; annotation.title = value.title; annotation.subtitle = value.subtitle
                annotationsByID[id] = annotation
                addAnnotation(annotation)
            }
        }
        markerHandlers = nextHandlers
        for (id, photo) in markerPhotos where markerPhotoRequests[id] == nil { loadMarkerPhoto(photo, id: id) }

        for id in overlaysByID.keys where nextPolylines[id] == nil {
            if let overlay = overlaysByID.removeValue(forKey: id) { removeOverlay(overlay); overlayColors.removeValue(forKey: ObjectIdentifier(overlay)); overlayWidths.removeValue(forKey: ObjectIdentifier(overlay)) }
            overlayCoordinatesByID.removeValue(forKey: id)
        }
        for id in nextPolylineIDs {
            guard let value = nextPolylines[id] else { continue }
            if let overlay = overlaysByID[id], let coordinates = overlayCoordinatesByID[id], Self.coordinatesEqual(coordinates, value.coordinates),
               overlayColors[ObjectIdentifier(overlay)]?.isEqual(value.color) == true, overlayWidths[ObjectIdentifier(overlay)] == value.width { continue }
            if let previous = overlaysByID.removeValue(forKey: id) { removeOverlay(previous); overlayColors.removeValue(forKey: ObjectIdentifier(previous)); overlayWidths.removeValue(forKey: ObjectIdentifier(previous)) }
            let overlay = MKPolyline(coordinates: value.coordinates, count: value.coordinates.count)
            overlaysByID[id] = overlay; overlayCoordinatesByID[id] = value.coordinates
            overlayColors[ObjectIdentifier(overlay)] = value.color; overlayWidths[ObjectIdentifier(overlay)] = value.width
            addOverlay(overlay, level: .aboveLabels)
        }
        for id in polygonsByID.keys where nextPolygons[id] == nil {
            if let polygon = polygonsByID.removeValue(forKey: id) {
                removeOverlay(polygon)
                for key in [ObjectIdentifier(polygon)] { polygonFills.removeValue(forKey: key); polygonStrokes.removeValue(forKey: key); polygonWidths.removeValue(forKey: key) }
            }
            polygonCoordinatesByID.removeValue(forKey: id)
        }
        for (id, value) in nextPolygons {
            if let polygon = polygonsByID[id], let coordinates = polygonCoordinatesByID[id], Self.coordinatesEqual(coordinates, value.coordinates),
               polygonFills[ObjectIdentifier(polygon)]?.isEqual(value.fill) == true, polygonStrokes[ObjectIdentifier(polygon)]?.isEqual(value.stroke) == true,
               polygonWidths[ObjectIdentifier(polygon)] == value.width { continue }
            if let previous = polygonsByID.removeValue(forKey: id) {
                removeOverlay(previous)
                for key in [ObjectIdentifier(previous)] { polygonFills.removeValue(forKey: key); polygonStrokes.removeValue(forKey: key); polygonWidths.removeValue(forKey: key) }
            }
            let polygon = MKPolygon(coordinates: value.coordinates, count: value.coordinates.count)
            polygonsByID[id] = polygon; polygonCoordinatesByID[id] = value.coordinates
            polygonFills[ObjectIdentifier(polygon)] = value.fill; polygonStrokes[ObjectIdentifier(polygon)] = value.stroke; polygonWidths[ObjectIdentifier(polygon)] = value.width
            addOverlay(polygon, level: .aboveLabels)
        }
        // Lines keep their authored order (a casing under its line) when an earlier one changes.
        let owned = Set(overlaysByID.values.map { ObjectIdentifier($0) })
        var ordered = overlays.compactMap { $0 as? MKPolyline }.filter { owned.contains(ObjectIdentifier($0)) }
        for (index, id) in nextPolylineIDs.enumerated() {
            guard let overlay = overlaysByID[id], index < ordered.count, ordered[index] !== overlay,
                  let previousIndex = ordered.firstIndex(where: { $0 === overlay }) else { continue }
            exchangeOverlay(ordered[index], with: ordered[previousIndex])
            ordered.swapAt(index, previousIndex)
        }

        // The camera: a controlled `region`, else an `initialRegion` once, else a fit to what is drawn.
        let animated = props["animated"] as? Bool == true || props["regionAnimated"] as? Bool == true
        if let region = Self.region(props["region"]) {
            pendingFitKey = nil
            pendingRegion = bounds.width > 0 && bounds.height > 0 ? nil : region
            if !Self.regionsMatch(self.region, region) { move(to: region, animated: animated && pendingRegion == nil) }
            initialCameraKey = nil
        } else if let initial = Self.region(props["initialRegion"]) {
            pendingFitKey = nil
            let key = "region:\(Self.regionKey(initial))"
            if initialCameraKey != key {
                pendingRegion = bounds.width > 0 && bounds.height > 0 ? nil : initial
                setRegion(initial, animated: false)
                initialCameraKey = key
            }
        } else if props["fitToBounds"] as? Bool == true {
            let key = "fit:\(Self.overlayKey(markers: nextMarkers.mapValues { $0.coordinate }, polylines: nextPolylines.mapValues { $0.coordinates }, polygons: nextPolygons.mapValues { $0.coordinates })):\(edgePadding.top),\(edgePadding.left),\(edgePadding.bottom),\(edgePadding.right)"
            if initialCameraKey != key {
                pendingFitKey = key
                if fitToOverlays(animated: animated) { initialCameraKey = key; pendingFitKey = nil }
            }
        } else {
            initialCameraKey = nil
            pendingFitKey = nil
        }
        applyCameraOrientation(animated: animated)
    }

    /// Before the box goes: callbacks, downloads and overlays released.
    func destroy() {
        delegate = nil
        moveTimer?.invalidate(); moveTimer = nil; moveGeneration += 1; programmaticMove = false
        markerHandlers.removeAll(); markerBearings.removeAll(); markerPinColors.removeAll()
        markerPhotoTasks.values.forEach { $0.cancel() }
        markerPhotoTasks.removeAll(); markerPhotoRequests.removeAll(); markerPhotoImages.removeAll(); markerPhotos.removeAll()
        removeAnnotations(Array(annotationsByID.values)); annotationsByID.removeAll()
        removeOverlays(overlays)
        overlaysByID.removeAll(); overlayCoordinatesByID.removeAll(); polygonsByID.removeAll(); polygonCoordinatesByID.removeAll()
        overlayColors.removeAll(); overlayWidths.removeAll()
        polygonFills.removeAll(); polygonStrokes.removeAll(); polygonWidths.removeAll()
        (tileOverlay as? CraftMacCachedTileOverlay)?.onFailure = nil
        tileOverlay = nil; tileTemplate = nil
        vectorOverlay?.onFailure = nil; vectorOverlay = nil; vectorKey = nil; configuredProps = [:]
    }

    deinit {
        delegate = nil
        moveTimer?.invalidate()
        moveTimer = nil
        markerPhotoTasks.values.forEach { $0.cancel() }
        (tileOverlay as? CraftMacCachedTileOverlay)?.onFailure = nil
    }

    private func applyBasemap(_ basemap: CraftMacBasemap) {
        if appliedBasemap != basemap {
            appliedBasemap = basemap
            if #available(macOS 13.0, *) {
                switch basemap {
                case .satellite: preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .realistic)
                case .hybrid: preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .realistic)
                case .outdoors: preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
                case .standard: preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .realistic)
                }
            } else {
                mapType = basemap == .satellite ? .satellite : basemap == .hybrid ? .hybrid : basemap == .outdoors ? .mutedStandard : .standard
            }
        }
        configureTiles(basemap == .outdoors ? ["urlTemplate": CraftMacBasemap.outdoorTiles, "attribution": CraftMacBasemap.outdoorCredit] : nil, replacesMap: false)
    }

    /// An authored raster `tileOverlay` (https, `{z}/{x}/{y}`, with its attribution) replaces Apple's map; a
    /// basemap's topography draws over it. A template without attribution is not drawn: credit is required.
    private func configureTiles(_ options: [String: Any]?, replacesMap: Bool = true, headers: [String: String] = [:]) {
        let template = options?["urlTemplate"] as? String
        let credit = options?["attribution"] as? String ?? ""
        let valid = template.map { value in value.hasPrefix("https://") && ["{z}", "{x}", "{y}"].allSatisfy { value.contains($0) } } ?? false
        let next = valid && !credit.isEmpty ? template : nil
        if tileTemplate != next || tileReplacesMap != replacesMap || tileHeaders != headers {
            if let overlay = tileOverlay {
                (overlay as? CraftMacCachedTileOverlay)?.onFailure = nil
                removeOverlay(overlay)
            }
            tileOverlay = nil; tileTemplate = next; tileReplacesMap = replacesMap; tileHeaders = headers
            if let next {
                let overlay = CraftMacCachedTileOverlay(urlTemplate: next)
                overlay.headers = headers
                overlay.onFailure = { [weak self] reason in self?.reportError("TILE_LOAD_FAILED", reason, url: next) }
                overlay.canReplaceMapContent = replacesMap
                overlay.maximumZ = 19
                tileOverlay = overlay
                insertOverlay(overlay, at: 0, level: replacesMap ? .aboveRoads : .aboveLabels)
            }
        }
        attribution.stringValue = next == nil ? "" : credit
        attribution.isHidden = next == nil
        needsLayout = true
    }
    /// `styleUrl` or `vectorTiles`, drawn in place of Apple's map and any raster tiles. The map under it stays until
    /// the style has loaded, and stays for good when it does not.
    private func configureVectorTiles(_ props: [String: Any]) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, headers = Self.requestHeaders(props["requestHeaders"]).headers
        let request: CraftMacVectorMap.Request?
        do { request = try CraftMacVectorMap.request(props, dark: dark) } catch {
            if let problem = error as? CraftMacVectorMap.Problem { reportError(problem.code, problem.message, url: problem.url) }
            request = nil
        }
        // Without `layers` the plain style follows light and dark; every other source is the same in both.
        let authored = ["styleUrl": props["styleUrl"] ?? "", "vectorTiles": props["vectorTiles"] ?? "", "headers": headers, "dark": dark] as [String: Any]
        let key = request == nil ? nil : (try? JSONSerialization.data(withJSONObject: authored, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) }
        if key != vectorKey {
            vectorKey = key
            if let overlay = vectorOverlay, request == nil { overlay.onFailure = nil; removeOverlay(overlay); vectorOverlay = nil; vectorCredit = "" }
            if let request {
                CraftMacVectorMap.load(request, headers: headers) { [weak self] result in
                    guard let self, self.vectorKey == key else { return }
                    if let old = self.vectorOverlay { old.onFailure = nil; self.removeOverlay(old); self.vectorOverlay = nil }
                    switch result {
                    case .failure(let problem): self.vectorCredit = ""; self.reportError(problem.code, problem.message, url: problem.url)
                    case .success((let style, let sent)):
                        let overlay = CraftMacVectorTileOverlay(style: style)
                        overlay.headers = sent
                        overlay.onFailure = { [weak self] reason in self?.reportError("TILE_LOAD_FAILED", reason, url: nil) }
                        self.vectorOverlay = overlay; self.vectorCredit = style.attribution
                        // Over a basemap's raster tiles, under the screen's own lines and polygons.
                        self.insertOverlay(overlay, at: self.tileOverlay == nil ? 0 : 1, level: .aboveRoads)
                        if !style.unsupported.isEmpty { self.reportError("UNSUPPORTED_STYLE", "Not drawn: \(style.unsupported.joined(separator: "; "))", url: props["styleUrl"] as? String) }
                    }
                    self.showVectorCredit()
                }
            }
        }
        showVectorCredit()
    }
    /// The `attribution` prop, or else what the style's sources say; the raster tiles' own credit is under the map then.
    private func showVectorCredit() {
        guard vectorOverlay != nil else { return }
        let authored = configuredProps["attribution"] as? String ?? ""
        attribution.stringValue = authored.isEmpty ? vectorCredit : authored
        attribution.isHidden = attribution.stringValue.isEmpty
        needsLayout = true
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if configuredProps["vectorTiles"] != nil { configureVectorTiles(configuredProps) }
    }
    var tileOverlayTemplate: String? { tileTemplate }
    var tileOverlayHeaders: [String: String] { (tileOverlay as? CraftMacCachedTileOverlay)?.headers ?? [:] }

    private func applyCameraOrientation(animated: Bool = false) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let next = camera.copy() as! MKMapCamera
        var changed = false
        if let pitch = authoredPitch {
            let value = CGFloat(min(60, max(0, pitch)))
            if abs(next.pitch - value) > 0.01 { next.pitch = value; changed = true }
        }
        if let heading = authoredHeading {
            let value = heading.truncatingRemainder(dividingBy: 360)
            if abs(next.heading - value) > 0.01 { next.heading = value; changed = true }
        }
        if changed { if animated { animate(to: next, duration: nil) } else { place(next) } }
    }

    // MARK: Animated camera (`animated`, and the `Map` module's flyTo, fitBounds and animateCamera)

    /// Whether moves jump instead of animating: the person asked the system to reduce motion.
    static var reducesMotionOverride: Bool?
    static var reducesMotion: Bool { reducesMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func move(to region: MKCoordinateRegion, animated: Bool, duration: Double? = nil) {
        guard animated, !Self.reducesMotion, bounds.width > 0 else { cancelMove(); setRegion(region, animated: false); return }
        animate(to: camera(for: region, pitch: camera.pitch, heading: camera.heading), duration: duration)
    }

    /// A camera that shows `region` at this map's size: MapKit answers that only for a map of that size,
    /// so a second, unseen map of the same size is asked.
    private lazy var measuringMap = MKMapView(frame: .zero)
    func camera(for region: MKCoordinateRegion, pitch: CGFloat, heading: CLLocationDirection) -> MKMapCamera {
        measuringMap.frame = bounds
        measuringMap.setRegion(region, animated: false)
        let measured = measuringMap.camera
        return MKMapCamera(lookingAtCenter: measured.centerCoordinate, fromDistance: measured.centerCoordinateDistance, pitch: pitch, heading: heading)
    }

    /// Moves to `target` over `duration` seconds (0.8 when nil), cancelling any move under way; reported
    /// once as `source: 'api'` when it ends. Jumps when motion is reduced. Drawn frame by frame here:
    /// MapKit's own animated setters take no duration, and the Mac's animator proxy does not animate a camera.
    func animate(to target: MKMapCamera, duration: Double?) {
        moveTimer?.invalidate(); moveTimer = nil
        moveGeneration += 1
        let generation = moveGeneration
        programmaticMove = true
        userInteracting = false; userChangingCamera = false
        let seconds = min(10, duration ?? 0.8)
        if Self.reducesMotion || seconds <= 0 || window == nil {
            place(target)
            finishMove(generation)
            return
        }
        let from = camera.copy() as! MKMapCamera
        let started = CACurrentMediaTime()
        // The shorter way round for the heading, and distance in log space, so a zoom feels even.
        var turn = (target.heading - from.heading).truncatingRemainder(dividingBy: 360)
        if turn > 180 { turn -= 360 } else if turn < -180 { turn += 360 }
        let fromDistance = log(max(1, from.centerCoordinateDistance)), toDistance = log(max(1, target.centerCoordinateDistance))
        let fromPoint = MKMapPoint(from.centerCoordinate), toPoint = MKMapPoint(target.centerCoordinate)
        var dx = toPoint.x - fromPoint.x
        // Across the antimeridian when that is shorter.
        if abs(dx) > MKMapSize.world.width / 2 { dx -= dx.sign == .minus ? -MKMapSize.world.width : MKMapSize.world.width }
        let dy = toPoint.y - fromPoint.y
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self, generation == self.moveGeneration else { timer.invalidate(); return }
            let t = min(1, (CACurrentMediaTime() - started) / seconds)
            let eased = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
            var x = fromPoint.x + dx * eased
            if x < 0 { x += MKMapSize.world.width } else if x > MKMapSize.world.width { x -= MKMapSize.world.width }
            let frame = MKMapCamera(lookingAtCenter: MKMapPoint(x: x, y: fromPoint.y + dy * eased).coordinate,
                                    fromDistance: exp(fromDistance + (toDistance - fromDistance) * eased),
                                    pitch: from.pitch + (target.pitch - from.pitch) * CGFloat(eased),
                                    heading: (from.heading + turn * eased + 360).truncatingRemainder(dividingBy: 360))
            self.place(t >= 1 ? target : frame)
            if t >= 1 { timer.invalidate(); self.moveTimer = nil; self.finishMove(generation) }
        }
        RunLoop.main.add(timer, forMode: .common)
        moveTimer = timer
    }
    private var moveTimer: Timer?
    /// The screen's own camera. `rotateEnabled` and `pitchEnabled` are about a person's gestures, as on
    /// iOS, but the Mac's MapKit also drops a heading or pitch set in code while they are off.
    func place(_ next: MKMapCamera) {
        let rotates = isRotateEnabled, pitches = isPitchEnabled
        isRotateEnabled = true; isPitchEnabled = true
        setCamera(next, animated: false)
        isRotateEnabled = rotates; isPitchEnabled = pitches
    }
    /// Stops the screen's move where it is, unreported: a jump the screen asked for replaces it.
    private func cancelMove() {
        guard programmaticMove || moveTimer != nil else { return }
        moveTimer?.invalidate(); moveTimer = nil; moveGeneration += 1; programmaticMove = false
    }
    private func finishMove(_ generation: Int) {
        guard generation == moveGeneration, programmaticMove else { return }
        programmaticMove = false
        reportRegionChangeComplete(source: "api")
    }
    /// Whether the screen's own move is under way.
    var isMoving: Bool { programmaticMove }

    /// `flyTo({ center, zoom | span, pitch, heading, duration })`: `zoom` is the web map zoom level
    /// (0 shows the world in 256 points), `duration` in milliseconds.
    func flyTo(_ options: [String: Any]) throws {
        let center = try Self.coordinate(options["center"]) ?? self.centerCoordinate
        var region = MKCoordinateRegion(center: center, span: self.region.span)
        if let span = options["span"] as? [String: Any], let lat = Self.numeric(span["latitudeDelta"]), let lon = Self.numeric(span["longitudeDelta"]), lat > 0, lon > 0 {
            region.span = MKCoordinateSpan(latitudeDelta: min(180, lat), longitudeDelta: min(360, lon))
        } else if let zoom = Self.numeric(options["zoom"]) {
            region.span = Self.span(zoom: min(22, max(0, zoom)), center: center, size: bounds.size)
        }
        let pitch = CGFloat(min(60, max(0, Self.numeric(options["pitch"]) ?? Double(camera.pitch))))
        let heading = (Self.numeric(options["heading"]) ?? camera.heading).truncatingRemainder(dividingBy: 360)
        animate(to: camera(for: region, pitch: pitch, heading: heading), duration: Self.seconds(options["duration"]))
    }
    /// `fitBounds(bounds, { padding, duration })`: bounds as `{ north, south, east, west }` or `[[lng, lat], [lng, lat]]`.
    func fitBounds(_ raw: Any?, options: [String: Any]) throws {
        guard let rect = Self.mapRect(raw) else { throw CraftMacMapError(code: "INVALID_ARGUMENT", message: "fitBounds needs { north, south, east, west } or [[west, south], [east, north]].") }
        let padding = Self.numeric(options["padding"]).map { CGFloat(max(0, $0)) }
        let insets = padding.map { NSEdgeInsets(top: $0, left: $0, bottom: $0, right: $0) } ?? edgePadding
        let fitted = mapRectThatFits(rect, edgePadding: insets)
        animate(to: camera(for: MKCoordinateRegion(fitted), pitch: camera.pitch, heading: camera.heading), duration: Self.seconds(options["duration"]))
    }
    /// `animateCamera({ center, altitude | distance, pitch, heading }, { duration })`.
    func animateCamera(_ raw: [String: Any], options: [String: Any]) throws {
        let next = camera.copy() as! MKMapCamera
        if let center = try Self.coordinate(raw["center"]) { next.centerCoordinate = center }
        if let distance = Self.numeric(raw["distance"] ?? raw["altitude"]), distance > 0 { next.centerCoordinateDistance = distance }
        if let pitch = Self.numeric(raw["pitch"]) { next.pitch = CGFloat(min(60, max(0, pitch))) }
        if let heading = Self.numeric(raw["heading"]) { next.heading = heading.truncatingRemainder(dividingBy: 360) }
        animate(to: next, duration: Self.seconds(options["duration"] ?? raw["duration"]))
    }

    // MARK: Pointer and keyboard: what a person does moves the map, and stops a move the screen made.

    private func personMoves() {
        userInteracting = true
        if programmaticMove {
            // A person's gesture cancels the screen's move where it is.
            moveGeneration += 1; programmaticMove = false
            moveTimer?.invalidate(); moveTimer = nil
        }
    }
    override func mouseDown(with event: NSEvent) {
        personMoves()
        super.mouseDown(with: event)
        // MapKit tracks the drag inside mouseDown: a click that moved nothing is no camera change.
        if !userChangingCamera { userInteracting = false }
    }
    override func scrollWheel(with event: NSEvent) { personMoves(); super.scrollWheel(with: event) }
    override func magnify(with event: NSEvent) { personMoves(); super.magnify(with: event) }
    override func rotate(with event: NSEvent) { personMoves(); super.rotate(with: event) }
    override func keyDown(with event: NSEvent) { personMoves(); super.keyDown(with: event) }
    override var acceptsFirstResponder: Bool { true }

    @objc private func clickedMap(_ gesture: NSClickGestureRecognizer) {
        guard gesture.state == .ended, box?.events["onPress"] != nil else { return }
        let point = gesture.location(in: self)
        var touched = hitTest(convert(point, to: superview))
        while let view = touched, view !== self {
            if view is MKAnnotationView { return }
            touched = view.superview
        }
        let coordinate = convert(point, toCoordinateFrom: self)
        fire("onPress", ["latitude": coordinate.latitude, "longitude": coordinate.longitude])
    }
    /// What a click at `point` (in this view) reports, without the mouse: the test fixtures' way in.
    func simulateClick(at point: CGPoint) {
        let coordinate = convert(point, toCoordinateFrom: self)
        fire("onPress", ["latitude": coordinate.latitude, "longitude": coordinate.longitude])
    }

    private func fire(_ name: String, _ event: [String: Any]) {
        var payload = event; payload["nativeEvent"] = event
        box?.fire(name, payload)
    }
    private func regionPayload(source: String) -> [String: Any] {
        ["center": ["latitude": region.center.latitude, "longitude": region.center.longitude],
         "span": ["latitudeDelta": region.span.latitudeDelta, "longitudeDelta": region.span.longitudeDelta],
         "heading": camera.heading, "pitch": Double(camera.pitch), "source": source]
    }
    private func reportRegionChangeComplete(source: String) { fire("onRegionChangeComplete", regionPayload(source: source)) }

    // MARK: MKMapViewDelegate

    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
        userChangingCamera = userChangingCamera || (userInteracting && !programmaticMove)
    }
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
        guard userChangingCamera || userInteracting || programmaticMove, box?.events["onRegionChange"] != nil, !regionReportPending else { return }
        // At most once per turn of the run loop, however many frames a move draws.
        regionReportPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.regionReportPending = false
            self.fire("onRegionChange", self.regionPayload(source: self.programmaticMove ? "api" : "user"))
        }
    }
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        for (id, annotation) in annotationsByID { if let view = view(for: annotation) { configureMarkerView(view, id: id) } }
        if userChangingCamera {
            userChangingCamera = false; userInteracting = false
            reportRegionChangeComplete(source: "user")
        }
    }
    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
        guard let id = annotationsByID.first(where: { $0.value === annotation })?.key else { return nil }
        let view = (dequeueReusableAnnotationView(withIdentifier: "craft-native-marker") as? CraftMacMarkerAnnotationView)
            ?? CraftMacMarkerAnnotationView(annotation: annotation, reuseIdentifier: "craft-native-marker")
        view.annotation = annotation
        view.onActivate = { [weak self] in self?.markerPressed(id) }
        configureMarkerView(view, id: id)
        view.setAccessibilityIdentifier(id)
        view.setAccessibilityLabel((annotation.title ?? nil) ?? id)
        return view
    }
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
        guard let annotation = view.annotation, let id = annotationsByID.first(where: { $0.value === annotation })?.key else { return }
        markerPressed(id)
        deselectAnnotation(annotation, animated: false)
    }
    /// A marker's own handler, else the map's `onMarkerPress`, with `{ id }` as on iOS.
    func markerPressed(_ id: String) {
        let event: [String: Any] = ["id": id]
        var payload = event; payload["nativeEvent"] = event
        if let handler = markerHandlers[id] { box?.fireHandler(handler, payload) } else { box?.fire("onMarkerPress", payload) }
    }
    func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
        if let tiles = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: tiles) }
        if let polygon = overlay as? MKPolygon {
            let renderer = MKPolygonRenderer(polygon: polygon)
            renderer.fillColor = polygonFills[ObjectIdentifier(polygon)] ?? NSColor.systemBlue.withAlphaComponent(0.28)
            renderer.strokeColor = polygonStrokes[ObjectIdentifier(polygon)] ?? .systemBlue
            renderer.lineWidth = polygonWidths[ObjectIdentifier(polygon)] ?? 2
            return renderer
        }
        let renderer = MKPolylineRenderer(overlay: overlay)
        renderer.strokeColor = overlayColors[ObjectIdentifier(overlay)] ?? .systemBlue
        renderer.lineWidth = overlayWidths[ObjectIdentifier(overlay)] ?? 3
        return renderer
    }

    // MARK: Markers

    private func configureMarkerView(_ view: MKAnnotationView, id: String) {
        if let photo = markerPhotoImages[id] {
            view.image = photo; view.frameCenterRotation = 0
            view.displayPriority = .required
            view.collisionMode = markerPhotos[id]?.circle == true ? .circle : .rectangle
            view.zPriority = .max
            view.setAccessibilityElement(true); view.setAccessibilityRole(.button)
        } else if let bearing = markerBearings[id] {
            let color = markerPinColors[id] ?? .systemGreen
            view.image = Self.markerImage(color: color, direction: true)
            // Counter-clockwise in AppKit, so a bearing (clockwise from north) turns the other way.
            view.frameCenterRotation = -CGFloat(bearing - camera.heading)
            view.displayPriority = .defaultLow
            view.collisionMode = .circle
            view.setAccessibilityElement(false)
        } else {
            let color = markerPinColors[id] ?? .systemRed
            view.image = Self.markerImage(color: color, direction: false)
            view.frameCenterRotation = 0
            view.displayPriority = .required
            view.collisionMode = .rectangle
            view.zPriority = .max
            view.setAccessibilityElement(true); view.setAccessibilityRole(.button)
        }
    }

    private func loadMarkerPhoto(_ photo: MarkerPhoto, id: String) {
        let request = UUID()
        markerPhotoRequests[id] = request
        let task = CraftMacMarkerPhotoRedirects.session.dataTask(with: photo.url)
        CraftMacMarkerPhotoRedirects.delegate.register(task: task, maxBytes: CraftMacMarkerPhotoRedirects.maxPhotoBytes) { [weak self] data, response, error, tooLarge, redirectBlocked in
            let http = response as? HTTPURLResponse
            let accepted = error == nil && !tooLarge && !redirectBlocked
                && http?.statusCode == 200
                && http?.url?.scheme?.lowercased() == "https"
                && (data?.count ?? 0) <= CraftMacMarkerPhotoRedirects.maxPhotoBytes
            let decoded = accepted ? data.flatMap(NSImage.init(data:)) : nil
            DispatchQueue.main.async {
                guard let self, self.markerPhotoRequests[id] == request else { return }
                self.markerPhotoTasks.removeValue(forKey: id)
                guard let decoded, decoded.size.width > 0, decoded.size.height > 0 else { return }
                let size = CGSize(width: photo.size, height: photo.size)
                self.markerPhotoImages[id] = NSImage(size: size, flipped: false) { bounds in
                    if photo.circle { NSBezierPath(ovalIn: bounds).addClip() }
                    let factor = max(photo.size / decoded.size.width, photo.size / decoded.size.height)
                    let drawn = CGSize(width: decoded.size.width * factor, height: decoded.size.height * factor)
                    decoded.draw(in: CGRect(x: (photo.size - drawn.width) / 2, y: (photo.size - drawn.height) / 2, width: drawn.width, height: drawn.height))
                    return true
                }
                if let annotation = self.annotationsByID[id], let view = self.view(for: annotation) { self.configureMarkerView(view, id: id) }
            }
        }
        markerPhotoTasks[id] = task
        task.resume()
    }

    private static let markerImages: NSCache<NSString, NSImage> = { let cache = NSCache<NSString, NSImage>(); cache.countLimit = 64; return cache }()
    static func markerImage(color: NSColor, direction: Bool) -> NSImage {
        let key = "\(direction ? "chevron" : "pin"):\(color.description)" as NSString
        if let cached = markerImages.object(forKey: key) { return cached }
        let image: NSImage
        if direction {
            image = NSImage(size: CGSize(width: 16, height: 16), flipped: true) { _ in
                let chevron = NSBezierPath()
                chevron.move(to: CGPoint(x: 8, y: 2.5)); chevron.line(to: CGPoint(x: 13.5, y: 12))
                chevron.line(to: CGPoint(x: 8, y: 9.25)); chevron.line(to: CGPoint(x: 2.5, y: 12)); chevron.close()
                chevron.lineJoinStyle = .round
                NSColor.white.setStroke(); chevron.lineWidth = 3; chevron.stroke()
                color.setFill(); chevron.fill()
                return true
            }
        } else {
            image = NSImage(size: CGSize(width: 28, height: 28), flipped: true) { rect in
                let border = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 13, yRadius: 13)
                NSColor.white.setFill(); border.fill()
                color.setStroke(); border.lineWidth = 1.5; border.stroke()
                let symbol = NSImage(systemSymbolName: "mappin", accessibilityDescription: nil)?
                    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold).applying(.init(paletteColors: [color])))
                symbol?.draw(in: CGRect(x: 7, y: 5, width: 14, height: 18))
                return true
            }
        }
        markerImages.setObject(image, forKey: key)
        return image
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        if !attribution.isHidden {
            let size = attribution.sizeThatFits(CGSize(width: max(0, bounds.width - 56), height: 40))
            let bottom = min(edgePadding.bottom, max(0, bounds.height - 40)) + 8
            attribution.frame = CGRect(x: bounds.width - size.width - 8, y: isFlipped ? bounds.height - size.height - bottom : bottom, width: size.width, height: size.height)
            if subviews.last !== attribution { addSubview(attribution, positioned: .above, relativeTo: nil) }
        }
        if let region = pendingRegion, bounds.width > 0, bounds.height > 0 {
            pendingRegion = nil
            setRegion(region, animated: false)
            applyCameraOrientation()
        }
        guard let key = pendingFitKey else { return }
        pendingFitKey = nil
        guard fitToOverlays(animated: false) else { pendingFitKey = key; return }
        initialCameraKey = key
        applyCameraOrientation()
    }

    @discardableResult
    private func fitToOverlays(animated: Bool) -> Bool {
        guard bounds.width > 0, bounds.height > 0 else { return false }
        var rect = MKMapRect.null
        for overlay in overlaysByID.values { rect = rect.union(overlay.boundingMapRect) }
        for polygon in polygonsByID.values { rect = rect.union(polygon.boundingMapRect) }
        for annotation in annotationsByID.values { let point = MKMapPoint(annotation.coordinate); rect = rect.union(MKMapRect(x: point.x, y: point.y, width: 0, height: 0)) }
        guard !rect.isNull else { return false }
        var inset = edgePadding
        let horizontal = inset.left + inset.right, vertical = inset.top + inset.bottom
        let availableWidth = max(0, bounds.width - 40), availableHeight = max(0, bounds.height - 40)
        if horizontal > availableWidth && horizontal > 0 { inset.left *= availableWidth / horizontal; inset.right *= availableWidth / horizontal }
        if vertical > availableHeight && vertical > 0 { inset.top *= availableHeight / vertical; inset.bottom *= availableHeight / vertical }
        if animated && !Self.reducesMotion {
            animate(to: camera(for: MKCoordinateRegion(mapRectThatFits(rect, edgePadding: inset)), pitch: camera.pitch, heading: camera.heading), duration: nil)
        } else {
            setVisibleMapRect(rect, edgePadding: inset, animated: false)
        }
        return true
    }

    // MARK: Values

    static func numeric(_ value: Any?) -> Double? {
        if let number = craftNativeNumber(value) { let double = number.doubleValue; return double.isFinite ? double : nil }
        if let text = value as? String, let double = Double(text), double.isFinite { return double }
        return nil
    }
    static func handler(_ value: String?) -> String? { value.flatMap { $0.isEmpty ? nil : $0 } }
    /// `[lat, lng, lat, lng, …]`, as the stx compiler writes `geometry`.
    static func coordinates(_ value: Any?) -> [CLLocationCoordinate2D] {
        let numbers = (value as? [Any])?.compactMap(numeric) ?? []
        return stride(from: 0, to: numbers.count - 1, by: 2).compactMap {
            let latitude = numbers[$0], longitude = numbers[$0 + 1]
            guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
            return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }
    }
    /// `coordinate={{ latitude, longitude }}`, as a flat `geometry`.
    static func coordinateProp(_ value: Any?) -> [Any]? {
        guard let value = value as? [String: Any], let latitude = numeric(value["latitude"]), let longitude = numeric(value["longitude"]) else { return nil }
        return [latitude, longitude]
    }
    /// `coordinates={[{ latitude, longitude }, …]}`, as a flat `geometry`.
    static func coordinateList(_ value: Any?) -> [Any]? {
        guard let list = value as? [[String: Any]] else { return nil }
        return list.flatMap { coordinateProp($0) ?? [] }
    }
    /// `{ latitude, longitude }`, or `[lng, lat]` as GeoJSON writes a position; throws on one out of range.
    static func coordinate(_ value: Any?) throws -> CLLocationCoordinate2D? {
        guard let value else { return nil }
        var latitude: Double?, longitude: Double?
        if let object = value as? [String: Any] { latitude = numeric(object["latitude"] ?? object["lat"]); longitude = numeric(object["longitude"] ?? object["lng"] ?? object["lon"]) }
        else if let pair = value as? [Any], pair.count >= 2 { longitude = numeric(pair[0]); latitude = numeric(pair[1]) }
        guard let latitude, let longitude, (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw CraftMacMapError(code: "INVALID_ARGUMENT", message: "A center is { latitude, longitude } or [longitude, latitude], inside the world.")
        }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    /// The span a web map shows at `zoom` for a view of `size`: 256 points hold the world at zoom 0.
    static func span(zoom: Double, center: CLLocationCoordinate2D, size: CGSize) -> MKCoordinateSpan {
        let worldPoints = 256 * pow(2, zoom)
        let longitudeDelta = min(360, 360 * Double(max(1, size.width)) / worldPoints)
        // Mercator: the latitude span at the centre, from the map points the height covers.
        let centerPoint = MKMapPoint(center)
        let pointsPerScreenPoint = MKMapSize.world.width / worldPoints
        let top = MKMapPoint(x: centerPoint.x, y: max(0, centerPoint.y - Double(size.height) / 2 * pointsPerScreenPoint)).coordinate
        let bottom = MKMapPoint(x: centerPoint.x, y: min(MKMapSize.world.height, centerPoint.y + Double(size.height) / 2 * pointsPerScreenPoint)).coordinate
        return MKCoordinateSpan(latitudeDelta: max(0.000_01, min(180, top.latitude - bottom.latitude)), longitudeDelta: max(0.000_01, longitudeDelta))
    }
    static func seconds(_ milliseconds: Any?) -> Double? { numeric(milliseconds).map { max(0, $0) / 1000 } }
    static func mapRect(_ value: Any?) -> MKMapRect? {
        var north: Double?, south: Double?, east: Double?, west: Double?
        if let object = value as? [String: Any] { north = numeric(object["north"]); south = numeric(object["south"]); east = numeric(object["east"]); west = numeric(object["west"]) }
        else if let corners = value as? [[Any]], corners.count == 2, corners[0].count >= 2, corners[1].count >= 2 {
            west = numeric(corners[0][0]); south = numeric(corners[0][1]); east = numeric(corners[1][0]); north = numeric(corners[1][1])
        }
        guard let north, let south, let east, let west, north > south, (-90...90).contains(north), (-90...90).contains(south), (-180...180).contains(east), (-180...180).contains(west) else { return nil }
        let a = MKMapPoint(CLLocationCoordinate2D(latitude: north, longitude: west)), b = MKMapPoint(CLLocationCoordinate2D(latitude: south, longitude: east))
        return MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }
    static func coordinatesEqual(_ lhs: [CLLocationCoordinate2D], _ rhs: [CLLocationCoordinate2D]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { $0.latitude == $1.latitude && $0.longitude == $1.longitude }
    }
    static func regionsMatch(_ a: MKCoordinateRegion, _ b: MKCoordinateRegion) -> Bool {
        abs(a.center.latitude - b.center.latitude) <= 0.000_000_01 && abs(a.center.longitude - b.center.longitude) <= 0.000_000_01
            && abs(a.span.latitudeDelta - b.span.latitudeDelta) <= 0.000_000_01 && abs(a.span.longitudeDelta - b.span.longitudeDelta) <= 0.000_000_01
    }
    static func regionKey(_ region: MKCoordinateRegion) -> String { "\(region.center.latitude),\(region.center.longitude),\(region.span.latitudeDelta),\(region.span.longitudeDelta)" }
    static func overlayKey(markers: [String: CLLocationCoordinate2D], polylines: [String: [CLLocationCoordinate2D]], polygons: [String: [CLLocationCoordinate2D]]) -> String {
        func line(_ points: [CLLocationCoordinate2D]) -> String { points.map { "\($0.latitude),\($0.longitude)" }.joined(separator: ";") }
        let m = markers.keys.sorted().map { "\($0):\(markers[$0]!.latitude),\(markers[$0]!.longitude)" }.joined(separator: "|")
        let p = polylines.keys.sorted().map { "\($0):" + line(polylines[$0]!) }.joined(separator: "|")
        let g = polygons.keys.sorted().map { "\($0):" + line(polygons[$0]!) }.joined(separator: "|")
        return "m[\(m)]p[\(p)]g[\(g)]"
    }
    static func region(_ value: Any?) -> MKCoordinateRegion? {
        guard let value = value as? [String: Any], let center = value["center"] as? [String: Any], let span = value["span"] as? [String: Any],
              let latitude = numeric(center["latitude"]), let longitude = numeric(center["longitude"]),
              let latitudeDelta = numeric(span["latitudeDelta"]) ?? numeric(span["latitude_delta"]),
              let longitudeDelta = numeric(span["longitudeDelta"]) ?? numeric(span["longitude_delta"]),
              (-90...90).contains(latitude), (-180...180).contains(longitude),
              latitudeDelta > 0, latitudeDelta <= 180, longitudeDelta > 0, longitudeDelta <= 360,
              latitude - latitudeDelta / 2 >= -90, latitude + latitudeDelta / 2 <= 90 else { return nil }
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), span: MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta))
    }
    static func color(_ value: String?) -> NSColor {
        switch value?.lowercased() {
        case "label": return .labelColor
        case "secondarylabel", "secondary-label": return .secondaryLabelColor
        case "red": return .systemRed
        case "green": return .systemGreen
        case "orange": return .systemOrange
        case "purple": return .systemPurple
        case "yellow": return .systemYellow
        case nil: return .systemBlue
        default: return CraftMacColor.parse(value, fallback: .systemBlue)
        }
    }
    static func mapType(_ value: String?) -> MKMapType {
        switch value?.lowercased() {
        case "satellite": return .satellite
        case "hybrid": return .hybrid
        case "muted_standard", "mutedstandard": return .mutedStandard
        default: return .standard
        }
    }
    /// `requestHeaders`: HTTP token names and one-line printable values; Host, Cookie and framing headers are
    /// the HTTP stack's. The headers kept, and a reason when some were refused.
    static func requestHeaders(_ value: Any?) -> (headers: [String: String], problem: String?) {
        guard let raw = value as? [String: Any] else { return ([:], nil) }
        let token = CharacterSet(charactersIn: "!#$%&'*+.^_`|~0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-")
        let refused: Set<String> = ["host", "content-length", "transfer-encoding", "connection", "cookie", "upgrade"]
        var headers: [String: String] = [:], dropped: [String] = []
        for (name, value) in raw {
            guard let text = value as? String, !name.isEmpty, name.unicodeScalars.allSatisfy(token.contains), !refused.contains(name.lowercased()),
                  text.unicodeScalars.allSatisfy({ ($0.value >= 0x20 && $0.value <= 0x7e) || $0 == "\t" }) else { dropped.append(name); continue }
            headers[name] = text
        }
        return (headers, dropped.isEmpty ? nil : "requestHeaders refused: \(dropped.sorted().joined(separator: ", ")). Names are HTTP tokens, values printable ASCII on one line, and Host, Cookie and framing headers are not set by a map.")
    }
    /// MapKit draws raster tiles only: a vector style or tileset is refused with what to do instead (craft#621).
    private static let permissionProbe = CLLocationManager()
    static func locationPermissionGranted() -> Bool {
        let status = permissionProbe.authorizationStatus
        return status == .authorizedAlways || status == .authorized
    }
    // Read by the fixtures and the test driver.
    var markerIDs: [String] { annotationsByID.keys.sorted() }
    var polylineIDs: [String] { overlaysByID.keys.sorted() }
    var polygonIDs: [String] { polygonsByID.keys.sorted() }
    var overlayStyleCount: Int { overlayColors.count + overlayWidths.count + polygonFills.count + polygonStrokes.count + polygonWidths.count }
    func annotation(_ id: String) -> MKPointAnnotation? { annotationsByID[id] }
    func polylineColor(_ id: String) -> NSColor? { overlaysByID[id].flatMap { overlayColors[ObjectIdentifier($0)] } }
}

struct CraftMacMapError: Error { let code: String; let message: String }

extension CraftMacMapView {
    /// The `Map` module: `flyTo`, `fitBounds` and `animateCamera` on the map whose node id is `nodeId`.
    static func perform(_ method: String, options: [String: Any], renderer: CraftMacRenderer?, answer: (Any) -> Void, fail: (String, String) -> Void) {
        guard let nodeId = options["nodeId"] as? String, let map = renderer?.boxes[nodeId]?.control as? CraftMacMapView else {
            fail("VIEW_NOT_FOUND", "Map.\(method) could not find a mounted Map \(options["nodeId"] as? String ?? "")"); return
        }
        do {
            switch method {
            case "flyTo": try map.flyTo(options)
            case "fitBounds": try map.fitBounds(options["bounds"], options: options)
            case "animateCamera": try map.animateCamera(options["camera"] as? [String: Any] ?? options, options: options)
            default: fail("CAPABILITY_DISABLED", "Unsupported map operation: \(method)"); return
            }
            answer(true)
        } catch let error as CraftMacMapError { fail(error.code, error.message) }
        catch { fail("MAP_ERROR", error.localizedDescription) }
    }
}
#endif
