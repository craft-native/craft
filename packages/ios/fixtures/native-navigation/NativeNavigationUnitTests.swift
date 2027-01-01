import Combine
import Security
import SwiftUI
import UIKit
import WebKit
import XCTest
@testable import NativeNavigation

private final class MovingScrollView: UIScrollView {
    var moving = false
    override var isDecelerating: Bool { moving }
}

/// Drive the real UIKit gesture target and inspect the hosted native stacks,
/// including frames while the finger is down. UI tests cover touch routing.
@MainActor
final class NativeNavigationUnitTests: XCTestCase {
    func testTabPreparationWaitsForNestedScrollDeceleration() {
        let root = UIView()
        let container = UIView()
        let scroll = MovingScrollView()
        root.addSubview(container)
        container.addSubview(scroll)
        XCTAssertFalse(craftHybridHasActiveScroll(in: root))
        scroll.moving = true
        XCTAssertTrue(craftHybridHasActiveScroll(in: root))
        scroll.moving = false
        XCTAssertFalse(craftHybridHasActiveScroll(in: root))
    }

    @available(iOS 16.1, *)
    func testActivityTransitionsCatchUpWithoutThePlayerAndStopAtCompletion() {
        var state = CraftActivityAttributes.ContentState(status: "Training", distanceMeters: 0, durationSeconds: 0, progress: 0)
        state.detail = "Leg cradles"
        var timeline = CraftActivityTimeline(pending: [
            .init(at: 1000, detail: "Lunges", duration: 20),
            .init(at: 21000, detail: "Squats", duration: 30),
            .init(at: 51000, detail: "Complete", duration: 0),
        ])
        timeline.advance(&state, to: 25000)
        XCTAssertEqual(state.detail, "Squats")
        XCTAssertEqual(state.timerEndsAt, 51000)
        XCTAssertEqual(state.remainingSeconds, 26)
        XCTAssertEqual(timeline.pending.count, 1)
        timeline.advance(&state, to: 60000)
        XCTAssertEqual(state.detail, "Complete")
        XCTAssertEqual(state.paused, true)
        XCTAssertEqual(state.remainingSeconds, 0)
        XCTAssertTrue(timeline.pending.isEmpty)
    }

    @available(iOS 16.1, *)
    func testLongActivityPlanNeverGrowsTheLockScreenPayload() throws {
        var state = CraftActivityAttributes.ContentState(status: "Training", distanceMeters: 0, durationSeconds: 0, progress: 0)
        var timeline = CraftActivityTimeline(pending: (1...100).map {
            .init(at: Double($0 * 30000), detail: "Exercise \($0)", duration: 30)
        })
        timeline.advance(&state, to: 1805000)
        XCTAssertEqual(state.detail, "Exercise 60")
        XCTAssertEqual(state.timerEndsAt, 1830000)
        XCTAssertEqual(timeline.pending.count, 40)
        let payload = try JSONEncoder().encode(state)
        XCTAssertLessThan(payload.count, 1024)
        XCTAssertFalse(String(data: payload, encoding: .utf8)!.contains("Exercise 61"))
    }

    private final class Pan: UIPanGestureRecognizer {
        var phase: UIGestureRecognizer.State = .changed
        var distance: CGFloat = 0
        var speed: CGFloat = 0
        override var state: UIGestureRecognizer.State {
            get { phase }
            set { phase = newValue }
        }
        override func translation(in view: UIView?) -> CGPoint { CGPoint(x: distance, y: 0) }
        override func velocity(in view: UIView?) -> CGPoint { CGPoint(x: speed, y: 0) }
    }

    @MainActor
    private final class DisplayWait: NSObject {
        private let ready: () -> Bool
        private let finished: XCTestExpectation
        private var link: CADisplayLink?
        init(ready: @escaping () -> Bool, finished: XCTestExpectation) {
            self.ready = ready
            self.finished = finished
            super.init()
        }
        func start() {
            link = CADisplayLink(target: self, selector: #selector(frame))
            link?.add(to: .main, forMode: .common)
        }
        @objc private func frame() {
            if ready() { stop(); finished.fulfill() }
        }
        func stop() { link?.invalidate(); link = nil }
    }

    private var shell: CraftHybridController!
    private var window: UIWindow!
    private var previous: CraftHybridController?
    private var previousWindow: UIWindow?
    private var selection: String?
    private let pan = Pan()

    override func setUp() async throws {
        try await super.setUp()
        await displayWait("native host window connected") {
            CraftHybrid.shared.controller?.viewIfLoaded?.window?.windowScene != nil
        }
        previous = CraftHybrid.shared.controller
        previousWindow = previous?.view.window
        selection = CraftChrome.shared.selected
        CraftChrome.shared.selected = "/"
        // A screen going away leaves its accessory drawn for the next one to
        // decide (0.0.263), so a test starts from no accessory rather than
        // the last test's.
        CraftChrome.shared.updateTabAccessory(nil)
        CraftChrome.shared.setHiddenByScreen(false)
        shell = CraftHybridController(config: CraftHybrid.shared.config)
        let scene = previousWindow?.windowScene
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        if let scene {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = shell
        window.makeKeyAndVisible()
        XCTAssertNotNil(window.windowScene, "hosted UIKit tests need a connected scene")
        shell.view.frame = window.bounds
        shell.view.layoutIfNeeded()
        // A connected shell can still be waiting for its background script's
        // first render. Tests must not read an empty screen or have that render
        // replace a manually supplied inset/hero fixture after the test starts.
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        _ = try await waitForNativeView("native-root-scroll", in: home.view)
        await renderFrames()
    }

    override func tearDown() {
        if let shell { _ = shell.tabTapped("/", reselect: false) }
        window?.isHidden = true
        window?.rootViewController = nil
        shell = nil
        window = nil
        CraftHybrid.shared.controller = previous
        CraftChrome.shared.selected = selection
        CraftChrome.shared.updateTabAccessory(nil)
        previous = nil
        previousWindow?.makeKeyAndVisible()
        previousWindow = nil
        super.tearDown()
    }

    func testAccessorySelectionTracksDestinationWithoutSelectingAnOwningTab() {
        let chrome = CraftChrome.shared
        chrome.selected = "/"
        chrome.updateTabAccessory(["path": "/messages", "title": "Messages", "symbol": "bubble.left"])
        defer { chrome.visiblePath = nil; chrome.updateTabAccessory(nil) }
        chrome.visiblePath = "/messages"
        XCTAssertTrue(chrome.accessorySelected)
        XCTAssertNil(chrome.highlightedTab)
        XCTAssertEqual(chrome.selected, "/", "the underlying stack remains available for Back")
        chrome.visiblePath = "/messages/42"
        XCTAssertTrue(chrome.accessorySelected)
        chrome.visiblePath = "/messages-other"
        XCTAssertFalse(chrome.accessorySelected)
        XCTAssertEqual(chrome.highlightedTab, "/")
        chrome.visiblePath = "/"
        XCTAssertFalse(chrome.accessorySelected)
    }

    func testAccessoryMenuChoicesCarryTheirLabelBadgeAndPresentation() {
        let raw: [[String: Any]] = [
            ["path": "/m/messages", "title": "Chat", "symbol": "message", "accessibilityLabel": "Chat, 2 ungelesen", "badge": "2", "presentation": "cover"],
            ["path": "//elsewhere", "title": "Protocol-relative"],
            ["path": "/untitled", "title": ""],
            ["path": "/long", "title": "Long badge", "badge": "123456789", "presentation": "sheet"],
        ] + (0..<20).map { ["path": "/n\($0)", "title": "N\($0)"] }
        let items = CraftChrome.tabMenu(raw)
        // Twelve offered, two of them refused.
        XCTAssertEqual(items.count, 10)
        XCTAssertEqual(items[0], CraftChrome.TabMenuItem(id: "/m/messages", title: "Chat", symbol: "message",
            accessibilityLabel: "Chat, 2 ungelesen", badge: "2", presentation: "cover"))
        XCTAssertEqual(items[1].badge, "12345678")
        XCTAssertNil(items[1].presentation, "only cover is a presentation")
        XCTAssertEqual(items[1].symbol, "circle")
    }

    /// The button the shell draws for the primary action, in its floating
    /// form or the system shelf's.
    private func accessoryButtons() -> [UIButton] {
        func find(_ view: UIView) -> [UIButton] {
            let own = (view as? UIButton).flatMap { $0.accessibilityIdentifier == "craft-tab-accessory" ? [$0] : nil } ?? []
            return own + view.subviews.flatMap(find)
        }
        return find(shell.view)
    }

    /// Until the bar's frame and its beside action have finished moving.
    /// Their own layers only: iOS 26 keeps the glass under them animating.
    private func besideSettled() async {
        await displayWait("the bar and its beside action stop moving", diagnostic: { [self] in
            "bar=\(shell.tabBar.layer.animationKeys() ?? []) buttons=\(accessoryButtons().map { $0.layer.animationKeys() ?? [] })"
        }) { [self] in
            (shell.tabBar.layer.animationKeys() ?? []).isEmpty
                && accessoryButtons().allSatisfy { ($0.layer.animationKeys() ?? []).isEmpty }
        }
    }

    func testPrimaryAccessoryWithAMenuOpensItInsteadOfItsPath() async throws {
        let chrome = CraftChrome.shared
        chrome.updateTabAccessory(["path": "/m/add", "title": "Hinzufügen", "symbol": "plus", "badge": "2",
            "accessibilityLabel": "Hinzufügen", "iconOnly": true,
            "menu": [
                ["path": "/m/workouts/library?create=1", "title": "Workout schreiben", "symbol": "square.and.pencil"],
                ["path": "/m/messages", "title": "Chat", "symbol": "message", "accessibilityLabel": "Chat, 2 ungelesen", "badge": "2", "presentation": "cover"],
            ]], owner: shell)
        // Owned: a screen that draws without asking for one clears an
        // accessory nobody owns (clearUnclaimedTabAccessory).
        defer { chrome.updateTabAccessory(nil) }
        XCTAssertEqual(chrome.tabAccessory?.menu.map(\.id), ["/m/workouts/library?create=1", "/m/messages"])
        await displayWait("the primary action carries its menu", diagnostic: {
            func ids(_ view: UIView) -> [String] { ((view as? UIButton).map { ["\($0.accessibilityIdentifier ?? "?") menu=\($0.menu != nil) hidden=\($0.isHidden)"] } ?? []) + view.subviews.flatMap(ids) }
            return "model=\(chrome.tabAccessory?.id ?? "nil") menu=\(chrome.tabAccessory?.menu.count ?? -1) tabBarVisible=\(chrome.tabBarVisible) tabs=\(chrome.tabs.count) buttons=\(ids(self.shell.view).filter { $0.hasPrefix("craft-tab") })"
        }) { self.accessoryButtons().contains { $0.menu != nil } }
        let button = try XCTUnwrap(accessoryButtons().first { $0.menu != nil })
        XCTAssertTrue(button.showsMenuAsPrimaryAction, "a tap opens the menu rather than the path")
        XCTAssertEqual(button.accessibilityLabel, "Hinzufügen")
        XCTAssertEqual(button.accessibilityValue, "2", "VoiceOver reads the unread count on the button")
        let actions = (button.menu?.children ?? []).compactMap { $0 as? UIAction }
        XCTAssertEqual(actions.map(\.title), ["Workout schreiben", "Chat"])
        // VoiceOver reads "Chat, 2": the title, then the subtitle. UIAction
        // keeps no accessibility label, so the choice's own goes unused here.
        XCTAssertEqual(actions.last?.subtitle, "2")

        chrome.updateTabAccessory(["path": "/m/add", "title": "Hinzufügen", "symbol": "plus", "iconOnly": true], owner: shell)
        await displayWait("the menu goes with the menu key") { self.accessoryButtons().allSatisfy { $0.menu == nil } }
        XCTAssertTrue(accessoryButtons().allSatisfy { !$0.showsMenuAsPrimaryAction })

        // A label that already says the count reads it once: "" reads no
        // value, and a value of its own replaces the badge.
        chrome.updateTabAccessory(["path": "/m/add", "title": "Hinzufügen", "symbol": "plus", "iconOnly": true, "badge": "3",
            "accessibilityLabel": "Hinzufügen, 3 ungelesene Nachrichten", "accessibilityValue": ""], owner: shell)
        await displayWait("the label carries the count") { self.accessoryButtons().first?.accessibilityLabel == "Hinzufügen, 3 ungelesene Nachrichten" }
        XCTAssertNil(accessoryButtons().first?.accessibilityValue, "an empty value reads nothing after the label")
        chrome.updateTabAccessory(["path": "/m/add", "title": "Hinzufügen", "symbol": "plus", "iconOnly": true, "badge": "3",
            "accessibilityLabel": "Hinzufügen", "accessibilityValue": "3 neu"], owner: shell)
        await displayWait("its own value replaces the badge") { self.accessoryButtons().first?.accessibilityValue == "3 neu" }
    }

    /// lastsoulultra#45: with no floating actions over a screen (a pushed one
    /// hides them), a scroller UIKit's automatic inset does not reach (it sits
    /// in a wrapper with empty siblings after it) still clears the visible
    /// tab bar; one the automatic inset does reach gets nothing more.
    func testAScrollerTheAutomaticInsetMissesStillClearsTheTabBar() async throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        CraftChrome.shared.updateTabAccessory(nil)
        home.render(["id": "root", "type": "View", "style": ["flex": 1], "children": [
            ["id": "wrapper", "type": "View", "style": ["flex": 1], "children": [
                ["id": "missed", "type": "ScrollView", "props": ["testID": "missed-scroll"], "style": ["flex": 1],
                 "children": (0..<40).map { ["type": "Text", "children": ["Card \($0)"]] }],
            ]],
            ["id": "empty-after", "type": "View", "style": ["height": 0]],
            ["id": "pill", "type": "View", "style": ["position": "absolute", "bottom": 0, "width": 0, "height": 0]],
        ]])
        func scroll(_ id: String) -> UIScrollView? {
            func find(_ view: UIView) -> UIScrollView? {
                if view.accessibilityIdentifier == id, let scroll = view as? UIScrollView { return scroll }
                return view.subviews.lazy.compactMap(find).first
            }
            return find(home.view)
        }
        let missed = try XCTUnwrap(scroll("missed-scroll"))
        let bar = shell.tabBar
        await displayWait("the scroller clears the tab bar", diagnostic: {
            "inset=\(missed.contentInset.bottom) adjusted=\(missed.adjustedContentInset.bottom) behavior=\(missed.contentInsetAdjustmentBehavior.rawValue)"
        }) {
            guard let window = missed.window else { return false }
            let end = missed.convert(missed.bounds, to: window).maxY
            let under = end - bar.convert(bar.bounds, to: window).minY
            let automatic = missed.adjustedContentInset.bottom - missed.contentInset.bottom
            return under > 0 && abs(missed.contentInset.bottom + automatic - under) < 1
        }
        // A scroller the automatic inset does reach gets no extra room.
        home.render(["id": "plain", "type": "ScrollView", "props": ["testID": "plain-scroll"], "style": ["flex": 1],
                     "children": (0..<40).map { ["type": "Text", "children": ["Row \($0)"]] }])
        let plain = try XCTUnwrap(scroll("plain-scroll"))
        await displayWait("the automatic inset is left alone", diagnostic: { "inset=\(plain.contentInset.bottom) adjusted=\(plain.adjustedContentInset.bottom)" }) {
            plain.window != nil && plain.adjustedContentInset.bottom > 0 && plain.contentInset.bottom < 0.5
        }
    }

    /// lastsoulultra#46: `contentUnderBar` starts a hero photo at the top of
    /// the screen, behind the status bar and the transparent bar, keeps the
    /// tab bar's room at the bottom, and tells the page how tall the bars are.
    func testContentUnderBarStartsTheHeroAtTheTopAndKeepsTheBottomRoom() async throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        home.evaluateScript("""
            globalThis.__barInsets = [];
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'CRAFT_EVENT' && message.payload.event === 'craftNavigationBarInset') __barInsets.push(message.payload.detail.height);
            };
        """)
        home.render(["id": "hero-root", "type": "ScrollView", "props": ["testID": "hero-scroll"], "style": ["flex": 1], "children": [
            ["id": "hero", "type": "View", "props": ["testID": "hero-photo"], "style": ["height": 320, "backgroundColor": "#335533"]],
        ] + (0..<30).map { ["type": "Text", "children": ["Row \($0)"]] }])
        home.evaluateScript("craft.navigation.setOptions({title:'Backyard',contentUnderBar:true})")
        func find(_ id: String) -> UIView? {
            func walk(_ view: UIView) -> UIView? {
                view.accessibilityIdentifier == id ? view : view.subviews.lazy.compactMap(walk).first
            }
            return walk(home.view)
        }
        let scroll = try XCTUnwrap(find("hero-scroll") as? UIScrollView)
        let hero = try XCTUnwrap(find("hero-photo"))
        await displayWait("the hero starts at the top of the screen", diagnostic: {
            "top=\(hero.convert(hero.bounds, to: nil).minY) adjusted=\(scroll.adjustedContentInset) inset=\(scroll.contentInset)"
        }) {
            hero.window != nil && abs(hero.convert(hero.bounds, to: nil).minY) < 1
        }
        XCTAssertEqual(scroll.adjustedContentInset.top, 0, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.adjustedContentInset.bottom, 0, "the tab bar's room is kept")
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            XCTAssertTrue(scroll.topEdgeEffect.isHidden, "no edge effect over the hero at rest")
            scroll.contentOffset.y = 60
            XCTAssertFalse(scroll.topEdgeEffect.isHidden, "it comes back once content scrolls under the bar")
            scroll.contentOffset.y = 0
        }
        #endif
        let deadline = Date().addingTimeInterval(2)
        while home.evaluateScript("__barInsets.length")?.toInt32() == 0, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertEqual(home.evaluateScript("__barInsets[__barInsets.length - 1]")?.toInt32(), Int32(home.view.safeAreaInsets.top.rounded()),
                       "the page hears the status bar and bar height")

        home.evaluateScript("craft.navigation.setOptions({contentUnderBar:false})")
        await displayWait("the automatic inset comes back") { scroll.adjustedContentInset.top > 1 && scroll.contentInset.top == 0 }
    }

    func testTopEdgeFadeComesInAsContentScrollsUnderTheBarAndIsGoneAtRest() async throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        home.render(["id": "fade-root", "type": "ScrollView", "children": (0..<60).map { ["type": "Text", "children": ["Row \($0)"]] }])
        home.evaluateScript("craft.navigation.setOptions({title:'Home',largeTitle:true,topEdge:'fade'})")
        func band() -> UIView? {
            func find(_ view: UIView) -> UIView? {
                view.accessibilityIdentifier == "craft-top-edge-fade" ? view : view.subviews.lazy.compactMap(find).first
            }
            return find(home.view)
        }
        await displayWait("the fade band is installed") { band() != nil }
        let fade = try XCTUnwrap(band())
        let scroll = try XCTUnwrap(home.contentScrollView(for: .top))
        home.view.layoutIfNeeded()
        XCTAssertTrue(fade.isHidden || fade.alpha == 0, "not there at rest")
        XCTAssertFalse(fade.isUserInteractionEnabled)
        XCTAssertEqual(fade.frame.minY, 0)
        XCTAssertEqual(fade.frame.maxY, home.view.safeAreaInsets.top + CraftTopEdgeFadeView.fadeTail, accuracy: 0.5, "fades below the bar's buttons")
        let fadeView = try XCTUnwrap(fade as? CraftTopEdgeFadeView)
        XCTAssertGreaterThanOrEqual(fadeView.protectedHeight, home.view.safeAreaInsets.top - 0.5)
        XCTAssertGreaterThanOrEqual(fadeView.fadeStartLocation, (home.view.safeAreaInsets.top / fade.bounds.height) - 0.01)
        func alpha(at under: CGFloat) -> CGFloat {
            scroll.contentOffset.y = under - scroll.adjustedContentInset.top
            let actual = scroll.contentOffset.y + scroll.adjustedContentInset.top
            XCTAssertEqual(fade.alpha, min(1, max(0, (actual - 8) / 16)), accuracy: 0.01)
            return fade.alpha
        }
        XCTAssertEqual(alpha(at: 16), 0.5, accuracy: 0.05)
        XCTAssertEqual(alpha(at: 60), 1, accuracy: 0.01)
        XCTAssertFalse(fade.isHidden)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { XCTAssertTrue(scroll.topEdgeEffect.isHidden, "the band replaces iOS's soft edge") }
        #endif

        home.evaluateScript("craft.navigation.setOptions({topEdge:'system'})")
        await displayWait("'system' takes the band away") { fade.isHidden }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { XCTAssertFalse(scroll.topEdgeEffect.isHidden) }
        #endif
    }

    /// #660: `topEdge: 'fade'` with `navigationBarSolid: false` and small title
    /// must stay clear at rest, shield the full status/navigation-control band
    /// when scrolled so coloured icons and high-contrast cards behind the bar do
    /// not bleed through in light or dark mode, and survive push/pop and resize.
    func testTopEdgeFadeProtectsNavigationControlsInLightAndDarkAppearancesAndAcrossTransitions() async throws {
        let nav = try XCTUnwrap(stack("/"))
        let home = try XCTUnwrap(nav.topViewController as? CraftNativeScreenController)
        let cards: [[String: Any]] = (0..<20).map { index in
            [
                "id": "card-\(index)",
                "type": "View",
                "style": [
                    "height": 72,
                    "marginBottom": 12,
                    "paddingHorizontal": 16,
                    "flexDirection": "row",
                    "alignItems": "center",
                    "gap": 12,
                ],
                "children": [
                    [
                        "id": "card-icon-\(index)",
                        "type": "View",
                        "props": ["testID": "card-icon-\(index)"],
                        "style": ["width": 44, "height": 44, "backgroundColor": "#FF3B30"],
                    ],
                    [
                        "id": "card-title-\(index)",
                        "type": "Text",
                        "style": ["fontSize": 18, "fontWeight": "700"],
                        "children": ["High Contrast Card \(index)"],
                    ],
                ],
            ]
        }
        home.render([
            "id": "fade-pixel-root",
            "type": "ScrollView",
            "props": ["testID": "fade-pixel-root"],
            "style": ["flex": 1],
            "children": cards,
        ])
        home.evaluateScript("""
            craft.navigation.setOptions({
                title: '',
                largeTitle: false,
                navigationBarSolid: false,
                topEdge: 'fade',
                leftButtons: [{ id: 'cal', title: 'Calendar', icon: 'calendar' }],
                rightButtons: [{ id: 'more', title: 'More', icon: 'ellipsis' }]
            })
        """)
        func fadeBand() -> CraftTopEdgeFadeView? {
            func find(_ view: UIView) -> CraftTopEdgeFadeView? {
                if let match = view as? CraftTopEdgeFadeView { return match }
                return view.subviews.lazy.compactMap(find).first
            }
            return find(home.view)
        }
        await displayWait("fade band installed for small-title clear bar") { fadeBand() != nil }
        let fade = try XCTUnwrap(fadeBand())
        let scroll = try XCTUnwrap(home.contentScrollView(for: .top))

        func sampleRGB(in view: UIView, at point: CGPoint) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
            }
            guard let cg = image.cgImage else {
                XCTFail("Could not read rendered bitmap")
                return (0, 0, 0)
            }
            var rgba = [UInt8](repeating: 0, count: 4)
            guard let ctx = CGContext(
                data: &rgba,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                XCTFail("Could not create 8-bit RGB context")
                return (0, 0, 0)
            }
            let x = max(0, min(cg.width - 1, Int(point.x.rounded())))
            let y = max(0, min(cg.height - 1, Int(point.y.rounded())))
            ctx.draw(cg, in: CGRect(x: -CGFloat(x), y: -(CGFloat(cg.height - 1 - y)), width: CGFloat(cg.width), height: CGFloat(cg.height)))
            return (CGFloat(rgba[0]) / 255, CGFloat(rgba[1]) / 255, CGFloat(rgba[2]) / 255)
        }

        let originalStyle = shell.overrideUserInterfaceStyle
        defer { shell.overrideUserInterfaceStyle = originalStyle }

        for style in [UIUserInterfaceStyle.light, UIUserInterfaceStyle.dark] {
            shell.overrideUserInterfaceStyle = style
            shell.view.layoutIfNeeded()
            home.view.layoutIfNeeded()

            // At rest: fade stays hidden so the top remains clear.
            scroll.contentOffset.y = -scroll.adjustedContentInset.top
            home.view.layoutIfNeeded()
            XCTAssertTrue(fade.isHidden || fade.alpha == 0, "topEdge fade must stay clear at rest in \(style)")

            // Scroll so card-2's vivid #FF3B30 icon sits directly behind the navigation bar buttons.
            let navBarInHome = nav.navigationBar.convert(nav.navigationBar.bounds, to: home.view)
            let navMidY = navBarInHome.midY
            let targetOffset = (2 * 84.0) - navMidY + 36
            scroll.contentOffset.y = max(targetOffset, 60 - scroll.adjustedContentInset.top)
            home.view.layoutIfNeeded()
            try? await Task.sleep(nanoseconds: 50_000_000)

            XCTAssertFalse(fade.isHidden, "fade must appear when scrolled in \(style)")
            XCTAssertEqual(fade.alpha, 1, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(fade.protectedHeight, navBarInHome.maxY - 0.5, "protected region must cover navigation bar bottom in \(style)")
            XCTAssertGreaterThanOrEqual(fade.frame.maxY, navBarInHome.maxY + CraftTopEdgeFadeView.fadeTail - 0.5)
            XCTAssertGreaterThanOrEqual(fade.fadeStartLocation, (navBarInHome.maxY / fade.bounds.height) - 0.01, "fade must start below navigation controls, not through their centres")

            // Find an icon sitting directly behind the navigation bar and one clearly below the fade.
            func findByIdentifier(_ identifier: String, in root: UIView) -> UIView? {
                if root.accessibilityIdentifier == identifier { return root }
                for child in root.subviews {
                    if let hit = findByIdentifier(identifier, in: child) { return hit }
                }
                return nil
            }
            let icons: [CGRect] = (0..<20).compactMap { index in
                guard let icon = findByIdentifier("card-icon-\(index)", in: home.view) else { return nil }
                return icon.convert(icon.bounds, to: home.view)
            }
            let barTop: CGFloat = navBarInHome.minY + 4
            let barBottom: CGFloat = navBarInHome.maxY - 4
            let behindBarRect = icons.first { rect in rect.midY >= barTop && rect.midY <= barBottom }
            let behindBar = try XCTUnwrap(behindBarRect, "expected a scrolled vivid icon behind the navigation bar")
            let fadeBottom: CGFloat = fade.frame.maxY + 12
            let lowerLimit: CGFloat = home.view.bounds.height - 120
            let belowFadeRect = icons.first { rect in rect.minY > fadeBottom && rect.maxY < lowerLimit }
            let belowFade = try XCTUnwrap(belowFadeRect, "expected a visible vivid icon below the fade")

            let shieldedPixel = sampleRGB(in: home.view, at: CGPoint(x: behindBar.midX, y: behindBar.midY))
            let visiblePixel = sampleRGB(in: home.view, at: CGPoint(x: belowFade.midX, y: belowFade.midY))
            XCTAssertLessThan(abs(shieldedPixel.r - shieldedPixel.b), 0.08,
                              "vivid icon behind nav controls bled through topEdge fade in \(style): \(shieldedPixel)")
            XCTAssertGreaterThan(visiblePixel.r - visiblePixel.b, 0.55,
                                 "control icon below fade should remain vivid in \(style): \(visiblePixel)")
        }

        // Push/pop transition preserves topEdge fade protection when returning to the scrolled screen.
        let pushed = UIViewController()
        pushed.view.backgroundColor = .systemBackground
        nav.pushViewController(pushed, animated: false)
        nav.popViewController(animated: false)
        home.view.layoutIfNeeded()
        XCTAssertFalse(fade.isHidden, "fade must stay active after pop while scrolled")
        XCTAssertGreaterThanOrEqual(fade.protectedHeight, home.view.safeAreaInsets.top - 0.5)

        // Large-title mode adjusts protectedHeight to the expanded navigation bar.
        home.evaluateScript("craft.navigation.setOptions({title:'Today',largeTitle:true,navigationBarSolid:false,topEdge:'fade'})")
        home.view.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 50_000_000)
        let largeBarInHome = nav.navigationBar.convert(nav.navigationBar.bounds, to: home.view)
        XCTAssertGreaterThanOrEqual(fade.protectedHeight, largeBarInHome.maxY - 0.5)
        XCTAssertGreaterThanOrEqual(fade.frame.maxY, largeBarInHome.maxY + CraftTopEdgeFadeView.fadeTail - 0.5)

        // Reset to system default for subsequent tests.
        home.evaluateScript("craft.navigation.setOptions({title:'Home',largeTitle:false,topEdge:'system',leftButtons:[],rightButtons:[]})")
    }

    /// lastsoulultra#38, option A: the primary action as one round button
    /// in the tab bar's own row, the bar narrowed to make room for it.
    func testBesideAccessoryIsARoundButtonInTheTabBarRowAndTheBarMakesRoom() async throws {
        func platter() -> CGRect {
            shell.view.layoutIfNeeded()
            if let view = shell.tabBar.subviews.first(where: { String(describing: type(of: $0)).contains("Platter") }) {
                return view.convert(view.bounds, to: shell.view)
            }
            var row = shell.tabBar.frame
            row.size.height -= shell.view.safeAreaInsets.bottom
            return row
        }
        func shoot(_ name: String) {
            shell.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: shell.view.bounds).image { _ in
                shell.view.drawHierarchy(in: shell.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let full = platter()
        let chrome = CraftChrome.shared
        chrome.updateTabAccessory(["path": "/m/add", "layout": "beside", "title": "Hinzufügen", "symbol": "plus",
            "accessibilityLabel": "Hinzufügen", "badge": "2",
            "companions": [["path": "/m/messages", "title": "Nachrichten", "symbol": "message"]],
            "menu": [["path": "/m/messages", "title": "Chat", "symbol": "message", "badge": "2 neu"]]], owner: shell)
        defer { chrome.updateTabAccessory(nil) }
        await displayWait("the beside button is laid out") { (self.accessoryButtons().first?.frame.width ?? 0) > 0 }
        let button = try XCTUnwrap(accessoryButtons().first)
        let row = platter()
        let frame = button.convert(button.bounds, to: shell.view)
        let margin = row.minX
        XCTAssertEqual(frame.height, row.height, accuracy: 1, "as tall as the bar")
        XCTAssertEqual(frame.width, frame.height, accuracy: 1, "round")
        XCTAssertEqual(frame.midY, row.midY, accuracy: 1, "in the bar's own row")
        XCTAssertGreaterThan(frame.minX, row.maxX, "beside the bar, at its trailing end")
        XCTAssertLessThan(frame.minX - row.maxX, 16)
        XCTAssertEqual(shell.view.bounds.maxX - frame.maxX, margin, accuracy: 2, "the pair keeps the bar's side margins")
        XCTAssertLessThan(row.width, full.width - frame.width, "the bar narrowed to make room")
        XCTAssertTrue(button.showsMenuAsPrimaryAction)
        XCTAssertEqual(button.accessibilityValue, "2")
        // The glyph is the label colour, as the bar's own unselected items
        // are, never the app's tint (HQ: a blue + on glass).
        XCTAssertEqual(button.tintColor, .label)
        XCTAssertEqual(button.configuration?.baseForegroundColor, .label)
        // Smaller and a step heavier than a separate action's 22 regular, so
        // the + carries the bar's own items' stroke without outsizing them.
        XCTAssertEqual(button.configuration?.preferredSymbolConfigurationForImage, UIImage.SymbolConfiguration(pointSize: 19, weight: .medium))
        XCTAssertNil(shell.view.subviews.first { $0.accessibilityIdentifier == "craft-tab-companion:/m/messages" }, "beside, the primary action stands alone")
        shoot("Beside, light")
        shell.overrideUserInterfaceStyle = .dark
        shoot("Beside, dark")
        shell.overrideUserInterfaceStyle = .unspecified
        if #available(iOS 17.0, *) {
            shell.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            let large = platter()
            let largeFrame = button.convert(button.bounds, to: shell.view)
            XCTAssertEqual(largeFrame.height, large.height, accuracy: 1, "the row does not clip at the largest text size")
            // iOS 26's platter reaches into the home indicator's strip at
            // every text size; the button follows it and stays on screen.
            XCTAssertLessThanOrEqual(largeFrame.maxY, shell.view.bounds.maxY)
            shoot("Beside, largest text")
            shell.traitOverrides.preferredContentSizeCategory = .unspecified
        }

        chrome.updateTabAccessory(nil)
        await displayWait("the bar takes its width back") { abs(platter().width - full.width) < 1 }
    }

    /// The round + beside the bar comes back as a pop to the screen that
    /// asked for it starts, not after the page has settled: the bar is
    /// already heading for its narrowed width, with a spring, and the +
    /// is growing in. Afterwards it is exactly where a direct claim puts it.
    func testBesideAccessoryNarrowsTheBarAsThePopStarts() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else { throw XCTSkip("Reduce Motion changes the width in one step") }
        let home = try XCTUnwrap(stack("/"))
        let root = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        let chrome = CraftChrome.shared
        shell.view.layoutIfNeeded()
        let full = shell.tabBar.frame
        root.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Add',symbol:'plus',layout:'beside'}})")
        defer { root.evaluateScript("craft.navigation.setOptions({tabAccessory:null})") }
        await displayWait("the root's beside action is shown") {
            chrome.tabAccessory?.accessoryLayout == "beside" && self.accessoryButtons().contains { !$0.isHidden && $0.alpha == 1 }
        }
        await besideSettled()
        let narrowed = shell.tabBar.frame
        XCTAssertLessThan(narrowed.width, full.width, "the bar made room")

        shell.open("/linked-details")
        await displayWait("details pushed") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/linked-details"
        }
        // Details has a shelf of its own; null leaves nothing beside the bar.
        let details = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        details.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("the pushed screen gives the action up") { chrome.tabAccessory == nil }
        await besideSettled()
        XCTAssertFalse(accessoryButtons().contains { !$0.isHidden && $0.window != nil && $0.alpha > 0 }, "no action beside the bar")
        XCTAssertEqual(shell.tabBar.frame.width, full.width, accuracy: 0.5, "the bar has its width back")

        home.popViewController(animated: true)
        // UIKit asks its delegate once the pop has begun: the claim must land
        // while the page is still moving, not after it has settled.
        await displayWait("the root's action is claimed") { chrome.tabAccessory?.id == "/capabilities" }
        XCTAssertNotNil(home.transitionCoordinator, "claimed while the pop is still running, not when it ends")
        let button = try XCTUnwrap(accessoryButtons().first { !$0.isHidden && $0.window != nil }, "on its way in")
        XCTAssertEqual(shell.tabBar.frame.width, narrowed.width, accuracy: 0.5, "the bar heads for its narrowed width at once")
        XCTAssertFalse((shell.tabBar.layer.animationKeys() ?? []).isEmpty, "the bar narrows with a spring, not in one frame")
        XCTAssertFalse((button.layer.animationKeys() ?? []).isEmpty, "the + grows in")

        await displayWait("pop completed") { home.transitionCoordinator == nil && home.topViewController === root }
        await besideSettled()
        XCTAssertEqual(button.transform, .identity)
        XCTAssertEqual(button.alpha, 1)
        XCTAssertTrue(button.isUserInteractionEnabled)
        for pass in 1...4 {
            shell.viewDidLayoutSubviews()
            XCTAssertEqual(shell.tabBar.frame, narrowed, "pass \(pass): the bar ends exactly at its narrowed frame")
        }
    }

    /// Taken away and put straight back: the fade turns round and ends
    /// shown. The leaving fade's completion must not hide an action that
    /// came back, nor leave the bar at full width under it.
    func testBesideAccessoryTakenAwayAndPutBackMidFadeEndsShown() async throws {
        let chrome = CraftChrome.shared
        let value: [String: Any] = ["path": "/m/add", "layout": "beside", "title": "Add", "symbol": "plus"]
        chrome.updateTabAccessory(value, owner: shell)
        defer { chrome.updateTabAccessory(nil) }
        await displayWait("shown") { self.accessoryButtons().contains { !$0.isHidden && $0.alpha == 1 } }
        await besideSettled()
        let narrowed = shell.tabBar.frame
        let button = try XCTUnwrap(accessoryButtons().first { !$0.isHidden })
        chrome.updateTabAccessory(nil)
        await displayWait("leaving") { button.alpha == 0 && !button.isUserInteractionEnabled }
        chrome.updateTabAccessory(value, owner: shell)
        await displayWait("coming back") { button.alpha == 1 }
        await besideSettled()
        XCTAssertFalse(button.isHidden)
        XCTAssertTrue(button.isUserInteractionEnabled)
        XCTAssertEqual(button.transform, .identity)
        XCTAssertEqual(shell.tabBar.frame, narrowed, "the bar is narrowed again for it")
    }

    /// HQ build 214: every layout pass took the button's room off the bar's
    /// width again, so as a page loaded the bar shrank step by step into a
    /// sliver with its tabs on top of each other. Passes that change nothing
    /// leave the bar and the button where they are, in either direction.
    func testBesideAccessoryKeepsTheBarsWidthOverRepeatedLayoutPasses() async throws {
        let chrome = CraftChrome.shared
        chrome.updateTabAccessory(["path": "/m/add", "layout": "beside", "title": "Add", "symbol": "plus"], owner: shell)
        defer {
            chrome.updateTabAccessory(nil)
            shell.view.semanticContentAttribute = .unspecified
            shell.tabBar.semanticContentAttribute = .unspecified
        }
        await displayWait("the beside button is laid out") { (self.accessoryButtons().first?.frame.width ?? 0) > 0 }
        let button = try XCTUnwrap(accessoryButtons().first)
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            shell.view.semanticContentAttribute = direction
            shell.tabBar.semanticContentAttribute = direction
            shell.view.setNeedsLayout()
            shell.view.layoutIfNeeded()
            let bar = shell.tabBar.frame
            let circle = button.frame
            XCTAssertGreaterThan(bar.width, shell.view.bounds.width / 2, "\(direction.rawValue): the bar keeps most of the width")
            for pass in 1...8 {
                shell.view.setNeedsLayout()
                shell.view.layoutIfNeeded()
                // A chrome update or an accessory sync lays the controller
                // out again without UIKit touching the bar.
                shell.viewDidLayoutSubviews()
                XCTAssertEqual(shell.tabBar.frame, bar, "\(direction.rawValue), pass \(pass): the bar keeps its frame")
                XCTAssertEqual(button.frame, circle, "\(direction.rawValue), pass \(pass): the button stays put")
            }
            let circleInView = button.convert(button.bounds, to: shell.view)
            if direction == .forceRightToLeft {
                XCTAssertLessThan(circleInView.midX, bar.midX, "right to left, the button is on the bar's left")
            } else {
                XCTAssertGreaterThan(circleInView.midX, bar.midX, "left to right, the button is on the bar's right")
            }
        }
    }

    /// #661: UIKit relayouts (scroll, tab switching, push/pop with or without
    /// hidden tab bar, modal dismissal, rotation, RTL, and Dynamic Type) must
    /// never leave the full-width tab pill or the final tab underneath the
    /// `layout: 'beside'` accessory circle.
    func testBesideAccessoryNeverOverlapsLastTabAfterRelayoutScrollPushPopModalAndRotation() async throws {
        let chrome = CraftChrome.shared
        let home = try XCTUnwrap(stack("/"))
        let root = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        let originalBounds = shell.view.bounds
        let originalTabs = chrome.tabs

        func findPlatter(in view: UIView, depth: Int = 0) -> UIView? {
            if let direct = view.subviews.first(where: { !$0.isHidden && $0.alpha > 0 && String(describing: type(of: $0)).contains("Platter") }) {
                return direct
            }
            guard depth < 3 else { return nil }
            for child in view.subviews where !child.isHidden && child.alpha > 0 {
                if let nested = findPlatter(in: child, depth: depth + 1) { return nested }
            }
            return nil
        }

        func visibleRow() -> CGRect {
            if let platter = findPlatter(in: shell.tabBar), platter.bounds.height > 0 {
                return platter.convert(platter.bounds, to: shell.view)
            }
            var row = shell.tabBar.frame
            row.size.height = max(0, row.height - shell.view.safeAreaInsets.bottom)
            return row
        }

        func tabItemFrames() -> [CGRect] {
            var found: [CGRect] = []
            func collect(_ view: UIView) {
                let name = String(describing: type(of: view))
                if !view.isHidden, view.alpha > 0, view.bounds.width > 12, view.bounds.height > 12,
                   (view is UIControl || name.contains("TabButton") || name.contains("TabBarButton")) {
                    found.append(view.convert(view.bounds, to: shell.view))
                    return
                }
                for child in view.subviews { collect(child) }
            }
            collect(shell.tabBar)
            return found
        }

        func assertNoOverlap(_ context: String, rtl: Bool = false) throws {
            let button = try XCTUnwrap(accessoryButtons().first { $0.superview === shell.view && !$0.isHidden && $0.window != nil }, "\(context): beside button missing")
            let circle = button.convert(button.bounds, to: shell.view)
            let row = visibleRow()
            XCTAssertGreaterThan(circle.width, 30, "\(context): accessory circle collapsed")
            XCTAssertLessThanOrEqual(circle.maxX, shell.view.bounds.maxX + 1, "\(context): circle clipped off trailing edge")
            XCTAssertGreaterThanOrEqual(circle.minX, shell.view.bounds.minX - 1, "\(context): circle clipped off leading edge")
            XCTAssertFalse(circle.intersects(row), "\(context): accessory \(circle) overlapped tab bar row \(row)")
            if rtl {
                XCTAssertLessThanOrEqual(circle.maxX, row.minX - 6, "\(context): RTL circle must stay leading of narrowed pill")
            } else {
                XCTAssertGreaterThanOrEqual(circle.minX, row.maxX + 6, "\(context): LTR circle must stay trailing of narrowed pill")
            }
            for item in tabItemFrames() {
                XCTAssertFalse(circle.intersects(item), "\(context): accessory \(circle) overlapped tab item \(item)")
            }
        }

        // Configure four tabs matching HQ's layout, plus scrollable root content.
        root.render(["id": "beside-scroll", "type": "ScrollView", "children": (0..<40).map { ["type": "Text", "style": ["height": 44], "children": ["Today row \($0)"]] }])
        root.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Add',symbol:'plus',layout:'beside'}})")
        defer {
            root.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
            chrome.updateTabAccessory(nil)
            chrome.tabs = originalTabs
            shell.view.semanticContentAttribute = .unspecified
            shell.tabBar.semanticContentAttribute = .unspecified
            if #available(iOS 17.0, *) { shell.traitOverrides.preferredContentSizeCategory = .unspecified }
            shell.view.bounds = originalBounds
            shell.view.setNeedsLayout()
            shell.view.layoutIfNeeded()
        }

        await displayWait("beside accessory settled on root") {
            chrome.tabAccessory?.accessoryLayout == "beside" && self.accessoryButtons().contains { !$0.isHidden && $0.alpha == 1 }
        }
        await besideSettled()
        try assertNoOverlap("cold launch")

        // 1. Direct UIKit relayout resetting tabBar.frame to full width WITHOUT
        //    calling shell.viewDidLayoutSubviews() (#661 core failure).
        shell.tabBar.frame = CGRect(x: 0, y: shell.tabBar.frame.minY, width: shell.view.bounds.width, height: shell.tabBar.frame.height)
        shell.tabBar.layoutIfNeeded()
        try assertNoOverlap("after direct UIKit full-width tabBar.frame reset")

        // 2. Scroll the active screen so UIKit scroll-edge tracking updates.
        let scroll = try XCTUnwrap(root.contentScrollView(for: .top))
        scroll.contentOffset.y = 240
        shell.view.layoutIfNeeded()
        try assertNoOverlap("after scrolling root screen")

        // 3. Push a detail screen with hidesBottomBarWhenPushed = true (workout) and pop back.
        let workout = UIViewController()
        workout.view.backgroundColor = .systemBackground
        workout.hidesBottomBarWhenPushed = true
        home.pushViewController(workout, animated: false)
        shell.view.layoutIfNeeded()
        home.popViewController(animated: false)
        shell.view.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 80_000_000)
        await besideSettled()
        try assertNoOverlap("after hidesBottomBarWhenPushed push and pop")

        // 4. Present and dismiss a modal sheet over the tab shell.
        let modal = UIViewController()
        modal.view.backgroundColor = .systemBackground
        shell.present(modal, animated: false)
        shell.dismiss(animated: false)
        shell.view.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 80_000_000)
        await besideSettled()
        try assertNoOverlap("after modal dismissal")

        // 5. Switch to another tab (which installs a shelf accessory) and back to Today.
        let items = try XCTUnwrap(shell.viewControllers)
        if items.count > 1 {
            if shell.tabBarController(shell, shouldSelect: items[1]) { shell.selectedViewController = items[1] }
            await displayWait("switched to second tab") { self.shell.selectedViewController === self.stack("/details") }
            if shell.tabBarController(shell, shouldSelect: home) { shell.selectedViewController = home }
            await displayWait("returned to root with beside accessory") {
                self.shell.selectedViewController === home
                    && chrome.tabAccessory?.accessoryLayout == "beside"
                    && self.accessoryButtons().contains { !$0.isHidden && $0.window != nil && $0.alpha == 1 }
            }
        }
        await besideSettled()
        try assertNoOverlap("after tab switch round-trip")

        // 6. Accessory hide and show restores full width then re-narrows cleanly.
        let fullWidth = shell.view.bounds.width
        root.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("beside accessory hidden") { chrome.tabAccessory == nil }
        await besideSettled()
        XCTAssertEqual(shell.tabBar.frame.width, fullWidth, accuracy: 1, "hiding beside accessory must restore full bar width")
        root.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Add',symbol:'plus',layout:'beside'}})")
        await displayWait("beside accessory shown again") {
            chrome.tabAccessory?.accessoryLayout == "beside"
                && self.accessoryButtons().contains { !$0.isHidden && $0.window != nil && $0.alpha == 1 }
        }
        await besideSettled()
        try assertNoOverlap("after accessory hide and show")

        // 7. Width change (rotation-equivalent resize) and restore.
        shell.view.bounds = CGRect(x: 0, y: 0, width: originalBounds.height, height: originalBounds.width)
        shell.view.setNeedsLayout()
        shell.view.layoutIfNeeded()
        try assertNoOverlap("after landscape width resize")
        shell.view.bounds = originalBounds
        shell.view.setNeedsLayout()
        shell.view.layoutIfNeeded()
        try assertNoOverlap("after returning to portrait width")

        // 8. RTL layout and direct full-width reset in RTL.
        shell.view.semanticContentAttribute = .forceRightToLeft
        shell.tabBar.semanticContentAttribute = .forceRightToLeft
        shell.view.setNeedsLayout()
        shell.view.layoutIfNeeded()
        shell.tabBar.frame = CGRect(x: 0, y: shell.tabBar.frame.minY, width: shell.view.bounds.width, height: shell.tabBar.frame.height)
        shell.tabBar.layoutIfNeeded()
        try assertNoOverlap("RTL after full-width reset", rtl: true)
        shell.view.semanticContentAttribute = .forceLeftToRight
        shell.tabBar.semanticContentAttribute = .forceLeftToRight
        shell.view.setNeedsLayout()
        shell.view.layoutIfNeeded()

        // 9. Larger Dynamic Type text size.
        if #available(iOS 17.0, *) {
            shell.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            shell.view.setNeedsLayout()
            shell.view.layoutIfNeeded()
            try assertNoOverlap("largest text size")
            shell.traitOverrides.preferredContentSizeCategory = .unspecified
            shell.view.setNeedsLayout()
            shell.view.layoutIfNeeded()
        }
    }

    private func drag(_ distance: CGFloat, phase: UIGestureRecognizer.State = .changed, speed: CGFloat = 0) {
        pan.distance = distance
        pan.speed = speed
        pan.phase = phase
        shell.perform(NSSelectorFromString("tabSwipeRecognized:"), with: pan)
    }

    private func stack(_ path: String) -> UINavigationController? {
        shell.children.compactMap { $0 as? UINavigationController }.first {
            ($0.viewControllers.first as? CraftNativeScreenController)?.routeParams["path"] as? String == path
        }
    }

    func testSystemTabControllerOwnsRetainedNavigationStacksAndBadges() async throws {
        let home = try XCTUnwrap(stack("/"))
        XCTAssertTrue(home.tabBarController === shell)
        XCTAssertTrue(shell.selectedViewController === home)
        XCTAssertEqual(shell.viewControllers?.count, CraftChrome.shared.tabs.count)
        CraftChrome.shared.updateTab(["id": "/", "badge": "7", "title": "Today"])
        await displayWait("system tab item updated") { home.tabBarItem.badgeValue == "7" }
        XCTAssertTrue(shell.selectedViewController === home, "a badge update must not replace the selected stack")
        XCTAssertEqual(home.tabBarItem.title, "Today")
        CraftChrome.shared.updateTab(["id": "/", "iconText": "123", "iconTint": "#ff0000"])
        await displayWait("system tab accepts the live icon") { home.tabBarItem.image?.renderingMode == .alwaysOriginal }
        XCTAssertNotNil(home.tabBarItem.image)
        CraftChrome.shared.updateTab(["id": "/", "iconText": NSNull(), "iconTint": NSNull()])
        CraftChrome.shared.updateTab(["id": "/", "badge": NSNull(), "title": "Home"])
    }

    func testSystemTabAndNavigationBarsTrackAndReleaseTheSameScrollView() throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        home.render(["id": "scroll-root", "type": "ScrollView", "children": [
            ["type": "Text", "children": ["Scroll content"]],
        ]])
        let scroll = try XCTUnwrap(home.contentScrollView(for: .top))
        XCTAssertTrue(home.contentScrollView(for: .bottom) === scroll)
        try home.applyMutation([
            "version": 1, "batchId": "remove-scroller", "baseRevision": 0, "revision": 1,
            "operations": [["op": "removeNode", "id": "scroll-root"]],
        ])
        XCTAssertNil(home.contentScrollView(for: .top))
        XCTAssertNil(home.contentScrollView(for: .bottom))
    }

    func testTargetedVisibilitySwitchRetracksScrollAndReservesFooterSpace() async throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        await renderFrames()
        func scroller(_ id: String, hidden: Bool) -> [String: Any] {
            ["id": id, "type": "ScrollView", "props": ["testID": id],
             "style": ["flex": 1, "display": hidden ? "none" : "flex"],
             "children": [["id": id + "-text", "type": "Text", "children": [id]]]]
        }
        home.render(["id": "restaurant", "type": "View", "style": ["flex": 1], "children": [
            scroller("menu", hidden: false), scroller("form", hidden: true),
            ["id": "footer", "type": "View", "props": ["testID": "footer"],
             "style": ["height": 64, "display": "none"],
             "children": [["type": "Text", "children": ["View basket"]]]],
        ]])
        await renderFrames()
        func find(_ id: String, in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            return view.subviews.lazy.compactMap { find(id, in: $0) }.first
        }
        let menu = try XCTUnwrap(find("menu", in: home.view) as? UIScrollView)
        let form = try XCTUnwrap(find("form", in: home.view) as? UIScrollView)
        let footer = try XCTUnwrap(find("footer", in: home.view))
        var revision = 0
        func switchToForm(_ editing: Bool) throws {
            let result = try home.applyMutation([
                "version": 1, "batchId": "footer-\(revision)", "baseRevision": revision, "revision": revision + 1,
                "operations": [
                    ["op": "updateNode", "id": "menu", "patch": ["style": ["flex": 1, "display": editing ? "none" : "flex"]]],
                    ["op": "updateNode", "id": "form", "patch": ["style": ["flex": 1, "display": editing ? "flex" : "none"]]],
                    ["op": "updateNode", "id": "footer", "patch": ["style": ["height": 64, "display": editing ? "none" : "flex"]]],
                ],
            ])
            revision += 1
            XCTAssertFalse(result.requiresFullRender, "Exercise targeted reconciliation, not the full-render tracking path")
        }
        XCTAssertTrue(home.contentScrollView(for: .bottom) === menu)
        for _ in 0..<3 {
            try switchToForm(true)
            // Ownership must update with the mutation, without requiring a
            // parent view-controller layout callback (the original gap).
            XCTAssertTrue(home.contentScrollView(for: .top) === form)
            XCTAssertTrue(home.contentScrollView(for: .bottom) === form)
            await renderFrames()
            XCTAssertTrue(footer.isHidden)
            try switchToForm(false)
            XCTAssertTrue(home.contentScrollView(for: .top) === menu)
            XCTAssertTrue(home.contentScrollView(for: .bottom) === menu)
            await renderFrames()
            XCTAssertFalse(footer.isHidden)
            let frame = footer.convert(footer.bounds, to: window)
            let bar = shell.tabBar.convert(shell.tabBar.bounds, to: window)
            XCTAssertEqual(frame.height, 64, accuracy: 0.5)
            XCTAssertLessThanOrEqual(frame.maxY, bar.minY + 0.5)
            XCTAssertTrue(find("menu", in: home.view) === menu, "Targeted updates retain the scroll view")
        }
    }

    func testSystemTabTapUsesCraftRoutingAndRetainsTheOtherStack() async throws {
        let home = try XCTUnwrap(stack("/"))
        let items = try XCTUnwrap(shell.viewControllers)
        let detailsWasMounted = stack("/details") === items[1]
        let allowedDetails = shell.tabBarController(shell, shouldSelect: items[1])
        XCTAssertEqual(allowedDetails, detailsWasMounted, "mounted native stacks allow UIKit selection; placeholders defer swap to Craft")
        if allowedDetails { shell.selectedViewController = items[1] }
        await displayWait("system-selected details stack") { self.stack("/details") === self.shell.selectedViewController }
        let details = try XCTUnwrap(stack("/details"))
        XCTAssertTrue(details.tabBarController === shell)
        XCTAssertTrue(stack("/") === home)
        XCTAssertTrue(shell.tabBarController(shell, shouldSelect: home), "returning to a mounted native stack lets UIKit complete its Liquid Glass transition")
        shell.selectedViewController = home
        XCTAssertTrue(shell.selectedViewController === home)
        XCTAssertTrue(stack("/details") === details)
        XCTAssertFalse(shell.tabBarController(shell, shouldSelect: home), "reselecting the current tab stays owned by Craft")
    }

#if compiler(>=6.2)
    @available(iOS 26.0, *)
    func testSystemTabAccessoryAndMinimizationUseUIKit() async throws {
        XCTAssertEqual(shell.tabBarMinimizeBehavior, .never)
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        home.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Controls',symbol:'bolt'}})")
        await displayWait("UIKit bottom accessory installed") { self.shell.bottomAccessory != nil }
        let button = try XCTUnwrap(shell.bottomAccessory?.contentView as? UIButton)
        XCTAssertEqual(button.accessibilityIdentifier, "craft-tab-accessory")
        XCTAssertEqual(button.accessibilityLabel, "Controls")
        home.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("UIKit bottom accessory removed") { self.shell.bottomAccessory == nil }
    }
#endif

    func testColdLinkWaitsForTheConstructedShellToLoadItsStacks() async throws {
        let earlyShell = CraftHybridController(config: CraftHybrid.shared.config)
        // UITabBarController may load its view during construction; a cold
        // link must still survive before that shell is connected to a window.
        XCTAssertNil(earlyShell.viewIfLoaded?.window)
        defer {
            window.rootViewController = shell
            CraftHybrid.shared.controller = shell
        }

        let foreign = try XCTUnwrap(URL(string: "https://example.com/linked-details?name=Cold"))
        XCTAssertFalse(CraftHybrid.shared.handleDeepLink(foreign))
        let url = try XCTUnwrap(URL(string: "craft-native-test://linked-details?name=Cold"))
        XCTAssertTrue(CraftHybrid.shared.handleDeepLink(url))
        window.rootViewController = earlyShell
        earlyShell.view.frame = window.bounds
        earlyShell.view.layoutIfNeeded()

        await displayWait("the cold link reaches its screen after the shell mounts") {
            earlyShell.children.compactMap { $0 as? UINavigationController }.contains {
                guard let screen = $0.topViewController as? CraftNativeScreenController else { return false }
                return screen.routeParams["path"] as? String == "/linked-details?name=Cold"
                    && screen.routeParams["name"] as? String == "Cold"
            }
        }
    }

    private func displayWait(_ description: String, diagnostic: @escaping () -> String = { "" }, ready: @escaping () -> Bool) async {
        let finished = expectation(description: description)
        let display = DisplayWait(ready: ready, finished: finished)
        display.start()
        let result = await XCTWaiter.fulfillment(of: [finished], timeout: 15)
        display.stop()
        XCTAssertEqual(result, .completed, "\(description): \(diagnostic())")
    }

    private func waitForNativeView(_ identifier: String, in root: UIView) async throws -> UIView {
        func find(_ view: UIView) -> UIView? {
            if view.accessibilityIdentifier == identifier { return view }
            return view.subviews.lazy.compactMap(find).first
        }
        await displayWait("compiled native view mounted: \(identifier)") {
            find(root)?.window != nil
        }
        return try XCTUnwrap(find(root))
    }

    private func renderFrames() async {
        CATransaction.flush()
        var frames = 0
        await displayWait("native frames rendered") { frames += 1; return frames >= 2 }
    }

    /// The settle a second swipe catches, slowed so a loaded simulator's
    /// frames cannot outlast it before the catch: layer time runs at a
    /// twentieth until the test puts it back (each test has its own shell).
    private func catchableSettle() {
        shell.view.layer.speed = 0.05
    }

    private func settle() async {
        await displayWait("native settle animation completed", diagnostic: { [self] in
            shell.children.compactMap { $0 as? UINavigationController }.map {
                "frame=\($0.view.frame), expected=\(shell.view.bounds), hidden=\($0.view.isHidden), animations=\($0.view.layer.animationKeys() ?? [])"
            }.joined(separator: "; ")
        }) { [self] in
            shell.children.compactMap { $0 as? UINavigationController }.allSatisfy {
                let frame = $0.view.frame
                let bounds = shell.view.bounds
                return abs(frame.minX - bounds.minX) <= 0.5 && abs(frame.minY - bounds.minY) <= 0.5
                    && abs(frame.width - bounds.width) <= 0.5 && abs(frame.height - bounds.height) <= 0.5
                    && ($0.view.layer.animationKeys()?.isEmpty ?? true)
            }
        }
        await renderFrames()
    }

    private func attachFrame(_ name: String) {
        let image = UIGraphicsImageRenderer(bounds: shell.view.bounds).image { shell.view.layer.render(in: $0.cgContext) }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func mountDetails() {
        _ = shell.tabTapped("/details", reselect: false)
        _ = shell.tabTapped("/", reselect: false)
        CraftChrome.shared.selected = "/"
    }

    func testVerticalNativeScrollDoesNotPreventTheHorizontalTabGesture() async throws {
        _ = shell.tabTapped("/details", reselect: false)
        let details = try XCTUnwrap(stack("/details"))
        details.view.layoutIfNeeded()
        let mounted = try await waitForNativeView("people-list", in: details.view)
        let people = try XCTUnwrap(mounted as? UIScrollView)
        let tabPan = try XCTUnwrap(shell.view.gestureRecognizers?.compactMap { $0 as? UIPanGestureRecognizer }.first)
        XCTAssertFalse(people.alwaysBounceHorizontal)
        XCTAssertLessThanOrEqual(people.contentSize.width, people.bounds.width + 1)
        XCTAssertTrue(shell.gestureRecognizer(tabPan, shouldRecognizeSimultaneouslyWith: people.panGestureRecognizer),
                      "the vertical list's pan must not win the horizontal tab gesture")
        people.alwaysBounceHorizontal = true
        XCTAssertFalse(shell.gestureRecognizer(tabPan, shouldRecognizeSimultaneouslyWith: people.panGestureRecognizer),
                       "a horizontal scroller must keep its own gesture")
    }

    func testNativeLinkRetainsItsTapRecognizerAcrossUnrelatedUpdates() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func document(_ count: Int, enabled: Bool = true) -> [String: Any] {
            ["type": "View", "children": [
                ["type": "TouchableOpacity", "props": ["testID": "link-probe", "href": "/linked-details", "accessibilityLabel": "Open details", "disabled": !enabled],
                 "children": [["type": "Text", "children": ["Open details"]]]],
                ["type": "Text", "props": ["testID": "unrelated-count"], "children": ["Count: \(count)"]],
            ]]
        }
        func find(_ view: UIView) -> UIView? {
            if view.accessibilityIdentifier == "link-probe" { return view }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        controller.render(document(0))
        let link = try XCTUnwrap(find(controller.view))
        XCTAssertTrue(link.accessibilityTraits.contains(.link), "an href-bearing pressable should be exposed as a link")
        for count in 1...4 {
            controller.render(document(count))
            XCTAssertTrue(find(controller.view) === link, "a count update replaced the native link")
            XCTAssertEqual(link.gestureRecognizers?.filter { $0 is UITapGestureRecognizer }.count, 1,
                           "an unrelated screen update removed or duplicated the native link's tap recognizer")
            XCTAssertTrue(link.isUserInteractionEnabled)
        }
        controller.render(document(5, enabled: false))
        XCTAssertEqual(link.gestureRecognizers?.filter { $0 is UITapGestureRecognizer }.count ?? 0, 0)
        controller.render(document(6))
        XCTAssertEqual(link.gestureRecognizers?.filter { $0 is UITapGestureRecognizer }.count, 1)
    }

    func testActivityIndicatorStopsAnimatingWhileDisplayIsNone() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        window.makeKeyAndVisible()

        func findIndicator(in view: UIView) -> UIActivityIndicatorView? {
            if view.accessibilityIdentifier == "visibility-indicator" {
                return view as? UIActivityIndicatorView
            }
            return view.subviews.lazy.compactMap { findIndicator(in: $0) }.first
        }
        func render(hidden: Bool, animating: Bool? = nil, hidesWhenStopped: Bool = true) throws -> UIActivityIndicatorView {
            var props: [String: Any] = ["testID": "visibility-indicator", "hidesWhenStopped": hidesWhenStopped]
            if let animating { props["animating"] = animating }
            controller.render([
                "id": "indicator-root",
                "type": "View",
                "children": [[
                    "id": "visibility-indicator",
                    "type": "ActivityIndicator",
                    "props": props,
                    "style": hidden ? ["display": "none"] : [:],
                ]],
            ])
            controller.view.layoutIfNeeded()
            return try XCTUnwrap(findIndicator(in: controller.view))
        }

        let indicator = try render(hidden: false)
        XCTAssertTrue(indicator.isAnimating)
        XCTAssertFalse(indicator.isHidden)

        XCTAssertTrue(try render(hidden: true, hidesWhenStopped: false) === indicator)
        XCTAssertTrue(indicator.isHidden)
        XCTAssertFalse(indicator.isAnimating, "display: none must stop an implicitly running indicator")

        XCTAssertTrue(try render(hidden: false, animating: true) === indicator)
        XCTAssertTrue(indicator.isAnimating)
        XCTAssertFalse(indicator.isHidden)

        _ = try render(hidden: true, animating: true)
        XCTAssertTrue(indicator.isHidden)
        XCTAssertFalse(indicator.isAnimating, "display: none must also stop an explicitly running indicator")

        _ = try render(hidden: false, animating: false, hidesWhenStopped: false)
        XCTAssertFalse(indicator.isAnimating)
        XCTAssertFalse(indicator.isHidden, "a stopped indicator can be intentionally visible")

        _ = try render(hidden: false, animating: false, hidesWhenStopped: true)
        XCTAssertFalse(indicator.isAnimating)
        XCTAssertTrue(indicator.isHidden)
    }

    func testSelectableTextUsesNativeSelectionControl() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render([
            "type": "View",
            "children": [[
                "type": "Text",
                "props": ["testID": "selectable-text", "selectable": true],
                "children": ["Copy me"],
            ]],
        ])
        controller.view.layoutIfNeeded()

        func find(_ view: UIView) -> UIView? {
            if view.accessibilityIdentifier == "selectable-text" { return view }
            return view.subviews.lazy.compactMap { find($0) }.first
        }

        let text = try XCTUnwrap(find(controller.view) as? UITextView)
        XCTAssertTrue(text.isSelectable)
        XCTAssertFalse(text.isEditable)
        XCTAssertFalse(text.isScrollEnabled)
    }

    func testKeyedRowButtonKeepsItsNativeHitTargetAndDispatchAfterInputReordersRows() async throws {
        let home = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        func find(_ id: String, in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            return view.subviews.lazy.compactMap { find(id, in: $0) }.first
        }
        await displayWait("keyed input mounted") { find("navigation-input-b", in: screen.view) != nil }
        let input = try XCTUnwrap(find("navigation-input-b", in: screen.view) as? UITextField)
        XCTAssertTrue(input.becomeFirstResponder())
        input.text = "draft"
        input.sendActions(for: .editingChanged)
        await displayWait("input-driven keyed reorder") {
            find("navigation-input-c", in: screen.view) != nil
        }
        XCTAssertTrue(input === find("navigation-input-b", in: screen.view))
        let button = try XCTUnwrap(find("navigation-select-b", in: screen.view) as? UIButton)
        let scroll = try XCTUnwrap(find("native-root-scroll", in: screen.view) as? UIScrollView)
        // Becoming first responder animates the scroll view's bounds. During
        // that transition UIKit legitimately keeps the scroll view as the hit
        // target. Sample the retained button after the native geometry settles.
        await displayWait("keyed row keyboard geometry settled", diagnostic: {
            "bounds=\(scroll.bounds), animations=\(scroll.layer.animationKeys() ?? [])"
        }) {
            screen.view.layoutIfNeeded()
            return scroll.layer.animationKeys()?.isEmpty ?? true
        }
        scroll.scrollRectToVisible(button.convert(button.bounds, to: scroll), animated: false)
        window.layoutIfNeeded()
        await renderFrames()
        let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: window)
        let hit = window.hitTest(point, with: nil)
        XCTAssertTrue(hit === button || hit?.isDescendant(of: button) == true,
                      "The retained button's visible center hit \(String(describing: hit)) at \(point), button frame \(button.frame)")
        button.sendActions(for: .touchUpInside)
        await displayWait("retained row button callback") {
            (find("keyed-list-status", in: screen.view) as? UILabel)?.text == "Selected: b"
        }
    }

    func testRepeatedSelectorsRetainDistinctProtocolViewsAcrossReorders() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        func document(_ ids: [String]) -> [String: Any] {
            ["id": "identity-root", "type": "View", "children": ids.map { id in
                ["id": "row-\(id)", "type": "View", "props": ["testID": "repeated-row"],
                 "children": [["id": "input-\(id)", "type": "TextInput", "props": ["testID": "repeated-input", "accessibilityLabel": "\(id) draft"]]]]
            }]
        }
        func matching(_ view: UIView, _ id: String) -> [UIView] {
            (view.accessibilityIdentifier == id ? [view] : []) + view.subviews.flatMap { matching($0, id) }
        }
        controller.render(document(["alpha", "beta"]))
        controller.view.layoutIfNeeded()
        let original = matching(controller.view, "repeated-row")
        XCTAssertEqual(original.count, 2)
        guard original.count == 2 else { return }
        let alpha = original[0]
        let beta = original[1]
        let betaInput = try XCTUnwrap(matching(beta, "repeated-input").first as? UITextField)
        XCTAssertTrue(betaInput.becomeFirstResponder())
        betaInput.text = "Beta private draft"
        betaInput.sendActions(for: .editingChanged)
        controller.render(document(["beta", "alpha"]))
        controller.view.layoutIfNeeded()
        let reordered = matching(controller.view, "repeated-row")
        XCTAssertEqual(reordered.count, 2)
        guard reordered.count == 2 else { return }
        XCTAssertTrue(reordered[0] === beta, "the repeated selector overrode Beta's protocol identity")
        XCTAssertTrue(reordered[1] === alpha, "the repeated selector overrode Alpha's protocol identity")
        XCTAssertTrue(matching(reordered[0], "repeated-input").first === betaInput)
        XCTAssertEqual(betaInput.text, "Beta private draft")
        XCTAssertTrue(betaInput.isFirstResponder, "reordering replaced the focused native input")
    }

    func testCommittedSwipeKeepsTheSystemTabSelectionAnimated() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else { throw XCTSkip("Reduce Motion disables selection animation") }
        await displayWait("adjacent native tab prepared") { self.stack("/details") != nil }
        func image() -> Data? {
            UIGraphicsImageRenderer(bounds: shell.tabBar.bounds).image { _ in
                shell.tabBar.drawHierarchy(in: shell.tabBar.bounds, afterScreenUpdates: false)
            }.pngData()
        }
        let before = try XCTUnwrap(image())
        func animating(_ layer: CALayer) -> Bool {
            !(layer.animationKeys() ?? []).isEmpty || (layer.sublayers ?? []).contains(where: animating)
        }
        drag(-200)
        drag(-200, phase: .ended)
        await displayWait("system selection committed") { self.shell.selectedViewController === self.stack("/details") }
        XCTAssertTrue(animating(shell.tabBar.layer), "selection must animate instead of snapping after the page settles")
        await settle()
        let after = try XCTUnwrap(image())
        XCTAssertNotEqual(before, after, "the system bar must reflect the committed tab")
        XCTAssertTrue(shell.selectedViewController === stack("/details"))
    }

    func testIdlePreparationKeepsSelectionAndCurrentStackIntact() async throws {
        let home = try XCTUnwrap(stack("/"))
        let root = home.topViewController
        await displayWait("adjacent native root prepared while idle") { self.stack("/details") != nil }
        let prepared = try XCTUnwrap(stack("/details"))
        XCTAssertTrue(prepared.view.isHidden)
        XCTAssertFalse(home.view.isHidden)
        XCTAssertTrue(home.topViewController === root)
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertEqual(prepared.view.bounds.size, home.view.bounds.size)
        drag(-150)
        XCTAssertTrue(stack("/details") === prepared)
        drag(-150, phase: .cancelled)
        await settle()
        XCTAssertFalse(home.view.isHidden)
        XCTAssertEqual(CraftChrome.shared.selected, "/")
    }

    func testPreparedTabSkeletonPulsesOnlyWhileItsTabIsShown() async throws {
        await displayWait("adjacent native root prepared while idle") { self.stack("/details") != nil }
        let navigation = try XCTUnwrap(stack("/details"))
        let prepared = try XCTUnwrap(navigation.topViewController as? CraftNativeScreenController)
        // Keep this test's loading tree in place while the real shell sends
        // focus events, instead of letting the compiled Details fixture render.
        prepared.evaluateScript("globalThis.__stxNativeCallback = function() {};")
        prepared.render(["id": "loading", "type": "View", "props": ["testID": "loading", "pulse": true],
                         "style": ["width": 120, "height": 40]])
        func loading(in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == "loading" { return view }
            return view.subviews.compactMap { loading(in: $0) }.first
        }
        let card = try XCTUnwrap(loading(in: prepared.view))
        XCTAssertTrue(navigation.view.isHidden)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"))
        for _ in 0..<2 {
            _ = shell.tabTapped("/details", reselect: false)
            await settle()
            XCTAssertFalse(navigation.view.isHidden)
            XCTAssertEqual(card.layer.animation(forKey: "craft.pulse") != nil, !UIAccessibility.isReduceMotionEnabled)
            _ = shell.tabTapped("/", reselect: false)
            await settle()
            XCTAssertTrue(navigation.view.isHidden)
            XCTAssertNil(card.layer.animation(forKey: "craft.pulse"))
            XCTAssertTrue(navigation.topViewController === prepared)
        }
    }

    private func checkPreparedGuard(background: Bool, coldSwipe: Bool) async throws {
        let originalBackground = CraftNativeScriptThread.isBackground
        CraftNativeScriptThread.isBackground = background
        defer {
            CraftChrome.shared.configure(tabs: CraftHybrid.shared.config.tabs ?? [], selected: "/", splash: false)
            CraftNativeScriptThread.queue.sync {}
            CraftNativeScriptThread.isBackground = originalBackground
        }
        CraftChrome.shared.configure(tabs: [
            CraftConfig.Tab(id: "/", title: "Home"),
            CraftConfig.Tab(id: "/guarded", title: "Guarded"),
        ], selected: "/", splash: false)
        shell = CraftHybridController(config: CraftHybrid.shared.config)
        window.rootViewController = shell
        shell.view.frame = window.bounds
        shell.view.layoutIfNeeded()
        let home = try XCTUnwrap(stack("/"))
        if coldSwipe {
            XCTAssertNil(stack("/guarded"))
            drag(-150)
        } else {
            await displayWait("guarded tab prepared while idle") { self.stack("/guarded") != nil }
        }
        let guarded = try XCTUnwrap(stack("/guarded"))
        let screen = try XCTUnwrap(guarded.viewControllers.first as? CraftNativeScreenController)
        await displayWait("compiled hidden guard mounted") {
            screen.evaluateScript("typeof globalThis.__detailsFocusAtMount")?.toString() == "boolean"
        }
        XCTAssertEqual(screen.evaluateScript("__detailsFocusAtMount")?.toBool(), false)
        XCTAssertEqual(screen.evaluateScript("craft.navigation.isFocused()")?.toBool(), false)
        XCTAssertEqual(home.viewControllers.count, 1, "preparation must not push Login's equivalent over Home")
        XCTAssertEqual(guarded.viewControllers.count, 1)
        // The tab indicator previews the destination while the native Home
        // stack still owns focus and navigation until the swipe commits.
        XCTAssertEqual(CraftChrome.shared.selected, coldSwipe ? "/guarded" : "/")
        if coldSwipe {
            drag(-150, phase: .cancelled)
            await settle()
            XCTAssertEqual(CraftChrome.shared.selected, "/")
            XCTAssertEqual(screen.evaluateScript("craft.navigation.isFocused()")?.toBool(), false)
        }
        XCTAssertTrue(shell.tabTapped("/guarded", reselect: false))
        await displayWait("the guard navigates only when its tab is shown") {
            (guarded.topViewController as? CraftNativeScreenController)?.evaluateScript("craft.route.name")?.toString() == "summary"
        }
        XCTAssertEqual(home.viewControllers.count, 1)
        XCTAssertEqual(guarded.viewControllers.count, 2)
    }

    func testIdlePreparedGuardWaitsForFocusOnMainThread() async throws {
        try await checkPreparedGuard(background: false, coldSwipe: false)
    }

    func testIdlePreparedGuardWaitsForFocusOnScriptThread() async throws {
        try await checkPreparedGuard(background: true, coldSwipe: false)
    }

    func testColdSwipeGuardWaitsForFocusOnMainThread() async throws {
        try await checkPreparedGuard(background: false, coldSwipe: true)
    }

    func testColdSwipeGuardWaitsForFocusOnScriptThread() async throws {
        try await checkPreparedGuard(background: true, coldSwipe: true)
    }

    func testPreparedHiddenScreenCannotReceiveTheVisibleScreensNativeLink() async throws {
        await displayWait("adjacent native root prepared while idle") { self.stack("/details") != nil }
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        let hidden = try XCTUnwrap(stack("/details")?.topViewController as? CraftNativeScreenController)
        let listen = "globalThis.__links = []; craft.deepLinks.onLink(function(link) { __links.push(link.url); });"
        home.evaluateScript(listen)
        hidden.evaluateScript(listen)
        let url = try XCTUnwrap(URL(string: "https://example.com/?nativeFocus=visible"))
        DeepLinkManager.shared.handleURL(url)
        await displayWait("visible native screen receives its link") {
            home.evaluateScript("__links.length")?.toInt32() == 1
        }
        XCTAssertEqual(home.evaluateScript("__links[0]")?.toString(), url.absoluteString)
        XCTAssertEqual(hidden.evaluateScript("__links.length")?.toInt32(), 0)
    }

    func testFirstSwipeMountsAnUnvisitedNativeTabBesideTheCurrentScreen() async throws {
        // Do not yield an idle run-loop turn between constructing this shell
        // and dragging: this explicitly covers the cold fallback as well as
        // the separately tested idle preparation path.
        shell = CraftHybridController(config: CraftHybrid.shared.config)
        window.rootViewController = shell
        shell.view.frame = window.bounds
        shell.view.layoutIfNeeded()
        XCTAssertNil(stack("/details"))
        let width = shell.view.bounds.width
        drag(-150)
        let incoming = try XCTUnwrap(stack("/details"), "a first visit must participate in the interactive transition")
        let outgoing = try XCTUnwrap(stack("/"))
        XCTAssertEqual(incoming.view.frame.minX, width - 150, accuracy: 0.5)
        XCTAssertEqual(outgoing.view.frame.maxX, incoming.view.frame.minX, accuracy: 0.5)
        drag(-150, phase: .cancelled)
        await settle()
    }

    func testFirstPanMovementCancelsAShortDragWithoutAChangedEvent() async throws {
        mountDetails()
        let width = shell.view.bounds.width
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        let distance = width * 0.1
        drag(-distance, phase: .began)
        XCTAssertEqual(details.view.frame.minX, width - distance, accuracy: 0.5,
                       "the first recognized movement must move the incoming native screen")
        drag(-distance, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/", "a short pan without changed events must cancel")
        XCTAssertEqual(home.view.frame.minX, 0, accuracy: 0.5)
        XCTAssertTrue(details.view.isHidden)

        drag(-width * 0.6, phase: .began)
        drag(-width * 0.6, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/details", "the next full pan must still commit")
        XCTAssertEqual(details.view.frame.minX, 0, accuracy: 0.5)
        XCTAssertFalse(details.view.isHidden)
    }

    func testEndedOnlyPanKeepsTheInteractiveCompletionThresholds() async throws {
        mountDetails()
        let width = shell.view.bounds.width
        drag(-width * 0.1, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/", "the fallback must cancel a short slow drag too")

        drag(-width * 0.1, phase: .ended, speed: -900)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/details", "a deliberate fast flick must remain supported")
        let details = try XCTUnwrap(stack("/details"))
        XCTAssertEqual(details.view.frame.minX, 0, accuracy: 0.5)
        XCTAssertFalse(details.view.isHidden)
    }

    func testIncomingTabKeepsItsEdgePastHalfwayInBothDirections() async throws {
        mountDetails()
        let width = shell.view.bounds.width
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        for amount in [CGFloat(150), width * 0.75, width] {
            drag(-amount)
            XCTAssertEqual(details.view.frame.minX, width - amount, accuracy: 0.5)
            XCTAssertEqual(home.view.frame.maxX, details.view.frame.minX, accuracy: 0.5)
            XCTAssertEqual(CraftChrome.shared.tabSwipePosition ?? -1, amount / width, accuracy: 0.001)
        }
        attachFrame("Left swipe beyond halfway")
        drag(-width, phase: .ended)
        await settle()
        XCTAssertTrue(home.view.isHidden)
        XCTAssertFalse(details.view.isHidden)
        XCTAssertEqual(details.view.frame, shell.view.bounds)
        for amount in [CGFloat(150), width * 0.75, width] {
            drag(amount)
            XCTAssertEqual(home.view.frame.maxX, amount, accuracy: 0.5)
            XCTAssertEqual(home.view.frame.maxX, details.view.frame.minX, accuracy: 0.5)
            XCTAssertEqual(CraftChrome.shared.tabSwipePosition ?? -1, 1 - amount / width, accuracy: 0.001)
        }
        attachFrame("Right swipe beyond halfway")
        drag(width, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertNil(CraftChrome.shared.tabSwipePosition)
        XCTAssertFalse(home.view.isHidden)
        XCTAssertEqual(home.view.frame, shell.view.bounds)
    }

    func testReleaseAnimatesToTheDestinationInsteadOfJumping() async throws {
        mountDetails()
        let details = try XCTUnwrap(stack("/details"))
        let width = shell.view.bounds.width
        drag(-width * 0.4)
        let start = details.view.frame.minX
        attachFrame("Incoming native tab follows the finger")
        // A real drag renders before release; beginning and ending in one
        // run-loop turn can otherwise animate from an uncommitted layer.
        await renderFrames()
        let releasedAt = CACurrentMediaTime()
        drag(-width * 0.4, phase: .ended)
        if !UIAccessibility.isReduceMotionEnabled {
            let animation = try XCTUnwrap(details.view.layer.animation(forKey: "position") as? CABasicAnimation,
                                          "UIKit must hand the settle to the native compositor")
            let from = try XCTUnwrap(animation.fromValue as? NSValue).cgPointValue
            let to = try XCTUnwrap(animation.toValue as? NSValue).cgPointValue
            XCTAssertEqual(animation.duration, 0.22, accuracy: 0.001)
            XCTAssertEqual(from.x - to.x, start, accuracy: 0.5)
            XCTAssertEqual(to.x, animation.isAdditive ? 0 : width * 0.5, accuracy: 0.5)
        }
        let sample = expectation(description: "sample a settling animation frame")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            let elapsed = CACurrentMediaTime() - releasedAt
            // A loaded simulator may schedule this after the animation has
            // finished. Its native interpolation was still required above.
            if !UIAccessibility.isReduceMotionEnabled && elapsed < 0.19 {
                let frame = details.view.layer.presentation()?.frame ?? details.view.frame
                XCTAssertGreaterThan(frame.minX, 0.5, "the native transition jumped to its final frame")
                XCTAssertLessThan(frame.minX, start, "the native transition never advanced")
            }
            sample.fulfill()
        }
        await fulfillment(of: [sample], timeout: 15)
        await settle()
        XCTAssertEqual(details.view.frame, shell.view.bounds)
        XCTAssertFalse(details.view.isHidden)
        XCTAssertEqual(CraftChrome.shared.selected, "/details")
    }

    /// Swipe twice in quick succession: the second finger lands while the
    /// first swipe settles. It catches the screens where they are, as a
    /// paging scroll view does, instead of being ignored until the settle
    /// ends, and carries on to the next tab without a jump.
    func testASwipeCatchesTheLastOneWhileItSettlesAndCarriesOn() async throws {
        mountDetails()
        _ = shell.tabTapped("/third", reselect: false)
        _ = shell.tabTapped("/", reselect: false)
        CraftChrome.shared.selected = "/"
        let width = shell.view.bounds.width
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        let third = try XCTUnwrap(stack("/third"))
        drag(-width * 0.6)
        catchableSettle()
        drag(-width * 0.6, phase: .ended, speed: -900)
        await renderFrames()
        drag(0, phase: .began, speed: -600)
        shell.view.layer.speed = 1
        // The first swipe is done (Details is the tab) and nothing moved.
        XCTAssertEqual(CraftChrome.shared.selected, "/details")
        let caughtAt = details.view.frame.minX
        XCTAssertGreaterThan(caughtAt, 0.5, "the settle should still have been under way")
        XCTAssertLessThan(caughtAt, width * 0.4 + 1)
        XCTAssertFalse(home.view.isHidden)
        XCTAssertEqual(home.view.frame.maxX, caughtAt, accuracy: 0.5)
        drag(-150)
        XCTAssertEqual(details.view.frame.minX, caughtAt - 150, accuracy: 0.5)
        XCTAssertEqual(third.view.frame.minX, details.view.frame.maxX, accuracy: 0.5)
        XCTAssertEqual(home.view.frame.maxX, details.view.frame.minX, accuracy: 0.5, "the outgoing screen keeps its place beside Details")
        attachFrame("A caught swipe carrying on to Third")
        drag(-width * 0.6, phase: .ended, speed: -900)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/third")
        XCTAssertFalse(third.view.isHidden)
        XCTAssertTrue(details.view.isHidden)
        XCTAssertTrue(home.view.isHidden)
        XCTAssertEqual(third.view.frame, shell.view.bounds)
    }

    /// The second finger goes back instead: the screen the first swipe was
    /// leaving follows it from exactly where it was.
    func testACaughtSwipeGoesBackFromWhereTheScreensWere() async throws {
        mountDetails()
        let width = shell.view.bounds.width
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        drag(-width * 0.6)
        catchableSettle()
        drag(-width * 0.6, phase: .ended, speed: -900)
        await renderFrames()
        drag(0, phase: .began, speed: 600)
        shell.view.layer.speed = 1
        let caughtAt = details.view.frame.minX
        XCTAssertGreaterThan(caughtAt, 0.5, "the settle should still have been under way")
        drag(120)
        XCTAssertEqual(details.view.frame.minX, caughtAt + 120, accuracy: 0.5)
        XCTAssertEqual(home.view.frame.maxX, details.view.frame.minX, accuracy: 0.5)
        drag(width * 0.6, phase: .ended, speed: 900)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertFalse(home.view.isHidden)
        XCTAssertTrue(details.view.isHidden)
        XCTAssertEqual(home.view.frame, shell.view.bounds)
    }

    /// Caught and let go without moving: the screens finish where they were going.
    func testACaughtSwipeLetGoWithoutMovingFinishesWhereItWasGoing() async throws {
        mountDetails()
        let width = shell.view.bounds.width
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        drag(-width * 0.6)
        catchableSettle()
        drag(-width * 0.6, phase: .ended, speed: -900)
        await renderFrames()
        drag(0, phase: .began)
        shell.view.layer.speed = 1
        drag(0, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/details")
        XCTAssertFalse(details.view.isHidden)
        XCTAssertTrue(home.view.isHidden)
        XCTAssertEqual(details.view.frame, shell.view.bounds)
    }

    func testShortAndSystemCancelledSwipesRestoreBothStacksAndSelection() async throws {
        mountDetails()
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        for phase in [UIGestureRecognizer.State.ended, .cancelled, .failed] {
            drag(-50)
            drag(-50, phase: phase)
            await settle()
            XCTAssertEqual(CraftChrome.shared.selected, "/")
            XCTAssertFalse(home.view.isHidden)
            XCTAssertTrue(details.view.isHidden)
            XCTAssertEqual(home.view.frame, shell.view.bounds)
            XCTAssertEqual(details.view.frame, shell.view.bounds)
        }
    }

    func testReversingTheDragNeverExposesTheBackgroundOrSelectsTheWrongTab() async throws {
        mountDetails()
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        drag(-150)
        drag(70)
        XCTAssertEqual(home.view.frame.minX, 0, accuracy: 0.5)
        XCTAssertEqual(details.view.frame.minX, shell.view.bounds.width, accuracy: 0.5)
        drag(70, phase: .ended, speed: 800)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertEqual(home.view.frame, shell.view.bounds)
    }

    func testTabTapDuringSettlingWinsOverTheSwipeCompletion() async throws {
        mountDetails()
        let home = try XCTUnwrap(stack("/"))
        let details = try XCTUnwrap(stack("/details"))
        for path in ["/", "/third", "/details"] {
            _ = shell.tabTapped("/", reselect: false)
            CraftChrome.shared.selected = "/"
            drag(-shell.view.bounds.width * 0.4)
            drag(-shell.view.bounds.width * 0.4, phase: .ended)
            let tab = try XCTUnwrap(CraftChrome.shared.tabs.first { $0.id == path })
            CraftChrome.shared.tap(tab)
            let selected = try XCTUnwrap(stack(path))
            XCTAssertFalse(selected.view.isHidden, "the newer tab tap must take effect immediately")
            XCTAssertEqual(selected.view.frame, shell.view.bounds)
            XCTAssertTrue(selected.view.layer.animationKeys()?.isEmpty ?? true)
            await settle()
            XCTAssertEqual(CraftChrome.shared.selected, path, "a completed swipe overrode the newer tab tap")
            XCTAssertEqual(home.view.isHidden, path != "/")
            XCTAssertEqual(details.view.isHidden, path != "/details")
            XCTAssertEqual(selected.view.frame, shell.view.bounds)
        }
    }

    /// A gate that starts a signed-out launch on its sign-in screen built
    /// the first tab's stack with sign-in at its root. Sign-in then going to
    /// the tab (`navigate('/', { replace: true })`) popped to that root and
    /// left the person on sign-in, with no tab bar and no Back.
    func testGoingToATabWhoseStackStartedElsewhereShowsTheTabsOwnScreen() async throws {
        let hybrid = CraftHybrid.shared
        let start = hybrid.startPath
        hybrid.startPath = "/linked-details"
        defer { hybrid.startPath = start }
        let signedOut = CraftHybridController(config: hybrid.config)
        window.rootViewController = signedOut
        shell = signedOut
        signedOut.view.frame = window.bounds
        signedOut.view.layoutIfNeeded()
        await renderFrames()
        let home = try XCTUnwrap(signedOut.children.compactMap { $0 as? UINavigationController }.first { !$0.view.isHidden })
        XCTAssertEqual((home.viewControllers.first as? CraftNativeScreenController)?.routeParams["path"] as? String, "/linked-details", "started on the sign-in stand-in")

        signedOut.showNative(path: "/", replace: true)
        await renderFrames()
        XCTAssertEqual(home.viewControllers.count, 1)
        let root = try XCTUnwrap(home.viewControllers.first as? CraftNativeScreenController)
        XCTAssertEqual(root.routeParams["path"] as? String, "/", "the tab's own screen, not the one it started on")
        XCTAssertEqual(CraftChrome.shared.visiblePath, "/")
        XCTAssertFalse(CraftChrome.shared.hiddenByScreen)

        // From then on the tab is an ordinary one: its root is kept.
        signedOut.showNative(path: "/", replace: false)
        await renderFrames()
        XCTAssertTrue(home.viewControllers.first === root)
    }

    func testOpeningNativeTabsDeliversQueryAndPropsToRetainedRoots() async throws {
        _ = shell.tabTapped("/details", reselect: false)
        await renderFrames()
        let details = try XCTUnwrap(stack("/details"))
        let root = try XCTUnwrap(details.viewControllers.first as? CraftNativeScreenController)
        _ = shell.tabTapped("/", reselect: false)
        shell.open("/details?subscription=7", props: ["source": "checkout"])
        await renderFrames()
        XCTAssertEqual(CraftChrome.shared.selected, "/details")
        XCTAssertTrue(details.viewControllers.first === root)
        XCTAssertEqual(root.routeParams["subscription"] as? String, "7")
        XCTAssertEqual(root.routeProps["source"] as? String, "checkout")

        shell.open("/details?subscription=8")
        await renderFrames()
        XCTAssertTrue(details.viewControllers.first === root)
        XCTAssertEqual(root.routeParams["subscription"] as? String, "8")
        XCTAssertTrue(root.routeProps.isEmpty)

        shell.open("/details", props: ["source": "billing"])
        await renderFrames()
        XCTAssertNil(root.routeParams["subscription"])
        XCTAssertEqual(root.routeProps["source"] as? String, "billing")
    }

    func testCompactTabAccessoryKeepsFiveTabsAndAnIconOnlyTrailingButton() async throws {
        let home = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        shell.view.layoutIfNeeded()
        let originalSafeArea = screen.view.safeAreaInsets.bottom
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',badge:'3',iconOnly:true,companions:[{path:'/linked-details',title:'Nutrition',symbol:'fork.knife',accessibilityLabel:'Food log'}]}})")
        await displayWait("compact accessory appears") { CraftChrome.shared.tabAccessory?.iconOnly == true }
        shell.view.layoutIfNeeded()
        func accessory(_ view: UIView) -> UIButton? {
            if let button = view as? UIButton, button.accessibilityIdentifier == "craft-tab-accessory" { return button }
            return view.subviews.compactMap { accessory($0) }.first
        }
        let button = try XCTUnwrap(accessory(shell.view))
        XCTAssertEqual(button.frame.width, 48, accuracy: 0.5)
        XCTAssertGreaterThan(button.frame.minX, shell.view.bounds.midX)
        XCTAssertNil(button.configuration?.title)
        XCTAssertNil(button.configuration?.subtitle)
        XCTAssertEqual(button.accessibilityLabel, "Messages")
        XCTAssertEqual(button.accessibilityValue, "3")
        func companion(_ view: UIView) -> UIButton? {
            if let button = view as? UIButton, button.accessibilityIdentifier == "craft-tab-companion:/linked-details" { return button }
            return view.subviews.compactMap { companion($0) }.first
        }
        let food = try XCTUnwrap(companion(shell.view))
        XCTAssertEqual(food.accessibilityLabel, "Food log")
        XCTAssertEqual(food.frame.width, 48, accuracy: 0.5)
        XCTAssertLessThan(food.frame.maxX, button.frame.minX)
        XCTAssertEqual(food.frame.minY, button.frame.minY, accuracy: 0.5)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.companions.first?.id, "/linked-details")
        food.sendActions(for: .touchUpInside)
        await displayWait("companion opens its own destination") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/linked-details"
        }
        home.popViewController(animated: false)
        await displayWait("return restores both floating actions") { companion(self.shell.view) != nil }
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0, "a floating action must not reserve a full-width shelf")
        XCTAssertEqual(screen.view.safeAreaInsets.bottom, originalSafeArea, accuracy: 0.5)
        XCTAssertEqual(shell.viewControllers?.count, 5)
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            XCTAssertNil(shell.bottomAccessory)
            XCTAssertEqual(shell.tabBarMinimizeBehavior, .never)
        }
#endif
        button.sendActions(for: .touchUpInside)
        await displayWait("compact action opens its destination") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/capabilities"
        }
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
        home.popViewController(animated: false)
        await displayWait("return restores the compact action") { CraftChrome.shared.tabAccessory?.iconOnly == true }
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("compact accessory clears") { CraftChrome.shared.tabAccessory == nil }
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
    }

    func testGroupedAccessorySharesOneMaterialAndRetainsActionsAcrossLayoutChanges() async throws {
        let home = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left'}})")
        await displayWait("standard shelf is installed") { CraftChrome.shared.tabAccessory?.iconOnly == false }
        await renderFrames()
        func button(_ id: String, in view: UIView) -> UIButton? {
            if let found = view as? UIButton, found.accessibilityIdentifier == id { return found }
            return view.subviews.compactMap { button(id, in: $0) }.first
        }
        func apply(_ layout: String) async {
            screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',badge:'3',layout:'\(layout)',companions:[{path:'/add',title:'Add',symbol:'plus',menu:[{path:'/linked-details',title:'Workout'}]}]}})")
            await displayWait("group layout updates") { CraftChrome.shared.tabAccessory?.accessoryLayout == layout }
            await renderFrames()
            shell.view.layoutIfNeeded()
        }
        await apply("vertical")
        let add = try XCTUnwrap(button("craft-tab-companion:/add", in: shell.view))
        let messages = try XCTUnwrap(button("craft-tab-accessory", in: shell.view))
        XCTAssertNotNil(messages.window)
        XCTAssertEqual(add.frame.minX, messages.frame.minX, accuracy: 0.5)
        XCTAssertEqual(add.frame.maxY, messages.frame.minY, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(add.frame.height, 44)
        XCTAssertEqual(messages.accessibilityValue, "3")
        XCTAssertNotNil(messages.configuration?.image, "the primary action must have a visible native symbol")
        XCTAssertNotNil(add.configuration?.image, "the companion must have a visible native symbol")
        // Grouped symbols are 15 points at medium weight, inside actions that
        // keep their 48 by 52. The comparison tells sizes apart.
        let groupedSymbol = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        XCTAssertNotEqual(groupedSymbol, UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))
        XCTAssertEqual(messages.configuration?.preferredSymbolConfigurationForImage, groupedSymbol)
        XCTAssertEqual(add.configuration?.preferredSymbolConfigurationForImage, groupedSymbol)
        XCTAssertTrue(add.showsMenuAsPrimaryAction)
        XCTAssertEqual((add.menu?.children.first as? UIAction)?.title, "Workout")
        // One control: both actions live inside the shared surface, which
        // takes their touches, fits them exactly and draws no divider.
        let material = try XCTUnwrap(shell.view.subviews.compactMap { $0 as? UIVisualEffectView }.first { !$0.isHidden && add.isDescendant(of: $0) && messages.isDescendant(of: $0) })
        XCTAssertTrue(messages.superview === material.contentView, "UIKit must not take the floating button back into its old shelf")
        XCTAssertTrue(material.superview === shell.view)
        XCTAssertTrue(material.isUserInteractionEnabled)
        XCTAssertEqual(material.frame.width, 48, accuracy: 0.5)
        XCTAssertEqual(material.frame.height, add.frame.height + messages.frame.height, accuracy: 0.5)
        XCTAssertEqual(material.contentView.subviews.filter { !($0 is UIButton) }.count, 0)
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            XCTAssertTrue((material.effect as? UIGlassEffect)?.isInteractive == true)
            XCTAssertFalse(material.clipsToBounds)
        } else {
            XCTAssertEqual(material.layer.cornerRadius, 24)
        }
#endif
        XCTAssertEqual(shell.view.subviews.compactMap { $0 as? UIVisualEffectView }.filter { !$0.isHidden }.count, 1)
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
        // Maps' proportions: the first and last symbols sit at the centres
        // of the capsule's round ends, 55 points apart.
        XCTAssertEqual(material.frame.height, 103, accuracy: 0.5)
        XCTAssertEqual(add.convert(add.imageView?.frame ?? .zero, to: material).midY, 24, accuracy: 1)
        XCTAssertEqual(messages.convert(messages.imageView?.frame ?? .zero, to: material).midY, 79, accuracy: 1)
        // Off, an action is the label colour; on, it takes the tint, fills
        // its symbol and says so to VoiceOver, whatever screen is showing.
        XCTAssertEqual(messages.tintColor, .label)
        XCTAssertFalse(messages.accessibilityTraits.contains(.selected))
        let outline = messages.configuration?.image
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'message',badge:'3',layout:'vertical',selected:true,companions:[{path:'/add',title:'Add',symbol:'plus',menu:[{path:'/linked-details',title:'Workout'}]}]}})")
        await displayWait("the primary action turns on") { CraftChrome.shared.tabAccessory?.active == true && messages.accessibilityTraits.contains(.selected) }
        XCTAssertNotEqual(messages.tintColor, .label)
        XCTAssertEqual(messages.tintColor, shell.tabBar.tintColor)
        XCTAssertEqual(messages.configuration?.image, UIImage(systemName: "message.fill"))
        XCTAssertNotEqual(messages.configuration?.image, outline)
        XCTAssertEqual(add.tintColor, .label)
        await apply("horizontal")
        XCTAssertFalse(messages.accessibilityTraits.contains(.selected))
        XCTAssertTrue(button("craft-tab-companion:/add", in: shell.view) === add)
        XCTAssertTrue(button("craft-tab-accessory", in: shell.view) === messages)
        XCTAssertEqual(add.frame.minY, messages.frame.minY, accuracy: 0.5)
        XCTAssertEqual(add.frame.maxX, messages.frame.minX, accuracy: 0.5)
        XCTAssertEqual(material.frame.height, 48, accuracy: 0.5)
        // Separate actions leave the shared surface for the shell again.
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'message',iconOnly:true,companions:[{path:'/add',title:'Add',symbol:'plus',menu:[{path:'/linked-details',title:'Workout'}]}]}})")
        await displayWait("group separates") { CraftChrome.shared.tabAccessory?.accessoryLayout == nil && add.superview === self.shell.view }
        XCTAssertTrue(messages.superview === shell.view)
        XCTAssertFalse(material.isUserInteractionEnabled)
        // A separate action keeps the bar-button size and weight.
        let separateSymbol = UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        XCTAssertEqual(messages.configuration?.preferredSymbolConfigurationForImage, separateSymbol)
        XCTAssertEqual(add.configuration?.preferredSymbolConfigurationForImage, separateSymbol)
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("group material is removed") { CraftChrome.shared.tabAccessory == nil && (material.isHidden || material.superview == nil) }
    }

    /// #523: compact actions float over the trailing end of whatever scrolls
    /// behind them, and nothing was reserved, so the last rows of a screen
    /// could not be brought out from under them.
    func testCompactActionsGiveTheScrollBehindThemRoomAtItsEnd() async throws {
        let home = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        func find(_ id: String, in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            return view.subviews.lazy.compactMap { find(id, in: $0) }.first
        }
        let scroll = try XCTUnwrap(find("native-root-scroll", in: screen.view) as? UIScrollView)
        let window = try XCTUnwrap(shell.view.window)
        let material = { () -> UIVisualEffectView? in
            self.shell.view.subviews.compactMap { $0 as? UIVisualEffectView }.first { !$0.isHidden && $0.superview === self.shell.view }
        }
        /// Where the content ends, in the window, scrolled as far as it goes.
        func contentEnd() async -> CGFloat {
            scroll.layoutIfNeeded()
            let furthest = max(-scroll.adjustedContentInset.top, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
            scroll.setContentOffset(CGPoint(x: 0, y: furthest), animated: false)
            await renderFrames()
            return scroll.convert(CGPoint(x: 0, y: scroll.contentSize.height), to: window).y
        }
        func group(_ layout: String) -> String {
            "craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',layout:'\(layout)',companions:[{path:'/add',title:'Add',symbol:'plus'}]}})"
        }
        let bar = shell.tabBar.convert(shell.tabBar.bounds, to: window).minY

        // Nothing floats: the content ends where UIKit's own inset puts it,
        // at the top of the tab bar or a little above a floating one. What
        // UIKit already keeps clear above the bar is not asked for twice.
        XCTAssertNil(CraftChrome.shared.floatingActions)
        XCTAssertEqual(scroll.contentInset.bottom, 0, accuracy: 0.5)
        let plainEnd = await contentEnd()
        // The first scroll can collapse UIKit's large title. Compare the
        // accessory against this scrolled baseline, not the pre-scroll frame.
        let viewport = scroll.frame
        let kept = bar - plainEnd
        XCTAssertGreaterThanOrEqual(kept, -0.5)
        XCTAssertLessThan(kept, 40)

        // The screen's script hears where they float, for what does not scroll.
        screen.evaluateScript("""
            globalThis.__floating = [];
            const previous = globalThis.__stxNativeCallback;
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'CRAFT_EVENT' && message.payload.event === 'craftFloatingActionsLayout') __floating.push(message.payload.detail);
                if (typeof previous === 'function') return previous(json);
            };
        """)
        func floating() -> [String: Any]? {
            screen.evaluateScript("__floating[__floating.length - 1]")?.toDictionary() as? [String: Any]
        }

        // A vertical group of two: 103 points of capsule, 10 above the bar.
        screen.evaluateScript(group("vertical"))
        await displayWait("the scroll view clears a vertical group") { CraftChrome.shared.floatingActions != nil && abs(scroll.contentInset.bottom - (113 - kept)) <= 1 }
        let capsule = try XCTUnwrap(material())
        let actions = try XCTUnwrap(CraftChrome.shared.floatingActions)
        XCTAssertEqual(actions, shell.view.convert(capsule.frame, to: window).integral)
        XCTAssertEqual(bar - actions.minY, 113, accuracy: 1)
        let clearedEnd = await contentEnd()
        XCTAssertEqual(clearedEnd, actions.minY, accuracy: 1, "the last content must come out from under the actions, and no further")
        // Room at the end, and nothing else: the page still scrolls behind
        // the actions, in the viewport and the safe area it had.
        XCTAssertEqual(scroll.frame, viewport)
        XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
        XCTAssertEqual(screen.additionalSafeAreaInsets.bottom, 0)
        let inScreen = screen.view.convert(actions, from: nil).integral
        await displayWait("the screen's script hears where the group floats") { (floating()?["frame"] as? [String: Any])?["y"] as? Int == Int(inScreen.minY) }
        XCTAssertEqual(floating()?["height"] as? Int, Int((screen.view.bounds.maxY - inScreen.minY).rounded()))
        XCTAssertEqual((floating()?["frame"] as? [String: Any])?["width"] as? Int, Int(inScreen.width))

        // A horizontal group reaches 58 points up, and the room follows it.
        screen.evaluateScript(group("horizontal"))
        await displayWait("the scroll view clears a horizontal group") { abs(scroll.contentInset.bottom - (58 - kept)) <= 1 }
        XCTAssertEqual(bar - (try XCTUnwrap(CraftChrome.shared.floatingActions)).minY, 58, accuracy: 1)

        // Separate compact actions: 48 points, 8 above the bar, all of them.
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',iconOnly:true,companions:[{path:'/add',title:'Add',symbol:'plus'}]}})")
        await displayWait("the scroll view clears separate actions") { abs(scroll.contentInset.bottom - (56 - kept)) <= 1 }
        XCTAssertGreaterThan(try XCTUnwrap(CraftChrome.shared.floatingActions).width, 100, "the companion beside the action is part of what floats")

        // A full-width shelf is reserved for by the safe area, not here.
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left'}})")
        await displayWait("a shelf leaves the scroll view's own inset alone") { CraftChrome.shared.floatingActions == nil && scroll.contentInset.bottom < 0.5 }

        // Back to a group, then nothing: the room goes with the actions.
        screen.evaluateScript(group("vertical"))
        await displayWait("the room returns with the group") { abs(scroll.contentInset.bottom - (113 - kept)) <= 1 }
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
        await displayWait("the room goes with the actions") { CraftChrome.shared.floatingActions == nil && scroll.contentInset.bottom < 0.5 }
        await displayWait("the screen's script hears that nothing floats") { floating()?["height"] as? Int == 0 && floating()?["frame"] is NSNull }
        let restoredEnd = await contentEnd()
        XCTAssertEqual(restoredEnd, plainEnd, accuracy: 1)
    }

    func testCompactAccessoryModeChangesKeepNativeAndWebInsetsAtTheTabBar() async throws {
        final class PageLoad: NSObject, WKNavigationDelegate {
            let finished = XCTestExpectation(description: "layout observer page loaded")
            func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished.fulfill() }
        }
        let home = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: screen.view.bounds.width, height: 120))
        // Exercise a real foreground web view. An unattached zero-sized page
        // can lose its WebContent process's foreground lifecycle assertion.
        screen.view.addSubview(page)
        defer { page.removeFromSuperview() }
        XCTAssertNotNil(page.window)
        let load = PageLoad()
        page.navigationDelegate = load
        page.loadHTMLString("<!doctype html><html><body>Layout observer</body></html>", baseURL: nil)
        // A cold simulator can take over 30 seconds to launch WebContent and
        // its GPU process. Keep readiness separate from the inset assertions.
        await fulfillment(of: [load.finished], timeout: 60)
        let previousWebView = CraftChrome.shared.webView
        CraftChrome.shared.webView = page
        defer { CraftChrome.shared.webView = previousWebView }
        // Repeated full-width -> compact -> absent transitions must remove
        // UIKit's accessory container and any old manually reserved shelf.
        for _ in 0..<2 {
            screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',badge:'3'}})")
            await displayWait("standard accessory") { CraftChrome.shared.tabAccessory?.iconOnly == false }
            await renderFrames()
#if compiler(>=6.2)
            if #available(iOS 26.0, *) { XCTAssertNotNil(shell.bottomAccessory) }
            else { XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 44) }
#else
            XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 44)
#endif
            screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',badge:'3',iconOnly:true}})")
            await displayWait("floating accessory") { CraftChrome.shared.tabAccessory?.iconOnly == true }
            await renderFrames()
            XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
#if compiler(>=6.2)
            if #available(iOS 26.0, *) { XCTAssertNil(shell.bottomAccessory) }
#endif
            let height = try await page.evaluateJavaScript("parseFloat(document.documentElement.style.getPropertyValue('--craft-tab-bar-height'))")
            let expected = max(0, shell.view.bounds.maxY - shell.tabBar.frame.minY).rounded()
            XCTAssertEqual(try XCTUnwrap(height as? Double), Double(expected), accuracy: 0.5, "web content must not reserve the floating action's height either")
            // A page that ends above the action is not under it.
            let above = try await floatingActionsHeight(page)
            XCTAssertEqual(above, 0, accuracy: 0.5)
            // A page reaching down under the action is told how far it reaches,
            // apart from the bar's height (#523): it has no scroll view to pad.
            let actions = try XCTUnwrap(CraftChrome.shared.floatingActions)
            page.frame = screen.view.bounds
            CraftChrome.shared.publishLayout()
            await renderFrames()
            let reach = (page.convert(page.bounds, to: nil).maxY - actions.minY).rounded()
            XCTAssertGreaterThan(reach, expected, "the action floats above the bar")
            let under = try await floatingActionsHeight(page)
            XCTAssertEqual(under, Double(reach), accuracy: 0.5)
            page.frame = CGRect(x: 0, y: 0, width: screen.view.bounds.width, height: 120)
            screen.evaluateScript("craft.navigation.setOptions({tabAccessory:null})")
            await displayWait("accessory removed") { CraftChrome.shared.tabAccessory == nil }
            await renderFrames()
            XCTAssertEqual(home.additionalSafeAreaInsets.bottom, 0)
            page.frame = screen.view.bounds
            CraftChrome.shared.publishLayout()
            await renderFrames()
            let gone = try await floatingActionsHeight(page)
            XCTAssertEqual(gone, 0, accuracy: 0.5, "nothing floats once the accessory is gone")
            page.frame = CGRect(x: 0, y: 0, width: screen.view.bounds.width, height: 120)
        }
    }

    private func floatingActionsHeight(_ page: WKWebView) async throws -> Double {
        let value = try await page.evaluateJavaScript("parseFloat(document.documentElement.style.getPropertyValue('--craft-floating-actions-height'))")
        return try XCTUnwrap(value as? Double)
    }

    func testTabAccessoryRoutePushesAndRestoresTheSelectedNativeStack() async throws {
        shell.open("/linked-details")
        let home = try XCTUnwrap(stack("/"))
        await displayWait("details push completed") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/linked-details"
        }
        XCTAssertTrue(CraftHybrid.shared.controller === shell)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")
        CraftHybrid.shared.open("/capabilities")
        await displayWait("the accessory path reaches its native screen") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/capabilities"
        }
        XCTAssertEqual(home.viewControllers.count, 3)
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertNil(CraftChrome.shared.tabAccessory)
        home.popViewController(animated: false)
        await renderFrames()
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")
        home.popViewController(animated: false)
        await renderFrames()
        XCTAssertNil(CraftChrome.shared.tabAccessory)
    }

    /// Two screens in one stack that both put the bar away: an inbox with
    /// `tabBarHiddenWhenPushed`, and the conversation pushed from it with
    /// `tabBarHidden`. Going back, the conversation brought the bar back as
    /// it left, and the inbox put it away again once it was on screen: the
    /// bar and the floating actions slid in for the length of the pop, and
    /// stayed for the whole of a back-swipe (#530).
    func testPoppingBetweenTwoScreensThatHideTheBarNeverShowsIt() async throws {
        let home = try XCTUnwrap(stack("/"))
        shell.open("/linked-details")
        await displayWait("the inbox is pushed") {
            home.transitionCoordinator == nil && home.viewControllers.count == 2
        }
        let inbox = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        inbox.evaluateScript("craft.navigation.setOptions({tabBarHiddenWhenPushed:true})")
        await displayWait("the pushed inbox puts the bar away") { CraftChrome.shared.hiddenByScreen }
        CraftHybrid.shared.open("/capabilities")
        await displayWait("the conversation is pushed") {
            home.transitionCoordinator == nil && home.viewControllers.count == 3
        }
        let conversation = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        conversation.evaluateScript("craft.navigation.setOptions({tabBarHidden:true})")
        await displayWait("the conversation keeps the bar away") { CraftChrome.shared.hiddenByScreen }
        await renderFrames()
        XCTAssertFalse(CraftChrome.shared.tabBarVisible)

        // Every value the bar's visibility takes from here to the end of the pop.
        var shown: [Bool] = []
        let watching = CraftChrome.shared.$tabBarVisible.dropFirst().sink { shown.append($0) }
        home.popViewController(animated: true)
        await displayWait("the pop to the inbox completed") {
            home.transitionCoordinator == nil && home.topViewController === inbox
        }
        await renderFrames()
        watching.cancel()
        XCTAssertEqual(shown.filter { $0 }, [], "the bar was brought back on the way to a screen that hides it")
        XCTAssertTrue(CraftChrome.shared.hiddenByScreen)
        XCTAssertFalse(CraftChrome.shared.tabBarVisible)

        // On to the first screen, which wants its bar: it comes back.
        home.popViewController(animated: false)
        await displayWait("the bar returns for the screen that shows it") {
            home.transitionCoordinator == nil && !CraftChrome.shared.hiddenByScreen
        }
        XCTAssertTrue(CraftChrome.shared.tabBarVisible)
    }

    // #526: a path opened as a cover comes up over the tab bar and the
    // floating actions, in a stack of its own, and closes back to the screen
    // underneath as it was left. Until then `navigation.open` could only push.

    private func cover() -> CraftNativeCoverNavigationController? { shell.coverStack }

    private func awaitCover(_ description: String) async throws -> CraftNativeCoverNavigationController {
        await displayWait(description) { [self] in
            guard let cover = shell.coverStack else { return false }
            return shell.presentedViewController === cover && cover.transitionCoordinator == nil && !cover.isBeingPresented
                && cover.viewIfLoaded?.window != nil
        }
        return try XCTUnwrap(shell.coverStack)
    }

    private func awaitNoCover(_ description: String) async {
        await displayWait(description) { [self] in shell.coverStack == nil && shell.presentedViewController == nil }
    }

    /// Waits for `screen` to refuse a removal after `previous`, and checks it
    /// heard `action`; returns the refusal's id.
    private func refusal(_ screen: CraftNativeScreenController, _ action: String, after previous: String?,
                         line: UInt = #line) async throws -> String {
        await displayWait("\(action) is refused") { screen.blockedRemovalRequest.map { $0.id != previous } ?? false }
        let request = try XCTUnwrap(screen.blockedRemovalRequest, line: line)
        XCTAssertEqual(request.action, action, line: line)
        return request.id
    }

    /// `preventRemove` (#594): a screen mid-upload, which leaving would cancel,
    /// stays whichever way it is asked to go, hears what was tried, and can
    /// carry the latest attempt through.
    func testAScreenThatPreventsRemovalStaysUntilItProceeds() async throws {
        let home = try XCTUnwrap(stack("/"))
        shell.open("/linked-details")
        await displayWait("the busy screen is pushed") { home.transitionCoordinator == nil && home.viewControllers.count == 2 }
        let busy = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        busy.evaluateScript("craft.navigation.setOptions({preventRemove:true})")
        await displayWait("the option reaches the screen") { busy.preventRemove }
        func stays(_ what: String, line: UInt = #line) {
            XCTAssertEqual(home.viewControllers.count, 2, "\(what): nothing was removed", line: line)
            XCTAssertTrue(home.topViewController === busy, line: line)
        }

        // Back, from the bar or the system, and the screen's own back().
        _ = home.popViewController(animated: false)
        let back = try await refusal(busy, "back", after: nil)
        stays("Back")
        busy.evaluateScript("craft.navigation.back()")
        let scripted = try await refusal(busy, "back", after: back)
        stays("navigation.back()")
        let swipe = try XCTUnwrap(home.interactivePopGestureRecognizer)
        XCTAssertFalse(shell.gestureRecognizerShouldBegin(swipe), "no back-swipe begins on it")
        let swiped = try await refusal(busy, "back", after: scripted)
        XCTAssertFalse(shell.gestureRecognizerShouldBegin(swipe))
        await renderFrames()
        XCTAssertEqual(busy.blockedRemovalRequest?.id, swiped, "one refusal per swipe")
        stays("a back-swipe")
        // The tab tapped again, and a link to the tab's own path.
        XCTAssertFalse(shell.tabTapped("/", reselect: true))
        let reselect = try await refusal(busy, "tabReselect", after: swiped)
        stays("tab re-tap")
        shell.open("/")
        let link = try await refusal(busy, "open", after: reselect)
        stays("a link to the tab")
        await renderFrames()
        stays("after the frames settle")

        // Only the latest refusal can be carried through: the screen agreed
        // to the link, so the tab goes back to its root.
        busy.proceedWithBlockedRemoval(back)
        await renderFrames()
        stays("a stale proceed")
        busy.proceedWithBlockedRemoval(link)
        await displayWait("the agreed removal happens") { home.transitionCoordinator == nil && home.viewControllers.count == 1 }
        XCTAssertNil(busy.blockedRemovalRequest)

        // With the option cleared, Back is ordinary again.
        shell.open("/linked-details")
        await displayWait("pushed again") { home.transitionCoordinator == nil && home.viewControllers.count == 2 }
        let again = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        again.evaluateScript("craft.navigation.setOptions({preventRemove:true})")
        await displayWait("busy again") { again.preventRemove }
        again.evaluateScript("craft.navigation.setOptions({preventRemove:false})")
        await displayWait("no longer busy") { !again.preventRemove }
        _ = home.popViewController(animated: false)
        await displayWait("an ordinary Back") { home.viewControllers.count == 1 }
        XCTAssertNil(again.blockedRemovalRequest)
    }

    func testACoverWhoseScreenPreventsRemovalStaysUp() async throws {
        defer { CraftRemovalGuard.bypassing { shell.dismissCover(animated: false) } }
        shell.open("/linked-details", presentation: "cover")
        let cover = try await awaitCover("the busy screen comes up as a cover")
        let busy = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        busy.evaluateScript("craft.navigation.setOptions({preventRemove:true})")
        await displayWait("the option reaches the screen") { busy.preventRemove }

        _ = cover.popViewController(animated: false)
        let close = try await refusal(busy, "closeCover", after: nil)
        XCTAssertTrue(shell.coverStack === cover, "its close button does not take it down")
        shell.open("/")
        let link = try await refusal(busy, "open", after: close)
        await renderFrames()
        XCTAssertTrue(shell.coverStack === cover, "nor does a link to a tab under it")
        busy.proceedWithBlockedRemoval(link)
        await awaitNoCover("the agreed link closes the cover")
    }

    func testAPathOpenedAsACoverGetsItsOwnStackOverTheTabs() async throws {
        defer { shell.dismissCover(animated: false) }
        let home = try XCTUnwrap(stack("/"))
        let under = try XCTUnwrap(home.topViewController)
        shell.open("/linked-details", presentation: "cover")
        let cover = try await awaitCover("the inbox comes up as a cover")
        XCTAssertEqual(cover.modalPresentationStyle, .fullScreen, "over the tab bar and the floating actions")
        XCTAssertEqual(cover.viewControllers.count, 1)
        XCTAssertEqual(home.viewControllers.count, 1, "nothing was pushed in the tab")
        XCTAssertTrue(home.topViewController === under)
        let inbox = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        XCTAssertTrue(shell.isFocusedScreen(inbox))

        // Its first screen has a bar, and a close button where Back would be.
        await displayWait("the cover's first screen keeps its bar") { !cover.isNavigationBarHidden }
        let close = try XCTUnwrap(inbox.navigationItem.leftBarButtonItems?.first)
        XCTAssertEqual(close.accessibilityIdentifier, "nav-back")
        XCTAssertEqual(close.accessibilityLabel, "Close")

        // Asked for again while it is up: the same cover, not a second one.
        shell.open("/linked-details", presentation: "cover")
        await renderFrames()
        XCTAssertTrue(shell.coverStack === cover)
        XCTAssertEqual(cover.viewControllers.count, 1)

        // A path opened from here pushes inside the cover, with or without
        // the option, and Back there is the usual one.
        shell.open("/capabilities")
        await displayWait("a path opened from the cover pushes inside it") {
            cover.transitionCoordinator == nil && cover.viewControllers.count == 2
        }
        XCTAssertEqual(home.viewControllers.count, 1)
        let conversation = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        XCTAssertNotEqual(conversation.navigationItem.leftBarButtonItems?.first?.accessibilityLabel, "Close")
        conversation.evaluateScript("craft.navigation.back()")
        await displayWait("Back inside the cover pops inside it") {
            cover.transitionCoordinator == nil && cover.viewControllers.count == 1
        }
        XCTAssertTrue(shell.coverStack === cover)

        // Back at its first screen closes it; underneath is as it was left.
        inbox.evaluateScript("craft.navigation.back()")
        await awaitNoCover("Back at the cover's first screen closes it")
        await displayWait("the cover's screens are taken down with it") { inbox.runtimeDisposed }
        XCTAssertEqual(home.viewControllers.count, 1)
        XCTAssertTrue(home.topViewController === under)
        XCTAssertTrue(shell.isFocusedScreen(try XCTUnwrap(under as? CraftNativeScreenController)))
    }

    func testACoversScriptCanLeaveAndOpenTheNextScreen() async throws {
        defer { shell.dismissCover(animated: false) }
        let home = try XCTUnwrap(stack("/"))
        shell.open("/linked-details", presentation: "cover")
        let cover = try await awaitCover("the form comes up as a cover")
        let form = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        // What a finished form does: both in one step.
        form.evaluateScript("craft.navigation.back(); craft.navigation.open('/capabilities')")
        await awaitNoCover("the form closes")
        await displayWait("the next screen is pushed under it") {
            home.transitionCoordinator == nil && home.viewControllers.count == 2
        }
    }

    func testACoverClosesFromItsButtonAndGivesWayToATab() async throws {
        defer { shell.dismissCover(animated: false) }
        let home = try XCTUnwrap(stack("/"))
        shell.open("/linked-details", presentation: "cover")
        var cover = try await awaitCover("the cover is up")
        let inbox = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        await displayWait("the close button is drawn") { inbox.navigationItem.leftBarButtonItems?.first != nil }
        let close = try XCTUnwrap(inbox.navigationItem.leftBarButtonItems?.first)
        XCTAssertTrue(UIApplication.shared.sendAction(try XCTUnwrap(close.action), to: close.target, from: nil, for: nil))
        await awaitNoCover("the close button closes the cover")
        XCTAssertEqual(home.viewControllers.count, 1)

        // The screen's own symbol in place of the cross.
        shell.open("/linked-details", presentation: "cover")
        cover = try await awaitCover("the cover is up again")
        let again = try XCTUnwrap(cover.topViewController as? CraftNativeScreenController)
        again.evaluateScript("craft.navigation.setOptions({ backButton: { symbol: 'chevron.down', accessibilityLabel: 'Hide messages' } })")
        await displayWait("the screen's own close symbol is used") {
            again.navigationItem.leftBarButtonItems?.first?.accessibilityLabel == "Hide messages"
        }

        // A tab is under the cover: opening one closes it and shows the tab.
        shell.open("/third")
        await awaitNoCover("opening a tab closes the cover")
        await displayWait("the tab is shown") { CraftChrome.shared.selected == "/third" }
    }

    func testATabAccessoryCanOpenItsPathAsACover() async throws {
        defer { shell.dismissCover(animated: false) }
        let home = try XCTUnwrap(stack("/"))
        let visible = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        visible.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'message',presentation:'cover',companions:[{path:'/linked-details',title:'Add',symbol:'plus',presentation:'cover'},{path:'/details',title:'Plain',symbol:'circle',presentation:'sheet'}]}})")
        await displayWait("the accessory asks for a cover") { CraftChrome.shared.tabAccessory?.presentation == "cover" }
        let accessory = try XCTUnwrap(CraftChrome.shared.tabAccessory)
        XCTAssertEqual(accessory.companions.map(\.presentation), ["cover", nil], "only a cover is a presentation")
        // What a tap on the accessory does.
        CraftHybrid.shared.open(accessory.id, presentation: accessory.presentation)
        let cover = try await awaitCover("the accessory's path comes up as a cover")
        XCTAssertEqual(cover.rootPath, "/capabilities")
        XCTAssertEqual(home.viewControllers.count, 1)
    }

    /// #547: a Modal that is not a sheet is drawn inside its screen, between
    /// the bars. Around a blocking one the tab bar and the navigation bar
    /// stayed bright and live, a tab could be swiped to, the back-swipe
    /// answered, and the floating actions were drawn over it.
    func testABlockingModalPutsTheBarsAndTheFloatingActionsBehindIt() async throws {
        let home = try XCTUnwrap(stack("/"))
        shell.open("/linked-details")
        await displayWait("a screen is pushed, with a bar and Back") {
            home.transitionCoordinator == nil && home.viewControllers.count == 2 && !home.isNavigationBarHidden
        }
        let screen = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        screen.evaluateScript("craft.navigation.setOptions({tabAccessory:{path:'/capabilities',title:'Messages',symbol:'bubble.left',layout:'vertical',companions:[{path:'/add',title:'Add',symbol:'plus'}]}})")
        await displayWait("the floating actions are up") { CraftChrome.shared.floatingActions != nil }
        let window = try XCTUnwrap(shell.view.window)
        func document(_ visible: Bool, _ extra: [String: Any] = [:]) -> [String: Any] {
            var props: [String: Any] = ["key": "dialog", "visible": visible, "animationType": "none"]
            props.merge(extra) { _, new in new }
            return ["id": "root", "type": "View", "style": ["flex": 1], "children": [
                ["id": "rows", "type": "View", "style": ["height": 2000]],
                ["id": "dialog", "type": "Modal", "props": props, "children": [
                    ["id": "dialog-text", "type": "Text", "props": ["testID": "dialog-text"], "children": ["Delete this workout?"]],
                ]],
            ]]
        }
        /// What a tap at `point` (in the window) lands on.
        func hit(_ point: CGPoint) -> UIView? { window.hitTest(point, with: nil) }
        func isBar(_ view: UIView?) -> Bool {
            var candidate = view
            while let current = candidate {
                if current === shell.tabBar || current === home.navigationBar { return true }
                candidate = current.superview
            }
            return false
        }
        let tabPoint = shell.tabBar.convert(CGPoint(x: shell.tabBar.bounds.midX, y: shell.tabBar.bounds.midY), to: window)
        let barPoint = home.navigationBar.convert(CGPoint(x: 30, y: home.navigationBar.bounds.midY), to: window)
        let material = { () -> UIVisualEffectView? in
            self.shell.view.subviews.compactMap { $0 as? UIVisualEffectView }.first { !$0.isHidden && $0.superview === self.shell.view }
        }

        // No Modal: the bars take their taps.
        screen.render(document(false))
        await renderFrames()
        XCTAssertFalse(shell.blockedByModal)
        XCTAssertTrue(isBar(hit(tabPoint)), "the tab bar takes a tap")
        XCTAssertTrue(isBar(hit(barPoint)), "Back takes a tap")
        let actions = try XCTUnwrap(material())
        XCTAssertEqual(actions.alpha, 1)

        // A blocking Modal: the bars are behind it.
        screen.render(document(true))
        await displayWait("the shell puts its bars behind the Modal") { [self] in shell.blockedByModal }
        await renderFrames()
        XCTAssertTrue(shell.dimmedByModal)
        XCTAssertFalse(isBar(hit(tabPoint)), "a tab behind the Modal takes nothing")
        XCTAssertFalse(isBar(hit(barPoint)), "nor does Back")
        XCTAssertTrue(shell.tabBar.accessibilityElementsHidden)
        XCTAssertTrue(home.navigationBar.accessibilityElementsHidden)
        XCTAssertEqual(actions.alpha, 0, "the actions are not drawn over the Modal")
        XCTAssertNotNil(CraftChrome.shared.floatingActions, "and still hold their place, so the screen behind does not move")
        // Dimmed once: the shell dims the bars, the Modal's own scrim the rest.
        let shellScrims = shell.view.subviews.filter { !$0.isHidden && $0.backgroundColor == UIColor.black.withAlphaComponent(0.32) }
        XCTAssertEqual(shellScrims.count, 2)
        let above = try XCTUnwrap(shellScrims.min { $0.frame.minY < $1.frame.minY })
        let below = try XCTUnwrap(shellScrims.max { $0.frame.minY < $1.frame.minY })
        XCTAssertEqual(above.frame.maxY, home.navigationBar.convert(home.navigationBar.bounds, to: shell.view).maxY, accuracy: 0.5)
        XCTAssertEqual(below.frame.maxY, shell.view.bounds.maxY, accuracy: 0.5)
        XCTAssertLessThanOrEqual(below.frame.minY, shell.tabBar.frame.minY + 0.5)
        // No swipe leaves the screen: not to a tab, not Back.
        for recognizer in [home.interactivePopGestureRecognizer].compactMap({ $0 }) {
            XCTAssertFalse(shell.gestureRecognizerShouldBegin(recognizer), "no back-swipe behind a blocking Modal")
        }

        // A transparent Modal blocks without dimming; a non-modal one does neither.
        screen.render(document(true, ["transparent": true]))
        await displayWait("a transparent Modal blocks without dimming") { [self] in shell.blockedByModal && !shell.dimmedByModal }
        XCTAssertFalse(isBar(hit(tabPoint)))
        screen.render(document(true, ["nonModal": true]))
        await displayWait("a non-modal popup leaves the bars alone") { [self] in !shell.blockedByModal }
        XCTAssertTrue(isBar(hit(tabPoint)))

        // Closed: everything is back.
        screen.render(document(true))
        await displayWait("blocked again") { [self] in shell.blockedByModal }
        screen.render(document(false))
        await displayWait("the bars come back when it closes") { [self] in !shell.blockedByModal }
        await renderFrames()
        XCTAssertTrue(isBar(hit(tabPoint)))
        XCTAssertTrue(isBar(hit(barPoint)))
        XCTAssertFalse(shell.tabBar.accessibilityElementsHidden)
        XCTAssertFalse(home.navigationBar.accessibilityElementsHidden)
        XCTAssertEqual(actions.alpha, 1)
    }

    func testPreparedTabOptionsCannotReplaceVisibleScreenChrome() async throws {
        await displayWait("the Third tab is prepared") { [self] in stack("/third") != nil }
        let home = try XCTUnwrap(stack("/"))
        let visible = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        visible.evaluateScript("craft.navigation.setOptions({tabBarHidden:true,tabAccessory:{path:'/capabilities',title:'Visible controls',symbol:'bolt'}})")
        await displayWait("the visible screen owns the hidden bar and accessory") {
            CraftChrome.shared.hiddenByScreen && CraftChrome.shared.tabAccessory?.id == "/capabilities"
        }
        let background = try XCTUnwrap(stack("/third"))
        XCTAssertTrue(background.view.isHidden)
        let prepared = try XCTUnwrap(background.topViewController as? CraftNativeScreenController)
        prepared.evaluateScript("craft.navigation.setOptions({title:'Prepared update delivered',tabBarHidden:false,tabAccessory:null})")
        await displayWait("the background screen received its late options") {
            prepared.navigationItem.title == "Prepared update delivered"
        }
        XCTAssertTrue(CraftChrome.shared.hiddenByScreen, "a late background update cannot reveal the foreground screen's tab bar")
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities", "the visible screen keeps its accessory")
        _ = shell.tabTapped("/third", reselect: false)
        await settle()
        XCTAssertFalse(CraftChrome.shared.hiddenByScreen, "the prepared options apply when that screen becomes visible")
        XCTAssertNil(CraftChrome.shared.tabAccessory)
    }

    func testNativePushKeepsItsAccessoryAfterTabPreparation() async throws {
        await displayWait("the Third tab is prepared") { [self] in stack("/third") != nil }
        let home = try XCTUnwrap(stack("/"))
        let root = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        func button(in view: UIView) -> UIButton? {
            if view.accessibilityIdentifier == "navigation-open-details" { return view as? UIButton }
            return view.subviews.lazy.compactMap { button(in: $0) }.first
        }
        let open = try XCTUnwrap(button(in: root.view))
        open.sendActions(for: .touchUpInside)
        await displayWait("the compiled button pushes Details") {
            home.topViewController !== root && home.transitionCoordinator == nil
        }
        await renderFrames()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")

        let background = try XCTUnwrap(stack("/third"))
        XCTAssertTrue(background.view.isHidden)
        let prepared = try XCTUnwrap(background.topViewController as? CraftNativeScreenController)
        // UIKit can deliver the prepared tab's first appearance after the
        // foreground push has finished. That callback must not claim chrome.
        prepared.viewDidAppear(false)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")
        XCTAssertEqual(CraftChrome.shared.selected, "/")
    }

    func testDisappearingHiddenNativeTabCannotClearTheVisibleAccessory() async throws {
        shell.open("/linked-details")
        let home = try XCTUnwrap(stack("/"))
        await displayWait("details accessory is visible") {
            home.transitionCoordinator == nil && CraftChrome.shared.tabAccessory?.id == "/capabilities"
        }
        let background = CraftNativeScreenController(config: CraftHybrid.shared.config)
        background.loadViewIfNeeded()
        // A prepared or retained controller may finish disappearing after the
        // current screen has published its chrome. It cannot clear that owner.
        background.viewWillDisappear(false)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")
        let visible = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        // Its owner going away gives it up but leaves it drawn until the next
        // screen says what it wants (the pill no longer stretches and back).
        visible.viewWillDisappear(false)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities", "released, still drawn")
        CraftChrome.shared.clearUnclaimedTabAccessory()
        XCTAssertNil(CraftChrome.shared.tabAccessory, "an accessory nobody claims comes off")
        visible.screenVisibilityChanged(true)
        XCTAssertEqual(CraftChrome.shared.tabAccessory?.id, "/capabilities")
    }

    func testCancelledColdSwipeRestoresTheVisibleScreensAccessory() async throws {
        let previous = CraftChrome.shared.tabAccessory
        drag(-150)
        await renderFrames()
        drag(-150, phase: .cancelled)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertEqual(CraftChrome.shared.tabAccessory, previous, "an unvisited tab's preview must not leave its accessory on the restored screen")
    }

    /// A tab tapped before the shell prepared it is made first, hidden, and
    /// the tap then shows that one: mounted after the selection began, it
    /// held the main thread while the bar's pill should have been moving.
    func testATabNotPreparedYetIsMadeBeforeItsSelectionMoves() async throws {
        guard stack("/third") == nil else { throw XCTSkip("the shell prepared /third already") }
        shell.mountTabBeforeSelecting("/third")
        let made = try XCTUnwrap(stack("/third"))
        XCTAssertTrue(made.view.isHidden, "made out of sight")
        XCTAssertEqual(CraftChrome.shared.selected, "/")
        XCTAssertFalse(try XCTUnwrap(stack("/")).view.isHidden)
        // Made already: asking again changes nothing.
        shell.mountTabBeforeSelecting("/third")
        XCTAssertTrue(stack("/third") === made)
        _ = shell.tabTapped("/third", reselect: false)
        await renderFrames()
        XCTAssertTrue(stack("/third") === made, "the tap shows the one made")
        XCTAssertFalse(made.view.isHidden)
    }

    /// #657: Opening a native tab with route parameters or structured props must
    /// deliver them BEFORE the tab mounts or appears so focus/appear handlers
    /// never fetch or render the previous (or default) route first.
    func testNativeTabReceivesLinkParametersBeforeAppearance() async throws {
        // 1. Cold tab (/third has not mounted yet): mounts directly with the
        // requested query params and structured props rather than the bare path.
        guard stack("/third") == nil else { throw XCTSkip("the shell prepared /third already") }
        shell.open("/third?region=wuppertal", props: ["source": "home"])
        await renderFrames()
        let thirdStack = try XCTUnwrap(stack("/third?region=wuppertal"))
        let thirdScreen = try XCTUnwrap(thirdStack.viewControllers.first as? CraftNativeScreenController)
        XCTAssertEqual(CraftChrome.shared.selected, "/third")
        XCTAssertFalse(thirdStack.view.isHidden)
        XCTAssertEqual(thirdScreen.routeParams["path"] as? String, "/third?region=wuppertal")
        XCTAssertEqual(thirdScreen.routeParams["region"] as? String, "wuppertal")
        XCTAssertEqual(thirdScreen.routeProps["source"] as? String, "home")
        await displayWait("cold tab script sees requested params and props") {
            thirdScreen.evaluateScript("craft.route.params.region")?.toString() == "wuppertal"
                && thirdScreen.evaluateScript("globalThis.__stxNativeProps && globalThis.__stxNativeProps.source")?.toString() == "home"
        }

        // Return to Home and prepare /details off-screen so it starts with the
        // bare base path, matching a retained/prepared tab before first focus.
        shell.open("/")
        await renderFrames()
        if stack("/details") == nil {
            shell.mountTabBeforeSelecting("/details")
        }
        let detailsStack = try XCTUnwrap(stack("/details"))
        let detailsScreen = try XCTUnwrap(detailsStack.viewControllers.first as? CraftNativeScreenController)
        await displayWait("prepared /details script mounted") {
            detailsScreen.evaluateScript("typeof craft === 'object' && typeof craft.navigation === 'object' && typeof craft.navigation.onAppear === 'function'")?.toBool() == true
        }
        detailsScreen.evaluateScript("""
            globalThis.__seenOnAppear = [];
            craft.navigation.onAppear(function() {
                var r = (craft.route && craft.route.params && craft.route.params.region) || 'default';
                var s = (globalThis.__stxNativeProps && globalThis.__stxNativeProps.source) || 'none';
                globalThis.__seenOnAppear.push(r + ':' + s);
            });
        """)

        // 2. First appearance of the prepared tab with link params + structured props.
        shell.open("/details?region=wuppertal", props: ["source": "dock"])
        await displayWait("prepared tab appear records First params") {
            detailsScreen.evaluateScript("globalThis.__seenOnAppear.length")?.toInt32() == 1
        }
        XCTAssertEqual(detailsScreen.evaluateScript("globalThis.__seenOnAppear.join(',')")?.toString(), "wuppertal:dock")

        // 3. Retained tab revisited with new params + props must never fire appear with the old route.
        shell.open("/")
        await renderFrames()
        shell.open("/details?region=berlin", props: ["source": "banner"])
        await displayWait("retained tab appear records Second params") {
            detailsScreen.evaluateScript("globalThis.__seenOnAppear.length")?.toInt32() == 2
        }
        XCTAssertEqual(detailsScreen.evaluateScript("globalThis.__seenOnAppear.join(',')")?.toString(), "wuppertal:dock,berlin:banner")

        // 4. Retained tab with a pushed child pops back to its root with the new params before focusing it.
        shell.open("/linked-details")
        await displayWait("pushed child on /details") { detailsStack.transitionCoordinator == nil && detailsStack.viewControllers.count == 2 }
        shell.open("/")
        await renderFrames()
        shell.open("/details?region=hamburg", props: ["source": "push"])
        await displayWait("popped retained tab appear records Third params") {
            detailsStack.viewControllers.count == 1
                && detailsScreen.evaluateScript("globalThis.__seenOnAppear.length")?.toInt32() == 3
        }
        XCTAssertEqual(detailsScreen.evaluateScript("globalThis.__seenOnAppear.join(',')")?.toString(), "wuppertal:dock,berlin:banner,hamburg:push")
    }

    func testDeferredPageSelectionCannotOverrideANewerNativeTabTap() async throws {
        mountDetails()
        // A page reports its tab while a native stack owns the screen. The
        // shell defers correcting that report; another real tab tap arrives
        // before the correction runs (for example while a cold root mounts).
        CraftChrome.shared.handle(["type": "selectTab", "id": "/details"])
        let third = try XCTUnwrap(CraftChrome.shared.tabs.first { $0.id == "/third" })
        CraftChrome.shared.tap(third)
        XCTAssertEqual(CraftChrome.shared.selected, "/third")
        await renderFrames()
        XCTAssertEqual(CraftChrome.shared.selected, "/third", "a stale page correction changed the selected tab")
        XCTAssertFalse(try XCTUnwrap(stack("/third")).view.isHidden)
        XCTAssertTrue(try XCTUnwrap(stack("/")).view.isHidden)
    }

    func testDeferredPageSelectionPreservesANewerInteractiveSwipePreview() async throws {
        mountDetails()
        for reported in ["/third", "/details"] {
            CraftChrome.shared.handle(["type": "selectTab", "id": reported])
            drag(-150)
            XCTAssertEqual(CraftChrome.shared.selected, "/details")
            await renderFrames()
            XCTAssertEqual(CraftChrome.shared.selected, "/details", "a stale page correction cleared the finger's tab preview")
            drag(-150, phase: .cancelled)
            await settle()
            XCTAssertEqual(CraftChrome.shared.selected, "/", "cancellation must restore the native owning tab, not the page's stale report")
            XCTAssertFalse(try XCTUnwrap(stack("/")).view.isHidden)
        }
    }

    func testPageReportingTheOutgoingRootCannotClearAnActiveSwipePreview() async throws {
        mountDetails()
        drag(-150)
        CraftChrome.shared.handle(["type": "selectTab", "id": "/"])
        await renderFrames()
        XCTAssertEqual(CraftChrome.shared.selected, "/details", "the finger's preview owns selection until the gesture settles")
        drag(-150, phase: .cancelled)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/")
    }

    func testSwipeAfterATabTapCannotBeChangedByTheOlderAnimation() async throws {
        mountDetails()
        let details = try XCTUnwrap(stack("/details"))
        let width = shell.view.bounds.width
        drag(-width * 0.4)
        drag(-width * 0.4, phase: .ended)
        let homeTab = try XCTUnwrap(CraftChrome.shared.tabs.first { $0.id == "/" })
        CraftChrome.shared.tap(homeTab)
        drag(-width * 0.4)
        XCTAssertEqual(details.view.frame.minX, width * 0.6, accuracy: 0.5)
        drag(-width * 0.4, phase: .ended)
        await settle()
        XCTAssertEqual(CraftChrome.shared.selected, "/details")
        XCTAssertFalse(details.view.isHidden)
        XCTAssertEqual(details.view.frame, shell.view.bounds)
    }

    func testChromeUsesTheAppsFacesAndKeepsTheSystemFaceForGenericStacks() {
        XCTAssertNil(CraftChromeFonts.family("system-ui, -apple-system, sans-serif"))
        XCTAssertNil(CraftChromeFonts.family("'Missing Brand Face'"))
        XCTAssertNil(CraftChromeFonts.family("sans-serif, Georgia"))
        XCTAssertEqual(CraftChromeFonts.family("'Missing Brand Face', Georgia, system-ui"), "Georgia")

        var config = CraftConfig()
        config.fontFamily = "Georgia, system-ui, sans-serif"
        config.headingFontFamily = "Avenir-Heavy, system-ui"
        CraftChromeFonts.configure(config)
        defer {
            UINavigationBar.appearance().titleTextAttributes = nil
            UINavigationBar.appearance().largeTitleTextAttributes = nil
            for state in [UIControl.State.normal, .selected] { UITabBarItem.appearance().setTitleTextAttributes(nil, for: state) }
            for state in [UIControl.State.normal, .highlighted, .disabled] { UIBarButtonItem.appearance().setTitleTextAttributes(nil, for: state) }
            CraftChromeFonts.configure(CraftConfig())
        }
        XCTAssertEqual((UINavigationBar.appearance().titleTextAttributes?[.font] as? UIFont)?.familyName, "Avenir")
        XCTAssertEqual((UINavigationBar.appearance().largeTitleTextAttributes?[.font] as? UIFont)?.familyName, "Avenir")
        XCTAssertEqual((UITabBarItem.appearance().titleTextAttributes(for: .normal)?[.font] as? UIFont)?.familyName, "Georgia")
        XCTAssertEqual((UITabBarItem.appearance().titleTextAttributes(for: .selected)?[.font] as? UIFont)?.familyName, "Georgia")
        XCTAssertEqual((UIBarButtonItem.appearance().titleTextAttributes(for: .normal)?[.font] as? UIFont)?.familyName, "Georgia")

        // A screen's own opaque bar gets the same title faces.
        let opaque = UINavigationBarAppearance()
        CraftChromeFonts.apply(to: opaque)
        XCTAssertEqual((opaque.largeTitleTextAttributes[.font] as? UIFont)?.familyName, "Avenir")
        XCTAssertEqual((opaque.buttonAppearance.normal.titleTextAttributes[.font] as? UIFont)?.familyName, "Georgia")

        // The Liquid Glass tab bar reads labels from its own appearance.
        let tabBar = UITabBar()
        CraftChromeFonts.apply(to: tabBar)
        XCTAssertEqual((tabBar.standardAppearance.stackedLayoutAppearance.normal.titleTextAttributes[.font] as? UIFont)?.familyName, "Georgia")
        XCTAssertEqual((tabBar.standardAppearance.inlineLayoutAppearance.selected.titleTextAttributes[.font] as? UIFont)?.familyName, "Georgia")

        // Without a packaged face, nothing changes.
        CraftChromeFonts.configure(CraftConfig())
        XCTAssertNil(CraftChromeFonts.titleFont)
        XCTAssertNil(CraftChromeFonts.tabLabelFont)
    }

    func testLiquidGlassKeepsItsBrandIconAndUsesAdaptiveSelectedLabelInk() throws {
        guard #available(iOS 26.0, *) else { return }
        let tabBar = UITabBar()
        let brandTint = UIColor(red: 221.0 / 255, green: 15.0 / 255, blue: 21.0 / 255, alpha: 1)
        tabBar.tintColor = brandTint
        let appearance = UITabBarAppearance()
        appearance.stackedLayoutAppearance.selected.titleTextAttributes[.foregroundColor] = brandTint
        appearance.stackedLayoutAppearance.selected.iconColor = brandTint
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance

        CraftChromeFonts.apply(to: tabBar)
        XCTAssertEqual(tabBar.standardAppearance.stackedLayoutAppearance.selected.titleTextAttributes[.foregroundColor] as? UIColor, brandTint)

        CraftChromeFonts.apply(to: tabBar, usesBrandTint: true)

        for appearance in [tabBar.standardAppearance, try XCTUnwrap(tabBar.scrollEdgeAppearance)] {
            for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance, appearance.compactInlineLayoutAppearance] {
                let ink = try XCTUnwrap(layout.selected.titleTextAttributes[.foregroundColor] as? UIColor)
                for style in [UIUserInterfaceStyle.dark, .light] {
                    let traits = UITraitCollection(userInterfaceStyle: style)
                    XCTAssertEqual(ink.resolvedColor(with: traits), UIColor.label.resolvedColor(with: traits))
                }
            }
            XCTAssertEqual(appearance.stackedLayoutAppearance.selected.iconColor, brandTint)
        }
        XCTAssertEqual(tabBar.tintColor, brandTint)
    }

    func testBoundedMidScreenRefreshDoesNotHijackLargeTitleOrLeakSpinnerAnimation() async throws {
        func activeRefreshTransformAnimations(in root: CALayer) -> [String] {
            var stuck: [String] = []
            func visit(_ layer: CALayer) {
                if let keys = layer.animationKeys(), keys.contains("transform"),
                   let view = layer.delegate as? UIView,
                   String(describing: type(of: view)).contains("RefreshControl") {
                    stuck.append("\(type(of: view))[\(keys.joined(separator: ","))]")
                }
                layer.sublayers?.forEach(visit)
            }
            visit(root)
            return stuck
        }
        func find(_ id: String, in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            return view.subviews.lazy.compactMap { find(id, in: $0) }.first
        }

        let home = try XCTUnwrap(stack("/"))
        home.navigationBar.prefersLargeTitles = true
        shell.open("/linked-details")
        await displayWait("details pushed") {
            home.transitionCoordinator == nil
                && (home.topViewController as? CraftNativeScreenController)?.routeParams["path"] as? String == "/linked-details"
        }
        let details = try XCTUnwrap(home.topViewController as? CraftNativeScreenController)
        await renderFrames()
        let people = try XCTUnwrap(find("people-list", in: details.view) as? UIScrollView)
        XCTAssertNil(details.contentScrollView(for: .top), "bounded mid-screen ScrollView must not claim navigation bar tracking (#522)")
        XCTAssertNil(details.contentScrollView(for: .bottom), "bounded mid-screen ScrollView must not claim tab bar tracking")

        let control = try XCTUnwrap(people.refreshControl)
        XCTAssertTrue(control.isDescendant(of: people), "refresh control must remain inside its bounded ScrollView rather than the navigation bar")

        people.setContentOffset(CGPoint(x: 0, y: -120), animated: false)
        await renderFrames()
        control.beginRefreshing()
        XCTAssertTrue(control.isRefreshing)
        try await Task.sleep(nanoseconds: 250_000_000)

        control.endRefreshing()
        people.setContentOffset(.zero, animated: true)
        await displayWait("refresh spinner transform animation settles") {
            !control.isRefreshing && activeRefreshTransformAnimations(in: self.window.layer).isEmpty
        }
        XCTAssertFalse(control.isRefreshing)
        XCTAssertEqual(activeRefreshTransformAnimations(in: window.layer), [], "ending refresh must not leave a stuck replicator transform animation (#522)")
    }

    func testFixedHeaderAboveTabbedScrollViewTracksBottomEdgeWithoutTopBarHijack() async throws {
        let home = try XCTUnwrap(stack("/")?.topViewController as? CraftNativeScreenController)
        home.evaluateScript("craft.navigation.setOptions({ largeTitle: false })")
        await renderFrames()
        home.render([
            "id": "screen", "type": "View", "style": ["flex": 1],
            "children": [
                ["id": "fixed-header", "type": "View", "style": ["height": 48],
                 "children": [["id": "fixed-title", "type": "Text", "children": ["Header"]]]],
                ["id": "body-list", "type": "ScrollView", "props": ["testID": "body-list"],
                 "style": ["flex": 1],
                 "children": [["id": "body-item", "type": "Text", "children": ["Row"]]]],
            ],
        ])
        await renderFrames()
        func find(_ id: String, in view: UIView) -> UIView? {
            if view.accessibilityIdentifier == id { return view }
            return view.subviews.lazy.compactMap { find(id, in: $0) }.first
        }
        let body = try XCTUnwrap(find("body-list", in: home.view) as? UIScrollView)
        XCTAssertNil(home.contentScrollView(for: .top), "a ScrollView below a fixed header must not claim the top navigation bar")
        XCTAssertTrue(home.contentScrollView(for: .bottom) === body, "a full-height ScrollView reaching the tab bar still tracks the bottom chrome")
    }

    func testCraftTabBarVoiceOverSelectedTraitClearsOnTabAndAccessorySwitch() async throws {
        let chrome = CraftChrome.shared
        let previousTabs = chrome.tabs
        let previousSelected = chrome.selected
        let previousVisible = chrome.tabBarVisible
        let previousAccessory = chrome.tabAccessory
        let previousPath = chrome.visiblePath

        let host = UIHostingController(rootView: CraftTabBarView())
        shell.addChild(host)
        host.view.frame = CGRect(x: 0, y: shell.view.bounds.height - 100, width: shell.view.bounds.width, height: 100)
        shell.view.addSubview(host.view)
        host.didMove(toParent: shell)
        defer {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            chrome.tabs = previousTabs
            chrome.selected = previousSelected
            chrome.tabBarVisible = previousVisible
            chrome.tabAccessory = previousAccessory
            chrome.visiblePath = previousPath
        }

        chrome.tabs = [
            CraftChrome.Tab(id: "/overview", title: "Overview", symbol: "house", badge: nil),
            CraftChrome.Tab(id: "/domains", title: "Domains", symbol: "globe", badge: nil),
            CraftChrome.Tab(id: "/quotas", title: "Quotas", symbol: "gauge", badge: nil),
            CraftChrome.Tab(id: "/settings", title: "Settings", symbol: "gearshape", badge: nil),
        ]
        chrome.selected = "/overview"
        chrome.visiblePath = nil
        chrome.tabBarVisible = true
        chrome.updateTabAccessory(["path": "/compose", "title": "Compose", "symbol": "square.and.pencil", "layout": "beside"], owner: host)

        // Simulate SwiftUI's cumulative add/remove trait model across the #694
        // sequence (Overview -> Domains -> Settings -> Compose -> Settings):
        // adding traits accumulates across renders unless paired with remove.
        var accumulatedTraits: [String: AccessibilityTraits] = [:]
        func applyRenderPass() {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            for tab in chrome.tabs {
                let isSelected = tab.id == chrome.highlightedTab
                let spec = CraftChrome.tabAccessibilityTraits(selected: isSelected)
                var current = accumulatedTraits[tab.id] ?? []
                current.formUnion(spec.add)
                current.subtract(spec.remove)
                accumulatedTraits[tab.id] = current
            }
            if let accessory = chrome.tabAccessory {
                let isSelected = chrome.accessorySelected(accessory)
                let spec = CraftChrome.accessoryAccessibilityTraits(selected: isSelected)
                var current = accumulatedTraits[accessory.id] ?? []
                current.formUnion(spec.add)
                current.subtract(spec.remove)
                accumulatedTraits[accessory.id] = current
            }
        }
        func selectedIds() -> [String] {
            let allIds = chrome.tabs.map(\.id) + (chrome.tabAccessory.map { [$0.id] } ?? [])
            return allIds.filter { accumulatedTraits[$0]?.contains(.isSelected) == true }
        }

        applyRenderPass()
        XCTAssertEqual(selectedIds(), ["/overview"])

        chrome.selected = "/domains"
        applyRenderPass()
        XCTAssertEqual(selectedIds(), ["/domains"], "switching to Domains must remove .isSelected from Overview (#694)")
        XCTAssertTrue(accumulatedTraits["/overview"]?.contains(.isButton) == true)

        chrome.selected = "/settings"
        applyRenderPass()
        XCTAssertEqual(selectedIds(), ["/settings"], "switching to Settings must leave .isSelected on Settings only (#694)")
        XCTAssertFalse(accumulatedTraits["/overview"]?.contains(.isSelected) == true)
        XCTAssertFalse(accumulatedTraits["/domains"]?.contains(.isSelected) == true)

        chrome.visiblePath = "/compose"
        applyRenderPass()
        XCTAssertEqual(selectedIds(), ["/compose"], "selecting the accessory must remove .isSelected from tabs")

        chrome.visiblePath = nil
        applyRenderPass()
        XCTAssertEqual(selectedIds(), ["/settings"], "deselecting the accessory must remove .isSelected from the accessory (#694)")
        XCTAssertFalse(accumulatedTraits["/compose"]?.contains(.isSelected) == true)
    }

    func testCraftTabBarScrubTargetsAndInteractiveLifecycleRespectRTLAndReduceMotion() {
        let chrome = CraftChrome.shared
        let previousTabs = chrome.tabs
        let previousSelected = chrome.selected
        defer {
            chrome.cancelTabBarScrub()
            chrome.tabs = previousTabs
            chrome.selected = previousSelected
        }

        // Pure target math: LTR, RTL, edge clamping, and Reduce Motion snapping.
        let ltrStart = CraftChrome.tabBarScrubTarget(locationX: 40, barWidth: 320, tabCount: 4, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(ltrStart?.index, 0)
        XCTAssertEqual(ltrStart?.position ?? -1, 0.0, accuracy: 0.001)

        let ltrMid = CraftChrome.tabBarScrubTarget(locationX: 160, barWidth: 320, tabCount: 4, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(ltrMid?.index, 2)
        XCTAssertEqual(ltrMid?.position ?? -1, 1.5, accuracy: 0.001)

        let ltrClampedRight = CraftChrome.tabBarScrubTarget(locationX: 500, barWidth: 320, tabCount: 4, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(ltrClampedRight?.index, 3)
        XCTAssertEqual(ltrClampedRight?.position ?? -1, 3.0, accuracy: 0.001)

        let rtlLeading = CraftChrome.tabBarScrubTarget(locationX: 280, barWidth: 320, tabCount: 4, isRightToLeft: true, reduceMotion: false)
        XCTAssertEqual(rtlLeading?.index, 0)
        XCTAssertEqual(rtlLeading?.position ?? -1, 0.0, accuracy: 0.001)

        let rtlTrailing = CraftChrome.tabBarScrubTarget(locationX: 40, barWidth: 320, tabCount: 4, isRightToLeft: true, reduceMotion: false)
        XCTAssertEqual(rtlTrailing?.index, 3)
        XCTAssertEqual(rtlTrailing?.position ?? -1, 3.0, accuracy: 0.001)

        let reducedMid = CraftChrome.tabBarScrubTarget(locationX: 140, barWidth: 320, tabCount: 4, isRightToLeft: false, reduceMotion: true)
        XCTAssertEqual(reducedMid?.index, 1)
        XCTAssertEqual(reducedMid?.position ?? -1, 1.0, accuracy: 0.001, "Reduce Motion must snap indicator cleanly to discrete slot index")

        XCTAssertNil(CraftChrome.tabBarScrubTarget(locationX: 40, barWidth: 0, tabCount: 4, isRightToLeft: false))
        XCTAssertNil(CraftChrome.tabBarScrubTarget(locationX: 40, barWidth: 320, tabCount: 0, isRightToLeft: false))

        // Interactive scrub lifecycle: live indicator updates without invalidating CraftChrome,
        // selection haptics on each tab crossing, and commit on release.
        chrome.tabs = [
            CraftChrome.Tab(id: "/", title: "Home", symbol: "house", badge: nil),
            CraftChrome.Tab(id: "/details", title: "Details", symbol: "doc.text", badge: nil),
            CraftChrome.Tab(id: "/third", title: "Third", symbol: "chart.bar", badge: nil),
            CraftChrome.Tab(id: "/fourth", title: "Fourth", symbol: "heart", badge: nil),
        ]
        chrome.selected = "/"

        var chromeInvalidations = 0
        let chromeSub = chrome.objectWillChange.sink { chromeInvalidations += 1 }
        defer { chromeSub.cancel() }

        let hapticsBefore = chrome.tabBarScrubHapticCount
        chrome.updateTabBarScrub(locationX: 40, barWidth: 320, isRightToLeft: false, reduceMotion: false)
        XCTAssertTrue(chrome.tabSwipeProgress.isScrubbing)
        XCTAssertEqual(chrome.tabSwipePosition ?? -1, 0.0, accuracy: 0.001)
        XCTAssertEqual(chrome.tabBarScrubHapticCount, hapticsBefore)

        chrome.updateTabBarScrub(locationX: 120, barWidth: 320, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(chrome.tabSwipePosition ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(chrome.tabBarScrubHapticCount, hapticsBefore + 1)

        chrome.updateTabBarScrub(locationX: 200, barWidth: 320, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(chrome.tabSwipePosition ?? -1, 2.0, accuracy: 0.001)
        XCTAssertEqual(chrome.tabBarScrubHapticCount, hapticsBefore + 2)

        chrome.updateTabBarScrub(locationX: 280, barWidth: 320, isRightToLeft: false, reduceMotion: false)
        XCTAssertEqual(chrome.tabSwipePosition ?? -1, 3.0, accuracy: 0.001)
        XCTAssertEqual(chrome.tabBarScrubHapticCount, hapticsBefore + 3)
        XCTAssertEqual(chromeInvalidations, 0, "live tab-bar scrubbing must update only tabSwipeProgress")

        // Commit on tab 3 ("/fourth").
        chrome.endTabBarScrub(locationX: 280, barWidth: 320, isRightToLeft: false, reduceMotion: false)
        XCTAssertFalse(chrome.tabSwipeProgress.isScrubbing)
        XCTAssertNil(chrome.tabSwipePosition)
        XCTAssertEqual(chrome.selected, "/fourth")

        // Scrubbing away in RTL and releasing on index 0 ("/") selects "/".
        chrome.updateTabBarScrub(locationX: 40, barWidth: 320, isRightToLeft: true, reduceMotion: false)
        chrome.updateTabBarScrub(locationX: 280, barWidth: 320, isRightToLeft: true, reduceMotion: false)
        chrome.endTabBarScrub(locationX: 280, barWidth: 320, isRightToLeft: true, reduceMotion: false)
        XCTAssertEqual(chrome.selected, "/")

        // Scrubbing away and returning to starting tab leaves selection unchanged.
        chrome.updateTabBarScrub(locationX: 120, barWidth: 320, isRightToLeft: false, reduceMotion: true)
        XCTAssertEqual(chrome.tabSwipePosition ?? -1, 1.0, accuracy: 0.001)
        chrome.endTabBarScrub(locationX: 40, barWidth: 320, isRightToLeft: false, reduceMotion: true)
        XCTAssertEqual(chrome.selected, "/")
        XCTAssertNil(chrome.tabSwipePosition)
    }

    func testRuntimeTintColorUpdatesTabBarAndDarkVariantResolves() {
        defer { CraftTintColorController.configure(CraftHybrid.shared.config) }

        var themedConfig = CraftConfig()
        themedConfig.tintColor = "#1d4ed8"
        themedConfig.tintColorDark = "#f59e0b"
        let resolved = try? XCTUnwrap(themedConfig.resolvedTintColor)
        XCTAssertNotNil(resolved)
        if let resolved {
            var lr: CGFloat = 0, lg: CGFloat = 0, lb: CGFloat = 0, la: CGFloat = 0
            resolved.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&lr, green: &lg, blue: &lb, alpha: &la)
            XCTAssertEqual(lr, 0x1d / 255.0, accuracy: 0.01)
            XCTAssertEqual(lg, 0x4e / 255.0, accuracy: 0.01)
            XCTAssertEqual(lb, 0xd8 / 255.0, accuracy: 0.01)

            var dr: CGFloat = 0, dg: CGFloat = 0, db: CGFloat = 0, da: CGFloat = 0
            resolved.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&dr, green: &dg, blue: &db, alpha: &da)
            XCTAssertEqual(dr, 0xf5 / 255.0, accuracy: 0.01)
            XCTAssertEqual(dg, 0x9e / 255.0, accuracy: 0.01)
            XCTAssertEqual(db, 0x0b / 255.0, accuracy: 0.01)
        }

        // Runtime tint updates UITabBarController, window tint, and rejects invalid strings.
        CraftTintColorController.configure(themedConfig)
        XCTAssertTrue(CraftTintColorController.set("#00b8a9"))
        XCTAssertEqual(CraftTintColorController.currentHex(), "#00b8a9")

        var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
        shell.tabBar.tintColor.resolvedColor(with: shell.traitCollection).getRed(&tr, green: &tg, blue: &tb, alpha: &ta)
        XCTAssertEqual(tr, 0x00 / 255.0, accuracy: 0.01)
        XCTAssertEqual(tg, 0xb8 / 255.0, accuracy: 0.01)
        XCTAssertEqual(tb, 0xa9 / 255.0, accuracy: 0.01)

        // Invalid color strings fail cleanly without overwriting the active tint.
        XCTAssertFalse(CraftTintColorController.set("not-a-color"))
        XCTAssertFalse(CraftTintColorController.set("bad-hex"))
        XCTAssertEqual(CraftTintColorController.currentHex(), "#00b8a9")

        // Clearing with nil restores the configured light/dark tint.
        XCTAssertTrue(CraftTintColorController.set(nil))
        let expectedConfigHex = CraftInterfaceStyleController.currentName() == "dark" ? "#f59e0b" : "#1d4ed8"
        XCTAssertEqual(CraftTintColorController.currentHex(), expectedConfigHex)
    }

    func testPresenterDefersPresentationWhileModalIsDismissing() async throws {
        // Reproduces craft#697: dismissing a sheet and immediately presenting
        // a share sheet, alert, or browser while UIKit is mid-dismissal must
        // defer until dismissal finishes instead of silently dropping it.
        let modal = UIViewController()
        modal.modalPresentationStyle = .pageSheet
        modal.view.backgroundColor = .systemBackground
        shell.present(modal, animated: false)
        await displayWait("initial modal is presented") {
            self.shell.presentedViewController === modal && !modal.isBeingPresented
        }

        // Start an animated dismissal, then immediately ask CraftPresenter to
        // present the follow-up controller in the same turn.
        shell.dismiss(animated: true)
        XCTAssertTrue(modal.isBeingDismissed, "dismiss(animated: true) should enter isBeingDismissed synchronously")

        let followUp = UIViewController()
        followUp.modalPresentationStyle = .pageSheet
        followUp.view.backgroundColor = .systemGroupedBackground
        var failed = false
        let accepted = CraftPresenter.present(followUp, from: modal.view, root: shell) {
            failed = true
        }
        XCTAssertTrue(accepted, "CraftPresenter must accept presentation while a modal is dismissing")

        await displayWait("deferred follow-up controller presents after dismissal") {
            self.shell.presentedViewController === followUp && !followUp.isBeingPresented
        }
        XCTAssertFalse(failed)

        shell.dismiss(animated: false)
        await displayWait("follow-up controller dismissed") {
            self.shell.presentedViewController == nil
        }
    }

    func testNonRootSafeAreaViewWrappingScrollViewSettlesWithoutLayoutLoop() async throws {
        // Reproduces craft#692: a non-root SafeAreaView wrapping a ScrollView
        // inside a plain root View must not oscillate rootStack between safe-area
        // and edge-to-edge constraints on every viewDidLayoutSubviews pass.
        let nav = try XCTUnwrap(stack("/"))
        let screen = try XCTUnwrap(nav.topViewController as? CraftNativeScreenController)
        screen.render([
            "id": "root-view",
            "type": "View",
            "style": ["flex": 1, "flexDirection": "column"],
            "children": [[
                "id": "inner-safe-area",
                "type": "SafeAreaView",
                "style": ["flex": 1, "flexDirection": "column"],
                "children": [[
                    "id": "nested-scroll",
                    "type": "ScrollView",
                    "props": ["testID": "nested-safe-scroll"],
                    "style": ["flex": 1],
                    "children": (0..<30).map { ["id": "row-\($0)", "type": "Text", "props": ["text": "Row \($0)"]] },
                ]],
            ]],
        ])
        await renderFrames()
        await renderFrames()

        func findScroll(_ view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView, scroll.accessibilityIdentifier == "nested-safe-scroll" { return scroll }
            for child in view.subviews {
                if let match = findScroll(child) { return match }
            }
            return nil
        }
        let scroll = try XCTUnwrap(findScroll(screen.view))
        XCTAssertGreaterThan(scroll.bounds.height, 100, "nested ScrollView should keep a positive laid-out height")
        XCTAssertEqual(scroll.contentInsetAdjustmentBehavior, .never, "non-root SafeAreaView subtree should stay inside the safe area")

        let passesAfterSettle = screen.layoutPassCount
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(
            screen.layoutPassCount,
            passesAfterSettle,
            "non-root SafeAreaView wrapping ScrollView triggered repeated viewDidLayoutSubviews passes (\(screen.layoutPassCount - passesAfterSettle) extra)"
        )
    }
}

/// Secure storage an install of v0.0.565 left behind: the page's items (and
/// CraftHybridKeychain's first copy) with no service, the native screens'
/// under `dev.craft.native.secure`, all read by account alone. This release
/// reads them from `<bundleId>.secure` and `<bundleId>.native.secure`
/// (CraftSecureItems), so an update must move them without signing anyone
/// out, and a sign-out must not leave one to come back.
final class SecureStorageUpgradeUnitTests: XCTestCase {
    private var key = ""
    private var config = CraftConfig()
    private var wasMigrated = false
    private var previousCoordinator: CraftWebView.Coordinator?
    private var coordinator: CraftWebView.Coordinator?
    private var extraAccounts: [String] = []
    private let unlockedThisDevice = kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String

    override func setUp() {
        super.setUp()
        key = "upgrade-\(UUID().uuidString)"
        config = CraftConfig()
        config.enableSecureStorage = true
        config.sessionTokenKey = key
        config.nativeGate = CraftConfig.NativeGate(redirect: "/details")
        wasMigrated = UserDefaults.standard.bool(forKey: CraftSecureItems.migratedKey)
        // As after an update: the launch migration has not run yet.
        UserDefaults.standard.removeObject(forKey: CraftSecureItems.migratedKey)
        CraftKeychain.forget(account: nil)
        previousCoordinator = CraftSwiftShim.coordinator
        coordinator = CraftWebView.Coordinator(config: config)
        CraftSwiftShim.coordinator = coordinator
    }

    override func tearDown() {
        for account in [key] + extraAccounts {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account] as CFDictionary)
        }
        extraAccounts = []
        CraftSwiftShim.coordinator = previousCoordinator
        coordinator = nil
        UserDefaults.standard.set(wasMigrated, forKey: CraftSecureItems.migratedKey)
        CraftKeychain.forget(account: nil)
        super.tearDown()
    }

    // MARK: v0.0.565's writes, as it made them

    /// CraftApp.secureStore, and CraftHybridKeychain.set's first copy.
    private func write565Unserviced(_ value: String, account: String? = nil, accessible: CFString = kSecAttrAccessibleWhenUnlockedThisDeviceOnly) {
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account ?? key,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: accessible,
        ]
        XCTAssertEqual(SecItemAdd(add as CFDictionary, nil), errSecSuccess)
    }

    /// Native screens' SecureStorage.set, and CraftHybridKeychain.set's second copy.
    private func write565Native(_ value: String, account: String? = nil, accessible: CFString = kSecAttrAccessibleWhenUnlockedThisDeviceOnly) {
        write(value, service: "dev.craft.native.secure", account: account ?? key, accessible: accessible)
    }

    private func write(_ value: String, service: String, account: String, accessible: CFString = kSecAttrAccessibleWhenUnlockedThisDeviceOnly) {
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: accessible,
        ]
        XCTAssertEqual(SecItemAdd(add as CFDictionary, nil), errSecSuccess)
    }

    /// Every item under `account`: its service ("" for none) and protection.
    private func stored(_ account: String? = nil) -> [String: String] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account ?? key,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else {
            XCTAssertEqual(status, errSecItemNotFound)
            return [:]
        }
        var items: [String: String] = [:]
        for item in result as? [[String: Any]] ?? [] {
            items[item[kSecAttrService as String] as? String ?? ""] = item[kSecAttrAccessible as String] as? String ?? "?"
        }
        return items
    }

    private func value(service: String, account: String? = nil) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account ?? key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: The three ways in: getSync, a native screen's get, the page's get

    private func getSync() -> String? {
        CraftNativeActions.webSecureValue(forKey: key)
    }

    private func native(_ method: String, _ args: [Any]) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation in
            CraftNativeActions.perform(requestToken: UUID().uuidString, version: craftNativeCapabilityProtocolVersion,
                module: "SecureStorage", method: method, args: args, config: config) { result in
                continuation.resume(with: result)
            }
        }
    }

    private func page(_ action: String, _ body: [String: Any]) async throws -> Any {
        try await withCheckedThrowingContinuation { continuation in
            CraftWebServices.perform(action: action, body: body) { result in
                continuation.resume(with: result)
            }
        }
    }

    private func nativeGet() async throws -> String? { try await native("get", [key]) as? String }
    private func pageGet() async throws -> String? { try await page("secureGet", ["key": key]) as? String }

    /// Signed out everywhere: no item under any service, and no reader finds one.
    private func assertSignedOut(file: StaticString = #filePath, line: UInt = #line) async throws {
        CraftKeychain.forget(account: nil)
        XCTAssertEqual(stored(), [:], "an item is left", file: file, line: line)
        XCTAssertNil(getSync(), file: file, line: line)
        XCTAssertNil(CraftSession.token(config), file: file, line: line)
        XCTAssertFalse(CraftHybrid.gateSignedIn(config), file: file, line: line)
        let nativeValue = try await nativeGet()
        XCTAssertNil(nativeValue, file: file, line: line)
        let pageValue = try await pageGet()
        XCTAssertNil(pageValue, file: file, line: line)
    }

    // MARK: Tests

    func testAV0565SignInSurvivesTheUpdateAndIsMovedOnce() async throws {
        // A shareStorage sign-in on v0.0.565 (HQ): both copies.
        write565Unserviced("token-565")
        write565Native("token-565")
        XCTAssertEqual(stored(), ["": unlockedThisDevice, "dev.craft.native.secure": unlockedThisDevice])

        CraftSecureItems.migrateAtLaunch(config)

        XCTAssertTrue(CraftSecureItems.isMigrated)
        XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice, CraftSecureItems.nativeService: unlockedThisDevice])
        XCTAssertEqual(value(service: CraftSecureItems.webService), "token-565")
        XCTAssertEqual(value(service: CraftSecureItems.nativeService), "token-565")
        XCTAssertEqual(getSync(), "token-565")
        XCTAssertEqual(CraftSession.token(config), "token-565")
        XCTAssertTrue(CraftHybrid.gateSignedIn(config))
        // A protected link is let through rather than sent to sign-in.
        let config = self.config
        XCTAssertNil(CraftHybrid.gatedLinkDestination("/private", path: "/private", protectedPaths: ["/private"], redirect: "/details") {
            CraftHybrid.gateSignedIn(config)
        })
        let nativeValue = try await nativeGet()
        XCTAssertEqual(nativeValue, "token-565")
        let pageValue = try await pageGet()
        XCTAssertEqual(pageValue, "token-565")

        // Once: a second run finds nothing to do and changes nothing.
        XCTAssertTrue(CraftSecureItems.migrate())
        XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice, CraftSecureItems.nativeService: unlockedThisDevice])

        // And a sign-out now signs out everywhere.
        let answer1 = try await native("remove", [key]) as? Bool
        XCTAssertEqual(answer1, true)
        CraftHybridKeychain.set(key, value: nil)
        try await assertSignedOut()
    }

    func testBeforeTheMigrationEveryReaderStillFindsTheV0565SignIn() async throws {
        // A launch while locked could not move them yet.
        write565Unserviced("token-565")
        write565Native("token-565")
        XCTAssertEqual(getSync(), "token-565")
        XCTAssertEqual(CraftSession.token(config), "token-565")
        XCTAssertTrue(CraftHybrid.gateSignedIn(config))
        let nativeValue = try await nativeGet()
        XCTAssertEqual(nativeValue, "token-565")
        let pageValue = try await pageGet()
        XCTAssertEqual(pageValue, "token-565")
    }

    func testTheMigrationNeverReplacesANewerValue() {
        write("token-new", service: CraftSecureItems.webService, account: key)
        write565Unserviced("token-old")
        XCTAssertTrue(CraftSecureItems.migrate())
        XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice])
        XCTAssertEqual(value(service: CraftSecureItems.webService), "token-new")
        XCTAssertEqual(getSync(), "token-new")
    }

    func testANativeScreenSignInFromV0565IsWhatGetSyncAndTheSessionRead() {
        // A native-only app without shareStorage: only the native copy.
        write565Native("native-token", accessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly)
        CraftSecureItems.migrateAtLaunch(config)
        // Moved with the protection it had.
        XCTAssertEqual(stored(), [CraftSecureItems.nativeService: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String])
        XCTAssertEqual(getSync(), "native-token")
        XCTAssertEqual(CraftSession.token(config), "native-token")
        XCTAssertTrue(CraftHybrid.gateSignedIn(config))
    }

    func testThePagesSignOutRemovesTheV0565CopiesItWouldOtherwiseFallBackTo() async throws {
        write565Unserviced("token-565")
        write565Native("token-565")
        let answer2 = try await page("secureRemove", ["key": key]) as? Bool
        XCTAssertEqual(answer2, true)
        try await assertSignedOut()
    }

    func testANativeSignOutRemovesTheV0565CopiesItWouldOtherwiseFallBackTo() async throws {
        write565Unserviced("token-565")
        write565Native("token-565")
        let answer3 = try await native("remove", [key]) as? Bool
        XCTAssertEqual(answer3, true)
        try await assertSignedOut()
    }

    func testSigningOutAfterAnotherSignInCannotBringBackTheV0565Account() async throws {
        write565Unserviced("token-A")
        write565Native("token-A")
        // Account B signs in after the update through a shared key, then out.
        CraftHybridKeychain.set(key, value: "token-B")
        XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice, CraftSecureItems.nativeService: unlockedThisDevice])
        XCTAssertEqual(getSync(), "token-B")
        CraftHybridKeychain.set(key, value: nil)
        try await assertSignedOut()

        // The same through the page's own storage.
        write565Unserviced("token-A")
        let answer4 = try await page("secureSet", ["key": key, "value": "token-B"]) as? Bool
        XCTAssertEqual(answer4, true)
        XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice])
        let answer5 = try await page("secureRemove", ["key": key]) as? Bool
        XCTAssertEqual(answer5, true)
        try await assertSignedOut()
    }

    func testClearingRemovesEveryV0565ItemAndNothingThatIsNotCraftsOwn() async throws {
        let other = "upgrade-other-\(UUID().uuidString)"
        let sdk = "upgrade-sdk-\(UUID().uuidString)"
        extraAccounts = [other, sdk]
        write565Unserviced("token-565")
        write565Native("token-565")
        write565Native("other", account: other)
        // Not Craft's: another protection with no service, and another service.
        write565Unserviced("sdk", account: sdk, accessible: kSecAttrAccessibleAfterFirstUnlock)
        write("sdk", service: "com.example.sdk", account: key)

        let answer6 = try await page("secureClear", [:]) as? Bool

        XCTAssertEqual(answer6, true)

        XCTAssertEqual(stored(), ["com.example.sdk": unlockedThisDevice])
        XCTAssertEqual(stored(other), [:])
        XCTAssertEqual(stored(sdk), ["": kSecAttrAccessibleAfterFirstUnlock as String])
        XCTAssertNil(getSync())
        XCTAssertNil(CraftSession.token(config))
        // Nothing is left to move.
        XCTAssertTrue(CraftSecureItems.isMigrated)
    }

    func testANativeClearRemovesEveryV0565Item() async throws {
        let other = "upgrade-other-\(UUID().uuidString)"
        extraAccounts = [other]
        write565Unserviced("token-565")
        write565Native("token-565")
        write565Unserviced("other", account: other)
        let answer7 = try await native("clear", []) as? Bool
        XCTAssertEqual(answer7, true)
        XCTAssertEqual(stored(other), [:])
        try await assertSignedOut()
    }

    func testTheMigrationLeavesItemsThatAreNotCraftsOwn() {
        let sdk = "upgrade-sdk-\(UUID().uuidString)"
        extraAccounts = [sdk]
        write565Unserviced("sdk", account: sdk, accessible: kSecAttrAccessibleAfterFirstUnlock)
        write("sdk", service: "com.example.sdk", account: key)
        XCTAssertTrue(CraftSecureItems.migrate())
        XCTAssertEqual(stored(sdk), ["": kSecAttrAccessibleAfterFirstUnlock as String])
        XCTAssertEqual(stored(), ["com.example.sdk": unlockedThisDevice])
        XCTAssertNil(getSync())
    }

    func testRemovingASharedItemRemovesItsV0565Copy() async throws {
        // setSharedItem without a group wrote the same unserviced item.
        write565Unserviced("shared-565")
        let before = try await page("getSharedItem", ["key": key]) as? [String: Any]
        XCTAssertEqual(before?["value"] as? String, "shared-565")
        let removed = try await page("removeSharedItem", ["key": key]) as? [String: Any]
        XCTAssertEqual(removed?["success"] as? Bool, true)
        XCTAssertEqual(stored(), [:])
        let after = try await page("getSharedItem", ["key": key]) as? [String: Any]
        XCTAssertTrue(after?["value"] is NSNull)
    }

    /// The sign-out a page makes: the session's change, posted once.
    private func signedOutChange(from previous: String) -> XCTestExpectation {
        let key = self.key
        return expectation(forNotification: CraftSession.changed, object: nil) { note in
            note.userInfo?["key"] as? String == key && note.userInfo?["token"] is NSNull
                && note.userInfo?["previous"] as? String == previous
        }
    }

    func testThePagesRemoveAlsoDeletesTheNativeScreensCopyAndReportsTheSignOut() async throws {
        // A native screen's sign-in, which getSync and the page both read.
        let set = try await native("set", [key, "token-native"]) as? Bool
        XCTAssertEqual(set, true)
        XCTAssertEqual(stored(), [CraftSecureItems.nativeService: unlockedThisDevice])
        let before = try await pageGet()
        XCTAssertEqual(before, "token-native")
        XCTAssertEqual(getSync(), "token-native")

        let change = signedOutChange(from: "token-native")
        let removed = try await page("secureRemove", ["key": key]) as? Bool
        XCTAssertEqual(removed, true)
        await fulfillment(of: [change], timeout: 2)
        try await assertSignedOut()
    }

    func testThePagesClearAlsoClearsTheNativeScreensCopies() async throws {
        let set = try await native("set", [key, "token-native"]) as? Bool
        XCTAssertEqual(set, true)
        let change = signedOutChange(from: "token-native")
        let cleared = try await page("secureClear", [:]) as? Bool
        XCTAssertEqual(cleared, true)
        await fulfillment(of: [change], timeout: 2)
        try await assertSignedOut()
    }

    func testThePageReadsAV0565NativeScreenValueBeforeAndAfterTheMigration() async throws {
        // Written by a native screen on v0.0.565, not a shareStorage key.
        write565Native("native-565")
        let before = try await pageGet()
        XCTAssertEqual(before, "native-565")
        CraftKeychain.forget(account: nil)
        XCTAssertTrue(CraftSecureItems.migrate())
        XCTAssertEqual(stored(), [CraftSecureItems.nativeService: unlockedThisDevice])
        let after = try await pageGet()
        XCTAssertEqual(after, "native-565")
        XCTAssertEqual(getSync(), "native-565")
    }

    func testAV0565SharedItemInTheAppsOwnGroupIsStillReadAndRemovedAfterTheMigration() async throws {
        let ownGroup = try XCTUnwrap(CraftSecureItems.defaultAccessGroup)
        for body in [["key": key], ["key": key, "group": ownGroup]] {
            // setSharedItem with no group (or the app's own) on v0.0.565:
            // the same unserviced item the page's secure storage wrote.
            write565Unserviced("shared-565")
            UserDefaults.standard.removeObject(forKey: CraftSecureItems.migratedKey)
            XCTAssertTrue(CraftSecureItems.migrate())
            XCTAssertEqual(stored(), [CraftSecureItems.webService: unlockedThisDevice])
            let read = try await page("getSharedItem", body) as? [String: Any]
            XCTAssertEqual(read?["value"] as? String, "shared-565", "\(body)")
            let removed = try await page("removeSharedItem", body) as? [String: Any]
            XCTAssertEqual(removed?["success"] as? Bool, true, "\(body)")
            XCTAssertEqual(stored(), [:], "\(body)")
            let after = try await page("getSharedItem", body) as? [String: Any]
            XCTAssertTrue(after?["value"] is NSNull, "\(body)")
        }
    }

    func testASharedItemFromV0566ToV0570IsStillReadAndThenSupersededOrRemoved() async throws {
        let earlier = "\(Bundle.main.bundleIdentifier ?? "craft").shared"
        // v0.0.566 to v0.0.570 kept shared items under the bundle's own service.
        write("shared-570", service: earlier, account: key)
        let read = try await page("getSharedItem", ["key": key]) as? [String: Any]
        XCTAssertEqual(read?["value"] as? String, "shared-570", "an update loses no shared item")
        // A new set lands under the fixed service and leaves no older copy behind.
        _ = try await page("setSharedItem", ["key": key, "value": "shared-571"])
        XCTAssertEqual(stored(), ["dev.craft.shared": unlockedThisDevice])
        let reread = try await page("getSharedItem", ["key": key]) as? [String: Any]
        XCTAssertEqual(reread?["value"] as? String, "shared-571")
        // A remove takes the older copy too, so it cannot come back.
        write("shared-570", service: earlier, account: key)
        let removed = try await page("removeSharedItem", ["key": key]) as? [String: Any]
        XCTAssertEqual(removed?["success"] as? Bool, true)
        XCTAssertEqual(stored(), [:])
        let after = try await page("getSharedItem", ["key": key]) as? [String: Any]
        XCTAssertTrue(after?["value"] is NSNull)
    }

    func testAnUnservicedItemIsCraftsOnlyInTheAppsOwnGroupAndUnknownWhileThatIsUnknown() {
        let aku = kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String
        func verdict(_ service: String?, _ accessible: String?, _ group: String?, own: String?) -> Bool? {
            CraftSecureItems.legacyUnservicedVerdict(service: service, accessible: accessible, group: group, ownGroup: { own })
        }
        // No group to compare: v0.0.565's, and the app's group is never asked.
        XCTAssertEqual(CraftSecureItems.legacyUnservicedVerdict(service: nil, accessible: aku, group: nil, ownGroup: {
            XCTFail("asked for the app's group without needing it"); return nil
        }), true)
        XCTAssertEqual(verdict("", aku, "", own: nil), true)
        XCTAssertEqual(verdict(nil, aku, "TEAM.app", own: "TEAM.app"), true)
        // A shared group's item is setSharedItem's, never moved or deleted.
        XCTAssertEqual(verdict(nil, aku, "group.shared", own: "TEAM.app"), false)
        // The app's group could not be learned: not taken for Craft's, and not settled.
        XCTAssertNil(verdict(nil, aku, "group.shared", own: nil))
        XCTAssertNil(verdict(nil, aku, "TEAM.app", own: ""))
        // Not Craft's at all.
        XCTAssertEqual(verdict("com.example.sdk", aku, "TEAM.app", own: "TEAM.app"), false)
        XCTAssertEqual(verdict(nil, kSecAttrAccessibleAfterFirstUnlock as String, "TEAM.app", own: "TEAM.app"), false)
        XCTAssertEqual(verdict(nil, nil, nil, own: nil), false)
    }

    func testAReadTheKeychainRefusedIsNotRemembered() {
        var reads = 0
        XCTAssertNil(CraftKeychain.lookup(account: key, service: "test") { reads += 1; return (nil, false) })
        XCTAssertEqual(CraftKeychain.lookup(account: key, service: "test") { reads += 1; return ("token", true) }, "token")
        XCTAssertEqual(CraftKeychain.lookup(account: key, service: "test") { reads += 1; return ("other", true) }, "token")
        XCTAssertEqual(reads, 2)
    }
}
