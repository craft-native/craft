import Foundation
#if CRAFT_PERMISSION_CAMERA
import AVFoundation
#if CRAFT_FEATURE_ML
import Vision
#endif
#endif
#if CRAFT_PERMISSION_MOTION
import CoreMotion
#endif
#if CRAFT_FEATURE_AUTH
import AuthenticationServices
#endif
#if CRAFT_PERMISSION_BIOMETRIC
import LocalAuthentication
#endif
#if CRAFT_FEATURE_WALLET
import PassKit
#endif
#if CRAFT_FEATURE_DATABASE
import Darwin
import SQLite3
#endif
import Security
import UIKit
import UserNotifications

let craftNativeCapabilityProtocolVersion = 1
/// URLSession's own request timeout, matching the bridge's 30-second deadline.
let craftNativeFetchTimeoutSeconds: TimeInterval = 30
/// A response body larger than this rejects with RESPONSE_TOO_LARGE rather
/// than being copied into JavaScriptCore as one string.
let craftNativeFetchMaxResponseBytes = 8 * 1024 * 1024
/// A FormData upload's limit with no bytes moving either way: a large clip
/// keeps sending, but the server may take a while to answer once it has it.
let craftNativeUploadIdleTimeoutSeconds: TimeInterval = 600
/// A FormData upload's limit for the whole transfer. A 120 MB clip over a
/// weak uplink takes far longer than ten minutes, which used to fail it.
let craftNativeUploadResourceTimeoutSeconds: TimeInterval = 6 * 60 * 60

/// Background time for one upload: a lock or an app switch mid-transfer gets
/// the grace iOS gives (about 30 seconds) instead of suspending at once. It
/// ends once, when the transfer settles or when iOS takes the time back. In
/// that case the upload is cancelled and `expired` says why, so the screen
/// hears BACKGROUND_EXPIRED rather than a vague network error later.
final class CraftUploadBackgroundTime {
    static var begin: (String, @escaping () -> Void) -> UIBackgroundTaskIdentifier = { name, expired in
        UIApplication.shared.beginBackgroundTask(withName: name, expirationHandler: expired)
    }
    static var end: (UIBackgroundTaskIdentifier) -> Void = { UIApplication.shared.endBackgroundTask($0) }

    private let lock = NSLock()
    private var identifier = UIBackgroundTaskIdentifier.invalid
    private var finished = false
    private var expiredBeforeSettling = false
    private var onExpire: (() -> Void)?

    init(name: String) {
        let identifier = Self.begin(name) { [weak self] in self?.expire() }
        lock.lock()
        let alreadyFinished = finished
        self.identifier = alreadyFinished ? .invalid : identifier
        lock.unlock()
        if alreadyFinished, identifier != .invalid { Self.end(identifier) }
    }

    /// Whether iOS took the time back before the upload settled.
    var expired: Bool {
        lock.lock()
        defer { lock.unlock() }
        return expiredBeforeSettling
    }

    /// The upload to cancel if the time runs out; cancelled at once if it
    /// already has.
    func watch(_ task: URLSessionTask) {
        watch { task.cancel() }
    }

    /// What to stop if the time runs out (#595: a video export); run at once
    /// if it already has.
    func watch(_ stop: @escaping () -> Void) {
        lock.lock()
        let stopNow = expiredBeforeSettling
        onExpire = stopNow ? nil : stop
        lock.unlock()
        if stopNow { stop() }
    }

    func finish() {
        lock.lock()
        let identifier = self.identifier
        self.identifier = .invalid
        finished = true
        onExpire = nil
        lock.unlock()
        if identifier != .invalid { Self.end(identifier) }
    }

    private func expire() {
        lock.lock()
        guard !finished else { return lock.unlock() }
        expiredBeforeSettling = true
        let stop = onExpire
        lock.unlock()
        finish()
        stop?()
    }
}

struct CraftNativeActionError: Error {
    let code: String
    let message: String
}

/// fetch's `credentials: 'omit'`: the request carries no cookie from the
/// app's store and keeps none the response sets. A bearer-token client wants
/// this: a sign-in's cookies would otherwise ride along with every request
/// after it, and a server that checks cookie-bearing writes for CSRF refuses
/// them. The macOS host does the same.
func craftApplyFetchCredentials(_ credentials: Any?, to request: inout URLRequest) {
    if credentials as? String == "omit" { request.httpShouldHandleCookies = false }
}

/// Incremental bounded data/download delegate for native `fetch`, `upload`, `files.download`,
/// and `Wallet.add`. Cancels oversized responses before OOMing or filling disk, enforces max
/// redirects, blocks non-HTTP or HTTPS->HTTP downgrades, and strips Authorization/Cookie headers
/// cross-origin.
private final class CraftNativeFetchDelegate: NSObject, URLSessionDataDelegate, URLSessionDownloadDelegate {
    private final class TaskState {
        let maxBytes: Int
        var buffer = Data()
        var response: URLResponse?
        var tooLarge = false
        var redirectBlocked = false
        var tooManyRedirects = false
        let completion: (Data?, URLResponse?, Error?, Bool, Bool, Bool) -> Void

        init(maxBytes: Int, completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool, Bool) -> Void) {
            self.maxBytes = maxBytes
            self.completion = completion
        }
    }

    private final class DownloadState {
        let maxBytes: Int64
        let name: String?
        var tooLarge = false
        var redirectBlocked = false
        var tooManyRedirects = false
        var result: Result<Any, CraftNativeActionError>?
        let completion: (Result<Any, CraftNativeActionError>?, URLResponse?, Error?, Bool, Bool, Bool) -> Void

        init(
            maxBytes: Int64,
            name: String?,
            completion: @escaping (Result<Any, CraftNativeActionError>?, URLResponse?, Error?, Bool, Bool, Bool) -> Void
        ) {
            self.maxBytes = maxBytes
            self.name = name
            self.completion = completion
        }
    }

    private static let maxRedirects = 5
    private let lock = NSLock()
    private var states = [Int: TaskState]()
    private var downloadStates = [Int: DownloadState]()
    private var redirectCounts = [Int: Int]()

    func register(
        task: URLSessionTask,
        maxBytes: Int = craftNativeFetchMaxResponseBytes,
        completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool, Bool) -> Void
    ) {
        lock.lock()
        states[task.taskIdentifier] = TaskState(maxBytes: maxBytes, completion: completion)
        lock.unlock()
    }

    func unregister(task: URLSessionTask) {
        lock.lock()
        states.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
    }

    func registerDownload(
        task: URLSessionDownloadTask,
        maxBytes: Int64,
        name: String?,
        completion: @escaping (Result<Any, CraftNativeActionError>?, URLResponse?, Error?, Bool, Bool, Bool) -> Void
    ) {
        lock.lock()
        downloadStates[task.taskIdentifier] = DownloadState(maxBytes: maxBytes, name: name, completion: completion)
        lock.unlock()
    }

    func unregisterDownload(task: URLSessionDownloadTask) {
        lock.lock()
        downloadStates.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
    }

    private static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b,
              let schemeA = a.scheme?.lowercased(), let schemeB = b.scheme?.lowercased(),
              let hostA = a.host?.lowercased(), let hostB = b.host?.lowercased() else { return false }
        let portA = a.port ?? (schemeA == "https" ? 443 : 80)
        let portB = b.port ?? (schemeB == "https" ? 443 : 80)
        return schemeA == schemeB && hostA == hostB && portA == portB
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        lock.lock()
        let count = (redirectCounts[task.taskIdentifier] ?? 0) + 1
        redirectCounts[task.taskIdentifier] = count
        let state = states[task.taskIdentifier]
        let downloadState = downloadStates[task.taskIdentifier]
        lock.unlock()

        if count > Self.maxRedirects {
            state?.tooManyRedirects = true
            downloadState?.tooManyRedirects = true
            task.cancel()
            completionHandler(nil)
            return
        }

        guard let targetURL = request.url,
              let targetScheme = targetURL.scheme?.lowercased(),
              (targetScheme == "http" || targetScheme == "https"),
              targetURL.host?.isEmpty == false else {
            state?.redirectBlocked = true
            downloadState?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }

        let sourceURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
        if sourceURL?.scheme?.lowercased() == "https", targetScheme == "http" {
            state?.redirectBlocked = true
            downloadState?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }

        var forwarded = request
        // `credentials: 'omit'` holds for the whole fetch, wherever it is sent on to.
        if task.originalRequest?.httpShouldHandleCookies == false { forwarded.httpShouldHandleCookies = false }
        if !Self.sameOrigin(sourceURL, targetURL), let fields = forwarded.allHTTPHeaderFields {
            for key in fields.keys {
                let lower = key.lowercased()
                if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization" {
                    forwarded.setValue(nil, forHTTPHeaderField: key)
                }
            }
        }
        completionHandler(forwarded)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        lock.lock()
        let state = downloadStates[downloadTask.taskIdentifier]
        lock.unlock()
        guard let state else { return }
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            return
        }
        if totalBytesWritten > state.maxBytes || (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite > state.maxBytes) {
            state.tooLarge = true
            downloadTask.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        lock.lock()
        let state = downloadStates[downloadTask.taskIdentifier]
        lock.unlock()
        guard let state else { return }
        guard let http = downloadTask.response as? HTTPURLResponse else {
            state.result = .failure(CraftNativeActionError(code: "NETWORK_ERROR", message: "files.download received a response that is not HTTP"))
            return
        }
        guard (200..<300).contains(http.statusCode) else {
            state.result = .success(CraftNativeFiles.refusedDownload(at: location, response: http))
            return
        }
        let maxBytes = state.maxBytes
        if CraftNativeFiles.downloadExceedsLimit(at: location, response: http, maxBytes: maxBytes) {
            state.tooLarge = true
            return
        }
        state.result = CraftNativeFiles.keepDownload(at: location, response: http, name: state.name, maxBytes: maxBytes)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        lock.lock()
        let state = states[dataTask.taskIdentifier]
        lock.unlock()
        guard let state else {
            completionHandler(.allow)
            return
        }
        state.response = response
        if response.expectedContentLength > Int64(state.maxBytes) {
            state.tooLarge = true
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        let state = states[dataTask.taskIdentifier]
        lock.unlock()
        guard let state else { return }
        if state.buffer.count + data.count > state.maxBytes {
            state.tooLarge = true
            dataTask.cancel()
            return
        }
        state.buffer.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        CraftNativeFetchDiagnostics.shared.recordTaskMetrics(task: task, metrics: metrics)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let state = states.removeValue(forKey: task.taskIdentifier)
        let downloadState = downloadStates.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        if let state {
            state.completion(state.buffer, state.response ?? task.response, error, state.tooLarge, state.redirectBlocked, state.tooManyRedirects)
            return
        }
        if let downloadState {
            downloadState.completion(downloadState.result, task.response, error, downloadState.tooLarge, downloadState.redirectBlocked, downloadState.tooManyRedirects)
        }
    }
}

/// The stage an iOS native `Network.fetch` had reached when a timeout fired
/// (#613): before `DispatchQueue.main` received `API_REQUEST`, after main
/// handed off to Swift, while `URLSession` was running, after `URLSession`
/// finished waiting for main to package the reply, or after main queued the
/// reply onto `CraftNativeScriptThread` waiting for JavaScript delivery.
enum CraftNativeFetchStage: String, Equatable {
    case queuedForMain = "queued_for_main"
    case dispatchedToSwift = "dispatched_to_swift"
    case startingURLSession = "starting_url_session"
    case waitingForURLSession = "waiting_for_url_session"
    case urlSessionCompleted = "url_session_completed"
    case replyQueuedForJavaScript = "reply_queued_for_js"
    case deliveredToJavaScript = "delivered_to_js"
}

struct CraftNativeFetchTimeoutRecord: Equatable {
    let requestToken: String
    let requestId: String
    let route: String
    let method: String
    let url: String
    let path: String
    let scriptThread: String
    let stage: CraftNativeFetchStage
    let trigger: String
    let elapsedMs: Double
    let mainQueueDelayMs: Double?
    let workerDelayMs: Double?
    let urlSessionDurationMs: Double?
    let mainReplyDelayMs: Double?
    let scriptDeliveryDelayMs: Double?
    let taskState: String?
    let bytesSent: Int64
    let bytesReceived: Int64
    let httpStatus: Int?
    let responseBytes: Int?
    let urlErrorCode: Int?
    let replyType: String?
    var transportPhase: String?

    var summary: String {
        var parts = [
            "stage=\(stage.rawValue)",
            "trigger=\(trigger)",
            "thread=\(scriptThread)",
            "method=\(method)",
            "url=\(url)",
            String(format: "elapsed=%.1fms", elapsedMs),
        ]
        if let mainQueueDelayMs { parts.append(String(format: "mainDelay=%.1fms", mainQueueDelayMs)) }
        if let workerDelayMs { parts.append(String(format: "workerDelay=%.1fms", workerDelayMs)) }
        if let urlSessionDurationMs { parts.append(String(format: "urlSession=%.1fms", urlSessionDurationMs)) }
        if let mainReplyDelayMs { parts.append(String(format: "mainReplyDelay=%.1fms", mainReplyDelayMs)) }
        if let scriptDeliveryDelayMs { parts.append(String(format: "scriptDelay=%.1fms", scriptDeliveryDelayMs)) }
        if let taskState { parts.append("task=\(taskState)") }
        if let transportPhase { parts.append("transport=\(transportPhase)") }
        if bytesSent > 0 || stage == .waitingForURLSession { parts.append("sent=\(bytesSent)B") }
        if bytesReceived > 0 || stage == .waitingForURLSession { parts.append("received=\(bytesReceived)B") }
        if let httpStatus { parts.append("status=\(httpStatus)") }
        if let responseBytes { parts.append("responseBytes=\(responseBytes)B") }
        if let urlErrorCode { parts.append("urlError=\(urlErrorCode)") }
        if let replyType { parts.append("reply=\(replyType)") }
        return parts.joined(separator: " ")
    }
}

/// Retains in-flight stage transitions and a bounded ring buffer of timed-out
/// `Network.fetch` diagnostics (#613). Query strings, userinfo and headers are
/// never stored so logs and frame-pacing traces stay safe on signed builds.
final class CraftNativeFetchDiagnostics {
    static let shared = CraftNativeFetchDiagnostics()
    static let maxRetainedTimeouts = 32

    private final class Entry {
        let requestToken: String
        let requestId: String
        var route: String
        var method: String
        var url: String
        var path: String
        var scriptThread: String
        var stage: CraftNativeFetchStage
        let startedAt: CFTimeInterval
        var queuedForMainAt: CFTimeInterval?
        var dispatchedAt: CFTimeInterval?
        var workerStartedAt: CFTimeInterval?
        var urlSessionStartedAt: CFTimeInterval?
        var urlSessionCompletedAt: CFTimeInterval?
        var replyQueuedAt: CFTimeInterval?
        weak var task: URLSessionTask?
        var taskID: ObjectIdentifier?
        var transportPhase: String?
        var httpStatus: Int?
        var responseBytes: Int?
        var urlErrorCode: Int?
        var replyType: String?

        init(
            requestToken: String,
            requestId: String,
            route: String,
            method: String,
            url: String,
            path: String,
            scriptThread: String,
            stage: CraftNativeFetchStage,
            now: CFTimeInterval
        ) {
            self.requestToken = requestToken
            self.requestId = requestId
            self.route = route
            self.method = method
            self.url = url
            self.path = path
            self.scriptThread = scriptThread
            self.stage = stage
            self.startedAt = now
        }
    }

    private let lock = NSLock()
    private var active: [String: Entry] = [:]
    private var activeTaskTokens: [ObjectIdentifier: String] = [:]
    private var timedOutTaskTokens: [ObjectIdentifier: String] = [:]
    private var retainedTaskIDs: [String: ObjectIdentifier] = [:]
    private var retained: [CraftNativeFetchTimeoutRecord] = []

    static func redactURL(_ rawURL: String) -> (url: String, path: String) {
        guard let components = URLComponents(string: rawURL),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty else {
            return ("<invalid>", "")
        }
        var clean = URLComponents()
        clean.scheme = scheme
        clean.host = host
        clean.port = components.port
        let path = components.path.isEmpty ? "/" : components.path
        clean.path = path
        return (clean.string ?? path, path)
    }

    private static func extractMethodAndURL(from args: [Any]) -> (method: String, url: String, path: String) {
        let options = args.first as? [String: Any]
        let method = ((options?["method"] as? String) ?? "GET").uppercased()
        let redacted = redactURL(options?["url"] as? String ?? "")
        return (method.isEmpty ? "GET" : method, redacted.url, redacted.path)
    }

    private static func requestId(from requestToken: String) -> String {
        requestToken.range(of: "/", options: .backwards).map { String(requestToken[$0.upperBound...]) } ?? requestToken
    }

    private static func describeTaskState(_ state: URLSessionTask.State) -> String {
        switch state {
        case .running: return "running"
        case .suspended: return "suspended"
        case .canceling: return "canceling"
        case .completed: return "completed"
        @unknown default: return "unknown"
        }
    }

    private static func describeMetricsPhase(_ metrics: URLSessionTaskMetrics) -> String? {
        guard let tx = metrics.transactionMetrics.last else { return nil }
        if tx.responseEndDate != nil { return "response_complete" }
        if tx.responseStartDate != nil { return "receiving_response" }
        if tx.requestEndDate != nil { return "waiting_for_response" }
        if tx.requestStartDate != nil { return "sending_request" }
        if tx.connectEndDate != nil { return "connected" }
        if tx.secureConnectionStartDate != nil { return "tls_handshake" }
        if tx.connectStartDate != nil { return "tcp_connect" }
        if tx.domainLookupEndDate != nil { return "dns_resolved" }
        if tx.domainLookupStartDate != nil { return "dns_lookup" }
        if tx.fetchStartDate != nil { return "fetch_started" }
        return "queued"
    }

    func recordQueuedForMain(
        requestToken: String,
        requestId: String,
        route: String,
        method: String,
        rawURL: String,
        isBackgroundScriptThread: Bool
    ) {
        let now = CACurrentMediaTime()
        let redacted = Self.redactURL(rawURL)
        let normalizedMethod = method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        lock.lock()
        let entry = Entry(
            requestToken: requestToken,
            requestId: requestId,
            route: route.isEmpty ? "screen" : route,
            method: normalizedMethod.isEmpty ? "GET" : normalizedMethod,
            url: redacted.url,
            path: redacted.path,
            scriptThread: isBackgroundScriptThread ? "background" : "main",
            stage: .queuedForMain,
            now: now
        )
        entry.queuedForMainAt = now
        active[requestToken] = entry
        lock.unlock()
    }

    func recordDispatchedToSwift(
        requestToken: String,
        route: String? = nil,
        args: [Any],
        isBackgroundScriptThread: Bool
    ) {
        let now = CACurrentMediaTime()
        let extracted = Self.extractMethodAndURL(from: args)
        lock.lock()
        if let entry = active[requestToken] {
            if let route, !route.isEmpty { entry.route = route }
            if entry.dispatchedAt == nil { entry.dispatchedAt = now }
            if entry.stage == .queuedForMain { entry.stage = .dispatchedToSwift }
        } else {
            let entry = Entry(
                requestToken: requestToken,
                requestId: Self.requestId(from: requestToken),
                route: (route?.isEmpty == false ? route! : "screen"),
                method: extracted.method,
                url: extracted.url,
                path: extracted.path,
                scriptThread: isBackgroundScriptThread ? "background" : "main",
                stage: .dispatchedToSwift,
                now: now
            )
            entry.dispatchedAt = now
            active[requestToken] = entry
        }
        lock.unlock()
    }

    func recordStartingURLSession(requestToken: String, args: [Any]) {
        let now = CACurrentMediaTime()
        let extracted = Self.extractMethodAndURL(from: args)
        lock.lock()
        if let entry = active[requestToken] {
            entry.workerStartedAt = now
            entry.method = extracted.method
            entry.url = extracted.url
            entry.path = extracted.path
            entry.stage = .startingURLSession
        }
        lock.unlock()
    }

    func recordWaitingForURLSession(requestToken: String, task: URLSessionTask) {
        let now = CACurrentMediaTime()
        let id = ObjectIdentifier(task)
        lock.lock()
        if let entry = active[requestToken] {
            entry.urlSessionStartedAt = now
            entry.task = task
            entry.taskID = id
            entry.stage = .waitingForURLSession
            activeTaskTokens[id] = requestToken
        }
        lock.unlock()
    }

    func recordTaskMetrics(task: URLSessionTask, metrics: URLSessionTaskMetrics) {
        guard let phase = Self.describeMetricsPhase(metrics) else { return }
        let id = ObjectIdentifier(task)
        lock.lock()
        if let token = activeTaskTokens[id], let entry = active[token] {
            entry.transportPhase = phase
        } else if let token = timedOutTaskTokens.removeValue(forKey: id),
                  let index = retained.lastIndex(where: { $0.requestToken == token }),
                  retained[index].transportPhase == nil {
            retained[index].transportPhase = phase
        }
        lock.unlock()
    }

    func recordURLSessionCompleted(
        requestToken: String,
        httpStatus: Int?,
        responseBytes: Int?,
        urlErrorCode: Int?,
        cancelled: Bool
    ) {
        let now = CACurrentMediaTime()
        lock.lock()
        guard let entry = active[requestToken] else {
            lock.unlock()
            return
        }
        if let taskID = entry.taskID { activeTaskTokens.removeValue(forKey: taskID) }
        if cancelled {
            active.removeValue(forKey: requestToken)
            lock.unlock()
            return
        }
        entry.urlSessionCompletedAt = now
        entry.httpStatus = httpStatus
        entry.responseBytes = responseBytes
        entry.urlErrorCode = urlErrorCode
        entry.stage = .urlSessionCompleted
        lock.unlock()
    }

    func recordReplyQueuedForJavaScript(requestToken: String, replyType: String) {
        let now = CACurrentMediaTime()
        lock.lock()
        if let entry = active[requestToken] {
            entry.replyQueuedAt = now
            entry.replyType = replyType
            entry.stage = .replyQueuedForJavaScript
        }
        lock.unlock()
    }

    func recordDeliveredToJavaScript(requestToken: String) {
        lock.lock()
        if let entry = active.removeValue(forKey: requestToken), let taskID = entry.taskID {
            activeTaskTokens.removeValue(forKey: taskID)
        }
        lock.unlock()
    }

    func discard(requestToken: String) {
        lock.lock()
        if let entry = active.removeValue(forKey: requestToken), let taskID = entry.taskID {
            activeTaskTokens.removeValue(forKey: taskID)
        }
        lock.unlock()
    }

    func discardScope(_ scope: String) {
        let prefix = "\(scope)/"
        lock.lock()
        let keys = active.keys.filter { $0.hasPrefix(prefix) }
        for key in keys {
            if let entry = active.removeValue(forKey: key), let taskID = entry.taskID {
                activeTaskTokens.removeValue(forKey: taskID)
            }
        }
        lock.unlock()
    }

    func didTimeOut(_ requestToken: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return retained.contains { $0.requestToken == requestToken }
    }

    @discardableResult
    func recordTimeout(
        requestToken: String,
        trigger: String,
        urlErrorCode: Int? = nil
    ) -> CraftNativeFetchTimeoutRecord? {
        let now = CACurrentMediaTime()
        lock.lock()
        if let existing = retained.last(where: { $0.requestToken == requestToken }) {
            lock.unlock()
            return existing
        }
        guard let entry = active.removeValue(forKey: requestToken) else {
            lock.unlock()
            return nil
        }
        let task = entry.task
        let taskID = entry.taskID
        if let taskID {
            activeTaskTokens.removeValue(forKey: taskID)
            if entry.transportPhase == nil {
                timedOutTaskTokens[taskID] = requestToken
                retainedTaskIDs[requestToken] = taskID
            }
        }
        let mainDelay = (entry.queuedForMainAt != nil && entry.dispatchedAt != nil)
            ? max(0, (entry.dispatchedAt! - entry.queuedForMainAt!) * 1000)
            : (entry.stage == .queuedForMain ? max(0, (now - entry.startedAt) * 1000) : nil)
        let workerAnchor = entry.urlSessionStartedAt ?? entry.workerStartedAt
        let workerDelay = (entry.dispatchedAt != nil && workerAnchor != nil)
            ? max(0, (workerAnchor! - entry.dispatchedAt!) * 1000)
            : nil
        let urlSessionDuration: Double?
        if let started = entry.urlSessionStartedAt {
            let ended = entry.urlSessionCompletedAt ?? now
            urlSessionDuration = max(0, (ended - started) * 1000)
        } else {
            urlSessionDuration = nil
        }
        let mainReplyDelay: Double?
        if let completed = entry.urlSessionCompletedAt {
            let ended = entry.replyQueuedAt ?? now
            mainReplyDelay = max(0, (ended - completed) * 1000)
        } else {
            mainReplyDelay = nil
        }
        let scriptDelay = entry.replyQueuedAt.map { max(0, (now - $0) * 1000) }
        let liveStatus = entry.httpStatus ?? (task?.response as? HTTPURLResponse)?.statusCode
        let record = CraftNativeFetchTimeoutRecord(
            requestToken: entry.requestToken,
            requestId: entry.requestId,
            route: entry.route,
            method: entry.method,
            url: entry.url,
            path: entry.path,
            scriptThread: entry.scriptThread,
            stage: entry.stage,
            trigger: trigger,
            elapsedMs: max(0, (now - entry.startedAt) * 1000),
            mainQueueDelayMs: mainDelay,
            workerDelayMs: workerDelay,
            urlSessionDurationMs: urlSessionDuration,
            mainReplyDelayMs: mainReplyDelay,
            scriptDeliveryDelayMs: scriptDelay,
            taskState: task.map { Self.describeTaskState($0.state) },
            bytesSent: max(0, task?.countOfBytesSent ?? 0),
            bytesReceived: max(0, task?.countOfBytesReceived ?? 0),
            httpStatus: liveStatus,
            responseBytes: entry.responseBytes,
            urlErrorCode: urlErrorCode ?? entry.urlErrorCode,
            replyType: entry.replyType,
            transportPhase: entry.transportPhase
        )
        retained.append(record)
        if retained.count > Self.maxRetainedTimeouts {
            let removed = retained.removeFirst()
            if let oldTaskID = retainedTaskIDs.removeValue(forKey: removed.requestToken) {
                timedOutTaskTokens.removeValue(forKey: oldTaskID)
            }
        }
        lock.unlock()

        #if CRAFT_FEATURE_NATIVE_SCREENS
        CraftNativeConsole.write("warn", category: record.route, message: "Network.fetch timed out: \(record.summary)")
        let pacingLabel = record.path.isEmpty ? "Network.fetch \(record.route)" : "Network.fetch \(record.path) \(record.route)"
        CraftFramePacing.shared.capabilityTimeout(pacingLabel, took: record.elapsedMs / 1000, detail: record.summary)
        #else
        NSLog("[craft:warn] [%@] Network.fetch timed out: %@", record.route, record.summary)
        #endif
        #if CRAFT_FEATURE_CRASH_REPORTING
        if let parsed = URL(string: record.url) {
            CraftCrashReporter.shared.requestFailed(method: record.method, url: parsed, status: record.httpStatus, error: "TIMEOUT:\(record.stage.rawValue)")
        }
        #endif
        return record
    }

    func recentTimeouts() -> [CraftNativeFetchTimeoutRecord] {
        lock.lock()
        defer { lock.unlock() }
        return retained
    }

    func timeout(forRequestToken requestToken: String) -> CraftNativeFetchTimeoutRecord? {
        lock.lock()
        defer { lock.unlock() }
        return retained.last { $0.requestToken == requestToken }
    }

    func activeStage(forRequestId requestId: String) -> CraftNativeFetchStage? {
        lock.lock()
        defer { lock.unlock() }
        return active.values.first { $0.requestId == requestId }?.stage
    }

    var activeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return active.count
    }

    func resetForTesting() {
        lock.lock()
        active.removeAll()
        activeTaskTokens.removeAll()
        timedOutTaskTokens.removeAll()
        retainedTaskIDs.removeAll()
        retained.removeAll()
        lock.unlock()
    }
}

/// Process-wide capability services used by every retained native route.
/// Database work is serialized so transactions cannot be interleaved by two
/// JavaScript contexts, while completions return to JavaScriptCore on main.
enum CraftNativeActions {
    private static let storagePrefix = "craft.native.storage."
    private static let databaseQueue = DispatchQueue(label: "dev.craft.native.database")
    private static let cancellationLock = NSLock()
    private static var cancelledRequests = Set<String>()
    #if CRAFT_PERMISSION_BIOMETRIC
    private static var biometricContexts = [String: LAContext]()
    #endif
    private static var fetchTasks = [String: URLSessionTask]()
    private static var videoExports = [String: CraftVideoExport]()
    private static var fetchProgress = [String: NSKeyValueObservation]()
    static var fetchRequestTimeoutSeconds: TimeInterval = craftNativeFetchTimeoutSeconds
    private static let fetchDelegate = CraftNativeFetchDelegate()
    private static let fetchSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = craftNativeFetchTimeoutSeconds
        configuration.timeoutIntervalForResource = 600
        let queue = OperationQueue()
        queue.name = "dev.craft.native.fetch"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return URLSession(configuration: configuration, delegate: fetchDelegate, delegateQueue: queue)
    }()
    /// FormData uploads: the same foreground session, with an upload's idle
    /// and whole-transfer limits rather than a text request's.
    static let uploadSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = craftNativeUploadIdleTimeoutSeconds
        configuration.timeoutIntervalForResource = craftNativeUploadResourceTimeoutSeconds
        let queue = OperationQueue()
        queue.name = "dev.craft.native.upload"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        return URLSession(configuration: configuration, delegate: fetchDelegate, delegateQueue: queue)
    }()
    private static let walletPassMaxBytes = 10 * 1024 * 1024
    private static var initialDeepLinkClaimed = false
    private static var appInitialDeepLinkClaimed = false
    #if CRAFT_FEATURE_DATABASE
    private static var database: OpaquePointer?
    private static let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    #endif

    static func capabilities(config: CraftConfig) -> [String] {
        // `speech`, `audio` (background sound) and `eventStream` (a fetch read
        // as it arrives) need nothing the app has to declare.
        var values = ["device", "clipboard", "haptics", "storage", "lifecycle", "fetch", "dialog", "speech", "audio", "eventStream", "linking", "badge", "splash", "animation", "viewFocus", "viewMeasure", "viewReparent", "viewNonModalPresentation", "nativePlatformControls"]
        values.append("webSocket")
        values.append("uploadProgress")
        // #595: files.exportVideo, with FILES_EXPORT_PROGRESS.
        values.append("videoExport")
        values.append("network")
        values.append("nativePager")
        values.append("storageCompareAndSet")
        values.append("storageSetIfAbsent")
        values.append("viewScroll")
        values.append("crypto")
        values.append("shortcuts")
        values.append("accessibility")
        #if CRAFT_FEATURE_MAPS
        // #622: a mounted Map's flyTo, fitBounds and animateCamera.
        values.append("mapCamera")
        #endif
        if config.enableBiometric { values.append("biometric") }
        if config.enableSecureStorage { values.append("secureStorage") }
        // #612: secureStorage.setIfAbsent, for a value two screens may both create.
        if config.enableSecureStorage { values.append("secureStorageSetIfAbsent") }
        if config.enableLocalDatabase { values.append("database") }
        if config.enableDeepLinks { values.append("deepLinks") }
        if config.enableLocalNotifications { values.append("notifications") }
        if config.enableHealthKit { values.append("health") }
        // health.onHeartRateError (0.0.531): an older host never reports why a
        // heart-rate stream stopped, so a screen can tell it is there.
        if config.enableHealthKit { values.append("healthHeartRateErrors") }
        if config.enableHealthKit && config.enableHealthKitBackground { values.append("healthBackground") }
        if config.enableBarometer { values.append("barometer") }
        if config.enablePedometer { values.append("pedometer") }
        if config.enableWallet { values.append("wallet") }
        if config.enableLiveActivities { values.append("liveActivities") }
        // The in-app browser and the system's web sign-in sheet (CraftBrowser).
        values.append("browser")
        if config.enableSocialAuth { values.append("appleSignIn") }
        if config.enablePasskeys && !CraftNativePasskeys.domains(in: config).isEmpty { values.append("passkeys") }
        if config.enablePushNotifications { values.append("push") }
        if config.enableShare { values.append("share") }
        // The screen's brightness and the status bar's style need nothing
        // declared; keeping the screen awake is the app's choice.
        values.append(contentsOf: ["brightness", "statusBar"])
        if config.enableKeepAwake { values.append("keepAwake") }
        // GPS and the route recording are the web view's coordinator's
        // (CraftWebServices); an app with no web view has the coordinator
        // all the same (CraftHybrid.configure).
        if config.enableGeolocation {
            values.append("geolocation")
            if CraftZigRuntime.supportsRecordingOwnership { values.append("locationRecordingOwnership") }
            if CraftZigRuntime.supportsRecordingIntentIdentity { values.append("locationRecordingIntentIdentity") }
            if CraftZigRuntime.supportsRecordingPowerMode { values.append("locationRecordingPowerMode") }
        }
        // The Music app's song and transport are the coordinator's too.
        if config.enableAppleMusic { values.append("music") }
        // `craft.background.complete(ok, id)`: the answer to a silent push or
        // a background refresh, which the app script (`nativeApp`) hears.
        if config.backgroundRefresh?.enabled == true || config.enablePushNotifications || !(config.notificationCategories ?? []).isEmpty { values.append("background") }
        // A heart-rate strap is the app's own service (CraftHeartRate.swift),
        // so it needs no web view.
        if config.enableHeartRate { values.append(contentsOf: ["heartRate", "heartRateRecordingOwnership", "heartRateRecordingIntentIdentity"]) }
        if config.enableBluetooth { values.append("bluetooth") }
        // Workouts on the paired Apple Watch (CraftScheduledWorkouts.swift),
        // also the app's own service.
        if config.enableScheduledWorkouts { values.append("scheduledWorkouts") }
        // Photos picked from the library, files downloaded for the share
        // sheet and sent in a form (CraftNativeFiles.swift): the photo picker
        // runs out of process and asks no permission. Taking a photo needs
        // the camera, which the app declares.
        values.append("files")
        // Video and audio kept on the phone for offline (CraftNativeMedia),
        // which the native Video element plays in place of the address.
        values.append("media")
        values.append("media-cache-key")
        values.append("media-remove")
        if config.enableCamera { values.append("camera") }
        if config.enableQRScanner { values.append("qrScanner") }
        if config.enableCardScanner { values.append("cardScanner") }
        if config.enableAudioRecording { values.append("audioRecording") }
        // craft.crashReporter: the app's crash and error reporter (bughq).
        if config.crashReporting?.key.isEmpty == false { values.append("crashReporter") }
        return values
    }

    /// Nil means this small shared router does not own the action.
    static func perform(action: String, body: [String: Any], config: CraftConfig) -> Result<Any, CraftNativeActionError>? {
        switch action {
        case "cryptoRandomUUID":
            return .success(UUID().uuidString.lowercased())
        case "persistentStorage":
            guard let method = body["method"] as? String, let args = body["args"] as? [Any] else {
                return failure("INVALID_ARGUMENT", "Storage needs a method and arguments")
            }
            return storage(method: method, args: args)
        case "getDeviceInfo":
            return .success(deviceInfo())
        case "haptic":
            guard config.enableHaptics else { return failure("CAPABILITY_DISABLED", "Haptics is disabled") }
            triggerHaptic(style: body["style"] as? String ?? "medium")
            return .success(true)
        case "hapticPrepare":
            guard config.enableHaptics else { return failure("CAPABILITY_DISABLED", "Haptics is disabled") }
            CraftHaptics.prepare(body["kind"] as? String)
            return .success(true)
        case "clipboardWrite":
            guard config.enableClipboard else { return failure("CAPABILITY_DISABLED", "Clipboard is disabled") }
            guard let text = body["text"] as? String else {
                return failure("INVALID_ARGUMENT", "clipboardWrite was called without the values it needs")
            }
            UIPasteboard.general.string = text
            return .success(true)
        case "clipboardWriteImage":
            guard config.enableClipboard else { return failure("CAPABILITY_DISABLED", "Clipboard is disabled") }
            guard let raw = body["imageBase64"] as? String else {
                return failure("INVALID_ARGUMENT", "clipboardWriteImage was called without imageBase64")
            }
            let cleaned = raw.replacingOccurrences(of: "^data:image/[^;]+;base64,", with: "", options: .regularExpression)
            guard let data = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters),
                  let image = UIImage(data: data) else {
                return failure("INVALID_ARGUMENT", "clipboardWriteImage could not decode PNG image data")
            }
            UIPasteboard.general.image = image
            return .success(true)
        case "clipboardRead":
            guard config.enableClipboard else { return failure("CAPABILITY_DISABLED", "Clipboard is disabled") }
            let pasteboard = UIPasteboard.general
            guard pasteboard.hasStrings else { return .success("") }
            // Match the Zig bridge when text exists but UIKit won't deliver it.
            guard let text = pasteboard.string else { return failure("PERMISSION_DENIED", "Pasteboard text could not be read") }
            return .success(text)
        // Crash reporting (CraftCrashReporter.swift): on when the config names
        // a bughq key. Each answers at once; delivery is the outbox's job.
        case "crashReporterCapture":
            #if CRAFT_FEATURE_CRASH_REPORTING
            guard CraftCrashReporter.shared.enabled else { return failure("CAPABILITY_DISABLED", "Crash reporting is not configured") }
            guard let event = body["event"] as? [String: Any] else {
                return failure("INVALID_ARGUMENT", "crashReporterCapture was called without the values it needs")
            }
            CraftCrashReporter.shared.capture(event)
            return .success(true)
            #else
            return failure("CAPABILITY_DISABLED", "Crash reporting is not configured")
            #endif
        case "crashReporterSetUser":
            #if CRAFT_FEATURE_CRASH_REPORTING
            guard CraftCrashReporter.shared.enabled else { return failure("CAPABILITY_DISABLED", "Crash reporting is not configured") }
            CraftCrashReporter.shared.setUser(body["id"] as? String)
            return .success(true)
            #else
            return failure("CAPABILITY_DISABLED", "Crash reporting is not configured")
            #endif
        case "crashReporterAddBreadcrumb":
            #if CRAFT_FEATURE_CRASH_REPORTING
            guard CraftCrashReporter.shared.enabled else { return failure("CAPABILITY_DISABLED", "Crash reporting is not configured") }
            guard let crumb = body["breadcrumb"] as? [String: Any] else {
                return failure("INVALID_ARGUMENT", "crashReporterAddBreadcrumb was called without the values it needs")
            }
            CraftCrashReporter.shared.addBreadcrumb(crumb)
            return .success(true)
            #else
            return failure("CAPABILITY_DISABLED", "Crash reporting is not configured")
            #endif
        case "crashReporterFlush":
            #if CRAFT_FEATURE_CRASH_REPORTING
            guard CraftCrashReporter.shared.enabled else { return failure("CAPABILITY_DISABLED", "Crash reporting is not configured") }
            CraftCrashReporter.shared.requestFlush()
            return .success(true)
            #else
            return failure("CAPABILITY_DISABLED", "Crash reporting is not configured")
            #endif
        case "crashReporterContext":
            #if CRAFT_FEATURE_CRASH_REPORTING
            return .success(CraftCrashReporter.shared.context())
            #else
            return .success(["enabled": false])
            #endif
        default:
            return nil
        }
    }

    static func perform(
        requestToken: String,
        version: Int,
        module: String,
        method: String,
        args: [Any],
        config: CraftConfig,
        isAppScript: Bool = false,
        onUploadProgress: (([String: Any]) -> Void)? = nil,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        cancellationLock.lock()
        cancelledRequests.remove(requestToken)
        cancellationLock.unlock()
        guard version == craftNativeCapabilityProtocolVersion else {
            complete(requestToken, failure("UNSUPPORTED_VERSION", "Unsupported native capability protocol version"), completion)
            return
        }

        let sync: Result<Any, CraftNativeActionError>?
        switch (module, method) {
        case ("Accessibility", "announce"):
            guard let text = args.first as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                sync = failure("INVALID_ARGUMENT", "Accessibility.announce needs nonempty text")
                break
            }
            let options = args.count > 1 ? args[1] : NSNull()
            guard options is NSNull || options is [String: Any] else {
                sync = failure("INVALID_ARGUMENT", "Accessibility.announce options must be an object")
                break
            }
            let polite = (options as? [String: Any])?["polite"]
            guard polite == nil || (polite as? NSNumber).map({ CFGetTypeID($0) == CFBooleanGetTypeID() }) == true else {
                sync = failure("INVALID_ARGUMENT", "Accessibility.announce polite must be a Boolean")
                break
            }
            announce(text, polite: polite as? Bool ?? true)
            sync = .success(true)
        case ("Crypto", "randomUUID"):
            sync = .success(UUID().uuidString.lowercased())
        case ("Device", "getInfo"):
            sync = perform(action: "getDeviceInfo", body: [:], config: config)
        case ("CrashReporter", "capture"):
            sync = perform(action: "crashReporterCapture", body: ["event": args.first ?? NSNull()], config: config)
        case ("CrashReporter", "setUser"):
            sync = perform(action: "crashReporterSetUser", body: ["id": args.first ?? NSNull()], config: config)
        case ("CrashReporter", "addBreadcrumb"):
            sync = perform(action: "crashReporterAddBreadcrumb", body: ["breadcrumb": args.first ?? NSNull()], config: config)
        case ("CrashReporter", "flush"):
            sync = perform(action: "crashReporterFlush", body: [:], config: config)
        case ("CrashReporter", "context"):
            sync = perform(action: "crashReporterContext", body: [:], config: config)
        case ("Haptics", "impact"):
            sync = perform(action: "haptic", body: ["style": args.first ?? NSNull()], config: config)
        case ("Haptics", "notification"):
            sync = perform(action: "haptic", body: ["style": (args.first as? String) ?? "success"], config: config)
        case ("Haptics", "selection"):
            sync = perform(action: "haptic", body: ["style": "selection"], config: config)
        case ("Haptics", "prepare"):
            sync = perform(action: "hapticPrepare", body: ["kind": args.first ?? NSNull()], config: config)
        case ("Clipboard", "write"):
            sync = perform(action: "clipboardWrite", body: ["text": args.first ?? NSNull()], config: config)
        case ("Clipboard", "read"):
            sync = perform(action: "clipboardRead", body: [:], config: config)
        case ("Storage", _):
            DispatchQueue.main.async {
                cancellationLock.lock()
                let cancelled = cancelledRequests.remove(requestToken) != nil
                cancellationLock.unlock()
                guard !cancelled else { return }
                complete(requestToken, storage(method: method, args: args), completion)
            }
            return
        case ("Shortcuts", _):
            // UIKit quick actions belong to the app, not the calling route.
            // A queued call from a disposed screen must not change that menu.
            DispatchQueue.main.async {
                cancellationLock.lock()
                let cancelled = cancelledRequests.remove(requestToken) != nil
                cancellationLock.unlock()
                guard !cancelled else { return }
                complete(requestToken, shortcuts(method: method, args: args), completion)
            }
            return
        case ("SecureStorage", _):
            guard config.enableSecureStorage else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Secure storage is disabled"), completion)
                return
            }
            let write = { () -> Result<Any, CraftNativeActionError> in
                let result = secureStorage(method: method, args: args)
                // A key the web page shares (`shareStorage`): the page gets it too,
                // so a sign-in on a native screen signs the page in.
                // A setIfAbsent that found a value wrote nothing.
                let wrote: Bool
                if case .success(let value) = result { wrote = method != "setIfAbsent" || value as? Bool == true } else { wrote = false }
                if wrote, ["set", "setIfAbsent", "remove", "delete"].contains(method), let key = args.first as? String {
                    let written = method == "set" || method == "setIfAbsent"
                    CraftHybrid.shared.nativeWroteShared(nativeKey: key, value: written && args.count > 1 ? args[1] as? String : nil)
                }
                // A clear removes the shared keys too: their page copy
                // (`<bundleId>.secure`), which getSync reads first, would
                // otherwise keep a cleared sign-in.
                if wrote, method == "clear" {
                    for key in Set((config.shareStorage ?? [:]).values) {
                        CraftHybrid.shared.nativeWroteShared(nativeKey: key, value: nil)
                    }
                }
                return result
            }
            // A write that moves the sign-in token is the account's change:
            // every screen hears it (CraftSession). Reads skip the check.
            // Off the main thread, in order (CraftKeychain.queue).
            let isWrite = ["set", "setIfAbsent", "remove", "delete", "clear"].contains(method)
            CraftKeychain.queue.async {
                let result = isWrite ? CraftSession.observe(key: method == "clear" ? nil : args.first as? String, config: config, write) : write()
                complete(requestToken, result, completion)
            }
            return
        case ("Biometrics", "isAvailable"):
            sync = config.enableBiometric ? .success(biometricAvailable()) : failure("CAPABILITY_DISABLED", "Biometric authentication is disabled")
        case ("Biometrics", "getBiometricType"):
            sync = config.enableBiometric ? .success(biometricType()) : failure("CAPABILITY_DISABLED", "Biometric authentication is disabled")
        case ("Biometrics", "authenticate"):
            guard config.enableBiometric else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Biometric authentication is disabled"), completion)
                return
            }
            authenticate(requestToken: requestToken, args: args, completion: completion)
            return
        case ("Biometrics", "storeCredential"), ("Biometrics", "getCredential"), ("Biometrics", "hasCredential"), ("Biometrics", "deleteCredential"):
            guard config.enableBiometric else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Biometric authentication is disabled"), completion)
                return
            }
            credential(method: method, requestToken: requestToken, args: args, completion: completion)
            return
        case ("Network", "getStatus"):
            CraftWebServices.perform(action: "getNetworkStatus", body: [:]) { complete(requestToken, $0, completion) }
            return
        case ("Network", "fetch"):
            #if CRAFT_FEATURE_NATIVE_SCREENS
            let isBackgroundScriptThread = CraftNativeScriptThread.isBackground
            #else
            let isBackgroundScriptThread = false
            #endif
            CraftNativeFetchDiagnostics.shared.recordDispatchedToSwift(
                requestToken: requestToken,
                args: args,
                isBackgroundScriptThread: isBackgroundScriptThread
            )
            // A screen's fetch blocks its visible data, like SecureStorage on
            // `CraftKeychain.queue`: run at `.userInitiated` rather than
            // `.utility` so cold-launch background activity does not starve
            // task creation or the voucher `URLSessionTask.resume()` inherits.
            DispatchQueue.global(qos: .userInitiated).async {
                fetch(requestToken: requestToken, args: args, onUploadProgress: onUploadProgress, completion: completion)
            }
            return
        case ("Files", "pickImage"):
            // A person picks, so the bridge never times it out.
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                CraftNativeFiles.pickImage(options, cameraEnabled: config.enableCamera, requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) { completeFile(requestToken, $0, completion) }
            }
            return
        case ("Files", "pickVideo"):
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                CraftNativeFiles.pickVideo(options, requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) { completeFile(requestToken, $0, completion) }
            }
            return
        case ("Files", "exportVideo"):
            exportVideo(requestToken: requestToken, args: args, onProgress: onUploadProgress, completion: completion)
            return
        case ("Files", "pickFile"):
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                CraftNativeFiles.pickFile(options, requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) { completeFile(requestToken, $0, completion) }
            }
            return
        case ("Files", "download"):
            download(requestToken: requestToken, args: args, completion: completion)
            return
        case ("Files", "write"):
            // Something the screen made (a CSV export) as a file for the
            // share sheet; the disk work is off the main thread.
            let name = args.first as? String ?? ""
            let data = args.count > 1 ? args[1] : nil
            let options = args.count > 2 ? args[2] as? [String: Any] ?? [:] : [:]
            DispatchQueue.global(qos: .userInitiated).async {
                completeFile(requestToken, CraftNativeFiles.write(name: name, data: data, options: options), completion)
            }
            return
        case ("Files", "remove"):
            sync = .success(CraftNativeFiles.remove(args.first as? String ?? ""))
        case ("QRScanner", "scan"):
            guard config.enableQRScanner else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "QR scanner is disabled"), completion)
                return
            }
            #if CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async {
                CraftNativeQRScanner.scan(requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) { result in
                    complete(requestToken, result, completion)
                }
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "QR scanner requires camera permission"), completion)
            #endif
            return
        case ("CardScanner", "isSupported"):
            guard config.enableCardScanner else {
                sync = .success([
                    "supported": false,
                    "fields": [String](),
                    "supportsBackSideCvc": false,
                    "reason": "CAPABILITY_DISABLED",
                ])
                break
            }
            #if CRAFT_PERMISSION_CAMERA && CRAFT_FEATURE_ML
            sync = .success(CraftNativeCardScanner.supportStatus())
            #else
            sync = .success([
                "supported": false,
                "fields": [String](),
                "supportsBackSideCvc": false,
                "reason": "CAPABILITY_DISABLED",
            ])
            #endif
        case ("CardScanner", "scan"):
            guard config.enableCardScanner else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Card scanner is disabled"), completion)
                return
            }
            #if CRAFT_PERMISSION_CAMERA && CRAFT_FEATURE_ML
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                CraftNativeCardScanner.scan(options: options, requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) { result in
                    complete(requestToken, result, completion)
                }
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Card scanner requires camera and Vision support"), completion)
            #endif
            return
        case ("Media", "keep"):
            keepMedia(requestToken: requestToken, args: args, completion: completion)
            return
        case ("Media", "path"):
            sync = .success(CraftNativeMedia.local(CraftNativeMedia.identity(args.first as? String ?? "", options: args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]))?.path ?? NSNull())
        case ("Media", "remove"):
            let options = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
            if let value = options["cacheKey"], !(value is NSNull) {
                guard let key = value as? String, !key.isEmpty, key.utf8.count <= 1024 else {
                    sync = failure("INVALID_ARGUMENT", "media.remove cacheKey must be a nonempty string of at most 1024 bytes")
                    break
                }
            }
            let address = CraftNativeMedia.identity(args.first as? String ?? "", options: options)
            guard !address.isEmpty else {
                sync = failure("INVALID_ARGUMENT", "media.remove needs a source or cache key")
                break
            }
            DispatchQueue.global(qos: .utility).async {
                do { complete(requestToken, .success(try CraftNativeMedia.remove(address)), completion) }
                catch { complete(requestToken, failure("IO_ERROR", "The media copy could not be removed"), completion) }
            }
            return
        case ("Media", "prune"):
            let keep = (args.first as? [Any] ?? []).compactMap { value -> String? in
                if let url = value as? String { return url }
                guard let source = value as? [String: Any], let url = source["url"] as? String else { return nil }
                return CraftNativeMedia.identity(url, options: source)
            }
            DispatchQueue.global(qos: .utility).async {
                complete(requestToken, .success(CraftNativeMedia.prune(keep: keep)), completion)
            }
            return
        case ("Media", "usage"):
            sync = .success(CraftNativeMedia.usage())
        case ("Media", "clear"):
            DispatchQueue.global(qos: .utility).async {
                do { complete(requestToken, .success(try CraftNativeMedia.clear()), completion) }
                catch { complete(requestToken, failure("IO_ERROR", "The video cache could not be cleared"), completion) }
            }
            return
        case ("Lifecycle", "getState"):
            sync = .success(currentAppState())
        case ("DeepLinks", "getInitialURL"):
            if config.enableDeepLinks {
                DeepLinkManager.shared.resolveInitialURL { url in
                    let payload = claimInitialDeepLink(url, isAppScript: isAppScript).map { claimed in
                        var data = deepLinkData(claimed)
                        data["nativeRedirect"] = CraftHybrid.shared.nativeRedirect(forInitialLink: claimed)
                        return data
                    }
                    complete(requestToken, .success(payload ?? NSNull()), completion)
                }
                return
            } else {
                sync = failure("CAPABILITY_DISABLED", "Deep links are disabled")
            }
        case ("Database", _):
            guard config.enableLocalDatabase else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Local database is disabled"), completion)
                return
            }
            databaseQueue.async { complete(requestToken, database(requestToken: requestToken, method: method, args: args), completion) }
            return
        case ("Browser", "open"):
            // SFSafariViewController, or for `mode: 'auth'` the system's web
            // sign-in sheet, the same as a page's `craft.browser.open`.
            guard let address = args.first as? String, let url = URL(string: address) else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Browser.open needs a URL it can parse"), completion)
                return
            }
            let options = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Browser open cancelled"), completion)
                    return
                }
                CraftBrowser.shared.open(url, mode: options["mode"] as? String ?? "safari", callbackScheme: options["callbackScheme"] as? String, from: nil) { answer in
                    complete(requestToken, .success(answer), completion)
                }
            }
            return
        case ("Auth", "signInWithApple"):
            guard config.enableSocialAuth else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Social sign-in is disabled"), completion)
                return
            }
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Sign in with Apple cancelled"), completion)
                    return
                }
                CraftSignInWithApple.shared.signIn(nonce: options["nonce"] as? String) { result in
                    complete(requestToken, result.mapError { CraftNativeActionError(code: $0.code, message: $0.message) }.map { $0 as Any }, completion)
                }
            }
            return
        case ("Passkeys", "isAvailable"):
            sync = .success(CraftNativePasskeys.isAvailable(config: config))
        case ("Passkeys", "create"), ("Passkeys", "get"):
            guard config.enablePasskeys else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Passkeys are disabled"), completion)
                return
            }
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Passkey request cancelled"), completion)
                    return
                }
                CraftNativePasskeys.shared.perform(
                    requestToken: requestToken,
                    method: method,
                    options: args.first as? [String: Any] ?? [:],
                    config: config
                ) { result in
                    complete(requestToken, result, completion)
                }
            }
            return
        case ("Dialog", _):
            // The system's own alert, confirmation and action sheet, the same
            // ones a page gets (CraftNativeUI.swift), over the native screen.
            let body = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Dialog cancelled"), completion)
                    return
                }
                switch method {
                case "alert":
                    CraftDialogs.alert(body, from: nil) { complete(requestToken, .success(NSNull()), completion) }
                case "confirm":
                    CraftDialogs.confirm(body, from: nil) { complete(requestToken, .success($0), completion) }
                case "actionSheet":
                    CraftDialogs.actionSheet(body, from: nil) { complete(requestToken, .success($0 ?? NSNull()), completion) }
                default:
                    complete(requestToken, failure("UNKNOWN_ACTION", "Unsupported Dialog method"), completion)
                }
            }
            return
        case ("LiveActivities", _):
            #if CRAFT_FEATURE_LIVE_ACTIVITIES
            CraftLiveActivities.perform(method: method, args: args, enabled: config.enableLiveActivities, appName: config.appName, healthEnabled: config.enableHealthKit, pushEnabled: config.enablePushNotifications) { result in
                complete(requestToken, result, completion)
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Live Activities are disabled"), completion)
            #endif
            return
        case ("HealthBackground", _):
            guard config.enableHealthKit && config.enableHealthKitBackground else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "HealthKit background delivery is disabled"), completion)
                return
            }
            #if CRAFT_PERMISSION_HEALTH
            DispatchQueue.main.async {
                CraftHealthBackground.shared.perform(method: method, args: args) { result in
                    complete(requestToken, result, completion)
                }
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "HealthKit is disabled"), completion)
            #endif
            return
        case ("Health", _):
            // Apple Health, the same as a page's `craft.health` (CraftHealth.swift).
            guard config.enableHealthKit else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "HealthKit is disabled"), completion)
                return
            }
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.perform(method: method, args: args) { result in
                complete(requestToken, result.mapError { CraftNativeActionError(code: $0.code, message: $0.message) }, completion)
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "HealthKit is disabled"), completion)
            #endif
            return
        case ("Wallet", "isAvailable"):
            #if CRAFT_FEATURE_WALLET
            sync = config.enableWallet ? .success(PKPassLibrary.isPassLibraryAvailable()) : failure("CAPABILITY_DISABLED", "Wallet is disabled")
            #else
            sync = failure("CAPABILITY_DISABLED", "Wallet is disabled")
            #endif
        case ("Wallet", "has"):
            guard config.enableWallet else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Wallet is disabled"), completion)
                return
            }
            #if CRAFT_FEATURE_WALLET
            guard let serialNumber = args.first as? String, !serialNumber.isEmpty else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Wallet.has needs a serial number"), completion)
                return
            }
            sync = .success(PKPassLibrary().passes().contains { $0.serialNumber == serialNumber })
            #else
            sync = failure("CAPABILITY_DISABLED", "Wallet is disabled")
            #endif
        case ("Wallet", "add"):
            guard config.enableWallet else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Wallet is disabled"), completion)
                return
            }
            #if CRAFT_FEATURE_WALLET
            let options = args.first as? [String: Any] ?? [:]
            if let encoded = options["data"] as? String {
                guard encoded.utf8.count <= walletPassMaxBytes * 2,
                      let data = Data(base64Encoded: encoded),
                      data.count <= walletPassMaxBytes,
                      let pass = try? PKPass(data: data) else {
                    complete(requestToken, failure("INVALID_ARGUMENT", "Wallet.add needs a valid base64 pkpass"), completion)
                    return
                }
                presentWalletPass(pass, requestToken: requestToken, completion: completion)
                return
            }
            guard let address = options["url"] as? String,
                  let url = URL(string: address),
                  url.scheme?.lowercased() == "https",
                  url.host?.isEmpty == false else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Wallet.add needs base64 data or an https URL"), completion)
                return
            }
            let walletRequest = URLRequest(url: url, timeoutInterval: 15)
            let walletTask = fetchSession.dataTask(with: walletRequest)
            fetchDelegate.register(task: walletTask, maxBytes: walletPassMaxBytes) { data, response, error, tooLarge, redirectBlocked, tooManyRedirects in
                guard !tooLarge, !redirectBlocked, !tooManyRedirects,
                      error == nil,
                      let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let data, data.count <= walletPassMaxBytes,
                      let pass = try? PKPass(data: data) else {
                    complete(requestToken, failure("WALLET_PASS_INVALID", "The Wallet pass could not be downloaded or parsed"), completion)
                    return
                }
                DispatchQueue.main.async { self.presentWalletPass(pass, requestToken: requestToken, completion: completion) }
            }
            walletTask.resume()
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Wallet is disabled"), completion)
            #endif
            return
        case ("KeepAwake", "set"):
            guard config.enableKeepAwake else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Keep awake is disabled"), completion)
                return
            }
            let enabled = args.first as? Bool ?? true
            DispatchQueue.main.async {
                UIApplication.shared.isIdleTimerDisabled = enabled
                complete(requestToken, .success(enabled), completion)
            }
            return
        case ("Brightness", "get"):
            DispatchQueue.main.async { complete(requestToken, .success(Double(UIScreen.main.brightness)), completion) }
            return
        case ("Brightness", "set"):
            // The device's backlight, system-wide: a screen that dims it reads
            // it first and puts it back, as @stacksjs/mobile's brightness does.
            guard let level = craftNativeNumber(args.first)?.doubleValue, level.isFinite else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Brightness.set needs a level from 0 to 1"), completion)
                return
            }
            DispatchQueue.main.async {
                UIScreen.main.brightness = CGFloat(min(max(level, 0), 1))
                complete(requestToken, .success(Double(UIScreen.main.brightness)), completion)
            }
            return
        case ("StatusBar", "setStyle"):
            let style = args.first as? String ?? "default"
            DispatchQueue.main.async {
                complete(requestToken, .success(CraftStatusBar.setStyle(style == "light" || style == "dark" ? style : "default")), completion)
            }
            return
        case ("Location", _):
            // The page's own GPS and route recorder, in the web view's
            // coordinator: one recorder, which keeps recording in the
            // background and survives a relaunch, whichever side started it.
            guard config.enableGeolocation else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Geolocation is disabled"), completion)
                return
            }
            let actions = [
                "getCurrentPosition": "getCurrentPosition", "watchPosition": "watchPosition", "clearWatch": "clearWatch",
                "startRecording": "startLocationRecording", "setRecordingPowerMode": "setLocationRecordingPowerMode",
                "pauseRecording": "pauseLocationRecording",
                "resumeRecording": "resumeLocationRecording", "stopRecording": "stopLocationRecording",
                "getRecordingState": "getLocationRecordingState", "readRecording": "readLocationRecording",
                "acknowledgeRecording": "acknowledgeLocationRecording",
            ]
            guard let action = actions[method] else {
                complete(requestToken, failure("UNKNOWN_ACTION", "Unsupported Location method"), completion)
                return
            }
            CraftWebServices.perform(action: action, body: args.first as? [String: Any] ?? [:]) { complete(requestToken, $0, completion) }
            return
        case ("Music", _):
            // The page's own Music app bridge (CraftMusic.swift), in the web
            // view's coordinator: one observer, whose changes reach the page
            // and every native screen as `craftMusicChange`.
            guard config.enableAppleMusic else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Apple Music is disabled"), completion)
                return
            }
            let actions = [
                "getAuthorizationStatus": "musicGetAuthorization", "requestAuthorization": "musicRequestAuthorization",
                "getNowPlaying": "musicGetNowPlaying", "control": "musicControl", "observe": "musicObserve",
            ]
            guard let action = actions[method] else {
                complete(requestToken, failure("UNKNOWN_ACTION", "Unsupported Music method"), completion)
                return
            }
            CraftWebServices.perform(action: action, body: args.first as? [String: Any] ?? [:]) { complete(requestToken, $0, completion) }
            return
        case ("Bluetooth", _):
            guard config.enableBluetooth else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Bluetooth is disabled"), completion)
                return
            }
            #if CRAFT_PERMISSION_BLUETOOTH
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Bluetooth operation cancelled"), completion)
                    return
                }
                CraftBluetooth.shared.perform(method: method, args: args, requestToken: requestToken) { result in
                    complete(requestToken, result.mapError { CraftNativeActionError(code: $0.code, message: $0.message) }, completion)
                }
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Bluetooth is disabled"), completion)
            #endif
            return
        case ("HeartRate", _):
            // A Bluetooth heart-rate strap, the same service as a page's
            // `craft.heartRate`: one connection and one recording, whichever
            // side started them. Its events reach every screen as
            // `craftHeartRate`.
            guard config.enableHeartRate else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Heart rate is disabled"), completion)
                return
            }
            #if CRAFT_FEATURE_HEART_RATE
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Heart rate operation cancelled"), completion)
                    return
                }
                CraftHeartRate.shared.perform(method: method, args: args, requestToken: requestToken) { result in
                    complete(requestToken, result.mapError { CraftNativeActionError(code: $0.code, message: $0.message) }, completion)
                }
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Heart rate is disabled"), completion)
            #endif
            return
        case ("ScheduledWorkouts", _):
            // Workouts on the paired Apple Watch, the same service as a
            // page's `craft.scheduledWorkouts` (WorkoutKit's scheduler).
            guard config.enableScheduledWorkouts else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Scheduled workouts are disabled"), completion)
                return
            }
            #if CRAFT_FEATURE_SCHEDULED_WORKOUTS
            CraftScheduledWorkouts.shared.perform(method: method, args: args) { result in
                complete(requestToken, result.mapError { CraftNativeActionError(code: $0.code, message: $0.message) }, completion)
            }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Scheduled workouts are disabled"), completion)
            #endif
            return
        case ("Linking", "openURL"), ("Linking", "canOpenURL"):
            // Another app or the system: `webcal:` subscriptions, `mailto:`,
            // `tel:`, the App Store, this app's page in Settings
            // (`UIApplication.openSettingsURLString`, which is `app-settings:`).
            guard let address = args.first as? String, let url = URL(string: address), url.scheme != nil else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Linking.\(method) needs a URL it can parse"), completion)
                return
            }
            DispatchQueue.main.async {
                if method == "canOpenURL" {
                    complete(requestToken, .success(UIApplication.shared.canOpenURL(url)), completion)
                } else {
                    UIApplication.shared.open(url) { complete(requestToken, .success($0), completion) }
                }
            }
            return
        case ("Share", "share"):
            guard config.enableShare else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Sharing is disabled"), completion)
                return
            }
            let options = args.first as? [String: Any] ?? [:]
            DispatchQueue.main.async {
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Share cancelled"), completion)
                    return
                }
                CraftNativeShare.share(options, requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) {
                    complete(requestToken, $0, completion)
                }
            }
            return
        case ("AudioRecording", _):
            guard config.enableAudioRecording else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Audio recording is disabled"), completion)
                return
            }
            #if CRAFT_FEATURE_NATIVE_SCREENS
            CraftVoiceRecording.shared.perform(method: method, args: args) { result in complete(requestToken, result, completion) }
            #else
            complete(requestToken, failure("CAPABILITY_DISABLED", "Audio recording is disabled"), completion)
            #endif
            return
        case ("Speech", "speak"):
            // Settles when the words have been said (true) or were cut off
            // (false), as the page's `craft.speech.speak` does.
            guard let text = args.first as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                complete(requestToken, failure("INVALID_ARGUMENT", "speech.speak needs some text to say"), completion)
                return
            }
            let options = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
            DispatchQueue.main.async {
                CraftNativeSpeech.shared.speak(
                    text,
                    language: options["language"] as? String,
                    rate: craftNativeNumber(options["rate"]).map { $0.doubleValue }.flatMap { $0.isFinite ? $0 : nil },
                    pitch: craftNativeNumber(options["pitch"]).map { $0.doubleValue }.flatMap { $0.isFinite ? $0 : nil },
                    preDelay: craftNativeNumber(options["preDelay"]).map { $0.doubleValue }.flatMap { $0.isFinite ? $0 : nil },
                    interrupt: options["interrupt"] as? Bool ?? true
                ) { spoken in complete(requestToken, .success(spoken), completion) }
            }
            return
        case ("Speech", "stop"):
            DispatchQueue.main.async {
                CraftNativeSpeech.shared.stop()
                complete(requestToken, .success(true), completion)
            }
            return
        case ("Push", _):
            guard config.enablePushNotifications else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Push notifications are disabled"), completion)
                return
            }
            switch method {
            case "getPermissionStatus":
                CraftNativePush.status { complete(requestToken, .success($0), completion) }
            case "requestPermission":
                CraftNativePush.requestPermission { complete(requestToken, .success($0), completion) }
            case "register":
                guard !isCancelled(requestToken) else {
                    complete(requestToken, failure("CANCELLED", "Push registration cancelled"), completion)
                    return
                }
                CraftNativePush.register(requestToken: requestToken, isCancelled: { isCancelled(requestToken) }) {
                    complete(requestToken, $0, completion)
                }
            case "openSettings":
                DispatchQueue.main.async {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else {
                        complete(requestToken, .success(false), completion)
                        return
                    }
                    UIApplication.shared.open(url) { complete(requestToken, .success($0), completion) }
                }
            default:
                complete(requestToken, failure("UNKNOWN_ACTION", "Unsupported Push method"), completion)
            }
            return
        case ("Background", "complete"):
            // The app script's answer to `craftSilentPush` or
            // `craftBackgroundRefresh`: args `[ok, id?]`, with no id for
            // everything still pending, as a page's `craft.background.complete`.
            guard config.backgroundRefresh?.enabled == true || config.enablePushNotifications || !(config.notificationCategories ?? []).isEmpty else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Background work is disabled"), completion)
                return
            }
            let ok = args.first as? Bool ?? true
            let id = args.count > 1 ? args[1] as? String : nil
            DispatchQueue.main.async {
                CraftBackgroundWork.shared.complete(id: id, ok: ok)
                complete(requestToken, .success(true), completion)
            }
            return
        case ("Badge", "set"):
            guard let value = craftNativeNumber(args.first),
                  value.doubleValue.isFinite,
                  value.doubleValue >= 0,
                  value.doubleValue.rounded() == value.doubleValue else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Badge.set needs a non-negative whole number"), completion)
                return
            }
            setBadgeCount(value.intValue) { complete(requestToken, $0, completion) }
            return
        case ("Badge", "clear"):
            setBadgeCount(0) { complete(requestToken, $0, completion) }
            return
        case ("Splash", "hide"):
            DispatchQueue.main.async {
                CraftChrome.shared.nativeScreenReady()
                complete(requestToken, .success(true), completion)
            }
            return
        case ("Notifications", _):
            guard config.enableLocalNotifications else {
                complete(requestToken, failure("CAPABILITY_DISABLED", "Local notifications are disabled"), completion)
                return
            }
            // Staging notification media can copy large files; keep it off the
            // renderer/JavaScript thread. UserNotifications is thread-safe.
            if method == "schedule" {
                DispatchQueue.global(qos: .utility).async {
                    notifications(requestToken: requestToken, method: method, args: args, completion: completion)
                }
            } else {
                notifications(requestToken: requestToken, method: method, args: args, completion: completion)
            }
            return
        default:
            sync = failure("UNKNOWN_ACTION", "Unsupported native API")
        }
        complete(requestToken, sync ?? failure("UNKNOWN_ACTION", "Unsupported native API"), completion)
    }

    #if CRAFT_FEATURE_WALLET
    private static var walletPresenters: [String: CraftWalletPresenter] = [:]

    private static func presentWalletPass(
        _ pass: PKPass,
        requestToken: String,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        DispatchQueue.main.async {
            let presenter = CraftWalletPresenter { result in
                walletPresenters.removeValue(forKey: requestToken)
                completion(result)
            }
            guard let controller = PKAddPassesViewController(pass: pass), CraftPresenter.present(controller, from: nil) else {
                completion(failure("PRESENTATION_FAILED", "Wallet could not present its add-pass sheet"))
                return
            }
            controller.delegate = presenter
            walletPresenters[requestToken] = presenter
        }
    }
    #endif

    /// Read without consuming the token: final delivery owns its removal.
    static func isCancelled(_ requestToken: String) -> Bool {
        cancellationLock.lock()
        defer { cancellationLock.unlock() }
        return cancelledRequests.contains(requestToken)
    }

    static func cancel(requestToken: String) {
        cancellationLock.lock()
        cancelledRequests.insert(requestToken)
        #if CRAFT_PERMISSION_BIOMETRIC
        let context = biometricContexts.removeValue(forKey: requestToken)
        #endif
        let task = fetchTasks.removeValue(forKey: requestToken)
        fetchProgress.removeValue(forKey: requestToken)
        let export = videoExports.removeValue(forKey: requestToken)
        cancellationLock.unlock()
        export?.stop(CraftNativeActionError(code: "CANCELLED", message: "Video export cancelled"))
        #if CRAFT_PERMISSION_BIOMETRIC
        context?.invalidate()
        #endif
        task?.cancel()
        CraftNativeFiles.cancelPicker(requestToken: requestToken)
        #if CRAFT_PERMISSION_CAMERA
        CraftNativeQRScanner.cancel(requestToken: requestToken)
        #if CRAFT_FEATURE_ML
        CraftNativeCardScanner.cancel(requestToken: requestToken)
        #endif
        #endif
        #if CRAFT_PERMISSION_BLUETOOTH
        CraftBluetooth.shared.cancel(requestToken: requestToken)
        #endif
        #if CRAFT_FEATURE_HEART_RATE
        CraftHeartRate.shared.cancel(requestToken: requestToken)
        #endif
        CraftNativePasskeys.shared.cancel(requestToken: requestToken)
        CraftNativeShare.cancel(requestToken: requestToken)
        CraftNativePush.cancel(requestToken: requestToken)
        CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
    }

    /// `craft.files.exportVideo` (#595). Keyed by the request token like a
    /// fetch, so `API_CANCEL` and route teardown stop it and keep nothing.
    /// Progress goes out as `FILES_EXPORT_PROGRESS { id, progress }` when the
    /// options name a `progressId`.
    private static func exportVideo(
        requestToken: String,
        args: [Any],
        onProgress: (([String: Any]) -> Void)?,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        let path = (args.first as? [String: Any])?["path"] as? String ?? args.first as? String
        guard let path, let source = CraftNativeFiles.owned(path) else {
            complete(requestToken, failure("INVALID_ARGUMENT", "exportVideo takes a file from craft.files, such as pickVideo's"), completion)
            return
        }
        let options: CraftVideoExport.Options
        do { options = try CraftVideoExport.Options(args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]) }
        catch let error as CraftNativeActionError { complete(requestToken, .failure(error), completion); return }
        catch { complete(requestToken, failure("INVALID_ARGUMENT", error.localizedDescription), completion); return }
        let progressID = options.progressID
        let export = CraftVideoExport(source: source, options: options, progress: { fraction in
            guard !progressID.isEmpty else { return }
            onProgress?(["_event": "FILES_EXPORT_PROGRESS", "id": progressID, "progress": fraction])
        }, done: { result in
            cancellationLock.lock()
            videoExports.removeValue(forKey: requestToken)
            cancellationLock.unlock()
            complete(requestToken, result, completion, onCancel: {
                // A caller that cancelled never hears of these files.
                guard case .success(let value) = result, let value = value as? [String: Any] else { return }
                for key in ["video", "poster"] {
                    if let path = (value[key] as? [String: Any])?["path"] as? String { CraftNativeFiles.remove(path) }
                }
            })
        })
        cancellationLock.lock()
        let alreadyCancelled = cancelledRequests.contains(requestToken)
        if !alreadyCancelled { videoExports[requestToken] = export }
        cancellationLock.unlock()
        if alreadyCancelled { complete(requestToken, failure("CANCELLED", "Video export cancelled"), completion) }
        else { export.start() }
    }

    /// `fetch` for native screens: one URLSession data task per request, keyed
    /// by the request token so the bridge deadline, `API_CANCEL` and route
    /// teardown all cancel the transfer. Bodies are UTF-8 text both ways.
    private static func validateHTTPHeader(name: String, value: String) -> String? {
        if name.isEmpty || name.utf8.contains(where: { $0 <= 0x20 || $0 >= 0x7f || $0 == 0x3a }) {
            return "Invalid HTTP header name"
        }
        if value.utf8.contains(where: { $0 == 0x0d || $0 == 0x0a || $0 == 0x00 }) {
            return "Invalid HTTP header value"
        }
        return nil
    }

    private static func fetch(
        requestToken: String,
        args: [Any],
        onUploadProgress: (([String: Any]) -> Void)?,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        guard !isCancelled(requestToken) else {
            CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
            complete(requestToken, failure("CANCELLED", "Upload cancelled"), completion)
            return
        }
        CraftNativeFetchDiagnostics.shared.recordStartingURLSession(requestToken: requestToken, args: args)
        guard let options = args.first as? [String: Any],
              let address = options["url"] as? String,
              let url = URL(string: address),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else {
            complete(requestToken, failure("INVALID_ARGUMENT", "fetch needs an absolute http or https URL"), completion)
            return
        }
        let method = ((options["method"] as? String) ?? "GET").uppercased()
        guard !method.isEmpty, method.allSatisfy({ $0.isLetter && $0.isASCII }) else {
            complete(requestToken, failure("INVALID_ARGUMENT", "fetch method must be an HTTP token"), completion)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: fetchRequestTimeoutSeconds)
        request.httpMethod = method
        craftApplyFetchCredentials(options["credentials"], to: &request)
        if let headers = options["headers"] as? [String: Any] {
            for (name, value) in headers {
                guard let value = value as? String else {
                    complete(requestToken, failure("INVALID_ARGUMENT", "fetch header values must be strings"), completion)
                    return
                }
                if let problem = validateHTTPHeader(name: name, value: value) {
                    complete(requestToken, failure("INVALID_ARGUMENT", problem), completion)
                    return
                }
                request.setValue(value, forHTTPHeaderField: name)
            }
        }
        var uploadFile: URL?
        if let form = options["form"] as? [Any] {
            // A screen's FormData: text fields, and files craft.files made.
            guard method != "GET", method != "HEAD" else {
                complete(requestToken, failure("INVALID_ARGUMENT", "A GET or HEAD request cannot have a body"), completion)
                return
            }
            switch CraftNativeFiles.multipart(form) {
            case .failure(let error):
                complete(requestToken, .failure(error), completion)
                return
            case .success(let (file, boundary)):
                uploadFile = file
                request.timeoutInterval = craftNativeUploadIdleTimeoutSeconds
                request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            }
        } else if let body = options["body"] as? String {
            guard method != "GET", method != "HEAD" else {
                complete(requestToken, failure("INVALID_ARGUMENT", "A GET or HEAD request cannot have a body"), completion)
                return
            }
            request.httpBody = Data(body.utf8)
        } else if let body = options["body"], !(body is NSNull) {
            complete(requestToken, failure("INVALID_ARGUMENT", "fetch body must be a string"), completion)
            return
        }

        let backgroundTime = uploadFile.map { _ in CraftUploadBackgroundTime(name: "craft.upload") }
        let responseHandler: (Data?, URLResponse?, Error?, Bool, Bool, Bool) -> Void = { data, response, error, tooLarge, redirectBlocked, tooManyRedirects in
            backgroundTime?.finish()
            if let uploadFile { CraftNativeFiles.remove(uploadFile.path) }
            cancellationLock.lock()
            fetchTasks.removeValue(forKey: requestToken)
            fetchProgress.removeValue(forKey: requestToken)
            cancellationLock.unlock()
            if tooLarge {
                CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
                complete(requestToken, failure("RESPONSE_TOO_LARGE", "fetch responses are limited to \(craftNativeFetchMaxResponseBytes) bytes"), completion)
                return
            }
            if tooManyRedirects {
                CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
                complete(requestToken, failure("NETWORK_ERROR", "Too many redirects"), completion)
                return
            }
            if redirectBlocked {
                CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
                complete(requestToken, failure("NETWORK_ERROR", "Blocked or invalid redirect target"), completion)
                return
            }
            if let error = error {
                if backgroundTime?.expired == true {
                    CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
                    complete(requestToken, failure("BACKGROUND_EXPIRED", "iOS suspended the app before the upload finished"), completion)
                    return
                }
                let urlError = error as? URLError
                let code = urlError?.code == .timedOut ? "TIMEOUT" : "NETWORK_ERROR"
                if urlError?.code == .timedOut {
                    let record = CraftNativeFetchDiagnostics.shared.recordTimeout(
                        requestToken: requestToken,
                        trigger: "url_session_timeout",
                        urlErrorCode: urlError?.code.rawValue
                    )
                    #if CRAFT_FEATURE_CRASH_REPORTING
                    if record == nil {
                        CraftCrashReporter.shared.requestFailed(method: method, url: url, status: nil, error: code)
                    }
                    #endif
                    let message = record.map { "\(error.localizedDescription) (\($0.summary))" } ?? error.localizedDescription
                    complete(requestToken, failure(code, message), completion)
                    return
                }
                #if CRAFT_FEATURE_CRASH_REPORTING
                if urlError?.code != .cancelled {
                    CraftCrashReporter.shared.requestFailed(method: method, url: url, status: nil, error: code)
                }
                #endif
                CraftNativeFetchDiagnostics.shared.recordURLSessionCompleted(
                    requestToken: requestToken,
                    httpStatus: nil,
                    responseBytes: nil,
                    urlErrorCode: urlError?.code.rawValue ?? (error as NSError).code,
                    cancelled: urlError?.code == .cancelled
                )
                complete(requestToken, failure(code, error.localizedDescription), completion)
                return
            }
            let httpResponse = response as? HTTPURLResponse
            let body = data ?? Data()
            CraftNativeFetchDiagnostics.shared.recordURLSessionCompleted(
                requestToken: requestToken,
                httpStatus: httpResponse?.statusCode,
                responseBytes: body.count,
                urlErrorCode: nil,
                cancelled: false
            )
            #if CRAFT_FEATURE_CRASH_REPORTING
            if let http = httpResponse, http.statusCode >= 400 {
                CraftCrashReporter.shared.requestFailed(method: method, url: url, status: http.statusCode, error: nil)
            }
            #endif
            guard let http = httpResponse else {
                complete(requestToken, failure("NETWORK_ERROR", "fetch received a response that is not HTTP"), completion)
                return
            }
            guard body.count <= craftNativeFetchMaxResponseBytes else {
                complete(requestToken, failure("RESPONSE_TOO_LARGE", "fetch responses are limited to \(craftNativeFetchMaxResponseBytes) bytes"), completion)
                return
            }
            var headers: [String: String] = [:]
            for (name, value) in http.allHeaderFields {
                headers[String(describing: name).lowercased()] = String(describing: value)
            }
            complete(requestToken, .success([
                "url": http.url?.absoluteString ?? address,
                "status": http.statusCode,
                "statusText": HTTPURLResponse.localizedString(forStatusCode: http.statusCode),
                "headers": headers,
                "redirected": http.url.map { $0 != url } ?? false,
                "body": String(decoding: body, as: UTF8.self),
            ]), completion)
        }
        let task: URLSessionTask = uploadFile.map { uploadSession.uploadTask(with: request, fromFile: $0) }
            ?? fetchSession.dataTask(with: request)
        fetchDelegate.register(task: task, maxBytes: craftNativeFetchMaxResponseBytes, completion: responseHandler)
        backgroundTime?.watch(task)
        let uploadID = options["uploadProgressId"] as? String ?? ""
        let expectedBytes = uploadFile.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }.map { Int64($0) } ?? Int64(request.httpBody?.count ?? 0)
        let observation = !uploadID.isEmpty && onUploadProgress != nil ? task.observe(\.countOfBytesSent, options: [.initial, .new]) { task, _ in
            let total = max(task.countOfBytesExpectedToSend, expectedBytes)
            guard total > 0 else { return }
            onUploadProgress?(["id": uploadID, "loaded": min(max(0, task.countOfBytesSent), total), "total": total])
        } : nil
        cancellationLock.lock()
        let alreadyCancelled = cancelledRequests.contains(requestToken)
        if !alreadyCancelled { fetchTasks[requestToken] = task; fetchProgress[requestToken] = observation }
        cancellationLock.unlock()
        if !alreadyCancelled {
            CraftNativeFetchDiagnostics.shared.recordWaitingForURLSession(requestToken: requestToken, task: task)
            task.resume()
        }
        else {
            fetchDelegate.unregister(task: task)
            CraftNativeFetchDiagnostics.shared.discard(requestToken: requestToken)
            backgroundTime?.finish()
            if let uploadFile { CraftNativeFiles.remove(uploadFile.path) }
            complete(requestToken, failure("CANCELLED", "Upload cancelled"), completion)
        }
    }

    /// `craft.files.download`: a GET straight to a file made here (for the
    /// share sheet), with the screen's headers, so a large file never passes
    /// through JavaScriptCore. A refused answer (not 2xx) keeps no file and
    /// hands back its status and the start of its body. Cancelled like fetch.
    private static func download(
        requestToken: String,
        args: [Any],
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        guard let rawAddress = args.first as? String,
              let url = URL(string: rawAddress.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else {
            complete(requestToken, failure("INVALID_ARGUMENT", "files.download needs an absolute http or https URL"), completion)
            return
        }
        let options = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
        var maxBytes = CraftNativeFiles.defaultDownloadMaxBytes
        if let rawLimit = options["maxBytes"], !(rawLimit is NSNull) {
            guard let number = craftNativeNumber(rawLimit),
                  number.doubleValue.isFinite,
                  number.doubleValue > 0,
                  number.doubleValue.rounded() == number.doubleValue,
                  number.doubleValue <= Double(Int64.max) else {
                complete(requestToken, failure("INVALID_ARGUMENT", "files.download maxBytes must be a positive integer"), completion)
                return
            }
            maxBytes = min(Int64(number.doubleValue), CraftNativeFiles.defaultDownloadMaxBytes)
        }
        var request = URLRequest(url: url, timeoutInterval: craftNativeFetchTimeoutSeconds)
        request.httpMethod = "GET"
        if let headers = options["headers"] as? [String: Any] {
            for (name, value) in headers {
                guard let value = value as? String else {
                    complete(requestToken, failure("INVALID_ARGUMENT", "files.download header values must be strings"), completion)
                    return
                }
                if let problem = validateHTTPHeader(name: name, value: value) {
                    complete(requestToken, failure("INVALID_ARGUMENT", problem), completion)
                    return
                }
                request.setValue(value, forHTTPHeaderField: name)
            }
        }
        let name = options["name"] as? String
        let task = fetchSession.downloadTask(with: request)
        fetchDelegate.registerDownload(task: task, maxBytes: maxBytes, name: name) { result, response, error, tooLarge, redirectBlocked, tooManyRedirects in
            cancellationLock.lock()
            fetchTasks.removeValue(forKey: requestToken)
            cancellationLock.unlock()
            if tooLarge {
                complete(requestToken, failure("RESPONSE_TOO_LARGE", "File downloads are limited to \(maxBytes) bytes"), completion)
                return
            }
            if tooManyRedirects {
                complete(requestToken, failure("NETWORK_ERROR", "Too many redirects"), completion)
                return
            }
            if redirectBlocked {
                complete(requestToken, failure("NETWORK_ERROR", "Blocked or invalid redirect target"), completion)
                return
            }
            if let error = error {
                let code = (error as? URLError)?.code == .timedOut ? "TIMEOUT" : "NETWORK_ERROR"
                complete(requestToken, failure(code, error.localizedDescription), completion)
                return
            }
            if let result {
                completeFile(requestToken, result, completion)
                return
            }
            guard let http = response as? HTTPURLResponse else {
                complete(requestToken, failure("NETWORK_ERROR", "files.download received a response that is not HTTP"), completion)
                return
            }
            complete(requestToken, .success(CraftNativeFiles.refusedDownload(at: nil, response: http)), completion)
        }
        cancellationLock.lock()
        let alreadyCancelled = cancelledRequests.contains(requestToken)
        if !alreadyCancelled { fetchTasks[requestToken] = task }
        cancellationLock.unlock()
        if !alreadyCancelled {
            task.resume()
        } else {
            fetchDelegate.unregisterDownload(task: task)
            complete(requestToken, failure("CANCELLED", "Download cancelled"), completion)
        }
    }

    /// `craft.media.keep`: the file at an address kept on the phone for
    /// offline, fetched once (a copy already there answers at once, and two
    /// screens asking at the same time share one download). A refused answer
    /// (not 2xx) keeps nothing and says its status. Cancelled like fetch.
    ///
    /// `cellular: false` keeps it off a metered connection (cellular, a
    /// personal hotspot, Low Data Mode). The download runs on a background
    /// session (CraftNativeMediaTransfers), so it carries on while the app is
    /// suspended or closed. When the phone cannot fetch it now (no
    /// connection, or only a metered one for a Wi-Fi-only keep) the answer is
    /// `{ ok: false, reason: "offline" | "cellular", queued: true }` straight
    /// away, so the screen can say it is waiting rather than failing, and the
    /// transfer finishes with iOS when it can. A copy already kept still
    /// answers, whatever the connection.
    private static func keepMedia(
        requestToken: String,
        args: [Any],
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        guard let rawSource = args.first as? String,
              case let source = rawSource.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: source),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host?.isEmpty == false else {
            complete(requestToken, failure("INVALID_ARGUMENT", "media.keep needs an absolute http or https URL"), completion)
            return
        }
        let options = args.count > 1 ? args[1] as? [String: Any] ?? [:] : [:]
        let address = CraftNativeMedia.identity(source, options: options)
        if let kept = CraftNativeMedia.local(address) {
            complete(requestToken, .success(CraftNativeMedia.describe(address, kept)), completion)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: craftNativeFetchTimeoutSeconds)
        request.httpMethod = "GET"
        if let headers = options["headers"] as? [String: Any] {
            for (name, value) in headers {
                guard let value = value as? String else {
                    complete(requestToken, failure("INVALID_ARGUMENT", "media.keep header values must be strings"), completion)
                    return
                }
                if let problem = validateHTTPHeader(name: name, value: value) {
                    complete(requestToken, failure("INVALID_ARGUMENT", problem), completion)
                    return
                }
                request.setValue(value, forHTTPHeaderField: name)
            }
        }
        let wifiOnly = options["cellular"] as? Bool == false
        if wifiOnly {
            request.allowsExpensiveNetworkAccess = false
            request.allowsConstrainedNetworkAccess = false
        }
        let answer: (Result<Any, CraftNativeActionError>) -> Void = { result in
            cancellationLock.lock()
            fetchTasks.removeValue(forKey: requestToken)
            cancellationLock.unlock()
            complete(requestToken, result, completion)
        }
        guard let flight = CraftNativeMedia.begin(address, answer) else { return }
        cancellationLock.lock()
        let alreadyCancelled = cancelledRequests.contains(requestToken)
        cancellationLock.unlock()
        if alreadyCancelled {
            CraftNativeMedia.finish(address, flight: flight, failure("CANCELLED", "media.keep was cancelled"))
            return
        }
        // On the app's background session (CraftNativeMediaTransfers): it
        // carries on while the app is suspended, and a keep the phone cannot
        // fetch now is answered at once while its transfer waits with iOS.
        guard let ownership = CraftNativeMedia.ownershipStamp(address, flight: flight) else { return }
        let task = CraftNativeMediaTransfers.shared.start(request, address: address, flight: flight, ownership: ownership, wifiOnly: wifiOnly)
        cancellationLock.lock()
        // Unless it answered already (a queued transfer, or an instant failure).
        if CraftNativeMedia.isWaiting(address, flight: flight) { fetchTasks[requestToken] = task }
        cancellationLock.unlock()
    }

    private static func claimInitialDeepLink(_ url: URL?, isAppScript: Bool) -> URL? {
        cancellationLock.lock()
        defer { cancellationLock.unlock() }
        // The headless app needs the launch intent for authentication policy.
        // It must not consume the visible navigator's independent handoff.
        if isAppScript {
            guard !appInitialDeepLinkClaimed else { return nil }
            appInitialDeepLinkClaimed = true
            return url
        }
        guard !initialDeepLinkClaimed else { return nil }
        initialDeepLinkClaimed = true
        return url
    }

    /// Delivery boundary for newly owned files from pickers, writes and downloads.
    static func completeFile(
        _ requestToken: String,
        _ result: Result<Any, CraftNativeActionError>,
        _ completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        complete(requestToken, result, completion, onCancel: {
            // A cancelled caller never receives these descriptors and cannot
            // remove them itself. Only discard newly created, app-owned files;
            // persistent media-cache results use the ordinary completion path.
            guard case .success(let value) = result else { return }
            let files = (value as? [[String: Any]]) ?? (value as? [String: Any]).map { [$0] } ?? []
            for file in files {
                if let path = file["path"] as? String { CraftNativeFiles.remove(path) }
            }
        })
    }

    private static func complete(
        _ requestToken: String,
        _ result: Result<Any, CraftNativeActionError>,
        _ completion: @escaping (Result<Any, CraftNativeActionError>) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        DispatchQueue.main.async {
            cancellationLock.lock()
            let cancelled = cancelledRequests.remove(requestToken) != nil
            cancellationLock.unlock()
            if cancelled { onCancel?() }
            else { completion(result) }
        }
    }

    private static func shortcuts(method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        if method == "clear" {
            guard args.isEmpty else { return failure("INVALID_ARGUMENT", "Shortcuts.clear takes no arguments") }
            UIApplication.shared.shortcutItems = nil
            return .success(true)
        }
        guard method == "set" else { return failure("UNSUPPORTED_METHOD", "Unknown Shortcuts method") }
        guard args.count == 1, let items = args.first as? [[String: Any]], items.count <= 4 else {
            return failure("INVALID_ARGUMENT", "Shortcuts.set needs a list of at most four shortcuts")
        }
        var types = Set<String>()
        var shortcuts: [UIApplicationShortcutItem] = []
        for item in items {
            guard let type = item["type"] as? String, !type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let title = item["title"] as? String, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  types.insert(type).inserted else {
                return failure("INVALID_ARGUMENT", "Every shortcut needs a unique type and a non-empty title")
            }
            for name in ["subtitle", "iconName"] where item[name] != nil {
                guard item[name] is String else { return failure("INVALID_ARGUMENT", "Shortcut \(name) must be a string") }
            }
            var userInfo: [String: NSSecureCoding]?
            if let raw = item["userInfo"] {
                guard let info = raw as? [String: Any], PropertyListSerialization.propertyList(info, isValidFor: .binary),
                      let secure = info as? [String: NSSecureCoding] else {
                    return failure("INVALID_ARGUMENT", "Shortcut userInfo must contain property-list values")
                }
                userInfo = secure
            }
            shortcuts.append(UIApplicationShortcutItem(type: type, localizedTitle: title,
                localizedSubtitle: item["subtitle"] as? String,
                icon: (item["iconName"] as? String).map { UIApplicationShortcutIcon(systemImageName: $0) }, userInfo: userInfo))
        }
        // Validate the whole list before replacing the previously valid menu.
        UIApplication.shared.shortcutItems = shortcuts
        return .success(["count": shortcuts.count])
    }

    private static func storage(method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        do {
            if method == "clear" { try CraftPersistentStorage.clear(prefix: storagePrefix); return .success(true) }
            if method == "keys" { return .success(try CraftPersistentStorage.keys(prefix: storagePrefix)) }
            guard let key = validKey(args.first) else { return failure("INVALID_ARGUMENT", "Storage needs a non-empty key") }
            switch method {
            case "get":
                guard let data = try CraftPersistentStorage.get(key, prefix: storagePrefix) else { return .success(NSNull()) }
                return .success(try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed))
            case "set":
                guard args.count == 2 else { return failure("INVALID_ARGUMENT", "Storage.set needs a key and value") }
                let data = try JSONSerialization.data(withJSONObject: args[1], options: .fragmentsAllowed)
                try CraftPersistentStorage.set(key, data: data, prefix: storagePrefix)
                return .success(true)
            case "compareAndSet":
                guard args.count == 3 else { return failure("INVALID_ARGUMENT", "Storage.compareAndSet needs a key, expected value and next value") }
                return .success(try CraftPersistentStorage.compareAndSet(key, expected: args[1], value: args[2], prefix: storagePrefix))
            case "setIfAbsent":
                guard args.count == 2 else { return failure("INVALID_ARGUMENT", "Storage.setIfAbsent needs a key and value") }
                return .success(try CraftPersistentStorage.setIfAbsent(key, value: args[1], prefix: storagePrefix))
            case "remove":
                try CraftPersistentStorage.set(key, data: nil, prefix: storagePrefix)
                return .success(true)
            default: return failure("UNKNOWN_ACTION", "Unsupported Storage method")
            }
        } catch let error as CraftNativeActionError { return .failure(error) }
        catch { return failure("STORAGE_ERROR", "Storage could not persist or read its value") }
    }

    private static var secureStorageService: String {
        "\(Bundle.main.bundleIdentifier ?? "dev.craft.native").native.secure"
    }
    private static let legacySecureStorageService = "dev.craft.native.secure"

    private static func secureStorage(method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        let service = secureStorageService
        let legacyService = legacySecureStorageService
        if method == "clear" {
            let scopedStatus = SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
            let legacyStatus = service == legacyService
                ? errSecItemNotFound
                : SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: legacyService] as CFDictionary)
            // And the page's unserviced items from before the split, which
            // getSync and the session still fall back to until migrated.
            let unservicedOk = CraftSecureItems.deleteLegacy(account: nil)
            CraftKeychain.forget(account: nil)
            let scopedOk = scopedStatus == errSecSuccess || scopedStatus == errSecItemNotFound
            let legacyOk = legacyStatus == errSecSuccess || legacyStatus == errSecItemNotFound
            guard scopedOk && legacyOk && unservicedOk else {
                return failure("SECURE_STORAGE_ERROR", "Secure storage could not be cleared")
            }
            return .success(true)
        }
        guard let key = validKey(args.first) else { return failure("INVALID_ARGUMENT", "Secure storage needs a non-empty key") }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        let legacyBase: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: key,
        ]
        switch method {
        case "set":
            guard args.count == 2, let value = args[1] as? String else {
                return failure("INVALID_ARGUMENT", "SecureStorage.set needs a key and string value")
            }
            let encoded = Data(value.utf8)
            let attrs: [String: Any] = [
                kSecValueData as String: encoded,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            var status = SecItemUpdate(base as CFDictionary, attrs as CFDictionary)
            if status == errSecItemNotFound {
                var query = base
                query[kSecValueData as String] = encoded
                query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                status = SecItemAdd(query as CFDictionary, nil)
            }
            if status == errSecSuccess && service != legacyService {
                _ = SecItemDelete(legacyBase as CFDictionary)
            }
            CraftKeychain.forget(account: key)
            return status == errSecSuccess ? .success(true) : failure("SECURE_STORAGE_ERROR", "Secure storage could not be written (\(status))")
        case "setIfAbsent":
            // #612: true when this call created the item, false when one was
            // already there. The Keychain refuses a duplicate add itself, so
            // two screens (or the app and an extension) racing on a fresh key
            // get one true between them, and the item that was there keeps
            // its value and its protection class untouched.
            guard args.count == 2, let value = args[1] as? String else {
                return failure("INVALID_ARGUMENT", "SecureStorage.setIfAbsent needs a key and string value")
            }
            if service != legacyService {
                var legacyCheck = legacyBase
                legacyCheck[kSecMatchLimit as String] = kSecMatchLimitOne
                if SecItemCopyMatching(legacyCheck as CFDictionary, nil) == errSecSuccess {
                    return .success(false)
                }
            }
            var query = base
            query[kSecValueData as String] = Data(value.utf8)
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let status = SecItemAdd(query as CFDictionary, nil)
            CraftKeychain.forget(account: key)
            if status == errSecDuplicateItem { return .success(false) }
            return status == errSecSuccess ? .success(true) : failure("SECURE_STORAGE_ERROR", "Secure storage could not be written (\(status))")
        case "get":
            // A failed read is not remembered: it is answered as a failure,
            // and the next read asks the Keychain again.
            var failed = false
            let value = CraftKeychain.value(account: key, service: service) { () -> String? in
                for candidate in (service == legacyService ? [base] : [base, legacyBase]) {
                    var query = candidate
                    query[kSecReturnData as String] = true
                    query[kSecMatchLimit as String] = kSecMatchLimitOne
                    var result: AnyObject?
                    let status = SecItemCopyMatching(query as CFDictionary, &result)
                    if status == errSecItemNotFound { continue }
                    guard status == errSecSuccess, let data = result as? Data else {
                        failed = true
                        return nil
                    }
                    return String(decoding: data, as: UTF8.self)
                }
                return nil
            }
            if failed {
                CraftKeychain.forget(account: key)
                return failure("SECURE_STORAGE_ERROR", "Secure storage could not be read")
            }
            return .success(value.map { $0 as Any } ?? NSNull())
        case "remove":
            let status = SecItemDelete(base as CFDictionary)
            let legacyStatus = service == legacyService ? errSecItemNotFound : SecItemDelete(legacyBase as CFDictionary)
            let unservicedOk = CraftSecureItems.deleteLegacy(account: key)
            CraftKeychain.forget(account: key)
            let ok = (status == errSecSuccess || status == errSecItemNotFound)
                && (legacyStatus == errSecSuccess || legacyStatus == errSecItemNotFound)
                && unservicedOk
            return ok ? .success(true) : failure("SECURE_STORAGE_ERROR", "Secure storage could not be removed")
        default:
            return failure("UNKNOWN_ACTION", "Unsupported SecureStorage method")
        }
    }

    #if CRAFT_PERMISSION_BIOMETRIC
    private static func biometricContext() -> LAContext {
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        return context
    }
    #endif

    private static func biometricAvailable() -> Bool {
        #if CRAFT_PERMISSION_BIOMETRIC
        return biometricContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        #else
        return false
        #endif
    }

    private static func biometricType() -> String {
        #if CRAFT_PERMISSION_BIOMETRIC
        let context = biometricContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "faceId"
        case .touchID: return "touchId"
        default: return "none"
        }
        #else
        return "none"
        #endif
    }

    private static func authenticate(
        requestToken: String,
        args: [Any],
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        let reason = (args.first as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Authenticate to continue"
        #if CRAFT_PERMISSION_BIOMETRIC
        let context = biometricContext()
        cancellationLock.lock()
        biometricContexts[requestToken] = context
        cancellationLock.unlock()
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { result, error in
            cancellationLock.lock()
            biometricContexts.removeValue(forKey: requestToken)
            cancellationLock.unlock()
            if result { complete(requestToken, .success(true), completion) }
            else { complete(requestToken, failure("AUTHENTICATION_FAILED", error?.localizedDescription ?? "Biometric authentication failed"), completion) }
        }
        #else
        complete(requestToken, failure("CAPABILITY_DISABLED", "Biometrics were not enabled when this app was built"), completion)
        #endif
    }

    /// A credential only a face or finger releases (#564), in its own
    /// Keychain service: see CraftBiometricVault. A read is the person's to
    /// answer, so the bridge never times it out, and a screen that goes away
    /// takes its prompt with it (`cancel`).
    private static func credential(
        method: String,
        requestToken: String,
        args: [Any],
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        guard let key = validKey(args.first) else {
            complete(requestToken, failure("INVALID_ARGUMENT", "A biometric credential needs a non-empty key"), completion)
            return
        }
        CraftBiometricVault.queue.async {
            switch method {
            case "hasCredential":
                complete(requestToken, vaultResult(CraftBiometricVault.has(key: key)), completion)
            case "deleteCredential":
                complete(requestToken, vaultResult(CraftBiometricVault.delete(key: key)), completion)
            #if CRAFT_PERMISSION_BIOMETRIC
            case "storeCredential":
                guard args.count == 2, let value = args[1] as? String else {
                    complete(requestToken, failure("INVALID_ARGUMENT", "storeCredential needs a key and a string value"), completion)
                    return
                }
                complete(requestToken, vaultResult(CraftBiometricVault.store(key: key, value: value)), completion)
            case "getCredential":
                let context = biometricContext()
                context.localizedReason = (args.count > 1 ? args[1] as? String : nil).flatMap { $0.isEmpty ? nil : $0 } ?? "Sign in"
                cancellationLock.lock()
                let cancelled = cancelledRequests.contains(requestToken)
                if !cancelled { biometricContexts[requestToken] = context }
                cancellationLock.unlock()
                guard !cancelled else { complete(requestToken, .success(NSNull()), completion); return }
                let result = CraftBiometricVault.read(key: key, context: context)
                cancellationLock.lock()
                biometricContexts.removeValue(forKey: requestToken)
                cancellationLock.unlock()
                complete(requestToken, vaultResult(result.map { $0.map { $0 as Any } ?? NSNull() }), completion)
            #endif
            default:
                complete(requestToken, failure("CAPABILITY_DISABLED", "Biometrics were not enabled when this app was built"), completion)
            }
        }
    }

    private static func vaultResult<T>(_ result: Result<T, CraftBiometricVault.Failure>) -> Result<Any, CraftNativeActionError> {
        switch result {
        case .success(let value): return .success(value)
        case .failure(let reason): return failure(reason.code, reason.message)
        }
    }

    /// A screen has gone. A transaction it began and never finished is rolled
    /// back.
    ///
    /// The database is one connection shared by every screen, and a
    /// transaction left open on it does not end with the screen that began
    /// it: every later write joins it, reads back as written, and is gone
    /// when the process exits, since nobody is left to commit; every later
    /// `beginTransaction` is refused. Rolling back loses what the closed
    /// screen had not committed, which is what closing mid-transaction means,
    /// and gives every later write its own fate back. Queued behind whatever
    /// that screen had already asked for.
    static func endScope(_ scope: String) {
        #if CRAFT_FEATURE_DATABASE
        databaseQueue.async {
            guard transactionScope == scope else { return }
            transactionScope = nil
            guard let database, sqlite3_get_autocommit(database) == 0 else { return }
            _ = execute(sql: "ROLLBACK", params: [])
        }
        #endif
    }

    /// Which screen's transaction is open, read off the database around each
    /// call rather than off the method's name, so a `BEGIN` sent through
    /// `execute` is owned like one sent through `beginTransaction`: a call
    /// that leaves a transaction open where there was none began it, and one
    /// that leaves none ended it. The scope is the part of a request token
    /// before its last `/`. Only touched on `databaseQueue`.
    private static var transactionScope: String?

    private static func database(requestToken: String, method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        #if CRAFT_FEATURE_DATABASE
        let before = database.map { sqlite3_get_autocommit($0) == 0 } ?? false
        let answer = databaseCall(method: method, args: args)
        let after = database.map { sqlite3_get_autocommit($0) == 0 } ?? false
        if after && !before {
            transactionScope = requestToken.range(of: "/", options: .backwards).map { String(requestToken[..<$0.lowerBound]) } ?? ""
        } else if !after {
            transactionScope = nil
        }
        return answer
        #else
        return failure("CAPABILITY_DISABLED", "Local database is disabled")
        #endif
    }

    #if CRAFT_FEATURE_DATABASE
    private static func databaseCall(method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        guard openDatabase() else { return failure("DATABASE_ERROR", "Could not open the local database") }
        switch method {
        case "execute":
            guard let sql = args.first as? String, !sql.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return failure("INVALID_ARGUMENT", "Database.execute needs a SQL statement")
            }
            return execute(sql: sql, params: args.count > 1 ? args[1] as? [Any] ?? [] : [])
        case "query":
            guard let sql = args.first as? String, !sql.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return failure("INVALID_ARGUMENT", "Database.query needs a SQL statement")
            }
            return query(sql: sql, params: args.count > 1 ? args[1] as? [Any] ?? [] : [])
        case "beginTransaction": return transaction(sql: "BEGIN TRANSACTION")
        case "commit": return transaction(sql: "COMMIT")
        case "rollback": return transaction(sql: "ROLLBACK")
        default: return failure("UNKNOWN_ACTION", "Unsupported Database method")
        }
    }

    private static func transaction(sql: String) -> Result<Any, CraftNativeActionError> {
        switch execute(sql: sql, params: []) {
        case .success: return .success(true)
        case .failure(let error): return .failure(error)
        }
    }

    private static func openDatabase() -> Bool {
        if database != nil { return true }
        guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return false }
        do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) } catch { return false }
        var dbURL = directory.appendingPathComponent("craft-native.sqlite")
        let path = dbURL.path
        var handle: OpaquePointer?
        if sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK || handle == nil {
            if let handle { sqlite3_close_v2(handle) }
            database = nil
            return false
        }
        guard let handle else { return false }
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? dbURL.setResourceValues(resourceValues)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: path)
        sqlite3_exec(handle, "PRAGMA journal_mode=WAL;", nil, nil, nil)
        sqlite3_exec(handle, "PRAGMA trusted_schema=OFF; PRAGMA cell_size_check=ON;", nil, nil, nil)
        sqlite3_busy_timeout(handle, 5_000)
        sqlite3_limit(handle, SQLITE_LIMIT_ATTACHED, 0)
        sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024)
        sqlite3_limit(handle, SQLITE_LIMIT_EXPR_DEPTH, 128)
        sqlite3_set_authorizer(handle, { _, actionCode, arg1, _, _, _ in
            if actionCode == SQLITE_ATTACH || actionCode == SQLITE_DETACH { return SQLITE_DENY }
            if actionCode == SQLITE_PRAGMA, let arg1, strcasecmp(arg1, "writable_schema") == 0 { return SQLITE_DENY }
            return SQLITE_OK
        }, nil)
        database = handle
        return true
    }

    private static func bind(_ params: [Any], to statement: OpaquePointer?) -> Bool {
        for (offset, value) in params.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch value {
            case is NSNull: code = sqlite3_bind_null(statement, index)
            case let string as String: code = sqlite3_bind_text(statement, index, string, -1, sqliteTransient)
            case let number as NSNumber:
                if CFGetTypeID(number) == CFBooleanGetTypeID() {
                    code = sqlite3_bind_int64(statement, index, number.boolValue ? 1 : 0)
                } else if number.doubleValue.rounded() == number.doubleValue {
                    code = sqlite3_bind_int64(statement, index, number.int64Value)
                } else {
                    code = sqlite3_bind_double(statement, index, number.doubleValue)
                }
            default: return false
            }
            if code != SQLITE_OK { return false }
        }
        return true
    }

    private static func execute(sql: String, params: [Any]) -> Result<Any, CraftNativeActionError> {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return databaseFailure() }
        defer { sqlite3_finalize(statement) }
        guard bind(params, to: statement) else { return failure("INVALID_ARGUMENT", "Database parameters must be strings, numbers, booleans, or null") }
        guard sqlite3_step(statement) == SQLITE_DONE else { return databaseFailure() }
        return .success(["rowsAffected": Int(sqlite3_changes(database)), "lastInsertId": Int(sqlite3_last_insert_rowid(database))])
    }

    private static func query(sql: String, params: [Any]) -> Result<Any, CraftNativeActionError> {
        let maxQueryRows = 10_000
        let maxQueryBytes = 16 * 1024 * 1024
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return databaseFailure() }
        defer { sqlite3_finalize(statement) }
        guard bind(params, to: statement) else { return failure("INVALID_ARGUMENT", "Database parameters must be strings, numbers, booleans, or null") }
        var rows: [[String: Any]] = []
        var totalBytes = 2
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return .success(rows) }
            guard step == SQLITE_ROW else { return databaseFailure() }
            if rows.count >= maxQueryRows {
                return failure("DATABASE_ERROR", "Database query exceeded maximum of \(maxQueryRows) rows")
            }
            var row: [String: Any] = [:]
            var rowBytes = 2
            for column in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, column))
                rowBytes += name.utf8.count + 4
                switch sqlite3_column_type(statement, column) {
                case SQLITE_INTEGER:
                    row[name] = Int(sqlite3_column_int64(statement, column))
                    rowBytes += 20
                case SQLITE_FLOAT:
                    row[name] = sqlite3_column_double(statement, column)
                    rowBytes += 24
                case SQLITE_TEXT:
                    let text = sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
                    row[name] = text
                    rowBytes += text.utf8.count + 2
                case SQLITE_BLOB:
                    let length = Int(sqlite3_column_bytes(statement, column))
                    let encoded = sqlite3_column_blob(statement, column).map { Data(bytes: $0, count: length).base64EncodedString() } ?? ""
                    row[name] = encoded
                    rowBytes += encoded.utf8.count + 2
                default:
                    row[name] = NSNull()
                    rowBytes += 4
                }
            }
            totalBytes += rowBytes + 1
            if totalBytes > maxQueryBytes {
                return failure("DATABASE_ERROR", "Database query result exceeded maximum of \(maxQueryBytes) bytes")
            }
            rows.append(row)
        }
    }

    private static func databaseFailure() -> Result<Any, CraftNativeActionError> {
        let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "Database unavailable"
        return failure("DATABASE_ERROR", message)
    }
    #endif

    static func notifications(
        requestToken: String,
        method: String,
        args: [Any],
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void,
        authorize: (@escaping (Bool, Error?) -> Void) -> Void = {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge], completionHandler: $0)
        },
        submit: @escaping (UNNotificationRequest, @escaping (Error?) -> Void) -> Void = {
            UNUserNotificationCenter.current().add($0, withCompletionHandler: $1)
        }
    ) {
        let center = UNUserNotificationCenter.current()
        switch method {
        case "cancel":
            guard let id = validKey(args.first) else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Notifications.cancel needs an id"), completion)
                return
            }
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.removeDeliveredNotifications(withIdentifiers: [id])
            complete(requestToken, .success(true), completion)
        case "cancelAll":
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            complete(requestToken, .success(true), completion)
        case "pending":
            center.getPendingNotificationRequests { requests in
                complete(requestToken, .success(requests.map { request in
                    ["id": request.identifier, "title": request.content.title, "body": request.content.body]
                }), completion)
            }
        case "schedule":
            guard !isCancelled(requestToken) else {
                complete(requestToken, failure("CANCELLED", "Notification request cancelled"), completion)
                return
            }
            guard let value = args.first as? [String: Any], let title = value["title"] as? String, !title.isEmpty else {
                complete(requestToken, failure("INVALID_ARGUMENT", "Notifications.schedule needs a title"), completion)
                return
            }
            let content = UNMutableNotificationContent()
            let files: CraftNotificationAttachments
            do {
                try CraftNotificationCategory.apply(value, to: content)
                files = try CraftNotificationAttachments(value["attachments"])
                content.attachments = files.attachments
            } catch {
                complete(requestToken, failure("INVALID_ARGUMENT", error.localizedDescription), completion)
                return
            }
            authorize { granted, authorizationError in
                guard !isCancelled(requestToken) else {
                    files.cleanup()
                    complete(requestToken, failure("CANCELLED", "Notification request cancelled"), completion)
                    return
                }
                guard authorizationError == nil, granted else {
                    files.cleanup()
                    complete(requestToken, failure("PERMISSION_DENIED", authorizationError?.localizedDescription ?? "Notification permission denied"), completion)
                    return
                }
                content.title = title
                content.body = value["body"] as? String ?? ""
                if let data = value["data"] as? [String: Any] { content.userInfo = data }
                if let badge = craftNativeNumber(value["badge"]),
                   badge.doubleValue.isFinite,
                   badge.doubleValue >= 0,
                   badge.doubleValue.rounded() == badge.doubleValue {
                    content.badge = badge
                }
                let id = (value["id"] as? String).flatMap { validKey($0) } ?? UUID().uuidString
                let delay = craftNativeNumber(value["delay"]).map { $0.doubleValue }.flatMap { $0.isFinite ? $0 : nil }
                let trigger = delay.map { UNTimeIntervalNotificationTrigger(timeInterval: max($0 / 1_000, 1), repeats: false) }
                files.schedule(UNNotificationRequest(identifier: id, content: content, trigger: trigger), submit: submit) { addError in
                    if let addError = addError {
                        complete(requestToken, failure("NOTIFICATION_ERROR", addError.localizedDescription), completion)
                    } else {
                        complete(requestToken, .success(id), completion)
                    }
                }
            }
        default:
            complete(requestToken, failure("UNKNOWN_ACTION", "Unsupported Notifications method"), completion)
        }
    }

    /// Set the app icon badge without requesting notification authorization.
    /// Native screens use this same permission-free path as the page bridge.
    private static func setBadgeCount(
        _ count: Int,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        DispatchQueue.main.async {
            if #available(iOS 16.0, *) {
                UNUserNotificationCenter.current().setBadgeCount(count) { error in
                    DispatchQueue.main.async {
                        if let error {
                            completion(.failure(CraftNativeActionError(code: "NATIVE_CALL_FAILED", message: error.localizedDescription)))
                        } else {
                            completion(.success(true))
                        }
                    }
                }
            } else {
                UIApplication.shared.applicationIconBadgeNumber = count
                completion(.success(true))
            }
        }
    }

    static func deepLinkData(_ url: URL) -> [String: Any] {
        DeepLinkManager.describe(url)
    }

    static func triggerHaptic(style: String) {
        CraftHaptics.play(style)
    }

    static func currentAppState() -> String {
        switch UIApplication.shared.applicationState {
        case .active: return "active"
        case .inactive: return "inactive"
        case .background: return "background"
        @unknown default: return "inactive"
        }
    }

    private static func validKey(_ value: Any?) -> String? {
        guard let key = value as? String, !key.isEmpty, key.count <= 512, !key.contains("\0") else { return nil }
        return key
    }

    private static func error(_ code: String, _ message: String) -> CraftNativeActionError {
        CraftNativeActionError(code: code, message: message)
    }

    /// Announcements report a status without moving VoiceOver's current focus.
    static func announce(_ text: String, polite: Bool,
                         post: (UIAccessibility.Notification, Any?) -> Void = { UIAccessibility.post(notification: $0, argument: $1) }) {
        let spoken: NSAttributedString
        if #available(iOS 17.0, *) {
            spoken = NSAttributedString(string: text, attributes: [
                .accessibilitySpeechAnnouncementPriority: polite ? UIAccessibilityPriority.low : UIAccessibilityPriority.default,
            ])
        } else {
            spoken = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: polite])
        }
        post(.announcement, spoken)
    }

    private static func failure(_ code: String, _ message: String) -> Result<Any, CraftNativeActionError> {
        .failure(error(code, message))
    }

    private static func deviceInfo() -> [String: Any] {
        let device = UIDevice.current
        let screen = UIScreen.main
        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif
        let batteryState: String
        switch device.batteryState {
        case .charging: batteryState = "charging"
        case .full: batteryState = "full"
        case .unplugged: batteryState = "unplugged"
        default: batteryState = "unknown"
        }
        return [
            "platform": "ios",
            "osVersion": device.systemVersion,
            "model": device.model,
            "manufacturer": "Apple",
            "deviceId": device.identifierForVendor?.uuidString ?? "",
            "isTablet": device.userInterfaceIdiom == .pad,
            "screen": ["width": screen.bounds.width, "height": screen.bounds.height, "scale": screen.scale],
            "battery": ["level": device.batteryLevel, "isCharging": device.batteryState == .charging || device.batteryState == .full],
            "locale": Locale.current.identifier,
            // The phone's own languages, most preferred first, as BCP 47
            // tags. `locale` cannot say: its language is the one of the
            // app's localizations iOS matched, which for an app that
            // declares only English is English on every phone.
            "languages": Locale.preferredLanguages,
            "timezone": TimeZone.current.identifier,
            "isSimulator": isSimulator,
            "name": device.name,
            "systemName": device.systemName,
            "systemVersion": device.systemVersion,
            "identifierForVendor": device.identifierForVendor?.uuidString ?? "",
            "screenWidth": screen.bounds.width,
            "screenHeight": screen.bounds.height,
            "screenScale": screen.scale,
            "batteryLevel": device.batteryLevel,
            "batteryState": batteryState,
        ]
    }
}

#if CRAFT_FEATURE_WALLET
private final class CraftWalletPresenter: NSObject, PKAddPassesViewControllerDelegate {
    private let completion: (Result<Any, CraftNativeActionError>) -> Void

    init(completion: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        self.completion = completion
    }

    func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
        controller.dismiss(animated: true) { [completion] in completion(.success(true)) }
    }
}
#endif

/// The native WebAuthn half for screens without a browser context. The
/// server still owns challenges and verifies the returned client data; this
/// class only translates WebAuthn options into Apple's passkey sheet and
/// returns the authenticator response as base64url strings.
#if CRAFT_FEATURE_AUTH
final class CraftNativePasskeys: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    static let shared = CraftNativePasskeys()

    private struct Pending {
        let requestToken: String
        let completion: (Result<Any, CraftNativeActionError>) -> Void
    }

    private var pending: [ObjectIdentifier: Pending] = [:]
    private var controllers: [String: ASAuthorizationController] = [:]

    static func domains(in config: CraftConfig) -> Set<String> {
        Set(config.associatedDomains.compactMap { entry in
            let value = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.lowercased().hasPrefix("webcredentials:") else { return nil }
            let domain = String(value.dropFirst("webcredentials:".count)).split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
            let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return normalized.isEmpty ? nil : normalized
        })
    }

    static func isAvailable(config: CraftConfig) -> Bool {
        if #available(iOS 15.0, *) {
            return config.enablePasskeys && !domains(in: config).isEmpty
        }
        return false
    }

    func perform(
        requestToken: String,
        method: String,
        options: [String: Any],
        config: CraftConfig,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        guard #available(iOS 15.0, *) else {
            completion(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Passkeys require iOS 15 or later")))
            return
        }
        guard Self.isAvailable(config: config) else {
            completion(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Passkeys need a matching webcredentials associated domain")))
            return
        }
        guard let relyingParty = relyingPartyID(options: options, config: config),
              let challenge = data(options["challenge"]) else {
            completion(.failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "Passkeys need a base64url challenge and an associated relying-party id")))
            return
        }

        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: relyingParty)
        let request: ASAuthorizationRequest
        if method == "create" {
            guard let user = options["user"] as? [String: Any],
                  let name = user["name"] as? String, !name.isEmpty,
                  let userID = data(user["id"]) else {
                completion(.failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "Passkeys.create needs user.name and a base64url user.id")))
                return
            }
            request = provider.createCredentialRegistrationRequest(challenge: challenge, name: name, userID: userID)
        } else {
            let assertion = provider.createCredentialAssertionRequest(challenge: challenge)
            if let allowCredentials = options["allowCredentials"] as? [[String: Any]] {
                assertion.allowedCredentials = allowCredentials.compactMap { descriptor in
                    guard let credentialID = data(descriptor["id"]) else { return nil }
                    return ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: credentialID)
                }
            }
            request = assertion
        }

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        let key = ObjectIdentifier(controller)
        pending[key] = Pending(requestToken: requestToken, completion: completion)
        controllers[requestToken] = controller
        controller.performRequests()
    }

    func cancel(requestToken: String) {
        DispatchQueue.main.async {
            let controller = self.controllers.removeValue(forKey: requestToken)
            self.pending = self.pending.filter { $0.value.requestToken != requestToken }
            if #available(iOS 16.0, *) { controller?.cancel() }
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        DispatchQueue.main.async {
            let key = ObjectIdentifier(controller)
            guard let request = self.pending.removeValue(forKey: key) else { return }
            self.controllers.removeValue(forKey: request.requestToken)
            if let registration = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration {
                guard let attestationObject = registration.rawAttestationObject else {
                    request.completion(.failure(CraftNativeActionError(code: "PASSKEY_FAILED", message: "Apple returned a registration without an attestation object")))
                    return
                }
                request.completion(.success([
                    "id": Self.base64url(registration.credentialID),
                    "rawId": Self.base64url(registration.credentialID),
                    "type": "public-key",
                    "response": [
                        "clientDataJSON": Self.base64url(registration.rawClientDataJSON),
                        "attestationObject": Self.base64url(attestationObject),
                    ],
                ]))
                return
            }
            if let assertion = authorization.credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion {
                var response: [String: Any] = [
                    "clientDataJSON": Self.base64url(assertion.rawClientDataJSON),
                    "authenticatorData": Self.base64url(assertion.rawAuthenticatorData),
                    "signature": Self.base64url(assertion.signature),
                ]
                if let userID = assertion.userID { response["userHandle"] = Self.base64url(userID) }
                request.completion(.success([
                    "id": Self.base64url(assertion.credentialID),
                    "rawId": Self.base64url(assertion.credentialID),
                    "type": "public-key",
                    "response": response,
                ]))
                return
            }
            request.completion(.failure(CraftNativeActionError(code: "PASSKEY_FAILED", message: "Apple returned an unsupported passkey credential")))
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        DispatchQueue.main.async {
            let key = ObjectIdentifier(controller)
            guard let request = self.pending.removeValue(forKey: key) else { return }
            self.controllers.removeValue(forKey: request.requestToken)
            let cancelled = (error as? ASAuthorizationError)?.code == .canceled
            request.completion(.failure(CraftNativeActionError(code: cancelled ? "CANCELLED" : "PASSKEY_FAILED", message: error.localizedDescription)))
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        CraftPresenter.keyWindow() ?? ASPresentationAnchor()
    }

    private func relyingPartyID(options: [String: Any], config: CraftConfig) -> String? {
        let value = (options["rpId"] as? String) ?? (options["rp"] as? [String: Any])?["id"] as? String
        let domains = Self.domains(in: config)
        let candidate = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? (domains.count == 1 ? domains.first : nil)
        guard let candidate, domains.contains(candidate), candidate.range(of: #"^[a-z0-9.-]+$"#, options: .regularExpression) != nil else { return nil }
        return candidate
    }

    private func data(_ value: Any?) -> Data? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        var encoded = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        return Data(base64Encoded: encoded)
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
#else
final class CraftNativePasskeys: NSObject {
    static let shared = CraftNativePasskeys()

    static func domains(in config: CraftConfig) -> Set<String> {
        Set(config.associatedDomains.compactMap { entry in
            let value = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.lowercased().hasPrefix("webcredentials:") else { return nil }
            let domain = String(value.dropFirst("webcredentials:".count)).split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
            let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return normalized.isEmpty ? nil : normalized
        })
    }

    static func isAvailable(config: CraftConfig) -> Bool { false }

    func perform(
        requestToken: String,
        method: String,
        options: [String: Any],
        config: CraftConfig,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        completion(.failure(CraftNativeActionError(code: "CAPABILITY_DISABLED", message: "Passkeys were not enabled when this app was built")))
    }

    func cancel(requestToken: String) {}
}
#endif

// MARK: - Synchronous reads for a screen's first frame

extension CraftNativeActions {
    /// The JSON text `craft.storage` keeps under `key`, or nil. The same store
    /// as the asynchronous Storage module, read without a bridge round trip.
    static func storageJSON(forKey key: String) throws -> String? {
        guard let key = validKey(key) else { return nil }
        guard let data = try CraftPersistentStorage.get(key, prefix: storagePrefix) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    /// Stores JSON text under `key` (nil removes it). False for an invalid key
    /// or text that is not JSON, which the asynchronous `get` could not read.
    @discardableResult
    static func setStorageJSON(_ json: String?, forKey key: String) -> Bool {
        guard let key = validKey(key) else { return false }
        do {
            try CraftPersistentStorage.set(key, data: json.map { Data($0.utf8) }, prefix: storagePrefix)
            return true
        } catch { return false }
    }

    /// The secure-storage value under `key`, as `craft.secureStorage.getSync`,
    /// `CraftSession.token` and the native gate read it: the web page's item
    /// (CraftApp's `secureStore`, service `<bundleId>.secure`), else the native
    /// screens' (`<bundleId>.native.secure`), else one v0.0.565 left that the
    /// launch migration has not moved yet (`CraftSecureItems.syncValue`). Nil
    /// when there is none.
    static func webSecureValue(forKey key: String) -> String? {
        guard let key = validKey(key) else { return nil }
        return CraftSecureItems.syncValue(account: key)
    }
}

/// Where the app's secure storage lives in the Keychain, and the items older
/// releases left there.
///
/// Every item is a generic password whose account is the key:
/// - the web page's `craft.secureStorage` (CraftApp): service `<bundleId>.secure`;
/// - native screens' asynchronous `craft.secureStorage`: `<bundleId>.native.secure`;
/// - a `shareStorage` key (`CraftHybridKeychain`): both.
/// `getSync`, `CraftSession.token` and the native gate read the first, then
/// the second (`syncValue`).
///
/// v0.0.565 and earlier wrote the page's items (and `CraftHybridKeychain`'s
/// first copy) with no service, the native screens' under
/// `dev.craft.native.secure`, and read them by account alone. `migrate()`
/// moves them to the services above once, at launch. Until it has (a launch
/// while the phone is locked cannot read them), every reader still finds them
/// and every remove and clear deletes them, so an update signs nobody out and
/// a sign-out cannot bring an older token back.
enum CraftSecureItems {
    static var webService: String { "\(Bundle.main.bundleIdentifier ?? "craft").secure" }
    static var nativeService: String { "\(Bundle.main.bundleIdentifier ?? "dev.craft.native").native.secure" }
    static let legacyNativeService = "dev.craft.native.secure"
    /// UserDefaults: set once every legacy item has been moved.
    static let migratedKey = "craft.secureStorage.legacyItemsMigrated"
    private static let groupProbeService = "dev.craft.keychain-group-probe"

    static var isMigrated: Bool { UserDefaults.standard.bool(forKey: migratedKey) }

    // MARK: Reading

    /// `account`'s value: the page's item, the native screens', then a legacy
    /// one. A read the Keychain refused (the phone is locked) is nil and not
    /// remembered, so the next read asks again.
    static func syncValue(account: String) -> String? {
        CraftKeychain.lookup(account: account, service: webService) { () -> (value: String?, keep: Bool) in
            let (status, found) = items(account: account)
            if status == errSecItemNotFound { return (nil, true) }
            guard status == errSecSuccess else { return (nil, false) }
            let web: String = webService
            let native: String = nativeService
            // Built a part at a time: one `+` chain of four filters timed out
            // Swift's type checker on CI's Xcode.
            var ranked: [[String: Any]] = found.filter { (item: [String: Any]) -> Bool in service(of: item) == web }
            ranked.append(contentsOf: found.filter { (item: [String: Any]) -> Bool in service(of: item) == native })
            ranked.append(contentsOf: found.filter { (item: [String: Any]) -> Bool in isLegacyUnserviced(item) })
            ranked.append(contentsOf: found.filter { (item: [String: Any]) -> Bool in service(of: item) == legacyNativeService })
            for item in ranked {
                let (read, data) = self.data(of: item)
                if read == errSecItemNotFound { continue }
                guard read == errSecSuccess, let data else { return (nil, false) }
                return (String(data: data, encoding: .utf8), true)
            }
            return (nil, true)
        }
    }

    /// What v0.0.565 left under `account` that the migration has not moved:
    /// the page's unserviced item, else the native screens' old one. Not
    /// remembered: it is only asked for when the current item is missing.
    static func legacyValue(account: String) -> String? {
        guard !isMigrated else { return nil }
        let (status, found) = items(account: account)
        guard status == errSecSuccess else { return nil }
        var legacy: [[String: Any]] = found.filter { (item: [String: Any]) -> Bool in isLegacyUnserviced(item) }
        legacy.append(contentsOf: found.filter { (item: [String: Any]) -> Bool in service(of: item) == legacyNativeService })
        for item in legacy {
            let (read, data) = self.data(of: item)
            if read == errSecSuccess, let data { return String(data: data, encoding: .utf8) }
        }
        return nil
    }

    // MARK: Deleting

    /// Delete what v0.0.565 left for `account` (nil: for every account), so a
    /// remove, a clear or a sign-out cannot leave an older token for a reader
    /// to fall back to. False when one could not be deleted. Nothing to do
    /// once the migration has run.
    @discardableResult
    static func deleteLegacy(account: String?) -> Bool {
        guard !isMigrated else { return true }
        let (status, found) = items(account: account)
        if status == errSecItemNotFound { return true }
        guard status == errSecSuccess else { return false }
        var ok = true
        for item in found {
            // One that cannot be told apart yet may be the token: not done.
            guard let legacy = legacyVerdict(item) else { ok = false; continue }
            guard legacy else { continue }
            let removed = delete(item)
            if removed != errSecSuccess && removed != errSecItemNotFound { ok = false }
        }
        if ok, account == nil { UserDefaults.standard.set(true, forKey: migratedKey) }
        return ok
    }

    /// Delete `account`'s items that have no service in `accessGroup` (nil:
    /// any of the app's groups): the copies `setSharedItem` wrote before its
    /// items had a service, which `getSharedItem` still falls back to.
    @discardableResult
    static func deleteUnserviced(account: String, accessGroup: String?) -> Bool {
        let (status, found) = items(account: account, accessGroup: accessGroup)
        if status == errSecItemNotFound { return true }
        guard status == errSecSuccess else { return false }
        var ok = true
        for item in found where (service(of: item) ?? "").isEmpty {
            let removed = delete(item)
            if removed != errSecSuccess && removed != errSecItemNotFound { ok = false }
        }
        return ok
    }

    /// `account`'s item under `service`. Nil when there is none or it could
    /// not be read.
    static func value(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Delete `account`'s item under `service` (nil: every account's). True
    /// when none is left.
    @discardableResult
    static func delete(service: String, account: String?) -> Bool {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
        ]
        if let account { query[kSecAttrAccount as String] = account }
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    // MARK: Migration

    private static let retryLock = NSLock()
    private static var retryObservers: [NSObjectProtocol] = []

    /// At launch, before the gate or a first screen reads the sign-in, on the
    /// main thread. Only an app that can have secure storage. A launch while
    /// the phone is locked (a silent push, a refresh, a recording's location)
    /// cannot read the items: it tries again once the phone is unlocked or
    /// the app comes forward, and until then every reader still finds them
    /// where they are.
    ///
    /// On `CraftKeychain.queue`, waited for: native screens' secure storage
    /// runs there and the page's on the main thread, so neither can remove an
    /// item between the migration reading it and writing its copy.
    static func migrateAtLaunch(_ config: CraftConfig) {
        guard config.enableSecureStorage || config.shareStorage?.isEmpty == false || config.nativeGate != nil else { return }
        guard !attemptOnMain() else { return }
        retryLock.lock()
        defer { retryLock.unlock() }
        guard retryObservers.isEmpty else { return }
        let names: [Notification.Name] = [
            UIApplication.protectedDataDidBecomeAvailableNotification,
            UIApplication.willEnterForegroundNotification,
        ]
        retryObservers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                guard attemptOnMain() else { return }
                retryLock.lock()
                let observers = retryObservers
                retryObservers = []
                retryLock.unlock()
                observers.forEach { NotificationCenter.default.removeObserver($0) }
            }
        }
    }

    /// Whether the migration is done. Not tried while the phone is locked: a
    /// Keychain that cannot be read must not be taken for one with nothing
    /// left to move.
    private static func attemptOnMain() -> Bool {
        if isMigrated { return true }
        guard UIApplication.shared.isProtectedDataAvailable else { return false }
        return CraftKeychain.queue.sync { migrate() }
    }

    /// Move every legacy item to the service its reader now uses: an item
    /// with no service to `<bundleId>.secure`, one under
    /// `dev.craft.native.secure` to `<bundleId>.native.secure`, with its value,
    /// protection and access group. A value already in the new service is
    /// newer and stays. The old item is deleted once its value is safe, and
    /// one that could not be read or copied stays where it is for the next
    /// try. True once nothing is left; then it does nothing again.
    @discardableResult
    static func migrate() -> Bool {
        guard !isMigrated else { return true }
        let (status, found) = items(account: nil)
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        var complete = true
        var moved = false
        for item in found {
            // Undecidable until the app's own access group is known: left
            // where it is, and the migration tries again later.
            guard let legacy = legacyVerdict(item) else { complete = false; continue }
            guard legacy, let account = item[kSecAttrAccount as String] as? String else { continue }
            let (read, data) = self.data(of: item)
            if read == errSecItemNotFound { continue }
            guard read == errSecSuccess, let data else { complete = false; continue }
            var add: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service(of: item) == legacyNativeService ? nativeService : webService,
                kSecAttrAccount as String: account,
                kSecValueData as String: data,
                kSecAttrAccessible as String: item[kSecAttrAccessible as String] ?? kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            ]
            if let group = item[kSecAttrAccessGroup as String] as? String, !group.isEmpty {
                add[kSecAttrAccessGroup as String] = group
            }
            var added = SecItemAdd(add as CFDictionary, nil)
            if added == errSecMissingEntitlement, add[kSecAttrAccessGroup as String] != nil {
                add.removeValue(forKey: kSecAttrAccessGroup as String)
                added = SecItemAdd(add as CFDictionary, nil)
            }
            guard added == errSecSuccess || added == errSecDuplicateItem else {
                NSLog("[craft keychain] could not move %@ to its new service (%d)", account, added)
                complete = false
                continue
            }
            let removed = delete(item)
            if removed != errSecSuccess && removed != errSecItemNotFound { complete = false }
            moved = true
        }
        if moved { CraftKeychain.forget(account: nil) }
        if complete { UserDefaults.standard.set(true, forKey: migratedKey) }
        return complete
    }

    // MARK: Items

    private static func service(of item: [String: Any]) -> String? {
        item[kSecAttrService as String] as? String
    }

    /// Left by v0.0.565: under the native screens' old service, or the page's
    /// unserviced item. Nil when that cannot be told yet (`legacyUnservicedVerdict`).
    private static func legacyVerdict(_ item: [String: Any]) -> Bool? {
        service(of: item) == legacyNativeService ? true : legacyUnserviced(item)
    }

    private static func isLegacyUnserviced(_ item: [String: Any]) -> Bool {
        legacyUnserviced(item) == true
    }

    private static func legacyUnserviced(_ item: [String: Any]) -> Bool? {
        let group = item[kSecAttrAccessGroup as String] as? String
        return legacyUnservicedVerdict(
            service: service(of: item),
            accessible: item[kSecAttrAccessible as String] as? String,
            group: group,
            // Probed only for a candidate that carries a group.
            ownGroup: { defaultAccessGroup })
    }

    /// Whether an item is one v0.0.565's page storage, `CraftHybridKeychain`
    /// or `setSharedItem` without a group wrote: no service, the protection
    /// they gave it, in the app's own access group (`ownGroup`, where an item
    /// added without one lands). One in another group is a shared group's,
    /// and an item protected another way is not Craft's: neither is moved or
    /// deleted. Nil when the item has a group and the app's own could not be
    /// learned: it is not taken for Craft's, and nothing counts as finished
    /// until it can be told.
    static func legacyUnservicedVerdict(service: String?, accessible: String?, group: String?, ownGroup: () -> String?) -> Bool? {
        guard (service ?? "").isEmpty,
              accessible == kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String else { return false }
        guard let group, !group.isEmpty else { return true }
        guard let own = ownGroup(), !own.isEmpty else { return nil }
        return group == own
    }

    private static let probeLock = NSLock()
    private static var probedGroup: String?

    /// The access group an item written without one lands in (the first of
    /// the app's keychain-access-groups). Asked of the Keychain with a
    /// throwaway item, once it answers; nil while it cannot.
    static var defaultAccessGroup: String? {
        probeLock.lock()
        defer { probeLock.unlock() }
        if let known = probedGroup { return known }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: groupProbeService,
            kSecAttrAccount as String: "probe",
        ]
        var add = base
        add[kSecValueData as String] = Data()
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecReturnAttributes as String] = true
        var result: AnyObject?
        var status = SecItemAdd(add as CFDictionary, &result)
        if status == errSecDuplicateItem {
            var query = base
            query[kSecReturnAttributes as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            status = SecItemCopyMatching(query as CFDictionary, &result)
        }
        SecItemDelete(base as CFDictionary)
        guard status == errSecSuccess,
              let group = (result as? [String: Any])?[kSecAttrAccessGroup as String] as? String, !group.isEmpty else { return nil }
        probedGroup = group
        return group
    }

    /// The generic passwords for `account` (nil: every account): attributes
    /// and a persistent reference, not the data, so an item behind Face ID
    /// is listed without asking for a face.
    private static func items(account: String?, accessGroup: String? = nil) -> (OSStatus, [[String: Any]]) {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecReturnAttributes as String: true,
            kSecReturnPersistentRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
        ]
        if let account { query[kSecAttrAccount as String] = account }
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return (status, []) }
        return (status, result as? [[String: Any]] ?? [])
    }

    private static func data(of item: [String: Any]) -> (OSStatus, Data?) {
        guard let ref = item[kSecValuePersistentRef as String] as? Data else { return (errSecItemNotFound, nil) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecValuePersistentRef as String: ref,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    /// Exactly this item. Only its persistent reference: a query the Keychain
    /// did not narrow by it must match nothing, never every item of the class.
    private static func delete(_ item: [String: Any]) -> OSStatus {
        guard let ref = item[kSecValuePersistentRef as String] as? Data else { return errSecItemNotFound }
        return SecItemDelete([kSecValuePersistentRef as String: ref] as CFDictionary)
    }
}

/// The app's own Keychain items, read once and then remembered.
///
/// A Keychain read is `SecItemCopyMatching`, which took 100-900ms a read on a
/// simulator and is not free on a phone, and every screen reads the sign-in
/// token and the account beside it when it opens. They ran on the main
/// thread, one after another, so a sign-in that made each open screen check
/// the account again held the interface for seconds.
///
/// This process is the only writer of these items, through `secureStorage`,
/// `CraftHybridKeychain` and the web bridge's secure storage, and each of
/// them forgets what it changed. An item another process could write (a
/// shared access group, an extension) is not remembered, and coming back to
/// the foreground forgets everything, so a value written while the app was
/// away is read fresh.
enum CraftKeychain {
    /// Where native screens' secure storage runs: off the main thread, one
    /// call at a time, so a write is always seen by the read after it.
    static let queue = DispatchQueue(label: "craft.keychain", qos: .userInitiated)
    private static let lock = NSLock()
    private static var values: [String: String?] = [:]
    /// Moves on every forget, so a read that raced a write is not kept.
    private static var generation = 0
    private static var observers: [NSObjectProtocol] = []

    private static func cacheKey(_ account: String, _ service: String?) -> String {
        "\(service ?? "*")\u{1F}\(account)"
    }

    /// `account`'s value under `service` (nil: whichever service holds it),
    /// from memory when it was read before, else from `read`.
    static func value(account: String, service: String?, read: () -> String?) -> String? {
        lookup(account: account, service: service) { (read(), true) }
    }

    /// The same, for a read that can fail: one whose `keep` is false (the
    /// Keychain refused it, as it does while the phone is locked) is answered
    /// and not remembered, so the read after it asks the Keychain again
    /// rather than seeing a nil that was never the item's value.
    static func lookup(account: String, service: String?, read: () -> (value: String?, keep: Bool)) -> String? {
        let key = cacheKey(account, service)
        lock.lock()
        if observers.isEmpty { observeLifecycle() }
        if let known = values[key] {
            lock.unlock()
            return known
        }
        let started = generation
        lock.unlock()
        let (value, keep) = read()
        lock.lock()
        if keep, generation == started { values[key] = .some(value) }
        lock.unlock()
        return value
    }

    /// Drop what is remembered for `account`, under every service; nil drops all.
    static func forget(account: String?) {
        lock.lock()
        generation += 1
        if let account {
            let suffix = "\u{1F}\(account)"
            values = values.filter { !$0.key.hasSuffix(suffix) }
        } else {
            values.removeAll()
        }
        lock.unlock()
    }

    /// Called with `lock` held. Reads again from the Keychain on the return to
    /// the foreground, when the phone is unlocked and another process (an
    /// extension, a restore) may have changed an item. Nothing is dropped on
    /// background or device lock: secure items are readable only while the
    /// phone is unlocked, so a token dropped then would read as signed out for
    /// the rest of a workout recorded with the phone locked, as v0.0.565 never did.
    private static func observeLifecycle() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            UIApplication.willEnterForegroundNotification,
        ]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { _ in
                forget(account: nil)
            }
        }
    }
}

/// The signed-in account: the token kept in secure storage under
/// `sessionTokenKey` (default `auth.token`). Whoever moves it, a native
/// screen's `craft.secureStorage`, the page's own sign-in through a
/// `shareStorage` key, or a sign-out's clear, posts `changed` once with
/// `key`, `token` and `previous` (NSNull when signed out), after the Keychain
/// holds the new value. Each native screen hands it to its script as
/// `SESSION_CHANGED` and to `craft.session.onChange` (CraftNativeScreen).
enum CraftSession {
    static let changed = Notification.Name("craftSessionChanged")
    static let defaultKey = "auth.token"
    /// One write and its before and after at a time, so two quick writes
    /// from different queues are two changes, never one reported twice.
    private static let lock = NSLock()

    static func tokenKey(_ config: CraftConfig) -> String {
        guard let key = config.sessionTokenKey, !key.isEmpty else { return defaultKey }
        return key
    }

    /// The token now, as `craft.secureStorage.getSync` reads it; nil when
    /// signed out (an empty token is no account either).
    static func token(_ config: CraftConfig) -> String? {
        guard config.enableSecureStorage,
              let value = CraftNativeActions.webSecureValue(forKey: tokenKey(config)), !value.isEmpty else { return nil }
        return value
    }

    /// Run `write`, and post `changed` when it moved the token. `key` is the
    /// key written; nil for a clear, which can remove every key.
    static func observe<T>(key: String?, config: CraftConfig, _ write: () -> T) -> T {
        let name = tokenKey(config)
        guard key == nil || key == name else { return write() }
        lock.lock()
        let before = token(config)
        let result = write()
        let after = token(config)
        lock.unlock()
        if before != after { post(key: name, token: after, previous: before) }
        return result
    }

    static func post(key: String, token: String?, previous: String?) {
        let info: [String: Any] = ["key": key, "token": token ?? NSNull(), "previous": previous ?? NSNull()]
        let send = { NotificationCenter.default.post(name: changed, object: nil, userInfo: info) }
        if Thread.isMainThread { send() } else { DispatchQueue.main.async(execute: send) }
    }
}

/// Last-known data for a screen's first frame: one JSON file per name in
/// `Application Support/craft-snapshots/<name>.json`. A web page writes them
/// (`snapshots.set` in the mobile API) and a native screen reads them
/// synchronously before its first render, or writes its own.
enum CraftSnapshots {
    static let changed = Notification.Name("craftSnapshotChanged")
    private static let queue = DispatchQueue(label: "dev.craft.snapshots", qos: .utility)
    private static let lock = NSLock()
    /// Writes not on disk yet, so a read right after a write sees it.
    private static var pending: [String: String?] = [:]
    private static var revisions: [String: UInt64] = [:]
    private static var revision: UInt64 = 0
    // Screens read shared headers many times while evaluating bindings. Keep
    // settled JSON in memory instead of reopening the same file on the UI thread.
    private static let cache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 32
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    static var directory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("craft-snapshots", isDirectory: true)
    }

    /// Letters, digits, `-`, `_`, `.` and account namespace `:`, not starting with a dot: a file
    /// name, never a path.
    static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 128 && !name.hasPrefix(".")
            && name.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "-_.:".unicodeScalars.contains($0)) }
    }

    static func url(for name: String) -> URL? {
        guard isValidName(name) else { return nil }
        return directory?.appendingPathComponent("\(name).json", isDirectory: false)
    }

    /// The snapshot's JSON text, or nil.
    static func read(_ name: String) -> String? {
        guard let url = url(for: name) else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let waiting = pending[name] { return waiting }
        if let cached = cache.object(forKey: name as NSString) { return cached as String }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let json = String(decoding: data, as: UTF8.self)
        cache.setObject(json as NSString, forKey: name as NSString, cost: data.count)
        return json
    }

    /// Replaces the snapshot with JSON text (nil deletes it) off the main
    /// thread, atomically. `completion` runs on the main queue.
    static func write(_ name: String, json: String?, completion: ((Bool) -> Void)? = nil) {
        guard let url = url(for: name), let directory else {
            DispatchQueue.main.async { completion?(false) }
            return
        }
        if let json, (try? JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])) == nil {
            DispatchQueue.main.async { completion?(false) }
            return
        }
        lock.lock()
        revision &+= 1
        let mine = revision
        revisions[name] = mine
        pending[name] = .some(json)
        cache.removeObject(forKey: name as NSString)
        // Admission and queue submission are one ordering boundary. Unlocking
        // before enqueue lets an older caller overtake a newer revision on disk
        // while the cache still retains the newer value.
        queue.async {
            var ok = true
            do {
                if let json {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try Data(json.utf8).write(to: url, options: [.atomic])
                } else if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
            } catch {
                ok = false
            }
            lock.lock()
            if revisions[name] == mine {
                revisions.removeValue(forKey: name)
                pending.removeValue(forKey: name)
                if ok, let json {
                    cache.setObject(json as NSString, forKey: name as NSString, cost: json.utf8.count)
                }
            }
            lock.unlock()
            DispatchQueue.main.async {
                // Posted whether or not the write landed. A screen displays its
                // checkpoint optimistically, and this notification carries only
                // the name, so a reader answers it by calling `read` — which
                // after a failure finds the previous value, because `pending`
                // was cleared above and the cache was only refilled on success.
                // Posting only on success left a failed checkpoint on screen as
                // though it had been kept; Android restores it by sending what
                // a read gives once the write settles
                // (`changed("snapshots", name, current, null)`).
                NotificationCenter.default.post(name: changed, object: nil, userInfo: ["name": name])
                completion?(ok)
            }
        }
        lock.unlock()
    }

    /// Every snapshot there is: on disk, and written but not on disk yet.
    static func names() -> [String] {
        var names = Set(directory
            .flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) }?
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(5)) } ?? [])
        lock.lock()
        for (name, json) in pending {
            if json == nil { names.remove(name) } else { names.insert(name) }
        }
        lock.unlock()
        return names.filter(isValidName).sorted()
    }

    /// Deletes every snapshot but the ones named in `keep` (a sign-out), each
    /// as `write(name, json: nil)` does, so each posts `changed`.
    /// `completion` runs on the main queue: true when every one went.
    static func clear(keeping keep: Set<String> = [], completion: ((Bool) -> Void)? = nil) {
        let doomed = names().filter { !keep.contains($0) }
        guard !doomed.isEmpty else {
            DispatchQueue.main.async { completion?(true) }
            return
        }
        let group = DispatchGroup()
        var allRemoved = true
        for name in doomed {
            group.enter()
            write(name, json: nil) { ok in
                if !ok { allRemoved = false }
                group.leave()
            }
        }
        group.notify(queue: .main) { completion?(allRemoved) }
    }
}

/// The Taptic Engine's generators, held for the life of the process.
///
/// Each haptic used to make a fresh generator at the moment of the tap. A new
/// generator has to wake the engine before it can play, which is the tens of
/// milliseconds between a finger landing and the feel that makes web haptics
/// read as late. These are made once, prepared again after every use, and
/// `prepare` lets a page warm one before a gesture it knows is coming (the
/// start of a drag, a long press about to complete).
///
/// The three kinds are the three UIKit has, and they are not interchangeable:
/// a notification is the success, warning or error pattern, a selection is the
/// detent a picker plays, and an impact is a single tap at one of five weights.
/// The page used to get impacts for all of them.
///
/// Main thread only, like every UIFeedbackGenerator. Every caller is.
enum CraftHaptics {
    private static var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
    private static var notifier: UINotificationFeedbackGenerator?
    private static var selector: UISelectionFeedbackGenerator?

    /// An impact weight by name, or nil for a name that is not one.
    static func impactStyle(_ name: String) -> UIImpactFeedbackGenerator.FeedbackStyle? {
        switch name {
        case "light": return .light
        case "medium": return .medium
        case "heavy": return .heavy
        case "soft": return .soft
        case "rigid": return .rigid
        default: return nil
        }
    }

    /// Play one haptic: an impact weight, a notification type, or `selection`.
    /// Anything else plays a medium impact, as an unknown style always has.
    static func play(_ style: String) {
        switch style {
        case "success": notification().notificationOccurred(.success); notification().prepare()
        case "warning": notification().notificationOccurred(.warning); notification().prepare()
        case "error": notification().notificationOccurred(.error); notification().prepare()
        case "selection": selection().selectionChanged(); selection().prepare()
        default:
            let generator = impact(impactStyle(style) ?? .medium)
            generator.impactOccurred()
            generator.prepare()
        }
    }

    /// Warm a generator so the next haptic plays without the engine's wake-up
    /// delay. `impact`, `notification` or `selection` for one kind, an impact
    /// weight or notification type for that one, nothing for all of them.
    /// UIKit keeps a prepared engine awake for a few seconds only.
    static func prepare(_ kind: String?) {
        switch kind {
        case "impact": impact(.medium).prepare()
        case "notification", "success", "warning", "error": notification().prepare()
        case "selection": selection().prepare()
        case let name? where impactStyle(name) != nil: impact(impactStyle(name)!).prepare()
        default:
            impact(.medium).prepare()
            notification().prepare()
            selection().prepare()
        }
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let generator = impacts[style] { return generator }
        let generator = UIImpactFeedbackGenerator(style: style)
        impacts[style] = generator
        return generator
    }

    private static func notification() -> UINotificationFeedbackGenerator {
        if let notifier { return notifier }
        let generator = UINotificationFeedbackGenerator()
        notifier = generator
        return generator
    }

    private static func selection() -> UISelectionFeedbackGenerator {
        if let selector { return selector }
        let generator = UISelectionFeedbackGenerator()
        selector = generator
        return generator
    }
}

// MARK: - Route-owned barometer

struct CraftBarometerSample {
    let pressureHpa: Double
    let relativeAltitudeMeters: Double
    let timestampMs: Double
}

protocol CraftBarometerSource: AnyObject {
    var available: Bool { get }
    var denied: Bool { get }
    func start(_ receive: @escaping (Result<CraftBarometerSample, Error>) -> Void) throws
    func stop()
}

#if CRAFT_PERMISSION_MOTION
private final class CraftCoreMotionBarometer: CraftBarometerSource {
    private let altimeter = CMAltimeter()
    var available: Bool { CMAltimeter.isRelativeAltitudeAvailable() }
    var denied: Bool { [.denied, .restricted].contains(CMAltimeter.authorizationStatus()) }
    func start(_ receive: @escaping (Result<CraftBarometerSample, Error>) -> Void) throws {
        altimeter.startRelativeAltitudeUpdates(to: .main) { data, error in
            if let error { receive(.failure(error)); return }
            guard let data else { return }
            receive(.success(CraftBarometerSample(pressureHpa: data.pressure.doubleValue * 10,
                relativeAltitudeMeters: data.relativeAltitude.doubleValue, timestampMs: data.timestamp * 1000)))
        }
    }
    func stop() { altimeter.stopRelativeAltitudeUpdates() }
}
#endif

private final class CraftUnavailableBarometer: CraftBarometerSource {
    var available: Bool { false }
    var denied: Bool { false }
    func start(_ receive: @escaping (Result<CraftBarometerSample, Error>) -> Void) throws {}
    func stop() {}
}

final class CraftNativeBarometer {
    private final class Stream {
        let source: CraftBarometerSource
        var lastTimestamp: Double?
        init(_ source: CraftBarometerSource) { self.source = source }
    }
    private let makeSource: () -> CraftBarometerSource
    private var stream: Stream?
    private var closed = false
    var emit: ([String: Any]) -> Void = { _ in }

    init(makeSource: (() -> CraftBarometerSource)? = nil) {
        self.makeSource = makeSource ?? {
            #if CRAFT_PERMISSION_MOTION
            return CraftCoreMotionBarometer()
            #else
            return CraftUnavailableBarometer()
            #endif
        }
    }

    func perform(method: String, args: [Any]) -> Result<Any, CraftNativeActionError> {
        guard !closed else { return failure("HOST_CLOSED", "Barometer host is closed") }
        switch method {
        case "getAvailability":
            let source = makeSource()
            return .success(["relativeAltitude": source.available, "absoluteAltitude": false,
                "background": false, "permissionDenied": source.denied])
        case "start": return start(args)
        case "stop": return .success(stop(reason: "requested"))
        default: return failure("UNKNOWN_ACTION", "Unsupported Barometer method")
        }
    }

    private func start(_ args: [Any]) -> Result<Any, CraftNativeActionError> {
        guard args.isEmpty || args.first is [String: Any] else { return failure("INVALID_ARGUMENT", "Barometer.start needs an options object") }
        let options = args.first as? [String: Any] ?? [:]
        if let background = options["background"] {
            guard let flag = background as? NSNumber, CFGetTypeID(flag) == CFBooleanGetTypeID() else {
                return failure("INVALID_ARGUMENT", "background must be boolean")
            }
            if flag.boolValue { return failure("UNSUPPORTED", "Background barometer recording is not supported") }
        }
        let value = options["intervalMs"] ?? 100
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
              number.doubleValue.isFinite, number.doubleValue >= 5, number.doubleValue <= 60000,
              number.doubleValue.rounded() == number.doubleValue else {
            return failure("INVALID_ARGUMENT", "intervalMs must be an integer from 5 through 60000")
        }
        let source = makeSource()
        guard source.available else { return failure("UNAVAILABLE", "Barometer is not present") }
        guard !source.denied else { return failure("PERMISSION_DENIED", "Motion access was denied or restricted") }
        let next = Stream(source)
        do {
            try source.start { [weak self, weak next] result in
                guard let self, let next, !self.closed, self.stream === next else { return }
                switch result {
                case .failure:
                    self.stop(reason: next.source.denied ? "permissionDenied" : "sensorError")
                case .success(let sample):
                    guard sample.pressureHpa.isFinite, sample.pressureHpa > 0,
                          sample.relativeAltitudeMeters.isFinite, sample.timestampMs.isFinite else {
                        self.stop(reason: "sensorError")
                        return
                    }
                    // Core Motion chooses its own cadence. A requested slower
                    // output rate never invents or interpolates sensor readings.
                    if let last = next.lastTimestamp, sample.timestampMs - last < number.doubleValue { return }
                    next.lastTimestamp = sample.timestampMs
                    self.emit(["state": "sample", "pressureHpa": sample.pressureHpa,
                        "relativeAltitudeMeters": sample.relativeAltitudeMeters, "timestampMs": sample.timestampMs])
                }
            }
        } catch {
            source.stop()
            return failure("SENSOR_ERROR", error.localizedDescription)
        }
        let previous = stream
        stream = next
        previous?.source.stop()
        return .success(true)
    }

    @discardableResult func stop(reason: String) -> Bool {
        guard let previous = stream else { return false }
        stream = nil
        previous.source.stop()
        emit(["state": "stopped", "reason": reason])
        return true
    }
    func close() { closed = true; stop(reason: "disposed"); emit = { _ in } }
    deinit { stream?.source.stop() }
    private func failure(_ code: String, _ message: String) -> Result<Any, CraftNativeActionError> {
        .failure(CraftNativeActionError(code: code, message: message))
    }
}

/// Secrets only a face or a finger can release (#564): "Sign in with Face ID".
///
/// `secureStorage` keeps an app's session where any of its code can read it,
/// cached in-process and, for shared keys, handed to the web page as well. A
/// credential here is a Keychain item whose access control the Keychain
/// itself enforces: it is written with `.biometryCurrentSet`, and only a read
/// the person answers with Face ID or Touch ID returns it. It is never cached,
/// never shared, and enrolling another face or finger invalidates it, so the
/// app asks for the password again. Its own service keeps it apart from
/// `secureStorage`'s items and from `clear`. Internal for XCTest.
enum CraftBiometricVault {
    static var service: String {
        "\(Bundle.main.bundleIdentifier ?? "dev.craft.native").biometric"
    }
    private static let legacyService = "dev.craft.native.biometric"
    /// Reads wait on a person; one at a time, never on the main thread.
    static let queue = DispatchQueue(label: "dev.craft.native.biometric-vault")

    enum Failure: Error, Equatable {
        /// No face or finger is enrolled, or the device has no passcode.
        case unavailable
        case cancelled
        case failed
        /// The read was not allowed to ask, and the item needs a face.
        case needsAuthentication
        case storage(OSStatus)

        /// What a page is told, the same through a native screen and a web page.
        var code: String {
            switch self {
            case .unavailable: return "BIOMETRICS_UNAVAILABLE"
            case .cancelled: return "AUTHENTICATION_CANCELLED"
            case .failed, .needsAuthentication: return "AUTHENTICATION_FAILED"
            case .storage: return "SECURE_STORAGE_ERROR"
            }
        }

        var message: String {
            switch self {
            case .unavailable: return "No face or fingerprint is enrolled, or the device has no passcode"
            case .cancelled: return "Biometric authentication was cancelled"
            case .failed, .needsAuthentication: return "Biometric authentication failed"
            case .storage(let status): return "The biometric credential could not be stored or read (\(status))"
            }
        }
    }

    private static func base(_ key: String, service: String = CraftBiometricVault.service) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: key]
    }

    #if CRAFT_PERMISSION_BIOMETRIC
    static func store(key: String, value: String, context: LAContext = LAContext()) -> Result<Bool, Failure> {
        // An item no one can ever open is worse than an error now.
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .failure(.unavailable) }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, &error) else {
            return .failure(.unavailable)
        }
        let removed = SecItemDelete(base(key) as CFDictionary)
        if service != legacyService { _ = SecItemDelete(base(key, service: legacyService) as CFDictionary) }
        guard removed == errSecSuccess || removed == errSecItemNotFound else { return .failure(.storage(removed)) }
        var query = base(key)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessControl as String] = access
        let status = SecItemAdd(query as CFDictionary, nil)
        switch status {
        case errSecSuccess: return .success(true)
        // No passcode, or biometry missing by the time it was written.
        case errSecNotAvailable, errSecAuthFailed: return .failure(.unavailable)
        default: return .failure(.storage(status))
        }
    }

    /// The credential, released by the Keychain once the person has answered
    /// `context`'s prompt; nil when there is none, including one invalidated
    /// by a change of the enrolled faces or fingers. Blocks while the prompt
    /// is up: call it on `queue`.
    static func read(key: String, context: LAContext) -> Result<String?, Failure> {
        let services = service == legacyService ? [service] : [service, legacyService]
        for svc in services {
            var query = base(key, service: svc)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            query[kSecUseAuthenticationContext as String] = context
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            switch status {
            case errSecSuccess:
                guard let data = result as? Data else { return .failure(.storage(status)) }
                return .success(String(decoding: data, as: UTF8.self))
            case errSecItemNotFound: continue
            case errSecUserCanceled: return .failure(.cancelled)
            case errSecAuthFailed: return .failure(.failed)
            case errSecInteractionNotAllowed: return .failure(.needsAuthentication)
            default: return .failure(.storage(status))
            }
        }
        return .success(nil)
    }
    #endif

    /// Whether there is one, asked without any prompt: a sign-in screen
    /// decides from this whether to offer Face ID.
    static func has(key: String) -> Result<Bool, Failure> {
        let services = service == legacyService ? [service] : [service, legacyService]
        for svc in services {
            var query = base(key, service: svc)
            query[kSecReturnAttributes as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            #if CRAFT_PERMISSION_BIOMETRIC
            let context = LAContext()
            context.interactionNotAllowed = true
            query[kSecUseAuthenticationContext as String] = context
            #endif
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            switch status {
            case errSecSuccess, errSecInteractionNotAllowed: return .success(true)
            case errSecItemNotFound: continue
            default: return .failure(.storage(status))
            }
        }
        return .success(false)
    }

    static func delete(key: String) -> Result<Bool, Failure> {
        let status = SecItemDelete(base(key) as CFDictionary)
        let legacyStatus = service == legacyService ? errSecItemNotFound : SecItemDelete(base(key, service: legacyService) as CFDictionary)
        let ok = (status == errSecSuccess || status == errSecItemNotFound)
            && (legacyStatus == errSecSuccess || legacyStatus == errSecItemNotFound)
        return ok ? .success(true) : .failure(.storage(status != errSecSuccess && status != errSecItemNotFound ? status : legacyStatus))
    }
}

#if CRAFT_PERMISSION_CAMERA
/// Native QR and barcode scanner sheet for `craft.qrScanner.scan()`.
/// Uses AVFoundation capture metadata so it works on iOS 13+ without extra frameworks.
private final class CraftNativeQRScanner: NSObject {
    private static weak var activeController: CraftNativeQRScannerViewController?
    private static var activeToken: String?

    static func scan(
        requestToken: String,
        isCancelled: @escaping () -> Bool,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        DispatchQueue.main.async {
            if isCancelled() {
                completion(.failure(CraftNativeActionError(code: "CANCELLED", message: "QR scan cancelled")))
                return
            }
            if activeToken != nil || activeController != nil {
                completion(.failure(CraftNativeActionError(code: "PRESENTATION_FAILED", message: "A QR scan is already in progress")))
                return
            }
            activeToken = requestToken
            let releaseSlot: () -> Void = {
                if activeToken == requestToken {
                    activeToken = nil
                    activeController = nil
                }
            }
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            let proceed: (Bool) -> Void = { granted in
                DispatchQueue.main.async {
                    if isCancelled() || activeToken != requestToken {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "CANCELLED", message: "QR scan cancelled")))
                        return
                    }
                    guard granted else {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "PERMISSION_DENIED", message: "Camera permission is required to scan QR codes")))
                        return
                    }
                    guard let presenter = CraftPresenter.topViewController() else {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "PRESENTATION_FAILED", message: "No active view controller to present QR scanner")))
                        return
                    }
                    let scanner = CraftNativeQRScannerViewController { result in
                        releaseSlot()
                        completion(result)
                    }
                    activeController = scanner
                    let nav = UINavigationController(rootViewController: scanner)
                    nav.modalPresentationStyle = .fullScreen
                    presenter.present(nav, animated: true)
                }
            }
            switch status {
            case .authorized:
                proceed(true)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video, completionHandler: proceed)
            default:
                proceed(false)
            }
        }
    }

    static func cancel(requestToken: String) {
        DispatchQueue.main.async {
            guard activeToken == requestToken else { return }
            let controller = activeController
            activeToken = nil
            activeController = nil
            controller?.cancelExternally()
        }
    }
}

private final class CraftNativeQRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let completion: (Result<Any, CraftNativeActionError>) -> Void
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var settled = false

    init(completion: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        title = "Scan QR Code"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))

        let session = AVCaptureSession()
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            finish(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Camera is unavailable on this device")))
            return
        }
        session.addInput(input)

        let metadataOutput = AVCaptureMetadataOutput()
        guard session.canAddOutput(metadataOutput) else {
            finish(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Could not configure QR metadata output")))
            return
        }
        session.addOutput(metadataOutput)
        metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        let desired: [AVMetadataObject.ObjectType] = [.qr, .ean13, .ean8, .code128, .pdf417, .aztec, .dataMatrix]
        metadataOutput.metadataObjectTypes = desired.filter { metadataOutput.availableMetadataObjectTypes.contains($0) }

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.frame = view.layer.bounds
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)
        previewLayer = preview
        captureSession = session

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !settled && isBeingDismissed {
            settle(.success(["cancelled": true]))
        }
    }

    @objc private func cancelTapped() {
        finish(.success(["cancelled": true]))
    }

    func cancelExternally() {
        finish(.failure(CraftNativeActionError(code: "CANCELLED", message: "QR scan cancelled")))
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !settled,
              let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = readable.stringValue, !value.isEmpty else { return }
        finish(.success([
            "value": value,
            "format": readable.type.rawValue,
            "cancelled": false,
        ]))
    }

    private func stopSession() {
        if let session = captureSession, session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.stopRunning()
            }
        }
    }

    private func finish(_ result: Result<Any, CraftNativeActionError>) {
        guard !settled else { return }
        stopSession()
        if presentingViewController != nil {
            dismiss(animated: true) { [weak self] in
                self?.settle(result)
            }
        } else {
            settle(result)
        }
    }

    private func settle(_ result: Result<Any, CraftNativeActionError>) {
        guard !settled else { return }
        settled = true
        completion(result)
    }
}
#endif

/// On-device payment-card text parser (#662).
/// Validates PANs via Luhn, prefers explicit EXP/THRU dates over VALID FROM,
/// and only extracts printed CVC from deliberate back-side capture text.
/// Never logs or persists card data.
enum CraftCardTextParser {
    static func isValidLuhn(_ digits: String) -> Bool {
        let count = digits.count
        guard count >= 13 && count <= 19, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        var sum = 0
        var doubleDigit = false
        for byte in digits.utf8.reversed() {
            var digit = Int(byte - 48)
            if doubleDigit {
                digit *= 2
                if digit > 9 { digit -= 9 }
            }
            sum += digit
            doubleDigit.toggle()
        }
        return sum % 10 == 0
    }

    static func expectedCvcLength(for cardNumber: String?) -> Int {
        guard let cardNumber else { return 3 }
        let digits = cardNumber.filter { $0.isASCII && $0.isNumber }
        return (digits.hasPrefix("34") || digits.hasPrefix("37")) ? 4 : 3
    }

    static func extractCardNumber(from lines: [String]) -> String? {
        var candidates: [String] = []
        let regex = try? NSRegularExpression(pattern: "(?:\\d[\\s-]?){13,19}")
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let regex {
                let range = NSRange(line.startIndex..., in: line)
                for match in regex.matches(in: line, range: range) {
                    guard let swiftRange = Range(match.range, in: line) else { continue }
                    let digits = line[swiftRange].filter { $0.isASCII && $0.isNumber }
                    if digits.count >= 13 && digits.count <= 19 {
                        candidates.append(String(digits))
                    }
                }
            }
        }
        let fourDigitRows = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count == 4 && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        if fourDigitRows.count == 4 {
            candidates.append(fourDigitRows.joined())
        }
        for candidate in candidates where isValidLuhn(candidate) {
            return candidate
        }
        return nil
    }

    static func extractCardExpiry(
        from lines: [String],
        referenceYear: Int = Calendar(identifier: .gregorian).component(.year, from: Date())
    ) -> (month: Int, year: Int)? {
        let minYear = referenceYear - 1
        let maxYear = referenceYear + 25
        guard let dateRegex = try? NSRegularExpression(pattern: "\\b(0?[1-9]|1[0-2])\\s*[/\\-]\\s*(\\d{2}|\\d{4})\\b"),
              let validFromRegex = try? NSRegularExpression(pattern: "\\b(?:VALID\\s+FROM|MEMBER\\s+SINCE|SINCE|ISSUED)\\b"),
              let explicitRegex = try? NSRegularExpression(pattern: "\\b(?:EXP|EXPIRES|GOOD\\s+THRU|VALID\\s+THRU|THRU|UNTIL)\\b") else {
            return nil
        }
        var found: [(month: Int, year: Int, priority: Int)] = []
        for raw in lines {
            let upper = raw.uppercased()
            let upperRange = NSRange(upper.startIndex..., in: upper)
            let isExplicit = explicitRegex.firstMatch(in: upper, range: upperRange) != nil
            let isValidFrom = !isExplicit && validFromRegex.firstMatch(in: upper, range: upperRange) != nil
            let priority = isExplicit ? 3 : (isValidFrom ? 1 : 2)
            let range = NSRange(raw.startIndex..., in: raw)
            for match in dateRegex.matches(in: raw, range: range) {
                guard match.numberOfRanges >= 3,
                      let monthRange = Range(match.range(at: 1), in: raw),
                      let yearRange = Range(match.range(at: 2), in: raw),
                      let month = Int(raw[monthRange]),
                      let rawYearInt = Int(raw[yearRange]) else { continue }
                let year = raw[yearRange].count == 2 ? (2000 + rawYearInt) : rawYearInt
                guard month >= 1 && month <= 12 && year >= minYear && year <= maxYear else { continue }
                found.append((month, year, priority))
            }
        }
        found.sort { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            if lhs.year != rhs.year { return lhs.year > rhs.year }
            return lhs.month > rhs.month
        }
        guard let best = found.first else { return nil }
        return (best.month, best.year)
    }

    static func extractBackSideCvc(from backSideLines: [String], cardNumber: String? = nil) -> String? {
        let wantLength = expectedCvcLength(for: cardNumber)
        let cleanPan = cardNumber?.filter { $0.isASCII && $0.isNumber } ?? ""
        let labelled = try? NSRegularExpression(
            pattern: "\\b(?:CVC|CVV|CID|CSC|SECURITY\\s*CODE)\\b[^\\d]{0,8}(\\d{\(wantLength)})\\b",
            options: [.caseInsensitive]
        )
        for raw in backSideLines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let match = labelled?.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
               match.numberOfRanges >= 2,
               let codeRange = Range(match.range(at: 1), in: line) {
                return String(line[codeRange])
            }
        }
        let dateOrPhone = try? NSRegularExpression(pattern: "(?:[/-]\\d{2,4}|\\d{3}[.-]\\d{3}[.-]\\d{4})")
        let trailing = try? NSRegularExpression(pattern: "(?:^|\\s)(\\d{\(wantLength)})$")
        for raw in backSideLines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let range = NSRange(line.startIndex..., in: line)
            if dateOrPhone?.firstMatch(in: line, range: range) != nil { continue }
            if line.count == wantLength && line.allSatisfy({ $0.isASCII && $0.isNumber }) {
                if cleanPan.isEmpty || !cleanPan.hasSuffix(line) { return line }
            }
            if cleanPan.count >= 4 && line.hasPrefix(String(cleanPan.suffix(4))),
               let match = trailing?.firstMatch(in: line, range: range),
               match.numberOfRanges >= 2,
               let codeRange = Range(match.range(at: 1), in: line) {
                return String(line[codeRange])
            }
        }
        return nil
    }

    static func buildResult(
        number: String?,
        expiryMonth: Int?,
        expiryYear: Int?,
        cvc: String?,
        captureCvc: Bool,
        cancelled: Bool = false,
        manualFallback: Bool = false
    ) -> [String: Any] {
        if cancelled {
            var payload: [String: Any] = [
                "cancelled": true,
                "capturedFields": [String](),
                "partial": false,
            ]
            if manualFallback { payload["manualFallback"] = true }
            return payload
        }
        let cleanNumber = number.map { $0.filter { $0.isASCII && $0.isNumber } }
        let validNumber = cleanNumber.flatMap { isValidLuhn($0) ? $0 : nil }
        let validMonth = expiryMonth.flatMap { (1...12).contains($0) ? $0 : nil }
        let validYear = expiryYear.flatMap { (2000...2100).contains($0) ? $0 : nil }
        let hasExpiry = validMonth != nil && validYear != nil
        let wantCvc = expectedCvcLength(for: validNumber)
        let cleanCvc = cvc.map { $0.filter { $0.isASCII && $0.isNumber } }
        let validCvc = captureCvc ? cleanCvc.flatMap { $0.count == wantCvc ? $0 : nil } : nil

        var fields: [String] = []
        if validNumber != nil { fields.append("number") }
        if hasExpiry { fields.append("expiry") }
        if validCvc != nil { fields.append("cvc") }

        var payload: [String: Any] = [
            "cancelled": false,
            "capturedFields": fields,
            "partial": fields.count < (captureCvc ? 3 : 2),
        ]
        if let validNumber { payload["number"] = validNumber }
        if hasExpiry, let validMonth, let validYear {
            payload["expiryMonth"] = validMonth
            payload["expiryYear"] = validYear
        }
        if let validCvc { payload["cvc"] = validCvc }
        return payload
    }
}

#if CRAFT_PERMISSION_CAMERA && CRAFT_FEATURE_ML
/// Native camera payment-card scanner for `craft.cardScanner` (#662).
/// Runs Vision OCR strictly on device over transient camera frames, supports a
/// deliberate second-side CVC capture step, and releases all transient state on
/// completion, cancellation, or backgrounding without logging or caching secrets.
private final class CraftNativeCardScanner: NSObject {
    private static weak var activeController: CraftNativeCardScannerViewController?
    private static var activeToken: String?

    static func supportStatus() -> [String: Any] {
        guard AVCaptureDevice.default(for: .video) != nil else {
            return [
                "supported": false,
                "fields": [String](),
                "supportsBackSideCvc": false,
                "reason": "CAMERA_UNAVAILABLE",
            ]
        }
        return [
            "supported": true,
            "fields": ["number", "expiry", "cvc"],
            "supportsBackSideCvc": true,
        ]
    }

    static func scan(
        options: [String: Any],
        requestToken: String,
        isCancelled: @escaping () -> Bool,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        let captureCvc = (options["captureCvc"] as? Bool) ?? false
        let allowManualFallback = (options["allowManualFallback"] as? Bool) ?? true
        let title = (options["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let backSidePrompt = (options["backSidePrompt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        DispatchQueue.main.async {
            if isCancelled() {
                completion(.failure(CraftNativeActionError(code: "CANCELLED", message: "Card scan cancelled")))
                return
            }
            if activeToken != nil || activeController != nil {
                completion(.failure(CraftNativeActionError(code: "PRESENTATION_FAILED", message: "A card scan is already in progress")))
                return
            }
            activeToken = requestToken
            let releaseSlot: () -> Void = {
                if activeToken == requestToken {
                    activeToken = nil
                    activeController = nil
                }
            }
            let status = AVCaptureDevice.authorizationStatus(for: .video)
            let proceed: (Bool) -> Void = { granted in
                DispatchQueue.main.async {
                    if isCancelled() || activeToken != requestToken {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "CANCELLED", message: "Card scan cancelled")))
                        return
                    }
                    guard granted else {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "PERMISSION_DENIED", message: "Camera permission is required to scan a payment card")))
                        return
                    }
                    guard AVCaptureDevice.default(for: .video) != nil else {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Camera is unavailable on this device")))
                        return
                    }
                    guard let presenter = CraftPresenter.topViewController() else {
                        releaseSlot()
                        completion(.failure(CraftNativeActionError(code: "PRESENTATION_FAILED", message: "No active view controller to present card scanner")))
                        return
                    }
                    let scanner = CraftNativeCardScannerViewController(
                        captureCvc: captureCvc,
                        allowManualFallback: allowManualFallback,
                        scannerTitle: (title?.isEmpty == false ? title! : "Scan Card"),
                        backSidePrompt: (backSidePrompt?.isEmpty == false ? backSidePrompt! : "Flip card to scan printed CVC, or skip to enter manually")
                    ) { result in
                        releaseSlot()
                        completion(result)
                    }
                    activeController = scanner
                    let nav = UINavigationController(rootViewController: scanner)
                    nav.modalPresentationStyle = .fullScreen
                    presenter.present(nav, animated: true)
                }
            }
            switch status {
            case .authorized:
                proceed(true)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video, completionHandler: proceed)
            default:
                proceed(false)
            }
        }
    }

    static func cancel(requestToken: String) {
        DispatchQueue.main.async {
            guard activeToken == requestToken else { return }
            let controller = activeController
            activeToken = nil
            activeController = nil
            controller?.cancelExternally()
        }
    }
}

private final class CraftNativeCardScannerViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate {
    private enum Stage { case front, awaitingBackConfirmation, back }

    private let captureCvc: Bool
    private let allowManualFallback: Bool
    private let scannerTitle: String
    private let backSidePrompt: String
    private let completion: (Result<Any, CraftNativeActionError>) -> Void

    private let processingQueue = DispatchQueue(label: "dev.craft.card-scanner.ocr", qos: .userInitiated)
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var lifecycleObservers: [NSObjectProtocol] = []
    private var isProcessingFrame = false
    private var settled = false
    private var stage: Stage = .front

    // Transient in-memory OCR candidates; wiped on finish/cancel/background/deinit.
    private var pendingPan: String?
    private var panConfirmations = 0
    private var capturedNumber: String?
    private var capturedExpiry: (month: Int, year: Int)?
    private var pendingCvc: String?
    private var cvcConfirmations = 0
    private var capturedCvc: String?

    private let instructionLabel = UILabel()
    private let primaryActionButton = UIButton(type: .system)
    private let secondaryActionButton = UIButton(type: .system)

    init(
        captureCvc: Bool,
        allowManualFallback: Bool,
        scannerTitle: String,
        backSidePrompt: String,
        completion: @escaping (Result<Any, CraftNativeActionError>) -> Void
    ) {
        self.captureCvc = captureCvc
        self.allowManualFallback = allowManualFallback
        self.scannerTitle = scannerTitle
        self.backSidePrompt = backSidePrompt
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    deinit {
        clearSensitiveState()
        for observer in lifecycleObservers { NotificationCenter.default.removeObserver(observer) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        title = scannerTitle
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))
        if allowManualFallback {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Enter Manually", style: .plain, target: self, action: #selector(manualEntryTapped))
        }

        for name in [UIApplication.willResignActiveNotification, UIApplication.didEnterBackgroundNotification] {
            lifecycleObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.handleBackgroundInterruption()
            })
        }

        let session = AVCaptureSession()
        session.sessionPreset = .high
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            finish(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Camera is unavailable on this device")))
            return
        }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: processingQueue)
        guard session.canAddOutput(output) else {
            finish(.failure(CraftNativeActionError(code: "UNAVAILABLE", message: "Could not configure camera video output")))
            return
        }
        session.addOutput(output)

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.frame = view.layer.bounds
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)
        previewLayer = preview
        captureSession = session

        configureOverlay()

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }

    private func configureOverlay() {
        instructionLabel.text = "Position front of card in frame"
        instructionLabel.textColor = .white
        instructionLabel.font = .preferredFont(forTextStyle: .headline)
        instructionLabel.numberOfLines = 0
        instructionLabel.textAlignment = .center
        instructionLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        instructionLabel.layer.cornerRadius = 10
        instructionLabel.clipsToBounds = true
        instructionLabel.translatesAutoresizingMaskIntoConstraints = false

        var primaryConfig = UIButton.Configuration.filled()
        primaryConfig.title = "Use Scanned Details"
        primaryActionButton.configuration = primaryConfig
        primaryActionButton.isHidden = true
        primaryActionButton.translatesAutoresizingMaskIntoConstraints = false
        primaryActionButton.addTarget(self, action: #selector(primaryActionTapped), for: .touchUpInside)

        var secondaryConfig = UIButton.Configuration.tinted()
        secondaryConfig.title = "Skip CVC"
        secondaryActionButton.configuration = secondaryConfig
        secondaryActionButton.isHidden = true
        secondaryActionButton.translatesAutoresizingMaskIntoConstraints = false
        secondaryActionButton.addTarget(self, action: #selector(secondaryActionTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [instructionLabel, primaryActionButton, secondaryActionButton])
        controls.axis = .vertical
        controls.spacing = 12
        controls.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controls)
        NSLayoutConstraint.activate([
            controls.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            controls.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            controls.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopSession()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if !settled && isBeingDismissed {
            settle(.success(CraftCardTextParser.buildResult(
                number: nil, expiryMonth: nil, expiryYear: nil, cvc: nil,
                captureCvc: captureCvc, cancelled: true
            )))
        }
    }

    @objc private func cancelTapped() {
        finish(.success(CraftCardTextParser.buildResult(
            number: nil, expiryMonth: nil, expiryYear: nil, cvc: nil,
            captureCvc: captureCvc, cancelled: true
        )))
    }

    @objc private func manualEntryTapped() {
        finish(.success(CraftCardTextParser.buildResult(
            number: nil, expiryMonth: nil, expiryYear: nil, cvc: nil,
            captureCvc: captureCvc, cancelled: true, manualFallback: true
        )))
    }

    @objc private func primaryActionTapped() {
        switch stage {
        case .front:
            completeWithCurrentFields()
        case .awaitingBackConfirmation:
            stage = .back
            pendingCvc = nil
            cvcConfirmations = 0
            instructionLabel.text = "Position back of card to read printed CVC"
            primaryActionButton.isHidden = true
            secondaryActionButton.isHidden = false
            secondaryActionButton.configuration?.title = "Skip CVC & Review"
        case .back:
            completeWithCurrentFields()
        }
    }

    @objc private func secondaryActionTapped() {
        completeWithCurrentFields()
    }

    private func handleBackgroundInterruption() {
        clearSensitiveState()
        finish(.failure(CraftNativeActionError(code: "CANCELLED", message: "Card scan interrupted by background transition")))
    }

    func cancelExternally() {
        clearSensitiveState()
        finish(.failure(CraftNativeActionError(code: "CANCELLED", message: "Card scan cancelled")))
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !settled, !isProcessingFrame, stage != .awaitingBackConfirmation,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        isProcessingFrame = true
        let activeStage = stage
        let activeNumber = capturedNumber

        let request = VNRecognizeTextRequest { [weak self] request, _ in
            defer { self?.isProcessingFrame = false }
            guard let self, !self.settled,
                  let observations = request.results as? [VNRecognizedTextObservation] else { return }
            let lines = observations.compactMap { $0.topCandidates(1).first?.string }
            guard !lines.isEmpty else { return }
            DispatchQueue.main.async {
                self.handleRecognizedLines(lines, for: activeStage, existingNumber: activeNumber)
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.02

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        do {
            try handler.perform([request])
        } catch {
            isProcessingFrame = false
        }
    }

    private func handleRecognizedLines(_ lines: [String], for activeStage: Stage, existingNumber: String?) {
        guard !settled, stage == activeStage else { return }
        switch activeStage {
        case .front:
            if capturedNumber == nil, let pan = CraftCardTextParser.extractCardNumber(from: lines) {
                if pan == pendingPan {
                    panConfirmations += 1
                } else {
                    pendingPan = pan
                    panConfirmations = 1
                }
                if panConfirmations >= 2 {
                    capturedNumber = pan
                    primaryActionButton.isHidden = false
                }
            }
            if capturedExpiry == nil, let expiry = CraftCardTextParser.extractCardExpiry(from: lines) {
                capturedExpiry = expiry
            }
            if capturedNumber != nil && capturedExpiry != nil {
                if captureCvc {
                    stage = .awaitingBackConfirmation
                    instructionLabel.text = backSidePrompt
                    primaryActionButton.configuration?.title = "Scan Back for CVC"
                    primaryActionButton.isHidden = false
                    secondaryActionButton.configuration?.title = "Skip CVC & Review"
                    secondaryActionButton.isHidden = false
                } else {
                    completeWithCurrentFields()
                }
            } else if capturedNumber != nil {
                instructionLabel.text = "Card number captured. Hold steady for expiry or tap Use Scanned Details."
            }
        case .awaitingBackConfirmation:
            break
        case .back:
            if let cvc = CraftCardTextParser.extractBackSideCvc(from: lines, cardNumber: existingNumber ?? capturedNumber) {
                if cvc == pendingCvc {
                    cvcConfirmations += 1
                } else {
                    pendingCvc = cvc
                    cvcConfirmations = 1
                }
                if cvcConfirmations >= 2 {
                    capturedCvc = cvc
                    completeWithCurrentFields()
                }
            }
        }
    }

    private func completeWithCurrentFields() {
        let payload = CraftCardTextParser.buildResult(
            number: capturedNumber,
            expiryMonth: capturedExpiry?.month,
            expiryYear: capturedExpiry?.year,
            cvc: capturedCvc,
            captureCvc: captureCvc
        )
        clearSensitiveState()
        finish(.success(payload))
    }

    private func clearSensitiveState() {
        pendingPan = nil
        panConfirmations = 0
        capturedNumber = nil
        capturedExpiry = nil
        pendingCvc = nil
        cvcConfirmations = 0
        capturedCvc = nil
    }

    private func stopSession() {
        if let session = captureSession, session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.stopRunning()
            }
        }
    }

    private func finish(_ result: Result<Any, CraftNativeActionError>) {
        guard !settled else { return }
        clearSensitiveState()
        stopSession()
        if presentingViewController != nil {
            dismiss(animated: true) { [weak self] in
                self?.settle(result)
            }
        } else {
            settle(result)
        }
    }

    private func settle(_ result: Result<Any, CraftNativeActionError>) {
        guard !settled else { return }
        settled = true
        completion(result)
    }
}
#endif
