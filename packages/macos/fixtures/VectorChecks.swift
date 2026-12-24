import CoreGraphics
import Foundation

// The vector tile decoder, the style reader and the renderer on their own (craft#682): tiles are written here byte
// by byte, so what a tile holds is in plain sight, and what is drawn is read back from its pixels.

/// Writes the protobuf a vector tile is.
struct TileWriter {
    var bytes: [UInt8] = []
    mutating func varint(_ value: UInt64) { var rest = value; repeat { let byte = UInt8(rest & 0x7f); rest >>= 7; bytes.append(rest > 0 ? byte | 0x80 : byte) } while rest > 0 }
    mutating func number(_ field: Int, _ value: UInt64) { varint(UInt64(field << 3)); varint(value) }
    mutating func message(_ field: Int, _ content: [UInt8]) { varint(UInt64(field << 3 | 2)); varint(UInt64(content.count)); bytes += content }
    static func zigzag(_ value: Int) -> UInt64 { UInt64(UInt32(bitPattern: Int32(value << 1) ^ Int32(value >> 31))) }

    /// Lines or rings in tile units of 4096.
    static func feature(kind: Int, tags: [UInt64] = [], parts: [[(Int, Int)]]) -> [UInt8] {
        var geometry = TileWriter(), x = 0, y = 0
        for part in parts {
            for (index, point) in part.enumerated() {
                if index == 0 { geometry.varint(1 << 3 | 1) } else if index == 1 { geometry.varint(UInt64(part.count - 1) << 3 | 2) }
                geometry.varint(zigzag(point.0 - x)); geometry.varint(zigzag(point.1 - y)); (x, y) = point
            }
            if kind == 3 { geometry.varint(1 << 3 | 7) }
        }
        var tagBytes = TileWriter(), feature = TileWriter()
        tags.forEach { tagBytes.varint($0) }
        if !tags.isEmpty { feature.message(2, tagBytes.bytes) }
        feature.number(3, UInt64(kind)); feature.message(4, geometry.bytes)
        return feature.bytes
    }
    static func layer(_ name: String, features: [[UInt8]], keys: [String] = [], values: [[UInt8]] = []) -> [UInt8] {
        var layer = TileWriter()
        layer.number(15, 2); layer.message(1, Array(name.utf8))
        features.forEach { layer.message(2, $0) }; keys.forEach { layer.message(3, Array($0.utf8)) }; values.forEach { layer.message(4, $0) }
        layer.number(5, 4096)
        return layer.bytes
    }
    static func tile(_ layers: [[UInt8]]) -> Data { var tile = TileWriter(); layers.forEach { tile.message(3, $0) }; return Data(tile.bytes) }
    static func text(_ value: String) -> [UInt8] { var writer = TileWriter(); writer.message(1, Array(value.utf8)); return writer.bytes }
    static func integer(_ value: UInt64) -> [UInt8] { var writer = TileWriter(); writer.number(5, value); return writer.bytes }
}

@main struct VectorChecks {
    static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) {
        if (try? condition()) != true { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }
    }
    static func json(_ text: String) -> Any { try! JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) }
    static func value(_ text: String, zoom: Double = 10, _ properties: [String: CraftStyleValue] = [:]) throws -> CraftStyleValue {
        try CraftStyleExpression(json(text)).read(CraftStyleContext(zoom: zoom, feature: CraftVectorFeature(kind: .line, id: .number(7), properties: properties, parts: [])))
    }
    static func passes(_ text: String, _ properties: [String: CraftStyleValue] = [:]) throws -> Bool {
        try CraftStyleExpression(filter: json(text)).read(CraftStyleContext(zoom: 10, feature: CraftVectorFeature(kind: .line, id: .null, properties: properties, parts: []))).truth
    }
    static func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return bytes.map(Int.init)
    }
    static func close(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= 2 } }

    static let square = [(0, 0), (2048, 0), (2048, 2048), (0, 2048)]
    static func sample() -> Data {
        TileWriter.tile([
            TileWriter.layer("water", features: [TileWriter.feature(kind: 3, tags: [0, 0], parts: [square, [(512, 512), (512, 1536), (1536, 1536), (1536, 512)]])], keys: ["class"], values: [TileWriter.text("lake")]),
            TileWriter.layer("road", features: [TileWriter.feature(kind: 2, tags: [0, 0, 1, 1], parts: [[(0, 3072), (4096, 3072)]])], keys: ["name", "lanes"], values: [TileWriter.text("Main Street"), TileWriter.integer(4)]),
            TileWriter.layer("place", features: [TileWriter.feature(kind: 1, tags: [0, 0], parts: [[(4090, 1024)]]), TileWriter.feature(kind: 1, tags: [0, 1], parts: [[(4300, 1024)]])], keys: ["name"], values: [TileWriter.text("Edgeville"), TileWriter.text("Next Door")]),
        ])
    }

    static func main() throws {
        decoding(); try expressions(); try styles(); try drawing(); try labels()
        print("PASS vector tiles")
    }

    static func decoding() {
        let data = sample(), all: Set<String> = ["water", "road", "place"]
        guard let tile = try? CraftVectorTile(data: data, layers: all) else { require(false, "A valid tile was refused"); return }
        let water = tile.layers["water"]?.first
        require(water?.kind == .polygon && water?.parts.count == 2 && water?.properties["class"] == .string("lake"), "The water polygon was not read: \(String(describing: water))")
        require(water?.parts[0].first == .zero && water?.parts[0].last == .zero && water?.parts[0][2] == CGPoint(x: 0.5, y: 0.5), "The ring was not closed or scaled: \(String(describing: water?.parts[0]))")
        require(tile.layers["road"]?.first?.properties["lanes"] == .number(4), "A number property was not read")
        require(try CraftVectorTile(data: data, layers: ["road"]).layers.keys.sorted() == ["road"], "A layer no style draws was decoded")
        require(try CraftVectorTile(data: Data(), layers: all).layers.isEmpty, "An empty tile is a tile with nothing in it")

        // Cut short anywhere, or with any byte changed: an error or a tile, never a crash.
        for count in 0..<data.count { _ = try? CraftVectorTile(data: data.prefix(count), layers: all) }
        for index in data.indices { for flip: UInt8 in [0x01, 0x80, 0xff] { var broken = data; broken[index] ^= flip; _ = try? CraftVectorTile(data: broken, layers: all) } }
        func refused(_ bytes: [UInt8]) -> String? { do { _ = try CraftVectorTile(data: Data(bytes), layers: all); return nil } catch { return (error as? CraftVectorError)?.message } }
        require(refused([0x1f, 0x8b, 8, 0])?.contains("gzipped") == true, "A gzipped tile was not named as one")
        var huge = TileWriter(); huge.varint((UInt64(1) << 31) | 2); huge.varint(2)
        var feature = TileWriter(); feature.number(3, 2); feature.message(4, huge.bytes)
        require(refused([UInt8](TileWriter.tile([TileWriter.layer("road", features: [feature.bytes])])))?.contains("cut short") == true, "A geometry that promises 268 million points was not refused")
        require(refused([UInt8](TileWriter.tile([TileWriter.layer("road", features: [TileWriter.feature(kind: 2, tags: [5, 0], parts: [[(0, 0), (1, 1)]])])]))) != nil, "A property key outside the layer was not refused")
    }

    static func expressions() throws {
        let road: [String: CraftStyleValue] = ["class": .string("primary"), "level": .number(2), "name": .string("Main")]
        require(try value(#"["interpolate",["linear"],["zoom"],8,0,12,10]"#) == .number(5), "Linear interpolation is wrong")
        require(try value(#"["interpolate",["exponential",2],["zoom"],8,0,12,15]"#) == .number(3), "Exponential interpolation is wrong")
        require(try value(#"["interpolate",["linear"],["zoom"],12,["match",["get","class"],"primary",3,1],14,9]"#, road) == .number(3), "A stop's own expression was not read")
        require(try value(#"["interpolate",["linear"],["zoom"],8,"rgba(255,0,0,0)",12,"red"]"#).color == CraftStyleColor(red: 1, green: 0, blue: 0, alpha: 0.5), "A colour lost its hue while fading")
        require(try value(#"["step",["zoom"],"a",10,"b",11,"c"]"#) == .string("b"), "A step is wrong at its own stop")
        require(try value(#"["match",["get","class"],["motorway","primary"],"wide","narrow"]"#, road) == .string("wide"), "match is wrong")
        require(try value(#"["case",["==",["get","level"],1],"one",["has","name"],"named","none"]"#, road) == .string("named"), "case is wrong")
        require(try value(#"["concat",["get","name"]," ",["get","level"],["get","missing"]]"#, road) == .string("Main 2"), "concat is wrong")
        require(try value(#"["coalesce",["get","missing"],["get","level"],9]"#, road) == .number(2), "coalesce is wrong")
        require(try value(#"["/",1,0]"#) == .null, "Division by zero is no number")
        require(try value(#"{"base":2,"stops":[[8,0],[12,15]]}"#) == .number(3), "An older function is wrong")
        require(try value(#"{"property":"class","type":"categorical","stops":[["primary","x"]],"default":"y"}"#, road) == .string("x"), "A categorical function is wrong")
        require(try passes(#"["all",["==","class","primary"],["in","level",1,2],["!has","ref"],["==","$type","LineString"]]"#, road), "An older filter is wrong")
        require(try !passes(#"["none",["==","class","primary"]]"#, road), "An older none filter is wrong")
        require(try passes(#"["all",["in",["get","class"],["literal",["primary"]]],[">=",["zoom"],10]]"#, road), "A filter expression is wrong")
        for bad in [#"["distance",{}]"#, #"["match",["get","a"],"b",1]"#, #"["interpolate",["cubic-bezier",0,0,1,1],["zoom"],0,0,1,1]"#, #"["step",["zoom"],0,5,1,5,2]"#, #"["get"]"#] {
            do { _ = try value(bad); require(false, "\(bad) was accepted") } catch {}
        }
        let colors: [(String, [Double])] = [("#fff", [1, 1, 1, 1]), ("#ff000080", [1, 0, 0, 128.0 / 255]), ("rgb(255, 0, 0)", [1, 0, 0, 1]), ("rgba(0,0,255,.5)", [0, 0, 1, 0.5]), ("hsl(120, 100%, 50%)", [0, 1, 0, 1]), ("hsla(0,0%,100%,0.25)", [1, 1, 1, 0.25]), ("transparent", [0, 0, 0, 0])]
        for (css, expected) in colors {
            let color = CraftStyleColor(css: css)
            require(color.map { zip([$0.red, $0.green, $0.blue, $0.alpha], expected).allSatisfy { abs($0 - $1) < 1e-6 } } == true, "\(css) was read as \(String(describing: color))")
        }
        for bad in ["#12", "#ggg", "rgb(1,2)", "rgb(a,b,c)", "nocolour", ""] { require(CraftStyleColor(css: bad) == nil, "\(bad) was read as a colour") }
    }

    static func styles() throws {
        let style = try CraftVectorStyle(json: json(#"""
        {"version":8,"sources":{"base":{"type":"vector","url":"https://t.example/tiles.json"},"photo":{"type":"raster","tiles":[]}},"layers":[
          {"id":"bg","type":"background","paint":{"background-color":"white"}},
          {"id":"sat","type":"raster","source":"photo"},
          {"id":"hills","type":"hillshade","source":"base"},
          {"id":"odd","type":"fill","source":"base","source-layer":"water","paint":{"fill-color":["distance",{}]}},
          {"id":"wood","type":"fill","source":"base","source-layer":"water","paint":{"fill-pattern":"trees"}},
          {"id":"off","type":"heatmap","source":"base","layout":{"visibility":"none"}},
          {"id":"label","type":"symbol","source":"base","source-layer":"place","layout":{"icon-image":"dot","text-field":"{name} ({ref})","text-font":["Noto Sans Bold","Arial"]}}]}
        """#) as! [String: Any])
        require(style.layers.map(\.id) == ["bg", "label"], "The drawn layers are \(style.layers.map(\.id))")
        require(style.unsupported.count == 5 && style.unsupported[2].contains("distance") && style.unsupported[3].contains("fill-pattern") && style.unsupported[4].contains("icons"), "What is not drawn is not named: \(style.unsupported)")
        let place = CraftVectorFeature(kind: .point, id: .null, properties: ["name": .string("Bonn")], parts: [])
        require(style.layers[1].values["text-field"]?.read(CraftStyleContext(zoom: 5, feature: place)) == .string("Bonn ()"), "A token text is wrong")
        style.updateSource("base", tileJSON: ["tiles": ["https://t.example/{z}/{x}/{y}.pbf"], "maxzoom": 14, "attribution": "<a href=\"x\">&copy; Example</a>"])
        require(style.attribution == "© Example" && style.sources["base"]?.maxzoom == 14, "A TileJSON was not read: \(style.attribution)")
        do { _ = try CraftVectorStyle(json: [:]); require(false, "A style without layers was accepted") } catch {}

        let source = style.sources["base"]!, over = CraftVectorTileAddress(z: 16, x: 18743, y: 25070, source: source)
        require(over?.z == 14 && over?.x == 4685 && over?.y == 6267 && over?.scale == 4 && over?.offsetX == 3 && over?.offsetY == 2, "Overzoom picks the wrong tile: \(String(describing: over))")
    }

    static func render(_ layers: String, z: Int = 14, x: Int = 0, y: Int = 0, maxzoom: Int = 14) throws -> CGImage {
        let style = try CraftVectorStyle(json: json(#"{"version":8,"sources":{"s":{"type":"vector","maxzoom":\#(maxzoom),"tiles":["https://t.example/{z}/{x}/{y}"]}},"layers":[{"id":"bg","type":"background","paint":{"background-color":"white"}},\#(layers)]}"#) as! [String: Any])
        require(style.unsupported.isEmpty, "A test style is not drawn: \(style.unsupported)")
        let tile = try CraftVectorTile(data: sample(), layers: style.wanted["s"] ?? [])
        let image = CraftVectorRenderer(style: style, size: 512).image(z: z, tiles: ["s": (tile, CraftVectorTileAddress(z: z, x: x, y: y, source: style.sources["s"]!)!)], scale: 1)
        require(image?.width == 512 && image?.height == 512, "The tile was not drawn")
        return image!
    }

    static func drawing() throws {
        let water = #"{"id":"w","type":"fill","source":"s","source-layer":"water","filter":["==",["get","class"],"lake"],"paint":{"fill-color":"blue"}}"#
        var image = try render(water)
        require(close(pixel(image, 20, 20), [0, 0, 255, 255]), "The lake is not drawn at the top left: \(pixel(image, 20, 20))")
        require(close(pixel(image, 128, 128), [255, 255, 255, 255]), "The island in the lake is filled: \(pixel(image, 128, 128))")
        require(close(pixel(image, 400, 400), [255, 255, 255, 255]), "The lake is drawn where it is not")
        image = try render(#"{"id":"r","type":"line","source":"s","source-layer":"road","paint":{"line-color":"red","line-width":10,"line-opacity":0.5}}"#)
        require(close(pixel(image, 256, 384), [255, 128, 128, 255]) && close(pixel(image, 256, 374), [255, 255, 255, 255]), "The road is not a half-transparent line of 10 points: \(pixel(image, 256, 384))")
        image = try render(#"{"id":"r","type":"line","source":"s","source-layer":"road","minzoom":15,"paint":{"line-color":"red","line-width":10}}"#)
        require(close(pixel(image, 256, 384), [255, 255, 255, 255]), "A layer is drawn under its minzoom")
        // One zoom past the tileset: the top left quarter fills the tile, so the lake does too.
        image = try render(water, z: 15)
        require(close(pixel(image, 500, 500), [0, 0, 255, 255]) && close(pixel(image, 256, 256), [255, 255, 255, 255]), "An overzoomed tile is not its ancestor's quarter: \(pixel(image, 500, 500))")
        image = try render(water, z: 15, x: 1, y: 1)
        require(close(pixel(image, 256, 256), [255, 255, 255, 255]), "An overzoomed tile drew another quarter")
        require(CraftVectorRenderer.png(image).map { $0.count > 100 } == true, "The tile is no PNG")
    }

    static func labels() throws {
        func placed(_ layout: String, _ parts: [[CGPoint]], name: String) throws -> [CraftPlacedLabel] {
            let style = try CraftVectorStyle(json: json(#"{"version":8,"sources":{"s":{"type":"vector"}},"layers":[{"id":"l","type":"symbol","source":"s","source-layer":"x","layout":{\#(layout),"text-field":["get","name"]}}]}"#) as! [String: Any])
            var placer = CraftLabelPlacer(bounds: CGRect(x: 0, y: 0, width: 512, height: 512))
            let base = CraftStyleContext(zoom: 14, feature: nil)
            return placer.place(parts.map { (CraftStyleContext(zoom: 14, feature: CraftVectorFeature(kind: .point, id: .null, properties: ["name": .string(name)], parts: [])), [$0]) }, layer: style.layers[0], context: base)
        }
        let size = #""text-size":16"#
        var found = try placed(size, [[CGPoint(x: 510, y: 128)]], name: "Edgeville")
        require(found.count == 1 && found[0].boxes[0].maxX <= 512 && found[0].boxes[0].minX > 400, "A name at the edge is not moved inside: \(found.map(\.boxes))")
        require(try placed(size, [[CGPoint(x: 530, y: 128)]], name: "Next Door").isEmpty, "A name of the next tile is drawn twice")
        require(try placed(size, [[CGPoint(x: 200, y: 200)], [CGPoint(x: 210, y: 205)]], name: "Twins").count == 1, "Two names cover one another")
        require(try placed(#""text-size":16,"text-max-width":5"#, [[CGPoint(x: 200, y: 200)]], name: "Mountain View Heights")[0].pieces.count == 3, "A long name is not wrapped")
        let along = #""text-size":16,"symbol-placement":"line","symbol-spacing":200"#
        found = try placed(along, [[CGPoint(x: 500, y: 100), CGPoint(x: 10, y: 100)]], name: "Main Street")
        require(found.count == 2 && found.allSatisfy { $0.pieces.count == 11 && $0.pieces[0].transform.tx < $0.pieces[10].transform.tx && $0.pieces[0].transform.a > 0.99 }, "A street that runs to the left is not named left to right: \(found.count)")
        require(try placed(along, [[CGPoint(x: 10, y: 100), CGPoint(x: 60, y: 100)]], name: "Main Street").isEmpty, "A name is longer than its street")
        require(try placed(along, [[CGPoint(x: 200, y: 100), CGPoint(x: 250, y: 100), CGPoint(x: 250, y: 200)]], name: "Main Street Bend").isEmpty, "A name goes round a corner")
        // It ends upside down though no two letters are far apart.
        let bend = (0...40).map { (step: Int) -> CGPoint in
            let angle: Double = Double(step) / 40 * 4.2 - 3.4
            return CGPoint(x: 250 + 45 * cos(angle), y: 250 + 45 * sin(angle))
        }
        require(try placed(#""text-size":12,"symbol-placement":"line","text-max-angle":45"#, [bend], name: "Lincoln Tunnel Approach Loop").isEmpty, "A name is drawn upside down")
        let image = try render(#"{"id":"p","type":"symbol","source":"s","source-layer":"place","layout":{"text-field":["get","name"],"text-size":24},"paint":{"text-color":"black","text-halo-color":"rgb(0,255,0)","text-halo-width":2}}"#)
        let pixels = (380..<512).flatMap { x in (110..<146).map { pixel(image, x, $0) } }
        require(pixels.contains { close($0, [0, 0, 0, 255]) } && pixels.contains { close($0, [0, 255, 0, 255]) }, "A name is not drawn with its halo")
    }
}
