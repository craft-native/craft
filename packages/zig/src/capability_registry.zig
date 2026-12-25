//! Every namespace the bridge routes, and what craft is willing to claim about it.
//!
//! One row per `t` value in the live dispatch chain in `macos.zig`, which is
//! checked: `test/capabilities_test.zig` fails if the chain gains an arm this
//! file does not list, or lists one the chain does not have.
//!
//! ## Every routed namespace is audited
//!
//! Declaring a namespace binds its dispatch chain to a single action-name table
//! (`pub const A` + `pub const capability_actions`), enforced in both directions
//! by `test/capabilities_test.zig`. Every routed desktop namespace is now either
//! `.declared` or explicitly `.unavailable` / `.unrouted` with a reason, and
//! `max_undeclared == 0` ensures new routed namespaces must be audited when added.

pub const capabilities = @import("capabilities.zig");
const bridge_app = @import("bridge_app.zig");
const bridge_apple_script = @import("bridge_apple_script.zig");
const bridge_audio = @import("bridge_audio.zig");
const bridge_autolaunch = @import("bridge_autolaunch.zig");
const bridge_biometric = @import("bridge_biometric.zig");
const bridge_bluetooth = @import("bridge_bluetooth.zig");
const bridge_bonjour = @import("bridge_bonjour.zig");
const bridge_capabilities = @import("bridge_capabilities.zig");
const bridge_clipboard = @import("bridge_clipboard_actions.zig");
const bridge_continuity_camera = @import("bridge_continuity_camera.zig");
const bridge_coreml = @import("bridge_coreml.zig");
const bridge_crash_reporter = @import("bridge_crash_reporter.zig");
const bridge_dialog = @import("bridge_dialog.zig");
const bridge_file_associations = @import("bridge_file_associations.zig");
const bridge_focus = @import("bridge_focus.zig");
const bridge_fs = @import("bridge_fs.zig");
const bridge_handoff = @import("bridge_handoff.zig");
const bridge_haptics = @import("bridge_haptics.zig");
const bridge_iap = @import("bridge_iap_actions.zig");
const bridge_keychain = @import("bridge_keychain.zig");
const bridge_keystroke_tap = @import("bridge_keystroke_tap.zig");
const bridge_local_server = @import("bridge_local_server.zig");
const bridge_location = @import("bridge_location_actions.zig");
const bridge_log = @import("bridge_log.zig");
const bridge_menu = @import("bridge_menu.zig");
const bridge_menubar = @import("bridge_menubar.zig");
const bridge_midi = @import("bridge_midi.zig");
const bridge_native_ui = @import("bridge_native_ui_actions.zig");
const bridge_network = @import("bridge_network.zig");
const bridge_notification = @import("bridge_notification.zig");
const bridge_pdf = @import("bridge_pdf.zig");
const bridge_permissions = @import("bridge_permissions.zig");
const bridge_power = @import("bridge_power.zig");
const bridge_prefs = @import("bridge_prefs_actions.zig");
const bridge_printing = @import("bridge_printing.zig");
const bridge_screen = @import("bridge_screen_actions.zig");
const bridge_screen_capture = @import("bridge_screen_capture.zig");
const bridge_screen_sharing = @import("bridge_screen_sharing_actions.zig");
const bridge_serial = @import("bridge_serial.zig");
const bridge_service_menu = @import("bridge_service_menu.zig");
const bridge_shell = @import("bridge_shell.zig");
const bridge_shortcuts = @import("bridge_shortcuts.zig");
const bridge_speech = @import("bridge_speech.zig");
const bridge_speech_recognition = @import("bridge_speech_recognition.zig");
const bridge_spotlight = @import("bridge_spotlight.zig");
const bridge_system = @import("bridge_system.zig");
const bridge_tags = @import("bridge_tags.zig");
const bridge_timers = @import("bridge_timers.zig");
const bridge_touchbar = @import("bridge_touchbar.zig");
const bridge_tray = @import("bridge_tray.zig");
const bridge_vision = @import("bridge_vision.zig");
const bridge_window = @import("bridge_window.zig");
const macos_drag_out = @import("macos_drag_out.zig");

pub const registry = [_]capabilities.NamespaceDecl{
    // Implemented and unreachable: bridge_marketplace.zig dispatches eleven
    // actions, and no arm in the dispatch chain routes `marketplace` to it, so
    // no message can arrive. Listed precisely because it is not routed — the
    // alternative is that it stays invisible, which is how it got this way.
    .{
        .name = "marketplace",
        .status = .unrouted,
        .reason = "implemented but not routed: no dispatcher arm sends messages to it",
    },
    .{ .name = "app", .status = .declared, .actions = &bridge_app.capability_actions },
    .{ .name = "appleScript", .status = .declared, .actions = &bridge_apple_script.capability_actions },
    .{ .name = "audio", .status = .declared, .actions = &bridge_audio.capability_actions },
    .{ .name = "autoLaunch", .status = .declared, .actions = &bridge_autolaunch.capability_actions },
    .{ .name = "biometric", .status = .declared, .actions = &bridge_biometric.capability_actions },
    .{ .name = "bluetooth", .status = .declared, .actions = &bridge_bluetooth.capability_actions },
    .{ .name = "bonjour", .status = .declared, .actions = &bridge_bonjour.capability_actions },
    // The introspection namespace itself, so a page can tell "craft is too old
    // to have capabilities" from "capabilities says this is missing".
    .{ .name = "capabilities", .status = .declared, .actions = &bridge_capabilities.capability_actions },
    .{ .name = "clipboard", .status = .declared, .actions = &bridge_clipboard.capability_actions },
    .{ .name = "continuityCamera", .status = .declared, .actions = &bridge_continuity_camera.capability_actions },
    .{ .name = "coreml", .status = .declared, .actions = &bridge_coreml.capability_actions },
    .{ .name = "crashReporter", .status = .declared, .actions = &bridge_crash_reporter.capability_actions },
    .{ .name = "dialog", .status = .declared, .actions = &bridge_dialog.capability_actions },
    .{ .name = "dragOut", .status = .declared, .actions = &macos_drag_out.capability_actions },
    .{ .name = "fileAssociations", .status = .declared, .actions = &bridge_file_associations.capability_actions },
    .{ .name = "focus", .status = .declared, .actions = &bridge_focus.capability_actions },
    .{ .name = "fs", .status = .declared, .actions = &bridge_fs.capability_actions },
    .{ .name = "handoff", .status = .declared, .actions = &bridge_handoff.capability_actions },
    // Declared from its first commit rather than retrofitted: the trackpad
    // half of the haptics API the phones already serve.
    .{ .name = "haptics", .status = .declared, .actions = &bridge_haptics.capability_actions },
    .{ .name = "iap", .status = .declared, .actions = &bridge_iap.capability_actions },
    .{ .name = "keychain", .status = .declared, .actions = &bridge_keychain.capability_actions },
    .{ .name = "keystrokeTap", .status = .declared, .actions = &bridge_keystroke_tap.capability_actions },
    .{ .name = "localServer", .status = .declared, .actions = &bridge_local_server.capability_actions },
    .{ .name = "location", .status = .declared, .actions = &bridge_location.capability_actions },
    .{ .name = "log", .status = .declared, .actions = &bridge_log.capability_actions },
    .{ .name = "menu", .status = .declared, .actions = &bridge_menu.capability_actions },
    .{ .name = "menubarCollapse", .status = .declared, .actions = &bridge_menubar.capability_actions },
    .{ .name = "midi", .status = .declared, .actions = &bridge_midi.capability_actions },
    .{ .name = "nativeUI", .status = .declared, .actions = &bridge_native_ui.capability_actions },
    .{ .name = "network", .status = .declared, .actions = &bridge_network.capability_actions },
    .{ .name = "notification", .status = .declared, .actions = &bridge_notification.capability_actions },
    .{ .name = "pdf", .status = .declared, .actions = &bridge_pdf.capability_actions },
    .{ .name = "permissions", .status = .declared, .actions = &bridge_permissions.capability_actions },
    .{ .name = "power", .status = .declared, .actions = &bridge_power.capability_actions },
    .{ .name = "prefs", .status = .declared, .actions = &bridge_prefs.capability_actions },
    .{ .name = "printing", .status = .declared, .actions = &bridge_printing.capability_actions },
    .{ .name = "screen", .status = .declared, .actions = &bridge_screen.capability_actions },
    .{ .name = "screenCapture", .status = .declared, .actions = &bridge_screen_capture.capability_actions },
    .{ .name = "screenSharing", .status = .declared, .actions = &bridge_screen_sharing.capability_actions },
    .{ .name = "serial", .status = .declared, .actions = &bridge_serial.capability_actions },
    .{ .name = "serviceMenu", .status = .declared, .actions = &bridge_service_menu.capability_actions },
    .{ .name = "shell", .status = .declared, .actions = &bridge_shell.capability_actions },
    .{ .name = "shortcuts", .status = .declared, .actions = &bridge_shortcuts.capability_actions },
    .{ .name = "speech", .status = .declared, .actions = &bridge_speech.capability_actions },
    .{ .name = "speechRecognition", .status = .declared, .actions = &bridge_speech_recognition.capability_actions },
    .{ .name = "spotlight", .status = .declared, .actions = &bridge_spotlight.capability_actions },
    .{ .name = "system", .status = .declared, .actions = &bridge_system.capability_actions },
    .{ .name = "tags", .status = .declared, .actions = &bridge_tags.capability_actions },
    .{ .name = "timers", .status = .declared, .actions = &bridge_timers.capability_actions },
    .{ .name = "touchbar", .status = .declared, .actions = &bridge_touchbar.capability_actions },
    .{ .name = "tray", .status = .declared, .actions = &bridge_tray.capability_actions },
    .{ .name = "updater", .status = .unavailable, .reason = "the Sparkle framework is not linked into this build, so every updater call reaches a null SUUpdater" },
    .{ .name = "vision", .status = .declared, .actions = &bridge_vision.capability_actions },
    .{ .name = "window", .status = .declared, .actions = &bridge_window.capability_actions },
};

/// Actions served by `app` on Linux and Windows (`handleDesktopAction`).
const desktop_app_actions = [_]capabilities.ActionDecl{
    .{ .name = bridge_app.A.quit, .reply = .none },
    .{ .name = bridge_app.A.relaunch, .reply = .none },
};

/// Actions served by `clipboard` on Linux and Windows (`handleDesktopText`).
const desktop_clipboard_actions = [_]capabilities.ActionDecl{
    .{ .name = bridge_clipboard.A.write_text, .reply = .none },
    .{ .name = bridge_clipboard.A.read_text, .reply = .result },
};

/// Actions served by `tray` on Linux and Windows (`bridge_tray.zig`).
/// Dock tile badges are macOS-only, so `setBadge` is reported unavailable
/// rather than overclaimed on Linux/Windows.
const desktop_tray_actions = [_]capabilities.ActionDecl{
    .{ .name = bridge_tray.A.set_title, .reply = .none },
    .{ .name = bridge_tray.A.get_state, .reply = .result },
    .{ .name = bridge_tray.A.set_tooltip, .reply = .none },
    .{ .name = bridge_tray.A.set_menu, .reply = .none },
    .{ .name = bridge_tray.A.poll_actions, .reply = .none },
    .{ .name = bridge_tray.A.hide, .reply = .none },
    .{ .name = bridge_tray.A.show, .reply = .none },
    .{ .name = bridge_tray.A.set_icon, .reply = .none },
    .{
        .name = bridge_tray.A.set_badge,
        .reply = .none,
        .status = .unavailable,
        .reason = "dock badge is macOS-only",
    },
    .{
        .name = "destroy",
        .reply = .none,
        .status = .unavailable,
        .reason = "not implemented; call craft.tray.hide() instead",
    },
};

/// Action served by `fileDrop` on Windows (`windows_desktop.deliverFileDrop`).
/// WebView2 hands dropped `File` objects to the host over this bridge so
/// native can resolve their filesystem paths and emit `craft:fileDrop`.
const windows_file_drop_actions = [_]capabilities.ActionDecl{
    .{ .name = "files", .reply = .none },
};

/// Namespaces routed by `linux.zig` (`onScriptMessage` + `handleDesktopAction`).
pub const linux_registry = [_]capabilities.NamespaceDecl{
    .{ .name = "app", .status = .declared, .actions = &desktop_app_actions },
    .{ .name = "autoLaunch", .status = .declared, .actions = &bridge_autolaunch.capability_actions },
    .{ .name = "capabilities", .status = .declared, .actions = &bridge_capabilities.capability_actions },
    .{ .name = "clipboard", .status = .declared, .actions = &desktop_clipboard_actions },
    .{ .name = "dialog", .status = .declared, .actions = &bridge_dialog.desktop_capability_actions },
    .{ .name = "fs", .status = .declared, .actions = &bridge_fs.desktop_capability_actions },
    .{ .name = "log", .status = .declared, .actions = &bridge_log.capability_actions },
    .{ .name = "menu", .status = .declared, .actions = &bridge_menu.desktop_capability_actions },
    .{ .name = "nativeUI", .status = .declared, .actions = &bridge_native_ui.desktop_capability_actions },
    .{ .name = "notification", .status = .declared, .actions = &bridge_notification.desktop_capability_actions },
    .{ .name = "prefs", .status = .declared, .actions = &bridge_prefs.capability_actions },
    .{ .name = "shell", .status = .declared, .actions = &bridge_shell.capability_actions },
    .{ .name = "timers", .status = .declared, .actions = &bridge_timers.capability_actions },
    .{ .name = "tray", .status = .declared, .actions = &desktop_tray_actions },
    .{ .name = "window", .status = .declared, .actions = &bridge_window.desktop_capability_actions },
};

/// Namespaces routed by `windows.zig` (`WebMessageReceivedHandler.invoke` + `handleDesktopAction`).
pub const windows_registry = [_]capabilities.NamespaceDecl{
    .{ .name = "app", .status = .declared, .actions = &desktop_app_actions },
    .{ .name = "autoLaunch", .status = .declared, .actions = &bridge_autolaunch.capability_actions },
    .{ .name = "capabilities", .status = .declared, .actions = &bridge_capabilities.capability_actions },
    .{ .name = "clipboard", .status = .declared, .actions = &desktop_clipboard_actions },
    .{ .name = "dialog", .status = .declared, .actions = &bridge_dialog.desktop_capability_actions },
    .{ .name = "fileDrop", .status = .declared, .actions = &windows_file_drop_actions },
    .{ .name = "fs", .status = .declared, .actions = &bridge_fs.desktop_capability_actions },
    .{ .name = "log", .status = .declared, .actions = &bridge_log.capability_actions },
    .{ .name = "menu", .status = .declared, .actions = &bridge_menu.desktop_capability_actions },
    .{ .name = "nativeUI", .status = .declared, .actions = &bridge_native_ui.desktop_capability_actions },
    .{ .name = "notification", .status = .declared, .actions = &bridge_notification.desktop_capability_actions },
    .{ .name = "prefs", .status = .declared, .actions = &bridge_prefs.capability_actions },
    .{ .name = "shell", .status = .declared, .actions = &bridge_shell.capability_actions },
    .{ .name = "timers", .status = .declared, .actions = &bridge_timers.capability_actions },
    .{ .name = "tray", .status = .declared, .actions = &desktop_tray_actions },
    .{ .name = "window", .status = .declared, .actions = &bridge_window.desktop_capability_actions },
};

pub fn registryFor(os: @import("std").Target.Os.Tag) []const capabilities.NamespaceDecl {
    return switch (os) {
        .linux => &linux_registry,
        .windows => &windows_registry,
        else => &registry,
    };
}

/// Rendered for `craft.capabilities()` on a specific host OS. Caller frees.
pub fn manifestJsonFor(gpa: @import("std").mem.Allocator, os: @import("std").Target.Os.Tag) ![]u8 {
    return capabilities.buildManifest(gpa, registryFor(os));
}

/// Rendered for `craft.capabilities()`. Caller frees.
pub fn manifestJson(gpa: @import("std").mem.Allocator) ![]u8 {
    return manifestJsonFor(gpa, @import("builtin").os.tag);
}
