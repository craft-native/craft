//! Native macOS popup / context menus (`craft.menu.popup`) for `craft-runtime`
//! WebView apps (#679).
//!
//! Displays a real AppKit `NSMenu` via `popUpMenuPositioningItem:atLocation:inView:`
//! with system glass/vibrancy, SF Symbol icons, checkmarks, disabled items,
//! separators, keyboard shortcuts, and recursive submenus, resolving back to
//! JavaScript with the selected item ID or `null` if dismissed.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const icons = @import("icons.zig");
const menu_keys = @import("menu_keys.zig");
const window_context = @import("window_context.zig");

pub const max_submenu_depth: usize = 8;

pub const Point = struct {
    x: f64,
    y: f64,
};

pub const Positioning = enum {
    popup,
    context,

    pub fn parse(raw: []const u8) ?Positioning {
        if (std.mem.eql(u8, raw, "popup")) return .popup;
        if (std.mem.eql(u8, raw, "context")) return .context;
        return null;
    }
};

pub const ParsedShortcut = struct {
    key_equiv: []const u8 = "",
    modifier_mask: c_ulong = 0,
};

/// Parse a human shortcut like `"cmd+shift+k"` into AppKit keyEquivalent + NSEventModifierFlags.
pub fn parseShortcut(shortcut: []const u8) ParsedShortcut {
    if (shortcut.len == 0) return .{};
    var result = ParsedShortcut{};
    var it = std.mem.splitScalar(u8, shortcut, '+');
    while (it.next()) |raw_tok| {
        const tok = std.mem.trim(u8, raw_tok, " \t");
        if (tok.len == 0) continue;
        if (it.peek() == null) {
            result.key_equiv = menu_keys.keyEquivalent(tok);
            break;
        }
        if (std.ascii.eqlIgnoreCase(tok, "cmd") or std.ascii.eqlIgnoreCase(tok, "command") or std.ascii.eqlIgnoreCase(tok, "meta")) {
            result.modifier_mask |= (1 << 20);
        } else if (std.ascii.eqlIgnoreCase(tok, "ctrl") or std.ascii.eqlIgnoreCase(tok, "control")) {
            result.modifier_mask |= (1 << 18);
        } else if (std.ascii.eqlIgnoreCase(tok, "alt") or std.ascii.eqlIgnoreCase(tok, "opt") or std.ascii.eqlIgnoreCase(tok, "option")) {
            result.modifier_mask |= (1 << 19);
        } else if (std.ascii.eqlIgnoreCase(tok, "shift")) {
            result.modifier_mask |= (1 << 17);
        }
    }
    return result;
}

/// Convert a CSS top-left viewport point into the positioning `NSView`'s coordinates.
pub fn viewportPointToViewPoint(x: f64, y: f64, view_height: f64, is_flipped: bool) Point {
    if (is_flipped) return .{ .x = x, .y = y };
    return .{ .x = x, .y = view_height - y };
}

pub const PopupMenuItem = struct {
    id: ?[]u8 = null,
    label: []u8,
    separator: bool = false,
    checked: bool = false,
    enabled: bool = true,
    icon: ?[]u8 = null,
    shortcut: ?[]u8 = null,
    submenu: []PopupMenuItem = &.{},

    pub fn deinit(self: *PopupMenuItem, allocator: std.mem.Allocator) void {
        if (self.id) |s| allocator.free(s);
        allocator.free(self.label);
        if (self.icon) |s| allocator.free(s);
        if (self.shortcut) |s| allocator.free(s);
        for (self.submenu) |*child| child.deinit(allocator);
        if (self.submenu.len > 0) allocator.free(self.submenu);
    }
};

pub const PopupMenuSpec = struct {
    items: []PopupMenuItem = &.{},
    x: ?f64 = null,
    y: ?f64 = null,
    selected_id: ?[]u8 = null,
    positioning: Positioning = .context,
    min_width: ?f64 = null,

    pub fn deinit(self: *PopupMenuSpec, allocator: std.mem.Allocator) void {
        for (self.items) |*item| item.deinit(allocator);
        if (self.items.len > 0) allocator.free(self.items);
        if (self.selected_id) |s| allocator.free(s);
    }
};

fn jsonStringField(obj: std.json.ObjectMap, key: []const u8) ?[]const u8 {
    const val = obj.get(key) orelse return null;
    return if (val == .string and val.string.len > 0) val.string else null;
}

fn jsonBoolField(obj: std.json.ObjectMap, key: []const u8) ?bool {
    const val = obj.get(key) orelse return null;
    return if (val == .bool) val.bool else null;
}

fn jsonFloatField(obj: std.json.ObjectMap, key: []const u8) ?f64 {
    const val = obj.get(key) orelse return null;
    return switch (val) {
        .integer => |n| @floatFromInt(n),
        .float => |f| if (std.math.isFinite(f)) f else null,
        else => null,
    };
}

fn containsNul(text: []const u8) bool {
    return std.mem.indexOfScalar(u8, text, 0) != null;
}

fn parseItemsArray(allocator: std.mem.Allocator, arr: std.json.Array, depth: usize) ![]PopupMenuItem {
    if (depth > max_submenu_depth) return error.InvalidParameter;
    var list: std.ArrayListUnmanaged(PopupMenuItem) = .empty;
    errdefer {
        for (list.items) |*item| item.deinit(allocator);
        list.deinit(allocator);
    }

    for (arr.items) |entry| {
        if (entry != .object) continue;
        const obj = entry.object;
        const type_str = jsonStringField(obj, "type") orelse "";
        const is_sep = (jsonBoolField(obj, "separator") orelse false) or std.mem.eql(u8, type_str, "separator");
        if (is_sep) {
            try list.append(allocator, .{
                .label = try allocator.dupe(u8, ""),
                .separator = true,
            });
            continue;
        }

        const id_raw = jsonStringField(obj, "id") orelse jsonStringField(obj, "value");
        const label_raw = jsonStringField(obj, "label") orelse jsonStringField(obj, "title") orelse id_raw orelse continue;
        if (containsNul(label_raw)) return error.InvalidParameter;
        if (id_raw) |raw| if (containsNul(raw)) return error.InvalidParameter;

        const id_copy: ?[]u8 = if (id_raw) |raw| try allocator.dupe(u8, raw) else null;
        errdefer if (id_copy) |s| allocator.free(s);

        const label_copy = try allocator.dupe(u8, label_raw);
        errdefer allocator.free(label_copy);

        const icon_raw = jsonStringField(obj, "icon") orelse jsonStringField(obj, "symbol");
        if (icon_raw) |s| if (containsNul(s)) return error.InvalidParameter;
        const icon_copy: ?[]u8 = if (icon_raw) |s| try allocator.dupe(u8, s) else null;
        errdefer if (icon_copy) |s| allocator.free(s);

        const shortcut_raw = jsonStringField(obj, "shortcut") orelse jsonStringField(obj, "accelerator");
        if (shortcut_raw) |s| if (containsNul(s)) return error.InvalidParameter;
        const shortcut_copy: ?[]u8 = if (shortcut_raw) |s| try allocator.dupe(u8, s) else null;
        errdefer if (shortcut_copy) |s| allocator.free(s);

        var submenu: []PopupMenuItem = &.{};
        errdefer {
            for (submenu) |*child| child.deinit(allocator);
            if (submenu.len > 0) allocator.free(submenu);
        }
        if (obj.get("submenu") orelse obj.get("items")) |sub_val| {
            if (sub_val != .array) return error.InvalidParameter;
            submenu = try parseItemsArray(allocator, sub_val.array, depth + 1);
        }

        const disabled = jsonBoolField(obj, "disabled") orelse false;
        const enabled = (jsonBoolField(obj, "enabled") orelse true) and !disabled;
        const checked = jsonBoolField(obj, "checked") orelse jsonBoolField(obj, "selected") orelse false;

        try list.append(allocator, .{
            .id = id_copy,
            .label = label_copy,
            .separator = false,
            .checked = checked,
            .enabled = enabled,
            .icon = icon_copy,
            .shortcut = shortcut_copy,
            .submenu = submenu,
        });
    }

    return list.toOwnedSlice(allocator);
}

/// Parse `{ items: [...], x?, y?, selectedId?, positioning?: 'popup'|'context', minWidth? }`.
pub fn parsePopupMenuPayload(allocator: std.mem.Allocator, json_data: []const u8) !PopupMenuSpec {
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_data, .{}) catch
        return error.InvalidJSON;
    defer parsed.deinit();
    if (parsed.value != .object) return error.InvalidJSON;
    const obj = parsed.value.object;

    const items_val = obj.get("items") orelse return error.InvalidParameter;
    if (items_val != .array) return error.InvalidParameter;

    const selected_raw = jsonStringField(obj, "selectedId");
    if (selected_raw) |s| if (containsNul(s)) return error.InvalidParameter;
    const selected_id: ?[]u8 = if (selected_raw) |s| try allocator.dupe(u8, s) else null;
    errdefer if (selected_id) |s| allocator.free(s);

    const positioning: Positioning = if (jsonStringField(obj, "positioning")) |raw|
        Positioning.parse(raw) orelse return error.InvalidParameter
    else if (selected_id != null)
        .popup
    else
        .context;

    const items = try parseItemsArray(allocator, items_val.array, 0);
    errdefer {
        for (items) |*item| item.deinit(allocator);
        if (items.len > 0) allocator.free(items);
    }

    return .{
        .items = items,
        .x = jsonFloatField(obj, "x"),
        .y = jsonFloatField(obj, "y"),
        .selected_id = selected_id,
        .positioning = positioning,
        .min_width = jsonFloatField(obj, "minWidth"),
    };
}

/// Format the JSON result returned to JavaScript: `{"id":"..."}` or `{"id":null}`.
pub fn formatPopupResultJSON(allocator: std.mem.Allocator, selected_id: ?[]const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    if (selected_id) |id| {
        try out.appendSlice(allocator, "{\"id\":\"");
        try bridge_error.appendJsonEscaped(allocator, &out, id);
        try out.appendSlice(allocator, "\"}");
    } else {
        try out.appendSlice(allocator, "{\"id\":null}");
    }
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// macOS Objective-C Runtime NSMenu.popUpMenuPositioningItem Implementation
// ============================================================================

var popup_target_class: ?*anyopaque = null;
var popup_target_instance: ?*anyopaque = null;
var active_popup_choice: ?[]u8 = null;

fn clearActiveChoice() void {
    if (active_popup_choice) |s| {
        std.heap.c_allocator.free(s);
        active_popup_choice = null;
    }
}

fn objcPopupMenuChoose(_: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    if (sender == null) return;
    const rep = macos.msgSend0(sender, "representedObject") orelse return;
    const utf8 = macos.msgSend0(rep, "UTF8String") orelse return;
    const slice = std.mem.span(@as([*:0]const u8, @ptrCast(utf8)));
    clearActiveChoice();
    active_popup_choice = std.heap.c_allocator.dupe(u8, slice) catch null;
}

fn ensurePopupTarget() ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    if (popup_target_instance) |inst| return inst;
    const macos = @import("macos.zig");
    const cls = popup_target_class orelse blk: {
        if (macos.objc.objc_getClass("CraftPopupMenuTarget")) |existing| {
            popup_target_class = existing;
            break :blk existing;
        }
        const created = macos.objc.objc_allocateClassPair(macos.getClass("NSObject"), "CraftPopupMenuTarget", 0) orelse return null;
        _ = macos.objc.class_addMethod(created, macos.sel("craftPopupMenuChoose:"), @ptrCast(@constCast(&objcPopupMenuChoose)), "v@:@");
        macos.objc.objc_registerClassPair(created);
        popup_target_class = created;
        break :blk created;
    };
    const inst = macos.msgSend0(macos.msgSend0(cls, "alloc"), "init") orelse return null;
    popup_target_instance = inst;
    return inst;
}

fn buildNSMenu(
    items: []const PopupMenuItem,
    target: *anyopaque,
    selected_id: ?[]const u8,
    is_popup: bool,
    out_positioning_item: *?*anyopaque,
) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const NSMenu = macos.getClass("NSMenu");
    const NSMenuItem = macos.getClass("NSMenuItem");
    const NSImage = macos.getClass("NSImage");

    const menu = macos.msgSend0(macos.msgSend0(NSMenu, "alloc"), "init") orelse return null;
    macos.msgSendVoid1(menu, "setAutoenablesItems:", false);

    for (items) |*spec| {
        if (spec.separator) {
            const sep = macos.msgSend0(NSMenuItem, "separatorItem");
            if (sep != null) macos.msgSendVoid1(menu, "addItem:", sep);
            continue;
        }

        const sc = if (spec.shortcut) |s| parseShortcut(s) else ParsedShortcut{};
        const has_submenu = spec.submenu.len > 0;
        const action_sel: macos.objc.SEL = if (!has_submenu and spec.id != null)
            macos.sel("craftPopupMenuChoose:")
        else
            null;

        const item = macos.msgSend3(
            macos.msgSend0(NSMenuItem, "alloc"),
            "initWithTitle:action:keyEquivalent:",
            macos.createNSString(spec.label),
            action_sel,
            macos.createNSString(sc.key_equiv),
        ) orelse continue;
        defer macos.msgSendVoid0(item, "release");

        if (sc.modifier_mask > 0) {
            macos.msgSendVoid1Ulong(item, "setKeyEquivalentModifierMask:", sc.modifier_mask);
        }

        if (!has_submenu and spec.id != null) {
            macos.msgSendVoid1(item, "setTarget:", target);
            macos.msgSendVoid1(item, "setRepresentedObject:", macos.createNSString(spec.id.?));
        }

        macos.msgSendVoid1(item, "setEnabled:", spec.enabled);

        const matches_selected = if (selected_id) |sel_id|
            (if (spec.id) |item_id| std.mem.eql(u8, item_id, sel_id) else false)
        else
            false;
        if (spec.checked or (is_popup and matches_selected)) {
            const set_state: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
                @ptrCast(&macos.objc.objc_msgSend);
            set_state(item, macos.sel("setState:"), 1); // NSControlStateValueOn
        }
        if (matches_selected and out_positioning_item.* == null) {
            out_positioning_item.* = item;
        }

        if (spec.icon) |icon_name| {
            const resolved_name = if (icons.getIconByName(icon_name)) |icon| blk: {
                const platform_icon = icons.getPlatformIcon(icon);
                if (platform_icon.kind == .sf_symbol and platform_icon.value.len > 0) {
                    break :blk platform_icon.value;
                }
                break :blk icon_name;
            } else icon_name;
            const img = macos.msgSend2(
                NSImage,
                "imageWithSystemSymbolName:accessibilityDescription:",
                macos.createNSString(resolved_name),
                @as(macos.objc.id, null),
            );
            if (img != null) {
                macos.msgSendVoid1(img, "setTemplate:", true);
                macos.msgSendVoid1(item, "setImage:", img);
            }
        }

        if (has_submenu) {
            var ignored: ?*anyopaque = null;
            if (buildNSMenu(spec.submenu, target, selected_id, is_popup, &ignored)) |sub| {
                defer macos.msgSendVoid0(sub, "release");
                macos.msgSendVoid1(item, "setSubmenu:", sub);
            }
        }

        macos.msgSendVoid1(menu, "addItem:", item);
    }

    return menu;
}

/// Present a native macOS `NSMenu` at viewport coordinates and return owned JSON `{"id":"..."}` or `{"id":null}`.
pub fn show(allocator: std.mem.Allocator, json_data: []const u8) ![]u8 {
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    var spec = try parsePopupMenuPayload(allocator, json_data);
    defer spec.deinit(allocator);

    const macos = @import("macos.zig");
    const target = ensurePopupTarget() orelse return error.NativeCallFailed;

    var positioning_item: ?*anyopaque = null;
    const menu = buildNSMenu(spec.items, target, spec.selected_id, spec.positioning == .popup, &positioning_item) orelse
        return error.NativeCallFailed;
    defer macos.msgSendVoid0(menu, "release");

    if (spec.min_width) |mw| {
        if (mw > 0) {
            const set_min_w: *const fn (macos.objc.id, macos.objc.SEL, f64) callconv(.c) void =
                @ptrCast(&macos.objc.objc_msgSend);
            set_min_w(menu, macos.sel("setMinimumWidth:"), mw);
        }
    }

    const view: macos.objc.id = blk: {
        if (window_context.currentWebView()) |wv_ptr| {
            if (wv_ptr != 0) break :blk @ptrFromInt(wv_ptr);
        }
        if (macos.getKeyWindow()) |win| {
            if (macos.webViewForWindow(win)) |wv| break :blk wv;
            if (macos.msgSend0(win, "contentView")) |cv| break :blk cv;
        }
        break :blk null;
    };

    var location: macos.NSPoint = .{ .x = 0, .y = 0 };
    if (view != null and spec.x != null and spec.y != null) {
        const bounds = macos.msgSendRect(view, "bounds");
        const is_flipped = macos.msgSendBool(view, "isFlipped");
        const pt = viewportPointToViewPoint(spec.x.?, spec.y.?, bounds.size.height, is_flipped);
        location = .{ .x = pt.x, .y = pt.y };
    } else {
        const NSEvent = macos.getClass("NSEvent");
        const get_mouse: *const fn (macos.objc.Class, macos.objc.SEL) callconv(.c) macos.NSPoint =
            @ptrCast(&macos.objc.objc_msgSend);
        const screen_pt = get_mouse(NSEvent, macos.sel("mouseLocation"));
        if (view != null) {
            if (macos.msgSend0(view, "window")) |win| {
                const from_screen: *const fn (macos.objc.id, macos.objc.SEL, macos.NSPoint) callconv(.c) macos.NSPoint =
                    @ptrCast(&macos.objc.objc_msgSend);
                const win_pt = from_screen(win, macos.sel("convertPointFromScreen:"), screen_pt);
                const to_view: *const fn (macos.objc.id, macos.objc.SEL, macos.NSPoint, macos.objc.id) callconv(.c) macos.NSPoint =
                    @ptrCast(&macos.objc.objc_msgSend);
                location = to_view(view, macos.sel("convertPoint:fromView:"), win_pt, null);
            } else {
                location = screen_pt;
            }
        } else {
            location = screen_pt;
        }
    }

    clearActiveChoice();
    defer clearActiveChoice();

    const pos_item: macos.objc.id = if (spec.positioning == .popup) positioning_item else null;
    const popup_fn: *const fn (macos.objc.id, macos.objc.SEL, macos.objc.id, macos.NSPoint, macos.objc.id) callconv(.c) bool =
        @ptrCast(&macos.objc.objc_msgSend);
    _ = popup_fn(menu, macos.sel("popUpMenuPositioningItem:atLocation:inView:"), pos_item, location, view);

    return formatPopupResultJSON(allocator, active_popup_choice);
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "parsePopupMenuPayload parses items, separators, submenus, icons, shortcuts, and positioning (#679)" {
    const json =
        \\{
        \\  "x": 140,
        \\  "y": 88,
        \\  "selectedId": "dark",
        \\  "positioning": "popup",
        \\  "minWidth": 180,
        \\  "items": [
        \\    {"id":"light","label":"Light","icon":"sun.max","shortcut":"cmd+1"},
        \\    {"id":"dark","label":"Dark","icon":"moon","checked":true},
        \\    {"separator":true},
        \\    {"id":"more","label":"More","submenu":[
        \\      {"id":"auto","label":"System","disabled":true}
        \\    ]}
        \\  ]
        \\}
    ;
    var spec = try parsePopupMenuPayload(testing.allocator, json);
    defer spec.deinit(testing.allocator);

    try testing.expectEqual(Positioning.popup, spec.positioning);
    try testing.expectEqualStrings("dark", spec.selected_id.?);
    try testing.expectApproxEqAbs(@as(f64, 140), spec.x.?, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 88), spec.y.?, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 180), spec.min_width.?, 0.001);
    try testing.expectEqual(@as(usize, 4), spec.items.len);
    try testing.expectEqualStrings("light", spec.items[0].id.?);
    try testing.expectEqualStrings("sun.max", spec.items[0].icon.?);
    try testing.expect(spec.items[1].checked);
    try testing.expect(spec.items[2].separator);
    try testing.expectEqual(@as(usize, 1), spec.items[3].submenu.len);
    try testing.expect(!spec.items[3].submenu[0].enabled);

    try testing.expectError(error.InvalidParameter, parsePopupMenuPayload(testing.allocator, "{}"));
    try testing.expectError(error.InvalidParameter, parsePopupMenuPayload(testing.allocator, "{\"items\":[],\"positioning\":\"bogus\"}"));
}

test "viewportPointToViewPoint, parseShortcut, and formatPopupResultJSON (#679)" {
    const unflipped = viewportPointToViewPoint(100, 60, 400, false);
    try testing.expectApproxEqAbs(@as(f64, 100), unflipped.x, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 340), unflipped.y, 0.001);

    const flipped = viewportPointToViewPoint(100, 60, 400, true);
    try testing.expectApproxEqAbs(@as(f64, 100), flipped.x, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 60), flipped.y, 0.001);

    const sc = parseShortcut("cmd+shift+k");
    try testing.expectEqualStrings("k", sc.key_equiv);
    try testing.expectEqual(@as(c_ulong, (1 << 20) | (1 << 17)), sc.modifier_mask);

    const selected = try formatPopupResultJSON(testing.allocator, "item\"1");
    defer testing.allocator.free(selected);
    try testing.expectEqualStrings("{\"id\":\"item\\\"1\"}", selected);

    const dismissed = try formatPopupResultJSON(testing.allocator, null);
    defer testing.allocator.free(dismissed);
    try testing.expectEqualStrings("{\"id\":null}", dismissed);
}
