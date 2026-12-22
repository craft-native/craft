import UIKit

/// Focus-aware UIKit container for Apple TV's Focus Engine with parallax tilt,
/// coordinated spring lift, ambient shadow elevation, and `focusStyle` swapping.
class CraftTVFocusableView: UIView {
    var nodeId: String = ""
    var isFocusableNode: Bool = false
    var hasTVPreferredFocus: Bool = false
    var focusScale: CGFloat = 1.035
    var tvParallax: Bool = true
    var focusBorderColor: UIColor?
    var focusBorderWidth: CGFloat = 2.0
    var baseBorderColor: UIColor?
    var baseBorderWidth: CGFloat = 0
    var baseShadowOpacity: Float = 0
    var baseShadowRadius: CGFloat = 0
    var focusShadowOpacity: Float = 0.38
    var focusShadowRadius: CGFloat = 28

    var onFocusChange: ((String, Bool) -> Void)?
    var onPress: ((String) -> Void)?

    private var parallaxGroup: UIMotionEffectGroup?

    override var canBecomeFocused: Bool {
        isFocusableNode && !isHidden && alpha > 0.01 && isUserInteractionEnabled
    }

    func applyFocusMotionEffects(_ enabled: Bool) {
        if let existing = parallaxGroup {
            removeMotionEffect(existing)
            parallaxGroup = nil
        }
        guard enabled, tvParallax, !UIAccessibility.isReduceMotionEnabled else { return }
        let xEffect = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        xEffect.minimumRelativeValue = -6
        xEffect.maximumRelativeValue = 6
        let yEffect = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        yEffect.minimumRelativeValue = -6
        yEffect.maximumRelativeValue = 6
        let group = UIMotionEffectGroup()
        group.motionEffects = [xEffect, yEffect]
        addMotionEffect(group)
        parallaxGroup = group
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = (context.nextFocusedView === self)
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let targetScale: CGFloat = (focused && !reduceMotion) ? focusScale : 1.0

        coordinator.addCoordinatedAnimations({
            self.transform = CGAffineTransform(scaleX: targetScale, y: targetScale)
            self.layer.shadowColor = UIColor.black.cgColor
            self.layer.shadowOffset = CGSize(width: 0, height: focused ? 14 : 4)
            self.layer.shadowOpacity = focused ? self.focusShadowOpacity : self.baseShadowOpacity
            self.layer.shadowRadius = focused ? self.focusShadowRadius : self.baseShadowRadius
            if focused {
                self.layer.borderColor = (self.focusBorderColor ?? self.tintColor ?? UIColor.systemIndigo).cgColor
                self.layer.borderWidth = self.focusBorderWidth
                self.layer.zPosition = 20
            } else {
                self.layer.borderColor = self.baseBorderColor?.cgColor
                self.layer.borderWidth = self.baseBorderWidth
                self.layer.zPosition = 0
            }
        }, completion: nil)

        applyFocusMotionEffects(focused)
        if !nodeId.isEmpty {
            onFocusChange?(nodeId, focused)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }), isFocusableNode, !nodeId.isEmpty {
            onPress?(nodeId)
            return
        }
        super.pressesEnded(presses, with: event)
    }
}

/// Automatically inserts `UIFocusGuide` bridges across uneven Bento Grid tiles
/// so Siri Remote directional navigation never hits dead zones.
enum CraftTVBentoFocusSolver {
    static func installGuides(in container: UIView, focusables: [UIView], existingGuides: inout [UIFocusGuide]) {
        for guide in existingGuides {
            container.removeLayoutGuide(guide)
        }
        existingGuides.removeAll()
        guard focusables.count >= 2 else { return }

        // Sort top-to-bottom, left-to-right and bridge any row with fewer items
        // than the container width to the nearest focusable tile.
        let sorted = focusables.sorted {
            abs($0.frame.minY - $1.frame.minY) > 12 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX
        }
        for view in sorted {
            let rightGap = container.bounds.width - view.frame.maxX
            if rightGap > 80 {
                // If no tile sits directly to the right, install a guide pointing to the nearest lower-right tile.
                let hasDirectRight = sorted.contains { other in
                    other !== view
                        && other.frame.minX >= view.frame.maxX - 4
                        && other.frame.maxY > view.frame.minY + 4
                        && other.frame.minY < view.frame.maxY - 4
                }
                if !hasDirectRight, let fallback = sorted.first(where: { $0 !== view && $0.frame.minX >= view.frame.maxX - 4 }) {
                    let guide = UIFocusGuide()
                    container.addLayoutGuide(guide)
                    guide.preferredFocusEnvironments = [fallback]
                    NSLayoutConstraint.activate([
                        guide.leadingAnchor.constraint(equalTo: view.trailingAnchor),
                        guide.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                        guide.topAnchor.constraint(equalTo: view.topAnchor),
                        guide.heightAnchor.constraint(equalTo: view.heightAnchor),
                    ])
                    existingGuides.append(guide)
                }
            }
        }
    }
}
