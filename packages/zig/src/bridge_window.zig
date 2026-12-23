const std = @import("std");
const builtin = @import("builtin");
const color_parse = @import("color.zig");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const logging = @import("logging.zig");
const json_utils = @import("json_utils.zig");
const window_context = @import("window_context.zig");
const window_registry = @import("window_registry.zig");
const window_parent_options = @import("window_parent_options.zig");

const BridgeError = bridge_error.BridgeError;
const log = logging.window;

/// Every action `WindowBridge.handleMessageWithData` dispatches on.
pub const A = struct {
    pub const show = "show";
    pub const hide = "hide";
    pub const toggle = "toggle";
    pub const focus = "focus";
    pub const blur = "blur";
    pub const minimize = "minimize";
    pub const maximize = "maximize";
    pub const unmaximize = "unmaximize";
    pub const restore = "restore";
    pub const close = "close";
    pub const destroy = "destroy";
    pub const center = "center";
    pub const toggle_fullscreen = "toggleFullscreen";
    pub const set_fullscreen = "setFullscreen";
    pub const set_size = "setSize";
    pub const set_position = "setPosition";
    pub const move_by = "moveBy";
    pub const set_bounds = "setBounds";
    pub const set_title = "setTitle";
    pub const get_title = "getTitle";
    pub const get_size = "getSize";
    pub const get_position = "getPosition";
    pub const get_bounds = "getBounds";
    pub const is_always_on_top = "isAlwaysOnTop";
    pub const is_resizable = "isResizable";
    pub const is_movable = "isMovable";
    pub const get_opacity = "getOpacity";
    pub const get_state = "getState";
    pub const get_focused = "getFocused";
    pub const load_html = "loadHTML";
    pub const load_url = "loadURL";
    pub const reload = "reload";
    pub const execute_javascript = "executeJavaScript";
    pub const set_appearance = "setAppearance";
    pub const set_vibrancy = "setVibrancy";
    pub const set_web_sidebar_collapsed = "setWebSidebarCollapsed";
    pub const set_always_on_top = "setAlwaysOnTop";
    pub const set_ignores_mouse_events = "setIgnoresMouseEvents";
    pub const set_opacity = "setOpacity";
    pub const set_resizable = "setResizable";
    pub const set_background_color = "setBackgroundColor";
    pub const set_min_size = "setMinSize";
    pub const set_minimum_size = "setMinimumSize";
    pub const set_max_size = "setMaxSize";
    pub const set_maximum_size = "setMaximumSize";
    pub const set_movable = "setMovable";
    pub const start_drag = "startDrag";
    pub const set_drag_regions = "setDragRegions";
    pub const set_has_shadow = "setHasShadow";
    pub const set_window_level = "setWindowLevel";
    pub const set_aspect_ratio = "setAspectRatio";
    pub const flash_frame = "flashFrame";
    pub const set_progress_bar = "setProgressBar";
    pub const set_toolbar = "setToolbar";
    pub const set_toolbar_selected_item = "setToolbarSelectedItem";
    pub const show_popover = "showPopover";
    pub const close_popover = "closePopover";
    pub const open_native_settings = "openNativeSettings";
    pub const update_native_settings = "updateNativeSettings";
    pub const close_native_settings = "closeNativeSettings";
    pub const open = "open";
    pub const create = "create";
    pub const open_external = "openExternal";
    pub const remove_data_store = "removeDataStore";
};

/// Capability table for `window` on macOS (`WindowBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.show, .reply = .none },
    .{ .name = A.hide, .reply = .none },
    .{ .name = A.toggle, .reply = .none },
    .{ .name = A.focus, .reply = .none },
    .{ .name = A.blur, .reply = .none },
    .{ .name = A.minimize, .reply = .none },
    .{ .name = A.maximize, .reply = .none },
    .{ .name = A.unmaximize, .reply = .none },
    .{ .name = A.restore, .reply = .none },
    .{ .name = A.close, .reply = .none },
    .{ .name = A.destroy, .reply = .none },
    .{ .name = A.center, .reply = .none },
    .{ .name = A.toggle_fullscreen, .reply = .none },
    .{ .name = A.set_fullscreen, .reply = .none },
    .{ .name = A.set_size, .reply = .none },
    .{ .name = A.set_position, .reply = .none },
    .{ .name = A.move_by, .reply = .none },
    .{ .name = A.set_bounds, .reply = .none },
    .{ .name = A.set_title, .reply = .none },
    .{ .name = A.get_title, .reply = .result },
    .{ .name = A.get_size, .reply = .result },
    .{ .name = A.get_position, .reply = .result },
    .{ .name = A.get_bounds, .reply = .result },
    .{ .name = A.is_always_on_top, .reply = .result },
    .{ .name = A.is_resizable, .reply = .result },
    .{ .name = A.is_movable, .reply = .result },
    .{ .name = A.get_opacity, .reply = .result },
    .{ .name = A.get_state, .reply = .result },
    .{ .name = A.get_focused, .reply = .result },
    .{ .name = A.load_html, .reply = .none },
    .{ .name = A.load_url, .reply = .none },
    .{ .name = A.reload, .reply = .none },
    .{ .name = A.execute_javascript, .reply = .result },
    .{ .name = A.set_appearance, .reply = .none },
    .{ .name = A.set_vibrancy, .reply = .none },
    .{ .name = A.set_web_sidebar_collapsed, .reply = .none },
    .{ .name = A.set_always_on_top, .reply = .none },
    .{ .name = A.set_ignores_mouse_events, .reply = .none },
    .{ .name = A.set_opacity, .reply = .none },
    .{ .name = A.set_resizable, .reply = .none },
    .{ .name = A.set_background_color, .reply = .none },
    .{ .name = A.set_min_size, .reply = .none },
    .{ .name = A.set_minimum_size, .reply = .none },
    .{ .name = A.set_max_size, .reply = .none },
    .{ .name = A.set_maximum_size, .reply = .none },
    .{ .name = A.set_movable, .reply = .none },
    .{ .name = A.start_drag, .reply = .none },
    .{ .name = A.set_drag_regions, .reply = .none },
    .{ .name = A.set_has_shadow, .reply = .none },
    .{ .name = A.set_window_level, .reply = .none },
    .{ .name = A.set_aspect_ratio, .reply = .none },
    .{ .name = A.flash_frame, .reply = .none },
    .{ .name = A.set_progress_bar, .reply = .none },
    .{ .name = A.set_toolbar, .reply = .none },
    .{ .name = A.set_toolbar_selected_item, .reply = .result },
    .{ .name = A.show_popover, .reply = .result },
    .{ .name = A.close_popover, .reply = .result },
    .{ .name = A.open_native_settings, .reply = .result },
    .{ .name = A.update_native_settings, .reply = .result },
    .{ .name = A.close_native_settings, .reply = .result },
    .{ .name = A.open, .reply = .result },
    .{ .name = A.create, .reply = .result },
    .{ .name = A.open_external, .reply = .result },
    .{ .name = A.remove_data_store, .reply = .result },
};

/// Capability table for `window` on Linux and Windows (`handleWindowAction`).
/// Portable geometry, lifecycle, drag-region, data-store, and eval controls are
/// live; AppKit-specific chrome, vibrancy, toolbar, popover, and native
/// Settings actions are reported unavailable.
pub const desktop_capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.show, .reply = .none },
    .{ .name = A.hide, .reply = .none },
    .{ .name = A.toggle, .reply = .none },
    .{ .name = A.focus, .reply = .none },
    .{ .name = A.blur, .reply = .none, .status = .unavailable, .reason = "programmatic window blur is macOS-only" },
    .{ .name = A.minimize, .reply = .none },
    .{ .name = A.maximize, .reply = .none },
    .{ .name = A.unmaximize, .reply = .none },
    .{ .name = A.restore, .reply = .none },
    .{ .name = A.close, .reply = .none },
    .{ .name = A.destroy, .reply = .none },
    .{ .name = A.center, .reply = .none },
    .{ .name = A.toggle_fullscreen, .reply = .none },
    .{ .name = A.set_fullscreen, .reply = .none },
    .{ .name = A.set_size, .reply = .none },
    .{ .name = A.set_position, .reply = .none },
    .{ .name = A.move_by, .reply = .none },
    .{ .name = A.set_bounds, .reply = .none },
    .{ .name = A.set_title, .reply = .none },
    .{ .name = A.get_title, .reply = .result },
    .{ .name = A.get_size, .reply = .result },
    .{ .name = A.get_position, .reply = .result },
    .{ .name = A.get_bounds, .reply = .result },
    .{ .name = A.is_always_on_top, .reply = .result },
    .{ .name = A.is_resizable, .reply = .result },
    .{ .name = A.is_movable, .reply = .result, .status = .unavailable, .reason = "window movability controls are macOS-only" },
    .{ .name = A.get_opacity, .reply = .result, .status = .unavailable, .reason = "window opacity controls are macOS-only" },
    .{ .name = A.get_state, .reply = .result },
    .{ .name = A.get_focused, .reply = .result },
    .{ .name = A.load_html, .reply = .none },
    .{ .name = A.load_url, .reply = .none },
    .{ .name = A.reload, .reply = .none },
    .{ .name = A.execute_javascript, .reply = .result },
    .{ .name = A.set_appearance, .reply = .none, .status = .unavailable, .reason = "per-window appearance override is macOS-only" },
    .{ .name = A.set_vibrancy, .reply = .none, .status = .unavailable, .reason = "NSVisualEffectView vibrancy is macOS-only" },
    .{ .name = A.set_web_sidebar_collapsed, .reply = .none, .status = .unavailable, .reason = "native sidebar collapse is macOS-only" },
    .{ .name = A.set_always_on_top, .reply = .none },
    .{ .name = A.set_opacity, .reply = .none, .status = .unavailable, .reason = "window opacity controls are macOS-only" },
    .{ .name = A.set_resizable, .reply = .none },
    .{ .name = A.set_background_color, .reply = .none, .status = .unavailable, .reason = "native window background color override is macOS-only" },
    .{ .name = A.set_min_size, .reply = .none },
    .{ .name = A.set_minimum_size, .reply = .none },
    .{ .name = A.set_max_size, .reply = .none },
    .{ .name = A.set_maximum_size, .reply = .none },
    .{ .name = A.set_movable, .reply = .none, .status = .unavailable, .reason = "window movability controls are macOS-only" },
    .{ .name = A.start_drag, .reply = .none },
    .{ .name = A.set_drag_regions, .reply = .none },
    .{ .name = A.set_has_shadow, .reply = .none, .status = .unavailable, .reason = "window shadow toggle is macOS-only" },
    .{ .name = A.set_window_level, .reply = .none, .status = .unavailable, .reason = "AppKit window levels are macOS-only" },
    .{ .name = A.set_aspect_ratio, .reply = .none, .status = .unavailable, .reason = "window aspect ratio lock is macOS-only" },
    .{ .name = A.flash_frame, .reply = .none },
    .{ .name = A.set_progress_bar, .reply = .none, .status = .unavailable, .reason = "Dock icon progress bar is macOS-only" },
    .{ .name = A.set_toolbar, .reply = .none, .status = .unavailable, .reason = "native NSToolbar is macOS-only" },
    .{ .name = A.set_toolbar_selected_item, .reply = .result, .status = .unavailable, .reason = "native NSToolbar is macOS-only" },
    .{ .name = A.show_popover, .reply = .result, .status = .unavailable, .reason = "native NSPopover is macOS-only" },
    .{ .name = A.close_popover, .reply = .result, .status = .unavailable, .reason = "native NSPopover is macOS-only" },
    .{ .name = A.open_native_settings, .reply = .result, .status = .unavailable, .reason = "native AppKit Settings window is macOS-only" },
    .{ .name = A.update_native_settings, .reply = .result, .status = .unavailable, .reason = "native AppKit Settings window is macOS-only" },
    .{ .name = A.close_native_settings, .reply = .result, .status = .unavailable, .reason = "native AppKit Settings window is macOS-only" },
    .{ .name = A.open, .reply = .result },
    .{ .name = A.create, .reply = .result },
    .{ .name = A.open_external, .reply = .result, .status = .unavailable, .reason = "untrusted isolated external child windows are macOS-only" },
    .{ .name = A.remove_data_store, .reply = .result },
};

fn formatOpenResult(allocator: std.mem.Allocator, name: []const u8) ![]u8 {
    var json: std.ArrayListUnmanaged(u8) = .empty;
    errdefer json.deinit(allocator);

    try json.appendSlice(allocator, "{\"name\":\"");
    try bridge_error.appendJsonEscaped(allocator, &json, name);
    try json.appendSlice(allocator, "\"}");
    return json.toOwnedSlice(allocator);
}

/// Read a title as JSON text before it crosses AppKit's NUL-terminated string
/// boundary. The caller owns the returned buffer.
fn parseWindowTitle(allocator: std.mem.Allocator, data: []const u8) BridgeError![]u8 {
    const decoded = json_utils.getStringDecoded(allocator, data, "title") catch
        return BridgeError.InvalidJSON;
    const title = decoded orelse return BridgeError.InvalidJSON;
    errdefer allocator.free(title);
    if (std.mem.indexOfScalar(u8, title, 0) != null)
        return BridgeError.InvalidParameter;
    return title;
}

/// Parse the SDK's `value` spelling and retain the older `opacity` spelling
/// for raw bridge callers. JSON numbers may use signs and exponents; scanning
/// only digits and `.` turns `1e-7` into `1`.
fn parseOpacity(data: ?[]const u8) BridgeError!f64 {
    const json_data = data orelse return 1.0;
    const value = json_utils.getFloat(f64, json_data, "value") orelse
        json_utils.getFloat(f64, json_data, "opacity") orelse
        return BridgeError.InvalidParameter;
    if (!std.math.isFinite(value)) return BridgeError.InvalidParameter;
    return @max(0.0, @min(1.0, value));
}

/// Resolve the public vibrancy vocabulary to `NSVisualEffectMaterial` values.
/// `null` means remove the effect. These numbers come from AppKit's
/// `NSVisualEffectView.h`; they are not sequential after `sidebar`.
fn parseVibrancyMaterial(allocator: std.mem.Allocator, data: ?[]const u8) BridgeError!?c_long {
    const json_data = data orelse return null;
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_data, .{}) catch
        return BridgeError.InvalidJSON;
    defer parsed.deinit();
    if (parsed.value != .object) return BridgeError.InvalidJSON;

    const value = parsed.value.object.get("material") orelse
        parsed.value.object.get("vibrancy") orelse
        return null;
    if (value == .null) return null;
    if (value != .string) return BridgeError.InvalidParameter;

    const name = value.string;
    if (name.len == 0 or std.mem.eql(u8, name, "none") or std.mem.eql(u8, name, "null"))
        return null;

    const materials = [_]struct { name: []const u8, value: c_long }{
        .{ .name = "appearance-based", .value = 0 },
        .{ .name = "light", .value = 1 },
        .{ .name = "dark", .value = 2 },
        .{ .name = "titlebar", .value = 3 },
        .{ .name = "selection", .value = 4 },
        .{ .name = "menu", .value = 5 },
        .{ .name = "popover", .value = 6 },
        .{ .name = "sidebar", .value = 7 },
        .{ .name = "header", .value = 10 },
        .{ .name = "sheet", .value = 11 },
        .{ .name = "window", .value = 12 },
        .{ .name = "hud", .value = 13 },
        .{ .name = "fullscreen-ui", .value = 15 },
        .{ .name = "tooltip", .value = 17 },
        .{ .name = "content", .value = 18 },
        .{ .name = "under-window", .value = 21 },
        .{ .name = "under-page", .value = 22 },
    };
    for (materials) |material| {
        if (std.mem.eql(u8, name, material.name)) return material.value;
    }
    return BridgeError.InvalidParameter;
}

/// Bridge handler for window control messages from JavaScript
pub const WindowBridge = struct {
    allocator: std.mem.Allocator,
    window_handle: ?*anyopaque = null,
    webview_handle: ?*anyopaque = null,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
        };
    }

    pub fn setWindowHandle(self: *Self, handle: *anyopaque) void {
        // This is the fallback for native calls with no authenticated message
        // sender. Every runtime-created window reuses the global bridge and
        // runs setup again; replacing the fallback there made menu actions
        // target the newest child instead of the primary window.
        if (self.window_handle == null) self.window_handle = handle;
    }

    pub fn setWebViewHandle(self: *Self, handle: *anyopaque) void {
        if (self.webview_handle == null) self.webview_handle = handle;
    }

    /// Handle window-related messages from JavaScript
    /// action: the action name, data: optional JSON data string
    pub fn handleMessage(self: *Self, action: []const u8) !void {
        self.handleMessageWithDataReporting(action, null);
    }

    /// Dispatch a payload-bearing message and settle a requesting page with a
    /// correlated bridge error instead of leaving its Promise to time out.
    pub fn handleMessageWithDataReporting(self: *Self, action: []const u8, data: ?[]const u8) void {
        self.handleMessageWithData(action, data) catch |err| self.reportError(action, err);
    }

    /// Report error to JavaScript and log
    fn reportError(self: *Self, action: []const u8, err: anyerror) void {
        const bridge_err: BridgeError = switch (err) {
            BridgeError.WindowHandleNotSet => BridgeError.WindowHandleNotSet,
            BridgeError.WebViewHandleNotSet => BridgeError.WebViewHandleNotSet,
            BridgeError.MissingData => BridgeError.MissingData,
            BridgeError.InvalidJSON => BridgeError.InvalidJSON,
            BridgeError.InvalidParameter => BridgeError.InvalidParameter,
            BridgeError.PlatformNotSupported => BridgeError.PlatformNotSupported,
            BridgeError.Busy => BridgeError.Busy,
            else => BridgeError.NativeCallFailed,
        };
        bridge_error.sendErrorToJS(self.allocator, action, bridge_err);
    }

    pub fn handleMessageWithData(self: *Self, action: []const u8, data: ?[]const u8) !void {
        if (std.mem.eql(u8, action, A.show)) {
            try self.show(data);
        } else if (std.mem.eql(u8, action, A.hide)) {
            try self.hide(data);
        } else if (std.mem.eql(u8, action, A.toggle)) {
            try self.toggle(data);
        } else if (std.mem.eql(u8, action, A.focus)) {
            try self.focus(data);
        } else if (std.mem.eql(u8, action, A.blur)) {
            try self.blur(data);
        } else if (std.mem.eql(u8, action, A.minimize)) {
            try self.minimize(data);
        } else if (std.mem.eql(u8, action, A.maximize)) {
            try self.maximize(data);
        } else if (std.mem.eql(u8, action, A.unmaximize)) {
            try self.unmaximize(data);
        } else if (std.mem.eql(u8, action, A.restore)) {
            try self.restore(data);
        } else if (std.mem.eql(u8, action, A.close)) {
            try self.close(data);
        } else if (std.mem.eql(u8, action, A.destroy)) {
            try self.destroy(data);
        } else if (std.mem.eql(u8, action, A.center)) {
            try self.center(data);
        } else if (std.mem.eql(u8, action, A.toggle_fullscreen)) {
            try self.toggleFullscreen(data);
        } else if (std.mem.eql(u8, action, A.set_fullscreen)) {
            try self.setFullscreen(data);
        } else if (std.mem.eql(u8, action, A.set_size)) {
            try self.setSize(data);
        } else if (std.mem.eql(u8, action, A.set_position)) {
            try self.setPosition(data);
        } else if (std.mem.eql(u8, action, A.move_by)) {
            try self.moveBy(data);
        } else if (std.mem.eql(u8, action, A.set_bounds)) {
            try self.setBounds(data);
        } else if (std.mem.eql(u8, action, A.set_title)) {
            try self.setTitle(data);
        } else if (std.mem.eql(u8, action, A.get_title)) {
            try self.getTitle(data);
        } else if (std.mem.eql(u8, action, A.get_size)) {
            try self.getSize(data);
        } else if (std.mem.eql(u8, action, A.get_position)) {
            try self.getPosition(data);
        } else if (std.mem.eql(u8, action, A.get_bounds)) {
            try self.getBounds(data);
        } else if (std.mem.eql(u8, action, A.is_always_on_top)) {
            try self.isAlwaysOnTop(data);
        } else if (std.mem.eql(u8, action, A.is_resizable)) {
            try self.isResizable(data);
        } else if (std.mem.eql(u8, action, A.is_movable)) {
            try self.isMovable(data);
        } else if (std.mem.eql(u8, action, A.get_opacity)) {
            try self.getOpacity(data);
        } else if (std.mem.eql(u8, action, A.get_state)) {
            try self.getState(data);
        } else if (std.mem.eql(u8, action, A.get_focused)) {
            try self.getFocused();
        } else if (std.mem.eql(u8, action, A.load_html)) {
            try self.loadHTML(data);
        } else if (std.mem.eql(u8, action, A.load_url)) {
            try self.loadURL(data);
        } else if (std.mem.eql(u8, action, A.reload)) {
            try self.reload(data);
        } else if (std.mem.eql(u8, action, A.execute_javascript)) {
            try self.executeJavaScript(data);
        } else if (std.mem.eql(u8, action, A.set_appearance)) {
            try self.setAppearance(data);
        } else if (std.mem.eql(u8, action, A.set_vibrancy)) {
            try self.setVibrancy(data);
        } else if (std.mem.eql(u8, action, A.set_web_sidebar_collapsed)) {
            try self.setWebSidebarCollapsed(data);
        } else if (std.mem.eql(u8, action, A.set_always_on_top)) {
            try self.setAlwaysOnTop(data);
        } else if (std.mem.eql(u8, action, A.set_ignores_mouse_events)) {
            try self.setIgnoresMouseEvents(data);
        } else if (std.mem.eql(u8, action, A.set_opacity)) {
            try self.setOpacity(data);
        } else if (std.mem.eql(u8, action, A.set_resizable)) {
            try self.setResizable(data);
        } else if (std.mem.eql(u8, action, A.set_background_color)) {
            try self.setBackgroundColor(data);
        } else if (std.mem.eql(u8, action, A.set_min_size) or std.mem.eql(u8, action, A.set_minimum_size)) {
            try self.setMinSize(data);
        } else if (std.mem.eql(u8, action, A.set_max_size) or std.mem.eql(u8, action, A.set_maximum_size)) {
            try self.setMaxSize(data);
        } else if (std.mem.eql(u8, action, A.set_movable)) {
            try self.setMovable(data);
        } else if (std.mem.eql(u8, action, A.start_drag)) {
            try self.startDrag(data);
        } else if (std.mem.eql(u8, action, A.set_drag_regions)) {
            try self.setDragRegions(data);
        } else if (std.mem.eql(u8, action, A.set_has_shadow)) {
            try self.setHasShadow(data);
        } else if (std.mem.eql(u8, action, A.set_window_level)) {
            try self.setWindowLevel(data);
        } else if (std.mem.eql(u8, action, A.set_aspect_ratio)) {
            try self.setAspectRatio(data);
        } else if (std.mem.eql(u8, action, A.flash_frame)) {
            try self.flashFrame(data);
        } else if (std.mem.eql(u8, action, A.set_progress_bar)) {
            try self.setProgressBar(data);
        } else if (std.mem.eql(u8, action, A.set_toolbar)) {
            try self.setToolbar(data);
        } else if (std.mem.eql(u8, action, A.set_toolbar_selected_item)) {
            try self.setToolbarSelectedItem(data);
        } else if (std.mem.eql(u8, action, A.show_popover)) {
            try self.showPopover(data);
        } else if (std.mem.eql(u8, action, A.close_popover)) {
            try self.closePopover(data);
        } else if (std.mem.eql(u8, action, A.open_native_settings)) {
            try self.openNativeSettings(data);
        } else if (std.mem.eql(u8, action, A.update_native_settings)) {
            try self.updateNativeSettings(data);
        } else if (std.mem.eql(u8, action, A.close_native_settings)) {
            try self.closeNativeSettings(data);
        } else if (std.mem.eql(u8, action, A.open) or std.mem.eql(u8, action, A.create)) {
            // `create` is what the TypeScript SDK's `windows.create()` has
            // always sent, to a host that had no handler for it. Same action.
            try self.open(data, false);
        } else if (std.mem.eql(u8, action, A.open_external)) {
            try self.open(data, true);
        } else if (std.mem.eql(u8, action, A.remove_data_store)) {
            try self.removeDataStore(data);
        } else {
            return BridgeError.UnknownAction;
        }
    }

    /// The window this action applies to.
    ///
    /// The window the message came from, when there is one — the dispatcher
    /// reads it off the `WKScriptMessage`, so it is the sender's own window
    /// and not something the page asserts. `self.window_handle` is the window
    /// craft was started with, and stays the answer for everything that does
    /// not arrive as a message: a menu item, a native callback, an app that
    /// only ever has one window.
    ///
    /// Before this, every action used that one handle. With a second window
    /// open, `craft.window.close()` from the Settings page closed the main
    /// window — the bridge had no way of knowing who was asking.
    fn requireWindowHandle(self: *Self, data: ?[]const u8) BridgeError!*anyopaque {
        if (data) |json_data| {
            const decoded_name = json_utils.getStringDecoded(self.allocator, json_data, "windowId") catch
                return BridgeError.InvalidParameter;
            defer if (decoded_name) |name| self.allocator.free(name);
            if (decoded_name) |name| {
                // `main` means "the page this SDK instance is running in".
                // Every page constructs its local WindowManager that way, so
                // resolving it through the registry would incorrectly send a
                // child page back to the process's first window.
                if (!std.mem.eql(u8, name, "main")) {
                    const named = window_registry.byName(name) orelse
                        return BridgeError.InvalidParameter;
                    return @ptrFromInt(named);
                }
            }
        }
        if (window_context.current()) |sender| {
            return @ptrFromInt(sender);
        }
        return self.window_handle orelse BridgeError.WindowHandleNotSet;
    }

    /// The webview this action applies to.
    ///
    /// Exactly parallel to `requireWindowHandle`: a page-driven action belongs
    /// to the webview that posted it. The stored handle is only the fallback
    /// for native callers and the original single-window path. Without the
    /// sender context, `reload()` in a secondary window reloads whichever
    /// webview happened to initialise the process-global bridge first.
    fn requireWebViewHandle(self: *Self, data: ?[]const u8) BridgeError!*anyopaque {
        if (data) |json_data| {
            const decoded_name = json_utils.getStringDecoded(self.allocator, json_data, "windowId") catch
                return BridgeError.InvalidParameter;
            defer if (decoded_name) |name| self.allocator.free(name);
            if (decoded_name) |name| {
                if (!std.mem.eql(u8, name, "main")) {
                    const window = window_registry.byName(name) orelse
                        return BridgeError.InvalidParameter;
                    if (builtin.os.tag == .macos) {
                        const macos = @import("macos.zig");
                        const maybe_webview = macos.webViewForWindow(@ptrFromInt(window)) orelse
                            return BridgeError.WebViewHandleNotSet;
                        const webview = maybe_webview orelse
                            return BridgeError.WebViewHandleNotSet;
                        return webview;
                    }
                    return BridgeError.WebViewHandleNotSet;
                }
            }
        }
        if (window_context.currentWebView()) |sender| {
            return @ptrFromInt(sender);
        }
        return self.webview_handle orelse BridgeError.WebViewHandleNotSet;
    }

    /// Open a second window, or bring forward the one already open by that name.
    ///
    /// The name is the argument that matters. Craft's window actions have
    /// always addressed "the" window, which is why this action did not exist:
    /// a page could not have said which of two windows it meant. Naming the
    /// window at the moment it is opened answers that for the only caller that
    /// needs to — the one that opens it — and makes a second `open` idempotent
    /// rather than a second window, which is what every Mac app's Cmd+, does.
    ///
    /// Style is the same vocabulary the CLI takes, so a window opened from the
    /// page can be the same kind of window as the one craft was started with:
    /// hidden titlebar, a native material behind the sidebar span or the whole
    /// view. Without that a Settings window would be the one surface in the
    /// app sitting on plain white.
    fn open(self: *Self, data: ?[]const u8, untrusted_content: bool) !void {
        const json_data = data orelse return BridgeError.MissingData;

        // `id` is what the TypeScript SDK calls it; `name` is what it is.
        const explicit_name = json_utils.getStringDecoded(self.allocator, json_data, "name") catch
            return BridgeError.InvalidJSON;
        defer if (explicit_name) |value| self.allocator.free(value);
        const fallback_id = if (explicit_name == null)
            json_utils.getStringDecoded(self.allocator, json_data, "id") catch
                return BridgeError.InvalidJSON
        else
            null;
        defer if (fallback_id) |value| self.allocator.free(value);
        const name = explicit_name orelse fallback_id orelse return BridgeError.InvalidParameter;
        // Every page's local SDK handle is named `main`. Allowing a child to
        // claim that name opens a real native window, then makes the creator's
        // manager return its existing local-main wrapper for it. The new
        // window is therefore unreachable. Keep the alias out of the named
        // registry even for callers that bypass the TypeScript facade.
        if (std.mem.eql(u8, name, "main") or
            name.len > window_registry.max_name or
            std.mem.indexOfScalar(u8, name, 0) != null)
            return BridgeError.InvalidParameter;

        const relationship = try window_parent_options.parse(
            self.allocator,
            json_data,
            window_context.current() orelse 0,
            window_context.currentWebView() orelse 0,
        );

        const url = json_utils.getStringDecoded(self.allocator, json_data, "url") catch
            return BridgeError.InvalidJSON;
        defer if (url) |value| self.allocator.free(value);
        const html = json_utils.getStringDecoded(self.allocator, json_data, "html") catch
            return BridgeError.InvalidJSON;
        defer if (html) |value| self.allocator.free(value);
        if (url == null and html == null) return BridgeError.InvalidParameter;

        const title = json_utils.getStringDecoded(self.allocator, json_data, "title") catch
            return BridgeError.InvalidJSON;
        defer if (title) |value| self.allocator.free(value);

        // These values cross APIs that take NUL-terminated UTF-8. Refuse an
        // embedded NUL rather than silently creating a different URL, title or
        // document than the page requested.
        for ([_]?[]const u8{ url, html, title }) |value| {
            if (value) |text| if (std.mem.indexOfScalar(u8, text, 0) != null)
                return BridgeError.InvalidParameter;
        }

        const background_color_text = json_utils.getStringDecoded(self.allocator, json_data, "backgroundColor") catch
            return BridgeError.InvalidJSON;
        defer if (background_color_text) |value| self.allocator.free(value);

        // #589: a persistent store of the window's own. Checked here, before
        // anything is created, like the colour below.
        const data_store = json_utils.getStringDecoded(self.allocator, json_data, "dataStore") catch
            return BridgeError.InvalidJSON;
        defer if (data_store) |value| self.allocator.free(value);
        if (data_store) |store_name| {
            if (!validDataStoreName(store_name)) return BridgeError.InvalidParameter;
            if (builtin.os.tag == .macos and !@import("macos.zig").namedDataStoresAvailable())
                return BridgeError.PlatformNotSupported;
        }
        if (url) |u| {
            const parsed_url = @import("bridge_origin.zig").parseURL(u) orelse return BridgeError.UrlSchemeNotAllowed;
            const is_http = (std.ascii.eqlIgnoreCase(parsed_url.scheme, "https") or
                std.ascii.eqlIgnoreCase(parsed_url.scheme, "http")) and parsed_url.host.len > 0;
            if (!is_http) return BridgeError.UrlSchemeNotAllowed;
            if (!untrusted_content and builtin.os.tag == .macos) {
                if (window_context.currentWebView()) |caller_wv_ptr| {
                    if (caller_wv_ptr != 0) {
                        const caller_wv: *anyopaque = @ptrFromInt(caller_wv_ptr);
                        if (!@import("macos.zig").isTrustedOriginForWebView(caller_wv, u)) {
                            return BridgeError.PermissionDenied;
                        }
                    }
                }
            }
        }
        if (untrusted_content and (data_store == null or url == null or html != null))
            return BridgeError.InvalidParameter;

        // Parse before creating anything. Returning an error after AppKit has
        // already opened the window would leave a live, named window behind
        // even though the caller's `createWindow` promise rejected.
        const background_color: ?color_parse.Rgba = if (background_color_text) |text|
            color_parse.parse(text) orelse return BridgeError.InvalidParameter
        else
            null;

        const macos_toolbar = @import("macos_toolbar.zig");
        var toolbar_cfg: ?macos_toolbar.ToolbarConfig = if (std.mem.indexOf(u8, json_data, "\"toolbarStyle\"") != null or std.mem.indexOf(u8, json_data, "\"toolbar\"") != null)
            macos_toolbar.parseToolbarPayload(self.allocator, json_data) catch |err| switch (err) {
                error.InvalidJSON => return BridgeError.InvalidJSON,
                error.InvalidParameter => return BridgeError.InvalidParameter,
                else => return BridgeError.NativeCallFailed,
            }
        else
            null;
        defer if (toolbar_cfg) |*cfg| cfg.deinit(self.allocator);

        // Allocate the success payload before AppKit creates anything. If this
        // fails after `openNamedWindow`, the Promise rejects while a live named
        // window remains behind and a retry unexpectedly resolves that orphan.
        const result_json = try formatOpenResult(self.allocator, name);
        defer self.allocator.free(result_json);

        if (builtin.os.tag != .macos) return BridgeError.NativeCallFailed;

        const macos = @import("macos.zig");

        const style: macos.WindowStyle = .{
            .frameless = json_utils.getBool(json_data, "frameless") orelse false,
            .transparent = json_utils.getBool(json_data, "transparent") orelse false,
            .resizable = json_utils.getBool(json_data, "resizable") orelse true,
            .closable = json_utils.getBool(json_data, "closable") orelse true,
            .miniaturizable = json_utils.getBool(json_data, "minimizable") orelse true,
            .always_on_top = json_utils.getBool(json_data, "alwaysOnTop") orelse false,
            .ignores_mouse_events = json_utils.getBool(json_data, "ignoresMouseEvents") orelse false,
            .fullscreen = json_utils.getBool(json_data, "fullscreen") orelse false,
            .titlebar_hidden = json_utils.getBool(json_data, "titlebarHidden") orelse false,
            .web_sidebar_material = json_utils.getBool(json_data, "webSidebarMaterial") orelse false,
            .web_window_material = json_utils.getBool(json_data, "webWindowMaterial") orelse false,
            .vibrancy = if (json_utils.getString(json_data, "vibrancy")) |v| @import("window_vibrancy.zig").WindowVibrancy.parse(v) else null,
            .web_sidebar_width = json_utils.getInt(u32, json_data, "webSidebarWidth") orelse 286,
            .web_sidebar_material_opacity = json_utils.getFloat(f64, json_data, "webSidebarMaterialOpacity") orelse 0.78,
            // Craft's own row beside the window buttons — the sidebar toggle
            // and two history arrows. A page with its own history row turns it
            // off rather than showing two sets of arrows that disagree.
            .web_chrome_controls = json_utils.getBool(json_data, "chromeControls") orelse true,
            // A second window that keeps preferences has to share the first
            // window's store, or it writes them where nothing else can read
            // them.
            .persistent_storage = json_utils.getBool(json_data, "persistentStorage") orelse false,
            .data_store = data_store,
            .untrusted_content = untrusted_content,
            // The inspector follows the window that opened it: an app built
            // with `--no-devtools` should not grow a right-click Inspect
            // Element by opening its own Settings.
            .dev_tools = json_utils.getBool(json_data, "devTools") orelse false,
            .x = json_utils.getInt(i32, json_data, "x"),
            .y = json_utils.getInt(i32, json_data, "y"),
        };

        const window = macos.openNamedWindow(.{
            .name = name,
            .title = title orelse name,
            .url = url,
            .html = html,
            .width = json_utils.getInt(u32, json_data, "width") orelse 800,
            .height = json_utils.getInt(u32, json_data, "height") orelse 600,
            .style = style,
            // The creator page owns the typed handle and its subscriptions.
            // Keep the authenticated sender from `WKScriptMessage`, not a
            // window id asserted by the payload.
            .owner_webview = window_context.currentWebView() orelse 0,
            .relationship = relationship,
            // Opened and loaded but not shown (#589): an automation page that
            // runs while the app sits in the menu bar. `show` reveals it.
            .headless = json_utils.getBool(json_data, "headless") orelse false,
        }) catch |err| switch (err) {
            error.NamedDataStoreBusy => return BridgeError.Busy,
            else => return BridgeError.NativeCallFailed,
        };

        // A floor on the size, so a window with a fixed-width sidebar cannot be
        // dragged narrower than the sidebar it contains.
        const min_width = json_utils.getInt(u32, json_data, "minWidth");
        const min_height = json_utils.getInt(u32, json_data, "minHeight");
        if (min_width != null or min_height != null) {
            const size = macos.NSSize{
                .width = @floatFromInt(min_width orelse 0),
                .height = @floatFromInt(min_height orelse 0),
            };
            macos.msgSendVoid1Size(window, "setMinSize:", size);
        }

        const max_width = json_utils.getInt(u32, json_data, "maxWidth");
        const max_height = json_utils.getInt(u32, json_data, "maxHeight");
        if (max_width != null or max_height != null) {
            // AppKit's practical unbounded default is much larger than a
            // screen. Match `setMaximumSize` for an omitted dimension rather
            // than turning `{ maxWidth: 900 }` into a zero-height window.
            const size = macos.NSSize{
                .width = @floatFromInt(max_width orelse 10_000),
                .height = @floatFromInt(max_height orelse 10_000),
            };
            macos.msgSendVoid1Size(window, "setMaxSize:", size);
        }

        if (json_utils.getBool(json_data, "movable")) |movable| {
            _ = macos.msgSend1(window, "setMovable:", @as(c_int, if (movable) 1 else 0));
        }

        if (json_utils.getBool(json_data, "maximizable")) |maximizable| {
            // NSWindowZoomButton = 2. Resizability and the zoom control are
            // separate AppKit choices, matching the two SDK options.
            const zoom_button = macos.msgSend1(window, "standardWindowButton:", @as(c_long, 2));
            if (zoom_button != null) {
                _ = macos.msgSend1(zoom_button, "setEnabled:", @as(c_int, if (maximizable) 1 else 0));
            }
        }

        if (background_color) |rgba| {
            const NSColor = macos.getClass("NSColor");
            const make_color = @as(
                *const fn (macos.objc.Class, macos.objc.SEL, f64, f64, f64, f64) callconv(.c) macos.objc.id,
                @ptrCast(&macos.objc.objc_msgSend),
            );
            const color = make_color(NSColor, macos.sel("colorWithRed:green:blue:alpha:"), rgba.r, rgba.g, rgba.b, rgba.a);
            _ = macos.msgSend1(window, "setBackgroundColor:", color);
        }

        if (toolbar_cfg) |cfg| {
            toolbar_cfg = null;
            macos.applyWindowToolbarConfig(window, self.allocator, cfg) catch {
                macos.destroyWindow(window);
                return BridgeError.NativeCallFailed;
            };
        }

        // Answer with the name rather than nothing: `open` is the one window
        // action a page waits on, because what it does next — focus it, close
        // it — needs to know it exists.
        bridge_error.sendResultToJS(self.allocator, "open", result_json);
    }

    fn show(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            // A `--tray-popover` window is placed under its item and keeps
            // the item highlighted while open; see tray_popover.zig.
            const tray_popover = @import("tray_popover.zig");
            if (tray_popover.owns(handle)) return tray_popover.show();
            const macos = @import("macos.zig");
            macos.showWindow(handle);
        }
    }

    fn hide(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            // A `--tray-popover` window is placed under its item and keeps
            // the item highlighted while open; see tray_popover.zig.
            const tray_popover = @import("tray_popover.zig");
            if (tray_popover.owns(handle)) return tray_popover.hide();
            const macos = @import("macos.zig");
            macos.hideWindow(handle);
        }
    }

    fn toggle(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            // A `--tray-popover` window is placed under its item and keeps
            // the item highlighted while open; see tray_popover.zig.
            const tray_popover = @import("tray_popover.zig");
            if (tray_popover.owns(handle)) return tray_popover.toggle();
            const macos = @import("macos.zig");
            macos.toggleWindow(handle);
        }
    }

    fn minimize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.minimizeWindow(handle);
        }
    }

    fn close(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.closeWindow(handle);
        }
    }

    /// Permanently release a runtime-created window. The unnamed primary
    /// window keeps the close/reopen lifecycle owned by the app delegate.
    fn destroy(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (window_registry.nameOf(@intFromPtr(handle)) == null)
            return BridgeError.InvalidParameter;

        if (builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        @import("macos.zig").destroyWindow(handle);
    }

    fn removeDataStore(self: *Self, data: ?[]const u8) !void {
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const json_data = data orelse return BridgeError.MissingData;
        const name = (json_utils.getStringDecoded(self.allocator, json_data, "dataStore") catch
            return BridgeError.InvalidJSON) orelse return BridgeError.InvalidParameter;
        defer self.allocator.free(name);
        if (!validDataStoreName(name)) return BridgeError.InvalidParameter;
        const sender = window_context.currentWebView() orelse return BridgeError.WebViewHandleNotSet;
        try @import("macos.zig").removeNamedDataStore(name, @ptrFromInt(sender));
    }

    fn focus(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const tray_popover = @import("tray_popover.zig");
            if (tray_popover.owns(handle)) return tray_popover.show();
            const macos = @import("macos.zig");
            // Accessory apps must activate before their WebView can receive typing.
            macos.focusWindow(handle);
        }
    }

    fn blur(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.msgSendVoid0(handle, "resignKeyWindow");
        }
    }

    fn maximize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            // On macOS, "zoom" is the maximize equivalent
            macos.maximizeWindow(handle);
        }
    }

    fn unmaximize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            if (macos.msgSendBool(handle, "isZoomed")) macos.maximizeWindow(handle);
        }
    }

    fn restore(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            if (macos.msgSendBool(handle, "isMiniaturized")) {
                macos.msgSendVoid1(handle, "deminiaturize:", @as(?*anyopaque, null));
            } else if (macos.msgSendBool(handle, "isZoomed")) {
                macos.maximizeWindow(handle);
            }
        }
    }

    fn center(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.msgSendVoid0(handle, "center");
        }
    }

    fn toggleFullscreen(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.toggleFullscreen(handle);
        }
    }

    fn setFullscreen(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        // Parse `{"fullscreen": true|false}`. The old implementation fell
        // back to matching any `:false` / `:true` in the blob, which meant
        // a payload like `{"resize":false,"fullscreen":true}` was read as
        // `fullscreen=false` because the `:false` needle fired first.
        const should_be_fullscreen = if (data) |json_data|
            // `craft.window.setFullscreen(on)` sends `{"value":…}`; this read
            // `fullscreen`, which the page has never sent, so `orelse true`
            // fired on every call and `setFullscreen(false)` *entered*
            // fullscreen. `fullscreen` stays accepted for raw callers.
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "fullscreen") orelse true
        else
            true;

        log.debug("setFullscreen: {}", .{should_be_fullscreen});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Check current fullscreen state using styleMask
            const style_mask_ptr = macos.msgSend0(handle, "styleMask");
            const style_mask = @as(c_ulong, @intFromPtr(style_mask_ptr));
            // NSWindowStyleMaskFullScreen = 1 << 14 = 16384
            const is_currently_fullscreen = (style_mask & 16384) != 0;

            // Only toggle if we need to change state
            if (should_be_fullscreen != is_currently_fullscreen) {
                macos.toggleFullscreen(handle);
            }
        }
    }

    fn setSize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;

        // Use the shared JSON helper; it handles whitespace, escapes, and
        // keeps parsing scoped to the named field.
        const width = json_utils.getInt(u32, json_data, "width") orelse 800;
        const height = json_utils.getInt(u32, json_data, "height") orelse 600;
        const animate = json_utils.getBool(json_data, "animate") orelse false;
        const macos_popover = @import("macos_popover.zig");
        const anchor: macos_popover.WindowAnchor = if (json_utils.getString(json_data, "anchor")) |raw|
            macos_popover.WindowAnchor.parse(raw) orelse return BridgeError.InvalidParameter
        else
            .top_left;

        log.debug("setSize: {}x{} animate={} anchor={s}", .{ width, height, animate, @tagName(anchor) });

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.setWindowSizeAnchored(handle, width, height, animate, anchor);
        }
    }

    fn setPosition(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;

        // `getInt` only accepts a leading `-` on the number itself, so
        // payloads like `12-34` fall back to the default instead of being
        // mis-parsed into the truncated prefix the old hand-rolled loop
        // produced.
        const x = json_utils.getInt(i32, json_data, "x") orelse 100;
        const y = json_utils.getInt(i32, json_data, "y") orelse 100;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.setWindowPosition(handle, x, y);
        }
    }

    fn moveBy(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;

        const dx = json_utils.getFloat(f64, json_data, "dx") orelse 0.0;
        const dy = json_utils.getFloat(f64, json_data, "dy") orelse 0.0;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.moveWindowBy(handle, dx, dy);
        }
    }

    fn setBounds(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            var frame = macos.msgSendRect(handle, "frame");
            frame.origin.x = json_utils.getFloat(f64, json_data, "x") orelse frame.origin.x;
            frame.origin.y = json_utils.getFloat(f64, json_data, "y") orelse frame.origin.y;
            if (json_utils.getFloat(f64, json_data, "width")) |width| {
                if (width <= 0) return BridgeError.InvalidParameter;
                frame.size.width = width;
            }
            if (json_utils.getFloat(f64, json_data, "height")) |height| {
                if (height <= 0) return BridgeError.InvalidParameter;
                frame.size.height = height;
            }

            const animate = json_utils.getBool(json_data, "animate") orelse false;
            macos.setWindowFrame(handle, frame, animate);
        }
    }

    fn setTitle(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        // The "title" field must be decoded, not copied from its raw JSON
        // spelling: `\"`, `\\` and `\uXXXX` are data, not display text.
        const title = try parseWindowTitle(self.allocator, json_data);
        defer self.allocator.free(title);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const ns_title = macos.createNSString(title);
            _ = macos.msgSend1(handle, "setTitle:", ns_title);
        }
    }

    fn setToolbar(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        // References fields sent by craft-bridge.js (`toolbarStyle`, `toolbar`, `items`).
        _ = json_utils.getString(json_data, "toolbarStyle");
        const macos = @import("macos.zig");
        macos.setWindowToolbar(handle, self.allocator, json_data) catch |err| switch (err) {
            error.InvalidJSON => return BridgeError.InvalidJSON,
            error.InvalidParameter => return BridgeError.InvalidParameter,
            else => return BridgeError.NativeCallFailed,
        };
    }

    fn setToolbarSelectedItem(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;

        const Payload = struct {
            itemId: ?[]const u8 = null,
            id: ?[]const u8 = null,
        };
        const parsed = std.json.parseFromSlice(Payload, self.allocator, json_data, .{
            .ignore_unknown_fields = true,
            .allocate = .alloc_always,
        }) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();

        const item_id = parsed.value.itemId orelse parsed.value.id;
        const macos = @import("macos.zig");
        const selected = macos.setWindowToolbarSelectedItem(handle, item_id);
        bridge_error.sendResultToJS(
            self.allocator,
            "setToolbarSelectedItem",
            if (selected) "{\"selected\":true}" else "{\"selected\":false}",
        );
    }

    fn showPopover(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const macos = @import("macos.zig");
        const result_json = macos.showWindowPopover(handle, self.allocator, json_data) catch |err| switch (err) {
            error.InvalidJSON => return BridgeError.InvalidJSON,
            error.InvalidParameter => return BridgeError.InvalidParameter,
            error.UrlSchemeNotAllowed => return BridgeError.UrlSchemeNotAllowed,
            error.PermissionDenied => return BridgeError.PermissionDenied,
            else => return BridgeError.NativeCallFailed,
        };
        defer self.allocator.free(result_json);
        bridge_error.sendResultToJS(self.allocator, "showPopover", result_json);
    }

    fn closePopover(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const Payload = struct {
            id: ?[]const u8 = null,
        };
        var popover_id: ?[]const u8 = null;
        var parsed_opt: ?std.json.Parsed(Payload) = null;
        defer if (parsed_opt) |p| p.deinit();
        if (data) |json_data| {
            const parsed = std.json.parseFromSlice(Payload, self.allocator, json_data, .{
                .ignore_unknown_fields = true,
                .allocate = .alloc_always,
            }) catch return BridgeError.InvalidJSON;
            parsed_opt = parsed;
            popover_id = parsed.value.id;
        }
        const macos = @import("macos.zig");
        const closed = macos.closeWindowPopover(handle, popover_id);
        bridge_error.sendResultToJS(
            self.allocator,
            "closePopover",
            if (closed) "{\"closed\":true}" else "{\"closed\":false}",
        );
    }

    fn openNativeSettings(self: *Self, data: ?[]const u8) !void {
        const json_data = data orelse return BridgeError.MissingData;
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const macos = @import("macos.zig");
        const result_json = macos.openNativeSettingsWindow(self.allocator, json_data) catch |err| switch (err) {
            error.InvalidJSON => return BridgeError.InvalidJSON,
            error.InvalidParameter => return BridgeError.InvalidParameter,
            else => return BridgeError.NativeCallFailed,
        };
        defer self.allocator.free(result_json);
        bridge_error.sendResultToJS(self.allocator, "openNativeSettings", result_json);
    }

    fn updateNativeSettings(self: *Self, data: ?[]const u8) !void {
        const json_data = data orelse return BridgeError.MissingData;
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const macos = @import("macos.zig");
        const updated = macos.updateNativeSettingsWindow(self.allocator, json_data) catch |err| switch (err) {
            error.InvalidJSON => return BridgeError.InvalidJSON,
            error.InvalidParameter => return BridgeError.InvalidParameter,
        };
        bridge_error.sendResultToJS(
            self.allocator,
            "updateNativeSettings",
            if (updated) "{\"updated\":true}" else "{\"updated\":false}",
        );
    }

    fn closeNativeSettings(self: *Self, data: ?[]const u8) !void {
        if (comptime builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const Payload = struct {
            name: ?[]const u8 = null,
        };
        var target_name: ?[]const u8 = null;
        var parsed_opt: ?std.json.Parsed(Payload) = null;
        defer if (parsed_opt) |p| p.deinit();
        if (data) |json_data| {
            const parsed = std.json.parseFromSlice(Payload, self.allocator, json_data, .{
                .ignore_unknown_fields = true,
                .allocate = .alloc_always,
            }) catch return BridgeError.InvalidJSON;
            parsed_opt = parsed;
            target_name = parsed.value.name;
        }
        const macos = @import("macos.zig");
        const closed = macos.closeNativeSettingsWindow(target_name);
        bridge_error.sendResultToJS(
            self.allocator,
            "closeNativeSettings",
            if (closed) "{\"closed\":true}" else "{\"closed\":false}",
        );
    }

    fn sendStringResult(self: *Self, action: []const u8, value: []const u8) !void {
        var json: std.ArrayListUnmanaged(u8) = .empty;
        defer json.deinit(self.allocator);
        try json.append(self.allocator, '"');
        try bridge_error.appendJsonEscaped(self.allocator, &json, value);
        try json.append(self.allocator, '"');
        bridge_error.sendResultToJS(self.allocator, action, json.items);
    }

    fn sendBoolResult(self: *Self, action: []const u8, value: bool) void {
        bridge_error.sendResultToJS(self.allocator, action, if (value) "true" else "false");
    }

    fn getTitle(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) return self.sendStringResult("getTitle", "");

        const macos = @import("macos.zig");
        const title = macos.msgSend0(handle, "title");
        if (title == null) return self.sendStringResult("getTitle", "");
        const utf8 = macos.msgSend0(title, "UTF8String");
        if (utf8 == null) return self.sendStringResult("getTitle", "");
        try self.sendStringResult("getTitle", std.mem.span(@as([*:0]const u8, @ptrCast(utf8))));
    }

    fn getSize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(self.allocator, "getSize", "{\"width\":0,\"height\":0}");
            return;
        }
        const frame = @import("macos.zig").msgSendRect(handle, "frame");
        var buf: [128]u8 = undefined;
        const json = try std.fmt.bufPrint(&buf, "{{\"width\":{d},\"height\":{d}}}", .{ frame.size.width, frame.size.height });
        bridge_error.sendResultToJS(self.allocator, "getSize", json);
    }

    fn getPosition(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(self.allocator, "getPosition", "{\"x\":0,\"y\":0}");
            return;
        }
        const frame = @import("macos.zig").msgSendRect(handle, "frame");
        var buf: [128]u8 = undefined;
        const json = try std.fmt.bufPrint(&buf, "{{\"x\":{d},\"y\":{d}}}", .{ frame.origin.x, frame.origin.y });
        bridge_error.sendResultToJS(self.allocator, "getPosition", json);
    }

    fn getBounds(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(self.allocator, "getBounds", "{\"x\":0,\"y\":0,\"width\":0,\"height\":0}");
            return;
        }
        const frame = @import("macos.zig").msgSendRect(handle, "frame");
        var buf: [224]u8 = undefined;
        const json = try std.fmt.bufPrint(
            &buf,
            "{{\"x\":{d},\"y\":{d},\"width\":{d},\"height\":{d}}}",
            .{ frame.origin.x, frame.origin.y, frame.size.width, frame.size.height },
        );
        bridge_error.sendResultToJS(self.allocator, "getBounds", json);
    }

    fn isAlwaysOnTop(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) return self.sendBoolResult("isAlwaysOnTop", false);
        self.sendBoolResult("isAlwaysOnTop", @import("macos.zig").msgSend0Ulong(handle, "level") != 0);
    }

    fn isResizable(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) return self.sendBoolResult("isResizable", false);
        self.sendBoolResult("isResizable", (@import("macos.zig").msgSend0Ulong(handle, "styleMask") & 8) != 0);
    }

    fn isMovable(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) return self.sendBoolResult("isMovable", false);
        self.sendBoolResult("isMovable", @import("macos.zig").msgSendBool(handle, "isMovable"));
    }

    fn getOpacity(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(self.allocator, "getOpacity", "1");
            return;
        }
        var buf: [64]u8 = undefined;
        const json = try std.fmt.bufPrint(&buf, "{d}", .{@import("macos.zig").msgSend0Double(handle, "alphaValue")});
        bridge_error.sendResultToJS(self.allocator, "getOpacity", json);
    }

    fn getState(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(
                self.allocator,
                "getState",
                "{\"isVisible\":false,\"isMinimized\":false,\"isMaximized\":false,\"isFullscreen\":false,\"isFocused\":false,\"isAlwaysOnTop\":false,\"bounds\":{\"x\":0,\"y\":0,\"width\":0,\"height\":0}}",
            );
            return;
        }

        const macos = @import("macos.zig");
        const frame = macos.msgSendRect(handle, "frame");
        const style_mask = macos.msgSend0Ulong(handle, "styleMask");
        var buf: [512]u8 = undefined;
        const json = try std.fmt.bufPrint(
            &buf,
            "{{\"isVisible\":{},\"isMinimized\":{},\"isMaximized\":{},\"isFullscreen\":{},\"isFocused\":{},\"isAlwaysOnTop\":{},\"bounds\":{{\"x\":{d},\"y\":{d},\"width\":{d},\"height\":{d}}}}}",
            .{
                macos.msgSendBool(handle, "isVisible"),
                macos.msgSendBool(handle, "isMiniaturized"),
                macos.msgSendBool(handle, "isZoomed"),
                (style_mask & 16384) != 0,
                macos.msgSendBool(handle, "isKeyWindow"),
                macos.msgSend0Ulong(handle, "level") != 0,
                frame.origin.x,
                frame.origin.y,
                frame.size.width,
                frame.size.height,
            },
        );
        bridge_error.sendResultToJS(self.allocator, "getState", json);
    }

    fn getFocused(self: *Self) !void {
        if (builtin.os.tag != .macos) {
            bridge_error.sendResultToJS(self.allocator, "getFocused", "null");
            return;
        }

        const macos = @import("macos.zig");
        const app = macos.msgSend0(macos.getClass("NSApplication"), "sharedApplication");
        const focused = macos.msgSend0(app, "keyWindow");
        if (focused == null) {
            bridge_error.sendResultToJS(self.allocator, "getFocused", "null");
            return;
        }

        const handle = @intFromPtr(focused);
        if (!window_registry.isKnown(handle)) {
            bridge_error.sendResultToJS(self.allocator, "getFocused", "null");
            return;
        }

        // Every page calls its own window `main`. A named result is only for a
        // retained child handle in the caller's manager; exposing a raw ObjC
        // pointer here would produce an id no JavaScript handle can resolve.
        if (window_context.current()) |sender| {
            if (sender == handle) return self.sendStringResult("getFocused", "main");
        }
        if (window_registry.nameOf(handle)) |name| {
            return self.sendStringResult("getFocused", name);
        }
        bridge_error.sendResultToJS(self.allocator, "getFocused", "null");
    }

    fn reload(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWebViewHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.reloadWindow(handle);
        }
    }

    /// Evaluate in the addressed window, then return the asynchronous WebKit
    /// result to the page that made the request. Those can be different
    /// webviews when a creator calls `child.executeJavaScript(...)`.
    fn executeJavaScript(self: *Self, data: ?[]const u8) !void {
        const json_data = data orelse return BridgeError.MissingData;
        const code = json_utils.getStringDecoded(self.allocator, json_data, "code") catch
            return BridgeError.InvalidJSON;
        const decoded = code orelse
            return BridgeError.InvalidParameter;
        defer self.allocator.free(decoded);
        if (std.mem.indexOfScalar(u8, decoded, 0) != null) return BridgeError.InvalidParameter;
        const target = try self.requireWebViewHandle(data);

        if (builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const macos = @import("macos.zig");
        const reply_webview: macos.objc.id = if (window_context.currentWebView()) |sender|
            @ptrFromInt(sender)
        else if (self.webview_handle) |fallback|
            fallback
        else
            return BridgeError.WebViewHandleNotSet;

        macos.evaluateJavaScriptWithReply(
            target,
            reply_webview,
            decoded,
            @import("request_context.zig").current(),
        );
    }

    fn loadHTML(self: *Self, data: ?[]const u8) !void {
        const webview = try self.requireWebViewHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        const html = json_utils.getStringDecoded(self.allocator, json_data, "html") catch
            return BridgeError.InvalidJSON;
        const decoded = html orelse return BridgeError.InvalidParameter;
        defer self.allocator.free(decoded);

        if (builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        try @import("macos.zig").loadHTMLInWebView(webview, decoded);
    }

    fn loadURL(self: *Self, data: ?[]const u8) !void {
        const webview = try self.requireWebViewHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        const url = json_utils.getStringDecoded(self.allocator, json_data, "url") catch
            return BridgeError.InvalidJSON;
        const decoded = url orelse return BridgeError.InvalidParameter;
        defer self.allocator.free(decoded);
        if (decoded.len == 0) return BridgeError.InvalidParameter;

        if (builtin.os.tag != .macos) return BridgeError.PlatformNotSupported;
        const parsed_url = @import("bridge_origin.zig").parseURL(decoded) orelse return BridgeError.UrlSchemeNotAllowed;
        const is_http = (std.ascii.eqlIgnoreCase(parsed_url.scheme, "https") or
            std.ascii.eqlIgnoreCase(parsed_url.scheme, "http")) and parsed_url.host.len > 0;
        if (!is_http) return BridgeError.UrlSchemeNotAllowed;
        const macos = @import("macos.zig");
        if (!macos.isTrustedOriginForWebView(webview, decoded)) return BridgeError.PermissionDenied;
        try macos.loadURLInWebView(webview, decoded);
    }

    /// Pin this window to light or dark, or hand it back to the system.
    ///
    /// A page with its own appearance control is the only thing that knows
    /// which mode it is in, and anything native drawn behind it — a vibrancy
    /// view, a material backdrop, the window buttons — resolves against the
    /// window's appearance rather than the page's. Without a way to say so,
    /// choosing dark in an app left a dark page on a light material.
    fn setAppearance(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        const mode = json_utils.getString(json_data, "appearance") orelse return BridgeError.InvalidJSON;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            if (std.mem.eql(u8, mode, "system")) {
                macos.clearAppearance(handle);
            } else if (std.mem.eql(u8, mode, "dark")) {
                macos.setAppearance(handle, true);
            } else if (std.mem.eql(u8, mode, "light")) {
                macos.setAppearance(handle, false);
            } else {
                return BridgeError.InvalidParameter;
            }
        }
    }

    fn setVibrancy(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        // The injected bridge sends "material" and the TypeScript handle sends
        // "vibrancy". Both spellings share one complete AppKit mapping.
        const maybe_material = try parseVibrancyMaterial(self.allocator, data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const material = maybe_material orelse {
                _ = macos.msgSend1(handle, "setOpaque:", true);
                return;
            };

            log.debug("setVibrancy: AppKit material {}", .{material});

            // Make window non-opaque for vibrancy
            _ = macos.msgSend1(handle, "setOpaque:", false);

            // Get content view and set up visual effect
            const content_view = macos.msgSend0(handle, "contentView");
            if (content_view != null) {
                // Create NSVisualEffectView
                const NSVisualEffectView = macos.getClass("NSVisualEffectView");
                const effect_view = macos.msgSend0(macos.msgSend0(NSVisualEffectView, "alloc"), "init");

                // Set material
                _ = macos.msgSend1(effect_view, "setMaterial:", material);

                // Set blending mode (behindWindow = 0)
                _ = macos.msgSend1(effect_view, "setBlendingMode:", @as(c_long, 0));

                // Set state (followsWindowActiveState = 1)
                _ = macos.msgSend1(effect_view, "setState:", @as(c_long, 1));

                // Set as background of content view
                _ = macos.msgSend3(content_view, "addSubview:positioned:relativeTo:", effect_view, @as(c_long, -1), @as(?*anyopaque, null));
            }
        }
    }

    fn setWebSidebarCollapsed(self: *Self, data: ?[]const u8) !void {
        const json_data = data orelse return BridgeError.MissingData;
        const handle = try self.requireWindowHandle(data);
        const collapsed = json_utils.getBool(json_data, "collapsed") orelse false;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.setWebSidebarCollapsed(handle, collapsed);
        }
    }

    fn setAlwaysOnTop(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const always_on_top = if (data) |json_data|
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "alwaysOnTop") orelse true
        else
            true;

        log.debug("setAlwaysOnTop: {}", .{always_on_top});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            // NSFloatingWindowLevel = 3, NSNormalWindowLevel = 0
            const level: c_long = if (always_on_top) 3 else 0;
            _ = macos.msgSend1(handle, "setLevel:", level);
        }
    }

    fn setIgnoresMouseEvents(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const ignores = if (data) |json_data|
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "ignoresMouseEvents") orelse true
        else
            true;

        log.debug("setIgnoresMouseEvents: {}", .{ignores});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            _ = macos.msgSend1(handle, "setIgnoresMouseEvents:", @as(c_int, if (ignores) 1 else 0));
        }
    }

    fn setOpacity(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        // The SDK sends "value"; `parseOpacity` also accepts "opacity" from
        // older raw bridge callers.
        const opacity = try parseOpacity(data);
        log.debug("setOpacity: {d:.2}", .{opacity});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const msg = @as(*const fn (@TypeOf(handle), macos.objc.SEL, f64) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
            msg(handle, macos.sel("setAlphaValue:"), opacity);
        }
    }

    fn setResizable(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const resizable = if (data) |json_data|
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "resizable") orelse true
        else
            true;

        log.debug("setResizable: {}", .{resizable});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            // Get current style mask
            const current_mask_ptr = macos.msgSend0(handle, "styleMask");
            var style_mask = @as(c_ulong, @intFromPtr(current_mask_ptr));

            // NSWindowStyleMaskResizable = 1 << 3 = 8
            const resizable_mask: c_ulong = 8;
            if (resizable) {
                style_mask |= resizable_mask;
            } else {
                style_mask &= ~resizable_mask;
            }

            _ = macos.msgSend1(handle, "setStyleMask:", style_mask);
        }
    }

    fn setBackgroundColor(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        // Default to white
        var r: f64 = 1.0;
        var g: f64 = 1.0;
        var b: f64 = 1.0;
        var a: f64 = 1.0;

        if (data) |json_data| {
            // `{"color": "..."}` — any CSS colour the parser understands.
            if (json_utils.getString(json_data, "color")) |text| {
                const parsed = color_parse.parse(text) orelse {
                    // Refused rather than approximated. This used to fall back
                    // to white, so `setBackgroundColor("violet")` produced an
                    // opaque white window and no indication that the value had
                    // not been understood.
                    log.warn("setBackgroundColor: cannot parse colour '{s}'", .{text});
                    return BridgeError.InvalidParameter;
                };
                r = parsed.r;
                g = parsed.g;
                b = parsed.b;
                a = parsed.a;
            } else {
                // `{"r":…, "g":…, "b":…, "a":…}`, each 0–1.
                r = json_utils.getFloat(f64, json_data, "r") orelse r;
                g = json_utils.getFloat(f64, json_data, "g") orelse g;
                b = json_utils.getFloat(f64, json_data, "b") orelse b;
                a = json_utils.getFloat(f64, json_data, "a") orelse a;
            }
        }

        log.debug("setBackgroundColor: r={d:.2}, g={d:.2}, b={d:.2}, a={d:.2}", .{ r, g, b, a });

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Create NSColor
            const NSColor = macos.getClass("NSColor");
            const color_sel = macos.sel("colorWithRed:green:blue:alpha:");
            const msg = @as(*const fn (macos.objc.Class, macos.objc.SEL, f64, f64, f64, f64) callconv(.c) macos.objc.id, @ptrCast(&macos.objc.objc_msgSend));
            const color = msg(NSColor, color_sel, r, g, b, a);

            // Set window background color
            _ = macos.msgSend1(handle, "setBackgroundColor:", color);
        }
    }

    fn setMinSize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        var width: u32 = 100;
        var height: u32 = 100;

        if (data) |json_data| {
            // Parse {"width": 400, "height": 300}
            if (std.mem.indexOf(u8, json_data, "\"width\":")) |idx| {
                var start = idx + 8;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                while (end < json_data.len and json_data[end] >= '0' and json_data[end] <= '9') : (end += 1) {}
                if (end > start) {
                    width = std.fmt.parseInt(u32, json_data[start..end], 10) catch 100;
                }
            }
            if (std.mem.indexOf(u8, json_data, "\"height\":")) |idx| {
                var start = idx + 9;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                while (end < json_data.len and json_data[end] >= '0' and json_data[end] <= '9') : (end += 1) {}
                if (end > start) {
                    height = std.fmt.parseInt(u32, json_data[start..end], 10) catch 100;
                }
            }
        }

        log.debug("setMinSize: {}x{}", .{ width, height });

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            // Create NSSize and set minimum size
            const size = macos.NSSize{ .width = @floatFromInt(width), .height = @floatFromInt(height) };
            const msg = @as(*const fn (@TypeOf(handle), macos.objc.SEL, macos.NSSize) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
            msg(handle, macos.sel("setMinSize:"), size);
        }
    }

    fn setMaxSize(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        var width: u32 = 10000;
        var height: u32 = 10000;

        if (data) |json_data| {
            if (std.mem.indexOf(u8, json_data, "\"width\":")) |idx| {
                var start = idx + 8;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                while (end < json_data.len and json_data[end] >= '0' and json_data[end] <= '9') : (end += 1) {}
                if (end > start) {
                    width = std.fmt.parseInt(u32, json_data[start..end], 10) catch 10000;
                }
            }
            if (std.mem.indexOf(u8, json_data, "\"height\":")) |idx| {
                var start = idx + 9;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                while (end < json_data.len and json_data[end] >= '0' and json_data[end] <= '9') : (end += 1) {}
                if (end > start) {
                    height = std.fmt.parseInt(u32, json_data[start..end], 10) catch 10000;
                }
            }
        }

        log.debug("setMaxSize: {}x{}", .{ width, height });

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const size = macos.NSSize{ .width = @floatFromInt(width), .height = @floatFromInt(height) };
            const msg = @as(*const fn (@TypeOf(handle), macos.objc.SEL, macos.NSSize) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
            msg(handle, macos.sel("setMaxSize:"), size);
        }
    }

    fn setMovable(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const movable = if (data) |json_data|
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "movable") orelse true
        else
            true;

        log.debug("setMovable: {}", .{movable});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            _ = macos.msgSend1(handle, "setMovable:", @as(c_int, if (movable) 1 else 0));
        }
    }

    fn startDrag(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            macos.startWindowDrag(handle);
        }
    }

    /// Where the sending page lets its window be dragged (#587): its
    /// `data-craft-drag` elements and the interactive ones inside them, as
    /// the injected bridge measured them. Stored for the sending webview only.
    fn setDragRegions(self: *Self, data: ?[]const u8) !void {
        const json_data = data orelse return BridgeError.MissingData;
        const webview = window_context.currentWebView() orelse return BridgeError.InvalidParameter;
        @import("drag_regions.zig").setFromJson(self.allocator, webview, json_data) catch |err| return switch (err) {
            error.InvalidJSON => BridgeError.InvalidJSON,
            error.InvalidParameter => BridgeError.InvalidParameter,
            else => BridgeError.NativeCallFailed,
        };
    }

    fn setHasShadow(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const has_shadow = if (data) |json_data|
            json_utils.getBool(json_data, "value") orelse
                json_utils.getBool(json_data, "hasShadow") orelse true
        else
            true;

        log.debug("setHasShadow: {}", .{has_shadow});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            _ = macos.msgSend1(handle, "setHasShadow:", @as(c_int, if (has_shadow) 1 else 0));
        }
    }

    fn setWindowLevel(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);
        const json_data = data orelse return BridgeError.MissingData;
        const level = json_utils.getInt(c_long, json_data, "level") orelse return BridgeError.InvalidParameter;

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            _ = macos.msgSend1(handle, "setLevel:", level);
        }
    }

    /// Set aspect ratio for window resizing
    /// JSON: {"width": 16, "height": 9} or {"ratio": 1.777}
    fn setAspectRatio(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        var width: f64 = 0;
        var height: f64 = 0;

        if (data) |json_data| {
            // Try ratio first
            if (std.mem.indexOf(u8, json_data, "\"ratio\":")) |idx| {
                var start = idx + 8;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                while (end < json_data.len and ((json_data[end] >= '0' and json_data[end] <= '9') or json_data[end] == '.')) : (end += 1) {}
                if (end > start) {
                    const ratio = std.fmt.parseFloat(f64, json_data[start..end]) catch 0;
                    if (ratio > 0) {
                        width = ratio;
                        height = 1.0;
                    }
                }
            } else {
                // Parse width/height
                if (std.mem.indexOf(u8, json_data, "\"width\":")) |idx| {
                    var start = idx + 8;
                    while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                    var end = start;
                    while (end < json_data.len and ((json_data[end] >= '0' and json_data[end] <= '9') or json_data[end] == '.')) : (end += 1) {}
                    if (end > start) {
                        width = std.fmt.parseFloat(f64, json_data[start..end]) catch 0;
                    }
                }
                if (std.mem.indexOf(u8, json_data, "\"height\":")) |idx| {
                    var start = idx + 9;
                    while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                    var end = start;
                    while (end < json_data.len and ((json_data[end] >= '0' and json_data[end] <= '9') or json_data[end] == '.')) : (end += 1) {}
                    if (end > start) {
                        height = std.fmt.parseFloat(f64, json_data[start..end]) catch 0;
                    }
                }
            }
        }

        log.debug("setAspectRatio: {d:.2}:{d:.2}", .{ width, height });

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            if (width > 0 and height > 0) {
                // Set aspect ratio using setContentAspectRatio:
                const size = macos.NSSize{ .width = width, .height = height };
                const msg = @as(*const fn (@TypeOf(handle), macos.objc.SEL, macos.NSSize) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
                msg(handle, macos.sel("setContentAspectRatio:"), size);
            } else {
                // Clear aspect ratio by setting to 0,0
                const size = macos.NSSize{ .width = 0, .height = 0 };
                const msg = @as(*const fn (@TypeOf(handle), macos.objc.SEL, macos.NSSize) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
                msg(handle, macos.sel("setContentAspectRatio:"), size);
            }
        }
    }

    /// Flash the window frame to get user attention (bounce dock icon on macOS)
    /// JSON: {"flash": true} or {"count": 3}
    fn flashFrame(self: *Self, data: ?[]const u8) !void {
        const handle = try self.requireWindowHandle(data);

        const should_flash = if (data) |json_data|
            json_utils.getBool(json_data, "flash") orelse true
        else
            true;

        log.debug("flashFrame: {}", .{should_flash});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const key = @intFromPtr(handle);
            if (!window_registry.isKnown(key)) return BridgeError.InvalidParameter;
            const app = macos.msgSend0(macos.getClass("NSApplication"), "sharedApplication");

            if (window_registry.exchangeAttentionRequest(key, null)) |request| {
                macos.msgSendVoid1(app, "cancelUserAttentionRequest:", request);
            }

            if (should_flash) {
                // NSCriticalRequest = 0, NSInformationalRequest = 10
                // Use informational (bounce once) by default
                const request_type: c_long = 10;
                const request = macos.msgSendNSInteger1(app, "requestUserAttention:", request_type);
                _ = window_registry.exchangeAttentionRequest(key, request);
            }
        }
    }

    /// Set dock progress bar (macOS only)
    /// JSON: {"progress": 0.5} (0.0-1.0) or {"progress": -1} to hide
    fn setProgressBar(self: *Self, data: ?[]const u8) !void {
        _ = try self.requireWindowHandle(data);

        var progress: f64 = -1;
        if (data) |json_data| {
            if (std.mem.indexOf(u8, json_data, "\"progress\":")) |idx| {
                var start = idx + 11;
                while (start < json_data.len and (json_data[start] == ' ' or json_data[start] == '\t')) : (start += 1) {}
                var end = start;
                // Allow negative numbers
                if (start < json_data.len and json_data[start] == '-') {
                    end += 1;
                }
                while (end < json_data.len and ((json_data[end] >= '0' and json_data[end] <= '9') or json_data[end] == '.')) : (end += 1) {}
                if (end > start) {
                    progress = std.fmt.parseFloat(f64, json_data[start..end]) catch -1;
                }
            }
        }

        log.debug("setProgressBar: {d:.2}", .{progress});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Get dock tile from NSApplication
            const NSApplication = macos.getClass("NSApplication");
            const app = macos.msgSend0(NSApplication, "sharedApplication");
            const dock_tile = macos.msgSend0(app, "dockTile");

            if (progress < 0) {
                // Hide progress indicator
                _ = macos.msgSend1(dock_tile, "setShowsApplicationBadge:", @as(c_int, 0));
                // Remove any existing progress view
                _ = macos.msgSend1(dock_tile, "setContentView:", @as(?*anyopaque, null));
            } else {
                // Clamp progress to 0-1
                const clamped = @max(0.0, @min(1.0, progress));

                // Create NSProgressIndicator for dock
                const NSProgressIndicator = macos.getClass("NSProgressIndicator");
                const indicator = macos.msgSend0(macos.msgSend0(NSProgressIndicator, "alloc"), "init");

                // Set determinate mode
                _ = macos.msgSend1(indicator, "setIndeterminate:", @as(c_int, 0));

                // Set min/max values
                const msg_double = @as(*const fn (@TypeOf(indicator), macos.objc.SEL, f64) callconv(.c) void, @ptrCast(&macos.objc.objc_msgSend));
                msg_double(indicator, macos.sel("setMinValue:"), 0.0);
                msg_double(indicator, macos.sel("setMaxValue:"), 1.0);
                msg_double(indicator, macos.sel("setDoubleValue:"), clamped);

                // Set content view on dock tile
                _ = macos.msgSend1(dock_tile, "setContentView:", indicator);
                _ = macos.msgSend0(dock_tile, "display");
            }
        }
    }

    pub fn deinit(self: *Self) void {
        _ = self;
    }
};

// Unit tests for WindowBridge
test "WindowBridge.requireWindowHandle returns error when null" {
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    const result = bridge.requireWindowHandle(null);
    try testing.expectError(BridgeError.WindowHandleNotSet, result);
}

test "WindowBridge.requireWebViewHandle returns error when null" {
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    const result = bridge.requireWebViewHandle(null);
    try testing.expectError(BridgeError.WebViewHandleNotSet, result);
}

test "WindowBridge uses the sending webview before its stored fallback" {
    const testing = std.testing;
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();
    bridge.setWebViewHandle(@ptrFromInt(0x1000));

    window_context.push(0x2000, 0x2001);
    defer window_context.pop();

    try testing.expectEqual(
        @as(usize, 0x2001),
        @intFromPtr(try bridge.requireWebViewHandle(null)),
    );
}

test "a named window handle overrides the sending window" {
    const testing = std.testing;
    window_registry.resetForTesting();
    window_context.resetForTesting();
    defer window_registry.resetForTesting();
    defer window_context.resetForTesting();

    try testing.expect(window_registry.rememberNamed(0x3000, "settings"));
    window_context.push(0x2000, 0x2001);
    defer window_context.pop();

    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();
    bridge.setWindowHandle(@ptrFromInt(0x1000));

    try testing.expectEqual(
        @as(usize, 0x3000),
        @intFromPtr(try bridge.requireWindowHandle("{\"windowId\":\"settings\"}")),
    );
}

test "named handle lookup compares decoded ids" {
    const testing = std.testing;
    window_registry.resetForTesting();
    defer window_registry.resetForTesting();

    try testing.expect(window_registry.rememberNamed(0x3000, "settings\"panel"));
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectEqual(
        @as(usize, 0x3000),
        @intFromPtr(try bridge.requireWindowHandle("{\"windowId\":\"settings\\\"panel\"}")),
    );
}

test "the local main alias still means the sending window" {
    const testing = std.testing;
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x2000, 0x2001);
    defer window_context.pop();

    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();
    bridge.setWindowHandle(@ptrFromInt(0x1000));

    try testing.expectEqual(
        @as(usize, 0x2000),
        @intFromPtr(try bridge.requireWindowHandle("{\"windowId\":\"main\"}")),
    );
}

test "an unknown named window is rejected instead of touching the sender" {
    const testing = std.testing;
    window_registry.resetForTesting();
    window_context.resetForTesting();
    defer window_registry.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x2000, 0x2001);
    defer window_context.pop();

    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectError(
        BridgeError.InvalidParameter,
        bridge.requireWindowHandle("{\"windowId\":\"gone\"}"),
    );
}

test "an action that takes a payload fails without one" {
    // The contract the router broke: `handleMessage` deliberately passes no
    // data, so every action that needs some must report MissingData through it.
    // That is correct behaviour here and a bug at the call site — the router
    // used to send every window message down this path, so setSize, setTitle,
    // setWebSidebarCollapsed and 15 others could never see their arguments.
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectError(BridgeError.MissingData, bridge.setWebSidebarCollapsed(null));
}

test "the same action succeeds when the payload is routed through" {
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();
    bridge.setWindowHandle(@ptrFromInt(0x1000));

    try bridge.setWebSidebarCollapsed("{\"collapsed\":true}");
    try bridge.setWebSidebarCollapsed("{\"collapsed\":false}");
}

test "web sidebar collapse requires a target window" {
    const testing = std.testing;
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectError(
        BridgeError.WindowHandleNotSet,
        bridge.setWebSidebarCollapsed("{\"collapsed\":true}"),
    );
}

test "handleMessageWithData reaches a payload action" {
    // End of the path the router now takes. `handleMessage` would swallow the
    // payload before it got here.
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();
    bridge.setWindowHandle(@ptrFromInt(0x1000));

    try bridge.handleMessageWithData("setWebSidebarCollapsed", "{\"collapsed\":true}");
}

test "open result preserves an app-chosen name as JSON data" {
    const testing = std.testing;
    const name = "settings\"\\line\nnext";
    const result = try formatOpenResult(testing.allocator, name);
    defer testing.allocator.free(result);

    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, result, .{});
    defer parsed.deinit();
    try testing.expectEqualStrings(name, parsed.value.object.get("name").?.string);
}

test "window titles cross the native boundary as decoded JSON text" {
    const testing = std.testing;
    const title = try parseWindowTitle(
        testing.allocator,
        "{\"title\":\"Settings \\\"A\\\\B\\\" \\u2603\\nnext\"}",
    );
    defer testing.allocator.free(title);

    try testing.expectEqualStrings("Settings \"A\\B\" ☃\nnext", title);
}

test "window titles reject malformed escapes and embedded NUL" {
    const testing = std.testing;

    try testing.expectError(
        BridgeError.InvalidJSON,
        parseWindowTitle(testing.allocator, "{\"title\":\"bad\\q\"}"),
    );
    try testing.expectError(
        BridgeError.InvalidParameter,
        parseWindowTitle(testing.allocator, "{\"title\":\"shown\\u0000hidden\"}"),
    );
}

test "window opacity accepts the complete JSON number grammar" {
    const testing = std.testing;

    try testing.expectApproxEqAbs(@as(f64, 0.0000001), try parseOpacity("{\"value\":1e-7}"), 0.0000000001);
    try testing.expectApproxEqAbs(@as(f64, 0.25), try parseOpacity("{\"opacity\":2.5E-1}"), 0.0000000001);
    try testing.expectEqual(@as(f64, 0), try parseOpacity("{\"value\":-0.5}"));
    try testing.expectEqual(@as(f64, 1), try parseOpacity("{\"value\":3}"));
}

test "window opacity rejects a missing or malformed numeric value" {
    const testing = std.testing;

    try testing.expectError(BridgeError.InvalidParameter, parseOpacity("{}"));
    try testing.expectError(BridgeError.InvalidParameter, parseOpacity("{\"value\":null}"));
    try testing.expectError(BridgeError.InvalidParameter, parseOpacity("{\"value\":\"0.5\"}"));
}

test "every typed vibrancy material maps to its AppKit constant" {
    const testing = std.testing;
    const cases = [_]struct { name: []const u8, value: c_long }{
        .{ .name = "appearance-based", .value = 0 },
        .{ .name = "light", .value = 1 },
        .{ .name = "dark", .value = 2 },
        .{ .name = "titlebar", .value = 3 },
        .{ .name = "selection", .value = 4 },
        .{ .name = "menu", .value = 5 },
        .{ .name = "popover", .value = 6 },
        .{ .name = "sidebar", .value = 7 },
        .{ .name = "header", .value = 10 },
        .{ .name = "sheet", .value = 11 },
        .{ .name = "window", .value = 12 },
        .{ .name = "hud", .value = 13 },
        .{ .name = "fullscreen-ui", .value = 15 },
        .{ .name = "tooltip", .value = 17 },
        .{ .name = "content", .value = 18 },
        .{ .name = "under-window", .value = 21 },
        .{ .name = "under-page", .value = 22 },
    };

    for (cases) |case| {
        const json = try std.fmt.allocPrint(testing.allocator, "{{\"vibrancy\":\"{s}\"}}", .{case.name});
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(?c_long, case.value), try parseVibrancyMaterial(testing.allocator, json));
    }
}

test "vibrancy removal and invalid materials are explicit" {
    const testing = std.testing;

    try testing.expectEqual(@as(?c_long, null), try parseVibrancyMaterial(testing.allocator, null));
    try testing.expectEqual(@as(?c_long, null), try parseVibrancyMaterial(testing.allocator, "{\"vibrancy\":null}"));
    try testing.expectEqual(@as(?c_long, null), try parseVibrancyMaterial(testing.allocator, "{ \"material\" : \"\" }"));
    try testing.expectEqual(@as(?c_long, 7), try parseVibrancyMaterial(testing.allocator, "{\"material\":\"\\u0073idebar\"}"));
    try testing.expectError(BridgeError.InvalidParameter, parseVibrancyMaterial(testing.allocator, "{\"vibrancy\":\"unknown\"}"));
    try testing.expectError(BridgeError.InvalidParameter, parseVibrancyMaterial(testing.allocator, "{\"vibrancy\":7}"));
    try testing.expectError(BridgeError.InvalidJSON, parseVibrancyMaterial(testing.allocator, "not json"));
}

test "the current-window alias cannot name a child window" {
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectError(
        BridgeError.InvalidParameter,
        bridge.open("{\"name\":\"main\",\"html\":\"<p>orphan</p>\"}", false),
    );
}

test "a child name containing NUL is refused before native creation" {
    const testing = std.testing;
    var bridge = WindowBridge.init(testing.allocator);
    defer bridge.deinit();

    try testing.expectError(
        BridgeError.InvalidParameter,
        bridge.open("{\"name\":\"settings\\u0000hidden\",\"html\":\"<p>orphan</p>\"}", false),
    );
}

/// A data store name (#589): 1 to 64 letters, digits, `.`, `_` or `-`, so it
/// can never be confused with a path or carry anything a log would mangle.
fn validDataStoreName(name: []const u8) bool {
    if (name.len == 0 or name.len > 64) return false;
    for (name) |c| if (!(std.ascii.isAlphanumeric(c) or c == '.' or c == '_' or c == '-')) return false;
    return true;
}

test "data store names are short and plain" {
    try std.testing.expect(validDataStoreName("x-session"));
    try std.testing.expect(validDataStoreName("profile_2.main"));
    try std.testing.expect(!validDataStoreName(""));
    try std.testing.expect(!validDataStoreName("../escape"));
    try std.testing.expect(!validDataStoreName("has space"));
    var long: [65]u8 = undefined;
    @memset(&long, 'a');
    try std.testing.expect(!validDataStoreName(&long));
    try std.testing.expect(validDataStoreName(long[0..64]));
}
