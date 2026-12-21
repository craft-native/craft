const std = @import("std");
const builtin = @import("builtin");
const logging = @import("logging.zig");

const log = logging.menu;

/// System Tray Menu Implementation
/// Handles creation and management of context menus for system tray icons
/// Supports macOS, Windows, and Linux platforms

// Objective-C runtime types (manual declarations for Zig 0.16+ compatibility)
const objc = if (builtin.target.os.tag == .macos) struct {
    pub const id = ?*anyopaque;
    pub const Class = ?*anyopaque;
    pub const SEL = ?*anyopaque;
    pub const IMP = ?*anyopaque;
    pub const BOOL = bool;

    pub extern "objc" fn objc_getClass(name: [*:0]const u8) Class;
    pub extern "objc" fn sel_registerName(name: [*:0]const u8) SEL;
    pub extern "objc" fn objc_msgSend() void;
    pub extern "objc" fn objc_allocateClassPair(superclass: Class, name: [*:0]const u8, extraBytes: usize) Class;
    pub extern "objc" fn objc_registerClassPair(cls: Class) void;
    pub extern "objc" fn class_addMethod(cls: Class, name: SEL, imp: IMP, types: [*:0]const u8) BOOL;
} else struct {
    pub const id = *anyopaque;
    pub const Class = *anyopaque;
    pub const SEL = *anyopaque;
};

// Helper functions for Objective-C message sending
fn getClass(name: [*:0]const u8) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const class_ptr = objc.objc_getClass(name);
    return @ptrCast(@alignCast(class_ptr));
}

fn msgSend0(target: anytype, selector: [*:0]const u8) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, objc.sel_registerName(selector));
}

fn msgSend1(target: anytype, selector: [*:0]const u8, arg1: anytype) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1)) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, objc.sel_registerName(selector), arg1);
}

fn msgSend2(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg1);
    const Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg2);
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, Arg1Type, Arg2Type) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    const typed_arg1: Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) null else arg1;
    const typed_arg2: Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) null else arg2;
    return msg(target, objc.sel_registerName(selector), typed_arg1, typed_arg2);
}

fn msgSendVoid1(target: anytype, selector: [*:0]const u8, arg1: anytype) void {
    if (builtin.target.os.tag != .macos) unreachable;
    const Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg1);
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, Arg1Type) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    const typed_arg1: Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) null else arg1;
    msg(target, objc.sel_registerName(selector), typed_arg1);
}

fn msgSend4(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype, arg3: anytype) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1), @TypeOf(arg2), @TypeOf(arg3)) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, objc.sel_registerName(selector), arg1, arg2, arg3);
}

fn createNSString(str: []const u8) if (builtin.target.os.tag == .macos) objc.id else *anyopaque {
    if (builtin.target.os.tag != .macos) unreachable;
    const NSString = getClass("NSString");

    // Create a null-terminated copy for stringWithUTF8String:
    const cstr = @import("memory.zig").dupeZ(std.heap.c_allocator, u8, str) catch {
        // If allocation fails, return empty string
        const empty: [*:0]const u8 = @ptrCast("");
        return msgSend1(NSString, "stringWithUTF8String:", empty);
    };
    defer std.heap.c_allocator.free(cstr);

    return msgSend1(NSString, "stringWithUTF8String:", cstr.ptr);
}

/// Shared state snapshot returned by `craft.tray.getState()` on Linux and Windows.
pub const TrayState = struct {
    title: []const u8 = "",
    tooltip: []const u8 = "",
    visible: bool = true,
    has_icon: bool = false,
};

/// Menu item configuration from JavaScript
pub const MenuItemConfig = struct {
    id: ?[]const u8 = null,
    label: ?[]const u8 = null,
    type: []const u8 = "normal", // "normal", "separator", "checkbox", "radio"
    owns_type: bool = false,
    checked: bool = false,
    enabled: bool = true,
    action: ?[]const u8 = null,
    shortcut: ?[]const u8 = null,
    submenu: ?[]const MenuItemConfig = null,
};

const max_submenu_depth: usize = 8;

/// Free a menu tree returned by `parseMenuJSON`.
pub fn freeMenuItems(allocator: std.mem.Allocator, items: []const MenuItemConfig) void {
    for (items) |item| {
        if (item.id) |s| allocator.free(s);
        if (item.label) |s| allocator.free(s);
        if (item.owns_type) allocator.free(item.type);
        if (item.action) |s| allocator.free(s);
        if (item.shortcut) |s| allocator.free(s);
        if (item.submenu) |sub| freeMenuItems(allocator, sub);
    }
    allocator.free(items);
}

/// Parse menu JSON from JavaScript
pub fn parseMenuJSON(allocator: std.mem.Allocator, json_str: []const u8) ![]MenuItemConfig {
    log.debug("parseMenuJSON: input len={}, str={s}", .{ json_str.len, json_str });

    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_str, .{}) catch |err| {
        log.debug("parseMenuJSON: JSON parse error: {}", .{err});
        return err;
    };
    defer parsed.deinit();

    log.debug("parseMenuJSON: JSON parsed successfully", .{});

    const root = parsed.value;
    if (root != .array) {
        log.debug("parseMenuJSON: root is not array", .{});
        return error.InvalidMenuJSON;
    }

    return parseMenuArray(allocator, root.array.items, 0);
}

fn parseMenuArray(allocator: std.mem.Allocator, items_array: []const std.json.Value, depth: usize) anyerror![]MenuItemConfig {
    if (depth > max_submenu_depth) return error.InvalidMenuJSON;
    var items = try allocator.alloc(MenuItemConfig, items_array.len);
    var parsed_count: usize = 0;
    errdefer freeMenuItems(allocator, items[0..parsed_count]);

    for (items_array, 0..) |item_value, i| {
        items[i] = try parseMenuItem(allocator, item_value, depth);
        parsed_count += 1;
    }
    return items;
}

fn parseMenuItem(allocator: std.mem.Allocator, value: std.json.Value, depth: usize) anyerror!MenuItemConfig {
    if (value != .object) return error.InvalidMenuItem;

    const obj = value.object;
    var item = MenuItemConfig{};
    errdefer {
        if (item.id) |s| allocator.free(s);
        if (item.label) |s| allocator.free(s);
        if (item.owns_type) allocator.free(item.type);
        if (item.action) |s| allocator.free(s);
        if (item.shortcut) |s| allocator.free(s);
        if (item.submenu) |sub| freeMenuItems(allocator, sub);
    }

    if (obj.get("id")) |id_val| {
        if (id_val == .string) {
            item.id = try allocator.dupe(u8, id_val.string);
        }
    }

    if (obj.get("label")) |label_val| {
        if (label_val == .string) {
            item.label = try allocator.dupe(u8, label_val.string);
        }
    }

    if (obj.get("type")) |type_val| {
        if (type_val == .string) {
            item.type = try allocator.dupe(u8, type_val.string);
            item.owns_type = true;
        }
    }

    if (obj.get("checked")) |checked_val| {
        if (checked_val == .bool) {
            item.checked = checked_val.bool;
        }
    }

    if (obj.get("enabled")) |enabled_val| {
        if (enabled_val == .bool) {
            item.enabled = enabled_val.bool;
        }
    }

    if (obj.get("action")) |action_val| {
        if (action_val == .string) {
            item.action = try allocator.dupe(u8, action_val.string);
        }
    }

    if (obj.get("shortcut")) |shortcut_val| {
        if (shortcut_val == .string) {
            item.shortcut = try allocator.dupe(u8, shortcut_val.string);
        }
    }

    if (obj.get("submenu")) |submenu_val| {
        if (submenu_val == .array) {
            item.submenu = try parseMenuArray(allocator, submenu_val.array.items, depth + 1);
        }
    }

    return item;
}

// Primary window references for menu actions. Runtime-created windows call the
// same setup path, but a window with no sender context must stay anchored to
// the app's first page rather than whichever child was constructed last.
var global_webview: ?*anyopaque = null;
var global_window_handle: ?*anyopaque = null;

pub fn setGlobalWebView(webview: *anyopaque) void {
    if (global_webview == null) global_webview = webview;
}

pub fn setGlobalWindow(window: *anyopaque) void {
    if (global_window_handle == null) global_window_handle = window;
}

/// Keep the initial destination while it lives, and forget it on permanent teardown.
pub fn forgetWindow(window: *anyopaque, webview: ?*anyopaque) void {
    if (global_window_handle == window) global_window_handle = null;
    if (webview != null and global_webview == webview) global_webview = null;
}

pub fn getGlobalWindow() ?*anyopaque {
    return global_window_handle;
}

pub fn getGlobalWebView() ?*anyopaque {
    return global_webview;
}

/// Menu action callback - called when a menu item is clicked
pub export fn menuActionCallback(self: objc.id, _: objc.SEL, sender: objc.id) void {
    _ = self;

    if (builtin.target.os.tag != .macos) return;

    // Get the action string from the menu item's represented object
    const represented_object = msgSend0(sender, "representedObject");
    if (represented_object == null) return;

    // Get the C string from NSString
    const action_cstr = @as([*:0]const u8, @ptrCast(msgSend0(represented_object, "UTF8String")));
    const action_str = std.mem.span(action_cstr);

    log.debug("Triggered: {s}", .{action_str});

    // Handle built-in actions
    if (std.mem.eql(u8, action_str, "show")) {
        // If menu bar is collapsed, expand it first
        const menubar_collapse = @import("menubar_collapse.zig");
        if (menubar_collapse.isCollapsed()) {
            menubar_collapse.expand();
            log.debug("Menu bar expanded via show action", .{});
        }

        const tray_popover = @import("tray_popover.zig");
        if (tray_popover.owns(global_window_handle)) {
            tray_popover.show();
        } else if (global_window_handle) |window| {
            const macos = @import("macos.zig");
            // Activate the app first (required for menubar-only/accessory apps)
            const NSApp = getClass("NSApplication");
            const nsapp = msgSend0(NSApp, "sharedApplication");
            msgSendVoid1(nsapp, "activateIgnoringOtherApps:", @as(c_int, 1));
            macos.showWindow(window);
            log.debug("Window shown", .{});
        } else {
            log.debug("WARNING: global_window_handle is null, cannot show window", .{});
        }
    } else if (std.mem.eql(u8, action_str, "hide")) {
        const tray_popover = @import("tray_popover.zig");
        if (tray_popover.owns(global_window_handle)) {
            tray_popover.hide();
        } else if (global_window_handle) |window| {
            const macos = @import("macos.zig");
            macos.hideWindow(window);
        }
    } else if (std.mem.eql(u8, action_str, "toggle")) {
        const tray_popover = @import("tray_popover.zig");
        if (tray_popover.owns(global_window_handle)) {
            tray_popover.toggle();
        } else if (global_window_handle) |window| {
            const macos = @import("macos.zig");
            macos.toggleWindow(window);
        }
    } else if (std.mem.eql(u8, action_str, "quit")) {
        // Restore any hidden menubar items before quitting
        const menubar_collapse = @import("menubar_collapse.zig");
        menubar_collapse.cleanup();

        const NSApp = getClass("NSApplication");
        const app = msgSend0(NSApp, "sharedApplication");
        msgSendVoid1(app, "terminate:", null);
    } else if (std.mem.eql(u8, action_str, "preferences") or std.mem.eql(u8, action_str, "about")) {
        // Built-in actions that show the window
        if (global_window_handle) |window| {
            const macos = @import("macos.zig");
            // Activate the app first (required for menubar-only/accessory apps)
            const NSApp_pref = getClass("NSApplication");
            const nsapp_pref = msgSend0(NSApp_pref, "sharedApplication");
            msgSendVoid1(nsapp_pref, "activateIgnoringOtherApps:", @as(c_int, 1));
            macos.showWindow(window);
        }
        // Also dispatch to JS so the app can handle it (e.g., navigate to preferences view)
        if (global_webview) |webview| {
            const webview_id: objc.id = @ptrFromInt(@intFromPtr(webview));
            dispatchMenuActionToJS(webview_id, action_str) catch |err| {
                log.debug("Failed to dispatch to JS: {}", .{err});
            };
        }
    } else if (std.mem.eql(u8, action_str, "toggleMenubar")) {
        // Built-in: toggle menu bar collapse directly
        const menubar_collapse = @import("menubar_collapse.zig");
        menubar_collapse.toggle();
    } else {
        // Dispatch custom action to JavaScript
        log.debug("Custom action - dispatching to JS", .{});
        if (global_webview) |webview| {
            log.debug("Webview found, sending to JS", .{});
            const webview_id: objc.id = @ptrFromInt(@intFromPtr(webview));
            dispatchMenuActionToJS(webview_id, action_str) catch |err| {
                log.debug("Failed to dispatch to JS: {}", .{err});
            };
        } else {
            log.debug("ERROR: No global webview set!", .{});
        }
    }
}

// Queue for pending menu actions (owns copied bytes so replacing a menu never
// leaves a queued action pointing at freed strings).
const ActionSlot = struct {
    buf: [128]u8 = undefined,
    len: usize = 0,
};

const ActionQueue = struct {
    items: [16]ActionSlot = @splat(.{}),
    head: usize = 0,
    tail: usize = 0,
    count: usize = 0,

    fn push(self: *ActionQueue, action: []const u8) void {
        if (self.count >= 16 or action.len == 0 or action.len > 128) return;
        @memcpy(self.items[self.tail].buf[0..action.len], action);
        self.items[self.tail].len = action.len;
        self.tail = (self.tail + 1) % 16;
        self.count += 1;
    }

    fn popInto(self: *ActionQueue, out: *[128]u8) ?[]const u8 {
        if (self.count == 0) return null;
        const slot = self.items[self.head];
        self.head = (self.head + 1) % 16;
        self.count -= 1;
        @memcpy(out[0..slot.len], slot.buf[0..slot.len]);
        return out[0..slot.len];
    }
};

var action_queue = ActionQueue{};
var last_popped_action: [128]u8 = undefined;
var portable_click_pending: bool = false;

pub fn enqueuePendingAction(action: []const u8) void {
    action_queue.push(action);
}

pub fn markPendingClick() void {
    portable_click_pending = true;
}

pub fn takePendingClick() bool {
    if (!portable_click_pending) return false;
    portable_click_pending = false;
    return true;
}

pub fn hasPendingAction() bool {
    return action_queue.count > 0;
}

pub fn pollPendingActions(allocator: std.mem.Allocator) ![]const u8 {
    if (getPendingAction()) |action| {
        log.debug("Polled action: {s}", .{action});
        return try allocator.dupe(u8, action);
    }
    return "";
}

pub fn getPendingAction() ?[]const u8 {
    return action_queue.popInto(&last_popped_action);
}

/// `__craftDeliverAction('<action>')`, with the action escaped so a `'`, `\`
/// or newline in it cannot close the string literal and run as script. Null if
/// it does not fit in `buf`.
pub fn deliverActionScript(buf: []u8, action: []const u8) ?[]const u8 {
    var esc_buf: [200]u8 = undefined;
    var esc_len: usize = 0;
    for (action) |c| {
        const repl: []const u8 = switch (c) {
            '\\' => "\\\\",
            '\'' => "\\'",
            '\n' => "\\n",
            '\r' => "\\r",
            '<' => "\\x3c",
            else => &[_]u8{c},
        };
        if (esc_len + repl.len > esc_buf.len) return null;
        @memcpy(esc_buf[esc_len..][0..repl.len], repl);
        esc_len += repl.len;
    }
    return std.fmt.bufPrint(buf, "if(window.__craftDeliverAction)window.__craftDeliverAction('{s}');", .{esc_buf[0..esc_len]}) catch null;
}

/// Hand a menu action to the page now, and queue it for the page's poll only if
/// that fails.
///
/// Queuing was the only path, and the poll runs on a page timer that WebKit
/// throttles to about once a second while the window is unshown - which a tray
/// app's window almost always is. Choosing Pause from the menu took a second to
/// pause. See `tray_click.deliverClick` for the same fix to a left click.
fn dispatchMenuActionToJS(webview: objc.id, action: []const u8) !void {
    var buf: [256]u8 = undefined;
    if (webview != null) {
        if (deliverActionScript(&buf, action)) |js| {
            if (@import("macos.zig").tryEvalJSInWebView(webview, js)) |_| {
                log.debug("Delivered action: {s}", .{action});
                return;
            } else |_| {}
        }
    }
    log.debug("Queuing action: {s}", .{action});
    action_queue.push(action);
}

test "a menu action cannot break out of the delivery script" {
    var buf: [256]u8 = undefined;
    const js = deliverActionScript(&buf, "a'b\\c\n</script>").?;
    try std.testing.expectEqualStrings("if(window.__craftDeliverAction)window.__craftDeliverAction('a\\'b\\\\c\\n\\x3c/script>');", js);
}

test "parseMenuJSON parses nested submenus and frees without leaking" {
    const alloc = std.testing.allocator;
    const json =
        \\[{"label":"Next post","action":"next"},{"type":"separator"},{"label":"More","submenu":[{"label":"Pause","type":"checkbox","checked":true,"action":"pause"}]},{"label":"Quit","action":"quit"}]
    ;
    const items = try parseMenuJSON(alloc, json);
    defer freeMenuItems(alloc, items);
    try std.testing.expectEqual(@as(usize, 4), items.len);
    try std.testing.expectEqualStrings("next", items[0].action.?);
    try std.testing.expectEqualStrings("separator", items[1].type);
    try std.testing.expectEqual(@as(usize, 1), items[2].submenu.?.len);
    try std.testing.expect(items[2].submenu.?[0].checked);
    try std.testing.expectEqualStrings("pause", items[2].submenu.?[0].action.?);
}

test "pending tray actions and clicks copy safely across queue operations" {
    const alloc = std.testing.allocator;
    const tmp = try alloc.dupe(u8, "pause-queue");
    enqueuePendingAction(tmp);
    alloc.free(tmp);
    try std.testing.expect(hasPendingAction());
    try std.testing.expectEqualStrings("pause-queue", getPendingAction().?);
    try std.testing.expect(!hasPendingAction());

    try std.testing.expect(!takePendingClick());
    markPendingClick();
    try std.testing.expect(takePendingClick());
    try std.testing.expect(!takePendingClick());
}

/// Create menu action target
fn createMenuTarget() objc.id {
    if (builtin.target.os.tag != .macos) unreachable;

    // Create a simple NSObject to act as the target
    const NSObject = getClass("NSObject");
    const target = msgSend0(msgSend0(NSObject, "alloc"), "init");

    return target;
}

// Store menu target globally so it doesn't get deallocated
var global_menu_target: ?objc.id = null;

/// Create NSMenu from menu configuration (macOS)
pub fn createNSMenu(allocator: std.mem.Allocator, items: []const MenuItemConfig) !*anyopaque {
    if (builtin.target.os.tag != .macos) return error.PlatformNotSupported;

    _ = allocator;

    // Create menu target if it doesn't exist
    if (global_menu_target == null) {
        global_menu_target = createMenuTarget();
    }

    const NSMenu = getClass("NSMenu");
    const menu = msgSend0(msgSend0(NSMenu, "alloc"), "init");
    // An item's own `enabled` decides. Left on, NSMenu re-enables every item
    // whose target answers its action - all of them, since they share one
    // target - so `enabled: false` was parsed, set, and silently overruled.
    msgSendVoid1(menu, "setAutoenablesItems:", @as(c_int, 0));

    for (items) |item| {
        try addMenuItem(menu, item);
    }

    return @ptrFromInt(@as(usize, @intCast(@intFromPtr(menu))));
}

fn addMenuItem(menu: objc.id, item: MenuItemConfig) !void {
    if (builtin.target.os.tag != .macos) return;

    // Handle separator
    if (std.mem.eql(u8, item.type, "separator")) {
        const NSMenuItem = getClass("NSMenuItem");
        const separator = msgSend0(NSMenuItem, "separatorItem");
        msgSendVoid1(menu, "addItem:", separator);
        return;
    }

    // Create regular menu item
    const NSMenuItem = getClass("NSMenuItem");
    const menu_item = msgSend0(msgSend0(NSMenuItem, "alloc"), "init");

    // Set title
    if (item.label) |label| {
        const title_str = createNSString(label);
        msgSendVoid1(menu_item, "setTitle:", title_str);
    }

    // Set enabled state
    const enabled_val: c_int = if (item.enabled) 1 else 0;
    msgSendVoid1(menu_item, "setEnabled:", enabled_val);

    // Set action if provided
    if (item.action) |action_str| {
        // Set target and action
        if (global_menu_target) |target| {
            msgSendVoid1(menu_item, "setTarget:", target);
        }

        // Register our C function as a method on NSObject
        // This is a bit of a hack - we're adding a method at runtime
        const NSObject = getClass("NSObject");
        const method_sel = objc.sel_registerName("menuAction:");
        const method_imp: objc.IMP = @ptrCast(@constCast(&menuActionCallback));
        const method_types: [*c]const u8 = "v@:@";
        const method_added = objc.class_addMethod(
            @ptrCast(@alignCast(NSObject)),
            method_sel,
            method_imp,
            method_types,
        );
        _ = method_added; // Ignore if already added

        const action_sel = objc.sel_registerName("menuAction:");
        msgSendVoid1(menu_item, "setAction:", action_sel);

        // Store the action string in the menu item's represented object
        const action_ns_str = createNSString(action_str);
        msgSendVoid1(menu_item, "setRepresentedObject:", action_ns_str);
    }

    // Set keyboard shortcut if provided
    if (item.shortcut) |shortcut| {
        const shortcut_str = createNSString(shortcut);
        msgSendVoid1(menu_item, "setKeyEquivalent:", shortcut_str);
    }

    // Add to menu
    msgSendVoid1(menu, "addItem:", menu_item);
}

/// Cleanup menu resources
pub fn destroyNSMenu(menu: *anyopaque) void {
    if (builtin.target.os.tag != .macos) return;

    const ns_menu: objc.id = @ptrFromInt(@intFromPtr(menu));
    _ = msgSend0(ns_menu, "release");
}
