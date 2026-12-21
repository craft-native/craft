//! Native macOS `NSToolbar` support for `craft-runtime` WebView windows (#676).
//!
//! Wires `NSWindow.toolbarStyle` (`.preference`, `.unified`, `.unifiedCompact`,
//! `.expanded`, `.automatic`) and `NSToolbar` + `NSToolbarDelegate` via the
//! Objective-C runtime so WebView apps get authentic macOS Preferences tabs,
//! SF Symbol items, segmented controls, `NSSearchToolbarItem`, spacers, and
//! live `craft:toolbar:select` delivery.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const window_registry = @import("window_registry.zig");

/// Mirrors `NSWindowToolbarStyle` (`NSInteger`).
pub const ToolbarStyle = enum(c_long) {
    automatic = 0,
    expanded = 1,
    preference = 2,
    unified = 3,
    unified_compact = 4,

    pub fn parse(raw: []const u8) ?ToolbarStyle {
        if (std.mem.eql(u8, raw, "automatic")) return .automatic;
        if (std.mem.eql(u8, raw, "expanded")) return .expanded;
        if (std.mem.eql(u8, raw, "preference")) return .preference;
        if (std.mem.eql(u8, raw, "unified")) return .unified;
        if (std.mem.eql(u8, raw, "unifiedCompact")) return .unified_compact;
        return null;
    }
};

/// Mirrors `NSToolbarDisplayMode` (`NSUInteger`).
pub const DisplayMode = enum(c_ulong) {
    default = 0,
    icon_and_label = 1,
    icon_only = 2,
    label_only = 3,

    pub fn parse(raw: []const u8) ?DisplayMode {
        if (std.mem.eql(u8, raw, "default")) return .default;
        if (std.mem.eql(u8, raw, "iconAndLabel")) return .icon_and_label;
        if (std.mem.eql(u8, raw, "iconOnly")) return .icon_only;
        if (std.mem.eql(u8, raw, "labelOnly")) return .label_only;
        return null;
    }

    pub fn defaultFor(style: ToolbarStyle) DisplayMode {
        return if (style == .preference) .icon_and_label else .icon_only;
    }
};

pub const ItemKind = enum {
    tab,
    button,
    segmented,
    search,
    flexible_space,
    space,
    sidebar_tracking_separator,

    pub fn parse(raw: []const u8) ItemKind {
        if (std.mem.eql(u8, raw, "tab") or std.mem.eql(u8, raw, "selectable")) return .tab;
        if (std.mem.eql(u8, raw, "segmented")) return .segmented;
        if (std.mem.eql(u8, raw, "search")) return .search;
        if (std.mem.eql(u8, raw, "flexibleSpace")) return .flexible_space;
        if (std.mem.eql(u8, raw, "space")) return .space;
        if (std.mem.eql(u8, raw, "sidebarTrackingSeparator")) return .sidebar_tracking_separator;
        return .button;
    }

    pub fn name(self: ItemKind) []const u8 {
        return switch (self) {
            .tab => "tab",
            .button => "button",
            .segmented => "segmented",
            .search => "search",
            .flexible_space => "flexibleSpace",
            .space => "space",
            .sidebar_tracking_separator => "sidebarTrackingSeparator",
        };
    }

    /// Standard AppKit `NSToolbarItemIdentifier` strings for system items.
    pub fn systemIdentifier(self: ItemKind) ?[]const u8 {
        return switch (self) {
            .flexible_space => "NSToolbarFlexibleSpaceItem",
            .space => "NSToolbarSpaceItem",
            .sidebar_tracking_separator => "NSToolbarSidebarTrackingSeparatorItem",
            else => null,
        };
    }
};

pub const ToolbarItemSpec = struct {
    id: []u8,
    kind: ItemKind,
    label: []u8,
    palette_label: []u8,
    tooltip: ?[]u8 = null,
    symbol: ?[]u8 = null,
    selectable: bool = false,
    is_navigational: bool = false,
    bordered: ?bool = null,
    disabled: bool = false,
    segments: [][]u8 = &.{},
    segment_symbols: [][]u8 = &.{},
    selected_segment: i32 = 0,
    placeholder: ?[]u8 = null,
    value: ?[]u8 = null,

    pub fn deinit(self: *ToolbarItemSpec, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        allocator.free(self.label);
        allocator.free(self.palette_label);
        if (self.tooltip) |s| allocator.free(s);
        if (self.symbol) |s| allocator.free(s);
        for (self.segments) |s| allocator.free(s);
        if (self.segments.len > 0) allocator.free(self.segments);
        for (self.segment_symbols) |s| allocator.free(s);
        if (self.segment_symbols.len > 0) allocator.free(self.segment_symbols);
        if (self.placeholder) |s| allocator.free(s);
        if (self.value) |s| allocator.free(s);
    }

    pub fn identifierString(self: *const ToolbarItemSpec) []const u8 {
        return self.kind.systemIdentifier() orelse self.id;
    }
};

pub const ToolbarConfig = struct {
    style: ?ToolbarStyle = null,
    has_toolbar_spec: bool = false,
    clear_toolbar: bool = false,
    identifier: ?[]u8 = null,
    display_mode: ?DisplayMode = null,
    selected_item: ?[]u8 = null,
    allows_user_customization: bool = false,
    shows_baseline_separator: bool = true,
    items: []ToolbarItemSpec = &.{},

    pub fn deinit(self: *ToolbarConfig, allocator: std.mem.Allocator) void {
        if (self.identifier) |s| allocator.free(s);
        if (self.selected_item) |s| allocator.free(s);
        for (self.items) |*item| item.deinit(allocator);
        if (self.items.len > 0) allocator.free(self.items);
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

fn jsonIntField(obj: std.json.ObjectMap, key: []const u8) ?i32 {
    const val = obj.get(key) orelse return null;
    return switch (val) {
        .integer => |n| std.math.cast(i32, n),
        .float => |f| if (std.math.isFinite(f)) @intFromFloat(f) else null,
        else => null,
    };
}

fn parseItemObject(allocator: std.mem.Allocator, obj: std.json.ObjectMap, index: usize) !?ToolbarItemSpec {
    const raw_kind = jsonStringField(obj, "kind") orelse
        jsonStringField(obj, "type") orelse
        (if (jsonBoolField(obj, "selectable") == true) "tab" else "button");
    const kind = ItemKind.parse(raw_kind);

    const id = if (jsonStringField(obj, "id")) |raw_id|
        try allocator.dupe(u8, raw_id)
    else if (kind.systemIdentifier() != null)
        try std.fmt.allocPrint(allocator, "{s}-{d}", .{ kind.name(), index })
    else
        return null;
    errdefer allocator.free(id);

    const label_raw = jsonStringField(obj, "label") orelse jsonStringField(obj, "title") orelse "";
    const label = try allocator.dupe(u8, label_raw);
    errdefer allocator.free(label);

    const palette_raw = jsonStringField(obj, "paletteLabel") orelse (if (label.len > 0) label else id);
    const palette_label = try allocator.dupe(u8, palette_raw);
    errdefer allocator.free(palette_label);

    const tooltip = if (jsonStringField(obj, "tooltip") orelse jsonStringField(obj, "toolTip")) |s|
        try allocator.dupe(u8, s)
    else
        null;
    errdefer if (tooltip) |s| allocator.free(s);

    const symbol = if (jsonStringField(obj, "symbol") orelse jsonStringField(obj, "icon")) |s|
        try allocator.dupe(u8, s)
    else
        null;
    errdefer if (symbol) |s| allocator.free(s);

    const placeholder = if (jsonStringField(obj, "placeholder")) |s|
        try allocator.dupe(u8, s)
    else
        null;
    errdefer if (placeholder) |s| allocator.free(s);

    const value = if (jsonStringField(obj, "value")) |s|
        try allocator.dupe(u8, s)
    else
        null;
    errdefer if (value) |s| allocator.free(s);

    var segments: std.ArrayListUnmanaged([]u8) = .empty;
    errdefer {
        for (segments.items) |s| allocator.free(s);
        segments.deinit(allocator);
    }
    var segment_symbols: std.ArrayListUnmanaged([]u8) = .empty;
    errdefer {
        for (segment_symbols.items) |s| allocator.free(s);
        segment_symbols.deinit(allocator);
    }

    if (obj.get("segments")) |seg_val| {
        if (seg_val == .array) {
            for (seg_val.array.items) |entry| {
                const seg_label: []const u8 = switch (entry) {
                    .string => |s| s,
                    .object => |o| jsonStringField(o, "label") orelse jsonStringField(o, "title") orelse "",
                    else => continue,
                };
                const seg_sym: []const u8 = switch (entry) {
                    .object => |o| jsonStringField(o, "symbol") orelse "",
                    else => "",
                };
                const label_copy = try allocator.dupe(u8, seg_label);
                errdefer allocator.free(label_copy);
                try segments.append(allocator, label_copy);

                const sym_copy = try allocator.dupe(u8, seg_sym);
                errdefer allocator.free(sym_copy);
                try segment_symbols.append(allocator, sym_copy);
            }
        }
    }

    const selectable = jsonBoolField(obj, "selectable") orelse (kind == .tab);
    return .{
        .id = id,
        .kind = kind,
        .label = label,
        .palette_label = palette_label,
        .tooltip = tooltip,
        .symbol = symbol,
        .selectable = selectable,
        .is_navigational = jsonBoolField(obj, "isNavigational") orelse false,
        .bordered = jsonBoolField(obj, "bordered"),
        .disabled = jsonBoolField(obj, "disabled") orelse false,
        .segments = try segments.toOwnedSlice(allocator),
        .segment_symbols = try segment_symbols.toOwnedSlice(allocator),
        .selected_segment = jsonIntField(obj, "selectedSegment") orelse 0,
        .placeholder = placeholder,
        .value = value,
    };
}

/// Parse `{ toolbarStyle?, toolbar?: { identifier?, displayMode?, selectedItem?, items: [...] } }`
/// or a direct `{ toolbarStyle?, items: [...] }` payload. Returns `null` when
/// neither `toolbarStyle` nor `toolbar`/`items` is present.
pub fn parseToolbarPayload(allocator: std.mem.Allocator, json_data: []const u8) !?ToolbarConfig {
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_data, .{}) catch
        return error.InvalidJSON;
    defer parsed.deinit();
    if (parsed.value != .object) return error.InvalidJSON;

    const root_obj = parsed.value.object;
    const raw_style = jsonStringField(root_obj, "toolbarStyle") orelse jsonStringField(root_obj, "style");
    const toolbar_val = root_obj.get("toolbar");
    const clear_toolbar = if (toolbar_val) |v| v == .null else false;
    const toolbar_obj: ?std.json.ObjectMap = if (toolbar_val) |v|
        (switch (v) {
            .object => |o| o,
            .null => null,
            else => return error.InvalidParameter,
        })
    else if (root_obj.get("items") != null or root_obj.get("identifier") != null or root_obj.get("displayMode") != null)
        root_obj
    else
        null;

    const style_text = raw_style orelse (if (toolbar_obj) |o| jsonStringField(o, "style") else null);
    const parsed_style: ?ToolbarStyle = if (style_text) |s|
        ToolbarStyle.parse(s) orelse return error.InvalidParameter
    else
        null;

    if (parsed_style == null and toolbar_obj == null and !clear_toolbar) return null;

    var cfg = ToolbarConfig{
        .style = parsed_style,
        .has_toolbar_spec = toolbar_obj != null,
        .clear_toolbar = clear_toolbar,
    };
    errdefer cfg.deinit(allocator);

    if (toolbar_obj) |tb| {
        if (jsonStringField(tb, "identifier") orelse jsonStringField(tb, "id")) |ident| {
            cfg.identifier = try allocator.dupe(u8, ident);
        }
        if (jsonStringField(tb, "displayMode")) |mode_raw| {
            cfg.display_mode = DisplayMode.parse(mode_raw) orelse return error.InvalidParameter;
        }
        if (jsonStringField(tb, "selectedItem") orelse jsonStringField(tb, "selectedItemId")) |sel_id| {
            cfg.selected_item = try allocator.dupe(u8, sel_id);
        }
        if (jsonBoolField(tb, "allowsUserCustomization")) |v| cfg.allows_user_customization = v;
        if (jsonBoolField(tb, "showsBaselineSeparator")) |v| cfg.shows_baseline_separator = v;

        if (tb.get("items")) |items_val| {
            if (items_val != .array) return error.InvalidParameter;
            var list: std.ArrayListUnmanaged(ToolbarItemSpec) = .empty;
            errdefer {
                for (list.items) |*item| item.deinit(allocator);
                list.deinit(allocator);
            }
            for (items_val.array.items, 0..) |entry, idx| {
                if (entry != .object) continue;
                if (try parseItemObject(allocator, entry.object, idx)) |spec| {
                    try list.append(allocator, spec);
                }
            }
            cfg.items = try list.toOwnedSlice(allocator);
        }
    }

    return cfg;
}

/// Format the JavaScript event snippet delivered when a user activates a toolbar item.
pub fn formatSelectEventJS(
    allocator: std.mem.Allocator,
    window_name: []const u8,
    item_id: []const u8,
    kind: []const u8,
    segment_index: ?i64,
    query: ?[]const u8,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    try out.appendSlice(allocator, "window.dispatchEvent(new CustomEvent('craft:toolbar:select',{detail:{window:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, window_name);
    try out.appendSlice(allocator, "\",itemId:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, item_id);
    try out.appendSlice(allocator, "\",kind:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, kind);
    try out.append(allocator, '"');
    if (segment_index) |idx| {
        try out.print(allocator, ",segmentIndex:{d}", .{idx});
    }
    if (query) |q| {
        try out.appendSlice(allocator, ",query:\"");
        try bridge_error.appendJsonEscaped(allocator, &out, q);
        try out.append(allocator, '"');
    }
    try out.appendSlice(allocator, "}}));");
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// macOS Objective-C Runtime NSToolbar Implementation
// ============================================================================

const ControlBinding = struct {
    control: usize,
    item_id: []const u8,
};

const ToolbarRecord = struct {
    allocator: std.mem.Allocator,
    window: usize,
    toolbar: ?*anyopaque = null,
    delegate: ?*anyopaque = null,
    style: ToolbarStyle = .automatic,
    config: ToolbarConfig,
    controls: std.ArrayListUnmanaged(ControlBinding) = .empty,

    fn deinit(self: *ToolbarRecord) void {
        self.controls.deinit(self.allocator);
        self.config.deinit(self.allocator);
    }

    fn findItemByIdentifier(self: *const ToolbarRecord, ident: []const u8) ?*const ToolbarItemSpec {
        for (self.config.items) |*item| {
            if (std.mem.eql(u8, item.identifierString(), ident) or std.mem.eql(u8, item.id, ident)) {
                return item;
            }
        }
        return null;
    }

    fn findControlItemId(self: *const ToolbarRecord, control: usize) ?[]const u8 {
        for (self.controls.items) |binding| {
            if (binding.control == control) return binding.item_id;
        }
        return null;
    }
};

const max_toolbar_windows = 32;
var toolbar_slots: [max_toolbar_windows]?*ToolbarRecord = std.mem.zeroes([max_toolbar_windows]?*ToolbarRecord);
var toolbar_delegate_class: ?*anyopaque = null;
var toolbar_emitter_registered: bool = false;

fn findRecordByWindow(window_handle: usize) ?*ToolbarRecord {
    for (toolbar_slots) |slot| {
        const rec = slot orelse continue;
        if (rec.window == window_handle) return rec;
    }
    return null;
}

fn findRecordByDelegate(delegate_ptr: usize) ?*ToolbarRecord {
    for (toolbar_slots) |slot| {
        const rec = slot orelse continue;
        if (rec.delegate) |d| {
            if (@intFromPtr(d) == delegate_ptr) return rec;
        }
    }
    return null;
}

fn insertRecord(record: *ToolbarRecord) !void {
    for (&toolbar_slots) |*slot| {
        if (slot.* == null) {
            slot.* = record;
            return;
        }
    }
    return error.TooManyToolbars;
}

fn removeRecordForWindow(window_handle: usize) ?*ToolbarRecord {
    for (&toolbar_slots) |*slot| {
        const rec = slot.* orelse continue;
        if (rec.window == window_handle) {
            slot.* = null;
            return rec;
        }
    }
    return null;
}

fn deliverToolbarEvent(record: *const ToolbarRecord, item_id: []const u8, kind: []const u8, segment_index: ?i64, query: ?[]const u8) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const win_name = window_registry.nameOf(record.window) orelse "main";
    const js = formatSelectEventJS(std.heap.c_allocator, win_name, item_id, kind, segment_index, query) catch return;
    defer std.heap.c_allocator.free(js);

    const win_obj: macos.objc.id = @ptrFromInt(record.window);
    const own_wv = macos.webViewForWindow(win_obj);
    if (own_wv) |wv| {
        macos.tryEvalJSInWebView(wv, js) catch {};
    }
    if (window_registry.ownerWebViewOf(record.window)) |owner_handle| {
        if (own_wv == null or @intFromPtr(own_wv.?) != owner_handle) {
            macos.tryEvalJSInWebView(@ptrFromInt(owner_handle), js) catch {};
        }
    }
}

fn nsStringToSlice(ns_str: ?*anyopaque) ?[]const u8 {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    if (ns_str == null) return null;
    const utf8 = macos.msgSend0(ns_str, "UTF8String") orelse return null;
    return std.mem.span(@as([*:0]const u8, @ptrCast(utf8)));
}

fn buildIdentifierArray(record: *const ToolbarRecord, selectable_only: bool) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const NSMutableArray = macos.getClass("NSMutableArray");
    const arr = macos.msgSend0(NSMutableArray, "array");
    if (arr == null) return null;
    for (record.config.items) |*item| {
        if (selectable_only and !item.selectable) continue;
        const ns_id = macos.createNSString(item.identifierString());
        if (ns_id != null) _ = macos.msgSend1(arr, "addObject:", ns_id);
    }
    return arr;
}

fn objcAllowedIdentifiers(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) ?*anyopaque {
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    return buildIdentifierArray(rec, false);
}

fn objcDefaultIdentifiers(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) ?*anyopaque {
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    return buildIdentifierArray(rec, false);
}

fn objcSelectableIdentifiers(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) ?*anyopaque {
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    return buildIdentifierArray(rec, true);
}

fn objcItemForIdentifier(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque, ident_obj: ?*anyopaque, _: bool) callconv(.c) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    const ident = nsStringToSlice(ident_obj) orelse return null;
    const spec = rec.findItemByIdentifier(ident) orelse return null;

    if (spec.kind == .search) {
        const NSSearchToolbarItem = macos.getClass("NSSearchToolbarItem");
        if (NSSearchToolbarItem != null) {
            const alloc_obj = macos.msgSend0(NSSearchToolbarItem, "alloc");
            const search_item = macos.msgSend1(alloc_obj, "initWithItemIdentifier:", ident_obj);
            if (search_item != null) {
                _ = macos.msgSend0(search_item, "autorelease");
                macos.msgSendVoid1(search_item, "setLabel:", macos.createNSString(spec.label));
                macos.msgSendVoid1(search_item, "setPaletteLabel:", macos.createNSString(spec.palette_label));
                if (spec.tooltip) |tip| macos.msgSendVoid1(search_item, "setToolTip:", macos.createNSString(tip));
                macos.msgSendVoid1(search_item, "setEnabled:", !spec.disabled);
                const field = macos.msgSend0(search_item, "searchField");
                if (field != null) {
                    if (spec.placeholder) |ph| macos.msgSendVoid1(field, "setPlaceholderString:", macos.createNSString(ph));
                    if (spec.value) |val| macos.msgSendVoid1(field, "setStringValue:", macos.createNSString(val));
                    macos.msgSendVoid1(field, "setTarget:", self);
                    macos.msgSendVoid1(field, "setAction:", macos.sel("craftToolbarSearchAction:"));
                    rec.controls.append(rec.allocator, .{ .control = @intFromPtr(field), .item_id = spec.id }) catch {};
                }
                return search_item;
            }
        }
    }

    const NSToolbarItem = macos.getClass("NSToolbarItem");
    const item = macos.msgSend1(macos.msgSend0(NSToolbarItem, "alloc"), "initWithItemIdentifier:", ident_obj);
    if (item == null) return null;
    _ = macos.msgSend0(item, "autorelease");
    macos.msgSendVoid1(item, "setLabel:", macos.createNSString(spec.label));
    macos.msgSendVoid1(item, "setPaletteLabel:", macos.createNSString(spec.palette_label));
    if (spec.tooltip) |tip| macos.msgSendVoid1(item, "setToolTip:", macos.createNSString(tip));
    macos.msgSendVoid1(item, "setNavigational:", spec.is_navigational);
    macos.msgSendVoid1(item, "setEnabled:", !spec.disabled);

    if (spec.kind == .segmented and spec.segments.len > 0) {
        const NSMutableArray = macos.getClass("NSMutableArray");
        const labels = macos.msgSend0(NSMutableArray, "array");
        if (labels != null) {
            for (spec.segments) |seg| {
                macos.msgSendVoid1(labels, "addObject:", macos.createNSString(seg));
            }
        }
        const NSSegmentedControl = macos.getClass("NSSegmentedControl");
        const make_seg: *const fn (
            macos.objc.Class,
            macos.objc.SEL,
            macos.objc.id,
            c_ulong,
            macos.objc.id,
            macos.objc.SEL,
        ) callconv(.c) macos.objc.id = @ptrCast(&macos.objc.objc_msgSend);
        const segmented = if (labels != null) make_seg(
            NSSegmentedControl,
            macos.sel("segmentedControlWithLabels:trackingMode:target:action:"),
            labels,
            0, // NSSegmentSwitchTrackingSelectOne
            self,
            macos.sel("craftToolbarSegmentedChanged:"),
        ) else null;
        if (segmented != null) {
            const NSImage = macos.getClass("NSImage");
            for (spec.segment_symbols, 0..) |sym, idx| {
                if (sym.len == 0) continue;
                const img = macos.msgSend2(
                    NSImage,
                    "imageWithSystemSymbolName:accessibilityDescription:",
                    macos.createNSString(sym),
                    macos.createNSString(spec.segments[idx]),
                );
                if (img != null) {
                    const set_img: *const fn (macos.objc.id, macos.objc.SEL, macos.objc.id, c_long) callconv(.c) void =
                        @ptrCast(&macos.objc.objc_msgSend);
                    set_img(segmented, macos.sel("setImage:forSegment:"), img, @intCast(idx));
                }
            }
            if (spec.selected_segment >= 0 and @as(usize, @intCast(spec.selected_segment)) < spec.segments.len) {
                const set_sel: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
                    @ptrCast(&macos.objc.objc_msgSend);
                set_sel(segmented, macos.sel("setSelectedSegment:"), @as(c_long, spec.selected_segment));
            }
            macos.msgSendVoid1(segmented, "setEnabled:", !spec.disabled);
            macos.msgSendVoid1(item, "setView:", segmented);
            rec.controls.append(rec.allocator, .{ .control = @intFromPtr(segmented), .item_id = spec.id }) catch {};
        }
        return item;
    }

    if (spec.symbol) |sym| {
        const NSImage = macos.getClass("NSImage");
        const accessibility = if (spec.label.len > 0) spec.label else spec.id;
        const base_img = macos.msgSend2(
            NSImage,
            "imageWithSystemSymbolName:accessibilityDescription:",
            macos.createNSString(sym),
            macos.createNSString(accessibility),
        );
        if (base_img != null) {
            const NSImageSymbolConfiguration = macos.getClass("NSImageSymbolConfiguration");
            const cfg = macos.msgSendSymbolConfiguration(
                NSImageSymbolConfiguration,
                "configurationWithPointSize:weight:scale:",
                16.0,
                0.0,
                2,
            );
            const configured = if (cfg != null) macos.msgSend1(base_img, "imageWithSymbolConfiguration:", cfg) else base_img;
            const final_img = if (configured != null) configured else base_img;
            macos.msgSendVoid1(final_img, "setTemplate:", true);
            macos.msgSendVoid1(item, "setImage:", final_img);
        }
    }

    const bordered = spec.bordered orelse !(spec.selectable and rec.style == .preference);
    macos.msgSendVoid1(item, "setBordered:", bordered);
    macos.msgSendVoid1(item, "setTarget:", self);
    macos.msgSendVoid1(item, "setAction:", macos.sel("craftToolbarItemClicked:"));
    return item;
}

fn objcItemClicked(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const ident_obj = macos.msgSend0(sender, "itemIdentifier");
    const ident = nsStringToSlice(ident_obj) orelse return;
    const spec = rec.findItemByIdentifier(ident);
    if (spec) |s| {
        if (s.selectable and rec.toolbar != null) {
            _ = macos.msgSend1(rec.toolbar, "setSelectedItemIdentifier:", ident_obj);
        }
        deliverToolbarEvent(rec, s.id, s.kind.name(), null, null);
    } else {
        deliverToolbarEvent(rec, ident, "button", null, null);
    }
}

fn objcSegmentedChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const item_id = rec.findControlItemId(@intFromPtr(sender)) orelse return;
    const get_sel: *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_long = @ptrCast(&macos.objc.objc_msgSend);
    const idx = get_sel(sender, macos.sel("selectedSegment"));
    deliverToolbarEvent(rec, item_id, "segmented", @intCast(idx), null);
}

fn objcSearchAction(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const item_id = rec.findControlItemId(@intFromPtr(sender)) orelse return;
    const query = nsStringToSlice(macos.msgSend0(sender, "stringValue")) orelse "";
    deliverToolbarEvent(rec, item_id, "search", null, query);
}

fn ensureDelegateClass() ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    if (toolbar_delegate_class) |cls| return cls;
    const macos = @import("macos.zig");
    if (macos.objc.objc_getClass("CraftToolbarDelegate")) |existing| {
        toolbar_delegate_class = existing;
        return existing;
    }
    const cls = macos.objc.objc_allocateClassPair(macos.getClass("NSObject"), "CraftToolbarDelegate", 0) orelse return null;
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarAllowedItemIdentifiers:"), @ptrCast(@constCast(&objcAllowedIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarDefaultItemIdentifiers:"), @ptrCast(@constCast(&objcDefaultIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarSelectableItemIdentifiers:"), @ptrCast(@constCast(&objcSelectableIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbar:itemForItemIdentifier:willBeInsertedIntoToolbar:"), @ptrCast(@constCast(&objcItemForIdentifier)), "@@:@@B");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftToolbarItemClicked:"), @ptrCast(@constCast(&objcItemClicked)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftToolbarSegmentedChanged:"), @ptrCast(@constCast(&objcSegmentedChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftToolbarSearchAction:"), @ptrCast(@constCast(&objcSearchAction)), "v@:@");
    macos.objc.objc_registerClassPair(cls);
    toolbar_delegate_class = cls;
    return cls;
}

/// Apply `toolbarStyle` and/or `toolbar` JSON configuration to a macOS `NSWindow`.
pub fn applyToWindow(allocator: std.mem.Allocator, window: ?*anyopaque, json_data: []const u8) !void {
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    if (window == null) return error.WindowHandleNotSet;
    const cfg = (try parseToolbarPayload(allocator, json_data)) orelse return;
    try applyConfigToWindow(allocator, window, cfg);
}

/// Apply an already-parsed `ToolbarConfig` to a macOS `NSWindow`, taking ownership of `config`.
pub fn applyConfigToWindow(allocator: std.mem.Allocator, window: ?*anyopaque, config: ToolbarConfig) !void {
    var cfg = config;
    var cfg_owned = true;
    errdefer if (cfg_owned) cfg.deinit(allocator);
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    const win = window orelse return error.WindowHandleNotSet;

    const macos = @import("macos.zig");
    const win_handle = @intFromPtr(win);

    const effective_style: ToolbarStyle = cfg.style orelse
        (if (findRecordByWindow(win_handle)) |existing| existing.style else .automatic);

    if (cfg.style) |style| {
        if (macos.msgSendBool1Sel(win, "respondsToSelector:", macos.sel("setToolbarStyle:"))) {
            const set_style: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
                @ptrCast(&macos.objc.objc_msgSend);
            set_style(win, macos.sel("setToolbarStyle:"), @intFromEnum(style));
        }
        if (style == .preference) {
            const set_vis: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
                @ptrCast(&macos.objc.objc_msgSend);
            set_vis(win, macos.sel("setTitleVisibility:"), 0); // NSWindowTitleVisible
            macos.msgSendVoid1(win, "setTitlebarAppearsTransparent:", false);
        }
    }

    if (cfg.clear_toolbar) {
        forgetWindow(win);
        cfg_owned = false;
        cfg.deinit(allocator);
        return;
    }

    if (!cfg.has_toolbar_spec) {
        if (findRecordByWindow(win_handle)) |existing| existing.style = effective_style;
        cfg_owned = false;
        cfg.deinit(allocator);
        return;
    }

    const delegate_cls = ensureDelegateClass() orelse return error.NativeCallFailed;
    const delegate = macos.msgSend0(macos.msgSend0(delegate_cls, "alloc"), "init") orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(delegate, "release");

    const record = try allocator.create(ToolbarRecord);
    errdefer allocator.destroy(record);
    record.* = .{
        .allocator = allocator,
        .window = win_handle,
        .delegate = delegate,
        .style = effective_style,
        .config = cfg,
    };
    cfg_owned = false;
    errdefer record.deinit();

    const ident_str = record.config.identifier orelse "craft.toolbar";
    const NSToolbar = macos.getClass("NSToolbar");
    const toolbar = macos.msgSend1(macos.msgSend0(NSToolbar, "alloc"), "initWithIdentifier:", macos.createNSString(ident_str)) orelse
        return error.NativeCallFailed;
    record.toolbar = toolbar;

    // Detach any previous toolbar for this window before installing the replacement.
    forgetWindow(win);
    insertRecord(record) catch |err| {
        macos.msgSendVoid0(toolbar, "release");
        return err;
    };

    const mode = record.config.display_mode orelse DisplayMode.defaultFor(effective_style);
    macos.msgSendVoid1(toolbar, "setDelegate:", delegate);
    macos.msgSendVoid1Ulong(toolbar, "setDisplayMode:", @intFromEnum(mode));
    macos.msgSendVoid1(toolbar, "setAllowsUserCustomization:", record.config.allows_user_customization);
    macos.msgSendVoid1(toolbar, "setAutosavesConfiguration:", false);
    macos.msgSendVoid1(toolbar, "setShowsBaselineSeparator:", record.config.shows_baseline_separator);
    macos.msgSendVoid1(win, "setToolbar:", toolbar);

    if (record.config.selected_item) |sel_id| {
        if (record.findItemByIdentifier(sel_id)) |spec| {
            if (spec.selectable) {
                macos.msgSendVoid1(toolbar, "setSelectedItemIdentifier:", macos.createNSString(spec.identifierString()));
            }
        }
    } else {
        for (record.config.items) |*item| {
            if (item.selectable) {
                macos.msgSendVoid1(toolbar, "setSelectedItemIdentifier:", macos.createNSString(item.identifierString()));
                break;
            }
        }
    }

    if (!toolbar_emitter_registered) {
        _ = capabilities.registerEmitter(.toolbar_select);
        toolbar_emitter_registered = true;
    }
}

/// Programmatically update `NSToolbar.selectedItemIdentifier` for a window.
pub fn setSelectedItem(window: ?*anyopaque, item_id: ?[]const u8) bool {
    if (comptime builtin.os.tag != .macos) return false;
    const win = window orelse return false;
    const rec = findRecordByWindow(@intFromPtr(win)) orelse return false;
    const toolbar = rec.toolbar orelse return false;
    const macos = @import("macos.zig");

    const id = item_id orelse {
        macos.msgSendVoid1(toolbar, "setSelectedItemIdentifier:", @as(macos.objc.id, null));
        return true;
    };
    if (id.len == 0) {
        macos.msgSendVoid1(toolbar, "setSelectedItemIdentifier:", @as(macos.objc.id, null));
        return true;
    }
    const spec = rec.findItemByIdentifier(id) orelse return false;
    if (!spec.selectable) return false;
    macos.msgSendVoid1(toolbar, "setSelectedItemIdentifier:", macos.createNSString(spec.identifierString()));
    return true;
}

/// Detach and release toolbar delegate and owned metadata when a window closes/destroys.
pub fn forgetWindow(window: ?*anyopaque) void {
    if (comptime builtin.os.tag != .macos) return;
    const win = window orelse return;
    const rec = removeRecordForWindow(@intFromPtr(win)) orelse return;
    const macos = @import("macos.zig");
    if (rec.toolbar) |tb| {
        macos.msgSendVoid1(tb, "setDelegate:", @as(macos.objc.id, null));
        macos.msgSendVoid1(win, "setToolbar:", @as(macos.objc.id, null));
        macos.msgSendVoid0(tb, "release");
    }
    if (rec.delegate) |d| {
        macos.msgSendVoid0(d, "release");
    }
    const alloc = rec.allocator;
    rec.deinit();
    alloc.destroy(rec);
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "parseToolbarStyle, parseDisplayMode, and system toolbar identifiers (#676)" {
    try testing.expectEqual(@as(?ToolbarStyle, .preference), ToolbarStyle.parse("preference"));
    try testing.expectEqual(@as(?ToolbarStyle, .unified), ToolbarStyle.parse("unified"));
    try testing.expectEqual(@as(?ToolbarStyle, .unified_compact), ToolbarStyle.parse("unifiedCompact"));
    try testing.expectEqual(@as(?ToolbarStyle, .expanded), ToolbarStyle.parse("expanded"));
    try testing.expectEqual(@as(?ToolbarStyle, .automatic), ToolbarStyle.parse("automatic"));
    try testing.expectEqual(@as(?ToolbarStyle, null), ToolbarStyle.parse("invalid"));

    try testing.expectEqual(DisplayMode.icon_and_label, DisplayMode.defaultFor(.preference));
    try testing.expectEqual(DisplayMode.icon_only, DisplayMode.defaultFor(.unified));
    try testing.expectEqualStrings("NSToolbarFlexibleSpaceItem", ItemKind.flexible_space.systemIdentifier().?);
    try testing.expectEqualStrings("NSToolbarSidebarTrackingSeparatorItem", ItemKind.sidebar_tracking_separator.systemIdentifier().?);
}

test "parseToolbarPayload decodes preference and unified toolbar configurations without leaking (#676)" {
    const pref_json =
        \\{
        \\  "name": "settings",
        \\  "toolbarStyle": "preference",
        \\  "toolbar": {
        \\    "identifier": "app.settings.toolbar",
        \\    "displayMode": "iconAndLabel",
        \\    "selectedItem": "general",
        \\    "items": [
        \\      {"id":"general","label":"General","symbol":"gearshape","selectable":true},
        \\      {"id":"accounts","label":"Accounts","symbol":"at","selectable":true}
        \\    ]
        \\  }
        \\}
    ;
    var pref = (try parseToolbarPayload(testing.allocator, pref_json)).?;
    defer pref.deinit(testing.allocator);
    try testing.expectEqual(@as(?ToolbarStyle, .preference), pref.style);
    try testing.expect(pref.has_toolbar_spec);
    try testing.expectEqualStrings("app.settings.toolbar", pref.identifier.?);
    try testing.expectEqual(@as(?DisplayMode, .icon_and_label), pref.display_mode);
    try testing.expectEqualStrings("general", pref.selected_item.?);
    try testing.expectEqual(@as(usize, 2), pref.items.len);
    try testing.expect(pref.items[0].selectable);
    try testing.expectEqualStrings("gearshape", pref.items[0].symbol.?);

    const unified_json =
        \\{
        \\  "toolbarStyle": "unified",
        \\  "items": [
        \\    {"kind":"sidebarTrackingSeparator"},
        \\    {"id":"mode","kind":"segmented","label":"Mode","segments":["List","Grid"],"selectedSegment":1},
        \\    {"kind":"flexibleSpace"},
        \\    {"id":"find","kind":"search","label":"Search","placeholder":"Filter"}
        \\  ]
        \\}
    ;
    var unified = (try parseToolbarPayload(testing.allocator, unified_json)).?;
    defer unified.deinit(testing.allocator);
    try testing.expectEqual(@as(?ToolbarStyle, .unified), unified.style);
    try testing.expectEqual(@as(usize, 4), unified.items.len);
    try testing.expectEqual(ItemKind.sidebar_tracking_separator, unified.items[0].kind);
    try testing.expectEqual(ItemKind.segmented, unified.items[1].kind);
    try testing.expectEqual(@as(usize, 2), unified.items[1].segments.len);
    try testing.expectEqual(@as(i32, 1), unified.items[1].selected_segment);
    try testing.expectEqual(ItemKind.search, unified.items[3].kind);
    try testing.expectEqualStrings("Filter", unified.items[3].placeholder.?);

    try testing.expect((try parseToolbarPayload(testing.allocator, "{\"name\":\"plain\"}")) == null);
    var clear_cfg = (try parseToolbarPayload(testing.allocator, "{\"toolbar\":null}")).?;
    defer clear_cfg.deinit(testing.allocator);
    try testing.expect(clear_cfg.clear_toolbar);
    try testing.expect(!clear_cfg.has_toolbar_spec);
    try testing.expectError(error.InvalidParameter, parseToolbarPayload(testing.allocator, "{\"toolbarStyle\":\"bogus\"}"));
    try testing.expectError(error.InvalidParameter, parseToolbarPayload(testing.allocator, "{\"toolbar\":123}"));
}

test "formatSelectEventJS escapes strings safely (#676)" {
    const js = try formatSelectEventJS(testing.allocator, "settings", "accounts", "tab", null, null);
    defer testing.allocator.free(js);
    try testing.expectEqualStrings(
        "window.dispatchEvent(new CustomEvent('craft:toolbar:select',{detail:{window:\"settings\",itemId:\"accounts\",kind:\"tab\"}}));",
        js,
    );

    const search_js = try formatSelectEventJS(testing.allocator, "main", "find", "search", null, "a\"b\\c");
    defer testing.allocator.free(search_js);
    try testing.expect(std.mem.indexOf(u8, search_js, ",query:\"a\\\"b\\\\c\"") != null);
}
