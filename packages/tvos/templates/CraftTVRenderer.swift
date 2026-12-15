import CraftLayout
import Foundation
import UIKit

enum CraftTVColor {
    static func parse(_ value: Any?, fallback: UIColor = .label) -> UIColor {
        guard let text = value as? String else { return fallback }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "transparent" { return .clear }
        if trimmed == "white" { return .white }
        if trimmed == "black" { return .black }
        if trimmed.hasPrefix("rgba(") || trimmed.hasPrefix("rgb(") {
            let inner = trimmed
                .replacingOccurrences(of: "rgba(", with: "")
                .replacingOccurrences(of: "rgb(", with: "")
                .replacingOccurrences(of: ")", with: "")
            let parts = inner.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            if parts.count >= 3 {
                let a = parts.count >= 4 ? CGFloat(parts[3]) : 1.0
                return UIColor(red: CGFloat(parts[0]) / 255, green: CGFloat(parts[1]) / 255, blue: CGFloat(parts[2]) / 255, alpha: a)
            }
        }
        let hex = trimmed.replacingOccurrences(of: "#", with: "")
        if let n = UInt64(hex, radix: 16) {
            if hex.count == 6 {
                return UIColor(
                    red: CGFloat((n >> 16) & 255) / 255,
                    green: CGFloat((n >> 8) & 255) / 255,
                    blue: CGFloat(n & 255) / 255,
                    alpha: 1.0
                )
            } else if hex.count == 8 {
                return UIColor(
                    red: CGFloat((n >> 24) & 255) / 255,
                    green: CGFloat((n >> 16) & 255) / 255,
                    blue: CGFloat((n >> 8) & 255) / 255,
                    alpha: CGFloat(n & 255) / 255
                )
            }
        }
        return fallback
    }
}

/// Native vector SVG view on Apple TV backed by `CAShapeLayer` and `CAGradientLayer`.
final class CraftTVSvgView: UIView {
    private var svgNode: [String: Any] = [:]
    private var viewBox = CGRect(x: 0, y: 0, width: 100, height: 100)
    private var preserveNone = false
    private var drawnLayers: [CALayer] = []

    func configure(_ node: [String: Any]) {
        svgNode = node
        let props = node["props"] as? [String: Any] ?? [:]
        if let vb = props["viewBox"] as? String {
            let parts = vb.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            if parts.count == 4, parts[2] > 0, parts[3] > 0 {
                viewBox = CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
            }
        }
        preserveNone = (props["preserveAspectRatio"] as? String)?.lowercased() == "none"
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        rebuild()
    }

    private func collectGradients(_ node: [String: Any]) -> [String: [(CGFloat, UIColor)]] {
        var out: [String: [(CGFloat, UIColor)]] = [:]
        func walk(_ current: [String: Any]) {
            let type = current["type"] as? String ?? ""
            let props = current["props"] as? [String: Any] ?? [:]
            if type == "LinearGradient", let id = props["id"] as? String {
                var stops: [(CGFloat, UIColor)] = []
                for child in (current["children"] as? [[String: Any]] ?? []) where child["type"] as? String == "Stop" {
                    let sp = child["props"] as? [String: Any] ?? [:]
                    let raw = Double((sp["offset"] as? String ?? "0").replacingOccurrences(of: "%", with: "")) ?? 0
                    let offset = CGFloat(raw > 1 ? raw / 100.0 : raw)
                    let alpha = CGFloat((sp["stopOpacity"] as? NSNumber)?.doubleValue ?? Double(sp["stopOpacity"] as? String ?? "") ?? 1.0)
                    stops.append((offset, CraftTVColor.parse(sp["stopColor"], fallback: .white).withAlphaComponent(alpha)))
                }
                if !stops.isEmpty { out[id] = stops }
            }
            for child in (current["children"] as? [[String: Any]] ?? []) { walk(child) }
        }
        walk(node)
        return out
    }

    private func rebuild() {
        for sub in drawnLayers { sub.removeFromSuperlayer() }
        drawnLayers.removeAll()
        guard bounds.width > 0, bounds.height > 0, viewBox.width > 0, viewBox.height > 0 else { return }

        let sx = preserveNone ? bounds.width / viewBox.width : min(bounds.width / viewBox.width, bounds.height / viewBox.height)
        let sy = preserveNone ? bounds.height / viewBox.height : sx
        let tx = preserveNone ? -viewBox.minX * sx : (bounds.width - viewBox.width * sx) / 2 - viewBox.minX * sx
        let ty = preserveNone ? -viewBox.minY * sy : (bounds.height - viewBox.height * sy) / 2 - viewBox.minY * sy
        var xform = CGAffineTransform(translationX: tx, y: ty).scaledBy(x: sx, y: sy)
        let gradients = collectGradients(svgNode)
        let scale = UIScreen.main.scale

        func makePath(_ geom: [Double]) -> CGPath {
            let p = CGMutablePath()
            var i = 0
            while i < geom.count {
                let cmd = Int(geom[i]); i += 1
                switch cmd {
                case 0 where i + 1 < geom.count: p.move(to: CGPoint(x: geom[i], y: geom[i + 1])); i += 2
                case 1 where i + 1 < geom.count: p.addLine(to: CGPoint(x: geom[i], y: geom[i + 1])); i += 2
                case 2 where i + 5 < geom.count:
                    p.addCurve(to: CGPoint(x: geom[i + 4], y: geom[i + 5]), control1: CGPoint(x: geom[i], y: geom[i + 1]), control2: CGPoint(x: geom[i + 2], y: geom[i + 3])); i += 6
                case 3 where i + 3 < geom.count:
                    p.addQuadCurve(to: CGPoint(x: geom[i + 2], y: geom[i + 3]), control: CGPoint(x: geom[i], y: geom[i + 1])); i += 4
                case 4: p.closeSubpath()
                default: i = geom.count
                }
            }
            return p.copy(using: &xform) ?? p
        }

        func draw(_ current: [String: Any]) {
            let props = current["props"] as? [String: Any] ?? [:]
            let style = current["style"] as? [String: Any] ?? [:]
            if let raw = props["geometry"] as? [NSNumber] {
                let cgPath = makePath(raw.map { $0.doubleValue })
                let fillStr = (props["fill"] as? String ?? style["fill"] as? String ?? "none").trimmingCharacters(in: .whitespaces)
                if fillStr.hasPrefix("url(#"), fillStr.hasSuffix(")") {
                    let gradId = String(fillStr.dropFirst(5).dropLast(1))
                    if let stops = gradients[gradId] {
                        let grad = CAGradientLayer()
                        grad.frame = bounds
                        grad.contentsScale = scale
                        grad.colors = stops.map { $0.1.cgColor }
                        grad.locations = stops.map { NSNumber(value: Double($0.0)) }
                        grad.startPoint = CGPoint(x: 0.5, y: 0)
                        grad.endPoint = CGPoint(x: 0.5, y: 1)
                        let mask = CAShapeLayer()
                        mask.path = cgPath
                        grad.mask = mask
                        layer.addSublayer(grad)
                        drawnLayers.append(grad)
                    }
                }
                let shape = CAShapeLayer()
                shape.frame = bounds
                shape.contentsScale = scale
                shape.path = cgPath
                shape.fillColor = (fillStr == "none" || fillStr.hasPrefix("url(")) ? nil : CraftTVColor.parse(fillStr, fallback: .clear).cgColor
                let strokeStr = (props["stroke"] as? String ?? style["stroke"] as? String ?? "none").trimmingCharacters(in: .whitespaces)
                shape.strokeColor = strokeStr == "none" ? nil : CraftTVColor.parse(strokeStr, fallback: .clear).cgColor
                let sw = CGFloat((props["strokeWidth"] as? NSNumber)?.doubleValue ?? (style["strokeWidth"] as? NSNumber)?.doubleValue ?? 1.0)
                shape.lineWidth = sw * min(sx, sy)
                if let cap = props["strokeLinecap"] as? String {
                    shape.lineCap = cap == "round" ? .round : cap == "square" ? .square : .butt
                }
                if let dash = props["strokeDasharray"] as? String {
                    let nums = dash.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
                    if !nums.isEmpty { shape.lineDashPattern = nums.map { NSNumber(value: $0 * Double(min(sx, sy))) } }
                }
                if let off = (props["strokeDashoffset"] as? NSNumber)?.doubleValue ?? Double(props["strokeDashoffset"] as? String ?? "") {
                    shape.lineDashPhase = CGFloat(off) * min(sx, sy)
                }
                layer.addSublayer(shape)
                drawnLayers.append(shape)
            }
            for child in (current["children"] as? [[String: Any]] ?? []) { draw(child) }
        }
        draw(svgNode)
    }
}

/// Container view laid out by Craft's shared Zig engine (`craft_native_grid_v2` & `craft_native_flex_row_justified`).
final class CraftTVContainerView: CraftTVFocusableView {
    var nodeStyle: [String: Any] = [:]
    var childNodes: [(view: UIView, style: [String: Any])] = []
    var isSafeArea: Bool = false
    private var materialView: UIVisualEffectView?
    private var gradientLayer: CAGradientLayer?
    private var focusGuides: [UIFocusGuide] = []

    func applyMaterial(_ name: String?) {
        guard let name, !name.isEmpty else {
            materialView?.removeFromSuperview()
            materialView = nil
            return
        }
        if materialView == nil {
            let effect: UIVisualEffect
            if #available(tvOS 26.0, *), name == "glass" {
                effect = UIGlassEffect()
            } else {
                effect = UIBlurEffect(style: .dark)
            }
            let view = UIVisualEffectView(effect: effect)
            view.isUserInteractionEnabled = false
            insertSubview(view, at: 0)
            materialView = view
        }
    }

    func applyGradient(style: [String: Any]) {
        guard let from = style["gradientFrom"], let to = style["gradientTo"] else {
            gradientLayer?.removeFromSuperlayer()
            gradientLayer = nil
            return
        }
        let grad = gradientLayer ?? CAGradientLayer()
        if gradientLayer == nil {
            layer.insertSublayer(grad, at: 0)
            gradientLayer = grad
        }
        let colors = [from, style["gradientVia"], to].compactMap { $0 }.map { CraftTVColor.parse($0, fallback: .clear).cgColor }
        grad.colors = colors
        grad.startPoint = CGPoint(x: 0, y: 0)
        grad.endPoint = CGPoint(x: 1, y: 1)
    }

    private func num(_ value: Any?) -> CGFloat? {
        if let n = value as? NSNumber { return CGFloat(n.doubleValue) }
        if let s = value as? String, let d = Double(s.replacingOccurrences(of: "px", with: "")) { return CGFloat(d) }
        return nil
    }

    private func dim(_ value: Any?, base: CGFloat) -> CGFloat? {
        if let s = value as? String, s.hasSuffix("%"), let p = Double(s.dropLast()) { return base * CGFloat(p / 100.0) }
        return num(value)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        materialView?.frame = bounds
        materialView?.layer.cornerRadius = layer.cornerRadius
        materialView?.clipsToBounds = true
        gradientLayer?.frame = bounds
        gradientLayer?.cornerRadius = layer.cornerRadius

        let defaultPadV: CGFloat = isSafeArea ? 60 : 0
        let defaultPadH: CGFloat = isSafeArea ? 80 : 0
        let pad = num(nodeStyle["padding"]) ?? 0
        let pTop = num(nodeStyle["paddingTop"]) ?? num(nodeStyle["paddingVertical"]) ?? (pad > 0 ? pad : defaultPadV)
        let pBottom = num(nodeStyle["paddingBottom"]) ?? num(nodeStyle["paddingVertical"]) ?? (pad > 0 ? pad : defaultPadV)
        let pLeft = num(nodeStyle["paddingLeft"]) ?? num(nodeStyle["paddingHorizontal"]) ?? (pad > 0 ? pad : defaultPadH)
        let pRight = num(nodeStyle["paddingRight"]) ?? num(nodeStyle["paddingHorizontal"]) ?? (pad > 0 ? pad : defaultPadH)
        let gap = num(nodeStyle["gap"]) ?? 0

        let flowChildren = childNodes.filter { !$0.view.isHidden && ($0.style["position"] as? String) != "absolute" }

        if nodeStyle["display"] as? String == "grid", !flowChildren.isEmpty {
            let colGap = num(nodeStyle["columnGap"]) ?? gap
            let rowGap = num(nodeStyle["rowGap"]) ?? gap
            let colCount = max(1, (nodeStyle["gridColumns"] as? NSNumber)?.intValue ?? 1)
            let rowCount = (nodeStyle["gridRows"] as? NSNumber)?.intValue ?? 0

            let colTracks: [CraftLayoutGridTrack] = parseTracks(nodeStyle["gridColumnTracks"], fallback: colCount)
            let rowTracks: [CraftLayoutGridTrack] = (nodeStyle["gridRowTracks"] as? [[String: Any]] != nil)
                ? parseTracks(nodeStyle["gridRowTracks"], fallback: max(1, rowCount))
                : (rowCount > 0 ? (0..<rowCount).map { _ in CraftLayoutGridTrack(kind: 0, value: 1, min_px: 0, max_px: 0) } : [])

            let cells: [CraftLayoutGridCell] = flowChildren.map { entry in
                let st = entry.style
                let colEndRaw = (st["gridColumnEnd"] as? NSNumber)?.intValue ?? 0
                let rowEndRaw = (st["gridRowEnd"] as? NSNumber)?.intValue ?? 0
                let m = num(st["margin"]) ?? 0
                let fit = entry.view.sizeThatFits(CGSize(width: max(1, bounds.width / CGFloat(colTracks.count)), height: bounds.height))
                return CraftLayoutGridCell(
                    col_start: UInt32(max(0, (st["gridColumnStart"] as? NSNumber)?.intValue ?? 0)),
                    col_end: colEndRaw < 0 ? 0xFFFFFFFF : UInt32(max(0, colEndRaw)),
                    col_span: UInt32(max(1, (st["gridColumnSpan"] as? NSNumber)?.intValue ?? 1)),
                    row_start: UInt32(max(0, (st["gridRowStart"] as? NSNumber)?.intValue ?? 0)),
                    row_end: rowEndRaw < 0 ? 0xFFFFFFFF : UInt32(max(0, rowEndRaw)),
                    row_span: UInt32(max(1, (st["gridRowSpan"] as? NSNumber)?.intValue ?? 1)),
                    intrinsic_width: Float(fit.width),
                    intrinsic_height: Float(fit.height),
                    margin_top: Float(num(st["marginTop"]) ?? num(st["marginVertical"]) ?? m),
                    margin_right: Float(num(st["marginRight"]) ?? num(st["marginHorizontal"]) ?? m),
                    margin_bottom: Float(num(st["marginBottom"]) ?? num(st["marginVertical"]) ?? m),
                    margin_left: Float(num(st["marginLeft"]) ?? num(st["marginHorizontal"]) ?? m),
                    justify_self: 0,
                    align_self: 0
                )
            }

            var container = CraftLayoutGridContainer(
                available_width: Float(bounds.width),
                available_height: bounds.height > 0 ? Float(bounds.height) : Float.nan,
                padding_top: Float(pTop),
                padding_right: Float(pRight),
                padding_bottom: Float(pBottom),
                padding_left: Float(pLeft),
                column_gap: Float(colGap),
                row_gap: Float(rowGap),
                auto_row_height: Float(num(nodeStyle["gridAutoRows"]) ?? 0),
                justify_items: 4,
                align_items: 4,
                dense: 0
            )
            var outFrames = [CraftLayoutFrame](repeating: CraftLayoutFrame(x: 0, y: 0, width: 0, height: 0), count: cells.count)
            var outSize = CraftLayoutSize(width: 0, height: 0)
            let status: Int32 = colTracks.withUnsafeBufferPointer { cBuf in
                rowTracks.withUnsafeBufferPointer { rBuf in
                    cells.withUnsafeBufferPointer { cellBuf in
                        outFrames.withUnsafeMutableBufferPointer { fBuf in
                            craft_native_grid_v2(&container, cBuf.baseAddress, colTracks.count, rBuf.baseAddress, rowTracks.count, cellBuf.baseAddress, cells.count, fBuf.baseAddress, &outSize)
                        }
                    }
                }
            }
            if status == 0 {
                var focusables: [UIView] = []
                for (idx, entry) in flowChildren.enumerated() {
                    let f = outFrames[idx]
                    entry.view.frame = CGRect(x: CGFloat(f.x), y: CGFloat(f.y), width: CGFloat(f.width), height: CGFloat(f.height))
                    if entry.view.canBecomeFocused { focusables.append(entry.view) }
                }
                CraftTVBentoFocusSolver.installGuides(in: self, focusables: focusables, existingGuides: &focusGuides)
            }
        } else if !flowChildren.isEmpty {
            let isRow = (nodeStyle["flexDirection"] as? String) == "row"
            let innerW = max(0, bounds.width - pLeft - pRight)
            let innerH = max(0, bounds.height - pTop - pBottom)
            let availMain = isRow ? innerW : innerH
            let items: [CraftLayoutFlexItem] = flowChildren.map { entry in
                let st = entry.style
                let fit = entry.view.sizeThatFits(CGSize(width: innerW, height: innerH))
                let grow = Float(num(st["flexGrow"]) ?? num(st["flex"]) ?? 0)
                let explicitMain = dim(st[isRow ? "width" : "height"], base: availMain)
                let basis = Float(explicitMain ?? (grow > 0 ? 0 : (isRow ? fit.width : fit.height)))
                return CraftLayoutFlexItem(basis: basis, grow: grow, shrink: grow > 0 ? 1 : 0, min: .nan, max: .nan, margin_start: 0, margin_end: 0)
            }
            var widths = [Float](repeating: 0, count: items.count)
            var positions = [Float](repeating: 0, count: items.count)
            let justifyCode: UInt32 = ["flex-start": 0, "center": 1, "flex-end": 2, "space-between": 3, "space-around": 4, "space-evenly": 5][nodeStyle["justifyContent"] as? String ?? "flex-start"] ?? 0
            _ = items.withUnsafeBufferPointer { iBuf in
                widths.withUnsafeMutableBufferPointer { wBuf in
                    positions.withUnsafeMutableBufferPointer { pBuf in
                        craft_native_flex_row_justified(Float(availMain), Float(gap), justifyCode, iBuf.baseAddress, items.count, wBuf.baseAddress, pBuf.baseAddress)
                    }
                }
            }
            for (idx, entry) in flowChildren.enumerated() {
                let st = entry.style
                let mainSize = CGFloat(widths[idx])
                let mainPos = CGFloat(positions[idx])
                let crossAvail = isRow ? innerH : innerW
                let fit = entry.view.sizeThatFits(CGSize(width: isRow ? mainSize : innerW, height: isRow ? innerH : mainSize))
                let align = st["alignSelf"] as? String ?? nodeStyle["alignItems"] as? String ?? "stretch"
                let explicitCross = dim(st[isRow ? "height" : "width"], base: crossAvail)
                let crossSize = min(crossAvail, explicitCross ?? (align == "stretch" ? crossAvail : (isRow ? fit.height : fit.width)))
                let crossPos: CGFloat = align == "center" ? (crossAvail - crossSize) / 2 : align == "flex-end" ? (crossAvail - crossSize) : 0
                entry.view.frame = isRow
                    ? CGRect(x: pLeft + mainPos, y: pTop + crossPos, width: mainSize, height: crossSize)
                    : CGRect(x: pLeft + crossPos, y: pTop + mainPos, width: crossSize, height: mainSize)
            }
        }

        // Absolute children (e.g. Modal overlays, StatusDot ping rings, centered ProgressRing labels)
        for entry in childNodes where !entry.view.isHidden && (entry.style["position"] as? String) == "absolute" {
            let st = entry.style
            let l = dim(st["left"], base: bounds.width)
            let r = dim(st["right"], base: bounds.width)
            let t = dim(st["top"], base: bounds.height)
            let b = dim(st["bottom"], base: bounds.height)
            let fit = entry.view.sizeThatFits(bounds.size)
            let w = dim(st["width"], base: bounds.width) ?? ((l != nil && r != nil) ? max(0, bounds.width - l! - r!) : fit.width)
            let h = dim(st["height"], base: bounds.height) ?? ((t != nil && b != nil) ? max(0, bounds.height - t! - b!) : fit.height)
            entry.view.frame = CGRect(x: l ?? (r.map { bounds.width - $0 - w } ?? 0), y: t ?? (b.map { bounds.height - $0 - h } ?? 0), width: w, height: h)
        }
    }

    private func parseTracks(_ raw: Any?, fallback: Int) -> [CraftLayoutGridTrack] {
        if let list = raw as? [[String: Any]], !list.isEmpty {
            return list.map { item in
                let kindStr = item["kind"] as? String ?? "fr"
                let kind: UInt32 = kindStr == "px" ? 1 : kindStr == "auto" ? 2 : 0
                return CraftLayoutGridTrack(
                    kind: kind,
                    value: (item["value"] as? NSNumber)?.floatValue ?? 1,
                    min_px: (item["min"] as? NSNumber)?.floatValue ?? 0,
                    max_px: (item["max"] as? NSNumber)?.floatValue ?? 0
                )
            }
        }
        return (0..<max(1, fallback)).map { _ in CraftLayoutGridTrack(kind: 0, value: 1, min_px: 0, max_px: 0) }
    }
}

/// Top-level native UIKit renderer for Apple TV STX documents.
final class CraftTVRenderer {
    let rootView = UIView()
    var isDarkMode = true
    var onEvent: ((String, String, [String: Any]) -> Void)?
    private var preferredFocus: UIView?
    private var lastDocument: [String: Any]?

    func setDarkMode(_ dark: Bool) {
        isDarkMode = dark
        if let doc = lastDocument { render(document: doc) }
    }

    func preferredFocusView() -> UIView? { preferredFocus }

    func render(document: [String: Any]) {
        lastDocument = document
        preferredFocus = nil
        for sub in rootView.subviews { sub.removeFromSuperview() }
        let built = buildView(from: document)
        built.frame = rootView.bounds
        built.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        rootView.addSubview(built)
        rootView.setNeedsLayout()
    }

    private func resolvedStyle(for node: [String: Any]) -> [String: Any] {
        var style = node["style"] as? [String: Any] ?? [:]
        if let platformStyles = node["platformStyles"] as? [String: [String: Any]] {
            if let nativeStyle = platformStyles["native"] { style.merge(nativeStyle) { _, new in new } }
            if let tvStyle = platformStyles["tvos"] { style.merge(tvStyle) { _, new in new } }
        }
        if isDarkMode, let dark = node["darkStyle"] as? [String: Any] {
            style.merge(dark) { _, new in new }
        }
        if isDarkMode, let platformDark = node["platformDarkStyles"] as? [String: [String: Any]], let tvDark = platformDark["tvos"] {
            style.merge(tvDark) { _, new in new }
        }
        return style
    }

    private func buildView(from node: [String: Any]) -> UIView {
        let type = node["type"] as? String ?? "View"
        let id = node["id"] as? String ?? UUID().uuidString
        let props = node["props"] as? [String: Any] ?? [:]
        let style = resolvedStyle(for: node)
        let children = node["children"] as? [Any] ?? []

        let view: UIView
        switch type {
        case "Text":
            let label = UILabel()
            let text = (props["text"] as? String) ?? children.compactMap { $0 as? String }.joined()
            label.text = text
            label.numberOfLines = (props["numberOfLines"] as? NSNumber)?.intValue ?? 0
            let fontSize = CGFloat((style["fontSize"] as? NSNumber)?.doubleValue ?? 24)
            let weightStr = style["fontWeight"] as? String ?? ""
            let weight: UIFont.Weight = (weightStr == "bold" || weightStr == "700" || weightStr == "800") ? .bold : (weightStr == "600" || weightStr == "500") ? .semibold : .regular
            let variants = style["fontVariant"] as? [String] ?? []
            let family = (style["fontFamily"] as? String ?? "").lowercased()
            if family.contains("mono") {
                label.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: weight)
            } else if variants.contains("tabular-nums") {
                label.font = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: weight)
            } else {
                label.font = UIFont.systemFont(ofSize: fontSize, weight: weight)
            }
            label.textColor = CraftTVColor.parse(style["color"], fallback: isDarkMode ? .white : .black)
            if let align = style["textAlign"] as? String {
                label.textAlignment = align == "center" ? .center : align == "right" ? .right : .left
            }
            view = label

        case "Icon":
            let img = UIImageView()
            img.contentMode = .scaleAspectFit
            let name = props["symbol"] as? String ?? props["name"] as? String ?? "sparkles"
            let size = CGFloat((style["fontSize"] as? NSNumber)?.doubleValue ?? 28)
            img.image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
            img.tintColor = CraftTVColor.parse(style["color"], fallback: .white)
            view = img

        case "Image":
            let img = UIImageView()
            img.contentMode = .scaleAspectFill
            img.clipsToBounds = true
            let uri = (props["source"] as? String) ?? ((props["source"] as? [String: Any])?["uri"] as? String)
            if let uri, let url = URL(string: uri) {
                URLSession.shared.dataTask(with: url) { data, _, _ in
                    if let data, let image = UIImage(data: data) {
                        DispatchQueue.main.async { img.image = image }
                    }
                }.resume()
            }
            view = img

        case "Svg":
            let svg = CraftTVSvgView()
            svg.configure(node)
            view = svg

        case "ActivityIndicator":
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.color = CraftTVColor.parse(style["color"], fallback: .white)
            spinner.startAnimating()
            view = spinner

        case "TextInput":
            let field = UITextField()
            field.text = props["value"] as? String ?? ""
            field.placeholder = props["placeholder"] as? String
            field.textColor = CraftTVColor.parse(style["color"], fallback: .white)
            view = field

        case "SegmentedControl":
            let items = (props["values"] as? [String]) ?? (props["options"] as? [[String: Any]])?.compactMap { $0["label"] as? String } ?? []
            let seg = UISegmentedControl(items: items)
            if let idx = (props["selectedIndex"] as? NSNumber)?.intValue, idx >= 0, idx < items.count {
                seg.selectedSegmentIndex = idx
            }
            view = seg

        default:
            let container = CraftTVContainerView()
            container.nodeId = id
            container.nodeStyle = style
            container.isSafeArea = (type == "SafeAreaView")
            let isInteractive = type == "Pressable" || type == "Button" || type == "Link" || type == "TouchableOpacity" || (props["focusable"] as? Bool == true)
            container.isFocusableNode = isInteractive
            if let scale = (props["focusScale"] as? NSNumber)?.doubleValue ?? (style["focusScale"] as? NSNumber)?.doubleValue {
                container.focusScale = CGFloat(scale)
            }
            if let parallax = props["tvParallax"] as? Bool { container.tvParallax = parallax }
            if props["hasTVPreferredFocus"] as? Bool == true {
                container.hasTVPreferredFocus = true
                preferredFocus = container
            }
            container.onFocusChange = { [weak self] nid, focused in
                self?.onEvent?(nid, focused ? "onFocus" : "onBlur", ["focused": focused])
            }
            container.onPress = { [weak self] nid in
                self?.onEvent?(nid, "onPress", [:])
            }
            container.applyMaterial(props["material"] as? String ?? style["material"] as? String)
            container.applyGradient(style: style)

            for child in children {
                if let childDict = child as? [String: Any] {
                    let childView = buildView(from: childDict)
                    container.addSubview(childView)
                    container.childNodes.append((childView, resolvedStyle(for: childDict)))
                }
            }
            view = container
        }

        applyCommonVisuals(view: view, style: style, props: props)
        return view
    }

    private func applyCommonVisuals(view: UIView, style: [String: Any], props: [String: Any]) {
        if let bg = style["backgroundColor"] {
            view.backgroundColor = CraftTVColor.parse(bg, fallback: .clear)
        }
        if let radius = (style["borderRadius"] as? NSNumber)?.doubleValue {
            view.layer.cornerRadius = CGFloat(radius)
            view.layer.cornerCurve = .continuous
        }
        if let bw = (style["borderWidth"] as? NSNumber)?.doubleValue {
            view.layer.borderWidth = CGFloat(bw)
            if let fv = view as? CraftTVFocusableView { fv.baseBorderWidth = CGFloat(bw) }
        }
        if let bc = style["borderColor"] {
            let color = CraftTVColor.parse(bc, fallback: .clear)
            view.layer.borderColor = color.cgColor
            if let fv = view as? CraftTVFocusableView { fv.baseBorderColor = color }
        }
        if let op = (style["opacity"] as? NSNumber)?.doubleValue {
            view.alpha = CGFloat(op)
        }
        if style["overflow"] as? String == "hidden" {
            view.clipsToBounds = true
        }
        if let label = props["accessibilityLabel"] as? String {
            view.isAccessibilityElement = true
            view.accessibilityLabel = label
        }
        if let anim = style["animation"] as? [String: Any], let name = anim["name"] as? String, !UIAccessibility.isReduceMotionEnabled {
            let dur = max(0.2, ((anim["durationMs"] as? NSNumber)?.doubleValue ?? 1500) / 1000.0)
            if name == "pulse" || name == "shimmer" {
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 1.0; a.toValue = 0.4; a.duration = dur / 2; a.autoreverses = true; a.repeatCount = .infinity
                view.layer.add(a, forKey: "craft.tv.\(name)")
            } else if name == "ping" {
                let s = CABasicAnimation(keyPath: "transform.scale"); s.fromValue = 1.0; s.toValue = 1.85
                let o = CABasicAnimation(keyPath: "opacity"); o.fromValue = 0.7; o.toValue = 0.0
                let g = CAAnimationGroup(); g.animations = [s, o]; g.duration = dur; g.repeatCount = .infinity
                view.layer.add(g, forKey: "craft.tv.ping")
            } else if name == "spin" {
                let a = CABasicAnimation(keyPath: "transform.rotation.z")
                a.fromValue = 0.0; a.toValue = Double.pi * 2; a.duration = dur; a.repeatCount = .infinity
                view.layer.add(a, forKey: "craft.tv.spin")
            }
        }
    }
}
