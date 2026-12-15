import UIKit

/// Handles Siri Remote & HDMI-CEC TV remote presses while strictly honoring
/// Apple TV HIG for the Menu button (root screen exits to Apple TV Home).
final class CraftTVRemoteHandler: NSObject {
    var hasDismissibleLayer: Bool = false
    var onRemotePress: ((String, String) -> Void)?

    func installGestures(on view: UIView) {
        let longPlay = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPlayPause(_:)))
        longPlay.allowedPressTypes = [NSNumber(value: UIPress.PressType.playPause.rawValue)]
        longPlay.minimumPressDuration = 0.65
        view.addGestureRecognizer(longPlay)
    }

    @objc private func handleLongPlayPause(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began {
            onRemotePress?("playPause", "longPress")
        }
    }

    private func mapPress(_ type: UIPress.PressType) -> String? {
        switch type {
        case .select: return "select"
        case .menu: return "menu"
        case .playPause: return "playPause"
        case .upArrow: return "up"
        case .downArrow: return "down"
        case .leftArrow: return "left"
        case .rightArrow: return "right"
        case .pageUp: return "pageUp"
        case .pageDown: return "pageDown"
        @unknown default: return nil
        }
    }

    func handlePressesBegan(_ presses: Set<UIPress>) -> Bool {
        for press in presses {
            guard let name = mapPress(press.type) else { continue }
            if press.type == .menu {
                // Apple TV App Review requirement: ONLY consume Menu when dismissing a modal/drawer/pushed screen.
                if hasDismissibleLayer {
                    onRemotePress?(name, "began")
                    return true
                }
                return false
            }
            if press.type == .playPause {
                onRemotePress?(name, "began")
                return true
            }
            // Directional arrows and Select let UIKit Focus Engine navigate normally while still notifying listeners.
            onRemotePress?(name, "began")
        }
        return false
    }

    func handlePressesEnded(_ presses: Set<UIPress>) -> Bool {
        for press in presses {
            guard let name = mapPress(press.type) else { continue }
            if press.type == .menu {
                if hasDismissibleLayer {
                    onRemotePress?(name, "ended")
                    return true
                }
                return false
            }
            if press.type == .playPause {
                onRemotePress?(name, "ended")
                return true
            }
            onRemotePress?(name, "ended")
        }
        return false
    }
}
