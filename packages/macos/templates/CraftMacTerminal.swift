import AppKit
import CoreText
import Foundation

/// Pure AppKit + CoreText native terminal view (`<Terminal />`) with a direct
/// WebSocket data plane for `dend`'s `libghostty-vt` `format: "runs"` stream.
///
/// Keystrokes, mouse events, resize notifications, and row-level diff patches
/// flow directly between Swift and the local `NativeAgent` / `dend` WebSocket
/// without touching `zig-js` or STX view reconciliation.
final class CraftMacTerminalView: NSView, NSTextInputClient {
    struct Run {
        let text: String
        let fg: Any?       // Int (0..15 ANSI index) | String ("#RRGGBB") | nil
        let bg: Any?
        let flags: Int     // 1=bold, 2=italic, 4=underline, 8=strike, 16=dim, 32=inverse, 64=wide
        let url: String?
    }

    struct Row {
        let wrapped: Bool
        let runs: [Run]
        let hash: Int
    }

    struct Palette {
        var background: NSColor = NSColor(srgbRed: 0.082, green: 0.063, blue: 0.051, alpha: 1)
        var foreground: NSColor = NSColor(srgbRed: 0.98, green: 0.957, blue: 0.933, alpha: 1)
        var cursor: NSColor = NSColor(srgbRed: 0.949, green: 0.361, blue: 0.098, alpha: 1)
        var selectionBg: NSColor = NSColor(srgbRed: 0.949, green: 0.361, blue: 0.098, alpha: 0.32)
        var selectionFg: NSColor? = nil
        var ansi: [NSColor] = [
            NSColor(srgbRed: 0.12, green: 0.10, blue: 0.09, alpha: 1),
            NSColor(srgbRed: 0.92, green: 0.34, blue: 0.28, alpha: 1),
            NSColor(srgbRed: 0.42, green: 0.78, blue: 0.48, alpha: 1),
            NSColor(srgbRed: 0.95, green: 0.74, blue: 0.31, alpha: 1),
            NSColor(srgbRed: 0.42, green: 0.67, blue: 0.95, alpha: 1),
            NSColor(srgbRed: 0.78, green: 0.54, blue: 0.92, alpha: 1),
            NSColor(srgbRed: 0.38, green: 0.80, blue: 0.82, alpha: 1),
            NSColor(srgbRed: 0.86, green: 0.82, blue: 0.78, alpha: 1),
            NSColor(srgbRed: 0.45, green: 0.40, blue: 0.37, alpha: 1),
            NSColor(srgbRed: 0.98, green: 0.48, blue: 0.42, alpha: 1),
            NSColor(srgbRed: 0.54, green: 0.88, blue: 0.58, alpha: 1),
            NSColor(srgbRed: 0.98, green: 0.84, blue: 0.44, alpha: 1),
            NSColor(srgbRed: 0.56, green: 0.78, blue: 0.99, alpha: 1),
            NSColor(srgbRed: 0.86, green: 0.66, blue: 0.98, alpha: 1),
            NSColor(srgbRed: 0.52, green: 0.90, blue: 0.92, alpha: 1),
            NSColor(srgbRed: 0.99, green: 0.97, blue: 0.95, alpha: 1),
        ]
        var signature: String = "default"
    }

    struct CellPoint: Equatable {
        var row: Int // 0 = top of full history+viewport
        var col: Int
    }

    weak var box: CraftMacBox?

    // Connection state (direct data plane)
    private let decodeQueue = DispatchQueue(label: "craft.mac.terminal.decode", qos: .userInteractive)
    private lazy var wsSession = URLSession(configuration: .default)
    private var wsTask: URLSessionWebSocketTask?
    private var endpointUrl: String = ""
    private var sessionId: String = ""
    private var hostId: String = "local"
    private var reconnectDelay: TimeInterval = 0.25
    private var reconnectWork: DispatchWorkItem?
    private var pingTimer: Timer?
    private var tornDown = false

    // Terminal model state
    private var viewportRows: [Row] = []
    private var scrollbackCache: [Int: Row] = [:]
    private var scrollbackFetching = Set<Int>()
    private var scrollbackRowCount: Int = 0
    private var scrollOffsetRows: Int = 0 // 0 = pinned to live bottom
    private var cursorX: Int = 0
    private var cursorY: Int = 0
    private var cursorVisible: Bool = true
    private var cursorStyle: String = "block"
    private var cursorBlink: Bool = true
    private var cursorBlinkOn: Bool = true
    private var blinkTimer: Timer?
    private var altScreen: Bool = false
    private var mouseTracking: Bool = false
    private var bracketedPaste: Bool = true
    private var optionAsMeta: String = "left"
    private var searchQuery: String = ""
    private var activeMatchLine: Int = -1
    private var lastSeq: Int = 0

    // Typography & palette
    private var palette = Palette()
    private var fontFamily: String = ""
    private var fontSize: CGFloat = 13
    private var regularFont: NSFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private var boldFont: NSFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
    private var italicFont: NSFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private var cellWidth: CGFloat = 7.8
    private var lineHeight: CGFloat = 17.0
    private var fontAscent: CGFloat = 12.5
    private var paddingX: CGFloat = 12
    private var paddingY: CGFloat = 8
    private var measuredCols: Int = 80
    private var measuredRows: Int = 24
    private var lastReportedCols: Int = 0
    private var lastReportedRows: Int = 0

    // Selection, IME & drag state
    private var selAnchor: CellPoint?
    private var selEnd: CellPoint?
    private var markedTextStorage = NSMutableAttributedString()
    private var dragHighlighted = false
    private var wheelAccum: CGFloat = 0

    // Per-row CTLine cache (bounded)
    private struct LineCacheKey: Hashable {
        let rowHash: Int
        let paletteSig: String
        let fontKey: String
        let search: String
    }
    private var lineCache: [LineCacheKey: NSAttributedString] = [:]

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
        rebuildFonts()
        startBlinkTimerIfNeeded()
    }

    required init?(coder: NSCoder) { fatalError("Native terminal views are created from STX") }

    deinit { teardown() }

    func teardown() {
        tornDown = true
        reconnectWork?.cancel()
        reconnectWork = nil
        pingTimer?.invalidate()
        pingTimer = nil
        blinkTimer?.invalidate()
        blinkTimer = nil
        wsTask?.cancel(with: .normalClosure, reason: nil)
        wsTask = nil
        lineCache.removeAll()
        scrollbackCache.removeAll()
    }

    func configure(_ props: [String: Any]) {
        guard !tornDown else { return }

        let nextFontFamily = props["fontFamily"] as? String ?? ""
        let nextFontSize = CGFloat((props["fontSize"] as? NSNumber)?.doubleValue ?? 13.0)
        let clampedFontSize = max(9, min(32, nextFontSize.isFinite ? nextFontSize : 13))
        if nextFontFamily != fontFamily || abs(clampedFontSize - fontSize) > 0.1 {
            fontFamily = nextFontFamily
            fontSize = clampedFontSize
            rebuildFonts()
            lineCache.removeAll(keepingCapacity: true)
            recalculateGridAndNotify()
        }

        if let pal = props["palette"] as? [String: Any] {
            applyPalette(pal)
        }
        if let meta = props["optionAsMeta"] as? String {
            optionAsMeta = meta
        }
        if let q = props["searchQuery"] as? String, q != searchQuery {
            searchQuery = q
            lineCache.removeAll(keepingCapacity: true)
            needsDisplay = true
        }
        if let ml = (props["activeMatchLine"] as? NSNumber)?.intValue, ml != activeMatchLine {
            activeMatchLine = ml
            if ml > 0 { scrollToAbsoluteLine(ml - 1) }
            needsDisplay = true
        }
        if let cs = props["cursorStyle"] as? String, !cs.isEmpty {
            cursorStyle = cs
        }
        if let mt = props["mouseTracking"] as? Bool {
            mouseTracking = mt
        }
        if let sb = props["scrollToBottom"] as? NSNumber, sb.intValue > 0 {
            scrollOffsetRows = 0
            needsDisplay = true
            reportScrollState()
        }
        if let wantsFocus = props["focused"] as? Bool, wantsFocus {
            if let win = window, win.firstResponder !== self {
                win.makeFirstResponder(self)
            }
        }

        // Controlled rows fallback (when used without live WebSocket endpoint, e.g., tests/previews)
        if let rawRows = props["rows"] as? [Any], (props["endpoint"] as? String ?? "").isEmpty {
            viewportRows = rawRows.map(Self.parseRow)
            if let cur = props["cursor"] as? [String: Any] {
                cursorX = (cur["x"] as? NSNumber)?.intValue ?? cursorX
                cursorY = (cur["y"] as? NSNumber)?.intValue ?? cursorY
                cursorVisible = cur["visible"] as? Bool ?? cursorVisible
            }
            needsDisplay = true
        }

        // Direct WebSocket data plane binding
        let nextEndpoint = (props["endpoint"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nextSession = (props["sessionId"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nextHost = (props["hostId"] as? String ?? "local").trimmingCharacters(in: .whitespacesAndNewlines)
        if nextEndpoint != endpointUrl || nextSession != sessionId || nextHost != hostId {
            endpointUrl = nextEndpoint
            sessionId = nextSession
            hostId = nextHost.isEmpty ? "local" : nextHost
            lastSeq = 0
            scrollOffsetRows = 0
            scrollbackCache.removeAll(keepingCapacity: true)
            scrollbackFetching.removeAll()
            selAnchor = nil
            selEnd = nil
            reconnectDataPlane()
        }
    }

    // MARK: - Typography & Grid Metrics

    private func rebuildFonts() {
        let base: NSFont
        if !fontFamily.isEmpty, let custom = NSFont(name: fontFamily, size: fontSize) {
            base = custom
        } else {
            base = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
        regularFont = base
        let fm = NSFontManager.shared
        boldFont = fm.convert(base, toHaveTrait: .boldFontMask)
        italicFont = fm.convert(base, toHaveTrait: .italicFontMask)

        let ctFont = base as CTFont
        var glyph: CGGlyph = 0
        var ch: UniChar = 0x4D // 'M'
        var advance = CGSize.zero
        if CTFontGetGlyphsForCharacters(ctFont, &ch, &glyph, 1) {
            CTFontGetAdvancesForGlyphs(ctFont, .horizontal, &glyph, &advance, 1)
        }
        cellWidth = max(5.0, advance.width > 0 ? advance.width : fontSize * 0.6)
        fontAscent = CTFontGetAscent(ctFont)
        let descent = CTFontGetDescent(ctFont)
        let leading = CTFontGetLeading(ctFont)
        lineHeight = ceil(max(fontSize + 3.0, fontAscent + descent + leading + 2.0))
    }

    override func layout() {
        super.layout()
        recalculateGridAndNotify()
    }

    private func recalculateGridAndNotify() {
        guard bounds.width > paddingX * 2, bounds.height > paddingY * 2 else { return }
        let cols = max(20, min(500, Int(floor((bounds.width - paddingX * 2) / cellWidth))))
        let rows = max(5, min(200, Int(floor((bounds.height - paddingY * 2) / lineHeight))))
        measuredCols = cols
        measuredRows = rows
        if cols != lastReportedCols || rows != lastReportedRows {
            lastReportedCols = cols
            lastReportedRows = rows
            sendWsJson(["op": "resize", "id": sessionId, "hostId": hostId, "cols": cols, "rows": rows])
            box?.fire("onTerminalResize", ["cols": cols, "rows": rows])
        }
    }

    // MARK: - Palette

    private func applyPalette(_ pal: [String: Any]) {
        let bgStr = pal["background"] as? String ?? ""
        let fgStr = pal["foreground"] as? String ?? ""
        let curStr = pal["cursor"] as? String ?? ""
        let selBgStr = pal["selectionBackground"] as? String ?? ""
        let selFgStr = pal["selectionForeground"] as? String ?? ""
        let ansiStrs = pal["ansi"] as? [String] ?? []
        let sig = "\(bgStr)|\(fgStr)|\(curStr)|\(selBgStr)|\(ansiStrs.joined(separator: ","))"
        guard sig != palette.signature else { return }
        palette.signature = sig
        if !bgStr.isEmpty { palette.background = CraftMacColor.parse(bgStr, fallback: palette.background) }
        if !fgStr.isEmpty { palette.foreground = CraftMacColor.parse(fgStr, fallback: palette.foreground) }
        if !curStr.isEmpty { palette.cursor = CraftMacColor.parse(curStr, fallback: palette.cursor) }
        if !selBgStr.isEmpty { palette.selectionBg = CraftMacColor.parse(selBgStr, fallback: palette.selectionBg) }
        palette.selectionFg = selFgStr.isEmpty ? nil : CraftMacColor.parse(selFgStr, fallback: palette.foreground)
        if ansiStrs.count >= 16 {
            palette.ansi = ansiStrs.prefix(16).map { CraftMacColor.parse($0, fallback: palette.foreground) }
        }
        lineCache.removeAll(keepingCapacity: true)
        needsDisplay = true
    }

    private func resolveColor(_ raw: Any?, fallback: NSColor) -> NSColor {
        if let idx = (raw as? NSNumber)?.intValue, idx >= 0, idx < palette.ansi.count {
            return palette.ansi[idx]
        }
        if let hex = raw as? String, !hex.isEmpty {
            return CraftMacColor.parse(hex, fallback: fallback)
        }
        return fallback
    }

    // MARK: - Direct WebSocket Data Plane

    private func reconnectDataPlane() {
        reconnectWork?.cancel()
        reconnectWork = nil
        pingTimer?.invalidate()
        pingTimer = nil
        wsTask?.cancel(with: .normalClosure, reason: nil)
        wsTask = nil

        guard !tornDown, !endpointUrl.isEmpty, !sessionId.isEmpty, let url = URL(string: endpointUrl) else { return }
        let task = wsSession.webSocketTask(with: url)
        wsTask = task
        task.resume()
        reconnectDelay = 0.25

        var attach: [String: Any] = [
            "op": "attach",
            "id": sessionId,
            "hostId": hostId,
            "format": "runs",
            "diff": true,
            "cols": max(20, measuredCols),
            "rows": max(5, measuredRows),
            "resize": true,
        ]
        if lastSeq > 0 { attach["since_seq"] = lastSeq }
        sendWsJson(attach)

        pingTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.wsTask?.sendPing { _ in }
        }
        receiveNext(task: task)
    }

    private func sendWsJson(_ payload: [String: Any]) {
        guard let task = wsTask,
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    private func receiveNext(task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            guard let self, !self.tornDown, self.wsTask === task else { return }
            switch result {
            case .success(.string(let text)):
                self.decodeQueue.async { [weak self] in
                    self?.handleRawMessage(text)
                }
                self.receiveNext(task: task)
            case .success(.data(let data)):
                if let text = String(data: data, encoding: .utf8) {
                    self.decodeQueue.async { [weak self] in
                        self?.handleRawMessage(text)
                    }
                }
                self.receiveNext(task: task)
            case .failure:
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.tornDown, self.wsTask === task else { return }
                    self.wsTask = nil
                    let delay = self.reconnectDelay
                    self.reconnectDelay = min(4.0, self.reconnectDelay * 2.0)
                    let work = DispatchWorkItem { [weak self] in self?.reconnectDataPlane() }
                    self.reconnectWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                }
            @unknown default:
                self.receiveNext(task: task)
            }
        }
    }

    private func handleRawMessage(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = obj["type"] as? String else { return }

        if type == "snapshot" {
            let lines = (obj["lines"] as? [Any] ?? []).map(Self.parseRow)
            let seq = (obj["seq"] as? NSNumber)?.intValue ?? 0
            let sess = obj["session"] as? [String: Any]
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.tornDown else { return }
                self.viewportRows = lines
                if seq > 0 { self.lastSeq = seq }
                if let sess { self.applySessionMeta(sess) }
                self.needsDisplay = true
            }
        } else if type == "patch" {
            let rawPatches = obj["patches"] as? [[Any]] ?? []
            var parsed: [(Int, Row)] = []
            parsed.reserveCapacity(rawPatches.count)
            for item in rawPatches where item.count >= 2 {
                if let idx = (item[0] as? NSNumber)?.intValue {
                    parsed.append((idx, Self.parseRow(item[1])))
                }
            }
            let total = (obj["total"] as? NSNumber)?.intValue ?? 0
            let seq = (obj["seq"] as? NSNumber)?.intValue ?? 0
            let sess = obj["session"] as? [String: Any]
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.tornDown else { return }
                if seq > 0 { self.lastSeq = seq }
                if total > 0 {
                    while self.viewportRows.count < total {
                        self.viewportRows.append(Row(wrapped: false, runs: [], hash: 0))
                    }
                    if self.viewportRows.count > total {
                        self.viewportRows.removeLast(self.viewportRows.count - total)
                    }
                }
                var minDirty = Int.max
                var maxDirty = -1
                for (idx, row) in parsed where idx >= 0 && idx < self.viewportRows.count {
                    self.viewportRows[idx] = row
                    minDirty = min(minDirty, idx)
                    maxDirty = max(maxDirty, idx)
                }
                let prevCurY = self.cursorY
                if let sess { self.applySessionMeta(sess) }
                if self.cursorY != prevCurY {
                    minDirty = min(minDirty, min(prevCurY, self.cursorY))
                    maxDirty = max(maxDirty, max(prevCurY, self.cursorY))
                }
                if self.scrollOffsetRows == 0, minDirty <= maxDirty {
                    let y0 = self.paddingY + CGFloat(minDirty) * self.lineHeight - 2
                    let h = CGFloat(maxDirty - minDirty + 1) * self.lineHeight + 4
                    self.setNeedsDisplay(NSRect(x: 0, y: max(0, y0), width: self.bounds.width, height: h))
                } else {
                    self.needsDisplay = true
                }
            }
        } else if type == "scrollback" {
            let offset = (obj["offset"] as? NSNumber)?.intValue ?? 0
            let lines = (obj["lines"] as? [Any] ?? []).map(Self.parseRow)
            let total = (obj["total_rows"] as? NSNumber)?.intValue ?? 0
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.tornDown else { return }
                for (i, row) in lines.enumerated() {
                    self.scrollbackCache[offset + i] = row
                }
                // Cap scrollback cache to 4,000 rows (~2 MB) to keep RSS bounded.
                if self.scrollbackCache.count > 4000 {
                    let keepMin = max(0, offset - 500)
                    let keepMax = offset + lines.count + 500
                    self.scrollbackCache = self.scrollbackCache.filter { $0.key >= keepMin && $0.key <= keepMax }
                }
                self.scrollbackFetching.remove(offset)
                if total > self.viewportRows.count {
                    self.scrollbackRowCount = max(0, total - self.viewportRows.count)
                }
                self.needsDisplay = true
            }
        } else if type == "meta", let sess = obj["session"] as? [String: Any] {
            DispatchQueue.main.async { [weak self] in
                self?.applySessionMeta(sess)
                self?.needsDisplay = true
            }
        }
    }

    private func applySessionMeta(_ sess: [String: Any]) {
        if let cur = sess["cursor"] as? [String: Any] {
            cursorX = (cur["x"] as? NSNumber)?.intValue ?? cursorX
            cursorY = (cur["y"] as? NSNumber)?.intValue ?? cursorY
            cursorVisible = cur["visible"] as? Bool ?? cursorVisible
            if let style = cur["style"] as? String { cursorStyle = style }
            if let blink = cur["blink"] as? Bool { cursorBlink = blink }
        }
        if let alt = sess["alt_screen"] as? Bool {
            altScreen = alt
            if alt { scrollOffsetRows = 0 }
        }
        if let mt = sess["mouse_tracking"] as? Bool { mouseTracking = mt }
        if let bp = sess["bracketed_paste"] as? Bool { bracketedPaste = bp }
        if let sb = (sess["scrollback_rows"] as? NSNumber)?.intValue {
            scrollbackRowCount = max(0, sb)
            if scrollOffsetRows > scrollbackRowCount { scrollOffsetRows = scrollbackRowCount }
        }
    }

    private static func parseRow(_ raw: Any) -> Row {
        if let str = raw as? String {
            return Row(wrapped: false, runs: [Run(text: str, fg: nil, bg: nil, flags: 0, url: nil)], hash: str.hashValue)
        }
        guard let dict = raw as? [String: Any] else {
            return Row(wrapped: false, runs: [], hash: 0)
        }
        let wrapped = dict["w"] as? Bool ?? false
        let rawRuns = dict["r"] as? [[Any]] ?? []
        var runs: [Run] = []
        runs.reserveCapacity(rawRuns.count)
        var hasher = Hasher()
        hasher.combine(wrapped)
        for arr in rawRuns where arr.count >= 4 {
            let text = arr[0] as? String ?? ""
            let fg: Any? = arr[1] is NSNull ? nil : arr[1]
            let bg: Any? = arr[2] is NSNull ? nil : arr[2]
            let flags = (arr[3] as? NSNumber)?.intValue ?? 0
            let url = arr.count >= 5 ? (arr[4] as? String) : nil
            runs.append(Run(text: text, fg: fg, bg: bg, flags: flags, url: url))
            hasher.combine(text)
            hasher.combine(flags)
            if let s = fg as? String { hasher.combine(s) } else if let n = fg as? NSNumber { hasher.combine(n.intValue) }
            if let s = bg as? String { hasher.combine(s) } else if let n = bg as? NSNumber { hasher.combine(n.intValue) }
        }
        return Row(wrapped: wrapped, runs: runs, hash: hasher.finalize())
    }

    // MARK: - Scrollback Access & Lazy Paging

    private func rowAtDisplayIndex(_ displayIdx: Int) -> Row? {
        if scrollOffsetRows == 0 {
            return displayIdx >= 0 && displayIdx < viewportRows.count ? viewportRows[displayIdx] : nil
        }
        let absRow = scrollbackRowCount - scrollOffsetRows + displayIdx
        if absRow >= scrollbackRowCount {
            let vi = absRow - scrollbackRowCount
            return vi >= 0 && vi < viewportRows.count ? viewportRows[vi] : nil
        }
        if absRow < 0 { return nil }
        if let cached = scrollbackCache[absRow] { return cached }
        let chunkStart = (absRow / 120) * 120
        if !scrollbackFetching.contains(chunkStart), !sessionId.isEmpty {
            scrollbackFetching.insert(chunkStart)
            sendWsJson(["op": "scrollback", "id": sessionId, "hostId": hostId, "offset": chunkStart, "limit": 120])
        }
        return nil
    }

    private func scrollToAbsoluteLine(_ absLine: Int) {
        let total = scrollbackRowCount + viewportRows.count
        guard total > 0 else { return }
        let clamped = max(0, min(total - 1, absLine))
        let bottomStart = scrollbackRowCount
        if clamped < bottomStart {
            scrollOffsetRows = min(scrollbackRowCount, max(0, bottomStart - clamped + measuredRows / 3))
        } else {
            scrollOffsetRows = 0
        }
        reportScrollState()
    }

    private func reportScrollState() {
        box?.fire("onScrollState", [
            "scrolledUp": scrollOffsetRows > 0,
            "offset": scrollOffsetRows,
            "scrollbackRows": scrollbackRowCount,
        ])
    }

    // MARK: - CoreText & Vector Box-Drawing Renderer

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setFillColor(palette.background.cgColor)
        ctx.fill(dirtyRect)

        let visibleCount = max(measuredRows, viewportRows.count)
        let firstRow = max(0, Int(floor((dirtyRect.minY - paddingY) / lineHeight)))
        let lastRow = min(visibleCount - 1, Int(ceil((dirtyRect.maxY - paddingY) / lineHeight)))
        let (selStart, selStop) = normalizedSelection()
        let isFocused = window?.firstResponder === self

        if firstRow <= lastRow {
            for r in firstRow...lastRow {
                let y = paddingY + CGFloat(r) * lineHeight
                let absRow = scrollbackRowCount - scrollOffsetRows + r
                guard let row = rowAtDisplayIndex(r) else { continue }
                drawRow(ctx: ctx, row: row, absRow: absRow, y: y, selStart: selStart, selStop: selStop)
            }
        }

        // Draw cursor when pinned to live viewport
        if scrollOffsetRows == 0 && cursorVisible && (cursorBlinkOn || !cursorBlink || !isFocused) {
            let cx = paddingX + CGFloat(cursorX) * cellWidth
            let cy = paddingY + CGFloat(cursorY) * lineHeight
            let cursorRect: CGRect
            switch cursorStyle {
            case "bar":
                cursorRect = CGRect(x: cx, y: cy + 1, width: 2.0, height: lineHeight - 2)
            case "underline":
                cursorRect = CGRect(x: cx, y: cy + lineHeight - 2.5, width: cellWidth, height: 2.0)
            default:
                cursorRect = CGRect(x: cx, y: cy, width: cellWidth, height: lineHeight)
            }
            if isFocused {
                ctx.setFillColor(palette.cursor.withAlphaComponent(cursorStyle == "block" ? 0.88 : 1.0).cgColor)
                ctx.fill(cursorRect)
            } else {
                ctx.setStrokeColor(palette.cursor.withAlphaComponent(0.7).cgColor)
                ctx.setLineWidth(1.2)
                ctx.stroke(cursorRect.insetBy(dx: 0.6, dy: 0.6))
            }
        }

        // Draw subtle scrollbar indicator when scrolled up
        if scrollOffsetRows > 0 && scrollbackRowCount > 0 {
            let trackH = max(24, bounds.height - 16)
            let thumbH = max(28, trackH * CGFloat(measuredRows) / CGFloat(scrollbackRowCount + measuredRows))
            let ratio = 1.0 - CGFloat(scrollOffsetRows) / CGFloat(max(1, scrollbackRowCount))
            let thumbY = 8 + (trackH - thumbH) * ratio
            let thumb = CGRect(x: bounds.width - 7, y: thumbY, width: 4, height: thumbH)
            let path = CGPath(roundedRect: thumb, cornerWidth: 2, cornerHeight: 2, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(palette.foreground.withAlphaComponent(0.28).cgColor)
            ctx.fillPath()
        }

        // File drag highlight
        if dragHighlighted {
            ctx.setStrokeColor(palette.cursor.cgColor)
            ctx.setLineWidth(2)
            ctx.stroke(bounds.insetBy(dx: 2, dy: 2))
        }
    }

    private func drawRow(
        ctx: CGContext,
        row: Row,
        absRow: Int,
        y: CGFloat,
        selStart: CellPoint?,
        selStop: CellPoint?,
    ) {
        // 1. Draw cell backgrounds & selection & search highlight
        var col = 0
        var plainRowText = ""
        for run in row.runs {
            let colsInRun = cellSpan(of: run)
            let isInverse = (run.flags & 32) != 0
            let bgColor: NSColor? = isInverse
                ? resolveColor(run.fg, fallback: palette.foreground)
                : (run.bg != nil ? resolveColor(run.bg, fallback: palette.background) : nil)
            if let bgColor {
                ctx.setFillColor(bgColor.cgColor)
                ctx.fill(CGRect(x: paddingX + CGFloat(col) * cellWidth, y: y, width: CGFloat(colsInRun) * cellWidth + 0.5, height: lineHeight))
            }
            plainRowText.append(run.text)
            col += colsInRun
        }

        // Search highlights
        if !searchQuery.isEmpty, !plainRowText.isEmpty {
            let lower = plainRowText.lowercased()
            let needle = searchQuery.lowercased()
            var start = lower.startIndex
            while let range = lower.range(of: needle, range: start..<lower.endIndex) {
                let c0 = lower.distance(from: lower.startIndex, to: range.lowerBound)
                let len = lower.distance(from: range.lowerBound, to: range.upperBound)
                let rect = CGRect(x: paddingX + CGFloat(c0) * cellWidth, y: y, width: CGFloat(len) * cellWidth, height: lineHeight)
                let isActive = (absRow + 1 == activeMatchLine)
                ctx.setFillColor(palette.cursor.withAlphaComponent(isActive ? 0.55 : 0.24).cgColor)
                ctx.fill(rect)
                start = range.upperBound
            }
        }

        // Selection highlight
        if let s0 = selStart, let s1 = selStop, absRow >= s0.row && absRow <= s1.row {
            let c0 = absRow == s0.row ? s0.col : 0
            let c1 = absRow == s1.row ? s1.col : max(col, measuredCols)
            if c1 > c0 {
                let rect = CGRect(x: paddingX + CGFloat(c0) * cellWidth, y: y, width: CGFloat(c1 - c0) * cellWidth, height: lineHeight)
                ctx.setFillColor(palette.selectionBg.cgColor)
                ctx.fill(rect)
            }
        }

        // 2. Draw glyphs + crisp vector box/block elements
        var drawCol = 0
        for run in row.runs {
            let isBold = (run.flags & 1) != 0
            let isItalic = (run.flags & 2) != 0
            let isUnderline = (run.flags & 4) != 0 || run.url != nil
            let isStrike = (run.flags & 8) != 0
            let isDim = (run.flags & 16) != 0
            let isInverse = (run.flags & 32) != 0
            let isWide = (run.flags & 64) != 0

            var fg = isInverse
                ? resolveColor(run.bg, fallback: palette.background)
                : resolveColor(run.fg, fallback: palette.foreground)
            if isDim { fg = fg.withAlphaComponent(0.55) }

            let font: NSFont = isBold ? boldFont : (isItalic ? italicFont : regularFont)

            // Fast check for pure box-drawing / block glyphs for razor-sharp Retina joins
            if run.text.unicodeScalars.contains(where: { (0x2500...0x259F).contains($0.value) }) {
                for ch in run.text {
                    let x = paddingX + CGFloat(drawCol) * cellWidth
                    if let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1,
                       drawBoxOrBlockGlyph(ctx: ctx, scalar: scalar.value, rect: CGRect(x: x, y: y, width: cellWidth, height: lineHeight), color: fg) {
                        drawCol += 1
                    } else {
                        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
                        (String(ch) as NSString).draw(at: NSPoint(x: x, y: y + 1), withAttributes: attrs)
                        drawCol += isWide ? 2 : 1
                    }
                }
                continue
            }

            var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
            if isUnderline { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
            if isStrike { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }

            let x = paddingX + CGFloat(drawCol) * cellWidth
            (run.text as NSString).draw(at: NSPoint(x: x, y: y + 1), withAttributes: attrs)
            drawCol += cellSpan(of: run)
        }
    }

    private func cellSpan(of run: Run) -> Int {
        if (run.flags & 64) != 0 { return max(2, run.text.count * 2) }
        return run.text.count
    }

    /// Crisp pixel-aligned vector drawing for common box-drawing and block glyphs so TUIs never show hairline gaps.
    private func drawBoxOrBlockGlyph(ctx: CGContext, scalar: UInt32, rect: CGRect, color: NSColor) -> Bool {
        let midX = floor(rect.midX) + 0.5
        let midY = floor(rect.midY) + 0.5
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineWidth(1.0)
        switch scalar {
        case 0x2500: // ─
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY)); ctx.strokePath(); return true
        case 0x2502: // │
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY)); ctx.strokePath(); return true
        case 0x250C, 0x256D: // ┌ ╭
            ctx.move(to: CGPoint(x: midX, y: rect.maxY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY)); ctx.strokePath(); return true
        case 0x2510, 0x256E: // ┐ ╮
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY)); ctx.strokePath(); return true
        case 0x2514, 0x2570: // └ ╰
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY)); ctx.strokePath(); return true
        case 0x2518, 0x256F: // ┘ ╯
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: rect.minY)); ctx.strokePath(); return true
        case 0x251C: // ├
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY))
            ctx.move(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY)); ctx.strokePath(); return true
        case 0x2524: // ┤
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY))
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.strokePath(); return true
        case 0x252C: // ┬
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY))
            ctx.move(to: CGPoint(x: midX, y: midY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY)); ctx.strokePath(); return true
        case 0x2534: // ┴
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY))
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: midY)); ctx.strokePath(); return true
        case 0x253C: // ┼
            ctx.move(to: CGPoint(x: rect.minX, y: midY)); ctx.addLine(to: CGPoint(x: rect.maxX, y: midY))
            ctx.move(to: CGPoint(x: midX, y: rect.minY)); ctx.addLine(to: CGPoint(x: midX, y: rect.maxY)); ctx.strokePath(); return true
        case 0x2588: // █
            ctx.fill(rect); return true
        case 0x2584: // ▄
            ctx.fill(CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2)); return true
        case 0x2580: // ▀
            ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height / 2)); return true
        default:
            return false
        }
    }

    // MARK: - Focus & Blink

    override func becomeFirstResponder() -> Bool {
        cursorBlinkOn = true
        needsDisplay = true
        sendWsJson(["op": "focus", "id": sessionId, "hostId": hostId, "focused": true])
        box?.fire("onTerminalFocus", ["focused": true])
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        sendWsJson(["op": "focus", "id": sessionId, "hostId": hostId, "focused": false])
        box?.fire("onTerminalFocus", ["focused": false])
        return true
    }

    private func startBlinkTimerIfNeeded() {
        guard blinkTimer == nil else { return }
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { [weak self] _ in
            guard let self, !self.tornDown else { return }
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            guard self.window?.firstResponder === self, self.cursorVisible, self.cursorBlink else { return }
            self.cursorBlinkOn.toggle()
            let cy = self.paddingY + CGFloat(self.cursorY) * self.lineHeight
            self.setNeedsDisplay(NSRect(x: self.paddingX + CGFloat(self.cursorX) * self.cellWidth - 2, y: cy - 2, width: self.cellWidth + 4, height: self.lineHeight + 4))
        }
    }

    // MARK: - Direct Keyboard & IME Input

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return false }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods.contains(.command) else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if key == "c", !mods.contains(.shift), let selected = selectedPlainText(), !selected.isEmpty {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(selected, forType: .string)
            return true
        }
        if key == "v", !mods.contains(.shift) {
            if let text = NSPasteboard.general.string(forType: .string), !text.isEmpty {
                let lineCount = text.components(separatedBy: "\n").count
                if lineCount > 1, box?.events["onTerminalPaste"] != nil {
                    box?.fire("onTerminalPaste", ["text": text, "lines": lineCount])
                } else {
                    sendTerminalInput(text, paste: true)
                }
            }
            return true
        }
        return false
    }

    override func keyDown(with event: NSEvent) {
        cursorBlinkOn = true
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let ctrl = mods.contains(.control)
        let shift = mods.contains(.shift)
        let alt = mods.contains(.option)
        let cmd = mods.contains(.command)
        if cmd { super.keyDown(with: event); return }

        // Named special keys -> dend `op: "key"` (respects DECCKM / Kitty keyboard / ModifyOtherKeys)
        if let named = Self.namedKey(for: event.keyCode) {
            sendTerminalKey(named, ctrl: ctrl, alt: alt, shift: shift, superKey: false)
            return
        }

        // Control+<key> (Ctrl+C, Ctrl+D, Ctrl+Z, Ctrl+L, Ctrl+A, Ctrl+E, Ctrl+R, etc.)
        if ctrl, let ch = event.charactersIgnoringModifiers?.lowercased(), ch.count == 1 {
            sendTerminalKey(ch, ctrl: true, alt: alt, shift: shift, superKey: false)
            return
        }

        // Option-as-Meta (ESC + char)
        if alt, shouldTreatOptionAsMeta(event: event), let ch = event.charactersIgnoringModifiers, !ch.isEmpty {
            sendTerminalInput("\u{1B}" + ch, paste: false)
            return
        }

        interpretKeyEvents([event])
    }

    private func shouldTreatOptionAsMeta(event: NSEvent) -> Bool {
        switch optionAsMeta {
        case "both": return true
        case "none": return false
        case "right": return (event.modifierFlags.rawValue & 0x0040) != 0
        default: return (event.modifierFlags.rawValue & 0x0020) != 0 || event.modifierFlags.contains(.option)
        }
    }

    private static func namedKey(for keyCode: UInt16) -> String? {
        switch keyCode {
        case 36, 76: return "enter"
        case 48: return "tab"
        case 51: return "backspace"
        case 53: return "escape"
        case 117: return "delete"
        case 123: return "arrow_left"
        case 124: return "arrow_right"
        case 125: return "arrow_down"
        case 126: return "arrow_up"
        case 115: return "home"
        case 119: return "end"
        case 116: return "page_up"
        case 121: return "page_down"
        default: return nil
        }
    }

    private func sendTerminalInput(_ text: String, paste: Bool) {
        if scrollOffsetRows > 0 {
            scrollOffsetRows = 0
            needsDisplay = true
            reportScrollState()
        }
        if wsTask != nil, !sessionId.isEmpty {
            sendWsJson(["op": "input", "id": sessionId, "hostId": hostId, "text": text, "paste": paste])
        } else {
            box?.fire("onTerminalInput", ["text": text, "paste": paste])
        }
    }

    private func sendTerminalKey(_ key: String, ctrl: Bool, alt: Bool, shift: Bool, superKey: Bool) {
        if scrollOffsetRows > 0 {
            scrollOffsetRows = 0
            needsDisplay = true
            reportScrollState()
        }
        if wsTask != nil, !sessionId.isEmpty {
            sendWsJson(["op": "key", "id": sessionId, "hostId": hostId, "key": key, "ctrl": ctrl, "alt": alt, "shift": shift, "super": superKey])
        } else {
            box?.fire("onTerminalKey", ["key": key, "ctrl": ctrl, "alt": alt, "shift": shift, "super": superKey])
        }
    }

    // MARK: - NSTextInputClient (IME & Dead Keys)

    func insertText(_ string: Any, replacementRange: NSRange) {
        markedTextStorage = NSMutableAttributedString()
        let text: String
        if let s = string as? String { text = s }
        else if let attr = string as? NSAttributedString { text = attr.string }
        else { return }
        guard !text.isEmpty else { return }
        sendTerminalInput(text, paste: false)
    }

    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if let attr = string as? NSAttributedString { markedTextStorage = NSMutableAttributedString(attributedString: attr) }
        else if let s = string as? String { markedTextStorage = NSMutableAttributedString(string: s) }
        needsDisplay = true
    }

    func unmarkText() { markedTextStorage = NSMutableAttributedString(); needsDisplay = true }
    func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func markedRange() -> NSRange { markedTextStorage.length > 0 ? NSRange(location: 0, length: markedTextStorage.length) : NSRange(location: NSNotFound, length: 0) }
    func hasMarkedText() -> Bool { markedTextStorage.length > 0 }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        let local = NSRect(x: paddingX + CGFloat(cursorX) * cellWidth, y: paddingY + CGFloat(cursorY) * lineHeight, width: cellWidth, height: lineHeight)
        return window?.convertToScreen(convert(local, to: nil)) ?? local
    }
    func characterIndex(for point: NSPoint) -> Int { 0 }
    override func doCommand(by selector: Selector) {}

    // MARK: - Mouse, Selection & URL Clicking

    private func cellPoint(for event: NSEvent) -> (displayRow: Int, absRow: Int, col: Int) {
        let p = convert(event.locationInWindow, from: nil)
        let col = max(0, min(measuredCols - 1, Int(floor((p.x - paddingX) / cellWidth))))
        let displayRow = max(0, min(max(0, measuredRows - 1), Int(floor((p.y - paddingY) / lineHeight))))
        let absRow = max(0, scrollbackRowCount - scrollOffsetRows + displayRow)
        return (displayRow, absRow, col)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = cellPoint(for: event)

        if event.modifierFlags.contains(.command), let url = urlAt(displayRow: pt.displayRow, col: pt.col) {
            if box?.events["onOpenUrl"] != nil {
                box?.fire("onOpenUrl", ["url": url])
            } else if let parsed = URL(string: url) {
                NSWorkspace.shared.open(parsed)
            }
            return
        }

        if mouseTracking && !event.modifierFlags.contains(.shift) {
            sendWsJson(["op": "mouse", "id": sessionId, "hostId": hostId, "action": "press", "button": 0, "col": pt.col + 1, "row": pt.displayRow + 1])
            return
        }

        if event.clickCount == 2 {
            selectWord(displayRow: pt.displayRow, absRow: pt.absRow, col: pt.col)
        } else if event.clickCount >= 3 {
            selAnchor = CellPoint(row: pt.absRow, col: 0)
            selEnd = CellPoint(row: pt.absRow, col: measuredCols)
            needsDisplay = true
        } else {
            selAnchor = CellPoint(row: pt.absRow, col: pt.col)
            selEnd = nil
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = cellPoint(for: event)
        if mouseTracking && !event.modifierFlags.contains(.shift) { return }
        selEnd = CellPoint(row: pt.absRow, col: pt.col + 1)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let pt = cellPoint(for: event)
        if mouseTracking && !event.modifierFlags.contains(.shift) {
            sendWsJson(["op": "mouse", "id": sessionId, "hostId": hostId, "action": "release", "button": 0, "col": pt.col + 1, "row": pt.displayRow + 1])
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * lineHeight
        wheelAccum += dy
        let stepLines = Int(wheelAccum / max(8, lineHeight * 0.8))
        guard stepLines != 0 else { return }
        wheelAccum -= CGFloat(stepLines) * max(8, lineHeight * 0.8)

        if mouseTracking {
            let pt = cellPoint(for: event)
            let action = stepLines > 0 ? "wheel_up" : "wheel_down"
            for _ in 0..<min(5, abs(stepLines)) {
                sendWsJson(["op": "mouse", "id": sessionId, "hostId": hostId, "action": action, "button": 0, "col": pt.col + 1, "row": pt.displayRow + 1])
            }
            return
        }
        if altScreen {
            let key = stepLines > 0 ? "arrow_up" : "arrow_down"
            for _ in 0..<min(3, abs(stepLines)) {
                sendTerminalKey(key, ctrl: false, alt: false, shift: false, superKey: false)
            }
            return
        }
        let next = max(0, min(scrollbackRowCount, scrollOffsetRows + stepLines))
        if next != scrollOffsetRows {
            scrollOffsetRows = next
            needsDisplay = true
            reportScrollState()
        }
    }

    private func normalizedSelection() -> (CellPoint?, CellPoint?) {
        guard let a = selAnchor, let b = selEnd else { return (nil, nil) }
        if a.row < b.row || (a.row == b.row && a.col <= b.col) { return (a, b) }
        return (b, a)
    }

    private func selectWord(displayRow: Int, absRow: Int, col: Int) {
        guard let row = rowAtDisplayIndex(displayRow) else { return }
        let chars = Array(row.runs.map(\.text).joined())
        guard col < chars.count else { return }
        let isWord: (Character) -> Bool = { $0.isLetter || $0.isNumber || "_-./:@~".contains($0) }
        var l = col, r = col
        while l > 0 && isWord(chars[l - 1]) { l -= 1 }
        while r + 1 < chars.count && isWord(chars[r + 1]) { r += 1 }
        selAnchor = CellPoint(row: absRow, col: l)
        selEnd = CellPoint(row: absRow, col: r + 1)
        needsDisplay = true
    }

    private func selectedPlainText() -> String? {
        let (s0Opt, s1Opt) = normalizedSelection()
        guard let s0 = s0Opt, let s1 = s1Opt else { return nil }
        var out = ""
        for absRow in s0.row...s1.row {
            let displayIdx = absRow - (scrollbackRowCount - scrollOffsetRows)
            let row = rowAtDisplayIndex(displayIdx) ?? scrollbackCache[absRow]
            guard let row else { continue }
            let chars = Array(row.runs.map(\.text).joined())
            let c0 = absRow == s0.row ? min(s0.col, chars.count) : 0
            let c1 = absRow == s1.row ? min(s1.col, chars.count) : chars.count
            if c1 > c0 { out.append(String(chars[c0..<c1])) }
            if absRow < s1.row && !row.wrapped { out.append("\n") }
        }
        return out
    }

    private func urlAt(displayRow: Int, col: Int) -> String? {
        guard let row = rowAtDisplayIndex(displayRow) else { return nil }
        var c = 0
        var full = ""
        for run in row.runs {
            let span = cellSpan(of: run)
            if col >= c && col < c + span, let u = run.url, !u.isEmpty { return u }
            full.append(run.text)
            c += span
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for m in detector.matches(in: full, range: NSRange(location: 0, length: (full as NSString).length)) {
            if col >= m.range.location && col < m.range.location + m.range.length, let u = m.url?.absoluteString {
                return u
            }
        }
        return nil
    }

    // MARK: - File Drag & Drop (Rex-style drop into terminal pane)

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) else { return [] }
        dragHighlighted = true
        needsDisplay = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        dragHighlighted = false
        needsDisplay = true
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dragHighlighted = false
        needsDisplay = true
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else {
            return false
        }
        let paths = urls.map(\.path)
        if box?.events["onFileDrop"] != nil {
            box?.fire("onFileDrop", ["paths": paths])
        } else {
            let escaped = paths.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
            sendTerminalInput(escaped + " ", paste: false)
        }
        return true
    }
}

/// Native Bonjour / mDNS service browser (`_den._tcp.`, etc.) built directly on
/// Foundation's `NetServiceBrowser` with zero extra frameworks.
final class CraftMacBonjourBrowser: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private let serviceType: String
    private let domain: String
    private let onUpdate: ([[String: Any]]) -> Void
    private let browser = NetServiceBrowser()
    private var services: [NetService] = []
    private var resolved: [String: [String: Any]] = [:]

    init(type: String, domain: String, onUpdate: @escaping ([[String: Any]]) -> Void) {
        self.serviceType = type.hasSuffix(".") ? type : type + "."
        self.domain = domain
        self.onUpdate = onUpdate
        super.init()
        browser.delegate = self
    }

    func start() {
        browser.searchForServices(ofType: serviceType, inDomain: domain)
    }

    func stop() {
        browser.stop()
        for svc in services { svc.stop(); svc.delegate = nil }
        services.removeAll()
        resolved.removeAll()
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        service.delegate = self
        services.append(service)
        service.resolve(withTimeout: 5.0)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        resolved.removeValue(forKey: service.name)
        services.removeAll { $0 === service }
        if !moreComing { emit() }
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        let host = sender.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: ".")) ?? ""
        resolved[sender.name] = [
            "name": sender.name,
            "host": host,
            "port": sender.port,
            "type": serviceType,
        ]
        emit()
    }

    private func emit() {
        let list = resolved.values.sorted { ($0["name"] as? String ?? "") < ($1["name"] as? String ?? "") }
        onUpdate(list)
    }
}

