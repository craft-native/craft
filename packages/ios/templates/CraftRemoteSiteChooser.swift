import CryptoKit
import SwiftUI
import UIKit
import WebKit

/// Canonical HTTPS origin validated by the first-launch remote site chooser (#601).
struct CraftRemoteSiteOrigin: Equatable {
    let host: String
    let port: Int?

    var formattedHost: String {
        host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
    }

    var originString: String {
        if let port { return "https://\(formattedHost):\(port)" }
        return "https://\(formattedHost)"
    }

    var displayHost: String {
        if let port { return "\(formattedHost):\(port)" }
        return host
    }

    /// Stable per-origin UUID for `WKWebsiteDataStore(forIdentifier:)`, so each
    /// selected origin (including different ports on the same host) keeps its
    /// own persistent cookies and storage isolated from every other workspace.
    var storeIdentifier: UUID {
        let digest = Array(SHA256.hash(data: Data("craft.remoteSite.store:\(originString)".utf8)))
        var bytes: [UInt8] = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    func url(path: String) -> URL? {
        let normalized = path.hasPrefix("/") ? path : "/\(path)"
        return URL(string: originString + normalized)
    }

    func matches(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil,
              let candidateHost = url.host?.lowercased(), !candidateHost.isEmpty else {
            return false
        }
        let normalizedPort = url.port == 443 ? nil : url.port
        return candidateHost == host && normalizedPort == port
    }

    static func parse(_ raw: String) -> Result<CraftRemoteSiteOrigin, CraftRemoteSiteError> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.invalidURL("Enter an HTTPS workspace address.")) }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return .failure(.invalidURL("Workspace address cannot contain spaces."))
        }

        let candidate: String
        if trimmed.contains("://") {
            candidate = trimmed
        } else {
            // Reject explicit non-HTTPS schemes without slashes (e.g. javascript:, data:, mailto:),
            // while still accepting bare host or host:port inputs.
            let authority = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
            if let colon = authority.firstIndex(of: ":"), !authority.hasPrefix("[") {
                let after = authority[authority.index(after: colon)...]
                guard !after.isEmpty, after.allSatisfy(\.isNumber) else {
                    return .failure(.invalidURL("Only HTTPS workspace addresses are supported."))
                }
            }
            candidate = "https://\(trimmed)"
        }

        guard let components = URLComponents(string: candidate) else {
            return .failure(.invalidURL("Enter a valid HTTPS workspace address."))
        }
        guard components.scheme?.lowercased() == "https" else {
            return .failure(.invalidURL("Workspace address must use HTTPS."))
        }
        guard components.user == nil, components.password == nil else {
            return .failure(.invalidURL("Workspace address must not contain embedded credentials."))
        }
        guard let rawHost = components.host?.lowercased(), !rawHost.isEmpty else {
            return .failure(.invalidURL("Enter a valid HTTPS workspace host."))
        }
        if let port = components.port {
            guard (1...65535).contains(port) else {
                return .failure(.invalidURL("Workspace port must be between 1 and 65535."))
            }
            return .success(CraftRemoteSiteOrigin(host: rawHost, port: port == 443 ? nil : port))
        }
        return .success(CraftRemoteSiteOrigin(host: rawHost, port: nil))
    }
}

enum CraftRemoteSiteError: LocalizedError, Equatable {
    case invalidURL(String)
    case crossOriginRedirect
    case cancelled
    case network(String)
    case unexpectedStatus(Int)
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL(let message): return message
        case .crossOriginRedirect: return "The server redirected away from the selected origin."
        case .cancelled: return "Verification was cancelled."
        case .network(let message): return message
        case .unexpectedStatus(let code): return "Workspace verification failed (HTTP \(code))."
        case .invalidResponse(let message): return message
        }
    }
}

/// Performs a credential-free HTTPS verification request against the selected
/// origin before opening it in WebKit.
final class CraftRemoteSiteVerifier {
    static let maxResponseBytes = 1 * 1024 * 1024
    static let maxRedirects = 5

    private final class TaskBox: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var cancelled = false

        func setAndCheckCancelled(_ task: URLSessionDataTask) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if cancelled { return true }
            self.task = task
            return false
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let current = task
            lock.unlock()
            current?.cancel()
        }
    }

    private final class SameOriginRedirectDelegate: NSObject, URLSessionDataDelegate {
        let origin: CraftRemoteSiteOrigin
        let maxResponseBytes: Int
        let maxRedirects: Int

        private let lock = NSLock()
        private var blockedCrossOriginRedirect = false
        private var tooManyRedirects = false
        private var tooLarge = false
        private var redirectCount = 0
        private var buffer = Data()
        private var response: URLResponse?
        private var continuation: CheckedContinuation<(Data, URLResponse), Error>?

        init(origin: CraftRemoteSiteOrigin, maxResponseBytes: Int, maxRedirects: Int) {
            self.origin = origin
            self.maxResponseBytes = maxResponseBytes
            self.maxRedirects = maxRedirects
        }

        func attach(continuation: CheckedContinuation<(Data, URLResponse), Error>) {
            lock.lock()
            self.continuation = continuation
            lock.unlock()
        }

        func completeIfUnstarted(with error: Error) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(throwing: error)
        }

        func snapshotFlags() -> (crossOrigin: Bool, tooManyRedirects: Bool, tooLarge: Bool) {
            lock.lock()
            defer { lock.unlock() }
            return (blockedCrossOriginRedirect, tooManyRedirects, tooLarge)
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            lock.lock()
            redirectCount += 1
            let exceeded = redirectCount > maxRedirects
            if exceeded {
                tooManyRedirects = true
            }
            lock.unlock()

            if exceeded {
                task.cancel()
                completionHandler(nil)
                return
            }

            guard origin.matches(request.url) else {
                lock.lock()
                blockedCrossOriginRedirect = true
                lock.unlock()
                task.cancel()
                completionHandler(nil)
                return
            }

            var sanitized = request
            sanitized.httpShouldHandleCookies = false
            if let fields = sanitized.allHTTPHeaderFields {
                for key in fields.keys {
                    let lower = key.lowercased()
                    if lower == "authorization" || lower == "cookie" || lower == "proxy-authorization" {
                        sanitized.setValue(nil, forHTTPHeaderField: key)
                    }
                }
            }
            completionHandler(sanitized)
        }

        func urlSession(
            _ session: URLSession,
            dataTask: URLSessionDataTask,
            didReceive response: URLResponse,
            completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
        ) {
            lock.lock()
            self.response = response
            if response.expectedContentLength > Int64(maxResponseBytes) {
                tooLarge = true
                lock.unlock()
                completionHandler(.cancel)
                return
            }
            lock.unlock()
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            lock.lock()
            if tooLarge || buffer.count + data.count > maxResponseBytes {
                tooLarge = true
                lock.unlock()
                dataTask.cancel()
                return
            }
            buffer.append(data)
            lock.unlock()
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            lock.lock()
            let pending = continuation
            continuation = nil
            let collected = buffer
            let finalResponse = response ?? task.response
            lock.unlock()

            guard let pending else { return }
            if let error {
                pending.resume(throwing: error)
            } else if let finalResponse {
                pending.resume(returning: (collected, finalResponse))
            } else {
                pending.resume(throwing: URLError(.badServerResponse))
            }
        }
    }

    static func verify(
        origin: CraftRemoteSiteOrigin,
        chooser: CraftConfig.RemoteSiteChooser,
        timeoutSeconds: Double,
        configuration: URLSessionConfiguration = .ephemeral
    ) async -> Result<Void, CraftRemoteSiteError> {
        guard let verifyURL = origin.url(path: chooser.verifyPath) else {
            return .failure(.invalidURL("Could not construct verification URL."))
        }

        let timeout = timeoutSeconds.isFinite ? max(1, timeoutSeconds) : 15
        let sessionConfig = (configuration.copy() as? URLSessionConfiguration) ?? URLSessionConfiguration.ephemeral
        sessionConfig.httpCookieStorage = nil
        sessionConfig.httpShouldSetCookies = false
        sessionConfig.urlCredentialStorage = nil
        sessionConfig.urlCache = nil
        sessionConfig.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        sessionConfig.timeoutIntervalForRequest = timeout
        sessionConfig.timeoutIntervalForResource = timeout

        let delegate = SameOriginRedirectDelegate(
            origin: origin,
            maxResponseBytes: maxResponseBytes,
            maxRedirects: maxRedirects
        )
        let session = URLSession(configuration: sessionConfig, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var request = URLRequest(
            url: verifyURL,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: timeout
        )
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let taskBox = TaskBox()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    if Task.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    delegate.attach(continuation: continuation)
                    let task = session.dataTask(with: request)
                    if taskBox.setAndCheckCancelled(task) {
                        task.cancel()
                        delegate.completeIfUnstarted(with: CancellationError())
                        return
                    }
                    task.resume()
                }
            } onCancel: {
                taskBox.cancel()
            }
        } catch {
            let flags = delegate.snapshotFlags()
            if flags.crossOrigin {
                return .failure(.crossOriginRedirect)
            }
            if flags.tooManyRedirects {
                return .failure(.network("Workspace verification exceeded the redirect limit."))
            }
            if flags.tooLarge {
                return .failure(.invalidResponse("Workspace verification response was too large."))
            }
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                return .failure(.cancelled)
            }
            return .failure(.network(error.localizedDescription))
        }

        if Task.isCancelled {
            return .failure(.cancelled)
        }
        let flags = delegate.snapshotFlags()
        if flags.crossOrigin {
            return .failure(.crossOriginRedirect)
        }
        if flags.tooManyRedirects {
            return .failure(.network("Workspace verification exceeded the redirect limit."))
        }
        if flags.tooLarge {
            return .failure(.invalidResponse("Workspace verification response was too large."))
        }
        guard let http = response as? HTTPURLResponse else {
            return .failure(.invalidResponse("Verification did not return an HTTP response."))
        }
        guard origin.matches(http.url) else {
            return .failure(.crossOriginRedirect)
        }
        guard (200...299).contains(http.statusCode) else {
            return .failure(.unexpectedStatus(http.statusCode))
        }

        let jsonObject: Any
        do {
            jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            return .failure(.invalidResponse("This address did not return a valid workspace response."))
        }
        guard let dict = jsonObject as? [String: Any] else {
            return .failure(.invalidResponse("This address did not return a valid workspace object."))
        }

        if let expected = chooser.expectedJson {
            for (key, expectedValue) in expected {
                guard let actual = dict[key], expectedValue.matches(actual) else {
                    return .failure(.invalidResponse("This address is not a compatible workspace."))
                }
            }
        }
        return .success(())
    }
}

@MainActor
final class CraftRemoteSiteController: ObservableObject {
    static let selectedOriginDefaultsKey = "craft.remoteSite.selectedOrigin"

    @Published private(set) var selectedOrigin: CraftRemoteSiteOrigin?
    @Published var isShowingSwitcher = false

    let config: CraftConfig
    let chooser: CraftConfig.RemoteSiteChooser
    private let defaults: UserDefaults
    private var verificationGeneration: UInt64 = 0

    init(config: CraftConfig, chooser: CraftConfig.RemoteSiteChooser, defaults: UserDefaults = .standard) {
        self.config = config
        self.chooser = chooser
        self.defaults = defaults
        if let saved = defaults.string(forKey: Self.selectedOriginDefaultsKey),
           case .success(let origin) = CraftRemoteSiteOrigin.parse(saved) {
            self.selectedOrigin = origin
        }
    }

    func cancelPendingVerification() {
        verificationGeneration &+= 1
    }

    func verifyAndSelect(_ rawInput: String) async -> String? {
        let origin: CraftRemoteSiteOrigin
        switch CraftRemoteSiteOrigin.parse(rawInput) {
        case .success(let parsed):
            origin = parsed
        case .failure(let error):
            return error.localizedDescription
        }

        verificationGeneration &+= 1
        let generation = verificationGeneration
        let result = await CraftRemoteSiteVerifier.verify(
            origin: origin,
            chooser: chooser,
            timeoutSeconds: config.requestTimeoutSeconds
        )
        guard !Task.isCancelled, generation == verificationGeneration else {
            return nil
        }
        switch result {
        case .success:
            defaults.set(origin.originString, forKey: Self.selectedOriginDefaultsKey)
            selectedOrigin = origin
            isShowingSwitcher = false
            return nil
        case .failure(.cancelled):
            return nil
        case .failure(let error):
            return error.localizedDescription
        }
    }
}

struct CraftRemoteSiteShell: View {
    @StateObject private var controller: CraftRemoteSiteController

    init(config: CraftConfig, chooser: CraftConfig.RemoteSiteChooser) {
        _controller = StateObject(wrappedValue: CraftRemoteSiteController(config: config, chooser: chooser))
    }

    var body: some View {
        Group {
            if let origin = controller.selectedOrigin {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Text(origin.displayHost)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("craft-active-site-host")
                        Spacer(minLength: 8)
                        Button(controller.chooser.switchLabel ?? "Switch Site") {
                            controller.isShowingSwitcher = true
                        }
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("craft-switch-site")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemBackground))
                    Divider()
                    CraftRemoteSiteWebView(
                        origin: origin,
                        config: controller.config,
                        startPath: controller.chooser.startPath ?? "/"
                    )
                    .id(origin.originString)
                }
                .sheet(isPresented: $controller.isShowingSwitcher) {
                    CraftRemoteSiteChooserForm(
                        controller: controller,
                        initialInput: origin.originString,
                        allowCancel: true
                    )
                }
            } else {
                CraftRemoteSiteChooserForm(
                    controller: controller,
                    initialInput: "",
                    allowCancel: false
                )
            }
        }
    }
}

private struct CraftRemoteSiteChooserForm: View {
    @ObservedObject var controller: CraftRemoteSiteController
    @State private var inputURL: String
    @State private var errorMessage: String?
    @State private var isVerifying = false
    @State private var verifyTask: Task<Void, Never>?
    let allowCancel: Bool

    init(controller: CraftRemoteSiteController, initialInput: String, allowCancel: Bool) {
        self.controller = controller
        _inputURL = State(initialValue: initialInput)
        self.allowCancel = allowCancel
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(controller.chooser.title ?? controller.config.appName)
                    .font(.title2.bold())
                Text(controller.chooser.subtitle ?? "Enter the HTTPS address of your workspace.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField(
                    controller.chooser.placeholder ?? "https://workspace.example.com",
                    text: $inputURL
                )
                .textFieldStyle(.roundedBorder)
                .keyboardType(.URL)
                .textContentType(.URL)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.go)
                .disabled(isVerifying)
                .accessibilityIdentifier("craft-site-url-field")
                .onSubmit { submit() }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("craft-site-error")
                }

                Button(action: submit) {
                    HStack {
                        Spacer()
                        if isVerifying {
                            ProgressView()
                                .padding(.trailing, 6)
                        }
                        Text(controller.chooser.submitLabel ?? "Continue")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isVerifying || inputURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("craft-site-submit")

                Spacer()
            }
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("craft-site-chooser")
            .toolbar {
                if allowCancel {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            cancelVerification()
                            controller.isShowingSwitcher = false
                        }
                        .accessibilityIdentifier("craft-site-cancel")
                    }
                }
            }
            .onDisappear {
                cancelVerification()
            }
        }
    }

    private func cancelVerification() {
        verifyTask?.cancel()
        verifyTask = nil
        controller.cancelPendingVerification()
        isVerifying = false
    }

    private func submit() {
        guard !isVerifying else { return }
        verifyTask?.cancel()
        errorMessage = nil
        isVerifying = true
        let candidate = inputURL
        verifyTask = Task {
            let failure = await controller.verifyAndSelect(candidate)
            guard !Task.isCancelled else { return }
            verifyTask = nil
            isVerifying = false
            errorMessage = failure
        }
    }
}

/// Ordinary WKWebView isolated to a single verified remote origin with its own
/// persistent `WKWebsiteDataStore` and zero Craft native script handlers.
struct CraftRemoteSiteWebView: UIViewRepresentable {
    let origin: CraftRemoteSiteOrigin
    let config: CraftConfig
    let startPath: String

    func makeCoordinator() -> Coordinator {
        Coordinator(origin: origin, config: config)
    }

    func makeUIView(context: Context) -> WKWebView {
        let webConfig = WKWebViewConfiguration()
        webConfig.defaultWebpagePreferences.allowsContentJavaScript = true
        webConfig.allowsInlineMediaPlayback = true
        webConfig.allowsPictureInPictureMediaPlayback = true
        if #available(iOS 17.0, *) {
            webConfig.websiteDataStore = WKWebsiteDataStore(forIdentifier: origin.storeIdentifier)
        }
        // Intentionally install no Craft message handlers or window.craft user
        // scripts so user-chosen web origins receive ordinary WebKit behavior (#601).
        let webView = WKWebView(frame: .zero, configuration: webConfig)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsLinkPreview = config.allowsLinkPreview ?? false
        webView.allowsBackForwardNavigationGestures = config.swipeNavigation ?? true
        webView.backgroundColor = config.resolvedBackgroundColor
        webView.scrollView.backgroundColor = config.resolvedBackgroundColor
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        if let startURL = origin.url(path: startPath) {
            webView.load(URLRequest(url: startURL))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let origin: CraftRemoteSiteOrigin
        let config: CraftConfig

        init(origin: CraftRemoteSiteOrigin, config: CraftConfig) {
            self.origin = origin
            self.config = config
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            if navigationAction.targetFrame == nil {
                decisionHandler(.allow)
                return
            }
            if navigationAction.targetFrame?.isMainFrame != true {
                let scheme = url.scheme?.lowercased() ?? ""
                decisionHandler(["https", "about", "data", "blob"].contains(scheme) ? .allow : .cancel)
                return
            }
            if origin.matches(url) {
                decisionHandler(.allow)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if ["https", "http", "mailto", "tel"].contains(scheme) {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            if origin.matches(url) {
                webView.load(navigationAction.request)
            } else if let scheme = url.scheme?.lowercased(), ["https", "http", "mailto", "tel"].contains(scheme) {
                UIApplication.shared.open(url)
            }
            return nil
        }

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            if !CraftPresenter.present(alert, from: webView) { completionHandler() }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            if !CraftPresenter.present(alert, from: webView) { completionHandler(false) }
        }

        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(alert.textFields?.first?.text) })
            if !CraftPresenter.present(alert, from: webView) { completionHandler(nil) }
        }
    }
}
