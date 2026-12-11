import UIKit
import XCTest
import JavaScriptCore
import Network
@testable import NativeRender

/// Local loopback HTTP server for deterministic `Network.fetch` stage tests
/// (#613): `/api/stall` holds the TCP socket after reading headers, `/api/gated`
/// waits for `releaseGatedResponse()` before answering HTTP 200, and every
/// other route answers HTTP 200 immediately with `{"listings":80}`.
private final class LoopbackDirectoryServer: @unchecked Sendable {
    private let listener: NWListener
    private let ready = DispatchSemaphore(value: 0)
    private let gated = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var requests = 0
    private var held: [NWConnection] = []

    var arrivedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    init() throws {
        listener = try NWListener(using: .tcp, on: .any)
        listener.stateUpdateHandler = { [ready] state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global(qos: .userInitiated))
            self?.readRequest(connection, Data())
        }
        listener.start(queue: .global(qos: .userInitiated))
    }

    private func readRequest(_ connection: NWConnection, _ buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] chunk, _, complete, error in
            guard let self else { return connection.cancel() }
            var received = buffer
            if let chunk { received.append(chunk) }
            if let headerEnd = received.range(of: Data("\r\n\r\n".utf8)) {
                let headText = String(decoding: received[..<headerEnd.lowerBound], as: UTF8.self)
                let lines = headText.components(separatedBy: "\r\n")
                let firstLine = lines.first ?? ""
                let contentLength = lines
                    .first { $0.lowercased().hasPrefix("content-length:") }
                    .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
                if received.count - headerEnd.upperBound < contentLength {
                    if complete || error != nil { return connection.cancel() }
                    self.readRequest(connection, received)
                    return
                }
                let target = firstLine.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
                self.lock.lock()
                self.requests += 1
                if target.hasPrefix("/api/stall") {
                    self.held.append(connection)
                    self.lock.unlock()
                    return
                }
                self.lock.unlock()
                if target.hasPrefix("/api/gated") {
                    _ = self.gated.wait(timeout: .now() + 10)
                }
                let body = #"{"listings":80}"#
                let response = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
                connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
                return
            }
            if complete || error != nil { return connection.cancel() }
            self.readRequest(connection, received)
        }
    }

    func port() throws -> UInt16 {
        guard ready.wait(timeout: .now() + 5) == .success, let value = listener.port?.rawValue else {
            throw URLError(.cannotConnectToHost)
        }
        return value
    }

    func releaseGatedResponse() {
        gated.signal()
    }

    func stop() {
        listener.cancel()
        gated.signal()
        lock.lock()
        let pending = held
        held.removeAll()
        lock.unlock()
        pending.forEach { $0.cancel() }
    }
}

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

    // MARK: - Network.fetch timeout stage diagnostics (#613)

    private func withTempFramePacingLog<T>(_ body: (URL) throws -> T) throws -> T {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("craft-fetch-pacing-\(UUID().uuidString)")
        defer {
            CraftFramePacing.shared.configureForTesting(enabled: CraftFramePacing.isEnabledByDefault, directory: nil)
            try? FileManager.default.removeItem(at: directory)
        }
        CraftFramePacing.shared.configureForTesting(enabled: true, directory: directory)
        return try body(directory.appendingPathComponent("craft-frame-pacing.log"))
    }

    func testTimedOutFetchBeforeMainDispatchRecordsQueuedForMainAndRedactsSecrets() throws {
        CraftNativeFetchDiagnostics.shared.resetForTesting()
        defer { CraftNativeFetchDiagnostics.shared.resetForTesting() }

        try withTempFramePacingLog { traceLog in
            let controller = CraftNativeScreenController(config: CraftConfig(), routeName: "Home")
            controller.loadViewIfNeeded()
            defer { controller.viewDidDisappear(false) }
            // Drain initial setup on the background script thread first.
            CraftNativeScriptThread.queue.sync {}

            // Keep DispatchQueue.main occupied without pumping RunLoop.main so
            // `handle("API_REQUEST")` cannot run before JS's timeout cancels.
            controller.evaluateScript("""
                setTimeout(function() {
                    __stxNativeBridge.postMessage(JSON.stringify({
                        type: 'API_REQUEST',
                        id: 'dir-queued',
                        payload: {
                            version: 1,
                            module: 'Network',
                            method: 'fetch',
                            args: [{ url: 'https://user:secretPass@example.com:8443/api/directory?guestToken=topSecret#section', method: 'GET' }]
                        }
                    }));
                    setTimeout(function() {
                        __stxNativeBridge.postMessage(JSON.stringify({
                            type: 'API_CANCEL',
                            payload: { version: 1, requestId: 'dir-queued', reason: 'timeout' }
                        }));
                    }, 20);
                }, 0);
            """)
            let waitDeadline = Date().addingTimeInterval(5)
            while CraftNativeFetchDiagnostics.shared.recentTimeouts().isEmpty {
                if Date() > waitDeadline {
                    XCTFail("Timed out waiting for script-thread timeout while main is blocked")
                    break
                }
                Thread.sleep(forTimeInterval: 0.005)
            }

            let record = try XCTUnwrap(CraftNativeFetchDiagnostics.shared.recentTimeouts().last)
            XCTAssertEqual(record.requestId, "dir-queued")
            XCTAssertEqual(record.route, "Home")
            XCTAssertEqual(record.scriptThread, "background")
            XCTAssertEqual(record.stage, .queuedForMain)
            XCTAssertEqual(record.trigger, "js_timeout_cancel")
            XCTAssertEqual(record.url, "https://example.com:8443/api/directory")
            XCTAssertEqual(record.path, "/api/directory")
            for forbidden in ["secretPass", "topSecret", "guestToken", "#section"] {
                XCTAssertFalse(record.summary.contains(forbidden), "leaked \(forbidden) in \(record.summary)")
            }

            // Drain the background script producer before flushing the frame-pacing
            // file queue: `recordTimeout` publishes its in-memory entry and unlocks
            // before enqueueing the pacing line (#656).
            CraftNativeScriptThread.queue.sync {}
            CraftFramePacing.shared.flush()
            let trace = try String(contentsOf: traceLog, encoding: .utf8)
            XCTAssertTrue(trace.contains("capability Network.fetch /api/directory Home timeout="), trace)
            XCTAssertTrue(trace.contains("stage=queued_for_main"), trace)
            XCTAssertFalse(trace.contains("topSecret"), trace)
            XCTAssertFalse(trace.contains("secretPass"), trace)

            // Let main process the queued API_REQUEST and API_CANCEL without
            // duplicating the timeout record or leaking an active entry.
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertEqual(CraftNativeFetchDiagnostics.shared.recentTimeouts().count, 1)
            XCTAssertEqual(CraftNativeFetchDiagnostics.shared.activeCount, 0)
        }
    }

    func testTimedOutFetchDuringURLSessionDistinguishesAllThreeTimeoutTriggers() throws {
        CraftNativeFetchDiagnostics.shared.resetForTesting()
        let savedTimeout = CraftNativeActions.fetchRequestTimeoutSeconds
        defer {
            CraftNativeActions.fetchRequestTimeoutSeconds = savedTimeout
            CraftNativeFetchDiagnostics.shared.resetForTesting()
        }

        let server = try LoopbackDirectoryServer()
        defer { server.stop() }
        let port = try server.port()

        try withTempFramePacingLog { traceLog in
            let controller = CraftNativeScreenController(config: CraftConfig(), routeName: "Home")
            controller.loadViewIfNeeded()
            defer { controller.viewDidDisappear(false) }
            controller.evaluateScript("""
                globalThis.__fetchErrors = {};
                __stxNativeBridge.addMessageListener(function(raw) {
                    const message = JSON.parse(raw);
                    if (message.type === 'API_ERROR' && message.payload) {
                        __fetchErrors[message.payload.requestId] = message.payload;
                    }
                });
            """)

            // 1. JavaScript timeout cancellation while URLSession is waiting.
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_REQUEST',
                    id: 'dir-js-cancel',
                    payload: {
                        version: 1,
                        module: 'Network',
                        method: 'fetch',
                        args: [{ url: 'http://127.0.0.1:\(port)/api/stall?token=hidden1', method: 'POST', body: '{"market":"la"}' }]
                    }
                }));
            """)
            until("URLSession request body to reach stalling server") { server.arrivedCount == 1 }
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_CANCEL',
                    payload: { version: 1, requestId: 'dir-js-cancel', reason: 'timeout' }
                }));
            """)
            until("main cancellation and metrics collection to drain") {
                CraftNativeFetchDiagnostics.shared.activeCount == 0
                    && CraftNativeFetchDiagnostics.shared.recentTimeouts().last?.transportPhase != nil
            }
            let jsCancel = try XCTUnwrap(CraftNativeFetchDiagnostics.shared.recentTimeouts().last)
            XCTAssertEqual(jsCancel.requestId, "dir-js-cancel")
            XCTAssertEqual(jsCancel.method, "POST")
            XCTAssertEqual(jsCancel.stage, .waitingForURLSession)
            XCTAssertEqual(jsCancel.trigger, "js_timeout_cancel")
            XCTAssertEqual(jsCancel.taskState, "running")
            XCTAssertEqual(jsCancel.transportPhase, "waiting_for_response")
            XCTAssertEqual(jsCancel.bytesSent, 15)
            XCTAssertNotNil(jsCancel.mainQueueDelayMs)
            XCTAssertNotNil(jsCancel.workerDelayMs)
            XCTAssertNotNil(jsCancel.urlSessionDurationMs)

            // 2. Swift bridge deadline firing first.
            controller.capabilityTimeoutMilliseconds = 80
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_REQUEST',
                    id: 'dir-bridge-deadline',
                    payload: {
                        version: 1,
                        module: 'Network',
                        method: 'fetch',
                        args: [{ url: 'http://127.0.0.1:\(port)/api/stall?token=hidden2', method: 'GET' }]
                    }
                }));
            """)
            until("bridge deadline API_ERROR") {
                controller.evaluateScript("Boolean(__fetchErrors['dir-bridge-deadline'])")?.toBool() == true
            }
            let deadlineError = try XCTUnwrap(controller.evaluateScript("__fetchErrors['dir-bridge-deadline']")?.toDictionary())
            XCTAssertEqual(deadlineError["code"] as? String, "TIMEOUT")
            let deadlineMessage = try XCTUnwrap(deadlineError["message"] as? String)
            XCTAssertTrue(deadlineMessage.contains("stage=waiting_for_url_session"), deadlineMessage)
            XCTAssertTrue(deadlineMessage.contains("trigger=bridge_deadline"), deadlineMessage)

            // 3. URLSession's own request timeout firing first.
            controller.capabilityTimeoutMilliseconds = 5_000
            CraftNativeActions.fetchRequestTimeoutSeconds = 0.08
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_REQUEST',
                    id: 'dir-urlsession-timeout',
                    payload: {
                        version: 1,
                        module: 'Network',
                        method: 'fetch',
                        args: [{ url: 'http://127.0.0.1:\(port)/api/stall?token=hidden3', method: 'GET' }]
                    }
                }));
            """)
            until("URLSession timeout API_ERROR") {
                controller.evaluateScript("Boolean(__fetchErrors['dir-urlsession-timeout'])")?.toBool() == true
            }
            let urlTimeoutError = try XCTUnwrap(controller.evaluateScript("__fetchErrors['dir-urlsession-timeout']")?.toDictionary())
            XCTAssertEqual(urlTimeoutError["code"] as? String, "TIMEOUT")
            let urlTimeoutMessage = try XCTUnwrap(urlTimeoutError["message"] as? String)
            XCTAssertTrue(urlTimeoutMessage.contains("stage=waiting_for_url_session"), urlTimeoutMessage)
            XCTAssertTrue(urlTimeoutMessage.contains("trigger=url_session_timeout"), urlTimeoutMessage)
            XCTAssertTrue(urlTimeoutMessage.contains("urlError=\(URLError.timedOut.rawValue)"), urlTimeoutMessage)

            // Drain the background script producer before flushing the frame-pacing
            // file queue: `recordTimeout` publishes its in-memory entry and unlocks
            // before enqueueing the pacing line (#656).
            CraftNativeScriptThread.queue.sync {}
            CraftFramePacing.shared.flush()
            let trace = try String(contentsOf: traceLog, encoding: .utf8)
            let stallLines = trace.split(separator: "\n").filter { $0.contains("capability Network.fetch /api/stall Home") }
            XCTAssertEqual(stallLines.count, 3, "expected one timeout trace per stalled fetch, got:\n\(trace)")
            XCTAssertTrue(stallLines.allSatisfy { $0.contains("timeout=") && !$0.contains("took=") }, trace)
            XCTAssertFalse(trace.contains("hidden"), trace)
        }
    }

    func testTimedOutFetchAfterURLSessionCompletesDistinguishesMainQueueAndScriptDelivery() throws {
        CraftNativeFetchDiagnostics.shared.resetForTesting()
        defer { CraftNativeFetchDiagnostics.shared.resetForTesting() }

        let server = try LoopbackDirectoryServer()
        defer { server.stop() }
        let port = try server.port()

        try withTempFramePacingLog { traceLog in
            let controller = CraftNativeScreenController(config: CraftConfig(), routeName: "Home")
            controller.loadViewIfNeeded()
            defer { controller.viewDidDisappear(false) }

            // 1. URLSession finishes with HTTP 200 while DispatchQueue.main has
            // not yet run `complete` -> `reply`.
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_REQUEST',
                    id: 'dir-main-stall',
                    payload: {
                        version: 1,
                        module: 'Network',
                        method: 'fetch',
                        args: [{ url: 'http://127.0.0.1:\(port)/api/gated?guest=secretMain', method: 'GET' }]
                    }
                }));
            """)
            until("request reaches gated loopback server") {
                server.arrivedCount == 1 && CraftNativeFetchDiagnostics.shared.activeStage(forRequestId: "dir-main-stall") == .waitingForURLSession
            }
            // Release the HTTP 200 response without pumping RunLoop.main, so
            // URLSession's background delegate queue completes while main waits.
            server.releaseGatedResponse()
            let completedDeadline = Date().addingTimeInterval(5)
            while CraftNativeFetchDiagnostics.shared.activeStage(forRequestId: "dir-main-stall") != .urlSessionCompleted {
                if Date() > completedDeadline {
                    XCTFail("Timed out waiting for URLSession background completion")
                    break
                }
                Thread.sleep(forTimeInterval: 0.002)
            }
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_CANCEL',
                    payload: { version: 1, requestId: 'dir-main-stall', reason: 'timeout' }
                }));
            """)
            let mainStall = try XCTUnwrap(CraftNativeFetchDiagnostics.shared.recentTimeouts().last)
            XCTAssertEqual(mainStall.requestId, "dir-main-stall")
            XCTAssertEqual(mainStall.stage, .urlSessionCompleted)
            XCTAssertEqual(mainStall.httpStatus, 200)
            XCTAssertEqual(mainStall.responseBytes, 15)
            XCTAssertEqual(mainStall.transportPhase, "response_complete")
            XCTAssertNotNil(mainStall.mainReplyDelayMs)
            XCTAssertNil(mainStall.replyType)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            // 2. URLSession finishes with HTTP 200 AND main queues API_RESPONSE
            // onto CraftNativeScriptThread, where a timeout fires ahead of it.
            controller.evaluateScript("""
                __stxNativeBridge.postMessage(JSON.stringify({
                    type: 'API_REQUEST',
                    id: 'dir-script-stall',
                    payload: {
                        version: 1,
                        module: 'Network',
                        method: 'fetch',
                        args: [{ url: 'http://127.0.0.1:\(port)/api/directory?guest=secretScript', method: 'GET' }]
                    }
                }));
            """)
            let scriptHeld = DispatchSemaphore(value: 0)
            let fireScriptTimeout = DispatchSemaphore(value: 0)
            let scriptTimeoutFired = DispatchSemaphore(value: 0)
            let context = try XCTUnwrap(Mirror(reflecting: controller).descendant("jsContext") as? JSContext)
            CraftNativeScriptThread.queue.async {
                scriptHeld.signal()
                _ = fireScriptTimeout.wait(timeout: .now() + 5)
                context.evaluateScript("""
                    __stxNativeBridge.postMessage(JSON.stringify({
                        type: 'API_CANCEL',
                        payload: { version: 1, requestId: 'dir-script-stall', reason: 'timeout' }
                    }));
                """)
                scriptTimeoutFired.signal()
            }
            XCTAssertEqual(scriptHeld.wait(timeout: .now() + 5), .success)
            until("main queues API_RESPONSE behind held script thread") {
                CraftNativeFetchDiagnostics.shared.activeStage(forRequestId: "dir-script-stall") == .replyQueuedForJavaScript
            }
            fireScriptTimeout.signal()
            XCTAssertEqual(scriptTimeoutFired.wait(timeout: .now() + 5), .success)
            CraftNativeScriptThread.queue.sync {}
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            let scriptStall = try XCTUnwrap(CraftNativeFetchDiagnostics.shared.recentTimeouts().last)
            XCTAssertEqual(scriptStall.requestId, "dir-script-stall")
            XCTAssertEqual(scriptStall.stage, .replyQueuedForJavaScript)
            XCTAssertEqual(scriptStall.httpStatus, 200)
            XCTAssertEqual(scriptStall.responseBytes, 15)
            XCTAssertEqual(scriptStall.replyType, "API_RESPONSE")
            XCTAssertNotNil(scriptStall.scriptDeliveryDelayMs)
            XCTAssertEqual(CraftNativeFetchDiagnostics.shared.activeCount, 0)

            // Drain the background script producer before flushing the frame-pacing
            // file queue: `recordTimeout` publishes its in-memory entry and unlocks
            // before enqueueing the pacing line (#656).
            CraftNativeScriptThread.queue.sync {}
            CraftFramePacing.shared.flush()
            let trace = try String(contentsOf: traceLog, encoding: .utf8)
            XCTAssertTrue(trace.contains("stage=url_session_completed"), trace)
            XCTAssertTrue(trace.contains("stage=reply_queued_for_js"), trace)
            XCTAssertTrue(trace.contains("status=200"), trace)
            XCTAssertFalse(trace.contains("secretMain"), trace)
            XCTAssertFalse(trace.contains("secretScript"), trace)
        }
    }

    func testCompletedAndAbortedBackgroundFetchesDeliverCleanlyAndLeaveNoActiveDiagnostics() throws {
        CraftNativeFetchDiagnostics.shared.resetForTesting()
        defer { CraftNativeFetchDiagnostics.shared.resetForTesting() }

        let server = try LoopbackDirectoryServer()
        defer { server.stop() }
        let port = try server.port()

        let controller = CraftNativeScreenController(config: CraftConfig(), routeName: "Home")
        controller.loadViewIfNeeded()
        defer { controller.viewDidDisappear(false) }
        controller.evaluateScript("""
            globalThis.__okResponse = null;
            __stxNativeBridge.addMessageListener(function(raw) {
                const message = JSON.parse(raw);
                if (message.type === 'API_RESPONSE' && message.payload && message.payload.requestId === 'dir-ok') {
                    __okResponse = message.payload.data;
                }
            });
            __stxNativeBridge.postMessage(JSON.stringify({
                type: 'API_REQUEST',
                id: 'dir-ok',
                payload: {
                    version: 1,
                    module: 'Network',
                    method: 'fetch',
                    args: [{ url: 'http://127.0.0.1:\(port)/api/directory', method: 'GET' }]
                }
            }));
        """)
        until("HTTP 200 response delivered to background script") {
            controller.evaluateScript("__okResponse !== null")?.toBool() == true
        }
        XCTAssertEqual(controller.evaluateScript("__okResponse.status")?.toInt32(), 200)
        XCTAssertEqual(controller.evaluateScript("__okResponse.body")?.toString(), #"{"listings":80}"#)
        XCTAssertTrue(CraftNativeFetchDiagnostics.shared.recentTimeouts().isEmpty)
        XCTAssertEqual(CraftNativeFetchDiagnostics.shared.activeCount, 0)

        // Caller abort (no `reason: "timeout"`) discards active tracking cleanly.
        controller.evaluateScript("""
            __stxNativeBridge.postMessage(JSON.stringify({
                type: 'API_REQUEST',
                id: 'dir-abort',
                payload: {
                    version: 1,
                    module: 'Network',
                    method: 'fetch',
                    args: [{ url: 'http://127.0.0.1:\(port)/api/stall', method: 'GET' }]
                }
            }));
        """)
        until("aborted request reaches stalling server") { server.arrivedCount >= 2 }
        controller.evaluateScript("""
            __stxNativeBridge.postMessage(JSON.stringify({
                type: 'API_CANCEL',
                payload: { version: 1, requestId: 'dir-abort' }
            }));
        """)
        until("aborted request cleaned up") { CraftNativeFetchDiagnostics.shared.activeCount == 0 }
        XCTAssertTrue(CraftNativeFetchDiagnostics.shared.recentTimeouts().isEmpty)
    }
}
