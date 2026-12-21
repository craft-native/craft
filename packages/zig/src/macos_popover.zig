//! Native macOS animated top-anchored window resize geometry and
//! view/rect-anchored `NSPopover` support for `craft-runtime` WebView windows (#677).
//!
//! Keeps frame geometry, coordinate conversion, payload parsing, and event JS
//! formatting pure and cross-platform so every invariant is unit-tested without
//! Apple frameworks, while wiring real Objective-C `NSPopover` + `NSPopoverDelegate`
//! on macOS.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const bridge_origin = @import("bridge_origin.zig");
const capabilities = @import("capabilities.zig");
const window_context = @import("window_context.zig");
const window_registry = @import("window_registry.zig");

/// Cross-platform rectangle matching AppKit's bottom-left coordinate system.
pub const Rect = struct {
    x: f64,
    y: f64,
    width: f64,
    height: f64,

    pub fn maxY(self: Rect) f64 {
        return self.y + self.height;
    }

    pub fn midX(self: Rect) f64 {
        return self.x + self.width / 2.0;
    }

    pub fn midY(self: Rect) f64 {
        return self.y + self.height / 2.0;
    }
};

/// Anchor edge/point preserved during `setSize` (#677).
pub const WindowAnchor = enum {
    top_left,
    top_center,
    center,
    bottom_left,

    pub fn parse(raw: []const u8) ?WindowAnchor {
        if (std.mem.eql(u8, raw, "top-left")) return .top_left;
        if (std.mem.eql(u8, raw, "top-center")) return .top_center;
        if (std.mem.eql(u8, raw, "center")) return .center;
        if (std.mem.eql(u8, raw, "bottom-left")) return .bottom_left;
        return null;
    }
};

/// Compute the target AppKit window frame (origin at bottom-left) for a resize
/// while pinning the requested anchor edge/point.
pub fn computeAnchoredFrame(current: Rect, width: f64, height: f64, anchor: WindowAnchor) Rect {
    const w = @max(1.0, width);
    const h = @max(1.0, height);
    return switch (anchor) {
        .top_left => .{
            .x = current.x,
            .y = current.y + (current.height - h),
            .width = w,
            .height = h,
        },
        .top_center => .{
            .x = current.x + (current.width - w) / 2.0,
            .y = current.y + (current.height - h),
            .width = w,
            .height = h,
        },
        .center => .{
            .x = current.x + (current.width - w) / 2.0,
            .y = current.y + (current.height - h) / 2.0,
            .width = w,
            .height = h,
        },
        .bottom_left => .{
            .x = current.x,
            .y = current.y,
            .width = w,
            .height = h,
        },
    };
}

/// Respect macOS "Reduce Motion" by forcing animations off when enabled.
pub fn effectiveAnimate(requested: bool, reduce_motion: bool) bool {
    return requested and !reduce_motion;
}

/// Mirrors `NSPopoverBehavior` (`NSInteger`).
pub const PopoverBehavior = enum(c_long) {
    application_defined = 0,
    transient = 1,
    semitransient = 2,

    pub fn parse(raw: []const u8) ?PopoverBehavior {
        if (std.mem.eql(u8, raw, "applicationDefined")) return .application_defined;
        if (std.mem.eql(u8, raw, "transient")) return .transient;
        if (std.mem.eql(u8, raw, "semitransient")) return .semitransient;
        return null;
    }
};

/// Preferred edge for `NSPopover.show(relativeTo:of:preferredEdge:)`.
pub const PopoverEdge = enum {
    min_x,
    max_x,
    min_y,
    max_y,
    top,
    bottom,
    left,
    right,

    pub fn parse(raw: []const u8) ?PopoverEdge {
        if (std.mem.eql(u8, raw, "minX")) return .min_x;
        if (std.mem.eql(u8, raw, "maxX")) return .max_x;
        if (std.mem.eql(u8, raw, "minY")) return .min_y;
        if (std.mem.eql(u8, raw, "maxY")) return .max_y;
        if (std.mem.eql(u8, raw, "top")) return .top;
        if (std.mem.eql(u8, raw, "bottom")) return .bottom;
        if (std.mem.eql(u8, raw, "left")) return .left;
        if (std.mem.eql(u8, raw, "right")) return .right;
        return null;
    }

    /// Maps to AppKit `NSRectEdge` (`MinX=0`, `MinY=1`, `MaxX=2`, `MaxY=3`),
    /// translating semantic `"top"` / `"bottom"` according to view flippedness.
    pub fn toNSRectEdge(self: PopoverEdge, is_flipped: bool) c_ulong {
        return switch (self) {
            .min_x, .left => 0,
            .min_y => 1,
            .max_x, .right => 2,
            .max_y => 3,
            .top => if (is_flipped) 1 else 3,
            .bottom => if (is_flipped) 3 else 1,
        };
    }
};

/// Convert a top-left CSS viewport rect into the positioning view's coordinate space.
pub fn viewportRectToViewRect(viewport_rect: Rect, view_height: f64, is_flipped: bool) Rect {
    const w = @max(1.0, viewport_rect.width);
    const h = @max(1.0, viewport_rect.height);
    if (is_flipped) {
        return .{ .x = viewport_rect.x, .y = viewport_rect.y, .width = w, .height = h };
    }
    return .{
        .x = viewport_rect.x,
        .y = view_height - viewport_rect.y - h,
        .width = w,
        .height = h,
    };
}

pub const PopoverConfig = struct {
    id: []u8,
    title: ?[]u8 = null,
    message: ?[]u8 = null,
    html: ?[]u8 = null,
    url: ?[]u8 = null,
    width: f64 = 300.0,
    height: f64 = 180.0,
    behavior: PopoverBehavior = .transient,
    preferred_edge: PopoverEdge = .bottom,
    animates: bool = true,
    rect: ?Rect = null,

    pub fn deinit(self: *PopoverConfig, allocator: std.mem.Allocator) void {
        allocator.free(self.id);
        if (self.title) |s| allocator.free(s);
        if (self.message) |s| allocator.free(s);
        if (self.html) |s| allocator.free(s);
        if (self.url) |s| allocator.free(s);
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

/// Parse a `showPopover` JSON payload cleanly before any AppKit object is allocated.
pub fn parsePopoverPayload(allocator: std.mem.Allocator, json_data: []const u8) !PopoverConfig {
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_data, .{}) catch
        return error.InvalidJSON;
    defer parsed.deinit();
    if (parsed.value != .object) return error.InvalidJSON;
    const obj = parsed.value.object;

    const id_raw = jsonStringField(obj, "id") orelse "default";
    if (containsNul(id_raw)) return error.InvalidParameter;
    const id = try allocator.dupe(u8, id_raw);
    errdefer allocator.free(id);

    const title = if (jsonStringField(obj, "title")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (title) |s| allocator.free(s);

    const message = if (jsonStringField(obj, "message") orelse jsonStringField(obj, "text")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (message) |s| allocator.free(s);

    const html = if (jsonStringField(obj, "html")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (html) |s| allocator.free(s);

    const url = if (jsonStringField(obj, "url")) |s| blk: {
        if (containsNul(s)) return error.InvalidParameter;
        const parsed_url = bridge_origin.parseURL(s) orelse return error.UrlSchemeNotAllowed;
        const is_http = (std.ascii.eqlIgnoreCase(parsed_url.scheme, "https") or
            std.ascii.eqlIgnoreCase(parsed_url.scheme, "http")) and parsed_url.host.len > 0;
        if (!is_http) return error.UrlSchemeNotAllowed;
        break :blk try allocator.dupe(u8, s);
    } else null;
    errdefer if (url) |s| allocator.free(s);

    const behavior: PopoverBehavior = if (jsonStringField(obj, "behavior")) |b|
        PopoverBehavior.parse(b) orelse return error.InvalidParameter
    else
        .transient;

    const preferred_edge: PopoverEdge = if (jsonStringField(obj, "preferredEdge")) |e|
        PopoverEdge.parse(e) orelse return error.InvalidParameter
    else
        .bottom;

    const width = @max(80.0, jsonFloatField(obj, "width") orelse 300.0);
    const height = @max(48.0, jsonFloatField(obj, "height") orelse 180.0);
    const animates = jsonBoolField(obj, "animates") orelse true;

    var rect: ?Rect = null;
    if (obj.get("rect")) |rect_val| {
        if (rect_val != .object) return error.InvalidParameter;
        const r = rect_val.object;
        rect = .{
            .x = jsonFloatField(r, "x") orelse 0.0,
            .y = jsonFloatField(r, "y") orelse 0.0,
            .width = @max(1.0, jsonFloatField(r, "width") orelse 1.0),
            .height = @max(1.0, jsonFloatField(r, "height") orelse 1.0),
        };
    }

    return .{
        .id = id,
        .title = title,
        .message = message,
        .html = html,
        .url = url,
        .width = width,
        .height = height,
        .behavior = behavior,
        .preferred_edge = preferred_edge,
        .animates = animates,
        .rect = rect,
    };
}

/// Format the JavaScript CustomEvent snippet delivered on `craft:popover:open` / `craft:popover:close`.
pub fn formatPopoverEventJS(
    allocator: std.mem.Allocator,
    event_name: []const u8,
    window_name: []const u8,
    popover_id: []const u8,
) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "window.dispatchEvent(new CustomEvent('");
    try out.appendSlice(allocator, event_name);
    try out.appendSlice(allocator, "',{detail:{window:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, window_name);
    try out.appendSlice(allocator, "\",id:\"");
    try bridge_error.appendJsonEscaped(allocator, &out, popover_id);
    try out.appendSlice(allocator, "\"}}));");
    return out.toOwnedSlice(allocator);
}

/// Format the JSON result returned to JS by `showPopover`.
pub fn formatShowResultJSON(allocator: std.mem.Allocator, popover_id: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"id\":\"");
    try bridge_error.appendJsonEscaped(allocator, &out, popover_id);
    try out.appendSlice(allocator, "\",\"shown\":true}");
    return out.toOwnedSlice(allocator);
}

// ============================================================================
// macOS Objective-C Runtime NSPopover Implementation
// ============================================================================

const PopoverRecord = struct {
    allocator: std.mem.Allocator,
    window: usize,
    popover: ?*anyopaque = null,
    delegate: ?*anyopaque = null,
    view_controller: ?*anyopaque = null,
    id: []u8,

    fn deinit(self: *PopoverRecord) void {
        self.allocator.free(self.id);
    }
};

const max_popovers = 32;
var popover_slots: [max_popovers]?*PopoverRecord = std.mem.zeroes([max_popovers]?*PopoverRecord);
var popover_delegate_class: ?*anyopaque = null;
var popover_emitters_registered: bool = false;

fn findRecordByDelegate(delegate_ptr: usize) ?*PopoverRecord {
    for (popover_slots) |slot| {
        const rec = slot orelse continue;
        if (rec.delegate) |d| {
            if (@intFromPtr(d) == delegate_ptr) return rec;
        }
    }
    return null;
}

fn findRecordByWindowAndId(window_handle: usize, id: []const u8) ?*PopoverRecord {
    for (popover_slots) |slot| {
        const rec = slot orelse continue;
        if (rec.window == window_handle and std.mem.eql(u8, rec.id, id)) return rec;
    }
    return null;
}

fn isLiveRecord(target: *const PopoverRecord) bool {
    for (popover_slots) |slot| {
        if (slot == target) return true;
    }
    return false;
}

fn insertRecord(record: *PopoverRecord) !void {
    for (&popover_slots) |*slot| {
        if (slot.* == null) {
            slot.* = record;
            return;
        }
    }
    return error.TooManyPopovers;
}

fn removeRecord(target: *PopoverRecord) bool {
    for (&popover_slots) |*slot| {
        if (slot.* == target) {
            slot.* = null;
            return true;
        }
    }
    return false;
}

fn deliverPopoverEvent(window_handle: usize, popover_id: []const u8, event_name: []const u8) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    const win_name = window_registry.nameOf(window_handle) orelse "main";
    const js = formatPopoverEventJS(std.heap.c_allocator, event_name, win_name, popover_id) catch return;
    defer std.heap.c_allocator.free(js);

    const win_obj: macos.objc.id = @ptrFromInt(window_handle);
    const own_wv = macos.webViewForWindow(win_obj);
    if (own_wv) |wv| {
        macos.tryEvalJSInWebView(wv, js) catch {};
    }
    if (window_registry.ownerWebViewOf(window_handle)) |owner_handle| {
        if (own_wv == null or @intFromPtr(own_wv.?) != owner_handle) {
            macos.tryEvalJSInWebView(@ptrFromInt(owner_handle), js) catch {};
        }
    }
}

fn destroyRecord(rec: *PopoverRecord, emit_close: bool) void {
    if (comptime builtin.os.tag != .macos) return;
    const macos = @import("macos.zig");
    _ = removeRecord(rec);
    const win_handle = rec.window;
    const alloc = rec.allocator;
    const id_copy = std.heap.c_allocator.dupe(u8, rec.id) catch null;
    defer if (id_copy) |s| std.heap.c_allocator.free(s);

    if (rec.popover) |p| {
        macos.msgSendVoid1(p, "setDelegate:", @as(macos.objc.id, null));
        macos.msgSendVoid0(p, "release");
    }
    if (rec.view_controller) |vc| {
        macos.msgSendVoid0(vc, "release");
    }
    if (rec.delegate) |d| {
        macos.msgSendVoid0(d, "release");
    }
    rec.deinit();
    alloc.destroy(rec);

    if (emit_close) {
        if (id_copy) |id_str| deliverPopoverEvent(win_handle, id_str, "craft:popover:close");
    }
}

fn objcPopoverDidShow(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    deliverPopoverEvent(rec.window, rec.id, "craft:popover:open");
}

fn objcPopoverDidClose(self: ?*anyopaque, _: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const rec = findRecordByDelegate(@intFromPtr(self)) orelse return;
    destroyRecord(rec, true);
}

fn ensureDelegateClass() ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    if (popover_delegate_class) |cls| return cls;
    const macos = @import("macos.zig");
    if (macos.objc.objc_getClass("CraftPopoverDelegate")) |existing| {
        popover_delegate_class = existing;
        return existing;
    }
    const cls = macos.objc.objc_allocateClassPair(macos.getClass("NSObject"), "CraftPopoverDelegate", 0) orelse return null;
    _ = macos.objc.class_addMethod(cls, macos.sel("popoverDidShow:"), @ptrCast(@constCast(&objcPopoverDidShow)), "v@:@");
    _ = macos.objc.class_addMethod(cls, macos.sel("popoverDidClose:"), @ptrCast(@constCast(&objcPopoverDidClose)), "v@:@");
    macos.objc.objc_registerClassPair(cls);
    popover_delegate_class = cls;
    return cls;
}

fn buildPopoverViewController(cfg: *const PopoverConfig) ?*anyopaque {
    if (comptime builtin.os.tag != .macos) return null;
    const macos = @import("macos.zig");
    const NSViewController = macos.getClass("NSViewController");
    const vc = macos.msgSend0(macos.msgSend0(NSViewController, "alloc"), "init") orelse return null;
    const frame = macos.NSRect{
        .origin = .{ .x = 0.0, .y = 0.0 },
        .size = .{ .width = cfg.width, .height = cfg.height },
    };

    if (cfg.html != null or cfg.url != null) {
        const WKWebViewConfiguration = macos.getClass("WKWebViewConfiguration");
        const wv_cfg = macos.msgSend0(macos.msgSend0(WKWebViewConfiguration, "alloc"), "init");
        if (wv_cfg != null) {
            defer macos.msgSendVoid0(wv_cfg, "release");
            const WKWebView = macos.getClass("WKWebView");
            const init_wv: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect, macos.objc.id) callconv(.c) macos.objc.id =
                @ptrCast(&macos.objc.objc_msgSend);
            const webview = init_wv(macos.msgSend0(WKWebView, "alloc"), macos.sel("initWithFrame:configuration:"), frame, wv_cfg);
            if (webview != null) {
                defer macos.msgSendVoid0(webview, "release");
                if (cfg.html) |html| {
                    _ = macos.msgSend2(webview, "loadHTMLString:baseURL:", macos.createNSString(html), @as(macos.objc.id, null));
                } else if (cfg.url) |url| {
                    const NSURL = macos.getClass("NSURL");
                    const ns_url = macos.msgSend1(NSURL, "URLWithString:", macos.createNSString(url));
                    if (ns_url != null) {
                        const NSURLRequest = macos.getClass("NSURLRequest");
                        const req = macos.msgSend1(NSURLRequest, "requestWithURL:", ns_url);
                        if (req != null) _ = macos.msgSend1(webview, "loadRequest:", req);
                    }
                }
                macos.msgSendVoid1(vc, "setView:", webview);
                return vc;
            }
        }
    }

    const NSView = macos.getClass("NSView");
    const init_view: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect) callconv(.c) macos.objc.id =
        @ptrCast(&macos.objc.objc_msgSend);
    const container = init_view(macos.msgSend0(NSView, "alloc"), macos.sel("initWithFrame:"), frame);
    if (container == null) {
        macos.msgSendVoid0(vc, "release");
        return null;
    }
    defer macos.msgSendVoid0(container, "release");

    const NSTextField = macos.getClass("NSTextField");
    const NSFont = macos.getClass("NSFont");
    const padding: f64 = 14.0;
    const inner_w = @max(40.0, cfg.width - padding * 2.0);
    var cursor_top = cfg.height - padding;

    if (cfg.title) |title| {
        const label = macos.msgSend1(NSTextField, "wrappingLabelWithString:", macos.createNSString(title));
        if (label != null) {
            const make_font: *const fn (macos.objc.Class, macos.objc.SEL, f64, f64) callconv(.c) macos.objc.id =
                @ptrCast(&macos.objc.objc_msgSend);
            const font = make_font(NSFont, macos.sel("systemFontOfSize:weight:"), 13.0, 0.23);
            if (font != null) macos.msgSendVoid1(label, "setFont:", font);
            cursor_top -= 22.0;
            macos.msgSendVoid1Rect(label, "setFrame:", .{
                .origin = .{ .x = padding, .y = @max(padding, cursor_top) },
                .size = .{ .width = inner_w, .height = 20.0 },
            });
            macos.msgSendVoid1(container, "addSubview:", label);
            cursor_top -= 6.0;
        }
    }
    if (cfg.message) |message| {
        const body = macos.msgSend1(NSTextField, "wrappingLabelWithString:", macos.createNSString(message));
        if (body != null) {
            const body_h = @max(20.0, cursor_top - padding);
            macos.msgSendVoid1Rect(body, "setFrame:", .{
                .origin = .{ .x = padding, .y = padding },
                .size = .{ .width = inner_w, .height = body_h },
            });
            macos.msgSendVoid1(container, "addSubview:", body);
        }
    }

    macos.msgSendVoid1(vc, "setView:", container);
    return vc;
}

/// Present a native `NSPopover` anchored to a rect in `window`'s content view (#677).
/// Returns owned JSON `{"id":"...","shown":true}`.
pub fn showForWindow(allocator: std.mem.Allocator, window: ?*anyopaque, json_data: []const u8) ![]u8 {
    if (comptime builtin.os.tag != .macos) return error.PlatformNotSupported;
    const win = window orelse return error.WindowHandleNotSet;
    var cfg = try parsePopoverPayload(allocator, json_data);
    defer cfg.deinit(allocator);

    const macos = @import("macos.zig");
    if (cfg.url) |u| {
        if (window_context.currentWebView()) |caller_wv_ptr| {
            if (caller_wv_ptr != 0) {
                const caller_wv: *anyopaque = @ptrFromInt(caller_wv_ptr);
                if (!macos.isTrustedOriginForWebView(caller_wv, u)) {
                    return error.PermissionDenied;
                }
            }
        }
    }

    const content_view = macos.msgSend0(win, "contentView") orelse return error.NativeCallFailed;
    const result_json = try formatShowResultJSON(allocator, cfg.id);
    errdefer allocator.free(result_json);

    // Replace any existing popover sharing the same window + id.
    _ = closeForWindow(win, cfg.id);

    const delegate_cls = ensureDelegateClass() orelse return error.NativeCallFailed;
    const delegate = macos.msgSend0(macos.msgSend0(delegate_cls, "alloc"), "init") orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(delegate, "release");

    const vc = buildPopoverViewController(&cfg) orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(vc, "release");

    const NSPopover = macos.getClass("NSPopover");
    const popover = macos.msgSend0(macos.msgSend0(NSPopover, "alloc"), "init") orelse return error.NativeCallFailed;
    errdefer macos.msgSendVoid0(popover, "release");

    const record = try allocator.create(PopoverRecord);
    errdefer allocator.destroy(record);
    const id_copy = try allocator.dupe(u8, cfg.id);
    record.* = .{
        .allocator = allocator,
        .window = @intFromPtr(win),
        .popover = popover,
        .delegate = delegate,
        .view_controller = vc,
        .id = id_copy,
    };
    errdefer record.deinit();

    try insertRecord(record);

    const set_behavior: *const fn (macos.objc.id, macos.objc.SEL, c_long) callconv(.c) void =
        @ptrCast(&macos.objc.objc_msgSend);
    set_behavior(popover, macos.sel("setBehavior:"), @intFromEnum(cfg.behavior));
    macos.msgSendVoid1(popover, "setAnimates:", effectiveAnimate(cfg.animates, macos.shouldReduceMotion()));
    macos.msgSendVoid1Size(popover, "setContentSize:", .{ .width = cfg.width, .height = cfg.height });
    macos.msgSendVoid1(popover, "setContentViewController:", vc);
    macos.msgSendVoid1(popover, "setDelegate:", delegate);

    const bounds = macos.msgSendRect(content_view, "bounds");
    const is_flipped = macos.msgSendBool(content_view, "isFlipped");
    const rel = if (cfg.rect) |r|
        viewportRectToViewRect(r, bounds.size.height, is_flipped)
    else
        Rect{
            .x = bounds.size.width / 2.0,
            .y = bounds.size.height / 2.0,
            .width = 1.0,
            .height = 1.0,
        };
    const ns_rel = macos.NSRect{
        .origin = .{ .x = rel.x, .y = rel.y },
        .size = .{ .width = rel.width, .height = rel.height },
    };
    const show_msg: *const fn (macos.objc.id, macos.objc.SEL, macos.NSRect, macos.objc.id, c_ulong) callconv(.c) void =
        @ptrCast(&macos.objc.objc_msgSend);
    show_msg(popover, macos.sel("showRelativeToRect:ofView:preferredEdge:"), ns_rel, content_view, cfg.preferred_edge.toNSRectEdge(is_flipped));

    if (!popover_emitters_registered) {
        _ = capabilities.registerEmitter(.popover_open);
        _ = capabilities.registerEmitter(.popover_close);
        popover_emitters_registered = true;
    }

    return result_json;
}

/// Close one popover by id, or all popovers anchored to `window` when `popover_id` is null.
pub fn closeForWindow(window: ?*anyopaque, popover_id: ?[]const u8) bool {
    if (comptime builtin.os.tag != .macos) return false;
    const win = window orelse return false;
    const win_handle = @intFromPtr(win);
    const macos = @import("macos.zig");

    if (popover_id) |id| {
        const rec = findRecordByWindowAndId(win_handle, id) orelse return false;
        const pop = rec.popover;
        if (pop != null) {
            macos.msgSendVoid1(pop, "performClose:", @as(macos.objc.id, null));
            if (isLiveRecord(rec)) {
                macos.msgSendVoid0(pop, "close");
            }
        }
        if (isLiveRecord(rec)) destroyRecord(rec, true);
        return true;
    }

    var closed_any = false;
    var i: usize = 0;
    while (i < max_popovers) : (i += 1) {
        const rec = popover_slots[i] orelse continue;
        if (rec.window != win_handle) continue;
        closed_any = true;
        const pop = rec.popover;
        if (pop != null) {
            macos.msgSendVoid1(pop, "performClose:", @as(macos.objc.id, null));
            if (isLiveRecord(rec)) {
                macos.msgSendVoid0(pop, "close");
            }
        }
        if (isLiveRecord(rec)) destroyRecord(rec, true);
    }
    return closed_any;
}

/// Close and release all popovers belonging to `window` during teardown.
pub fn forgetWindow(window: ?*anyopaque) void {
    if (comptime builtin.os.tag != .macos) return;
    const win = window orelse return;
    const win_handle = @intFromPtr(win);
    const macos = @import("macos.zig");

    var i: usize = 0;
    while (i < max_popovers) : (i += 1) {
        const rec = popover_slots[i] orelse continue;
        if (rec.window != win_handle) continue;
        if (rec.popover) |p| {
            macos.msgSendVoid1(p, "setDelegate:", @as(macos.objc.id, null));
            macos.msgSendVoid0(p, "close");
        }
        destroyRecord(rec, false);
    }
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "computeAnchoredFrame preserves top edge and honors Reduce Motion (#677)" {
    const initial = Rect{ .x = 200, .y = 300, .width = 520, .height = 400 }; // maxY = 700, midX = 460, midY = 500

    const taller_tl = computeAnchoredFrame(initial, 520, 560, .top_left);
    try testing.expectApproxEqAbs(initial.maxY(), taller_tl.maxY(), 0.001);
    try testing.expectApproxEqAbs(initial.x, taller_tl.x, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 140), taller_tl.y, 0.001);

    const shorter_tc = computeAnchoredFrame(initial, 600, 300, .top_center);
    try testing.expectApproxEqAbs(initial.maxY(), shorter_tc.maxY(), 0.001);
    try testing.expectApproxEqAbs(initial.midX(), shorter_tc.midX(), 0.001);

    const centered = computeAnchoredFrame(initial, 400, 300, .center);
    try testing.expectApproxEqAbs(initial.midX(), centered.midX(), 0.001);
    try testing.expectApproxEqAbs(initial.midY(), centered.midY(), 0.001);

    const bl = computeAnchoredFrame(initial, 600, 500, .bottom_left);
    try testing.expectApproxEqAbs(initial.x, bl.x, 0.001);
    try testing.expectApproxEqAbs(initial.y, bl.y, 0.001);

    try testing.expectEqual(@as(?WindowAnchor, .top_left), WindowAnchor.parse("top-left"));
    try testing.expectEqual(@as(?WindowAnchor, .top_center), WindowAnchor.parse("top-center"));
    try testing.expectEqual(@as(?WindowAnchor, .center), WindowAnchor.parse("center"));
    try testing.expectEqual(@as(?WindowAnchor, null), WindowAnchor.parse("bogus"));

    try testing.expect(effectiveAnimate(true, false));
    try testing.expect(!effectiveAnimate(true, true));
    try testing.expect(!effectiveAnimate(false, false));
}

test "popover edge mapping and viewport rect conversion handle flipped and unflipped views (#677)" {
    try testing.expectEqual(@as(c_ulong, 3), PopoverEdge.bottom.toNSRectEdge(true));
    try testing.expectEqual(@as(c_ulong, 1), PopoverEdge.bottom.toNSRectEdge(false));
    try testing.expectEqual(@as(c_ulong, 1), PopoverEdge.top.toNSRectEdge(true));
    try testing.expectEqual(@as(c_ulong, 3), PopoverEdge.top.toNSRectEdge(false));
    try testing.expectEqual(@as(c_ulong, 0), PopoverEdge.left.toNSRectEdge(false));
    try testing.expectEqual(@as(c_ulong, 2), PopoverEdge.right.toNSRectEdge(false));

    const css = Rect{ .x = 24, .y = 30, .width = 40, .height = 24 };
    const unflipped = viewportRectToViewRect(css, 400, false);
    try testing.expectApproxEqAbs(@as(f64, 24), unflipped.x, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 346), unflipped.y, 0.001);

    const flipped = viewportRectToViewRect(css, 400, true);
    try testing.expectApproxEqAbs(@as(f64, 24), flipped.x, 0.001);
    try testing.expectApproxEqAbs(@as(f64, 30), flipped.y, 0.001);
}

test "parsePopoverPayload validates options, behavior, edges, and URLs without leaking (#677)" {
    const json =
        \\{
        \\  "id": "accounts-help",
        \\  "title": "Accounts Help",
        \\  "message": "Configure IMAP and SMTP settings.",
        \\  "width": 280,
        \\  "height": 140,
        \\  "behavior": "semitransient",
        \\  "preferredEdge": "top",
        \\  "animates": false,
        \\  "rect": {"x": 460, "y": 320, "width": 24, "height": 24}
        \\}
    ;
    var cfg = try parsePopoverPayload(testing.allocator, json);
    defer cfg.deinit(testing.allocator);
    try testing.expectEqualStrings("accounts-help", cfg.id);
    try testing.expectEqualStrings("Accounts Help", cfg.title.?);
    try testing.expectEqualStrings("Configure IMAP and SMTP settings.", cfg.message.?);
    try testing.expectEqual(PopoverBehavior.semitransient, cfg.behavior);
    try testing.expectEqual(PopoverEdge.top, cfg.preferred_edge);
    try testing.expect(!cfg.animates);
    try testing.expectApproxEqAbs(@as(f64, 460), cfg.rect.?.x, 0.001);

    try testing.expectError(error.InvalidParameter, parsePopoverPayload(testing.allocator, "{\"behavior\":\"bogus\"}"));
    try testing.expectError(error.InvalidParameter, parsePopoverPayload(testing.allocator, "{\"preferredEdge\":\"diagonal\"}"));
    try testing.expectError(error.UrlSchemeNotAllowed, parsePopoverPayload(testing.allocator, "{\"url\":\"javascript:alert(1)\"}"));
}

test "formatPopoverEventJS and formatShowResultJSON escape strings safely (#677)" {
    const js = try formatPopoverEventJS(testing.allocator, "craft:popover:close", "settings", "help\"1");
    defer testing.allocator.free(js);
    try testing.expectEqualStrings(
        "window.dispatchEvent(new CustomEvent('craft:popover:close',{detail:{window:\"settings\",id:\"help\\\"1\"}}));",
        js,
    );

    const res = try formatShowResultJSON(testing.allocator, "help\\tip");
    defer testing.allocator.free(res);
    try testing.expectEqualStrings("{\"id\":\"help\\\\tip\",\"shown\":true}", res);
}
