import AppKit

// The renderer's external network/event boundary. These checks exercise real
// AppKit controls and the real Zig layout ABI without a script engine or data.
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

@main struct LayoutChecks {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { fatalError(message) }
    }
    static func node(_ id: String, _ type: String = "View", _ style: [String: Any] = [:], _ children: [[String: Any]] = [], props: [String: Any] = [:]) -> [String: Any] {
        ["id": id, "type": type, "style": style, "props": props, "children": children]
    }
    static func checkTextLimits(_ renderer: CraftMacRenderer) {
        let paragraph = String(repeating: "A long preview with words that wrap. ", count: 30)
        var metrics: [String: [CGFloat]] = [:]
        for fontSize in [13, 17, 28] as [CGFloat] {
            for width in [90, 180] as [CGFloat] {
                func measure(_ lines: Int, padded: Bool = false, short: Bool = false) -> CGSize {
                    var style: [String: Any] = ["fontSize": fontSize]
                    if padded { style.merge(["paddingTop": 5, "paddingBottom": 7, "paddingLeft": 9, "paddingRight": 11]) { _, new in new } }
                    let text = node("limited-text", "Text", style, props: ["text": short ? "Hi" : paragraph, "numberOfLines": lines])
                    renderer.render(node("root", "View", ["flexGrow": 1], [text]))
                    let box = renderer.boxes["limited-text"]!
                    let result = box.measure(width: width)
                    require(result.width.isFinite && result.height.isFinite && result.height > 0, "Invalid text dimensions")
                    metrics["\(fontSize)-\(width)-\(lines)-\(padded)-\(short)"] = [result.width, result.height]
                    return result
                }
                let unlimited = measure(0), single = measure(1), two = measure(2), three = measure(3)
                require(single.height < two.height && two.height < three.height && three.height < unlimited.height, "Line limits did not cap wrapped text in order")
                let expectedSingle: [CGFloat: CGFloat] = [13: 18, 17: 22, 28: 33]
                require(single.height == expectedSingle[fontSize], "Single-line control height changed")
                require(measure(1, padded: true).height == single.height + 12, "Single-line padding changed the cap")
                require(measure(2, padded: true).height == two.height + 12, "Vertical padding was included in the line cap or applied twice")
                require(measure(0, padded: true).height >= unlimited.height + 12, "Unlimited text lost wrapping or padding")
                let short = measure(0, short: true)
                require(measure(3, short: true).height == short.height && short.height < two.height, "A cap stretched short text to its maximum lines")
                // Changing the cap on the same keyed node must invalidate its measured height.
                require(measure(2).height == two.height && measure(0).height == unlimited.height, "Changing the line limit retained stale measurements")
            }
        }
        if let path = ProcessInfo.processInfo.environment["CRAFT_TEXT_METRICS"] {
            let data = try! JSONSerialization.data(withJSONObject: metrics, options: [.prettyPrinted, .sortedKeys])
            try! data.write(to: URL(fileURLWithPath: path))
        }
    }
    static func checkBoxShadows(_ renderer: CraftMacRenderer) {
        let outer: [String: Any] = ["offsetX": 1, "offsetY": 3, "blurRadius": 10, "spreadDistance": 1, "color": "#000000"]
        let inner: [String: Any] = ["offsetX": 0, "offsetY": -4, "blurRadius": 6, "spreadDistance": -4, "inset": true, "color": "color(display-p3 1 1 1 / 0.25)"]
        func render(_ shadows: [[String: Any]], _ width: CGFloat) -> [CALayer] {
            renderer.render(node("root", "View", ["flexGrow": 1], [
                node("card", "View", ["width": width, "height": 40, "overflow": "hidden", "borderRadius": 10, "boxShadow": shadows])
            ]))
            let box = renderer.boxes["card"]!
            box.layout()
            require(box.bounds.width == width && box.bounds.height == 40, "Shadows changed layout")
            require(box.control!.clipsToBounds, "The shadow unclipped the contents")
            return (box.layer?.sublayers ?? []).filter { $0.name == "boxShadow" }
        }
        let layers = render([outer, inner], 120)
        require(layers.count == 2 && layers.last?.shadowRadius == 5, "Incorrect shadow paint order or blur")
        let inside = layers[0], outside = layers[1]
        let center = CGPoint(x: inside.bounds.midX, y: inside.bounds.midY)
        require(inside.shadowPath?.contains(center) == false, "Inset filled the center")
        require(inside.shadowPath?.contains(CGPoint(x: 1, y: 1)) == true, "Missing inverse caster")
        require(abs((inside.shadowColor?.alpha ?? 0) - 0.25) < 0.001, "Shadow lost P3 opacity")
        let mask = outside.mask as! CAShapeLayer
        require(mask.fillRule == .evenOdd && mask.path?.contains(CGPoint(x: outside.bounds.midX, y: outside.bounds.midY), using: .evenOdd) == false, "Outer shadow darkened a translucent interior")
        require(outside.shadowPath?.boundingBox.width == 122, "Lost spread")
        require(render([outer], 170).first?.shadowPath?.boundingBox.width == 172, "Stale shadow on resize")
        let crisp = render([["offsetX": 0, "offsetY": 0, "spreadDistance": 0.5]], 170).first as! CAShapeLayer
        require(crisp.path?.boundingBox.width == 171 && crisp.shadowPath == nil, "Zero blur must keep a sharp half-point spread")
        // AppKit attaches view-backed layers to the layer tree when the view enters a window.
        let window = NSWindow(contentRect: renderer.root.bounds, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = renderer.root
        defer { window.contentView = nil; window.close() }
        let blended = outer.merging(["blendMode": "plusDarker"]) { _, new in new }
        let mixed = render([blended, inner], 170)
        let card = renderer.boxes["card"]!
        guard let host = card.subviews.first(where: { $0 !== card.control }) else {
            fatalError("Missing native blend host")
        }
        window.orderFrontRegardless()
        window.displayIfNeeded()
        CATransaction.flush()
        require(mixed.count == 1 && host.hitTest(.zero) == nil, "Blended shadows cannot claim input")
        require(host.frame.contains(card.bounds) && host.frame.width > 170, "Spread or blur was clipped")
        guard let order = card.layer?.sublayers, let normal = order.firstIndex(of: mixed[0]),
              let painted = host.layer, let blendedIndex = order.firstIndex(of: painted) else {
            fatalError("Missing blended shadow layer")
        }
        require(normal < blendedIndex, "Incorrect mixed shadow order")
        let lighter = inner.merging(["blendMode": "plusLighter"]) { _, new in new }
        _ = render([lighter, outer], 210)
        require(host.superview === card && host.frame.width >= 210, "Reused blend host did not follow resize")
        _ = render([outer], 170)
        require(host.superview == nil, "Removing blend mode left a stale host")
        require(render([], 170).isEmpty, "Clearing shadows left stale layers")
    }

    static func main() {
        _ = NSApplication.shared
        let runtime = CraftMacRuntime()
        let renderer = CraftMacRenderer(runtime: runtime)
        renderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        checkBoxShadows(renderer)
        let scoped = node("scope", "View", [:], [node("fill", "ScrollView", ["flexGrow": 1])], props: ["data-stx-component-wrapper": true])
        renderer.render(node("root", "View", ["flexGrow": 1], [node("header", "View", ["height": 40]), scoped, node("footer", "View", ["height": 30])]))
        require(abs(renderer.boxes["scope"]!.frame.height - 230) < 1, "A component scope lost its root's flex space")
        require(abs(renderer.boxes["fill"]!.frame.height - 230) < 1, "The native control did not fill its component scope")
        renderer.boxes["scope"]!.control!.layout()
        require(abs(renderer.boxes["fill"]!.frame.height - 230) < 1, "A deferred AppKit flow pass shrank the component root")
        require(renderer.boxes["scope"]!.clipsToBounds && renderer.boxes["fill"]!.control!.clipsToBounds, "A native pane can paint into its neighbor")
        let sidebarScope = node("sidebarScope", "View", [:], [node("sidebarRoot", "View", ["width": 120], [node("sidebar", "ScrollView", ["flexGrow": 1]), node("settings", "View", ["height": 30])])], props: ["data-stx-component-wrapper": true])
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [sidebarScope]))
        renderer.boxes["sidebarScope"]!.control!.layout()
        require(abs(renderer.boxes["sidebarRoot"]!.frame.height - 300) < 1, "A deferred AppKit pass shrank a stretched component root")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("overlay", "View", ["overflow": "visible"]), node("viewport", "ScrollView", ["overflow": "visible"])]))
        require(!renderer.boxes["overlay"]!.clipsToBounds && !renderer.boxes["overlay"]!.control!.clipsToBounds, "Explicit overflow was clipped by the inner flow")
        require(renderer.boxes["viewport"]!.control!.clipsToBounds, "A scroll viewport stopped clipping its content")

        func scrollTree(_ key: Int, _ y: CGFloat) -> [String: Any] {
            var list = node("list", "ScrollView", ["flexGrow": 1], [node("rows", "View", ["height": 900])],
                            props: ["scroll-position": ["key": key, "y": y]])
            list["events"] = ["onScroll": "list-scroll"]
            return node("root", "View", ["flexGrow": 1], [list])
        }
        let scrollRuntime = CraftMacRuntime()
        let scrollRenderer = CraftMacRenderer(runtime: scrollRuntime)
        let scrollWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 300),
                                    styleMask: [.titled], backing: .buffered, defer: false)
        scrollWindow.contentView = scrollRenderer.root
        scrollRenderer.window = scrollWindow
        scrollRenderer.render(scrollTree(1, 150))
        let issueList = scrollRenderer.boxes["list"]!.control as! NSScrollView
        require(issueList.contentView.bounds.minY == 150, "The first scroll position was not applied after layout")
        issueList.contentView.scroll(to: NSPoint(x: 0, y: 210))
        issueList.reflectScrolledClipView(issueList.contentView)
        scrollRenderer.render(scrollTree(1, 150))
        require(issueList.contentView.bounds.minY == 210, "An unchanged scroll position undid the user's scroll")
        func reportedUserScroll() -> Bool {
            guard let (handler, payload) = scrollRuntime.events.last, handler == "list-scroll",
                  let report = payload["nativeEvent"] as? [String: Any],
                  let offset = report["contentOffset"] as? [String: CGFloat] else { return false }
            return offset["y"] == 210 && report["scrollPositionKey"] as? Int == 1
        }
        let scrollDeadline = Date().addingTimeInterval(2)
        while !reportedUserScroll() && Date() < scrollDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        require(reportedUserScroll(), "Expected the clip origin and active position key, got \(scrollRuntime.events)")
        scrollRenderer.render(scrollTree(2, 5000))
        require(issueList.contentView.bounds.minY == 600, "A new scroll position was not clamped to the end of the document")
        scrollRenderer.render(scrollTree(3, 0))
        require(issueList.contentView.bounds.minY == 0, "A new scroll position could not return to the top")
        let wideDocument = node("list", "ScrollView", ["flexGrow": 1], [node("rows", "View", ["height": 900])],
                         props: ["contentContainerStyle": ["minWidth": 960], "showsHorizontalScrollIndicator": true,
                                 "scrollPosition": ["key": 4, "x": 320, "y": 120]])
        scrollRenderer.render(node("root", "View", ["flexGrow": 1], [wideDocument]))
        require(issueList.documentView?.frame.width == 960 && issueList.hasHorizontalScroller, "Wide scroll content was squeezed into the viewport")
        require(issueList.contentView.bounds.origin == CGPoint(x: 320, y: 120), "A wide document must scroll on both axes")
        scrollRenderer.render(scrollTree(5, 0))
        require(!issueList.hasHorizontalScroller && issueList.documentView?.frame.width == issueList.contentSize.width && issueList.contentView.bounds.minX == 0, "Horizontal overflow survived clearing the minimum width")


        func revealTree(_ key: Int, margin: Int = 0) -> [String: Any] {
            let rows = [node("above", "View", ["height": 480]),
                        node("item", "View", ["height": 44], props: ["testID": "selected"]),
                        node("below", "View", ["height": 420])]
            let list = node("list", "ScrollView", ["flexGrow": 1], rows, props: ["scrollTarget": ["id": "selected", "key": key, "margin": margin]])
            return node("root", "View", ["flexGrow": 1], [list])
        }
        scrollRenderer.render(revealTree(1))
        require(issueList.contentView.bounds.maxY >= 524, "Scroll target did not reveal the selected row")
        issueList.contentView.scroll(to: .zero)
        scrollRenderer.render(revealTree(1))
        require(issueList.contentView.bounds.minY == 0, "An unchanged target overrode manual scrolling")
        scrollRenderer.render(revealTree(2))
        require(issueList.contentView.bounds.maxY >= 524, "Changing the target key did not reveal the same row again")

        scrollRenderer.render(revealTree(3, margin: 12))
        require(issueList.contentView.bounds.maxY >= 536, "Reveal did not leave the requested space around the row")

        func fieldHeight(_ value: String, width: CGFloat = 300, grow: Bool = true) -> CGFloat {
            let field = node("title", "TextInput", ["fontSize": 18, "minHeight": 36, "maxHeight": 84],
                             props: ["value": value, "multiline": true, "autoGrow": grow, "bordered": false])
            renderer.render(node("root", "View", ["flexGrow": 1], [field]))
            return renderer.boxes["title"]!.measure(width: width).height
        }
        let short = fieldHeight("A title")
        require(short >= 36 && short < 48 && fieldHeight("") == short, "Single-line editor or minimum height was wrong")
        require(fieldHeight("A title\n") > short, "Trailing newline must reserve a caret row")
        require(fieldHeight("A longer title with wrapping", width: 104) > short, "Editor did not reflow at a narrower width")
        require(fieldHeight(String(repeating: "many words ", count: 20)) == 84, "Editor exceeded its limit")
        require(fieldHeight("Fixed", grow: false) == 48, "Existing multiline controls must keep their default height")

        renderer.render(node("root", "View", ["flexGrow": 1], [node("first", "View", ["height": 100, "flexGrow": 1]), node("second", "View", ["height": 0, "flexGrow": 1])]))
        require(abs(renderer.boxes["first"]!.frame.height - 200) < 1 && abs(renderer.boxes["second"]!.frame.height - 100) < 1, "Explicit flexGrow discarded its auto basis")

        let bubbleScope = node("bubbleScope", "View", [:], [node("bubble", "View", ["height": 32, "marginTop": 8])], props: ["data-stx-component-wrapper": true])
        renderer.render(node("root", "View", ["flexGrow": 1], [node("message", "View", [:], [bubbleScope])]))
        require(renderer.boxes["message"]!.measure(width: 320).height == 40, "A component's outer margin was omitted from its parent's height")

        // Margins on the cross axis offset and narrow a child, in a column and in a row.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("inset", "View", ["height": 20, "marginLeft": 16, "marginRight": 24])]))
        require(renderer.boxes["inset"]!.frame.minX == 16 && abs(renderer.boxes["inset"]!.frame.width - 280) < 1, "Cross-axis margins of a column child were ignored")
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [node("rowInset", "View", ["width": 50, "marginTop": 10, "marginBottom": 30])]))
        require(renderer.boxes["rowInset"]!.frame.minY == 10 && abs(renderer.boxes["rowInset"]!.frame.height - 260) < 1, "Cross-axis margins of a row child were ignored")

        // A shrink-wrapped text is measured wide enough that its last word does not wrap.
        let sized = node("title", "Text", ["fontSize": 22, "fontWeight": "600"], props: ["text": "Sign in to Library"])
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "center"], [sized]))
        require(renderer.boxes["title"]!.frame.height < 40, "A shrink-wrapped title wrapped its last word")

        // A wrapped paragraph gets the height its text field needs to draw every line, insets included:
        // a frame one inset short makes AppKit drop the last line rather than draw part of it.
        for size in [13, 15, 17] as [CGFloat] {
            let paragraph = node("paragraph", "Text", ["fontSize": size], props: ["text": "Your tabs live in the sidebar, sorted into spaces. Pin what you keep, and let Today tidy itself. Ads and trackers are blocked from the start."])
            renderer.render(node("root", "View", ["flexGrow": 1, "padding": 20], [paragraph]))
            let field = renderer.boxes["paragraph"]!.control as! NSTextField
            let needed = field.cell!.cellSize(forBounds: CGRect(x: 0, y: 0, width: field.frame.width, height: 1_000_000)).height
            require(field.frame.height >= needed, "A \(size)pt paragraph was \(field.frame.height)pt tall but needs \(needed)pt, so its last line was not drawn")
        }

        checkTextLimits(renderer)

        // Small badge/pill labels should measure tightly without trailing slack and center vertically inside their pill.
        let pillLabel = node("pill-label", "Text", ["fontSize": 10, "fontWeight": "700"], props: ["text": "1"])
        let pill = node("pill", "View", ["height": 18, "paddingHorizontal": 6, "borderRadius": 999, "alignItems": "center", "justifyContent": "center"], [pillLabel])
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [pill]))
        renderer.boxes["root"]!.layoutSubtreeIfNeeded()
        let pillBox = renderer.boxes["pill"]!
        let pillTextBox = renderer.boxes["pill-label"]!
        let pillField = pillTextBox.control as! NSTextField
        require(pillTextBox.frame.height < 18, "Small badge text should not be inflated to 18pt height, got \(pillTextBox.frame.height)")
        require(pillTextBox.frame.width <= 13, "Single-digit badge text had excess trailing slack: \(pillTextBox.frame.width)")
        let fieldCenterY = pillTextBox.frame.minY + pillField.frame.midY
        require(abs(fieldCenterY - pillBox.bounds.midY) <= 1.0, "Badge text was not vertically centered inside its pill (centerY=\(fieldCenterY), pillMidY=\(pillBox.bounds.midY))")
        let fieldCenterX = pillTextBox.frame.midX
        require(abs(fieldCenterX - pillBox.bounds.midX) <= 0.5, "Badge text was not horizontally centered inside its pill (centerX=\(fieldCenterX), pillMidX=\(pillBox.bounds.midX))")

        let avatar = node("avatar", "View", ["width": 40, "height": 40, "padding": 4, "borderBottomWidth": 1], [
            node("face", "View", ["width": 32, "height": 32]),
            node("badgeScope", "View", [:], [node("badge", "View", ["position": "absolute", "right": 0, "bottom": 0, "width": 16, "height": 16])], props: ["data-stx-component-wrapper": true])
        ])
        renderer.render(node("root", "View", ["flexGrow": 1], [avatar]))
        require(renderer.boxes["avatar"]!.measure(width: 100).height == 40, "An overlay changed the avatar's natural height")
        require(renderer.boxes["badgeScope"]!.frame == CGRect(x: 24, y: 24, width: 16, height: 16), "An anchored badge was put in the normal flow")
        require(renderer.boxes["avatar"]!.edgeBorders["Bottom"]!.frame.height == 1, "The authored edge border was dropped")

        renderer.render(node("root", "View", ["flexGrow": 1], [node("archive", "Button", ["width": 30, "height": 30], props: ["title": "Archive", "symbol": "archivebox", "variant": "toolbar", "iconOnly": true])]))
        let button = renderer.boxes["archive"]!.control as! NSButton
        require(button.title.isEmpty && !button.isBordered && button.image != nil, "An icon toolbar action used a labelled bezel")

        func list(_ count: Int) -> [String: Any] {
            node("root", "View", ["flexGrow": 1], [node("scroll", "ScrollView", ["flexGrow": 1], (0..<count).map { node("row\($0)", "View", ["height": 30]) })])
        }
        renderer.render(list(40))
        let scroll = renderer.boxes["scroll"]!.control as! NSScrollView
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 800))
        renderer.render(list(1))
        require(scroll.contentView.bounds.origin.y == 0, "Filtering a list left its rows above the viewport")
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = renderer.root; renderer.window = window
        func sheetTree(_ height: CGFloat = 200, visible: Bool = true) -> [String: Any] {
            let sheet = node("sheet", "Modal", ["position": "absolute"], [node("sheetContent", "View", ["height": height])], props: ["visible": visible])
            let scope = node("sheetScope", "View", [:], [sheet], props: ["data-stx-component-wrapper": true])
            return node("root", "View", ["flexGrow": 1], [scope])
        }
        let noSheet = node("root", "View", ["flexGrow": 1])
        func updateSheetTree(_ tree: [String: Any]) {
            require(renderer.update(["root"], parentOf: { _ in nil }, node: { _ in tree }), "A sheet change could not be reconciled in place")
        }
        renderer.render(noSheet)
        updateSheetTree(sheetTree())
        require(renderer.sheets["sheet"] != nil, "Inserting a modal in place did not present its sheet")
        let panel = renderer.sheets["sheet"]!
        let sheetBox = renderer.boxes["sheet"]!
        require(window.attachedSheet === panel && sheetBox.window === panel, "The modal was not attached to its native sheet")
        renderer.boxes["sheetScope"]!.control!.layout()
        require(sheetBox.frame.size == CGSize(width: 480, height: 200), "A deferred component pass resized sheet-owned content")
        let originalAppearance = NSApp.appearance
        for name: NSAppearance.Name in [.aqua, .darkAqua, .aqua] {
            NSApp.appearance = NSAppearance(named: name)
            renderer.render(sheetTree())
            require(window.attachedSheet === panel && renderer.sheets["sheet"] === panel && sheetBox.window === panel,
                    "An appearance redraw detached or replaced the active sheet")
            require(panel.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == name, "The sheet did not adopt the new appearance")
        }
        NSApp.appearance = originalAppearance
        panel.contentView = nil
        renderer.render(sheetTree())
        require(window.attachedSheet === panel && sheetBox.window === panel, "A redraw could not restore missing sheet content")
        // Content that arrives after the sheet opened grows it.
        let before = panel.contentRect(forFrameRect: panel.frame).height
        updateSheetTree(sheetTree(500))
        let after = panel.contentRect(forFrameRect: panel.frame).height
        require(after > before + 100, "A sheet stayed the size it opened at after its content grew")
        updateSheetTree(sheetTree(visible: false))
        require(renderer.sheets["sheet"] == nil, "Hiding a modal in place left its native sheet registered")
        updateSheetTree(sheetTree())
        require(renderer.sheets["sheet"] != nil && sheetBox.window === renderer.sheets["sheet"], "Showing the same modal again did not reopen its sheet")
        updateSheetTree(noSheet)
        require(renderer.sheets["sheet"] == nil, "Removing a modal in place left its native sheet registered")
        updateSheetTree(sheetTree())
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        renderer.render(sheetTree())
        require(renderer.boxes["sheet"]!.window === renderer.sheets["sheet"], "Reinserting the modal left a sheet pointing at the discarded view")
        renderer.render(noSheet)
        window.close()

        // Gradients, and the pointer's layers: hover and press apply on top of the style and come off again.
        renderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        let rowStyle: [String: Any] = ["height": 40, "backgroundColor": "#00000000", "borderRadius": 8, "transitionDuration": 120,
            "hoverStyle": ["backgroundColor": "#ffffff66"], "pressStyle": ["opacity": 0.7]]
        renderer.render(node("root", "View", ["flexGrow": 1, "gradientDirection": "to-br", "gradientFrom": "#3b5bfd", "gradientVia": "#5b6cff", "gradientTo": "#2a3bd8"], [node("row", "View", rowStyle)]))
        let painted = renderer.boxes["root"]!
        require(painted.gradient?.colors?.count == 3, "A gradient lost a stop")
        require(painted.gradient?.startPoint == CGPoint(x: 0, y: 0) && painted.gradient?.endPoint == CGPoint(x: 1, y: 1), "A to-br gradient runs the wrong way")
        require(painted.layer?.sublayers?.first === painted.gradient, "A gradient is not under the box's content")
        let row = renderer.boxes["row"]!
        require(row.hoverArea != nil, "A box with hover styles does not track the pointer")
        func alpha(_ color: CGColor?) -> CGFloat { NSColor(cgColor: color!)!.alphaComponent }
        require(alpha(row.layer?.backgroundColor) < 0.01, "The resting background is wrong")
        row.hovering = true; row.applyAppearance(animated: false)
        require(abs(alpha(row.layer?.backgroundColor) - 0.4) < 0.01, "Hovering did not apply hoverStyle")
        row.pressing = true; row.applyAppearance(animated: false)
        require(abs(row.alphaValue - 0.7) < 0.01, "Pressing did not apply pressStyle")
        row.hovering = false; row.pressing = false; row.applyAppearance(animated: true)
        require(alpha(row.layer?.backgroundColor) < 0.01, "Leaving did not restore the background")
        // A rounded card that clips its content and casts a shadow clips one level in.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("card", "View", ["flexGrow": 1, "borderRadius": 12, "overflow": "hidden", "shadowOpacity": 0.2, "shadowRadius": 10], [node("page", "View", ["flexGrow": 1])])]))
        renderer.boxes["root"]!.layoutSubtreeIfNeeded()
        let card = renderer.boxes["card"]!
        require(card.layer?.masksToBounds == false && card.layer?.shadowOpacity ?? 0 > 0, "A card clipped away its own shadow")
        require(card.control?.layer?.masksToBounds == true && abs((card.control?.layer?.cornerRadius ?? 0) - 12) < 0.5, "A card with a shadow no longer clips its content to its corners")
        require(card.layer?.shadowPath != nil, "A shadow has no explicit path")
        // Drag and drop: a drop target registers, reports before/after/inside, and reads what a drag carries.
        var rowNode = node("dropRow", "Pressable", ["height": 40], props: ["draggable": true, "dragData": ["id": "t1"], "dropInside": true])
        rowNode["events"] = ["onDrop": "h1", "onDragOver": "h2", "onHoverChange": "h3", "onPress": "h4"]
        renderer.render(node("root", "View", ["flexGrow": 1], [rowNode]))
        renderer.boxes["root"]!.layoutSubtreeIfNeeded()
        let target = renderer.boxes["dropRow"]!
        require(target.registeredDraggedTypes.contains(CraftMacBox.dragType) && target.registeredDraggedTypes.contains(.URL), "A drop target did not register for drags")
        require(target.hoverArea != nil, "onHoverChange does not track the pointer")
        require(target.dropPosition(at: CGPoint(x: 5, y: 2)) == "before" && target.dropPosition(at: CGPoint(x: 5, y: 20)) == "inside" && target.dropPosition(at: CGPoint(x: 5, y: 38)) == "after", "Drop positions are wrong")
        let board = NSPasteboard(name: NSPasteboard.Name("org.craft-native.fixture.\(ProcessInfo.processInfo.processIdentifier)"))
        board.clearContents()
        let item = NSPasteboardItem()
        item.setData(try! JSONSerialization.data(withJSONObject: ["data": ["id": "t1"]]), forType: CraftMacBox.dragType)
        item.setString("https://stacksjs.com/", forType: .URL)
        board.writeObjects([item])
        let payload = target.dropPayload(board, position: "after")
        require((payload["data"] as? [String: Any])?["id"] as? String == "t1" && payload["internal"] as? Bool == true, "A drop lost the drag's data")
        require((payload["urls"] as? [String])?.first == "https://stacksjs.com/", "A drop lost the link it carried")
        board.releaseGlobally()
        renderer.render(node("root", "View", ["flexGrow": 1], [node("dropRow", "Pressable", ["height": 40])]))
        require(renderer.boxes["dropRow"]!.registeredDraggedTypes.isEmpty, "A box kept accepting drops after its drop handlers went")

        renderer.render(node("root", "View", ["flexGrow": 1], [node("row", "View", ["height": 40])]))
        require(renderer.boxes["root"]!.gradient == nil, "A gradient stayed after its classes went")
        require(renderer.boxes["row"]!.hoverArea == nil, "A box kept tracking the pointer after its hover styles went")

        // A measurement is remembered through a layout pass and forgotten when anything changes.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("column", "View", [:], [node("grow", "Text", ["fontSize": 13], props: ["text": "Short"])])]))
        let shortHeight = renderer.boxes["column"]!.frame.height
        renderer.render(node("root", "View", ["flexGrow": 1], [node("column", "View", [:], [node("grow", "Text", ["fontSize": 13], props: ["text": String(repeating: "Much longer words that wrap ", count: 12)])])]))
        require(renderer.boxes["column"]!.frame.height > shortHeight * 2, "A remembered measurement outlived a change of text")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("column", "View", [:], [node("a", "View", ["height": 20]), node("b", "View", ["height": 20]), node("c", "View", ["height": 20])])]))
        require(abs(renderer.boxes["column"]!.frame.height - 60) < 1, "A remembered measurement outlived new children")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("column", "View", [:], [node("a", "View", ["height": 20]), node("b", "View", ["height": 20, "display": "none"])])]))
        require(abs(renderer.boxes["column"]!.frame.height - 20) < 1, "A remembered measurement outlived a hidden child")
        // Rows inside columns inside rows: each box is measured a few times per pass, not once per path through its ancestors.
        func nested(_ depth: Int) -> [String: Any] {
            depth == 0 ? node("leaf", "Text", [:], props: ["text": "Leaf"])
                : node("level\(depth)", "View", depth % 2 == 0 ? ["flexDirection": "row"] : [:], [nested(depth - 1), node("side\(depth)", "Text", [:], props: ["text": "Side \(depth)"])])
        }
        CraftMacBox.measuredCount = 0
        renderer.render(node("root", "View", ["flexGrow": 1], [nested(14)]))
        require(CraftMacBox.measuredCount < 30 * 12, "A 30-box tree took \(CraftMacBox.measuredCount) measurements")
        require(renderer.boxes["leaf"]!.frame.width > 0 && renderer.boxes["side14"]!.frame.height > 0, "The nested tree was not laid out")

        // A batch is drawn where it changed: the changed row and the rows inserted under a list,
        // and nothing else reconfigured or measured again.
        var tree: [String: [String: Any]] = [:]
        var parents: [String: String] = [:]
        func listNode(_ ids: [String], label: (String) -> String) -> [String: Any] {
            let rows = ids.map { node($0, "Text", ["height": 20], props: ["text": label($0)]) }
            for row in rows { tree[row["id"] as! String] = row; parents[row["id"] as! String] = "list" }
            let list = node("list", "View", [:], rows); tree["list"] = list; parents["list"] = "root"
            let root = node("root", "View", ["flexGrow": 1], [node("header", "View", ["height": 30]), list]); tree["root"] = root
            return root
        }
        renderer.render(listNode(["r1", "r2", "r3"]) { "Row \($0)" })
        let untouched = renderer.boxes["header"]!
        CraftMacBox.measuredCount = 0
        _ = listNode(["r1", "r2", "r3"]) { $0 == "r2" ? "Changed" : "Row \($0)" }
        require(renderer.update(["r2"], parentOf: { parents[$0] }, node: { tree[$0] }), "A row's change could not be drawn in place")
        require((renderer.boxes["r2"]!.control as? NSTextField)?.stringValue == "Changed", "An in-place update did not reach the row")
        require(renderer.boxes["header"] === untouched && CraftMacBox.measuredCount < 12, "An in-place update measured \(CraftMacBox.measuredCount) boxes")
        _ = listNode(["r1", "r2", "r3", "r4"]) { "Row \($0)" }
        require(renderer.update(["r4", "list"], parentOf: { parents[$0] }, node: { tree[$0] }), "An inserted row could not be drawn in place")
        require(abs(renderer.boxes["r4"]!.frame.minY - renderer.boxes["r3"]!.frame.minY - 20) < 1, "An inserted row was not laid out after its siblings")
        _ = listNode(["r1", "r4"]) { "Row \($0)" }
        require(renderer.update(["list"], parentOf: { parents[$0] }, node: { tree[$0] }), "Removed rows could not be drawn in place")
        require(renderer.boxes["r2"] == nil && renderer.boxes["r3"] == nil && abs(renderer.boxes["r4"]!.frame.minY - renderer.boxes["r1"]!.frame.minY - 20) < 1, "Removed rows stayed drawn")
        let empty = CraftMacRenderer(runtime: runtime)
        require(!empty.update(["r1"], parentOf: { parents[$0] }, node: { tree[$0] }), "An update with nothing drawn did not ask for a full render")

        // Flows inside flows are laid out in AppKit's one pass, not a nested pass per box: after a render
        // and after the window resizes, the innermost box has the space its ancestors leave it.
        renderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [
            node("pane", "View", ["flexGrow": 1], [node("inner", "View", ["flexGrow": 1, "padding": 10], [node("deep", "View", ["flexGrow": 1])])]),
            node("rail", "View", ["width": 20])
        ]))
        require(renderer.boxes["deep"]!.frame.size == CGSize(width: 280, height: 280), "A nested flow was not laid out with its parents")
        renderer.root.frame = CGRect(x: 0, y: 0, width: 420, height: 200); renderer.root.layoutSubtreeIfNeeded()
        require(renderer.boxes["deep"]!.frame.size == CGSize(width: 380, height: 180), "A resize left a nested flow at its old size")
        renderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 300); renderer.root.layoutSubtreeIfNeeded()

        // A button is set up as NSButton(title:target:action:) sets one up, without the sizeToFit it ends with.
        func archived(_ view: NSView) -> String {
            let coder = NSKeyedArchiver(requiringSecureCoding: false); view.encode(with: coder); coder.finishEncoding()
            let plist = try! PropertyListSerialization.propertyList(from: coder.encodedData, format: nil)
            return "\(plist)".replacingOccurrences(of: "0x[0-9a-f]+", with: "0x", options: .regularExpression)
        }
        let freshButton = CraftMacBox(id: "fresh", kind: "Button", renderer: renderer)
        let madeButton = freshButton.control as! NSButton; madeButton.removeFromSuperview()
        let referenceButton = NSButton(title: "", target: freshButton, action: #selector(CraftMacBox.pressed)); referenceButton.bezelStyle = .rounded
        referenceButton.clipsToBounds = true // as the box sets every control
        referenceButton.frame = madeButton.frame
        require(archived(madeButton) == archived(referenceButton), "A button was not set up as NSButton(title:target:action:) sets one up")

        // Icons of one symbol share an image, so it is rasterized once; a different description is its own image.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("star1", "Icon", [:], props: ["symbol": "star"]), node("star2", "Icon", [:], props: ["symbol": "star"]),
            node("star3", "Icon", [:], props: ["symbol": "star", "accessibilityLabel": "Favorite"]),
            node("starButton1", "Button", [:], props: ["symbol": "star", "iconOnly": true]), node("starButton2", "Button", [:], props: ["symbol": "star", "iconOnly": true])]))
        let starImage = (renderer.boxes["star1"]!.control as! NSImageView).image
        require(starImage != nil && starImage === (renderer.boxes["star2"]!.control as! NSImageView).image, "Two icons of one symbol drew separate images")
        let labelled = (renderer.boxes["star3"]!.control as! NSImageView).image
        require(labelled !== starImage && labelled?.accessibilityDescription == "Favorite", "An icon's description reached another icon's image")
        let buttonStar = (renderer.boxes["starButton1"]!.control as! NSButton).image
        require(buttonStar != nil && buttonStar === (renderer.boxes["starButton2"]!.control as! NSButton).image, "Two icon-only buttons of one symbol drew separate images")

        // A control's own size is asked once a pass and asked again after it changes.
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [node("go", "Button", [:], props: ["title": "Go"])]))
        let shortButton = renderer.boxes["go"]!.frame.width
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [node("go", "Button", [:], props: ["title": "Go somewhere much further away"])]))
        require(renderer.boxes["go"]!.frame.width > shortButton + 60, "A button kept the size its old title measured")
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [node("go", "Button", ["width": 50, "height": 22], props: ["title": "Go somewhere much further away"])]))
        require(renderer.boxes["go"]!.frame.size == CGSize(width: 50, height: 22), "A button its style sizes in full took its own size")

        // New views join the window top down, after their parent; a component's zIndex (its root's) still
        // raises it, and a box moved under a sibling's subtree in one render stays where it moved.
        let raisedScope = node("raisedScope", "View", [:], [node("raisedRoot", "View", ["position": "absolute", "zIndex": 2, "top": 0, "left": 0, "width": 10, "height": 10])], props: ["data-stx-component-wrapper": true])
        renderer.render(node("root", "View", ["flexGrow": 1], [raisedScope, node("under", "View", ["flexGrow": 1])]))
        require(renderer.boxes["root"]!.flow!.subviews.last === renderer.boxes["raisedScope"], "A component whose root has a zIndex was not drawn above its siblings")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("outer", "View", [:], [node("moving", "View", ["height": 10]), node("holder", "View", [:])])]))
        renderer.render(node("root", "View", ["flexGrow": 1], [node("outer", "View", [:], [node("holder", "View", [:], [node("moving", "View", ["height": 10])])])]))
        require(renderer.boxes["moving"]!.superview === renderer.boxes["holder"]!.flow, "A box moved into a sibling's subtree was dropped")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("outer", "View", [:], [node("moving", "View", ["height": 10]), node("holder", "View", [:])])]))
        require(renderer.boxes["moving"]!.superview === renderer.boxes["outer"]!.flow, "A box moved out to its grandparent was dropped")

        // An edge border's layer is made when it first shows, above the box's content, and hidden when it goes.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("plainEdge", "View", ["height": 20]), node("ruledEdge", "View", ["height": 20, "borderBottomWidth": 1])]))
        require(renderer.boxes["plainEdge"]!.edgeBorders.isEmpty, "A box without edge borders made layers for them")
        require(renderer.boxes["ruledEdge"]!.edgeBorders.count == 1 && renderer.boxes["ruledEdge"]!.edgeBorders["Bottom"]?.isHidden == false, "An edge border was not drawn")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("plainEdge", "View", ["height": 20, "borderTopWidth": 2])]))
        renderer.root.layoutSubtreeIfNeeded()
        let lateEdge = renderer.boxes["plainEdge"]!
        require(lateEdge.layer?.sublayers?.last === lateEdge.edgeBorders["Top"] && lateEdge.edgeBorders["Top"]?.isHidden == false, "A border that appeared later was not drawn above the box's content")
        require(lateEdge.edgeBorders["Top"]!.frame.height == 2, "A border that appeared later was not laid out")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("plainEdge", "View", ["height": 20])]))
        require(lateEdge.edgeBorders["Top"]?.isHidden == true, "An edge border stayed after its width went")

        require(runtime.errors.isEmpty, "The renderer reported an unsupported control")
        print("PASS native component sizing, text limits, overlays, borders, toolbar actions, filtered scrolling, gradients, pointer styles, remembered measurements, in-place updates, one-pass nested layout, buttons, shared symbols, control sizes, top-down attachment and edge borders")
    }
}
