import AppKit
import SwiftUI
#if CRAFT_MEDIA
import AVKit
#endif
import Darwin
import ImageIO

protocol CraftMacImageTransport: AnyObject {
    func cleanupRedirectState(for taskIdentifier: Int)
}

private func craftImageTransport(_ network: AnyObject?) -> CraftMacImageTransport? {
    network as? CraftMacImageTransport
}

enum CraftMacImageCache {
    final class TaskId: @unchecked Sendable { var value = 0 }
    static let maxBytes = 16 * 1024 * 1024
    static let decodeQueue = DispatchQueue(label: "craft.mac.image.decode", qos: .userInitiated, attributes: .concurrent)
    static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 64 * 1024 * 1024
        cache.countLimit = 256
        return cache
    }()

    static func decode(_ data: Data, maxPixelSize: Int = 2048) -> (NSImage, Int)? {
        guard !data.isEmpty, data.count <= maxBytes else { return nil }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            if let vector = NSImage(data: data), vector.size.width > 0, vector.size.height > 0 {
                return (vector, max(1, data.count))
            }
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize),
        ]
        let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        guard let cgImage else {
            if let vector = NSImage(data: data), vector.size.width > 0, vector.size.height > 0 {
                return (vector, max(1, data.count))
            }
            return nil
        }
        let size = NSSize(width: cgImage.width, height: cgImage.height)
        let image = NSImage(cgImage: cgImage, size: size)
        let cost = max(1, cgImage.bytesPerRow * cgImage.height)
        return (image, cost)
    }
}

enum CraftMacColor {
    static var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
    static func parse(_ value: Any?, fallback: NSColor = .labelColor) -> NSColor {
        guard let text = value as? String else { return fallback }
        if text == "transparent" { return .clear }
        let named: [String: NSColor] = ["label": .labelColor, "secondaryLabel": .secondaryLabelColor, "separator": .separatorColor,
            "controlBackground": .controlBackgroundColor, "windowBackground": .windowBackgroundColor, "textBackground": .textBackgroundColor,
            "accent": .controlAccentColor, "white": .white, "black": .black]
        if let color = named[text] { return color }
        let hex = text.replacingOccurrences(of: "#", with: "")
        if let n = UInt64(hex, radix: 16), hex.count == 6 || hex.count == 8 {
            let rgb = hex.count == 8 ? n >> 8 : n
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255,
                           alpha: hex.count == 8 ? CGFloat(n & 255) / 255 : 1)
        }
        return css(text) ?? fallback
    }

    /// The CSS spellings the iOS host's `UIColor(css:)` reads, for what a drawing or a style writes by hand:
    /// `#rgb`/`#rgba`, `rgb()`/`rgba()`, `color(display-p3 r g b / a)` and the basic names.
    static func css(_ value: String) -> NSColor? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("#"), [4, 5].contains(text.count), let n = UInt64(text.dropFirst().map { "\($0)\($0)" }.joined(), radix: 16) {
            let alpha = text.count == 5
            let rgb = alpha ? n >> 8 : n
            return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: alpha ? CGFloat(n & 255) / 255 : 1)
        }
        func channel(_ part: Substring, scale: CGFloat) -> CGFloat? {
            let value = part.hasSuffix("%") ? Double(part.dropLast()).map { CGFloat($0) / 100 } : Double(part).map { CGFloat($0) / scale }
            return value.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        }
        if text.hasPrefix("color("), text.hasSuffix(")") {
            let parts = text.dropFirst(6).dropLast().split(whereSeparator: { $0 == " " || $0 == "," || $0 == "/" })
            guard parts.count == 4 || parts.count == 5, parts[0] == "display-p3",
                  let r = channel(parts[1], scale: 1), let g = channel(parts[2], scale: 1), let b = channel(parts[3], scale: 1) else { return nil }
            return NSColor(displayP3Red: r, green: g, blue: b, alpha: parts.count == 5 ? channel(parts[4], scale: 1) ?? 1 : 1)
        }
        if text.hasPrefix("rgb"), let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")"), open < close {
            let parts = text[text.index(after: open)..<close].split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" })
            guard parts.count == 3 || parts.count == 4, let r = channel(parts[0], scale: 255), let g = channel(parts[1], scale: 255), let b = channel(parts[2], scale: 255) else { return nil }
            return NSColor(srgbRed: r, green: g, blue: b, alpha: parts.count == 4 ? channel(parts[3], scale: 1) ?? 1 : 1)
        }
        let named: [String: (CGFloat, CGFloat, CGFloat)] = ["red": (1, 0, 0), "green": (0, 0.5, 0), "blue": (0, 0, 1), "gray": (0.5, 0.5, 0.5), "grey": (0.5, 0.5, 0.5)]
        return named[text].map { NSColor(srgbRed: $0.0, green: $0.1, blue: $0.2, alpha: 1) }
    }

    static func rgbaComponents(of color: NSColor) -> (r: Int, g: Int, b: Int, a: Double) {
        let resolved = color.usingColorSpace(.sRGB) ?? color
        let r = Int((min(max(resolved.redComponent, 0), 1) * 255).rounded())
        let g = Int((min(max(resolved.greenComponent, 0), 1) * 255).rounded())
        let b = Int((min(max(resolved.blueComponent, 0), 1) * 255).rounded())
        let a = Double(min(max(resolved.alphaComponent, 0), 1))
        return (r, g, b, a)
    }

    static func hexString(of color: NSColor, includeAlpha: Bool = false) -> String {
        let (r, g, b, a) = rgbaComponents(of: color)
        if includeAlpha || a < 0.999 {
            let alphaByte = Int((a * 255).rounded())
            return String(format: "#%02x%02x%02x%02x", r, g, b, alphaByte)
        }
        return String(format: "#%02x%02x%02x", r, g, b)
    }
}

/// A DatePicker's values as the iOS host reads and writes them: `2026-10-12`, `07:30` (today), `2026-10-12T07:30`
/// (local), full ISO 8601, or milliseconds since 1970; and its change as `{ value, iso, timestamp }`.
enum CraftMacDates {
    static func text(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber, number.doubleValue.isFinite { return number.stringValue }
        return nil
    }
    private static func local(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current; formatter.dateFormat = format
        return formatter
    }
    static func date(_ value: Any?) -> Date? {
        if let number = craftNativeNumber(value) {
            let milliseconds = number.doubleValue
            return milliseconds.isFinite ? Date(timeIntervalSince1970: milliseconds / 1000) : nil
        }
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        for format in ["HH:mm", "HH:mm:ss"] {
            if let time = local(format).date(from: text) {
                let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: time)
                return Calendar.current.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: parts.second ?? 0, of: Date())
            }
        }
        for format in ["yyyy-MM-dd", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS"] {
            if let date = local(format).date(from: text) { return date }
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return date }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: text)
    }
    /// `mode`: `date`, `time` or `datetime`.
    static func event(_ date: Date, mode: String) -> [String: Any] {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return ["value": local(mode == "date" ? "yyyy-MM-dd" : mode == "time" ? "HH:mm" : "yyyy-MM-dd'T'HH:mm").string(from: date),
                "iso": iso.string(from: date), "timestamp": (date.timeIntervalSince1970 * 1000).rounded()]
    }
}

/// SF Symbols, one image per name and description. An image keeps what it rasterized, so views that
/// share one draw it once rather than each looking the glyph up in the catalog and rendering it again.
enum CraftMacSymbols {
    private struct Key: Hashable { let name: String, description: String? }
    private static var images: [Key: NSImage?] = [:]
    static func image(_ name: String, description: String? = nil) -> NSImage? {
        let key = Key(name: name, description: description)
        if let image = images[key] { return image }
        // Descriptions can carry changing text (a button's title), so the cache starts over rather than grow without end.
        if images.count >= 512 { images.removeAll(keepingCapacity: true) }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: description)
        images[key] = image
        return image
    }
}

/// The same C ABI used by Craft's mobile hosts. AppKit supplies text metrics;
/// Zig supplies flex sizing and justification, without a second layout rule.
enum CraftMacFlex {
    struct Item { var basis: Float; var grow: Float; var shrink: Float; var min: Float; var max: Float; var start: Float; var end: Float }
    typealias Function = @convention(c) (Float, Float, UInt32, UnsafeRawPointer, Int, UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Int32
    static let function: Function = {
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "craft_native_flex_row_justified") else { fatalError("Craft's shared native layout library is missing") }
        return unsafeBitCast(address, to: Function.self)
    }()
    static func layout(_ items: [Item], available: CGFloat, gap: CGFloat, justify: String) -> [(CGFloat, CGFloat)] {
        guard !items.isEmpty else { return [] }
        let code: UInt32 = ["flex-start": 0, "center": 1, "flex-end": 2, "space-between": 3, "space-around": 4, "space-evenly": 5][justify] ?? 0
        var widths = [Float](repeating: 0, count: items.count), positions = widths
        let status = items.withUnsafeBufferPointer { input in widths.withUnsafeMutableBufferPointer { output in positions.withUnsafeMutableBufferPointer { offsets in
            function(Float(available), Float(gap), code, UnsafeRawPointer(input.baseAddress!), items.count, UnsafeMutableRawPointer(output.baseAddress!), UnsafeMutableRawPointer(offsets.baseAddress!))
        } } }
        precondition(status == 0, "Shared native layout rejected finite dimensions")
        return zip(widths, positions).map { (CGFloat($0), CGFloat($1)) }
    }

    private struct LineItem { var basis: Float; var start: Float; var end: Float }
    typealias LineBreaks = @convention(c) (Float, Float, UInt32, UnsafeRawPointer, Int, UnsafeMutableRawPointer) -> Int32
    static let lineBreaks: LineBreaks = {
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "craft_native_flex_line_breaks") else { fatalError("Craft's shared native layout library is missing") }
        return unsafeBitCast(address, to: LineBreaks.self)
    }()
    typealias LineDistribution = @convention(c) (Float, Float, UInt32, UnsafeRawPointer, Int, UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Int32
    static let lineDistribution: LineDistribution = {
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "craft_native_flex_line_distribution") else { fatalError("Craft's shared native layout library is missing") }
        return unsafeBitCast(address, to: LineDistribution.self)
    }()
    /// The items of each line of a wrapping row.
    static func lines(_ items: [Item], available: CGFloat, gap: CGFloat) -> [Range<Int>] {
        guard !items.isEmpty else { return [] }
        let input = items.map { item -> LineItem in
            let capped = item.max.isNaN ? item.basis : Swift.min(item.basis, item.max)
            return LineItem(basis: item.min.isNaN ? capped : Swift.max(capped, item.min), start: item.start, end: item.end)
        }
        var ids = [Int32](repeating: 0, count: input.count)
        _ = input.withUnsafeBufferPointer { from in ids.withUnsafeMutableBufferPointer { to in
            lineBreaks(Float(available), Float(gap), 1, UnsafeRawPointer(from.baseAddress!), input.count, UnsafeMutableRawPointer(to.baseAddress!))
        } }
        var ranges: [Range<Int>] = []
        for index in ids.indices {
            if index == 0 || ids[index] != ids[index - 1] { ranges.append(index..<index + 1) }
            else { ranges[ranges.count - 1] = ranges[ranges.count - 1].lowerBound..<index + 1 }
        }
        return ranges
    }
    /// Where each line of a wrapping row starts, and how tall it is.
    static func distribute(_ heights: [CGFloat], available: CGFloat, gap: CGFloat, alignment: String) -> [(CGFloat, CGFloat)] {
        guard !heights.isEmpty else { return [] }
        let code: UInt32 = ["flex-start": 0, "center": 1, "flex-end": 2, "space-between": 3, "space-around": 4, "stretch": 5, "space-evenly": 6][alignment] ?? 0
        let input = heights.map(Float.init)
        var offsets = [Float](repeating: 0, count: input.count), sizes = offsets
        _ = input.withUnsafeBufferPointer { from in offsets.withUnsafeMutableBufferPointer { starts in sizes.withUnsafeMutableBufferPointer { ends in
            lineDistribution(Float(available), Float(gap), code, UnsafeRawPointer(from.baseAddress!), input.count, UnsafeMutableRawPointer(starts.baseAddress!), UnsafeMutableRawPointer(ends.baseAddress!))
        } } }
        return zip(offsets, sizes).map { (CGFloat($0), CGFloat($1)) }
    }
}

final class CraftMacScrollView: NSScrollView {
    var horizontalOnly = false

    override func scrollWheel(with event: NSEvent) {
        if horizontalOnly {
            let dx = abs(event.scrollingDeltaX)
            let dy = abs(event.scrollingDeltaY)
            if dy > dx && dy > 0.1 {
                nextResponder?.scrollWheel(with: event)
                return
            }
        }
        super.scrollWheel(with: event)
    }
}

/// Shared 2D weighted CSS Grid solver backed by `craft_native_grid_v2` in `libcraft-layout.a`.
enum CraftMacGrid {
    struct Track { var kind: UInt32; var value: Float; var minPx: Float; var maxPx: Float }
    struct Cell {
        var colStart: UInt32; var colEnd: UInt32; var colSpan: UInt32
        var rowStart: UInt32; var rowEnd: UInt32; var rowSpan: UInt32
        var intrinsicWidth: Float; var intrinsicHeight: Float
        var marginTop: Float; var marginRight: Float; var marginBottom: Float; var marginLeft: Float
        var justifySelf: UInt32; var alignSelf: UInt32
    }
    struct Container {
        var availableWidth: Float; var availableHeight: Float
        var paddingTop: Float; var paddingRight: Float; var paddingBottom: Float; var paddingLeft: Float
        var columnGap: Float; var rowGap: Float; var autoRowHeight: Float
        var justifyItems: UInt32; var alignItems: UInt32; var dense: UInt32
    }
    struct Frame { var x: Float; var y: Float; var width: Float; var height: Float }
    struct ContentSize { var width: Float; var height: Float }

    typealias Function = @convention(c) (
        UnsafeRawPointer,
        UnsafeRawPointer?, Int,
        UnsafeRawPointer?, Int,
        UnsafeRawPointer?, Int,
        UnsafeMutableRawPointer?,
        UnsafeMutableRawPointer
    ) -> Int32

    static let function: Function? = {
        guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "craft_native_grid_v2") else { return nil }
        return unsafeBitCast(address, to: Function.self)
    }()

    static func parseTracks(_ raw: Any?, fallbackCount: Int) -> [Track] {
        if let list = raw as? [[String: Any]], !list.isEmpty {
            return list.map { item in
                let kindStr = item["kind"] as? String ?? "fr"
                let kind: UInt32 = kindStr == "px" ? 1 : kindStr == "auto" ? 2 : 0
                let val = (item["value"] as? NSNumber)?.floatValue ?? 1
                let minPx = (item["min"] as? NSNumber)?.floatValue ?? 0
                let maxPx = (item["max"] as? NSNumber)?.floatValue ?? 0
                return Track(kind: kind, value: val, minPx: minPx, maxPx: maxPx)
            }
        }
        let count = max(1, fallbackCount)
        return (0..<count).map { _ in Track(kind: 0, value: 1, minPx: 0, maxPx: 0) }
    }

    static func layout(container: Container, colTracks: [Track], rowTracks: [Track], cells: [Cell]) -> ([CGRect], CGSize)? {
        guard let fn = function else { return nil }
        var c = container
        var outFrames = [Frame](repeating: Frame(x: 0, y: 0, width: 0, height: 0), count: max(1, cells.count))
        var outSize = ContentSize(width: 0, height: 0)
        let status: Int32 = colTracks.withUnsafeBufferPointer { cBuf in
            rowTracks.withUnsafeBufferPointer { rBuf in
                cells.withUnsafeBufferPointer { cellBuf in
                    outFrames.withUnsafeMutableBufferPointer { fBuf in
                        fn(&c, cBuf.baseAddress, colTracks.count, rBuf.baseAddress, rowTracks.count, cellBuf.baseAddress, cells.count, fBuf.baseAddress, &outSize)
                    }
                }
            }
        }
        guard status == 0 else { return nil }
        let rects = outFrames.prefix(cells.count).map { CGRect(x: CGFloat($0.x), y: CGFloat($0.y), width: CGFloat($0.width), height: CGFloat($0.height)) }
        return (rects, CGSize(width: CGFloat(outSize.width), height: CGFloat(outSize.height)))
    }
}

final class CraftMacFlow: NSView {
    var boxes: [CraftMacBox] = []
    var style: [String: Any] = [:]
    var componentScope = false
    /// Called when this flow moves into or out of a window so the renderer can link its key-view loop (#700).
    var onWindowChange: (() -> Void)?
    /// Set by `CraftMacBox.layout()` immediately after calling `layoutBoxes(in:)` so AppKit's
    /// follow-up `layout()` call in the same pass does not run `layoutBoxes` a second time.
    var skipNextLayoutCall = false
    override var isFlipped: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?()
    }
    override func layout() {
        super.layout()
        if skipNextLayoutCall {
            skipNextLayoutCall = false
            return
        }
        layoutBoxes(in: bounds.size)
    }
    func layoutBoxes(in size: CGSize) {
        // AppKit can lay out this inner flow after its owning box. Component
        // scopes must preserve the root's allocation on that later pass too.
        if componentScope, boxes.count == 1, boxes[0].kind != "Modal", boxes[0].superview === self {
            let nextFrame = CGRect(origin: .zero, size: size)
            if boxes[0].frame != nextFrame { boxes[0].frame = nextFrame }
            return
        }
        let horizontal = style["flexDirection"] as? String == "row"
        let padding = dimension(style["padding"], base: size.width) ?? 0
        let left = dimension(style["paddingLeft"], base: size.width) ?? dimension(style["paddingHorizontal"], base: size.width) ?? padding
        let right = dimension(style["paddingRight"], base: size.width) ?? dimension(style["paddingHorizontal"], base: size.width) ?? padding
        let top = dimension(style["paddingTop"], base: size.height) ?? dimension(style["paddingVertical"], base: size.height) ?? padding
        let bottom = dimension(style["paddingBottom"], base: size.height) ?? dimension(style["paddingVertical"], base: size.height) ?? padding
        let inner = CGSize(width: max(0, size.width - left - right), height: max(0, size.height - top - bottom))
        let visible = boxes.filter { !$0.isHidden && $0.kind != "Modal" && $0.layoutStyle["position"] as? String != "absolute" }
        let gap = dimension(style["gap"], base: inner.width) ?? 0
        if style["display"] as? String == "grid" {
            let colGap = dimension(style["columnGap"], base: inner.width) ?? gap
            let rowGap = dimension(style["rowGap"], base: inner.height) ?? gap
            let colCount = max(1, (style["gridColumns"] as? NSNumber)?.intValue ?? 1)
            let colTracks = CraftMacGrid.parseTracks(style["gridColumnTracks"], fallbackCount: colCount)
            let rowCount = (style["gridRows"] as? NSNumber)?.intValue ?? 0
            let rowTracks: [CraftMacGrid.Track] = (style["gridRowTracks"] as? [[String: Any]] != nil)
                ? CraftMacGrid.parseTracks(style["gridRowTracks"], fallbackCount: max(1, rowCount))
                : (rowCount > 0 ? (0..<rowCount).map { _ in CraftMacGrid.Track(kind: 0, value: 1, minPx: 0, maxPx: 0) } : [])
            let cells = visible.map { box -> CraftMacGrid.Cell in
                let ls = box.layoutStyle
                let colEndRaw = (ls["gridColumnEnd"] as? NSNumber)?.intValue ?? 0
                let rowEndRaw = (ls["gridRowEnd"] as? NSNumber)?.intValue ?? 0
                let m = number(ls["margin"]) ?? 0
                return CraftMacGrid.Cell(
                    colStart: UInt32(max(0, (ls["gridColumnStart"] as? NSNumber)?.intValue ?? 0)),
                    colEnd: colEndRaw < 0 ? 0xFFFFFFFF : UInt32(max(0, colEndRaw)),
                    colSpan: UInt32(max(1, (ls["gridColumnSpan"] as? NSNumber)?.intValue ?? 1)),
                    rowStart: UInt32(max(0, (ls["gridRowStart"] as? NSNumber)?.intValue ?? 0)),
                    rowEnd: rowEndRaw < 0 ? 0xFFFFFFFF : UInt32(max(0, rowEndRaw)),
                    rowSpan: UInt32(max(1, (ls["gridRowSpan"] as? NSNumber)?.intValue ?? 1)),
                    intrinsicWidth: Float(box.measure(width: inner.width / CGFloat(colTracks.count), stretch: true).width),
                    intrinsicHeight: Float(box.measure(width: inner.width / CGFloat(colTracks.count), stretch: true).height),
                    marginTop: Float(number(ls["marginTop"]) ?? number(ls["marginVertical"]) ?? m),
                    marginRight: Float(number(ls["marginRight"]) ?? number(ls["marginHorizontal"]) ?? m),
                    marginBottom: Float(number(ls["marginBottom"]) ?? number(ls["marginVertical"]) ?? m),
                    marginLeft: Float(number(ls["marginLeft"]) ?? number(ls["marginHorizontal"]) ?? m),
                    justifySelf: 0,
                    alignSelf: 0
                )
            }
            let containerInput = CraftMacGrid.Container(
                availableWidth: Float(size.width),
                availableHeight: size.height > 0 ? Float(size.height) : Float.nan,
                paddingTop: Float(top), paddingRight: Float(right), paddingBottom: Float(bottom), paddingLeft: Float(left),
                columnGap: Float(colGap), rowGap: Float(rowGap),
                autoRowHeight: Float(number(style["gridAutoRows"]) ?? 0),
                justifyItems: 4, alignItems: 4, dense: 0
            )
            if let (rects, _) = CraftMacGrid.layout(container: containerInput, colTracks: colTracks, rowTracks: rowTracks, cells: cells) {
                for (index, box) in visible.enumerated() where index < rects.count {
                    if box.frame != rects[index] { box.frame = rects[index] }
                }
                placeAbsolute(in: size)
                return
            }
        }
        // Margins on the cross axis (left and right in a column, top and bottom in a row) shrink what a child may fill and offset it.
        func crossMargins(_ box: CraftMacBox) -> (start: CGFloat, end: CGFloat) {
            let layout = box.layoutStyle
            let margin = number(layout["margin"]) ?? 0
            let axis = number(layout[horizontal ? "marginVertical" : "marginHorizontal"]) ?? margin
            return (number(layout[horizontal ? "marginTop" : "marginLeft"]) ?? axis, number(layout[horizontal ? "marginBottom" : "marginRight"]) ?? axis)
        }
        let sizes = visible.map { box in
            let alignment = box.layoutStyle["alignSelf"] as? String ?? style["alignItems"] as? String ?? "stretch"
            let margins = crossMargins(box)
            return box.measure(width: horizontal ? inner.width : max(0, inner.width - margins.start - margins.end), stretch: !horizontal && alignment == "stretch")
        }
        let items = visible.enumerated().map { index, box in
            Self.flexItem(box, natural: horizontal ? sizes[index].width : sizes[index].height, base: horizontal ? inner.width : inner.height, horizontal: horizontal)
        }
        if horizontal && wraps {
            let lines = wrappedLines(visible, items, available: inner.width, justify: style["justifyContent"] as? String ?? "flex-start")
            // A single line fills the row, as it would without wrapping.
            let placed = CraftMacFlex.distribute(lines.map(\.height), available: inner.height, gap: lineGap, alignment: lines.count == 1 ? "stretch" : style["alignContent"] as? String ?? "flex-start")
            for (line, (lineTop, lineHeight)) in zip(lines, placed) {
                for (index, frame) in zip(line.range, line.frames) {
                    let box = visible[index], margins = crossMargins(box)
                    let available = max(0, lineHeight - margins.start - margins.end)
                    let alignment = box.layoutStyle["alignSelf"] as? String ?? style["alignItems"] as? String ?? "stretch"
                    let cross = Self.crossLimited(box, dimension(box.layoutStyle["height"], base: available) ?? (alignment == "stretch" ? available : box.measure(width: frame.0, stretch: true).height), available: available, horizontal: true)
                    let offset = margins.start + (alignment == "center" ? (available - cross) / 2 : alignment == "flex-end" ? available - cross : 0)
                    let nextFrame = CGRect(x: left + frame.1, y: top + lineTop + offset, width: frame.0, height: cross)
                    if box.frame != nextFrame { box.frame = nextFrame }
                }
            }
            placeAbsolute(in: size)
            return
        }
        let frames = CraftMacFlex.layout(items, available: horizontal ? inner.width : inner.height, gap: gap, justify: style["justifyContent"] as? String ?? "flex-start")
        for (index, box) in visible.enumerated() {
            let margins = crossMargins(box)
            let crossAvailable = max(0, (horizontal ? inner.height : inner.width) - margins.start - margins.end)
            let crossExplicit = dimension(box.layoutStyle[horizontal ? "height" : "width"], base: crossAvailable)
            let alignment = box.layoutStyle["alignSelf"] as? String ?? style["alignItems"] as? String ?? "stretch"
            let measured = horizontal ? box.measure(width: frames[index].0, stretch: true) : sizes[index]
            let cross = Self.crossLimited(box, crossExplicit ?? (alignment == "stretch" ? crossAvailable : (horizontal ? measured.height : measured.width)), available: crossAvailable, horizontal: horizontal)
            let offset = margins.start + (alignment == "center" ? (crossAvailable - cross) / 2 : alignment == "flex-end" ? crossAvailable - cross : 0)
            // No layout pass of its own: a child whose size changed is marked for layout, and AppKit lays it out
            // after this one returns, in the same pass. Asking here walked its subtree again for every ancestor.
            let nextFrame = horizontal ? CGRect(x: left + frames[index].1, y: top + offset, width: frames[index].0, height: cross)
                : CGRect(x: left + offset, y: top + frames[index].1, width: cross, height: frames[index].0)
            if box.frame != nextFrame { box.frame = nextFrame }
        }
        placeAbsolute(in: size)
    }
    private func placeAbsolute(in size: CGSize) {
        for box in boxes where !box.isHidden && box.kind != "Modal" && box.layoutStyle["position"] as? String == "absolute" {
            let measured = box.measure(width: size.width)
            let leading = insetDistance(box.layoutStyle["left"], base: size.width), trailing = insetDistance(box.layoutStyle["right"], base: size.width)
            let above = insetDistance(box.layoutStyle["top"], base: size.height), below = insetDistance(box.layoutStyle["bottom"], base: size.height)
            let width = dimension(box.layoutStyle["width"], base: size.width) ?? (leading != nil && trailing != nil ? max(0, size.width - leading! - trailing!) : measured.width)
            let height = dimension(box.layoutStyle["height"], base: size.height) ?? (above != nil && below != nil ? max(0, size.height - above! - below!) : measured.height)
            let nextFrame = CGRect(x: (leading ?? (trailing.map { size.width - $0 - width } ?? 0)), y: (above ?? (below.map { size.height - $0 - height } ?? 0)), width: width, height: height)
            if box.frame != nextFrame { box.frame = nextFrame }
        }
    }
    /// A child's size across the flex direction, within its own minimum and maximum: `w-full max-w-md` is as wide
    /// as its parent up to the maximum, and is then aligned at that size.
    private static func crossLimited(_ box: CraftMacBox, _ size: CGFloat, available: CGFloat, horizontal: Bool) -> CGFloat {
        let layout = box.layoutStyle
        let maximum = dimension(layout[horizontal ? "maxHeight" : "maxWidth"], base: available) ?? .infinity
        let minimum = dimension(layout[horizontal ? "minHeight" : "minWidth"], base: available) ?? 0
        return min(available, max(minimum, min(maximum, size)))
    }
    private var wraps: Bool { (style["flexWrap"] as? String)?.hasPrefix("wrap") == true }
    private var lineGap: CGFloat { max(0, number(style["rowGap"]) ?? number(style["gap"]) ?? 0) }
    private static func flexItem(_ box: CraftMacBox, natural: CGFloat, base: CGFloat, horizontal: Bool) -> CraftMacFlex.Item {
        let layout = box.layoutStyle
        let flex = flexMetrics(layout, base: base, natural: natural)
        let minimum = dimension(layout[horizontal ? "minWidth" : "minHeight"], base: base)
        let maximum = dimension(layout[horizontal ? "maxWidth" : "maxHeight"], base: base)
        let margin = number(layout["margin"]) ?? 0
        let start = number(layout[horizontal ? "marginLeft" : "marginTop"]) ?? number(layout[horizontal ? "marginHorizontal" : "marginVertical"]) ?? margin
        let end = number(layout[horizontal ? "marginRight" : "marginBottom"]) ?? number(layout[horizontal ? "marginHorizontal" : "marginVertical"]) ?? margin
        return .init(basis: Float(flex.basis), grow: Float(flex.grow), shrink: Float(flex.shrink), min: minimum.map(Float.init) ?? .nan, max: maximum.map(Float.init) ?? .nan, start: Float(start), end: Float(end))
    }
    /// The lines of a `flex-wrap` row: which children each holds, their widths and offsets, and its height.
    private func wrappedLines(_ visible: [CraftMacBox], _ items: [CraftMacFlex.Item], available: CGFloat, justify: String) -> [(range: Range<Int>, frames: [(CGFloat, CGFloat)], height: CGFloat)] {
        let gap = max(0, number(style["columnGap"]) ?? number(style["gap"]) ?? 0)
        return CraftMacFlex.lines(items, available: available, gap: gap).map { range in
            let frames = CraftMacFlex.layout(Array(items[range]), available: available, gap: gap, justify: justify)
            let height = zip(range, frames).map { index, frame -> CGFloat in
                let layout = visible[index].layoutStyle
                let margin = number(layout["marginVertical"]) ?? number(layout["margin"]) ?? 0
                return visible[index].measure(width: frame.0, stretch: true).height + (number(layout["marginTop"]) ?? margin) + (number(layout["marginBottom"]) ?? margin)
            }.max() ?? 0
            return (range, frames, height)
        }
    }
    func fitting(width: CGFloat, stretchChildren: Bool = true) -> CGSize {
        let padding = number(style["padding"]) ?? 0
        let horizontalPadding = (number(style["paddingLeft"]) ?? number(style["paddingHorizontal"]) ?? padding) + (number(style["paddingRight"]) ?? number(style["paddingHorizontal"]) ?? padding)
        let verticalPadding = (number(style["paddingTop"]) ?? number(style["paddingVertical"]) ?? padding) + (number(style["paddingBottom"]) ?? number(style["paddingVertical"]) ?? padding)
        let visible = boxes.filter { !$0.isHidden && $0.kind != "Modal" && $0.layoutStyle["position"] as? String != "absolute" }
        let available = max(0, width - horizontalPadding)
        var sizes = visible.map { box in
            let alignment = box.layoutStyle["alignSelf"] as? String ?? style["alignItems"] as? String ?? "stretch"
            return box.measure(width: available, stretch: stretchChildren && style["flexDirection"] as? String != "row" && alignment == "stretch")
        }
        let gaps = CGFloat(max(0, sizes.count - 1)) * (number(style["gap"]) ?? 0)
        if style["flexDirection"] as? String == "row", wraps {
            let items = visible.enumerated().map { index, box in Self.flexItem(box, natural: sizes[index].width, base: available, horizontal: true) }
            let lines = wrappedLines(visible, items, available: available, justify: "flex-start")
            let widest = lines.map { line in line.range.last.map { CGFloat(items[$0].end) + (line.frames.last.map { $0.0 + $0.1 } ?? 0) } ?? 0 }.max() ?? 0
            let height = lines.reduce(0) { $0 + $1.height } + CGFloat(max(0, lines.count - 1)) * lineGap
            return CGSize(width: widest + horizontalPadding, height: height + verticalPadding)
        }
        if style["flexDirection"] as? String == "row" {
            let items = visible.enumerated().map { index, box -> CraftMacFlex.Item in
                let layout = box.layoutStyle
                let flex = flexMetrics(layout, base: available, natural: sizes[index].width)
                return .init(basis: Float(flex.basis), grow: Float(flex.grow), shrink: Float(flex.shrink), min: dimension(layout["minWidth"], base: available).map(Float.init) ?? .nan, max: dimension(layout["maxWidth"], base: available).map(Float.init) ?? .nan, start: 0, end: 0)
            }
            let frames = CraftMacFlex.layout(items, available: available, gap: number(style["gap"]) ?? 0, justify: "flex-start")
            sizes = visible.enumerated().map { index, box in box.measure(width: frames[index].0, stretch: stretchChildren) }
            return CGSize(width: sizes.reduce(0) { $0 + $1.width } + horizontalPadding + gaps, height: (sizes.map(\.height).max() ?? 0) + verticalPadding)
        }
        let margins = visible.reduce(CGFloat(0)) { total, box in
            let layout = box.layoutStyle
            let margin = number(layout["marginVertical"]) ?? number(layout["margin"]) ?? 0
            return total + (number(layout["marginTop"]) ?? margin) + (number(layout["marginBottom"]) ?? margin)
        }
        let crossMargins = zip(visible, sizes).map { box, size -> CGFloat in
            let layout = box.layoutStyle
            let margin = number(layout["marginHorizontal"]) ?? number(layout["margin"]) ?? 0
            return size.width + (number(layout["marginLeft"]) ?? margin) + (number(layout["marginRight"]) ?? margin)
        }
        return CGSize(width: (crossMargins.max() ?? 0) + horizontalPadding, height: sizes.reduce(0) { $0 + $1.height } + verticalPadding + gaps + margins)
    }
}

/// Parsed `transformOrigin` style value on macOS (#665). Keywords and
/// percentages map directly to normalized `CALayer.anchorPoint` fractions;
/// point offsets resolve against the box's laid-out bounds size.
struct CraftMacTransformOrigin: Equatable {
    enum Axis: Equatable {
        case fraction(CGFloat)
        case points(CGFloat)
    }

    let x: Axis
    let y: Axis

    static let center = CraftMacTransformOrigin(x: .fraction(0.5), y: .fraction(0.5))

    func anchorPoint(for size: CGSize) -> CGPoint {
        let ax: CGFloat
        switch x {
        case .fraction(let value): ax = value
        case .points(let value): ax = size.width > 0 ? value / size.width : 0.5
        }
        let ay: CGFloat
        switch y {
        case .fraction(let value): ay = value
        case .points(let value): ay = size.height > 0 ? value / size.height : 0.5
        }
        return CGPoint(
            x: ax.isFinite ? min(max(ax, -1_000), 1_000) : 0.5,
            y: ay.isFinite ? min(max(ay, -1_000), 1_000) : 0.5
        )
    }

    static func parse(_ raw: Any?) -> CraftMacTransformOrigin {
        guard let raw, !(raw is NSNull) else { return .center }
        if let list = raw as? [Any], !list.isEmpty {
            let x = parseAxis(list[0], horizontal: true) ?? .fraction(0.5)
            let y = list.count > 1 ? (parseAxis(list[1], horizontal: false) ?? .fraction(0.5)) : .fraction(0.5)
            return CraftMacTransformOrigin(x: x, y: y)
        }
        guard let text = raw as? String else { return .center }
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map { $0.lowercased() }
        guard !tokens.isEmpty else { return .center }
        if tokens.count == 1 {
            let token = tokens[0]
            switch token {
            case "top": return CraftMacTransformOrigin(x: .fraction(0.5), y: .fraction(0))
            case "bottom": return CraftMacTransformOrigin(x: .fraction(0.5), y: .fraction(1))
            case "left": return CraftMacTransformOrigin(x: .fraction(0), y: .fraction(0.5))
            case "right": return CraftMacTransformOrigin(x: .fraction(1), y: .fraction(0.5))
            case "center": return .center
            default:
                return CraftMacTransformOrigin(x: parseAxis(token, horizontal: true) ?? .fraction(0.5), y: .fraction(0.5))
            }
        }
        let first = tokens[0]
        let second = tokens[1]
        let firstVerticalOnly = first == "top" || first == "bottom"
        let secondHorizontalOnly = second == "left" || second == "right"
        let swap = (firstVerticalOnly && (secondHorizontalOnly || second == "center"))
            || (first == "center" && secondHorizontalOnly)
        let xToken = swap ? second : first
        let yToken = swap ? first : second
        return CraftMacTransformOrigin(
            x: parseAxis(xToken, horizontal: true) ?? .fraction(0.5),
            y: parseAxis(yToken, horizontal: false) ?? .fraction(0.5)
        )
    }

    static func parsePerspective(_ raw: Any?) -> CGFloat? {
        let candidate: CGFloat?
        if let n = craftNativeNumber(raw) {
            candidate = CGFloat(truncating: n)
        } else if let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !text.isEmpty {
            let numeric = text.hasSuffix("px") ? String(text.dropLast(2)) : text
            candidate = Double(numeric).map { CGFloat($0) }
        } else {
            candidate = nil
        }
        guard let value = candidate, value.isFinite, value > 0, (-1.0 / value).isFinite else { return nil }
        return value
    }

    static func parseAngle(_ raw: Any?) -> CGFloat? {
        if let n = craftNativeNumber(raw) {
            let value = CGFloat(truncating: n)
            return value.isFinite ? value : nil
        }
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !text.isEmpty else {
            return nil
        }
        if text.hasSuffix("rad"), let value = Double(text.dropLast(3)), value.isFinite { return CGFloat(value) }
        if text.hasSuffix("deg"), let value = Double(text.dropLast(3)), value.isFinite { return CGFloat(value * .pi / 180) }
        guard let value = Double(text), value.isFinite else { return nil }
        return CGFloat(value)
    }

    private static func parseAxis(_ raw: Any, horizontal: Bool) -> Axis? {
        if let n = craftNativeNumber(raw) {
            let value = CGFloat(truncating: n)
            return value.isFinite ? .points(min(max(value, -33_554_432), 33_554_432)) : nil
        }
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !text.isEmpty else {
            return nil
        }
        if horizontal {
            if text == "left" { return .fraction(0) }
            if text == "center" { return .fraction(0.5) }
            if text == "right" { return .fraction(1) }
        } else {
            if text == "top" { return .fraction(0) }
            if text == "center" { return .fraction(0.5) }
            if text == "bottom" { return .fraction(1) }
        }
        if text.hasSuffix("%"), let percent = Double(text.dropLast()), percent.isFinite {
            let fraction = CGFloat(percent / 100.0)
            return fraction.isFinite ? .fraction(min(max(fraction, -1_000), 1_000)) : nil
        }
        let numeric = text.hasSuffix("px") ? String(text.dropLast(2)) : text
        if let points = Double(numeric), points.isFinite {
            return .points(min(max(CGFloat(points), -33_554_432), 33_554_432))
        }
        return nil
    }
}

/// A JSON number, and never a boolean. Foundation answers `NSNumber(0/1) is Bool` with true, so that check
/// also refused the 0 and 1 a screen sends (`flex: 1`, `flexBasis: 0`); Core Foundation tells them apart.
func craftNativeNumber(_ value: Any?) -> NSNumber? {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
    return number
}
func number(_ value: Any?) -> CGFloat? { (value as? NSNumber).map { CGFloat(truncating: $0) } }
func numericValue(_ value: Any?) -> CGFloat? {
    if let n = craftNativeNumber(value) {
        let v = CGFloat(truncating: n)
        return v.isFinite ? v : nil
    }
    if let text = value as? String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let v = Double(trimmed), v.isFinite { return CGFloat(v) }
    }
    return nil
}
/// Parses CSS/STX `flex` shorthand (`1`, `"1"`, `"1 1 0%"`, `"auto"`, `"none"`)
/// alongside explicit `flexGrow`, `flexShrink`, and `flexBasis` (#673).
func flexMetrics(_ layout: [String: Any], base: CGFloat, natural: CGFloat) -> (grow: CGFloat, shrink: CGFloat, basis: CGFloat) {
    func basisLength(_ value: Any?) -> CGFloat? {
        if let d = dimension(value, base: base) { return d }
        if let n = numericValue(value) { return max(0, n) }
        if let raw = value as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmed.hasSuffix("px"), let v = Double(trimmed.dropLast(2)), v.isFinite { return max(0, CGFloat(v)) }
        }
        return nil
    }
    var shortGrow: CGFloat?
    var shortShrink: CGFloat?
    var shortBasis: CGFloat?
    if let n = numericValue(layout["flex"]) {
        shortGrow = max(0, n)
        shortShrink = n > 0 ? 1 : 0
        shortBasis = 0
    } else if let raw = layout["flex"] as? String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "auto" {
            shortGrow = 1; shortShrink = 1; shortBasis = natural
        } else if trimmed == "none" {
            shortGrow = 0; shortShrink = 0; shortBasis = natural
        } else if trimmed == "initial" {
            shortGrow = 0; shortShrink = 1; shortBasis = natural
        } else {
            let parts = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
            if parts.count >= 1, let g = Double(parts[0]), g.isFinite {
                shortGrow = max(0, CGFloat(g))
                shortShrink = g > 0 ? 1 : 0
                shortBasis = 0
                if parts.count >= 2, let s = Double(parts[1]), s.isFinite { shortShrink = max(0, CGFloat(s)) }
                if parts.count >= 3 {
                    if parts[2] == "auto" { shortBasis = natural }
                    else if let b = basisLength(parts[2]) { shortBasis = b }
                }
            }
        }
    }
    let grow = numericValue(layout["flexGrow"]).map { max(0, $0) } ?? shortGrow ?? 0
    let basis: CGFloat
    if let explicitBasis = layout["flexBasis"] {
        if (explicitBasis as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "auto" {
            basis = natural
        } else {
            basis = basisLength(explicitBasis) ?? shortBasis ?? natural
        }
    } else {
        basis = shortBasis ?? natural
    }
    let shrink = numericValue(layout["flexShrink"]).map { max(0, $0) } ?? shortShrink ?? (grow > 0 ? 1 : 0)
    return (grow, shrink, basis)
}
func dimension(_ value: Any?, base: CGFloat) -> CGFloat? {
    if let number = number(value), number.isFinite { return max(0, number) }
    if let text = value as? String, text.hasSuffix("%"), let percent = Double(text.dropLast()), percent.isFinite { return max(0, base * CGFloat(percent) / 100) }
    return nil
}
/// `left`, `top`, `right` or `bottom`: a distance that may be negative, to reach outside the parent. A size may not.
func insetDistance(_ value: Any?, base: CGFloat) -> CGFloat? {
    if let number = number(value), number.isFinite { return number }
    if let text = value as? String, text.hasSuffix("%"), let percent = Double(text.dropLast()), percent.isFinite { return base * CGFloat(percent) / 100 }
    return nil
}
func nativeText(_ node: [String: Any]) -> String {
    if let text = (node["props"] as? [String: Any])?["text"] as? String { return text }
    return (node["children"] as? [Any] ?? []).map { child -> String in
        if let text = child as? String { return text }
        if let node = child as? [String: Any] { return nativeText(node) }
        return ""
    }.joined()
}

/// Each node owns an AppKit control. IDs survive STX mutations, so editing,
/// selection, and scroll position survive updates instead of being recreated.
final class CraftMacTextView: NSTextView {
    var placeholder = ""
    /// An inline completion drawn after the caret in the placeholder color
    /// (`ghostText`); Tab accepts it (`onAcceptCompletion`), any edit drops it.
    var ghost = ""
    /// `markdown` prop: the text stays plain markdown, drawn the way Notes would show it (headings, bold, italic,
    /// code, quotes, checklists with the done ones struck through), restyled after every edit.
    var markdown = false
    var lastStyled = ""
    /// The font the markdown styling is built from. NSTextView's own `font` answers the font at the caret, which a heading changes.
    var baseFont: NSFont?
    override func didChangeText() { ghost = ""; super.didChangeText(); restyle() }
    /// The line the caret was on when the text was last styled: a heading's `#` marks show on that line only.
    private var styledCaretLine = NSRange(location: NSNotFound, length: 0)
    private var styling = false
    private func caretLine() -> NSRange {
        let text = string as NSString
        let caret = selectedRange()
        guard caret.location <= text.length else { return NSRange(location: NSNotFound, length: 0) }
        return text.lineRange(for: NSRange(location: caret.location, length: min(caret.length, text.length - caret.location)))
    }
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        // Moving the caret onto or off a heading shows or folds its marks. Not while an edit or a drag is in flight:
        // the edit restyles when it lands, and a drag restyles when it ends.
        guard markdown, !styling, !stillSelecting, textStorage?.editedMask.isEmpty != false, caretLine() != styledCaretLine else { return }
        restyle()
    }
    // After the window has recorded the change: inside these calls it still names the previous responder.
    override func becomeFirstResponder() -> Bool { let took = super.becomeFirstResponder(); if took { DispatchQueue.main.async { [weak self] in self?.restyle() } }; return took }
    override func resignFirstResponder() -> Bool { let left = super.resignFirstResponder(); if left { DispatchQueue.main.async { [weak self] in self?.restyle() } }; return left }
    func restyle() {
        guard markdown, !styling, let storage = textStorage else { return }
        styling = true; defer { styling = false }
        let editing = caretLine()
        styledCaretLine = editing
        let focused = window?.firstResponder === self
        let base = baseFont ?? font ?? NSFont.systemFont(ofSize: 13)
        let text = string as NSString
        let full = NSRange(location: 0, length: text.length)
        // The dynamic system font does not answer NSFontManager's trait conversion, so weight and slant are built directly.
        enum Trait { case bold, italic }
        func traits(_ font: NSFont, _ trait: Trait) -> NSFont {
            switch trait {
            case .bold:
                let heavier = NSFont.systemFont(ofSize: font.pointSize, weight: .bold)
                return font.fontDescriptor.symbolicTraits.contains(.italic) ? (NSFont(descriptor: heavier.fontDescriptor.withSymbolicTraits(.italic), size: font.pointSize) ?? heavier) : heavier
            case .italic:
                return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits([.italic]), size: font.pointSize) ?? font
            }
        }
        let dim: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.tertiaryLabelColor]
        storage.beginEditing()
        storage.setAttributes([.font: base, .foregroundColor: NSColor.labelColor], range: full)
        text.enumerateSubstrings(in: full, options: [.byLines, .substringNotRequired]) { _, range, _, _ in
            let line = text.substring(with: range)
            if let hashes = line.prefix(while: { $0 == "#" }) as Substring?, (1...3).contains(hashes.count), line.dropFirst(hashes.count).hasPrefix(" ") {
                let size: CGFloat = [1: base.pointSize + 11, 2: base.pointSize + 6, 3: base.pointSize + 3][hashes.count]!
                storage.addAttribute(.font, value: traits(NSFont.systemFont(ofSize: size), .bold), range: range)
                let marks = NSRange(location: range.location, length: hashes.count + 1)
                // A heading reads as a heading, as in Notes: its marks are dimmed on the line being edited, where
                // they can be changed, and folded to nothing on every other line. The text stays plain markdown.
                if focused, editing.location == range.location { storage.addAttributes(dim, range: marks) }
                else { storage.addAttributes([.font: NSFont.systemFont(ofSize: 0.01), .foregroundColor: NSColor.clear], range: marks) }
            }
            else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                storage.addAttributes(dim, range: NSRange(location: range.location, length: 6))
                storage.addAttributes([.strikethroughStyle: NSUnderlineStyle.single.rawValue, .foregroundColor: NSColor.secondaryLabelColor], range: NSRange(location: range.location + 6, length: range.length - 6))
            }
            else if line.hasPrefix("- [ ] ") { storage.addAttributes([.foregroundColor: NSColor.controlAccentColor], range: NSRange(location: range.location, length: 5)) }
            else if line.hasPrefix("> ") {
                storage.addAttributes(dim, range: NSRange(location: range.location, length: 2))
                storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: NSRange(location: range.location + 2, length: range.length - 2))
            }
            else if line.hasPrefix("- ") || line.hasPrefix("* ") { storage.addAttributes([.foregroundColor: NSColor.secondaryLabelColor], range: NSRange(location: range.location, length: 2)) }
        }
        func inline(_ pattern: String, _ apply: (NSRange, NSRange) -> Void) {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { return }
            for match in expression.matches(in: string, range: full) where match.numberOfRanges > 1 { apply(match.range, match.range(at: 1)) }
        }
        inline("\\*\\*(?!\\s)(.+?)(?<!\\s)\\*\\*") { whole, inner in
            storage.enumerateAttribute(.font, in: inner) { value, range, _ in storage.addAttribute(.font, value: traits(value as? NSFont ?? base, .bold), range: range) }
            storage.addAttributes(dim, range: NSRange(location: whole.location, length: 2)); storage.addAttributes(dim, range: NSRange(location: whole.location + whole.length - 2, length: 2))
        }
        inline("(?<![\\*\\w])\\*(?![\\*\\s])(.+?)(?<![\\*\\s])\\*(?![\\*\\w])") { whole, inner in
            storage.enumerateAttribute(.font, in: inner) { value, range, _ in storage.addAttribute(.font, value: traits(value as? NSFont ?? base, .italic), range: range) }
            storage.addAttributes(dim, range: NSRange(location: whole.location, length: 1)); storage.addAttributes(dim, range: NSRange(location: whole.location + whole.length - 1, length: 1))
        }
        inline("`([^`\\n]+)`") { whole, inner in
            storage.addAttributes([.font: NSFont.monospacedSystemFont(ofSize: base.pointSize - 1, weight: .regular), .backgroundColor: NSColor.quaternaryLabelColor], range: inner)
            storage.addAttributes(dim, range: NSRange(location: whole.location, length: 1)); storage.addAttributes(dim, range: NSRange(location: whole.location + whole.length - 1, length: 1))
        }
        storage.endEditing()
        typingAttributes = [.font: base, .foregroundColor: NSColor.labelColor]
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if !ghost.isEmpty, selectedRange().length == 0, let window {
            let screen = firstRect(forCharacterRange: NSRange(location: selectedRange().location, length: 0), actualRange: nil)
            let point = convert(window.convertFromScreen(screen), from: nil)
            let left = textContainerInset.width + (textContainer?.lineFragmentPadding ?? 5)
            (ghost as NSString).draw(with: CGRect(x: point.minX, y: point.minY, width: max(20, bounds.width - point.minX - left), height: 100_000), options: [.usesLineFragmentOrigin],
                attributes: [.font: font ?? NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.tertiaryLabelColor])
        }
        if string.isEmpty && !placeholder.isEmpty {
            (placeholder as NSString).draw(at: CGPoint(x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 5), y: textContainerInset.height),
                withAttributes: [.font: font ?? NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.placeholderTextColor])
        }
    }
}

/// Blend the clipped shadow with the window material itself. A Core Image
/// filter on the backing layer only sees the window's transparent color buffer.
private struct CraftShadowPaint: View {
    var caster = Path()
    var clip = Path()
    var color = Color.clear
    var blur: CGFloat = 0
    var mode: BlendMode = .normal

    var body: some View {
        caster.fill(color, style: FillStyle(eoFill: true))
            .blur(radius: blur)
            .clipShape(clip, style: FillStyle(eoFill: true))
            .blendMode(mode)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private final class CraftShadowHost: NSHostingView<CraftShadowPaint> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Core Animation normally casts a solid shadow behind translucent fills. CSS box shadows
/// instead stop at the box edge, and an inset shadow casts from the inverse of the box.
private final class CraftBoxShadow {
    let layer = CAShapeLayer()
    private let clip = CAShapeLayer()
    private var inset = false
    private var spread: CGFloat = 0

    let host: CraftShadowHost?
    private var blendMode: BlendMode = .normal

    static func mode(_ spec: [String: Any]) -> BlendMode {
        switch spec["blendMode"] as? String {
        case "plusDarker": return .plusDarker
        case "plusLighter": return .plusLighter
        default: return .normal
        }
    }

    init(blended: Bool) {
        host = blended ? CraftShadowHost(rootView: CraftShadowPaint()) : nil
        if #available(macOS 13, *) { host?.sizingOptions = [] }
        // Paint in the box coordinate space even under a transparent window title bar.
        if #available(macOS 13.3, *) { host?.safeAreaRegions = [] }
        layer.name = "boxShadow"
        layer.mask = clip
        clip.fillRule = .evenOdd
        layer.fillRule = .evenOdd
    }

    func configure(_ spec: [String: Any]) {
        blendMode = Self.mode(spec)
        inset = spec["inset"] as? Bool == true
        spread = number(spec["spreadDistance"]) ?? 0
        layer.shadowColor = CraftMacColor.parse(spec["color"], fallback: .black).cgColor
        layer.shadowRadius = max(0, number(spec["blurRadius"]) ?? 0) / 2
        layer.shadowOffset = CGSize(width: number(spec["offsetX"]) ?? 0, height: number(spec["offsetY"]) ?? 0)
    }

    func layout(in bounds: CGRect, radius: CGFloat, scale: CGFloat) {
        let offset = layer.shadowOffset
        let pad = ceil(3 * layer.shadowRadius + abs(spread) + max(abs(offset.width), abs(offset.height))) + 1
        layer.contentsScale = scale
        layer.frame = bounds.insetBy(dx: -pad, dy: -pad)
        let box = layer.bounds.insetBy(dx: pad, dy: pad)
        clip.frame = layer.bounds
        clip.contentsScale = scale
        let mask = CGMutablePath()
        if !inset { mask.addRect(layer.bounds) }
        mask.addRoundedRect(in: box, cornerWidth: radius, cornerHeight: radius)
        clip.path = mask

        let delta = inset ? spread : -spread
        let caster = box.insetBy(dx: delta, dy: delta)
        let path = CGMutablePath()
        if inset {
            // shadowPath uses nonzero winding. Reflect the outer contour to cut out the hole.
            path.addRoundedRect(in: layer.bounds, cornerWidth: 0, cornerHeight: 0,
                                transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: layer.bounds.height))
        }
        if !caster.isEmpty {
            let r = radius > 0 ? max(0, min(radius - delta, min(caster.width, caster.height) / 2)) : 0
            path.addRoundedRect(in: caster, cornerWidth: r, cornerHeight: r)
        }
        if let host, let color = layer.shadowColor {
            let translate = CGAffineTransform(translationX: offset.width, y: offset.height)
            host.frame = layer.frame
            host.rootView = CraftShadowPaint(caster: Path(path).applying(translate), clip: Path(mask),
                                            color: Color(cgColor: color), blur: layer.shadowRadius, mode: blendMode)
            return
        }
        // A zero-radius CA shadow still filters the edge. Draw a hard spread
        // as a vector fill at the backing resolution, using the same clip.
        if layer.shadowRadius == 0 {
            var translate = CGAffineTransform(translationX: offset.width, y: offset.height)
            layer.shadowOpacity = 0
            layer.shadowPath = nil
            layer.path = path.copy(using: &translate)
            layer.fillColor = layer.shadowColor
        } else {
            layer.path = nil
            layer.shadowOpacity = 1
            layer.shadowPath = path
        }
    }
}

/// A window that closes on Escape itself (a status item's popover), also while a field in it has the keyboard.
protocol CraftMacEscapeClosing: NSWindow {
    var onEscape: (() -> Void)? { get }
}

/// A push button that can go without the system's bezel because its box is filled (`drawsOwnFill`). It then shows
/// the press and the keyboard focus itself, over the whole box, which macOS does only for a bezel.
final class CraftMacPushButton: NSButton {
    /// The size it has with a bezel, so a fill does not make a button smaller.
    var bezelSize: NSSize {
        guard (superview as? CraftMacBox)?.drawsOwnFill == true, !isBordered else { return intrinsicContentSize }
        isBordered = true
        defer { isBordered = false }
        return intrinsicContentSize
    }
    private var fillRadius: CGFloat? {
        guard !isBordered, let box = superview as? CraftMacBox, box.drawsOwnFill else { return nil }
        return box.layer?.cornerRadius ?? 0
    }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let fillRadius else { return super.mouseDown(with: event) }
        // `super` follows the pointer and returns once the button is released.
        layer?.cornerRadius = fillRadius
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.15).cgColor
        defer { layer?.backgroundColor = nil }
        super.mouseDown(with: event)
    }
    override var focusRingMaskBounds: NSRect { fillRadius == nil ? super.focusRingMaskBounds : bounds }
    override func drawFocusRingMask() {
        guard let fillRadius else { return super.drawFocusRingMask() }
        NSBezierPath(roundedRect: bounds, xRadius: fillRadius, yRadius: fillRadius).fill()
    }
}

final class CraftMacBox: NSView, NSTextFieldDelegate, NSTextViewDelegate, NSDraggingSource {
    let id: String
    let kind: String
    weak var renderer: CraftMacRenderer?
    /// Last committed `CraftNativeMutationDocument` subtree version rendered by this box.
    var renderedVersion: Int?
    var props: [String: Any] = [:], style: [String: Any] = [:], events: [String: String] = [:]
    var flow: CraftMacFlow?
    var control: NSView?
    var imageTask: URLSessionDataTask?
    var imageSource = ""
    var scrollKey = ""
    private(set) var appliedScrollPositionKey: Int?
    private(set) var appliedScrollTarget: String?
    private var reportedScrollOrigin = CGPoint.zero
    private var scrollReportPending = false
    var modal: NSPanel?
    var material: NSVisualEffectView?
    var edgeBorders: [String: CALayer] = [:]
    var lastSelection = ""
    /// The pointer is over the box, or pressing it: `hoverStyle` and `pressStyle` apply on top of `style`.
    var hovering = false, pressing = false
    var hoverArea: NSTrackingArea?
    var hoverTracksMove = false
    private var boxShadows: [CraftBoxShadow] = []
    var gradient: CAGradientLayer?
    var shimmerLayer: CraftMacShimmerLayer?
    var holdConfirm: CraftMacHoldConfirmController?
    /// Optional override for deterministic Reduce Motion verification in tests.
    var reduceMotionOverride: Bool?
    var isReduceMotionEnabled: Bool { reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var configuredOnce = false
    /// Drag and drop: where a press started (a drag begins 3pt away), and the last position reported to a drop target.
    static let dragType = NSPasteboard.PasteboardType("org.craft-native.drag")
    var downPoint: NSPoint?
    var lastDropPosition = ""
    var acceptsDrops = false
    /// Generic continuous pan & pointer-move state (#666).
    var panStartWindow: NSPoint?
    var panLastWindow: NSPoint?
    var panLastTimestamp: TimeInterval = 0
    var panVelocity: CGPoint = .zero
    var panCandidate = false
    var panActive = false
    var pointerDragging = false
    var wantedFocus = false
    /// The list under a single-line `TextInput` with `suggestions` (craft#623); nil for every other field.
    var suggestions: CraftMacSuggestions?

    func cancelImageTask() {
        guard let task = imageTask else { return }
        imageTask = nil
        task.cancel()
        craftImageTransport(renderer?.runtime.network)?.cleanupRedirectState(for: task.taskIdentifier)
    }

    func teardown() {
        cancelImageTask()
        layer?.removeAnimation(forKey: "craft.pulse")
        shimmerLayer?.removeAnimation(forKey: "craft.shimmer")
        shimmerLayer?.removeFromSuperlayer()
        shimmerLayer = nil
        holdConfirm?.detach()
        holdConfirm = nil
        panStartWindow = nil
        panLastWindow = nil
        panVelocity = .zero
        panCandidate = false
        panActive = false
        pointerDragging = false
        suggestions?.close()
        suggestions = nil
        fieldFocusObservation = nil
        observedFocusWindow = nil
        inputWasFocused = false
        if let well = control as? NSColorWell, well.isActive { well.deactivate() }
        (control as? CraftMacFontPicker)?.teardown()
        (control as? CraftMacSplit)?.teardown()
        (control as? CraftMacTerminalView)?.teardown()
        (control as? CraftMacRenderSurfaceView)?.teardown()
        #if CRAFT_MAPS
        // Its moves, photo downloads and marker handlers go with it.
        (control as? CraftMacMapView)?.destroy()
        #endif
        #if CRAFT_MEDIA
        if let video = control as? AVPlayerView {
            video.player?.pause()
            video.player = nil
        }
        #endif
    }

    deinit { teardown() }
    /// Measurements are pure in a box's subtree (its style, props, text and children) and the size
    /// offered, but a flex pass asks for the same ones over and over: a column measures its children
    /// twice, a row measures them again at their final widths, and each child's own layout measures its
    /// subtree once more. Unremembered, that repeats exponentially with nesting depth (a browser window
    /// spent most of its first render here). Every change to a box (its style, props, text, visibility
    /// or children) arrives through `render`, which starts a new generation and so forgets every measurement.
    static var measureGeneration = 0
    /// Measurements computed rather than remembered; the layout checks hold it to the size of the tree.
    static var measuredCount = 0
    private struct MeasureKey: Hashable { let width: CGFloat, stretch: Bool }
    private var measured: [MeasureKey: CGSize] = [:]
    /// What this box measured is stale: it or something inside it changed (CraftMacRenderer.update).
    func forgetMeasurements() { measured.removeAll(keepingCapacity: true); controlSize = nil; mergedLayoutStyle = nil }
    /// Re-measures this container at its previously cached keys after a descendant changed.
    /// Returns true when every cached outer size stays identical so ancestors need not re-layout.
    func revalidateCachedMeasurements() -> Bool {
        // A vertical ScrollView/FlatList/SectionList has a constant outer measurement
        // independent of its documentView content height; only its inner flow needs layout.
        if (kind == "ScrollView" || kind == "FlatList" || kind == "SectionList"),
           !isHorizontalScroll, control is NSScrollView,
           bounds.width > 0, bounds.height > 0 {
            flow?.needsLayout = true
            return true
        }
        // A SplitView pane root (whether a plain View or a component wrapper) always
        // fills its pane's fixed divider-owned bounds; descendant updates inside the
        // pane cannot change the split's geometry.
        if control === flow, superview is CraftMacSplitPane,
           bounds.width > 0, bounds.height > 0 {
            forgetMeasurements()
            return true
        }
        guard let flow, control === flow, componentRoot == nil,
              bounds.width > 0, bounds.height > 0,
              measuredGeneration == CraftMacBox.measureGeneration,
              !measured.isEmpty else {
            forgetMeasurements()
            return false
        }
        let snapshot = measured
        forgetMeasurements()
        measuredGeneration = CraftMacBox.measureGeneration
        for (key, previous) in snapshot {
            let current = measure(width: key.width, stretch: key.stretch)
            if abs(current.width - previous.width) > 0.01 || abs(current.height - previous.height) > 0.01 {
                return false
            }
        }
        return true
    }
    private var cachedTextLayout: (text: String, font: NSFont, lines: Int, width: CGFloat, height: CGFloat)?
    private var measuredGeneration = -1
    /// A control's own size (a button, a switch, a picker), asked once rather than at every width the box is
    /// measured at: a button answers through SwiftUI's layout on current macOS. Forgotten with the measurements.
    private var controlSize: CGSize?
    var componentRoot: CraftMacBox? { props["data-stx-component-wrapper"] != nil && flow?.boxes.count == 1 && flow?.boxes.first?.kind != "Modal" ? flow?.boxes.first : nil }
    static let componentLayoutKeys = ["width", "height", "minWidth", "minHeight", "maxWidth", "maxHeight", "flex", "flexGrow", "flexShrink", "flexBasis", "alignSelf", "position", "zIndex", "left", "right", "top", "bottom", "margin", "marginTop", "marginRight", "marginBottom", "marginLeft", "marginHorizontal", "marginVertical"]
    /// A component wrapper's style with its root's layout keys merged in, kept as its measurements are (it
    /// depends on the same things): a flex pass asks for each child's several times, and a wrapper's merge
    /// asked its root for its own once per key, so nested wrappers rebuilt their styles many times over.
    private var mergedLayoutStyle: [String: Any]?
    private var mergedGeneration = -1
    var layoutStyle: [String: Any] {
        guard let child = componentRoot else { return style }
        if mergedGeneration == CraftMacBox.measureGeneration, let merged = mergedLayoutStyle { return merged }
        let inner = child.layoutStyle
        var result = style
        for key in Self.componentLayoutKeys where result[key] == nil { result[key] = inner[key] }
        mergedLayoutStyle = result; mergedGeneration = CraftMacBox.measureGeneration
        return result
    }
    override var isFlipped: Bool { true }
    var isPressable: Bool { ["Pressable", "TouchableOpacity", "TouchableHighlight"].contains(kind) }
    private var isPressDisabled: Bool {
        props["disabled"] as? Bool == true || (props["accessibilityState"] as? [String: Any])?["disabled"] as? Bool == true
    }
    override var acceptsFirstResponder: Bool { isPressable && isAccessibilityElement() && !isPressDisabled && !isHiddenOrHasHiddenAncestor }
    // Pointer focus must survive a render without turning selection into keyboard focus.
    private var pointerFocus = false
    private func updatePressFocus(pointer: Bool) {
        pointerFocus = pointer
        let ring: NSFocusRingType = acceptsFirstResponder && !pointer ? .exterior : .none
        if focusRingType != ring {
            focusRingType = ring
            noteFocusRingMaskChanged()
        }
    }
    override func becomeFirstResponder() -> Bool {
        if isPressable {
            let pointer = NSApp.currentEvent?.type == .leftMouseDown
            updatePressFocus(pointer: pointer)
            if !pointer { scrollToVisible(bounds) }
        }
        return super.becomeFirstResponder()
    }
    override var focusRingMaskBounds: NSRect { isPressable ? bounds : super.focusRingMaskBounds }
    override func drawFocusRingMask() {
        guard isPressable else { return super.drawFocusRingMask() }
        let radius = layer?.cornerRadius ?? 0
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
    override func accessibilityChildren() -> [Any]? {
        // A leaf named Pressable (icon/text caption only) behaves like a native
        // NSButton without exposing duplicate static-text children; if it wraps
        // interactive controls, keep them reachable in the accessibility tree (#644).
        if isPressable && isAccessibilityElement() && !hasInteractiveAccessibilityDescendant() {
            return []
        }
        return super.accessibilityChildren()
    }
    private func hasInteractiveAccessibilityDescendant() -> Bool {
        func search(_ view: NSView) -> Bool {
            for child in view.subviews where !child.isHidden {
                if let box = child as? CraftMacBox {
                    if box.isPressable && box.isAccessibilityElement() { return true }
                    if let inner = box.control, inner is NSButton || inner is NSSwitch || inner is NSPopUpButton
                        || inner is NSSegmentedControl || inner is NSSlider || inner is NSDatePicker
                        || inner is CraftMacTable || (inner as? NSTextField)?.isEditable == true {
                        return true
                    }
                }
                if search(child) { return true }
            }
            return false
        }
        return search(self)
    }
    override func accessibilityPerformPress() -> Bool {
        guard acceptsFirstResponder else { return false }
        pressed()
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard acceptsFirstResponder, [36, 49, 76].contains(event.keyCode),
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            return super.keyDown(with: event)
        }
        updatePressFocus(pointer: false)
        if !event.isARepeat { pressed() }
    }

    /// A list drawn on a table rather than as a column of rows (CraftMacTable): decided by its props when the
    /// box is made, and a box is made again when the decision changes.
    static func wantsTable(_ kind: String, _ props: [String: Any]) -> Bool {
        guard kind == "FlatList" || kind == "SectionList", props["table"] as? Bool != false else { return false }
        return props["table"] as? Bool == true || props["selectionMode"] != nil || props["columns"] != nil || props["selectedKeys"] != nil
    }
    let isTable: Bool
    init(id: String, kind: String, renderer: CraftMacRenderer, props: [String: Any] = [:]) {
        self.id = id; self.kind = kind; self.renderer = renderer
        isTable = Self.wantsTable(kind, props)
        super.init(frame: .zero)
        wantsLayer = true
        clipsToBounds = true
        setAccessibilityElement(false)
        switch isTable ? "Table" : kind {
        case "Table": control = CraftMacTable(box: self)
        case "Text":
            let text = NSTextField(wrappingLabelWithString: "")
            text.isSelectable = true; text.maximumNumberOfLines = 0
            control = text
        case "Button", "Link":
            // What `NSButton(title:target:action:)` sets up, without the `sizeToFit` it ends with: a button's
            // size goes through SwiftUI's layout on current macOS, and the box sets its frame anyway.
            let button = CraftMacPushButton(frame: .zero)
            button.setButtonType(.momentaryPushIn); button.bezelStyle = .rounded
            button.lineBreakMode = .byTruncatingTail; button.imageScaling = .scaleProportionallyDown
            button.title = ""; button.target = self; button.action = #selector(pressed)
            control = button
        case "TextInput":
            let input = NSTextField(); input.delegate = self; control = input
        case "Picker":
            let picker = NSPopUpButton(frame: .zero, pullsDown: false)
            picker.target = self; picker.action = #selector(changed); control = picker
        case "Switch":
            // A toggle, as System Settings draws one; a checkbox is the Checkbox primitive's.
            let toggle = NSSwitch(); toggle.target = self; toggle.action = #selector(changed); control = toggle
        case "Checkbox":
            let button = NSButton(checkboxWithTitle: "", target: self, action: #selector(changed)); control = button
        case "SegmentedControl":
            let segments = NSSegmentedControl(labels: [], trackingMode: .selectOne, target: self, action: #selector(segmentChanged))
            segments.segmentStyle = .automatic; control = segments
        case "Slider":
            let slider = NSSlider(value: 0, minValue: 0, maxValue: 1, target: self, action: #selector(slid))
            slider.isContinuous = true; control = slider
        case "DatePicker":
            let picker = NSDatePicker(); picker.target = self; picker.action = #selector(datePicked)
            picker.isBezeled = true; picker.drawsBackground = true; control = picker
        case "Icon", "Image":
            let image = NSImageView(); image.imageScaling = .scaleProportionallyUpOrDown; control = image
        #if CRAFT_MEDIA
        case "Video": control = AVPlayerView()
        #endif
        case "ActivityIndicator": let indicator = NSProgressIndicator(); indicator.style = .spinning; indicator.startAnimation(nil); control = indicator
        case "ScrollView", "FlatList", "SectionList":
            let scroll = CraftMacScrollView()
            scroll.hasVerticalScroller = true
            scroll.hasHorizontalScroller = false
            scroll.autohidesScrollers = true
            scroll.scrollerStyle = .overlay
            scroll.drawsBackground = false
            scroll.borderType = .noBorder
            let content = CraftMacFlow(); content.style = ["flexDirection": "column"]
            scroll.documentView = content; flow = content; control = scroll
            scroll.contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrollBoundsChanged), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        case "Sidebar": control = CraftMacSidebar(box: self)
        case "SplitView": control = CraftMacSplit(box: self)
        case "TabView": control = CraftMacTabView(box: self)
        case "GroupBox", "Box":
            let box = NSBox(frame: .zero)
            box.boxType = .primary
            box.titlePosition = .noTitle
            let content = CraftMacFlow()
            content.style = ["flexDirection": "column"]
            box.contentView = content
            flow = content
            control = box
        case "Separator":
            let sep = NSBox(frame: .zero)
            sep.boxType = .separator
            sep.titlePosition = .noTitle
            control = sep
        case "ColorWell":
            let well = NSColorWell(frame: .zero)
            well.target = self
            well.action = #selector(colorChanged)
            control = well
        case "FontPicker": control = CraftMacFontPicker(box: self)
        case "Terminal": control = CraftMacTerminalView(box: self)
        case "RenderSurface": control = CraftMacRenderSurfaceView(box: self)
        case "Svg": control = CraftMacSvgView()
        #if CRAFT_MAPS
        case "Map": control = CraftMacMapView(box: self)
        #endif
        #if CRAFT_WEBKIT
        case "WebView": control = CraftMacWebHost(box: self)
        #endif
        case "View", "SafeAreaView", "Pressable", "TouchableOpacity", "TouchableHighlight", "KeyboardAvoidingView", "Modal", "FocusGuide":
            let container = CraftMacFlow(); flow = container; control = container
        default:
            let text = NSTextField(labelWithString: "Unsupported native control: \(kind)"); control = text
            renderer.runtime.errors.append("Unsupported native control: \(kind)")
        }
        if let control { control.clipsToBounds = true; addSubview(control) }
    }
    required init?(coder: NSCoder) { fatalError("Native controls are created from STX") }

    func configure(_ node: [String: Any]) {
        controlSize = nil; mergedLayoutStyle = nil
        let previousPanHandler = events["onPan"]
        props = node["props"] as? [String: Any] ?? [:]
        // A fixed-color surface can differ from the window. Let AppKit propagate
        // its appearance to descendants, including menus and field editors.
        let scheme = props["appearance"] as? String
        let overrideName: NSAppearance.Name? = scheme == "dark" ? .darkAqua : scheme == "light" ? .aqua : nil
        if appearance?.name != overrideName { appearance = overrideName.flatMap { NSAppearance(named: $0) } }
        flow?.componentScope = props["data-stx-component-wrapper"] != nil
        style = node["style"] as? [String: Any] ?? [:]
        events = node["events"] as? [String: String] ?? [:]
        if panActive && !isPanEnabled { cancelActivePan(handler: previousPanHandler) }
        let nextHidden = style["display"] as? String == "none" || props["hidden"] as? Bool == true
        if isHidden != nextHidden {
            isHidden = nextHidden
            if !nextHidden { needsLayout = true }
        }
        layer?.borderWidth = number(style["borderWidth"]) ?? 0
        // AppKit views may draw their entire visibleRect, which can extend
        // through adjacent panes on newer macOS releases. Native controls
        // stay inside their authored boxes unless overflow is explicit.
        // A search field draws its focus ring around itself, which this box would cut off.
        clipsToBounds = style["overflow"] as? String != "visible" && props["type"] as? String != "search"
        if let container = control as? CraftMacFlow { container.clipsToBounds = clipsToBounds }
        layer?.masksToBounds = clipsToBounds || (number(style["borderRadius"]) ?? 0) > 0
        let legacyShadow = style["boxShadow"] == nil ? (number(style["shadowOpacity"]) ?? 0) : 0
        let hasStack = [style, style["hoverStyle"] as? [String: Any], style["pressStyle"] as? [String: Any]].contains {
            ($0?["boxShadow"] as? [[String: Any]])?.isEmpty == false
        }
        drawsOutside = legacyShadow > 0 || hasStack
        if drawsOutside {
            // Keep the content clipped independently of the outer shadows.
            layer?.masksToBounds = false; clipsToBounds = false
            if let inner = control, style["overflow"] as? String != "visible", (number(style["borderRadius"]) ?? 0) > 0 {
                inner.wantsLayer = true; inner.layer?.masksToBounds = true
                inner.layer?.cornerRadius = number(style["borderRadius"]) ?? 0
                inner.layer?.cornerCurve = .continuous
            }
        }
        if legacyShadow == 0 && !hasStack { control?.layer?.cornerRadius = 0 }
        if legacyShadow > 0 {
            let offset = style["shadowOffset"] as? [String: Any] ?? [:]
            layer?.shadowOpacity = Float(legacyShadow); layer?.shadowRadius = number(style["shadowRadius"]) ?? 3
            layer?.shadowOffset = CGSize(width: number(offset["width"]) ?? 0, height: -(number(offset["height"]) ?? 1))
            layer?.shadowColor = CraftMacColor.parse(style["shadowColor"], fallback: .black).cgColor
        } else { layer?.shadowOpacity = 0; layer?.shadowPath = nil }
        layer?.cornerCurve = .continuous
        for edge in ["Top", "Right", "Bottom", "Left"] {
            let hidden = (number(style["border\(edge)Width"]) ?? 0) <= 0
            // An edge's layer is made the first time it shows: most boxes never draw one, and four hidden
            // layers on every box still cost Core Animation a commit each. An input makes its four at once,
            // as it always did, since swapping its control later puts the new one above layers made before.
            if edgeBorders[edge] == nil, hidden, kind != "TextInput" { continue }
            let border = edgeBorders[edge] ?? CALayer()
            if edgeBorders[edge] == nil { edgeBorders[edge] = border; layer?.addSublayer(border) }
            border.backgroundColor = CraftMacColor.parse(style["borderColor"], fallback: .separatorColor).cgColor
            border.isHidden = hidden
        }
        if let name = (props["material"] as? String ?? style["material"] as? String), !name.isEmpty {
            if material == nil { let effect = NSVisualEffectView(); effect.state = .followsWindowActiveState; addSubview(effect, positioned: .below, relativeTo: control); material = effect }
            // Chrome shows the desktop through it; a floating surface (a command bar, a popover, Liquid Glass) blurs the window's own content.
            let materials: [String: NSVisualEffectView.Material] = ["sidebar": .sidebar, "header": .headerView, "window": .windowBackground, "titlebar": .titlebar,
                "popover": .popover, "menu": .menu, "hud": .hudWindow, "sheet": .sheet, "underPage": .underPageBackground,
                "glass": .hudWindow, "ultraThin": .hudWindow, "thin": .popover, "regular": .sidebar, "thick": .windowBackground]
            material?.material = materials[name] ?? .headerView
            material?.blendingMode = ["popover", "menu", "hud", "sheet", "glass", "ultraThin", "thin"].contains(name) ? .withinWindow : .behindWindow
            if name == "hud" || name == "glass" { material?.state = .active }
        } else { material?.removeFromSuperview(); material = nil }
        if let anim = style["animation"] as? [String: Any], let animName = anim["name"] as? String, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let duration = max(0.2, ((anim["durationMs"] as? NSNumber)?.doubleValue ?? 1500.0) / 1000.0)
            let key = "craft.native.anim.\(animName)"
            if layer?.animation(forKey: key) == nil {
                if animName == "pulse" {
                    let a = CABasicAnimation(keyPath: "opacity")
                    a.fromValue = 1.0; a.toValue = 0.42; a.duration = duration / 2; a.autoreverses = true; a.repeatCount = .infinity
                    layer?.add(a, forKey: key)
                } else if animName == "spin" {
                    let a = CABasicAnimation(keyPath: "transform.rotation.z")
                    a.fromValue = 0.0; a.toValue = Double.pi * 2; a.duration = duration; a.repeatCount = .infinity
                    layer?.add(a, forKey: key)
                } else if animName == "ping" {
                    let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 1.0; s.toValue = 1.85
                    let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.7; o.toValue = 0.0
                    let g = CAAnimationGroup(); g.animations = [s, o]; g.duration = duration; g.repeatCount = .infinity
                    layer?.add(g, forKey: key)
                } else if animName == "shimmer" {
                    let a = CABasicAnimation(keyPath: "opacity")
                    a.fromValue = 0.35; a.toValue = 0.85; a.duration = duration / 2; a.autoreverses = true; a.repeatCount = .infinity
                    layer?.add(a, forKey: key)
                }
            }
        }
        let identifier = props["testID"] as? String ?? props["testId"] as? String ?? props["accessibilityIdentifier"] as? String ?? id
        let label = props["accessibilityLabel"] as? String ?? props["aria-label"] as? String ?? props["title"] as? String
        let accessibilityHidden = props["accessibilityHidden"] as? Bool == true
        let controlLabel = accessibilityHidden || isHidden ? nil : label
        if isPressable {
            // The box handles presses. Expose a named action without replacing its styled children.
            let explicitRole = props["accessibilityRole"] as? String
            let roleFallback = (explicitRole == "button" || explicitRole == "link")
                ? nativeText(node).trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let resolvedLabel = (label?.isEmpty == false ? label : nil) ?? (roleFallback.isEmpty ? nil : roleFallback)
            let namedAction = events["onPress"] != nil && resolvedLabel != nil && !accessibilityHidden && !isHidden
            setAccessibilityElement(namedAction)
            setAccessibilityIdentifier(namedAction ? identifier : nil)
            setAccessibilityRole(namedAction ? (explicitRole == "link" ? .link : .button) : nil)
            setAccessibilityLabel(namedAction ? resolvedLabel : nil)
            setAccessibilityEnabled(!isPressDisabled)
            updatePressFocus(pointer: pointerFocus)
            if window?.firstResponder === self, !acceptsFirstResponder { window?.makeFirstResponder(nil) }
            control?.setAccessibilityIdentifier(namedAction ? nil : identifier)
            control?.setAccessibilityLabel(namedAction ? nil : controlLabel)
        } else {
            control?.setAccessibilityIdentifier(identifier)
            control?.setAccessibilityLabel(controlLabel)
            // AppKit exposes NSControl's NSCell (NSButtonCell, NSTextFieldCell, etc.)
            // in the window accessibility tree rather than the NSControl view itself (#644).
            if let cell = (control as? NSControl)?.cell {
                cell.setAccessibilityIdentifier(identifier)
                cell.setAccessibilityLabel(controlLabel)
            }
        }
        let tooltip = props["tooltip"] as? String ?? props["title"] as? String
        if self.toolTip != tooltip { self.toolTip = tooltip }
        if let control, control.toolTip != tooltip { control.toolTip = tooltip }
        let size: NSControl.ControlSize
        switch props["controlSize"] as? String {
        case "mini": size = .mini
        case "small": size = .small
        case "large": size = .large
        default: size = .regular
        }
        if kind != "Text", let native = control as? NSControl, native.controlSize != size { native.controlSize = size }
        var resolvedFont: NSFont?
        func boxFont() -> NSFont {
            if let cached = resolvedFont { return cached }
            let fontSize = number(style["fontSize"]) ?? NSFont.systemFontSize(for: size)
            let weightString = (style["fontWeight"] as? String)?.lowercased() ?? ""
            let weightValue = number(style["fontWeight"]) ?? CGFloat(Double(weightString) ?? 0)
            let weight: NSFont.Weight
            if weightString == "bold" || weightValue >= 700 { weight = .bold }
            else if weightString == "semibold" || weightValue >= 600 { weight = .semibold }
            else if weightString == "medium" || weightValue >= 500 { weight = .medium }
            else if weightString == "light" || (weightValue > 0 && weightValue <= 300) { weight = .light }
            else { weight = .regular }
            let family = (style["fontFamily"] as? String)?.lowercased() ?? ""
            let fontVariant = (style["fontVariant"] as? [String]) ?? []
            var font: NSFont
            if family.contains("mono") {
                font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: weight)
            } else if fontVariant.contains("tabular-nums") {
                font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight)
            } else if family == "rounded", let rounded = NSFont.systemFont(ofSize: fontSize, weight: weight).fontDescriptor.withDesign(.rounded) {
                font = NSFont(descriptor: rounded, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: weight)
            } else {
                font = NSFont.systemFont(ofSize: fontSize, weight: weight)
            }
            if (style["fontStyle"] as? String)?.lowercased() == "italic" {
                font = NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(.italic), size: fontSize) ?? font
            }
            resolvedFont = font
            return font
        }
        if let text = control as? NSTextField, kind == "Text" {
            let font = boxFont()
            let nextText = props["text"] as? String ?? nativeText(node)
            let nextLines = max(0, craftNativeNumber(props["numberOfLines"])?.intValue ?? 0)
            if text.stringValue != nextText || text.font != font || text.maximumNumberOfLines != nextLines {
                cachedTextLayout = nil
            }
            text.stringValue = nextText
            text.font = font; text.textColor = CraftMacColor.parse(style["color"])
            if let line = style["textDecorationLine"] as? String, line == "line-through" || line == "underline" {
                let attributed = NSMutableAttributedString(string: text.stringValue, attributes: [.font: font, .foregroundColor: CraftMacColor.parse(style["color"]), line == "underline" ? .underlineStyle : .strikethroughStyle: NSUnderlineStyle.single.rawValue])
                text.attributedStringValue = attributed
            }
            text.alignment = style["textAlign"] as? String == "center" ? .center : style["textAlign"] as? String == "right" ? .right : .left
            text.maximumNumberOfLines = nextLines
            text.lineBreakMode = nextLines == 1 ? .byTruncatingTail : .byWordWrapping
            text.cell?.truncatesLastVisibleLine = nextLines > 1
        }
        if let toggle = control as? NSSwitch {
            toggle.state = (props["value"] as? Bool ?? props["checked"] as? Bool ?? false) ? .on : .off
            toggle.isEnabled = props["disabled"] as? Bool != true
            if let label { toggle.setAccessibilityLabel(label) }
        }
        if let button = control as? NSButton, !(button is NSPopUpButton) {
            let font = boxFont()
            let variant = props["variant"] as? String ?? ""
            let bezelProp = props["bezelStyle"] as? String ?? ""
            let isHelpButton = (kind == "Button" || kind == "Link")
                && (variant == "help" || bezelProp == "help" || bezelProp == "helpButton")
            let title = props["title"] as? String ?? nativeText(node)
            button.title = (isHelpButton || props["iconOnly"] as? Bool == true) ? "" : title
            let fallbackLabel = isHelpButton && title.isEmpty ? "Help" : title
            let buttonLabel = accessibilityHidden || isHidden ? nil : (label?.isEmpty == false ? label : fallbackLabel)
            button.setAccessibilityLabel(buttonLabel)
            button.cell?.setAccessibilityLabel(buttonLabel)
            button.cell?.setAccessibilityIdentifier(identifier)
            button.font = font
            button.alignment = style["textAlign"] as? String == "left" ? .left : style["textAlign"] as? String == "right" ? .right : .center
            button.isEnabled = props["disabled"] as? Bool != true
            if kind == "Switch" || kind == "Checkbox" { button.state = (props["value"] as? Bool ?? props["checked"] as? Bool ?? false) ? .on : .off }
            if isHelpButton {
                button.bezelStyle = .helpButton
                button.isBordered = true
            } else if kind != "Checkbox" {
                button.bezelStyle = variant == "toolbar" ? .texturedRounded : .rounded
                // macOS draws a bezel at a height of its own and picks the title colour on it, so on a button with a
                // fill it is a strip across the middle. The box draws that fill, and the button only its title.
                button.isBordered = !["toolbar", "ghost"].contains(variant) && !drawsOwnFill
            }
            let primary = variant == "primary"
            updateButtonTint()
            if let symbol = props["symbol"] as? String {
                button.image = CraftMacSymbols.image(symbol, description: button.title)
                button.imagePosition = button.title.isEmpty ? .imageOnly : .imageLeading
            } else if isHelpButton {
                button.image = nil
            }
            if button.image != nil { button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: number(style["fontSize"]) ?? 16, weight: .regular) }
            button.bezelColor = primary && button.isEnabled && button.isBordered ? .controlAccentColor : nil
            if variant == "danger" { button.contentTintColor = .systemRed }
        }
        if kind == "TextInput" {
            configureInput(font: boxFont())
            // `autoFocus` takes the keyboard when it turns on (a command bar opening); `selectTextOnFocus` then selects it all.
            let focus = props["autoFocus"] as? Bool == true
            if focus && !wantedFocus {
                DispatchQueue.main.async { [weak self] in
                    guard let self, let window = self.window, let target = (self.control as? NSScrollView)?.documentView ?? self.control else { return }
                    window.makeFirstResponder(target)
                    if self.props["selectTextOnFocus"] as? Bool == true { (target as? NSTextField)?.currentEditor()?.selectAll(nil) ?? (target as? NSTextView)?.selectAll(nil) }
                }
            }
            wantedFocus = focus
            // `suggestions` (even an empty array) turns the list on; a field without it keeps its plain keys.
            if props["suggestions"] is [Any], props["multiline"] as? Bool != true, let field = control as? NSTextField {
                if suggestions == nil { suggestions = CraftMacSuggestions(box: self) }
                suggestions?.configure(field: field, props: props)
            } else if let list = suggestions { list.close(); suggestions = nil }
        }
        if let picker = control as? NSPopUpButton {
            // `items` ({ label, value, disabled }) as on iOS and Android; `options` is the spelling macOS had first.
            let rawOptions = props["items"] as? [[String: Any]] ?? props["options"] as? [[String: Any]] ?? (node["children"] as? [[String: Any]] ?? []).map { child in
                ["value": (child["props"] as? [String: Any])?["value"] ?? nativeText(child), "label": nativeText(child)]
            }
            let old = picker.itemArray.map { $0.representedObject as? String ?? "" }
            let new = rawOptions.map { String(describing: $0["value"] ?? "") }
            let labels = rawOptions.map { $0["label"] as? String ?? "" }
            if old != new || picker.itemTitles != labels {
                picker.removeAllItems()
                for (index, title) in labels.enumerated() {
                    // addItem(withTitle:) collapses duplicate display names. IDs, not titles, identify rows.
                    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
                    item.representedObject = new[index]
                    picker.menu?.addItem(item)
                }
            }
            // AppKit enables every item that has an action to send unless the menu leaves that to its owner.
            picker.menu?.autoenablesItems = false
            for (index, option) in rawOptions.enumerated() { picker.item(at: index)?.isEnabled = option["disabled"] as? Bool != true }
            if let value = props["value"] ?? props["selectedValue"], let index = new.firstIndex(of: String(describing: value)) { picker.selectItem(at: index) }
            picker.isEnabled = props["disabled"] as? Bool != true
        }
        if let image = control as? NSImageView {
            if kind == "Icon" { image.image = CraftMacSymbols.image(props["symbol"] as? String ?? props["name"] as? String ?? "questionmark", description: label); image.contentTintColor = CraftMacColor.parse(style["color"]) }
            else { configureImage(image) }
        }
        #if CRAFT_MEDIA
        if let video = control as? AVPlayerView {
            let source = props["source"] as? String ?? props["src"] as? String ?? ""
            if source != imageSource {
                video.player?.pause()
                video.player = nil
                imageSource = source
                if !source.isEmpty, let url = renderer?.runtime.network.request(["url": source])?.url {
                    video.player = AVPlayer(url: url); video.controlsStyle = .inline
                    if props["autoplay"] as? Bool == true { video.player?.play() }
                }
            }
        }
        #endif
        if let sidebar = control as? CraftMacSidebar { sidebar.configure(props) }
        if let split = control as? CraftMacSplit { split.configure(props) }
        if let tabView = control as? CraftMacTabView { tabView.configure(props) }
        if let nsBox = control as? NSBox { configureGroupBox(nsBox, font: boxFont(), label: label, identifier: identifier) }
        if let well = control as? NSColorWell { configureColorWell(well, label: label, identifier: identifier) }
        if let fontPicker = control as? CraftMacFontPicker { fontPicker.configure(props, label: label, identifier: identifier) }
        if let terminal = control as? CraftMacTerminalView { terminal.configure(props) }
        if let surface = control as? CraftMacRenderSurfaceView { surface.configure(props: props, events: events) }
        if let segments = control as? NSSegmentedControl { configureSegments(segments, font: boxFont()) }
        if let slider = control as? NSSlider { configureSlider(slider) }
        if let picker = control as? NSDatePicker { configureDatePicker(picker) }
        #if CRAFT_MAPS
        if let map = control as? CraftMacMapView { map.configure(props: props, children: node["children"] as? [Any] ?? []) }
        #endif
        if let drawing = control as? CraftMacSvgView {
            let previousBox = drawing.viewBox
            drawing.drawing = node
            drawing.configureAccessibility(label: label)
            if drawing.viewBox != previousBox { forgetMeasurements() }
        }
        let dropTarget = events["onDrop"] != nil || events["onDragOver"] != nil
        if dropTarget != acceptsDrops {
            acceptsDrops = dropTarget
            if dropTarget { registerForDraggedTypes([Self.dragType, .URL, .fileURL]) } else { unregisterDraggedTypes() }
        }
        let tracksMove = events["onHoverMove"] != nil || events["onPointerMove"] != nil
        let wantedHover = style["hoverStyle"] is [String: Any] || style["pressStyle"] is [String: Any] || events["onHoverChange"] != nil || tracksMove
        if wantedHover != (hoverArea != nil) || (wantedHover && tracksMove != hoverTracksMove) {
            updateTrackingAreas()
        }
        applyAppearance(animated: configuredOnce)
        updateSkeletonAnimations()
        updateHoldConfirm()
        configuredOnce = true
        #if CRAFT_WEBKIT
        if let web = control as? CraftMacWebHost { web.show(props["tab"] as? String) }
        #endif
        if let scroll = control as? CraftMacScrollView {
            let horiz = isHorizontalScroll
            scroll.horizontalOnly = horiz
            // AppKit insets a scroll view under a transparent title bar by the bar's height. A strip that
            // only scrolls sideways could never scroll that back, and its content hung below its own frame.
            scroll.automaticallyAdjustsContentInsets = !horiz
            if horiz { scroll.contentInsets = NSEdgeInsetsZero }
            let showH = (props["showsHorizontalScrollIndicator"] as? Bool) ?? false
            let showV = (props["showsVerticalScrollIndicator"] as? Bool) ?? true
            scroll.hasHorizontalScroller = (horiz || minimumDocumentWidth > 0) && showH
            scroll.hasVerticalScroller = !horiz && showV
            scroll.horizontalScrollElasticity = horiz || minimumDocumentWidth > 0 ? .automatic : .none
            scroll.verticalScrollElasticity = horiz ? .none : .automatic
            if horiz, style["flexDirection"] == nil {
                var rowStyle = style
                rowStyle["flexDirection"] = "row"
                flow?.style = rowStyle
            } else {
                flow?.style = style
            }
        } else {
            flow?.style = style
        }
        needsLayout = true
    }

    // A vertical document can also overflow horizontally, e.g. a board with many lanes.
    // Unlike a horizontal strip, keep both scrollers and vertical wheel events.
    private var minimumDocumentWidth: CGFloat {
        let container = props["contentContainerStyle"] as? [String: Any]
        guard let width = number(container?["minWidth"]), width.isFinite else { return 0 }
        return max(0, width)
    }

    var isHorizontalScroll: Bool {
        guard kind == "ScrollView" || kind == "FlatList" || kind == "SectionList" else { return false }
        if let raw = props["horizontal"] {
            if let b = raw as? Bool { return b }
            if let s = raw as? String { return s.isEmpty || s.lowercased() == "true" || s == "1" }
        }
        return style["flexDirection"] as? String == "row"
    }

    private func configureInput(font: NSFont) {
        let multiline = props["multiline"] as? Bool == true
        if multiline, !(control is NSScrollView) {
            control?.removeFromSuperview()
            let scroll = NSScrollView(); scroll.drawsBackground = true; scroll.backgroundColor = .textBackgroundColor; scroll.hasVerticalScroller = true
            scroll.borderType = .bezelBorder
            let text = CraftMacTextView(); text.isRichText = false; text.delegate = self; text.font = font; text.isVerticallyResizable = true; text.isHorizontallyResizable = false
            text.textContainerInset = CGSize(width: 5, height: 6)
            text.autoresizingMask = [.width]; text.textContainer?.widthTracksTextView = true
            scroll.documentView = text; control = scroll; addSubview(scroll)
        } else if !multiline, let current = control as? NSTextField {
            let search = props["type"] as? String == "search"
            let secure = props["secureTextEntry"] as? Bool == true || props["type"] as? String == "password"
            if (search && !(current is NSSearchField)) || (secure && !(current is NSSecureTextField)) {
                current.removeFromSuperview()
                let field: NSTextField = search ? NSSearchField() : NSSecureTextField()
                field.controlSize = current.controlSize
                field.setAccessibilityLabel(current.accessibilityLabel())
                field.toolTip = current.toolTip
                field.delegate = self; control = field; addSubview(field)
            }
        }
        let value = props["value"] as? String ?? ""
        if let text = (control as? NSScrollView)?.documentView as? NSTextView {
            if let scroll = control as? NSScrollView {
                let bordered = props["bordered"] as? Bool ?? true
                scroll.borderType = bordered ? .bezelBorder : .noBorder
                scroll.drawsBackground = bordered
                text.drawsBackground = bordered
            }
            if text.string != value { text.string = value }
            // `selection` ({ start, end }) moves the caret, e.g. after a formatting action changed the text.
            if let want = props["selection"] as? [String: Any], let start = number(want["start"]), let end = number(want["end"]) {
                let length = (text.string as NSString).length
                let range = NSRange(location: min(Int(start), length), length: max(0, min(Int(end), length) - min(Int(start), length)))
                if text.selectedRange() != range { lastSelection = "\(range.location):\(range.length)"; text.setSelectedRange(range) }
            }
            text.isEditable = props["disabled"] as? Bool != true
            // Assigning `font` restyles the whole text, so a markdown editor only does it when the base font changes.
            if let editor = text as? CraftMacTextView, props["markdown"] as? Bool == true {
                if editor.baseFont != font { editor.baseFont = font; editor.font = font; editor.lastStyled = "\u{0}" }
            } else { (text as? CraftMacTextView)?.baseFont = nil; text.font = font }
            if let editor = text as? CraftMacTextView { let markdown = props["markdown"] as? Bool == true
                if editor.markdown != markdown || (markdown && editor.string != editor.lastStyled) { editor.markdown = markdown; editor.restyle(); editor.lastStyled = editor.string }
                editor.placeholder = props["placeholder"] as? String ?? ""; editor.ghost = props["ghostText"] as? String ?? ""; editor.needsDisplay = true }
            text.setAccessibilityIdentifier(props["testID"] as? String ?? props["testId"] as? String ?? id)
            text.setAccessibilityLabel(props["accessibilityLabel"] as? String ?? props["placeholder"] as? String ?? "Message")
        } else if let field = control as? NSTextField {
            if field.stringValue != value { field.stringValue = value }
            field.font = font; field.isEnabled = props["disabled"] as? Bool != true
            // A field the style colours (a light address pill in a dark window) follows it, placeholder included.
            if style["color"] != nil {
                let color = CraftMacColor.parse(style["color"])
                field.textColor = color
                field.placeholderAttributedString = (props["placeholder"] as? String).map { NSAttributedString(string: $0, attributes: [.foregroundColor: color.withAlphaComponent(0.5), .font: font]) }
            } else {
                field.textColor = .labelColor
                field.placeholderString = props["placeholder"] as? String
            }
            let customBorder = (number(style["borderWidth"]) ?? 0) > 0
            let explicitBordered = props["bordered"] as? Bool
            if let bordered = explicitBordered {
                field.isBordered = bordered
                field.drawsBackground = bordered
                field.focusRingType = bordered ? .default : .none
                drawsFieldFocus = false
            } else if customBorder && !(field is NSSearchField) {
                // When the enclosing CraftMacBox draws its own rounded border, suppress AppKit's
                // rectangular bezel and focus ring so the input does not render double borders.
                // The box draws the focus ring instead, so keyboard focus stays visible.
                field.isBordered = false
                field.drawsBackground = false
                field.focusRingType = .none
                drawsFieldFocus = true
            } else { drawsFieldFocus = false }
            if !field.isBordered, !(field is NSSearchField) {
                field.cell?.usesSingleLineMode = true
                field.cell?.isScrollable = true
            }
            let fieldIdentifier = props["testID"] as? String ?? props["testId"] as? String ?? props["accessibilityIdentifier"] as? String ?? id
            let fieldLabel = (props["accessibilityHidden"] as? Bool == true || isHidden)
                ? nil
                : (props["accessibilityLabel"] as? String ?? props["aria-label"] as? String ?? props["title"] as? String)
            field.setAccessibilityIdentifier(fieldIdentifier)
            field.cell?.setAccessibilityIdentifier(fieldIdentifier)
            if let fieldLabel {
                field.setAccessibilityLabel(fieldLabel)
                field.cell?.setAccessibilityLabel(fieldLabel)
            }
        }
        watchFieldFocus()
    }

    private func applyImageContent(_ image: NSImageView, decoded: NSImage?) {
        let fit = (props["objectFit"] as? String ?? props["resizeMode"] as? String ?? style["objectFit"] as? String ?? "").lowercased()
        image.wantsLayer = true
        image.layer?.masksToBounds = true
        if fit == "cover", let decoded, let cg = decoded.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            image.image = nil
            image.layer?.contents = cg
            image.layer?.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
            image.layer?.contentsGravity = .resizeAspectFill
            return
        }
        image.layer?.contents = nil
        if fit == "fill" || fit == "stretch" {
            image.imageScaling = .scaleAxesIndependently
        } else {
            image.imageScaling = .scaleProportionallyUpOrDown
        }
        image.image = decoded
    }

    private func configureImage(_ image: NSImageView) {
        let source = props["source"] as? String ?? props["src"] as? String ?? (props["source"] as? [String: Any])?["uri"] as? String ?? ""
        if source == imageSource {
            if let cached = CraftMacImageCache.shared.object(forKey: source as NSString) {
                applyImageContent(image, decoded: cached)
            }
            return
        }
        imageSource = source; cancelImageTask(); applyImageContent(image, decoded: nil)
        guard !source.isEmpty else { return }
        let cacheKey = source as NSString
        if let cached = CraftMacImageCache.shared.object(forKey: cacheKey) {
            applyImageContent(image, decoded: cached)
            fire("onLoad")
            return
        }
        if source.hasPrefix("bundle://") {
            let relative = String(source.dropFirst("bundle://".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !relative.isEmpty, !relative.contains(".."), !relative.contains("\\") else { fire("onError"); return }
            let loaded: NSImage? = {
                if relative == "AppIcon" { return NSImage(named: NSImage.Name("AppIcon")) ?? NSApp.applicationIconImage }
                if let resourceRoot = Bundle.main.resourceURL?.standardizedFileURL {
                    let prefix = resourceRoot.path.hasSuffix("/") ? resourceRoot.path : resourceRoot.path + "/"
                    let direct = resourceRoot.appendingPathComponent(relative).standardizedFileURL
                    if direct.path.hasPrefix(prefix), FileManager.default.fileExists(atPath: direct.path) {
                        return NSImage(contentsOf: direct)
                    }
                }
                let base = URL(fileURLWithPath: relative)
                let ext = base.pathExtension
                let name = ext.isEmpty ? base.lastPathComponent : base.deletingPathExtension().lastPathComponent
                if let url = Bundle.main.url(forResource: name, withExtension: ext.isEmpty ? nil : ext) {
                    return NSImage(contentsOf: url)
                }
                return NSImage(named: NSImage.Name(relative))
            }()
            if let loaded {
                CraftMacImageCache.shared.setObject(loaded, forKey: cacheKey, cost: 1)
                applyImageContent(image, decoded: loaded)
                fire("onLoad")
            } else {
                fire("onError")
            }
            return
        }
        if source.hasPrefix("data:") {
            CraftMacImageCache.decodeQueue.async { [weak self, weak image] in
                guard let encoded = source.split(separator: ",", maxSplits: 1).last,
                      let data = Data(base64Encoded: String(encoded)),
                      data.count <= CraftMacImageCache.maxBytes,
                      let (decoded, cost) = CraftMacImageCache.decode(data) else {
                    DispatchQueue.main.async {
                        guard let self, self.imageSource == source else { return }
                        self.fire("onError")
                    }
                    return
                }
                CraftMacImageCache.shared.setObject(decoded, forKey: cacheKey, cost: cost)
                DispatchQueue.main.async {
                    guard let self, self.imageSource == source, let image else { return }
                    self.applyImageContent(image, decoded: decoded)
                    self.fire("onLoad")
                }
            }
            return
        }
        guard let network = renderer?.runtime.network, let request = network.request(["url": source]) else { return }
        let taskId = CraftMacImageCache.TaskId()
        let task = network.session.dataTask(with: request) { [weak self, weak image, weak transport = craftImageTransport(network)] data, response, error in
            transport?.cleanupRedirectState(for: taskId.value)
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data,
                  !data.isEmpty,
                  data.count <= CraftMacImageCache.maxBytes,
                  let (decoded, cost) = CraftMacImageCache.decode(data) else {
                DispatchQueue.main.async {
                    guard let self, self.imageSource == source else { return }
                    self.imageTask = nil
                    self.fire("onError")
                }
                return
            }
            CraftMacImageCache.shared.setObject(decoded, forKey: cacheKey, cost: cost)
            DispatchQueue.main.async {
                guard let self, self.imageSource == source, let image else { return }
                self.imageTask = nil
                self.applyImageContent(image, decoded: decoded)
                self.fire("onLoad")
            }
        }
        taskId.value = task.taskIdentifier
        imageTask = task
        network.resume(task)
    }

    /// `style` with the pointer's layers on top: `hoverStyle` while hovered, `pressStyle` while pressed.
    var appearanceStyle: [String: Any] {
        var look = style
        if hovering, let hover = style["hoverStyle"] as? [String: Any] { hover.forEach { look[$0.key] = $0.value } }
        if pressing, let press = style["pressStyle"] as? [String: Any] { press.forEach { look[$0.key] = $0.value } }
        return look
    }

    /// Whether the box has a shadow or ring, now or on hover or press: it is drawn outside the box, so only the content is clipped.
    private var drawsOutside = false
    /// AppKit makes a view clip whenever its layer is given a corner radius, which cut the ring off a rounded box.
    private func setCornerRadius(_ radius: CGFloat) {
        layer?.cornerRadius = radius
        if drawsOutside, clipsToBounds { clipsToBounds = false }
    }

    private func resolvedCornerRadius(for look: [String: Any]) -> CGFloat {
        // A box with no width or height has no corners: Core Animation paints a radius left on it outside its bounds.
        min(max(0, number(look["borderRadius"]) ?? 0), max(0, min(bounds.width, bounds.height) / 2))
    }

    private func applyCornerRadius(_ look: [String: Any], _ duration: CFTimeInterval) {
        guard let layer else { return }
        let target = resolvedCornerRadius(for: look)
        let from = (layer.presentation() ?? layer).cornerRadius
        if !drawsOutside {
            // From the radius as authored: a box styled before it has a size must still clip once it gets one.
            layer.masksToBounds = clipsToBounds || (number(look["borderRadius"]) ?? 0) > 0
        }
        if duration > 0, abs(from - target) > 0.01 {
            let animation = CABasicAnimation(keyPath: "cornerRadius")
            animation.fromValue = from; animation.toValue = target; animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: "cornerRadius")
            if let gradient {
                let gradientAnim = CABasicAnimation(keyPath: "cornerRadius")
                gradientAnim.fromValue = (gradient.presentation() ?? gradient).cornerRadius
                gradientAnim.toValue = target; gradientAnim.duration = duration
                gradientAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                gradient.add(gradientAnim, forKey: "cornerRadius")
            }
            if let inner = control?.layer, inner.masksToBounds {
                let innerAnim = CABasicAnimation(keyPath: "cornerRadius")
                innerAnim.fromValue = (inner.presentation() ?? inner).cornerRadius
                innerAnim.toValue = target; innerAnim.duration = duration
                innerAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                inner.add(innerAnim, forKey: "cornerRadius")
            }
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        setCornerRadius(target)
        gradient?.cornerRadius = target
        if let inner = control?.layer, inner.masksToBounds { inner.cornerRadius = target }
        if layer.shadowOpacity > 0, bounds.width > 0, bounds.height > 0 {
            let nextShadow = CGPath(roundedRect: bounds, cornerWidth: target, cornerHeight: target, transform: nil)
            if duration > 0, let fromShadow = (layer.presentation() ?? layer).shadowPath, fromShadow != nextShadow {
                let shadowAnim = CABasicAnimation(keyPath: "shadowPath")
                shadowAnim.fromValue = fromShadow; shadowAnim.toValue = nextShadow; shadowAnim.duration = duration
                shadowAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(shadowAnim, forKey: "shadowPath")
            }
            layer.shadowPath = nextShadow
        }
        CATransaction.commit()
    }

    /// What the box is filled with. A disabled primary button gives its fill up, as the system's own does:
    /// AppKit draws a disabled title in a dark grey of its own, which nobody could read on the fill.
    var fillColor: NSColor {
        if kind == "Button", props["variant"] as? String == "primary", props["disabled"] as? Bool == true { return .clear }
        return CraftMacColor.parse(appearanceStyle["backgroundColor"], fallback: .clear)
    }

    /// Whether the box paints this primary button, which then goes without the system's bezel.
    var drawsOwnFill: Bool { kind == "Button" && props["variant"] as? String == "primary" && fillColor.alphaComponent > 0 }

    // AppKit removes the accent bezel when a window resigns key. A fixed light
    // title would then disappear against the inactive light-mode button.
    func updateButtonTint() {
        guard let button = control as? NSButton, !(button is NSPopUpButton) else { return }
        let primary = props["variant"] as? String == "primary"
        // A button with a fill of its own keeps it, and so keeps its title colour, in a window that is not key.
        let filled = fillColor.alphaComponent > 0
        let inactive = primary && !filled && (window?.isKeyWindow == false || !button.isEnabled)
        let title = CraftMacColor.parse(style["color"], fallback: primary ? .white : .controlAccentColor)
        let tint = inactive ? NSColor.controlTextColor : title
        button.contentTintColor = tint
        guard kind == "Button" || kind == "Link", !button.title.isEmpty, primary || style["color"] != nil else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = button.alignment
        paragraph.lineBreakMode = button.lineBreakMode
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [
            .font: button.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize), .foregroundColor: tint, .paragraphStyle: paragraph,
        ])
    }

    /// Background, border, cornerRadius, opacity, gradient, transform, and text colour, eased over `transitionDuration` (ms) when it changes (#664).
    func applyAppearance(animated: Bool) {
        let look = appearanceStyle
        let allowTransition = animated && renderer?.hasPendingAnimationTransaction != true && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let rawDuration = allowTransition ? (number(style["transitionDuration"]) ?? 0) / 1000 : 0
        let duration: CFTimeInterval = rawDuration.isFinite && rawDuration > 0 ? min(Double(rawDuration), 10) : 0
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            ease("backgroundColor", to: fillColor.cgColor, duration)
            ease("borderColor", to: CraftMacColor.parse(look["borderColor"], fallback: .separatorColor).cgColor, duration)
            applyGradient(look, duration)
            let shadows = look["boxShadow"] as? [[String: Any]] ?? []
            if !shadows.isEmpty || !boxShadows.isEmpty {
                let blended = shadows.reversed().map { CraftBoxShadow.mode($0) != .normal }
                if boxShadows.map({ $0.host != nil }) != blended {
                    for shadow in boxShadows {
                        shadow.host?.removeFromSuperview()
                        shadow.layer.removeFromSuperlayer()
                    }
                    boxShadows = blended.map { CraftBoxShadow(blended: $0) }
                    // Insert the AppKit views first, then interleave normal shadows in paint order.
                    for shadow in boxShadows {
                        if let host = shadow.host { addSubview(host, positioned: .below, relativeTo: control) }
                    }
                    for (i, shadow) in boxShadows.enumerated() where shadow.host == nil {
                        layer?.insertSublayer(shadow.layer, at: UInt32(i + (gradient == nil ? 0 : 1)))
                    }
                }
                for (shadow, spec) in zip(boxShadows, shadows.reversed()) { shadow.configure(spec) }
                needsLayout = true
            }
            if kind == "Text", let text = control as? NSTextField, style["hoverStyle"] != nil || style["pressStyle"] != nil {
                text.textColor = CraftMacColor.parse(look["color"])
            }
        }
        applyCornerRadius(look, duration)
        let opacity = min(max(number(look["opacity"]) ?? 1, 0), 1)
        if duration > 0, abs(alphaValue - opacity) > 0.001 {
            NSAnimationContext.runAnimationGroup { context in context.duration = duration; animator().alphaValue = opacity }
        } else { alphaValue = opacity }
        applyTransform(look, duration: duration)
    }

    /// Applies `transform`, `transformOrigin` (`layer.anchorPoint` with frame
    /// compensation), and 3D `perspective` (`CATransform3D.m34`) on macOS (#665),
    /// easing `layer.transform` when `duration > 0` (#664).
    func applyTransform(_ look: [String: Any], duration: CFTimeInterval = 0) {
        guard let layer else { return }
        let transforms = look["transform"] as? [[String: Any]] ?? []
        let hasTransformOrigin = look["transformOrigin"] != nil && !(look["transformOrigin"] is NSNull)
        var perspective = CraftMacTransformOrigin.parsePerspective(look["perspective"])
        for entry in transforms {
            if let value = CraftMacTransformOrigin.parsePerspective(entry["perspective"]) { perspective = value }
        }
        if transforms.isEmpty && !hasTransformOrigin && perspective == nil {
            if CATransform3DIsIdentity(layer.transform) && layer.anchorPoint == .zero {
                if duration <= 0 || CATransform3DIsIdentity((layer.presentation() ?? layer).transform) {
                    return
                }
            }
        }
        let fromTransform = (layer.presentation() ?? layer).transform
        let targetTransform: CATransform3D
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DIdentity
        if !transforms.isEmpty || hasTransformOrigin || perspective != nil {
            let origin = CraftMacTransformOrigin.parse(look["transformOrigin"])
            let anchor = origin.anchorPoint(for: bounds.size)
            layer.anchorPoint = anchor
            layer.frame = frame
            var affine = CGAffineTransform.identity
            var threeDimensional = CATransform3DIdentity
            if let perspective {
                let m34 = -1.0 / perspective
                if m34.isFinite { threeDimensional.m34 = m34 }
            }
            var hasThreeDimensional = threeDimensional.m34 != 0
            func finiteNumber(_ raw: Any?) -> CGFloat? {
                guard let n = craftNativeNumber(raw) else { return nil }
                let value = CGFloat(truncating: n)
                return value.isFinite ? min(max(value, -33_554_432), 33_554_432) : nil
            }
            for entry in transforms {
                if let value = finiteNumber(entry["translateX"]) { affine = affine.translatedBy(x: value, y: 0) }
                if let value = finiteNumber(entry["translateY"]) { affine = affine.translatedBy(x: 0, y: value) }
                if let value = finiteNumber(entry["scale"]) { affine = affine.scaledBy(x: value, y: value) }
                if let value = finiteNumber(entry["scaleX"]) { affine = affine.scaledBy(x: value, y: 1) }
                if let value = finiteNumber(entry["scaleY"]) { affine = affine.scaledBy(x: 1, y: value) }
                if let value = CraftMacTransformOrigin.parseAngle(entry["rotate"] ?? entry["rotateZ"]) { affine = affine.rotated(by: value) }
                if let value = CraftMacTransformOrigin.parseAngle(entry["skewX"]) {
                    affine = affine.concatenating(CGAffineTransform(a: 1, b: 0, c: tan(value), d: 1, tx: 0, ty: 0))
                }
                if let value = CraftMacTransformOrigin.parseAngle(entry["skewY"]) {
                    affine = affine.concatenating(CGAffineTransform(a: 1, b: tan(value), c: 0, d: 1, tx: 0, ty: 0))
                }
                if let value = CraftMacTransformOrigin.parseAngle(entry["rotateX"]) {
                    threeDimensional = CATransform3DRotate(threeDimensional, value, 1, 0, 0)
                    hasThreeDimensional = true
                }
                if let value = CraftMacTransformOrigin.parseAngle(entry["rotateY"]) {
                    threeDimensional = CATransform3DRotate(threeDimensional, value, 0, 1, 0)
                    hasThreeDimensional = true
                }
            }
            if hasThreeDimensional {
                targetTransform = CATransform3DConcat(threeDimensional, CATransform3DMakeAffineTransform(affine))
            } else if !affine.isIdentity {
                targetTransform = CATransform3DMakeAffineTransform(affine)
            } else {
                targetTransform = CATransform3DIdentity
            }
            layer.transform = targetTransform
        } else {
            if layer.anchorPoint != .zero {
                layer.anchorPoint = .zero
                layer.frame = frame
            }
            targetTransform = CATransform3DIdentity
        }
        CATransaction.commit()
        if duration > 0, !CATransform3DEqualToTransform(fromTransform, targetTransform) {
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = NSValue(caTransform3D: fromTransform)
            animation.toValue = NSValue(caTransform3D: targetTransform)
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: "transform")
        }
    }

    private func ease(_ key: String, to value: CGColor, _ duration: CFTimeInterval) {
        guard let layer else { return }
        if duration == 0, let current = layer.value(forKey: key), CFGetTypeID(current as CFTypeRef) == CGColor.typeID, (current as! CGColor) == value {
            return
        }
        if duration > 0, let from = (layer.presentation() ?? layer).value(forKey: key) {
            let animation = CABasicAnimation(keyPath: key)
            animation.fromValue = from; animation.toValue = value; animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: key)
        }
        layer.setValue(value, forKey: key)
    }

    /// `bg-gradient-to-*` with `from-`, `via-` and `to-` colours, under the box's content as on the phone hosts.
    private func applyGradient(_ look: [String: Any], _ duration: CFTimeInterval) {
        guard let direction = look["gradientDirection"] as? String, look["gradientFrom"] != nil, look["gradientTo"] != nil else {
            gradient?.removeFromSuperlayer(); gradient = nil; return
        }
        let layer = gradient ?? CAGradientLayer()
        if gradient == nil { self.layer?.insertSublayer(layer, at: 0); gradient = layer; layer.frame = bounds }
        let colors = [look["gradientFrom"], look["gradientVia"], look["gradientTo"]].compactMap { $0 }.map { CraftMacColor.parse($0, fallback: .clear).cgColor }
        if duration > 0, let from = (layer.presentation() ?? layer).colors {
            let animation = CABasicAnimation(keyPath: "colors")
            animation.fromValue = from; animation.toValue = colors; animation.duration = duration
            layer.add(animation, forKey: "colors")
        }
        layer.colors = colors
        // The box is flipped (y grows downward), as UIKit is, so the phone hosts' points carry over.
        let points: (CGPoint, CGPoint)
        switch direction {
        case "to-t": points = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        case "to-tr": points = (CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0))
        case "to-r": points = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        case "to-br": points = (CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1))
        case "to-bl": points = (CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1))
        case "to-l": points = (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5))
        case "to-tl": points = (CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 0))
        default: points = (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
        }
        layer.startPoint = points.0; layer.endPoint = points.1
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateSkeletonAnimations()
        watchFieldFocus()
        if window == nil {
            holdConfirm?.cancelHold()
        }
    }

    /// A text field whose box draws its own rounded border gives up AppKit's rectangular focus ring, so the box draws
    /// the system ring along its own corners while the field, or the field editor working for it, has keyboard focus.
    /// TextInput boxes with an `onFocus` handler also watch `window.firstResponder` so `onFocus` fires immediately on
    /// keyboard focus entry (matching `onBlur`) instead of waiting for the first keystroke.
    var drawsFieldFocus = false {
        didSet { if drawsFieldFocus != oldValue { watchFieldFocus() } }
    }
    private(set) var fieldFocusRing: CAShapeLayer?
    private var fieldFocusObservation: NSKeyValueObservation?
    private weak var observedFocusWindow: NSWindow?
    private var inputWasFocused = false

    private var watchesFieldFocus: Bool {
        drawsFieldFocus || (kind == "TextInput" && events["onFocus"] != nil)
    }

    private func watchFieldFocus() {
        if watchesFieldFocus, let window {
            if observedFocusWindow !== window || fieldFocusObservation == nil {
                fieldFocusObservation = nil
                observedFocusWindow = window
                fieldFocusObservation = window.observe(\.firstResponder, options: [.initial, .new]) { [weak self] _, _ in self?.updateFieldFocus() }
            } else {
                updateFieldFocus()
            }
        } else {
            fieldFocusObservation = nil
            observedFocusWindow = nil
            updateFieldFocus()
        }
    }

    private var isInputFocused: Bool {
        guard let responder = window?.firstResponder else { return false }
        if let field = control as? NSTextField {
            if responder === field { return true }
            guard let editor = responder as? NSTextView, editor.isFieldEditor else { return false }
            return field.currentEditor() === editor
        }
        if let text = (control as? NSScrollView)?.documentView as? NSTextView {
            return responder === text
        }
        return false
    }

    var hasFieldFocus: Bool {
        drawsFieldFocus && isInputFocused
    }

    func updateFieldFocus() {
        let focused = isInputFocused
        if focused && !inputWasFocused, kind == "TextInput", events["onFocus"] != nil {
            let text = (control as? NSTextField)?.stringValue
                ?? ((control as? NSScrollView)?.documentView as? NSTextView)?.string
                ?? ""
            fire("onFocus", ["text": text, "value": text])
        }
        inputWasFocused = focused
        guard hasFieldFocus else { fieldFocusRing?.isHidden = true; return }
        let ring: CAShapeLayer
        if let existing = fieldFocusRing { ring = existing } else {
            ring = CAShapeLayer(); ring.fillColor = nil; ring.zPosition = 1_000
            layer?.addSublayer(ring); fieldFocusRing = ring
        }
        ring.isHidden = false
        layoutFieldFocusRing()
    }

    /// Inside the bounds, because the box clips: a 3 point stroke inset by half its width, following the box's radius.
    private func layoutFieldFocusRing() {
        guard let ring = fieldFocusRing, !ring.isHidden else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let width: CGFloat = 3, inset = width / 2
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let radius = max(0, min((layer?.cornerRadius ?? 0) - inset, min(rect.width, rect.height) / 2))
        ring.frame = bounds; ring.lineWidth = width
        ring.path = rect.width > 0 && rect.height > 0 ? CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil) : nil
        effectiveAppearance.performAsCurrentDrawingAppearance { ring.strokeColor = NSColor.keyboardFocusIndicatorColor.cgColor }
    }

    func updateSkeletonAnimations() {
        guard let layer else { return }
        let pulseRaw = props["pulse"]
        let shimmerRaw = props["shimmer"]
        let pulseStr = (pulseRaw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shimmerStr = (shimmerRaw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let wantsShimmer = (shimmerRaw as? Bool == true) || shimmerStr == "true" || pulseStr == "shimmer"
        let wantsPulse = !wantsShimmer && ((pulseRaw as? Bool == true) || pulseStr == "true")
        let canAnimate = window != nil && !isHidden && !isHiddenOrHasHiddenAncestor && !isReduceMotionEnabled

        if wantsShimmer && canAnimate {
            let shimmer = shimmerLayer ?? CraftMacShimmerLayer()
            if shimmerLayer == nil {
                layer.addSublayer(shimmer)
                shimmerLayer = shimmer
            }
            shimmer.sync(to: self)
            if shimmer.animation(forKey: "craft.shimmer") == nil {
                let sweep = CABasicAnimation(keyPath: "locations")
                sweep.fromValue = [-1.0, -0.5, 0.0]
                sweep.toValue = [1.0, 1.5, 2.0]
                sweep.duration = 1.25
                sweep.repeatCount = .infinity
                sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                sweep.isRemovedOnCompletion = false
                shimmer.add(sweep, forKey: "craft.shimmer")
            }
        } else if let shimmer = shimmerLayer {
            shimmer.removeAnimation(forKey: "craft.shimmer")
            shimmer.removeFromSuperlayer()
            shimmerLayer = nil
        }

        if wantsPulse && canAnimate {
            if layer.animation(forKey: "craft.pulse") == nil {
                let pulse = CABasicAnimation(keyPath: "opacity")
                pulse.fromValue = Float(1.0)
                pulse.toValue = Float(0.42)
                pulse.duration = 0.9
                pulse.autoreverses = true
                pulse.repeatCount = .infinity
                pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                pulse.isRemovedOnCompletion = false
                layer.add(pulse, forKey: "craft.pulse")
            }
        } else if layer.animation(forKey: "craft.pulse") != nil {
            layer.removeAnimation(forKey: "craft.pulse")
        }
    }

    private func nonEmptyHandler(_ key: String) -> String? {
        guard let handler = events[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !handler.isEmpty else { return nil }
        return handler
    }

    private func updateHoldConfirm() {
        let mode = CraftMacHoldConfirmController.parseMode(props["holdProgress"])
        let completeHandler = nonEmptyHandler("onHoldComplete") ?? nonEmptyHandler("onLongPress")
        let cancelHandler = nonEmptyHandler("onHoldCancel")
        let useHoldConfirm = !isPressDisabled && !isHidden && !isHiddenOrHasHiddenAncestor && mode != nil && completeHandler != nil
        guard useHoldConfirm, let mode, let completeHandler else {
            holdConfirm?.detach()
            holdConfirm = nil
            return
        }
        let durationMs = CraftMacHoldConfirmController.parseDurationMs(props["holdDuration"] ?? props["delayLongPress"], defaultMs: 800)
        let tint = props["holdProgressColor"].map { CraftMacColor.parse($0, fallback: NSColor.white.withAlphaComponent(0.28)) }
        let haptic = props["holdHaptic"] as? Bool != false
        let controller = holdConfirm ?? CraftMacHoldConfirmController(box: self)
        holdConfirm = controller
        controller.configure(
            mode: mode,
            duration: durationMs / 1000.0,
            tint: tint,
            haptic: haptic,
            onComplete: { [weak self] in self?.renderer?.runtime.event(completeHandler, payload: [:]) },
            onCancel: cancelHandler.map { handler in { [weak self] in self?.renderer?.runtime.event(handler, payload: [:]) } }
        )
    }

    /// Continuous pan eligibility: disabled when `panEnabled: false`, `disabled: true`, or AppKit drag-and-drop owns the box (#666).
    var isPanEnabled: Bool {
        events["onPan"] != nil && props["panEnabled"] as? Bool != false && props["disabled"] as? Bool != true && props["draggable"] as? Bool != true
    }

    var panAxisMode: String {
        (props["panAxis"] as? String)?.lowercased() ?? "both"
    }

    private func sanitizedNumber(_ value: CGFloat) -> CGFloat {
        value.isFinite ? value : 0
    }

    func pointerPayload(at local: NSPoint, state: String, pointerType: String = "mouse") -> [String: Any] {
        let w = bounds.width.isFinite ? max(0, bounds.width) : 0
        let h = bounds.height.isFinite ? max(0, bounds.height) : 0
        let x = sanitizedNumber(local.x)
        let y = sanitizedNumber(local.y)
        let nx = w > 0 ? min(1, max(0, x / w)) : 0
        let ny = h > 0 ? min(1, max(0, y / h)) : 0
        return [
            "state": state,
            "x": x,
            "y": y,
            "normalizedX": nx,
            "normalizedY": ny,
            "width": w,
            "height": h,
            "pointerType": pointerType,
        ]
    }

    func hoverPayload(hovered: Bool, at local: NSPoint) -> [String: Any] {
        let w = bounds.width.isFinite ? max(0, bounds.width) : 0
        let h = bounds.height.isFinite ? max(0, bounds.height) : 0
        let x = sanitizedNumber(local.x)
        let y = sanitizedNumber(local.y)
        let nx = w > 0 ? min(1, max(0, x / w)) : 0
        let ny = h > 0 ? min(1, max(0, y / h)) : 0
        return [
            "hovered": hovered,
            "x": x,
            "y": y,
            "normalizedX": nx,
            "normalizedY": ny,
            "width": w,
            "height": h,
        ]
    }

    func panPayload(state: String, translation: CGPoint, velocity: CGPoint, at local: NSPoint) -> [String: Any] {
        let w = bounds.width.isFinite ? max(0, bounds.width) : 0
        let h = bounds.height.isFinite ? max(0, bounds.height) : 0
        let x = sanitizedNumber(local.x)
        let y = sanitizedNumber(local.y)
        let nx = w > 0 ? min(1, max(0, x / w)) : 0
        let ny = h > 0 ? min(1, max(0, y / h)) : 0
        return [
            "state": state,
            "translationX": sanitizedNumber(translation.x),
            "translationY": sanitizedNumber(translation.y),
            "velocityX": sanitizedNumber(velocity.x),
            "velocityY": sanitizedNumber(velocity.y),
            "x": x,
            "y": y,
            "normalizedX": nx,
            "normalizedY": ny,
            "width": w,
            "height": h,
        ]
    }

    private func resetPanState() {
        panStartWindow = nil
        panLastWindow = nil
        panLastTimestamp = 0
        panVelocity = .zero
        panCandidate = false
        panActive = false
    }

    private func cancelActivePan(handler: String? = nil) {
        guard panActive else { resetPanState(); return }
        let start = panStartWindow ?? .zero
        let last = panLastWindow ?? start
        let translation = CGPoint(x: last.x - start.x, y: start.y - last.y)
        let local = convert(last, from: nil)
        resetPanState()
        let payload = panPayload(state: "cancelled", translation: translation, velocity: .zero, at: local)
        if let handler, !handler.isEmpty { fireHandler(handler, payload) } else { fire("onPan", payload) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        let tracksMove = events["onHoverMove"] != nil || events["onPointerMove"] != nil
        let wanted = style["hoverStyle"] is [String: Any] || style["pressStyle"] is [String: Any] || events["onHoverChange"] != nil || tracksMove
        if (!wanted || tracksMove != hoverTracksMove), let area = hoverArea {
            removeTrackingArea(area); hoverArea = nil; hoverTracksMove = false
            if !wanted { hovering = false; pressing = false }
        }
        if wanted, hoverArea == nil {
            var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect]
            if tracksMove { options.insert(.mouseMoved) }
            let area = NSTrackingArea(rect: .zero, options: options, owner: self)
            addTrackingArea(area); hoverArea = area; hoverTracksMove = tracksMove
        }
    }
    func pointerPayload(for event: NSEvent) -> [String: Any] {
        let local = convert(event.locationInWindow, from: nil)
        let w = bounds.width, h = bounds.height
        let rx = w > 0 ? max(0, min(1, local.x / w)) : 0
        let ry = h > 0 ? max(0, min(1, local.y / h)) : 0
        var payload: [String: Any] = [
            "x": Double((local.x * 100).rounded() / 100),
            "y": Double((local.y * 100).rounded() / 100),
            "width": Double((w * 100).rounded() / 100),
            "height": Double((h * 100).rounded() / 100),
            "ratioX": Double((rx * 10000).rounded() / 10000),
            "ratioY": Double((ry * 10000).rounded() / 10000),
        ]
        if let svg = control as? CraftMacSvgView {
            let svgPoint = svg.convert(event.locationInWindow, from: nil)
            if let hit = svg.hitTest(at: svgPoint) {
                payload["viewBoxX"] = Double((hit.viewBoxPoint.x * 100).rounded() / 100)
                payload["viewBoxY"] = Double((hit.viewBoxPoint.y * 100).rounded() / 100)
                if let shapeId = hit.shapeId { payload["shapeId"] = shapeId }
            }
        }
        return payload
    }
    override func mouseEntered(with event: NSEvent) {
        guard hoverArea != nil, !hovering else { return }
        hovering = true; applyAppearance(animated: true)
        let local = convert(event.locationInWindow, from: nil)
        let pointer = pointerPayload(for: event)
        var hover = pointer
        for (k, v) in hoverPayload(hovered: true, at: local) { hover[k] = v }
        fire("onHoverChange", hover)
        var movePayload = pointer
        for (k, v) in pointerPayload(at: local, state: "began") { movePayload[k] = v }
        if events["onHoverMove"] != nil { fire("onHoverMove", movePayload) }
        if events["onPointerMove"] != nil { fire("onPointerMove", movePayload) }
    }
    override func mouseMoved(with event: NSEvent) {
        guard hoverTracksMove, events["onHoverMove"] != nil || events["onPointerMove"] != nil else { super.mouseMoved(with: event); return }
        let local = convert(event.locationInWindow, from: nil)
        var movePayload = pointerPayload(for: event)
        for (k, v) in pointerPayload(at: local, state: "changed") { movePayload[k] = v }
        if events["onHoverMove"] != nil { fire("onHoverMove", movePayload) }
        if events["onPointerMove"] != nil { fire("onPointerMove", movePayload) }
    }
    override func mouseExited(with event: NSEvent) {
        guard hovering || pressing else { return }
        let was = hovering
        hovering = false; pressing = false; applyAppearance(animated: true)
        let local = convert(event.locationInWindow, from: nil)
        if was {
            fire("onHoverChange", hoverPayload(hovered: false, at: local))
            if events["onHoverMove"] != nil { fire("onHoverMove", pointerPayload(at: local, state: "ended")) }
            if !pointerDragging, events["onPointerMove"] != nil { fire("onPointerMove", pointerPayload(at: local, state: "ended")) }
        }
    }

    // MARK: drag and drop
    // A `draggable` box starts a drag 3pt from where it was pressed, carrying `dragData` (and `dragURL`
    // for other apps). A box with `onDrop`/`onDragOver` hears drags pass over it as `before`/`after`
    // (or `inside`, with `dropInside`), with the data, links or files they carry.

    override func mouseDragged(with event: NSEvent) {
        if let hold = holdConfirm, hold.isHolding {
            hold.moveHold(to: convert(event.locationInWindow, from: nil))
            return
        }
        if pointerDragging, events["onPointerMove"] != nil {
            let local = convert(event.locationInWindow, from: nil)
            var movePayload = pointerPayload(for: event)
            for (k, v) in pointerPayload(at: local, state: "changed") { movePayload[k] = v }
            fire("onPointerMove", movePayload)
        }
        if (panCandidate || panActive), let start = panStartWindow {
            let loc = event.locationInWindow
            let dx = loc.x - start.x
            // AppKit window y increases upward while Craft boxes are flipped (y increases downward).
            let dy = start.y - loc.y
            let prev = panLastWindow ?? start
            let dt = event.timestamp - panLastTimestamp
            if dt > 0.0005 && dt < 0.25 {
                let instVX = (loc.x - prev.x) / CGFloat(dt)
                let instVY = (prev.y - loc.y) / CGFloat(dt)
                panVelocity = panActive
                    ? CGPoint(x: panVelocity.x * 0.4 + instVX * 0.6, y: panVelocity.y * 0.4 + instVY * 0.6)
                    : CGPoint(x: instVX, y: instVY)
            } else if dt >= 0.25 {
                panVelocity = .zero
            }
            panLastWindow = loc
            panLastTimestamp = event.timestamp
            if !panActive {
                let slop: CGFloat = 3
                let axis = panAxisMode
                var activate = false
                if axis == "horizontal" {
                    if abs(dy) > slop && abs(dy) >= abs(dx) {
                        panCandidate = false
                        super.mouseDragged(with: event)
                        return
                    }
                    activate = abs(dx) > slop && abs(dx) > abs(dy) * 1.2
                } else if axis == "vertical" {
                    if abs(dx) > slop && abs(dx) >= abs(dy) {
                        panCandidate = false
                        super.mouseDragged(with: event)
                        return
                    }
                    activate = abs(dy) > slop && abs(dy) > abs(dx) * 1.2
                } else {
                    activate = hypot(dx, dy) > slop
                }
                guard activate else { return }
                panActive = true
                if pressing { pressing = false; applyAppearance(animated: false) }
                let local = convert(loc, from: nil)
                fire("onPan", panPayload(state: "began", translation: CGPoint(x: dx, y: dy), velocity: panVelocity, at: local))
                return
            }
            let local = convert(loc, from: nil)
            fire("onPan", panPayload(state: "changed", translation: CGPoint(x: dx, y: dy), velocity: panVelocity, at: local))
            return
        }
        guard props["draggable"] as? Bool == true, let start = downPoint,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 3 else { super.mouseDragged(with: event); return }
        downPoint = nil
        if pressing { pressing = false; applyAppearance(animated: false) }
        let item = NSPasteboardItem()
        let data = props["dragData"] ?? NSNull()
        if let encoded = try? JSONSerialization.data(withJSONObject: ["data": data], options: [.fragmentsAllowed]) { item.setData(encoded, forType: Self.dragType) }
        if let url = props["dragURL"] as? String, !url.isEmpty { item.setString(url, forType: .URL); item.setString(url, forType: .string) }
        let dragging = NSDraggingItem(pasteboardWriter: item)
        dragging.setDraggingFrame(bounds, contents: snapshot())
        beginDraggingSession(with: [dragging], event: event, source: self)
        fire("onDragStart", ["data": data])
    }

    private func snapshot() -> NSImage {
        guard bounds.width > 0, bounds.height > 0, let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return NSImage() }
        cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size); image.addRepresentation(rep)
        return image
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : .copy
    }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        fire("onDragEnd", ["dropped": operation != []])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { dragMoved(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { dragMoved(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { lastDropPosition = ""; fire("onDragLeave") }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let position = dropPosition(at: convert(sender.draggingLocation, from: nil))
        lastDropPosition = ""
        fire("onDrop", dropPayload(sender.draggingPasteboard, position: position))
        return true
    }

    /// Reported once per change of position, not on every pointer move.
    private func dragMoved(_ sender: NSDraggingInfo) -> NSDragOperation {
        let position = dropPosition(at: convert(sender.draggingLocation, from: nil))
        if position != lastDropPosition { lastDropPosition = position; fire("onDragOver", dropPayload(sender.draggingPasteboard, position: position)) }
        return sender.draggingPasteboard.types?.contains(Self.dragType) == true ? .move : .copy
    }

    /// The box is flipped, so y runs down: the top half is `before`; with `dropInside`, the middle half is `inside`.
    func dropPosition(at point: NSPoint) -> String {
        let fraction = bounds.height > 0 ? point.y / bounds.height : 0.5
        if props["dropInside"] as? Bool == true { return fraction < 0.25 ? "before" : fraction > 0.75 ? "after" : "inside" }
        return fraction < 0.5 ? "before" : "after"
    }

    func dropPayload(_ board: NSPasteboard, position: String) -> [String: Any] {
        var payload: [String: Any] = ["position": position]
        if let raw = board.data(forType: Self.dragType), let object = try? JSONSerialization.jsonObject(with: raw, options: [.fragmentsAllowed]) as? [String: Any] {
            payload["data"] = object["data"] ?? NSNull(); payload["internal"] = true
        }
        let urls = board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        let files = urls.filter(\.isFileURL).map(\.path), links = urls.filter { !$0.isFileURL }.map(\.absoluteString)
        if !files.isEmpty { payload["files"] = files }
        if !links.isEmpty { payload["urls"] = links }
        return payload
    }
    override func mouseUp(with event: NSEvent) {
        if pressing { pressing = false; applyAppearance(animated: true) }
        if let hold = holdConfirm, hold.isHolding {
            hold.endHold()
        }
        let local = convert(event.locationInWindow, from: nil)
        if panActive, let start = panStartWindow {
            let loc = event.locationInWindow
            let dx = loc.x - start.x
            let dy = start.y - loc.y
            if event.timestamp - panLastTimestamp > 0.1 { panVelocity = .zero }
            let vel = panVelocity
            resetPanState()
            fire("onPan", panPayload(state: "ended", translation: CGPoint(x: dx, y: dy), velocity: vel, at: local))
        } else if panCandidate {
            resetPanState()
            if events["onPress"] != nil && bounds.contains(local) { fire("onPress") }
        }
        if pointerDragging {
            pointerDragging = false
            if events["onPointerMove"] != nil { fire("onPointerMove", pointerPayload(at: local, state: "ended")) }
        }
        // A drag consumes downPoint when its session begins. Only a release
        // inside the original row without a drag should activate that row.
        let pending = downPoint != nil
        downPoint = nil
        if props["draggable"] as? Bool == true, events["onPress"] != nil {
            if pending, !isPressDisabled, bounds.contains(local) { pressed() }
            return
        }
        super.mouseUp(with: event)
    }

    var textPadding: NSEdgeInsets {
        let all = number(style["padding"]) ?? 0
        let horizontal = number(style["paddingHorizontal"]) ?? all
        let vertical = number(style["paddingVertical"]) ?? all
        return NSEdgeInsets(top: number(style["paddingTop"]) ?? vertical, left: number(style["paddingLeft"]) ?? horizontal, bottom: number(style["paddingBottom"]) ?? vertical, right: number(style["paddingRight"]) ?? horizontal)
    }
    func measure(width: CGFloat, stretch: Bool = false) -> CGSize {
        if measuredGeneration != CraftMacBox.measureGeneration || measured.count > 64 { forgetMeasurements(); measuredGeneration = CraftMacBox.measureGeneration }
        // Only a box with children can stretch to the width offered; a leaf measures the same either way.
        let key = MeasureKey(width: width, stretch: stretch && flow != nil)
        if let size = measured[key] { return size }
        let size = measureSubtree(width: width, stretch: stretch)
        measured[key] = size
        return size
    }
    private func measureSubtree(width: CGFloat, stretch: Bool) -> CGSize {
        CraftMacBox.measuredCount &+= 1
        if isHidden { return .zero }
        if let child = componentRoot { return child.measure(width: width, stretch: stretch) }
        let specifiedWidth = dimension(style["width"], base: width)
        let specifiedHeight = dimension(style["height"], base: 1000)
        let limit = min(specifiedWidth ?? width, dimension(style["maxWidth"], base: width) ?? width)
        var size = CGSize(width: limit, height: 0)
        if let text = control as? NSTextField, kind == "Text" {
            let contentLimit = max(1, limit - textPadding.left - textPadding.right)
            let font = text.font ?? NSFont.systemFont(ofSize: 13)
            let fontSize = font.pointSize
            let lines = text.maximumNumberOfLines
            let rect = (text.stringValue as NSString).boundingRect(with: CGSize(width: max(1, contentLimit - 4), height: 1_000_000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
            let cellFit = text.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: contentLimit, height: 1_000_000))
            // NSTextFieldCell draws with symmetric ~2pt leading/trailing fragment insets (~4pt total),
            // so matching cellSize avoids extra trailing slack that shifts labels off-center in badges and pills.
            let measuredWidth = max(ceil(rect.width) + 4, ceil(cellFit?.width ?? 0))
            let ascender: CGFloat = font.ascender
            let descender: CGFloat = font.descender
            let leading: CGFloat = font.leading
            let lineHeight: CGFloat = ceil(ascender - descender + leading)
            let minSingleHeight: CGFloat = fontSize >= 13 ? 18 : max(12, lineHeight + 1)
            size = CGSize(width: min(limit, measuredWidth + textPadding.left + textPadding.right), height: max(minSingleHeight, ceil(rect.height) + 2))
            // The field draws only whole lines inside its cell's insets, so a height short of what the cell
            // asks for at the width it will draw at drops the last line. Ask the cell, not just the string,
            // unless the line limit decides the height anyway: one line, or a cap the string already reaches.
            var cap = CGFloat.infinity
            if lines > 0 {
                cap = lineHeight * CGFloat(lines) + 2
            }
            if lines != 1, size.height < cap {
                let fieldWidth = max(1, size.width - textPadding.left - textPadding.right)
                let drawn: CGFloat? = abs(fieldWidth - contentLimit) < 0.5
                    ? cellFit?.height
                    : text.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: fieldWidth, height: 1_000_000)).height
                if let drawn { size.height = max(size.height, ceil(drawn)) }
            }
            if lines > 0 { size.height = min(size.height, cap) }
            if lines == 1 { size.height = max(minSingleHeight, fontSize + 5) }
            size.height += textPadding.top + textPadding.bottom
        } else if kind == "ScrollView" || kind == "FlatList" || kind == "SectionList" {
            if isHorizontalScroll, let flow {
                let fitted = flow.fitting(width: 100_000, stretchChildren: false)
                size = CGSize(width: limit, height: max(20, ceil(fitted.height)))
            } else {
                size = CGSize(width: limit, height: 100)
            }
        } else if kind == "Sidebar" { size = CGSize(width: limit, height: 100) }
        else if kind == "WebView" || kind == "Map" { size = CGSize(width: limit, height: 300) }
        else if let split = control as? CraftMacSplit { size = split.fitting(width: limit) }
        else if let tabView = control as? CraftMacTabView { size = tabView.fitting(width: limit) }
        else if let nsBox = control as? NSBox {
            if nsBox.boxType == .separator {
                let vertical = (props["orientation"] as? String) == "vertical"
                size = vertical ? CGSize(width: 1, height: max(1, dimension(style["height"], base: 1000) ?? 20)) : CGSize(width: limit, height: 1)
            } else {
                let margins = nsBox.contentViewMargins
                let innerWidth = max(1, limit - margins.width * 2 - 8)
                let contentSize = flow?.fitting(width: innerWidth, stretchChildren: false) ?? .zero
                let titleChrome: CGFloat = nsBox.titlePosition == .noTitle ? 8 : 26
                size = CGSize(width: min(limit, max(contentSize.width + margins.width * 2 + 8, 40)), height: contentSize.height + margins.height * 2 + titleChrome)
            }
        }
        else if control is NSColorWell { size = CGSize(width: 44, height: 26) }
        else if control is CraftMacFontPicker { size = CGSize(width: min(limit, 220), height: 28) }
        // A drawing's height follows its viewBox's proportions when no style gives one, as on iOS.
        else if let drawing = control as? CraftMacSvgView { size = CGSize(width: limit, height: drawing.viewBox.map { limit * $0.height / $0.width } ?? 0) }
        else if kind == "Icon" { size = CGSize(width: 18, height: 18) }
        else if kind == "Image" || kind == "Video" { size = CGSize(width: limit, height: 160) }
        else if kind == "TextInput" {
            size.height = props["multiline"] as? Bool == true ? 48 : 28
            if props["autoGrow"] as? Bool == true, style["height"] == nil,
               let scroll = control as? NSScrollView, let editor = scroll.documentView as? NSTextView {
                // Measure without resizing the live text container or disturbing its selection.
                let font = editor.font ?? NSFont.systemFont(ofSize: 13)
                let padding = editor.textContainer?.lineFragmentPadding ?? 5
                let inset = editor.textContainerInset
                let border: CGFloat = scroll.borderType == .noBorder ? 0 : 4
                let available = max(1, limit - 2 * (inset.width + padding) - border)
                let value = editor.string
                let sample = value.isEmpty || value.hasSuffix("\n") ? value + " " : value
                let rect = (sample as NSString).boundingRect(with: CGSize(width: available, height: 1_000_000),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
                size.height = ceil(rect.height) + 2 * inset.height + border
            }
        }
        // A slider has no width of its own: it takes the width offered, as a UISlider does.
        else if kind == "Slider" { size = CGSize(width: limit, height: 24) }
        else if let control = control as? NSControl {
            // A control its style sizes in full is not asked at all: the width and height below replace its answer.
            if specifiedWidth != nil, dimension(style["height"], base: 1000) != nil { size = CGSize(width: 24, height: 26) }
            else {
                let natural = controlSize ?? (control as? CraftMacPushButton)?.bezelSize ?? control.intrinsicContentSize
                controlSize = natural
                size = natural; size.width = max(24, size.width); size.height = max(26, size.height)
            }
        }
        else if let flow {
            let knownWidth = specifiedWidth ?? (stretch ? limit : nil)
            if let knownWidth, let specifiedHeight {
                size = CGSize(width: knownWidth, height: specifiedHeight)
            } else if let knownWidth {
                let isColumn = style["flexDirection"] as? String != "row"
                size = CGSize(width: knownWidth, height: flow.fitting(width: knownWidth, stretchChildren: isColumn).height)
            } else {
                size = flow.fitting(width: limit, stretchChildren: false)
            }
        }
        size.width = specifiedWidth ?? (flow != nil && stretch ? limit : min(limit, size.width))
        if let maximum = dimension(style["maxWidth"], base: width) { size.width = min(size.width, maximum) }
        // A naturally sized column can be narrower than its measurement limit.
        // Measure its wrapped children again at the width it will actually get.
        if let flow, !(control is NSScrollView), !(control is NSBox), style["flexDirection"] as? String != "row",
           specifiedWidth == nil, !stretch, specifiedHeight == nil {
            size.height = flow.fitting(width: size.width).height
        }
        size.height = specifiedHeight ?? size.height
        size.width = max(size.width, dimension(style["minWidth"], base: width) ?? 0)
        size.height = max(size.height, dimension(style["minHeight"], base: 1000) ?? 0)
        if let maxHeight = dimension(style["maxHeight"], base: 1000) { size.height = min(size.height, maxHeight) }
        return size
    }
    override func layout() {
        if isHidden {
            super.layout()
            return
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        super.layout()
        let radius = resolvedCornerRadius(for: appearanceStyle)
        // True pills and circles (`rounded-full`, where radius reaches half the short edge)
        // must use `.circular` on the layer, gradient, and inner clip; Core Animation's
        // `.continuous` squircle curve does not match a circular `CAGradientLayer` and
        // draws straight edge ticks along borders at `r = min(w, h) / 2`.
        let minEdge = min(bounds.width, bounds.height)
        let curve: CALayerCornerCurve = (minEdge > 0 && radius >= (minEdge / 2) - 0.5) ? .circular : .continuous
        setCornerRadius(radius)
        layer?.cornerCurve = curve
        layoutFieldFocusRing()
        if (kind == "Text" || (kind == "TextInput" && (control as? NSTextField).map { !($0 is NSSearchField) && !$0.isBordered } == true)), let text = control as? NSTextField {
            let padding = textPadding
            let contentWidth = max(0, bounds.width - padding.left - padding.right)
            let contentHeight = max(0, bounds.height - padding.top - padding.bottom)
            var y = padding.top
            var fieldHeight = contentHeight
            if contentWidth > 0, contentHeight > 0 {
                let singleLine = kind == "TextInput" || text.maximumNumberOfLines == 1
                let measureWidth = singleLine ? 1_000_000 : contentWidth
                let font = text.font ?? NSFont.systemFont(ofSize: 13)
                let drawn: CGFloat?
                if let cached = cachedTextLayout,
                   cached.text == text.stringValue,
                   cached.font == font,
                   cached.lines == text.maximumNumberOfLines,
                   abs(cached.width - measureWidth) < 0.01 {
                    drawn = cached.height
                } else if let measured = text.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: measureWidth, height: 1_000_000)).height {
                    cachedTextLayout = (text.stringValue, font, text.maximumNumberOfLines, measureWidth, measured)
                    drawn = measured
                } else {
                    drawn = nil
                }
                if let drawn {
                    let tightHeight = min(contentHeight, ceil(drawn))
                    if tightHeight < contentHeight {
                        // Vertically center NSTextField inside its box so pills, badges, inputs, and
                        // single-line labels do not sit pinned to the top edge of AppKit's text cell.
                        y = padding.top + floor((contentHeight - tightHeight) / 2)
                        fieldHeight = tightHeight
                    }
                }
            }
            let nextTextFrame = CGRect(x: padding.left, y: y, width: contentWidth, height: fieldHeight)
            if text.frame != nextTextFrame { text.frame = nextTextFrame }
        } else if let button = control as? NSButton {
            // A button's natural size is its bezel's. macOS 15 keeps a margin around the bezel inside the button's
            // frame, so a frame the size of the box would leave the title that much less room.
            let nextButtonFrame = button.frame(forAlignmentRect: bounds)
            if button.frame != nextButtonFrame { button.frame = nextButtonFrame }
        } else if let search = control as? NSSearchField {
            // AppKit draws the ends of a search field's border a point outside its frame, and reports no insets for it.
            let nextSearchFrame = bounds.insetBy(dx: min(1, bounds.width / 2), dy: 0)
            if search.frame != nextSearchFrame { search.frame = nextSearchFrame }
        } else if let control, control.frame != bounds { control.frame = bounds }
        if let material, material.frame != bounds { material.frame = bounds }
        // A visual effect view ignores its layer's corner radius; a stretchable mask rounds it (as the tray popover does).
        if let material {
            let radius = layer?.cornerRadius ?? 0
            if radius > 0, material.maskImage?.capInsets.top != radius {
                let edge = radius * 2 + 1
                let mask = NSImage(size: CGSize(width: edge, height: edge), flipped: false) { rect in NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill(); return true }
                mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius); mask.resizingMode = .stretch
                material.maskImage = mask
            } else if radius == 0 { material.maskImage = nil }
        }
        gradient?.frame = bounds
        gradient?.cornerRadius = radius
        gradient?.cornerCurve = curve
        shimmerLayer?.sync(to: self)
        holdConfirm?.syncLayout()
        suggestions?.followField()
        // An explicit path spares Core Animation an offscreen pass to find the shadow's shape, every frame.
        for shadow in boxShadows {
            shadow.layout(in: bounds, radius: radius, scale: window?.backingScaleFactor ?? 2)
        }
        if let layer, layer.shadowOpacity > 0 {
            layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        // Styled before it had a size, the inner clip still holds the radius as authored (9999 for a pill).
        if let inner = control?.layer, inner.masksToBounds {
            inner.cornerRadius = radius
            inner.cornerCurve = curve
        }
        for (edge, border) in edgeBorders {
            let thickness = number(style["border\(edge)Width"]) ?? 0
            switch edge {
            case "Top": border.frame = CGRect(x: 0, y: 0, width: bounds.width, height: thickness)
            case "Bottom": border.frame = CGRect(x: 0, y: bounds.height - thickness, width: bounds.width, height: thickness)
            case "Left": border.frame = CGRect(x: 0, y: 0, width: thickness, height: bounds.height)
            default: border.frame = CGRect(x: bounds.width - thickness, y: 0, width: thickness, height: bounds.height)
            }
        }
        if let child = componentRoot {
            if child.frame != bounds { child.frame = bounds }
        } else if let scroll = control as? NSScrollView {
            if let flow {
                if isHorizontalScroll {
                    let height = max(1, scroll.contentSize.height)
                    let fitted = flow.fitting(width: 100_000, stretchChildren: false)
                    let width = max(scroll.contentSize.width, ceil(fitted.width))
                    let nextFrame = CGRect(x: 0, y: 0, width: width, height: max(height, ceil(fitted.height)))
                    if flow.frame != nextFrame { flow.frame = nextFrame }
                    flow.layoutBoxes(in: flow.bounds.size)
                    flow.skipNextLayoutCall = flow.needsLayout
                    restoreScrollPosition(scroll)
                } else {
                    let width = max(scroll.contentSize.width, minimumDocumentWidth)
                    let nextFrame = CGRect(x: 0, y: 0, width: width, height: max(scroll.contentSize.height, flow.fitting(width: width).height))
                    if flow.frame != nextFrame { flow.frame = nextFrame }
                    flow.layoutBoxes(in: flow.bounds.size)
                    flow.skipNextLayoutCall = flow.needsLayout
                    restoreScrollPosition(scroll)
                }
            }
            if let text = scroll.documentView as? NSTextView { text.frame.size.width = scroll.contentSize.width; text.textContainer?.containerSize = CGSize(width: scroll.contentSize.width, height: .greatestFiniteMagnitude) }
        } else if let flow {
            flow.layoutBoxes(in: bounds.size)
            flow.skipNextLayoutCall = flow.needsLayout
        }
        applyTransform(appearanceStyle)
    }
    // Reveal the requested descendant with the smallest possible scroll, on either axis.
    // Respect manual scrolling until the caller changes the target or its request key.
    private func revealScrollTarget(_ scroll: NSScrollView) {
        let raw = props["scrollTarget"]
        let target = raw as? [String: Any]
        guard let id = (target?["id"] ?? raw) as? String, !id.isEmpty else {
            appliedScrollTarget = nil
            return
        }
        let token = "\(id.utf8.count):\(id):\(target?["key"] ?? "")"
        guard token != appliedScrollTarget, let document = scroll.documentView,
              let child = renderer?.boxes.values.first(where: {
                  ($0.props["testID"] ?? $0.props["testId"]) as? String == id && $0.isDescendant(of: document)
              }), !child.isHiddenOrHasHiddenAncestor, !child.bounds.isEmpty else { return }
        let rect = document.convert(child.bounds, from: child)
        guard document.bounds.intersects(rect) else { return }
        appliedScrollTarget = token
        let margin = max(0, number(target?["margin"]) ?? 0)
        let dx = min(margin, max(0, (scroll.contentSize.width - rect.width) / 2))
        let dy = min(margin, max(0, (scroll.contentSize.height - rect.height) / 2))
        document.scrollToVisible(rect.insetBy(dx: -dx, dy: -dy).intersection(document.bounds))
    }

    private func restoreScrollPosition(_ scroll: NSScrollView) {
        defer { revealScrollTarget(scroll) }
        guard let position = (props["scrollPosition"] ?? props["scroll-position"]) as? [String: Any] else {
            appliedScrollPositionKey = nil
            return
        }
        guard let key = position["key"] as? Int, key != appliedScrollPositionKey else { return }
        let clip = scroll.contentView
        let maxX = max(0, (scroll.documentView?.frame.width ?? 0) - scroll.contentSize.width)
        // As `onScroll` reports it: content at rest is above 0 by what covers its top.
        let minY = -clip.contentInsets.top
        let maxY = max(minY, (scroll.documentView?.frame.height ?? 0) + clip.contentInsets.bottom - clip.bounds.height)
        let targetX = number(position["x"]).map { min(maxX, max(0, $0)) } ?? clip.bounds.minX
        let targetY = number(position["y"]).map { min(maxY, max(minY, $0)) } ?? clip.bounds.minY
        guard targetX.isFinite, targetY.isFinite else { return }
        appliedScrollPositionKey = key
        clip.scroll(to: CGPoint(x: targetX, y: targetY))
        scroll.reflectScrolledClipView(clip)
    }

    @objc private func scrollBoundsChanged(_ notification: Notification) {
        guard events["onScroll"] != nil, !scrollReportPending else { return }
        scrollReportPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollReportPending = false
            guard let scroll = self.control as? NSScrollView, let document = scroll.documentView else { return }
            let viewport = scroll.contentView.bounds
            let origin = viewport.origin
            guard origin != self.reportedScrollOrigin else { return }
            self.reportedScrollOrigin = origin
            var event: [String: Any] = [
                "contentOffset": ["x": origin.x, "y": origin.y],
                "contentSize": ["width": document.bounds.width, "height": document.bounds.height],
                "layoutMeasurement": ["width": viewport.width, "height": viewport.height],
            ]
            event["scrollPositionKey"] = self.appliedScrollPositionKey
            self.fire("onScroll", ["nativeEvent": event])
        }
    }

    func fire(_ name: String, _ payload: [String: Any] = [:]) { renderer?.runtime.event(events[name], payload: payload) }
    /// A handler named outright, not by event: a map marker's own `onPress`, which is no event of this box's.
    func fireHandler(_ handler: String, _ payload: [String: Any] = [:]) { renderer?.runtime.event(handler, payload: payload) }
    @objc func pressed() { fire("onPress") }
    /// The handler a value control reports to: `onValueChange`, else the DOM's `onChange`, as on iOS.
    func fireValue(_ event: [String: Any]) {
        guard let handler = events["onValueChange"] ?? events["onChange"] else { return }
        var payload = event; payload["nativeEvent"] = event
        renderer?.runtime.event(handler, payload: payload)
    }

    // MARK: SegmentedControl, Slider and DatePicker, with the iOS host's props and payloads.

    /// The segments' values, in order; the labels live in the control.
    private(set) var segmentValues: [String] = []
    private func configureSegments(_ segments: NSSegmentedControl, font: NSFont) {
        // `items` ({ label, value, disabled }) as on iOS, or plain `values`/`segments` with `selectedIndex`.
        let items: [[String: Any]] = props["items"] as? [[String: Any]] ?? props["options"] as? [[String: Any]] ?? ((props["values"] as? [Any]) ?? (props["segments"] as? [Any]) ?? []).map { ["label": String(describing: $0), "value": String(describing: $0)] }
        let labels = items.map { $0["label"] as? String ?? CraftMacDates.text($0["value"]) ?? "" }
        // AppKit owns the segments; they are rebuilt only when the choices change, so a selection survives.
        if segments.segmentCount != labels.count || labels.enumerated().contains(where: { segments.label(forSegment: $0.offset) != $0.element }) {
            segments.segmentCount = labels.count
            for (index, label) in labels.enumerated() { segments.setLabel(label, forSegment: index); segments.setWidth(0, forSegment: index) }
        }
        segmentValues = items.map { CraftMacDates.text($0["value"]) ?? $0["label"] as? String ?? "" }
        for (index, item) in items.enumerated() {
            segments.setEnabled(item["disabled"] as? Bool != true, forSegment: index)
            if let spoken = item["spoken"] as? String { segments.setToolTip(spoken, forSegment: index) }
        }
        let selected = CraftMacDates.text(props["value"]) ?? CraftMacDates.text(props["selectedValue"])
        let index = selected.flatMap { segmentValues.firstIndex(of: $0) } ?? (number(props["selectedIndex"]).map { Int($0) } ?? -1)
        if segments.selectedSegment != index { segments.selectedSegment = segmentValues.indices.contains(index) ? index : -1 }
        segments.isEnabled = props["disabled"] as? Bool != true && props["enabled"] as? Bool != false
        segments.selectedSegmentBezelColor = (props["tintColor"] as? String).map { CraftMacColor.parse($0, fallback: .controlAccentColor) }
        segments.font = font
    }
    @objc func segmentChanged() {
        guard let segments = control as? NSSegmentedControl else { return }
        let index = segments.selectedSegment
        guard segmentValues.indices.contains(index), segments.isEnabled(forSegment: index) else { return }
        fireValue(["value": segmentValues[index], "index": index])
    }

    private var sliderStep: Double?
    private func configureSlider(_ slider: NSSlider) {
        let minimum = number(props["minimumValue"]).map(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? 0
        let maximum = number(props["maximumValue"]).map(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? 1
        slider.minValue = minimum; slider.maxValue = max(minimum + .ulpOfOne, maximum)
        slider.isContinuous = true
        sliderStep = number(props["step"]).map(Double.init).flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        // Discrete steps tick the track and stop on them, as a stepped UISlider snaps.
        if let step = sliderStep, (slider.maxValue - slider.minValue) / step <= 100 {
            slider.numberOfTickMarks = Int(((slider.maxValue - slider.minValue) / step).rounded()) + 1
            slider.allowsTickMarkValuesOnly = true
        } else { slider.numberOfTickMarks = 0; slider.allowsTickMarkValuesOnly = false }
        let value = number(props["value"]).map(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? minimum
        let snapped = snapped(value, slider)
        if abs(slider.doubleValue - snapped) > .ulpOfOne { slider.doubleValue = snapped }
        slider.isEnabled = props["disabled"] as? Bool != true
        slider.trackFillColor = (props["minimumTrackTintColor"] as? String).map { CraftMacColor.parse($0, fallback: .controlAccentColor) }
    }
    private func snapped(_ value: Double, _ slider: NSSlider) -> Double {
        let clamped = min(slider.maxValue, max(slider.minValue, value))
        guard let step = sliderStep else { return clamped }
        return min(slider.maxValue, slider.minValue + ((clamped - slider.minValue) / step).rounded() * step)
    }
    /// The value as the script reads it: rounded to as many places as the step has (0.1 reads 0.8, not 0.80000001).
    func sliderEventValue(_ value: Double) -> Double {
        guard let step = sliderStep else { return value }
        let fraction = String(step).split(separator: ".").dropFirst().first
        let places = String(step).contains("e") ? 6 : min(6, fraction.map { $0 == "0" ? 0 : $0.count } ?? 0)
        let scale = pow(10, Double(places))
        return (value * scale).rounded() / scale
    }
    @objc func slid() {
        guard let slider = control as? NSSlider else { return }
        let value = snapped(slider.doubleValue, slider)
        if slider.doubleValue != value { slider.doubleValue = value }
        let reported = sliderEventValue(value)
        fireValue(["value": reported])
        // A drag ends on the mouse's release; a key press is a whole change of its own.
        let ended = NSApp.currentEvent.map { [.leftMouseUp, .keyDown, .keyUp].contains($0.type) } ?? true
        if ended, let handler = events["onSlidingComplete"] { renderer?.runtime.event(handler, payload: ["value": reported, "nativeEvent": ["value": reported]]) }
    }

    private var datePickerMode = "date"
    private func configureDatePicker(_ picker: NSDatePicker) {
        let mode = props["mode"] as? String ?? "date"
        datePickerMode = ["time", "datetime", "dateAndTime", "datetime-local"].contains(mode) ? (mode == "time" ? "time" : "datetime") : "date"
        let elements: NSDatePicker.ElementFlags = datePickerMode == "time" ? .hourMinute : datePickerMode == "datetime" ? [.yearMonthDay, .hourMinute] : .yearMonthDay
        if picker.datePickerElements != elements { picker.datePickerElements = elements }
        // `display="inline"` (or `graphical`) is the calendar and clock; otherwise the compact text field and stepper.
        let graphical = ["inline", "graphical"].contains(props["display"] as? String ?? "")
        let pickerStyle: NSDatePicker.Style = graphical ? .clockAndCalendar : .textFieldAndStepper
        if picker.datePickerStyle != pickerStyle { picker.datePickerStyle = pickerStyle }
        picker.minDate = CraftMacDates.date(props["minimumDate"])
        picker.maxDate = CraftMacDates.date(props["maximumDate"])
        if let locale = (props["locale"] as? String)?.trimmingCharacters(in: .whitespaces), !locale.isEmpty { picker.locale = Locale(identifier: locale) } else { picker.locale = nil }
        if let date = CraftMacDates.date(props["value"]), abs(picker.dateValue.timeIntervalSince(date)) >= 1 { picker.dateValue = date }
        picker.isEnabled = props["disabled"] as? Bool != true
        if let tint = (props["color"] ?? style["color"]) as? String { picker.textColor = CraftMacColor.parse(tint) }
    }
    @objc func datePicked() {
        guard let picker = control as? NSDatePicker else { return }
        fireValue(CraftMacDates.event(picker.dateValue, mode: datePickerMode))
    }

    private func configureGroupBox(_ nsBox: NSBox, font: NSFont, label: String?, identifier: String) {
        let variant = (props["variant"] as? String) ?? (props["boxType"] as? String) ?? ""
        let isSeparator = kind == "Separator" || variant == "separator"
        if isSeparator {
            nsBox.boxType = .separator
            nsBox.titlePosition = .noTitle
            nsBox.title = ""
            flow = nil
        } else {
            nsBox.boxType = variant == "custom" ? .custom : .primary
            let title = props["title"] as? String ?? ""
            nsBox.title = title
            if title.isEmpty {
                nsBox.titlePosition = .noTitle
            } else {
                let posMap: [String: NSBox.TitlePosition] = [
                    "noTitle": .noTitle,
                    "aboveTop": .aboveTop,
                    "atTop": .atTop,
                    "belowTop": .belowTop,
                    "aboveBottom": .aboveBottom,
                    "atBottom": .atBottom,
                    "belowBottom": .belowBottom,
                ]
                nsBox.titlePosition = posMap[props["titlePosition"] as? String ?? ""] ?? .atTop
            }
            nsBox.titleFont = font
            if nsBox.boxType == .custom {
                nsBox.borderWidth = number(style["borderWidth"]) ?? 1
                if let bg = style["backgroundColor"] { nsBox.fillColor = CraftMacColor.parse(bg, fallback: .clear) }
                if let border = style["borderColor"] { nsBox.borderColor = CraftMacColor.parse(border, fallback: .separatorColor) }
                if let radius = number(style["borderRadius"]) { nsBox.cornerRadius = radius }
            }
            let padX = number(props["paddingHorizontal"]) ?? number(props["contentMarginX"]) ?? 10
            let padY = number(props["paddingVertical"]) ?? number(props["contentMarginY"]) ?? 8
            nsBox.contentViewMargins = CGSize(width: max(0, padX), height: max(0, padY))
            if flow == nil {
                let content = CraftMacFlow()
                content.style = style
                nsBox.contentView = content
                flow = content
            }
        }
        nsBox.setAccessibilityIdentifier(identifier)
        if let accessible = label ?? (nsBox.title.isEmpty ? nil : nsBox.title) {
            nsBox.setAccessibilityLabel(accessible)
        }
    }

    private func configureColorWell(_ well: NSColorWell, label: String?, identifier: String) {
        let rawColor = props["value"] ?? props["color"]
        if let rawColor {
            let parsed = CraftMacColor.parse(rawColor, fallback: .controlAccentColor)
            if CraftMacColor.hexString(of: well.color, includeAlpha: true) != CraftMacColor.hexString(of: parsed, includeAlpha: true) {
                well.color = parsed
            }
        }
        well.isEnabled = props["disabled"] as? Bool != true
        let supportsAlpha = props["supportsAlpha"] as? Bool == true
        if #available(macOS 13.0, *) {
            let styleName = (props["colorWellStyle"] as? String) ?? (props["style"] as? String) ?? (props["variant"] as? String) ?? "default"
            switch styleName {
            case "minimal": well.colorWellStyle = .minimal
            case "expanded": well.colorWellStyle = .expanded
            default: well.colorWellStyle = .default
            }
        }
        if #available(macOS 14.0, *) {
            well.supportsAlpha = supportsAlpha
        }
        if supportsAlpha { NSColorPanel.shared.showsAlpha = true }
        well.setAccessibilityIdentifier(identifier)
        well.setAccessibilityLabel(label ?? "Color")
    }

    @objc func colorChanged() {
        guard let well = control as? NSColorWell else { return }
        let supportsAlpha = props["supportsAlpha"] as? Bool == true
        let hex = CraftMacColor.hexString(of: well.color, includeAlpha: supportsAlpha)
        let (r, g, b, a) = CraftMacColor.rgbaComponents(of: well.color)
        fireValue([
            "value": hex,
            "color": hex,
            "hex": hex,
            "r": r,
            "g": g,
            "b": b,
            "a": a,
        ])
    }

    @objc func changed() {
        let state: NSControl.StateValue? = (control as? NSSwitch)?.state ?? (control as? NSButton)?.state
        let value: Any = (control as? NSPopUpButton)?.selectedItem?.representedObject ?? (state == .on)
        fire("onValueChange", ["value": value, "nativeEvent": ["value": value]])
    }
    func controlTextDidChange(_ notification: Notification) { if let field = notification.object as? NSTextField { input(field.stringValue); suggestions?.edited() } }
    func textDidChange(_ notification: Notification) { if let text = notification.object as? NSTextView { input(text.string) } }
    /// The caret and selection, as UTF-16 offsets (JavaScript string indices): `onSelectionChange`.
    func textViewDidChangeSelection(_ notification: Notification) {
        guard let text = notification.object as? NSTextView, events["onSelectionChange"] != nil else { return }
        let range = text.selectedRange()
        let key = "\(range.location):\(range.length)"
        guard key != lastSelection else { return }
        lastSelection = key
        fire("onSelectionChange", ["start": range.location, "end": range.location + range.length, "selection": ["start": range.location, "end": range.location + range.length], "nativeEvent": ["selection": ["start": range.location, "end": range.location + range.length]]])
    }
    /// Escape a text control has no use for: it closes the popover the control is in, and any other window's screen hears it.
    private func escape(from view: NSView) {
        if let close = (view.window as? CraftMacEscapeClosing)?.onEscape { close(); return }
        renderer?.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": "escape"]])
    }
    func input(_ value: String) { fire("onChangeText", ["text": value, "value": value, "nativeEvent": ["text": value, "value": value]]) }
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)), (textView as? CraftMacTextView)?.ghost.isEmpty ?? true {
            // Escape in an editor is the screen's too (it closes the open to-do), unless a completion is showing.
            escape(from: textView); return true
        }
        if commandSelector == #selector(NSResponder.insertTab(_:)), let editor = textView as? CraftMacTextView, !editor.ghost.isEmpty, events["onAcceptCompletion"] != nil {
            let accepted = editor.ghost; editor.ghost = ""; fire("onAcceptCompletion", ["text": accepted, "value": accepted]); return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)), !NSEvent.modifierFlags.contains(.shift), events["onSubmitEditing"] != nil { fire("onSubmitEditing", ["text": textView.string]); return true }
        return false
    }
    /// Single-line fields: Return submits, and leaving the field blurs it, as on the web.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        // An open suggestions list takes the arrows, Return and Escape first; focus stays in the field.
        if let suggestions, suggestions.handle(commandSelector) { return true }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) { escape(from: control); return true }
        if commandSelector == #selector(NSResponder.insertNewline(_:)), events["onSubmitEditing"] != nil { fire("onSubmitEditing", ["text": textView.string, "value": textView.string, "nativeEvent": ["text": textView.string]]); return true }
        // The keys a list driven from a field needs (a command bar, an address bar's suggestions), in the web's names.
        let keys: [Selector: String] = [#selector(NSResponder.moveUp(_:)): "ArrowUp", #selector(NSResponder.moveDown(_:)): "ArrowDown",
            #selector(NSResponder.insertTab(_:)): "Tab", #selector(NSResponder.insertBacktab(_:)): "Tab"]
        if let key = keys[commandSelector], events["onKeyPress"] != nil {
            fire("onKeyPress", ["key": key, "shiftKey": commandSelector == #selector(NSResponder.insertBacktab(_:)), "text": textView.string]); return true
        }
        return false
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        suggestions?.dismiss()
        fire("onEndEditing", ["text": field.stringValue, "value": field.stringValue]); fire("onBlur", ["text": field.stringValue, "value": field.stringValue])
    }
    func textDidEndEditing(_ notification: Notification) {
        guard let text = notification.object as? NSTextView else { return }
        fire("onEndEditing", ["text": text.string, "value": text.string]); fire("onBlur", ["text": text.string, "value": text.string])
    }
    override func mouseDown(with event: NSEvent) {
        if isPressable && (isPressDisabled || isHiddenOrHasHiddenAncestor) { return }
        if isPressable { updatePressFocus(pointer: true) }
        downPoint = event.locationInWindow
        if style["pressStyle"] is [String: Any] { pressing = true; applyAppearance(animated: false) }
        if events["onPointerMove"] != nil {
            pointerDragging = true
            let local = convert(event.locationInWindow, from: nil)
            var movePayload = pointerPayload(for: event)
            for (k, v) in pointerPayload(at: local, state: "began") { movePayload[k] = v }
            fire("onPointerMove", movePayload)
        }
        let trackingPan = isPanEnabled
        if let hold = holdConfirm {
            let local = convert(event.locationInWindow, from: nil)
            hold.beginHold(at: local)
        } else if trackingPan {
            panStartWindow = event.locationInWindow
            panLastWindow = event.locationInWindow
            panLastTimestamp = event.timestamp
            panVelocity = .zero
            panCandidate = true
            panActive = false
        } else if events["onPress"] != nil {
            if props["draggable"] as? Bool != true { fire("onPress", pointerPayload(for: event)) }
        }
        if holdConfirm == nil && !trackingPan && events["onPress"] == nil && events["onPointerMove"] == nil {
            super.mouseDown(with: event)
        }
    }
    override func rightMouseDown(with event: NSEvent) { fire("onLongPress", ["x": event.locationInWindow.x, "y": event.locationInWindow.y]) }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, bounds.contains(convert(point, from: superview)) else { return nil }
        if holdConfirm != nil, NSApp.currentEvent?.type == .leftMouseDown { return self }
        if events["onLongPress"] != nil, NSApp.currentEvent?.type == .rightMouseDown { return self }
        let capturesPress = isPressable && events["onPress"] != nil
        let capturesDrag = props["draggable"] as? Bool == true && NSApp.currentEvent?.type == .leftMouseDown
        if capturesPress || capturesDrag {
            // A row owns its text and decoration, but not an embedded control.
            // Keep the original AppKit hit for controls and nested actions.
            if !isPressDisabled, let hit = super.hitTest(point) {
                var view: NSView? = hit
                while let child = view, child !== self {
                    if child is NSButton || child is NSSwitch || child is NSSlider { return hit }
                    if let nested = child as? CraftMacBox,
                       nested.kind == "TextInput" || (nested.isPressable && nested.events["onPress"] != nil) { return hit }
                    view = child.superview
                }
            }
            return self
        }
        if isPanEnabled, NSApp.currentEvent?.type == .leftMouseDown {
            if let hit = super.hitTest(point), hit is NSControl || hit is NSTextView { return hit }
            return self
        }
        return super.hitTest(point)
    }
}

/// Directional gradient sweep layer for `pulse="shimmer"` / `shimmer={true}` on macOS (#667).
final class CraftMacShimmerLayer: CAGradientLayer {
    override init() {
        super.init()
        setup()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        isOpaque = false
        masksToBounds = true
        zPosition = 50
        startPoint = CGPoint(x: 0, y: 0.35)
        endPoint = CGPoint(x: 1, y: 0.65)
        colors = [
            NSColor.white.withAlphaComponent(0).cgColor,
            NSColor.white.withAlphaComponent(0.36).cgColor,
            NSColor.white.withAlphaComponent(0).cgColor,
        ]
        locations = [0, 0.5, 1]
    }

    func sync(to box: CraftMacBox) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if frame != box.bounds { frame = box.bounds }
        let radius = box.layer?.cornerRadius ?? 0
        if cornerRadius != radius { cornerRadius = radius }
        if let curve = box.layer?.cornerCurve, cornerCurve != curve { cornerCurve = curve }
    }
}

/// UI-thread overlay layer rendering linear or radial hold-to-confirm progress on macOS (#667).
final class CraftMacHoldProgressLayer: CALayer {
    let fillLayer = CAShapeLayer()
    var mode: CraftMacHoldConfirmController.Mode = .linear
    var progress: CGFloat = 0 { didSet { updatePath() } }
    var origin: CGPoint = .zero { didSet { updatePath() } }
    var fillTint: NSColor = NSColor.white.withAlphaComponent(0.28) {
        didSet { fillLayer.fillColor = fillTint.cgColor }
    }

    override init() {
        super.init()
        setup()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        isOpaque = false
        masksToBounds = true
        zPosition = 40
        fillLayer.fillColor = fillTint.cgColor
        addSublayer(fillLayer)
    }

    func sync(to box: CraftMacBox) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if frame != box.bounds { frame = box.bounds }
        let radius = box.layer?.cornerRadius ?? 0
        if cornerRadius != radius { cornerRadius = radius }
        if let curve = box.layer?.cornerCurve, cornerCurve != curve { cornerCurve = curve }
        updatePath()
    }

    private func updatePath() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let clamped = min(1, max(0, progress))
        guard clamped > 0.001, bounds.width > 0, bounds.height > 0 else {
            fillLayer.path = nil
            return
        }
        switch mode {
        case .linear:
            fillLayer.path = CGPath(rect: CGRect(x: 0, y: 0, width: bounds.width * clamped, height: bounds.height), transform: nil)
        case .radial:
            let center = (origin.x > 0 || origin.y > 0) ? origin : CGPoint(x: bounds.midX, y: bounds.midY)
            let dx = max(center.x, bounds.width - center.x)
            let dy = max(center.y, bounds.height - center.y)
            let maxRadius = hypot(dx, dy)
            let r = maxRadius * clamped
            fillLayer.path = CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2), transform: nil)
        }
    }
}

/// Native UI-thread hold-to-confirm controller on macOS AppKit: advances a
/// smooth linear or radial fill while pressed, cancels and rolls back on early
/// release or out-of-bounds drag (16pt slop), and triggers threshold feedback
/// at 100% (#667).
final class CraftMacHoldConfirmController {
    enum Mode { case linear, radial }

    static func parseMode(_ raw: Any?) -> Mode? {
        if let enabled = raw as? Bool { return enabled ? .linear : nil }
        guard let text = (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        switch text {
        case "true", "linear", "bar": return .linear
        case "radial", "circle": return .radial
        default: return nil
        }
    }

    static func parseDurationMs(_ raw: Any?, defaultMs: Double) -> Double {
        guard let n = craftNativeNumber(raw) else { return defaultMs }
        let value = n.doubleValue
        guard value.isFinite, value > 0 else { return defaultMs }
        return min(max(value, 100), 10_000)
    }

    private weak var box: CraftMacBox?
    let overlay = CraftMacHoldProgressLayer()
    private var timer: Timer?

    private(set) var mode: Mode = .linear
    private(set) var duration: TimeInterval = 0.8
    private var hapticEnabled = true
    private var onComplete: (() -> Void)?
    private var onCancel: (() -> Void)?

    private(set) var isHolding = false
    private var rollingBack = false
    private(set) var confirmed = false
    private(set) var progress: CGFloat = 0
    private var phaseStart: CFTimeInterval = 0
    private var phaseFrom: CGFloat = 0
    private static let rollbackDuration: TimeInterval = 0.18
    private static let touchSlop: CGFloat = 16

    init(box: CraftMacBox) {
        self.box = box
    }

    deinit {
        timer?.invalidate()
    }

    func configure(
        mode: Mode,
        duration: TimeInterval,
        tint: NSColor?,
        haptic: Bool,
        onComplete: @escaping () -> Void,
        onCancel: (() -> Void)?
    ) {
        self.mode = mode
        self.duration = duration
        self.hapticEnabled = haptic
        self.onComplete = onComplete
        self.onCancel = onCancel
        overlay.mode = mode
        overlay.fillTint = tint ?? NSColor.white.withAlphaComponent(0.28)
    }

    func syncLayout() {
        guard let box else { return }
        overlay.sync(to: box)
    }

    func detach() {
        stopTimer()
        isHolding = false
        rollingBack = false
        confirmed = false
        progress = 0
        overlay.progress = 0
        overlay.removeFromSuperlayer()
        onComplete = nil
        onCancel = nil
    }

    func beginHold(at point: CGPoint, now: CFTimeInterval = CACurrentMediaTime()) {
        guard let box, let layer = box.layer else { return }
        if overlay.superlayer !== layer { layer.addSublayer(overlay) }
        overlay.origin = point
        overlay.sync(to: box)
        isHolding = true
        rollingBack = false
        confirmed = false
        phaseFrom = progress
        phaseStart = now
        startTimer()
    }

    func moveHold(to point: CGPoint, now: CFTimeInterval = CACurrentMediaTime()) {
        guard isHolding, !confirmed, let box else { return }
        let slopRect = box.bounds.insetBy(dx: -Self.touchSlop, dy: -Self.touchSlop)
        if !slopRect.contains(point) {
            cancelHold(now: now)
        }
    }

    func endHold(now: CFTimeInterval = CACurrentMediaTime()) {
        guard isHolding else { return }
        isHolding = false
        beginRollback(notifyCancel: !confirmed, now: now)
    }

    func cancelHold(now: CFTimeInterval = CACurrentMediaTime()) {
        guard isHolding else { return }
        isHolding = false
        beginRollback(notifyCancel: !confirmed, now: now)
    }

    private func beginRollback(notifyCancel: Bool, now: CFTimeInterval) {
        if notifyCancel { onCancel?() }
        guard progress > 0 else {
            finishRollback()
            return
        }
        if box?.isReduceMotionEnabled == true {
            finishRollback()
            return
        }
        rollingBack = true
        phaseFrom = progress
        phaseStart = now
        startTimer()
    }

    private func finishRollback() {
        rollingBack = false
        confirmed = false
        progress = 0
        overlay.progress = 0
        overlay.removeFromSuperlayer()
        stopTimer()
    }

    private func startTimer() {
        guard timer == nil else { return }
        let next = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.step(now: CACurrentMediaTime())
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    func step(now: CFTimeInterval) {
        guard let box, box.window != nil else {
            finishRollback()
            return
        }
        if isHolding && !confirmed {
            let elapsed = max(0, now - phaseStart)
            let remainingSpan = max(0.01, duration * Double(1 - phaseFrom))
            let next = min(1, phaseFrom + CGFloat(elapsed / remainingSpan) * (1 - phaseFrom))
            progress = next
            overlay.progress = box.isReduceMotionEnabled ? (next >= 1 ? 1 : 0.35) : next
            if next >= 1 {
                confirmed = true
                stopTimer()
                if hapticEnabled {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
                }
                onComplete?()
            }
        } else if rollingBack {
            let elapsed = max(0, now - phaseStart)
            let fraction = min(1, CGFloat(elapsed / Self.rollbackDuration))
            let next = max(0, phaseFrom * (1 - fraction))
            progress = next
            overlay.progress = next
            if fraction >= 1 {
                finishRollback()
            }
        } else {
            stopTimer()
        }
    }
}

final class CraftMacSidebarRow: NSTableRowView {
    /// How far the selection pill stands in from the sidebar's edges (`selectionInset`).
    var inset: CGFloat = 4
    /// The pill is a quiet grey in both appearances, so what stands on it is drawn as on any other row.
    /// AppKit otherwise reads a selected row as a dark, emphasized one and draws its label and icon white,
    /// which on the light appearance's pale pill cannot be read.
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            NSColor.labelColor.withAlphaComponent(0.1).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: 1), xRadius: 7, yRadius: 7).fill()
        }
    }
}

final class CraftMacSidebar: NSScrollView, NSOutlineViewDataSource, NSOutlineViewDelegate {
    final class Item { let id: String; let label: String; let icon: String; let badge: String; let color: NSColor; let children: [Item]
        init(_ raw: [String: Any]) { id = raw["id"] as? String ?? ""; label = raw["label"] as? String ?? raw["header"] as? String ?? ""; icon = raw["icon"] as? String ?? ""; badge = raw["badge"].map { $0 is NSNull ? "" : String(describing: $0) } ?? ""; color = CraftMacColor.parse(raw["color"], fallback: .controlAccentColor); children = (raw["items"] as? [[String: Any]] ?? []).map(Item.init) }
    }
    weak var box: CraftMacBox?
    let outline = NSOutlineView()
    var sections: [Item] = []
    var fingerprint = ""
    /// `rowHeight` and `labelFontSize` props: a Things-like sidebar is 24 points tall at 15.
    var rowHeight: CGFloat = 32
    var labelSize: CGFloat = 13
    /// `labelFontWeight`: `regular` (the default), `medium`, `semibold` or `bold`.
    var labelWeight: NSFont.Weight = .regular
    /// `selectionInset`: the selection pill's distance from the sidebar's edges.
    var selectionInset: CGFloat = 4
    /// `contentInset`: how far a row's icon (or its label, with no icon) and its badge stand inside the pill.
    var contentInset: CGFloat = 20
    init(box: CraftMacBox) {
        self.box = box; super.init(frame: .zero)
        hasVerticalScroller = true; drawsBackground = false
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("label")); outline.addTableColumn(column); outline.outlineTableColumn = column
        outline.headerView = nil; outline.style = .plain; outline.backgroundColor = .clear
        outline.rowSizeStyle = .default; outline.indentationPerLevel = 0
        // A section header scrolls away with its rows. A floating one pins to the top of the
        // sidebar and draws a rule under itself, which under a transparent title bar is a
        // hairline across the sidebar beside the traffic lights.
        outline.floatsGroupRows = false
        // Cells span the row, so `selectionInset` and `contentInset` are measured from the sidebar's own edges.
        outline.intercellSpacing = .zero
        outline.dataSource = self; outline.delegate = self; outline.autoresizesOutlineColumn = true; documentView = outline
    }
    required init?(coder: NSCoder) { fatalError("Native sidebar is created from STX") }
    func configure(_ props: [String: Any]) {
        let raw = (props["sections"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        let data = (try? JSONSerialization.data(withJSONObject: raw, options: .sortedKeys)) ?? Data()
        // Written as attributes (`rowHeight="24"`) they arrive as text.
        func size(_ key: String) -> CGFloat? { number(props[key]) ?? (props[key] as? String).flatMap(Double.init).map { CGFloat($0) } }
        rowHeight = size("rowHeight") ?? 32
        labelSize = size("labelFontSize") ?? 13
        let weights: [String: NSFont.Weight] = ["regular": .regular, "medium": .medium, "semibold": .semibold, "bold": .bold]
        labelWeight = (props["labelFontWeight"] as? String).flatMap { weights[$0] } ?? .regular
        selectionInset = size("selectionInset") ?? 4
        contentInset = size("contentInset") ?? 20
        let next = String(decoding: data, as: UTF8.self) + "|\(rowHeight)|\(labelSize)|\(labelWeight.rawValue)|\(selectionInset)|\(contentInset)"
        if next != fingerprint {
            fingerprint = next
            sections = raw.map(Item.init)
            outline.reloadData()
            outline.expandItem(nil, expandChildren: true)
            if contentSize.width > 0 {
                outline.tableColumns.first?.width = contentSize.width
                outline.frame.size.width = contentSize.width
            }
            needsLayout = true
        }
        if let selected = props["selected"] as? String { for index in 0..<outline.numberOfRows { if (outline.item(atRow: index) as? Item)?.id == selected { outline.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false); break } } }
    }
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? Item)?.children.count ?? sections.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { (item as? Item)?.children[index] ?? sections[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { !(item as! Item).children.isEmpty }
    func outlineView(_ outlineView: NSOutlineView, isGroupItem item: Any) -> Bool { !(item as! Item).children.isEmpty }
    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool { (item as! Item).children.isEmpty }
    func outlineView(_ outlineView: NSOutlineView, shouldShowOutlineCellForItem item: Any) -> Bool { false }
    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        let item = item as! Item
        return item.children.isEmpty ? rowHeight : item.label.isEmpty ? 12 : max(24, rowHeight - 4)
    }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        let row = CraftMacSidebarRow(); row.isEmphasized = false; row.inset = selectionInset; return row
    }
    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let item = item as! Item
        let cell = NSTableCellView(); let label = NSTextField(labelWithString: item.label)
        label.font = NSFont.systemFont(ofSize: labelSize, weight: labelWeight); label.lineBreakMode = .byTruncatingTail; cell.textField = label; cell.addSubview(label)
        if !item.children.isEmpty { label.font = NSFont.systemFont(ofSize: 11, weight: .semibold); label.textColor = .secondaryLabelColor }
        label.translatesAutoresizingMaskIntoConstraints = false
        let badge = NSTextField(labelWithString: item.badge); badge.font = NSFont.systemFont(ofSize: 11, weight: labelWeight); badge.textColor = .secondaryLabelColor
        badge.translatesAutoresizingMaskIntoConstraints = false; badge.setContentHuggingPriority(.required, for: .horizontal); badge.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); cell.addSubview(badge)
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: selectionInset + contentInset + (item.icon.isEmpty ? 0 : 24)), label.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -8), label.centerYAnchor.constraint(equalTo: cell.centerYAnchor), badge.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -(selectionInset + contentInset)), badge.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
        if !item.icon.isEmpty { let image = NSImageView(image: CraftMacSymbols.image(item.icon) ?? NSImage()); image.contentTintColor = item.color; // Not the cell's `imageView`: AppKit recolours that one white on a selected row, and a list's icon keeps its colour.
            image.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(image)
            NSLayoutConstraint.activate([image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: selectionInset + contentInset), image.centerYAnchor.constraint(equalTo: cell.centerYAnchor), image.widthAnchor.constraint(equalToConstant: 18), image.heightAnchor.constraint(equalToConstant: 18)]) }
        cell.setAccessibilityIdentifier(item.id); cell.setAccessibilityLabel(item.label)
        return cell
    }
    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard let item = outline.item(atRow: outline.selectedRow) as? Item, item.children.isEmpty, item.id != box?.props["selected"] as? String else { return }
        box?.fire("onValueChange", ["value": item.id, "nativeEvent": ["value": item.id]])
    }
    override func layout() {
        super.layout()
        if contentSize.width > 0 {
            outline.tableColumns.first?.width = contentSize.width
            outline.frame.size.width = contentSize.width
        }
    }
}

/// Flipped container for one `NSTabViewItem`'s child subtree so Craft's top-left layout fills `contentRect` cleanly (#678).
final class CraftMacTabPane: NSView {
    let box: CraftMacBox
    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        autoresizingMask = [.width, .height]
        addSubview(box)
    }
    required init?(coder: NSCoder) { fatalError("Native tab panes are created from STX") }
    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        box.frame = bounds
    }
}

/// Native `NSTabView` container supporting `.topTabsBezelBorder`, `.noTabsNoBorder`, and controlled tab selection (#678).
final class CraftMacTabView: NSTabView, NSTabViewDelegate {
    weak var box: CraftMacBox?
    private(set) var boxes: [CraftMacBox] = []
    private var tabSpecs: [(id: String, label: String)] = []
    private var isUpdating = false

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        self.delegate = self
        self.tabViewType = .topTabsBezelBorder
    }
    required init?(coder: NSCoder) { fatalError("Native tab views are created from STX") }

    func configure(_ props: [String: Any]) {
        isUpdating = true
        defer { isUpdating = false }
        let rawType = (props["tabViewType"] as? String) ?? (props["variant"] as? String) ?? "topTabsBezelBorder"
        switch rawType {
        case "noTabs", "noTabsNoBorder", "borderless": tabViewType = .noTabsNoBorder
        case "noTabsBezelBorder": tabViewType = .noTabsBezelBorder
        case "noTabsLineBorder": tabViewType = .noTabsLineBorder
        case "bottomTabs", "bottomTabsBezelBorder": tabViewType = .bottomTabsBezelBorder
        case "leftTabs", "leftTabsBezelBorder": tabViewType = .leftTabsBezelBorder
        case "rightTabs", "rightTabsBezelBorder": tabViewType = .rightTabsBezelBorder
        default: tabViewType = .topTabsBezelBorder
        }
        if let sizeName = props["controlSize"] as? String {
            switch sizeName {
            case "mini": controlSize = .mini
            case "small": controlSize = .small
            case "large": controlSize = .large
            default: controlSize = .regular
            }
        }
        applySelectedProp(props)
    }

    func setTabs(_ children: [CraftMacBox], props: [String: Any]) {
        isUpdating = true
        defer { isUpdating = false }

        let shown = children.filter { $0.kind != "Modal" }
        let rawTabs = props["tabs"] as? [Any] ?? []
        var specs: [(id: String, label: String)] = []
        for (index, child) in shown.enumerated() {
            let tabEntry = index < rawTabs.count ? rawTabs[index] : nil
            let entryDict = tabEntry as? [String: Any]
            let tabId = (entryDict?["id"] as? String)
                ?? (child.props["tabId"] as? String)
                ?? (child.props["value"] as? String)
                ?? child.id
            let tabLabel = (entryDict?["label"] as? String)
                ?? (entryDict?["title"] as? String)
                ?? (tabEntry as? String)
                ?? (child.props["label"] as? String)
                ?? (child.props["title"] as? String)
                ?? "Tab \(index + 1)"
            specs.append((id: tabId, label: tabLabel))
        }

        let sameBoxes = shown.count == boxes.count && zip(shown, boxes).allSatisfy { $0 === $1 }
        let sameSpecs = specs.count == tabSpecs.count && zip(specs, tabSpecs).allSatisfy { $0.id == $1.id && $0.label == $1.label }

        if !sameBoxes || !sameSpecs {
            let previousSelectedId = selectedTabViewItem?.identifier as? String
            var existingPanes: [String: CraftMacTabPane] = [:]
            for item in tabViewItems {
                if let pane = item.view as? CraftMacTabPane { existingPanes[pane.box.id] = pane }
                removeTabViewItem(item)
            }
            boxes = shown
            tabSpecs = specs
            for (child, spec) in zip(shown, specs) {
                let item = NSTabViewItem(identifier: spec.id)
                item.label = spec.label
                let pane = existingPanes[child.id] ?? CraftMacTabPane(box: child)
                if child.superview !== pane { pane.addSubview(child) }
                item.view = pane
                addTabViewItem(item)
            }
            if let previousSelectedId, let match = tabViewItems.first(where: { ($0.identifier as? String) == previousSelectedId }) {
                selectTabViewItem(match)
            } else if !tabViewItems.isEmpty {
                selectTabViewItem(at: 0)
            }
        }
        applySelectedProp(props)
        needsLayout = true
    }

    private func applySelectedProp(_ props: [String: Any]) {
        guard !tabViewItems.isEmpty else { return }
        if let wantedId = (props["selectedTab"] as? String) ?? (props["value"] as? String),
           let idx = tabViewItems.firstIndex(where: { ($0.identifier as? String) == wantedId }) {
            if indexOfTabViewItem(selectedTabViewItem ?? tabViewItems[0]) != idx {
                selectTabViewItem(at: idx)
            }
            return
        }
        if let rawIndex = number(props["selectedIndex"]) {
            let idx = Int(rawIndex)
            if tabViewItems.indices.contains(idx) {
                let current = selectedTabViewItem.map { indexOfTabViewItem($0) } ?? -1
                if current != idx { selectTabViewItem(at: idx) }
            }
        }
    }

    func fitting(width: CGFloat) -> CGSize {
        let chromeH: CGFloat = tabViewType == .noTabsNoBorder ? 0 : 40
        let chromeW: CGFloat = tabViewType == .noTabsNoBorder ? 0 : 24
        let innerW = max(1, width - chromeW)
        let selectedBox = (selectedTabViewItem?.view as? CraftMacTabPane)?.box ?? boxes.first
        let contentHeight = selectedBox?.measure(width: innerW, stretch: true).height ?? 0
        return CGSize(width: width, height: max(chromeH + 24, contentHeight + chromeH))
    }

    override func layout() {
        super.layout()
        if let pane = selectedTabViewItem?.view as? CraftMacTabPane {
            pane.frame = contentRect
            pane.needsLayout = true
            pane.box.needsLayout = true
        }
    }

    func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        guard let item = tabViewItem else { return }
        if let pane = item.view as? CraftMacTabPane {
            pane.frame = contentRect
            pane.needsLayout = true
            pane.box.needsLayout = true
        }
        guard !isUpdating else { return }
        box?.renderer?.rebuildKeyViewLoop()
        let index = indexOfTabViewItem(item)
        let id = item.identifier as? String ?? ""
        let payload: [String: Any] = ["index": index, "value": id, "id": id, "label": item.label]
        if let tabHandler = box?.events["onTabChange"] {
            var full = payload; full["nativeEvent"] = payload
            box?.renderer?.runtime.event(tabHandler, payload: full)
        } else {
            box?.fireValue(payload)
        }
    }
}

/// Shared coordinator bridging `NSFontManager.shared` / `NSFontPanel.shared` to `FontPicker` controls and `craft.fontPanel` (#678).
final class CraftMacFontPanelCoordinator: NSObject {
    static let shared = CraftMacFontPanelCoordinator()
    private var activeToken: ObjectIdentifier?
    private var currentFont: NSFont = .systemFont(ofSize: 13)
    private var changeHandler: (([String: Any]) -> Void)?

    static func resolveWeight(_ raw: Any?) -> NSFont.Weight {
        if let num = number(raw) {
            if num >= 800 { return .heavy }
            if num >= 700 { return .bold }
            if num >= 600 { return .semibold }
            if num >= 500 { return .medium }
            if num <= 200 { return .ultraLight }
            if num <= 300 { return .light }
            return .regular
        }
        switch (raw as? String)?.lowercased() ?? "" {
        case "ultralight", "100": return .ultraLight
        case "thin", "200": return .thin
        case "light", "300": return .light
        case "medium", "500": return .medium
        case "semibold", "600": return .semibold
        case "bold", "700": return .bold
        case "heavy", "800": return .heavy
        case "black", "900": return .black
        default: return .regular
        }
    }

    static func resolveFont(family: String?, size: CGFloat?, weight: Any?) -> NSFont {
        let pointSize = max(6, size ?? 13)
        let fontWeight = resolveWeight(weight)
        if let family, !family.isEmpty, family.lowercased() != "system" {
            let traits: NSFontTraitMask = fontWeight.rawValue >= NSFont.Weight.semibold.rawValue ? [.boldFontMask] : []
            if let matched = NSFontManager.shared.font(withFamily: family, traits: traits, weight: fontWeight.rawValue >= NSFont.Weight.semibold.rawValue ? 9 : 5, size: pointSize) {
                return matched
            }
            if let direct = NSFont(name: family, size: pointSize) { return direct }
        }
        return NSFont.systemFont(ofSize: pointSize, weight: fontWeight)
    }

    static func fontPayload(_ font: NSFont) -> [String: Any] {
        let traits = NSFontManager.shared.traits(of: font)
        let isBold = traits.contains(.boldFontMask)
        let isItalic = traits.contains(.italicFontMask)
        let numericWeight = NSFontManager.shared.weight(of: font)
        let weightName: String
        switch numericWeight {
        case ...2: weightName = "ultraLight"
        case 3...4: weightName = "light"
        case 5: weightName = "regular"
        case 6...7: weightName = "medium"
        case 8: weightName = "semibold"
        case 9...10: weightName = "bold"
        default: weightName = "heavy"
        }
        return [
            "family": font.familyName ?? font.displayName ?? font.fontName,
            "fontName": font.fontName,
            "size": Double(font.pointSize),
            "weight": weightName,
            "bold": isBold,
            "italic": isItalic,
        ]
    }

    @discardableResult
    func open(
        family: String?,
        size: CGFloat?,
        weight: Any?,
        token: ObjectIdentifier,
        orderFront: Bool = true,
        onChange: @escaping ([String: Any]) -> Void
    ) -> [String: Any] {
        let font = Self.resolveFont(family: family, size: size, weight: weight)
        currentFont = font
        activeToken = token
        changeHandler = onChange
        let manager = NSFontManager.shared
        manager.target = self
        manager.action = #selector(changeFont(_:))
        manager.setSelectedFont(font, isMultiple: false)
        if orderFront { manager.orderFrontFontPanel(nil) }
        var result = Self.fontPayload(font)
        result["opened"] = true
        return result
    }

    func close(token: ObjectIdentifier? = nil) {
        if let token, activeToken != token { return }
        activeToken = nil
        changeHandler = nil
        if NSFontManager.shared.target === self { NSFontManager.shared.target = nil }
        if NSFontPanel.sharedFontPanelExists { NSFontPanel.shared.orderOut(nil) }
    }

    @objc func changeFont(_ sender: Any?) {
        let converted: NSFont
        if let manager = sender as? NSFontManager {
            converted = manager.convert(currentFont)
        } else {
            converted = NSFontManager.shared.convert(currentFont)
        }
        applyFont(converted)
    }

    func applyFont(_ font: NSFont) {
        currentFont = font
        changeHandler?(Self.fontPayload(font))
    }
}

/// Native macOS `FontPicker` row (preview label + "Select…" button wired to `NSFontPanel`) (#678).
final class CraftMacFontPicker: NSView {
    weak var box: CraftMacBox?
    let previewField: NSTextField
    let selectButton: NSButton
    private(set) var selectedFont: NSFont = .systemFont(ofSize: 13)

    init(box: CraftMacBox) {
        self.box = box
        self.previewField = NSTextField(labelWithString: "")
        self.selectButton = NSButton(title: "Select…", target: nil, action: nil)
        super.init(frame: .zero)
        previewField.isBezeled = true
        previewField.bezelStyle = .roundedBezel
        previewField.isEditable = false
        previewField.isSelectable = false
        previewField.drawsBackground = true
        previewField.lineBreakMode = .byTruncatingTail
        selectButton.bezelStyle = .rounded
        selectButton.target = self
        selectButton.action = #selector(openPanel)
        addSubview(previewField)
        addSubview(selectButton)
        refreshLabel()
    }
    required init?(coder: NSCoder) { fatalError("Native font pickers are created from STX") }

    func configure(_ props: [String: Any], label: String?, identifier: String) {
        let family = (props["family"] as? String) ?? (props["fontFamily"] as? String)
        let size = number(props["size"]) ?? number(props["fontSize"])
        let weight = props["weight"] ?? props["fontWeight"]
        if family != nil || size != nil || weight != nil {
            selectedFont = CraftMacFontPanelCoordinator.resolveFont(family: family, size: size, weight: weight)
            refreshLabel()
        }
        selectButton.title = (props["buttonTitle"] as? String) ?? "Select…"
        let enabled = props["disabled"] as? Bool != true
        selectButton.isEnabled = enabled
        previewField.isEnabled = enabled
        setAccessibilityIdentifier(identifier)
        selectButton.setAccessibilityLabel(label ?? "Select Font")
        needsLayout = true
    }

    private func refreshLabel() {
        let family = selectedFont.familyName ?? selectedFont.displayName ?? selectedFont.fontName
        let sizeText = selectedFont.pointSize.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(selectedFont.pointSize))
            : String(format: "%.1f", selectedFont.pointSize)
        previewField.stringValue = "\(family) \(sizeText)"
        previewField.font = NSFont(descriptor: selectedFont.fontDescriptor, size: min(14, max(10, selectedFont.pointSize))) ?? selectedFont
    }

    @objc func openPanel() {
        _ = CraftMacFontPanelCoordinator.shared.open(
            family: selectedFont.familyName ?? selectedFont.fontName,
            size: selectedFont.pointSize,
            weight: nil,
            token: ObjectIdentifier(self),
            orderFront: true
        ) { [weak self] payload in
            guard let self else { return }
            let fam = payload["family"] as? String
            let sz = (payload["size"] as? Double).map { CGFloat($0) }
            let wt = payload["weight"]
            self.selectedFont = CraftMacFontPanelCoordinator.resolveFont(family: fam, size: sz, weight: wt)
            self.refreshLabel()
            self.box?.fireValue(payload)
        }
    }

    func applySelectedFont(_ font: NSFont) {
        selectedFont = font
        refreshLabel()
        box?.fireValue(CraftMacFontPanelCoordinator.fontPayload(font))
    }

    func teardown() {
        CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
    }

    override func layout() {
        super.layout()
        let buttonWidth = max(72, selectButton.intrinsicContentSize.width + 12)
        let spacing: CGFloat = 8
        let fieldWidth = max(40, bounds.width - buttonWidth - spacing)
        let fieldHeight = min(bounds.height, 24)
        let y = max(0, (bounds.height - fieldHeight) / 2)
        previewField.frame = CGRect(x: 0, y: y, width: fieldWidth, height: fieldHeight)
        selectButton.frame = CGRect(x: fieldWidth + spacing, y: max(0, (bounds.height - 24) / 2), width: buttonWidth, height: 24)
    }
}

/// One pane of a split: the box it shows fills it. A pane rather than the box itself, because the split
/// hides a collapsed pane and a box's own `isHidden` belongs to its style.
final class CraftMacSplitPane: NSView {
    let box: CraftMacBox
    private var sidebarBackdrop: NSVisualEffectView?
    init(box: CraftMacBox) { self.box = box; super.init(frame: .zero); addSubview(box) }
    required init?(coder: NSCoder) { fatalError("Native split panes are created from STX") }
    override var isFlipped: Bool { true }
    func setSidebarMaterial(_ enabled: Bool) {
        if enabled {
            if sidebarBackdrop == nil {
                let material = NSVisualEffectView(frame: bounds)
                material.material = .sidebar
                material.blendingMode = .behindWindow
                material.state = .followsWindowActiveState
                addSubview(material, positioned: .below, relativeTo: box)
                sidebarBackdrop = material
            }
        } else if let material = sidebarBackdrop {
            material.removeFromSuperview()
            sidebarBackdrop = nil
        }
    }
    override func layout() {
        super.layout()
        sidebarBackdrop?.frame = bounds
        box.frame = bounds
        box.needsLayout = true
    }
}

/// Companion `NSSplitViewController` used when `SplitView` opts into `fullHeightSidebar` or trailing `inspector` panes (#678).
final class CraftMacSplitController: NSSplitViewController {
    weak var owner: CraftMacSplit?

    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        owner?.handleControllerResize()
    }
}

/// `SplitView`: its children side by side (`orientation="horizontal"`, the default) or stacked
/// (`"vertical"`), with dividers a person drags. Each child sets its own pane's rules: `minSize`, `maxSize`,
/// `initialSize` (points or a percentage), `collapsible` and `collapsed`, or for the first three its
/// `minWidth`, `maxWidth` and `width` (heights when stacked). A pane with no initial size shares what the
/// others leave and takes up a window resize. `autosaveName` keeps the sizes and collapsed panes across
/// launches. `onResize({ sizes })` reports the sizes once a drag or resize settles; `onCollapseChange({ index,
/// collapsed })` reports a pane collapsed or expanded by a drag, a double click on its divider, the View
/// menu's sidebar item or the screen.
final class CraftMacSplit: NSSplitView, NSSplitViewDelegate {
    struct Rule { var min: CGFloat = 0; var max: CGFloat = .infinity; var initial: Any?; var collapsible = false; var collapsed: Bool? }
    weak var box: CraftMacBox?
    private(set) var boxes: [CraftMacBox] = []
    private(set) var panes: [CraftMacSplitPane] = []
    private(set) var splitController: CraftMacSplitController?
    private(set) var fullHeightSidebar = false
    private(set) var hasInspectorProp = false
    private var animateCollapse = true
    private var rules: [Rule] = []
    private var saveName: String?
    private var customDividerColor: NSColor?
    /// Sizes are placed once the split has a size: from what was saved, else from the panes' initial sizes.
    private var placed = false
    /// Each pane's size before it collapsed, by box id, so expanding it brings that size back.
    private var expanded: [String: CGFloat] = [:]
    /// The `collapsed` prop last applied to each pane: a prop that has not changed does not undo a person's drag.
    private var appliedCollapse: [String: Bool] = [:]
    /// Last applied sizing rule signature per pane id so bound pane props arriving via `updateNode` take effect (#673).
    private var appliedRuleKeys: [String: String] = [:]
    private var reportedCollapse: [String: Bool] = [:]
    private var reportedSizes: [CGFloat]?
    private var reportPending = false
    /// How long a drag or resize must settle before `onResize` reports it.
    static let reportDelay: TimeInterval = 0.1

    init(box: CraftMacBox) {
        self.box = box; super.init(frame: .zero)
        delegate = self; isVertical = true; dividerStyle = .thin
    }
    required init?(coder: NSCoder) { fatalError("Native split views are created from STX") }

    override var dividerColor: NSColor { customDividerColor ?? .separatorColor }

    override func layout() {
        if !placed { placeFirst() }
        super.layout()
    }

    func configure(_ props: [String: Any]) {
        let sideBySide = props["orientation"] as? String != "vertical"
        let style: NSSplitView.DividerStyle = ["thick": .thick, "paneSplitter": .paneSplitter][props["dividerStyle"] as? String ?? ""] ?? .thin
        if sideBySide != isVertical { isVertical = sideBySide; placed = false; needsLayout = true }
        if style != dividerStyle { dividerStyle = style }
        let name = (props["autosaveName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if name != saveName { saveName = name; placed = false; needsLayout = true }
        let nextColor = (props["dividerColor"] as? String).flatMap { $0.isEmpty ? nil : CraftMacColor.parse($0, fallback: .separatorColor) }
        if nextColor != customDividerColor { customDividerColor = nextColor; needsDisplay = true }
        let wantFullHeight = Self.flag(props["fullHeightSidebar"]) == true
        let wantInspector = Self.flag(props["inspector"]) == true
        animateCollapse = Self.flag(props["animateCollapse"]) ?? true
        if wantFullHeight != fullHeightSidebar || wantInspector != hasInspectorProp {
            fullHeightSidebar = wantFullHeight
            hasInspectorProp = wantInspector
            if !boxes.isEmpty { rebuildControllerIfNeeded() }
        }
        applyFullHeightWindowStyle()
    }

    private var usesController: Bool {
        fullHeightSidebar || hasInspectorProp || inspectorIndex != nil
    }

    private func applyFullHeightWindowStyle() {
        guard fullHeightSidebar, let win = window else { return }
        if !win.styleMask.contains(.fullSizeContentView) {
            win.styleMask.insert(.fullSizeContentView)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyFullHeightWindowStyle()
    }

    func teardown() {
        // A screen dismissed right after a drag goes before the delayed save runs, so save now. The view
        // itself leaves the window later, and must not write over what its replacement saves by then.
        if reportPending, available > 0 { save() }
        saveName = nil
        if let controller = splitController {
            for item in controller.splitViewItems { controller.removeSplitViewItem(item) }
            controller.owner = nil
            splitController = nil
        }
    }

    private func makeSplitViewItem(for index: Int, pane: CraftMacSplitPane, rule: Rule) -> NSSplitViewItem {
        let vc = NSViewController()
        vc.view = pane
        let item: NSSplitViewItem
        let isLeadingSidebar = fullHeightSidebar && index == 0
        let isTrailingInspector = index == inspectorIndex
        if isLeadingSidebar {
            item = NSSplitViewItem(sidebarWithViewController: vc)
            item.allowsFullHeightLayout = true
            item.titlebarSeparatorStyle = .automatic
            pane.setSidebarMaterial(pane.box.style["backgroundColor"] == nil)
        } else if isTrailingInspector {
            if #available(macOS 14.0, *) {
                item = NSSplitViewItem(inspectorWithViewController: vc)
            } else {
                item = NSSplitViewItem(viewController: vc)
            }
            item.allowsFullHeightLayout = true
            item.canCollapse = true
            pane.setSidebarMaterial(false)
        } else {
            item = NSSplitViewItem(viewController: vc)
            pane.setSidebarMaterial(false)
        }
        item.canCollapse = rule.collapsible || isTrailingInspector || (isLeadingSidebar && rule.collapsible)
        if rule.min > 0 { item.minimumThickness = rule.min }
        if rule.max.isFinite { item.maximumThickness = rule.max }
        return item
    }

    private func rebuildControllerIfNeeded() {
        guard usesController || splitController != nil else { return }
        let controller = splitController ?? CraftMacSplitController()
        controller.owner = self
        if controller.splitView !== self {
            for item in controller.splitViewItems { controller.removeSplitViewItem(item) }
            subviews = []
            controller.splitView = self
        } else {
            for item in controller.splitViewItems { controller.removeSplitViewItem(item) }
        }
        splitController = controller
        rules = boxes.map(rule(for:))
        for (index, pane) in panes.enumerated() {
            let item = makeSplitViewItem(for: index, pane: pane, rule: rules[index])
            controller.addSplitViewItem(item)
            if let wanted = rules[index].collapsed, item.canCollapse {
                item.isCollapsed = wanted
                appliedCollapse[boxes[index].id] = wanted
                reportedCollapse[boxes[index].id] = wanted
            }
        }
        applyFullHeightWindowStyle()
    }

    func handleControllerResize() {
        guard let controller = splitController else { return }
        for (index, item) in controller.splitViewItems.enumerated() where index < panes.count {
            panes[index].isHidden = item.isCollapsed
        }
        settled()
    }

    static func flag(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let value = value as? String { return value != "false" }
        return nil
    }
    private static func length(_ value: Any?, base: CGFloat) -> CGFloat? {
        dimension(value, base: base) ?? (value as? String).flatMap(Double.init).map { max(0, CGFloat($0)) }
    }
    private var mainLength: CGFloat { isVertical ? bounds.width : bounds.height }
    /// The length the panes share: the split's own, less its dividers.
    private var available: CGFloat { max(0, mainLength - dividerThickness * CGFloat(max(0, panes.count - 1))) }
    private func rule(for box: CraftMacBox) -> Rule {
        let props = box.props, style = box.layoutStyle, base = available
        var rule = Rule()
        rule.min = Self.length(props["minSize"] ?? style[isVertical ? "minWidth" : "minHeight"], base: base) ?? 0
        rule.max = Self.length(props["maxSize"] ?? style[isVertical ? "maxWidth" : "maxHeight"], base: base) ?? .infinity
        rule.initial = props["initialSize"] ?? style[isVertical ? "width" : "height"]
        rule.collapsible = Self.flag(props["collapsible"]) ?? false
        rule.collapsed = Self.flag(props["collapsed"])
        return rule
    }

    private func ruleKey(for rule: Rule) -> String {
        let initialKey = rule.initial.map { String(describing: $0) } ?? ""
        return "\(rule.min)|\(rule.max)|\(initialKey)"
    }

    /// Re-reads pane sizing/collapse rules after a child pane receives `updateNode`
    /// mutations (e.g. bound `:initialSize`, `:minSize`, `:maxSize`, `:collapsed`) (#673).
    func syncPaneRules() {
        rules = boxes.map(rule(for:))
        if !placed {
            placeFirst()
            needsLayout = true
            return
        }
        var initialChanged = false
        var limitsChanged = false
        for (index, box) in boxes.enumerated() {
            let key = ruleKey(for: rules[index])
            let previous = appliedRuleKeys[box.id]
            if previous != key {
                limitsChanged = true
                let oldInitial = previous?.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).last.map(String.init) ?? ""
                let newInitial = rules[index].initial.map { String(describing: $0) } ?? ""
                if oldInitial != newInitial { initialChanged = true }
                appliedRuleKeys[box.id] = key
            }
        }
        if initialChanged, available > 0 {
            let fresh = initialSizes()
            let sizes = fit(panes.indices.map { index in panes[index].isHidden ? 0 : fresh[index] }, keeping: nil)
            place(sizes)
        } else if limitsChanged, available > 0 {
            place(fit(currentSizes(), keeping: nil))
        }
        applyCollapseProps()
        needsLayout = true
    }

    /// The split's children, in order, made its panes. Called on every render of the split.
    func setPanes(_ children: [CraftMacBox]) {
        let shown = children.filter { $0.kind != "Modal" }
        let changed = shown.map(\.id) != boxes.map(\.id) || zip(shown, boxes).contains { $0 !== $1 }
        let previous = Dictionary(uniqueKeysWithValues: zip(boxes.map(\.id), panes.map { placed && !$0.isHidden ? size(of: $0) : nil }))
        if changed {
            var reused = Dictionary(uniqueKeysWithValues: panes.map { ($0.box.id, $0) })
            panes = shown.map { box in
                if let pane = reused.removeValue(forKey: box.id), pane.box === box { return pane }
                return CraftMacSplitPane(box: box)
            }
            boxes = shown
            for pane in panes where pane.box.superview !== pane { pane.addSubview(pane.box) }
            if usesController {
                rebuildControllerIfNeeded()
            } else {
                // Setting the list reorders the panes that stay without taking them out of the window.
                subviews = panes
            }
        } else if usesController && splitController == nil {
            rebuildControllerIfNeeded()
        }
        rules = boxes.map(rule(for:))
        if changed && placed {
            for (index, box) in boxes.enumerated() { appliedRuleKeys[box.id] = ruleKey(for: rules[index]) }
            // Panes that stay keep their sizes; a new pane takes its initial size.
            let fresh = initialSizes()
            var sizes = panes.indices.map { index in panes[index].isHidden ? 0 : (previous[boxes[index].id].flatMap { $0 } ?? fresh[index]) }
            sizes = fit(sizes, keeping: nil)
            place(sizes)
            applyCollapseProps()
            needsLayout = true
        } else if !changed && placed {
            syncPaneRules()
        } else {
            applyCollapseProps()
            needsLayout = true
        }
    }

    private func applyCollapseProps() {
        for (index, box) in boxes.enumerated() {
            guard let wanted = rules[index].collapsed, appliedCollapse[box.id] != wanted else { continue }
            appliedCollapse[box.id] = wanted
            // Before the split has a size, the first placement applies it.
            if placed, wanted != panes[index].isHidden { setCollapsed(index, wanted) }
        }
    }

    func size(of pane: NSView) -> CGFloat { isVertical ? pane.frame.width : pane.frame.height }
    /// Each pane's size now; a collapsed pane's is 0.
    func currentSizes() -> [CGFloat] { panes.map { $0.isHidden ? 0 : size(of: $0) } }

    /// The panes' first sizes: their initial sizes, and an even share of what is left for the panes without one.
    private func initialSizes() -> [CGFloat] {
        let total = available
        let asked = rules.map { rule in rule.initial.flatMap { Self.length($0, base: total) } }
        let fixed = asked.compactMap { $0 }.reduce(0, +)
        let free = asked.filter { $0 == nil }.count
        let share = free > 0 ? max(0, total - fixed) / CGFloat(free) : 0
        return fit(asked.indices.map { index in min(rules[index].max, max(rules[index].min, asked[index] ?? share)) }, keeping: nil)
    }

    /// Sizes changed to fill the split exactly, within each pane's limits. Panes without an initial size take
    /// the difference first, then the others from the last; `keeping` is changed only if nothing else can be.
    /// A collapsed pane stays at 0.
    private func fit(_ proposed: [CGFloat], keeping: Int?) -> [CGFloat] {
        var sizes = proposed
        for index in sizes.indices where index < panes.count && panes[index].isHidden { sizes[index] = 0 }
        let open = sizes.indices.filter { !($0 < panes.count && panes[$0].isHidden) }
        let flexible = open.filter { rules[$0].initial == nil && $0 != keeping }
        let fixed = open.reversed().filter { rules[$0].initial != nil && $0 != keeping }
        let order = flexible + fixed + (keeping.map { open.contains($0) ? [$0] : [] } ?? [])
        for _ in 0..<2 {
            for index in order {
                let delta = available - sizes.reduce(0, +)
                if abs(delta) < 0.5 { break }
                let target = min(rules[index].max, max(rules[index].min, sizes[index] + delta))
                sizes[index] = target
            }
        }
        // Limits that cannot all hold (a window narrower than the minimums) give way at the last open pane.
        let delta = available - sizes.reduce(0, +)
        if abs(delta) >= 0.5, let last = open.last { sizes[last] = max(0, sizes[last] + delta) }
        return sizes
    }

    /// The panes' frames, from their sizes along the split; the split draws its dividers in the gaps.
    private func place(_ sizes: [CGFloat]) {
        var offset: CGFloat = 0
        let cross = isVertical ? bounds.height : bounds.width
        for (pane, size) in zip(panes, sizes) {
            // A collapsed pane is no length at its place: AppKit finds the dividers from the panes' frames.
            let length = pane.isHidden ? 0 : size
            pane.frame = isVertical ? CGRect(x: offset, y: 0, width: length, height: cross) : CGRect(x: 0, y: offset, width: cross, height: length)
            pane.needsLayout = true
            pane.box.needsLayout = true
            offset += length + dividerThickness
        }
    }

    private func restore() -> [CGFloat]? {
        guard let saveName, let saved = UserDefaults.standard.dictionary(forKey: Self.defaultsKey(saveName)),
              let sizes = saved["sizes"] as? [Double], let collapsed = saved["collapsed"] as? [Bool],
              sizes.count == panes.count, collapsed.count == panes.count else { return nil }
        for (index, pane) in panes.enumerated() where rules[index].collapsible || !collapsed[index] {
            pane.isHidden = collapsed[index]
            reportedCollapse[boxes[index].id] = collapsed[index]
            if let expandedSize = saved["expanded"] as? [Double], expandedSize.count == panes.count, expandedSize[index] > 0 { expanded[boxes[index].id] = CGFloat(expandedSize[index]) }
        }
        return sizes.map { CGFloat($0) }
    }
    static func defaultsKey(_ name: String) -> String { "Craft SplitView \(name)" }
    private func save() {
        guard let saveName, placed else { return }
        UserDefaults.standard.set([
            "sizes": currentSizes().map(Double.init),
            "collapsed": panes.map(\.isHidden),
            "expanded": boxes.map { Double(expanded[$0.id] ?? 0) },
        ], forKey: Self.defaultsKey(saveName))
    }

    /// The first placement, once the split has a size: saved sizes if there are any, else the initial ones.
    private func placeFirst() {
        guard !placed, available > 0, !panes.isEmpty else { return }
        rules = boxes.map(rule(for:))
        let restored = restore()
        if restored == nil {
            for (index, pane) in panes.enumerated() {
                let collapsed = rules[index].collapsed == true && rules[index].collapsible
                pane.isHidden = collapsed
                reportedCollapse[boxes[index].id] = collapsed
            }
        }
        for (index, box) in boxes.enumerated() {
            if let wanted = rules[index].collapsed { appliedCollapse[box.id] = wanted }
            appliedRuleKeys[box.id] = ruleKey(for: rules[index])
        }
        let initial = initialSizes()
        for (index, box) in boxes.enumerated() where expanded[box.id] == nil { expanded[box.id] = initial[index] }
        placed = true
        place(fit(restored ?? initial, keeping: nil))
        reportedSizes = currentSizes()
        // A restored sidebar can differ from the initial value in the screen.
        // Report that state so the first click on its toggle expands it.
        if restored != nil {
            for (index, rule) in rules.enumerated() {
                if let initial = rule.collapsed, initial != panes[index].isHidden {
                    reportedCollapse[boxes[index].id] = initial
                }
            }
            settled()
        }
    }

    /// Collapses or expands pane `index` and reports it; the other panes take up or give the space.
    func setCollapsed(_ index: Int, _ collapsed: Bool) {
        if let controller = splitController, controller.splitViewItems.indices.contains(index) {
            let item = controller.splitViewItems[index]
            guard item.isCollapsed != collapsed else { return }
            let shouldAnimate = animateCollapse && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            if shouldAnimate {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.allowsImplicitAnimation = true
                    item.animator().isCollapsed = collapsed
                }
            } else {
                item.isCollapsed = collapsed
            }
            if panes.indices.contains(index) { panes[index].isHidden = collapsed }
            settled()
            return
        }
        guard panes.indices.contains(index), panes[index].isHidden != collapsed else { return }
        var sizes = currentSizes()
        if collapsed {
            if sizes[index] > 0 { expanded[boxes[index].id] = sizes[index] }
            panes[index].isHidden = true
            sizes = fit(sizes, keeping: nil)
        } else {
            panes[index].isHidden = false
            sizes[index] = min(rules[index].max, max(rules[index].min, expanded[boxes[index].id] ?? initialSizes()[index]))
            sizes = fit(sizes, keeping: index)
        }
        place(sizes)
        settled()
    }

    /// The pane the View menu's sidebar item collapses: a `Sidebar` pane, else the first, when it may collapse.
    var sidebarIndex: Int? {
        let index = boxes.firstIndex { $0.kind == "Sidebar" || $0.componentRoot?.kind == "Sidebar" } ?? 0
        return rules.indices.contains(index) && (rules[index].collapsible || (fullHeightSidebar && index == 0)) ? index : nil
    }
    /// Optional trailing inspector pane (`role="inspector"` / `inspector=true` on child, or trailing pane when `SplitView` has `inspector=true`).
    var inspectorIndex: Int? {
        if let explicit = boxes.firstIndex(where: { $0.props["role"] as? String == "inspector" || Self.flag($0.props["inspector"]) == true }) {
            return explicit
        }
        if hasInspectorProp, boxes.count >= 3 { return boxes.count - 1 }
        return nil
    }
    @objc func toggleSidebar(_ sender: Any?) {
        guard let index = sidebarIndex else { return }
        let collapsed = splitController?.splitViewItems.indices.contains(index) == true
            ? splitController!.splitViewItems[index].isCollapsed
            : panes[index].isHidden
        setCollapsed(index, !collapsed)
    }
    @objc func toggleInspector(_ sender: Any?) {
        guard let index = inspectorIndex else { return }
        let collapsed = splitController?.splitViewItems.indices.contains(index) == true
            ? splitController!.splitViewItems[index].isCollapsed
            : panes[index].isHidden
        setCollapsed(index, !collapsed)
    }
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleInspector(_:)) {
            guard let index = inspectorIndex else { return false }
            let collapsed = splitController?.splitViewItems.indices.contains(index) == true
                ? splitController!.splitViewItems[index].isCollapsed
                : panes[index].isHidden
            item.title = collapsed ? "Show Inspector" : "Hide Inspector"
            return true
        }
        guard item.action == #selector(toggleSidebar(_:)) else { return true }
        guard let index = sidebarIndex else { return false }
        let collapsed = splitController?.splitViewItems.indices.contains(index) == true
            ? splitController!.splitViewItems[index].isCollapsed
            : panes[index].isHidden
        item.title = collapsed ? "Show Sidebar" : "Hide Sidebar"
        return true
    }

    // MARK: Pulling a collapsed pane back out

    /// Where divider `index` starts along the split, from the panes' sizes.
    private func dividerStart(_ index: Int) -> CGFloat {
        let sizes = currentSizes()
        return sizes[0...index].reduce(0, +) + dividerThickness * CGFloat(index)
    }
    /// The collapsed pane beside the divider under `point`, if any. AppKit gives such a divider at the
    /// split's edge no place to press: a collapsed sidebar could not be dragged back out.
    private func collapsedPane(at point: CGPoint) -> (pane: Int, divider: Int)? {
        let along = isVertical ? point.x : point.y
        for divider in 0..<max(0, panes.count - 1) where panes[divider].isHidden || panes[divider + 1].isHidden {
            let start = dividerStart(divider)
            if along >= start - 3, along <= start + dividerThickness + 3 { return (panes[divider].isHidden ? divider : divider + 1, divider) }
        }
        return nil
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        for divider in 0..<max(0, panes.count - 1) where panes[divider].isHidden || panes[divider + 1].isHidden {
            let start = dividerStart(divider) - 3, length = dividerThickness + 6
            let rect = isVertical ? CGRect(x: start, y: 0, width: length, height: bounds.height) : CGRect(x: 0, y: start, width: bounds.width, height: length)
            addCursorRect(rect, cursor: isVertical ? .resizeLeftRight : .resizeUpDown)
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard let (index, divider) = collapsedPane(at: convert(event.locationInWindow, from: nil)) else { return super.mouseDown(with: event) }
        // A double click expands it, as a double click on an open pane's divider collapses it.
        if event.clickCount == 2 { setCollapsed(index, false); return }
        // The pane's far edge, which stays put while the divider is dragged away from it.
        let before = index == divider
        let anchor = before ? (index == 0 ? 0 : dividerStart(index - 1) + dividerThickness) : (index == panes.count - 1 ? mainLength : dividerStart(index))
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = convert(next.locationInWindow, from: nil)
            let along = isVertical ? point.x : point.y
            let length = max(0, before ? along - anchor : anchor - along - dividerThickness)
            // Past half the pane's minimum it opens, as AppKit's own collapse closes it under that.
            let open = length >= max(1, rules[index].min / 2)
            if open, panes[index].isHidden { panes[index].isHidden = false }
            else if !open, !panes[index].isHidden { panes[index].isHidden = true }
            var sizes = currentSizes()
            if open { sizes[index] = min(rules[index].max, max(rules[index].min, length)) }
            place(fit(sizes, keeping: open ? index : nil))
            if next.type == .leftMouseUp { break }
        }
        settled()
        window?.invalidateCursorRects(for: self)
    }

    // MARK: NSSplitViewDelegate

    func splitView(_ splitView: NSSplitView, resizeSubviewsWithOldSize oldSize: NSSize) {
        // A split may be measured at zero while its parent is joining the window.
        // Wait for a usable size before applying pane minimums.
        guard available > 0 else {
            for pane in panes { pane.frame = .zero }
            placed = false
            return
        }
        if !placed { placeFirst(); return }
        place(fit(currentSizes(), keeping: nil))
    }
    func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
        guard let index = panes.firstIndex(where: { $0 === subview }) else { return false }
        return rules[index].collapsible
    }
    func splitView(_ splitView: NSSplitView, shouldCollapseSubview subview: NSView, forDoubleClickOnDividerAt dividerIndex: Int) -> Bool {
        guard let index = panes.firstIndex(where: { $0 === subview }), rules[index].collapsible else { return false }
        // Of the two panes beside the divider, the one before it collapses when both may.
        let other = index == dividerIndex ? dividerIndex + 1 : dividerIndex
        return index == dividerIndex || !(rules.indices.contains(other) && rules[other].collapsible)
    }
    private func edges(_ index: Int) -> (start: CGFloat, end: CGFloat) {
        let frame = panes[index].frame
        return isVertical ? (frame.minX, frame.maxX) : (frame.minY, frame.maxY)
    }
    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        guard panes.indices.contains(dividerIndex + 1) else { return proposedMinimumPosition }
        var low = proposedMinimumPosition
        if !panes[dividerIndex].isHidden { low = max(low, edges(dividerIndex).start + rules[dividerIndex].min) }
        if !panes[dividerIndex + 1].isHidden, rules[dividerIndex + 1].max.isFinite { low = max(low, edges(dividerIndex + 1).end - rules[dividerIndex + 1].max - dividerThickness) }
        return low
    }
    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        guard panes.indices.contains(dividerIndex + 1) else { return proposedMaximumPosition }
        var high = proposedMaximumPosition
        if !panes[dividerIndex + 1].isHidden { high = min(high, edges(dividerIndex + 1).end - rules[dividerIndex + 1].min - dividerThickness) }
        if !panes[dividerIndex].isHidden, rules[dividerIndex].max.isFinite { high = min(high, edges(dividerIndex).start + rules[dividerIndex].max) }
        return high
    }
    func splitView(_ splitView: NSSplitView, effectiveRect proposedEffectiveRect: NSRect, forDrawnRect drawnRect: NSRect, ofDividerAt dividerIndex: Int) -> NSRect {
        return isVertical
            ? proposedEffectiveRect.insetBy(dx: -4, dy: 0)
            : proposedEffectiveRect.insetBy(dx: 0, dy: -4)
    }
    func splitViewDidResizeSubviews(_ notification: Notification) {
        for pane in panes where !pane.isHidden { pane.needsLayout = true }
        if placed { settled() }
    }

    /// Save and report collapse changes before the screen can close. Coalesce geometry-only updates.
    private func settled() {
        var collapseChanges: [(index: Int, collapsed: Bool)] = []
        for (index, box) in boxes.enumerated() {
            let collapsed = panes[index].isHidden
            if !collapsed, size(of: panes[index]) > 0 { expanded[box.id] = size(of: panes[index]) }
            guard reportedCollapse[box.id] != collapsed else { continue }
            reportedCollapse[box.id] = collapsed
            collapseChanges.append((index, collapsed))
        }
        if !collapseChanges.isEmpty {
            save()
            box?.renderer?.rebuildKeyViewLoop()
        }
        for (index, collapsed) in collapseChanges {
            self.box?.fire("onCollapseChange", ["index": index, "collapsed": collapsed, "nativeEvent": ["index": index, "collapsed": collapsed]])
        }
        guard !reportPending else { return }
        reportPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.reportDelay) { [weak self] in
            guard let self else { return }
            self.reportPending = false
            if self.window != nil { self.save() }
            let sizes = self.currentSizes().map { ($0 * 2).rounded() / 2 }
            guard sizes != self.reportedSizes else { return }
            self.reportedSizes = sizes
            self.box?.fire("onResize", ["sizes": sizes, "nativeEvent": ["sizes": sizes]])
        }
    }

    /// The split's natural height at `width`: its tallest pane side by side, every pane stacked.
    func fitting(width: CGFloat) -> CGSize {
        let shown = boxes.filter { !$0.isHidden }
        guard !shown.isEmpty else { return CGSize(width: width, height: 0) }
        let dividers = dividerThickness * CGFloat(max(0, shown.count - 1))
        if isVertical {
            let share = max(0, width - dividers) / CGFloat(shown.count)
            return CGSize(width: width, height: shown.map { $0.measure(width: share).height }.max() ?? 0)
        }
        return CGSize(width: width, height: shown.map { $0.measure(width: width).height }.reduce(0, +) + dividers)
    }
}

/// The table under a list: Return and Enter activate the selected row, and a right click asks the screen
/// for the row's menu, through the existing context-menu flow (`onRowContextMenu`).
final class CraftMacTableView: NSTableView {
    weak var table: CraftMacTable?
    override func keyDown(with event: NSEvent) {
        if [36, 76].contains(event.keyCode), selectedRow >= 0 { table?.activate(row: selectedRow); return }
        super.keyDown(with: event)
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        if row >= 0, let table { table.contextMenu(row: row, at: event.locationInWindow) }
        return nil
    }
}

/// `FlatList` and `SectionList` on a table (#624), when the list asks for a desktop table: `selectionMode`,
/// `columns`, `onRowActivate` or `table`. Rows are the list's child nodes, keyed by their authored key (the
/// compiler's `keyExtractor` result) or their id. Only rows on screen have boxes: a row's box is made when the
/// table shows it and released when the table drops it, so ten thousand rows cost the dozen on screen.
/// Every row is `rowHeight` tall (default: the first row's measured height); `rowHeight: "auto"` sizes each row
/// to its content, measured when the row is first shown (until then it is estimated at the first row's height).
/// With `columns`
/// (`{ key, title, width, minWidth, sortable }`) a row's children are its cells, matched by a `column` prop or
/// by position. A row with `sectionHeader` is a group row (a SectionList's header) and is not selectable.
final class CraftMacTable: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    weak var box: CraftMacBox?
    let table = CraftMacTableView()
    private(set) var rows: [[String: Any]] = []
    private(set) var keys: [String] = []
    private var columnKeys: [String] = []
    private var columnsFingerprint = ""
    private var uniformHeight: CGFloat = 28
    /// `rowHeight: "auto"`: each row's measured height, by key, at `measuredWidth`.
    private var autoHeights = false
    private var heights: [String: CGFloat] = [:]
    private var measuredWidth: CGFloat = 0
    private var pendingHeights = IndexSet()
    /// The boxes on screen, by the node id of the row (or cell) they draw.
    private(set) var live: [String: CraftMacBox] = [:]
    /// Applying the screen's selection must not report it back as the person's.
    private var applyingSelection = false
    private var reportedSelection: [String] = []

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        hasVerticalScroller = true; drawsBackground = false; borderType = .noBorder
        table.table = self
        table.dataSource = self; table.delegate = self
        table.style = .inset; table.backgroundColor = .clear
        table.usesAlternatingRowBackgroundColors = false
        table.target = self; table.doubleAction = #selector(doubleClicked)
        table.allowsTypeSelect = true
        documentView = table
    }
    required init?(coder: NSCoder) { fatalError("Native tables are created from STX") }

    static func key(_ node: [String: Any]) -> String {
        let props = node["props"] as? [String: Any] ?? [:]
        for candidate in [node["key"], props["key"]] { if let key = candidate as? String, !key.isEmpty { return key } }
        if let children = node["children"] as? [Any], children.count == 1, let only = children.first as? [String: Any], (only["props"] as? [String: Any])?["key"] is String { return key(only) }
        return node["id"] as? String ?? ""
    }
    static func isHeader(_ node: [String: Any]) -> Bool { (node["props"] as? [String: Any])?["sectionHeader"] as? Bool == true }

    /// The list's props and rows, from a render or an update. Rows on screen are reconciled again (into
    /// `retained`, so the renderer keeps their boxes); rows that went away release theirs.
    func configure(props: [String: Any], rows nodes: [[String: Any]], renderer: CraftMacRenderer, retained: inout Set<String>) {
        configureColumns(props)
        switch props["selectionMode"] as? String {
        case "multiple": table.allowsMultipleSelection = true; table.allowsEmptySelection = true
        case "none": table.allowsMultipleSelection = false; table.allowsEmptySelection = true
        default: table.allowsMultipleSelection = false; table.allowsEmptySelection = true
        }
        let selectable = props["selectionMode"] as? String != "none"
        table.selectionHighlightStyle = selectable ? .regular : .none
        let previousKeys = keys
        let selectedBefore = selectedKeys()
        rows = nodes; keys = nodes.map(Self.key)
        // Boxes on screen are drawn again from their new nodes; boxes whose rows went are released.
        var wanted: [String: [String: Any]] = [:]
        for row in nodes { for cell in cells(of: row) { if let id = cell["id"] as? String { wanted[id] = cell } } }
        for (id, cell) in live {
            if let node = wanted[id] { _ = renderer.reconcile(node, retained: &retained) } else { renderer.release(cell); live.removeValue(forKey: id) }
        }
        autoHeights = props["rowHeight"] as? String == "auto"
        uniformHeight = number(props["rowHeight"]) ?? (props["rowHeight"] as? String).flatMap(Double.init).map { CGFloat($0) } ?? measuredHeight(renderer)
        table.rowHeight = max(8, uniformHeight)
        if autoHeights { let current = Set(keys); heights = heights.filter { current.contains($0.key) } } else { heights.removeAll() }
        // Rows keep their place: the same keys in the same order insert and remove in place, which keeps the
        // scroll position; anything else reloads. Either way the selection follows its keys.
        // Changing the rows moves AppKit's selection; that is not the person's choice and is not reported.
        applyingSelection = true
        if previousKeys != keys {
            let common = previousKeys.filter { keys.contains($0) }
            if common == keys.filter({ previousKeys.contains($0) }), !previousKeys.isEmpty {
                let removed = IndexSet(previousKeys.indices.filter { !keys.contains(previousKeys[$0]) })
                let inserted = IndexSet(keys.indices.filter { !previousKeys.contains(keys[$0]) })
                table.beginUpdates()
                table.removeRows(at: removed, withAnimation: [])
                table.insertRows(at: inserted, withAnimation: [])
                table.endUpdates()
            } else { table.reloadData() }
        }
        applyingSelection = false
        let controlled = (props["selectedKeys"] as? [Any])?.compactMap { $0 as? String ?? ($0 as? NSNumber)?.stringValue }
        let expected = controlled ?? selectedBefore
        applySelection(expected)
        // Rows that went took their selection with them. The screen is told, so what it holds matches what is
        // shown (a controlled screen can drop the keys; an uncontrolled one learns the selection shrank).
        let dropped = expected.filter { !keys.contains($0) }
        if !dropped.isEmpty {
            let selected = selectedKeys()
            reportedSelection = selected
            box?.fire("onSelectionChange", ["selectedKeys": selected, "removedKeys": dropped, "reason": "rowsRemoved", "nativeEvent": ["selectedKeys": selected, "removedKeys": dropped, "reason": "rowsRemoved"]])
        }
        // Rows on screen may have changed size with their content.
        if autoHeights { for row in visibleRowIndexes() { measure(row: row) } }
    }

    private func visibleRowIndexes() -> [Int] {
        let range = table.rows(in: table.visibleRect)
        return range.length > 0 ? Array(range.location..<(range.location + range.length)) : []
    }

    /// `rowHeight: "auto"`: measure a shown row and, when its height changed, have the table lay it out again on
    /// the next turn (never from inside the table's own row callbacks).
    private func measure(row: Int) {
        guard autoHeights, rows.indices.contains(row) else { return }
        let width = max(100, table.tableColumns.isEmpty ? contentSize.width : table.tableColumns.reduce(0) { $0 + $1.width })
        var height: CGFloat = 0
        for cell in cells(of: rows[row]) {
            // A view the table has hidden while it re-tiles measures as nothing; its row keeps what it had.
            guard let id = cell["id"] as? String, let shown = live[id], !shown.isHidden else { continue }
            let columnWidth = columnKeys == ["row"] ? width : (table.tableColumns.first { $0.identifier.rawValue == ((cell["props"] as? [String: Any])?["column"] as? String ?? "") }?.width ?? width)
            height = max(height, shown.measure(width: columnWidth).height)
        }
        guard height > 0 else { return }
        let key = keys[row]
        if let known = heights[key], abs(known - height) < 0.5 { return }
        heights[key] = max(8, height)
        let first = pendingHeights.isEmpty
        pendingHeights.insert(row)
        if first {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.pendingHeights.isEmpty else { return }
                let changed = self.pendingHeights.filteredIndexSet { $0 < self.rows.count }
                self.pendingHeights.removeAll()
                self.table.noteHeightOfRows(withIndexesChanged: changed)
            }
        }
    }

    private func configureColumns(_ props: [String: Any]) {
        let raw = props["columns"] as? [[String: Any]] ?? []
        let fingerprint = (try? JSONSerialization.data(withJSONObject: raw, options: .sortedKeys)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        guard fingerprint != columnsFingerprint || table.tableColumns.isEmpty else { return }
        columnsFingerprint = fingerprint
        table.tableColumns.forEach(table.removeTableColumn)
        columnKeys = raw.isEmpty ? ["row"] : raw.map { $0["key"] as? String ?? "" }
        for (index, key) in columnKeys.enumerated() {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            let spec = raw.isEmpty ? [:] : raw[index]
            column.title = spec["title"] as? String ?? ""
            if let width = number(spec["width"]) { column.width = width }
            if let minimum = number(spec["minWidth"]) { column.minWidth = minimum }
            column.resizingMask = raw.isEmpty ? .autoresizingMask : .userResizingMask
            if spec["sortable"] as? Bool == true { column.sortDescriptorPrototype = NSSortDescriptor(key: key, ascending: true) }
            table.addTableColumn(column)
        }
        table.headerView = raw.isEmpty ? nil : NSTableHeaderView()
        table.columnAutoresizingStyle = raw.isEmpty ? .uniformColumnAutoresizingStyle : .lastColumnOnlyAutoresizingStyle
        table.reloadData()
    }

    /// A row's cells: the row itself without columns, else its children by `column` prop or position.
    func cells(of row: [String: Any]) -> [[String: Any]] {
        guard columnKeys != ["row"], !Self.isHeader(row) else { return [row] }
        return (row["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
    }
    private func cell(of row: [String: Any], column: String) -> [String: Any]? {
        guard columnKeys != ["row"], !Self.isHeader(row) else { return column == columnKeys.first ? row : nil }
        let children = cells(of: row)
        if let named = children.first(where: { ($0["props"] as? [String: Any])?["column"] as? String == column }) { return named }
        guard let index = columnKeys.firstIndex(of: column), children.indices.contains(index) else { return nil }
        return children[index]
    }

    private func measuredHeight(_ renderer: CraftMacRenderer) -> CGFloat {
        guard let first = rows.first(where: { !Self.isHeader($0) }), let cell = cells(of: first).first else { return 28 }
        let width = max(100, contentSize.width)
        if let id = cell["id"] as? String, let shown = live[id] { return max(18, shown.measure(width: width).height) }
        // Measured from a box made for it and released at once: the first row's own layout, not a guess.
        var ignored = Set<String>()
        let probe = renderer.reconcile(cell, retained: &ignored)
        let height = probe.measure(width: width).height
        renderer.release(probe)
        return max(18, height)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard autoHeights, keys.indices.contains(row) else { return tableView.rowHeight }
        return heights[keys[row]] ?? tableView.rowHeight
    }
    func tableView(_ tableView: NSTableView, didAdd rowView: NSTableRowView, forRow row: Int) {
        if autoHeights { measure(row: row) }
        box?.renderer?.scheduleKeyViewLoopRebuild()
    }
    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { Self.isHeader(rows[row]) }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { !Self.isHeader(rows[row]) && box?.props["selectionMode"] as? String != "none" }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let renderer = box?.renderer else { return nil }
        let column = tableColumn?.identifier.rawValue ?? columnKeys.first ?? "row"
        guard let node = cell(of: rows[row], column: column), let id = node["id"] as? String else { return nil }
        if let shown = live[id] { return shown }
        var retained = Set<String>()
        let made = renderer.reconcile(node, retained: &retained)
        made.removeFromSuperview()
        live[id] = made
        if autoHeights { measure(row: row) }
        return made
    }
    func tableView(_ tableView: NSTableView, didRemove rowView: NSTableRowView, forRow row: Int) {
        // A row the table dropped (scrolled away or removed) gives up its boxes.
        for index in 0..<rowView.numberOfColumns {
            guard let shown = rowView.view(atColumn: index) as? CraftMacBox, live[shown.id] === shown else { continue }
            live.removeValue(forKey: shown.id); box?.renderer?.release(shown)
        }
        box?.renderer?.scheduleKeyViewLoopRebuild()
    }
    func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
        let props = rows[row]["props"] as? [String: Any] ?? [:]
        return props["typeSelectText"] as? String ?? props["title"] as? String ?? nativeText(rows[row])
    }
    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let sort = tableView.sortDescriptors.first, let key = sort.key else { return }
        box?.fire("onSortChange", ["key": key, "ascending": sort.ascending, "direction": sort.ascending ? "ascending" : "descending", "nativeEvent": ["key": key, "ascending": sort.ascending]])
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !applyingSelection else { return }
        let selected = selectedKeys()
        guard selected != reportedSelection else { return }
        reportedSelection = selected
        box?.fire("onSelectionChange", ["selectedKeys": selected, "nativeEvent": ["selectedKeys": selected]])
    }

    func selectedKeys() -> [String] { table.selectedRowIndexes.compactMap { keys.indices.contains($0) ? keys[$0] : nil } }
    func applySelection(_ wanted: [String]) {
        let indexes = IndexSet(wanted.compactMap { keys.firstIndex(of: $0) })
        guard indexes != table.selectedRowIndexes else { reportedSelection = selectedKeys(); return }
        applyingSelection = true
        table.selectRowIndexes(indexes, byExtendingSelection: false)
        applyingSelection = false
        reportedSelection = selectedKeys()
    }
    func activate(row: Int) {
        guard keys.indices.contains(row) else { return }
        box?.fire("onRowActivate", ["key": keys[row], "index": row, "nativeEvent": ["key": keys[row], "index": row]])
    }
    @objc private func doubleClicked() { if table.clickedRow >= 0 { activate(row: table.clickedRow) } }
    func contextMenu(row: Int, at point: NSPoint) {
        guard keys.indices.contains(row) else { return }
        box?.fire("onRowContextMenu", ["key": keys[row], "index": row, "x": point.x, "y": point.y, "nativeEvent": ["key": keys[row], "index": row]])
    }
    override func layout() {
        super.layout()
        if columnKeys == ["row"] { table.tableColumns.first?.width = contentSize.width }
        // Text wraps differently at another width. Heights measured at the old one stay as estimates; rows on
        // screen measure again once the table has laid out at the new width, and others when they are shown.
        if autoHeights, abs(contentSize.width - measuredWidth) >= 0.5 {
            measuredWidth = contentSize.width
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for row in self.visibleRowIndexes() { self.measure(row: row) }
            }
        }
    }
}

/// An `Svg` node and the shapes under it (stx svg.ts), drawn as the iOS host's CraftNativeSvgView draws
/// them. The compiler reduces every shape (path data, line, rect, circle, ellipse, polyline, polygon) to one
/// flat list of absolute commands in viewBox units, its `geometry`: 0 move, 1 line, 2 cubic, 3 quadratic, 4 close.
/// The clock of a `strokeDashoffset` transition (#664): `craft.animation.next()` animates its progress, and each frame of that
/// redraws the drawing. It paints nothing and never backs the view: AppKit keeps only the layers it makes itself at the
/// screen's scale and on its pixels, and a drawing in any other is stretched and soft.
final class CraftMacSvgLayer: CALayer {
    @NSManaged var craftStrokeProgress: CGFloat
    weak var view: CraftMacSvgView?

    override func display() { view?.needsDisplay = true }

    override init() {
        super.init()
        craftStrokeProgress = 1
    }

    override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? CraftMacSvgLayer {
            craftStrokeProgress = other.craftStrokeProgress
        } else {
            craftStrokeProgress = 1
        }
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        craftStrokeProgress = 1
    }

    override class func needsDisplay(forKey key: String) -> Bool {
        if key == "craftStrokeProgress" { return true }
        return super.needsDisplay(forKey: key)
    }
}

/// The shapes are not boxes of their own: a change to one redraws its drawing, which keeps its view.
final class CraftMacSvgView: NSView {
    override var isFlipped: Bool { true }
    var drawing: [String: Any] = [:] { didSet { cachedHitShapes = nil; needsDisplay = true } }
    private var cachedHitShapes: [(id: String, path: CGPath, evenOdd: Bool)]?
    /// Active `craft.animation.next()` starting `strokeDashoffset` per shape key (#664).
    var transitionFromDashoffsets: [String: CGFloat]?
    /// Active multi-stage keyframe `strokeDashoffset` sequence and normalized times (#664).
    var transitionKeyframeDashoffsets: [CGFloat]?
    var transitionKeyframeTimes: [CGFloat]?
    /// Deterministic progress override for unit-testing mid-flight rendering.
    var transitionProgressOverride: CGFloat?

    /// Present while a stroke transition runs.
    private(set) var strokeClock: CraftMacSvgLayer?
    func startStrokeClock() -> CraftMacSvgLayer {
        if let strokeClock { return strokeClock }
        let clock = CraftMacSvgLayer()
        clock.view = self
        clock.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        layer?.addSublayer(clock)
        strokeClock = clock
        return clock
    }

    private func hitShapes() -> [(id: String, path: CGPath, evenOdd: Bool)] {
        if let cached = cachedHitShapes { return cached }
        var out: [(id: String, path: CGPath, evenOdd: Bool)] = []
        func walk(_ children: [Any], fillRule: String) {
            for case let shape as [String: Any] in children {
                let style = shape["style"] as? [String: Any] ?? [:]
                if style["display"] as? String == "none" { continue }
                let props = shape["props"] as? [String: Any] ?? [:]
                let rule = (style["fillRule"] as? String) ?? (props["fillRule"] as? String) ?? fillRule
                if shape["type"] as? String == "G" {
                    walk(shape["children"] as? [Any] ?? [], fillRule: rule)
                    continue
                }
                let shapeId = (props["id"] as? String) ?? (props["data-id"] as? String) ?? (props["name"] as? String) ?? (props["testID"] as? String)
                guard let shapeId, !shapeId.isEmpty, let cgPath = Self.path(props["geometry"]) else { continue }
                out.append((id: shapeId, path: cgPath, evenOdd: rule == "evenodd"))
            }
        }
        walk(drawing["children"] as? [Any] ?? [], fillRule: "nonzero")
        cachedHitShapes = out
        return out
    }

    func hitTest(at localPoint: CGPoint) -> (viewBoxPoint: CGPoint, shapeId: String?)? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        var viewTransform = CGAffineTransform.identity
        if let box = viewBox {
            let props = drawing["props"] as? [String: Any] ?? [:]
            guard let transform = Self.transform(box: box, bounds: bounds.size, preserveAspectRatio: props["preserveAspectRatio"] as? String) else { return nil }
            viewTransform = transform
        }
        let vbPoint = localPoint.applying(viewTransform.inverted())
        for item in hitShapes().reversed() {
            let bbox = item.path.boundingBoxOfPath
            let small = bbox.width <= 14 && bbox.height <= 14
            if !bbox.insetBy(dx: small ? -4 : -1, dy: small ? -4 : -1).contains(vbPoint) { continue }
            if small || item.path.contains(vbPoint, using: item.evenOdd ? .evenOdd : .winding) {
                return (vbPoint, item.id)
            }
        }
        return (vbPoint, nil)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("Native drawings are created from STX") }

    func clearStrokeTransition() {
        guard transitionFromDashoffsets != nil || transitionKeyframeDashoffsets != nil else { return }
        transitionFromDashoffsets = nil
        transitionKeyframeDashoffsets = nil
        transitionKeyframeTimes = nil
        strokeClock?.removeFromSuperlayer(); strokeClock = nil
        needsDisplay = true
    }

    static func normalizeAnimateAttribute(_ raw: String?) -> String? {
        switch raw {
        case "d": return "d"
        case "strokeDashoffset", "stroke-dashoffset": return "strokeDashoffset"
        case "strokeWidth", "stroke-width": return "strokeWidth"
        case "opacity": return "opacity"
        case "strokeOpacity", "stroke-opacity": return "strokeOpacity"
        case "fillOpacity", "fill-opacity": return "fillOpacity"
        default: return nil
        }
    }

    private static func finiteNumber(_ raw: Any?) -> CGFloat? {
        guard let n = craftNativeNumber(raw) else { return nil }
        let value = CGFloat(truncating: n)
        return value.isFinite ? value : nil
    }

    static func parseDashArray(_ raw: Any?) -> [CGFloat]? {
        if let dashes = raw as? [Any] {
            return dashes.compactMap(finiteNumber).filter { $0 >= 0 }
        }
        guard let text = raw as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased() == "none" { return [] }
        let parsed = trimmed
            .split(whereSeparator: { $0 == " " || $0 == "," || $0 == "\t" || $0 == "\n" })
            .compactMap { part -> CGFloat? in
                guard let value = Double(part), value.isFinite, value >= 0 else { return nil }
                return CGFloat(value)
            }
        return parsed.isEmpty ? nil : parsed
    }

    /// Scalar SMIL `<Animate>` interpolation for numeric SVG stroke/paint
    /// attributes (`strokeDashoffset`, `strokeWidth`, `opacity`, `strokeOpacity`,
    /// `fillOpacity`) via `frames` or `from`/`to` (#664).
    static func scalarKeyframe(_ props: [String: Any], attribute: String, at elapsed: CFTimeInterval) -> CGFloat? {
        guard let normalized = normalizeAnimateAttribute(props["attributeName"] as? String),
              normalized == normalizeAnimateAttribute(attribute),
              normalized != "d",
              let duration = finiteNumber(props["duration"]), duration > 0,
              elapsed >= 0 else { return nil }
        let frames: [CGFloat]
        if let rawFrames = props["frames"] as? [Any] {
            let parsed = rawFrames.compactMap(finiteNumber)
            guard parsed.count >= 2 else { return nil }
            frames = parsed
        } else if let from = finiteNumber(props["from"]), let to = finiteNumber(props["to"]) {
            frames = [from, to]
        } else {
            return nil
        }
        if let count = finiteNumber(props["repeatCount"]) {
            guard count > 0 else { return nil }
            if elapsed >= Double(count * duration) {
                return (props["fill"] as? String)?.lowercased() == "freeze" ? frames.last : nil
            }
        }
        let given = (props["frameTimes"] as? [Any])?.compactMap(finiteNumber) ?? []
        let times: [CGFloat]
        if given.count == frames.count {
            var monotonic: [CGFloat] = []
            var floor: CGFloat = 0
            for raw in given {
                let clamped = min(1, max(floor, raw))
                monotonic.append(clamped)
                floor = clamped
            }
            times = monotonic
        } else {
            times = frames.indices.map { CGFloat($0) / CGFloat(frames.count - 1) }
        }
        let phase = min(1, max(0, CGFloat(elapsed.truncatingRemainder(dividingBy: Double(duration))) / duration))
        var index = 0
        while index < frames.count - 2, times[index + 1] <= phase { index += 1 }
        let span = times[index + 1] - times[index]
        let rawShare = span > 0 ? min(1, max(0, (phase - times[index]) / span)) : 0
        let share: CGFloat
        switch (props["easing"] as? String)?.lowercased() {
        case "easein":
            share = rawShare * rawShare
        case "easeout":
            share = 1 - (1 - rawShare) * (1 - rawShare)
        case "easeinout":
            share = rawShare < 0.5 ? 2 * rawShare * rawShare : 1 - pow(-2 * rawShare + 2, 2) / 2
        default:
            share = rawShare
        }
        return frames[index] + (frames[index + 1] - frames[index]) * share
    }

    func currentStrokeDashoffsets() -> [String: CGFloat] {
        var result: [String: CGFloat] = [:]
        collectStrokeDashoffsets(
            children: drawing["children"] as? [Any] ?? [],
            paint: Paint().merged(drawing),
            pathPrefix: "",
            into: &result
        )
        return result
    }

    private func collectStrokeDashoffsets(children: [Any], paint: Paint, pathPrefix: String, into result: inout [String: CGFloat]) {
        for (index, raw) in children.enumerated() {
            guard let shape = raw as? [String: Any] else { continue }
            if (shape["style"] as? [String: Any])?["display"] as? String == "none" { continue }
            let own = paint.merged(shape)
            let nodeId = (shape["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let key = nodeId ?? "\(pathPrefix)/\(index)"
            switch shape["type"] as? String {
            case "G":
                collectStrokeDashoffsets(children: shape["children"] as? [Any] ?? [], paint: own, pathPrefix: key, into: &result)
            case "SvgText", "Animate":
                continue
            default:
                if own.resolve(own.stroke) != nil, own.strokeWidth > 0, let dashes = own.dashes, !dashes.isEmpty {
                    result[key] = effectiveStrokeDashoffset(for: key, target: own.strokeDashoffset)
                }
            }
        }
    }

    func effectiveStrokeDashoffset(for key: String, target: CGFloat) -> CGFloat {
        let progress = transitionProgressOverride ?? strokeClock?.presentation()?.craftStrokeProgress ?? 1
        if let frames = transitionKeyframeDashoffsets, frames.count >= 2 {
            let clamped = min(1, max(0, progress))
            let times = transitionKeyframeTimes ?? frames.indices.map { CGFloat($0) / CGFloat(frames.count - 1) }
            var index = 0
            while index < frames.count - 2, times[index + 1] <= clamped { index += 1 }
            let span = times[index + 1] - times[index]
            let share = span > 0 ? min(1, max(0, (clamped - times[index]) / span)) : 0
            return frames[index] + (frames[index + 1] - frames[index]) * share
        }
        if let from = transitionFromDashoffsets?[key] {
            return from + (target - from) * progress
        }
        return target
    }

    /// Colours resolve when drawn, so a dark-mode switch draws them again in the new appearance.
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }

    /// The drawing's own accessibility: an image with the label the screen gave it, or nothing for decoration.
    func configureAccessibility(label: String?) {
        setAccessibilityElement(label?.isEmpty == false)
        setAccessibilityRole(label?.isEmpty == false ? .image : nil)
        setAccessibilityLabel(label)
    }

    var viewBox: CGRect? { Self.viewBox(drawing["props"]) }
    static func viewBox(_ props: Any?) -> CGRect? {
        let props = props as? [String: Any] ?? [:]
        let raw: [Any]? = props["viewBox"] as? [Any] ?? (props["viewBox"] as? String).map { $0.split(whereSeparator: { $0 == " " || $0 == "," }).map { String($0) as Any } }
        guard let box = raw, box.count == 4 else { return nil }
        let n = box.compactMap { number($0) ?? ($0 as? String).flatMap(Double.init).map { CGFloat($0) } }
        guard n.count == 4, n.allSatisfy(\.isFinite), n[2] > 0, n[3] > 0 else { return nil }
        return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }

    /// viewBox to view: centred at one scale (SVG's default, `xMidYMid meet`), or each axis stretched
    /// to fill (`preserveAspectRatio="none"`), as the iOS host does.
    static func transform(box: CGRect, bounds: CGSize, preserveAspectRatio: String?) -> CGAffineTransform? {
        var sx = bounds.width / box.width, sy = bounds.height / box.height
        var dx: CGFloat = 0, dy: CGFloat = 0
        if preserveAspectRatio?.trimmingCharacters(in: .whitespaces) != "none" {
            let scale = min(sx, sy)
            sx = scale; sy = scale
            dx = (bounds.width - box.width * scale) / 2
            dy = (bounds.height - box.height * scale) / 2
        }
        guard sx.isFinite, sy.isFinite, sx > 0, sy > 0 else { return nil }
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: sx, y: sy).translatedBy(x: -box.minX, y: -box.minY)
    }

    /// The `geometry` commands as a path, nil when they are not a list of finite numbers.
    static func path(_ value: Any?) -> CGPath? {
        guard let list = value as? [Any] else { return nil }
        let n = list.compactMap(number)
        guard !n.isEmpty, n.count == list.count, n.allSatisfy(\.isFinite) else { return nil }
        let path = CGMutablePath()
        var i = 0
        func point(_ at: Int) -> CGPoint { CGPoint(x: n[at], y: n[at + 1]) }
        while i < n.count {
            switch Int(n[i]) {
            case 0 where i + 2 < n.count: path.move(to: point(i + 1)); i += 3
            case 1 where i + 2 < n.count: if path.isEmpty { path.move(to: point(i + 1)) } else { path.addLine(to: point(i + 1)) }; i += 3
            case 2 where i + 6 < n.count: path.addCurve(to: point(i + 5), control1: point(i + 1), control2: point(i + 3)); i += 7
            case 3 where i + 4 < n.count: path.addQuadCurve(to: point(i + 3), control: point(i + 1)); i += 5
            case 4: path.closeSubpath(); i += 1
            default: return path
            }
        }
        return path
    }

    /// What a shape inherits down the tree, as SVG's cascade and the iOS host have it.
    struct Paint {
        var fill: String? = "#000000"
        var stroke: String?
        var strokeWidth: CGFloat = 1
        var color: String? = "#000000"
        var opacity: CGFloat = 1
        var fillOpacity: CGFloat = 1
        var strokeOpacity: CGFloat = 1
        var strokeDashoffset: CGFloat = 0
        var strokeMiterlimit: CGFloat = 4
        var fillRule = "nonzero"
        var linecap: String?
        var linejoin: String?
        var dashes: [CGFloat]?
        var vectorEffect: String?
        var fontWeight: String?
        var dominantBaseline: String?

        func merged(_ node: [String: Any]) -> Paint {
            var next = self
            let props = node["props"] as? [String: Any] ?? [:]
            let style = node["style"] as? [String: Any] ?? [:]
            func value(_ key: String) -> Any? { style[key] ?? props[key] }
            func string(_ raw: Any?) -> String? { raw as? String ?? (raw as? NSNumber)?.stringValue }
            if let color = style["color"] as? String { next.color = color }
            if let fill = value("fill") as? String { next.fill = fill }
            if let stroke = value("stroke") as? String { next.stroke = stroke }
            if let width = number(value("strokeWidth")) { next.strokeWidth = width }
            if let opacity = number(value("opacity")) { next.opacity *= opacity }
            if let opacity = number(value("fillOpacity")) { next.fillOpacity = opacity }
            if let opacity = number(value("strokeOpacity")) { next.strokeOpacity = opacity }
            if let offset = number(value("strokeDashoffset")) { next.strokeDashoffset = offset }
            if let limit = number(value("strokeMiterlimit")), limit > 0 { next.strokeMiterlimit = limit }
            if let rule = value("fillRule") as? String { next.fillRule = rule }
            if let cap = value("strokeLinecap") as? String { next.linecap = cap }
            if let join = value("strokeLinejoin") as? String { next.linejoin = join }
            if let dashes = CraftMacSvgView.parseDashArray(value("strokeDasharray")) { next.dashes = dashes }
            if let effect = value("vectorEffect") as? String { next.vectorEffect = effect }
            if let weight = string(value("fontWeight")) { next.fontWeight = weight }
            if let baseline = value("dominantBaseline") as? String { next.dominantBaseline = baseline }
            return next
        }

        /// `currentColor` is the inherited `color`; tokens and the system's names resolve as for every control.
        func resolve(_ value: String?) -> NSColor? {
            guard let value, value != "none", value != "transparent" else { return nil }
            return CraftMacColor.parse(value == "currentColor" ? (color ?? "#000000") : value, fallback: .clear)
        }
    }

    /// Shapes drawn by the last pass, by kind: what the drawing checks read.
    private(set) var drawnShapes: [String] = []

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        drawnShapes.removeAll(keepingCapacity: true)
        context.saveGState(); defer { context.restoreGState() }
        var viewTransform = CGAffineTransform.identity
        if let box = viewBox {
            let props = drawing["props"] as? [String: Any] ?? [:]
            guard let transform = Self.transform(box: box, bounds: bounds.size, preserveAspectRatio: props["preserveAspectRatio"] as? String) else { return }
            viewTransform = transform
            context.concatenate(transform)
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            draw(children: drawing["children"] as? [Any] ?? [], paint: Paint().merged(drawing), pathPrefix: "", in: context, viewTransform: viewTransform)
        }
    }

    private func draw(children: [Any], paint: Paint, pathPrefix: String, in context: CGContext, viewTransform: CGAffineTransform) {
        for (index, raw) in children.enumerated() {
            guard let shape = raw as? [String: Any] else { continue }
            if (shape["style"] as? [String: Any])?["display"] as? String == "none" { continue }
            var own = paint.merged(shape)
            let nodeId = (shape["id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let key = nodeId ?? "\(pathPrefix)/\(index)"
            switch shape["type"] as? String {
            case "G": draw(children: shape["children"] as? [Any] ?? [], paint: own, pathPrefix: key, in: context, viewTransform: viewTransform)
            case "SvgText": drawText(shape, paint: own); drawnShapes.append("SvgText")
            case "Animate": continue
            default:
                guard let path = Self.path((shape["props"] as? [String: Any])?["geometry"]) else { continue }
                own.strokeDashoffset = effectiveStrokeDashoffset(for: key, target: own.strokeDashoffset)
                drawnShapes.append(shape["type"] as? String ?? "Path")
                if let fill = own.resolve(own.fill) {
                    context.saveGState()
                    context.setAlpha(max(0, min(1, own.opacity * own.fillOpacity)))
                    context.setFillColor(fill.cgColor)
                    context.addPath(path)
                    context.fillPath(using: own.fillRule == "evenodd" ? .evenOdd : .winding)
                    context.restoreGState()
                }
                if let stroke = own.resolve(own.stroke), own.strokeWidth > 0 {
                    context.saveGState()
                    // `vector-effect="non-scaling-stroke"`: the stroke is in the view's points, so a stretched
                    // chart's line keeps its width and a round cap stays a round dot.
                    if own.vectorEffect == "non-scaling-stroke" {
                        var transform = viewTransform
                        context.concatenate(viewTransform.inverted())
                        context.addPath(path.copy(using: &transform) ?? path)
                    } else { context.addPath(path) }
                    context.setAlpha(max(0, min(1, own.opacity * own.strokeOpacity)))
                    context.setStrokeColor(stroke.cgColor)
                    context.setLineWidth(own.strokeWidth)
                    context.setMiterLimit(own.strokeMiterlimit)
                    context.setLineCap(own.linecap == "round" ? .round : own.linecap == "square" ? .square : .butt)
                    context.setLineJoin(own.linejoin == "round" ? .round : own.linejoin == "bevel" ? .bevel : .miter)
                    if let dashes = own.dashes, !dashes.isEmpty { context.setLineDash(phase: own.strokeDashoffset, lengths: dashes) }
                    context.strokePath()
                    context.restoreGState()
                }
            }
        }
    }

    private func drawText(_ node: [String: Any], paint: Paint) {
        let text = (node["children"] as? [Any] ?? []).compactMap { $0 as? String }.joined()
        guard !text.isEmpty else { return }
        let props = node["props"] as? [String: Any] ?? [:]
        let style = node["style"] as? [String: Any] ?? [:]
        let size = number(props["fontSize"]) ?? number(style["fontSize"]) ?? 12
        let weight: NSFont.Weight = {
            switch paint.fontWeight?.lowercased() {
            case "500": return .medium
            case "600": return .semibold
            case "bold", "700", "800", "900": return .bold
            default: return .regular
            }
        }()
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let color = paint.resolve(paint.fill) ?? .labelColor
        let alpha = max(0, min(1, paint.opacity * paint.fillOpacity))
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color.withAlphaComponent((color.usingColorSpace(.sRGB)?.alphaComponent ?? 1) * alpha)])
        var x = number(props["x"]) ?? 0
        let y = number(props["y"]) ?? 0
        switch props["textAnchor"] as? String {
        case "middle": x -= string.size().width / 2
        case "end": x -= string.size().width
        default: break
        }
        let baseline: CGFloat
        switch paint.dominantBaseline {
        case "middle", "central", "mathematical": baseline = y - (font.ascender + font.descender) / 2
        case "hanging", "text-before-edge", "before-edge": baseline = y + font.ascender
        case "text-after-edge", "after-edge": baseline = y + font.descender
        default: baseline = y
        }
        // The view is flipped, as UIKit is, so the point is the text's top-left corner on both hosts.
        string.draw(at: CGPoint(x: x, y: baseline - font.ascender))
    }
}

/// One stage in a multi-stage `craft.animation.next({ keyframes })` sequence on macOS (#664).
struct CraftMacAnimationKeyframe {
    let offset: CGFloat
    let scale: CGFloat?
    let scaleX: CGFloat?
    let scaleY: CGFloat?
    let translateX: CGFloat?
    let translateY: CGFloat?
    let rotate: CGFloat?
    let rotateX: CGFloat?
    let rotateY: CGFloat?
    let opacity: CGFloat?
    let cornerRadius: CGFloat?
    let strokeDashoffset: CGFloat?
    /// Timelines only (`craft.animation.play`).
    let backgroundColor: NSColor?

    var hasTransform: Bool {
        scale != nil || scaleX != nil || scaleY != nil
            || translateX != nil || translateY != nil
            || rotate != nil || rotateX != nil || rotateY != nil
    }

    func buildTransform(perspective: CGFloat?) -> CATransform3D {
        var affine = CGAffineTransform.identity
        if let tx = translateX { affine = affine.translatedBy(x: tx, y: 0) }
        if let ty = translateY { affine = affine.translatedBy(x: 0, y: ty) }
        if let s = scale { affine = affine.scaledBy(x: s, y: s) }
        if let sx = scaleX { affine = affine.scaledBy(x: sx, y: 1) }
        if let sy = scaleY { affine = affine.scaledBy(x: 1, y: sy) }
        if let r = rotate { affine = affine.rotated(by: r) }
        var threeDimensional = CATransform3DIdentity
        if let perspective, perspective > 0 {
            let m34 = -1.0 / perspective
            if m34.isFinite { threeDimensional.m34 = m34 }
        }
        var has3D = threeDimensional.m34 != 0
        if let rx = rotateX {
            threeDimensional = CATransform3DRotate(threeDimensional, rx, 1, 0, 0)
            has3D = true
        }
        if let ry = rotateY {
            threeDimensional = CATransform3DRotate(threeDimensional, ry, 0, 1, 0)
            has3D = true
        }
        if has3D {
            return CATransform3DConcat(threeDimensional, CATransform3DMakeAffineTransform(affine))
        }
        return CATransform3DMakeAffineTransform(affine)
    }

    private static func finite(_ raw: Any?, min minValue: CGFloat, max maxValue: CGFloat) -> CGFloat? {
        guard let n = craftNativeNumber(raw) else { return nil }
        let value = CGFloat(truncating: n)
        guard value.isFinite else { return nil }
        return Swift.min(Swift.max(value, minValue), maxValue)
    }

    static func parseList(_ raw: Any?, limit: Int = 32) -> [CraftMacAnimationKeyframe] {
        guard let items = raw as? [[String: Any]], items.count >= 2 else { return [] }
        let capped = Array(items.prefix(limit))
        let count = capped.count
        var result: [CraftMacAnimationKeyframe] = []
        var floor: CGFloat = 0
        for (index, item) in capped.enumerated() {
            let defaultOffset = CGFloat(index) / CGFloat(count - 1)
            let rawOffset = finite(item["offset"], min: 0, max: 1) ?? defaultOffset
            let offset = max(floor, rawOffset)
            floor = offset
            result.append(CraftMacAnimationKeyframe(
                offset: offset,
                scale: finite(item["scale"], min: -100, max: 100),
                scaleX: finite(item["scaleX"], min: -100, max: 100),
                scaleY: finite(item["scaleY"], min: -100, max: 100),
                translateX: finite(item["translateX"], min: -33_554_432, max: 33_554_432),
                translateY: finite(item["translateY"], min: -33_554_432, max: 33_554_432),
                rotate: CraftMacTransformOrigin.parseAngle(item["rotate"] ?? item["rotateZ"]),
                rotateX: CraftMacTransformOrigin.parseAngle(item["rotateX"]),
                rotateY: CraftMacTransformOrigin.parseAngle(item["rotateY"]),
                opacity: finite(item["opacity"], min: 0, max: 1),
                cornerRadius: finite(item["cornerRadius"] ?? item["borderRadius"], min: 0, max: 100_000),
                strokeDashoffset: finite(item["strokeDashoffset"], min: -33_554_432, max: 33_554_432),
                backgroundColor: item["backgroundColor"].map { CraftMacColor.parse($0, fallback: .clear) }
            ))
        }
        return result
    }
}

/// What `craft.animation.play(timeline)` asked for: keyframes for any number of views, on one clock.
struct CraftMacTimeline {
    static let maxTracks = 128
    static let maxKeyframes = 256
    /// The Core Animation key each animated property of a timeline goes under.
    static let key = "craft.timeline"

    let duration: TimeInterval
    let tracks: [(target: String, keyframes: [CraftMacAnimationKeyframe])]

    init(_ payload: [String: Any]) {
        let asked = craftNativeNumber(payload["duration"])?.doubleValue ?? 0
        duration = asked.isFinite ? min(max(asked, 0), 30) : 0
        tracks = (payload["tracks"] as? [[String: Any]] ?? []).prefix(Self.maxTracks).compactMap { track in
            guard let target = (track["target"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !target.isEmpty else { return nil }
            let keyframes = CraftMacAnimationKeyframe.parseList(track["keyframes"], limit: Self.maxKeyframes)
            return keyframes.isEmpty ? nil : (target, keyframes)
        }
    }

    /// One property's values. It holds its first before the first keyframe that names it, and its last after the last.
    static func animation(_ keyPath: String, _ stages: [(offset: CGFloat, value: Any)]) -> CAKeyframeAnimation? {
        guard let first = stages.first, let last = stages.last else { return nil }
        let held = [(offset: CGFloat(0), value: first.value)] + stages + [(offset: CGFloat(1), value: last.value)]
        let animation = CAKeyframeAnimation(keyPath: keyPath)
        animation.values = held.map(\.value)
        animation.keyTimes = held.map { NSNumber(value: Double($0.offset)) }
        animation.calculationMode = .linear
        // Unasked, a display with a variable rate may play it at 24 frames a second.
        if #available(macOS 12.0, *) { animation.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120) }
        return animation
    }
}

/// What `craft.animation.next(options)` asked for on macOS (#664).
/// `duration` in seconds (`0.1...1`, default `0.35`); `curve` is `"spring"`,
/// `"easeInOut"`, or `"linear"`; `bounce` in `0...0.5` (default `0`); optional
/// `target`/`testID`/`transitionID` and `keyframes` for multi-stage sequences.
struct CraftMacAnimationSpec {
    let duration: TimeInterval
    let curve: String
    let bounce: CGFloat
    let target: String?
    let keyframes: [CraftMacAnimationKeyframe]

    init(_ payload: [String: Any]) {
        let asked: Double
        if let raw = craftNativeNumber(payload["duration"]) {
            asked = raw.doubleValue
        } else {
            asked = 0.35
        }
        duration = min(max(asked.isFinite ? asked : 0.35, 0.1), 1.0)
        let name = payload["curve"] as? String ?? "spring"
        curve = ["spring", "easeInOut", "linear"].contains(name) ? name : "spring"
        let springiness: Double
        if let raw = craftNativeNumber(payload["bounce"]) {
            springiness = raw.doubleValue
        } else {
            springiness = 0
        }
        bounce = CGFloat(min(max(springiness.isFinite ? springiness : 0, 0), 0.5))
        let rawTarget = (payload["target"] as? String ?? payload["testID"] as? String ?? payload["transitionID"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        target = (rawTarget?.isEmpty == false) ? rawTarget : nil
        keyframes = CraftMacAnimationKeyframe.parseList(payload["keyframes"])
    }
}

/// Snapshot of a `CraftMacBox` captured when `craft.animation.next()` runs (#664).
final class CraftMacAnimationRecord {
    let box: CraftMacBox
    weak var superview: NSView?
    let frameInRoot: CGRect
    let position: CGPoint
    let anchorPoint: CGPoint
    let boundsSize: CGSize
    let transform: CATransform3D
    let cornerRadius: CGFloat
    let shadowPath: CGPath?
    let opacity: CGFloat
    let backgroundColor: CGColor?
    let borderColor: CGColor?
    let transitionID: String?
    let svgStrokeDashoffsets: [String: CGFloat]

    init(box: CraftMacBox, root: NSView) {
        self.box = box
        superview = box.superview
        frameInRoot = box.convert(box.bounds, to: root)
        position = box.layer?.position ?? box.frame.origin
        anchorPoint = box.layer?.anchorPoint ?? .zero
        boundsSize = box.bounds.size
        transform = box.layer?.transform ?? CATransform3DIdentity
        cornerRadius = box.layer?.cornerRadius ?? 0
        shadowPath = box.layer?.shadowPath
        opacity = box.alphaValue
        backgroundColor = box.layer?.backgroundColor
        borderColor = box.layer?.borderColor
        let rawTag = (box.props["transitionID"] as? String ?? box.props["transitionId"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        transitionID = (rawTag?.isEmpty == false) ? rawTag : nil
        svgStrokeDashoffsets = (box.control as? CraftMacSvgView)?.currentStrokeDashoffsets() ?? [:]
    }
}

/// Non-interactive overlay container hosting outgoing snapshots during `craft.animation.next()`.
final class CraftMacAnimationOverlayView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Pending `craft.animation.next()` state between the request and the tree change (#664).
final class CraftMacAnimationTransaction {
    let spec: CraftMacAnimationSpec
    let reduceMotion: Bool
    var records: [ObjectIdentifier: CraftMacAnimationRecord] = [:]
    var removedSnapshots: [ObjectIdentifier: NSImage] = [:]
    var rootBackground: CGColor?
    var picture: NSImage?
    var expiry: DispatchWorkItem?

    init(spec: CraftMacAnimationSpec, reduceMotion: Bool) {
        self.spec = spec
        self.reduceMotion = reduceMotion
    }
}

/// Active Core Animations for a committed `craft.animation.next()` change (#664).
final class CraftMacRunningAnimation {
    static let key = "craft.change"
    var layers: [(CALayer, String)] = []
    var cleanup: [() -> Void] = []
    private var done = false

    func finish() {
        guard !done else { return }
        done = true
        for (layer, key) in layers { layer.removeAnimation(forKey: key) }
        layers.removeAll()
        cleanup.forEach { $0() }
        cleanup.removeAll()
    }
}

final class CraftMacRenderer {
    private struct WeakKeyView { weak var view: NSView? }
    let runtime: CraftMacRuntime
    let root = CraftMacFlow()
    var boxes: [String: CraftMacBox] = [:]
    weak var window: NSWindow? {
        didSet {
            if window !== oldValue { rebuildKeyViewLoop() }
        }
    }
    var sheets: [String: NSPanel] = [:]
    /// Last linked key-view loop per window, kept weakly so unmounted views can be unlinked before `sweep()` (#700).
    private var keyViewLoops: [ObjectIdentifier: [WeakKeyView]] = [:]
    private var keyViewRebuildScheduled = false
    /// The screen's RenderSurfaces by name, for `craft.renderSurface.present` (#578).
    let renderSurfaces = CraftMacRenderSurfaces()
    /// Pending and active `craft.animation.next()` state (#664).
    var animationTransaction: CraftMacAnimationTransaction?
    var runningAnimation: CraftMacRunningAnimation?
    var hasPendingAnimationTransaction: Bool { animationTransaction != nil }
    /// Last observed visible text per live-region node id so VoiceOver announces
    /// only genuine visible changes and never initial, duplicate, hidden, or stale text (#669).
    private var liveRegionSnapshots: [String: String] = [:]
    /// Tracked live-region box ids so targeted updates skip full-tree traversal when none exist.
    private var liveRegionIds = Set<String>()
    /// Optional observer used by tests to capture announcements without requiring VoiceOver.
    var liveRegionAnnouncer: ((String, NSAccessibilityPriorityLevel) -> Void)?
    /// Boxes whose nodes went away: hidden at once, and taken out of the window once the batch is drawn.
    /// Leaving a window walks a view's whole subtree, every control in it hearing so, and a batch that
    /// replaced a list's rows spent most of its time on the rows it dropped, before any new row showed.
    private var leaving: [CraftMacBox] = []
    init(runtime: CraftMacRuntime) {
        self.runtime = runtime
        root.onWindowChange = { [weak self] in self?.rebuildKeyViewLoop() }
    }

    private static func snapshotImage(of view: NSView) -> NSImage? {
        guard view.window != nil, view.bounds.width > 0, view.bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        return image
    }

    private func discard(_ box: CraftMacBox) {
        if let transaction = animationTransaction, !transaction.reduceMotion,
           transaction.records[ObjectIdentifier(box)] != nil,
           transaction.removedSnapshots[ObjectIdentifier(box)] == nil,
           let image = Self.snapshotImage(of: box) {
            transaction.removedSnapshots[ObjectIdentifier(box)] = image
        }
        box.teardown()
        liveRegionIds.remove(box.id)
        liveRegionSnapshots.removeValue(forKey: box.id)
        guard box.superview != nil else { return }
        box.isHidden = true
        if leaving.isEmpty { DispatchQueue.main.async { [weak self] in self?.sweep() } }
        leaving.append(box)
    }

    /// Cancels any pending or active `craft.animation.next()` transition (#664).
    func finishActiveAnimation() {
        if let transaction = animationTransaction {
            transaction.expiry?.cancel()
            transaction.expiry = nil
            animationTransaction = nil
        }
        runningAnimation?.finish()
        runningAnimation = nil
    }

    /// `craft.animation.next(options)`: records the current visual state so the
    /// next `render` or `update` smoothly animates position, bounds, transform,
    /// cornerRadius, shadowPath, opacity, colors, inserts, removes, and shared
    /// `transitionID` elements (#664).
    func beginAnimatedChange(_ payload: [String: Any], reduceMotion: Bool? = nil) {
        runningAnimation?.finish()
        runningAnimation = nil
        if animationTransaction != nil { return }
        let reduced = reduceMotion ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let transaction = CraftMacAnimationTransaction(spec: CraftMacAnimationSpec(payload), reduceMotion: reduced)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.layoutSubtreeIfNeeded()
        CATransaction.commit()
        transaction.rootBackground = root.layer?.backgroundColor
        if reduced {
            transaction.picture = Self.snapshotImage(of: root)
        } else {
            for box in boxes.values where box.isDescendant(of: root) && !box.isHidden && box.kind != "Modal" {
                transaction.records[ObjectIdentifier(box)] = CraftMacAnimationRecord(box: box, root: root)
            }
        }
        let expiry = DispatchWorkItem { [weak self] in
            guard let self, self.animationTransaction === transaction else { return }
            if transaction.spec.target != nil, transaction.spec.keyframes.count >= 2 {
                self.commitAnimatedChange()
            } else {
                self.animationTransaction = nil
            }
        }
        transaction.expiry = expiry
        animationTransaction = transaction
        let delay: TimeInterval = (transaction.spec.target != nil && transaction.spec.keyframes.count >= 2) ? 0.02 : 0.15
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: expiry)
    }

    /// `craft.animation.play(timeline)`: the window server plays every track from one start time, so views stay in step and
    /// keep moving at the display's own rate while the app's threads are busy. A property holds its last value until its
    /// view goes or another timeline takes it over. `finished` hears `false` at once when no view has a track's target.
    func play(_ timeline: CraftMacTimeline, reduceMotion: Bool? = nil, finished: @escaping (Bool) -> Void) {
        let reduced = reduceMotion ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        var named: [String: [CraftMacBox]] = [:]
        for box in boxes.values where box.isDescendant(of: root) {
            let names: [String?] = [box.id, box.props["testID"] as? String ?? box.props["testId"] as? String, box.props["transitionID"] as? String ?? box.props["transitionId"] as? String]
            for name in Set(names.compactMap { $0 }) { named[name, default: []].append(box) }
        }
        // The frame it starts from goes up first: AppKit settles layer anchors as it commits, and a slow first draw
        // must not use up the timeline's own time.
        root.layoutSubtreeIfNeeded()
        CATransaction.flush()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let start = CACurrentMediaTime()
        var playing = false
        for track in timeline.tracks {
            for box in named[track.target] ?? [] {
                guard let layer = box.layer else { continue }
                for animation in animations(of: track.keyframes, for: box, reduced: reduced) {
                    animation.beginTime = layer.convertTime(start, from: nil)
                    animation.duration = max(timeline.duration, 0.001)
                    animation.fillMode = .both
                    animation.isRemovedOnCompletion = false
                    layer.add(animation, forKey: "\(CraftMacTimeline.key).\(animation.keyPath ?? "")")
                    playing = true
                }
            }
        }
        CATransaction.commit()
        guard playing else { finished(false); return }
        // Handed over now: work already queued on this thread would hold the first frame back.
        CATransaction.flush()
        DispatchQueue.main.asyncAfter(deadline: .now() + timeline.duration) { finished(true) }
    }

    private func animations(of keyframes: [CraftMacAnimationKeyframe], for box: CraftMacBox, reduced: Bool) -> [CAKeyframeAnimation] {
        var result: [CAKeyframeAnimation?] = []
        var moves = keyframes.filter(\.hasTransform)
        if !moves.isEmpty, let layer = box.layer {
            // Reduce Motion: where it ends up, without the way there.
            if reduced, let last = moves.last { moves = [last] }
            // Turned and scaled about the view's own origin, whatever point its layer is anchored by.
            let size = box.bounds.size
            let origin = CraftMacTransformOrigin.parse(box.appearanceStyle["transformOrigin"]).anchorPoint(for: size)
            let dx = (origin.x - layer.anchorPoint.x) * size.width, dy = (origin.y - layer.anchorPoint.y) * size.height
            let perspective = CraftMacTransformOrigin.parsePerspective(box.appearanceStyle["perspective"])
            result.append(CraftMacTimeline.animation("transform", moves.map { frame in
                let centred = CATransform3DConcat(CATransform3DMakeTranslation(-dx, -dy, 0), frame.buildTransform(perspective: perspective))
                return (frame.offset, NSValue(caTransform3D: CATransform3DConcat(centred, CATransform3DMakeTranslation(dx, dy, 0))))
            }))
        }
        result.append(CraftMacTimeline.animation("opacity", keyframes.compactMap { frame in frame.opacity.map { (frame.offset, NSNumber(value: Double($0))) } }))
        result.append(CraftMacTimeline.animation("cornerRadius", keyframes.compactMap { frame in frame.cornerRadius.map { (frame.offset, NSNumber(value: Double($0))) } }))
        result.append(CraftMacTimeline.animation("backgroundColor", keyframes.compactMap { frame in frame.backgroundColor.map { (frame.offset, $0.cgColor) } }))
        return result.compactMap { $0 }
    }

    func commitAnimatedChange() {
        guard let transaction = animationTransaction else { return }
        animationTransaction = nil
        transaction.expiry?.cancel()
        transaction.expiry = nil
        let spec = transaction.spec
        let running = CraftMacRunningAnimation()
        runningAnimation = running

        if transaction.reduceMotion {
            guard let picture = transaction.picture, root.bounds.width > 0, root.bounds.height > 0 else {
                running.finish()
                return
            }
            let overlay = CraftMacAnimationOverlayView(frame: root.bounds)
            overlay.wantsLayer = true
            let imageView = NSImageView(frame: overlay.bounds)
            imageView.image = picture
            imageView.imageScaling = .scaleAxesIndependently
            imageView.wantsLayer = true
            overlay.addSubview(imageView)
            root.addSubview(overlay)
            running.cleanup.append { overlay.removeFromSuperview() }
            if let layer = overlay.layer {
                layer.opacity = 0
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = Float(1)
                fade.toValue = Float(0)
                fade.duration = 0.3
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                let key = "\(CraftMacRunningAnimation.key).opacity"
                layer.add(fade, forKey: key)
                running.layers.append((layer, key))
            }
            let settle = DispatchWorkItem { running.finish() }
            running.cleanup.append { settle.cancel() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: settle)
            return
        }

        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.layoutSubtreeIfNeeded()
        CATransaction.commit()

        let after = boxes.values.filter { $0.isDescendant(of: root) && !$0.isHidden && $0.kind != "Modal" }
        let present = Set(after.map(ObjectIdentifier.init))
        let records = transaction.records

        let removed = records.values.filter { !present.contains(ObjectIdentifier($0.box)) }
        let removedIds = Set(removed.map { ObjectIdentifier($0.box) })
        let removedRoots = removed.filter { record in
            guard let parent = record.superview else { return true }
            return !removedIds.contains(ObjectIdentifier(parent))
        }
        let inserted = after.filter { records[ObjectIdentifier($0)] == nil }
        let insertedIds = Set(inserted.map(ObjectIdentifier.init))

        var oldShared: [String: CraftMacAnimationRecord] = [:]
        for record in removed { if let tag = record.transitionID { oldShared[tag] = record } }
        var pairs: [(old: CraftMacAnimationRecord, new: CraftMacBox)] = []
        for candidate in inserted {
            let rawTag = (candidate.props["transitionID"] as? String ?? candidate.props["transitionId"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let tag = rawTag, !tag.isEmpty, let old = oldShared.removeValue(forKey: tag) {
                pairs.append((old, candidate))
            }
        }
        let pairedNew = Set(pairs.map { ObjectIdentifier($0.new) })
        let pairedOld = Set(pairs.map { ObjectIdentifier($0.old.box) })

        let fades = spec.duration * 0.6
        var maxLayerDuration: TimeInterval = 0
        func animate(_ layer: CALayer, _ keyPath: String, from: Any, to: Any, duration: TimeInterval? = nil, spring: Bool = true) {
            let animation: CABasicAnimation
            if spring, duration == nil, spec.curve == "spring" {
                let bouncy = CASpringAnimation(keyPath: keyPath)
                bouncy.mass = 1
                bouncy.stiffness = pow(2 * .pi / spec.duration, 2)
                bouncy.damping = 2 * sqrt(bouncy.stiffness) * (1 - spec.bounce)
                bouncy.duration = bouncy.settlingDuration
                animation = bouncy
            } else {
                animation = CABasicAnimation(keyPath: keyPath)
                animation.duration = duration ?? spec.duration
                animation.timingFunction = CAMediaTimingFunction(name: spec.curve == "linear" ? .linear : .easeInEaseOut)
            }
            animation.fromValue = from
            animation.toValue = to
            let key = "\(CraftMacRunningAnimation.key).\(keyPath)"
            layer.add(animation, forKey: key)
            running.layers.append((layer, key))
            maxLayerDuration = max(maxLayerDuration, animation.duration)
        }

        func animateKeyframes(_ layer: CALayer, _ keyPath: String, values: [Any], keyTimes: [NSNumber]) {
            guard values.count >= 2, values.count == keyTimes.count else { return }
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = values
            animation.keyTimes = keyTimes
            animation.duration = spec.duration
            let segmentTiming = CAMediaTimingFunction(name: spec.curve == "linear" ? .linear : .easeInEaseOut)
            animation.timingFunctions = Array(repeating: segmentTiming, count: values.count - 1)
            let key = "\(CraftMacRunningAnimation.key).\(keyPath)"
            layer.add(animation, forKey: key)
            running.layers.append((layer, key))
            maxLayerDuration = max(maxLayerDuration, animation.duration)
        }

        func normalizedKeyTimes(_ raw: [CGFloat]) -> [NSNumber] {
            guard raw.count >= 2 else { return [] }
            var times = raw.map { min(1, max(0, $0)) }
            times[0] = 0
            times[times.count - 1] = 1
            for i in 1..<times.count where times[i] < times[i - 1] {
                times[i] = times[i - 1]
            }
            return times.map { NSNumber(value: Double($0)) }
        }

        func matchesKeyframeTarget(_ box: CraftMacBox, record: CraftMacAnimationRecord?) -> Bool {
            guard let target = spec.target else { return false }
            if box.id == target { return true }
            if (box.props["testID"] as? String ?? box.props["testId"] as? String) == target { return true }
            if (box.props["transitionID"] as? String ?? box.props["transitionId"] as? String) == target { return true }
            if record?.transitionID == target { return true }
            return false
        }

        func applyKeyframes(
            to box: CraftMacBox,
            transformChanged: Bool,
            cornerChanged: Bool,
            opacityChanged: Bool,
            strokeChanged: Bool,
            explicitTarget: Bool
        ) -> (transform: Bool, corner: Bool, opacity: Bool, stroke: Bool) {
            guard spec.keyframes.count >= 2, let layer = box.layer else { return (false, false, false, false) }
            var handledTransform = false
            var handledCorner = false
            var handledOpacity = false
            var handledStroke = false

            if explicitTarget || transformChanged {
                let stages = spec.keyframes.filter { $0.hasTransform }
                if stages.count >= 2 {
                    let origin = CraftMacTransformOrigin.parse(box.appearanceStyle["transformOrigin"])
                    let anchor = origin.anchorPoint(for: box.bounds.size)
                    if layer.anchorPoint != anchor {
                        let saved = layer.transform
                        CATransaction.begin(); CATransaction.setDisableActions(true)
                        layer.transform = CATransform3DIdentity
                        layer.anchorPoint = anchor
                        layer.frame = box.frame
                        layer.transform = saved
                        CATransaction.commit()
                    }
                    let perspective = CraftMacTransformOrigin.parsePerspective(box.appearanceStyle["perspective"])
                    let values = stages.map { NSValue(caTransform3D: $0.buildTransform(perspective: perspective)) }
                    animateKeyframes(layer, "transform", values: values, keyTimes: normalizedKeyTimes(stages.map(\.offset)))
                    handledTransform = true
                }
            }
            if explicitTarget || cornerChanged {
                let stages = spec.keyframes.compactMap { frame -> (CGFloat, CGFloat)? in
                    guard let radius = frame.cornerRadius else { return nil }
                    return (frame.offset, radius)
                }
                if stages.count >= 2 {
                    let values = stages.map { NSNumber(value: Double($0.1)) }
                    let times = normalizedKeyTimes(stages.map(\.0))
                    animateKeyframes(layer, "cornerRadius", values: values, keyTimes: times)
                    if let gradient = box.gradient {
                        animateKeyframes(gradient, "cornerRadius", values: values, keyTimes: times)
                    }
                    if let inner = box.control?.layer, inner.masksToBounds {
                        animateKeyframes(inner, "cornerRadius", values: values, keyTimes: times)
                    }
                    handledCorner = true
                }
            }
            if explicitTarget || opacityChanged {
                let stages = spec.keyframes.compactMap { frame -> (CGFloat, CGFloat)? in
                    guard let alpha = frame.opacity else { return nil }
                    return (frame.offset, alpha)
                }
                if stages.count >= 2 {
                    let values = stages.map { NSNumber(value: Float($0.1)) }
                    animateKeyframes(layer, "opacity", values: values, keyTimes: normalizedKeyTimes(stages.map(\.0)))
                    handledOpacity = true
                }
            }
            if (explicitTarget || strokeChanged), let svg = box.control as? CraftMacSvgView {
                let stages = spec.keyframes.compactMap { frame -> (CGFloat, CGFloat)? in
                    guard let dash = frame.strokeDashoffset else { return nil }
                    return (frame.offset, dash)
                }
                if stages.count >= 2 {
                    svg.transitionFromDashoffsets = nil
                    svg.transitionKeyframeDashoffsets = stages.map(\.1)
                    svg.transitionKeyframeTimes = normalizedKeyTimes(stages.map(\.0)).map { CGFloat($0.doubleValue) }
                    animate(svg.startStrokeClock(), "craftStrokeProgress", from: CGFloat(0), to: CGFloat(1), spring: false)
                    svg.needsDisplay = true
                    running.cleanup.append { [weak svg] in svg?.clearStrokeTransition() }
                    handledStroke = true
                }
            }
            return (handledTransform, handledCorner, handledOpacity, handledStroke)
        }

        func morph(from start: CGRect, to final: CGRect, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5), uniform: Bool) -> CGAffineTransform {
            guard final.width > 0, final.height > 0, start.width > 0, start.height > 0 else { return .identity }
            let sy = start.height / final.height
            let sx = uniform ? sy : start.width / final.width
            let anchorX = final.minX + final.width * anchor.x
            let anchorY = final.minY + final.height * anchor.y
            let dx = start.midX - anchorX - sx * (final.midX - anchorX)
            let dy = start.midY - anchorY - sy * (final.midY - anchorY)
            return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: sx, y: sy)
        }

        if let before = transaction.rootBackground, let rootLayer = root.layer, let now = rootLayer.backgroundColor, before != now {
            animate(rootLayer, "backgroundColor", from: before, to: now, spring: false)
        }

        // Snapshot-based overlay for outgoing removed views & shared elements.
        var overlay: CraftMacAnimationOverlayView?
        func ensureOverlay() -> CraftMacAnimationOverlayView {
            if let existing = overlay { return existing }
            let container = CraftMacAnimationOverlayView(frame: root.bounds)
            container.wantsLayer = true
            root.addSubview(container)
            overlay = container
            running.cleanup.append { container.removeFromSuperview() }
            return container
        }

        func addOutgoing(_ record: CraftMacAnimationRecord, fadeDuration: TimeInterval, targetMove: CGAffineTransform? = nil) {
            guard let image = transaction.removedSnapshots[ObjectIdentifier(record.box)],
                  record.frameInRoot.width > 0, record.frameInRoot.height > 0 else { return }
            let container = ensureOverlay()
            let view = NSImageView(frame: record.frameInRoot)
            view.image = image
            view.imageScaling = .scaleAxesIndependently
            view.wantsLayer = true
            container.addSubview(view)
            guard let layer = view.layer else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer.frame = record.frameInRoot
            layer.opacity = 0
            if let move = targetMove {
                layer.transform = CATransform3DMakeAffineTransform(move)
            }
            CATransaction.commit()
            animate(layer, "opacity", from: Float(record.opacity), to: Float(0), duration: fadeDuration, spring: false)
            if let move = targetMove {
                let targetTransform = CATransform3DMakeAffineTransform(move)
                animate(layer, "transform", from: NSValue(caTransform3D: CATransform3DIdentity), to: NSValue(caTransform3D: targetTransform))
            }
        }

        for record in removedRoots where !pairedOld.contains(ObjectIdentifier(record.box)) {
            addOutgoing(record, fadeDuration: spec.duration * 0.5)
        }

        for (old, newBox) in pairs {
            let target = newBox.convert(newBox.bounds, to: root)
            let newAnchor = newBox.layer?.anchorPoint ?? .zero
            let move = morph(from: old.frameInRoot, to: target, anchor: newAnchor, uniform: true)
            let outgoingMove = morph(from: target, to: old.frameInRoot, anchor: CGPoint(x: 0.5, y: 0.5), uniform: true)
            if let newLayer = newBox.layer {
                let fromTransform = CATransform3DConcat(newLayer.transform, CATransform3DMakeAffineTransform(move))
                animate(newLayer, "transform", from: NSValue(caTransform3D: fromTransform), to: NSValue(caTransform3D: newLayer.transform))
                animate(newLayer, "opacity", from: Float(0), to: Float(newBox.alphaValue), duration: spec.duration * 0.35, spring: false)
            }
            addOutgoing(old, fadeDuration: spec.duration * 0.35, targetMove: outgoingMove)
        }

        for added in inserted where !pairedNew.contains(ObjectIdentifier(added)) {
            let parentInserted = added.superview.flatMap { view -> Bool in
                if let parentBox = view as? CraftMacBox { return insertedIds.contains(ObjectIdentifier(parentBox)) }
                if let parentBox = view.superview as? CraftMacBox { return insertedIds.contains(ObjectIdentifier(parentBox)) }
                return false
            } ?? false
            if !parentInserted, let layer = added.layer {
                animate(layer, "opacity", from: Float(0), to: Float(added.alphaValue), duration: fades, spring: false)
            }
        }

        // Staying boxes: animate untransformed position/bounds.size (with anchorPoint
        // compensation), transform, cornerRadius (and gradient/clipped inner layers),
        // shadowPath, opacity, SVG strokeDashoffset, backgroundColor, and borderColor (#664).
        var keyframedTargets = Set<ObjectIdentifier>()
        for record in records.values where present.contains(ObjectIdentifier(record.box)) {
            let stays = record.box
            guard let layer = stays.layer else { continue }
            let explicitTarget = matchesKeyframeTarget(stays, record: record)
            if explicitTarget { keyframedTargets.insert(ObjectIdentifier(stays)) }
            let transformChanged = !CATransform3DEqualToTransform(record.transform, layer.transform)
            let cornerChanged = abs(record.cornerRadius - layer.cornerRadius) > 0.01
            let opacityChanged = abs(record.opacity - stays.alphaValue) > 0.001
            let afterDashoffsets = (stays.control as? CraftMacSvgView)?.currentStrokeDashoffsets() ?? [:]
            let strokeChanged = !record.svgStrokeDashoffsets.isEmpty && afterDashoffsets.contains { key, afterValue in
                guard let beforeValue = record.svgStrokeDashoffsets[key] else { return false }
                return abs(beforeValue - afterValue) > 0.001
            }
            let keyframed = applyKeyframes(
                to: stays,
                transformChanged: transformChanged,
                cornerChanged: cornerChanged,
                opacityChanged: opacityChanged,
                strokeChanged: strokeChanged,
                explicitTarget: explicitTarget
            )
            if record.superview === stays.superview {
                let startPosition: CGPoint
                if record.anchorPoint == layer.anchorPoint {
                    startPosition = record.position
                } else {
                    let oldOriginX = record.position.x - record.boundsSize.width * record.anchorPoint.x
                    let oldOriginY = record.position.y - record.boundsSize.height * record.anchorPoint.y
                    startPosition = CGPoint(
                        x: oldOriginX + record.boundsSize.width * layer.anchorPoint.x,
                        y: oldOriginY + record.boundsSize.height * layer.anchorPoint.y
                    )
                }
                if abs(startPosition.x - layer.position.x) > 0.5 || abs(startPosition.y - layer.position.y) > 0.5 {
                    animate(layer, "position", from: NSValue(point: startPosition), to: NSValue(point: layer.position))
                }
            }
            if abs(record.boundsSize.width - layer.bounds.size.width) > 0.5 || abs(record.boundsSize.height - layer.bounds.size.height) > 0.5 {
                animate(layer, "bounds.size", from: NSValue(size: record.boundsSize), to: NSValue(size: layer.bounds.size))
            }
            if transformChanged, !keyframed.transform {
                animate(layer, "transform", from: NSValue(caTransform3D: record.transform), to: NSValue(caTransform3D: layer.transform))
            }
            if cornerChanged, !keyframed.corner {
                animate(layer, "cornerRadius", from: record.cornerRadius, to: layer.cornerRadius)
                if let gradient = stays.gradient {
                    animate(gradient, "cornerRadius", from: record.cornerRadius, to: gradient.cornerRadius)
                }
                if let inner = stays.control?.layer, inner.masksToBounds {
                    animate(inner, "cornerRadius", from: record.cornerRadius, to: inner.cornerRadius)
                }
            }
            if let beforeShadow = record.shadowPath, let nowShadow = layer.shadowPath, beforeShadow != nowShadow {
                animate(layer, "shadowPath", from: beforeShadow, to: nowShadow)
            }
            if opacityChanged, !keyframed.opacity {
                animate(layer, "opacity", from: Float(record.opacity), to: Float(stays.alphaValue), spring: false)
            }
            if let before = record.backgroundColor, let now = layer.backgroundColor, before != now {
                animate(layer, "backgroundColor", from: before, to: now, spring: false)
            }
            if let before = record.borderColor, let now = layer.borderColor, before != now {
                animate(layer, "borderColor", from: before, to: now, spring: false)
            }
            if strokeChanged, !keyframed.stroke, let svg = stays.control as? CraftMacSvgView {
                svg.transitionKeyframeDashoffsets = nil
                svg.transitionKeyframeTimes = nil
                svg.transitionFromDashoffsets = record.svgStrokeDashoffsets
                animate(svg.startStrokeClock(), "craftStrokeProgress", from: CGFloat(0), to: CGFloat(1))
                svg.needsDisplay = true
                running.cleanup.append { [weak svg] in svg?.clearStrokeTransition() }
            }
        }
        if spec.target != nil, spec.keyframes.count >= 2 {
            for added in inserted where !keyframedTargets.contains(ObjectIdentifier(added)) && matchesKeyframeTarget(added, record: nil) {
                _ = applyKeyframes(
                    to: added,
                    transformChanged: false,
                    cornerChanged: false,
                    opacityChanged: false,
                    strokeChanged: false,
                    explicitTarget: true
                )
            }
        }

        guard maxLayerDuration > 0 else {
            running.finish()
            return
        }
        let settle = DispatchWorkItem { running.finish() }
        running.cleanup.append { settle.cancel() }
        DispatchQueue.main.asyncAfter(deadline: .now() + maxLayerDuration + 0.05, execute: settle)
    }
    private func sweep() {
        let gone = leaving; leaving.removeAll()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        gone.forEach { $0.removeFromSuperview() }
        CATransaction.commit()
    }
    /// Kinds whose `configure(node)` reads materialized child dictionaries directly.
    private static func needsFullChildren(_ kind: String, _ props: [String: Any]) -> Bool {
        if CraftMacBox.wantsTable(kind, props) { return true }
        switch kind {
        case "Text", "Button", "Picker", "Select", "MapView",
             "Svg", "Path", "Circle", "Rect", "Line", "Polygon", "Polyline",
             "G", "Defs", "LinearGradient", "RadialGradient", "Stop", "TSpan":
            return true
        default:
            return false
        }
    }

    /// The box for `node`, made or reconfigured, and its children's in order; every id drawn goes into `retained`.
    func reconcile(_ node: [String: Any], retained: inout Set<String>, versionOf: (String) -> Int? = { _ in nil }) -> CraftMacBox {
        let box = configured(node, retained: &retained, versionOf: versionOf)
        reconcileChildren(of: box, node, retained: &retained, versionOf: versionOf)
        return box
    }

    /// The box for `node`, made or reconfigured, without its children.
    private func configured(_ node: [String: Any], retained: inout Set<String>, versionOf: (String) -> Int? = { _ in nil }) -> CraftMacBox {
        let id = node["id"] as? String ?? "root", kind = node["type"] as? String ?? "View"
        retained.insert(id)
        let props = node["props"] as? [String: Any] ?? [:]
        var box = boxes[id] ?? CraftMacBox(id: id, kind: kind, renderer: self, props: props)
        // A list that starts or stops asking for a table is drawn by a new box of the other kind.
        if box.isTable != CraftMacBox.wantsTable(kind, props) { release(box); discard(box); box = CraftMacBox(id: id, kind: kind, renderer: self, props: props) }
        boxes[id] = box; box.configure(node)
        box.renderedVersion = versionOf(id)
        if Self.liveRegionPriority(for: box) != nil {
            liveRegionIds.insert(id)
        } else {
            liveRegionIds.remove(id)
        }
        return box
    }

    /// Incremental subtree reconciliation using `CraftNativeMutationDocument` monotonic subtree versions:
    /// unchanged child subtrees are skipped in O(1) without materializing, reconfiguring, or invalidating measurements.
    private func reconcileIncremental(
        _ id: String,
        versionOf: (String) -> Int?,
        childIdsOf: (String) -> [String]?,
        shallowNode: (String) -> [String: Any]?,
        fullNode: (String) -> [String: Any]?,
        touched: inout Set<String>,
        dropped: inout Set<String>
    ) -> CraftMacBox? {
        let version = versionOf(id)
        if let existing = boxes[id], let version, existing.renderedVersion == version {
            return existing
        }
        guard let shallow = shallowNode(id) else { return nil }
        let kind = shallow["type"] as? String ?? "View"
        let props = shallow["props"] as? [String: Any] ?? [:]
        if Self.needsFullChildren(kind, props) {
            guard let full = fullNode(id) else { return nil }
            var before = Set<String>()
            if let existing = boxes[id] { collectIds(existing, into: &before) }
            var retained = Set<String>()
            let box = reconcile(full, retained: &retained, versionOf: versionOf)
            touched.formUnion(retained)
            for goneId in before where !retained.contains(goneId) { dropped.insert(goneId) }
            return box
        }
        let box = configured(shallow, retained: &touched, versionOf: versionOf)
        let childIds = childIdsOf(id) ?? []
        if let split = box.control as? CraftMacSplit {
            let previous = split.boxes
            var children: [CraftMacBox] = []
            children.reserveCapacity(childIds.count)
            var nextIds = Set<String>()
            for childId in childIds {
                if let child = reconcileIncremental(childId, versionOf: versionOf, childIdsOf: childIdsOf, shallowNode: shallowNode, fullNode: fullNode, touched: &touched, dropped: &dropped) {
                    children.append(child)
                    nextIds.insert(child.id)
                }
            }
            split.setPanes(children)
            for old in previous where !nextIds.contains(old.id) { collectIds(old, into: &dropped) }
            return box
        }
        if let tabView = box.control as? CraftMacTabView {
            let previous = tabView.boxes
            var children: [CraftMacBox] = []
            children.reserveCapacity(childIds.count)
            var nextIds = Set<String>()
            for childId in childIds {
                if let child = reconcileIncremental(childId, versionOf: versionOf, childIdsOf: childIdsOf, shallowNode: shallowNode, fullNode: fullNode, touched: &touched, dropped: &dropped) {
                    children.append(child)
                    nextIds.insert(child.id)
                }
            }
            tabView.setTabs(children, props: box.props)
            for old in previous where !nextIds.contains(old.id) { collectIds(old, into: &dropped) }
            return box
        }
        guard let flow = box.flow, box.kind != "Button" else { return box }
        let previous = flow.boxes
        var children: [CraftMacBox] = []
        children.reserveCapacity(childIds.count)
        var nextIds = Set<String>()
        for childId in childIds {
            if let child = reconcileIncremental(childId, versionOf: versionOf, childIdsOf: childIdsOf, shallowNode: shallowNode, fullNode: fullNode, touched: &touched, dropped: &dropped) {
                children.append(child)
                nextIds.insert(child.id)
            }
        }
        flow.boxes = children
        for child in children where child.superview !== flow && child.kind != "Modal" { flow.addSubview(child) }
        for old in previous where !nextIds.contains(old.id) { collectIds(old, into: &dropped) }
        let raised = children.filter { (number($0.layoutStyle["zIndex"]) ?? 0) > 0 && $0.superview === flow }
            .sorted { (number($0.layoutStyle["zIndex"]) ?? 0) < (number($1.layoutStyle["zIndex"]) ?? 0) }
        if !raised.isEmpty, Array(flow.subviews.suffix(raised.count)) != raised {
            for child in raised { flow.addSubview(child, positioned: .above, relativeTo: nil) }
        }
        return box
    }

    /// A box's children in order, then theirs. Each new child joins its parent before its own children are
    /// made, so views join the window one at a time: AppKit takes about twice as long over a whole new
    /// subtree joining at once.
    private func reconcileChildren(of box: CraftMacBox, _ node: [String: Any], retained: inout Set<String>, versionOf: (String) -> Int? = { _ in nil }) {
        if let table = box.control as? CraftMacTable {
            table.configure(props: box.props, rows: (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }, renderer: self, retained: &retained)
            return
        }
        if let split = box.control as? CraftMacSplit {
            let nodes = (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
            let children = nodes.map { configured($0, retained: &retained, versionOf: versionOf) }
            split.setPanes(children)
            for (child, childNode) in zip(children, nodes) { reconcileChildren(of: child, childNode, retained: &retained, versionOf: versionOf) }
            return
        }
        if let tabView = box.control as? CraftMacTabView {
            let nodes = (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
            let children = nodes.map { configured($0, retained: &retained, versionOf: versionOf) }
            tabView.setTabs(children, props: box.props)
            for (child, childNode) in zip(children, nodes) { reconcileChildren(of: child, childNode, retained: &retained, versionOf: versionOf) }
            return
        }
        guard let flow = box.flow, box.kind != "Button" else { return }
        let nodes = (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        let children = nodes.map { configured($0, retained: &retained, versionOf: versionOf) }
        // A child dropped here either moves to another parent in this pass (adding it there takes it from
        // here) or is gone, and the caller discards it: it is not taken out of the window twice.
        flow.boxes = children
        for child in children where child.superview !== flow && child.kind != "Modal" { flow.addSubview(child) }
        for (child, childNode) in zip(children, nodes) { reconcileChildren(of: child, childNode, retained: &retained, versionOf: versionOf) }
        // `zIndex` draws a child above its siblings (an overlay over a web page), highest last. After the
        // children's own children: a component's zIndex is its root's.
        let raised = children.filter { (number($0.layoutStyle["zIndex"]) ?? 0) > 0 && $0.superview === flow }
            .sorted { (number($0.layoutStyle["zIndex"]) ?? 0) < (number($1.layoutStyle["zIndex"]) ?? 0) }
        if !raised.isEmpty, Array(flow.subviews.suffix(raised.count)) != raised {
            for child in raised { flow.addSubview(child, positioned: .above, relativeTo: nil) }
        }
    }

    /// A batch drawn where it happened rather than across the window: each changed node's subtree
    /// (or, for a node the batch created, its nearest drawn ancestor's) is reconciled again, and only
    /// those boxes and the boxes above them measure and lay out again. A hover on one row used to
    /// reconfigure every view in the window and forget every measurement. False when it cannot be
    /// done in place (nothing drawn yet, a sheet, a node changing kind): the caller renders the tree.
    func update(
        _ ids: [String],
        parentOf: (String) -> String?,
        node nodeFor: (String) -> [String: Any]?,
        versionOf: ((String) -> Int?)? = nil,
        childIdsOf: ((String) -> [String]?)? = nil,
        shallowNode: ((String) -> [String: Any]?)? = nil
    ) -> Bool {
        guard !boxes.isEmpty else { return false }
        var targets: [String] = []
        var targetSet = Set<String>()
        let top = root.boxes.first?.id
        for id in ids {
            var current: String? = id
            while let candidate = current, boxes[candidate] == nil { current = parentOf(candidate) }
            // A node the batch removed has no parent left (one it made and removed never had a box): the
            // removal marked the parent it left, which is drawn instead, discarding its box. Declining here
            // redrew the whole window for any batch that dropped a row it had also updated.
            guard let target = current, target == top || parentOf(target) != nil else { continue }
            if targetSet.insert(target).inserted { targets.append(target) }
        }
        // A target inside another is drawn with it.
        let chosen = targets.filter { target in
            guard let box = boxes[target] else { return false }
            var ancestor: NSView? = box.superview
            while let view = ancestor {
                if let parentBox = view as? CraftMacBox, targetSet.contains(parentBox.id) {
                    return false
                }
                ancestor = view.superview
            }
            return true
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var modals: [CraftMacBox] = []
        var touchedSplits: [CraftMacSplit] = []
        var seenSplits = Set<ObjectIdentifier>()
        var layoutRoots: [NSView] = []
        var seenLayoutRoots = Set<ObjectIdentifier>()
        var needsFullLayout = animationTransaction != nil
        for target in chosen {
            guard let box = boxes[target], box.window === window, sheets[target] == nil, box.kind != "Modal" else {
                CATransaction.commit()
                return false
            }
            var touched = Set<String>()
            var dropped = Set<String>()
            if let versionOf, let childIdsOf, let shallowNode {
                guard let shallow = shallowNode(target), (shallow["type"] as? String ?? "View") == box.kind else {
                    CATransaction.commit()
                    return false
                }
                _ = reconcileIncremental(
                    target,
                    versionOf: versionOf,
                    childIdsOf: childIdsOf,
                    shallowNode: shallowNode,
                    fullNode: nodeFor,
                    touched: &touched,
                    dropped: &dropped
                )
            } else {
                guard let node = nodeFor(target), (node["type"] as? String ?? "View") == box.kind else {
                    CATransaction.commit()
                    return false
                }
                var before = Set<String>()
                collectIds(box, into: &before)
                _ = reconcile(node, retained: &touched, versionOf: { id in versionOf?(id) })
                for id in before where !touched.contains(id) { dropped.insert(id) }
            }
            // The split owns collapse state even when a signal only redraws the pane.
            if let pane = box.superview as? CraftMacSplitPane, let split = pane.superview as? CraftMacSplit {
                split.setPanes(split.boxes)
            }
            for id in dropped where !touched.contains(id) {
                guard let gone = boxes.removeValue(forKey: id) else { continue }
                discard(gone)
            }
            for id in touched {
                guard let drawn = boxes[id] else { continue }
                drawn.forgetMeasurements(); drawn.needsLayout = true
                if drawn.kind == "Modal" { modals.append(drawn) }
            }
            if let pane = box.superview as? CraftMacSplitPane, let split = pane.superview as? CraftMacSplit,
               seenSplits.insert(ObjectIdentifier(split)).inserted {
                touchedSplits.append(split)
                needsFullLayout = true
            }
            var above: NSView? = box.superview
            var boundary: NSView? = nil
            while let view = above {
                if let ancestor = view as? CraftMacBox {
                    if !needsFullLayout, !targetSet.contains(ancestor.id), ancestor.revalidateCachedMeasurements() {
                        ancestor.needsLayout = true
                        boundary = ancestor
                        break
                    }
                    ancestor.forgetMeasurements()
                }
                view.needsLayout = true
                above = view.superview
            }
            if let boundary {
                if seenLayoutRoots.insert(ObjectIdentifier(boundary)).inserted {
                    layoutRoots.append(boundary)
                }
            } else {
                needsFullLayout = true
            }
        }
        for split in touchedSplits { split.syncPaneRules() }
        if needsFullLayout {
            root.needsLayout = true
            root.layoutSubtreeIfNeeded()
        } else {
            for view in layoutRoots {
                view.layoutSubtreeIfNeeded()
            }
        }
        synchronizeSheets(modals)
        rebuildKeyViewLoop()
        processLiveRegions()
        if let window { NSAccessibility.post(element: window, notification: .layoutChanged) }
        CATransaction.commit()
        if animationTransaction != nil { commitAnimatedChange() }
        return true
    }

    /// A box and everything under it forgotten at once: a table row the table dropped, or a box replaced.
    /// The caller owns taking the view out of its parent.
    func release(_ box: CraftMacBox) {
        var ids = Set<String>()
        collectIds(box, into: &ids)
        for id in ids {
            liveRegionIds.remove(id)
            liveRegionSnapshots.removeValue(forKey: id)
            guard let gone = boxes.removeValue(forKey: id) else { continue }
            gone.teardown()
            dismissSheet(id)
            if let table = gone.control as? CraftMacTable { table.live.values.forEach(release) }
        }
    }

    private func collectIds(_ box: CraftMacBox, into ids: inout Set<String>) {
        ids.insert(box.id)
        let children = box.flow?.boxes
            ?? (box.control as? CraftMacSplit)?.boxes
            ?? (box.control as? CraftMacTabView)?.boxes
            ?? []
        for child in children { collectIds(child, into: &ids) }
    }

    private func dismissSheet(_ id: String) {
        guard let panel = sheets.removeValue(forKey: id) else { return }
        if let previous = keyViewLoops.removeValue(forKey: ObjectIdentifier(panel)) {
            for entry in previous { entry.view?.nextKeyView = nil }
        }
        panel.initialFirstResponder = nil
        window?.endSheet(panel)
        panel.close()
    }

    private func synchronizeSheets(_ modals: [CraftMacBox]) {
        // Both full renders and subtree updates can insert or remove a modal.
        for id in sheets.keys where boxes[id] == nil { dismissSheet(id) }
        guard let window else { return }
        for modal in modals {
            if modal.isHidden || modal.props["visible"] as? Bool == false {
                dismissSheet(modal.id)
                continue
            }
            let size = CGSize(width: 480, height: min(650, max(200, modal.measure(width: 480).height)))
            let existing = sheets[modal.id]
            let panel = existing ?? NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            if existing == nil {
                panel.title = modal.props["title"] as? String ?? ""
                panel.isReleasedWhenClosed = false
                sheets[modal.id] = panel
            }
            // Keep the panel's content view separate from the reconciled tree. A discarded modal can
            // then be removed from its superview without clearing the panel's AppKit content view.
            let content = panel.contentView ?? NSView()
            if panel.contentView == nil { panel.contentView = content }
            if modal.superview !== content {
                modal.autoresizingMask = [.width, .height]
                content.addSubview(modal)
            }
            if abs(content.bounds.height - size.height) > 1 { panel.setContentSize(size) }
            modal.frame = content.bounds
            modal.needsLayout = true
            modal.layoutSubtreeIfNeeded()
            if existing == nil { window.beginSheet(panel) }
        }
    }

    func render(_ document: [String: Any], versionOf: (String) -> Int? = { _ in nil }) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var retained = Set<String>()
        var scrolls: [(CraftMacBox, CGPoint, Bool, Int?, String?)] = []
        for box in boxes.values { if let scroll = box.control as? NSScrollView, box.kind != "Sidebar" {
            let bounds = scroll.contentView.bounds
            let bottom = bounds.maxY >= (scroll.documentView?.bounds.height ?? 0) - 8
            // Kept as the distance from the top: what covers the top (a table's column titles, a title bar) is an
            // inset, and content at rest starts that far above 0.
            scrolls.append((box, CGPoint(x: bounds.minX, y: bounds.minY + scroll.contentView.contentInsets.top), bottom, box.appliedScrollPositionKey, box.appliedScrollTarget))
        } }
        // The top box joins the window before its children are made (see reconcileChildren).
        let box = configured(document, retained: &retained, versionOf: versionOf)
        root.style = ["flexDirection": "column"]
        root.boxes = [box]; if box.superview !== root { root.addSubview(box) }
        reconcileChildren(of: box, document, retained: &retained, versionOf: versionOf)
        // Boxes were reconfigured and children replaced: nothing measured before now holds.
        CraftMacBox.measureGeneration &+= 1
        for (id, box) in boxes where !retained.contains(id) {
            discard(box); boxes.removeValue(forKey: id)
        }
        root.layoutBoxes(in: root.bounds.size)
        box.needsLayout = true
        box.layoutSubtreeIfNeeded()
        synchronizeSheets(boxes.values.filter { $0.kind == "Modal" })
        for (box, origin, bottom, positionKey, target) in scrolls {
            guard let scroll = box.control as? NSScrollView, box.kind != "TextInput",
                  positionKey == box.appliedScrollPositionKey, target == box.appliedScrollTarget else { continue }
            let key = box.props["scrollKey"] as? String ?? ""
            let changed = key != box.scrollKey; box.scrollKey = key
            let maxX = max(0, (scroll.documentView?.frame.width ?? 0) - scroll.contentSize.width)
            let clip = scroll.contentView, minY = -clip.contentInsets.top
            let maxY = max(minY, (scroll.documentView?.frame.height ?? 0) + clip.contentInsets.bottom - clip.bounds.height)
            let x = min(maxX, max(0, origin.x))
            let y = (bottom || changed) && box.props["autoScrollBottom"] as? Bool == true ? maxY : min(maxY, max(minY, minY + origin.y))
            scroll.contentView.scroll(to: CGPoint(x: x, y: y)); scroll.reflectScrolledClipView(scroll.contentView)
        }
        root.needsLayout = false
        rebuildKeyViewLoop()
        processLiveRegions()
        if let window { NSAccessibility.post(element: window, notification: .layoutChanged) }
        CATransaction.commit()
        if animationTransaction != nil { commitAnimatedChange() }
    }

    /// Coalesces key-view loop rebuilds triggered by asynchronous table row realization or removal (#700).
    func scheduleKeyViewLoopRebuild() {
        guard !keyViewRebuildScheduled else { return }
        keyViewRebuildScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.keyViewRebuildScheduled = false
            self.rebuildKeyViewLoop()
        }
    }

    /// Links focusable views in rendered tree order into a closed key-view loop for the main window
    /// and any open modal sheets, keeping `autorecalculatesKeyViewLoop` off so AppKit's geometric pass
    /// never skips `Pressable` views or inserts scroll bars (#700).
    func rebuildKeyViewLoop() {
        if let targetWindow = root.window {
            var views: [NSView] = []
            var seen = Set<ObjectIdentifier>()
            for top in root.boxes {
                Self.collectKeyViews(from: top, in: targetWindow, skipModals: true, into: &views, seen: &seen)
            }
            applyKeyViewLoop(views, to: targetWindow)
        }
        for (id, panel) in sheets {
            guard let modal = boxes[id] else { continue }
            var views: [NSView] = []
            var seen = Set<ObjectIdentifier>()
            Self.collectKeyViews(from: modal, in: panel, skipModals: false, into: &views, seen: &seen)
            applyKeyViewLoop(views, to: panel)
        }
    }

    private static func isKeyViewCandidate(_ view: NSView, in targetWindow: NSWindow) -> Bool {
        view.window === targetWindow && !view.isHiddenOrHasHiddenAncestor && view.alphaValue > 0.001
    }

    private static func keyView(of box: CraftMacBox, in targetWindow: NSWindow) -> NSView? {
        if box.isPressable {
            return box.acceptsFirstResponder && isKeyViewCandidate(box, in: targetWindow) ? box : nil
        }
        guard box.props["accessibilityHidden"] as? Bool != true,
              box.props["disabled"] as? Bool != true,
              let control = box.control else {
            return nil
        }
        if box.kind == "Text" { return nil }
        if box.kind == "TextInput" {
            if let text = (control as? NSScrollView)?.documentView as? NSTextView {
                return text.isEditable && text.acceptsFirstResponder && isKeyViewCandidate(text, in: targetWindow) ? text : nil
            }
            if let field = control as? NSTextField {
                return field.isEnabled && field.isEditable && isKeyViewCandidate(field, in: targetWindow) ? field : nil
            }
            return nil
        }
        if let picker = control as? CraftMacFontPicker {
            let button = picker.selectButton
            return button.isEnabled && isKeyViewCandidate(button, in: targetWindow) ? button : nil
        }
        if let sidebar = control as? CraftMacSidebar {
            let outline = sidebar.outline
            return outline.isEnabled && isKeyViewCandidate(outline, in: targetWindow) ? outline : nil
        }
        if let table = control as? CraftMacTable {
            guard box.props["selectionMode"] as? String != "none" else { return nil }
            let view = table.table
            return view.isEnabled && isKeyViewCandidate(view, in: targetWindow) ? view : nil
        }
        if let native = control as? NSControl {
            guard native.isEnabled, isKeyViewCandidate(native, in: targetWindow) else { return nil }
            if let field = native as? NSTextField {
                return field.isEditable ? field : nil
            }
            return native
        }
        if let terminal = control as? CraftMacTerminalView {
            return terminal.acceptsFirstResponder && isKeyViewCandidate(terminal, in: targetWindow) ? terminal : nil
        }
        #if CRAFT_MAPS
        if let map = control as? CraftMacMapView {
            return map.acceptsFirstResponder && isKeyViewCandidate(map, in: targetWindow) ? map : nil
        }
        #endif
        #if CRAFT_WEBKIT
        if let host = control as? CraftMacWebHost,
           let web = host.subviews.first(where: { !$0.isHidden && isKeyViewCandidate($0, in: targetWindow) }) {
            return web
        }
        #endif
        return nil
    }

    private static func collectKeyViews(
        from box: CraftMacBox,
        in targetWindow: NSWindow,
        skipModals: Bool,
        into list: inout [NSView],
        seen: inout Set<ObjectIdentifier>
    ) {
        if skipModals && box.kind == "Modal" { return }
        guard box.window === targetWindow, !box.isHidden, box.alphaValue > 0.001 else { return }
        if let view = keyView(of: box, in: targetWindow), seen.insert(ObjectIdentifier(view)).inserted {
            list.append(view)
        }
        if let flow = box.flow {
            for child in flow.boxes {
                collectKeyViews(from: child, in: targetWindow, skipModals: skipModals, into: &list, seen: &seen)
            }
        } else if let split = box.control as? CraftMacSplit {
            for pane in split.panes where !pane.isHidden && !split.isSubviewCollapsed(pane) {
                collectKeyViews(from: pane.box, in: targetWindow, skipModals: skipModals, into: &list, seen: &seen)
            }
        } else if let tabs = box.control as? CraftMacTabView {
            if let pane = tabs.selectedTabViewItem?.view as? CraftMacTabPane, !pane.isHidden {
                collectKeyViews(from: pane.box, in: targetWindow, skipModals: skipModals, into: &list, seen: &seen)
            }
        } else if let table = box.control as? CraftMacTable {
            for row in 0..<table.table.numberOfRows {
                guard let rowView = table.table.rowView(atRow: row, makeIfNecessary: false), !rowView.isHidden else { continue }
                for col in 0..<rowView.numberOfColumns {
                    if let cell = rowView.view(atColumn: col) as? CraftMacBox {
                        collectKeyViews(from: cell, in: targetWindow, skipModals: skipModals, into: &list, seen: &seen)
                    }
                }
            }
        }
    }

    private static func isKeyViewLoopIntact(_ views: [NSView]) -> Bool {
        if views.isEmpty { return true }
        if views.count == 1 { return views[0].nextKeyView == nil }
        for index in 0..<views.count {
            if views[index].nextKeyView !== views[(index + 1) % views.count] { return false }
        }
        return true
    }

    private func applyKeyViewLoop(_ views: [NSView], to targetWindow: NSWindow) {
        if targetWindow.autorecalculatesKeyViewLoop {
            targetWindow.autorecalculatesKeyViewLoop = false
        }
        let windowKey = ObjectIdentifier(targetWindow)
        let previous = (keyViewLoops[windowKey] ?? []).compactMap(\.view)
        let validIds = Set(views.map { ObjectIdentifier($0) })

        // Resign first responder if the focused view (or a field editor's owning text field)
        // belongs to this window's content and was just hidden, disabled, or unmounted.
        if let responder = targetWindow.firstResponder as? NSView {
            let owner: NSView
            if let editor = responder as? NSTextView, editor.isFieldEditor, let delegateView = editor.delegate as? NSView {
                owner = delegateView
            } else {
                owner = responder
            }
            if let content = targetWindow.contentView,
               owner.isDescendant(of: content) || owner.window == nil {
                var cursor: NSView? = owner
                var stillValid = false
                while let view = cursor {
                    if validIds.contains(ObjectIdentifier(view)) && !view.isHiddenOrHasHiddenAncestor && view.window === targetWindow {
                        stillValid = true
                        break
                    }
                    if view === content { break }
                    cursor = view.superview
                }
                if !stillValid && (owner.window !== targetWindow || owner.isHiddenOrHasHiddenAncestor || previous.contains(where: { $0 === owner })) {
                    targetWindow.makeFirstResponder(nil)
                }
            }
        }

        if previous.count == views.count,
           zip(previous, views).allSatisfy({ $0 === $1 }),
           targetWindow.initialFirstResponder === views.first,
           Self.isKeyViewLoopIntact(views) {
            return
        }

        for old in previous {
            old.nextKeyView = nil
        }

        if views.isEmpty {
            targetWindow.initialFirstResponder = nil
        } else if views.count == 1 {
            views[0].nextKeyView = nil
            targetWindow.initialFirstResponder = views[0]
        } else {
            for index in 0..<views.count {
                views[index].nextKeyView = views[(index + 1) % views.count]
            }
            targetWindow.initialFirstResponder = views[0]
        }
        keyViewLoops[windowKey] = views.map(WeakKeyView.init)
    }

    private enum LiveRegionPriority {
        case polite
        case assertive

        var accessibilityLevel: NSAccessibilityPriorityLevel {
            switch self {
            case .polite: return .medium
            case .assertive: return .high
            }
        }
    }

    private static func liveRegionPriority(for box: CraftMacBox) -> LiveRegionPriority? {
        guard !isInputControlBox(box) else { return nil }
        let raw = (box.props["accessibilityLiveRegion"] as? String ?? box.props["aria-live"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        switch raw {
        case "polite": return .polite
        case "assertive": return .assertive
        default: return nil
        }
    }

    private static func isInputControlBox(_ box: CraftMacBox) -> Bool {
        if ["TextInput", "SecureTextInput", "SearchBar"].contains(box.kind) { return true }
        guard let control = box.control else { return false }
        if control is NSSecureTextField || control is NSTextView || control is NSSearchField { return true }
        if let field = control as? NSTextField, field.isEditable { return true }
        if let scroll = control as? NSScrollView, scroll.documentView is NSTextView { return true }
        return false
    }

    private static func isBoxVisibleForLiveRegion(_ box: CraftMacBox) -> Bool {
        guard box.superview != nil, !box.isHiddenOrHasHiddenAncestor,
              box.alphaValue > 0.001, box.bounds.width > 0, box.bounds.height > 0 else {
            return false
        }
        var cursor: NSView? = box
        while let view = cursor {
            if view.isHidden || view.alphaValue <= 0.001 { return false }
            if let ancestor = view as? CraftMacBox {
                if ancestor.props["accessibilityHidden"] as? Bool == true
                    || ancestor.props["hidden"] as? Bool == true {
                    return false
                }
            }
            cursor = view.superview
        }
        return true
    }

    private static func normalizedAnnouncementText(_ text: String) -> String {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
    }

    private static func liveRegionText(of box: CraftMacBox) -> String {
        guard isBoxVisibleForLiveRegion(box), !isInputControlBox(box) else { return "" }
        if let explicit = (box.props["accessibilityLabel"] as? String ?? box.props["aria-label"] as? String) {
            let trimmed = normalizedAnnouncementText(explicit)
            if !trimmed.isEmpty { return trimmed }
        }
        if box.kind == "Text" {
            let raw = (box.control as? NSTextField)?.stringValue ?? (box.props["text"] as? String ?? "")
            return normalizedAnnouncementText(raw)
        }
        if let button = box.control as? NSButton {
            return normalizedAnnouncementText(button.title)
        }
        var parts: [String] = []
        let children = box.flow?.boxes ?? (box.control as? CraftMacSplit)?.boxes ?? []
        for child in children {
            let part = liveRegionText(of: child)
            if !part.isEmpty { parts.append(part) }
        }
        return normalizedAnnouncementText(parts.joined(separator: " "))
    }

    private func collectLiveRegions(from box: CraftMacBox, into list: inout [(CraftMacBox, LiveRegionPriority)]) {
        if let mode = Self.liveRegionPriority(for: box) {
            list.append((box, mode))
        }
        let children = box.flow?.boxes ?? (box.control as? CraftMacSplit)?.boxes ?? []
        for child in children {
            collectLiveRegions(from: child, into: &list)
        }
    }

    private func postLiveRegionAnnouncement(_ text: String, priority: NSAccessibilityPriorityLevel) {
        if let liveRegionAnnouncer {
            liveRegionAnnouncer(text, priority)
            return
        }
        let target: Any = window ?? root
        NSAccessibility.post(
            element: target,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: priority.rawValue]
        )
    }

    /// Evaluates visible `accessibilityLiveRegion` nodes after both full renders
    /// and targeted updates, announcing only changed visible non-input text (#669).
    private func processLiveRegions() {
        guard !liveRegionIds.isEmpty || !liveRegionSnapshots.isEmpty else { return }
        var ordered: [(CraftMacBox, LiveRegionPriority)] = []
        if liveRegionIds.count == 1, let onlyId = liveRegionIds.first {
            if let box = boxes[onlyId], let mode = Self.liveRegionPriority(for: box) {
                ordered.append((box, mode))
            }
        } else if !liveRegionIds.isEmpty {
            for top in root.boxes {
                collectLiveRegions(from: top, into: &ordered)
            }
            for id in sheets.keys.sorted() {
                if let modal = boxes[id] {
                    collectLiveRegions(from: modal, into: &ordered)
                }
            }
        }

        let activeIds = Set(ordered.map { $0.0.id })
        for staleId in liveRegionSnapshots.keys where !activeIds.contains(staleId) {
            liveRegionSnapshots.removeValue(forKey: staleId)
        }

        for (box, mode) in ordered {
            let current = Self.liveRegionText(of: box)
            guard let previous = liveRegionSnapshots[box.id] else {
                // Record baseline on first sight so initial mount never chatters.
                liveRegionSnapshots[box.id] = current
                continue
            }
            guard current != previous else { continue }
            liveRegionSnapshots[box.id] = current
            if !current.isEmpty {
                postLiveRegionAnnouncement(current, priority: mode.accessibilityLevel)
            }
        }
    }
}

// MARK: Suggestions under a text field (craft#623)

/// One row of a `TextInput`'s `suggestions`: `{ id, title, subtitle?, icon? }`. A number id is read as its text.
struct CraftSuggestion: Equatable {
    let id: String, title: String, subtitle: String?, icon: String?
    static func parse(_ raw: Any?) -> [CraftSuggestion]? {
        guard let list = raw as? [Any] else { return nil }
        return list.compactMap { item in
            guard let item = item as? [String: Any], let title = item["title"] as? String else { return nil }
            let id: String
            if let text = item["id"] as? String { id = text } else if let number = item["id"] as? NSNumber { id = number.stringValue } else { return nil }
            return CraftSuggestion(id: id, title: title, subtitle: (item["subtitle"] as? String).flatMap { $0.isEmpty ? nil : $0 }, icon: item["icon"] as? String)
        }
    }
}

/// The list's window: it never takes the keyboard, so typing stays in the field while the list shows.
final class CraftMacSuggestionsPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A table that answers the first click in a window that is not key (the list's never is).
final class CraftMacSuggestionsTable: NSTableView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The list a `TextInput` with `suggestions` shows under itself, in a child window of the field's so it
/// overlaps whatever is below and moves with the window. Arrow keys move the highlight, Return picks it
/// and Escape closes the list, all from the field, which keeps focus. The list follows the field when the
/// window resizes or a scroll view around it scrolls, sits above it when there is no room below, and is as
/// tall as its rows up to `suggestionsMaxHeight` (320 by default).
final class CraftMacSuggestions: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var box: CraftMacBox?
    weak var field: NSTextField?
    let panel: CraftMacSuggestionsPanel
    let table = CraftMacSuggestionsTable()
    private let scroll = NSScrollView()
    private let surface = NSVisualEffectView()
    private(set) var rows: [CraftSuggestion] = []
    private(set) var loading = false
    private(set) var emptyText: String?
    private(set) var highlighted = -1
    /// Closed by Escape, a pick or leaving the field; the next edit opens it again.
    private(set) var dismissed = false
    private var maxHeight: CGFloat = 320
    private var observed: [NSObjectProtocol] = []
    /// The clip views and window watched, so a field that moved into another scroll view is watched there.
    private var watchedChain: [ObjectIdentifier] = []
    private var announcedCount: Int?
    static let gap: CGFloat = 4, inset: CGFloat = 5

    init(box: CraftMacBox) {
        self.box = box
        panel = CraftMacSuggestionsPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        super.init()
        panel.isReleasedWhenClosed = false; panel.hasShadow = true; panel.backgroundColor = .clear; panel.isOpaque = false
        panel.becomesKeyOnlyIfNeeded = true; panel.hidesOnDeactivate = true; panel.animationBehavior = .utilityWindow
        surface.material = .menu; surface.state = .active; surface.blendingMode = .behindWindow
        surface.wantsLayer = true; surface.layer?.cornerRadius = 8; surface.layer?.masksToBounds = true
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("suggestion")); column.resizingMask = .autoresizingMask
        table.addTableColumn(column); table.headerView = nil; table.backgroundColor = .clear
        table.style = .plain; table.intercellSpacing = .zero; table.selectionHighlightStyle = .regular
        table.refusesFirstResponder = true; table.allowsEmptySelection = true
        table.dataSource = self; table.delegate = self; table.target = self; table.action = #selector(clicked)
        table.setAccessibilityLabel("Suggestions"); table.setAccessibilityRole(.list)
        scroll.documentView = table; scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.borderType = .noBorder; scroll.contentInsets = NSEdgeInsets(top: Self.inset, left: 0, bottom: Self.inset, right: 0)
        surface.addSubview(scroll); panel.contentView = surface
    }

    /// Showing: suggestions, a loading row, or the empty text once something was typed, and not dismissed.
    var isShowing: Bool { panel.isVisible }
    private var wanted: Bool {
        guard !dismissed, let field, field.window != nil, field.currentEditor() != nil else { return false }
        return !rows.isEmpty || loading || (emptyText != nil && !field.stringValue.isEmpty)
    }
    /// Rows the table draws: the suggestions, else one status row (loading or the empty text).
    private var statusRow: String? {
        guard rows.isEmpty else { return nil }
        return loading ? "Searching…" : emptyText
    }

    func configure(field: NSTextField, props: [String: Any]) {
        self.field = field
        let next = CraftSuggestion.parse(props["suggestions"]) ?? []
        let keep = highlighted >= 0 && highlighted < rows.count ? rows[highlighted].id : nil
        let changed = next != rows
        rows = next
        loading = props["suggestionsLoading"] as? Bool == true
        emptyText = (props["suggestionsEmptyText"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        if let height = props["suggestionsMaxHeight"] as? NSNumber, height.doubleValue > 0 { maxHeight = CGFloat(height.doubleValue) }
        if changed {
            // The highlight stays on the same suggestion if it is still there.
            highlighted = keep.flatMap { id in rows.firstIndex { $0.id == id } } ?? -1
            table.reloadData()
            syncSelection()
        }
        field.setAccessibilitySharedFocusElements([table])
        refresh()
    }

    /// Something was typed: a list closed by Escape or a pick opens again for the new text.
    func edited() { dismissed = false; refresh() }

    /// Show, place or hide the list for the current state.
    func refresh() {
        guard wanted, let field, let window = field.window else { hide(); return }
        watch()
        place(field: field, window: window)
        if !panel.isVisible || panel.parent !== window {
            panel.parent?.removeChildWindow(panel)
            window.addChildWindow(panel, ordered: .above)
            panel.orderFront(nil)
        }
        announceCount()
    }

    private func rowHeight(_ row: Int) -> CGFloat {
        if row < rows.count, rows[row].subtitle != nil { return 38 }
        return 26
    }
    private var contentHeight: CGFloat {
        let count = rows.isEmpty ? (statusRow == nil ? 0 : 1) : rows.count
        return (0..<count).reduce(0) { $0 + rowHeight($1) } + Self.inset * 2
    }

    /// Under the field (above it when the screen has no room below), as wide as the field and no narrower than 220.
    private func place(field: NSTextField, window: NSWindow) {
        let anchor = window.convertToScreen(field.convert(field.bounds, to: nil))
        let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? .infinite
        let width = max(anchor.width, 220)
        var height = min(contentHeight, maxHeight)
        let below = anchor.minY - Self.gap - screen.minY, above = screen.maxY - anchor.maxY - Self.gap
        var y: CGFloat
        if height <= below || below >= above { height = min(height, max(below, 0)); y = anchor.minY - Self.gap - height }
        else { height = min(height, above); y = anchor.maxY + Self.gap }
        let x = min(max(anchor.minX, screen.minX), max(screen.minX, screen.maxX - width))
        let frame = CGRect(x: x, y: y, width: width, height: height).integral
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        surface.frame = CGRect(origin: .zero, size: frame.size); scroll.frame = surface.bounds
        table.tableColumns.first?.width = frame.width
    }

    func hide() {
        guard panel.isVisible || panel.parent != nil else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        announcedCount = nil
    }

    /// The field's window resizing or moving, and any scroll view around the field scrolling, move the list.
    /// Delivered as they are posted (no queue), so the list moves in the same frame as the content.
    private func watch() {
        guard let field, let window = field.window else { return }
        var clips: [NSClipView] = []
        var view: NSView? = field.superview
        while let current = view { if let clip = current as? NSClipView { clips.append(clip) }; view = current.superview }
        let chain = clips.map(ObjectIdentifier.init) + [ObjectIdentifier(window)]
        guard chain != watchedChain else { return }
        unwatch()
        watchedChain = chain
        let center = NotificationCenter.default
        for clip in clips {
            clip.postsBoundsChangedNotifications = true
            observed.append(center.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: nil) { [weak self] _ in self?.followField() })
        }
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
            observed.append(center.addObserver(forName: name, object: window, queue: nil) { [weak self] _ in self?.followField() })
        }
    }
    private func unwatch() {
        observed.forEach(NotificationCenter.default.removeObserver)
        observed.removeAll()
        watchedChain = []
    }

    /// Keep up with the field, and close the list when the field scrolled out of sight.
    func followField() {
        guard let field, !dismissed, field.currentEditor() != nil else { return }
        if field.visibleRect.height < field.bounds.height / 2 { hide(); return }
        refresh()
    }

    /// A command from the field. Returns whether the list handled it; the field's own behaviour runs otherwise.
    func handle(_ command: Selector) -> Bool {
        guard panel.isVisible else {
            // Down in a field whose list was closed opens it again, as a combo box does.
            if command == #selector(NSResponder.moveDown(_:)), dismissed, !rows.isEmpty { dismissed = false; refresh(); return panel.isVisible }
            return false
        }
        switch command {
        case #selector(NSResponder.moveDown(_:)): move(by: 1); return true
        case #selector(NSResponder.moveUp(_:)): move(by: -1); return true
        case #selector(NSResponder.cancelOperation(_:)): dismiss(); return true
        case #selector(NSResponder.insertNewline(_:)):
            guard highlighted >= 0 else { return false } // Nothing highlighted: Return submits the field as usual.
            select(highlighted); return true
        default: return false
        }
    }

    /// Down from the last row and up from the first wrap through "no highlight", where the field's own text stands.
    func move(by step: Int) {
        guard !rows.isEmpty else { return }
        var next = highlighted + step
        if next >= rows.count { next = -1 } else if next < -1 { next = rows.count - 1 }
        highlighted = next
        syncSelection()
        if highlighted >= 0 {
            table.scrollRowToVisible(highlighted)
            let row = rows[highlighted]
            box?.fire("onSuggestionHighlight", ["id": row.id, "index": highlighted, "nativeEvent": ["id": row.id, "index": highlighted]])
            announce([row.title, row.subtitle].compactMap { $0 }.joined(separator: ", ") + ", \(highlighted + 1) of \(rows.count)")
        }
    }

    func select(_ index: Int) {
        guard index >= 0, index < rows.count else { return }
        let row = rows[index]
        dismissed = true; highlighted = -1; syncSelection(); hide()
        box?.fire("onSuggestionSelect", ["id": row.id, "index": index, "title": row.title, "nativeEvent": ["id": row.id, "index": index]])
    }

    /// Escape, or leaving the field.
    func dismiss() {
        let was = panel.isVisible
        dismissed = true; highlighted = -1; syncSelection(); hide()
        if was { box?.fire("onSuggestionsDismiss", ["nativeEvent": [:]]) }
    }

    func close() {
        unwatch()
        hide()
        field?.setAccessibilitySharedFocusElements(nil)
    }

    deinit { close() }

    private func syncSelection() {
        if highlighted >= 0 { table.selectRowIndexes(IndexSet(integer: highlighted), byExtendingSelection: false) }
        else { table.deselectAll(nil) }
    }

    @objc private func clicked() {
        let row = table.clickedRow
        if row >= 0, row < rows.count { select(row) }
    }

    private func announceCount() {
        let count = rows.count
        guard announcedCount != count, !loading || count > 0 else { return }
        announcedCount = count
        announce(count == 0 ? (emptyText ?? "No suggestions") : count == 1 ? "1 suggestion" : "\(count) suggestions")
    }
    private func announce(_ text: String) {
        guard let field else { return }
        NSAccessibility.post(element: field, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: Table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.isEmpty ? (statusRow == nil ? 0 : 1) : rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rowHeight(row) }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { row < rows.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        guard row < rows.count else {
            let status = NSTextField(labelWithString: statusRow ?? ""); status.textColor = .secondaryLabelColor; status.font = .systemFont(ofSize: 13)
            status.frame = CGRect(x: 12, y: 4, width: max(0, (tableColumn?.width ?? 220) - 24), height: 18); status.autoresizingMask = [.width]
            cell.addSubview(status); cell.textField = status
            return cell
        }
        let item = rows[row]
        var x: CGFloat = 12
        let height = rowHeight(row), width = tableColumn?.width ?? 220
        if let icon = item.icon, let image = CraftMacSymbols.image(icon, description: nil) {
            let view = NSImageView(image: image); view.contentTintColor = .secondaryLabelColor
            view.frame = CGRect(x: x, y: (height - 16) / 2, width: 16, height: 16); cell.addSubview(view); cell.imageView = view
            x += 24
        }
        let title = NSTextField(labelWithString: item.title); title.font = .systemFont(ofSize: 13); title.lineBreakMode = .byTruncatingTail
        title.autoresizingMask = [.width]
        if let subtitle = item.subtitle {
            title.frame = CGRect(x: x, y: 19, width: max(0, width - x - 12), height: 17)
            let detail = NSTextField(labelWithString: subtitle); detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
            detail.lineBreakMode = .byTruncatingTail; detail.autoresizingMask = [.width]
            detail.frame = CGRect(x: x, y: 3, width: max(0, width - x - 12), height: 15); cell.addSubview(detail)
            cell.setAccessibilityLabel("\(item.title), \(subtitle)")
        } else {
            title.frame = CGRect(x: x, y: 4, width: max(0, width - x - 12), height: 17)
            cell.setAccessibilityLabel(item.title)
        }
        cell.addSubview(title); cell.textField = title
        return cell
    }
}

/// The screen's RenderSurfaces by their `surface` name, shared between the
/// AppKit main thread and the screen's ZigJS thread (#578).
final class CraftMacRenderSurfaces {
    private let lock = NSLock()
    private var byName: [String: CraftMacRenderSurfaceView] = [:]

    func view(_ name: String) -> CraftMacRenderSurfaceView? {
        lock.lock(); defer { lock.unlock() }
        return byName[name]
    }

    func register(_ name: String, _ view: CraftMacRenderSurfaceView) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let holder = byName[name], holder !== view { return false }
        byName[name] = view
        return true
    }

    func unregister(_ name: String, _ view: CraftMacRenderSurfaceView) {
        lock.lock(); if byName[name] === view { byName.removeValue(forKey: name) }; lock.unlock()
    }
}

/// Native AppKit framebuffer surface for `<RenderSurface>` on macOS (#578).
/// Accepts `width × height` 0xAARRGGBB Uint32 frames (little-endian BGRA in memory)
/// from `craft.renderSurface.present` / `presentRegion` and composites directly
/// onto its Core Animation layer with nearest or linear filtering.
final class CraftMacRenderSurfaceView: NSView {
    static let maximumSide = 8192
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    struct Frame { let words: Data; let width: Int; let height: Int }

    override var isFlipped: Bool { true }
    weak var box: CraftMacBox?
    private(set) var name = ""
    private var opaqueSurface = true
    private var linearFilter = false {
        didSet {
            guard linearFilter != oldValue else { return }
            applyLayerFilter()
        }
    }
    private var events: [String: String] = [:]
    private weak var registry: CraftMacRenderSurfaces?
    private var holdsName = false

    private let lock = NSLock()
    private var presentable = false
    private var pending: Frame?
    private var drawScheduled = false
    private var shown: Frame?
    private var reportedReady = false
    private var reportedMetrics: [String: Any]?
    private var destroyed = false
    private(set) var drawnFrames = 0

    // Pointer / gesture tracking for macOS mouse & trackpad input.
    private var downPoint: CGPoint?
    private var lastDragPoint: CGPoint?
    private var lastDragTime: TimeInterval = 0
    private var panning = false
    private var longPressed = false
    private var longPressWork: DispatchWorkItem?
    private var pinchScale: Double = 1.0

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.isOpaque = true
        applyLayerFilter()
    }

    required init?(coder: NSCoder) { fatalError("RenderSurface is created from STX") }

    private func applyLayerFilter() {
        let filter: CALayerContentsFilter = linearFilter ? .linear : .nearest
        layer?.magnificationFilter = filter
        layer?.minificationFilter = filter
    }

    private func fire(_ event: String, _ payload: [String: Any] = [:]) {
        guard !destroyed, let handler = events[event], !handler.isEmpty else { return }
        box?.fireHandler(handler, payload)
    }

    func configure(props: [String: Any], events: [String: String]) {
        self.events = events
        let nextName = (props["surface"] as? String) ?? (props["name"] as? String) ?? ""
        let nextOpaque: Bool
        if let flag = props["opaque"] as? Bool { nextOpaque = flag }
        else if let text = props["opaque"] as? String { nextOpaque = text.lowercased() != "false" }
        else { nextOpaque = true }
        let nextLinear = (props["linear"] as? Bool) == true || (props["filter"] as? String)?.lowercased() == "linear"

        let targetRegistry = box?.renderer?.renderSurfaces
        if nextName != name || targetRegistry !== registry {
            if holdsName { registry?.unregister(name, self) }
            name = nextName
            registry = targetRegistry
            holdsName = !nextName.isEmpty && (targetRegistry?.register(nextName, self) ?? false)
            if !holdsName {
                setPresentable(false)
                if !nextName.isEmpty {
                    fire("onError", ["code": "DUPLICATE", "message": "Another RenderSurface on this screen is already named \(nextName)"])
                }
            } else if reportedMetrics != nil {
                setPresentable(true)
            }
        }
        opaqueSurface = nextOpaque
        layer?.isOpaque = nextOpaque
        linearFilter = nextLinear
        updateMetrics()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateMetrics()
        if window != nil { redrawShown() }
    }

    override func layout() {
        super.layout()
        updateMetrics()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateMetrics()
    }

    private func setPresentable(_ value: Bool) {
        lock.lock(); presentable = value; lock.unlock()
    }

    private func updateMetrics() {
        guard !destroyed else { return }
        let scale = Double(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        let pixelWidth = min(Self.maximumSide, Int((bounds.width * scale).rounded(.up)))
        let pixelHeight = min(Self.maximumSide, Int((bounds.height * scale).rounded(.up)))
        guard window != nil, pixelWidth > 0, pixelHeight > 0 else { return }
        layer?.contentsScale = CGFloat(scale)
        let metrics: [String: Any] = [
            "width": Double(bounds.width),
            "height": Double(bounds.height),
            "scale": scale,
            "pixelWidth": pixelWidth,
            "pixelHeight": pixelHeight,
        ]
        if let reported = reportedMetrics, NSDictionary(dictionary: reported).isEqual(to: metrics) { return }
        reportedMetrics = metrics
        let first = !reportedReady
        reportedReady = true
        setPresentable(holdsName)
        fire(first ? "onReady" : "onResize", metrics)
        redrawShown()
    }

    /// Thread-safe frame submission from the script thread.
    func submit(_ frame: Frame) -> Bool {
        lock.lock()
        guard presentable else { lock.unlock(); return false }
        pending = frame
        let shouldSchedule = !drawScheduled
        if shouldSchedule { drawScheduled = true }
        lock.unlock()
        if shouldSchedule {
            DispatchQueue.main.async { [weak self] in self?.drawPending() }
        }
        return true
    }

    /// Thread-safe dirty-rectangle submission from the script thread.
    func submitRegion(_ region: Data, x: Int, y: Int, width: Int, height: Int) -> Bool {
        lock.lock()
        guard presentable else { lock.unlock(); return false }
        guard let base = pending ?? shown else { lock.unlock(); return false }
        let frameW = base.width, frameH = base.height
        guard x >= 0, y >= 0, width > 0, height > 0, x + width <= frameW, y + height <= frameH else {
            lock.unlock(); return false
        }
        var updated = base.words
        updated.withUnsafeMutableBytes { dstRaw in
            region.withUnsafeBytes { srcRaw in
                guard let dst = dstRaw.baseAddress?.assumingMemoryBound(to: UInt32.self),
                      let src = srcRaw.baseAddress?.assumingMemoryBound(to: UInt32.self) else { return }
                for row in 0..<height {
                    let dstOffset = (y + row) * frameW + x
                    let srcOffset = row * width
                    dst.advanced(by: dstOffset).update(from: src.advanced(by: srcOffset), count: width)
                }
            }
        }
        pending = Frame(words: updated, width: frameW, height: frameH)
        let shouldSchedule = !drawScheduled
        if shouldSchedule { drawScheduled = true }
        lock.unlock()
        if shouldSchedule {
            DispatchQueue.main.async { [weak self] in self?.drawPending() }
        }
        return true
    }

    private func drawPending() {
        lock.lock()
        let next = pending
        pending = nil
        drawScheduled = false
        lock.unlock()
        guard !destroyed, let frame = next else { return }
        shown = frame
        render(frame)
    }

    private func redrawShown() {
        guard !destroyed, let frame = shown else { return }
        render(frame)
    }

    private func render(_ frame: Frame) {
        let bytesPerRow = frame.width * 4
        guard frame.words.count >= bytesPerRow * frame.height else { return }
        guard let provider = CGDataProvider(data: frame.words as CFData) else { return }
        let alphaInfo: CGImageAlphaInfo = opaqueSurface ? .noneSkipFirst : .premultipliedFirst
        let bitmapInfo = CGBitmapInfo(rawValue: alphaInfo.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let image = CGImage(
            width: frame.width,
            height: frame.height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: Self.colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: linearFilter,
            intent: .defaultIntent
        ) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = image
        CATransaction.commit()
        drawnFrames += 1
    }

    private func surfacePointPayload(_ point: CGPoint) -> [String: Any] {
        let scale = Double(window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
        let w = max(1.0, Double(bounds.width))
        let h = max(1.0, Double(bounds.height))
        let x = Double(point.x)
        let y = Double(point.y)
        return [
            "x": x,
            "y": y,
            "nx": x / w,
            "ny": y / h,
            "pixelX": x * scale,
            "pixelY": y * scale,
            "width": Double(bounds.width),
            "height": Double(bounds.height),
            "scale": scale,
        ]
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        downPoint = point
        lastDragPoint = point
        lastDragTime = event.timestamp
        panning = false
        longPressed = false
        longPressWork?.cancel()
        if events["onLongPress"] != nil {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.destroyed, !self.panning, let origin = self.downPoint else { return }
                self.longPressed = true
                var payload = self.surfacePointPayload(origin)
                payload["phase"] = "began"
                self.fire("onLongPress", payload)
            }
            longPressWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin = downPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        let tx = Double(point.x - origin.x)
        let ty = Double(point.y - origin.y)
        if !panning && hypot(tx, ty) < 3.0 { return }
        let wasPanning = panning
        if !wasPanning {
            longPressWork?.cancel()
            longPressWork = nil
            panning = true
        }
        let prev = lastDragPoint ?? origin
        let dx = Double(point.x - prev.x)
        let dy = Double(point.y - prev.y)
        let dt = max(0.001, event.timestamp - lastDragTime)
        lastDragPoint = point
        lastDragTime = event.timestamp
        var payload = surfacePointPayload(point)
        payload["dx"] = dx
        payload["dy"] = dy
        payload["tx"] = tx
        payload["ty"] = ty
        payload["vx"] = dx / dt
        payload["vy"] = dy / dt
        payload["phase"] = wasPanning ? "changed" : "began"
        fire("onPan", payload)
    }

    override func mouseUp(with event: NSEvent) {
        longPressWork?.cancel()
        longPressWork = nil
        let point = convert(event.locationInWindow, from: nil)
        defer {
            downPoint = nil
            lastDragPoint = nil
            panning = false
            longPressed = false
        }
        if panning, let origin = downPoint {
            var payload = surfacePointPayload(point)
            payload["dx"] = 0.0
            payload["dy"] = 0.0
            payload["tx"] = Double(point.x - origin.x)
            payload["ty"] = Double(point.y - origin.y)
            payload["vx"] = 0.0
            payload["vy"] = 0.0
            payload["phase"] = "ended"
            fire("onPan", payload)
            return
        }
        if longPressed {
            var payload = surfacePointPayload(point)
            payload["phase"] = "ended"
            fire("onLongPress", payload)
            return
        }
        let payload = surfacePointPayload(point)
        if event.clickCount >= 2, events["onDoubleTap"] != nil {
            fire("onDoubleTap", payload)
        } else {
            fire("onTap", payload)
            fire("onPress", payload)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        var payload = surfacePointPayload(point)
        payload["phase"] = "began"
        fire("onLongPress", payload)
    }

    override func magnify(with event: NSEvent) {
        guard events["onPinch"] != nil else { super.magnify(with: event); return }
        let point = convert(event.locationInWindow, from: nil)
        let deltaScale = max(0.01, 1.0 + Double(event.magnification))
        if event.phase == .began { pinchScale = 1.0 }
        pinchScale = max(0.01, pinchScale * deltaScale)
        var payload = surfacePointPayload(point)
        payload["pinchScale"] = pinchScale
        payload["deltaScale"] = deltaScale
        payload["velocity"] = 0.0
        payload["phase"] = event.phase == .began ? "began" : (event.phase == .ended || event.phase == .cancelled ? "ended" : "changed")
        fire("onPinch", payload)
        if event.phase == .ended || event.phase == .cancelled { pinchScale = 1.0 }
    }

    override func scrollWheel(with event: NSEvent) {
        guard events["onPinch"] != nil, abs(event.scrollingDeltaY) > 0.1 else { super.scrollWheel(with: event); return }
        let point = convert(event.locationInWindow, from: nil)
        let clamped = max(-24.0, min(24.0, Double(event.scrollingDeltaY)))
        let deltaScale = exp(clamped * 0.012)
        var payload = surfacePointPayload(point)
        payload["pinchScale"] = deltaScale
        payload["deltaScale"] = deltaScale
        payload["velocity"] = Double(event.scrollingDeltaY)
        payload["phase"] = "changed"
        fire("onPinch", payload)
    }

    func teardown() {
        guard !destroyed else { return }
        destroyed = true
        longPressWork?.cancel()
        longPressWork = nil
        setPresentable(false)
        if holdsName {
            registry?.unregister(name, self)
            holdsName = false
        }
        registry = nil
        shown = nil
        layer?.contents = nil
    }

    deinit { teardown() }
}
