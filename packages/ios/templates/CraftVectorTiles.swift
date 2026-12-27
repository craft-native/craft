#if CRAFT_MAPS || CRAFT_FEATURE_MAPS
import CoreGraphics
import CoreText
import Foundation
import ImageIO

// Vector map tiles for MapKit, which draws raster tiles only (craft#682): a Mapbox Vector Tile decoder, the
// part of the MapLibre and Mapbox style language a basemap uses, and a Core Graphics renderer that draws one
// tile of a style. Nothing here knows MapKit or a view, so it runs off the main thread and in a plain test.

struct CraftVectorError: Error, Equatable { let message: String; init(_ message: String) { self.message = message } }

// MARK: Values

enum CraftStyleValue: Equatable {
    case null, bool(Bool), number(Double), string(String), color(CraftStyleColor), array([CraftStyleValue])

    init(json: Any?) {
        switch json {
        case let value as NSNumber: self = CFGetTypeID(value) == CFBooleanGetTypeID() ? .bool(value.boolValue) : .number(value.doubleValue)
        case let value as String: self = .string(value)
        case let value as [Any]: self = .array(value.map { CraftStyleValue(json: $0) })
        default: self = .null
        }
    }
    var number: Double? { if case .number(let value) = self, value.isFinite { return value }; return nil }
    var string: String? { if case .string(let value) = self { return value }; return nil }
    var truth: Bool { if case .bool(let value) = self { return value }; return false }
    var color: CraftStyleColor? {
        switch self {
        case .color(let value): return value
        case .string(let value): return CraftStyleColor(css: value)
        default: return nil
        }
    }
    /// `to-string`: a whole number has no decimal point, null is empty.
    var text: String {
        switch self {
        case .null: return ""
        case .bool(let value): return value ? "true" : "false"
        case .number(let value): return value == value.rounded() && abs(value) < 1e15 ? String(Int64(value)) : String(value)
        case .string(let value): return value
        case .color(let value): return "rgba(\(Int(value.red * 255)),\(Int(value.green * 255)),\(Int(value.blue * 255)),\(value.alpha))"
        case .array(let values): return values.map(\.text).joined(separator: ",")
        }
    }
}

struct CraftStyleColor: Equatable {
    var red: Double, green: Double, blue: Double, alpha: Double
    init(red: Double, green: Double, blue: Double, alpha: Double = 1) { self.red = red; self.green = green; self.blue = blue; self.alpha = alpha }

    private static let named: [String: UInt32] = [
        "black": 0x000000, "white": 0xffffff, "red": 0xff0000, "green": 0x008000, "blue": 0x0000ff, "yellow": 0xffff00, "orange": 0xffa500,
        "gray": 0x808080, "grey": 0x808080, "silver": 0xc0c0c0, "lightgray": 0xd3d3d3, "lightgrey": 0xd3d3d3, "darkgray": 0xa9a9a9, "darkgrey": 0xa9a9a9,
        "brown": 0xa52a2a, "purple": 0x800080, "pink": 0xffc0cb, "navy": 0x000080, "teal": 0x008080, "beige": 0xf5f5dc, "ivory": 0xfffff0, "tan": 0xd2b48c,
    ]
    init?(css raw: String) {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if text == "transparent" { self.init(red: 0, green: 0, blue: 0, alpha: 0); return }
        if let value = Self.named[text] { self.init(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255); return }
        if text.hasPrefix("#") {
            var digits = String(text.dropFirst())
            if digits.count == 3 || digits.count == 4 { digits = digits.map { "\($0)\($0)" }.joined() }
            guard digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit), let value = UInt64(digits, radix: 16) else { return nil }
            let rgba = digits.count == 6 ? value << 8 | 255 : value
            self.init(red: Double(rgba >> 24 & 255) / 255, green: Double(rgba >> 16 & 255) / 255, blue: Double(rgba >> 8 & 255) / 255, alpha: Double(rgba & 255) / 255)
            return
        }
        guard let open = text.firstIndex(of: "("), text.hasSuffix(")") else { return nil }
        let parts = text[text.index(after: open)...].dropLast().split(whereSeparator: { ", /".contains($0) }).map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }
        func value(_ part: String, percentOf whole: Double) -> Double? {
            let number = part.hasSuffix("%") ? Double(part.dropLast()).map { $0 / 100 * whole } : Double(part.replacingOccurrences(of: "deg", with: ""))
            return number.flatMap { $0.isFinite ? $0 : nil }
        }
        guard let a = parts.count == 4 ? value(parts[3], percentOf: 1) : 1 else { return nil }
        let alpha = min(1, max(0, a))
        if text.hasPrefix("rgb") {
            guard let r = value(parts[0], percentOf: 255), let g = value(parts[1], percentOf: 255), let b = value(parts[2], percentOf: 255) else { return nil }
            func unit(_ value: Double) -> Double { min(1, max(0, value / 255)) }
            self.init(red: unit(r), green: unit(g), blue: unit(b), alpha: alpha)
        } else if text.hasPrefix("hsl") {
            guard let h = value(parts[0], percentOf: 360), let s = value(parts[1], percentOf: 1), let l = value(parts[2], percentOf: 1), parts[1].hasSuffix("%"), parts[2].hasSuffix("%") else { return nil }
            let hue = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 30
            let saturation = min(1, max(0, s)), light = min(1, max(0, l))
            func channel(_ n: Double) -> Double {
                let k = (n + hue).truncatingRemainder(dividingBy: 12)
                return light - saturation * min(light, 1 - light) * max(-1, min(k - 3, 9 - k, 1))
            }
            self.init(red: channel(0), green: channel(8), blue: channel(4), alpha: alpha)
        } else { return nil }
    }
    func faded(_ opacity: Double) -> CGColor {
        CGColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha * min(1, max(0, opacity))))
    }
    /// Mixed with premultiplied alpha, so a colour that fades out keeps its hue.
    func mixed(with other: CraftStyleColor, at t: Double) -> CraftStyleColor {
        let mixedAlpha = alpha + (other.alpha - alpha) * t
        guard mixedAlpha > 0 else { return CraftStyleColor(red: 0, green: 0, blue: 0, alpha: 0) }
        func mix(_ a: Double, _ b: Double) -> Double { (a * alpha * (1 - t) + b * other.alpha * t) / mixedAlpha }
        return CraftStyleColor(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), alpha: mixedAlpha)
    }
}

// MARK: Tiles

struct CraftVectorFeature {
    enum Kind: Int { case point = 1, line, polygon }
    let kind: Kind
    let id: CraftStyleValue
    let properties: [String: CraftStyleValue]
    /// Points, lines or rings in fractions of the tile; a tile's buffer lies outside 0...1.
    let parts: [[CGPoint]]
}

struct CraftVectorTile {
    let layers: [String: [CraftVectorFeature]]

    /// Decodes the named layers of a tile. Every length is checked against the bytes there are, so a tile that is
    /// cut short or lies about its sizes is an error, never a crash or a large allocation.
    init(data: Data, layers wanted: Set<String>) throws {
        var found: [String: [CraftVectorFeature]] = [:]
        let bytes = [UInt8](data)
        if bytes.starts(with: [0x1f, 0x8b]) { throw CraftVectorError("The tile is gzipped but its host did not say so (Content-Encoding)") }
        var reader = Reader(bytes: bytes, position: 0, end: bytes.count)
        while let (field, wire) = try reader.key() {
            guard field == 3, wire == 2 else { try reader.skip(wire); continue }
            if let (name, features) = try Self.layer(try reader.message(), wanted: wanted) { found[name, default: []] += features }
        }
        layers = found
    }

    private static func layer(_ source: Reader, wanted: Set<String>) throws -> (String, [CraftVectorFeature])? {
        var reader = source, name = "", extent = 4096.0, keys: [String] = [], values: [CraftStyleValue] = [], raw: [Reader] = []
        while let (field, wire) = try reader.key() {
            switch (field, wire) {
            case (1, 2): name = try reader.text(); if !wanted.contains(name) { return nil }
            case (2, 2): raw.append(try reader.message())
            case (3, 2): keys.append(try reader.text())
            case (4, 2): values.append(try value(try reader.message()))
            case (5, 0): extent = Double(try reader.varint())
            default: try reader.skip(wire)
            }
        }
        guard wanted.contains(name) else { return nil }
        guard extent >= 1, extent <= 65536 else { throw CraftVectorError("The tile's extent is \(extent)") }
        return (name, try raw.compactMap { try feature($0, extent: extent, keys: keys, values: values) })
    }

    private static func value(_ source: Reader) throws -> CraftStyleValue {
        var reader = source, value = CraftStyleValue.null
        while let (field, wire) = try reader.key() {
            switch (field, wire) {
            case (1, 2): value = .string(try reader.text())
            case (2, 5): value = .number(Double(Float(bitPattern: UInt32(truncatingIfNeeded: try reader.fixed(4)))))
            case (3, 1): value = .number(Double(bitPattern: try reader.fixed(8)))
            case (4, 0): value = .number(Double(Int64(bitPattern: try reader.varint())))
            case (5, 0): value = .number(Double(try reader.varint()))
            case (6, 0): let raw = try reader.varint(); value = .number(Double(Int64(bitPattern: raw >> 1) ^ -Int64(bitPattern: raw & 1)))
            case (7, 0): value = .bool(try reader.varint() != 0)
            default: try reader.skip(wire)
            }
        }
        return value
    }

    private static func feature(_ source: Reader, extent: Double, keys: [String], values: [CraftStyleValue]) throws -> CraftVectorFeature? {
        var reader = source, id = CraftStyleValue.null, kind: CraftVectorFeature.Kind?, properties: [String: CraftStyleValue] = [:], parts: [[CGPoint]] = []
        while let (field, wire) = try reader.key() {
            switch (field, wire) {
            case (1, 0): id = .number(Double(try reader.varint()))
            case (2, 2):
                var tags = try reader.message()
                while !tags.atEnd {
                    let key = try tags.varint(), value = try tags.varint()
                    guard key < UInt64(keys.count), value < UInt64(values.count) else { throw CraftVectorError("A tile feature names a property its layer does not have") }
                    properties[keys[Int(key)]] = values[Int(value)]
                }
            case (3, 0): kind = CraftVectorFeature.Kind(rawValue: Int(truncatingIfNeeded: try reader.varint()))
            case (4, 2): parts = try geometry(try reader.message(), extent: extent)
            default: try reader.skip(wire)
            }
        }
        guard let kind, !parts.isEmpty else { return nil }
        return CraftVectorFeature(kind: kind, id: id, properties: properties, parts: parts)
    }

    private static func geometry(_ source: Reader, extent: Double) throws -> [[CGPoint]] {
        var reader = source, parts: [[CGPoint]] = [], x = 0, y = 0
        func delta(_ raw: UInt64) -> Int { let value = UInt32(truncatingIfNeeded: raw); return Int(Int32(bitPattern: value >> 1) ^ -Int32(bitPattern: value & 1)) }
        while !reader.atEnd {
            let command = try reader.varint(), count = Int(truncatingIfNeeded: command >> 3 & 0x1fff_ffff)
            switch command & 7 {
            case 1, 2:
                // Two bytes at the least for each point, so the count cannot promise more than the tile holds.
                guard count <= reader.remaining / 2 else { throw CraftVectorError("A tile's geometry is cut short") }
                for _ in 0..<count {
                    x += delta(try reader.varint()); y += delta(try reader.varint())
                    let point = CGPoint(x: Double(x) / extent, y: Double(y) / extent)
                    if command & 7 == 1 { parts.append([point]) }
                    else if parts.isEmpty { throw CraftVectorError("A tile's line has no start") }
                    else { parts[parts.count - 1].append(point) }
                }
            case 7:
                if let last = parts.last, let first = last.first, last.count > 2 { parts[parts.count - 1].append(first) }
            default: throw CraftVectorError("A tile's geometry has an unknown command")
            }
        }
        return parts
    }

    struct Reader {
        let bytes: [UInt8]
        var position: Int
        let end: Int
        var atEnd: Bool { position >= end }
        var remaining: Int { end - position }

        mutating func varint() throws -> UInt64 {
            var value: UInt64 = 0, shift: UInt64 = 0
            while position < end, shift < 64 {
                let byte = bytes[position]; position += 1
                value |= UInt64(byte & 0x7f) << shift
                if byte < 0x80 { return value }
                shift += 7
            }
            throw CraftVectorError("The tile is cut short")
        }
        mutating func key() throws -> (Int, Int)? {
            if atEnd { return nil }
            let raw = try varint()
            return (Int(truncatingIfNeeded: raw >> 3), Int(raw & 7))
        }
        private mutating func length() throws -> Int {
            let raw = try varint()
            guard raw <= UInt64(remaining) else { throw CraftVectorError("The tile is cut short") }
            return Int(raw)
        }
        mutating func message() throws -> Reader {
            let count = try length(); defer { position += count }
            return Reader(bytes: bytes, position: position, end: position + count)
        }
        mutating func text() throws -> String {
            let part = try message()
            return String(decoding: bytes[part.position..<part.end], as: UTF8.self)
        }
        mutating func fixed(_ count: Int) throws -> UInt64 {
            guard remaining >= count else { throw CraftVectorError("The tile is cut short") }
            var value: UInt64 = 0
            for index in 0..<count { value |= UInt64(bytes[position + index]) << UInt64(index * 8) }
            position += count
            return value
        }
        mutating func skip(_ wire: Int) throws {
            switch wire {
            case 0: _ = try varint()
            case 1: _ = try fixed(8)
            case 2: _ = try message()
            case 5: _ = try fixed(4)
            default: throw CraftVectorError("The tile is not a vector tile")
            }
        }
    }
}

// MARK: Expressions

struct CraftStyleContext {
    let zoom: Double
    var feature: CraftVectorFeature?
}

/// A style value compiled once and read for each feature. An operator it does not know is an error when the
/// style is read, so a layer is either drawn as written or named as one that is not.
struct CraftStyleExpression {
    typealias Read = (CraftStyleContext) -> CraftStyleValue
    let read: Read

    init(_ json: Any) throws { read = try Self.compile(json) }
    /// A layer's filter, in either the expression or the older `["==", "class", "park"]` form.
    init(filter json: Any) throws { read = try Self.isExpression(json) ? Self.compile(json) : Self.legacyFilter(json) }

    private static func compile(_ json: Any) throws -> Read {
        if let object = json as? [String: Any] { return try function(object) }
        guard let list = json as? [Any] else { let value = CraftStyleValue(json: json); return { _ in value } }
        guard let name = list.first as? String else { let value = CraftStyleValue(json: list); return { _ in value } }
        let raw = Array(list.dropFirst())
        func need(_ counts: PartialRangeFrom<Int>) throws { guard counts.contains(raw.count) else { throw CraftVectorError("\"\(name)\" needs \(counts.lowerBound) or more arguments") } }
        func arguments() throws -> [Read] { try raw.map(compile) }

        switch name {
        case "literal": try need(1...); let value = CraftStyleValue(json: raw[0]); return { _ in value }
        case "zoom": return { .number($0.zoom) }
        case "id": return { $0.feature?.id ?? .null }
        case "geometry-type":
            return { context in
                guard let feature = context.feature else { return .null }
                switch feature.kind { case .point: return .string("Point"); case .line: return .string("LineString"); case .polygon: return .string("Polygon") }
            }
        case "get": try need(1...); let key = try compile(raw[0]); return { $0.feature?.properties[key($0).text] ?? .null }
        case "has": try need(1...); let key = try compile(raw[0]); return { .bool($0.feature?.properties[key($0).text] != nil) }
        case "!": try need(1...); let value = try compile(raw[0]); return { .bool(!value($0).truth) }
        case "all": let values = try arguments(); return { context in .bool(values.allSatisfy { $0(context).truth }) }
        case "any": let values = try arguments(); return { context in .bool(values.contains { $0(context).truth }) }
        case "==", "!=", "<", "<=", ">", ">=":
            try need(2...); let left = try compile(raw[0]), right = try compile(raw[1])
            return { .bool(compare(name, left($0), right($0))) }
        case "in":
            try need(2...); let needle = try compile(raw[0]), hay = try compile(raw[1])
            return { context in
                switch hay(context) {
                case .array(let values): return .bool(values.contains(needle(context)))
                case .string(let text): let part = needle(context).text; return .bool(part.isEmpty || text.contains(part))
                default: return .bool(false)
                }
            }
        case "coalesce": let values = try arguments(); return { context in for value in values { let result = value(context); if result != .null { return result } }; return .null }
        case "case":
            try need(3...); guard raw.count % 2 == 1 else { throw CraftVectorError("\"case\" has no fallback") }
            let values = try arguments()
            return { context in
                for index in stride(from: 0, to: values.count - 1, by: 2) where values[index](context).truth { return values[index + 1](context) }
                return values[values.count - 1](context)
            }
        case "match":
            try need(4...); guard raw.count % 2 == 0 else { throw CraftVectorError("\"match\" has no fallback") }
            let input = try compile(raw[0]), fallback = try compile(raw[raw.count - 1])
            var numbers: [Double: Read] = [:], strings: [String: Read] = [:]
            for index in stride(from: 1, to: raw.count - 1, by: 2) {
                let output = try compile(raw[index + 1])
                for label in raw[index] as? [Any] ?? [raw[index]] {
                    switch CraftStyleValue(json: label) {
                    case .number(let value): if numbers[value] == nil { numbers[value] = output }
                    case .string(let value): if strings[value] == nil { strings[value] = output }
                    default: throw CraftVectorError("\"match\" takes numbers and strings as labels")
                    }
                }
            }
            return { context in
                switch input(context) {
                case .number(let value): return (numbers[value] ?? fallback)(context)
                case .string(let value): return (strings[value] ?? fallback)(context)
                default: return fallback(context)
                }
            }
        case "step":
            try need(2...); guard raw.count % 2 == 0 else { throw CraftVectorError("\"step\" has a stop without a value") }
            let input = try compile(raw[0]), first = try compile(raw[1]), stops = try stops(raw, from: 2)
            return { context in
                guard let value = input(context).number else { return first(context) }
                return (stops.last { $0.0 <= value }?.1 ?? first)(context)
            }
        case "interpolate", "interpolate-hcl", "interpolate-lab":
            try need(4...); guard raw.count % 2 == 0 else { throw CraftVectorError("\"interpolate\" has a stop without a value") }
            guard let kind = raw[0] as? [Any], let curve = kind.first as? String else { throw CraftVectorError("\"interpolate\" names no curve") }
            let base: Double
            switch curve {
            case "linear": base = 1
            case "exponential": base = CraftStyleValue(json: kind.count > 1 ? kind[1] : nil).number ?? 1
            default: throw CraftVectorError("\"\(curve)\" interpolation is not supported")
            }
            return interpolate(try compile(raw[1]), try stops(raw, from: 2), base: base)
        case "concat": let values = try arguments(); return { context in .string(values.map { $0(context).text }.joined()) }
        case "format": // Its styling options are not drawn; its text is.
            let values = try raw.filter { !($0 is [String: Any]) }.map(compile); return { context in .string(values.map { $0(context).text }.joined()) }
        case "upcase": try need(1...); let value = try compile(raw[0]); return { .string(value($0).text.uppercased()) }
        case "downcase": try need(1...); let value = try compile(raw[0]); return { .string(value($0).text.lowercased()) }
        case "to-string": try need(1...); let value = try compile(raw[0]); return { .string(value($0).text) }
        case "to-boolean":
            try need(1...); let value = try compile(raw[0])
            return { context in switch value(context) { case .null: return .bool(false); case .bool(let v): return .bool(v); case .number(let v): return .bool(v != 0); case .string(let v): return .bool(!v.isEmpty); default: return .bool(true) } }
        case "to-number":
            let values = try arguments()
            return { context in
                for value in values { switch value(context) { case .number(let v): return .number(v); case .bool(let v): return .number(v ? 1 : 0); case .string(let v): if let number = Double(v), number.isFinite { return .number(number) }; default: continue } }
                return .null
            }
        case "to-color", "string", "number", "boolean", "array":
            // An assertion takes the first argument of its type; what is no such value is no value.
            let values = try arguments()
            return { context in
                for value in values {
                    let result = value(context)
                    switch (name, result) {
                    case ("string", .string), ("number", .number), ("boolean", .bool), ("array", .array): return result
                    case ("to-color", _): if let color = result.color { return .color(color) }
                    default: continue
                    }
                }
                return .null
            }
        case "rgb", "rgba":
            try need(3...); let values = try arguments()
            return { context in
                let parts = values.compactMap { $0(context).number }
                guard parts.count == values.count else { return .null }
                func unit(_ value: Double) -> Double { min(1, max(0, value / 255)) }
                return .color(CraftStyleColor(red: unit(parts[0]), green: unit(parts[1]), blue: unit(parts[2]), alpha: parts.count > 3 ? min(1, max(0, parts[3])) : 1))
            }
        case "length": try need(1...); let value = try compile(raw[0]); return { context in switch value(context) { case .string(let v): return .number(Double(v.count)); case .array(let v): return .number(Double(v.count)); default: return .null } }
        case "at": try need(2...); let index = try compile(raw[0]), list = try compile(raw[1]); return { context in guard case .array(let values) = list(context), let at = index(context).number, at >= 0, at < Double(values.count) else { return .null }; return values[Int(at)] }
        case "+", "*", "min", "max", "-", "/", "%", "^", "abs", "floor", "ceil", "round", "sqrt":
            try need(1...); let values = try arguments()
            return { context in
                let n = values.compactMap { $0(context).number }
                guard n.count == values.count else { return .null }
                let result: Double
                switch name {
                case "+": result = n.reduce(0, +)
                case "*": result = n.reduce(1, *)
                case "min": result = n.min()!
                case "max": result = n.max()!
                case "-": result = n.count == 1 ? -n[0] : n[0] - n[1]
                case "abs": result = abs(n[0])
                case "floor": result = n[0].rounded(.down)
                case "ceil": result = n[0].rounded(.up)
                case "round": result = n[0].rounded()
                case "sqrt": result = n[0].squareRoot()
                default:
                    guard n.count > 1 else { return .null }
                    result = name == "/" ? n[0] / n[1] : name == "%" ? n[0].truncatingRemainder(dividingBy: n[1]) : pow(n[0], n[1])
                }
                return result.isFinite ? .number(result) : .null
            }
        default: throw CraftVectorError("the expression \"\(name)\" is not supported")
        }
    }

    private static func compare(_ name: String, _ left: CraftStyleValue, _ right: CraftStyleValue) -> Bool {
        if name == "==" { return left == right }
        if name == "!=" { return left != right }
        func ordered<T: Comparable>(_ a: T, _ b: T) -> Bool { name == "<" ? a < b : name == "<=" ? a <= b : name == ">" ? a > b : a >= b }
        if let a = left.number, let b = right.number { return ordered(a, b) }
        if let a = left.string, let b = right.string { return ordered(a, b) }
        return false
    }

    private static func stops(_ raw: [Any], from start: Int) throws -> [(Double, Read)] {
        var stops: [(Double, Read)] = []
        for index in stride(from: start, to: raw.count - 1, by: 2) {
            guard let at = CraftStyleValue(json: raw[index]).number, stops.last.map({ $0.0 < at }) ?? true else { throw CraftVectorError("stops must be numbers in ascending order") }
            stops.append((at, try compile(raw[index + 1])))
        }
        return stops
    }

    private static func interpolate(_ input: @escaping Read, _ stops: [(Double, Read)], base: Double) -> Read {
        { context in
            guard let first = stops.first, let last = stops.last else { return .null }
            guard let value = input(context).number, value > first.0 else { return first.1(context) }
            guard value < last.0, let upper = stops.firstIndex(where: { $0.0 > value }) else { return last.1(context) }
            let (low, a) = stops[upper - 1], (high, b) = stops[upper]
            let t = base == 1 ? (value - low) / (high - low) : (pow(base, value - low) - 1) / (pow(base, high - low) - 1)
            return mix(a(context), b(context), t)
        }
    }

    private static func mix(_ a: CraftStyleValue, _ b: CraftStyleValue, _ t: Double) -> CraftStyleValue {
        if let x = a.number, let y = b.number { return .number(x + (y - x) * t) }
        if case .array(let x) = a, case .array(let y) = b, x.count == y.count { return .array(zip(x, y).map { mix($0, $1, t) }) }
        if let x = a.color, let y = b.color { return .color(x.mixed(with: y, at: t)) }
        return a
    }

    /// The older `{ "base": 1.4, "stops": [[z, value], ...] }`, by zoom or by one `property`.
    private static func function(_ object: [String: Any]) throws -> Read {
        guard let pairs = object["stops"] as? [[Any]], !pairs.isEmpty, pairs.allSatisfy({ $0.count == 2 }) else { throw CraftVectorError("a value is neither an expression nor a function") }
        let property = object["property"] as? String
        let input: Read = property.map { key in { $0.feature?.properties[key] ?? .null } } ?? { .number($0.zoom) }
        let fallback = CraftStyleValue(json: object["default"]), base = CraftStyleValue(json: object["base"]).number ?? 1
        let outputs = pairs.map { CraftStyleValue(json: $0[1]) }
        if property != nil, object["type"] as? String == "categorical" || !pairs.allSatisfy({ CraftStyleValue(json: $0[0]).number != nil }) {
            let inputs = pairs.map { CraftStyleValue(json: $0[0]) }
            return { context in inputs.firstIndex(of: input(context)).map { outputs[$0] } ?? fallback }
        }
        let stops = try stops(pairs.flatMap { $0 }, from: 0).enumerated().map { index, stop in (stop.0, { _ in outputs[index] } as Read) }
        let smooth = object["type"] as? String != "interval" && outputs.allSatisfy { if $0.color != nil || $0.number != nil { return true }; if case .array(let v) = $0 { return v.allSatisfy { $0.number != nil } }; return false }
        if smooth { return interpolate(input, stops, base: base) }
        return { context in
            guard let value = input(context).number else { return fallback }
            return (stops.last { $0.0 <= value } ?? stops[0]).1(context)
        }
    }

    private static func isExpression(_ json: Any) -> Bool {
        guard let list = json as? [Any], let name = list.first as? String else { return true }
        switch name {
        case "has": return list.count >= 2 && !["$id", "$type"].contains(list[1] as? String ?? "")
        case "in": return list.count == 3 && (!(list[1] is String) || list[2] is [Any])
        case "!in", "!has", "none": return false
        case "==", "!=", ">", ">=", "<", "<=": return list.count != 3 || list[1] is [Any] || list[2] is [Any]
        case "any", "all": return list.dropFirst().allSatisfy { $0 is Bool || isExpression($0) }
        default: return true
        }
    }

    private static func legacyFilter(_ json: Any) throws -> Read {
        guard let list = json as? [Any], let name = list.first as? String else { let value = CraftStyleValue(json: json); return { _ in value } }
        if ["any", "all", "none"].contains(name) {
            let parts = try list.dropFirst().map { try CraftStyleExpression(filter: $0).read }
            return { context in name == "all" ? .bool(parts.allSatisfy { $0(context).truth }) : .bool(parts.contains { $0(context).truth } == (name == "any")) }
        }
        guard list.count > 1, let key = list[1] as? String else { throw CraftVectorError("the filter \"\(name)\" names no property") }
        let input: Read = key == "$type" ? try compile(["geometry-type"]) : key == "$id" ? try compile(["id"]) : { $0.feature?.properties[key] ?? .null }
        let values = list.dropFirst(2).map { CraftStyleValue(json: $0) }
        switch name {
        case "has": return { .bool(input($0) != .null) }
        case "!has": return { .bool(input($0) == .null) }
        case "in": return { .bool(values.contains(input($0))) }
        case "!in": return { .bool(!values.contains(input($0))) }
        case "==", "!=", ">", ">=", "<", "<=":
            guard let value = values.first else { throw CraftVectorError("the filter \"\(name)\" has no value") }
            return { .bool(compare(name, input($0), value)) }
        default: throw CraftVectorError("the filter \"\(name)\" is not supported")
        }
    }
}

// MARK: Styles

struct CraftVectorSource: Equatable {
    var url: String?
    var tiles: [String] = []
    var minzoom = 0
    var maxzoom = 22
    var attribution = ""
    /// A TileJSON's fields, under what the style says itself.
    mutating func read(_ json: [String: Any]) {
        if tiles.isEmpty { tiles = (json["tiles"] as? [Any] ?? []).compactMap { $0 as? String } }
        if let value = CraftStyleValue(json: json["minzoom"]).number { minzoom = Int(min(24, max(0, value))) }
        if let value = CraftStyleValue(json: json["maxzoom"]).number { maxzoom = Int(min(24, max(0, value))) }
        if attribution.isEmpty, let credit = json["attribution"] as? String { attribution = Self.plainText(credit) }
    }
    /// A TileJSON's credit is HTML; the label on the map is text.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        for (entity, character) in [("&copy;", "©"), ("&nbsp;", " "), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")] { text = text.replacingOccurrences(of: entity, with: character) }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

final class CraftVectorStyle {
    struct Layer {
        let id: String, type: String, source: String, sourceLayer: String
        let minzoom: Double, maxzoom: Double
        let filter: CraftStyleExpression?
        let values: [String: CraftStyleExpression]
        func number(_ name: String, _ context: CraftStyleContext, _ fallback: Double) -> Double { values[name]?.read(context).number ?? fallback }
        func text(_ name: String, _ context: CraftStyleContext) -> String? { values[name]?.read(context).string }
        func color(_ name: String, _ context: CraftStyleContext, _ fallback: String = "#000000") -> CraftStyleColor { values[name]?.read(context).color ?? CraftStyleColor(css: fallback)! }
        func numbers(_ name: String, _ context: CraftStyleContext) -> [Double] { if case .array(let list)? = values[name]?.read(context) { return list.compactMap(\.number) }; return [] }
    }
    private(set) var sources: [String: CraftVectorSource] = [:]
    let layers: [Layer]
    /// What the style asks for that is not drawn, one line for each layer.
    let unsupported: [String]

    static let drawn: Set<String> = ["background", "fill", "fill-extrusion", "line", "circle", "symbol"]
    private static let read: Set<String> = [
        "visibility", "background-color", "background-opacity", "fill-color", "fill-opacity", "fill-outline-color", "fill-extrusion-color", "fill-extrusion-opacity",
        "line-color", "line-width", "line-opacity", "line-cap", "line-join", "line-dasharray", "circle-color", "circle-radius", "circle-opacity", "circle-stroke-color", "circle-stroke-width",
        "text-field", "text-size", "text-font", "text-color", "text-opacity", "text-halo-color", "text-halo-width", "text-max-width", "text-line-height", "text-letter-spacing", "text-transform",
        "text-anchor", "text-offset", "text-padding", "text-max-angle", "text-allow-overlap", "symbol-placement", "symbol-spacing", "symbol-sort-key",
    ]

    init(json: [String: Any]) throws {
        guard let layerList = json["layers"] as? [[String: Any]] else { throw CraftVectorError("The style has no layers") }
        for (name, raw) in json["sources"] as? [String: [String: Any]] ?? [:] where raw["type"] as? String == "vector" {
            var source = CraftVectorSource(); source.url = raw["url"] as? String; source.read(raw); sources[name] = source
        }
        var layers: [Layer] = [], unsupported: [String] = []
        for raw in layerList {
            let id = raw["id"] as? String ?? "", type = raw["type"] as? String ?? "", layout = raw["layout"] as? [String: Any] ?? [:], source = raw["source"] as? String ?? ""
            if layout["visibility"] as? String == "none" { continue }
            guard Self.drawn.contains(type) else { unsupported.append("layer \"\(id)\": a \(type) layer is not drawn"); continue }
            guard type == "background" || sources[source] != nil else { unsupported.append("layer \"\(id)\": its source is not a vector source"); continue }
            let properties = layout.merging(raw["paint"] as? [String: Any] ?? [:], uniquingKeysWith: { $1 })
            // A pattern stands in for the colour, so without it the layer would be the default black.
            if let pattern = properties.keys.first(where: { $0.hasSuffix("-pattern") }) { unsupported.append("layer \"\(id)\": \(pattern) is not drawn"); continue }
            if properties["icon-image"] != nil { unsupported.append("layer \"\(id)\": its icons are not drawn") }
            do {
                var values: [String: CraftStyleExpression] = [:]
                for (name, value) in properties where Self.read.contains(name) {
                    // A list of plain values (`text-font`, `line-dasharray`) is a value, not an operator and its arguments.
                    let plain = (value as? [Any]).map { list in name == "text-font" && list.allSatisfy { $0 is String } && !["get", "literal", "zoom"].contains(list.first as? String ?? "") } ?? false
                    values[name] = try CraftStyleExpression(plain ? ["literal", value] : name == "text-field" ? Self.tokens(value) : value)
                }
                layers.append(Layer(id: id, type: type, source: source, sourceLayer: raw["source-layer"] as? String ?? "",
                                    minzoom: CraftStyleValue(json: raw["minzoom"]).number ?? 0, maxzoom: CraftStyleValue(json: raw["maxzoom"]).number ?? 24,
                                    filter: try raw["filter"].map { try CraftStyleExpression(filter: $0) }, values: values))
            } catch let error as CraftVectorError { unsupported.append("layer \"\(id)\": \(error.message)") }
        }
        self.layers = layers; self.unsupported = unsupported
        wanted = layers.reduce(into: [:]) { if $1.type != "background" { $0[$1.source, default: []].insert($1.sourceLayer) } }
    }

    func updateSource(_ name: String, tileJSON: [String: Any]) { sources[name]?.read(tileJSON) }
    /// The sources its layers draw, and the tile layers each must decode.
    let wanted: [String: Set<String>]
    var attribution: String {
        var credits: [String] = []
        for name in wanted.keys.sorted() { if let credit = sources[name]?.attribution, !credit.isEmpty, !credits.contains(credit) { credits.append(credit) } }
        return credits.joined(separator: " · ")
    }

    /// The older `"{name} {ref}"` text, as an expression.
    private static func tokens(_ value: Any) -> Any {
        guard let text = value as? String, text.contains("{") else { return value }
        var parts: [Any] = ["concat"], rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            if open > rest.startIndex { parts.append(["literal", String(rest[..<open])]) }
            parts.append(["to-string", ["get", String(rest[rest.index(after: open)..<close])]])
            rest = rest[rest.index(after: close)...]
        }
        if !rest.isEmpty { parts.append(["literal", String(rest)]) }
        return parts
    }

    /// Plain fills and lines for the OpenMapTiles schema, as the Android host draws `vectorTiles` without `layers`.
    static func openMapTilesLayers(dark: Bool) -> [[String: Any]] {
        func layer(_ id: String, _ type: String, _ sourceLayer: String, _ paint: [String: Any], filter: [Any]? = nil, minzoom: Int? = nil) -> [String: Any] {
            var layer: [String: Any] = ["id": id, "type": type, "source": "vector", "source-layer": sourceLayer, "paint": paint]
            layer["filter"] = filter; layer["minzoom"] = minzoom
            return layer
        }
        return [
            ["id": "background", "type": "background", "paint": ["background-color": dark ? "#1d1f21" : "#f2efe9"]],
            layer("landcover", "fill", "landcover", ["fill-color": dark ? "#25322a" : "#d8e8c8", "fill-opacity": 0.6]),
            layer("park", "fill", "park", ["fill-color": dark ? "#25322a" : "#d8e8c8", "fill-opacity": 0.7]),
            layer("water", "fill", "water", ["fill-color": dark ? "#1f3446" : "#a0c8f0"]),
            layer("waterway", "line", "waterway", ["line-color": dark ? "#1f3446" : "#a0c8f0", "line-width": 1.2]),
            layer("building", "fill", "building", ["fill-color": dark ? "#2c2c2e" : "#ddd6cf"], minzoom: 13),
            layer("boundary", "line", "boundary", ["line-color": dark ? "#5b5a66" : "#9e9cab", "line-dasharray": [3, 2], "line-width": 1], filter: ["<=", ["get", "admin_level"], 4]),
            layer("road", "line", "transportation", ["line-color": dark ? "#4a4a4c" : "#ffffff", "line-width": ["interpolate", ["exponential", 1.5], ["zoom"], 5, 0.4, 12, 1.5, 18, 14] as [Any]],
                  filter: ["match", ["get", "class"], ["motorway", "trunk", "primary", "secondary", "tertiary", "minor", "service"], true, false]),
        ]
    }
}

// MARK: Drawing

/// Which tile of a source covers a map tile, and what part of it: past the source's `maxzoom` a tile is drawn
/// from the part of its ancestor that covers it.
struct CraftVectorTileAddress: Hashable {
    let z: Int, x: Int, y: Int
    let scale: Double, offsetX: Double, offsetY: Double
    init?(z: Int, x: Int, y: Int, source: CraftVectorSource) {
        guard z >= source.minzoom, z >= 0, z <= 30 else { return nil }
        let up = max(0, z - source.maxzoom), side = 1 << up
        self.z = z - up; self.x = x >> up; self.y = y >> up
        scale = Double(side); offsetX = Double(x - (x >> up) << up); offsetY = Double(y - (y >> up) << up)
    }
}

struct CraftVectorRenderer {
    /// The tile size to ask MapKit for, in the pixels of the screen it is on. With it MapKit wants tile z from zoom z
    /// up to z + 1, as a style does, and shows it 512 points wide at first and 1024 at last. A size twice too small gets
    /// tiles one zoom deeper with every label shrunk, and one twice too large the opposite.
    static func tileSize(screenScale: Double) -> Double { screenScale > 0 && screenScale < 1.5 ? 512 : 1024 }
    /// A tile is drawn for the middle of that, 512 times the square root of 2, so its labels are never far off their size.
    static let middle = 724.0
    let style: CraftVectorStyle
    var size = CraftVectorRenderer.middle

    /// Draws one tile. `tiles` holds each source's decoded tile and its place; a source without one draws nothing.
    /// `least`: the overlay's tile size. MapKit does not stretch a picture with fewer pixels, but leaves the rest of the tile blank.
    func image(z: Int, tiles: [String: (CraftVectorTile, CraftVectorTileAddress)], scale: Double, least: Double = 0) -> CGImage? {
        let pixels = Int(max(least, size * min(4, max(1, scale))).rounded())
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Points, with y down as in a tile.
        context.translateBy(x: 0, y: CGFloat(pixels)); context.scaleBy(x: CGFloat(Double(pixels) / size), y: -CGFloat(Double(pixels) / size))
        let zoom = Double(z) + 0.5, base = CraftStyleContext(zoom: zoom, feature: nil)
        let visible = style.layers.filter { zoom >= $0.minzoom && zoom < $0.maxzoom }
        // The topmost labels are placed first, so a town's name wins its place from a street's; all are drawn in order.
        var placed = CraftLabelPlacer(bounds: CGRect(x: 0, y: 0, width: size, height: size)), labels: [Int: [CraftPlacedLabel]] = [:]
        for index in visible.indices.reversed() where visible[index].type == "symbol" {
            let layer = visible[index]
            labels[index] = placed.place(features(layer, tiles, base), layer: layer, context: base)
        }
        for (index, layer) in visible.enumerated() {
            switch layer.type {
            case "background":
                context.setFillColor(layer.color("background-color", base).faded(layer.number("background-opacity", base, 1)))
                context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            case "symbol": for label in labels[index] ?? [] { label.draw(context) }
            default: for (feature, parts) in features(layer, tiles, base) { draw(layer, feature, parts, context) }
            }
        }
        return context.makeImage()
    }

    /// A layer's features that pass its filter, with their parts in points.
    private func features(_ layer: CraftVectorStyle.Layer, _ tiles: [String: (CraftVectorTile, CraftVectorTileAddress)], _ base: CraftStyleContext) -> [(CraftStyleContext, [[CGPoint]])] {
        guard let (tile, address) = tiles[layer.source] else { return [] }
        let bounds = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: -64, dy: -64)
        return (tile.layers[layer.sourceLayer] ?? []).compactMap { feature in
            var context = base; context.feature = feature
            if let filter = layer.filter, !filter.read(context).truth { return nil }
            let parts = feature.parts.map { $0.map { CGPoint(x: (Double($0.x) * address.scale - address.offsetX) * size, y: (Double($0.y) * address.scale - address.offsetY) * size) } }
            // An ancestor tile holds a wide area; only what reaches this one is worth drawing.
            if address.scale > 1, !parts.contains(where: { part in Self.box(part).intersects(bounds) }) { return nil }
            return (context, parts)
        }
    }
    private static func box(_ points: [CGPoint]) -> CGRect {
        guard var low = points.first else { return .null }
        var high = low
        for point in points { low.x = min(low.x, point.x); low.y = min(low.y, point.y); high.x = max(high.x, point.x); high.y = max(high.y, point.y) }
        // Never empty: a level line has no height but does cross a tile.
        return CGRect(x: low.x, y: low.y, width: max(0.01, high.x - low.x), height: max(0.01, high.y - low.y))
    }

    private func draw(_ layer: CraftVectorStyle.Layer, _ feature: CraftStyleContext, _ parts: [[CGPoint]], _ context: CGContext) {
        guard let kind = feature.feature?.kind else { return }
        switch layer.type {
        case "fill", "fill-extrusion":
            guard kind == .polygon else { return }
            // Buildings are drawn as their footprint: the map is flat.
            let opacity = layer.number("\(layer.type)-opacity", feature, 1)
            for part in parts where part.count > 2 { context.addLines(between: part); context.closePath() }
            let outline = layer.type == "fill" ? layer.values["fill-outline-color"]?.read(feature).color : nil
            context.setFillColor(layer.color("\(layer.type)-color", feature).faded(opacity))
            if let outline { context.setStrokeColor(outline.faded(opacity)); context.setLineWidth(1); context.setLineDash(phase: 0, lengths: []); context.drawPath(using: .fillStroke) }
            else { context.fillPath() }
        case "line":
            guard kind != .point else { return }
            let width = layer.number("line-width", feature, 1), opacity = layer.number("line-opacity", feature, 1)
            guard width > 0, opacity > 0 else { return }
            context.setStrokeColor(layer.color("line-color", feature).faded(opacity)); context.setLineWidth(CGFloat(width))
            switch layer.text("line-cap", feature) { case "round": context.setLineCap(.round); case "square": context.setLineCap(.square); default: context.setLineCap(.butt) }
            switch layer.text("line-join", feature) { case "round": context.setLineJoin(.round); case "bevel": context.setLineJoin(.bevel); default: context.setLineJoin(.miter) }
            let dashes = layer.numbers("line-dasharray", feature).map { CGFloat(max(0, $0) * width) }
            context.setLineDash(phase: 0, lengths: dashes.contains { $0 > 0 } ? dashes : [])
            for part in parts where part.count > 1 { context.addLines(between: part) }
            context.strokePath()
        case "circle":
            let radius = layer.number("circle-radius", feature, 5), opacity = layer.number("circle-opacity", feature, 1), stroke = layer.number("circle-stroke-width", feature, 0)
            guard radius > 0 else { return }
            for point in parts.joined() {
                let circle = CGRect(x: Double(point.x) - radius, y: Double(point.y) - radius, width: radius * 2, height: radius * 2)
                context.setFillColor(layer.color("circle-color", feature).faded(opacity)); context.fillEllipse(in: circle)
                if stroke > 0 { context.setLineDash(phase: 0, lengths: []); context.setLineWidth(CGFloat(stroke)); context.setStrokeColor(layer.color("circle-stroke-color", feature).faded(opacity)); context.strokeEllipse(in: circle.insetBy(dx: -stroke / 2, dy: -stroke / 2)) }
            }
        default: return
        }
    }

    static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

// MARK: Labels

struct CraftPlacedLabel {
    struct Glyphs { let line: CTLine; let transform: CGAffineTransform }
    let text: String
    let anchor: CGPoint
    let pieces: [Glyphs]
    let boxes: [CGRect]
    let color: CGColor, halo: CGColor
    let haloWidth: CGFloat

    func draw(_ context: CGContext) {
        context.saveGState(); defer { context.restoreGState() }
        // Every halo first: a letter's halo must not cover the letter before it.
        if haloWidth > 0, halo.alpha > 0 {
            context.setTextDrawingMode(.stroke); context.setStrokeColor(halo); context.setLineWidth(haloWidth * 2); context.setLineJoin(.round); context.setLineDash(phase: 0, lengths: [])
            for piece in pieces { show(piece, context) }
        }
        context.setTextDrawingMode(.fill); context.setFillColor(color)
        for piece in pieces { show(piece, context) }
    }
    private func show(_ piece: Glyphs, _ context: CGContext) {
        context.saveGState(); context.concatenate(piece.transform)
        // The tile's y runs down; text's runs up.
        context.scaleBy(x: 1, y: -1); context.textMatrix = .identity; context.textPosition = .zero
        CTLineDraw(piece.line, context)
        context.restoreGState()
    }
}

/// Puts labels where they do not cover one another. A tile is an image of its own, so a label stays inside the one
/// that holds its point: near an edge it is moved in rather than cut in two.
struct CraftLabelPlacer {
    let bounds: CGRect
    private var taken: [CGRect] = []
    init(bounds: CGRect) { self.bounds = bounds }

    mutating func place(_ features: [(CraftStyleContext, [[CGPoint]])], layer: CraftVectorStyle.Layer, context: CraftStyleContext) -> [CraftPlacedLabel] {
        let sorted = features.enumerated().map { ($0.offset, layer.number("symbol-sort-key", $0.element.0, 0), $0.element) }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }
        var labels: [CraftPlacedLabel] = []
        for (_, _, (feature, parts)) in sorted {
            guard var text = layer.values["text-field"]?.read(feature).text.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, text.count <= 200 else { continue }
            switch layer.text("text-transform", feature) { case "uppercase": text = text.uppercased(); case "lowercase": text = text.lowercased(); default: break }
            let size = min(96, layer.number("text-size", feature, 16))
            guard size > 0 else { continue }
            let typeset = Typeset(font: Self.font(layer, feature, size), kern: layer.number("text-letter-spacing", feature, 0) * size)
            let overlap = layer.values["text-allow-overlap"]?.read(feature).truth ?? false, padding = layer.number("text-padding", feature, 2)
            let along = ["line", "line-center"].contains(layer.text("symbol-placement", context) ?? "point"), spacing = max(1, layer.number("symbol-spacing", context, 250))
            let opacity = layer.number("text-opacity", feature, 1)
            for part in parts {
                let candidates = along ? self.along(part, text, typeset, size, spacing, layer.number("text-max-angle", feature, 45)) : [self.at(part, text, typeset, size, layer, feature)].compactMap { $0 }
                for (anchor, pieces, boxes) in candidates {
                    let padded = boxes.map { $0.insetBy(dx: -padding, dy: -padding) }
                    // One street is many lines in a tile: its name once in a while, not on each.
                    if along, labels.contains(where: { $0.text == text && hypot($0.anchor.x - anchor.x, $0.anchor.y - anchor.y) < spacing / 2 }) { continue }
                    guard overlap || !padded.contains(where: { box in taken.contains { $0.intersects(box) } }) else { continue }
                    taken += padded
                    labels.append(CraftPlacedLabel(text: text, anchor: anchor, pieces: pieces, boxes: boxes, color: layer.color("text-color", feature).faded(opacity),
                                                   halo: layer.color("text-halo-color", feature, "transparent").faded(opacity), haloWidth: CGFloat(max(0, layer.number("text-halo-width", feature, 0)))))
                }
            }
        }
        return labels
    }

    private typealias Candidate = (CGPoint, [CraftPlacedLabel.Glyphs], [CGRect])

    struct Typeset {
        let font: CTFont, kern: Double
        func line(_ text: String) -> CTLine {
            // The colour comes from the context, which draws the halo and the letters with one line.
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTKernAttributeName as String): kern,
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
            ]) as CFAttributedString)
        }
        func width(_ line: CTLine) -> Double { max(0, CTLineGetTypographicBounds(line, nil, nil, nil) - kern) }
    }

    /// The system font in the weight and slant the style's font names: it has every script, and the style's own
    /// glyph files hold no shaping.
    private static func font(_ layer: CraftVectorStyle.Layer, _ feature: CraftStyleContext, _ size: Double) -> CTFont {
        var name = ""
        if case .array(let names)? = layer.values["text-font"]?.read(feature) { name = names.first?.text.lowercased() ?? "" }
        let weight = name.contains("semibold") || name.contains("demi") ? 0.3 : name.contains("bold") || name.contains("black") ? 0.4 : name.contains("medium") ? 0.23 : name.contains("light") ? -0.4 : 0
        let system = CTFontCreateUIFontForLanguage(.system, CGFloat(size), nil) ?? CTFontCreateWithName("Helvetica" as CFString, CGFloat(size), nil)
        guard weight != 0 || name.contains("italic") || name.contains("oblique") else { return system }
        var traits: [CFString: Any] = [kCTFontWeightTrait: weight]
        if name.contains("italic") || name.contains("oblique") { traits[kCTFontSymbolicTrait] = CTFontSymbolicTraits.traitItalic.rawValue; traits[kCTFontSlantTrait] = 0.07 }
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(system), [kCTFontTraitsAttribute: traits] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, CGFloat(size), nil)
    }

    /// A label on a point, wrapped to `text-max-width`.
    private func at(_ part: [CGPoint], _ text: String, _ typeset: Typeset, _ size: Double, _ layer: CraftVectorStyle.Layer, _ feature: CraftStyleContext) -> Candidate? {
        guard let point = part.first, bounds.contains(point) else { return nil }
        let limit = layer.number("text-max-width", feature, 10) * size, leading = layer.number("text-line-height", feature, 1.2) * size
        var rows: [String] = []
        for paragraph in text.split(separator: "\n") {
            var row = ""
            for word in paragraph.split(separator: " ") {
                let longer = row.isEmpty ? String(word) : "\(row) \(word)"
                if !row.isEmpty, typeset.width(typeset.line(longer)) > limit { rows.append(row); row = String(word) } else { row = longer }
            }
            if !row.isEmpty { rows.append(row) }
        }
        let lines = rows.map { row -> (CTLine, Double) in let line = typeset.line(row); return (line, typeset.width(line)) }
        guard let width = lines.map(\.1).max(), width > 0, width <= Double(bounds.width) else { return nil }
        let height = leading * Double(lines.count), anchor = layer.text("text-anchor", feature) ?? "center", offset = layer.numbers("text-offset", feature)
        var x = Double(point.x) - width / 2 + (offset.first ?? 0) * size, y = Double(point.y) - height / 2 + (offset.count > 1 ? offset[1] : 0) * size
        if anchor.contains("left") { x += width / 2 } else if anchor.contains("right") { x -= width / 2 }
        if anchor.contains("top") { y += height / 2 } else if anchor.contains("bottom") { y -= height / 2 }
        let edge = 3.0
        x = max(edge, min(Double(bounds.maxX) - edge - width, x)); y = max(edge, min(Double(bounds.maxY) - edge - height, y))
        let ascent = Double(CTFontGetAscent(typeset.font)), descent = Double(CTFontGetDescent(typeset.font))
        let pieces = lines.enumerated().map { index, line in
            CraftPlacedLabel.Glyphs(line: line.0, transform: CGAffineTransform(translationX: x + (width - line.1) / 2, y: y + leading * (Double(index) + 0.5) + (ascent - descent) / 2))
        }
        return (point, pieces, [CGRect(x: x, y: y, width: width, height: height)])
    }

    /// Labels along a line, each letter turned to follow it, every `spacing` points. None where the line is too short,
    /// bends more than `maxAngle` between letters, or leaves the tile.
    private func along(_ line: [CGPoint], _ text: String, _ typeset: Typeset, _ size: Double, _ spacing: Double, _ maxAngle: Double) -> [Candidate] {
        guard line.count > 1 else { return [] }
        var lengths = [0.0]
        for index in 1..<line.count { lengths.append(lengths[index - 1] + Double(hypot(line[index].x - line[index - 1].x, line[index].y - line[index - 1].y))) }
        let letters = text.map { character -> (CTLine, Double) in let glyph = typeset.line(String(character)); return (glyph, CTLineGetTypographicBounds(glyph, nil, nil, nil)) }
        // A script whose letters join or reorder cannot be set letter by letter.
        guard let total = lengths.last, !text.unicodeScalars.contains(where: { (0x0590...0x109F).contains($0.value) || (0x1780...0x17FF).contains($0.value) }) else { return [] }
        let width = letters.reduce(0) { $0 + $1.1 }
        guard width > 0, total >= width + size else { return [] }
        func position(_ distance: Double) -> (CGPoint, Double) {
            let index = max(1, min(line.count - 1, lengths.firstIndex { $0 >= distance } ?? line.count - 1)), a = line[index - 1], b = line[index]
            let part = lengths[index] - lengths[index - 1], t = part > 0 ? CGFloat((distance - lengths[index - 1]) / part) : 0
            return (CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), atan2(Double(b.y - a.y), Double(b.x - a.x)))
        }
        let count = max(1, Int(total / spacing)), step = total / Double(count), drop = Double(CTFontGetXHeight(typeset.font)) / 2
        return (0..<count).compactMap { index in
            let middle = step * (Double(index) + 0.5), start = middle - width / 2
            guard start >= 0, start + width <= total else { return nil }
            // Read left to right: a line that runs the other way is followed from its other end.
            let from = position(start).0, to = position(start + width).0, reversed = to.x < from.x
            var pieces: [CraftPlacedLabel.Glyphs] = [], boxes: [CGRect] = [], travelled = 0.0, previous: Double?
            for (glyph, advance) in letters {
                let distance = travelled + advance / 2
                var (point, angle) = position(reversed ? start + width - distance : start + distance)
                if reversed { angle += .pi }
                // A bend can turn the end of a name upside down though each letter turns only a little.
                if cos(angle) < -0.1 { return nil }
                if let previous, abs(remainder(angle - previous, 2 * .pi)) > maxAngle * .pi / 180 { return nil }
                previous = angle; travelled += advance
                let box = CGRect(x: Double(point.x) - size / 2, y: Double(point.y) - size / 2, width: size, height: size)
                guard bounds.contains(box) else { return nil }
                boxes.append(box)
                pieces.append(.init(line: glyph, transform: CGAffineTransform(translationX: point.x, y: point.y).rotated(by: CGFloat(angle)).translatedBy(x: -CGFloat(advance / 2), y: CGFloat(drop))))
            }
            return (position(middle).0, pieces, boxes)
        }
    }
}
#endif
