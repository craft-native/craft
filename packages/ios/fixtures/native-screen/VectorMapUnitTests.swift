import CoreGraphics
import Foundation
import MapKit
import UIKit
import XCTest
@testable import NativeRender

/// Minimal protobuf writer for Mapbox Vector Tile payloads used by iOS XCTests (craft#682).
private struct VectorTileWriter {
    var bytes: [UInt8] = []
    mutating func varint(_ value: UInt64) {
        var rest = value
        repeat {
            let byte = UInt8(rest & 0x7f)
            rest >>= 7
            bytes.append(rest > 0 ? byte | 0x80 : byte)
        } while rest > 0
    }
    mutating func number(_ field: Int, _ value: UInt64) {
        varint(UInt64(field << 3))
        varint(value)
    }
    mutating func message(_ field: Int, _ content: [UInt8]) {
        varint(UInt64(field << 3 | 2))
        varint(UInt64(content.count))
        bytes += content
    }
    static func zigzag(_ value: Int) -> UInt64 {
        UInt64(UInt32(bitPattern: Int32(value << 1) ^ Int32(value >> 31)))
    }
    static func feature(kind: Int, tags: [UInt64] = [], parts: [[(Int, Int)]]) -> [UInt8] {
        var geometry = VectorTileWriter(), x = 0, y = 0
        for part in parts {
            for (index, point) in part.enumerated() {
                if index == 0 {
                    geometry.varint(1 << 3 | 1)
                } else if index == 1 {
                    geometry.varint(UInt64(part.count - 1) << 3 | 2)
                }
                geometry.varint(zigzag(point.0 - x))
                geometry.varint(zigzag(point.1 - y))
                (x, y) = point
            }
            if kind == 3 { geometry.varint(1 << 3 | 7) }
        }
        var tagBytes = VectorTileWriter(), feature = VectorTileWriter()
        tags.forEach { tagBytes.varint($0) }
        if !tags.isEmpty { feature.message(2, tagBytes.bytes) }
        feature.number(3, UInt64(kind))
        feature.message(4, geometry.bytes)
        return feature.bytes
    }
    static func layer(_ name: String, features: [[UInt8]], keys: [String] = [], values: [[UInt8]] = []) -> [UInt8] {
        var layer = VectorTileWriter()
        layer.number(15, 2)
        layer.message(1, Array(name.utf8))
        features.forEach { layer.message(2, $0) }
        keys.forEach { layer.message(3, Array($0.utf8)) }
        values.forEach { layer.message(4, $0) }
        layer.number(5, 4096)
        return layer.bytes
    }
    static func tile(_ layers: [[UInt8]]) -> Data {
        var tile = VectorTileWriter()
        layers.forEach { tile.message(3, $0) }
        return Data(tile.bytes)
    }
    static func text(_ value: String) -> [UInt8] {
        var writer = VectorTileWriter()
        writer.message(1, Array(value.utf8))
        return writer.bytes
    }
    static func integer(_ value: UInt64) -> [UInt8] {
        var writer = VectorTileWriter()
        writer.number(5, value)
        return writer.bytes
    }
}

/// iOS simulator tests for the shared vector tile decoder, style JSON renderer,
/// off-main-thread `CraftVectorTileOverlay`, and mounted `Map` integration (craft#682).
@MainActor
final class VectorMapUnitTests: XCTestCase {
    private static let square = [(0, 0), (2048, 0), (2048, 2048), (0, 2048)]

    private func sampleTile() -> Data {
        VectorTileWriter.tile([
            VectorTileWriter.layer(
                "water",
                features: [VectorTileWriter.feature(
                    kind: 3,
                    tags: [0, 0],
                    parts: [Self.square, [(512, 512), (512, 1536), (1536, 1536), (1536, 512)]])],
                keys: ["class"],
                values: [VectorTileWriter.text("lake")]),
            VectorTileWriter.layer(
                "road",
                features: [VectorTileWriter.feature(
                    kind: 2,
                    tags: [0, 0, 1, 1],
                    parts: [[(0, 3072), (4096, 3072)]])],
                keys: ["name", "lanes"],
                values: [VectorTileWriter.text("Main Street"), VectorTileWriter.integer(4)]),
            VectorTileWriter.layer(
                "place",
                features: [
                    VectorTileWriter.feature(kind: 1, tags: [0, 0], parts: [[(4090, 1024)]]),
                    VectorTileWriter.feature(kind: 1, tags: [0, 1], parts: [[(4300, 1024)]]),
                ],
                keys: ["name"],
                values: [VectorTileWriter.text("Edgeville"), VectorTileWriter.text("Next Door")]),
        ])
    }

    private func json(_ text: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)
    }

    private func evalExpression(_ text: String, zoom: Double = 10, _ properties: [String: CraftStyleValue] = [:]) throws -> CraftStyleValue {
        try CraftStyleExpression(try json(text)).read(
            CraftStyleContext(zoom: zoom, feature: CraftVectorFeature(kind: .line, id: .number(7), properties: properties, parts: [])))
    }

    private func evalFilter(_ text: String, _ properties: [String: CraftStyleValue] = [:]) throws -> Bool {
        try CraftStyleExpression(filter: try json(text)).read(
            CraftStyleContext(zoom: 10, feature: CraftVectorFeature(kind: .line, id: .null, properties: properties, parts: []))).truth
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> [Int] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: &bytes,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return bytes.map(Int.init)
    }

    private func close(_ a: [Int], _ b: [Int]) -> Bool {
        zip(a, b).allSatisfy { abs($0 - $1) <= 2 }
    }

    private func renderTile(_ layers: String, z: Int = 14, x: Int = 0, y: Int = 0, maxzoom: Int = 14) throws -> CGImage {
        let styleJSON = try XCTUnwrap(try json(#"{"version":8,"sources":{"s":{"type":"vector","maxzoom":\#(maxzoom),"tiles":["https://t.example/{z}/{x}/{y}"]}},"layers":[{"id":"bg","type":"background","paint":{"background-color":"white"}},\#(layers)]}"#) as? [String: Any])
        let style = try CraftVectorStyle(json: styleJSON)
        XCTAssertTrue(style.unsupported.isEmpty, "Unexpected unsupported layers: \(style.unsupported)")
        let tile = try CraftVectorTile(data: sampleTile(), layers: style.wanted["s"] ?? [])
        let address = try XCTUnwrap(CraftVectorTileAddress(z: z, x: x, y: y, source: try XCTUnwrap(style.sources["s"])))
        let image = try XCTUnwrap(CraftVectorRenderer(style: style, size: 512).image(z: z, tiles: ["s": (tile, address)], scale: 1))
        XCTAssertEqual(image.width, 512)
        XCTAssertEqual(image.height, 512)
        return image
    }

    private func hostWindow() throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        return window
    }

    private func find<T: UIView>(_ type: T.Type, key: String, below view: UIView) -> T? {
        if let match = view as? T, match.accessibilityIdentifier == key { return match }
        for child in view.subviews {
            if let match = find(type, key: key, below: child) { return match }
        }
        return nil
    }

    private func attributionLabel(in map: MKMapView) -> UILabel? {
        map.subviews.compactMap { $0 as? UILabel }.last
    }

    private func httpDate() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "GMT")
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return format.string(from: Date())
    }

    private func serve(_ host: String, _ path: String, _ body: Data, contentType: String = "application/json") throws {
        let url = try XCTUnwrap(URL(string: host + path))
        let headers = ["Cache-Control": "max-age=86400", "Date": httpDate(), "Content-Type": contentType]
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers))
        CraftCachedTileOverlay.session.configuration.urlCache?.storeCachedResponse(
            CachedURLResponse(response: response, data: body),
            for: URLRequest(url: url))
    }

    private func wait(_ seconds: TimeInterval = 5, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        return condition()
    }

    private func installEventRecorder(_ controller: CraftNativeScreenController) {
        controller.evaluateScript("""
        globalThis.__vectorEvents = [];
        globalThis.__stxNativeCallback = function(json) {
            const msg = JSON.parse(json);
            if (msg.type === 'EVENT') {
                globalThis.__vectorEvents.push({
                    handler: msg.payload.handlerName,
                    event: msg.payload.nativeEvent || {}
                });
            }
        };
        """)
    }

    private func recordedEvents(_ controller: CraftNativeScreenController) -> [[String: Any]] {
        guard let raw = controller.evaluateScript("JSON.stringify(globalThis.__vectorEvents || [])")?.toString(),
              let data = raw.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return parsed
    }

    private func clearRecordedEvents(_ controller: CraftNativeScreenController) {
        controller.evaluateScript("globalThis.__vectorEvents = [];")
    }

    func testVectorTileDecodingHandlesValidEmptyAndMalformedTiles() throws {
        let data = sampleTile()
        let all: Set<String> = ["water", "road", "place"]
        let tile = try CraftVectorTile(data: data, layers: all)

        let water = try XCTUnwrap(tile.layers["water"]?.first)
        XCTAssertEqual(water.kind, .polygon)
        XCTAssertEqual(water.parts.count, 2)
        XCTAssertEqual(water.properties["class"], .string("lake"))
        XCTAssertEqual(water.parts[0].first, .zero)
        XCTAssertEqual(water.parts[0].last, .zero)
        XCTAssertEqual(water.parts[0][2], CGPoint(x: 0.5, y: 0.5))

        let road = try XCTUnwrap(tile.layers["road"]?.first)
        XCTAssertEqual(road.kind, .line)
        XCTAssertEqual(road.properties["name"], .string("Main Street"))
        XCTAssertEqual(road.properties["lanes"], .number(4))

        XCTAssertEqual(try CraftVectorTile(data: data, layers: ["road"]).layers.keys.sorted(), ["road"])
        XCTAssertTrue(try CraftVectorTile(data: Data(), layers: all).layers.isEmpty)

        // Truncated prefixes and single-byte flips must never trap or crash.
        for count in 0..<data.count {
            _ = try? CraftVectorTile(data: data.prefix(count), layers: all)
        }
        for index in data.indices {
            for flip: UInt8 in [0x01, 0x80, 0xff] {
                var broken = data
                broken[index] ^= flip
                _ = try? CraftVectorTile(data: broken, layers: all)
            }
        }

        func refusal(_ bytes: [UInt8]) -> String? {
            do {
                _ = try CraftVectorTile(data: Data(bytes), layers: all)
                return nil
            } catch {
                return (error as? CraftVectorError)?.message
            }
        }

        XCTAssertEqual(refusal([0x1f, 0x8b, 8, 0])?.contains("gzipped"), true)

        var huge = VectorTileWriter()
        huge.varint((UInt64(1) << 31) | 2)
        huge.varint(2)
        var hugeFeature = VectorTileWriter()
        hugeFeature.number(3, 2)
        hugeFeature.message(4, huge.bytes)
        let hugeTile = [UInt8](VectorTileWriter.tile([VectorTileWriter.layer("road", features: [hugeFeature.bytes])]))
        XCTAssertEqual(refusal(hugeTile)?.contains("cut short"), true)

        let badKeyTile = [UInt8](VectorTileWriter.tile([VectorTileWriter.layer(
            "road",
            features: [VectorTileWriter.feature(kind: 2, tags: [5, 0], parts: [[(0, 0), (1, 1)]])])]))
        XCTAssertNotNil(refusal(badKeyTile))
    }

    func testStyleExpressionsColorsFiltersAndTileJSON() throws {
        let road: [String: CraftStyleValue] = ["class": .string("primary"), "level": .number(2), "name": .string("Main")]
        XCTAssertEqual(try evalExpression(#"["interpolate",["linear"],["zoom"],8,0,12,10]"#), .number(5))
        XCTAssertEqual(try evalExpression(#"["interpolate",["exponential",2],["zoom"],8,0,12,15]"#), .number(3))
        XCTAssertEqual(try evalExpression(#"["interpolate",["linear"],["zoom"],12,["match",["get","class"],"primary",3,1],14,9]"#, road), .number(3))
        XCTAssertEqual(try evalExpression(#"["interpolate",["linear"],["zoom"],8,"rgba(255,0,0,0)",12,"red"]"#).color, CraftStyleColor(red: 1, green: 0, blue: 0, alpha: 0.5))
        XCTAssertEqual(try evalExpression(#"["step",["zoom"],"a",10,"b",11,"c"]"#), .string("b"))
        XCTAssertEqual(try evalExpression(#"["match",["get","class"],["motorway","primary"],"wide","narrow"]"#, road), .string("wide"))
        XCTAssertEqual(try evalExpression(#"["case",["==",["get","level"],1],"one",["has","name"],"named","none"]"#, road), .string("named"))
        XCTAssertEqual(try evalExpression(#"["concat",["get","name"]," ",["get","level"],["get","missing"]]"#, road), .string("Main 2"))
        XCTAssertEqual(try evalExpression(#"["coalesce",["get","missing"],["get","level"],9]"#, road), .number(2))
        XCTAssertEqual(try evalExpression(#"["/",1,0]"#), .null)
        XCTAssertEqual(try evalExpression(#"{"base":2,"stops":[[8,0],[12,15]]}"#), .number(3))
        XCTAssertEqual(try evalExpression(#"{"property":"class","type":"categorical","stops":[["primary","x"]],"default":"y"}"#, road), .string("x"))

        XCTAssertTrue(try evalFilter(#"["all",["==","class","primary"],["in","level",1,2],["!has","ref"],["==","$type","LineString"]]"#, road))
        XCTAssertFalse(try evalFilter(#"["none",["==","class","primary"]]"#, road))
        XCTAssertTrue(try evalFilter(#"["all",["in",["get","class"],["literal",["primary"]]],[">=",["zoom"],10]]"#, road))

        for bad in [#"["distance",{}]"#, #"["match",["get","a"],"b",1]"#, #"["interpolate",["cubic-bezier",0,0,1,1],["zoom"],0,0,1,1]"#, #"["step",["zoom"],0,5,1,5,2]"#, #"["get"]"#] {
            XCTAssertThrowsError(try evalExpression(bad), "\(bad) must be rejected")
        }

        let colors: [(String, [Double])] = [
            ("#fff", [1, 1, 1, 1]),
            ("#ff000080", [1, 0, 0, 128.0 / 255]),
            ("rgb(255, 0, 0)", [1, 0, 0, 1]),
            ("rgba(0,0,255,.5)", [0, 0, 1, 0.5]),
            ("hsl(120, 100%, 50%)", [0, 1, 0, 1]),
            ("hsla(0,0%,100%,0.25)", [1, 1, 1, 0.25]),
            ("transparent", [0, 0, 0, 0]),
        ]
        for (css, expected) in colors {
            let color = try XCTUnwrap(CraftStyleColor(css: css), "\(css) must parse")
            XCTAssertTrue(zip([color.red, color.green, color.blue, color.alpha], expected).allSatisfy { abs($0 - $1) < 1e-6 }, "\(css) parsed as \(color)")
        }
        for bad in ["#12", "#ggg", "rgb(1,2)", "rgb(a,b,c)", "nocolour", ""] {
            XCTAssertNil(CraftStyleColor(css: bad), "\(bad) must not parse as a color")
        }

        let styleObject = try XCTUnwrap(try json(#"""
        {"version":8,"sources":{"base":{"type":"vector","url":"https://t.example/tiles.json"},"photo":{"type":"raster","tiles":[]}},"layers":[
          {"id":"bg","type":"background","paint":{"background-color":"white"}},
          {"id":"sat","type":"raster","source":"photo"},
          {"id":"hills","type":"hillshade","source":"base"},
          {"id":"odd","type":"fill","source":"base","source-layer":"water","paint":{"fill-color":["distance",{}]}},
          {"id":"wood","type":"fill","source":"base","source-layer":"water","paint":{"fill-pattern":"trees"}},
          {"id":"off","type":"heatmap","source":"base","layout":{"visibility":"none"}},
          {"id":"label","type":"symbol","source":"base","source-layer":"place","layout":{"icon-image":"dot","text-field":"{name} ({ref})","text-font":["Noto Sans Bold","Arial"]}}]}
        """#) as? [String: Any])
        let style = try CraftVectorStyle(json: styleObject)
        XCTAssertEqual(style.layers.map(\.id), ["bg", "label"])
        XCTAssertEqual(style.unsupported.count, 5)
        XCTAssertTrue(style.unsupported[2].contains("distance"))
        XCTAssertTrue(style.unsupported[3].contains("fill-pattern"))
        XCTAssertTrue(style.unsupported[4].contains("icons"))

        let place = CraftVectorFeature(kind: .point, id: .null, properties: ["name": .string("Bonn")], parts: [])
        XCTAssertEqual(style.layers[1].values["text-field"]?.read(CraftStyleContext(zoom: 5, feature: place)), .string("Bonn ()"))

        style.updateSource("base", tileJSON: ["tiles": ["https://t.example/{z}/{x}/{y}.pbf"], "maxzoom": 14, "attribution": "<a href=\"x\">&copy; Example</a>"])
        XCTAssertEqual(style.attribution, "© Example")
        XCTAssertEqual(style.sources["base"]?.maxzoom, 14)
        XCTAssertThrowsError(try CraftVectorStyle(json: [:]))

        let source = try XCTUnwrap(style.sources["base"])
        let over = try XCTUnwrap(CraftVectorTileAddress(z: 16, x: 18743, y: 25070, source: source))
        XCTAssertEqual(over.z, 14)
        XCTAssertEqual(over.x, 4685)
        XCTAssertEqual(over.y, 6267)
        XCTAssertEqual(over.scale, 4)
        XCTAssertEqual(over.offsetX, 3)
        XCTAssertEqual(over.offsetY, 2)
    }

    func testVectorRendererDrawsFillsLinesOverzoomAndHaloedLabels() throws {
        let water = #"{"id":"w","type":"fill","source":"s","source-layer":"water","filter":["==",["get","class"],"lake"],"paint":{"fill-color":"blue"}}"#
        var image = try renderTile(water)
        XCTAssertTrue(close(try pixel(image, 20, 20), [0, 0, 255, 255]))
        XCTAssertTrue(close(try pixel(image, 128, 128), [255, 255, 255, 255]))
        XCTAssertTrue(close(try pixel(image, 400, 400), [255, 255, 255, 255]))

        image = try renderTile(#"{"id":"r","type":"line","source":"s","source-layer":"road","paint":{"line-color":"red","line-width":10,"line-opacity":0.5}}"#)
        XCTAssertTrue(close(try pixel(image, 256, 384), [255, 128, 128, 255]))
        XCTAssertTrue(close(try pixel(image, 256, 374), [255, 255, 255, 255]))

        image = try renderTile(#"{"id":"r","type":"line","source":"s","source-layer":"road","minzoom":15,"paint":{"line-color":"red","line-width":10}}"#)
        XCTAssertTrue(close(try pixel(image, 256, 384), [255, 255, 255, 255]))

        // Overzoom one level past maxzoom: the top-left quarter fills the child tile.
        image = try renderTile(water, z: 15)
        XCTAssertTrue(close(try pixel(image, 500, 500), [0, 0, 255, 255]))
        XCTAssertTrue(close(try pixel(image, 256, 256), [255, 255, 255, 255]))

        image = try renderTile(water, z: 15, x: 1, y: 1)
        XCTAssertTrue(close(try pixel(image, 256, 256), [255, 255, 255, 255]))
        XCTAssertGreaterThan(CraftVectorRenderer.png(image)?.count ?? 0, 100)

        func placed(_ layout: String, _ parts: [[CGPoint]], name: String) throws -> [CraftPlacedLabel] {
            let styleJSON = try XCTUnwrap(try json(#"{"version":8,"sources":{"s":{"type":"vector"}},"layers":[{"id":"l","type":"symbol","source":"s","source-layer":"x","layout":{\#(layout),"text-field":["get","name"]}}]}"#) as? [String: Any])
            let style = try CraftVectorStyle(json: styleJSON)
            var placer = CraftLabelPlacer(bounds: CGRect(x: 0, y: 0, width: 512, height: 512))
            let base = CraftStyleContext(zoom: 14, feature: nil)
            return placer.place(
                parts.map { (CraftStyleContext(zoom: 14, feature: CraftVectorFeature(kind: .point, id: .null, properties: ["name": .string(name)], parts: [])), [$0]) },
                layer: style.layers[0],
                context: base)
        }

        let size = #""text-size":16"#
        var found = try placed(size, [[CGPoint(x: 510, y: 128)]], name: "Edgeville")
        XCTAssertEqual(found.count, 1)
        XCTAssertLessThanOrEqual(found[0].boxes[0].maxX, 512)
        XCTAssertGreaterThan(found[0].boxes[0].minX, 400)
        XCTAssertTrue(try placed(size, [[CGPoint(x: 530, y: 128)]], name: "Next Door").isEmpty)
        XCTAssertEqual(try placed(size, [[CGPoint(x: 200, y: 200)], [CGPoint(x: 210, y: 205)]], name: "Twins").count, 1)
        XCTAssertEqual(try placed(#""text-size":16,"text-max-width":5"#, [[CGPoint(x: 200, y: 200)]], name: "Mountain View Heights")[0].pieces.count, 3)

        let along = #""text-size":16,"symbol-placement":"line","symbol-spacing":200"#
        found = try placed(along, [[CGPoint(x: 500, y: 100), CGPoint(x: 10, y: 100)]], name: "Main Street")
        XCTAssertEqual(found.count, 2)
        XCTAssertTrue(found.allSatisfy { $0.pieces.count == 11 && $0.pieces[0].transform.tx < $0.pieces[10].transform.tx && $0.pieces[0].transform.a > 0.99 })
        XCTAssertTrue(try placed(along, [[CGPoint(x: 10, y: 100), CGPoint(x: 60, y: 100)]], name: "Main Street").isEmpty)
        XCTAssertTrue(try placed(along, [[CGPoint(x: 200, y: 100), CGPoint(x: 250, y: 100), CGPoint(x: 250, y: 200)]], name: "Main Street Bend").isEmpty)

        let bend = (0...40).map { (step: Int) -> CGPoint in
            let angle = Double(step) / 40 * 4.2 - 3.4
            return CGPoint(x: 250 + 45 * cos(angle), y: 250 + 45 * sin(angle))
        }
        XCTAssertTrue(try placed(#""text-size":12,"symbol-placement":"line","text-max-angle":45"#, [bend], name: "Lincoln Tunnel Approach Loop").isEmpty)

        let labeled = try renderTile(#"{"id":"p","type":"symbol","source":"s","source-layer":"place","layout":{"text-field":["get","name"],"text-size":24},"paint":{"text-color":"black","text-halo-color":"rgb(0,255,0)","text-halo-width":2}}"#)
        var sawInk = false, sawHalo = false
        for x in 380..<512 {
            for y in 110..<146 {
                let sample = try pixel(labeled, x, y)
                if close(sample, [0, 0, 0, 255]) { sawInk = true }
                if close(sample, [0, 255, 0, 255]) { sawHalo = true }
            }
        }
        XCTAssertTrue(sawInk && sawHalo, "Expected symbol text ink and green halo pixels")
    }

    func testMountedVectorStyleLoadsOffMainThreadRespectsHeadersCreditsScaleAndOverzoomDedup() throws {
        let host = "https://vector-\(UUID().uuidString.lowercased()).example.test"
        try serve(host, "/style.json", Data("""
        {"version":8,"sources":{"base":{"type":"vector","url":"/tiles.json"}},"layers":[
          {"id":"bg","type":"background","paint":{"background-color":"red"}},
          {"id":"hills","type":"hillshade","source":"base"},
          {"id":"water","type":"fill","source":"base","source-layer":"water","paint":{"fill-color":"blue"}}]}
        """.utf8))
        try serve(host, "/tiles.json", Data(#"{"tiles":["\#(host)/{z}/{x}/{y}.pbf","\#(host)/{z}/{x}/{y}.pbf"],"maxzoom":3,"attribution":"&copy; <b>Example</b>"}"#.utf8))
        let tileData = VectorTileWriter.tile([
            VectorTileWriter.layer("water", features: [VectorTileWriter.feature(kind: 3, parts: [Self.square])]),
        ])
        try serve(host, "/3/4/2.pbf", tileData, contentType: "application/x-protobuf")

        let container = UIViewController()
        let controller = CraftNativeScreenController(config: CraftConfig())
        container.addChild(controller)
        container.view.addSubview(controller.view)
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
        controller.didMove(toParent: container)

        let window = try hostWindow()
        window.rootViewController = container
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.loadViewIfNeeded()
        installEventRecorder(controller)

        func mapDocument(_ extra: [String: Any] = [:]) -> [String: Any] {
            var props: [String: Any] = [
                "key": "vector-map",
                "edgePadding": ["top": 12, "right": 12, "bottom": 36, "left": 12],
                "region": ["center": ["latitude": 52.52, "longitude": 13.405], "span": ["latitudeDelta": 0.2, "longitudeDelta": 0.2]],
            ]
            props.merge(extra) { $1 }
            return [
                "id": "root",
                "type": "View",
                "style": ["width": 390, "height": 500],
                "children": [[
                    "id": "map",
                    "type": "Map",
                    "props": props,
                    "style": ["width": 390, "height": 500],
                    "events": ["onError": "map-error", "onMarkerPress": "map-marker"],
                    "children": [
                        ["id": "pin", "type": "MapMarker", "props": ["id": "berlin", "geometry": [52.52, 13.405], "title": "Berlin"], "events": ["onPress": "pin-press"]],
                        ["id": "route", "type": "MapPolyline", "props": ["id": "route", "geometry": [52.52, 13.405, 52.53, 13.42], "strokeColor": "#00ff00", "strokeWidth": 4]],
                    ],
                ]],
            ]
        }

        let vectorProps: [String: Any] = ["styleUrl": host + "/style.json", "requestHeaders": ["X-Key": "1"]]
        controller.render(mapDocument(vectorProps))
        window.layoutIfNeeded()

        let map = try XCTUnwrap(find(MKMapView.self, key: "vector-map", below: controller.view))
        XCTAssertTrue(wait { map.overlays.contains { $0 is CraftVectorTileOverlay } }, "Vector overlay did not load")
        let overlay = try XCTUnwrap(map.overlays.first(where: { $0 is CraftVectorTileOverlay }) as? CraftVectorTileOverlay)

        // Rerendering with unchanged vector props keeps the same overlay under the screen's polyline.
        controller.render(mapDocument(vectorProps))
        window.layoutIfNeeded()
        XCTAssertTrue(map.overlays(in: .aboveLabels).first === overlay)
        XCTAssertTrue(map.overlays(in: .aboveLabels).contains { $0 is MKPolyline })
        XCTAssertTrue(map.overlays(in: .aboveRoads).isEmpty)
        XCTAssertTrue(map.overlays.first(where: { $0 is CraftVectorTileOverlay }) === overlay)

        // Attribution label stays visible, frontmost, and respects edgePadding.bottom.
        let credit = try XCTUnwrap(attributionLabel(in: map))
        XCTAssertFalse(credit.isHidden)
        XCTAssertEqual(credit.text, "© Example")
        XCTAssertTrue(map.subviews.last === credit, "Vector attribution must stay above MapKit subviews")
        XCTAssertLessThanOrEqual(credit.frame.maxY, map.bounds.height - 36, "Vector attribution must clear bottom edgePadding")

        // Explicit attribution prop overrides style source credit.
        controller.render(mapDocument(vectorProps.merging(["attribution": "© Custom Map"]) { $1 }))
        window.layoutIfNeeded()
        XCTAssertEqual(credit.text, "© Custom Map")

        // Unsupported style layer is reported once through JS onError.
        let unsupported = recordedEvents(controller).filter {
            $0["handler"] as? String == "map-error" && (($0["event"] as? [String: Any])?["code"] as? String) != "TILE_LOAD_FAILED"
        }
        XCTAssertEqual(unsupported.count, 1)
        XCTAssertEqual((unsupported[0]["event"] as? [String: Any])?["code"] as? String, "UNSUPPORTED_STYLE")
        XCTAssertEqual(((unsupported[0]["event"] as? [String: Any])?["message"] as? String)?.contains("hills"), true)

        // Headers are scoped strictly to the style host, never third-party hosts.
        XCTAssertEqual(overlay.headers(try XCTUnwrap(URL(string: host + "/3/4/2.pbf"))), ["X-Key": "1"])
        XCTAssertTrue(overlay.headers(try XCTUnwrap(URL(string: "https://fonts.example.test/x"))).isEmpty)

        // Display scale changes refit tileSize between 512 (1x) and 1024 (2x/3x).
        XCTAssertEqual(overlay.tileSize.width, 1024)
        container.setOverrideTraitCollection(UITraitCollection(displayScale: 1), forChild: controller)
        window.layoutIfNeeded()
        XCTAssertEqual(overlay.tileSize.width, 512)
        XCTAssertTrue(map.overlays(in: .aboveLabels).first === overlay)
        container.setOverrideTraitCollection(nil, forChild: controller)
        window.layoutIfNeeded()
        XCTAssertEqual(overlay.tileSize.width, 1024)

        // Tile drawing happens off the main thread and renders both native zoom and overzoom pixels.
        let cases: [(MKTileOverlayPath, String)] = [
            (MKTileOverlayPath(x: 4, y: 2, z: 3, contentScaleFactor: 2), "half"),
            (MKTileOverlayPath(x: 8, y: 4, z: 4, contentScaleFactor: 1), "water"),
            (MKTileOverlayPath(x: 9, y: 5, z: 4, contentScaleFactor: 1), "land"),
        ]
        for (path, expected) in cases {
            var rendered: CGImage?, offMain = false
            overlay.loadTile(at: path) { data, _ in
                let isMain = Thread.isMainThread
                let cg = data.flatMap(UIImage.init(data:))?.cgImage
                DispatchQueue.main.async {
                    offMain = !isMain
                    rendered = cg
                }
            }
            XCTAssertTrue(wait { rendered != nil }, "Tile \(path) did not render")
            let image = try XCTUnwrap(rendered)
            let side = image.width
            XCTAssertTrue(offMain, "Tile \(path) was drawn on the main thread")
            XCTAssertEqual(side, max(Int(overlay.tileSize.width), Int(724 * path.contentScaleFactor)))
            let topLeft = try pixel(image, side / 4, side / 4)
            let bottomRight = try pixel(image, side * 3 / 4, side * 3 / 4)
            let topLeftBlue = topLeft[2] > 230 && topLeft[0] < 25
            let bottomRightBlue = bottomRight[2] > 230 && bottomRight[0] < 25
            XCTAssertEqual(topLeftBlue, expected != "land", "Unexpected top-left pixel for \(expected): \(topLeft)")
            XCTAssertEqual(bottomRightBlue, expected == "water", "Unexpected bottom-right pixel for \(expected): \(bottomRight)")
        }

        // Four concurrent overzoom tiles cut from one ancestor trigger only one upstream load.
        let lock = NSLock()
        var fetched = 0, completed = 0
        var pendingReply: ((Data?, Error?) -> Void)?
        overlay.load = { url, _, _, result in
            lock.lock()
            if url.path == "/3/6/6.pbf" {
                fetched += 1
                pendingReply = result
            }
            lock.unlock()
        }
        for (x, y) in [(12, 12), (13, 12), (12, 13), (13, 13)] {
            overlay.loadTile(at: MKTileOverlayPath(x: x, y: y, z: 4, contentScaleFactor: 1)) { data, _ in
                lock.lock()
                if data != nil { completed += 1 }
                lock.unlock()
            }
        }
        XCTAssertEqual(fetched, 1, "Expected 4 concurrent overzoom tiles to share 1 upstream request")
        pendingReply?(tileData, nil)
        XCTAssertTrue(wait { lock.lock(); defer { lock.unlock() }; return completed == 4 })

        // Markers stay interactive while the vector overlay is active.
        clearRecordedEvents(controller)
        let marker = try XCTUnwrap(map.annotations.first)
        map.delegate?.mapView?(map, didSelect: marker)
        XCTAssertTrue(wait {
            self.recordedEvents(controller).contains {
                $0["handler"] as? String == "pin-press" && ($0["event"] as? [String: Any])?["id"] as? String == "berlin"
            }
        })

        // Over a basemap with topography above labels, the vector overlay sits above topography and under polylines.
        controller.render(mapDocument(vectorProps.merging(["basemap": "outdoors"]) { $1 }))
        XCTAssertTrue(wait { map.overlays.contains { $0 is CraftVectorTileOverlay } })
        let above = map.overlays(in: .aboveLabels)
        XCTAssertGreaterThanOrEqual(above.count, 3)
        XCTAssertTrue(above[0] is CraftCachedTileOverlay)
        XCTAssertTrue(above[1] is CraftVectorTileOverlay)
        XCTAssertEqual(credit.text, "© Example")

        // When a replacement style fails to load, the vector overlay clears and restores the outdoors credit.
        try serve(host, "/broken-over-outdoors.json", Data("[]".utf8))
        controller.render(mapDocument(["basemap": "outdoors", "styleUrl": host + "/broken-over-outdoors.json"]))
        XCTAssertTrue(wait { !map.overlays.contains { $0 is CraftVectorTileOverlay } })
        XCTAssertFalse(credit.isHidden)
        XCTAssertEqual(credit.text, CraftBasemap.outdoorCredit)
    }

    func testVectorTilesPlainStyleTracksDarkModeAndRefusesInvalidSourcesOnce() throws {
        let host = "https://plain-\(UUID().uuidString.lowercased()).example.test"
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        controller.loadViewIfNeeded()
        controller.overrideUserInterfaceStyle = .light
        window.layoutIfNeeded()
        installEventRecorder(controller)

        func mapDocument(_ extra: [String: Any] = [:]) -> [String: Any] {
            var props: [String: Any] = [
                "key": "plain-map",
                "region": ["center": ["latitude": 48.137, "longitude": 11.575], "span": ["latitudeDelta": 0.2, "longitudeDelta": 0.2]],
            ]
            props.merge(extra) { $1 }
            return [
                "id": "root",
                "type": "View",
                "style": ["width": 390, "height": 500],
                "children": [[
                    "id": "map",
                    "type": "Map",
                    "props": props,
                    "style": ["width": 390, "height": 500],
                    "events": ["onError": "map-error"],
                ]],
            ]
        }

        let tilesProps: [String: Any] = [
            "vectorTiles": ["tiles": [host + "/{z}/{x}/{y}.pbf"], "attribution": "© Tiles"],
        ]
        controller.render(mapDocument(tilesProps))
        window.layoutIfNeeded()

        let map = try XCTUnwrap(find(MKMapView.self, key: "plain-map", below: controller.view))
        XCTAssertTrue(wait { map.overlays.contains { $0 is CraftVectorTileOverlay } })
        let lightOverlay = try XCTUnwrap(map.overlays.first(where: { $0 is CraftVectorTileOverlay }) as? CraftVectorTileOverlay)
        XCTAssertTrue(lightOverlay.style.layers.contains { $0.id == "road" })
        let lightBg = lightOverlay.style.layers.first { $0.id == "background" }?.values["background-color"]?.read(CraftStyleContext(zoom: 10, feature: nil)).color
        XCTAssertEqual(lightBg, CraftStyleColor(css: "#f2efe9"))
        let credit = try XCTUnwrap(attributionLabel(in: map))
        XCTAssertFalse(credit.isHidden)
        XCTAssertEqual(credit.text, "© Tiles")

        // Switching to dark mode replaces the plain style overlay with the dark palette.
        controller.overrideUserInterfaceStyle = .dark
        window.layoutIfNeeded()
        XCTAssertTrue(wait {
            guard let next = map.overlays.first(where: { $0 is CraftVectorTileOverlay }) as? CraftVectorTileOverlay else { return false }
            return next !== lightOverlay
        })
        let darkOverlay = try XCTUnwrap(map.overlays.first(where: { $0 is CraftVectorTileOverlay }) as? CraftVectorTileOverlay)
        let darkBg = darkOverlay.style.layers.first { $0.id == "background" }?.values["background-color"]?.read(CraftStyleContext(zoom: 10, feature: nil)).color
        XCTAssertEqual(darkBg, CraftStyleColor(css: "#1d1f21"))

        // Removing vectorTiles drops the overlay and hides the attribution label.
        controller.render(mapDocument())
        XCTAssertFalse(map.overlays.contains { $0 is CraftVectorTileOverlay })
        XCTAssertTrue(credit.isHidden)

        // Invalid sources are rejected once per distinct error across repeated renders.
        let badCases: [([String: Any], String, String?)] = [
            (["styleUrl": "http://vector.example.test/style.json"], "INVALID_SOURCE", "http://vector.example.test/style.json"),
            (["vectorTiles": ["tiles": [host + "/{z}/{x}.pbf"]]], "INVALID_SOURCE", host + "/{z}/{x}.pbf"),
            (["vectorTiles": [String: Any]()], "INVALID_SOURCE", nil),
        ]
        for (extra, expectedCode, expectedURL) in badCases {
            clearRecordedEvents(controller)
            controller.render(mapDocument(extra))
            controller.render(mapDocument(extra))
            let errors = recordedEvents(controller).filter {
                $0["handler"] as? String == "map-error" && (($0["event"] as? [String: Any])?["code"] as? String) != "TILE_LOAD_FAILED"
            }
            XCTAssertEqual(errors.count, 1, "Expected 1 error for \(extra), got \(errors)")
            let payload = errors[0]["event"] as? [String: Any]
            XCTAssertEqual(payload?["code"] as? String, expectedCode)
            XCTAssertEqual(payload?["url"] as? String, expectedURL)
            XCTAssertFalse(map.overlays.contains { $0 is CraftVectorTileOverlay })
        }

        try serve(host, "/broken.json", Data("[]".utf8))
        clearRecordedEvents(controller)
        controller.render(mapDocument(["styleUrl": host + "/broken.json"]))
        XCTAssertTrue(wait {
            self.recordedEvents(controller).contains {
                $0["handler"] as? String == "map-error" && (($0["event"] as? [String: Any])?["code"] as? String) == "STYLE_LOAD_FAILED"
            }
        })
        XCTAssertFalse(map.overlays.contains { $0 is CraftVectorTileOverlay })
    }
}
