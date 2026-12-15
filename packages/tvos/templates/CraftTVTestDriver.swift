#if CRAFT_TEST_DRIVER
import Foundation
import UIKit

/// Automated Siri Remote UI test driver for tvOS Simulator CI (`-D CRAFT_TEST_DRIVER`).
/// Polls a JSON command file in `CRAFT_TEST_DIR` and writes focus/tree snapshots back.
final class CraftTVTestDriver {
    private let dir: URL
    private weak var controller: CraftTVRootViewController?
    private var timer: Timer?

    init(directory: String, controller: CraftTVRootViewController) {
        self.dir = URL(fileURLWithPath: directory, isDirectory: true)
        self.controller = controller
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    private func poll() {
        let cmdURL = dir.appendingPathComponent("command.json")
        guard FileManager.default.fileExists(atPath: cmdURL.path),
              let data = try? Data(contentsOf: cmdURL),
              let cmd = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = cmd["action"] as? String else { return }
        try? FileManager.default.removeItem(at: cmdURL)

        var result: [String: Any] = ["ok": true, "action": action]
        switch action {
        case "press":
            let button = cmd["button"] as? String ?? "select"
            controller?.runtime.dispatchRemotePress(button: button, phase: "began")
            controller?.runtime.dispatchRemotePress(button: button, phase: "ended")
        case "snapshot":
            let focused = UIScreen.main.focusedView
            result["focusedClass"] = focused.map { String(describing: type(of: $0)) } ?? NSNull()
            result["focusedLabel"] = focused?.accessibilityLabel ?? NSNull()
            result["subviewCount"] = controller?.renderer.rootView.subviews.count ?? 0
        default:
            result = ["ok": false, "error": "Unknown tvOS test action: \(action)"]
        }

        if let out = try? JSONSerialization.data(withJSONObject: result) {
            try? out.write(to: dir.appendingPathComponent("result.json"), options: .atomic)
        }
    }
}
#endif
