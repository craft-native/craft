//! The `nativeUI` bridge's action names and capability tables, alone.
//!
//! Split out of `bridge_native_ui.zig` so `capability_registry.zig` can list
//! `nativeUI` capabilities without pulling AppKit / Quick Look Objective-C
//! exports into Linux, Windows, or `-Dbridges=core` builds.

const capabilities = @import("capabilities.zig");

/// Every action `NativeUIBridge.handleMessage` dispatches on.
pub const A = struct {
    pub const create_sidebar = "createSidebar";
    pub const create_spaces_sidebar = "createSpacesSidebar";
    pub const set_spaces = "setSpaces";
    pub const set_active_space = "setActiveSpace";
    pub const add_sidebar_section = "addSidebarSection";
    pub const set_sidebar_sections = "setSidebarSections";
    pub const update_sidebar_item = "updateSidebarItem";
    pub const set_selected_item = "setSelectedItem";
    pub const create_file_browser = "createFileBrowser";
    pub const add_file = "addFile";
    pub const add_files = "addFiles";
    pub const clear_files = "clearFiles";
    pub const create_split_view = "createSplitView";
    pub const destroy_component = "destroyComponent";
    pub const show_context_menu = "showContextMenu";
    pub const show_quick_look = "showQuickLook";
    pub const close_quick_look = "closeQuickLook";
    pub const toggle_quick_look = "toggleQuickLook";
};

/// Capability table for `nativeUI` on macOS (`NativeUIBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.create_sidebar, .reply = .none },
    .{ .name = A.create_spaces_sidebar, .reply = .none },
    .{ .name = A.set_spaces, .reply = .none },
    .{ .name = A.set_active_space, .reply = .none },
    .{ .name = A.add_sidebar_section, .reply = .none },
    .{ .name = A.set_sidebar_sections, .reply = .none },
    .{ .name = A.update_sidebar_item, .reply = .none },
    .{ .name = A.set_selected_item, .reply = .none },
    .{ .name = A.create_file_browser, .reply = .none },
    .{ .name = A.add_file, .reply = .none },
    .{ .name = A.add_files, .reply = .none },
    .{ .name = A.clear_files, .reply = .none },
    .{ .name = A.create_split_view, .reply = .none },
    .{ .name = A.destroy_component, .reply = .none },
    .{ .name = A.show_context_menu, .reply = .result },
    .{ .name = A.show_quick_look, .reply = .none },
    .{ .name = A.close_quick_look, .reply = .none },
    .{ .name = A.toggle_quick_look, .reply = .none },
};

/// Capability table for `nativeUI` on Linux and Windows
/// (`linux_desktop.showContextMenu` / `windows_desktop.queueContextMenu`).
/// Context menus are native; AppKit sidebars, file browser, split view, and
/// Quick Look are macOS-only.
pub const desktop_capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.create_sidebar, .reply = .none, .status = .unavailable, .reason = "native AppKit sidebar is macOS-only" },
    .{ .name = A.create_spaces_sidebar, .reply = .none, .status = .unavailable, .reason = "native AppKit spaces switcher is macOS-only" },
    .{ .name = A.set_spaces, .reply = .none, .status = .unavailable, .reason = "native AppKit spaces switcher is macOS-only" },
    .{ .name = A.set_active_space, .reply = .none, .status = .unavailable, .reason = "native AppKit spaces switcher is macOS-only" },
    .{ .name = A.add_sidebar_section, .reply = .none, .status = .unavailable, .reason = "native AppKit sidebar is macOS-only" },
    .{ .name = A.set_sidebar_sections, .reply = .none, .status = .unavailable, .reason = "native AppKit sidebar is macOS-only" },
    .{ .name = A.update_sidebar_item, .reply = .none, .status = .unavailable, .reason = "native AppKit sidebar is macOS-only" },
    .{ .name = A.set_selected_item, .reply = .none, .status = .unavailable, .reason = "native AppKit sidebar is macOS-only" },
    .{ .name = A.create_file_browser, .reply = .none, .status = .unavailable, .reason = "native AppKit file browser is macOS-only" },
    .{ .name = A.add_file, .reply = .none, .status = .unavailable, .reason = "native AppKit file browser is macOS-only" },
    .{ .name = A.add_files, .reply = .none, .status = .unavailable, .reason = "native AppKit file browser is macOS-only" },
    .{ .name = A.clear_files, .reply = .none, .status = .unavailable, .reason = "native AppKit file browser is macOS-only" },
    .{ .name = A.create_split_view, .reply = .none, .status = .unavailable, .reason = "native AppKit split view is macOS-only" },
    .{ .name = A.destroy_component, .reply = .none, .status = .unavailable, .reason = "native AppKit components are macOS-only" },
    .{ .name = A.show_context_menu, .reply = .result },
    .{ .name = A.show_quick_look, .reply = .none, .status = .unavailable, .reason = "Quick Look preview panel is macOS-only" },
    .{ .name = A.close_quick_look, .reply = .none, .status = .unavailable, .reason = "Quick Look preview panel is macOS-only" },
    .{ .name = A.toggle_quick_look, .reply = .none, .status = .unavailable, .reason = "Quick Look preview panel is macOS-only" },
};
