import AppKit
import MapKit

// `Map` through the real renderer and a real MKMapView, built the way `buildMacOSNative({ maps: true })`
// builds it: children become pins, lines and polygons, clicks and marker presses reach their handlers
// with the iOS host's payloads, and the camera moves on request (#619, #622). Nothing here needs tiles.

/// A window on a screen with one pixel a point, whatever the Mac's own has.
private final class OnePixelWindow: NSWindow { override var backingScaleFactor: CGFloat { 1 } }

final class FixtureNetwork {
    let session = URLSession.shared
    func request(_ options: [String: Any]) -> URLRequest? { nil }
    func resume(_ task: URLSessionTask) { task.resume() }
}
final class CraftMacRuntime {
    var errors: [String] = []
    let network = FixtureNetwork()
    var events: [(String, [String: Any])] = []
    func event(_ handler: String?, payload: [String: Any]) { if let handler { events.append((handler, payload)) } }
    func send(_ type: String, _ payload: [String: Any], correlation: String? = nil) {}
}

@main struct MapChecks {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }
    }
    static func wait(_ seconds: TimeInterval = 10, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        return condition()
    }
    static func settle(_ seconds: TimeInterval = 0.3) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    static func node(_ id: String, _ type: String = "View", _ style: [String: Any] = [:], _ children: [Any] = [], props: [String: Any] = [:], events: [String: String] = [:]) -> [String: Any] {
        ["id": id, "type": type, "style": style, "props": props, "children": children, "events": events]
    }
    static func httpDate() -> String { let format = DateFormatter(); format.locale = Locale(identifier: "en_US_POSIX"); format.timeZone = TimeZone(identifier: "GMT"); format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"; return format.string(from: Date()) }
    static func near(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool { abs(a - b) <= tolerance }
    static func call(_ method: String, _ options: [String: Any], _ renderer: CraftMacRenderer) -> String? {
        var failure: String?
        CraftMacMapView.perform(method, options: options, renderer: renderer, answer: { _ in }, fail: { code, _ in failure = code })
        return failure
    }

    static func main() {
        _ = NSApplication.shared
        // Headless CI runners can report Reduce Motion enabled, which makes animate() jump immediately.
        CraftMacMapView.reducesMotionOverride = false
        let runtime = CraftMacRuntime()
        let renderer = CraftMacRenderer(runtime: runtime)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = renderer.root; renderer.window = window
        renderer.root.frame = CGRect(x: 0, y: 0, width: 600, height: 500)
        window.orderBack(nil)

        // Children as stx compiles them: flat [lat, lng, …] geometry, per-marker handlers.
        func screen(markerA: [Double] = [52.52, 13.405], lines: Bool = true, region: [String: Any]? = nil, fit: Bool = false, extra: [String: Any] = [:]) -> [String: Any] {
            var children: [Any] = [
                node("pin-a", "MapMarker", props: ["id": "a", "geometry": markerA, "title": "Berlin", "pinColor": "purple"], events: ["onPress": "a-press"]),
                node("pin-b", "MapMarker", props: ["id": "b", "geometry": [48.137, 11.575], "title": "Munich"]),
                node("area", "MapPolygon", props: ["id": "zone", "geometry": [50, 8, 51, 9, 50, 10], "fillColor": "#ff0000", "strokeColor": "#00ff00"]),
            ]
            if lines { children.append(node("route", "MapPolyline", props: ["id": "route", "geometry": [52.52, 13.405, 50.11, 8.68, 48.137, 11.575], "strokeColor": "#0000ff", "strokeWidth": 4])) }
            var props: [String: Any] = ["accessibilityLabel": "Germany"]
            if let region { props["initialRegion"] = region }
            if fit { props["fitToBounds"] = true }
            props.merge(extra) { $1 }
            return node("root", "View", ["flexGrow": 1], [
                node("map", "Map", ["flexGrow": 1], children, props: props, events: ["onPress": "map-press", "onMarkerPress": "map-marker-press", "onRegionChangeComplete": "region-done", "onRegionChange": "region-moving", "onError": "map-error"]),
            ])
        }

        // Fit to what is drawn: every pin and line inside the visible map.
        renderer.render(screen(fit: true))
        renderer.root.layoutSubtreeIfNeeded()
        guard let map = renderer.boxes["map"]?.control as? CraftMacMapView else { require(false, "Map did not draw an MKMapView: \(runtime.errors)"); return }
        require(map.bounds.width > 500 && map.bounds.height > 400, "The map did not fill its box: \(map.bounds)")
        require(map.markerIDs == ["a", "b"], "Markers were not drawn from children: \(map.markerIDs)")
        require(map.polylineIDs == ["route"] && map.polygonIDs == ["zone"], "Lines and polygons were not drawn: \(map.polylineIDs) \(map.polygonIDs)")
        require(renderer.boxes["pin-a"] == nil, "A marker child was given a box of its own")
        require(wait { map.visibleMapRect.contains(MKMapPoint(CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405))) && map.visibleMapRect.contains(MKMapPoint(CLLocationCoordinate2D(latitude: 48.137, longitude: 11.575))) && map.visibleMapRect.contains(MKMapPoint(CLLocationCoordinate2D(latitude: 50, longitude: 8))) }, "fitToBounds left something out of view: \(map.region)")
        require(runtime.events.isEmpty, "Drawing the map reported events: \(runtime.events.map { $0.0 })")

        // A click on the map reports where, as on iOS; a marker press goes to the marker's own handler, else the map's.
        let middle = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
        map.simulateClick(at: middle)
        let expected = map.convert(middle, toCoordinateFrom: map)
        let press = runtime.events.last
        require(press?.0 == "map-press" && near(press?.1["latitude"] as? Double ?? 0, expected.latitude, 1e-9) && near(press?.1["longitude"] as? Double ?? 0, expected.longitude, 1e-9), "A map click did not report its coordinate: \(String(describing: press))")
        require((press?.1["nativeEvent"] as? [String: Any])?["latitude"] != nil, "A map click had no nativeEvent")
        map.markerPressed("a")
        require(runtime.events.last?.0 == "a-press" && runtime.events.last?.1["id"] as? String == "a", "Marker a did not reach its own handler: \(String(describing: runtime.events.last))")
        map.markerPressed("b")
        require(runtime.events.last?.0 == "map-marker-press" && runtime.events.last?.1["id"] as? String == "b", "Marker b did not reach the map's onMarkerPress")
        // Activating a pin (VoiceOver, a UI test) presses it too.
        if let annotation = map.annotation("a"), let view = map.view(for: annotation) as? CraftMacMarkerAnnotationView {
            require(view.accessibilityLabel() == "Berlin", "A pin was not labelled with its title")
            _ = view.accessibilityPerformPress()
            require(runtime.events.last?.0 == "a-press", "Activating a pin did not press it")
        }

        // An update moves a pin in place and drops a line, keeping the rest.
        let berlin = map.annotation("a")
        renderer.render(screen(markerA: [53.55, 9.99], lines: false, fit: true))
        require(map.annotation("a") === berlin && near(berlin?.coordinate.latitude ?? 0, 53.55, 1e-9), "A moved marker was not updated in place")
        require(map.polylineIDs.isEmpty && map.polygonIDs == ["zone"], "A dropped line stayed: \(map.polylineIDs)")
        require(map.polylineColor("route") == nil, "A dropped line kept its colour")

        // A tile overlay is drawn only with its credit, and the credit shows.
        renderer.render(screen(fit: true, extra: ["tileOverlay": ["urlTemplate": "https://tiles.example.test/{z}/{x}/{y}.png"]]))
        require(map.tileOverlayTemplate == nil && map.attribution.isHidden, "A tile overlay without attribution was drawn")
        renderer.render(screen(fit: true, extra: ["tileOverlay": ["urlTemplate": "https://tiles.example.test/{z}/{x}/{y}.png", "attribution": "© Example"]]))
        renderer.root.layoutSubtreeIfNeeded()
        require(map.tileOverlayTemplate != nil && !map.attribution.isHidden && map.attribution.stringValue == "© Example", "A credited tile overlay was not drawn with its credit")
        renderer.render(screen(fit: true))
        require(map.tileOverlayTemplate == nil, "A removed tile overlay stayed")

        // A vector style is drawn in place of Apple's map (#682). Its files answer from the map's own cache here.
        runtime.events.removeAll()
        let host = "https://vector.example.test"
        func serve(_ path: String, _ body: Data) {
            let url = URL(string: host + path)!, headers = ["Cache-Control": "max-age=86400", "Date": httpDate(), "Content-Type": "application/json"]
            CraftMacCachedTileOverlay.session.configuration.urlCache?.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!, data: body), for: URLRequest(url: url))
        }
        serve("/style.json", Data("""
        {"version":8,"sources":{"base":{"type":"vector","url":"/tiles.json"}},"layers":[
          {"id":"bg","type":"background","paint":{"background-color":"red"}},{"id":"hills","type":"hillshade","source":"base"},
          {"id":"water","type":"fill","source":"base","source-layer":"water","paint":{"fill-color":"blue"}}]}
        """.utf8))
        serve("/tiles.json", Data(#"{"tiles":["\#(host)/{z}/{x}/{y}.pbf","\#(host)/{z}/{x}/{y}.pbf"],"maxzoom":3,"attribution":"&copy; <b>Example</b>"}"#.utf8))
        // One layer, "water": a square over the top left quarter of tile 3/4/2.
        let square: [UInt8] = [9, 0, 0, 26, 0x80, 0x20, 0, 0, 0x80, 0x20, 0xff, 0x1f, 0, 15], feature: [UInt8] = [24, 3, 34, UInt8(square.count)] + square
        let layer: [UInt8] = [10, 5] + Array("water".utf8) + [18, UInt8(feature.count)] + feature + [40, 0x80, 0x20]
        serve("/3/4/2.pbf", Data([26, UInt8(layer.count)] + layer))
        let vector: [String: Any] = ["styleUrl": host + "/style.json", "requestHeaders": ["X-Key": "1"]]
        renderer.render(screen(fit: true, extra: vector))
        require(wait { map.vectorOverlay != nil }, "A vector style was not loaded: \(runtime.events)")
        let drawn = map.vectorOverlay!
        renderer.render(screen(fit: true, extra: vector))
        settle()
        require(map.vectorOverlay === drawn && map.overlays.first === drawn, "An unchanged style was loaded again, or covers the screen's own lines")
        require(!map.attribution.isHidden && map.attribution.stringValue == "© Example", "The style's credit does not show: \(map.attribution.stringValue)")
        // The map asks for tiles this host does not have as well; those failures are their own problem.
        let notDrawn = runtime.events.filter { $0.0 == "map-error" && $0.1["code"] as? String != "TILE_LOAD_FAILED" }
        require(notDrawn.count == 1 && notDrawn[0].1["code"] as? String == "UNSUPPORTED_STYLE" && (notDrawn[0].1["message"] as? String ?? "").contains("hills"), "A layer that is not drawn was not named once: \(notDrawn.map { $0.1 })")
        require(drawn.headers(URL(string: host + "/3/4/2.pbf")!) == ["X-Key": "1"] && drawn.headers(URL(string: "https://fonts.example.test/x")!).isEmpty, "The headers go to the wrong hosts")
        require(drawn.tileSize.width == (map.window!.backingScaleFactor < 2 ? 512 : 1024), "MapKit asks for tiles of another zoom than the style's: \(drawn.tileSize)")
        // Zoom 4 is past the tileset's last: its tile is a quarter of 3/4/2, the one the square fills.
        for (path, expected) in [(MKTileOverlayPath(x: 4, y: 2, z: 3, contentScaleFactor: 2), "half"), (MKTileOverlayPath(x: 8, y: 4, z: 4, contentScaleFactor: 1), "water"), (MKTileOverlayPath(x: 9, y: 5, z: 4, contentScaleFactor: 1), "land")] {
            var tile: NSBitmapImageRep?, offMain = false
            drawn.loadTile(at: path) { data, _ in let main = Thread.isMainThread, image = data.flatMap(NSBitmapImageRep.init(data:)); DispatchQueue.main.async { offMain = !main; tile = image } }
            require(wait { tile != nil }, "The tile \(path) was not drawn")
            let side = tile!.pixelsWide
            func blue(_ x: Int, _ y: Int) -> Bool { (tile!.colorAt(x: x, y: y)?.blueComponent ?? 0) > 0.9 && (tile!.colorAt(x: x, y: y)?.redComponent ?? 1) < 0.1 }
            // Fewer pixels than the tile size leave a part of the tile blank.
            require(side == max(Int(drawn.tileSize.width), Int(724 * path.contentScaleFactor)) && offMain, "The tile is \(side) pixels wide, or was drawn on the main thread")
            require(blue(side / 4, side / 4) == (expected != "land") && blue(side * 3 / 4, side * 3 / 4) == (expected == "water"), "The tile \(path) does not show \(expected)")
        }
        // On a screen with one pixel a point MapKit counts the tile size in those, so it is half as many; back on the first, as before.
        let home = map.window!, holder = map.superview!, frame = map.frame, before = drawn.tileSize.width
        let plain = OnePixelWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        plain.isReleasedWhenClosed = false
        plain.contentView!.addSubview(map)
        require(drawn.tileSize.width == 512 && map.overlays(in: .aboveLabels).first === drawn, "On a screen with one pixel a point the tiles are \(drawn.tileSize.width) wide")
        holder.addSubview(map); map.frame = frame
        require(map.window === home && drawn.tileSize.width == before && map.overlays.first === drawn, "Back on its screen the map kept the other's tiles")
        // Tiles without layers draw the plain style, and its credit goes when it does.
        renderer.render(screen(fit: true, extra: ["vectorTiles": ["tiles": [host + "/{z}/{x}/{y}.pbf"], "attribution": "© Tiles"]]))
        require(wait { map.vectorOverlay != nil && map.vectorOverlay !== drawn } && map.attribution.stringValue == "© Tiles" && map.vectorOverlay!.style.layers.contains { $0.id == "road" }, "vectorTiles did not draw the plain style")
        renderer.render(screen(fit: true))
        require(map.vectorOverlay == nil && map.attribution.isHidden, "A removed style stayed")
        // Over a basemap's topography, which lies above the labels, and still under the screen's own lines.
        renderer.render(screen(fit: true, extra: vector.merging(["basemap": "outdoors"]) { $1 }))
        require(wait { map.vectorOverlay != nil }, "A vector style over a basemap was not loaded")
        let above = map.overlays(in: .aboveLabels)
        require(above.count > 2 && above[0] is CraftMacCachedTileOverlay && above[1] === map.vectorOverlay, "The basemap's topography covers the vector style: \(above)")
        require(map.attribution.stringValue == "© Example", "The basemap's credit shows for a style: \(map.attribution.stringValue)")
        // A style that does not load gives the map back, with the credit of what shows then.
        serve("/gone.json", Data("[]".utf8))
        renderer.render(screen(fit: true, extra: ["basemap": "outdoors", "styleUrl": host + "/gone.json"]))
        require(wait { map.vectorOverlay == nil } && !map.attribution.isHidden && map.attribution.stringValue != "© Example", "A style that failed left its credit: \(map.attribution.stringValue)")
        renderer.render(screen(fit: true, extra: vector))
        require(wait { map.vectorOverlay != nil } && map.overlays(in: .aboveLabels).first === map.vectorOverlay && map.overlays(in: .aboveRoads).isEmpty, "Apple's labels lie over the style")
        // Zoom 4 is cut from zoom 3: four tiles asked for at once are one request, and each is drawn.
        let shared = map.vectorOverlay!, answers = NSLock()
        var asked = 0, answer: ((Data?, Error?) -> Void)?, drawnTiles = 0
        shared.load = { url, _, _, result in answers.lock(); if url.path == "/3/6/6.pbf" { asked += 1; answer = result }; answers.unlock() }
        for (x, y) in [(12, 12), (13, 12), (12, 13), (13, 13)] {
            shared.loadTile(at: MKTileOverlayPath(x: x, y: y, z: 4, contentScaleFactor: 1)) { data, _ in answers.lock(); if data != nil { drawnTiles += 1 }; answers.unlock() }
        }
        require(asked == 1, "Four tiles cut from one asked for it \(asked) times")
        answer?(Data([26, UInt8(layer.count)] + layer), nil)
        require(wait { answers.lock(); defer { answers.unlock() }; return drawnTiles == 4 }, "Only \(drawnTiles) of four tiles cut from one were drawn")
        renderer.render(screen(fit: true))
        // Refused before anything is asked for, once for each problem.
        for (extra, code, url) in [
            (["styleUrl": "http://vector.example.test/style.json"], "INVALID_SOURCE", "http://vector.example.test/style.json"),
            (["vectorTiles": ["tiles": [host + "/{z}/{x}.pbf"]]], "INVALID_SOURCE", host + "/{z}/{x}.pbf"),
            (["vectorTiles": [String: Any]()], "INVALID_SOURCE", nil),
        ] as [([String: Any], String, String?)] {
            runtime.events.removeAll()
            renderer.render(screen(fit: true, extra: extra)); renderer.render(screen(fit: true, extra: extra))
            let problems = runtime.events.filter { $0.0 == "map-error" && $0.1["code"] as? String != "TILE_LOAD_FAILED" }
            require(problems.count == 1 && problems[0].1["code"] as? String == code && problems[0].1["url"] as? String == url && map.vectorOverlay == nil, "\(extra) was not refused once: \(problems.map { $0.1 })")
        }
        serve("/broken.json", Data("[]".utf8)); runtime.events.removeAll()
        renderer.render(screen(fit: true, extra: ["styleUrl": host + "/broken.json"]))
        require(wait { runtime.events.contains { $0.1["code"] as? String == "STYLE_LOAD_FAILED" } } && map.vectorOverlay == nil, "A broken style was not reported")

        let credited: [String: Any] = ["urlTemplate": "https://tiles.example.test/{z}/{x}/{y}.png", "attribution": "© Example"]
        renderer.render(screen(fit: true, extra: ["tileOverlay": credited, "requestHeaders": ["Authorization": "Bearer abc", "X-Key": "1"]]))
        require(map.tileOverlayHeaders == ["Authorization": "Bearer abc", "X-Key": "1"], "requestHeaders did not reach the tile overlay: \(map.tileOverlayHeaders)")
        runtime.events.removeAll()
        renderer.render(screen(fit: true, extra: ["tileOverlay": credited, "requestHeaders": ["Cookie": "session=1", "Bad Name": "x", "X-Line": "a\r\nb", "X-Key": "2"]]))
        require(map.tileOverlayHeaders == ["X-Key": "2"], "Refused headers reached the tile overlay: \(map.tileOverlayHeaders)")
        require(runtime.events.last?.0 == "map-error" && runtime.events.last?.1["code"] as? String == "INVALID_HEADERS"
            && (runtime.events.last?.1["message"] as? String ?? "").contains("Bad Name, Cookie, X-Line"), "Refused headers were not reported: \(String(describing: runtime.events.last))")
        renderer.render(screen(fit: true))

        // flyTo jumps when asked for no time, and reports once, as the screen's move.
        runtime.events.removeAll()
        require(call("flyTo", ["nodeId": "map", "center": ["latitude": 40.7128, "longitude": -74.006], "zoom": 10, "duration": 0], renderer) == nil, "flyTo failed")
        require(near(map.centerCoordinate.latitude, 40.7128, 0.01) && near(map.centerCoordinate.longitude, -74.006, 0.01), "flyTo did not move the map: \(map.centerCoordinate)")
        require(map.region.span.longitudeDelta < 2, "flyTo zoom 10 did not zoom in: \(map.region.span)")
        settle()
        let completes = runtime.events.filter { $0.0 == "region-done" }
        require(completes.count == 1 && completes[0].1["source"] as? String == "api", "flyTo did not report its end once as source api: \(completes.map { $0.1 })")

        // An animated flyTo passes through real intermediate frames, ends where it was sent, and reports once at the end (#652).
        runtime.events.removeAll()
        _ = call("flyTo", ["nodeId": "map", "center": [2.3522, 48.8566], "zoom": 11, "duration": 400], renderer)
        require(map.isMoving, "An animated flyTo was not under way")
        let showedIntermediateFrame = wait(3) {
            let latitude = map.centerCoordinate.latitude
            return map.isMoving && latitude > 40.7128 + 0.01 && latitude < 48.8566 - 0.01
        }
        require(showedIntermediateFrame, "An animated flyTo did not pass between its ends: \(map.centerCoordinate)")
        require(runtime.events.filter { $0.0 == "region-done" }.isEmpty, "flyTo reported its end before it ended")
        require(wait(3) { !map.isMoving }, "An animated flyTo never ended")
        require(near(map.centerCoordinate.latitude, 48.8566, 0.01) && near(map.centerCoordinate.longitude, 2.3522, 0.01), "An animated flyTo ended elsewhere: \(map.centerCoordinate)")
        settle()
        require(runtime.events.filter { $0.0 == "region-done" }.count == 1, "An animated flyTo did not report its end once: \(runtime.events.map { $0.0 })")
        require(runtime.events.contains { $0.0 == "region-moving" && $0.1["source"] as? String == "api" }, "onRegionChange did not report the screen's move")

        // A second move during the first replaces it: one report, at the second's end.
        runtime.events.removeAll()
        _ = call("flyTo", ["nodeId": "map", "center": [13.405, 52.52], "zoom": 9, "duration": 500], renderer)
        settle(0.1)
        _ = call("fitBounds", ["nodeId": "map", "bounds": [[11.5, 48.1], [13.5, 52.6]], "padding": 20, "duration": 200], renderer)
        require(wait(3) { !map.isMoving }, "fitBounds never ended")
        settle(0.7)
        require(runtime.events.filter { $0.0 == "region-done" }.count == 1, "Two moves reported more than once: \(runtime.events.filter { $0.0 == "region-done" }.count)")
        for point in [CLLocationCoordinate2D(latitude: 48.1, longitude: 11.5), CLLocationCoordinate2D(latitude: 52.6, longitude: 13.5)] {
            require(map.visibleMapRect.contains(MKMapPoint(point)), "fitBounds left \(point) out of view")
        }

        // animateCamera turns and tilts (MapKit keeps a heading only below about 800 km up, so it comes down first).
        require(call("animateCamera", ["nodeId": "map", "camera": ["distance": 200_000, "heading": 90, "pitch": 30], "duration": 0], renderer) == nil, "animateCamera failed")
        require(near(map.camera.heading, 90, 0.5) && near(Double(map.camera.pitch), 30, 0.5) && near(map.camera.centerCoordinateDistance, 200_000, 2_000), "animateCamera did not move the camera: \(map.camera)")
        require(!map.isRotateEnabled, "Turning the map in code let a person rotate it")

        // Bad arguments are refused with a code, and a node that is no map is not found.
        require(call("flyTo", ["nodeId": "map", "center": ["latitude": 123, "longitude": 0]], renderer) == "INVALID_ARGUMENT", "flyTo accepted a center outside the world")
        require(call("fitBounds", ["nodeId": "map", "bounds": ["north": 1]], renderer) == "INVALID_ARGUMENT", "fitBounds accepted half a box")
        require(call("flyTo", ["nodeId": "root", "center": [0, 0]], renderer) == "VIEW_NOT_FOUND", "flyTo moved a View")
        require(call("spin", ["nodeId": "map"], renderer) == "CAPABILITY_DISABLED", "An unknown map operation was accepted")

        // `region` with `animated` moves smoothly; without it, it jumps and reports nothing, as before.
        runtime.events.removeAll()
        let rome: [String: Any] = ["center": ["latitude": 41.9, "longitude": 12.5], "span": ["latitudeDelta": 0.5, "longitudeDelta": 0.5]]
        renderer.render(screen(extra: ["region": rome]))
        require(near(map.centerCoordinate.latitude, 41.9, 0.01) && !map.isMoving, "A region without animated did not jump")
        settle()
        require(runtime.events.filter { $0.0 == "region-done" }.isEmpty, "A controlled region change reported itself as a move")
        let oslo: [String: Any] = ["center": ["latitude": 59.91, "longitude": 10.75], "span": ["latitudeDelta": 0.5, "longitudeDelta": 0.5]]
        renderer.render(screen(extra: ["region": oslo, "animated": true]))
        require(map.isMoving, "An animated region did not animate")
        require(wait(3) { !map.isMoving } && near(map.centerCoordinate.latitude, 59.91, 0.05), "An animated region did not arrive: \(map.centerCoordinate)")

        // Taking the map away stops its moves and lets go of its handlers and overlay style caches.
        require(map.overlayStyleCount > 0, "Expected populated overlay styles before map removal")
        _ = call("flyTo", ["nodeId": "map", "center": [0, 0], "zoom": 3, "duration": 2000], renderer)
        renderer.render(node("root", "View", ["flexGrow": 1], []))
        require(renderer.boxes["map"] == nil && !map.isMoving && map.markerHandlers.isEmpty, "A removed map kept moving or kept its handlers")
        require(map.overlayStyleCount == 0, "A removed map leaked overlay style caches: \(map.overlayStyleCount)")

        // Shared tile & marker photo delegate blocks non-HTTPS/credentialed redirects, caps hops, strips cross-origin credentials, and aborts oversized responses.
        let photoDelegate = CraftMacTileOverlayDelegate()
        let probeSession = URLSession(configuration: .ephemeral, delegate: photoDelegate, delegateQueue: nil)
        defer { probeSession.invalidateAndCancel() }
        let crossOriginTask = probeSession.dataTask(with: URL(string: "https://a.example.test/photo.png")!)
        var crossReq = URLRequest(url: URL(string: "https://b.example.test/photo.png")!)
        crossReq.setValue("Bearer secret", forHTTPHeaderField: "Authorization")
        crossReq.setValue("sid=1", forHTTPHeaderField: "Cookie")
        crossReq.setValue("Basic proxy", forHTTPHeaderField: "Proxy-Authorization")
        let srcResp = HTTPURLResponse(url: URL(string: "https://a.example.test/photo.png")!, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: nil)!
        var forwarded: URLRequest?
        photoDelegate.urlSession(probeSession, task: crossOriginTask, willPerformHTTPRedirection: srcResp, newRequest: crossReq) { forwarded = $0 }
        require(forwarded != nil, "Valid HTTPS redirect was unexpectedly blocked")
        require(forwarded?.value(forHTTPHeaderField: "Authorization") == nil && forwarded?.value(forHTTPHeaderField: "Cookie") == nil && forwarded?.value(forHTTPHeaderField: "Proxy-Authorization") == nil, "Cross-origin redirect kept credentials")
        var httpBlocked: URLRequest? = crossReq
        photoDelegate.urlSession(probeSession, task: crossOriginTask, willPerformHTTPRedirection: srcResp, newRequest: URLRequest(url: URL(string: "http://b.example.test/photo.png")!)) { httpBlocked = $0 }
        require(httpBlocked == nil, "HTTP downgrade redirect was not blocked")
        var oversizedDisposition: URLSession.ResponseDisposition = .allow
        let bigTask = probeSession.dataTask(with: URL(string: "https://a.example.test/big.png")!)
        photoDelegate.register(task: bigTask, maxBytes: 1024) { _, _, _, _, _ in }
        let bigResp = HTTPURLResponse(url: URL(string: "https://a.example.test/big.png")!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Length": "4096"])!
        photoDelegate.urlSession(probeSession, dataTask: bigTask, didReceive: bigResp) { oversizedDisposition = $0 }
        require(oversizedDisposition == .cancel, "Oversized marker/tile response was not cancelled before buffering")

        require(runtime.errors.isEmpty, "The renderer reported an unsupported control: \(runtime.errors)")
        print("PASS native maps: markers, lines, polygons, presses, tiles, sources, headers, flyTo, fitBounds, animateCamera")
    }
}
