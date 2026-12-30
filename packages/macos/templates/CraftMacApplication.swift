import AppKit
#if CRAFT_MEDIA
import AVKit
#endif
import ZigJS
import CoreImage
#if CRAFT_NOTIFICATIONS
import UserNotifications
#endif
import UniformTypeIdentifiers
import Carbon.HIToolbox
import ServiceManagement

/// A window that tells its screen when Escape reaches it unhandled: the screen hears it as the desktop
/// command `escape` (close the open item, dismiss a sheet).
final class CraftMacWindow: NSWindow, CraftMacEscapeClosing {
    weak var runtime: CraftMacRuntime?
    /// A status item's popover panel: borderless, yet it takes the keyboard, and Escape closes it.
    var isPanel = false
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { isPanel || super.canBecomeKey }
    override func cancelOperation(_ sender: Any?) {
        if let onEscape { onEscape(); return }
        runtime?.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": "escape"]])
    }
}

struct CraftMacNavigationEntry {
    let screen: String
    let params: [String: Any]
    let path: String
}

/// Native AppKit `NSToolbar` controller supporting `.preference` (Settings tab bar)
/// and `.unified` / `.unifiedCompact` / `.expanded` / `.automatic` window toolbars (#676).
final class CraftMacToolbarController: NSObject, NSToolbarDelegate, NSSearchFieldDelegate {
    struct ItemSpec {
        let id: String
        let kind: String
        let label: String
        let paletteLabel: String
        let tooltip: String?
        let symbol: String?
        let selectable: Bool
        let isNavigational: Bool
        let bordered: Bool?
        let disabled: Bool
        let segments: [String]
        let segmentSymbols: [String]
        let selectedSegment: Int
        let placeholder: String?
        let value: String?

        var toolbarIdentifier: NSToolbarItem.Identifier {
            switch kind {
            case "flexibleSpace": return .flexibleSpace
            case "space": return .space
            case "sidebarTrackingSeparator": return .sidebarTrackingSeparator
            default: return NSToolbarItem.Identifier(id)
            }
        }

        static func parse(_ raw: [String: Any], index: Int) -> ItemSpec? {
            let kind = (raw["kind"] as? String ?? raw["type"] as? String ?? (raw["selectable"] as? Bool == true ? "tab" : "button"))
            let id = raw["id"] as? String ?? (["flexibleSpace", "space", "sidebarTrackingSeparator"].contains(kind) ? "\(kind)-\(index)" : nil)
            guard let id, !id.isEmpty else { return nil }
            let label = raw["label"] as? String ?? raw["title"] as? String ?? ""
            let paletteLabel = raw["paletteLabel"] as? String ?? (label.isEmpty ? id : label)
            let selectable = raw["selectable"] as? Bool ?? (kind == "tab" || kind == "selectable")
            let segments = (raw["segments"] as? [Any] ?? []).compactMap { entry -> String? in
                if let s = entry as? String { return s }
                if let dict = entry as? [String: Any] { return dict["label"] as? String ?? dict["title"] as? String }
                return nil
            }
            let segmentSymbols = (raw["segments"] as? [Any] ?? []).map { entry -> String in
                (entry as? [String: Any])?["symbol"] as? String ?? ""
            }
            let selectedSegment = (raw["selectedSegment"] as? NSNumber)?.intValue ?? 0
            return ItemSpec(
                id: id,
                kind: kind,
                label: label,
                paletteLabel: paletteLabel,
                tooltip: raw["tooltip"] as? String ?? raw["toolTip"] as? String,
                symbol: raw["symbol"] as? String ?? raw["icon"] as? String,
                selectable: selectable,
                isNavigational: raw["isNavigational"] as? Bool ?? false,
                bordered: raw["bordered"] as? Bool,
                disabled: raw["disabled"] as? Bool ?? false,
                segments: segments,
                segmentSymbols: segmentSymbols,
                selectedSegment: selectedSegment,
                placeholder: raw["placeholder"] as? String,
                value: raw["value"] as? String
            )
        }
    }

    private(set) var toolbar: NSToolbar?
    private(set) var items: [ItemSpec] = []
    private var itemsById: [String: ItemSpec] = [:]
    private var toolbarStyleMode: NSWindow.ToolbarStyle = .automatic
    private var searchItemIds: [ObjectIdentifier: String] = [:]
    private var segmentedItemIds: [ObjectIdentifier: String] = [:]
    var onSelect: ((String, [String: Any]) -> Void)?

    static func parseToolbarStyle(_ raw: String?) -> NSWindow.ToolbarStyle? {
        switch raw {
        case "preference": return .preference
        case "unified": return .unified
        case "unifiedCompact": return .unifiedCompact
        case "expanded": return .expanded
        case "automatic": return .automatic
        default: return nil
        }
    }

    static func parseDisplayMode(_ raw: String?, for style: NSWindow.ToolbarStyle) -> NSToolbar.DisplayMode {
        switch raw {
        case "iconOnly": return .iconOnly
        case "labelOnly": return .labelOnly
        case "iconAndLabel": return .iconAndLabel
        default: return style == .preference ? .iconAndLabel : .iconOnly
        }
    }

    func configure(window: NSWindow, toolbarStyle rawStyle: String?, config: [String: Any]?) {
        let style = Self.parseToolbarStyle(rawStyle ?? (config?["style"] as? String))
        if let style {
            toolbarStyleMode = style
            window.toolbarStyle = style
        }
        guard let config else { return }
        if toolbarStyleMode == .preference {
            window.titleVisibility = .visible
            window.titlebarAppearsTransparent = false
        }

        let rawItems = config["items"] as? [[String: Any]] ?? []
        items = rawItems.enumerated().compactMap { ItemSpec.parse($0.element, index: $0.offset) }
        itemsById = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        searchItemIds.removeAll()
        segmentedItemIds.removeAll()

        let identifier = config["identifier"] as? String ?? config["id"] as? String ?? "craft.toolbar.\(window.title)"
        let next = NSToolbar(identifier: NSToolbar.Identifier(identifier))
        next.delegate = self
        next.displayMode = Self.parseDisplayMode(config["displayMode"] as? String, for: toolbarStyleMode)
        next.allowsUserCustomization = config["allowsUserCustomization"] as? Bool ?? false
        next.autosavesConfiguration = config["autosavesConfiguration"] as? Bool ?? false
        next.showsBaselineSeparator = config["showsBaselineSeparator"] as? Bool ?? true

        toolbar = next
        window.toolbar = next

        let explicitSelected = config["selectedItem"] as? String ?? config["selectedItemId"] as? String
        if let explicitSelected, itemsById[explicitSelected]?.selectable == true {
            next.selectedItemIdentifier = NSToolbarItem.Identifier(explicitSelected)
        } else if let firstSelectable = items.first(where: { $0.selectable }) {
            next.selectedItemIdentifier = firstSelectable.toolbarIdentifier
        }
    }

    @discardableResult
    func selectItem(_ id: String?) -> Bool {
        guard let toolbar else { return false }
        guard let id, !id.isEmpty else {
            toolbar.selectedItemIdentifier = nil
            return true
        }
        guard itemsById[id]?.selectable == true else { return false }
        toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(id)
        return true
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        items.map(\.toolbarIdentifier)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        items.map(\.toolbarIdentifier)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        items.filter(\.selectable).map(\.toolbarIdentifier)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let spec = itemsById[itemIdentifier.rawValue] else { return nil }
        if spec.kind == "search" {
            let searchItem = NSSearchToolbarItem(itemIdentifier: itemIdentifier)
            searchItem.label = spec.label
            searchItem.paletteLabel = spec.paletteLabel
            searchItem.toolTip = spec.tooltip
            searchItem.isEnabled = !spec.disabled
            if let placeholder = spec.placeholder { searchItem.searchField.placeholderString = placeholder }
            if let value = spec.value { searchItem.searchField.stringValue = value }
            searchItem.searchField.delegate = self
            searchItem.searchField.target = self
            searchItem.searchField.action = #selector(searchSubmitted(_:))
            searchItemIds[ObjectIdentifier(searchItem.searchField)] = spec.id
            return searchItem
        }

        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = spec.label
        item.paletteLabel = spec.paletteLabel
        item.toolTip = spec.tooltip
        item.isNavigational = spec.isNavigational
        item.isEnabled = !spec.disabled

        if spec.kind == "segmented", !spec.segments.isEmpty {
            let segmented = NSSegmentedControl(labels: spec.segments, trackingMode: .selectOne, target: self, action: #selector(segmentedChanged(_:)))
            for (index, symbol) in spec.segmentSymbols.enumerated() where !symbol.isEmpty && index < segmented.segmentCount {
                if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.segments[index]) {
                    segmented.setImage(img, forSegment: index)
                }
            }
            if spec.selectedSegment >= 0 && spec.selectedSegment < segmented.segmentCount {
                segmented.selectedSegment = spec.selectedSegment
            }
            segmented.isEnabled = !spec.disabled
            segmentedItemIds[ObjectIdentifier(segmented)] = spec.id
            item.view = segmented
            return item
        }

        if let symbol = spec.symbol, !symbol.isEmpty,
           let baseImage = NSImage(systemSymbolName: symbol, accessibilityDescription: spec.label.isEmpty ? spec.id : spec.label) {
            let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
            let image = baseImage.withSymbolConfiguration(config) ?? baseImage
            image.isTemplate = true
            item.image = image
        }
        if let bordered = spec.bordered {
            item.isBordered = bordered
        } else {
            item.isBordered = !(spec.selectable && toolbarStyleMode == .preference)
        }
        item.target = self
        item.action = #selector(itemClicked(_:))
        return item
    }

    @objc func itemClicked(_ sender: NSToolbarItem) {
        let id = sender.itemIdentifier.rawValue
        if itemsById[id]?.selectable == true {
            toolbar?.selectedItemIdentifier = sender.itemIdentifier
        }
        onSelect?(id, ["kind": itemsById[id]?.kind ?? "button"])
    }

    @objc func segmentedChanged(_ sender: NSSegmentedControl) {
        guard let id = segmentedItemIds[ObjectIdentifier(sender)] else { return }
        let idx = sender.selectedSegment
        let label = (idx >= 0 && idx < sender.segmentCount) ? (sender.label(forSegment: idx) ?? "") : ""
        onSelect?(id, ["kind": "segmented", "segmentIndex": idx, "segmentLabel": label])
    }

    @objc func searchSubmitted(_ sender: NSSearchField) {
        guard let id = searchItemIds[ObjectIdentifier(sender)] else { return }
        onSelect?(id, ["kind": "search", "query": sender.stringValue, "submitted": true])
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = obj.object as? NSSearchField, let id = searchItemIds[ObjectIdentifier(field)] else { return }
        onSelect?(id, ["kind": "search", "query": field.stringValue, "submitted": false])
    }
}

/// Computes top-anchored / centered macOS window frames and respects Reduce Motion (#677).
enum CraftMacWindowResize {
    static func anchoredFrame(current: CGRect, width: CGFloat, height: CGFloat, anchor: String?) -> CGRect {
        let targetWidth = max(1, width)
        let targetHeight = max(1, height)
        let origin: CGPoint
        switch anchor ?? "top-left" {
        case "top-center":
            origin = CGPoint(
                x: current.origin.x + (current.size.width - targetWidth) / 2.0,
                y: current.origin.y + (current.size.height - targetHeight)
            )
        case "center":
            origin = CGPoint(
                x: current.origin.x + (current.size.width - targetWidth) / 2.0,
                y: current.origin.y + (current.size.height - targetHeight) / 2.0
            )
        case "bottom-left":
            origin = current.origin
        default: // "top-left"
            origin = CGPoint(
                x: current.origin.x,
                y: current.origin.y + (current.size.height - targetHeight)
            )
        }
        return CGRect(origin: origin, size: CGSize(width: targetWidth, height: targetHeight))
    }

    static func shouldAnimate(_ requested: Bool, reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) -> Bool {
        requested && !reduceMotion
    }

    @discardableResult
    static func resizeWindow(
        _ window: NSWindow,
        width: CGFloat,
        height: CGFloat,
        animate: Bool = false,
        anchor: String? = "top-left",
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) -> CGRect {
        let target = anchoredFrame(current: window.frame, width: width, height: height, anchor: anchor)
        window.setFrame(target, display: true, animate: shouldAnimate(animate, reduceMotion: reduceMotion))
        return target
    }
}

/// Manages native view/rect-anchored `NSPopover` instances for a window (#677).
final class CraftMacPopoverController: NSObject, NSPopoverDelegate {
    private var popovers: [String: NSPopover] = [:]
    private var popoverIds: [ObjectIdentifier: String] = [:]
    private var cleanupHandlers: [String: () -> Void] = [:]

    var onOpen: ((String) -> Void)?
    var onClose: ((String) -> Void)?

    static func parseBehavior(_ raw: String?) -> NSPopover.Behavior {
        switch raw {
        case "semitransient": return .semitransient
        case "applicationDefined": return .applicationDefined
        default: return .transient
        }
    }

    static func resolveEdge(_ raw: String?, isFlipped: Bool) -> NSRectEdge {
        switch raw {
        case "minX", "left": return .minX
        case "maxX", "right": return .maxX
        case "minY": return .minY
        case "maxY": return .maxY
        case "top": return isFlipped ? .minY : .maxY
        default: return isFlipped ? .maxY : .minY // "bottom"
        }
    }

    static func resolvePositioningRect(_ rectDict: [String: Any]?, in view: NSView) -> CGRect {
        guard let rectDict else { return view.bounds }
        let x = CGFloat((rectDict["x"] as? NSNumber)?.doubleValue ?? 0)
        let y = CGFloat((rectDict["y"] as? NSNumber)?.doubleValue ?? 0)
        let width = max(1, CGFloat((rectDict["width"] as? NSNumber)?.doubleValue ?? 1))
        let height = max(1, CGFloat((rectDict["height"] as? NSNumber)?.doubleValue ?? 1))
        if view.isFlipped {
            return CGRect(x: x, y: y, width: width, height: height)
        }
        return CGRect(x: x, y: view.bounds.height - y - height, width: width, height: height)
    }

    static func makeContentViewController(options: [String: Any], size: CGSize) -> NSViewController {
        let controller = NSViewController()
        let root = NSView(frame: CGRect(origin: .zero, size: size))
        let titleText = options["title"] as? String ?? ""
        let messageText = (options["message"] as? String) ?? (options["text"] as? String) ?? ""
        let padding: CGFloat = 14
        let contentWidth = max(40, size.width - padding * 2)

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        if !titleText.isEmpty {
            let titleLabel = NSTextField(wrappingLabelWithString: titleText)
            titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            titleLabel.textColor = .labelColor
            titleLabel.preferredMaxLayoutWidth = contentWidth
            stack.addArrangedSubview(titleLabel)
        }
        if !messageText.isEmpty {
            let bodyLabel = NSTextField(wrappingLabelWithString: messageText)
            bodyLabel.font = NSFont.systemFont(ofSize: 12)
            bodyLabel.textColor = .secondaryLabelColor
            bodyLabel.preferredMaxLayoutWidth = contentWidth
            stack.addArrangedSubview(bodyLabel)
        }
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: padding),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -padding),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: padding),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor, constant: -padding),
        ])
        controller.view = root
        return controller
    }

    @discardableResult
    func show(
        id: String,
        relativeTo rect: CGRect,
        of positioningView: NSView,
        options: [String: Any],
        contentViewController: NSViewController? = nil,
        onCleanup: (() -> Void)? = nil,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) -> NSPopover {
        _ = close(id: id)

        let width = max(80, CGFloat((options["width"] as? NSNumber)?.doubleValue ?? 300))
        let height = max(48, CGFloat((options["height"] as? NSNumber)?.doubleValue ?? 180))
        let size = CGSize(width: width, height: height)

        let popover = NSPopover()
        popover.behavior = Self.parseBehavior(options["behavior"] as? String)
        popover.animates = CraftMacWindowResize.shouldAnimate((options["animates"] as? Bool) ?? true, reduceMotion: reduceMotion)
        popover.contentSize = size
        popover.contentViewController = contentViewController ?? Self.makeContentViewController(options: options, size: size)
        popover.delegate = self

        popovers[id] = popover
        popoverIds[ObjectIdentifier(popover)] = id
        if let onCleanup { cleanupHandlers[id] = onCleanup }

        let edge = Self.resolveEdge(options["preferredEdge"] as? String, isFlipped: positioningView.isFlipped)
        popover.show(relativeTo: rect, of: positioningView, preferredEdge: edge)
        return popover
    }

    @discardableResult
    func close(id: String? = nil) -> Bool {
        if let id {
            guard let popover = popovers[id] else { return false }
            popover.performClose(nil)
            if popovers[id] != nil {
                popover.close()
                if popovers[id] != nil { finishClose(id: id, popover: popover) }
            }
            return true
        }
        let ids = Array(popovers.keys)
        guard !ids.isEmpty else { return false }
        for key in ids { _ = close(id: key) }
        return true
    }

    func closeAll() {
        _ = close(id: nil)
    }

    func isShown(id: String) -> Bool {
        popovers[id]?.isShown == true
    }

    private func finishClose(id: String, popover: NSPopover) {
        popovers.removeValue(forKey: id)
        popoverIds.removeValue(forKey: ObjectIdentifier(popover))
        cleanupHandlers.removeValue(forKey: id)?()
        onClose?(id)
    }

    func popoverDidShow(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, let id = popoverIds[ObjectIdentifier(popover)] else { return }
        onOpen?(id)
    }

    func popoverDidClose(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover, let id = popoverIds[ObjectIdentifier(popover)] else { return }
        finishClose(id: id, popover: popover)
    }
}

final class CraftMacScene: NSObject, NSWindowDelegate {
    let name: String
    let window: NSWindow
    var runtime: CraftMacRuntime
    var renderer: CraftMacRenderer
    weak var application: CraftMacApplication?
    var backStack: [CraftMacNavigationEntry] = []
    var forwardStack: [CraftMacNavigationEntry] = []
    var currentEntry: CraftMacNavigationEntry
    /// Where the close button's top-left corner sits, from the window's top-left (`--traffic-lights 18,18`):
    /// a browser lines the buttons up with its own toolbar row. Nil keeps AppKit's place.
    let trafficLights: CGPoint?
    /// The screen has work to finish before the app quits (`craft.desktop.onQuit`).
    var holdsQuit = false
    /// The content width the screen last heard, so a resize that changes nothing sends nothing.
    var reportedViewportWidth: CGFloat = -1
    /// A status item's popover (`options.panel`): a borderless panel under the item, shown by the item.
    let isPanel: Bool
    weak var statusItem: CraftMacStatusItem?
    var toolbarController: CraftMacToolbarController?
    private lazy var popoverController: CraftMacPopoverController = {
        let controller = CraftMacPopoverController()
        controller.onOpen = { [weak self] id in
            guard let self else { return }
            let detail: [String: Any] = ["window": self.name, "id": id]
            self.runtime.send("CRAFT_EVENT", ["event": "craft:popover:open", "detail": detail])
        }
        controller.onClose = { [weak self] id in
            guard let self else { return }
            let detail: [String: Any] = ["window": self.name, "id": id]
            self.runtime.send("CRAFT_EVENT", ["event": "craft:popover:close", "detail": detail])
            self.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["window": self.name, "popoverId": id, "closed": true]])
        }
        return controller
    }()
    /// The split whose sidebar the View menu's sidebar item collapses when focus is outside every split:
    /// the outermost one with a collapsible sidebar pane. A split holding the focus answers first itself.
    var sidebarSplit: CraftMacSplit? {
        func depth(_ view: NSView) -> Int { var count = 0, current = view.superview; while let next = current { count += 1; current = next.superview }; return count }
        return renderer.boxes.values.compactMap { $0.control as? CraftMacSplit }
            .filter { $0.window === window && $0.sidebarIndex != nil }
            .min { depth($0) < depth($1) }
    }
    var inspectorSplit: CraftMacSplit? {
        func depth(_ view: NSView) -> Int { var count = 0, current = view.superview; while let next = current { count += 1; current = next.superview }; return count }
        return renderer.boxes.values.compactMap { $0.control as? CraftMacSplit }
            .filter { $0.window === window && $0.inspectorIndex != nil }
            .min { depth($0) < depth($1) }
    }
    @objc func toggleSidebar(_ sender: Any?) { sidebarSplit?.toggleSidebar(sender) }
    @objc func toggleInspector(_ sender: Any?) { inspectorSplit?.toggleInspector(sender) }
    @objc func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleInspector(_:)) {
            guard let split = inspectorSplit else { return false }
            return split.validateMenuItem(item)
        }
        guard item.action == #selector(toggleSidebar(_:)) else { return true }
        guard let split = sidebarSplit else { return false }
        return split.validateMenuItem(item)
    }
    /// The content size the screen started with, which the window corrects once it shows.
    let startedViewport: CGSize
    /// Whether closing this window hides it (`orderOut`) instead of disposing its runtime.
    var keepAlive: Bool
    /// Whether this scene was prewarmed off-screen before its first visible open.
    private(set) var prewarmed: Bool
    /// Whether this scene may order itself front when its first tree draws.
    var autoShow: Bool
    /// True when the window opened immediately with an already-drawn tree (no `firstTreeGrace` wait).
    private(set) var showWasImmediate = false
    private var shown = false
    private var forceClose = false
    private var tornDown = false
    /// How long a window waits for its screen's first tree before it opens without it.
    static let firstTreeGrace: TimeInterval = 0.5

    static func resolveKeepAlive(name: String, isPanel: Bool, hasStatusItem: Bool, prewarmed: Bool, options: [String: Any]) -> Bool {
        if let behavior = (options["closeBehavior"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            if behavior == "hide" { return true }
            if behavior == "dispose" || behavior == "close" || behavior == "destroy" { return false }
        }
        if let keep = options["keepAlive"] as? Bool { return keep }
        if let reusable = options["reusable"] as? Bool { return reusable }
        return name == "main" || isPanel || hasStatusItem || prewarmed || name.lowercased() == "settings"
    }

    /// `runtime` is the screen already started for this window (the main one starts before AppKit has
    /// launched); without one the screen starts here, and evaluates its bundle while the window is made.
    /// With `hidden: true` the scene and runtime render off-screen without ordering the window front.
    init(name: String, route: String, options: [String: Any], application: CraftMacApplication, runtime prepared: CraftMacRuntime? = nil, hidden: Bool = false) {
        CraftTrace.mark("scene \(name)")
        self.name = name
        self.application = application
        let initialParams = options["params"] as? [String: Any] ?? [:]
        let initialPath = options["routeURL"] as? String ?? (route == application.initialRoute ? "/" : route)
        self.currentEntry = CraftMacNavigationEntry(screen: route, params: initialParams, path: initialPath)
        let width = number(options["width"]) ?? 1120, height = number(options["height"]) ?? 740
        let transparent = (options["titlebarStyle"] as? String ?? application.titlebarStyle) == "transparent"
        let viewport = Self.contentSize(options: options, application: application, name: name)
        runtime = prepared ?? application.startScreen(route: route, options: options, viewport: viewport, colorScheme: CraftMacColor.isDark ? "dark" : "light")
        reportedViewportWidth = viewport.width
        startedViewport = viewport
        renderer = CraftMacRenderer(runtime: runtime)
        let lights = options["trafficLights"] as? [Any] ?? (name == "main" ? application.trafficLights : nil)
        trafficLights = lights.flatMap { values in values.count == 2 ? number(values[0]).flatMap { x in number(values[1]).map { CGPoint(x: x, y: $0) } } : nil }
        isPanel = options["panel"] as? Bool == true
        let startHidden = hidden || isPanel || (options["hidden"] as? Bool == true) || (options["preload"] as? Bool == true)
        prewarmed = !isPanel && (hidden || (options["hidden"] as? Bool == true) || (options["preload"] as? Bool == true))
        autoShow = !startHidden
        keepAlive = Self.resolveKeepAlive(name: name, isPanel: isPanel, hasStatusItem: false, prewarmed: prewarmed, options: options)
        let resizable = options["resizable"] as? Bool != false
        var style: NSWindow.StyleMask = isPanel ? [.borderless] : [.titled, .closable, .miniaturizable]
        if !isPanel && resizable { style.insert(.resizable) }
        if !isPanel && transparent { style.insert(.fullSizeContentView) }
        let panel = CraftMacWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: style, backing: .buffered, defer: true)
        panel.runtime = runtime
        panel.isPanel = isPanel
        window = panel
        CraftTrace.mark("window created")
        super.init()
        renderer.window = window
        window.title = options["title"] as? String ?? application.appName
        if (options["titlebarStyle"] as? String ?? application.titlebarStyle) == "transparent" {
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
        }
        if isPanel {
            window.minSize = CGSize(width: 1, height: 1)
        } else if !resizable {
            window.minSize = CGSize(width: width, height: height)
            window.maxSize = CGSize(width: width, height: height)
        } else {
            let defaultMinW = min(width, 640)
            let defaultMinH = min(height, 400)
            window.minSize = CGSize(width: number(options["minWidth"]) ?? defaultMinW, height: number(options["minHeight"]) ?? defaultMinH)
        }
        // A small window that stays above others (a link opened from another app, a quick look).
        if options["floating"] as? Bool == true { window.level = .floating; window.collectionBehavior.insert(.fullScreenAuxiliary) }
        window.isReleasedWhenClosed = false
        renderer.root.autoresizingMask = [.width, .height]
        if isPanel {
            // A popover's look: the popover material, rounded, with a shadow, above other windows.
            let material = NSVisualEffectView(frame: CGRect(x: 0, y: 0, width: width, height: height))
            material.material = .popover; material.state = .active; material.blendingMode = .behindWindow
            material.wantsLayer = true; material.layer?.cornerRadius = 10; material.layer?.masksToBounds = true
            renderer.root.frame = material.bounds
            material.addSubview(renderer.root)
            window.contentView = material
            window.isOpaque = false; window.backgroundColor = .clear; window.hasShadow = true
            window.level = .popUpMenu; window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel.onEscape = { [weak self] in self?.statusItem?.escape() }
        } else {
            window.contentView = renderer.root
        }
        window.delegate = self; if !isPanel { window.center() }
        if !isPanel, (options["toolbarStyle"] != nil || options["toolbar"] != nil) {
            applyToolbar(style: options["toolbarStyle"] as? String, config: options["toolbar"] as? [String: Any])
        }
        if let autosave = Self.autosaveName(name: name, application: application) { window.setFrameAutosaveName(autosave) }
        if startHidden && !isPanel { window.isExcludedFromWindowsMenu = true }
        // Whatever the screen drew while the window was made is in it before it shows. A screen that has not
        // drawn yet gets a moment to, so the window opens with its content rather than blank.
        runtime.attach(self)
        if autoShow {
            if runtime.hasDrawn {
                showWasImmediate = true
                show()
            } else {
                runtime.whenDrawn { [weak self] in self?.show() }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.firstTreeGrace) { [weak self] in self?.show() }
            }
        }
    }

    /// Attaches or updates a native `NSToolbar` and `NSWindow.ToolbarStyle` on this scene (#676).
    func applyToolbar(style: String?, config: [String: Any]?) {
        guard !isPanel else { return }
        let controller = toolbarController ?? CraftMacToolbarController()
        controller.onSelect = { [weak self] itemId, extra in
            guard let self else { return }
            var detail: [String: Any] = ["window": self.name, "itemId": itemId]
            for (k, v) in extra { detail[k] = v }
            self.runtime.send("CRAFT_EVENT", ["event": "craft:toolbar:select", "detail": detail])
            self.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": detail])
        }
        toolbarController = controller
        controller.configure(window: window, toolbarStyle: style, config: config)
    }

    @discardableResult
    func setToolbarSelectedItem(_ itemId: String?) -> Bool {
        toolbarController?.selectItem(itemId) ?? false
    }

    /// Resizes this scene's window while preserving its anchor edge and respecting Reduce Motion (#677).
    @discardableResult
    func resize(width: CGFloat, height: CGFloat, animate: Bool, anchor: String?) -> CGRect {
        CraftMacWindowResize.resizeWindow(window, width: width, height: height, animate: animate, anchor: anchor)
    }

    /// Presents a native `NSPopover` anchored to a rendered node (`anchorId`) or viewport rect (#677).
    func showPopover(_ options: [String: Any]) -> [String: Any] {
        let id = (options["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "default"
        let anchorId = (options["anchorId"] as? String) ?? (options["targetId"] as? String)
        let positioningView: NSView
        let rect: CGRect
        if let anchorId,
           let box = renderer.boxes.values.first(where: { ($0.props["testID"] as? String ?? $0.props["testId"] as? String ?? $0.id) == anchorId }) {
            positioningView = box
            rect = options["rect"] is [String: Any]
                ? CraftMacPopoverController.resolvePositioningRect(options["rect"] as? [String: Any], in: box)
                : box.bounds
        } else {
            positioningView = renderer.root
            rect = CraftMacPopoverController.resolvePositioningRect(options["rect"] as? [String: Any], in: renderer.root)
        }

        let width = max(80, CGFloat((options["width"] as? NSNumber)?.doubleValue ?? 300))
        let height = max(48, CGFloat((options["height"] as? NSNumber)?.doubleValue ?? 180))
        var customController: NSViewController?
        var cleanup: (() -> Void)?
        if let route = options["route"] as? String, !route.isEmpty, let app = application {
            var childOptions: [String: Any] = [
                "width": Double(width),
                "height": Double(height),
                "panel": true,
            ]
            if let params = options["params"] as? [String: Any] { childOptions["params"] = params }
            if let routeURL = options["routeURL"] as? String { childOptions["routeURL"] = routeURL }
            let childScene = CraftMacScene(name: "popover:\(id)", route: route, options: childOptions, application: app)
            childScene.window.delegate = nil
            childScene.renderer.root.removeFromSuperview()
            childScene.renderer.root.frame = CGRect(x: 0, y: 0, width: width, height: height)
            childScene.renderer.window = window
            let vc = NSViewController()
            vc.view = childScene.renderer.root
            customController = vc
            cleanup = {
                childScene.popoverController.closeAll()
                childScene.runtime.dispose()
                childScene.window.close()
            }
        }

        _ = popoverController.show(
            id: id,
            relativeTo: rect,
            of: positioningView,
            options: options,
            contentViewController: customController,
            onCleanup: cleanup
        )
        return ["id": id, "shown": true]
    }

    @discardableResult
    func closePopover(id: String?) -> Bool {
        popoverController.close(id: id)
    }

    /// Orders the window front the first time. The window is made deferred, so the window server's side
    /// of it is made here, once, rather than updated for each property set while it was configured; and
    /// it opens without the zoom AppKit plays for a new window, which runs a display link and draws it in
    /// over several frames. Later showings animate as usual.
    func show() {
        // A popover panel or prewarmed hidden window shows when opened, not when its screen first draws.
        guard !shown, !isPanel, autoShow else { return }
        shown = true
        window.isExcludedFromWindowsMenu = false
        let behavior = window.animationBehavior
        window.animationBehavior = .none
        CraftTrace.span("window ordered front") { window.makeKeyAndOrderFront(nil) }
        window.animationBehavior = behavior
        placeTrafficLights()
        // The screen started with the size this window was expected to open at; a saved frame the
        // screen cannot fit, or a smaller display, makes it another, which the screen now hears.
        let size = window.contentLayoutRect.size
        if abs(size.width - startedViewport.width) >= 0.5 || abs(size.height - startedViewport.height) >= 0.5 {
            reportedViewportWidth = size.width
            runtime.send("VIEWPORT", ["width": Double(size.width), "height": Double(size.height)])
        }
    }

    /// Shows or brings forward an existing warm scene (prewarmed off-screen or hidden on close) without
    /// rebuilding its runtime when the route matches.
    func present(route: String?, options: [String: Any]) {
        if let title = options["title"] as? String, !title.isEmpty {
            window.title = title
        }
        if options["closeBehavior"] != nil || options["keepAlive"] != nil || options["reusable"] != nil {
            keepAlive = Self.resolveKeepAlive(name: name, isPanel: isPanel, hasStatusItem: statusItem != nil, prewarmed: prewarmed, options: options)
        }
        if !isPanel, (options["toolbarStyle"] != nil || options["toolbar"] != nil) {
            applyToolbar(style: options["toolbarStyle"] as? String, config: options["toolbar"] as? [String: Any])
        }
        if !shown && !isPanel && (options["width"] != nil || options["height"] != nil) {
            let size = Self.contentSize(options: options, application: application ?? CraftMacApplication.shared, name: name)
            if abs(size.width - startedViewport.width) >= 0.5 || abs(size.height - startedViewport.height) >= 0.5 {
                window.setContentSize(size)
                window.center()
                reportedViewportWidth = size.width
                runtime.send("VIEWPORT", ["width": Double(size.width), "height": Double(size.height)])
            }
        }
        if let route, !route.isEmpty, route != currentEntry.screen {
            let params = options["params"] as? [String: Any] ?? [:]
            let path = options["routeURL"] as? String ?? route
            swapScreen(CraftMacNavigationEntry(screen: route, params: params, path: path))
        } else if let params = options["params"] as? [String: Any], !params.isEmpty {
            currentEntry = CraftMacNavigationEntry(screen: currentEntry.screen, params: params, path: options["routeURL"] as? String ?? currentEntry.path)
            runtime.send("CRAFT_EVENT", ["event": "craftDesktopWindowReopened", "detail": ["name": name, "route": currentEntry.screen, "params": params]])
        }
        if !isPanel { window.isExcludedFromWindowsMenu = false }
        if !shown {
            autoShow = true
            if runtime.hasDrawn {
                showWasImmediate = true
                show()
            } else {
                runtime.whenDrawn { [weak self] in self?.show() }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.firstTreeGrace) { [weak self] in self?.show() }
            }
        } else {
            showWasImmediate = runtime.hasDrawn
            window.makeKeyAndOrderFront(nil)
            placeTrafficLights()
        }
    }

    static func autosaveName(name: String, application: CraftMacApplication) -> String? {
        #if DEBUG || CRAFT_TEST_DRIVER
        if application.testDirectory != nil { return nil }
        #endif
        return name == "main" ? "\(application.appName)NativeMain" : nil
    }

    /// The content size (below the title bar) the window will open at, known before it exists: the size
    /// asked for, or the frame AppKit saved for it last time. Its screen starts with it.
    static func contentSize(options: [String: Any], application: CraftMacApplication, name: String) -> CGSize {
        let transparent = (options["titlebarStyle"] as? String ?? application.titlebarStyle) == "transparent"
        let titlebar = NSWindow.frameRect(forContentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled]).height - 100
        let width = number(options["width"]) ?? 1120, height = number(options["height"]) ?? 740
        // `x y width height` of the frame, then the screen's.
        if let autosave = autosaveName(name: name, application: application),
           let saved = UserDefaults.standard.string(forKey: "NSWindow Frame \(autosave)")?.split(separator: " ").compactMap({ Double($0) }), saved.count >= 4 {
            return CGSize(width: saved[2], height: max(0, saved[3] - titlebar))
        }
        // A full-size content view runs under the title bar, which its layout rect leaves out.
        return CGSize(width: width, height: transparent ? max(0, height - titlebar) : height)
    }

    /// Tells the screen its new width (VIEWPORT, as a phone does on rotation): only when the width changed,
    /// since a live resize lays out every frame.
    func reportViewport() {
        let size = window.contentLayoutRect.size
        guard size.width > 0, abs(size.width - reportedViewportWidth) >= 0.5 else { return }
        reportedViewportWidth = size.width
        runtime.send("VIEWPORT", ["width": Double(size.width), "height": Double(size.height)])
    }

    /// AppKit lays the title bar out again on resize, full screen and appearance changes, so this runs after each.
    func placeTrafficLights() {
        guard let inset = trafficLights, let close = window.standardWindowButton(.closeButton), let titlebar = close.superview?.superview else { return }
        let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        let size = close.frame.size
        let height = size.height + inset.y * 2
        titlebar.frame = CGRect(x: titlebar.frame.minX, y: window.frame.height - height, width: titlebar.frame.width, height: height)
        // AppKit owns the spacing, which varies by macOS version. Move the
        // group by the same delta, even when layout runs again during resize.
        let dx = inset.x - close.frame.minX
        for type in buttons {
            guard let button = window.standardWindowButton(type) else { continue }
            button.setFrameOrigin(CGPoint(x: button.frame.minX + dx, y: (height - button.frame.height) / 2))
        }
    }
    /// Swaps the active native screen inside this window while preserving frame, title bar and chrome.
    func swapScreen(_ entry: CraftMacNavigationEntry) {
        guard let application else { return }
        let oldRuntime = runtime
        // Detach the outgoing runtime immediately so queued `held` work during an
        // initial-attach `NAVIGATE_REPLACE` cannot render into `nextRenderer` (#673).
        oldRuntime.detachScene()
        let layoutRect = window.contentLayoutRect
        let hasLayoutSize = layoutRect.size.width > 0 && layoutRect.size.height > 0
        let viewport = hasLayoutSize ? layoutRect.size : startedViewport
        let contentFrame = hasLayoutSize ? layoutRect : CGRect(origin: .zero, size: viewport)
        let nextRuntime = application.startScreen(
            route: entry.screen,
            options: ["params": entry.params, "routeURL": entry.path],
            viewport: viewport,
            colorScheme: CraftMacColor.isDark ? "dark" : "light"
        )
        let nextRenderer = CraftMacRenderer(runtime: nextRuntime)
        nextRenderer.window = window
        nextRenderer.root.autoresizingMask = [.width, .height]
        runtime = nextRuntime
        renderer = nextRenderer
        currentEntry = entry
        reportedViewportWidth = viewport.width
        if let macWindow = window as? CraftMacWindow { macWindow.runtime = nextRuntime }
        if isPanel, let material = window.contentView as? NSVisualEffectView {
            for sub in material.subviews { sub.removeFromSuperview() }
            nextRenderer.root.frame = material.bounds
            material.addSubview(nextRenderer.root)
        } else {
            nextRenderer.root.frame = contentFrame
            window.contentView = nextRenderer.root
        }
        nextRuntime.attach(self)
        if !shown {
            if nextRuntime.hasDrawn { show() } else { nextRuntime.whenDrawn { [weak self] in self?.show() } }
        }
        nextRuntime.send("SCREEN_FOCUS", ["focused": true])
        placeTrafficLights()
        oldRuntime.dispose()
    }

    func navigate(to entry: CraftMacNavigationEntry, replace: Bool) {
        if !replace, entry.path != currentEntry.path || entry.screen != currentEntry.screen {
            backStack.append(currentEntry)
            if backStack.count > 40 { backStack.removeFirst(backStack.count - 40) }
            forwardStack.removeAll()
        }
        swapScreen(entry)
    }

    func goBack() -> Bool {
        guard let previous = backStack.popLast() else { return false }
        forwardStack.append(currentEntry)
        swapScreen(previous)
        return true
    }

    func goForward() -> Bool {
        guard let next = forwardStack.popLast() else { return false }
        backStack.append(currentEntry)
        swapScreen(next)
        return true
    }

    func popToRoot() -> Bool {
        guard let root = backStack.first else { return false }
        backStack.removeAll()
        forwardStack.removeAll()
        swapScreen(root)
        return true
    }

    func windowDidResize(_ notification: Notification) { placeTrafficLights(); reportViewport() }
    func windowDidExitFullScreen(_ notification: Notification) { placeTrafficLights(); reportViewport() }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if !forceClose && (keepAlive || name == "main" || statusItem != nil) {
            popoverController.closeAll()
            CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
            sender.orderOut(nil)
            return false
        }
        return true
    }
    func forceCloseAndDispose() {
        forceClose = true
        window.close()
        tearDownScene()
    }
    private func tearDownScene() {
        guard !tornDown else { return }
        tornDown = true
        popoverController.closeAll()
        CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(self))
        runtime.dispose()
        if CraftMacApplication.shared.scenes[name] === self {
            CraftMacApplication.shared.scenes.removeValue(forKey: name)
        }
        // The app's other windows and __app runtime learn it is gone (its tabs closed with it), so none waits on it.
        for other in CraftMacApplication.shared.allRuntimes where other !== runtime { other.send("CRAFT_EVENT", ["event": "craftDesktopWindowClosed", "detail": ["name": name]]) }
        CraftMacApplication.shared.quitReady(scene: name)
    }
    func windowWillClose(_ notification: Notification) {
        tearDownScene()
    }
    private func updatePrimaryButtons() {
        for box in renderer.boxes.values where box.props["variant"] as? String == "primary" {
            box.updateButtonTint()
        }
    }
    func windowDidBecomeKey(_ notification: Notification) {
        updatePrimaryButtons()
        runtime.send("SCREEN_FOCUS", ["focused": true])
    }
    func windowDidResignKey(_ notification: Notification) {
        updatePrimaryButtons()
        runtime.send("SCREEN_FOCUS", ["focused": false])
        // Another app or window took the focus: a click outside the popover.
        statusItem?.outsideClick()
    }
}

final class CraftMacMenuTarget: NSObject {
    var chosen: String?
    @objc func choose(_ item: NSMenuItem) { chosen = item.representedObject as? String }
}

#if CRAFT_NOTIFICATIONS
extension CraftMacApplication: UNUserNotificationCenterDelegate {}
#endif

final class CraftMacApplication: NSObject, NSApplicationDelegate {
    static let shared = CraftMacApplication()
    var appName = "Craft"
    var bundle = ""
    /// Optional per-route bundle directory (`__runtime.js` + `<Route>.js`).
    var routesDirectory: URL?
    var sharedRuntimeScript: String?
    private var routeScripts: [String: String] = [:]
    private let routeScriptLock = NSLock()
    var initialRoute = "Main"
    var routes: [String: String] = [:]
    var localePrefixes: [String] = []
    var sessionTokenKey = "auth.token"
    var appScriptRoute: String?
    var appRuntime: CraftMacRuntime?
    var titlebarStyle = "standard"
    var trafficLights: [Any]?
    /// Apps that ship their own agent (Attic) hand out a session cookie at
    /// `/native/session` (`authorize`). An app that talks to a hosted API has
    /// no such endpoint and starts with `--no-session`.
    var requiresSession = true
    var mainWindowOptions: [String: Any] = [:]
    /// The Dock icon's menu (`craft-app.json` `dockMenu`): each item sends its action as a desktop command.
    var dockMenu: [[String: Any]] = []
    /// `menuBarOnly` in `craft-app.json` (`--menu-bar-only`): no Dock icon and no window at launch; the app
    /// lives in its status items, and opens windows when a screen asks.
    var menuBarOnly = false
    /// `statusItems`, `globalShortcuts`, and `prewarmWindows` in `craft-app.json`: registered at launch.
    var declaredStatusItems: [[String: Any]] = []
    var declaredShortcuts: [[String: Any]] = []
    var declaredPrewarmWindows: [[String: Any]] = []
    private var didScheduleDeclaredPrewarm = false
    static let preloadReadyGrace: TimeInterval = 2.0
    let hotKeys = CraftMacHotKeys()
    var statusItems: [String: CraftMacStatusItem] = [:]
    /// Links and files other apps opened with this one, waiting for a screen to take them (`takeOpenedURLs`).
    var openedURLs: [String] = []
    var network: CraftMacNetwork!
    var scenes: [String: CraftMacScene] = [:]
    var panels: [NSWindow] = []
    private var panelCloseObservers: [ObjectIdentifier: NSObjectProtocol] = [:]
    private var panelTasks: [ObjectIdentifier: URLSessionDataTask] = [:]
    var chosenFiles = Set<String>()
    private static let qrContext = CIContext(options: nil)
    #if DEBUG || CRAFT_TEST_DRIVER
    var testDirectory: URL?
    var testTimer: Timer?
    var processedActions = Set<String>()
    /// The last context menu a screen asked for, and the entry the next one answers, under the test driver.
    var testMenu: [[String: Any]] = []
    var testMenuChoice: String?
    #endif
    var appearanceObservation: NSKeyValueObservation?
    private var modifierMonitor: Any?
    private var lastModifierFlags: (command: Bool, shift: Bool, option: Bool, control: Bool) = (false, false, false, false)
    /// The main window's screen, started before AppKit launched, waiting for its window.
    var preparedMain: CraftMacRuntime?
    /// The appearance it started with, which AppKit could not be asked yet.
    var preparedColorScheme = ""
    var mainOptions: [String: Any] { mainWindowOptions.merging(["title": appName]) { _, new in new } }
    /// Launch finished, and why the agent issued no session, if it did not (shown once both are known).
    var launched = false
    var sessionFailure: String?
    /// A quit waiting for screens to finish (`craft.desktop.onQuit`), for at most `quitGrace` seconds.
    private var pendingQuit: (token: String, waiting: Set<String>, timeout: Timer)?
    static let quitGrace: TimeInterval = 3
    /// `updates` in `craft-app.json`: the app's update feed. Read only by a host built with the updater.
    var updates: Any?
    #if CRAFT_UPDATER
    private(set) var updater: CraftMacUpdater?
    #endif
    /// The version this bundle says it is.
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var allRuntimes: [CraftMacRuntime] {
        scenes.values.map(\.runtime) + [preparedMain, appRuntime].compactMap { $0 }
    }
    /// Makes the updater before any screen starts, so a screen's first `craft.updater.status()` is already true.
    func prepareUpdater() {
        #if CRAFT_UPDATER
        #if DEBUG || CRAFT_TEST_DRIVER
        let allowAdHoc = testDirectory != nil
        #else
        let allowAdHoc = false
        #endif
        let updater = CraftMacUpdater(config: updates, currentVersion: Self.version, allowAdHoc: allowAdHoc)
        updater.onChange = { [weak self] status in
            guard let self else { return }
            // Every window, the main screen while it waits for its window, and the background __app runtime.
            for runtime in self.allRuntimes { runtime.updaterChanged(status) }
        }
        self.updater = updater
        #endif
    }
    /// `UpdateStatus`, from any thread. A host built without the updater (a Mac App Store build)
    /// answers that it cannot update itself, and never asks a feed.
    func updaterStatus() -> [String: Any] {
        #if CRAFT_UPDATER
        if let updater { return updater.status() }
        #endif
        return ["currentVersion": Self.version, "state": "unavailable", "selfUpdating": false, "reason": "This build of the app does not update itself."]
    }
    /// `craft.updater` and the `Updater` capability: `status`, `check`, `install` answer an
    /// `UpdateStatus`; `relaunch` answers nothing and quits, or says why it cannot.
    func updater(_ method: String, reply: @escaping (Any, String?) -> Void) {
        switch method {
        case "status": reply(updaterStatus(), nil)
        case "check", "install":
            #if CRAFT_UPDATER
            if let updater {
                if method == "check" { updater.check { reply($0, nil) } } else { updater.install { reply($0, nil) } }
                return
            }
            #endif
            reply(updaterStatus(), nil)
        case "relaunch":
            #if CRAFT_UPDATER
            if let updater {
                if let failure = updater.relaunch() { reply(NSNull(), failure); return }
                reply(NSNull(), nil)
                // From the run loop rather than a main-queue block (see applicationShouldTerminate).
                NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
                return
            }
            #endif
            reply(NSNull(), "No update is installed.")
        default: reply(NSNull(), "Unsupported updater operation: \(method)")
        }
    }

    private let appearanceKey = "CraftAppAppearance"
    private var preferredAppearance: String {
        switch UserDefaults.standard.string(forKey: appearanceKey) {
        case "dark": return "dark"
        case "light": return "light"
        default: return "system"
        }
    }

    /// The appearance to prepare the first screen in. NSApp does not exist yet, so the one the app was
    /// left in, else the system's setting, stands in for AppKit's; launching checks it against AppKit's.
    /// The system's alone drew an app kept light on a dark Mac twice: dark, then all of it again.
    private var launchColorScheme: String {
        guard preferredAppearance == "system" else { return preferredAppearance }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" ? "dark" : "light"
    }

    private func applyAppAppearance(_ preference: String) {
        switch preference {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: NSApp.appearance = nil
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        CraftTrace.mark("will finish launching")
        if preferredAppearance != "system" { applyAppAppearance(preferredAppearance) }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        CraftTrace.mark("did finish launching")
        CraftTrace.span("menus installed") { installMenus() }
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.appearanceChanged() }
        }
        modifierMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.emitModifiers(event.modifierFlags)
            return event
        }
        hotKeys.onPress = { [weak self] id in self?.broadcastEvent("craftGlobalShortcut", ["id": id, "accelerator": self?.hotKeys.accelerator(of: id) ?? ""]) }
        hotKeys.registerDeclared(declaredShortcuts)
        for raw in declaredStatusItems { _ = try? makeStatusItem(raw) }
        if let route = appScriptRoute, appRuntime == nil {
            appRuntime = startScreen(route: route, options: ["routeURL": "/"], viewport: .zero, colorScheme: CraftMacColor.isDark ? "dark" : "light", headless: true)
        }
        if !menuBarOnly {
            NSApp.activate(ignoringOtherApps: true)
            open(name: "main", route: initialRoute, options: mainOptions)
        }
        scheduleDeclaredPrewarm()
        if preparedColorScheme != (CraftMacColor.isDark ? "dark" : "light") { appearanceChanged() }
        #if DEBUG || CRAFT_TEST_DRIVER
        startTestDriver()
        #endif
        launched = true
        #if CRAFT_UPDATER
        updater?.start()
        #endif
        if let failure = sessionFailure { sessionFailed(failure) }
    }
    /// Asks the agent for the session cookie (`CraftMacNetwork.authorize`) as the app starts, before
    /// AppKit has launched; the screen's requests wait for it. Without one the app says so and quits.
    func authorize() {
        network.authorize { failure in
            DispatchQueue.main.async {
                CraftTrace.mark("native session answered")
                guard let failure else { return }
                self.sessionFailure = failure
                if self.launched { self.sessionFailed(failure) }
            }
        }
    }
    private func sessionFailed(_ message: String) {
        #if DEBUG || CRAFT_TEST_DRIVER
        if testDirectory != nil { return }
        #endif
        let alert = NSAlert(); alert.messageText = "Could not connect to the app"; alert.informativeText = message; alert.runModal(); NSApp.terminate(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Opened again from Finder: a menu-bar app shows its first popover, else its main window.
        if menuBarOnly, let item = statusItems.values.sorted(by: { $0.id < $1.id }).first(where: { $0.popover != nil }) { item.show(); return false }
        if let main = scenes["main"] { main.window.makeKeyAndOrderFront(nil) } else if menuBarOnly { NSApp.activate(ignoringOtherApps: true); open(name: "main", route: initialRoute, options: mainOptions) }
        return true
    }
    /// Links from other apps (this app as the default browser) and files dropped on the Dock icon.
    /// A screen hears `craftDesktopOpenURL`; ones that arrive before any screen listens wait for `takeOpenedURLs`.
    func application(_ application: NSApplication, open urls: [URL]) {
        let list = urls.map(\.absoluteString)
        openedURLs.append(contentsOf: list)
        for runtime in allRuntimes { runtime.send("CRAFT_EVENT", ["event": "craftDesktopOpenURL", "detail": ["urls": list]]) }
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard !dockMenu.isEmpty else { return nil }
        let menu = NSMenu()
        for raw in dockMenu {
            let item = NSMenuItem(title: raw["title"] as? String ?? "", action: #selector(command(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = raw["action"] as? String
            menu.addItem(item)
        }
        return menu
    }
    /// Is this app the one that opens web links?
    var isDefaultBrowser: Bool {
        guard let probe = URL(string: "https://example.com"), let handler = NSWorkspace.shared.urlForApplication(toOpen: probe) else { return false }
        return handler.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }
    private func emitModifiers(_ flags: NSEvent.ModifierFlags) {
        let next = (
            command: flags.contains(.command),
            shift: flags.contains(.shift),
            option: flags.contains(.option),
            control: flags.contains(.control)
        )
        guard next != lastModifierFlags else { return }
        lastModifierFlags = next
        broadcastEvent("craftModifierKeys", [
            "command": next.command,
            "shift": next.shift,
            "option": next.option,
            "control": next.control,
        ])
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        emitModifiers(NSEvent.modifierFlags)
    }
    func applicationDidResignActive(_ notification: Notification) {
        emitModifiers([])
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = modifierMonitor { NSEvent.removeMonitor(monitor); modifierMonitor = nil }
        hotKeys.unregisterAll()
        for task in panelTasks.values {
            task.cancel()
            network?.cleanupRedirectState(for: task.taskIdentifier)
        }
        panelTasks.removeAll()
        panelCloseObservers.values.forEach(NotificationCenter.default.removeObserver)
        panelCloseObservers.removeAll()
        preparedMain?.dispose()
        preparedMain = nil
        appRuntime?.dispose()
        appRuntime = nil
        let activeScenes = Array(scenes.values)
        scenes.removeAll()
        activeScenes.forEach { $0.runtime.dispose() }
        #if CRAFT_UPDATER
        updater?.stop()
        #endif
        #if DEBUG || CRAFT_TEST_DRIVER
        testTimer?.invalidate()
        #endif
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    /// Screens holding the quit hear `craftDesktopQuit` and answer `quitReady` once their work is saved.
    /// The main queue keeps running while AppKit waits, so their timers and requests still complete,
    /// unless `terminate` was called from inside a main-queue block: GCD runs no other main-queue
    /// block until that one returns. So the host never calls it from one, and the timeout is a run
    /// loop timer, which fires either way. A second quit while waiting quits at once.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let holding = scenes.values.filter(\.holdsQuit)
        guard !holding.isEmpty, pendingQuit == nil else { return .terminateNow }
        let token = UUID().uuidString
        let timeout = Timer(timeInterval: Self.quitGrace, repeats: false) { [weak self] _ in self?.finishQuit(token) }
        RunLoop.main.add(timeout, forMode: .common)
        pendingQuit = (token, Set(holding.map(\.name)), timeout)
        for scene in holding { scene.runtime.send("CRAFT_EVENT", ["event": "craftDesktopQuit", "detail": ["token": token]]) }
        return .terminateLater
    }
    /// A screen finished its quit work, or went away. `token` nil matches the quit in progress.
    func quitReady(scene: String, token: String? = nil) {
        guard var pending = pendingQuit, token == nil || token == pending.token else { return }
        pending.waiting.remove(scene)
        pendingQuit = pending
        if pending.waiting.isEmpty { finishQuit(pending.token) }
    }
    private func finishQuit(_ token: String) {
        guard let pending = pendingQuit, pending.token == token else { return }
        pending.timeout.invalidate()
        pendingQuit = nil
        NSApp.reply(toApplicationShouldTerminate: true)
    }
    private func explicitWindowRoute(_ options: [String: Any]) -> String? {
        if let route = options["route"] as? String, !route.isEmpty {
            return matchRoute(route)?.screen ?? route
        }
        if let url = options["url"] as? String, !url.isEmpty {
            return matchRoute(url)?.screen ?? url
        }
        return nil
    }
    private func resolveWindowName(_ options: [String: Any], fallbackRoute: String) -> String {
        if let name = options["name"] as? String, !name.isEmpty { return name }
        if let route = options["route"] as? String, !route.isEmpty { return route }
        if !fallbackRoute.isEmpty { return fallbackRoute }
        return "window"
    }
    private func scheduleDeclaredPrewarm() {
        guard !didScheduleDeclaredPrewarm, !declaredPrewarmWindows.isEmpty else { return }
        didScheduleDeclaredPrewarm = true
        let start: () -> Void = { [weak self] in
            guard let self else { return }
            for raw in self.declaredPrewarmWindows {
                let route = self.explicitWindowRoute(raw) ?? self.initialRoute
                let name = self.resolveWindowName(raw, fallbackRoute: route)
                guard name != "main" else { continue }
                self.preloadWindow(name: name, route: route, options: raw, reply: nil)
            }
        }
        if !menuBarOnly, let main = scenes["main"] {
            var started = false
            let kick: () -> Void = {
                guard !started else { return }
                started = true
                DispatchQueue.main.async(execute: start)
            }
            main.runtime.whenDrawn(kick)
            DispatchQueue.main.asyncAfter(deadline: .now() + CraftMacScene.firstTreeGrace, execute: kick)
        } else {
            DispatchQueue.main.async(execute: start)
        }
    }
    func preloadWindow(name: String, route: String, options: [String: Any], reply: (([String: Any]) -> Void)?) {
        let scene: CraftMacScene
        let alreadyWarm: Bool
        if let existing = scenes[name] {
            scene = existing
            alreadyWarm = true
            if !existing.window.isVisible, !route.isEmpty, route != existing.currentEntry.screen {
                let params = options["params"] as? [String: Any] ?? [:]
                let path = options["routeURL"] as? String ?? route
                existing.swapScreen(CraftMacNavigationEntry(screen: route, params: params, path: path))
            }
        } else {
            alreadyWarm = false
            let prepared = name == "main" ? preparedMain : nil
            if prepared != nil { preparedMain = nil }
            scene = CraftMacScene(name: name, route: route, options: options, application: self, runtime: prepared, hidden: true)
            scenes[name] = scene
        }
        guard let reply else { return }
        var finished = false
        let settle: () -> Void = { [weak scene] in
            guard !finished else { return }
            finished = true
            reply([
                "name": name,
                "prewarmed": true,
                "alreadyWarm": alreadyWarm,
                "hasDrawn": scene?.runtime.hasDrawn ?? false,
            ])
        }
        if scene.runtime.hasDrawn {
            settle()
        } else {
            scene.runtime.whenDrawn(settle)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.preloadReadyGrace, execute: settle)
        }
    }
    func open(name: String, route: String?, options: [String: Any]) {
        let resolvedRoute = route ?? initialRoute
        if options["preload"] as? Bool == true || options["hidden"] as? Bool == true {
            if scenes[name] == nil {
                preloadWindow(name: name, route: resolvedRoute, options: options, reply: nil)
            }
            return
        }
        if let scene = scenes[name] {
            scene.present(route: route, options: options)
            return
        }
        let prepared = name == "main" ? preparedMain : nil
        if prepared != nil { preparedMain = nil }
        scenes[name] = CraftMacScene(name: name, route: resolvedRoute, options: options, application: self, runtime: prepared)
    }
    /// Scripts to evaluate for `route`: `[__runtime.js, <route>.js]` when built with per-route bundles,
    /// falling back to the single-file `bundle`.
    func scriptsForRoute(_ route: String) -> [String] {
        if let dir = routesDirectory {
            routeScriptLock.lock()
            let runtime = sharedRuntimeScript
            var routeCode = routeScripts[route]
            routeScriptLock.unlock()
            if routeCode == nil {
                let candidate = dir.appendingPathComponent("\(route).js")
                if let loaded = try? String(contentsOf: candidate, encoding: .utf8) {
                    routeScriptLock.lock()
                    routeScripts[route] = loaded
                    routeScriptLock.unlock()
                    routeCode = loaded
                }
            }
            if let routeCode {
                return runtime.map { [$0, routeCode] } ?? [routeCode]
            }
        }
        return [bundle]
    }

    /// A screen's thread and context, its bundle evaluated as soon as the thread can.
    func startScreen(route: String, options: [String: Any], viewport: CGSize, colorScheme: String, headless: Bool = false) -> CraftMacRuntime {
        let runtime = CraftMacRuntime(route: route, params: options["params"] as? [String: Any] ?? [:], routeURL: options["routeURL"] as? String, network: network, colorScheme: colorScheme, headless: headless, sessionTokenKey: sessionTokenKey)
        runtime.load(scripts: scriptsForRoute(route), viewport: viewport)
        return runtime
    }

    /// Resolves a URL path (`/places/foo?bar=1`), custom scheme (`tipami://places/foo`), or bare screen name against `routes` in `craft-app.json`.
    func matchRoute(_ rawPath: String) -> CraftMacNavigationEntry? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let components = URLComponents(string: trimmed)
        let pathPart: String
        if let scheme = components?.scheme?.lowercased(), !scheme.isEmpty {
            if scheme == "http" || scheme == "https" {
                pathPart = components?.path.isEmpty == false ? components!.path : "/"
            } else {
                let host = components?.host ?? ""
                let rest = components?.path ?? ""
                pathPart = host.isEmpty ? (rest.isEmpty ? "/" : rest) : "/\(host)\(rest == "/" ? "" : rest)"
            }
        } else {
            pathPart = components?.path.isEmpty == false ? components!.path : trimmed.split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"
        }
        var params: [String: Any] = [:]
        for item in components?.queryItems ?? [] {
            params[item.name] = item.value ?? ""
        }
        let normalizedPath = pathPart.count > 1 && pathPart.hasSuffix("/") ? String(pathPart.dropLast()) : pathPart
        var matchPath = normalizedPath
        if !localePrefixes.isEmpty, matchPath.hasPrefix("/") {
            let leading = matchPath.split(separator: "/").map(String.init)
            if let first = leading.first, localePrefixes.contains(first.lowercased()) {
                if params["locale"] == nil { params["locale"] = first }
                let rest = leading.dropFirst()
                matchPath = rest.isEmpty ? "/" : "/" + rest.joined(separator: "/")
            }
        }
        // 1. Direct static route match
        if let exact = routes[matchPath] {
            return CraftMacNavigationEntry(screen: exact, params: params, path: trimmed)
        }
        // 2. Dynamic `:param` route pattern match
        let segments = matchPath.split(separator: "/").map(String.init)
        for (pattern, screen) in routes.sorted(by: { $0.key.count > $1.key.count }) {
            let patternSegments = pattern.split(separator: "/").map(String.init)
            guard patternSegments.count == segments.count else { continue }
            var matched = true
            var extracted: [String: Any] = params
            for (pat, seg) in zip(patternSegments, segments) {
                if pat.hasPrefix(":") {
                    let key = String(pat.dropFirst())
                    extracted[key] = seg.removingPercentEncoding ?? seg
                } else if pat != seg {
                    matched = false
                    break
                }
            }
            if matched {
                return CraftMacNavigationEntry(screen: screen, params: extracted, path: trimmed)
            }
        }
        // 3. Bare screen name match (e.g. "Discover" or "Settings")
        if !trimmed.hasPrefix("/"), !trimmed.contains("/") {
            return CraftMacNavigationEntry(screen: trimmed, params: params, path: trimmed)
        }
        return nil
    }

    /// Handles top-level STX navigation protocol messages (`NAVIGATE_OPEN`, `NAVIGATE`, `NAVIGATE_BACK`, `NAVIGATION_SET_OPTIONS`, ...).
    func handleNavigationMessage(_ type: String, payload: [String: Any], scene: CraftMacScene?) {
        let target = scene ?? scenes["main"]
        switch type {
        case "NAVIGATE_OPEN":
            guard let rawPath = payload["path"] as? String, let entry = matchRoute(rawPath) else { return }
            target?.navigate(to: entry, replace: false)
        case "NAVIGATE", "NAVIGATE_REPLACE":
            guard let screen = payload["screen"] as? String, !screen.isEmpty else { return }
            let params = payload["params"] as? [String: Any] ?? [:]
            let entry = CraftMacNavigationEntry(screen: screen, params: params, path: screen)
            target?.navigate(to: entry, replace: type == "NAVIGATE_REPLACE")
        case "NAVIGATE_BACK":
            _ = target?.goBack()
        case "NAVIGATE_POP_TO_ROOT":
            _ = target?.popToRoot()
        case "NAVIGATION_SET_OPTIONS":
            if let title = payload["title"] as? String, !title.isEmpty {
                target?.window.title = title
            }
        default: break
        }
    }

    func navigate(_ method: String, args: [Any], scene: CraftMacScene?, answer: @escaping (Any) -> Void, fail: @escaping (String, String) -> Void) {
        let target = scene ?? scenes["main"]
        switch method {
        case "open", "push", "replace":
            let rawPath: String
            if let s = args.first as? String { rawPath = s }
            else if let dict = args.first as? [String: Any], let p = dict["path"] as? String ?? dict["route"] as? String { rawPath = p }
            else { fail("INVALID_ARGUMENT", "Navigation.\(method) requires a route path"); return }
            guard let entry = matchRoute(rawPath) else {
                fail("ROUTE_NOT_FOUND", "No macOS route matches \(rawPath)")
                return
            }
            target?.navigate(to: entry, replace: method == "replace")
            answer(entry.path)
        case "pop", "goBack":
            answer(target?.goBack() ?? false)
        case "goForward":
            answer(target?.goForward() ?? false)
        case "popToRoot":
            answer(target?.popToRoot() ?? false)
        case "canGoBack":
            answer(!(target?.backStack.isEmpty ?? true))
        case "setOptions":
            if let opts = args.first as? [String: Any], let title = opts["title"] as? String, !title.isEmpty {
                target?.window.title = title
            }
            answer(true)
        case "setChrome", "setTabBar", "updateTabItem", "proceed":
            answer(true)
        default:
            fail("UNSUPPORTED_METHOD", "Unsupported Navigation method: \(method)")
        }
    }
    /// Starts the main window's screen before AppKit launches: connecting to the window server and
    /// launching take a few hundred milliseconds, most of them waiting, and the screen evaluates its
    /// bundle, mounts and sends its first requests meanwhile. Its tree is drawn when the window opens.
    func prepareMainScreen() {
        preparedColorScheme = launchColorScheme
        preparedMain = startScreen(route: initialRoute, options: mainOptions, viewport: CraftMacScene.contentSize(options: mainOptions, application: self, name: "main"), colorScheme: preparedColorScheme)
    }
    /// A menu command goes to the window it was chosen in (the key window), else the main one: with
    /// two windows of the same screen open, cmd-T opens one tab, not one in each.
    @objc func navigateBack(_ sender: Any?) {
        let target = scenes.values.first { $0.window === NSApp.keyWindow } ?? scenes["main"]
        _ = target?.goBack()
    }
    @objc func navigateForward(_ sender: Any?) {
        let target = scenes.values.first { $0.window === NSApp.keyWindow } ?? scenes["main"]
        _ = target?.goForward()
    }
    @objc func command(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        let target = scenes.values.first { $0.window === NSApp.keyWindow } ?? scenes["main"]
        guard let target else { broadcast(id); return }
        target.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
        if let appRuntime, appRuntime !== target.runtime {
            appRuntime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
        }
    }
    func broadcast(_ id: String) { broadcastEvent("craftDesktopCommand", ["id": id]) }
    func appearanceChanged() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let scheme = CraftMacColor.isDark ? "dark" : "light"
        for scene in scenes.values {
            // AppKit lays the title bar out again for the new appearance, after this returns.
            scene.placeTrafficLights()
            DispatchQueue.main.async { [weak scene] in scene?.placeTrafficLights() }
            scene.runtime.announce(colorScheme: scheme)
            scene.window.effectiveAppearance.performAsCurrentDrawingAppearance {
                for box in scene.renderer.boxes.values {
                    box.layer?.backgroundColor = box.fillColor.cgColor
                    box.layer?.borderColor = CraftMacColor.parse(box.style["borderColor"], fallback: .separatorColor).cgColor
                }
            }
        }
        appRuntime?.announce(colorScheme: scheme)
        broadcast("appearance")
    }

    #if CRAFT_UPDATER
    @objc func checkForUpdates(_ sender: Any?) {
        updater?.check { _ in }
        broadcastEvent("craftDesktopCommand", ["id": "checkForUpdates"])
    }
    #endif

    private func installMenus() {
        let bar = NSMenu()
        let app = NSMenu(title: appName)
        app.addItem(withTitle: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        #if CRAFT_UPDATER
        let checkUpdates = app.addItem(withTitle: "Check for Updates...", action: #selector(checkForUpdates(_:)), keyEquivalent: "")
        checkUpdates.target = self
        #endif
        app.addItem(.separator())
        let settings = app.addItem(withTitle: "Settings…", action: #selector(command(_:)), keyEquivalent: ","); settings.target = self; settings.representedObject = "settings"
        app.addItem(.separator())
        app.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        addMenu(app, to: bar)
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        addMenu(edit, to: bar)
        // The standard sidebar item (Control-Command-S): enabled where a SplitView has a collapsible sidebar.
        let view = NSMenu(title: "View")
        let sidebar = view.addItem(withTitle: "Hide Sidebar", action: #selector(CraftMacSplit.toggleSidebar(_:)), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.control, .command]
        let inspector = view.addItem(withTitle: "Hide Inspector", action: #selector(CraftMacSplit.toggleInspector(_:)), keyEquivalent: "i")
        inspector.keyEquivalentModifierMask = [.control, .command]
        view.addItem(.separator())
        let back = view.addItem(withTitle: "Back", action: #selector(navigateBack(_:)), keyEquivalent: "[")
        back.target = self
        let forward = view.addItem(withTitle: "Forward", action: #selector(navigateForward(_:)), keyEquivalent: "]")
        forward.target = self
        addMenu(view, to: bar)
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        addMenu(window, to: bar)
        NSApp.mainMenu = bar; NSApp.windowsMenu = window
    }
    private func addMenu(_ menu: NSMenu, to bar: NSMenu) { let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: ""); item.submenu = menu; bar.addItem(item) }
    /// Keys a shortcut names rather than types (`ctrl+tab`, `cmd+alt+right`), as AppKit's key equivalents spell them.
    static let namedKeys: [String: String] = {
        var keys = ["up": "\u{F700}", "down": "\u{F701}", "left": "\u{F702}", "right": "\u{F703}",
            "tab": "\t", "return": "\r", "enter": "\r", "escape": "\u{1B}", "esc": "\u{1B}", "space": " ",
            "backspace": "\u{08}", "delete": "\u{08}", "forwarddelete": "\u{F728}",
            "home": "\u{F729}", "end": "\u{F72B}", "pageup": "\u{F72C}", "pagedown": "\u{F72D}", "plus": "+", "minus": "-"]
        for number in 1...12 { keys["f\(number)"] = String(UnicodeScalar(0xF703 + number)!) }
        return keys
    }()
    func menuItem(_ raw: [String: Any], target: AnyObject, action: Selector) -> NSMenuItem {
        // `separator: true` and `disabled: true`, or the web-view tray's `type: 'separator'` and `enabled: false`.
        if raw["separator"] as? Bool == true || raw["type"] as? String == "separator" { return .separator() }
        let parts = (raw["shortcut"] as? String ?? "").lowercased().split(separator: "+").map(String.init)
        let key = Self.namedKeys[parts.last ?? ""] ?? parts.last ?? ""
        let item = NSMenuItem(title: raw["label"] as? String ?? raw["title"] as? String ?? "", action: action, keyEquivalent: key)
        item.target = target; item.representedObject = raw["id"]
        item.keyEquivalentModifierMask = []
        if parts.contains("cmd") { item.keyEquivalentModifierMask.insert(.command) }
        if parts.contains("ctrl") { item.keyEquivalentModifierMask.insert(.control) }
        if parts.contains("shift") { item.keyEquivalentModifierMask.insert(.shift) }
        if parts.contains("alt") { item.keyEquivalentModifierMask.insert(.option) }
        item.isEnabled = raw["disabled"] as? Bool != true && raw["enabled"] as? Bool != false
        item.state = raw["checked"] as? Bool == true ? .on : .off
        if let symbol = raw["icon"] as? String { item.image = CraftMacSymbols.image(symbol) }
        return item
    }
    /// A CRAFT_EVENT for every screen, the main one while it waits for its window, and any background __app runtime.
    func broadcastEvent(_ event: String, _ detail: [String: Any]) {
        for runtime in allRuntimes { runtime.send("CRAFT_EVENT", ["event": event, "detail": detail]) }
    }
    func statusItemEvent(_ id: String, _ type: String) { broadcastEvent("craftStatusItem", ["id": id, "type": type]) }

    /// `craft.desktop.shortcuts`: `register`, `unregister`, `unregisterAll`, `isRegistered`, `list`.
    func shortcuts(_ method: String, args: [Any], answer: @escaping (Any) -> Void, fail: @escaping (String, String) -> Void) {
        let options = args.first as? [String: Any] ?? [:]
        switch method {
        case "register":
            let id = options["id"] as? String ?? "", accelerator = options["accelerator"] as? String ?? ""
            do { try hotKeys.register(id: id, accelerator: accelerator); answer(["id": id, "accelerator": accelerator]) }
            catch let failure as CraftMacHotKeys.Failure { fail(failure.code, failure.message) }
            catch { fail("SHORTCUT_FAILED", error.localizedDescription) }
        case "unregister": answer(hotKeys.unregister(args.first as? String ?? ""))
        case "unregisterAll": hotKeys.unregisterAll(); answer(true)
        case "isRegistered": answer(hotKeys.isRegistered(args.first as? String ?? ""))
        case "list": answer(hotKeys.list)
        default: fail("CAPABILITY_DISABLED", "Unsupported shortcuts operation: \(method)")
        }
    }

    @discardableResult func makeStatusItem(_ options: [String: Any]) throws -> CraftMacStatusItem {
        guard let id = options["id"] as? String, !id.isEmpty else { throw CraftMacHotKeys.Failure(code: "INVALID_ARGUMENT", message: "A status item needs an id.") }
        let item = statusItems[id] ?? CraftMacStatusItem(id: id)
        statusItems[id] = item
        item.configure(options, replace: true)
        return item
    }
    /// `craft.desktop.statusItem`: `create` (again with the same id replaces it), `update`, `remove`,
    /// `show` and `hide` (the popover), `setPinned`, `list`.
    func statusItem(_ method: String, args: [Any], answer: @escaping (Any) -> Void, fail: @escaping (String, String) -> Void) {
        let options = args.first as? [String: Any] ?? [:]
        let id = options["id"] as? String ?? args.first as? String ?? ""
        if method == "create" {
            do { answer(try makeStatusItem(options).snapshot) }
            catch let failure as CraftMacHotKeys.Failure { fail(failure.code, failure.message) }
            catch { fail("STATUS_ITEM_FAILED", error.localizedDescription) }
            return
        }
        if method == "list" { answer(statusItems.values.sorted { $0.id < $1.id }.map(\.snapshot)); return }
        guard let item = statusItems[id] else { fail("NOT_FOUND", "No status item \"\(id)\"."); return }
        switch method {
        case "update": item.configure(options, replace: false); answer(item.snapshot)
        case "remove": item.remove(); statusItems.removeValue(forKey: id); answer(true)
        case "show":
            guard item.popover != nil else { fail("INVALID_ARGUMENT", "Status item \"\(id)\" has no popover."); return }
            item.show(); answer(true)
        case "hide": item.hide(); answer(true)
        case "setPinned":
            let pinned = args.count > 1 ? args[1] as? Bool : options["pinned"] as? Bool
            item.setPinned(pinned ?? true); answer(item.pinned)
        default: fail("CAPABILITY_DISABLED", "Unsupported status item operation: \(method)")
        }
    }

    private var keepAwakeActivity: NSObjectProtocol?
    private var wallboardStatusItem: NSStatusItem?
    private var bonjourBrowser: CraftMacBonjourBrowser?

    func perform(_ method: String, args: [Any], scene: CraftMacScene?, sender: CraftMacRuntime? = nil, reply: @escaping (Any) -> Void) {
        let options = args.first as? [String: Any] ?? [:]
        switch method {
        case "openWindow":
            let requestedRoute = explicitWindowRoute(options)
            let name = resolveWindowName(options, fallbackRoute: requestedRoute ?? initialRoute)
            open(name: name, route: requestedRoute, options: options); reply(["name": name])
        case "preloadWindow", "prewarmWindow", "preload":
            let route = explicitWindowRoute(options) ?? initialRoute
            let name = resolveWindowName(options, fallbackRoute: route)
            preloadWindow(name: name, route: route, options: options) { result in reply(result) }
        case "preloadScreen":
            let rawRoute = (args.first as? String) ?? (options["route"] as? String) ?? ""
            guard !rawRoute.isEmpty else { reply(false); return }
            let matched = matchRoute(rawRoute)
            let route = matched?.screen ?? rawRoute
            let name = (options["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? route.lowercased()
            var prewarmOptions = options
            prewarmOptions["name"] = name
            prewarmOptions["route"] = route
            if let matched, !matched.params.isEmpty, prewarmOptions["params"] == nil {
                prewarmOptions["params"] = matched.params
            }
            preloadWindow(name: name, route: route, options: prewarmOptions) { result in
                reply((result["hasDrawn"] as? Bool) ?? true)
            }
        case "closeWindow":
            let targetName = options["name"] as? String
            let target = targetName.flatMap { scenes[$0] } ?? scene
            let dispose = (options["force"] as? Bool == true) || (options["dispose"] as? Bool == true)
            if dispose, let target {
                target.forceCloseAndDispose()
            } else {
                target?.window.performClose(nil)
            }
            reply(NSNull())
        case "focus":
            if let identifier = args.first as? String,
               let box = scene?.renderer.boxes.values.first(where: { ($0.props["testID"] as? String ?? $0.props["testId"] as? String ?? $0.id) == identifier }),
               let target = (box.control as? NSScrollView)?.documentView ?? box.control {
                let focused = scene?.window.makeFirstResponder(target) ?? false
                reply(focused)
            } else {
                reply(false)
            }
        case "setMenus":
            for raw in args.first as? [[String: Any]] ?? [] {
                guard let title = raw["label"] as? String, ![appName, "Edit", "Window"].contains(title), let bar = NSApp.mainMenu else { continue }
                if let old = bar.items.first(where: { $0.title == title }) { bar.removeItem(old) }
                let menu = NSMenu(title: title); menu.autoenablesItems = false
                for item in raw["items"] as? [[String: Any]] ?? [] { menu.addItem(menuItem(item, target: self, action: #selector(command(_:)))) }
                let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: ""); item.submenu = menu
                // A File menu is the first after the app menu; the others sit
                // between Edit and Window, where a Mac app's own menus belong.
                let index = title == "File" ? 1 : (bar.items.firstIndex(where: { $0.title == "Window" }) ?? bar.items.count)
                bar.insertItem(item, at: min(index, bar.items.count))
            }; reply(true)
        case "contextMenu":
            #if DEBUG || CRAFT_TEST_DRIVER
            // Under the test driver no menu pops up (it would wait for a click): the items are recorded
            // and the entry a `menu` action chose comes back.
            if testDirectory != nil { testMenu = args.first as? [[String: Any]] ?? []; reply(testMenuChoice ?? NSNull()); testMenuChoice = nil; return }
            #endif
            let target = CraftMacMenuTarget(), menu = NSMenu(); menu.autoenablesItems = false
            for item in args.first as? [[String: Any]] ?? [] { menu.addItem(menuItem(item, target: target, action: #selector(CraftMacMenuTarget.choose(_:)))) }
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil); reply(target.chosen ?? NSNull())
        case "pickFiles":
            let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.allowsMultipleSelection = true
            guard panel.runModal() == .OK else { reply([]); return }
            let files: [[String: String]] = panel.urls.map { url in
                chosenFiles.insert(url.path)
                return ["path": url.path, "name": url.lastPathComponent, "type": UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"]
            }; reply(files)
        case "uploadFiles":
            upload(args.first as? [[String: String]] ?? [], endpoint: args.count > 1 ? args[1] as? String ?? "" : "", reply: reply)
        case "preview": preview(options, scene: scene); reply(true)
        case "exportFile": export(options, reply: reply)
        case "qrCode":
            let text = args.first as? String ?? ""
            let filter = CIFilter(name: "CIQRCodeGenerator")!; filter.setValue(Data(text.utf8), forKey: "inputMessage"); filter.setValue("M", forKey: "inputCorrectionLevel")
            guard let image = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)), let cg = Self.qrContext.createCGImage(image, from: image.extent), let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { reply(NSNull()); return }
            reply("data:image/png;base64," + data.base64EncodedString())
        case "post":
            // A message for the app's other windows and background __app runtime.
            let message = args.first ?? NSNull()
            let origin = sender ?? scene?.runtime
            let from = scene?.name ?? (origin === appRuntime ? "__app" : "")
            for other in allRuntimes where other !== origin {
                other.send("CRAFT_EVENT", ["event": "craftDesktopMessage", "detail": ["from": from, "message": message]])
            }
            reply(true)
        case "quit":
            reply(true)
            NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
        case "getAppearance": reply(preferredAppearance)
        case "setAppearance":
            guard let value = args.first as? String, ["system", "light", "dark"].contains(value) else { reply(NSNull()); return }
            if value == "system" { UserDefaults.standard.removeObject(forKey: appearanceKey) }
            else { UserDefaults.standard.set(value, forKey: appearanceKey) }
            applyAppAppearance(value)
            reply(preferredAppearance)
        case "getLaunchAtLogin":
            reply(launchAtLoginState())
        case "setLaunchAtLogin":
            let enabled = args.first as? Bool ?? (options["enabled"] as? Bool ?? false)
            reply(setLaunchAtLogin(enabled))
        case "takeOpenedURLs": reply(openedURLs); openedURLs.removeAll()
        case "isDefaultBrowser": reply(isDefaultBrowser)
        case "setDefaultBrowser":
            // macOS asks the person to confirm; the answer is whether this app opens links afterwards.
            let app = Bundle.main.bundleURL
            NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "http") { _ in
                NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: "https") { _ in
                    DispatchQueue.main.async { reply(self.isDefaultBrowser) }
                }
            }
        case "setBadge": let count = (args.first as? NSNumber)?.intValue ?? 0; NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil; reply(true)
        case "setTitle":
            let title = (args.first as? String) ?? (options["title"] as? String) ?? ""
            scene?.window.title = title
            reply(true)
        case "setToolbar":
            let style = options["toolbarStyle"] as? String ?? options["style"] as? String
            let config: [String: Any]? = (options["toolbar"] as? [String: Any]) ?? (options["items"] != nil ? options : nil)
            scene?.applyToolbar(style: style, config: config)
            reply(true)
        case "setToolbarSelectedItem":
            let itemId = (args.first as? String) ?? (options["itemId"] as? String) ?? (options["id"] as? String)
            reply(scene?.setToolbarSelectedItem(itemId) ?? false)
        case "setSize":
            let width = CGFloat((options["width"] as? NSNumber)?.doubleValue ?? (args.first as? NSNumber)?.doubleValue ?? Double(scene?.window.frame.size.width ?? 800))
            let height = CGFloat((options["height"] as? NSNumber)?.doubleValue ?? (args.count > 1 ? (args[1] as? NSNumber)?.doubleValue : nil) ?? Double(scene?.window.frame.size.height ?? 600))
            let animate = (options["animate"] as? Bool) ?? (args.count > 2 ? (args[2] as? Bool) : nil) ?? false
            let anchor = (options["anchor"] as? String) ?? (args.count > 3 ? (args[3] as? String) : nil)
            if let frame = scene?.resize(width: width, height: height, animate: animate, anchor: anchor) {
                reply(["x": Double(frame.origin.x), "y": Double(frame.origin.y), "width": Double(frame.size.width), "height": Double(frame.size.height)])
            } else {
                reply(false)
            }
        case "showPopover", "openPopover":
            reply(scene?.showPopover(options) ?? ["shown": false])
        case "closePopover", "hidePopover":
            let popoverId = (args.first as? String) ?? (options["id"] as? String)
            reply(scene?.closePopover(id: popoverId) ?? false)
        case "openFontPanel":
            guard let scene else { reply(["opened": false]); return }
            let family = (options["family"] as? String) ?? (options["fontFamily"] as? String)
            let size = (options["size"] as? NSNumber).map { CGFloat($0.doubleValue) }
            let weight = options["weight"] ?? options["fontWeight"]
            let result = CraftMacFontPanelCoordinator.shared.open(
                family: family,
                size: size,
                weight: weight,
                token: ObjectIdentifier(scene),
                orderFront: true
            ) { [weak scene] payload in
                guard let scene else { return }
                var detail = payload
                detail["window"] = scene.name
                scene.runtime.send("CRAFT_EVENT", ["event": "craft:fontPanel:change", "detail": detail])
            }
            reply(result)
        case "closeFontPanel":
            if let scene { CraftMacFontPanelCoordinator.shared.close(token: ObjectIdentifier(scene)) }
            else { CraftMacFontPanelCoordinator.shared.close() }
            reply(true)
        case "toggleFullscreen":
            scene?.window.toggleFullScreen(nil); reply(true)
        case "setFullscreen":
            let want = args.first as? Bool ?? true
            if let window = scene?.window {
                let isFull = window.styleMask.contains(.fullScreen)
                if want != isFull { window.toggleFullScreen(nil) }
            }
            reply(true)
        case "screens":
            let list: [[String: Any]] = NSScreen.screens.enumerated().map { idx, screen in
                let num = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? UInt32(idx)
                return [
                    "id": String(num),
                    "name": screen.localizedName,
                    "width": Int(screen.frame.width),
                    "height": Int(screen.frame.height),
                    "scale": Double(screen.backingScaleFactor),
                    "isPrimary": screen == NSScreen.screens.first,
                ]
            }
            reply(list)
        case "openOnDisplay":
            let displayId = options["displayId"] as? String ?? ""
            let route = options["route"] as? String ?? initialRoute
            let name = options["name"] as? String ?? "display-\(displayId)"
            open(name: name, route: route, options: options)
            if let target = scenes[name]?.window, let screen = NSScreen.screens.first(where: { (($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value).map(String.init) == displayId }) {
                target.setFrame(screen.visibleFrame, display: true)
                if options["fullscreen"] as? Bool == true && !target.styleMask.contains(.fullScreen) {
                    target.toggleFullScreen(nil)
                }
            }
            reply(["name": name])
        case "setKeepAwake":
            let enabled = args.first as? Bool ?? true
            let reason = args.count > 1 ? (args[1] as? String ?? "Wallboard active") : "Wallboard active"
            if enabled {
                if keepAwakeActivity == nil {
                    keepAwakeActivity = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: reason)
                }
            } else if let token = keepAwakeActivity {
                ProcessInfo.processInfo.endActivity(token)
                keepAwakeActivity = nil
            }
            reply(true)
        case "setTrayStatus":
            let item = wallboardStatusItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            wallboardStatusItem = item
            if let symbol = options["symbol"] as? String {
                item.button?.image = CraftMacSymbols.image(symbol, description: options["tooltip"] as? String)
            }
            if let title = options["title"] as? String { item.button?.title = title }
            item.button?.toolTip = options["tooltip"] as? String
            reply(true)
        case "browseBonjour":
            let serviceType = options["type"] as? String ?? "_den._tcp."
            let domain = options["domain"] as? String ?? "local."
            bonjourBrowser?.stop()
            let browser = CraftMacBonjourBrowser(type: serviceType, domain: domain) { [weak self] hosts in
                guard let self else { return }
                for s in self.scenes.values {
                    s.runtime.send("CRAFT_EVENT", ["event": "craftBonjourHosts", "detail": ["type": serviceType, "hosts": hosts]])
                }
            }
            bonjourBrowser = browser
            browser.start()
            reply(["started": true, "type": serviceType])
        case "stopBonjour":
            bonjourBrowser?.stop()
            bonjourBrowser = nil
            reply(true)
        case "holdQuit": scene?.holdsQuit = args.first as? Bool != false; reply(true)
        case "quitReady": if let scene { quitReady(scene: scene.name, token: args.first as? String) }; reply(true)
        default: reply(["error": "Unsupported desktop operation: \(method)"])
        }
    }
    private func launchAtLoginState() -> [String: Any] {
        if #available(macOS 13.0, *) {
            let status = SMAppService.mainApp.status
            let name: String
            switch status {
            case .enabled: name = "enabled"
            case .requiresApproval: name = "requiresApproval"
            case .notRegistered: name = "notRegistered"
            case .notFound: name = "notFound"
            @unknown default: name = "unknown"
            }
            return ["enabled": status == .enabled, "status": name, "supported": true]
        }
        return ["enabled": false, "status": "unsupported", "supported": false]
    }
    private func setLaunchAtLogin(_ enabled: Bool) -> [String: Any] {
        if #available(macOS 13.0, *) {
            do {
                if enabled { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
                return launchAtLoginState()
            } catch {
                var state = launchAtLoginState()
                state["error"] = error.localizedDescription
                return state
            }
        }
        return ["enabled": false, "status": "unsupported", "supported": false, "error": "Launch at login requires macOS 13 or later."]
    }
    private func upload(_ files: [[String: String]], endpoint: String, reply: @escaping (Any) -> Void) {
        var results: [Any] = []
        let maxUploadBytes: Int64 = 256 * 1024 * 1024
        func next(_ index: Int) {
            guard index < files.count else { reply(results); return }
            let file = files[index]
            guard let path = file["path"], chosenFiles.contains(path),
                  let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                  let size = (attrs[.size] as? NSNumber)?.int64Value, size >= 0, size <= maxUploadBytes,
                  let request = network.request(["url": endpoint, "method": "POST", "headers": ["x-filename": file["name"] ?? "Attachment", "content-type": file["type"] ?? "application/octet-stream"]]) else {
                reply(["error": "Could not read a picked attachment"]); return
            }
            let fileURL = URL(fileURLWithPath: path)
            let taskId = CraftMacNetwork.TaskId()
            let task = network.session.uploadTask(with: request, fromFile: fileURL) { [weak self] data, response, error in
                self?.network.cleanupRedirectState(for: taskId.value)
                DispatchQueue.main.async {
                    guard error == nil, (response as? HTTPURLResponse)?.statusCode == 200, let data, let value = try? JSONSerialization.jsonObject(with: data) else { reply(["error": error?.localizedDescription ?? "Attachment upload failed"]); return }
                    results.append(value); next(index + 1)
                }
            }
            taskId.value = task.taskIdentifier
            network.resume(task)
        }; next(0)
    }
    private func preview(_ options: [String: Any], scene: CraftMacScene?) {
        guard let request = network.request(["url": options["url"] ?? ""]) else { return }
        let isMedia = options["type"] as? String == "video" || options["type"] as? String == "audio"
        #if !CRAFT_MEDIA
        if isMedia { return }
        #endif
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 760, height: 600), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        panel.title = options["title"] as? String ?? "Preview"; panel.isReleasedWhenClosed = false; panels.append(panel)
        let panelId = ObjectIdentifier(panel)
        let observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self, weak panel] _ in
            guard let self, let panel else { return }
            if let task = self.panelTasks.removeValue(forKey: panelId) {
                task.cancel()
                self.network.cleanupRedirectState(for: task.taskIdentifier)
            }
            #if CRAFT_MEDIA
            if let playerView = panel.contentView as? AVPlayerView {
                playerView.player?.pause()
                playerView.player = nil
            }
            #endif
            self.panels.removeAll { $0 === panel }
            if let token = self.panelCloseObservers.removeValue(forKey: panelId) {
                NotificationCenter.default.removeObserver(token)
            }
        }
        panelCloseObservers[panelId] = observer
        if isMedia {
            #if CRAFT_MEDIA
            let player = AVPlayerView(); player.controlsStyle = .floating; panel.contentView = player
            let headers: [String: String]
            if let url = request.url, network.isSameOrigin(url), let cookies = network.session.configuration.httpCookieStorage?.cookies(for: url) {
                headers = HTTPCookie.requestHeaderFields(with: cookies)
            } else {
                headers = [:]
            }
            player.player = AVPlayer(playerItem: AVPlayerItem(asset: AVURLAsset(url: request.url!, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])))
            player.player?.play()
            #endif
        } else {
            let image = NSImageView(); image.imageScaling = .scaleProportionallyUpOrDown; panel.contentView = image
            let taskId = CraftMacNetwork.TaskId()
            let task = network.session.dataTask(with: request) { [weak self, weak image] data, response, error in
                self?.network.cleanupRedirectState(for: taskId.value)
                DispatchQueue.main.async { self?.panelTasks.removeValue(forKey: panelId) }
                guard error == nil, let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let data, data.count <= CraftMacImageCache.maxBytes,
                      let decoded = CraftMacImageCache.decode(data)?.0 else { return }
                DispatchQueue.main.async { image?.image = decoded }
            }
            taskId.value = task.taskIdentifier
            panelTasks[panelId] = task
            network.resume(task)
        }
        panel.center(); panel.makeKeyAndOrderFront(nil)
    }
    /// Atomically replaces an existing export target without deleting the original before the move succeeds.
    static func saveExportedFile(from location: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: location)
        } else {
            try FileManager.default.moveItem(at: location, to: destination)
        }
    }
    private func export(_ options: [String: Any], reply: @escaping (Any) -> Void) {
        let panel = NSSavePanel(); panel.nameFieldStringValue = options["name"] as? String ?? "Attachment"
        guard panel.runModal() == .OK, let destination = panel.url, let request = network.request(["url": options["url"] ?? ""]) else { reply(false); return }
        let taskId = CraftMacNetwork.TaskId()
        let task = network.session.downloadTask(with: request) { [weak self] location, response, error in
            self?.network.cleanupRedirectState(for: taskId.value)
            var saved = false
            if error == nil, (response as? HTTPURLResponse)?.statusCode == 200, let location {
                do {
                    try Self.saveExportedFile(from: location, to: destination)
                    saved = true
                } catch {}
            }
            DispatchQueue.main.async { reply(saved) }
        }
        taskId.value = task.taskIdentifier
        network.resume(task)
    }
    func notification(_ method: String, options: [String: Any], reply: @escaping (Any) -> Void) {
        #if CRAFT_NOTIFICATIONS
        guard method == "schedule" else { reply(false); return }
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent(); content.title = options["title"] as? String ?? appName; content.body = options["body"] as? String ?? ""
        let identifier = options["id"] as? String ?? UUID().uuidString
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { error in DispatchQueue.main.async { reply(error == nil) } }
        #else
        reply(false)
        #endif
    }

    #if DEBUG || CRAFT_TEST_DRIVER
    /// Explicit local test mode. Exercises AppKit controls on the main event
    /// loop and snapshots actual view classes, never a DOM or an HTTP driver.
    private func startTestDriver() {
        guard let directory = testDirectory else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        testTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.lastPathComponent.hasPrefix("action-") && file.pathExtension == "json" && !self.processedActions.contains(file.lastPathComponent) {
                // Answered by an earlier launch into this directory (the app relaunched after an update).
                let result = directory.appendingPathComponent(file.lastPathComponent.replacingOccurrences(of: "action-", with: "result-"))
                if FileManager.default.fileExists(atPath: result.path) { self.processedActions.insert(file.lastPathComponent); continue }
                guard let data = try? Data(contentsOf: file), let action = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                self.processedActions.insert(file.lastPathComponent)
                if let bytes = try? JSONSerialization.data(withJSONObject: self.testAction(action)) { try? bytes.write(to: result, options: .atomic) }
            }
            if let data = try? JSONSerialization.data(withJSONObject: self.snapshot()) { try? data.write(to: directory.appendingPathComponent("state.json"), options: .atomic) }
        }
    }
    private func testAction(_ action: [String: Any]) -> [String: Any] {
        let kind = action["action"] as? String ?? ""
        if kind == "command", let id = action["id"] as? String {
            // Like a menu: to the named window (or __app), else the key one, else the main one / __app.
            if action["window"] as? String == "__app" {
                appRuntime?.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
                return ["ok": appRuntime != nil]
            }
            let target = (action["window"] as? String).flatMap { scenes[$0] } ?? scenes.values.first { $0.window === NSApp.keyWindow } ?? scenes["main"]
            if let target {
                target.runtime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
                if action["window"] == nil, let appRuntime, appRuntime !== target.runtime {
                    appRuntime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
                }
                return ["ok": true]
            }
            if action["window"] == nil, let appRuntime {
                appRuntime.send("CRAFT_EVENT", ["event": "craftDesktopCommand", "detail": ["id": id]])
                return ["ok": true]
            }
            return ["ok": false]
        }
        // After this result is written, from the run loop rather than a main-queue block (see applicationShouldTerminate).
        if kind == "quit" { NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0); return ["ok": true] }
        if kind == "openURL", let url = (action["url"] as? String).flatMap(URL.init(string:)) { application(NSApp, open: [url]); return ["ok": true] }
        #if CRAFT_WEBKIT
        // Script in a tab's page, as a person's click or a page's own code would act: what the
        // renderer cannot reach (a link inside the page, an element to zap). `value` is the
        // script's result as text; return JSON.stringify(...) for anything structured.
        if kind == "web", let id = action["tab"] as? String, let script = action["js"] as? String {
            guard let tab = CraftMacWebTabs.shared.tabs[id] else { return ["ok": false, "error": "No tab \(id)"] }
            var answer: [String: Any]?
            tab.view.evaluateJavaScript(script) { value, error in
                if let error { answer = ["ok": false, "error": error.localizedDescription]; return }
                answer = ["ok": true, "value": value.map { "\($0)" } ?? NSNull()]
            }
            let deadline = Date().addingTimeInterval(5)
            while answer == nil && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
            return answer ?? ["ok": false, "error": "The page did not answer within 5 s"]
        }
        #endif
        if kind == "statusItemClick", let item = statusItems[action["id"] as? String ?? ""] {
            let right = action["button"] as? String == "right"
            statusItemEvent(item.id, right ? "rightClick" : "click"); item.click(right: right)
            return ["ok": true]
        }
        if kind == "outsideClick", let item = statusItems[action["id"] as? String ?? ""] { item.outsideClick(); return ["ok": true] }
        if kind == "escape", let window = scenes[action["window"] as? String ?? ""]?.window { window.cancelOperation(nil); return ["ok": true] }
        // The press a registered shortcut's key combination makes, without a keyboard.
        if kind == "globalShortcut" { return ["ok": hotKeys.simulatePress(action["id"] as? String ?? "")] }
        if kind == "appearance" {
            NSApp.appearance = NSAppearance(named: action["value"] as? String == "dark" ? .darkAqua : .aqua)
            appearanceChanged(); return ["ok": true]
        }
        let scene = scenes[action["window"] as? String ?? "main"]
        guard let scene else { return ["ok": false, "error": "Window not found"] }
        if kind == "close" {
            if action["force"] as? Bool == true || action["dispose"] as? Bool == true {
                scene.forceCloseAndDispose()
            } else {
                scene.window.performClose(nil)
            }
            return ["ok": true]
        }
        if kind == "resize", let width = number(action["width"]), let height = number(action["height"]), width.isFinite, height.isFinite {
            scene.window.setContentSize(CGSize(width: max(scene.window.minSize.width, width), height: max(scene.window.minSize.height, height)))
            scene.renderer.root.layoutSubtreeIfNeeded()
            return ["ok": true]
        }
        // A control by its testID, driven the way a person would: pressed, typed into, submitted, a key, the pointer over it.
        // `key` with a `value` (return, tab, escape, an arrow) is a command for a focused text control, handled
        // further down; with a `key` it is the screen's own onKeyPress. Both were taken here, so the command form
        // answered ok without focusing the control or moving its caret.
        if ["press", "type", "submit", "hover", "menu"].contains(kind) || (kind == "key" && action["value"] == nil) {
            guard let target = action["target"] as? String,
                  let box = scene.renderer.boxes.values.first(where: { ($0.props["testID"] as? String ?? $0.props["testId"] as? String ?? $0.id) == target }) else { return ["ok": false, "error": "No control \(action["target"] ?? "")"] }
            let text = action["text"] as? String ?? ""
            switch kind {
            case "press": if let button = box.control as? NSButton { button.performClick(nil) } else if let toggle = box.control as? NSSwitch { toggle.performClick(nil) } else { box.fire("onPress") }
            case "type":
                if let field = box.control as? NSTextField { field.stringValue = text }
                else if let view = (box.control as? NSScrollView)?.documentView as? NSTextView { view.string = text }
                box.input(text)
            case "submit": box.fire("onSubmitEditing", ["text": text, "value": text, "nativeEvent": ["text": text]])
            case "key": box.fire("onKeyPress", ["key": action["key"] as? String ?? "", "shiftKey": action["shift"] as? Bool == true, "text": text])
            // A right-click, answered with `choose` (or nothing) when the screen opens its context menu.
            case "menu": testMenuChoice = action["choose"] as? String; box.fire("onLongPress", ["x": 0, "y": 0])
            default:
                let hovered = action["value"] as? Bool ?? true
                box.hovering = hovered; box.applyAppearance(animated: false)
                box.fire("onHoverChange", ["hovered": hovered])
            }
            return ["ok": true]
        }
        if kind == "screenshot" {
            guard let directory = testDirectory, let view = scene.window.contentView?.superview,
                  let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return ["ok": false, "error": "Window cannot be rendered"] }
            scene.window.effectiveAppearance.performAsCurrentDrawingAppearance {
                func invalidate(_ current: NSView) { current.needsDisplay = true; for child in current.subviews { invalidate(child) } }
                invalidate(view); view.displayIfNeeded()
                view.cacheDisplay(in: view.bounds, to: bitmap)
            }
            guard let png = bitmap.representation(using: .png, properties: [:]) else { return ["ok": false, "error": "PNG encoding failed"] }
            let destination = directory.appendingPathComponent("screenshot-\(scene.name)-\(CraftMacColor.isDark ? "dark" : "light").png")
            do { try png.write(to: destination, options: .atomic); return ["ok": true, "path": destination.path] }
            catch { return ["ok": false, "error": error.localizedDescription] }
        }
        guard let identifier = action["target"] as? String,
              let box = scene.renderer.boxes.values.first(where: { ($0.props["testID"] as? String ?? $0.props["testId"] as? String ?? $0.id) == identifier }) else { return ["ok": false, "error": "Control not found"] }
        box.scrollToVisible(box.bounds)
        guard box.window?.isVisible == true, !box.isHidden, box.frame.width > 0, box.frame.height > 0 else { return ["ok": false, "error": "Control is not visible"] }
        if let control = box.control as? NSControl, !control.isEnabled { return ["ok": false, "error": "Control is disabled"] }
        switch kind {
        case "key":
            // Return, Tab, Escape and the arrows, as the field editor receives them: they reach the same delegate commands a keystroke does.
            let commands = ["return": #selector(NSResponder.insertNewline(_:)), "tab": #selector(NSResponder.insertTab(_:)), "escape": #selector(NSResponder.cancelOperation(_:)),
                            "up": #selector(NSResponder.moveUp(_:)), "down": #selector(NSResponder.moveDown(_:)), "backspace": #selector(NSResponder.deleteBackward(_:))]
            guard let name = action["value"] as? String, let command = commands[name] else { return ["ok": false, "error": "Unknown key"] }
            let target: NSView? = (box.control as? NSScrollView)?.documentView ?? box.control
            guard let target, scene.window.makeFirstResponder(target) else { return ["ok": false, "error": "Control cannot take focus"] }
            let editor = (target as? NSTextField)?.currentEditor() as? NSTextView ?? target as? NSTextView
            guard let editor else { return ["ok": false, "error": "Not a text input"] }
            editor.doCommand(by: command)
        case "click": if let button = box.control as? NSButton { button.performClick(nil) } else if let toggle = box.control as? NSSwitch { toggle.performClick(nil) } else { box.pressed() }
        case "fill":
            let value = action["value"] as? String ?? ""
            if let field = box.control as? NSTextField { field.stringValue = value; box.input(value) }
            else if let text = (box.control as? NSScrollView)?.documentView as? NSTextView { text.string = value; box.input(value) }
            else { return ["ok": false, "error": "Not a text input"] }
        case "pick":
            if let picker = box.control as? NSPopUpButton, let item = picker.itemArray.first(where: { ($0.representedObject as? String) == action["value"] as? String }) { picker.select(item); box.changed() }
            else if let segments = box.control as? NSSegmentedControl, let value = action["value"] as? String,
                    let index = box.segmentValues.firstIndex(of: value), segments.isEnabled(forSegment: index) {
                segments.selectedSegment = index
                box.segmentChanged()
            }
            else if let sidebar = box.control as? CraftMacSidebar, let id = action["value"] as? String {
                guard let row = (0..<sidebar.outline.numberOfRows).first(where: { (sidebar.outline.item(atRow: $0) as? CraftMacSidebar.Item)?.id == id }) else { return ["ok": false, "error": "Sidebar item not found"] }
                sidebar.outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            } else { return ["ok": false, "error": "Not a picker"] }
        case "split":
            guard let split = box.control as? CraftMacSplit else { return ["ok": false, "error": "Not a split view"] }
            guard let pos = number(action["position"]), pos.isFinite else { return ["ok": false, "error": "Missing numeric position"] }
            let divider = Int(number(action["divider"]) ?? 0)
            guard divider >= 0, divider < max(0, split.panes.count - 1) else { return ["ok": false, "error": "Divider index out of range"] }
            split.setPosition(CGFloat(pos), ofDividerAt: divider)
            split.layoutSubtreeIfNeeded()
            return ["ok": true, "paneSizes": split.panes.map { Double(split.isVertical ? $0.frame.width : $0.frame.height) }]
        case "scroll":
            guard let scroll = box.control as? NSScrollView else { return ["ok": false, "error": "Not a scroll view"] }
            let maxX = max(0, (scroll.documentView?.frame.width ?? 0) - scroll.contentSize.width)
            let maxY = max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentSize.height)
            let cur = scroll.contentView.bounds.origin
            let targetX = number(action["x"]).map { min(maxX, max(0, CGFloat($0))) } ?? cur.x
            let targetY = number(action["y"]).map { min(maxY, max(0, CGFloat($0))) } ?? cur.y
            scroll.contentView.scroll(to: CGPoint(x: targetX, y: targetY))
            scroll.reflectScrolledClipView(scroll.contentView)
            return [
                "ok": true,
                "x": Double(scroll.contentView.bounds.origin.x),
                "y": Double(scroll.contentView.bounds.origin.y),
                "contentWidth": Double(scroll.documentView?.frame.width ?? 0),
                "contentHeight": Double(scroll.documentView?.frame.height ?? 0),
                "viewportWidth": Double(scroll.contentSize.width),
                "viewportHeight": Double(scroll.contentSize.height),
            ]
        default: return ["ok": false, "error": "Unsupported test action"]
        }
        return ["ok": true]
    }
    private func snapshot() -> [String: Any] {
        let windows: [[String: Any]] = scenes.values.map { scene in
            let nodes: [[String: Any]] = scene.renderer.boxes.values.map { box in
                var node: [String: Any] = ["id": box.props["testID"] as? String ?? box.props["testId"] as? String ?? box.id, "type": box.kind,
                    "nativeClass": box.control.map { String(describing: type(of: $0)) } ?? "NSView", "visible": !box.isHiddenOrHasHiddenAncestor && box.window?.isVisible == true && !box.visibleRect.isEmpty,
                    "frame": [box.frame.minX, box.frame.minY, box.frame.width, box.frame.height]]
                if let segments = box.control as? NSSegmentedControl, box.segmentValues.indices.contains(segments.selectedSegment) {
                    node["value"] = box.segmentValues[segments.selectedSegment]
                }
                if let field = box.control as? NSTextField, !(field is NSSecureTextField) { node["value"] = field.stringValue }
                if let field = box.control as? NSTextField { node["fontSize"] = field.font?.pointSize; node["lines"] = field.maximumNumberOfLines }
                let frame = box.convert(box.bounds, to: scene.renderer.root)
                node["windowFrame"] = [frame.minX, frame.minY, frame.width, frame.height]
                node["style"] = box.style
                node["hiddenAncestor"] = box.isHiddenOrHasHiddenAncestor
                node["visibleRect"] = [box.visibleRect.minX, box.visibleRect.minY, box.visibleRect.width, box.visibleRect.height]
                if let text = (box.control as? NSScrollView)?.documentView as? NSTextView { node["value"] = text.string; node["editorClass"] = NSStringFromClass(type(of: text)) }
                if let button = box.control as? NSButton { node["label"] = button.title; node["enabled"] = button.isEnabled }
                if let picker = box.control as? NSPopUpButton { node["value"] = picker.selectedItem?.representedObject ?? "" }
                if let sidebar = box.control as? CraftMacSidebar { node["value"] = (sidebar.outline.item(atRow: sidebar.outline.selectedRow) as? CraftMacSidebar.Item)?.id ?? "" }
                if let split = box.control as? CraftMacSplit {
                    node["paneSizes"] = split.panes.map { Double(split.isVertical ? $0.frame.width : $0.frame.height) }
                    node["paneCollapsed"] = split.panes.map { $0.isHidden || (split.isVertical ? $0.frame.width : $0.frame.height) < 1 }
                    node["orientation"] = split.isVertical ? "horizontal" : "vertical"
                }
                if let scroll = box.control as? NSScrollView, box.kind != "TextInput" {
                    node["scrollOffset"] = [Double(scroll.contentView.bounds.origin.x), Double(scroll.contentView.bounds.origin.y)]
                    node["contentSize"] = [Double(scroll.documentView?.frame.width ?? 0), Double(scroll.documentView?.frame.height ?? 0)]
                    node["viewportSize"] = [Double(scroll.contentSize.width), Double(scroll.contentSize.height)]
                    node["horizontal"] = box.isHorizontalScroll
                }
                return node
            }
            func classes(_ view: NSView) -> [String] { [String(describing: type(of: view))] + view.subviews.flatMap(classes) }
            return ["name": scene.name, "title": scene.window.title, "route": scene.runtime.route, "contextClass": String(describing: ZigJSContext.self), "nodes": nodes, "viewClasses": classes(scene.renderer.root), "viewportWidth": Double(scene.reportedViewportWidth), "errors": scene.runtime.errors, "shown": scene.window.isVisible, "panel": scene.isPanel, "hasDrawn": scene.runtime.hasDrawn, "keepAlive": scene.keepAlive, "prewarmed": scene.prewarmed, "showWasImmediate": scene.showWasImmediate, "runtimeId": scene.runtime.instanceId]
        }
        let webViews = windows.reduce(0) { count, window in count + ((window["viewClasses"] as? [String] ?? []).filter { $0.contains("WKWebView") || $0 == "WebView" }.count) }
        return ["renderer": "appkit", "scriptEngine": "zig-js", "appearance": CraftMacColor.isDark ? "dark" : "light", "windows": windows, "webViews": webViews, "menu": testMenu, "updater": updaterStatus(),
                "sessionAuthorized": network?.isAuthorized ?? false, "sessionFailure": sessionFailure ?? NSNull(),
                "statusItems": statusItems.values.sorted { $0.id < $1.id }.map(\.snapshot), "shortcuts": hotKeys.list,
                "activationPolicy": NSApp.activationPolicy() == .accessory ? "accessory" : "regular"]
    }
    #endif
}

// MARK: Global shortcuts (`craft.desktop.shortcuts`)

/// System-wide shortcuts through Carbon's `RegisterEventHotKey`: a press reaches the app while another app
/// is frontmost, with no Accessibility or Input Monitoring permission, inside the App Sandbox and in a Mac
/// App Store build. Registration is exclusive, so a combination another app holds is refused rather than
/// shared, and one macOS itself uses (System Settings › Keyboard › Keyboard Shortcuts) is refused too.
final class CraftMacHotKeys {
    struct Accelerator: Equatable { let keyCode: UInt32; let modifiers: UInt32 }
    struct Failure: Error { let code: String; let message: String }
    private struct Entry { let accelerator: String; let parsed: Accelerator; let number: UInt32; let ref: EventHotKeyRef? }
    private var entries: [String: Entry] = [:]
    private var order: [String] = []
    /// Shortcuts the desktop config declared that could not be registered at launch, and why.
    private(set) var failures: [String: (accelerator: String, error: String)] = [:]
    private var nextNumber: UInt32 = 1
    private var handler: EventHandlerRef?
    var onPress: ((String) -> Void)?
    static let signature: OSType = 0x4352_4654 // 'CRFT'

    static let keyCodes: [String: Int] = {
        var keys: [String: Int] = [
            "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F, "g": kVK_ANSI_G,
            "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N,
            "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U,
            "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
            "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5, "6": kVK_ANSI_6,
            "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
            "-": kVK_ANSI_Minus, "minus": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "equal": kVK_ANSI_Equal, "plus": kVK_ANSI_Equal,
            "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket, ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote,
            ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "/": kVK_ANSI_Slash, "\\": kVK_ANSI_Backslash, "`": kVK_ANSI_Grave,
            "space": kVK_Space, "return": kVK_Return, "enter": kVK_Return, "tab": kVK_Tab, "escape": kVK_Escape, "esc": kVK_Escape,
            "backspace": kVK_Delete, "delete": kVK_Delete, "forwarddelete": kVK_ForwardDelete,
            "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow,
            "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown,
        ]
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                            kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (index, code) in functionKeys.enumerated() { keys["f\(index + 1)"] = code }
        return keys
    }()

    /// `cmd+shift+k`, as menu `shortcut` values are written, or `CommandOrControl+Shift+K`, as the web-view
    /// runtime's shortcuts are: modifiers in any order and case, the key last.
    static func parse(_ text: String) throws -> Accelerator {
        let parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let key = parts.last, !key.isEmpty, !parts.dropLast().contains("") else { throw Failure(code: "INVALID_ACCELERATOR", message: "\"\(text)\" is not a shortcut: write it as modifiers and a key, like cmd+shift+k.") }
        var modifiers: UInt32 = 0
        for part in parts.dropLast() {
            switch part {
            case "cmd", "command", "meta", "super", "cmdorctrl", "commandorcontrol", "commandorctrl", "cmdorcontrol": modifiers |= UInt32(cmdKey)
            case "ctrl", "control": modifiers |= UInt32(controlKey)
            case "alt", "option", "opt": modifiers |= UInt32(optionKey)
            case "shift": modifiers |= UInt32(shiftKey)
            default: throw Failure(code: "INVALID_ACCELERATOR", message: "\"\(part)\" in \"\(text)\" is not a modifier: use cmd, ctrl, alt or shift.")
            }
        }
        guard let code = keyCodes[key] else { throw Failure(code: "INVALID_ACCELERATOR", message: "\"\(key)\" in \"\(text)\" is not a key a shortcut can use.") }
        // A key alone would take it from every app's typing; function keys are the exception.
        let functionKey = key.count > 1 && key.hasPrefix("f") && Int(key.dropFirst()) != nil
        guard modifiers & UInt32(cmdKey | controlKey | optionKey) != 0 || functionKey else {
            throw Failure(code: "INVALID_ACCELERATOR", message: "\"\(text)\" needs cmd, ctrl or alt: without one it would take the key from every app's typing.")
        }
        return Accelerator(keyCode: UInt32(code), modifiers: modifiers)
    }

    /// The combinations macOS itself answers, from the symbolic hot keys it has enabled.
    static func systemShortcuts() -> [Accelerator] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr, let list = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        let relevant = UInt32(cmdKey | controlKey | optionKey | shiftKey)
        return list.compactMap { entry in
            guard entry[kHISymbolicHotKeyEnabled as String] as? Bool == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int, let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            return Accelerator(keyCode: UInt32(code), modifiers: UInt32(modifiers) & relevant)
        }
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            Unmanaged<CraftMacHotKeys>.fromOpaque(context).takeUnretainedValue().pressed(number: hotKey.id)
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    private func pressed(number: UInt32) {
        guard let id = entries.first(where: { $0.value.number == number })?.key else { return }
        onPress?(id)
    }
    /// What a press of `id` does, without the keyboard: the test driver's way in.
    func simulatePress(_ id: String) -> Bool {
        guard let entry = entries[id] else { return false }
        pressed(number: entry.number); return true
    }

    /// Registers `accelerator` under `id`, replacing what `id` held; throws a `Failure` that says why not.
    func register(id: String, accelerator: String) throws {
        guard !id.isEmpty else { throw Failure(code: "INVALID_ARGUMENT", message: "A global shortcut needs an id.") }
        let parsed = try Self.parse(accelerator)
        if let existing = entries[id], existing.parsed == parsed { return }
        if let (other, _) = entries.first(where: { $0.key != id && $0.value.parsed == parsed }) {
            throw Failure(code: "SHORTCUT_TAKEN", message: "\(accelerator) is already registered by this app as \"\(other)\".")
        }
        if Self.systemShortcuts().contains(parsed) {
            throw Failure(code: "SHORTCUT_TAKEN", message: "\(accelerator) is used by macOS (System Settings › Keyboard › Keyboard Shortcuts).")
        }
        installHandler()
        let number = nextNumber; nextNumber += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(parsed.keyCode, parsed.modifiers, EventHotKeyID(signature: Self.signature, id: number), GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if status == OSStatus(eventHotKeyExistsErr) { throw Failure(code: "SHORTCUT_TAKEN", message: "\(accelerator) is already used by another app.") }
        guard status == noErr else { throw Failure(code: "SHORTCUT_FAILED", message: "macOS refused \(accelerator) (status \(status)).") }
        if let old = entries[id] { UnregisterEventHotKey(old.ref) } else { order.append(id) }
        entries[id] = Entry(accelerator: accelerator, parsed: parsed, number: number, ref: ref)
        failures.removeValue(forKey: id)
    }
    /// The desktop config's shortcuts, at launch: one that cannot be registered is kept with its reason.
    func registerDeclared(_ list: [[String: Any]]) {
        for raw in list {
            guard let id = raw["id"] as? String, let accelerator = raw["accelerator"] as? String else { continue }
            do { try register(id: id, accelerator: accelerator) }
            catch let failure as Failure { failures[id] = (accelerator, failure.message); NSLog("Craft: global shortcut %@ (%@) was not registered: %@", id, accelerator, failure.message) }
            catch {}
        }
    }
    @discardableResult func unregister(_ id: String) -> Bool {
        failures.removeValue(forKey: id)
        guard let entry = entries.removeValue(forKey: id) else { return false }
        UnregisterEventHotKey(entry.ref); order.removeAll { $0 == id }
        return true
    }
    func unregisterAll() { for id in order { if let entry = entries[id] { UnregisterEventHotKey(entry.ref) } }; entries.removeAll(); order.removeAll(); failures.removeAll() }
    func isRegistered(_ id: String) -> Bool { entries[id] != nil }
    func accelerator(of id: String) -> String? { entries[id]?.accelerator }
    var list: [[String: Any]] {
        order.compactMap { id in entries[id].map { ["id": id, "accelerator": $0.accelerator, "registered": true] } }
            + failures.sorted { $0.key < $1.key }.map { ["id": $0.key, "accelerator": $0.value.accelerator, "registered": false, "error": $0.value.error] }
    }
}

// MARK: Status items (`craft.desktop.statusItem`)

/// An item in the menu bar: a template icon and/or a title, and on a click a menu (the `setMenus` item
/// shape, its choices sent as desktop commands) or a popover that shows a native screen. With both, a left
/// click opens the popover and a right click the menu. The popover is a panel under the item, holding a
/// screen like any window's; it closes on a click outside it and on Escape, unless pinned.
final class CraftMacStatusItem: NSObject {
    let id: String
    let item: NSStatusItem
    private(set) var options: [String: Any] = [:]
    private(set) var menuItems: [[String: Any]] = []
    var popover: [String: Any]? { options["popover"] as? [String: Any] }
    private(set) var pinned = false
    /// Clicks in other apps while the popover is open. A click on this item is the app's own, so it reaches
    /// `clicked` (which closes the popover) and not this monitor; the menu bar never takes the panel's focus.
    private var outsideMonitor: Any?
    var sceneName: String { "statusItem:\(id)" }
    var scene: CraftMacScene? { CraftMacApplication.shared.scenes[sceneName] }
    var isShown: Bool { scene?.window.isVisible == true }

    init(id: String) {
        self.id = id
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// `create` passes every option; `update` only those that change.
    func configure(_ changes: [String: Any], replace: Bool) {
        options = replace ? changes : options.merging(changes) { _, new in new }
        guard let button = item.button else { return }
        let title = options["title"] as? String ?? ""
        let tooltip = options["tooltip"] as? String
        if options["monospacedDigits"] as? Bool == true, !title.isEmpty {
            button.attributedTitle = NSAttributedString(
                string: title,
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)]
            )
        } else {
            button.title = title
        }
        if let symbol = options["icon"] as? String, let image = CraftMacSymbols.image(symbol, description: tooltip ?? (title.isEmpty ? id : title)) {
            // Template: drawn in the menu bar's own colour, light, dark or tinted.
            image.isTemplate = options["template"] as? Bool != false
            button.image = image
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        } else { button.image = nil }
        button.toolTip = tooltip
        button.setAccessibilityLabel(options["accessibilityLabel"] as? String ?? tooltip ?? (title.isEmpty ? id : title))
        menuItems = options["menu"] as? [[String: Any]] ?? []
        if changes["popover"] != nil || replace { pinned = popover?["pinned"] as? Bool == true }
        item.isVisible = options["visible"] as? Bool != false
        if popover == nil, isShown { hide() }
        if let scene, let size = popoverSize { scene.window.setContentSize(size) }
    }
    private var popoverSize: CGSize? {
        guard let popover else { return nil }
        return CGSize(width: number(popover["width"]) ?? 320, height: number(popover["height"]) ?? 420)
    }

    @objc func clicked() {
        let event = NSApp.currentEvent
        let right = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        CraftMacApplication.shared.statusItemEvent(id, right ? "rightClick" : "click")
        click(right: right)
    }
    /// What a click does after it is reported: the popover or the menu, as described above.
    func click(right: Bool) {
        if right && !menuItems.isEmpty || popover == nil && !menuItems.isEmpty { showMenu(); return }
        guard popover != nil else { return }
        if isShown { hide() } else { show() }
    }
    private func showMenu() {
        let application = CraftMacApplication.shared
        #if DEBUG || CRAFT_TEST_DRIVER
        // Under the test driver no menu opens (it would wait for a click): the items are recorded.
        if application.testDirectory != nil { application.testMenu = menuItems; return }
        #endif
        let menu = NSMenu(); menu.autoenablesItems = false
        for raw in menuItems { menu.addItem(application.menuItem(raw, target: application, action: #selector(CraftMacApplication.command(_:)))) }
        // Set for one click, so the menu opens from the item as the system's own do, then cleared so the
        // next click reaches `clicked` again.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    /// Opens the popover under the item, making its screen's panel the first time.
    func show() {
        guard let popover, let size = popoverSize else { return }
        let application = CraftMacApplication.shared
        if scene == nil {
            var options: [String: Any] = ["width": size.width, "height": size.height, "panel": true, "title": application.appName]
            if let params = popover["params"] { options["params"] = params }
            application.open(name: sceneName, route: popover["route"] as? String ?? application.initialRoute, options: options)
            scene?.statusItem = self
        }
        guard let scene else { return }
        scene.window.setContentSize(size)
        scene.window.setFrameOrigin(origin(for: scene.window.frame.size))
        NSApp.activate(ignoringOtherApps: true)
        scene.window.makeKeyAndOrderFront(nil)
        item.button?.highlight(true)
        watchOutside()
        application.statusItemEvent(id, "popoverShow")
    }
    func hide() {
        guard let scene, scene.window.isVisible else { return }
        scene.window.orderOut(nil)
        item.button?.highlight(false)
        stopWatchingOutside()
        CraftMacApplication.shared.statusItemEvent(id, "popoverHide")
    }
    func setPinned(_ value: Bool) { pinned = value; if value { stopWatchingOutside() } else if isShown { watchOutside() } }
    /// A click outside the panel, in another app or on the desktop, or the panel losing the key focus.
    func outsideClick() {
        guard !pinned, isShown else { return }
        hide()
    }
    func escape() { if !pinned { hide() } }
    private func watchOutside() {
        guard !pinned, outsideMonitor == nil else { return }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.outsideClick() }
    }
    private func stopWatchingOutside() { if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }; outsideMonitor = nil }

    /// Under the item, centred on it, kept on its screen.
    private func origin(for size: CGSize) -> CGPoint {
        guard let button = item.button, let window = button.window else { return .zero }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? frame
        let x = min(max(visible.minX + 8, frame.midX - size.width / 2), visible.maxX - size.width - 8)
        return CGPoint(x: x, y: frame.minY - size.height - 6)
    }

    func remove() {
        stopWatchingOutside()
        if let scene { scene.statusItem = nil; scene.window.orderOut(nil); scene.forceCloseAndDispose() }
        NSStatusBar.system.removeStatusItem(item)
    }
    deinit { stopWatchingOutside() }
    var snapshot: [String: Any] {
        ["id": id, "title": item.button?.title ?? "", "tooltip": item.button?.toolTip ?? "", "icon": options["icon"] ?? NSNull(),
         "template": item.button?.image?.isTemplate ?? false, "visible": item.isVisible, "menu": menuItems.count,
         "popover": popover?["route"] ?? NSNull(), "shown": isShown, "pinned": pinned]
    }
}

@main struct CraftMacMain {
    static func main() throws {
        CraftTrace.mark("main")
        // A bundled app is launched by Finder with no arguments: its settings are
        // `Contents/Resources/craft-app.json`, written by the build. A flag on the
        // command line still wins, so a development run can point elsewhere.
        let packagedURL = Bundle.main.url(forResource: "craft-app", withExtension: "json")
        let isPackagedApp = packagedURL != nil
        #if DEBUG || CRAFT_TEST_DRIVER
        let allowCliOverrides = true
        #else
        let allowCliOverrides = !isPackagedApp
        #endif
        let packaged = packagedURL
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        /// `--traffic-lights 16,16` while developing. A packaged app keeps the pair in its JSON as an array of numbers.
        func trafficLightInset(flag: String, packaged: Any?) -> [Any]? {
            let typed = flag.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: CharacterSet(charactersIn: " []"))) }
            let pair = typed.count == 2 ? typed : (packaged as? [NSNumber])?.map(\.doubleValue) ?? []
            return pair.count == 2 ? pair : nil
        }
        func argument(_ flag: String, key: String? = nil, fallback: String = "", allowFlag: Bool = true) -> String {
            if allowFlag, let index = CommandLine.arguments.firstIndex(of: flag), CommandLine.arguments.indices.contains(index + 1) { return CommandLine.arguments[index + 1] }
            if let key, let value = packaged[key] { return String(describing: value) }
            return fallback
        }
        let application = CraftMacApplication.shared
        if CommandLine.arguments.contains("--version") { print("craft native macOS renderer 0.0.172 (zig-js)"); return }
        let noSessionFlag = allowCliOverrides && CommandLine.arguments.contains("--no-session")
        application.requiresSession = !noSessionFlag && packaged["session"] as? Bool != false
        var rawApiUrl = argument("--api-url", key: "apiUrl", allowFlag: allowCliOverrides)
        // Packaged apps launched by an embedded sibling HTTP agent omit `apiUrl` from `craft-app.json`
        // and pass `--api-url http://127.0.0.1:<port>` for the local agent's bound loopback port.
        if rawApiUrl.isEmpty, packaged["apiUrl"] == nil,
           let index = CommandLine.arguments.firstIndex(of: "--api-url"),
           CommandLine.arguments.indices.contains(index + 1),
           let candidate = URL(string: CommandLine.arguments[index + 1]),
           candidate.scheme?.lowercased() == "http",
           ["127.0.0.1", "localhost", "::1"].contains(candidate.host?.lowercased() ?? "") {
            rawApiUrl = candidate.absoluteString
        }
        let api: URL
        if rawApiUrl.isEmpty, !application.requiresSession {
            api = URL(string: "https://localhost")!
        } else {
            guard let parsed = URL(string: rawApiUrl), ["http", "https"].contains(parsed.scheme?.lowercased() ?? ""), parsed.host != nil else { throw NSError(domain: "Craft", code: 1, userInfo: [NSLocalizedDescriptionKey: "--api-url must name the application's HTTP agent"] ) }
            api = parsed
        }
        let bundledScreens = Bundle.main.path(forResource: "native-screens", ofType: nil)
            ?? Bundle.main.path(forResource: "native-screen", ofType: "js")
            ?? ""
        let bundlePath = argument("--native-bundle", fallback: bundledScreens, allowFlag: allowCliOverrides)
        guard !bundlePath.isEmpty else { throw NSError(domain: "Craft", code: 2, userInfo: [NSLocalizedDescriptionKey: "--native-bundle must name a compiled STX bundle"] ) }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: bundlePath, isDirectory: &isDir), isDir.boolValue {
            let dirURL = URL(fileURLWithPath: bundlePath, isDirectory: true)
            application.routesDirectory = dirURL
            let runtimeURL = dirURL.appendingPathComponent("__runtime.js")
            if FileManager.default.fileExists(atPath: runtimeURL.path) {
                application.sharedRuntimeScript = try String(contentsOf: runtimeURL, encoding: .utf8)
            }
        } else {
            application.bundle = try String(contentsOfFile: bundlePath, encoding: .utf8)
        }
        application.appName = argument("--title", key: "title", fallback: "Craft")
        application.initialRoute = argument("--route", key: "route", fallback: "Main")
        application.routes = packaged["routes"] as? [String: String] ?? [:]
        application.localePrefixes = (packaged["localePrefixes"] as? [String] ?? [])
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines)).lowercased() }
            .filter { !$0.isEmpty }
        if let tokenKey = packaged["sessionTokenKey"] as? String, !tokenKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            application.sessionTokenKey = tokenKey.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        CraftMacSnapshots.configure(appGroup: packaged["appGroup"] as? String)
        if let route = packaged["nativeApp"] as? String, !route.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            application.appScriptRoute = route.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if packaged["nativeApp"] as? Bool == true {
            application.appScriptRoute = "__app"
        } else if packaged["nativeApp"] == nil,
                  application.routes["__app"] != nil || application.routes.values.contains("__app")
                    || (application.routesDirectory.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("__app.js").path) } ?? false)
                    || application.bundle.contains("\"__app\"") || application.bundle.contains("'__app'") {
            application.appScriptRoute = "__app"
        }
        application.titlebarStyle = argument("--titlebar-style", key: "titlebarStyle", fallback: "standard")
        // `18,18` on the command line; `[18, 18]` in craft-app.json.
        application.dockMenu = packaged["dockMenu"] as? [[String: Any]] ?? []
        application.menuBarOnly = (allowCliOverrides && CommandLine.arguments.contains("--menu-bar-only")) || packaged["menuBarOnly"] as? Bool == true
        application.declaredStatusItems = packaged["statusItems"] as? [[String: Any]] ?? []
        application.declaredShortcuts = packaged["globalShortcuts"] as? [[String: Any]] ?? []
        if let rawPrewarm = packaged["prewarmWindows"] ?? packaged["preloadWindows"] {
            if let list = rawPrewarm as? [[String: Any]] {
                application.declaredPrewarmWindows = list
            } else if let mixed = rawPrewarm as? [Any] {
                application.declaredPrewarmWindows = mixed.compactMap { entry in
                    if let dict = entry as? [String: Any] { return dict }
                    if let route = entry as? String, !route.isEmpty {
                        return ["name": route.lowercased(), "route": route]
                    }
                    return nil
                }
            }
        }
        application.trafficLights = trafficLightInset(flag: argument("--traffic-lights"), packaged: packaged["trafficLights"])
        for (flag, key) in [("--width", "width"), ("--height", "height"), ("--min-width", "minWidth"), ("--min-height", "minHeight")] {
            if let value = Double(argument(flag, key: key)), value.isFinite, value > 0 { application.mainWindowOptions[key] = value }
        }
        application.network = CraftMacNetwork(base: api)
        #if DEBUG || CRAFT_TEST_DRIVER
        let testDirectory = argument("--test-dir")
        let resolvedTestDir = !testDirectory.isEmpty ? testDirectory : (ProcessInfo.processInfo.environment["CRAFT_TEST_DIR"] ?? "")
        if !resolvedTestDir.isEmpty { application.testDirectory = URL(fileURLWithPath: resolvedTestDir, isDirectory: true) }
        #endif
        application.updates = packaged["updates"]
        application.prepareUpdater()
        if application.requiresSession { application.authorize() }
        // A menu-bar app opens no window at launch, so its main screen starts when one is asked for.
        if !application.menuBarOnly { application.prepareMainScreen() }
        let app = NSApplication.shared
        app.setActivationPolicy(application.menuBarOnly ? .accessory : .regular); app.delegate = application; app.run()
    }
}
