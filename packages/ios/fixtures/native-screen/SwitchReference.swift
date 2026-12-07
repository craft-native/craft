import ObjectiveC
import SwiftUI
import UIKit

/// Test-only comparison for #416. No Craft renderer, authored styling, event
/// handler, or value echo touches this switch. Drive it with the same physical
/// tap as the native-screen fixture: comparing a tap with a Settings drag
/// compares different UIKit tracking animations.
struct SwitchReference: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .black
        let toggle = UISwitch()
        toggle.accessibilityIdentifier = "reference-switch"
        toggle.frame.origin = CGPoint(x: 16, y: 450)
        controller.view.addSubview(toggle)
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// Only the generated regression app installs this public event-dispatch hook,
/// and only with the explicit load argument. A short main-thread stall after
/// touch-down reproduces missed short taps in plain UIKit as well as Craft.
/// It neither changes touches nor invokes any control or script callback.
enum SwitchInputLoad {
    static func installIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--switch-input-load") else { return }
        _ = installOnce
    }

    private static let installOnce: Void = {
        let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:)))!
        let loaded = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.craft_loadedSwitchEvent(_:)))!
        method_exchangeImplementations(original, loaded)
    }()
}

extension UIApplication {
    @objc func craft_loadedSwitchEvent(_ event: UIEvent) {
        let began = event.allTouches?.contains(where: { $0.phase == .began }) == true
        craft_loadedSwitchEvent(event)
        if began { Thread.sleep(forTimeInterval: 0.06) }
    }
}
