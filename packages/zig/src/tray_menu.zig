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
    type: []const u8 = "normal", // "normal", "separator", "checkbox", "radio", "submenu"
    type_owned: bool = false,
    checked: bool = false,
    enabled: bool = true,
    icon: ?[]const u8 = null,
    action: ?[]const u8 = null,
    shortcut: ?[]const u8 = null,
    submenu: ?[]MenuItemConfig = null,
};

const max_submenu_depth: usize = 8;

/// Free a parsed menu item tree returned by `parseMenuJSON`.
pub fn freeMenuItems(allocator: std.mem.Allocator, items: []const MenuItemConfig) void {
    for (items) |item| {
        freeMenuItemFields(allocator, item);
    }
    allocator.free(items);
}

fn freeMenuItemFields(allocator: std.mem.Allocator, item: MenuItemConfig) void {
    if (item.id) |s| allocator.free(s);
    if (item.label) |s| allocator.free(s);
    if (item.type_owned) allocator.free(item.type);
    if (item.icon) |s| allocator.free(s);
    if (item.action) |s| allocator.free(s);
    if (item.shortcut) |s| allocator.free(s);
    if (item.submenu) |sub| freeMenuItems(allocator, sub);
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

pub const ParseMenuError = error{
    InvalidMenuJSON,
    InvalidMenuItem,
    OutOfMemory,
};

fn parseMenuArray(allocator: std.mem.Allocator, items_array: []const std.json.Value, depth: usize) ParseMenuError![]MenuItemConfig {
    log.debug("parseMenuJSON: array has {} items", .{items_array.len});
    if (depth > max_submenu_depth) return error.InvalidMenuJSON;
    var items = try allocator.alloc(MenuItemConfig, items_array.len);
    var initialized: usize = 0;
    errdefer {
        for (items[0..initialized]) |item| freeMenuItemFields(allocator, item);
        allocator.free(items);
    }

    for (items_array, 0..) |item_value, i| {
        log.debug("parseMenuJSON: parsing item {}", .{i});
        items[i] = parseMenuItem(allocator, item_value, depth) catch |err| {
            log.debug("parseMenuJSON: item {} parse error: {}", .{ i, err });
            return err;
        };
        initialized += 1;
    }
    return items;
}

fn parseMenuItem(allocator: std.mem.Allocator, value: std.json.Value, depth: usize) ParseMenuError!MenuItemConfig {
    if (value != .object) return error.InvalidMenuItem;

    const obj = value.object;
    var item = MenuItemConfig{};
    errdefer freeMenuItemFields(allocator, item);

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
            item.type_owned = true;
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

    if (obj.get("icon")) |icon_val| {
        if (icon_val == .string and icon_val.string.len > 0) {
            item.icon = try allocator.dupe(u8, icon_val.string);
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

    if (obj.get("submenu")) |sub_val| {
        if (sub_val == .array) {
            item.submenu = try parseMenuArray(allocator, sub_val.array.items, depth + 1);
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
        addMenuItem(menu, item);
    }

    return @ptrFromInt(@as(usize, @intCast(@intFromPtr(menu))));
}

const NSEventModifierFlagShift: c_ulong = 1 << 17;
const NSEventModifierFlagControl: c_ulong = 1 << 18;
const NSEventModifierFlagOption: c_ulong = 1 << 19;
const NSEventModifierFlagCommand: c_ulong = 1 << 20;

pub const ShortcutSpec = struct {
    key_buf: [8]u8 = undefined,
    key_len: usize = 0,
    modifier_mask: c_ulong = 0,

    pub fn key(self: *const ShortcutSpec) []const u8 {
        return self.key_buf[0..self.key_len];
    }
};

/// Parse a human-readable accelerator like `"Cmd+Shift+C"`, `"Cmd+,"`, or `"⌘⇧B"`
/// into an AppKit keyEquivalent + NSEventModifierFlags mask.
pub fn parseShortcut(shortcut: []const u8) ShortcutSpec {
    var spec = ShortcutSpec{};
    const trimmed = std.mem.trim(u8, shortcut, " \t");
    if (trimmed.len == 0) return spec;

    var key_part: []const u8 = "";
    var parts = std.mem.splitScalar(u8, trimmed, '+');
    while (parts.next()) |raw_part| {
        const part = std.mem.trim(u8, raw_part, " \t");
        if (part.len == 0) continue;

        if (std.ascii.eqlIgnoreCase(part, "cmd") or
            std.ascii.eqlIgnoreCase(part, "command") or
            std.ascii.eqlIgnoreCase(part, "meta") or
            std.ascii.eqlIgnoreCase(part, "super") or
            std.ascii.eqlIgnoreCase(part, "cmdorctrl") or
            std.mem.eql(u8, part, "⌘"))
        {
            spec.modifier_mask |= NSEventModifierFlagCommand;
        } else if (std.ascii.eqlIgnoreCase(part, "shift") or std.mem.eql(u8, part, "⇧")) {
            spec.modifier_mask |= NSEventModifierFlagShift;
        } else if (std.ascii.eqlIgnoreCase(part, "alt") or
            std.ascii.eqlIgnoreCase(part, "opt") or
            std.ascii.eqlIgnoreCase(part, "option") or
            std.mem.eql(u8, part, "⌥"))
        {
            spec.modifier_mask |= NSEventModifierFlagOption;
        } else if (std.ascii.eqlIgnoreCase(part, "ctrl") or
            std.ascii.eqlIgnoreCase(part, "control") or
            std.mem.eql(u8, part, "⌃"))
        {
            spec.modifier_mask |= NSEventModifierFlagControl;
        } else {
            key_part = part;
        }
    }

    if (key_part.len == 0) return spec;

    if (std.ascii.eqlIgnoreCase(key_part, "space")) {
        spec.key_buf[0] = ' ';
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "enter") or std.ascii.eqlIgnoreCase(key_part, "return")) {
        spec.key_buf[0] = '\r';
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "tab")) {
        spec.key_buf[0] = '\t';
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "escape") or std.ascii.eqlIgnoreCase(key_part, "esc")) {
        spec.key_buf[0] = 0x1b;
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "backspace")) {
        spec.key_buf[0] = 0x08;
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "comma")) {
        spec.key_buf[0] = ',';
        spec.key_len = 1;
    } else if (std.ascii.eqlIgnoreCase(key_part, "plus")) {
        spec.key_buf[0] = '+';
        spec.key_len = 1;
    } else if (key_part.len == 1) {
        spec.key_buf[0] = std.ascii.toLower(key_part[0]);
        spec.key_len = 1;
    } else if (key_part.len <= spec.key_buf.len) {
        for (key_part, 0..) |ch, idx| {
            spec.key_buf[idx] = std.ascii.toLower(ch);
        }
        spec.key_len = key_part.len;
    }

    return spec;
}

fn addMenuItem(menu: objc.id, item: MenuItemConfig) void {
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
    defer _ = msgSend0(menu_item, "release");

    // Set title
    if (item.label) |label| {
        const title_str = createNSString(label);
        msgSendVoid1(menu_item, "setTitle:", title_str);
    }

    // Set enabled state
    const enabled_val: c_int = if (item.enabled) 1 else 0;
    msgSendVoid1(menu_item, "setEnabled:", enabled_val);

    // Set checked state (NSControlStateValueOn = 1, NSControlStateValueOff = 0)
    const state_val: c_long = if (item.checked) 1 else 0;
    msgSendVoid1(menu_item, "setState:", state_val);

    // Set SF Symbol icon if provided
    if (item.icon) |icon_name| {
        const icons = @import("icons.zig");
        const resolved = if (icons.getIconByName(icon_name)) |ic| blk: {
            const platform_ic = icons.getPlatformIcon(ic);
            if (platform_ic.kind == .sf_symbol and platform_ic.value.len > 0) {
                break :blk platform_ic.value;
            }
            break :blk icon_name;
        } else icon_name;

        const NSImage = getClass("NSImage");
        const ns_icon_name = createNSString(resolved);
        const image = msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", ns_icon_name, null);
        if (image != null) {
            msgSendVoid1(image, "setTemplate:", @as(c_int, 1));
            msgSendVoid1(menu_item, "setImage:", image);
        }
    }

    // Handle submenu items recursively
    if (item.submenu) |sub_items| {
        const NSMenu = getClass("NSMenu");
        const sub_menu = msgSend0(msgSend0(NSMenu, "alloc"), "init");
        defer _ = msgSend0(sub_menu, "release");
        msgSendVoid1(sub_menu, "setAutoenablesItems:", @as(c_int, 0));
        for (sub_items) |sub_item| {
            addMenuItem(sub_menu, sub_item);
        }
        msgSendVoid1(menu_item, "setSubmenu:", sub_menu);
    } else if (item.action) |action_str| {
        // Set target and action
        if (global_menu_target) |target| {
            msgSendVoid1(menu_item, "setTarget:", target);
        }

        // Register our C function as a method on NSObject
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
        const spec = parseShortcut(shortcut);
        if (spec.key().len > 0) {
            const shortcut_str = createNSString(spec.key());
            msgSendVoid1(menu_item, "setKeyEquivalent:", shortcut_str);
            if (spec.modifier_mask != 0) {
                msgSendVoid1(menu_item, "setKeyEquivalentModifierMask:", spec.modifier_mask);
            }
        }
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

/// Upper bound on decoded tray icon payloads (1 MiB) so malformed data URIs or
/// oversized icon files cannot exhaust host memory.
pub const max_icon_bytes: usize = 1024 * 1024;

pub const TrayIconFormat = enum {
    png,
    ico,
    svg,

    pub fn extension(self: TrayIconFormat) []const u8 {
        return switch (self) {
            .png => "png",
            .ico => "ico",
            .svg => "svg",
        };
    }
};

pub const DecodedTrayIcon = struct {
    format: TrayIconFormat,
    bytes: []u8,

    pub fn deinit(self: *DecodedTrayIcon, allocator: std.mem.Allocator) void {
        allocator.free(self.bytes);
        self.bytes = &.{};
    }
};

pub fn hasPngMagic(bytes: []const u8) bool {
    const png_magic = [_]u8{ 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n' };
    return bytes.len >= png_magic.len and std.mem.eql(u8, bytes[0..png_magic.len], &png_magic);
}

fn hasIcoHeader(bytes: []const u8) bool {
    if (bytes.len < 6) return false;
    const reserved = std.mem.readInt(u16, bytes[0..2], .little);
    const kind = std.mem.readInt(u16, bytes[2..4], .little);
    const count = std.mem.readInt(u16, bytes[4..6], .little);
    return reserved == 0 and kind == 1 and count >= 1;
}

fn hasSvgHeader(bytes: []const u8) bool {
    const trimmed = std.mem.trim(u8, bytes, " \t\r\n");
    if (trimmed.len < 4) return false;
    return std.ascii.startsWithIgnoreCase(trimmed, "<svg") or
        (std.ascii.startsWithIgnoreCase(trimmed, "<?xml") and std.mem.indexOf(u8, trimmed, "<svg") != null);
}

/// Decode and validate a `data:image/<mime>;base64,...` tray icon URI.
pub fn decodeIconDataUri(allocator: std.mem.Allocator, uri: []const u8) !DecodedTrayIcon {
    if (!std.mem.startsWith(u8, uri, "data:")) return error.InvalidIconData;
    const comma = std.mem.indexOfScalar(u8, uri, ',') orelse return error.InvalidIconData;
    const header = uri["data:".len..comma];
    if (!std.ascii.endsWithIgnoreCase(header, ";base64")) return error.InvalidIconData;
    const mime_part = header[0 .. header.len - ";base64".len];
    const mime_end = std.mem.indexOfScalar(u8, mime_part, ';') orelse mime_part.len;
    const mime = std.mem.trim(u8, mime_part[0..mime_end], " \t");

    const format: TrayIconFormat = if (std.ascii.eqlIgnoreCase(mime, "image/png"))
        .png
    else if (std.ascii.eqlIgnoreCase(mime, "image/x-icon") or std.ascii.eqlIgnoreCase(mime, "image/vnd.microsoft.icon"))
        .ico
    else if (std.ascii.eqlIgnoreCase(mime, "image/svg+xml"))
        .svg
    else
        return error.UnsupportedIconFormat;

    const raw_payload = uri[comma + 1 ..];
    // Reject obvious oversized inputs before stripping whitespace or allocating.
    const max_encoded = ((max_icon_bytes + 2) / 3) * 4;
    var compact: std.ArrayListUnmanaged(u8) = .empty;
    defer compact.deinit(allocator);
    for (raw_payload) |ch| {
        if (ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n') continue;
        if (compact.items.len >= max_encoded) return error.IconTooLarge;
        try compact.append(allocator, ch);
    }
    if (compact.items.len == 0) return error.InvalidIconData;

    const decoded_len = std.base64.standard.Decoder.calcSizeForSlice(compact.items) catch return error.InvalidIconData;
    if (decoded_len == 0) return error.InvalidIconData;
    if (decoded_len > max_icon_bytes) return error.IconTooLarge;

    const bytes = try allocator.alloc(u8, decoded_len);
    errdefer allocator.free(bytes);
    std.base64.standard.Decoder.decode(bytes, compact.items) catch return error.InvalidIconData;

    const valid = switch (format) {
        .png => hasPngMagic(bytes),
        .ico => hasIcoHeader(bytes) and selectBestIcoEntry(bytes) != null,
        .svg => hasSvgHeader(bytes),
    };
    if (!valid) return error.InvalidIconData;

    return .{ .format = format, .bytes = bytes };
}

/// Select the highest-resolution valid image resource entry inside a Windows
/// `.ico` container so Win32 `CreateIconFromResourceEx` can construct an HICON.
pub fn selectBestIcoEntry(ico_bytes: []const u8) ?[]const u8 {
    if (!hasIcoHeader(ico_bytes)) return null;
    const count: usize = @min(std.mem.readInt(u16, ico_bytes[4..6], .little), 64);
    const dir_end = std.math.add(usize, 6, count * 16) catch return null;
    if (dir_end > ico_bytes.len) return null;

    var best_slice: ?[]const u8 = null;
    var best_area: u32 = 0;
    var best_bpp: u16 = 0;

    for (0..count) |idx| {
        const entry = ico_bytes[6 + idx * 16 .. 6 + (idx + 1) * 16];
        const width: u32 = if (entry[0] == 0) 256 else entry[0];
        const height: u32 = if (entry[1] == 0) 256 else entry[1];
        const bpp = std.mem.readInt(u16, entry[6..8], .little);
        const res_size: usize = std.mem.readInt(u32, entry[8..12], .little);
        const res_offset: usize = std.mem.readInt(u32, entry[12..16], .little);
        if (res_size == 0 or res_offset < dir_end) continue;
        const end = std.math.add(usize, res_offset, res_size) catch continue;
        if (end > ico_bytes.len) continue;

        const area = width * height;
        if (best_slice == null or area > best_area or (area == best_area and bpp > best_bpp)) {
            best_slice = ico_bytes[res_offset..end];
            best_area = area;
            best_bpp = bpp;
        }
    }
    return best_slice;
}

test "decodeIconDataUri decodes valid PNG, ICO, and SVG icons and rejects malformed input (#588)" {
    const allocator = std.testing.allocator;

    // 1. Valid PNG header with embedded whitespace in base64
    const png_bytes = [_]u8{ 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 0, 0, 0, 13 };
    var png_b64_buf: [64]u8 = undefined;
    const png_b64 = std.base64.standard.Encoder.encode(&png_b64_buf, &png_bytes);
    const png_uri = try std.fmt.allocPrint(allocator, "data:image/png;base64, {s}\n", .{png_b64});
    defer allocator.free(png_uri);

    var decoded_png = try decodeIconDataUri(allocator, png_uri);
    defer decoded_png.deinit(allocator);
    try std.testing.expectEqual(TrayIconFormat.png, decoded_png.format);
    try std.testing.expectEqualSlices(u8, &png_bytes, decoded_png.bytes);

    // 2. Wrong magic bytes for PNG are rejected
    try std.testing.expectError(error.InvalidIconData, decodeIconDataUri(allocator, "data:image/png;base64,bm90LXBuZw=="));
    // 3. Unsupported MIME type is rejected
    try std.testing.expectError(error.UnsupportedIconFormat, decodeIconDataUri(allocator, "data:text/plain;base64,aGVsbG8="));
    // 4. Non-base64 data URI is rejected
    try std.testing.expectError(error.InvalidIconData, decodeIconDataUri(allocator, "data:image/png,raw"));

    // 5. Valid SVG
    const svg_raw = "<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>";
    var svg_b64_buf: [128]u8 = undefined;
    const svg_b64 = std.base64.standard.Encoder.encode(&svg_b64_buf, svg_raw);
    const svg_uri = try std.fmt.allocPrint(allocator, "data:image/svg+xml;charset=utf-8;base64,{s}", .{svg_b64});
    defer allocator.free(svg_uri);

    var decoded_svg = try decodeIconDataUri(allocator, svg_uri);
    defer decoded_svg.deinit(allocator);
    try std.testing.expectEqual(TrayIconFormat.svg, decoded_svg.format);
    try std.testing.expectEqualSlices(u8, svg_raw, decoded_svg.bytes);

    // 6. Multi-entry ICO selects 256x256 (0x0 byte encoding) over 16x16
    var ico = std.mem.zeroes([6 + 32 + 12]u8);
    std.mem.writeInt(u16, ico[0..2], 0, .little);
    std.mem.writeInt(u16, ico[2..4], 1, .little);
    std.mem.writeInt(u16, ico[4..6], 2, .little);
    // Entry 0: 16x16, 4 bytes at offset 38
    ico[6] = 16;
    ico[7] = 16;
    std.mem.writeInt(u16, ico[12..14], 32, .little);
    std.mem.writeInt(u32, ico[14..18], 4, .little);
    std.mem.writeInt(u32, ico[18..22], 38, .little);
    // Entry 1: 256x256 (encoded as 0,0), 8 bytes at offset 42
    ico[22] = 0;
    ico[23] = 0;
    std.mem.writeInt(u16, ico[28..30], 32, .little);
    std.mem.writeInt(u32, ico[30..34], 8, .little);
    std.mem.writeInt(u32, ico[34..38], 42, .little);
    @memcpy(ico[38..42], "16px");
    @memcpy(ico[42..50], "256pixel");

    const best = selectBestIcoEntry(&ico).?;
    try std.testing.expectEqualStrings("256pixel", best);

    var ico_b64_buf: [128]u8 = undefined;
    const ico_b64 = std.base64.standard.Encoder.encode(&ico_b64_buf, &ico);
    const ico_uri = try std.fmt.allocPrint(allocator, "data:image/x-icon;base64,{s}", .{ico_b64});
    defer allocator.free(ico_uri);

    var decoded_ico = try decodeIconDataUri(allocator, ico_uri);
    defer decoded_ico.deinit(allocator);
    try std.testing.expectEqual(TrayIconFormat.ico, decoded_ico.format);
    try std.testing.expectEqualStrings("256pixel", selectBestIcoEntry(decoded_ico.bytes).?);
}

test "parseShortcut splits modifiers and lowercases key equivalents" {
    const c = parseShortcut("Cmd+Shift+C");
    try std.testing.expectEqualStrings("c", c.key());
    try std.testing.expectEqual(NSEventModifierFlagCommand | NSEventModifierFlagShift, c.modifier_mask);

    const prefs = parseShortcut("Cmd+,");
    try std.testing.expectEqualStrings(",", prefs.key());
    try std.testing.expectEqual(NSEventModifierFlagCommand, prefs.modifier_mask);

    const opt = parseShortcut("Option+Ctrl+K");
    try std.testing.expectEqualStrings("k", opt.key());
    try std.testing.expectEqual(NSEventModifierFlagOption | NSEventModifierFlagControl, opt.modifier_mask);
}

test "parseMenuJSON preserves checked, icon, shortcut, and nested submenus without leaks" {
    const json =
        \\[{"label":"1 hour","action":"duration:60","type":"radio","checked":true,"icon":"clock","shortcut":"Cmd+Shift+C"},
        \\ {"label":"More durations","type":"submenu","submenu":[{"label":"5 minutes","action":"duration:5","checked":false}]}]
    ;
    const items = try parseMenuJSON(std.testing.allocator, json);
    defer freeMenuItems(std.testing.allocator, items);

    try std.testing.expectEqual(@as(usize, 2), items.len);
    try std.testing.expect(items[0].checked);
    try std.testing.expectEqualStrings("clock", items[0].icon.?);
    try std.testing.expectEqualStrings("Cmd+Shift+C", items[0].shortcut.?);
    try std.testing.expect(items[1].submenu != null);
    try std.testing.expectEqual(@as(usize, 1), items[1].submenu.?.len);
    try std.testing.expectEqualStrings("5 minutes", items[1].submenu.?[0].label.?);
}
