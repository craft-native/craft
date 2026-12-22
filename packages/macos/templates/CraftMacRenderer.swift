import AppKit
import SwiftUI
#if CRAFT_MEDIA
import AVKit
#endif
import Darwin
import ImageIO

enum CraftMacImageCache {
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
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize),
        ]
        let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
            ?? CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        guard let cgImage else { return nil }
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
        if let number = value as? NSNumber, !(value is Bool) {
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
    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        layoutBoxes(in: bounds.size)
    }
    func layoutBoxes(in size: CGSize) {
        // AppKit can lay out this inner flow after its owning box. Component
        // scopes must preserve the root's allocation on that later pass too.
        if componentScope, boxes.count == 1, boxes[0].kind != "Modal", boxes[0].superview === self {
            boxes[0].frame = CGRect(origin: .zero, size: size)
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
                    box.frame = rects[index]
                }
                for box in boxes where !box.isHidden && box.kind != "Modal" && box.layoutStyle["position"] as? String == "absolute" {
                    let measured = box.measure(width: size.width)
                    let leading = dimension(box.layoutStyle["left"], base: size.width), trailing = dimension(box.layoutStyle["right"], base: size.width)
                    let above = dimension(box.layoutStyle["top"], base: size.height), below = dimension(box.layoutStyle["bottom"], base: size.height)
                    let width = dimension(box.layoutStyle["width"], base: size.width) ?? (leading != nil && trailing != nil ? max(0, size.width - leading! - trailing!) : measured.width)
                    let height = dimension(box.layoutStyle["height"], base: size.height) ?? (above != nil && below != nil ? max(0, size.height - above! - below!) : measured.height)
                    box.frame = CGRect(x: (leading ?? (trailing.map { size.width - $0 - width } ?? 0)), y: (above ?? (below.map { size.height - $0 - height } ?? 0)), width: width, height: height)
                }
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
        let items = visible.enumerated().map { index, box -> CraftMacFlex.Item in
            let main = horizontal ? sizes[index].width : sizes[index].height
            let layout = box.layoutStyle
            let grow = number(layout["flexGrow"]) ?? number(layout["flex"]) ?? 0
            let basis = dimension(layout["flexBasis"], base: horizontal ? inner.width : inner.height) ?? (number(layout["flex"]) != nil ? 0 : main)
            let shrink = number(layout["flexShrink"]) ?? (grow > 0 ? 1 : 0)
            let minimum = dimension(layout[horizontal ? "minWidth" : "minHeight"], base: horizontal ? inner.width : inner.height)
            let maximum = dimension(layout[horizontal ? "maxWidth" : "maxHeight"], base: horizontal ? inner.width : inner.height)
            let margin = number(layout["margin"]) ?? 0
            let start = number(layout[horizontal ? "marginLeft" : "marginTop"]) ?? number(layout[horizontal ? "marginHorizontal" : "marginVertical"]) ?? margin
            let end = number(layout[horizontal ? "marginRight" : "marginBottom"]) ?? number(layout[horizontal ? "marginHorizontal" : "marginVertical"]) ?? margin
            return .init(basis: Float(basis), grow: Float(grow), shrink: Float(shrink), min: minimum.map(Float.init) ?? .nan, max: maximum.map(Float.init) ?? .nan, start: Float(start), end: Float(end))
        }
        let frames = CraftMacFlex.layout(items, available: horizontal ? inner.width : inner.height, gap: gap, justify: style["justifyContent"] as? String ?? "flex-start")
        for (index, box) in visible.enumerated() {
            let margins = crossMargins(box)
            let crossAvailable = max(0, (horizontal ? inner.height : inner.width) - margins.start - margins.end)
            let crossExplicit = dimension(box.layoutStyle[horizontal ? "height" : "width"], base: crossAvailable)
            let alignment = box.layoutStyle["alignSelf"] as? String ?? style["alignItems"] as? String ?? "stretch"
            let measured = horizontal ? box.measure(width: frames[index].0, stretch: true) : sizes[index]
            let cross = min(crossAvailable, crossExplicit ?? (alignment == "stretch" ? crossAvailable : (horizontal ? measured.height : measured.width)))
            let offset = margins.start + (alignment == "center" ? (crossAvailable - cross) / 2 : alignment == "flex-end" ? crossAvailable - cross : 0)
            // No layout pass of its own: a child whose size changed is marked for layout, and AppKit lays it out
            // after this one returns, in the same pass. Asking here walked its subtree again for every ancestor.
            box.frame = horizontal ? CGRect(x: left + frames[index].1, y: top + offset, width: frames[index].0, height: cross)
                : CGRect(x: left + offset, y: top + frames[index].1, width: cross, height: frames[index].0)
        }
        for box in boxes where !box.isHidden && box.kind != "Modal" && box.layoutStyle["position"] as? String == "absolute" {
            let measured = box.measure(width: size.width)
            let leading = dimension(box.layoutStyle["left"], base: size.width), trailing = dimension(box.layoutStyle["right"], base: size.width)
            let above = dimension(box.layoutStyle["top"], base: size.height), below = dimension(box.layoutStyle["bottom"], base: size.height)
            let width = dimension(box.layoutStyle["width"], base: size.width) ?? (leading != nil && trailing != nil ? max(0, size.width - leading! - trailing!) : measured.width)
            let height = dimension(box.layoutStyle["height"], base: size.height) ?? (above != nil && below != nil ? max(0, size.height - above! - below!) : measured.height)
            box.frame = CGRect(x: (leading ?? (trailing.map { size.width - $0 - width } ?? 0)), y: (above ?? (below.map { size.height - $0 - height } ?? 0)), width: width, height: height)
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
        if style["flexDirection"] as? String == "row" {
            let items = visible.enumerated().map { index, box -> CraftMacFlex.Item in
                let layout = box.layoutStyle
                let grow = number(layout["flexGrow"]) ?? number(layout["flex"]) ?? 0
                let basis = dimension(layout["flexBasis"], base: available) ?? (number(layout["flex"]) != nil ? 0 : sizes[index].width)
                return .init(basis: Float(basis), grow: Float(grow), shrink: Float(number(layout["flexShrink"]) ?? (grow > 0 ? 1 : 0)), min: dimension(layout["minWidth"], base: available).map(Float.init) ?? .nan, max: dimension(layout["maxWidth"], base: available).map(Float.init) ?? .nan, start: 0, end: 0)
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

func number(_ value: Any?) -> CGFloat? { (value as? NSNumber).map { CGFloat(truncating: $0) } }
func dimension(_ value: Any?, base: CGFloat) -> CGFloat? {
    if let number = number(value), number.isFinite { return max(0, number) }
    if let text = value as? String, text.hasSuffix("%"), let percent = Double(text.dropLast()), percent.isFinite { return max(0, base * CGFloat(percent) / 100) }
    return nil
}
func nativeText(_ node: [String: Any]) -> String {
    (node["children"] as? [Any] ?? []).map { child -> String in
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

final class CraftMacBox: NSView, NSTextFieldDelegate, NSTextViewDelegate, NSDraggingSource {
    let id: String
    let kind: String
    weak var renderer: CraftMacRenderer?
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
    var configuredOnce = false
    /// Drag and drop: where a press started (a drag begins 3pt away), and the last position reported to a drop target.
    static let dragType = NSPasteboard.PasteboardType("org.craft-native.drag")
    var downPoint: NSPoint?
    var lastDropPosition = ""
    var acceptsDrops = false
    var wantedFocus = false
    /// The list under a single-line `TextInput` with `suggestions` (craft#623); nil for every other field.
    var suggestions: CraftMacSuggestions?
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
    private var isPressable: Bool { ["Pressable", "TouchableOpacity", "TouchableHighlight"].contains(kind) }
    private var isPressDisabled: Bool {
        props["disabled"] as? Bool == true || (props["accessibilityState"] as? [String: Any])?["disabled"] as? Bool == true
    }
    override var acceptsFirstResponder: Bool { isPressable && isAccessibilityElement() && !isPressDisabled }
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
        if isPressable { updatePressFocus(pointer: NSApp.currentEvent?.type == .leftMouseDown) }
        return super.becomeFirstResponder()
    }
    override var focusRingMaskBounds: NSRect { isPressable ? bounds : super.focusRingMaskBounds }
    override func drawFocusRingMask() {
        guard isPressable else { return super.drawFocusRingMask() }
        let radius = layer?.cornerRadius ?? 0
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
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
            let button = NSButton(frame: .zero)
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
        props = node["props"] as? [String: Any] ?? [:]
        // A fixed-color surface can differ from the window. Let AppKit propagate
        // its appearance to descendants, including menus and field editors.
        let scheme = props["appearance"] as? String
        let overrideName: NSAppearance.Name? = scheme == "dark" ? .darkAqua : scheme == "light" ? .aqua : nil
        if appearance?.name != overrideName { appearance = overrideName.flatMap { NSAppearance(named: $0) } }
        flow?.componentScope = props["data-stx-component-wrapper"] != nil
        style = node["style"] as? [String: Any] ?? [:]
        events = node["events"] as? [String: String] ?? [:]
        isHidden = style["display"] as? String == "none" || props["hidden"] as? Bool == true
        layer?.cornerRadius = number(style["borderRadius"]) ?? 0
        layer?.borderWidth = number(style["borderWidth"]) ?? 0
        // AppKit views may draw their entire visibleRect, which can extend
        // through adjacent panes on newer macOS releases. Native controls
        // stay inside their authored boxes unless overflow is explicit.
        clipsToBounds = style["overflow"] as? String != "visible"
        if let container = control as? CraftMacFlow { container.clipsToBounds = clipsToBounds }
        layer?.masksToBounds = clipsToBounds || (number(style["borderRadius"]) ?? 0) > 0
        let legacyShadow = style["boxShadow"] == nil ? (number(style["shadowOpacity"]) ?? 0) : 0
        let hasStack = [style, style["hoverStyle"] as? [String: Any], style["pressStyle"] as? [String: Any]].contains {
            ($0?["boxShadow"] as? [[String: Any]])?.isEmpty == false
        }
        if legacyShadow > 0 || hasStack {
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
        if isPressable {
            // The box handles presses. Expose a named action without replacing its styled children.
            let namedAction = events["onPress"] != nil && label?.isEmpty == false && props["accessibilityHidden"] as? Bool != true
            setAccessibilityElement(namedAction)
            setAccessibilityIdentifier(namedAction ? identifier : nil)
            setAccessibilityRole(namedAction ? (props["accessibilityRole"] as? String == "link" ? .link : .button) : nil)
            setAccessibilityLabel(namedAction ? label : nil)
            setAccessibilityEnabled(!isPressDisabled)
            updatePressFocus(pointer: pointerFocus)
            control?.setAccessibilityIdentifier(namedAction ? nil : identifier)
        } else { control?.setAccessibilityIdentifier(identifier) }
        if let label { control?.setAccessibilityLabel(label) }
        let tooltip = props["tooltip"] as? String ?? props["title"] as? String
        self.toolTip = tooltip
        control?.toolTip = tooltip
        let size: NSControl.ControlSize
        switch props["controlSize"] as? String {
        case "mini": size = .mini
        case "small": size = .small
        case "large": size = .large
        default: size = .regular
        }
        if kind != "Text", let native = control as? NSControl, native.controlSize != size { native.controlSize = size }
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
        if let text = control as? NSTextField, kind == "Text" {
            text.stringValue = props["text"] as? String ?? nativeText(node)
            text.font = font; text.textColor = CraftMacColor.parse(style["color"])
            if let line = style["textDecorationLine"] as? String, line == "line-through" || line == "underline" {
                let attributed = NSMutableAttributedString(string: text.stringValue, attributes: [.font: font, .foregroundColor: CraftMacColor.parse(style["color"]), line == "underline" ? .underlineStyle : .strikethroughStyle: NSUnderlineStyle.single.rawValue])
                text.attributedStringValue = attributed
            }
            text.alignment = style["textAlign"] as? String == "center" ? .center : style["textAlign"] as? String == "right" ? .right : .left
            text.maximumNumberOfLines = (props["numberOfLines"] as? NSNumber)?.intValue ?? 0
            text.lineBreakMode = text.maximumNumberOfLines == 1 ? .byTruncatingTail : .byWordWrapping
        }
        if let toggle = control as? NSSwitch {
            toggle.state = (props["value"] as? Bool ?? props["checked"] as? Bool ?? false) ? .on : .off
            toggle.isEnabled = props["disabled"] as? Bool != true
            if let label { toggle.setAccessibilityLabel(label) }
        }
        if let button = control as? NSButton, !(button is NSPopUpButton) {
            let title = props["title"] as? String ?? nativeText(node)
            button.title = props["iconOnly"] as? Bool == true ? "" : title
            button.setAccessibilityLabel(label?.isEmpty == false ? label : title)
            button.font = font
            button.alignment = style["textAlign"] as? String == "left" ? .left : style["textAlign"] as? String == "right" ? .right : .center
            button.isEnabled = props["disabled"] as? Bool != true
            if kind == "Switch" || kind == "Checkbox" { button.state = (props["value"] as? Bool ?? props["checked"] as? Bool ?? false) ? .on : .off }
            if kind != "Checkbox" {
                button.bezelStyle = props["variant"] as? String == "toolbar" ? .texturedRounded : .rounded
                button.isBordered = !["toolbar", "ghost"].contains(props["variant"] as? String ?? "")
            }
            let primary = props["variant"] as? String == "primary"
            updateButtonTint()
            if let symbol = props["symbol"] as? String { button.image = CraftMacSymbols.image(symbol, description: button.title); button.imagePosition = button.title.isEmpty ? .imageOnly : .imageLeading }
            if button.image != nil { button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: number(style["fontSize"]) ?? 16, weight: .regular) }
            button.bezelColor = primary && button.isEnabled ? .controlAccentColor : nil
            if props["variant"] as? String == "danger" { button.contentTintColor = .systemRed }
        }
        if kind == "TextInput" {
            configureInput(font: font)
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
            let rawOptions = props["options"] as? [[String: Any]] ?? (node["children"] as? [[String: Any]] ?? []).map { child in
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
            if let value = props["value"] ?? props["selectedValue"], let index = new.firstIndex(of: String(describing: value)) { picker.selectItem(at: index) }
            picker.isEnabled = props["disabled"] as? Bool != true
        }
        if let image = control as? NSImageView {
            if kind == "Icon" { image.image = CraftMacSymbols.image(props["symbol"] as? String ?? props["name"] as? String ?? "questionmark", description: label); image.contentTintColor = CraftMacColor.parse(style["color"]) }
            else { configureImage(image) }
        }
        #if CRAFT_MEDIA
        if let video = control as? AVPlayerView, let source = (props["source"] as? String ?? props["src"] as? String), source != imageSource {
            imageSource = source
            if let url = renderer?.runtime.network.request(["url": source])?.url {
                video.player = AVPlayer(url: url); video.controlsStyle = .inline
                if props["autoplay"] as? Bool == true { video.player?.play() }
            }
        }
        #endif
        if let sidebar = control as? CraftMacSidebar { sidebar.configure(props) }
        if let split = control as? CraftMacSplit { split.configure(props) }
        if let segments = control as? NSSegmentedControl { configureSegments(segments, font: font) }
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
        updateTrackingAreas()
        applyAppearance(animated: configuredOnce)
        configuredOnce = true
        #if CRAFT_WEBKIT
        if let web = control as? CraftMacWebHost { web.show(props["tab"] as? String) }
        #endif
        if let scroll = control as? CraftMacScrollView {
            let horiz = isHorizontalScroll
            scroll.horizontalOnly = horiz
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
            } else if customBorder && !(field is NSSearchField) {
                // When the enclosing CraftMacBox draws its own rounded border, suppress AppKit's
                // rectangular bezel and focus ring so the input does not render double borders.
                field.isBordered = false
                field.drawsBackground = false
                field.focusRingType = .none
            }
            if !field.isBordered, !(field is NSSearchField) {
                field.cell?.usesSingleLineMode = true
                field.cell?.isScrollable = true
            }
            field.setAccessibilityIdentifier(props["testID"] as? String ?? props["testId"] as? String ?? id)
        }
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
        imageSource = source; imageTask?.cancel(); imageTask = nil; applyImageContent(image, decoded: nil)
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
        guard let request = renderer?.runtime.network.request(["url": source]), let session = renderer?.runtime.network.session else { return }
        imageTask = session.dataTask(with: request) { [weak self, weak image] data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data,
                  !data.isEmpty,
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
        imageTask.map { renderer?.runtime.network.resume($0) }
    }

    /// `style` with the pointer's layers on top: `hoverStyle` while hovered, `pressStyle` while pressed.
    var appearanceStyle: [String: Any] {
        var look = style
        if hovering, let hover = style["hoverStyle"] as? [String: Any] { hover.forEach { look[$0.key] = $0.value } }
        if pressing, let press = style["pressStyle"] as? [String: Any] { press.forEach { look[$0.key] = $0.value } }
        return look
    }

    /// Background, border, opacity, gradient and text colour, eased over `transitionDuration` (ms) when it changes.
    // AppKit removes the accent bezel when a window resigns key. A fixed light
    // title would then disappear against the inactive light-mode button.
    func updateButtonTint() {
        guard let button = control as? NSButton, !(button is NSPopUpButton) else { return }
        let primary = props["variant"] as? String == "primary"
        let inactive = primary && (window?.isKeyWindow == false || !button.isEnabled)
        let tint = inactive ? NSColor.controlTextColor : CraftMacColor.parse(style["color"], fallback: primary ? .white : .controlAccentColor)
        button.contentTintColor = tint
        guard kind == "Button" || kind == "Link", !button.title.isEmpty, primary || style["color"] != nil else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = button.alignment
        paragraph.lineBreakMode = button.lineBreakMode
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [
            .font: button.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize), .foregroundColor: tint, .paragraphStyle: paragraph,
        ])
    }

    func applyAppearance(animated: Bool) {
        let look = appearanceStyle
        let duration = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? (number(style["transitionDuration"]) ?? 0) / 1000 : 0
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            ease("backgroundColor", to: CraftMacColor.parse(look["backgroundColor"], fallback: .clear).cgColor, duration)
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
        let opacity = number(look["opacity"]) ?? 1
        if duration > 0, abs(alphaValue - opacity) > 0.001 {
            NSAnimationContext.runAnimationGroup { context in context.duration = duration; animator().alphaValue = opacity }
        } else { alphaValue = opacity }
    }

    private func ease(_ key: String, to value: CGColor, _ duration: CFTimeInterval) {
        guard let layer else { return }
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

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        let tracksMove = events["onPointerMove"] != nil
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
        let pointer = pointerPayload(for: event)
        var hover = pointer; hover["hovered"] = true
        fire("onHoverChange", hover)
        if events["onPointerMove"] != nil { fire("onPointerMove", pointer) }
    }
    override func mouseMoved(with event: NSEvent) {
        guard hoverTracksMove, events["onPointerMove"] != nil else { super.mouseMoved(with: event); return }
        fire("onPointerMove", pointerPayload(for: event))
    }
    override func mouseExited(with event: NSEvent) {
        guard hovering || pressing else { return }
        let was = hovering
        hovering = false; pressing = false; applyAppearance(animated: true)
        if was { fire("onHoverChange", ["hovered": false]) }
    }

    // MARK: drag and drop
    // A `draggable` box starts a drag 3pt from where it was pressed, carrying `dragData` (and `dragURL`
    // for other apps). A box with `onDrop`/`onDragOver` hears drags pass over it as `before`/`after`
    // (or `inside`, with `dropInside`), with the data, links or files they carry.

    override func mouseDragged(with event: NSEvent) {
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
        // A drag consumes downPoint when its session begins. Only a release
        // inside the original row without a drag should activate that row.
        let pending = downPoint != nil
        downPoint = nil
        if props["draggable"] as? Bool == true, events["onPress"] != nil {
            if pending, !isPressDisabled, bounds.contains(convert(event.locationInWindow, from: nil)) { pressed() }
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
                if let drawn = text.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: fieldWidth, height: 1_000_000)).height { size.height = max(size.height, ceil(drawn)) }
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
                let natural = controlSize ?? control.intrinsicContentSize
                controlSize = natural
                size = natural; size.width = max(24, size.width); size.height = max(26, size.height)
            }
        }
        else if let flow { size = flow.fitting(width: limit, stretchChildren: false) }
        size.width = specifiedWidth ?? (flow != nil && stretch ? limit : min(limit, size.width))
        if let maximum = dimension(style["maxWidth"], base: width) { size.width = min(size.width, maximum) }
        // A naturally sized column can be narrower than its measurement limit.
        // Measure its wrapped children again at the width it will actually get.
        if let flow, !(control is NSScrollView), style["flexDirection"] as? String != "row" {
            size.height = flow.fitting(width: size.width).height
        }
        size.height = dimension(style["height"], base: 1000) ?? size.height
        size.width = max(size.width, dimension(style["minWidth"], base: width) ?? 0)
        size.height = max(size.height, dimension(style["minHeight"], base: 1000) ?? 0)
        if let maxHeight = dimension(style["maxHeight"], base: 1000) { size.height = min(size.height, maxHeight) }
        return size
    }
    override func layout() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        super.layout()
        let radius = min(number(style["borderRadius"]) ?? 0, min(bounds.width, bounds.height) / 2)
        // True pills and circles (`rounded-full`, where radius reaches half the short edge)
        // must use `.circular` on the layer, gradient, and inner clip; Core Animation's
        // `.continuous` squircle curve does not match a circular `CAGradientLayer` and
        // draws straight edge ticks along borders at `r = min(w, h) / 2`.
        let minEdge = min(bounds.width, bounds.height)
        let curve: CALayerCornerCurve = (minEdge > 0 && radius >= (minEdge / 2) - 0.5) ? .circular : .continuous
        layer?.cornerRadius = radius
        layer?.cornerCurve = curve
        if (kind == "Text" || (kind == "TextInput" && (control as? NSTextField).map { !($0 is NSSearchField) && !$0.isBordered } == true)), let text = control as? NSTextField {
            let padding = textPadding
            let contentWidth = max(0, bounds.width - padding.left - padding.right)
            let contentHeight = max(0, bounds.height - padding.top - padding.bottom)
            var y = padding.top
            var fieldHeight = contentHeight
            if contentWidth > 0, contentHeight > 0 {
                let singleLine = kind == "TextInput" || text.maximumNumberOfLines == 1
                let measureWidth = singleLine ? 1_000_000 : contentWidth
                if let drawn = text.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: measureWidth, height: 1_000_000)).height {
                    let tightHeight = min(contentHeight, ceil(drawn))
                    if tightHeight < contentHeight {
                        // Vertically center NSTextField inside its box so pills, badges, inputs, and
                        // single-line labels do not sit pinned to the top edge of AppKit's text cell.
                        y = padding.top + floor((contentHeight - tightHeight) / 2)
                        fieldHeight = tightHeight
                    }
                }
            }
            text.frame = CGRect(x: padding.left, y: y, width: contentWidth, height: fieldHeight)
        } else { control?.frame = bounds }
        material?.frame = bounds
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
        suggestions?.followField()
        // An explicit path spares Core Animation an offscreen pass to find the shadow's shape, every frame.
        for shadow in boxShadows {
            shadow.layout(in: bounds, radius: radius, scale: window?.backingScaleFactor ?? 2)
        }
        if let layer, layer.shadowOpacity > 0 {
            layer.shadowPath = CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        if (layer?.shadowOpacity ?? 0) > 0 || !boxShadows.isEmpty {
            if let inner = control?.layer, inner.masksToBounds {
                inner.cornerRadius = radius
                inner.cornerCurve = curve
            }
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
            child.frame = bounds
        } else if let scroll = control as? NSScrollView {
            if let flow {
                if isHorizontalScroll {
                    let height = max(1, scroll.contentSize.height)
                    let fitted = flow.fitting(width: 100_000, stretchChildren: false)
                    let width = max(scroll.contentSize.width, ceil(fitted.width))
                    flow.frame = CGRect(x: 0, y: 0, width: width, height: max(height, ceil(fitted.height)))
                    flow.layoutBoxes(in: flow.bounds.size)
                    restoreScrollPosition(scroll)
                } else {
                    let width = max(scroll.contentSize.width, minimumDocumentWidth)
                    flow.frame = CGRect(x: 0, y: 0, width: width, height: max(scroll.contentSize.height, flow.fitting(width: width).height))
                    flow.layoutBoxes(in: flow.bounds.size)
                    restoreScrollPosition(scroll)
                }
            }
            if let text = scroll.documentView as? NSTextView { text.frame.size.width = scroll.contentSize.width; text.textContainer?.containerSize = CGSize(width: scroll.contentSize.width, height: .greatestFiniteMagnitude) }
        } else if let flow { flow.layoutBoxes(in: bounds.size) }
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
        let maxY = max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentSize.height)
        let targetX = number(position["x"]).map { min(maxX, max(0, $0)) } ?? clip.bounds.minX
        let targetY = number(position["y"]).map { min(maxY, max(0, $0)) } ?? clip.bounds.minY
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
    func input(_ value: String) { fire("onChangeText", ["text": value, "value": value, "nativeEvent": ["text": value, "value": value]]) }
    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)), (textView as? CraftMacTextView)?.ghost.isEmpty ?? true {
            // Escape in an editor is the screen's too (it closes the open to-do), unless a completion is showing.
            renderer?.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": "escape"]]); return true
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
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            renderer?.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": "escape"]]); return true
        }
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
        if isPressable && isPressDisabled { return }
        if isPressable { updatePressFocus(pointer: true) }
        downPoint = event.locationInWindow
        if style["pressStyle"] is [String: Any] { pressing = true; applyAppearance(animated: false) }
        if events["onPress"] != nil {
            if props["draggable"] as? Bool != true { fire("onPress", pointerPayload(for: event)) }
        } else { super.mouseDown(with: event) }
    }
    override func rightMouseDown(with event: NSEvent) { fire("onLongPress", ["x": event.locationInWindow.x, "y": event.locationInWindow.y]) }
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, bounds.contains(convert(point, from: superview)) else { return nil }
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
        return super.hitTest(point)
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
        let raw = props["sections"] as? [[String: Any]] ?? []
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
        if next != fingerprint { fingerprint = next; sections = raw.map(Item.init); outline.reloadData(); outline.expandItem(nil, expandChildren: true) }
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
    override func layout() { super.layout(); outline.frame.size.width = contentSize.width }
}

/// One pane of a split: the box it shows fills it. A pane rather than the box itself, because the split
/// hides a collapsed pane and a box's own `isHidden` belongs to its style.
final class CraftMacSplitPane: NSView {
    let box: CraftMacBox
    init(box: CraftMacBox) { self.box = box; super.init(frame: .zero); addSubview(box) }
    required init?(coder: NSCoder) { fatalError("Native split panes are created from STX") }
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); box.frame = bounds; box.needsLayout = true }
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
    private var rules: [Rule] = []
    private var saveName: String?
    private var customDividerColor: NSColor?
    /// Sizes are placed once the split has a size: from what was saved, else from the panes' initial sizes.
    private var placed = false
    /// Each pane's size before it collapsed, by box id, so expanding it brings that size back.
    private var expanded: [String: CGFloat] = [:]
    /// The `collapsed` prop last applied to each pane: a prop that has not changed does not undo a person's drag.
    private var appliedCollapse: [String: Bool] = [:]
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
            // Setting the list reorders the panes that stay without taking them out of the window.
            subviews = panes
        }
        rules = boxes.map(rule(for:))
        if changed && placed {
            // Panes that stay keep their sizes; a new pane takes its initial size.
            let fresh = initialSizes()
            var sizes = panes.indices.map { index in panes[index].isHidden ? 0 : (previous[boxes[index].id].flatMap { $0 } ?? fresh[index]) }
            sizes = fit(sizes, keeping: nil)
            place(sizes)
        }
        applyCollapseProps()
        needsLayout = true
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
        for (index, box) in boxes.enumerated() { if let wanted = rules[index].collapsed { appliedCollapse[box.id] = wanted } }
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
        return rules.indices.contains(index) && rules[index].collapsible ? index : nil
    }
    @objc func toggleSidebar(_ sender: Any?) {
        guard let index = sidebarIndex else { return }
        setCollapsed(index, !panes[index].isHidden)
    }
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(toggleSidebar(_:)) else { return true }
        guard let index = sidebarIndex else { return false }
        item.title = panes[index].isHidden ? "Show Sidebar" : "Hide Sidebar"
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
        if !collapseChanges.isEmpty { save() }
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
        return made
    }
    func tableView(_ tableView: NSTableView, didRemove rowView: NSTableRowView, forRow row: Int) {
        // A row the table dropped (scrolled away or removed) gives up its boxes.
        for index in 0..<rowView.numberOfColumns {
            guard let shown = rowView.view(atColumn: index) as? CraftMacBox, live[shown.id] === shown else { continue }
            live.removeValue(forKey: shown.id); box?.renderer?.release(shown)
        }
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
/// The shapes are not boxes of their own: a change to one redraws its drawing, which keeps its view.
final class CraftMacSvgView: NSView {
    override var isFlipped: Bool { true }
    var drawing: [String: Any] = [:] { didSet { cachedHitShapes = nil; needsDisplay = true } }
    private var cachedHitShapes: [(id: String, path: CGPath, evenOdd: Bool)]?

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
            if let dashes = value("strokeDasharray") as? [Any] { next.dashes = dashes.compactMap(number).filter { $0 >= 0 } }
            else if let dashes = value("strokeDasharray") as? String { next.dashes = dashes.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0).map { CGFloat($0) } }.filter { $0 >= 0 } }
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
            draw(children: drawing["children"] as? [Any] ?? [], paint: Paint().merged(drawing), in: context, viewTransform: viewTransform)
        }
    }

    private func draw(children: [Any], paint: Paint, in context: CGContext, viewTransform: CGAffineTransform) {
        for case let shape as [String: Any] in children {
            if (shape["style"] as? [String: Any])?["display"] as? String == "none" { continue }
            let own = paint.merged(shape)
            switch shape["type"] as? String {
            case "G": draw(children: shape["children"] as? [Any] ?? [], paint: own, in: context, viewTransform: viewTransform)
            case "SvgText": drawText(shape, paint: own); drawnShapes.append("SvgText")
            case "Animate": continue
            default:
                guard let path = Self.path((shape["props"] as? [String: Any])?["geometry"]) else { continue }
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

final class CraftMacRenderer {
    let runtime: CraftMacRuntime
    let root = CraftMacFlow()
    var boxes: [String: CraftMacBox] = [:]
    weak var window: NSWindow?
    var sheets: [String: NSPanel] = [:]
    /// Boxes whose nodes went away: hidden at once, and taken out of the window once the batch is drawn.
    /// Leaving a window walks a view's whole subtree, every control in it hearing so, and a batch that
    /// replaced a list's rows spent most of its time on the rows it dropped, before any new row showed.
    private var leaving: [CraftMacBox] = []
    init(runtime: CraftMacRuntime) { self.runtime = runtime }

    private func discard(_ box: CraftMacBox) {
        box.imageTask?.cancel()
        box.suggestions?.close(); box.suggestions = nil
        #if CRAFT_MAPS
        // Its moves, photo downloads and marker handlers go with it.
        (box.control as? CraftMacMapView)?.destroy()
        #endif
        guard box.superview != nil else { return }
        box.isHidden = true
        if leaving.isEmpty { DispatchQueue.main.async { [weak self] in self?.sweep() } }
        leaving.append(box)
    }
    private func sweep() {
        let gone = leaving; leaving.removeAll()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        gone.forEach { $0.removeFromSuperview() }
        CATransaction.commit()
    }
    /// The box for `node`, made or reconfigured, and its children's in order; every id drawn goes into `retained`.
    func reconcile(_ node: [String: Any], retained: inout Set<String>) -> CraftMacBox {
        let box = configured(node, retained: &retained)
        reconcileChildren(of: box, node, retained: &retained)
        return box
    }

    /// The box for `node`, made or reconfigured, without its children.
    private func configured(_ node: [String: Any], retained: inout Set<String>) -> CraftMacBox {
        let id = node["id"] as? String ?? "root", kind = node["type"] as? String ?? "View"
        retained.insert(id)
        let props = node["props"] as? [String: Any] ?? [:]
        var box = boxes[id] ?? CraftMacBox(id: id, kind: kind, renderer: self, props: props)
        // A list that starts or stops asking for a table is drawn by a new box of the other kind.
        if box.isTable != CraftMacBox.wantsTable(kind, props) { release(box); discard(box); box = CraftMacBox(id: id, kind: kind, renderer: self, props: props) }
        boxes[id] = box; box.configure(node)
        return box
    }

    /// A box's children in order, then theirs. Each new child joins its parent before its own children are
    /// made, so views join the window one at a time: AppKit takes about twice as long over a whole new
    /// subtree joining at once.
    private func reconcileChildren(of box: CraftMacBox, _ node: [String: Any], retained: inout Set<String>) {
        if let table = box.control as? CraftMacTable {
            table.configure(props: box.props, rows: (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }, renderer: self, retained: &retained)
            return
        }
        if let split = box.control as? CraftMacSplit {
            let nodes = (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
            let children = nodes.map { configured($0, retained: &retained) }
            split.setPanes(children)
            for (child, childNode) in zip(children, nodes) { reconcileChildren(of: child, childNode, retained: &retained) }
            return
        }
        guard let flow = box.flow, box.kind != "Button" else { return }
        let nodes = (node["children"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        let children = nodes.map { configured($0, retained: &retained) }
        // A child dropped here either moves to another parent in this pass (adding it there takes it from
        // here) or is gone, and the caller discards it: it is not taken out of the window twice.
        flow.boxes = children
        for child in children where child.superview !== flow && child.kind != "Modal" { flow.addSubview(child) }
        for (child, childNode) in zip(children, nodes) { reconcileChildren(of: child, childNode, retained: &retained) }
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
    func update(_ ids: [String], parentOf: (String) -> String?, node nodeFor: (String) -> [String: Any]?) -> Bool {
        guard !boxes.isEmpty else { return false }
        var targets: [String] = []
        let top = root.boxes.first?.id
        for id in ids {
            var current: String? = id
            while let candidate = current, boxes[candidate] == nil { current = parentOf(candidate) }
            // A node the batch removed has no parent left (one it made and removed never had a box): the
            // removal marked the parent it left, which is drawn instead, discarding its box. Declining here
            // redrew the whole window for any batch that dropped a row it had also updated.
            guard let target = current, target == top || parentOf(target) != nil else { continue }
            if !targets.contains(target) { targets.append(target) }
        }
        // A target inside another is drawn with it.
        let chosen = targets.filter { target in
            guard let box = boxes[target] else { return false }
            return !targets.contains { other in other != target && boxes[other].map { box.isDescendant(of: $0) } == true }
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        var modals: [CraftMacBox] = []
        for target in chosen {
            guard let box = boxes[target], box.window === window, sheets[target] == nil, box.kind != "Modal",
                  let node = nodeFor(target), (node["type"] as? String ?? "View") == box.kind else { return false }
            var before = Set<String>()
            collectIds(box, into: &before)
            var retained = Set<String>()
            _ = reconcile(node, retained: &retained)
            // The split owns collapse state even when a signal only redraws the pane.
            if let pane = box.superview as? CraftMacSplitPane, let split = pane.superview as? CraftMacSplit {
                split.setPanes(split.boxes)
            }
            for id in before where !retained.contains(id) {
                guard let gone = boxes.removeValue(forKey: id) else { continue }
                discard(gone)
            }
            for id in retained {
                guard let drawn = boxes[id] else { continue }
                drawn.forgetMeasurements(); drawn.needsLayout = true
                if drawn.kind == "Modal" { modals.append(drawn) }
            }
            var above: NSView? = box.superview
            while let view = above {
                (view as? CraftMacBox)?.forgetMeasurements()
                view.needsLayout = true
                above = view.superview
            }
        }
        root.needsLayout = true
        root.layoutSubtreeIfNeeded()
        synchronizeSheets(modals)
        return true
    }

    /// A box and everything under it forgotten at once: a table row the table dropped, or a box replaced.
    /// The caller owns taking the view out of its parent.
    func release(_ box: CraftMacBox) {
        var ids = Set<String>()
        collectIds(box, into: &ids)
        for id in ids {
            guard let gone = boxes.removeValue(forKey: id) else { continue }
            gone.imageTask?.cancel()
            if let table = gone.control as? CraftMacTable { table.live.values.forEach(release) }
        }
    }

    private func collectIds(_ box: CraftMacBox, into ids: inout Set<String>) {
        ids.insert(box.id)
        for child in box.flow?.boxes ?? (box.control as? CraftMacSplit)?.boxes ?? [] { collectIds(child, into: &ids) }
    }

    private func dismissSheet(_ id: String) {
        guard let panel = sheets.removeValue(forKey: id) else { return }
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

    func render(_ document: [String: Any]) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        var retained = Set<String>()
        var scrolls: [(CraftMacBox, CGPoint, Bool, Int?, String?)] = []
        for box in boxes.values { if let scroll = box.control as? NSScrollView, box.kind != "Sidebar" {
            let bounds = scroll.contentView.bounds
            let bottom = bounds.maxY >= (scroll.documentView?.bounds.height ?? 0) - 8
            scrolls.append((box, bounds.origin, bottom, box.appliedScrollPositionKey, box.appliedScrollTarget))
        } }
        // The top box joins the window before its children are made (see reconcileChildren).
        let box = configured(document, retained: &retained)
        root.style = ["flexDirection": "column"]
        root.boxes = [box]; if box.superview !== root { root.addSubview(box) }
        reconcileChildren(of: box, document, retained: &retained)
        // Boxes were reconfigured and children replaced: nothing measured before now holds.
        CraftMacBox.measureGeneration &+= 1
        for (id, box) in boxes where !retained.contains(id) {
            discard(box); boxes.removeValue(forKey: id)
        }
        box.frame = root.bounds; box.layoutSubtreeIfNeeded(); root.layoutBoxes(in: root.bounds.size)
        synchronizeSheets(boxes.values.filter { $0.kind == "Modal" })
        for (box, origin, bottom, positionKey, target) in scrolls {
            guard let scroll = box.control as? NSScrollView, box.kind != "TextInput",
                  positionKey == box.appliedScrollPositionKey, target == box.appliedScrollTarget else { continue }
            let key = box.props["scrollKey"] as? String ?? ""
            let changed = key != box.scrollKey; box.scrollKey = key
            let maxX = max(0, (scroll.documentView?.frame.width ?? 0) - scroll.contentSize.width)
            let maxY = max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentSize.height)
            let x = min(maxX, max(0, origin.x))
            let y = (bottom || changed) && box.props["autoScrollBottom"] as? Bool == true ? maxY : min(maxY, max(0, origin.y))
            scroll.contentView.scroll(to: CGPoint(x: x, y: y)); scroll.reflectScrolledClipView(scroll.contentView)
        }
        root.needsLayout = true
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
