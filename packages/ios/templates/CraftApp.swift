import SwiftUI
import WebKit
#if CRAFT_PERMISSION_SPEECH
import Speech
#endif
import AVFoundation
#if CRAFT_PERMISSION_BIOMETRIC
import LocalAuthentication
#endif
import Security
import UserNotifications
#if CRAFT_PERMISSION_PHOTOS
import Photos
#endif
#if CRAFT_PERMISSION_LOCATION
import CoreLocation
#endif
#if CRAFT_PERMISSION_CONTACTS
import Contacts
import ContactsUI
#endif
#if CRAFT_PERMISSION_CALENDAR
import EventKit
#endif
#if CRAFT_FEATURE_STOREKIT
import StoreKit
#endif
import Network
#if CRAFT_PERMISSION_MOTION
import CoreMotion
#endif
#if CRAFT_PERMISSION_BLUETOOTH
import CoreBluetooth
#endif
#if CRAFT_PERMISSION_NFC
import CoreNFC
#endif
#if CRAFT_PERMISSION_HEALTH
import HealthKit
#endif
#if CRAFT_FEATURE_ML
import VisionKit
import Vision
#endif
import UniformTypeIdentifiers
#if CRAFT_FEATURE_PDF
import PDFKit
#endif
#if CRAFT_FEATURE_DATABASE
import SQLite3
#endif
#if CRAFT_FEATURE_AUTH
import AuthenticationServices
#endif
#if CRAFT_FEATURE_BACKGROUND_TASKS
import BackgroundTasks
#endif
#if CRAFT_FEATURE_AR
import ARKit
import RealityKit
import SceneKit
#endif
#if CRAFT_FEATURE_WIDGETS
import WidgetKit
import ActivityKit
#endif
#if CRAFT_FEATURE_INTENTS
import Intents
#endif
#if CRAFT_FEATURE_WATCH
import WatchConnectivity
#endif
#if CRAFT_FEATURE_SAFARI
import SafariServices
#endif

extension Notification.Name {
    static let craftPushToken = Notification.Name("craftPushToken")
    static let craftPushRegistrationError = Notification.Name("craftPushRegistrationError")
    /// The screen's Light or Dark appearance changed (SwiftUI sees it first).
    static let craftColorSchemeChanged = Notification.Name("craftColorSchemeChanged")
    /// The app's runtime tint color changed (#698).
    static let craftTintColorChanged = Notification.Name("craftTintColorChanged")
}

/// Shared JS string/JSON serialization and event dispatch helper for WKWebView.
enum CraftWebJS {
    static func jsStringLiteral(_ value: String) -> String {
        var out = "\""
        out.reserveCapacity(value.utf8.count + 2)
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: out += "\\\""
            case 0x27: out += "\\u0027"
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x2028: out += "\\u2028"
            case 0x2029: out += "\\u2029"
            case 0x00..<0x20:
                out += String(format: "\\u%04x", scalar.value)
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out += "\""
        return out
    }

    static func jsonLiteral(_ value: Any, options: JSONSerialization.WritingOptions = []) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: options),
              let raw = String(data: data, encoding: .utf8) else { return nil }
        return raw
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }

    static func customEventScript(event: String, detail: Any) -> String? {
        guard let json = jsonLiteral(detail) else { return nil }
        return "window.dispatchEvent(new CustomEvent(\(jsStringLiteral(event)), {detail: \(json)}));"
    }

    static func dispatchEvent(_ event: String, detail: Any, in webView: WKWebView?) {
        guard let webView, let script = customEventScript(event: event, detail: detail) else { return }
        DispatchQueue.main.async {
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }
}

/// The reading and motion settings the page should match: text size, Reduce
/// Motion, Reduce Transparency, Light or Dark.
///
/// A web page sees Dark Mode through `prefers-color-scheme` and Reduce Motion
/// through `prefers-reduced-motion`, but not the Dynamic Type size a native
/// app's text follows, so a page could not grow its text with everything else
/// on the phone. The shell tells it, from the first byte of every document
/// (`--craft-font-scale` and `data-craft-*` on the root element) and with a
/// `craftAppearance` event when any of it changes.
enum CraftPageAppearance {
    static func snapshot(style: UIUserInterfaceStyle) -> [String: Any] {
        let category = UIApplication.shared.preferredContentSizeCategory
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        // How much body text has grown or shrunk from its default 17 points.
        let scale = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: traits) / 17
        return [
            "contentSizeCategory": name(category),
            "fontScale": (Double(scale) * 1000).rounded() / 1000,
            "reduceMotion": UIAccessibility.isReduceMotionEnabled,
            "reduceTransparency": UIAccessibility.isReduceTransparencyEnabled,
            "colorScheme": style == .dark ? "dark" : "light",
        ]
    }

    /// The script that applies a snapshot to the page, announcing it as
    /// `craftAppearance` when `announce` is true.
    static func script(_ snapshot: [String: Any], announce: Bool) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot),
              let json = String(data: data, encoding: .utf8) else { return "" }
        return """
        (function(a) {
            var root = document.documentElement;
            if (root) {
                root.style.setProperty('--craft-font-scale', String(a.fontScale));
                root.setAttribute('data-craft-reduce-motion', a.reduceMotion ? 'true' : 'false');
                root.setAttribute('data-craft-reduce-transparency', a.reduceTransparency ? 'true' : 'false');
                root.setAttribute('data-craft-content-size', a.contentSizeCategory);
            }
            window.__craftAppearance = a;
            \(announce ? "window.dispatchEvent(new CustomEvent('craftAppearance', {detail: a}));" : "")
        })(\(json));
        """
    }

    private static func name(_ category: UIContentSizeCategory) -> String {
        switch category {
        case .extraSmall: return "extraSmall"
        case .small: return "small"
        case .medium: return "medium"
        case .large: return "large"
        case .extraLarge: return "extraLarge"
        case .extraExtraLarge: return "extraExtraLarge"
        case .extraExtraExtraLarge: return "extraExtraExtraLarge"
        case .accessibilityMedium: return "accessibilityMedium"
        case .accessibilityLarge: return "accessibilityLarge"
        case .accessibilityExtraLarge: return "accessibilityExtraLarge"
        case .accessibilityExtraExtraLarge: return "accessibilityExtraExtraLarge"
        case .accessibilityExtraExtraExtraLarge: return "accessibilityExtraExtraExtraLarge"
        default: return "large"
        }
    }
}

/// The app-wide UIKit appearance override. SwiftUI's `preferredColorScheme`
/// only controls the SwiftUI environment; native screen controllers need the
/// UIKit override as well so their trait collection, controls and navigation
/// chrome resolve the same way. A runtime choice is kept here so screens
/// created after the choice inherit it instead of reverting to the bundle
/// config.
enum CraftInterfaceStyleController {
    /// The app's bundled choice is the default for newly-created screens.
    /// A runtime choice is separate: it is the only value that should
    /// override a screen's own generated config.
    private static var configured: UIUserInterfaceStyle = .unspecified
    private static var runtimeSelection: UIUserInterfaceStyle?

    static func configuredStyle(for config: CraftConfig) -> UIUserInterfaceStyle {
        switch config.appearance {
        case "system": return .unspecified
        case "light": return .light
        case "dark": return .dark
        default: return config.darkMode ? .dark : .light
        }
    }

    static func configure(_ config: CraftConfig) {
        configured = configuredStyle(for: config)
        runtimeSelection = nil
        applyToWindows()
    }

    static func style(for config: CraftConfig) -> UIUserInterfaceStyle {
        runtimeSelection ?? configuredStyle(for: config)
    }

    static func colorScheme(for config: CraftConfig) -> ColorScheme? {
        switch style(for: config) {
        case .light: return .light
        case .dark: return .dark
        default: return nil
        }
    }

    /// Returns false rather than silently accepting a typo from JavaScript.
    @discardableResult
    static func set(_ value: String) -> Bool {
        let style: UIUserInterfaceStyle
        switch value {
        case "system": style = .unspecified
        case "light": style = .light
        case "dark": style = .dark
        default: return false
        }
        runtimeSelection = style
        applyToWindows()
        NotificationCenter.default.post(name: .craftColorSchemeChanged, object: nil)
        return true
    }

    static func currentName() -> String {
        let requested = runtimeSelection ?? UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle }
            .first ?? .unspecified
        let style = requested == .unspecified
            ? (UIApplication.shared.connectedScenes
                .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle }
                .first { $0 != .unspecified } ?? UITraitCollection.current.userInterfaceStyle)
            : requested
        return style == .dark ? "dark" : "light"
    }

    static func apply(to controller: UIViewController, config: CraftConfig) {
        controller.overrideUserInterfaceStyle = style(for: config)
    }

    private static func applyToWindows() {
        let style = runtimeSelection ?? configured
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.overrideUserInterfaceStyle = style
                apply(style, to: window.rootViewController)
            }
        }
    }

    private static func apply(_ style: UIUserInterfaceStyle, to controller: UIViewController?) {
        guard let controller else { return }
        controller.overrideUserInterfaceStyle = style
        controller.children.forEach { apply(style, to: $0) }
        if let presented = controller.presentedViewController { apply(style, to: presented) }
    }
}

/// The app-wide UIKit and SwiftUI runtime tint override (#698).
/// The bundled `tintColor` / `tintColorDark` config provides the default;
/// `craft.app.setTintColor(color)` overrides windows, tab bars, accessories,
/// and newly-mounted screens at runtime until cleared with `null` or `""`.
enum CraftTintColorController {
    private static var configuredLightHex: String?
    private static var configuredDarkHex: String?
    private static var configuredColor: UIColor?
    private static var runtimeHex: String?
    private static var runtimeColor: UIColor?

    static func configure(_ config: CraftConfig) {
        configuredLightHex = config.tintColor
        configuredDarkHex = config.tintColorDark
        configuredColor = config.resolvedTintColor
        runtimeHex = nil
        runtimeColor = nil
        applyToWindows()
    }

    static func color(for config: CraftConfig? = nil) -> UIColor? {
        runtimeColor ?? config?.resolvedTintColor ?? configuredColor
    }

    static func hasCustomTint(for config: CraftConfig? = nil) -> Bool {
        color(for: config) != nil
    }

    static func swiftUIColor(for config: CraftConfig) -> Color? {
        color(for: config).map { Color($0) }
    }

    /// Parses a CSS or hex color string, or clears the runtime override when `raw`
    /// is nil or empty. Returns false rather than silently ignoring invalid input.
    @discardableResult
    static func set(_ raw: String?) -> Bool {
        guard let raw else {
            runtimeHex = nil
            runtimeColor = nil
            applyToWindows()
            NotificationCenter.default.post(name: .craftTintColorChanged, object: nil)
            return true
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            runtimeHex = nil
            runtimeColor = nil
            applyToWindows()
            NotificationCenter.default.post(name: .craftTintColorChanged, object: nil)
            return true
        }
        guard let parsed = UIColor(css: trimmed) else {
            return false
        }
        runtimeHex = trimmed
        runtimeColor = parsed
        applyToWindows()
        NotificationCenter.default.post(name: .craftTintColorChanged, object: nil)
        return true
    }

    static func currentHex() -> String? {
        if let runtimeHex { return runtimeHex }
        let isDark = CraftInterfaceStyleController.currentName() == "dark"
        return isDark ? (configuredDarkHex ?? configuredLightHex) : (configuredLightHex ?? configuredDarkHex)
    }

    private static func applyToWindows() {
        let tint = runtimeColor ?? configuredColor
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                window.tintColor = tint
                apply(tint, to: window.rootViewController)
            }
        }
    }

    private static func apply(_ tint: UIColor?, to controller: UIViewController?) {
        guard let controller else { return }
        if controller.isViewLoaded {
            controller.view.tintColor = tint
        }
        if let tabs = controller as? UITabBarController, tabs.isViewLoaded {
            tabs.tabBar.tintColor = CraftChrome.shared.tint ?? tint ?? tabs.view.tintColor
        }
        controller.children.forEach { apply(tint, to: $0) }
        if let presented = controller.presentedViewController { apply(tint, to: presented) }
    }
}

/// Tells the shell when SwiftUI's colour scheme changes: the one appearance
/// setting with no notification of its own.
struct CraftColorSchemeObserver: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: colorScheme) { _ in
                NotificationCenter.default.post(name: .craftColorSchemeChanged, object: nil)
            }
    }
}

/// Which failed page loads mean the remote origin is out of reach (#252).
///
/// That is the only failure the bundled copy stands in for. Anything else
/// either is not a failure at all or is one the bundle would hide: a TLS error
/// or a bad response means the server *was* reached, and swapping in a local
/// copy would bury a real fault under a page that half-works.
///
/// Written against NSError's domain and code rather than WebKit's types, so it
/// compiles with Foundation alone — which is how `compile-templates` runs it on
/// its own, on the CI host, rather than only reading its text.
enum CraftLoadFailure {
    static func isUnreachable(_ error: Error) -> Bool {
        let error = error as NSError
        // Everything outside NSURLErrorDomain is excluded, WebKit's own
        // frame-load-interrupted (WebKitErrorDomain 102) among them: a load
        // replaced by a newer one is not a load that failed.
        guard error.domain == NSURLErrorDomain else { return false }
        switch error.code {
        case NSURLErrorNotConnectedToInternet,
             NSURLErrorCannotFindHost,
             NSURLErrorCannotConnectToHost,
             NSURLErrorTimedOut,
             NSURLErrorNetworkConnectionLost,
             NSURLErrorDNSLookupFailed,
             NSURLErrorDataNotAllowed,
             NSURLErrorInternationalRoamingOff:
            return true
        default:
            // NSURLErrorCancelled (-999) lands here. WebKit reports it for two
            // quick taps, a redirect, or a `location.assign` while a load is in
            // flight — and it used to end the session on the bundled copy.
            return false
        }
    }
}

/// How many times a dead web content process is brought back before the
/// shell stops and shows the offline page instead.
///
/// The port of `webview_recovery.zig`'s budget. Reloading on every crash is
/// the whole fix for a white screen, and reloading unconditionally is the
/// whole problem: a page that reliably kills its renderer (out of memory, a
/// bad WebGL context) would be reloaded into the same crash forever. The
/// budget is a rate, not a lifetime count: an app that loses its renderer
/// once a day is healthy, so a crash more than `resetAfter` after the last
/// one starts a new burst with its budget back.
///
/// Foundation only, and given the clock, so `scripts/recovery-budget.ts`
/// can compile and run it on its own.
struct CraftRecoveryBudget {
    enum Action: Equatable {
        case reload
        case giveUp
    }

    var maxAttempts = 3
    var resetAfter: TimeInterval = 60
    private(set) var attempts = 0
    private(set) var lastCrash: TimeInterval?

    mutating func onCrash(at now: TimeInterval) -> Action {
        let sameBurst = lastCrash.map { now - $0 < resetAfter } ?? false
        attempts = sameBurst ? attempts + 1 : 1
        lastCrash = now
        return attempts <= maxAttempts ? .reload : .giveUp
    }

    /// Someone asked for the page again (Retry): a fresh budget.
    mutating func reset() {
        attempts = 0
        lastCrash = nil
    }
}

/// Capture the scene's launch intent before activation and before SwiftUI's
/// onOpenURL callback. Activation alone cannot say that a cold launch had no URL.
final class CraftSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let urls = options.urlContexts.map { $0.url }
            + options.userActivities.filter { $0.activityType == NSUserActivityTypeBrowsingWeb }.compactMap { $0.webpageURL }
        if let url = urls.sorted(by: { $0.absoluteString < $1.absoluteString }).first {
            DeepLinkManager.shared.captureLaunchURL(url)
        }
    }
}

/// Evidence for a UI test whose wait for the app to go idle never ends
/// (#522): launched with `-CraftLogAnimations YES`, the app logs every two
/// seconds the layers that still have animations, and the nearest view
/// with a test ID around each. Off unless a test asks for it.
enum CraftAnimationProbe {
    private static var timer: Timer?

    static func startIfAsked() {
        guard UserDefaults.standard.bool(forKey: "CraftLogAnimations"), timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in log() }
    }

    private static func log() {
        var moving: [String] = []
        func named(_ view: UIView?) -> String {
            var current = view
            while let candidate = current {
                if let id = candidate.accessibilityIdentifier, !id.isEmpty { return "#" + id }
                current = candidate.superview
            }
            return ""
        }
        func visit(_ layer: CALayer) {
            if let keys = layer.animationKeys(), !keys.isEmpty {
                let view = layer.delegate as? UIView
                let owner = view.map { String(describing: type(of: $0)) } ?? String(describing: type(of: layer))
                moving.append("\(owner)\(named(view))[\(keys.joined(separator: ","))]")
            }
            layer.sublayers?.forEach(visit)
        }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.windows.forEach { visit($0.layer) }
        }
        guard !moving.isEmpty else { return }
        NSLog("[craft animations] %d: %@", moving.count, moving.prefix(12).joined(separator: " "))
    }
}

final class CraftAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let config = CraftConfig.bundled()
        CraftInterfaceStyleController.configure(config)
        CraftTintColorController.configure(config)
        CraftChromeFonts.configure(config)
        // First, so a crash anywhere in the rest of launch is reported too.
        #if CRAFT_FEATURE_CRASH_REPORTING
        CraftCrashReporter.shared.start(config)
        #endif
        CraftAnimationProbe.startIfAsked()
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().setNotificationCategories(CraftNotificationCategory.registered(config.notificationCategories ?? []))
        // Before launch finishes, which is the only time iOS accepts it.
        CraftBackgroundWork.shared.registerRefresh(config)
        // Secure storage written before v0.0.566 into the services its readers
        // use now, before the gate below or a first screen reads the sign-in.
        CraftSecureItems.migrateAtLaunch(config)
        // The shell, the app script and an all-native app's services now,
        // not when SwiftUI first draws: a launch in the background (a silent
        // push, a refresh, a route recording's location) draws nothing, and
        // its events still need someone to hear them.
        CraftHybrid.shared.configure(config)
        #if CRAFT_PERMISSION_HEALTH
        CraftHealthBackground.shared.emit = { type in
            let detail: [String: Any] = ["type": type]
            CraftEventManager.shared.sendToWeb("craftHealthBackground", data: detail)
            NotificationCenter.default.post(name: CraftWebServices.event, object: nil,
                userInfo: ["event": "craftHealthBackground", "detail": detail])
        }
        CraftHealthBackground.shared.configure(types: config.enableHealthKit && config.enableHealthKitBackground ? config.healthKitBackgroundTypes : [],
            frequency: config.healthKitBackgroundFrequency)
        #endif

        if let shortcuts = config.appShortcuts {
            application.shortcutItems = shortcuts.prefix(4).map { shortcut in
                UIApplicationShortcutItem(type: shortcut.id, localizedTitle: shortcut.title, localizedSubtitle: shortcut.subtitle,
                    icon: UIApplicationShortcutIcon(systemImageName: shortcut.symbol), userInfo: ["url": shortcut.url as NSString])
            }
        }
        if let shortcut = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            CraftEventManager.shared.handleShortcut(shortcut)
            // Returning false tells UIKit the launch-time item was handled and
            // prevents a second performActionFor callback for the same tap.
            return false
        }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        if session.role == .windowApplication { configuration.delegateClass = CraftSceneDelegate.self }
        return configuration
    }

    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        CraftEventManager.shared.handleShortcut(shortcutItem)
        completionHandler(true)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // A universal link takes the same road as a custom-scheme link. The
        // scene's onContinueUserActivity is where they normally arrive; this
        // is the road for a launch that does not go through a scene.
        if userActivity.activityType == NSUserActivityTypeBrowsingWeb, let url = userActivity.webpageURL {
            DeepLinkManager.shared.handleURL(url)
            return true
        }
        return CraftEventManager.shared.handleSiriActivity(userActivity)
    }

    /// A push with `content-available`: the page gets `craftSilentPush` with
    /// the payload, and iOS gets its answer when the page calls
    /// `craft.background.complete(ok)`, or after 25 seconds, inside the 30 iOS
    /// allows.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        let id = CraftBackgroundWork.shared.hold { ok in
            switch ok {
            case true?: completionHandler(.newData)
            case false?: completionHandler(.failed)
            case nil: completionHandler(.noData)
            }
        }
        CraftEventManager.shared.sendToWeb("craftSilentPush", data: ["id": id, "payload": CraftEventManager.pageData(userInfo)])
    }

    /// iOS relaunched the app because `craft.media.keep`'s background
    /// transfers finished (CraftNativeMediaTransfers): their session takes
    /// the events, stores the files, then says it is done.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        guard identifier == CraftNativeMediaTransfers.identifier else {
            completionHandler()
            return
        }
        CraftNativeMediaTransfers.shared.backgroundCompletion = completionHandler
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        NotificationCenter.default.post(name: .craftPushToken, object: token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NotificationCenter.default.post(name: .craftPushRegistrationError, object: error.localizedDescription)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        // Through the manager, not NotificationCenter. A tap that launches a
        // killed app arrives here before SwiftUI has built the Coordinator, and
        // NotificationCenter keeps nothing for an observer that does not exist
        // yet — so the tap was dropped, and the page opened wherever it opens
        // rather than where the notification pointed. The manager exists from
        // process start and holds the tap until the page is ready, the way it
        // already does for a home-screen shortcut.
        DispatchQueue.main.async {
            if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
                CraftEventManager.shared.handleNotificationResponse(response.notification.request.content.userInfo)
                completionHandler()
            } else if response.actionIdentifier == UNNotificationDismissActionIdentifier {
                completionHandler()
            } else {
                CraftEventManager.shared.handleNotificationAction(
                    request: response.notification.request, action: response.actionIdentifier,
                    userText: (response as? UNTextInputNotificationResponse)?.userText,
                    completion: completionHandler)
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Told to the page as well as shown. A page that is open when a push
        // lands used to hear about it only if someone tapped the banner, so it
        // could not refresh what the push was about while it was on screen.
        // The banner still shows: the page is told, not asked.
        CraftEventManager.shared.handleNotificationReceived(notification.request.content.userInfo)
        completionHandler([.banner, .badge, .sound])
    }
}

// MARK: - Native Event Manager

/// The app's own events: a notification tapped or arriving, a silent push,
/// background refresh, a home-screen or Siri shortcut. They go to the page,
/// or, in an app with an app script (`nativeApp`, CraftHybrid.swift), to that
/// script as `CRAFT_EVENT { event, detail }` instead. Either way an event
/// that arrives before its listener can hear it (a tap that launched the app)
/// waits for it, in order.
class CraftEventManager {
    static let shared = CraftEventManager()

    /// Who hears the app's events. Undecided until the shell is configured
    /// at launch, which may be after the first event (a launch shortcut).
    enum Listener {
        case undecided
        case page
        case appScript
        /// An all-native app with no app script: nothing hears them.
        case none
    }

    private weak var webView: WKWebView?
    private var isReady = false
    private var listener: Listener = .undecided
    private var pendingEvents: [(name: String, data: [String: Any])] = []
    /// The app script's delivery, once its bundle has run.
    private var appScriptSink: ((String, [String: Any]) -> Void)?

    // Internal construction also allows isolated event-delivery tests without
    // replacing the running app's singleton listener.
    init() {}

    func setWebView(_ webView: WKWebView) {
        self.webView = webView
    }

    /// From `CraftHybrid.configure`: whether an app script hears the app's
    /// events, and whether there is a page to hear them otherwise.
    func configure(appScript: Bool, page: Bool) {
        listener = appScript ? .appScript : (page ? .page : .none)
        guard listener == .none else { return }
        // Nothing will ever hear what is waiting; iOS gets its answer now
        // rather than at the background deadline.
        let events = pendingEvents
        pendingEvents.removeAll()
        for event in events { drop(event.name, data: event.data) }
    }

    /// The app script has run its bundle: whatever waited for it, in order.
    func appScriptReady(_ sink: @escaping (String, [String: Any]) -> Void) {
        appScriptSink = sink
        guard listener == .appScript else { return }
        let events = pendingEvents
        pendingEvents.removeAll()
        for event in events { sink(event.name, event.data) }
    }

    func setLoading() {
        isReady = false
    }

    func setReady() {
        isReady = true
        // Held for the app script, which the page's readiness says nothing about.
        guard listener != .appScript else { return }
        let events = pendingEvents
        pendingEvents.removeAll()
        for event in events {
            dispatch(event.name, data: event.data)
        }
    }

    func handleShortcut(_ shortcut: UIApplicationShortcutItem) {
        sendToWeb("craftShortcut", data: ["type": shortcut.type])
    }

    /// A tap on a notification, carrying the payload it was sent with.
    ///
    /// Keys that are not strings are dropped rather than failing the whole
    /// event: an APNs payload's keys always are, and the page could not index
    /// by anything else anyway.
    func handleNotificationResponse(_ userInfo: [AnyHashable: Any]) {
        sendToWeb("craftNotificationResponse", data: Self.pageData(userInfo))
    }

    /// Keep the response alive while the app script handles a background action.
    /// The existing readiness queue also covers a cold launch; app code answers
    /// craft.background.complete(ok, detail.id) and the normal deadline bounds it.
    func handleNotificationAction(request: UNNotificationRequest, action: String, userText: String?, completion: @escaping () -> Void) {
        let id = CraftBackgroundWork.shared.hold { _ in completion() }
        var detail: [String: Any] = ["id": id, "actionId": action,
            "notificationId": request.identifier, "categoryId": request.content.categoryIdentifier,
            "data": Self.pageData(request.content.userInfo)]
        if let userText { detail["userText"] = userText }
        sendToWeb("craftNotificationAction", data: detail)
    }

    /// A notification that arrived while the app was in front, in the same
    /// shape as a tap so one handler can read both.
    func handleNotificationReceived(_ userInfo: [AnyHashable: Any]) {
        sendToWeb("craftNotificationReceived", data: Self.pageData(userInfo))
    }

    static func pageData(_ userInfo: [AnyHashable: Any]) -> [String: Any] {
        var data: [String: Any] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String else { continue }
            data[key] = value
        }
        return data
    }

    func handleSiriActivity(_ activity: NSUserActivity) -> Bool {
        let prefix = "\(Bundle.main.bundleIdentifier ?? "{{BUNDLE_ID}}")."
        guard activity.activityType.hasPrefix(prefix) else { return false }

        let action = activity.userInfo?["action"] as? String
            ?? String(activity.activityType.dropFirst(prefix.count))
        var data: [String: Any] = [:]
        for (key, value) in activity.userInfo ?? [:] {
            guard let key = key as? String, key != "action" else { continue }
            data[key] = value
        }
        sendToWeb("craftSiriShortcut", data: ["action": action, "data": data])
        return true
    }

    /// Dispatch now if the page (or the app script) can hear it, or hold it
    /// until it can. The name says "web" for the page it was written for; the
    /// event names are spelled at its call sites, where the conformance test
    /// reads the vocabulary from.
    func sendToWeb(_ event: String, data: [String: Any]) {
        switch listener {
        case .appScript:
            guard let appScriptSink else {
                pendingEvents.append((event, data))
                // Background work cannot wait for a first frame that a
                // launch in the background never draws.
                if event == "craftSilentPush" || event == "craftBackgroundRefresh" { CraftHybrid.shared.backgroundWorkWaiting() }
                return
            }
            appScriptSink(event, data)
        case .none:
            drop(event, data: data)
        case .page, .undecided:
            guard listener == .page, isReady, webView != nil else {
                pendingEvents.append((event, data))
                return
            }
            dispatch(event, data: data)
        }
    }

    /// Zig already delivers to the page; native-only delivery must not repeat it.
    func sendToAppScript(_ event: String, data: [String: Any]) {
        guard listener == .appScript else { return }
        sendToWeb(event, data: data)
    }

    /// An event no one will hear: logged, and background work it holds is
    /// answered at once.
    private func drop(_ event: String, data: [String: Any]) {
        NSLog("[craft] %@: the app has no page and no app script (nativeApp) to hear it", event)
        if let id = data["id"] as? String { CraftBackgroundWork.shared.release(id) }
    }

    private func dispatch(_ event: String, data: [String: Any]) {
        CraftWebJS.dispatchEvent(event, detail: data, in: webView)
    }
}

// MARK: - Background work

/// The page's share of background time: a silent push (`craftSilentPush`) and
/// iOS's scheduled app refresh (`craftBackgroundRefresh`). Each holds iOS's
/// completion until the page calls `craft.background.complete(ok)` (with the
/// event's `id`, or with none for everything pending), or for 25 seconds. In
/// an app with an app script the script hears both and answers the same way,
/// through the native `Background.complete` (CraftNativeActions.swift).
///
/// The page has to be alive to do the work: when iOS wakes an app it had
/// suspended, it is; when it launches one it had ended, the event waits for
/// the page like any other and the deadline answers iOS.
final class CraftBackgroundWork {
    static let shared = CraftBackgroundWork()
    static let deadline: TimeInterval = 25

    private var pending: [String: (Bool?) -> Void] = [:]
    private var refreshIdentifier: String?
    private var refreshInterval: TimeInterval = 15 * 60

    private init() {}

    /// Hold `finish` until the page answers the event that carries the
    /// returned id: true or false from the page, nil when the deadline passed
    /// first. The caller sends that event, with the id in its detail, after
    /// this returns. It names the event itself so every event the page can
    /// hear is spelled at a `sendToWeb` call, where the conformance test reads
    /// the vocabulary from.
    func hold(_ finish: @escaping (Bool?) -> Void) -> String {
        let id = UUID().uuidString
        pending[id] = finish
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.deadline) { [weak self] in self?.end(id, ok: nil) }
        return id
    }

    /// `craft.background.complete(ok, id?)`.
    func complete(id: String?, ok: Bool) {
        if let id {
            end(id, ok: ok)
        } else {
            for id in Array(pending.keys) { end(id, ok: ok) }
        }
    }

    /// Work no one will do (nothing hears its event): iOS is answered now,
    /// as the deadline would have.
    func release(_ id: String) {
        end(id, ok: nil)
    }

    private func end(_ id: String, ok: Bool?) {
        guard let finish = pending.removeValue(forKey: id) else { return }
        finish(ok)
    }

    /// BGAppRefreshTask, when `backgroundRefresh.enabled`: registered at
    /// launch, asked for again each time the app goes to the background and
    /// after each run, no sooner than `minimumIntervalMinutes` (15 by
    /// default). iOS decides when it actually runs.
    func registerRefresh(_ config: CraftConfig) {
        #if CRAFT_FEATURE_BACKGROUND_TASKS
        guard let refresh = config.backgroundRefresh, refresh.enabled else { return }
        let identifier = refresh.identifier.flatMap { $0.isEmpty ? nil : $0 }
            ?? "\(Bundle.main.bundleIdentifier ?? config.bundleId).refresh"
        refreshIdentifier = identifier
        refreshInterval = max(1, refresh.minimumIntervalMinutes ?? 15) * 60
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            DispatchQueue.main.async { CraftBackgroundWork.shared.run(task) }
        }
        guard registered else {
            print("Craft: background refresh \(identifier) could not be registered; is it in BGTaskSchedulerPermittedIdentifiers?")
            return
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            CraftBackgroundWork.shared.scheduleRefresh()
        }
        #endif
    }

    func scheduleRefresh() {
        #if CRAFT_FEATURE_BACKGROUND_TASKS
        guard let refreshIdentifier else { return }
        let request = BGAppRefreshTaskRequest(identifier: refreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: refreshInterval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // The simulator refuses every request; a device refuses one
            // with Background App Refresh off.
            print("Craft: background refresh not scheduled: \(error)")
        }
        #endif
    }

    #if CRAFT_FEATURE_BACKGROUND_TASKS
    private func run(_ task: BGTask) {
        scheduleRefresh()
        let id = hold { ok in
            task.setTaskCompleted(success: ok ?? false)
        }
        task.expirationHandler = {
            DispatchQueue.main.async { CraftBackgroundWork.shared.end(id, ok: false) }
        }
        CraftEventManager.shared.sendToWeb("craftBackgroundRefresh", data: ["id": id])
    }
    #endif
}

// MARK: - App Entry Point
@main
struct CraftApp: App {
    @UIApplicationDelegateAdaptor(CraftAppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some SwiftUI.Scene {
        WindowGroup {
            Group {
                #if CRAFT_FEATURE_REMOTE_SITE_CHOOSER
                if let chooser = appState.config.remoteSiteChooser {
                    CraftRemoteSiteShell(config: appState.config, chooser: chooser)
                } else {
                    rootContent
                }
                #else
                rootContent
                #endif
            }
                .overlay {
                    // A standalone native screen has no page to signal readiness.
                    CraftSplashView(background: appState.config.resolvedBackgroundColor,
                                    observesPage: CraftHybrid.shared.isEnabled || appState.config.renderer != "native",
                                    lockupLayout: appState.config.splashLockup)
                }
                .tint(appState.tintColor)
                .preferredColorScheme(appState.appearanceScheme)
                .environmentObject(appState)
                .onOpenURL { url in
                    // Handle deep links and universal links
                    DeepLinkManager.shared.handleURL(url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL {
                        DeepLinkManager.shared.handleURL(url)
                    }
                }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        if CraftHybrid.shared.isEnabled {
            // Native screens by path, with tabs (CraftHybrid.swift):
            // the native screen for the start path at once, and in a
            // web app (hybrid) the page warm behind it. An all-native
            // app (renderer "native" with nativeScreens) has the same
            // shell and no web view at all.
            ZStack(alignment: .bottom) {
                CraftColorSchemeObserver()
                CraftHybridRoot(config: appState.config)
                    .ignoresSafeArea()
            }
            // The keyboard covers the tab bar, as it does UIKit's: the
            // stack kept out of the keyboard's way and carried the bar
            // up above it, over the field being typed in.
            .ignoresSafeArea(.keyboard, edges: .bottom)
        } else if appState.config.renderer == "native" {
            #if CRAFT_FEATURE_NATIVE_SCREENS
            // One native screen and its stack: no paths, no tabs.
            // The screen keeps itself out of the keyboard's way (its
            // own bottom safe area, CraftNativeScreen.swift); SwiftUI
            // shrinking it as well took the keyboard's height twice,
            // and a screen's scroll views and text views were squeezed
            // to nothing whenever the keyboard came up.
            CraftNativeScreen(config: appState.config)
                .ignoresSafeArea(.keyboard, edges: .bottom)
            #else
            EmptyView()
            #endif
        } else {
            // The page's own chrome, drawn natively over it: the tab
            // bar the page asks for, and the splash until it is ready.
            ZStack(alignment: .bottom) {
                CraftColorSchemeObserver()
                CraftWebView(config: appState.config)
                    .ignoresSafeArea()
                CraftTabBarView()
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
    }
}

// MARK: - Native chrome: the tab bar and the launch splash
//
// Both belong to the screen rather than to the page, so they are drawn here in
// SwiftUI and the page only describes them. The page reaches them through the
// `craftChrome` message handler, which exists from the first byte of the
// document; `window.craft` arrives only once the page has finished loading,
// images and all, and a tab bar or a splash that waited for it would be late
// on every launch.

/// Finger tracking changes only the indicator. Publishing it on CraftChrome
/// invalidated the glass surface, every tab and the splash for every pan event.
final class CraftTabSwipeProgress: ObservableObject {
    @Published var position: CGFloat?
    @Published var isScrubbing = false
}

final class CraftChrome: ObservableObject {
    static let shared = CraftChrome()

    struct Tab: Identifiable, Equatable {
        let id: String
        let title: String
        let symbol: String
        var badge: String?
        var iconText: String? = nil
        var titleOverride: String? = nil
        var iconTint: String? = nil
        var iconPulse = false
        /// The page's own symbol for the tab while it says so (a live
        /// reading's filled heart), in place of the configured one.
        var iconSymbol: String? = nil
        var selectedSymbol: String? = nil
        var selectedIconTint: String? = nil
        var selectedIconPulse: Bool? = nil

        static func normalizedSelectedSymbol(_ value: String?) -> String? {
            guard let name = value?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            return name
        }

        func iconAppearance(selected: Bool, motionAllowed: Bool) -> (symbol: String, tint: String?, pulse: Bool) {
            let name = selected ? selectedSymbol ?? iconSymbol ?? symbol : iconSymbol ?? symbol
            let tint = selected ? selectedIconTint ?? iconTint : iconTint
            let pulse = selected ? selectedIconPulse ?? iconPulse : iconPulse
            return (name, tint, pulse && motionAllowed)
        }
        var displayTitle: String { titleOverride ?? title }
        var accessibilityLabel: String? = nil
        /// What VoiceOver reads as the value, instead of the badge: for a
        /// label that already says the count. Empty reads nothing.
        var accessibilityValue: String? = nil
        /// The value to read: the page's own, else the badge.
        var spokenValue: String? { accessibilityValue.map { $0.isEmpty ? nil : $0 } ?? badge }
        var image: String? = nil
        /// A compact floating icon, instead of the system full-width accessory shelf.
        var iconOnly = false
        /// "vertical" or "horizontal": a shared material capsule. "beside":
        /// the primary action alone, a circle in the tab bar's own row.
        /// "searchBar": Apple Mail-style Liquid Glass floating row (leading
        /// circular action, center search capsule, trailing circular action).
        /// Nil keeps separate floating buttons.
        var accessoryLayout: String? = nil
        /// Whether the actions share one capsule.
        var accessoryGrouped: Bool { accessoryLayout == "vertical" || accessoryLayout == "horizontal" }
        /// Whether the accessory draws the floating Mail-style search bar dock.
        var isSearchBar: Bool { accessoryLayout == "searchBar" }
        /// Center search capsule configuration when `isSearchBar` is true.
        var searchPlaceholder: String? = nil
        var searchPath: String? = nil
        var searchSymbol: String? = nil
        var searchAccessibilityLabel: String? = nil
        var searchPresentation: String? = nil
        /// When true on a searchBar dock, replaces the bottom tab bar on this screen.
        var replacesTabBar = false
        /// How a tab accessory or one of its companions opens its path:
        /// "cover" for over everything, in a stack of its own.
        var presentation: String? = nil
        var companions: [Tab] = []
        /// A floating action that is on: a mode it switched (tracking in
        /// Maps), drawn in the tint whatever screen is showing.
        var active = false
        /// A tap opens these destinations in a compact menu instead of navigating.
        var menu: [TabMenuItem] = []
    }

    struct TabMenuItem: Equatable, Identifiable {
        let id: String
        let title: String
        let symbol: String
        /// What VoiceOver reads instead of the title ("Chat, 2 unread").
        var accessibilityLabel: String? = nil
        /// Short text beside the title (an unread count), up to 8 characters.
        var badge: String? = nil
        /// "cover": the choice opens over everything, as an accessory can.
        var presentation: String? = nil
    }

    /// A tab accessory's menu, from a page: up to twelve choices, each with an
    /// absolute, single-slashed path and a title. The same rules apply to the
    /// primary action's menu and its companions'.
    static func tabMenu(_ raw: Any?) -> [TabMenuItem] {
        ((raw as? [[String: Any]]) ?? []).prefix(12).compactMap { choice in
            guard let destination = choice["path"] as? String,
                  destination.hasPrefix("/"), !destination.hasPrefix("//"),
                  let label = choice["title"] as? String, !label.isEmpty else { return nil }
            return TabMenuItem(id: destination, title: label, symbol: choice["symbol"] as? String ?? "circle",
                accessibilityLabel: (choice["accessibilityLabel"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(160)) },
                badge: (choice["badge"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(8)) },
                presentation: choice["presentation"] as? String == "cover" ? "cover" : nil)
        }
    }

    @Published var tabs: [Tab] = []
    @Published var tabAccessory: Tab?
    private weak var tabAccessoryOwner: AnyObject?

    /// Where the compact tab actions float over the page, in window
    /// coordinates, and the shell that drew them; nil when nothing floats.
    /// They cover the trailing end of whatever scrolls behind them, so a
    /// screen gives its scroll views that much room at the end (#523): the
    /// last row can be brought clear without the app knowing this geometry.
    private(set) var floatingActions: CGRect?
    private(set) weak var floatingActionsHost: UIView?
    static let floatingActionsDidMove = Notification.Name("CraftFloatingActionsDidMove")

    func floatingActionsMoved(to frame: CGRect?, in host: UIView?) {
        let next = frame.flatMap { $0.isNull || $0.isEmpty ? nil : $0.integral }
        guard next != floatingActions || (next != nil && host !== floatingActionsHost) else { return }
        floatingActions = next
        floatingActionsHost = next == nil ? nil : host
        NotificationCenter.default.post(name: Self.floatingActionsDidMove, object: self)
        publishLayout()
    }

    /// How far the floating actions reach up into the page from its bottom
    /// edge, and where they are in its coordinates: a web page has no scroll
    /// view for the host to pad, so it is told instead (#523). Zero and nil
    /// while nothing floats, the keyboard is up, or the page ends above them.
    private func floatingActionsInPage() -> (reach: Int, frame: CGRect?) {
        let allowsHiddenBar = tabAccessory?.isSearchBar == true
        guard (tabBarVisible || allowsHiddenBar), !keyboardUp, let actions = floatingActions,
              let page = webView, page.window != nil else { return (0, nil) }
        let inPage = page.convert(actions, from: nil)
        // In the tab bar's own row, the action reaches no higher than the bar
        // already does: the page is told where it is, with nothing to clear.
        if tabAccessory?.accessoryLayout == "beside" { return (0, inPage.integral) }
        let reach = max(0, page.bounds.maxY - inPage.minY)
        guard reach > 0, inPage.minY < page.bounds.maxY else { return (0, nil) }
        return (Int(reach.rounded()), inPage.integral)
    }
    @Published var selected: String?
    /// The visible destination may be the accessory, independently of its owning stack.
    @Published var visiblePath: String?
    var accessorySelected: Bool {
        guard let accessory = tabAccessory else { return false }
        return ([accessory] + accessory.companions).contains { accessorySelected($0) }
    }
    func accessorySelected(_ accessory: Tab) -> Bool {
        guard let path = visiblePath else { return false }
        return path == accessory.id || path.hasPrefix(accessory.id + "/")
    }
    /// Drawn in the tint: its destination is showing, or the app says it is on.
    func accessoryActive(_ accessory: Tab) -> Bool { accessory.active || accessorySelected(accessory) }
    var highlightedTab: String? { accessorySelected ? nil : selected }
    let tabSwipeProgress = CraftTabSwipeProgress()
    private(set) var tabSwipePosition: CGFloat? {
        get { tabSwipeProgress.position }
        set { tabSwipeProgress.position = newValue }
    }
    @Published var tabBarVisible = false
    @Published var splashVisible = true
    @Published var tint: UIColor?
    /// Whether a hybrid page lets the shell claim horizontal swipes for tabs.
    /// Native screens use their own per-screen `tabSwipeEnabled` option.
    private(set) var tabSwipeEnabled = true
    /// The selected tab highlight's corner radius. Nil preserves the default
    /// capsule, while a finite non-negative value opts into a rounded rect.
    private(set) var tabSelectionCornerRadius: CGFloat?
    /// The configured static shape, retained when the page updates only its
    /// tabs or selected item at runtime.
    private var configuredTabSelectionCornerRadius: CGFloat?
    private(set) var tabSelectionColor: UIColor?

    weak var webView: WKWebView?
    /// What the tab bar covers at the bottom of the screen, in points.
    private var occupied: CGFloat = 0
    private var pendingHide: DispatchWorkItem?
    private var splashDeadline: DispatchWorkItem?
    /// Made as the app starts, so a wait counted from launch starts here.
    private let createdAt = CACurrentMediaTime()
    private var tabSwipePrevious: String?
    private var tabSwipeTarget: String?
    private var tabBarScrubIndex: Int?
    private(set) var isScrubbingTabBar = false
    private(set) var tabBarScrubHapticCount = 0
    /// One generator for every tab change. A new one per tick started the
    /// Taptic Engine cold each time, on the main thread, late.
    private let selectionFeedback = UISelectionFeedbackGenerator()
    /// The keyboard is up and covers the tab bar, so the page need not leave
    /// room for it: the web view ends at the keyboard (CraftHybrid's webHost).
    private var keyboardUp = false

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keyboardChanged(up: true)
        }
        center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keyboardChanged(up: false)
        }
    }

    private func keyboardChanged(up: Bool) {
        guard up != keyboardUp else { return }
        keyboardUp = up
        publishLayout()
    }

    /// The tab bar from `tabs` in craft.config.json, there before the page
    /// loads; the page's own `tabBar` message replaces it later. `splash`
    /// false when the first screen is native and draws itself.
    func configure(tabs configured: [CraftConfig.Tab], selected: String?, splash: Bool, appearance: CraftConfig.TabBar? = nil) {
        splashVisible = splash
        tabSwipeEnabled = true
        configuredTabSelectionCornerRadius = appearance?.selection?.cornerRadius
            .flatMap { $0.isFinite && $0 >= 0 ? CGFloat($0) : nil }
        tabSelectionCornerRadius = configuredTabSelectionCornerRadius
        tabSelectionColor = appearance?.selection?.color.flatMap { UIColor(hex: $0) }
        guard !configured.isEmpty else { return }
        tabs = configured.map { Tab(id: $0.id, title: $0.title, symbol: $0.symbol ?? "circle", badge: nil, selectedSymbol: Tab.normalizedSelectedSymbol($0.selectedSymbol), selectedIconTint: $0.selectedIconTint, selectedIconPulse: $0.selectedIconPulse) }
        self.selected = selected ?? configured.first?.id
        tabBarVisible = true
    }

    /// A native screen that wants the whole screen (a workout under way) asks
    /// the bar away while it shows (`tabBarHidden`, CraftNativeScreen.swift);
    /// the next screen shown says again. The page's own hideTabBar is apart.
    private(set) var hiddenByScreen = false

    /// Change one tab's caption or icon without replacing stacks or selection.
    func updateTab(_ item: [String: Any]) {
        guard let id = item["id"] as? String, let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        // One live reading is one change. Mutating a member of a Published
        // array sends objectWillChange for every field, including equal ones,
        // rebuilding the glass bar repeatedly while its content scrolls.
        var next = tabs[index]
        if item.keys.contains("iconText") {
            next.iconText = (item["iconText"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(8)) }
        }
        if item.keys.contains("title") {
            next.titleOverride = (item["title"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(40)) }
        }
        if item.keys.contains("iconTint") {
            next.iconTint = (item["iconTint"] as? String).flatMap { UIColor(hex: $0) == nil ? nil : $0 }
        }
        if item.keys.contains("iconPulse") {
            next.iconPulse = item["iconPulse"] as? Bool ?? false
        }
        if item.keys.contains("symbol") {
            next.iconSymbol = Tab.normalizedSelectedSymbol(item["symbol"] as? String)
        }
        if item.keys.contains("selectedSymbol") {
            next.selectedSymbol = Tab.normalizedSelectedSymbol(item["selectedSymbol"] as? String)
        }
        if item.keys.contains("selectedIconTint") {
            next.selectedIconTint = (item["selectedIconTint"] as? String).flatMap { UIColor(hex: $0) == nil ? nil : $0 }
        }
        if item.keys.contains("selectedIconPulse") {
            next.selectedIconPulse = item["selectedIconPulse"] as? Bool
        }
        if item.keys.contains("accessibilityLabel") {
            next.accessibilityLabel = (item["accessibilityLabel"] as? String).map { String($0.prefix(160)) }
        }
        if item.keys.contains("image") {
            next.image = (item["image"] as? String).flatMap { URL(string: $0)?.scheme == "https" ? $0 : nil }
        }
        if item.keys.contains("badge") {
            next.badge = (item["badge"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(8)) }
        }
        guard next != tabs[index] else { return }
        tabs[index] = next
    }
    /// A destination beside the tab pill, outside the tab stacks and swipe order.
    func updateTabAccessory(_ item: [String: Any]?, owner: AnyObject? = nil) {
        let next: Tab?
        if let item, let path = item["path"] as? String,
           path.hasPrefix("/"), !path.hasPrefix("//"),
           let title = item["title"] as? String {
            let layout = (item["layout"] as? String).flatMap { ["vertical", "horizontal", "beside", "searchBar"].contains($0) ? $0 : nil }
            let searchDict = item["search"] as? [String: Any]
            let searchPath = (searchDict?["path"] as? String).flatMap { $0.hasPrefix("/") && !$0.hasPrefix("//") ? $0 : nil }
            let searchPlaceholder = (searchDict?["placeholder"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(80)) }
            let searchSymbol = (searchDict?["symbol"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let searchA11y = (searchDict?["accessibilityLabel"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(160)) }
            let searchPresentation = searchDict?["presentation"] as? String == "cover" ? "cover" : nil
            var companions: [Tab] = []
            if layout == "searchBar", let leading = item["leading"] as? [String: Any],
               let leadingPath = leading["path"] as? String,
               leadingPath.hasPrefix("/"), !leadingPath.hasPrefix("//"),
               let leadingTitle = leading["title"] as? String {
                companions = [Tab(id: leadingPath, title: leadingTitle, symbol: leading["symbol"] as? String ?? "line.3.horizontal.decrease",
                    badge: (leading["badge"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(8)) },
                    accessibilityLabel: leading["accessibilityLabel"] as? String, iconOnly: true,
                    presentation: leading["presentation"] as? String == "cover" ? "cover" : nil,
                    active: leading["selected"] as? Bool ?? false,
                    menu: Self.tabMenu(leading["menu"]))]
            } else {
                companions = ((item["companions"] as? [[String: Any]]) ?? []).prefix(2).compactMap { action in
                    guard let companionPath = action["path"] as? String,
                          companionPath.hasPrefix("/"), !companionPath.hasPrefix("//"), companionPath != path,
                          let companionTitle = action["title"] as? String else { return nil }
                    return Tab(id: companionPath, title: companionTitle, symbol: action["symbol"] as? String ?? "circle",
                        accessibilityLabel: action["accessibilityLabel"] as? String, iconOnly: true,
                        presentation: action["presentation"] as? String == "cover" ? "cover" : nil,
                        active: action["selected"] as? Bool ?? false,
                        menu: Self.tabMenu(action["menu"]))
                }
            }
            next = Tab(id: path, title: title, symbol: item["symbol"] as? String ?? "bubble.left",
                badge: (item["badge"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(8)) },
                accessibilityLabel: item["accessibilityLabel"] as? String,
                accessibilityValue: (item["accessibilityValue"] as? String).map { String($0.prefix(160)) },
                iconOnly: (item["iconOnly"] as? Bool ?? false) || layout != nil,
                accessoryLayout: layout,
                searchPlaceholder: searchPlaceholder,
                searchPath: searchPath,
                searchSymbol: searchSymbol,
                searchAccessibilityLabel: searchA11y,
                searchPresentation: searchPresentation,
                replacesTabBar: layout == "searchBar" ? (item["replacesTabBar"] as? Bool ?? true) : false,
                presentation: item["presentation"] as? String == "cover" ? "cover" : nil,
                companions: companions,
                active: item["selected"] as? Bool ?? false,
                // With a menu a tap opens it instead of `path`.
                menu: Self.tabMenu(item["menu"]))
        } else {
            next = nil
        }
        tabAccessoryOwner = owner
        guard tabAccessory != next else { return }
        tabAccessory = next
    }

    /// A screen going away gives its accessory up without taking it off the
    /// bar (a retained or prepared screen cannot clear another's): the screen coming in shows it until it says what it wants. Taken
    /// off at once, the pill stretched across the bar and back while the
    /// next screen (Messages, opened from the accessory; a tab opened for the
    /// first time) started up and set the same accessory again.
    func releaseTabAccessory(ownedBy owner: AnyObject) {
        guard tabAccessoryOwner === owner else { return }
        tabAccessoryOwner = nil
    }

    /// Takes off an accessory nobody claims any more: the screen now showing
    /// drew without asking for one, or is a page that never does.
    func clearUnclaimedTabAccessory() {
        guard tabAccessoryOwner == nil, tabAccessory != nil else { return }
        tabAccessory = nil
    }

    func setHiddenByScreen(_ hidden: Bool) {
        guard hiddenByScreen != hidden else { return }
        hiddenByScreen = hidden
        pendingHide?.cancel()
        withAnimation(Self.motion(.easeInOut(duration: 0.2))) { tabBarVisible = !hidden && !tabs.isEmpty }
        publishLayout()
    }

    /// However the page behaves, the splash is gone after `seconds`
    /// (`splashMaxSeconds`, three by default). It used to be ten: a page that
    /// never painted held a logo on screen for ten seconds, which reads as a
    /// hang rather than a launch.
    func holdSplash(atMost seconds: Double, fromLaunch: Bool = false) {
        guard splashVisible else { return }
        splashDeadline?.cancel()
        let deadline = DispatchWorkItem { [weak self] in self?.hideSplash() }
        splashDeadline = deadline
        // From launch, the time already spent counts: a slow first frame does
        // not buy the screen a longer wait.
        let left = fromLaunch ? seconds - (CACurrentMediaTime() - createdAt) : seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + max(fromLaunch ? 0 : 0.5, left), execute: deadline)
    }

    func handle(_ body: [String: Any]) {
        switch body["type"] as? String {
        case "tabBar":
            pendingHide?.cancel()
            tabSelectionCornerRadius = Self.selectionCornerRadius(body["selection"])
            tabs = (body["tabs"] as? [[String: Any]] ?? []).compactMap { item in
                guard let id = item["id"] as? String, let title = item["title"] as? String else { return nil }
                let badge = (item["badge"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                return Tab(id: id, title: title, symbol: item["symbol"] as? String ?? "circle", badge: badge,
                    selectedSymbol: Tab.normalizedSelectedSymbol(item["selectedSymbol"] as? String),
                    selectedIconTint: (item["selectedIconTint"] as? String).flatMap { UIColor(hex: $0) == nil ? nil : $0 },
                    selectedIconPulse: item["selectedIconPulse"] as? Bool)
            }
            if let selected = body["selected"] as? String {
                self.selected = selected
                CraftHybrid.shared.pageSelectedTab(selected)
            }
            if let hex = body["tint"] as? String {
                let light = UIColor(hex: hex)
                let dark = (body["tintDark"] as? String).flatMap { UIColor(hex: $0) }
                tint = light.map { light in dark.map { dark in UIColor { $0.userInterfaceStyle == .dark ? dark : light } } ?? light }
            }
            if let swipeEnabled = body["swipeEnabled"] as? Bool { tabSwipeEnabled = swipeEnabled }
            if !body.keys.contains("selection") { tabSelectionCornerRadius = configuredTabSelectionCornerRadius }
            withAnimation(Self.motion(.easeOut(duration: 0.2))) { tabBarVisible = !tabs.isEmpty && !hiddenByScreen }
            publishLayout()
        case "selectTab":
            if let id = body["id"] as? String, id != selected {
                withAnimation(Self.motion(.spring(response: 0.32, dampingFraction: 0.86))) { selected = id }
            }
            if let id = body["id"] as? String { CraftHybrid.shared.pageSelectedTab(id) }
        case "hideTabBar":
            // Later, and only if no screen asks for the bar meanwhile: moving
            // between two screens that both have it unmounts one bar and
            // mounts the next, and the bar must not blink in between.
            pendingHide?.cancel()
            let hide = DispatchWorkItem { [weak self] in
                withAnimation(Self.motion(.easeIn(duration: 0.18))) { self?.tabBarVisible = false }
                self?.occupied = 0
                self?.publishLayout()
            }
            pendingHide = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: hide)
        case "ready":
            hideSplash()
        case "painted":
            // The page's first contentful paint, two frames on: something of
            // the page is on screen, so the launch screen has done its job
            // even if the page never says `ready`.
            hideSplash()
        default:
            break
        }
    }

    private static func selectionCornerRadius(_ value: Any?) -> CGFloat? {
        guard let selection = value as? [String: Any],
              let raw = selection["cornerRadius"] as? NSNumber,
              raw.doubleValue.isFinite,
              raw.doubleValue >= 0,
              raw.doubleValue <= Double(CGFloat.greatestFiniteMagnitude) else { return nil }
        return CGFloat(raw.doubleValue)
    }

    /// A tap on a tab: the page navigates, and says which tab is current.
    ///
    /// No haptic. UITabBar plays none, and a tab bar that ticks on every tap is
    /// one of the small things that gives a web shell away.
    func tap(_ tab: Tab) {
        let reselect = tab.id == selected
        if !reselect {
            // A tab's screen not made yet is made first, so the pill moves on
            // a free main thread rather than stalling behind its mount.
            CraftHybrid.shared.mountTabBeforeSelecting(tab.id)
            withAnimation(Self.motion(.spring(response: 0.32, dampingFraction: 0.86))) { selected = tab.id }
        }
        // A hybrid app shows the tab's own stack first; the page hears the
        // tap unless the shell handled all of it (a native tab's reselect).
        guard CraftHybrid.shared.tabTapped(tab.id, reselect: reselect) else { return }
        emit("craftTabSelect", ["id": tab.id])
    }

    /// A completed horizontal swipe selects the adjacent tab. The shell owns
    /// this path so it works over both native screens and the shared WebView.
    /// The gesture recognizer yields before calling this for a screen-owned
    /// horizontal scroll or custom pager.
    func swipe(to id: String) {
        guard id != selected, tabs.contains(where: { $0.id == id }) else { return }
        withAnimation(Self.motion(.spring(response: 0.32, dampingFraction: 0.86))) { selected = id }
        selectionFeedback.selectionChanged()
        guard CraftHybrid.shared.tabTapped(id, reselect: false) else { return }
        emit("craftTabSelect", ["id": id])
    }

    /// Move the tab indicator with an in-flight native-stack swipe. The
    /// controller commits or restores this preview when the finger lifts.
    func beginTabSwipe(to id: String, from previous: String) {
        guard id != previous, tabs.contains(where: { $0.id == id }) else { return }
        // The tick comes as the swipe commits; wake the Taptic Engine now, as
        // UIFeedbackGenerator asks, so it is on time rather than late.
        selectionFeedback.prepare()
        // A page's pending selection report may disagree with the native
        // stack. Cancellation belongs to the stack the finger left.
        tabSwipePrevious = previous
        tabSwipeTarget = id
        withAnimation(nil) {
            tabSwipePosition = tabs.firstIndex(where: { $0.id == previous }).map { CGFloat($0) }
            selected = id
        }
    }

    /// The capsule shares the gesture's progress, rather than jumping to the
    /// next item as soon as the pan recognizer begins.
    func updateTabSwipe(progress: CGFloat) {
        guard let previous = tabSwipePrevious, let target = tabSwipeTarget,
              let from = tabs.firstIndex(where: { $0.id == previous }),
              let to = tabs.firstIndex(where: { $0.id == target }) else { return }
        let position = CGFloat(from) + CGFloat(to - from) * min(1, max(0, progress))
        if tabSwipePosition != position { withAnimation(nil) { tabSwipePosition = position } }
    }

    func settleTabSwipe(completed: Bool, duration: TimeInterval) {
        guard let id = completed ? tabSwipeTarget : tabSwipePrevious,
              let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(Self.motion(.easeOut(duration: duration))) { tabSwipePosition = CGFloat(index) }
    }

    func cancelTabSwipe(restoringSelection: Bool = true) {
        guard let previous = tabSwipePrevious else { return }
        tabSwipePrevious = nil
        tabSwipeTarget = nil
        withAnimation(nil) { tabSwipePosition = nil }
        if restoringSelection {
            withAnimation(nil) { selected = previous }
        }
    }

    func commitTabSwipe(to id: String) {
        tabSwipePrevious = nil
        tabSwipeTarget = nil
        withAnimation(nil) { tabSwipePosition = nil }
        guard tabs.contains(where: { $0.id == id }) else { return }
        withAnimation(nil) { selected = id }
        selectionFeedback.selectionChanged()
        guard CraftHybrid.shared.tabTapped(id, reselect: false) else { return }
        emit("craftTabSelect", ["id": id])
    }

    /// Paired SwiftUI accessibility traits for a tab button so switching away
    /// explicitly removes `.isSelected` instead of leaving visited tabs selected (#694).
    static func tabAccessibilityTraits(selected: Bool) -> (add: AccessibilityTraits, remove: AccessibilityTraits) {
        (selected ? [.isSelected, .isButton] : .isButton, selected ? [] : .isSelected)
    }

    /// Paired SwiftUI accessibility traits for a tab accessory button (#694).
    static func accessoryAccessibilityTraits(selected: Bool) -> (add: AccessibilityTraits, remove: AccessibilityTraits) {
        (selected ? .isSelected : [], selected ? [] : .isSelected)
    }

    /// Maps a local horizontal drag coordinate across the tab bar capsule to
    /// the lens indicator position and hovered tab index, respecting RTL layout
    /// direction and Reduce Motion (snapping cleanly to slot indices when
    /// Reduce Motion is enabled).
    static func tabBarScrubTarget(
        locationX: CGFloat,
        barWidth: CGFloat,
        tabCount: Int,
        isRightToLeft: Bool,
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled
    ) -> (position: CGFloat, index: Int)? {
        guard tabCount > 0, barWidth.isFinite, barWidth > 0, locationX.isFinite else { return nil }
        let clampedX = min(barWidth, max(0, locationX))
        let leadingX = isRightToLeft ? (barWidth - clampedX) : clampedX
        let slotWidth = barWidth / CGFloat(tabCount)
        let maxIndex = tabCount - 1
        let index = min(maxIndex, max(0, Int(floor(leadingX / slotWidth))))
        if reduceMotion {
            return (CGFloat(index), index)
        }
        let continuous = min(CGFloat(maxIndex), max(0, (leadingX / slotWidth) - 0.5))
        return (continuous, index)
    }

    /// Begins or updates a Find My-style drag across the SwiftUI tab bar.
    /// Updates only `tabSwipeProgress` so tab content does not rebuild on every
    /// drag frame, and fires selection haptics as the lens crosses tab slots.
    func updateTabBarScrub(
        locationX: CGFloat,
        barWidth: CGFloat,
        isRightToLeft: Bool = false,
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled
    ) {
        guard tabs.count > 1,
              let target = Self.tabBarScrubTarget(
                  locationX: locationX,
                  barWidth: barWidth,
                  tabCount: tabs.count,
                  isRightToLeft: isRightToLeft,
                  reduceMotion: reduceMotion
              ) else { return }
        if !isScrubbingTabBar {
            isScrubbingTabBar = true
            selectionFeedback.prepare()
            tabBarScrubIndex = tabs.firstIndex(where: { $0.id == highlightedTab }) ?? target.index
            if !tabSwipeProgress.isScrubbing {
                let liftAnimation: Animation? = reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.82)
                withAnimation(liftAnimation) { tabSwipeProgress.isScrubbing = true }
            }
        }
        if tabSwipePosition != target.position {
            withAnimation(nil) { tabSwipePosition = target.position }
        }
        if target.index != tabBarScrubIndex {
            tabBarScrubIndex = target.index
            tabBarScrubHapticCount += 1
            selectionFeedback.selectionChanged()
            selectionFeedback.prepare()
        }
    }

    /// Ends a Find My-style tab bar drag, settling the Liquid Glass lens onto
    /// the target slot and committing selection when the target tab changed.
    func endTabBarScrub(
        locationX: CGFloat,
        barWidth: CGFloat,
        isRightToLeft: Bool = false,
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled
    ) {
        guard isScrubbingTabBar else { return }
        let fallbackIndex = tabBarScrubIndex
        let target = Self.tabBarScrubTarget(
            locationX: locationX,
            barWidth: barWidth,
            tabCount: tabs.count,
            isRightToLeft: isRightToLeft,
            reduceMotion: reduceMotion
        )
        let resolvedIndex = target?.index ?? fallbackIndex
        isScrubbingTabBar = false
        tabBarScrubIndex = nil
        let settleAnimation: Animation? = reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.86)
        if tabSwipeProgress.isScrubbing {
            withAnimation(settleAnimation) { tabSwipeProgress.isScrubbing = false }
        }
        if let index = resolvedIndex, tabs.indices.contains(index) {
            let tab = tabs[index]
            withAnimation(settleAnimation) { tabSwipePosition = nil }
            if tab.id != selected {
                tap(tab)
            }
        } else {
            withAnimation(settleAnimation) { tabSwipePosition = nil }
        }
    }

    func cancelTabBarScrub() {
        guard isScrubbingTabBar || tabSwipeProgress.isScrubbing else { return }
        isScrubbingTabBar = false
        tabBarScrubIndex = nil
        withAnimation(nil) {
            tabSwipeProgress.isScrubbing = false
            tabSwipePosition = nil
        }
    }

    /// The animation, or none with Reduce Motion on: the selection jumps to
    /// its tab rather than springing there, as UIKit's own controls do.
    static func motion(_ animation: Animation) -> Animation? {
        UIAccessibility.isReduceMotionEnabled ? nil : animation
    }

    /// The splash again, over a page that is being rebuilt (the web content
    /// process died), rather than the white flash of a reload.
    func showSplash(atMost seconds: Double) {
        withAnimation(nil) { splashVisible = true }
        holdSplash(atMost: seconds)
    }

    private var screenReady = false
    private var screenDrawn = false

    /// A native screen said it is ready (`craft.splash.hide()`). Before its
    /// first frame that would uncover an empty screen, so it waits for it.
    func nativeScreenReady() {
        screenReady = true
        if screenDrawn { hideSplash() }
    }

    /// The first native screen's first frame is on screen. The splash leaves
    /// now, or, for an app that waits for its data, once the screen says so
    /// or the launch has run `seconds`.
    func nativeScreenDrawn(waitsForReady: Bool, atMost seconds: Double) {
        guard !screenDrawn else { return }
        screenDrawn = true
        if !waitsForReady || screenReady { hideSplash() }
        else { holdSplash(atMost: seconds, fromLaunch: true) }
    }

    func hideSplash() {
        splashDeadline?.cancel()
        splashDeadline = nil
        guard splashVisible else { return }
        #if DEBUG
        NSLog("[craft] splash hidden")
        #endif
        withAnimation(Self.motion(.easeOut(duration: 0.28))) { splashVisible = false }
    }

    /// The paint half of "until the page is ready or has painted": tells the
    /// shell once the document's first contentful paint is on screen.
    static let paintScript = """
    (function() {
        try {
            var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.craftChrome;
            if (!handler || typeof PerformanceObserver !== 'function') return;
            var sent = false;
            var send = function() {
                if (sent) return;
                sent = true;
                requestAnimationFrame(function() { requestAnimationFrame(function() { handler.postMessage({type: 'painted'}); }); });
            };
            var observer = new PerformanceObserver(function(list) {
                list.getEntries().forEach(function(entry) {
                    if (entry.name === 'first-contentful-paint') { send(); observer.disconnect(); }
                });
            });
            observer.observe({type: 'paint', buffered: true});
        } catch (e) {}
    })();
    """

    /// A page that loaded and never said it was ready still gets shown.
    func pageFinished() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.hideSplash() }
    }

    func layoutChanged(_ height: CGFloat) {
        let rounded = height.rounded()
        guard rounded != occupied else { return }
        occupied = rounded
        publishLayout()
    }

    /// The bar's height as `--craft-tab-bar-height`, so the page leaves room
    /// for it, and as an event for anything that measures. The compact
    /// actions floating above the bar are `--craft-floating-actions-height`
    /// and `craftFloatingActionsLayout`, apart from the bar's height so a
    /// page that pins something to the bar is not moved by them.
    func publishLayout() {
        let height = tabBarVisible && !keyboardUp ? Int(occupied) : 0
        CraftHybrid.shared.tabBarCovers(CGFloat(height))
        let actions = floatingActionsInPage()
        let frame = actions.frame.map { "{x:\(Int($0.minX)),y:\(Int($0.minY)),width:\(Int($0.width)),height:\(Int($0.height))}" } ?? "null"
        let script = "document.documentElement.style.setProperty('--craft-tab-bar-height','\(height)px');window.dispatchEvent(new CustomEvent('craftTabBarLayout',{detail:{height:\(height)}}));"
            + "document.documentElement.style.setProperty('--craft-floating-actions-height','\(actions.reach)px');window.dispatchEvent(new CustomEvent('craftFloatingActionsLayout',{detail:{height:\(actions.reach),frame:\(frame)}}));"
        DispatchQueue.main.async { [weak self] in self?.webView?.evaluateJavaScript(script, completionHandler: nil) }
    }

    private func emit(_ event: String, _ detail: [String: Any]) {
        CraftWebJS.dispatchEvent(event, detail: detail, in: webView)
    }
}

/// Receives the page's chrome messages. Only from a trusted origin, like the bridge.
final class CraftChromeRelay: NSObject, WKScriptMessageHandler {
    private let trusts: (WKSecurityOrigin) -> Bool

    init(trusts: @escaping (WKSecurityOrigin) -> Bool) {
        self.trusts = trusts
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, trusts(message.frameInfo.securityOrigin),
              let body = message.body as? [String: Any] else { return }
        DispatchQueue.main.async { CraftChrome.shared.handle(body) }
    }
}

/// The floating tab bar: Liquid Glass on iOS 26 and later, a material capsule before.
struct CraftTabBarView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // ScaledMetric reads the environment of its owning view. Put the
        // metrics in a child so this compact-chrome cap reaches them too.
        CraftTabBarContent(viewerTextSize: dynamicTypeSize)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

private struct CraftTabBarContent: View {
    let viewerTextSize: DynamicTypeSize
    @ObservedObject private var chrome = CraftChrome.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.scenePhase) private var scenePhase
    @State private var itemsWidth: CGFloat = 0
    @State private var scrubActive = false
    @State private var appTintColor: Color? = CraftTintColorController.color().map { Color($0) }
    // Dynamic Type, relative to the styles UIKit's own bar uses. The bar is
    // capped at the largest standard size (below), as UITabBar is; past that
    // a long press shows the large content viewer instead.
    @ScaledMetric(relativeTo: .title3) private var iconSize: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var badgeSize: CGFloat = 10

    private func accessoryLabel(_ accessory: CraftChrome.Tab) -> some View {
        surface {
            Image(systemName: accessory.symbol)
                .font(.system(size: iconSize))
                .foregroundStyle(chrome.accessorySelected(accessory) ? selectedColor : Color.primary)
                .frame(width: 62, height: 62)
                .background {
                    if chrome.accessorySelected(accessory) {
                        Circle().fill(selectedColor.opacity(0.14)).padding(4)
                    }
                }
        }
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if let badge = accessory.badge {
                    Text(badge)
                        .font(.system(size: badgeSize, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(Color.red))
                }
            }
    }
    var body: some View {
        Group {
        if !chrome.tabs.isEmpty {
            HStack(spacing: 8) {
                bar
                if let primary = chrome.tabAccessory {
                    // Beside the bar the primary action stands alone, as in the native shell.
                    ForEach(primary.accessoryLayout == "beside" ? [primary] : primary.companions + [primary]) { accessory in
                        let accessoryTraits = CraftChrome.accessoryAccessibilityTraits(selected: chrome.accessorySelected(accessory))
                        Group {
                            if accessory.menu.isEmpty {
                                Button { CraftHybrid.shared.open(accessory.id, presentation: accessory.presentation) } label: { accessoryLabel(accessory) }
                            } else {
                                Menu {
                                    ForEach(accessory.menu) { choice in
                                        Button { CraftHybrid.shared.open(choice.id, presentation: choice.presentation) } label: {
                                            Label {
                                                Text(choice.title)
                                                if let badge = choice.badge { Text(badge) }
                                            } icon: { Image(systemName: choice.symbol) }
                                        }
                                        .accessibilityLabel(choice.accessibilityLabel ?? choice.title)
                                    }
                                } label: { accessoryLabel(accessory) }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityShowsLargeContentViewer {
                            Image(systemName: accessory.symbol)
                            Text(accessory.accessibilityLabel ?? accessory.title)
                        }
                        // Keep accessibility intent for the viewer; displayed
                        // sizes come from the bounded metrics owned above.
                        .environment(\.dynamicTypeSize, viewerTextSize)
                        .accessibilityLabel(accessory.accessibilityLabel ?? accessory.title)
                        .accessibilityValue(accessory.spokenValue ?? "")
                        .accessibilityIdentifier("craft-tab-accessory")
                        .accessibilityAddTraits(accessoryTraits.add)
                        .accessibilityRemoveTraits(accessoryTraits.remove)
                    }
                }
            }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
                .background(GeometryReader { proxy in
                    Color.clear
                        .onAppear { report(proxy) }
                        .onChange(of: proxy.frame(in: .global)) { _ in report(proxy) }
                })
                // Keep the view mounted: a disappearing conditional inside a
                // child does not reliably animate in the UIKit navigation transaction.
                .offset(y: chrome.tabBarVisible || reduceMotion ? 0 : 120)
                .opacity(chrome.tabBarVisible ? 1 : 0)
                .allowsHitTesting(chrome.tabBarVisible)
                .accessibilityHidden(!chrome.tabBarVisible)
                .animation(.easeInOut(duration: reduceMotion ? 0.12 : 0.24), value: chrome.tabBarVisible)
                .ignoresSafeArea(.keyboard)
        }
        }
        .onReceive(NotificationCenter.default.publisher(for: .craftTintColorChanged)) { _ in
            appTintColor = CraftTintColorController.color().map { Color($0) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .craftColorSchemeChanged)) { _ in
            appTintColor = CraftTintColorController.color().map { Color($0) }
        }
    }

    private func report(_ proxy: GeometryProxy) {
        let screen = UIScreen.main.bounds.height
        chrome.layoutChanged(max(0, screen - proxy.frame(in: .global).minY))
    }

    private var bar: some View {
        surface { items.padding(4) }
    }

    /// Both the tab capsule and its circular accessory use the same material,
    /// outline and shadow. A square capsule forms the accessory's circle.
    @ViewBuilder private func surface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer {
                content()
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
        } else {
            content()
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 18, y: 6)
        }
#else
        content()
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.12), radius: 18, y: 6)
#endif
    }

    private var items: some View {
        HStack(spacing: 0) {
            ForEach(chrome.tabs) { tab in
                let isSelected = tab.id == chrome.highlightedTab
                let tabTraits = CraftChrome.tabAccessibilityTraits(selected: isSelected)
                Button { chrome.tap(tab) } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            if let image = tab.image, let url = URL(string: image) {
                                CraftTabPicture(url: url, placeholder: symbol(tab.symbol, selected: isSelected))
                                .frame(width: iconSize + 4, height: iconSize + 4)
                                .clipShape(Circle())
                                .frame(height: iconSize + 6)
                            } else if let text = tab.iconText {
                                Text(text)
                                    .font(.system(size: iconSize, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.red)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(height: iconSize + 6)
                            } else {
                                tabSymbol(tab, selected: isSelected)
                            }
                            if let badge = tab.badge {
                                Text(badge)
                                    .font(.system(size: badgeSize, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4)
                                    .frame(minWidth: 16, minHeight: 16)
                                    .background(Capsule().fill(Color.red))
                                    .offset(x: 10, y: -4)
                            }
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: labelSize, weight: isSelected ? .semibold : .medium))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? selectedColor : Color.primary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .contentShape(CraftTabSelectionShape(cornerRadius: chrome.tabSelectionCornerRadius))
                }
                .buttonStyle(.plain)
                .accessibilityShowsLargeContentViewer {
                    Image(systemName: symbol(tab.symbol, selected: isSelected))
                    Text(tab.displayTitle)
                }
                .environment(\.dynamicTypeSize, viewerTextSize)
                .accessibilityIdentifier("craft-tab-\(tab.id)")
                .accessibilityLabel(tab.accessibilityLabel ?? tab.badge.map { "\(tab.displayTitle), \($0)" } ?? tab.displayTitle)
                .accessibilityAddTraits(tabTraits.add)
                .accessibilityRemoveTraits(tabTraits.remove)
            }
        }
        .background {
            CraftTabSelectionIndicator(
                selected: chrome.tabs.firstIndex(where: { $0.id == chrome.highlightedTab }),
                count: chrome.tabs.count,
                cornerRadius: chrome.tabSelectionCornerRadius
            )
        }
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { itemsWidth = proxy.size.width }
                .onChange(of: proxy.size.width) { itemsWidth = $0 }
        })
        .highPriorityGesture(tabBarScrubGesture)
        .onChange(of: chrome.tabBarVisible) { visible in
            if !visible {
                scrubActive = false
                chrome.cancelTabBarScrub()
            }
        }
    }

    private var tabBarScrubGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .local)
            .onChanged { value in
                guard chrome.tabs.count > 1, itemsWidth > 0 else { return }
                if !scrubActive {
                    // Require a horizontal drag so vertical lift-off cancels cleanly.
                    guard abs(value.translation.width) >= abs(value.translation.height) else { return }
                    scrubActive = true
                }
                chrome.updateTabBarScrub(
                    locationX: value.location.x,
                    barWidth: itemsWidth,
                    isRightToLeft: layoutDirection == .rightToLeft,
                    reduceMotion: reduceMotion
                )
            }
            .onEnded { value in
                guard scrubActive else { return }
                scrubActive = false
                chrome.endTabBarScrub(
                    locationX: value.location.x,
                    barWidth: itemsWidth,
                    isRightToLeft: layoutDirection == .rightToLeft,
                    reduceMotion: reduceMotion
                )
            }
    }

    private var selectedColor: Color {
        chrome.tint.map { Color($0) } ?? appTintColor ?? Color.primary
    }

    /// Live styling belongs to the icon, leaving selection and the caption clear.
    @ViewBuilder private func tabSymbol(_ tab: CraftChrome.Tab, selected: Bool) -> some View {
        let appearance = tab.iconAppearance(selected: selected, motionAllowed: !reduceMotion && scenePhase == .active && chrome.tabBarVisible)
        let color = appearance.tint.flatMap { UIColor(hex: $0) }.map { Color($0) } ?? (selected ? selectedColor : Color.primary)
        let name = selected && tab.selectedSymbol != nil ? appearance.symbol : symbol(appearance.symbol, selected: selected)
        let icon = Image(systemName: name)
            .font(.system(size: iconSize, weight: selected ? .semibold : .regular))
            .foregroundStyle(color)
            .frame(height: iconSize + 6)
        if #available(iOS 17.0, *) {
            icon.symbolEffect(.pulse, options: .repeating, isActive: appearance.pulse)
        } else {
            icon
        }
    }

    /// The filled variant for the current tab, when the symbol has one.
    private func symbol(_ name: String, selected: Bool) -> String {
        guard selected, !name.hasSuffix(".fill"), Self.hasFilledSymbol(name) else { return name }
        return "\(name).fill"
    }

    /// Whether `<name>.fill` exists, asked of the symbol catalog once per
    /// name: the bar's body runs again for every selection change and asked
    /// it for every tab each time.
    private static var filledSymbols: [String: Bool] = [:]
    private static func hasFilledSymbol(_ name: String) -> Bool {
        if let known = filledSymbols[name] { return known }
        let exists = UIImage(systemName: "\(name).fill") != nil
        filledSymbols[name] = exists
        return exists
    }
}

/// Bounded, redirect-safe image loader for tab bar pictures (shared by
/// `CraftTabPicture` and `CraftHybrid.swift` system tab images).
final class CraftTabPictureSessionDelegate: NSObject, URLSessionDataDelegate {
    static let maxBytes = 2 * 1024 * 1024
    static let maxRedirects = 5
    static let shared = CraftTabPictureSessionDelegate()

    private static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 15
        return URLSession(configuration: config, delegate: shared, delegateQueue: nil)
    }()

    private final class TaskState {
        let maxBytes: Int
        var buffer = Data()
        var response: URLResponse?
        var tooLarge = false
        var redirectBlocked = false
        let completion: (Data?, URLResponse?, Error?, Bool, Bool) -> Void

        init(maxBytes: Int, completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool) -> Void) {
            self.maxBytes = maxBytes
            self.completion = completion
        }
    }

    private final class TaskBox: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDataTask?
        private var cancelled = false

        func set(_ task: URLSessionDataTask?) {
            lock.lock()
            let shouldCancel = cancelled
            self.task = task
            lock.unlock()
            if shouldCancel { task?.cancel() }
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let current = task
            lock.unlock()
            current?.cancel()
        }
    }

    private let lock = NSLock()
    private var states = [Int: TaskState]()
    private var redirectCounts = [Int: Int]()

    static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
        guard let a, let b,
              let schemeA = a.scheme?.lowercased(), let schemeB = b.scheme?.lowercased(),
              let hostA = a.host?.lowercased(), let hostB = b.host?.lowercased() else { return false }
        let portA = a.port ?? (schemeA == "https" ? 443 : 80)
        let portB = b.port ?? (schemeB == "https" ? 443 : 80)
        return schemeA == schemeB && hostA == hostB && portA == portB
    }

    func register(
        task: URLSessionDataTask,
        maxBytes: Int = maxBytes,
        completion: @escaping (Data?, URLResponse?, Error?, Bool, Bool) -> Void
    ) {
        lock.lock()
        states[task.taskIdentifier] = TaskState(maxBytes: maxBytes, completion: completion)
        lock.unlock()
    }

    @discardableResult
    static func fetch(_ url: URL, done: @escaping (Data?) -> Void) -> URLSessionDataTask? {
        guard let scheme = url.scheme?.lowercased(), (scheme == "https" || scheme == "http"),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else {
            done(nil)
            return nil
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "GET"
        let task = sharedSession.dataTask(with: request)
        shared.register(task: task, maxBytes: maxBytes) { data, response, error, tooLarge, redirectBlocked in
            guard error == nil, !tooLarge, !redirectBlocked,
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let data, data.count <= maxBytes else {
                done(nil)
                return
            }
            done(data)
        }
        task.resume()
        return task
    }

    static func fetch(_ url: URL) async -> Data? {
        let box = TaskBox()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let task = fetch(url) { data in
                    continuation.resume(returning: data)
                }
                box.set(task)
            }
        } onCancel: {
            box.cancel()
        }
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
        lock.unlock()

        if count > Self.maxRedirects {
            state?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }
        guard let targetURL = request.url,
              let targetScheme = targetURL.scheme?.lowercased(),
              (targetScheme == "http" || targetScheme == "https"),
              targetURL.host?.isEmpty == false,
              targetURL.user == nil, targetURL.password == nil else {
            state?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }
        let sourceURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
        if sourceURL?.scheme?.lowercased() == "https", targetScheme == "http" {
            state?.redirectBlocked = true
            task.cancel()
            completionHandler(nil)
            return
        }
        var forwarded = request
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

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let state = states.removeValue(forKey: task.taskIdentifier)
        redirectCounts.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        guard let state else { return }
        state.completion(state.buffer, state.response ?? task.response, error, state.tooLarge, state.redirectBlocked)
    }
}

/// A tab's picture (HQ's Me: the account's photo). It is kept once loaded,
/// so a tab item drawn again (its screen mounting, the bar coming back) shows
/// it at once: AsyncImage keeps nothing, so the photo went back to the
/// person symbol, loaded again and arrived inside whatever animation was
/// running, sliding in from the side on the first visit to Me.
private struct CraftTabPicture: View {
    let url: URL
    let placeholder: String
    @State private var image: UIImage?

    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 16
        return cache
    }()

    var body: some View {
        Group {
            if let shown = image ?? Self.cache.object(forKey: url as NSURL) {
                Image(uiImage: shown).resizable().scaledToFill()
            } else {
                Image(systemName: placeholder)
            }
        }
        // A picture arriving never animates, whatever transaction it lands in.
        .transaction { $0.animation = nil }
        .task(id: url) {
            if let cached = Self.cache.object(forKey: url as NSURL) {
                image = cached
                return
            }
            guard let data = await CraftTabPictureSessionDelegate.fetch(url),
                  let loaded = UIImage(data: data) else { return }
            Self.cache.setObject(loaded, forKey: url as NSURL)
            image = loaded
        }
    }
}

private struct CraftTabSelectionShape: Shape {
    let cornerRadius: CGFloat?

    func path(in rect: CGRect) -> Path {
        if let cornerRadius {
            return RoundedRectangle(
                cornerRadius: min(cornerRadius, min(rect.width, rect.height) / 2),
                style: .continuous
            ).path(in: rect)
        }
        return Capsule().path(in: rect)
    }
}

private struct CraftTabSelectionIndicator: View {
    @ObservedObject private var chrome = CraftChrome.shared
    @ObservedObject private var progress = CraftChrome.shared.tabSwipeProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let selected: Int?
    let count: Int
    let cornerRadius: CGFloat?

    var body: some View {
        GeometryReader { geometry in
            if let position = progress.position ?? selected.map({ CGFloat($0) }) {
                let width = geometry.size.width / CGFloat(max(1, count))
                let lifted = progress.isScrubbing && !reduceMotion
                lens(width: width, height: geometry.size.height, lifted: lifted)
                    .scaleEffect(x: lifted ? 1.06 : 1, y: lifted ? 1.08 : 1)
                    .offset(x: position * width)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func lens(width: CGFloat, height: CGFloat, lifted: Bool) -> some View {
        let baseFill = chrome.tabSelectionColor.map { Color($0) } ?? Color.primary.opacity(lifted ? 0.14 : 0.09)
        let shape = CraftTabSelectionShape(cornerRadius: cornerRadius)
#if compiler(>=6.2)
        if #available(iOS 26.0, *), lifted {
            shape
                .fill(baseFill)
                .frame(width: width, height: height)
                .glassEffect(.regular.interactive(), in: shape)
        } else {
            shape
                .frame(width: width, height: height)
                .foregroundStyle(baseFill)
        }
#else
        shape
            .frame(width: width, height: height)
            .foregroundStyle(baseFill)
#endif
    }
}

/// Continue the system launch artwork while the first screen renders underneath.
/// The intro belongs to the process. A slow page or WebKit recovery can still
/// keep the same static splash up independently, without replaying the pulse.
@MainActor
struct CraftSplashView: View {
    private static var hasPresented = false
    @ObservedObject private var chrome = CraftChrome.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var intro = !Self.hasPresented
    /// The name has folded away: from here on the splash is the mark alone.
    @State private var folded = false
    let background: UIColor
    let observesPage: Bool
    var lockupLayout: CraftSplashLockup? = nil

    var body: some View {
        let logo = UIImage(named: "LaunchLogo")
        // A folding launch: the launch screen showed the full logo, so the
        // splash starts from it and folds it down to the mark.
        let lockup = lockupLayout == nil || logo == nil ? nil : UIImage(named: "LaunchLockup")
        ZStack {
            if (intro && !reduceMotion && logo != nil) || (observesPage && chrome.splashVisible) {
                ZStack {
                    Color(UIColor(named: "LaunchBackground") ?? background)
                    if let logo {
                        if intro && phase == .active && !reduceMotion {
                            if let lockup, let lockupLayout {
                                CraftLaunchFold(lockup: lockup, mark: logo, layout: lockupLayout) {
                                    folded = true
                                    withAnimation(CraftChrome.motion(.easeOut(duration: 0.39))) { intro = false }
                                }
                                .transition(.identity)
                            } else {
                                CraftLaunchMark(logo: logo) {
                                    withAnimation(CraftChrome.motion(.easeOut(duration: 0.24))) { intro = false }
                                }
                                .transition(.identity)
                            }
                        } else {
                            Image(uiImage: lockup != nil && !folded ? lockup! : logo).transition(.identity)
                        }
                    }
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                // A folded launch leaves on its mark, which grows as it fades.
                .transition(UIAccessibility.isReduceMotionEnabled ? .opacity
                    : lockup != nil ? .opacity.combined(with: .scale(scale: 1.6))
                    : .opacity.combined(with: .scale(scale: 1.03)))
            }
        }
        .onAppear {
            if Self.hasPresented || reduceMotion || logo == nil { intro = false }
            Self.hasPresented = true
        }
        .onChange(of: phase) { if $0 == .background { intro = false } }
        .onChange(of: reduceMotion) { if $0 { intro = false } }
    }
}

/// The full logo folding to its mark: it holds as the launch screen left it,
/// then the name slides in under the mark while the mark moves to the middle,
/// and the mark holds alone a moment. Every step is committed to the render
/// server at once, so it plays on time while the main thread still mounts the
/// first screen (a timer there could elapse before a frame paints).
private struct CraftLaunchFold: UIViewRepresentable {
    let lockup: UIImage
    let mark: UIImage
    let layout: CraftSplashLockup
    let finished: () -> Void

    func makeUIView(context: Context) -> CraftLaunchFoldView {
        CraftLaunchFoldView(lockup: lockup, mark: mark, layout: layout, finished: finished)
    }

    func updateUIView(_ view: CraftLaunchFoldView, context: Context) {}
}

final class CraftLaunchFoldView: UIView {
    static let hold: CFTimeInterval = 0.55
    static let fold: CFTimeInterval = 0.66
    static let rest: CFTimeInterval = 0.25

    private let stage = UIView()
    private let nameClip = UIView()
    private let name: UIImageView
    private let markView: UIImageView
    private let layout: CraftSplashLockup
    private let finished: () -> Void
    private var started = false

    init(lockup: UIImage, mark: UIImage, layout: CraftSplashLockup, finished: @escaping () -> Void) {
        name = UIImageView(image: lockup)
        markView = UIImageView(image: mark)
        self.layout = layout
        self.finished = finished
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        nameClip.clipsToBounds = true
        nameClip.addSubview(name)
        stage.addSubview(nameClip)
        stage.addSubview(markView)
        addSubview(stage)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !started, bounds.width > 0, bounds.height > 0, let full = name.image else { return }
        started = true
        let size = full.size
        let markSize = markView.image?.size ?? .zero
        // Where the launch screen drew the full logo: the middle of the screen.
        stage.frame = CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
        let markX = CGFloat(layout.markX ?? 0)
        let markY = CGFloat(layout.markY ?? Double((size.height - markSize.height) / 2))
        let nameStart = CGFloat(layout.nameStart ?? Double(markX + markSize.width))
        markView.frame = CGRect(origin: CGPoint(x: markX, y: markY), size: markSize)
        // The name shows only right of the mark, and the edge travels with the
        // mark, so the letters pass in under it rather than through it.
        let edge = min(markX + markSize.width, nameStart)
        let travel = size.width / 2 - (markX + markSize.width / 2)
        let drift = max(0, size.width - edge - travel) + 6
        nameClip.frame = CGRect(x: edge, y: 0, width: size.width - edge + abs(travel) + drift, height: size.height)
        name.frame = CGRect(x: -edge, y: 0, width: size.width, height: size.height)

        let begin = CACurrentMediaTime() + Self.hold
        let curve = CAMediaTimingFunction(controlPoints: 0.65, 0, 0.35, 1)
        func slide(_ layer: CALayer, by dx: CGFloat) -> CABasicAnimation {
            let from = layer.position
            layer.position = CGPoint(x: from.x + dx, y: from.y)
            let move = CABasicAnimation(keyPath: "position.x")
            move.fromValue = from.x
            move.toValue = from.x + dx
            move.beginTime = begin
            move.duration = Self.fold
            move.timingFunction = curve
            move.fillMode = .backwards
            return move
        }
        CATransaction.begin()
        CATransaction.setCompletionBlock { [finished] in finished() }
        markView.layer.add(slide(markView.layer, by: travel), forKey: "craft.launch.mark")
        nameClip.layer.add(slide(nameClip.layer, by: travel), forKey: "craft.launch.edge")
        name.layer.add(slide(name.layer, by: -(travel + drift)), forKey: "craft.launch.name")
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.3, 0.9]
        fade.beginTime = begin
        fade.duration = Self.fold
        fade.fillMode = .backwards
        name.layer.opacity = 0
        name.layer.add(fade, forKey: "craft.launch.fade")
        // The mark alone, a moment, before the splash may leave.
        let rest = CABasicAnimation(keyPath: "opacity")
        rest.fromValue = 1
        rest.toValue = 1
        rest.beginTime = begin + Self.fold
        rest.duration = Self.rest
        markView.layer.add(rest, forKey: "craft.launch.rest")
        CATransaction.commit()
    }
}

/// Commit one animation to the render server. The main thread may still be
/// mounting native content, so a timer can elapse before a single frame paints.
private struct CraftLaunchMark: UIViewRepresentable {
    let logo: UIImage
    let finished: () -> Void

    func makeUIView(context: Context) -> UIImageView {
        let mark = UIImageView(image: logo)
        mark.contentMode = .center
        let pulse = CAKeyframeAnimation(keyPath: "transform.scale")
        pulse.values = [1, 0.91, 1.035, 1]
        pulse.keyTimes = [0, 0.38, 0.78, 1]
        pulse.timingFunctions = [.easeInEaseOut, .easeOut, .easeInEaseOut].map { CAMediaTimingFunction(name: $0) }
        pulse.duration = 0.36
        CATransaction.begin()
        CATransaction.setCompletionBlock(finished)
        mark.layer.add(pulse, forKey: "craft.launch")
        CATransaction.commit()
        return mark
    }

    func updateUIView(_ mark: UIImageView, context: Context) {
        mark.image = logo
    }
}

// MARK: - Deep Link Manager
/// Launch intent settles when UIKit delivers its URL or completes activation,
/// independently of when a page or native screen registers its listeners.
final class CraftInitialLinkState {
    private(set) var url: URL?
    private(set) var settled = false
    private var readers: [(URL?) -> Void] = []

    func receive(_ url: URL) {
        guard !settled else { return }
        self.url = url
        settle()
    }

    func settle() {
        guard !settled else { return }
        settled = true
        let waiting = readers
        readers.removeAll()
        for reader in waiting { reader(url) }
    }

    func resolve(_ completion: @escaping (URL?) -> Void) {
        if settled { completion(url) }
        else { readers.append(completion) }
    }
}

class DeepLinkManager {
    static let shared = DeepLinkManager()

    private let launch = CraftInitialLinkState()
    private var initialURL: URL? { launch.url }
    private var activationObservers: [NSObjectProtocol] = []
    // Every link that arrived while no page could receive it, in order. This
    // was a single slot, so a second link before the bridge was ready replaced
    // the first; on a cold start, that could be the link that launched the app.
    private var pendingURLs: [(url: URL, initial: Bool)] = []
    private var replayingNativeLinks = false
    private weak var webView: WKWebView?
    private var isReady = false
    // Startup classification is independent of listener readiness. The same
    // URL opened again later is a warm link, even if it matches the launch URL.
    private var initialURLDispatched = false
    private var nativeListeners: [UUID: (canReceive: () -> Bool, receive: (URL, Bool) -> Void)] = [:]

    private init() {
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification] {
            activationObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.launch.settle()
            })
        }
        if UIApplication.shared.applicationState == .active { launch.settle() }
    }

    func setWebView(_ webView: WKWebView) {
        self.webView = webView
    }

    // A navigation started, so the page that would have received a link is
    // going away. Without this a link arriving during a reload was dispatched
    // into the page being torn down and lost.
    func setLoading() {
        isReady = false
    }

    func setReady() {
        isReady = true
        let urls = pendingURLs
        pendingURLs.removeAll()
        for link in urls {
            dispatchDeepLink(link.url, initial: link.initial)
        }
    }

    func captureLaunchURL(_ url: URL) {
        if !launch.settled { CraftHybrid.shared.prepareInitialDeepLink(url) }
        launch.receive(url)
    }

    func handleURL(_ url: URL) {
        if !launch.settled { CraftHybrid.shared.prepareInitialDeepLink(url) }
        launch.receive(url)
        let initial = !initialURLDispatched && url == initialURL
        if initial { initialURLDispatched = true }

        // A hybrid app opens a native path's screen itself, and tells the
        // native screens that listen; every other link is the page's. An
        // all-native app has no page: its native screens hear every link.
        if CraftHybrid.shared.isEnabled {
            if CraftHybrid.shared.handleDeepLink(url, initial: initial) {
                dispatchNative(url, initial: initial)
            } else if !CraftHybrid.shared.hasWeb {
                enqueueNative(url, initial: initial)
            } else if isReady && webView != nil {
                dispatchDeepLink(url, initial: initial)
            } else {
                pendingURLs.append((url, initial))
            }
            return
        }

        if !nativeListeners.isEmpty {
            enqueueNative(url, initial: initial)
        } else if isReady && webView != nil {
            dispatchDeepLink(url, initial: initial)
        } else {
            pendingURLs.append((url, initial))
        }
    }

    func getInitialURL() -> URL? {
        return initialURL
    }

    /// A foreground scene can draw before SwiftUI delivers its launch activity.
    /// A headless background launch has no scene or foreground URL to await.
    func resolveInitialURL(_ completion: @escaping (URL?) -> Void) {
        let application = UIApplication.shared
        if application.applicationState == .active ||
            (application.applicationState == .background && application.connectedScenes.isEmpty) {
            launch.settle()
        }
        launch.resolve(completion)
    }

    @discardableResult
    func addNativeListener(canReceive: @escaping () -> Bool = { true }, _ listener: @escaping (URL, Bool) -> Void) -> UUID {
        let token = UUID()
        nativeListeners[token] = (canReceive, listener)
        // In a hybrid app the page is the one waiting for the links that
        // arrived early; a native screen hears only native ones, as they come.
        // An all-native app has no page, so its first screen hears them.
        if CraftHybrid.shared.isEnabled && CraftHybrid.shared.hasWeb { return token }
        replayNativeLinks()
        return token
    }

    func removeNativeListener(_ token: UUID) {
        nativeListeners.removeValue(forKey: token)
    }

    private func enqueueNative(_ url: URL, initial: Bool) {
        pendingURLs.append((url, initial))
        replayNativeLinks()
    }

    /// Registration can happen while a controller is being prewarmed. Keep
    /// links until a screen is visible, including across a tab switch.
    func replayNativeLinks() {
        guard !(CraftHybrid.shared.isEnabled && CraftHybrid.shared.hasWeb), !replayingNativeLinks else { return }
        replayingNativeLinks = true
        defer { replayingNativeLinks = false }
        while let link = pendingURLs.first {
            let receivers = nativeListeners.values.filter { $0.canReceive() }
            guard !receivers.isEmpty else { return }
            pendingURLs.removeFirst()
            for receiver in receivers { receiver.receive(link.url, link.initial) }
        }
    }

    private func dispatchNative(_ url: URL, initial: Bool) {
        // The hybrid shell already opened this route; notify visible screens
        // without queuing a second navigation for its future destination.
        let receivers = nativeListeners.values.filter { $0.canReceive() }
        for receiver in receivers { receiver.receive(url, initial) }
    }

    /// Describe a link once for both the page bridge and native screens.
    ///
    /// A link is whatever its sender wrote, and may name a parameter twice.
    /// Built with unique keys this trapped, and the page bridge used to keep
    /// the last value while native screens kept the first. Both keep the first
    /// value, always include `queryParams`, and keep `query` percent-encoded.
    static func describe(_ url: URL) -> [String: Any] {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return [
            "url": url.absoluteString,
            "scheme": url.scheme ?? "",
            "host": url.host ?? "",
            "path": url.path,
            "query": url.query ?? "",
            "queryParams": Dictionary((components?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first }),
        ]
    }

    private func dispatchDeepLink(_ url: URL, initial: Bool) {
        guard let webView = webView else { return }

        var params = DeepLinkManager.describe(url)
        // Lets the page tell the launch link apart from later ones, so a
        // page that reads getInitialURL is not also handed it again.
        params["initial"] = initial

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: params)
            let jsonStr = String(data: jsonData, encoding: .utf8) ?? "{}"
            let script = "window.dispatchEvent(new CustomEvent('craftDeepLink', {detail: \(jsonStr)}));"
            DispatchQueue.main.async {
                webView.evaluateJavaScript(script, completionHandler: nil)
            }
        } catch {
            print("Deep link JSON error: \(error)")
        }
    }
}

// MARK: - App State
class AppState: ObservableObject {
    @Published var config: CraftConfig
    @Published private(set) var appearanceScheme: ColorScheme?
    @Published private(set) var tintColor: Color?
    private var appearanceObserver: NSObjectProtocol?
    private var tintObserver: NSObjectProtocol?

    init() {
        if let configURL = Bundle.main.url(forResource: "craft.config", withExtension: "json"),
           let data = try? Data(contentsOf: configURL) {
            self.config = CraftConfig.load(from: data)
        } else {
            self.config = CraftConfig()
        }
        self.appearanceScheme = CraftInterfaceStyleController.colorScheme(for: config)
        self.tintColor = CraftTintColorController.swiftUIColor(for: config)
        appearanceObserver = NotificationCenter.default.addObserver(
            forName: .craftColorSchemeChanged,
            object: nil,
            queue: .main,
        ) { [weak self] _ in
            guard let self else { return }
            self.appearanceScheme = CraftInterfaceStyleController.colorScheme(for: self.config)
            self.tintColor = CraftTintColorController.swiftUIColor(for: self.config)
        }
        tintObserver = NotificationCenter.default.addObserver(
            forName: .craftTintColorChanged,
            object: nil,
            queue: .main,
        ) { [weak self] _ in
            guard let self else { return }
            self.tintColor = CraftTintColorController.swiftUIColor(for: self.config)
        }
        // Before the first frame: the hybrid start screen, and the tab bar
        // from the config, are decided here, if the app delegate has not
        // already (it does at launch; the first call decides).
        CraftHybrid.shared.configure(config)
    }

    deinit {
        if let appearanceObserver {
            NotificationCenter.default.removeObserver(appearanceObserver)
        }
        if let tintObserver {
            NotificationCenter.default.removeObserver(tintObserver)
        }
    }
}

extension CraftConfig {
    /// craft.config.json from the app bundle, for code that runs before the
    /// app's state exists (the app delegate at launch).
    static func bundled() -> CraftConfig {
        guard let url = Bundle.main.url(forResource: "craft.config", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return CraftConfig() }
        return CraftConfig.load(from: data)
    }

    /// The bundled config laid over the defaults, key by key.
    ///
    /// Decoded whole, one missing or mistyped key failed the entire file and
    /// the app ran on `CraftConfig()` — every capability off, silently: the
    /// network bridge refused, the page read that as offline, and nothing said
    /// why. A key the file leaves out now keeps its default, and a file that
    /// still cannot be read says so in the log.
    static func load(from data: Data) -> CraftConfig {
        let defaults = (try? JSONEncoder().encode(CraftConfig()))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        guard let given = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            NSLog("[craft] craft.config.json is not a JSON object; running on defaults")
            return CraftConfig()
        }
        let merged = defaults.merging(given.filter { !($0.value is NSNull) }) { _, bundled in bundled }
        do {
            return try JSONDecoder().decode(CraftConfig.self, from: JSONSerialization.data(withJSONObject: merged))
        } catch {
            NSLog("[craft] craft.config.json could not be read, running on defaults: %@", String(describing: error))
            return CraftConfig()
        }
    }
}

// MARK: - Configuration
/// Where a folding launch's mark and name sit in its full logo, in points.
struct CraftSplashLockup: Codable {
    var markX: Double? = nil
    var markY: Double? = nil
    var nameStart: Double? = nil
}

struct CraftConfiguredShortcut: Codable {
    var id: String
    var title: String
    var subtitle: String?
    var symbol: String
    var url: String
    var phrases: [String]
}

struct CraftNotificationCategory: Codable {
    struct Action: Codable {
        struct TextInput: Codable {
            var buttonTitle: String
            var placeholder: String?
        }
        var id: String
        var title: String
        var destructive: Bool?
        var foreground: Bool?
        var authenticationRequired: Bool?
        var textInput: TextInput?

        func native() -> UNNotificationAction {
            var options: UNNotificationActionOptions = []
            if destructive == true { options.insert(.destructive) }
            if foreground == true { options.insert(.foreground) }
            if authenticationRequired == true { options.insert(.authenticationRequired) }
            if let textInput {
                return UNTextInputNotificationAction(identifier: id, title: title, options: options,
                    textInputButtonTitle: textInput.buttonTitle, textInputPlaceholder: textInput.placeholder ?? "")
            }
            return UNNotificationAction(identifier: id, title: title, options: options)
        }
    }
    var id: String
    var actions: [Action]

    static func registered(_ categories: [Self]) -> Set<UNNotificationCategory> {
        Set(categories.map { UNNotificationCategory(identifier: $0.id, actions: $0.actions.map { $0.native() }, intentIdentifiers: [], options: []) })
    }

    static func apply(_ value: [String: Any], to content: UNMutableNotificationContent) throws {
        for key in ["categoryId", "threadIdentifier"] {
            if let raw = value[key], !(raw is String) {
                throw NSError(domain: "CraftNotification", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(key) must be a string"])
            }
        }
        content.sound = value["silent"] as? Bool == true ? nil : .default
        content.categoryIdentifier = value["categoryId"] as? String ?? ""
        content.threadIdentifier = value["threadIdentifier"] as? String ?? ""
        if let raw = value["interruptionLevel"] {
            switch raw as? String {
            case "passive": content.interruptionLevel = .passive
            case "active": content.interruptionLevel = .active
            case "timeSensitive": content.interruptionLevel = .timeSensitive
            default: throw NSError(domain: "CraftNotification", code: 1, userInfo: [NSLocalizedDescriptionKey: "interruptionLevel must be passive, active or timeSensitive"])
            }
        }
    }
}

struct CraftConfig: Codable {
    var notificationCategories: [CraftNotificationCategory]? = nil
    var appShortcuts: [CraftConfiguredShortcut]? = nil
    var appName: String = "Craft App"
    var bundleId: String = "com.craft.app"
    /// Opt-in UIKit + JavaScriptCore screen; existing apps keep WKWebView.
    var renderer: String = "web"
    var darkMode: Bool = true
    /// "light", "dark" or "system". Absent in configs older than the field,
    /// which keep what `darkMode` pinned.
    var appearance: String? = nil
    var backgroundColor: String = "#1a1a2e"
    /// Default native control and selected-tab tint, independent of page chrome.
    var tintColor: String? = nil
    /// Default native control and selected-tab tint while in Dark Mode; `tintColor` if unset (#698).
    var tintColorDark: String? = nil
    /// CSS font stacks for the app's own chrome (navigation titles, tab and
    /// bar button labels): the first family packaged with the app wins, and a
    /// generic one (`system-ui`, `sans-serif`) keeps the system face.
    var fontFamily: String? = nil
    /// Navigation titles; `fontFamily` when unset.
    var headingFontFamily: String? = nil
    /// The background while the phone is in Dark Mode; the light one if unset.
    var backgroundColorDark: String? = nil
    /// Edge-swipe back and forward through the page's history.
    var swipeNavigation: Bool? = nil
    /// Refuse to load anything but the Info.plist's WKAppBoundDomains.
    var limitNavigationsToAppBoundDomains: Bool? = nil
    var enableSpeechRecognition: Bool = false
    var enableHaptics: Bool = false
    var enableShare: Bool = false
    var enableCamera: Bool = false
    var enableBiometric: Bool = false
    var enablePushNotifications: Bool = false
    var enableSecureStorage: Bool = false
    var enableGeolocation: Bool = false
    var enableClipboard: Bool = false
    var enableContacts: Bool = false
    var enableCalendar: Bool = false
    var enableLocalNotifications: Bool = false
    var enableInAppPurchase: Bool = false
    var enableKeepAwake: Bool = false
    var enableOrientationLock: Bool = false
    var enableDeepLinks: Bool = false
    var enableQRScanner: Bool = false
    var enableCardScanner: Bool = false
    var enableFilePicker: Bool = false
    var enableFileDownload: Bool = false
    var enableSocialAuth: Bool = false
    /// Native passkeys through AuthenticationServices. Requires a matching
    /// `webcredentials:` associated-domain entry.
    var enablePasskeys: Bool = false
    var enableAudioRecording: Bool = false
    var enableVideoRecording: Bool = false
    var enableMotionSensors: Bool = false
    var enableBarometer: Bool = false
    var enablePedometer: Bool = false
    /// Shaking the phone raises a `shake` event, for a report-a-problem
    /// gesture. Its own flag rather than a corner of `enableMotionSensors`,
    /// because it arms the accelerometer for as long as the app is in front:
    /// an app that wanted only the motion API should not pay for that.
    var enableShakeGesture: Bool = false
    var enableLocalDatabase: Bool = false
    var enableBluetooth: Bool = false
    var enableNFC: Bool = false
    var enableHealthKit: Bool = false
    var enableHealthKitBackground: Bool = false
    var healthKitBackgroundTypes: [String] = []
    var healthKitBackgroundFrequency: String = "hourly"
    /// Apple Wallet pass presentation and lookup for native screens.
    var enableWallet: Bool = false
    var enableLiveActivities: Bool = false
    var enableWatchApp: Bool = false
    var enableBackgroundLocation: Bool = false
    var enableBackgroundTasks: Bool = false
    var enableScreenCapture: Bool = false
    var enablePDFViewer: Bool = false
    var enableAR: Bool = false
    var enableMLKit: Bool = false
    /// The Music app's song and transport through `craft.music` (CraftMusic.swift).
    var enableAppleMusic: Bool = false
    /// A Bluetooth heart-rate strap (or a watch broadcasting its heart rate)
    /// through `craft.heartRate` (CraftHeartRate.swift).
    var enableHeartRate: Bool = false
    /// Structured workouts scheduled onto the paired Apple Watch through
    /// `craft.scheduledWorkouts` (CraftScheduledWorkouts.swift, WorkoutKit).
    var enableScheduledWorkouts: Bool = false
    var devServerURL: String? = nil
    var trustedOrigins: [String] = []
    /// Custom URL schemes configured for deep linking and allowed external navigation.
    var urlSchemes: [String]? = nil
    /// Domains allowed to back native passkey relying-party identifiers.
    var associatedDomains: [String] = []
    /// The longest the launch splash stays up when the page neither says it is
    /// ready nor paints.
    var splashMaxSeconds: Double = 3
    /// The full logo a folding launch starts from (`LaunchLockup`), and where
    /// its mark and its name sit in it.
    var splashLockup: CraftSplashLockup? = nil
    /// A native screen's first frame leaves the splash up until the screen
    /// calls `craft.splash.hide()` (or `splashMaxSeconds` from launch passes).
    var splashWaitsForReady: Bool = false
    /// How long the app's own page may take to answer before the load counts
    /// as unreachable and the bundled copy stands in.
    var requestTimeoutSeconds: Double = 10
    /// Press-and-hold on a link shows its preview, as in Safari. Off unless
    /// asked for: no native app previews its own buttons.
    var allowsLinkPreview: Bool? = nil
    /// WebKit's bar above the keyboard (previous, next, Done). Hidden unless
    /// asked for; `craft.chrome.setKeyboardAccessory` changes it at runtime.
    var keyboardAccessory: Bool? = nil
    /// Pinch and double-tap zoom. Off unless set to false: an app's screens
    /// are laid out for the phone, and zooming one is a web page's tell.
    var disableZoom: Bool? = nil
    /// iOS's scheduled app refresh, which fires `craftBackgroundRefresh`.
    var backgroundRefresh: BackgroundRefresh? = nil
    /// Hybrid: app paths drawn natively, to the screen in `dist/native-screen.js`
    /// that draws each (`{"/m": "today"}`). Everything else is the web page.
    var nativeScreens: [String: String]? = nil
    var nativeScreenConstraints: [String: [String: CraftHybridRoutes.ParameterConstraint]]? = nil
    /// The tab bar to show before the page describes its own.
    var tabs: [Tab]? = nil
    /// Static styling for the selected tab indicator; the page may still
    /// override its shape through `tabBar.set({ selection })`.
    var tabBar: TabBar? = nil
    /// Hybrid: web-storage keys the page's own code writes, mirrored into the
    /// Keychain under another name for native screens (`{"auth_token": "auth.token"}`).
    var shareStorage: [String: String]? = nil
    /// The secure-storage key the signed-in account's token lives under
    /// (`auth.token` unless set): `craft.session` follows it, and a change of
    /// it is `SESSION_CHANGED` on every screen (CraftSession).
    var sessionTokenKey: String? = nil
    /// Which screens a signed-out launch may start on, resolved before the
    /// first frame is built (CraftHybrid.configure).
    var nativeGate: NativeGate? = nil
    /// The bundle route of the app script: a screen-less script that runs for
    /// the app's whole life and hears the app's events (CraftHybrid.swift).
    var nativeApp: String? = nil
    /// Where native screens run their JavaScript: `"main"` (the default) or
    /// `"background"`, a thread of their own, so a screen's script and its
    /// renders never hold the main thread (CraftNativeScriptThread).
    var nativeScriptThread: String? = nil
    /// Crash and error reporting to bughq (CraftCrashReporter.swift). Off
    /// unless the config names a project key.
    var crashReporting: CrashReporting? = nil
    /// Opt-in first-launch remote site chooser for self-hosted web apps (#601).
    var remoteSiteChooser: RemoteSiteChooser? = nil

    struct RemoteSiteChooser: Codable {
        enum JSONValue: Codable, Equatable {
            case string(String)
            case bool(Bool)
            case number(Double)

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let b = try? container.decode(Bool.self) {
                    self = .bool(b)
                } else if let n = try? container.decode(Double.self) {
                    self = .number(n)
                } else if let s = try? container.decode(String.self) {
                    self = .string(s)
                } else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected JSON string, number, or boolean")
                }
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.singleValueContainer()
                switch self {
                case .string(let s): try container.encode(s)
                case .bool(let b): try container.encode(b)
                case .number(let n): try container.encode(n)
                }
            }

            func matches(_ raw: Any) -> Bool {
                switch self {
                case .string(let expected):
                    return (raw as? String) == expected
                case .bool(let expected):
                    guard let number = raw as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
                    return number.boolValue == expected
                case .number(let expected):
                    guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return false }
                    return number.doubleValue == expected
                }
            }
        }

        var verifyPath: String
        var expectedJson: [String: JSONValue]? = nil
        var startPath: String? = nil
        var title: String? = nil
        var subtitle: String? = nil
        var placeholder: String? = nil
        var submitLabel: String? = nil
        var switchLabel: String? = nil
    }

    /// An auth gate the shell applies while resolving the start path.
    ///
    /// An app script cannot do this. It is started from the first frame's
    /// `CATransaction` completion block, so by the time it can read a token
    /// the signed-in screen it would have prevented is already on screen —
    /// with the previous session's kept snapshot in it when the launch
    /// follows an expired token rather than a sign-out (#499). The check has
    /// to belong to whoever decides the start path, and that is the shell.
    struct NativeGate: Codable {
        /// Paths that may be shown without a sign-in. A path is public when
        /// it is listed, or when it sits under a listed one: `/m/store`
        /// admits `/m/store/42` and not `/m/storefront`.
        ///
        /// Spelled `publicPaths` rather than `public` in the stored config
        /// too. `public` is a Swift keyword, and remapping it through
        /// `CodingKeys` would make the property name and the stored key
        /// differ — which is exactly what the Zig conformance mirror checks,
        /// and a divergence worth not having for the sake of one word.
        var publicPaths: [String]? = nil
        var protectedLinks: [String]? = nil
        var linkRedirect: String? = nil
        /// Where a signed-out launch starts instead.
        var redirect: String? = nil
        /// The secure-storage key holding the sign-in. Defaults to
        /// `sessionTokenKey`, which is the same item `craft.session` follows,
        /// so an app that already declares one need not repeat it.
        var token: String? = nil
    }

    struct Tab: Codable {
        var id: String
        var title: String
        var symbol: String? = nil
        var selectedSymbol: String? = nil
        var selectedIconTint: String? = nil
        var selectedIconPulse: Bool? = nil
    }

    struct TabBar: Codable {
        var selection: TabSelection? = nil
    }

    struct TabSelection: Codable {
        var cornerRadius: Double? = nil
        var color: String? = nil
    }

    struct BackgroundRefresh: Codable {
        var enabled: Bool = false
        /// The BGTaskScheduler identifier; `<bundleId>.refresh` if unset.
        var identifier: String? = nil
        /// The soonest iOS may run it again, in minutes (15 if unset).
        var minimumIntervalMinutes: Double? = nil
    }

    struct CrashReporting: Codable {
        /// The bughq project's public ingest key.
        var key: String
        /// The bughq host; https://bughq.org if unset.
        var host: String? = nil
        var environment: String? = nil
        /// The release events name; `<version>+<build>` if unset.
        var release: String? = nil
        /// A session per launch, for crash-free sessions. On unless false.
        var sessions: Bool? = nil
    }
}

extension CraftConfig {
    /// The scheme SwiftUI pins, or nil to follow the phone's setting.
    var colorScheme: ColorScheme? {
        switch appearance {
        case "system": return nil
        case "light": return .light
        case "dark": return .dark
        default: return darkMode ? .dark : .light
        }
    }

    /// What the web view adds to its user agent: WebKit's own token, then
    /// `Craft/<version>` and `<AppName>/<version>`, so the app's server can
    /// tell the app from Safari, and which build is asking.
    func applicationNameForUserAgent(after base: String?) -> String {
        let name = String(appName.unicodeScalars.filter { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0)) })
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return [base ?? "", "Craft/{{CRAFT_VERSION}}", "\(name.isEmpty ? "App" : name)/\(version)"]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Pins the page's viewport at its own width: no pinch, no double-tap
    /// zoom. Installed at document start, so its DOMContentLoaded listener is
    /// the first: the tag is rewritten once the page's own is parsed, before
    /// any of the page's handlers read it.
    static let viewportScript = """
    (function() {
        function pin() {
            var meta = document.querySelector('meta[name="viewport"]');
            var content = meta ? (meta.getAttribute('content') || '') : 'width=device-width, initial-scale=1';
            content = content.split(',').map(function(part) { return part.trim(); }).filter(function(part) {
                return part && !/^(maximum-scale|minimum-scale|user-scalable)\\s*=/i.test(part);
            }).concat(['minimum-scale=1', 'maximum-scale=1', 'user-scalable=no']).join(', ');
            if (!meta) {
                meta = document.createElement('meta');
                meta.setAttribute('name', 'viewport');
                (document.head || document.documentElement).appendChild(meta);
            }
            meta.setAttribute('content', content);
        }
        if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', pin);
        else pin();
    })();
    """

    /// A request for the app's own page, given up on after
    /// `requestTimeoutSeconds`. URLRequest's default is sixty seconds, and a
    /// first launch on a dead connection sat on the splash and then a blank
    /// page for that long before the offline page could show.
    func request(for url: URL) -> URLRequest {
        URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: max(1, requestTimeoutSeconds))
    }

    /// Minimum timeout when recovering from the bundled offline page to the
    /// remote origin. Navigating from `loadHTMLString` or `craft://app` to a
    /// remote page with `Cross-Origin-Opener-Policy` triggers a WebKit
    /// browsing-context-group process swap while `NetworkResourceLoader` keeps
    /// the `NSURLSessionDataTask` response open; cold-starting that provisional
    /// WebContent process under load can exceed the short launch timeout and
    /// abort an already-answered HTTP 200 with `NSURLErrorTimedOut` (-1001)
    /// (#608).
    static let minimumFallbackRecoveryTimeoutSeconds: Double = 60

    func recoveryRequest(for url: URL) -> URLRequest {
        URLRequest(
            url: url,
            cachePolicy: .useProtocolCachePolicy,
            timeoutInterval: max(Self.minimumFallbackRecoveryTimeoutSeconds, requestTimeoutSeconds)
        )
    }

    /// The webview's background, resolved per trait so a Dark Mode switch
    /// repaints it without a reload.
    var resolvedBackgroundColor: UIColor {
        let light = UIColor(hex: backgroundColor) ?? .black
        guard let darkHex = backgroundColorDark, let dark = UIColor(hex: darkHex) else { return light }
        return UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
    }

    /// Default native control and selected-tab tint, resolved per trait when
    /// `tintColorDark` is configured so Light/Dark switches repaint cleanly (#698).
    var resolvedTintColor: UIColor? {
        let light = tintColor.flatMap { UIColor(hex: $0) }
        let dark = tintColorDark.flatMap { UIColor(hex: $0) }
        if let light, let dark {
            return UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
        }
        return light ?? dark
    }
}

// MARK: - WebView
final class BundledAssetSchemeHandler: NSObject, WKURLSchemeHandler {
    private let rootURL: URL?

    override init() {
        rootURL = Self.findBundledRoot()
        super.init()
    }

    /// The bundled `index.html` as text, for a web view that cannot navigate
    /// to `craft://app` (see `loadBundledPage`).
    static func bundledIndexHTML() -> String? {
        guard let root = findBundledRoot() else { return nil }
        return try? String(contentsOf: root.appendingPathComponent("index.html"), encoding: .utf8)
    }

    private static func findBundledRoot() -> URL? {
        let bundle = Bundle.main
        let directCandidates = [
            bundle.url(forResource: "index", withExtension: "html", subdirectory: "dist"),
            bundle.url(forResource: "index", withExtension: "html")
        ]
        if let indexURL = directCandidates.compactMap({ $0 }).first {
            return indexURL.deletingLastPathComponent()
        }

        // Folder references, synchronized folders, and different Xcode
        // versions can materialize resources at different bundle depths.
        // Search the app resources once so a valid bundle never becomes a
        // silent blank screen merely because its generated layout changed.
        guard let resources = bundle.resourceURL,
              let files = FileManager.default.enumerator(
                at: resources,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
              ) else { return nil }

        for case let fileURL as URL in files where fileURL.lastPathComponent == "index.html" {
            return fileURL.deletingLastPathComponent()
        }
        return nil
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url,
              requestURL.scheme == "craft",
              requestURL.host == "app" else {
            fail(urlSchemeTask, code: .badURL)
            return
        }
        guard let rootURL = rootURL else {
            fail(urlSchemeTask, code: .fileDoesNotExist)
            return
        }

        let path = requestURL.path.removingPercentEncoding?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
        guard !path.split(separator: "/").contains("..") else {
            fail(urlSchemeTask, code: .noPermissionsToReadFile)
            return
        }

        let candidates: [String]
        if path.isEmpty {
            candidates = ["index.html"]
        } else if path.hasSuffix("/") {
            candidates = ["\(path)index.html"]
        } else if URL(fileURLWithPath: path).pathExtension.isEmpty {
            candidates = ["\(path).html", "\(path)/index.html"]
        } else {
            candidates = [path]
        }

        let standardizedRoot = rootURL.standardizedFileURL
        for candidate in candidates {
            let fileURL = rootURL.appendingPathComponent(candidate).standardizedFileURL
            guard fileURL.path.hasPrefix(standardizedRoot.path + "/") else { continue }
            guard let data = try? Data(contentsOf: fileURL) else { continue }
            let mimeType = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            let encoding = mimeType.hasPrefix("text/") || mimeType.contains("javascript") || mimeType.contains("json") ? "utf-8" : nil
            let response = URLResponse(
                url: requestURL,
                mimeType: mimeType,
                expectedContentLength: data.count,
                textEncodingName: encoding
            )
            urlSchemeTask.didReceive(response)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
            return
        }

        fail(urlSchemeTask, code: .fileDoesNotExist)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    private func fail(_ task: WKURLSchemeTask, code: URLError.Code) {
        task.didFailWithError(URLError(code))
    }
}

#if DEBUG
/// Relays the page's console and uncaught errors to NSLog in debug builds.
final class PageConsoleRelay: NSObject, WKScriptMessageHandler {
    private let trusts: (WKSecurityOrigin) -> Bool

    init(trusts: @escaping (WKSecurityOrigin) -> Bool) {
        self.trusts = trusts
    }

    static let script = """
    (function() {
        var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.craftLog;
        if (!handler) return;
        function text(value) {
            try { return typeof value === 'string' ? value : (value && value.stack) || JSON.stringify(value); }
            catch (e) { return String(value); }
        }
        function send(level, message) { try { handler.postMessage({ level: level, message: String(message).slice(0, 4000) }); } catch (e) {} }
        ['error', 'warn', 'log', 'info'].forEach(function(level) {
            var original = console[level];
            console[level] = function() {
                send(level, Array.prototype.map.call(arguments, text).join(' '));
                return original.apply(console, arguments);
            };
        });
        // Capture phase: a script or stylesheet that fails to load fires its
        // error on the element, which never bubbles to window.
        window.addEventListener('error', function(event) {
            var target = event.target;
            if (target && target !== window && (target.src || target.href)) {
                send('error', 'failed to load ' + (target.src || target.href));
                return;
            }
            send('error', 'uncaught ' + event.message + ' at ' + event.filename + ':' + event.lineno + ':' + event.colno);
        }, true);
        window.addEventListener('unhandledrejection', function(event) {
            send('error', 'unhandled rejection ' + text(event.reason));
        });
    })();
    """

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, trusts(message.frameInfo.securityOrigin),
              let body = message.body as? [String: Any] else { return }
        NSLog("[craft page] %@: %@", body["level"] as? String ?? "log", body["message"] as? String ?? "")
    }
}
#endif

struct CraftWebView: UIViewRepresentable {
    let config: CraftConfig

    func makeUIView(context: Context) -> WKWebView {
        let webConfig = WKWebViewConfiguration()
        webConfig.defaultWebpagePreferences.allowsContentJavaScript = true
        webConfig.allowsInlineMediaPlayback = true
        webConfig.allowsPictureInPictureMediaPlayback = true
        webConfig.mediaTypesRequiringUserActionForPlayback = []
        webConfig.applicationNameForUserAgent = config.applicationNameForUserAgent(after: webConfig.applicationNameForUserAgent)
        webConfig.setURLSchemeHandler(BundledAssetSchemeHandler(), forURLScheme: "craft")
        // The app's own domains (WKAppBoundDomains in Info.plist) get what an
        // iOS web view reserves for them, service workers among them, so a
        // site that works offline in Safari works offline here. This only
        // narrows loading further when the app asks for it.
        if config.limitNavigationsToAppBoundDomains == true {
            webConfig.limitsNavigationsToAppBoundDomains = true
        }

        // Add native bridge
        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "craft")
        // The tab bar and the splash, outside the bridge's action dispatch:
        // they are the screen's, not a device API.
        let coordinator = context.coordinator
        contentController.add(CraftChromeRelay(trusts: { [weak coordinator] origin in coordinator?.trusts(origin) ?? false }), name: "craftChrome")
        // Hybrid apps: navigation to native screens, snapshots and shared
        // storage, outside the bridge's action dispatch like the chrome.
        if CraftHybrid.shared.isEnabled {
            contentController.add(CraftHybridRelay(trusts: { [weak coordinator] origin in coordinator?.trusts(origin) ?? false }), name: "craftHybrid")
        }
        #if DEBUG
        // The page's errors and console, in the device log, so a debug build
        // can be diagnosed from `log stream` or `simctl spawn … log show`
        // without attaching Safari. A separate handler, outside the bridge's
        // action dispatch. Never in a release build.
        contentController.add(PageConsoleRelay(trusts: { [weak coordinator] origin in coordinator?.trusts(origin) ?? false }), name: "craftLog")
        #endif
        // The bridge and everything else the page gets from the first byte.
        coordinator.installUserScripts(into: contentController)
        webConfig.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: webConfig)
        webView.navigationDelegate = context.coordinator
        // alert(), confirm() and prompt() as the system's own alerts, and
        // target=_blank and window.open somewhere they can actually open.
        // Without a UI delegate WebKit drops all of them silently.
        webView.uiDelegate = context.coordinator
        // Now, not when the first page finishes loading. Everything the
        // coordinator sends the page goes through this reference, and a
        // network change, a push token or a location fix that arrived before
        // the first didFinish used to be dropped on a nil.
        coordinator.attach(webView)
        webView.isOpaque = false
        // The feel of an app rather than a page: no link previews on
        // press-and-hold, the keyboard follows a drag down as it does in
        // Messages, and the page stays at its own scale.
        webView.allowsLinkPreview = config.allowsLinkPreview ?? false
        webView.scrollView.keyboardDismissMode = .interactive
        if config.disableZoom != false {
            webView.scrollView.minimumZoomScale = 1
            webView.scrollView.maximumZoomScale = 1
            webView.scrollView.pinchGestureRecognizer?.isEnabled = false
        }
        // An edge swipe goes back (and forward) through the page's history,
        // pushState entries included, the way every iOS app's stack does.
        webView.allowsBackForwardNavigationGestures = config.swipeNavigation ?? false
        #if DEBUG
        // Safari's Develop menu can attach to a debug build; never a release.
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif

        // Before any message can be offered. Zig evaluates every reply against
        // this webview, and without it an action would run, succeed, and reach
        // `error.NoWebView` on the way back — the page hearing nothing while
        // the work happened.
        CraftZigRuntime.attach(webView)

        // Register with DeepLinkManager
        DeepLinkManager.shared.setWebView(webView)
        CraftEventManager.shared.setWebView(webView)
        CraftChrome.shared.webView = webView
        CraftHybrid.shared.webView = webView
        CraftChrome.shared.holdSplash(atMost: config.splashMaxSeconds)

        // Parse background color
        let bgColor = config.resolvedBackgroundColor
        webView.backgroundColor = bgColor
        webView.scrollView.backgroundColor = bgColor

        // Load content: where the person was when the app was last put away,
        // if iOS has since ended it, or the app's start page.
        if coordinator.restoreInteractionState(into: webView) {
            // Restored: WebKit loads the page that was on screen, with its
            // history behind it for the back gesture.
        } else if let devURL = config.devServerURL, !devURL.isEmpty {
            // Development mode - connect to server
            if let url = URL(string: devURL) {
                webView.load(config.request(for: url))
            }
        } else if let bundledURL = URL(string: "craft://app/index.html") {
            // A route-aware local origin keeps root-relative STX assets and
            // clean links working without granting arbitrary file access.
            webView.load(URLRequest(url: bundledURL))
        }

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    /// The teardown half of `CraftZigRuntime.attach`, called by SwiftUI when
    /// this representable goes away. Without it Zig keeps an unretained
    /// pointer to a deallocated webview and WKUserContentController retains
    /// the coordinator in a cycle.
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        CraftZigRuntime.detach(uiView)
        let controller = uiView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: "craft")
        controller.removeScriptMessageHandler(forName: "craftChrome")
        controller.removeScriptMessageHandler(forName: "craftHybrid")
        controller.removeScriptMessageHandler(forName: "craftLog")
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
        coordinator.teardown()
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator(config: config)
        // The Zig dispatcher finds CraftSwiftShim by class name; the shim finds
        // its way back to the live coordinator through this. Weak, because
        // SwiftUI owns the coordinator's lifetime.
        CraftSwiftShim.coordinator = coordinator
        return coordinator
    }

    // MARK: - Coordinator (Native Bridge)
    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let config: CraftConfig
        #if CRAFT_PERMISSION_SPEECH
        private var speechRecognizer: SFSpeechRecognizer?
        private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
        private var recognitionTask: SFSpeechRecognitionTask?
        #endif
        private var audioEngine = AVAudioEngine()
        private weak var webView: WKWebView?
        private var pendingCallbackId: String?
        private var pendingPushCallbackId: String?
        private var loadedBundledFallback = false
        /// Provisional navigation leaving the bundled offline page for the
        /// remote origin. Kept until commit or failure so `/.craft/retry`
        /// stays intercepted and interaction-state saving skips the offline
        /// page while a slow COOP process swap is still in flight (#608).
        private var pendingFallbackRecovery: WKNavigation?
        /// Tries at the app's own page while it waits on the offline page out
        /// of sight, behind a hybrid app's native screen; reset by a page that
        /// loads.
        private var hiddenFallbackRetries = 0
        private var hiddenFallbackRetry: DispatchWorkItem?
        /// Whether the current document's bridge has announced itself.
        private var documentReady = false
        /// Reloads after the content process dies, budgeted per burst.
        private var recoveryBudget = CraftRecoveryBudget()
        /// The content process died in the background; bring it back when the
        /// app is on screen again rather than spending the work unseen.
        private var recoverOnForeground = false
        /// The last page the app's own origin finished, for a recovery that
        /// finds the web view with no URL.
        private var lastPageURL: URL?
        /// When the app last went to the background, for `craftResume`.
        private var backgroundedAt: Date?
        /// Whether WebKit's bar above the keyboard shows (`keyboardAccessory`,
        /// then `craft.chrome.setKeyboardAccessory`).
        private lazy var keyboardAccessoryVisible = config.keyboardAccessory ?? false
        /// The native pull-to-refresh, when the page has asked for it.
        private lazy var refreshControl = CraftRefreshControl { [weak self] in
            self?.sendToWeb("craftRefresh", data: [:])
        }

        /// The highest `cb_<n>` this process has seen the page hand out.
        ///
        /// The page's own counter restarts at 0 on every injection, which is
        /// every reload, navigation and web-content crash recovery, and
        /// nothing native records which load a call came from. So an answer
        /// to a call made before a reload was delivered to whichever call on
        /// the new page drew the same number: `getDeviceInfo` settled with a
        /// Siri result, or rejected with the earlier call's TIMEOUT (#226).
        ///
        /// Seeding each injection above everything already handed out makes
        /// an id unique for the life of the process. A late answer then names
        /// a callback no page has, and is dropped where it lands — on either
        /// runtime, and without native having to track page loads at all.
        private var highestCallbackId = 0

        // Location
        #if CRAFT_PERMISSION_LOCATION
        private var locationManager: CLLocationManager?
        #endif
        private var singleLocationCallbackId: String?
        private var singleLocationTimeoutWorkItem: DispatchWorkItem?
        private var singleLocationTimeoutMilliseconds: Double = 30_000
        private var singleLocationAcquisitionStarted = false
        private var singleLocationAuthorizationRequested = false
        private var locationPermissionCallbackId: String?
        private var locationPermissionRequiresAlways = false
        private var isWatchingLocation = false
        private var isRecordingLocation = false
        private var isLocationRecordingPaused = false
        private var locationRecordingId: String?
        private var locationRecordingStartedAt: TimeInterval?
        /// The power mode the recording was asked for: `default`, `saver` (a
        /// long recording, an ultra, that trades fixes nobody needs for
        /// battery) or `auto` (a saver while the device itself is saving
        /// power). Set by `startRecording`, changed by `setRecordingPowerMode`
        /// and kept in the state file. See `applyLocationRecordingPower`.
        private var locationRecordingPowerMode = "default"
        /// What the recorder is using: the mode, with `auto` resolved from the
        /// device. Never true outside a recording.
        private var locationRecordingPowerSaver: Bool {
            guard isRecordingLocation else { return false }
            switch locationRecordingPowerMode {
            case "saver": return true
            case "auto": return Self.deviceIsSavingPower
            default: return false
            }
        }
        /// The saver setting `applyLocationRecordingPower` last gave the manager.
        private var locationRecordingAppliedSaver = false
        private var locationRecordingPowerObservers: [NSObjectProtocol] = []
        /// Recent fix speeds while saving power; steady ones relax the accuracy.
        private var locationRecordingRecentSpeeds: [Double] = []
        private var locationRecordingSteady = false
        private let recordingDirectory: URL?
        private var locationRecordingRestoreError: Error?

        // Network monitoring
        private var networkMonitor: NWPathMonitor?
        private var isConnected = true
        private var connectionType = "unknown"

        // Contacts
        #if CRAFT_PERMISSION_CONTACTS
        private var contactStore: CNContactStore?
        #endif

        // Calendar
        #if CRAFT_PERMISSION_CALENDAR
        private var eventStore: EKEventStore?
        #endif

        // Keep awake
        private var isKeepingAwake = false

        // Speech synthesis. Each utterance not finished yet is held beside the
        // call waiting on it. A cue that interrupts one still sounding speaks
        // on a fresh synthesizer: AVSpeechSynthesizer can drop an utterance
        // handed to it straight after `stopSpeaking(at: .immediate)`, which
        // lost the "2" of a "3, 2, 1" countdown. The stopped one is kept in
        // `retiredSpeechSynthesizers` until it reports the cancel.
        private lazy var speechSynthesizer: AVSpeechSynthesizer = {
            let synthesizer = AVSpeechSynthesizer()
            synthesizer.delegate = self
            return synthesizer
        }()
        private var retiredSpeechSynthesizers: [AVSpeechSynthesizer] = []
        /// The session is handed back this long after the last word, so a
        /// countdown ducks the music once rather than between every number.
        private static let speechReleaseAfterSilence: TimeInterval = 1.5
        private var pendingSpeechRelease: DispatchWorkItem?
        private var pendingUtterances: [(utterance: AVSpeechUtterance, callbackId: String?)] = []
        /// What the session was before speech claimed it; nil while speech
        /// does not hold it.
        private var speechAudioSessionToRestore: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
        /// Activating and deactivating the audio session blocks until the
        /// audio hardware answers, which iOS flags as a hang risk on the main
        /// thread. They run here instead, in order, and the session state
        /// above is only touched here.
        private let speechAudioQueue = DispatchQueue(label: "craft.speech.audio")

        // Orientation lock
        private var lockedOrientation: UIInterfaceOrientationMask?

        // Deep links pending
        private var pendingDeepLink: URL?

        // Motion sensors
        #if CRAFT_PERMISSION_MOTION
        private var motionManager: CMMotionManager?
        private lazy var motionQueue: OperationQueue = {
            let queue = OperationQueue()
            queue.name = "craft.motion"
            queue.maxConcurrentOperationCount = 1
            queue.qualityOfService = .utility
            return queue
        }()
        private var motionIntervalMs: Double = 100.0
        private var motionPausedForBackground = false
        #endif
        private var isMotionUpdating = false

        // Shake gesture (enableShakeGesture), armed only while the app is in front
        #if CRAFT_PERMISSION_MOTION
        private var shakeMotion: CMMotionManager?
        private var lastShakeAt: Date?
        #endif

        // Bluetooth
        #if CRAFT_PERMISSION_BLUETOOTH
        private var centralManager: CBCentralManager?
        private var peripheralManager: CBPeripheralManager?
        private var discoveredPeripherals: [CBPeripheral] = []
        #endif

        // Audio recording
        private var audioRecorder: AVAudioRecorder?
        private var recordingURL: URL?

        // Health

        // SQLite database
        #if CRAFT_FEATURE_DATABASE
        private var db: OpaquePointer?
        private let dbQueue = DispatchQueue(label: "craft.sqlite.serial", qos: .userInitiated)
        private static let maxQueryRows = 10_000
        private static let maxQueryBytes = 16 * 1024 * 1024
        #endif

        init(config: CraftConfig, locationManager suppliedLocationManager: Any? = nil, recordingDirectory: URL? = nil) {
            self.recordingDirectory = recordingDirectory
            self.config = config
            super.init()
            #if CRAFT_PERMISSION_SPEECH
            if config.enableSpeechRecognition {
                speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
            }
            #endif
            #if CRAFT_PERMISSION_LOCATION
            if config.enableGeolocation {
                locationManager = (suppliedLocationManager as? CLLocationManager) ?? CLLocationManager()
                locationManager?.desiredAccuracy = kCLLocationAccuracyBest
                locationManager?.activityType = .fitness
                locationManager?.pausesLocationUpdatesAutomatically = false
                // Zig owns the recorder when it is linked, including the
                // relaunch restore — see `CraftZigRuntime.adoptLocationRecording`.
                // Running both would leave two managers appending to one track.
                if !CraftZigRuntime.adoptLocationRecording() {
                    do { try restoreLocationRecordingState() }
                    catch { locationRecordingRestoreError = error }
                }
            }
            #endif
            #if CRAFT_PERMISSION_CONTACTS
            if config.enableContacts {
                contactStore = CNContactStore()
            }
            #endif
            #if CRAFT_PERMISSION_CALENDAR
            if config.enableCalendar {
                eventStore = EKEventStore()
            }
            #endif
            #if CRAFT_PERMISSION_MOTION
            if config.enableMotionSensors {
                motionManager = CMMotionManager()
            }
            // The app starts in front, so the gesture starts armed.
            armShakeGesture()
            #endif
            #if CRAFT_PERMISSION_HEALTH
            if config.enableHealthKit {
                // Apple Health's heart rate as it arrives
                // (craft.health.startHeartRateUpdates) reaches the page, and
                // through sendToWeb every native screen too. False once this
                // coordinator is gone: native screens still hear it.
                CraftHealth.shared.pageSink = { [weak self] detail in
                    guard let self else { return false }
                    self.sendToWeb("craftHealthHeartRate", data: detail)
                    return true
                }
                CraftHealth.shared.workoutSink = { [weak self] detail in
                    guard let self else { return false }
                    self.sendToWeb("craftHealthWorkout", data: detail)
                    return true
                }
                CraftHealth.shared.heartRateErrorSink = { [weak self] detail in
                    guard let self else { return false }
                    self.sendToWeb("craftHealthHeartRateError", data: detail)
                    return true
                }
            }
            #endif
            #if CRAFT_FEATURE_HEART_RATE
            if config.enableHeartRate {
                // The strap's readings and connection changes reach the page,
                // and through sendToWeb every native screen too. False once
                // this coordinator is gone: native screens still hear them.
                CraftHeartRate.shared.pageSink = { [weak self] detail in
                    guard let self else { return false }
                    self.sendToWeb("craftHeartRate", data: detail)
                    return true
                }
            }
            #endif
            #if CRAFT_FEATURE_WATCH
            if config.enableWatchApp {
                setupWatchConnectivity()
            }
            #endif
            #if CRAFT_FEATURE_DATABASE
            if config.enableLocalDatabase {
                setupDatabase()
            }
            #endif
            NotificationCenter.default.addObserver(self, selector: #selector(receivePushToken(_:)), name: .craftPushToken, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(receivePushRegistrationError(_:)), name: .craftPushRegistrationError, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground(_:)), name: UIApplication.willEnterForegroundNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground(_:)), name: UIApplication.didEnterBackgroundNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(appDidReceiveMemoryWarning(_:)), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
            for name in [UIContentSizeCategory.didChangeNotification, UIAccessibility.reduceMotionStatusDidChangeNotification, UIAccessibility.reduceTransparencyStatusDidChangeNotification, .craftColorSchemeChanged] {
                NotificationCenter.default.addObserver(self, selector: #selector(appearanceChanged(_:)), name: name, object: nil)
            }
            setupNetworkMonitoring()
        }

        func teardown() {
            NotificationCenter.default.removeObserver(self)
            hiddenFallbackRetry?.cancel()
            hiddenFallbackRetry = nil
            pendingFallbackRecovery = nil
            networkMonitor?.cancel()
            networkMonitor = nil
            stopMotionUpdates()
            disarmShakeGesture()
            #if CRAFT_PERMISSION_LOCATION
            locationManager?.stopUpdatingLocation()
            locationManager?.delegate = nil
            #endif
            closeDatabase()
            webView = nil
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
            networkMonitor?.cancel()
            closeDatabase()
        }

        private func closeDatabase() {
            #if CRAFT_FEATURE_DATABASE
            dbQueue.sync {
                if let handle = db {
                    sqlite3_close_v2(handle)
                    db = nil
                }
            }
            #endif
        }

        #if CRAFT_FEATURE_DATABASE
        private func setupDatabase() {
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            var dbURL = documentsPath.appendingPathComponent("craft.db")
            let dbPath = dbURL.path
            dbQueue.async { [weak self] in
                guard let self else { return }
                var handle: OpaquePointer?
                if sqlite3_open_v2(dbPath, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let handle {
                    var resourceValues = URLResourceValues()
                    resourceValues.isExcludedFromBackup = true
                    try? dbURL.setResourceValues(resourceValues)
                    try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: dbPath)
                    sqlite3_busy_timeout(handle, 5000)
                    sqlite3_exec(handle, "PRAGMA journal_mode=WAL;", nil, nil, nil)
                    sqlite3_exec(handle, "PRAGMA trusted_schema=OFF; PRAGMA cell_size_check=ON;", nil, nil, nil)
                    sqlite3_limit(handle, SQLITE_LIMIT_ATTACHED, 0)
                    sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 16 * 1024 * 1024)
                    sqlite3_limit(handle, SQLITE_LIMIT_EXPR_DEPTH, 128)
                    sqlite3_set_authorizer(handle, { _, actionCode, arg1, _, _, _ in
                        if actionCode == SQLITE_ATTACH || actionCode == SQLITE_DETACH { return SQLITE_DENY }
                        if actionCode == SQLITE_PRAGMA, let arg1, strcasecmp(arg1, "writable_schema") == 0 { return SQLITE_DENY }
                        return SQLITE_OK
                    }, nil)
                    self.db = handle
                    print("Database opened at \(dbPath)")
                } else {
                    if let handle { sqlite3_close_v2(handle) }
                    print("Failed to open database")
                }
            }
        }
        #endif

        private func setupNetworkMonitoring() {
            networkMonitor = NWPathMonitor()
            networkMonitor?.pathUpdateHandler = { [weak self] path in
                // Read before it is overwritten: the retry below wants the
                // transition, not the state.
                let wasConnected = self?.isConnected ?? true
                self?.isConnected = path.status == .satisfied
                if path.usesInterfaceType(.wifi) {
                    self?.connectionType = "wifi"
                } else if path.usesInterfaceType(.cellular) {
                    self?.connectionType = "cellular"
                } else if path.usesInterfaceType(.wiredEthernet) {
                    self?.connectionType = "ethernet"
                } else {
                    self?.connectionType = "unknown"
                }
                self?.sendToWeb("craftNetworkChange", data: [
                    "isConnected": self?.isConnected ?? false,
                    "type": self?.connectionType ?? "unknown"
                ])
                // Only on false → true. Retrying whenever the path is merely
                // satisfied would loop: a server that is down on a network
                // that is up leaves the path satisfied throughout, so every
                // update would retry, fail, fall back and retry again. That
                // case recovers on the next foreground instead.
                if !wasConnected, self?.isConnected == true {
                    DispatchQueue.main.async {
                        self?.returnFromBundledFallback(because: "the network came back")
                    }
                }
            }
            networkMonitor?.start(queue: DispatchQueue.global())
        }

        // CRAFT_IOS_PAGE_BRIDGE_DISPATCHER
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame else {
                print("Blocked Craft bridge message from subframe")
                return
            }
            let securityOrigin = message.frameInfo.securityOrigin
            guard isTrustedOrigin(scheme: securityOrigin.protocol, host: securityOrigin.host, port: securityOrigin.port) else {
                print("Blocked Craft bridge message from untrusted origin: \(securityOrigin.protocol)://\(securityOrigin.host)")
                return
            }
            guard let body = message.body as? [String: Any],
                  let action = body["action"] as? String else { return }

            // The page's own signal that the bridge has announced itself, not
            // a device API: it is never offered to Zig and nothing answers it.
            if action == "__craftReady" {
                pageBecameReady()
                return
            }

            let callbackId: String?
            if let rawCallbackId = body["callbackId"], !(rawCallbackId is NSNull) {
                guard let id = rawCallbackId as? String, Self.isValidCallbackId(id) else {
                    print("Blocked Craft bridge message with invalid callbackId")
                    return
                }
                callbackId = id
            } else {
                callbackId = nil
            }
            // Before Zig is offered the call, because the seed has to cover
            // every id the page drew, not only the ones Swift went on to serve.
            noteCallbackId(callbackId)

            // The Zig runtime first, when there is one.
            //
            // `offer` returns true when Zig has taken responsibility for the
            // call — served it, or refused it and settled the page's promise
            // on the way. Either way the answer is on its way and this method
            // must not produce a second one. False means no Zig module
            // recognised the action, which is every action still listed in the
            // switch below and nothing else.
            //
            // In an app with no Zig runtime linked, `offer` is a `dlsym` miss
            // that answers false for everything, and the switch serves the
            // whole surface exactly as it did before. That is why this is one
            // line and not a build flag.
            if CraftZigRuntime.offer(action: action, body: body, callbackId: callbackId) { return }

            dispatch(action: action, body: body, callbackId: callbackId)
        }

        /// The action switch, reachable from two directions: the
        /// WKScriptMessageHandler above, and `CraftSwiftShim.handleAction` when
        /// the Zig dispatcher hands over an action it has not migrated yet.
        ///
        /// A hand-off call arrives with a synthetic callbackId of the form
        /// "zig:<requestId>". The reply helpers recognise that prefix and route
        /// the answer back through the Zig runtime's exported
        /// `craft_ios_deliver_result` instead of evaluating JavaScript here —
        /// one reply path, owned by whichever side received the page's message.
        func dispatch(action: String, body: [String: Any], callbackId: String?) {
            if ["startLocationRecording", "setLocationRecordingPowerMode", "pauseLocationRecording", "resumeLocationRecording", "stopLocationRecording", "getLocationRecordingState", "readLocationRecording", "acknowledgeLocationRecording"].contains(action),
               locationRecordingRestoreError != nil {
                rejectCallback(callbackId, error: "Unable to restore recording data", code: "RECORDING_STORAGE_ERROR")
                return
            }
            if ["getLocationRecordingState", "readLocationRecording", "stopLocationRecording"].contains(action),
               archivedLocationAction(action, body: body, callbackId: callbackId) { return }
            if let answer = CraftNativeActions.perform(action: action, body: body, config: config) {
                switch answer {
                case .success(let value): resolveCallback(callbackId, result: value)
                case .failure(let error): rejectCallback(callbackId, error: error.message, code: error.code)
                }
                return
            }
            switch action {
            case "startListening":
                if config.enableSpeechRecognition {
                    // Answers that the request was taken. Authorization and the
                    // recognizer answer later, as craftSpeech* events; waiting
                    // for them here would leave the promise open on every path
                    // that ends without one.
                    startSpeechRecognition()
                    resolveCallback(callbackId, result: true)
                } else {
                    rejectCallback(callbackId, error: "Speech recognition is disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopListening":
                stopSpeechRecognition()
                resolveCallback(callbackId, result: true)
            case "share":
                if config.enableShare {
                    if let options = body["options"] as? [String: Any] {
                        share(options: options, callbackId: callbackId)
                    } else if let text = body["text"] as? String {
                        share(options: ["text": text], callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "Nothing to share", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Sharing is disabled", code: "CAPABILITY_DISABLED")
                }
            case "openCamera":
                if config.enableCamera {
                    pendingCallbackId = callbackId
                    openCamera()
                } else {
                    rejectCallback(callbackId, error: "Camera is disabled", code: "CAPABILITY_DISABLED")
                }
            case "pickImage":
                if config.enableCamera {
                    pendingCallbackId = callbackId
                    pickImage()
                } else {
                    rejectCallback(callbackId, error: "Camera is disabled", code: "CAPABILITY_DISABLED")
                }
            case "authenticate":
                if config.enableBiometric {
                    let reason = body["reason"] as? String ?? "Authenticate to continue"
                    authenticate(reason: reason, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Biometric authentication is disabled", code: "CAPABILITY_DISABLED")
                }
            case "biometricCredential":
                if config.enableBiometric {
                    biometricCredential(body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Biometric authentication is disabled", code: "CAPABILITY_DISABLED")
                }
            case "registerPush":
                if config.enablePushNotifications {
                    registerPushNotifications(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Push notifications are disabled", code: "CAPABILITY_DISABLED")
                }
            case "secureSet":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String,
                       let value = body["value"] as? String {
                        let success = secureStore(key: key, value: value)
                        resolveCallback(callbackId, result: success)
                    } else {
                        rejectCallback(callbackId, error: "secureSet was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "secureGet":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String {
                        let value = secureRetrieve(key: key)
                        resolveCallback(callbackId, result: value as Any)
                    } else {
                        rejectCallback(callbackId, error: "secureGet was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "secureRemove":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String {
                        let success = secureRemove(key: key)
                        resolveCallback(callbackId, result: success)
                    } else {
                        rejectCallback(callbackId, error: "secureRemove was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "secureClear":
                if config.enableSecureStorage {
                    resolveCallback(callbackId, result: secureClear())
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "checkPermission":
                checkPermission(body["permission"] as? String, callbackId: callbackId)
            case "requestPermission":
                requestPermission(body["permission"] as? String, callbackId: callbackId)
            case "openSettings":
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url) { opened in
                        self.resolveCallback(callbackId, result: opened)
                    }
                } else {
                    rejectCallback(callbackId, error: "Settings URL is unavailable")
                }
            // MARK: Native UI: dialogs, menus, the in-app browser, chrome.
            // None of these is gated: they are the system's own UI, and need
            // no permission or entitlement.
            case "dialogAlert":
                CraftDialogs.alert(body, from: webView) { [weak self] in self?.resolveCallback(callbackId, result: NSNull()) }
            case "dialogConfirm":
                CraftDialogs.confirm(body, from: webView) { [weak self] confirmed in self?.resolveCallback(callbackId, result: confirmed) }
            case "dialogActionSheet":
                CraftDialogs.actionSheet(body, from: webView) { [weak self] id in self?.resolveCallback(callbackId, result: id ?? NSNull()) }
            case "contextMenuShow":
                guard let webView else { resolveCallback(callbackId, result: NSNull()); return }
                CraftContextMenu.show(body, in: webView) { [weak self] id in self?.resolveCallback(callbackId, result: id ?? NSNull()) }
            case "browserOpen":
                guard let address = body["url"] as? String, let url = URL(string: address) else {
                    rejectCallback(callbackId, error: "browser.open needs a URL it can parse", code: "INVALID_ARGUMENT")
                    return
                }
                CraftBrowser.shared.open(url, mode: body["mode"] as? String ?? "safari", callbackScheme: body["callbackScheme"] as? String, from: webView) { [weak self] answer in
                    self?.resolveCallback(callbackId, result: answer)
                }
            case "symbolImage":
                resolveCallback(callbackId, result: CraftSymbols.image(named: body["name"] as? String ?? "", options: body) ?? NSNull())
            case "statusBarSetStyle":
                resolveCallback(callbackId, result: CraftStatusBar.setStyle(body["style"] as? String ?? "default"))
            case "setAppearance":
                guard let appearance = body["appearance"] as? String else {
                    rejectCallback(callbackId, error: "setAppearance needs light, dark or system", code: "INVALID_ARGUMENT")
                    return
                }
                guard CraftInterfaceStyleController.set(appearance) else {
                    rejectCallback(callbackId, error: "setAppearance needs light, dark or system", code: "INVALID_ARGUMENT")
                    return
                }
                resolveCallback(callbackId, result: true)
            case "getAppearance":
                resolveCallback(callbackId, result: CraftInterfaceStyleController.currentName())
            case "setTintColor":
                let rawValue = body["color"]
                let color: String?
                if rawValue == nil || rawValue is NSNull {
                    color = nil
                } else if let str = rawValue as? String {
                    color = str
                } else {
                    rejectCallback(callbackId, error: "setTintColor needs a color string or null", code: "INVALID_ARGUMENT")
                    return
                }
                guard CraftTintColorController.set(color) else {
                    rejectCallback(callbackId, error: "setTintColor needs a valid CSS or hex color, or null", code: "INVALID_ARGUMENT")
                    return
                }
                resolveCallback(callbackId, result: true)
            case "getTintColor":
                resolveCallback(callbackId, result: CraftTintColorController.currentHex() ?? NSNull())
            case "chromeSetUnderPageColor":
                // What shows past the page's edges when it rubber-bands.
                if #available(iOS 15.0, *), let webView, let css = body["color"] as? String, let color = UIColor(css: css) {
                    webView.underPageBackgroundColor = color
                    resolveCallback(callbackId, result: true)
                } else {
                    resolveCallback(callbackId, result: false)
                }
            case "chromeSetKeyboardAccessory":
                let visible = body["visible"] as? Bool ?? true
                keyboardAccessoryVisible = visible
                resolveCallback(callbackId, result: webView.map { CraftKeyboardAccessory.setVisible(visible, in: $0) } ?? false)
            case "refreshEnable":
                guard let webView else { resolveCallback(callbackId, result: false); return }
                refreshControl.enable(on: webView.scrollView, tint: (body["tintColor"] as? String).flatMap { UIColor(css: $0) })
                resolveCallback(callbackId, result: true)
            case "refreshDisable":
                refreshControl.disable()
                resolveCallback(callbackId, result: true)
            case "refreshEnd":
                refreshControl.end()
                resolveCallback(callbackId, result: true)
            // The page has finished the work a craftSilentPush or
            // craftBackgroundRefresh asked for.
            case "backgroundComplete":
                CraftBackgroundWork.shared.complete(id: body["id"] as? String, ok: body["ok"] as? Bool ?? true)
                resolveCallback(callbackId, result: true)
            // The offline page's Retry button, and anything else that wants
            // the app's own page back after the bundled copy stood in.
            case "retryRemote":
                retryRemote()
                resolveCallback(callbackId, result: true)
            case "log":
                if let msg = body["message"] as? String {
                    print("[Craft Web] \(msg)")
                }

            // Memory Usage (for profiling)
            case "getMemoryUsage":
                getMemoryUsage(callbackId: callbackId)

            // Geolocation
            case "getCurrentPosition":
                if config.enableGeolocation {
                    getCurrentPosition(body: body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                }
            case "watchPosition":
                if config.enableGeolocation {
                    watchPosition(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                }
            case "clearWatch":
                stopWatchingPosition()
                resolveCallback(callbackId, result: true)
            case "startLocationRecording":
                if config.enableGeolocation {
                    startLocationRecording(body: body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                }
            case "setLocationRecordingPowerMode":
                if !CraftZigRuntime.supportsRecordingPowerMode {
                    rejectCallback(callbackId, error: "The linked runtime's recorder has no power modes", code: "RECORDING_POWER_MODE_UNSUPPORTED")
                } else if config.enableGeolocation {
                    if requireLocationRecordingOwner(body, callbackId: callbackId) { setLocationRecordingPowerMode(body: body, callbackId: callbackId) }
                } else {
                    rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                }
            case "pauseLocationRecording":
                if requireLocationRecordingOwner(body, callbackId: callbackId) { pauseLocationRecording(callbackId: callbackId) }
            case "resumeLocationRecording":
                if requireLocationRecordingOwner(body, callbackId: callbackId) { resumeLocationRecording(callbackId: callbackId) }
            case "stopLocationRecording":
                if requireLocationRecordingOwner(body, callbackId: callbackId) { stopLocationRecording(callbackId: callbackId) }
            case "getLocationRecordingState":
                getLocationRecordingState(callbackId: callbackId)
            case "readLocationRecording":
                if requireLocationRecordingOwner(body, callbackId: callbackId) { readLocationRecording(body: body, callbackId: callbackId) }
            case "acknowledgeLocationRecording":
                _ = archivedLocationAction(action, body: body, callbackId: callbackId)
            // App Badge
            case "setBadge":
                if let count = body["count"] as? Int {
                    setBadgeCount(count, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "setBadge needs a whole number of badges", code: "INVALID_ARGUMENT")
                }
            case "clearBadge":
                setBadgeCount(0, callbackId: callbackId)
            // Network Status
            case "getNetworkStatus":
                resolveCallback(callbackId, result: ["isConnected": isConnected, "type": connectionType])
            // App Review
            case "requestReview":
                requestAppReview()
                resolveCallback(callbackId, result: true)
            // Flashlight/Torch
            case "setFlashlight":
                if let enabled = body["enabled"] as? Bool {
                    setFlashlight(enabled: enabled, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "setFlashlight needs true or false", code: "INVALID_ARGUMENT")
                }
            // Speech synthesis. Ungated, like the flashlight: speaking needs no
            // permission and no entitlement.
            case "speak":
                if let text = body["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    speak(text, body: body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "speak needs some text to say", code: "INVALID_ARGUMENT")
                }
            case "stopSpeaking":
                stopSpeaking(callbackId: callbackId)
            // Vibrate pattern
            case "vibrate":
                if let pattern = body["pattern"] as? [Int] {
                    vibratePattern(pattern)
                } else {
                    CraftNativeActions.triggerHaptic(style: "medium")
                }
                resolveCallback(callbackId, result: true)
            // Open URL
            case "openURL":
                if let urlString = body["url"] as? String, let url = URL(string: urlString) {
                    UIApplication.shared.open(url)
                    resolveCallback(callbackId, result: true)
                } else {
                    rejectCallback(callbackId, error: "openURL needs a URL it can parse", code: "INVALID_ARGUMENT")
                }
            // App state
            case "getAppState":
                let state = UIApplication.shared.applicationState
                let stateStr = state == .active ? "active" : (state == .background ? "background" : "inactive")
                resolveCallback(callbackId, result: stateStr)

            // MARK: - Contacts
            case "getContacts":
                if config.enableContacts {
                    getContacts(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Contacts access is disabled", code: "CAPABILITY_DISABLED")
                }
            case "addContact":
                if config.enableContacts {
                    if let contactData = body["contact"] as? [String: Any] {
                        addContact(contactData, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "addContact was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Contacts access is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Calendar
            case "getCalendarEvents":
                if config.enableCalendar {
                    let startDate = body["startDate"] as? Double
                    let endDate = body["endDate"] as? Double
                    getCalendarEvents(startDate: startDate, endDate: endDate, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                }
            case "createCalendarEvent":
                if config.enableCalendar {
                    if let eventData = body["event"] as? [String: Any] {
                        createCalendarEvent(eventData, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "createCalendarEvent was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                }
            case "deleteCalendarEvent":
                if config.enableCalendar {
                    if let eventId = body["eventId"] as? String {
                        deleteCalendarEvent(eventId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "deleteCalendarEvent was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Local Notifications
            case "scheduleNotification":
                if config.enableLocalNotifications {
                    if let notifData = body["notification"] as? [String: Any] {
                        scheduleLocalNotification(notifData, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "scheduleNotification was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Local notifications are disabled", code: "CAPABILITY_DISABLED")
                }
            case "cancelNotification":
                if config.enableLocalNotifications {
                    if let notifId = body["id"] as? String {
                        cancelLocalNotification(notifId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "cancelNotification was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Local notifications are disabled", code: "CAPABILITY_DISABLED")
                }
            case "cancelAllNotifications":
                if config.enableLocalNotifications {
                    cancelAllLocalNotifications(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Local notifications are disabled", code: "CAPABILITY_DISABLED")
                }
            case "getPendingNotifications":
                if config.enableLocalNotifications {
                    getPendingNotifications(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Local notifications are disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Deep Links
            case "registerDeepLinkHandler":
                if config.enableDeepLinks {
                    // Handler is registered in JS
                    resolveCallback(callbackId, result: true)
                } else {
                    rejectCallback(callbackId, error: "Deep links are disabled", code: "CAPABILITY_DISABLED")
                }
            case "getInitialURL":
                if config.enableDeepLinks {
                    if let url = DeepLinkManager.shared.getInitialURL() {
                        resolveCallbackJSON(callbackId, json: DeepLinkManager.describe(url))
                    } else {
                        resolveCallback(callbackId, result: NSNull())
                    }
                } else {
                    rejectCallback(callbackId, error: "Deep links are disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - In-App Purchase
            case "getProducts":
                if config.enableInAppPurchase {
                    if let productIds = body["productIds"] as? [String] {
                        getProducts(productIds, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "getProducts was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "In-app purchase is disabled", code: "CAPABILITY_DISABLED")
                }
            case "purchase":
                if config.enableInAppPurchase {
                    if let productId = body["productId"] as? String {
                        purchaseProduct(productId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "purchase was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "In-app purchase is disabled", code: "CAPABILITY_DISABLED")
                }
            case "restorePurchases":
                if config.enableInAppPurchase {
                    restorePurchases(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "In-app purchase is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Keep Awake
            case "setKeepAwake":
                if config.enableKeepAwake {
                    if let enabled = body["enabled"] as? Bool {
                        setKeepAwake(enabled, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "setKeepAwake was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Keep awake is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Screen Brightness
            case "getBrightness":
                getBrightness(callbackId: callbackId)
            case "setBrightness":
                if let level = (body["level"] as? NSNumber)?.doubleValue, level.isFinite {
                    setBrightness(level, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "setBrightness was called without the values it needs", code: "INVALID_ARGUMENT")
                }
            // MARK: - Apple Music (CraftMusic.swift)
            // Gated on enableAppleMusic. Only musicRequestAuthorization asks
            // the person anything; the rest answer from what is allowed.
            case "musicGetAuthorization":
                if config.enableAppleMusic {
                    #if CRAFT_APPLE_MUSIC
                    DispatchQueue.main.async { self.resolveCallback(callbackId, result: CraftMusic.shared.authorization) }
                    #else
                    rejectCallback(callbackId, error: "Apple Music was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "Apple Music is disabled", code: "CAPABILITY_DISABLED")
                }
            case "musicRequestAuthorization":
                if config.enableAppleMusic {
                    #if CRAFT_APPLE_MUSIC
                    DispatchQueue.main.async {
                        CraftMusic.shared.requestAuthorization { [weak self] status in self?.resolveCallback(callbackId, result: status) }
                    }
                    #else
                    rejectCallback(callbackId, error: "Apple Music was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "Apple Music is disabled", code: "CAPABILITY_DISABLED")
                }
            case "musicGetNowPlaying":
                if config.enableAppleMusic {
                    #if CRAFT_APPLE_MUSIC
                    DispatchQueue.main.async { self.resolveCallback(callbackId, result: CraftMusic.shared.snapshot()) }
                    #else
                    rejectCallback(callbackId, error: "Apple Music was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "Apple Music is disabled", code: "CAPABILITY_DISABLED")
                }
            case "musicControl":
                if !config.enableAppleMusic {
                    rejectCallback(callbackId, error: "Apple Music is disabled", code: "CAPABILITY_DISABLED")
                } else if let command = body["command"] as? String {
                    musicControl(command, restartAfter: (body["restartAfter"] as? NSNumber)?.doubleValue, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "musicControl was called without a command", code: "INVALID_ARGUMENT")
                }
            case "musicObserve":
                if config.enableAppleMusic {
                    musicObserve(body["enabled"] as? Bool ?? true, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Apple Music is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Heart rate (CraftHeartRate.swift)
            // Gated on enableHeartRate. One action for every method, as a
            // native screen's HeartRate module calls them; asking for
            // Bluetooth has its own, which waits on the person.
            case "heartRate", "heartRateRequestAuthorization":
                if !config.enableHeartRate {
                    rejectCallback(callbackId, error: "Heart rate is disabled", code: "CAPABILITY_DISABLED")
                } else {
                    #if CRAFT_FEATURE_HEART_RATE
                    let method = action == "heartRate" ? body["method"] as? String ?? "" : "requestAuthorization"
                    CraftHeartRate.shared.perform(method: method, args: [body["options"] as? [String: Any] ?? [:]]) { [weak self] result in
                        switch result {
                        case .success(let value): self?.resolveCallback(callbackId, result: value)
                        case .failure(let failure): self?.rejectCallback(callbackId, error: failure.message, code: failure.code)
                        }
                    }
                    #else
                    rejectCallback(callbackId, error: "Heart rate was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                }
            // MARK: - Scheduled workouts (CraftScheduledWorkouts.swift)
            // Gated on enableScheduledWorkouts. One action for every method,
            // as a native screen's ScheduledWorkouts module calls them;
            // asking to schedule has its own, which waits on the person.
            case "scheduledWorkouts", "scheduledWorkoutsRequestAuthorization":
                if !config.enableScheduledWorkouts {
                    rejectCallback(callbackId, error: "Scheduled workouts are disabled", code: "CAPABILITY_DISABLED")
                } else {
                    #if CRAFT_FEATURE_SCHEDULED_WORKOUTS
                    let method = action == "scheduledWorkouts" ? body["method"] as? String ?? "" : "requestAuthorization"
                    CraftScheduledWorkouts.shared.perform(method: method, args: [body["options"] as? [String: Any] ?? [:]]) { [weak self] result in
                        switch result {
                        case .success(let value): self?.resolveCallback(callbackId, result: value)
                        case .failure(let failure): self?.rejectCallback(callbackId, error: failure.message, code: failure.code)
                        }
                    }
                    #else
                    rejectCallback(callbackId, error: "Scheduled workouts were not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                }
            // MARK: - Orientation Lock
            case "lockOrientation":
                if config.enableOrientationLock {
                    if let orientation = body["orientation"] as? String {
                        lockOrientation(orientation, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "lockOrientation was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Orientation lock is disabled", code: "CAPABILITY_DISABLED")
                }
            case "unlockOrientation":
                if config.enableOrientationLock {
                    unlockOrientation(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Orientation lock is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - QR/Barcode Scanner
            case "scanQRCode":
                if config.enableQRScanner {
                    scanQRCode(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "QR scanning is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - File Picker
            case "pickFile":
                if config.enableFilePicker {
                    let types = body["types"] as? [String]
                    pickFile(types: types, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "File picker is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - File Download
            case "downloadFile":
            if config.enableFileDownload {
                    if let url = body["url"] as? String, let filename = body["filename"] as? String {
                            downloadFile(url: url, filename: filename, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "downloadFile was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
            } else {
                rejectCallback(callbackId, error: "File download is disabled", code: "CAPABILITY_DISABLED")
            }
            case "saveFile":
            if config.enableFileDownload {
                    if let data = body["data"] as? String, let filename = body["filename"] as? String {
                            saveFile(data: data, filename: filename, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "saveFile was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
            } else {
                rejectCallback(callbackId, error: "File download is disabled", code: "CAPABILITY_DISABLED")
            }
            // MARK: - Social Auth
            case "signInWithApple":
                if config.enableSocialAuth {
                    signInWithApple(nonce: body["nonce"] as? String, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Social sign-in is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Audio Recording
            case "startAudioRecording":
                if config.enableAudioRecording {
                    startAudioRecording(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Audio recording is disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopAudioRecording":
                if config.enableAudioRecording {
                    stopAudioRecording(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Audio recording is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Video Recording
            case "startVideoRecording":
                if config.enableVideoRecording {
                    startVideoRecording(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Video recording is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Motion Sensors
            case "startMotionUpdates":
                if config.enableMotionSensors {
                    let interval = body["interval"] as? Double ?? 100
                    startMotionUpdates(interval: interval, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Motion sensors are disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopMotionUpdates":
                stopMotionUpdates()
                resolveCallback(callbackId, result: true)

            // MARK: - Local Database
            case "dbExecute":
                if config.enableLocalDatabase {
                    if let sql = body["sql"] as? String {
                        let params = body["params"] as? [Any]
                        dbExecute(sql: sql, params: params, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "dbExecute was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Local database is disabled", code: "CAPABILITY_DISABLED")
                }
            case "dbQuery":
                if config.enableLocalDatabase {
                    if let sql = body["sql"] as? String {
                        let params = body["params"] as? [Any]
                        dbQuery(sql: sql, params: params, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "dbQuery was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Local database is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Bluetooth
            case "bluetoothChannel":
                guard config.enableBluetooth else {
                    rejectCallback(callbackId, error: "Bluetooth is disabled", code: "CAPABILITY_DISABLED")
                    break
                }
                #if CRAFT_PERMISSION_BLUETOOTH
                CraftBluetooth.shared.perform(method: body["method"] as? String ?? "", args: [body["options"] as? [String: Any] ?? [:]]) { [weak self] result in
                    switch result {
                    case .success(let value): self?.resolveCallback(callbackId, result: value)
                    case .failure(let error): self?.rejectCallback(callbackId, error: error.message, code: error.code)
                    }
                }
                #else
                rejectCallback(callbackId, error: "Bluetooth was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "startBluetoothScan":
                if config.enableBluetooth {
                    startBluetoothScan(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Bluetooth is disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopBluetoothScan":
                stopBluetoothScan()
                resolveCallback(callbackId, result: true)

            // MARK: - NFC
            case "scanNFC":
                if config.enableNFC {
                    scanNFC(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "NFC is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Health
            case "requestHealthAuthorization":
                if config.enableHealthKit {
                    let types = body["types"] as? [String] ?? []
                    requestHealthAuthorization(types: types, readOnly: body["readOnly"] as? Bool ?? false, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getHealthData":
                if config.enableHealthKit {
                    if let dataType = body["type"] as? String {
                        let startDate = body["startDate"] as? Double
                        let endDate = body["endDate"] as? Double
                        getHealthData(type: dataType, startDate: startDate, endDate: endDate, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "getHealthData was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "saveHealthData":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    guard let dataType = body["type"] as? String,
                          let value = (body["value"] as? NSNumber)?.doubleValue else {
                        rejectCallback(callbackId, error: "saveHealthData was called without a type and numeric value", code: "INVALID_ARGUMENT")
                        break
                    }
                    CraftHealth.shared.saveData(
                        type: dataType,
                        value: value,
                        options: body
                    ) { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "saveHealthWorkout":
                if config.enableHealthKit {
                    saveHealthWorkout(body: body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled")
                }
            case "getHealthWorkouts":
                if config.enableHealthKit {
                    getHealthWorkouts(
                        startDate: body["startDate"] as? Double,
                        endDate: body["endDate"] as? Double,
                        limit: body["limit"] as? Int,
                        callbackId: callbackId
                    )
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getHealthDailyStatistics":
                if config.enableHealthKit {
                    if let dataType = body["type"] as? String {
                        getHealthDailyStatistics(
                            type: dataType,
                            startDate: body["startDate"] as? Double,
                            endDate: body["endDate"] as? Double,
                            callbackId: callbackId
                        )
                    } else {
                        rejectCallback(callbackId, error: "getHealthDailyStatistics was called without a type", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getHealthHeartRateSamples":
                if config.enableHealthKit {
                    getHealthHeartRateSamples(
                        startDate: body["startDate"] as? Double,
                        endDate: body["endDate"] as? Double,
                        limit: body["limit"] as? Int,
                        callbackId: callbackId
                    )
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            // Glucose, insulin and carbs, one sample at a time (CraftHealth.swift).
            case "getHealthSamples":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    if let dataType = body["type"] as? String {
                        CraftHealth.shared.getSamples(
                            type: dataType,
                            startDate: body["startDate"] as? Double,
                            endDate: body["endDate"] as? Double,
                            limit: body["limit"] as? Int
                        ) { [weak self] in self?.answer(callbackId, $0) }
                    } else {
                        rejectCallback(callbackId, error: "getHealthSamples was called without a type", code: "INVALID_ARGUMENT")
                    }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getHealthSleepIntervals":
                if config.enableHealthKit {
                    getHealthSleepIntervals(
                        startDate: body["startDate"] as? Double,
                        endDate: body["endDate"] as? Double,
                        callbackId: callbackId
                    )
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "saveHealthMindfulSession":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.saveMindfulSession(body: body) { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getHealthMindfulSessions":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.getMindfulSessions(
                        startDate: body["startDate"] as? Double,
                        endDate: body["endDate"] as? Double,
                        limit: body["limit"] as? Int
                    ) { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            // Heart rate as Apple Health receives it: craftHealthHeartRate
            // events until stopped (CraftHealth.swift).
            case "startHealthHeartRateUpdates":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.startHeartRateUpdates(since: body["since"] as? Double) { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopHealthHeartRateUpdates":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.stopHeartRateUpdates { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "startHealthWorkout":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.startWorkout(body: body) { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "pauseHealthWorkout":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.pauseWorkout { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "resumeHealthWorkout":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.resumeWorkout { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "endHealthWorkout":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.endWorkout { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }
            case "discardHealthWorkout":
                if config.enableHealthKit {
                    #if CRAFT_PERMISSION_HEALTH
                    CraftHealth.shared.discardWorkout { [weak self] in self?.answer(callbackId, $0) }
                    #else
                    rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                    #endif
                } else {
                    rejectCallback(callbackId, error: "HealthKit is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Live Activities
            case "isLiveActivityAvailable":
                liveActivity(method: "isAvailable", args: [], callbackId: callbackId)
            case "listLiveActivities":
                liveActivity(method: "list", args: [], callbackId: callbackId)
            case "liveActivityPushToken":
                liveActivity(method: "pushToken", args: [body["id"] ?? NSNull()], callbackId: callbackId)
            case "startLiveActivity":
                if config.enableLiveActivities {
                    startLiveActivity(body: body, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Live Activities are disabled")
                }
            case "updateLiveActivity":
                updateLiveActivity(body: body, callbackId: callbackId)
            case "endLiveActivity":
                endLiveActivity(body: body, callbackId: callbackId)

            // MARK: - Screen Capture
            case "takeScreenshot":
                if config.enableScreenCapture {
                    takeScreenshot(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Screen capture is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Background Tasks
            case "registerBackgroundTask":
                if config.enableBackgroundTasks {
                    if let taskId = body["taskId"] as? String {
                        registerBackgroundTask(taskId: taskId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "registerBackgroundTask was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Background tasks are disabled", code: "CAPABILITY_DISABLED")
                }
            case "scheduleBackgroundTask":
                if config.enableBackgroundTasks {
                    if let taskId = body["taskId"] as? String {
                        let delay = body["delay"] as? Double ?? 900 // 15 minutes default
                        let requiresNetwork = body["requiresNetwork"] as? Bool ?? false
                        let requiresCharging = body["requiresCharging"] as? Bool ?? false
                        scheduleBackgroundTask(taskId: taskId, delay: delay, requiresNetwork: requiresNetwork, requiresCharging: requiresCharging, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "scheduleBackgroundTask was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Background tasks are disabled", code: "CAPABILITY_DISABLED")
                }
            case "cancelBackgroundTask":
                if config.enableBackgroundTasks {
                    if let taskId = body["taskId"] as? String {
                        cancelBackgroundTask(taskId: taskId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "cancelBackgroundTask was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Background tasks are disabled", code: "CAPABILITY_DISABLED")
                }
            case "cancelAllBackgroundTasks":
                if config.enableBackgroundTasks {
                    cancelAllBackgroundTasks(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Background tasks are disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - PDF Viewer
            case "openPDF":
                if config.enablePDFViewer {
                    if let source = body["source"] as? String {
                        let page = body["page"] as? Int ?? 0
                        openPDF(source: source, page: page, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "openPDF was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "PDF viewing is disabled", code: "CAPABILITY_DISABLED")
                }
            case "closePDF":
                closePDF(callbackId: callbackId)

            // MARK: - Contacts Picker
            case "pickContact":
                if config.enableContacts {
                    let multiple = body["multiple"] as? Bool ?? false
                    pickContact(multiple: multiple, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "Contacts access is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - App Shortcuts
            case "setShortcuts":
                if let shortcuts = body["shortcuts"] as? [[String: Any]] {
                    setAppShortcuts(shortcuts: shortcuts, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "setShortcuts needs a list of shortcuts", code: "INVALID_ARGUMENT")
                }
            case "clearShortcuts":
                clearAppShortcuts(callbackId: callbackId)

            // MARK: - Keychain Sharing
            case "setSharedItem":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String,
                       let value = body["value"] as? String {
                        let group = body["group"] as? String
                        setSharedKeychainItem(key: key, value: value, group: group, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "setSharedItem needs both a key and a value", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getSharedItem":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String {
                        let group = body["group"] as? String
                        getSharedKeychainItem(key: key, group: group, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "getSharedItem needs a key", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }
            case "removeSharedItem":
                if config.enableSecureStorage {
                    if let key = body["key"] as? String {
                        let group = body["group"] as? String
                        removeSharedKeychainItem(key: key, group: group, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "removeSharedItem needs a key", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Secure storage is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - Local Auth Persistence
            case "setBiometricPersistence":
                if let enabled = body["enabled"] as? Bool {
                    let duration = body["duration"] as? Double ?? 300 // 5 min default
                    setBiometricPersistence(enabled: enabled, duration: duration, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "setBiometricPersistence needs true or false", code: "INVALID_ARGUMENT")
                }
            case "checkBiometricPersistence":
                checkBiometricPersistence(callbackId: callbackId)
            case "clearBiometricPersistence":
                clearBiometricPersistence(callbackId: callbackId)

            // MARK: - AR (ARKit)
            case "startAR":
                if config.enableAR {
                    let options = body["options"] as? [String: Any] ?? [:]
                    startAR(options: options, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "AR is disabled", code: "CAPABILITY_DISABLED")
                }
            case "stopAR":
                if config.enableAR {
                    stopAR(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "AR is disabled", code: "CAPABILITY_DISABLED")
                }
            case "placeARObject":
                if config.enableAR {
                    if let model = body["model"] as? String {
                        let position = body["position"] as? [String: Double]
                        placeARObject(model: model, position: position, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "placeARObject was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "AR is disabled", code: "CAPABILITY_DISABLED")
                }
            case "removeARObject":
                if config.enableAR {
                    if let objectId = body["objectId"] as? String {
                        removeARObject(objectId: objectId, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "removeARObject was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "AR is disabled", code: "CAPABILITY_DISABLED")
                }
            case "getARPlanes":
                if config.enableAR {
                    getARPlanes(callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "AR is disabled", code: "CAPABILITY_DISABLED")
                }

            // MARK: - ML (Core ML / Vision)
            case "classifyImage":
                if config.enableMLKit {
                    if let imageBase64 = body["image"] as? String {
                        classifyImage(imageBase64: imageBase64, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "classifyImage was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Vision is disabled", code: "CAPABILITY_DISABLED")
                }
            case "detectObjects":
                if config.enableMLKit {
                    if let imageBase64 = body["image"] as? String {
                        detectObjects(imageBase64: imageBase64, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "detectObjects was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Vision is disabled", code: "CAPABILITY_DISABLED")
                }
            case "recognizeText":
                if config.enableMLKit {
                    if let imageBase64 = body["image"] as? String {
                        recognizeText(imageBase64: imageBase64, callbackId: callbackId)
                    } else {
                        rejectCallback(callbackId, error: "recognizeText was called without the values it needs", code: "INVALID_ARGUMENT")
                    }
                } else {
                    rejectCallback(callbackId, error: "Vision is disabled", code: "CAPABILITY_DISABLED")
                }
            // MARK: - Widget
            case "updateWidget":
                if let data = body["data"] as? [String: Any] {
                    updateWidget(data: data, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "updateWidget needs a data object", code: "INVALID_ARGUMENT")
                }
            case "reloadWidgets":
                reloadAllWidgets(callbackId: callbackId)

            // MARK: - Siri Shortcuts
            case "registerSiriShortcut":
                if let phrase = body["phrase"] as? String,
                   let action = body["shortcutAction"] as? String {
                    registerSiriShortcut(phrase: phrase, action: action, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "registerSiriShortcut needs both a phrase and a shortcutAction", code: "INVALID_ARGUMENT")
                }
            case "removeSiriShortcut":
                if let action = body["shortcutAction"] as? String {
                    removeSiriShortcut(action: action, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "removeSiriShortcut needs a shortcutAction", code: "INVALID_ARGUMENT")
                }

            // MARK: - Watch Connectivity
            case "sendToWatch":
                if let message = body["message"] as? [String: Any] {
                    sendMessageToWatch(message: message, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "sendToWatch needs a message object", code: "INVALID_ARGUMENT")
                }
            case "updateWatchContext":
                if let context = body["context"] as? [String: Any] {
                    updateWatchContext(context: context, callbackId: callbackId)
                } else {
                    rejectCallback(callbackId, error: "updateWatchContext needs a context object", code: "INVALID_ARGUMENT")
                }
            case "isWatchReachable":
                isWatchReachable(callbackId: callbackId)

            default:
                break
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            CraftEventManager.shared.setLoading()
            DeepLinkManager.shared.setLoading()
        }

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            if !loadedBundledFallback { pendingFallbackRecovery = nil }
            // A new document: the old one's ready no longer counts, and the
            // pull-to-refresh it asked for goes with it, or a pull would spin
            // waiting on a page that does not know it has one.
            documentReady = false
            refreshControl.disable()
            // Kept across documents and after the content process restarts.
            if !keyboardAccessoryVisible { CraftKeyboardAccessory.setVisible(false, in: webView) }
            if config.disableZoom != false { webView.scrollView.pinchGestureRecognizer?.isEnabled = false }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            CraftChrome.shared.pageFinished()
            CraftChrome.shared.publishLayout()
            guard isTrustedURL(webView.url) else { return }
            if !loadedBundledFallback {
                lastPageURL = webView.url
                hiddenFallbackRetries = 0
            }
            // The bridge is a document-start user script, so it is normally
            // here long before this. A document that came without it is given
            // it now, the way every page used to be, so no page is ever worse
            // off than before the user script.
            webView.evaluateJavaScript("!!(window.craft && window.craft._callbacks && window.craft.platform === 'ios')") { [weak self, weak webView] installed, _ in
                guard let self, let webView, (installed as? Bool) != true else { return }
                webView.evaluateJavaScript(self.bridgeScript(), completionHandler: nil)
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            if (loadedBundledFallback || pendingFallbackRecovery != nil), url.path == "/.craft/retry",
               url.query == nil, url.fragment == nil, isTrustedURL(url) {
                decisionHandler(.cancel)
                if navigationAction.navigationType == .linkActivated,
                   navigationAction.sourceFrame.isMainFrame,
                   navigationAction.targetFrame?.isMainFrame == true,
                   trusts(navigationAction.sourceFrame.securityOrigin) {
                    retryRemote()
                }
                return
            }
            // A link that opens a new window (target=_blank) has no frame to
            // load into. It is allowed on, so WebKit asks the UI delegate's
            // `createWebViewWith`, which decides where it goes.
            if navigationAction.targetFrame == nil {
                decisionHandler(.allow)
                return
            }
            if isTrustedURL(url) {
                // A new main-frame document gets the bridge seeded from the
                // ids handed out so far (#226), so the user scripts are
                // rebuilt before it exists rather than once per web view.
                if navigationAction.targetFrame?.isMainFrame == true {
                    installUserScripts(into: webView.configuration.userContentController)
                }
                decisionHandler(.allow)
                return
            }
            // An iframe the app's page embeds loads in place. Only the main
            // frame's navigations leave for Safari: cancelling the frame's
            // too left every embed blank, a YouTube or Vimeo player among them.
            if let frame = navigationAction.targetFrame, !frame.isMainFrame,
               isEmbeddableFrameURL(url, parentURL: webView.url, source: navigationAction.sourceFrame) {
                decisionHandler(.allow)
                return
            }
            if navigationAction.sourceFrame.isMainFrame && navigationAction.targetFrame?.isMainFrame == true && isAllowedExternalURL(url) {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        private func isAllowedExternalURL(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return false }
            if ["file", "data", "javascript", "blob", "about"].contains(scheme) { return false }
            if ["https", "http", "mailto", "tel"].contains(scheme) { return true }
            let configured = Set((config.urlSchemes ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
            return configured.contains(scheme)
        }

        /// What an iframe inside the app's page may load: a video player, a
        /// payment form, a map. It stays inside its frame, and the bridge
        /// answers only `isTrustedOrigin`, so loading one reaches nothing
        /// native. Trusted local apps can also embed local development servers
        /// on other ports without granting them the bridge.
        private func isEmbeddableFrameURL(_ url: URL, parentURL: URL?, source: WKFrameInfo) -> Bool {
            switch url.scheme?.lowercased() {
            case "https", "about", "data", "blob":
                return true
            case "http":
                guard url.user == nil, url.password == nil, isLoopbackHost(url.host),
                      let parentURL, isLoopbackHost(parentURL.host), isTrustedURL(parentURL) else { return false }
                return source.isMainFrame ? trusts(source.securityOrigin) : isLoopbackHost(source.securityOrigin.host)
            default:
                return false
            }
        }

        private func isLoopbackHost(_ host: String?) -> Bool {
            guard let host = host?.lowercased() else { return false }
            return ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)
        }

        /// WebKit's content process died: out of memory, usually, often while
        /// the app was in the background. The view does not error; it goes
        /// white and stays white. It used to be reloaded on the spot, every
        /// time, into whatever crash killed it.
        ///
        /// Now the reload waits until the app is on screen, shows the splash
        /// rather than a white page while the page rebuilds, comes back on
        /// the page that was showing, and is budgeted: past three crashes a
        /// minute (`CraftRecoveryBudget`) the offline page shows instead,
        /// whose Retry starts afresh.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            documentReady = false
            CraftEventManager.shared.setLoading()
            DeepLinkManager.shared.setLoading()
            guard UIApplication.shared.applicationState != .background else {
                recoverOnForeground = true
                return
            }
            recoverFromTerminatedContent(webView)
        }

        private func recoverFromTerminatedContent(_ webView: WKWebView) {
            recoverOnForeground = false
            switch recoveryBudget.onCrash(at: ProcessInfo.processInfo.systemUptime) {
            case .reload:
                // Not over a native screen in a hybrid app: the page rebuilds
                // out of sight there.
                if CraftHybrid.shared.webIsVisible {
                    CraftChrome.shared.showSplash(atMost: config.splashMaxSeconds)
                }
                installUserScripts(into: webView.configuration.userContentController)
                if webView.url == nil, let lastURL = lastPageURL {
                    webView.load(config.request(for: lastURL))
                } else {
                    // The current history item, pushState entries included,
                    // with the back stack still behind it.
                    webView.reload()
                }
            case .giveUp:
                print("Craft: the page's content process died \(recoveryBudget.attempts) times in a minute; showing the offline page")
                if CraftHybrid.shared.webIsVisible { CraftChrome.shared.hideSplash() }
                showOfflinePage(in: webView)
            }
        }

        /// The bundled page (`dist/index.html`), which for an app whose page
        /// is remote is the offline page with its Retry.
        private func showOfflinePage(in webView: WKWebView) {
            if config.devServerURL != nil { loadedBundledFallback = true }
            loadBundledPage(in: webView)
            retryHiddenFallbackLater()
        }

        /// Whether Info.plist declares WKAppBoundDomains.
        private static let declaresAppBoundDomains: Bool = {
            (Bundle.main.object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String])?.isEmpty == false
        }()

        /// The bundled page, in place of the app's remote one.
        ///
        /// An app that declares app-bound domains cannot navigate from one of
        /// them to `craft://app`: WebKit ignores the load ("attempting to
        /// navigate away from an app-bound domain or navigate after using
        /// restricted APIs"), whether or not navigations are limited to them,
        /// because the bridge's scripts and message handlers count as those
        /// APIs. The fallback then left a blank page where the offline page
        /// should have been. So such an app gets the bundled index as a page
        /// of the remote origin itself (`loadHTMLString` with the remote as
        /// its base URL): an app-bound navigation, with the bridge, and a
        /// Retry the message handlers trust. It must be self-contained, as the
        /// generated offline page is; an app that bundles a whole site as its
        /// fallback and declares app-bound domains gets only its index.
        private func loadBundledPage(in webView: WKWebView) {
            pendingFallbackRecovery = nil
            if Self.declaresAppBoundDomains,
               let remote = config.devServerURL.flatMap(URL.init(string:)),
               let html = BundledAssetSchemeHandler.bundledIndexHTML() {
                webView.loadHTMLString(html, baseURL: remote)
                return
            }
            guard let bundledURL = URL(string: "craft://app/index.html") else { return }
            webView.load(URLRequest(url: bundledURL))
        }

        // MARK: - Lifecycle

        @objc private func appDidEnterBackground(_ notification: Notification) {
            backgroundedAt = Date()
            saveInteractionState()
            disarmShakeGesture()
            #if CRAFT_PERMISSION_MOTION
            if isMotionUpdating {
                motionManager?.stopDeviceMotionUpdates()
                motionPausedForBackground = true
            }
            #endif
        }

        @objc private func appDidReceiveMemoryWarning(_ notification: Notification) {
            sendToWeb("craftMemoryWarning", data: [:])
        }

        /// Where the person was, kept so a launch after iOS ended the app in
        /// the background comes back to the same screen, as native apps do.
        /// WKWebView's `interactionState` (iOS 15) is its back-forward list
        /// with the current page and scroll position, as opaque data.
        ///
        /// Not saved for the offline page or anything outside the app's own
        /// origins, and only restored into the same build: a new build may
        /// have moved the screen it pointed at.
        private static var interactionStateFile: URL? {
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
                .appendingPathComponent("craft-interaction-state.data")
        }
        private static let interactionStateBuildKey = "craft.interactionState.build"

        private static var currentBuild: String {
            let info = Bundle.main.infoDictionary
            return "\(info?["CFBundleShortVersionString"] as? String ?? "")+\(info?["CFBundleVersion"] as? String ?? "")"
        }

        private func saveInteractionState() {
            guard #available(iOS 15.0, *), let webView, let file = Self.interactionStateFile else { return }
            guard isTrustedURL(webView.url), !loadedBundledFallback, pendingFallbackRecovery == nil,
                  let state = webView.interactionState as? Data else {
                try? FileManager.default.removeItem(at: file)
                return
            }
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try state.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                UserDefaults.standard.set(Self.currentBuild, forKey: Self.interactionStateBuildKey)
            } catch {
                print("Craft: could not keep the page's place: \(error)")
            }
        }

        /// True when a saved place was handed to the web view to load.
        func restoreInteractionState(into webView: WKWebView) -> Bool {
            // A hybrid app that opens on a native screen loads the page at
            // that screen's path, never where the page was left: the native
            // screen is the start.
            guard !CraftHybrid.shared.startsNative else { return false }
            guard #available(iOS 15.0, *), let file = Self.interactionStateFile,
                  UserDefaults.standard.string(forKey: Self.interactionStateBuildKey) == Self.currentBuild,
                  let state = try? Data(contentsOf: file) else { return false }
            // Used once: if the restored page is what brings the app down,
            // the next launch starts clean rather than looping on it.
            try? FileManager.default.removeItem(at: file)
            webView.interactionState = state
            return true
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            // The navigation never replaced the page, so the page that was
            // ready still is. Without this, events stayed queued for the rest
            // of its life after one cancelled tap.
            if documentReady {
                DeepLinkManager.shared.setReady()
                CraftEventManager.shared.setReady()
            }
            let failedFallbackRecovery = finishPendingFallbackRecovery(navigation)
            fallBackIfUnreachable(webView, after: error)
            if failedFallbackRecovery, !loadedBundledFallback {
                loadedBundledFallback = true
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            _ = finishPendingFallbackRecovery(navigation)
            fallBackIfUnreachable(webView, after: error)
        }

        private func finishPendingFallbackRecovery(_ navigation: WKNavigation?) -> Bool {
            guard let pending = pendingFallbackRecovery, navigation == nil || navigation === pending else { return false }
            pendingFallbackRecovery = nil
            return true
        }

        /// Both used to fall back on *any* error, -999 included, so a second
        /// tap before the first page committed ended the session on the bundle.
        private func fallBackIfUnreachable(_ webView: WKWebView, after error: Error) {
            guard CraftLoadFailure.isUnreachable(error) else { return }
            loadBundledFallback(in: webView)
        }

        private func loadBundledFallback(in webView: WKWebView) {
            guard !loadedBundledFallback, config.devServerURL != nil else { return }
            loadedBundledFallback = true
            loadBundledPage(in: webView)
            retryHiddenFallbackLater()
        }

        /// The offline page behind a hybrid app's native screen.
        ///
        /// Nobody sees its Retry there, and the page still has work to do
        /// behind the screen: sending a signed-out person to sign in, keeping
        /// the shared sign-in and snapshots current. A launch whose first load
        /// timed out (a slow network, a server still starting) left the page
        /// on the offline copy until the app next came to the foreground, and
        /// a signed-out person on a native screen that waits for the page. So
        /// the shell tries the page again itself, backing off from 2 to 30
        /// seconds; once the web view is on screen, its Retry is the person's.
        private func retryHiddenFallbackLater() {
            guard loadedBundledFallback, CraftHybrid.shared.isEnabled, !CraftHybrid.shared.webIsVisible else { return }
            hiddenFallbackRetry?.cancel()
            let delay = min(30.0, 2.0 * pow(2.0, Double(min(hiddenFallbackRetries, 4))))
            hiddenFallbackRetries += 1
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.loadedBundledFallback, !CraftHybrid.shared.webIsVisible else { return }
                // In the background, coming back to the foreground retries.
                guard UIApplication.shared.applicationState == .active else { return }
                self.returnFromBundledFallback(because: "the page behind a native screen was on the offline page")
            }
            hiddenFallbackRetry = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }

        /// Leave the bundled copy for the remote origin again (#252).
        ///
        /// It used to be one-way for the life of the process, and the bundle
        /// cannot reach a frontend's API by relative path — so one dropped
        /// connection meant no API until the app was killed.
        ///
        /// Called when connectivity comes back and when the app returns to the
        /// foreground, never on every path update. If the remote is still out
        /// of reach, the load fails with a connectivity error and falls back
        /// again: one round trip per trigger, not a loop.
        private func returnFromBundledFallback(because reason: String) {
            guard loadedBundledFallback,
                  let webView,
                  let remote = config.devServerURL.flatMap(URL.init(string:)) else { return }
            loadedBundledFallback = false
            print("Craft: \(reason); loading \(remote) again instead of the bundled copy")
            pendingFallbackRecovery = webView.load(config.recoveryRequest(for: remote))
        }

        @objc private func appWillEnterForeground(_ notification: Notification) {
            armShakeGesture()
            #if CRAFT_PERMISSION_MOTION
            if motionPausedForBackground {
                motionPausedForBackground = false
                if isMotionUpdating {
                    beginMotionUpdates(intervalMs: motionIntervalMs)
                }
            }
            #endif
            if recoverOnForeground, let webView {
                // The page is about to be rebuilt; there is no one to resume.
                backgroundedAt = nil
                recoverFromTerminatedContent(webView)
                return
            }
            if let backgroundedAt {
                self.backgroundedAt = nil
                sendToWeb("craftResume", data: ["backgroundedMs": Int(Date().timeIntervalSince(backgroundedAt) * 1000)])
            }
            returnFromBundledFallback(because: "the app returned to the foreground")
        }

        /// Load the app's own page again, now, because someone asked.
        ///
        /// Unlike `returnFromBundledFallback` it does not wait for a trigger
        /// and works from any page. If the remote is still out of reach the
        /// load fails as unreachable and the bundled copy comes back.
        private func retryRemote() {
            guard let webView else { return }
            recoveryBudget.reset()
            guard let remote = config.devServerURL.flatMap(URL.init(string:)) else {
                webView.reload()
                return
            }
            let recoveringFallback = loadedBundledFallback || pendingFallbackRecovery != nil
            loadedBundledFallback = false
            let request = recoveringFallback ? config.recoveryRequest(for: remote) : config.request(for: remote)
            let navigation = webView.load(request)
            pendingFallbackRecovery = recoveringFallback ? navigation : nil
        }

        /// Load `path` on the app's own origin afresh: for a hybrid app whose
        /// page cannot navigate itself (still loading, or the offline page).
        func loadAppPath(_ path: String) {
            guard let webView else { return }
            guard let remote = config.devServerURL.flatMap(URL.init(string:)),
                  let url = URL(string: path, relativeTo: remote)?.absoluteURL else {
                if let bundled = URL(string: "craft://app\(path)") { webView.load(URLRequest(url: bundled)) }
                return
            }
            let recoveringFallback = loadedBundledFallback || pendingFallbackRecovery != nil
            loadedBundledFallback = false
            let request = recoveringFallback ? config.recoveryRequest(for: url) : config.request(for: url)
            let navigation = webView.load(request)
            pendingFallbackRecovery = recoveringFallback ? navigation : nil
        }

        fileprivate func isTrustedURL(_ url: URL?) -> Bool {
            guard let url = url else { return false }
            if url.isFileURL {
                let bundlePrefix = URL(fileURLWithPath: Bundle.main.bundlePath).standardizedFileURL.path + "/"
                return url.standardizedFileURL.path.hasPrefix(bundlePrefix)
            }
            return isTrustedOrigin(scheme: url.scheme ?? "", host: url.host ?? "", port: url.port ?? 0)
        }

        /// The single answer to "may this origin reach native?".
        ///
        /// The bundled app is served from craft://app by
        /// `BundledAssetSchemeHandler`, and it is the only content a generated
        /// app loads when no dev server is configured. That origin used to be
        /// trusted for *navigation* only: `isTrustedURL` carried the clause,
        /// while the `userContentController` guard called this function
        /// directly and fell through to the https/localhost check. So every
        /// bridge call from the app's own page was answered with
        ///
        ///     Blocked Craft bridge message from untrusted origin: craft://app
        ///
        /// and its promise never settled — the whole native surface was dead
        /// in the default configuration, which is the one every generated app
        /// ships with. Two guards that had to agree, and did not. There is one
        /// now, and `scripts/mobile-e2e.ts` runs a real round trip on a booted
        /// simulator so a future hardening pass cannot quietly take the bridge
        /// away again.
        /// Whether a message from this origin may drive the app's chrome.
        func trusts(_ origin: WKSecurityOrigin) -> Bool {
            isTrustedOrigin(scheme: origin.protocol, host: origin.host, port: origin.port)
        }

        private func isTrustedOrigin(scheme: String, host: String, port: Int) -> Bool {
            if scheme == "craft" && host == "app" { return true }
            guard scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host)) else { return false }
            let defaultPort = scheme == "https" ? 443 : 80
            let normalizedPort = port == 0 ? defaultPort : port
            let origin = "\(scheme)://\(host)\(normalizedPort == defaultPort ? "" : ":\(normalizedPort)")"
            var allowed = Set(config.trustedOrigins)
            if let devServerURL = config.devServerURL,
               let components = URLComponents(string: devServerURL),
               let configuredHost = components.host,
               let configuredScheme = components.scheme {
                let configuredPort = components.port ?? (configuredScheme == "https" ? 443 : 80)
                allowed.insert("\(configuredScheme)://\(configuredHost)\(configuredPort == (configuredScheme == "https" ? 443 : 80) ? "" : ":\(configuredPort)")")
            }
            return allowed.contains(origin)
        }

        /// Raise the seed to cover an id the page has just used.
        ///
        /// Every call the page makes arrives here first, including the ones
        /// Zig serves, so this sees the whole range a load hands out.
        private func noteCallbackId(_ callbackId: String?) {
            guard let callbackId, callbackId.hasPrefix("cb_"),
                  let drawn = Int(callbackId.dropFirst(3)) else { return }
            if drawn > highestCallbackId { highestCallbackId = drawn }
        }

        /// Hand the coordinator the web view it serves, as soon as it exists.
        func attach(_ webView: WKWebView) {
            self.webView = webView
            if !keyboardAccessoryVisible { CraftKeyboardAccessory.setVisible(false, in: webView) }
        }

        /// Every script the page gets before its own first byte runs, in order.
        ///
        /// The bridge used to be evaluated in `didFinish`: after every image,
        /// font and script of the page had loaded, on every navigation, as
        /// some 1800 lines of fresh source each time. A page could not reach
        /// `window.craft` while it was starting, which is when it most wants
        /// to, and everything native tried to tell it before then was lost.
        /// As document-start user scripts it exists before any of the page's
        /// own code, and WebKit installs it for each document itself.
        ///
        /// Called at creation and again before each main-frame navigation,
        /// because the bridge carries the callback seed (#226) and a seed
        /// fixed at creation would repeat ids across reloads.
        func installUserScripts(into controller: WKUserContentController) {
            controller.removeAllUserScripts()
            // From the first byte, so the page's CSS knows before it paints
            // that the shell draws the tab bar, and does not draw its own for
            // a frame.
            controller.addUserScript(WKUserScript(source: "document.documentElement.setAttribute('data-craft-chrome','ios')", injectionTime: .atDocumentStart, forMainFrameOnly: true))
            #if DEBUG
            controller.addUserScript(WKUserScript(source: PageConsoleRelay.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            #endif
            controller.addUserScript(WKUserScript(source: CraftChrome.paintScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            controller.addUserScript(WKUserScript(source: CraftPageAppearance.script(appearanceSnapshot(), announce: false), injectionTime: .atDocumentStart, forMainFrameOnly: true))
            if config.disableZoom != false {
                controller.addUserScript(WKUserScript(source: CraftConfig.viewportScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            }
            controller.addUserScript(WKUserScript(source: bridgeScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
            if CraftHybrid.shared.isEnabled {
                controller.addUserScript(WKUserScript(source: CraftHybrid.shared.pageScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
            }
        }

        private func appearanceSnapshot() -> [String: Any] {
            CraftPageAppearance.snapshot(style: webView?.traitCollection.userInterfaceStyle ?? UITraitCollection.current.userInterfaceStyle)
        }

        /// Text size, Reduce Motion, Reduce Transparency or Light/Dark changed:
        /// the page gets the new values and a `craftAppearance` event.
        @objc private func appearanceChanged(_ notification: Notification) {
            DispatchQueue.main.async { [weak self] in
                guard let self, let webView = self.webView else { return }
                webView.evaluateJavaScript(CraftPageAppearance.script(self.appearanceSnapshot(), announce: true), completionHandler: nil)
            }
        }

        /// The page announced the bridge (`craftReady`): from here it can be
        /// told things. Whatever arrived while it could not be is delivered now.
        private func pageBecameReady() {
            documentReady = true
            DeepLinkManager.shared.setReady()
            CraftEventManager.shared.setReady()
        }

        /// The origins the bridge script installs itself in, as the page
        /// spells them (`location.protocol + '//' + location.host`). The same
        /// set `isTrustedOrigin` answers for; the message handlers still check
        /// every message, so this only keeps the bridge out of pages that
        /// could not use it.
        private func trustedPageOrigins() -> [String] {
            var origins = config.trustedOrigins
            if let devServerURL = config.devServerURL,
               let components = URLComponents(string: devServerURL),
               let host = components.host,
               let scheme = components.scheme {
                let defaultPort = scheme == "https" ? 443 : 80
                let port = components.port ?? defaultPort
                origins.append("\(scheme)://\(host)\(port == defaultPort ? "" : ":\(port)")")
            }
            return origins.compactMap { origin in
                guard let url = URL(string: origin), let scheme = url.scheme, let host = url.host else { return nil }
                guard scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host)) else { return nil }
                let defaultPort = scheme == "https" ? 443 : 80
                let port = url.port ?? defaultPort
                let shownHost = host.contains(":") ? "[\(host)]" : host
                return "\(scheme)://\(shownHost)\(port == defaultPort ? "" : ":\(port)")"
            }
        }

        /// The bridge, as the source the page runs. Only in a trusted page:
        /// the check is the first thing it does.
        func bridgeScript() -> String {
            var biometricAvailable = false
            #if CRAFT_PERMISSION_BIOMETRIC
            let laContext = LAContext()
            if laContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
                biometricAvailable = true
            }
            #endif

            #if CRAFT_FEATURE_CRASH_REPORTING
            let crashReporterEnabled = CraftCrashReporter.shared.enabled
            #else
            let crashReporterEnabled = false
            #endif
            let script = """
            window.craft = {
                platform: 'ios',
                capabilities: {
                    haptics: \(config.enableHaptics),
                    speechRecognition: \(config.enableSpeechRecognition),
                    share: \(config.enableShare),
                    camera: \(config.enableCamera),
                    biometric: \(biometricAvailable && config.enableBiometric),
                    pushNotifications: \(config.enablePushNotifications),
                    secureStorage: \(config.enableSecureStorage),
                    storage: true,
                    storageSetIfAbsent: true,
                    storageCompareAndSet: true,
                    geolocation: \(config.enableGeolocation),
                    crypto: true,
                    locationRecordingOwnership: \(config.enableGeolocation && CraftZigRuntime.supportsRecordingOwnership),
                    locationRecordingIntentIdentity: \(config.enableGeolocation && CraftZigRuntime.supportsRecordingIntentIdentity),
                    locationRecordingPowerMode: \(config.enableGeolocation && CraftZigRuntime.supportsRecordingPowerMode),
                    backgroundLocation: \(config.enableBackgroundLocation),
                    healthKit: \(config.enableHealthKit),
                    liveActivities: \(config.enableLiveActivities),
                    watchConnectivity: true,
                    clipboard: \(config.enableClipboard),
                    contacts: \(config.enableContacts),
                    calendar: \(config.enableCalendar),
                    localNotifications: \(config.enableLocalNotifications),
                    inAppPurchase: \(config.enableInAppPurchase),
                    keepAwake: \(config.enableKeepAwake),
                    orientationLock: \(config.enableOrientationLock),
                    deepLinks: \(config.enableDeepLinks),
                    flashlight: true,
                    brightness: true,
                    music: \(config.enableAppleMusic),
                    heartRate: \(config.enableHeartRate),
                    heartRateRecordingOwnership: \(config.enableHeartRate),
                    heartRateRecordingIntentIdentity: \(config.enableHeartRate),
                    scheduledWorkouts: \(config.enableScheduledWorkouts),
                    speech: true,
                    crashReporter: \(crashReporterEnabled),
                    network: true,
                    deviceInfo: true,
                    badge: true,
                    appReview: true
                },

                _callbacks: {},
                // Not 0: an id must not repeat one an earlier load of this
                // page is still waiting on an answer for (#226).
                _callbackId: \(highestCallbackId),

                _createCallback: function() {
                    var id = 'cb_' + (++this._callbackId);
                    var self = this;
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                        setTimeout(function() {
                            if (self._callbacks[id]) {
                                reject(new Error('Timeout'));
                                delete self._callbacks[id];
                            }
                        }, 30000);
                    }).finally(function() {
                        return id;
                    });
                },

                _resolveCallback: function(id, result) {
                    if (this._callbacks[id]) {
                        this._callbacks[id].resolve(result);
                        delete this._callbacks[id];
                    }
                },

                _rejectCallback: function(id, error, code) {
                    if (this._callbacks[id]) {
                        var err = new Error(error);
                        err.code = code || 'CRAFT_ERROR';
                        err.bridge = true;
                        this._callbacks[id].reject(err);
                        delete this._callbacks[id];
                        // Store last error for debugging
                        this._lastError = {
                            message: error,
                            code: code || 'CRAFT_ERROR',
                            timestamp: Date.now(),
                            stack: null
                        };
                        // Dispatch global error event if debug mode
                        if (this._debug) {
                            window.dispatchEvent(new CustomEvent('craftError', {detail: this._lastError}));
                        }
                        // Store in error history
                        this._errorHistory.push(this._lastError);
                        if (this._errorHistory.length > 50) this._errorHistory.shift();
                    }
                },

                // Enhanced reject with native stack trace
                _rejectCallbackWithStack: function(id, error, code, nativeStack) {
                    if (this._callbacks[id]) {
                        var err = new Error(error);
                        err.code = code || 'CRAFT_ERROR';
                        err.bridge = true;
                        err.nativeStack = nativeStack;
                        this._callbacks[id].reject(err);
                        delete this._callbacks[id];
                        // Store last error with native stack
                        this._lastError = {
                            message: error,
                            code: code || 'CRAFT_ERROR',
                            timestamp: Date.now(),
                            nativeStack: nativeStack,
                            jsStack: new Error().stack
                        };
                        if (this._debug) {
                            window.dispatchEvent(new CustomEvent('craftError', {detail: this._lastError}));
                            console.error('[Craft Error]', code, error, '\\nNative:', nativeStack);
                        }
                        this._errorHistory.push(this._lastError);
                        if (this._errorHistory.length > 50) this._errorHistory.shift();
                    }
                },

                // Debug mode
                _debug: false,
                _lastError: null,
                _errorHistory: [],
                _callLog: [],
                _networkLog: [],
                _consoleLog: [],
                _originalConsole: null,

                // Error code mappings for user-friendly messages
                _errorMessages: {
                    'PERMISSION_DENIED': 'Permission was denied. Please grant access in Settings.',
                    'NOT_AVAILABLE': 'This feature is not available on this device.',
                    'CANCELLED': 'The operation was cancelled by the user.',
                    'NETWORK_ERROR': 'A network error occurred. Please check your connection.',
                    'TIMEOUT': 'The operation timed out. Please try again.',
                    'INVALID_PARAMS': 'Invalid parameters provided.',
                    'NOT_FOUND': 'The requested resource was not found.',
                    'AUTH_FAILED': 'Authentication failed.',
                    'STORAGE_FULL': 'Storage is full. Please free up space.',
                    'CRAFT_ERROR': 'An unexpected error occurred.'
                },

                // Get user-friendly error message
                getErrorMessage: function(code) {
                    return this._errorMessages[code] || this._errorMessages['CRAFT_ERROR'];
                },

                // Get error history
                getErrorHistory: function() {
                    return this._errorHistory.slice();
                },

                // Clear error history
                clearErrorHistory: function() {
                    this._errorHistory = [];
                    this._lastError = null;
                },

                // Enable/disable debug mode
                setDebugMode: function(enabled) {
                    this._debug = enabled;
                    if (enabled) {
                        this._callLog = [];
                        this._networkLog = [];
                        this._setupConsoleCapture();
                        this._setupNetworkInspector();
                        console.log('[Craft] Debug mode enabled');
                    } else {
                        this._restoreConsole();
                    }
                },

                // Setup console capture
                _setupConsoleCapture: function() {
                    if (this._originalConsole) return; // Already setup
                    var self = this;
                    this._originalConsole = {
                        log: console.log,
                        warn: console.warn,
                        error: console.error,
                        info: console.info,
                        debug: console.debug
                    };
                    ['log', 'warn', 'error', 'info', 'debug'].forEach(function(level) {
                        console[level] = function() {
                            var args = Array.prototype.slice.call(arguments);
                            self._consoleLog.push({
                                level: level,
                                args: args.map(function(a) {
                                    try { return typeof a === 'object' ? JSON.stringify(a) : String(a); }
                                    catch(e) { return String(a); }
                                }),
                                timestamp: Date.now()
                            });
                            if (self._consoleLog.length > 200) self._consoleLog.shift();
                            self._originalConsole[level].apply(console, arguments);
                        };
                    });
                },

                // Restore original console
                _restoreConsole: function() {
                    if (!this._originalConsole) return;
                    console.log = this._originalConsole.log;
                    console.warn = this._originalConsole.warn;
                    console.error = this._originalConsole.error;
                    console.info = this._originalConsole.info;
                    console.debug = this._originalConsole.debug;
                    this._originalConsole = null;
                },

                // Setup network inspector
                _setupNetworkInspector: function() {
                    var self = this;
                    if (window._craftNetworkSetup) return;
                    window._craftNetworkSetup = true;

                    // Intercept fetch
                    var originalFetch = window.fetch;
                    window.fetch = function(url, options) {
                        var startTime = Date.now();
                        var entry = {
                            type: 'fetch',
                            url: typeof url === 'string' ? url : url.url,
                            method: (options && options.method) || 'GET',
                            startTime: startTime,
                            status: null,
                            duration: null
                        };
                        self._networkLog.push(entry);
                        if (self._networkLog.length > 100) self._networkLog.shift();

                        return originalFetch.apply(window, arguments).then(function(response) {
                            entry.status = response.status;
                            entry.duration = Date.now() - startTime;
                            return response;
                        }).catch(function(err) {
                            entry.status = 'error';
                            entry.error = err.message;
                            entry.duration = Date.now() - startTime;
                            throw err;
                        });
                    };

                    // Intercept XMLHttpRequest
                    var OriginalXHR = window.XMLHttpRequest;
                    window.XMLHttpRequest = function() {
                        var xhr = new OriginalXHR();
                        var entry = { type: 'xhr', url: '', method: '', startTime: null, status: null, duration: null };

                        var originalOpen = xhr.open;
                        xhr.open = function(method, url) {
                            entry.method = method;
                            entry.url = url;
                            return originalOpen.apply(xhr, arguments);
                        };

                        var originalSend = xhr.send;
                        xhr.send = function() {
                            entry.startTime = Date.now();
                            self._networkLog.push(entry);
                            if (self._networkLog.length > 100) self._networkLog.shift();

                            xhr.addEventListener('loadend', function() {
                                entry.status = xhr.status;
                                entry.duration = Date.now() - entry.startTime;
                            });
                            return originalSend.apply(xhr, arguments);
                        };
                        return xhr;
                    };
                },

                // Get console log
                getConsoleLog: function() {
                    return this._consoleLog.slice();
                },

                // Clear console log
                clearConsoleLog: function() {
                    this._consoleLog = [];
                },

                // Get network log
                getNetworkLog: function() {
                    return this._networkLog.slice();
                },

                // Clear network log
                clearNetworkLog: function() {
                    this._networkLog = [];
                },

                // Get last error details
                getLastError: function() {
                    return this._lastError;
                },

                // Get call log (when debug mode is on)
                getCallLog: function() {
                    return this._callLog;
                },

                // Clear call log
                clearCallLog: function() {
                    this._callLog = [];
                },

                // Get full debug report
                getDebugReport: function() {
                    return {
                        enabled: this._debug,
                        lastError: this._lastError,
                        errorHistory: this._errorHistory.slice(-10),
                        callLog: this._callLog.slice(-20),
                        networkLog: this._networkLog.slice(-20),
                        consoleLog: this._consoleLog.slice(-50),
                        timestamp: Date.now()
                    };
                },

                // Internal: log bridge call
                _logCall: function(action, params) {
                    if (this._debug) {
                        var entry = {
                            action: action,
                            params: params,
                            timestamp: Date.now()
                        };
                        this._callLog.push(entry);
                        if (this._callLog.length > 100) this._callLog.shift();
                        console.log('[Craft] ' + action, params);
                    }
                },

                // Performance Profiling
                _profiling: false,
                _profilingData: null,
                _profilingCallTimings: [],

                startProfiling: function() {
                    this._profiling = true;
                    this._profilingData = {
                        startTime: Date.now(),
                        startMemory: null,
                        callTimings: [],
                        bridgeCalls: 0
                    };
                    this._profilingCallTimings = [];
                    // Request memory info from native
                    window.webkit.messageHandlers.craft.postMessage({action: 'getMemoryUsage', callbackId: '_profiling_start'});
                    console.log('[Craft] Profiling started');
                    return { started: true, timestamp: this._profilingData.startTime };
                },

                stopProfiling: function() {
                    var self = this;
                    if (!this._profiling || !this._profilingData) {
                        return Promise.resolve(null);
                    }
                    this._profiling = false;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'getMemoryUsage', callbackId: id});
                    return new Promise(function(resolve) {
                        self._callbacks[id] = {
                            resolve: function(memory) {
                                var report = {
                                    duration: Date.now() - self._profilingData.startTime,
                                    bridgeCalls: self._profilingCallTimings.length,
                                    callTimings: self._profilingCallTimings,
                                    memory: {
                                        start: self._profilingData.startMemory,
                                        end: memory
                                    },
                                    avgCallTime: self._profilingCallTimings.length > 0
                                        ? self._profilingCallTimings.reduce(function(a, b) { return a + b.duration; }, 0) / self._profilingCallTimings.length
                                        : 0
                                };
                                self._profilingData = null;
                                console.log('[Craft] Profiling stopped', report);
                                resolve(report);
                            },
                            reject: function() { resolve(null); }
                        };
                    });
                },

                _recordCallTiming: function(action, startTime, endTime) {
                    if (this._profiling) {
                        this._profilingCallTimings.push({
                            action: action,
                            startTime: startTime,
                            endTime: endTime,
                            duration: endTime - startTime
                        });
                    }
                },

                getProfilingData: function() {
                    if (!this._profilingData) return null;
                    return {
                        running: this._profiling,
                        duration: Date.now() - this._profilingData.startTime,
                        bridgeCalls: this._profilingCallTimings.length,
                        callTimings: this._profilingCallTimings
                    };
                },

                // Flat SDK compatibility methods. The native dispatcher already
                // owns these actions; keep the public CraftBridge shape callable
                // while the versioned API below provides the namespaced form.
                scanNFC: function() {
                    return this._invoke('scanNFC');
                },
                scanQRCode: function() {
                    return this._invoke('scanQRCode');
                },
                takeScreenshot: function() {
                    return this._invoke('takeScreenshot');
                },
                startAudioRecording: function() {
                    return this._invoke('startAudioRecording');
                },
                stopAudioRecording: function() {
                    return this._invoke('stopAudioRecording');
                },
                startVideoRecording: function() {
                    return this._invoke('startVideoRecording');
                },
                pickFile: function(types) {
                    return this._invoke('pickFile', {types: types || []});
                },
                downloadFile: function(url, filename) {
                    return this._invoke('downloadFile', {url: url, filename: filename});
                },
                saveFile: function(data, filename, mimeType) {
                    return this._invoke('saveFile', {data: data, filename: filename, mimeType: mimeType});
                },
                startMotionUpdates: function() {
                    return this._invoke('startMotionUpdates');
                },
                stopMotionUpdates: function() {
                    return this._invoke('stopMotionUpdates');
                },
                getCurrentPosition: function() {
                    return this.geolocation.getCurrentPosition({});
                },
                watchPosition: function(callback) {
                    return this.location.watchPosition(callback);
                },
                clearWatch: function(watchId) {
                    return this.location.clearWatch(watchId);
                },
                getContacts: function() {
                    return this._invoke('getContacts');
                },
                addContact: function(contact) {
                    return this._invoke('addContact', {contact: contact});
                },
                getCalendarEvents: function(startDate, endDate) {
                    return this._invoke('getCalendarEvents', {startDate: startDate, endDate: endDate});
                },
                createCalendarEvent: function(event) {
                    return this._invoke('createCalendarEvent', {event: event});
                },
                deleteCalendarEvent: function(eventId) {
                    return this._invoke('deleteCalendarEvent', {eventId: eventId});
                },
                scheduleNotification: function(notification) {
                    return this._invoke('scheduleNotification', {notification: notification});
                },
                cancelNotification: function(id) {
                    return this._invoke('cancelNotification', {id: id});
                },
                cancelAllNotifications: function() {
                    return this._invoke('cancelAllNotifications');
                },
                getPendingNotifications: function() {
                    return this._invoke('getPendingNotifications');
                },
                getProducts: function(productIds) {
                    return this.iap.getProducts(productIds);
                },
                purchase: function(productId) {
                    return this.iap.purchase(productId);
                },
                restorePurchases: function() {
                    return this._invoke('restorePurchases');
                },
                // `nonce` is the SHA-256 of a one-time value the page keeps;
                // Apple writes it into the identity token, so the server can
                // tie the sign-in to that page. The answer carries Apple's
                // one-use authorizationCode for the server to redeem.
                signInWithApple: function(options) {
                    var nonce = options && typeof options.nonce === 'string' ? options.nonce : undefined;
                    return this._invoke('signInWithApple', nonce ? {nonce: nonce} : {});
                },
                signInWithGoogle: function() {
                    return Promise.reject(new Error('Google Sign-In is unavailable on iOS'));
                },
                startBluetoothScan: function() {
                    return this._invoke('startBluetoothScan');
                },
                stopBluetoothScan: function() {
                    return this._invoke('stopBluetoothScan');
                },
                requestHealthAuthorization: function(types) {
                    return this._invoke('requestHealthAuthorization', {types: types || []});
                },
                getHealthData: function(type, startDate, endDate) {
                    var start = startDate instanceof Date ? startDate.getTime() : startDate;
                    var end = endDate instanceof Date ? endDate.getTime() : endDate;
                    return this._invoke('getHealthData', {type: type, startDate: start, endDate: end});
                },
                requestFitnessAuthorization: function() {
                    return Promise.reject(new Error('Android fitness APIs are unavailable on iOS'));
                },
                getFitnessData: function() {
                    return Promise.reject(new Error('Android fitness APIs are unavailable on iOS'));
                },

                // Resolves true once UIKit has taken the haptic, and rejects
                // CAPABILITY_DISABLED when enableHaptics is off.
                haptic: function(style) {
                    var self = window.craft;
                    var id = 'cb_' + (++self._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'haptic', style: style || 'medium', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Resolves true once native has taken the request, not once
                // audio is flowing. What happens next (a prompt declined, no
                // recognizer, a transcript) still arrives as craftSpeech*
                // events, because none of it is known when this answers.
                startListening: function() {
                    var self = window.craft;
                    var id = 'cb_' + (++self._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'startListening', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                stopListening: function() {
                    var self = window.craft;
                    var id = 'cb_' + (++self._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'stopListening', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                share: function(text) {
                    return this._share({text: text});
                },

                // Both share entry points come through here, because the
                // native side answers them the same way: `true` when the
                // person finished an activity, `false` when they dismissed
                // the sheet, a rejection when sharing is disabled or there is
                // nothing to share. The flat `share` used to post with no
                // callbackId, so every one of those answers stopped at the nil
                // guard in resolveCallback and the page got `undefined`.
                //
                // No timeout, unlike `_invoke`'s thirty seconds. The sheet
                // waits on a person, and someone slower than that to pick an
                // app would be told the share failed while it was still on
                // screen, with the real answer then dropped.
                _share: function(payload) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage(Object.assign({}, payload, {action: 'share', callbackId: id}));
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                openCamera: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'openCamera', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                pickImage: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'pickImage', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                authenticate: function(reason) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'authenticate', reason: reason, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                registerPush: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'registerPush', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                secureStore: {
                    set: function(key, value) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'secureSet', key: key, value: value, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    get: function(key) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'secureGet', key: key, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    remove: function(key) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'secureRemove', key: key, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Geolocation
                geolocation: {
                    getCurrentPosition: function(options) {
                        options = options || {};
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        var requestedTimeout = Number(options.timeout);
                        var timeoutMs = Number.isFinite(requestedTimeout) && requestedTimeout >= 0
                            ? Math.min(requestedTimeout, 2147483647)
                            : 30000;
                        return new Promise(function(resolve, reject) {
                            var timeout;
                            self._callbacks[id] = {
                                resolve: function(value) { clearTimeout(timeout); resolve(value); },
                                reject: function(error) {
                                    clearTimeout(timeout);
                                    var locationErrorCode = error && ({
                                        'PERMISSION_DENIED': 1,
                                        'POSITION_UNAVAILABLE': 2,
                                        'NATIVE_CALL_FAILED': 2,
                                        'TIMEOUT': 3,
                                        'LOCATION_TIMEOUT': 3
                                    })[error.code];
                                    if (locationErrorCode) {
                                        error.name = 'GeolocationPositionError';
                                        error.code = locationErrorCode;
                                    }
                                    reject(error);
                                }
                            };
                            timeout = setTimeout(function() {
                                if (!self._callbacks[id]) return;
                                delete self._callbacks[id];
                                var error = new Error('Location request timed out after ' + timeoutMs + 'ms');
                                error.name = 'GeolocationPositionError';
                                error.code = 3;
                                error.bridge = true;
                                reject(error);
                            }, timeoutMs);
                            try {
                                window.webkit.messageHandlers.craft.postMessage({
                                    action: 'getCurrentPosition',
                                    callbackId: id,
                                    enableHighAccuracy: options.enableHighAccuracy === true,
                                    timeout: timeoutMs,
                                    maximumAge: Number.isFinite(Number(options.maximumAge))
                                        ? Math.max(0, Number(options.maximumAge))
                                        : 0
                                });
                            } catch (error) {
                                clearTimeout(timeout);
                                delete self._callbacks[id];
                                reject(error);
                            }
                        });
                    },
                    // Resolves true once updates have started, before any
                    // authorization answer. A later refusal arrives as a
                    // craftLocationError event.
                    watchPosition: function(callback) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.addEventListener('craftLocationUpdate', function(e) { callback(e.detail); });
                        window.webkit.messageHandlers.craft.postMessage({action: 'watchPosition', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    clearWatch: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clearWatch', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Clipboard
                clipboard: {
                    write: function(text) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clipboardWrite', text: text, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    read: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clipboardRead', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    writeImage: function(imageBase64) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clipboardWriteImage', imageBase64: imageBase64, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Device info
                getDeviceInfo: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'getDeviceInfo', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // App badge
                setBadge: function(count) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'setBadge', count: count, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                clearBadge: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'clearBadge', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Network
                getNetworkStatus: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'getNetworkStatus', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                onNetworkChange: function(callback) {
                    this.offNetworkChange();
                    this._networkChangeHandler = function(e) { callback(e.detail); };
                    window.addEventListener('craftNetworkChange', this._networkChangeHandler);
                },
                offNetworkChange: function() {
                    if (!this._networkChangeHandler) return;
                    window.removeEventListener('craftNetworkChange', this._networkChangeHandler);
                    this._networkChangeHandler = null;
                },

                // App review
                requestReview: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'requestReview', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Flashlight
                setFlashlight: function(enabled) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'setFlashlight', enabled: enabled, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {
                            resolve: function(value) { self._flashlightEnabled = enabled; resolve(value); },
                            reject: reject
                        };
                    });
                },
                toggleFlashlight: function() {
                    return this.setFlashlight(!this._flashlightEnabled);
                },

                // Vibrate
                vibrate: function(pattern) {
                    var self = window.craft;
                    var id = 'cb_' + (++self._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'vibrate', pattern: pattern, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Open URL
                openURL: function(url) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'openURL', url: url, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // App state
                getAppState: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'getAppState', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                onAppStateChange: function(callback) {
                    this.offAppStateChange();
                    this._appStateChangeHandler = function() {
                        callback(document.visibilityState === 'visible' ? 'active' : 'background');
                    };
                    document.addEventListener('visibilitychange', this._appStateChangeHandler);
                },
                offAppStateChange: function() {
                    if (!this._appStateChangeHandler) return;
                    document.removeEventListener('visibilitychange', this._appStateChangeHandler);
                    this._appStateChangeHandler = null;
                },

                // Contacts
                contacts: {
                    getAll: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getContacts', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    add: function(contact) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'addContact', contact: contact, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Calendar
                calendar: {
                    getEvents: function(startDate, endDate) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getCalendarEvents', startDate: startDate, endDate: endDate, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    createEvent: function(event) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'createCalendarEvent', event: event, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    deleteEvent: function(eventId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'deleteCalendarEvent', eventId: eventId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Local Notifications
                notifications: {
                    schedule: function(notification) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'scheduleNotification', notification: notification, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    cancel: function(notificationId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'cancelNotification', id: notificationId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    cancelAll: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'cancelAllNotifications', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    getPending: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getPendingNotifications', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // In-App Purchase
                iap: {
                    getProducts: function(productIds) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getProducts', productIds: productIds, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    purchase: function(productId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'purchase', productId: productId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    restore: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'restorePurchases', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Keep Awake
                setKeepAwake: function(enabled) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'setKeepAwake', enabled: enabled, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Screen brightness, 0 to 1. Each resolves with the level the
                // screen then reports.
                getBrightness: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'getBrightness', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                setBrightness: function(level) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'setBrightness', level: level, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Speech synthesis. speak() settles when the utterance ends:
                // true when it was spoken, false when something stopped it.
                // No timeout, because a long sentence at a slow rate can
                // outlast any deadline that would be fair to a short one.
                speech: {
                    speak: function(text, options) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        options = options || {};
                        window.webkit.messageHandlers.craft.postMessage({
                            action: 'speak',
                            text: text == null ? '' : String(text),
                            rate: typeof options.rate === 'number' ? options.rate : null,
                            language: typeof options.language === 'string' ? options.language : null,
                            interrupt: options.interrupt !== false,
                            callbackId: id
                        });
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    stop: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'stopSpeaking', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Crash and error reporting (CraftCrashReporter.swift). The
                // page's error SDK hands its events here, so they share the
                // app's on-disk outbox (sent when online), its session and the
                // device's own context. Each resolves at once: the work is a
                // file write, and the send happens later.
                crashReporter: {
                    _post: function(message) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        message.callbackId = id;
                        window.webkit.messageHandlers.craft.postMessage(message);
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    capture: function(event) {
                        return this._post({action: 'crashReporterCapture', event: event || {}});
                    },
                    setUser: function(id) {
                        return this._post({action: 'crashReporterSetUser', id: id == null ? null : String(id)});
                    },
                    addBreadcrumb: function(breadcrumb) {
                        return this._post({action: 'crashReporterAddBreadcrumb', breadcrumb: breadcrumb || {}});
                    },
                    flush: function() {
                        return this._post({action: 'crashReporterFlush'});
                    },
                    context: function() {
                        return this._post({action: 'crashReporterContext'});
                    }
                },

                // Orientation Lock
                lockOrientation: function(orientation) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'lockOrientation', orientation: orientation, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                unlockOrientation: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'unlockOrientation', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Deep Links
                onDeepLink: function(callback) {
                    return window.craft._subscribeDeepLinks(callback);
                },

                // Background Tasks
                backgroundTask: {
                    register: function(taskId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'registerBackgroundTask', taskId: taskId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    schedule: function(taskId, options) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        options = options || {};
                        window.webkit.messageHandlers.craft.postMessage({
                            action: 'scheduleBackgroundTask',
                            taskId: taskId,
                            delay: options.delay || 900,
                            requiresNetwork: options.requiresNetwork || false,
                            requiresCharging: options.requiresCharging || false,
                            callbackId: id
                        });
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    cancel: function(taskId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'cancelBackgroundTask', taskId: taskId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    cancelAll: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'cancelAllBackgroundTasks', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // PDF Viewer
                openPDF: function(source, page) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'openPDF', source: source, page: page || 0, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },
                closePDF: function() {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    window.webkit.messageHandlers.craft.postMessage({action: 'closePDF', callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // Contacts Picker
                pickContact: function(options) {
                    var self = this;
                    var id = 'cb_' + (++this._callbackId);
                    options = options || {};
                    window.webkit.messageHandlers.craft.postMessage({action: 'pickContact', multiple: options.multiple || false, callbackId: id});
                    return new Promise(function(resolve, reject) {
                        self._callbacks[id] = {resolve: resolve, reject: reject};
                    });
                },

                // App Shortcuts
                shortcuts: {
                    set: function(shortcuts) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'setShortcuts', shortcuts: shortcuts, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    clear: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clearShortcuts', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    onShortcut: function(callback) {
                        window.addEventListener('craftShortcut', function(e) { callback(e.detail); });
                    }
                },

                // Keychain Sharing
                sharedKeychain: {
                    set: function(key, value, group) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'setSharedItem', key: key, value: value, group: group || null, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    get: function(key, group) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getSharedItem', key: key, group: group || null, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    remove: function(key, group) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'removeSharedItem', key: key, group: group || null, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Local Auth Persistence
                authPersistence: {
                    enable: function(duration) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'setBiometricPersistence', enabled: true, duration: duration || 300, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    disable: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'setBiometricPersistence', enabled: false, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    check: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'checkBiometricPersistence', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    clear: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'clearBiometricPersistence', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // AR (ARKit)
                ar: {
                    start: function(options) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'startAR', options: options || {}, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    stop: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'stopAR', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    placeObject: function(model, position) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'placeARObject', model: model, position: position, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    removeObject: function(objectId) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'removeARObject', objectId: objectId, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    getPlanes: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getARPlanes', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    onPlaneDetected: function(callback) {
                        window.addEventListener('craftARPlane', function(e) { callback(e.detail); });
                    }
                },

                // ML (Core ML / Vision)
                ml: {
                    classifyImage: function(imageBase64) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'classifyImage', image: imageBase64, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    detectObjects: function(imageBase64) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'detectObjects', image: imageBase64, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    recognizeText: function(imageBase64) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'recognizeText', image: imageBase64, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Widgets (WidgetKit)
                widget: {
                    update: function(data) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'updateWidget', data: data, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    reload: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'reloadWidgets', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Siri Shortcuts
                siri: {
                    register: function(phrase, action) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        // `shortcutAction`, not `action`. This object had two
                        // keys called `action` — the message's own, and the
                        // shortcut's — and the later one wins, so every call
                        // arrived labelled with the shortcut's identifier
                        // instead of 'registerSiriShortcut'. No switch arm
                        // matched, nothing answered, and these wrappers park in
                        // `_callbacks` with no timeout: the promise never
                        // settled at all.
                        window.webkit.messageHandlers.craft.postMessage({action: 'registerSiriShortcut', phrase: phrase, shortcutAction: action, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    remove: function(action) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        // The same duplicate key as `register` above.
                        window.webkit.messageHandlers.craft.postMessage({action: 'removeSiriShortcut', shortcutAction: action, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    onInvoke: function(callback) {
                        window.addEventListener('craftSiriShortcut', function(e) { callback(e.detail); });
                    }
                },

                // Watch Connectivity
                watch: {
                    send: function(message) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'sendToWatch', message: message, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    updateContext: function(context) {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'updateWatchContext', context: context, callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    onMessage: function(callback) {
                        window.addEventListener('craftWatchMessage', function(e) { callback(e.detail); });
                    },
                    onReachabilityChange: function(callback) {
                        window.addEventListener('craftWatchReachability', function(e) { callback(e.detail); });
                    },
                    isReachable: function() {
                        var self = window.craft;
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'isWatchReachable', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    }
                },

                // Deep Links
                deepLinks: {
                    getInitialURL: function() {
                        var self = window.craft;
                        self._claimInitialDeepLink();
                        var id = 'cb_' + (++self._callbackId);
                        window.webkit.messageHandlers.craft.postMessage({action: 'getInitialURL', callbackId: id});
                        return new Promise(function(resolve, reject) {
                            self._callbacks[id] = {resolve: resolve, reject: reject};
                        });
                    },
                    onLink: function(callback) {
                        return window.craft._subscribeDeepLinks(callback);
                    }
                },

                // OTA Updates
                ota: {
                    _config: null,
                    _status: 'idle',

                    // OTA is not implemented natively. These five used to post
                    // to actions the switch below does not handle, and register
                    // a resolve/reject pair that nothing would ever call — they
                    // also bypassed _createCallback, which is what owns the 30s
                    // timeout, so the promises hung forever rather than
                    // rejecting. An immediate rejection is the honest answer:
                    // an app can catch it, where it could never catch a hang.
                    _unavailable: function(name) {
                        return Promise.reject(new Error(
                            'craft.ota.' + name + ' is not implemented on this platform'
                        ));
                    },
                    configure: function(options) {
                        this._config = options;
                        console.warn('[craft] ota.configure stored locally; OTA is not implemented natively');
                    },
                    checkForUpdate: function() {
                        return window.craft.ota._unavailable('checkForUpdate');
                    },
                    downloadUpdate: function(options) {
                        return window.craft.ota._unavailable('downloadUpdate');
                    },
                    applyUpdate: function() {
                        return window.craft.ota._unavailable('applyUpdate');
                    },
                    rollback: function() {
                        return window.craft.ota._unavailable('rollback');
                    },
                    getCurrentBundle: function() {
                        // This returns synchronously from stored data
                        return window.craft.ota._currentBundle || {
                            version: '1.0.0',
                            buildNumber: 1,
                            hash: '',
                            isOriginal: true,
                            installedAt: ''
                        };
                    },
                    onProgress: function(callback) {
                        throw new Error('craft.ota.onProgress is not implemented on this platform');
                    },
                    onStatusChange: function(callback) {
                        throw new Error('craft.ota.onStatusChange is not implemented on this platform');
                    }
                },

                log: function(msg) {
                    window.webkit.messageHandlers.craft.postMessage({action: 'log', message: msg});
                }
            };

            // Stable, versioned mobile contract consumed by craft-native/mobile.
            // Legacy flat methods remain available while every public SDK method
            // is routed through this nested contract.
            // Links that arrive before anything is listening (#198).
            //
            // The native side dispatches a link the moment this script has
            // run, and on a cold start that is the link the app was opened
            // with. No page code can have called onLink by then: onLink is
            // defined by this very script. So every such link was dispatched
            // to nobody, and a page that subscribes, rather than asking
            // getInitialURL, never learned how it was opened.
            //
            // Held here instead, and handed to the first subscriber on the
            // next turn, so an unsubscribe returned in the same tick still
            // applies. The launch link belongs to getInitialURL once the page
            // has called it, whether native has dispatched it yet or not, so a
            // page that does both in the same tick, in either order, gets it
            // once. That includes a craftReady handler, which runs before
            // native dispatches anything. A page that asks getInitialURL only
            // later, after an await, should skip `initial` in onLink.
            //
            // The same block runs on Android (#215), where this script can run
            // twice in one document, so its state lives on window.
            (function installDeepLinkReplay(craft) {
                var replay = window.__craftDeepLinkReplay;
                if (!replay) {
                    replay = window.__craftDeepLinkReplay = {undelivered: [], subscribed: false, initialClaimed: false};
                    window.addEventListener('craftDeepLink', function(e) {
                        if (!replay.subscribed && !claimed(e.detail)) replay.undelivered.push(e.detail);
                    });
                }
                function claimed(detail) {
                    return replay.initialClaimed && detail && detail.initial;
                }
                craft._subscribeDeepLinks = function(callback) {
                    var active = true;
                    var listener = function(e) { if (!claimed(e.detail)) callback(e.detail); };
                    window.addEventListener('craftDeepLink', listener);
                    if (!replay.subscribed) {
                        replay.subscribed = true;
                        setTimeout(function() {
                            var pending = replay.undelivered;
                            replay.undelivered = [];
                            if (!active) return;
                            pending.forEach(function(detail) { callback(detail); });
                        }, 0);
                    }
                    return function() {
                        active = false;
                        window.removeEventListener('craftDeepLink', listener);
                    };
                };
                craft._claimInitialDeepLink = function() {
                    replay.initialClaimed = true;
                    replay.undelivered = replay.undelivered.filter(function(detail) { return !(detail && detail.initial); });
                };
            })(window.craft);

            // A notification tap that arrived before anything subscribed.
            //
            // On a cold launch the tap is flushed the moment the bridge is
            // ready, and a page that wires its listener once its router has
            // hydrated — which is most single-page apps — was not listening
            // yet, so "open the thing this notification is about" opened the
            // home screen instead. Deep links hit the same wall (#198) and
            // are held the same way: state on window, so a second injection
            // into the same page does not start a fresh buffer, and the first
            // subscriber is handed whatever it missed.
            (function installNotificationTapReplay(craft) {
                var replay = window.__craftNotificationTapReplay;
                if (!replay) {
                    replay = window.__craftNotificationTapReplay = {undelivered: [], listeners: 0};
                    window.addEventListener('craftNotificationResponse', function(e) {
                        if (replay.listeners && !replay.undelivered.length) return;
                        if (replay.undelivered.length >= 32) replay.undelivered.shift();
                        replay.undelivered.push(e.detail);
                    });
                }
                craft._subscribeNotificationTaps = function(callback) {
                    var active = true;
                    var listener = function(e) {
                        if (!replay.undelivered.length) callback(e.detail);
                    };
                    replay.listeners += 1;
                    window.addEventListener('craftNotificationResponse', listener);
                    if (replay.undelivered.length) {
                        setTimeout(function() {
                            while (active && replay.undelivered.length) callback(replay.undelivered.shift());
                        }, 0);
                    }
                    return function() {
                        if (!active) return;
                        active = false;
                        replay.listeners -= 1;
                        window.removeEventListener('craftNotificationResponse', listener);
                    };
                };
                if (craft.notifications) {
                    craft.notifications.onTap = function(callback) {
                        return craft._subscribeNotificationTaps(callback);
                    };
                    // A notification that arrived while the page was open.
                    // Live only, with nothing held: it matters to a page that
                    // is running, and one that subscribes later has no use for
                    // an arrival it was not there to see.
                    craft.notifications.onReceive = function(callback) {
                        var listener = function(e) { callback(e.detail); };
                        window.addEventListener('craftNotificationReceived', listener);
                        return function() {
                            window.removeEventListener('craftNotificationReceived', listener);
                        };
                    };
                }
            })(window.craft);

            (function installCraftMobileContract(craft) {
                var legacyShare = craft.share.bind(craft);
                var legacyOpenCamera = craft.openCamera.bind(craft);
                var legacyPickImage = craft.pickImage.bind(craft);
                var legacyAuthenticate = craft.authenticate.bind(craft);
                var legacySecureStore = craft.secureStore;
                var legacyGeolocation = craft.geolocation;
                var legacyNotifications = craft.notifications;

                craft.contractVersion = '1.0.0';
                // Actions answered by a person, through a system sheet they
                // may take a minute to read. Thirty seconds of reading the
                // HealthKit sheet used to fail the call while the sheet was
                // still open; these wait for the answer instead.
                var personFacing = {
                    // getCredential waits on a face (#564).
                    biometricCredential: true,
                    requestHealthAuthorization: true,
                    musicRequestAuthorization: true,
                    heartRateRequestAuthorization: true,
                    scheduledWorkoutsRequestAuthorization: true,
                    requestPermission: true,
                    signInWithApple: true,
                    dialogAlert: true,
                    dialogConfirm: true,
                    dialogActionSheet: true,
                    contextMenuShow: true,
                    browserOpen: true
                };
                craft._invoke = function(action, payload) {
                    var recordingOptions = action === 'heartRate' && payload && ['startRecording', 'pauseRecording', 'resumeRecording', 'stopRecording', 'readRecording', 'getRecordingState', 'acknowledgeRecording'].indexOf(payload.method) !== -1
                        ? payload.options : ['startLocationRecording', 'setLocationRecordingPowerMode', 'pauseLocationRecording', 'resumeLocationRecording', 'stopLocationRecording', 'readLocationRecording', 'getLocationRecordingState', 'acknowledgeLocationRecording'].indexOf(action) !== -1 ? payload : null;
                    if (recordingOptions && Object.prototype.hasOwnProperty.call(recordingOptions, 'recordingId') &&
                        (typeof recordingOptions.recordingId !== 'string' || !recordingOptions.recordingId.trim())) {
                        var invalidStart = new Error('recordingId must be a nonempty recording ID');
                        invalidStart.code = 'INVALID_ARGUMENT';
                        return Promise.reject(invalidStart);
                    }
                    if (recordingOptions && Object.prototype.hasOwnProperty.call(recordingOptions, 'expectedId') &&
                        (typeof recordingOptions.expectedId !== 'string' || !recordingOptions.expectedId.trim())) {
                        var invalid = new Error('expectedId must be a nonempty recording ID');
                        invalid.code = 'INVALID_ARGUMENT';
                        return Promise.reject(invalid);
                    }
                    var self = craft;
                    var id = 'cb_' + (++self._callbackId);
                    var message = Object.assign({}, payload || {}, {action: action, callbackId: id});
                    window.webkit.messageHandlers.craft.postMessage(message);
                    return new Promise(function(resolve, reject) {
                        var timeout = personFacing[action] ? null : setTimeout(function() {
                            delete self._callbacks[id];
                            reject(new Error('Craft bridge timed out: ' + action));
                        }, 30000);
                        self._callbacks[id] = {
                            resolve: function(value) { if (timeout) clearTimeout(timeout); resolve(value); },
                            reject: function(error) { if (timeout) clearTimeout(timeout); reject(error); }
                        };
                    });
                };

                craft.device = {
                    getInfo: function() { return craft.getDeviceInfo(); },
                    getCapabilities: function() { return Promise.resolve(Object.assign({}, craft.capabilities)); }
                };
                craft.app = Object.assign(craft.app || {}, {
                    setAppearance: function(appearance) {
                        return craft._invoke('setAppearance', {appearance: appearance});
                    },
                    getAppearance: function() {
                        return craft._invoke('getAppearance', {});
                    },
                    setTintColor: function(color) {
                        return craft._invoke('setTintColor', {color: color === undefined ? null : color});
                    },
                    getTintColor: function() {
                        return craft._invoke('getTintColor', {});
                    }
                });
                // Feedback, as on Android and the web, where there is no
                // motor to fire: an app that left enableHaptics off gets
                // nothing played and a settled promise, so `await
                // haptics.selection()` in the middle of a flow does not stop
                // the flow. A native failure still rejects, and
                // craft.haptic() itself reports the refusal.
                function hapticFeedback(answer) {
                    return answer.then(function() {}, function(error) {
                        if (error && error.code === 'CAPABILITY_DISABLED') return;
                        throw error;
                    });
                }
                // Each kind reaches the generator UIKit has for it: a
                // notification plays the success, warning or error pattern
                // and a selection the picker's detent. Both used to be
                // impacts of some weight, which is not what either feels like.
                craft.haptics = {
                    impact: function(style) { return hapticFeedback(craft.haptic(style || 'medium')); },
                    notification: function(type) {
                        return hapticFeedback(craft.haptic(type === 'error' || type === 'warning' ? type : 'success'));
                    },
                    selection: function() { return hapticFeedback(craft.haptic('selection')); },
                    // Wakes the engine ahead of a haptic the page knows is
                    // coming, so it plays on the frame it is asked for.
                    prepare: function(kind) { return hapticFeedback(craft._invoke('hapticPrepare', {kind: kind || null})); },
                    vibrate: function(pattern) { return hapticFeedback(craft.vibrate(pattern || [])); }
                };
                craft.permissions = {
                    check: function(permission) { return craft._invoke('checkPermission', {permission: permission}); },
                    request: function(permission) { return craft._invoke('requestPermission', {permission: permission}); },
                    openSettings: function() { return craft._invoke('openSettings'); }
                };
                craft.camera = {
                    takePicture: function() { return legacyOpenCamera().then(normalizePhoto); },
                    pickImage: function() { return legacyPickImage().then(normalizePhoto); },
                    pickMultiple: function() { return legacyPickImage().then(function(photo) { return [normalizePhoto(photo)]; }); },
                    isAvailable: function() { return Promise.resolve(!!craft.capabilities.camera); }
                };
                craft.biometrics = {
                    isAvailable: function() { return Promise.resolve(!!craft.capabilities.biometric); },
                    getBiometricType: function() { return Promise.resolve(craft.capabilities.biometric ? 'faceId' : null); },
                    authenticate: function(reason) { return legacyAuthenticate(reason); },
                    // A credential only a face or finger releases (#564).
                    storeCredential: function(key, value) { return craft._invoke('biometricCredential', {method: 'storeCredential', key: key, value: value}).then(function() {}); },
                    getCredential: function(key, reason) { return craft._invoke('biometricCredential', {method: 'getCredential', key: key, reason: reason || null}); },
                    hasCredential: function(key) { return craft._invoke('biometricCredential', {method: 'hasCredential', key: key}); },
                    deleteCredential: function(key) { return craft._invoke('biometricCredential', {method: 'deleteCredential', key: key}).then(function() {}); }
                };
                // The app's own SQLite database (Documents/craft.db), as on Android.
                craft.db = {
                    execute: function(sql, params) { return craft._invoke('dbExecute', { sql: sql, params: params || [] }); },
                    query: function(sql, params) { return craft._invoke('dbQuery', { sql: sql, params: params || [] }); }
                };
                craft.secureStorage = {
                    set: function(key, value) { return legacySecureStore.set(key, value).then(function() {}); },
                    get: function(key) { return legacySecureStore.get(key); },
                    // `remove` is the legacy name retained by the public Craft
                    // type declaration; keep it as an alias of `delete` so
                    // native STX callers can migrate without a feature check.
                    remove: function(key) { return legacySecureStore.remove(key).then(function() {}); },
                    delete: function(key) { return legacySecureStore.remove(key).then(function() {}); },
                    clear: function() { return craft._invoke('secureClear').then(function() {}); }
                };
                craft.storage = {
                    get: function(key) { return craft._invoke('persistentStorage', {method: 'get', args: [key]}); },
                    set: function(key, value) { return craft._invoke('persistentStorage', {method: 'set', args: [key, value]}); },
                    remove: function(key) { return craft._invoke('persistentStorage', {method: 'remove', args: [key]}); },
                    clear: function() { return craft._invoke('persistentStorage', {method: 'clear', args: []}); },
                    keys: function() { return craft._invoke('persistentStorage', {method: 'keys', args: []}); },
                    setIfAbsent: function(key, value) { return craft._invoke('persistentStorage', {method: 'setIfAbsent', args: [key, value]}); },
                    compareAndSet: function(key, expected, value) { return craft._invoke('persistentStorage', {method: 'compareAndSet', args: [key, expected, value]}); }
                };

                var locationWatchCallbacks = new Map();
                var legacyLocationWatchCallbacks = [];
                var nextLocationWatchId = 0;
                var locationWatchStarted = false;
                var locationWatchStart = null;
                var locationWatchGeneration = 0;

                function hasLocationWatchers() {
                    return locationWatchCallbacks.size > 0 || legacyLocationWatchCallbacks.length > 0;
                }

                function startLocationWatch() {
                    if (locationWatchStarted) return Promise.resolve(true);
                    if (locationWatchStart) return locationWatchStart;

                    var generation = locationWatchGeneration;
                    var pending = craft._invoke('watchPosition');
                    var managed = pending.then(function(result) {
                        if (generation === locationWatchGeneration) {
                            locationWatchStarted = hasLocationWatchers();
                        }
                        if (locationWatchStart === managed) locationWatchStart = null;
                        return result;
                    }, function(error) {
                        if (generation === locationWatchGeneration) {
                            locationWatchCallbacks.clear();
                            legacyLocationWatchCallbacks.length = 0;
                            locationWatchStarted = false;
                        }
                        if (locationWatchStart === managed) locationWatchStart = null;
                        throw error;
                    });
                    locationWatchStart = managed;
                    return managed;
                }

                function stopLocationWatchIfUnused() {
                    if (hasLocationWatchers()) return Promise.resolve(true);
                    if (!locationWatchStarted && !locationWatchStart) return Promise.resolve(true);

                    locationWatchGeneration += 1;
                    locationWatchStarted = false;
                    locationWatchStart = null;
                    return craft._invoke('clearWatch');
                }

                window.addEventListener('craftLocationUpdate', function(event) {
                    locationWatchCallbacks.forEach(function(callback) { callback(event.detail); });
                    legacyLocationWatchCallbacks.slice().forEach(function(callback) { callback(event.detail); });
                });
                legacyGeolocation.watchPosition = function(callback) {
                    legacyLocationWatchCallbacks.push(callback);
                    return startLocationWatch();
                };
                legacyGeolocation.clearWatch = function() {
                    legacyLocationWatchCallbacks.length = 0;
                    return stopLocationWatchIfUnused();
                };
                craft.crypto = { randomUUID: function() { return craft._invoke('cryptoRandomUUID'); } };
                craft.location = {
                    getCurrentPosition: function(options) { return legacyGeolocation.getCurrentPosition(options || {}); },
                    watchPosition: function(callback) {
                        var id = ++nextLocationWatchId;
                        locationWatchCallbacks.set(id, callback);
                        void startLocationWatch().catch(function() {});
                        return id;
                    },
                    clearWatch: function(id) {
                        if (typeof id === 'undefined') {
                            locationWatchCallbacks.clear();
                            legacyLocationWatchCallbacks.length = 0;
                            void stopLocationWatchIfUnused().catch(function() {});
                            return;
                        }
                        if (!locationWatchCallbacks.delete(id)) return;
                        void stopLocationWatchIfUnused().catch(function() {});
                    },
                    startRecording: function(options) { return craft._invoke('startLocationRecording', options || {}); },
                    setRecordingPowerMode: function(options) { return craft._invoke('setLocationRecordingPowerMode', options || {}); },
                    pauseRecording: function(options) { return craft._invoke('pauseLocationRecording', options || {}); },
                    resumeRecording: function(options) { return craft._invoke('resumeLocationRecording', options || {}); },
                    stopRecording: function(options) { return craft._invoke('stopLocationRecording', options || {}); },
                    getRecordingState: function(options) { return craft._invoke('getLocationRecordingState', options || {}); },
                    acknowledgeRecording: function(options) { return craft._invoke('acknowledgeLocationRecording', options || {}); },
                    readRecording: function(options) { return craft._invoke('readLocationRecording', options || {}); }
                };
                craft.health = {
                    requestAuthorization: function(types, options) {
                        return craft._invoke('requestHealthAuthorization', {types: types || [], readOnly: Boolean(options && options.write === false)});
                    },
                    getData: function(type, options) {
                        options = options || {};
                        return craft._invoke('getHealthData', {type: type, startDate: options.startDate, endDate: options.endDate});
                    },
                    saveData: function(type, value, options) {
                        options = options || {};
                        return craft._invoke('saveHealthData', {type: type, value: value, startDate: options.startDate, endDate: options.endDate});
                    },
                    saveWorkout: function(workout) { return craft._invoke('saveHealthWorkout', workout || {}); },
                    getWorkouts: function(options) {
                        options = options || {};
                        return craft._invoke('getHealthWorkouts', {startDate: options.startDate, endDate: options.endDate, limit: options.limit});
                    },
                    getDailyStatistics: function(type, options) {
                        options = options || {};
                        return craft._invoke('getHealthDailyStatistics', {type: type, startDate: options.startDate, endDate: options.endDate});
                    },
                    getHeartRateSamples: function(options) {
                        options = options || {};
                        return craft._invoke('getHealthHeartRateSamples', {startDate: options.startDate, endDate: options.endDate, limit: options.limit});
                    },
                    getSamples: function(type, options) {
                        options = options || {};
                        return craft._invoke('getHealthSamples', {type: type, startDate: options.startDate, endDate: options.endDate, limit: options.limit});
                    },
                    getSleepIntervals: function(options) {
                        options = options || {};
                        return craft._invoke('getHealthSleepIntervals', {startDate: options.startDate, endDate: options.endDate});
                    },
                    saveMindfulSession: function(session) {
                        session = session || {};
                        return craft._invoke('saveHealthMindfulSession', {id: session.id, startDate: session.startDate, endDate: session.endDate});
                    },
                    getMindfulSessions: function(options) {
                        options = options || {};
                        return craft._invoke('getHealthMindfulSessions', {startDate: options.startDate, endDate: options.endDate, limit: options.limit});
                    },
                    // Heart rate as Apple Health receives it, as
                    // craftHealthHeartRate events ({samples}) until stopped.
                    startHeartRateUpdates: function(options) {
                        var since = options && typeof options.since === 'number' ? options.since : null;
                        return craft._invoke('startHealthHeartRateUpdates', {since: since});
                    },
                    stopHeartRateUpdates: function() { return craft._invoke('stopHealthHeartRateUpdates'); },
                    // Why the stream stopped, as craftHealthHeartRateError
                    // ({code, message}); returns the unsubscribe. Its presence
                    // says this build sends the error at all.
                    onHeartRateError: function(callback) {
                        var listener = function(event) { callback(event.detail); };
                        window.addEventListener('craftHealthHeartRateError', listener);
                        return function() { window.removeEventListener('craftHealthHeartRateError', listener); };
                    },
                    startWorkout: function(options) { return craft._invoke('startHealthWorkout', options || {}); },
                    pauseWorkout: function() { return craft._invoke('pauseHealthWorkout'); },
                    resumeWorkout: function() { return craft._invoke('resumeHealthWorkout'); },
                    endWorkout: function() { return craft._invoke('endHealthWorkout'); },
                    discardWorkout: function() { return craft._invoke('discardHealthWorkout'); }
                };
                // The Music app's song and transport. Nothing is read until
                // requestAuthorization() has been allowed; observe(true) makes
                // every change arrive as a craftMusicChange event.
                craft.music = {
                    getAuthorizationStatus: function() { return craft._invoke('musicGetAuthorization'); },
                    requestAuthorization: function() { return craft._invoke('musicRequestAuthorization'); },
                    getNowPlaying: function() { return craft._invoke('musicGetNowPlaying'); },
                    play: function() { return craft._invoke('musicControl', {command: 'play'}); },
                    pause: function() { return craft._invoke('musicControl', {command: 'pause'}); },
                    togglePlayPause: function() { return craft._invoke('musicControl', {command: 'togglePlayPause'}); },
                    skipToNext: function() { return craft._invoke('musicControl', {command: 'skipToNext'}); },
                    skipToPrevious: function(options) {
                        var restartAfter = options && typeof options.restartAfter === 'number' ? options.restartAfter : null;
                        return craft._invoke('musicControl', {command: 'skipToPrevious', restartAfter: restartAfter});
                    },
                    observe: function(enabled) { return craft._invoke('musicObserve', {enabled: enabled !== false}); }
                };
                // A Bluetooth heart-rate strap, or a watch broadcasting its
                // heart rate. Readings, devices found by scan() and connection
                // changes arrive as craftHeartRate events ({type: 'reading' |
                // 'device' | 'state'}); startRecording() keeps every reading
                // natively, screen locked or app closed, until stopRecording().
                (function() {
                    function heartRate(method, options) { return craft._invoke('heartRate', {method: method, options: options || {}}); }
                    craft.bluetooth = {
                        getState: function() { return craft._invoke('bluetoothChannel', {method: 'getState'}); },
                        scan: function(options) { return craft._invoke('bluetoothChannel', {method: 'scan', options: options || {}}); },
                        stopScan: function() { return craft._invoke('bluetoothChannel', {method: 'stopScan'}); },
                        connect: function(options) { return craft._invoke('bluetoothChannel', {method: 'connect', options: options || {}}); },
                        exchange: function(options) { return craft._invoke('bluetoothChannel', {method: 'exchange', options: options || {}}); },
                        read: function(options) { return craft._invoke('bluetoothChannel', {method: 'read', options: options || {}}); },
                        write: function(options) { return craft._invoke('bluetoothChannel', {method: 'write', options: options || {}}); },
                        disconnect: function() { return craft._invoke('bluetoothChannel', {method: 'disconnect'}); }
                    };
                    craft.heartRate = {
                        getState: function() { return heartRate('getState'); },
                        requestAuthorization: function() { return craft._invoke('heartRateRequestAuthorization'); },
                        scan: function(options) { return heartRate('scan', {timeout: options && typeof options.timeout === 'number' ? options.timeout : null}); },
                        stopScan: function() { return heartRate('stopScan'); },
                        getDevices: function() { return heartRate('getDevices'); },
                        connect: function(id) { return heartRate('connect', {id: typeof id === 'string' ? id : id && id.id}); },
                        reconnect: function() { return heartRate('reconnect'); },
                        disconnect: function(options) { return heartRate('disconnect', {forget: !!(options && options.forget)}); },
                        startRecording: function(options) { return heartRate('startRecording', options || {}); },
                        pauseRecording: function(options) { return heartRate('pauseRecording', options || {}); },
                        resumeRecording: function(options) { return heartRate('resumeRecording', options || {}); },
                        stopRecording: function(options) { return heartRate('stopRecording', options || {}); },
                        getRecordingState: function(options) { return heartRate('getRecordingState', options || {}); },
                        acknowledgeRecording: function(options) { return heartRate('acknowledgeRecording', options || {}); },
                        readRecording: function(options) { return heartRate('readRecording', options || {}); }
                    };
                })();
                // Structured workouts on the paired Apple Watch (WorkoutKit,
                // iOS 17+): each appears in its Workout app on its day.
                // schedule(plan) answers {id} or rejects naming what WorkoutKit
                // refused; list() answers [{id, date, hour, minute, complete}].
                (function() {
                    function scheduled(method, options) { return craft._invoke('scheduledWorkouts', {method: method, options: options || {}}); }
                    craft.scheduledWorkouts = {
                        isSupported: function() { return scheduled('isSupported'); },
                        authorization: function() { return scheduled('authorization'); },
                        requestAuthorization: function() { return craft._invoke('scheduledWorkoutsRequestAuthorization'); },
                        list: function() { return scheduled('list'); },
                        schedule: function(plan) { return scheduled('schedule', plan); },
                        remove: function(id) { return scheduled('remove', {id: typeof id === 'string' ? id : id && id.id}); },
                        removeAll: function() { return scheduled('removeAll'); }
                    };
                })();
                craft.liveActivity = {
                    isAvailable: function() { return craft._invoke('isLiveActivityAvailable'); },
                    list: function() { return craft._invoke('listLiveActivities'); },
                    pushToken: function(id) { return craft._invoke('liveActivityPushToken', typeof id === 'string' ? {id: id} : {}); },
                    start: function(options) { return craft._invoke('startLiveActivity', options || {}); },
                    update: function(idOrState, state) {
                        if (typeof idOrState !== 'string') return craft._invoke('updateLiveActivity', idOrState || {});
                        return craft._invoke('updateLiveActivity', Object.assign({}, state || {}, {id: idOrState}));
                    },
                    end: function(id, finalState, options) {
                        if (typeof id !== 'string') return craft._invoke('endLiveActivity');
                        var linger = options && typeof options.dismissAfterSeconds === 'number' ? {dismissAfterSeconds: options.dismissAfterSeconds} : {};
                        return craft._invoke('endLiveActivity', Object.assign({}, finalState || {}, linger, {id: id}));
                    }
                };
                var shareApi = function(text) { return legacyShare(text); };
                shareApi.share = function(options) { return craft._share({options: options || {}}); };
                craft.share = shareApi;
                craft.lifecycle = {
                    getState: function() { return document.visibilityState === 'visible' ? 'active' : 'background'; },
                    onStateChange: function(callback) {
                        var handler = function() { callback(document.visibilityState === 'visible' ? 'active' : 'background'); };
                        document.addEventListener('visibilitychange', handler);
                        return function() { document.removeEventListener('visibilitychange', handler); };
                    }
                };
                craft.notifications = Object.assign({}, legacyNotifications, {
                    supportsSilent: craft.capabilities.localNotifications,
                    show: function(options) {
                        return legacyNotifications.schedule(Object.assign({}, options || {}, {scheduleAt: Date.now()}));
                    },
                    setBadge: function(count) { return craft.setBadge(count).then(function() {}); }
                });

                function normalizePhoto(photo) {
                    if (photo && typeof photo === 'object') return photo;
                    var base64 = String(photo || '');
                    return {base64: base64, uri: 'data:image/jpeg;base64,' + base64, width: 0, height: 0, mimeType: 'image/jpeg'};
                }
            })(window.craft);

            // The system's own UI, driven by the page: dialogs, a menu at a
            // point, the in-app browser and web sign-in, SF Symbols, and the
            // chrome around the page (status bar, under-page colour, keyboard
            // bar, pull to refresh).
            //
            // Every call settles, and none throws: a failure answers with
            // what "nothing happened" means for that call (null, false, a
            // cancelled browser), the way the same calls answer in a browser.
            (function installNativeUI(craft) {
                function settle(answer, fallback) {
                    return answer.then(function(value) {
                        return value === undefined || value === null ? fallback : value;
                    }, function(error) {
                        if (craft._debug) console.warn('[Craft]', error && error.message);
                        return fallback;
                    });
                }
                function options(value) {
                    return typeof value === 'string' ? {title: value} : Object.assign({}, value || {});
                }
                // A rect, or an element (or anything with
                // getBoundingClientRect), in the viewport's CSS pixels.
                function rect(anchor) {
                    if (!anchor) return null;
                    if (typeof anchor.getBoundingClientRect === 'function') anchor = anchor.getBoundingClientRect();
                    var x = Number(anchor.x != null ? anchor.x : anchor.left);
                    var y = Number(anchor.y != null ? anchor.y : anchor.top);
                    if (!isFinite(x) || !isFinite(y)) return null;
                    return {x: x, y: y, width: Number(anchor.width) || 0, height: Number(anchor.height) || 0};
                }
                craft.dialog = {
                    alert: function(value) {
                        return settle(craft._invoke('dialogAlert', options(value)), null).then(function() {});
                    },
                    confirm: function(value) {
                        return settle(craft._invoke('dialogConfirm', options(value)), false).then(function(confirmed) { return confirmed === true; });
                    },
                    actionSheet: function(value) {
                        var payload = options(value);
                        payload.anchor = rect(payload.anchor);
                        payload.actions = (payload.actions || []).map(function(action) {
                            return {id: String(action.id), title: String(action.title), style: action.style || 'default'};
                        });
                        return settle(craft._invoke('dialogActionSheet', payload), null);
                    }
                };
                craft.contextMenu = {
                    show: function(value) {
                        var payload = Object.assign({}, value || {});
                        payload.anchor = rect(payload.anchor);
                        payload.items = (payload.items || []).map(function(item) {
                            return {id: String(item.id), title: String(item.title), symbol: item.symbol || null, destructive: item.destructive === true, disabled: item.disabled === true};
                        });
                        return settle(craft._invoke('contextMenuShow', payload), null);
                    }
                };
                craft.browser = {
                    open: function(url, value) {
                        value = value || {};
                        return settle(craft._invoke('browserOpen', {
                            url: String(url),
                            mode: value.mode === 'auth' ? 'auth' : 'safari',
                            callbackScheme: value.callbackScheme || null
                        }), {cancelled: true});
                    }
                };
                // The same symbol at the same size is drawn once per page.
                var symbolCache = {};
                craft.symbols = {
                    image: function(name, value) {
                        value = value || {};
                        var payload = {name: String(name), pointSize: value.pointSize, weight: value.weight, color: value.color, scale: value.scale};
                        var key = JSON.stringify(payload);
                        if (!symbolCache[key]) {
                            symbolCache[key] = settle(craft._invoke('symbolImage', payload), null).then(function(image) {
                                if (image === null) delete symbolCache[key];
                                return image;
                            });
                        }
                        return symbolCache[key];
                    }
                };
                craft.statusBar = {
                    setStyle: function(style) {
                        return settle(craft._invoke('statusBarSetStyle', {style: style === 'light' || style === 'dark' ? style : 'default'}), false);
                    }
                };
                craft.chrome = {
                    setUnderPageColor: function(color) {
                        return settle(craft._invoke('chromeSetUnderPageColor', {color: String(color)}), false);
                    },
                    setKeyboardAccessory: function(visible) {
                        return settle(craft._invoke('chromeSetKeyboardAccessory', {visible: visible !== false}), false);
                    }
                };
                // Text size, Reduce Motion, Reduce Transparency and Light or
                // Dark, as the shell last reported them.
                Object.defineProperty(craft, 'appearance', {
                    configurable: true,
                    enumerable: true,
                    get: function() { return window.__craftAppearance || null; }
                });
                // Background time: answer a craftSilentPush or a
                // craftBackgroundRefresh once its work is done, with the
                // event's id, or with none for everything pending.
                craft.background = {
                    complete: function(ok, id) {
                        return settle(craft._invoke('backgroundComplete', {ok: ok !== false, id: id || null}), false);
                    },
                    onRefresh: function(callback) {
                        var listener = function(e) { callback(e.detail || {}); };
                        window.addEventListener('craftBackgroundRefresh', listener);
                        return function() { window.removeEventListener('craftBackgroundRefresh', listener); };
                    },
                    onSilentPush: function(callback) {
                        var listener = function(e) { callback(e.detail || {}); };
                        window.addEventListener('craftSilentPush', listener);
                        return function() { window.removeEventListener('craftSilentPush', listener); };
                    }
                };
                craft.onAppearanceChange = function(callback) {
                    var listener = function(e) { callback(e.detail); };
                    window.addEventListener('craftAppearance', listener);
                    return function() { window.removeEventListener('craftAppearance', listener); };
                };
                craft.refresh = {
                    enable: function(value) {
                        return settle(craft._invoke('refreshEnable', {tintColor: (value && value.tintColor) || null}), false);
                    },
                    disable: function() { return settle(craft._invoke('refreshDisable'), false); },
                    end: function() { return settle(craft._invoke('refreshEnd'), false); },
                    // A pull of the native control; returns the unsubscribe.
                    onRefresh: function(callback) {
                        var listener = function() { callback(); };
                        window.addEventListener('craftRefresh', listener);
                        return function() { window.removeEventListener('craftRefresh', listener); };
                    }
                };
            })(window.craft);

            // The reply route for actions the Zig runtime serves.
            //
            // Zig owns one wire format and calls these two functions by name;
            // this page owns `_callbacks`, keyed by the 'cb_<n>' ids `_invoke`
            // hands out. The whole adaptation is turning the numeric id Zig
            // carries back into that key. Nothing else is translated, because
            // nothing else differs: `craftSpeechStart` and friends already
            // arrive as plain CustomEvents from both sides.
            //
            // A null id means the page sent no callback — the tray-style
            // fire-and-forget posts — so there is nothing to settle and
            // dropping it is correct rather than lossy.
            window.__craftBridgeResult = function (action, result, id) {
                if (id === null || id === undefined) return;
                window.craft._resolveCallback('cb_' + id, result);
            };
            window.__craftBridgeError = function (ctx) {
                if (!ctx || ctx.id === null || ctx.id === undefined) return;
                window.craft._rejectCallback('cb_' + ctx.id, ctx.message, ctx.code);
            };

            // craftReady, once per document, at the first moment a page can
            // be listening for it.
            //
            // The bridge itself exists from the document's first byte, before
            // any of the page's scripts, so a page that checks window.craft
            // finds it at once. An event fired then would reach nobody, and
            // pages written for the old injection only listen. So it fires
            // when the document has been parsed: every parser-inserted
            // script, module and deferred script has run by then and could
            // have subscribed, and it is still well before the load event
            // (images and all) it used to wait for. Native hears of it here
            // too, and only then delivers what it was holding.
            (function announceReady(craft) {
                function ready() {
                    if (craft.ready) return;
                    craft.ready = true;
                    window.dispatchEvent(new CustomEvent('craftReady', {detail: craft}));
                    // The appearance the document started with, for a page
                    // that subscribes rather than reading craft.appearance.
                    if (window.__craftAppearance) window.dispatchEvent(new CustomEvent('craftAppearance', {detail: window.__craftAppearance}));
                    try { window.webkit.messageHandlers.craft.postMessage({action: '__craftReady'}); } catch (e) {}
                }
                if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', ready);
                else ready();
            })(window.craft);
            """
            let trusted = (try? JSONSerialization.data(withJSONObject: trustedPageOrigins()))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            return """
            if ((location.protocol === 'craft:' && location.host === 'app') || location.protocol === 'file:' || \(trusted).indexOf(location.protocol + '//' + location.host) !== -1) {
            \(script)
            }
            """
        }

        // MARK: - Callback Helpers
        static func isValidCallbackId(_ id: String) -> Bool {
            let utf8 = id.utf8
            guard utf8.count >= 1 && utf8.count <= 64 else { return false }
            for byte in utf8 {
                let allowed = (byte >= 0x30 && byte <= 0x39)
                    || (byte >= 0x41 && byte <= 0x5A)
                    || (byte >= 0x61 && byte <= 0x7A)
                    || byte == 0x5F // _
                    || byte == 0x3A // :
                    || byte == 0x2D // -
                if !allowed { return false }
            }
            return true
        }

        static func jsStringLiteral(_ value: String) -> String {
            CraftWebJS.jsStringLiteral(value)
        }

        private func resolveCallback(_ callbackId: String?, result: Any) {
            guard let id = callbackId, Self.isValidCallbackId(id) else { return }
            // A native screen's call (CraftWebServices): answered in Swift.
            if CraftWebServices.resolve(id, result: result) { return }
            let resultStr: String
            do {
                let data = try JSONSerialization.data(withJSONObject: result, options: [.fragmentsAllowed])
                resultStr = (String(data: data, encoding: .utf8) ?? "null")
                    .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
                    .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
            } catch {
                rejectCallback(callbackId, error: "Native result could not be serialized", code: "SERIALIZATION_ERROR")
                return
            }
            // A hand-off from the Zig dispatcher replies through Zig, which
            // owns the wire format, the request id, and the escaping. Replying
            // by JavaScript here as well would give the page two answers.
            if CraftSwiftShim.deliverResultIfHandOff(id, json: resultStr) { return }
            let script = "window.craft._resolveCallback(\(Self.jsStringLiteral(id)), \(resultStr));"
            DispatchQueue.main.async { self.webView?.evaluateJavaScript(script, completionHandler: nil) }
        }

        private func resolveCallbackJSON(_ callbackId: String?, json: [String: Any]) {
            resolveCallback(callbackId, result: json)
        }

        private func rejectCallback(_ callbackId: String?, error: String, code: String = "CRAFT_ERROR") {
            guard let id = callbackId, Self.isValidCallbackId(id) else { return }
            if CraftWebServices.reject(id, message: error, code: code) { return }
            // A hand-off rejection goes back through Zig's error route, so the
            // page's promise *rejects*. Delivering it as a result would run the
            // app's then-branch with an error-shaped object — fabricated
            // success wearing a different hat.
            if CraftSwiftShim.deliverErrorIfHandOff(id, message: error, code: code) { return }
            let script = "window.craft._rejectCallback(\(Self.jsStringLiteral(id)), \(Self.jsStringLiteral(error)), \(Self.jsStringLiteral(code)));"
            DispatchQueue.main.async { self.webView?.evaluateJavaScript(script, completionHandler: nil) }
        }

        /// Enhanced reject with native stack trace (for debug mode)
        private func rejectCallbackWithStack(_ callbackId: String?, error: String, code: String = "CRAFT_ERROR", file: String = #file, function: String = #function, line: Int = #line) {
            guard let id = callbackId, Self.isValidCallbackId(id) else { return }
            let fileName = (file as NSString).lastPathComponent
            let stackTrace = "\(fileName):\(line) in \(function)"
            let script = "window.craft._rejectCallbackWithStack(\(Self.jsStringLiteral(id)), \(Self.jsStringLiteral(error)), \(Self.jsStringLiteral(code)), \(Self.jsStringLiteral(stackTrace)));"
            DispatchQueue.main.async { self.webView?.evaluateJavaScript(script, completionHandler: nil) }
        }

        // MARK: - Speech Recognition
        private func startSpeechRecognition() {
            #if CRAFT_PERMISSION_SPEECH
            SFSpeechRecognizer.requestAuthorization { [weak self] status in
                guard status == .authorized else {
                    self?.sendToWeb("craftSpeechError", data: ["error": "Not authorized"])
                    return
                }
                DispatchQueue.main.async { self?.beginRecording() }
            }

            #else
            sendToWeb("craftSpeechError", data: ["error": "Speech recognition was not enabled when this app was built"])
            #endif
        }

        private func beginRecording() {
            #if CRAFT_PERMISSION_SPEECH
            if recognitionTask != nil {
                recognitionTask?.cancel()
                recognitionTask = nil
            }

            let audioSession = AVAudioSession.sharedInstance()
            do {
                try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                sendToWeb("craftSpeechError", data: ["error": "Audio session failed"])
                return
            }

            recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
            guard let recognitionRequest = recognitionRequest,
                  let speechRecognizer = speechRecognizer,
                  speechRecognizer.isAvailable else {
                sendToWeb("craftSpeechError", data: ["error": "Speech recognizer unavailable"])
                return
            }

            recognitionRequest.shouldReportPartialResults = true
            let inputNode = audioEngine.inputNode

            recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
                if let result = result {
                    let transcript = result.bestTranscription.formattedString
                    self?.sendToWeb("craftSpeechResult", data: [
                        "transcript": transcript,
                        "isFinal": result.isFinal
                    ])
                }
                if error != nil || result?.isFinal == true {
                    self?.stopSpeechRecognition()
                }
            }

            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
                self?.recognitionRequest?.append(buffer)
            }

            audioEngine.prepare()
            do {
                try audioEngine.start()
                sendToWeb("craftSpeechStart", data: [:])
                CraftNativeActions.triggerHaptic(style: "light")
            } catch {
                sendToWeb("craftSpeechError", data: ["error": "Audio engine failed"])
            }

            #else

            #endif
        }

        private func stopSpeechRecognition() {
            #if CRAFT_PERMISSION_SPEECH
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
            recognitionRequest?.endAudio()
            recognitionRequest = nil
            recognitionTask?.cancel()
            recognitionTask = nil
            sendToWeb("craftSpeechEnd", data: [:])
            CraftNativeActions.triggerHaptic(style: "light")

            #else

            #endif
        }

        // MARK: - Share
        private func share(options: [String: Any], callbackId: String?) {
            guard CraftPresenter.topViewController() != nil else {
                rejectCallback(callbackId, error: "Unable to present the share sheet")
                return
            }
            var items: [Any] = []
            let title = options["title"] as? String ?? ""
            if let text = options["text"] as? String, !text.isEmpty { items.append(text) }
            if let urlString = options["url"] as? String, let url = URL(string: urlString) {
                items.append(CraftShareLink(url: url, title: title))
            } else if !title.isEmpty { items.append(title) }
            if let files = options["files"] as? [String] {
                for file in files {
                    if let url = URL(string: file), url.isFileURL { items.append(url) }
                    else if FileManager.default.fileExists(atPath: file) { items.append(URL(fileURLWithPath: file)) }
                }
            }
            guard !items.isEmpty else {
                rejectCallback(callbackId, error: "Nothing to share", code: "INVALID_ARGUMENT")
                return
            }
            let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
            activityVC.completionWithItemsHandler = { _, completed, _, error in
                if let error = error {
                    self.rejectCallback(callbackId, error: error.localizedDescription, code: "SHARE_ERROR")
                } else {
                    self.resolveCallback(callbackId, result: completed)
                }
            }
            // On iPad the sheet is a popover, and one with no anchor is an
            // exception rather than a sheet: it points at `anchor` when the
            // page gives one (the button's rect), the middle of the screen
            // when it does not.
            CraftPresenter.present(activityVC, from: webView, anchor: CraftPresenter.rect(options["anchor"]))
        }

        // MARK: - Camera & Photo Library
        private func openCamera() {
            #if CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async {
                guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                    self.rejectCallback(self.pendingCallbackId, error: "Camera not available")
                    return
                }
                guard let rootVC = CraftPresenter.topViewController() else { return }

                let picker = UIImagePickerController()
                picker.sourceType = .camera
                picker.delegate = self
                rootVC.present(picker, animated: true)
            }

            #else
            rejectCallback(pendingCallbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func pickImage() {
            #if CRAFT_PERMISSION_PHOTOS
            DispatchQueue.main.async {
                guard let rootVC = CraftPresenter.topViewController() else { return }

                let picker = UIImagePickerController()
                picker.sourceType = .photoLibrary
                picker.delegate = self
                rootVC.present(picker, animated: true)
            }

            #else
            rejectCallback(pendingCallbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            picker.dismiss(animated: true)

            if let movieURL = info[.mediaURL] as? URL {
                do {
                    let movieData = try Data(contentsOf: movieURL, options: .mappedIfSafe)
                    let base64 = movieData.base64EncodedString()
                    resolveCallback(pendingCallbackId, result: "data:video/quicktime;base64," + base64)
                } catch {
                    rejectCallback(pendingCallbackId, error: "Failed to process video: \(error.localizedDescription)")
                }
            } else if let image = info[.originalImage] as? UIImage,
               let imageData = image.jpegData(compressionQuality: 0.8) {
                let base64 = imageData.base64EncodedString()
                resolveCallback(pendingCallbackId, result: [
                    "base64": base64,
                    "uri": "data:image/jpeg;base64," + base64,
                    "width": image.size.width,
                    "height": image.size.height,
                    "mimeType": "image/jpeg",
                ])
            } else {
                rejectCallback(pendingCallbackId, error: "Failed to process image")
            }
            pendingCallbackId = nil
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
            rejectCallback(pendingCallbackId, error: "Cancelled")
            pendingCallbackId = nil
        }

        // MARK: - Biometric Authentication
        private func authenticate(reason: String, callbackId: String?) {
            #if CRAFT_PERMISSION_BIOMETRIC
            let context = LAContext()
            var error: NSError?

            if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
                context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { [weak self] success, authError in
                    DispatchQueue.main.async {
                        if success {
                            self?.resolveCallback(callbackId, result: true)
                        } else {
                            self?.rejectCallback(callbackId, error: authError?.localizedDescription ?? "Authentication failed")
                        }
                    }
                }
            } else {
                rejectCallback(callbackId, error: error?.localizedDescription ?? "Biometric not available")
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        /// A credential only a face or finger releases (#564), from a web page;
        /// the same store and codes as a native screen's `Biometrics` actions.
        private func biometricCredential(_ body: [String: Any], callbackId: String?) {
            let method = body["method"] as? String ?? ""
            guard let key = (body["key"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) else {
                rejectCallback(callbackId, error: "A biometric credential needs a non-empty key", code: "INVALID_ARGUMENT")
                return
            }
            let value = body["value"] as? String
            let reason = (body["reason"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Sign in"
            CraftBiometricVault.queue.async { [weak self] in
                let result: Result<Any, CraftBiometricVault.Failure>
                switch method {
                case "hasCredential": result = CraftBiometricVault.has(key: key).map { $0 as Any }
                case "deleteCredential": result = CraftBiometricVault.delete(key: key).map { _ in NSNull() as Any }
                #if CRAFT_PERMISSION_BIOMETRIC
                case "storeCredential":
                    guard let value else {
                        DispatchQueue.main.async { self?.rejectCallback(callbackId, error: "storeCredential needs a string value", code: "INVALID_ARGUMENT") }
                        return
                    }
                    result = CraftBiometricVault.store(key: key, value: value).map { _ in NSNull() as Any }
                case "getCredential":
                    let context = LAContext()
                    context.localizedCancelTitle = "Cancel"
                    context.localizedReason = reason
                    result = CraftBiometricVault.read(key: key, context: context).map { $0.map { $0 as Any } ?? NSNull() }
                #endif
                default:
                    DispatchQueue.main.async { self?.rejectCallback(callbackId, error: "Biometric credentials are not available in this app build", code: "CAPABILITY_DISABLED") }
                    return
                }
                DispatchQueue.main.async {
                    switch result {
                    case .success(let value): self?.resolveCallback(callbackId, result: value)
                    case .failure(let reason): self?.rejectCallback(callbackId, error: reason.message, code: reason.code)
                    }
                }
            }
        }

        // MARK: - Push Notifications

        /// The deadline covering the APNs round trip, once authorization is in.
        private var pendingPushDeadline: UUID?

        private func registerPushNotifications(callbackId: String?) {
            // A second call used to overwrite the first's callbackId, and the
            // first promise then never settled at all. Displacing a call is an
            // answer the caller can act on, the way a replaced
            // getCurrentPosition request is rejected rather than dropped.
            if let displaced = pendingPushCallbackId {
                if let token = pendingPushDeadline { _ = claimDeadline(token) }
                pendingPushDeadline = nil
                rejectCallback(displaced, error: "Replaced by another push registration", code: "CANCELLED")
            }
            pendingPushCallbackId = callbackId
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { [weak self] granted, error in
                if granted {
                    DispatchQueue.main.async {
                        guard let self else { return }
                        // Armed here rather than at dispatch: until the person
                        // answers the prompt there is someone to wait for, and
                        // only the APNs round trip afterwards is unattended.
                        self.pendingPushDeadline = self.armDeadline(
                            Coordinator.pushRegistrationDeadline,
                            callbackId: callbackId,
                            error: "APNs did not call back within \(Int(Coordinator.pushRegistrationDeadline))s"
                        )
                        self.pendingPushCallbackId = callbackId
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                } else {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.pendingPushCallbackId == callbackId else { return }
                        self.rejectCallback(callbackId, error: error?.localizedDescription ?? "Permission denied")
                        self.pendingPushCallbackId = nil
                    }
                }
            }
        }

        /// Whether this push callback is still the one waiting, claiming it if so.
        private func claimPushRegistration() -> String?? {
            guard let callbackId = pendingPushCallbackId else { return nil }
            if let token = pendingPushDeadline, !claimDeadline(token) { return nil }
            pendingPushDeadline = nil
            pendingPushCallbackId = nil
            return .some(callbackId)
        }

        @objc private func receivePushToken(_ notification: Notification) {
            guard let token = notification.object as? String else { return }
            // The event goes out either way: a token that arrives after its
            // deadline is still this app's token, and a page listening for
            // craftPushToken is not the caller that timed out.
            if let claimed = claimPushRegistration() { resolveCallback(claimed, result: token) }
            sendToWeb("craftPushToken", data: ["token": token])
        }

        @objc private func receivePushRegistrationError(_ notification: Notification) {
            let message = notification.object as? String ?? "Push registration failed"
            guard let claimed = claimPushRegistration() else { return }
            rejectCallback(claimed, error: message, code: "PUSH_REGISTRATION_ERROR")
        }

        // MARK: - Secure Storage (Keychain)
        private static var secureStorageService: String {
            "\(Bundle.main.bundleIdentifier ?? "craft").secure"
        }

        /// One fixed service, not one per bundle id: an item shared through
        /// an access group is read by another app or extension, whose bundle
        /// id differs.
        private static let sharedKeychainService = "dev.craft.shared"

        /// Where v0.0.566 to v0.0.570 kept shared items. Read when the fixed
        /// service has nothing, and deleted by every set and remove, so an
        /// update loses no shared item and a removal cannot bring one back.
        private static var perBundleSharedKeychainService: String {
            "\(Bundle.main.bundleIdentifier ?? "craft").shared"
        }

        private static func readSharedKeychainItem(service: String, account: String, accessGroup: String?) -> String? {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            var result: AnyObject?
            guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
                  let data = result as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }

        /// Deletes `account` under the v0.0.566 to v0.0.570 shared service;
        /// false only when the Keychain refused (nothing there is fine).
        private static func deletePerBundleSharedKeychainItem(account: String, accessGroup: String?) -> Bool {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: perBundleSharedKeychainService,
                kSecAttrAccount as String: account
            ]
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }

        private static func readLegacyUnservicedKeychainItem(account: String, accessGroup: String? = nil) -> String? {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrAccount as String: account,
                kSecReturnAttributes as String: true,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitAll
            ]
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            guard status == errSecSuccess, let items = result as? [[String: Any]] else { return nil }
            for item in items {
                let service = item[kSecAttrService as String] as? String
                if service == nil || service?.isEmpty == true,
                   let data = item[kSecValueData as String] as? Data {
                    return String(data: data, encoding: .utf8)
                }
            }
            return nil
        }

        private func secureStore(key: String, value: String) -> Bool {
            let data = value.data(using: .utf8)!
            let deleteQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.secureStorageService,
                kSecAttrAccount as String: key
            ]
            SecItemDelete(deleteQuery as CFDictionary)

            let addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.secureStorageService,
                kSecAttrAccount as String: key,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ]
            let status = SecItemAdd(addQuery as CFDictionary, nil)
            // The value v0.0.565 left (no service), if the launch migration
            // has not moved it yet: a later remove must not uncover it.
            if status == errSecSuccess { CraftSecureItems.deleteLegacy(account: key) }
            CraftKeychain.forget(account: key)
            return status == errSecSuccess
        }

        /// What getSync reads, in the same order: the page's item, a native
        /// screen's, then one v0.0.565 left, so the page's answer does not
        /// change when the launch migration moves an item.
        private func secureRetrieve(key: String) -> String? {
            CraftSecureItems.syncValue(account: key)
        }

        /// Every copy a reader could find: the page's, the native screens'
        /// (getSync falls back to it), and v0.0.565's, as v0.0.565's remove
        /// deleted the key under every service. A sign-in it moves is the
        /// account's change, as a native screen's removal is (CraftSession).
        private func secureRemove(key: String) -> Bool {
            CraftSession.observe(key: key, config: config) {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: Self.secureStorageService,
                    kSecAttrAccount as String: key
                ]
                let status = SecItemDelete(query as CFDictionary)
                let nativeOk = CraftSecureItems.delete(service: CraftSecureItems.nativeService, account: key)
                let legacyOk = CraftSecureItems.deleteLegacy(account: key)
                CraftKeychain.forget(account: key)
                return (status == errSecSuccess || status == errSecItemNotFound) && nativeOk && legacyOk
            }
        }

        private func secureClear() -> Bool {
            CraftSession.observe(key: nil, config: config) {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: Self.secureStorageService
                ]
                let status = SecItemDelete(query as CFDictionary)
                let nativeOk = CraftSecureItems.delete(service: CraftSecureItems.nativeService, account: nil)
                let legacyOk = CraftSecureItems.deleteLegacy(account: nil)
                CraftKeychain.forget(account: nil)
                return (status == errSecSuccess || status == errSecItemNotFound) && nativeOk && legacyOk
            }
        }

        // MARK: - Permissions
        private func permissionStatus(_ granted: Bool?, denied: Bool = false, restricted: Bool = false) -> String {
            if restricted { return "restricted" }
            if denied { return "denied" }
            guard let granted = granted else { return "undetermined" }
            return granted ? "granted" : "undetermined"
        }

        private func checkPermission(_ permission: String?, callbackId: String?) {
            guard let permission = permission else {
                rejectCallback(callbackId, error: "Missing permission", code: "INVALID_ARGUMENT")
                return
            }
            switch permission {
            case "location", "locationAlways":
                #if CRAFT_PERMISSION_LOCATION
                let status = (locationManager ?? CLLocationManager()).authorizationStatus
                let granted = status == .authorizedAlways || (permission == "location" && status == .authorizedWhenInUse)
                resolveCallback(callbackId, result: permissionStatus(granted, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "camera":
                #if CRAFT_PERMISSION_CAMERA
                let status = AVCaptureDevice.authorizationStatus(for: .video)
                resolveCallback(callbackId, result: permissionStatus(status == .authorized, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "microphone":
                #if CRAFT_PERMISSION_MICROPHONE
                let status = AVAudioSession.sharedInstance().recordPermission
                resolveCallback(callbackId, result: permissionStatus(status == .granted, denied: status == .denied))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "photos":
                #if CRAFT_PERMISSION_PHOTOS
                let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
                resolveCallback(callbackId, result: permissionStatus(status == .authorized || status == .limited, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "contacts":
                #if CRAFT_PERMISSION_CONTACTS
                let status = CNContactStore.authorizationStatus(for: .contacts)
                resolveCallback(callbackId, result: permissionStatus(status == .authorized, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "calendar", "reminders":
                #if CRAFT_PERMISSION_CALENDAR
                let entity: EKEntityType = permission == "calendar" ? .event : .reminder
                let status = EKEventStore.authorizationStatus(for: entity)
                resolveCallback(callbackId, result: permissionStatus(status == .authorized || status.rawValue >= 4, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "motion":
                #if CRAFT_PERMISSION_MOTION
                let status = CMMotionActivityManager.authorizationStatus()
                resolveCallback(callbackId, result: permissionStatus(status == .authorized, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "bluetooth":
                #if CRAFT_PERMISSION_BLUETOOTH
                let status = CBManager.authorization
                resolveCallback(callbackId, result: permissionStatus(status == .allowedAlways, denied: status == .denied, restricted: status == .restricted))
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "notifications":
                // Zig answers UnknownAction for this permission, so Swift
                // serves it on both runtimes and this is the only answer.
                let token = armDeadline(
                    Coordinator.notificationSettingsDeadline,
                    callbackId: callbackId,
                    error: "UNUserNotificationCenter.getNotificationSettings did not answer within \(Int(Coordinator.notificationSettingsDeadline))s"
                )
                UNUserNotificationCenter.current().getNotificationSettings { settings in
                    let status: String
                    switch settings.authorizationStatus {
                    case .authorized, .provisional, .ephemeral: status = "granted"
                    case .denied: status = "denied"
                    case .notDetermined: status = "undetermined"
                    @unknown default: status = "undetermined"
                    }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.claimDeadline(token) else { return }
                        self.resolveCallback(callbackId, result: status)
                    }
                }
            default:
                resolveCallback(callbackId, result: "undetermined")
            }
        }

        private func requestPermission(_ permission: String?, callbackId: String?) {
            guard let permission = permission else {
                rejectCallback(callbackId, error: "Missing permission", code: "INVALID_ARGUMENT")
                return
            }
            switch permission {
            case "location", "locationAlways":
                #if CRAFT_PERMISSION_LOCATION
                guard let manager = locationManager else {
                    rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                    return
                }
                manager.delegate = self
                let requiresAlways = permission == "locationAlways"
                let status = manager.authorizationStatus
                let alreadyGranted = status == .authorizedAlways || (!requiresAlways && status == .authorizedWhenInUse)
                if alreadyGranted || status == .denied || status == .restricted {
                    resolveCallback(callbackId, result: permissionStatus(alreadyGranted, denied: status == .denied, restricted: status == .restricted))
                    return
                }
                if let pendingCallbackId = locationPermissionCallbackId {
                    rejectCallback(pendingCallbackId, error: "A newer location permission request replaced this request", code: "REQUEST_REPLACED")
                }
                locationPermissionCallbackId = callbackId
                locationPermissionRequiresAlways = requiresAlways
                if requiresAlways && status == .authorizedWhenInUse {
                    manager.requestAlwaysAuthorization()
                } else {
                    manager.requestWhenInUseAuthorization()
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "camera":
                #if CRAFT_PERMISSION_CAMERA
                AVCaptureDevice.requestAccess(for: .video) { granted in
                    self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "microphone":
                #if CRAFT_PERMISSION_MICROPHONE
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "photos":
                #if CRAFT_PERMISSION_PHOTOS
                PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                    self.resolveCallback(callbackId, result: status == .authorized || status == .limited ? "granted" : "denied")
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "contacts":
                #if CRAFT_PERMISSION_CONTACTS
                (contactStore ?? CNContactStore()).requestAccess(for: .contacts) { granted, _ in
                    self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "calendar", "reminders":
                #if CRAFT_PERMISSION_CALENDAR
                let store = eventStore ?? EKEventStore()
                let entity: EKEntityType = permission == "calendar" ? .event : .reminder
                if #available(iOS 17.0, *) {
                    if permission == "calendar" {
                        store.requestFullAccessToEvents { granted, _ in
                            self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                        }
                    } else {
                        store.requestFullAccessToReminders { granted, _ in
                            self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                        }
                    }
                } else {
                    store.requestAccess(to: entity) { granted, _ in
                        self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                    }
                }
                #else
                rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
                #endif
            case "notifications":
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                    self.resolveCallback(callbackId, result: granted ? "granted" : "denied")
                }
            default:
                resolveCallback(callbackId, result: "undetermined")
            }
        }

        // MARK: - Geolocation
        private func getCurrentPosition(body: [String: Any], callbackId: String?) {
            #if CRAFT_PERMISSION_LOCATION
            guard let manager = locationManager else {
                rejectCallback(callbackId, error: "Geolocation is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            manager.delegate = self
            // A recording in progress owns the shared manager's accuracy: a
            // one-off fix must neither coarsen it nor undo its power saving.
            if !(isRecordingLocation && !isLocationRecordingPaused) {
                manager.desiredAccuracy = body["enableHighAccuracy"] as? Bool == true
                    ? kCLLocationAccuracyBest
                    : kCLLocationAccuracyHundredMeters
            }

            if let pendingCallbackId = singleLocationCallbackId {
                finishSingleLocationRequest()
                rejectCallback(pendingCallbackId, error: "A newer location request replaced this request", code: "POSITION_UNAVAILABLE")
            }
            singleLocationCallbackId = callbackId
            let maximumAge = max(0, (body["maximumAge"] as? NSNumber)?.doubleValue ?? 0)
            if (manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse), maximumAge > 0,
               let cachedLocation = manager.location,
               max(0, Date().timeIntervalSince(cachedLocation.timestamp) * 1000) <= maximumAge {
                finishSingleLocationRequest()
                resolveCallback(callbackId, result: locationData(cachedLocation))
                return
            }

            singleLocationTimeoutMilliseconds = max(0, (body["timeout"] as? NSNumber)?.doubleValue ?? 30_000)
            continueSingleLocationRequest(manager)
            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        #if CRAFT_PERMISSION_LOCATION
        private func continueSingleLocationRequest(_ manager: CLLocationManager) {
            guard let callbackId = singleLocationCallbackId else { return }
            switch manager.authorizationStatus {
            case .notDetermined:
                if !singleLocationAuthorizationRequested {
                    singleLocationAuthorizationRequested = true
                    manager.requestWhenInUseAuthorization()
                }
                return
            case .denied, .restricted:
                finishSingleLocationRequest()
                rejectCallback(callbackId, error: "Location permission was denied.", code: "PERMISSION_DENIED")
                return
            case .authorizedAlways, .authorizedWhenInUse:
                break
            @unknown default:
                finishSingleLocationRequest()
                rejectCallback(callbackId, error: "Location authorization is unavailable.", code: "PERMISSION_DENIED")
                return
            }
            guard !singleLocationAcquisitionStarted else { return }
            singleLocationAcquisitionStarted = true
            // The acquisition timeout starts after the person decides. A
            // permission sheet is not a failed or timed-out GPS fix.
            let timeoutMs = singleLocationTimeoutMilliseconds
            let timeoutWorkItem = DispatchWorkItem { [weak self] in
                guard let self, self.singleLocationCallbackId == callbackId else { return }
                self.finishSingleLocationRequest()
                self.rejectCallback(callbackId, error: "Location request timed out", code: "LOCATION_TIMEOUT")
            }
            singleLocationTimeoutWorkItem = timeoutWorkItem
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(min(timeoutMs + 100, Double(Int.max)))), execute: timeoutWorkItem)
            manager.requestLocation()
        }
        #endif

        private func finishSingleLocationRequest() {
            singleLocationTimeoutWorkItem?.cancel()
            singleLocationTimeoutWorkItem = nil
            singleLocationCallbackId = nil
            singleLocationAcquisitionStarted = false
            singleLocationAuthorizationRequested = false
            #if CRAFT_PERMISSION_LOCATION
            locationManager?.desiredAccuracy = recordingDesiredAccuracy
            #endif
        }

        #if CRAFT_PERMISSION_LOCATION
        /// Fixes at least this far apart, metres, while saving power. A
        /// filter of d metres spaces fixes d/v seconds apart at v m/s; the
        /// route counts fixes more than 30 s apart as a pause, so d must stay
        /// under 30 s at the slowest speed that still counts as moving (0.2
        /// m/s on the server): 5 m is 25 s at 0.2 m/s.
        static let powerSaverDistanceFilterM: CLLocationDistance = 5

        /// Best, except while a power-saving recording holds a steady speed.
        private var recordingDesiredAccuracy: CLLocationAccuracy {
            locationRecordingPowerSaver && locationRecordingSteady ? kCLLocationAccuracyNearestTenMeters : kCLLocationAccuracyBest
        }
        #endif

        /// The manager's filter and accuracy for the recording's power mode.
        private func applyLocationRecordingPower() {
            let saver = locationRecordingPowerSaver
            locationRecordingAppliedSaver = saver
            #if CRAFT_PERMISSION_LOCATION
            locationManager?.distanceFilter = saver ? Self.powerSaverDistanceFilterM : kCLDistanceFilterNone
            if singleLocationCallbackId == nil || (isRecordingLocation && !isLocationRecordingPaused) {
                locationManager?.desiredAccuracy = recordingDesiredAccuracy
            }
            #endif
        }

        /// A new mode, a resume or a change of the device's power state starts
        /// the steady-pace history over: speeds seen under the old setting say
        /// nothing about the new one.
        private func resetLocationRecordingPace() {
            locationRecordingRecentSpeeds.removeAll()
            locationRecordingSteady = false
        }

        /// Under this charge, unplugged, `auto` saves power.
        static let autoPowerSaverBatteryLevel: Float = 0.2

        /// The device wants power saved: Low Power Mode, or a battery under
        /// 20% that is not charging (`unplugged`; an unknown state, as in the
        /// simulator, does not count).
        static var deviceIsSavingPower: Bool {
            if ProcessInfo.processInfo.isLowPowerModeEnabled { return true }
            let device = UIDevice.current
            return device.isBatteryMonitoringEnabled && device.batteryState == .unplugged
                && device.batteryLevel >= 0 && device.batteryLevel < autoPowerSaverBatteryLevel
        }

        /// `auto` follows the platform's own change notifications, only while a
        /// recording runs in that mode, so no other recording pays for them.
        private func updateLocationRecordingPowerObservers() {
            let wanted = isRecordingLocation && locationRecordingPowerMode == "auto"
            guard wanted != !locationRecordingPowerObservers.isEmpty else { return }
            let center = NotificationCenter.default
            if !wanted {
                locationRecordingPowerObservers.forEach { center.removeObserver($0) }
                locationRecordingPowerObservers.removeAll()
                UIDevice.current.isBatteryMonitoringEnabled = false
                return
            }
            UIDevice.current.isBatteryMonitoringEnabled = true
            let names: [Notification.Name] = [
                .NSProcessInfoPowerStateDidChange,
                UIDevice.batteryLevelDidChangeNotification,
                UIDevice.batteryStateDidChangeNotification,
            ]
            locationRecordingPowerObservers = names.map { name in
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    self?.locationRecordingDeviceStateChanged()
                }
            }
        }

        /// The device's power state changed: re-resolve `auto`, and only touch
        /// the manager when the answer is different.
        private func locationRecordingDeviceStateChanged() {
            guard isRecordingLocation, locationRecordingPowerMode == "auto",
                  locationRecordingPowerSaver != locationRecordingAppliedSaver else { return }
            resetLocationRecordingPace()
            applyLocationRecordingPower()
        }

        static let recordingPowerModes = ["default", "saver", "auto"]

        /// A mode the page may ask for; nil for anything else, `nil` included.
        private static func recordingPowerMode(_ value: Any?) -> String? {
            guard let mode = value as? String, recordingPowerModes.contains(mode) else { return nil }
            return mode
        }

        #if CRAFT_PERMISSION_LOCATION
        /// Steady: the last ten fixes within a fifth of their mean speed, at
        /// least a slow walk, each accurate to 10 m. Anything else (a change
        /// of pace, a weak signal) goes straight back to Best.
        private func noteLocationRecordingSpeed(_ location: CLLocation) {
            guard locationRecordingPowerSaver else { return }
            let usable = location.speed >= 0 && location.horizontalAccuracy >= 0 && location.horizontalAccuracy <= 10
            if usable {
                locationRecordingRecentSpeeds.append(location.speed)
                if locationRecordingRecentSpeeds.count > 10 { locationRecordingRecentSpeeds.removeFirst(locationRecordingRecentSpeeds.count - 10) }
            } else if location.horizontalAccuracy > 20 || location.horizontalAccuracy < 0 {
                locationRecordingRecentSpeeds.removeAll()
            }
            let speeds = locationRecordingRecentSpeeds
            let mean = speeds.isEmpty ? 0 : speeds.reduce(0, +) / Double(speeds.count)
            let steady = speeds.count >= 10 && mean >= 0.8 && speeds.allSatisfy { abs($0 - mean) <= mean * 0.2 }
            if steady != locationRecordingSteady {
                locationRecordingSteady = steady
                applyLocationRecordingPower()
            }
        }

        private func locationData(_ location: CLLocation) -> [String: Any] {
            [
                "latitude": location.coordinate.latitude,
                "longitude": location.coordinate.longitude,
                "altitude": location.altitude,
                "accuracy": location.horizontalAccuracy,
                "altitudeAccuracy": location.verticalAccuracy,
                "heading": location.course,
                "speed": location.speed,
                "timestamp": location.timestamp.timeIntervalSince1970 * 1000
            ]
        }
        #endif

        private func watchPosition(callbackId: String?) {
            #if CRAFT_PERMISSION_LOCATION
            locationManager?.delegate = self
            isWatchingLocation = true
            requestLocationAuthorization(background: false)
            configureBackgroundLocationIfNeeded()
            locationManager?.startUpdatingLocation()
            resolveCallback(callbackId, result: true)

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopWatchingPosition() {
            isWatchingLocation = false
            #if CRAFT_PERMISSION_LOCATION
            if !isRecordingLocation {
                locationManager?.stopUpdatingLocation()
                locationManager?.allowsBackgroundLocationUpdates = false
            }
            #endif
        }

        private var locationRecordingStateURL: URL {
            (recordingDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
                .appendingPathComponent("craft-location-recording-state.json")
        }

        private var locationRecordingTrackURL: URL {
            (recordingDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
                .appendingPathComponent("craft-location-recording.jsonl")
        }

        private func requestLocationAuthorization(background: Bool = false) {
            #if CRAFT_PERMISSION_LOCATION
            guard let manager = locationManager else { return }
            if background && config.enableBackgroundLocation {
                switch manager.authorizationStatus {
                case .authorizedWhenInUse:
                    manager.requestAlwaysAuthorization()
                case .notDetermined:
                    manager.requestWhenInUseAuthorization()
                default:
                    break
                }
            } else if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            }

            #else

            #endif
        }

        private func configureBackgroundLocationIfNeeded() {
            #if CRAFT_PERMISSION_LOCATION
            let shouldEnableBackground = config.enableBackgroundLocation && isRecordingLocation && !isLocationRecordingPaused
            locationManager?.allowsBackgroundLocationUpdates = shouldEnableBackground
            locationManager?.showsBackgroundLocationIndicator = shouldEnableBackground

            #else

            #endif
        }

        private func persistLocationRecordingState() throws {
            #if CRAFT_PERMISSION_LOCATION
            let state: [String: Any] = ["active": isRecordingLocation, "paused": isLocationRecordingPaused, "id": locationRecordingId ?? NSNull(), "startedAt": locationRecordingStartedAt ?? NSNull(), "powerMode": locationRecordingPowerMode]
            try CraftRecordingArchive.writeAtomically(JSONSerialization.data(withJSONObject: state), locationRecordingStateURL)
            #endif
        }

        private func restoreLocationRecordingState() throws {
            #if CRAFT_PERMISSION_LOCATION
            guard FileManager.default.fileExists(atPath: locationRecordingStateURL.path) else {
                if FileManager.default.fileExists(atPath: locationRecordingTrackURL.path), !(try Data(contentsOf: locationRecordingTrackURL)).isEmpty {
                    throw CraftNativeActionError(code: "RECORDING_STORAGE_ERROR", message: "Recording metadata is missing")
                }
                return
            }
            let data = try Data(contentsOf: locationRecordingStateURL)
            guard let state = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let active = state["active"] as? Bool else {
                throw CraftNativeActionError(code: "RECORDING_STORAGE_ERROR", message: "Invalid recording metadata")
            }
            isRecordingLocation = active
            isLocationRecordingPaused = state["paused"] as? Bool ?? false
            locationRecordingId = state["id"] as? String
            locationRecordingStartedAt = state["startedAt"] as? TimeInterval
            locationRecordingPowerMode = Self.recordingPowerMode(state["powerMode"]) ?? "default"
            if let id = locationRecordingId, try CraftRecordingArchive.isAcknowledged(recordingBaseDirectory, "location", id) {
                try CraftRecordingArchive.acknowledge(recordingBaseDirectory, "location", id)
                if FileManager.default.fileExists(atPath: locationRecordingTrackURL.path) { try FileManager.default.removeItem(at: locationRecordingTrackURL) }
                locationRecordingId = nil
                locationRecordingStartedAt = nil
                isRecordingLocation = false
                isLocationRecordingPaused = false
                try persistLocationRecordingState()
            }
            updateLocationRecordingPowerObservers()
            if isRecordingLocation && !isLocationRecordingPaused {
                locationManager?.delegate = self
                configureBackgroundLocationIfNeeded()
                applyLocationRecordingPower()
                locationManager?.startUpdatingLocation()
            }

            #else

            #endif
        }

        /// Same serial main-queue dispatch as the operation it protects.
        private func requireLocationRecordingOwner(_ body: [String: Any], callbackId: String?) -> Bool {
            guard body.keys.contains("expectedId") else { return true }
            guard let expected = body["expectedId"] as? String,
                  !expected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                rejectCallback(callbackId, error: "expectedId must be a nonempty recording ID", code: "INVALID_ARGUMENT")
                return false
            }
            guard locationRecordingId == expected else {
                rejectCallback(callbackId, error: "The active location recording has changed", code: "RECORDING_CONFLICT")
                return false
            }
            return true
        }

        private var recordingBaseDirectory: URL {
            recordingDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        }

        private func archivedLocationAction(_ action: String, body: [String: Any], callbackId: String?) -> Bool {
            #if CRAFT_PERMISSION_LOCATION
            guard body.keys.contains("expectedId") else {
                if action == "acknowledgeLocationRecording" {
                    rejectCallback(callbackId, error: "Acknowledgement needs expectedId", code: "INVALID_ARGUMENT")
                    return true
                }
                return false
            }
            guard let id = body["expectedId"] as? String, !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                rejectCallback(callbackId, error: "expectedId must be a nonempty recording ID", code: "INVALID_ARGUMENT")
                return true
            }
            do {
                if action == "acknowledgeLocationRecording" {
                    if locationRecordingId == id && isRecordingLocation {
                        rejectCallback(callbackId, error: "The recording is still active", code: "RECORDING_ALREADY_ACTIVE")
                        return true
                    }
                    var known = try locationRecordingId == id || CraftRecordingArchive.isAcknowledged(recordingBaseDirectory, "location", id)
                    if !known { known = try CraftRecordingArchive.read(recordingBaseDirectory, "location", id) != nil }
                    guard known else {
                        rejectCallback(callbackId, error: "Unknown recording ID", code: "RECORDING_CONFLICT")
                        return true
                    }
                    try CraftRecordingArchive.acknowledge(recordingBaseDirectory, "location", id)
                    if locationRecordingId == id {
                        if FileManager.default.fileExists(atPath: locationRecordingTrackURL.path) { try FileManager.default.removeItem(at: locationRecordingTrackURL) }
                        locationRecordingId = nil
                        locationRecordingStartedAt = nil
                        try persistLocationRecordingState()
                    }
                    resolveCallback(callbackId, result: true)
                    return true
                }
                if var saved = try CraftRecordingArchive.read(recordingBaseDirectory, "location", id) {
                    if action == "readLocationRecording" { resolveCallback(callbackId, result: saved["locations"] ?? []) }
                    else {
                        if action == "getLocationRecordingState" { saved.removeValue(forKey: "locations") }
                        resolveCallback(callbackId, result: saved)
                    }
                    return true
                }
                return !requireLocationRecordingOwner(body, callbackId: callbackId)
            } catch let error as CraftNativeActionError {
                rejectCallback(callbackId, error: error.message, code: error.code)
            } catch { rejectCallback(callbackId, error: "Unable to persist the recording", code: "RECORDING_STORAGE_ERROR") }
            return true
            #else
            return false
            #endif
        }

        private func startLocationRecording(body: [String: Any], callbackId: String?) {
            #if CRAFT_PERMISSION_LOCATION
            guard !isRecordingLocation else {
                rejectCallback(callbackId, error: "A location recording is already active", code: "RECORDING_ALREADY_ACTIVE")
                return
            }
            var powerMode = "default"
            if let requested = body["powerMode"], !(requested is NSNull) {
                guard let mode = Self.recordingPowerMode(requested) else {
                    rejectCallback(callbackId, error: "powerMode must be 'default', 'saver' or 'auto'", code: "INVALID_ARGUMENT")
                    return
                }
                powerMode = mode
            }
            let directory = locationRecordingTrackURL.deletingLastPathComponent()
            let id: String
            do {
                id = try CraftRecordingArchive.startId(body, directory: recordingBaseDirectory, kind: "location", currentId: locationRecordingId)
                try CraftRecordingArchive.save(recordingBaseDirectory, "location", locationRecordingSummary(), samples: try loadRecordedLocationsStrict())
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data().write(to: locationRecordingTrackURL, options: .atomic)
                protectLocationFile(locationRecordingTrackURL)
            } catch let error as CraftNativeActionError {
                rejectCallback(callbackId, error: error.message, code: error.code)
                return
            } catch {
                rejectCallback(callbackId, error: "Unable to create the location recording", code: "RECORDING_STORAGE_ERROR")
                return
            }
            let previous = (locationRecordingId, locationRecordingStartedAt, isRecordingLocation, isLocationRecordingPaused, locationRecordingPowerMode)
            locationRecordingId = id
            locationRecordingStartedAt = Date().timeIntervalSince1970 * 1000
            isRecordingLocation = true
            isLocationRecordingPaused = false
            locationRecordingPowerMode = powerMode
            resetLocationRecordingPace()
            do { try persistLocationRecordingState() }
            catch {
                (locationRecordingId, locationRecordingStartedAt, isRecordingLocation, isLocationRecordingPaused, locationRecordingPowerMode) = previous
                rejectCallback(callbackId, error: "Unable to persist the location recording", code: "RECORDING_STORAGE_ERROR")
                return
            }
            locationManager?.delegate = self
            requestLocationAuthorization(background: true)
            configureBackgroundLocationIfNeeded()
            updateLocationRecordingPowerObservers()
            applyLocationRecordingPower()
            locationManager?.startUpdatingLocation()
            resolveCallback(callbackId, result: locationRecordingSummary())

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        /// Change the running recording's power mode. The state file carries it,
        /// so a relaunch restores what was last asked for.
        private func setLocationRecordingPowerMode(body: [String: Any], callbackId: String?) {
            guard let mode = Self.recordingPowerMode(body["powerMode"]) else {
                rejectCallback(callbackId, error: "powerMode must be 'default', 'saver' or 'auto'", code: "INVALID_ARGUMENT")
                return
            }
            guard isRecordingLocation else {
                rejectCallback(callbackId, error: "No active location recording", code: "NO_ACTIVE_RECORDING")
                return
            }
            let previous = locationRecordingPowerMode
            locationRecordingPowerMode = mode
            do { try persistLocationRecordingState() }
            catch {
                locationRecordingPowerMode = previous
                rejectCallback(callbackId, error: "Unable to persist the location recording", code: "RECORDING_STORAGE_ERROR")
                return
            }
            resetLocationRecordingPace()
            updateLocationRecordingPowerObservers()
            applyLocationRecordingPower()
            resolveCallback(callbackId, result: locationRecordingSummary())
        }

        private func pauseLocationRecording(callbackId: String?) {
            guard isRecordingLocation else {
                rejectCallback(callbackId, error: "No active location recording", code: "NO_ACTIVE_RECORDING")
                return
            }
            let previous = isLocationRecordingPaused
            isLocationRecordingPaused = true
            do { try persistLocationRecordingState() }
            catch {
                isLocationRecordingPaused = previous
                rejectCallback(callbackId, error: "Unable to persist the location recording", code: "RECORDING_STORAGE_ERROR")
                return
            }
            #if CRAFT_PERMISSION_LOCATION
            configureBackgroundLocationIfNeeded()
            if !isWatchingLocation { locationManager?.stopUpdatingLocation() }
            #endif
            resolveCallback(callbackId, result: locationRecordingSummary())
        }

        private func resumeLocationRecording(callbackId: String?) {
            #if CRAFT_PERMISSION_LOCATION
            guard isRecordingLocation else {
                rejectCallback(callbackId, error: "No active location recording", code: "NO_ACTIVE_RECORDING")
                return
            }
            let previous = isLocationRecordingPaused
            isLocationRecordingPaused = false
            do { try persistLocationRecordingState() }
            catch {
                isLocationRecordingPaused = previous
                rejectCallback(callbackId, error: "Unable to persist the location recording", code: "RECORDING_STORAGE_ERROR")
                return
            }
            // Set here too: a recording restored at launch while paused never
            // got a delegate, so resuming it started updates nobody received
            // and the route stopped at the pause.
            locationManager?.delegate = self
            requestLocationAuthorization(background: true)
            configureBackgroundLocationIfNeeded()
            // The manager forgets nothing across a pause, but the pace seen
            // before it says nothing about the pace after it, and a recording
            // restored while paused never had its filter set at all.
            resetLocationRecordingPace()
            applyLocationRecordingPower()
            locationManager?.startUpdatingLocation()
            resolveCallback(callbackId, result: locationRecordingSummary())

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopLocationRecording(callbackId: String?) {
            do {
                let locations = try loadRecordedLocationsStrict()
                let previous = (isRecordingLocation, isLocationRecordingPaused)
                isRecordingLocation = false
                isLocationRecordingPaused = false
                do { try persistLocationRecordingState() }
                catch { (isRecordingLocation, isLocationRecordingPaused) = previous; throw error }
                #if CRAFT_PERMISSION_LOCATION
                configureBackgroundLocationIfNeeded()
                if !isWatchingLocation {
                    locationManager?.stopUpdatingLocation()
                }
                #endif
                resetLocationRecordingPace()
                updateLocationRecordingPowerObservers()
                applyLocationRecordingPower()
                var summary = locationRecordingSummary()
                summary["locations"] = locations
                resolveCallback(callbackId, result: summary)
            } catch { rejectCallback(callbackId, error: "Unable to persist the location recording", code: "RECORDING_STORAGE_ERROR") }
        }

        private func getLocationRecordingState(callbackId: String?) {
            var summary = locationRecordingSummary()
            summary["sampleCount"] = loadRecordedLocations().count
            resolveCallback(callbackId, result: summary)
        }

        /// The recording's fixes, or with `since` (epoch ms) only those recorded
        /// after it. A screen showing a long run reads every few seconds, and a
        /// 20-hour track is ~72,000 lines: `since` reads the file's tail, not all
        /// of it, so each read costs what the new fixes do.
        private func readLocationRecording(body: [String: Any], callbackId: String?) {
            do {
                if let since = (body["since"] as? NSNumber)?.doubleValue, since.isFinite {
                    resolveCallback(callbackId, result: try loadRecordedLocationsStrict(after: since))
                } else {
                    resolveCallback(callbackId, result: try loadRecordedLocationsStrict())
                }
            }
            catch { rejectCallback(callbackId, error: "Unable to read the location recording", code: "RECORDING_STORAGE_ERROR") }
        }

        private func locationRecordingSummary() -> [String: Any] {
            [
                "id": locationRecordingId ?? NSNull(),
                "active": isRecordingLocation,
                "paused": isLocationRecordingPaused,
                "startedAt": locationRecordingStartedAt ?? NSNull(),
                "powerMode": locationRecordingPowerMode,
                "effectivePowerMode": locationRecordingPowerSaver ? "saver" : "default",
            ]
        }

        private func appendRecordedLocation(_ data: [String: Any]) {
            guard isRecordingLocation && !isLocationRecordingPaused,
                  let json = try? JSONSerialization.data(withJSONObject: data) else { return }
            var line = json
            line.append(0x0A)
            do {
                let handle = try FileHandle(forWritingTo: locationRecordingTrackURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
                try handle.close()
            } catch {
                print("Unable to append location sample: \(error)")
            }
        }

        private func protectLocationFile(_ url: URL) {
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var protectedURL = url
            try? protectedURL.setResourceValues(values)
        }

        private func loadRecordedLocations() -> [[String: Any]] { (try? loadRecordedLocationsStrict()) ?? [] }

        /// The fixes recorded after `since` (epoch ms), oldest first, read from
        /// the end of the track backwards: a window of the file's last bytes,
        /// widened until it reaches a fix at or before `since` or the start.
        /// Fixes are appended in time order, one JSON object per line.
        private func loadRecordedLocationsStrict(after since: Double) throws -> [[String: Any]] {
            if locationRecordingId == nil { return [] }
            let handle = try FileHandle(forReadingFrom: locationRecordingTrackURL)
            defer { try? handle.close() }
            let size = try handle.seekToEnd()
            var window: UInt64 = 64 * 1024
            while true {
                let start = size > window ? size - window : 0
                try handle.seek(toOffset: start)
                let data = try handle.readToEnd() ?? Data()
                var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
                // Mid-file, the window's first line may be cut: it is older than
                // every line after it, so it is never the one needed.
                if start > 0, !lines.isEmpty { lines.removeFirst() }
                var newer: [[String: Any]] = []
                var reachedOlder = start == 0
                for line in lines.reversed() {
                    guard let fix = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
                    if let time = (fix["timestamp"] as? NSNumber)?.doubleValue, time <= since {
                        reachedOlder = true
                        break
                    }
                    newer.append(fix)
                }
                if reachedOlder { return Array(newer.reversed()) }
                window *= 4
            }
        }

        private func loadRecordedLocationsStrict() throws -> [[String: Any]] {
            if locationRecordingId == nil { return [] }
            let text = try String(contentsOf: locationRecordingTrackURL, encoding: .utf8)
            return text.split(separator: "\n").compactMap { line in
                guard let data = line.data(using: .utf8) else { return nil }
                return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            }
        }

        #if CRAFT_PERMISSION_LOCATION
        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            guard let location = locations.last else { return }
            var data = locationData(location)

            if let callbackId = singleLocationCallbackId {
                finishSingleLocationRequest()
                resolveCallback(callbackId, result: data)
            }

            if isRecordingLocation, let id = locationRecordingId { data["recordingId"] = id }
            // In the background Core Location can hand over several fixes at
            // once: the recording keeps each of them, not just the newest, or
            // the route would have holes a pause is made of.
            for earlier in locations.dropLast() {
                var sample = locationData(earlier)
                if isRecordingLocation, let id = locationRecordingId { sample["recordingId"] = id }
                appendRecordedLocation(sample)
                noteLocationRecordingSpeed(earlier)
            }
            appendRecordedLocation(data)
            noteLocationRecordingSpeed(location)
            if isWatchingLocation || isRecordingLocation {
                sendToWeb("craftLocationUpdate", data: data)
            }
        }

        func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
            let nativeError = error as NSError
            if nativeError.domain == kCLErrorDomain, nativeError.code == CLError.Code.denied.rawValue,
               manager.authorizationStatus == .notDetermined, singleLocationCallbackId != nil, !singleLocationAcquisitionStarted {
                return
            }
            // kCLErrorLocationUnknown is Core Location saying it has no fix
            // *yet*, not that it failed. requestLocation gives up on it, so a
            // one-shot asks again shortly instead of failing a caller whose
            // fix was seconds off; its timeout still bounds the wait (#260).
            // Nor is it an error event: a watch keeps running through it.
            if nativeError.domain == kCLErrorDomain && nativeError.code == CLError.Code.locationUnknown.rawValue {
                if let waiting = singleLocationCallbackId {
                    DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(1)) { [weak self] in
                        guard let self, self.singleLocationCallbackId == waiting, self.singleLocationAcquisitionStarted else { return }
                        self.locationManager?.requestLocation()
                    }
                }
                return
            }
            let callbackId = singleLocationCallbackId
            finishSingleLocationRequest()
            let code = nativeError.domain == kCLErrorDomain && nativeError.code == CLError.Code.denied.rawValue
                ? "PERMISSION_DENIED"
                : "POSITION_UNAVAILABLE"
            rejectCallback(callbackId, error: error.localizedDescription, code: code)
            sendToWeb("craftLocationError", data: ["message": error.localizedDescription])
        }

        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
            if singleLocationCallbackId != nil { continueSingleLocationRequest(manager) }
            let status = manager.authorizationStatus
            if status == .authorizedWhenInUse && ((isRecordingLocation && !isLocationRecordingPaused && config.enableBackgroundLocation) || locationPermissionRequiresAlways) {
                manager.requestAlwaysAuthorization()
            }
            guard let callbackId = locationPermissionCallbackId else { return }
            if status == .notDetermined { return }
            if locationPermissionRequiresAlways && status == .authorizedWhenInUse { return }
            let granted = status == .authorizedAlways || (!locationPermissionRequiresAlways && status == .authorizedWhenInUse)
            resolveCallback(callbackId, result: permissionStatus(granted, denied: status == .denied, restricted: status == .restricted))
            locationPermissionCallbackId = nil
            locationPermissionRequiresAlways = false
        }
        #endif

        // MARK: - Memory Usage (for Profiling)
        private func getMemoryUsage(callbackId: String?) {
            var taskInfo = mach_task_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
            let kerr: kern_return_t = withUnsafeMutablePointer(to: &taskInfo) {
                $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                    task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
                }
            }

            if kerr == KERN_SUCCESS {
                let usedMB = Double(taskInfo.resident_size) / 1024.0 / 1024.0
                let info: [String: Any] = [
                    "usedMB": round(usedMB * 100) / 100,
                    "residentSize": taskInfo.resident_size,
                    "virtualSize": taskInfo.virtual_size
                ]
                resolveCallbackJSON(callbackId, json: info)
            } else {
                resolveCallbackJSON(callbackId, json: ["usedMB": 0, "error": "Failed to get memory info"])
            }
        }

        // MARK: - App Badge
        private func setBadgeCount(_ count: Int, callbackId: String?) {
            // Changing a badge must not ask for a badge-only authorization:
            // notification permission belongs to the explicit registration
            // flow, which requests alerts, badges and sounds together.
            DispatchQueue.main.async {
                if #available(iOS 16.0, *) {
                    UNUserNotificationCenter.current().setBadgeCount(count) { [weak self] error in
                        DispatchQueue.main.async {
                            if let error {
                                self?.rejectCallback(callbackId, error: error.localizedDescription)
                            } else {
                                self?.resolveCallback(callbackId, result: true)
                            }
                        }
                    }
                } else {
                    UIApplication.shared.applicationIconBadgeNumber = count
                    self.resolveCallback(callbackId, result: true)
                }
            }
        }

        // MARK: - App Review
        private func requestAppReview() {
            #if CRAFT_FEATURE_STOREKIT
            DispatchQueue.main.async {
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
                    SKStoreReviewController.requestReview(in: windowScene)
                }
            }
            #endif
        }

        // MARK: - Flashlight
        private func setFlashlight(enabled: Bool, callbackId: String?) {
            #if CRAFT_PERMISSION_CAMERA
            guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
                rejectCallback(callbackId, error: "Flashlight not available")
                return
            }

            do {
                try device.lockForConfiguration()
                device.torchMode = enabled ? .on : .off
                device.unlockForConfiguration()
                resolveCallback(callbackId, result: true)
            } catch {
                rejectCallback(callbackId, error: error.localizedDescription)
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Vibration Pattern
        private func vibratePattern(_ pattern: [Int]) {
            // iOS doesn't support custom vibration patterns like Android
            // We'll use haptic feedback instead
            for (index, duration) in pattern.enumerated() {
                if index % 2 == 0 && duration > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Double(duration) / 1000.0) {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                }
            }
        }

        // MARK: - Contacts
        private func getContacts(callbackId: String?) {
            #if CRAFT_PERMISSION_CONTACTS
            guard let store = contactStore else {
                rejectCallback(callbackId, error: "Contacts access is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            store.requestAccess(for: .contacts) { [weak self] granted, error in
                guard granted else {
                    self?.rejectCallback(callbackId, error: error?.localizedDescription ?? "Permission denied")
                    return
                }

                let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey, CNContactIdentifierKey] as [CNKeyDescriptor]
                let request = CNContactFetchRequest(keysToFetch: keys)

                var contacts: [[String: Any]] = []
                do {
                    try store.enumerateContacts(with: request) { contact, _ in
                        var phones: [String] = []
                        for phone in contact.phoneNumbers {
                            phones.append(phone.value.stringValue)
                        }
                        var emails: [String] = []
                        for email in contact.emailAddresses {
                            emails.append(email.value as String)
                        }
                        contacts.append([
                            "id": contact.identifier,
                            "givenName": contact.givenName,
                            "familyName": contact.familyName,
                            "displayName": "\(contact.givenName) \(contact.familyName)".trimmingCharacters(in: .whitespaces),
                            "phoneNumbers": phones,
                            "emailAddresses": emails
                        ])
                    }
                    self?.resolveCallback(callbackId, result: contacts)
                } catch {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func addContact(_ data: [String: Any], callbackId: String?) {
            #if CRAFT_PERMISSION_CONTACTS
            guard let store = contactStore else {
                rejectCallback(callbackId, error: "Contacts access is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            store.requestAccess(for: .contacts) { [weak self] granted, error in
                guard granted else {
                    self?.rejectCallback(callbackId, error: error?.localizedDescription ?? "Permission denied")
                    return
                }

                let contact = CNMutableContact()
                if let givenName = data["givenName"] as? String { contact.givenName = givenName }
                if let familyName = data["familyName"] as? String { contact.familyName = familyName }
                if let phone = data["phone"] as? String {
                    contact.phoneNumbers = [CNLabeledValue(label: CNLabelPhoneNumberMain, value: CNPhoneNumber(stringValue: phone))]
                }
                if let email = data["email"] as? String {
                    contact.emailAddresses = [CNLabeledValue(label: CNLabelHome, value: email as NSString)]
                }

                let saveRequest = CNSaveRequest()
                saveRequest.add(contact, toContainerWithIdentifier: nil)

                do {
                    try store.execute(saveRequest)
                    self?.resolveCallback(callbackId, result: contact.identifier)
                } catch {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Calendar
        private func getCalendarEvents(startDate: Double?, endDate: Double?, callbackId: String?) {
            #if CRAFT_PERMISSION_CALENDAR
            guard let store = eventStore else {
                rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            store.requestAccess(to: .event) { [weak self] granted, error in
                guard granted else {
                    self?.rejectCallback(callbackId, error: error?.localizedDescription ?? "Permission denied")
                    return
                }

                let start = startDate.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()
                let end = endDate.map { Date(timeIntervalSince1970: $0 / 1000) }
                    ?? Calendar.current.date(byAdding: .month, value: 1, to: Date())
                    ?? Date()

                let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
                let events = store.events(matching: predicate)

                let eventData: [[String: Any]] = events.map { event in
                    return [
                        "id": event.eventIdentifier ?? "",
                        "title": event.title ?? "",
                        "location": event.location ?? "",
                        "notes": event.notes ?? "",
                        "startDate": event.startDate.timeIntervalSince1970 * 1000,
                        "endDate": event.endDate.timeIntervalSince1970 * 1000,
                        "isAllDay": event.isAllDay
                    ]
                }

                self?.resolveCallback(callbackId, result: eventData)
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func createCalendarEvent(_ data: [String: Any], callbackId: String?) {
            #if CRAFT_PERMISSION_CALENDAR
            guard let store = eventStore else {
                rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            store.requestAccess(to: .event) { [weak self] granted, error in
                guard granted else {
                    self?.rejectCallback(callbackId, error: error?.localizedDescription ?? "Permission denied")
                    return
                }

                let event = EKEvent(eventStore: store)
                event.title = data["title"] as? String ?? ""
                event.location = data["location"] as? String
                event.notes = data["notes"] as? String

                if let start = data["startDate"] as? Double {
                    event.startDate = Date(timeIntervalSince1970: start / 1000)
                }
                if let end = data["endDate"] as? Double {
                    event.endDate = Date(timeIntervalSince1970: end / 1000)
                }
                event.isAllDay = data["isAllDay"] as? Bool ?? false
                event.calendar = store.defaultCalendarForNewEvents

                do {
                    try store.save(event, span: .thisEvent)
                    guard let identifier = event.eventIdentifier else {
                        self?.rejectCallback(callbackId, error: "Saved event has no identifier")
                        return
                    }
                    self?.resolveCallback(callbackId, result: identifier)
                } catch {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func deleteCalendarEvent(_ eventId: String, callbackId: String?) {
            #if CRAFT_PERMISSION_CALENDAR
            guard let store = eventStore else {
                rejectCallback(callbackId, error: "Calendar access is disabled", code: "CAPABILITY_DISABLED")
                return
            }
            guard let event = store.event(withIdentifier: eventId) else {
                rejectCallback(callbackId, error: "Event not found")
                return
            }

            do {
                try store.remove(event, span: .thisEvent)
                resolveCallback(callbackId, result: true)
            } catch {
                rejectCallback(callbackId, error: error.localizedDescription)
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Local Notifications
        private func scheduleLocalNotification(_ data: [String: Any], callbackId: String?) {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
                guard granted else {
                    self?.rejectCallback(callbackId, error: "Permission denied")
                    return
                }

                let content = UNMutableNotificationContent()
                do { try CraftNotificationCategory.apply(data, to: content) }
                catch { self?.rejectCallback(callbackId, error: error.localizedDescription); return }
                content.title = data["title"] as? String ?? ""
                content.body = data["body"] as? String ?? ""
                if let subtitle = data["subtitle"] as? String { content.subtitle = subtitle }
                if let badge = data["badge"] as? Int { content.badge = NSNumber(value: badge) }
                // The page's `data`, which is what a tap (#255) and an arrival
                // (#256) hand back. It was dropped, so a tap on a scheduled
                // notification reached the page as {} (#258).
                if let info = data["data"] as? [String: Any] { content.userInfo = info }

                let id = data["id"] as? String ?? UUID().uuidString
                var trigger: UNNotificationTrigger?

                if let timestamp = data["timestamp"] as? Double {
                    let date = Date(timeIntervalSince1970: timestamp / 1000)
                    let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
                    trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                } else if let delay = data["delay"] as? Double {
                    trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay / 1000, repeats: false)
                }

                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                UNUserNotificationCenter.current().add(request) { error in
                    if let error = error {
                        self?.rejectCallback(callbackId, error: error.localizedDescription)
                    } else {
                        self?.resolveCallback(callbackId, result: id)
                    }
                }
            }
        }

        private func cancelLocalNotification(_ id: String, callbackId: String?) {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [id])
            center.removeDeliveredNotifications(withIdentifiers: [id])
            resolveCallback(callbackId, result: true)
        }

        private func cancelAllLocalNotifications(callbackId: String?) {
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            center.removeAllDeliveredNotifications()
            resolveCallback(callbackId, result: true)
        }

        private func getPendingNotifications(callbackId: String?) {
            UNUserNotificationCenter.current().getPendingNotificationRequests { [weak self] requests in
                let notifications: [[String: Any]] = requests.map { request in
                    return [
                        "id": request.identifier,
                        "title": request.content.title,
                        "body": request.content.body,
                        "subtitle": request.content.subtitle
                    ]
                }
                self?.resolveCallback(callbackId, result: notifications)
            }
        }

        // MARK: - In-App Purchase
        private func getProducts(_ productIds: [String], callbackId: String?) {
            #if CRAFT_FEATURE_STOREKIT
            // Nobody is in front of a StoreKit fetch, and it reaches the
            // network: a request that never returns leaves the page waiting.
            let token = armDeadline(
                Coordinator.storeKitDeadline,
                callbackId: callbackId,
                error: "StoreKit did not return products within \(Int(Coordinator.storeKitDeadline))s"
            )
            Task {
                do {
                    let products = try await Product.products(for: Set(productIds))
                    let productData: [[String: Any]] = products.map { product in
                        return [
                            "id": product.id,
                            "displayName": product.displayName,
                            "description": product.description,
                            "price": product.price.description,
                            "displayPrice": product.displayPrice
                        ]
                    }
                    await MainActor.run { [weak self] in
                        guard let self, self.claimDeadline(token) else { return }
                        self.resolveCallback(callbackId, result: productData)
                    }
                } catch {
                    await MainActor.run { [weak self] in
                        guard let self, self.claimDeadline(token) else { return }
                        self.rejectCallback(callbackId, error: error.localizedDescription)
                    }
                }
            }
            #else
            rejectCallback(callbackId, error: "In-app purchases were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func purchaseProduct(_ productId: String, callbackId: String?) {
            #if CRAFT_FEATURE_STOREKIT
            Task {
                do {
                    let products = try await Product.products(for: [productId])
                    guard let product = products.first else {
                        rejectCallback(callbackId, error: "Product not found")
                        return
                    }

                    let result = try await product.purchase()
                    switch result {
                    case .success(let verification):
                        switch verification {
                        case .verified(let transaction):
                            await transaction.finish()
                            resolveCallback(callbackId, result: ["transactionId": String(transaction.id), "productId": transaction.productID])
                        case .unverified(_, let error):
                            rejectCallback(callbackId, error: error.localizedDescription)
                        }
                    case .userCancelled:
                        rejectCallback(callbackId, error: "User cancelled")
                    case .pending:
                        rejectCallback(callbackId, error: "Purchase pending")
                    @unknown default:
                        rejectCallback(callbackId, error: "Unknown result")
                    }
                } catch {
                    rejectCallback(callbackId, error: error.localizedDescription)
                }
            }
            #else
            rejectCallback(callbackId, error: "In-app purchases were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func restorePurchases(callbackId: String?) {
            #if CRAFT_FEATURE_STOREKIT
            Task {
                do {
                    try await AppStore.sync()
                    var restored: [[String: Any]] = []
                    for await result in Transaction.currentEntitlements {
                        if case .verified(let transaction) = result {
                            restored.append([
                                "transactionId": String(transaction.id),
                                "productId": transaction.productID
                            ])
                        }
                    }
                    resolveCallback(callbackId, result: restored)
                } catch {
                    rejectCallback(callbackId, error: error.localizedDescription)
                }
            }
            #else
            rejectCallback(callbackId, error: "In-app purchases were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Keep Awake
        private func setKeepAwake(_ enabled: Bool, callbackId: String?) {
            DispatchQueue.main.async {
                UIApplication.shared.isIdleTimerDisabled = enabled
                self.isKeepingAwake = enabled
                self.resolveCallback(callbackId, result: enabled)
            }
        }

        // MARK: - Screen Brightness
        //
        // The device's backlight, 0 to 1. It is system-wide, not the app's:
        // a page that dims it reads it first and puts it back - when it is
        // done, and when the app leaves the foreground (@stacksjs/mobile's
        // screen API does both off the page's visibility).
        private func getBrightness(callbackId: String?) {
            DispatchQueue.main.async {
                self.resolveCallback(callbackId, result: Double(UIScreen.main.brightness))
            }
        }

        private func setBrightness(_ level: Double, callbackId: String?) {
            DispatchQueue.main.async {
                UIScreen.main.brightness = CGFloat(min(max(level, 0), 1))
                self.resolveCallback(callbackId, result: Double(UIScreen.main.brightness))
            }
        }

        // MARK: - Speech Synthesis
        //
        // Native rather than the page's own `speechSynthesis`, which in a
        // WKWebView plays through the default soloAmbient session: it stops
        // the person's music and the silent switch mutes it. A workout cue has
        // to do neither, so the session is set up here for as long as there is
        // something to say, and handed back when there is not.

        private func speak(_ text: String, body: [String: Any], callbackId: String?) {
            DispatchQueue.main.async {
                self.pendingSpeechRelease?.cancel()
                self.pendingSpeechRelease = nil
                if body["interrupt"] as? Bool ?? true, self.cancelPendingSpeech() {
                    self.retiredSpeechSynthesizers.append(self.speechSynthesizer)
                    let fresh = AVSpeechSynthesizer()
                    fresh.delegate = self
                    self.speechSynthesizer = fresh
                }

                // Set up as a native screen's is (CraftNativeServices.swift):
                // the rate, the pitch, the quiet before it, and the best voice
                // installed for the language.
                let utterance = CraftNativeSpeech.utterance(
                    text,
                    language: body["language"] as? String,
                    rate: (body["rate"] as? NSNumber)?.doubleValue,
                    pitch: (body["pitch"] as? NSNumber)?.doubleValue,
                    preDelay: (body["preDelay"] as? NSNumber)?.doubleValue
                )

                self.pendingUtterances.append((utterance, callbackId))
                self.claimAudioSessionForSpeech {
                    // Stopped while the session was being set up: say nothing.
                    guard self.pendingUtterances.contains(where: { $0.utterance === utterance }) else { return }
                    self.speechSynthesizer.speak(utterance)
                }
            }
        }

        private func stopSpeaking(callbackId: String?) {
            DispatchQueue.main.async {
                // When something was playing, its didCancel releases the
                // session once the audio has actually stopped; deactivating
                // before that fails as busy and leaves the music ducked.
                if !self.cancelPendingSpeech() { self.releaseAudioSessionIfSilent() }
                self.resolveCallback(callbackId, result: true)
            }
        }

        /// Stop what is being said and settle every call waiting on it, false.
        /// Returns whether the synthesizer was making a sound.
        ///
        /// Settled here rather than in `didCancel`, because the delegate hears
        /// about the utterance that was playing and nothing about the ones
        /// queued behind it, whose calls would otherwise never settle.
        @discardableResult
        private func cancelPendingSpeech() -> Bool {
            let waiting = pendingUtterances
            pendingUtterances.removeAll()
            let synthesizer = speechSynthesizer
            let wasSounding = synthesizer.isSpeaking || synthesizer.isPaused
            if wasSounding { synthesizer.stopSpeaking(at: .immediate) }
            for entry in waiting {
                resolveCallback(entry.callbackId, result: false)
            }
            return wasSounding
        }

        /// Duck the music rather than stop it, and play through the silent
        /// switch.
        ///
        /// `.playback` is what the switch does not mute, `.duckOthers` lowers
        /// the music under the cue, and the spoken-audio option pauses a
        /// podcast rather than talking over it. Left alone while recognition
        /// or a recording holds the session: switching it to playback would
        /// cut their microphone off mid-take.
        ///
        /// Set up on the speech queue, then `start` runs on the main thread.
        private func claimAudioSessionForSpeech(then start: @escaping () -> Void) {
            let microphoneBusy = audioEngine.isRunning || (audioRecorder?.isRecording ?? false)
            speechAudioQueue.async {
                if self.speechAudioSessionToRestore == nil && !microphoneBusy {
                    let session = AVAudioSession.sharedInstance()
                    let previous = (session.category, session.mode, session.categoryOptions)
                    do {
                        try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
                        try session.setActive(true)
                        self.speechAudioSessionToRestore = previous
                    } catch {
                        // Still speak, through whatever session the app has: a
                        // cue that does not duck beats one that never plays.
                        print("[Craft] Speech audio session failed: \(error.localizedDescription)")
                    }
                }
                DispatchQueue.main.async(execute: start)
            }
        }

        /// Hand the audio back once nothing is left to say, so the music
        /// returns to full volume instead of staying ducked, and put back the
        /// category the app had, so the page's own media plays as before.
        ///
        /// Checked on the main thread, where the queue of utterances lives, and
        /// done on the speech queue after any setup already asked for, so a
        /// cue that arrives meanwhile reclaims the session after this.
        private func releaseAudioSessionIfSilent(retry: Bool = true, after delay: TimeInterval = Coordinator.speechReleaseAfterSilence) {
            guard pendingUtterances.isEmpty else { return }
            pendingSpeechRelease?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingSpeechRelease = nil
                guard self.pendingUtterances.isEmpty, !self.speechSynthesizer.isSpeaking else { return }
                self.deactivateSpeechAudioSession(retry: retry)
            }
            pendingSpeechRelease = work
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }

        private func deactivateSpeechAudioSession(retry: Bool) {
            speechAudioQueue.async {
                guard let previous = self.speechAudioSessionToRestore else { return }
                let session = AVAudioSession.sharedInstance()
                do {
                    try session.setActive(false, options: .notifyOthersOnDeactivation)
                } catch {
                    // Busy: the synthesizer's audio has not quite drained, or
                    // the page has its own media playing. Once more shortly
                    // covers the first; for the second, staying active is
                    // right, and the ducking still ends when the music app
                    // hears nothing more.
                    if retry {
                        DispatchQueue.main.async {
                            self.releaseAudioSessionIfSilent(retry: false, after: 0.5)
                        }
                        return
                    }
                    print("[Craft] Speech audio session release failed: \(error.localizedDescription)")
                }
                self.speechAudioSessionToRestore = nil
                try? session.setCategory(previous.0, mode: previous.1, options: previous.2)
            }
        }

        fileprivate func speechDidEnd(_ synthesizer: AVSpeechSynthesizer, _ utterance: AVSpeechUtterance, spoken: Bool) {
            if let index = pendingUtterances.firstIndex(where: { $0.utterance === utterance }) {
                let entry = pendingUtterances.remove(at: index)
                resolveCallback(entry.callbackId, result: spoken)
            }
            if synthesizer !== speechSynthesizer, !synthesizer.isSpeaking {
                retiredSpeechSynthesizers.removeAll { $0 === synthesizer }
            }
            releaseAudioSessionIfSilent()
        }

        // MARK: - Orientation Lock
        private func lockOrientation(_ orientation: String, callbackId: String?) {
            var mask: UIInterfaceOrientationMask = .all
            var uiOrientation: UIInterfaceOrientation = .unknown

            switch orientation {
            case "portrait":
                mask = .portrait
                uiOrientation = .portrait
            case "portraitUpsideDown":
                mask = .portraitUpsideDown
                uiOrientation = .portraitUpsideDown
            case "landscapeLeft":
                mask = .landscapeLeft
                uiOrientation = .landscapeLeft
            case "landscapeRight":
                mask = .landscapeRight
                uiOrientation = .landscapeRight
            case "landscape":
                mask = .landscape
                uiOrientation = .landscapeLeft
            default:
                mask = .all
            }

            lockedOrientation = mask

            DispatchQueue.main.async {
                if #available(iOS 16.0, *) {
                    guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
                    windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
                } else {
                    UIDevice.current.setValue(uiOrientation.rawValue, forKey: "orientation")
                }
                self.resolveCallback(callbackId, result: true)
            }
        }

        private func unlockOrientation(callbackId: String?) {
            lockedOrientation = nil
            DispatchQueue.main.async {
                if #available(iOS 16.0, *) {
                    guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
                    windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .all))
                }
                self.resolveCallback(callbackId, result: true)
            }
        }

        // MARK: - Deep Links
        func handleDeepLink(_ url: URL) {
            pendingDeepLink = url
            sendToWeb("craftDeepLink", data: DeepLinkManager.describe(url))
        }

        // MARK: - QR/Barcode Scanner
        private func scanQRCode(callbackId: String?) {
            #if CRAFT_PERMISSION_CAMERA && CRAFT_FEATURE_ML
            DispatchQueue.main.async {
                guard let rootVC = CraftPresenter.topViewController() else {
                    self.rejectCallback(callbackId, error: "Unable to present scanner", code: "PRESENTATION_FAILED")
                    return
                }

                if #available(iOS 16.0, *) {
                    let scannerVC = DataScannerViewController(
                        recognizedDataTypes: [.barcode()],
                        qualityLevel: .balanced,
                        isHighlightingEnabled: true
                    )
                    scannerVC.delegate = self
                    self.pendingCallbackId = callbackId
                    rootVC.present(scannerVC, animated: true) {
                        try? scannerVC.startScanning()
                    }
                } else {
                    self.rejectCallback(callbackId, error: "QR scanning requires iOS 16+")
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - File Picker
        private func pickFile(types: [String]?, callbackId: String?) {
            DispatchQueue.main.async {
                guard let rootVC = CraftPresenter.topViewController() else {
                    self.rejectCallback(callbackId, error: "Unable to present file picker", code: "PRESENTATION_FAILED")
                    return
                }

                var allowedTypes: [UTType] = [.item]
                if let types = types {
                    let parsed = types.compactMap { UTType(mimeType: $0) ?? UTType(filenameExtension: $0) }
                    if !parsed.isEmpty { allowedTypes = parsed }
                }

                let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedTypes)
                picker.delegate = self
                picker.allowsMultipleSelection = false
                self.pendingCallbackId = callbackId
                rootVC.present(picker, animated: true)
            }
        }

        // MARK: - File Download
        private final class CraftDownloadSessionDelegate: NSObject, URLSessionDownloadDelegate {
            struct Failure: Error {
                let message: String
                let code: String?
            }

            static let maxRedirects = 10
            static let defaultMaxBytes: Int64 = 100 * 1024 * 1024
            private let isAllowed: (URL) -> Bool
            private let maxBytes: Int64
            private let destinationURL: URL?
            private let onComplete: ((Result<String, Failure>) -> Void)?
            private let lock = NSLock()
            private var redirectCount = 0
            private var _redirectError: String?
            private var tooLarge = false
            private var savedPath: String?
            private var finishError: Failure?
            private var completed = false

            var redirectError: String? {
                lock.lock()
                defer { lock.unlock() }
                return _redirectError
            }

            init(
                isAllowed: @escaping (URL) -> Bool,
                maxBytes: Int64 = defaultMaxBytes,
                destinationURL: URL? = nil,
                onComplete: ((Result<String, Failure>) -> Void)? = nil
            ) {
                self.isAllowed = isAllowed
                self.maxBytes = maxBytes
                self.destinationURL = destinationURL
                self.onComplete = onComplete
            }

            static func sameOrigin(_ a: URL?, _ b: URL?) -> Bool {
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
                redirectCount += 1
                let count = redirectCount
                if count > Self.maxRedirects {
                    _redirectError = "Too many redirects"
                    lock.unlock()
                    task.cancel()
                    completionHandler(nil)
                    return
                }
                guard let targetURL = request.url, isAllowed(targetURL) else {
                    _redirectError = "Blocked or invalid redirect target"
                    lock.unlock()
                    task.cancel()
                    completionHandler(nil)
                    return
                }
                let sourceURL = response.url ?? task.currentRequest?.url ?? task.originalRequest?.url
                if sourceURL?.scheme?.lowercased() == "https", targetURL.scheme?.lowercased() == "http" {
                    _redirectError = "Blocked or invalid redirect target"
                    lock.unlock()
                    task.cancel()
                    completionHandler(nil)
                    return
                }
                lock.unlock()
                var forwarded = request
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
                if totalBytesWritten > maxBytes || (totalBytesExpectedToWrite > 0 && totalBytesExpectedToWrite > maxBytes) {
                    lock.lock()
                    tooLarge = true
                    lock.unlock()
                    downloadTask.cancel()
                }
            }

            func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
                lock.lock()
                let blocked = _redirectError != nil || tooLarge
                lock.unlock()
                guard !blocked else { return }

                guard let http = downloadTask.response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
                    lock.lock()
                    finishError = Failure(message: "Download failed with HTTP status \(status)", code: "NETWORK_ERROR")
                    lock.unlock()
                    return
                }
                let fileSize = ((try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value) ?? 0
                if fileSize > maxBytes || (http.expectedContentLength > 0 && http.expectedContentLength > maxBytes) {
                    lock.lock()
                    tooLarge = true
                    lock.unlock()
                    return
                }
                guard let destinationURL else {
                    lock.lock()
                    finishError = Failure(message: "Download failed", code: nil)
                    lock.unlock()
                    return
                }
                do {
                    let fm = FileManager.default
                    if fm.fileExists(atPath: destinationURL.path) {
                        _ = try fm.replaceItemAt(destinationURL, withItemAt: location)
                    } else {
                        try fm.moveItem(at: location, to: destinationURL)
                    }
                    lock.lock()
                    savedPath = destinationURL.path
                    lock.unlock()
                } catch {
                    lock.lock()
                    finishError = Failure(message: error.localizedDescription, code: nil)
                    lock.unlock()
                }
            }

            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
                lock.lock()
                guard !completed else { lock.unlock(); return }
                completed = true
                let redirErr = _redirectError
                let oversized = tooLarge
                let moveErr = finishError
                let path = savedPath
                lock.unlock()

                guard let onComplete else { return }
                if let redirErr {
                    onComplete(.failure(Failure(message: redirErr, code: "NETWORK_ERROR")))
                    return
                }
                if oversized {
                    onComplete(.failure(Failure(message: "File downloads are limited to \(maxBytes) bytes", code: "RESPONSE_TOO_LARGE")))
                    return
                }
                if let moveErr {
                    onComplete(.failure(moveErr))
                    return
                }
                if let error {
                    onComplete(.failure(Failure(message: error.localizedDescription, code: nil)))
                    return
                }
                guard let path else {
                    onComplete(.failure(Failure(message: "Download failed", code: nil)))
                    return
                }
                onComplete(.success(path))
            }
        }

        private func isAllowedDownloadURL(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased() else { return false }
            if scheme == "https" { return url.host?.isEmpty == false && url.user == nil && url.password == nil }
            if scheme == "http" {
                return url.user == nil && url.password == nil && isLoopbackHost(url.host)
            }
            return false
        }

        static func safeDocumentFileURL(filename: String, in documentsPath: URL) -> URL? {
            let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.hasPrefix("."),
                  !trimmed.contains("/"),
                  !trimmed.contains("\\"),
                  !trimmed.contains(".."),
                  !trimmed.unicodeScalars.contains(where: { $0.value == 0 || $0.value < 0x20 }) else {
                return nil
            }
            let base = documentsPath.standardizedFileURL.resolvingSymlinksInPath()
            let destinationURL = base.appendingPathComponent(trimmed).standardizedFileURL
            guard destinationURL.standardizedFileURL.path.hasPrefix(base.path + "/"),
                  destinationURL.deletingLastPathComponent().path == base.path else {
                return nil
            }
            return destinationURL
        }

        private func downloadFile(url: String, filename: String, callbackId: String?) {
            guard let downloadURL = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)), isAllowedDownloadURL(downloadURL) else {
                rejectCallback(callbackId, error: "Unsupported download URL scheme", code: "INVALID_URL")
                return
            }

            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            guard let destinationURL = Self.safeDocumentFileURL(filename: filename, in: documentsPath) else {
                rejectCallback(callbackId, error: "Invalid filename", code: "INVALID_FILENAME")
                return
            }

            let delegate = CraftDownloadSessionDelegate(
                isAllowed: { [weak self] candidate in
                    self?.isAllowedDownloadURL(candidate) ?? false
                },
                destinationURL: destinationURL,
                onComplete: { [weak self] result in
                    switch result {
                    case .success(let path):
                        self?.resolveCallback(callbackId, result: path)
                    case .failure(let failure):
                        if let code = failure.code {
                            self?.rejectCallback(callbackId, error: failure.message, code: code)
                        } else {
                            self?.rejectCallback(callbackId, error: failure.message)
                        }
                    }
                }
            )
            let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
            let task = session.downloadTask(with: downloadURL)
            task.resume()
            session.finishTasksAndInvalidate()
        }

        private func saveFile(data: String, filename: String, callbackId: String?) {
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            guard let fileURL = Self.safeDocumentFileURL(filename: filename, in: documentsPath) else {
                rejectCallback(callbackId, error: "Invalid filename", code: "INVALID_FILENAME")
                return
            }

            do {
                if data.hasPrefix("data:") {
                    // Base64 data URL
                    let parts = data.components(separatedBy: ",")
                    guard parts.count == 2, let fileData = Data(base64Encoded: parts[1]) else {
                        rejectCallback(callbackId, error: "Malformed data URL", code: "INVALID_DATA")
                        return
                    }
                    try fileData.write(to: fileURL, options: .atomic)
                } else {
                    // Plain text
                    try data.write(to: fileURL, atomically: true, encoding: .utf8)
                }
                resolveCallback(callbackId, result: fileURL.path)
            } catch {
                rejectCallback(callbackId, error: error.localizedDescription)
            }
        }

        // MARK: - Social Auth (Apple Sign In)
        private func signInWithApple(nonce: String?, callbackId: String?) {
            // The same sheet a native screen asks for (CraftNativeUI.swift).
            DispatchQueue.main.async {
                CraftSignInWithApple.shared.signIn(nonce: nonce) { [weak self] result in
                    switch result {
                    case .success(let value): self?.resolveCallback(callbackId, result: value)
                    case .failure(let failure): self?.rejectCallback(callbackId, error: failure.message, code: failure.code)
                    }
                }
            }
        }

        // MARK: - Audio Recording
        private func startAudioRecording(callbackId: String?) {
            #if CRAFT_PERMISSION_MICROPHONE
            AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                guard granted else {
                    self?.rejectCallback(callbackId, error: "Microphone permission denied")
                    return
                }

                DispatchQueue.main.async {
                    guard let self else { return }
                    self.audioRecorder?.stop()
                    self.audioRecorder = nil
                    if let stale = self.recordingURL {
                        try? FileManager.default.removeItem(at: stale)
                        self.recordingURL = nil
                    }

                    let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    let audioFilename = documentsPath.appendingPathComponent("recording_\(UUID().uuidString).m4a")

                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 44100.0,
                        AVNumberOfChannelsKey: 2,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                    ]

                    do {
                        try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default)
                        try AVAudioSession.sharedInstance().setActive(true)

                        let recorder = try AVAudioRecorder(url: audioFilename, settings: settings)
                        guard recorder.record() else {
                            try? FileManager.default.removeItem(at: audioFilename)
                            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                            self.rejectCallback(callbackId, error: "Failed to start audio recording")
                            return
                        }
                        self.audioRecorder = recorder
                        self.recordingURL = audioFilename
                        self.resolveCallback(callbackId, result: true)
                    } catch {
                        try? FileManager.default.removeItem(at: audioFilename)
                        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                        self.rejectCallback(callbackId, error: error.localizedDescription)
                    }
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopAudioRecording(callbackId: String?) {
            #if CRAFT_PERMISSION_MICROPHONE
            audioRecorder?.stop()
            audioRecorder = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

            if let url = recordingURL, FileManager.default.fileExists(atPath: url.path) {
                if let data = try? Data(contentsOf: url) {
                    try? FileManager.default.removeItem(at: url)
                    let base64 = "data:audio/m4a;base64," + data.base64EncodedString()
                    resolveCallback(callbackId, result: base64)
                } else {
                    resolveCallback(callbackId, result: url.path)
                }
            } else {
                rejectCallback(callbackId, error: "No recording found")
            }
            recordingURL = nil

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Video Recording
        private func startVideoRecording(callbackId: String?) {
            #if CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async {
                guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                    self.rejectCallback(callbackId, error: "Camera not available")
                    return
                }

                guard let rootVC = CraftPresenter.topViewController() else {
                    self.rejectCallback(callbackId, error: "Unable to present camera", code: "PRESENTATION_FAILED")
                    return
                }

                let picker = UIImagePickerController()
                picker.sourceType = .camera
                picker.mediaTypes = ["public.movie"]
                picker.videoQuality = .typeMedium
                picker.delegate = self
                self.pendingCallbackId = callbackId
                rootVC.present(picker, animated: true)
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Shake Gesture

        /// The accelerometer, watched for a shake while the app is in front.
        ///
        /// Deliberately not `startDeviceMotionUpdates`: that fuses attitude and
        /// gravity every sample, and a shake needs neither. Raw acceleration at
        /// 20 Hz is enough to see one and costs a fraction of the same watch.
        ///
        /// Armed on foreground and disarmed on background, because the sensor
        /// is the whole cost of this feature and nobody can shake a phone at an
        /// app they cannot see.
        private func armShakeGesture() {
            #if CRAFT_PERMISSION_MOTION
            guard config.enableShakeGesture, shakeMotion == nil else { return }
            let manager = CMMotionManager()
            guard manager.isAccelerometerAvailable else { return }
            manager.accelerometerUpdateInterval = 1.0 / 20.0
            shakeMotion = manager
            manager.startAccelerometerUpdates(to: .main) { [weak self] sample, _ in
                guard let self, let sample else { return }
                self.readShake(sample.acceleration)
            }
            #endif
        }

        private func disarmShakeGesture() {
            #if CRAFT_PERMISSION_MOTION
            shakeMotion?.stopAccelerometerUpdates()
            shakeMotion = nil
            #endif
        }

        #if CRAFT_PERMISSION_MOTION
        private func readShake(_ force: CMAcceleration) {
            // Total force, gravity included, so a phone at rest reads 1g and
            // the threshold is what a deliberate shake adds on top of it. At
            // 2.2g a pocket, a footfall and setting the phone down are all
            // below it, which is what a fitness app has to clear.
            let magnitude = sqrt(force.x * force.x + force.y * force.y + force.z * force.z)
            guard magnitude >= 2.2 else { return }
            let now = Date()
            // One event per gesture, not one per sample. A shake is a second
            // or two of samples over the threshold, and every one of them
            // would otherwise be reported as its own shake.
            if let lastShakeAt, now.timeIntervalSince(lastShakeAt) < 2.0 { return }
            lastShakeAt = now
            sendToWeb("shake", data: ["force": magnitude])
        }
        #endif

        // MARK: - Motion Sensors
        #if CRAFT_PERMISSION_MOTION
        private func beginMotionUpdates(intervalMs: Double) {
            guard let motionManager = motionManager, motionManager.isDeviceMotionAvailable else { return }
            let clampedMs = max(16.0, intervalMs.isFinite ? intervalMs : 100.0)
            motionIntervalMs = clampedMs
            motionManager.deviceMotionUpdateInterval = clampedMs / 1000.0
            motionManager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, _ in
                guard let motion = motion else { return }
                self?.sendToWeb("craftMotionUpdate", data: [
                    "acceleration": [
                        "x": motion.userAcceleration.x,
                        "y": motion.userAcceleration.y,
                        "z": motion.userAcceleration.z
                    ],
                    "rotation": [
                        "alpha": motion.attitude.yaw,
                        "beta": motion.attitude.pitch,
                        "gamma": motion.attitude.roll
                    ],
                    "gravity": [
                        "x": motion.gravity.x,
                        "y": motion.gravity.y,
                        "z": motion.gravity.z
                    ]
                ])
            }
        }
        #endif

        private func startMotionUpdates(interval: Double, callbackId: String?) {
            #if CRAFT_PERMISSION_MOTION
            guard let motionManager = motionManager, motionManager.isDeviceMotionAvailable else {
                rejectCallback(callbackId, error: "Motion sensors not available")
                return
            }

            motionPausedForBackground = false
            isMotionUpdating = true
            beginMotionUpdates(intervalMs: interval)
            resolveCallback(callbackId, result: true)

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopMotionUpdates() {
            #if CRAFT_PERMISSION_MOTION
            motionManager?.stopDeviceMotionUpdates()
            motionPausedForBackground = false
            isMotionUpdating = false

            #else

            #endif
        }

        // MARK: - Local Database (SQLite)
        #if CRAFT_FEATURE_DATABASE
        /// SQLite copies what it is given only when told to (SQLITE_TRANSIENT);
        /// with a nil destructor it keeps a pointer to a Swift string that is
        /// freed as soon as the bind call returns, and stores whatever is there
        /// later.
        private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        /// Binds JSON-bridged values: strings, integers as 64-bit (JS numbers
        /// that are whole, such as millisecond timestamps), other numbers as
        /// doubles, booleans as 0/1, and null.
        private func bindParameters(_ statement: OpaquePointer?, _ params: [Any]) {
            for (index, param) in params.enumerated() {
                let idx = Int32(index + 1)
                if let str = param as? String {
                    sqlite3_bind_text(statement, idx, str, -1, sqliteTransient)
                } else if let number = param as? NSNumber {
                    if CFGetTypeID(number) == CFBooleanGetTypeID() {
                        sqlite3_bind_int64(statement, idx, number.boolValue ? 1 : 0)
                    } else if CFNumberIsFloatType(number), number.doubleValue.rounded() != number.doubleValue {
                        sqlite3_bind_double(statement, idx, number.doubleValue)
                    } else {
                        sqlite3_bind_int64(statement, idx, number.int64Value)
                    }
                } else {
                    sqlite3_bind_null(statement, idx)
                }
            }
        }

        private static func hasTrailingSQL(_ tail: UnsafePointer<CChar>?) -> Bool {
            guard let tail else { return false }
            return !String(cString: tail).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        #endif

        private func dbExecute(sql: String, params: [Any]?, callbackId: String?) {
            #if CRAFT_FEATURE_DATABASE
            dbQueue.async { [weak self] in
                guard let self else { return }
                guard let db = self.db else {
                    self.rejectCallback(callbackId, error: "Database not initialized")
                    return
                }

                var statement: OpaquePointer?
                var tail: UnsafePointer<CChar>?
                defer { if statement != nil { sqlite3_finalize(statement) } }
                if sqlite3_prepare_v2(db, sql, -1, &statement, &tail) == SQLITE_OK {
                    if Self.hasTrailingSQL(tail) {
                        self.rejectCallback(callbackId, error: "Multiple SQL statements are not allowed", code: "INVALID_SQL")
                        return
                    }
                    guard statement != nil else {
                        self.rejectCallback(callbackId, error: "Empty SQL statement", code: "INVALID_SQL")
                        return
                    }
                    if let params = params {
                        self.bindParameters(statement, params)
                    }

                    if sqlite3_step(statement) == SQLITE_DONE {
                        let rowsAffected = sqlite3_changes(db)
                        let lastInsertId = sqlite3_last_insert_rowid(db)
                        self.resolveCallback(callbackId, result: ["rowsAffected": rowsAffected, "lastInsertId": lastInsertId])
                    } else {
                        let error = String(cString: sqlite3_errmsg(db))
                        self.rejectCallback(callbackId, error: error)
                    }
                } else {
                    let error = String(cString: sqlite3_errmsg(db))
                    self.rejectCallback(callbackId, error: error)
                }
            }
            #else
            rejectCallback(callbackId, error: "Local database was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func dbQuery(sql: String, params: [Any]?, callbackId: String?) {
            #if CRAFT_FEATURE_DATABASE
            dbQueue.async { [weak self] in
                guard let self else { return }
                guard let db = self.db else {
                    self.rejectCallback(callbackId, error: "Database not initialized")
                    return
                }

                var statement: OpaquePointer?
                var tail: UnsafePointer<CChar>?
                defer { if statement != nil { sqlite3_finalize(statement) } }
                var results: [[String: Any]] = []

                if sqlite3_prepare_v2(db, sql, -1, &statement, &tail) == SQLITE_OK {
                    if Self.hasTrailingSQL(tail) {
                        self.rejectCallback(callbackId, error: "Multiple SQL statements are not allowed", code: "INVALID_SQL")
                        return
                    }
                    guard let statement else {
                        self.rejectCallback(callbackId, error: "Empty SQL statement", code: "INVALID_SQL")
                        return
                    }
                    guard sqlite3_stmt_readonly(statement) != 0 else {
                        self.rejectCallback(callbackId, error: "dbQuery only allows read-only statements", code: "READONLY_VIOLATION")
                        return
                    }
                    if let params = params {
                        self.bindParameters(statement, params)
                    }

                    let columnCount = sqlite3_column_count(statement)
                    var totalBytes = 0

                    while results.count < Self.maxQueryRows, totalBytes < Self.maxQueryBytes, sqlite3_step(statement) == SQLITE_ROW {
                        var row: [String: Any] = [:]
                        for i in 0..<columnCount {
                            let columnName = String(cString: sqlite3_column_name(statement, i))
                            let type = sqlite3_column_type(statement, i)
                            totalBytes += columnName.utf8.count

                            switch type {
                            case SQLITE_INTEGER:
                                // 64-bit: millisecond timestamps overflow Int32.
                                row[columnName] = sqlite3_column_int64(statement, i)
                                totalBytes += 8
                            case SQLITE_FLOAT:
                                row[columnName] = sqlite3_column_double(statement, i)
                                totalBytes += 8
                            case SQLITE_TEXT:
                                if let text = sqlite3_column_text(statement, i) {
                                    let str = String(cString: text)
                                    totalBytes += str.utf8.count
                                    row[columnName] = str
                                }
                            case SQLITE_BLOB:
                                if let bytes = sqlite3_column_blob(statement, i) {
                                    let count = Int(sqlite3_column_bytes(statement, i))
                                    totalBytes += count
                                    row[columnName] = Data(bytes: bytes, count: count).base64EncodedString()
                                }
                            case SQLITE_NULL:
                                row[columnName] = NSNull()
                            default:
                                break
                            }
                        }
                        results.append(row)
                    }

                    self.resolveCallback(callbackId, result: results)
                } else {
                    let error = String(cString: sqlite3_errmsg(db))
                    self.rejectCallback(callbackId, error: error)
                }
            }
            #else
            rejectCallback(callbackId, error: "Local database was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Bluetooth
        private func startBluetoothScan(callbackId: String?) {
            #if CRAFT_PERMISSION_BLUETOOTH
            centralManager = CBCentralManager(delegate: self, queue: nil)
            pendingCallbackId = callbackId
            // Scanning starts in centralManagerDidUpdateState

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopBluetoothScan() {
            #if CRAFT_PERMISSION_BLUETOOTH
            centralManager?.stopScan()
            centralManager = nil
            discoveredPeripherals.removeAll()

            #else

            #endif
        }

        // MARK: - NFC
        private func scanNFC(callbackId: String?) {
            #if CRAFT_PERMISSION_NFC
            guard NFCNDEFReaderSession.readingAvailable else {
                rejectCallback(callbackId, error: "NFC not available")
                return
            }

            pendingCallbackId = callbackId
            let session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: true)
            session.alertMessage = "Hold your iPhone near the NFC tag"
            session.begin()

            #else
            rejectCallback(callbackId, error: "NFC was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Health
        // HealthKit itself is CraftHealth.swift, shared with native screens.
        #if CRAFT_PERMISSION_HEALTH
        private func answer(_ callbackId: String?, _ result: Result<Any, CraftHealthError>) {
            switch result {
            case .success(let value): resolveCallback(callbackId, result: value)
            case .failure(let failure): rejectCallback(callbackId, error: failure.message, code: failure.code)
            }
        }
        #endif

        private func requestHealthAuthorization(types: [String], readOnly: Bool = false, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.requestAuthorization(types: types, readOnly: readOnly) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getHealthData(type: String, startDate: Double?, endDate: Double?, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.getData(type: type, startDate: startDate, endDate: endDate) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func saveHealthWorkout(body: [String: Any], callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.saveWorkout(body: body) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getHealthWorkouts(startDate: Double?, endDate: Double?, limit: Int?, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.getWorkouts(startDate: startDate, endDate: endDate, limit: limit) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getHealthDailyStatistics(type: String, startDate: Double?, endDate: Double?, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.getDailyStatistics(type: type, startDate: startDate, endDate: endDate) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getHealthHeartRateSamples(startDate: Double?, endDate: Double?, limit: Int?, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.getHeartRateSamples(startDate: startDate, endDate: endDate, limit: limit) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getHealthSleepIntervals(startDate: Double?, endDate: Double?, callbackId: String?) {
            #if CRAFT_PERMISSION_HEALTH
            CraftHealth.shared.getSleepIntervals(startDate: startDate, endDate: endDate) { [weak self] in self?.answer(callbackId, $0) }
            #else
            rejectCallback(callbackId, error: "HealthKit was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Apple Music
        // The player itself is CraftMusic.swift.
        private func musicControl(_ command: String, restartAfter: Double?, callbackId: String?) {
            #if CRAFT_APPLE_MUSIC
            DispatchQueue.main.async {
                CraftMusic.shared.control(command, restartAfter: restartAfter) { [weak self] result in
                    switch result {
                    case .success(let snapshot): self?.resolveCallback(callbackId, result: snapshot)
                    case .failure(let failure): self?.rejectCallback(callbackId, error: failure.message, code: failure.code)
                    }
                }
            }
            #else
            rejectCallback(callbackId, error: "Apple Music was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        /// Every change of song or playback state reaches the page as
        /// `craftMusicChange`, carrying the same snapshot musicGetNowPlaying
        /// answers with.
        private func musicObserve(_ enabled: Bool, callbackId: String?) {
            #if CRAFT_APPLE_MUSIC
            DispatchQueue.main.async {
                CraftMusic.shared.observe(enabled ? { [weak self] snapshot in self?.sendToWeb("craftMusicChange", data: snapshot) } : nil)
                self.resolveCallback(callbackId, result: enabled)
            }
            #else
            rejectCallback(callbackId, error: "Apple Music was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Live Activities
        private func liveActivity(method: String, args: [Any], callbackId: String?) {
            #if CRAFT_FEATURE_LIVE_ACTIVITIES
            let token = armDeadline(Coordinator.liveActivityDeadline, callbackId: callbackId, error: "Live Activity request timed out")
            CraftLiveActivities.perform(method: method, args: args, enabled: config.enableLiveActivities, appName: config.appName, healthEnabled: config.enableHealthKit, pushEnabled: config.enablePushNotifications) { [weak self] result in
                guard let self, self.claimDeadline(token) else { return }
                switch result {
                case .success(let value): self.resolveCallback(callbackId, result: value)
                case .failure(let error): self.rejectCallback(callbackId, error: error.message)
                }
            }
            #else
            rejectCallback(callbackId, error: "Live Activities were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func startLiveActivity(body: [String: Any], callbackId: String?) {
            liveActivity(method: "start", args: [body], callbackId: callbackId)
        }
        private func updateLiveActivity(body: [String: Any], callbackId: String?) {
            liveActivity(method: "update", args: [body["id"] ?? NSNull(), body], callbackId: callbackId)
        }
        private func endLiveActivity(body: [String: Any], callbackId: String?) {
            liveActivity(method: "end", args: [body["id"] ?? NSNull(), body], callbackId: callbackId)
        }

        // MARK: - Screen Capture
        private func takeScreenshot(callbackId: String?) {
            DispatchQueue.main.async {
                guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                      let window = windowScene.windows.first else {
                    self.rejectCallback(callbackId, error: "No window available")
                    return
                }

                let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                let image = renderer.image { context in
                    window.layer.render(in: context.cgContext)
                }

                if let imageData = image.pngData() {
                    let base64 = "data:image/png;base64," + imageData.base64EncodedString()
                    self.resolveCallback(callbackId, result: base64)
                } else {
                    self.rejectCallback(callbackId, error: "Failed to capture screenshot")
                }
            }
        }

        // MARK: - Background Tasks
        private var registeredBackgroundTasks: Set<String> = []

        private func registerBackgroundTask(taskId: String, callbackId: String?) {
            let fullTaskId = "\(Bundle.main.bundleIdentifier ?? "com.craft.app").\(taskId)"
            registeredBackgroundTasks.insert(fullTaskId)
            resolveCallback(callbackId, result: ["taskId": fullTaskId, "registered": true])
        }

        private func scheduleBackgroundTask(taskId: String, delay: Double, requiresNetwork: Bool, requiresCharging: Bool, callbackId: String?) {
            #if CRAFT_FEATURE_BACKGROUND_TASKS
            let fullTaskId = "\(Bundle.main.bundleIdentifier ?? "com.craft.app").\(taskId)"

            // Use BGAppRefreshTaskRequest for short tasks (default)
            let request = BGAppRefreshTaskRequest(identifier: fullTaskId)
            request.earliestBeginDate = Date(timeIntervalSinceNow: delay)

            do {
                try BGTaskScheduler.shared.submit(request)
                resolveCallback(callbackId, result: ["taskId": fullTaskId, "scheduled": true])
            } catch {
                rejectCallback(callbackId, error: error.localizedDescription)
            }
            #else
            rejectCallback(callbackId, error: "Background tasks were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func cancelBackgroundTask(taskId: String, callbackId: String?) {
            #if CRAFT_FEATURE_BACKGROUND_TASKS
            let fullTaskId = "\(Bundle.main.bundleIdentifier ?? "com.craft.app").\(taskId)"
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: fullTaskId)
            resolveCallback(callbackId, result: ["taskId": fullTaskId, "cancelled": true])
            #else
            rejectCallback(callbackId, error: "Background tasks were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func cancelAllBackgroundTasks(callbackId: String?) {
            #if CRAFT_FEATURE_BACKGROUND_TASKS
            BGTaskScheduler.shared.cancelAllTaskRequests()
            resolveCallback(callbackId, result: ["cancelled": true])
            #else
            rejectCallback(callbackId, error: "Background tasks were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - PDF Viewer
        private var pdfViewController: UIViewController?

        private func openPDF(source: String, page: Int, callbackId: String?) {
            #if CRAFT_FEATURE_PDF
            DispatchQueue.main.async {
                guard let rootVC = CraftPresenter.topViewController() else {
                    self.rejectCallback(callbackId, error: "No root view controller")
                    return
                }

                var pdfDocument: PDFDocument?

                // Check if source is a URL or base64 data
                if source.hasPrefix("data:") {
                    // Base64 encoded PDF
                    let base64String = source.replacingOccurrences(of: "data:application/pdf;base64,", with: "")
                    if let data = Data(base64Encoded: base64String) {
                        pdfDocument = PDFDocument(data: data)
                    }
                } else if let url = URL(string: source) {
                    // URL - could be remote or local
                    pdfDocument = PDFDocument(url: url)
                }

                guard let document = pdfDocument else {
                    self.rejectCallback(callbackId, error: "Failed to load PDF")
                    return
                }

                let pdfView = PDFView(frame: .zero)
                pdfView.document = document
                pdfView.autoScales = true
                pdfView.displayMode = .singlePageContinuous
                pdfView.displayDirection = .vertical

                // Go to specific page if requested
                if page > 0, let targetPage = document.page(at: page) {
                    pdfView.go(to: targetPage)
                }

                let vc = UIViewController()
                vc.view = pdfView
                vc.view.backgroundColor = .systemBackground
                vc.modalPresentationStyle = .fullScreen

                // Add close button
                let closeButton = UIButton(type: .system)
                closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
                closeButton.tintColor = .systemGray
                closeButton.addTarget(self, action: #selector(self.dismissPDF), for: .touchUpInside)
                closeButton.translatesAutoresizingMaskIntoConstraints = false
                vc.view.addSubview(closeButton)

                NSLayoutConstraint.activate([
                    closeButton.topAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.topAnchor, constant: 16),
                    closeButton.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -16),
                    closeButton.widthAnchor.constraint(equalToConstant: 32),
                    closeButton.heightAnchor.constraint(equalToConstant: 32)
                ])

                self.pdfViewController = vc
                rootVC.present(vc, animated: true)
                self.resolveCallback(callbackId, result: ["opened": true, "pageCount": document.pageCount])
            }
            #else
            rejectCallback(callbackId, error: "PDF viewer was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        @objc private func dismissPDF() {
            pdfViewController?.dismiss(animated: true)
            pdfViewController = nil
        }

        private func closePDF(callbackId: String?) {
            DispatchQueue.main.async {
                self.pdfViewController?.dismiss(animated: true)
                self.pdfViewController = nil
                self.resolveCallback(callbackId, result: true)
            }
        }

        // MARK: - Contacts Picker
        private func pickContact(multiple: Bool, callbackId: String?) {
            #if CRAFT_PERMISSION_CONTACTS
            DispatchQueue.main.async {
                guard let rootVC = CraftPresenter.topViewController() else {
                    self.rejectCallback(callbackId, error: "No root view controller")
                    return
                }

                self.pendingCallbackId = callbackId

                let picker = CNContactPickerViewController()
                picker.delegate = self
                picker.predicateForEnablingContact = NSPredicate(value: true)

                if multiple {
                    picker.predicateForSelectionOfContact = nil
                } else {
                    picker.predicateForSelectionOfContact = NSPredicate(value: true)
                }

                rootVC.present(picker, animated: true)
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - App Shortcuts
        private func setAppShortcuts(shortcuts: [[String: Any]], callbackId: String?) {
            var shortcutItems: [UIApplicationShortcutItem] = []

            for shortcut in shortcuts {
                guard let type = shortcut["type"] as? String,
                      let title = shortcut["title"] as? String else { continue }

                let subtitle = shortcut["subtitle"] as? String
                let iconName = shortcut["iconName"] as? String

                var icon: UIApplicationShortcutIcon?
                if let name = iconName {
                    icon = UIApplicationShortcutIcon(systemImageName: name)
                }

                let item = UIApplicationShortcutItem(
                    type: type,
                    localizedTitle: title,
                    localizedSubtitle: subtitle,
                    icon: icon,
                    userInfo: shortcut["userInfo"] as? [String: NSSecureCoding]
                )
                shortcutItems.append(item)
            }

            DispatchQueue.main.async {
                UIApplication.shared.shortcutItems = shortcutItems
                self.resolveCallback(callbackId, result: ["count": shortcutItems.count])
            }
        }

        private func clearAppShortcuts(callbackId: String?) {
            DispatchQueue.main.async {
                UIApplication.shared.shortcutItems = nil
                self.resolveCallback(callbackId, result: true)
            }
        }

        // MARK: - Keychain Sharing
        private func setSharedKeychainItem(key: String, value: String, group: String?, callbackId: String?) {
            let data = value.data(using: .utf8)!

            var deleteQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.sharedKeychainService,
                kSecAttrAccount as String: key
            ]
            if let accessGroup = group {
                deleteQuery[kSecAttrAccessGroup as String] = accessGroup
            }
            SecItemDelete(deleteQuery as CFDictionary)
            _ = Self.deletePerBundleSharedKeychainItem(account: key, accessGroup: group)

            var addQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.sharedKeychainService,
                kSecAttrAccount as String: key,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ]
            // Add access group if specified (requires Keychain Sharing entitlement)
            if let accessGroup = group {
                addQuery[kSecAttrAccessGroup as String] = accessGroup
            }

            let status = SecItemAdd(addQuery as CFDictionary, nil)
            CraftKeychain.forget(account: key)
            if status == errSecSuccess {
                resolveCallback(callbackId, result: ["success": true, "key": key])
            } else {
                rejectCallback(callbackId, error: "Keychain error: \(status)")
            }
        }

        /// v0.0.565's setSharedItem with no group, or the app's own, wrote
        /// the very item the page's secure storage did (no service), which
        /// the launch migration moves to `<bundleId>.secure`. Such a shared
        /// item is read and removed there too.
        private static func sharedItemIsSecureStorage(group: String?) -> Bool {
            guard let group, !group.isEmpty else { return true }
            return group == CraftSecureItems.defaultAccessGroup
        }

        private func getSharedKeychainItem(key: String, group: String?, callbackId: String?) {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.sharedKeychainService,
                kSecAttrAccount as String: key,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]

            if let accessGroup = group {
                query[kSecAttrAccessGroup as String] = accessGroup
            }

            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)

            if status == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) {
                resolveCallback(callbackId, result: ["value": value, "key": key])
            } else if status == errSecItemNotFound {
                if let earlier = Self.readSharedKeychainItem(service: Self.perBundleSharedKeychainService, account: key, accessGroup: group) {
                    resolveCallback(callbackId, result: ["value": earlier, "key": key])
                } else if let legacy = Self.readLegacyUnservicedKeychainItem(account: key, accessGroup: group) {
                    resolveCallback(callbackId, result: ["value": legacy, "key": key])
                } else if Self.sharedItemIsSecureStorage(group: group),
                          let migrated = CraftSecureItems.value(service: Self.secureStorageService, account: key) {
                    resolveCallback(callbackId, result: ["value": migrated, "key": key])
                } else {
                    resolveCallback(callbackId, result: ["value": NSNull(), "key": key])
                }
            } else {
                rejectCallback(callbackId, error: "Keychain error: \(status)")
            }
        }

        private func removeSharedKeychainItem(key: String, group: String?, callbackId: String?) {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: Self.sharedKeychainService,
                kSecAttrAccount as String: key
            ]

            if let accessGroup = group {
                query[kSecAttrAccessGroup as String] = accessGroup
            }

            let status = SecItemDelete(query as CFDictionary)
            // The unserviced copy from before, which getSharedKeychainItem
            // still falls back to: a removal must not bring it back. And, in
            // the app's own group, where it was the page's secure-storage
            // item, the copy the launch migration moved there.
            let legacyOk = CraftSecureItems.deleteUnserviced(account: key, accessGroup: group)
                && Self.deletePerBundleSharedKeychainItem(account: key, accessGroup: group)
            let migratedOk = Self.sharedItemIsSecureStorage(group: group)
                ? CraftSession.observe(key: key, config: config) {
                    CraftSecureItems.delete(service: Self.secureStorageService, account: key)
                }
                : true
            CraftKeychain.forget(account: key)
            if (status == errSecSuccess || status == errSecItemNotFound) && legacyOk && migratedOk {
                resolveCallback(callbackId, result: ["success": true, "key": key])
            } else {
                rejectCallback(callbackId, error: "Keychain error: \(status)")
            }
        }

        // MARK: - Local Auth Persistence
        private var biometricSessionExpiry: Date?
        private var biometricSessionDuration: TimeInterval = 300 // 5 minutes default

        private func setBiometricPersistence(enabled: Bool, duration: Double, callbackId: String?) {
            if enabled {
                biometricSessionDuration = duration
                biometricSessionExpiry = Date(timeIntervalSinceNow: duration)
                resolveCallback(callbackId, result: ["enabled": true, "duration": duration, "expiresAt": biometricSessionExpiry!.timeIntervalSince1970 * 1000])
            } else {
                biometricSessionExpiry = nil
                resolveCallback(callbackId, result: ["enabled": false])
            }
        }

        private func checkBiometricPersistence(callbackId: String?) {
            if let expiry = biometricSessionExpiry {
                let isValid = Date() < expiry
                let remaining = isValid ? expiry.timeIntervalSince(Date()) : 0
                resolveCallback(callbackId, result: ["isValid": isValid, "remainingSeconds": remaining])
            } else {
                resolveCallback(callbackId, result: ["isValid": false, "remainingSeconds": 0])
            }
        }

        private func clearBiometricPersistence(callbackId: String?) {
            biometricSessionExpiry = nil
            resolveCallback(callbackId, result: ["cleared": true])
        }

        // MARK: - AR (ARKit)
        #if CRAFT_FEATURE_AR
        private var arSession: ARSession?
        private var arView: ARSCNView?
        private var arObjects: [String: SCNNode] = [:]
        private var detectedPlanes: [UUID: ARPlaneAnchor] = [:]
        #endif

        private func startAR(options: [String: Any], callbackId: String?) {
            #if CRAFT_FEATURE_AR && CRAFT_PERMISSION_CAMERA
            guard ARWorldTrackingConfiguration.isSupported else {
                rejectCallback(callbackId, error: "AR not supported on this device")
                return
            }

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }

                // Create AR view
                let arView = ARSCNView(frame: UIScreen.main.bounds)
                arView.delegate = self
                arView.autoenablesDefaultLighting = true
                arView.tag = 9999 // For removal later

                // Configure AR session
                let configuration = ARWorldTrackingConfiguration()
                configuration.planeDetection = [.horizontal, .vertical]
                configuration.environmentTexturing = .automatic

                self.arView = arView
                self.arSession = arView.session

                // Add AR view to window
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let window = windowScene.windows.first {
                    window.addSubview(arView)
                }

                arView.session.run(configuration)
                self.resolveCallback(callbackId, result: ["started": true])
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func stopAR(callbackId: String?) {
            #if CRAFT_FEATURE_AR && CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }

                self.arSession?.pause()
                self.arView?.removeFromSuperview()
                self.arView = nil
                self.arSession = nil
                self.arObjects.removeAll()
                self.detectedPlanes.removeAll()

                self.resolveCallback(callbackId, result: ["stopped": true])
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func placeARObject(model: String, position: [String: Double]?, callbackId: String?) {
            #if CRAFT_FEATURE_AR && CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let arView = self.arView else {
                    self?.rejectCallback(callbackId, error: "AR not started")
                    return
                }

                let objectId = UUID().uuidString

                // Create a simple box if no model URL
                let node: SCNNode
                if model.hasSuffix(".usdz") || model.hasSuffix(".scn") {
                    // Load from URL/bundle
                    if let url = URL(string: model) {
                        do {
                            let scene = try SCNScene(url: url, options: nil)
                            node = SCNNode()
                            for child in scene.rootNode.childNodes {
                                node.addChildNode(child)
                            }
                        } catch {
                            self.rejectCallback(callbackId, error: "Failed to load model: \\(error.localizedDescription)")
                            return
                        }
                    } else {
                        self.rejectCallback(callbackId, error: "Invalid model URL")
                        return
                    }
                } else {
                    // Create a simple geometry based on model name
                    let geometry: SCNGeometry
                    switch model {
                    case "box":
                        geometry = SCNBox(width: 0.1, height: 0.1, length: 0.1, chamferRadius: 0.01)
                    case "sphere":
                        geometry = SCNSphere(radius: 0.05)
                    case "cylinder":
                        geometry = SCNCylinder(radius: 0.05, height: 0.1)
                    case "cone":
                        geometry = SCNCone(topRadius: 0, bottomRadius: 0.05, height: 0.1)
                    default:
                        geometry = SCNBox(width: 0.1, height: 0.1, length: 0.1, chamferRadius: 0.01)
                    }
                    geometry.firstMaterial?.diffuse.contents = UIColor.systemBlue
                    node = SCNNode(geometry: geometry)
                }

                // Set position
                if let pos = position {
                    node.position = SCNVector3(
                        Float(pos["x"] ?? 0),
                        Float(pos["y"] ?? 0),
                        Float(pos["z"] ?? -0.5)
                    )
                } else {
                    node.position = SCNVector3(0, 0, -0.5)
                }

                node.name = objectId
                arView.scene.rootNode.addChildNode(node)
                self.arObjects[objectId] = node

                self.resolveCallback(callbackId, result: ["objectId": objectId, "placed": true])
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func removeARObject(objectId: String, callbackId: String?) {
            #if CRAFT_FEATURE_AR && CRAFT_PERMISSION_CAMERA
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }

                if let node = self.arObjects[objectId] {
                    node.removeFromParentNode()
                    self.arObjects.removeValue(forKey: objectId)
                    self.resolveCallback(callbackId, result: ["removed": true])
                } else {
                    self.rejectCallback(callbackId, error: "Object not found")
                }
            }

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func getARPlanes(callbackId: String?) {
            #if CRAFT_FEATURE_AR && CRAFT_PERMISSION_CAMERA
            var planes: [[String: Any]] = []
            for (_, anchor) in detectedPlanes {
                planes.append([
                    "id": anchor.identifier.uuidString,
                    "alignment": anchor.alignment == .horizontal ? "horizontal" : "vertical",
                    "center": ["x": anchor.center.x, "y": anchor.center.y, "z": anchor.center.z],
                    "extent": ["width": anchor.extent.x, "height": anchor.extent.z]
                ])
            }
            resolveCallback(callbackId, result: planes)

            #else
            rejectCallback(callbackId, error: "Capability was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - ML (Core ML / Vision)
        private func classifyImage(imageBase64: String, callbackId: String?) {
            #if CRAFT_FEATURE_ML
            guard let imageData = Data(base64Encoded: imageBase64),
                  let image = UIImage(data: imageData),
                  let cgImage = image.cgImage else {
                rejectCallback(callbackId, error: "Invalid image data")
                return
            }

            // Use Vision for image classification
            let request = VNClassifyImageRequest { [weak self] request, error in
                if let error = error {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                    return
                }

                guard let observations = request.results as? [VNClassificationObservation] else {
                    self?.rejectCallback(callbackId, error: "No classification results")
                    return
                }

                let classifications = observations.prefix(10).map { obs in
                    ["label": obs.identifier, "confidence": obs.confidence]
                }
                self?.resolveCallback(callbackId, result: classifications)
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    self.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }
            #else
            rejectCallback(callbackId, error: "Vision was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func detectObjects(imageBase64: String, callbackId: String?) {
            #if CRAFT_FEATURE_ML
            guard let imageData = Data(base64Encoded: imageBase64),
                  let image = UIImage(data: imageData),
                  let cgImage = image.cgImage else {
                rejectCallback(callbackId, error: "Invalid image data")
                return
            }

            // Use Vision for object detection
            let request = VNRecognizeAnimalsRequest { [weak self] request, error in
                if let error = error {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                    return
                }

                guard let observations = request.results as? [VNRecognizedObjectObservation] else {
                    self?.rejectCallback(callbackId, error: "No detection results")
                    return
                }

                let detections = observations.map { obs in
                    [
                        "labels": obs.labels.map { ["label": $0.identifier, "confidence": $0.confidence] },
                        "boundingBox": [
                            "x": obs.boundingBox.origin.x,
                            "y": obs.boundingBox.origin.y,
                            "width": obs.boundingBox.width,
                            "height": obs.boundingBox.height
                        ],
                        "confidence": obs.confidence
                    ] as [String : Any]
                }
                self?.resolveCallback(callbackId, result: detections)
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    self.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }
            #else
            rejectCallback(callbackId, error: "Vision was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func recognizeText(imageBase64: String, callbackId: String?) {
            #if CRAFT_FEATURE_ML
            guard let imageData = Data(base64Encoded: imageBase64),
                  let image = UIImage(data: imageData),
                  let cgImage = image.cgImage else {
                rejectCallback(callbackId, error: "Invalid image data")
                return
            }

            let request = VNRecognizeTextRequest { [weak self] request, error in
                if let error = error {
                    self?.rejectCallback(callbackId, error: error.localizedDescription)
                    return
                }

                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    self?.rejectCallback(callbackId, error: "No text results")
                    return
                }

                var textResults: [[String: Any]] = []
                for observation in observations {
                    if let candidate = observation.topCandidates(1).first {
                        textResults.append([
                            "text": candidate.string,
                            "confidence": candidate.confidence,
                            "boundingBox": [
                                "x": observation.boundingBox.origin.x,
                                "y": observation.boundingBox.origin.y,
                                "width": observation.boundingBox.width,
                                "height": observation.boundingBox.height
                            ]
                        ])
                    }
                }
                self?.resolveCallback(callbackId, result: textResults)
            }
            request.recognitionLevel = .accurate

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    self.rejectCallback(callbackId, error: error.localizedDescription)
                }
            }
            #else
            rejectCallback(callbackId, error: "Vision was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Widget
        private let widgetDefaults = UserDefaults(suiteName: "group.{{BUNDLE_ID}}.widget")

        private func updateWidget(data: [String: Any], callbackId: String?) {
            #if CRAFT_FEATURE_WIDGETS
            if let title = data["title"] as? String {
                widgetDefaults?.set(title, forKey: "widget_title")
            }
            if let subtitle = data["subtitle"] as? String {
                widgetDefaults?.set(subtitle, forKey: "widget_subtitle")
            }
            if let value = data["value"] as? String {
                widgetDefaults?.set(value, forKey: "widget_value")
            }
            if let icon = data["icon"] as? String {
                widgetDefaults?.set(icon, forKey: "widget_icon")
            }

            // Reload widgets
            WidgetCenter.shared.reloadAllTimelines()
            resolveCallback(callbackId, result: ["updated": true])
            #else
            rejectCallback(callbackId, error: "Widgets were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func reloadAllWidgets(callbackId: String?) {
            #if CRAFT_FEATURE_WIDGETS
            WidgetCenter.shared.reloadAllTimelines()
            resolveCallback(callbackId, result: ["reloaded": true])
            #else
            rejectCallback(callbackId, error: "Widgets were not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        // MARK: - Siri Shortcuts
        private func registerSiriShortcut(phrase: String, action: String, callbackId: String?) {
            let activity = NSUserActivity(activityType: "{{BUNDLE_ID}}.\(action)")
            activity.title = phrase
            activity.isEligibleForSearch = true
            activity.isEligibleForPrediction = true
            activity.persistentIdentifier = NSUserActivityPersistentIdentifier(action)
            #if CRAFT_FEATURE_INTENTS
            activity.suggestedInvocationPhrase = phrase
            #endif

            activity.userInfo = ["action": action]

            // Donate the shortcut
            activity.becomeCurrent()

            resolveCallback(callbackId, result: ["registered": true, "action": action, "phrase": phrase])
        }

        // Removals waiting on their completion, each under a token of its own:
        // callbackId can be nil, and restarts when the page reloads.
        /// One entry per call whose only answer is a framework callback.
        ///
        /// Each of these waits on something no person is in front of — a
        /// notification-settings read, an APNs registration, a StoreKit fetch,
        /// a Live Activity update — and nothing else settles the page's
        /// promise if the callback never comes (#224). #211 found the same
        /// shape in a Siri deletion, twice, on CI.
        ///
        /// Whoever claims the token first answers: the callback or the
        /// deadline. Both run on the main queue, so the race is decided there
        /// rather than by a lock, and the loser finds nothing and does
        /// nothing. The deadline never claims the work happened — it may well
        /// have — only that nothing reported back in time.
        private var pendingDeadlines: [UUID: DispatchWorkItem] = [:]

        /// How long each of them waits. Comfortably under the 30s the page's
        /// own `_invoke` allows, so the caller hears the native answer rather
        /// than its own timeout, and long enough that a slow device is not
        /// cut off mid-answer.
        private static let notificationSettingsDeadline: TimeInterval = 10
        private static let pushRegistrationDeadline: TimeInterval = 20
        private static let storeKitDeadline: TimeInterval = 20
        private static let liveActivityDeadline: TimeInterval = 10

        /// Arm a deadline for a call, and return the token that claims it.
        private func armDeadline(_ seconds: TimeInterval, callbackId: String?, error: String) -> UUID {
            let token = UUID()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.pendingDeadlines.removeValue(forKey: token) != nil else { return }
                self.rejectCallback(callbackId, error: error, code: "TIMEOUT")
            }
            pendingDeadlines[token] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
            return token
        }

        /// Claim the right to answer. False means the deadline already did.
        ///
        /// Call it on the main queue: the callbacks below hop there first,
        /// because the queue a framework completion arrives on is its own
        /// business and a `zig:` hand-off reply reaches `evaluateJavaScript`
        /// with no hop of its own.
        private func claimDeadline(_ token: UUID) -> Bool {
            guard let work = pendingDeadlines.removeValue(forKey: token) else { return false }
            work.cancel()
            return true
        }

        private var pendingSiriRemovals: [UUID: DispatchWorkItem] = [:]
        // The only thing that settles craft.siri.remove, which arms no timeout
        // of its own; the same as Zig's.
        private static let siriRemovalDeadline: TimeInterval = 15

        private func removeSiriShortcut(action: String, callbackId: String?) {
            // The completion comes from a system daemon, and sometimes it never
            // comes (#211). The deadline settles the call instead, and never
            // with removed: true, because the deletion may still have happened.
            // Both run on the main queue and remove the same entry, so only one
            // of them answers.
            let token = UUID()
            let deadline = DispatchWorkItem { [weak self] in
                guard let self, self.pendingSiriRemovals.removeValue(forKey: token) != nil else { return }
                self.rejectCallback(
                    callbackId,
                    error: "NSUserActivity.deleteSavedUserActivities did not call its completion handler within \(Int(Coordinator.siriRemovalDeadline))s",
                    code: "TIMEOUT"
                )
            }
            pendingSiriRemovals[token] = deadline
            DispatchQueue.main.asyncAfter(deadline: .now() + Coordinator.siriRemovalDeadline, execute: deadline)

            NSUserActivity.deleteSavedUserActivities(withPersistentIdentifiers: [action]) {
                // The queue this runs on is not documented, and a zig: hand-off
                // reply goes to evaluateJavaScript without a hop of its own.
                DispatchQueue.main.async { [weak self] in
                    guard let self, let pending = self.pendingSiriRemovals.removeValue(forKey: token) else {
                        print("removeSiriShortcut: the completion for \(action) arrived after its deadline; ignored")
                        return
                    }
                    pending.cancel()
                    self.resolveCallback(callbackId, result: ["removed": true, "action": action])
                }
            }
        }

        // MARK: - Watch Connectivity
        #if CRAFT_FEATURE_WATCH
        private var wcSession: WCSession?

        private func setupWatchConnectivity() {
            if WCSession.isSupported() {
                wcSession = WCSession.default
                wcSession?.delegate = self
                wcSession?.activate()
            }
        }
        #endif

        private func sendMessageToWatch(message: [String: Any], callbackId: String?) {
            #if CRAFT_FEATURE_WATCH
            guard let session = wcSession, session.isReachable else {
                rejectCallback(callbackId, error: "Watch not reachable")
                return
            }

            session.sendMessage(message, replyHandler: { reply in
                self.resolveCallback(callbackId, result: reply)
            }, errorHandler: { error in
                self.rejectCallback(callbackId, error: error.localizedDescription)
            })
            #else
            rejectCallback(callbackId, error: "Watch connectivity was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func updateWatchContext(context: [String: Any], callbackId: String?) {
            #if CRAFT_FEATURE_WATCH
            guard let session = wcSession else {
                rejectCallback(callbackId, error: "Watch session not available")
                return
            }

            do {
                try session.updateApplicationContext(context)
                resolveCallback(callbackId, result: ["updated": true])
            } catch {
                rejectCallback(callbackId, error: error.localizedDescription)
            }
            #else
            rejectCallback(callbackId, error: "Watch connectivity was not enabled when this app was built", code: "CAPABILITY_DISABLED")
            #endif
        }

        private func isWatchReachable(callbackId: String?) {
            #if CRAFT_FEATURE_WATCH
            let reachable = wcSession?.isReachable ?? false
            resolveCallback(callbackId, result: ["reachable": reachable])
            #else
            resolveCallback(callbackId, result: ["reachable": false])
            #endif
        }

        // MARK: - Web Communication
        private func sendToWeb(_ event: String, data: [String: Any]) {
            CraftWebServices.forward(event, data: data)
            CraftWebJS.dispatchEvent(event, detail: data, in: webView)
        }
    }
}

// MARK: - UIColor Extension
extension UIColor {
    convenience init?(hex: String) {
        // A colour function this host does not read (`oklch(…)`,
        // `color-mix(…)`) is not hex: scanning it from its first letter made
        // `color(…)` an almost black blue (#579). Ignore it instead.
        guard !hex.contains("(") else { return nil }
        var hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        hexSanitized = hexSanitized.replacingOccurrences(of: "#", with: "")

        var rgb: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return nil }

        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(rgb & 0x0000FF) / 255.0

        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}

// MARK: - DataScanner Delegate (QR/Barcode)
#if CRAFT_FEATURE_ML
@available(iOS 16.0, *)
extension CraftWebView.Coordinator: DataScannerViewControllerDelegate {
    func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
        switch item {
        case .barcode(let barcode):
            dataScanner.dismiss(animated: true)
            resolveCallback(pendingCallbackId, result: [
                "type": barcode.observation.symbology.rawValue,
                "data": barcode.payloadStringValue ?? ""
            ])
            pendingCallbackId = nil
        default:
            break
        }
    }
}
#endif

// MARK: - Document Picker Delegate
extension CraftWebView.Coordinator: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else {
            rejectCallback(pendingCallbackId, error: "No file selected")
            return
        }

        // Get file data as base64
        if let data = try? Data(contentsOf: url) {
            let mimeType = url.mimeType
            let base64 = "data:\(mimeType);base64," + data.base64EncodedString()
            resolveCallback(pendingCallbackId, result: [
                "name": url.lastPathComponent,
                "path": url.path,
                "data": base64,
                "mimeType": mimeType
            ])
        } else {
            resolveCallback(pendingCallbackId, result: [
                "name": url.lastPathComponent,
                "path": url.path
            ])
        }
        pendingCallbackId = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        rejectCallback(pendingCallbackId, error: "Cancelled")
        pendingCallbackId = nil
    }
}

// MARK: - Bluetooth Delegate
#if CRAFT_PERMISSION_BLUETOOTH
extension CraftWebView.Coordinator: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            resolveCallback(pendingCallbackId, result: true)
        } else {
            rejectCallback(pendingCallbackId, error: "Bluetooth not available")
        }
        pendingCallbackId = nil
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        if !discoveredPeripherals.contains(peripheral) {
            discoveredPeripherals.append(peripheral)
            sendToWeb("craftBluetoothDevice", data: [
                "id": peripheral.identifier.uuidString,
                "name": peripheral.name ?? "Unknown",
                "rssi": RSSI.intValue
            ])
        }
    }
}
#endif

// MARK: - NFC Delegate
#if CRAFT_PERMISSION_NFC
extension CraftWebView.Coordinator: NFCNDEFReaderSessionDelegate {
    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        var records: [[String: Any]] = []
        for message in messages {
            for record in message.records {
                var recordData: [String: Any] = [
                    "typeNameFormat": record.typeNameFormat.rawValue,
                    "type": String(data: record.type, encoding: .utf8) ?? "",
                    "identifier": String(data: record.identifier, encoding: .utf8) ?? ""
                ]
                if let payload = String(data: record.payload, encoding: .utf8) {
                    recordData["payload"] = payload
                } else {
                    recordData["payload"] = record.payload.base64EncodedString()
                }
                records.append(recordData)
            }
        }
        resolveCallback(pendingCallbackId, result: records)
        pendingCallbackId = nil
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        if (error as NSError).code != 200 { // 200 is user cancelled
            rejectCallback(pendingCallbackId, error: error.localizedDescription)
        }
        pendingCallbackId = nil
    }
}
#endif

// MARK: - ARSCNViewDelegate Extension
#if CRAFT_FEATURE_AR
extension CraftWebView.Coordinator: ARSCNViewDelegate {
    func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
        guard let planeAnchor = anchor as? ARPlaneAnchor else { return }

        // Store plane
        detectedPlanes[anchor.identifier] = planeAnchor

        // Create plane visualization
        let plane = SCNPlane(width: CGFloat(planeAnchor.extent.x), height: CGFloat(planeAnchor.extent.z))
        plane.firstMaterial?.diffuse.contents = UIColor.systemBlue.withAlphaComponent(0.3)

        let planeNode = SCNNode(geometry: plane)
        planeNode.position = SCNVector3(planeAnchor.center.x, 0, planeAnchor.center.z)
        planeNode.eulerAngles.x = -.pi / 2

        node.addChildNode(planeNode)

        // Dispatch plane detected event
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftARPlane", data: [
                "type": "added",
                "id": anchor.identifier.uuidString,
                "alignment": planeAnchor.alignment == .horizontal ? "horizontal" : "vertical",
                "center": ["x": planeAnchor.center.x, "y": planeAnchor.center.y, "z": planeAnchor.center.z],
                "extent": ["width": planeAnchor.extent.x, "height": planeAnchor.extent.z]
            ])
        }
    }

    func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
        guard let planeAnchor = anchor as? ARPlaneAnchor else { return }

        // Update stored plane
        detectedPlanes[anchor.identifier] = planeAnchor

        // Update plane visualization
        if let planeNode = node.childNodes.first,
           let plane = planeNode.geometry as? SCNPlane {
            plane.width = CGFloat(planeAnchor.extent.x)
            plane.height = CGFloat(planeAnchor.extent.z)
            planeNode.position = SCNVector3(planeAnchor.center.x, 0, planeAnchor.center.z)
        }
    }

    func renderer(_ renderer: SCNSceneRenderer, didRemove node: SCNNode, for anchor: ARAnchor) {
        guard anchor is ARPlaneAnchor else { return }

        // Remove from stored planes
        detectedPlanes.removeValue(forKey: anchor.identifier)

        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftARPlane", data: [
                "type": "removed",
                "id": anchor.identifier.uuidString
            ])
        }
    }
}
#endif

// MARK: - URL Extension for MIME types
extension URL {
    var mimeType: String {
        if let utType = UTType(filenameExtension: pathExtension) {
            return utType.preferredMIMEType ?? "application/octet-stream"
        }
        return "application/octet-stream"
    }
}

// MARK: - Contact Picker Delegate
// MARK: - AVSpeechSynthesizerDelegate
//
// The end of an utterance is what `craft.speech.speak()` waits for. Hopped to
// main because every piece of speech state is touched there and nowhere else.
// MARK: - The page's own windows and dialogs
//
// WebKit hands these to the UI delegate and, with none set, drops them: an
// alert() that never showed, a confirm() that answered false without asking,
// a target=_blank link that did nothing when tapped.
extension CraftWebView.Coordinator: WKUIDelegate {
    /// A dialog's title: none for the app's own page, which speaks as the app,
    /// and the origin's host for anything embedded in it, so a frame cannot
    /// pass its alert off as the app's.
    private func dialogTitle(for frame: WKFrameInfo) -> String? {
        trusts(frame.securityOrigin) ? nil : frame.securityOrigin.host
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: dialogTitle(for: frame), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: CraftPresenter.systemString("OK"), style: .default) { _ in completionHandler() })
        if !CraftPresenter.present(alert, from: webView) { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: dialogTitle(for: frame), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: CraftPresenter.systemString("Cancel"), style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: CraftPresenter.systemString("OK"), style: .default) { _ in completionHandler(true) })
        if !CraftPresenter.present(alert, from: webView) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: dialogTitle(for: frame), message: prompt, preferredStyle: .alert)
        alert.addTextField { field in field.text = defaultText }
        alert.addAction(UIAlertAction(title: CraftPresenter.systemString("Cancel"), style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: CraftPresenter.systemString("OK"), style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text ?? "")
        })
        if !CraftPresenter.present(alert, from: webView) { completionHandler(nil) }
    }

    /// target=_blank and window.open. The app's own pages open in this web
    /// view, the way a native app pushes a screen rather than opening a
    /// second app. Anywhere else opens in Safari's in-app view, over the app
    /// and dismissed back to it, and a non-web link goes to whatever app
    /// handles it. A second web view is never made: there would be nothing to
    /// show it in.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if isTrustedURL(url) {
            webView.load(navigationAction.request)
        } else if url.scheme == "https" || url.scheme == "http" {
            #if CRAFT_FEATURE_SAFARI
            let safari = SFSafariViewController(url: url)
            safari.dismissButtonStyle = .close
            if !CraftPresenter.present(safari, from: webView) { UIApplication.shared.open(url) }
            #else
            UIApplication.shared.open(url)
            #endif
        } else if navigationAction.sourceFrame.isMainFrame && isAllowedExternalURL(url) {
            UIApplication.shared.open(url)
        }
        return nil
    }

    /// getUserMedia from the app's own page is granted without WebKit's own
    /// per-page prompt: the app already holds (or will ask for) the camera
    /// and microphone permission iOS itself shows, and asking twice for one
    /// thing reads as a web page. Anything embedded still gets the prompt.
    @available(iOS 15.0, *)
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        #if CRAFT_PERMISSION_CAMERA
        let cameraEnabled = true
        #else
        let cameraEnabled = false
        #endif
        #if CRAFT_PERMISSION_MICROPHONE
        let microphoneEnabled = true
        #else
        let microphoneEnabled = false
        #endif
        let enabled: Bool
        switch type {
        case .camera: enabled = cameraEnabled
        case .microphone: enabled = microphoneEnabled
        case .cameraAndMicrophone: enabled = cameraEnabled && microphoneEnabled
        @unknown default: enabled = false
        }
        guard enabled else { decisionHandler(.deny); return }
        decisionHandler(trusts(origin) && trusts(frame.securityOrigin) ? .grant : .prompt)
    }
}

extension CraftWebView.Coordinator: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speechDidEnd(synthesizer, utterance, spoken: true) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.speechDidEnd(synthesizer, utterance, spoken: false) }
    }
}

#if CRAFT_PERMISSION_CONTACTS
extension CraftWebView.Coordinator: CNContactPickerDelegate {
    func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
        let contactData = formatContact(contact)
        resolveCallback(pendingCallbackId, result: contactData)
        pendingCallbackId = nil
    }

    func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
        let contactsData = contacts.map { formatContact($0) }
        resolveCallback(pendingCallbackId, result: contactsData)
        pendingCallbackId = nil
    }

    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        rejectCallback(pendingCallbackId, error: "Cancelled")
        pendingCallbackId = nil
    }

    private func formatContact(_ contact: CNContact) -> [String: Any] {
        var data: [String: Any] = [
            "id": contact.identifier,
            "givenName": contact.givenName,
            "familyName": contact.familyName,
            "displayName": CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        ]

        // Phone numbers
        var phones: [[String: String]] = []
        for phone in contact.phoneNumbers {
            phones.append([
                "label": CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: phone.label ?? ""),
                "number": phone.value.stringValue
            ])
        }
        data["phoneNumbers"] = phones

        // Email addresses
        var emails: [[String: String]] = []
        for email in contact.emailAddresses {
            emails.append([
                "label": CNLabeledValue<NSString>.localizedString(forLabel: email.label ?? ""),
                "address": email.value as String
            ])
        }
        data["emailAddresses"] = emails

        return data
    }
}
#endif

// MARK: - Location Manager Delegate
#if CRAFT_PERMISSION_LOCATION
extension CraftWebView.Coordinator: CLLocationManagerDelegate {}
#endif

// MARK: - Watch Connectivity Delegate
#if CRAFT_FEATURE_WATCH
extension CraftWebView.Coordinator: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let error = error {
            print("WCSession activation failed: \(error.localizedDescription)")
        } else {
            print("WCSession activated with state: \(activationState.rawValue)")
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {
        print("WCSession became inactive")
    }

    func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate session on new paired device
        session.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftWatchReachability", data: [
                "reachable": session.isReachable
            ])
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftWatchMessage", data: message)
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String : Any], replyHandler: @escaping ([String : Any]) -> Void) {
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftWatchMessage", data: message)
        }
        // Default reply - apps can customize this behavior
        replyHandler(["received": true])
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftWatchContext", data: applicationContext)
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any]) {
        DispatchQueue.main.async { [weak self] in
            self?.sendToWeb("craftWatchUserInfo", data: userInfo)
            self?.sendToWeb("craftWatchMessage", data: userInfo)
        }
    }
}
#endif


// MARK: - Zig hand-off shim

/// The seam the page's messages reach the Zig runtime through.
///
/// The opposite direction from `CraftSwiftShim` below, and the two together
/// are the whole hand-off: this class offers each message to Zig, Zig serves
/// what it has migrated and declines the rest, and for anything Zig *did*
/// take that needs Swift work, `CraftSwiftShim` is how it comes back.
///
/// Discovery is `dlsym`, exactly as the shim's is, and for the same reason:
/// neither side links the other. An app built without the Zig static library
/// finds nothing here, `offer` answers false for every action, and the
/// coordinator's switch serves the entire surface as it always has. There is
/// no build flag and no second code path — the absence of a symbol is the
/// off switch.
@objc(CraftZigRuntime)
final class CraftZigRuntime: NSObject {
    private typealias SetWebViewFn = @convention(c) (UnsafeMutableRawPointer?) -> Void
    private typealias ClearWebViewFn = @convention(c) (UnsafeMutableRawPointer?) -> Void
    private typealias HandleActionFn = @convention(c) (
        UnsafePointer<CChar>, UInt, UnsafePointer<CChar>, UInt, Int64
    ) -> Bool
    private typealias AdoptLocationRecordingFn = @convention(c) () -> Bool
    private typealias RecordingOwnershipVersionFn = @convention(c) () -> Int32
    private typealias RecordingReplyFn = @convention(c) (UnsafeMutableRawPointer?, Bool, UnsafePointer<CChar>, UInt) -> Void
    private typealias PerformRecordingFn = @convention(c) (UnsafePointer<CChar>, UInt, UnsafePointer<CChar>, UInt, UnsafeMutableRawPointer?, RecordingReplyFn) -> Bool
    private final class RecordingReply {
        var answered = false
        var result: Result<Any, CraftNativeActionError>?

    }
    private static let performRecordingFn: PerformRecordingFn? = {
        guard let sym = dlsym(image, "craft_ios_perform_recording_action") else { return nil }
        return unsafeBitCast(sym, to: PerformRecordingFn.self)
    }()

    /// Synchronous native recorder requests use the exact page owner and reply
    /// envelope, without loading a page or creating a second location manager.
    static func performRecording(action: String, body: [String: Any], completion: @escaping (Result<Any, CraftNativeActionError>) -> Void) -> Bool {
        guard supportsRecordingOwnership, let performRecordingFn else {
            if !isLinked { return false }
            completion(.failure(CraftNativeActionError(code: "RECORDING_OWNERSHIP_UNSUPPORTED", message: "The linked runtime lacks the shared recorder API")))
            return true
        }
        guard let payload = try? JSONSerialization.data(withJSONObject: body),
              let json = String(data: payload, encoding: .utf8) else {
            completion(.failure(CraftNativeActionError(code: "INVALID_ARGUMENT", message: "Recording options must be JSON")))
            return true
        }
        let reply = RecordingReply()
        let served = withExtendedLifetime(reply) {
            action.withCString { a in json.withCString { p in
                performRecordingFn(a, UInt(strlen(a)), p, UInt(strlen(p)), Unmanaged.passUnretained(reply).toOpaque()) { context, failed, bytes, count in
                    guard let context else { return }
                    let reply = Unmanaged<RecordingReply>.fromOpaque(context).takeUnretainedValue()
                    guard !reply.answered else { return }
                    reply.answered = true
                    let data = Data(bytes: bytes, count: Int(count))
                    guard let result = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else {
                        reply.result = .failure(CraftNativeActionError(code: "INVALID_RESPONSE", message: "Invalid recorder response"))
                        return
                    }
                    if failed {
                        let error = result as? [String: Any] ?? [:]
                        reply.result = .failure(CraftNativeActionError(code: error["code"] as? String ?? "CRAFT_ERROR", message: error["message"] as? String ?? "Recording failed"))
                    } else { reply.result = .success(result) }
                }
            } }
        }
        // The C scope has ended before application code can reenter a bridge.
        if served, let result = reply.result { completion(result) }
        else {
            completion(.failure(CraftNativeActionError(code: "RECORDING_OWNERSHIP_UNSUPPORTED", message: "The linked recorder did not serve its synchronous request")))
        }
        return true
    }


    private static let image: UnsafeMutableRawPointer? = dlopen(nil, RTLD_NOW)

    private static let setWebViewFn: SetWebViewFn? = {
        guard let sym = dlsym(image, "craft_ios_set_webview") else { return nil }
        return unsafeBitCast(sym, to: SetWebViewFn.self)
    }()

    private static let clearWebViewFn: ClearWebViewFn? = {
        guard let sym = dlsym(image, "craft_ios_clear_webview") else { return nil }
        return unsafeBitCast(sym, to: ClearWebViewFn.self)
    }()

    private static let handleActionFn: HandleActionFn? = {
        guard let sym = dlsym(image, "craft_ios_handle_action") else { return nil }
        return unsafeBitCast(sym, to: HandleActionFn.self)
    }()

    private static let adoptLocationRecordingFn: AdoptLocationRecordingFn? = {
        guard let sym = dlsym(image, "craft_ios_adopt_location_recording") else { return nil }
        return unsafeBitCast(sym, to: AdoptLocationRecordingFn.self)
    }()

    /// Whether this build has a Zig runtime at all. Read by nothing here; kept
    /// because "is Zig linked" is the first question to ask when an action
    /// behaves like the Swift one after a migration was supposed to move it.
    @objc static var isLinked: Bool { handleActionFn != nil }
    static var supportsRecordingOwnership: Bool {
        if !isLinked { return true }
        guard performRecordingFn != nil,
              let symbol = dlsym(image, "craft_ios_recording_ownership_version") else { return false }
        return unsafeBitCast(symbol, to: RecordingOwnershipVersionFn.self)() >= 1
    }

    /// Power modes belong to Swift's recorder. A linked Zig runtime owns the
    /// recorder instead and has no power mode, so it must not be advertised.
    static var supportsRecordingPowerMode: Bool { !isLinked }

    static var supportsRecordingIntentIdentity: Bool {
        if !isLinked { return true }
        guard performRecordingFn != nil,
              let symbol = dlsym(image, "craft_ios_recording_ownership_version") else { return false }
        return unsafeBitCast(symbol, to: RecordingOwnershipVersionFn.self)() >= 2
    }

    /// Give Zig the webview its replies are evaluated against.
    ///
    /// Unretained on purpose, on both sides: this is the app's own root view
    /// and it outlives the runtime. A retain here would be a cycle with
    /// nothing to break it.
    static func attach(_ webView: WKWebView) {
        setWebViewFn?(Unmanaged.passUnretained(webView).toOpaque())
    }

    /// Hand a recording that outlived the last launch to whichever runtime owns
    /// the recorder.
    ///
    /// Returns true when Zig took it, and the caller must then *not* run
    /// `restoreLocationRecordingState()`. This is the one place the usual
    /// "offer it to Zig, fall back on false" pattern cannot be used through
    /// `handleAction`: there is no page message at launch, and the restore
    /// happens in `Coordinator.init` — before `attach`, because SwiftUI builds
    /// the coordinator before the view. Whoever restores first owns the
    /// `CLLocationManager` for the rest of the launch, so the decision has to
    /// be made here rather than at the first `stopLocationRecording`.
    ///
    /// False in a build with no Zig runtime, which is exactly when Swift's own
    /// restore is still the right thing to run.
    static func adoptLocationRecording() -> Bool {
        adoptLocationRecordingFn?() ?? false
    }

    /// Forget this webview, if Zig is still holding it.
    ///
    /// `attach` hands over an unretained pointer, so the moment SwiftUI
    /// deallocates the view Zig is holding freed memory and every later reply
    /// is an `objc_msgSend` into it. Nothing called this before, and nothing
    /// had to while the app had exactly one webview for its whole life — but
    /// a `UIViewRepresentable` is rebuilt whenever its identity changes, and
    /// the second rebuild is where that assumption stops holding.
    ///
    /// The webview is passed rather than implied: Zig clears only if this is
    /// still the pointer it has, so a rebuild that makes the replacement
    /// before dismantling the original cannot blank the live one.
    static func detach(_ webView: WKWebView) {
        clearWebViewFn?(Unmanaged.passUnretained(webView).toOpaque())
    }

    /// Offer one page message to the Zig dispatcher.
    ///
    /// Returns true when Zig has taken responsibility — the caller must not
    /// answer as well. False when no Zig module recognised the action, or when
    /// there is no runtime to ask.
    static func offer(action: String, body: [String: Any], callbackId: String?) -> Bool {
        guard let handleActionFn else { return false }

        // `_invoke` flattens the payload into the message —
        // `Object.assign({}, payload, {action, callbackId})` — so the payload
        // Zig's handlers parse is the message minus the two envelope keys.
        // This is the exact inverse of what `CraftSwiftShim.handleAction` does
        // when a call travels the other way, and the two must stay inverses:
        // leaving `action` in would put a key in the payload no handler
        // expects, and dropping a real field would hand a handler defaults the
        // page never asked for.
        var payload = body
        payload.removeValue(forKey: "action")
        payload.removeValue(forKey: "callbackId")

        // A payload that will not serialise is not offered. Falling through to
        // the Swift switch is the safe direction: it reads `body` directly and
        // never needs the round trip through JSON that just failed.
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8)
        else { return false }

        return action.withCString { a in
            json.withCString { p in
                handleActionFn(a, UInt(strlen(a)), p, UInt(strlen(p)), requestId(from: callbackId))
            }
        }
    }

    /// "cb_7" -> 7, and -1 for a message with no callback waiting on it.
    ///
    /// -1 rather than 0, matching what `craft_ios_deliver_result` already
    /// treats as "no id": zero is a perfectly good callback number, and a
    /// sentinel that collides with a real id would deliver one caller's answer
    /// to another.
    private static func requestId(from callbackId: String?) -> Int64 {
        guard let callbackId, callbackId.hasPrefix("cb_"),
              let n = Int64(callbackId.dropFirst(3))
        else { return -1 }
        return n
    }
}

/// The page's services that live in the web view's coordinator, for native
/// screens: GPS (one fix, a watch, and the route recording that keeps going
/// in the background and survives a relaunch). A native screen asks with a
/// callback id of the form "native:<uuid>", which the reply helpers answer
/// here instead of in the page, and the coordinator's location events reach
/// every native screen as well as the page. One recorder for both, so a run
/// started on a page can be followed on a native screen.
///
/// The coordinator exists wherever the web view does: always in a hybrid app.
/// An app with no web view (renderer "native") has one all the same, without
/// a web view (`CraftHybrid.configure`), so its native screens have these
/// services too. Calls go to the Swift dispatcher; a build that links the Zig
/// runtime keeps the page's calls on Zig.
enum CraftWebServices {
    private static var waiting: [String: (Result<Any, CraftNativeActionError>) -> Void] = [:]
    /// Coordinator events a native screen hears too.
    static let forwardedEvents: Set<String> = ["craftNetworkChange", "craftLocationUpdate", "craftLocationError", "craftHealthHeartRate", "craftHealthHeartRateError", "craftHealthWorkout", "craftMusicChange", "craftHeartRate"]
    static let event = Notification.Name("craftWebServicesEvent")

    static var isAvailable: Bool { CraftSwiftShim.coordinator != nil }

    static func perform(action: String, body: [String: Any], completion: @escaping (Result<Any, CraftNativeActionError>) -> Void) {
        DispatchQueue.main.async {
            guard let coordinator = CraftSwiftShim.coordinator else {
                completion(.failure(CraftNativeActionError(code: "CAPABILITY_DISABLED", message: "\(action) needs the app's web view, which this app does not have")))
                return
            }
            if action.hasSuffix("LocationRecording") || action == "getLocationRecordingState" {
                if CraftZigRuntime.performRecording(action: action, body: body, completion: completion) { return }
            }
            let id = "native:\(UUID().uuidString)"
            waiting[id] = completion
            coordinator.dispatch(action: action, body: body, callbackId: id)
        }
    }

    /// True when `id` was a native screen's, which then has its answer.
    static func resolve(_ id: String, result: Any) -> Bool {
        guard id.hasPrefix("native:") else { return false }
        DispatchQueue.main.async { waiting.removeValue(forKey: id)?(.success(result)) }
        return true
    }

    static func reject(_ id: String, message: String, code: String) -> Bool {
        guard id.hasPrefix("native:") else { return false }
        DispatchQueue.main.async { waiting.removeValue(forKey: id)?(.failure(CraftNativeActionError(code: code, message: message))) }
        return true
    }

    static func forward(_ name: String, data: [String: Any]) {
        guard forwardedEvents.contains(name) else { return }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: event, object: nil, userInfo: ["event": name, "detail": data])
        }
    }
}

/// The seam the Zig dispatcher hands unmigrated actions through.
///
/// Discovery is symmetric and both directions are runtime-only. Zig finds this
/// class with `objc_getClass("CraftSwiftShim")`; this class finds Zig's
/// delivery exports with `dlsym`. Neither side links the other, so a
/// pure-Swift app (no Zig runtime) and a fully-migrated Zig app (no shim work
/// left) both build and run without dead dependencies.
///
/// The shim decides *what* the answer is, never *how* it reaches the page.
/// Replies go back through Zig's `craft_ios_deliver_result` /
/// `craft_ios_deliver_error`, which own the wire format, the request id, and
/// the escaping. Two components replying to one page by different routes is
/// how this codebase accumulated five envelopes.
@objc(CraftSwiftShim)
final class CraftSwiftShim: NSObject {
    /// Called on main by Zig after serializing its native event once. The
    /// existing page delivery remains in Zig; these are the native listeners.
    @objc(forwardNativeEvent:payload:)
    static func forwardNativeEvent(_ event: String, payload: String) {
        guard CraftWebServices.forwardedEvents.contains(event),
              let bytes = payload.data(using: .utf8),
              let detail = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return }
        CraftWebServices.forward(event, data: detail)
        CraftEventManager.shared.sendToAppScript(event, data: detail)
    }

    /// The coordinator serving hand-offs. Set by `makeCoordinator`, or in an
    /// app with no web view by `CraftHybrid.configure`, which holds it.
    static weak var coordinator: CraftWebView.Coordinator?

    private typealias DeliverResultFn = @convention(c) (
        UnsafePointer<CChar>, UInt, UnsafePointer<CChar>, UInt, Int64
    ) -> Void
    private typealias DeliverErrorFn = @convention(c) (
        UnsafePointer<CChar>, UInt, UnsafePointer<CChar>, UInt,
        UnsafePointer<CChar>, UInt, Int64
    ) -> Void

    private static let deliverResult: DeliverResultFn? = {
        guard let sym = dlsym(dlopen(nil, RTLD_NOW), "craft_ios_deliver_result") else { return nil }
        return unsafeBitCast(sym, to: DeliverResultFn.self)
    }()

    private static let deliverError: DeliverErrorFn? = {
        guard let sym = dlsym(dlopen(nil, RTLD_NOW), "craft_ios_deliver_error") else { return nil }
        return unsafeBitCast(sym, to: DeliverErrorFn.self)
    }()

    /// Entry point for the Zig dispatcher. Selector: handleAction:payload:requestId:
    ///
    /// Returns false when this shim cannot serve the call — no live
    /// coordinator, or no Zig runtime to reply through — so Zig answers the
    /// page with UnknownAction instead of the call vanishing.
    @objc static func handleAction(_ action: String, payload: String, requestId: Int64) -> Bool {
        guard let coordinator, deliverResult != nil else { return false }

        let body = ((try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any]) ?? [:]

        // The synthetic callbackId routes this call's reply back through Zig.
        // It carries the action too, because the reply helpers do not otherwise
        // know it, and Zig's reply names the action for the page's
        // action-matching fallback.
        coordinator.dispatch(action: action, body: body, callbackId: "zig:\(requestId):\(action)")
        return true
    }

    /// Route a resolve through Zig when the callbackId marks a hand-off.
    /// Returns true when the reply has been (or could only be) handled here.
    static func deliverResultIfHandOff(_ callbackId: String, json: String) -> Bool {
        guard let (requestId, action) = parseHandOffId(callbackId) else { return false }
        guard let deliverResult else { return true } // hand-off id but no runtime: drop, never eval JS
        action.withCString { a in
            json.withCString { j in
                deliverResult(a, UInt(strlen(a)), j, UInt(strlen(j)), requestId)
            }
        }
        return true
    }

    /// Route a rejection through Zig's error path, so the page's promise
    /// rejects rather than resolving with an error-shaped object.
    static func deliverErrorIfHandOff(_ callbackId: String, message: String, code: String) -> Bool {
        guard let (requestId, action) = parseHandOffId(callbackId) else { return false }
        guard let deliverError else { return true }
        action.withCString { a in
            message.withCString { m in
                code.withCString { c in
                    deliverError(a, UInt(strlen(a)), m, UInt(strlen(m)), c, UInt(strlen(c)), requestId)
                }
            }
        }
        return true
    }

    /// "zig:<requestId>:<action>" -> (requestId, action). Nil for ordinary
    /// page-issued callback ids, which keep their JavaScript reply path.
    private static func parseHandOffId(_ callbackId: String) -> (Int64, String)? {
        guard callbackId.hasPrefix("zig:") else { return nil }
        let rest = callbackId.dropFirst(4)
        guard let sep = rest.firstIndex(of: ":"), let id = Int64(rest[..<sep]) else { return nil }
        return (id, String(rest[rest.index(after: sep)...]))
    }
}
