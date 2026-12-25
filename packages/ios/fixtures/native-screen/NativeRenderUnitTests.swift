import Combine
import UIKit
import MapKit
import CoreLocation
import XCTest
import HealthKit
import UserNotifications
@testable import NativeRender

private final class NotificationMediaProtocol: URLProtocol {
    private let lock = NSLock()
    private var stopped = false
    static let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=")!
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { lock.lock(); stopped = true; lock.unlock() }
    override func startLoading() {
        let url = request.url!
        if url.path == "/stall" { return }
        let mime = url.path == "/html" ? "text/html" : "image/png"
        var headers = ["Content-Type": mime]
        if url.path == "/large-header" { headers["Content-Length"] = "10485761" }
        let response = HTTPURLResponse(url: url, statusCode: url.path == "/missing" ? 404 : 200,
                                       httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let chunks = url.path == "/chunked" ? 11 : 1
        for _ in 0..<chunks {
            lock.lock(); let cancelled = stopped; lock.unlock()
            if cancelled { return }
            let data = url.path == "/chunked" ? Data(repeating: 1, count: 1024 * 1024)
                : url.path == "/corrupt" ? Data("not an image".utf8) : Self.png
            client?.urlProtocol(self, didLoad: data)
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor
final class RemoteNotificationAttachmentUnitTests: XCTestCase {
    private var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("remote-test-\(UUID().uuidString)")
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    private func worker(timeout: TimeInterval = 5) -> CraftRemoteNotificationDelivery {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotificationMediaProtocol.self]
        return CraftRemoteNotificationDelivery(configuration: configuration, root: root, timeout: timeout)
    }

    private func content(_ paths: [String]) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "New route"
        content.body = "Trail photo"
        content.categoryIdentifier = "message"
        content.threadIdentifier = "trail-1"
        content.userInfo = ["routeId": "123", "craftAttachments": paths.enumerated().map {
            ["id": "media-\($0.offset)", "url": "https://media.example\($0.element)"]
        }]
        return content
    }

    private func deliver(_ content: UNNotificationContent, timeout: TimeInterval = 5) async -> UNNotificationContent {
        let worker = worker(timeout: timeout)
        return await withCheckedContinuation { next in worker.start(content) { next.resume(returning: $0) } }
    }

    func testDownloadsAllMediaPreservesPayloadAndKeepsFilesAfterHandoff() async throws {
        let original = content(["/first", "/second"])
        let worker = worker()
        let delivered = await withCheckedContinuation { next in worker.start(original) { next.resume(returning: $0) } }
        XCTAssertEqual(delivered.title, original.title)
        XCTAssertEqual(delivered.body, original.body)
        XCTAssertEqual(delivered.categoryIdentifier, original.categoryIdentifier)
        XCTAssertEqual(delivered.threadIdentifier, original.threadIdentifier)
        XCTAssertTrue(NSDictionary(dictionary: delivered.userInfo).isEqual(to: original.userInfo))
        XCTAssertEqual(delivered.attachments.map(\.identifier), ["media-0", "media-1"])
        worker.expire() // a late deadline cannot revoke already handed-off files
        for attachment in delivered.attachments {
            XCTAssertEqual(try Data(contentsOf: attachment.url), NotificationMediaProtocol.png)
        }
    }

    func testMalformedPayloadsNeverDownloadAndReturnOriginal() async {
        let entry = ["id": "photo", "url": "https://media.example/image"]
        let invalid: [Any] = [NSNull(), "image", [], [7], [entry, entry], Array(repeating: entry, count: 11),
                              [["id": " ", "url": "https://media.example/image"]],
                              [["id": "photo", "url": "http://media.example/image"]],
                              [["id": "photo", "url": "https://user:password@media.example/image"]],
                              [["id": "photo", "url": "file:///tmp/image.png"]]]
        for value in invalid {
            let original = content([])
            original.userInfo["craftAttachments"] = value
            let delivered = await deliver(original)
            XCTAssertTrue(delivered === original)
            XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        }
    }

    func testHTTPTypeCorruptionAndBothSizeLimitsFallBackAndCleanPartialFiles() async throws {
        for path in ["/missing", "/html", "/corrupt", "/large-header", "/chunked"] {
            // The first valid attachment must also be discarded if the second fails.
            let original = content(["/first", path])
            let delivered = await deliver(original)
            XCTAssertTrue(delivered === original, path)
            XCTAssertTrue(delivered.attachments.isEmpty, path)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [], path)
        }
    }

    func testDeadlineReturnsOriginalWithoutWaitingForNetwork() async throws {
        let original = content(["/stall"])
        let delivered = await deliver(original, timeout: 0.05)
        XCTAssertTrue(delivered === original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testExpiryAndLateNetworkCompletionOnlyDeliverOnce() async throws {
        let original = content(["/stall"])
        let worker = worker()
        let done = expectation(description: "exactly one completion")
        done.assertForOverFulfill = true
        worker.start(original) { delivered in XCTAssertTrue(delivered === original); done.fulfill() }
        worker.expire()
        worker.expire()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        worker.urlSession(session, task: session.dataTask(with: URL(string: "https://media.example/stall")!), didCompleteWithError: nil)
        await fulfillment(of: [done], timeout: 3)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }

    func testRedirectCannotDowngradeHTTPS() async throws {
        let worker = worker()
        let original = content(["/stall"])
        let done = expectation(description: "fallback")
        let redirect = expectation(description: "redirect denied")
        worker.start(original) { delivered in XCTAssertTrue(delivered === original); done.fulfill() }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let url = URL(string: "https://media.example/stall")!
        worker.urlSession(session, task: session.dataTask(with: url),
            willPerformHTTPRedirection: HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: nil)!,
            newRequest: URLRequest(url: URL(string: "http://media.example/image")!)) { request in
                XCTAssertNil(request); redirect.fulfill()
            }
        await fulfillment(of: [done, redirect], timeout: 3)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }
}

@MainActor
final class NativeNotificationActionUnitTests: XCTestCase {
    private func attachmentImage() throws -> URL {
        let url = try CraftNativeFiles.newFile(named: "notification.png")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        try XCTUnwrap(image.pngData()).write(to: url)
        return url
    }

    func testAttachmentsPreserveOriginalAndSurviveUntilSchedulingCompletes() throws {
        let source = try attachmentImage()
        defer { CraftNativeFiles.remove(source.path) }
        let original = try Data(contentsOf: source)
        for failed in [false, true] {
            let staged = try CraftNotificationAttachments([["id": "photo", "path": source.path]])
            let folder = try XCTUnwrap(staged.directory)
            let attachment = try XCTUnwrap(staged.attachments.first)
            XCTAssertEqual(attachment.identifier, "photo")
            XCTAssertNotEqual(attachment.url, source)
            XCTAssertEqual(try Data(contentsOf: attachment.url), original)
            let content = UNMutableNotificationContent()
            content.attachments = staged.attachments
            let request = UNNotificationRequest(identifier: "photo-test", content: content, trigger: nil)
            var answer: ((Error?) -> Void)?
            var completed = false
            staged.schedule(request, submit: { received, callback in
                XCTAssertEqual(received.content.attachments.count, 1)
                answer = callback
            }) { error in
                completed = true
                XCTAssertEqual(error != nil, failed)
                XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
            }
            XCTAssertFalse(completed)
            XCTAssertTrue(FileManager.default.fileExists(atPath: attachment.url.path))
            answer?(failed ? NSError(domain: "test", code: 1) : nil)
            XCTAssertTrue(completed)
            XCTAssertEqual(try Data(contentsOf: source), original)
            staged.cleanup() // repeated cleanup cannot remove the source
            XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        }
    }

    func testAttachmentAbandonmentCleansOnlyStagingNotSystemOwnedCopy() throws {
        let source = try attachmentImage()
        defer { CraftNativeFiles.remove(source.path) }
        var staged: CraftNotificationAttachments? = try CraftNotificationAttachments([["id": "photo", "path": source.path]])
        let folder = try XCTUnwrap(staged?.directory)
        let copy = try XCTUnwrap(staged?.attachments.first?.url)
        let systemCopy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: systemCopy) }
        // Simulate the OS moving an accepted copy out of our staging folder.
        try FileManager.default.moveItem(at: copy, to: systemCopy)
        staged = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: systemCopy.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testAttachmentValidationRejectsMalformedUnownedAndOversizedFiles() throws {
        let source = try attachmentImage()
        defer { CraftNativeFiles.remove(source.path) }
        let entry = ["id": "photo", "path": source.path]
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try FileManager.default.copyItem(at: source, to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        let link = try CraftNativeFiles.newFile(named: "link.png")
        defer { try? FileManager.default.removeItem(at: link.deletingLastPathComponent()) }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        let invalid: [Any] = [NSNull(), "photo", [7], [entry, entry], Array(repeating: entry, count: 11),
                         [["id": " ", "path": source.path]], [["id": "photo", "path": outside.path]],
                         [["id": "photo", "path": link.path]], [["id": "photo", "path": source.path + ".missing"]]]
        for raw in invalid {
            XCTAssertThrowsError(try CraftNotificationAttachments(raw))
        }
        let oversized = try CraftNativeFiles.newFile(named: "large.png")
        FileManager.default.createFile(atPath: oversized.path, contents: nil)
        defer { CraftNativeFiles.remove(oversized.path) }
        let handle = try FileHandle(forWritingTo: oversized)
        try handle.truncate(atOffset: 50 * 1024 * 1024 + 1)
        try handle.close()
        XCTAssertThrowsError(try CraftNotificationAttachments([["id": "large", "path": oversized.path]]))
        XCTAssertNil(try CraftNotificationAttachments(nil).directory)
        XCTAssertTrue(try CraftNotificationAttachments([]).attachments.isEmpty)
    }

    func testBadMediaRollsBackEarlierStagedAttachments() throws {
        let source = try attachmentImage()
        let bad = try CraftNativeFiles.newFile(named: "bad.unsupported")
        try Data("not media".utf8).write(to: bad)
        defer { CraftNativeFiles.remove(source.path); CraftNativeFiles.remove(bad.path) }
        func folders() throws -> Set<String> {
            Set(try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
                .filter { $0.hasPrefix("craft-notification-") })
        }
        let before = try folders()
        XCTAssertThrowsError(try CraftNotificationAttachments([
            ["id": "photo", "path": source.path], ["id": "bad", "path": bad.path],
        ]))
        XCTAssertEqual(try folders(), before)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: bad.path))
    }

    func testNativeScheduleRejectsBadAttachmentsBeforeRequestingPermission() async {
        var config = CraftConfig()
        config.enableLocalNotifications = true
        let result = await withCheckedContinuation { next in
            CraftNativeActions.perform(requestToken: UUID().uuidString, version: 1, module: "Notifications",
                method: "schedule", args: [["title": "Photo", "attachments": "invalid"]], config: config) {
                    next.resume(returning: $0)
                }
        }
        switch result {
        case .success: XCTFail("Malformed attachments must not silently schedule a text-only notification")
        case .failure(let error): XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        }
    }

    func testNotificationPermissionAndAddFailuresCleanStagingAndPreserveOriginal() async throws {
        let source = try attachmentImage()
        defer { CraftNativeFiles.remove(source.path) }
        let original = try Data(contentsOf: source)
        func folders() throws -> Set<String> {
            Set(try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
                .filter { $0.hasPrefix("craft-notification-") })
        }
        let before = try folders()
        for code in ["PERMISSION_DENIED", "NOTIFICATION_ERROR", "success"] {
            var submissions = 0
            let result = await withCheckedContinuation { next in
                CraftNativeActions.notifications(requestToken: UUID().uuidString, method: "schedule",
                    args: [["id": "photo-test", "title": "Photo", "attachments": [["id": "photo", "path": source.path]]]],
                    completion: { next.resume(returning: $0) },
                    authorize: { $0(code != "PERMISSION_DENIED", nil) },
                    submit: { request, callback in
                        submissions += 1
                        XCTAssertEqual(request.content.title, "Photo")
                        XCTAssertEqual(request.content.attachments.first?.identifier, "photo")
                        XCTAssertTrue(FileManager.default.fileExists(atPath: request.content.attachments[0].url.path))
                        callback(code == "NOTIFICATION_ERROR" ? NSError(domain: "test", code: 1) : nil)
                    })
            }
            switch result {
            case .success(let id): XCTAssertEqual(code, "success"); XCTAssertEqual(id as? String, "photo-test")
            case .failure(let error): XCTAssertEqual(error.code, code)
            }
            XCTAssertEqual(submissions, code == "PERMISSION_DENIED" ? 0 : 1)
            XCTAssertEqual(try folders(), before)
            XCTAssertEqual(try Data(contentsOf: source), original)
        }
    }

    func testCancelledNotificationWaitingForPermissionDiscardsCopiesWithoutScheduling() async throws {
        let source = try attachmentImage()
        defer { CraftNativeFiles.remove(source.path) }
        let token = UUID().uuidString
        var permission: ((Bool, Error?) -> Void)?
        var stagedFolders: [URL] = []
        CraftNativeActions.notifications(requestToken: token, method: "schedule",
            args: [["title": "Photo", "attachments": [["id": "photo", "path": source.path]]]],
            completion: { _ in XCTFail("Disposed request must not receive a callback") },
            authorize: { callback in
                permission = callback
                stagedFolders = ((try? FileManager.default.contentsOfDirectory(
                    at: FileManager.default.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [])
                    .filter { $0.lastPathComponent.hasPrefix("craft-notification-") }
            }, submit: { _, _ in XCTFail("Cancelled request must not schedule") })
        XCTAssertEqual(stagedFolders.count, 1)
        CraftNativeActions.cancel(requestToken: token)
        try XCTUnwrap(permission)(true, nil)
        // `complete` consumes the cancellation on the main queue without calling JS.
        await withCheckedContinuation { next in DispatchQueue.main.async { next.resume() } }
        XCTAssertFalse(CraftNativeActions.isCancelled(token))
        XCTAssertTrue(stagedFolders.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testLocalCategoriesAdvertiseBackgroundAcknowledgementWithoutPushOrRefresh() async throws {
        var config = CraftConfig()
        config.enableLocalNotifications = true
        config.notificationCategories = [CraftNotificationCategory(id: "message", actions: [])]
        XCTAssertFalse(config.enablePushNotifications)
        XCTAssertNil(config.backgroundRefresh)
        XCTAssertTrue(CraftNativeActions.capabilities(config: config).contains("background"))
        let screen = CraftNativeScreenController(config: config)
        screen.loadViewIfNeeded()
        defer { screen.viewDidDisappear(false) }
        var acknowledged = false
        let id = CraftBackgroundWork.shared.hold { _ in acknowledged = true }
        screen.evaluateScript("""
            globalThis.__backgroundResult = null;
            __stxNativeBridge.postMessage(JSON.stringify({type:'API_REQUEST', id:'notification-ack-test',
              payload:{version:1,module:'Background',method:'complete',args:[true,'\(id)']}}));
        """)
        for _ in 0..<100 {
            if acknowledged { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(acknowledged)
        CraftBackgroundWork.shared.release(id)
    }

    func testCategoriesCarryActionFlagsAndInlineReply() throws {
        let json = #"[{"id":"message","actions":[{"id":"reply","title":"Reply","textInput":{"buttonTitle":"Send","placeholder":"Your reply"}},{"id":"delete","title":"Delete","destructive":true,"foreground":true,"authenticationRequired":true}]}]"#
        let categories = try JSONDecoder().decode([CraftNotificationCategory].self, from: Data(json.utf8))
        let registered = try XCTUnwrap(CraftNotificationCategory.registered(categories).first)
        XCTAssertEqual(registered.identifier, "message")
        let reply = try XCTUnwrap(registered.actions.first as? UNTextInputNotificationAction)
        XCTAssertEqual(reply.textInputButtonTitle, "Send")
        XCTAssertEqual(reply.textInputPlaceholder, "Your reply")
        XCTAssertFalse(reply.options.contains(.foreground))
        XCTAssertEqual(registered.actions[1].options, [.destructive, .foreground, .authenticationRequired])
    }

    func testLocalNotificationGroupingAndInterruptionLevel() throws {
        let content = UNMutableNotificationContent()
        try CraftNotificationCategory.apply(["categoryId": "message", "threadIdentifier": "thread-1", "interruptionLevel": "timeSensitive"], to: content)
        XCTAssertEqual(content.categoryIdentifier, "message")
        XCTAssertEqual(content.threadIdentifier, "thread-1")
        XCTAssertEqual(content.interruptionLevel, .timeSensitive)
        XCTAssertThrowsError(try CraftNotificationCategory.apply(["interruptionLevel": "critical"], to: content))
        XCTAssertThrowsError(try CraftNotificationCategory.apply(["threadIdentifier": 7], to: content))
    }

    func testColdActionQueuesReplyAndCompletesExactlyOnceAfterAcknowledgement() throws {
        let manager = CraftEventManager()
        manager.configure(appScript: true, page: false)
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = "message"
        content.userInfo = ["thread": "abc", "actionId": "payload-must-not-overwrite-metadata"]
        let request = UNNotificationRequest(identifier: "notification-7", content: content, trigger: nil)
        var completed = 0
        manager.handleNotificationAction(request: request, action: "reply", userText: "Hello 👋", completion: { completed += 1 })
        XCTAssertEqual(completed, 0)
        var received = 0
        manager.appScriptReady { event, detail in
            received += 1
            XCTAssertEqual(event, "craftNotificationAction")
            XCTAssertEqual(detail["actionId"] as? String, "reply")
            XCTAssertEqual(detail["notificationId"] as? String, "notification-7")
            XCTAssertEqual(detail["categoryId"] as? String, "message")
            XCTAssertEqual(detail["userText"] as? String, "Hello 👋")
            XCTAssertEqual((detail["data"] as? [String: Any])?["thread"] as? String, "abc")
            let id = detail["id"] as? String
            XCTAssertNotNil(id)
            CraftBackgroundWork.shared.complete(id: id, ok: true)
            CraftBackgroundWork.shared.complete(id: id, ok: true)
        }
        XCTAssertEqual(received, 1)
        XCTAssertEqual(completed, 1)
        let noListener = CraftEventManager()
        noListener.configure(appScript: false, page: false)
        noListener.handleNotificationAction(request: request, action: "delete", userText: nil, completion: { completed += 1 })
        XCTAssertEqual(completed, 2, "An unhandled action must release iOS immediately")
    }
}

@MainActor
final class NativeContextMenuUnitTests: XCTestCase {
    func testDeferredMenuProviderRejectsChangedItemsHandlersAndDetachment() {
        for change in ["items", "handler", "detach"] {
            let view = UIView()
            let host = CraftNativeContextMenu(view: view)
            let items: [[String: Any]] = [["id": "copy", "title": "Copy"]]
            host.update(items, handler: "original") { _ in }
            // UIKit requests this provider when presentation starts, which can
            // happen after reconciliation has changed the view's menu.
            let pending = host.menuProvider()
            switch change {
            case "items": host.update([["id": "report", "title": "Report"]], handler: "original") { _ in }
            case "handler": host.update(items, handler: "replacement") { _ in }
            default: host.detach()
            }
            XCTAssertNil(pending([]), "A deferred provider must not cross a \(change) boundary")
            if change != "detach" {
                XCTAssertNotNil(host.menuProvider()([]), "A fresh request must still present the current menu")
            }
        }
    }

    func testDeferredMenuProviderSurvivesUnchangedRenderWithoutRetainingItsOwner() throws {
        let view = UIView()
        var host: CraftNativeContextMenu? = CraftNativeContextMenu(view: view)
        weak var weakHost = host
        let items: [[String: Any]] = [["id": "copy", "title": "Copy"]]
        host?.update(items, handler: "same") { _ in }
        let pending = try XCTUnwrap(host).menuProvider()
        host?.update(items, handler: "same") { _ in }
        XCTAssertEqual(try XCTUnwrap(pending([])).children.first?.title, "Copy")
        host = nil
        XCTAssertNil(weakHost)
        XCTAssertNil(pending([]))
    }

    func testAccessibilityActionsRejectReplacedDisabledAndUnmountedSelections() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ names: [String], disabled: Bool = false) -> [String: Any] {
            ["type": "Text", "props": ["key": "bubble", "accessibilityLabel": "Message",
                "accessibilityState": ["disabled": disabled],
                "accessibilityActions": names.map { ["name": $0, "label": $0] }],
             "events": ["onAccessibilityAction": "chosen"], "children": ["Message"]]
        }
        func find(_ view: UIView) -> UIView? {
            if view.accessibilityIdentifier == "bubble" { return view }
            return view.subviews.compactMap(find).first
        }
        screen.render(document(["copy", "report"]))
        let bubble = try XCTUnwrap(find(screen.view))
        let original = try XCTUnwrap(bubble.accessibilityCustomActions)
        screen.render(document(["report"]))
        for action in original { XCTAssertEqual(action.actionHandler?(action), false) }
        let current = try XCTUnwrap(bubble.accessibilityCustomActions?.first)
        screen.render(document(["report"], disabled: true))
        XCTAssertNil(bubble.accessibilityCustomActions)
        XCTAssertEqual(current.actionHandler?(current), false)
        screen.render(document(["copy"]))
        let removed = try XCTUnwrap(bubble.accessibilityCustomActions?.first)
        screen.render(["type": "View", "children": []])
        XCTAssertNil(bubble.accessibilityCustomActions)
        XCTAssertEqual(removed.actionHandler?(removed), false)
    }

    func testUnchangedMenuSurvivesAnUnrelatedRenderButChangedHandlerInvalidatesIt() {
        let view = UIView()
        let host = CraftNativeContextMenu(view: view)
        let items: [[String: Any]] = [["id": "copy", "title": "Copy"]]
        var count = 0
        host.update(items, handler: "same") { _ in count += 1 }
        let original = host.selection("copy")
        host.update(items, handler: "same") { _ in count += 2 }
        original()
        XCTAssertEqual(count, 2)
        host.update(items, handler: "different") { _ in count += 4 }
        original()
        XCTAssertEqual(count, 2)
        host.selection("copy")()
        XCTAssertEqual(count, 6)
    }

    func testMenuAttributesAndStaleSelections() throws {
        let view = UIView()
        let host = CraftNativeContextMenu(view: view)
        var selected: [String] = []
        let entries = CraftNativeContextMenu.entries([
            ["id": "copy", "title": "Copy", "symbol": "doc.on.doc"],
            ["id": "report", "title": "Report", "destructive": true],
            ["id": "blocked", "title": "Blocked", "disabled": true],
            ["id": "copy", "title": "Duplicate"], ["id": "", "title": "Invalid"],
        ])
        XCTAssertEqual(entries.count, 3)
        host.update(entries) { selected.append($0) }
        XCTAssertTrue(view.interactions.contains { $0 === host.interaction })
        let menu = host.menu()
        XCTAssertNotNil(menu.children[0].image)
        XCTAssertTrue((menu.children[1] as? UIAction)?.attributes.contains(.destructive) == true)
        XCTAssertTrue((menu.children[2] as? UIAction)?.attributes.contains(.disabled) == true)
        host.selection("copy")()
        host.selection("blocked")()
        XCTAssertEqual(selected, ["copy"])
        let stale = host.selection("report")
        host.update([["id": "report", "title": "Changed"]]) { selected.append("new:" + $0) }
        stale()
        host.selection("report")()
        XCTAssertEqual(selected, ["copy", "new:report"])
        let detached = host.selection("report")
        host.detach()
        detached()
        XCTAssertFalse(view.interactions.contains { $0 === host.interaction })
        XCTAssertEqual(selected.count, 2)
    }

    func testRetainedNodeInstallsRemovesAndDisablesItsOwnMenu() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ enabled: Bool, menu: Bool = true, template: Bool = false) -> [String: Any] {
            ["type": "Text", "props": ["key": "bubble", "disabled": !enabled,
                template ? "contextmenu" : "contextMenu": menu ? [["id": "report", "title": "Report"]] : []],
             "events": template ? ["onLongPress": "chosen"] : ["onContextMenuAction": "chosen", "onLongPress": "held"], "children": ["Message"]]
        }
        func find(_ view: UIView) -> UIView? {
            if view.accessibilityIdentifier == "bubble" { return view }
            return view.subviews.compactMap(find).first
        }
        screen.render(document(true))
        let bubble = try XCTUnwrap(find(screen.view))
        XCTAssertTrue(bubble.isUserInteractionEnabled)
        XCTAssertEqual(bubble.interactions.filter { $0 is UIContextMenuInteraction }.count, 1)
        for enabled in [true, false, true] {
            screen.render(document(enabled))
            XCTAssertTrue(find(screen.view) === bubble)
            XCTAssertEqual(bubble.interactions.filter { $0 is UIContextMenuInteraction }.count, enabled ? 1 : 0)
        }
        // The actual STX compiler shape must mount the same retained menu.
        screen.render(document(true, template: true))
        XCTAssertTrue(find(screen.view) === bubble)
        XCTAssertEqual(bubble.interactions.filter { $0 is UIContextMenuInteraction }.count, 1)
        XCTAssertFalse((bubble.gestureRecognizers ?? []).contains { $0 is UILongPressGestureRecognizer })
        screen.render(document(true, menu: false))
        XCTAssertFalse(bubble.interactions.contains { $0 is UIContextMenuInteraction })
        XCTAssertTrue((bubble.gestureRecognizers ?? []).contains { $0 is UILongPressGestureRecognizer })
        screen.render(document(true))
        screen.render(["type": "View", "children": []])
        XCTAssertFalse(bubble.interactions.contains { $0 is UIContextMenuInteraction })
    }
}

@MainActor
final class NativeAccessibilityUnitTests: XCTestCase {
    func testAnnouncementsUseSpeechPriorityWithoutMovingFocus() throws {
        for polite in [true, false] {
            var delivered = 0
            CraftNativeActions.announce("Nachricht gesendet", polite: polite) { notification, argument in
                delivered += 1
                XCTAssertEqual(notification, .announcement)
                let spoken = argument as? NSAttributedString
                XCTAssertEqual(spoken?.string, "Nachricht gesendet")
                if #available(iOS 17.0, *) {
                    XCTAssertEqual(spoken?.attribute(.accessibilitySpeechAnnouncementPriority, at: 0, effectiveRange: nil) as? UIAccessibilityPriority,
                                   polite ? .low : .default)
                } else {
                    XCTAssertEqual(spoken?.attribute(.accessibilitySpeechQueueAnnouncement, at: 0, effectiveRange: nil) as? Bool, polite)
                }
            }
            XCTAssertEqual(delivered, 1)
        }
    }

    func testNativeAnnouncementNamespaceDispatchesAndValidatesArguments() async throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        defer { screen.viewDidDisappear(false) }
        XCTAssertTrue(CraftNativeActions.capabilities(config: CraftConfig()).contains("accessibility"))
        for (arguments, expected) in [("'Saved'", "ok"), ("'Gespeichert', {polite:false}", "ok"),
                                     ("''", "INVALID_ARGUMENT"), ("42", "INVALID_ARGUMENT"),
                                     ("'Saved', false", "INVALID_ARGUMENT"), ("'Saved', {polite:'yes'}", "INVALID_ARGUMENT"),
                                     ("'Saved', {polite:1}", "INVALID_ARGUMENT")] {
            screen.evaluateScript("""
                globalThis.__announcementAnswer = null;
                craft.accessibility.announce(\(arguments)).then(function() { __announcementAnswer = 'ok'; })
                    .catch(function(error) { __announcementAnswer = error.code; });
            """)
            for _ in 0..<100 {
                if screen.evaluateScript("__announcementAnswer !== null")?.toBool() == true { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            XCTAssertEqual(screen.evaluateScript("__announcementAnswer")?.toString(), expected)
        }
    }

    private func find(_ id: String, in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == id { return view }
        return view.subviews.compactMap { find(id, in: $0) }.first
    }

    func testModalContainmentTracksVisibilityAndNonModalMutations() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ visible: Bool, nonModal: Bool = false) -> [String: Any] {
            ["type": "View", "children": [
                ["type": "Button", "props": ["key": "behind"], "children": ["Background action"]],
                ["type": "Modal", "props": ["key": "modal", "visible": visible, "nonModal": nonModal,
                    "animationType": "none", "accessibilityLabel": "Dialog"], "children": [
                    ["type": "Button", "props": ["key": "inside"], "children": ["Dialog action"]],
                ]],
            ]]
        }
        screen.render(document(true))
        let modal = try XCTUnwrap(find("modal", in: screen.view))
        let inside = try XCTUnwrap(find("inside", in: modal))
        XCTAssertTrue(modal.accessibilityViewIsModal)
        XCTAssertFalse(modal.isAccessibilityElement, "Containment must not flatten interactive children")
        XCTAssertTrue(inside.isAccessibilityElement)
        for (visible, nonModal) in [(false, false), (true, true), (true, false)] {
            screen.render(document(visible, nonModal: nonModal))
            XCTAssertTrue(find("modal", in: screen.view) === modal)
            XCTAssertEqual(modal.accessibilityViewIsModal, visible && !nonModal)
        }
        screen.render(["type": "View", "children": []])
        XCTAssertFalse(modal.accessibilityViewIsModal, "Removing a retained modal must release containment")
    }

    func testNestedModalsRetainContainmentWithoutHidingTheirChildren() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ innerVisible: Bool) -> [String: Any] {
            ["type": "Modal", "props": ["key": "outer", "visible": true, "animationType": "none"], "children": [
                ["type": "Button", "props": ["key": "outer-action"], "children": ["Open"]],
                ["type": "Modal", "props": ["key": "inner", "visible": innerVisible, "animationType": "none"], "children": [
                    ["type": "Button", "props": ["key": "inner-action"], "children": ["Close"]],
                ]],
            ]]
        }
        screen.render(document(true))
        let outer = try XCTUnwrap(find("outer", in: screen.view))
        let inner = try XCTUnwrap(find("inner", in: screen.view))
        XCTAssertTrue(outer.accessibilityViewIsModal)
        XCTAssertTrue(inner.accessibilityViewIsModal)
        XCTAssertTrue(inner.superview === screen.view, "Nested overlays are promoted above the root content")
        XCTAssertTrue(try XCTUnwrap(find("inner-action", in: inner)).isAccessibilityElement)
        screen.render(document(false))
        XCTAssertTrue(outer.accessibilityViewIsModal)
        XCTAssertFalse(inner.accessibilityViewIsModal)
    }

    func testTextLanguageUpdatesAndClearsOnTheRetainedView() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        var retained: UIView?
        for language in ["de-DE", "en-GB", "", "   ", nil] as [String?] {
            var props: [String: Any] = ["key": "greeting"]
            if let language { props["accessibilityLanguage"] = language }
            screen.render(["type": "Text", "props": props, "children": ["Guten Morgen"]])
            let label = try XCTUnwrap(find("greeting", in: screen.view))
            if let retained { XCTAssertTrue(retained === label) }
            retained = label
            XCTAssertEqual(label.accessibilityLanguage, language?.trimmingCharacters(in: .whitespaces).isEmpty == false ? language : nil)
            XCTAssertTrue(label.isAccessibilityElement)
        }
    }
}

@MainActor
final class NativeHealthDiscardUnitTests: XCTestCase {
    func testDiscardCompletionReturnsToMainFromABackgroundCaller() async {
        let health = CraftHealth()
        let completed = expectation(description: "main-thread discard refusal")
        DispatchQueue.global().async {
            health.perform(method: "discardWorkout", args: []) { result in
                XCTAssertTrue(Thread.isMainThread)
                guard case .failure(let error) = result else {
                    XCTFail("missing workout must reject")
                    completed.fulfill()
                    return
                }
                XCTAssertEqual(error.code, "NO_WORKOUT")
                completed.fulfill()
            }
        }
        await fulfillment(of: [completed], timeout: 5)
    }

    func testNativeBundlesKeepDiscardWhenReplacingTheHealthNamespace() async {
        for appScript in [false, true] {
            var config = CraftConfig()
            config.enableHealthKit = true
            let screen = CraftNativeScreenController(config: config, isAppScript: appScript)
            screen.loadViewIfNeeded()
            defer { screen.viewDidDisappear(false) }
            for replacement in ["{endWorkout:function(){throw new Error('must not save')}}", "{discardWorkout:function(){return false}}", "null", "undefined"] {
                screen.evaluateScript("""
                    globalThis.__discardAnswer = null;
                    craft.health = \(replacement);
                    craft.health.discardWorkout().then(function(value) {
                        __discardAnswer = {value:value};
                    }).catch(function(error) { __discardAnswer = {code:error.code}; });
                """)
                for _ in 0..<100 {
                    if screen.evaluateScript("__discardAnswer !== null")?.toBool() == true { break }
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
                XCTAssertEqual(screen.evaluateScript("__discardAnswer && __discardAnswer.code")?.toString(), "NO_WORKOUT")
            }
        }
    }

    func testDiscardDispatchRejectsDisabledHealthAndMissingWorkout() async {
        for enabled in [false, true] {
            var config = CraftConfig()
            config.enableHealthKit = enabled
            let result: Result<Any, CraftNativeActionError> = await withCheckedContinuation { continuation in
                CraftNativeActions.perform(requestToken: UUID().uuidString, version: craftNativeCapabilityProtocolVersion,
                    module: "Health", method: "discardWorkout", args: [], config: config) {
                    XCTAssertTrue(Thread.isMainThread)
                    continuation.resume(returning: $0)
                }
            }
            guard case .failure(let error) = result else { return XCTFail("discard without a workout must not claim success") }
            XCTAssertEqual(error.code, enabled ? "NO_WORKOUT" : "CAPABILITY_DISABLED")
        }
    }

    func testRepeatedDiscardWithoutWorkoutDoesNotSaveOrInventAResult() {
        let health = CraftHealth()
        for _ in 0..<2 {
            var answered = false
            health.perform(method: "discardWorkout", args: []) { result in
                answered = true
                guard case .failure(let error) = result else { return XCTFail("missing workout must reject") }
                XCTAssertEqual(error.code, "NO_WORKOUT")
            }
            XCTAssertTrue(answered)
        }
    }
}

@MainActor
final class NativeSolidSwitchUnitTests: XCTestCase {
    private func control(_ view: UIView) -> UIControl? {
        if let value = view as? UIControl { return value }
        return view.subviews.compactMap { control($0) }.first
    }

    func testMainThreadSwitchEventsYieldAndRetainEachValueInOrder() throws {
        XCTAssertFalse(CraftNativeScriptThread.isBackground)
        for solid in [false, true] {
            let host = CraftNativeScreenController(config: CraftConfig())
            host.loadViewIfNeeded()
            defer { host.viewDidDisappear(false) }
            host.evaluateScript("""
                globalThis.__switchEvents = [];
                globalThis.__stxNativeCallback = function(json) {
                    const message = JSON.parse(json);
                    if (message.type === 'EVENT') __switchEvents.push(message.payload);
                };
            """)
            host.render(["id": "toggle", "type": "Switch", "props": ["ios_solid": solid, "value": false],
                         "events": ["onValueChange": "changed"]])
            let toggle = try XCTUnwrap(control(host.view))
            for value in [true, false, true] {
                if let native = toggle as? UISwitch { native.setOn(value, animated: false) }
                if let opaque = toggle as? CraftNativeSolidSwitch { opaque.setOn(value) }
                toggle.sendActions(for: .valueChanged)
                XCTAssertEqual(toggle.accessibilityValue, value ? "1" : "0",
                               "Native state must be readable before the queued script callback")
            }
            XCTAssertEqual(host.evaluateScript("__switchEvents.length")?.toInt32(), 0,
                           "Main-thread handlers must not execute inside the control action")
            let deadline = Date().addingTimeInterval(2)
            while host.evaluateScript("__switchEvents.length")?.toInt32() != 3, Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.005))
            }
            XCTAssertEqual(host.evaluateScript("__switchEvents.map(p => p.handlerName + ':' + p.nativeEvent.value).join('|')")?.toString(),
                           "changed:true|changed:false|changed:true",
                           "Deferred actions must capture each value rather than rereading the final state")
            XCTAssertTrue(control(host.view) === toggle)
        }
    }

    func testOptInIsStrictAndStyleChangesPreserveControlledValue() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        for flag: Any in [false, "true", NSNull()] {
            host.render(["id": "toggle", "type": "Switch", "props": ["ios_solid": flag, "value": true]])
            XCTAssertTrue(try XCTUnwrap(control(host.view)) is UISwitch)
        }
        host.render(["id": "toggle", "type": "Switch", "props": ["ios_solid": true, "value": true]])
        let solid = try XCTUnwrap(control(host.view) as? CraftNativeSolidSwitch)
        XCTAssertTrue(solid.isOn)
        _ = try host.applyMutation([
            "version": 1, "batchId": "style", "baseRevision": 0, "revision": 1,
            "operations": [["op": "updateNode", "id": "toggle", "patch": ["props": ["ios_solid": false]]]],
        ])
        let native = try XCTUnwrap(control(host.view) as? UISwitch)
        XCTAssertTrue(native.isOn)
        XCTAssertNil(native.thumbTintColor)
    }

    func testMutationsRetainSolidControlAndAccessibilityHonorsDisabledState() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        host.render(["id": "toggle", "type": "Switch", "props": ["ios_solid": true, "accessibilityLabel": "Consent"]])
        let solid = try XCTUnwrap(control(host.view) as? CraftNativeSolidSwitch)
        XCTAssertTrue(solid.accessibilityActivate())
        XCTAssertTrue(solid.isOn)
        XCTAssertEqual(solid.accessibilityValue, "1")
        var revision = 0
        func update(_ props: [String: Any]) throws {
            revision += 1
            _ = try host.applyMutation([
                "version": 1, "batchId": "update-\(revision)", "baseRevision": revision - 1, "revision": revision,
                "operations": [["op": "updateNode", "id": "toggle", "patch": ["props": props]]],
            ])
            XCTAssertTrue(control(host.view) === solid)
        }
        try update(["thumbColor": "#ffff00"])
        XCTAssertTrue(solid.isOn, "an uncontrolled reconciliation reset the tap")
        XCTAssertEqual(solid.thumbColor, .yellow)
        try update(["value": false, "checked": true, "disabled": true])
        XCTAssertFalse(solid.isOn, "value must precede checked")
        XCTAssertFalse(solid.accessibilityActivate())
        XCTAssertTrue(solid.accessibilityTraits.contains(.notEnabled))
        try update(["value": NSNull(), "checked": true, "disabled": false, "thumbColor": NSNull()])
        XCTAssertTrue(solid.isOn)
        XCTAssertNil(solid.thumbColor)
        XCTAssertTrue(solid.accessibilityTraits.contains(.selected))
        XCTAssertEqual(solid.accessibilityLabel, "Consent")
    }

    func testThumbIsOpaqueThroughoutDragAndCancellingRestoresStateInBothDirections() throws {
        let solid = CraftNativeSolidSwitch()
        solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
        solid.thumbColor = UIColor.white.withAlphaComponent(0.1)
        for direction: UISemanticContentAttribute in [.forceLeftToRight, .forceRightToLeft] {
            solid.semanticContentAttribute = direction
            for style: UIUserInterfaceStyle in [.light, .dark] {
                solid.overrideUserInterfaceStyle = style
                solid.setOn(false)
                let off = solid.thumbRect
                solid.setOn(true)
                let on = solid.thumbRect
                XCTAssertEqual(on.minX > off.minX, direction == .forceLeftToRight)
                for step in 0...10 {
                    solid.updateDrag(to: CGPoint(x: solid.bounds.width * CGFloat(step) / 10, y: solid.bounds.midY))
                    solid.layer.displayIfNeeded()
                    let image = UIGraphicsImageRenderer(size: solid.bounds.size).image { context in
                        solid.layer.render(in: context.cgContext)
                    }
                    let cg = try XCTUnwrap(image.cgImage)
                    var pixel = [UInt8](repeating: 0, count: 4)
                    try pixel.withUnsafeMutableBytes { bytes in
                        let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: 1,
                            bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                        let x = solid.thumbRect.midX * image.scale
                        let y = solid.thumbRect.midY * image.scale
                        context.draw(cg, in: CGRect(x: -x, y: -y, width: CGFloat(cg.width), height: CGFloat(cg.height)))
                    }
                    XCTAssertEqual(pixel, [255, 255, 255, 255], "thumb disappeared at drag step \(step)")
                    XCTAssertTrue(solid.layer.animationKeys()?.isEmpty ?? true)
                }
                solid.cancelTracking(with: nil)
                XCTAssertTrue(solid.isOn)
                XCTAssertEqual(solid.thumbRect, on)
                solid.updateDrag(to: CGPoint(x: solid.bounds.midX, y: solid.bounds.midY))
                solid.isEnabled = false
                XCTAssertEqual(solid.thumbRect, on, "disabling mid-drag must settle the committed value")
                solid.isEnabled = true
            }
        }
    }

    /// Logical state changes immediately while drawing remains opaque and travels.
    func testThumbTravelsToTheNewPositionRatherThanJumping() throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "asked for less motion")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 160))
        let solid = CraftNativeSolidSwitch()
        solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
        window.addSubview(solid)
        window.makeKeyAndVisible()
        defer { solid.removeFromSuperview(); window.isHidden = true }
        solid.setOn(false)
        let off = solid.thumbRect
        solid.setOn(true)
        XCTAssertGreaterThan(solid.thumbRect.minX, off.minX, "the reported position is the destination, at once")
        XCTAssertFalse(try thumbCovers(solid.thumbRect, of: solid), "the thumb arrived without travelling")
        // A display link draws the travel, so the run loop has to turn for it.
        // Comfortably past the spring's settling time, not exactly on it.
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid), "the thumb never arrived")
        XCTAssertTrue(solid.layer.animationKeys()?.isEmpty ?? true, "no implicit layer animation (#416)")
    }

    func testIdleThumbFollowsInitialAndChangedLayoutDirection() throws {
        let solid = CraftNativeSolidSwitch()
        solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
        for direction: UISemanticContentAttribute in [.forceRightToLeft, .forceLeftToRight, .forceRightToLeft] {
            solid.semanticContentAttribute = direction
            solid.setNeedsDisplay()
            XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid), "idle drawing must follow the logical RTL position")
        }
    }

    func testIneligibleControlsSettleWithoutAnimation() throws {
        // Disabled is not among them: a switch disabled while its change is
        // saved still shows the change (see the test below).
        for condition in ["hidden", "outsideWindow", "detached"] {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 160))
            let solid = CraftNativeSolidSwitch()
            solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
            window.addSubview(solid)
            window.makeKeyAndVisible()
            defer { solid.removeFromSuperview(); window.isHidden = true }
            if condition == "hidden" { solid.isHidden = true }
            if condition == "disabled" { solid.isEnabled = false }
            if condition == "outsideWindow" { solid.frame.origin.x = 400 }
            if condition == "detached" { solid.removeFromSuperview() }
            solid.setOn(true)
            // Make the layer renderable again without starting another value update.
            solid.isHidden = false
            solid.frame.origin = .zero
            XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid), "\(condition) controls must settle immediately")
        }
    }

    func testDisablingDuringTravelFinishesItAndDetachingSettlesAtOnce() throws {
        for detach in [false, true] {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 160))
            let solid = CraftNativeSolidSwitch()
            solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
            window.addSubview(solid)
            window.makeKeyAndVisible()
            defer { solid.removeFromSuperview(); window.isHidden = true }
            solid.setOn(true)
            if detach { solid.removeFromSuperview() } else { solid.isEnabled = false }
            XCTAssertTrue(solid.isOn)
            XCTAssertEqual(solid.accessibilityValue, "1")
            if detach {
                XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid), "teardown must finish the drawing without changing the value")
            } else {
                // Disabled while the change is saved: the thumb keeps going
                // and lands where the value is, rather than jumping there.
                if !UIAccessibility.isReduceMotionEnabled {
                    XCTAssertFalse(try thumbCovers(solid.thumbRect, of: solid), "disabling does not cut the travel short")
                }
                RunLoop.current.run(until: Date().addingTimeInterval(0.6))
                XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid), "a disabled switch finishes its travel at the committed value")
            }
        }
    }

    func testControlledUpdatesAndRapidReversalKeepDrawingAndEventsContinuous() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 160))
        let solid = CraftNativeSolidSwitch()
        solid.frame = CGRect(origin: .zero, size: solid.intrinsicContentSize)
        window.addSubview(solid)
        window.makeKeyAndVisible()
        defer { solid.removeFromSuperview(); window.isHidden = true }
        var changes = 0
        solid.addAction(UIAction { _ in changes += 1 }, for: .valueChanged)
        XCTAssertTrue(solid.accessibilityActivate())
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(solid.accessibilityValue, "1")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        func drawing() -> Data? {
            solid.layer.displayIfNeeded()
            return UIGraphicsImageRenderer(size: solid.bounds.size).image {
                solid.layer.render(in: $0.cgContext)
            }.pngData()
        }
        let before = drawing()
        solid.setOn(true)
        solid.semanticContentAttribute = .unspecified
        XCTAssertEqual(drawing(), before, "controlled acknowledgement must not move the thumb")
        XCTAssertEqual(changes, 1, "controlled acknowledgement must not emit another event")
        XCTAssertTrue(solid.accessibilityActivate())
        XCTAssertFalse(solid.isOn)
        XCTAssertEqual(solid.accessibilityValue, "0")
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertEqual(drawing(), before, "reversal must start from the current drawing")
        }
        XCTAssertEqual(changes, 2)
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        XCTAssertTrue(try thumbCovers(solid.thumbRect, of: solid))
        XCTAssertEqual(changes, 2, "animation completion must not emit another event")
    }

    /// Whether the opaque thumb is drawn over the centre of `rect`.
    private func thumbCovers(_ rect: CGRect, of solid: CraftNativeSolidSwitch) throws -> Bool {
        solid.layer.displayIfNeeded()
        let image = UIGraphicsImageRenderer(size: solid.bounds.size).image { context in
            solid.layer.render(in: context.cgContext)
        }
        let cg = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: CGRect(x: -rect.midX * image.scale, y: -rect.midY * image.scale,
                width: CGFloat(cg.width), height: CGFloat(cg.height)))
        }
        return pixel == [255, 255, 255, 255]
    }
}

@MainActor
final class NativeShortcutsUnitTests: XCTestCase {
    private var previous: [UIApplicationShortcutItem]?

    override func setUp() {
        super.setUp()
        previous = UIApplication.shared.shortcutItems
    }

    override func tearDown() {
        UIApplication.shared.shortcutItems = previous
        super.tearDown()
    }

    private func call(_ method: String, _ args: [Any] = []) async -> Result<Any, CraftNativeActionError> {
        await withCheckedContinuation { continuation in
            CraftNativeActions.perform(requestToken: UUID().uuidString, version: craftNativeCapabilityProtocolVersion,
                module: "Shortcuts", method: method, args: args, config: CraftConfig()) {
                continuation.resume(returning: $0)
            }
        }
    }

    func testRegistersReplacesAndClearsTheActualUIKitMenu() async throws {
        XCTAssertTrue(CraftNativeActions.capabilities(config: CraftConfig()).contains("shortcuts"))
        let items: [[String: Any]] = [
            ["type": "saved", "title": "Saved trails", "subtitle": "Your places", "iconName": "heart.fill",
             "userInfo": ["url": "craft-fixture://saved", "flags": [true, false], "meta": ["count": 2]]],
            ["type": "record", "title": "Record"],
        ]
        guard case .success(let result) = await call("set", [items]) else { return XCTFail("set failed") }
        XCTAssertEqual((result as? [String: Int])?["count"], 2)
        let menu = try XCTUnwrap(UIApplication.shared.shortcutItems)
        XCTAssertEqual(menu.map(\.type), ["saved", "record"])
        XCTAssertEqual(menu[0].localizedSubtitle, "Your places")
        XCTAssertNotNil(menu[0].icon)
        XCTAssertEqual(menu[0].userInfo?["url"] as? String, "craft-fixture://saved")
        XCTAssertEqual((menu[0].userInfo?["meta"] as? [String: Int])?["count"], 2)
        guard case .success = await call("set", [[items[1]]]) else { return XCTFail("replace failed") }
        XCTAssertEqual(UIApplication.shared.shortcutItems?.map(\.type), ["record"])
        guard case .success(let cleared) = await call("clear") else { return XCTFail("clear failed") }
        XCTAssertEqual(cleared as? Bool, true)
        XCTAssertTrue(UIApplication.shared.shortcutItems?.isEmpty ?? true)
        guard case .success(let empty) = await call("set", [[] as [[String: Any]]]) else { return XCTFail("empty set failed") }
        XCTAssertEqual((empty as? [String: Int])?["count"], 0)
        let four = (0..<4).map { ["type": "item-\($0)", "title": "Item \($0)"] }
        guard case .success = await call("set", [four]) else { return XCTFail("four items failed") }
        XCTAssertEqual(UIApplication.shared.shortcutItems?.count, 4)
    }

    func testInvalidListsRejectAtomicallyWithoutRemovingTheExistingMenu() async {
        let valid: [String: Any] = ["type": "saved", "title": "Saved"]
        _ = await call("set", [[valid]])
        let invalid: [[Any]] = [
            [], [NSNull()], ["not a list"], [[valid], "extra"],
            [[valid, valid]], [Array(repeating: valid, count: 5)],
            [[["type": " ", "title": "Name"]]], [[["type": "new", "title": "\n"]]],
            [[valid, ["type": "bad", "title": 7]]],
            [[["type": "bad", "title": "Bad", "subtitle": 7]]],
            [[["type": "bad", "title": "Bad", "iconName": NSNull()]]],
            [[["type": "bad", "title": "Bad", "userInfo": ["nested": [NSNull()]]]]],
        ]
        for args in invalid {
            guard case .failure(let error) = await call("set", args) else {
                XCTFail("accepted invalid arguments: \(args)"); continue
            }
            XCTAssertEqual(error.code, "INVALID_ARGUMENT")
            XCTAssertEqual(UIApplication.shared.shortcutItems?.map(\.type), ["saved"])
        }
        guard case .failure(let error) = await call("clear", [true]) else { return XCTFail("clear accepted arguments") }
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
        guard case .failure(let unknown) = await call("unknown") else { return XCTFail("accepted unknown method") }
        XCTAssertEqual(unknown.code, "UNSUPPORTED_METHOD")
        XCTAssertEqual(UIApplication.shared.shortcutItems?.map(\.type), ["saved"])
    }

    func testCancelledQueuedCallsCannotReplaceOrClearTheAppMenu() async {
        _ = await call("set", [[["type": "saved", "title": "Saved"]]])
        for method in ["set", "clear"] {
            let token = UUID().uuidString
            let response = expectation(description: "cancelled shortcut response")
            response.isInverted = true
            CraftNativeActions.perform(requestToken: token, version: craftNativeCapabilityProtocolVersion,
                module: "Shortcuts", method: method,
                args: method == "set" ? [[["type": "new", "title": "New"]]] : [], config: CraftConfig()) { _ in response.fulfill() }
            CraftNativeActions.cancel(requestToken: token)
            await fulfillment(of: [response], timeout: 0.1)
            XCTAssertEqual(UIApplication.shared.shortcutItems?.map(\.type), ["saved"])
        }
    }

    func testScreenAndAppScriptKeepNativeMethodsAfterAnOlderBundleReplacesTheNamespace() async throws {
        for appScript in [false, true] {
            let screen = CraftNativeScreenController(config: CraftConfig(), isAppScript: appScript)
            screen.loadViewIfNeeded()
            defer { screen.viewDidDisappear(false) }
            screen.evaluateScript("""
                globalThis.__shortcutAnswer = null;
                craft.shortcuts = { extra: 42, set: function() { throw new Error('browser fallback'); }, clear: function() { return false; } };
                craft.shortcuts.set([{type:'native',title:'Native'}]).then(function(result) {
                    return craft.shortcuts.clear().then(function(cleared) { __shortcutAnswer = {count:result.count, cleared:cleared, extra:craft.shortcuts.extra}; });
                }).catch(function(error) { __shortcutAnswer = {error:String(error)}; });
            """)
            for _ in 0..<100 {
                if screen.evaluateScript("__shortcutAnswer !== null")?.toBool() == true { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            let result = try XCTUnwrap(screen.evaluateScript("__shortcutAnswer")?.toDictionary())
            XCTAssertNil(result["error"])
            XCTAssertEqual(result["count"] as? Int, 1)
            XCTAssertEqual(result["cleared"] as? Bool, true)
            XCTAssertEqual(result["extra"] as? Int, 42)
            XCTAssertTrue(UIApplication.shared.shortcutItems?.isEmpty ?? true)
        }
    }

    func testScreenAndAppScriptRegisterAndClearAfterPartialOrNullNamespaceReplacement() async throws {
        for appScript in [false, true] {
            let screen = CraftNativeScreenController(config: CraftConfig(), isAppScript: appScript)
            screen.loadViewIfNeeded()
            defer { screen.viewDidDisappear(false) }
            for replacement in ["{extra:42}", "null", "undefined"] {
                screen.evaluateScript("""
                    globalThis.__shortcutAnswer = null;
                    craft.shortcuts = \(replacement);
                    craft.shortcuts.set([{type:'partial',title:'Partial'}]).then(function(result) {
                        __shortcutAnswer = {count:result.count, extra:craft.shortcuts.extra};
                    }).catch(function(error) { __shortcutAnswer = {error:String(error)}; });
                """)
                for _ in 0..<100 {
                    if screen.evaluateScript("__shortcutAnswer !== null")?.toBool() == true { break }
                    try await Task.sleep(nanoseconds: 20_000_000)
                }
                let result = try XCTUnwrap(screen.evaluateScript("__shortcutAnswer")?.toDictionary())
                XCTAssertNil(result["error"])
                XCTAssertEqual(result["count"] as? Int, 1)
                XCTAssertEqual(result["extra"] as? Int, 42)
                XCTAssertEqual(UIApplication.shared.shortcutItems?.map(\.type), ["partial"])
                screen.evaluateScript("""
                    globalThis.__shortcutCleared = null;
                    craft.shortcuts.clear().then(function(result) { __shortcutCleared = result; });
                """)
                for _ in 0..<100 {
                    if screen.evaluateScript("__shortcutCleared === true")?.toBool() == true { break }
                    try await Task.sleep(nanoseconds: 20_000_000)
                }
                XCTAssertTrue(screen.evaluateScript("__shortcutCleared === true")?.toBool() == true)
                XCTAssertTrue(UIApplication.shared.shortcutItems?.isEmpty ?? true)
            }
        }
    }

    func testColdAndWarmShortcutTapsReachTheAppHandlerExactlyOnce() {
        let events = CraftEventManager()
        events.configure(appScript: true, page: false)
        let cold = UIApplicationShortcutItem(type: "saved", localizedTitle: "Saved")
        events.handleShortcut(cold)
        // A WebView becoming ready must not steal an app-script event.
        events.setReady()
        var received: [(String, String?)] = []
        events.appScriptReady { name, detail in received.append((name, detail["type"] as? String)) }
        XCTAssertEqual(received.map(\.0), ["craftShortcut"])
        XCTAssertEqual(received.map(\.1), ["saved"])
        events.handleShortcut(UIApplicationShortcutItem(type: "record", localizedTitle: "Record"))
        events.setReady()
        events.appScriptReady { name, detail in received.append((name, detail["type"] as? String)) }
        XCTAssertEqual(received.map(\.0), ["craftShortcut", "craftShortcut"])
        XCTAssertEqual(received.map(\.1), ["saved", "record"])
    }
}

private final class UnitLocationManager: CLLocationManager {
    var state: CLAuthorizationStatus = .notDetermined
    var whenInUseRequests = 0
    var alwaysRequests = 0
    var fixRequests = 0
    var onAuthorizationRequest: (() -> Void)?
    override var authorizationStatus: CLAuthorizationStatus { state }
    override func requestWhenInUseAuthorization() { whenInUseRequests += 1; onAuthorizationRequest?() }
    override func requestAlwaysAuthorization() { alwaysRequests += 1; onAuthorizationRequest?() }
    override func requestLocation() { fixRequests += 1 }
}

@MainActor
final class NativeLoadingVisibilityTests: XCTestCase {
    private func skeleton(in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == "skeleton" { return view }
        return view.subviews.compactMap { skeleton(in: $0) }.first
    }

    func testPulseFollowsPreparedAndRetainedScreenVisibility() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        // The shell reports a prepared tab hidden before its script mounts.
        controller.screenVisibilityChanged(false)
        controller.loadViewIfNeeded()
        defer { controller.viewDidDisappear(false) }
        func render(_ pulse: Any = true, hidden: Bool = false) {
            controller.render(["id": "skeleton", "type": "View", "props": ["testID": "skeleton", "pulse": pulse],
                               "style": ["width": 100, "height": 40, "display": hidden ? "none" : "flex"]])
        }
        render()
        let card = try XCTUnwrap(skeleton(in: controller.view))
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "a prepared tab must not start its skeleton")
        for _ in 0..<3 {
            controller.screenVisibilityChanged(true)
            XCTAssertEqual(card.layer.animation(forKey: "craft.pulse") != nil, !UIAccessibility.isReduceMotionEnabled)
            controller.screenVisibilityChanged(false)
            XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "a retained hidden tab must release its pulse")
            render("true")
            XCTAssertTrue(card === skeleton(in: controller.view))
            XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "a hidden tab's render must not restart its pulse")
        }
        controller.screenVisibilityChanged(true)
        render(false)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"))
        controller.screenVisibilityChanged(false)
        controller.screenVisibilityChanged(true)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "focus must not restore a pulse the script removed")
        render(true, hidden: true)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "display:none must not pulse")
        render()
        XCTAssertEqual(card.layer.animation(forKey: "craft.pulse") != nil, !UIAccessibility.isReduceMotionEnabled)
        controller.render(["id": "replacement", "type": "Text", "children": ["Loaded"]])
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "a removed view must release its pulse even if retained elsewhere")
    }

    func testPulseRespondsToMotionPolicyWithoutReconciliation() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        defer { controller.viewDidDisappear(false) }
        controller.render(["id": "skeleton", "type": "View", "props": ["testID": "skeleton", "pulse": true]])
        let card = try XCTUnwrap(skeleton(in: controller.view))
        controller.screenVisibilityChanged(true)
        controller.refreshPulseAnimations(reduceMotion: true)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"))
        controller.refreshPulseAnimations(reduceMotion: false)
        XCTAssertNotNil(card.layer.animation(forKey: "craft.pulse"))
        controller.screenVisibilityChanged(false)
        controller.refreshPulseAnimations(reduceMotion: false)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"), "motion settings must not animate a hidden tab")
        controller.screenVisibilityChanged(true)
        controller.refreshPulseAnimations(reduceMotion: true)
        XCTAssertNil(card.layer.animation(forKey: "craft.pulse"))
    }
}

@MainActor
final class NativeRenderUnitTests: XCTestCase {
    func testFrameTraceCreatesFreshCacheAndRetainsEarlierLinesWhenReopened() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? manager.removeItem(at: root) }
        let caches = root.appendingPathComponent("Library/Caches")
        XCTAssertFalse(manager.fileExists(atPath: caches.path))
        let first = try CraftFramePacingLog.open(in: caches)
        try first.write(contentsOf: Data("first\n".utf8))
        try first.close()
        let second = try CraftFramePacingLog.open(in: caches)
        try second.write(contentsOf: Data("second\n".utf8))
        try second.close()
        XCTAssertEqual(try String(contentsOf: caches.appendingPathComponent("craft-frame-pacing.log"), encoding: .utf8), "first\nsecond\n")
        let blocked = root.appendingPathComponent("blocked")
        try Data("keep".utf8).write(to: blocked)
        XCTAssertThrowsError(try CraftFramePacingLog.open(in: blocked))
        XCTAssertEqual(try String(contentsOf: blocked, encoding: .utf8), "keep")
    }

    func testPresenterRectRejectsBooleanCoordinatesAndNonFiniteNumbers() {
        XCTAssertNil(CraftPresenter.rect(["x": true, "y": 20, "width": 30, "height": 40]))
        XCTAssertNil(CraftPresenter.rect(["x": 10, "y": false, "width": 30, "height": 40]))
        XCTAssertNil(CraftPresenter.rect(["x": Double.nan, "y": 20, "width": 30, "height": 40]))
        XCTAssertEqual(CraftPresenter.rect(["x": 10, "y": 20, "width": 30, "height": 40]), CGRect(x: 10, y: 20, width: 30, height: 40))
        XCTAssertEqual(CraftPresenter.rect(["x": 10, "y": 20, "width": true, "height": false]), CGRect(x: 10, y: 20, width: 0, height: 0))
    }

    func testOneShotLocationWaitsForPermissionBeforeStartingItsFixAndTimeout() throws {
        var config = CraftConfig()
        config.enableGeolocation = true
        config.enableBackgroundLocation = true
        let manager = UnitLocationManager()
        let coordinator = CraftWebView.Coordinator(config: config, locationManager: manager)
        let previous = CraftSwiftShim.coordinator
        CraftSwiftShim.coordinator = coordinator
        defer { CraftSwiftShim.coordinator = previous }
        let permission = expectation(description: "foreground location permission requested")
        manager.onAuthorizationRequest = { permission.fulfill() }
        let completed = expectation(description: "authorized native fix delivered")
        var answer: Result<Any, CraftNativeActionError>?
        CraftWebServices.perform(action: "getCurrentPosition", body: ["timeout": 20]) { result in
            answer = result
            completed.fulfill()
        }
        wait(for: [permission], timeout: 2)
        XCTAssertEqual(manager.whenInUseRequests, 1)
        XCTAssertEqual(manager.alwaysRequests, 0, "One foreground fix does not ask for background access")
        XCTAssertEqual(manager.fixRequests, 0)
        coordinator.locationManager(manager, didFailWithError: NSError(domain: kCLErrorDomain, code: CLError.Code.denied.rawValue))
        let deciding = expectation(description: "person is still reading the permission sheet")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { deciding.fulfill() }
        wait(for: [deciding], timeout: 2)
        XCTAssertNil(answer, "The acquisition timeout excludes time spent deciding permission")
        manager.state = .authorizedWhenInUse
        coordinator.locationManagerDidChangeAuthorization(manager)
        XCTAssertEqual(manager.fixRequests, 1)
        coordinator.locationManagerDidChangeAuthorization(manager)
        XCTAssertEqual(manager.fixRequests, 1, "Repeated authorization notifications do not restart acquisition")
        coordinator.locationManager(manager, didUpdateLocations: [CLLocation(latitude: 34, longitude: -118)])
        wait(for: [completed], timeout: 2)
        guard case .success(let value)? = answer else { return XCTFail("Expected an authorized native fix") }
        XCTAssertEqual((value as? [String: Any])?["latitude"] as? Double, 34)
    }

    func testOneShotLocationRejectsDeniedPermissionWithoutRequestingAFix() {
        for status in [CLAuthorizationStatus.denied, .restricted] {
            var config = CraftConfig()
            config.enableGeolocation = true
            let manager = UnitLocationManager()
            manager.state = status
            let coordinator = CraftWebView.Coordinator(config: config, locationManager: manager)
            let previous = CraftSwiftShim.coordinator
            CraftSwiftShim.coordinator = coordinator
            let completed = expectation(description: "denied native request settled")
            CraftWebServices.perform(action: "getCurrentPosition", body: [:]) { result in
                guard case .failure(let error) = result else { completed.fulfill(); return XCTFail("Denied permission returned a fix") }
                XCTAssertEqual(error.code, "PERMISSION_DENIED")
                completed.fulfill()
            }
            wait(for: [completed], timeout: 2)
            XCTAssertEqual(manager.fixRequests, 0)
            XCTAssertEqual(manager.whenInUseRequests, 0)
            CraftSwiftShim.coordinator = previous
        }
    }

    func testOneShotLocationRejectsWhenPermissionPromptIsDeclined() {
        var config = CraftConfig()
        config.enableGeolocation = true
        let manager = UnitLocationManager()
        let coordinator = CraftWebView.Coordinator(config: config, locationManager: manager)
        let previous = CraftSwiftShim.coordinator
        CraftSwiftShim.coordinator = coordinator
        defer { CraftSwiftShim.coordinator = previous }
        let permission = expectation(description: "foreground permission requested")
        manager.onAuthorizationRequest = { permission.fulfill() }
        let completed = expectation(description: "declined native request settled")
        CraftWebServices.perform(action: "getCurrentPosition", body: [:]) { result in
            guard case .failure(let error) = result else { completed.fulfill(); return XCTFail("Declined permission returned a fix") }
            XCTAssertEqual(error.code, "PERMISSION_DENIED")
            completed.fulfill()
        }
        wait(for: [permission], timeout: 2)
        manager.state = .denied
        coordinator.locationManagerDidChangeAuthorization(manager)
        wait(for: [completed], timeout: 2)
        XCTAssertEqual(manager.fixRequests, 0)
    }

    func testPanProgressDoesNotInvalidateTheWholeChrome() {
        let chrome = CraftChrome.shared
        let tabs = chrome.tabs
        let selected = chrome.selected
        defer {
            chrome.cancelTabSwipe()
            chrome.tabs = tabs
            chrome.selected = selected
        }
        chrome.tabs = [CraftChrome.Tab(id: "/today", title: "Today", symbol: "house", badge: nil), CraftChrome.Tab(id: "/health", title: "Health", symbol: "heart", badge: nil)]
        chrome.selected = "/today"
        chrome.beginTabSwipe(to: "/health", from: "/today")
        var chromeChanges = 0
        var indicatorChanges = 0
        let chromeSubscription = chrome.objectWillChange.sink { chromeChanges += 1 }
        let indicatorSubscription = chrome.tabSwipeProgress.objectWillChange.sink { indicatorChanges += 1 }
        defer { chromeSubscription.cancel(); indicatorSubscription.cancel() }
        for frame in 1...120 { chrome.updateTabSwipe(progress: CGFloat(frame) / 120) }
        XCTAssertEqual(chromeChanges, 0, "tracking must leave tab content, material and splash alone")
        XCTAssertEqual(indicatorChanges, 120)
        XCTAssertEqual(chrome.tabSwipePosition, 1)
        chrome.updateTabSwipe(progress: 1)
        XCTAssertEqual(indicatorChanges, 120, "equal pan positions do not redraw")
        chrome.cancelTabSwipe()
        XCTAssertNil(chrome.tabSwipePosition)
        XCTAssertEqual(chrome.selected, "/today")
    }

    func testTabSelectionCornerRadiusIsOptionalAndValidated() {
        let chrome = CraftChrome.shared
        let tabs = chrome.tabs
        let selected = chrome.selected
        defer {
            chrome.handle(["type": "tabBar", "tabs": []])
            chrome.tabs = tabs
            chrome.selected = selected
        }

        let payload: [String: Any] = [
            "type": "tabBar",
            "tabs": [["id": "/today", "title": "Today", "symbol": "house"]],
            "selection": ["cornerRadius": 6.0],
        ]
        chrome.handle(payload)
        XCTAssertEqual(chrome.tabSelectionCornerRadius, 6)

        chrome.handle(["type": "tabBar", "tabs": payload["tabs"] as Any])
        XCTAssertNil(chrome.tabSelectionCornerRadius, "omitting selection keeps the default capsule")

        chrome.handle([
            "type": "tabBar",
            "tabs": payload["tabs"] as Any,
            "selection": ["cornerRadius": -1.0],
        ])
        XCTAssertNil(chrome.tabSelectionCornerRadius, "negative radii are ignored")
    }

    func testLiveTabReadingPublishesOnceAndEqualReadingsDoNotRedrawChrome() {
        let chrome = CraftChrome.shared
        let previous = chrome.tabs
        defer { chrome.tabs = previous }
        chrome.tabs = [CraftChrome.Tab(id: "/health", title: "Health", symbol: "heart", badge: nil)]
        var publications = 0
        let subscription = chrome.objectWillChange.sink { publications += 1 }
        defer { subscription.cancel() }
        let reading: [String: Any] = ["id": "/health", "title": "123 bpm", "iconText": NSNull(), "iconTint": "#ff3b30", "iconPulse": true, "accessibilityLabel": "Health, 123 bpm"]
        chrome.updateTab(reading)
        XCTAssertEqual(publications, 1, "all fields of one reading are committed together")
        for _ in 0..<120 { chrome.updateTab(reading) }
        XCTAssertEqual(publications, 1, "repeated readings must not invalidate SwiftUI during scrolling")
        chrome.updateTab(["id": "/health", "title": NSNull(), "iconTint": NSNull(), "iconPulse": false, "accessibilityLabel": NSNull()])
        XCTAssertEqual(publications, 2)
        XCTAssertEqual(chrome.tabs[0].displayTitle, "Health")
        XCTAssertFalse(chrome.tabs[0].iconPulse)
    }

    func testConfiguredHomeShortcutUsesTheNativeAppDestination() throws {
        let shortcut = try XCTUnwrap(UIApplication.shared.shortcutItems?.first { $0.type == "saved" })
        XCTAssertEqual(shortcut.localizedTitle, "Saved trails")
        XCTAssertEqual(shortcut.userInfo?["url"] as? String, "craft-fixture://saved")
    }

    func testCelebrationStopsWhenARetainedNativeScreenLosesFocus() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        controller.loadViewIfNeeded()
        controller.render(["id": "root-node", "type": "View", "children": [["id": "card-node", "type": "View", "props": ["key": "celebrating-card", "celebration": ["replay": 0]], "style": ["width": 320, "height": 240]]]])
        window.isHidden = false
        defer { window.isHidden = true }
        controller.view.layoutIfNeeded()
        let card = try XCTUnwrap(find(UIView.self, key: "celebrating-card", below: controller.view))
        card.layoutIfNeeded()
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertNotNil(card.layer.animation(forKey: "craft.celebration.entrance"))
        }
        controller.screenVisibilityChanged(false)
        XCTAssertNil(card.layer.animation(forKey: "craft.celebration.entrance"))
        XCTAssertFalse(window.layer.sublayers?.contains { $0.name == "craft.celebration.confetti" } == true)
        controller.screenVisibilityChanged(true)
        card.layoutIfNeeded()
        XCTAssertNil(card.layer.animation(forKey: "craft.celebration.entrance"), "returning to a tab must not replay")
        _ = try controller.applyMutation(batch(1, [
            ["op": "updateNode", "id": "card-node", "patch": ["props": ["celebration": ["replay": 1]]]],
        ]))
        card.layoutIfNeeded()
        XCTAssertTrue(card === find(UIView.self, key: "celebrating-card", below: controller.view), "replay retains the card")
        let confetti = window.layer.sublayers?.first { $0.name == "craft.celebration.confetti" }
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertNotNil(card.layer.animation(forKey: "craft.celebration.entrance"), "a native prop update starts the next reveal")
            XCTAssertNotNil(confetti)
        }
        _ = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "card-node", "patch": ["props": ["celebration": ["replay": 1]]]],
        ]))
        card.layoutIfNeeded()
        XCTAssertTrue(confetti === window.layer.sublayers?.first { $0.name == "craft.celebration.confetti" }, "an unchanged replay prop keeps the current run")
        controller.screenVisibilityChanged(false)
        XCTAssertFalse(window.layer.sublayers?.contains { $0.name == "craft.celebration.confetti" } == true)
    }

    func testCelebrationRequiresAnExplicitFiniteReplay() {
        XCTAssertNil(CraftNativeCelebrationSpec(nil))
        XCTAssertNil(CraftNativeCelebrationSpec(["replay": true]))
        XCTAssertNil(CraftNativeCelebrationSpec(["replay": -1]))
        XCTAssertNil(CraftNativeCelebrationSpec(["replay": Double.infinity]))
        XCTAssertEqual(CraftNativeCelebrationSpec(["replay": 0])?.enabled, true)
        XCTAssertEqual(CraftNativeCelebrationSpec(["replay": 0, "enabled": false])?.enabled, false)
    }

    func testCelebrationReplaysOnlyOnRequestAndCleansUpForReducedMotionAndBackground() async throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIViewController()
        window.isHidden = false
        defer { window.isHidden = true }
        let card = UIView(frame: CGRect(x: 24, y: 180, width: 342, height: 280))
        window.rootViewController?.view.addSubview(card)
        let celebration = CraftNativeCelebration(view: card)
        celebration.configure(["replay": 0])
        celebration.layout(reduceMotion: false)
        XCTAssertEqual(celebration.starts, 1)
        XCTAssertTrue(celebration.isRunning)
        XCTAssertNotNil(card.layer.animation(forKey: "craft.celebration.entrance"))
        XCTAssertTrue(window.layer.sublayers?.contains { $0.name == "craft.celebration.confetti" && $0.sublayers?.count == 52 } == true)
        celebration.configure(["replay": 0])
        celebration.layout(reduceMotion: false)
        XCTAssertEqual(celebration.starts, 1, "unrelated reconciliation must not replay")
        celebration.stop()
        XCTAssertFalse(celebration.isRunning)
        XCTAssertNil(card.layer.animation(forKey: "craft.celebration.entrance"))
        XCTAssertFalse(window.layer.sublayers?.contains { $0.name == "craft.celebration.confetti" } == true)
        celebration.configure(["replay": 1])
        celebration.layout(reduceMotion: true)
        XCTAssertEqual(celebration.starts, 1, "Reduce Motion displays the full card without effects")
        celebration.layout(reduceMotion: false)
        XCTAssertEqual(celebration.starts, 1, "changing the preference must not replay a consumed request")
        celebration.configure(["replay": 2])
        celebration.layout(reduceMotion: false)
        XCTAssertEqual(celebration.starts, 2)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertFalse(celebration.isRunning)
        celebration.configure(["replay": 3, "enabled": false])
        celebration.layout(reduceMotion: false)
        XCTAssertEqual(celebration.starts, 2)
        celebration.configure(["replay": 4])
        celebration.layout(reduceMotion: false)
        XCTAssertTrue(celebration.isRunning)
        try await Task.sleep(nanoseconds: 3_200_000_000)
        XCTAssertFalse(celebration.isRunning, "all decoration is removed after the finite reveal")
    }

    func testALiveReadingFillsTheTabIconSelectedOrNotAndGivesItBack() throws {
        let chrome = CraftChrome.shared
        let previous = chrome.tabs
        let selected = chrome.selected
        defer { chrome.tabs = previous; chrome.selected = selected }
        chrome.tabs = [CraftChrome.Tab(id: "/health", title: "Health", symbol: "heart", badge: nil)]
        chrome.selected = "/m"
        // A strap's reading: a red, filled, pulsing heart with the bpm, open or not.
        chrome.updateTab(["id": "/health", "symbol": "heart.fill", "title": "145 bpm", "iconTint": "#ff3b30", "iconPulse": true])
        for open in [false, true] {
            let look = chrome.tabs[0].iconAppearance(selected: open, motionAllowed: true)
            XCTAssertEqual(look.symbol, "heart.fill")
            XCTAssertEqual(look.tint, "#ff3b30")
            XCTAssertTrue(look.pulse)
        }
        XCTAssertEqual(chrome.tabs[0].displayTitle, "145 bpm")
        // The reading goes: the configured heart, plain, open or not.
        chrome.updateTab(["id": "/health", "symbol": NSNull(), "title": NSNull(), "iconTint": NSNull(), "iconPulse": false])
        for open in [false, true] {
            let look = chrome.tabs[0].iconAppearance(selected: open, motionAllowed: true)
            XCTAssertEqual(look.symbol, "heart")
            XCTAssertNil(look.tint)
            XCTAssertFalse(look.pulse)
        }
        XCTAssertEqual(chrome.tabs[0].displayTitle, "Health")
    }

    func testSelectedTabIconPolicySurvivesLiveCaptionCleanupAndResetsExplicitly() throws {
        let configured = try JSONDecoder().decode(CraftConfig.Tab.self, from: Data(##"{"id":"/health","title":"Health","symbol":"heart","selectedSymbol":"heart.fill","selectedIconTint":"#ff3b30","selectedIconPulse":false}"##.utf8))
        XCTAssertEqual(configured.selectedSymbol, "heart.fill")
        XCTAssertEqual(configured.selectedIconTint, "#ff3b30")
        XCTAssertEqual(configured.selectedIconPulse, false)
        let chrome = CraftChrome.shared
        let previous = chrome.tabs
        let selected = chrome.selected
        defer { chrome.tabs = previous; chrome.selected = selected }
        chrome.tabs = [CraftChrome.Tab(id: "/health", title: "Health", symbol: "heart", badge: "2")]
        chrome.selected = "/health"
        chrome.updateTab(["id": "/health", "selectedSymbol": "heart.fill", "selectedIconTint": "#ff3b30", "selectedIconPulse": true])
        var active = chrome.tabs[0].iconAppearance(selected: chrome.selected == "/health", motionAllowed: true)
        XCTAssertEqual(active.symbol, "heart.fill")
        XCTAssertEqual(active.tint, "#ff3b30")
        XCTAssertTrue(active.pulse, "selection must work without a heart-rate sensor")
        let inactive = chrome.tabs[0].iconAppearance(selected: false, motionAllowed: true)
        XCTAssertEqual(inactive.symbol, "heart")
        XCTAssertNil(inactive.tint)
        XCTAssertFalse(inactive.pulse)
        XCTAssertFalse(chrome.tabs[0].iconAppearance(selected: true, motionAllowed: false).pulse, "Reduce Motion, hidden bars and inactive scenes stop animation")
        chrome.updateTab(["id": "/health", "selectedSymbol": " \n "])
        XCTAssertNil(chrome.tabs[0].selectedSymbol, "blank overrides restore the base symbol on both platforms")
        chrome.updateTab(["id": "/health", "selectedSymbol": " heart.fill "])
        XCTAssertEqual(chrome.tabs[0].selectedSymbol, "heart.fill")
        chrome.updateTab(["id": "/health", "title": "145 bpm", "iconTint": "#ff3b30", "iconPulse": true])
        chrome.updateTab(["id": "/health", "title": NSNull(), "iconTint": NSNull(), "iconPulse": false])
        active = chrome.tabs[0].iconAppearance(selected: true, motionAllowed: true)
        XCTAssertEqual(active.symbol, "heart.fill")
        XCTAssertTrue(active.pulse, "stale live-reading cleanup must preserve selected styling")
        XCTAssertEqual(chrome.tabs[0].displayTitle, "Health")
        XCTAssertEqual(chrome.tabs[0].badge, "2")
        XCTAssertEqual(chrome.selected, "/health")
        chrome.updateTab(["id": "/health", "iconPulse": true, "selectedIconPulse": false])
        XCTAssertFalse(chrome.tabs[0].iconAppearance(selected: true, motionAllowed: true).pulse, "false overrides the legacy pulse")
        chrome.updateTab(["id": "/health", "selectedSymbol": NSNull(), "selectedIconTint": "invalid", "selectedIconPulse": NSNull()])
        active = chrome.tabs[0].iconAppearance(selected: true, motionAllowed: true)
        XCTAssertEqual(active.symbol, "heart")
        XCTAssertNil(active.tint)
        XCTAssertTrue(active.pulse, "null restores the legacy pulse")
    }

    func testTabUpdatesKeepTheIconAndSelectionWhileChangingItsLiveCaption() {
        let chrome = CraftChrome.shared
        let previous = chrome.tabs
        let selected = chrome.selected
        defer { chrome.tabs = previous; chrome.selected = selected }
        chrome.tabs = [CraftChrome.Tab(id: "/health", title: "Health", symbol: "heart", badge: "2")]
        chrome.selected = "/other"
        chrome.updateTab(["id": "/health", "title": "123 bpm", "iconText": NSNull(), "iconTint": "#ff3b30", "iconPulse": true, "accessibilityLabel": "Health, live heart rate, 123 bpm"])
        XCTAssertEqual(chrome.tabs[0].displayTitle, "123 bpm")
        XCTAssertEqual(chrome.tabs[0].symbol, "heart")
        XCTAssertNil(chrome.tabs[0].iconText)
        XCTAssertEqual(chrome.tabs[0].iconTint, "#ff3b30")
        XCTAssertTrue(chrome.tabs[0].iconPulse)
        XCTAssertEqual(chrome.tabs[0].badge, "2")
        XCTAssertEqual(chrome.selected, "/other")
        chrome.updateTab(["id": "/health", "title": NSNull(), "iconTint": NSNull(), "iconPulse": false, "accessibilityLabel": NSNull()])
        XCTAssertEqual(chrome.tabs[0].displayTitle, "Health")
        XCTAssertNil(chrome.tabs[0].iconTint)
        XCTAssertNil(chrome.tabs[0].accessibilityLabel)
        XCTAssertFalse(chrome.tabs[0].iconPulse)
        chrome.updateTab(["id": "/missing", "title": "Ignored", "iconPulse": true])
        XCTAssertEqual(chrome.tabs[0].displayTitle, "Health")
    }

    func testInitialLinkWaitsForLaunchIntentInsteadOfScreenReadiness() {
        let launch = CraftInitialLinkState()
        var answers: [URL?] = []
        launch.resolve { answers.append($0) }
        XCTAssertTrue(answers.isEmpty)
        let url = URL(string: "https://hq.training/diego-ruiz")!
        launch.receive(url)
        XCTAssertEqual(answers, [url])
        launch.resolve { answers.append($0) }
        XCTAssertEqual(answers, [url, url])
        launch.receive(URL(string: "https://hq.training/pawel")!)
        XCTAssertEqual(launch.url, url)
    }

    func testActivationWithoutALaunchLinkDoesNotClaimTheFirstWarmLink() {
        let launch = CraftInitialLinkState()
        var answers: [URL?] = []
        launch.resolve { answers.append($0) }
        launch.settle()
        launch.receive(URL(string: "https://hq.training/pawel")!)
        launch.resolve { answers.append($0) }
        XCTAssertTrue(launch.settled)
        XCTAssertNil(launch.url)
        XCTAssertEqual(answers.count, 2)
        XCTAssertTrue(answers.allSatisfy { $0 == nil })
    }

    private func capability(
        _ module: String,
        _ method: String,
        _ args: [Any] = [],
        config: CraftConfig = CraftConfig()
    ) async -> Result<Any, CraftNativeActionError> {
        await withCheckedContinuation { continuation in
            CraftNativeActions.perform(
                requestToken: UUID().uuidString,
                version: craftNativeCapabilityProtocolVersion,
                module: module,
                method: method,
                args: args,
                config: config
            ) { continuation.resume(returning: $0) }
        }
    }

    private func assertInvalidFetch(_ options: [String: Any], line: UInt = #line) async {
        guard case .failure(let error) = await capability("Network", "fetch", [options]) else {
            return XCTFail("malformed fetch options unexpectedly succeeded", file: #filePath, line: line)
        }
        XCTAssertEqual(error.code, "INVALID_ARGUMENT", file: #filePath, line: line)
    }

    private func batch(
        _ revision: Int,
        _ operations: [[String: Any]],
        version: Int = 1,
        baseRevision: Int? = nil
    ) -> [String: Any] {
        [
            "version": version,
            "batchId": "batch-\(revision)",
            "baseRevision": baseRevision ?? revision - 1,
            "revision": revision,
            "operations": operations,
        ]
    }

    private func node(_ type: String, key: String, text: String? = nil, style: [String: Any] = [:]) -> [String: Any] {
        var result: [String: Any] = ["type": type, "props": ["key": key], "style": style]
        if let text = text { result["children"] = [text] }
        return result
    }

    private func document(_ children: [[String: Any]]) -> [String: Any] {
        ["type": "View", "children": children]
    }

    private func find<T: UIView>(_ type: T.Type, key: String, below view: UIView) -> T? {
        if let match = view as? T, match.accessibilityIdentifier == key { return match }
        for child in view.subviews {
            if let match = find(type, key: key, below: child) { return match }
        }
        return nil
    }

    func testKeyedViewsKeepIdentityAcrossUpdatesAndMoves() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            node("Text", key: "count", text: "Count: 0"),
            node("Button", key: "increment", text: "Increment"),
            node("TextInput", key: "name-input", style: ["width": 140]),
            node("Text", key: "name", text: "Hello"),
        ]))

        let field = try XCTUnwrap(find(UITextField.self, key: "name-input", below: controller.view))
        let count = try XCTUnwrap(find(UILabel.self, key: "count", below: controller.view))
        let button = try XCTUnwrap(find(UIButton.self, key: "increment", below: controller.view))
        field.text = "Ada"
        let caret = try XCTUnwrap(field.position(from: field.beginningOfDocument, offset: 2))
        field.selectedTextRange = field.textRange(from: caret, to: caret)

        controller.render(document([
            node("Text", key: "count", text: "Count: 1"),
            node("Button", key: "increment", text: "Again"),
            node("TextInput", key: "name-input", style: ["width": 180]),
            node("Text", key: "name", text: "Hello Ada"),
        ]))
        XCTAssertTrue(field === find(UITextField.self, key: "name-input", below: controller.view))
        XCTAssertTrue(count === find(UILabel.self, key: "count", below: controller.view))
        XCTAssertTrue(button === find(UIButton.self, key: "increment", below: controller.view))
        XCTAssertEqual(field.text, "Ada")
        let selection = try XCTUnwrap(field.selectedTextRange)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: selection.start), 2)
        XCTAssertEqual(count.text, "Count: 1")
        XCTAssertEqual(button.title(for: .normal), "Again")
        XCTAssertEqual(field.constraints.first(where: { $0.firstAttribute == .width && $0.isActive })?.constant, 180)

        controller.render(document([
            node("TextInput", key: "name-input"),
            node("Text", key: "count", text: "Count: 2"),
            node("Button", key: "increment", text: "Again"),
        ]))
        XCTAssertTrue(field === find(UITextField.self, key: "name-input", below: controller.view))
        let root = try XCTUnwrap(find(UIStackView.self, key: "root", below: controller.view))
        XCTAssertTrue(root.arrangedSubviews.first === field)
        XCTAssertFalse(field.constraints.contains(where: { $0.firstAttribute == .width && $0.isActive }))

        controller.render(document([node("Text", key: "name-input", text: "Replaced")]))
        XCTAssertNil(field.superview)
        XCTAssertNotNil(find(UILabel.self, key: "name-input", below: controller.view))
    }

    func testImportedDescendantsKeepIdentityThroughTargetedUpdatesAndRenders() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        // These legacy children have selectors but no protocol IDs. Import
        // assigns IDs once; drawing must use those IDs from the first frame.
        let root: [String: Any] = ["id": "screen", "type": "View", "children": [
            ["type": "TextInput", "props": ["testID": "draft"], "style": ["height": 44]],
            ["type": "Button", "props": ["testID": "save"], "style": ["height": 44],
             "events": ["onPress": "saved"], "children": ["Save"]],
            ["type": "ScrollView", "props": ["testID": "rows"], "style": ["height": 80],
             "children": [["type": "View", "style": ["height": 320]]]],
        ]]
        controller.render(root)
        controller.view.layoutIfNeeded()
        let field = try XCTUnwrap(find(UITextField.self, key: "draft", below: controller.view))
        let button = try XCTUnwrap(find(UIButton.self, key: "save", below: controller.view))
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "rows", below: controller.view))
        field.text = "unsaved draft"
        let caret = try XCTUnwrap(field.position(from: field.beginningOfDocument, offset: 3))
        field.selectedTextRange = field.textRange(from: caret, to: caret)
        scroll.contentOffset.y = 40
        controller.evaluateScript("globalThis.__saved = 0; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'saved') __saved++; };")

        func assertRetained() throws {
            controller.view.layoutIfNeeded()
            XCTAssertTrue(find(UITextField.self, key: "draft", below: controller.view) === field)
            XCTAssertTrue(find(UIButton.self, key: "save", below: controller.view) === button)
            XCTAssertTrue(find(UIScrollView.self, key: "rows", below: controller.view) === scroll)
            XCTAssertEqual(field.text, "unsaved draft")
            let selection = try XCTUnwrap(field.selectedTextRange)
            XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: selection.start), 3)
            XCTAssertEqual(scroll.contentOffset.y, 40)
            let point = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: controller.view)
            XCTAssertTrue(controller.view.hitTest(point, with: nil) === button)
        }
        for revision in 1...3 {
            let color: Any = revision == 2 ? "#112233" : NSNull()
            let label: Any = revision == 2 ? "Form" : NSNull()
            let result = try controller.applyMutation(batch(revision, [[
                "op": "updateNode", "id": "screen", "patch": [
                    "style": ["backgroundColor": color],
                    "props": ["accessibilityLabel": label],
                ],
            ]]))
            XCTAssertFalse(result.requiresFullRender)
            try assertRetained()
        }
        // Returning to full-document rendering must not swap identities back.
        controller.render(root)
        try assertRetained()
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.evaluateScript("__saved")?.toInt32(), 1)
    }

    func testNormalizedLegacyContentKeepsInterleavedTextInAuthoredOrder() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["id": "screen", "type": "View", "children": [
            "Before", ["type": "Button", "props": ["testID": "action"], "children": ["Action"]],
            "Between", ["type": "Text", "props": ["testID": "label"], "children": ["Label"]], "After",
        ]])
        let root = try XCTUnwrap(find(UIStackView.self, key: "screen", below: controller.view))
        let original = root.arrangedSubviews
        func content() -> [String] {
            root.arrangedSubviews.compactMap { view in
                if let button = view as? UIButton { return button.title(for: .normal) }
                return (view as? UILabel)?.text
            }
        }
        XCTAssertEqual(content(), ["Before", "Action", "Between", "Label", "After"])
        _ = try controller.applyMutation(batch(1, [["op": "updateNode", "id": "screen", "patch": ["style": ["opacity": 0.8]]]]))
        XCTAssertEqual(content(), ["Before", "Action", "Between", "Label", "After"])
        XCTAssertEqual(original.count, root.arrangedSubviews.count)
        for (before, after) in zip(original, root.arrangedSubviews) { XCTAssertTrue(before === after) }
        // An explicit text replacement retains the protocol's text-before-
        // node semantics; imported placement must not leak into later text.
        _ = try controller.applyMutation(batch(2, [["op": "updateNode", "id": "screen", "patch": ["text": "Replaced"]]]))
        XCTAssertEqual(content(), ["Replaced", "Action", "Label"])
    }

    func testCommittedMutationRootTracksReplacementRemovalAndFailedBatches() throws {
        let model = CraftNativeMutationDocument()
        XCTAssertNil(model.document)
        model.replace(with: ["id": "screen", "type": "View", "children": [
            ["type": "Text", "props": ["testID": "label"], "children": ["Before"]],
        ]])
        XCTAssertEqual(model.document?["id"] as? String, "screen")
        let children = try XCTUnwrap(model.document?["children"] as? [[String: Any]])
        let id = try XCTUnwrap(children.first?["id"] as? String)
        XCTAssertEqual(id, "screen/key:label")
        XCTAssertThrowsError(try model.apply(batch(1, [
            ["op": "updateNode", "id": id, "patch": ["children": ["Must not commit"]]],
            ["op": "removeNode", "id": "missing"],
        ])))
        XCTAssertEqual(model.revision, 0)
        XCTAssertEqual(model.node(id)?["children"] as? [String], ["Before"])
        XCTAssertEqual(model.document?["id"] as? String, "screen")
        _ = try model.apply(batch(1, [["op": "removeNode", "id": "screen"]]))
        XCTAssertNil(model.document)
        _ = try model.apply(batch(2, [["op": "createNode", "id": "new-screen", "root": true, "node": ["type": "View"]]]))
        XCTAssertEqual(model.document?["id"] as? String, "new-screen")
        model.replace(with: ["type": "View", "props": ["key": "authored-screen"]])
        XCTAssertEqual(model.document?["id"] as? String, "root/key:authored-screen")
        XCTAssertEqual(model.revision, 0)
    }

    func testTraitRefreshUsesTheCommittedRootRatherThanAChildNamedRoot() throws {
        let parent = UIViewController()
        let controller = CraftNativeScreenController(config: CraftConfig())
        parent.addChild(controller)
        parent.view.addSubview(controller.view)
        controller.didMove(toParent: parent)
        controller.render(["id": "screen", "type": "View", "props": ["testID": "screen"], "children": [
            ["id": "root", "type": "Text", "props": ["testID": "title"],
             "style": ["fontSize": 16], "children": ["Title"]],
            ["type": "TextInput", "props": ["testID": "draft"]],
        ]])
        controller.viewWillAppear(false)
        let root = try XCTUnwrap(find(UIView.self, key: "screen", below: controller.view))
        let label = try XCTUnwrap(find(UILabel.self, key: "title", below: controller.view))
        let field = try XCTUnwrap(find(UITextField.self, key: "draft", below: controller.view))
        field.text = "keep me"
        parent.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge), forChild: controller)
        controller.viewWillAppear(false)
        XCTAssertTrue(find(UIView.self, key: "screen", below: controller.view) === root)
        XCTAssertTrue(find(UILabel.self, key: "title", below: controller.view) === label)
        XCTAssertTrue(find(UITextField.self, key: "draft", below: controller.view) === field)
        XCTAssertEqual(field.text, "keep me")
        let expected = UIFontMetrics(forTextStyle: .body).scaledValue(for: 16, compatibleWith: controller.traitCollection)
        XCTAssertEqual(label.font.pointSize, expected, accuracy: 0.1)
    }

    func testNativeTextScalesWithTheScreenContentSizeTrait() throws {
        let host = UIViewController()
        let controller = CraftNativeScreenController(config: CraftConfig())
        host.addChild(controller)
        host.view.addSubview(controller.view)
        host.setOverrideTraitCollection(
            UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
            forChild: controller
        )
        controller.didMove(toParent: host)
        controller.render(document([node("Text", key: "dynamic-text", text: "Dynamic", style: ["fontSize": 16])]))

        let label = try XCTUnwrap(find(UILabel.self, key: "dynamic-text", below: controller.view))
        let expected = UIFontMetrics(forTextStyle: .body).scaledValue(
            for: 16,
            compatibleWith: controller.traitCollection
        )
        XCTAssertEqual(label.font.pointSize, expected, accuracy: 0.1)
        XCTAssertGreaterThan(label.font.pointSize, 16)
    }

    /// A Picker with no fontSize began from the system's body font, which is
    /// already scaled for the device's text size, and scaled it again: 149
    /// points at the largest accessibility size where a TextInput beside it
    /// drew at 48, in a button 198 points tall showing two letters.
    ///
    /// The device's own text size is what the old default read, so this
    /// fails on it only when the simulator is set larger than the default
    /// (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`).
    func testAPickersTitleIsScaledForTextSizeOnce() throws {
        // In a window, where UIKit applies the text size to what it draws.
        let window = try hostWindow()
        let host = UIViewController()
        let controller = CraftNativeScreenController(config: CraftConfig())
        host.addChild(controller)
        controller.view.frame = host.view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(controller.view)
        host.setOverrideTraitCollection(
            UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
            forChild: controller
        )
        controller.didMove(toParent: host)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let items: [[String: Any]] = [["label": "Select an option", "value": ""]]
        controller.render(document([
            ["type": "TextInput", "props": ["key": "field", "value": "Select an option"], "style": ["fontSize": 17]],
            ["type": "Picker", "props": ["key": "sized", "items": items], "style": ["fontSize": 17]],
            ["type": "Picker", "props": ["key": "plain", "items": items]],
        ]))
        controller.view.layoutIfNeeded()

        let field = try XCTUnwrap(find(UITextField.self, key: "field", below: controller.view))
        let sized = try XCTUnwrap(find(CraftNativePickerView.self, key: "sized", below: controller.view))
        let plain = try XCTUnwrap(find(CraftNativePickerView.self, key: "plain", below: controller.view))
        sized.layoutIfNeeded()
        plain.layoutIfNeeded()
        XCTAssertEqual(sized.traitCollection.preferredContentSizeCategory, .accessibilityExtraExtraExtraLarge)
        let expected = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: controller.traitCollection)
        XCTAssertGreaterThan(expected, 40)
        XCTAssertEqual(try XCTUnwrap(field.font).pointSize, expected, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(sized.titleLabel).font.pointSize, expected, accuracy: 0.5)
        // With no fontSize it is the body size, scaled the same once.
        XCTAssertEqual(try XCTUnwrap(plain.titleLabel).font.pointSize, expected, accuracy: 0.5)
        // One line of that size, as tall as the Picker that names its size.
        XCTAssertEqual(plain.frame.height, sized.frame.height, accuracy: 0.5)
    }

    func testItalicNativeTextKeepsDynamicTypeScaling() throws {
        let host = UIViewController()
        let controller = CraftNativeScreenController(config: CraftConfig())
        host.addChild(controller)
        host.view.addSubview(controller.view)
        host.setOverrideTraitCollection(
            UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
            forChild: controller
        )
        controller.didMove(toParent: host)
        controller.render(document([node(
            "Text",
            key: "italic-dynamic-text",
            text: "Italic",
            style: ["fontSize": 16, "fontStyle": "italic"]
        )]))

        let label = try XCTUnwrap(find(UILabel.self, key: "italic-dynamic-text", below: controller.view))
        let expected = UIFontMetrics(forTextStyle: .body).scaledValue(
            for: 16,
            compatibleWith: controller.traitCollection
        )
        XCTAssertEqual(label.font.pointSize, expected, accuracy: 0.1)
        XCTAssertTrue(label.font.fontDescriptor.symbolicTraits.contains(.traitItalic))
    }

    func testTextInputTraitsFollowHostNeutralProps() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            [
                "type": "TextInput",
                "props": [
                    "key": "single",
                    "keyboardType": "email-address",
                    "returnKeyType": "done",
                    "autoCapitalize": "characters",
                    "autoCorrect": false,
                    "secureTextEntry": true,
                    "editable": false,
                ],
            ],
            [
                "type": "TextInput",
                "props": [
                    "key": "multi",
                    "multiline": true,
                    "keyboardType": "decimal-pad",
                    "returnKeyType": "send",
                    "autoCapitalize": "words",
                ],
            ],
        ]))

        let single = try XCTUnwrap(find(UITextField.self, key: "single", below: controller.view))
        XCTAssertEqual(single.keyboardType, .emailAddress)
        XCTAssertEqual(single.returnKeyType, .done)
        XCTAssertEqual(single.autocapitalizationType, .allCharacters)
        XCTAssertEqual(single.autocorrectionType, .no)
        XCTAssertTrue(single.isSecureTextEntry)
        XCTAssertFalse(single.isEnabled)

        let multi = try XCTUnwrap(find(UITextView.self, key: "multi", below: controller.view))
        XCTAssertEqual(multi.keyboardType, .decimalPad)
        XCTAssertEqual(multi.returnKeyType, .send)
        XCTAssertEqual(multi.autocapitalizationType, .words)
        XCTAssertEqual(multi.autocorrectionType, .default)
    }

    func testTextInputAccessibilityValueRestoresNativeValueWhenPropIsRemoved() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "TextInput",
            "props": ["key": "field", "value": "Draft", "accessibilityValue": "Custom value"],
        ]]))

        let field = try XCTUnwrap(find(UITextField.self, key: "field", below: controller.view))
        XCTAssertEqual(field.accessibilityValue, "Custom value")

        controller.render(document([[
            "type": "TextInput",
            "props": ["key": "field", "value": "Draft"],
        ]]))
        // UIKit's own value again: what a field holding the same text says
        // (its text, on current iOS), never the authored one.
        let native = UITextField()
        native.text = "Draft"
        XCTAssertNotEqual(field.accessibilityValue, "Custom value")
        XCTAssertEqual(field.accessibilityValue, native.accessibilityValue)
    }

    func testPersistentStorageAndDatabaseCapabilitiesRoundTripJSONValues() async throws {
        _ = await capability("Storage", "clear")
        let stored = await capability("Storage", "set", ["profile", ["name": "Ada", "visits": 2]])
        guard case .success = stored else { return XCTFail("storage set failed") }
        guard case .success(let value) = await capability("Storage", "get", ["profile"]),
              let profile = value as? [String: Any] else { return XCTFail("storage get failed") }
        XCTAssertEqual(profile["name"] as? String, "Ada")
        XCTAssertEqual(profile["visits"] as? Int, 2)

        var config = CraftConfig()
        config.enableLocalDatabase = true
        let table = "capability_\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        guard case .success = await capability("Database", "execute", [
            "CREATE TABLE \(table) (id INTEGER PRIMARY KEY, name TEXT NOT NULL)", [],
        ], config: config) else { return XCTFail("database create failed") }
        guard case .success = await capability("Database", "beginTransaction", [], config: config) else {
            return XCTFail("database transaction failed")
        }
        _ = await capability("Database", "execute", ["INSERT INTO \(table) (name) VALUES (?)", ["Grace"]], config: config)
        _ = await capability("Database", "commit", [], config: config)
        guard case .success(let rows) = await capability("Database", "query", [
            "SELECT name FROM \(table)", [],
        ], config: config), let first = (rows as? [[String: Any]])?.first else {
            return XCTFail("database query failed")
        }
        XCTAssertEqual(first["name"] as? String, "Grace")
    }

    func testFetchRejectsMalformedOptionsBeforeOpeningNetwork() async {
        XCTAssertTrue(CraftNativeActions.capabilities(config: CraftConfig()).contains("fetch"))
        await assertInvalidFetch(["url": "/api/activities"])
        await assertInvalidFetch([
            "url": "http://127.0.0.1/api/activities",
            "method": "GET",
            "body": "not allowed",
        ])
        await assertInvalidFetch([
            "url": "http://127.0.0.1/api/activities",
            "body": 42,
        ])
        await assertInvalidFetch([
            "url": "http://127.0.0.1/api/activities",
            "headers": ["X-Native-Test": 42],
        ])
    }

    func testUnkeyedChildrenReusePositionAndRemovedChildrenDetach() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "Text", "children": ["First"]],
            ["type": "Text", "children": ["Second"]],
        ]))
        let root = try XCTUnwrap(find(UIStackView.self, key: "root", below: controller.view))
        let first = try XCTUnwrap(root.arrangedSubviews.first as? UILabel)
        let second = try XCTUnwrap(root.arrangedSubviews.last as? UILabel)
        controller.render(document([["type": "Text", "children": ["Updated"]]]))
        XCTAssertTrue(root.arrangedSubviews.first === first)
        XCTAssertEqual(first.text, "Updated")
        XCTAssertNil(second.superview)
    }

    func testImageAndScrollViewAreNativeAccessibleAndStable() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let pixel = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let image: [String: Any] = [
            "type": "Image",
            "props": ["key": "avatar", "source": ["uri": pixel], "accessibilityLabel": "Profile photo", "accessibilityRole": "image"],
            "style": ["width": 24, "height": 24, "resizeMode": "cover"]
        ]
        let scroll: [String: Any] = [
            "type": "ScrollView", "props": ["key": "feed"], "style": ["height": 80, "gap": 6],
            "children": [image, node("Text", key: "caption", text: "Native content")]
        ]
        controller.render(document([scroll]))

        let scrollView = try XCTUnwrap(find(UIScrollView.self, key: "feed", below: controller.view))
        let imageView = try XCTUnwrap(find(CraftNativePositionedImageView.self, key: "avatar", below: controller.view))
        XCTAssertNotNil(imageView.image)
        XCTAssertEqual(imageView.accessibilityLabel, "Profile photo")
        XCTAssertTrue(imageView.accessibilityTraits.contains(.image))
        XCTAssertEqual(imageView.contentMode, .scaleAspectFill)

        controller.render(document([scroll]))
        XCTAssertTrue(scrollView === find(UIScrollView.self, key: "feed", below: controller.view))
        XCTAssertTrue(imageView === find(CraftNativePositionedImageView.self, key: "avatar", below: controller.view))
    }

    /// Calendar may retarget a retained screen twice in one update: an
    /// animated week-top request, then its actual nonanimated selected day.
    /// Sticky geometry must follow the final viewport without a JS onScroll.
    func testStickyHeaderTracksRetargetedDaysAndReactiveReconciliation() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()

        func calendar(target: String, key: Int, animated: Bool, revision: Int) -> [String: Any] {
            ["id": "calendar-root", "type": "View", "style": ["flex": 1], "children": [[
                "id": "calendar-scroll", "type": "ScrollView",
                "props": ["key": "calendar-scroll", "stickyHeaderIndices": [1],
                          "scrollTarget": ["id": target, "key": key, "animated": animated]],
                "style": ["flex": 1],
                "children": [
                    ["id": "calendar-top", "type": "View", "props": ["key": "calendar-top"], "style": ["height": 160]],
                    ["id": "week-header", "type": "View", "props": ["key": "week-header"],
                     "style": ["height": 80, "backgroundColor": "#f8fafc"],
                     "children": [node("Text", key: "week-label", text: "Week revision \(revision)")]],
                    ["id": "day-26", "type": "View", "props": ["key": "day-26"], "style": ["height": 360],
                     "children": [node("Text", key: "day-26-label", text: "Monday, October 26: \(revision)")]],
                    ["id": "day-27", "type": "View", "props": ["key": "day-27"], "style": ["height": 360]],
                    ["id": "day-28", "type": "View", "props": ["key": "day-28"], "style": ["height": 360],
                     "children": [node("Text", key: "day-28-label", text: "Wednesday, October 28: \(revision)")]],
                    ["id": "trailing", "type": "View", "props": ["key": "trailing"], "style": ["height": 1000]],
                ],
            ]]]
        }

        // One normal layout consumes a pending target. Run the main loop
        // afterwards rather than forcing another scroll layout to repair it.
        func settle() {
            controller.view.layoutIfNeeded()
            let deadline = Date().addingTimeInterval(0.2)
            while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        }
        controller.render(calendar(target: "day-26", key: 1, animated: false, revision: 0))
        settle()
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "calendar-scroll", below: controller.view))
        let header = try XCTUnwrap(find(UIView.self, key: "week-header", below: scroll))
        let content = try XCTUnwrap(header.superview)
        let naturalCenter = header.center
        let naturalBounds = header.bounds
        XCTAssertGreaterThan(scroll.bounds.height, 0)
        XCTAssertEqual(naturalCenter.y - naturalBounds.height / 2, 160, accuracy: 0.5)
        XCTAssertEqual(naturalBounds.height, 80, accuracy: 0.5)

        func assertSelectedDay(_ id: String, line: UInt = #line) throws {
            let day = try XCTUnwrap(find(UIView.self, key: id, below: scroll), file: #filePath, line: line)
            XCTAssertTrue(scroll === find(UIScrollView.self, key: "calendar-scroll", below: controller.view), file: #filePath, line: line)
            XCTAssertTrue(header === find(UIView.self, key: "week-header", below: scroll), file: #filePath, line: line)
            XCTAssertTrue(header.superview === content, file: #filePath, line: line)
            let visibleTop = scroll.contentOffset.y + scroll.adjustedContentInset.top
            let headerRect = header.convert(header.bounds, to: scroll)
            let dayRect = day.convert(day.bounds, to: scroll)
            XCTAssertEqual(headerRect.minY, visibleTop, accuracy: 0.5, "The sticky header follows this viewport, not the previous target", file: #filePath, line: line)
            XCTAssertEqual(dayRect.minY, headerRect.maxY, accuracy: 0.5, "The selected day starts below the sticky header", file: #filePath, line: line)
            XCTAssertEqual(header.center.x, naturalCenter.x, accuracy: 0.5, file: #filePath, line: line)
            XCTAssertEqual(header.center.y, naturalCenter.y, accuracy: 0.5, file: #filePath, line: line)
            XCTAssertEqual(header.bounds, naturalBounds, file: #filePath, line: line)
        }
        try assertSelectedDay("day-26")
        let mondayOffset = scroll.contentOffset.y

        controller.render(calendar(target: "calendar-top", key: 2, animated: true, revision: 1))
        controller.view.layoutIfNeeded()
        controller.render(calendar(target: "day-28", key: 3, animated: false, revision: 2))
        settle()
        try assertSelectedDay("day-28")
        XCTAssertEqual(scroll.contentOffset.y - mondayOffset, 720, accuracy: 0.5)

        // A later data response reconciles the same keyed header and days,
        // without changing the target key or emitting any JS scroll handler.
        controller.render(calendar(target: "day-28", key: 3, animated: false, revision: 3))
        settle()
        try assertSelectedDay("day-28")

        controller.render(calendar(target: "day-26", key: 4, animated: false, revision: 4))
        settle()
        try assertSelectedDay("day-26")
        XCTAssertEqual(scroll.contentOffset.y, mondayOffset, accuracy: 0.5)
    }

    func testHeaderAccessibilityRoleMapsToUIKitTrait() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "Text",
            "props": ["key": "header", "accessibilityRole": "header"],
            "children": ["People directory"],
        ]]))

        let header = try XCTUnwrap(find(UILabel.self, key: "header", below: controller.view))
        XCTAssertTrue(header.accessibilityTraits.contains(.header))
    }

    func testButtonRowWithoutALabelReadsItsText() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            [
                "type": "View",
                "props": ["key": "email-row", "accessibilityRole": "button"],
                "children": [
                    ["type": "Image", "props": ["key": "avatar", "accessibilityLabel": "Diego Ruiz"], "children": []],
                    ["type": "Text", "props": ["key": "name"], "children": ["Diego Ruiz"]],
                    ["type": "View", "props": ["key": "inner"], "children": [
                        ["type": "Text", "props": ["key": "email"], "children": ["diego@example.org"]],
                    ]],
                    ["type": "Icon", "props": ["key": "chevron", "name": "chevron-right"], "children": []],
                ],
            ],
            [
                "type": "View",
                "props": ["key": "labelled", "accessibilityRole": "button", "accessibilityLabel": "Sign out"],
                "children": [["type": "Text", "props": ["key": "inside"], "children": ["Log out"]]],
            ],
            [
                "type": "View",
                "props": ["key": "plain"],
                "children": [["type": "Text", "props": ["key": "loose"], "children": ["Not grouped"]]],
            ],
        ]))

        let row = try XCTUnwrap(find(UIView.self, key: "email-row", below: controller.view))
        XCTAssertTrue(row.isAccessibilityElement)
        XCTAssertEqual(row.accessibilityLabel, "Diego Ruiz, diego@example.org")
        XCTAssertTrue(row.accessibilityTraits.contains(.button))
        XCTAssertEqual(try XCTUnwrap(find(UIView.self, key: "labelled", below: controller.view)).accessibilityLabel, "Sign out")
        XCTAssertNil(try XCTUnwrap(find(UIView.self, key: "plain", below: controller.view)).accessibilityLabel)
        // The chevron is decoration: no stop of its own, nothing said.
        let chevron = try XCTUnwrap(find(UIImageView.self, key: "chevron", below: controller.view))
        XCTAssertFalse(chevron.isAccessibilityElement)
        XCTAssertNil(chevron.accessibilityLabel)
    }

    func testALabelledIconIsReadAndAnUnlabelledOneIsNot() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "Icon", "props": ["key": "labelled", "name": "heart.fill", "accessibilityLabel": "Favourite"], "children": []],
            ["type": "Icon", "props": ["key": "plain", "name": "heart.fill"], "children": []],
        ]))
        let labelled = try XCTUnwrap(find(UIImageView.self, key: "labelled", below: controller.view))
        XCTAssertTrue(labelled.isAccessibilityElement)
        XCTAssertEqual(labelled.accessibilityLabel, "Favourite")
        let plain = try XCTUnwrap(find(UIImageView.self, key: "plain", below: controller.view))
        XCTAssertFalse(plain.isAccessibilityElement)
        XCTAssertNil(plain.accessibilityLabel)
    }

    func testShortLeadingPreservesLargeFontMetrics() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        for (size, ratio) in [(CGFloat(32), CGFloat(1.08)), (CGFloat(76), CGFloat(1.15))] {
            let key = "display-\(Int(size))"
            controller.render(document([node("Text", key: key, text: "ÁÜ GOOD EVENING, CHRIS 60:00 gj", style: [
                "fontSize": size, "lineHeight": size * ratio, "letterSpacing": 0.5
            ])]))
            let label = try XCTUnwrap(find(UILabel.self, key: key, below: controller.view))
            let paragraph = try XCTUnwrap(label.attributedText?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
            XCTAssertGreaterThanOrEqual(paragraph.minimumLineHeight, label.font.lineHeight)
            XCTAssertGreaterThanOrEqual(paragraph.maximumLineHeight, label.font.lineHeight)
            let measured = label.sizeThatFits(CGSize(width: 2000, height: CGFloat.greatestFiniteMagnitude))
            XCTAssertGreaterThanOrEqual(measured.height, floor(label.font.lineHeight))
        }
    }

    func testSharedLayoutColorAndTextStylesMapToUIKit() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let first = node("Text", key: "first", text: "first", style: [
            "color": "#123456", "fontSize": 21, "fontWeight": "700", "fontStyle": "italic",
            "textAlign": "right", "letterSpacing": 2, "lineHeight": 28, "textTransform": "uppercase",
            "textDecorationLine": "underline"
        ])
        let second = node("Text", key: "second", text: "second")
        controller.render(document([[
            "type": "View", "props": ["key": "styled"],
            "style": [
                "flexDirection": "row-reverse", "alignItems": "center", "justifyContent": "center",
                "gap": 7, "paddingHorizontal": 11, "paddingVertical": 5,
                "width": 240, "height": 80, "backgroundColor": "#abcdef", "opacity": 0.75,
                "borderWidth": 3, "borderColor": "#654321", "borderRadius": 9, "overflow": "hidden"
            ],
            "children": [first, second]
        ]]))

        let stack = try XCTUnwrap(find(UIStackView.self, key: "styled", below: controller.view))
        let label = try XCTUnwrap(find(UILabel.self, key: "first", below: controller.view))
        XCTAssertEqual(stack.axis, .horizontal)
        XCTAssertEqual(stack.alignment, .center)
        XCTAssertEqual(stack.spacing, 7)
        XCTAssertEqual(stack.layoutMargins.left, 11)
        XCTAssertEqual(stack.layoutMargins.top, 5)
        XCTAssertEqual(stack.arrangedSubviews.compactMap { $0.accessibilityIdentifier }, ["second", "first"])
        XCTAssertEqual(stack.alpha, 0.75)
        XCTAssertEqual(stack.layer.borderWidth, 3)
        XCTAssertEqual(stack.layer.cornerRadius, 9)
        XCTAssertTrue(stack.clipsToBounds)
        XCTAssertEqual(label.text, "FIRST")
        XCTAssertEqual(label.font.pointSize, 21)
        XCTAssertTrue(label.font.fontDescriptor.symbolicTraits.contains(.traitItalic))
        XCTAssertEqual(label.textAlignment, .right)
        XCTAssertEqual(label.attributedText?.attribute(.kern, at: 0, effectiveRange: nil) as? CGFloat, 2)
        XCTAssertNotNil(label.attributedText?.attribute(.underlineStyle, at: 0, effectiveRange: nil))
    }

    func testKeptPrivateImageLoadsOfflineAndDoesNotSurviveSourceReplacement() throws {
        let address = "https://kept-image.invalid/\(UUID().uuidString).png"
        let location = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: location)
            try? FileManager.default.removeItem(at: CraftNativeMedia.file(for: address))
        }
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 7, height: 5)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 7, height: 5))
        }.pngData())
        try png.write(to: location)
        let response = try XCTUnwrap(HTTPURLResponse(url: URL(string: address)!, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": String(png.count)]))
        let flight = try XCTUnwrap(CraftNativeMedia.begin(address) { _ in })
        let result = CraftNativeMedia.store(address, at: location, response: response, flight: flight)
        CraftNativeMedia.finish(address, flight: flight, result)
        if case .failure(let error) = result {
            return XCTFail("Could not seed kept image: \(error.message)")
        }
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func render(_ uri: String) {
            controller.render(document([["type": "Image", "props": ["key": "kept",
                "source": ["uri": uri, "headers": ["Authorization": "Bearer private-fixture"]]]]]))
        }
        render(address)
        let image = try XCTUnwrap(find(CraftNativePositionedImageView.self, key: "kept", below: controller.view))
        let deadline = Date().addingTimeInterval(3)
        while image.image == nil && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        let decoded = try XCTUnwrap(image.image, "HTTPS .invalid cannot supply this image: the kept copy must be read")
        XCTAssertEqual(decoded.size.width / decoded.size.height, 7.0 / 5.0, accuracy: 0.001)
        XCTAssertNil(image.accessibilityValue)

        // A kept copy is not permission to load arbitrary filesystem URLs.
        render(CraftNativeMedia.file(for: address).absoluteString)
        XCTAssertNil(image.image)
        XCTAssertEqual(image.accessibilityValue, "Unsupported image source")

        // Queue a local decode then replace its source before the main queue
        // can deliver it. Late pixels must not overwrite the replacement.
        render(address)
        render("data:image/png;base64,invalid")
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertNil(image.image)
        XCTAssertEqual(image.accessibilityValue, "Image data is invalid")

        // A second mount must re-read kept bytes, not a global decoded cache.
        try Data([1, 2, 3]).write(to: CraftNativeMedia.file(for: address))
        render(address)
        let failureDeadline = Date().addingTimeInterval(3)
        while image.accessibilityValue == nil && Date() < failureDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertNil(image.image)
        XCTAssertEqual(image.accessibilityValue, "Kept image is unavailable or invalid")
    }

    func testImageFailuresAreExplicitAndClearStaleContent() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "Image", "props": ["key": "broken", "source": ["uri": "data:image/png;base64,invalid"]]
        ]]))
        let image = try XCTUnwrap(find(CraftNativePositionedImageView.self, key: "broken", below: controller.view))
        XCTAssertNil(image.image)
        XCTAssertEqual(image.accessibilityValue, "Image data is invalid")

        controller.render(document([[
            "type": "Image", "props": ["key": "broken", "source": ["uri": "http://example.com/image.png"]]
        ]]))
        XCTAssertEqual(image.accessibilityValue, "Unsupported image source")

        controller.render(document([["type": "Image", "props": ["key": "broken"]]]))
        XCTAssertEqual(image.accessibilityValue, "Image source is missing")

        controller.render(document([["type": "Text", "props": ["key": "status"], "children": ["Updated"]], [
            "type": "Image", "props": ["key": "broken", "source": ["uri": "http://example.com/image.png"]]
        ]]))
        XCTAssertEqual(image.accessibilityValue, "Unsupported image source")

        controller.render(document([[
            "type": "Image",
            "props": [
                "key": "broken",
                "source": ["uri": "http://example.com/image.png"],
                "accessibilityValue": "ready",
            ],
        ]]))
        XCTAssertEqual(image.accessibilityValue, "ready, Unsupported image source")
    }

    func testMutationBatchesPreserveControlsFocusScrollAndHandlers() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["id": "root-node", "type": "View", "children": []])
        try controller.applyMutation(batch(1, [
            ["op": "createNode", "id": "field-node", "node": [
                "type": "TextInput", "props": ["testID": "field"], "events": ["onChange": "changed"]
            ]],
            ["op": "createNode", "id": "scroll-node", "node": [
                "type": "ScrollView", "props": ["testID": "scroll"], "style": ["height": 40]
            ]],
            ["op": "createNode", "id": "label-node", "node": [
                "type": "Text", "props": ["testID": "label", "accessibilityLabel": "Before"],
                "style": ["color": "#ff0000"],
                "children": ["Before"]
            ]],
            ["op": "insertChild", "parentId": "scroll-node", "childId": "label-node", "index": 0],
            ["op": "insertChild", "parentId": "root-node", "childId": "field-node", "index": 0],
            ["op": "insertChild", "parentId": "root-node", "childId": "scroll-node", "index": 1],
        ]))

        let field = try XCTUnwrap(find(UITextField.self, key: "field", below: controller.view))
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "scroll", below: controller.view))
        let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
        field.text = "draft"
        let caret = try XCTUnwrap(field.position(from: field.beginningOfDocument, offset: 3))
        field.selectedTextRange = field.textRange(from: caret, to: caret)
        scroll.contentOffset = CGPoint(x: 0, y: 17)

        let update = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "label-node", "patch": [
                "children": ["After"],
                "props": ["accessibilityLabel": "After"],
                "style": ["fontSize": 18],
                "events": ["onPress": "pressed"],
            ]],
        ]))
        XCTAssertFalse(update.requiresFullRender)
        XCTAssertEqual(update.updatedNodeIds, ["label-node"])

        XCTAssertTrue(field === find(UITextField.self, key: "field", below: controller.view))
        XCTAssertTrue(scroll === find(UIScrollView.self, key: "scroll", below: controller.view))
        XCTAssertTrue(label === find(UILabel.self, key: "label", below: controller.view))
        XCTAssertEqual(field.text, "draft")
        let selection = try XCTUnwrap(field.selectedTextRange)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: selection.start), 3)
        XCTAssertEqual(scroll.contentOffset.y, 17)
        XCTAssertEqual(label.text, "After")
        XCTAssertEqual(label.accessibilityLabel, "After")
        XCTAssertEqual(label.textColor, UIColor.red)
        XCTAssertEqual(label.font.pointSize, 18)

        let move = try controller.applyMutation(batch(3, [
            ["op": "moveChild", "parentId": "root-node", "childId": "scroll-node", "index": 0],
        ]))
        XCTAssertFalse(move.requiresFullRender)
        XCTAssertEqual(move.affectedNodeIds, ["root-node"])
        XCTAssertTrue(field === find(UITextField.self, key: "field", below: controller.view))
        XCTAssertTrue(scroll === find(UIScrollView.self, key: "scroll", below: controller.view))
    }

    func testReparentedInputKeepsNativeIdentityAndSelection() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.render([
            "id": "root-node", "type": "View", "children": [
                ["id": "source-node", "type": "ScrollView", "style": ["height": 80], "children": [
                    ["id": "popup-node", "type": "View", "props": ["testID": "popup"], "style": ["height": 160], "children": [
                        ["id": "popup-field", "type": "TextInput", "props": ["testID": "popup-field"], "children": []],
                    ]],
                    // Keep a scrollable extent after the popup moves away.
                    ["id": "remaining-content", "type": "View", "style": ["height": 320], "children": []],
                ]],
                ["id": "destination-node", "type": "View", "props": ["testID": "destination"], "children": []],
            ],
        ])
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "source-node", below: controller.view))
        controller.view.layoutIfNeeded()
        XCTAssertGreaterThanOrEqual(scroll.contentSize.height - scroll.bounds.height, 40)
        scroll.contentOffset = CGPoint(x: 0, y: 40)
        let field = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
        field.text = "draft"
        let caret = try XCTUnwrap(field.position(from: field.beginningOfDocument, offset: 3))
        field.selectedTextRange = field.textRange(from: caret, to: caret)

        let result = try controller.applyMutation(batch(1, [
            ["op": "reparentChild", "parentId": "destination-node", "childId": "popup-node", "index": 0],
        ]))
        XCTAssertTrue(result.requiresFullRender)

        let retained = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
        XCTAssertTrue(field === retained)
        XCTAssertEqual(retained.text, "draft")
        let selection = try XCTUnwrap(retained.selectedTextRange)
        XCTAssertEqual(retained.offset(from: retained.beginningOfDocument, to: selection.start), 3)
        XCTAssertGreaterThanOrEqual(scroll.contentSize.height - scroll.bounds.height, 40)
        XCTAssertEqual(scroll.contentOffset.y, 40)
        let destination = try XCTUnwrap(find(UIView.self, key: "destination", below: controller.view))
        XCTAssertTrue(try XCTUnwrap(find(UIView.self, key: "popup", below: controller.view)).superview === destination)
    }

    func testMutationPreservesAuthoredKeysAcrossImportCreationUpdatesAndMoves() throws {
        let document = CraftNativeMutationDocument()
        document.replace(with: [
            "id": "root", "type": "View", "key": "root-key", "children": [
                ["id": "existing", "type": "TextInput", "key": "draft-key", "props": ["value": "draft"]],
            ],
        ])
        XCTAssertEqual(document.node("existing")?["key"] as? String, "draft-key")
        let result = try document.apply(batch(1, [
            ["op": "createNode", "id": "created", "node": ["type": "View", "key": "created-key"]],
            ["op": "insertChild", "parentId": "root", "childId": "created", "index": 1],
            ["op": "updateNode", "id": "existing", "patch": ["props": ["value": "edited"]]],
            ["op": "moveChild", "parentId": "root", "childId": "created", "index": 0],
        ]))
        let rendered = try XCTUnwrap(result.document)
        let children = try XCTUnwrap(rendered["children"] as? [[String: Any]])
        XCTAssertEqual(rendered["key"] as? String, "root-key")
        XCTAssertEqual(children[0]["key"] as? String, "created-key")
        XCTAssertEqual(children[1]["key"] as? String, "draft-key")
        XCTAssertEqual((document.node("existing")?["props"] as? [String: Any])?["value"] as? String, "edited")
    }

    func testReparentChildMovesAcrossParentsAtomically() throws {
        let document = CraftNativeMutationDocument()
        _ = try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
            ["op": "createNode", "id": "source", "node": ["type": "View"]],
            ["op": "createNode", "id": "destination", "node": ["type": "View"]],
            ["op": "createNode", "id": "popup", "node": ["type": "TextInput", "key": "popup"]],
            ["op": "insertChild", "parentId": "root", "childId": "source", "index": 0],
            ["op": "insertChild", "parentId": "root", "childId": "destination", "index": 1],
            ["op": "insertChild", "parentId": "source", "childId": "popup", "index": 0],
        ]))
        let result = try document.apply(batch(2, [
            ["op": "reparentChild", "parentId": "destination", "childId": "popup", "index": 0],
        ]))
        XCTAssertEqual(document.parentId(of: "popup"), "destination")
        XCTAssertEqual(result.affectedNodeIds, ["destination", "source"])
        XCTAssertTrue(result.requiresFullRender)
        let child = try XCTUnwrap((document.node("destination")?["children"] as? [[String: Any]])?.first)
        XCTAssertEqual(child["id"] as? String, "popup")
    }

    func testReplaceChildrenReconcilesKeyedRowsAtomically() throws {
        let document = CraftNativeMutationDocument()
        _ = try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
            ["op": "createNode", "id": "list", "node": ["type": "FlatList"]],
            ["op": "createNode", "id": "first", "node": ["type": "Text", "key": "first", "children": ["First"]]],
            ["op": "createNode", "id": "second", "node": ["type": "Text", "key": "second", "children": ["Second"]]],
            ["op": "createNode", "id": "third", "node": ["type": "Text", "key": "third", "children": ["Third"]]],
            ["op": "insertChild", "parentId": "root", "childId": "list", "index": 0],
            ["op": "replaceChildren", "parentId": "list", "children": ["first", "second", "third"]],
        ]))

        let result = try document.apply(batch(2, [
            ["op": "replaceChildren", "parentId": "list", "children": ["third", "first"]],
        ]))
        XCTAssertEqual(result.affectedNodeIds, ["list"])
        XCTAssertFalse(result.requiresFullRender)
        let rows = try XCTUnwrap((document.node("list")?["children"] as? [[String: Any]])?.compactMap { $0["id"] as? String })
        XCTAssertEqual(rows, ["third", "first"])
        XCTAssertNil(document.node("second"))

        XCTAssertThrowsError(try document.apply(batch(3, [
            ["op": "replaceChildren", "parentId": "list", "children": ["first", "first"]],
        ]))) { error in
            XCTAssertEqual((error as? CraftNativeMutationFailure)?.code, "DUPLICATE_CHILD")
            XCTAssertEqual(document.revision, 2)
            XCTAssertEqual(document.parentId(of: "third"), "list")
        }
    }

    func testEveryContainerTheRendererDrawsTakesChildrenAndALeafDoesNot() throws {
        for type in CraftNativeMutationDocument.containerTypes.sorted() + ["svg", "pressable"] {
            let document = CraftNativeMutationDocument()
            XCTAssertNoThrow(try document.apply(batch(1, [
                ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
                ["op": "createNode", "id": "container", "node": ["type": type]],
                ["op": "createNode", "id": "child", "node": ["type": "View"]],
                ["op": "insertChild", "parentId": "root", "childId": "container", "index": 0],
                ["op": "insertChild", "parentId": "container", "childId": "child", "index": 0],
            ])), type)
            XCTAssertEqual(document.parentId(of: "child"), "container", type)
        }
        for type in ["Text", "Image", "Icon", "TextInput", "Button"] {
            let document = CraftNativeMutationDocument()
            XCTAssertThrowsError(try document.apply(batch(1, [
                ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
                ["op": "createNode", "id": "leaf", "node": ["type": type]],
                ["op": "createNode", "id": "child", "node": ["type": "View"]],
                ["op": "insertChild", "parentId": "root", "childId": "leaf", "index": 0],
                ["op": "insertChild", "parentId": "leaf", "childId": "child", "index": 0],
            ]))) { error in
                XCTAssertEqual((error as? CraftNativeMutationFailure)?.code, "INVALID_PARENT", type)
            }
        }
    }

    func testMapOverlayMutationStaysAddressableToItsMap() throws {
        let document = CraftNativeMutationDocument()
        XCTAssertNoThrow(try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
            ["op": "createNode", "id": "map", "node": ["type": "Map"]],
            ["op": "createNode", "id": "route", "node": [
                "type": "MapPolyline", "props": ["geometry": [47.0, 11.0, 47.1, 11.2]],
            ]],
            ["op": "insertChild", "parentId": "root", "childId": "map", "index": 0],
            ["op": "insertChild", "parentId": "map", "childId": "route", "index": 0],
        ])))
        XCTAssertEqual(document.parentId(of: "route"), "map")

        let update = try document.apply(batch(2, [
            ["op": "updateNode", "id": "route", "patch": [
                "props": ["geometry": [47.0, 11.0, 47.2, 11.4]],
            ]],
        ]))
        XCTAssertEqual(update.updatedNodeIds, ["route"])
        XCTAssertEqual(update.affectedNodeIds, ["route"])
        XCTAssertFalse(update.requiresFullRender)
    }

    func testMapMarkerPhotoCropsUpdatesAndFallsBackWithoutReplacingAnnotation() throws {
        let address = "https://marker-photo.invalid/\(UUID().uuidString).png"
        let incoming = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: incoming)
            _ = try? CraftNativeMedia.remove(address)
        }
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 80, height: 40)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 40))
        }.pngData())
        try png.write(to: incoming)
        let response = try XCTUnwrap(HTTPURLResponse(url: URL(string: address)!, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": String(png.count)]))
        let flight = try XCTUnwrap(CraftNativeMedia.begin(address) { _ in })
        let stored = CraftNativeMedia.store(address, at: incoming, response: response, flight: flight)
        CraftNativeMedia.finish(address, flight: flight, stored)
        if case .failure(let error) = stored { return XCTFail("Could not seed marker photo: \(error.message)") }
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func render(_ url: String, _ size: Double, _ shape: String, sizeKey: String = "imageSize", shapeKey: String = "imageShape") {
            controller.render(["type": "Map", "props": ["key": "photos"], "style": ["width": 320, "height": 320],
                "children": [["type": "MapMarker", "props": ["id": "runner", "title": "Ada", "geometry": [37.7, -119.5],
                    "image": url, sizeKey: size, shapeKey: shape], "events": ["onPress": "runner-tap"]]]])
        }
        render(address, 30, "circle")
        let map = try XCTUnwrap(find(MKMapView.self, key: "photos", below: controller.view))
        let annotation = try XCTUnwrap(map.annotations.first)
        func photo(_ expectedSize: CGFloat) throws -> UIImage {
            let deadline = Date().addingTimeInterval(3)
            while Date() < deadline {
                if let image = map.delegate?.mapView?(map, viewFor: annotation)?.image, image.size.width == expectedSize { return image }
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            throw NSError(domain: "Marker photo did not load", code: 1)
        }
        func alpha(_ image: UIImage, x: Int, y: Int) throws -> UInt8 {
            let cg = try XCTUnwrap(image.cgImage)
            var pixels = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            try pixels.withUnsafeMutableBytes { bytes in
                let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: cg.width, height: cg.height,
                    bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            return pixels[(y * cg.width + x) * 4 + 3]
        }
        let circle = try photo(30)
        XCTAssertEqual(try alpha(circle, x: 0, y: 0), 0)
        XCTAssertEqual(try alpha(circle, x: circle.cgImage!.width / 2, y: circle.cgImage!.height / 2), 255)
        render(address, 500, "square")
        let square = try photo(96)
        XCTAssertEqual(try alpha(square, x: 0, y: 0), 255)
        render(address, 40, "square", sizeKey: "imagesize", shapeKey: "imageshape")
        XCTAssertEqual(try alpha(photo(40), x: 0, y: 0), 255)
        render(address, 42, "square", sizeKey: "image-size", shapeKey: "image-shape")
        XCTAssertEqual(try alpha(photo(42), x: 0, y: 0), 255)
        XCTAssertTrue(map.annotations.first === annotation)
        controller.evaluateScript("globalThis.__photoTap = ''; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT') globalThis.__photoTap = m.payload.handlerName + ':' + m.payload.nativeEvent.id; };")
        map.delegate?.mapView?(map, didSelect: annotation)
        let deadline = Date().addingTimeInterval(2)
        while controller.evaluateScript("globalThis.__photoTap")?.toString() != "runner-tap:runner", Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(controller.evaluateScript("globalThis.__photoTap")?.toString(), "runner-tap:runner")
        render("http://marker-photo.invalid/avatar.png", 30, "circle")
        XCTAssertEqual(map.delegate?.mapView?(map, viewFor: annotation)?.image?.size.width, 28)
        render(address, 40, "circle")
        render("file:///private/avatar.png", 30, "circle")
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        XCTAssertEqual(map.delegate?.mapView?(map, viewFor: annotation)?.image?.size.width, 28, "late photo replaced fallback")
    }

    func testMapExplorationCameraAndDirectionMarker() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        controller.render([
            "type": "Map", "props": ["key": "explorer", "showsCompass": true, "showsScale": true, "cameraPitch": 30, "cameraHeading": 90,
                "region": ["center": ["latitude": 37.7, "longitude": -119.5], "span": ["latitudeDelta": 0.01, "longitudeDelta": 0.01]]],
            "style": ["width": 320, "height": 320],
            "children": [["type": "MapMarker", "props": ["id": "direction", "geometry": [37.7, -119.5], "bearing": 180]]],
        ])
        controller.view.layoutIfNeeded()
        let map = try XCTUnwrap(find(MKMapView.self, key: "explorer", below: controller.view))
        XCTAssertTrue(map.showsCompass)
        XCTAssertTrue(map.showsScale)
        XCTAssertEqual(map.camera.heading, 90, accuracy: 1)
        // MapKit can cap larger pitches at this altitude. Thirty degrees is
        // within its supported range and still catches a camera applied before layout.
        XCTAssertEqual(map.camera.pitch, 30, accuracy: 1)
        let annotation = try XCTUnwrap(map.annotations.first)
        let marker = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        let image = try XCTUnwrap(marker.image)
        XCTAssertEqual(image.renderingMode, .alwaysOriginal, "MapKit must preserve the arrow's contrasting palette")
        XCTAssertLessThanOrEqual(image.size.width, 24, "Direction signs must leave the route visible in compact maps")
        XCTAssertEqual(marker.accessibilityIdentifier, "direction")
        XCTAssertEqual(marker.transform.b, 1, accuracy: 0.02)
    }

    /// A pin's press handler arrives after the pin itself (stx sends the
    /// handler id in a later `updateNode`, as it does for a pin in a `:for`).
    /// Tapping the pin must still reach the screen: Explore's trail card
    /// never opened because it did not.
    func testAPinsPressHandlerPatchedInLaterStillReachesTheScreen() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        controller.render([
            "id": "map-node", "type": "Map", "props": ["key": "pins", "region": ["center": ["latitude": 37.7, "longitude": -119.5], "span": ["latitudeDelta": 0.05, "longitudeDelta": 0.05]]],
            "style": ["width": 320, "height": 320],
            "children": [["id": "pin-node", "type": "MapMarker", "props": ["id": "trail-21", "geometry": [37.7, -119.5], "title": "Craggy Gardens"]]],
        ])
        controller.view.layoutIfNeeded()
        _ = try controller.applyMutation(batch(1, [
            ["op": "updateNode", "id": "pin-node", "patch": ["events": ["onPress": "h31"]]],
        ]))
        controller.view.layoutIfNeeded()
        controller.evaluateScript("globalThis.__pinPress = ''; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT') globalThis.__pinPress = message.payload.handlerName + ':' + message.payload.nativeEvent.id; };")
        let map = try XCTUnwrap(find(MKMapView.self, key: "pins", below: controller.view))
        // A map with no handler of its own still pans, zooms and takes taps
        // on its pins: it was switched off, as a container without one is.
        XCTAssertTrue(map.isUserInteractionEnabled, "a map owns its touches")
        let annotation = try XCTUnwrap(map.annotations.first)
        let pin = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        XCTAssertEqual(pin.zPriority, .max, "a trail's pin sits above the user's own location dot")
        XCTAssertTrue(pin.accessibilityTraits.contains(.button))
        // Activated, as VoiceOver does, it presses like a tap.
        XCTAssertTrue(pin.accessibilityActivate())
        let activated = Date().addingTimeInterval(2)
        while controller.evaluateScript("globalThis.__pinPress")?.toString() != "h31:trail-21", Date() < activated {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertEqual(controller.evaluateScript("globalThis.__pinPress")?.toString(), "h31:trail-21")
        controller.evaluateScript("globalThis.__pinPress = ''")
        map.delegate?.mapView?(map, didSelect: annotation)
        let deadline = Date().addingTimeInterval(2)
        while controller.evaluateScript("globalThis.__pinPress")?.toString() != "h31:trail-21", Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertEqual(controller.evaluateScript("globalThis.__pinPress")?.toString(), "h31:trail-21")
    }

    /// The shared picker presents UIKit's menu even without a press handler.
    func testACompactPickerTakesTouchesWithoutAPressHandler() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["type": "Picker", "props": ["key": "wheel", "items": [["label": "One", "value": 1], ["label": "Two", "value": 2]], "selectedValue": 1], "style": ["width": 320, "height": 200]])
        controller.view.layoutIfNeeded()
        let picker = try XCTUnwrap(find(CraftNativePickerView.self, key: "wheel", below: controller.view))
        XCTAssertTrue(picker.isUserInteractionEnabled)
    }

    func testMapDirectionSignsKeepALightBackdropAndTheAuthoredColor() throws {
        for appearance in [UIUserInterfaceStyle.light, .dark] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            controller.overrideUserInterfaceStyle = appearance
            controller.loadViewIfNeeded()
            controller.render([
                "type": "Map", "props": ["key": "contrast-map"],
                "style": ["width": 320, "height": 320],
                "children": [["type": "MapMarker", "props": ["id": "direction", "geometry": [37.7, -119.5], "bearing": 90, "pinColor": "#365b2d"]]],
            ])
            let map = try XCTUnwrap(find(MKMapView.self, key: "contrast-map", below: controller.view))
            let annotation = try XCTUnwrap(map.annotations.first)
            let marker = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
            let image = try XCTUnwrap(marker.image)
            let raster = UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }
            let cgImage = try XCTUnwrap(raster.cgImage)
            var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
            try pixels.withUnsafeMutableBytes { bytes in
                let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: cgImage.width, height: cgImage.height,
                    bitsPerComponent: 8, bytesPerRow: cgImage.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            }
            var opaque = 0
            var light = 0
            var authored = 0
            for offset in stride(from: 0, to: pixels.count, by: 4) where pixels[offset + 3] > 240 {
                opaque += 1
                let red = Int(pixels[offset]), green = Int(pixels[offset + 1]), blue = Int(pixels[offset + 2])
                if red > 235 && green > 235 && blue > 235 { light += 1 }
                if abs(red - 54) < 12 && abs(green - 91) < 12 && abs(blue - 45) < 12 { authored += 1 }
            }
            XCTAssertGreaterThan(opaque, 50)
            XCTAssertGreaterThan(light, opaque / 3, "direction signs need an opaque light backdrop over the basemap")
            XCTAssertGreaterThan(authored, 10, "the native direction sign ignored its authored pinColor")
        }
    }

    func testMapPreservesAuthoredPolylineOrderAcrossUpdatesAndMoves() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        func document(_ casingWidth: Double, reversed: Bool = false) -> [String: Any] {
            let casing: [String: Any] = ["type": "MapPolyline", "props": ["id": "casing", "geometry": [37.7, -119.5, 37.71, -119.51], "strokeColor": "#365b2d", "strokeWidth": casingWidth]]
            let route: [String: Any] = ["type": "MapPolyline", "props": ["id": "route", "geometry": [37.7, -119.5, 37.71, -119.51], "strokeColor": "#91e86b", "strokeWidth": 5]]
            return ["type": "Map", "props": ["key": "ordered-map"],
                    "style": ["width": 320, "height": 320],
                    "children": reversed ? [route, casing] : [casing, route]]
        }
        controller.render(document(9))
        controller.view.layoutIfNeeded()
        let map = try XCTUnwrap(find(MKMapView.self, key: "ordered-map", below: controller.view))
        func widths() throws -> [CGFloat] {
            try map.overlays.compactMap { $0 as? MKPolyline }.map { line in
                let renderer = try XCTUnwrap(map.delegate?.mapView?(map, rendererFor: line) as? MKPolylineRenderer)
                return renderer.lineWidth
            }
        }
        XCTAssertEqual(try widths(), [9, 5], "the bright route draws above its wider casing")
        let foreground = try XCTUnwrap(map.overlays.compactMap { $0 as? MKPolyline }.last)

        // Replacing a lower overlay must not move it above an unchanged line.
        controller.render(document(11))
        controller.view.layoutIfNeeded()
        XCTAssertTrue(map === find(MKMapView.self, key: "ordered-map", below: controller.view))
        XCTAssertEqual(try widths(), [11, 5])
        XCTAssertTrue(map.overlays.compactMap { $0 as? MKPolyline }.last === foreground)

        // Child moves are draw-order changes even when geometry is unchanged.
        controller.render(document(11, reversed: true))
        controller.view.layoutIfNeeded()
        XCTAssertEqual(try widths(), [5, 11])
        controller.render(document(11))
        controller.view.layoutIfNeeded()
        XCTAssertEqual(try widths(), [11, 5])
    }

    func testMapUpdatesNativePinColorAndTiltGestureWithoutReplacingTheMarker() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        func document(_ color: String, _ pitch: Bool) -> [String: Any] {
            ["type": "Map", "props": ["key": "colored-map", "pitchEnabled": pitch],
             "style": ["width": 320, "height": 320],
             "children": [["type": "MapMarker", "props": ["id": "start", "geometry": [37.7, -119.5], "pinColor": color]]]]
        }
        controller.render(document("#24724b", false))
        controller.view.layoutIfNeeded()
        let map = try XCTUnwrap(find(MKMapView.self, key: "colored-map", below: controller.view))
        let annotation = try XCTUnwrap(map.annotations.first)
        let marker = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        XCTAssertFalse(map.isPitchEnabled)
        XCTAssertEqual(marker.tintColor, UIColor(red: 36 / 255, green: 114 / 255, blue: 75 / 255, alpha: 1))
        XCTAssertEqual(marker.image?.renderingMode, .alwaysOriginal)
        controller.render(document("#2878c8", true))
        controller.view.layoutIfNeeded()
        XCTAssertTrue(map.isPitchEnabled)
        XCTAssertTrue(map.annotations.first === annotation)
        let updated = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        XCTAssertEqual(updated.tintColor, UIColor(red: 40 / 255, green: 120 / 255, blue: 200 / 255, alpha: 1))
    }

    func testMapUsesNativeTopographicTilesWithAttribution() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render([
            "type": "Map", "props": ["key": "topo-map", "edgePadding": ["bottom": 160], "tileOverlay": ["urlTemplate": "https://example.org/tiles/{z}/{y}/{x}.png", "attribution": "Test map data"]],
            "style": ["width": 320, "height": 480],
            "children": [["type": "MapPolyline", "props": ["geometry": [37.7, -119.5, 37.72, -119.49]]]],
        ])
        let map = try XCTUnwrap(find(MKMapView.self, key: "topo-map", below: controller.view))
        let tiles = try XCTUnwrap(map.overlays.first as? MKTileOverlay)
        XCTAssertTrue(tiles.canReplaceMapContent)
        XCTAssertTrue(map.delegate?.mapView?(map, rendererFor: tiles) is MKTileOverlayRenderer)
        XCTAssertTrue(map.overlays.last is MKPolyline, "The route must remain above the basemap")
        controller.view.layoutIfNeeded()
        map.layoutIfNeeded()
        let credit = try XCTUnwrap(map.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Test map data" && !$0.isHidden })
        XCTAssertLessThanOrEqual(credit.frame.maxY, map.bounds.height - 160, "The floating profile must not cover map attribution")
    }

    func testMapAttributionFollowsLightAndDarkTraits() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        controller.render([
            "type": "Map", "props": ["key": "trait-map", "tileOverlay": ["urlTemplate": "https://example.org/tiles/{z}/{y}/{x}.png", "attribution": "Trait map data"]],
            "style": ["width": 320, "height": 480],
            "children": [["type": "MapMarker", "props": ["id": "trait-marker", "geometry": [37.7, -119.5], "pinColor": "label"]]],
        ])
        controller.view.layoutIfNeeded()
        let map = try XCTUnwrap(find(MKMapView.self, key: "trait-map", below: controller.view))
        let credit = try XCTUnwrap(map.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Trait map data" && !$0.isHidden })
        let annotation = try XCTUnwrap(map.annotations.first)
        let marker = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        let lightTrait = UITraitCollection(userInterfaceStyle: .light)
        let darkTrait = UITraitCollection(userInterfaceStyle: .dark)
        let lightText = try XCTUnwrap(credit.textColor).resolvedColor(with: lightTrait)
        let darkText = try XCTUnwrap(credit.textColor).resolvedColor(with: darkTrait)
        let lightBackground = try XCTUnwrap(credit.backgroundColor).resolvedColor(with: lightTrait)
        let darkBackground = try XCTUnwrap(credit.backgroundColor).resolvedColor(with: darkTrait)
        XCTAssertNotEqual(lightText, darkText)
        XCTAssertNotEqual(lightBackground, darkBackground)
        map.overrideUserInterfaceStyle = .dark
        let darkMarker = try XCTUnwrap(map.delegate?.mapView?(map, viewFor: annotation))
        XCTAssertEqual(darkMarker.tintColor?.resolvedColor(with: darkTrait), UIColor.label.resolvedColor(with: darkTrait))
        XCTAssertNotNil(darkMarker.image, "retained map markers must remain configured after a changed color trait")
    }

    func testMapReservesRoomForFloatingControls() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        controller.render([
            "type": "Map", "props": ["key": "padded-map", "fitToBounds": true,
                "edgePadding": ["top": 40, "bottom": 160, "left": 32, "right": 32]],
            "style": ["width": 320, "height": 480],
            "children": [["type": "MapPolyline", "props": ["geometry": [37.7, -119.5, 37.72, -119.49]]]],
        ])
        controller.view.layoutIfNeeded()
        let map = try XCTUnwrap(find(MKMapView.self, key: "padded-map", below: controller.view))
        for coordinate in [CLLocationCoordinate2D(latitude: 37.7, longitude: -119.5), CLLocationCoordinate2D(latitude: 37.72, longitude: -119.49)] {
            let point = map.convert(coordinate, toPointTo: map)
            XCTAssertGreaterThanOrEqual(point.x, 30)
            XCTAssertLessThanOrEqual(point.x, map.bounds.width - 30)
            XCTAssertGreaterThanOrEqual(point.y, 38)
            XCTAssertLessThanOrEqual(point.y, map.bounds.height - 158)
        }
    }

    func testMapFitRetriesAfterItsViewportIsMeasured() {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render([
            "type": "View",
            "children": [[
                "type": "Map",
                "props": ["key": "map", "fitToBounds": true],
                "style": ["width": 320, "height": 240],
                "children": [[
                    "type": "MapPolyline",
                    "props": ["geometry": [47.0, 11.0, 47.1, 11.2]],
                ]],
            ]],
        ])
        controller.view.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        let map = find(MKMapView.self, key: "map", below: controller.view)

        XCTAssertTrue(
            map?.visibleMapRect.contains(MKMapPoint(CLLocationCoordinate2D(latitude: 47.0, longitude: 11.0))) == true,
            "fitToBounds did not retry after the map received a real viewport"
        )
    }

    func testMapIgnoresBooleanNumericCoordinates() {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render([
            "type": "View",
            "children": [[
                "type": "Map",
                "props": [
                    "key": "boolean-map",
                    "region": [
                        "center": ["latitude": true, "longitude": 11.0],
                        "span": ["latitudeDelta": 1.0, "longitudeDelta": 1.0],
                    ],
                ],
                "style": ["width": 320, "height": 240],
                "children": [[
                    "type": "MapPolyline",
                    "props": ["geometry": [true, 11.0, 47.1, 11.2]],
                ]],
            ]],
        ])
        let map = find(MKMapView.self, key: "boolean-map", below: controller.view)
        XCTAssertEqual(map?.overlays.count, 0, "Boolean map coordinates were treated as numeric")
    }

    func testNativeChartInspectionRetainsSelectionAndClearsReplacedData() throws {
        let svg = CraftNativeSvgView(frame: CGRect(x: 0, y: 0, width: 320, height: 224))
        let points: [[String: Any]] = [
            ["key": "a", "x": 0.1, "y": 0.4, "label": "Nov 1", "rows": [["label": "HRV", "value": "57 ms", "color": "#007aff"]]],
            ["key": "b", "x": 0.9, "y": 0.6, "label": "Nov 7", "rows": [["label": "HRV", "value": "61 ms"]]],
        ]
        let drawing: [String: Any] = ["type": "Svg", "props": ["viewBox": [0, 0, 320, 224], "inspection": ["title": "HRV", "points": points]]]
        svg.drawing = drawing
        XCTAssertTrue(svg.accessibilityTraits.contains(.adjustable))
        svg.accessibilityIncrement()
        XCTAssertEqual(svg.inspection.selectedIndex, 0)
        XCTAssertEqual(svg.accessibilityValue, "Nov 1. HRV: 57 ms")
        svg.accessibilityIncrement()
        XCTAssertEqual(svg.inspection.selectedIndex, 1)
        XCTAssertEqual(svg.accessibilityValue, "Nov 7. HRV: 61 ms")
        svg.drawing = drawing
        XCTAssertEqual(svg.inspection.selectedIndex, 1, "A path repaint discarded the selected reading")
        let image = UIGraphicsImageRenderer(size: svg.bounds.size).image { svg.layer.render(in: $0.cgContext) }
        XCTAssertNotNil(image.cgImage)
        XCTAssertTrue(svg.accessibilityPerformEscape())
        XCTAssertEqual(svg.inspection.selectedIndex, -1)
        svg.accessibilityDecrement()
        XCTAssertEqual(svg.inspection.selectedIndex, 1)
        svg.drawing = ["props": ["viewBox": [0, 0, 320, 224], "inspection": ["title": "Other account", "points": []]]]
        XCTAssertEqual(svg.inspection.selectedIndex, -1)
        XCTAssertFalse(svg.accessibilityTraits.contains(.adjustable))
        XCTAssertNil(svg.accessibilityValue)
    }

    func testNavigationButtonMenuReportsTheChoiceThatWasPicked() {
        var picked: [String] = []
        let menu = CraftNativeScreenController.navigationMenu([
            ["id": "store", "title": "Store", "symbol": "bag"],
            ["id": "", "title": "No id"], ["id": "untitled"],
            ["id": "remove", "title": "Remove", "destructive": true],
            ["id": "locked", "title": "Locked", "disabled": true],
        ]) { picked.append($0) }
        let actions = (menu?.children ?? []).compactMap { $0 as? UIAction }
        XCTAssertEqual(actions.map(\.title), ["Store", "Remove", "Locked"], "A choice without an id or a title was offered")
        XCTAssertEqual(actions.map(\.accessibilityIdentifier), ["nav-menu-store", "nav-menu-remove", "nav-menu-locked"])
        XCTAssertTrue(actions[1].attributes.contains(.destructive))
        XCTAssertTrue(actions[2].attributes.contains(.disabled))
        XCTAssertNil(CraftNativeScreenController.navigationMenu([], chosen: { _ in }), "An empty menu replaced the button's own press")
        XCTAssertNil(CraftNativeScreenController.navigationMenu(nil, chosen: { _ in }))
    }

    func testNativeChartReadingCanAlwaysBePutAway() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let svg = CraftNativeSvgView(frame: CGRect(x: 20, y: 100, width: 320, height: 224))
        window.addSubview(svg)
        svg.drawing = ["type": "Svg", "props": ["viewBox": [0, 0, 320, 224], "inspection": ["title": "HRV", "points": [
            ["key": "a", "x": 0.1, "y": 0.4, "label": "Nov 1", "rows": [["label": "HRV", "value": "57 ms"]]],
            ["key": "b", "x": 0.9, "y": 0.6, "label": "Nov 7", "rows": [["label": "HRV", "value": "61 ms"]]],
        ]]]]
        let watchers = { (window.gestureRecognizers ?? []).filter { $0 is CraftTouchBeganRecognizer }.count }
        svg.inspection.tap(at: CGPoint(x: 30, y: 50))
        XCTAssertEqual(svg.inspection.selectedIndex, 0)
        XCTAssertEqual(watchers(), 1)
        svg.inspection.tap(at: CGPoint(x: 300, y: 50))
        XCTAssertEqual(svg.inspection.selectedIndex, 1, "A tap on another reading did not move the pin")
        XCTAssertEqual(watchers(), 1, "Moving the pin stacked a second window watcher")
        svg.inspection.tap(at: CGPoint(x: 290, y: 120))
        XCTAssertEqual(svg.inspection.selectedIndex, -1, "Tapping the pinned reading again left it open")
        XCTAssertEqual(watchers(), 0)

        svg.inspection.tap(at: CGPoint(x: 30, y: 50))
        svg.inspection.touchBegan(inWindow: CGPoint(x: 60, y: 150))
        XCTAssertEqual(svg.inspection.selectedIndex, 0, "A touch on the chart itself closed its reading")
        svg.inspection.touchBegan(inWindow: CGPoint(x: 60, y: 600))
        XCTAssertEqual(svg.inspection.selectedIndex, -1, "A touch off the chart left the reading open")
        XCTAssertEqual(watchers(), 0)

        svg.inspection.scrub(.began, at: CGPoint(x: 30, y: 50))
        svg.inspection.scrub(.changed, at: CGPoint(x: 300, y: 50))
        XCTAssertEqual(svg.inspection.selectedIndex, 1)
        svg.inspection.scrub(.ended, at: CGPoint(x: 300, y: 50))
        XCTAssertEqual(svg.inspection.selectedIndex, -1, "Lifting the finger after a drag left the reading open")
        XCTAssertEqual(watchers(), 0)
    }

    func testNativeChartKeepsItsNativeTouchOwnershipWithoutAnAppPressHandler() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.render(["type": "Svg", "props": ["testID": "native-reading", "viewBox": [0, 0, 320, 224],
            "inspection": ["title": "HRV", "points": [["x": 0.5, "label": "Today", "rows": [["label": "HRV", "value": "57 ms"]]]]]],
            "style": ["height": 224]])
        controller.view.layoutIfNeeded()
        let chart = try XCTUnwrap(find(CraftNativeSvgView.self, key: "native-reading", below: controller.view))
        XCTAssertTrue(chart.isUserInteractionEnabled)
        XCTAssertTrue(chart.accessibilityTraits.contains(.adjustable))
        chart.accessibilityIncrement()
        XCTAssertEqual(chart.accessibilityValue, "Today. HRV: 57 ms")
    }

    func testNativeChartInspectionRejectsInvalidPositions() {
        let svg = CraftNativeSvgView(frame: CGRect(x: 0, y: 0, width: 320, height: 224))
        svg.inspection.configure(["points": [
            ["x": -1, "label": "Before"], ["x": 2, "label": "After"],
            ["x": "0.5", "label": "Text"], ["x": true, "label": "Boolean"], ["x": Double.nan, "label": "Invalid"],
            ["x": 0.5, "label": "Only", "rows": [["label": "Value", "value": "0"]]],
        ]])
        XCTAssertEqual(svg.inspection.readings.count, 1)
        svg.accessibilityIncrement()
        svg.accessibilityIncrement()
        XCTAssertEqual(svg.inspection.selectedIndex, 0)
        XCTAssertEqual(svg.accessibilityValue, "Only. Value: 0")
    }

    func testSvgIgnoresBooleanNumericGeometry() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.render([
            "type": "View",
            "children": [[
                "type": "Svg",
                "props": ["testID": "boolean-svg", "viewBox": [true, 0, 24, 24]],
                "style": ["width": 40],
            ]],
        ])
        controller.view.layoutIfNeeded()
        let svg = try XCTUnwrap(find(UIView.self, key: "boolean-svg", below: controller.view))
        XCTAssertLessThanOrEqual(svg.frame.height, 1, "Boolean SVG viewBox values were treated as numeric")
    }

    func testSvgGroupsAndTextDrawIntoTheNativeView() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        controller.render([
            "type": "Svg",
            "props": ["key": "svg-text", "viewBox": [0, 0, 24, 24]],
            "style": ["width": 120, "height": 80],
            "children": [[
                "type": "G",
                "props": ["fill": "#2563eb"],
                "children": [[
                    "type": "SvgText",
                    "props": ["x": 12, "y": 14, "textAnchor": "middle", "fontSize": 8],
                    "children": ["STX"],
                ]],
            ]],
        ])
        controller.view.layoutIfNeeded()
        let svg = try XCTUnwrap(find(UIView.self, key: "svg-text", below: controller.view))
        let image = UIGraphicsImageRenderer(size: svg.bounds.size).image { context in
            svg.layer.render(in: context.cgContext)
        }
        let cgImage = try XCTUnwrap(image.cgImage)
        var pixels = [UInt8](repeating: 0, count: cgImage.width * cgImage.height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: cgImage.width, height: cgImage.height,
                bitsPerComponent: 8, bytesPerRow: cgImage.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        }
        let bluePixels = stride(from: 0, to: pixels.count, by: 4).filter { offset in
            pixels[offset + 3] > 20 && pixels[offset + 2] > pixels[offset] + 20
        }
        XCTAssertGreaterThan(bluePixels.count, 5, "SVG group/text did not draw its inherited fill")
    }

    func testADrawingRevealedAfterTheFirstPaintTakesItsShapesInPlace() throws {
        // A chart behind an `:if` (stx): the drawing and its shapes arrive in
        // one batch after the first paint. The shapes were refused as
        // INVALID_PARENT and the screen drawn again from scratch.
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["id": "root-node", "type": "View", "children": [
            ["id": "label-node", "type": "Text", "props": ["testID": "label"], "children": ["Heart rate"]],
        ]])
        let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))

        let reveal = try controller.applyMutation(batch(1, [
            ["op": "createNode", "id": "chart-node", "node": [
                "type": "Svg", "props": ["testID": "chart", "viewBox": [0, 0, 10, 10]], "style": ["width": 40, "height": 40],
            ]],
            ["op": "createNode", "id": "line-node", "node": [
                "type": "Path", "props": ["d": "M0 0L10 10", "geometry": [["M", 0, 0], ["L", 10, 10]], "stroke": "#ff0000"],
            ]],
            ["op": "insertChild", "parentId": "chart-node", "childId": "line-node", "index": 0],
            ["op": "insertChild", "parentId": "root-node", "childId": "chart-node", "index": 1],
        ]))
        XCTAssertFalse(reveal.requiresFullRender)
        XCTAssertEqual(reveal.affectedNodeIds, ["chart-node", "root-node"])
        let chart = try XCTUnwrap(find(UIView.self, key: "chart", below: controller.view))
        XCTAssertEqual(String(describing: type(of: chart)), "CraftNativeSvgView")
        XCTAssertTrue(label === find(UILabel.self, key: "label", below: controller.view))

        // A shape's new outline redraws its drawing, which stays the same view.
        _ = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "line-node", "patch": ["props": ["d": "M0 10L10 0", "geometry": [["M", 0, 10], ["L", 10, 0]]]]],
        ]))
        XCTAssertTrue(chart === find(UIView.self, key: "chart", below: controller.view))
    }

    func testMutationValidationIsAtomicAndDeterministic() throws {
        let document = CraftNativeMutationDocument()
        XCTAssertThrowsError(try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
            ["op": "removeNode", "id": "missing"],
        ]))) { error in
            XCTAssertEqual(error as? CraftNativeMutationFailure, CraftNativeMutationFailure(
                "UNKNOWN_NODE", "node missing does not exist", operationIndex: 1
            ))
        }
        XCTAssertEqual(document.revision, 0)

        _ = try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
        ]))
        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "updateNode", "id": "root", "patch": ["type": "Text"]],
        ]))) { error in
            XCTAssertEqual(error as? CraftNativeMutationFailure, CraftNativeMutationFailure(
                "INVALID_PATCH", "unsupported patch field type", operationIndex: 0
            ))
        }
        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "removeNode", "id": "root"],
        ], version: 2, baseRevision: 1))) { error in
            XCTAssertEqual((error as? CraftNativeMutationFailure)?.code, "UNSUPPORTED_VERSION")
        }
        XCTAssertEqual(document.revision, 1)
    }

    func testMutationRejectsInvalidTreeShapesWithoutAdvancingRevision() throws {
        let document = CraftNativeMutationDocument()
        _ = try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
        ]))

        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "createNode", "id": "orphan", "node": ["type": "Text"]],
        ]))) { error in
            XCTAssertEqual(error as? CraftNativeMutationFailure, CraftNativeMutationFailure(
                "INVALID_TREE", "all nodes must be reachable from the root"
            ))
        }
        XCTAssertEqual(document.revision, 1)
        XCTAssertNil(document.node("orphan"))

        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "createNode", "id": "parent", "node": ["type": "View"]],
            ["op": "insertChild", "parentId": "parent", "childId": "root", "index": 0],
        ]))) { error in
            XCTAssertEqual(error as? CraftNativeMutationFailure, CraftNativeMutationFailure(
                "INVALID_TREE", "root node must not have a parent"
            ))
        }
        XCTAssertEqual(document.revision, 1)
        XCTAssertNil(document.node("parent"))

        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "createNode", "id": "child", "node": ["type": "Text"]],
            ["op": "insertChild", "parentId": "root", "childId": "child", "index": 2],
        ]))) { error in
            XCTAssertEqual((error as? CraftNativeMutationFailure)?.code, "INVALID_INDEX")
            XCTAssertEqual((error as? CraftNativeMutationFailure)?.operationIndex, 1)
        }
        XCTAssertEqual(document.revision, 1)
        XCTAssertNil(document.node("child"))

        XCTAssertThrowsError(try document.apply(batch(2, [
            ["op": "removeNode", "id": "root"],
        ], baseRevision: 0))) { error in
            XCTAssertEqual((error as? CraftNativeMutationFailure)?.code, "REVISION_MISMATCH")
            XCTAssertNil((error as? CraftNativeMutationFailure)?.operationIndex)
        }
        XCTAssertEqual(document.revision, 1)
    }

    func testFlatListRecyclesTenThousandKeyedRowsAndKeepsItsViewport() {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let rows: [[String: Any]] = (0..<10_000).map { index in
            ["id": "row-\(index)", "type": "Text", "children": ["Row \(index)"]]
        }
        var rendered: [String: UIView] = [:]
        var renderCount = 0
        let render: CraftNativeFlatList.RenderItem = { node, identity, previous in
            renderCount += 1
            if let previous = previous { return previous }
            let label = UILabel()
            label.text = (node["children"] as? [String])?.first
            rendered[identity] = label
            return label
        }

        list.apply(
            nodes: rows,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: nil
        )
        list.layoutIfNeeded()
        XCTAssertEqual(list.numberOfItems(inSection: 0), 10_000)
        XCTAssertGreaterThan(renderCount, 0)
        XCTAssertLessThan(renderCount, 100)

        list.contentOffset = CGPoint(x: 0, y: 240)
        list.layoutIfNeeded()
        let retainedAnchor = list.visibleItemIdentities.first
        let moved = [rows[1], rows[0]] + Array(rows.dropFirst(2))
        list.apply(
            nodes: moved,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: nil
        )
        list.layoutIfNeeded()
        XCTAssertEqual(list.numberOfItems(inSection: 0), 10_000)
        XCTAssertNotNil(retainedAnchor)
        XCTAssertTrue(retainedAnchor.map(list.visibleItemIdentities.contains) ?? false)
        XCTAssertLessThan(rendered.count, 100)
    }

    func testFlatListDoesNotPrepareDuplicateRowsOrReapplyUnchangedSnapshots() {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        XCTAssertFalse(list.isPrefetchingEnabled, "a keyed row owns one native view; speculative cells must not take it")
        let rows: [[String: Any]] = (0..<200).map { ["id": "row-\($0)", "type": "Text", "children": ["Row \($0)"]] }
        var renders = 0
        let render: CraftNativeFlatList.RenderItem = { node, _, previous in
            renders += 1
            let label = (previous as? UILabel) ?? UILabel()
            label.text = (node["children"] as? [String])?.first
            return label
        }
        func apply() {
            list.apply(nodes: rows, horizontal: false, columns: 1, inverted: false, endReachedThreshold: 0.1, renderItem: render, recycleItem: { _ in }, removeItem: { _ in }, endReached: nil)
            list.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        apply()
        list.contentOffset = CGPoint(x: 0, y: 180)
        list.layoutIfNeeded()
        let before = renders
        let offset = list.contentOffset
        for _ in 0..<5 { apply() }
        XCTAssertEqual(renders, before, "an unrelated screen update must not rebuild cells or interrupt scrolling")
        XCTAssertEqual(list.contentOffset, offset)
        list.discardAll()
        list.apply(nodes: [], horizontal: false, columns: 1, inverted: false, endReachedThreshold: 0.1, renderItem: render, recycleItem: { _ in }, removeItem: { _ in }, endReached: nil)
        list.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertEqual(list.numberOfItems(inSection: 0), 0, "a recycled list rebound empty must clear its old UIKit snapshot")
    }

    /// A screen keeps one view per row, so a second cell UIKit prepares for a
    /// row on screen (a prefetch, an update) takes that view from the cell
    /// showing it. That cell stayed on screen at the row's height with nothing
    /// in it (HQ's Discover: a blank card where the search and chips were, a
    /// gap between two people).
    func testFlatListRowsOnScreenTakeTheirViewsBackFromASecondCell() throws {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let rows: [[String: Any]] = (0..<6).map { ["id": "row-\($0)", "type": "Text", "children": ["Row \($0)"]] }
        var views: [String: UIView] = [:]
        let render: CraftNativeFlatList.RenderItem = { node, identity, _ in
            if let view = views[identity] { return view }
            let label = UILabel()
            label.text = (node["children"] as? [String])?.first
            views[identity] = label
            return label
        }
        list.apply(nodes: rows, horizontal: false, columns: 1, inverted: false, endReachedThreshold: 0.1, renderItem: render, recycleItem: { _ in }, removeItem: { _ in }, endReached: nil)
        list.layoutIfNeeded()
        XCTAssertTrue(list.visibleRowsShowTheirViews)
        let shown = try XCTUnwrap(list.cellForItem(at: IndexPath(item: 0, section: 0)))
        XCTAssertTrue(try XCTUnwrap(views["row-0"]).isDescendant(of: shown))

        let second = try XCTUnwrap(list.dataSource?.collectionView(list, cellForItemAt: IndexPath(item: 0, section: 0)))
        XCTAssertFalse(second === shown)
        XCTAssertTrue(try XCTUnwrap(views["row-0"]).isDescendant(of: second), "the row's one view went to the second cell")
        XCTAssertFalse(list.visibleRowsShowTheirViews, "the cell on screen lost it")

        list.setNeedsLayout()
        list.layoutIfNeeded()
        XCTAssertTrue(list.visibleRowsShowTheirViews)
        XCTAssertTrue(try XCTUnwrap(views["row-0"]).isDescendant(of: shown), "the cell on screen has its row back")
    }

    /// The accessory beside the tab pill (HQ's Messages button) stays drawn
    /// while one screen hands over to the next: taken off when a screen went
    /// away, the pill stretched across the bar and back while the next screen
    /// (Messages opened from it, Me opened for the first time) started up.
    func testTheTabAccessoryStaysWhileTheNextScreenStartsAndGoesWhenItIsNotWanted() throws {
        let chrome = CraftChrome.shared
        let accessory = #"{"path":"/m/messages","title":"Messages","symbol":"bubble.left"}"#
        func settle(until done: () -> Bool = { false }) {
            let deadline = Date().addingTimeInterval(1)
            while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        }
        // The fixture's script draws its screen as it loads; that lands before
        // each step, so a step never races a draw (the order once depended on
        // how warm the shared virtual machine was).
        func screen() -> CraftNativeScreenController {
            let controller = CraftNativeScreenController(config: CraftConfig())
            controller.loadViewIfNeeded()
            settle()
            return controller
        }
        func declare(_ controller: CraftNativeScreenController, _ json: String, until done: @escaping () -> Bool) {
            controller.evaluateScript("craftNativePostMessage(JSON.stringify({ type: 'NAVIGATION_SET_OPTIONS', payload: { tabAccessory: \(json) } }))")
            settle(until: done)
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let stack = UINavigationController()
        window.rootViewController = stack
        window.makeKeyAndVisible()
        defer { window.isHidden = true; chrome.updateTabAccessory(nil) }

        // Handing over: a screen going away gives its accessory up without
        // taking it off; only one nobody claims comes off.
        let owner = NSObject()
        chrome.updateTabAccessory(["path": "/m/messages", "title": "Messages"], owner: owner)
        chrome.clearUnclaimedTabAccessory()
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages", "a claimed accessory stays")
        chrome.releaseTabAccessory(ownedBy: NSObject())
        chrome.clearUnclaimedTabAccessory()
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages", "only its owner gives it up")
        chrome.releaseTabAccessory(ownedBy: owner)
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages", "kept while the next screen starts")
        chrome.clearUnclaimedTabAccessory()
        XCTAssertNil(chrome.tabAccessory)

        let today = screen()
        stack.setViewControllers([today], animated: false)
        stack.view.layoutIfNeeded()
        declare(today, accessory) { chrome.tabAccessory != nil }
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages")

        // The next screen asked for the same as its script started: one
        // accessory all along, through the push.
        let messages = screen()
        declare(messages, accessory) { true }
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages", "a screen not on top changes nothing yet")
        stack.pushViewController(messages, animated: false)
        stack.view.layoutIfNeeded()
        settle()
        XCTAssertEqual(chrome.tabAccessory?.id, "/m/messages")

        // A screen that drew without one takes it off.
        let bare = screen()
        stack.pushViewController(bare, animated: false)
        stack.view.layoutIfNeeded()
        settle { chrome.tabAccessory == nil }
        XCTAssertNil(chrome.tabAccessory, "a screen that drew without one wants none")

        // An explicit no takes it off at once.
        let again = screen()
        stack.setViewControllers([again], animated: false)
        stack.view.layoutIfNeeded()
        declare(again, accessory) { chrome.tabAccessory != nil }
        XCTAssertNotNil(chrome.tabAccessory)
        declare(again, "null") { chrome.tabAccessory == nil }
        XCTAssertNil(chrome.tabAccessory)
    }

    func testFlatListForwardsScrollAndMomentumCallbacks() {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 160)
        var scrollCount = 0
        var beginDragCount = 0
        var endDragCount = 0
        var momentumBeginCount = 0
        var momentumEndCount = 0
        list.onScrollEvent = { _ in scrollCount += 1 }
        list.onScrollBeginDrag = { _ in beginDragCount += 1 }
        list.onScrollEndDrag = { _ in endDragCount += 1 }
        list.onMomentumScrollBegin = { _ in momentumBeginCount += 1 }
        list.onMomentumScrollEnd = { _ in momentumEndCount += 1 }
        let rows = (0..<20).map { index in
            ["id": "row-\(index)", "type": "Text", "children": ["Row \(index)"]] as [String: Any]
        }
        let render: CraftNativeFlatList.RenderItem = { _, _, previous in previous ?? UILabel() }
        list.apply(
            nodes: rows,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: nil
        )
        list.layoutIfNeeded()
        list.scrollViewWillBeginDragging(list)
        list.scrollViewDidScroll(list)
        list.scrollViewDidEndDragging(list, willDecelerate: true)
        list.scrollViewWillBeginDecelerating(list)
        list.scrollViewDidEndDecelerating(list)
        XCTAssertEqual(scrollCount, 1)
        XCTAssertEqual(beginDragCount, 1)
        XCTAssertEqual(endDragCount, 1)
        XCTAssertEqual(momentumBeginCount, 1)
        XCTAssertEqual(momentumEndCount, 1)
    }

    /// A row's own side margins inset it in the list, as a column's child is
    /// inset (HQ's Discover results ran to the screen's edges).
    func testFlatListRowsKeepTheirOwnSideMargins() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let row: (String, [String: Any]) -> [String: Any] = { key, style in
            ["id": key, "type": "View", "props": ["key": key], "style": style, "children": [["type": "Text", "children": ["Row"]]]]
        }
        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list"],
            "style": ["flex": 1],
            "children": [
                row("card", ["marginTop": 12, "marginHorizontal": 16, "padding": 16, "backgroundColor": "#ffffff"]),
                row("first", ["overflow": "hidden", "marginHorizontal": 16, "backgroundColor": "#ffffff", "borderTopLeftRadius": 10, "borderTopRightRadius": 10]),
                row("next", ["overflow": "hidden", "marginHorizontal": 16, "backgroundColor": "#ffffff"]),
            ],
        ]]))
        controller.view.layoutIfNeeded()
        let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "list", below: controller.view))
        list.layoutIfNeeded()
        for key in ["card", "first", "next"] {
            let view = try XCTUnwrap(find(UIView.self, key: key, below: list), key)
            let frame = view.convert(view.bounds, to: list)
            XCTAssertEqual(frame.minX, 16, accuracy: 0.5, "\(key) left inset")
            XCTAssertEqual(frame.maxX, list.bounds.width - 16, accuracy: 0.5, "\(key) right inset")
        }
        let card = try XCTUnwrap(find(UIView.self, key: "card", below: list))
        XCTAssertEqual(card.convert(card.bounds, to: list).minY, 12, accuracy: 0.5, "the card's top margin")

        // A style update moves the same row in place.
        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list"],
            "style": ["flex": 1],
            "children": [row("next", ["overflow": "hidden", "marginHorizontal": 24, "backgroundColor": "#ffffff"])],
        ]]))
        // A snapshot applied while the last one finishes lands a turn later.
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        controller.view.layoutIfNeeded()
        list.layoutIfNeeded()
        let next = try XCTUnwrap(find(UIView.self, key: "next", below: list))
        XCTAssertEqual(next.convert(next.bounds, to: list).minX, 24, accuracy: 0.5)
        XCTAssertEqual(next.convert(next.bounds, to: list).maxX, list.bounds.width - 24, accuracy: 0.5)
    }

    /// Rows that share a key are told apart by a suffix, `#1` for the second.
    /// A row whose own key was that same text got the same identity, and the
    /// list builds a table that traps on a repeated one: three tags keyed
    /// `run`, `run` and `run#1` ended the process. Keys are data.
    func testListRowsWhoseKeysCollideWithTheSuffixOfARepeatAreAllDrawn() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func rows(_ keys: [String]) -> [String: Any] {
            document([[
                "type": "FlatList", "props": ["key": "tags"], "style": ["height": 400],
                "children": keys.enumerated().map { index, key in
                    ["type": "Text", "props": ["key": key, "accessibilityLabel": "row \(index)"], "style": ["height": 40], "children": ["\(index): \(key)"]] as [String: Any]
                },
            ]])
        }
        for keys in [["run", "run", "run#1"], ["run#1", "run", "run"], ["a", "a", "a", "a#1", "a#2", "a#1#1"], ["index:1", "", "index:1#1"]] {
            controller.render(rows(keys))
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            window.layoutIfNeeded()
            let list = try XCTUnwrap(find(UICollectionView.self, key: "tags", below: controller.view))
            list.layoutIfNeeded()
            XCTAssertEqual(list.numberOfItems(inSection: 0), keys.count, "\(keys)")
            for index in keys.indices {
                XCTAssertNotNil(labelled("row \(index)", below: list), "row \(index) of \(keys) was not drawn")
            }
        }
    }

    private func labelled(_ label: String, below view: UIView) -> UIView? {
        if view.accessibilityLabel == label { return view }
        for child in view.subviews {
            if let match = labelled(label, below: child) { return match }
        }
        return nil
    }

    /// SMIL path keyframes (stx `Animate`: HQ's moving exercise figures)
    /// play between the frames either side of now, at their key times.
    func testSvgKeyframesPlayBetweenTheirKeyTimes() throws {
        let props: [String: Any] = [
            "attributeName": "d", "duration": 2, "repeatCount": "indefinite",
            "frames": [[0, 0, 0, 1, 10, 0], [0, 0, 0, 1, 20, 10], [0, 0, 0, 1, 10, 0]],
            "frameTimes": [0, 0.25, 1],
        ]
        func outline(_ at: CFTimeInterval, _ props: [String: Any] = props) -> [CGFloat]? {
            CraftNativeSvgView.keyframe(props, at: at)?.compactMap { ($0 as? CGFloat) ?? ($0 as? NSNumber).map { CGFloat(truncating: $0) } }
        }
        XCTAssertEqual(outline(0), [0, 0, 0, 1, 10, 0])
        // Half way to the second key time (0.25 of 2 s).
        XCTAssertEqual(outline(0.25), [0, 0, 0, 1, 15, 5])
        XCTAssertEqual(outline(0.5), [0, 0, 0, 1, 20, 10])
        // A repetition later, the same.
        XCTAssertEqual(outline(2.25), [0, 0, 0, 1, 15, 5])
        var once = props
        once["repeatCount"] = 1
        XCTAssertNil(outline(2.25, once), "a finished animation draws the shape's own outline")
        var other = props
        other["attributeName"] = "cx"
        XCTAssertNil(outline(0.25, other))
        // Different commands cannot be blended: the earlier frame holds.
        XCTAssertEqual(CraftNativeSvgView.interpolate([0, 0, 0, 1, 1, 1], [0, 0, 0, 2, 1, 1, 2, 2, 3, 3], 0.5), [0, 0, 0, 1, 1, 1])
        XCTAssertEqual(CraftNativeSvgView.interpolate([0, 0, 0, 3, 2, 2, 4, 4], [0, 2, 2, 3, 4, 4, 6, 6], 0.5), [0, 1, 1, 3, 3, 3, 5, 5])
    }

    /// A shape takes its `Animate` as a child through the mutation protocol,
    /// so an exercise row's keyframes arrive without drawing the screen again.
    func testAShapeTakesItsAnimationAsAChild() throws {
        let document = CraftNativeMutationDocument()
        let result = try document.apply(batch(1, [
            ["op": "createNode", "id": "root", "root": true, "node": ["type": "View"]],
            ["op": "createNode", "id": "art", "node": ["type": "Svg"]],
            ["op": "createNode", "id": "limb", "node": ["type": "Path", "props": ["geometry": [0, 0, 0, 1, 1, 1]]]],
            ["op": "createNode", "id": "move", "node": ["type": "Animate", "props": ["attributeName": "d", "duration": 1, "frames": [[0, 0, 0, 1, 1, 1], [0, 0, 0, 1, 2, 2]]]]],
            ["op": "insertChild", "parentId": "root", "childId": "art", "index": 0],
            ["op": "insertChild", "parentId": "art", "childId": "limb", "index": 0],
            ["op": "insertChild", "parentId": "limb", "childId": "move", "index": 0],
        ]))
        XCTAssertNotNil(result.document)
        XCTAssertEqual(document.parentId(of: "move"), "limb")
    }

    func testAnimatedSvgAsksForFramesOnlyWhileOnScreen() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        let figure: (String, Bool) -> [String: Any] = { key, moving in
            let animate: [String: Any] = ["id": "\(key)-move", "type": "Animate", "props": ["attributeName": "d", "duration": 2.4, "frames": [[0, 0, 0, 1, 10, 0], [0, 0, 0, 1, 20, 10]], "frameTimes": [0, 1]]]
            let limb: [String: Any] = ["id": "\(key)-limb", "type": "Path", "props": ["geometry": [0, 0, 0, 1, 10, 0]], "children": moving ? [animate] : []]
            return ["id": key, "type": "Svg", "props": ["key": key, "viewBox": [0, 0, 128, 128]], "style": ["width": 48, "height": 48], "children": [limb]]
        }
        controller.render(document([figure("moving", true), figure("still", false)]))
        controller.view.layoutIfNeeded()
        let moving = try XCTUnwrap(find(CraftNativeSvgView.self, key: "moving", below: controller.view))
        let still = try XCTUnwrap(find(CraftNativeSvgView.self, key: "still", below: controller.view))
        XCTAssertEqual(moving.isAnimating, !UIAccessibility.isReduceMotionEnabled)
        XCTAssertFalse(still.isAnimating, "a drawing without keyframes asks for no frames")
        if !UIAccessibility.isReduceMotionEnabled { XCTAssertTrue(CraftNativeFrameClock.shared.isRunning) }
        moving.isHidden = true
        XCTAssertFalse(moving.isAnimating)
        moving.isHidden = false
        moving.removeFromSuperview()
        XCTAssertFalse(moving.isAnimating, "out of the window, no frames")
    }

    /// A tab opened for the first time mounts in the window. The bar its
    /// script asks for before it has appeared (HQ's Me: a title, a large
    /// title) is in place from the first frame; once the screen has appeared,
    /// a change to the bar animates as before.
    func testABarAskedForBeforeTheScreenAppearsDoesNotSlideIn() throws {
        let window = try hostWindow()
        let screen = CraftNativeScreenController(config: CraftConfig())
        let stack = UINavigationController(rootViewController: screen)
        stack.setNavigationBarHidden(true, animated: false)
        window.rootViewController = stack
        defer { window.isHidden = true }
        screen.loadViewIfNeeded()
        window.makeKeyAndVisible()
        stack.view.layoutIfNeeded()
        if screen.view.window != nil, !screen.animatesNavigationBarChanges {
            screen.evaluateScript("craftNativePostMessage(JSON.stringify({ type: 'NAVIGATION_SET_OPTIONS', payload: { title: 'Me', largeTitle: true } }))")
            XCTAssertFalse(stack.isNavigationBarHidden, "the bar it asked for")
            XCTAssertTrue(stack.navigationBar.layer.animationKeys()?.isEmpty ?? true, "there, not sliding in")
        }
        screen.viewDidAppear(false)
        XCTAssertTrue(screen.animatesNavigationBarChanges, "after appearing, a change animates")
    }

    func testFlatListScrollIndicatorsAndBounceAxesFollowProps() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "FlatList",
            "props": [
                "key": "list",
                "horizontal": true,
                "showsVerticalScrollIndicator": false,
                "showsHorizontalScrollIndicator": true,
                "alwaysBounceVertical": true,
                "alwaysBounceHorizontal": false,
            ],
            "children": [["id": "row", "type": "Text", "children": ["Row"]]],
        ]]))

        let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "list", below: controller.view))
        XCTAssertFalse(list.showsVerticalScrollIndicator)
        XCTAssertTrue(list.showsHorizontalScrollIndicator)
        XCTAssertTrue(list.alwaysBounceVertical)
        XCTAssertFalse(list.alwaysBounceHorizontal)

        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list"],
            "children": [["id": "row", "type": "Text", "children": ["Row"]]],
        ]]))
        XCTAssertTrue(list.showsVerticalScrollIndicator)
        XCTAssertTrue(list.showsHorizontalScrollIndicator)
        XCTAssertTrue(list.alwaysBounceVertical)
        XCTAssertFalse(list.alwaysBounceHorizontal)
    }

    func testFlatListPagingFollowsProps() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list", "pagingEnabled": true],
            "children": [["id": "row", "type": "Text", "children": ["Row"]]],
        ]]))
        let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "list", below: controller.view))
        XCTAssertTrue(list.isPagingEnabled)

        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list"],
            "children": [["id": "row", "type": "Text", "children": ["Row"]]],
        ]]))
        XCTAssertFalse(list.isPagingEnabled)
    }

    func testFlatListScrollTargetIsAccepted() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "FlatList",
            "props": ["key": "list", "scrollTarget": ["id": "row", "animated": false, "key": "first"]],
            "children": [["id": "row", "type": "Text", "props": ["testID": "row"], "children": ["Row"]]],
        ]]))
        let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "list", below: controller.view))
        list.layoutIfNeeded()
        XCTAssertTrue(list.contentOffset.x.isFinite)
        XCTAssertTrue(list.contentOffset.y.isFinite)
    }

    /// A row as tall as a multi-paragraph reply or a card: far past the 44pt
    /// estimate rows start from.
    private final class TallRow: UIView {
        let height: CGFloat
        init(height: CGFloat) {
            self.height = height
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }
        override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: height) }
        override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width, height: height) }
    }

    private func tallRowList(height: CGFloat = 480) -> (CraftNativeFlatList, UIWindow, ([[String: Any]]) -> Void) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: height))
        let list = CraftNativeFlatList()
        list.frame = window.bounds
        list.contentInsetAdjustmentBehavior = .never
        list.setContentContainerStyle(["paddingBottom": 16])
        window.addSubview(list)
        window.isHidden = false
        var views: [String: UIView] = [:]
        let render: CraftNativeFlatList.RenderItem = { node, identity, _ in
            if let view = views[identity] { return view }
            let props = node["props"] as? [String: Any] ?? [:]
            let view = TallRow(height: CGFloat((props["height"] as? NSNumber)?.doubleValue ?? 44))
            views[identity] = view
            return view
        }
        let apply: ([[String: Any]]) -> Void = { rows in
            list.apply(nodes: rows, horizontal: false, columns: 1, inverted: false, endReachedThreshold: 0.1, renderItem: render, recycleItem: { _ in }, removeItem: { _ in }, endReached: nil)
        }
        return (list, window, apply)
    }

    private func tallRows(_ count: Int, height: Double = 320) -> [[String: Any]] {
        (0..<count).map { ["id": "row-\($0)", "type": "View", "props": ["testID": "row-\($0)", "height": height]] }
    }

    private func settle(_ list: CraftNativeFlatList, seconds: TimeInterval = 0.3) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        list.layoutIfNeeded()
    }

    private func assertAtTrueEnd(_ list: CraftNativeFlatList, lastRow: Int, rowHeight: CGFloat, file: StaticString = #filePath, line: UInt = #line) throws {
        let bottom = max(-list.adjustedContentInset.top, list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height)
        XCTAssertEqual(list.contentOffset.y, bottom, accuracy: 0.5, "the list stopped short of its end", file: file, line: line)
        let last = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: lastRow, section: 0)), file: file, line: line)
        XCTAssertEqual(last.frame.height, rowHeight, accuracy: 0.5, "the last row measured itself", file: file, line: line)
        // The last row's bottom sits just above the bottom padding, on screen.
        XCTAssertEqual(last.frame.maxY + list.adjustedContentInset.bottom, list.contentOffset.y + list.bounds.height, accuracy: 0.5, file: file, line: line)
    }

    /// HQ's chat: one render appends tall replies and moves the target to the
    /// new last row. Aimed before the snapshot landed, the list went to the
    /// old end; aimed from 44pt estimates, it stopped short of the real one.
    func testFlatListScrollTargetReachesTheTrueEndOfTallRowsAddedWithIt() throws {
        let (list, window, apply) = tallRowList()
        defer { window.isHidden = true }
        apply(tallRows(3))
        list.setScrollTarget(["id": "row-2", "animated": false])
        settle(list)
        try assertAtTrueEnd(list, lastRow: 2, rowHeight: 320)

        apply(tallRows(24))
        list.setScrollTarget(["id": "row-23", "animated": false])
        settle(list)
        XCTAssertEqual(list.numberOfItems(inSection: 0), 24)
        try assertAtTrueEnd(list, lastRow: 23, rowHeight: 320)
    }

    /// A target set while a second update waits behind the one landing aims
    /// at the rows of that second update.
    func testFlatListScrollTargetWaitsForAQueuedUpdate() throws {
        let (list, window, apply) = tallRowList()
        defer { window.isHidden = true }
        apply(tallRows(2))
        apply(tallRows(18))
        list.setScrollTarget(["id": "row-17", "animated": false])
        settle(list)
        XCTAssertEqual(list.numberOfItems(inSection: 0), 18)
        try assertAtTrueEnd(list, lastRow: 17, rowHeight: 320)
    }

    /// An animated scroll to the last row lands on the true end too.
    func testFlatListAnimatedScrollTargetLandsOnTheTrueEnd() throws {
        let (list, window, apply) = tallRowList()
        defer { window.isHidden = true }
        apply(tallRows(2))
        settle(list)
        apply(tallRows(16, height: 260))
        list.setScrollTarget(["id": "row-15", "animated": true])
        settle(list, seconds: 1.2)
        try assertAtTrueEnd(list, lastRow: 15, rowHeight: 260)
    }

    /// A row near the end cannot come to the top; the list stops at its true
    /// end. A row that can still comes to the top, as before.
    func testFlatListScrollTargetNearTheEndStopsAtTheTrueEnd() throws {
        // Taller than the last two rows: the second to last cannot reach the top.
        let (list, window, apply) = tallRowList(height: 800)
        defer { window.isHidden = true }
        apply(tallRows(2))
        settle(list)
        apply(tallRows(20))
        list.setScrollTarget(["id": "row-4", "animated": false])
        settle(list)
        let fourth = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 4, section: 0)))
        XCTAssertEqual(list.contentOffset.y, fourth.frame.minY - list.adjustedContentInset.top, accuracy: 0.5)

        list.setScrollTarget(["id": "row-18", "animated": false])
        settle(list)
        try assertAtTrueEnd(list, lastRow: 19, rowHeight: 320)
    }

    /// The end is held only until the finger takes the list.
    func testFlatListStopsHoldingTheEndOnceTheUserDrags() throws {
        let (list, window, apply) = tallRowList()
        defer { window.isHidden = true }
        apply(tallRows(2))
        settle(list)
        apply(tallRows(12))
        list.setScrollTarget(["id": "row-11", "animated": false])
        // Once the target lands, before the passes that check the end again.
        let deadline = Date().addingTimeInterval(1)
        while list.contentOffset.y < 1, Date() < deadline { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01)) }
        XCTAssertGreaterThan(list.contentOffset.y, 1000)
        list.scrollViewWillBeginDragging(list)
        list.contentOffset = CGPoint(x: 0, y: 100)
        settle(list)
        XCTAssertEqual(list.contentOffset.y, 100, accuracy: 0.5, "a correction fought the finger")
    }

    func testFlatListRefreshControlForwardsAndTracksControlledState() {
        let list = CraftNativeFlatList()
        // A refresh control only begins refreshing inside a window.
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        list.frame = window.bounds
        window.addSubview(list)
        window.isHidden = false
        defer { window.isHidden = true }
        var refreshCount = 0
        list.setRefreshHandler({ refreshCount += 1 }, refreshing: false)

        let control = try! XCTUnwrap(list.refreshControl)
        control.sendActions(for: .valueChanged)
        XCTAssertEqual(refreshCount, 1)

        list.setRefreshHandler({ refreshCount += 1 }, refreshing: true)
        XCTAssertTrue(control.isRefreshing)
        list.setRefreshAppearance(["tintColor": "#22c55e"])
        XCTAssertEqual(control.tintColor, UIColor(hex: "#22c55e"))
        list.setRefreshAppearance([:])
        XCTAssertNil(control.tintColor)
        list.setRefreshHandler({ refreshCount += 1 }, refreshing: false)
        XCTAssertFalse(control.isRefreshing)
        list.setRefreshHandler(nil, refreshing: false)
        XCTAssertNil(list.refreshControl)
    }

    func testAnUnchangedRenderDoesNotEndAPullBeforeTheScriptCanAnswer() throws {
        for type in ["ScrollView", "FlatList"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }
            func screen(_ refreshing: Bool, _ label: String = "People") -> [String: Any] {
                document([[
                    "type": type, "props": ["key": "pull", "refreshing": refreshing, "accessibilityLabel": label],
                    "events": ["onRefresh": "refresh-people"],
                    "children": [["type": "Text", "children": ["People"]]],
                ]])
            }
            controller.render(screen(false))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)
            control.beginRefreshing()
            XCTAssertTrue(control.isRefreshing)
            control.sendActions(for: .valueChanged)
            // A layout or another signal can render the original false value
            // before the script thread handles the native refresh event.
            controller.render(screen(false, "People updated"))
            XCTAssertTrue(control.isRefreshing, "\(type) ended the pull before its event was answered")
            XCTAssertTrue(scroll === find(UIScrollView.self, key: "pull", below: controller.view))
            controller.render(screen(true))
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            XCTAssertTrue(control.isRefreshing, "\(type) lost the script's controlled acknowledgement")
            controller.render(screen(false))
            XCTAssertFalse(control.isRefreshing, "\(type) did not stop after the controlled refresh completed")
            // A synchronous handler can finish before the queued fallback.
            control.beginRefreshing()
            control.sendActions(for: .valueChanged)
            controller.render(screen(true))
            controller.render(screen(false))
            XCTAssertFalse(control.isRefreshing, "\(type) ignored synchronous completion")
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    func testAnimatedRefreshIndicatorFinishesOneCycleWithoutHoldingAnAlreadySlowRefresh() throws {
        let duration: TimeInterval = 0.6
        for type in ["ScrollView", "FlatList"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }
            let animate: [String: Any] = [
                "id": "move", "type": "Animate",
                "props": ["attributeName": "d", "duration": duration, "frames": [[0, 0, 0, 1, 10, 0], [0, 0, 0, 1, 20, 10]], "frameTimes": [0, 1]],
            ]
            let path: [String: Any] = ["id": "limb", "type": "Path", "props": ["geometry": [0, 0, 0, 1, 10, 0]], "children": [animate]]
            let drawing: [String: Any] = ["id": "figure", "type": "Svg", "props": ["refreshIndicator": true], "children": [path]]
            func screen(_ refreshing: Bool) -> [String: Any] {
                document([[
                    "type": type, "props": ["key": "pull", "refreshing": refreshing],
                    "events": ["onRefresh": "refresh-people"],
                    "children": [drawing, ["type": "Text", "children": [refreshing ? "Loading" : "Updated"]]],
                ]])
            }
            controller.render(screen(false))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)
            control.beginRefreshing()
            let pulledAt = ProcessInfo.processInfo.systemUptime
            control.sendActions(for: .valueChanged)
            controller.render(screen(true))
            controller.render(screen(false))
            XCTAssertEqual(control.isRefreshing, !UIAccessibility.isReduceMotionEnabled, "\(type) ended a fast refresh before its first animation cycle")
            // Wait for the main run loop to deliver the presentation timer.
            // A loaded simulator can miss a fixed 200 ms scheduling margin.
            let settleBy = Date().addingTimeInterval(3)
            while control.isRefreshing && Date() < settleBy {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            XCTAssertFalse(control.isRefreshing, "\(type) kept the figure after the first cycle")
            if !UIAccessibility.isReduceMotionEnabled {
                XCTAssertGreaterThanOrEqual(ProcessInfo.processInfo.systemUptime - pulledAt, duration - 0.02)
            }

            controller.render(screen(true))
            RunLoop.main.run(until: Date().addingTimeInterval(duration + 0.2))
            XCTAssertTrue(control.isRefreshing, "\(type) left while the request was still running")
            controller.render(screen(false))
            XCTAssertFalse(control.isRefreshing, "\(type) delayed a refresh that had already played a full cycle")
        }
    }

    func testAnUnansweredPullEndsAndRemovingItsHandlerClearsTheControl() throws {
        for type in ["ScrollView", "FlatList"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }
            func screen(_ handlesRefresh: Bool) -> [String: Any] {
                document([[
                    "type": type, "props": ["key": "pull", "refreshing": false],
                    "events": handlesRefresh ? ["onRefresh": "refresh-people"] : [:],
                    "children": [["type": "Text", "children": ["People"]]],
                ]])
            }
            controller.render(screen(true))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)
            control.beginRefreshing()
            control.sendActions(for: .valueChanged)
            turnMainRunLoop { !control.isRefreshing }
            XCTAssertFalse(control.isRefreshing, "\(type) left an unanswered pull spinning")
            control.beginRefreshing()
            control.sendActions(for: .valueChanged)
            controller.render(screen(false))
            XCTAssertFalse(control.isRefreshing, "\(type) kept refreshing after removing its handler")
            XCTAssertNil(scroll.refreshControl)
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    /// UIKit closes a refresh in an animation and lays the screen out inside
    /// it (a control in a large-title bar does; one in the scroll view only
    /// scrolls). Rows that arrive with the render that ends the refresh must
    /// have their frames before it ends, or they slide in from an empty
    /// corner. A test window cannot host the bar's control, so this holds the
    /// order instead: placed first, ended second.
    ///
    /// The render lays the screen out as it finishes either way, so the rows
    /// are read at the call to `endRefreshing` itself.
    func testRowsFromTheRenderThatEndsARefreshArePlacedBeforeItEnds() throws {
        for pulled in [false, true] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }
            func screen(_ refreshing: Bool, rows: Int) -> [String: Any] {
                document([[
                    "type": "ScrollView", "props": ["key": "pull", "refreshing": refreshing], "style": ["flex": 1],
                    "events": ["onRefresh": "refresh-people"],
                    "children": (0..<rows).map { row in
                        ["type": "View", "props": ["key": "row-\(row)"], "style": ["height": 44],
                         "children": [["type": "Text", "children": ["Person \(row)"]]]] as [String: Any]
                    },
                ]])
            }
            let how = pulled ? "pulled" : "controlled"
            controller.render(screen(false, rows: 1))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)
            if pulled {
                control.beginRefreshing()
                control.sendActions(for: .valueChanged)
            }
            controller.render(screen(true, rows: 1))
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertTrue(control.isRefreshing, how)

            var ended: [(row: CGRect?, content: CGFloat)] = []
            RefreshEndProbe.observe { ending in
                guard ending === control else { return }
                ended.append((self.find(UIView.self, key: "row-5", below: scroll)?.frame, scroll.contentSize.height))
            }
            defer { RefreshEndProbe.observe(nil) }
            controller.render(screen(false, rows: 6))
            XCTAssertFalse(control.isRefreshing, "\(how): the render did not end the refresh")
            XCTAssertEqual(ended.count, 1, "\(how): the refresh ends once")
            let row = try XCTUnwrap(ended.first?.row, "\(how): the refresh ended before its rows existed")
            XCTAssertEqual(row.height, 44, accuracy: 0.5, "\(how): the refresh ended before its rows were placed")
            XCTAssertEqual(row.minY, 220, accuracy: 0.5, "\(how): the refresh ended before its rows were placed")
            XCTAssertEqual(ended.first?.content ?? 0, 264, accuracy: 0.5, "\(how): the refresh ended before the content was sized")
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    func testPreparedHiddenScreenDoesNotSpinRefreshControlUntilVisibleAndClearsAnimationsWhenHidden() throws {
        func activeLayerAnimations(in layer: CALayer) -> [String] {
            var found: [String] = []
            if let keys = layer.animationKeys(), !keys.isEmpty {
                found.append(contentsOf: keys)
            }
            layer.sublayers?.forEach { found.append(contentsOf: activeLayerAnimations(in: $0)) }
            return found
        }

        for type in ["ScrollView", "FlatList"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }

            func screen(_ refreshing: Bool) -> [String: Any] {
                document([[
                    "type": type, "props": ["key": "pull", "refreshing": refreshing],
                    "events": ["onRefresh": "refresh-people"],
                    "children": [["type": "Text", "children": ["People"]]],
                ]])
            }

            controller.screenVisibilityChanged(false)
            controller.render(screen(true))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)
            XCTAssertFalse(control.isRefreshing, "\(type) must not beginRefreshing while the screen is hidden (#522)")
            XCTAssertEqual(activeLayerAnimations(in: control.layer), [], "\(type) must not leave animations on a hidden refresh control (#522)")

            controller.screenVisibilityChanged(true)
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            XCTAssertTrue(control.isRefreshing, "\(type) should beginRefreshing once the refreshing screen becomes visible")

            controller.screenVisibilityChanged(false)
            XCTAssertFalse(control.isRefreshing, "\(type) must endRefreshing when the screen leaves visibility (#522)")
            XCTAssertEqual(activeLayerAnimations(in: control.layer), [], "\(type) must clear residual animations when hidden (#522)")
        }
    }

    func testFastRefreshCompletionWhileDraggingDefersEndRefreshingUntilDragEnds() throws {
        for type in ["ScrollView", "FlatList"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
            window.rootViewController = controller
            window.isHidden = false
            defer { window.isHidden = true; controller.viewDidDisappear(false) }

            func screen(_ refreshing: Bool) -> [String: Any] {
                document([[
                    "type": type, "props": ["key": "pull", "refreshing": refreshing],
                    "events": ["onRefresh": "refresh-people"],
                    "children": [["type": "Text", "children": ["People"]]],
                ]])
            }

            controller.render(screen(false))
            controller.view.layoutIfNeeded()
            let scroll = try XCTUnwrap(find(UIScrollView.self, key: "pull", below: controller.view))
            let control = try XCTUnwrap(scroll.refreshControl)

            CraftRefreshLifecycle.trackingOverrideForTesting[ObjectIdentifier(scroll)] = true
            defer { CraftRefreshLifecycle.trackingOverrideForTesting.removeValue(forKey: ObjectIdentifier(scroll)) }

            control.beginRefreshing()
            control.sendActions(for: .valueChanged)
            controller.render(screen(true))
            controller.render(screen(false))
            XCTAssertTrue(control.isRefreshing, "\(type) must defer endRefreshing while the scroll view is still dragging (#522)")

            CraftRefreshLifecycle.trackingOverrideForTesting[ObjectIdentifier(scroll)] = false
            scroll.delegate?.scrollViewDidEndDragging?(scroll, willDecelerate: false)
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            XCTAssertFalse(control.isRefreshing, "\(type) must endRefreshing once the drag finishes (#522)")
        }
    }

    func testImageBackgroundRetainsImageAccessibilityAcrossRoleMutations() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        defer { controller.viewDidDisappear(false) }
        controller.render(document([[
            "id": "background", "type": "ImageBackground",
            "props": ["key": "background", "alt": "Trail scenery", "accessibilityHint": "Behind the trail summary"],
        ]]))
        let background = try XCTUnwrap(find(CraftNativePositionedImageView.self, key: "background", below: controller.view))
        XCTAssertTrue(background.isAccessibilityElement)
        XCTAssertTrue(background.accessibilityTraits.contains(.image), "The UIView host must keep the image's semantic identity")
        XCTAssertEqual(background.accessibilityLabel, "Trail scenery")
        XCTAssertEqual(background.accessibilityHint, "Behind the trail summary")
        XCTAssertFalse(try XCTUnwrap(background.subviews.compactMap { $0 as? UIImageView }.first).isAccessibilityElement,
                       "The pixel renderer must not duplicate the accessible image")
        func role(_ value: Any, revision: Int) throws {
            _ = try controller.applyMutation([
                "version": 1, "batchId": "background-role-\(revision)", "baseRevision": revision - 1, "revision": revision,
                "operations": [["op": "updateNode", "id": "background", "patch": ["props": ["accessibilityRole": value]]]],
            ])
            XCTAssertTrue(find(CraftNativePositionedImageView.self, key: "background", below: controller.view) === background)
        }
        try role("button", revision: 1)
        XCTAssertTrue(background.accessibilityTraits.contains(.button))
        XCTAssertFalse(background.accessibilityTraits.contains(.image))
        try role("none", revision: 2)
        XCTAssertFalse(background.isAccessibilityElement)
        try role(NSNull(), revision: 3)
        XCTAssertTrue(background.isAccessibilityElement)
        XCTAssertTrue(background.accessibilityTraits.contains(.image))
        XCTAssertEqual(background.accessibilityLabel, "Trail scenery")
    }

    func testImageBackgroundTintFollowsStyle() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let backgroundNode: ([String: Any]) -> [String: Any] = { style in
            [
                "type": "ImageBackground",
                "props": ["key": "background"],
                "style": style,
            ]
        }

        controller.render(document([backgroundNode(["tintColor": "#2563eb"])]))
        let background = try XCTUnwrap(find(CraftNativePositionedImageView.self, key: "background", below: controller.view))
        XCTAssertEqual(background.tintColor, UIColor(hex: "#2563eb"))

        controller.render(document([backgroundNode([:])]))
        // Clearing an explicit tint restores UIKit's inherited tint. The
        // getter returns that resolved colour rather than nil on iOS 27.
        XCTAssertEqual(background.tintColor, background.superview?.tintColor)
    }

    func testFlatListControllerLaysOutAndMovesMulticolumnRowsWithoutReentrantInvalidation() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let rows: [[String: Any]] = (0..<40).map { index in
            [
                "id": "row-\(index)",
                "type": "View",
                "props": ["key": "row-\(index)", "listRole": "item"],
                "children": [[
                    "id": "label-\(index)", "type": "Text",
                    "props": ["testID": "label-\(index)"], "children": ["Row \(index)"],
                ]],
            ]
        }
        func document(_ children: [[String: Any]]) -> [String: Any] {
            [
                "id": "root-node", "type": "View", "children": [[
                    "id": "list-node", "type": "FlatList",
                    "props": ["testID": "grid", "numColumns": 2],
                    "style": ["height": 300], "children": children,
                ]],
            ]
        }

        controller.render(document(rows))
        controller.view.layoutIfNeeded()
        let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "grid", below: controller.view))
        list.layoutIfNeeded()
        XCTAssertEqual(list.numberOfItems(inSection: 0), 40)
        XCTAssertNotNil(find(UILabel.self, key: "label-0", below: controller.view))

        controller.render(document(Array(rows.reversed())))
        controller.view.layoutIfNeeded()
        list.layoutIfNeeded()
        XCTAssertEqual(list.numberOfItems(inSection: 0), 40)
    }

    func testFlatListUsesIntrinsicHeightsForVariableRows() throws {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let rows: [[String: Any]] = [
            ["id": "short", "type": "Text", "children": ["Short"]],
            ["id": "tall", "type": "Text", "children": ["Tall\nrow\ncontent\ncontent"]],
        ]
        let render: CraftNativeFlatList.RenderItem = { node, _, previous in
            let label = (previous as? UILabel) ?? UILabel()
            label.numberOfLines = 0
            label.font = .systemFont(ofSize: 16)
            label.text = (node["children"] as? [String])?.first
            return label
        }

        list.apply(
            nodes: rows,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: nil
        )
        list.layoutIfNeeded()

        let short = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        let tall = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
        XCTAssertGreaterThan(tall.size.height, short.size.height + 20)
    }

    func testFlatListKeepsHorizontalRowsIntrinsicallySized() throws {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 80)
        let rows: [[String: Any]] = [
            ["id": "short", "type": "Text", "children": ["short"]],
            ["id": "long", "type": "Text", "children": ["a much longer horizontal row"]],
        ]
        let render: CraftNativeFlatList.RenderItem = { node, _, previous in
            let label = (previous as? UILabel) ?? UILabel()
            label.numberOfLines = 1
            label.font = .systemFont(ofSize: 16)
            label.text = (node["children"] as? [String])?.first
            return label
        }

        list.apply(
            nodes: rows,
            horizontal: true,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: nil
        )
        list.layoutIfNeeded()

        let short = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)))
        let long = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
        XCTAssertLessThan(short.size.width, list.bounds.width)
        XCTAssertGreaterThan(long.size.width, short.size.width + 20)
    }

    func testFlatListCoalescesAnEndReachedRenderDuringSnapshotApplication() {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let first = (0..<2).map { index in
            ["id": "row-\(index)", "type": "Text", "children": ["Row \(index)"]] as [String: Any]
        }
        let appended = first + [["id": "row-2", "type": "Text", "children": ["Row 2"]]]
        let render: CraftNativeFlatList.RenderItem = { _, _, previous in previous ?? UILabel() }
        var endReachedCount = 0
        let endReached = expectation(description: "end reached after initial snapshot")

        list.apply(
            nodes: first,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: {
                endReachedCount += 1
                list.apply(
                    nodes: appended,
                    horizontal: false,
                    columns: 1,
                    inverted: false,
                    endReachedThreshold: 0.1,
                    renderItem: render,
                    recycleItem: { _ in },
                    removeItem: { _ in },
                    endReached: nil
                )
                endReached.fulfill()
            }
        )
        list.layoutIfNeeded()
        wait(for: [endReached], timeout: 2)
        list.layoutIfNeeded()

        XCTAssertEqual(endReachedCount, 1)
        XCTAssertEqual(list.numberOfItems(inSection: 0), 3)

        let changedMiddle = expectation(description: "end reached after a middle row changes")
        list.apply(
            nodes: [
                first[0],
                ["id": "row-1", "type": "Text", "children": ["Updated row 1"]],
                appended[2],
            ],
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: { changedMiddle.fulfill() }
        )
        list.layoutIfNeeded()
        wait(for: [changedMiddle], timeout: 2)

        let chromeOnlyEndReached = expectation(description: "chrome-only list does not reach data end")
        chromeOnlyEndReached.isInverted = true
        let chromeOnly: [[String: Any]] = [
            ["id": "header", "type": "Text", "props": ["listRole": "header"]],
            ["id": "empty", "type": "Text", "props": ["listRole": "empty"]],
            ["id": "footer", "type": "Text", "props": ["listRole": "footer"]],
        ]
        list.apply(
            nodes: chromeOnly,
            horizontal: false,
            columns: 1,
            inverted: false,
            endReachedThreshold: 0.1,
            renderItem: render,
            recycleItem: { _ in },
            removeItem: { _ in },
            endReached: { chromeOnlyEndReached.fulfill() }
        )
        list.layoutIfNeeded()
        wait(for: [chromeOnlyEndReached], timeout: 0.2)
    }

    func testFlatListRetainsAHorizontalViewportAcrossInvertedMoves() throws {
        let list = CraftNativeFlatList()
        list.frame = CGRect(x: 0, y: 0, width: 320, height: 160)
        let header: [String: Any] = [
            "id": "header", "type": "Text", "props": ["listRole": "header"],
        ]
        let footer: [String: Any] = [
            "id": "footer", "type": "Text", "props": ["listRole": "footer"],
        ]
        let rows: [[String: Any]] = (0..<8).map { index in
            ["id": "row-\(index)", "type": "Text", "children": ["Row \(index)"]]
        }
        let render: CraftNativeFlatList.RenderItem = { _, _, previous in previous ?? UILabel() }
        func apply(_ data: [[String: Any]]) {
            list.apply(
                nodes: [header] + data + [footer],
                horizontal: true,
                columns: 1,
                inverted: true,
                endReachedThreshold: 0.1,
                renderItem: render,
                recycleItem: { _ in },
                removeItem: { _ in },
                endReached: nil
            )
            let settled = expectation(description: "horizontal snapshot settled")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { settled.fulfill() }
            wait(for: [settled], timeout: 1)
            list.layoutIfNeeded()
        }

        apply(rows)
        let layout = try XCTUnwrap(list.collectionViewLayout as? UICollectionViewFlowLayout)
        XCTAssertEqual(layout.scrollDirection, .horizontal)
        XCTAssertEqual(list.numberOfItems(inSection: 0), 10)
        XCTAssertEqual(list.visibleItemIdentities.first, "footer")

        list.scrollToItem(at: IndexPath(item: 4, section: 0), at: .left, animated: false)
        list.layoutIfNeeded()
        let retainedAnchor = try XCTUnwrap(list.visibleItemIdentities.first)
        let moved = [rows[1], rows[0]] + Array(rows.dropFirst(2))
        apply(moved)

        XCTAssertTrue(list.visibleItemIdentities.contains(retainedAnchor))
    }

    /// requestAnimationFrame rides the display (CraftNativeFrameClock): a run
    /// of frames in order, a cancelled callback skipped, a throwing one not
    /// stopping the rest, a hidden screen waiting until it is shown, and the
    /// display link stopping once nobody waits.
    func testAnimationFramesComeFromTheDisplayAndWaitWhileHidden() throws {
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

    /// A window in the test host's scene: one made with only a frame is in
    /// no scene, so nothing in it can take the keyboard.
    private func hostWindow() throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        return window
    }

    /// Runs the main queue past everything already on it. A screen keeps a
    /// caret in view on the next turn of the run loop, and a fixed wait can
    /// end before that turn while a loaded simulator brings its keyboard up:
    /// the test then measured a text view not yet laid out for its new text.
    /// Suspending releases the main actor; a synchronous XCTest wait inside
    /// a main-queue block cannot drain another block queued on that queue.
    private func drainMainQueue() async {
        let drained = expectation(description: "the main queue reached this block")
        DispatchQueue.main.async { drained.fulfill() }
        let result = await XCTWaiter.fulfillment(of: [drained], timeout: 5)
        XCTAssertEqual(result, .completed, "the main queue reached this block")
    }

    func testImagesLoadOverHttpOnlyFromThisMachine() {
        for address in ["https://example.com/a.png", "http://localhost:3130/assets/a.png", "http://127.0.0.1:3130/a.png", "http://[::1]:3130/a.png", "http://hq.localhost/a.png"] {
            XCTAssertTrue(CraftNativeScreenController.loadsImage(from: URL(string: address)!), address)
        }
        for address in ["http://example.com/a.png", "http://localhost.example.com/a.png", "ftp://localhost/a.png", "file:///tmp/a.png"] {
            XCTAssertFalse(CraftNativeScreenController.loadsImage(from: URL(string: address)!), address)
        }
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "Image", "props": ["key": "local", "source": ["uri": "http://localhost:9/missing.png"]]
        ]]))
        let image = find(CraftNativePositionedImageView.self, key: "local", below: controller.view)
        XCTAssertNotEqual(image?.accessibilityValue, "Unsupported image source")
    }

    func testMultilineRendersPreserveCompositionAndApplyTypographyAfterCommit() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func content(_ value: String, fontSize: Int, caption: String) -> [String: Any] {
            document([
                ["type": "TextInput", "props": ["key": "claim-proof", "multiline": true, "value": value], "style": ["fontSize": fontSize]],
                node("Text", key: "caption", text: caption),
            ])
        }
        controller.render(content("", fontSize: 16, caption: "Before"))
        let proof = try XCTUnwrap(find(UITextView.self, key: "claim-proof", below: controller.view))
        XCTAssertTrue(proof.becomeFirstResponder())
        proof.setMarkedText("ラン", selectedRange: NSRange(location: 2, length: 0))
        let marked = try XCTUnwrap(proof.markedTextRange)
        XCTAssertEqual(proof.text(in: marked), "ラン")

        controller.render(content("", fontSize: 16, caption: "Unrelated caption changed"))
        XCTAssertNotNil(proof.markedTextRange, "An unchanged input must keep its composing range")
        XCTAssertEqual(proof.text, "ラン")
        controller.render(content("", fontSize: 22, caption: "Updated while composing"))

        XCTAssertTrue(proof === find(UITextView.self, key: "claim-proof", below: controller.view))
        XCTAssertTrue(proof.isFirstResponder)
        XCTAssertEqual(proof.text, "ラン")
        let retained = try XCTUnwrap(proof.markedTextRange, "A reactive render must not commit or discard the keyboard's composition")
        XCTAssertEqual(proof.text(in: retained), "ラン")
        proof.unmarkText()
        proof.insertText(" club")
        controller.render(content("ラン club", fontSize: 22, caption: "Committed"))
        XCTAssertEqual(proof.text, "ラン club")
        XCTAssertNil(proof.markedTextRange)
        XCTAssertEqual(proof.font?.pointSize, 22)
    }

    func testRetainedRowButtonStillDispatchesAfterItsPreviousSiblingIsRemoved() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.evaluateScript("globalThis.__rowPress = ''; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT') globalThis.__rowPress = message.payload.handlerName; };")
        func row(_ id: String) -> [String: Any] {
            ["id": "row-\(id)", "type": "View", "props": ["key": id], "children": [
                ["id": "input-\(id)", "type": "TextInput", "props": ["key": "input-\(id)", "defaultValue": "Draft"]],
                ["id": "button-\(id)", "type": "Button", "props": ["key": "button-\(id)", "title": "Select row"], "events": ["onPress": "select-\(id)"]],
            ]]
        }
        controller.render(document([row("a"), row("b")]))
        let button = try XCTUnwrap(find(UIButton.self, key: "button-b", below: controller.view))
        controller.render(document([row("b"), row("c")]))
        XCTAssertTrue(button === find(UIButton.self, key: "button-b", below: controller.view))
        button.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.evaluateScript("__rowPress")?.toString(), "select-b")
    }

    func testScrollCanCancelButtonAndFieldTrackingWithoutTakingValueControls() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "ScrollView", "props": ["key": "form"], "style": ["height": 300], "children": [
                ["type": "Button", "props": ["key": "action", "title": "Save"]],
                ["type": "Slider", "props": ["key": "position", "value": 0.5]],
                ["type": "Switch", "props": ["key": "toggle", "value": false]],
                ["type": "TextInput", "props": ["key": "draft", "value": "Draft"]],
            ],
        ]]))
        let form = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        XCTAssertTrue(form.touchesShouldCancel(in: try XCTUnwrap(find(UIButton.self, key: "action", below: controller.view))))
        XCTAssertFalse(form.touchesShouldCancel(in: try XCTUnwrap(find(UISlider.self, key: "position", below: controller.view))))
        XCTAssertFalse(form.touchesShouldCancel(in: try XCTUnwrap(find(UISwitch.self, key: "toggle", below: controller.view))))
        XCTAssertTrue(form.touchesShouldCancel(in: try XCTUnwrap(find(UITextField.self, key: "draft", below: controller.view))))
    }

    /// A multiline input grows up to its `maxHeight` and then scrolls inside
    /// itself: HQ's long workout comment was cut off with no way to reach the
    /// rest. A short one still sizes to its text, without scrolling.
    func testAMultilineInputScrollsInsideItselfPastItsMaxHeight() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let long = (1...14).map { "\($0)) an answer to the coach's question" }.joined(separator: "\n")
        controller.render(document([
            ["type": "ScrollView", "props": ["key": "form"], "style": ["flex": 1], "children": [
                ["type": "TextInput", "props": ["key": "long", "multiline": true, "value": long], "style": ["maxHeight": 140, "fontSize": 17]],
                ["type": "TextInput", "props": ["key": "short", "multiline": true, "value": "Fine"], "style": ["maxHeight": 140, "fontSize": 17]],
            ]],
        ]))
        controller.view.layoutIfNeeded()
        let longInput = try XCTUnwrap(find(UITextView.self, key: "long", below: controller.view))
        let shortInput = try XCTUnwrap(find(UITextView.self, key: "short", below: controller.view))
        longInput.layoutIfNeeded()
        shortInput.layoutIfNeeded()
        XCTAssertLessThanOrEqual(longInput.bounds.height, 140.5)
        XCTAssertTrue(longInput.isScrollEnabled, "the rest of the text is reachable")
        longInput.layoutIfNeeded()
        XCTAssertGreaterThan(longInput.contentSize.height, longInput.bounds.height, "scrolling, it reaches the last line")
        XCTAssertFalse(shortInput.isScrollEnabled)
        XCTAssertLessThan(shortInput.bounds.height, 140)
    }

    /// The caret stays where it can be seen as an input at the bottom of a
    /// screen grows: only the field was scrolled into view, when editing
    /// began, so the words typed after that went under the keyboard.
    func testTheCaretStaysInViewAsAnInputGrows() async throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "ScrollView", "props": ["key": "form"], "style": ["height": 400], "children": [
                ["type": "View", "props": ["key": "above"], "style": ["height": 360]],
                ["type": "TextInput", "props": ["key": "comment", "multiline": true], "style": ["fontSize": 17]],
            ]],
        ]))
        controller.view.layoutIfNeeded()
        let form = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        let input = try XCTUnwrap(find(UITextView.self, key: "comment", below: controller.view))
        XCTAssertTrue(input.becomeFirstResponder())
        input.text = (1...10).map { "line \($0)" }.joined(separator: "\n")
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        input.delegate?.textViewDidChange?(input)
        await drainMainQueue()
        let end = try XCTUnwrap(input.selectedTextRange?.end)
        let caret = input.convert(input.caretRect(for: end), to: form)
        let visible = form.bounds.inset(by: form.adjustedContentInset)
        XCTAssertTrue(visible.contains(caret), "caret \(caret) in \(visible)")
    }

    /// HQ's "Editing your comment": a long multiline input with no max
    /// height in the screen's scroll view, focused with the caret at the end
    /// of its text. Taller than the part the keyboard leaves, only its top
    /// was scrolled into view, so its last lines and the caret stayed under
    /// the keyboard. The caret is above the keyboard when it comes up, and
    /// after a line is typed.
    func testALongInputWithoutAMaxHeightKeepsItsCaretAboveTheKeyboard() async throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let long = (1...30).map { "\($0)) an answer to the coach's question" }.joined(separator: "\n")
        controller.render(document([
            ["type": "ScrollView", "props": ["key": "workout"], "style": ["flex": 1], "children": [
                ["type": "View", "props": ["key": "above"], "style": ["height": 240]],
                ["type": "TextInput", "props": ["key": "comment", "multiline": true, "value": long], "style": ["fontSize": 17]],
                ["type": "View", "props": ["key": "below"], "style": ["height": 120]],
            ]],
        ]))
        controller.view.layoutIfNeeded()
        let input = try XCTUnwrap(find(UITextView.self, key: "comment", below: controller.view))
        XCTAssertFalse(input.isScrollEnabled, "with no max height it grows with its text")
        let form = try XCTUnwrap(find(UIScrollView.self, key: "workout", below: controller.view))
        let keyboard = CGRect(x: 0, y: window.bounds.height - 336, width: window.bounds.width, height: 336)
        var currentKeyboard = keyboard
        // Becoming first responder also schedules UIKit's real keyboard. Its
        // later frame can replace the synthetic one while this test yields.
        // Observe that frame independently of Craft's layout, in window space.
        let keyboardObserver = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main
        ) { notification in
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
            currentKeyboard = window.convert(frame.cgRectValue, from: nil)
        }
        defer { NotificationCenter.default.removeObserver(keyboardObserver) }
        XCTAssertTrue(input.becomeFirstResponder())
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: window.convert(keyboard, to: nil)),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        controller.view.layoutIfNeeded()
        await drainMainQueue()
        XCTAssertTrue(window.bounds.intersects(currentKeyboard), "the observed keyboard covers part of this window")
        XCTAssertGreaterThan(input.bounds.height, currentKeyboard.minY - window.safeAreaInsets.top, "taller than the part the keyboard leaves")
        func caret() throws -> CGRect {
            let end = try XCTUnwrap(input.selectedTextRange?.end)
            return input.convert(input.caretRect(for: end), to: window)
        }
        var shown = try caret()
        XCTAssertLessThanOrEqual(shown.maxY, currentKeyboard.minY + 0.5, "caret \(shown) above the keyboard at \(currentKeyboard.minY)")
        XCTAssertGreaterThanOrEqual(shown.minY, window.safeAreaInsets.top - 0.5, "caret \(shown) on screen")

        input.text = long + "\n31) and one more line"
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        input.delegate?.textViewDidChange?(input)
        await drainMainQueue()
        shown = try caret()
        XCTAssertLessThanOrEqual(shown.maxY, currentKeyboard.minY + 0.5, "typed: caret \(shown) above the keyboard at \(currentKeyboard.minY)")
        XCTAssertGreaterThanOrEqual(shown.minY, window.safeAreaInsets.top - 0.5, "typed: caret \(shown) on screen")

        // A larger edit must reveal the caret again, even if a keyboard
        // frame change made the viewport taller during the first edit.
        let offsetBeforeTyping = form.contentOffset.y
        input.text += "\n" + (32...41).map { "\($0)) continuing the answer" }.joined(separator: "\n")
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        input.delegate?.textViewDidChange?(input)
        await drainMainQueue()
        shown = try caret()
        XCTAssertTrue(window.bounds.intersects(currentKeyboard))
        XCTAssertLessThanOrEqual(shown.maxY, currentKeyboard.minY + 0.5, "continued: caret \(shown) above the keyboard at \(currentKeyboard.minY)")
        XCTAssertGreaterThanOrEqual(shown.minY, window.safeAreaInsets.top - 0.5, "continued: caret \(shown) on screen")
        XCTAssertGreaterThan(form.contentOffset.y, offsetBeforeTyping + 0.5, "typing beyond the viewport actually scrolls the caret into view")
    }

    /// UIKit's text view answers the keyboard's end-of-entrance notification by
    /// scrolling its containing scroll view to the selection, animated. On a
    /// loaded simulator that notification arrived after an edit and before the
    /// screen's caret pass, so UIKit aimed at the stale layout (the input's
    /// top) and its animation carried the screen's reveal back with it: the
    /// caret ended under the keyboard (releases 0.0.403 and 0.0.407). Post the
    /// notification at exactly that point instead of waiting for the timing.
    func testKeyboardFinishingItsEntranceAfterAnEditKeepsTheCaretAboveIt() async throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let long = (1...30).map { "\($0)) an answer to the coach's question" }.joined(separator: "\n")
        controller.render(document([
            ["type": "ScrollView", "props": ["key": "workout"], "style": ["flex": 1], "children": [
                ["type": "View", "props": ["key": "above"], "style": ["height": 240]],
                ["type": "TextInput", "props": ["key": "comment", "multiline": true, "value": long], "style": ["fontSize": 17]],
                ["type": "View", "props": ["key": "below"], "style": ["height": 120]],
            ]],
        ]))
        controller.view.layoutIfNeeded()
        let input = try XCTUnwrap(find(UITextView.self, key: "comment", below: controller.view))
        let form = try XCTUnwrap(find(UIScrollView.self, key: "workout", below: controller.view))
        let keyboard = CGRect(x: 0, y: window.bounds.height - 336, width: window.bounds.width, height: 336)
        var currentKeyboard = keyboard
        // UIKit's real keyboard also comes up and may replace the synthetic
        // frame while this test yields; measure against the latest one.
        let keyboardObserver = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main
        ) { notification in
            guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
            currentKeyboard = window.convert(frame.cgRectValue, from: nil)
        }
        defer { NotificationCenter.default.removeObserver(keyboardObserver) }
        let keyboardInfo: [AnyHashable: Any] = [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: window.convert(keyboard, to: nil)),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ]
        XCTAssertTrue(input.becomeFirstResponder())
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: keyboardInfo)
        controller.view.layoutIfNeeded()
        await drainMainQueue()
        let offsetBeforeTyping = form.contentOffset.y

        input.text += "\n" + (31...40).map { "\($0)) continuing the answer" }.joined(separator: "\n")
        input.selectedRange = NSRange(location: (input.text as NSString).length, length: 0)
        input.delegate?.textViewDidChange?(input)
        NotificationCenter.default.post(name: UIResponder.keyboardDidShowNotification, object: nil, userInfo: keyboardInfo)
        await drainMainQueue()
        let end = try XCTUnwrap(input.selectedTextRange?.end)
        let shown = input.convert(input.caretRect(for: end), to: window)
        XCTAssertTrue(window.bounds.intersects(currentKeyboard))
        XCTAssertLessThanOrEqual(shown.maxY, currentKeyboard.minY + 0.5, "caret \(shown) above the keyboard at \(currentKeyboard.minY)")
        XCTAssertGreaterThanOrEqual(shown.minY, window.safeAreaInsets.top - 0.5, "caret \(shown) on screen")
        XCTAssertGreaterThan(form.contentOffset.y, offsetBeforeTyping + 0.5, "the edit scrolled the caret into view and kept it there")
    }

    func testScrollKeyboardTapPreservesTextAreaFocusAndSelectionButDismissesBackground() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "ScrollView", "props": ["key": "form"], "style": ["height": 300], "children": [
                ["type": "TextInput", "props": ["key": "review", "multiline": true, "value": "A beautiful ridge"], "style": ["height": 120]],
            ]],
        ]))
        let form = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        let review = try XCTUnwrap(find(UITextView.self, key: "review", below: controller.view))
        XCTAssertTrue(review.becomeFirstResponder())
        review.selectedRange = NSRange(location: 2, length: 9)
        let selectionSurface = UIView()
        selectionSurface.addGestureRecognizer(UITapGestureRecognizer())
        review.addSubview(selectionSurface)
        var forgotFocus = false
        for policy in ["never", "handled", "always"] {
            craftHandleKeyboardTap(in: form, hit: selectionSurface, persistTaps: policy) { forgotFocus = true }
            XCTAssertTrue(review.isFirstResponder, policy)
            XCTAssertEqual(review.selectedRange, NSRange(location: 2, length: 9), policy)
            XCTAssertFalse(forgotFocus, policy)
        }
        craftHandleKeyboardTap(in: form, hit: form, persistTaps: "never") { forgotFocus = true }
        XCTAssertFalse(review.isFirstResponder)
        XCTAssertTrue(forgotFocus)
    }

    func testTextInputPlaceholderUsesReadableInkAndRestoresItAfterAnOverride() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ placeholder: String?, color: String? = nil) -> [String: Any] {
            var props: [String: Any] = ["key": "email"]
            props["placeholder"] = placeholder
            props["placeholderTextColor"] = color
            return self.document([
                ["type": "TextInput", "props": props, "style": ["height": 48, "width": 300]],
                ["type": "TextInput", "props": ["key": "notes", "placeholder": "Notes", "multiline": true]],
            ])
        }
        screen.render(document("Email"))
        let input = try XCTUnwrap(find(UITextField.self, key: "email", below: screen.view))
        let notes = try XCTUnwrap(find(UITextView.self, key: "notes", below: screen.view))
        let label = try XCTUnwrap(notes.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Notes" })
        XCTAssertEqual(input.placeholder, "Email")
        let defaultInk = try XCTUnwrap(input.attributedPlaceholder?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(defaultInk.resolvedColor(with: light), UIColor(white: 102.0 / 255, alpha: 1))
        XCTAssertEqual(defaultInk.resolvedColor(with: dark), UIColor(white: 166.0 / 255, alpha: 1))
        XCTAssertEqual(label.textColor.resolvedColor(with: light), defaultInk.resolvedColor(with: light))
        XCTAssertEqual(label.textColor.resolvedColor(with: dark), defaultInk.resolvedColor(with: dark))
        screen.render(document("Updated email", color: "#ff0000"))
        XCTAssertTrue(input === find(UITextField.self, key: "email", below: screen.view))
        XCTAssertEqual(input.placeholder, "Updated email")
        XCTAssertEqual(input.attributedPlaceholder?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, .red)
        screen.render(document("Email"))
        XCTAssertEqual(input.placeholder, "Email")
        let restored = try XCTUnwrap(input.attributedPlaceholder?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)
        XCTAssertEqual(restored.resolvedColor(with: light), defaultInk.resolvedColor(with: light))
        XCTAssertEqual(restored.resolvedColor(with: dark), defaultInk.resolvedColor(with: dark))
        screen.render(document(nil))
        XCTAssertNil(input.placeholder)
    }

    func testSingleLineInputClipsLongURLsWhileTextAreasStillWrap() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let url = "https://example.com/exercise-videos/0123456789abcdef0123456789abcdef.mp4"
        controller.render(document([
            ["type": "TextInput", "props": ["key": "url", "value": url], "style": ["height": 44, "width": 200]],
            ["type": "TextInput", "props": ["key": "notes", "value": url, "multiline": true], "style": ["height": 100, "width": 200]],
        ]))
        let field = try XCTUnwrap(find(UITextField.self, key: "url", below: controller.view))
        let notes = try XCTUnwrap(find(UITextView.self, key: "notes", below: controller.view))
        let line = try XCTUnwrap(field.defaultTextAttributes[.paragraphStyle] as? NSParagraphStyle)
        let paragraph = try XCTUnwrap(notes.typingAttributes[.paragraphStyle] as? NSParagraphStyle)
        XCTAssertEqual(line.lineBreakMode, .byClipping)
        XCTAssertEqual(paragraph.lineBreakMode, .byWordWrapping)
        XCTAssertTrue(field.clipsToBounds, "A single-line input owns its text viewport even when its parent allows overflow")
        XCTAssertTrue(field.layer.masksToBounds, "The native text sublayers must not paint outside the input")
        XCTAssertEqual(field.text, url)
        XCTAssertEqual(notes.text, url)
    }

    func testTextInputsPadTheirTextAndAskForAutofill() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "TextInput", "props": ["key": "email", "textContentType": "username", "placeholder": "Email"], "style": ["paddingHorizontal": 16, "height": 48, "width": 300]],
            ["type": "TextInput", "props": ["key": "password", "autoComplete": "current-password", "secureTextEntry": true], "style": ["paddingLeft": 12, "paddingRight": 4]],
            ["type": "TextInput", "props": ["key": "code", "textContentType": "oneTimeCode", "keyboardType": "number-pad"]],
            ["type": "TextInput", "props": ["key": "notes", "multiline": true], "style": ["padding": 10]],
        ]))
        let email = try XCTUnwrap(find(CraftNativeTextField.self, key: "email", below: controller.view))
        let password = try XCTUnwrap(find(CraftNativeTextField.self, key: "password", below: controller.view))
        let code = try XCTUnwrap(find(CraftNativeTextField.self, key: "code", below: controller.view))
        let notes = try XCTUnwrap(find(UITextView.self, key: "notes", below: controller.view))
        XCTAssertEqual(email.padding, UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16))
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 48)
        XCTAssertGreaterThanOrEqual(email.textRect(forBounds: bounds).minX, 16)
        XCTAssertGreaterThanOrEqual(email.placeholderRect(forBounds: bounds).minX, 16)
        XCTAssertLessThanOrEqual(email.editingRect(forBounds: bounds).maxX, 284)
        XCTAssertEqual(email.textContentType, .username)
        XCTAssertEqual(password.textContentType, .password)
        XCTAssertTrue(password.isSecureTextEntry)
        XCTAssertEqual(password.padding.left, 12)
        XCTAssertEqual(code.textContentType, .oneTimeCode)
        XCTAssertEqual(code.keyboardType, .numberPad)
        XCTAssertEqual(notes.textContainerInset, UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))
        XCTAssertEqual(CraftNativeScreenController.textContentType(["autoComplete": "new-password"]), .newPassword)
        XCTAssertEqual(CraftNativeScreenController.textContentType(["textContentType": "emailAddress"]), .emailAddress)
        XCTAssertNil(CraftNativeScreenController.textContentType(["autoComplete": "off"]))
    }

    /// The placeholder took the padding twice: UIKit's placeholderRect asks
    /// textRect, which already insets, for bounds this class had inset too.
    /// With 16 points of padding the hint began at 32 and typed text at 16,
    /// so the words jumped on the first keystroke.
    func testATextInputsPlaceholderStartsWhereItsTextWill() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            // Its own border, so UIKit adds no inset of its own: the padding is the whole of it.
            ["type": "TextInput", "props": ["key": "email", "placeholder": "Email"],
             "style": ["paddingHorizontal": 16, "height": 48, "width": 300, "borderWidth": 1]],
            ["type": "TextInput", "props": ["key": "name", "placeholder": "Name"],
             "style": ["paddingLeft": 12, "paddingRight": 20, "paddingTop": 6, "paddingBottom": 10, "height": 60, "width": 300, "borderWidth": 1]],
            // The system's rounded field insets its text 7 points more, and the hint with it.
            ["type": "TextInput", "props": ["key": "plain", "placeholder": "Plain"], "style": ["paddingHorizontal": 16, "height": 48, "width": 300]],
        ]))
        let email = try XCTUnwrap(find(CraftNativeTextField.self, key: "email", below: controller.view))
        let name = try XCTUnwrap(find(CraftNativeTextField.self, key: "name", below: controller.view))
        let plain = try XCTUnwrap(find(CraftNativeTextField.self, key: "plain", below: controller.view))
        let bounds = CGRect(x: 0, y: 0, width: 300, height: 48)
        XCTAssertEqual(email.textRect(forBounds: bounds).minX, 16)
        XCTAssertEqual(email.textRect(forBounds: bounds).maxX, 284)
        XCTAssertEqual(email.placeholderRect(forBounds: bounds), email.textRect(forBounds: bounds))
        XCTAssertEqual(email.editingRect(forBounds: bounds).minX, 16)
        XCTAssertEqual(email.editingRect(forBounds: bounds).maxX, 284)

        let tall = CGRect(x: 0, y: 0, width: 300, height: 60)
        XCTAssertEqual(name.textRect(forBounds: tall), CGRect(x: 12, y: 6, width: 268, height: 44))
        XCTAssertEqual(name.placeholderRect(forBounds: tall), name.textRect(forBounds: tall))
        XCTAssertEqual(name.editingRect(forBounds: tall), name.textRect(forBounds: tall))

        XCTAssertEqual(plain.borderStyle, .roundedRect)
        XCTAssertGreaterThan(plain.textRect(forBounds: bounds).minX, 16)
        XCTAssertEqual(plain.placeholderRect(forBounds: bounds), plain.textRect(forBounds: bounds))

        // What is drawn, not only what is reported: the hint's label begins
        // where typed text will once the field has laid out.
        func label(_ text: String, below view: UIView) -> UILabel? {
            if let label = view as? UILabel, label.text == text { return label }
            return view.subviews.lazy.compactMap { label(text, below: $0) }.first
        }
        for (field, text) in [(email, "Email"), (plain, "Plain")] {
            field.frame = bounds
            field.layoutIfNeeded()
            let hint = try XCTUnwrap(label(text, below: field))
            XCTAssertEqual(hint.convert(hint.bounds, to: field).minX, field.textRect(forBounds: bounds).minX, accuracy: 0.5, text)
        }
    }

    func testDelayedInputAcknowledgementDoesNotStealFocusFromTheNextField() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "TextInput", "props": ["key": "name"], "events": ["onChangeText": "nameChanged"]],
            ["type": "TextInput", "props": ["key": "email"]],
        ]))
        let name = try XCTUnwrap(find(UITextField.self, key: "name", below: controller.view))
        let email = try XCTUnwrap(find(UITextField.self, key: "email", below: controller.view))
        XCTAssertTrue(name.becomeFirstResponder())
        name.text = "Runner"
        name.sendActions(for: .editingChanged)
        XCTAssertTrue(email.becomeFirstResponder())
        let settled = expectation(description: "input acknowledgement settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertTrue(email.isFirstResponder, "The previous field's delayed acknowledgement must respect the newer focus")
        XCTAssertFalse(name.isFirstResponder)
    }

    /// A screen that is leaving does not take the keyboard back.
    ///
    /// Signing in: the screen ends editing as it starts to leave, and its
    /// view stays in the window while the transition runs. Its last render
    /// (busy off, error cleared) and the acknowledgement the password field
    /// scheduled a moment before each used to put focus back in the field,
    /// and the keyboard stayed up over the next screen with nothing to
    /// dismiss it.
    func testALeavingScreenDoesNotTakeTheKeyboardBack() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let fields: [[String: Any]] = [
            ["type": "TextInput", "props": ["key": "password"], "events": ["onChangeText": "passwordChanged"]],
        ]
        controller.render(document(fields))
        let password = try XCTUnwrap(find(UITextField.self, key: "password", below: controller.view))
        XCTAssertTrue(password.becomeFirstResponder())
        password.text = "secret"
        password.sendActions(for: .editingChanged)
        // It starts to leave, as a navigation makes it.
        controller.beginAppearanceTransition(false, animated: true)
        XCTAssertFalse(password.isFirstResponder, "A leaving screen ends editing")
        XCTAssertNotNil(password.window, "The view is still in the window for the transition, which is the case being tested")
        // Its script's last render lands during the transition.
        controller.render(document(fields + [["type": "Text", "props": ["key": "status"], "children": ["Signed in"]]]))
        XCTAssertFalse(password.isFirstResponder, "A render during the transition brought the keyboard back")
        XCTAssertTrue(find(UITextField.self, key: "password", below: controller.view) === password, "The render replaced the field, so its focus proved nothing")
        // And so does the acknowledgement scheduled before it began to leave.
        let settled = expectation(description: "input acknowledgement settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(password.isFirstResponder, "A delayed acknowledgement brought the keyboard back to a leaving screen")
    }

    /// A number in a prop is whatever the screen's script said, and
    /// `Number.MAX_VALUE` for "no limit" is a thing people write. `Int(_:)`
    /// traps on a value it cannot hold, so each of these ended the process;
    /// Android's `toInt()` takes the nearest end of its range and carries on
    /// (#510). A crash here is the failure: the case does not finish.
    func testNumbersTooLargeForAnIntAreClampedAndDoNotEndTheProcess() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func screen(_ number: Double) -> [String: Any] {
            document([
                ["type": "Text", "props": ["key": "label", "numberOfLines": number], "style": ["fontWeight": number, "order": number], "children": ["Label"]],
                ["type": "Text", "props": ["key": "selectable", "selectable": true, "numberOfLines": number], "children": ["Selectable"]],
                ["type": "TextInput", "props": ["key": "field", "maxLength": number]],
                ["type": "TextInput", "props": ["key": "note", "multiline": true, "maxLength": number, "numberOfLines": number]],
                ["type": "DatePicker", "props": ["key": "time", "mode": "time", "minuteInterval": number]],
                [
                    "type": "ScrollView", "props": ["key": "scroll", "stickyHeaderIndices": [number, 0]], "style": ["height": 80],
                    "children": [
                        ["type": "Text", "props": ["key": "sticky"], "children": ["Header"]],
                        ["type": "Text", "props": ["key": "body"], "children": ["Body"]],
                    ],
                ],
                [
                    "type": "FlatList", "props": ["key": "list", "numColumns": number, "onEndReachedThreshold": number],
                    "style": ["height": 120], "events": ["onEndReached": "more"],
                    "children": (0..<6).map { ["type": "Text", "props": ["key": "row-\($0)"], "children": ["Row \($0)"]] },
                ],
                [
                    "type": "FlatList", "props": ["key": "rows", "onEndReachedThreshold": number],
                    "style": ["height": 120], "events": ["onEndReached": "more"],
                    "children": (0..<6).map { ["type": "Text", "props": ["key": "line-\($0)"], "children": ["Line \($0)"]] },
                ],
            ])
        }
        let limit = Int(Int32.max)
        for number in [1e30, Double.greatestFiniteMagnitude, 4_294_967_296.5] {
            controller.render(screen(number))
            window.layoutIfNeeded()
            let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
            XCTAssertEqual(label.numberOfLines, limit, "\(number)")
            let selectable = try XCTUnwrap(find(UITextView.self, key: "selectable", below: controller.view))
            XCTAssertEqual(selectable.textContainer.maximumNumberOfLines, limit, "\(number)")
            let note = try XCTUnwrap(find(UITextView.self, key: "note", below: controller.view))
            XCTAssertEqual(note.textContainer.maximumNumberOfLines, limit, "\(number)")
            // No interval that large divides an hour: UIKit's default stands.
            let time = try XCTUnwrap(find(UIDatePicker.self, key: "time", below: controller.view))
            XCTAssertEqual(time.minuteInterval, 1, "\(number)")
            // The distance from the end at which a list asks for more is a
            // share of its rows; it is worked out when the list scrolls.
            let rows = try XCTUnwrap(find(UICollectionView.self, key: "rows", below: controller.view))
            let drawn = expectation(description: "the list drew its rows")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { drawn.fulfill() }
            wait(for: [drawn], timeout: 2)
            rows.layoutIfNeeded()
            XCTAssertFalse(rows.indexPathsForVisibleItems.isEmpty, "No row was drawn, so the threshold was never worked out")
            rows.delegate?.scrollViewDidScroll?(rows)
            // A limit nothing reaches is no limit: typing is still accepted.
            let field = try XCTUnwrap(find(UITextField.self, key: "field", below: controller.view))
            XCTAssertTrue(controller.textField(field, shouldChangeCharactersIn: NSRange(location: 0, length: 0), replacementString: "typed"), "\(number)")
        }
        for number in [-1e30, -Double.greatestFiniteMagnitude] {
            controller.render(screen(number))
            window.layoutIfNeeded()
            // Below zero these mean "not set", as a small negative number does.
            let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
            XCTAssertEqual(label.numberOfLines, 0, "\(number)")
            let note = try XCTUnwrap(find(UITextView.self, key: "note", below: controller.view))
            XCTAssertEqual(note.textContainer.maximumNumberOfLines, 0, "\(number)")
            let time = try XCTUnwrap(find(UIDatePicker.self, key: "time", below: controller.view))
            XCTAssertEqual(time.minuteInterval, 1, "\(number)")
        }
        // A drawing's outline is numbers too, the first of each run a command.
        for command in [1e30, -1e30] {
            XCTAssertNotNil(CraftNativeSvgView.path([0, 1, 2, command, 3, 4]), "\(command)")
            let frames: [String: Any] = [
                "attributeName": "d", "duration": 2,
                "frames": [[command, 0, 0], [command, 10, 10]], "frameTimes": [0, 1],
            ]
            XCTAssertNotNil(CraftNativeSvgView.keyframe(frames, at: 1), "\(command)")
        }
        // And the screen still draws what it is given next.
        controller.render(screen(2))
        window.layoutIfNeeded()
        let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
        XCTAssertEqual(label.numberOfLines, 2)
    }

    /// `autoFocus` is for when the field arrives, and for when its author
    /// turns it on. It was applied on every render instead: put the keyboard
    /// away, let anything on the screen update, and it came back (#511).
    /// A Button's title follows the reader's text size as a Text does, at
    /// every size and back. Apple's accessibility audit has sometimes called
    /// the title's text size "partially unsupported" (#558); this is what a
    /// person gets, measured, so a change that stops the title growing fails.
    func testButtonTitleFollowsDynamicTypeLikeText() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Overriding the text size needs iOS 17") }
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "Button", "props": ["key": "more"], "children": ["More actions"]],
            ["type": "Text", "props": ["key": "label"], "children": ["More actions"]],
        ]))
        func sizes(_ category: UIContentSizeCategory) throws -> (title: CGFloat, text: CGFloat, height: CGFloat) {
            controller.traitOverrides.preferredContentSizeCategory = category
            controller.view.setNeedsLayout()
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            controller.view.layoutIfNeeded()
            let button = try XCTUnwrap(find(UIButton.self, key: "more", below: controller.view))
            let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
            let title = try XCTUnwrap(button.titleLabel?.font.pointSize)
            return (title, label.font.pointSize, button.frame.height)
        }
        var previous: (title: CGFloat, text: CGFloat, height: CGFloat)?
        for category in [UIContentSizeCategory.large, .extraExtraExtraLarge, .accessibilityLarge, .accessibilityExtraExtraExtraLarge] {
            let measured = try sizes(category)
            XCTAssertEqual(measured.title, measured.text, accuracy: 0.01, "At \(category.rawValue) the Button's title is not the size a Text is")
            if let previous {
                XCTAssertGreaterThan(measured.title, previous.title, "The Button's title did not grow at \(category.rawValue)")
                XCTAssertGreaterThan(measured.height, previous.height, "The Button did not grow to hold its title at \(category.rawValue)")
            }
            previous = measured
        }
        let back = try sizes(.large)
        XCTAssertEqual(back.title, try sizes(.large).text, accuracy: 0.01)
        XCTAssertLessThan(back.title, previous!.title, "The Button's title did not shrink back with the text size")
    }

    func testAutoFocusFocusesOnMountAndWhenTurnedOnButNotOnEveryRender() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        // Waits only for the main queue to run a block, so it returns as soon
        // as it does. A loaded CI simulator, busy with keyboard focus, once
        // took longer than 2 s (#557). The focus assertions after each
        // settle are the test; this limit is not.
        func settle() {
            let settled = expectation(description: "the main queue ran what was scheduled")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { settled.fulfill() }
            wait(for: [settled], timeout: 10)
        }
        for multiline in [false, true] {
            let kind = multiline ? "multiline field" : "field"
            let key = multiline ? "note" : "draft"
            func screen(autoFocus: Bool, status: String) -> [String: Any] {
                document([
                    ["type": "TextInput", "props": ["key": key, "autoFocus": autoFocus, "multiline": multiline]],
                    ["type": "Text", "props": ["key": "status"], "children": [status]],
                ])
            }
            func input() -> UIView? {
                multiline
                    ? find(UITextView.self, key: key, below: controller.view)
                    : find(UITextField.self, key: key, below: controller.view)
            }
            controller.render(screen(autoFocus: true, status: "0:47"))
            let field = try XCTUnwrap(input())
            settle()
            XCTAssertTrue(field.isFirstResponder, "autoFocus focuses the \(kind) it mounts with")

            // The person puts the keyboard away, and a timer on the screen ticks.
            controller.forgetFocusedInput(field)
            window.endEditing(true)
            XCTAssertFalse(field.isFirstResponder)
            controller.render(screen(autoFocus: true, status: "0:46"))
            settle()
            XCTAssertTrue(input() === field, "The render replaced the \(kind), so its focus proved nothing")
            XCTAssertFalse(field.isFirstResponder, "A render that changed something else gave the \(kind) focus again")

            // Its author turns it off, and nothing happens; then on, to ask for focus.
            controller.render(screen(autoFocus: false, status: "0:45"))
            settle()
            XCTAssertFalse(field.isFirstResponder)
            controller.render(screen(autoFocus: true, status: "0:44"))
            settle()
            XCTAssertTrue(input() === field)
            XCTAssertTrue(field.isFirstResponder, "Turning autoFocus on did not focus the \(kind)")

            controller.forgetFocusedInput(field)
            window.endEditing(true)
            controller.render(document([]))
        }
    }

    func testDelayedInputAcknowledgementDoesNotReopenADismissedKeyboard() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "TextInput", "props": ["key": "name"], "events": ["onChangeText": "nameChanged"]],
        ]))
        let name = try XCTUnwrap(find(UITextField.self, key: "name", below: controller.view))
        XCTAssertTrue(name.becomeFirstResponder())
        name.text = "Runner"
        name.sendActions(for: .editingChanged)
        controller.forgetFocusedInput(name)
        window.endEditing(true)
        let settled = expectation(description: "dismissed input acknowledgement settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(name.isFirstResponder, "A completed edit must not undo an explicit keyboard dismissal")
    }

    func testReturnOnANextFieldMovesToTheNextOne() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "TextInput", "props": ["key": "email", "returnKeyType": "next"]],
            ["type": "Text", "props": ["key": "between"], "children": ["Password"]],
            ["type": "TextInput", "props": ["key": "password", "returnKeyType": "go"], "events": ["onSubmitEditing": "signIn"]],
        ]))
        let email = try XCTUnwrap(find(UITextField.self, key: "email", below: controller.view))
        let password = try XCTUnwrap(find(UITextField.self, key: "password", below: controller.view))
        XCTAssertTrue(controller.inputAfter(email) === password)
        XCTAssertNil(controller.inputAfter(password))
        // Return stays in the form (the keyboard is kept), and focus moves on.
        XCTAssertFalse(controller.textFieldShouldReturn(email))
        // `go` with a handler of its own ends editing and fires it, as before.
        XCTAssertTrue(controller.textFieldShouldReturn(password))
    }

    func testAScrollViewInsetsForTheKeyboardAndShowsTheFocusedField() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([[
            "type": "ScrollView", "props": ["key": "form"], "style": ["flex": 1],
            "children": [
                ["type": "View", "props": ["key": "spacer"], "style": ["height": 700]],
                ["type": "TextInput", "props": ["key": "password"], "style": ["height": 44]],
            ],
        ]]))
        controller.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        let password = try XCTUnwrap(find(UITextField.self, key: "password", below: controller.view))
        let keyboard = CGRect(x: 0, y: 500, width: 390, height: 344)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboard),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        controller.view.layoutIfNeeded()
        // The focused field scrolls into view (focus itself needs a running
        // keyboard, which a unit test host does not have).
        controller.scrollIntoView(password, animated: false)
        // Whatever the shrunken safe area does not cover, the inset does, and
        // the field sits above the keyboard.
        let field = password.convert(password.bounds, to: window)
        XCTAssertLessThanOrEqual(field.maxY, keyboard.minY + 0.5)
        XCTAssertGreaterThanOrEqual(scroll.contentInset.bottom, 0)
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil, userInfo: [
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        XCTAssertEqual(scroll.contentInset.bottom, 0)
    }

    /// A scroll view the keyboard covers the end of keeps its keyboard inset
    /// as a layout moves it: a footer under a form shrank while the keyboard
    /// was up, the form grew down under the keyboard, and the inset measured
    /// where it used to end left its last fields there with nothing to scroll.
    func testAScrollViewKeepsItsKeyboardInsetAsALayoutMovesIt() async throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        // The inset follows a layout once its pass is over, on the main
        // queue: each check drains it first.
        func screen(footer: CGFloat) -> [[String: Any]] {
            [["type": "KeyboardAvoidingView", "props": ["key": "avoid", "keyboardVerticalOffset": 100], "style": ["flex": 1], "children": [
                ["type": "ScrollView", "props": ["key": "form"], "style": ["flex": 1], "children": [
                    ["type": "View", "props": ["key": "fields"], "style": ["height": 900]],
                ]],
                ["type": "View", "props": ["key": "footer"], "style": ["height": footer]],
            ]]]
        }
        controller.render(document(screen(footer: 120)))
        controller.view.layoutIfNeeded()
        let form = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        // Nothing has focus, so no keyboard of UIKit's own replaces this one.
        let keyboard = CGRect(x: 0, y: window.bounds.height - 336, width: window.bounds.width, height: 336)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: window.convert(keyboard, to: nil)),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        controller.view.layoutIfNeeded()
        await drainMainQueue()
        func covered() -> CGFloat { max(0, form.convert(form.bounds, to: window).maxY - keyboard.minY) }
        XCTAssertEqual(form.contentInset.bottom, covered(), accuracy: 0.5, "inset for what the keyboard covers")

        controller.render(document(screen(footer: 0)))
        controller.view.layoutIfNeeded()
        await drainMainQueue()
        XCTAssertGreaterThan(covered(), 50, "the form now ends under the keyboard")
        XCTAssertEqual(form.contentInset.bottom, covered(), accuracy: 0.5, "the inset follows the form to where it ends now")
        XCTAssertEqual(form.verticalScrollIndicatorInsets.bottom, covered(), accuracy: 0.5)

        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil, userInfo: [
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        controller.render(document(screen(footer: 120)))
        controller.view.layoutIfNeeded()
        await drainMainQueue()
        XCTAssertEqual(form.contentInset.bottom, 0, "no keyboard, no inset")
    }

    func testFlatListContentInsetsRejectBooleanNumbers() {
        let list = CraftNativeFlatList()
        list.setContentContainerStyle(["padding": true, "paddingBottom": false])
        XCTAssertEqual(list.contentInset, .zero)
    }

    func testScreenNumericStylesRejectBooleanNumbers() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        func content(_ key: String, style: [String: Any] = [:]) -> [String: Any] {
            ["type": "View", "props": ["key": key], "style": style,
             "children": [node("Text", key: "\(key)-text", text: "Numeric style validation", style: ["fontSize": 20])]]
        }
        controller.render(document([
            content("baseline-style"),
            content("boolean-style", style: ["width": true, "height": false, "borderWidth": true, "opacity": false]),
        ]))
        controller.view.layoutIfNeeded()

        let baseline = try XCTUnwrap(find(UIView.self, key: "baseline-style", below: controller.view))
        let view = try XCTUnwrap(find(UIView.self, key: "boolean-style", below: controller.view))
        // UIKit can install its own size constraints during layout. Compare the
        // rendered result to absent styles instead of rejecting those constraints.
        XCTAssertGreaterThan(baseline.bounds.width, 1)
        XCTAssertGreaterThan(baseline.bounds.height, 1)
        XCTAssertEqual(view.bounds.width, baseline.bounds.width, accuracy: 0.001, "Boolean width was treated as numeric")
        XCTAssertEqual(view.bounds.height, baseline.bounds.height, accuracy: 0.001, "Boolean height was treated as numeric")
        XCTAssertEqual(view.layer.borderWidth, 0, "Boolean border width was treated as numeric")
        XCTAssertEqual(view.alpha, 1, accuracy: 0.001, "Boolean opacity changed the native view")
    }

    func testAPressableWithPressFeedbackStillTakesItsPress() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            [
                "type": "Pressable", "props": ["key": "pressable"], "style": ["height": 24],
                "events": ["onPress": "pressed", "onPressIn": "pressIn", "onPressOut": "pressOut"],
                "children": [node("Text", key: "label", text: "Press")],
            ],
            [
                "type": "Pressable", "props": ["key": "disabled", "disabled": true], "style": ["height": 24],
                "events": ["onPress": "pressed"],
                "children": [node("Text", key: "disabled-label", text: "Disabled")],
            ],
        ]))
        let pressable = try XCTUnwrap(find(UIView.self, key: "pressable", below: controller.view))
        let recognizers = pressable.gestureRecognizers ?? []
        let tap = try XCTUnwrap(recognizers.first { $0 is UITapGestureRecognizer })
        let feedback = try XCTUnwrap(recognizers.first { ($0 as? UILongPressGestureRecognizer)?.minimumPressDuration == 0 })
        // The feedback begins as the finger lands; it must not take the touch
        // from the tap that is onPress.
        XCTAssertEqual(feedback.delegate?.gestureRecognizer?(feedback, shouldRecognizeSimultaneouslyWith: tap), true)
        let disabled = try XCTUnwrap(find(UIView.self, key: "disabled", below: controller.view))
        XCTAssertFalse(disabled.isUserInteractionEnabled)
        XCTAssertTrue(disabled.accessibilityTraits.contains(.notEnabled))
    }

    func testNestedPressRecognizersGiveTheInnermostActionFirstRefusal() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "Pressable", "props": ["key": "outer"], "events": ["onPress": "outerPressed"],
            "children": [[
                "type": "Pressable", "props": ["key": "inner"], "events": ["onPress": "innerPressed"],
                "children": [["type": "Text", "props": ["key": "label"], "children": ["Tap"]]],
            ]],
        ]]))

        let outer = try XCTUnwrap(find(UIView.self, key: "outer", below: controller.view))
        let inner = try XCTUnwrap(find(UIView.self, key: "inner", below: controller.view))
        let outerTap = try XCTUnwrap(outer.gestureRecognizers?.first { $0 is UITapGestureRecognizer })
        let innerTap = try XCTUnwrap(inner.gestureRecognizers?.first { $0 is UITapGestureRecognizer })
        let delegate = try XCTUnwrap(outerTap.delegate as? CraftPressGestureDelegate)
        XCTAssertTrue(innerTap.delegate === CraftPressGestureDelegate.shared)
        XCTAssertTrue(delegate.gestureRecognizer(outerTap, shouldRequireFailureOf: innerTap))
        XCTAssertFalse(delegate.gestureRecognizer(innerTap, shouldRequireFailureOf: outerTap))
        XCTAssertFalse(outerTap.cancelsTouchesInView)
    }

    func testModalCloseRequestAndDismissAreIndependentVisibilityEvents() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.evaluateScript("globalThis.__modalEvents = []; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT') { const p = message.payload; __modalEvents.push(p.handlerName + (p.nativeEvent.reason ? ':' + p.nativeEvent.reason : '')); } };")
        controller.render(document([[
            "id": "modal-node", "type": "Modal",
            "props": ["key": "modal", "visible": false, "animationType": "none"],
            "events": ["onShow": "shown", "onRequestClose": "requested", "onDismiss": "dismissed"],
        ]]))
        XCTAssertEqual(controller.evaluateScript("__modalEvents.join('|')")?.toString(), "")
        _ = try controller.applyMutation(batch(1, [
            ["op": "updateNode", "id": "modal-node", "patch": ["props": ["visible": true]]],
        ]))
        let modal = try XCTUnwrap(find(UIView.self, key: "modal", below: controller.view))
        XCTAssertTrue(modal.isUserInteractionEnabled)
        let backdropAction = NSSelectorFromString("backdropTapped")
        XCTAssertTrue(modal.responds(to: backdropAction))
        modal.perform(backdropAction)
        XCTAssertEqual(controller.evaluateScript("__modalEvents.join('|')")?.toString(), "shown|requested:backdrop")
        XCTAssertFalse(modal.isHidden, "A close request waits for the owner's visibility update")
        _ = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "modal-node", "patch": ["props": ["visible": false]]],
        ]))
        XCTAssertTrue(modal.isHidden)
        XCTAssertEqual(controller.evaluateScript("__modalEvents.join('|')")?.toString(), "shown|requested:backdrop|dismissed")
        _ = try controller.applyMutation(batch(3, [
            ["op": "updateNode", "id": "modal-node", "patch": ["props": ["visible": false]]],
        ]))
        XCTAssertEqual(controller.evaluateScript("__modalEvents.length")?.toInt32(), 3, "An unchanged hidden state does not dismiss twice")
        _ = try controller.applyMutation(batch(4, [
            ["op": "updateNode", "id": "modal-node", "patch": ["props": ["visible": true]]],
        ]))
        XCTAssertTrue(modal.isUserInteractionEnabled)
        _ = try controller.applyMutation(batch(5, [
            ["op": "updateNode", "id": "modal-node", "patch": ["props": ["visible": false]]],
        ]))
        XCTAssertEqual(controller.evaluateScript("__modalEvents.join('|')")?.toString(), "shown|requested:backdrop|dismissed|shown|dismissed")
    }

    func testModalDismissCompleteFollowsLayerReleaseAndSkipsStaleClosures() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        screen.evaluateScript("globalThis.events = []; globalThis.__stxNativeCallback = json => { const m = JSON.parse(json); if (m.type === 'EVENT') events.push(m.payload.handlerName); };")
        func render(_ visible: Bool?, animation: String = "slide") {
            let children: [[String: Any]] = visible.map { shown in [[
                "type": "Modal", "props": ["key": "sheet", "visible": shown, "animationType": animation, "presentationStyle": "pageSheet"],
                "events": ["onDismiss": "dismissed", "onDismissComplete": "complete"],
            ]] } ?? []
            screen.render(document(children))
        }
        func events() -> String? { screen.evaluateScript("events.join('|')")?.toString() }
        func until(_ done: @escaping () -> Bool) {
            let condition = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in done() }, object: nil)
            wait(for: [condition], timeout: 5)
        }

        render(true, animation: "none")
        until { screen.presentedViewController?.view.window != nil }
        render(false)
        XCTAssertEqual(events(), "dismissed")
        until { events() == "dismissed|complete" }
        XCTAssertNil(screen.presentedViewController, "completion comes after UIKit releases the sheet")
        render(false, animation: "none")
        XCTAssertEqual(events(), "dismissed|complete")

        render(true, animation: "none")
        until { screen.presentedViewController?.view.window != nil }
        let first = screen.presentedViewController
        render(false)
        render(true, animation: "none")
        until { screen.presentedViewController != nil && screen.presentedViewController !== first }
        XCTAssertEqual(events(), "dismissed|complete|dismissed", "reopening cancels the older completion")
        render(false)
        render(nil)
        until { screen.presentedViewController == nil }
        XCTAssertEqual(events(), "dismissed|complete|dismissed|dismissed", "the discarded scope gets no completion")
    }

    /// A form in a modal whose fields fit the screen until the keyboard
    /// rises: the button at the end has to scroll up above the keyboard. A
    /// trail review's Save sat under the keyboard with nothing to scroll.
    func testAModalFormScrollsItsLastButtonAboveTheKeyboard() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["id": "composer", "type": "Modal", "props": ["key": "composer", "visible": true, "animationType": "none"], "children": [
                ["type": "KeyboardAvoidingView", "props": ["key": "avoid"], "style": ["flex": 1], "children": [
                    ["type": "ScrollView", "props": ["key": "form", "testID": "form"], "style": ["flex": 1], "children": [
                        ["type": "View", "props": ["key": "fields"], "style": ["height": 520]],
                        ["type": "TextInput", "props": ["key": "review", "testID": "review", "multiline": true], "style": ["height": 96]],
                        ["type": "Button", "props": ["key": "save", "testID": "save"], "style": ["height": 50], "children": ["Save review"]],
                    ]],
                ]],
            ]],
        ]))
        controller.view.layoutIfNeeded()
        let form = try XCTUnwrap(find(UIScrollView.self, key: "form", below: controller.view))
        let input = try XCTUnwrap(find(UITextView.self, key: "review", below: controller.view))
        let save = try XCTUnwrap(find(UIButton.self, key: "save", below: controller.view))
        XCTAssertTrue(input.becomeFirstResponder())

        let screen = window.bounds
        let keyboard = CGRect(x: 0, y: screen.height - 336, width: screen.width, height: 336)
        NotificationCenter.default.post(name: UIResponder.keyboardWillChangeFrameNotification, object: nil, userInfo: [
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: keyboard),
            UIResponder.keyboardAnimationDurationUserInfoKey: 0,
            UIResponder.keyboardAnimationCurveUserInfoKey: 0,
        ])
        controller.view.layoutIfNeeded()
        form.layoutIfNeeded()

        // As far as the form scrolls.
        let end = max(-form.adjustedContentInset.top, form.contentSize.height + form.adjustedContentInset.bottom - form.bounds.height)
        form.setContentOffset(CGPoint(x: 0, y: end), animated: false)
        form.layoutIfNeeded()
        let saveFrame = save.convert(save.bounds, to: window)
        XCTAssertLessThanOrEqual(saveFrame.maxY, keyboard.minY + 0.5, "Save review cannot be scrolled out from under the keyboard (form \(form.frame), content \(form.contentSize), inset \(form.adjustedContentInset))")
    }

    func testHidingAModalDismissesItsKeyboardWithoutRestoringHiddenInputFocus() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "TextInput", "props": ["key": "outside"]],
            ["id": "review-modal", "type": "Modal", "props": ["key": "modal", "visible": true, "animationType": "none"],
                "children": [["type": "TextInput", "props": ["key": "review", "multiline": true], "events": ["onChangeText": "reviewChanged"]]]],
        ]))
        controller.view.layoutIfNeeded()
        let input = try XCTUnwrap(find(UITextView.self, key: "review", below: controller.view))
        XCTAssertTrue(input.becomeFirstResponder())
        input.text = "A trail review"
        controller.textViewDidChange(input)
        _ = try controller.applyMutation(batch(1, [
            ["op": "updateNode", "id": "review-modal", "patch": ["props": ["visible": false]]],
        ]))
        XCTAssertFalse(input.isFirstResponder, "Saving or cancelling a modal must dismiss its keyboard")
        let settled = expectation(description: "hidden modal input acknowledgement settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(input.isFirstResponder, "A delayed input acknowledgement cannot reopen the keyboard")
        _ = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "review-modal", "patch": ["props": ["visible": true]]],
        ]))
        XCTAssertFalse(input.isFirstResponder, "Reopening the modal waits for an explicit focus")
        XCTAssertTrue(input.becomeFirstResponder())
        let outside = try XCTUnwrap(find(UITextField.self, key: "outside", below: controller.view))
        XCTAssertTrue(outside.becomeFirstResponder())
        _ = try controller.applyMutation(batch(3, [
            ["op": "updateNode", "id": "review-modal", "patch": ["props": ["visible": false]]],
        ]))
        XCTAssertTrue(outside.isFirstResponder, "Hiding a modal must not dismiss another field's keyboard")
    }

    func testAShownModalInAScrollViewCoversTheScreenAndTakesItsTouches() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([[
            "type": "ScrollView", "props": ["key": "page"], "style": ["flex": 1],
            "children": [
                ["type": "View", "props": ["key": "spacer"], "style": ["height": 2000]],
                [
                    "type": "Modal", "props": ["key": "modal", "visible": true, "transparent": true, "animationType": "none"],
                    "children": [["type": "Button", "props": ["key": "close"], "events": ["onPress": "close"], "children": ["Close"]]],
                ],
            ],
        ]]))
        controller.view.layoutIfNeeded()
        let page = try XCTUnwrap(find(UIScrollView.self, key: "page", below: controller.view))
        page.setContentOffset(CGPoint(x: 0, y: 1200), animated: false)
        controller.view.layoutIfNeeded()
        let modal = try XCTUnwrap(find(UIView.self, key: "modal", below: controller.view))
        // Over the screen, not over the scroll content wherever it scrolled.
        XCTAssertTrue(modal.superview === controller.view)
        XCTAssertEqual(modal.frame, controller.view.bounds)
        XCTAssertTrue(modal.isUserInteractionEnabled)
        let close = try XCTUnwrap(find(UIButton.self, key: "close", below: modal))
        modal.layoutIfNeeded()
        let center = close.convert(CGPoint(x: close.bounds.midX, y: close.bounds.midY), to: controller.view)
        XCTAssertTrue(controller.view.bounds.contains(center))
        XCTAssertTrue(controller.view.hitTest(center, with: nil) === close)
    }

    func testANonModalOverlayLetsOutsideTouchesReachTheScreen() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "Button", "props": ["key": "underlay"], "style": ["width": 390, "height": 844]],
            ["type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
             "children": [["type": "Button", "props": ["key": "popup-action"], "style": ["width": 120, "height": 44], "children": ["Popup"]]]],
        ]))
        controller.view.layoutIfNeeded()
        let underlay = try XCTUnwrap(find(UIButton.self, key: "underlay", below: controller.view))
        let popup = try XCTUnwrap(find(UIView.self, key: "popup", below: controller.view))
        let popupAction = try XCTUnwrap(find(UIButton.self, key: "popup-action", below: popup))
        let popupPoint = popupAction.convert(CGPoint(x: popupAction.bounds.midX, y: popupAction.bounds.midY), to: controller.view)
        XCTAssertTrue(controller.view.hitTest(popupPoint, with: nil) === popupAction)
        let outside = CGPoint(x: min(underlay.bounds.maxX - 10, 300), y: min(underlay.bounds.maxY - 10, 700))
        XCTAssertTrue(controller.view.hitTest(outside, with: nil) === underlay)
    }

    func testANonModalOverlayUsesItsViewportFrame() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([
            ["type": "View", "props": ["key": "page"], "style": ["flex": 1]],
            ["type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
             "style": ["position": "absolute", "left": 24, "top": 36, "width": 180, "height": 72],
             "children": [["type": "Text", "props": ["key": "label"], "children": ["Popup"]]]],
        ]))
        controller.view.layoutIfNeeded()
        let popup = try XCTUnwrap(find(UIView.self, key: "popup", below: controller.view))
        XCTAssertEqual(popup.frame.origin.x, 24, accuracy: 0.5)
        XCTAssertEqual(popup.frame.origin.y, 36, accuracy: 0.5)
        XCTAssertEqual(popup.frame.size.width, 180, accuracy: 0.5)
        XCTAssertEqual(popup.frame.size.height, 72, accuracy: 0.5)
        XCTAssertNotEqual(popup.frame, controller.view.bounds)
    }

    func testPopupMovedOutOfScrollViewKeepsLiveInputIdentityAndSelection() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["id": "root", "type": "View", "children": [[
            "id": "page", "type": "ScrollView", "props": ["key": "page"], "style": ["height": 120],
            "children": [
                ["id": "spacer", "type": "View", "props": ["key": "spacer"], "style": ["height": 800]],
                ["id": "popup", "type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
                 "children": [["id": "popup-field", "type": "TextInput", "props": ["key": "popup-field"]]]],
            ],
        ]]])

        let field = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
        field.text = "draft"
        let caret = try XCTUnwrap(field.position(from: field.beginningOfDocument, offset: 3))
        field.selectedTextRange = field.textRange(from: caret, to: caret)

        controller.render(["id": "root", "type": "View", "children": [
            ["id": "page", "type": "ScrollView", "props": ["key": "page"], "style": ["height": 120],
             "children": [["id": "spacer", "type": "View", "props": ["key": "spacer"], "style": ["height": 800]]]],
            ["id": "popup", "type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
             "children": [["id": "popup-field", "type": "TextInput", "props": ["key": "popup-field"]]]],
        ]])

        let retained = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
        XCTAssertTrue(field === retained)
        XCTAssertEqual(retained.text, "draft")
        let selection = try XCTUnwrap(retained.selectedTextRange)
        XCTAssertEqual(retained.offset(from: retained.beginningOfDocument, to: selection.start), 3)
    }

    func testPopupReparentingAcrossOpenCloseCyclesRetainsInputIdentity() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let pageWithoutPopup: [String: Any] = [
            "id": "page", "type": "ScrollView", "props": ["key": "page"],
            "style": ["height": 120], "children": [["id": "spacer", "type": "View", "props": ["key": "spacer"], "style": ["height": 800]]],
        ]
        let popup: [String: Any] = [
            "id": "popup", "type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
            "children": [["id": "popup-field", "type": "TextInput", "props": ["key": "popup-field"]]],
        ]
        let pageWithPopup: [String: Any] = [
            "id": "page", "type": "ScrollView", "props": ["key": "page"],
            "style": ["height": 120], "children": [
                ["id": "spacer", "type": "View", "props": ["key": "spacer"], "style": ["height": 800]], popup,
            ],
        ]
        func insideDocument() -> [String: Any] {
            ["id": "root", "type": "View", "children": [pageWithPopup]]
        }
        func openDocument() -> [String: Any] {
            ["id": "root", "type": "View", "children": [pageWithoutPopup, popup]]
        }

        controller.render(insideDocument())
        let original = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
        original.text = "draft"
        let caret = try XCTUnwrap(original.position(from: original.beginningOfDocument, offset: 3))
        original.selectedTextRange = original.textRange(from: caret, to: caret)

        for _ in 0..<3 {
            controller.render(openDocument())
            let opened = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
            XCTAssertTrue(opened === original)
            XCTAssertEqual(opened.text, "draft")
            let openedSelection = try XCTUnwrap(opened.selectedTextRange)
            XCTAssertEqual(opened.offset(from: opened.beginningOfDocument, to: openedSelection.start), 3)

            controller.render(insideDocument())
            let closed = try XCTUnwrap(find(UITextField.self, key: "popup-field", below: controller.view))
            XCTAssertTrue(closed === original)
        }

        controller.render(["id": "root", "type": "View", "children": [pageWithoutPopup]])
        XCTAssertNil(find(UITextField.self, key: "popup-field", below: controller.view))
    }

    func testANonModalOverlayDoesNotDismissABlockingModalBelowIt() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.evaluateScript("globalThis.__dismissed = 0; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT' && message.payload.handlerName === 'underlyingDismissed') __dismissed++; };")
        controller.render(document([
            ["type": "Modal", "props": ["key": "underlying", "visible": true, "animationType": "none"],
             "events": ["onRequestClose": "underlyingDismissed"]],
            ["type": "Modal", "props": ["key": "popup", "visible": true, "nonModal": true, "animationType": "none"],
             "style": ["position": "absolute", "left": 24, "top": 36, "width": 160, "height": 72],
             "children": [["type": "Text", "props": ["key": "label"], "children": ["Popup"]]]],
        ]))
        controller.view.layoutIfNeeded()
        let popup = try XCTUnwrap(find(UIView.self, key: "popup", below: controller.view))
        let outside = CGPoint(x: controller.view.bounds.maxX - 20, y: controller.view.bounds.maxY - 20)
        XCTAssertTrue(controller.view.hitTest(outside, with: nil) === popup)
        XCTAssertEqual(controller.evaluateScript("__dismissed")?.toInt32(), 0)
    }

    func testASliderReportsTheDecimalItShows() {
        // UISlider keeps a Float; the script hears the number, not its
        // binary neighbour.
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(0.8), 0.8)
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(Float(0.3)), 0.3)
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(42), 42)
        // Nine steps of 0.1 in Floats is 0.90000004; the step says one place.
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(Float(0.1) * 9, step: 0.1), 0.9)
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(Float(0.25) * 3, step: 0.25), 0.75)
        XCTAssertEqual(CraftNativeScreenController.sliderEventValue(7, step: 1), 7)
    }

    func testAScrollDragCanCancelButtonsAndFieldsWhileValueControlsKeepTracking() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "ScrollView", "props": ["key": "page"], "style": ["height": 120],
            "children": [
                ["type": "Button", "props": ["key": "button"], "children": ["Tap or drag"]],
                ["type": "Checkbox", "props": ["key": "checkbox"]],
                ["type": "Slider", "props": ["key": "slider"]],
                ["type": "Switch", "props": ["key": "switch"]],
                ["type": "TextInput", "props": ["key": "field"]],
                ["type": "DatePicker", "props": ["key": "date"]],
            ],
        ]]))
        let scroll = try XCTUnwrap(find(UIScrollView.self, key: "page", below: controller.view))
        XCTAssertFalse(scroll.delaysContentTouches, "ordinary taps still reach controls immediately")
        for key in ["button", "checkbox"] {
            let button = try XCTUnwrap(find(UIButton.self, key: key, below: scroll))
            XCTAssertTrue(scroll.touchesShouldCancel(in: button), "\(key) must yield to a scroll drag")
        }
        let field = try XCTUnwrap(find(UITextField.self, key: "field", below: scroll))
        XCTAssertTrue(scroll.touchesShouldCancel(in: field), "a drag over a row's field must scroll its page")
        for key in ["slider", "switch", "date"] {
            let control = try XCTUnwrap(find(UIControl.self, key: key, below: scroll))
            XCTAssertFalse(scroll.touchesShouldCancel(in: control), "\(key) retains its tracking gesture")
        }
    }

    func testANestedScrollViewsDragDoesNotScrollItsParent() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.render(document([[
            "type": "ScrollView", "props": ["key": "page"], "style": ["flex": 1],
            "children": [
                ["type": "ScrollView", "props": ["key": "strip"], "style": ["height": 72], "children": [
                    ["type": "View", "props": ["key": "tall"], "style": ["height": 600]],
                ]],
                ["type": "FlatList", "props": ["key": "list"], "style": ["height": 72], "children": [
                    ["type": "Text", "props": ["key": "row"], "children": ["Row"]],
                ]],
                ["type": "View", "props": ["key": "spacer"], "style": ["height": 1200]],
            ],
        ]]))
        controller.view.layoutIfNeeded()
        let page = try XCTUnwrap(find(UIScrollView.self, key: "page", below: controller.view))
        let strip = try XCTUnwrap(find(UIScrollView.self, key: "strip", below: controller.view))
        let list = try XCTUnwrap(find(UIScrollView.self, key: "list", below: controller.view))
        for (inner, name) in [(strip, "ScrollView"), (list, "FlatList")] {
            let delegate = try XCTUnwrap(inner.panGestureRecognizer.delegate, name)
            // UIKit gives a drag to one of the two; answering yes scrolled both.
            XCTAssertEqual(delegate.gestureRecognizer?(inner.panGestureRecognizer, shouldRecognizeSimultaneouslyWith: page.panGestureRecognizer), false, name)
            XCTAssertEqual(page.panGestureRecognizer.delegate?.gestureRecognizer?(page.panGestureRecognizer, shouldRecognizeSimultaneouslyWith: inner.panGestureRecognizer), false, name)
            // Other gestures, the back-swipe's and the tab swipe's among them,
            // still decide for themselves alongside a scroll view's pan.
            let other = UIPanGestureRecognizer()
            controller.view.addGestureRecognizer(other)
            defer { controller.view.removeGestureRecognizer(other) }
            XCTAssertEqual(delegate.gestureRecognizer?(inner.panGestureRecognizer, shouldRecognizeSimultaneouslyWith: other), true, name)
        }
    }

    func testADatePickerPicksADayOrAClassTime() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "DatePicker", "props": ["key": "time", "mode": "time", "value": "07:30", "minuteInterval": 5], "events": ["onValueChange": "picked"]],
            ["type": "DatePicker", "props": ["key": "day", "value": "2026-10-12", "minimumDate": "2026-10-01", "maximumDate": "2026-12-31"]],
            ["type": "DatePicker", "props": ["key": "invalid-interval", "mode": "time", "minuteInterval": true]],
        ]))
        let time = try XCTUnwrap(find(UIDatePicker.self, key: "time", below: controller.view))
        let day = try XCTUnwrap(find(UIDatePicker.self, key: "day", below: controller.view))
        let invalid = try XCTUnwrap(find(UIDatePicker.self, key: "invalid-interval", below: controller.view))
        XCTAssertEqual(time.datePickerMode, .time)
        XCTAssertEqual(time.preferredDatePickerStyle, .compact)
        XCTAssertEqual(time.minuteInterval, 5)
        XCTAssertEqual(invalid.minuteInterval, 1)
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time.date)
        XCTAssertEqual(parts.hour, 7)
        XCTAssertEqual(parts.minute, 30)
        XCTAssertEqual(day.datePickerMode, .date)
        XCTAssertEqual(CraftNativeScreenController.datePickerEvent(day.date, mode: .date)["value"] as? String, "2026-10-12")
        XCTAssertNotNil(day.minimumDate)
        XCTAssertEqual(CraftNativeScreenController.datePickerEvent(time.date, mode: .time)["value"] as? String, "07:30")
        XCTAssertEqual(CraftNativeScreenController.pickerDate("2026-10-12T07:30:00Z")?.timeIntervalSince1970, 1_791_790_200)
        XCTAssertEqual(CraftNativeScreenController.pickerDate(1_791_790_200_000 as NSNumber)?.timeIntervalSince1970, 1_791_790_200)
        XCTAssertNil(CraftNativeScreenController.pickerDate("soon"))
        XCTAssertNil(CraftNativeScreenController.countdownDuration("1:x:3"))
    }

    /// Nothing could tell a DatePicker the app's language, so it wrote its
    /// dates in the device's: "Mar 16, 2026" on a German account's screen.
    func testADatePickerWritesItsDatesInTheLocaleItIsGiven() throws {
        let window = try hostWindow()
        let controller = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func document(_ locale: Any?) -> [String: Any] {
            var props: [String: Any] = ["key": "day", "value": "2026-03-16"]
            if let locale { props["locale"] = locale }
            return self.document([
                ["type": "DatePicker", "props": props, "events": ["onValueChange": "picked"]],
                ["type": "DatePicker", "props": ["key": "device", "value": "2026-03-16"]],
            ])
        }
        func texts(_ view: UIView) -> [String] {
            ((view as? UILabel)?.text.map { [$0] } ?? []) + view.subviews.flatMap { texts($0) }
        }
        func written(_ picker: UIDatePicker) -> String {
            controller.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            return texts(picker).joined(separator: " | ")
        }
        controller.render(document("de-DE"))
        let day = try XCTUnwrap(find(UIDatePicker.self, key: "day", below: controller.view))
        let device = try XCTUnwrap(find(UIDatePicker.self, key: "device", below: controller.view))
        XCTAssertEqual(day.locale?.identifier, "de-DE")
        XCTAssertEqual(day.calendar.firstWeekday, 2, "a German week begins on Monday")
        XCTAssertEqual(day.calendar.locale?.identifier, "de-DE")
        XCTAssertEqual(CraftNativeScreenController.datePickerEvent(day.date, mode: .date)["value"] as? String, "2026-03-16", "the day picked is the same day")
        let german = written(day)
        XCTAssertFalse(german.contains("Mar 16"), german)
        XCTAssertTrue(german.contains("16.03.2026") || german.contains("16. M\u{E4}r"), german)

        // Another language, the same picker.
        controller.render(document("fr-FR"))
        XCTAssertTrue(find(UIDatePicker.self, key: "day", below: controller.view) === day)
        XCTAssertEqual(day.locale?.identifier, "fr-FR")
        XCTAssertTrue(written(day).contains("16/03/2026") || written(day).contains("16 mars"), written(day))

        // Taken away, or not a tag at all: the device's again.
        for absent in [nil, "  ", 7] as [Any?] {
            controller.render(document("de-DE"))
            controller.render(document(absent))
            XCTAssertEqual(day.locale?.identifier, device.locale?.identifier)
            XCTAssertEqual(day.calendar.firstWeekday, device.calendar.firstWeekday)
            XCTAssertEqual(written(day), written(device))
        }
    }

    /// Before anyone signs in an app has only the phone to ask for a
    /// language, and `locale` cannot say: its language is the one of the
    /// app's localizations iOS matched, English for an app that declares
    /// only English, on a German phone too.
    func testDeviceInfoListsThePhonesPreferredLanguages() throws {
        guard case .success(let value)? = CraftNativeActions.perform(action: "getDeviceInfo", body: [:], config: CraftConfig()) else {
            return XCTFail("getDeviceInfo is the shared router's")
        }
        let info = try XCTUnwrap(value as? [String: Any])
        let languages = try XCTUnwrap(info["languages"] as? [String])
        XCTAssertFalse(languages.isEmpty)
        XCTAssertEqual(languages, Locale.preferredLanguages, "the phone's own list, in its order")
        for tag in languages {
            XCTAssertFalse(tag.contains("_"), "\(tag) is not a BCP 47 tag")
            XCTAssertFalse((Locale(identifier: tag).languageCode ?? "").isEmpty, tag)
        }
        XCTAssertEqual(info["locale"] as? String, Locale.current.identifier)
        XCTAssertEqual(info["timezone"] as? String, TimeZone.current.identifier)
    }

    func testSwitchKeepsItsControlAndUserValueWhenTheScriptAcknowledgesATap() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func screen(_ value: Bool, _ label: String) -> [String: Any] {
            document([
                ["type": "Switch", "props": ["key": "consent", "value": value], "events": ["onValueChange": "consentChanged"]],
                ["type": "Text", "children": [label]],
            ])
        }
        controller.render(screen(false, "Confirm both"))
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "consent", below: controller.view))
        toggle.setOn(true, animated: true)
        toggle.sendActions(for: .valueChanged)
        controller.render(screen(true, "Ready"))
        XCTAssertTrue(toggle === find(UISwitch.self, key: "consent", below: controller.view))
        XCTAssertTrue(toggle.isOn)
        controller.render(screen(true, "Saving"))
        XCTAssertTrue(toggle.isOn)
        // A document refresh still clears consent when the script asks it to.
        controller.render(screen(false, "Read the updated documents"))
        XCTAssertFalse(toggle.isOn)
    }

    /// On iOS 26 a tap turns the thumb into a glass lens that glides across.
    /// Every render set the switch's colours again, even to the same value,
    /// and on a device that rebuilt its glass: the render from the value
    /// event, a few frames into the tap, took the lens away and the thumb
    /// snapped across. A render that changes nothing leaves the colours and
    /// the enabled state alone; one that changes them still applies them.
    /// A RenderSurface (#578): frames of 0xAARRGGBB words drawn to its box,
    /// scaled with its filter, from a script that addresses it by name.
    func testARenderSurfaceDrawsEachFrameItIsGivenAndAnswersOnlyForItsOwnName() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { host.viewDidDisappear(false); window.isHidden = true }
        host.evaluateScript("""
            globalThis.__surfaceEvents = [];
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'EVENT') __surfaceEvents.push(message.payload);
            };
            globalThis.__present = function(name, words, width, height) {
                try { return String(craft.renderSurface.present(name, words, width, height)); }
                catch (error) { return 'threw ' + (error.code || error.name); }
            };
        """)
        XCTAssertEqual(host.evaluateScript("__stxNativeBridge.capabilities.indexOf('renderSurface') >= 0")?.toBool(), true,
                       "a host with a Metal GPU offers the capability")
        func events(_ handler: String) -> [[String: Any]] {
            host.evaluateScript("__surfaceEvents.filter(e => e.handlerName === '\(handler)').map(e => e.nativeEvent)")?.toArray() as? [[String: Any]] ?? []
        }
        func wait(_ what: String, _ condition: () -> Bool) {
            let deadline = Date().addingTimeInterval(3)
            while !condition(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            XCTAssertTrue(condition(), what)
        }
        func present(_ name: String, _ words: String, _ width: Double, _ height: Double) -> String? {
            host.evaluateScript("__present('\(name)', \(words), \(width), \(height))")?.toString()
        }
        func surface(_ key: String, width: Double = 40, filter: String? = nil) -> [String: Any] {
            var props: [String: Any] = ["key": key, "surface": "map"]
            if let filter { props["filter"] = filter }
            return ["type": "RenderSurface", "props": props, "style": ["width": width, "height": 20],
                    "events": ["onReady": "ready", "onResize": "resized", "onLost": "lost", "onRestored": "restored", "onError": "failed"]]
        }
        let scale = Int(window.screen.scale)

        // Not mounted yet: the name answers nothing.
        XCTAssertEqual(present("map", "new Uint32Array(1)", 1, 1), "threw NOT_FOUND")
        host.render(document([surface("first")]))
        let first = try XCTUnwrap(find(CraftNativeRenderSurfaceView.self, key: "first", below: host.view))
        wait("the surface says it is ready") { !events("ready").isEmpty }
        XCTAssertEqual(events("ready").first?["pixelWidth"] as? Int, 40 * scale)
        XCTAssertEqual(events("ready").first?["pixelHeight"] as? Int, 20 * scale)
        XCTAssertEqual(events("ready").first?["width"] as? Double, 40)

        // Red on the left, blue on the right, each to its own half (nearest).
        XCTAssertEqual(present("map", "new Uint32Array([0xFFFF0000, 0xFF0000FF])", 2, 1), "true")
        wait("the frame is drawn") { first.drawnFrames >= 1 }
        var pixels = try XCTUnwrap(first.readPixels())
        let width = 40 * scale
        XCTAssertEqual(pixels.count, width * 20 * scale)
        XCTAssertEqual(pixels[0], 0xFFFF0000)
        XCTAssertEqual(pixels[width / 2 - 1], 0xFFFF0000, "nearest keeps the left half red to its edge")
        XCTAssertEqual(pixels[width / 2], 0xFF0000FF)
        XCTAssertEqual(pixels[pixels.count - 1], 0xFF0000FF)

        // A view into a larger buffer is read from where it starts.
        XCTAssertEqual(present("map", "new Uint32Array([0xFFFFFFFF, 0xFF00FF00, 0xFF00FF00]).subarray(1)", 2, 1), "true")
        wait("the second frame is drawn") { (first.readPixels()?.first).map { $0 == 0xFF00FF00 } == true }

        // Linear blends across the middle; the box's new size is reported.
        host.render(document([surface("first", width: 60, filter: "linear")]))
        wait("the resize is reported") { events("resized").last?["pixelWidth"] as? Int == 60 * scale }
        XCTAssertEqual(present("map", "new Uint32Array([0xFFFF0000, 0xFF0000FF])", 2, 1), "true")
        wait("the linear frame is drawn") { first.readPixels()?.count == 60 * scale * 20 * scale && first.readPixels()?.first == 0xFFFF0000 }
        pixels = try XCTUnwrap(first.readPixels())
        let middle = pixels[60 * scale / 2]
        XCTAssertTrue(middle != 0xFFFF0000 && middle != 0xFF0000FF && (middle >> 16) & 0xFF > 0 && middle & 0xFF > 0,
                      "linear mixes red and blue at the middle, got \(String(middle, radix: 16))")

        // Bad frames throw and draw nothing.
        XCTAssertEqual(present("map", "new Uint32Array(3)", 2, 1), "threw TypeError", "a wrong word count")
        XCTAssertEqual(present("map", "new Int32Array(2)", 2, 1), "threw TypeError", "not a Uint32Array")
        XCTAssertEqual(present("map", "new Uint32Array(2)", 2.5, 1), "threw TypeError", "a fractional width")
        XCTAssertEqual(present("map", "new Uint32Array(1)", 0, 1), "threw TypeError", "an empty frame")
        XCTAssertEqual(present("", "new Uint32Array(1)", 1, 1), "threw TypeError", "no name")

        // A second surface of the same name is an error and stays blank; the first keeps drawing.
        host.render(document([surface("first", width: 60, filter: "linear"), surface("second")]))
        wait("the duplicate is reported") { events("failed").contains { $0["code"] as? String == "DUPLICATE" } }
        let second = try XCTUnwrap(find(CraftNativeRenderSurfaceView.self, key: "second", below: host.view))
        let drawn = first.drawnFrames
        XCTAssertEqual(present("map", "new Uint32Array([0xFF000000, 0xFF000000])", 2, 1), "true")
        wait("the first surface still draws") { first.drawnFrames > drawn }
        XCTAssertEqual(second.drawnFrames, 0, "the duplicate drew a frame")

        // Lost in the background, back on return; a lost surface takes no frame.
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        wait("the loss is reported") { events("lost").first?["reason"] as? String == "background" }
        XCTAssertEqual(present("map", "new Uint32Array(2)", 2, 1), "false")
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        wait("the return is reported") { !events("restored").isEmpty }
        XCTAssertNil(first.readPixels(), "nothing is kept across a loss")
        XCTAssertEqual(present("map", "new Uint32Array([0xFFFF0000, 0xFFFF0000])", 2, 1), "true")
        wait("frames are taken again") { first.readPixels()?.first == 0xFFFF0000 }

        // Removed: the name answers nothing until a new surface mounts under it.
        host.render(document([]))
        XCTAssertEqual(present("map", "new Uint32Array(1)", 1, 1), "threw NOT_FOUND")
        let readies = events("ready").count
        host.render(document([surface("again")]))
        wait("a remount is a new surface with its own ready") { events("ready").count == readies + 1 }
        XCTAssertEqual(present("map", "new Uint32Array(1)", 1, 1), "true")
    }

    /// A host with no Metal GPU (#578): the capability is not offered, the
    /// surface says so once at mount and never becomes ready, and `present`
    /// throws UNAVAILABLE.
    func testARenderSurfaceOnAHostWithoutAGPUSaysSoOnceAndNeverDraws() throws {
        CraftNativeRenderSurfaceView.actsWithoutGPU = true
        defer { CraftNativeRenderSurfaceView.actsWithoutGPU = false }
        let host = CraftNativeScreenController(config: CraftConfig())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { host.viewDidDisappear(false); window.isHidden = true }
        host.evaluateScript("""
            globalThis.__surfaceEvents = [];
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'EVENT') __surfaceEvents.push(message.payload);
            };
        """)
        XCTAssertEqual(host.evaluateScript("__stxNativeBridge.capabilities.indexOf('renderSurface')")?.toInt32(), -1)
        let surface: [String: Any] = ["type": "RenderSurface", "props": ["key": "map", "surface": "map"], "style": ["width": 40, "height": 20],
                                      "events": ["onReady": "ready", "onError": "failed"]]
        host.render(document([surface]))
        host.render(document([surface]))
        let deadline = Date().addingTimeInterval(1)
        while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        XCTAssertEqual(host.evaluateScript("JSON.stringify(__surfaceEvents.map(e => e.handlerName + ':' + (e.nativeEvent.code || '')))")?.toString(),
                       "[\"failed:UNAVAILABLE\"]", "one error at mount, no ready, nothing on the next render")
        XCTAssertEqual(host.evaluateScript("""
            (() => { try { craft.renderSurface.present('map', new Uint32Array(1), 1, 1); return 'none'; } catch (error) { return error.code; } })()
        """)?.toString(), "UNAVAILABLE")
        XCTAssertEqual(try XCTUnwrap(find(CraftNativeRenderSurfaceView.self, key: "map", below: host.view)).drawnFrames, 0)
    }

    /// Display P3 colours (#579), and a colour function the host does not
    /// read: ignored, never drawn as the near-black its first letter used
    /// to scan to.
    func testADisplayP3ColourIsDrawnInP3AndAnUnknownColourFunctionIsIgnored() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        XCTAssertEqual(host.evaluateScript("__stxNativeBridge.capabilities.indexOf('displayP3Colors') >= 0")?.toBool(), true)
        host.render(document([
            ["type": "View", "props": ["key": "wide"], "style": ["width": 10, "height": 10, "backgroundColor": "color(display-p3 1 0 0 / 0.5)"]],
            ["type": "View", "props": ["key": "percent"], "style": ["width": 10, "height": 10, "backgroundColor": "color(display-p3 0% 100% 50%)"]],
            ["type": "View", "props": ["key": "unknown"], "style": ["width": 10, "height": 10, "backgroundColor": "oklch(0.6 0.2 30)"]],
            ["type": "View", "props": ["key": "space"], "style": ["width": 10, "height": 10, "backgroundColor": "color(rec2020 1 0 0)"]],
            ["type": "Text", "props": ["key": "ink"], "style": ["color": "color(display-p3 0 0 1)"], "children": ["P3"]],
        ]))
        func colour(_ key: String) throws -> CGColor? {
            try XCTUnwrap(find(UIView.self, key: key, below: host.view)).backgroundColor?.cgColor
        }
        func p3(_ color: CGColor?) -> [CGFloat]? {
            guard let color, let space = CGColorSpace(name: CGColorSpace.displayP3),
                  let converted = color.converted(to: space, intent: .defaultIntent, options: nil) else { return nil }
            return converted.components?.map { ($0 * 1000).rounded() / 1000 }
        }
        XCTAssertEqual(p3(try colour("wide")), [1, 0, 0, 0.5])
        let extended = try XCTUnwrap(CGColorSpace(name: CGColorSpace.extendedSRGB))
        let red = try XCTUnwrap(try colour("wide")?.converted(to: extended, intent: .defaultIntent, options: nil)?.components)
        XCTAssertGreaterThan(red[0], 1, "a P3 red lies outside sRGB, so it was not clamped to it")
        XCTAssertEqual(p3(try colour("percent")), [0, 1, 0.5, 1])
        // Ignored: the view keeps its default, clear, background.
        XCTAssertEqual(try colour("unknown")?.alpha ?? 0, 0, "oklch is not read, and must not become near-black")
        XCTAssertEqual(try colour("space")?.alpha ?? 0, 0, "only display-p3 is read from color()")
        let ink = try XCTUnwrap(find(UILabel.self, key: "ink", below: host.view))
        XCTAssertEqual(p3(ink.textColor.cgColor), [0, 0, 1, 1])
    }

    /// A heart-rate stream HealthKit stops says why, and one stopped by the
    /// device locking runs again once it is unlocked (#580).
    func testAHeartRateStreamThatStopsSaysWhyAndRunsAgainOnceUnlocked() throws {
        XCTAssertEqual(CraftHealth.heartRateErrorCode(HKError(.errorDatabaseInaccessible)), "DATABASE_INACCESSIBLE")
        XCTAssertEqual(CraftHealth.heartRateErrorCode(HKError(.errorAuthorizationDenied)), "AUTHORIZATION_DENIED")
        XCTAssertEqual(CraftHealth.heartRateErrorCode(NSError(domain: "other", code: 1)), "HEALTH_ERROR")
        let health = CraftHealth.shared
        var heard: [[String: Any]] = []
        health.heartRateErrorSink = { heard.append($0); return true }
        defer { health.heartRateErrorSink = nil; health.stopHeartRateUpdates { _ in } }
        let store = HKHealthStore()
        let type = try XCTUnwrap(HKQuantityType.quantityType(forIdentifier: .heartRate))

        // Locked out by data protection: reported, and run again at once
        // here, since the simulator's protected data is available.
        XCTAssertTrue(UIApplication.shared.isProtectedDataAvailable)
        health.heartRateStreamFailed(HKError(.errorDatabaseInaccessible), store: store, type: type, stream: health.currentHeartRateStream)
        XCTAssertEqual(heard.last?["code"] as? String, "DATABASE_INACCESSIBLE")
        XCTAssertFalse((heard.last?["message"] as? String ?? "").isEmpty)
        XCTAssertTrue(health.heartRateStreamRunning, "the stream must run again once the device is unlocked")

        // Any other failure is reported and the stream stays stopped.
        health.heartRateStreamFailed(HKError(.errorAuthorizationDenied), store: store, type: type, stream: health.currentHeartRateStream)
        XCTAssertEqual(heard.last?["code"] as? String, "AUTHORIZATION_DENIED")
        XCTAssertFalse(health.heartRateStreamRunning)
        NotificationCenter.default.post(name: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil)
        XCTAssertFalse(health.heartRateStreamRunning, "an unlock does not restart a stream HealthKit refused")
    }

    /// A screen at an accessibility text size, for #582 and #583.
    private func screenAtTextSize(_ category: UIContentSizeCategory) -> (CraftNativeScreenController, UIViewController) {
        let parent = UIViewController()
        let host = CraftNativeScreenController(config: CraftConfig())
        parent.addChild(host)
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        parent.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: category), forChild: host)
        host.loadViewIfNeeded()
        return (host, parent)
    }

    /// Segment titles follow the text size like the text around them, held
    /// at 28 points, semibold when selected; widths follow the titles at the
    /// accessibility sizes (#582).
    func testSegmentTitlesFollowTheTextSizeUpToACap() throws {
        func titles(_ category: UIContentSizeCategory) throws -> (normal: UIFont, selected: UIFont, apportions: Bool) {
            let (host, parent) = screenAtTextSize(category)
            _ = parent
            host.render(document([["type": "SegmentedControl", "props": ["key": "period", "value": "week",
                "items": [["label": "Diese Woche", "value": "week"], ["label": "Dieser Monat", "value": "month"], ["label": "Empfohlen", "value": "pick"]]]]]))
            let control = try XCTUnwrap(find(UISegmentedControl.self, key: "period", below: host.view))
            let normal = try XCTUnwrap(control.titleTextAttributes(for: .normal)?[.font] as? UIFont)
            let selected = try XCTUnwrap(control.titleTextAttributes(for: .selected)?[.font] as? UIFont)
            return (normal, selected, control.apportionsSegmentWidthsByContent)
        }
        let standard = try titles(.large)
        XCTAssertEqual(standard.normal.pointSize, UIFontMetrics(forTextStyle: .body).scaledValue(for: 13, compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)), accuracy: 0.5)
        XCTAssertFalse(standard.apportions)
        let largest = try titles(.accessibilityExtraExtraExtraLarge)
        XCTAssertGreaterThan(largest.normal.pointSize, standard.normal.pointSize + 5, "the titles must grow with the text size")
        XCTAssertLessThanOrEqual(largest.normal.pointSize, 28)
        XCTAssertTrue(largest.apportions)
        let weight = { (font: UIFont) in (font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat ?? 0 }
        XCTAssertGreaterThan(weight(largest.selected), weight(largest.normal), "the selected title is heavier")
    }

    /// A word longer than a line hyphenates at the accessibility sizes, in
    /// the phone's language, instead of breaking anywhere; `hyphens` says
    /// otherwise (#583).
    func testLongWordsHyphenateAtTheAccessibilitySizes() throws {
        func paragraph(_ category: UIContentSizeCategory, hyphens: String? = nil) throws -> (factor: Float, language: String?) {
            let (host, parent) = screenAtTextSize(category)
            _ = parent
            var style: [String: Any] = ["width": 80]
            if let hyphens { style["hyphens"] = hyphens }
            host.render(document([["type": "Text", "props": ["key": "label"], "style": style, "children": ["Recommended"]]]))
            let label = try XCTUnwrap(find(UILabel.self, key: "label", below: host.view))
            let attributes = label.attributedText?.attributes(at: 0, effectiveRange: nil) ?? [:]
            return ((attributes[.paragraphStyle] as? NSParagraphStyle)?.hyphenationFactor ?? 0, attributes[NSAttributedString.Key("NSLanguage")] as? String)
        }
        let largest = try paragraph(.accessibilityExtraExtraExtraLarge)
        XCTAssertEqual(largest.factor, 1)
        XCTAssertEqual(largest.language, Locale.preferredLanguages.first)
        XCTAssertEqual(try paragraph(.large).factor, 0, "at the standard sizes words stay whole")
        XCTAssertEqual(try paragraph(.large, hyphens: "auto").factor, 1)
        XCTAssertEqual(try paragraph(.accessibilityExtraExtraExtraLarge, hyphens: "none").factor, 0)
    }

    /// At the accessibility sizes a screen that asks for a large title gets
    /// an inline one: UIKit grows a large title to about 60 points there
    /// (measured: 60 at accessibilityExtraExtraExtraLarge) and truncates it (#584).
    func testALargeTitleGoesInlineAtTheAccessibilitySizes() throws {
        func mode(_ category: UIContentSizeCategory) -> UINavigationItem.LargeTitleDisplayMode {
            let (host, parent) = screenAtTextSize(category)
            _ = parent
            host.evaluateScript("craft.navigation.setOptions({title:'Training programme',largeTitle:true})")
            let deadline = Date().addingTimeInterval(2)
            while host.navigationItem.title != "Training programme", Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            return host.navigationItem.largeTitleDisplayMode
        }
        XCTAssertEqual(mode(.large), .always)
        XCTAssertEqual(mode(.accessibilityExtraExtraExtraLarge), .never)

        // A text-size change while the screen is up moves the title with it.
        let (host, parent) = screenAtTextSize(.large)
        host.evaluateScript("craft.navigation.setOptions({title:'Training programme',largeTitle:true})")
        let deadline = Date().addingTimeInterval(2)
        while host.navigationItem.title != "Training programme", Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertEqual(host.navigationItem.largeTitleDisplayMode, .always)
        func settle() { host.view.setNeedsLayout(); host.view.layoutIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        parent.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: .accessibilityLarge), forChild: host)
        settle()
        XCTAssertEqual(host.navigationItem.largeTitleDisplayMode, .never)
        parent.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: .large), forChild: host)
        settle()
        XCTAssertEqual(host.navigationItem.largeTitleDisplayMode, .always)
    }

    func testARenderThatChangesNothingLeavesTheSwitchColoursAlone() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func screen(_ value: Bool, track: String? = nil) -> [String: Any] {
            var props: [String: Any] = ["key": "consent", "value": value]
            if let track { props["trackColor"] = ["true": track, "false": "#3A3A3C"] }
            return document([
                ["type": "Switch", "props": props, "events": ["onValueChange": "consentChanged"]],
                ["type": "Text", "children": [value ? "On" : "Off"]],
            ])
        }
        for track in [nil, "#34C759"] as [String?] {
            controller.render(screen(false, track: track))
            let toggle = try XCTUnwrap(find(UISwitch.self, key: "consent", below: controller.view))
            // Stand-ins nothing in the host would set: any render that sets the
            // colours again replaces them.
            let sentinel = UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1)
            toggle.onTintColor = sentinel
            toggle.thumbTintColor = sentinel
            toggle.tintColor = sentinel

            toggle.setOn(true, animated: true)
            toggle.sendActions(for: .valueChanged)
            controller.render(screen(true, track: track))
            XCTAssertEqual(toggle.onTintColor, sentinel, "the value event's render set the on colour again (track \(track ?? "none"))")
            XCTAssertEqual(toggle.thumbTintColor, sentinel, "the value event's render set the thumb colour again (track \(track ?? "none"))")
            XCTAssertEqual(toggle.tintColor, sentinel, "the value event's render set the off colour again (track \(track ?? "none"))")
        }

        // A change of colour is still applied.
        controller.render(screen(true, track: "#FF9500"))
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "consent", below: controller.view))
        XCTAssertEqual(toggle.onTintColor?.cgColor.components?.prefix(3).map { ($0 * 255).rounded() }, [255, 149, 0])
    }

    func testControlledSwitchDoesNotInterruptTheNativeTapAnimation() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let screen: ([String: Any]) -> [String: Any] = { props in
            self.document([[
                "type": "Switch",
                "props": ["key": "consent", "value": props["value"] as Any],
                "events": ["onValueChange": "consentChanged"],
            ]])
        }

        controller.render(screen(["value": false]))
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "consent", below: controller.view))
        toggle.setOn(true, animated: true)
        toggle.sendActions(for: .valueChanged)
        controller.render(screen(["value": true]))

        XCTAssertTrue(toggle.isOn)
        XCTAssertEqual(toggle.layer.animationKeys() ?? [], [], "the reconciliation must not add a second switch animation")
    }

    func testSwitchColorMutationsRetainControlAndRestoreSystemAppearance() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "id": "switch", "type": "Switch", "props": ["key": "switch", "value": false],
        ]]))
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "switch", below: controller.view))
        _ = try controller.applyMutation(batch(1, [[
            "op": "updateNode", "id": "switch", "patch": ["props": [
                "value": true, "trackColor": ["true": "#ff0000", "false": "#0000ff"],
                "thumbColor": "#ffff00", "ios_backgroundColor": "#00ff00",
            ]],
        ]]))
        XCTAssertTrue(toggle === find(UISwitch.self, key: "switch", below: controller.view))
        XCTAssertTrue(toggle.isOn)
        XCTAssertEqual(toggle.onTintColor, UIColor.red)
        XCTAssertEqual(toggle.tintColor, UIColor.green, "the explicit iOS track fill takes precedence")
        XCTAssertEqual(toggle.thumbTintColor, UIColor.yellow)

        _ = try controller.applyMutation(batch(2, [[
            "op": "updateNode", "id": "switch", "patch": ["props": [
                "value": false, "trackColor": NSNull(), "thumbColor": NSNull(), "ios_backgroundColor": NSNull(),
            ]],
        ]]))
        XCTAssertTrue(toggle === find(UISwitch.self, key: "switch", below: controller.view))
        XCTAssertFalse(toggle.isOn)
        XCTAssertNil(toggle.onTintColor)
        XCTAssertNil(toggle.thumbTintColor)
    }

    func testSwitchReceivesNativeTouchesWhenMountedInAFlowView() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        let window = try hostWindow()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "View",
            "props": ["key": "root"],
            "children": [["type": "Switch", "props": ["testID": "native-switch"]]],
        ]]))
        // Hit testing needs the same mounted, laid-out hierarchy as a real
        // screen. An unattached controller can still have a zero-sized root.
        controller.view.layoutIfNeeded()
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "native-switch", below: controller.view))
        XCTAssertTrue(toggle.isUserInteractionEnabled)
        XCTAssertTrue(toggle.isEnabled)
        XCTAssertGreaterThan(toggle.bounds.width, 0)
        XCTAssertGreaterThan(toggle.bounds.height, 0)
        let point = toggle.convert(CGPoint(x: toggle.bounds.midX, y: toggle.bounds.midY), to: controller.view)
        XCTAssertTrue(controller.view.bounds.contains(point))
        let hit = controller.view.hitTest(point, with: nil)
        XCTAssertTrue(hit === toggle || hit?.isDescendant(of: toggle) == true)
    }

    func testUncontrolledSwitchKeepsItsNativeValueAcrossReconciliation() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let screen = document([[
            "type": "Switch",
            "props": ["key": "uncontrolled-switch"],
        ]])
        controller.render(screen)
        let toggle = try XCTUnwrap(find(UISwitch.self, key: "uncontrolled-switch", below: controller.view))
        toggle.setOn(true, animated: false)
        controller.render(screen)
        XCTAssertTrue(toggle.isOn)
    }

    func testNativeControlAccessibilityKeepsInteractionTraitsWithoutAuthoredRoles() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "Switch", "props": ["key": "toggle", "value": true]],
            ["type": "Slider", "props": ["key": "slider", "value": 0.5]],
            ["type": "Picker", "props": ["key": "picker", "items": [["label": "One", "value": "one"]]]],
            ["type": "DatePicker", "props": ["key": "date"]],
        ]))

        let toggle = try XCTUnwrap(find(UISwitch.self, key: "toggle", below: controller.view))
        let slider = try XCTUnwrap(find(UISlider.self, key: "slider", below: controller.view))
        let picker = try XCTUnwrap(find(CraftNativePickerView.self, key: "picker", below: controller.view))
        let date = try XCTUnwrap(find(UIDatePicker.self, key: "date", below: controller.view))
        XCTAssertEqual(toggle.accessibilityTraits, UISwitch().accessibilityTraits)
        XCTAssertTrue(slider.accessibilityTraits.contains(.adjustable))
        XCTAssertTrue(picker.isAccessibilityElement)
        XCTAssertTrue(picker.accessibilityTraits.contains(.button))
        XCTAssertEqual(picker.accessibilityValue, "One")
        XCTAssertEqual(picker.accessibilityContainerType, .none)
        XCTAssertFalse(date.isAccessibilityElement)
        XCTAssertFalse(date.accessibilityTraits.contains(.adjustable))
    }

    /// #647: UIDatePicker is a composite UIKit control across wheels/countdown,
    /// compact, and inline styles. Flattening the outer picker into an
    /// `.adjustable` leaf hid UIKit's independently adjustable hour/minute
    /// wheels and exposed a no-op Increment action.
    func testDatePickerAccessibilityPreservesWheelsCompactAndInlineAcrossUpdates() throws {
        let window = try hostWindow()
        let controller = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        func renderPickers(duration: Int, countdownLabel: String? = "Time Goal") {
            var countdownProps: [String: Any] = [
                "key": "countdown",
                "testID": "goal-duration",
                "mode": "countdown",
                "display": "wheels",
                "minuteInterval": 1,
                "locale": "en",
                "value": duration,
            ]
            if let countdownLabel { countdownProps["accessibilityLabel"] = countdownLabel }
            controller.render(document([
                ["type": "DatePicker", "props": countdownProps, "style": ["height": 216, "width": 320], "events": ["onChange": "picked"]],
                ["type": "DatePicker", "props": [
                    "key": "compact",
                    "testID": "compact-date",
                    "mode": "date",
                    "display": "compact",
                    "locale": "en",
                    "value": "2026-10-12",
                    "accessibilityLabel": "Start Date",
                ]],
                ["type": "DatePicker", "props": [
                    "key": "inline",
                    "testID": "inline-date",
                    "mode": "date",
                    "display": "inline",
                    "locale": "en",
                    "value": "2026-10-12",
                    "accessibilityLabel": "Calendar",
                ]],
            ]))
            controller.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }

        func findPickerView(in view: UIView) -> UIPickerView? {
            if let pickerView = view as? UIPickerView { return pickerView }
            for subview in view.subviews {
                if let found = findPickerView(in: subview) { return found }
            }
            return nil
        }

        renderPickers(duration: 1800)

        let countdown = try XCTUnwrap(find(UIDatePicker.self, key: "goal-duration", below: controller.view))
        let compact = try XCTUnwrap(find(UIDatePicker.self, key: "compact-date", below: controller.view))
        let inline = try XCTUnwrap(find(UIDatePicker.self, key: "inline-date", below: controller.view))

        // Outer countdown picker stays a semantic group, never an adjustable leaf.
        XCTAssertFalse(countdown.isAccessibilityElement)
        XCTAssertEqual(countdown.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(countdown.accessibilityLabel, "Time Goal")
        XCTAssertEqual(countdown.accessibilityIdentifier, "goal-duration")
        XCTAssertFalse(countdown.accessibilityTraits.contains(.adjustable))

        // Compact and inline date pickers also remain semantic containers so UIKit's
        // date/time buttons and calendar grid remain reachable.
        XCTAssertFalse(compact.isAccessibilityElement)
        XCTAssertEqual(compact.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(compact.accessibilityLabel, "Start Date")
        XCTAssertFalse(compact.accessibilityTraits.contains(.adjustable))
        XCTAssertFalse(compact.subviews.isEmpty)

        XCTAssertFalse(inline.isAccessibilityElement)
        XCTAssertEqual(inline.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(inline.accessibilityLabel, "Calendar")
        XCTAssertFalse(inline.accessibilityTraits.contains(.adjustable))
        XCTAssertFalse(inline.subviews.isEmpty)

        // Countdown picker exposes UIKit's internal 2-wheel UIPickerView (hours + minutes).
        let pickerView = try XCTUnwrap(findPickerView(in: countdown))
        XCTAssertEqual(pickerView.numberOfComponents, 2)
        XCTAssertEqual(pickerView.selectedRow(inComponent: 0), 0)
        XCTAssertEqual(pickerView.selectedRow(inComponent: 1) % 60, 30)

        // Independent minute wheel change (30 -> 31 min) + reactive re-render preserves
        // semanticGroup, label, and non-leaf accessibility.
        renderPickers(duration: 1860)
        XCTAssertFalse(countdown.isAccessibilityElement)
        XCTAssertEqual(countdown.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(countdown.accessibilityLabel, "Time Goal")
        XCTAssertFalse(countdown.accessibilityTraits.contains(.adjustable))
        XCTAssertEqual(pickerView.selectedRow(inComponent: 0), 0)
        XCTAssertEqual(pickerView.selectedRow(inComponent: 1) % 60, 31)

        // Independent hour wheel change (0h 31m -> 1h 31m) + reactive re-render preserves
        // semanticGroup, label, and updated wheel selections.
        renderPickers(duration: 5460)
        XCTAssertFalse(countdown.isAccessibilityElement)
        XCTAssertEqual(countdown.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(countdown.accessibilityLabel, "Time Goal")
        XCTAssertFalse(countdown.accessibilityTraits.contains(.adjustable))
        XCTAssertEqual(pickerView.selectedRow(inComponent: 0), 1)
        XCTAssertEqual(pickerView.selectedRow(inComponent: 1) % 60, 31)

        // Removing the label clears semanticGroup while keeping children accessible.
        renderPickers(duration: 5460, countdownLabel: nil)
        XCTAssertFalse(countdown.isAccessibilityElement)
        XCTAssertEqual(countdown.accessibilityContainerType, .none)
        XCTAssertNil(countdown.accessibilityLabel)
        XCTAssertEqual(pickerView.numberOfComponents, 2)
    }

    func testTouchableAccessibilityInfersDestinationsAndPreservesAuthoredRoles() throws {
        for type in ["Pressable", "TouchableOpacity", "TouchableHighlight"] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            controller.loadViewIfNeeded()
            controller.render(document([
                ["type": type, "props": ["key": "plain"]],
                ["type": type, "props": ["key": "linked", "href": "/details"]],
                ["type": type, "props": ["key": "authored", "href": "/details", "accessibilityRole": "button"]],
            ]))
            let plain = try XCTUnwrap(find(UIView.self, key: "plain", below: controller.view))
            let linked = try XCTUnwrap(find(UIView.self, key: "linked", below: controller.view))
            let authored = try XCTUnwrap(find(UIView.self, key: "authored", below: controller.view))
            XCTAssertTrue(plain.isAccessibilityElement)
            XCTAssertTrue(plain.accessibilityTraits.contains(.button))
            XCTAssertTrue(linked.accessibilityTraits.contains(.link))
            XCTAssertFalse(linked.accessibilityTraits.contains(.button))
            XCTAssertTrue(authored.accessibilityTraits.contains(.button))
            XCTAssertFalse(authored.accessibilityTraits.contains(.link))
            controller.render(document([
                ["type": type, "props": ["key": "plain", "to": "/details"]],
                ["type": type, "props": ["key": "linked"]],
                ["type": type, "props": ["key": "authored", "href": "/details", "accessibilityRole": "button"]],
            ]))
            XCTAssertTrue(plain === find(UIView.self, key: "plain", below: controller.view))
            XCTAssertTrue(plain.accessibilityTraits.contains(.link))
            XCTAssertTrue(linked.accessibilityTraits.contains(.button))
            XCTAssertFalse(linked.accessibilityTraits.contains(.link))
        }
    }

    func testListsExposeSharedListAccessibilityRoleWithoutOverridingAuthoredRoles() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            ["type": "FlatList", "props": ["key": "flat"]],
            ["type": "SectionList", "props": ["key": "section"]],
            ["type": "FlatList", "props": ["key": "authored", "accessibilityRole": "region"]],
        ]))

        let flat = try XCTUnwrap(find(UIView.self, key: "flat", below: controller.view))
        let section = try XCTUnwrap(find(UIView.self, key: "section", below: controller.view))
        let authored = try XCTUnwrap(find(UIView.self, key: "authored", below: controller.view))
        XCTAssertFalse(flat.isAccessibilityElement)
        XCTAssertFalse(section.isAccessibilityElement)
        XCTAssertEqual(authored.accessibilityContainerType, .none)
    }

    func testLabelledModalAndDrawerExposeTheirInteractiveChildren() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([
            [
                "type": "Modal",
                "props": ["key": "labelled-modal", "visible": true, "accessibilityLabel": "Outer dialog"],
                "children": [["type": "Button", "props": ["key": "modal-action"], "children": ["Open nested"]]],
            ],
            [
                "type": "Drawer",
                "props": ["key": "labelled-drawer", "accessibilityLabel": "Filters"],
                "children": [["type": "Button", "props": ["key": "drawer-action"], "children": ["Apply"]]],
            ],
        ]))

        let modal = try XCTUnwrap(find(UIView.self, key: "labelled-modal", below: controller.view))
        let drawer = try XCTUnwrap(find(UIView.self, key: "labelled-drawer", below: controller.view))
        XCTAssertFalse(modal.isAccessibilityElement)
        XCTAssertFalse(drawer.isAccessibilityElement)
        XCTAssertEqual(modal.accessibilityLabel, "Outer dialog")
        XCTAssertEqual(drawer.accessibilityLabel, "Filters")
        XCTAssertEqual(modal.accessibilityContainerType, .semanticGroup)
        XCTAssertEqual(drawer.accessibilityContainerType, .semanticGroup)
        XCTAssertTrue(try XCTUnwrap(find(UIButton.self, key: "modal-action", below: modal)).isAccessibilityElement)
        XCTAssertTrue(try XCTUnwrap(find(UIButton.self, key: "drawer-action", below: drawer)).isAccessibilityElement)
    }

    func testHiddenSubtreeDoesNotLeakIntoAParentAccessibleName() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        for hidden in [true, false, true] {
            controller.render(document([
                ["type": "View", "props": ["key": "card", "accessibilityRole": "button"], "children": [
                    ["type": "Text", "children": ["Workout"]],
                    ["type": "View", "props": ["key": "detail", "accessibilityHidden": hidden], "children": [
                        ["type": "Text", "children": ["Warm-up"]],
                    ]],
                ]],
            ]))
            let card = try XCTUnwrap(find(UIView.self, key: "card", below: controller.view))
            let detail = try XCTUnwrap(find(UIView.self, key: "detail", below: controller.view))
            XCTAssertFalse(detail.isHidden)
            XCTAssertEqual(detail.accessibilityElementsHidden, hidden)
            XCTAssertEqual(card.accessibilityLabel, hidden ? "Workout" : "Workout, Warm-up")
        }
    }

    /// A plain view with a label was one accessibility element whatever it
    /// held, and UIKit does not look inside an element: the button in a
    /// labelled pager, or the close button in a labelled panel, could not be
    /// reached by VoiceOver at all.
    func testALabelledViewThatHoldsControlsIsANamedGroup() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func document(pagerHasButton: Bool) -> [String: Any] {
            let page: [String: Any] = ["type": "Text", "props": ["key": "page"], "children": ["Welcome"]]
            let next: [String: Any] = ["type": "Pressable", "props": ["key": "next", "accessibilityLabel": "Next"], "events": ["onPress": "next"],
                                       "children": [["type": "Text", "children": ["Next"]]]]
            return self.document([
                ["type": "View", "props": ["key": "pager", "accessibilityLabel": "Tour"], "children": pagerHasButton ? [page, next] : [page]],
                // The control is a plain pressed view two levels down, with no label of its own.
                ["type": "View", "props": ["key": "panel", "accessibilityLabel": "Filters"], "children": [[
                    "type": "View", "props": ["key": "panel-row"], "children": [[
                        "type": "View", "props": ["key": "panel-close"], "events": ["onPress": "close"],
                        "children": [["type": "Text", "children": ["Close"]]],
                    ]],
                ]]],
                ["type": "View", "props": ["key": "form", "accessibilityLabel": "Sign in"], "children": [
                    ["type": "TextInput", "props": ["key": "form-email", "placeholder": "Email"]],
                ]],
                // Only text inside: the label stands in for it, as before.
                ["type": "View", "props": ["key": "summary", "accessibilityLabel": "Order 5, shipped"], "children": [
                    ["type": "Text", "children": ["Order 5"]], ["type": "Text", "children": ["Shipped"]],
                ]],
                // Pressed itself: it stays the one thing to press.
                ["type": "View", "props": ["key": "card", "accessibilityLabel": "Open order 5"], "events": ["onPress": "open"], "children": [
                    ["type": "Button", "props": ["key": "card-more"], "children": ["More"]],
                ]],
                // Said outright, for a box of plain text.
                ["type": "View", "props": ["key": "totals", "accessibilityLabel": "Totals", "accessibilityRole": "group"], "children": [
                    ["type": "Text", "props": ["key": "total"], "children": ["42"]],
                ]],
                ["type": "View", "props": ["key": "unnamed", "accessibilityRole": "group"], "children": [
                    ["type": "Text", "children": ["Plain"]],
                ]],
            ])
        }
        func view(_ key: String) throws -> UIView { try XCTUnwrap(find(UIView.self, key: key, below: controller.view), key) }
        controller.render(document(pagerHasButton: true))

        for (key, label) in [("pager", "Tour"), ("panel", "Filters"), ("form", "Sign in"), ("totals", "Totals")] {
            let group = try view(key)
            XCTAssertFalse(group.isAccessibilityElement, "\(key) must not hide what it holds")
            XCTAssertEqual(group.accessibilityContainerType, .semanticGroup, key)
            XCTAssertEqual(group.accessibilityLabel, label)
        }
        XCTAssertTrue(try view("next").isAccessibilityElement)
        XCTAssertTrue(try view("next").accessibilityTraits.contains(.button))
        XCTAssertTrue(try view("form-email").isAccessibilityElement)
        XCTAssertTrue(try view("total").isAccessibilityElement)

        let summary = try view("summary")
        XCTAssertTrue(summary.isAccessibilityElement)
        XCTAssertEqual(summary.accessibilityContainerType, UIAccessibilityContainerType.none)
        let card = try view("card")
        XCTAssertTrue(card.isAccessibilityElement)
        XCTAssertEqual(card.accessibilityContainerType, UIAccessibilityContainerType.none)
        let unnamed = try view("unnamed")
        XCTAssertFalse(unnamed.isAccessibilityElement)
        XCTAssertEqual(unnamed.accessibilityContainerType, UIAccessibilityContainerType.none, "a group with no name announces nothing")

        // The button goes: the same view is one element again.
        controller.render(document(pagerHasButton: false))
        let pager = try view("pager")
        XCTAssertTrue(pager.isAccessibilityElement)
        XCTAssertEqual(pager.accessibilityContainerType, UIAccessibilityContainerType.none)
        controller.render(document(pagerHasButton: true))
        XCTAssertFalse(pager.isAccessibilityElement)
        XCTAssertEqual(pager.accessibilityContainerType, .semanticGroup)
    }

    func testSwitchAccessibilityTracksNativeValueWithoutAScriptRender() throws {
        for controlled in [false, true] {
            let controller = CraftNativeScreenController(config: CraftConfig())
            controller.loadViewIfNeeded()
            var props: [String: Any] = ["key": "native-toggle"]
            if controlled { props["value"] = false }
            controller.render(document([["type": "Switch", "props": props]]))
            let toggle = try XCTUnwrap(find(UISwitch.self, key: "native-toggle", below: controller.view))
            XCTAssertEqual(toggle.accessibilityValue, "0")
            // UIKit changes before a deferred script callback can reconcile.
            // An uncontrolled switch may never cause another render at all.
            for value in [true, false, true] {
                toggle.setOn(value, animated: false)
                toggle.sendActions(for: .valueChanged)
                XCTAssertEqual(toggle.accessibilityValue, value ? "1" : "0",
                               "the native reading must not depend on a script echo")
            }

            props["accessibilityValue"] = "Custom consent"
            controller.render(document([["type": "Switch", "props": props]]))
            for value in [false, true] {
                toggle.setOn(value, animated: false)
                toggle.sendActions(for: .valueChanged)
                XCTAssertEqual(toggle.accessibilityValue, "Custom consent")
            }
            props.removeValue(forKey: "accessibilityValue")
            controller.render(document([["type": "Switch", "props": props]]))
            toggle.setOn(false, animated: false)
            toggle.sendActions(for: .valueChanged)
            XCTAssertEqual(toggle.accessibilityValue, "0")
            toggle.setOn(true, animated: false)
            toggle.sendActions(for: .valueChanged)
            XCTAssertEqual(toggle.accessibilityValue, "1", "removing an authored value restores live state")
        }
    }

    func testSwitchAccessibilityMatchesUIKitAcrossValueAndEnabledChanges() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        let reference = UISwitch()
        for (value, disabled) in [(false, false), (true, false), (true, true), (false, false)] {
            reference.isOn = value
            reference.isEnabled = !disabled
            controller.render(document([[
                "type": "Switch",
                "props": ["key": "native-toggle", "value": value, "disabled": disabled],
            ]]))
            let toggle = try XCTUnwrap(find(UISwitch.self, key: "native-toggle", below: controller.view))
            XCTAssertEqual(toggle.isOn, reference.isOn)
            XCTAssertEqual(toggle.isEnabled, reference.isEnabled)
            XCTAssertEqual(toggle.accessibilityTraits.rawValue, reference.accessibilityTraits.rawValue,
                           "Craft replaced the system switch's native accessibility identity")
        }
    }

    func testPickerBooleanValuesFallBackToTheirLabels() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.evaluateScript("globalThis.__picked = null; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.payload && message.payload.handlerName === 'picked') globalThis.__picked = message.payload.nativeEvent.value; };")
        controller.render(document([[
            "type": "Picker",
            "props": [
                "key": "boolean-picker",
                "items": [["label": "Boolean option", "value": true], ["label": "String option", "value": "string"]],
            ],
            "events": ["onValueChange": "picked"],
        ]]))

        let picker = try XCTUnwrap(find(CraftNativePickerView.self, key: "boolean-picker", below: controller.view))
        picker.selection(1)()
        picker.selection(0)()
        XCTAssertEqual(controller.evaluateScript("__picked")?.toString(), "Boolean option")
    }

    func testCompactPickerSelectionPreservesValuesAndRejectsStaleMenus() throws {
        let picker = CraftNativePickerView(frame: .zero)
        let options = [CraftNativePickerView.Option(value: "", label: "None", disabled: false),
                       .init(value: "0", label: "Zero", disabled: false),
                       .init(value: "blocked", label: "Unavailable", disabled: true)]
        var chosen: [String] = []
        func update(_ items: [CraftNativePickerView.Option]? = nil, _ value: String? = "", _ enabled: Bool = true, _ handler: String = "first") {
            picker.update(options: items ?? options, selected: value, enabled: enabled, handler: handler,
                          font: .preferredFont(forTextStyle: .body), foreground: .label) { value, _ in chosen.append(value) }
        }
        update()
        XCTAssertTrue(picker.showsMenuAsPrimaryAction)
        XCTAssertGreaterThanOrEqual(picker.intrinsicContentSize.height, 44)
        XCTAssertLessThan(picker.intrinsicContentSize.height, 80, "the default must not reserve a wheel's height")
        XCTAssertEqual(picker.selectedLabel, "None")
        XCTAssertEqual(chosen, [], "mounting cannot emit a change")
        picker.selection(2)()
        XCTAssertEqual(chosen, [], "disabled options cannot emit")
        picker.selection(1)()
        XCTAssertEqual(chosen, ["0"])
        XCTAssertEqual(picker.selectedLabel, "Zero")
        picker.selection(1)()
        XCTAssertEqual(chosen, ["0"], "selecting the current option is a no-op")
        update(options, nil)
        XCTAssertEqual(picker.selectedLabel, "Zero", "an uncontrolled picker keeps its selection")
        let oldOptions = picker.selection(0)
        update([.init(value: "new", label: "New", disabled: false)], "new")
        oldOptions()
        XCTAssertEqual(chosen, ["0"], "an old menu cannot choose a new option at the same index")
        update()
        let disabledLater = picker.selection(1)
        update(options, "", false)
        disabledLater()
        XCTAssertEqual(chosen, ["0"])
        update()
        let oldHandler = picker.selection(1)
        update(options, "", true, "next")
        oldHandler()
        XCTAssertEqual(chosen, ["0"], "a menu cannot call a replacement handler")
        let removed = picker.selection(1)
        picker.detach()
        removed()
        XCTAssertEqual(chosen, ["0"])

        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.evaluateScript("globalThis.__pickerChanges = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.payload?.handlerName === 'picked') __pickerChanges.push(m.payload.nativeEvent.value); };")
        controller.render(document([[
            "type": "Picker", "props": ["key": "compact", "items": [["value": "", "label": "None"], ["value": 0, "label": "Zero"], ["value": 2, "label": "Two"]], "selectedValue": 0, "value": 2, "accessibilityLabel": "Result"],
            "style": ["width": 300], "events": ["onValueChange": "picked"],
        ]]))
        controller.view.layoutIfNeeded()
        let control = try XCTUnwrap(find(CraftNativePickerView.self, key: "compact", below: controller.view))
        XCTAssertEqual(control.selectedLabel, "Zero", "selectedValue takes precedence and numeric zero remains an id")
        XCTAssertTrue(control.isAccessibilityElement)
        XCTAssertTrue(control.accessibilityTraits.contains(.button))
        XCTAssertEqual(control.accessibilityValue, "Zero")
        XCTAssertLessThan(control.frame.height, 80)
        XCTAssertEqual(controller.evaluateScript("__pickerChanges.length")?.toInt32(), 0)
        control.selection(0)()
        XCTAssertEqual(controller.evaluateScript("__pickerChanges[0]")?.toString(), "", "an empty value must not become its label")
        let detached = control.selection(2)
        controller.render(document([["type": "Text", "children": ["Gone"]]]))
        detached()
        XCTAssertEqual(controller.evaluateScript("__pickerChanges.length")?.toInt32(), 1)
    }

    func testTheScriptHearsNewParamsAndTheScreenComingBack() throws {
        let controller = CraftNativeScreenController(config: CraftConfig(), routeName: "Messages", routeParams: ["person": "4"])
        controller.loadViewIfNeeded()
        controller.evaluateScript("globalThis.__heard = []; globalThis.__stxNativeCallback = function(json) { var m = JSON.parse(json); if (m.type === 'ROUTE_PARAMS' || m.type === 'SCREEN_FOCUS') __heard.push(m.type + ':' + (m.type === 'ROUTE_PARAMS' ? m.payload.params.person : m.payload.focused)); };")
        controller.receiveRouteParams(["person": "8", "path": "/m/messages?person=8"])
        XCTAssertEqual(controller.evaluateScript("__stxNativeParams.person")?.toString(), "8")
        // The first showing is the mount; after that, away and back are news.
        controller.screenVisibilityChanged(true)
        controller.screenVisibilityChanged(false)
        controller.screenVisibilityChanged(true)
        controller.screenVisibilityChanged(true)
        XCTAssertEqual(controller.evaluateScript("__heard.join('|')")?.toString(), "ROUTE_PARAMS:8|SCREEN_FOCUS:false|SCREEN_FOCUS:true")
    }

    /// The shell prepares an adjacent tab hidden, ahead of a swipe. That
    /// screen's script must not take itself to be in front: a prepared Record
    /// tab's sign-in guard pushed Login over the Feed at launch.
    func testAScreenPreparedHiddenIsToldSoAndItsFirstShowingIsNews() throws {
        let listen = "globalThis.__heard = []; globalThis.__stxNativeCallback = function(json) { var m = JSON.parse(json); if (m.type === 'SCREEN_FOCUS') __heard.push(String(m.payload.focused)); };"

        // Hidden before its script ran: the script reads it as it starts.
        let early = CraftNativeScreenController(config: CraftConfig(), routeName: "Record")
        early.screenVisibilityChanged(false)
        early.loadViewIfNeeded()
        XCTAssertEqual(early.evaluateScript("String(globalThis.__stxNativeFocused)")?.toString(), "false")
        early.evaluateScript(listen)
        early.screenVisibilityChanged(true)
        XCTAssertEqual(early.evaluateScript("__heard.join('|')")?.toString(), "true")

        // Hidden after its script ran: it hears so, then hears the showing.
        let prepared = CraftNativeScreenController(config: CraftConfig(), routeName: "Menu")
        prepared.loadViewIfNeeded()
        XCTAssertEqual(prepared.evaluateScript("String(globalThis.__stxNativeFocused)")?.toString(), "undefined")
        prepared.evaluateScript(listen)
        prepared.screenVisibilityChanged(false)
        prepared.screenVisibilityChanged(true)
        XCTAssertEqual(prepared.evaluateScript("__heard.join('|')")?.toString(), "false|true")
    }

    func testAVideoTakesItsSourceFromSrcToo() throws {
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(document([[
            "type": "Video", "props": ["key": "clip", "src": "https://example.com/a.mp4", "controls": true], "style": ["height": 200], "events": ["onEnd": "ended"]
        ]]))
        XCTAssertNotNil(find(UIView.self, key: "clip", below: controller.view))
    }

    func testNativeBadgeDoesNotDependOnNotificationCapability() async {
        XCTAssertTrue(CraftNativeActions.capabilities(config: CraftConfig()).contains("badge"))
        guard case .success = await capability("Badge", "set", [3]) else {
            return XCTFail("native badge set failed")
        }
        guard case .success = await capability("Badge", "clear") else {
            return XCTFail("native badge clear failed")
        }
        guard case .failure(let error) = await capability("Badge", "set", [-1]) else {
            return XCTFail("negative badge unexpectedly succeeded")
        }
        XCTAssertEqual(error.code, "INVALID_ARGUMENT")
    }

    func testASharedLinkIsCopiedAsTextAndSentAsALink() throws {
        let url = try XCTUnwrap(URL(string: "https://wildloop.org/trail/21"))
        let link = CraftShareLink(url: url, title: "Craggy Gardens Trail")
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        // Copy: the address as text, which UIPasteboard.string and every
        // paste target read. A URL-only item there pastes as nothing.
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .copyToPasteboard) as? String, url.absoluteString)
        // Everywhere else it stays a URL, for the rich link preview.
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .message) as? URL, url)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .airDrop) as? URL, url)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: nil) as? URL, url)
        XCTAssertEqual(link.activityViewControllerPlaceholderItem(sheet) as? URL, url)
    }

    func testDecodesStreamedTextAcrossSplitCharacters() {
        let bytes = Array("data: đ✓\n".utf8)
        let (first, rest) = CraftNativeEventStreams.decodeUTF8(Data(bytes[0..<7]))
        XCTAssertEqual(first, "data: ")
        let (second, tail) = CraftNativeEventStreams.decodeUTF8(rest + Data(bytes[7...]))
        XCTAssertEqual(first + second, "data: đ✓\n")
        XCTAssertTrue(tail.isEmpty)
    }

    // MARK: fontFamily inheritance

    private func labelFamily(_ key: String, below view: UIView, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        try XCTUnwrap(find(UILabel.self, key: key, below: view)?.font.familyName, key, file: file, line: line)
    }

    /// A family set on a screen's root reaches every text control below it,
    /// as the web's cascade does; the nearest family wins and a control's own
    /// family wins over any inherited one.
    func testFontFamilyIsInheritedFromAncestorsAndYieldsToAnExplicitFamily() throws {
        let courier = try XCTUnwrap(UIFont(name: "Courier", size: 16)).familyName
        let helvetica = try XCTUnwrap(UIFont(name: "Helvetica", size: 16)).familyName
        let system = UIFont.systemFont(ofSize: 16).familyName
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        func screen(_ rootStyle: [String: Any]) -> [String: Any] {
            ["type": "View", "style": rootStyle, "children": [
                ["type": "View", "props": ["key": "outer"], "children": [
                    ["type": "View", "props": ["key": "inner"], "children": [
                        node("Text", key: "grandchild", text: "Deep", style: ["fontWeight": "700"]),
                        node("Button", key: "button", text: "Go"),
                        node("TextInput", key: "input"),
                    ]],
                    node("Text", key: "own", text: "Own", style: ["fontFamily": "Helvetica, sans-serif"]),
                    ["type": "View", "props": ["key": "branch"], "style": ["fontFamily": "Helvetica"], "children": [
                        node("Text", key: "nearest", text: "Nearest"),
                    ]],
                ]],
            ]]
        }
        controller.render(screen(["fontFamily": "Courier, monospace"]))
        XCTAssertEqual(try labelFamily("grandchild", below: controller.view), courier, "from a grandparent container")
        let button = try XCTUnwrap(find(UIButton.self, key: "button", below: controller.view))
        let title = try XCTUnwrap(button.attributedTitle(for: .normal))
        XCTAssertEqual((title.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.familyName, courier, "a button's title")
        XCTAssertEqual(find(UITextField.self, key: "input", below: controller.view)?.font?.familyName, courier, "an input")
        XCTAssertEqual(try labelFamily("own", below: controller.view), helvetica, "an explicit family wins")
        XCTAssertEqual(try labelFamily("nearest", below: controller.view), helvetica, "the nearest ancestor wins")

        // The same views, redrawn without a family anywhere: the system font.
        let label = find(UILabel.self, key: "grandchild", below: controller.view)
        controller.render(screen([:]))
        XCTAssertTrue(label === find(UILabel.self, key: "grandchild", below: controller.view))
        XCTAssertEqual(try labelFamily("grandchild", below: controller.view), system)
        XCTAssertEqual(find(UITextField.self, key: "input", below: controller.view)?.font?.familyName, system)
        XCTAssertEqual(try labelFamily("own", below: controller.view), helvetica)
    }

    /// Rows are drawn later than the list, as they scroll in, and redrawn
    /// only when their own node changes: they still take the family of the
    /// list's ancestors, and a new one when only an ancestor's changes.
    func testFlatListRowsInheritTheirAncestorsFontFamily() throws {
        let courier = try XCTUnwrap(UIFont(name: "Courier", size: 16)).familyName
        let helvetica = try XCTUnwrap(UIFont(name: "Helvetica", size: 16)).familyName
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        func screen(_ family: String) -> [String: Any] {
            ["type": "View", "style": ["flex": 1, "fontFamily": family], "children": [[
                "type": "FlatList", "props": ["key": "list"], "style": ["flex": 1],
                "children": ["a", "b"].map { key -> [String: Any] in
                    ["type": "View", "props": ["key": key], "children": [node("Text", key: "text-\(key)", text: "Row \(key)")]]
                },
            ]]]
        }
        func settle() throws -> CraftNativeFlatList {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            controller.view.layoutIfNeeded()
            let list = try XCTUnwrap(find(CraftNativeFlatList.self, key: "list", below: controller.view))
            list.layoutIfNeeded()
            return list
        }
        controller.render(screen("Courier"))
        var list = try settle()
        XCTAssertEqual(try labelFamily("text-a", below: list), courier)
        XCTAssertEqual(try labelFamily("text-b", below: list), courier)

        controller.render(screen("Helvetica"))
        list = try settle()
        XCTAssertEqual(try labelFamily("text-a", below: list), helvetica, "rows redrawn for an ancestor's new family")
        XCTAssertEqual(try labelFamily("text-b", below: list), helvetica)
    }

    /// A targeted mutation redraws one subtree without its ancestors: it must
    /// keep the family those ancestors gave it.
    func testATargetedSubtreeUpdateKeepsItsInheritedFontFamily() throws {
        let courier = try XCTUnwrap(UIFont(name: "Courier", size: 16)).familyName
        let helvetica = try XCTUnwrap(UIFont(name: "Helvetica", size: 16)).familyName
        let controller = CraftNativeScreenController(config: CraftConfig())
        controller.loadViewIfNeeded()
        controller.render(["id": "root-node", "type": "View", "style": ["fontFamily": "Courier"], "children": []])
        try controller.applyMutation(batch(1, [
            ["op": "createNode", "id": "box-node", "node": ["type": "View", "props": ["testID": "box"]]],
            ["op": "createNode", "id": "label-node", "node": [
                "type": "Text", "props": ["testID": "label"], "children": ["Before"],
            ]],
            ["op": "insertChild", "parentId": "box-node", "childId": "label-node", "index": 0],
            ["op": "insertChild", "parentId": "root-node", "childId": "box-node", "index": 0],
        ]))
        let label = try XCTUnwrap(find(UILabel.self, key: "label", below: controller.view))
        XCTAssertEqual(label.font.familyName, courier)

        let update = try controller.applyMutation(batch(2, [
            ["op": "updateNode", "id": "label-node", "patch": ["children": ["After"], "style": ["fontSize": 20]]],
        ]))
        XCTAssertFalse(update.requiresFullRender)
        XCTAssertEqual(update.updatedNodeIds, ["label-node"])
        XCTAssertTrue(label === find(UILabel.self, key: "label", below: controller.view))
        XCTAssertEqual(label.text, "After")
        XCTAssertEqual(label.font.pointSize, UIFontMetrics(forTextStyle: .body).scaledValue(for: 20, compatibleWith: controller.traitCollection), accuracy: 0.01)
        XCTAssertEqual(label.font.familyName, courier, "a subtree update keeps the inherited family")

        // An update of a container redraws its subtree with the same family.
        _ = try controller.applyMutation(batch(3, [
            ["op": "updateNode", "id": "box-node", "patch": ["style": ["padding": 4]]],
        ]))
        XCTAssertEqual(find(UILabel.self, key: "label", below: controller.view)?.font.familyName, courier)

        // The label's own family wins over the inherited one.
        _ = try controller.applyMutation(batch(4, [
            ["op": "updateNode", "id": "label-node", "patch": ["style": ["fontFamily": "Helvetica"]]],
        ]))
        XCTAssertEqual(find(UILabel.self, key: "label", below: controller.view)?.font.familyName, helvetica)
    }
}

/// Shared stx controls must terminate in UIKit controls, rather than a picture
/// of one. Kept in the maintained native renderer fixture and exercised on iOS.
@MainActor
final class NativePlatformControlTests: XCTestCase {
    private func find<T: UIView>(_ type: T.Type, below view: UIView) -> T? {
        if let result = view as? T { return result }
        return view.subviews.compactMap { find(type, below: $0) }.first
    }

    private func identified(_ id: String, below view: UIView) -> UIView? {
        if view.accessibilityIdentifier == id { return view }
        return view.subviews.lazy.compactMap { self.identified(id, below: $0) }.first
    }

    private func pagerDocument(index: Int, count: Int) -> [String: Any] {
        ["id": "pager", "type": "ScrollView",
         "props": ["key": "pager", "horizontal": true, "pagingEnabled": true, "pageIndex": index, "alwaysBounceHorizontal": false],
         "style": ["width": "100%", "height": 180],
         "events": ["onPageSelected": "page-selected"],
         "children": (0..<count).map { number in
            ["id": "page-\(number)", "type": "View", "props": ["key": "page-\(number)", "testID": "page-\(number)"],
             "style": ["width": 37, "height": 22],
             "children": [["type": "Text", "children": ["Page \(number + 1)"]]]] as [String: Any]
         }]
    }

    private func waitForPager(_ screen: CraftNativeScreenController, index: Int, count: Int) {
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            screen.evaluateScript("Boolean(pages.length && pages[pages.length - 1].index === \(index) && pages[pages.length - 1].count === \(count))")?.toBool() == true
        }, object: nil)
        wait(for: [settled], timeout: 3)
    }

    func testPagerUsesWholeViewportRetainsPagesAndResizesAtItsSelectedPage() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        screen.view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        screen.evaluateScript("globalThis.pages = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'page-selected') pages.push(m.payload.nativeEvent); };")
        screen.render(pagerDocument(index: 1, count: 3))
        screen.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(find(UIScrollView.self, below: screen.view))
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 1, count: 3)
        XCTAssertTrue(scroll.isPagingEnabled)
        XCTAssertFalse(scroll.alwaysBounceHorizontal, "Restoring the pager axis must preserve authored bounce options")
        XCTAssertEqual(scroll.bounds.width, 320, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.width, 3 * scroll.bounds.width, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset.x, scroll.bounds.width, accuracy: 0.5)
        let pages = try (0..<3).map { try XCTUnwrap(identified("page-\($0)", below: scroll)) }
        for (index, page) in pages.enumerated() {
            XCTAssertEqual(page.frame.width, scroll.bounds.width, accuracy: 0.5, "Page must fill its viewport despite authored intrinsic width")
            XCTAssertEqual(page.frame.minX, CGFloat(index) * scroll.bounds.width, accuracy: 0.5)
            XCTAssertEqual(page.accessibilityElementsHidden, index != 1, "VoiceOver must not read off-screen pages")
        }
        let reported = screen.evaluateScript("pages.length")?.toInt32()
        screen.render(pagerDocument(index: 1, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        XCTAssertEqual(screen.evaluateScript("pages.length")?.toInt32(), reported, "Reconciliation is not a second page selection")
        XCTAssertTrue(pages[1] === identified("page-1", below: scroll))

        screen.view.frame.size.width = 480
        screen.view.setNeedsLayout()
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        XCTAssertEqual(scroll.bounds.width, 480, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset.x, 480, accuracy: 0.5, "Rotation preserves the selected page")
        XCTAssertEqual(scroll.contentSize.width, 1440, accuracy: 0.5)
        XCTAssertEqual(pages[2].frame.width, 480, accuracy: 0.5)
        XCTAssertEqual(screen.evaluateScript("pages.length")?.toInt32(), reported, "Resizing is not another selection")
    }

    func testPagerControlledCommandsAndSettledNativeScrollClampAndDeduplicateEvents() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        screen.view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        screen.evaluateScript("globalThis.pages = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'page-selected') pages.push(m.payload.nativeEvent); };")
        screen.render(pagerDocument(index: 0, count: 3))
        screen.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(find(UIScrollView.self, below: screen.view))
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 0, count: 3)
        screen.render(pagerDocument(index: 2, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 2, count: 3)
        XCTAssertEqual(scroll.contentOffset.x, scroll.bounds.width * 2, accuracy: 0.5)
        // UIKit supplies these settled callbacks after a drag. The UI fixture
        // separately proves an actual synthesized finger swipe reaches them.
        scroll.setContentOffset(CGPoint(x: scroll.bounds.width, y: 0), animated: false)
        screen.scrollViewDidEndDragging(scroll, willDecelerate: false)
        waitForPager(screen, index: 1, count: 3)
        let reports = screen.evaluateScript("pages.length")?.toInt32()
        screen.scrollViewDidEndDecelerating(scroll)
        scroll.delegate?.scrollViewDidEndScrollingAnimation?(scroll)
        XCTAssertEqual(screen.evaluateScript("pages.length")?.toInt32(), reports)
        XCTAssertFalse(try XCTUnwrap(identified("page-1", below: scroll)).accessibilityElementsHidden)
        XCTAssertTrue(try XCTUnwrap(identified("page-2", below: scroll)).accessibilityElementsHidden)
        screen.render(pagerDocument(index: 99, count: 1))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 0, count: 1)
        XCTAssertEqual(scroll.contentOffset.x, 0, accuracy: 0.5)
        XCTAssertNil(identified("page-1", below: scroll))
        screen.render(pagerDocument(index: -1, count: 0))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 0, count: 0)
        XCTAssertEqual(scroll.contentSize.width, 0, accuracy: 0.5)
    }

    func testPagerReconciliationDuringAnimationDoesNotPublishAnIntermediatePage() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        screen.evaluateScript("globalThis.pages = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'page-selected') pages.push(m.payload.nativeEvent); };")
        screen.render(pagerDocument(index: 0, count: 3))
        screen.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(find(UIScrollView.self, below: screen.view))
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 0, count: 3)
        let before = screen.evaluateScript("pages.length")?.toInt32()
        XCTAssertTrue(UIView.areAnimationsEnabled)
        XCTAssertFalse(UIAccessibility.isReduceMotionEnabled, "The maintained fixture keeps animations enabled")
        screen.render(pagerDocument(index: 2, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        let deadline = Date().addingTimeInterval(3)
        func isBetweenPages() -> Bool { scroll.contentOffset.x > 1 && scroll.contentOffset.x < scroll.bounds.width * 2 - 1 }
        while !isBetweenPages() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        XCTAssertTrue(isBetweenPages(), "The real UIKit scroll must be observed during its animation")
        // An unrelated update while UIKit animates still carries the same
        // controlled target. It must not adopt the in-between viewport.
        screen.render(pagerDocument(index: 2, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        XCTAssertEqual(screen.evaluateScript("pages.length")?.toInt32(), before)
        XCTAssertEqual(screen.evaluateScript("pages[pages.length - 1].index")?.toInt32(), 0)
        waitForPager(screen, index: 2, count: 3)
        XCTAssertEqual(screen.evaluateScript("pages.length")?.toInt32(), (before ?? 0) + 1)
        XCTAssertEqual(scroll.contentOffset.x, scroll.bounds.width * 2, accuracy: 0.5)
    }

    /// #559: after a controlled `pageIndex` moved the pager to its last
    /// page, a finger swipe back did not move it. A drag that begins while
    /// the controlled move is still animating, and ends a page back, is the
    /// page the pager settles on and reports, and nothing moves it back.
    func testAFingerDragDuringAControlledMoveIsThePageThePagerKeeps() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        screen.evaluateScript("globalThis.pages = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'page-selected') pages.push(m.payload.nativeEvent); };")
        screen.render(pagerDocument(index: 1, count: 3))
        screen.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(find(UIScrollView.self, below: screen.view))
        scroll.layoutIfNeeded()
        waitForPager(screen, index: 1, count: 3)

        // The last page asked for; the finger lands while UIKit animates there.
        screen.render(pagerDocument(index: 2, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        let deadline = Date().addingTimeInterval(3)
        while scroll.contentOffset.x <= scroll.bounds.width + 1, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
        XCTAssertGreaterThan(scroll.contentOffset.x, scroll.bounds.width + 1, "caught during the controlled move")
        screen.scrollViewWillBeginDragging(scroll)
        scroll.setContentOffset(CGPoint(x: scroll.bounds.width, y: 0), animated: false)
        screen.scrollViewDidEndDragging(scroll, willDecelerate: false)
        waitForPager(screen, index: 1, count: 3)

        // Settled: a render that still says page 2 (the script has not heard
        // yet) and a layout pass leave the page the finger chose.
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        screen.render(pagerDocument(index: 2, count: 3))
        screen.view.layoutIfNeeded()
        scroll.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        XCTAssertEqual(scroll.contentOffset.x, scroll.bounds.width, accuracy: 0.5, "the pager went back to the controlled page")
        XCTAssertEqual(screen.evaluateScript("pages[pages.length - 1].index")?.toInt32(), 1)
    }

    func testCSSGenericFontFallbacksProduceNativeFamiliesAndPreserveTraits() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func font(_ family: String, type: String = "Text", weight: String = "700", italic: Bool = true) throws -> UIFont {
            screen.render(["type": type, "props": ["key": "sample", "value": "111 WWW"],
                "style": ["fontFamily": family, "fontWeight": weight, "fontStyle": italic ? "italic" : "normal", "fontSize": 19],
                "children": ["111 WWW"]])
            if type == "TextInput" { return try XCTUnwrap(find(UITextField.self, below: screen.view)?.font) }
            return try XCTUnwrap(find(UILabel.self, below: screen.view)?.font)
        }
        for family in ["monospace", "ui-monospace", "'Definitely Missing Font', ui-monospace, serif"] {
            for type in ["Text", "TextInput"] {
                let actual = try font(family, type: type)
                XCTAssertTrue(actual.fontDescriptor.symbolicTraits.contains(.traitMonoSpace), family)
                XCTAssertTrue(actual.fontDescriptor.symbolicTraits.contains(.traitBold), family)
                XCTAssertTrue(actual.fontDescriptor.symbolicTraits.contains(.traitItalic), family)
                XCTAssertGreaterThan(actual.pointSize, 0)
            }
        }
        let sans = try font("system-ui", italic: false)
        XCTAssertFalse(sans.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
        let serif = try font("'Missing Font', ui-serif", italic: false)
        XCTAssertNotEqual(serif.familyName, sans.familyName)
        let custom = try XCTUnwrap(UIFont(name: "Helvetica", size: 19))
        for type in ["Text", "TextInput"] {
            let selected = try font("Helvetica, monospace", type: type)
            XCTAssertEqual(selected.familyName, custom.familyName, "First available custom family wins over generic fallback: \(type)")
            XCTAssertTrue(selected.fontDescriptor.symbolicTraits.contains(.traitBold), type)
            XCTAssertTrue(selected.fontDescriptor.symbolicTraits.contains(.traitItalic), type)
        }
    }

    func testSegmentsAreUIKitControlsAndReconcileWithoutFalseChanges() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        screen.evaluateScript("globalThis.changes = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT') changes.push(m.payload.nativeEvent.value); };")
        func document(_ value: String, _ items: [[String: Any]]) -> [String: Any] {
            ["type": "SegmentedControl", "props": ["key": "period", "accessibilityLabel": "Period", "value": value, "items": items], "events": ["onValueChange": "selected"], "style": ["height": 32, "color": "#123456"]]
        }
        let items: [[String: Any]] = [["value": "day", "label": "Day"], ["value": "week", "label": "Week", "spoken": "This week, seven days"], ["value": "month", "label": "Month", "disabled": true]]
        screen.render(document("day", items))
        let control = try XCTUnwrap(find(UISegmentedControl.self, below: screen.view))
        XCTAssertEqual(control.numberOfSegments, 3)
        XCTAssertEqual(control.selectedSegmentIndex, 0)
        XCTAssertFalse(control.isEnabledForSegment(at: 2))
        XCTAssertTrue(control.isUserInteractionEnabled)
        XCTAssertEqual(screen.evaluateScript("changes.length")?.toInt32(), 0)
        XCTAssertFalse(control.isAccessibilityElement, "A labelled group must not hide its individual segments")
        let accessible = try XCTUnwrap(control.accessibilityElements as? [UIAccessibilityElement])
        XCTAssertEqual(accessible[1].accessibilityLabel, "This week, seven days")
        XCTAssertTrue(accessible[0].accessibilityTraits.contains(.selected))
        XCTAssertTrue(accessible[2].accessibilityTraits.contains(.notEnabled))
        XCTAssertFalse(accessible[2].accessibilityActivate())
        XCTAssertTrue(accessible[1].accessibilityActivate())
        XCTAssertTrue(accessible[1].accessibilityTraits.contains(.selected))
        XCTAssertFalse(accessible[0].accessibilityTraits.contains(.selected))
        XCTAssertEqual(screen.evaluateScript("changes.join('|')")?.toString(), "week")
        screen.render(document("week", [["value": "week", "label": "This week"], ["value": "all", "label": "All time"]]))
        XCTAssertTrue(control === find(UISegmentedControl.self, below: screen.view))
        XCTAssertEqual(control.numberOfSegments, 2)
        XCTAssertEqual(control.titleForSegment(at: 0), "This week")
        XCTAssertEqual(control.selectedSegmentIndex, 0)
        XCTAssertEqual(screen.evaluateScript("changes.length")?.toInt32(), 1)
        screen.render(document("", [["value": "", "label": "Any day"], ["value": "week", "label": "Week"]]))
        XCTAssertEqual(control.selectedSegmentIndex, 0, "An empty string is a valid shared option value")
    }

    func testNativeClearEditsTheFieldExactlyOnce() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        screen.evaluateScript("globalThis.edits = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT') edits.push(m.payload.nativeEvent); };")
        screen.render(["type": "TextInput", "props": ["value": "Training", "clearButtonMode": "while-editing"], "events": ["onChangeText": "edited"]])
        let input = try XCTUnwrap(find(UITextField.self, below: screen.view))
        XCTAssertEqual(input.clearButtonMode, .whileEditing)
        XCTAssertFalse(screen.textFieldShouldClear(input))
        XCTAssertEqual(input.text, "")
        XCTAssertEqual(screen.evaluateScript("edits.length")?.toInt32(), 1)
        XCTAssertEqual(screen.evaluateScript("edits[0].text")?.toString(), "")
        XCTAssertEqual(screen.evaluateScript("edits[0].clear")?.toBool(), true)
        screen.render(["type": "TextInput", "props": ["value": ""], "events": ["onChangeText": "edited"]])
        XCTAssertEqual(input.clearButtonMode, .never, "A retained input forgets a removed affordance")
    }

    func testPageSheetUsesSystemDetentsAndDismissesWithTheOwner() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func document(_ visible: Bool) -> [String: Any] {
            ["type": "Modal", "props": ["key": "sheet", "visible": visible, "animationType": "none", "presentationStyle": "pageSheet", "sheetDetents": ["medium", "large"], "selectedDetent": "medium"], "events": ["onRequestClose": "closed"], "children": [["type": "TextInput", "props": ["key": "sheet-field", "value": "Hello"], "style": ["height": 44]]]]
        }
        screen.render(document(true))
        let presented = expectation(description: "UIKit presents the native sheet")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { presented.fulfill() }
        wait(for: [presented], timeout: 3)
        let controller = try XCTUnwrap(screen.presentedViewController)
        let sheet = try XCTUnwrap(controller.sheetPresentationController)
        XCTAssertEqual(sheet.detents.map(\.identifier), [.medium, .large])
        XCTAssertEqual(sheet.selectedDetentIdentifier, .medium)
        XCTAssertTrue(sheet.prefersGrabberVisible)
        XCTAssertFalse(controller.isModalInPresentation)
        XCTAssertTrue(controller.view.accessibilityViewIsModal)
        let input = try XCTUnwrap(find(UITextField.self, below: controller.view))
        XCTAssertEqual(input.text, "Hello")
        XCTAssertNotNil(input.craftScreenController, "Input services still resolve their owning screen inside the sheet")
        screen.render(document(false))
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController == nil }, object: nil)
        wait(for: [dismissed], timeout: 3)
        XCTAssertNil(screen.presentedViewController)
    }

    /// Sideways on a phone (compact height) UIKit presents a page sheet full
    /// screen, or edge-attached as wide as the safe area: on iOS 26 it
    /// ignores `widthFollowsPreferredContentSizeWhenEdgeAttached`, even for a
    /// bare view controller. Either way a dismissable dialog had no space
    /// beside it to tap and could not be closed (#561). Presented sideways,
    /// the sheet is the host's own: its upright width, centred, closed from
    /// outside through the Modal's onRequestClose, and kept open when the
    /// Modal cannot be closed.
    func testASheetPresentedSidewaysLeavesRoomBesideIt() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("Turning the scene needs iOS 16") }
        guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("Compact height is a phone held sideways") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func turn(_ mask: UIInterfaceOrientationMask, until done: @escaping (UIWindowScene) -> Bool) {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
            let turned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in done(scene) }, object: nil)
            wait(for: [turned], timeout: 10)
        }
        // The phone held sideways, as stx's overlays suite launches it.
        turn(.landscapeRight) { $0.interfaceOrientation.isLandscape }
        defer { turn(.portrait) { $0.interfaceOrientation.isPortrait } }
        let window = UIWindow(windowScene: scene)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        screen.evaluateScript("globalThis.__closed = []; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT') __closed.push(message.payload.handlerName + ':' + message.payload.nativeEvent.reason); };")
        func document(_ visible: Bool, closable: Bool = true) -> [String: Any] {
            var modal: [String: Any] = ["type": "Modal", "props": ["key": "sheet", "visible": visible, "animationType": "none", "presentationStyle": "pageSheet", "sheetDetents": ["medium", "large"]], "children": [["type": "Text", "props": ["key": "sheet-text"], "children": ["Body"]]]]
            if closable { modal["events"] = ["onRequestClose": "closed"] }
            return modal
        }
        func present(closable: Bool) throws -> CraftCompactSheetPresentationController {
            screen.render(document(true, closable: closable))
            let presented = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController?.view.window != nil }, object: nil)
            wait(for: [presented], timeout: 3)
            let controller = try XCTUnwrap(screen.presentedViewController)
            return try XCTUnwrap(controller.presentationController as? CraftCompactSheetPresentationController, "presented sideways, the sheet is the host's: \(String(describing: controller.presentationController))")
        }

        let compact = try present(closable: true)
        let controller = compact.presentedViewController
        window.layoutIfNeeded()
        let frame = controller.view.convert(controller.view.bounds, to: window)
        let upright = min(window.bounds.width, window.bounds.height)
        XCTAssertEqual(frame.width, upright, accuracy: 0.5, "as wide as it is upright: \(frame) in \(window.bounds)")
        XCTAssertEqual(frame.midX, window.bounds.midX, accuracy: 0.5, "centred, with room on both sides")
        XCTAssertEqual(frame.maxY, window.bounds.maxY, accuracy: 0.5, "attached to the bottom edge")
        XCTAssertGreaterThan(window.bounds.width - frame.maxX, 100, "room beside it to tap")

        // Upright again, it is the screen's width.
        turn(.portrait) { $0.interfaceOrientation.isPortrait }
        let uprightFrame = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            window.layoutIfNeeded()
            return abs(controller.view.convert(controller.view.bounds, to: window).width - window.bounds.width) < 0.5
        }, object: nil)
        wait(for: [uprightFrame], timeout: 5)
        turn(.landscapeRight) { $0.interfaceOrientation.isLandscape }

        // A tap beside it asks the Modal to close, as UIKit's sheet does.
        XCTAssertTrue(compact.dismissFromOutside())
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController == nil }, object: nil)
        wait(for: [closed], timeout: 3)
        XCTAssertEqual(screen.evaluateScript("__closed.join('|')")?.toString(), "closed:swipe")
        screen.render(document(false))

        // A Modal with no onRequestClose cannot be closed from outside.
        let held = try present(closable: false)
        XCTAssertTrue(held.presentedViewController.isModalInPresentation)
        XCTAssertFalse(held.dismissFromOutside())
        XCTAssertNotNil(screen.presentedViewController)
        screen.render(document(false, closable: false))
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController == nil }, object: nil)
        wait(for: [dismissed], timeout: 3)
    }

    /// HQ's choice sheet showed up empty: a medium page sheet with its
    /// grabber and no rows (Craft 0.0.514). The sheet is opened, a row is
    /// picked (visible goes false with the rows kept for 500 ms, then the
    /// Modal leaves the tree), and it is opened again. Each time it is up,
    /// every row is on screen in it.
    func testAChoiceSheetShowsItsRowsEachTimeItOpens() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let choices = ["Male", "Female", "Non-binary", "Prefer not to say"]
        func document(sheet visible: Bool?) -> [String: Any] {
            var children: [[String: Any]] = [["type": "Text", "props": ["key": "behind"], "children": ["Me"]]]
            if let visible {
                children.append(["type": "Modal", "props": ["key": "choice", "visible": visible, "presentationStyle": "pageSheet", "sheetDetents": ["medium", "large"]],
                                 "events": ["onRequestClose": "closed"],
                                 "children": choices.enumerated().map { index, label in
                                     ["type": "TouchableOpacity", "props": ["key": "row-\(index)", "testID": "row-\(index)"], "style": ["padding": 16],
                                      "events": ["onPress": "picked"], "children": [["type": "Text", "props": ["key": "label-\(index)"], "children": [label]]]]
                                 }])
            }
            return ["type": "View", "props": ["key": "root"], "style": ["flex": 1], "children": children]
        }
        func waitFor(_ description: String, timeout: TimeInterval = 5, _ done: @escaping () -> Bool) {
            let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in done() }, object: nil)
            expectation.expectationDescription = description
            wait(for: [expectation], timeout: timeout)
        }
        func row(_ index: Int, in root: UIView) -> UIView? {
            if root.accessibilityIdentifier == "row-\(index)" { return root }
            for child in root.subviews { if let found = row(index, in: child) { return found } }
            return nil
        }
        /// Every row is in the sheet's view, laid out, inside its bounds and
        /// not hidden by anything above it.
        func assertRowsShown(_ moment: String, file: StaticString = #filePath, line: UInt = #line) throws {
            let sheet = try XCTUnwrap(screen.presentedViewController, "\(moment): no sheet", file: file, line: line)
            sheet.view.layoutIfNeeded()
            for index in choices.indices {
                let view = try XCTUnwrap(row(index, in: sheet.view), "\(moment): row \(index) is not in the sheet", file: file, line: line)
                let frame = view.convert(view.bounds, to: sheet.view)
                XCTAssertGreaterThan(frame.height, 20, "\(moment): row \(index) has no height (\(frame))", file: file, line: line)
                XCTAssertTrue(sheet.view.bounds.contains(frame), "\(moment): row \(index) at \(frame) is outside the sheet \(sheet.view.bounds)", file: file, line: line)
                var ancestor: UIView? = view
                while let current = ancestor, current !== sheet.view {
                    XCTAssertFalse(current.isHidden, "\(moment): \(type(of: current)) above row \(index) is hidden", file: file, line: line)
                    XCTAssertGreaterThan(current.alpha, 0.01, "\(moment): \(type(of: current)) above row \(index) is transparent", file: file, line: line)
                    ancestor = current.superview
                }
            }
        }

        screen.render(document(sheet: nil))
        for round in 1...2 {
            screen.render(document(sheet: true))
            waitFor("sheet \(round) presented") { screen.presentedViewController?.view.window != nil && screen.presentedViewController?.isBeingPresented == false }
            try assertRowsShown("open \(round)")

            // A row picked: hidden, rows kept while it slides down.
            screen.render(document(sheet: false))
            try assertRowsShown("closing \(round)")
            waitFor("sheet \(round) dismissed") { screen.presentedViewController == nil }
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            screen.render(document(sheet: nil))
        }

        /// Turns of the main run loop until `done`, a few milliseconds
        /// apart: a predicate expectation looks only about once a second,
        /// long after a sheet has finished opening.
        func spin(until done: () -> Bool) {
            let deadline = Date().addingTimeInterval(3)
            while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
        }

        // Picked before the sheet had finished opening, where UIKit ignores
        // a dismiss: the sheet still goes, and the Modal leaving the tree
        // 500 ms later never strips the rows from a sheet that is up.
        screen.render(document(sheet: true))
        spin { screen.presentedViewController?.isBeingPresented == true }
        XCTAssertEqual(screen.presentedViewController?.isBeingPresented, true, "caught while it opens")
        screen.render(document(sheet: false))
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        screen.render(document(sheet: nil))
        if screen.presentedViewController != nil { try assertRowsShown("left the tree while still up") }
        waitFor("the sheet picked while it opened is gone") { screen.presentedViewController == nil }

        // The Modal taken out of the tree as it slides down (no 500 ms
        // wait): the sheet keeps its rows until it has gone.
        screen.render(document(sheet: true))
        waitFor("sheet presented again") { screen.presentedViewController?.view.window != nil && screen.presentedViewController?.isBeingPresented == false }
        screen.render(document(sheet: false))
        screen.render(document(sheet: nil))
        if screen.presentedViewController != nil { try assertRowsShown("removed as it slid down") }
        waitFor("the removed sheet is gone") { screen.presentedViewController == nil }
    }

    /// A Modal's accessibilityLabel stayed on the Modal's own view in the
    /// screen, which is hidden while UIKit presents the sheet. The sheet a
    /// reader lands in had no name and was no group, so VoiceOver entered
    /// "Outer dialog" without being told which dialog it was in.
    func testAPresentedSheetCarriesItsModalsName() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let screen = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        func document(_ label: String?, visible: Bool = true) -> [String: Any] {
            var props: [String: Any] = ["key": "sheet", "visible": visible, "animationType": "none", "presentationStyle": "pageSheet", "sheetDetents": ["large"]]
            if let label { props["accessibilityLabel"] = label }
            return ["type": "Modal", "props": props, "children": [["type": "Text", "props": ["key": "sheet-text"], "children": ["Body"]]]]
        }
        screen.render(document("Outer dialog"))
        let presented = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController != nil }, object: nil)
        wait(for: [presented], timeout: 3)
        let sheet = try XCTUnwrap(screen.presentedViewController?.view)
        XCTAssertEqual(sheet.accessibilityLabel, "Outer dialog")
        XCTAssertEqual(sheet.accessibilityContainerType, .semanticGroup)
        XCTAssertFalse(sheet.isAccessibilityElement, "the name is the group's: what is in the sheet is still read")
        XCTAssertTrue(sheet.accessibilityViewIsModal)

        // The name follows the Modal while the sheet is up.
        screen.render(document("Renamed dialog"))
        XCTAssertEqual(sheet.accessibilityLabel, "Renamed dialog")
        screen.render(document(nil))
        XCTAssertNil(sheet.accessibilityLabel)
        XCTAssertEqual(sheet.accessibilityContainerType, UIAccessibilityContainerType.none)

        screen.render(document("Outer dialog", visible: false))
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in screen.presentedViewController == nil }, object: nil)
        wait(for: [dismissed], timeout: 3)
    }
}

@MainActor
final class NativeTypingEventTests: XCTestCase {
    private func find<T: UIView>(_ type: T.Type, below view: UIView) -> T? {
        if let found = view as? T { return found }
        return view.subviews.lazy.compactMap { self.find(type, below: $0) }.first
    }

    func testDelayedControlledEchoCannotEraseLaterEditsButCurrentResetCan() throws {
        let previousThread = CraftNativeScriptThread.isBackground
        defer { CraftNativeScriptThread.isBackground = previousThread }
        for background in [false, true] {
            CraftNativeScriptThread.isBackground = background
            let screen = CraftNativeScreenController(config: CraftConfig())
            screen.loadViewIfNeeded()
            screen.evaluateScript("globalThis.edits = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT') edits.push(m.payload.nativeEvent); };")
            func document(_ value: String, _ count: Int) -> [String: Any] {
                ["type": "TextInput", "props": ["key": "search", "value": value, "mostRecentEventCount": count], "events": ["onChangeText": "typed"]]
            }
            screen.render(document("", 0))
            let input = try XCTUnwrap(find(UITextField.self, below: screen.view))
            for value in ["P", "Pl", "Pla"] { input.text = value; input.sendActions(for: .editingChanged) }
            // Pl was valid when sent, but Pla was already typed before it arrived.
            screen.render(document("Pl", 2))
            XCTAssertEqual(input.text, "Pla", "An older controlled echo erased an accepted character")
            input.text = (input.text ?? "") + "n"
            input.sendActions(for: .editingChanged)
            screen.render(document("Pla", 3))
            XCTAssertEqual(input.text, "Plan")
            input.text = (input.text ?? "") + "e"
            input.sendActions(for: .editingChanged)
            screen.render(document("Plane", 5))
            let start = try XCTUnwrap(input.position(from: input.beginningOfDocument, offset: 1))
            let end = try XCTUnwrap(input.position(from: input.beginningOfDocument, offset: 3))
            input.selectedTextRange = input.textRange(from: start, to: end)
            screen.render(document("Plan", 4))
            XCTAssertEqual(input.text, "Plane", "A late echo stays stale after the latest acknowledgement")
            XCTAssertEqual(input.selectedTextRange.map { input.offset(from: input.beginningOfDocument, to: $0.start) }, 1)
            XCTAssertEqual(input.selectedTextRange.map { input.offset(from: input.beginningOfDocument, to: $0.end) }, 3)
            XCTAssertEqual(screen.evaluateScript("edits.map(e => e.text).join('|')")?.toString(), "P|Pl|Pla|Plan|Plane")
            XCTAssertEqual(screen.evaluateScript("edits.map(e => e.eventCount).join('|')")?.toString(), "1|2|3|4|5")
            screen.render(document("", 5))
            XCTAssertEqual(input.text, "", "An intentional current reset must still apply")
            screen.render(document("Plan", 5))
            XCTAssertEqual(input.text, "Plan", "A current external value may equal earlier typed text")
        }
    }

    func testMultilineUsesTheSameAcknowledgementBoundary() throws {
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ value: String, _ count: Int) -> [String: Any] {
            ["type": "TextInput", "props": ["key": "notes", "multiline": true, "value": value, "mostRecentEventCount": count], "events": ["onChangeText": "typed"]]
        }
        screen.render(document("", 0))
        let input = try XCTUnwrap(find(UITextView.self, below: screen.view))
        input.text = "Pl"; screen.textViewDidChange(input)
        input.text = "Pla"; screen.textViewDidChange(input)
        screen.render(document("Pl", 1))
        XCTAssertEqual(input.text, "Pla")
        screen.render(document("", 2))
        XCTAssertEqual(input.text, "")
    }

    func testLegacyRuntimeEchoProtectionAlsoAppliesOnTheMainScriptThread() throws {
        let previousThread = CraftNativeScriptThread.isBackground
        CraftNativeScriptThread.isBackground = false
        defer { CraftNativeScriptThread.isBackground = previousThread }
        let screen = CraftNativeScreenController(config: CraftConfig())
        screen.loadViewIfNeeded()
        func document(_ value: String) -> [String: Any] {
            ["type": "TextInput", "props": ["key": "legacy", "value": value], "events": ["onChangeText": "typed"]]
        }
        screen.render(document(""))
        let input = try XCTUnwrap(find(UITextField.self, below: screen.view))
        input.text = "Pl"; input.sendActions(for: .editingChanged)
        input.text = "Pla"; input.sendActions(for: .editingChanged)
        screen.render(document("Pl"))
        XCTAssertEqual(input.text, "Pla")
        screen.render(document("Reset"))
        XCTAssertEqual(input.text, "Reset")
    }
}

@MainActor
final class NativeLinkPressUnitTests: XCTestCase {
    private final class Navigation: CraftHybridScreenEvents {
        var paths: [String] = []
        func nativeScreenDidRender(_ screen: CraftNativeScreenController) {}
        func nativeScreen(_ screen: CraftNativeScreenController, didFail message: String) {}
        func nativeScreen(_ screen: CraftNativeScreenController, open path: String, props: [String: Any]) { paths.append(path) }
        func nativeScreen(_ screen: CraftNativeScreenController, replace path: String) { XCTFail("Unexpected replacement") }
    }

    private func find(_ view: UIView) -> UIView? {
        if view.accessibilityIdentifier == "linked-action" { return view }
        return view.subviews.lazy.compactMap { self.find($0) }.first
    }

    private func activate(_ view: UIView, host: CraftNativeScreenController) throws {
        if let button = view as? UIButton {
            button.sendActions(for: .touchUpInside)
        } else {
            let tap = try XCTUnwrap(view.gestureRecognizers?.compactMap { $0 as? UITapGestureRecognizer }.first)
            // Invoke the installed native gesture action, not the STX testing
            // kit's handler shortcut (which cannot observe native navigation).
            _ = host.perform(NSSelectorFromString("viewPressed:"), with: tap)
        }
    }

    func testAuthoredHandlerOwnsLinkedControlAndMutationsRestorePlainNavigation() throws {
        for type in ["Link", "Pressable", "TouchableOpacity", "TouchableHighlight"] {
            for targetKey in ["href", "to"] {
                let host = CraftNativeScreenController(config: CraftConfig())
                host.loadViewIfNeeded()
                defer { host.viewDidDisappear(false) }
                let navigation = Navigation()
                host.hybridEvents = navigation
                host.evaluateScript("globalThis.__linkedPresses = []; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT') __linkedPresses.push(m.payload.handlerName); };")
                host.render(["id": "linked", "type": type, "props": ["testID": "linked-action", "title": "Document", targetKey: "/original"],
                             "events": ["onPress": "first"], "style": ["width": 200, "height": 60]])
                let control = try XCTUnwrap(find(host.view))
                var revision = 0
                func patch(_ value: [String: Any]) throws {
                    revision += 1
                    _ = try host.applyMutation(["version": 1, "batchId": "link-\(revision)", "baseRevision": revision - 1, "revision": revision,
                                               "operations": [["op": "updateNode", "id": "linked", "patch": value]]])
                    XCTAssertTrue(find(host.view) === control, "Retain the linked native control")
                }
                try activate(control, host: host)
                XCTAssertEqual(host.evaluateScript("__linkedPresses.join(',')")?.toString(), "first", "\(type)/\(targetKey)")
                XCTAssertEqual(navigation.paths, [])
                try patch(["props": [targetKey: "/changed"], "events": ["onPress": NSNull(), "onClick": "second"]])
                try activate(control, host: host)
                XCTAssertEqual(host.evaluateScript("__linkedPresses.join(',')")?.toString(), "first,second")
                XCTAssertEqual(navigation.paths, [])
                try patch(["props": [targetKey: NSNull()]])
                try activate(control, host: host)
                XCTAssertEqual(host.evaluateScript("__linkedPresses.join(',')")?.toString(), "first,second,second")
                XCTAssertEqual(navigation.paths, [])
                try patch(["props": [targetKey: "/restored"], "events": ["onClick": NSNull()]])
                try activate(control, host: host)
                XCTAssertEqual(navigation.paths, ["/restored"])
                XCTAssertEqual(host.evaluateScript("__linkedPresses.join(',')")?.toString(), "first,second,second")
                try patch(["events": ["onPress": "", "onClick": ""]])
                try activate(control, host: host)
                XCTAssertEqual(navigation.paths, ["/restored", "/restored"], "Empty handlers retain plain link behavior")
            }
        }
    }
}

@MainActor
final class NativePointerEventsUnitTests: XCTestCase {
    private func find(_ id: String, in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == id { return view }
        return view.subviews.lazy.compactMap { self.find(id, in: $0) }.first
    }

    private func node(_ type: String, _ id: String, props: [String: Any] = [:], style: [String: Any] = [:], children: [[String: Any]] = []) -> [String: Any] {
        var props = props
        props["testID"] = id
        return ["id": id, "type": type, "props": props, "style": style, "children": children, "events": ["onPress": id]]
    }

    private func fixture(_ overlay: [String: Any]) -> CraftNativeScreenController {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 400)
        host.evaluateScript("globalThis.__press = ''; globalThis.__stxNativeCallback = function(json) { const message = JSON.parse(json); if (message.type === 'EVENT') __press = message.payload.handlerName; };")
        host.render(node("View", "root", style: ["width": 320, "height": 400], children: [
            node("Button", "under", props: ["title": "Under"], style: ["position": "absolute", "width": 300, "height": 300]), overlay,
        ]))
        host.view.layoutIfNeeded()
        return host
    }

    private func overlay(_ type: String = "View", props: [String: Any] = [:], style: [String: Any] = [:]) -> [String: Any] {
        var layout: [String: Any] = ["position": "absolute", "width": 200, "height": 180]
        layout.merge(style) { _, new in new }
        return node(type, "overlay", props: props, style: layout, children: [node("Button", "child", props: ["title": "Child"], style: ["width": 80, "height": 44])])
    }

    private func hit(_ host: CraftNativeScreenController, _ view: UIView, _ point: CGPoint) -> UIView? {
        host.view.hitTest(view.convert(point, to: host.view), with: nil)
    }

    private func patch(_ host: CraftNativeScreenController, revision: Int, id: String = "overlay", _ patch: [String: Any]) throws {
        _ = try host.applyMutation(["version": 1, "batchId": "pointer-\(revision)", "baseRevision": revision - 1, "revision": revision,
                                   "operations": [["op": "updateNode", "id": id, "patch": patch]]])
        host.view.layoutIfNeeded()
    }

    func testOverlayModesTargetSiblingsChildrenAndOwnBoxAndDispatchTheChosenAction() throws {
        for mode in ["auto", "none", "box-none", "box-only"] {
            let host = fixture(overlay(props: ["pointerEvents": mode]))
            let overlay = try XCTUnwrap(find("overlay", in: host.view))
            let child = try XCTUnwrap(find("child", in: host.view))
            let under = try XCTUnwrap(find("under", in: host.view))
            let target = hit(host, child, CGPoint(x: 20, y: 20))
            XCTAssertTrue(target === (mode == "none" ? under : mode == "box-only" ? overlay : child), mode)
            XCTAssertTrue(hit(host, overlay, CGPoint(x: 150, y: 120)) === (["none", "box-none"].contains(mode) ? under : overlay), mode)
            (target as? UIButton)?.sendActions(for: .touchUpInside)
            XCTAssertEqual(host.evaluateScript("__press")?.toString(), mode == "box-only" ? "" : mode == "none" ? "under" : "child")
        }
    }

    func testPropOverridesStyleAndReactiveClearingRetainsControlAndDisabledState() throws {
        let host = fixture(overlay(props: ["pointerEvents": "auto"], style: ["pointerEvents": "none"]))
        let child = try XCTUnwrap(find("child", in: host.view) as? UIButton)
        let under = try XCTUnwrap(find("under", in: host.view))
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === child)
        try patch(host, revision: 1, ["props": ["pointerEvents": NSNull()]])
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === under)
        try patch(host, revision: 2, ["style": ["pointerEvents": NSNull()]])
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === child)
        XCTAssertTrue(find("child", in: host.view) === child)
        try patch(host, revision: 3, id: "child", ["props": ["disabled": true]])
        for (index, mode) in ["none", "box-none", "box-only", "auto"].enumerated() {
            try patch(host, revision: index + 4, ["props": ["pointerEvents": mode]])
            XCTAssertFalse(child.isEnabled, "pointer policy must not enable a disabled control")
        }
        XCTAssertTrue(child.isUserInteractionEnabled)
        child.isHidden = true
        XCTAssertFalse(hit(host, child, CGPoint(x: 20, y: 20)) === child)
    }

    func testLeafModesKeepNativeControlInternalsAndRestoreOrdinaryHitTesting() throws {
        for type in ["Button", "TextInput", "Switch", "Slider", "Picker", "DatePicker", "SegmentedControl", "Checkbox", "Image", "Text", "Icon", "ActivityIndicator", "Svg"] {
            let host = fixture(node(type, "overlay", props: ["title": "Action", "options": ["A", "B"]], style: ["position": "absolute", "width": 150, "height": 100]))
            let leaf = try XCTUnwrap(find("overlay", in: host.view))
            let under = try XCTUnwrap(find("under", in: host.view))
            let point = CGPoint(x: 20, y: 20)
            let initial = hit(host, leaf, point)
            let enabled = leaf.isUserInteractionEnabled
            for (index, mode) in ["none", "box-none", "box-only", "auto"].enumerated() {
                try patch(host, revision: index + 1, ["props": ["pointerEvents": mode]])
                let result = hit(host, leaf, point)
                if mode == "none" || mode == "box-none" { XCTAssertTrue(result === under, type + mode) }
                if mode == "auto" { XCTAssertTrue(result === initial, type) }
                if mode == "box-only", enabled { XCTAssertTrue(result === leaf || result?.isDescendant(of: leaf) == true, type) }
                XCTAssertEqual(leaf.isUserInteractionEnabled, enabled, type)
            }
        }
    }

    func testOverflowClippingAndSiblingOrderRemainNative() throws {
        let host = fixture(overlay(props: ["pointerEvents": "box-none"]))
        let overlay = try XCTUnwrap(find("overlay", in: host.view))
        let child = try XCTUnwrap(find("child", in: host.view))
        let under = try XCTUnwrap(find("under", in: host.view))
        // A real overflowing child outside a zero-height wrapper remains reachable.
        overlay.frame.size.height = 0
        child.frame = CGRect(x: 10, y: 20, width: 80, height: 44)
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === child)
        overlay.clipsToBounds = true
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === under)
        overlay.clipsToBounds = false
        overlay.superview?.bringSubviewToFront(under)
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === under)
    }

    func testScrollAndListBoundariesDoNotConfuseInternalContainersWithAuthoredChildren() throws {
        for type in ["ScrollView", "FlatList"] {
            let host = fixture(overlay(type))
            let scroll = try XCTUnwrap(find("overlay", in: host.view) as? UIScrollView)
            let child = try XCTUnwrap(find("child", in: host.view))
            let under = try XCTUnwrap(find("under", in: host.view))
            let gesture = scroll.panGestureRecognizer
            for (index, mode) in ["box-none", "none", "box-only", "auto"].enumerated() {
                try patch(host, revision: index + 1, ["props": ["pointerEvents": mode]])
                let target = hit(host, child, CGPoint(x: 20, y: 20))
                XCTAssertTrue(target === (mode == "none" ? under : mode == "box-only" ? scroll : child), type + mode)
                if mode == "box-none" { XCTAssertTrue(hit(host, scroll, CGPoint(x: 150, y: 140)) === under, type) }
                XCTAssertTrue(scroll.panGestureRecognizer === gesture)
                XCTAssertTrue(scroll.isScrollEnabled)
            }
        }
    }
    func testModalShieldRemainsUnlessTheAuthorExplicitlyPassesThrough() throws {
        let host = fixture(node("Modal", "overlay", props: ["visible": true, "animationType": "none"], children: [
            node("Button", "child", props: ["title": "Modal action"], style: ["width": 80, "height": 44]),
        ]))
        let modal = try XCTUnwrap(find("overlay", in: host.view))
        let child = try XCTUnwrap(find("child", in: host.view))
        let under = try XCTUnwrap(find("under", in: host.view))
        let blank = CGPoint(x: 150, y: 140)
        XCTAssertFalse(hit(host, under, blank) === under)
        try patch(host, revision: 1, ["props": ["pointerEvents": "box-none"]])
        XCTAssertTrue(hit(host, under, blank) === under)
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === child)
        try patch(host, revision: 2, ["props": ["pointerEvents": "none"]])
        XCTAssertTrue(hit(host, child, CGPoint(x: 20, y: 20)) === under)
        try patch(host, revision: 3, ["props": ["pointerEvents": NSNull()]])
        XCTAssertFalse(hit(host, under, blank) === under)
        XCTAssertTrue(modal === find("overlay", in: host.view))
    }

}

@MainActor
final class NativeImageGeometryUnitTests: XCTestCase {
    private func png(_ width: CGFloat, _ height: CGFloat) throws -> String {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
            UIColor.blue.setFill(); context.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height))
        }
        return "data:image/png;base64," + (try XCTUnwrap(image.pngData())).base64EncodedString()
    }

    private func render(_ screen: CraftNativeScreenController, source: String, fit: Any? = nil, position: Any? = nil,
                        style: [String: Any] = [:], type: String = "Image") throws -> CraftNativePositionedImageView {
        var props: [String: Any] = ["source": source]
        if let fit { props["objectFit"] = fit }; if let position { props["objectPosition"] = position }
        var layout: [String: Any] = ["width": 100, "height": 100]
        layout.merge(style) { _, value in value }
        screen.render(["id": "photo", "type": type, "props": props, "style": layout, "events": ["onLoad": "image-loaded"]])
        func find(_ view: UIView) -> CraftNativePositionedImageView? {
            if let image = view as? CraftNativePositionedImageView { return image }
            return view.subviews.lazy.compactMap(find).first
        }
        let view = try XCTUnwrap(find(screen.view))
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        view.setNeedsLayout(); view.layoutIfNeeded()
        return view
    }

    private func pixels(_ view: CraftNativePositionedImageView) throws -> UIImageView {
        try XCTUnwrap(view.subviews.compactMap { $0 as? UIImageView }.first)
    }

    private func raster(_ view: UIView) throws -> [UInt8] {
        view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in
            XCTAssertTrue(view.drawHierarchy(in: view.bounds, afterScreenUpdates: true))
        }
        let cg = try XCTUnwrap(image.cgImage)
        let width = cg.width, height = cg.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return bytes
    }

    /// Compare actual window-backed painting, not just the fitted child's frame.
    /// The independent reference has no image getter on its UIView container.
    private func assertRaster(_ view: UIView, source: UIImage?, frame: CGRect,
                              mode: UIView.ContentMode = .scaleToFill,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        view.backgroundColor = .black
        let actual = try raster(view)
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let reference = UIView(frame: view.bounds)
        reference.backgroundColor = .black; reference.clipsToBounds = true
        let child = UIImageView(image: source)
        child.frame = frame; child.contentMode = mode
        reference.addSubview(child); controller.view.addSubview(reference)
        let expected = try raster(reference)
        let mismatch = actual.indices.first { actual[$0] != expected[$0] }
        XCTAssertNil(mismatch, "Duplicate or misplaced image pixels; first differing byte: \(String(describing: mismatch))", file: file, line: line)
    }

    private func image(_ width: CGFloat, _ height: CGFloat) throws -> UIImage {
        let data = try XCTUnwrap(Data(base64Encoded: String(try png(width, height).split(separator: ",")[1])))
        return try XCTUnwrap(UIImage(data: data))
    }

    func testRasterContainsOnlyTheFittedImageAcrossEveryFitAndPosition() throws {
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let view = CraftNativePositionedImageView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.clipsToBounds = true; view.contentMode = .scaleAspectFit
        controller.view.addSubview(view)
        let source = try image(20, 10)
        view.image = source
        let cases: [(String, String, CGRect)] = [
            ("scale-down", "right bottom", CGRect(x: 80, y: 90, width: 20, height: 10)),
            ("contain", "left top", CGRect(x: 0, y: 0, width: 100, height: 50)),
            ("cover", "right top", CGRect(x: -100, y: 0, width: 200, height: 100)),
            ("none", "left bottom", CGRect(x: 0, y: 90, width: 20, height: 10)),
            ("fill", "center", view.bounds),
        ]
        for (fit, position, frame) in cases {
            view.configureObjectGeometry(props: ["objectFit": fit, "objectPosition": position], style: [:])
            try assertRaster(view, source: source, frame: frame)
            XCTAssertTrue(view.image === source)
            XCTAssertEqual(view.subviews.count, 1)
        }
    }

    /// A position does not choose a fit (#532). `object-cover` reaches the
    /// host as `resizeMode: "cover"` with no objectFit; with a position beside
    /// it the image was drawn as "fill", squashed into its box.
    func testAPositionAloneKeepsTheFitTheResizeModeAskedFor() throws {
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let view = CraftNativePositionedImageView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.clipsToBounds = true; view.contentMode = .scaleAspectFill
        controller.view.addSubview(view)
        // Twice as tall as wide: cover fills the width and crops the height.
        let source = try image(10, 20)
        view.image = source
        let cases: [([String: Any], [String: Any], CGRect)] = [
            (["objectPosition": "center 30%"], ["resizeMode": "cover"], CGRect(x: 0, y: -30, width: 100, height: 200)),
            // The mode may be a prop, and the position a style.
            (["resizeMode": "cover"], ["objectPosition": "center 30%"], CGRect(x: 0, y: -30, width: 100, height: 200)),
            (["objectPosition": "right top"], ["resizeMode": "contain"], CGRect(x: 50, y: 0, width: 50, height: 100)),
            (["objectPosition": "left top"], ["resizeMode": "center"], CGRect(x: 0, y: 0, width: 10, height: 20)),
            (["objectPosition": "left top"], ["resizeMode": "stretch"], view.bounds),
            // No mode at all: fill, as it was.
            (["objectPosition": "left top"], [:], view.bounds),
            // An objectFit still decides, whatever the mode.
            (["objectPosition": "left top", "objectFit": "contain"], ["resizeMode": "cover"], CGRect(x: 0, y: 0, width: 50, height: 100)),
        ]
        for (props, style, frame) in cases {
            view.configureObjectGeometry(props: props, style: style)
            try assertRaster(view, source: source, frame: frame)
        }
    }

    func testRasterRestoresLegacyPaintingAndClearsReplacedSourceWithoutDuplication() throws {
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.rootViewController = controller; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let view = CraftNativePositionedImageView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        view.clipsToBounds = true; controller.view.addSubview(view)
        let source = try image(20, 10)
        view.image = source
        let child = try pixels(view)
        for mode: UIView.ContentMode in [.scaleAspectFit, .scaleAspectFill, .scaleToFill, .center] {
            view.contentMode = mode
            view.configureObjectGeometry(props: ["objectFit": "scale-down", "objectPosition": "right bottom"], style: [:])
            try assertRaster(view, source: source, frame: CGRect(x: 80, y: 90, width: 20, height: 10))
            view.configureObjectGeometry(props: [:], style: [:])
            try assertRaster(view, source: source, frame: view.bounds, mode: mode)
            XCTAssertTrue(view.image === source); XCTAssertTrue(try pixels(view) === child)
        }
        let replacement = try image(10, 20)
        view.image = replacement
        view.configureObjectGeometry(props: ["objectFit": "none", "objectPosition": "left top"], style: [:])
        try assertRaster(view, source: replacement, frame: CGRect(x: 0, y: 0, width: 10, height: 20))
        view.image = nil
        try assertRaster(view, source: nil, frame: .zero)
        XCTAssertNil(view.image); XCTAssertNil(child.image)
    }

    func testRasterTracksHostMutationsSourceReplacementAndRemount() throws {
        for type in ["Image", "ImageBackground"] {
            let screen = CraftNativeScreenController(config: CraftConfig()); screen.loadViewIfNeeded()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
            window.rootViewController = screen; window.makeKeyAndVisible()
            defer { window.isHidden = true }
            screen.evaluateScript("globalThis.__loads = 0; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'image-loaded') __loads++; };")
            let source = try png(20, 10)
            let view = try render(screen, source: source, fit: "scale-down", position: "right bottom", type: type)
            let decoded = try XCTUnwrap(view.image?.cgImage)
            try assertRaster(view, source: view.image, frame: CGRect(x: 80, y: 90, width: 20, height: 10))
            _ = try screen.applyMutation([
                "version": 1, "batchId": "pixels", "baseRevision": 0, "revision": 1,
                "operations": [["op": "updateNode", "id": "photo", "patch": ["props": ["objectFit": "contain", "objectPosition": "left top"]]]],
            ])
            view.layoutIfNeeded()
            try assertRaster(view, source: view.image, frame: CGRect(x: 0, y: 0, width: 100, height: 50))
            XCTAssertTrue(view.image?.cgImage === decoded)
            XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 1)
            let replacement = try png(10, 20)
            XCTAssertTrue(try render(screen, source: replacement, fit: "none", position: "left top", type: type) === view)
            try assertRaster(view, source: view.image, frame: CGRect(x: 0, y: 0, width: 10, height: 20))
            XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 2)
            screen.render(["type": "View", "id": "empty"])
            let remounted = try render(screen, source: replacement, fit: "scale-down", position: "right bottom", type: type)
            XCTAssertFalse(remounted === view)
            try assertRaster(remounted, source: remounted.image, frame: CGRect(x: 90, y: 80, width: 10, height: 20))
            XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 3)
        }
    }

    func testSmallImageScaleDownContainAndLivePositionKeepTheViewAndSource() throws {
        let screen = CraftNativeScreenController(config: CraftConfig()); screen.loadViewIfNeeded()
        let source = try png(20, 10)
        let view = try render(screen, source: source, fit: "scale-down", position: "right bottom")
        let child = try pixels(view), decoded = try XCTUnwrap(view.image?.cgImage)
        XCTAssertEqual(child.frame, CGRect(x: 80, y: 90, width: 20, height: 10))
        let changed = try render(screen, source: source, fit: "contain", position: "left top")
        XCTAssertTrue(changed === view); XCTAssertTrue(try pixels(changed) === child)
        XCTAssertTrue(changed.image?.cgImage === decoded, "geometry must not reload unchanged image data")
        XCTAssertEqual(child.frame, CGRect(x: 0, y: 0, width: 100, height: 50))
        _ = try render(screen, source: source, fit: "scale-down", position: "25% 75%")
        XCTAssertEqual(child.frame, CGRect(x: 20, y: 67.5, width: 20, height: 10))
        view.frame.size = CGSize(width: 10, height: 10); view.layoutIfNeeded()
        XCTAssertEqual(child.frame, CGRect(x: 0, y: 3.75, width: 10, height: 5))
    }

    func testCoverCropAndLargeScaleDownRecomputeForReplacementAndRemount() throws {
        let screen = CraftNativeScreenController(config: CraftConfig()); screen.loadViewIfNeeded()
        let source = try png(200, 100)
        let view = try render(screen, source: source, fit: "cover", position: "right top")
        XCTAssertEqual(try pixels(view).frame, CGRect(x: -100, y: 0, width: 200, height: 100))
        XCTAssertTrue(view.clipsToBounds)
        _ = try render(screen, source: source, fit: "scale-down", position: "bottom left")
        XCTAssertEqual(try pixels(view).frame, CGRect(x: 0, y: 50, width: 100, height: 50))
        let replacement = try png(10, 20)
        XCTAssertTrue(try render(screen, source: replacement, fit: "none", position: "top") === view)
        XCTAssertEqual(try pixels(view).frame, CGRect(x: 45, y: 0, width: 10, height: 20))
        screen.render(["type": "View", "id": "empty"])
        let remounted = try render(screen, source: replacement, fit: "scale-down")
        XCTAssertFalse(remounted === view)
        XCTAssertEqual(try pixels(remounted).frame, CGRect(x: 45, y: 40, width: 10, height: 20))
    }

    func testPropStylePrecedenceClearingAndImageBackgroundPreserveLegacyModes() throws {
        for type in ["Image", "ImageBackground"] {
            let screen = CraftNativeScreenController(config: CraftConfig()); screen.loadViewIfNeeded()
            let source = try png(20, 10)
            let view = try render(screen, source: source, fit: "scale-down", position: "right", style: ["objectFit": "cover", "objectPosition": "left"], type: type)
            XCTAssertEqual(try pixels(view).frame, CGRect(x: 80, y: 45, width: 20, height: 10))
            _ = try render(screen, source: source, fit: NSNull(), position: NSNull(), style: ["objectFit": "contain", "objectPosition": "bottom"], type: type)
            XCTAssertEqual(try pixels(view).frame, CGRect(x: 0, y: 50, width: 100, height: 50))
            _ = try render(screen, source: source, fit: "invalid", position: "invalid", type: type)
            XCTAssertEqual(try pixels(view).frame, view.bounds)
            _ = try render(screen, source: source, style: ["resizeMode": "cover"], type: type)
            XCTAssertFalse(view.usesObjectGeometry); XCTAssertFalse(try pixels(view).isHidden)
            XCTAssertEqual(try pixels(view).contentMode, .scaleAspectFill)
            XCTAssertNotNil(view.image); XCTAssertEqual(view.contentMode, .scaleAspectFill)
            _ = try render(screen, source: source, type: type)
            XCTAssertEqual(view.contentMode, .scaleAspectFit)
        }
    }

    func testTargetedFitMutationsDoNotReloadOrReplaceTheImage() throws {
        let screen = CraftNativeScreenController(config: CraftConfig()); screen.loadViewIfNeeded()
        screen.evaluateScript("globalThis.__loads = 0; globalThis.__stxNativeCallback = function(json) { const m = JSON.parse(json); if (m.type === 'EVENT' && m.payload.handlerName === 'image-loaded') __loads++; };")
        let view = try render(screen, source: png(200, 100), fit: "contain")
        let child = try pixels(view)
        XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 1)
        func patch(_ revision: Int, _ props: [String: Any]) throws {
            let result = try screen.applyMutation([
                "version": 1, "batchId": "image-\(revision)", "baseRevision": revision - 1, "revision": revision,
                "operations": [["op": "updateNode", "id": "photo", "patch": ["props": props]]],
            ])
            XCTAssertFalse(result.requiresFullRender)
            view.frame = CGRect(x: 0, y: 0, width: 100, height: 100); view.layoutIfNeeded()
        }
        try patch(1, ["objectFit": "cover", "objectPosition": "right top"])
        XCTAssertEqual(child.frame, CGRect(x: -100, y: 0, width: 200, height: 100))
        XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 1)
        try patch(2, ["source": png(10, 20), "objectFit": "scale-down"])
        XCTAssertEqual(child.frame, CGRect(x: 90, y: 0, width: 10, height: 20))
        XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 2)
        XCTAssertTrue(try pixels(view) === child); XCTAssertNotNil(view.superview)
        try patch(3, ["objectFit": NSNull(), "objectPosition": NSNull()])
        XCTAssertFalse(view.usesObjectGeometry); XCTAssertFalse(child.isHidden)
        XCTAssertEqual(child.contentMode, .scaleAspectFit)
        XCTAssertEqual(screen.evaluateScript("__loads")?.toInt32(), 2)
    }

    func testDownsampledSourceRetainsIntrinsicGeometry() throws {
        let uri = try png(400, 200)
        let data = try XCTUnwrap(Data(base64Encoded: String(uri.split(separator: ",")[1])))
        let decoded = try XCTUnwrap(CraftNativeScreenController.decodeImage(data, fitting: (CGSize(width: 100, height: 100), 2), fill: false))
        XCTAssertLessThan(decoded.size.width, 400)
        let view = CraftNativePositionedImageView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        view.configureObjectGeometry(props: ["objectFit": "scale-down"], style: [:]); view.image = decoded
        view.layoutIfNeeded()
        XCTAssertEqual(try pixels(view).frame, CGRect(x: 0, y: 75, width: 300, height: 150))
    }
}

@MainActor
final class NativeBarometerUnitTests: XCTestCase {
    private final class Source: CraftBarometerSource {
        var available = true
        var denied = false
        var refuse = false
        var stops = 0
        var receive: ((Result<CraftBarometerSample, Error>) -> Void)?
        func start(_ receive: @escaping (Result<CraftBarometerSample, Error>) -> Void) throws {
            if refuse { throw NSError(domain: "fixture", code: 1) }
            self.receive = receive
        }
        func stop() { stops += 1 }
        func sample(_ altitude: Double, pressure: Double = 1013.25, time: Double = 1000) {
            receive?(.success(CraftBarometerSample(pressureHpa: pressure, relativeAltitudeMeters: altitude, timestampMs: time)))
        }
    }
    private func code(_ answer: Result<Any, CraftNativeActionError>) -> String? {
        if case .failure(let error) = answer { return error.code }
        return nil
    }

    func testMissingHardwareAndDeniedPermissionAreDistinct() throws {
        let source = Source()
        let host = CraftNativeBarometer(makeSource: { source })
        defer { host.close() }
        source.available = false
        let availability = try XCTUnwrap(try host.perform(method: "getAvailability", args: []).get() as? [String: Bool])
        XCTAssertEqual(availability["relativeAltitude"], false)
        XCTAssertEqual(availability["background"], false)
        XCTAssertEqual(availability["absoluteAltitude"], false)
        XCTAssertEqual(code(host.perform(method: "start", args: [])), "UNAVAILABLE")
        source.available = true
        source.denied = true
        XCTAssertEqual(code(host.perform(method: "start", args: [])), "PERMISSION_DENIED")
        XCTAssertNil(source.receive)
    }

    func testInvalidAndFailedReplacementsKeepTheOriginalSession() {
        let first = Source(), replacement = Source()
        var next = first
        let host = CraftNativeBarometer(makeSource: { next })
        var events = [[String: Any]]()
        host.emit = { events.append($0) }
        defer { host.close() }
        XCTAssertNil(code(host.perform(method: "start", args: [])))
        for interval in [true, "20", 0, 4, 20.5, 60001, NSNull()] as [Any] {
            XCTAssertEqual(code(host.perform(method: "start", args: [["intervalMs": interval]])), "INVALID_ARGUMENT")
        }
        XCTAssertEqual(code(host.perform(method: "start", args: ["bad"])), "INVALID_ARGUMENT")
        XCTAssertEqual(code(host.perform(method: "start", args: [["background": "false"]])), "INVALID_ARGUMENT")
        XCTAssertEqual(code(host.perform(method: "start", args: [["background": true]])), "UNSUPPORTED")
        next = replacement
        replacement.refuse = true
        XCTAssertEqual(code(host.perform(method: "start", args: [])), "SENSOR_ERROR")
        XCTAssertEqual(first.stops, 0)
        XCTAssertEqual(replacement.stops, 1)
        first.sample(12)
        XCTAssertEqual(events.last?["relativeAltitudeMeters"] as? Double, 12)
    }

    func testSamplesAreThrottledWithoutInventingAltitudeAndLateCallbacksAreIgnored() {
        let first = Source(), second = Source()
        var next = first
        let host = CraftNativeBarometer(makeSource: { next })
        var events = [[String: Any]]()
        host.emit = { events.append($0) }
        defer { host.close() }
        XCTAssertNil(code(host.perform(method: "start", args: [["intervalMs": 100]])))
        first.sample(0, time: 1000)
        first.sample(2, time: 1050)
        first.sample(3, time: 1100)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.last?["pressureHpa"] as? Double, 1013.25)
        XCTAssertEqual(events.last?["timestampMs"] as? Double, 1100)
        next = second
        XCTAssertNil(code(host.perform(method: "start", args: [])))
        first.sample(99, time: 1200)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(first.stops, 1)
        second.sample(0)
        XCTAssertEqual(events.last?["relativeAltitudeMeters"] as? Double, 0)
    }

    func testBackgroundAndSensorErrorsAnnounceAGapAndStopExactlyOnce() {
        let first = Source(), second = Source()
        var next = first
        let host = CraftNativeBarometer(makeSource: { next })
        var events = [[String: Any]]()
        host.emit = { events.append($0) }
        XCTAssertNil(code(host.perform(method: "start", args: [])))
        XCTAssertTrue(host.stop(reason: "background"))
        XCTAssertFalse(host.stop(reason: "background"))
        XCTAssertEqual(events.last?["state"] as? String, "stopped")
        XCTAssertEqual(events.last?["reason"] as? String, "background")
        first.sample(42)
        XCTAssertEqual(events.count, 1)
        next = second
        XCTAssertNil(code(host.perform(method: "start", args: [])))
        second.sample(0, pressure: .nan)
        XCTAssertEqual(events.last?["reason"] as? String, "sensorError")
        XCTAssertEqual(second.stops, 1)
        host.close()
        host.close()
        second.sample(9)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(code(host.perform(method: "start", args: [])), "HOST_CLOSED")
        XCTAssertEqual(first.stops, 1)
        XCTAssertEqual(second.stops, 1)
    }

    func testAsynchronousPermissionFailureBalancesCoreMotionStart() {
        let source = Source()
        let host = CraftNativeBarometer(makeSource: { source })
        var events = [[String: Any]]()
        host.emit = { events.append($0) }
        defer { host.close() }
        XCTAssertNil(code(host.perform(method: "start", args: [])))
        source.denied = true
        source.receive?(.failure(NSError(domain: "CMErrorDomain", code: 105)))
        XCTAssertEqual(events.last?["reason"] as? String, "permissionDenied")
        XCTAssertEqual(source.stops, 1)
    }
}

@MainActor
final class NativePedometerUnitTests: XCTestCase {
    private final class Source: CraftPedometerSource {
        var availability = ["steps": true, "history": true, "background": false]
        var permission = "granted"
        var starts = [Date]()
        var ranges = [(Date, Date)]()
        var updates: ((Result<CraftPedometerSample, Error>) -> Void)?
        var queries = [(Result<CraftPedometerSample, Error>) -> Void]()
        var stops = 0
        func start(from: Date, receive: @escaping (Result<CraftPedometerSample, Error>) -> Void) { starts.append(from); updates = receive }
        func query(from: Date, to: Date, receive: @escaping (Result<CraftPedometerSample, Error>) -> Void) { ranges.append((from, to)); queries.append(receive) }
        func stop() { stops += 1 }
    }
    private let now = Date(timeIntervalSince1970: 2_000_000)
    private func code(_ answer: Result<Any, CraftNativeActionError>?) -> String? {
        if case .failure(let error) = answer { return error.code }
        return nil
    }

    func testScreenBridgeHonorsOptInAndHeadlessBoundary() async throws {
        for (enabled, headless, expected) in [(false, false, "CAPABILITY_DISABLED"), (true, true, "NEEDS_ACTIVITY"), (true, false, "")] {
            var config = CraftConfig()
            config.enablePedometer = enabled
            XCTAssertEqual(CraftNativeActions.capabilities(config: config).contains("pedometer"), enabled)
            let screen = CraftNativeScreenController(config: config, isAppScript: headless)
            screen.loadViewIfNeeded()
            defer { screen.viewDidDisappear(false) }
            screen.evaluateScript("""
                globalThis.__pedoReply = null;
                globalThis.__stxNativeCallback = function(json) {
                    const m = JSON.parse(json);
                    if (m.type === 'API_RESPONSE' || m.type === 'API_ERROR') __pedoReply = m;
                };
                __stxNativeBridge.postMessage(JSON.stringify({type:'API_REQUEST',id:'pedo-test',payload:{version:1,module:'Pedometer',method:'getAvailability',args:[]}}));
            """)
            for _ in 0..<100 {
                if screen.evaluateScript("__pedoReply !== null")?.toBool() == true { break }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
            let answer = try XCTUnwrap(screen.evaluateScript("__pedoReply")?.toDictionary())
            let payload = try XCTUnwrap(answer["payload"] as? [String: Any])
            if expected.isEmpty {
                XCTAssertEqual(answer["type"] as? String, "API_RESPONSE")
                XCTAssertNotNil(payload["data"])
            } else { XCTAssertEqual(payload["code"] as? String, expected) }
        }
    }

    func testHistoryPreservesTheRequestedIntervalAndOptionalMeasurements() throws {
        let source = Source()
        let host = CraftNativePedometer(makeSource: { source }, now: { self.now })
        defer { host.close() }
        var answer: Result<Any, CraftNativeActionError>?
        host.perform(method: "query", args: [["startDate": 1_999_000_000.0, "endDate": 1_999_500_000.0]], token: "history") { answer = $0 }
        XCTAssertNil(answer)
        XCTAssertEqual(source.ranges.first?.0.timeIntervalSince1970, 1_999_000)
        XCTAssertEqual(source.ranges.first?.1.timeIntervalSince1970, 1_999_500)
        source.queries[0](.success(CraftPedometerSample(startDate: 1_999_000_000, endDate: 1_999_500_000, steps: 42, distanceMeters: 25, floorsAscended: 2)))
        let value = try XCTUnwrap(try answer?.get() as? [String: Any])
        XCTAssertEqual(value["kind"] as? String, "interval")
        XCTAssertEqual(value["steps"] as? Int, 42)
        XCTAssertEqual(value["distanceMeters"] as? Double, 25)
        XCTAssertEqual(value["floorsAscended"] as? Int, 2)
        XCTAssertNil(value["cadenceStepsPerSecond"])
        XCTAssertNil(value["stepsSinceBoot"])
    }

    func testHistoryRejectsExpiredFutureReversedAndBooleanDatesBeforeQuerying() {
        let source = Source()
        let host = CraftNativePedometer(makeSource: { source }, now: { self.now })
        defer { host.close() }
        let invalid: [[String: Any]] = [[:], ["startDate": true], ["startDate": "1999000000"],
            ["startDate": 0], ["startDate": 2_000_000_001.0], ["startDate": 1_999_000_000.0, "endDate": 2_000_000_001.0],
            ["startDate": 1_999_000_000.0, "endDate": 1_998_000_000.0]]
        for options in invalid {
            var answer: Result<Any, CraftNativeActionError>?
            host.perform(method: "query", args: [options], token: UUID().uuidString) { answer = $0 }
            XCTAssertEqual(code(answer), "INVALID_ARGUMENT")
        }
        XCTAssertTrue(source.ranges.isEmpty)
    }

    func testLiveCadenceUsesStepsPerSecondAndReplacementIgnoresLateReadings() {
        let first = Source(), second = Source()
        var next = first
        let host = CraftNativePedometer(makeSource: { next }, now: { self.now })
        var events = [[String: Any]]()
        host.emit = { events.append($0) }
        defer { host.close() }
        host.perform(method: "start", args: [], token: "start") { XCTAssertNil(self.code($0)) }
        first.updates?(.success(CraftPedometerSample(startDate: 2_000_000_000, endDate: 2_000_001_000, steps: 3, cadenceStepsPerSecond: 3, paceSecondsPerMeter: 0.4)))
        XCTAssertEqual(events.last?["cadenceStepsPerSecond"] as? Double, 3)
        XCTAssertEqual(events.last?["paceSecondsPerMeter"] as? Double, 0.4)
        host.perform(method: "start", args: [["background": true]], token: "invalid") { XCTAssertEqual(self.code($0), "UNSUPPORTED") }
        XCTAssertEqual(first.stops, 0)
        next = second
        host.perform(method: "start", args: [], token: "second") { XCTAssertNil(self.code($0)) }
        XCTAssertEqual(first.stops, 1)
        first.updates?(.success(CraftPedometerSample(startDate: 0, endDate: 1, steps: 99)))
        XCTAssertEqual(events.count, 1)
        host.stop(reason: "background")
        XCTAssertEqual(events.last?["reason"] as? String, "background")
        second.updates?(.success(CraftPedometerSample(startDate: 0, endDate: 1, steps: 99)))
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(second.stops, 1)
    }

    func testQueryCancellationAndDisposalIgnoreLateAnswers() {
        let source = Source()
        let host = CraftNativePedometer(makeSource: { source }, now: { self.now })
        var answers = 0
        let options: [String: Any] = ["startDate": 1_999_000_000.0]
        host.perform(method: "query", args: [options], token: "cancel") { _ in answers += 1 }
        host.cancel("cancel")
        source.queries[0](.success(CraftPedometerSample(startDate: 0, endDate: 1, steps: 1)))
        host.perform(method: "query", args: [options], token: "close") { _ in answers += 1 }
        host.close()
        source.queries[1](.success(CraftPedometerSample(startDate: 0, endDate: 1, steps: 1)))
        XCTAssertEqual(answers, 0)
        host.perform(method: "query", args: [options], token: "closed") { XCTAssertEqual(self.code($0), "HOST_CLOSED") }
    }

    func testPermissionRequestAndUnavailableHardwareHaveExplicitAnswers() throws {
        let source = Source()
        source.permission = "notDetermined"
        let host = CraftNativePedometer(makeSource: { source }, now: { self.now })
        defer { host.close() }
        var answer: Result<Any, CraftNativeActionError>?
        host.perform(method: "requestPermission", args: [], token: "permission") { answer = $0 }
        XCTAssertNil(answer)
        source.permission = "denied"
        source.queries[0](.failure(NSError(domain: "motion", code: 1)))
        XCTAssertEqual(try answer?.get() as? String, "denied")
        host.perform(method: "start", args: [], token: "denied") { XCTAssertEqual(self.code($0), "PERMISSION_DENIED") }
        source.availability["steps"] = false
        host.perform(method: "start", args: [], token: "unavailable") { XCTAssertEqual(self.code($0), "UNAVAILABLE") }
    }
}

@MainActor
final class NativeHealthBackgroundUnitTests: XCTestCase {
    private final class Storage: CraftHealthBackgroundPersistence {
        var state = CraftHealthBackgroundState()
        var failLoad = false
        var failSave = false
        func load() throws -> CraftHealthBackgroundState {
            if failLoad { throw CraftHealthBackgroundError.unavailable }
            return state
        }
        func save(_ value: CraftHealthBackgroundState) throws {
            if failSave { throw CraftHealthBackgroundError.outboxFull }
            state = value
        }
    }
    private final class Source: CraftHealthBackgroundSource {
        var updates: [String: (Error?, @escaping () -> Void) -> Void] = [:]
        var requests: [(String, Data?, (Result<CraftHealthBackgroundPage, Error>) -> Void)] = []
        var enableError: Error?
        var cancelled = 0
        var stopped = 0
        var disabled: [String] = []
        var enables: [(String, String)] = []
        func observe(type: String, update: @escaping (Error?, @escaping () -> Void) -> Void) -> () -> Void {
            updates[type] = update
            return { self.stopped += 1 }
        }
        func disable(type: String) { disabled.append(type) }
        func enable(type: String, frequency: String, completion: @escaping (Error?) -> Void) {
            enables.append((type, frequency)); completion(enableError)
        }
        func read(type: String, anchor: Data?, completion: @escaping (Result<CraftHealthBackgroundPage, Error>) -> Void) -> () -> Void {
            requests.append((type, anchor, completion))
            return { self.cancelled += 1 }
        }
        func deliver(_ index: Int, anchor: UInt8, sample: Bool = true, deleted: [String] = [], more: Bool = false) {
            requests[index].2(.success(CraftHealthBackgroundPage(anchor: Data([anchor]),
                samples: sample ? [CraftHealthBackgroundSample(id: "sample-\(anchor)", startDate: 1000, endDate: 2000, value: 3, unit: "count")] : [], deleted: deleted, more: more)))
        }
    }

    func testDisabledBridgeRejectsBackgroundDeliveryAndDoesNotAdvertiseIt() async {
        let config = CraftConfig()
        XCTAssertFalse(CraftNativeActions.capabilities(config: config).contains("healthBackground"))
        XCTAssertFalse(CraftNativeActions.capabilities(config: config).contains("healthHeartRateErrors"), "no HealthKit, no heart-rate errors")
        let result: Result<Any, CraftNativeActionError> = await withCheckedContinuation { next in
            CraftNativeActions.perform(requestToken: UUID().uuidString, version: 1, module: "HealthBackground", method: "pending", args: [], config: config) { next.resume(returning: $0) }
        }
        guard case .failure(let error) = result else { return XCTFail("disabled background health must reject") }
        XCTAssertEqual(error.code, "CAPABILITY_DISABLED")
        var enabled = config
        enabled.enableHealthKit = true
        enabled.enableHealthKitBackground = true
        XCTAssertTrue(CraftNativeActions.capabilities(config: enabled).contains("healthBackground"))
        XCTAssertTrue(CraftNativeActions.capabilities(config: enabled).contains("healthHeartRateErrors"), "a screen can tell this host reports why a stream stopped")
    }

    func testDeltaAndAnchorSurviveRelaunchUntilExplicitAcknowledgement() throws {
        let storage = Storage(), source = Source()
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "hourly")
        source.deliver(0, anchor: 1, deleted: ["removed-id"])
        XCTAssertEqual(storage.state.anchors["steps"], Data([1]))
        let batch = try XCTUnwrap(storage.state.batches.first)
        XCTAssertEqual(batch.deleted, ["removed-id"])
        XCTAssertEqual(batch.samples.first?.unit, "count")
        host.stop()
        let resumed = Source(), next = CraftHealthBackground(source: resumed, persistence: storage)
        next.configure(types: ["steps"], frequency: "hourly")
        XCTAssertEqual(resumed.requests.first?.1, Data([1]))
        resumed.deliver(0, anchor: 2, sample: false)
        next.perform(method: "pending", args: []) { result in
            guard case .success(let value) = result else { return XCTFail("pending failed") }
            XCTAssertEqual((value as? [[String: Any]])?.first?["id"] as? String, batch.id)
        }
        next.perform(method: "acknowledge", args: [[batch.id]]) { result in
            guard case .success = result else { return XCTFail("ack failed") }
        }
        XCTAssertTrue(storage.state.batches.isEmpty)
        XCTAssertEqual(storage.state.anchors["steps"], Data([2]))
        next.stop()
    }

    func testPersistenceFailureRetainsAnchorAndAcknowledgesObserverExactlyOnce() {
        let storage = Storage(), source = Source()
        storage.state.anchors["steps"] = Data([7])
        storage.state.observedTypes = ["steps"]
        storage.failSave = true
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "daily")
        var acknowledgements = 0
        source.updates["steps"]?(nil) { acknowledgements += 1 }
        source.deliver(0, anchor: 8)
        XCTAssertEqual(acknowledgements, 1)
        XCTAssertEqual(storage.state.anchors["steps"], Data([7]))
        XCTAssertTrue(storage.state.batches.isEmpty)
        XCTAssertNotNil(host.errors["steps"])
        source.deliver(0, anchor: 9)
        XCTAssertEqual(acknowledgements, 1)
        storage.failSave = false
        host.refresh()
        XCTAssertEqual(source.requests.last?.1, Data([7]))
        host.stop()
    }

    func testCoalescedWakesPageBeforeAcknowledgingAndKeepDeletions() {
        let storage = Storage(), source = Source()
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "immediate")
        var acknowledged = 0
        source.updates["steps"]?(nil) { acknowledged += 1 }
        source.updates["steps"]?(nil) { acknowledged += 1 }
        source.deliver(0, anchor: 1, more: true)
        XCTAssertEqual(acknowledged, 0)
        XCTAssertEqual(source.requests[1].1, Data([1]))
        source.deliver(1, anchor: 2, sample: false, deleted: ["deleted"])
        XCTAssertEqual(acknowledged, 2)
        XCTAssertEqual(storage.state.batches.count, 2)
        XCTAssertEqual(storage.state.batches.last?.deleted, ["deleted"])
        host.stop()
    }

    func testStopAcknowledgesAndLateQueriesOrOldObserversCannotAdvanceState() {
        let storage = Storage(), source = Source()
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "weekly")
        var acknowledged = 0
        source.updates["steps"]?(nil) { acknowledged += 1 }
        let old = source.updates["steps"]
        host.stop()
        XCTAssertEqual(acknowledged, 1)
        XCTAssertEqual(source.cancelled, 1)
        source.deliver(0, anchor: 1)
        old?(nil) { acknowledged += 1 }
        XCTAssertEqual(acknowledged, 2)
        XCTAssertTrue(storage.state.anchors.isEmpty)
        XCTAssertEqual(source.stopped, 1)
    }

    func testCorruptOrLockedStorageNeverStartsFromAnEmptyAnchor() {
        let storage = Storage(), source = Source()
        storage.failLoad = true
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "hourly")
        XCTAssertTrue(source.requests.isEmpty)
        XCTAssertTrue(source.enables.isEmpty)
        host.perform(method: "pending", args: []) { result in
            guard case .failure(let error) = result else { return XCTFail("must not silently reset") }
            XCTAssertEqual(error.code, "STORAGE_ERROR")
        }
        storage.failLoad = false
        host.refresh()
        XCTAssertEqual(source.requests.count, 1)
        host.stop()
    }

    func testRemovedTypesDisableDeliveryAndFailedAckKeepsTheOutbox() {
        let storage = Storage(), source = Source()
        storage.state.anchors["sleep"] = Data([1])
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "hourly")
        XCTAssertEqual(source.disabled, ["sleep"])
        source.deliver(0, anchor: 2)
        storage.failSave = true
        host.perform(method: "acknowledge", args: [storage.state.batches.map(\.id)]) { result in
            guard case .failure(let error) = result else { return XCTFail("must retain batch") }
            XCTAssertEqual(error.code, "STORAGE_ERROR")
        }
        XCTAssertEqual(storage.state.batches.count, 1)
        host.stop()
    }

    func testReadSuccessCannotHideARegistrationFailure() {
        let storage = Storage(), source = Source()
        source.enableError = CraftHealthBackgroundError.unavailable
        let host = CraftHealthBackground(source: source, persistence: storage)
        host.configure(types: ["steps"], frequency: "hourly")
        source.updates["steps"]?(nil, {})
        source.deliver(0, anchor: 1)
        XCTAssertNotNil(host.errors["steps.registration"])
        source.enableError = nil
        host.refresh()
        XCTAssertNil(host.errors["steps.registration"])
        host.stop()
    }

    func testHungReadAcknowledgesAtDeadlineAndRejectsItsLateResult() async {
        let storage = Storage(), source = Source()
        let host = CraftHealthBackground(source: source, persistence: storage, readTimeout: 0.02)
        host.configure(types: ["steps"], frequency: "hourly")
        let acknowledged = expectation(description: "HealthKit acknowledgement at native deadline")
        acknowledged.assertForOverFulfill = true
        source.updates["steps"]?(nil) { acknowledged.fulfill() }
        await fulfillment(of: [acknowledged], timeout: 2)
        XCTAssertEqual(source.cancelled, 1)
        source.deliver(0, anchor: 1)
        XCTAssertTrue(storage.state.anchors.isEmpty)
        XCTAssertNotNil(host.errors["steps"])
        host.stop()
    }

    func testRemovedDeclarationIsDisabledEvenBeforeItsFirstSampleArrives() {
        let storage = Storage(), first = Source()
        let host = CraftHealthBackground(source: first, persistence: storage)
        host.configure(types: ["steps"], frequency: "hourly")
        XCTAssertTrue(storage.state.anchors.isEmpty)
        host.stop()
        let second = Source(), disabled = CraftHealthBackground(source: second, persistence: storage)
        disabled.configure(types: [], frequency: "hourly")
        XCTAssertEqual(second.disabled, ["steps"])
        XCTAssertTrue(second.requests.isEmpty)
        disabled.stop()
    }

    func testAtomicFileRoundTripAndCorruptionDetection() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("health.json")
        let file = CraftHealthBackgroundFile(url: url)
        XCTAssertTrue(try file.load().anchors.isEmpty)
        var state = CraftHealthBackgroundState()
        state.anchors["steps"] = Data([1, 2, 3])
        state.batches = [CraftHealthBackgroundBatch(id: "batch", type: "steps", samples: [], deleted: ["id"])]
        try file.save(state)
        XCTAssertEqual(try file.load().anchors, state.anchors)
        XCTAssertEqual(try file.load().batches.first?.deleted, ["id"])
        try Data("broken".utf8).write(to: url)
        XCTAssertThrowsError(try file.load())
    }
}

/// The interactive row swipe HQ Habits asked for (`swipeReveal`): the content
/// follows the finger, springs open or closed, and the page hears only the
/// settles the user caused.
final class RowSwipeRevealUnitTests: XCTestCase {
    private func find(_ id: String, in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == id { return view }
        for child in view.subviews { if let hit = find(id, in: child) { return hit } }
        return nil
    }

    private func row(reveal: Any = 88, open: Bool = false) -> [String: Any] {
        ["id": "row", "type": "View", "style": ["overflow": "hidden", "height": 60, "width": 390], "children": [
            ["id": "content", "type": "View", "props": ["swipeReveal": reveal, "swipeOpen": open, "testID": "swipe-content"],
             "events": ["onSwipeSettle": "settled"],
             "style": ["height": 60, "width": 390, "backgroundColor": "#ffffff"], "children": [
                ["type": "Text", "children": ["Habit"]],
                ["id": "actions", "type": "View", "props": ["testID": "swipe-actions"],
                 "style": ["position": "absolute", "top": 0, "bottom": 0, "right": -88, "width": 88, "backgroundColor": "#ff3b30"],
                 "children": [["type": "Button", "props": ["title": "Remove", "testID": "swipe-remove"], "events": ["onPress": "remove"]]]],
             ]],
        ]]
    }

    func testTheContentFollowsThePanSpringsOpenAndReportsOnlyTheUsersSettles() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        defer { host.viewDidDisappear(false) }
        host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 300)
        host.evaluateScript("""
            globalThis.__events = [];
            globalThis.__stxNativeCallback = function(json) {
                const message = JSON.parse(json);
                if (message.type === 'EVENT') __events.push(message.payload.handlerName + ':' + JSON.stringify(message.payload.nativeEvent));
            };
        """)
        host.render(row())
        host.view.layoutIfNeeded()
        let content = try XCTUnwrap(find("swipe-content", in: host.view))
        let swipe = try XCTUnwrap(host.rowSwipeReveal(for: content), "swipeReveal installs the interactive swipe")
        XCTAssertEqual(content.transform.tx, 0)
        func events() -> String {
            let deadline = Date().addingTimeInterval(1)
            while Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            return host.evaluateScript("__events.join('|')")?.toString() ?? ""
        }

        // 1:1, none past closed, a rubber band past the actions' width.
        swipe.track(.began, translationX: 0, velocityX: -100)
        swipe.track(.changed, translationX: -40, velocityX: -100)
        XCTAssertEqual(content.transform.tx, -40, accuracy: 0.01, "the content follows the finger")
        swipe.track(.changed, translationX: 30, velocityX: 100)
        XCTAssertEqual(content.transform.tx, 0, accuracy: 0.01, "nothing past closed")
        swipe.track(.changed, translationX: -200, velocityX: -100)
        XCTAssertLessThan(content.transform.tx, -88)
        XCTAssertGreaterThan(content.transform.tx, -140, "resistance past the actions")

        // A slow release past half opens, and says so once.
        swipe.track(.changed, translationX: -60, velocityX: -50)
        swipe.track(.ended, translationX: -60, velocityX: -50)
        XCTAssertEqual(content.transform.tx, -88, accuracy: 0.01)
        XCTAssertTrue(swipe.open)
        XCTAssertEqual(events(), "settled:{\"open\":true}")

        // Open: the actions ride in and take their taps; the content does not.
        let remove = try XCTUnwrap(find("swipe-remove", in: host.view))
        let onRemove = remove.convert(CGPoint(x: remove.bounds.midX, y: remove.bounds.midY), to: host.view)
        let hit = try XCTUnwrap(host.view.hitTest(onRemove, with: nil))
        XCTAssertTrue(hit === remove || hit.isDescendant(of: remove), "a tap on the open tray reaches Remove")
        let shield = try XCTUnwrap(find("craft-swipe-close", in: content))
        XCTAssertTrue(host.view.hitTest(content.convert(CGPoint(x: 100, y: 30), to: host.view), with: nil) === shield,
                      "a tap on the content closes the row instead of reaching it")

        // A tap on the content closes it, reported; the page's own change is not.
        swipe.shieldTapped()
        XCTAssertEqual(content.transform.tx, 0, accuracy: 0.01)
        XCTAssertNil(find("craft-swipe-close", in: content))
        XCTAssertEqual(events(), "settled:{\"open\":true}|settled:{\"open\":false}")
        host.render(row(open: true))
        host.view.layoutIfNeeded()
        XCTAssertEqual(content.transform.tx, -88, accuracy: 0.01, "swipeOpen opens it")
        host.render(row(open: false))
        XCTAssertEqual(content.transform.tx, 0, accuracy: 0.01)
        XCTAssertEqual(events(), "settled:{\"open\":true}|settled:{\"open\":false}", "a change the page made is not echoed")

        // A fling opens from a short drag; one back closes.
        swipe.track(.began, translationX: 0, velocityX: -900)
        swipe.track(.changed, translationX: -20, velocityX: -900)
        swipe.track(.ended, translationX: -20, velocityX: -900)
        XCTAssertTrue(swipe.open, "a leftward fling opens")
        swipe.track(.began, translationX: 0, velocityX: 900)
        swipe.track(.changed, translationX: 10, velocityX: 900)
        swipe.track(.ended, translationX: 10, velocityX: 900)
        XCTAssertFalse(swipe.open, "a rightward fling closes")
    }

    func testAWidthThatIsNotAFiniteNumberTurnsTheSwipeOff() throws {
        let host = CraftNativeScreenController(config: CraftConfig())
        host.loadViewIfNeeded()
        defer { host.viewDidDisappear(false) }
        for reveal in [Double.nan, Double.infinity, -10, 0] {
            host.render(row(reveal: reveal))
            let content = try XCTUnwrap(find("swipe-content", in: host.view))
            XCTAssertNil(host.rowSwipeReveal(for: content), "swipeReveal \(reveal)")
            XCTAssertEqual(content.transform.tx, 0)
        }
    }
}

/// Turns of the main run loop until `done`, or five seconds have passed. A
/// fixed few milliseconds is not a turn: on a slow Mac the loop's time is up
/// before it reaches the work it was given.
@MainActor
private func turnMainRunLoop(until done: () -> Bool) {
    let deadline = Date().addingTimeInterval(5)
    while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
}

@MainActor
final class NativeAnimationNextUnitTests: XCTestCase {
    private func find(_ testID: String, in root: UIView) -> UIView? {
        if root.accessibilityIdentifier == testID { return root }
        for child in root.subviews { if let found = find(testID, in: child) { return found } }
        return nil
    }

    private func cardDocument(width: CGFloat, height: CGFloat, radius: CGFloat, opacity: CGFloat, scale: CGFloat) -> [String: Any] {
        ["id": "root", "type": "View", "style": ["width": 320, "height": 240, "backgroundColor": "#ffffff"], "children": [
            ["id": "pill", "type": "View", "props": ["testID": "anim-pill"],
             "style": [
                "width": width,
                "height": height,
                "borderRadius": radius,
                "opacity": opacity,
                "backgroundColor": "#111827",
                "transform": [["scale": scale]],
             ]],
        ]]
    }

    func testAnimatedChangeSpringsTransformCornerRadiusAndBoundsAndFadesStayingOpacity() throws {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render(cardDocument(width: 160, height: 48, radius: 12, opacity: 1.0, scale: 1.0))
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let pill = try XCTUnwrap(find("anim-pill", in: host.view))
        XCTAssertEqual(pill.layer.cornerRadius, 12, accuracy: 0.01)
        XCTAssertEqual(pill.alpha, 1.0, accuracy: 0.001)

        // Button-to-progress morph + scale + staying-view opacity change (#664).
        // The longest there is, so a slow Mac still finds it running.
        host.beginAnimatedChange(["duration": 1, "curve": "spring", "bounce": 0.25])
        host.render(cardDocument(width: 48, height: 48, radius: 24, opacity: 0.35, scale: 1.15))
        turnMainRunLoop { pill.layer.animation(forKey: "craft.change.transform") != nil }

        let afterPill = try XCTUnwrap(find("anim-pill", in: host.view))
        XCTAssertTrue(pill === afterPill, "staying view must be reused across render")
        XCTAssertEqual(pill.bounds.size.width, 48, accuracy: 0.5)
        XCTAssertEqual(pill.layer.cornerRadius, 24, accuracy: 0.5)
        XCTAssertEqual(pill.alpha, 0.35, accuracy: 0.001)
        let keys = pill.layer.animationKeys() ?? []
        XCTAssertTrue(pill.layer.animation(forKey: "craft.change.bounds.size") is CASpringAnimation, "bounds.size should spring-animate (keys=\(keys))")
        let cornerAnim = try XCTUnwrap(pill.layer.animation(forKey: "craft.change.cornerRadius") as? CASpringAnimation, "cornerRadius should spring-animate (keys=\(keys))")
        XCTAssertEqual((cornerAnim.fromValue as? NSNumber)?.doubleValue ?? -1, 12, accuracy: 0.5)
        XCTAssertTrue(pill.layer.animation(forKey: "craft.change.transform") is CASpringAnimation, "transform should spring-animate (keys=\(keys))")
        let opacityAnim = try XCTUnwrap(pill.layer.animation(forKey: "craft.change.opacity") as? CABasicAnimation, "staying-view opacity should animate (keys=\(keys))")
        XCTAssertFalse(opacityAnim is CASpringAnimation, "opacity should not overshoot with spring bounce")
        XCTAssertEqual((opacityAnim.fromValue as? NSNumber)?.doubleValue ?? -1, 1.0, accuracy: 0.01)

        // A second animated change interrupts and removes prior layer animations cleanly.
        host.beginAnimatedChange(["duration": 0.2, "curve": "linear"])
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.cornerRadius"))
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.transform"))
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.opacity"))
    }

    func testTransformOnlyAnimatedChangeDoesNotDoubleAnimateBoundsSize() throws {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render(cardDocument(width: 80, height: 80, radius: 16, opacity: 1.0, scale: 0.8))
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let pill = try XCTUnwrap(find("anim-pill", in: host.view))

        host.beginAnimatedChange(["duration": 1, "curve": "spring", "bounce": 0.2])
        host.render(cardDocument(width: 80, height: 80, radius: 16, opacity: 1.0, scale: 1.0))
        turnMainRunLoop { pill.layer.animation(forKey: "craft.change.transform") != nil }

        XCTAssertTrue(pill.layer.animation(forKey: "craft.change.transform") is CASpringAnimation, "transform-only change must spring-animate")
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.bounds.size"), "returning from a scaled transform must not double-animate bounds.size")
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.cornerRadius"), "unchanged cornerRadius must not animate")
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.opacity"), "unchanged opacity must not animate")
    }

    private func svgRingDocument(dashArray: Any = "120 120", dashOffset: CGFloat = 120) -> [String: Any] {
        [
            "id": "root",
            "type": "View",
            "style": ["width": 200, "height": 200, "backgroundColor": "#ffffff"],
            "children": [
                [
                    "id": "svg-root",
                    "type": "Svg",
                    "props": ["testID": "progress-ring", "viewBox": [0, 0, 48, 48]],
                    "style": ["position": "absolute", "left": 20, "top": 20, "width": 48, "height": 48],
                    "children": [
                        [
                            "id": "ring",
                            "type": "Path",
                            "props": [
                                "geometry": [0, 4, 24, 1, 44, 24],
                                "fill": "none",
                                "stroke": "#2563eb",
                                "strokeWidth": 4,
                                "strokeDasharray": dashArray,
                                "strokeDashoffset": dashOffset,
                                "strokeLinecap": "round",
                            ],
                        ],
                    ],
                ],
            ],
        ]
    }

    func testSvgDashArrayStringParsingAndScalarAnimateKeyframes() throws {
        XCTAssertEqual(CraftNativeSvgView.parseDashArray("24 12"), [24, 12])
        XCTAssertEqual(CraftNativeSvgView.parseDashArray("10, 5.5"), [10, 5.5])
        XCTAssertEqual(CraftNativeSvgView.parseDashArray("none"), [])
        XCTAssertEqual(CraftNativeSvgView.parseDashArray([12, -4, true, Double.nan, 6] as [Any]), [12, 6])

        let dashAnimate: [String: Any] = [
            "attributeName": "stroke-dashoffset",
            "duration": 2.0,
            "from": 100,
            "to": 0,
            "repeatCount": 1,
            "fill": "freeze",
            "easing": "easeInOut",
        ]
        XCTAssertEqual(try XCTUnwrap(CraftNativeSvgView.scalarKeyframe(dashAnimate, attribute: "strokeDashoffset", at: 0)), 100, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(CraftNativeSvgView.scalarKeyframe(dashAnimate, attribute: "strokeDashoffset", at: 1.0)), 50, accuracy: 0.01)
        // easeInOut at t=0.25 -> 2 * 0.25^2 = 0.125 -> 100 - 12.5 = 87.5
        XCTAssertEqual(try XCTUnwrap(CraftNativeSvgView.scalarKeyframe(dashAnimate, attribute: "strokeDashoffset", at: 0.5)), 87.5, accuracy: 0.01)
        // Frozen at final frame once repeatCount elapses.
        XCTAssertEqual(try XCTUnwrap(CraftNativeSvgView.scalarKeyframe(dashAnimate, attribute: "strokeDashoffset", at: 2.5)), 0, accuracy: 0.01)
        var nonFrozen = dashAnimate
        nonFrozen.removeValue(forKey: "fill")
        XCTAssertNil(CraftNativeSvgView.scalarKeyframe(nonFrozen, attribute: "strokeDashoffset", at: 2.5))

        let children: [Any] = [[
            "type": "Path",
            "children": [["type": "Animate", "props": dashAnimate]],
        ]]
        XCTAssertEqual(CraftNativeSvgView.cycleDuration(children), 2.0, accuracy: 0.001)
    }

    func testSvgStrokeDashoffsetAnimatesAcrossCraftAnimationNextAndRespectsReduceMotion() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render(svgRingDocument(dashArray: "120 120", dashOffset: 120))
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let svg = try XCTUnwrap(find("progress-ring", in: host.view) as? CraftNativeSvgView)
        XCTAssertTrue(svg.layer is CraftNativeSvgLayer, "CraftNativeSvgView must be backed by CraftNativeSvgLayer")
        XCTAssertEqual(svg.currentStrokeDashoffsets()["ring"] ?? -1, 120, accuracy: 0.01)

        host.beginAnimatedChange(["duration": 0.4, "curve": "spring", "bounce": 0.15], reduceMotion: false)
        host.render(svgRingDocument(dashArray: "120 120", dashOffset: 0))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertTrue(svg.layer.animation(forKey: "craft.change.craftStrokeProgress") is CASpringAnimation,
                      "strokeDashoffset change must spring-animate craftStrokeProgress on CraftNativeSvgLayer")
        XCTAssertEqual(svg.transitionFromDashoffsets?["ring"] ?? -1, 120, accuracy: 0.01)
        svg.transitionProgressOverride = 0.5
        XCTAssertEqual(svg.effectiveStrokeDashoffset(for: "ring", target: 0), 60, accuracy: 0.01)
        let rendered = UIGraphicsImageRenderer(size: svg.bounds.size).image { _ in svg.draw(svg.bounds) }
        XCTAssertGreaterThan(rendered.size.width, 0)
        svg.transitionProgressOverride = nil

        // Reduce Motion suppresses strokeDashoffset Core Animation and cleans prior state.
        host.beginAnimatedChange(["duration": 0.3, "curve": "spring"], reduceMotion: true)
        XCTAssertNil(svg.transitionFromDashoffsets)
        XCTAssertNil(svg.layer.animation(forKey: "craft.change.craftStrokeProgress"))
        host.render(svgRingDocument(dashArray: "120 120", dashOffset: 90))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNil(svg.layer.animation(forKey: "craft.change.craftStrokeProgress"))
        XCTAssertNil(svg.transitionFromDashoffsets)
    }

    func testMultiStageKeyframesAnimateTargetedViewInPlaceAndSanitizeHostileValues() throws {
        // Hostile spec options and oversized/non-monotonic keyframes sanitize safely.
        let hostileFrames = (0..<40).map { i -> [String: Any] in
            ["offset": i == 5 ? Double.nan : Double(i) / 40.0, "scale": i == 0 ? true : 1.0]
        }
        let hostileSpec = CraftNativeAnimationSpec([
            "duration": Double.nan,
            "bounce": true,
            "curve": "invalid",
            "keyframes": hostileFrames,
        ])
        XCTAssertEqual(hostileSpec.duration, 0.35, accuracy: 0.001)
        XCTAssertEqual(hostileSpec.bounce, 0, accuracy: 0.001)
        XCTAssertEqual(hostileSpec.curve, "spring")
        XCTAssertEqual(hostileSpec.keyframes.count, 32, "keyframes must be capped at 32 stages")
        XCTAssertNil(hostileSpec.keyframes.first?.scale, "Bool scale must be rejected")

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render(cardDocument(width: 80, height: 80, radius: 16, opacity: 1.0, scale: 1.0))
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let pill = try XCTUnwrap(find("anim-pill", in: host.view))

        // In-place elastic multi-stage keyframes without mutating VDOM props (#664).
        host.beginAnimatedChange([
            "duration": 0.45,
            "curve": "easeInOut",
            "target": "anim-pill",
            "keyframes": [
                ["offset": 0.0, "scale": 0.72, "opacity": 0.6, "cornerRadius": 8],
                ["offset": 0.45, "scale": 1.24, "opacity": 1.0, "cornerRadius": 22],
                ["offset": 0.78, "scale": 0.94, "cornerRadius": 14],
                ["offset": 1.0, "scale": 1.0, "opacity": 1.0, "cornerRadius": 16],
            ],
        ], reduceMotion: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let transformAnim = try XCTUnwrap(pill.layer.animation(forKey: "craft.change.transform") as? CAKeyframeAnimation)
        XCTAssertEqual(transformAnim.values?.count, 4)
        XCTAssertEqual(transformAnim.keyTimes?.map(\.doubleValue) ?? [], [0.0, 0.45, 0.78, 1.0])
        let opacityAnim = try XCTUnwrap(pill.layer.animation(forKey: "craft.change.opacity") as? CAKeyframeAnimation)
        XCTAssertEqual(opacityAnim.values?.count, 3)
        XCTAssertEqual(opacityAnim.keyTimes?.map(\.doubleValue) ?? [], [0.0, 0.45, 1.0])
        let cornerAnim = try XCTUnwrap(pill.layer.animation(forKey: "craft.change.cornerRadius") as? CAKeyframeAnimation)
        XCTAssertEqual((cornerAnim.values as? [NSNumber])?.map(\.doubleValue) ?? [], [8, 22, 14, 16])

        // Reduce Motion suppresses keyframe bounce animations.
        host.beginAnimatedChange([
            "duration": 0.45,
            "target": "anim-pill",
            "keyframes": [
                ["offset": 0.0, "scale": 0.7],
                ["offset": 0.5, "scale": 1.25],
                ["offset": 1.0, "scale": 1.0],
            ],
        ], reduceMotion: true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.transform"))
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.cornerRadius"))
        XCTAssertNil(pill.layer.animation(forKey: "craft.change.opacity"))
    }

    func testMultiStageKeyframesAnimateSvgStrokeDashoffset() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render(svgRingDocument(dashArray: [100], dashOffset: 100))
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let svg = try XCTUnwrap(find("progress-ring", in: host.view) as? CraftNativeSvgView)

        host.beginAnimatedChange([
            "duration": 0.4,
            "curve": "linear",
            "target": "progress-ring",
            "keyframes": [
                ["offset": 0.0, "strokeDashoffset": 100],
                ["offset": 0.5, "strokeDashoffset": 20],
                ["offset": 1.0, "strokeDashoffset": 0],
            ],
        ], reduceMotion: false)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        XCTAssertTrue(svg.layer.animation(forKey: "craft.change.craftStrokeProgress") is CABasicAnimation)
        XCTAssertEqual(svg.transitionKeyframeDashoffsets ?? [], [100, 20, 0])
        svg.transitionProgressOverride = 0.5
        XCTAssertEqual(svg.effectiveStrokeDashoffset(for: "ring", target: 0), 20, accuracy: 0.01)
        svg.transitionProgressOverride = 0.75
        XCTAssertEqual(svg.effectiveStrokeDashoffset(for: "ring", target: 0), 10, accuracy: 0.01)
        svg.transitionProgressOverride = nil
    }
}

/// Real UIKit verification of `transformOrigin` (`CALayer.anchorPoint` with
/// frame/position compensation across layout passes) and 3D `perspective`
/// (`CATransform3D.m34 = -1 / perspective`) (#665).
final class NativeTransformOriginAndPerspectiveUnitTests: XCTestCase {
    private func find(_ testID: String, in root: UIView) -> UIView? {
        if root.accessibilityIdentifier == testID { return root }
        for child in root.subviews { if let found = find(testID, in: child) { return found } }
        return nil
    }

    private func positionedBox(width: CGFloat = 100, height: CGFloat = 40, extra: [String: Any]) -> [String: Any] {
        var boxStyle: [String: Any] = [
            "position": "absolute",
            "left": 20,
            "top": 30,
            "width": width,
            "height": height,
            "backgroundColor": "#111827",
        ]
        for (k, v) in extra { boxStyle[k] = v }
        return [
            "id": "root",
            "type": "View",
            "style": ["width": 320, "height": 240, "backgroundColor": "#ffffff"],
            "children": [
                ["id": "menu", "type": "View", "props": ["testID": "origin-box"], "style": boxStyle],
            ],
        ]
    }

    private func assertFrame(_ actual: CGRect, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(actual.minX, x, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.minY, y, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.width, width, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(actual.height, height, accuracy: 0.01, file: file, line: line)
    }

    func testTransformOriginKeywordsPercentagesAndPointsPreserveLayoutFrame() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        // Origin-aware menu anchored at top-right, scaled 0.5x around (120, 30).
        host.render(positionedBox(extra: [
            "transformOrigin": "top right",
            "transform": [["scale": 0.5]],
        ]))
        host.view.layoutIfNeeded()
        let box = try XCTUnwrap(find("origin-box", in: host.view))
        XCTAssertEqual(box.layer.anchorPoint.x, 1.0, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 0.0, accuracy: 0.001)
        XCTAssertEqual(box.bounds.size.width, 100, accuracy: 0.5)
        XCTAssertEqual(box.bounds.size.height, 40, accuracy: 0.5)
        XCTAssertEqual(box.layer.position.x, 120, accuracy: 0.5)
        XCTAssertEqual(box.layer.position.y, 30, accuracy: 0.5)
        // Visual scaled frame stays pinned to top-right (120, 30): [70..120, 30..50].
        assertFrame(box.frame, x: 70, y: 30, width: 50, height: 20)

        // Changing transformOrigin on the retained view preserves its untransformed frame.
        host.render(positionedBox(extra: ["transformOrigin": "25% 75%"]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.anchorPoint.x, 0.25, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 0.75, accuracy: 0.001)
        assertFrame(box.frame, x: 20, y: 30, width: 100, height: 40)

        // Point offsets resolve against current bounds and update when resized.
        host.render(positionedBox(width: 100, height: 40, extra: ["transformOrigin": "20px 10px"]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.anchorPoint.x, 0.2, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 0.25, accuracy: 0.001)
        assertFrame(box.frame, x: 20, y: 30, width: 100, height: 40)

        host.render(positionedBox(width: 200, height: 40, extra: ["transformOrigin": "20px 10px"]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.anchorPoint.x, 0.1, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 0.25, accuracy: 0.001)
        assertFrame(box.frame, x: 20, y: 30, width: 200, height: 40)

        // Tuple and single-keyword forms, plus removing transformOrigin restores center.
        host.render(positionedBox(width: 200, height: 40, extra: ["transformOrigin": [40, "bottom"]]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.anchorPoint.x, 0.2, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 1.0, accuracy: 0.001)
        assertFrame(box.frame, x: 20, y: 30, width: 200, height: 40)

        host.render(positionedBox(width: 200, height: 40, extra: ["transformOrigin": "NaN% Infinitypx"]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.anchorPoint.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(box.layer.anchorPoint.y, 0.5, accuracy: 0.001)
        assertFrame(box.frame, x: 20, y: 30, width: 200, height: 40)
    }

    func testPerspectiveSetsM34On3DRotationsAndRejectsInvalidValues() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        // Top-level perspective + rotateY applies real foreshortening (non-zero m34 and m14).
        host.render(positionedBox(extra: [
            "perspective": 800,
            "transform": [["rotateY": "30deg"]],
        ]))
        host.view.layoutIfNeeded()
        let box = try XCTUnwrap(find("origin-box", in: host.view))
        let cos30 = cos(CGFloat.pi / 6)
        XCTAssertEqual(box.layer.transform.m34, cos30 * (-1.0 / 800.0), accuracy: 0.0001)
        XCTAssertGreaterThan(abs(box.layer.transform.m14), 0.0001, "3D Y-rotation with perspective must foreshorten X")

        // Inline `{ perspective }` transform entry overrides top-level perspective.
        host.render(positionedBox(extra: [
            "perspective": 800,
            "transform": [["perspective": 500], ["rotateY": "30deg"]],
        ]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.transform.m34, cos30 * (-1.0 / 500.0), accuracy: 0.0001)

        // Non-positive or non-finite perspective is ignored (orthographic fallback).
        host.render(positionedBox(extra: [
            "perspective": -200,
            "transform": [["rotateY": "30deg"]],
        ]))
        host.view.layoutIfNeeded()
        XCTAssertEqual(box.layer.transform.m34, 0, accuracy: 0.00001)
        XCTAssertEqual(box.layer.transform.m14, 0, accuracy: 0.00001)

        // Changing transformOrigin alone during craft.animation.next() does not spuriously animate position.
        if !UIAccessibility.isReduceMotionEnabled {
            host.render(positionedBox(extra: ["transformOrigin": "center"]))
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            host.beginAnimatedChange(["duration": 0.35, "curve": "spring"])
            host.render(positionedBox(extra: ["transformOrigin": "top right", "transform": [["scale": 0.85]]]))
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertNil(box.layer.animation(forKey: "craft.change.position"), "anchor compensation without frame movement must not animate position")
            XCTAssertNotNil(box.layer.animation(forKey: "craft.change.transform"))
        }
    }
}

/// Real UIKit verification of directional gradient skeleton shimmer
/// (`pulse="shimmer"` / `shimmer: true`, Reduce Motion & visibility gating)
/// and UI-thread hold-to-confirm press progress (`holdProgress`) (#667).
final class NativePolishControlsUnitTests: XCTestCase {
    private func find(_ testID: String, in root: UIView) -> UIView? {
        if root.accessibilityIdentifier == testID { return root }
        for child in root.subviews { if let found = find(testID, in: child) { return found } }
        return nil
    }

    func testGradientShimmerSweepsClipsToRadiusAndHonorsReduceMotionAndVisibility() throws {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        func skeletonDoc(props: [String: Any]) -> [String: Any] {
            var p = props
            p["testID"] = "skeleton-bar"
            return [
                "id": "root",
                "type": "View",
                "style": ["width": 320, "height": 240, "backgroundColor": "#ffffff"],
                "children": [
                    ["id": "bar", "type": "View", "props": p, "style": ["width": 200, "height": 24, "borderRadius": 12, "backgroundColor": "#e5e7eb"]],
                ],
            ]
        }

        host.render(skeletonDoc(props: ["pulse": "shimmer"]))
        host.view.layoutIfNeeded()
        let bar = try XCTUnwrap(find("skeleton-bar", in: host.view))
        let shimmer = try XCTUnwrap(bar.layer.sublayers?.first(where: { $0 is CraftNativeShimmerLayer }) as? CraftNativeShimmerLayer)
        XCTAssertEqual(shimmer.cornerRadius, 12, accuracy: 0.5)
        XCTAssertEqual(shimmer.frame.width, 200, accuracy: 0.5)
        XCTAssertNotNil(shimmer.animation(forKey: "craft.shimmer"), "shimmer gradient should run a locations sweep animation")
        XCTAssertNil(bar.layer.animation(forKey: "craft.pulse"), "shimmer mode must not stack flat opacity pulse")

        // Reduce Motion tears down the shimmer layer cleanly (#632 / #667).
        host.refreshPulseAnimations(reduceMotion: true)
        XCTAssertNil(bar.layer.sublayers?.first(where: { $0 is CraftNativeShimmerLayer }), "Reduce Motion must remove the shimmer overlay")

        // Restoring motion via `shimmer: true` mounts the sweep layer again.
        host.render(skeletonDoc(props: ["shimmer": true]))
        host.view.layoutIfNeeded()
        XCTAssertNotNil(bar.layer.sublayers?.first(where: { $0 is CraftNativeShimmerLayer }))

        // Removing shimmer removes the overlay cleanly.
        host.render(skeletonDoc(props: [:]))
        host.view.layoutIfNeeded()
        XCTAssertNil(bar.layer.sublayers?.first(where: { $0 is CraftNativeShimmerLayer }))
    }

    func testHoldToConfirmDrivesProgressRollsBackOnCancelOrOutOfBoundsAndConfirmsAtThreshold() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        host.render([
            "id": "root",
            "type": "View",
            "style": ["width": 320, "height": 240, "backgroundColor": "#ffffff"],
            "children": [
                [
                    "id": "hold-btn",
                    "type": "Pressable",
                    "props": [
                        "testID": "hold-btn",
                        "holdProgress": "linear",
                        "holdDuration": 400,
                        "holdProgressColor": "#22c55e",
                        "holdHaptic": false,
                    ],
                    "events": [
                        "onHoldComplete": "confirmed",
                        "onHoldCancel": "cancelled",
                    ],
                    "style": ["width": 160, "height": 48, "borderRadius": 12, "backgroundColor": "#111827"],
                ],
                [
                    "id": "solid-toggle",
                    "type": "Switch",
                    "props": ["testID": "solid-toggle", "solid": true, "value": true],
                ],
            ],
        ])
        host.view.layoutIfNeeded()

        // Cross-platform `solid: true` selects CraftNativeSolidSwitch on iOS too.
        let toggle = try XCTUnwrap(find("solid-toggle", in: host.view))
        XCTAssertTrue(toggle is CraftNativeSolidSwitch, "solid: true must opt into CraftNativeSolidSwitch")

        let button = try XCTUnwrap(find("hold-btn", in: host.view))
        let controller = try XCTUnwrap(host.holdConfirmController(for: button))
        XCTAssertEqual(controller.duration, 0.4, accuracy: 0.001)

        // Advancing halfway updates progress smoothly; dragging outside touch slop rolls back.
        controller.beginHold(at: CGPoint(x: 80, y: 24), now: 10.0)
        controller.step(now: 10.2)
        XCTAssertEqual(controller.progress, 0.5, accuracy: 0.05)
        XCTAssertNotNil(button.layer.sublayers?.first(where: { $0 is CraftNativeHoldProgressLayer }))

        controller.moveHold(to: CGPoint(x: 80, y: 80), now: 10.25)
        controller.step(now: 10.50)
        XCTAssertEqual(controller.progress, 0.0, accuracy: 0.001, "dragging outside 16pt touch slop must roll back progress to 0")
        XCTAssertNil(button.layer.sublayers?.first(where: { $0 is CraftNativeHoldProgressLayer }))

        // Holding to full threshold completes cleanly and releases back to 0.
        controller.beginHold(at: CGPoint(x: 80, y: 24), now: 20.0)
        controller.step(now: 20.42)
        XCTAssertEqual(controller.progress, 1.0, accuracy: 0.001)
        controller.endHold(now: 20.45)
        controller.step(now: 20.70)
        XCTAssertEqual(controller.progress, 0.0, accuracy: 0.001)
    }
}

/// Real UIKit simulator verification for continuous `onPan` and hover/pointer move tracking (#666).
@MainActor
final class NativePanAndPointerUnitTests: XCTestCase {
    private func find(_ testID: String, in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == testID { return view }
        for child in view.subviews {
            if let hit = find(testID, in: child) { return hit }
        }
        return nil
    }

    func testPanGestureEmitsTranslationVelocityCoordinatesAndCoexistsWithScrollAndRowSwipe() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        func doc(panEnabled: Bool = true, panAxis: String = "horizontal", withSwipe: Bool = true) -> [String: Any] {
            var cardEvents: [String: String] = ["onPan": "pan-card"]
            if withSwipe { cardEvents["onSwipe"] = "swipe-card" }
            return [
                "id": "root",
                "type": "ScrollView",
                "props": ["testID": "scroller"],
                "style": ["width": 320, "height": 480, "backgroundColor": "#ffffff"],
                "children": [
                    [
                        "id": "pan-card",
                        "type": "Pressable",
                        "props": [
                            "testID": "pan-card",
                            "panEnabled": panEnabled,
                            "panAxis": panAxis,
                        ],
                        "events": cardEvents,
                        "style": ["width": 200, "height": 100, "backgroundColor": "#111827"],
                    ],
                    [
                        "id": "spacer",
                        "type": "View",
                        "style": ["width": 200, "height": 800],
                    ],
                ],
            ]
        }

        host.render(doc())
        host.view.layoutIfNeeded()

        let scroller = try XCTUnwrap(find("scroller", in: host.view) as? UIScrollView)
        let card = try XCTUnwrap(find("pan-card", in: host.view))
        let pan = try XCTUnwrap(host.panGesture(for: card))
        XCTAssertEqual(pan.axis, .horizontal)
        XCTAssertTrue(pan.acceptsHorizontal)
        XCTAssertTrue(pan.acceptsMotion(CGPoint(x: 40, y: 5)))
        XCTAssertFalse(pan.acceptsMotion(CGPoint(x: 5, y: 40)))

        // ScrollView and row-swipe coexistence (#666).
        XCTAssertFalse(craftScrollGesture(scroller.panGestureRecognizer, runsWith: pan),
                       "ScrollView pan must not run simultaneously with CraftNativePanGesture")
        XCTAssertTrue(pan.gestureRecognizer(pan, shouldBeRequiredToFailBy: scroller.panGestureRecognizer),
                      "Horizontal pan inside vertical ScrollView must take priority on horizontal drags")
        let rowSwipe = try XCTUnwrap(card.gestureRecognizers?.first(where: { $0 is CraftNativeRowSwipe }))
        XCTAssertTrue(pan.gestureRecognizer(pan, shouldRequireFailureOf: rowSwipe),
                      "Row swipe must retain precedence when authored alongside onPan")

        // Emit continuous phases and verify translation, velocity, local + normalized coordinates.
        var captured: [[String: Any]] = []
        pan.onEvent = { captured.append($0) }
        pan.emit(state: .began, translation: CGPoint(x: 10, y: 2), velocity: CGPoint(x: 120, y: 10), location: CGPoint(x: 50, y: 25))
        pan.emit(state: .changed, translation: CGPoint(x: 60, y: -4), velocity: CGPoint(x: 480, y: -20), location: CGPoint(x: 150, y: 75))
        pan.emit(state: .ended, translation: CGPoint(x: 80, y: -6), velocity: CGPoint(x: 320, y: 0), location: CGPoint(x: 240, y: -10))

        XCTAssertEqual(captured.count, 3)
        XCTAssertEqual(captured[0]["state"] as? String, "began")
        XCTAssertEqual(captured[1]["state"] as? String, "changed")
        XCTAssertEqual(captured[2]["state"] as? String, "ended")
        XCTAssertEqual(captured[1]["translationX"] as? Double ?? 0, 60, accuracy: 0.01)
        XCTAssertEqual(captured[1]["velocityX"] as? Double ?? 0, 480, accuracy: 0.01)
        XCTAssertEqual(captured[1]["normalizedX"] as? Double ?? -1, 0.75, accuracy: 0.01)
        XCTAssertEqual(captured[1]["normalizedY"] as? Double ?? -1, 0.75, accuracy: 0.01)
        // Out-of-bounds locations clamp normalized coordinates safely to [0, 1].
        XCTAssertEqual(captured[2]["normalizedX"] as? Double ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(captured[2]["normalizedY"] as? Double ?? -1, 0.0, accuracy: 0.001)

        // Disabling `panEnabled` detaches the recognizer cleanly.
        host.render(doc(panEnabled: false))
        host.view.layoutIfNeeded()
        XCTAssertNil(host.panGesture(for: card))
    }

    func testHoverAndPointerMoveEmitLocalAndNormalizedCoordinates() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        let host = CraftNativeScreenController(config: CraftConfig())
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.rootViewController = nil; window.isHidden = true }

        func doc(withEvents: Bool) -> [String: Any] {
            [
                "id": "root",
                "type": "View",
                "style": ["width": 320, "height": 240, "backgroundColor": "#ffffff"],
                "children": [[
                    "id": "magnetic-btn",
                    "type": "Pressable",
                    "props": ["testID": "magnetic-btn"],
                    "events": withEvents ? [
                        "onHoverChange": "hover-change",
                        "onHoverMove": "hover-move",
                        "onPointerMove": "pointer-move",
                        "onPress": "pressed",
                    ] : [:],
                    "style": ["width": 200, "height": 80, "backgroundColor": "#1d4ed8"],
                ]],
            ]
        }

        host.render(doc(withEvents: true))
        host.view.layoutIfNeeded()

        let button = try XCTUnwrap(find("magnetic-btn", in: host.view))
        let hover = try XCTUnwrap(host.hoverController(for: button))
        let pointer = try XCTUnwrap(host.pointerMoveGesture(for: button))
        XCTAssertTrue(button.gestureRecognizers?.contains(hover.recognizer) == true)
        XCTAssertTrue(button.gestureRecognizers?.contains(pointer) == true)

        // Hover controller emits entered/changed/ended with local & normalized coordinates.
        var hoverChanges: [[String: Any]] = []
        var hoverMoves: [[String: Any]] = []
        hover.onHoverChange = { hoverChanges.append($0) }
        hover.onHoverMove = { hoverMoves.append($0) }
        hover.handle(state: .began, location: CGPoint(x: 50, y: 20))
        hover.handle(state: .changed, location: CGPoint(x: 150, y: 60))
        hover.handle(state: .ended, location: CGPoint(x: 200, y: 80))

        XCTAssertEqual(hoverChanges.count, 2)
        XCTAssertEqual(hoverChanges[0]["hovered"] as? Bool, true)
        XCTAssertEqual(hoverChanges[0]["normalizedX"] as? Double ?? -1, 0.25, accuracy: 0.01)
        XCTAssertEqual(hoverChanges[1]["hovered"] as? Bool, false)
        XCTAssertEqual(hoverMoves.count, 3)
        XCTAssertEqual(hoverMoves[1]["state"] as? String, "changed")
        XCTAssertEqual(hoverMoves[1]["x"] as? Double ?? -1, 150, accuracy: 0.01)
        XCTAssertEqual(hoverMoves[1]["y"] as? Double ?? -1, 60, accuracy: 0.01)
        XCTAssertEqual(hoverMoves[1]["normalizedX"] as? Double ?? -1, 0.75, accuracy: 0.01)
        XCTAssertEqual(hoverMoves[1]["normalizedY"] as? Double ?? -1, 0.75, accuracy: 0.01)
        XCTAssertEqual(hoverMoves[1]["pointerType"] as? String, "mouse")

        // Pointer move gesture coexists simultaneously with tap and reports touch coordinates.
        let tap = try XCTUnwrap(button.gestureRecognizers?.first(where: { $0 is UITapGestureRecognizer }))
        XCTAssertTrue(pointer.gestureRecognizer(pointer, shouldRecognizeSimultaneouslyWith: tap))
        var pointerEvents: [[String: Any]] = []
        pointer.onPointerMove = { pointerEvents.append($0) }
        pointer.track(state: .began, location: CGPoint(x: 100, y: 40), pointerType: "touch")
        pointer.track(state: .changed, location: CGPoint(x: 140, y: 20), pointerType: "touch")
        pointer.track(state: .ended, location: CGPoint(x: 140, y: 20), pointerType: "touch")
        XCTAssertEqual(pointerEvents.count, 3)
        XCTAssertEqual(pointerEvents[0]["normalizedX"] as? Double ?? -1, 0.5, accuracy: 0.01)
        XCTAssertEqual(pointerEvents[0]["normalizedY"] as? Double ?? -1, 0.5, accuracy: 0.01)
        XCTAssertEqual(pointerEvents[1]["pointerType"] as? String, "touch")

        // Removing handlers detaches hover and pointer-move recognizers cleanly.
        host.render(doc(withEvents: false))
        host.view.layoutIfNeeded()
        XCTAssertNil(host.hoverController(for: button))
        XCTAssertNil(host.pointerMoveGesture(for: button))
    }
}

/// Tells a test when a refresh control is asked to end, before UIKit acts on
/// it: `endRefreshing` is exchanged for the life of one observer.
enum RefreshEndProbe {
    fileprivate static var observer: ((UIRefreshControl) -> Void)?

    static func observe(_ next: ((UIRefreshControl) -> Void)?) {
        if (observer == nil) != (next == nil),
           let original = class_getInstanceMethod(UIRefreshControl.self, #selector(UIRefreshControl.endRefreshing)),
           let probed = class_getInstanceMethod(UIRefreshControl.self, #selector(UIRefreshControl.craftProbedEndRefreshing)) {
            method_exchangeImplementations(original, probed)
        }
        observer = next
    }
}

private extension UIRefreshControl {
    @objc func craftProbedEndRefreshing() {
        RefreshEndProbe.observer?(self)
        // Exchanged: this is UIKit's own endRefreshing.
        craftProbedEndRefreshing()
    }
}
