import UIKit
import XCTest
import JavaScriptCore
@testable import NativeRender

/// `nativeScriptThread: "background"`: a screen's JavaScript runs on a serial
/// thread of its own (CraftNativeScriptThread) and only UIKit runs on main.
/// These run the fixture screen (render-test.js) that way: it renders, hears
/// taps and typing, runs its timers, and goes away cleanly.
@MainActor
final class ScriptThreadUnitTests: XCTestCase {
    private var window: UIWindow?

    override func setUp() async throws {
        try await super.setUp()
        CraftNativeScriptThread.isBackground = true
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        // Whatever the last test queued finishes before main-thread mode returns.
        CraftNativeScriptThread.queue.sync {}
        CraftNativeScriptThread.isBackground = false
        try await super.tearDown()
    }

    private func find<T: UIView>(_ type: T.Type, key: String, below view: UIView) -> T? {
        if let match = view as? T, match.accessibilityIdentifier == key { return match }
        for child in view.subviews {
            if let match = find(type, key: key, below: child) { return match }
        }
        return nil
    }

    /// Lets the main run loop turn (renders arrive from the script thread as
    /// main-queue work) until `check` holds.
    private func until(_ what: String, timeout: TimeInterval = 10, _ check: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !check() {
            if Date() > deadline {
                XCTFail("Timed out waiting for \(what)")
                return
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private func mounted() -> CraftNativeScreenController {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        controller.loadViewIfNeeded()
        return controller
    }

    /// A hold is invisible to VoiceOver, so anything reachable only by
    /// holding needs custom actions to exist for a screen reader at all.
    /// The rotor reads `label`, the handler is told `name`, one handler
    /// serves every action, and clearing the prop takes them away again.
    func testAccessibilityActionsReachTheScriptAndSayWhichOneRan() throws {
        let controller = mounted()
        defer { controller.viewDidDisappear(false); window?.isHidden = true; window = nil }
        controller.evaluateScript("""
            globalThis.__actions = [];
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'EVENT') __actions.push(message.payload.handlerName + ':' + message.payload.nativeEvent.actionName);
            };
        """)
        controller.render([
            "id": "bubble", "type": "View", "key": "bubble",
            "props": [
                "testID": "bubble",
                "accessibilityLabel": "Thanks for telling us",
                "accessibilityActions": [
                    ["name": "copy", "label": "Copy"],
                    // No label: the rotor falls back to the name.
                    ["name": "report"],
                    // No name: nothing to tell the handler, so not an action.
                    ["label": "Nameless"],
                ],
            ],
            "events": ["onAccessibilityAction": "acted"],
        ])
        let bubble = try XCTUnwrap(find(UIView.self, key: "bubble", below: controller.view))
        XCTAssertEqual(bubble.accessibilityCustomActions?.map(\.name), ["Copy", "report"])
        // Actions on a view the rotor walks past are actions nobody can reach.
        XCTAssertTrue(bubble.isAccessibilityElement)
        for action in bubble.accessibilityCustomActions ?? [] {
            XCTAssertTrue(action.actionHandler?(action) ?? false, "\(action.name) did not report success")
        }
        XCTAssertEqual(controller.evaluateScript("__actions.join('|')")?.toString(), "acted:copy|acted:report")

        // Taking the actions away takes them off the view too: a stale Report
        // in the rotor would act on a message that no longer offers it.
        controller.render([
            "id": "bubble", "type": "View", "key": "bubble",
            "props": ["testID": "bubble", "accessibilityLabel": "Thanks for telling us"],
            "events": ["onAccessibilityAction": "acted"],
        ])
        let plain = try XCTUnwrap(find(UIView.self, key: "bubble", below: controller.view))
        XCTAssertTrue(plain.accessibilityCustomActions?.isEmpty ?? true)
    }

    func testSwitchEventsReachBackgroundScriptWithoutAnotherMainQueueTurn() throws {
        for solid in [false, true] {
            let controller = mounted()
            controller.evaluateScript("""
                globalThis.__switchEvents = [];
                globalThis.__stxNativeCallback = function(json) {
                    const message = JSON.parse(json);
                    if (message.type === 'EVENT') __switchEvents.push(message.payload.nativeEvent.value);
                };
            """)
            controller.render(["id": "toggle", "type": "Switch", "props": ["ios_solid": solid, "value": false],
                               "events": ["onValueChange": "changed"]])
            let toggle = try XCTUnwrap(find(UIControl.self, key: "toggle", below: controller.view))
            for value in [true, false, true] {
                if let native = toggle as? UISwitch { native.setOn(value, animated: false) }
                if let opaque = toggle as? CraftNativeSolidSwitch { opaque.setOn(value) }
                toggle.sendActions(for: .valueChanged)
            }
            // evaluateScript drains the serial script queue without yielding main.
            // A misplaced main-queue hop would leave the event list empty here.
            XCTAssertEqual(controller.evaluateScript("__switchEvents.join('|')")?.toString(), "true|false|true")
            controller.viewDidDisappear(false)
            window?.isHidden = true
            window = nil
        }
    }

    /// requestAnimationFrame rides the display (CraftNativeFrameClock): a run
    /// of frames in order, a cancelled callback skipped, a throwing one not
    /// stopping the rest, a hidden screen waiting until it is shown, and the
    /// display link stopping once nobody waits.
    func testAnimationFramesReachTheScriptThread() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        func number(_ script: String) -> Double { controller.evaluateScript(script)?.toDouble() ?? .nan }
        func wait(_ what: String, _ check: () -> Bool) {
            let deadline = Date().addingTimeInterval(10)
            while !check() {
                if Date() > deadline { XCTFail("Timed out waiting for \(what)"); return }
                RunLoop.main.run(until: Date().addingTimeInterval(0.005))
            }
        }

        controller.evaluateScript("""
            globalThis.__frames = [];
            requestAnimationFrame(function tick(time) { __frames.push(time); if (__frames.length < 20) requestAnimationFrame(tick); });
        """)
        wait("twenty frames") { number("__frames.length") == 20 }
        XCTAssertEqual(controller.evaluateScript("__frames.every(function(t, i) { return i === 0 || t > __frames[i - 1]; })")?.toBool(), true, controller.evaluateScript("JSON.stringify(__frames)")?.toString() ?? "missing frames")
        wait("the display link to stop") { !CraftNativeFrameClock.shared.isRunning }
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)

        controller.evaluateScript("""
            globalThis.__hits = 0;
            var gone = requestAnimationFrame(function() { __hits += 100; });
            requestAnimationFrame(function() { throw new Error('one callback failing'); });
            requestAnimationFrame(function() { __hits += 1; });
            cancelAnimationFrame(gone);
        """)
        wait("the frame") { number("__hits") == 1 }

        controller.screenVisibilityChanged(false)
        controller.evaluateScript("globalThis.__shown = 0; requestAnimationFrame(function() { __shown = 1; });")
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        XCTAssertEqual(number("__shown"), 0, "a hidden screen's frame waits")
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)
        controller.screenVisibilityChanged(true)
        wait("the frame once shown") { number("__shown") == 1 }
    }

    func testAnimationFrameCanCancelAnotherCallbackInTheSameBatch() throws {
        for background in [false, true] {
            CraftNativeScriptThread.isBackground = background
            let controller = mounted()
            until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
            controller.evaluateScript("""
                globalThis.__frameOrder = [];
                globalThis.__frameDone = false;
                var laterFrame;
                requestAnimationFrame(function() {
                    __frameOrder.push('first');
                    cancelAnimationFrame(laterFrame);
                    requestAnimationFrame(function() {
                        __frameOrder.push('next');
                        __frameDone = true;
                    });
                });
                laterFrame = requestAnimationFrame(function() { __frameOrder.push('cancelled'); });
            """)
            until("the following frame") { controller.evaluateScript("__frameDone")?.toBool() == true }
            XCTAssertEqual(controller.evaluateScript("JSON.stringify(__frameOrder)")?.toString(), "[\"first\",\"next\"]", "same-batch cancellation in mode \(background)")
            controller.viewDidDisappear(false)
            CraftNativeScriptThread.queue.sync {}
            window?.isHidden = true
            window = nil
        }
    }

    func testPreOriginTicksKeepTheRequestPendingInsteadOfDeliveringDuplicateZeroes() throws {
        CraftNativeScriptThread.isBackground = false
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        defer {
            controller.viewDidDisappear(false)
            CraftNativeFrameClock.shared.cancel(controller)
        }
        let origin = try XCTUnwrap(Mirror(reflecting: controller).descendant("frameTimeOrigin") as? CFTimeInterval)
        controller.evaluateScript("""
            globalThis.__startupFrames = [];
            requestAnimationFrame(function tick(time) {
                __startupFrames.push(time);
                if (__startupFrames.length < 3) requestAnimationFrame(tick);
            });
        """)
        // Consume registration as the real display clock does, then deliver
        // controlled ticks to the unchanged JavaScript rAF queue. No run-loop
        // pumping allows an actual vsync to race these boundary assertions.
        func tick(_ timestamp: CFTimeInterval) {
            CraftNativeFrameClock.shared.cancel(controller)
            controller.fireFrame(timestamp: timestamp)
        }
        for stale in [origin - 1, origin - 0.5] {
            tick(stale)
            XCTAssertEqual(controller.evaluateScript("__startupFrames.length")?.toInt32(), 0)
            XCTAssertEqual(Mirror(reflecting: controller).descendant("frameWanted") as? Bool, true)
            XCTAssertGreaterThan(CraftNativeFrameClock.shared.waitingCount, 0, "a rejected tick must rearm delivery")
        }
        tick(origin)
        XCTAssertEqual(controller.evaluateScript("JSON.stringify(__startupFrames)")?.toString(), "[0]")
        for stale in [origin, origin - 1, .nan, .infinity, -.infinity] {
            tick(stale)
            XCTAssertEqual(controller.evaluateScript("__startupFrames.length")?.toInt32(), 1)
            XCTAssertGreaterThan(CraftNativeFrameClock.shared.waitingCount, 0)
        }
        tick(origin + 0.016)
        tick(origin + 0.032)
        XCTAssertEqual(controller.evaluateScript("__startupFrames.length")?.toInt32(), 3)
        XCTAssertEqual(controller.evaluateScript("__startupFrames.every(function(t, i) { return Number.isFinite(t) && t >= 0 && (i === 0 || t > __startupFrames[i - 1]); })")?.toBool(), true)
        XCTAssertEqual(controller.evaluateScript("__startupFrames[1]")?.toDouble() ?? -1, 16, accuracy: 0.001)
        XCTAssertEqual(controller.evaluateScript("__startupFrames[2]")?.toDouble() ?? -1, 32, accuracy: 0.001)
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)
    }

    func testRejectedStartupTickPreservesCancellationAndTimeOriginAcrossHideAndShow() throws {
        CraftNativeScriptThread.isBackground = false
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        defer {
            controller.viewDidDisappear(false)
            CraftNativeFrameClock.shared.cancel(controller)
        }
        let origin = try XCTUnwrap(Mirror(reflecting: controller).descendant("frameTimeOrigin") as? CFTimeInterval)
        controller.evaluateScript("""
            globalThis.__startupHits = [];
            globalThis.__cancelStartup = requestAnimationFrame(function(time) { __startupHits.push('cancelled'); });
            requestAnimationFrame(function(time) { __startupHits.push(time); });
        """)
        CraftNativeFrameClock.shared.cancel(controller)
        controller.fireFrame(timestamp: origin - 0.01)
        controller.evaluateScript("cancelAnimationFrame(__cancelStartup)")
        controller.screenVisibilityChanged(false)
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)
        // A delivery captured before hiding must not consume the pending batch.
        controller.fireFrame(timestamp: origin + 1)
        XCTAssertEqual(controller.evaluateScript("__startupHits.length")?.toInt32(), 0)
        controller.screenVisibilityChanged(true)
        XCTAssertGreaterThan(CraftNativeFrameClock.shared.waitingCount, 0)
        CraftNativeFrameClock.shared.cancel(controller)
        controller.fireFrame(timestamp: origin + 2)
        XCTAssertEqual(controller.evaluateScript("JSON.stringify(__startupHits)")?.toString(), "[2000]", "showing must not reset the origin or revive a cancelled callback")
        controller.evaluateScript("requestAnimationFrame(function() { __startupHits.push('disposed'); });")
        controller.viewDidDisappear(false)
        controller.fireFrame(timestamp: origin + 3)
        XCTAssertEqual(controller.evaluateScript("JSON.stringify(__startupHits)")?.toString(), "[2000]")
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)
    }

    func testFrameTimestampsIgnoreJavaScriptClockChangesAcrossHideAndShow() throws {
        for background in [false, true] {
            CraftNativeScriptThread.isBackground = background
            let controller = mounted()
            until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
            controller.evaluateScript("""
                globalThis.__clockSamples = [];
                globalThis.__fakeClock = 100000;
                globalThis.performance = { now: function() { return __fakeClock; } };
                Date.now = function() { return __fakeClock; };
                requestAnimationFrame(function(time) {
                    __clockSamples.push(time);
                    requestAnimationFrame(function(next) { __clockSamples.push(next); });
                });
            """)
            until("initial clock samples") { controller.evaluateScript("__clockSamples.length")?.toInt32() == 2 }
            controller.screenVisibilityChanged(false)
            controller.evaluateScript("__fakeClock = -100000; requestAnimationFrame(function(time) { __clockSamples.push(time); });")
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertEqual(controller.evaluateScript("__clockSamples.length")?.toInt32(), 2)
            controller.screenVisibilityChanged(true)
            until("resumed clock sample") { controller.evaluateScript("__clockSamples.length")?.toInt32() == 3 }
            XCTAssertEqual(controller.evaluateScript("__clockSamples.every(function(t, i) { return Number.isFinite(t) && t >= 0 && (i === 0 || t > __clockSamples[i - 1]); })")?.toBool(), true, "native monotonic frame time in mode \(background)")
            controller.viewDidDisappear(false)
            CraftNativeScriptThread.queue.sync {}
            window?.isHidden = true
            window = nil
        }
    }

    func testQueuedDisplayFrameDoesNotRunAfterScreenDisposal() throws {
        // Drive visibility explicitly, without UIKit's initial appearance
        // re-showing a window-backed controller while the request is queued.
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
        controller.screenVisibilityChanged(false)
        controller.evaluateScript("globalThis.__lateFrame = 0; requestAnimationFrame(function() { __lateFrame += 1; });")
        var requested = false
        DispatchQueue.main.async { requested = true }
        until("the hidden request to reach main") { requested }
        let blocked = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        CraftNativeScriptThread.queue.async {
            blocked.signal()
            resume.wait()
        }
        defer { resume.signal() }
        XCTAssertEqual(blocked.wait(timeout: .now() + 10), .success)
        // Main can deliver vsync while the script queue is blocked. Disposal
        // must invalidate that queued delivery, not merely stop future vsyncs.
        controller.screenVisibilityChanged(true)
        XCTAssertGreaterThan(CraftNativeFrameClock.shared.waitingCount, 0)
        until("vsync queued behind the blocked script") { CraftNativeFrameClock.shared.waitingCount == 0 }
        controller.viewDidDisappear(false)
        resume.signal()
        CraftNativeScriptThread.queue.sync {}
        XCTAssertEqual(controller.evaluateScript("__lateFrame")?.toInt32(), 0)
        XCTAssertEqual(CraftNativeFrameClock.shared.waitingCount, 0)
    }

    func testTheScriptRunsOffTheMainThreadAndItsRenderLandsOnMain() throws {
        let controller = mounted()
        // The script was handed to its own thread: the first frame comes from there.
        until("the first render") { find(UILabel.self, key: "count", below: controller.view)?.text == "Count: 0" }
        XCTAssertEqual(controller.evaluateScript("typeof __stxNativeBridge")?.toString(), "object")
        XCTAssertEqual(controller.evaluateScript("navigator.languages")?.toArray() as? [String], Locale.preferredLanguages)
        XCTAssertEqual(controller.evaluateScript("navigator.language")?.toString(), Locale.preferredLanguages.first)
        // Work queued for the script runs off the main thread (a sync call from
        // main would run on main, so this asks asynchronously).
        var scriptOnMain: Bool?
        CraftNativeScriptThread.queue.async { let onMain = Thread.isMainThread; DispatchQueue.main.async { scriptOnMain = onMain } }
        until("the script thread to answer") { scriptOnMain != nil }
        XCTAssertEqual(scriptOnMain, false)
    }

    func testInitialFocusIsCapturedBeforeLaterMainThreadVisibilityChanges() throws {
        let started = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        CraftNativeScriptThread.queue.async {
            started.signal()
            resume.wait()
        }
        XCTAssertEqual(started.wait(timeout: .now() + 10), .success)
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.screenVisibilityChanged(false)
        controller.loadViewIfNeeded()
        // The mount is queued with hidden initial focus. A later appearance
        // must be delivered after mounting rather than changing that snapshot.
        controller.screenVisibilityChanged(true)
        resume.signal()
        until("the captured initial focus") {
            controller.evaluateScript("String(globalThis.__stxNativeFocused)")?.toString() == "false"
        }
    }

    func testATapAndTypingReachTheScriptAndItsUpdatesComeBack() throws {
        let controller = mounted()
        until("the first render") { find(UIButton.self, key: "increment", below: controller.view) != nil }
        let button = try XCTUnwrap(find(UIButton.self, key: "increment", below: controller.view))
        for _ in 0..<3 { button.sendActions(for: .touchUpInside) }
        until("three taps counted") { find(UILabel.self, key: "count", below: controller.view)?.text == "Count: 3" }

        let field = try XCTUnwrap(find(UITextField.self, key: "name-input", below: controller.view))
        for typed in ["A", "Ad", "Ada"] {
            field.text = typed
            field.sendActions(for: .editingChanged)
        }
        until("the name") { find(UILabel.self, key: "name", below: controller.view)?.text == "Hello Ada" }
        // What the person typed stays, whatever order the script answered in.
        XCTAssertEqual(field.text, "Ada")

        let toggle = try XCTUnwrap(find(UISwitch.self, key: "native-switch", below: controller.view))
        var expectedEvents: [String] = []
        for value in [true, false, true, false] {
            toggle.setOn(value, animated: false)
            toggle.sendActions(for: .valueChanged)
            expectedEvents.append("native-switch:\(value)")
            until("the switch value and its event history") {
                let status = find(UILabel.self, key: "switch-result", below: controller.view)
                return status?.text == (value ? "Switch on" : "Switch off")
                    && status?.accessibilityValue == expectedEvents.joined(separator: "|")
            }
            XCTAssertEqual(toggle.isOn, value)
            XCTAssertTrue(toggle === find(UISwitch.self, key: "native-switch", below: controller.view))
        }
    }

    func testTimersFireOnTheScriptThread() throws {
        let controller = mounted()
        until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
        controller.evaluateScript("globalThis.__fired = 0; setTimeout(function() { __fired += 1 }, 20); var id = setInterval(function() { __fired += 1; if (__fired >= 3) clearInterval(id) }, 20)")
        until("the timers") { controller.evaluateScript("__fired")?.toInt32() == 3 }
        // An interval cleared from inside itself never fires again.
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        XCTAssertEqual(controller.evaluateScript("__fired")?.toInt32(), 3)
    }

    func testSnapshotHostFunctionsDoNotOwnTheirScreen() throws {
        for background in [false, true] {
            CraftNativeScriptThread.isBackground = background
            weak var released: CraftNativeScreenController?
            var write: JSValue?
            var clear: JSValue?
            autoreleasepool {
                let controller = mounted()
                until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
                write = controller.evaluateScript("craftNativeSnapshotSet")
                clear = controller.evaluateScript("craftNativeSnapshotClear")
                XCTAssertEqual(write?.isObject, true)
                XCTAssertEqual(clear?.isObject, true)
                released = controller
                window?.rootViewController = nil
                window?.isHidden = true
                window = nil
            }
            CraftNativeScriptThread.queue.sync {}
            until("the snapshot host blocks to release their screen") { released == nil }
            // Keep the exported functions (and their JSContext) alive across
            // the assertion. Their owner must still be able to disappear.
            withExtendedLifetime([write, clear]) {
                XCTAssertNil(released, "host function ownership must not retain the screen in mode \(background)")
            }
        }
    }

    func testAScreenGoneOnTheMainThreadIsReleasedToo() throws {
        CraftNativeScriptThread.isBackground = false
        weak var released: CraftNativeScreenController?
        // Its own pool: what the test autoreleased on the way must not be what
        // keeps the screen.
        autoreleasepool {
            let controller = mounted()
            until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
            released = controller
            window?.rootViewController = nil
            window?.isHidden = true
            window = nil
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertNil(released, "the screen is released once its window lets it go")
    }

    func testAScreenGoneWhileItsScriptStillHasWorkGoesQuietly() throws {
        weak var released: CraftNativeScreenController?
        // Its own pool: what the test autoreleased on the way must not be what
        // keeps the screen.
        autoreleasepool {
            let controller = mounted()
            until("the first render") { find(UILabel.self, key: "count", below: controller.view) != nil }
            // Work still queued for the script, and a timer still pending, as
            // the screen goes.
            controller.evaluateScript("setTimeout(function() { globalThis.__late = true }, 50)")
            if let button = find(UIButton.self, key: "increment", below: controller.view) {
                for _ in 0..<5 { button.sendActions(for: .touchUpInside) }
            }
            released = controller
            window?.rootViewController = nil
            window?.isHidden = true
            window = nil
        }
        // Everything the script thread still held runs out, and nothing it
        // sends back has a screen to touch.
        CraftNativeScriptThread.queue.sync {}
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        CraftNativeScriptThread.queue.sync {}
        XCTAssertNil(released, "the screen is released, not kept alive by its script's queue")
    }
}
