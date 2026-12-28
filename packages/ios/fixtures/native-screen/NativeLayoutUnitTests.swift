import JavaScriptCore
import Security
import UIKit
import XCTest
@testable import NativeRender

/// The flex layout and the host APIs native screens rely on for HQ's Today:
/// each test is one gap the 2026-10-09 prototype found.
@MainActor
final class NativeLayoutUnitTests: XCTestCase {
    private func screen(_ root: [String: Any], config: CraftConfig = CraftConfig(), width: CGFloat = 390) -> CraftNativeScreenController {
        let controller = CraftNativeScreenController(config: config)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: width, height: 844)
        controller.render(root)
        controller.view.layoutIfNeeded()
        return controller
    }

    func testSegmentAccessibilityRetainsStableValueIdentityAcrossUpdates() throws {
        func node(_ items: [[String: Any]], selected: String) -> [String: Any] {
            ["id": "source", "type": "SegmentedControl", "props": ["testID": "library-source", "items": items, "value": selected]]
        }
        let items: [[String: Any]] = [["value": "own", "label": "Mine"], ["value": "coach", "label": "Coach", "spoken": "From your coach", "disabled": true]]
        let controller = screen(node(items, selected: "own"))
        let control = try XCTUnwrap(find("library-source", below: controller.view) as? UISegmentedControl)
        var segments = try XCTUnwrap(control.accessibilityElements as? [UIAccessibilityElement])
        XCTAssertEqual(segments.map(\.accessibilityIdentifier), ["library-source-own", "library-source-coach"])
        XCTAssertEqual(segments[1].accessibilityLabel, "From your coach")
        XCTAssertTrue(segments[0].accessibilityTraits.contains(.selected))
        XCTAssertTrue(segments[1].accessibilityTraits.contains(.notEnabled))
        controller.render(node(Array(items.reversed()), selected: "coach"))
        segments = try XCTUnwrap(control.accessibilityElements as? [UIAccessibilityElement])
        XCTAssertEqual(segments.map(\.accessibilityIdentifier), ["library-source-coach", "library-source-own"])
        XCTAssertTrue(segments[0].accessibilityTraits.contains(.selected))
    }

    func testNativeScreenUsesConfiguredUIKitAppearance() {
        var config = CraftConfig()
        config.appearance = "light"
        let light = CraftNativeScreenController(config: config)
        light.loadViewIfNeeded()
        XCTAssertEqual(light.overrideUserInterfaceStyle, .light)

        config.appearance = "dark"
        let dark = CraftNativeScreenController(config: config)
        dark.loadViewIfNeeded()
        XCTAssertEqual(dark.overrideUserInterfaceStyle, .dark)

        config.appearance = "system"
        let system = CraftNativeScreenController(config: config)
        system.loadViewIfNeeded()
        XCTAssertEqual(system.overrideUserInterfaceStyle, .unspecified)
    }

    func testReturningToAnUnchangedThemeRetainsTextAndScrollGeometry() throws {
        let rows: [[String: Any]] = (0..<100).map { index in
            ["id": "row-\(index)", "type": "Text", "props": ["testID": "row-\(index)"],
             "style": ["fontSize": 17, "letterSpacing": 0.3, "padding": 12], "children": ["Training session \(index)"]]
        }
        let controller = screen(["id": "root", "type": "ScrollView", "style": ["flex": 1], "children": rows])
        controller.viewWillAppear(false)
        controller.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(controller.view.subviews.first?.subviews.first as? UIScrollView)
        let label = try XCTUnwrap(find("row-0", below: controller.view) as? UILabel)
        let text = label.attributedText
        scroll.setContentOffset(CGPoint(x: 0, y: 400), animated: false)
        let size = scroll.contentSize
        let start = CACurrentMediaTime()
        for _ in 0..<20 {
            controller.viewWillAppear(false)
            controller.view.layoutIfNeeded()
        }
        NSLog("PERF unchanged tab appearance 100 rows: %.3f ms per visit", (CACurrentMediaTime() - start) * 1000 / 20)
        XCTAssertTrue(label.attributedText === text, "unchanged appearance must not restyle every label")
        XCTAssertEqual(scroll.contentOffset.y, 400, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize, size)
        controller.overrideUserInterfaceStyle = .dark
        controller.viewWillAppear(false)
        XCTAssertEqual(label.text, "Training session 0")
    }

    func testSnapshotCacheTracksPendingWritesDeletionAndRecreation() async throws {
        let name = "cache-test-" + UUID().uuidString
        func write(_ json: String?) async -> Bool {
            await withCheckedContinuation { continuation in
                CraftSnapshots.write(name, json: json) { continuation.resume(returning: $0) }
            }
        }
        let created = await write("{\"count\":1}")
        XCTAssertTrue(created)
        for _ in 0..<100 { XCTAssertEqual(CraftSnapshots.read(name), "{\"count\":1}") }
        let finished = expectation(description: "queued snapshot writes completed")
        CraftSnapshots.write(name, json: "{\"count\":2}")
        CraftSnapshots.write(name, json: "{\"count\":3}")
        CraftSnapshots.write(name, json: "{\"count\":2}") { ok in
            XCTAssertTrue(ok)
            finished.fulfill()
        }
        XCTAssertEqual(CraftSnapshots.read(name), "{\"count\":2}")
        await fulfillment(of: [finished], timeout: 10)
        XCTAssertEqual(CraftSnapshots.read(name), "{\"count\":2}")
        let removed = await write(nil)
        XCTAssertTrue(removed)
        XCTAssertNil(CraftSnapshots.read(name))
        let recreated = await write("{\"count\":4}")
        XCTAssertTrue(recreated)
        XCTAssertEqual(CraftSnapshots.read(name), "{\"count\":4}")
        let cleaned = await write(nil)
        XCTAssertTrue(cleaned)
    }

    func testAccountScopedSnapshotNamesPersistAndClearIndependently() async throws {
        let names = ["larq-bottle:116", "larq-bottle:117"]
        for (index, name) in names.enumerated() {
            let kept = await withCheckedContinuation { continuation in
                CraftSnapshots.write(name, json: "{\"account\":\(index)}") { continuation.resume(returning: $0) }
            }
            XCTAssertTrue(kept)
            XCTAssertEqual(CraftSnapshots.read(name), "{\"account\":\(index)}")
            XCTAssertTrue(CraftSnapshots.names().contains(name))
        }
        XCTAssertNil(CraftSnapshots.url(for: "../larq-bottle:116"))
        XCTAssertNil(CraftSnapshots.url(for: "bottle/116"))
        let cleared = await withCheckedContinuation { continuation in
            CraftSnapshots.clear(keeping: Set(CraftSnapshots.names()).subtracting([names[0]])) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(cleared)
        XCTAssertNil(CraftSnapshots.read(names[0]))
        XCTAssertNotNil(CraftSnapshots.read(names[1]))
        let removed = await withCheckedContinuation { continuation in
            CraftSnapshots.write(names[1], json: nil) { continuation.resume(returning: $0) }
        }
        XCTAssertTrue(removed)
    }

    func testCompiledFlexibleScrollingWrappersReachTheLastControl() async throws {
        let rows = (0..<20).map { box("card-\($0)", style: ["height": 100], [text("label-\($0)", "Bottle detail \($0)")]) }
        let controller = screen(box("root", [
          box("empty-header"),
          box("wrapper", style: ["maxWidth": 768, "flex": 1, "flexGrow": 1, "flexShrink": 1, "flexBasis": 0], [
            box("screen", style: ["flex": 1, "flexGrow": 1, "flexShrink": 1, "flexBasis": 0], [
                ["id": "form", "type": "ScrollView", "props": ["testID": "form"],
                 "style": ["flex": 1, "flexGrow": 1, "flexShrink": 1, "flexBasis": 0], "children": rows],
            ]),
          ]),
        ]))
        await settle(controller)
        let scroll = try XCTUnwrap(find("form", below: controller.view) as? UIScrollView)
        XCTAssertGreaterThan(scroll.bounds.height, 600)
        XCTAssertLessThanOrEqual(scroll.bounds.height, controller.view.bounds.height)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height + 1000)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
        scroll.layoutIfNeeded()
        let last = try XCTUnwrap(find("card-19", below: controller.view))
        XCTAssertEqual(last.convert(last.bounds, to: scroll).maxY, scroll.contentSize.height, accuracy: 1)
        XCTAssertGreaterThan(scroll.contentOffset.y, 1000)
    }

    func testContainerFillsSurvivePressFeedbackReconciliation() throws {
        func document(_ fill: String?) -> [String: Any] {
            var style: [String: Any] = ["width": 100, "height": 44, "borderRadius": 12]
            if let fill { style["backgroundColor"] = fill }
            return box("root", [
                box("avatar", style: style),
                ["id": "follow", "type": "View", "props": ["testID": "follow"],
                 "style": style, "events": ["onPress": "follow"]],
                ["id": "feedback", "type": "View", "props": ["testID": "feedback"],
                 "style": style, "events": fill == "#ff0000" ? ["onPressIn": "pressed"] : [:]],
                ["id": "touchable", "type": "TouchableHighlight", "props": ["testID": "touchable"],
                 "style": style],
            ])
        }
        let controller = screen(document("#ff0000"))
        for key in ["avatar", "follow", "feedback", "touchable"] {
            try assertColor(try XCTUnwrap(find(key, below: controller.view)).backgroundColor, red: 1, green: 0, blue: 0)
        }
        controller.render(document("#0000ff"))
        for key in ["avatar", "follow", "feedback", "touchable"] {
            try assertColor(try XCTUnwrap(find(key, below: controller.view)).backgroundColor, red: 0, green: 0, blue: 1)
        }
        controller.render(document(nil))
        for key in ["avatar", "follow", "feedback", "touchable"] {
            XCTAssertEqual(try XCTUnwrap(find(key, below: controller.view)).backgroundColor?.cgColor.alpha, 0)
        }
    }

    func testOnlyLeadingScrollContentEscapesItsViewport() throws {
        func scroll(_ key: String, overflow: String? = nil) -> [String: Any] {
            var style: [String: Any] = ["height": 80]
            if let overflow { style["overflow"] = overflow }
            return ["type": "ScrollView", "props": ["testID": key], "style": style,
                    "children": [box("content", style: ["height": 240])]]
        }
        let nested = screen(box("form", style: ["paddingTop": 16], [scroll("nested")]))
        XCTAssertTrue(try XCTUnwrap(find("nested", below: nested.view)).clipsToBounds)
        let leading = screen(scroll("leading"))
        XCTAssertFalse(try XCTUnwrap(find("leading", below: leading.view)).clipsToBounds)
        let hidden = screen(scroll("hidden", overflow: "hidden"))
        XCTAssertTrue(try XCTUnwrap(find("hidden", below: hidden.view)).clipsToBounds)
        let visible = screen(box("form", style: ["paddingTop": 16], [scroll("visible", overflow: "visible")]))
        XCTAssertFalse(try XCTUnwrap(find("visible", below: visible.view)).clipsToBounds)
    }

    func testUncontrolledInputReceivesTouchesWithoutEventHandlers() throws {
        let controller = screen(box("root", [
            ["type": "TextInput", "props": ["testID": "draft", "placeholder": "Note"]],
        ]))
        let input = try XCTUnwrap(find("draft", below: controller.view) as? UITextField)
        XCTAssertTrue(input.isUserInteractionEnabled)
        XCTAssertTrue(input.isEnabled)
        let point = input.convert(CGPoint(x: input.bounds.midX, y: input.bounds.midY), to: controller.view)
        let hit = controller.view.hitTest(point, with: nil)
        XCTAssertTrue(hit === input || hit?.isDescendant(of: input) == true)
        controller.render(box("root", [
            ["type": "TextInput", "props": ["testID": "draft", "placeholder": "Updated"]],
        ]))
        XCTAssertTrue(find("draft", below: controller.view) === input)
        XCTAssertTrue(input.isUserInteractionEnabled)
    }

    func testInputAlignmentSurvivesDefaultAttributesAndControlledValueUpdates() throws {
        for (alignment, expected) in [("right", NSTextAlignment.right), ("center", .center), ("left", .left)] {
            func document(_ value: String) -> [String: Any] {
                box("root", style: ["flexDirection": "row", "alignItems": "center"], [
                    text("label", "Weight (kg)", style: ["flex": 1]),
                    ["id": "value", "type": "TextInput",
                     "props": ["testID": "weight", "value": value, "placeholder": "—", "placeholderTextColor": "#8e8e93"],
                     "style": ["width": 80, "minHeight": 44, "fontSize": 17, "textAlign": alignment]],
                ])
            }
            let controller = screen(document("70.6"))
            let input = try XCTUnwrap(find("weight", below: controller.view) as? UITextField)
            XCTAssertEqual(input.textAlignment, expected, alignment)
            controller.render(document("71.2"))
            XCTAssertTrue(find("weight", below: controller.view) === input)
            XCTAssertEqual(input.text, "71.2")
            XCTAssertEqual(input.textAlignment, expected, alignment)
            controller.render(document(""))
            XCTAssertEqual(input.placeholder, "—")
            XCTAssertEqual(input.textAlignment, expected, alignment)
        }
    }

    func testRawContainerTextRendersAndNamesNativeLinks() throws {
        func document(_ title: String) -> [String: Any] {
            ["type": "TouchableOpacity", "props": ["testID": "route-link", "href": "/details"],
             "style": ["fontSize": 22, "color": "#ff0000", "padding": 12], "children": [title]]
        }
        let controller = screen(document("Open details"))
        let link = try XCTUnwrap(find("route-link", below: controller.view))
        let label = try XCTUnwrap(link.subviews.compactMap { $0 as? UILabel }.first)
        XCTAssertEqual(label.text, "Open details")
        XCTAssertGreaterThan(label.frame.height, 0)
        XCTAssertEqual(label.font.pointSize, 22, accuracy: 0.01)
        try assertColor(label.textColor, red: 1, green: 0, blue: 0)
        XCTAssertTrue(link.isAccessibilityElement)
        XCTAssertTrue(link.accessibilityTraits.contains(.link))
        XCTAssertEqual(link.accessibilityLabel, "Open details")
        let tap = try XCTUnwrap(link.gestureRecognizers?.first { $0 is UITapGestureRecognizer })
        controller.render(document("Updated details"))
        XCTAssertTrue(link.gestureRecognizers?.contains(where: { $0 === tap }) == true)
        XCTAssertTrue(find("route-link", below: controller.view) === link)
        XCTAssertEqual(link.accessibilityLabel, "Updated details")
    }

    func testActivityIndicatorSizeSurvivesStyleReconciliation() throws {
        func document(_ size: Any, transform: [[String: Any]]? = nil) -> [String: Any] {
            var style: [String: Any] = [:]
            if let transform { style["transform"] = transform }
            return ["type": "ActivityIndicator", "props": ["key": "indicator", "size": size], "style": style]
        }
        let controller = screen(document("small"))
        let indicator = try XCTUnwrap(find("indicator", below: controller.view) as? UIActivityIndicatorView)
        XCTAssertEqual(indicator.transform.a, 0.75, accuracy: 0.001)
        XCTAssertEqual(indicator.transform.d, 0.75, accuracy: 0.001)
        controller.render(document("large"))
        XCTAssertTrue(find("indicator", below: controller.view) === indicator)
        XCTAssertEqual(indicator.transform.a, 1, accuracy: 0.001)
        controller.render(document(40, transform: [["scale": 0.5], ["translateX": 4]]))
        XCTAssertEqual(indicator.transform.a, 1, accuracy: 0.001)
        XCTAssertEqual(indicator.transform.d, 1, accuracy: 0.001)
        XCTAssertEqual(indicator.transform.tx, 2, accuracy: 0.001)
        controller.render(document("small"))
        XCTAssertEqual(indicator.transform.a, 0.75, accuracy: 0.001)
        XCTAssertEqual(indicator.transform.tx, 0, accuracy: 0.001)
    }

    func testActivityIndicatorDisplayNoneWinsOverAnimationAndStoppedVisibility() throws {
        func document(hidden: Bool, animating: Bool = true, hidesWhenStopped: Bool = true) -> [String: Any] {
            ["type": "ActivityIndicator", "props": ["key": "indicator", "animating": animating, "hidesWhenStopped": hidesWhenStopped],
             "style": hidden ? ["display": "none"] : [:]]
        }
        let controller = screen(document(hidden: true))
        let indicator = try XCTUnwrap(find("indicator", below: controller.view) as? UIActivityIndicatorView)
        XCTAssertFalse(indicator.isAnimating, "display:none must stop an explicitly running indicator")
        XCTAssertTrue(indicator.isHidden, "display:none keeps the indicator hidden")
        controller.render(document(hidden: false))
        XCTAssertTrue(find("indicator", below: controller.view) === indicator)
        XCTAssertFalse(indicator.isHidden)
        XCTAssertTrue(indicator.isAnimating, "showing the retained indicator restarts it")
        controller.render(document(hidden: true, animating: false, hidesWhenStopped: false))
        XCTAssertFalse(indicator.isAnimating)
        XCTAssertTrue(indicator.isHidden, "display:none also wins over a stopped indicator that normally stays visible")
        controller.render(document(hidden: false, animating: false, hidesWhenStopped: false))
        XCTAssertFalse(indicator.isHidden)
        controller.render(document(hidden: false, animating: false))
        XCTAssertTrue(indicator.isHidden)
        controller.render(document(hidden: false))
        XCTAssertFalse(indicator.isHidden)
        XCTAssertTrue(indicator.isAnimating)
    }

    private func settle(_ controller: CraftNativeScreenController) async {
        // These fixtures measure committed geometry, not main-queue timer
        // latency. Lay out the containing window/navigation bar before the
        // screen so safe-area and large-title changes reach its scroll views.
        // Diffable snapshots finish on the main queue and may coalesce another
        // render. Release the main actor between the existing four passes,
        // then resume only after actual ancestor/screen layout completes.
        // This is a completion barrier, not a timer-latency measurement.
        for _ in 0..<4 {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async {
                    UIView.performWithoutAnimation {
                        controller.view.window?.setNeedsLayout()
                        controller.view.window?.layoutIfNeeded()
                        controller.navigationController?.view.setNeedsLayout()
                        controller.navigationController?.view.layoutIfNeeded()
                        controller.view.setNeedsLayout()
                        controller.view.layoutIfNeeded()
                        CATransaction.flush()
                    }
                    continuation.resume()
                }
            }
        }
    }

    private func waitForSnapshotFile(
        _ name: String,
        timeout: TimeInterval = 10
    ) -> Bool {
        guard let file = CraftSnapshots.url(for: name) else { return false }
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if FileManager.default.fileExists(atPath: file.path) { return true }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        } while Date() < deadline
        return false
    }

    private func find(_ key: String, below view: UIView) -> UIView? {
        if view.accessibilityIdentifier == key { return view }
        for child in view.subviews {
            if let match = find(key, below: child) { return match }
        }
        return nil
    }

    private func frame(_ key: String, in controller: CraftNativeScreenController) throws -> CGRect {
        let view = try XCTUnwrap(find(key, below: controller.view), "no view \(key)")
        return view.convert(view.bounds, to: controller.view)
    }

    private func assertColor(_ color: UIColor?, red: CGFloat, green: CGFloat, blue: CGFloat, file: StaticString = #filePath, line: UInt = #line) throws {
        let color = try XCTUnwrap(color, file: file, line: line)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        XCTAssertTrue(color.getRed(&r, green: &g, blue: &b, alpha: &a), file: file, line: line)
        XCTAssertEqual(r, red, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(g, green, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(b, blue, accuracy: 0.001, file: file, line: line)
        XCTAssertEqual(a, 1, accuracy: 0.001, file: file, line: line)
    }

    private func text(_ key: String, _ value: String, style: [String: Any] = [:], props: [String: Any] = [:]) -> [String: Any] {
        ["id": key, "type": "Text", "props": props.merging(["testID": key]) { $1 }, "style": style, "children": [value]]
    }

    private func box(_ key: String, style: [String: Any] = [:], props: [String: Any] = [:], _ children: [[String: Any]] = []) -> [String: Any] {
        ["id": key, "type": "View", "props": props.merging(["testID": key]) { $1 }, "style": style, "children": children]
    }

    func testFlexOneSharesARowEquallyWhateverTheContent() throws {
        let controller = screen(box("root", style: ["flex": 1], [
            box("row", style: ["flexDirection": "row", "gap": 8, "padding": 16], [
                box("a", style: ["flex": 1, "padding": 8], [text("a-text", "Short")]),
                box("b", style: ["flex": 1, "padding": 8], [text("b-text", "A much longer label that wraps inside its third of the row")]),
                box("c", style: ["flex": 1, "padding": 8], [text("c-text", "Mid label")]),
            ]),
        ]))
        let a = try frame("a", in: controller), b = try frame("b", in: controller), c = try frame("c", in: controller)
        XCTAssertEqual(a.width, b.width, accuracy: 1)
        XCTAssertEqual(b.width, c.width, accuracy: 1)
        XCTAssertEqual(a.minX, 16, accuracy: 0.5)
        XCTAssertEqual(c.maxX, 390 - 16, accuracy: 1)
        let wrapped = try frame("b-text", in: controller)
        XCTAssertLessThanOrEqual(wrapped.width, b.width - 16 + 0.5)
        XCTAssertGreaterThan(wrapped.height, try frame("a-text", in: controller).height * 2)
        // Siblings stretch to the tallest one.
        XCTAssertEqual(a.height, b.height, accuracy: 0.5)
    }

    func testTextTruncatesInsideItsParentInsteadOfWideningIt() throws {
        let long = "This single line is far too long for the card it sits in and must end with an ellipsis"
        let controller = screen(box("root", style: ["padding": 16, "gap": 12], [
            box("card", style: ["padding": 12], [text("line", long, props: ["numberOfLines": 1])]),
            box("row", style: ["flexDirection": "row", "gap": 12, "alignItems": "center"], [
                box("avatar", style: ["width": 40, "height": 40]),
                text("beside", long, props: ["numberOfLines": 1]),
            ]),
            text("centered", "Centred", style: ["textAlign": "center"]),
        ]))
        XCTAssertEqual(try frame("card", in: controller).width, 390 - 32, accuracy: 0.5)
        XCTAssertEqual(try frame("line", in: controller).width, 390 - 32 - 24, accuracy: 0.5)
        let beside = try frame("beside", in: controller)
        XCTAssertEqual(beside.maxX, 390 - 16, accuracy: 1)
        XCTAssertEqual(beside.minX, 16 + 40 + 12, accuracy: 1)
        // text-center: the label spans the column, so centring shows.
        let centered = try XCTUnwrap(find("centered", below: controller.view) as? UILabel)
        XCTAssertEqual(centered.frame.width, 390 - 32, accuracy: 0.5)
        XCTAssertEqual(centered.textAlignment, .center)
    }

    func testAShrinkToFitBubbleWithAPercentageMaxWidthTakesItsTextsWidth() throws {
        // HQ's chat thread: a justify-end row holding a padded bubble with
        // max-w-[78%]. stx once sent that bound as 78 points, and "See you
        // Thursday" broke as "See / you / Thurs / day" (2026-10-13).
        func bubble(_ key: String, _ body: String) -> [String: Any] {
            box("\(key)-row", style: ["flexDirection": "row", "justifyContent": "flex-end"], [
                box(key, style: ["paddingHorizontal": 14, "paddingVertical": 8, "maxWidth": "78%", "borderRadius": 18], [
                    text("\(key)-text", body, style: ["fontSize": 17]),
                ]),
            ])
        }
        let long = "A longer reply that has to wrap inside the bubble, between its words and nowhere else"
        let controller = screen(box("root", style: ["flex": 1, "paddingHorizontal": 12, "gap": 8], [
            bubble("short", "See you Thursday"),
            bubble("long", long),
        ]))
        let row = try frame("short-row", in: controller)
        let short = try frame("short", in: controller), shortText = try frame("short-text", in: controller)
        let font = UIFont.systemFont(ofSize: 17)
        let oneLine = ceil(("See you Thursday" as NSString).size(withAttributes: [.font: font]).width)
        // As wide as its text on one line, plus padding, and right-aligned.
        XCTAssertEqual(short.width, oneLine + 28, accuracy: 1.5)
        XCTAssertGreaterThanOrEqual(shortText.width, oneLine - 0.5)
        XCTAssertLessThan(shortText.height, font.lineHeight * 1.5)
        XCTAssertEqual(short.maxX, row.maxX, accuracy: 1)

        // A long one stops at 78% of the row and wraps between words.
        let longBubble = try frame("long", in: controller), longText = try frame("long-text", in: controller)
        XCTAssertEqual(longBubble.width, row.width * 0.78, accuracy: 1)
        XCTAssertGreaterThan(longText.height, font.lineHeight * 1.5)
        let widestWord = long.split(separator: " ").map { ceil((String($0) as NSString).size(withAttributes: [.font: font]).width) }.max() ?? 0
        // Every word fits a line, so none is broken mid-way.
        XCTAssertGreaterThanOrEqual(longText.width, widestWord)
    }

    func testKeyboardFrameUpdatesAndRestoresTheAdditionalSafeArea() {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.view.layoutIfNeeded()
        let keyboardFrame = CGRect(x: 0, y: 500, width: 390, height: 344)
        let userInfo: [AnyHashable: Any] = [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboardFrame),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ]

        NotificationCenter.default.post(
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
            userInfo: userInfo
        )
        controller.view.layoutIfNeeded()
        XCTAssertEqual(controller.additionalSafeAreaInsets.bottom, 344, accuracy: 0.5)

        NotificationCenter.default.post(
            name: UIResponder.keyboardWillHideNotification,
            object: nil,
            userInfo: userInfo
        )
        controller.view.layoutIfNeeded()
        XCTAssertEqual(controller.additionalSafeAreaInsets.bottom, 0, accuracy: 0.5)
    }

    func testRoundedFullIsClampedToHalfTheShortestSide() throws {
        let controller = screen(box("root", style: ["flexDirection": "row", "alignItems": "center", "gap": 8], [
            box("circle", style: ["width": 48, "height": 48, "borderRadius": 9999]),
            box("pill", style: ["width": 96, "height": 32, "borderRadius": 9999]),
            box("arbitrary", style: ["width": 48, "height": 48, "borderRadius": 6]),
        ]))
        XCTAssertEqual(try XCTUnwrap(find("circle", below: controller.view)).layer.cornerRadius, 24)
        XCTAssertEqual(try XCTUnwrap(find("pill", below: controller.view)).layer.cornerRadius, 16)
        XCTAssertEqual(try XCTUnwrap(find("arbitrary", below: controller.view)).layer.cornerRadius, 6)
    }

    /// Empty content stands in for the rows, so it goes once there is one and comes back without any.
    func testListShowsEmptyContentOnlyWithoutRows() async throws {
        func list(_ rows: [String]) -> [String: Any] {
            box("root", style: ["flex": 1], [[
                "id": "list", "type": "FlatList", "props": ["testID": "list"], "style": ["flex": 1],
                "children": [text("header", "People", props: ["listRole": "header"])]
                    + rows.map { text($0, $0, props: ["listRole": "item"]) }
                    + [text("empty", "Nobody here", props: ["listRole": "empty"])],
            ]])
        }
        let controller = screen(list([]))
        for rows in [[], ["ada"], ["ada", "ben"], []] as [[String]] {
            controller.render(list(rows))
            await settle(controller)
            let view = try XCTUnwrap(find("list", below: controller.view) as? CraftNativeFlatList)
            // A removed row's view can wait, hidden, in a cell kept for reuse. Only cells on screen count.
            let shown = ["header", "ada", "ben", "empty"].filter { key in
                view.visibleCells.contains { find(key, below: $0) != nil }
            }
            XCTAssertEqual(shown, ["header"] + (rows.isEmpty ? ["empty"] : rows))
            XCTAssertEqual(view.numberOfItems(inSection: 0), shown.count, "\(rows)")
        }
    }

    /// One paragraph in several styles, on the label and on selectable text.
    func testTextSpansKeepTheirOwnStyles() throws {
        let spans: [[String: Any]] = [
            ["text": "Run "], ["text": "loud", "fontWeight": "700"], ["text": " and "],
            ["text": "code", "fontFamily": "monospace", "color": "#ff0000"], ["text": " then "],
            ["text": "gone", "textDecorationLine": "line-through"], ["text": " "],
            ["text": "docs", "href": "https://example.com/a"], ["text": " "], ["text": "bad", "href": "file:///etc/hosts"],
        ]
        func node(_ props: [String: Any]) -> [String: Any] {
            box("root", style: [:], [[
                "id": "subject", "type": "Text", "props": props.merging(["testID": "subject"]) { $1 },
                "style": ["fontSize": 16, "lineHeight": 24, "color": "#112233"], "children": ["Plain words"],
            ]])
        }
        for selectable in [false, true] {
            let controller = screen(node(["spans": spans, "selectable": selectable]))
            func drawn() throws -> NSAttributedString {
                let view = try XCTUnwrap(find("subject", below: controller.view))
                return try XCTUnwrap(selectable ? (view as? UITextView)?.attributedText : (view as? UILabel)?.attributedText)
            }
            let text = try drawn()
            XCTAssertEqual(text.string, "Run loud and code then gone docs bad")
            func value<T>(_ key: NSAttributedString.Key, of word: String) -> T? {
                text.attribute(key, at: (text.string as NSString).range(of: word).location, effectiveRange: nil) as? T
            }
            func traits(_ word: String) throws -> UIFontDescriptor.SymbolicTraits {
                let font: UIFont = try XCTUnwrap(value(.font, of: word))
                return font.fontDescriptor.symbolicTraits
            }
            XCTAssertFalse(try traits("Run").contains(.traitBold))
            XCTAssertTrue(try traits("loud").contains(.traitBold))
            XCTAssertTrue(try traits("code").contains(.traitMonoSpace))
            let red: UIColor = try XCTUnwrap(value(.foregroundColor, of: "code"))
            XCTAssertEqual(red.cgColor.components?.first, 1)
            let own: UIColor = try XCTUnwrap(value(.foregroundColor, of: "loud"))
            XCTAssertNotEqual(own.cgColor.components?.first, 1)
            XCTAssertNotNil(value(.strikethroughStyle, of: "gone") as Int?)
            XCTAssertNil(value(.strikethroughStyle, of: "Run") as Int?)
            XCTAssertEqual(value(.link, of: "docs") as URL?, URL(string: "https://example.com/a"))
            XCTAssertNil(value(.link, of: "bad") as URL?)
            let paragraph: NSParagraphStyle = try XCTUnwrap(value(.paragraphStyle, of: "loud"))
            XCTAssertEqual(paragraph.minimumLineHeight, 24, accuracy: 0.5)

            for empty: Any in [[Any](), "nonsense"] {
                controller.render(node(["spans": empty, "selectable": selectable]))
                XCTAssertEqual(try drawn().string, "Plain words")
                XCTAssertFalse((try drawn().attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false)
            }
        }
    }

    func testTextPaddingAndLetterSpacing() throws {
        let controller = screen(box("root", style: ["flexDirection": "row", "alignItems": "flex-start", "gap": 8], [
            text("plain", "Planned", style: ["fontSize": 12]),
            text("chip", "Planned", style: ["fontSize": 12, "paddingHorizontal": 12, "paddingVertical": 4, "borderRadius": 9999]),
            text("tracked", "Tracked", style: ["letterSpacing": 4.2, "textAlign": "center"]),
        ]))
        let plain = try frame("plain", in: controller)
        let chip = try frame("chip", in: controller)
        XCTAssertEqual(chip.width - plain.width, 24, accuracy: 1)
        XCTAssertEqual(chip.height - plain.height, 8, accuracy: 1)
        let label = try XCTUnwrap(find("chip", below: controller.view) as? UILabel)
        XCTAssertTrue(label.clipsToBounds)
        XCTAssertEqual(label.layer.cornerRadius, chip.height / 2, accuracy: 0.5)
        let tracked = try XCTUnwrap(find("tracked", below: controller.view) as? UILabel)
        XCTAssertEqual(tracked.attributedText?.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat, 4.2)
        XCTAssertEqual(tracked.textAlignment, .center)
    }

    func testImagePixelsHonorRoundedCornersWithoutHiddenOverflow() throws {
        for kind in ["Image", "ImageBackground"] {
            func document(_ radius: CGFloat) -> [String: Any] {
                box("root", [
                    ["id": "avatar", "type": kind, "props": ["testID": "avatar", "resizeMode": "contain"],
                     "style": ["width": 48, "height": 48, "borderRadius": radius, "overflow": "visible"]],
                ])
            }
            let controller = screen(document(9999))
            let image = try XCTUnwrap(find("avatar", below: controller.view) as? CraftNativePositionedImageView)
            XCTAssertTrue(image.clipsToBounds, kind)
            XCTAssertTrue(image.layer.masksToBounds, kind)
            XCTAssertEqual(image.layer.cornerRadius, 24, accuracy: 0.5, kind)
            controller.render(document(6))
            controller.view.layoutIfNeeded()
            XCTAssertTrue(image === find("avatar", below: controller.view), kind)
            XCTAssertTrue(image.clipsToBounds, kind)
            XCTAssertEqual(image.layer.cornerRadius, 6, accuracy: 0.5, kind)
            controller.render(document(0))
            controller.view.layoutIfNeeded()
            XCTAssertFalse(image.clipsToBounds, kind)
            XCTAssertEqual(image.layer.cornerRadius, 0, accuracy: 0.5, kind)
        }
    }

    func testButtonHonoursAlignSelfStretch() throws {
        let controller = screen(box("root", style: ["padding": 16, "alignItems": "center"], [
            ["id": "start", "type": "Button", "props": ["testID": "start"], "style": ["height": 44, "alignSelf": "stretch"], "children": ["Start"]],
            ["id": "small", "type": "Button", "props": ["testID": "small"], "style": ["height": 44], "children": ["Small"]],
        ]))
        XCTAssertEqual(try frame("start", in: controller).width, 390 - 32, accuracy: 0.5)
        XCTAssertLessThan(try frame("small", in: controller).width, 200)
    }

    func testAlignContentStretchExpandsAutoCrossSizes() throws {
        let controller = screen(box("root", style: [
            "width": 120, "height": 96, "flexDirection": "row", "flexWrap": "wrap", "alignContent": "stretch"
        ], [
            text("first", "first", style: ["width": 60]),
            text("second", "second", style: ["width": 60]),
            text("third", "third", style: ["width": 60]),
            text("fourth", "fourth", style: ["width": 60]),
        ]), width: 120)
        let first = try frame("first", in: controller)
        let third = try frame("third", in: controller)
        XCTAssertGreaterThan(first.height, 35)
        XCTAssertEqual(first.height, third.height, accuracy: 1)
        XCTAssertGreaterThan(third.minY, first.minY + 35)
    }

    func testFractionalGridSwatchesFillTheirColumnsAtAFixedHeight() throws {
        let controller = screen(box("root", style: [
            "display": "grid", "gridTemplateColumns": "repeat(3, 1fr)", "columnGap": 4, "width": 121, "height": 32
        ], [
            box("first", style: ["height": 20]),
            box("second", style: ["height": 20]),
            box("third", style: ["height": 20]),
            // An aspect ratio still derives the width from the height.
            box("square", style: ["height": 20, "aspectRatio": 1]),
        ]), width: 121)
        let first = try frame("first", in: controller)
        let second = try frame("second", in: controller)
        let third = try frame("third", in: controller)
        XCTAssertEqual(first.width, 37.67, accuracy: 0.5)
        XCTAssertEqual(second.width, first.width, accuracy: 0.5)
        XCTAssertEqual(first.height, 20, accuracy: 0.5)
        XCTAssertEqual(second.minX - first.maxX, 4, accuracy: 0.5)
        XCTAssertLessThanOrEqual(third.maxX, try frame("root", in: controller).maxX + 0.5)
        XCTAssertEqual(try frame("square", in: controller).width, 20, accuracy: 0.5)
    }

    func testGridAutoRowsSetsTheSharedMinimumForEachGeneratedRow() throws {
        let controller = screen(box("root", style: [
            "display": "grid", "gridTemplateColumns": "repeat(2, 1fr)",
            "gridAutoRows": 24, "rowGap": 4, "width": 120, "height": 90
        ], [
            box("first", style: ["height": 8]),
            box("second", style: ["height": 12]),
            box("third", style: ["height": 6]),
            box("fourth", style: ["height": 10]),
        ]), width: 120)
        let first = try frame("first", in: controller)
        let third = try frame("third", in: controller)
        XCTAssertEqual(third.minY - first.minY, 28, accuracy: 1)
    }

    func testNestedGridAutoRowsStayOnTheSharedTreePath() throws {
        let controller = screen(box("root", style: ["width": 120, "height": 100], [
            box("grid", style: [
                "display": "grid", "gridTemplateColumns": "repeat(2, 1fr)",
                "gridAutoRows": 18, "rowGap": 3, "width": 120, "height": 100
            ], [
                box("first", style: ["height": 4]),
                box("second", style: ["height": 6]),
                box("third", style: ["height": 5]),
            ])
        ]), width: 120)
        let first = try frame("first", in: controller)
        let third = try frame("third", in: controller)
        XCTAssertEqual(third.minY - first.minY, 21, accuracy: 1)
    }

    func testExplicitGridRowsStayOnTheSharedTreePath() throws {
        let controller = screen(box("root", style: ["width": 120, "height": 100], [
            box("grid", style: [
                "display": "grid", "gridTemplateColumns": "repeat(2, 1fr)",
                "gridTemplateRows": "repeat(2, 1fr)", "rowGap": 4, "width": 120, "height": 100
            ], [
                box("first", style: ["height": 4]),
                box("second", style: ["height": 6]),
                box("third", style: ["height": 5]),
            ])
        ]), width: 120)
        let first = try frame("first", in: controller)
        let third = try frame("third", in: controller)
        XCTAssertEqual(third.minY - first.minY, 52, accuracy: 1)
    }

    func testANonScrollingFlatListTakesItsRowsHeightInsideAMarginedParent() async throws {
        func row(_ index: Int) -> [String: Any] {
            box("row-\(index)", style: ["flexDirection": "row", "gap": 12, "padding": 12], props: ["listRole": "item", "key": "row-\(index)"], [
                box("icon-\(index)", style: ["width": 32, "height": 32]),
                box("body-\(index)", style: ["flex": 1], [
                    text("title-\(index)", "Interval session with a title long enough to truncate on a phone", props: ["numberOfLines": 1]),
                    text("meta-\(index)", "2h 07m · 23 km"),
                ]),
            ])
        }
        func document(rows: Int) -> [String: Any] {
            box("root", style: ["flex": 1], [[
                "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
                "children": [
                    box("wrapper", style: ["marginHorizontal": 16, "padding": 4], [[
                        "id": "list", "type": "FlatList", "props": ["testID": "list", "scrollEnabled": false],
                        "children": [box("header", props: ["listRole": "header", "key": "header"], [text("header-text", "\(rows) sessions")])]
                            + (0..<rows).map(row),
                    ]]),
                    text("after", "After the list"),
                ],
            ]])
        }
        let controller = screen(document(rows: 3))
        await settle(controller)
        let list = try XCTUnwrap(find("list", below: controller.view) as? CraftNativeFlatList)
        XCTAssertFalse(list.isScrollEnabled)
        let listFrame = try frame("list", in: controller)
        XCTAssertEqual(listFrame.minX, 16 + 4, accuracy: 0.5)
        XCTAssertEqual(listFrame.width, 390 - 32 - 8, accuracy: 0.5)
        XCTAssertGreaterThan(listFrame.height, 3 * 44)
        XCTAssertEqual(listFrame.height, list.contentSize.height, accuracy: 1)
        for cell in list.visibleCells {
            XCTAssertEqual(cell.frame.width, listFrame.width, accuracy: 0.5)
        }
        let title = try frame("title-0", in: controller)
        XCTAssertLessThanOrEqual(title.maxX, listFrame.maxX + 0.5)
        XCTAssertGreaterThanOrEqual(try frame("after", in: controller).minY, listFrame.maxY - 0.5)

        // Proposing another width is measurement, not a committed resize.
        // The parent may subtract padding after this intrinsic-size pass.
        let committedFrame = list.frame
        XCTAssertGreaterThan(list.fittingHeight(width: listFrame.width + 80), 0)
        XCTAssertEqual(list.frame, committedFrame)

        // More rows: the header is redrawn and the list grows.
        controller.render(document(rows: 5))
        await settle(controller)
        let header = try XCTUnwrap(find("header-text", below: controller.view) as? UILabel)
        XCTAssertEqual(header.text, "5 sessions")
        XCTAssertEqual(try frame("header", in: controller).width, listFrame.width, accuracy: 0.5)
        XCTAssertGreaterThan(try frame("list", in: controller).height, listFrame.height + 44)

        // Reused cells must self-size at the new constrained width, including
        // while UIKit is invalidating layout before the next layoutSubviews.
        controller.view.frame.size.width = 320
        controller.view.setNeedsLayout()
        await settle(controller)
        let narrower = try frame("list", in: controller)
        XCTAssertEqual(narrower.width, 320 - 32 - 8, accuracy: 0.5)
        for cell in list.visibleCells {
            XCTAssertEqual(cell.frame.width, narrower.width, accuracy: 0.5)
        }
    }

    func testAPlainRootKeepsAnAbsoluteSiblingPinnedBesideItsScrollView() async throws {
        let scroll: [String: Any] = [
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"],
            "style": ["flex": 1],
            "children": (0..<24).map { text("scroll-\($0)", "Overflow row \($0)", style: ["height": 40]) },
        ]
        let controller = screen(box("root", style: ["flex": 1], [
            scroll,
            box("overlay", style: [
                "position": "absolute", "top": 12, "right": 12, "width": 32, "height": 32,
            ]),
        ]))
        await settle(controller)

        let nativeScroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let before = try frame("overlay", in: controller)
        XCTAssertGreaterThan(nativeScroll.contentSize.height, nativeScroll.bounds.height)
        nativeScroll.setContentOffset(
            CGPoint(x: 0, y: nativeScroll.contentSize.height - nativeScroll.bounds.height),
            animated: false
        )
        await settle(controller)
        let after = try frame("overlay", in: controller)
        XCTAssertEqual(after.minY, before.minY, accuracy: 1, "absolute sibling followed scroll content")
        XCTAssertEqual(after.maxX, before.maxX, accuracy: 1, "absolute sibling changed horizontal position")
    }

    func testEmptyOverflowWrappersExposeRealControlsWithoutChangingLayout() async throws {
        let controller = screen(box("root", style: ["height": 240], [
            box("body", style: ["height": 240], [text("result", "Not resumed")]),
            box("decoration", style: ["position": "absolute", "top": 8, "right": 8, "width": 24, "height": 24]),
            box("wrapper", style: ["height": 0], [box("nested", style: [:], [
                ["id": "floating", "type": "TouchableOpacity", "props": ["testID": "floating", "accessibilityLabel": "Resume"],
                 "style": ["position": "absolute", "right": 16, "bottom": 16, "width": 160, "height": 64]],
            ])]),
        ]))
        await settle(controller)
        let wrapper = try XCTUnwrap(find("wrapper", below: controller.view))
        let nested = try XCTUnwrap(find("nested", below: controller.view))
        let action = try XCTUnwrap(find("floating", below: controller.view))
        XCTAssertEqual(wrapper.bounds.height, 0)
        XCTAssertEqual(nested.bounds.height, 0)
        let root = try XCTUnwrap(find("root", below: controller.view))
        let exposed = try XCTUnwrap(root.accessibilityElements)
        let body = try XCTUnwrap(find("body", below: controller.view))
        let result = try XCTUnwrap(find("result", below: controller.view))
        XCTAssertTrue(exposed.contains { ($0 as? UIView) === body }, "Ordinary containers retain their real identity and geometry")
        XCTAssertTrue(try XCTUnwrap(body.accessibilityElements).contains { ($0 as? UIView) === result }, "Ordinary labels remain reachable inside their real container")
        XCTAssertTrue(exposed.contains { ($0 as? UIView) === action })
        let decoration = try XCTUnwrap(find("decoration", below: controller.view))
        XCTAssertTrue(exposed.contains { ($0 as? UIView) === decoration }, "Visible native leaf Views must retain their identity and geometry")
        XCTAssertFalse(decoration.isAccessibilityElement, "A decorative view must not become a VoiceOver stop")
        XCTAssertFalse(exposed.contains { ($0 as? UIView) === wrapper })
        XCTAssertTrue(try XCTUnwrap(wrapper.accessibilityElements).contains { ($0 as? UIView) === action })
        wrapper.clipsToBounds = true
        XCTAssertFalse(try XCTUnwrap(root.accessibilityElements).contains { ($0 as? UIView) === action })
        wrapper.clipsToBounds = false
        action.isHidden = true
        XCTAssertFalse(try XCTUnwrap(root.accessibilityElements).contains { ($0 as? UIView) === action })
        action.isHidden = false
        wrapper.accessibilityElementsHidden = true
        XCTAssertFalse(try XCTUnwrap(root.accessibilityElements).contains { ($0 as? UIView) === action })
        wrapper.accessibilityElementsHidden = false
        root.accessibilityElements = [action]
        XCTAssertEqual(root.accessibilityElements?.count, 1, "Authored accessibility ordering wins")

    }

    func testAbsoluteChildrenHonorSizeBoundsAndKeepTheirInsetAnchors() async throws {
        let controller = screen(box("root", style: ["height": 240], [
            ["id": "expand", "type": "Button", "props": ["testID": "expand", "title": "+"],
             "style": ["position": "absolute", "top": 12, "right": 12, "minWidth": 44, "minHeight": 44]],
            box("bounded", style: ["position": "absolute", "right": 12, "bottom": 12, "width": 300, "height": 120, "maxWidth": "50%", "maxHeight": 60]),
            box("wide-ratio", style: ["position": "absolute", "left": 0, "top": 0, "width": 300, "aspectRatio": 2, "maxWidth": 100]),
            box("tall-ratio", style: ["position": "absolute", "left": 110, "top": 0, "height": 120, "aspectRatio": 2, "maxHeight": 60]),
            text("wrapped", "An absolutely positioned label still wraps at its authored maximum width", style: ["position": "absolute", "left": 12, "top": 12, "maxWidth": 80, "fontSize": 17]),
        ]))
        await settle(controller)
        let root = try frame("root", in: controller)
        let expand = try frame("expand", in: controller)
        XCTAssertGreaterThanOrEqual(expand.width, 44)
        XCTAssertEqual(expand.height, 44, accuracy: 0.5, "Floating buttons retain their minimum touch target")
        XCTAssertEqual(expand.maxX, root.maxX - 12, accuracy: 0.5)
        let bounded = try frame("bounded", in: controller)
        XCTAssertEqual(bounded.width, root.width / 2, accuracy: 0.5)
        XCTAssertEqual(bounded.height, 60, accuracy: 0.5)
        XCTAssertEqual(bounded.maxX, root.maxX - 12, accuracy: 0.5)
        XCTAssertEqual(bounded.maxY, root.maxY - 12, accuracy: 0.5)
        let wideRatio = try frame("wide-ratio", in: controller)
        XCTAssertEqual(wideRatio.width, 100, accuracy: 0.5)
        XCTAssertEqual(wideRatio.height, 50, accuracy: 0.5, "An automatic height follows the constrained width")
        let tallRatio = try frame("tall-ratio", in: controller)
        XCTAssertEqual(tallRatio.width, 120, accuracy: 0.5, "An automatic width follows the constrained height")
        XCTAssertEqual(tallRatio.height, 60, accuracy: 0.5)
        let wrapped = try frame("wrapped", in: controller)
        XCTAssertEqual(wrapped.width, 80, accuracy: 0.5)
        XCTAssertGreaterThan(wrapped.height, 44, "Width bounds participate in intrinsic text measurement")
    }

    func testAStyleUpdateIsAppliedInPlaceLayoutIncluded() throws {
        let controller = screen(box("root", style: ["padding": 10], [
            box("grows", style: ["height": 24, "marginHorizontal": 48]),
            text("below", "Below"),
        ]))
        let view = try XCTUnwrap(find("grows", below: controller.view))
        XCTAssertEqual(view.frame.height, 24)
        XCTAssertEqual(view.frame.width, 390 - 20 - 96, accuracy: 0.5)
        let belowBefore = try frame("below", in: controller).minY

        try controller.applyMutation([
            "version": 1, "batchId": "style-1", "baseRevision": 0, "revision": 1,
            "operations": [["op": "updateNode", "id": "grows", "patch": ["style": ["height": 60, "marginHorizontal": 0, "borderRadius": 9999]]]],
        ])
        controller.view.layoutIfNeeded()
        XCTAssertTrue(view === find("grows", below: controller.view))
        XCTAssertEqual(view.frame.height, 60)
        XCTAssertEqual(view.frame.width, 390 - 20, accuracy: 0.5)
        XCTAssertEqual(view.layer.cornerRadius, 30)
        XCTAssertEqual(try frame("below", in: controller).minY, belowBefore + 36, accuracy: 0.5)
    }

    func testInsertedChildrenAreLaidOutInTheirPlaceNotAppended() throws {
        let controller = screen(box("root", style: ["flex": 1], [[
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
            "children": [text("first", "First"), text("second", "Second"), text("footer", "Updated just now")],
        ]]))
        let operations: [[String: Any]] = (0..<3).flatMap { index -> [[String: Any]] in [
            ["op": "createNode", "id": "new-\(index)", "node": ["type": "Text", "props": ["testID": "new-\(index)"], "children": ["New \(index)"]]],
            ["op": "insertChild", "parentId": "scroll", "childId": "new-\(index)", "index": 2 + index],
        ] }
        try controller.applyMutation(["version": 1, "batchId": "insert-1", "baseRevision": 0, "revision": 1, "operations": operations])
        controller.view.layoutIfNeeded()
        let order = ["first", "second", "new-0", "new-1", "new-2", "footer"]
        let tops = try order.map { try frame($0, in: controller).minY }
        XCTAssertEqual(tops, tops.sorted(), "children laid out as \(zip(order, tops).map { "\($0)=\($1)" })")
        XCTAssertGreaterThan(tops[5], tops[4])
    }

    func testIconIsATintedSymbol() throws {
        let controller = screen(box("root", style: ["flexDirection": "row"], [
            ["id": "sun", "type": "Icon", "props": ["testID": "sun", "symbol": "sun.max"], "style": ["width": 20, "height": 20, "color": "#ff0000", "fontWeight": "600"]],
            ["id": "typo", "type": "Icon", "props": ["testID": "typo", "symbol": "not.a.symbol"], "style": ["fontSize": 17]],
        ]))
        let sun = try XCTUnwrap(find("sun", below: controller.view) as? UIImageView)
        XCTAssertNotNil(sun.image)
        XCTAssertTrue(sun.image?.isSymbolImage == true)
        XCTAssertEqual(sun.tintColor, UIColor(red: 1, green: 0, blue: 0, alpha: 1))
        XCTAssertEqual(sun.frame.size, CGSize(width: 20, height: 20))
        let typo = try XCTUnwrap(find("typo", below: controller.view) as? UIImageView)
        XCTAssertNotNil(typo.image, "an unknown symbol falls back to circle")
        XCTAssertGreaterThan(typo.frame.width, 0)
    }

    func testSynchronousStorageSnapshotsAndSecureStorageBeforeTheFirstRender() throws {
        var config = CraftConfig()
        config.enableSecureStorage = true
        let controller = screen(box("root"), config: config)

        // JavaScriptCore has no DOM window, but browser-safe SDK bridges use
        // window.craft. The native prelude supplies that compatibility alias.
        XCTAssertTrue(controller.evaluateScript("window === globalThis")?.toBool() == true)

        // The runtime assigns craft.storage after the host installs it; the
        // synchronous calls survive that.
        controller.evaluateScript("globalThis.craft.storage = { get: function() {} };")
        XCTAssertEqual(controller.evaluateScript("typeof craft.storage.getSync")?.toString(), "function")
        XCTAssertEqual(controller.evaluateScript("typeof craft.storage.get")?.toString(), "function")

        controller.evaluateScript("craft.storage.setSync('layout.test', { visits: 2 })")
        XCTAssertEqual(controller.evaluateScript("craft.storage.getSync('layout.test').visits")?.toInt32(), 2)
        XCTAssertEqual(try CraftNativeActions.storageJSON(forKey: "layout.test"), "{\"visits\":2}")
        let corruptKey = "corrupt-checkpoint-" + UUID().uuidString
        UserDefaults.standard.set(Data("not JSON".utf8), forKey: "craft.native.storage." + corruptKey)
        defer { UserDefaults.standard.removeObject(forKey: "craft.native.storage." + corruptKey) }
        XCTAssertTrue(controller.evaluateScript("(function() { try { craft.storage.getSync('\(corruptKey)'); return false; } catch (error) { return error.message.indexOf('STORAGE_ERROR') !== -1; } })()")?.toBool() == true)
        controller.evaluateScript("craft.storage.setSync('layout.test', null)")
        XCTAssertTrue(controller.evaluateScript("craft.storage.getSync('layout.test') === null")?.toBool() == true)

        controller.evaluateScript("craft.snapshots.set('layout-test', { at: 'now', rows: [1, 2] })")
        XCTAssertTrue(waitForSnapshotFile("layout-test"))
        XCTAssertEqual(controller.evaluateScript("craft.snapshots.get('layout-test').rows.length")?.toInt32(), 2)
        let file = try XCTUnwrap(CraftSnapshots.url(for: "layout-test"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertTrue(file.path.hasSuffix("Application Support/craft-snapshots/layout-test.json"))
        XCTAssertTrue(controller.evaluateScript("craft.snapshots.get('../escape') === null")?.toBool() == true)
        CraftSnapshots.write("layout-test", json: nil)

        // The web page's secureStorage.set writes a generic password whose
        // account is the key, under `<bundleId>.secure` (CraftSecureItems).
        // v0.0.565 wrote it with no service, which getSync still reads until
        // the launch migration moves it.
        let account = "layout.test.token"
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
        for service in [CraftSecureItems.webService, nil] as [String?] {
            // Written and deleted behind secure storage's back, so the test
            // forgets what it changed, as every writer does (CraftKeychain).
            SecItemDelete(base as CFDictionary)
            var item = base
            if let service { item[kSecAttrService as String] = service }
            item[kSecValueData as String] = Data("secret-token".utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let added = SecItemAdd(item as CFDictionary, nil)
            CraftKeychain.forget(account: account)
            // An unsigned simulator test host has no Keychain entitlement.
            if added != errSecMissingEntitlement {
                XCTAssertEqual(added, errSecSuccess)
                XCTAssertEqual(controller.evaluateScript("craft.secureStorage.getSync('\(account)')")?.toString(), "secret-token", service ?? "no service")
                SecItemDelete(base as CFDictionary)
                CraftKeychain.forget(account: account)
            }
        }
        XCTAssertTrue(controller.evaluateScript("craft.secureStorage.getSync('\(account)') === null")?.toBool() == true)

        XCTAssertEqual(controller.evaluateScript("typeof console.log + typeof console.error")?.toString(), "functionfunction")
        controller.evaluateScript("console.log('layout test', { ok: true }, undefined); console.error(new Error('logged'))")
    }

    func testSharedAccountAndChatButtonsKeepTheirOwnSurfacesAndBadges() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()
        controller.evaluateScript("""
            craft.navigation.setOptions({title: 'Today', largeTitle: true, rightButtons: [
                {id: 'messages', symbol: 'bubble.left', variant: 'accent', badge: 3, accessibilityLabel: 'Messages'},
                {id: 'me', title: 'CB', variant: 'account', badge: 1, badgeStyle: 'dot', accessibilityLabel: 'Me'}
            ]});
        """)
        let items = try XCTUnwrap(controller.navigationItem.rightBarButtonItems)
        let buttons = items.compactMap { $0.customView as? UIButton }
        XCTAssertEqual(buttons.count, 2)
        let chat = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == "messages" })
        let account = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == "me" })
        XCTAssertEqual(chat.accessibilityValue, "3 unread")
        XCTAssertEqual(account.title(for: .normal), "CB")
        XCTAssertEqual(account.accessibilityLabel, "Me")
        // Each floats on its own round surface (glass on iOS 26, the thin
        // material before it), under its symbol or initials and its badge.
        for button in [chat, account] {
            let surface = try XCTUnwrap(button.subviews.first { $0 is UIVisualEffectView })
            XCTAssertEqual(surface.layer.cornerRadius, 22)
            XCTAssertFalse(surface.isUserInteractionEnabled)
            XCTAssertEqual(button.subviews.filter { $0 is UIVisualEffectView }.count, 1)
            let width = try XCTUnwrap(button.constraints.first { $0.firstAttribute == .width })
            let height = try XCTUnwrap(button.constraints.first { $0.firstAttribute == .height })
            XCTAssertEqual(width.constant, 44)
            XCTAssertEqual(height.constant, 44)
        }
        XCTAssertTrue(items.allSatisfy { $0.customView is UIButton })
    }

    func testJSONNumbersZeroAndOneKeepTheConversationComposerAtTheBottom() async throws {
        // The bridge parses JSON, which boxes 0 and 1 as NSNumber. Swift's
        // `is Bool` also matches those numeric boxes; authored Swift Ints do
        // not reproduce the installed app's lost flex factors.
        let data = Data(#"""
        {"type":"View","props":{"testID":"root"},"style":{"flex":1},"children":[
          {"type":"ScrollView","props":{"testID":"thread"},"style":{"flex":1,"flexBasis":0},"children":[
            {"type":"Text","children":["A short conversation"]}
          ]},
          {"type":"View","props":{"testID":"composer"},"style":{"flexDirection":"row","padding":12,"gap":8},"children":[
            {"type":"TextInput","props":{"testID":"draft","multiline":true,"placeholder":"Message"},"style":{"flex":1,"flexBasis":0,"minHeight":36}},
            {"type":"View","props":{"testID":"send"},"style":{"width":36,"height":36}}
          ]}
        ]}
        """#.utf8)
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let controller = screen(document)
        await settle(controller)
        let root = try frame("root", in: controller)
        let composer = try frame("composer", in: controller)
        let thread = try frame("thread", in: controller)
        let draft = try frame("draft", in: controller)
        XCTAssertEqual(composer.maxY, root.maxY, accuracy: 1)
        XCTAssertEqual(thread.maxY, composer.minY, accuracy: 1)
        XCTAssertGreaterThan(thread.height, 600)
        XCTAssertGreaterThan(draft.width, 300)
        XCTAssertEqual(try frame("send", in: controller).width, 36, accuracy: 1)
    }

    func testNestedGroupedConversationKeepsItsViewportAfterAStyleUpdate() async throws {
        let controller = screen(box("root", [
            box("chrome", style: ["height": 0]),
            box("screen", style: ["flex": 1], [
                box("group", style: ["flex": 1, "backgroundColor": "#f2f2f7"], [
                    ["id": "thread", "type": "ScrollView", "props": ["testID": "thread"], "style": ["flex": 1, "flexBasis": 0], "children": [text("intro", "Your coach is ready")]],
                    box("composer", style: ["padding": 12], [text("draft", "Ask your coach")]),
                ]),
            ]),
        ]))
        await settle(controller)
        XCTAssertGreaterThan(try frame("thread", in: controller).height, 600)
        XCTAssertEqual(try frame("composer", in: controller).maxY, controller.view.bounds.height, accuracy: 1)
        try controller.applyMutation([
            "version": 1, "batchId": "appearance", "baseRevision": 0, "revision": 1,
            "operations": [["op": "updateNode", "id": "group", "patch": ["style": ["flex": 1, "backgroundColor": "#000000"]]]],
        ])
        await settle(controller)
        XCTAssertGreaterThan(try frame("thread", in: controller).height, 600)
        XCTAssertEqual(try frame("composer", in: controller).maxY, controller.view.bounds.height, accuracy: 1)
    }

    func testNumericNavigationBadgeOneSurvivesTheJSONBridge() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.evaluateScript("craft.navigation.setOptions({ rightButtons: [{ id: 'one', symbol: 'bell', variant: 'accent', badge: 1 }] });")
        let button = try XCTUnwrap(controller.navigationItem.rightBarButtonItems?.first?.customView as? UIButton)
        XCTAssertEqual(button.accessibilityValue, "1 unread")
    }

    func testBooleanNavigationBadgeIsIgnored() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()
        controller.evaluateScript("craft.navigation.setOptions({ rightButtons: [{ id: 'boolean-badge', symbol: 'bell', variant: 'accent', badge: true }] });")

        let button = try XCTUnwrap(controller.navigationItem.rightBarButtonItems?.first?.customView as? UIButton)
        XCTAssertNil(button.accessibilityValue)
        XCTAssertFalse(button.subviews.compactMap { ($0 as? UILabel)?.text }.contains("1"), "Boolean badge was treated as a numeric unread count")
    }

    func testNavigationOptionsSetTheBarAndTheRootTitleIsNeverUndefined() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()
        XCTAssertNotEqual(controller.navigationItem.title, "undefined")

        controller.evaluateScript("""
            craft.navigation = { push: function() {} };
            craft.navigation.setOptions({
                title: 'Today', largeTitle: true, backTitle: 'Back',
                leftButtons: [{ id: 'calendar', symbol: 'calendar', variant: 'neutral', accessibilityLabel: 'Calendar' }],
                rightButtons: [{ id: 'add', symbol: 'plus' }, { id: 'edit', title: 'Edit' }]
            });
        """)
        XCTAssertEqual(controller.navigationItem.title, "Today")
        XCTAssertEqual(controller.navigationItem.largeTitleDisplayMode, .always)
        XCTAssertTrue(navigation.navigationBar.prefersLargeTitles)
        XCTAssertEqual(controller.navigationItem.backButtonTitle, "Back")
        let buttons = controller.navigationItem.rightBarButtonItems ?? []
        XCTAssertEqual(buttons.count, 2)
        XCTAssertEqual(Set(buttons.compactMap(\.accessibilityIdentifier)), ["nav-add", "nav-edit"])
        let calendar = try XCTUnwrap(controller.navigationItem.leftBarButtonItems?.first)
        XCTAssertEqual(calendar.accessibilityIdentifier, "nav-calendar")
        XCTAssertEqual(calendar.accessibilityLabel, "Calendar")
        XCTAssertEqual(calendar.tintColor, UIColor.label)
        XCTAssertTrue(controller.navigationItem.leftItemsSupplementBackButton)

        controller.evaluateScript("craft.navigation.setOptions({ hidden: true, rightButtons: [] })")
        XCTAssertTrue(navigation.isNavigationBarHidden)
        XCTAssertEqual(controller.navigationItem.rightBarButtonItems?.count ?? 0, 0)
        XCTAssertEqual(controller.navigationItem.title, "Today")
    }

    func testNavigationTitleColourPreservesMaterialAndResetsPerScreen() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()
        let original = navigation.navigationBar.standardAppearance

        controller.evaluateScript("craft.navigation.setOptions({ title: 'Branded', largeTitle: true, titleColor: '#eef7f0' })")
        let appearance = try XCTUnwrap(controller.navigationItem.standardAppearance)
        XCTAssertEqual(appearance.backgroundColor, original.backgroundColor)
        XCTAssertEqual(appearance.backgroundEffect, original.backgroundEffect)
        for value in [controller.navigationItem.standardAppearance, controller.navigationItem.scrollEdgeAppearance,
                      controller.navigationItem.compactAppearance, controller.navigationItem.compactScrollEdgeAppearance] {
            let styled = try XCTUnwrap(value)
            try assertColor(styled.titleTextAttributes[.foregroundColor] as? UIColor, red: 0xee / 255, green: 0xf7 / 255, blue: 0xf0 / 255)
            try assertColor(styled.largeTitleTextAttributes[.foregroundColor] as? UIColor, red: 0xee / 255, green: 0xf7 / 255, blue: 0xf0 / 255)
        }
        controller.evaluateScript("craft.navigation.setOptions({ title: 'Updated' })")
        XCTAssertNotNil(controller.navigationItem.standardAppearance)
        XCTAssertNil(CraftNativeScreenController(config: CraftConfig()).navigationItem.standardAppearance)

        controller.evaluateScript("craft.navigation.setOptions({ titleColor: null })")
        XCTAssertNil(controller.navigationItem.standardAppearance)
        XCTAssertNil(controller.navigationItem.scrollEdgeAppearance)
        XCTAssertNil(controller.navigationItem.compactAppearance)
        XCTAssertNil(controller.navigationItem.compactScrollEdgeAppearance)
    }

    // #538: a press handler alone got nothing under the finger. A tappable
    // row was silent when touched, and a Pressable dimmed only after the
    // finger had lifted. XCTest cannot make a touch, so these drive what the
    // zero-delay recognizer calls.

    private func pressable(_ key: String, _ type: String = "View", style: [String: Any] = ["height": 56], props: [String: Any] = [:],
                           events: [String: Any] = ["onPress": "pressed"], _ children: [[String: Any]] = []) -> [String: Any] {
        ["id": key, "type": type, "props": props.merging(["testID": key]) { $1 }, "style": style, "events": events, "children": children]
    }

    private func pressHighlight(of view: UIView) -> CALayer? {
        view.layer.sublayers?.first { $0.zPosition == 1000 }
    }

    private func isHighlighted(_ view: UIView) -> Bool { (pressHighlight(of: view)?.opacity ?? 0) > 0 }

    private func touchWatchers(on view: UIView) -> Int {
        (view.gestureRecognizers ?? []).filter { ($0 as? UILongPressGestureRecognizer)?.minimumPressDuration == 0 }.count
    }

    private func pause(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    func testAPressableViewIsHighlightedWhileItIsTouched() async throws {
        let controller = screen(box("root", style: ["flex": 1], [
            pressable("row", style: ["height": 56, "borderRadius": 12, "backgroundColor": "#ffffff"]),
            pressable("quiet", props: ["pressFeedback": false]),
            pressable("lowercased", props: ["pressfeedback": "none"]),
            box("plain", style: ["height": 56]),
            pressable("pressable", "Pressable"),
            pressable("dim", "Pressable", props: ["activeOpacity": 0.5]),
            pressable("opacity", "TouchableOpacity"),
            pressable("under", "TouchableHighlight", props: ["underlayColor": "#ff0000", "activeOpacity": 1]),
            pressable("off", "Pressable", props: ["disabled": true]),
        ]))
        func view(_ key: String) throws -> UIView { try XCTUnwrap(find(key, below: controller.view), "no view \(key)") }
        let middle = CGPoint(x: 20, y: 20)

        // A plain view with a press handler: the grey a system row turns,
        // over the whole view, in its own corners, the moment it is touched.
        let row = try view("row")
        XCTAssertEqual(touchWatchers(on: row), 1, "a press handler alone is enough to watch for the touch")
        XCTAssertFalse(isHighlighted(row))
        controller.pressFeedbackBegan(on: row, at: middle)
        XCTAssertTrue(isHighlighted(row), "nothing here scrolls: it shows at once")
        let highlight = try XCTUnwrap(pressHighlight(of: row))
        XCTAssertEqual(highlight.frame, row.bounds)
        XCTAssertEqual(highlight.cornerRadius, row.layer.cornerRadius)
        XCTAssertEqual(highlight.maskedCorners, row.layer.maskedCorners)
        XCTAssertEqual(UIColor(cgColor: try XCTUnwrap(highlight.backgroundColor)).cgColor.alpha, 0.12, accuracy: 0.001, "faint enough to read the row through")
        XCTAssertEqual(row.alpha, 1, "a row is not dimmed: dimmed text reads as disabled")
        // Lifted straight away: a tap, and it is still seen.
        controller.pressFeedbackEnded(on: row, pressed: true)
        XCTAssertTrue(isHighlighted(row))
        await pause(0.3)
        XCTAssertFalse(isHighlighted(row))
        // Taken by another gesture: cleared at once, with nothing to wait for.
        controller.pressFeedbackBegan(on: row, at: middle)
        controller.pressFeedbackEnded(on: row, pressed: false)
        XCTAssertFalse(isHighlighted(row))

        // Opted out, in either spelling: not even watched.
        for key in ["quiet", "lowercased"] {
            let quiet = try view(key)
            XCTAssertEqual(touchWatchers(on: quiet), 0, key)
            controller.pressFeedbackBegan(on: quiet, at: middle)
            XCTAssertFalse(isHighlighted(quiet), key)
        }
        // And a view nobody can press shows nothing.
        let plain = try view("plain")
        XCTAssertEqual(touchWatchers(on: plain), 0)
        controller.pressFeedbackBegan(on: plain, at: middle)
        XCTAssertFalse(isHighlighted(plain))

        // As in React Native, a Pressable does not dim unless asked to:
        // it shows the highlight, like any other view with a press handler.
        let plainPressable = try view("pressable")
        XCTAssertEqual(touchWatchers(on: plainPressable), 1)
        controller.pressFeedbackBegan(on: plainPressable, at: middle)
        XCTAssertTrue(isHighlighted(plainPressable))
        XCTAssertEqual(plainPressable.alpha, 1, accuracy: 0.001, "one kind of feedback, not two")
        controller.pressFeedbackEnded(on: plainPressable, pressed: false)
        XCTAssertFalse(isHighlighted(plainPressable))

        // Given an activeOpacity, and a TouchableOpacity by default, it dims
        // when touched, and only dims.
        for key in ["dim", "opacity"] {
            let dim = try view(key)
            XCTAssertEqual(touchWatchers(on: dim), 1, key)
            controller.pressFeedbackBegan(on: dim, at: middle)
            XCTAssertEqual(dim.alpha, 0.5, accuracy: 0.001, key)
            XCTAssertFalse(isHighlighted(dim), "\(key): one kind of feedback, not two")
            controller.pressFeedbackEnded(on: dim, pressed: false)
            XCTAssertEqual(dim.alpha, 1, accuracy: 0.001, key)
        }

        // An underlay is its own highlight.
        let under = try view("under")
        controller.pressFeedbackBegan(on: under, at: middle)
        XCTAssertEqual(under.backgroundColor, UIColor(hex: "#ff0000"))
        XCTAssertEqual(under.alpha, 1, accuracy: 0.001)
        controller.pressFeedbackEnded(on: under, pressed: false)
        XCTAssertNotEqual(under.backgroundColor, UIColor(hex: "#ff0000"))

        // Disabled: nothing to press, nothing to show.
        let off = try view("off")
        XCTAssertEqual(touchWatchers(on: off), 0)

        // A render that takes the handler away takes the feedback with it.
        controller.render(box("root", style: ["flex": 1], [pressable("row", events: [:])]))
        controller.view.layoutIfNeeded()
        XCTAssertEqual(touchWatchers(on: try view("row")), 0)
    }

    /// #566: a 44-point heart with no shape of its own showed the row's grey
    /// as a hard square behind the icon, and a text link a grey box over the
    /// page. Anything with no fill or border dims its content, as a UIButton
    /// does, by as much as a TouchableOpacity; a fill or a border, its own or
    /// inside it, keeps the highlight.
    func testAPressableWithNoShapeDimsItsContentInsteadOfShowingABox() async throws {
        func icon(_ key: String) -> [String: Any] {
            ["id": key, "type": "Icon", "props": ["testID": key, "symbol": "heart"], "style": ["width": 24, "height": 24]]
        }
        func text(_ key: String) -> [String: Any] {
            ["id": key, "type": "Text", "props": ["testID": key], "style": [:], "children": ["Saved"]]
        }
        let square: [String: Any] = ["width": 44, "height": 44, "alignItems": "center", "justifyContent": "center"]
        let controller = screen(box("root", style: ["flex": 1], [
            pressable("heart", style: square, [icon("heart-icon")]),
            pressable("faded", style: square.merging(["opacity": 0.8]) { $1 }, [icon("faded-icon")]),
            pressable("filled", style: square.merging(["backgroundColor": "#eeeeee", "borderRadius": 22]) { $1 }, [icon("filled-icon")]),
            pressable("outlined", style: square.merging(["borderWidth": 1, "borderColor": "#cccccc"]) { $1 }, [icon("outlined-icon")]),
            pressable("labelled", style: ["height": 44, "flexDirection": "row", "alignItems": "center"], [icon("labelled-icon"), text("labelled-text")]),
            pressable("link", style: ["height": 44, "justifyContent": "center"], [text("link-text")]),
            ["id": "words", "type": "Text", "props": ["testID": "words"], "style": [:], "events": ["onPress": "pressed"], "children": ["Retry"]],
            pressable("card", style: ["height": 56], [box("card-face", style: ["flex": 1, "backgroundColor": "#eeeeee"], [text("card-text")])]),
            pressable("empty", style: square),
        ]))
        func view(_ key: String) throws -> UIView { try XCTUnwrap(find(key, below: controller.view), "no view \(key)") }
        let middle = CGPoint(x: 10, y: 10)

        let heart = try view("heart")
        controller.pressFeedbackBegan(on: heart, at: middle)
        XCTAssertEqual(heart.alpha, 0.5, accuracy: 0.001, "the glyph dims, as a TouchableOpacity's does")
        XCTAssertFalse(isHighlighted(heart), "no square behind the icon")
        controller.pressFeedbackEnded(on: heart, pressed: false)
        XCTAssertEqual(heart.alpha, 1, accuracy: 0.001)
        // A tap: still seen, then given back.
        controller.pressFeedbackBegan(on: heart, at: middle)
        controller.pressFeedbackEnded(on: heart, pressed: true)
        XCTAssertEqual(heart.alpha, 0.5, accuracy: 0.001)
        await pause(0.3)
        XCTAssertEqual(heart.alpha, 1, accuracy: 0.001)

        // Its own opacity is what it dims from and returns to.
        let faded = try view("faded")
        XCTAssertEqual(faded.alpha, 0.8, accuracy: 0.001)
        controller.pressFeedbackBegan(on: faded, at: middle)
        XCTAssertEqual(faded.alpha, 0.4, accuracy: 0.001)
        controller.pressFeedbackEnded(on: faded, pressed: false)
        XCTAssertEqual(faded.alpha, 0.8, accuracy: 0.001)

        // Words, with an icon or on their own, and pressable text itself:
        // dimmed like the icon, no box over the page.
        for key in ["labelled", "link", "words"] {
            let other = try view(key)
            controller.pressFeedbackBegan(on: other, at: middle)
            XCTAssertEqual(other.alpha, 0.5, accuracy: 0.001, key)
            XCTAssertFalse(isHighlighted(other), key)
            controller.pressFeedbackEnded(on: other, pressed: false)
            XCTAssertEqual(other.alpha, 1, accuracy: 0.001, key)
        }

        // A shape of its own or inside it: the highlight, undimmed. An empty
        // pressable has nothing to dim either.
        for key in ["filled", "outlined", "card", "empty"] {
            let other = try view(key)
            controller.pressFeedbackBegan(on: other, at: middle)
            XCTAssertTrue(isHighlighted(other), key)
            XCTAssertEqual(other.alpha, 1, accuracy: 0.001, key)
            controller.pressFeedbackEnded(on: other, pressed: false)
            XCTAssertFalse(isHighlighted(other), key)
        }
    }

    func testATouchInsideAScrollViewWaitsToSeeWhetherItIsAScroll() async throws {
        let controller = screen(box("root", style: ["flex": 1], [[
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
            "children": [pressable("row"), pressable("dim", "TouchableOpacity"), box("rest", style: ["height": 1200])],
        ]]))
        let row = try XCTUnwrap(find("row", below: controller.view))
        let dim = try XCTUnwrap(find("dim", below: controller.view))
        let middle = CGPoint(x: 20, y: 20)
        let wait = CraftNativeScreenController.pressFeedbackScrollDelay

        // Held: shown once the wait is over, and not before.
        controller.pressFeedbackBegan(on: row, at: middle)
        controller.pressFeedbackBegan(on: dim, at: middle)
        XCTAssertFalse(isHighlighted(row), "a list must not flash under the start of a flick")
        XCTAssertEqual(dim.alpha, 1, accuracy: 0.001)
        await pause(wait + 0.15)
        XCTAssertTrue(isHighlighted(row))
        XCTAssertEqual(dim.alpha, 0.5, accuracy: 0.001)
        controller.pressFeedbackEnded(on: row, pressed: true)
        controller.pressFeedbackEnded(on: dim, pressed: true)
        await pause(0.3)
        XCTAssertFalse(isHighlighted(row))
        XCTAssertEqual(dim.alpha, 1, accuracy: 0.001)

        // A scroll takes the touch before the wait is over: never shown.
        controller.pressFeedbackBegan(on: row, at: middle)
        controller.pressFeedbackEnded(on: row, pressed: false)
        await pause(wait + 0.15)
        XCTAssertFalse(isHighlighted(row))

        // A tap quicker than the wait is still a press, and is still shown.
        controller.pressFeedbackBegan(on: row, at: middle)
        controller.pressFeedbackEnded(on: row, pressed: true)
        XCTAssertTrue(isHighlighted(row))
        await pause(0.3)
        XCTAssertFalse(isHighlighted(row))
    }

    func testOnlyWhatIsUnderTheFingerShowsTheTouch() throws {
        let controller = screen(box("root", style: ["flex": 1], [
            pressable("row", style: ["height": 80, "flexDirection": "row", "alignItems": "center"], [
                pressable("inner", style: ["width": 60, "height": 40]),
                ["id": "toggle", "type": "Switch", "props": ["testID": "toggle", "value": true]],
                box("space", style: ["flex": 1, "height": 40]),
            ]),
        ]))
        let row = try XCTUnwrap(find("row", below: controller.view))
        let inner = try XCTUnwrap(find("inner", below: controller.view))
        let toggle = try XCTUnwrap(find("toggle", below: controller.view))
        let space = try XCTUnwrap(find("space", below: controller.view))
        func centre(_ view: UIView) -> CGPoint { view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: row) }

        // On the pressable view inside the row: that one's to show.
        controller.pressFeedbackBegan(on: row, at: centre(inner))
        controller.pressFeedbackBegan(on: inner, at: CGPoint(x: 10, y: 10))
        XCTAssertFalse(isHighlighted(row))
        XCTAssertTrue(isHighlighted(inner))
        controller.pressFeedbackEnded(on: row, pressed: false)
        controller.pressFeedbackEnded(on: inner, pressed: false)

        // On a switch in the row: the switch answers for itself.
        controller.pressFeedbackBegan(on: row, at: centre(toggle))
        XCTAssertFalse(isHighlighted(row), "a control in a row does not light the row")
        controller.pressFeedbackEnded(on: row, pressed: false)

        // On the row's own space: the row.
        controller.pressFeedbackBegan(on: row, at: centre(space))
        XCTAssertTrue(isHighlighted(row))
        controller.pressFeedbackEnded(on: row, pressed: false)
        XCTAssertFalse(isHighlighted(row))
    }

    // #527: `leftButtons` sit beside Back, so a screen that closes rather
    // than goes back (an inbox opened over the app) could not put an X where
    // the chevron is.
    func testAScreenCanDrawItsBackAsACloseButton() throws {
        let root = CraftNativeScreenController(config: CraftConfig())
        let pushed = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: root)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        navigation.pushViewController(pushed, animated: false)
        navigation.view.layoutIfNeeded()
        func leading(_ screen: UIViewController) -> [String] {
            (screen.navigationItem.leftBarButtonItems ?? []).map { $0.accessibilityIdentifier ?? "" }
        }
        XCTAssertFalse(pushed.navigationItem.hidesBackButton)
        XCTAssertEqual(leading(pushed), [])

        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close messages' }, leftButtons: [{ id: 'edit', title: 'Edit' }] })")
        XCTAssertTrue(pushed.navigationItem.hidesBackButton, "the chevron gives way to the screen's own symbol")
        XCTAssertEqual(leading(pushed), ["nav-back", "nav-edit"], "in Back's place, before the screen's left buttons")
        let close = try XCTUnwrap(pushed.navigationItem.leftBarButtonItems?.first)
        XCTAssertEqual(close.accessibilityLabel, "Close messages")
        XCTAssertNotNil(close.image)

        // Options that say nothing about it leave it, and new left buttons
        // go beside it rather than over it.
        pushed.evaluateScript("craft.navigation.setOptions({ title: 'Inbox' })")
        XCTAssertEqual(leading(pushed), ["nav-back", "nav-edit"])
        // Asked for again with the same symbol and label, as an effect that
        // runs again does: the same item, not a new one.
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close messages' } })")
        XCTAssertTrue(pushed.navigationItem.leftBarButtonItems?.first === close)
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close' } })")
        XCTAssertFalse(pushed.navigationItem.leftBarButtonItems?.first === close, "a new label is a new item")
        XCTAssertEqual(pushed.navigationItem.leftBarButtonItems?.first?.accessibilityLabel, "Close")
        pushed.evaluateScript("craft.navigation.setOptions({ leftButtons: [] })")
        XCTAssertEqual(leading(pushed), ["nav-back"])
        XCTAssertTrue(pushed.navigationItem.hidesBackButton)

        // Its colour is the bar's tint unless it says otherwise, as a header
        // button's is (#545): neutral is the label colour, and a colour wins.
        XCTAssertNil(pushed.navigationItem.leftBarButtonItems?.first?.tintColor)
        let tinted = pushed.navigationItem.leftBarButtonItems?.first
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close', variant: 'neutral' } })")
        XCTAssertFalse(pushed.navigationItem.leftBarButtonItems?.first === tinted, "another colour is another item")
        XCTAssertEqual(pushed.navigationItem.leftBarButtonItems?.first?.tintColor, .label)
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close', variant: 'neutral', color: '#ff0000' } })")
        XCTAssertEqual(pushed.navigationItem.leftBarButtonItems?.first?.tintColor, UIColor(hex: "#ff0000"))
        let red = pushed.navigationItem.leftBarButtonItems?.first
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close', variant: 'neutral', color: '#ff0000' } })")
        XCTAssertTrue(pushed.navigationItem.leftBarButtonItems?.first === red, "the same colour keeps the item")
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark', accessibilityLabel: 'Close' } })")
        XCTAssertNil(pushed.navigationItem.leftBarButtonItems?.first?.tintColor)

        // A symbol UIKit does not have leaves the chevron, and null brings it back.
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'craft.no.such.symbol' } })")
        XCTAssertFalse(pushed.navigationItem.hidesBackButton, "a screen is never left with no way back")
        XCTAssertEqual(leading(pushed), [])
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark' } })")
        XCTAssertEqual(pushed.navigationItem.leftBarButtonItems?.first?.accessibilityLabel, "Close")
        pushed.evaluateScript("craft.navigation.setOptions({ backButton: null })")
        XCTAssertFalse(pushed.navigationItem.hidesBackButton)
        XCTAssertEqual(leading(pushed), [])

        // The first screen of a stack has nothing to go back to.
        root.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark' } })")
        XCTAssertFalse(root.navigationItem.hidesBackButton)
        XCTAssertEqual(leading(root), [])

        // Asked for before the screen is in a stack, as a screen's script
        // does while it is being opened: it is there once it is pushed.
        let later = CraftNativeScreenController(config: CraftConfig())
        later.loadViewIfNeeded()
        later.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'xmark' } })")
        navigation.pushViewController(later, animated: false)
        navigation.view.layoutIfNeeded()
        XCTAssertEqual(leading(later), ["nav-back"])
        XCTAssertTrue(later.navigationItem.hidesBackButton)

        // And it goes back: what `craft.navigation.back()` does.
        let item = try XCTUnwrap(later.navigationItem.leftBarButtonItems?.first)
        XCTAssertEqual(navigation.viewControllers.count, 3)
        _ = try XCTUnwrap(item.target as? NSObject).perform(try XCTUnwrap(item.action))
        XCTAssertEqual(navigation.viewControllers.count, 2)
        XCTAssertFalse(navigation.viewControllers.contains(later))
    }

    private func solidNavigationBackground(_ appearance: UINavigationBarAppearance, controller: UIViewController) throws -> UIColor {
        XCTAssertNil(appearance.backgroundEffect)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(appearance.backgroundColor?.cgColor.alpha ?? 0, 0, "The expanded title lives below the bar on iOS 26")
            return try XCTUnwrap(controller.view.backgroundColor)
        }
        return try XCTUnwrap(appearance.backgroundColor)
    }

    func testNavigationBarSolidUsesTheScreenColourAndCanReset() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()

        controller.evaluateScript("craft.navigation.setOptions({ title: 'Solid', largeTitle: true, backgroundColor: '#123456', navigationBarSolid: true })")
        XCTAssertEqual(controller.navigationItem.largeTitleDisplayMode, .always)
        XCTAssertTrue(navigation.navigationBar.prefersLargeTitles)
        let solid = try XCTUnwrap(controller.navigationItem.standardAppearance)
        let appearances = [
            solid,
            try XCTUnwrap(controller.navigationItem.scrollEdgeAppearance),
            try XCTUnwrap(controller.navigationItem.compactAppearance),
            try XCTUnwrap(controller.navigationItem.compactScrollEdgeAppearance),
        ]
        for appearance in appearances {
            XCTAssertNil(appearance.backgroundEffect)
            // UIKit may normalize clear to nil; both mean no shadow.
            XCTAssertEqual(appearance.shadowColor?.cgColor.alpha ?? 0, 0)
            XCTAssertNil(appearance.shadowImage)
            try assertColor(solidNavigationBackground(appearance, controller: controller), red: 0x12 / 255, green: 0x34 / 255, blue: 0x56 / 255)
        }

        // The solid treatment remains attached when a screen opts out of the
        // large title layout; changing title size must retain its appearance.
        controller.evaluateScript("craft.navigation.setOptions({ largeTitle: false })")
        XCTAssertEqual(controller.navigationItem.largeTitleDisplayMode, .never)
        XCTAssertNotNil(controller.navigationItem.scrollEdgeAppearance)

        controller.evaluateScript("craft.navigation.setOptions({ navigationBarSolid: false })")
        XCTAssertNil(controller.navigationItem.standardAppearance)
        XCTAssertNil(controller.navigationItem.scrollEdgeAppearance)
        XCTAssertNil(controller.navigationItem.compactAppearance)
        XCTAssertNil(controller.navigationItem.compactScrollEdgeAppearance)
    }

    func testNavigationBarSolidTracksDynamicConfigColours() throws {
        var config = CraftConfig()
        config.backgroundColor = "#ffffff"
        config.backgroundColorDark = "#101820"
        let controller = CraftNativeScreenController(config: config)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()

        controller.evaluateScript("craft.navigation.setOptions({ navigationBarSolid: true })")
        let appearance = try XCTUnwrap(controller.navigationItem.standardAppearance)
        let light = try solidNavigationBackground(appearance, controller: controller).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = try solidNavigationBackground(appearance, controller: controller).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        try assertColor(light, red: 1, green: 1, blue: 1)
        try assertColor(dark, red: 0x10 / 255, green: 0x18 / 255, blue: 0x20 / 255)
    }

    func testNavigationBarSolidReappliesAfterAnAppearanceChange() throws {
        var config = CraftConfig()
        config.backgroundColor = "#ffffff"
        config.backgroundColorDark = "#101820"
        let controller = CraftNativeScreenController(config: config)
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()

        controller.evaluateScript("craft.navigation.setOptions({ navigationBarSolid: true })")
        controller.navigationItem.standardAppearance = nil
        controller.overrideUserInterfaceStyle = .dark
        controller.traitCollectionDidChange(UITraitCollection(userInterfaceStyle: .light))

        let appearance = try XCTUnwrap(controller.navigationItem.standardAppearance)
        let dark = try solidNavigationBackground(appearance, controller: controller).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        try assertColor(dark, red: 0x10 / 255, green: 0x18 / 255, blue: 0x20 / 255)
    }

    func testNavigationBarSolidReappliesWhenScreenReappears() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.loadViewIfNeeded()
        controller.loadViewIfNeeded()

        controller.evaluateScript("craft.navigation.setOptions({ backgroundColor: '#123456', navigationBarSolid: true })")
        controller.navigationItem.standardAppearance = nil
        controller.navigationItem.scrollEdgeAppearance = nil
        controller.navigationItem.compactAppearance = nil
        controller.navigationItem.compactScrollEdgeAppearance = nil

        // UIKit can discard the item appearances while a push/pop or tab
        // swipe is settling. The next appearance must restore every slot.
        controller.viewWillAppear(false)

        let appearances = [
            try XCTUnwrap(controller.navigationItem.standardAppearance),
            try XCTUnwrap(controller.navigationItem.scrollEdgeAppearance),
            try XCTUnwrap(controller.navigationItem.compactAppearance),
            try XCTUnwrap(controller.navigationItem.compactScrollEdgeAppearance),
        ]
        for appearance in appearances {
            XCTAssertNil(appearance.backgroundEffect)
            XCTAssertEqual(appearance.shadowColor?.cgColor.alpha ?? 0, 0)
            try assertColor(solidNavigationBackground(appearance, controller: controller), red: 0x12 / 255, green: 0x34 / 255, blue: 0x56 / 255)
        }
    }

    func testAProgressFillTakesItsShareOnceItsGrowArrives() async throws {
        // HQ's week bar: the shares arrive as a style binding after the first
        // render, 78 to the fill and 22 to the rest of the track.
        let controller = screen(box("root", style: ["flex": 1], [[
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
            "children": [
                box("card", style: ["marginHorizontal": 16, "padding": 16, "borderRadius": 16], [
                    text("label", "3 / 5 sessions"),
                    box("track", style: ["flexDirection": "row", "overflow": "hidden", "marginTop": 12, "height": 8, "borderRadius": 9999], [
                        box("fill", style: ["height": 8, "backgroundColor": "#2563eb", "borderRadius": 9999]),
                        box("rest", style: ["height": 8]),
                    ]),
                ]),
            ],
        ]]))
        XCTAssertEqual(try frame("fill", in: controller).width, 0, accuracy: 0.5)
        try controller.applyMutation([
            "version": 1, "batchId": "grow-1", "baseRevision": 0, "revision": 1,
            "operations": [
                ["op": "updateNode", "id": "fill", "patch": ["style": ["flexGrow": 78, "flexShrink": 1, "flexBasis": 0]]],
                ["op": "updateNode", "id": "rest", "patch": ["style": ["flexGrow": 22, "flexShrink": 1, "flexBasis": 0]]],
            ],
        ])
        await settle(controller)
        let track = try frame("track", in: controller)
        XCTAssertEqual(track.width, 390 - 32 - 32, accuracy: 0.5)
        XCTAssertEqual(try frame("fill", in: controller).width, track.width * 0.78, accuracy: 1)
        XCTAssertEqual(try frame("rest", in: controller).minX, track.minX + track.width * 0.78, accuracy: 1)
    }

    /// A Calendar-like screen: a large title over a scroll view whose first
    /// child, the week strip, sticks under the bar.
    private func stickyHeaderScreen() -> [String: Any] {
        box("root", style: ["flex": 1], [[
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll", "stickyHeaderIndices": [0]], "style": ["flex": 1],
            "children": [
                box("week", style: ["height": 120, "backgroundColor": "#f8fafc"]),
                box("summary", style: ["height": 100, "marginTop": 4, "backgroundColor": "#ffffff"]),
                box("monday", style: ["height": 600]),
            ],
        ]])
    }

    /// As Craft's hybrid shell shows a tab: the bar hidden until the screen
    /// asks for one, in a window, with the screen's first render before or
    /// after it appears.
    private func largeTitleScreen(renderFirst: Bool) async throws -> (CraftNativeScreenController, UINavigationController, UIWindow) {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.setNavigationBarHidden(true, animated: false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.loadViewIfNeeded()
        controller.evaluateScript("craft.navigation.setOptions({ title: 'Calendar', largeTitle: true })")
        if renderFirst { controller.render(stickyHeaderScreen()) }
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        await settle(controller)
        if !renderFirst { controller.render(stickyHeaderScreen()) }
        await settle(controller)
        return (controller, navigation, window)
    }

    private func assertContentStartsBelowTheBar(_ controller: CraftNativeScreenController, _ navigation: UINavigationController) async throws {
        let bar = navigation.navigationBar.convert(navigation.navigationBar.bounds, to: controller.view)
        let week = try frame("week", in: controller)
        let summary = try frame("summary", in: controller)
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        XCTAssertGreaterThanOrEqual(week.minY, bar.maxY - 0.5, "the week strip starts below the large title")
        XCTAssertEqual(summary.minY, week.maxY + 4, accuracy: 0.5, "the summary follows the strip, not under it")
        XCTAssertEqual(scroll.contentOffset.y, -scroll.adjustedContentInset.top, accuracy: 0.5)

        // Scrolled, the strip sticks under the bar, drawn over the content.
        scroll.setContentOffset(CGPoint(x: 0, y: 300 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        let stuck = try frame("week", in: controller)
        let collapsed = navigation.navigationBar.convert(navigation.navigationBar.bounds, to: controller.view)
        XCTAssertEqual(stuck.minY, collapsed.maxY, accuracy: 1)
        let weekView = try XCTUnwrap(find("week", below: controller.view))
        XCTAssertTrue(weekView.superview?.subviews.last === weekView)
        XCTAssertGreaterThan(weekView.layer.zPosition, 0)
    }

    func testALargeTitleScreenRenderedBeforeItAppearsStartsBelowTheBar() async throws {
        let (controller, navigation, window) = try await largeTitleScreen(renderFirst: true)
        defer { window.isHidden = true }
        try await assertContentStartsBelowTheBar(controller, navigation)
    }

    func testALargeTitleScreenRenderedAfterItAppearsStartsBelowTheBar() async throws {
        // The first render switches the screen edge to edge under a bar that
        // is already showing: the scroll view's inset grows from nothing
        // while it rests at the top.
        let (controller, navigation, window) = try await largeTitleScreen(renderFirst: false)
        defer { window.isHidden = true }
        try await assertContentStartsBelowTheBar(controller, navigation)
    }

    private func tabScrollRoot(scrollStyle: [String: Any] = ["flex": 1], scrollProps: [String: Any] = [:], footer: Bool = false) -> [String: Any] {
        var children: [[String: Any]] = [[
            "id": "scroll", "type": "ScrollView", "props": scrollProps.merging(["testID": "scroll"]) { $1 },
            "style": scrollStyle.merging(["backgroundColor": "#ff0000"]) { $1 },
            "children": [box("rows", style: ["height": 1600]), box("last", style: ["height": 48])],
        ]]
        if footer { children.append(box("footer", style: ["height": 60])) }
        return box("root", style: ["flex": 1], children)
    }

    private func bottomLayoutScreen(_ root: [String: Any], tabbed: Bool = true) async throws -> (CraftNativeScreenController, UITabBarController, UIWindow) {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let navigation = UINavigationController(rootViewController: controller)
        navigation.setNavigationBarHidden(true, animated: false)
        let tabs = UITabBarController()
        navigation.tabBarItem = UITabBarItem(title: "Today", image: UIImage(systemName: "house"), tag: 0)
        if tabbed { tabs.viewControllers = [navigation] }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = tabbed ? tabs : navigation
        controller.loadViewIfNeeded()
        controller.render(root)
        window.makeKeyAndVisible()
        await settle(controller)
        return (controller, tabs, window)
    }

    private func assertTabbedScrollReachesBottom(_ controller: CraftNativeScreenController) async throws {
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        XCTAssertEqual(try frame("scroll", in: controller).maxY, controller.view.bounds.maxY, accuracy: 0.5,
                       "the screen background must continue behind the floating tab bar")
        XCTAssertGreaterThan(controller.view.safeAreaInsets.bottom, 0)
        XCTAssertEqual(scroll.contentInset.bottom, 0, accuracy: 0.5, "do not manually add a second bar inset")
        XCTAssertEqual(scroll.adjustedContentInset.bottom, controller.view.safeAreaInsets.bottom, accuracy: 0.5)
        XCTAssertTrue(scroll.automaticallyAdjustsScrollIndicatorInsets)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        XCTAssertEqual(try frame("last", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 1,
                       "the last row must remain reachable above the bar, not trapped behind it")
    }

    func testTabbedScrollExtendsBehindTheBarAndInsetsItsLastRowOnce() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        try await assertTabbedScrollReachesBottom(controller)
        let screenshot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        })
        screenshot.name = "Tabbed scroll background and reachable last row"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func nestedTabScrollRoot(header: Bool = false) -> [String: Any] {
        let scroll = (tabScrollRoot()["children"] as! [[String: Any]])[0]
        let hiddenScroll: [String: Any] = ["id": "hidden-scroll", "type": "ScrollView", "style": ["flex": 1]]
        let modal: [String: Any] = ["id": "modal", "type": "Modal", "props": ["visible": false], "children": [hiddenScroll]]
        var children = [box("empty-leading"), modal]
        if header { children.append(box("header", style: ["height": 48])) }
        children.append(box("screen-wrapper", style: ["flex": 1], [scroll, box("empty-notice"), modal.merging(["id": "trailing-modal", "children": []]) { $1 }]))
        children.append(box("hidden-notice", style: ["height": 80, "display": "none"]))
        return box("root", style: ["flex": 1], [box("positioning-wrapper", style: ["flex": 1, "position": "relative"], children)])
    }

    func testNestedTabbedScrollIgnoresEmptySiblingsAndHiddenModalScrollers() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(nestedTabScrollRoot())
        defer { window.isHidden = true }
        try await assertTabbedScrollReachesBottom(controller)
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        XCTAssertEqual(scroll.contentInsetAdjustmentBehavior, .automatic)
        // Sample actual drawn pixels below the floating bar, not just an
        // extended root frame with a clipped or undersized scroll viewport.
        let image = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Nested tab scroll reaches the display bottom"
        attachment.lifetime = .keepAlways
        add(attachment)
        let cgImage = try XCTUnwrap(image.cgImage)
        for x in [2, cgImage.width - 3] {
            let sample = try XCTUnwrap(cgImage.cropping(to: CGRect(x: x, y: cgImage.height - 6, width: 1, height: 1)))
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8,
                                                bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertGreaterThan(pixel[0], 240, "the red scroll background must reach both bottom corners")
            XCTAssertLessThan(pixel[1], 10, "the app's grey background must not form a bottom strip")
            XCTAssertLessThan(pixel[2], 10)
        }
    }

    func testNestedTabbedScrollBelowAFixedHeaderUsesAutomaticBottomClearance() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(nestedTabScrollRoot(header: true))
        defer { window.isHidden = true }
        try await assertTabbedScrollReachesBottom(controller)
        XCTAssertEqual(try frame("header", in: controller).minY, controller.view.safeAreaLayoutGuide.layoutFrame.minY, accuracy: 0.5)
        XCTAssertEqual(try frame("scroll", in: controller).minY, try frame("header", in: controller).maxY, accuracy: 0.5)
    }

    func testNestedTabbedFlatListAfterAnEmptySiblingReachesTheBottom() async throws {
        let rows = (0..<40).map { index in
            box("row-\(index)", style: ["height": 48], props: ["listRole": "item", "key": "row-\(index)"])
        }
        let list: [String: Any] = ["id": "list", "type": "FlatList", "props": ["testID": "list"], "style": ["flex": 1], "children": rows]
        let root = box("root", style: ["flex": 1], [box("empty-leading"), box("wrapper", style: ["flex": 1], [list, box("empty-trailing")])])
        let (controller, _, window) = try await bottomLayoutScreen(root)
        defer { window.isHidden = true }
        let view = try XCTUnwrap(find("list", below: controller.view) as? CraftNativeFlatList)
        XCTAssertEqual(try frame("list", in: controller).maxY, controller.view.bounds.maxY, accuracy: 0.5)
        XCTAssertEqual(view.adjustedContentInset.bottom, controller.view.safeAreaInsets.bottom, accuracy: 0.5)
        view.setContentOffset(CGPoint(x: 0, y: view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        XCTAssertEqual(try frame("row-39", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 1)
    }

    func testTabbedScrollTracksLegacyAccessoryInsetsWithoutShrinkingItsViewport() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        // Craft's pre-iOS-26 standard accessory reserves this on the tab's
        // navigation controller. Compact accessories reserve nothing.
        controller.navigationController?.additionalSafeAreaInsets.bottom = 44
        await settle(controller)
        try await assertTabbedScrollReachesBottom(controller)
        controller.navigationController?.additionalSafeAreaInsets.bottom = 0
        await settle(controller)
        try await assertTabbedScrollReachesBottom(controller)
    }

    func testTabbedScrollTracksTheSystemAccessoryInset() async throws {
        let (controller, tabs, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        if #available(iOS 26.0, *) {
            let button = UIButton(type: .system)
            button.setTitle("Messages", for: .normal)
            tabs.bottomAccessory = UITabAccessory(contentView: button)
            await settle(controller)
            try await assertTabbedScrollReachesBottom(controller)
            tabs.bottomAccessory = nil
            await settle(controller)
            try await assertTabbedScrollReachesBottom(controller)
        }
    }

    // #523: compact tab actions float over the trailing end of whatever
    // scrolls behind them. Nothing was reserved, so the last rows of a screen
    // could not be brought out from under them.

    /// Two actions in a vertical capsule: 103 points tall, 10 above the bar.
    private func floatingActions(above tabs: UITabBarController, in window: UIWindow) -> CGRect {
        let bar = tabs.tabBar.convert(tabs.tabBar.bounds, to: window).minY
        return CGRect(x: window.bounds.maxX - 70, y: bar - 113, width: 48, height: 103)
    }

    func testAScrollBehindFloatingActionsGetsRoomAtItsEndAndKeepsItsViewport() async throws {
        let (controller, tabs, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let actions = floatingActions(above: tabs, in: window)
        // What the safe area already keeps clear above the bar (nothing for
        // a docked bar, a margin for a floating one) is not asked for twice.
        let room = controller.view.convert(controller.view.safeAreaLayoutGuide.layoutFrame, to: window).maxY - actions.minY
        XCTAssertGreaterThan(room, 70)
        XCTAssertLessThanOrEqual(room, 113.5)
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        XCTAssertEqual(scroll.contentInset.bottom, room, accuracy: 0.5)
        XCTAssertEqual(scroll.verticalScrollIndicatorInsets.bottom, room, accuracy: 0.5)
        // Room at the end and nothing else: the page still runs behind the
        // actions and the bar, in the safe area it had.
        XCTAssertEqual(try frame("scroll", in: controller).maxY, controller.view.bounds.maxY, accuracy: 0.5)
        XCTAssertEqual(controller.additionalSafeAreaInsets.bottom, 0)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        let last = try XCTUnwrap(find("last", below: controller.view))
        XCTAssertEqual(last.convert(last.bounds, to: window).maxY, actions.minY, accuracy: 1, "the last row must come out from under the actions")
        // Measured again where it ends now, and the same: it does not creep.
        controller.insetScrollViewsForFloatingActions()
        XCTAssertEqual(scroll.contentInset.bottom, room, accuracy: 0.5)
        // The actions go, and the room with them.
        CraftChrome.shared.floatingActionsMoved(to: nil, in: nil)
        await settle(controller)
        try await assertTabbedScrollReachesBottom(controller)
    }

    func testAScrollThatEndsAboveOrPartWayIntoFloatingActionsClearsOnlyWhatReachesIt() async throws {
        // A 200-point footer: the scroll view ends above the actions.
        var root = box("root", style: ["flex": 1], [tabScrollRoot()["children"].flatMap { ($0 as? [[String: Any]])?.first } ?? [:], box("footer", style: ["height": 200])])
        let (controller, tabs, window) = try await bottomLayoutScreen(root)
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let actions = floatingActions(above: tabs, in: window)
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        XCTAssertLessThanOrEqual(scroll.convert(scroll.bounds, to: window).maxY, actions.minY)
        XCTAssertEqual(scroll.contentInset.bottom, 0, accuracy: 0.5, "a scroll view that ends above the actions has nothing to clear")

        // A 60-point footer: it ends part-way down them, and clears that part.
        root = box("root", style: ["flex": 1], [tabScrollRoot()["children"].flatMap { ($0 as? [[String: Any]])?.first } ?? [:], box("footer", style: ["height": 60])])
        controller.render(root)
        await settle(controller)
        let end = scroll.convert(scroll.bounds, to: window).maxY
        XCTAssertGreaterThan(end, actions.minY)
        XCTAssertLessThan(end, actions.maxY + 10)
        XCTAssertEqual(scroll.contentInset.bottom, end - actions.minY, accuracy: 0.5)
        XCTAssertLessThan(scroll.contentInset.bottom, 100)
    }

    func testAListBehindFloatingActionsAddsTheirReachToItsOwnPadding() async throws {
        let rows = (0..<40).map { index in
            box("row-\(index)", style: ["height": 48], props: ["listRole": "item", "key": "row-\(index)"])
        }
        let list: [String: Any] = ["id": "list", "type": "FlatList", "props": ["testID": "list", "contentContainerStyle": ["paddingBottom": 20, "paddingTop": 6, "paddingHorizontal": 16]], "style": ["flex": 1], "children": rows]
        let (controller, tabs, window) = try await bottomLayoutScreen(box("root", style: ["flex": 1], [list]))
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let view = try XCTUnwrap(find("list", below: controller.view) as? CraftNativeFlatList)
        XCTAssertEqual(view.contentInset.bottom, 20, accuracy: 0.5)
        XCTAssertEqual(view.contentInset.right, 16, accuracy: 0.5)
        XCTAssertEqual(view.verticalScrollIndicatorInsets.right, 0, accuracy: 0.5)
        let actions = floatingActions(above: tabs, in: window)
        let room = controller.view.convert(controller.view.safeAreaLayoutGuide.layoutFrame, to: window).maxY - actions.minY
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        XCTAssertEqual(view.contentInset.bottom, 20 + room, accuracy: 0.5)
        XCTAssertEqual(view.contentInset.top, 6, accuracy: 0.5)
        XCTAssertEqual(view.verticalScrollIndicatorInsets.bottom, 20 + room, accuracy: 0.5)
        XCTAssertEqual(view.verticalScrollIndicatorInsets.right, 0, accuracy: 0.5)
        XCTAssertEqual(try frame("list", in: controller).maxY, controller.view.bounds.maxY, accuracy: 0.5)
        view.setContentOffset(CGPoint(x: 0, y: view.contentSize.height - view.bounds.height + view.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        let last = try XCTUnwrap(find("row-39", below: controller.view))
        // Its own 20 points of padding are still below the last row.
        XCTAssertEqual(last.convert(last.bounds, to: window).maxY, actions.minY - 20, accuracy: 1)
        CraftChrome.shared.floatingActionsMoved(to: nil, in: nil)
        await settle(controller)
        XCTAssertEqual(view.contentInset.bottom, 20, accuracy: 0.5)
    }

    func testActionsFloatingInAnotherShellAreNotThisScreensToClear() async throws {
        let (controller, tabs, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        // A sheet over the tabs, or a second window: the same place on the
        // glass, and not a shell this screen sits in.
        CraftChrome.shared.floatingActionsMoved(to: floatingActions(above: tabs, in: window), in: UIView())
        await settle(controller)
        XCTAssertEqual(scroll.contentInset.bottom, 0, accuracy: 0.5)
        try await assertTabbedScrollReachesBottom(controller)
    }

    // The room is for what the actions float over. In 0.0.500 it also went to
    // a scroll view in a sheet presented in front of them, and to a list
    // inside the screen's own scroll view, measured where that list sat in a
    // page that had not been scrolled to it.

    func testASheetInFrontOfTheActionsIsNotGivenTheirRoom() async throws {
        var root = tabScrollRoot()
        let sheet: [String: Any] = [
            "id": "sheet", "type": "Modal",
            "props": ["key": "sheet", "visible": true, "animationType": "none", "presentationStyle": "pageSheet", "sheetDetents": ["large"]],
            "children": [[
                "id": "sheet-scroll", "type": "ScrollView", "props": ["testID": "sheet-scroll"], "style": ["flex": 1],
                "children": [box("sheet-rows", style: ["height": 1600])],
            ] as [String: Any]],
        ]
        root["children"] = ((root["children"] as? [[String: Any]]) ?? []) + [sheet]
        let (controller, tabs, window) = try await bottomLayoutScreen(root)
        defer {
            CraftChrome.shared.floatingActionsMoved(to: nil, in: nil)
            tabs.dismiss(animated: false)
            window.isHidden = true
        }
        let presented = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in controller.presentedViewController != nil }, object: nil)
        await fulfillment(of: [presented], timeout: 5)
        let sheetView = try XCTUnwrap(controller.presentedViewController?.view)
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let actions = floatingActions(above: tabs, in: window)
        let room = controller.view.convert(controller.view.safeAreaLayoutGuide.layoutFrame, to: window).maxY - actions.minY
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        sheetView.setNeedsLayout()
        sheetView.layoutIfNeeded()
        await settle(controller)
        let inSheet = try XCTUnwrap(find("sheet-scroll", below: sheetView) as? UIScrollView)
        XCTAssertGreaterThan(inSheet.convert(inSheet.bounds, to: window).maxY, actions.minY + 40, "the sheet must run down past where the actions are")
        XCTAssertEqual(inSheet.contentInset.bottom, 0, accuracy: 0.5, "a sheet is in front of the actions: nothing of it is under them")
        controller.insetScrollViewsForFloatingActions()
        XCTAssertEqual(inSheet.contentInset.bottom, 0, accuracy: 0.5)
        // The screen behind the sheet keeps its own.
        XCTAssertEqual(scroll.contentInset.bottom, room, accuracy: 0.5)
    }

    func testAListInsideTheScreensScrollLeavesTheRoomToThatScroll() async throws {
        let rows = (0..<6).map { index in
            box("row-\(index)", style: ["height": 48], props: ["listRole": "item", "key": "row-\(index)"])
        }
        let list: [String: Any] = ["id": "inner-list", "type": "FlatList", "props": ["testID": "inner-list"], "style": ["height": 160], "children": rows]
        let inner: [String: Any] = [
            "id": "inner-scroll", "type": "ScrollView", "props": ["testID": "inner-scroll"], "style": ["height": 160],
            "children": [box("inner-rows", style: ["height": 400])],
        ]
        let outer: [String: Any] = [
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
            "children": [box("rows", style: ["height": 1600]), list, inner, box("last", style: ["height": 48])],
        ]
        let (controller, tabs, window) = try await bottomLayoutScreen(box("root", style: ["flex": 1], [outer]))
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let innerList = try XCTUnwrap(find("inner-list", below: controller.view) as? CraftNativeFlatList)
        let innerScroll = try XCTUnwrap(find("inner-scroll", below: controller.view) as? UIScrollView)
        let actions = floatingActions(above: tabs, in: window)
        let room = controller.view.convert(controller.view.safeAreaLayoutGuide.layoutFrame, to: window).maxY - actions.minY
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        // Both are below the fold: far past the actions in the window's terms,
        // and nowhere near them on the glass.
        XCTAssertGreaterThan(innerList.convert(innerList.bounds, to: window).maxY, window.bounds.maxY + 200)
        XCTAssertEqual(innerList.contentInset.bottom, 0, accuracy: 0.5, "a list inside the screen's scroll view scrolls clear with it")
        XCTAssertEqual(innerScroll.contentInset.bottom, 0, accuracy: 0.5, "a scroll view inside the screen's scroll view scrolls clear with it")
        XCTAssertEqual(scroll.contentInset.bottom, room, accuracy: 0.5)
        // Scrolled to the end, where they sit beside the actions, and measured
        // again: still the outer scroll view's to clear, and by no more.
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        controller.insetScrollViewsForFloatingActions()
        XCTAssertEqual(innerList.contentInset.bottom, 0, accuracy: 0.5)
        XCTAssertEqual(innerScroll.contentInset.bottom, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentInset.bottom, room, accuracy: 0.5)
        let last = try XCTUnwrap(find("last", below: controller.view))
        XCTAssertEqual(last.convert(last.bounds, to: window).maxY, actions.minY, accuracy: 1)
    }

    func testAScrollViewTallerThanTheScreenClearsNoMoreThanTheActionsReach() async throws {
        // Not flexed: 3000 points tall inside a root that clips it, so it ends
        // far below the glass.
        let tall: [String: Any] = [
            "id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["height": 3000, "flexShrink": 0],
            "children": [box("rows", style: ["height": 4000])],
        ]
        let (controller, tabs, window) = try await bottomLayoutScreen(box("root", style: ["flex": 1, "overflow": "hidden"], [tall]))
        defer { CraftChrome.shared.floatingActionsMoved(to: nil, in: nil); window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let actions = floatingActions(above: tabs, in: window)
        CraftChrome.shared.floatingActionsMoved(to: actions, in: tabs.view)
        await settle(controller)
        XCTAssertGreaterThan(scroll.convert(scroll.bounds, to: window).maxY, window.bounds.maxY + 1000)
        XCTAssertLessThanOrEqual(scroll.contentInset.bottom, window.bounds.maxY - actions.minY + 0.5, "no more than from the top of the actions to the end of the glass")
    }

    func testPlainScrollKeepsTheHomeIndicatorSafeArea() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(tabScrollRoot(), tabbed: false)
        defer { window.isHidden = true }
        XCTAssertGreaterThan(controller.view.safeAreaInsets.bottom, 0)
        XCTAssertEqual(try frame("scroll", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 0.5)
    }

    func testAHiddenBarScreenCoversTheStatusBarOnlyWhileContentIsUnderIt() async throws {
        // HQ's Login (#586): the bar hidden, an empty header above the screen's
        // scroll view, which runs under the status bar. Once the content
        // scrolled up nothing sat behind the clock: no bar, no edge effect.
        let root = box("root", style: ["flex": 1, "backgroundColor": "#336699"], [
            ["id": "header", "type": "SafeAreaView", "props": ["testID": "header"], "children": [box("slot")]],
            ["id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
             "children": [box("rows", style: ["height": 1600])]],
        ])
        let (controller, _, window) = try await bottomLayoutScreen(root, tabbed: false)
        defer { window.isHidden = true }
        controller.evaluateScript("craft.navigation.setOptions({ hidden: true, swipeBack: false })")
        await settle(controller)
        let inset = controller.view.safeAreaInsets.top
        XCTAssertGreaterThan(inset, 0)
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        XCTAssertEqual(try frame("scroll", in: controller).minY, 0, accuracy: 0.5, "the scroll view still runs under the status bar")
        let backdrop = try XCTUnwrap(controller.view.subviews.first { $0.accessibilityIdentifier == "craft-status-bar-backdrop" })
        XCTAssertTrue(backdrop.isHidden, "at rest nothing covers what the screen draws under the status bar")

        scroll.setContentOffset(CGPoint(x: 0, y: 200 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertFalse(backdrop.isHidden, "scrolled, the content under the clock has something behind it")
        XCTAssertEqual(backdrop.alpha, 1, accuracy: 0.001)
        let strip = backdrop.convert(backdrop.bounds, to: controller.view)
        XCTAssertEqual(strip.minY, 0, accuracy: 0.5)
        XCTAssertEqual(strip.height, inset, accuracy: 0.5, "exactly the status bar's strip")
        XCTAssertEqual(strip.width, controller.view.bounds.width, accuracy: 0.5)
        try assertColor(backdrop.backgroundColor, red: 0.2, green: 0.4, blue: 0.6)
        let content = try XCTUnwrap(controller.view.subviews.firstIndex { scroll.isDescendant(of: $0) })
        XCTAssertGreaterThan(try XCTUnwrap(controller.view.subviews.firstIndex(of: backdrop)), content, "drawn over the content")
        XCTAssertFalse(backdrop.isUserInteractionEnabled)
        XCTAssertTrue(backdrop.accessibilityElementsHidden)

        scroll.setContentOffset(CGPoint(x: 0, y: 4 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertEqual(backdrop.alpha, 0.5, accuracy: 0.001, "it comes in over the first 8 points")
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertTrue(backdrop.isHidden, "and goes again at rest")

        // An edgeToEdge screen keeps the whole view, the status bar's strip too.
        controller.evaluateScript("craft.navigation.setOptions({ edgeToEdge: true })")
        await settle(controller)
        scroll.setContentOffset(CGPoint(x: 0, y: 200 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertTrue(backdrop.isHidden, "an edgeToEdge screen draws its own content under the clock")
        controller.evaluateScript("craft.navigation.setOptions({ edgeToEdge: false })")
        await settle(controller)
        scroll.setContentOffset(CGPoint(x: 0, y: 200 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertFalse(backdrop.isHidden, "and the strip comes back once it stops being edgeToEdge")
        scroll.setContentOffset(CGPoint(x: 0, y: -scroll.adjustedContentInset.top), animated: false)
        await settle(controller)

        // With its bar shown, the bar sits behind the clock instead.
        controller.evaluateScript("craft.navigation.setOptions({ hidden: false, title: 'Sign in' })")
        await settle(controller)
        scroll.setContentOffset(CGPoint(x: 0, y: 200 - scroll.adjustedContentInset.top), animated: false)
        await settle(controller)
        XCTAssertTrue(backdrop.isHidden, "a screen with a bar draws no strip of its own")
    }

    func testEmptySafeAreaHeaderAboveALeadingScrollTakesNoInset() async throws {
        // A site header that draws nothing natively: a SafeAreaView whose only
        // child is empty, above the screen's scroll view. The scroll view
        // leads the screen and runs under the status bar. The header must not
        // take the status bar's inset there: as tall as the status bar it is
        // no longer empty, the scroll view no longer leads, and the screen
        // flips between two layouts from one pass to the next.
        func root(banner: Bool) -> [String: Any] {
            box("root", style: ["flex": 1], [
                ["id": "header", "type": "SafeAreaView", "props": ["testID": "header"], "style": ["top": 0, "zIndex": 50],
                 "children": [box("banner-slot", banner ? [box("banner", style: ["height": 40])] : [])]],
                ["id": "scroll", "type": "ScrollView", "props": ["testID": "scroll"], "style": ["flex": 1],
                 "children": [box("rows", style: ["height": 1600])]],
            ])
        }
        let (controller, _, window) = try await bottomLayoutScreen(root(banner: false), tabbed: false)
        defer { window.isHidden = true }
        let inset = controller.view.safeAreaInsets.top
        XCTAssertGreaterThan(inset, 0)
        for pass in 0..<6 {
            XCTAssertEqual(try frame("header", in: controller).height, 0, accuracy: 0.5, "pass \(pass): an empty header takes no room")
            XCTAssertEqual(try frame("scroll", in: controller).minY, 0, accuracy: 0.5, "pass \(pass): the leading scroll view runs under the status bar")
            controller.view.setNeedsLayout()
            await settle(controller)
        }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        XCTAssertEqual(scroll.adjustedContentInset.top, inset, accuracy: 0.5, "and insets its own content by the status bar")

        // With a banner in it the header is the first thing on the screen:
        // the root stays inside the safe area and nothing is inset twice.
        controller.render(root(banner: true))
        for pass in 0..<4 {
            await settle(controller)
            XCTAssertEqual(try frame("header", in: controller).minY, inset, accuracy: 0.5, "pass \(pass): the banner starts below the status bar")
            XCTAssertEqual(try frame("header", in: controller).height, 40, accuracy: 0.5, "pass \(pass): and is only as tall as its banner")
            XCTAssertEqual(try frame("scroll", in: controller).minY, inset + 40, accuracy: 0.5, "pass \(pass)")
            controller.view.setNeedsLayout()
        }

        // And empty again, the scroll view leads again.
        controller.render(root(banner: false))
        for pass in 0..<4 {
            await settle(controller)
            XCTAssertEqual(try frame("header", in: controller).height, 0, accuracy: 0.5, "pass \(pass)")
            XCTAssertEqual(try frame("scroll", in: controller).minY, 0, accuracy: 0.5, "pass \(pass)")
            controller.view.setNeedsLayout()
        }
    }

    func testTabbedFlatListExtendsItsViewportAndKeepsTheLastCellReachable() async throws {
        let rows = (0..<40).map { index in
            box("row-\(index)", style: ["height": 48], props: ["listRole": "item", "key": "row-\(index)"])
        }
        let root = box("root", style: ["flex": 1], [[
            "id": "list", "type": "FlatList", "props": ["testID": "list"], "style": ["flex": 1], "children": rows,
        ]])
        let (controller, _, window) = try await bottomLayoutScreen(root)
        defer { window.isHidden = true }
        let list = try XCTUnwrap(find("list", below: controller.view) as? CraftNativeFlatList)
        XCTAssertEqual(try frame("list", in: controller).maxY, controller.view.bounds.maxY, accuracy: 0.5)
        XCTAssertEqual(list.adjustedContentInset.bottom, controller.view.safeAreaInsets.bottom, accuracy: 0.5)
        list.setContentOffset(CGPoint(x: 0, y: list.contentSize.height - list.bounds.height + list.adjustedContentInset.bottom), animated: false)
        await settle(controller)
        XCTAssertEqual(try frame("row-39", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 1)
    }

    func testRowsOnScreenKeepTheirOwnHeightsAfterTheListChangesAndComesBack() async throws {
        // A session list: a tall header (hero card, category chips) above
        // short rows. Switching category from a few rows to all of them, then
        // opening a cover over the list and closing it, left the header and the
        // first rows at the 44pt estimate, so the rows were drawn over the
        // header. A reset of the layout drops self-sized heights, and UIKit
        // measures again only the cells it dequeues, not those already shown.
        func list(_ ids: [String]) -> [String: Any] {
            let header = box("header", props: ["listRole": "header", "key": "header"], [box("header-body", style: ["height": 420])])
            let rows = ids.map { id in
                box(id, props: ["listRole": "item", "key": id], [box("\(id)-body", style: ["height": 64])])
            }
            return box("root", style: ["flex": 1], [[
                "id": "list", "type": "FlatList", "props": ["testID": "list"], "style": ["flex": 1], "children": [header] + rows,
            ]])
        }
        let sleep = ["evening", "night-sky", "sleep-breath"]
        let explore = ["arrive", "body-scan", "steady-focus", "quiet-sit", "post-run", "four-seven-eight", "slow-exhale", "box-breath", "easy-rhythm", "after-training", "evening", "night-sky", "sleep-breath"]
        let (controller, _, window) = try await bottomLayoutScreen(list(sleep))
        defer { window.isHidden = true }
        controller.render(list(explore))
        await settle(controller)

        func assertStacked(_ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
            XCTAssertEqual(try frame("header", in: controller).height, 420, accuracy: 0.5, "\(label): the header keeps its own height", file: file, line: line)
            var top = try frame("header", in: controller).maxY
            for id in explore.prefix(4) {
                let row = try frame(id, in: controller)
                XCTAssertEqual(row.minY, top, accuracy: 0.5, "\(label): \(id) starts where the one above ends", file: file, line: line)
                XCTAssertEqual(row.height, 64, accuracy: 0.5, "\(label): \(id) keeps its own height", file: file, line: line)
                top = row.maxY
            }
        }
        try assertStacked("after the category switch")

        // A cover over the list, then closed.
        let navigation = try XCTUnwrap(controller.navigationController)
        let cover = UIViewController()
        cover.modalPresentationStyle = .fullScreen
        navigation.present(cover, animated: true)
        try await Task.sleep(nanoseconds: 700_000_000)
        cover.dismiss(animated: true)
        try await Task.sleep(nanoseconds: 700_000_000)
        await settle(controller)
        try assertStacked("after the cover closed")
    }

    func testTabbedScrollDoesNotDoubleTheKeyboardClearance() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
        let keyboard = window.convert(CGRect(x: 0, y: window.bounds.maxY - 300, width: window.bounds.width, height: 300), to: nil)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboard),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
        ])
        await settle(controller)
        controller.insetScrollViewsForKeyboard()
        XCTAssertEqual(scroll.adjustedContentInset.bottom, 300, accuracy: 1, "automatic safe area and explicit keyboard overlap must not add up twice")
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil, userInfo: [UIResponder.keyboardAnimationDurationUserInfoKey: 0])
        await settle(controller)
        try await assertTabbedScrollReachesBottom(controller)
    }

    func testAddingAFooterRestoresTheSafeBottomWithoutReplacingTheScroll() async throws {
        let (controller, _, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        let scroll = try XCTUnwrap(find("scroll", below: controller.view))
        try await assertTabbedScrollReachesBottom(controller)
        controller.render(tabScrollRoot(footer: true))
        await settle(controller)
        XCTAssertTrue(find("scroll", below: controller.view) === scroll)
        XCTAssertEqual(try frame("footer", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 0.5)
        controller.render(tabScrollRoot())
        await settle(controller)
        XCTAssertTrue(find("scroll", below: controller.view) === scroll)
        try await assertTabbedScrollReachesBottom(controller)
    }

    func testTabbedNonScrollingAndBoundedScreensKeepTheSafeArea() async throws {
        for root in [box("root", style: ["flex": 1]), tabScrollRoot(scrollStyle: ["height": 200]),
                     tabScrollRoot(footer: true), tabScrollRoot(scrollProps: ["scrollEnabled": false]),
                     tabScrollRoot(scrollProps: ["horizontal": true])] {
            let (controller, _, window) = try await bottomLayoutScreen(root)
            XCTAssertEqual(try frame("root", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 0.5)
            window.isHidden = true
        }
    }

    func testHidingAndRestoringTheTabBarReevaluatesTheScrollBottom() async throws {
        let (controller, tabs, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        try await assertTabbedScrollReachesBottom(controller)
        tabs.tabBar.isHidden = true
        await settle(controller)
        XCTAssertEqual(try frame("scroll", in: controller).maxY, controller.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 0.5)
        tabs.tabBar.isHidden = false
        await settle(controller)
        try await assertTabbedScrollReachesBottom(controller)
    }

    func testSheetOverTabsKeepsItsOwnHomeIndicatorSafeArea() async throws {
        let (presenter, _, window) = try await bottomLayoutScreen(tabScrollRoot())
        defer { window.isHidden = true }
        let sheet = CraftNativeScreenController(config: CraftConfig())
        sheet.modalPresentationStyle = .pageSheet
        sheet.sheetPresentationController?.detents = [.medium()]
        sheet.loadViewIfNeeded()
        sheet.render(tabScrollRoot())
        await withCheckedContinuation { continuation in
            presenter.present(sheet, animated: false) { continuation.resume() }
        }
        await settle(sheet)
        XCTAssertGreaterThan(sheet.view.safeAreaInsets.bottom, 0)
        XCTAssertEqual(try frame("scroll", in: sheet).maxY, sheet.view.safeAreaLayoutGuide.layoutFrame.maxY, accuracy: 0.5)
        sheet.dismiss(animated: false)
    }
    private func stripedTabRoot(_ scrollID: String = "scroll") -> [String: Any] {
        let rows = (0..<30).map { index in
            box("stripe-\(index)", style: ["height": 120, "backgroundColor": index % 2 == 0 ? "#ff0000" : "#0000ff"])
        }
        let scroll: [String: Any] = ["id": scrollID, "type": "ScrollView", "props": ["testID": scrollID], "style": ["flex": 1], "children": rows]
        return box("root", style: ["flex": 1, "backgroundColor": "#f2f2f7"], [
            box("empty"), box("wrapper", style: ["flex": 1], [scroll, box("empty-tail")]),
        ])
    }

    private func assertContentVisibleBelowNavigation(_ window: UIWindow, navigationBottom: CGFloat) throws {
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "Live stripes behind unchanged floating chrome"
        attachment.lifetime = .keepAlways
        add(attachment)
        let cgImage = try XCTUnwrap(image.cgImage)
        var visibleRows = [Bool](repeating: false, count: cgImage.height)
        // Inspect the content outside the floating groups, including the
        // body and final display rows. The top deliberately keeps a soft
        // legibility scrim. A solid-colour scroll background
        // would mask the defect: the edge wash adopts that same colour.
        for x in [6, cgImage.width - 7] {
            let strip = try XCTUnwrap(cgImage.cropping(to: CGRect(x: x, y: 0, width: 1, height: cgImage.height)))
            var pixels = [UInt8](repeating: 0, count: cgImage.height * 4)
            try pixels.withUnsafeMutableBytes { bytes in
                let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: cgImage.height,
                                                    bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(strip, in: CGRect(x: 0, y: 0, width: 1, height: cgImage.height))
            }
            for y in 0..<cgImage.height {
                let rgb = pixels[(y * 4)..<(y * 4 + 3)].map(Int.init)
                visibleRows[y] = visibleRows[y] || (rgb.max()! - rgb.min()! > 80)
            }
        }
        let firstBodyRow = Int(ceil(navigationBottom * image.scale))
        let obscured = visibleRows.indices.filter { $0 >= firstBodyRow && !visibleRows[$0] }
        XCTAssertTrue(obscured.isEmpty, "Full-width backdrop hides \(obscured.count) content rows; first=\(String(describing: obscured.first)), last=\(String(describing: obscured.last))")
    }

    func testFloatingChromeKeepsSoftTopSeparationWithoutMovingWhenSolidIsToggled() async throws {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let animations = UIView.areAnimationsEnabled
            UIView.setAnimationsEnabled(false)
            defer { UIView.setAnimationsEnabled(animations) }
            for largeTitle in [true, false] {
                let (controller, tabs, window) = try await bottomLayoutScreen(stripedTabRoot())
                defer { window.isHidden = true }
                controller.evaluateScript("craft.navigation.setOptions({ title: 'Today', largeTitle: \(largeTitle), rightButtons: [{ id: 'plus', symbol: 'plus', variant: 'account', accessibilityLabel: 'Add' }] })")
                await settle(controller)
                let current = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
                current.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
                await settle(controller)
                let navigation = try XCTUnwrap(controller.navigationController)
                let button = try XCTUnwrap(controller.navigationItem.rightBarButtonItems?.first?.customView)
                let barFrame = navigation.navigationBar.frame
                let tabFrame = tabs.tabBar.frame
                let buttonFrame = button.convert(button.bounds, to: window)
                let viewport = current.convert(current.bounds, to: window)
                let inset = current.adjustedContentInset
                XCTAssertFalse(current.topEdgeEffect.isHidden)
                XCTAssertEqual(current.topEdgeEffect.style, .soft)
                XCTAssertTrue(current.bottomEdgeEffect.isHidden)
                XCTAssertNil(controller.navigationItem.standardAppearance, "the default keeps UIKit's appearance and a soft top scrim")
                try assertContentVisibleBelowNavigation(window, navigationBottom: navigation.navigationBar.convert(navigation.navigationBar.bounds, to: window).maxY)

                controller.evaluateScript("craft.navigation.setOptions({ navigationBarSolid: true, backgroundColor: '#f2f2f7' })")
                await settle(controller)
                XCTAssertFalse(current.topEdgeEffect.isHidden, "an explicit solid-bar request remains supported")
                XCTAssertEqual(current.topEdgeEffect.style, .hard)
                XCTAssertTrue(current.bottomEdgeEffect.isHidden)
                XCTAssertNotNil(controller.navigationItem.standardAppearance)
                controller.evaluateScript("craft.navigation.setOptions({ navigationBarSolid: false })")
                await settle(controller)
                XCTAssertFalse(current.topEdgeEffect.isHidden)
                XCTAssertEqual(current.topEdgeEffect.style, .soft)
                XCTAssertEqual(navigation.navigationBar.frame, barFrame)
                XCTAssertEqual(tabs.tabBar.frame, tabFrame)
                XCTAssertEqual(button.convert(button.bounds, to: window), buttonFrame)
                XCTAssertEqual(current.convert(current.bounds, to: window), viewport)
                XCTAssertEqual(current.adjustedContentInset, inset)
                try assertContentVisibleBelowNavigation(window, navigationBottom: navigation.navigationBar.convert(navigation.navigationBar.bounds, to: window).maxY)
            }
        }
        #endif
    }

    func testFloatingScrollEdgeEffectsResetWhenTheTabBarOrPrimaryScrollerChanges() async throws {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let (controller, tabs, window) = try await bottomLayoutScreen(stripedTabRoot())
            defer { window.isHidden = true }
            controller.evaluateScript("craft.navigation.setOptions({ title: 'Today', largeTitle: true })")
            await settle(controller)
            let original = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
            XCTAssertFalse(original.topEdgeEffect.isHidden)
            XCTAssertEqual(original.topEdgeEffect.style, .soft)
            XCTAssertTrue(original.bottomEdgeEffect.isHidden)
            tabs.tabBar.isHidden = true
            await settle(controller)
            XCTAssertFalse(original.bottomEdgeEffect.isHidden)
            tabs.tabBar.isHidden = false
            controller.render(stripedTabRoot("replacement"))
            await settle(controller)
            let replacement = try XCTUnwrap(find("replacement", below: controller.view) as? UIScrollView)
            XCTAssertFalse(original.topEdgeEffect.isHidden)
            XCTAssertEqual(original.topEdgeEffect.style, .automatic)
            XCTAssertFalse(original.bottomEdgeEffect.isHidden)
            XCTAssertFalse(replacement.topEdgeEffect.isHidden)
            XCTAssertEqual(replacement.topEdgeEffect.style, .soft)
            XCTAssertTrue(replacement.bottomEdgeEffect.isHidden)
        }
        #endif
    }

    func testSoftTopSeparationWithoutTabsSurvivesAppearanceAndLayoutChanges() async throws {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let (controller, _, window) = try await bottomLayoutScreen(stripedTabRoot(), tabbed: false)
            defer { window.isHidden = true }
            controller.evaluateScript("craft.navigation.setOptions({ title: 'Today', largeTitle: false, backgroundColor: '#112233' })")
            for appearance in [UIUserInterfaceStyle.light, .dark] {
                window.overrideUserInterfaceStyle = appearance
                await settle(controller)
                let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
                XCTAssertFalse(scroll.topEdgeEffect.isHidden)
                XCTAssertEqual(scroll.topEdgeEffect.style, .soft)
                XCTAssertFalse(scroll.bottomEdgeEffect.isHidden, "without a floating tab pill, UIKit owns the bottom effect")
                XCTAssertNil(controller.navigationItem.standardAppearance)
            }
            // A real fixed header restores the default effect on the same
            // scroller; returning to a leading scroller reapplies soft style.
            var root = stripedTabRoot()
            var children = try XCTUnwrap(root["children"] as? [[String: Any]])
            children.insert(box("header", style: ["height": 44]), at: 0)
            root["children"] = children
            controller.render(root)
            await settle(controller)
            let scroll = try XCTUnwrap(find("scroll", below: controller.view) as? UIScrollView)
            XCTAssertFalse(scroll.topEdgeEffect.isHidden)
            XCTAssertEqual(scroll.topEdgeEffect.style, .automatic)
            controller.render(stripedTabRoot())
            await settle(controller)
            XCTAssertTrue(find("scroll", below: controller.view) === scroll)
            XCTAssertEqual(scroll.topEdgeEffect.style, .soft)
        }
        #endif
    }

    func testKeyedFlatListClosesUpWithoutAGapWhenMiddleRowsAreRemovedOrInserted() async throws {
        func headerRow(_ id: String, _ title: String) -> [String: Any] {
            [
                "id": id,
                "type": "View",
                "style": ["paddingHorizontal": 16, "paddingTop": 10, "paddingBottom": 6],
                "children": [[
                    "id": "\(id)-label",
                    "type": "Text",
                    "props": ["testID": "\(id)-label"],
                    "style": ["fontSize": 13, "fontWeight": "600"],
                    "children": [title],
                ]],
            ]
        }

        func sessionRow(_ id: String, _ title: String, _ meta: String) -> [String: Any] {
            [
                "id": id,
                "type": "View",
                "style": [
                    "marginHorizontal": 16,
                    "marginBottom": 10,
                    "padding": 14,
                    "gap": 6,
                    "borderRadius": 12,
                    "backgroundColor": "#1c1c1e",
                ],
                "children": [
                    [
                        "id": "\(id)-title",
                        "type": "Text",
                        "props": ["testID": "\(id)-title"],
                        "style": ["fontSize": 17, "fontWeight": "600"],
                        "children": [title],
                    ],
                    [
                        "id": "\(id)-meta",
                        "type": "Text",
                        "props": ["testID": "\(id)-meta"],
                        "style": ["fontSize": 14],
                        "children": [meta],
                    ],
                ],
            ]
        }

        func scheduleDocument(_ listChildren: [[String: Any]]) -> [String: Any] {
            box("root", style: ["flex": 1], [[
                "id": "n160",
                "type": "FlatList",
                "props": ["testID": "workout-schedule-list"],
                "style": ["flex": 1],
                "children": listChildren,
            ]])
        }

        func assertContiguousRows(
            in controller: CraftNativeScreenController,
            expectedCount: Int,
            label: String,
            file: StaticString = #filePath,
            line: UInt = #line
        ) throws {
            let list = try XCTUnwrap(find("workout-schedule-list", below: controller.view) as? CraftNativeFlatList, file: file, line: line)
            list.layoutIfNeeded()
            let ordered = list.indexPathsForVisibleItems
                .sorted { $0.item < $1.item }
                .compactMap { path -> (IndexPath, UICollectionViewCell)? in
                    list.cellForItem(at: path).map { (path, $0) }
                }
            let summary = ordered.map { path, cell -> String in
                let row = cell.contentView.subviews.first
                let rowFrame = row.map { $0.convert($0.bounds, to: list) } ?? .zero
                return "#\(path.item) cell=\(NSCoder.string(for: cell.frame)) subviews=\(cell.contentView.subviews.count) row=\(NSCoder.string(for: rowFrame))"
            }.joined(separator: " | ")

            XCTAssertTrue(list.visibleRowsShowTheirViews, "\(label): blank visible cell (\(summary))", file: file, line: line)
            XCTAssertEqual(ordered.count, expectedCount, "\(label): visible cell count (\(summary))", file: file, line: line)

            for (index, entry) in ordered.enumerated() {
                let (path, cell) = entry
                let row = try XCTUnwrap(cell.contentView.subviews.first, "\(label): cell #\(path.item) has no hosted row view (\(summary))", file: file, line: line)
                XCTAssertFalse(row.isHidden, "\(label): row #\(path.item) is hidden", file: file, line: line)
                let margins = row.craftLayoutMargins
                let expectedRowFrame = cell.frame.inset(by: margins)
                let actualRowFrame = row.convert(row.bounds, to: list)
                XCTAssertEqual(actualRowFrame.minX, expectedRowFrame.minX, accuracy: 0.5, "\(label): row #\(path.item) minX (\(summary))", file: file, line: line)
                XCTAssertEqual(actualRowFrame.minY, expectedRowFrame.minY, accuracy: 0.5, "\(label): row #\(path.item) minY (\(summary))", file: file, line: line)
                XCTAssertEqual(actualRowFrame.width, expectedRowFrame.width, accuracy: 0.5, "\(label): row #\(path.item) width (\(summary))", file: file, line: line)
                XCTAssertEqual(actualRowFrame.height, expectedRowFrame.height, accuracy: 0.5, "\(label): row #\(path.item) height (\(summary))", file: file, line: line)

                let measured = CraftNativeFlexLayout.measure(
                    row,
                    width: expectedRowFrame.width,
                    height: nil,
                    maxWidth: expectedRowFrame.width,
                    maxHeight: CraftNativeFlexLayout.unbounded
                )
                let expectedCellHeight = ceil(measured.height + margins.top + margins.bottom)
                XCTAssertEqual(cell.frame.height, expectedCellHeight, accuracy: 1.0, "\(label): cell #\(path.item) kept stale height (\(summary))", file: file, line: line)

                if index > 0 {
                    let previous = ordered[index - 1].1
                    XCTAssertEqual(
                        cell.frame.minY,
                        previous.frame.maxY,
                        accuracy: 0.5,
                        "\(label): vertical gap between #\(index - 1) and #\(path.item) (\(summary))",
                        file: file,
                        line: line
                    )
                }
            }
        }

        // Batch 1: remove middle header n186 while shifting n190 -> 5 and n201 -> 6.
        let batch1Initial = scheduleDocument([
            headerRow("n161", "Week 49"),
            headerRow("n162", "4 planned sessions"),
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            headerRow("n186", "Tomorrow"),
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ])
        let (controller, _, window) = try await bottomLayoutScreen(batch1Initial)
        defer { window.isHidden = true }
        try assertContiguousRows(in: controller, expectedCount: 8, label: "batch1-initial")

        try controller.applyMutation([
            "version": 1,
            "batchId": "remove-tomorrow-header",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "moveChild", "parentId": "n160", "childId": "n190", "index": 5],
                ["op": "moveChild", "parentId": "n160", "childId": "n201", "index": 6],
                ["op": "removeNode", "id": "n186"],
            ],
        ])
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "batch1-after-remove")

        // Navigating away and back (and re-rendering identical rows) must stay contiguous.
        let navForRevisit = try XCTUnwrap(controller.navigationController)
        navForRevisit.pushViewController(UIViewController(), animated: false)
        navForRevisit.view.layoutIfNeeded()
        navForRevisit.popViewController(animated: false)
        navForRevisit.view.layoutIfNeeded()
        if let committed = try? JSONSerialization.data(withJSONObject: scheduleDocument([
            headerRow("n161", "Week 49"),
            headerRow("n162", "4 planned sessions"),
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ])), let identical = try? JSONSerialization.jsonObject(with: committed) as? [String: Any] {
            controller.render(identical)
        }
        try await Task.sleep(nanoseconds: 60_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "batch1-after-revisit")

        // Batch 2: rows [leading0, leading1, Today, 6671, 6672, 6674], then insertChild n200 at index 5.
        let batch2Initial = scheduleDocument([
            headerRow("n161", "Week 49"),
            headerRow("n162", "4 planned sessions"),
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            sessionRow("n195", "Session 6674", "20 min · Cooldown walk"),
        ])
        controller.render(batch2Initial)
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 6, label: "batch2-initial")

        try controller.applyMutation([
            "version": 1,
            "batchId": "insert-middle-session",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                [
                    "op": "createNode",
                    "id": "n200",
                    "node": [
                        "type": "View",
                        "style": [
                            "marginHorizontal": 16,
                            "marginBottom": 10,
                            "padding": 14,
                            "gap": 6,
                            "borderRadius": 12,
                            "backgroundColor": "#1c1c1e",
                        ],
                    ],
                ],
                [
                    "op": "createNode",
                    "id": "n200-title",
                    "node": [
                        "type": "Text",
                        "props": ["testID": "n200-title"],
                        "style": ["fontSize": 17, "fontWeight": "600"],
                        "children": ["Session n200"],
                    ],
                ],
                [
                    "op": "createNode",
                    "id": "n200-meta",
                    "node": [
                        "type": "Text",
                        "props": ["testID": "n200-meta"],
                        "style": ["fontSize": 14],
                        "children": ["60 min · Threshold intervals"],
                    ],
                ],
                ["op": "insertChild", "parentId": "n200", "childId": "n200-title", "index": 0],
                ["op": "insertChild", "parentId": "n200", "childId": "n200-meta", "index": 1],
                ["op": "insertChild", "parentId": "n160", "childId": "n200", "index": 5],
            ],
        ])
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "batch2-after-insert")

        // Scenario OffWindow-1: Batch 1 arrives while a detail screen is pushed
        // over the Workouts tab (list.window == nil), then user pops back.
        controller.render(batch1Initial)
        await settle(controller)
        let navigation = try XCTUnwrap(controller.navigationController)
        let detail = UIViewController()
        navigation.pushViewController(detail, animated: false)
        navigation.view.layoutIfNeeded()
        let offWindowList = try XCTUnwrap(find("workout-schedule-list", below: controller.view) as? CraftNativeFlatList)
        XCTAssertNil(offWindowList.window)

        try controller.applyMutation([
            "version": 1,
            "batchId": "offwindow-remove-tomorrow-header",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "moveChild", "parentId": "n160", "childId": "n190", "index": 5],
                ["op": "moveChild", "parentId": "n160", "childId": "n201", "index": 6],
                ["op": "removeNode", "id": "n186"],
            ],
        ])
        try await Task.sleep(nanoseconds: 60_000_000)
        navigation.popViewController(animated: false)
        navigation.view.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 60_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "offwindow-batch1-after-pop")

        // Scenario OffWindow-2: Batch 2 (insertChild n200 at index 5) arrives while
        // detail screen is pushed (list.window == nil), then user pops back.
        controller.render(batch2Initial)
        await settle(controller)
        navigation.pushViewController(UIViewController(), animated: false)
        navigation.view.layoutIfNeeded()
        XCTAssertNil(offWindowList.window)

        try controller.applyMutation([
            "version": 1,
            "batchId": "offwindow-insert-middle-session",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                [
                    "op": "createNode",
                    "id": "n200",
                    "node": [
                        "type": "View",
                        "style": [
                            "marginHorizontal": 16,
                            "marginBottom": 10,
                            "padding": 14,
                            "gap": 6,
                            "borderRadius": 12,
                            "backgroundColor": "#1c1c1e",
                        ],
                    ],
                ],
                [
                    "op": "createNode",
                    "id": "n200-title",
                    "node": [
                        "type": "Text",
                        "props": ["testID": "n200-title"],
                        "style": ["fontSize": 17, "fontWeight": "600"],
                        "children": ["Session n200"],
                    ],
                ],
                [
                    "op": "createNode",
                    "id": "n200-meta",
                    "node": [
                        "type": "Text",
                        "props": ["testID": "n200-meta"],
                        "style": ["fontSize": 14],
                        "children": ["60 min · Threshold intervals"],
                    ],
                ],
                ["op": "insertChild", "parentId": "n200", "childId": "n200-title", "index": 0],
                ["op": "insertChild", "parentId": "n200", "childId": "n200-meta", "index": 1],
                ["op": "insertChild", "parentId": "n160", "childId": "n200", "index": 5],
            ],
        ])
        try await Task.sleep(nanoseconds: 60_000_000)
        navigation.popViewController(animated: false)
        navigation.view.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 60_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "offwindow-batch2-after-pop")

        // Scenario ReconfigureOnly: in-place updateNode shrinks a middle row's height
        // without changing the row count (pure reconfigureItems).
        controller.render(scheduleDocument([
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core\nLine 2\nLine 3\nLine 4"),
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ]))
        await settle(controller)
        try controller.applyMutation([
            "version": 1,
            "batchId": "shrink-middle-row-only",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "updateNode", "id": "n176-meta", "patch": ["children": ["30 min"]]],
                ["op": "updateNode", "id": "n176", "patch": ["style": ["padding": 6, "marginBottom": 2]]],
            ],
        ])
        try await Task.sleep(nanoseconds: 80_000_000)
        try assertContiguousRows(in: controller, expectedCount: 5, label: "reconfigure-only-shrink")

        // Scenario TwoPhaseInsert: n200 inserted empty in batch 1, populated in batch 2 while snapshot is applying.
        controller.render(batch2Initial)
        await settle(controller)
        try controller.applyMutation([
            "version": 1,
            "batchId": "insert-empty-n200",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                [
                    "op": "createNode",
                    "id": "n200",
                    "node": [
                        "type": "View",
                        "style": [
                            "marginHorizontal": 16,
                            "marginBottom": 10,
                            "padding": 14,
                            "gap": 6,
                            "borderRadius": 12,
                            "backgroundColor": "#1c1c1e",
                        ],
                    ],
                ],
                ["op": "insertChild", "parentId": "n160", "childId": "n200", "index": 5],
            ],
        ])
        try controller.applyMutation([
            "version": 1,
            "batchId": "populate-n200",
            "baseRevision": 1,
            "revision": 2,
            "operations": [
                [
                    "op": "createNode",
                    "id": "n200-title",
                    "node": [
                        "type": "Text",
                        "props": ["testID": "n200-title"],
                        "style": ["fontSize": 17, "fontWeight": "600"],
                        "children": ["Session n200"],
                    ],
                ],
                ["op": "insertChild", "parentId": "n200", "childId": "n200-title", "index": 0],
            ],
        ])
        try await Task.sleep(nanoseconds: 100_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "two-phase-insert")

        // Scenario A: in-place updateNode shrinks or grows a middle row's height
        // (e.g. unkeyed :for where node n176 shrinks from a 2-line session card to a
        // compact section header, or n186 grows from a header to a 3-line card) in the
        // same MUTATE batch as moveChild / removeNode / insertChild.
        let shrinkGrowInitial = scheduleDocument([
            headerRow("n161", "Week 49"),
            headerRow("n162", "4 planned sessions"),
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core\nExtra notes line 1\nExtra notes line 2"),
            headerRow("n186", "Tomorrow"),
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ])
        controller.render(shrinkGrowInitial)
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 8, label: "scenarioA-initial")

        try controller.applyMutation([
            "version": 1,
            "batchId": "shrink-and-remove-middle",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "updateNode", "id": "n176-meta", "patch": ["children": ["30 min"]]],
                ["op": "updateNode", "id": "n176", "patch": ["style": ["marginBottom": 0, "padding": 8]]],
                ["op": "updateNode", "id": "n190-meta", "patch": ["children": ["60 min · Threshold intervals\nWarmup 15m\nMain 6x1km\nCooldown 10m"]]],
                ["op": "moveChild", "parentId": "n160", "childId": "n190", "index": 5],
                ["op": "moveChild", "parentId": "n160", "childId": "n201", "index": 6],
                ["op": "removeNode", "id": "n186"],
            ],
        ])
        // Wait via real RunLoop without forcing controller.view.setNeedsLayout() 4 times.
        try await Task.sleep(nanoseconds: 80_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "scenarioA-after-shrink-and-remove")

        // Scenario B: non-scrolling FlatList (scrollEnabled: false) inside a ScrollView
        // removing and inserting a middle row without manual settle() layout forcing.
        func embeddedScheduleDocument(_ listChildren: [[String: Any]]) -> [String: Any] {
            box("root", style: ["flex": 1], [[
                "id": "outer-scroll",
                "type": "ScrollView",
                "props": ["testID": "outer-scroll"],
                "style": ["flex": 1],
                "children": [[
                    "id": "n160-embedded",
                    "type": "FlatList",
                    "props": ["testID": "workout-schedule-list", "scrollEnabled": false],
                    "children": listChildren,
                ]],
            ]])
        }
        controller.render(embeddedScheduleDocument([
            headerRow("n161", "Week 49"),
            headerRow("n162", "4 planned sessions"),
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            headerRow("n186", "Tomorrow"),
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ]))
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 8, label: "scenarioB-embedded-initial")

        try controller.applyMutation([
            "version": 1,
            "batchId": "embedded-remove-middle",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "moveChild", "parentId": "n160-embedded", "childId": "n190", "index": 5],
                ["op": "moveChild", "parentId": "n160-embedded", "childId": "n201", "index": 6],
                ["op": "removeNode", "id": "n186"],
            ],
        ])
        try await Task.sleep(nanoseconds: 80_000_000)
        try assertContiguousRows(in: controller, expectedCount: 7, label: "scenarioB-embedded-after-remove")

        // Scenario C: conditional display:none row inside FlatList must take zero space
        // (matching Android View.GONE), and toggling display back to flex restores it cleanly.
        controller.render(scheduleDocument([
            headerRow("n163", "Today"),
            sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
            sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            [
                "id": "n186",
                "type": "View",
                "style": ["display": "none", "padding": 14],
                "children": [[
                    "id": "n186-label",
                    "type": "Text",
                    "children": ["Tomorrow"],
                ]],
            ],
            sessionRow("n190", "Session n190", "60 min · Threshold intervals"),
            sessionRow("n201", "Session n201", "20 min · Cooldown walk"),
        ]))
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 5, label: "scenarioC-display-none-middle-row")

        try controller.applyMutation([
            "version": 1,
            "batchId": "reveal-hidden-middle-row",
            "baseRevision": 0,
            "revision": 1,
            "operations": [
                ["op": "updateNode", "id": "n186", "patch": ["style": ["display": "flex"]]],
            ],
        ])
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 6, label: "scenarioC-revealed-middle-row")

        try controller.applyMutation([
            "version": 1,
            "batchId": "hide-middle-row-again",
            "baseRevision": 1,
            "revision": 2,
            "operations": [
                ["op": "updateNode", "id": "n186", "patch": ["style": ["display": "none"]]],
            ],
        ])
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 5, label: "scenarioC-hidden-middle-row-again")

        // Scenario D: reparenting a keyed FlatList out of a detached wrapper must not
        // tear down its hosted cell views when the old wrapper's handlers are forgotten.
        controller.render(box("root", style: ["flex": 1], [
            box("removable-wrapper", style: ["flex": 1], [[
                "id": "n160-reparent",
                "type": "FlatList",
                "props": ["testID": "workout-schedule-list"],
                "style": ["flex": 1],
                "children": [
                    headerRow("n163", "Today"),
                    sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
                    sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
                ],
            ]]),
        ]))
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 3, label: "scenarioD-before-reparent")

        controller.render(box("root", style: ["flex": 1], [[
            "id": "n160-reparent",
            "type": "FlatList",
            "props": ["testID": "workout-schedule-list"],
            "style": ["flex": 1],
            "children": [
                headerRow("n163", "Today"),
                sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
                sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            ],
        ]]))
        await settle(controller)
        try assertContiguousRows(in: controller, expectedCount: 3, label: "scenarioD-after-reparent")

        // Scenario E: if a row's single hosted UIView moves out of its visible cell
        // (e.g. to a second cell UIKit prepared), navigating away and back with an
        // identical render must reclaim the view instead of leaving a 1-row blank gap.
        let finalDoc = box("root", style: ["flex": 1], [[
            "id": "n160-reparent",
            "type": "FlatList",
            "props": ["testID": "workout-schedule-list"],
            "style": ["flex": 1],
            "children": [
                headerRow("n163", "Today"),
                sessionRow("n166", "Session 6671", "45 min · Easy aerobic run"),
                sessionRow("n176", "Session 6672", "30 min · Mobility & core"),
            ],
        ]])
        let reparentedList = try XCTUnwrap(find("workout-schedule-list", below: controller.view) as? CraftNativeFlatList)
        let middleSession = try XCTUnwrap(find("n166-title", below: reparentedList))
        var stolenRow: UIView? = middleSession
        while let parent = stolenRow?.superview, !(parent.superview is UICollectionViewCell) {
            stolenRow = parent
        }
        let dummyHost = UIView()
        if let stolenRow { dummyHost.addSubview(stolenRow) }
        XCTAssertFalse(reparentedList.visibleRowsShowTheirViews)

        navForRevisit.pushViewController(UIViewController(), animated: false)
        navForRevisit.view.layoutIfNeeded()
        navForRevisit.popViewController(animated: false)
        navForRevisit.view.layoutIfNeeded()
        controller.render(finalDoc)
        try await Task.sleep(nanoseconds: 60_000_000)
        try assertContiguousRows(in: controller, expectedCount: 3, label: "scenarioE-reclaim-on-identical-revisit")
    }
}
