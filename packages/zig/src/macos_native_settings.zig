//! Declarative hybrid native AppKit Settings/Preferences window for
//! `craft-runtime` WebView apps (`craft.settings.openNative`, #679).
//!
//! Lets a WebView app open a genuine macOS AppKit `NSWindow` with `.preference`
//! `NSToolbar` (selectable SF Symbol tabs + animated top-anchored height resize
//! respecting Reduce Motion) or `.sidebar` rail and native AppKit controls
//! (`NSSwitch`, `NSButton` checkbox/button/help, `NSPopUpButton`, `NSTextField`,
//! `NSSegmentedControl`, `NSSlider`, `NSColorWell`, `NSBox` separator), streaming
//! user edits back to the owning WebView via `craft:settings:change` and
//! `craft:settings:close`.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const color_parse = @import("color.zig");
const window_context = @import("window_context.zig");

pub const SettingsStyle = enum {
    preference,
    sidebar,

    pub fn parse(raw: []const u8) ?SettingsStyle {
        if (std.mem.eql(u8, raw, "preference")) return .preference;
        if (std.mem.eql(u8, raw, "sidebar")) return .sidebar;
        return null;
    }
};

pub const ControlKind = enum {
    switch_toggle,
    checkbox,
    popup,
    text_field,
    segmented,
    slider,
    color_well,
    button,
    help_button,
    separator,
    section,
    label,

    pub fn parse(raw: []const u8) ?ControlKind {
        if (std.mem.eql(u8, raw, "switch") or std.mem.eql(u8, raw, "toggle")) return .switch_toggle;
        if (std.mem.eql(u8, raw, "checkbox")) return .checkbox;
        if (std.mem.eql(u8, raw, "popup") or std.mem.eql(u8, raw, "select")) return .popup;
        if (std.mem.eql(u8, raw, "text") or std.mem.eql(u8, raw, "textField") or std.mem.eql(u8, raw, "input")) return .text_field;
        if (std.mem.eql(u8, raw, "segmented")) return .segmented;
        if (std.mem.eql(u8, raw, "slider")) return .slider;
        if (std.mem.eql(u8, raw, "color") or std.mem.eql(u8, raw, "colorWell")) return .color_well;
        if (std.mem.eql(u8, raw, "button")) return .button;
        if (std.mem.eql(u8, raw, "help") or std.mem.eql(u8, raw, "helpButton")) return .help_button;
        if (std.mem.eql(u8, raw, "separator")) return .separator;
        if (std.mem.eql(u8, raw, "section") or std.mem.eql(u8, raw, "heading")) return .section;
        if (std.mem.eql(u8, raw, "label") or std.mem.eql(u8, raw, "textLabel")) return .label;
        return null;
    }
};

pub const OptionItem = struct {
    value: []u8,
    label: []u8,

    pub fn deinit(self: *OptionItem, allocator: std.mem.Allocator) void {
        allocator.free(self.value);
        allocator.free(self.label);
    }
};

pub const FieldSpec = struct {
    key: []u8,
    kind: ControlKind,
    label: []u8,
    description: ?[]u8 = null,
    placeholder: ?[]u8 = null,
    value_string: ?[]u8 = null,
    value_bool: ?bool = null,
    value_number: ?f64 = null,
    min_value: f64 = 0.0,
    max_value: f64 = 100.0,
    options: []OptionItem = &.{},
    disabled: bool = false,
    pref_key: ?[]u8 = null,

    pub fn deinit(self: *FieldSpec, allocator: std.mem.Allocator) void {
        allocator.free(self.key);
        allocator.free(self.label);
        if (self.description) |s| allocator.free(s);
        if (self.placeholder) |s| allocator.free(s);
        if (self.value_string) |s| allocator.free(s);
        for (self.options) |*opt| opt.deinit(allocator);
        if (self.options.len > 0) allocator.free(self.options);
        if (self.pref_key) |s| allocator.free(s);
    }

    pub fn rowHeight(self: *const FieldSpec) f64 {
        const base: f64 = switch (self.kind) {
            .separator => 14.0,
            .section => 26.0,
            .label => 22.0,
            .help_button => 28.0,
            else => 32.0,
        };
        return if (self.description != null) base + 16.0 else base;
    }
};

pub const PaneSpec = struct {
    id: []u8,
    title: []u8,
    symbol: ?[]u8 = null,
    width: ?f64 = null,
    height: ?f64 = null,
    fields: []FieldSpec = &.{},

    pub fn deinit(self: *PaneSpec, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        allocator.free(self.title);
        if (self.symbol) |s| allocator.free(s);
        for (self.fields) |*f| f.deinit(allocator);
        if (self.fields.len > 0) allocator.free(self.fields);
    }
};

pub const SettingsWindowSpec = struct {
    name: []u8,
    title: []u8,
    style: SettingsStyle = .preference,
    width: f64 = 540.0,
    height: f64 = 360.0,
    selected_pane: ?[]u8 = null,
    panes: []PaneSpec = &.{},

    pub fn deinit(self: *SettingsWindowSpec, allocator: std.mem.Allocator) void {
        allocator.free(self.name);
        allocator.free(self.title);
        if (self.selected_pane) |s| allocator.free(s);
        for (self.panes) |*p| p.deinit(allocator);
        if (self.panes.len > 0) allocator.free(self.panes);
    }

    pub fn findPaneIndex(self: *const SettingsWindowSpec, pane_id: []const u8) ?usize {
        for (self.panes, 0..) |*pane, idx| {
            if (std.mem.eql(u8, pane.id, pane_id)) return idx;
        }
        return null;
    }
};

/// Compute a clean macOS Preferences pane content height from its declarative fields.
pub fn computePaneContentHeight(pane: *const PaneSpec) f64 {
    if (pane.height) |explicit| return @max(120.0, explicit);
    var total: f64 = 40.0; // top + bottom padding
    for (pane.fields) |*field| {
        total += field.rowHeight() + 6.0;
    }
    return @max(140.0, total);
}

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

fn parseField(allocator: std.mem.Allocator, obj: std.json.ObjectMap, index: usize) !FieldSpec {
    const raw_kind = jsonStringField(obj, "kind") orelse jsonStringField(obj, "type") orelse return error.InvalidParameter;
    const kind = ControlKind.parse(raw_kind) orelse return error.InvalidParameter;

    const key = if (jsonStringField(obj, "key") orelse jsonStringField(obj, "id")) |raw_key| blk: {
        if (containsNul(raw_key)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, raw_key);
    } else switch (kind) {
        .separator, .section, .label, .help_button => try std.fmt.allocPrint(allocator, "{s}-{d}", .{ raw_kind, index }),
        else => return error.InvalidParameter,
    };
    errdefer allocator.free(key);

    const label_raw = jsonStringField(obj, "label") orelse jsonStringField(obj, "title") orelse "";
    if (containsNul(label_raw)) return error.InvalidParameter;
    const label = try allocator.dupe(u8, label_raw);
    errdefer allocator.free(label);

    const description = if (jsonStringField(obj, "description") orelse jsonStringField(obj, "subtitle")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (description) |s| allocator.free(s);

    const placeholder = if (jsonStringField(obj, "placeholder")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (placeholder) |s| allocator.free(s);

    const pref_key = if (jsonStringField(obj, "prefKey")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (pref_key) |s| allocator.free(s);

    var value_string: ?[]u8 = null;
    errdefer if (value_string) |s| allocator.free(s);
    var value_bool: ?bool = null;
    var value_number: ?f64 = null;

    if (obj.get("value")) |v| {
        switch (v) {
            .string => |s| {
                if (containsNul(s)) return error.InvalidParameter;
                value_string = try allocator.dupe(u8, s);
            },
            .bool => |b| value_bool = b,
            .integer => |n| value_number = @floatFromInt(n),
            .float => |f| if (std.math.isFinite(f)) {
                value_number = f;
            },
            else => {},
        }
    }

    var options: std.ArrayListUnmanaged(OptionItem) = .empty;
    errdefer {
        for (options.items) |*opt| opt.deinit(allocator);
        options.deinit(allocator);
    }
    if (obj.get("options") orelse obj.get("segments")) |opts_val| {
        if (opts_val != .array) return error.InvalidParameter;
        for (opts_val.array.items) |entry| {
            switch (entry) {
                .string => |s| {
                    if (containsNul(s)) return error.InvalidParameter;
                    const v_copy = try allocator.dupe(u8, s);
                    errdefer allocator.free(v_copy);
                    const l_copy = try allocator.dupe(u8, s);
                    errdefer allocator.free(l_copy);
                    try options.append(allocator, .{ .value = v_copy, .label = l_copy });
                },
                .object => |o| {
                    const v_raw = jsonStringField(o, "value") orelse jsonStringField(o, "id") orelse jsonStringField(o, "label") orelse continue;
                    const l_raw = jsonStringField(o, "label") orelse jsonStringField(o, "title") orelse v_raw;
                    if (containsNul(v_raw) or containsNul(l_raw)) return error.InvalidParameter;
                    const v_copy = try allocator.dupe(u8, v_raw);
                    errdefer allocator.free(v_copy);
                    const l_copy = try allocator.dupe(u8, l_raw);
                    errdefer allocator.free(l_copy);
                    try options.append(allocator, .{ .value = v_copy, .label = l_copy });
                },
                else => {},
            }
        }
    }

    return .{
        .key = key,
        .kind = kind,
        .label = label,
        .description = description,
        .placeholder = placeholder,
        .value_string = value_string,
        .value_bool = value_bool,
        .value_number = value_number,
        .min_value = jsonFloatField(obj, "min") orelse 0.0,
        .max_value = jsonFloatField(obj, "max") orelse 100.0,
        .options = try options.toOwnedSlice(allocator),
        .disabled = jsonBoolField(obj, "disabled") orelse false,
        .pref_key = pref_key,
    };
}

/// Parse `{ name?, title?, style?: 'preference'|'sidebar', width?, height?, selectedPane?, panes: [...] }`.
pub fn parseSettingsPayload(allocator: std.mem.Allocator, json_data: []const u8) !SettingsWindowSpec {
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_data, .{}) catch
        return error.InvalidJSON;
    defer parsed.deinit();
    if (parsed.value != .object) return error.InvalidJSON;
    const obj = parsed.value.object;

    const panes_val = obj.get("panes") orelse return error.InvalidParameter;
    if (panes_val != .array or panes_val.array.items.len == 0) return error.InvalidParameter;

    const style: SettingsStyle = if (jsonStringField(obj, "style")) |raw|
        SettingsStyle.parse(raw) orelse return error.InvalidParameter
    else
        .preference;

    const name_raw = jsonStringField(obj, "name") orelse "native-settings";
    if (containsNul(name_raw)) return error.InvalidParameter;
    const name = try allocator.dupe(u8, name_raw);
    errdefer allocator.free(name);

    const title_raw = jsonStringField(obj, "title") orelse "Settings";
    if (containsNul(title_raw)) return error.InvalidParameter;
    const title = try allocator.dupe(u8, title_raw);
    errdefer allocator.free(title);

    const selected_pane = if (jsonStringField(obj, "selectedPane")) |raw| blk: {
        if (containsNul(raw)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, raw);
    } else null;
    errdefer if (selected_pane) |s| allocator.free(s);

    var panes: std.ArrayListUnmanaged(PaneSpec) = .empty;
    errdefer {
        for (panes.items) |*p| p.deinit(allocator);
        panes.deinit(allocator);
    }

    for (panes_val.array.items, 0..) |entry, pane_idx| {
        if (entry != .object) return error.InvalidParameter;
        const p_obj = entry.object;
        const id_raw = jsonStringField(p_obj, "id") orelse return error.InvalidParameter;
        if (containsNul(id_raw)) return error.InvalidParameter;
        const id_copy = try allocator.dupe(u8, id_raw);
        errdefer allocator.free(id_copy);

        const p_title_raw = jsonStringField(p_obj, "title") orelse jsonStringField(p_obj, "label") orelse id_raw;
        if (containsNul(p_title_raw)) return error.InvalidParameter;
        const p_title = try allocator.dupe(u8, p_title_raw);
        errdefer allocator.free(p_title);

        const symbol = if (jsonStringField(p_obj, "symbol") orelse jsonStringField(p_obj, "icon")) |raw| blk: {
            if (containsNul(raw)) return error.InvalidParameter;
            break :blk try allocator.dupe(u8, raw);
        } else null;
        errdefer if (symbol) |s| allocator.free(s);

        var fields: std.ArrayListUnmanaged(FieldSpec) = .empty;
        errdefer {
            for (fields.items) |*f| f.deinit(allocator);
            fields.deinit(allocator);
        }
        if (p_obj.get("fields")) |fields_val| {
            if (fields_val != .array) return error.InvalidParameter;
            for (fields_val.array.items, 0..) |f_entry, f_idx| {
                if (f_entry != .object) continue;
                try fields.append(allocator, try parseField(allocator, f_entry.object, pane_idx * 100 + f_idx));
            }
        }

        try panes.append(allocator, .{
            .id = id_copy,
            .title = p_title,
            .symbol = symbol,
            .width = jsonFloatField(p_obj, "width"),
            .height = jsonFloatField(p_obj, "height"),
            .fields = try fields.toOwnedSlice(allocator),
        });
    }

    return .{
        .name = name,
        .title = title,
        .style = style,
        .width = @max(320.0, jsonFloatField(obj, "width") orelse 540.0),
        .height = @max(180.0, jsonFloatField(obj, "height") orelse 360.0),
        .selected_pane = selected_pane,
        .panes = try panes.toOwnedSlice(allocator),
    };
}

/// Format `craft:settings:change` event JS safely for WebView evaluation.
pub fn formatSettingsChangeEventJS(
    allocator: std.mem.Allocator,
    window_name: []const u8,
    pane_id: []const u8,
    key: []const u8,
    pref_key: ?[]const u8,
    value_json: []const u8,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "window.dispatchEvent(new CustomEvent('craft:settings:change',{detail:{window:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, window_name);
    try out.appendSlice(allocator, "\",pane:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, pane_id);
    try out.appendSlice(allocator, "\",key:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, key);
    try out.append(allocator, '"');
    if (pref_key) |pk| {
        try out.appendSlice(allocator, ",prefKey:\"");
        try bridge_error.appendJsonEscaped(allocator, &out, pk);
        try out.append(allocator, '"');
    }
    try out.appendSlice(allocator, ",value:");
    try out.appendSlice(allocator, value_json);
    try out.appendSlice(allocator, "}}));");
    return out.toOwnedSlice(allocator);
}

/// Format `craft:settings:close` event JS safely for WebView evaluation.
pub fn formatSettingsCloseEventJS(allocator: std.mem.Allocator, window_name: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "window.dispatchEvent(new CustomEvent('craft:settings:close',{detail:{window:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, window_name);
    try out.appendSlice(allocator, "\"}}));");
    return out.toOwnedSlice(allocator);
}

/// Format the JSON result returned by `openNativeSettings`.
pub fn formatOpenResultJSON(allocator: std.mem.Allocator, window_name: []const u8, pane_id: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"name\":\"");
    try bridge_error.appendJsonEscaped(allocator, &out, window_name);
    try out.appendSlice(allocator, "\",\"pane\":\"");
    try bridge_error.appendJsonEscaped(allocator, &out, pane_id);
    try out.appendSlice(allocator, "\",\"opened\":true}");
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// macOS Objective-C Runtime Native AppKit Settings Window Implementation
// ============================================================================

const ControlBinding = struct {
    control: usize,
    pane_index: usize,
    field_index: usize,
};

const SidebarTabBinding = struct {
    button: usize,
    pane_index: usize,
};

const SettingsRecord = struct {
    allocator: std.mem.Allocator,
    window: ?*anyopaque = null,
    delegate: ?*anyopaque = null,
    toolbar: ?*anyopaque = null,
    owner_webview: usize = 0,
    active_pane_index: usize = 0,
    spec: SettingsWindowSpec,
    bindings: std.ArrayListUnmanaged(ControlBinding) = .empty,
    sidebar_tabs: std.ArrayListUnmanaged(SidebarTabBinding) = .empty,

    fn deinit(self: *SettingsRecord) void {
        self.bindings.deinit(self.allocator);
        self.sidebar_tabs.deinit(self.allocator);
        self.spec.deinit(self.allocator);
    }

    fn findBinding(self: *const SettingsRecord, control_ptr: usize) ?ControlBinding {
        for (self.bindings.items) |b| {
            if (b.control == control_ptr) return b;
        }
        return null;
    }

    fn findSidebarTab(self: *const SettingsRecord, button_ptr: usize) ?usize {
        for (self.sidebar_tabs.items) |t| {
            if (t.button == button_ptr) return t.pane_index;
        }
        return null;
    }
};

const max_settings_windows = 8;
var settings_slots: [max_settings_windows]?*SettingsRecord = std.mem.zeroes([max_settings_windows]?*SettingsRecord);
var settings_delegate_class: ?*anyopaque = null;
var settings_emitters_registered: bool = false;

fn findRecordByName(name: []const u8) ?*SettingsRecord {
    for (settings_slots) |slot| {
        const rec = slot orelse continue;
        if (std.mem.eql(u8, rec.spec.name, name)) return rec;
    }
    return null;
}

fn findRecordByDelegate(delegate_ptr: usize) ?*SettingsRecord {
    for (settings_slots) |slot| {
        const rec = slot orelse continue;
        if (rec.delegate) |d| {
            if (@intFromPtr(d) == delegate_ptr) return rec;
        }
    }
    return null;
}

fn isLiveRecord(target: *const SettingsRecord) bool {
    for (settings_slots) |slot| {
        if (slot == target) return true;
    }
    return false;
}

fn insertRecord(record: *SettingsRecord) !void {
    for (&settings_slots) |*slot| {
        if (slot.* == null) {
            slot.* = record;
            return;
        }
    }
    return error.TooManySettingsWindows;
}

fn removeRecord(target: *SettingsRecord) void {
    for (&settings_slots) |*slot| {
        if (slot.* == target) {
            slot.* = null;
            return;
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

fn evalInOwner(owner_webview: usize, js: []const u8) void {
    if (comptime builtin.os.tag != .macos) return;
    if (owner_webview == 0) return;
    const macos = @import("macos.zig");
    macos.tryEvalJSInWebView(@ptrFromInt(owner_webview), js) catch {};
}

fn deliverChange(rec: *const SettingsRecord, pane_idx: usize, field_idx: usize, value_json: []const u8) void {
    if (pane_idx >= rec.spec.panes.len) return;
    const pane = &rec.spec.panes[pane_idx];
    if (field_idx >= pane.fields.len) return;
    const field = &pane.fields[field_idx];
    const js = formatSettingsChangeEventJS(
        std.heap.c_allocator,
        rec.spec.name,
        pane.id,
        field.key,
        field.pref_key,
        value_json,
    ) catch return;
    defer std.heap.c_allocator.free(js);
    evalInOwner(rec.owner_webview, js);
}

fn destroyRecord(rec: *SettingsRecord, emit_close: bool) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    removeRecord(rec);
    const owner_wv = rec.owner_webview;
    const alloc = rec.allocator;
    const name_copy = std.heap.c_allocator.dupe(u8, rec.spec.name) catch null;
    defer if (name_copy) |s| std.heap.c_allocator.free(s);

    if (rec.toolbar) |tb| {
        macos.msgSendVoid1(tb, "setDelegate:", @as(macos.objc.id, null));
        if (rec.window) |w| macos.msgSendVoid1(w, "setToolbar:", @as(macos.objc.id, null));
        macos.msgSendVoid0(tb, "release");
    }
    if (rec.window) |w| {
        macos.msgSendVoid1(w, "setDelegate:", @as(macos.objc.id, null));
        macos.msgSendVoid0(w, "release");
    }
    if (rec.delegate) |d| {
        macos.msgSendVoid0(d, "release");
    }
    rec.deinit();
    alloc.destroy(rec);

    if (emit_close) {
        if (name_copy) |name| {
            if (formatSettingsCloseEventJS(std.heap.c_allocator, name)) |js| {
                defer std.heap.c_allocator.free(js);
                evalInOwner(owner_wv, js);
            } else |_| {}
        }
    }
}

fn makeNSView(frame: anytype) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const NSView = macos.getClass("NSView");
    const init_view: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect) callconv(.c) macos.objc.id =
        @ptrCast(&macos.objc.objc_msgSend);
    const v = init_view(macos.msgSend0(NSView, "alloc"), macos.sel("initWithFrame:"), frame);
    if (v != null) _ = macos.msgSend0(v, "autorelease");
    return v;
}

fn populateFieldsView(rec: *SettingsRecord, container: *anyopaque, pane_index: usize, content_x: f64, content_w: f64, content_h: f64) void {
    if (comptime builtin.os.tag != .macos) return;
    if (pane_index >= rec.spec.panes.len) return;
    const macos = @import("macos.zig");
    const delegate = rec.delegate orelse return;
    const pane = &rec.spec.panes[pane_index];

    const NSTextField = macos.getClass("NSTextField");
    const NSButton = macos.getClass("NSButton");
    const NSSwitch = macos.getClass("NSSwitch");
    const NSPopUpButton = macos.getClass("NSPopUpButton");
    const NSSegmentedControl = macos.getClass("NSSegmentedControl");
    const NSSlider = macos.getClass("NSSlider");
    const NSColorWell = macos.getClass("NSColorWell");
    const NSBox = macos.getClass("NSBox");
    const NSFont = macos.getClass("NSFont");
    const NSColor = macos.getClass("NSColor");

    const make_font: *const fn (macos.objc.Class, macos.objc.SEL, f64, f64) callconv(.c) macos.objc.id =
        @ptrCast(&macos.objc.objc_msgSend);
    const init_rect: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect) callconv(.c) macos.objc.id =
        @ptrCast(&macos.objc.objc_msgSend);
    const set_long: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
        @ptrCast(&macos.objc.objc_msgSend);
    const set_ulong: *const fn (macos.objc.id, macos.objc.SEL, c_ulong) callconv(.c) void =
        @ptrCast(&macos.objc.objc_msgSend);

    const pad_x: f64 = 24.0;
    const label_col_w: f64 = @min(170.0, content_w * 0.36);
    const ctrl_x: f64 = content_x + pad_x + label_col_w + 12.0;
    const ctrl_w: f64 = @max(120.0, content_w - pad_x * 2.0 - label_col_w - 12.0);
    var cursor_y: f64 = content_h - 20.0;

    for (pane.fields, 0..) |*field, f_idx| {
        const row_h = field.rowHeight();
        cursor_y -= row_h;
        const y = @max(12.0, cursor_y);

        switch (field.kind) {
            .separator => {
                const sep = init_rect(macos.msgSend0(NSBox, "alloc"), macos.sel("initWithFrame:"), .{
                    .origin = .{ .x = content_x + pad_x, .y = y + 6.0 },
                    .size = .{ .width = @max(40.0, content_w - pad_x * 2.0), .height = 1.0 },
                });
                if (sep != null) {
                    _ = macos.msgSend0(sep, "autorelease");
                    set_ulong(sep, macos.sel("setBoxType:"), 2); // NSBoxSeparator
                    macos.msgSendVoid1(container, "addSubview:", sep);
                }
            },
            .section => {
                const heading = macos.msgSend1(NSTextField, "wrappingLabelWithString:", macos.createNSString(field.label));
                if (heading != null) {
                    if (make_font(NSFont, macos.sel("systemFontOfSize:weight:"), 13.0, 0.23)) |f| {
                        macos.msgSendVoid1(heading, "setFont:", f);
                    }
                    macos.msgSendVoid1Rect(heading, "setFrame:", .{
                        .origin = .{ .x = content_x + pad_x, .y = y + 2.0 },
                        .size = .{ .width = @max(40.0, content_w - pad_x * 2.0), .height = 20.0 },
                    });
                    macos.msgSendVoid1(container, "addSubview:", heading);
                }
            },
            .label => {
                const txt = macos.msgSend1(NSTextField, "wrappingLabelWithString:", macos.createNSString(field.label));
                if (txt != null) {
                    if (macos.msgSend0(NSColor, "secondaryLabelColor")) |col| macos.msgSendVoid1(txt, "setTextColor:", col);
                    macos.msgSendVoid1Rect(txt, "setFrame:", .{
                        .origin = .{ .x = content_x + pad_x, .y = y },
                        .size = .{ .width = @max(40.0, content_w - pad_x * 2.0), .height = 20.0 },
                    });
                    macos.msgSendVoid1(container, "addSubview:", txt);
                }
            },
            .help_button => {
                const btn = init_rect(macos.msgSend0(NSButton, "alloc"), macos.sel("initWithFrame:"), .{
                    .origin = .{ .x = content_x + content_w - pad_x - 24.0, .y = y },
                    .size = .{ .width = 24.0, .height = 24.0 },
                });
                if (btn != null) {
                    _ = macos.msgSend0(btn, "autorelease");
                    set_ulong(btn, macos.sel("setBezelStyle:"), 9); // NSBezelStyleHelpButton
                    macos.msgSendVoid1(btn, "setTitle:", macos.createNSString(""));
                    macos.msgSendVoid1(btn, "setEnabled:", !field.disabled);
                    macos.msgSendVoid1(btn, "setTarget:", delegate);
                    macos.msgSendVoid1(btn, "setAction:", macos.sel("craftSettingsButtonClicked:"));
                    macos.msgSendVoid1(container, "addSubview:", btn);
                    rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(btn), .pane_index = pane_index, .field_index = f_idx }) catch {};
                }
            },
            .checkbox => {
                const btn = init_rect(macos.msgSend0(NSButton, "alloc"), macos.sel("initWithFrame:"), .{
                    .origin = .{ .x = ctrl_x, .y = y + 4.0 },
                    .size = .{ .width = ctrl_w, .height = 22.0 },
                });
                if (btn != null) {
                    _ = macos.msgSend0(btn, "autorelease");
                    set_ulong(btn, macos.sel("setButtonType:"), 3); // NSButtonTypeSwitch
                    macos.msgSendVoid1(btn, "setTitle:", macos.createNSString(field.label));
                    set_long(btn, macos.sel("setState:"), if (field.value_bool orelse false) 1 else 0);
                    macos.msgSendVoid1(btn, "setEnabled:", !field.disabled);
                    macos.msgSendVoid1(btn, "setTarget:", delegate);
                    macos.msgSendVoid1(btn, "setAction:", macos.sel("craftSettingsCheckboxChanged:"));
                    macos.msgSendVoid1(container, "addSubview:", btn);
                    rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(btn), .pane_index = pane_index, .field_index = f_idx }) catch {};
                }
            },
            else => {
                // Leading right-aligned macOS Settings label
                if (field.label.len > 0) {
                    const lbl = macos.msgSend1(NSTextField, "labelWithString:", macos.createNSString(field.label));
                    if (lbl != null) {
                        set_long(lbl, macos.sel("setAlignment:"), 2); // NSTextAlignmentRight
                        macos.msgSendVoid1Rect(lbl, "setFrame:", .{
                            .origin = .{ .x = content_x + pad_x, .y = y + 6.0 },
                            .size = .{ .width = label_col_w, .height = 20.0 },
                        });
                        macos.msgSendVoid1(container, "addSubview:", lbl);
                    }
                }

                switch (field.kind) {
                    .switch_toggle => {
                        const sw = init_rect(macos.msgSend0(NSSwitch, "alloc"), macos.sel("initWithFrame:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 4.0 },
                            .size = .{ .width = 38.0, .height = 22.0 },
                        });
                        if (sw != null) {
                            _ = macos.msgSend0(sw, "autorelease");
                            set_long(sw, macos.sel("setState:"), if (field.value_bool orelse false) 1 else 0);
                            macos.msgSendVoid1(sw, "setEnabled:", !field.disabled);
                            macos.msgSendVoid1(sw, "setTarget:", delegate);
                            macos.msgSendVoid1(sw, "setAction:", macos.sel("craftSettingsSwitchChanged:"));
                            macos.msgSendVoid1(container, "addSubview:", sw);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(sw), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    .popup => {
                        const init_popup: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect, bool) callconv(.c) macos.objc.id =
                            @ptrCast(&macos.objc.objc_msgSend);
                        const pop = init_popup(macos.msgSend0(NSPopUpButton, "alloc"), macos.sel("initWithFrame:pullsDown:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 3.0 },
                            .size = .{ .width = @min(ctrl_w, 220.0), .height = 26.0 },
                        }, false);
                        if (pop != null) {
                            _ = macos.msgSend0(pop, "autorelease");
                            var sel_idx: c_long = 0;
                            for (field.options, 0..) |*opt, opt_idx| {
                                macos.msgSendVoid1(pop, "addItemWithTitle:", macos.createNSString(opt.label));
                                if (field.value_string) |vs| {
                                    if (std.mem.eql(u8, vs, opt.value)) sel_idx = @intCast(opt_idx);
                                }
                            }
                            if (field.options.len > 0) set_long(pop, macos.sel("selectItemAtIndex:"), sel_idx);
                            macos.msgSendVoid1(pop, "setEnabled:", !field.disabled);
                            macos.msgSendVoid1(pop, "setTarget:", delegate);
                            macos.msgSendVoid1(pop, "setAction:", macos.sel("craftSettingsPopupChanged:"));
                            macos.msgSendVoid1(container, "addSubview:", pop);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(pop), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    .text_field => {
                        const tf = init_rect(macos.msgSend0(NSTextField, "alloc"), macos.sel("initWithFrame:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 4.0 },
                            .size = .{ .width = ctrl_w, .height = 24.0 },
                        });
                        if (tf != null) {
                            _ = macos.msgSend0(tf, "autorelease");
                            macos.msgSendVoid1(tf, "setEditable:", !field.disabled);
                            macos.msgSendVoid1(tf, "setBezeled:", true);
                            macos.msgSendVoid1(tf, "setDrawsBackground:", true);
                            if (field.value_string) |vs| macos.msgSendVoid1(tf, "setStringValue:", macos.createNSString(vs));
                            if (field.placeholder) |ph| macos.msgSendVoid1(tf, "setPlaceholderString:", macos.createNSString(ph));
                            macos.msgSendVoid1(tf, "setTarget:", delegate);
                            macos.msgSendVoid1(tf, "setAction:", macos.sel("craftSettingsTextChanged:"));
                            macos.msgSendVoid1(tf, "setDelegate:", delegate);
                            macos.msgSendVoid1(container, "addSubview:", tf);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(tf), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    .segmented => {
                        if (field.options.len > 0) {
                            const NSMutableArray = macos.getClass("NSMutableArray");
                            const labels = macos.msgSend0(NSMutableArray, "array");
                            var sel_idx: c_long = 0;
                            for (field.options, 0..) |*opt, opt_idx| {
                                if (labels != null) macos.msgSendVoid1(labels, "addObject:", macos.createNSString(opt.label));
                                if (field.value_string) |vs| {
                                    if (std.mem.eql(u8, vs, opt.value)) sel_idx = @intCast(opt_idx);
                                }
                            }
                            const make_seg: *const fn (macos.objc.Class, macos.objc.SEL, macos.objc.id, c_ulong, macos.objc.id, macos.objc.SEL) callconv(.c) macos.objc.id =
                                @ptrCast(&macos.objc.objc_msgSend);
                            if (labels != null) {
                                const seg = make_seg(
                                    NSSegmentedControl,
                                    macos.sel("segmentedControlWithLabels:trackingMode:target:action:"),
                                    labels,
                                    0,
                                    delegate,
                                    macos.sel("craftSettingsSegmentedChanged:"),
                                );
                                if (seg != null) {
                                    set_long(seg, macos.sel("setSelectedSegment:"), sel_idx);
                                    macos.msgSendVoid1(seg, "setEnabled:", !field.disabled);
                                    macos.msgSendVoid1Rect(seg, "setFrame:", .{
                                        .origin = .{ .x = ctrl_x, .y = y + 3.0 },
                                        .size = .{ .width = @min(ctrl_w, 260.0), .height = 24.0 },
                                    });
                                    macos.msgSendVoid1(container, "addSubview:", seg);
                                    rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(seg), .pane_index = pane_index, .field_index = f_idx }) catch {};
                                }
                            }
                        }
                    },
                    .slider => {
                        const sl = init_rect(macos.msgSend0(NSSlider, "alloc"), macos.sel("initWithFrame:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 5.0 },
                            .size = .{ .width = @min(ctrl_w, 220.0), .height = 20.0 },
                        });
                        if (sl != null) {
                            _ = macos.msgSend0(sl, "autorelease");
                            _ = macos.msgSend1Double(sl, "setMinValue:", field.min_value);
                            _ = macos.msgSend1Double(sl, "setMaxValue:", field.max_value);
                            _ = macos.msgSend1Double(sl, "setDoubleValue:", field.value_number orelse field.min_value);
                            macos.msgSendVoid1(sl, "setContinuous:", false);
                            macos.msgSendVoid1(sl, "setEnabled:", !field.disabled);
                            macos.msgSendVoid1(sl, "setTarget:", delegate);
                            macos.msgSendVoid1(sl, "setAction:", macos.sel("craftSettingsSliderChanged:"));
                            macos.msgSendVoid1(container, "addSubview:", sl);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(sl), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    .color_well => {
                        const cw = init_rect(macos.msgSend0(NSColorWell, "alloc"), macos.sel("initWithFrame:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 3.0 },
                            .size = .{ .width = 44.0, .height = 24.0 },
                        });
                        if (cw != null) {
                            _ = macos.msgSend0(cw, "autorelease");
                            if (field.value_string) |hex| {
                                if (color_parse.parse(hex)) |rgba| {
                                    const make_color: *const fn (macos.objc.Class, macos.objc.SEL, f64, f64, f64, f64) callconv(.c) macos.objc.id =
                                        @ptrCast(&macos.objc.objc_msgSend);
                                    if (make_color(NSColor, macos.sel("colorWithSRGBRed:green:blue:alpha:"), rgba.r, rgba.g, rgba.b, rgba.a)) |c| {
                                        macos.msgSendVoid1(cw, "setColor:", c);
                                    }
                                }
                            }
                            macos.msgSendVoid1(cw, "setEnabled:", !field.disabled);
                            macos.msgSendVoid1(cw, "setTarget:", delegate);
                            macos.msgSendVoid1(cw, "setAction:", macos.sel("craftSettingsColorChanged:"));
                            macos.msgSendVoid1(container, "addSubview:", cw);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(cw), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    .button => {
                        const btn = init_rect(macos.msgSend0(NSButton, "alloc"), macos.sel("initWithFrame:"), .{
                            .origin = .{ .x = ctrl_x, .y = y + 3.0 },
                            .size = .{ .width = 140.0, .height = 26.0 },
                        });
                        if (btn != null) {
                            _ = macos.msgSend0(btn, "autorelease");
                            set_ulong(btn, macos.sel("setBezelStyle:"), 1); // NSBezelStyleRounded
                            macos.msgSendVoid1(btn, "setTitle:", macos.createNSString(field.placeholder orelse field.label));
                            macos.msgSendVoid1(btn, "setEnabled:", !field.disabled);
                            macos.msgSendVoid1(btn, "setTarget:", delegate);
                            macos.msgSendVoid1(btn, "setAction:", macos.sel("craftSettingsButtonClicked:"));
                            macos.msgSendVoid1(container, "addSubview:", btn);
                            rec.bindings.append(rec.allocator, .{ .control = @intFromPtr(btn), .pane_index = pane_index, .field_index = f_idx }) catch {};
                        }
                    },
                    else => {},
                }
            },
        }
        cursor_y -= 6.0;
    }
}

fn renderActivePane(rec: *SettingsRecord, animate_resize: bool) void {
    if (comptime builtin.os.tag != .macos) return;
    const win = rec.window orelse return;
    if (rec.active_pane_index >= rec.spec.panes.len) return;
    const macos = @import("macos.zig");
    const pane = &rec.spec.panes[rec.active_pane_index];

    rec.bindings.clearRetainingCapacity();
    rec.sidebar_tabs.clearRetainingCapacity();

    const content_w = pane.width orelse rec.spec.width;
    const content_h = if (rec.spec.style == .preference)
        computePaneContentHeight(pane)
    else
        @max(rec.spec.height, computePaneContentHeight(pane));

    const root = makeNSView(macos.NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = content_w, .height = content_h },
    }) orelse return;

    if (rec.spec.style == .sidebar) {
        const rail_w: f64 = 172.0;
        const NSVisualEffectView = macos.getClass("NSVisualEffectView");
        const init_rect: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect) callconv(.c) macos.objc.id =
            @ptrCast(&macos.objc.objc_msgSend);
        const set_long: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
            @ptrCast(&macos.objc.objc_msgSend);
        const set_ulong: *const fn (macos.objc.id, macos.objc.SEL, c_ulong) callconv(.c) void =
            @ptrCast(&macos.objc.objc_msgSend);

        if (init_rect(macos.msgSend0(NSVisualEffectView, "alloc"), macos.sel("initWithFrame:"), .{
            .origin = .{ .x = 0, .y = 0 },
            .size = .{ .width = rail_w, .height = content_h },
        })) |rail| {
            _ = macos.msgSend0(rail, "autorelease");
            set_long(rail, macos.sel("setMaterial:"), 7); // NSVisualEffectMaterialSidebar
            set_long(rail, macos.sel("setBlendingMode:"), 0); // NSVisualEffectBlendingModeBehindWindow
            const NSButton = macos.getClass("NSButton");
            var btn_y = content_h - 36.0;
            for (rec.spec.panes, 0..) |*p, idx| {
                if (init_rect(macos.msgSend0(NSButton, "alloc"), macos.sel("initWithFrame:"), .{
                    .origin = .{ .x = 10.0, .y = @max(8.0, btn_y) },
                    .size = .{ .width = rail_w - 20.0, .height = 26.0 },
                })) |btn| {
                    _ = macos.msgSend0(btn, "autorelease");
                    set_ulong(btn, macos.sel("setBezelStyle:"), 11); // NSBezelStyleRecessed
                    macos.msgSendVoid1(btn, "setTitle:", macos.createNSString(p.title));
                    set_long(btn, macos.sel("setState:"), if (idx == rec.active_pane_index) 1 else 0);
                    macos.msgSendVoid1(btn, "setTarget:", rec.delegate);
                    macos.msgSendVoid1(btn, "setAction:", macos.sel("craftSettingsSidebarTabClicked:"));
                    macos.msgSendVoid1(rail, "addSubview:", btn);
                    rec.sidebar_tabs.append(rec.allocator, .{ .button = @intFromPtr(btn), .pane_index = idx }) catch {};
                }
                btn_y -= 30.0;
            }
            macos.msgSendVoid1(root, "addSubview:", rail);
        }
        populateFieldsView(rec, root, rec.active_pane_index, rail_w, @max(240.0, content_w - rail_w), content_h);
    } else {
        populateFieldsView(rec, root, rec.active_pane_index, 0.0, content_w, content_h);
    }

    macos.msgSendVoid1(win, "setContentView:", root);
    macos.msgSendVoid1(win, "setTitle:", macos.createNSString(if (rec.spec.style == .preference) pane.title else rec.spec.title));

    // Convert desired content size into full window frame size (accounting for titlebar + toolbar)
    // and animate smoothly while preserving the top-left edge (#677 + #679).
    const frame_for_content = macos.msgSendRect1Rect(win, "frameRectForContentRect:", .{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = content_w, .height = content_h },
    });
    macos.setWindowSizeAnchored(
        win,
        @intFromFloat(@max(200.0, frame_for_content.size.width)),
        @intFromFloat(@max(140.0, frame_for_content.size.height)),
        animate_resize,
        .top_left,
    );
}

fn objcSettingsToolbarIdentifiers(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    const NSMutableArray = macos.getClass("NSMutableArray");
    const arr = macos.msgSend0(NSMutableArray, "array") orelse return null;
    for (rec.spec.panes) |*pane| {
        macos.msgSendVoid1(arr, "addObject:", macos.createNSString(pane.id));
    }
    return arr;
}

fn objcSettingsToolbarItem(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque, ident_obj: ?*anyopaque, _: bool) callconv(.c) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return null;
    const ident = nsStringToSlice(ident_obj) orelse return null;
    const pane_idx = rec.spec.findPaneIndex(ident) orelse return null;
    const pane = &rec.spec.panes[pane_idx];

    const NSToolbarItem = macos.getClass("NSToolbarItem");
    const item = macos.msgSend1(macos.msgSend0(NSToolbarItem, "alloc"), "initWithItemIdentifier:", ident_obj) orelse return null;
    _ = macos.msgSend0(item, "autorelease");
    macos.msgSendVoid1(item, "setLabel:", macos.createNSString(pane.title));
    macos.msgSendVoid1(item, "setPaletteLabel:", macos.createNSString(pane.title));
    if (pane.symbol) |sym| {
        const NSImage = macos.getClass("NSImage");
        if (macos.msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", macos.createNSString(sym), macos.createNSString(pane.title))) |img| {
            macos.msgSendVoid1(img, "setTemplate:", true);
            macos.msgSendVoid1(item, "setImage:", img);
        }
    }
    macos.msgSendVoid1(item, "setBordered:", false);
    macos.msgSendVoid1(item, "setTarget:", self);
    macos.msgSendVoid1(item, "setAction:", macos.sel("craftSettingsTabClicked:"));
    return item;
}

fn objcSettingsTabClicked(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const ident_obj = macos.msgSend0(sender, "itemIdentifier");
    const ident = nsStringToSlice(ident_obj) orelse return;
    const idx = rec.spec.findPaneIndex(ident) orelse return;
    if (rec.toolbar) |tb| macos.msgSendVoid1(tb, "setSelectedItemIdentifier:", ident_obj);
    if (rec.active_pane_index != idx) {
        rec.active_pane_index = idx;
        renderActivePane(rec, true);
    }
}

fn objcSettingsSidebarTabClicked(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const idx = rec.findSidebarTab(@intFromPtr(sender)) orelse return;
    if (rec.active_pane_index != idx) {
        rec.active_pane_index = idx;
        renderActivePane(rec, true);
    }
}

fn objcSettingsSwitchChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const get_state: *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_long = @ptrCast(&macos.objc.objc_msgSend);
    const on = get_state(sender, macos.sel("state")) != 0;
    rec.spec.panes[b.pane_index].fields[b.field_index].value_bool = on;
    deliverChange(rec, b.pane_index, b.field_index, if (on) "true" else "false");
}

fn objcSettingsPopupChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const get_idx: *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_long = @ptrCast(&macos.objc.objc_msgSend);
    const idx = get_idx(sender, macos.sel("indexOfSelectedItem"));
    const field = &rec.spec.panes[b.pane_index].fields[b.field_index];
    if (idx < 0 or @as(usize, @intCast(idx)) >= field.options.len) return;
    const val = field.options[@intCast(idx)].value;
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    defer buf.deinit(std.heap.c_allocator);
    buf.append(std.heap.c_allocator, '"') catch return;
    bridge_error.appendJsonEscaped(std.heap.c_allocator, &buf, val) catch return;
    buf.append(std.heap.c_allocator, '"') catch return;
    deliverChange(rec, b.pane_index, b.field_index, buf.items);
}

fn objcSettingsSegmentedChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const get_idx: *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_long = @ptrCast(&macos.objc.objc_msgSend);
    const idx = get_idx(sender, macos.sel("selectedSegment"));
    const field = &rec.spec.panes[b.pane_index].fields[b.field_index];
    if (idx < 0 or @as(usize, @intCast(idx)) >= field.options.len) return;
    const val = field.options[@intCast(idx)].value;
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    defer buf.deinit(std.heap.c_allocator);
    buf.append(std.heap.c_allocator, '"') catch return;
    bridge_error.appendJsonEscaped(std.heap.c_allocator, &buf, val) catch return;
    buf.append(std.heap.c_allocator, '"') catch return;
    deliverChange(rec, b.pane_index, b.field_index, buf.items);
}

fn objcSettingsTextChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const text = nsStringToSlice(macos.msgSend0(sender, "stringValue")) orelse "";
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    defer buf.deinit(std.heap.c_allocator);
    buf.append(std.heap.c_allocator, '"') catch return;
    bridge_error.appendJsonEscaped(std.heap.c_allocator, &buf, text) catch return;
    buf.append(std.heap.c_allocator, '"') catch return;
    deliverChange(rec, b.pane_index, b.field_index, buf.items);
}

fn objcSettingsTextDidEndEditing(self: ?*anyopaque, _: ?*anyopaque, note: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    if (note == null) return;
    objcSettingsTextChanged(self, null, macos.msgSend0(note, "object"));
}

fn objcSettingsSliderChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const val = macos.msgSend0Double(sender, "doubleValue");
    rec.spec.panes[b.pane_index].fields[b.field_index].value_number = val;
    var buf: [64]u8 = undefined;
    const num = std.fmt.bufPrint(&buf, "{d}", .{val}) catch return;
    deliverChange(rec, b.pane_index, b.field_index, num);
}

fn objcSettingsColorChanged(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    const color = macos.msgSend0(sender, "color") orelse return;
    const NSColorSpace = macos.getClass("NSColorSpace");
    const srgb_space = macos.msgSend0(NSColorSpace, "sRGBColorSpace");
    const srgb = if (srgb_space != null) (macos.msgSend1(color, "colorUsingColorSpace:", srgb_space) orelse color) else color;
    const r: u8 = @intFromFloat(@round(@min(@max(macos.msgSend0Double(srgb, "redComponent"), 0.0), 1.0) * 255.0));
    const g: u8 = @intFromFloat(@round(@min(@max(macos.msgSend0Double(srgb, "greenComponent"), 0.0), 1.0) * 255.0));
    const bl: u8 = @intFromFloat(@round(@min(@max(macos.msgSend0Double(srgb, "blueComponent"), 0.0), 1.0) * 255.0));
    var buf: [16]u8 = undefined;
    const hex = std.fmt.bufPrint(&buf, "\"#{x:0>2}{x:0>2}{x:0>2}\"", .{ r, g, bl }) catch return;
    deliverChange(rec, b.pane_index, b.field_index, hex);
}

fn objcSettingsButtonClicked(self: ?*anyopaque, _: ?*anyopaque, sender: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    if (sender == null) return;
    const b = rec.findBinding(@intFromPtr(sender)) orelse return;
    deliverChange(rec, b.pane_index, b.field_index, "true");
}

fn objcSettingsWindowWillClose(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    destroyRecord(rec, true);
}

fn ensureDelegateClass() ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    if (settings_delegate_class) |cls| return cls;
    const macos = @import("macos.zig");
    if (macos.objc.objc_getClass("CraftNativeSettingsDelegate")) |existing| {
        settings_delegate_class = existing;
        return existing;
    }
    const cls = macos.objc.objc_allocateClassPair(macos.getClass("NSObject"), "CraftNativeSettingsDelegate", 0) orelse return null;
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarAllowedItemIdentifiers:"), @ptrCast(@constCast(&objcSettingsToolbarIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarDefaultItemIdentifiers:"), @ptrCast(@constCast(&objcSettingsToolbarIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbarSelectableItemIdentifiers:"), @ptrCast(@constCast(&objcSettingsToolbarIdentifiers)), "@@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("toolbar:itemForItemIdentifier:willBeInsertedIntoToolbar:"), @ptrCast(@constCast(&objcSettingsToolbarItem)), "@@:@@B");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsTabClicked:"), @ptrCast(@constCast(&objcSettingsTabClicked)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsSidebarTabClicked:"), @ptrCast(@constCast(&objcSettingsSidebarTabClicked)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsSwitchChanged:"), @ptrCast(@constCast(&objcSettingsSwitchChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsCheckboxChanged:"), @ptrCast(@constCast(&objcSettingsSwitchChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsPopupChanged:"), @ptrCast(@constCast(&objcSettingsPopupChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsSegmentedChanged:"), @ptrCast(@constCast(&objcSettingsSegmentedChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsTextChanged:"), @ptrCast(@constCast(&objcSettingsTextChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("controlTextDidEndEditing:"), @ptrCast(@constCast(&objcSettingsTextDidEndEditing)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsSliderChanged:"), @ptrCast(@constCast(&objcSettingsSliderChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsColorChanged:"), @ptrCast(@constCast(&objcSettingsColorChanged)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("craftSettingsButtonClicked:"), @ptrCast(@constCast(&objcSettingsButtonClicked)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("windowWillClose:"), @ptrCast(@constCast(&objcSettingsWindowWillClose)), "v@:@");
    macos.objc.objc_registerClassPair(cls);
    settings_delegate_class = cls;
    return cls;
}

/// Open (or focus & replace) a declarative native AppKit Settings window (#679).
pub fn open(allocator: std.mem.Allocator, json_data: []const u8) ![]u8 {
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    var spec = try parseSettingsPayload(allocator, json_data);
    var spec_owned = true;
    errdefer if (spec_owned) spec.deinit(allocator);

    const active_idx: usize = if (spec.selected_pane) |sel|
        spec.findPaneIndex(sel) orelse 0
    else
        0;
    const result_json = try formatOpenResultJSON(allocator, spec.name, spec.panes[active_idx].id);
    errdefer allocator.free(result_json);

    // Replace existing native Settings window with the same name cleanly.
    _ = close(spec.name);

    const macos = @import("macos.zig");
    const delegate_cls = ensureDelegateClass() orelse return error.NativeCallFailed;
    const delegate = macos.msgSend0(macos.msgSend0(delegate_cls, "alloc"), "init") orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(delegate, "release");

    const init_h = computePaneContentHeight(&spec.panes[active_idx]);
    const NSWindow = macos.getClass("NSWindow");
    const init_win: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect, c_ulong, c_ulong, bool) callconv(.c) macos.objc.id =
        @ptrCast(&macos.objc.objc_msgSend);
    const style_mask: c_ulong = (1 << 0) | (1 << 1) | (1 << 2); // titled | closable | miniaturizable
    const win = init_win(
        macos.msgSend0(NSWindow, "alloc"),
        macos.sel("initWithContentRect:styleMask:backing:defer:"),
        .{ .origin = .{ .x = 0, .y = 0 }, .size = .{ .width = spec.width, .height = init_h } },
        style_mask,
        2, // NSBackingStoreBuffered
        false,
    ) orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(win, "release");
    macos.msgSendVoid1(win, "setReleasedWhenClosed:", false);

    const record = try allocator.create(SettingsRecord);
    errdefer allocator.destroy(record);
    record.* = .{
        .allocator = allocator,
        .window = win,
        .delegate = delegate,
        .owner_webview = window_context.currentWebView() orelse 0,
        .active_pane_index = active_idx,
        .spec = spec,
    };
    spec_owned = false;
    errdefer record.deinit();

    try insertRecord(record);

    macos.msgSendVoid1(win, "setDelegate:", delegate);
    if (record.spec.style == .preference) {
        if (macos.msgSendBool1Sel(win, "respondsToSelector:", macos.sel("setToolbarStyle:"))) {
            const set_style: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
                @ptrCast(&macos.objc.objc_msgSend);
            set_style(win, macos.sel("setToolbarStyle:"), 2); // NSWindowToolbarStylePreference
        }
        const NSToolbar = macos.getClass("NSToolbar");
        if (macos.msgSend1(macos.msgSend0(NSToolbar, "alloc"), "initWithIdentifier:", macos.createNSString(record.spec.name))) |tb| {
            record.toolbar = tb;
            macos.msgSendVoid1(tb, "setDelegate:", delegate);
            macos.msgSendVoid1Ulong(tb, "setDisplayMode:", 1); // NSToolbarDisplayModeIconAndLabel
            macos.msgSendVoid1(tb, "setAllowsUserCustomization:", false);
            macos.msgSendVoid1(tb, "setAutosavesConfiguration:", false);
            macos.msgSendVoid1(tb, "setShowsBaselineSeparator:", true);
            macos.msgSendVoid1(win, "setToolbar:", tb);
            macos.msgSendVoid1(tb, "setSelectedItemIdentifier:", macos.createNSString(record.spec.panes[active_idx].id));
        }
    }

    renderActivePane(record, false);
    macos.msgSendVoid0(win, "center");
    macos.msgSendVoid1(win, "makeKeyAndOrderFront:", @as(macos.objc.id, null));

    if (!settings_emitters_registered) {
        _ = capabilities.registerEmitter(.settings_change);
        _ = capabilities.registerEmitter(.settings_close);
        settings_emitters_registered = true;
    }

    return result_json;
}

/// Update `selectedPane` on an open native AppKit Settings window (#679).
pub fn update(allocator: std.mem.Allocator, json_data: []const u8) !bool {
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    const Payload = struct {
        name: ?[]const u8 = null,
        selectedPane: ?[]const u8 = null,
    };
    const parsed = std.json.parseFromSlice(Payload, allocator, json_data, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    }) catch return error.InvalidJSON;
    defer parsed.deinit();

    const name = parsed.value.name orelse "native-settings";
    const rec = findRecordByName(name) orelse return false;
    const macos = @import("macos.zig");
    if (parsed.value.selectedPane) |pane_id| {
        const idx = rec.spec.findPaneIndex(pane_id) orelse return error.InvalidParameter;
        rec.active_pane_index = idx;
        if (rec.toolbar) |tb| {
            macos.msgSendVoid1(tb, "setSelectedItemIdentifier:", macos.createNSString(pane_id));
        }
        renderActivePane(rec, true);
    }
    if (rec.window) |w| macos.msgSendVoid1(w, "makeKeyAndOrderFront:", @as(macos.objc.id, null));
    return true;
}

/// Close a native AppKit Settings window by `name`, or all open Settings windows when `name` is null.
pub fn close(name: ?[]const u8) bool {
    if (comptime builtin.os.tag != .macos) return false;
    const macos = @import("macos.zig");
    if (name) |target_name| {
        const rec = findRecordByName(target_name) orelse return false;
        if (rec.window) |w| macos.msgSendVoid0(w, "close");
        if (isLiveRecord(rec)) destroyRecord(rec, true);
        return true;
    }
    var closed_any = false;
    var i: usize = 0;
    while (i < max_settings_windows) : (i += 1) {
        const rec = settings_slots[i] orelse continue;
        closed_any = true;
        if (rec.window) |w| macos.msgSendVoid0(w, "close");
        if (isLiveRecord(rec)) destroyRecord(rec, true);
    }
    return closed_any;
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "parseSettingsPayload parses preference and sidebar panes, controls, and height math (#679)" {
    const json =
        \\{
        \\  "name": "app-prefs",
        \\  "title": "Settings",
        \\  "style": "preference",
        \\  "width": 560,
        \\  "selectedPane": "accounts",
        \\  "panes": [
        \\    {
        \\      "id": "general",
        \\      "title": "General",
        \\      "symbol": "gearshape",
        \\      "fields": [
        \\        {"key":"launchAtLogin","kind":"switch","label":"Launch at Login","value":true,"prefKey":"launchAtLogin"},
        \\        {"key":"checkInterval","kind":"popup","label":"Check for new messages","value":"5m","options":[{"value":"1m","label":"Every minute"},{"value":"5m","label":"Every 5 minutes"}]},
        \\        {"kind":"separator"},
        \\        {"key":"help","kind":"help"}
        \\      ]
        \\    },
        \\    {
        \\      "id": "accounts",
        \\      "title": "Accounts",
        \\      "symbol": "at",
        \\      "fields": [
        \\        {"key":"email","kind":"text","label":"Email Address","placeholder":"you@example.com","value":"me@craft.dev"},
        \\        {"key":"theme","kind":"segmented","label":"Theme","value":"dark","options":["Light","Dark","Auto"]},
        \\        {"key":"accent","kind":"color","label":"Accent","value":"#3366cc"}
        \\      ]
        \\    }
        \\  ]
        \\}
    ;
    var spec = try parseSettingsPayload(testing.allocator, json);
    defer spec.deinit(testing.allocator);

    try testing.expectEqualStrings("app-prefs", spec.name);
    try testing.expectEqual(SettingsStyle.preference, spec.style);
    try testing.expectEqual(@as(usize, 2), spec.panes.len);
    try testing.expectEqual(@as(?usize, 1), spec.findPaneIndex("accounts"));
    try testing.expectEqual(@as(usize, 4), spec.panes[0].fields.len);
    try testing.expectEqual(ControlKind.switch_toggle, spec.panes[0].fields[0].kind);
    try testing.expectEqual(@as(?bool, true), spec.panes[0].fields[0].value_bool);
    try testing.expectEqualStrings("launchAtLogin", spec.panes[0].fields[0].pref_key.?);
    try testing.expectEqual(@as(usize, 2), spec.panes[0].fields[1].options.len);
    try testing.expectEqual(ControlKind.help_button, spec.panes[0].fields[3].kind);
    try testing.expect(computePaneContentHeight(&spec.panes[0]) >= 140.0);

    try testing.expectError(error.InvalidParameter, parseSettingsPayload(testing.allocator, "{\"panes\":[]}"));
    try testing.expectError(error.InvalidParameter, parseSettingsPayload(testing.allocator, "{\"style\":\"bogus\",\"panes\":[{\"id\":\"g\"}]}"));
    try testing.expectError(error.InvalidParameter, parseSettingsPayload(testing.allocator, "{\"panes\":[{\"id\":\"g\",\"fields\":[{\"key\":\"x\",\"kind\":\"nope\"}]}]}"));
}

test "formatSettingsChangeEventJS, formatSettingsCloseEventJS, and formatOpenResultJSON (#679)" {
    const change_js = try formatSettingsChangeEventJS(testing.allocator, "app-prefs", "general", "launchAtLogin", "launchAtLogin", "true");
    defer testing.allocator.free(change_js);
    try testing.expectEqualStrings(
        "window.dispatchEvent(new CustomEvent('craft:settings:change',{detail:{window:\"app-prefs\",pane:\"general\",key:\"launchAtLogin\",prefKey:\"launchAtLogin\",value:true}}));",
        change_js,
    );

    const close_js = try formatSettingsCloseEventJS(testing.allocator, "app-prefs");
    defer testing.allocator.free(close_js);
    try testing.expectEqualStrings(
        "window.dispatchEvent(new CustomEvent('craft:settings:close',{detail:{window:\"app-prefs\"}}));",
        close_js,
    );

    const open_json = try formatOpenResultJSON(testing.allocator, "app-prefs", "accounts");
    defer testing.allocator.free(open_json);
    try testing.expectEqualStrings("{\"name\":\"app-prefs\",\"pane\":\"accounts\",\"opened\":true}", open_json);
}
