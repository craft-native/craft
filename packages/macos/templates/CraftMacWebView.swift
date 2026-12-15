#if CRAFT_WEBKIT
import AppKit
import CryptoKit
import UniformTypeIdentifiers
import WebKit

// Web content for the AppKit host: one WKWebView per tab, for apps built with
// `buildMacOSNative({ webkit: true })` (a browser, a help viewer). The app's
// own screens still render as native controls through zig-js; only the pages
// a `<WebView>` shows are web content. Without the flag none of this is
// compiled and the host links no WebKit at all.
//
// Tabs belong to `CraftMacWebTabs`, not to the view showing them, so a tab
// keeps its page while the screen re-renders, moves between split panes, or
// is not on screen at all. A `<WebView tab="...">` decides where it appears.

/// One WKWebViewConfiguration per profile. Every tab of a profile shares its
/// website data store (cookies, storage, cache); profiles never share one.
final class CraftMacWebProfiles {
    static let shared = CraftMacWebProfiles()
    private var configurations: [String: WKWebViewConfiguration] = [:]

    /// Safari's own suffix, so sites serve the desktop Safari experience rather than an unknown WebKit embedder's.
    static let userAgentSuffix: String = {
        let safari = Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "26.0"
        return "Version/\(safari) Safari/605.1.15"
    }()

    /// `ephemeral` keeps nothing on disk (a private window); named profiles persist under their own identifier.
    func configuration(profile: String, ephemeral: Bool) -> WKWebViewConfiguration {
        let key = (ephemeral ? "ephemeral:" : "") + profile
        if let existing = configurations[key] { return existing.copy() as! WKWebViewConfiguration }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store(profile: profile, ephemeral: ephemeral)
        configuration.applicationNameForUserAgent = Self.userAgentSuffix
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.preferences.isFraudulentWebsiteWarningEnabled = true
        configuration.allowsAirPlayForMediaPlayback = true
        configurations[key] = configuration
        return configuration.copy() as! WKWebViewConfiguration
    }

    /// One store per private profile for as long as the app runs, so clearing data or adding
    /// cookies reaches the store its tabs use (each `.nonPersistent()` call makes a new, empty one).
    private var ephemeralStores: [String: WKWebsiteDataStore] = [:]

    func store(profile: String, ephemeral: Bool) -> WKWebsiteDataStore {
        if ephemeral {
            if let existing = ephemeralStores[profile] { return existing }
            let made = WKWebsiteDataStore.nonPersistent()
            ephemeralStores[profile] = made
            return made
        }
        if profile == "default" { return .default() }
        if #available(macOS 14.0, *) { return WKWebsiteDataStore(forIdentifier: Self.identifier(profile)) }
        return .default()
    }

    /// A stable UUID per profile name, so a profile finds its data again on every launch.
    static func identifier(_ profile: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("craft.web.profile:" + profile).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50; bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}

/// A tab: its WKWebView, the screen it reports to, and the state it reports.
final class CraftMacTab: NSObject, WKNavigationDelegate, WKUIDelegate {
    let id: String
    let profile: String
    let ephemeral: Bool
    let view: WKWebView
    /// The window whose script hears this tab's events. Showing the tab in another window moves it there.
    weak var owner: CraftMacRuntime?
    private var observations: [NSKeyValueObservation] = []
    private var statePending = false
    private var lastFavicon = ""
    private let ownContent: Bool
    private var crashTimestamps: [CFAbsoluteTime] = []
    private static let maxCrashReloadsPerWindow = 3
    private static let crashReloadWindowSeconds: CFAbsoluteTime = 60
    private(set) var isMuted = false
    private(set) var isAudible = false

    init(id: String, profile: String, ephemeral: Bool, configuration: WKWebViewConfiguration, owner: CraftMacRuntime?, ownContent: Bool = true) {
        self.id = id; self.profile = profile; self.ephemeral = ephemeral; self.owner = owner; self.ownContent = ownContent
        // Its own content controller, so a site allowed past the blockers is allowed in this tab only.
        // A `window.open` child must take WebKit's configuration as given, and shares its opener's.
        if ownContent { configuration.userContentController = WKUserContentController() }
        view = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.allowsMagnification = true
        view.autoresizingMask = [.width, .height]
        view.setAccessibilityIdentifier("web:\(id)")
        // KVO fires once per property per change; a page load changes several at once.
        // They are reported together, at most once per run-loop turn.
        let report: (Any, Any) -> Void = { [weak self] _, _ in self?.scheduleState() }
        observations = [
            view.observe(\.title, changeHandler: report), view.observe(\.url, changeHandler: report),
            view.observe(\.estimatedProgress, changeHandler: report), view.observe(\.isLoading, changeHandler: report),
            view.observe(\.canGoBack, changeHandler: report), view.observe(\.canGoForward, changeHandler: report),
            view.observe(\.hasOnlySecureContent, changeHandler: report), view.observe(\.themeColor, changeHandler: report),
            view.observe(\.cameraCaptureState, changeHandler: report), view.observe(\.microphoneCaptureState, changeHandler: report),
        ]
        if ownContent {
            CraftMacContentRules.shared.apply(to: self, host: nil)
            CraftMacUserScripts.shared.apply(to: view.configuration.userContentController)
        }
    }

    /// The site on screen is allowed past the content blockers (or no longer is).
    private(set) var blockingHost: String?

    var state: [String: Any] {
        var state: [String: Any] = [
            "tab": id, "profile": profile, "private": ephemeral,
            "title": view.title ?? "", "url": view.url?.absoluteString ?? "",
            "progress": view.estimatedProgress, "loading": view.isLoading,
            "canGoBack": view.canGoBack, "canGoForward": view.canGoForward,
            "secure": view.hasOnlySecureContent, "zoom": view.pageZoom,
            "camera": view.cameraCaptureState == .active, "microphone": view.microphoneCaptureState == .active,
            "muted": isMuted, "audible": isAudible,
        ]
        if let color = view.themeColor?.usingColorSpace(.sRGB) {
            state["themeColor"] = String(format: "#%02x%02x%02x", Int(round(color.redComponent * 255)), Int(round(color.greenComponent * 255)), Int(round(color.blueComponent * 255)))
        }
        return state
    }

    func emit(_ type: String, _ detail: [String: Any] = [:]) {
        var payload = detail; payload["tab"] = id; payload["type"] = type
        owner?.send("CRAFT_EVENT", ["event": "craftWebView", "detail": payload])
    }

    func scheduleState() {
        guard !statePending else { return }
        statePending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.statePending = false
            self.emit("state", self.state)
            self.refreshMediaState()
        }
    }

    func refreshMediaState(completion: ((String) -> Void)? = nil) {
        if #available(macOS 12.0, *) {
            view.requestMediaPlaybackState { [weak self] state in
                let label: String
                switch state {
                case .playing: label = "playing"
                case .paused: label = "paused"
                case .suspended: label = "suspended"
                default: label = "none"
                }
                if let self {
                    let audible = (state == .playing) && !self.isMuted
                    if audible != self.isAudible {
                        self.isAudible = audible
                        self.emit("state", self.state)
                    }
                }
                completion?(label)
            }
        } else {
            completion?("none")
        }
    }

    func applyMute(_ muted: Bool) {
        isMuted = muted
        if muted { isAudible = false }
        let flag = muted ? "true" : "false"
        let script = """
        (() => {
          window.__craftMuted = \(flag);
          const apply = (root) => {
            if (!root || !root.querySelectorAll) return;
            for (const el of root.querySelectorAll('audio, video')) {
              if (window.__craftMuted) {
                if (el.dataset.craftWasMuted === undefined) el.dataset.craftWasMuted = el.muted ? '1' : '0';
                el.muted = true;
              } else if (el.dataset.craftWasMuted !== undefined) {
                el.muted = el.dataset.craftWasMuted === '1';
                delete el.dataset.craftWasMuted;
              } else {
                el.muted = false;
              }
            }
          };
          apply(document);
          if (!window.__craftMuteBound) {
            window.__craftMuteBound = true;
            document.addEventListener('play', (e) => { if (window.__craftMuted && e.target && 'muted' in e.target) e.target.muted = true; }, true);
          }
        })()
        """
        view.evaluateJavaScript(script, in: nil, in: .defaultClient) { _ in }
        scheduleState()
    }

    func close() {
        observations.forEach { $0.invalidate() }; observations.removeAll()
        view.stopLoading()
        view.navigationDelegate = nil; view.uiDelegate = nil
        if ownContent {
            view.configuration.userContentController.removeAllScriptMessageHandlers()
            view.configuration.userContentController.removeAllUserScripts()
        }
        view.removeFromSuperview()
    }

    // MARK: navigation

    #if DEBUG
    static let defaultInspectable = true
    #else
    static let defaultInspectable = false
    #endif

    static let pageSchemes: Set<String> = ["http", "https", "about"]
    private static let subframeSchemes: Set<String> = ["http", "https", "about", "data", "blob"]
    private static let maxOpenTabs = 64
    private static let blockedExternalSchemes: Set<String> = ["file", "data", "javascript", "blob", "about"]
    private static let defaultExternalSchemes: Set<String> = ["https", "http", "mailto", "tel"]

    static var configuredAppSchemes: Set<String> {
        guard let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else { return [] }
        var schemes = Set<String>()
        for entry in urlTypes {
            for raw in (entry["CFBundleURLSchemes"] as? [String] ?? []) {
                let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !normalized.isEmpty { schemes.insert(normalized) }
            }
        }
        return schemes
    }

    static func isAllowedExternalScheme(_ scheme: String, appSchemes: Set<String> = configuredAppSchemes) -> Bool {
        let normalized = scheme.lowercased()
        guard !normalized.isEmpty, !blockedExternalSchemes.contains(normalized) else { return false }
        return defaultExternalSchemes.contains(normalized) || appSchemes.contains(normalized)
    }

    static func canOpenExternally(url: URL, isMainFrame: Bool, isUserGesture: Bool, appSchemes: Set<String> = configuredAppSchemes) -> Bool {
        guard isMainFrame, isUserGesture, let scheme = url.scheme else { return false }
        return isAllowedExternalScheme(scheme, appSchemes: appSchemes)
    }

    static func isAllowedNavigationURL(_ url: URL, appSchemes: Set<String> = configuredAppSchemes) -> Bool {
        guard let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return false }
        if scheme == "javascript" || scheme == "file" { return false }
        return pageSchemes.contains(scheme) || appSchemes.contains(scheme)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "javascript" || scheme == "file" { decisionHandler(.cancel); return }
        // Only allowlisted external schemes (mailto:, tel:, and configured app schemes) may launch
        // external apps, and only from a main-frame user gesture.
        let targetIsMainFrame = action.targetFrame?.isMainFrame ?? true
        let allowedSchemes = targetIsMainFrame ? Self.pageSchemes : Self.subframeSchemes
        if !allowedSchemes.contains(scheme) {
            let isMainFrame = action.sourceFrame.isMainFrame && targetIsMainFrame
            let isUserGesture = action.navigationType == .linkActivated
            if Self.canOpenExternally(url: url, isMainFrame: isMainFrame, isUserGesture: isUserGesture),
               NSWorkspace.shared.urlForApplication(toOpen: url) != nil {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel); return
        }
        if action.shouldPerformDownload { decisionHandler(.download); return }
        // The blockers follow the site in the main frame: a site the person allowed loads without them.
        if action.targetFrame?.isMainFrame ?? true, let host = url.host?.lowercased(), host != blockingHost {
            blockingHost = host
            CraftMacContentRules.shared.apply(to: self, host: host)
        }
        // ⌥-click downloads the linked resource directly, as Safari and Arc do.
        if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame ?? true,
           action.modifierFlags.contains(.option), !action.modifierFlags.contains(.command) {
            decisionHandler(.download); return
        }
        // ⌘-click (and middle click) opens the link in a new tab, as every browser does; the screen decides where.
        if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame ?? true,
           action.modifierFlags.contains(.command) || action.buttonNumber == 2 {
            emit("open", ["url": url.absoluteString, "background": !action.modifierFlags.contains(.shift), "reason": "modifier"])
            decisionHandler(.cancel); return
        }
        // ⇧-click (without ⌘) opens the link in Peek over the current page, as Arc does.
        if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame ?? true,
           action.modifierFlags.contains(.shift) {
            emit("open", ["url": url.absoluteString, "shift": true, "reason": "peek"])
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let attachment = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true
        decisionHandler(response.isForMainFrame && (attachment || !response.canShowMIMEType) ? .download : .allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { CraftMacDownloads.shared.adopt(download, tab: self) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { CraftMacDownloads.shared.adopt(download, tab: self) }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { emit("navigationStart", ["url": webView.url?.absoluteString ?? ""]) }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        emit("navigationFinish", ["url": webView.url?.absoluteString ?? ""])
        readFavicon()
        if isMuted { applyMute(true) }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    private func failed(_ error: Error) {
        let nsError = error as NSError
        // A navigation replaced by another one, or turned into a download, is not a failure.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        let failingURL = (nsError.userInfo[NSURLErrorFailingURLErrorKey] as? URL)?.absoluteString ?? view.url?.absoluteString ?? ""
        emit("navigationError", ["url": failingURL, "code": nsError.code, "domain": nsError.domain, "message": nsError.localizedDescription])
    }

    /// The page's renderer died (out of memory, a crash). Reload up to 3 times per 60s window to avoid spin loops.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        let now = CFAbsoluteTimeGetCurrent()
        crashTimestamps.removeAll { now - $0 > Self.crashReloadWindowSeconds }
        if crashTimestamps.count < Self.maxCrashReloadsPerWindow {
            crashTimestamps.append(now)
            emit("crashed", ["url": webView.url?.absoluteString ?? "", "reloading": true])
            webView.reload()
        } else {
            emit("crashed", ["url": webView.url?.absoluteString ?? "", "reloading": false, "rateLimited": true])
        }
    }

    /// The icon the page declares, else `/favicon.ico`. Read in an isolated world the page's scripts cannot see.
    private func readFavicon() {
        let script = """
        (() => { const links = [...document.querySelectorAll('link[rel~="icon"], link[rel="apple-touch-icon"]')]
          .map(l => ({ href: l.href, size: parseInt((l.sizes && l.sizes.value || '').split('x')[0]) || (l.rel.includes('apple') ? 180 : 16) }))
          .filter(l => l.href).sort((a, b) => Math.abs(a.size - 32) - Math.abs(b.size - 32));
          return links.length ? links[0].href : (location.protocol.startsWith('http') ? location.origin + '/favicon.ico' : '') })()
        """
        view.evaluateJavaScript(script, in: nil, in: .defaultClient) { [weak self] result in
            guard let self, case .success(let value) = result, let href = value as? String, !href.isEmpty, href != self.lastFavicon else { return }
            self.lastFavicon = href
            self.emit("favicon", ["url": href])
        }
    }

    // MARK: windows, dialogs, files

    /// `window.open` and `target=_blank`. WebKit needs the new view right now, so the tab is
    /// created here and announced; the screen adopts it by id like any other tab.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard CraftMacWebTabs.shared.tabs.count < Self.maxOpenTabs else { return nil }
        if let url = action.request.url {
            let scheme = url.scheme?.lowercased() ?? ""
            guard Self.pageSchemes.contains(scheme) else { return nil }
        }
        let child = CraftMacWebTabs.shared.make(profile: profile, ephemeral: ephemeral, configuration: configuration, owner: owner, ownContent: false)
        let popup = windowFeatures.width != nil || windowFeatures.height != nil
        var detail: [String: Any] = ["child": child.id, "url": action.request.url?.absoluteString ?? "", "popup": popup, "reason": "script"]
        if popup { detail["width"] = windowFeatures.width?.doubleValue ?? 0; detail["height"] = windowFeatures.height?.doubleValue ?? 0 }
        emit("open", detail)
        return child.view
    }

    func webViewDidClose(_ webView: WKWebView) { emit("close") }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        present(message, frame: frame, buttons: ["OK"]) { _, _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        present(message, frame: frame, buttons: ["OK", "Cancel"]) { response, _ in completionHandler(response == .alertFirstButtonReturn) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        present(prompt, frame: frame, buttons: ["OK", "Cancel"], input: defaultText ?? "") { response, text in completionHandler(response == .alertFirstButtonReturn ? text : nil) }
    }
    private func present(_ message: String, frame: WKFrameInfo, buttons: [String], input: String? = nil, done: @escaping (NSApplication.ModalResponse, String) -> Void) {
        let alert = NSAlert()
        alert.messageText = frame.securityOrigin.host.isEmpty ? "This page says" : "\(frame.securityOrigin.host) says"
        alert.informativeText = message
        buttons.forEach { alert.addButton(withTitle: $0) }
        let field = input.map { value -> NSTextField in let field = NSTextField(string: value); field.frame = CGRect(x: 0, y: 0, width: 280, height: 24); return field }
        alert.accessoryView = field
        guard let window = view.window else { done(alert.runModal(), field?.stringValue ?? ""); return }
        alert.beginSheetModal(for: window) { response in done(response, field?.stringValue ?? "") }
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        guard let window = view.window else { completionHandler(panel.runModal() == .OK ? panel.urls : nil); return }
        panel.beginSheetModal(for: window) { response in completionHandler(response == .OK ? panel.urls : nil) }
    }

    // MARK: permissions

    /// A site asks for the camera or microphone. The screen decides (`permission`, answered with
    /// `answerPermission`), so it can remember a site's answer; macOS still asks for the app once.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let kind: String
        switch type {
        case .camera: kind = "camera"
        case .microphone: kind = "microphone"
        default: kind = "camera+microphone"
        }
        let request = CraftMacWebTabs.shared.ask(tab: self, decide: decisionHandler)
        emit("permission", ["request": request, "kind": kind, "origin": origin.host, "protocol": origin.protocol, "port": origin.port, "mainFrame": frame.isMainFrame])
    }
}

/// Content blockers (an ad blocker's lists): compiled once by WebKit, kept on disk by identifier and
/// version, and applied to every tab except on the sites the person allowed.
final class CraftMacContentRules {
    static let shared = CraftMacContentRules()
    private(set) var lists: [String: WKContentRuleList] = [:]
    /// Sites where no list applies; a host here covers its subdomains.
    var allowed: Set<String> = []

    func isAllowed(_ host: String?) -> Bool {
        guard var host = host?.lowercased() else { return false }
        while true {
            if allowed.contains(host) { return true }
            guard let dot = host.firstIndex(of: ".") else { return false }
            host = String(host[host.index(after: dot)...])
        }
    }

    func apply(to tab: CraftMacTab, host: String?) {
        let controller = tab.view.configuration.userContentController
        controller.removeAllContentRuleLists()
        guard !isAllowed(host ?? tab.view.url?.host) else { return }
        for list in lists.values { controller.add(list) }
    }

    func reapply() { for tab in CraftMacWebTabs.shared.tabs.values { apply(to: tab, host: tab.blockingHost) } }

    /// A list by identifier and version: the compiled copy on disk when there is one, else compiled
    /// from `json` (WebKit's content-blocker format). Without `json` and nothing on disk, `missing`.
    func set(_ identifier: String, version: String, json: String?, answer: @escaping (Any) -> Void, fail: @escaping (String, String) -> Void) {
        guard let store = WKContentRuleListStore.default() else { fail("UNAVAILABLE", "WebKit has no content rule list store"); return }
        let key = "\(identifier)@\(version)"
        store.lookUpContentRuleList(forIdentifier: key) { [weak self] found, _ in
            guard let self else { return }
            if let found {
                self.lists[identifier] = found; self.reapply(); answer(["identifier": identifier, "cached": true]); return
            }
            guard let json, !json.isEmpty else { answer(["identifier": identifier, "missing": true]); return }
            store.compileContentRuleList(forIdentifier: key, encodedContentRuleList: json) { list, error in
                guard let list else { fail("COMPILE_FAILED", error?.localizedDescription ?? "WebKit did not compile \(identifier)"); return }
                self.lists[identifier] = list; self.reapply()
                // Older versions of the same list are only disk space now.
                store.getAvailableContentRuleListIdentifiers { keys in
                    for old in keys ?? [] where old.hasPrefix("\(identifier)@") && old != key { store.removeContentRuleList(forIdentifier: old) { _ in } }
                }
                answer(["identifier": identifier, "cached": false])
            }
        }
    }

    func remove(_ identifier: String) { lists.removeValue(forKey: identifier); reapply() }
}

/// Scripts and styles for sites: a person's Boosts, or an ad blocker's page scripts. Each names the
/// hosts it runs on (a host covers its subdomains; none, or `*`, is every site). By default they run in
/// an isolated world the page's scripts cannot see; `world: 'page'` runs one in the page's own world,
/// for a script that must wrap the page's `fetch` before the site does. CSS lands at document start,
/// JS at document end unless `at: 'start'`.
final class CraftMacUserScripts: NSObject, WKScriptMessageHandlerWithReply {
    static let shared = CraftMacUserScripts()
    private struct BridgePolicy {
        let name: String
        let world: WKContentWorld
        let hosts: [String]
        let everySite: Bool
        let allFrames: Bool
    }
    private var scripts: [WKUserScript] = []
    /// Message handlers the scripts post to (`bridge`), each in its script's content world.
    private var bridges: [(name: String, world: WKContentWorld)] = []
    private var bridgePolicies: [String: [BridgePolicy]] = [:]

    static func hostMatches(_ host: String, allowed: [String]) -> Bool {
        let normalized = host.lowercased()
        guard !normalized.isEmpty else { return false }
        return allowed.contains { normalized == $0 || normalized.hasSuffix("." + $0) }
    }

    func set(_ entries: [[String: Any]]) {
        var named: [(name: String, world: WKContentWorld)] = []
        var policies: [String: [BridgePolicy]] = [:]
        for entry in entries {
            guard let name = entry["bridge"] as? String, !name.isEmpty else { continue }
            let world: WKContentWorld = entry["world"] as? String == "page" ? .page : .defaultClient
            let hosts = (entry["hosts"] as? [String] ?? []).map { $0.lowercased() }.filter { !$0.isEmpty }
            let everySite = hosts.isEmpty || hosts.contains("*")
            let allFrames = entry["allFrames"] as? Bool == true
            if !named.contains(where: { $0.name == name && $0.world == world }) { named.append((name, world)) }
            policies[name, default: []].append(BridgePolicy(name: name, world: world, hosts: hosts, everySite: everySite, allFrames: allFrames))
        }
        bridges = named
        bridgePolicies = policies
        scripts = entries.flatMap { entry -> [WKUserScript] in
            let hosts = (entry["hosts"] as? [String] ?? []).map { $0.lowercased() }.filter { !$0.isEmpty }
            let everySite = hosts.isEmpty || hosts.contains("*")
            guard let hostsJSON = try? JSONSerialization.data(withJSONObject: hosts),
                  let hostList = String(data: hostsJSON, encoding: .utf8)?
                      .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                      .replacingOccurrences(of: "\u{2029}", with: "\\u2029") else { return [] }
            let guardLine = everySite ? "" : "if (!\(hostList).some(h => location.hostname === h || location.hostname.endsWith('.' + h))) return;"
            let world: WKContentWorld = entry["world"] as? String == "page" ? .page : .defaultClient
            let scriptTime: WKUserScriptInjectionTime = entry["at"] as? String == "start" ? .atDocumentStart : .atDocumentEnd
            let allFrames = entry["allFrames"] as? Bool == true
            var made: [WKUserScript] = []
            if let css = entry["css"] as? String, !css.isEmpty,
               let payloadJSON = try? JSONSerialization.data(withJSONObject: [entry["id"] as? String ?? "boost", css]),
               let payloadLiteral = String(data: payloadJSON, encoding: .utf8)?
                   .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                   .replacingOccurrences(of: "\u{2029}", with: "\\u2029") {
                let source = "(() => { \(guardLine) const p = \(payloadLiteral); const s = document.createElement('style'); s.dataset.craftBoost = p[0]; s.textContent = p[1]; (document.head || document.documentElement).appendChild(s) })()"
                made.append(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: !allFrames, in: world))
            }
            if let js = entry["js"] as? String, !js.isEmpty {
                made.append(WKUserScript(source: "(() => { \(guardLine)\n\(js)\n})()", injectionTime: scriptTime, forMainFrameOnly: !allFrames, in: world))
            }
            return made
        }
        // Pages pick the new set up on their next load.
        for tab in CraftMacWebTabs.shared.tabs.values { apply(to: tab.view.configuration.userContentController) }
    }

    func apply(to controller: WKUserContentController) {
        controller.removeAllUserScripts()
        scripts.forEach(controller.addUserScript)
        controller.removeAllScriptMessageHandlers()
        for bridge in bridges { controller.addScriptMessageHandler(self, contentWorld: bridge.world, name: bridge.name) }
    }

    func isAllowedBridgeMessage(name: String, host: String, isMainFrame: Bool) -> Bool {
        guard let policies = bridgePolicies[name], !policies.isEmpty else { return false }
        return policies.contains { policy in
            guard policy.allFrames || isMainFrame else { return false }
            return policy.everySite || Self.hostMatches(host, allowed: policy.hosts)
        }
    }

    /// A bridged script posted to its handler (`webkit.messageHandlers[name].postMessage(body)`).
    /// The tab's screen answers with `answerBridge`; the script's promise resolves to that answer,
    /// or rejects with its error. A tab no screen hears, or one that does not answer within 30
    /// seconds, is answered with an error, so the page never waits forever.
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard isAllowedBridgeMessage(name: message.name, host: message.frameInfo.securityOrigin.host, isMainFrame: message.frameInfo.isMainFrame) else {
            replyHandler(nil, "Bridge origin or frame is not allowed"); return
        }
        guard let tab = CraftMacWebTabs.shared.tabs.values.first(where: { $0.view === message.webView }), tab.owner != nil else {
            replyHandler(nil, "No screen is listening to this tab"); return
        }
        // A body WebKit can carry but JSON cannot (a Date) never reaches the screen.
        guard JSONSerialization.isValidJSONObject(["body": message.body]) else { replyHandler(nil, "The message is not JSON"); return }
        let request = CraftMacWebTabs.shared.awaitBridge(tab: tab, reply: replyHandler)
        tab.emit("bridge", [
            "request": request, "handler": message.name, "body": message.body,
            "url": message.frameInfo.request.url?.absoluteString ?? "", "mainFrame": message.frameInfo.isMainFrame,
        ])
    }
}

/// Downloads started by any tab. Each is written to `<name>.part` beside the name it
/// will have in ~/Downloads, which never overwrites, and only takes that name once it
/// is complete: a file that is still arriving, or was never checked, is never there
/// under a name that looks finished (#567). The complete file carries
/// `com.apple.quarantine`, so macOS asks before opening it, as it does for Safari's.
/// When the screen checks downloads (`scanDownloads(true)`), a complete file is
/// reported `scanning` and waits for `answerDownload(id, 'allow' | 'block')`.
final class CraftMacDownloads: NSObject, WKDownloadDelegate {
    static let shared = CraftMacDownloads()
    /// Where downloads land. Checks point it at a folder of their own.
    static var folder: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    static let partialSuffix = ".part"
    /// A scan that never answers blocks the file: nothing vouched for it.
    static var scanTimeout: TimeInterval = 600
    private struct Entry {
        let id: String; let tabId: String; weak var tab: CraftMacTab?; var path: String; var partial: String; let origin: URL?
        var observation: NSKeyValueObservation?; var scanning = false
    }
    private var entries: [ObjectIdentifier: Entry] = [:]
    private var downloads: [WKDownload] = []
    private var lastReport: [String: CFAbsoluteTime] = [:]
    /// Whether the screen checks each download before it takes its name.
    var scans = false

    func adopt(_ download: WKDownload, tab: CraftMacTab) {
        download.delegate = self
        downloads.append(download)
        let id = UUID().uuidString
        var entry = Entry(id: id, tabId: tab.id, tab: tab, path: "", partial: "", origin: tab.view.url)
        entry.observation = download.progress.observe(\.fractionCompleted) { [weak self, weak download] _, _ in
            guard let self, let download else { return }
            DispatchQueue.main.async { self.report(download, state: "progress") }
        }
        entries[ObjectIdentifier(download)] = entry
    }

    /// The first `name`, `name 2`, `name 3` … that no file, no partial file and no
    /// other download in flight has.
    func available(_ name: String) -> URL {
        let stem = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var destination = Self.folder.appendingPathComponent(name), copy = 1
        func taken(_ url: URL) -> Bool {
            FileManager.default.fileExists(atPath: url.path) || FileManager.default.fileExists(atPath: url.path + Self.partialSuffix)
                || entries.values.contains { $0.path == url.path }
        }
        while taken(destination) {
            copy += 1
            destination = Self.folder.appendingPathComponent(ext.isEmpty ? "\(stem) \(copy)" : "\(stem) \(copy).\(ext)")
        }
        return destination
    }

    static func sanitizeFilename(_ raw: String) -> String {
        let base = (raw as NSString).lastPathComponent
        var cleaned = String(base.unicodeScalars.filter { scalar in
            let v = scalar.value
            if v == 0 || v < 0x20 || v == 0x7F { return false }
            if scalar == "/" || scalar == "\\" || scalar == ":" { return false }
            return true
        }).trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "download" }
        if cleaned.utf8.count > 255 {
            let ext = (cleaned as NSString).pathExtension
            let suffix = ext.isEmpty || ext.utf8.count > 32 ? "" : "." + ext
            let maxStemBytes = max(1, 255 - suffix.utf8.count)
            let stem = suffix.isEmpty ? cleaned : (cleaned as NSString).deletingPathExtension
            var truncated = ""
            var byteCount = 0
            for ch in stem {
                let chBytes = String(ch).utf8.count
                if byteCount + chBytes > maxStemBytes { break }
                truncated.append(ch)
                byteCount += chBytes
            }
            cleaned = (truncated.isEmpty ? "download" : truncated) + suffix
        }
        return cleaned
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard entries[ObjectIdentifier(download)] != nil else {
            completionHandler(nil)
            return
        }
        let name = Self.sanitizeFilename(suggestedFilename)
        let destination = available(name)
        entries[ObjectIdentifier(download)]?.path = destination.path
        entries[ObjectIdentifier(download)]?.partial = destination.path + Self.partialSuffix
        report(download, state: "started")
        completionHandler(URL(fileURLWithPath: destination.path + Self.partialSuffix))
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let entry = entries[ObjectIdentifier(download)] else { return }
        quarantine(URL(fileURLWithPath: entry.partial), from: download.originalRequest?.url, origin: entry.origin)
        guard scans else { reveal(download); return }
        guard let tab = entry.tab, CraftMacWebTabs.shared.tabs[entry.tabId] === tab else {
            discard(entry.partial)
            finish(download)
            return
        }
        entries[ObjectIdentifier(download)]?.scanning = true
        report(download, state: "scanning")
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.scanTimeout) { [weak self] in
            _ = self?.answer(entry.id, allow: false, reason: "The scan did not answer")
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        if let entry = entries[ObjectIdentifier(download)] { discard(entry.partial) }
        report(download, state: "failed", extra: ["message": error.localizedDescription])
        finish(download)
    }

    /// The screen's verdict on a download it was asked to check: whether one was waiting.
    func answer(_ id: String, allow: Bool, reason: String?) -> Bool {
        guard let download = downloads.first(where: { entries[ObjectIdentifier($0)]?.id == id }),
              let entry = entries[ObjectIdentifier(download)], entry.scanning else { return false }
        entries[ObjectIdentifier(download)]?.scanning = false
        if allow { reveal(download) }
        else {
            discard(entry.partial)
            report(download, state: "blocked", extra: reason.map { ["message": $0] } ?? [:])
            finish(download)
        }
        return true
    }

    /// The complete file takes its name, or the next free one if something took it meanwhile.
    private func reveal(_ download: WKDownload) {
        guard let entry = entries[ObjectIdentifier(download)] else { return }
        var destination = URL(fileURLWithPath: entry.path)
        if FileManager.default.fileExists(atPath: destination.path) {
            entries[ObjectIdentifier(download)]?.path = ""
            destination = available(destination.lastPathComponent)
        }
        do {
            try FileManager.default.moveItem(at: URL(fileURLWithPath: entry.partial), to: destination)
            entries[ObjectIdentifier(download)]?.path = destination.path
            report(download, state: "finished")
        } catch {
            discard(entry.partial)
            report(download, state: "failed", extra: ["message": error.localizedDescription])
        }
        finish(download)
    }

    /// Marks a downloaded file as coming from the web, with the app as the agent, the
    /// way Safari marks its downloads: macOS then asks before it opens the file. macOS
    /// keeps no URL from the quarantine properties (nor for Chrome's downloads), so
    /// where the file came from goes where browsers put it, Finder's "Where from".
    func quarantine(_ file: URL, from source: URL?, origin: URL?) {
        let info = Bundle.main.infoDictionary
        let agent = info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? ProcessInfo.processInfo.processName
        var values = URLResourceValues()
        values.quarantineProperties = [kLSQuarantineAgentNameKey as String: agent, kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String]
        var target = file
        try? target.setResourceValues(values)
        // A data: or blob: URL is the file itself, not where it came from.
        let froms = [source, origin].compactMap { $0 }.filter { let s = $0.scheme?.lowercased(); return s == "http" || s == "https" }.map(\.absoluteString)
        guard !froms.isEmpty, let list = try? PropertyListSerialization.data(fromPropertyList: froms, format: .binary, options: 0) else { return }
        _ = list.withUnsafeBytes { setxattr(file.path, "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, list.count, 0, 0) }
    }

    private func discard(_ partial: String) {
        guard !partial.isEmpty else { return }
        try? FileManager.default.removeItem(atPath: partial)
    }

    /// Progress is reported at most every 250ms; every other state always is.
    private func report(_ download: WKDownload, state: String, extra: [String: Any] = [:]) {
        guard let entry = entries[ObjectIdentifier(download)] else { return }
        let now = CFAbsoluteTimeGetCurrent()
        if state == "progress", now - (lastReport[entry.id] ?? 0) < 0.25 { return }
        lastReport[entry.id] = now
        var detail: [String: Any] = ["id": entry.id, "state": state, "path": entry.path, "name": (entry.path as NSString).lastPathComponent,
            "url": download.originalRequest?.url?.absoluteString ?? "",
            "received": download.progress.completedUnitCount, "total": download.progress.totalUnitCount, "fraction": download.progress.fractionCompleted]
        // Where the file is while it is not yet at `path`, for a scanner to read.
        if state == "started" || state == "progress" || state == "scanning" { detail["partialPath"] = entry.partial }
        extra.forEach { detail[$0.key] = $0.value }
        entry.tab?.emit("download", detail)
    }

    /// Stop a download that is still running or waiting for its scan; what arrived is removed.
    func cancel(_ id: String) -> Bool {
        guard let download = downloads.first(where: { entries[ObjectIdentifier($0)]?.id == id }),
              let entry = entries[ObjectIdentifier(download)] else { return false }
        if entry.scanning { discard(entry.partial) }
        else { download.cancel { [weak self] _ in self?.discard(entry.partial) } }
        report(download, state: "failed", extra: ["message": "Cancelled", "cancelled": true])
        finish(download)
        return true
    }

    /// Cancels every in-flight or waiting-scan download started from `tabId`.
    func cancelAll(forTab tabId: String) {
        let ids = entries.values.compactMap { $0.tabId == tabId ? $0.id : nil }
        for id in ids { _ = cancel(id) }
    }

    /// A file in ~/Downloads (after resolving links), or nil: the screen may only point at downloads.
    static func downloadedFile(_ path: String) -> URL? {
        let folder = Self.folder.resolvingSymlinksInPath().standardizedFileURL.path
        let file = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(folder + "/"), FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }

    private func finish(_ download: WKDownload) {
        downloads.removeAll { $0 === download }
        if let entry = entries.removeValue(forKey: ObjectIdentifier(download)) { entry.observation?.invalidate(); lastReport.removeValue(forKey: entry.id) }
    }
}

/// Every tab, by id, and the screens' `Web` capability module.
final class CraftMacWebTabs {
    static let shared = CraftMacWebTabs()
    private(set) var tabs: [String: CraftMacTab] = [:]
    private let hosts = NSHashTable<CraftMacWebHost>.weakObjects()

    @discardableResult
    func make(id: String? = nil, profile: String = "default", ephemeral: Bool = false, configuration: WKWebViewConfiguration? = nil, owner: CraftMacRuntime?, ownContent: Bool = true) -> CraftMacTab {
        let id = id.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString.lowercased()
        if let existing = tabs[id] { return existing }
        let tab = CraftMacTab(id: id, profile: profile, ephemeral: ephemeral,
            configuration: configuration ?? CraftMacWebProfiles.shared.configuration(profile: profile, ephemeral: ephemeral), owner: owner, ownContent: ownContent)
        tabs[id] = tab
        // A `<WebView>` may have named this tab before it existed (the render and the create cross).
        for host in hosts.allObjects where host.wanted == id { host.show(id) }
        return tab
    }

    func register(_ host: CraftMacWebHost) { hosts.add(host) }

    /// Permission requests waiting for the screen, by request id. Unanswered ones are denied after two minutes.
    private var pending: [String: (tab: String, decide: (WKPermissionDecision) -> Void)] = [:]
    func ask(tab: CraftMacTab, decide: @escaping (WKPermissionDecision) -> Void) -> String {
        let request = UUID().uuidString
        pending[request] = (tab.id, decide)
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in self?.answer(request, .deny) }
        return request
    }
    @discardableResult
    func answer(_ request: String, _ decision: WKPermissionDecision) -> Bool {
        guard let waiting = pending.removeValue(forKey: request) else { return false }
        waiting.decide(decision); return true
    }

    /// Bridge messages waiting for the screen, by request id.
    private var bridgeReplies: [String: (tab: String, reply: (Any?, String?) -> Void)] = [:]
    func awaitBridge(tab: CraftMacTab, reply: @escaping (Any?, String?) -> Void) -> String {
        let request = UUID().uuidString
        bridgeReplies[request] = (tab.id, reply)
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.answerBridge(request, nil, error: "The app did not answer") }
        return request
    }
    @discardableResult
    func answerBridge(_ request: String, _ value: Any?, error: String?) -> Bool {
        guard let waiting = bridgeReplies.removeValue(forKey: request) else { return false }
        // JSON's null crosses as NSNull, which a reply carries as the page's `null`.
        waiting.reply(error == nil ? (value is NSNull ? nil : value) : nil, error); return true
    }

    func close(_ id: String) {
        for (request, waiting) in pending where waiting.tab == id { answer(request, .deny) }
        for (request, waiting) in bridgeReplies where waiting.tab == id { answerBridge(request, nil, error: "The tab closed") }
        tabs.removeValue(forKey: id)?.close()
    }

    /// Cookies, storage and caches of a profile: one site's (`host`, matched by its registrable
    /// domain as WebKit names records) or everything.
    func clearData(_ options: [String: Any], answer: @escaping (Any) -> Void) {
        let store = CraftMacWebProfiles.shared.store(profile: options["profile"] as? String ?? "default", ephemeral: options["private"] as? Bool == true)
        let kinds: [String: [String]] = [
            "cookies": [WKWebsiteDataTypeCookies],
            "storage": [WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeServiceWorkerRegistrations],
            "cache": [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeOfflineWebApplicationCache],
        ]
        let asked = options["types"] as? [String] ?? Array(kinds.keys)
        let types = Set(asked.flatMap { kinds[$0] ?? [] })
        guard let host = (options["host"] as? String)?.lowercased(), !host.isEmpty else {
            store.removeData(ofTypes: types, modifiedSince: .distantPast) { answer(["cleared": true]) }; return
        }
        store.fetchDataRecords(ofTypes: types) { records in
            let matching = records.filter { host == $0.displayName || host.hasSuffix("." + $0.displayName) }
            store.removeData(ofTypes: types, for: matching) { answer(["cleared": true, "records": matching.count]) }
        }
    }

    /// Cookies put into a profile's store, as another browser's import brings them: `domain` with
    /// a leading dot covers subdomains, `expires` is milliseconds since 1970 (absent for a session
    /// cookie), `sameSite` is "lax", "strict" or "none". Answers how many were set, and how many
    /// could not form a cookie (no name or domain).
    func setCookies(_ options: [String: Any], answer: @escaping (Any) -> Void) {
        let store = CraftMacWebProfiles.shared.store(profile: options["profile"] as? String ?? "default", ephemeral: options["private"] as? Bool == true).httpCookieStore
        let cookies = (options["cookies"] as? [[String: Any]] ?? []).map(Self.cookie)
        let group = DispatchGroup()
        for case let cookie? in cookies {
            group.enter()
            store.setCookie(cookie) { group.leave() }
        }
        let set = cookies.compactMap { $0 }.count
        group.notify(queue: .main) { answer(["set": set, "skipped": cookies.count - set]) }
    }

    static func cookie(_ fields: [String: Any]) -> HTTPCookie? {
        guard let name = fields["name"] as? String, !name.isEmpty, let domain = fields["domain"] as? String, !domain.isEmpty else { return nil }
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: name, .value: fields["value"] as? String ?? "", .domain: domain, .path: fields["path"] as? String ?? "/",
        ]
        if let expires = fields["expires"] as? Double { properties[.expires] = Date(timeIntervalSince1970: expires / 1000) }
        if fields["secure"] as? Bool == true { properties[.secure] = "TRUE" }
        if fields["httpOnly"] as? Bool == true { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        switch fields["sameSite"] as? String {
        case "lax": properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax
        case "strict": properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict
        default: break
        }
        return HTTPCookie(properties: properties)
    }

    /// A closed window takes its tabs and their active downloads with it.
    func closeAll(owner: CraftMacRuntime) {
        let ids = tabs.compactMap { id, tab in (tab.owner == nil || tab.owner === owner) ? id : nil }
        for id in ids { CraftMacDownloads.shared.cancelAll(forTab: id) }
        for id in ids { close(id) }
    }

    func perform(_ method: String, _ args: [Any], owner: CraftMacRuntime, answer: @escaping (Any) -> Void, fail: @escaping (String, String) -> Void) {
        let options = args.first as? [String: Any] ?? [:]
        if method == "create" {
            // A tab that exists is answered as it is: loading the address again would reload a
            // page that another window, say, hands over with its state intact.
            if let id = options["id"] as? String, let existing = tabs[id] { answer(existing.state); return }
            let tab = make(id: options["id"] as? String, profile: options["profile"] as? String ?? "default", ephemeral: options["private"] as? Bool == true, owner: owner)
            #if DEBUG
            tab.view.isInspectable = options["inspectable"] as? Bool ?? CraftMacTab.defaultInspectable
            #else
            tab.view.isInspectable = false
            #endif
            if let address = options["url"] as? String, !address.isEmpty {
                guard let url = URL(string: address), url.scheme != nil else { fail("INVALID_ARGUMENT", "Not an absolute URL: \(address)"); return }
                guard CraftMacTab.isAllowedNavigationURL(url) else { fail("INVALID_ARGUMENT", "Unsupported URL scheme: \(url.scheme ?? "")"); return }
                tab.view.load(URLRequest(url: url))
            }
            answer(tab.state); return
        }
        if method == "list" { answer(tabs.values.map(\.state)); return }
        switch method {
        case "setContentRules":
            guard let identifier = args.first as? String, !identifier.isEmpty else { fail("INVALID_ARGUMENT", "setContentRules needs an identifier"); return }
            let list = args.dropFirst().first as? [String: Any] ?? [:]
            CraftMacContentRules.shared.set(identifier, version: list["version"] as? String ?? "1", json: list["json"] as? String, answer: answer, fail: fail); return
        case "removeContentRules": CraftMacContentRules.shared.remove(args.first as? String ?? ""); answer(true); return
        case "allowContent":
            CraftMacContentRules.shared.allowed = Set((args.first as? [String] ?? []).map { $0.lowercased() })
            CraftMacContentRules.shared.reapply(); answer(true); return
        case "setUserScripts": CraftMacUserScripts.shared.set(args.first as? [[String: Any]] ?? []); answer(true); return
        case "answerPermission":
            let decision: WKPermissionDecision = { switch args.dropFirst().first as? String { case "grant": return .grant; case "prompt": return .prompt; default: return .deny } }()
            answer(self.answer(args.first as? String ?? "", decision)); return
        case "answerBridge":
            // [request, value] answers; [request, null, error] rejects the page's promise with `error`.
            let error = args.dropFirst(2).first as? String
            answer(answerBridge(args.first as? String ?? "", args.dropFirst().first, error: error)); return
        case "clearData": clearData(options, answer: answer); return
        case "setCookies": setCookies(options, answer: answer); return
        case "cancelDownload": answer(CraftMacDownloads.shared.cancel(args.first as? String ?? "")); return
        case "scanDownloads": CraftMacDownloads.shared.scans = args.first as? Bool == true; answer(true); return
        case "answerDownload":
            let verdict = args.dropFirst().first as? String
            guard verdict == "allow" || verdict == "block" else { fail("INVALID_ARGUMENT", "answerDownload needs 'allow' or 'block'"); return }
            answer(CraftMacDownloads.shared.answer(args.first as? String ?? "", allow: verdict == "allow", reason: args.dropFirst(2).first as? String)); return
        case "revealDownload", "openDownload":
            guard let file = CraftMacDownloads.downloadedFile(args.first as? String ?? "") else { fail("NOT_FOUND", "Not a file in Downloads"); return }
            // An app or a script is revealed, never run: opening it is the person's call in Finder.
            let runnable = (try? file.resourceValues(forKeys: [.contentTypeKey]))?.contentType.map { $0.conforms(to: .application) || $0.conforms(to: .executable) || $0.conforms(to: .script) } ?? true
            if method == "openDownload" && !runnable { answer(NSWorkspace.shared.open(file)) }
            else { NSWorkspace.shared.activateFileViewerSelecting([file]); answer(true) }
            return
        default: break
        }
        guard let id = args.first as? String, let tab = tabs[id] else { fail("NOT_FOUND", "No tab \(String(describing: args.first ?? ""))"); return }
        let view = tab.view
        switch method {
        case "navigate":
            guard let address = args.dropFirst().first as? String, let url = URL(string: address), url.scheme != nil else { fail("INVALID_ARGUMENT", "navigate needs an absolute URL"); return }
            guard CraftMacTab.isAllowedNavigationURL(url) else { fail("INVALID_ARGUMENT", "Unsupported URL scheme: \(url.scheme ?? "")"); return }
            view.load(URLRequest(url: url)); answer(true)
        case "back": answer(view.goBack() != nil)
        case "forward": answer(view.goForward() != nil)
        case "reload":
            let ignoreCache = (args.dropFirst().first as? [String: Any])?["ignoreCache"] as? Bool == true
            if ignoreCache { view.reloadFromOrigin() } else { view.reload() }
            answer(true)
        case "stop": view.stopLoading(); answer(true)
        case "close": close(id); answer(true)
        case "state": answer(tab.state)
        case "focus": view.window?.makeFirstResponder(view); answer(view.window != nil)
        case "setZoom": view.pageZoom = number(args.dropFirst().first).map { max(0.25, min(5, $0)) } ?? 1; answer(view.pageZoom)
        case "setInspectable":
            #if DEBUG
            view.isInspectable = args.dropFirst().first as? Bool ?? CraftMacTab.defaultInspectable
            answer(true)
            #else
            view.isInspectable = false
            answer(false)
            #endif
        case "evaluate":
            let script = args.dropFirst().first as? String ?? ""
            // The page's own world by default (to read what its scripts set up); `isolated` hides the call from them.
            let world: WKContentWorld = (args.dropFirst(2).first as? [String: Any])?["isolated"] as? Bool == true ? .defaultClient : .page
            view.evaluateJavaScript(script, in: nil, in: world) { result in
                switch result {
                case .success(let value): answer(JSONSerialization.isValidJSONObject(["v": value]) ? value : String(describing: value))
                case .failure(let error): fail("SCRIPT_ERROR", error.localizedDescription)
                }
            }
        case "find":
            let text = args.dropFirst().first as? String ?? ""
            let options = args.dropFirst(2).first as? [String: Any] ?? [:]
            let configuration = WKFindConfiguration()
            configuration.backwards = options["backwards"] as? Bool == true
            configuration.caseSensitive = options["caseSensitive"] as? Bool == true
            configuration.wraps = options["wraps"] as? Bool ?? true
            view.find(text, configuration: configuration) { result in answer(["found": result.matchFound]) }
        case "clearFind":
            view.evaluateJavaScript("window.getSelection && window.getSelection().removeAllRanges()", in: nil, in: .defaultClient) { _ in
                view.find("", configuration: WKFindConfiguration()) { _ in answer(true) }
            }
        case "history":
            let list = view.backForwardList
            let back = list.backList.reversed().prefix(20).enumerated().map { index, item -> [String: Any] in
                ["title": item.title ?? item.url.host ?? item.url.absoluteString, "url": item.url.absoluteString, "offset": -(index + 1)]
            }
            let forward = list.forwardList.prefix(20).enumerated().map { index, item -> [String: Any] in
                ["title": item.title ?? item.url.host ?? item.url.absoluteString, "url": item.url.absoluteString, "offset": index + 1]
            }
            answer(["back": back, "forward": forward])
        case "goToHistory":
            guard let offset = (args.dropFirst().first as? NSNumber)?.intValue,
                  offset != 0,
                  let item = view.backForwardList.item(at: offset) else { answer(false); return }
            answer(view.go(to: item) != nil)
        case "setMuted":
            let muted = args.dropFirst().first as? Bool ?? !tab.isMuted
            tab.applyMute(muted)
            answer(tab.isMuted)
        case "pauseMedia":
            if #available(macOS 12.0, *) {
                view.pauseAllMediaPlayback { answer(true) }
            } else {
                answer(false)
            }
        case "mediaState":
            tab.refreshMediaState { state in answer(["state": state, "audible": tab.isAudible, "muted": tab.isMuted]) }
        case "setUserAgent":
            let ua = (args.dropFirst().first as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            view.customUserAgent = (ua?.isEmpty == false) ? ua : nil
            answer(view.customUserAgent ?? "")
        case "savePDF":
            if #available(macOS 11.0, *) {
                let rawName = (args.dropFirst().first as? [String: Any])?["name"] as? String
                    ?? (view.title?.isEmpty == false ? view.title! : (view.url?.host ?? "page"))
                let baseName = CraftMacDownloads.sanitizeFilename(rawName.hasSuffix(".pdf") ? rawName : "\(rawName).pdf")
                view.createPDF(configuration: WKPDFConfiguration()) { result in
                    switch result {
                    case .success(let data):
                        let destination = CraftMacDownloads.shared.available(baseName)
                        do {
                            try data.write(to: destination, options: .atomic)
                            CraftMacDownloads.shared.quarantine(destination, from: view.url, origin: view.url)
                            answer(["path": destination.path, "name": destination.lastPathComponent, "bytes": data.count])
                        } catch {
                            fail("PDF_WRITE_FAILED", error.localizedDescription)
                        }
                    case .failure(let error):
                        fail("PDF_FAILED", error.localizedDescription)
                    }
                }
            } else {
                fail("UNSUPPORTED", "savePDF requires macOS 11 or newer")
            }
        case "downloadURL":
            guard let address = args.dropFirst().first as? String, let url = URL(string: address), url.scheme != nil else { fail("INVALID_ARGUMENT", "downloadURL needs an absolute URL"); return }
            guard CraftMacTab.isAllowedNavigationURL(url) else { fail("INVALID_ARGUMENT", "Unsupported URL scheme: \(url.scheme ?? "")"); return }
            view.startDownload(using: URLRequest(url: url)) { [weak tab] download in
                guard let tab, CraftMacWebTabs.shared.tabs[tab.id] === tab else { download.cancel { _ in }; return }
                CraftMacDownloads.shared.adopt(download, tab: tab)
            }
            answer(true)
        case "print":
            let operation = view.printOperation(with: .shared)
            operation.view?.frame = view.bounds
            if let window = view.window { operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil) } else { operation.run() }
            answer(true)
        case "snapshot":
            let configuration = WKSnapshotConfiguration()
            if let width = number((args.dropFirst().first as? [String: Any])?["width"]) { configuration.snapshotWidth = NSNumber(value: Double(width)) }
            view.takeSnapshot(with: configuration) { image, error in
                guard let image, let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
                      let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7]) else { fail("SNAPSHOT_FAILED", error?.localizedDescription ?? "No image"); return }
                answer("data:image/jpeg;base64," + jpeg.base64EncodedString())
            }
        default: fail("UNSUPPORTED_METHOD", "Web.\(method) is not supported")
        }
    }
}

/// What a `<WebView tab="...">` renders as: the tab's WKWebView, filling the box.
/// Every tab it has shown stays attached and hidden, so switching back is a visibility change
/// (WebKit throttles hidden pages) rather than a reparent.
final class CraftMacWebHost: NSView {
    weak var box: CraftMacBox?
    private(set) var wanted: String?
    override var isFlipped: Bool { true }

    init(box: CraftMacBox) {
        self.box = box
        super.init(frame: .zero)
        CraftMacWebTabs.shared.register(self)
    }
    required init?(coder: NSCoder) { fatalError("Created from STX") }

    func show(_ id: String?) {
        wanted = id
        let tab = id.flatMap { CraftMacWebTabs.shared.tabs[$0] }
        for case let view as WKWebView in subviews where view !== tab?.view { view.isHidden = true }
        // Tabs closed elsewhere leave nothing behind.
        for case let view as WKWebView in subviews where !CraftMacWebTabs.shared.tabs.values.contains(where: { $0.view === view }) { view.removeFromSuperview() }
        guard let tab else { return }
        if let runtime = box?.renderer?.runtime { tab.owner = runtime }
        if tab.view.superview !== self { tab.view.frame = bounds; addSubview(tab.view) }
        tab.view.isHidden = false
    }

    override func layout() {
        super.layout()
        for view in subviews { view.frame = bounds }
    }
}
#endif
