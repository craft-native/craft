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

        // #665: transformOrigin (`layer.anchorPoint` with frame compensation) and 3D perspective (`m34`).
        func close(_ a: CGFloat, _ b: CGFloat, _ tol: CGFloat = 0.05) -> Bool { abs(a - b) <= tol }
        func originBox(width: CGFloat = 100, height: CGFloat = 40, extra: [String: Any]) -> [String: Any] {
            var style: [String: Any] = ["position": "absolute", "left": 20, "top": 30, "width": width, "height": height, "backgroundColor": "#111827"]
            for (k, v) in extra { style[k] = v }
            return node("root", "View", ["flexGrow": 1], [node("originBox", "View", style)])
        }
        renderer.render(originBox(extra: ["transformOrigin": "top right", "transform": [["scale": 0.5]]]))
        renderer.root.layoutSubtreeIfNeeded()
        let originView = renderer.boxes["originBox"]!
        let originLayer = originView.layer!
        require(close(originLayer.anchorPoint.x, 1.0, 0.001) && close(originLayer.anchorPoint.y, 0.0, 0.001), "macOS transformOrigin 'top right' did not map to anchorPoint (1, 0)")
        require(close(originLayer.frame.minX, 70) && close(originLayer.frame.minY, 30) && close(originLayer.frame.width, 50) && close(originLayer.frame.height, 20), "macOS top-right 0.5x scale drifted from its pinned corner: \(originLayer.frame)")

        renderer.render(originBox(extra: ["transformOrigin": "25% 75%"]))
        renderer.root.layoutSubtreeIfNeeded()
        require(close(originLayer.anchorPoint.x, 0.25, 0.001) && close(originLayer.anchorPoint.y, 0.75, 0.001), "macOS percentage transformOrigin did not update anchorPoint")
        require(close(originLayer.frame.minX, 20) && close(originLayer.frame.minY, 30) && close(originLayer.frame.width, 100) && close(originLayer.frame.height, 40), "macOS transformOrigin change shifted the untransformed frame: \(originLayer.frame)")

        renderer.render(originBox(width: 200, height: 40, extra: ["transformOrigin": "20px 10px"]))
        renderer.root.layoutSubtreeIfNeeded()
        require(close(originLayer.anchorPoint.x, 0.1, 0.001) && close(originLayer.anchorPoint.y, 0.25, 0.001), "macOS point-offset transformOrigin did not resolve against resized bounds")
        require(close(originLayer.frame.minX, 20) && close(originLayer.frame.minY, 30) && close(originLayer.frame.width, 200) && close(originLayer.frame.height, 40), "macOS resized point-offset transformOrigin shifted frame: \(originLayer.frame)")

        let cos30 = cos(CGFloat.pi / 6)
        renderer.render(originBox(extra: ["perspective": 800, "transform": [["rotateY": "30deg"]]]))
        renderer.root.layoutSubtreeIfNeeded()
        require(close(originLayer.transform.m34, cos30 * (-1.0 / 800.0), 0.0001) && abs(originLayer.transform.m14) > 0.0001, "macOS 3D perspective did not apply m34 foreshortening")

        renderer.render(originBox(extra: ["perspective": 800, "transform": [["perspective": 500], ["rotateY": "30deg"]]]))
        renderer.root.layoutSubtreeIfNeeded()
        require(close(originLayer.transform.m34, cos30 * (-1.0 / 500.0), 0.0001), "macOS inline transform perspective did not override top-level perspective")

        renderer.render(originBox(extra: ["perspective": -200, "transform": [["rotateY": "30deg"]]]))
        renderer.root.layoutSubtreeIfNeeded()
        require(close(originLayer.transform.m34, 0, 0.00001) && close(originLayer.transform.m14, 0, 0.00001), "macOS non-positive perspective was not rejected")

        // #666: generic continuous onPan (began/changed/ended/cancelled + velocity + axis lock)
        // and continuous hover/pointer tracking (NSTrackingArea .mouseMoved, coordinates + normalizedX/Y).
        let gestureRuntime = CraftMacRuntime()
        let gestureRenderer = CraftMacRenderer(runtime: gestureRuntime)
        let gestureWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 300),
                                     styleMask: [.titled], backing: .buffered, defer: false)
        gestureWindow.contentView = gestureRenderer.root
        gestureRenderer.window = gestureWindow

        var hoverCard = node("hoverCard", "Pressable", ["position": "absolute", "left": 20, "top": 40, "width": 200, "height": 100])
        hoverCard["events"] = [
            "onHoverChange": "hover-change",
            "onHoverMove": "hover-move",
            "onPointerMove": "pointer-move",
            "onPan": "pan-card",
            "onPress": "press-card",
        ]
        gestureRenderer.render(node("root", "View", ["flexGrow": 1], [hoverCard]))
        gestureRenderer.root.layoutSubtreeIfNeeded()
        let cardBox = gestureRenderer.boxes["hoverCard"]!
        require(cardBox.hoverArea != nil && cardBox.hoverArea!.options.contains(.mouseMoved), "macOS onHoverMove/onPointerMove did not enable .mouseMoved tracking area")

        func winPoint(_ localX: CGFloat, _ localY: CGFloat) -> NSPoint {
            cardBox.convert(NSPoint(x: localX, y: localY), to: nil)
        }
        func makeMouse(_ type: NSEvent.EventType, localX: CGFloat, localY: CGFloat, timestamp: TimeInterval) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: winPoint(localX, localY), modifierFlags: [], timestamp: timestamp,
                               windowNumber: gestureWindow.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        func makeEnterExit(_ type: NSEvent.EventType, localX: CGFloat, localY: CGFloat, timestamp: TimeInterval) -> NSEvent {
            NSEvent.enterExitEvent(with: type, location: winPoint(localX, localY), modifierFlags: [], timestamp: timestamp,
                                   windowNumber: gestureWindow.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        }

        // Hover enter -> move -> exit emits coordinates and normalized [0, 1] ratios.
        cardBox.mouseEntered(with: makeEnterExit(.mouseEntered, localX: 50, localY: 25, timestamp: 1.0))
        cardBox.mouseMoved(with: makeMouse(.mouseMoved, localX: 150, localY: 75, timestamp: 1.05))
        cardBox.mouseExited(with: makeEnterExit(.mouseExited, localX: 200, localY: 100, timestamp: 1.1))
        let hoverChanges = gestureRuntime.events.filter { $0.0 == "hover-change" }
        require(hoverChanges.count == 2 && hoverChanges[0].1["hovered"] as? Bool == true && hoverChanges[1].1["hovered"] as? Bool == false,
                "macOS onHoverChange did not emit enter/exit pair")
        require(close(hoverChanges[0].1["x"] as? CGFloat ?? -1, 50) && close(hoverChanges[0].1["normalizedX"] as? CGFloat ?? -1, 0.25)
                && close(hoverChanges[0].1["normalizedY"] as? CGFloat ?? -1, 0.25),
                "macOS onHoverChange did not include local and normalized cursor coordinates: \(hoverChanges[0].1)")
        let hoverMoves = gestureRuntime.events.filter { $0.0 == "hover-move" }
        require(hoverMoves.count == 3 && hoverMoves[0].1["state"] as? String == "began"
                && hoverMoves[1].1["state"] as? String == "changed" && hoverMoves[2].1["state"] as? String == "ended",
                "macOS onHoverMove lifecycle mismatch: \(hoverMoves)")
        require(close(hoverMoves[1].1["x"] as? CGFloat ?? -1, 150) && close(hoverMoves[1].1["y"] as? CGFloat ?? -1, 75)
                && close(hoverMoves[1].1["normalizedX"] as? CGFloat ?? -1, 0.75) && close(hoverMoves[1].1["normalizedY"] as? CGFloat ?? -1, 0.75),
                "macOS onHoverMove coordinates mismatch: \(hoverMoves[1].1)")

        // Continuous onPan emits began/changed/ended with downward-positive translationY & velocity, and suppresses onPress.
        gestureRuntime.events.removeAll()
        cardBox.mouseDown(with: makeMouse(.leftMouseDown, localX: 40, localY: 20, timestamp: 2.0))
        cardBox.mouseDragged(with: makeMouse(.leftMouseDragged, localX: 60, localY: 35, timestamp: 2.05))
        cardBox.mouseDragged(with: makeMouse(.leftMouseDragged, localX: 100, localY: 65, timestamp: 2.10))
        cardBox.mouseUp(with: makeMouse(.leftMouseUp, localX: 100, localY: 65, timestamp: 2.12))
        let panEvents = gestureRuntime.events.filter { $0.0 == "pan-card" }
        require(panEvents.count == 3 && panEvents[0].1["state"] as? String == "began"
                && panEvents[1].1["state"] as? String == "changed" && panEvents[2].1["state"] as? String == "ended",
                "macOS onPan lifecycle mismatch: \(panEvents)")
        require(close(panEvents[1].1["translationX"] as? CGFloat ?? 0, 60) && close(panEvents[1].1["translationY"] as? CGFloat ?? 0, 45),
                "macOS onPan translation mismatch: \(panEvents[1].1)")
        require((panEvents[1].1["velocityX"] as? CGFloat ?? 0) > 200 && (panEvents[1].1["velocityY"] as? CGFloat ?? 0) > 150,
                "macOS onPan velocity mismatch: \(panEvents[1].1)")
        require(!gestureRuntime.events.contains(where: { $0.0 == "press-card" }),
                "macOS onPress fired even though onPan consumed the drag")

        // Click without dragging still fires deferred onPress.
        gestureRuntime.events.removeAll()
        cardBox.mouseDown(with: makeMouse(.leftMouseDown, localX: 50, localY: 50, timestamp: 3.0))
        cardBox.mouseUp(with: makeMouse(.leftMouseUp, localX: 50, localY: 50, timestamp: 3.05))
        require(gestureRuntime.events.contains(where: { $0.0 == "press-card" }) && !gestureRuntime.events.contains(where: { $0.0 == "pan-card" }),
                "macOS stationary click on a pan-enabled view did not fire onPress")

        // Axis lock (`panAxis: "horizontal"`) rejects vertical drags and cancels active pan when disabled mid-drag.
        var axisCard = node("hoverCard", "Pressable", ["position": "absolute", "left": 20, "top": 40, "width": 200, "height": 100], props: ["panAxis": "horizontal"])
        axisCard["events"] = ["onPan": "pan-card"]
        gestureRenderer.render(node("root", "View", ["flexGrow": 1], [axisCard]))
        gestureRenderer.root.layoutSubtreeIfNeeded()
        require(cardBox.hoverArea == nil, "macOS kept hover tracking area after hover/pointer handlers were removed")
        gestureRuntime.events.removeAll()
        cardBox.mouseDown(with: makeMouse(.leftMouseDown, localX: 50, localY: 20, timestamp: 4.0))
        cardBox.mouseDragged(with: makeMouse(.leftMouseDragged, localX: 51, localY: 50, timestamp: 4.05))
        cardBox.mouseUp(with: makeMouse(.leftMouseUp, localX: 51, localY: 50, timestamp: 4.10))
        require(gestureRuntime.events.isEmpty, "macOS horizontal panAxis fired on a vertical drag: \(gestureRuntime.events)")

        cardBox.mouseDown(with: makeMouse(.leftMouseDown, localX: 50, localY: 50, timestamp: 5.0))
        cardBox.mouseDragged(with: makeMouse(.leftMouseDragged, localX: 80, localY: 52, timestamp: 5.05))
        var disabledCard = node("hoverCard", "Pressable", ["position": "absolute", "left": 20, "top": 40, "width": 200, "height": 100], props: ["panEnabled": false])
        disabledCard["events"] = ["onPan": "pan-card"]
        gestureRenderer.render(node("root", "View", ["flexGrow": 1], [disabledCard]))
        let cancelledPans = gestureRuntime.events.filter { $0.0 == "pan-card" }
        require(cancelledPans.count == 2 && cancelledPans[0].1["state"] as? String == "began" && cancelledPans[1].1["state"] as? String == "cancelled",
                "macOS disabling panEnabled mid-drag did not emit cancelled: \(cancelledPans)")

        // craft.animation.next() (#664): staying-view transform, cornerRadius, bounds.size, opacity,
        // backgroundColor, shared transitionID morph, Reduce Motion, hostile options, and transitionDuration.
        let badSpec = CraftMacAnimationSpec(["duration": Double.nan, "bounce": true, "curve": "bogus"])
        require(close(CGFloat(badSpec.duration), 0.35) && close(badSpec.bounce, 0) && badSpec.curve == "spring",
                "CraftMacAnimationSpec failed hostile option fallback")
        let highSpec = CraftMacAnimationSpec(["duration": 999.0, "bounce": 9.0, "curve": "easeInOut"])
        require(close(CGFloat(highSpec.duration), 1.0) && close(highSpec.bounce, 0.5) && highSpec.curve == "easeInOut",
                "CraftMacAnimationSpec failed upper clamp")
        let lowSpec = CraftMacAnimationSpec(["duration": -5.0, "bounce": -1.0, "curve": "linear"])
        require(close(CGFloat(lowSpec.duration), 0.1) && close(lowSpec.bounce, 0) && lowSpec.curve == "linear",
                "CraftMacAnimationSpec failed lower clamp")

        let animRuntime = CraftMacRuntime()
        let animRenderer = CraftMacRenderer(runtime: animRuntime)
        let animWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 240),
                                  styleMask: [.titled], backing: .buffered, defer: false)
        animRenderer.window = animWindow
        animRenderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        animWindow.contentView = animRenderer.root
        let initialMorph = node("morphBtn", "View", [
            "position": "absolute", "left": 20, "top": 40, "width": 180, "height": 48,
            "borderRadius": 10, "opacity": 1.0, "backgroundColor": "#111827",
            "gradientDirection": "to-r", "gradientFrom": "#111827", "gradientTo": "#1f2937",
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [initialMorph]))
        animRenderer.root.layoutSubtreeIfNeeded()
        let morphBox = animRenderer.boxes["morphBtn"]!
        require(close(morphBox.layer?.cornerRadius ?? -1, 10), "Initial morph cornerRadius was not applied")

        animRenderer.beginAnimatedChange(["duration": 0.35, "curve": "spring", "bounce": 0.25], reduceMotion: false)
        let morphedCircle = node("morphBtn", "View", [
            "position": "absolute", "left": 86, "top": 40, "width": 48, "height": 48,
            "borderRadius": 24, "opacity": 0.72, "backgroundColor": "#2563eb",
            "transform": [["scale": 0.92]],
            "gradientDirection": "to-r", "gradientFrom": "#2563eb", "gradientTo": "#1d4ed8",
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [morphedCircle]))
        require(morphBox.layer?.animation(forKey: "craft.change.bounds.size") is CASpringAnimation,
                "macOS craft.animation.next() did not spring-animate bounds.size")
        let radiusAnim = morphBox.layer?.animation(forKey: "craft.change.cornerRadius") as? CASpringAnimation
        require(radiusAnim != nil && close((radiusAnim?.fromValue as? CGFloat) ?? -1, 10) && close((radiusAnim?.toValue as? CGFloat) ?? -1, 24),
                "macOS craft.animation.next() did not spring-animate cornerRadius from 10 to 24")
        require(morphBox.gradient?.animation(forKey: "craft.change.cornerRadius") is CASpringAnimation,
                "macOS craft.animation.next() did not animate gradient sublayer cornerRadius")
        require(morphBox.layer?.animation(forKey: "craft.change.transform") is CASpringAnimation,
                "macOS craft.animation.next() did not spring-animate staying-view transform")
        let opacityAnim = morphBox.layer?.animation(forKey: "craft.change.opacity") as? CABasicAnimation
        require(opacityAnim != nil && !(opacityAnim is CASpringAnimation),
                "macOS craft.animation.next() opacity animation must be non-spring CABasicAnimation")
        let bgAnim = morphBox.layer?.animation(forKey: "craft.change.backgroundColor") as? CABasicAnimation
        require(bgAnim != nil && !(bgAnim is CASpringAnimation),
                "macOS craft.animation.next() backgroundColor animation must be non-spring CABasicAnimation")
        require(morphBox.layer?.animation(forKey: "craft.change.position") == nil,
                "macOS symmetric center morph spuriously animated position despite unchanged center")

        // Interrupting / finishing removes all craft.change.* animations cleanly.
        animRenderer.finishActiveAnimation()
        require(morphBox.layer?.animation(forKey: "craft.change.cornerRadius") == nil
                && morphBox.layer?.animation(forKey: "craft.change.transform") == nil,
                "macOS finishActiveAnimation() left stale craft.change animations on layer")

        // Changing transformOrigin alone during craft.animation.next() must not spuriously animate position.
        let originBefore = node("morphBtn", "View", [
            "position": "absolute", "left": 20, "top": 40, "width": 100, "height": 50,
            "transformOrigin": "top left", "transform": [["scale": 1.0]],
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [originBefore]))
        animRenderer.root.layoutSubtreeIfNeeded()
        animRenderer.beginAnimatedChange(["duration": 0.3, "curve": "spring"], reduceMotion: false)
        let originAfter = node("morphBtn", "View", [
            "position": "absolute", "left": 20, "top": 40, "width": 100, "height": 50,
            "transformOrigin": "bottom right", "transform": [["scale": 1.0]],
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [originAfter]))
        require(morphBox.layer?.animation(forKey: "craft.change.position") == nil
                && morphBox.layer?.animation(forKey: "craft.change.bounds.size") == nil,
                "macOS transformOrigin-only change spuriously animated position or bounds.size")

        // Partial subtree update(...) commits pending craft.animation.next() and respects linear curve.
        animRenderer.beginAnimatedChange(["duration": 0.25, "curve": "linear"], reduceMotion: false)
        let updatedMorph = node("morphBtn", "View", [
            "position": "absolute", "left": 20, "top": 40, "width": 100, "height": 50,
            "borderRadius": 20, "opacity": 0.5, "transform": [["rotate": "15deg"]],
        ])
        let updatedRoot = node("root", "View", ["flexGrow": 1], [updatedMorph])
        let updatedInPlace = animRenderer.update(["morphBtn"], parentOf: { $0 == "morphBtn" ? "root" : nil }, node: { $0 == "morphBtn" ? updatedMorph : updatedRoot })
        require(updatedInPlace, "macOS in-place update returned false for morphBtn")
        let linearRadius = morphBox.layer?.animation(forKey: "craft.change.cornerRadius") as? CABasicAnimation
        let linearTransform = morphBox.layer?.animation(forKey: "craft.change.transform") as? CABasicAnimation
        require(linearRadius != nil && !(linearRadius is CASpringAnimation)
                && linearTransform != nil && !(linearTransform is CASpringAnimation)
                && morphBox.layer?.animation(forKey: "craft.change.opacity") != nil,
                "macOS update() did not commit linear craft.animation.next() animations")

        // Reduce Motion suppresses transform, cornerRadius, bounds.size, and position animations.
        animRenderer.beginAnimatedChange(["duration": 0.35, "curve": "spring", "bounce": 0.3], reduceMotion: true)
        let reducedTarget = node("morphBtn", "View", [
            "position": "absolute", "left": 40, "top": 60, "width": 120, "height": 40,
            "borderRadius": 6, "opacity": 1.0, "transform": [["scale": 1.15]],
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [reducedTarget]))
        require(morphBox.layer?.animation(forKey: "craft.change.transform") == nil
                && morphBox.layer?.animation(forKey: "craft.change.cornerRadius") == nil
                && morphBox.layer?.animation(forKey: "craft.change.bounds.size") == nil
                && morphBox.layer?.animation(forKey: "craft.change.position") == nil,
                "macOS Reduce Motion still added transform/cornerRadius/bounds/position animations")

        // Shared-element transitionID handoff between removed and inserted boxes.
        animRenderer.finishActiveAnimation()
        let oldPill = node("pillOld", "View", ["position": "absolute", "left": 10, "top": 10, "width": 80, "height": 32, "borderRadius": 16, "backgroundColor": "#2563eb"], props: ["transitionID": "pill"])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [oldPill]))
        animRenderer.root.layoutSubtreeIfNeeded()
        animRenderer.beginAnimatedChange(["duration": 0.3, "curve": "spring"], reduceMotion: false)
        let newPill = node("pillNew", "View", ["position": "absolute", "left": 120, "top": 10, "width": 120, "height": 32, "borderRadius": 16, "backgroundColor": "#2563eb"], props: ["transitionID": "pill"])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [newPill]))
        let newPillBox = animRenderer.boxes["pillNew"]!
        require(newPillBox.layer?.animation(forKey: "craft.change.transform") is CASpringAnimation
                && newPillBox.layer?.animation(forKey: "craft.change.opacity") is CABasicAnimation,
                "macOS shared transitionID handoff did not animate incoming transform and opacity")

        // Per-box transitionDuration eases cornerRadius and transform on hoverStyle.
        animRenderer.finishActiveAnimation()
        let hoverPillNode = node("hoverPill", "View", [
            "position": "absolute", "left": 10, "top": 60, "width": 120, "height": 48,
            "borderRadius": 8, "transitionDuration": 200,
            "hoverStyle": ["borderRadius": 20, "transform": [["scale": 1.08]]],
        ])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [hoverPillNode]))
        animRenderer.root.layoutSubtreeIfNeeded()
        let hoverPill = animRenderer.boxes["hoverPill"]!
        hoverPill.hovering = true
        hoverPill.applyAppearance(animated: true)
        require(close(hoverPill.layer?.cornerRadius ?? -1, 20), "macOS hoverStyle borderRadius was not applied")
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            require(hoverPill.layer?.animation(forKey: "cornerRadius") != nil
                    && hoverPill.layer?.animation(forKey: "transform") != nil,
                    "macOS transitionDuration did not animate hoverStyle cornerRadius and transform")
        }
        animRenderer.finishActiveAnimation()

        // macOS SVG strokeDasharray parsing, scalar <Animate>, CraftMacSvgLayer strokeDashoffset
        // transitions, and multi-stage CAKeyframeAnimation sequences (#664).
        require(CraftMacSvgView.parseDashArray("24 12") == [24, 12]
                && CraftMacSvgView.parseDashArray("10, 5.5") == [10, 5.5]
                && CraftMacSvgView.parseDashArray("none") == []
                && CraftMacSvgView.parseDashArray([12, -4, true, Double.nan, 6] as [Any]) == [12, 6],
                "macOS CraftMacSvgView.parseDashArray failed string/hostile parsing")
        let macDashAnimate: [String: Any] = [
            "attributeName": "stroke-dashoffset", "duration": 2.0, "from": 100, "to": 0,
            "repeatCount": 1, "fill": "freeze", "easing": "easeInOut",
        ]
        require(close(CraftMacSvgView.scalarKeyframe(macDashAnimate, attribute: "strokeDashoffset", at: 0) ?? -1, 100)
                && close(CraftMacSvgView.scalarKeyframe(macDashAnimate, attribute: "strokeDashoffset", at: 0.5) ?? -1, 87.5)
                && close(CraftMacSvgView.scalarKeyframe(macDashAnimate, attribute: "strokeDashoffset", at: 2.5) ?? -1, 0),
                "macOS CraftMacSvgView.scalarKeyframe easeInOut/freeze failed")
        var macNonFrozen = macDashAnimate; macNonFrozen.removeValue(forKey: "fill")
        require(CraftMacSvgView.scalarKeyframe(macNonFrozen, attribute: "strokeDashoffset", at: 2.5) == nil,
                "macOS non-frozen scalarKeyframe did not return nil after completion")

        func svgRingNode(dashOffset: CGFloat) -> [String: Any] {
            var ring: [String: Any] = [
                "id": "ring", "type": "Path",
                "props": [
                    "geometry": [0, 4, 24, 1, 44, 24], "fill": "none", "stroke": "#2563eb",
                    "strokeWidth": 4, "strokeDasharray": "120 120", "strokeDashoffset": dashOffset,
                ],
            ]
            ring["style"] = [:]
            return node("svgRing", "Svg", ["position": "absolute", "left": 20, "top": 20, "width": 48, "height": 48], [ring], props: ["testID": "progress-ring", "viewBox": [0, 0, 48, 48]])
        }
        animRenderer.render(node("root", "View", ["flexGrow": 1], [svgRingNode(dashOffset: 120)]))
        animRenderer.root.layoutSubtreeIfNeeded()
        let svgBox = animRenderer.boxes["svgRing"]!
        let macSvg = svgBox.control as! CraftMacSvgView
        require(macSvg.layer != nil && !(macSvg.layer is CraftMacSvgLayer), "A drawing must keep the layer AppKit makes for it, or it is soft on a Retina display")
        require(macSvg.strokeClock == nil, "A drawing at rest runs a stroke clock")
        require(close(macSvg.currentStrokeDashoffsets()["ring"] ?? -1, 120), "Initial macOS SVG strokeDashoffset mismatch")

        animRenderer.beginAnimatedChange(["duration": 0.4, "curve": "spring", "bounce": 0.15], reduceMotion: false)
        animRenderer.render(node("root", "View", ["flexGrow": 1], [svgRingNode(dashOffset: 0)]))
        require(macSvg.strokeClock?.animation(forKey: "craft.change.craftStrokeProgress") is CASpringAnimation,
                "macOS craft.animation.next() did not spring-animate SVG craftStrokeProgress")
        macSvg.transitionProgressOverride = 0.5
        require(close(macSvg.effectiveStrokeDashoffset(for: "ring", target: 0), 60),
                "macOS mid-flight SVG strokeDashoffset interpolation mismatch")
        macSvg.transitionProgressOverride = nil

        // Reduce Motion suppresses SVG strokeDashoffset animation and cleans prior state.
        animRenderer.beginAnimatedChange(["duration": 0.3, "curve": "spring"], reduceMotion: true)
        require(macSvg.transitionFromDashoffsets == nil && macSvg.strokeClock?.animation(forKey: "craft.change.craftStrokeProgress") == nil,
                "macOS interrupting SVG transition did not clear prior state")
        animRenderer.render(node("root", "View", ["flexGrow": 1], [svgRingNode(dashOffset: 90)]))
        require(macSvg.strokeClock?.animation(forKey: "craft.change.craftStrokeProgress") == nil,
                "macOS Reduce Motion added SVG strokeDashoffset animation")

        // Multi-stage keyframes: hostile sanitization + in-place targeted CAKeyframeAnimation + anchorPoint centering.
        let macHostileFrames = (0..<40).map { i -> [String: Any] in
            ["offset": i == 5 ? Double.nan : Double(i) / 40.0, "scale": i == 0 ? true : 1.0]
        }
        let macHostileSpec = CraftMacAnimationSpec(["duration": Double.nan, "bounce": true, "testID": "  heart  ", "keyframes": macHostileFrames])
        require(macHostileSpec.target == "heart" && macHostileSpec.keyframes.count == 32 && macHostileSpec.keyframes.first?.scale == nil,
                "CraftMacAnimationSpec failed hostile keyframe sanitization")

        let heartNode = node("heart", "View", ["position": "absolute", "left": 40, "top": 40, "width": 60, "height": 60, "borderRadius": 12, "backgroundColor": "#ef4444"], props: ["testID": "liquid-heart"])
        animRenderer.render(node("root", "View", ["flexGrow": 1], [heartNode, svgRingNode(dashOffset: 100)]))
        animRenderer.root.layoutSubtreeIfNeeded()
        let heartBox = animRenderer.boxes["heart"]!
        animRenderer.beginAnimatedChange([
            "duration": 0.45, "curve": "easeInOut", "target": "liquid-heart",
            "keyframes": [
                ["offset": 0.0, "scale": 0.72, "opacity": 0.6, "cornerRadius": 8],
                ["offset": 0.45, "scale": 1.24, "opacity": 1.0, "cornerRadius": 22],
                ["offset": 0.78, "scale": 0.94, "cornerRadius": 14],
                ["offset": 1.0, "scale": 1.0, "opacity": 1.0, "cornerRadius": 12],
            ],
        ], reduceMotion: false)
        animRenderer.commitAnimatedChange()
        let heartTransformAnim = heartBox.layer?.animation(forKey: "craft.change.transform") as? CAKeyframeAnimation
        let heartOpacityAnim = heartBox.layer?.animation(forKey: "craft.change.opacity") as? CAKeyframeAnimation
        let heartRadiusAnim = heartBox.layer?.animation(forKey: "craft.change.cornerRadius") as? CAKeyframeAnimation
        require(heartTransformAnim?.values?.count == 4 && heartTransformAnim?.keyTimes?.map(\.doubleValue) == [0.0, 0.45, 0.78, 1.0],
                "macOS targeted multi-stage transform CAKeyframeAnimation mismatch")
        require(heartOpacityAnim?.values?.count == 3 && heartOpacityAnim?.keyTimes?.map(\.doubleValue) == [0.0, 0.45, 1.0],
                "macOS targeted multi-stage opacity CAKeyframeAnimation mismatch")
        require((heartRadiusAnim?.values as? [NSNumber])?.map(\.doubleValue) == [8, 22, 14, 12],
                "macOS targeted multi-stage cornerRadius CAKeyframeAnimation mismatch")
        require(close(heartBox.layer?.anchorPoint.x ?? -1, 0.5) && close(heartBox.layer?.anchorPoint.y ?? -1, 0.5),
                "macOS targeted keyframe transform did not center anchorPoint to transformOrigin")

        // Targeted multi-stage SVG strokeDashoffset keyframes.
        let svgBox2 = animRenderer.boxes["svgRing"]!
        let macSvg2 = svgBox2.control as! CraftMacSvgView
        animRenderer.beginAnimatedChange([
            "duration": 0.4, "curve": "linear", "target": "progress-ring",
            "keyframes": [
                ["offset": 0.0, "strokeDashoffset": 100],
                ["offset": 0.5, "strokeDashoffset": 20],
                ["offset": 1.0, "strokeDashoffset": 0],
            ],
        ], reduceMotion: false)
        animRenderer.commitAnimatedChange()
        require(macSvg2.strokeClock?.animation(forKey: "craft.change.craftStrokeProgress") is CABasicAnimation
                && macSvg2.transitionKeyframeDashoffsets == [100, 20, 0],
                "macOS targeted multi-stage SVG strokeDashoffset keyframes failed")
        macSvg2.transitionProgressOverride = 0.75
        require(close(macSvg2.effectiveStrokeDashoffset(for: "ring", target: 0), 10),
                "macOS targeted SVG keyframe interpolation at 0.75 mismatch")
        macSvg2.transitionProgressOverride = nil
        animRenderer.finishActiveAnimation()

        // An absolute view reaches outside its parent on any side. A size still may not be negative.
        let outside = node("outside", "View", ["width": 100, "height": 50], [
            node("outsideStart", "View", ["position": "absolute", "left": -4, "top": -2, "width": 20, "height": 10]),
            node("outsideEnd", "View", ["position": "absolute", "right": -6, "bottom": "-10%", "width": 20, "height": 10]),
            node("outsideWide", "View", ["position": "absolute", "left": -5, "right": -5, "top": 0, "height": -3]),
        ])
        animRenderer.render(node("root", "View", [:], [outside, heartNode, svgRingNode(dashOffset: 0)]))
        animRenderer.root.layoutSubtreeIfNeeded()
        require(animRenderer.boxes["outsideStart"]!.frame == CGRect(x: -4, y: -2, width: 20, height: 10), "a negative left and top must be kept")
        require(animRenderer.boxes["outsideEnd"]!.frame == CGRect(x: 86, y: 45, width: 20, height: 10), "a negative right and bottom must be kept")
        require(animRenderer.boxes["outsideWide"]!.frame == CGRect(x: -5, y: 0, width: 110, height: 0), "negative insets must widen a view, and a size must not go below zero")

        // craft.animation.play(timeline): every track on one clock, held at both ends, over the views as they are.
        var ended: [Bool] = []
        let timeline = CraftMacTimeline([
            "duration": 0.2,
            "tracks": [
                ["target": "liquid-heart", "keyframes": [
                    ["offset": 0, "opacity": 1, "translateX": 0],
                    ["offset": 0.5, "opacity": 1],
                    ["offset": 0.5, "opacity": 0],
                    ["offset": 1, "translateX": 40, "backgroundColor": "#112233"],
                ]],
                ["target": "progress-ring", "keyframes": [["offset": 0.25, "scale": 1], ["offset": 1, "scale": 2]]],
                ["target": "nobody", "keyframes": [["opacity": 0], ["opacity": 1]]],
                ["target": "liquid-heart", "keyframes": [["opacity": 0]]],
            ],
        ])
        require(timeline.tracks.count == 3, "a timeline track needs a target and at least two keyframes")
        CATransaction.flush()
        let heartOpacity = heartBox.alphaValue, heartAnchor = heartBox.layer!.anchorPoint
        animRenderer.play(timeline, reduceMotion: false) { ended.append($0) }
        func played(_ box: CraftMacBox, _ keyPath: String) -> CAKeyframeAnimation? {
            box.layer?.animation(forKey: "craft.timeline.\(keyPath)") as? CAKeyframeAnimation
        }
        let step = played(heartBox, "opacity"), slide = played(heartBox, "transform"), zoom = played(svgBox2, "transform")
        require((step?.values as? [NSNumber])?.map(\.doubleValue) == [1, 1, 1, 0, 0] && step?.keyTimes?.map(\.doubleValue) == [0, 0, 0.5, 0.5, 1],
                "a timeline property must jump at a repeated offset and hold its last value")
        require((slide?.values as? [NSValue])?.map(\.caTransform3DValue.m41) == [0, 0, 40, 40], "a timeline must move its view by translateX")
        require((played(heartBox, "backgroundColor")?.values?.count ?? 0) == 3, "a timeline must animate backgroundColor")
        // Twice the size about the middle: the corner moves out by half the size, less what the anchor already moves it.
        let ringSize = svgBox2.bounds.size, ringAnchor = svgBox2.layer!.anchorPoint
        let doubled = (zoom?.values?.last as? NSValue)?.caTransform3DValue
        require(doubled?.m11 == 2 && close(doubled?.m41 ?? 0, -(0.5 - ringAnchor.x) * ringSize.width), "a timeline must scale a view about its middle")
        require([step, slide, zoom].allSatisfy { $0?.fillMode == .both && $0?.isRemovedOnCompletion == false && $0?.duration == 0.2 }
                && step?.beginTime == slide?.beginTime && step?.beginTime == zoom?.beginTime, "timeline tracks must share one clock and hold their end")
        if #available(macOS 12.0, *) {
            require([step, slide, zoom].allSatisfy { $0?.preferredFrameRateRange.preferred == 120 }, "a timeline must ask for the display's full rate")
        }
        require(heartBox.alphaValue == heartOpacity && heartBox.layer!.anchorPoint == heartAnchor, "a timeline must leave the views' own values alone")
        animRenderer.play(CraftMacTimeline(["duration": 0.2, "tracks": [["target": "nobody", "keyframes": [["opacity": 0], ["opacity": 1]]]]])) { ended.append($0) }
        require(ended == [false], "a timeline no view answers to must say so at once")
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        require(ended == [false, true], "a timeline must say when it has ended")
        animRenderer.play(timeline, reduceMotion: true) { _ in }
        require((played(heartBox, "transform")?.values as? [NSValue])?.map(\.caTransform3DValue.m41) == [40, 40, 40]
                && (played(heartBox, "opacity")?.values?.count ?? 0) == 5, "Reduce Motion must drop a timeline's movement and keep its fades")

        // macOS #667: gradient skeleton shimmer, pulse, Reduce Motion/window pause,
        // and native UI-thread hold-to-confirm progress with rollback & 16pt slop cancel.
        require(CraftMacHoldConfirmController.parseMode(true) == .linear
                && CraftMacHoldConfirmController.parseMode("radial") == .radial
                && CraftMacHoldConfirmController.parseMode(false) == nil
                && close(CGFloat(CraftMacHoldConfirmController.parseDurationMs(Double.nan, defaultMs: 800)), 800)
                && close(CGFloat(CraftMacHoldConfirmController.parseDurationMs(true, defaultMs: 800)), 800)
                && close(CGFloat(CraftMacHoldConfirmController.parseDurationMs(50, defaultMs: 800)), 100)
                && close(CGFloat(CraftMacHoldConfirmController.parseDurationMs(50_000, defaultMs: 800)), 10_000),
                "macOS CraftMacHoldConfirmController option parsing/clamping failed")

        let shimmerNode = node("skelShimmer", "View", ["position": "absolute", "left": 10, "top": 10, "width": 160, "height": 24, "borderRadius": 8, "backgroundColor": "#334155"], props: ["pulse": "shimmer"])
        let pulseNode = node("skelPulse", "View", ["position": "absolute", "left": 10, "top": 44, "width": 160, "height": 24, "borderRadius": 8, "backgroundColor": "#334155"], props: ["pulse": true])
        var holdBtnNode = node("holdBtn", "Pressable", ["position": "absolute", "left": 10, "top": 80, "width": 180, "height": 44, "borderRadius": 12, "backgroundColor": "#111827"], props: ["holdProgress": "radial", "holdDuration": 400, "holdProgressColor": "#22c55e", "holdHaptic": false])
        holdBtnNode["events"] = ["onHoldComplete": "hold-done", "onHoldCancel": "hold-cancelled"]
        animRenderer.render(node("root", "View", ["flexGrow": 1], [shimmerNode, pulseNode, holdBtnNode]))
        animRenderer.root.layoutSubtreeIfNeeded()

        let shimmerBox = animRenderer.boxes["skelShimmer"]!
        let pulseBox = animRenderer.boxes["skelPulse"]!
        shimmerBox.reduceMotionOverride = false
        pulseBox.reduceMotionOverride = false
        shimmerBox.updateSkeletonAnimations()
        pulseBox.updateSkeletonAnimations()
        require(shimmerBox.shimmerLayer != nil && shimmerBox.shimmerLayer?.animation(forKey: "craft.shimmer") != nil
                && shimmerBox.layer?.animation(forKey: "craft.pulse") == nil,
                "macOS shimmer did not attach CraftMacShimmerLayer sweep animation")
        require(close(shimmerBox.shimmerLayer?.cornerRadius ?? -1, 8),
                "macOS CraftMacShimmerLayer did not sync cornerRadius")
        require(pulseBox.layer?.animation(forKey: "craft.pulse") != nil && pulseBox.shimmerLayer == nil,
                "macOS pulse did not attach opacity pulse animation")

        // Reduce Motion pauses shimmer and pulse cleanly.
        shimmerBox.reduceMotionOverride = true
        pulseBox.reduceMotionOverride = true
        shimmerBox.updateSkeletonAnimations()
        pulseBox.updateSkeletonAnimations()
        require(shimmerBox.shimmerLayer == nil && pulseBox.layer?.animation(forKey: "craft.pulse") == nil,
                "macOS Reduce Motion did not pause shimmer and pulse")

        // Hold-to-confirm: smooth progress, early release cancel + rollback, out-of-slop cancel,
        // full confirmation without spurious cancel, and Reduce Motion static 0.35 indicator.
        let holdBox = animRenderer.boxes["holdBtn"]!
        holdBox.reduceMotionOverride = false
        let hold = holdBox.holdConfirm!
        require(hold.mode == .radial && close(CGFloat(hold.duration), 0.4), "macOS holdConfirm mode/duration mismatch")

        // 1. Early release fires onHoldCancel and rolls back to 0.
        animRuntime.events.removeAll()
        hold.beginHold(at: CGPoint(x: 40, y: 22), now: 10.0)
        hold.step(now: 10.2)
        require(close(hold.progress, 0.5) && hold.overlay.fillLayer.path != nil, "macOS hold progress midpoint mismatch")
        hold.endHold(now: 10.2)
        require(animRuntime.events.map(\.0) == ["hold-cancelled"], "macOS early hold release did not fire onHoldCancel: \(animRuntime.events)")
        hold.step(now: 10.45)
        require(close(hold.progress, 0) && hold.overlay.superlayer == nil, "macOS hold rollback did not return to 0")

        // 2. Dragging beyond 16pt slop cancels hold cleanly.
        animRuntime.events.removeAll()
        hold.beginHold(at: CGPoint(x: 40, y: 22), now: 20.0)
        hold.step(now: 20.1)
        hold.moveHold(to: CGPoint(x: 240, y: 22), now: 20.15)
        require(!hold.isHolding && animRuntime.events.map(\.0) == ["hold-cancelled"],
                "macOS out-of-slop drag did not cancel hold: \(animRuntime.events)")
        hold.step(now: 20.4)

        // 3. Holding to 100% confirms once; subsequent release does NOT fire onHoldCancel.
        animRuntime.events.removeAll()
        hold.beginHold(at: CGPoint(x: 90, y: 22), now: 30.0)
        hold.step(now: 30.42)
        require(hold.confirmed && close(hold.progress, 1.0) && animRuntime.events.map(\.0) == ["hold-done"],
                "macOS hold completion did not confirm at 100%: \(animRuntime.events)")
        hold.endHold(now: 30.45)
        require(animRuntime.events.map(\.0) == ["hold-done"],
                "macOS release after confirmation spuriously fired onHoldCancel: \(animRuntime.events)")
        hold.step(now: 30.7)
        require(close(hold.progress, 0), "macOS post-confirm rollback did not clear progress")

        // 4. Reduce Motion holds static 0.35 progress until confirm and snaps back immediately on cancel.
        holdBox.reduceMotionOverride = true
        animRuntime.events.removeAll()
        hold.beginHold(at: CGPoint(x: 90, y: 22), now: 40.0)
        hold.step(now: 40.2)
        require(close(hold.overlay.progress, 0.35), "macOS Reduce Motion hold overlay did not hold static 0.35 indicator")
        hold.endHold(now: 40.2)
        require(close(hold.progress, 0) && hold.overlay.superlayer == nil && animRuntime.events.map(\.0) == ["hold-cancelled"],
                "macOS Reduce Motion early hold release did not immediately clear overlay")

        // 5. Disabling the Pressable detaches holdConfirm cleanly.
        var disabledHold = node("holdBtn", "Pressable", ["position": "absolute", "left": 10, "top": 80, "width": 180, "height": 44], props: ["disabled": true, "holdProgress": "linear", "holdDuration": 400])
        disabledHold["events"] = ["onHoldComplete": "hold-done"]
        animRenderer.render(node("root", "View", ["flexGrow": 1], [disabledHold]))
        require(holdBox.holdConfirm == nil, "macOS disabling hold-to-confirm Pressable did not detach holdConfirm")

        // A primary button is drawn in its own fill, and in the system's accent only without one.
        func primaryButton(_ style: [String: Any], disabled: Bool = false) -> (box: CraftMacBox, button: NSButton) {
            animRenderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [node("brandButton", "Button", style, props: ["title": "New Issue", "variant": "primary", "disabled": disabled])]))
            animRenderer.root.layoutSubtreeIfNeeded()
            let box = animRenderer.boxes["brandButton"]!
            return (box, box.control as! NSButton)
        }
        let accentButton = primaryButton([:])
        require(accentButton.button.isBordered && accentButton.button.bezelColor == .controlAccentColor, "A primary button without a fill lost the system accent")
        let accentSize = accentButton.box.bounds.size
        let filledSize = primaryButton(["backgroundColor": "#5e6ad2"]).box.bounds.size
        require(filledSize == accentSize, "A fill changed a primary button's size from \(accentSize) to \(filledSize)")
        let disabledButton = primaryButton(["backgroundColor": "#5e6ad2"], disabled: true).button
        require(disabledButton.isBordered && disabledButton.bezelColor == nil, "A disabled primary button kept a coloured bezel or lost its own")
        // The bezel has a height of its own, so on a taller button it was a strip across the fill.
        let tall = primaryButton(["backgroundColor": "#5e6ad2", "color": "#171717", "width": 200, "height": 38])
        let picture = tall.box.bitmapImageRepForCachingDisplay(in: tall.box.bounds)!
        tall.box.cacheDisplay(in: tall.box.bounds, to: picture)
        let scale = picture.pixelsWide / 200
        func shade(_ y: Int) -> [CGFloat] { let c = picture.colorAt(x: 30 * scale, y: y * scale)!.usingColorSpace(.sRGB)!; return [c.redComponent, c.greenComponent, c.blueComponent] }
        require(zip(shade(3), shade(19)).allSatisfy { abs($0 - $1) < 0.01 }, "A filled button's bezel shows as a strip: \(shade(3)) above, \(shade(19)) in the middle")
        require(tall.button.focusRingMaskBounds == tall.button.bounds, "A filled button's focus ring does not follow its box")

        // A push button is wide enough for its title, and its bezel (not the margin macOS 15 keeps around it) fills its box.
        for title in ["Sign Out", "Refresh", "Copy as curl"] {
            animRenderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [node("titled", "Button", [:], props: ["title": title])]))
            animRenderer.root.layoutSubtreeIfNeeded()
            let box = animRenderer.boxes["titled"]!, button = box.control as! NSButton
            let needed = (title as NSString).size(withAttributes: [.font: button.font!]).width, shown = button.cell!.titleRect(forBounds: button.bounds).width
            require(shown >= needed - 0.5, "\"\(title)\" needs \(needed) points and its button shows \(shown)")
            let bezel = button.alignmentRect(forFrame: button.frame)
            require(close(bezel.minX, 0) && close(bezel.maxX, box.bounds.width), "\"\(title)\" drew its bezel at \(bezel) in a box \(box.bounds.width) points wide")
        }

        // `maxWidth` and `maxHeight` limit a child that fills the cross axis, and centring uses the limited size.
        func crossFrame(_ parent: [String: Any], _ child: [String: Any]) -> CGRect {
            animRenderer.render(node("root", "View", ["flexGrow": 1], [node("frame", "View", parent.merging(["width": 300, "height": 200]) { a, _ in a }, [node("limited", "View", child)])]))
            animRenderer.root.layoutSubtreeIfNeeded()
            return animRenderer.boxes["limited"]!.frame
        }
        require(crossFrame(["alignItems": "center"], ["width": "100%", "maxWidth": 100, "height": 20]) == CGRect(x: 100, y: 0, width: 100, height: 20), "A centred full-width child ignored its maxWidth")
        require(crossFrame([:], ["maxWidth": 100, "height": 20]) == CGRect(x: 0, y: 0, width: 100, height: 20), "A stretched child ignored its maxWidth")
        require(crossFrame(["flexDirection": "row"], ["width": 20, "maxHeight": 50]) == CGRect(x: 0, y: 0, width: 20, height: 50), "A stretched child ignored its maxHeight")
        require(crossFrame(["alignItems": "flex-start"], ["width": 20, "minWidth": 60, "height": 20]).width == 60, "A child ignored its minWidth")

        require(runtime.errors.isEmpty && gestureRuntime.errors.isEmpty && animRuntime.errors.isEmpty, "The renderer reported an unsupported control")
        print("PASS native component sizing, text limits, overlays, borders, toolbar actions, filtered scrolling, gradients, pointer styles, remembered measurements, in-place updates, one-pass nested layout, buttons, shared symbols, control sizes, top-down attachment and edge borders")
    }
}
