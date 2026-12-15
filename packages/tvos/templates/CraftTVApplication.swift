import Foundation
import UIKit

struct CraftTVConfig: Decodable {
    let appName: String
    let bundleId: String
    let url: String?
    let appearance: String?
    let backgroundColor: String?
    let backgroundColorDark: String?
    let tintColor: String?
    let keepAwake: Bool?
    let appGroup: String?
    let initialScreen: String?
    let nativeScreens: [String: String]?

    static func load() -> CraftTVConfig {
        if let url = Bundle.main.url(forResource: "craft.config", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(CraftTVConfig.self, from: data) {
            return decoded
        }
        return CraftTVConfig(
            appName: Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Craft TV",
            bundleId: Bundle.main.bundleIdentifier ?? "dev.craft.tvos",
            url: nil,
            appearance: "dark",
            backgroundColor: "#07090F",
            backgroundColorDark: "#07090F",
            tintColor: "#6366F1",
            keepAwake: true,
            appGroup: nil,
            initialScreen: "TV",
            nativeScreens: nil
        )
    }
}

@main
final class CraftTVAppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    private var rootController: CraftTVRootViewController?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let config = CraftTVConfig.load()
        application.isIdleTimerDisabled = config.keepAwake ?? true

        let window = UIWindow(frame: UIScreen.main.bounds)
        if config.appearance == "dark" {
            window.overrideUserInterfaceStyle = .dark
        } else if config.appearance == "light" {
            window.overrideUserInterfaceStyle = .light
        }
        if let tint = config.tintColor {
            window.tintColor = CraftTVColor.parse(tint, fallback: .systemIndigo)
        }

        let controller = CraftTVRootViewController(config: config)
        self.rootController = controller
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        rootController?.runtime.dispatchLifecycle("active")
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        rootController?.runtime.dispatchLifecycle("background")
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        rootController?.runtime.dispatchDeepLink(url.absoluteString)
        return true
    }
}

final class CraftTVRootViewController: UIViewController {
    let config: CraftTVConfig
    let renderer: CraftTVRenderer
    let runtime: CraftTVRuntime
    let remoteHandler = CraftTVRemoteHandler()

    init(config: CraftTVConfig) {
        self.config = config
        self.renderer = CraftTVRenderer()
        self.runtime = CraftTVRuntime(config: config, renderer: self.renderer)
        super.init(nibName: nil, bundle: nil)
        self.renderer.onEvent = { [weak self] nodeId, eventName, payload in
            self?.runtime.dispatchEvent(nodeId: nodeId, eventName: eventName, payload: payload)
        }
        self.remoteHandler.onRemotePress = { [weak self] button, phase in
            self?.runtime.dispatchRemotePress(button: button, phase: phase)
        }
    }

    required init?(coder: NSCoder) { fatalError("CraftTVRootViewController is instantiated in code") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bg = traitCollection.userInterfaceStyle == .dark
            ? (config.backgroundColorDark ?? config.backgroundColor ?? "#07090F")
            : (config.backgroundColor ?? "#F3F5F8")
        view.backgroundColor = CraftTVColor.parse(bg, fallback: .black)

        renderer.rootView.frame = view.bounds
        renderer.rootView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(renderer.rootView)

        remoteHandler.installGestures(on: view)
        runtime.onHasDismissibleLayerChanged = { [weak self] hasLayer in
            self?.remoteHandler.hasDismissibleLayer = hasLayer
        }
        runtime.start(
            route: config.initialScreen ?? "TV",
            viewport: view.bounds.size,
            colorScheme: traitCollection.userInterfaceStyle == .dark ? "dark" : "light"
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        renderer.rootView.frame = view.bounds
        renderer.rootView.setNeedsLayout()
        runtime.dispatchViewport(view.bounds.size)
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            let isDark = traitCollection.userInterfaceStyle == .dark
            renderer.setDarkMode(isDark)
            runtime.dispatchAppearance(isDark ? "dark" : "light")
        }
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let preferred = renderer.preferredFocusView() {
            return [preferred]
        }
        return super.preferredFocusEnvironments
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if remoteHandler.handlePressesBegan(presses) { return }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if remoteHandler.handlePressesEnded(presses) { return }
        super.pressesEnded(presses, with: event)
    }
}
