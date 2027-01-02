import AppKit

// The renderer's controls beyond layout: drawings and form controls, through real AppKit views and the
// real Zig layout ABI, without a script engine. The same external boundary as LayoutChecks.
final class FixtureNetwork: CraftMacImageTransport {
    let session = URLSession.shared
    var cleanedTaskIds: [Int] = []
    var allowRemoteRequests = false
    func request(_ options: [String: Any]) -> URLRequest? {
        guard allowRemoteRequests, let raw = options["url"] as? String, let url = URL(string: raw) else { return nil }
        return URLRequest(url: url)
    }
    func resume(_ task: URLSessionTask) {
        if !allowRemoteRequests { task.resume() }
    }
    func cleanupRedirectState(for taskIdentifier: Int) { cleanedTaskIds.append(taskIdentifier) }
}
final class CraftMacRuntime {
    var errors: [String] = []
    let network = FixtureNetwork()
    var events: [(String, [String: Any])] = []
    var sent: [(String, [String: Any])] = []
    func event(_ handler: String?, payload: [String: Any]) { if let handler { events.append((handler, payload)) } }
    func send(_ type: String, _ payload: [String: Any], correlation: String? = nil) { sent.append((type, payload)) }
}

/// Stands in for a status item's popover panel, which closes on Escape.
final class EscapeClosingWindow: NSWindow, CraftMacEscapeClosing {
    var onEscape: (() -> Void)?
}

@main struct ControlChecks {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() { fatalError(message) }
    }
    static func node(_ id: String, _ type: String = "View", _ style: [String: Any] = [:], _ children: [Any] = [], props: [String: Any] = [:], events: [String: String] = [:]) -> [String: Any] {
        ["id": id, "type": type, "style": style, "props": props, "children": children, "events": events]
    }
    /// The view as drawn, so a check reads the pixels a person would see.
    static func pixels(_ view: NSView) -> NSBitmapImageRep {
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }
    /// Red, green and blue, 0 to 255, at a point in the view's own (top-left) coordinates.
    static func rgb(_ rep: NSBitmapImageRep, _ view: NSView, _ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int, Int) {
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        let color = rep.colorAt(x: Int(x * scale), y: Int(y * scale))!.usingColorSpace(.sRGB)!
        return (Int(color.redComponent * 255), Int(color.greenComponent * 255), Int(color.blueComponent * 255), Int(color.alphaComponent * 255))
    }

    static func main() {
        _ = NSApplication.shared
        let runtime = CraftMacRuntime()
        let renderer = CraftMacRenderer(runtime: runtime)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 400), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = renderer.root; renderer.window = window
        renderer.root.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        svgChecks(renderer, runtime)
        buttonTitleChecks(renderer, window)
        pressableChecks(renderer, runtime, window)
        liveRegionChecks(renderer, window)
        targetedUpdatePerfChecks(renderer)
        formChecks(renderer, runtime)
        tableChecks(renderer, runtime, window)
        splitChecks(renderer, runtime, window)
        appKitControlsChecks(renderer, runtime, window)
        suggestionChecks(renderer, runtime, window)
        escapeChecks(renderer, runtime, window)
        titleBarStripChecks(runtime)
        decodedNumberChecks(renderer)
        wrappingChecks(renderer)
        pillClipChecks(renderer)
        emptyPillChecks(renderer)
        outlineClipChecks(renderer)
        fieldFocusChecks(renderer, runtime, window)
        multilineTruncationChecks(renderer, window)
        keyViewLoopChecks(runtime)
        require(runtime.errors.isEmpty, "The renderer reported an unsupported control: \(runtime.errors)")
        print("PASS native drawings, segmented controls, sliders and date pickers, tables, split views, suggestions")
    }

    /// A screen's tree arrives as JSON, where 0 and 1 are numbers Foundation also calls booleans.
    static func decodedNumberChecks(_ renderer: CraftMacRenderer) {
        let tree = node("root", "View", ["flexGrow": 1, "flexDirection": "column"], [
            node("filling", "View", ["flex": 1, "flexGrow": 1, "flexShrink": 1, "flexBasis": 0, "flexDirection": "row"], [
                node("half-a", "View", ["flex": 1]), node("half-b", "View", ["flex": 1]),
            ]),
        ])
        let decoded = try! JSONSerialization.jsonObject(with: try! JSONSerialization.data(withJSONObject: tree)) as! [String: Any]
        renderer.render(decoded)
        renderer.root.window?.layoutIfNeeded()
        let filling = renderer.boxes["filling"]!.frame.size, half = renderer.boxes["half-b"]!.frame.size
        require(filling == renderer.root.bounds.size, "A decoded flex: 1 did not fill its parent: \(filling)")
        require(abs(half.width - filling.width / 2) < 1 && half.height == filling.height, "Two decoded flex: 1 children did not share a row: \(half)")
        require(craftNativeNumber(NSNumber(value: true)) == nil && craftNativeNumber(NSNumber(value: 1)) == 1, "A boolean and the number 1 were not told apart")
    }

    /// `flex-wrap`: what does not fit goes to a new line, and the row is as tall as its lines.
    static func wrappingChecks(_ renderer: CraftMacRenderer) {
        func chip(_ id: String, _ height: CGFloat = 20) -> [String: Any] { node(id, "View", ["width": 60, "height": height]) }
        func row(_ id: String, _ style: [String: Any], _ children: [Any]) -> [String: Any] {
            node(id, "View", ["flexDirection": "row", "flexWrap": "wrap", "gap": 10].merging(style) { _, new in new }, children)
        }
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "column", "alignItems": "flex-start"], [
            row("chips", ["width": 200, "alignItems": "center"], [chip("w0"), chip("w1", 30), chip("w2"), chip("w3")]),
            node("after", "View", ["width": 10, "height": 10]),
            row("fits", ["width": 200, "height": 50, "alignItems": "center"], [chip("f0"), chip("f1")]),
        ]))
        renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        func frame(_ id: String) -> CGRect { renderer.boxes[id]!.frame }
        require(frame("w2") == CGRect(x: 140, y: 5, width: 60, height: 20), "The first line of a wrapping row is wrong: \(frame("w2"))")
        require(frame("w3") == CGRect(x: 0, y: 40, width: 60, height: 20), "A child that does not fit did not wrap: \(frame("w3"))")
        require(frame("chips").height == 60 && frame("after").minY == 60, "A wrapping row is not as tall as its lines: \(frame("chips"))")
        require(frame("f1") == CGRect(x: 70, y: 15, width: 60, height: 20), "One line did not center in its row: \(frame("f1"))")
    }

    /// `rounded-full` is a radius of 9999: once the pill has its size, no layer that clips it may keep more than half its height,
    /// or Core Animation clips the pill's content away.
    static func pillClipChecks(_ renderer: CraftMacRenderer) {
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "column", "alignItems": "flex-start"], [
            node("pill", "View", ["height": 34, "borderRadius": 9999, "borderWidth": 1, "flexDirection": "row"], [
                node("pill-button", "Button", ["width": 30, "height": 28, "borderRadius": 9999], props: ["variant": "toolbar", "symbol": "chevron.left", "iconOnly": true]),
            ]),
        ]))
        // A first render styles a box before anything has laid it out.
        for id in ["pill", "pill-button"] {
            let box = renderer.boxes[id]!
            box.control?.wantsLayer = true; box.control?.layer?.masksToBounds = true
            box.frame = .zero; box.applyAppearance(animated: false)
        }
        renderer.root.needsLayout = true; renderer.boxes["root"]!.flow!.needsLayout = true; renderer.boxes["pill"]!.flow!.needsLayout = true
        renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        for id in ["pill", "pill-button"] {
            let box = renderer.boxes[id]!, half = min(box.bounds.width, box.bounds.height) / 2
            require(half > 0 && box.control?.layer?.masksToBounds == true, "The pill check needs \(id) laid out with a clipped control")
            for layer in [box.layer, box.control?.layer].compactMap({ $0 }) where layer.masksToBounds {
                require(layer.cornerRadius <= half, "\(id) clips its content with a radius of \(layer.cornerRadius) in a box \(half * 2) tall")
            }
        }
    }

    /// The fill of a progress bar at 0%: a pill with no width has no corners to round. Core Animation paints a radius left on it
    /// outside its bounds, which filled the whole track.
    static func emptyPillChecks(_ renderer: CraftMacRenderer) {
        func bar(_ width: String) -> [String: Any] {
            node("root", "View", ["flexGrow": 1, "flexDirection": "column"], [
                node("track", "View", ["height": 4, "borderRadius": 9999, "overflow": "hidden"], [
                    node("fill", "View", ["width": width, "height": 4, "borderRadius": 9999, "backgroundColor": "#cf222e"]),
                ]),
            ])
        }
        func check(_ width: String, _ radius: CGFloat, _ moment: String) {
            renderer.render(bar(width))
            renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
            let fill = renderer.boxes["fill"]!
            for step in ["laid out", "styled again"] {
                if step == "styled again" { fill.applyAppearance(animated: false) }
                require(fill.layer?.cornerRadius == radius, "A \(width) bar \(moment), \(step), has a radius of \(fill.layer?.cornerRadius ?? -1)")
                require(fill.layer?.masksToBounds == true, "A \(width) bar \(moment), \(step), stopped clipping to its corners")
            }
        }
        check("0%", 0, "on its first render")
        check("50%", 2, "after growing")
        check("0%", 0, "after emptying")
    }

    /// A ring is a shadow around a rounded box: the box must not clip it, on its first render or after a hover restyles it.
    static func outlineClipChecks(_ renderer: CraftMacRenderer) {
        let ring: [[String: Any]] = [["offsetX": 0, "offsetY": 0, "blurRadius": 0, "spreadDistance": 1, "color": "#ffffff"]]
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [
            node("ringed", "View", ["width": 40, "height": 20, "borderRadius": 6, "boxShadow": ring], [node("ringed-child", "View", ["height": 20])]),
            node("plain", "View", ["width": 40, "height": 20, "borderRadius": 6]),
            node("hover-ring", "View", ["width": 40, "height": 20, "borderRadius": 6, "hoverStyle": ["boxShadow": ring]]),
        ]))
        renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        for step in ["rendered", "styled again"] {
            for id in ["ringed", "plain", "hover-ring"] {
                let box = renderer.boxes[id]!
                if step == "styled again" { box.applyAppearance(animated: false) }
                require(box.layer?.masksToBounds == (id == "plain"), "\(id), \(step), \(id == "plain" ? "stopped clipping to its corners" : "clips the ring around it")")
            }
        }
        require(renderer.boxes["ringed"]!.control?.layer?.masksToBounds == true, "A ringed box stopped clipping its content to its corners")
    }

    /// A text field in a box that draws its own rounded border gives up AppKit's bezel and rectangular ring. Keyboard focus
    /// must stay visible: the box draws the system ring along its corners, inside its clipped bounds, and only while focused.
    /// TextInput fields also fire `onFocus` on focus entry (paired with `onBlur`), without duplicating across re-renders (#699).
    static func fieldFocusChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        let boxed: [String: Any] = ["width": 200, "height": 72, "padding": 10, "borderWidth": 1, "borderRadius": 10, "borderColor": "#cccccc"]
        func screen() -> [String: Any] {
            node("root", "View", ["flexGrow": 1, "flexDirection": "column", "alignItems": "flex-start", "gap": 8], [
                node("composer", "TextInput", boxed, props: ["placeholder": "Reply", "value": "draft"], events: ["onFocus": "hComposerFocus"]),
                node("plain-input", "TextInput", ["width": 200, "height": 28], props: ["placeholder": "Plain", "value": "hello"], events: ["onFocus": "hPlainFocus"]),
                node("secret", "TextInput", boxed, props: ["placeholder": "Key", "value": "", "secureTextEntry": true]),
                node("borderless", "TextInput", boxed, props: ["placeholder": "Frameless", "value": "", "bordered": false]),
                node("notes", "TextInput", ["width": 200, "height": 64], props: ["placeholder": "Notes", "value": "body", "multiline": true], events: ["onFocus": "hNotesFocus"]),
            ])
        }
        runtime.events.removeAll()
        renderer.render(screen())
        renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        let composer = renderer.boxes["composer"]!, plain = renderer.boxes["plain-input"]!, secret = renderer.boxes["secret"]!
        let borderless = renderer.boxes["borderless"]!, notes = renderer.boxes["notes"]!
        let field = composer.control as! NSTextField
        require(field.focusRingType == .none && !field.isBordered, "A custom-bordered field drew AppKit's bezel or ring over the box's border")
        require(composer.drawsFieldFocus && !plain.drawsFieldFocus, "Only a field whose box draws its border should have the box draw its ring")
        require(!borderless.drawsFieldFocus && (borderless.control as? NSTextField)?.focusRingType == NSFocusRingType.none, "A field with bordered: false must keep no focus ring")
        require(composer.fieldFocusRing?.isHidden ?? true, "The ring showed before the field had keyboard focus")
        require(runtime.events.isEmpty, "onFocus fired before any field received keyboard focus")

        require(window.makeFirstResponder(field), "The custom-bordered field could not take keyboard focus")
        require(composer.hasFieldFocus, "The box did not see its field editor as focus")
        guard let ring = composer.fieldFocusRing, !ring.isHidden, let path = ring.path else { return require(false, "Keyboard focus on a custom-bordered field showed no ring") }
        require(ring.lineWidth == 3 && ring.strokeColor != nil, "The focus ring is not the system's 3 point stroke")
        require(composer.bounds.contains(path.boundingBox.insetBy(dx: -1.5, dy: -1.5)), "The ring is drawn outside the box, where the box clips it: \(path.boundingBox)")
        let composerFocuses = runtime.events.filter { $0.0 == "hComposerFocus" }
        require(composerFocuses.count == 1 && composerFocuses.first?.1["text"] as? String == "draft" && composerFocuses.first?.1["value"] as? String == "draft", "Custom-bordered TextInput did not fire onFocus with its current text: \(runtime.events)")

        renderer.render(screen())
        renderer.root.window?.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        require(!(composer.fieldFocusRing?.isHidden ?? true), "Rendering the screen again hid the ring of the focused field")
        require(runtime.events.filter { $0.0 == "hComposerFocus" }.count == 1, "Re-rendering a focused field fired onFocus a second time")

        require(window.makeFirstResponder(plain.control), "The plain field could not take keyboard focus")
        require(composer.fieldFocusRing?.isHidden == true, "The ring stayed after focus moved to another field")
        require((plain.control as? NSTextField)?.focusRingType != NSFocusRingType.none, "A plain field lost AppKit's own focus ring")
        let plainFocuses = runtime.events.filter { $0.0 == "hPlainFocus" }
        require(plainFocuses.count == 1 && plainFocuses.first?.1["text"] as? String == "hello", "Plain TextInput did not fire onFocus on keyboard focus entry")

        require(window.makeFirstResponder(field), "The custom-bordered field could not regain keyboard focus")
        require(runtime.events.filter { $0.0 == "hComposerFocus" }.count == 2, "Refocusing a blurred TextInput did not fire onFocus again")

        require(window.makeFirstResponder(borderless.control), "The bordered: false field could not take keyboard focus")
        require(borderless.fieldFocusRing?.isHidden ?? true, "A bordered: false field drew a focus ring")

        let notesView = (notes.control as! NSScrollView).documentView as! NSTextView
        require(window.makeFirstResponder(notesView), "The multiline TextInput could not take keyboard focus")
        let notesFocuses = runtime.events.filter { $0.0 == "hNotesFocus" }
        require(notesFocuses.count == 1 && notesFocuses.first?.1["text"] as? String == "body", "Multiline TextInput did not fire onFocus on keyboard focus entry")

        require(window.makeFirstResponder(secret.control), "The secure field could not take keyboard focus")
        require(secret.fieldFocusRing.map { !$0.isHidden } == true, "A custom-bordered secure field showed no ring")
        window.makeFirstResponder(nil)
        require(secret.fieldFocusRing?.isHidden == true, "The ring stayed after the window dropped keyboard focus")
    }

    /// Multiline Text (`numberOfLines > 1`) must enable `truncatesLastVisibleLine` so AppKit draws an
    /// ellipsis on the final visible line instead of silently clipping overflow (#702).
    static func multilineTruncationChecks(_ renderer: CraftMacRenderer, _ window: NSWindow) {
        let url = "https://hooks.very-long-subdomain-name-for-testing-truncation.customer-workspace.example.org/ping"
        let prose = "A long monitor status summary that wraps across multiple lines and overflows past two lines in a narrow detail panel."
        func renderSample(_ lines: Int, text: String, extraStyle: [String: Any] = [:]) -> (CraftMacBox, NSTextField) {
            var textStyle: [String: Any] = ["width": 304, "fontSize": 13, "color": "#111111"]
            for (k, v) in extraStyle { textStyle[k] = v }
            renderer.render(node("root", "View", ["flexGrow": 1, "backgroundColor": "#ffffff", "alignItems": "flex-start"], [
                node("container", "View", ["width": 304], [
                    node("capped", "Text", textStyle, props: ["text": text, "numberOfLines": lines]),
                ]),
            ]))
            window.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
            let box = renderer.boxes["capped"]!
            return (box, box.control as! NSTextField)
        }

        let (twoBox, twoField) = renderSample(2, text: url)
        require(twoField.maximumNumberOfLines == 2, "Expected maximumNumberOfLines == 2, got \(twoField.maximumNumberOfLines)")
        require(twoField.lineBreakMode == .byWordWrapping, "Multiline Text lost word wrapping")
        require(twoField.cell?.truncatesLastVisibleLine == true, "Multiline Text (numberOfLines: 2) did not enable truncatesLastVisibleLine (#702)")

        // Render pixels of the actual 2-line URL and verify the ellipsis changes the drawn output
        // relative to clipping without `truncatesLastVisibleLine`.
        let withEllipsis = pixels(twoBox).tiffRepresentation
        twoField.cell?.truncatesLastVisibleLine = false
        let withoutEllipsis = pixels(twoBox).tiffRepresentation
        twoField.cell?.truncatesLastVisibleLine = true
        require(withEllipsis != nil && withoutEllipsis != nil && withEllipsis != withoutEllipsis, "Multiline Text rendered identically with and without truncatesLastVisibleLine; ellipsis was not drawn")

        // Verify decorated multiline Text (attributedStringValue path) and prose also truncate with an ellipsis.
        let (underlinedBox, underlinedField) = renderSample(2, text: prose, extraStyle: ["textDecorationLine": "underline"])
        require(underlinedField.cell?.truncatesLastVisibleLine == true, "Decorated multiline Text did not enable truncatesLastVisibleLine")
        let underlinedWith = pixels(underlinedBox).tiffRepresentation
        underlinedField.cell?.truncatesLastVisibleLine = false
        let underlinedWithout = pixels(underlinedBox).tiffRepresentation
        underlinedField.cell?.truncatesLastVisibleLine = true
        require(underlinedWith != nil && underlinedWithout != nil && underlinedWith != underlinedWithout, "Decorated multiline Text did not draw a trailing ellipsis")

        // Single-line and uncapped Text must keep their existing modes and clear truncatesLastVisibleLine on update.
        let (_, threeField) = renderSample(3, text: prose)
        require(threeField.maximumNumberOfLines == 3 && threeField.cell?.truncatesLastVisibleLine == true, "numberOfLines: 3 did not enable truncatesLastVisibleLine")
        let (_, singleField) = renderSample(1, text: url)
        require(singleField.maximumNumberOfLines == 1 && singleField.lineBreakMode == .byTruncatingTail && singleField.cell?.truncatesLastVisibleLine == false, "Single-line Text did not preserve byTruncatingTail with truncatesLastVisibleLine == false")
        let (_, unlimitedField) = renderSample(0, text: prose)
        require(unlimitedField.maximumNumberOfLines == 0 && unlimitedField.lineBreakMode == .byWordWrapping && unlimitedField.cell?.truncatesLastVisibleLine == false, "Uncapped Text kept stale truncatesLastVisibleLine == true after switching from multiline")
    }

    /// Explicit tree-order key-view loop: wraps cleanly across Pressables and native controls,
    /// joins late-mounted controls, survives popover unmounts without trapping focus, and links
    /// Settings search fields to sidebar and pane controls (#700).
    static func keyViewLoopChecks(_ runtime: CraftMacRuntime) {
        func sendTab(in win: NSWindow, shift: Bool = false) {
            let chars = shift ? "\u{19}" : "\t"
            let flags: NSEvent.ModifierFlags = shift ? [.shift] : []
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: win.windowNumber, context: nil,
                characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: 48
            )!
            win.sendEvent(event)
        }
        func focusedControl(in win: NSWindow) -> NSView? {
            guard let responder = win.firstResponder as? NSView else { return nil }
            if let editor = responder as? NSTextView, editor.isFieldEditor, let owner = editor.delegate as? NSView {
                return owner
            }
            return responder
        }
        func press(_ id: String, _ label: String) -> [String: Any] {
            node(id, "Pressable", ["width": 100, "height": 28], [
                node("\(id)-txt", "Text", [:], props: ["text": label]),
            ], props: ["testID": id, "accessibilityLabel": label], events: ["onPress": "press-\(id)"])
        }

        let renderer = CraftMacRenderer(runtime: runtime)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 640, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = renderer.root
        renderer.window = window
        renderer.root.frame = CGRect(x: 0, y: 0, width: 640, height: 420)

        func dashboard(showPopover: Bool, showCompare: Bool) -> [String: Any] {
            var sidebarChildren: [Any] = [press("switcher", "Site Switcher")]
            if showPopover {
                sidebarChildren.append(node("popover-panel", "View", ["flexDirection": "column"], [
                    node("popover-filter", "TextInput", ["width": 160, "height": 24], props: ["placeholder": "Filter sites", "value": ""]),
                    press("popover-site-a", "AnalyticsHQ"),
                ]))
            }
            sidebarChildren.append(press("meter", "Pageviews this month"))

            var chartChildren: [Any] = [press("toggle-views", "Pageviews")]
            if showCompare {
                chartChildren.append(press("toggle-compare", "Compare"))
            }
            chartChildren.append(press("toggle-visitors", "Visitors"))

            return node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [
                node("sidebar-col", "View", ["width": 200, "flexDirection": "column"], sidebarChildren),
                node("main-scroll", "ScrollView", ["flexGrow": 1, "flexDirection": "column"], [
                    node("heading", "Text", [:], props: ["text": "Dashboard"]),
                    node("range-seg", "SegmentedControl", ["width": 160, "height": 24], props: ["options": ["7d", "30d"], "selectedIndex": 0]),
                    press("btn-refresh", "Refresh"),
                    node("chart-row", "View", ["flexDirection": "row"], chartChildren),
                ]),
            ])
        }

        // 1. Initial dashboard: Pressables + native controls chain in tree order and wrap both ways.
        renderer.render(dashboard(showPopover: false, showCompare: false))
        window.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        require(!window.autorecalculatesKeyViewLoop, "Renderer must keep autorecalculatesKeyViewLoop disabled")

        let switcher = renderer.boxes["switcher"]!
        let meter = renderer.boxes["meter"]!
        let rangeSeg = renderer.boxes["range-seg"]!.control!
        let refresh = renderer.boxes["btn-refresh"]!
        let viewsToggle = renderer.boxes["toggle-views"]!
        let visitorsToggle = renderer.boxes["toggle-visitors"]!

        require(window.initialFirstResponder === switcher, "Window initialFirstResponder did not point to first control")
        require(switcher.nextKeyView === meter, "Site switcher did not link to sidebar meter")
        require(meter.nextKeyView === rangeSeg, "Sidebar meter did not link to segmented control")
        require(rangeSeg.nextKeyView === refresh, "Segmented control did not link to Refresh pressable")
        require(refresh.nextKeyView === viewsToggle, "Refresh did not link to Pageviews toggle")
        require(viewsToggle.nextKeyView === visitorsToggle, "Pageviews toggle did not link to Visitors toggle")
        require(visitorsToggle.nextKeyView === switcher, "Last chart toggle did not wrap back to site switcher")

        // Real Tab events walk every reachable control (never stopping on Text or NSScroller) and wrap.
        window.makeFirstResponder(nil)
        var visitedForward: [NSView] = []
        let expectedReachable: [NSView] = [switcher, meter, rangeSeg, refresh, viewsToggle, visitorsToggle].filter(\.canBecomeKeyView)
        require(expectedReachable.count >= 5, "Expected at least 5 focusable Pressables in dashboard")
        for _ in 0..<(expectedReachable.count + 1) {
            sendTab(in: window, shift: false)
            guard let focused = focusedControl(in: window) else {
                return require(false, "Tab lost focus while traversing dashboard")
            }
            visitedForward.append(focused)
        }
        require(Array(visitedForward.prefix(expectedReachable.count)) == expectedReachable,
                "Forward Tab order did not match rendered tree order")
        require(visitedForward.last === expectedReachable.first, "Forward Tab did not wrap at the last chart toggle")

        // Shift+Tab wraps backwards from the first control to the last control.
        sendTab(in: window, shift: true)
        require(focusedControl(in: window) === expectedReachable.last, "Shift+Tab on first control did not wrap to last control")

        // 2. Late mount via targeted update(): :if-gated Compare toggle joins the loop immediately.
        let chartWithCompare = node("chart-row", "View", ["flexDirection": "row"], [
            press("toggle-views", "Pageviews"),
            press("toggle-compare", "Compare"),
            press("toggle-visitors", "Visitors"),
        ])
        require(
            renderer.update(["chart-row"], parentOf: { $0 == "chart-row" ? "main-scroll" : ($0 == "main-scroll" ? "root" : nil) }, node: { $0 == "chart-row" ? chartWithCompare : nil }),
            "Targeted update for late-mounted Compare toggle failed"
        )
        let compare = renderer.boxes["toggle-compare"]!
        require(viewsToggle.nextKeyView === compare && compare.nextKeyView === visitorsToggle,
                "Late-mounted Compare toggle did not join the key-view loop in tree order")
        require(window.makeFirstResponder(viewsToggle), "Could not focus Pageviews toggle")
        sendTab(in: window, shift: false)
        require(focusedControl(in: window) === compare, "Tab did not reach late-mounted Compare toggle")
        sendTab(in: window, shift: false)
        require(focusedControl(in: window) === visitorsToggle, "Tab did not advance past Compare to Visitors")

        // 3. Popover mount + unmount + sweep(): focus never traps on the site switcher.
        renderer.render(dashboard(showPopover: true, showCompare: true))
        let popFilter = renderer.boxes["popover-filter"]!.control as! NSTextField
        let popItem = renderer.boxes["popover-site-a"]!
        require(switcher.nextKeyView === popFilter && popFilter.nextKeyView === popItem && popItem.nextKeyView === meter,
                "Mounted popover controls did not join the loop after the site switcher")
        require(window.makeFirstResponder(popFilter), "Could not focus input inside popover")
        require(focusedControl(in: window) === popFilter, "Popover input did not take first responder")

        // Unmount popover via targeted update and let sweep() remove discarded views from superview.
        let closedSidebar = node("sidebar-col", "View", ["width": 200, "flexDirection": "column"], [
            press("switcher", "Site Switcher"),
            press("meter", "Pageviews this month"),
        ])
        require(
            renderer.update(["sidebar-col"], parentOf: { $0 == "sidebar-col" ? "root" : nil }, node: { $0 == "sidebar-col" ? closedSidebar : nil }),
            "Targeted update closing popover failed"
        )
        var swept = false
        DispatchQueue.main.async { swept = true }
        let sweepDeadline = Date(timeIntervalSinceNow: 0.5)
        while !swept && Date() < sweepDeadline {
            _ = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.01), inMode: .default, dequeue: true)
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        require(
            swept && popFilter.window == nil && popItem.window == nil && popItem.superview == nil,
            "Sweep did not detach discarded popover views: swept=\(swept) popFilter.window=\(String(describing: popFilter.window)) popItem.window=\(String(describing: popItem.window)) popItem.superview=\(String(describing: popItem.superview)) inBoxes=\(renderer.boxes["popover-site-a"] != nil)"
        )
        require(focusedControl(in: window) == nil, "Closing popover left a discarded control as first responder")
        require(switcher.nextKeyView === meter && meter.previousKeyView === switcher,
                "Closing popover broke the key-view links around the site switcher")
        sendTab(in: window, shift: false)
        require(focusedControl(in: window) === switcher, "Tab after closing popover did not land on site switcher")
        sendTab(in: window, shift: false)
        require(focusedControl(in: window) === meter, "Tab trapped focus on site switcher after popover closed")
        sendTab(in: window, shift: true)
        require(focusedControl(in: window) === switcher, "Shift+Tab from meter did not return to site switcher")
        sendTab(in: window, shift: true)
        require(focusedControl(in: window) === visitorsToggle, "Shift+Tab on site switcher did not wrap after popover closed")

        // 4. Settings window: NSSearchField + Sidebar + SplitView + TabView + pane controls + Modal sheet.
        let settingsRenderer = CraftMacRenderer(runtime: runtime)
        let settingsWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 680, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
        settingsWindow.isReleasedWhenClosed = false
        settingsWindow.contentView = settingsRenderer.root
        settingsRenderer.window = settingsWindow
        settingsRenderer.root.frame = CGRect(x: 0, y: 0, width: 680, height: 420)

        func settingsTree(showModal: Bool) -> [String: Any] {
            var rootChildren: [Any] = [
                node("settings-split", "SplitView", ["flexGrow": 1], [
                    node("settings-left", "View", ["flexDirection": "column"], [
                        node("settings-search", "TextInput", ["width": 180, "height": 24], props: ["type": "search", "placeholder": "Search settings", "value": ""]),
                        node("settings-sidebar", "Sidebar", ["flexGrow": 1], props: ["sections": [["id": "general", "label": "General"], ["id": "themes", "label": "Themes"]], "selected": "general"]),
                    ], props: ["minSize": 180, "collapsible": true]),
                    node("settings-tabs", "TabView", ["flexGrow": 1], [
                        node("tab-general", "View", ["flexDirection": "column"], [
                            press("pane-reset", "Reset defaults"),
                            node("pane-switch", "Switch", ["width": 44, "height": 24], props: ["value": true]),
                            node("pane-input", "TextInput", ["width": 200, "height": 24], props: ["placeholder": "API host", "value": ""]),
                        ], props: ["tabId": "general", "label": "General"]),
                        node("tab-themes", "View", ["flexDirection": "column"], [
                            press("pane-theme-btn", "Pick theme"),
                        ], props: ["tabId": "themes", "label": "Themes"]),
                    ], props: ["tabs": [["id": "general", "label": "General"], ["id": "themes", "label": "Themes"]], "selectedTab": "general"]),
                ], props: ["animateCollapse": false]),
            ]
            if showModal {
                rootChildren.append(node("confirm-modal", "Modal", ["flexDirection": "column"], [
                    press("modal-cancel", "Cancel"),
                    press("modal-confirm", "Confirm"),
                ], props: ["title": "Confirm", "visible": true]))
            }
            return node("settings-root", "View", ["flexGrow": 1], rootChildren)
        }

        settingsRenderer.render(settingsTree(showModal: false))
        settingsWindow.layoutIfNeeded(); settingsRenderer.root.layoutSubtreeIfNeeded()

        let searchField = settingsRenderer.boxes["settings-search"]!.control as! NSSearchField
        let sidebarOutline = (settingsRenderer.boxes["settings-sidebar"]!.control as! CraftMacSidebar).outline
        let paneReset = settingsRenderer.boxes["pane-reset"]!
        let paneSwitch = settingsRenderer.boxes["pane-switch"]!.control!
        let paneInput = settingsRenderer.boxes["pane-input"]!.control as! NSTextField

        require(searchField.nextKeyView === sidebarOutline, "Settings search field did not link to sidebar outline")
        require(sidebarOutline.nextKeyView === paneReset, "Settings sidebar did not link to pane control")
        require(paneReset.nextKeyView === paneSwitch && paneSwitch.nextKeyView === paneInput && paneInput.nextKeyView === searchField,
                "Settings pane controls did not wrap back to search field")

        // Tab from empty window reaches search field, then leaves search field cleanly and wraps back.
        settingsWindow.makeFirstResponder(nil)
        sendTab(in: settingsWindow, shift: false)
        require(focusedControl(in: settingsWindow) === searchField, "Tab from Settings window did not reach search field")
        sendTab(in: settingsWindow, shift: false)
        require(focusedControl(in: settingsWindow) === sidebarOutline, "Tab got stuck in Settings search field")
        sendTab(in: settingsWindow, shift: false)
        require(focusedControl(in: settingsWindow) === paneReset, "Tab from Settings sidebar did not reach pane Pressable")
        sendTab(in: settingsWindow, shift: false)
        let afterReset = focusedControl(in: settingsWindow)
        require(afterReset === (paneSwitch.canBecomeKeyView ? paneSwitch : paneInput),
                "Tab from Settings pane Pressable did not advance to next control")
        if afterReset === paneSwitch {
            sendTab(in: settingsWindow, shift: false)
            require(focusedControl(in: settingsWindow) === paneInput, "Tab did not reach Settings pane text input")
        }
        sendTab(in: settingsWindow, shift: false)
        require(focusedControl(in: settingsWindow) === searchField, "Tab from last Settings control did not wrap to search field")

        // Switching tabs updates the loop to the newly visible tab pane.
        let tabView = settingsRenderer.boxes["settings-tabs"]!.control as! CraftMacTabView
        tabView.selectTabViewItem(at: 1)
        let themeBtn = settingsRenderer.boxes["pane-theme-btn"]!
        require(sidebarOutline.nextKeyView === themeBtn && themeBtn.nextKeyView === searchField,
                "Switching TabView did not rebuild the key-view loop for the active tab")

        // Collapsing the sidebar pane removes its controls from the loop and expanding restores them.
        let split = settingsRenderer.boxes["settings-split"]!.control as! CraftMacSplit
        split.setCollapsed(0, true)
        require(settingsWindow.initialFirstResponder === themeBtn && themeBtn.nextKeyView == nil,
                "Collapsing sidebar pane left hidden sidebar controls in the key-view loop")
        split.setCollapsed(0, false)
        require(searchField.nextKeyView === sidebarOutline && sidebarOutline.nextKeyView === themeBtn && themeBtn.nextKeyView === searchField,
                "Expanding sidebar pane did not restore sidebar controls to the key-view loop")

        // Modal sheet gets its own isolated key-view loop without disturbing the parent window's loop.
        settingsRenderer.render(settingsTree(showModal: true))
        guard let sheetPanel = settingsRenderer.sheets["confirm-modal"] else {
            return require(false, "Modal sheet panel was not created")
        }
        let modalCancel = settingsRenderer.boxes["modal-cancel"]!
        let modalConfirm = settingsRenderer.boxes["modal-confirm"]!
        require(sheetPanel.initialFirstResponder === modalCancel, "Modal sheet initialFirstResponder was not set")
        require(modalCancel.nextKeyView === modalConfirm && modalConfirm.nextKeyView === modalCancel,
                "Modal sheet controls did not form an isolated circular loop")
        require(searchField.nextKeyView === sidebarOutline, "Showing a modal sheet corrupted the parent window key-view loop")
        settingsRenderer.render(settingsTree(showModal: false))
        require(settingsRenderer.sheets["confirm-modal"] == nil, "Dismissing modal did not close sheet")
    }

    /// A strip of tabs beside the traffic lights: AppKit must not inset it by the title bar it sits under.
    static func titleBarStripChecks(_ runtime: CraftMacRuntime) {
        let renderer = CraftMacRenderer(runtime: runtime)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.titlebarAppearsTransparent = true
        window.contentView = renderer.root; renderer.window = window
        renderer.root.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "column"], [
            node("strip", "ScrollView", ["height": 42, "flexDirection": "row", "alignItems": "center"], (0..<8).map { index in
                node("tab-\(index)", "View", ["width": 100, "height": 30], props: index == 7 ? ["testID": "last"] : [:])
            }, props: ["horizontal": true, "scrollTarget": "last"]),
        ]))
        window.layoutIfNeeded()
        let strip = renderer.boxes["strip"]!, last = renderer.boxes["tab-7"]!
        let drawn = strip.convert(last.bounds, from: last)
        require(window.contentLayoutRect.height < 300, "The strip check needs a window whose title bar covers its content")
        require(abs(drawn.midY - 21) < 1, "A horizontal strip under the title bar drew its content at \(drawn), outside its own height")
        require(drawn.maxX <= strip.bounds.width + 1, "A strip did not scroll to the tab it was asked to show")
    }

    static func pressableChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        func accessibleTree(from root: Any) -> [(role: NSAccessibility.Role?, label: String, id: String, element: AnyObject)] {
            var found: [(NSAccessibility.Role?, String, String, AnyObject)] = []
            func visit(_ item: Any) {
                if let view = item as? NSView {
                    if view.isAccessibilityElement() {
                        found.append((view.accessibilityRole(), view.accessibilityLabel() ?? "", view.accessibilityIdentifier(), view))
                    }
                    for child in view.accessibilityChildren() ?? [] { visit(child) }
                } else if let cell = item as? NSCell {
                    found.append((cell.accessibilityRole(), cell.accessibilityLabel() ?? cell.accessibilityTitle() ?? "", cell.accessibilityIdentifier(), cell))
                } else if let el = item as? NSAccessibilityElement {
                    for child in el.accessibilityChildren() ?? [] { visit(child) }
                }
            }
            visit(root)
            return found
        }

        func renderOptions(disabled: Bool = false, hidden: Bool = false, displayNone: Bool = false, accessibilityHidden: Bool = false, ancestorHidden: Bool = false) {
            let caption = node("options-caption", "Text", props: ["text": "Options"])
            var style: [String: Any] = ["width": 100, "height": 40, "borderRadius": 20]
            if displayNone { style["display"] = "none" }
            let options = node("options", "Pressable", style, [caption], props: [
                "testID": "menu-item-options",
                "accessibilityLabel": "Options for Diner Coffee",
                "disabled": disabled,
                "hidden": hidden,
                "accessibilityHidden": accessibilityHidden,
            ], events: ["onPress": "open-options"])
            let wrapper = node("options-wrap", "View", ancestorHidden ? ["display": "none"] : [:], [options])
            renderer.render(node("root", "View", ["flexGrow": 1], [wrapper]))
        }

        renderOptions()
        let options = renderer.boxes["options"]!
        require(options.isAccessibilityElement() && options.accessibilityRole() == .button, "A labelled Pressable is missing its accessible button")
        require(options.accessibilityIdentifier() == "menu-item-options" && options.accessibilityLabel() == "Options for Diner Coffee", "The Pressable lost its name or identifier")
        require((options.accessibilityChildren() ?? []).isEmpty, "A leaf named Pressable should not expose duplicate static-text children")
        require(options.control?.accessibilityLabel() == nil, "A named Pressable should not duplicate its label on its inner flow")
        let initialTree = accessibleTree(from: window.contentView!)
        require(initialTree.contains { $0.role == .button && $0.id == "menu-item-options" && $0.label == "Options for Diner Coffee" },
                "The named Pressable was absent from the window accessibility tree")
        require(window.makeFirstResponder(options), "The Pressable could not take keyboard focus")
        require(options.focusRingType == .exterior, "Keyboard navigation lost the focus indicator")
        let pointerClick = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        options.mouseDown(with: pointerClick)
        renderOptions()
        require(options.focusRingType == .none, "Pointer selection acquired a keyboard ring after rendering")
        let before = runtime.events.count
        require(options.accessibilityPerformPress(), "The accessible Press action failed")
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!
        options.keyDown(with: space)
        let repeatSpace = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: true, keyCode: 49)!
        options.keyDown(with: repeatSpace)
        require(options.focusRingType == .exterior, "Keyboard activation did not restore the focus ring")
        let mask = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 100, pixelsHigh: 40, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: mask)
        NSColor.black.setFill()
        options.drawFocusRingMask()
        NSGraphicsContext.restoreGraphicsState()
        require(mask.colorAt(x: 0, y: 0)!.alphaComponent == 0 && mask.colorAt(x: 50, y: 20)!.alphaComponent == 1,
                "The focus mask must follow the rounded press target")
        require(runtime.events.dropFirst(before).map(\.0) == ["open-options", "open-options"], "Accessibility and keyboard activation must each dispatch one press")

        // Disabled resigns focus and refuses accessibility, keyboard, and mouse activation.
        renderOptions(disabled: true)
        require(renderer.boxes["options"] === options, "Updating a Pressable recreated it")
        require(options.isAccessibilityElement() && !options.isAccessibilityEnabled(), "A disabled Pressable did not report its disabled state")
        require(window.firstResponder !== options, "Disabling a focused Pressable left it as first responder")
        require(!options.acceptsFirstResponder && !options.accessibilityPerformPress(), "A disabled Pressable could still be activated")
        options.keyDown(with: space)
        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        options.mouseDown(with: click)
        require(runtime.events.count == before + 2, "The disabled Pressable dispatched an action")

        // Hidden (hidden prop, display: none, accessibilityHidden, and hidden ancestor) refuses activation.
        renderOptions()
        require(window.makeFirstResponder(options), "Re-enabled Pressable could not regain focus")
        renderOptions(hidden: true)
        require(!options.isAccessibilityElement() && !options.acceptsFirstResponder && !options.accessibilityPerformPress(), "A hidden Pressable stayed accessible or activatable")
        require(window.firstResponder !== options, "Hiding a focused Pressable left it as first responder")
        options.keyDown(with: space)
        options.mouseDown(with: click)
        require(runtime.events.count == before + 2, "A hidden Pressable dispatched an action")

        renderOptions(displayNone: true)
        require(!options.isAccessibilityElement() && !options.acceptsFirstResponder && !options.accessibilityPerformPress(), "A display:none Pressable stayed accessible or activatable")
        options.mouseDown(with: click)
        require(runtime.events.count == before + 2, "A display:none Pressable dispatched an action")

        renderOptions(accessibilityHidden: true)
        require(!options.isAccessibilityElement() && !options.acceptsFirstResponder && !options.accessibilityPerformPress(), "An accessibilityHidden Pressable stayed accessible or activatable")
        require(options.control?.accessibilityLabel() == nil, "An accessibilityHidden Pressable leaked its label to its inner flow")

        renderOptions(ancestorHidden: true)
        require(!options.acceptsFirstResponder && !options.accessibilityPerformPress(), "A Pressable inside a hidden ancestor stayed activatable")
        options.keyDown(with: space)
        options.mouseDown(with: click)
        require(runtime.events.count == before + 2, "A Pressable inside a hidden ancestor dispatched an action")

        // Explicit accessibilityRole="button" falls back to child text when accessibilityLabel is omitted.
        let roleButton = node("role-options", "Pressable", ["width": 100, "height": 40], [
            node("role-caption", "Text", props: ["text": "Options"]),
        ], props: ["testID": "role-options", "accessibilityRole": "button"], events: ["onPress": "open-role-options"])
        renderer.render(node("root", "View", ["flexGrow": 1], [roleButton]))
        let roleBox = renderer.boxes["role-options"]!
        require(roleBox.isAccessibilityElement() && roleBox.accessibilityRole() == .button && roleBox.accessibilityLabel() == "Options",
                "A Pressable with accessibilityRole=button did not fall back to its text label")

        // A named Pressable wrapping a nested interactive control keeps that control in the accessibility tree.
        let nestedOpt = node("nested-opt", "Pressable", ["width": 80, "height": 30], [
            node("nested-opt-text", "Text", props: ["text": "Options"]),
        ], props: ["testID": "nested-options", "accessibilityLabel": "Options for Diner Coffee"], events: ["onPress": "nested-open"])
        let outerCard = node("outer-card", "Pressable", ["width": 240, "height": 60], [nestedOpt],
                             props: ["testID": "card-press", "accessibilityLabel": "Diner Coffee"], events: ["onPress": "card-open"])
        renderer.render(node("root", "View", ["flexGrow": 1], [outerCard]))
        let nestedTree = accessibleTree(from: window.contentView!)
        require(nestedTree.contains { $0.role == .button && $0.id == "nested-options" && $0.label == "Options for Diner Coffee" },
                "A nested named Pressable inside a named Pressable was hidden from the accessibility tree")

        // Dynamic filtering inside a ScrollView keeps the filtered item's Pressable and nested Button discoverable.
        func menuItem(_ id: String, _ name: String) -> [String: Any] {
            let opt = node("\(id)-opt", "Pressable", ["width": 90, "height": 32], [
                node("\(id)-opt-text", "Text", props: ["text": "Options"]),
            ], props: ["testID": "\(id)-options", "accessibilityLabel": "Options for \(name)"], events: ["onPress": "opt-\(id)"])
            let add = node("\(id)-add", "Button", ["width": 80, "height": 32], props: ["title": "Add \(name)", "testID": "\(id)-add"], events: ["onPress": "add-\(id)"])
            return node(id, "View", ["flexDirection": "row", "height": 48], [
                node("\(id)-name", "Text", props: ["text": name]), opt, add,
            ])
        }
        var menuListNode = node("menu-list", "View", [:], [menuItem("tea", "Mint Tea"), menuItem("coffee", "Diner Coffee")])
        let scrollNode = node("menu-scroll", "ScrollView", ["flexGrow": 1], [menuListNode])
        let menuRoot = node("root", "View", ["flexGrow": 1], [scrollNode])
        renderer.render(menuRoot)

        menuListNode = node("menu-list", "View", [:], [menuItem("coffee", "Diner Coffee")])
        let parents: [String: String] = ["menu-scroll": "root", "menu-list": "menu-scroll"]
        let updated = renderer.update(["menu-list"], parentOf: { parents[$0] }, node: { $0 == "menu-list" ? menuListNode : nil })
        require(updated, "Dynamic menu filter update should succeed in place")
        let filteredTree = accessibleTree(from: window.contentView!)
        require(filteredTree.contains { $0.role == .button && $0.id == "coffee-options" && $0.label == "Options for Diner Coffee" },
                "Filtered menu item Pressable was absent from the window accessibility tree")
        require(filteredTree.contains { $0.role == .button && $0.id == "coffee-add" && $0.label == "Add Diner Coffee" },
                "Filtered menu item Button was absent from the window accessibility tree")
        require(!filteredTree.contains { $0.id == "tea-options" }, "Removed menu item stayed in the accessibility tree after filtering")

        let caption = node("caption", "Text", ["width": 120, "height": 36], props: ["text": "Drag here"])
        let action = node("action", "Button", ["width": 72, "height": 32], props: ["title": "More"], events: ["onPress": "menu"])
        let detail = node("detail", "Pressable", ["width": 72, "height": 32], [node("count", "Text", props: ["text": "2"])], events: ["onPress": "details"])
        let row = node("row", "Pressable", ["flexDirection": "row", "height": 40], [caption, action, detail],
                       props: ["draggable": true], events: ["onPress": "open"])
        renderer.render(node("root", "View", ["flexGrow": 1], [row]))
        let box = renderer.boxes["row"]!
        func center(_ name: String) -> CGPoint {
            let child = renderer.boxes[name]!
            return child.convert(CGPoint(x: child.bounds.midX, y: child.bounds.midY), to: box.superview)
        }
        require(box.hitTest(center("action")) === renderer.boxes["action"]!.control, "The parent intercepted the embedded button")
        require(box.hitTest(center("detail")) === renderer.boxes["detail"], "The parent intercepted the embedded action")
        require(box.hitTest(center("caption")) === box, "Plain text stole the drag target")
        let point = box.superview!.convert(center("caption"), to: nil)
        func mouse(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        let count = runtime.events.count
        box.mouseDown(with: mouse(.leftMouseDown))
        require(runtime.events.count == count, "A potential drag activated the row on mouse down")
        box.mouseUp(with: mouse(.leftMouseUp))
        require(runtime.events.count == count + 1 && runtime.events.last?.0 == "open", "A click must activate exactly once")
        box.mouseDown(with: mouse(.leftMouseDown))
        box.downPoint = nil // The drag session took the gesture.
        box.mouseUp(with: mouse(.leftMouseUp))
        require(runtime.events.count == count + 1, "A drag must not activate the row")
    }

    static func buttonTitleChecks(_ renderer: CraftMacRenderer, _ window: NSWindow) {
        let originalAppearance = window.appearance
        defer { window.appearance = originalAppearance }

        func renderButton(color: String?, background: String, iconOnly: Bool = false) {
            var style: [String: Any] = ["width": 260, "height": 48, "fontSize": 16, "backgroundColor": background]
            if let color { style["color"] = color }
            renderer.render(node("root", "View", ["flexGrow": 1], [
                node("explore", "Button", style, props: [
                    "title": "Explore all nearby places", "symbol": "magnifyingglass", "iconOnly": iconOnly,
                ]),
            ]))
        }

        let themes: [(NSAppearance.Name, String, String)] = [
            (.aqua, "#ffffff", "#171717"), (.darkAqua, "#171717", "#ffffff"),
        ]
        for (appearance, foreground, background) in themes {
            window.appearance = NSAppearance(named: appearance)
            renderButton(color: foreground, background: background)
            let button = renderer.boxes["explore"]!.control as! NSButton
            require(window.makeFirstResponder(button), "The Explore button did not take keyboard focus")
            let titleColor = button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            require(titleColor == CraftMacColor.parse(foreground), "The focused title did not use the authored foreground in \(appearance.rawValue)")
            require(button.contentTintColor == CraftMacColor.parse(foreground), "The button icon lost the authored foreground")
            require(button.accessibilityLabel() == "Explore all nearby places", "The button lost its accessible name")
        }

        let button = renderer.boxes["explore"]!.control as! NSButton
        renderButton(color: nil, background: "#ffffff")
        require(renderer.boxes["explore"]!.control === button, "A color update recreated the button")
        let defaultTitleColor = button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        require(defaultTitleColor == .controlTextColor, "Removing the style did not restore the native title foreground")
        renderButton(color: "#ffffff", background: "#171717", iconOnly: true)
        require(button.attributedTitle.string.isEmpty && button.image != nil, "An icon-only button gained a visual title")
        require(button.accessibilityLabel() == "Explore all nearby places", "The icon-only button lost its accessible name")

        // A primary action with its own fill keeps a readable title when its window is not key, and gives the fill up while disabled.
        func primaryActions(createDisabled: Bool) -> [String: Any] { node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [
            node("filled-primary", "Button", ["color": "#ffffff", "backgroundColor": "#4a52d6"], props: ["variant": "primary", "title": "Open"]),
            node("filled-disabled", "Button", ["color": "#ffffff", "backgroundColor": "#4a52d6"], props: ["variant": "primary", "title": "Create", "disabled": createDisabled]),
            node("plain-primary", "Button", props: ["variant": "primary", "title": "Save"]),
        ]) }
        renderer.render(primaryActions(createDisabled: true))
        require(renderer.root.window?.isKeyWindow != true, "The inactive title checks need a window that is not key")
        func titleColor(_ id: String) -> NSColor? {
            renderer.boxes[id]!.updateButtonTint()
            return (renderer.boxes[id]!.control as! NSButton).attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        }
        let filledTitle = titleColor("filled-primary")!.usingColorSpace(.sRGB)!
        require(filledTitle.redComponent > 0.99 && filledTitle.alphaComponent > 0.99, "A filled primary button lost its title color in an inactive window")
        func fill(_ id: String) -> CGFloat { renderer.boxes[id]!.layer?.backgroundColor?.alpha ?? 0 }
        require(titleColor("filled-disabled") == .controlTextColor && fill("filled-disabled") == 0, "A disabled primary button kept a fill its title cannot be read on")
        require(fill("filled-primary") == 1, "An enabled primary button lost its fill")
        renderer.render(primaryActions(createDisabled: false))
        require(titleColor("filled-disabled")!.usingColorSpace(.sRGB)!.redComponent > 0.99 && fill("filled-disabled") == 1, "Enabling a primary button did not restore its fill and title")
        renderer.render(primaryActions(createDisabled: true))
        if renderer.root.window != nil {
            require(titleColor("plain-primary") == .controlTextColor, "An unfilled primary button kept a light title without its accent bezel")
        }

        // Native macOS circular `?` Help button (#677)
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "row"], [
            node("help-variant", "Button", ["width": 24, "height": 24], props: ["variant": "help"]),
            node("help-bezel", "Button", ["width": 24, "height": 24], props: ["bezelStyle": "help", "accessibilityLabel": "Accounts Help"]),
        ]))
        let helpVariant = renderer.boxes["help-variant"]!.control as! NSButton
        require(helpVariant.bezelStyle == .helpButton, "variant: 'help' did not configure NSButton.BezelStyle.helpButton")
        require(helpVariant.isBordered, "Help button must stay bordered for native circular chrome")
        require(helpVariant.title.isEmpty, "Help button must not render visible title text beside the ? glyph")
        require(helpVariant.accessibilityLabel() == "Help", "Help button did not default its accessible label to Help")

        let helpBezel = renderer.boxes["help-bezel"]!.control as! NSButton
        require(helpBezel.bezelStyle == .helpButton, "bezelStyle: 'help' did not configure NSButton.BezelStyle.helpButton")
        require(helpBezel.accessibilityLabel() == "Accounts Help", "Help button did not preserve custom accessibilityLabel")

        // Switching a reused button back from help restores standard rounded bezel and visible title
        renderer.render(node("root", "View", ["flexGrow": 1], [
            node("help-variant", "Button", ["width": 120, "height": 32], props: ["title": "Done"]),
        ]))
        let reverted = renderer.boxes["help-variant"]!.control as! NSButton
        require(reverted.bezelStyle == .rounded && reverted.title == "Done", "Reused Help button did not revert to rounded bezel")
    }

    // MARK: Svg (#618)

    static func chart(_ points: [CGFloat]) -> [String: Any] {
        // A line chart as stx compiles one: a 100x50 viewBox, a polyline of the data, an axis, a dot and a label.
        var geometry: [CGFloat] = []
        for (index, value) in points.enumerated() { geometry += [index == 0 ? 0 : 1, CGFloat(index) * 100 / CGFloat(points.count - 1), 50 - value] }
        let line = node("line", "Path", [:], props: ["geometry": geometry, "fill": "none", "stroke": "#ff0000", "strokeWidth": 4, "strokeLinecap": "round", "strokeLinejoin": "round"])
        let axis = node("axis", "Line", [:], props: ["geometry": [0, 0, 49.5, 1, 100, 49.5], "stroke": "label", "strokeWidth": 1, "strokeDasharray": [2, 1]])
        let rect = node("bar", "Rect", [:], props: ["geometry": [0, 0, 0, 1, 10, 0, 1, 10, 10, 1, 0, 10, 4], "fill": "rgb(0, 0, 255)", "fillOpacity": 0.5])
        let dot = node("dot", "Circle", [:], props: ["geometry": [0, 94, 8, 2, 94, 10.21, 92.21, 12, 90, 12, 2, 87.79, 12, 86, 10.21, 86, 8, 2, 86, 5.79, 87.79, 4, 90, 4, 2, 92.21, 4, 94, 5.79, 94, 8, 4], "fill": "currentColor"])
        let poly = node("poly", "Polygon", [:], props: ["geometry": [0, 20, 0, 1, 30, 0, 1, 25, 8, 4], "fill": "#0f0"])
        let polyline = node("polyline", "Polyline", [:], props: ["geometry": [0, 40, 2, 1, 50, 2, 1, 60, 4], "fill": "none", "stroke": "#000"])
        let ellipse = node("ellipse", "Ellipse", [:], props: ["geometry": [0, 70, 2, 3, 75, 0, 80, 2, 3, 75, 4, 70, 2, 4], "fill": "#00f"])
        let text = node("label", "SvgText", ["fontSize": 6], ["Peak"], props: ["x": 50, "y": 8, "textAnchor": "middle"])
        let group = node("group", "G", ["color": "#00ff00"], [dot, poly, polyline, ellipse, text])
        return node("chart", "Svg", ["width": 200, "height": 100], [axis, rect, line, group], props: ["viewBox": [0, 0, 100, 50], "accessibilityLabel": "Requests per day"], events: ["onPress": "chart-press"])
    }

    static func svgChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime) {
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [chart([10, 40, 20])]))
        let box = renderer.boxes["chart"]!
        let drawing = box.control as! CraftMacSvgView
        require(box.frame.size == CGSize(width: 200, height: 100), "A drawing its style sizes took \(box.frame.size)")
        require(renderer.boxes["line"] == nil, "A shape inside a drawing was made a box of its own")
        var rep = pixels(drawing)
        require(Set(drawing.drawnShapes) == ["Line", "Rect", "Path", "Circle", "Polygon", "Polyline", "Ellipse", "SvgText"], "Primitives went undrawn: \(drawing.drawnShapes)")
        // The polyline's middle point, (50, 10) in the viewBox, is (100, 20) in the view: stroked red.
        let middle = rgb(rep, drawing, 100, 20)
        require(middle.0 - middle.1 > 80 && middle.0 - middle.2 > 80, "The chart's line was not stroked at its data point: \(middle)")
        // The rect is blue at half opacity over nothing.
        let bar = rgb(rep, drawing, 10, 10)
        require(bar.2 - bar.0 > 100 && bar.3 > 100 && bar.3 < 160, "A rect's fill or fill opacity was lost: \(bar)")
        // The dot inherits the group's colour through currentColor.
        let dot = rgb(rep, drawing, 180, 16)
        require(dot.1 - dot.0 > 80, "currentColor did not follow the group's colour: \(dot)")
        require(drawing.isAccessibilityElement() && drawing.accessibilityLabel() == "Requests per day" && drawing.accessibilityRole() == .image, "The drawing has no accessibility label")

        // New data redraws the same view: the line moves, nothing is recreated.
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [chart([10, 10, 20])]))
        require(renderer.boxes["chart"] === box && box.control === drawing, "Changing the data recreated the drawing")
        rep = pixels(drawing)
        let moved = rgb(rep, drawing, 100, 20)
        require(!(moved.0 - moved.1 > 80), "The old line stayed drawn after the data changed")
        let lowered = rgb(rep, drawing, 100, 80)
        require(lowered.0 - lowered.1 > 80, "The new line was not drawn: \(lowered)")

        // An in-place update of one shape (a mutation's affected id) reaches the drawing that holds it.
        var tree: [String: [String: Any]] = [:]
        var parents: [String: String] = [:]
        func index(_ node: [String: Any], parent: String?) {
            let id = node["id"] as! String
            tree[id] = node; parents[id] = parent
            for case let child as [String: Any] in node["children"] as? [Any] ?? [] { index(child, parent: id) }
        }
        index(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [chart([40, 40, 40])]), parent: nil)
        require(renderer.update(["line"], parentOf: { parents[$0] }, node: { tree[$0] }), "A shape's change could not be drawn in place")
        rep = pixels(drawing)
        let top = rgb(rep, drawing, 100, 20)
        require(top.0 - top.1 > 80 && renderer.boxes["chart"] === box, "An in-place shape update did not redraw its drawing")

        // Colours follow the appearance: the axis is `label`, dark in light mode and light in dark mode.
        let original = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .aqua)
        let lightAxis = rgb(pixels(drawing), drawing, 1, 99)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        drawing.appearance = NSAppearance(named: .darkAqua)
        let darkAxis = rgb(pixels(drawing), drawing, 1, 99)
        require(lightAxis.0 < 100 && darkAxis.0 > 150, "A system colour did not follow the appearance: light \(lightAxis), dark \(darkAxis)")
        drawing.appearance = nil
        NSApp.appearance = original

        // `preserveAspectRatio="none"` stretches each axis; the default centres at one scale.
        let meet = CraftMacSvgView.transform(box: CGRect(x: 0, y: 0, width: 100, height: 50), bounds: CGSize(width: 200, height: 200), preserveAspectRatio: nil)!
        require(CGPoint(x: 0, y: 0).applying(meet) == CGPoint(x: 0, y: 50), "The default aspect ratio did not centre the drawing")
        let stretch = CraftMacSvgView.transform(box: CGRect(x: 0, y: 0, width: 100, height: 50), bounds: CGSize(width: 200, height: 200), preserveAspectRatio: "none")!
        require(CGPoint(x: 100, y: 50).applying(stretch) == CGPoint(x: 200, y: 200), "preserveAspectRatio=none did not stretch the drawing")

        // Without a height, a drawing takes its viewBox's proportions at the width it is given.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("auto", "Svg", [:], props: ["viewBox": "0 0 100 25"])]))
        require(abs(renderer.boxes["auto"]!.frame.height - 100) < 1, "A drawing without a height ignored its viewBox: \(renderer.boxes["auto"]!.frame)")

        // A press on the drawing reaches its handler.
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [chart([10, 40, 20])]))
        runtime.events.removeAll()
        let pressBox = renderer.boxes["chart"]!
        let hit = pressBox.hitTest(pressBox.superview!.convert(CGPoint(x: pressBox.frame.midX, y: pressBox.frame.midY), from: pressBox.superview))
        require(hit != nil, "A press on the drawing found no view")
        pressBox.mouseDown(with: NSEvent.mouseEvent(with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        require(runtime.events.last?.0 == "chart-press", "A press on the drawing did not fire onPress")

        // A press and pointer move on the drawing report viewBox coordinates and hit-tested shape ids.
        let hitSvg = node("hit-svg", "Svg", ["width": 200, "height": 100], [
            node("shape-us", "Path", [:], props: ["id": "US", "fill": "#4f46e5", "geometry": [0, 10, 10, 1, 90, 10, 1, 90, 90, 1, 10, 90, 4]]),
        ], props: ["viewBox": "0 0 200 100"], events: ["onPointerMove": "svg-move", "onPress": "svg-press"])
        renderer.render(node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [hitSvg]))
        runtime.events.removeAll()
        let hitBox = renderer.boxes["hit-svg"]!
        let insideWin = hitBox.convert(CGPoint(x: 50, y: 50), to: nil)
        let outsideWin = hitBox.convert(CGPoint(x: 150, y: 50), to: nil)
        hitBox.mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: insideWin, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!)
        require(runtime.events.last?.0 == "svg-move" && runtime.events.last?.1["shapeId"] as? String == "US" && abs((runtime.events.last?.1["viewBoxX"] as? Double ?? -1) - 50) < 1, "Pointer move on SVG did not report hit shape: \(String(describing: runtime.events.last))")
        hitBox.mouseDown(with: NSEvent.mouseEvent(with: .leftMouseDown, location: insideWin, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        require(runtime.events.last?.0 == "svg-press" && runtime.events.last?.1["shapeId"] as? String == "US", "Press on SVG did not report hit shape: \(String(describing: runtime.events.last))")
        hitBox.mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: outsideWin, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!)
        require(runtime.events.last?.0 == "svg-move" && runtime.events.last?.1["shapeId"] == nil, "Pointer move outside shape still reported shapeId: \(String(describing: runtime.events.last))")

        // CSS colours as the iOS host reads them.
        require(CraftMacColor.css("#f00")?.usingColorSpace(.sRGB)?.redComponent == 1, "#rgb was not read")
        require(abs((CraftMacColor.css("rgba(0, 0, 255, 0.5)")?.alphaComponent ?? 0) - 0.5) < 0.01, "rgba() lost its alpha")
    }

    // MARK: SegmentedControl, Slider and DatePicker (#620)

    static func form(_ section: String, slider: Double, date: String, disabled: Bool = false, labels: [String] = ["Overview", "Keys", "Usage"]) -> [String: Any] {
        let items = labels.map { ["label": $0, "value": $0.lowercased()] }
        return node("root", "View", ["flexGrow": 1, "alignItems": "flex-start"], [
            node("sections", "SegmentedControl", [:], props: ["items": items, "value": section, "disabled": disabled, "accessibilityLabel": "Section"], events: ["onValueChange": "section"]),
            node("zoom", "Slider", ["width": 200], props: ["value": slider, "minimumValue": 0, "maximumValue": 1, "step": 0.1, "accessibilityLabel": "Zoom"], events: ["onValueChange": "zoom", "onSlidingComplete": "zoom-done"]),
            node("since", "DatePicker", [:], props: ["mode": "date", "value": date, "minimumDate": "2026-01-01", "maximumDate": "2026-12-31", "accessibilityLabel": "Since"], events: ["onChange": "since"]),
        ])
    }

    static func formChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime) {
        renderer.render(node("root", "View", [:], [
            node("seg-compat", "SegmentedControl", props: ["segments": ["24h", "7d", "30d"], "selectedIndex": 1]),
        ]))
        let compatSeg = renderer.boxes["seg-compat"]!.control as! NSSegmentedControl
        require(compatSeg.segmentCount == 3 && compatSeg.label(forSegment: 1) == "7d" && compatSeg.selectedSegment == 1, "SegmentedControl did not accept the segments prop")

        renderer.render(node("root", "View", [:], [
            node("sections", "SegmentedControl", props: ["controlSize": "large"]),
            node("disabledAction", "Button", props: ["variant": "primary", "disabled": true, "title": "Create"]),
            node("filter", "Checkbox", props: ["checked": true]),
            node("secret", "TextInput", props: ["type": "password", "controlSize": "large", "accessibilityLabel": "Password"]),
            node("members", "Picker", props: ["options": [["value": "1", "label": "Sam"], ["value": "2", "label": "Sam"]], "value": "2"]),
            node("period", "Picker", props: ["items": [["value": "this", "label": "This period"], ["value": "last", "label": "Last period"], ["value": 30, "label": "Last 30 days", "disabled": true]], "selectedValue": "last"]),
        ], props: ["appearance": "dark"]))
        let disabledAction = renderer.boxes["disabledAction"]!.control as! NSButton
        require(!disabledAction.isEnabled && disabledAction.bezelColor == nil, "A disabled action kept its accent fill")
        let filter = renderer.boxes["filter"]!.control as! NSButton
        require(!filter.isBordered && filter.state == .on, "Checkbox received a push button border")
        let members = renderer.boxes["members"]!.control as! NSPopUpButton
        require(members.numberOfItems == 2 && members.indexOfSelectedItem == 1, "A duplicate name hid a picker option")
        let period = renderer.boxes["period"]!.control as! NSPopUpButton
        require(period.itemTitles == ["This period", "Last period", "Last 30 days"] && period.titleOfSelectedItem == "Last period", "A picker did not show its items or their selection")
        require(period.item(at: 0)?.isEnabled == true && period.item(at: 2)?.isEnabled == false, "A picker offered a disabled item")
        require(renderer.boxes["secret"]!.control?.accessibilityLabel() == "Password", "Secure input lost its accessible name")
        let large = renderer.boxes["sections"]!.control as! NSSegmentedControl
        require(large.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua, "Native controls did not inherit the dark surface")
        require(large.controlSize == .large && (renderer.boxes["secret"]!.control as? NSSecureTextField)?.controlSize == .large, "Form control sizes were ignored")
        renderer.render(node("root", "View", ["width": 400, "height": 200], [
            node("find", "TextInput", ["width": 216, "height": 26], props: ["type": "search", "placeholder": "Search"]),
            node("name", "TextInput", ["width": 216, "height": 26], props: ["placeholder": "Name"]),
        ]))
        renderer.root.layoutSubtreeIfNeeded()
        let find = renderer.boxes["find"]!, search = find.control as! NSSearchField
        // AppKit draws a search field's ends a point outside its frame, and its focus ring further out still.
        require(search.frame.minX == 1 && search.frame.maxX == find.bounds.width - 1 && search.frame.height == find.bounds.height, "A search field has no room for its border: \(search.frame) in \(find.bounds)")
        require(!find.clipsToBounds && find.layer?.masksToBounds != true, "A search field's focus ring is cut off")
        require(renderer.boxes["name"]!.clipsToBounds, "A plain field stopped clipping to its box")
        renderer.render(form("keys", slider: 0.3, date: "2026-10-12"))
        let segments = renderer.boxes["sections"]!.control as! NSSegmentedControl
        let slider = renderer.boxes["zoom"]!.control as! NSSlider
        let picker = renderer.boxes["since"]!.control as! NSDatePicker
        require(renderer.boxes["root"]!.appearance == nil && segments.controlSize == .regular, "An appearance or size override survived removal")
        require(segments.segmentCount == 3 && segments.label(forSegment: 1) == "Keys" && segments.selectedSegment == 1, "The segments or their selection were not applied")
        require(abs(slider.doubleValue - 0.3) < 0.0001 && slider.numberOfTickMarks == 11 && slider.allowsTickMarkValuesOnly, "The slider's value or steps were not applied")
        require(CraftMacDates.event(picker.dateValue, mode: "date")["value"] as? String == "2026-10-12" && picker.datePickerElements == .yearMonthDay, "The date picker's value or mode was not applied")
        require(segments.accessibilityLabel() == "Section" && slider.accessibilityLabel() == "Zoom" && picker.accessibilityLabel() == "Since", "A form control has no accessibility label")
        require(renderer.boxes["zoom"]!.frame.width == 200 && renderer.boxes["sections"]!.frame.width > 100, "A form control was not sized")

        // A person's change reports the iOS payloads: { value, index }, { value }, { value, iso, timestamp }.
        runtime.events.removeAll()
        segments.selectedSegment = 2; renderer.boxes["sections"]!.segmentChanged()
        require(runtime.events.last?.0 == "section" && (runtime.events.last?.1["nativeEvent"] as? [String: Any])?["value"] as? String == "usage" && runtime.events.last?.1["index"] as? Int == 2, "A segment change sent \(String(describing: runtime.events.last))")
        slider.doubleValue = 0.73; renderer.boxes["zoom"]!.slid()
        let slid = runtime.events.filter { $0.0 == "zoom" }.last?.1
        require(slid?["value"] as? Double == 0.7 && abs(slider.doubleValue - 0.7) < 0.0001, "A slider change was not snapped to its step: \(String(describing: slid))")
        require(runtime.events.contains { $0.0 == "zoom-done" }, "A slider change outside a drag did not complete")
        picker.dateValue = CraftMacDates.date("2026-11-02")!; renderer.boxes["since"]!.datePicked()
        let picked = runtime.events.last!
        require(picked.0 == "since" && picked.1["value"] as? String == "2026-11-02" && picked.1["iso"] is String && picked.1["timestamp"] is Double, "A date change sent \(picked)")

        // A state change updates each control in place; nothing is recreated.
        renderer.render(form("overview", slider: 0.5, date: "2026-03-04", disabled: true))
        require(renderer.boxes["sections"]!.control === segments && renderer.boxes["zoom"]!.control === slider && renderer.boxes["since"]!.control === picker, "A prop change recreated a form control")
        require(segments.selectedSegment == 0 && !segments.isEnabled && abs(slider.doubleValue - 0.5) < 0.0001 && CraftMacDates.event(picker.dateValue, mode: "date")["value"] as? String == "2026-03-04", "A prop change did not reach its control")
        renderer.render(form("usage", slider: 0.5, date: "2026-03-04", labels: ["Overview", "Usage"]))
        require(segments.segmentCount == 2 && segments.selectedSegment == 1, "New segments or their selection were not applied")
        // Out-of-range dates clamp to the picker's bounds, and the date modes map to AppKit's elements.
        require(picker.minDate != nil && picker.maxDate != nil, "The date bounds were not applied")
        renderer.render(node("root", "View", ["flexGrow": 1], [node("since", "DatePicker", [:], props: ["mode": "datetime", "value": "2026-03-04T07:30", "display": "inline"])]))
        require(picker.datePickerElements == [.yearMonthDay, .hourMinute] && picker.datePickerStyle == .clockAndCalendar, "The datetime mode or inline display was not applied")
        require(CraftMacDates.event(picker.dateValue, mode: "datetime")["value"] as? String == "2026-03-04T07:30", "A datetime value was not read")
        // The controls take keyboard focus (full keyboard access drives them with the arrow keys).
        require(segments.acceptsFirstResponder && slider.acceptsFirstResponder && picker.acceptsFirstResponder, "A form control cannot be reached from the keyboard")
    }

    // MARK: Table-backed lists (#624)

    static func key(_ code: UInt16, _ characters: String) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }

    static func tableChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        func list(_ keys: [Int], selected: [String]? = nil, columns: Bool = false, mode: String = "multiple") -> [String: Any] {
            let rows: [[String: Any]] = keys.map { index in
                columns
                    ? node("row\(index)", "View", ["flexDirection": "row"], [node("name\(index)", "Text", [:], props: ["text": "Key \(index)", "column": "name"]), node("used\(index)", "Text", [:], props: ["text": "\(index * 3)", "column": "used"])], props: ["key": "k\(index)"])
                    : node("row\(index)", "Text", ["height": 24], props: ["text": "Key \(index)", "key": "k\(index)"])
            }
            var props: [String: Any] = ["selectionMode": mode, "rowHeight": 24]
            if let selected { props["selectedKeys"] = selected }
            if columns { props["columns"] = [["key": "name", "title": "Name", "width": 200, "sortable": true], ["key": "used", "title": "Requests", "width": 100, "minWidth": 60, "sortable": true]] }
            return node("root", "View", ["flexGrow": 1], [node("keys", "FlatList", ["flexGrow": 1], rows, props: props, events: ["onSelectionChange": "select", "onRowActivate": "activate", "onSortChange": "sort", "onRowContextMenu": "menu"])])
        }
        renderer.render(list(Array(0..<10_000)))
        window.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        let box = renderer.boxes["keys"]!
        let table = box.control as! CraftMacTable
        table.table.layoutSubtreeIfNeeded(); table.table.displayIfNeeded()
        require(table.table.numberOfRows == 10_000, "The table did not take its rows")
        require(table.live.count > 0 && table.live.count < 40 && renderer.boxes.count < 60, "A 10,000 row table made \(table.live.count) row views and \(renderer.boxes.count) boxes")
        // Scrolling far down shows rows from there, made then, and drops the ones scrolled away.
        table.table.scrollRowToVisible(9_000); table.table.layoutSubtreeIfNeeded(); table.table.displayIfNeeded()
        require(table.live["row9000"] != nil && table.live["row0"] == nil && renderer.boxes["row0"] == nil && table.live.count < 60, "Scrolling did not reuse row views: \(table.live.count)")
        table.table.scrollRowToVisible(0); table.table.layoutSubtreeIfNeeded()

        // Arrow keys move the selection and report it; Return activates the selected row.
        runtime.events.removeAll()
        window.makeFirstResponder(table.table)
        table.applySelection(["k0"])
        table.table.keyDown(with: key(125, String(UnicodeScalar(NSDownArrowFunctionKey)!)))
        require(table.selectedKeys() == ["k1"], "The down arrow did not move the selection: \(table.selectedKeys())")
        let selection = runtime.events.last { $0.0 == "select" }?.1["selectedKeys"] as? [String]
        require(selection == ["k1"], "Moving the selection did not fire onSelectionChange: \(String(describing: selection))")
        table.table.keyDown(with: key(36, "\r"))
        require(runtime.events.last?.0 == "activate" && runtime.events.last?.1["key"] as? String == "k1" && runtime.events.last?.1["index"] as? Int == 1, "Return did not fire onRowActivate")
        table.table.selectAll(nil)
        require(table.selectedKeys().count == 10_000, "Command-A did not select every row in multiple mode")

        // The screen's selection is applied without being reported back, and survives rows inserted and removed.
        runtime.events.removeAll()
        renderer.render(list(Array(0..<20), selected: ["k5", "k7"]))
        require(table === renderer.boxes["keys"]!.control && table.selectedKeys() == ["k5", "k7"], "The controlled selection was not applied")
        require(!runtime.events.contains { $0.0 == "select" }, "Applying the screen's selection reported it back")
        renderer.render(list([0, 1, 2, 3, 5, 7, 8, 30, 31], selected: ["k5", "k7"]))
        require(table.selectedKeys() == ["k5", "k7"] && table.table.selectedRowIndexes == IndexSet([4, 5]), "Inserting and removing rows lost the selection's keys")
        renderer.render(list([31, 0, 7, 5]))
        require(table.selectedKeys().sorted() == ["k5", "k7"], "Reordering the rows lost the selection's keys")
        // An in-place update of a row on screen redraws it.
        renderer.render(list([0, 1, 2]))
        table.table.layoutSubtreeIfNeeded(); table.table.displayIfNeeded()
        var tree: [String: [String: Any]] = [:]; var parents: [String: String] = [:]
        func index(_ node: [String: Any], parent: String?) {
            let id = node["id"] as! String; tree[id] = node; parents[id] = parent
            for case let child as [String: Any] in node["children"] as? [Any] ?? [] { index(child, parent: id) }
        }
        var changed = list([0, 1, 2])
        var children = ((changed["children"] as! [[String: Any]])[0]["children"] as! [[String: Any]])
        children[1]["props"] = ["text": "Renamed", "key": "k1"]
        var listNode = (changed["children"] as! [[String: Any]])[0]; listNode["children"] = children; changed["children"] = [listNode]
        index(changed, parent: nil)
        require(renderer.update(["row1"], parentOf: { parents[$0] }, node: { tree[$0] }), "A row's change could not be drawn in place")
        require((renderer.boxes["row1"]?.control as? NSTextField)?.stringValue == "Renamed", "An in-place update did not reach the row on screen")

        // Columns: headers and widths, cells by column, and a header click reports the sort.
        renderer.render(list(Array(0..<5), columns: true, mode: "single"))
        let columned = renderer.boxes["keys"]!.control as! CraftMacTable
        columned.table.layoutSubtreeIfNeeded(); columned.table.displayIfNeeded()
        require(columned.table.headerView != nil && columned.table.tableColumns.map(\.title) == ["Name", "Requests"] && columned.table.tableColumns[1].minWidth == 60, "Columns were not built")
        require(!columned.table.allowsMultipleSelection, "Single selection allowed several rows")
        // The first row starts below the column titles, whether the table already had its rows or was made with them.
        func firstRowGap(_ list: CraftMacTable) -> CGFloat {
            renderer.root.layoutSubtreeIfNeeded(); window.layoutIfNeeded(); list.layoutSubtreeIfNeeded()
            let header = list.table.headerView!
            return list.convert(list.table.rect(ofRow: 0), from: list.table).minY - list.convert(header.bounds, from: header).maxY
        }
        require(firstRowGap(columned) >= 0, "Column titles added to a table covered its first row by \(-firstRowGap(columned)) points")
        renderer.render(node("root", "View", ["flexGrow": 1], []))
        renderer.render(list(Array(0..<5), columns: true, mode: "single"))
        let made = renderer.boxes["keys"]!.control as! CraftMacTable
        require(made !== columned && firstRowGap(made) >= 0, "A new table's column titles covered its first row by \(-firstRowGap(made)) points")
        renderer.render(list(Array(0..<5), columns: true, mode: "single"))
        require(firstRowGap(made) >= 0, "Rendering a table again put its first row under the column titles")
        require((made.live["used2"]?.control as? NSTextField)?.stringValue == "6", "A cell was not drawn in its column")
        made.table.sortDescriptors = [NSSortDescriptor(key: "used", ascending: false)]
        require(runtime.events.last?.0 == "sort" && runtime.events.last?.1["key"] as? String == "used" && runtime.events.last?.1["ascending"] as? Bool == false, "A header click did not fire onSortChange")
        made.contextMenu(row: 3, at: .zero)
        require(runtime.events.last?.0 == "menu" && runtime.events.last?.1["key"] as? String == "k3", "A row's context menu did not reach the screen")

        // Rows that go take their selection with them, and the screen is told which keys went.
        renderer.render(list(Array(0..<6)))
        let shrinking = renderer.boxes["keys"]!.control as! CraftMacTable
        shrinking.applySelection(["k1", "k3"])
        runtime.events.removeAll()
        renderer.render(list([0, 1, 2, 4, 5]))
        let shrunk = runtime.events.last { $0.0 == "select" }?.1
        require(shrinking.selectedKeys() == ["k1"] && shrunk?["selectedKeys"] as? [String] == ["k1"] && shrunk?["removedKeys"] as? [String] == ["k3"] && shrunk?["reason"] as? String == "rowsRemoved", "Removing a selected row did not report the smaller selection: \(String(describing: shrunk))")
        runtime.events.removeAll()
        renderer.render(list([0, 1, 2], selected: ["k1", "k4"]))
        require(runtime.events.last { $0.0 == "select" }?.1["removedKeys"] as? [String] == ["k4"], "A controlled key with no row was not reported")
        runtime.events.removeAll()
        renderer.render(list([2, 1, 0], selected: ["k1"]))
        require(!runtime.events.contains { $0.0 == "select" }, "A selection that lost nothing was reported")

        // rowHeight "auto": each row as tall as its content once shown, estimated until then.
        let mixed: [[String: Any]] = (0..<200).map { index in node("tall\(index)", "View", ["height": index % 2 == 0 ? 20 : 56], props: ["key": "t\(index)"]) }
        renderer.render(node("root", "View", ["flexGrow": 1], [node("keys", "FlatList", ["flexGrow": 1], mixed, props: ["selectionMode": "single", "rowHeight": "auto"])]))
        window.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        let sized = renderer.boxes["keys"]!.control as! CraftMacTable
        func waitForRowHeights(_ check: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(2.0)
            while Date() < deadline {
                sized.table.layoutSubtreeIfNeeded(); sized.table.displayIfNeeded()
                if check() { return true }
                RunLoop.current.run(until: Date().addingTimeInterval(0.01))
            }
            sized.table.layoutSubtreeIfNeeded(); sized.table.displayIfNeeded()
            return check()
        }
        require(waitForRowHeights { abs(sized.table.rect(ofRow: 0).height - 20) < 1 && abs(sized.table.rect(ofRow: 1).height - 56) < 1 }, "Auto row heights were not measured: \(sized.table.rect(ofRow: 0).height), \(sized.table.rect(ofRow: 1).height)")
        sized.table.scrollRowToVisible(151)
        require(waitForRowHeights { abs(sized.table.rect(ofRow: 151).height - 56) < 1 } && sized.live.count < 80, "A row scrolled to was not measured, or every row was")

        // Scrolling the whole of a 10,000 row table, a screenful at a time: bounded row views and a time budget.
        renderer.render(list(Array(0..<10_000)))
        let long = renderer.boxes["keys"]!.control as! CraftMacTable
        long.table.layoutSubtreeIfNeeded(); long.table.displayIfNeeded()
        let started = Date()
        var mostLive = 0
        for row in stride(from: 0, to: 10_000, by: 40) {
            long.table.scrollRowToVisible(row); long.table.layoutSubtreeIfNeeded(); long.table.displayIfNeeded()
            mostLive = max(mostLive, long.live.count)
        }
        let elapsed = Date().timeIntervalSince(started)
        print("table scroll: 250 screens of a 10,000 row table in \(Int(elapsed * 1000)) ms, at most \(mostLive) row views")
        require(mostLive < 80 && elapsed < 10, "Scrolling 10,000 rows kept \(mostLive) row views or took \(elapsed)s")

        // A list that asks for no table keeps the stack of rows.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("plain", "FlatList", ["flexGrow": 1], [node("p1", "View", ["height": 20])])]))
        require(renderer.boxes["plain"]!.control is NSScrollView && !(renderer.boxes["plain"]!.control is CraftMacTable) && renderer.boxes["p1"]!.superview === renderer.boxes["plain"]!.flow, "A plain list stopped being a column of rows")
    }

    // MARK: SplitView (#625)

    static func splitChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        let saveName = "control-checks-\(ProcessInfo.processInfo.processIdentifier)"
        UserDefaults.standard.removeObject(forKey: CraftMacSplit.defaultsKey(saveName))
        defer { UserDefaults.standard.removeObject(forKey: CraftMacSplit.defaultsKey(saveName)) }
        func layout(width: CGFloat = 400, height: CGFloat = 400) {
            renderer.root.frame = CGRect(x: 0, y: 0, width: width, height: height)
            renderer.root.needsLayout = true
            window.layoutIfNeeded(); renderer.root.layoutSubtreeIfNeeded()
        }
        func settle() { RunLoop.current.run(until: Date().addingTimeInterval(CraftMacSplit.reportDelay + 0.1)) }
        func screen(id: String = "split", collapsed: Bool? = nil, orientation: String? = nil, save: Bool = true) -> [String: Any] {
            var side: [String: Any] = ["minSize": 120, "maxSize": 300, "initialSize": 200, "collapsible": true]
            if let collapsed { side["collapsed"] = collapsed }
            var props: [String: Any] = [:]
            if save { props["autosaveName"] = saveName }
            if let orientation { props["orientation"] = orientation }
            return node("root", "View", ["flexGrow": 1], [node(id, "SplitView", ["flexGrow": 1], [
                node("side", "Sidebar", [:], props: side.merging(["sections": [["id": "a", "label": "A"]]]) { $1 }),
                node("detail", "View", [:], [node("detailText", "Text", [:], props: ["text": "Detail"])], props: ["minSize": "150"]),
            ], props: props, events: ["onResize": "resize", "onCollapseChange": "collapse"])])
        }
        func panes(_ id: String = "split") -> (CraftMacSplit, [CGFloat]) {
            let split = renderer.boxes[id]!.control as! CraftMacSplit
            return (split, split.currentSizes())
        }

        // Initial sizes: the sidebar's own, and the rest of the width for the detail pane.
        renderer.render(screen()); layout()
        var (split, sizes) = panes()
        require(split.isVertical && split.panes.count == 2 && split.panes[0].box === renderer.boxes["side"] && renderer.boxes["detailText"]!.isDescendant(of: split), "The split did not take its panes")
        let divider = split.dividerThickness
        require(sizes == [200, 400 - 200 - divider], "The panes did not take their initial sizes: \(sizes)")
        require(renderer.boxes["side"]!.frame.size == split.panes[0].bounds.size, "A pane's box did not fill its pane")

        // A drag stays inside both panes' limits.
        require(split.splitView(split, constrainMinCoordinate: 0, ofSubviewAt: 0) == 120, "Dragging ignored the sidebar's minimum")
        require(split.splitView(split, constrainMaxCoordinate: 1000, ofSubviewAt: 0) == min(300, 400 - 150 - divider), "Dragging ignored the detail pane's minimum or the sidebar's maximum")

        // A moved divider is reported once it settles.
        runtime.events.removeAll()
        split.setPosition(230, ofDividerAt: 0)
        let deadline = Date().addingTimeInterval(CraftMacSplit.reportDelay + 1.0)
        while runtime.events.filter({ $0.0 == "resize" }).isEmpty && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        settle()
        sizes = split.currentSizes()
        require(sizes[0] == 230, "The divider did not move: \(sizes)")
        let resized = runtime.events.filter { $0.0 == "resize" }
        require(resized.count == 1 && resized[0].1["sizes"] as? [CGFloat] == sizes, "onResize did not report the settled sizes once: \(resized)")

        // A wider window grows the pane without an initial size; a narrower one holds the detail pane's minimum.
        layout(width: 600)
        require(split.currentSizes() == [230, 600 - 230 - divider], "A wider window did not go to the detail pane: \(split.currentSizes())")
        layout(width: 300)
        sizes = split.currentSizes()
        require(sizes[1] == 150 && sizes[0] == 300 - 150 - divider && sizes[0] >= 120, "A narrower window broke a pane's limits: \(sizes)")
        layout()
        sizes = split.currentSizes()
        require(sizes.reduce(0, +) == 400 - divider && sizes[1] >= 150 && (120...300).contains(sizes[0]), "The panes do not fill the split: \(sizes)")

        // A real drag on the divider: the press, a move far past the detail pane's minimum, the release.
        func mouse(_ type: NSEvent.EventType, x: CGFloat, clicks: Int = 1) -> NSEvent {
            let point = split.convert(CGPoint(x: x, y: 100), to: nil)
            return NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
        }
        func drag(from: CGFloat, to: CGFloat) {
            window.postEvent(mouse(.leftMouseDragged, x: to), atStart: false)
            window.postEvent(mouse(.leftMouseUp, x: to), atStart: false)
            split.mouseDown(with: mouse(.leftMouseDown, x: from))
        }
        let start = split.currentSizes()[0]
        drag(from: start + divider / 2, to: 390)
        sizes = split.currentSizes()
        require(sizes[1] == 150 && sizes[0] == 400 - 150 - divider, "A drag went past the detail pane's minimum: \(sizes)")
        drag(from: sizes[0] + divider / 2, to: start)
        require(abs(split.currentSizes()[0] - start) <= 1, "Dragging back did not restore the sidebar: \(split.currentSizes())")
        // Dragging well under the sidebar's minimum collapses it, as a Mac sidebar does; dragging out expands it.
        runtime.events.removeAll()
        drag(from: start + divider / 2, to: 10)
        require(split.panes[0].isHidden && runtime.events.last { $0.0 == "collapse" }?.1["collapsed"] as? Bool == true, "Dragging the sidebar shut did not collapse it: \(split.currentSizes())")
        drag(from: divider / 2, to: start)
        require(!split.panes[0].isHidden && runtime.events.last { $0.0 == "collapse" }?.1["collapsed"] as? Bool == false && split.currentSizes()[0] >= 120, "Dragging the sidebar open did not expand it: \(split.currentSizes())")
        // A double click on the divider of a collapsed sidebar opens it again.
        split.toggleSidebar(nil)
        split.mouseDown(with: mouse(.leftMouseDown, x: divider / 2, clicks: 2))
        require(!split.panes[0].isHidden, "A double click did not expand the collapsed sidebar")
        split.setPosition(start, ofDividerAt: 0)

        // A double click on the divider collapses the sidebar, not the detail pane.
        require(split.splitView(split, shouldCollapseSubview: split.panes[0], forDoubleClickOnDividerAt: 0), "A double click would not collapse the sidebar")
        require(!split.splitView(split, shouldCollapseSubview: split.panes[1], forDoubleClickOnDividerAt: 0) && !split.splitView(split, canCollapseSubview: split.panes[1]), "The detail pane could collapse")

        // The screen collapses and expands a pane; each is reported once, and the sidebar comes back at its size.
        let before = split.currentSizes()[0]
        runtime.events.removeAll()
        renderer.render(screen(collapsed: true)); layout()
        require(split.panes[0].isHidden && split.isSubviewCollapsed(split.panes[0]) && split.currentSizes() == [0, 400 - divider], "Collapsing from the screen did not give the detail pane the width: \(split.currentSizes())")
        require(runtime.events.filter { $0.0 == "collapse" }.map { $0.1["collapsed"] as? Bool } == [true] && runtime.events.last { $0.0 == "collapse" }?.1["index"] as? Int == 0, "Collapsing did not fire onCollapseChange once")
        renderer.render(screen(collapsed: true)); layout()
        require(runtime.events.filter { $0.0 == "collapse" }.count == 1, "Rendering the same collapse again reported it again")
        renderer.render(screen(collapsed: false)); layout()
        require(!split.panes[0].isHidden && split.currentSizes()[0] == before, "Expanding did not bring the sidebar back at its size: \(split.currentSizes())")
        require(runtime.events.filter { $0.0 == "collapse" }.map { $0.1["collapsed"] as? Bool } == [true, false], "Expanding did not fire onCollapseChange")

        // Signals update a single pane without redrawing the parent split.
        for hidden in [true, false] {
            let side = node("side", "Sidebar", props: ["collapsible": true, "collapsed": hidden, "initialSize": 200, "minSize": 120, "maxSize": 300])
            require(renderer.update(["side"], parentOf: { _ in "split" }, node: { _ in side }), "Could not update just the sidebar")
            layout()
            require(split.panes[0].isHidden == hidden, "A pane-only mutation lost the collapse change")
        }

        // The View menu's sidebar item, through the split and through the window's scene.
        let item = NSMenuItem(title: "", action: #selector(CraftMacSplit.toggleSidebar(_:)), keyEquivalent: "s")
        require(split.validateMenuItem(item) && item.title == "Hide Sidebar", "The sidebar item was not offered")
        split.toggleSidebar(nil)
        require(split.panes[0].isHidden && split.validateMenuItem(item) && item.title == "Show Sidebar", "The sidebar item did not collapse the sidebar")
        split.toggleSidebar(nil)
        require(!split.panes[0].isHidden, "The sidebar item did not expand the sidebar")

        // autosaveName: a new split under the same name opens at the saved sizes, collapsed panes included.
        // The screen goes away before the delayed save, as when a window closes right after a drag.
        settle()
        split.setPosition(240, ofDividerAt: 0)
        renderer.render(node("root", "View", ["flexGrow": 1])); layout()
        renderer.render(screen(id: "reopened")); layout()
        var (reopened, restored) = panes("reopened")
        require(reopened !== split && restored == [240, 400 - 240 - divider], "The saved sizes were not restored: \(restored)")
        // The screen can be dismissed before its delayed resize event fires.
        reopened.toggleSidebar(nil)
        renderer.render(node("root", "View", ["flexGrow": 1])); layout()
        renderer.render(screen(id: "again")); layout()
        (reopened, restored) = panes("again")
        require(reopened.panes[0].isHidden && restored == [0, 400 - divider], "A saved collapse was not restored: \(restored)")
        reopened.toggleSidebar(nil)
        require(reopened.currentSizes()[0] == 240, "A restored collapsed sidebar did not expand to its saved size: \(reopened.currentSizes())")

        // Stacked panes: the same rules on heights.
        renderer.render(node("root", "View", ["flexGrow": 1])); layout()
        renderer.render(screen(id: "stacked", orientation: "vertical", save: false)); layout()
        let (stacked, heights) = panes("stacked")
        require(!stacked.isVertical && heights == [200, 400 - 200 - stacked.dividerThickness] && stacked.panes[1].frame.minY == 200 + stacked.dividerThickness, "Stacked panes were not laid out by height: \(heights)")

        // A split with no flex grows to its tallest pane, as the flex container it replaced did.
        renderer.render(node("root", "View", ["flexGrow": 1], [node("natural", "SplitView", [:], [node("n1", "View", ["height": 80]), node("n2", "View", ["height": 50])])])); layout()
        let naturalSplit = renderer.boxes["natural"]!.control as! CraftMacSplit
        require(renderer.boxes["natural"]!.frame.height == 80 && naturalSplit.currentSizes()[0] == (400 - 1) / 2, "A natural split did not size to its panes: \(renderer.boxes["natural"]!.frame)")
        let thinHit = naturalSplit.splitView(naturalSplit, effectiveRect: CGRect(x: 199, y: 0, width: 1, height: 80), forDrawnRect: CGRect(x: 199, y: 0, width: 1, height: 80), ofDividerAt: 0)
        require(thinHit.width == 9 && thinHit.minX == 195, "Thin vertical divider should expand its grab hit-target to 9pt: \(thinHit)")

        // #673: A SplitView root receiving Sidebar sections, selected, initialSize/minSize/maxSize
        // via incremental `updateNode` mutations populates the outline, selects the bound row,
        // and updates pane sizing without hiding the detail pane.
        let rootSplitInitial = node("rootSplit", "SplitView", ["display": "flex", "flex": 1, "flexDirection": "row"], [
            node("sb", "Sidebar", [:], props: ["testID": "studio-sidebar"]),
            node("det", "View", ["flex": 1], [node("detText", "Text", [:], props: ["text": "Ready"])]),
        ])
        renderer.render(rootSplitInitial); layout()
        let rootSplit = renderer.boxes["rootSplit"]!.control as! CraftMacSplit
        let rootSidebar = renderer.boxes["sb"]!.control as! CraftMacSidebar
        require(rootSplit.panes.count == 2 && rootSidebar.outline.numberOfRows == 0, "Root SplitView initial state was wrong")

        let sidebarUpdated = node("sb", "Sidebar", [:], props: [
            "testID": "studio-sidebar",
            "initialSize": 220,
            "minSize": 180,
            "maxSize": 320,
            "selected": "Overview",
            "sections": [[
                "id": "studio",
                "header": "MapsHQ",
                "items": [
                    ["id": "Overview", "label": "Overview", "icon": "chart.bar.xaxis"],
                    ["id": "Maps", "label": "Maps", "icon": "map"],
                ],
            ]],
        ], events: ["onValueChange": "pick"])
        let updated = renderer.update(["sb"], parentOf: { $0 == "sb" ? "rootSplit" : nil }, node: { $0 == "sb" ? sidebarUpdated : nil })
        layout()
        require(updated, "Incremental updateNode on Sidebar inside SplitView should succeed in place")
        require(rootSidebar.outline.numberOfRows == 3, "Sidebar rows did not populate from updateNode: \(rootSidebar.outline.numberOfRows)")
        require((rootSidebar.outline.item(atRow: rootSidebar.outline.selectedRow) as? CraftMacSidebar.Item)?.id == "Overview", "Sidebar selected row did not apply from updateNode")
        require(rootSplit.currentSizes() == [220, 400 - 220 - rootSplit.dividerThickness], "Sidebar initialSize arriving via updateNode did not resize panes: \(rootSplit.currentSizes())")
        require(renderer.boxes["det"]!.frame.width == 400 - 220 - rootSplit.dividerThickness && renderer.boxes["det"]!.frame.height == 400, "Detail pane frame did not match its split pane: \(renderer.boxes["det"]!.frame)")
        require(abs((rootSidebar.outline.tableColumns.first?.width ?? 0) - rootSidebar.contentSize.width) < 1, "Sidebar outline column width did not track content width")

        // #673: CSS string `flex: "1 1 0%"` / `flex: "1"` inside a root View fills full height instead of collapsing to 100pt.
        let flexStringWrapped = node("wrapRoot", "View", ["flex": "1 1 0%"], [
            node("wrapSplit", "SplitView", ["display": "flex", "flex": "1 1 0%", "flexDirection": "row"], [
                node("wrapSide", "Sidebar", [:], props: ["initialSize": 180, "sections": [["id": "a", "label": "A"]]]),
                node("wrapDetail", "View", ["flex": "1"], [node("wrapText", "Text", [:], props: ["text": "Body"])]),
            ]),
        ])
        renderer.render(flexStringWrapped); layout()
        let wrapSplit = renderer.boxes["wrapSplit"]!.control as! CraftMacSplit
        require(renderer.boxes["wrapSplit"]!.frame.size == CGSize(width: 400, height: 400), "Wrapped SplitView with string flex shorthand did not fill root: \(renderer.boxes["wrapSplit"]!.frame)")
        require(wrapSplit.currentSizes() == [180, 400 - 180 - wrapSplit.dividerThickness], "Wrapped SplitView panes did not lay out: \(wrapSplit.currentSizes())")
    }
    // MARK: Suggestions under a text field (#623)

    static func suggestionScreen(_ suggestions: Any?, loading: Bool = false, empty: String? = nil, top: CGFloat = 20, keys: Bool = false, value: String = "") -> [String: Any] {
        var props: [String: Any] = ["placeholder": "Address", "value": value]
        if let suggestions { props["suggestions"] = suggestions }
        if loading { props["suggestionsLoading"] = true }
        if let empty { props["suggestionsEmptyText"] = empty }
        var events = ["onChangeText": "typed", "onSuggestionHighlight": "highlight", "onSuggestionSelect": "select", "onSuggestionsDismiss": "dismiss", "onSubmitEditing": "submit"]
        if keys { events["onKeyPress"] = "key" }
        return node("root", "View", ["flexGrow": 1, "paddingTop": top, "paddingLeft": 20], [
            node("address", "TextInput", ["width": 260], props: props, events: events),
            node("below", "Text", ["height": 40], props: ["text": "Content under the field"]),
        ])
    }
    static let places: [[String: Any]] = [
        ["id": "a1", "title": "1 Main Street", "subtitle": "Springfield, IL", "icon": "mappin"],
        ["id": 42, "title": "1 Main Avenue"],
        ["id": "a3", "title": "1 Maine Road", "subtitle": "Portland, ME"],
    ]

    static func suggestionChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        window.setFrame(CGRect(x: 200, y: 300, width: 400, height: 400), display: false)
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        renderer.render(suggestionScreen(nil, keys: true))
        renderer.root.layoutSubtreeIfNeeded()
        var box = renderer.boxes["address"]!
        var field = box.control as! NSTextField
        require(window.makeFirstResponder(field), "The field did not take focus")

        // A screen without `suggestions` is unaffected: no list, and the arrows still reach onKeyPress.
        require(box.suggestions == nil, "A field without suggestions made a list")
        runtime.events.removeAll()
        _ = box.control(field, textView: field.currentEditor() as! NSTextView, doCommandBy: #selector(NSResponder.moveDown(_:)))
        require(runtime.events.last?.0 == "key" && runtime.events.last?.1["key"] as? String == "ArrowDown", "ArrowDown no longer reaches onKeyPress: \(runtime.events)")

        // Suggestions show an anchored list under the field, in a child window, sized to its rows.
        renderer.render(suggestionScreen(places))
        renderer.root.layoutSubtreeIfNeeded()
        box = renderer.boxes["address"]!; field = box.control as! NSTextField
        let list = box.suggestions!
        require(list.isShowing && list.panel.parent === window, "The suggestions list did not show in a child window")
        require(list.table.numberOfRows == 3 && list.rows[1].id == "42", "The rows were not read: \(list.rows)")
        let anchor = window.convertToScreen(field.convert(field.bounds, to: nil))
        require(abs(list.panel.frame.maxY - (anchor.minY - CraftMacSuggestions.gap)) < 1.5 && abs(list.panel.frame.minX - anchor.minX) < 1.5, "The list is not under the field: \(list.panel.frame) vs \(anchor)")
        require(list.panel.frame.width == anchor.width && list.panel.frame.height == 38 + 26 + 38 + CraftMacSuggestions.inset * 2, "The list is not sized to its rows: \(list.panel.frame)")
        require(!list.panel.canBecomeKey && window.firstResponder === field.currentEditor(), "The list took focus from the field")
        require(field.accessibilitySharedFocusElements()?.first as? NSTableView === list.table, "The field does not expose its list")

        // Arrows move the highlight and report it; focus stays in the field.
        runtime.events.removeAll()
        let editor = field.currentEditor() as! NSTextView
        require(box.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))), "ArrowDown was not handled")
        require(list.highlighted == 0 && list.table.selectedRow == 0 && runtime.events.last?.0 == "highlight" && runtime.events.last?.1["id"] as? String == "a1", "ArrowDown did not highlight the first row: \(runtime.events)")
        _ = box.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:)))
        _ = box.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:)))
        _ = box.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveUp(_:)))
        require(list.highlighted == 1 && runtime.events.last?.1["id"] as? String == "42", "The highlight did not move: \(list.highlighted)")
        require(!runtime.events.contains { $0.0 == "key" } && window.firstResponder === editor, "The arrows left the field or reached onKeyPress")

        // New suggestions keep the highlight on the same row.
        renderer.render(suggestionScreen([places[2], places[1]]))
        require(list.highlighted == 1 && list.rows[1].id == "42", "The highlight did not follow its row")

        // Return picks the highlighted row, fires onSuggestionSelect with its id and closes the list.
        runtime.events.removeAll()
        require(box.control(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))), "Return was not handled")
        require(runtime.events.map(\.0) == ["select"] && runtime.events[0].1["id"] as? String == "42", "Return did not select: \(runtime.events)")
        require(!list.isShowing && list.panel.parent == nil, "Selecting did not close the list")
        // Closed until the next edit, even when the screen sends the same rows again.
        renderer.render(suggestionScreen([places[2], places[1]]))
        require(!list.isShowing, "A picked list opened again by itself")
        box.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        require(list.isShowing, "Typing did not open the list again")

        // With nothing highlighted, Return submits as before.
        runtime.events.removeAll()
        require(!box.control(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))) || runtime.events.contains { $0.0 == "submit" }, "Return did not submit")
        require(runtime.events.contains { $0.0 == "submit" } && !runtime.events.contains { $0.0 == "select" }, "Return with no highlight selected a row: \(runtime.events)")

        // Escape closes the list and reports it, and does not reach the window's own Escape.
        runtime.events.removeAll(); runtime.sent.removeAll()
        require(box.control(field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))), "Escape was not handled")
        require(runtime.events.map(\.0) == ["dismiss"] && runtime.sent.isEmpty && !list.isShowing, "Escape did not dismiss: \(runtime.events) \(runtime.sent)")
        // Down opens it again.
        require(box.control(field, textView: editor, doCommandBy: #selector(NSResponder.moveDown(_:))) && list.isShowing, "Down did not reopen the list")

        // A click on a row selects it.
        runtime.events.removeAll()
        list.select(0)
        require(runtime.events.last?.0 == "select" && runtime.events.last?.1["id"] as? String == "a3" && !list.isShowing, "A picked row was not reported")

        // The list follows the field when the window resizes or moves.
        box.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
        window.setFrame(CGRect(x: 260, y: 240, width: 500, height: 420), display: true)
        renderer.root.frame = CGRect(origin: .zero, size: window.contentLayoutRect.size); renderer.root.layoutSubtreeIfNeeded()
        let moved = window.convertToScreen(field.convert(field.bounds, to: nil))
        require(abs(list.panel.frame.maxY - (moved.minY - CraftMacSuggestions.gap)) < 1.5 && abs(list.panel.frame.minX - moved.minX) < 1.5, "The list did not follow the window: \(list.panel.frame) vs \(moved)")

        // Loading shows a status row; an empty result shows the empty text once something is typed.
        renderer.render(suggestionScreen([], loading: true))
        require(list.isShowing && list.table.numberOfRows == 1 && list.loading, "Loading did not show a status row")
        renderer.render(suggestionScreen([], empty: "No matches", value: "zzz"))
        require(list.isShowing && list.table.numberOfRows == 1, "The empty text did not show")
        renderer.render(suggestionScreen([]))
        require(!list.isShowing, "An empty list without empty text still showed")

        // Leaving the field closes it; removing `suggestions` takes the list away and the plain keys come back.
        renderer.render(suggestionScreen(places))
        require(list.isShowing, "The list did not come back")
        runtime.events.removeAll()
        box.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification, object: field))
        require(!list.isShowing && runtime.events.contains { $0.0 == "dismiss" }, "Leaving the field did not close the list")
        renderer.render(suggestionScreen(nil, keys: true))
        require(box.suggestions == nil && list.panel.parent == nil, "Removing suggestions kept the list")

        // In a scroll view, the list moves with the field as the content scrolls, and goes when the field leaves sight.
        let scrolled = node("root", "View", ["flexGrow": 1], [node("scroller", "ScrollView", ["flexGrow": 1], [
            node("spacer", "View", ["height": 60]),
            node("field2", "TextInput", ["width": 240], props: ["suggestions": places, "value": ""], events: ["onSuggestionSelect": "select"]),
            node("tall", "View", ["height": 1200]),
        ])])
        renderer.render(scrolled)
        renderer.root.layoutSubtreeIfNeeded()
        let inner = renderer.boxes["field2"]!, innerField = inner.control as! NSTextField
        require(window.makeFirstResponder(innerField), "The scrolled field did not take focus")
        inner.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: innerField))
        let scrolledList = inner.suggestions!
        require(scrolledList.isShowing, "The list in a scroll view did not show")
        let before = scrolledList.panel.frame
        let clip = (renderer.boxes["scroller"]!.control as! NSScrollView).contentView
        clip.scroll(to: CGPoint(x: 0, y: clip.isFlipped ? 30 : clip.bounds.origin.y - 30))
        let after = window.convertToScreen(innerField.convert(innerField.bounds, to: nil))
        require(abs(scrolledList.panel.frame.maxY - (after.minY - CraftMacSuggestions.gap)) < 1.5 && scrolledList.panel.frame != before, "The list did not follow the scrolled field: \(scrolledList.panel.frame) vs \(after)")
        clip.scroll(to: CGPoint(x: 0, y: clip.isFlipped ? 600 : clip.bounds.origin.y - 600))
        require(!scrolledList.isShowing, "The list stayed after its field scrolled out of sight")
        renderer.render(node("root", "View", ["flexGrow": 1], []))

        // Releasing a subtree closes suggestions and cleans up image task redirect tracking.
        runtime.network.allowRemoteRequests = true
        defer { runtime.network.allowRemoteRequests = false }
        runtime.network.cleanedTaskIds.removeAll()
        let releasable = node("root", "View", ["flexGrow": 1], [
            node("rel-container", "View", ["flexDirection": "column"], [
                node("rel-field", "TextInput", ["width": 220], props: ["suggestions": places, "value": ""], events: ["onSuggestionSelect": "select"]),
                node("rel-img", "Image", ["width": 40, "height": 40], props: ["source": "https://example.invalid/pic.png"]),
            ]),
        ])
        renderer.render(releasable)
        renderer.root.layoutSubtreeIfNeeded()
        let relContainer = renderer.boxes["rel-container"]!
        let relField = renderer.boxes["rel-field"]!
        let relImg = renderer.boxes["rel-img"]!
        require(window.makeFirstResponder(relField.control as! NSTextField), "Releasable field did not take focus")
        relField.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: relField.control))
        let relList = relField.suggestions!
        require(relList.isShowing, "Releasable field suggestions did not show")
        let pendingImgTaskId = relImg.imageTask?.taskIdentifier
        require(pendingImgTaskId != nil, "Releasable image did not create an imageTask")
        renderer.release(relContainer)
        require(relField.suggestions == nil && !relList.isShowing && relList.panel.parent == nil, "release() did not close suggestions")
        require(relImg.imageTask == nil && runtime.network.cleanedTaskIds.contains(pendingImgTaskId!), "release() did not cancel imageTask and clean redirect state")
        renderer.render(node("root", "View", ["flexGrow": 1], []))
    }

    /// Escape in a text control closes the popover it is in; in any other window the screen hears it.
    static func escapeChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        renderer.render(node("root", "View", ["flexGrow": 1], [
            node("esc-field", "TextInput", ["width": 220], props: ["value": "hauptstr 12"]),
            node("esc-editor", "TextInput", ["width": 220, "height": 80], props: ["value": "note", "multiline": true]),
        ]))
        let field = renderer.boxes["esc-field"]!, editor = renderer.boxes["esc-editor"]!
        let text = NSTextView()
        let cancel = #selector(NSResponder.cancelOperation(_:))
        func escapeBoth(_ place: String) {
            require(field.control(field.control as! NSControl, textView: text, doCommandBy: cancel), "Escape in a field in \(place) was not handled")
            editor.addSubview(text)
            require(editor.textView(text, doCommandBy: cancel), "Escape in an editor in \(place) was not handled")
            text.removeFromSuperview()
        }
        runtime.sent.removeAll()
        escapeBoth("a window")
        require(runtime.sent.count == 2 && runtime.sent.allSatisfy { ($0.1["detail"] as? [String: Any])?["id"] as? String == "escape" }, "The screen did not hear Escape: \(runtime.sent)")

        let popover = EscapeClosingWindow(contentRect: window.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        popover.isReleasedWhenClosed = false
        var closed = 0
        popover.onEscape = { closed += 1 }
        window.contentView = NSView(); popover.contentView = renderer.root
        runtime.sent.removeAll()
        escapeBoth("a popover")
        require(closed == 2 && runtime.sent.isEmpty, "Escape in a text control did not close its popover: \(closed) \(runtime.sent)")
        popover.contentView = NSView(); window.contentView = renderer.root
        renderer.root.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        renderer.render(node("root", "View", ["flexGrow": 1], []))
    }

    static func liveRegionChecks(_ renderer: CraftMacRenderer, _ window: NSWindow) {
        var announcements: [(text: String, priority: NSAccessibilityPriorityLevel)] = []
        renderer.liveRegionAnnouncer = { text, priority in
            announcements.append((text, priority))
        }
        defer { renderer.liveRegionAnnouncer = nil }

        func screen(
            statusText: String,
            statusMode: String? = "polite",
            statusHidden: Bool = false,
            bannerText: String = "",
            bannerHidden: Bool = true,
            inputValue: String = "secret-card-4242"
        ) -> [String: Any] {
            var statusProps: [String: Any] = ["text": statusText]
            if let statusMode { statusProps["accessibilityLiveRegion"] = statusMode }
            var statusStyle: [String: Any] = ["height": 24]
            if statusHidden { statusStyle["display"] = "none" }

            var bannerStyle: [String: Any] = ["flexDirection": "column"]
            if bannerHidden { bannerStyle["display"] = "none" }
            let bannerChildren: [Any] = [
                node("lr-banner-text", "Text", ["height": 20], props: ["text": bannerText]),
                node("lr-banner-input", "TextInput", ["width": 200, "height": 28], props: ["value": inputValue]),
            ]
            return node("lr-root", "View", ["flexGrow": 1, "flexDirection": "column"], [
                node("lr-status", "Text", statusStyle, props: statusProps),
                node("lr-banner", "View", bannerStyle, bannerChildren, props: ["accessibilityLiveRegion": "assertive"]),
            ])
        }

        // 1. Initial mount records baseline and makes zero announcements.
        renderer.render(screen(statusText: "Subtotal $10.00"))
        require(announcements.isEmpty, "Initial mount must not announce live regions: \(announcements)")

        // 2. Targeted updateNode change announces polite (.medium) once.
        let patchedStatus = node("lr-status", "Text", ["height": 24], props: [
            "text": "Subtotal $12.50",
            "accessibilityLiveRegion": "polite",
        ])
        let updated = renderer.update(["lr-status"], parentOf: { $0 == "lr-status" ? "lr-root" : nil }, node: { id in
            id == "lr-status" ? patchedStatus : nil
        })
        require(updated, "Targeted live-region update fell back to full render")
        require(announcements.count == 1 && announcements[0].text == "Subtotal $12.50" && announcements[0].priority == .medium,
                "Targeted polite live-region update failed: \(announcements)")

        // 3. Duplicate full render with identical text makes no duplicate announcement.
        renderer.render(screen(statusText: "Subtotal $12.50"))
        require(announcements.count == 1, "Duplicate live-region render must not re-announce: \(announcements)")

        // 4. Full render revealing an initially hidden assertive container announces its Text, never its TextInput value.
        renderer.render(screen(statusText: "Subtotal $12.50", bannerText: "Payment requires review", bannerHidden: false, inputValue: "secret-card-4242"))
        require(announcements.count == 2 && announcements[1].text == "Payment requires review" && announcements[1].priority == .high,
                "Assertive live-region container failed or leaked input text: \(announcements)")

        // 5. Changing only TextInput value inside the assertive live region emits zero announcements.
        renderer.render(screen(statusText: "Subtotal $12.50", bannerText: "Payment requires review", bannerHidden: false, inputValue: "secret-card-9999"))
        require(announcements.count == 2, "TextInput edits inside live region must never announce: \(announcements)")

        // 6. Hiding a live region suppresses announcements while hidden.
        renderer.render(screen(statusText: "Hidden status change", statusHidden: true, bannerText: "Payment requires review", bannerHidden: false))
        require(announcements.count == 2, "Hidden live region must not announce: \(announcements)")

        // 7. Disabling accessibilityLiveRegion ("none") stops announcements and clears stale state.
        renderer.render(screen(statusText: "Back visible without live region", statusMode: "none", statusHidden: false, bannerText: "Payment requires review", bannerHidden: false))
        require(announcements.count == 2, "Live region set to none must not announce: \(announcements)")

        // 8. Re-enabling after removal treats the new text as initial baseline (no stale replay).
        renderer.render(screen(statusText: "Fresh baseline", statusMode: "polite", statusHidden: false, bannerText: "Payment requires review", bannerHidden: false))
        require(announcements.count == 2, "Re-enabled live region must not announce initial baseline: \(announcements)")
        renderer.render(screen(statusText: "Updated after re-enable", statusMode: "polite", statusHidden: false, bannerText: "Payment requires review", bannerHidden: false))
        require(announcements.count == 3 && announcements[2].text == "Updated after re-enable" && announcements[2].priority == .medium,
                "Updated live region after re-enable did not announce: \(announcements)")

        renderer.render(node("root", "View", ["flexGrow": 1], []))
        _ = window
    }

    static func targetedUpdatePerfChecks(_ renderer: CraftMacRenderer) {
        let rowCount = 400
        var rows: [Any] = []
        rows.reserveCapacity(rowCount)
        var parents: [String: String] = ["list-root": "perf-root"]
        for index in 0..<rowCount {
            let rowId = "row-\(index)"
            let labelId = "row-\(index)-label"
            parents[rowId] = "list-root"
            parents[labelId] = rowId
            rows.append(node(rowId, "View", ["height": 24, "flexDirection": "row"], [
                node(labelId, "Text", ["height": 20], props: ["text": "Row \(index)"]),
            ]))
        }
        renderer.render(node("perf-root", "View", ["flexGrow": 1, "flexDirection": "column"], [
            node("list-root", "View", ["flexDirection": "column"], rows),
        ]))

        // Batch containing duplicate ids and both an ancestor + its descendant must deduplicate cleanly.
        let updatedRow10 = node("row-10", "View", ["height": 24, "flexDirection": "row"], [
            node("row-10-label", "Text", ["height": 20], props: ["text": "Row 10 patched"]),
        ])
        let updatedLabel20 = node("row-20-label", "Text", ["height": 20], props: ["text": "Row 20 patched"])
        let deduped = renderer.update(
            ["row-10-label", "row-10", "row-10-label", "row-20-label", "row-20-label"],
            parentOf: { parents[$0] },
            node: { id in
                if id == "row-10" { return updatedRow10 }
                if id == "row-20-label" { return updatedLabel20 }
                return nil
            }
        )
        require(deduped, "Batch targeted update with duplicate/ancestor ids fell back to full render")
        require((renderer.boxes["row-10-label"]?.control as? NSTextField)?.stringValue == "Row 10 patched",
                "Ancestor targeted update did not update descendant label")
        require((renderer.boxes["row-20-label"]?.control as? NSTextField)?.stringValue == "Row 20 patched",
                "Sibling targeted update did not update label")

        // Repeated single-leaf targeted updates on a 400-row tree must stay fast without live-region traversal.
        let start = CFAbsoluteTimeGetCurrent()
        for step in 0..<50 {
            let labelNode = node("row-399-label", "Text", ["height": 20], props: ["text": "Tick \(step)"])
            let ok = renderer.update(["row-399-label"], parentOf: { parents[$0] }, node: { $0 == "row-399-label" ? labelNode : nil })
            require(ok, "Single-leaf targeted update fell back to full render at step \(step)")
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
        require((renderer.boxes["row-399-label"]?.control as? NSTextField)?.stringValue == "Tick 49",
                "Single-leaf targeted update did not apply final text")
        require(elapsedMs < 2000, "50 single-leaf targeted updates took too long: \(elapsedMs)ms")

        renderer.render(node("root", "View", ["flexGrow": 1], []))
    }

    static func appKitControlsChecks(_ renderer: CraftMacRenderer, _ runtime: CraftMacRuntime, _ window: NSWindow) {
        let originalStyleMask = window.styleMask
        defer { window.styleMask = originalStyleMask }

        // 1. NSTabView (`TabView`) with top tabs bezel border and controlled/user switching (#678)
        runtime.events.removeAll()
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "column"], [
            node("prefs-tabs", "TabView", ["width": 380, "height": 220], [
                node("tab-account", "View", ["flexGrow": 1], [
                    node("tab-account-text", "Text", ["height": 20], props: ["text": "Account Information"]),
                ], props: ["tabId": "account", "label": "Account Information"]),
                node("tab-mailbox", "View", ["flexGrow": 1], [
                    node("tab-mailbox-text", "Text", ["height": 20], props: ["text": "Mailbox Behaviors"]),
                ], props: ["tabId": "mailbox", "label": "Mailbox Behaviors"]),
                node("tab-server", "View", ["flexGrow": 1], [
                    node("tab-server-text", "Text", ["height": 20], props: ["text": "Server Settings"]),
                ], props: ["tabId": "server", "label": "Server Settings"]),
            ], props: ["tabViewType": "topTabsBezelBorder", "selectedIndex": 0], events: ["onChange": "tabChanged"]),
        ]))
        renderer.root.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        renderer.root.needsLayout = true
        renderer.root.layoutSubtreeIfNeeded()

        let tabView = renderer.boxes["prefs-tabs"]!.control as! CraftMacTabView
        require(tabView.tabViewType == .topTabsBezelBorder, "TabView did not default to .topTabsBezelBorder")
        require(tabView.numberOfTabViewItems == 3, "TabView did not create 3 tabs: \(tabView.numberOfTabViewItems)")
        require(tabView.tabViewItem(at: 0).label == "Account Information" && tabView.tabViewItem(at: 2).label == "Server Settings", "TabView labels mismatch")
        require((tabView.selectedTabViewItem?.identifier as? String) == "account", "Initial tab selection failed")
        require(runtime.events.isEmpty, "Initial TabView render must not fire onChange")

        tabView.selectTabViewItem(at: 2)
        let tabEvent = runtime.events.last { $0.0 == "tabChanged" }
        require(tabEvent != nil && (tabEvent!.1["index"] as? Int) == 2 && (tabEvent!.1["value"] as? String) == "server",
                "TabView selection did not emit index/value onChange: \(runtime.events)")

        // Borderless `.noTabsNoBorder` mode
        renderer.render(node("root", "View", ["flexGrow": 1], [
            node("prefs-tabs", "TabView", ["width": 380, "height": 200], [
                node("tab-account", "View", ["flexGrow": 1], [], props: ["tabId": "account", "label": "Account"]),
                node("tab-server", "View", ["flexGrow": 1], [], props: ["tabId": "server", "label": "Server"]),
            ], props: ["tabViewType": "noTabsNoBorder", "selectedTab": "server"]),
        ]))
        require(tabView.tabViewType == .noTabsNoBorder && (tabView.selectedTabViewItem?.identifier as? String) == "server",
                "TabView did not switch to .noTabsNoBorder + selectedTab")

        // 2. NSBox (`GroupBox` + `Separator`), NSColorWell (`ColorWell`), and NSFontPanel (`FontPicker`) (#678)
        runtime.events.removeAll()
        renderer.render(node("root", "View", ["flexGrow": 1, "flexDirection": "column", "gap": 8], [
            node("grp", "GroupBox", ["width": 360], [
                node("grp-label", "Text", ["height": 20], props: ["text": "Outgoing Mail Server"]),
            ], props: ["title": "SMTP Settings"]),
            node("sep", "Separator", ["width": 360], []),
            node("color", "ColorWell", ["width": 44, "height": 26], props: [
                "value": "#3366cc",
                "colorWellStyle": "minimal",
                "accessibilityLabel": "Quote Color",
            ], events: ["onChange": "colorChanged"]),
            node("font", "FontPicker", ["width": 260, "height": 28], props: [
                "family": "Helvetica Neue",
                "size": 14,
            ], events: ["onChange": "fontChanged"]),
        ]))
        renderer.root.needsLayout = true
        renderer.root.layoutSubtreeIfNeeded()

        let groupBox = renderer.boxes["grp"]!.control as! NSBox
        require(groupBox.boxType == .primary && groupBox.title == "SMTP Settings" && groupBox.titlePosition == .atTop,
                "GroupBox did not configure primary NSBox with title")
        require(renderer.boxes["grp-label"]!.isDescendant(of: groupBox), "GroupBox child was not mounted inside NSBox.contentView")

        let separator = renderer.boxes["sep"]!.control as! NSBox
        require(separator.boxType == .separator, "Separator did not configure NSBox.BoxType.separator")

        let colorWell = renderer.boxes["color"]!.control as! NSColorWell
        require(CraftMacColor.hexString(of: colorWell.color) == "#3366cc", "ColorWell initial color mismatch: \(CraftMacColor.hexString(of: colorWell.color))")
        if #available(macOS 13.0, *) {
            require(colorWell.colorWellStyle == .minimal, "ColorWell did not apply .minimal style")
        }
        colorWell.color = NSColor(srgbRed: 1, green: 0.2, blue: 0, alpha: 1)
        renderer.boxes["color"]!.colorChanged()
        let colorEvt = runtime.events.last { $0.0 == "colorChanged" }
        require(colorEvt != nil && (colorEvt!.1["hex"] as? String) == "#ff3300",
                "ColorWell onChange did not emit expected hex: \(runtime.events)")

        let fontPicker = renderer.boxes["font"]!.control as! CraftMacFontPicker
        require(fontPicker.previewField.stringValue.contains("14"), "FontPicker did not format initial font size: \(fontPicker.previewField.stringValue)")
        let chosenFont = NSFont(name: "Courier", size: 16) ?? NSFont.monospacedSystemFont(ofSize: 16, weight: .regular)
        fontPicker.applySelectedFont(chosenFont)
        let fontEvt = runtime.events.last { $0.0 == "fontChanged" }
        require(fontEvt != nil && (fontEvt!.1["size"] as? Double) == 16 && (fontEvt!.1["family"] as? String)?.isEmpty == false,
                "FontPicker onChange did not report selected font: \(runtime.events)")

        // 3. Full-height NSSplitViewController sidebar & trailing inspector pane (#678)
        runtime.events.removeAll()
        renderer.render(node("root", "View", ["flexGrow": 1], [
            node("full-split", "SplitView", ["flexGrow": 1], [
                node("fs-sidebar", "Sidebar", [:], props: ["minSize": 140, "maxSize": 260, "collapsible": true, "sections": [["id": "inbox", "label": "Inbox"]]]),
                node("fs-content", "View", [:], [node("fs-content-txt", "Text", [:], props: ["text": "Main"])], props: ["minSize": 180]),
                node("fs-inspector", "View", [:], [node("fs-insp-txt", "Text", [:], props: ["text": "Inspector"])], props: ["role": "inspector", "minSize": 160, "maxSize": 320]),
            ], props: ["fullHeightSidebar": true, "inspector": true, "animateCollapse": false], events: ["onCollapseChange": "splitCollapse"]),
        ]))
        renderer.root.frame = CGRect(x: 0, y: 0, width: 800, height: 500)
        renderer.root.needsLayout = true
        renderer.root.layoutSubtreeIfNeeded()

        let fullSplit = renderer.boxes["full-split"]!.control as! CraftMacSplit
        require(fullSplit.fullHeightSidebar, "SplitView did not record fullHeightSidebar")
        require(fullSplit.splitController != nil, "fullHeightSidebar SplitView did not instantiate NSSplitViewController")
        let items = fullSplit.splitController!.splitViewItems
        require(items.count == 3, "NSSplitViewController did not register 3 split view items: \(items.count)")
        require(items[0].behavior == .sidebar && items[0].allowsFullHeightLayout, "Leading item is not a full-height sidebar NSSplitViewItem")
        if #available(macOS 14.0, *) {
            require(items[2].behavior == .inspector && items[2].allowsFullHeightLayout, "Trailing item is not a full-height inspector NSSplitViewItem")
        } else {
            require(items[2].canCollapse, "Trailing inspector item must be collapsible")
        }
        require(window.styleMask.contains(.fullSizeContentView), "fullHeightSidebar did not enable .fullSizeContentView on window")
        require(fullSplit.inspectorIndex == 2, "inspectorIndex did not resolve trailing inspector pane")

        fullSplit.toggleInspector(nil)
        require(items[2].isCollapsed, "toggleInspector did not collapse inspector pane")
        fullSplit.toggleInspector(nil)
        require(!items[2].isCollapsed, "Second toggleInspector did not re-expand inspector pane")

        fullSplit.toggleSidebar(nil)
        require(items[0].isCollapsed, "toggleSidebar did not collapse full-height sidebar")
        fullSplit.toggleSidebar(nil)
        require(!items[0].isCollapsed, "Second toggleSidebar did not re-expand full-height sidebar")

        // 4. Native RenderSurface view, registration, frame submission, and resize (#578)
        runtime.events.removeAll()
        renderer.render(node("root", "View", ["flexGrow": 1], [
            node("surface-main", "RenderSurface", ["flexGrow": 1], props: ["surface": "settlement", "filter": "nearest", "opaque": true], events: ["onReady": "surfaceReady", "onResize": "surfaceResize", "onError": "surfaceError"]),
            node("surface-dup", "RenderSurface", ["width": 40, "height": 40], props: ["surface": "settlement"], events: ["onError": "dupError"]),
        ]))
        renderer.root.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        renderer.root.needsLayout = true
        renderer.root.layoutSubtreeIfNeeded()
        require(runtime.errors.isEmpty, "RenderSurface produced unsupported control error: \(runtime.errors)")
        let surfaceView = renderer.boxes["surface-main"]!.control as! CraftMacRenderSurfaceView
        require(renderer.renderSurfaces.view("settlement") === surfaceView, "RenderSurface did not register by surface name")
        require(runtime.events.contains { $0.0 == "surfaceReady" }, "RenderSurface did not emit onReady when laid out in window: \(runtime.events)")
        require(runtime.events.contains { $0.0 == "dupError" && ($0.1["code"] as? String) == "DUPLICATE" }, "Duplicate RenderSurface did not emit DUPLICATE error")
        let pixels = Data([0xFF, 0x80, 0x40, 0xFF, 0x10, 0x20, 0x30, 0xFF, 0xAA, 0xBB, 0xCC, 0xFF, 0x01, 0x02, 0x03, 0xFF])
        require(surfaceView.submit(.init(words: pixels, width: 2, height: 2)), "RenderSurface rejected valid frame submission")
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        require(surfaceView.drawnFrames >= 1, "RenderSurface did not draw submitted frame to its CALayer")
        require(surfaceView.submitRegion(Data([0xFF, 0xFF, 0xFF, 0xFF]), x: 0, y: 0, width: 1, height: 1), "RenderSurface rejected valid presentRegion update")

        renderer.render(node("root", "View", ["flexGrow": 1], []))
        require(renderer.renderSurfaces.view("settlement") == nil, "RenderSurface was not unregistered on teardown")
        renderer.root.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
    }
}
