const std = @import("std");
const builtin = @import("builtin");
const javascript = @import("javascript.zig");
const native_sidebar_bootstrap = @import("native_sidebar_bootstrap.zig");
const local_tls = @import("local_tls.zig");
const menu_roles = @import("menu_roles.zig");
const external_link = @import("external_link.zig");
const bridge_origin = @import("bridge_origin.zig");
const desktop_capabilities = @import("desktop_capabilities.zig");
const bridge_error = @import("bridge_error.zig");
const webview_recovery = @import("webview_recovery.zig");
const window_registry = @import("window_registry.zig");
const request_context = @import("request_context.zig");
const window_context = @import("window_context.zig");
const window_chrome = @import("window_chrome.zig");
const WindowVibrancy = @import("window_vibrancy.zig").WindowVibrancy;

// Objective-C runtime types and functions (manual declarations to avoid @cImport issues)
pub const objc = struct {
    pub const id = ?*anyopaque;
    pub const Class = ?*anyopaque;
    pub const SEL = ?*anyopaque;
    pub const IMP = ?*anyopaque;
    pub const BOOL = bool;
    pub const Method = ?*anyopaque;
    pub const Ivar = ?*anyopaque;
    pub const Protocol = ?*anyopaque;

    // Objective-C runtime functions
    pub extern "objc" fn objc_getClass(name: [*:0]const u8) Class;
    pub extern "objc" fn objc_allocateClassPair(superclass: Class, name: [*:0]const u8, extraBytes: usize) Class;
    pub extern "objc" fn objc_registerClassPair(cls: Class) void;
    pub extern "objc" fn sel_registerName(name: [*:0]const u8) SEL;
    pub extern "objc" fn class_addMethod(cls: Class, name: SEL, imp: IMP, types: [*:0]const u8) BOOL;
    pub extern "objc" fn class_replaceMethod(cls: Class, name: SEL, imp: IMP, types: [*:0]const u8) IMP;
    pub extern "objc" fn class_addIvar(cls: Class, name: [*:0]const u8, size: usize, alignment: u8, types: [*:0]const u8) BOOL;
    pub extern "objc" fn object_getIvar(obj: id, ivar: Ivar) id;
    pub extern "objc" fn object_setIvar(obj: id, ivar: Ivar, value: id) void;
    pub extern "objc" fn class_getInstanceVariable(cls: Class, name: [*:0]const u8) Ivar;
    pub extern "objc" fn objc_msgSend() void; // Actual signature varies, cast as needed
    pub extern "objc" fn objc_msgSend_stret() void;
    pub extern "objc" fn object_getClass(obj: id) Class;
    pub extern "objc" fn class_getSuperclass(cls: Class) Class;
    pub extern "objc" fn class_getName(cls: Class) [*:0]const u8;
    pub extern "objc" fn method_getImplementation(m: Method) IMP;
    pub extern "objc" fn class_getInstanceMethod(cls: Class, sel: SEL) Method;
    pub extern "objc" fn class_getClassMethod(cls: Class, sel: SEL) Method;
    pub extern "objc" fn class_getMethodImplementation(cls: Class, sel: SEL) IMP;
    pub extern "objc" fn objc_setAssociatedObject(object: id, key: *const anyopaque, value: id, policy: usize) void;
    pub extern "objc" fn objc_getAssociatedObject(object: id, key: *const anyopaque) id;

    // Association policy constants
    pub const OBJC_ASSOCIATION_ASSIGN: usize = 0;
    pub const OBJC_ASSOCIATION_RETAIN_NONATOMIC: usize = 1;
    pub const OBJC_ASSOCIATION_COPY_NONATOMIC: usize = 3;
    pub const OBJC_ASSOCIATION_RETAIN: usize = 0x301;
    pub const OBJC_ASSOCIATION_COPY: usize = 0x303;
};

/// `--tray-popover`, reachable from the CLI entry point, which is its own module.
pub const tray_popover = @import("tray_popover.zig");

pub const NSRect = extern struct {
    origin: NSPoint,
    size: NSSize,
};

pub const NSPoint = extern struct {
    x: f64,
    y: f64,
};

pub const NSSize = extern struct {
    width: f64,
    height: f64,
};

pub const NSRange = extern struct {
    location: c_ulong,
    length: c_ulong,
};

// Window style options
const startup_timing = @import("startup_timing.zig");

/// How far the native material behind a web-rendered UI reaches.
///
/// The two shapes are two different Mac windows, not two settings:
///
///   - `.sidebar` is Finder. Vibrancy under the leading strip, an opaque
///     surface under everything else, and a visible seam where one becomes
///     the other. The page draws a sidebar over the first and a content pane
///     over the second.
///   - `.window` is System Settings. One material behind the entire view and
///     nothing opaque anywhere, so the page's own cards are the only things
///     with edges and the desktop shows through everywhere between them.
pub const WebMaterialSpan = enum { none, sidebar, window };

/// Native material state owned by one window.
///
/// These references used to be process globals. Creating a Settings window
/// replaced the main window's references, so collapsing the main sidebar hid
/// Settings' material instead. Keep the fixed-size, allocation-free shape of
/// the surrounding window registries, but key every reference by NSWindow.
const WebMaterialSlot = struct {
    window: usize = 0,
    container: objc.id = null,
    span: WebMaterialSpan = .none,
    material_view: objc.id = null,
    uses_glass_content: bool = false,
    tint: objc.id = null,
    content_surface: objc.id = null,
    toggle_button: objc.id = null,
    sidebar_width: f64 = 286.0,
    material_opacity: f64 = 0.0,
};

var web_material_slots: [window_registry.capacity]WebMaterialSlot = @splat(.{});

fn webMaterialSlot(window: objc.id, create: bool) ?*WebMaterialSlot {
    const handle = @intFromPtr(window);
    if (handle == 0) return null;

    // Find before inserting. A window can sit after a gap left for eventual
    // teardown, and taking that gap first would give it two independent rows.
    for (&web_material_slots) |*slot| {
        if (slot.window == handle) return slot;
    }
    if (!create) return null;

    for (&web_material_slots) |*slot| {
        if (slot.window == 0) {
            slot.* = .{ .window = handle };
            return slot;
        }
    }
    return null;
}

/// Change the material a `--web-window-material` backdrop draws, for a window
/// that is not a sidebar window: a tray popover draws the popover material.
/// Does nothing to a window with no backdrop.
pub fn setWebMaterial(window: objc.id, material: c_long) void {
    const slot = webMaterialSlot(window, false) orelse return;
    const view = slot.material_view orelse return;
    if (msgSendBool1Sel(view, "respondsToSelector:", sel("setMaterial:"))) {
        _ = msgSend1(view, "setMaterial:", material);
    }
}

/// Round a `--web-window-material` backdrop's corners.
///
/// On `NSGlassEffectView` (macOS 26+), `setCornerRadius:` rounds the Liquid
/// Glass directly. On `NSVisualEffectView`, use `maskImage` with a stretchable
/// rounded rectangle, which is how AppKit asks for it: an NSVisualEffectView
/// manages its own layer and ignores a corner radius set on it, and masking an
/// ancestor instead stops it blending with what is behind the window, so it
/// falls back to an opaque fill.
pub fn setWebMaterialCornerRadius(window: objc.id, radius: f64) void {
    const slot = webMaterialSlot(window, false) orelse return;
    const view = slot.material_view orelse return;

    if (slot.uses_glass_content and msgSendBool1Sel(view, "respondsToSelector:", sel("setCornerRadius:"))) {
        msgSendVoid1(view, "setCornerRadius:", radius);
        return;
    }

    const side = radius * 2 + 1;
    const image = msgSend1(msgSend0(getClass("NSImage"), "alloc"), "initWithSize:", NSSize{ .width = side, .height = side });
    if (image == null) return;
    msgSendVoid0(image, "lockFocus");
    msgSendVoid0(msgSend0(getClass("NSColor"), "blackColor"), "set");
    const path = msgSend3(getClass("NSBezierPath"), "bezierPathWithRoundedRect:xRadius:yRadius:", NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = side, .height = side },
    }, radius, radius);
    if (path != null) msgSendVoid0(path, "fill");
    msgSendVoid0(image, "unlockFocus");

    // Stretch only the one-point middle, so the corners keep their radius at
    // any window size.
    const EdgeInsets = extern struct { top: f64, left: f64, bottom: f64, right: f64 };
    msgSendVoid1(image, "setCapInsets:", EdgeInsets{ .top = radius, .left = radius, .bottom = radius, .right = radius });
    msgSendVoid1(image, "setResizingMode:", @as(c_long, 1)); // NSImageResizingModeStretch
    _ = msgSend1(view, "setMaskImage:", image);
    msgSendVoid0(image, "release");
}

/// Clip the page independently of the vibrancy backdrop. An opaque page must
/// not paint square corners over a rounded native popover; masking the whole
/// material container would instead disable its behind-window blending.
pub fn setWebContentCornerRadius(window: objc.id, radius: f64) void {
    const webview = findWebView(msgSend0(window, "contentView")) orelse return;
    msgSendVoid1(webview, "setWantsLayer:", true);
    const layer = msgSend0(webview, "layer");
    if (layer == null) return;
    msgSendVoid1(layer, "setCornerRadius:", radius);
    msgSendVoid1(layer, "setMasksToBounds:", true);
}

fn forgetWebMaterial(window: objc.id) void {
    const handle = @intFromPtr(window);
    for (&web_material_slots) |*slot| {
        if (slot.window == handle) slot.* = .{};
    }
}

pub const WindowStyle = struct {
    frameless: bool = false,
    transparent: bool = false,
    /// Public layer clipping, independent of WebKit background transparency.
    corner_radius: f64 = 0,
    always_on_top: bool = false,
    ignores_mouse_events: bool = false,
    resizable: bool = true,
    closable: bool = true,
    miniaturizable: bool = true,
    fullscreen: bool = false,
    x: ?i32 = null, // Window x position (null = center)
    y: ?i32 = null, // Window y position (null = center)
    dark_mode: ?bool = null, // null = system default, true = dark, false = light
    enable_hot_reload: bool = false, // Enable hot reload support
    hide_dock_icon: bool = false, // Hide dock icon (menubar-only mode)
    titlebar_hidden: bool = false, // Hide titlebar (content extends into titlebar area)
    system_tray: bool = false, // Show in system tray (menubar)
    system_tray_title: ?[]const u8 = null, // Initial title for system tray
    dev_tools: bool = (builtin.mode == .debug), // Enable WebKit DevTools (inspector)
    native_sidebar: bool = false, // Enable native sidebar (injects sidebar UI script)
    web_sidebar_material: bool = false, // Draw a native sidebar material behind web-rendered sidebars
    /// Draw that same material behind the *whole* web view rather than a
    /// leading strip. See `WebMaterialSpan` for what the two shapes mean.
    web_window_material: bool = false,
    /// Native macOS window backdrop material (`glass` for Liquid Glass on
    /// macOS 26+ with HUD fallback, or an AppKit `NSVisualEffectMaterial`).
    vibrancy: ?WindowVibrancy = null,
    web_sidebar_width: u32 = 286,
    web_sidebar_material_opacity: f64 = 0.78,
    /// Whether the page's storage — `localStorage`, IndexedDB, cookies —
    /// survives a quit and is shared with the app's other windows.
    ///
    /// Off by default: the ephemeral store costs no disk I/O at startup, and a
    /// window that only renders needs nothing else. On for any app that keeps
    /// a preference.
    persistent_storage: bool = false,
    /// A persistent store of this webview's own, under this name (#589): it
    /// survives a quit like `persistent_storage`, but shares nothing with the
    /// default store or with any other name. Needs macOS 14
    /// (`dataStoreForIdentifier:`); `validateWebContentStyle` refuses it on
    /// older systems before anything is created. Overrides
    /// `persistent_storage`.
    data_store: ?[]const u8 = null,
    /// Website content in an isolated store without access to the Craft bridge.
    untrusted_content: bool = false,
    external_cookie_socket: ?[]const u8 = null,
    external_cookie_name: ?[]const u8 = null,
    /// Whether Craft draws its own row of controls beside the window buttons —
    /// the sidebar toggle and the two history arrows.
    ///
    /// On by default, because a web-sidebar window with a hidden titlebar has
    /// nothing else up there and no way to collapse its own sidebar. A page
    /// that draws that row itself — a Settings window, which puts its history
    /// in the content pane and has no collapsible sidebar — turns it off, or it
    /// ends up with two sets of arrows and one of them belongs to somebody
    /// else's navigation model.
    web_chrome_controls: bool = true,
    benchmark: bool = false, // Benchmark mode: skip bridge setup for fastest window creation
    /// Build the window and never put it on screen.
    ///
    /// Deliberately *not* folded into `benchmark`: that mode strips the user
    /// content controller, the injected craft script, the message handler and
    /// both webview globals, so nothing can talk to the page afterwards.
    /// Headless needs the full construction path and one less call at the end.
    headless: bool = false,
    /// Name under which AppKit remembers this window's frame across launches.
    /// Null leaves the window forgetting its geometry every time, which is
    /// what craft did until now.
    frame_autosave: ?[]const u8 = null,

    /// Whether anything native is drawn behind the web view.
    ///
    /// Every decision the window makes about transparency — a clear window
    /// background, a webview that stops at the window's edge rather than
    /// below the titlebar, the sidebar bootstrap script — follows from this
    /// and not from which of the two spans was asked for.
    pub fn hasWebMaterial(self: WindowStyle) bool {
        return self.web_sidebar_material or self.web_window_material or self.vibrancy != null;
    }

    /// The shape of that material.
    pub fn webMaterialSpan(self: WindowStyle) WebMaterialSpan {
        if (self.web_window_material or self.vibrancy != null) return .window;
        if (self.web_sidebar_material) return .sidebar;
        return .none;
    }

    /// Whether the titlebar strip has only the window's background behind it.
    ///
    /// A material window that keeps its titlebar has content that stops below
    /// that strip. AppKit paints the strip itself in light mode, but in dark
    /// mode it blends into the window's background, so a clear one shows the
    /// app behind. The materials sample behind the window and look the same
    /// over a solid background. Rounded corners do need the clear one.
    pub fn titlebarNeedsBackground(self: WindowStyle) bool {
        return self.hasWebMaterial() and !self.titlebar_hidden and !self.frameless and
            !self.transparent and self.corner_radius <= 0;
    }
};

// Helper functions for Objective-C runtime
pub fn getClass(name: [*:0]const u8) objc.Class {
    return objc.objc_getClass(name);
}

pub fn sel(name: [*:0]const u8) objc.SEL {
    return objc.sel_registerName(name);
}

// Simple message send wrappers
pub fn msgSend0(target: anytype, selector: [*:0]const u8) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

pub fn msgSend1(target: anytype, selector: [*:0]const u8, arg1: anytype) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1)) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1);
}

/// Message send returning NSInteger from a method with an NSInteger argument.
pub fn msgSendNSInteger1(target: anytype, selector: [*:0]const u8, arg1: c_long) c_long {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, c_long) callconv(.c) c_long, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1);
}

pub fn msgSend2(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype) objc.id {
    const Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg1);
    const Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg2);
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, Arg1Type, Arg2Type) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    const typed_arg1: Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) null else arg1;
    const typed_arg2: Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) null else arg2;
    return msg(target, sel(selector), typed_arg1, typed_arg2);
}

pub fn msgSend4(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype, arg3: anytype, arg4: anytype) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1), @TypeOf(arg2), @TypeOf(arg3), @TypeOf(arg4)) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1, arg2, arg3, arg4);
}

fn makeWindowTranslucent(window: objc.id) void {
    if (window == null) return;

    const clearColor = msgSend0(getClass("NSColor"), "clearColor");
    _ = msgSend1(window, "setOpaque:", @as(c_int, 0));
    _ = msgSend1(window, "setBackgroundColor:", clearColor);
}

fn makeViewLayerTransparent(view: objc.id) void {
    if (view == null) return;

    _ = msgSend1(view, "setWantsLayer:", @as(c_int, 1));
    const layer = msgSend0(view, "layer");
    if (layer != null) {
        const clearColor = msgSend0(getClass("NSColor"), "clearColor");
        const clearCGColor = msgSend0(clearColor, "CGColor");
        if (clearCGColor != null) {
            _ = msgSend1(layer, "setBackgroundColor:", clearCGColor);
        }
    }
}

extern "c" fn craft_webview_supports_transparency() c_int;
extern "c" fn craft_webview_make_transparent(view: objc.id) c_int;

pub fn supportsTransparentWebContent() bool {
    return craft_webview_supports_transparency() != 0;
}

fn validateWebContentStyle(style: WindowStyle) !void {
    if ((style.transparent or style.hasWebMaterial()) and !supportsTransparentWebContent())
        return error.UnsupportedWebViewTransparency;
    // Falling back to the shared store would put a session's cookies where
    // every other window can read them, which is what a name is for avoiding.
    if (style.data_store) |name| {
        if (!namedDataStoresAvailable()) return error.UnsupportedNamedDataStore;
        if (dataStoreRemovalPending(dataStoreIdentifier(name))) return error.NamedDataStoreBusy;
    }
}

/// Whether this macOS can give a webview a persistent store of its own
/// (`+[WKWebsiteDataStore dataStoreForIdentifier:]`, macOS 14).
pub fn namedDataStoresAvailable() bool {
    const WKWebsiteDataStore = getClass("WKWebsiteDataStore");
    if (WKWebsiteDataStore == null) return false;
    return msgSendBool1Sel(WKWebsiteDataStore, "respondsToSelector:", sel("dataStoreForIdentifier:"));
}

/// The identifier a named store lives under: the same name gives the same
/// store on every launch, and different names never share one. A version-8
/// (name-derived) UUID from SHA-256 of a fixed prefix and the name.
pub fn dataStoreIdentifier(name: []const u8) [16]u8 {
    var hash = std.crypto.hash.sha2.Sha256.init(.{});
    hash.update("dev.craft.webview-data-store\x00");
    hash.update(name);
    var digest: [32]u8 = undefined;
    hash.final(&digest);
    var bytes: [16]u8 = digest[0..16].*;
    bytes[6] = (bytes[6] & 0x0f) | 0x80;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    return bytes;
}

fn dataStoreUUID(identifier: [16]u8) objc.id {
    return msgSend1(msgSend0(getClass("NSUUID"), "alloc"), "initWithUUIDBytes:", @as([*]const u8, &identifier));
}

fn setNamedDataStore(configuration: objc.id, name: []const u8) void {
    // WebKit returns an autoreleased store. Complete that temporary ownership
    // here so only the configuration and its view continue to hold it.
    const pool = msgSend0(msgSend0(getClass("NSAutoreleasePool"), "alloc"), "init");
    defer msgSendVoid0(pool, "drain");
    const uuid = dataStoreUUID(dataStoreIdentifier(name));
    defer msgSendVoid0(uuid, "release");
    const store = msgSend1(getClass("WKWebsiteDataStore"), "dataStoreForIdentifier:", uuid);
    msgSendVoid1(configuration, "setWebsiteDataStore:", store);
}

// WebKit performs both the request and its completion on the main run loop.
// Hold the identifier from request through completion so a second window
// cannot recreate the store while WebKit is removing its files.
const DataStoreRemoval = struct {
    identifier: [16]u8,
    reply_webview: objc.id,
    request_id: ?u64,
};

var removing_data_stores: [window_registry.capacity]?DataStoreRemoval = @splat(null);

fn dataStoreRemovalPending(identifier: [16]u8) bool {
    for (removing_data_stores) |slot| {
        const pending = slot orelse continue;
        if (std.mem.eql(u8, &identifier, &pending.identifier)) return true;
    }
    return false;
}

extern "c" fn craft_webview_remove_data_store(
    identifier: *const [16]u8,
    context: *anyopaque,
    completion: *const fn (*anyopaque, objc.id) callconv(.c) void,
) void;

fn dataStoreRemovalFinished(context: *anyopaque, error_object: objc.id) callconv(.c) void {
    const slot: *?DataStoreRemoval = @ptrCast(@alignCast(context));
    const removal = slot.* orelse return;
    slot.* = null;
    defer msgSendVoid0(removal.reply_webview, "release");
    window_context.push(0, @intFromPtr(removal.reply_webview));
    defer window_context.pop();
    request_context.push(removal.request_id);
    defer request_context.pop();

    if (error_object != null) {
        const description = msgSend0(msgSend0(error_object, "localizedDescription"), "UTF8String");
        if (description) |c_string| {
            const message = std.mem.span(@as([*:0]const u8, @ptrCast(c_string)));
            std.log.warn("WebKit could not remove the named data store: {s}", .{message});
        }
        bridge_error.sendErrorToJS(std.heap.c_allocator, "removeDataStore", bridge_error.BridgeError.NativeCallFailed);
        return;
    }
    bridge_error.sendResultToJS(std.heap.c_allocator, "removeDataStore", "null");
}

/// Refuse live or retained views rather than destroy a page that may be
/// the caller itself. WebKit's own error still applies if it holds the store.
pub fn removeNamedDataStore(name: []const u8, reply_webview: objc.id) bridge_error.BridgeError!void {
    const store_class = getClass("WKWebsiteDataStore");
    const selector = "removeDataStoreForIdentifier:completionHandler:";
    if (store_class == null or !msgSendBool1Sel(store_class, "respondsToSelector:", sel(selector)))
        return bridge_error.BridgeError.PlatformNotSupported;
    const identifier = dataStoreIdentifier(name);
    if (dataStoreRemovalPending(identifier) or window_registry.usesDataStore(identifier))
        return bridge_error.BridgeError.Busy;
    const slot = for (&removing_data_stores) |*pending| {
        if (pending.* == null) break pending;
    } else return bridge_error.BridgeError.Busy;
    slot.* = .{
        .identifier = identifier,
        .reply_webview = msgSend0(reply_webview, "retain"),
        .request_id = request_context.current(),
    };
    craft_webview_remove_data_store(&identifier, @ptrCast(slot), dataStoreRemovalFinished);
}

test "a named data store's identifier is stable, distinct per name, and a version-8 UUID" {
    const a = dataStoreIdentifier("x-session");
    try std.testing.expectEqualSlices(u8, &a, &dataStoreIdentifier("x-session"));
    try std.testing.expect(!std.mem.eql(u8, &a, &dataStoreIdentifier("x-session-2")));
    try std.testing.expectEqual(@as(u8, 0x80), a[6] & 0xf0);
    try std.testing.expectEqual(@as(u8, 0x80), a[8] & 0xc0);
}

fn makeWebViewTransparent(webview: objc.id) !void {
    if (webview == null) return;
    if (craft_webview_make_transparent(webview) == 0) return error.UnsupportedWebViewTransparency;
    msgSendVoid1(webview, "setUnderPageBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));
    makeViewLayerTransparent(webview);
}

fn createAppearance(name: []const u8) objc.id {
    const NSAppearance = getClass("NSAppearance");
    if (NSAppearance == null) return null;

    return msgSend1(NSAppearance, "appearanceNamed:", createNSString(name));
}

fn setViewAppearance(view: objc.id, name: []const u8) void {
    if (view == null) return;
    const appearance = createAppearance(name);
    if (appearance != null) {
        _ = msgSend1(view, "setAppearance:", appearance);
    }
}

fn createWindowGlassEffectView(frame: NSRect, corner_radius: f64) objc.id {
    const NSGlassEffectView = getClass("NSGlassEffectView");
    if (NSGlassEffectView == null) return null;

    const alloc = msgSend0(NSGlassEffectView, "alloc");
    const view = msgSend1Rect(alloc, "initWithFrame:", frame);
    if (view == null) return null;

    msgSendVoid1(view, "setAutoresizingMask:", @as(c_ulong, 2 | 16));
    if (msgSendBool1Sel(view, "respondsToSelector:", sel("setStyle:"))) {
        _ = msgSend1(view, "setStyle:", @as(c_long, 0)); // NSGlassEffectViewStyleRegular
    }
    if (corner_radius > 0 and msgSendBool1Sel(view, "respondsToSelector:", sel("setCornerRadius:"))) {
        msgSendVoid1(view, "setCornerRadius:", corner_radius);
    }

    return view;
}

fn createSidebarVisualEffectView(frame: NSRect, corner_radius: f64) objc.id {
    const NSVisualEffectView = getClass("NSVisualEffectView");
    if (NSVisualEffectView == null) return null;

    const effect_alloc = msgSend0(NSVisualEffectView, "alloc");
    const effect = msgSend1Rect(effect_alloc, "initWithFrame:", frame);
    if (effect == null) return null;

    _ = msgSend1(effect, "setMaterial:", @as(c_long, 7)); // NSVisualEffectMaterialSidebar
    _ = msgSend1(effect, "setBlendingMode:", @as(c_long, 0)); // NSVisualEffectBlendingModeBehindWindow
    _ = msgSend1(effect, "setState:", @as(c_long, 1)); // NSVisualEffectStateActive
    msgSendVoid1(effect, "setAutoresizingMask:", @as(c_ulong, 2 | 16));

    _ = msgSend1(effect, "setWantsLayer:", @as(c_int, 1));
    const layer = msgSend0(effect, "layer");
    if (layer != null) {
        _ = msgSend1(layer, "setCornerRadius:", corner_radius);
        _ = msgSend1(layer, "setMasksToBounds:", @as(c_int, 1));
    }

    return effect;
}

fn createColor(red: f64, green: f64, blue: f64, alpha: f64) objc.id {
    const NSColor = getClass("NSColor");
    if (NSColor == null) return null;

    return msgSend4Double(NSColor, "colorWithCalibratedRed:green:blue:alpha:", red, green, blue, alpha);
}

fn createTintedView(frame: NSRect, color: objc.id) objc.id {
    if (color == null) return null;

    const NSView = getClass("NSView");
    const view_alloc = msgSend0(NSView, "alloc");
    const view = msgSend1Rect(view_alloc, "initWithFrame:", frame);
    if (view == null) return null;

    msgSendVoid1(view, "setAutoresizingMask:", @as(c_ulong, 2 | 16));
    _ = msgSend1(view, "setWantsLayer:", @as(c_int, 1));

    const layer = msgSend0(view, "layer");
    if (layer != null) {
        const cgColor = msgSend0(color, "CGColor");
        if (cgColor != null) {
            _ = msgSend1(layer, "setBackgroundColor:", cgColor);
        }
    }

    return view;
}

fn setTintedViewColor(view: objc.id, color: objc.id) void {
    if (view == null or color == null) return;
    const layer = msgSend0(view, "layer");
    if (layer == null) return;
    const cgColor = msgSend0(color, "CGColor");
    if (cgColor != null) {
        _ = msgSend1(layer, "setBackgroundColor:", cgColor);
    }
}

fn sidebarMaterialTintColor(opacity: f64, scheme: SidebarMaterialScheme) objc.id {
    const clampedOpacity = if (opacity < 0.0) 0.0 else if (opacity > 1.0) 1.0 else opacity;
    return switch (scheme) {
        .light => createColor(246.0 / 255.0, 246.0 / 255.0, 244.0 / 255.0, clampedOpacity),
        .dark => createColor(24.0 / 255.0, 24.0 / 255.0, 23.0 / 255.0, clampedOpacity),
        .system => blk: {
            const backgroundColor = msgSend0(getClass("NSColor"), "windowBackgroundColor");
            break :blk msgSend1Double(backgroundColor, "colorWithAlphaComponent:", clampedOpacity);
        },
    };
}

fn createSidebarMaterialTint(frame: NSRect, opacity: f64, scheme: SidebarMaterialScheme) objc.id {
    return createTintedView(frame, sidebarMaterialTintColor(opacity, scheme));
}

fn webContentSurfaceColor(scheme: SidebarMaterialScheme) objc.id {
    return switch (scheme) {
        .light => createColor(1.0, 1.0, 1.0, 1.0),
        .dark => createColor(28.0 / 255.0, 28.0 / 255.0, 30.0 / 255.0, 1.0),
        .system => msgSend0(getClass("NSColor"), "windowBackgroundColor"),
    };
}

fn updateWebMaterialAppearance(window: objc.id, scheme: SidebarMaterialScheme) void {
    const slot = webMaterialSlot(window, false) orelse return;
    if (slot.span != .sidebar) return;

    if (slot.material_view != null) {
        switch (scheme) {
            .light => setViewAppearance(slot.material_view, "NSAppearanceNameVibrantLight"),
            .dark => setViewAppearance(slot.material_view, "NSAppearanceNameVibrantDark"),
            .system => _ = msgSend1(slot.material_view, "setAppearance:", @as(objc.id, null)),
        }
    }
    if (slot.tint != null) {
        setTintedViewColor(slot.tint, sidebarMaterialTintColor(slot.material_opacity, scheme));
    }
    if (slot.content_surface != null) {
        setTintedViewColor(slot.content_surface, webContentSurfaceColor(scheme));
    }
}

fn createWebContentSurface(frame: NSRect, sidebar_width: u32) objc.id {
    const sidebarWidth = @as(f64, @floatFromInt(sidebar_width));
    if (frame.size.width <= sidebarWidth) return null;

    const contentFrame = NSRect{
        .origin = .{ .x = sidebarWidth, .y = 0 },
        .size = .{ .width = frame.size.width - sidebarWidth, .height = frame.size.height },
    };
    const surface = createTintedView(contentFrame, webContentSurfaceColor(.system));
    if (surface != null) {
        msgSendVoid1(surface, "setAutoresizingMask:", @as(c_ulong, 2 | 16));
    }
    return surface;
}

/// The native surface a web-rendered UI sits on.
///
/// One construction, two shapes — see `WebMaterialSpan`. What differs is the
/// material's frame, whether the rest of the view is painted opaque, and
/// whether the material carries a tint:
///
///   - `.sidebar` covers a strip, paints the remainder with an appearance-aware
///     surface, and washes the strip with an appearance-aware tint. Both the
///     material view and the tint follow the window's appearance (light, dark,
///     or system) whenever `setAppearance` or `clearAppearance` runs.
///   - `.window` covers everything and paints nothing. It carries no tint, so
///     the page paints both surfaces with its own translucent tokens while the
///     material inherits the window's appearance.
fn createWebMaterialBackdrop(window: objc.id, frame: NSRect, span: WebMaterialSpan, sidebar_width: u32, material_opacity: f64, vibrancy: ?WindowVibrancy, corner_radius: f64) objc.id {
    const NSView = getClass("NSView");
    const container_alloc = msgSend0(NSView, "alloc");
    const container = msgSend1Rect(container_alloc, "initWithFrame:", frame);
    if (container == null) return null;

    msgSendVoid1(container, "setAutoresizingMask:", @as(c_ulong, 2 | 16));
    makeViewLayerTransparent(container);
    const slot = webMaterialSlot(window, true);
    if (slot) |state| {
        // A retained window can be configured again. Clear every child first
        // so a missing optional view cannot leave an older one addressable.
        state.* = .{
            .window = @intFromPtr(window),
            .container = container,
            .span = span,
            .sidebar_width = @as(f64, @floatFromInt(sidebar_width)),
            .material_opacity = material_opacity,
        };
    }

    const full_window = span == .window;

    const materialFrame = if (full_window) NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = frame.size,
    } else NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = @as(f64, @floatFromInt(sidebar_width)), .height = frame.size.height },
    };

    // NSViewWidthSizable (2) only when the material spans the window; a strip
    // keeps its width and grows in height alone.
    const materialResize: c_ulong = if (full_window) 2 | 16 else 16;

    if (!full_window) {
        const contentSurface = createWebContentSurface(frame, sidebar_width);
        if (contentSurface != null) {
            if (slot) |state| state.content_surface = contentSurface;
            _ = msgSend1(container, "addSubview:", contentSurface);
        }
    }

    var uses_glass = false;
    const material = if (full_window and vibrancy == .glass) blk: {
        if (createWindowGlassEffectView(materialFrame, corner_radius)) |glass| {
            uses_glass = true;
            break :blk glass;
        }
        const fallback = createSidebarVisualEffectView(materialFrame, 0.0);
        if (fallback != null) _ = msgSend1(fallback, "setMaterial:", WindowVibrancy.glass.appKitMaterial());
        break :blk fallback;
    } else blk: {
        const effect = createSidebarVisualEffectView(materialFrame, 0.0);
        if (effect != null and full_window) {
            if (vibrancy) |chosen| _ = msgSend1(effect, "setMaterial:", chosen.appKitMaterial());
        }
        break :blk effect;
    };

    if (material != null) {
        msgSendVoid1(material, "setAutoresizingMask:", materialResize);
        if (slot) |state| {
            state.material_view = material;
            state.uses_glass_content = uses_glass;
        }
        _ = msgSend1(container, "addSubview:", material);
    }

    if (!full_window) {
        const overlay = createSidebarMaterialTint(materialFrame, material_opacity, .system);
        if (overlay != null) {
            if (slot) |state| state.tint = overlay;
            _ = msgSend1(container, "addSubview:", overlay);
        }
    }

    return container;
}

/// Collapse or restore the strip the sidebar material covers.
///
/// Only meaningful for a `.sidebar` backdrop. A `.window` one has no strip to
/// take away — hiding its material would strip the vibrancy from the whole
/// window — so the toggle moves the button and stops there, leaving the page
/// to collapse whatever it draws.
pub fn setWebSidebarCollapsed(window: objc.id, collapsed: bool) void {
    const slot = webMaterialSlot(window, false) orelse return;
    if (slot.container == null) return;
    if (slot.span != .sidebar) {
        updateWebSidebarToggleButton(window, collapsed);
        return;
    }

    updateWebSidebarToggleButton(window, collapsed);

    const hidden = @as(c_int, if (collapsed) 1 else 0);
    if (slot.material_view != null) {
        _ = msgSend1(slot.material_view, "setHidden:", hidden);
    }
    if (slot.tint != null) {
        _ = msgSend1(slot.tint, "setHidden:", hidden);
    }

    if (slot.content_surface != null) {
        const bounds = msgSendRect(slot.container, "bounds");
        const sidebarWidth = if (collapsed) 0.0 else slot.sidebar_width;
        msgSendVoid1Rect(slot.content_surface, "setFrame:", .{
            .origin = .{ .x = sidebarWidth, .y = 0 },
            .size = .{ .width = bounds.size.width - sidebarWidth, .height = bounds.size.height },
        });
    }
}

pub fn msgSendVoid0(target: anytype, selector: [*:0]const u8) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector));
}

pub fn msgSendVoid1(target: anytype, selector: [*:0]const u8, arg1: anytype) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1)) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), arg1);
}

fn msgSendVoid2(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1), @TypeOf(arg2)) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), arg1, arg2);
}

pub fn msgSend3(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype, arg3: anytype) objc.id {
    const Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg1);
    const Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg2);
    const Arg3Type = if (@TypeOf(arg3) == @TypeOf(null)) ?*anyopaque else @TypeOf(arg3);
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, Arg1Type, Arg2Type, Arg3Type) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    const typed_arg1: Arg1Type = if (@TypeOf(arg1) == @TypeOf(null)) null else arg1;
    const typed_arg2: Arg2Type = if (@TypeOf(arg2) == @TypeOf(null)) null else arg2;
    const typed_arg3: Arg3Type = if (@TypeOf(arg3) == @TypeOf(null)) null else arg3;
    return msg(target, sel(selector), typed_arg1, typed_arg2, typed_arg3);
}

/// Message send with 2 args + NSRange (for addAttribute:value:range:)
pub fn msgSend3Range(target: anytype, selector: [*:0]const u8, arg1: anytype, arg2: anytype, range: NSRange) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, @TypeOf(arg1), @TypeOf(arg2), NSRange) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), arg1, arg2, range);
}

/// Message send that returns NSRect (for methods like -frame)
pub fn msgSendRect(target: anytype, selector: [*:0]const u8) NSRect {
    const sym = if (comptime builtin.cpu.arch == .x86_64) &objc.objc_msgSend_stret else &objc.objc_msgSend;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) NSRect, @ptrCast(sym));
    return msg(target, sel(selector));
}

/// Message send that takes NSRect and returns NSRect (for methods like -contentRectForFrameRect:)
pub fn msgSendRect1Rect(target: anytype, selector: [*:0]const u8, rect: NSRect) NSRect {
    const sym = if (comptime builtin.cpu.arch == .x86_64) &objc.objc_msgSend_stret else &objc.objc_msgSend;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSRect) callconv(.c) NSRect, @ptrCast(sym));
    return msg(target, sel(selector), rect);
}

/// Message send that takes an NSRect and a view and returns NSRect — the
/// `-[NSView convertRect:toView:]` family, where a nil view means the window's
/// own base coordinates.
pub fn msgSendRect1RectId(target: anytype, selector: [*:0]const u8, rect: NSRect, view: objc.id) NSRect {
    const sym = if (comptime builtin.cpu.arch == .x86_64) &objc.objc_msgSend_stret else &objc.objc_msgSend;
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSRect, objc.id) callconv(.c) NSRect, @ptrCast(sym));
    return msg(target, sel(selector), rect, view);
}

/// Message send returning BOOL whose one argument is an object, e.g.
/// `-[NSObject isKindOfClass:]`. Distinct from the `objc.id`-returning form
/// because a BOOL is one byte and reading it as a pointer is only accidentally
/// right.
pub fn msgSendBool1Id(target: anytype, selector: [*:0]const u8, arg: objc.id) bool {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, objc.id) callconv(.c) bool, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg);
}

/// Message send that returns CGFloat (f64)
pub fn msgSendFloat(target: anytype, selector: [*:0]const u8) f64 {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) f64, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send that returns bool
/// `-[NSObject respondsToSelector:]` and friends: a BOOL-returning message
/// whose one argument is itself a selector.
pub fn msgSendBool1Sel(target: anytype, selector: [*:0]const u8, arg: objc.SEL) bool {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, objc.SEL) callconv(.c) bool, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg);
}

pub fn msgSendBool(target: anytype, selector: [*:0]const u8) bool {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) bool, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send that returns NSInteger (c_long)
fn msgSendNSInteger(target: anytype, selector: [*:0]const u8) c_long {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) c_long, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send returning unsigned long (for methods like sectionIndex, itemIndex)
fn msgSendULong(target: anytype, selector: [*:0]const u8) c_ulong {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) c_ulong, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send with one bool argument
pub fn msgSend1Bool(target: anytype, selector: [*:0]const u8, arg1: bool) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, bool) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1);
}

/// Message send with one f64 argument
pub fn msgSend1Double(target: anytype, selector: [*:0]const u8, arg1: f64) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, f64) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1);
}

fn msgSend4Double(target: anytype, selector: [*:0]const u8, arg1: f64, arg2: f64, arg3: f64, arg4: f64) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, f64, f64, f64, f64) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), arg1, arg2, arg3, arg4);
}

/// Message send that returns f64 with no arguments
pub fn msgSend0Double(target: anytype, selector: [*:0]const u8) f64 {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) f64, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send returning NSUInteger, e.g. `type` or `modifierFlags` on NSEvent
pub fn msgSend0Ulong(target: anytype, selector: [*:0]const u8) c_ulong {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) c_ulong, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

/// Message send with one NSUInteger argument (void return), e.g. `sendActionOn:`
pub fn msgSendVoid1Ulong(target: anytype, selector: [*:0]const u8, arg1: c_ulong) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, c_ulong) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), arg1);
}

/// Message send with one NSSize argument (void return), e.g. `setSize:`
pub fn msgSendVoid1Size(target: anytype, selector: [*:0]const u8, size: NSSize) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSSize) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), size);
}

/// Message send for `configurationWithPointSize:weight:scale:` — two doubles and
/// an integer, which arm64 passes in different register banks, so the signature
/// has to be spelled out rather than reusing a generic wrapper.
pub fn msgSendSymbolConfiguration(target: anytype, selector: [*:0]const u8, point_size: f64, weight: f64, scale: c_long) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, f64, f64, c_long) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), point_size, weight, scale);
}

/// Message send with one NSRect argument (void return)
pub fn msgSendVoid1Rect(target: anytype, selector: [*:0]const u8, rect: NSRect) void {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSRect) callconv(.c) void, @ptrCast(&objc.objc_msgSend));
    msg(target, sel(selector), rect);
}

/// Message send with NSRect + 2 f64 arguments (for bezierPathWithRoundedRect:xRadius:yRadius:)
fn msgSendRect2Double(target: anytype, selector: [*:0]const u8, rect: NSRect, arg1: f64, arg2: f64) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSRect, f64, f64) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), rect, arg1, arg2);
}

/// Parse hex color string (e.g. "#ef4444" or "ef4444") and create NSColor
pub fn createColorFromHex(hex_str: []const u8) ?objc.id {
    // Skip leading # if present
    const hex = if (hex_str.len > 0 and hex_str[0] == '#') hex_str[1..] else hex_str;

    // Must be 6 characters (RRGGBB)
    if (hex.len != 6) return null;

    // Parse hex components
    const r = std.fmt.parseInt(u8, hex[0..2], 16) catch return null;
    const g = std.fmt.parseInt(u8, hex[2..4], 16) catch return null;
    const b = std.fmt.parseInt(u8, hex[4..6], 16) catch return null;

    // Convert to 0.0-1.0 range
    const rf: f64 = @as(f64, @floatFromInt(r)) / 255.0;
    const gf: f64 = @as(f64, @floatFromInt(g)) / 255.0;
    const bf: f64 = @as(f64, @floatFromInt(b)) / 255.0;

    // Create NSColor using colorWithRed:green:blue:alpha:
    const NSColor = getClass("NSColor");
    const color = msgSend4(NSColor, "colorWithRed:green:blue:alpha:", rf, gf, bf, @as(f64, 1.0));

    return color;
}

// Custom borderless window class that can become key window
var BorderlessWindowClass: objc.Class = null;
var PopoverPanelClass: objc.Class = null;

/// The `--tray-popover` window: a borderless NSPanel that can take the keyboard.
///
/// A panel, because only a non-activating panel can be the key window while
/// another app stays active. The popover was an ordinary window before, and
/// current macOS declines to activate an accessory app on request, so it was
/// drawn on top while the app in front kept the keyboard: clicking into the
/// token field and typing typed into that other app.
fn getPopoverPanelClass() objc.Class {
    if (PopoverPanelClass != null) return PopoverPanelClass;

    const NSPanel = getClass("NSPanel");
    PopoverPanelClass = objc.objc_allocateClassPair(NSPanel, "CraftPopoverPanel", 0);
    if (PopoverPanelClass == null) return NSPanel;

    const canBecomeKey = struct {
        fn impl(_: objc.id, _: objc.SEL) callconv(.c) bool {
            return true;
        }
    }.impl;
    _ = objc.class_addMethod(PopoverPanelClass, sel("canBecomeKeyWindow"), @ptrCast(@constCast(&canBecomeKey)), "B@:");
    objc.objc_registerClassPair(PopoverPanelClass);
    return PopoverPanelClass;
}

fn getBorderlessWindowClass() objc.Class {
    if (BorderlessWindowClass != null) return BorderlessWindowClass;

    const NSWindow = getClass("NSWindow");
    BorderlessWindowClass = objc.objc_allocateClassPair(NSWindow, "CraftBorderlessWindow", 0);

    if (BorderlessWindowClass == null) {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Window] Failed to create CraftBorderlessWindow class\n", .{});
        return NSWindow;
    }

    // Override canBecomeKeyWindow to return YES
    const canBecomeKey = struct {
        fn impl(_: objc.id, _: objc.SEL) callconv(.c) bool {
            return true;
        }
    }.impl;
    _ = objc.class_addMethod(BorderlessWindowClass, sel("canBecomeKeyWindow"), @ptrCast(@constCast(&canBecomeKey)), "B@:");

    // Override canBecomeMainWindow to return YES
    const canBecomeMain = struct {
        fn impl(_: objc.id, _: objc.SEL) callconv(.c) bool {
            return true;
        }
    }.impl;
    _ = objc.class_addMethod(BorderlessWindowClass, sel("canBecomeMainWindow"), @ptrCast(@constCast(&canBecomeMain)), "B@:");

    objc.objc_registerClassPair(BorderlessWindowClass);

    return BorderlessWindowClass;
}

/// Remember this window's size and position across launches, under `name`.
///
/// Two calls, in this order, and the order is the whole design:
///
///   1. `setFrameUsingName:` restores a saved frame if there is one. It
///      returns NO and leaves the window alone if there is not — which is
///      what makes `--width/--height/--x/--y` behave as first-launch defaults
///      rather than as an override that would defeat the point.
///   2. `setFrameAutosaveName:` starts saving on every subsequent change.
///
/// Measured rather than assumed: `setFrameAutosaveName:` does *not* write the
/// current frame when it is set, so enabling it after the restore cannot
/// clobber what was restored.
///
/// Called after the centring above, so a remembered frame wins over being
/// centred — an app the user has placed should come back where they put it.
fn applyFrameAutosave(window: objc.id, name: []const u8) void {
    if (name.len == 0) return;
    const key = createNSString(name);
    _ = msgSend1(window, "setFrameUsingName:", key);
    _ = msgSend1(window, "setFrameAutosaveName:", key);
}

/// Make a webview inspectable from Safari's Develop menu.
///
/// WebKit's public `isInspectable` property opts each view into inspection.
/// It defaults to NO; no private preference keys are needed.
///
/// Guarded by `respondsToSelector:` rather than a version check: the selector
/// is absent before 13.3 and sending it unguarded would raise
/// `doesNotRecognizeSelector`.
///
/// Note this is a *debugging affordance*, not automation. It puts the app in
/// Safari's Develop menu; it opens no port and prints no endpoint. WebKit on
/// macOS has no socket-based inspector server — verified by observing that an
/// inspectable webview holds no internet sockets at all — so there is nothing
/// for a WebDriver-style tool to attach to.
fn setWebViewInspectable(webview: objc.id) void {
    const selector = sel("setInspectable:");
    if (!msgSendBool1Sel(webview, "respondsToSelector:", selector)) return;
    msgSendVoid1(webview, "setInspectable:", true);
}

pub fn createWindow(title: []const u8, width: u32, height: u32, html: []const u8) !objc.id {
    return createWindowWithStyle(title, width, height, html, null, .{});
}

pub fn createWindowWithHTML(title: []const u8, width: u32, height: u32, html: []const u8, style: WindowStyle) !objc.id {
    return createWindowWithStyle(title, width, height, html, null, style);
}

pub fn createWindowWithURL(title: []const u8, width: u32, height: u32, url: []const u8, style: WindowStyle) !objc.id {
    return createWindowWithStyle(title, width, height, null, url, style);
}

pub fn createWindowWithStyle(title: []const u8, width: u32, height: u32, html: ?[]const u8, url: ?[]const u8, style: WindowStyle) !objc.id {
    try validateWebContentStyle(style);
    const install_bridge = !style.benchmark and !style.untrusted_content;
    // Get classes (skip unnecessary lookups in benchmark mode)
    const NSWindow = getClass("NSWindow");
    const NSString = getClass("NSString");
    const WKPreferences = if (!style.benchmark) getClass("WKPreferences") else null;
    const WKWebViewConfiguration = getClass("WKWebViewConfiguration");
    const WKUserContentController = if (install_bridge) getClass("WKUserContentController") else null;

    // Note: Activation policy is set in initApp(), NOT here!

    // Create window frame
    const frame = NSRect{
        .origin = .{
            .x = if (style.x) |x| @as(f64, @floatFromInt(x)) else 100,
            .y = if (style.y) |y| @as(f64, @floatFromInt(y)) else 100,
        },
        .size = .{ .width = @as(f64, @floatFromInt(width)), .height = @as(f64, @floatFromInt(height)) },
    };

    // Build style mask based on options
    var styleMask: c_ulong = 1; // NSTitledWindowMask
    if (!style.frameless) {
        if (style.closable) styleMask |= 2; // NSClosableWindowMask
        if (style.miniaturizable) styleMask |= 4; // NSMiniaturizableWindowMask
        if (style.resizable) styleMask |= 8; // NSResizableWindowMask

        // Add full-size content view for hidden titlebar
        if (style.titlebar_hidden) {
            styleMask |= 32768; // NSWindowStyleMaskFullSizeContentView
        }
    } else {
        // Borderless window - use NSWindowStyleMaskBorderless (0)
        styleMask = 0;
        // A tray popover takes the keyboard without activating the app, as
        // Spotlight and the system's status menus do. See tray_popover.zig.
        if (tray_popover.wantsPanel(style.system_tray)) styleMask |= 128; // NSWindowStyleMaskNonactivatingPanel
    }

    const backing: c_ulong = 2; // NSBackingStoreBuffered
    const defer_flag: bool = false;

    // For borderless windows, use custom class that can become key window
    const WindowClass = if (tray_popover.wantsPanel(style.system_tray))
        getPopoverPanelClass()
    else if (style.frameless) getBorderlessWindowClass() else NSWindow;

    // Allocate and initialize window
    const window_alloc = msgSend0(WindowClass, "alloc");
    const window = msgSend4(window_alloc, "initWithContentRect:styleMask:backing:defer:", frame, styleMask, backing, defer_flag);
    if (window == null) return error.WindowCreationFailed;
    errdefer destroyWindow(window);
    try keepWindowAfterClose(window);

    // Create title NSString
    const title_cstr = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, title);
    defer std.heap.c_allocator.free(title_cstr);
    const title_str_alloc = msgSend0(NSString, "alloc");
    const title_str = msgSend1(title_str_alloc, "initWithUTF8String:", title_cstr.ptr);
    defer msgSendVoid0(title_str, "release");

    // Set window title
    _ = msgSend1(window, "setTitle:", title_str);
    startup_timing.mark(.window_created);

    // A `.sidebar` material is drawn light and the strip beside it is opaque
    // white, so the window is pinned light to match. A `.window` material is
    // behind the entire page, which has a colour scheme of its own — pinning
    // it here would leave a dark page on a light material and would also lie
    // to `prefers-color-scheme`, which WebKit reads off this appearance.
    if (style.webMaterialSpan() == .sidebar) {
        setViewAppearance(window, "NSAppearanceNameAqua");
    }

    // Configure transparency
    if (style.transparent) {
        _ = msgSend1(window, "setOpaque:", false);
        _ = msgSend1(window, "setBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));
    }

    // For frameless/borderless windows, ensure they can receive mouse events
    if (style.frameless) {
        // Accept mouse moved events
        _ = msgSend1(window, "setAcceptsMouseMovedEvents:", true);
        // Make sure the window can become key (receive keyboard/mouse input)
        _ = msgSend1(window, "setMovableByWindowBackground:", false);
    }

    // Configure always on top
    if (style.always_on_top) {
        const NSFloatingWindowLevel: c_int = 3;
        _ = msgSend1(window, "setLevel:", NSFloatingWindowLevel);
    }

    // Configure click-through overlay windows (pass all pointer events to windows beneath)
    if (style.ignores_mouse_events) {
        _ = msgSend1(window, "setIgnoresMouseEvents:", @as(c_int, 1));
        const NSWindowCollectionBehaviorCanJoinAllSpaces: c_ulong = 1 << 0;
        const NSWindowCollectionBehaviorFullScreenAuxiliary: c_ulong = 1 << 8;
        _ = msgSend1(window, "setCollectionBehavior:", NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary);
    }

    // A web-sidebar-material window draws its own chrome row into the theme
    // frame, starting 68pt right of the close button — and AppKit puts the
    // window title at x = 82. Left visible, the title prints underneath that
    // row. Hiding it is the whole fix; the rest of the titlebar treatment below
    // must NOT follow, because `setTitlebarAppearsTransparent:` hides
    // NSTitlebarBackgroundView, and on a window that did not also ask for
    // `titlebar_hidden` the content view stops 32pt short of the top, so with
    // the non-opaque background craft sets further down there would be nothing
    // left to paint that strip: a see-through hole where the titlebar was.
    if (style.hasWebMaterial() and !style.titlebar_hidden) {
        _ = msgSend1(window, "setTitleVisibility:", @as(c_int, 1)); // NSWindowTitleHidden
    }

    // Configure titlebar transparency for full-size content view
    if (style.titlebar_hidden) {
        _ = msgSend1(window, "setTitlebarAppearsTransparent:", @as(c_int, 1)); // YES

        // CRITICAL: Hide the title text (NSWindowTitleHidden = 1)
        _ = msgSend1(window, "setTitleVisibility:", @as(c_int, 1)); // NSWindowTitleHidden

        // CRITICAL: Remove the titlebar separator line (NSWindowTitlebarSeparatorStyleNone = 2)
        // This makes the titlebar truly invisible - required for macOS Tahoe/Settings look
        _ = msgSend1(window, "setTitlebarSeparatorStyle:", @as(c_long, 2)); // NSWindowTitlebarSeparatorStyleNone

        // The traffic lights are left where AppKit puts them, deliberately.
        //
        // This block used to call `setFrameOrigin:` on each standard window
        // button — 20/40/60 across, `height - 28` up — and none of it had any
        // effect. Proven by experiment rather than argued: rebuilding with
        // 60/80/100 and measuring the rendered window at 2x produced pixel-
        // identical output. AppKit re-lays out the standard buttons after
        // window configuration, so a one-shot origin set at creation is
        // overwritten before anything is drawn. Moving them for real needs a
        // layout hook — an NSWindow subclass, or a titlebar accessory view —
        // not three messages here.
        //
        // What the system actually draws, measured on a titlebar-hidden window:
        // 12pt discs, 20pt apart, the leftmost 10pt from the window's left
        // edge and 8pt below its top. That is macOS's own placement for this
        // style, so an app that hides its titlebar still gets real, correctly
        // positioned window controls — which is the point.
        //
        // A web sidebar that wants to reserve room for them should do it in
        // its own layout. `@stacksjs/components`' SidebarHeader takes
        // `windowControls="native"` for exactly this.
    }

    // A clear window background, for the windows that have something behind the
    // web content to show through.
    //
    // This used to apply to every window craft opened, and the cost was a
    // see-through titlebar on all of them: `setOpaque:NO` with a clear
    // background means AppKit paints nothing behind the title strip, and a
    // plain window's webview stops below it, so the strip showed whatever
    // happened to be behind the window — the desktop, another app. Real traffic
    // lights and a real title, floating on somebody else's window. The chrome
    // looked wrong in exactly the way that makes people suspect it is not
    // native.
    //
    // A window only needs it when something is drawn behind the web content: a
    // vibrancy view, a material backdrop, or a page the app explicitly asked to
    // be see-through. `wants_translucent_surface` below is the same predicate,
    // applied to the webview; the two now agree.
    //
    // `setToolbarStyle:` went with it. Unified style is about how a toolbar and
    // its title share a row, and craft creates no toolbar here — its only
    // visible effect on a plain window was to shove the title left against the
    // window buttons, where macOS puts a toolbar's title and nobody else's. The
    // sidebar windows that do build a toolbar set their own style.
    const wants_translucent_surface = supportsTransparentWebContent() and
        (style.transparent or style.titlebar_hidden or style.native_sidebar or style.hasWebMaterial());

    if (!style.benchmark and wants_translucent_surface) {
        _ = msgSend1(window, "setOpaque:", @as(c_int, 0)); // NO — something shows through
        const clearColor = msgSend0(getClass("NSColor"), "clearColor");
        _ = msgSend1(window, "setBackgroundColor:", clearColor);
    }

    // Create WebView configuration
    const config_alloc = msgSend0(WKWebViewConfiguration, "alloc");
    const config = msgSend0(config_alloc, "init");
    defer msgSendVoid0(config, "release");

    // In benchmark mode, use bare default config (JS enabled by default, no bridge needed)
    if (!style.benchmark) {
        const prefs_alloc = msgSend0(WKPreferences, "alloc");
        const prefs = msgSend0(prefs_alloc, "init");
        defer msgSendVoid0(prefs, "release");

        // Enable JavaScript explicitly (should be enabled by default, but let's be explicit)
        msgSendVoid1(prefs, "setJavaScriptEnabled:", true);
        enableElementFullscreen(prefs);

        _ = msgSend1(config, "setPreferences:", prefs);

        // Note: allowsInlineMediaPlayback and mediaTypesRequiringUserActionForPlayback
        // are iOS-only properties and not available on macOS WKWebViewConfiguration

        if (install_bridge) {
            // Set up user content controller for JavaScript bridge
            const userContentController = msgSend0(msgSend0(WKUserContentController, "alloc"), "init");
            defer msgSendVoid0(userContentController, "release");

            // One injection path for both URL and HTML loads — see
            // `injectCraftScripts`. Scripts land at document-start and survive
            // navigation, which the old HTML-splicing path did not.
            injectCraftScripts(userContentController, .{
                .full_bridge = style.system_tray,
                .sidebar_bootstrap = style.hasWebMaterial(),
                .web_material = style.webMaterialSpan(),
                // Also for a web-sidebar window, not only a native one.
                //
                // The surface used to be sidebar-only — createSidebar,
                // createFileBrowser, createSplitView — so gating it on
                // `native_sidebar` was exactly right. `createSpacesSidebar` broke
                // that assumption: it puts a segmented control in the *titlebar*
                // while the web keeps rendering the spaces, which is precisely the
                // `web_sidebar_material` case. Leaving the old gate meant the one
                // window mode that wants a native space rail was the one mode that
                // could not reach it.
                // Widened again, and this time to always. `showContextMenu` is not a
                // sidebar facility — it opens a menu at a point, over whatever the
                // page just right-clicked — but it shipped inside this bundle, so a
                // plain web window could not reach it. The only way to get one was
                // `--native-sidebar`, which costs 220px of viewport to a sidebar the
                // app never asked for; every such app wrote its own div menu
                // instead, which is the outcome this surface exists to prevent.
                //
                // Injecting always is safe: the script only *defines* the namespace.
                // Nothing native is created until a page calls a constructor, so a
                // window that never mentions sidebars is unchanged but for one more
                // namespace on `window.craft`.
                .native_ui = true,
                // A frameless window has no standard buttons; every other style
                // has them, either in a titlebar of their own or floating over a
                // full-height content view.
                // Measured, not deduced from the flags above: where the buttons
                // land depends on what AppKit does with them, and the window is
                // already built by the time this runs.
                .window_controls = measureWindowChrome(window, null, style.frameless),
            });

            // Set up the script message handler
            setupScriptMessageHandler(userContentController) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[Bridge] Failed to setup message handler: {}\n", .{err});
            };

            _ = msgSend1(config, "setUserContentController:", userContentController);
        }
        if (style.untrusted_content and style.external_cookie_socket != null and style.external_cookie_name != null) {
            const controller = msgSend0(config, "userContentController");
            craft_install_external_cookie_relay(
                controller,
                createNSString(style.external_cookie_socket.?),
                createNSString(style.external_cookie_name.?),
                trustedMainFrameAllowed,
            );
        }

        // Where the page's own storage lives.
        //
        // Non-persistent by default, which costs nothing at startup and is
        // right for a window that only renders. It is wrong for an app that
        // keeps anything: `localStorage` in an ephemeral store is emptied when
        // the app quits, and — because each window gets its *own* ephemeral
        // store — is invisible to every other window while it runs. An app
        // whose Settings window writes a preference the main window cannot
        // read, and which forgets it on quit, has no way to tell that anything
        // went wrong; nothing fails, the value is simply not there.
        //
        // `--persistent-storage` opts into the default store, which is shared
        // between every window in the process and survives a relaunch.
        const WKWebsiteDataStore = getClass("WKWebsiteDataStore");
        //
        // `data_store` names a persistent store of the window's own (#589):
        // an automation webview whose signed-in session must outlive a quit
        // without sharing cookies with the app's main window.
        if (style.data_store) |name| {
            setNamedDataStore(config, name);
        } else {
            const selector = if (style.persistent_storage) "defaultDataStore" else "nonPersistentDataStore";
            msgSendVoid1(config, "setWebsiteDataStore:", msgSend0(WKWebsiteDataStore, selector));
        }

        // Suppress incremental rendering to reduce peak memory during page load
        msgSendVoid1(config, "setSuppressesIncrementalRendering:", true);
    }

    startup_timing.mark(.webview_config_built);

    // Create WKWebView with configuration
    const WKWebView = getClass("WKWebView");
    const webview_alloc = msgSend0(WKWebView, "alloc");
    const webview = msgSend2(webview_alloc, "initWithFrame:configuration:", frame, config);
    // Once installed below, the window/view hierarchy owns the webview. Keep
    // this creator retain only until construction finishes (or fails).
    defer msgSendVoid0(webview, "release");
    // Inspection is an explicit per-view choice through WebKit's public API.
    if (style.dev_tools) setWebViewInspectable(webview);
    startup_timing.mark(.webview_created);
    // Start the load before any cosmetic setup.
    //
    // `loadRequest:` hands the fetch to the networking and WebContent
    // processes immediately; everything below only matters once pixels exist.
    // Measured with `--timing`, the translucency, file-drop and UI-delegate
    // work between here and the load was ~50ms the network spent waiting on
    // work nothing was waiting for. Nothing can paint in between either, since
    // the run loop is not entered until later — so there is no flash to trade
    // for it.
    //
    // The bridge is unaffected: user scripts live on the content controller
    // inside `config`, which was built before the webview existed.
    // Install delegates before starting any navigation so policy, redirect,
    // auth, and renderer-termination callbacks can never race the first load.
    if (!style.benchmark) {
        if (install_bridge) {
            setupUIDelegate(webview) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[Media] Failed to setup UI delegate: {}\n", .{err});
            };
        }

        setupNavigationDelegate(webview) catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[Nav] Failed to setup navigation delegate: {}\n", .{err});
        };
    }

    // Load content - either URL or HTML
    if (url) |u| {
        // Load URL directly (no iframe!)
        try loadURLInWebView(webview, u);
        startup_timing.mark(.load_started);
    } else if (html) |h| {
        if (style.benchmark) {
            // Benchmark mode: load raw HTML directly without bridge injection or ArrayList
            const html_str = createNSString(h);
            _ = msgSend2(webview, "loadHTMLString:baseURL:", html_str, @as(?*anyopaque, null));
        } else {
            // The bridge is already installed on the content controller as a
            // document-start user script, so the HTML loads unmodified.
            try loadHTMLInWebView(webview, h);
        }
        startup_timing.mark(.load_started);
    }

    // Cosmetic and lazily-needed setup, now overlapping the fetch.
    if (!style.benchmark and wants_translucent_surface) {
        makeWindowTranslucent(window);
        if (style.titlebarNeedsBackground())
            _ = msgSend1(window, "setBackgroundColor:", msgSend0(getClass("NSColor"), "windowBackgroundColor"));
        try makeWebViewTransparent(webview);
    }

    // Install the native file-drop hook so JS gets real filesystem paths.
    // No-op in benchmark mode (no JS bridge to deliver to anyway).
    if (install_bridge) {
        @import("macos_file_drop.zig").install();
    }

    if (style.benchmark) {
        // Benchmark mode: minimal setup — just set content view and return
        _ = msgSend1(window, "setContentView:", webview);
    } else {
        // CRITICAL FIX: Get the proper content rect BEFORE setting webview as content view
        // The window's frame includes the titlebar area, but the content view should only
        // fill the content area. We need to calculate the proper content rect.

        // Get the window's content rect (the area below the titlebar)
        const windowFrame: NSRect = msgSendRect(window, "frame");
        const contentRect: NSRect = msgSendRect1Rect(window, "contentRectForFrameRect:", windowFrame);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
            std.debug.print("[WebView] Window frame: {d}x{d}, Content rect: {d}x{d}\n", .{
                windowFrame.size.width,
                windowFrame.size.height,
                contentRect.size.width,
                contentRect.size.height,
            });
        }

        // Create the proper frame for the WebView - it should fill the content area
        // The origin should be (0, 0) relative to the content view
        const webviewSize = if (style.titlebar_hidden or style.hasWebMaterial()) frame.size else contentRect.size;
        const webviewFrame = NSRect{
            .origin = .{ .x = 0, .y = 0 },
            .size = webviewSize,
        };

        // Set the WebView's frame to the content area size
        msgSendVoid1Rect(webview, "setFrame:", webviewFrame);

        // Also set autoresizing mask to resize with window
        // NSViewWidthSizable = 2, NSViewHeightSizable = 16
        msgSendVoid1(webview, "setAutoresizingMask:", @as(c_ulong, 2 | 16));

        if (style.hasWebMaterial()) {
            const materialContainer = createWebMaterialBackdrop(window, webviewFrame, style.webMaterialSpan(), style.web_sidebar_width, style.web_sidebar_material_opacity, style.vibrancy, style.corner_radius);
            if (materialContainer != null) {
                const slot = webMaterialSlot(window, false);
                if (slot != null and slot.?.uses_glass_content and msgSendBool1Sel(slot.?.material_view, "respondsToSelector:", sel("setContentView:"))) {
                    _ = msgSend1(slot.?.material_view, "setContentView:", webview);
                } else {
                    _ = msgSend1(materialContainer, "addSubview:", webview);
                }
                _ = msgSend1(window, "setContentView:", materialContainer);
                if (style.frameless) {
                    _ = msgSend1(window, "setHasShadow:", @as(c_int, 1));
                }
            } else {
                _ = msgSend1(window, "setContentView:", webview);
            }
        } else {
            // Now set webview as content view
            _ = msgSend1(window, "setContentView:", webview);
        }

        if (install_bridge) {
            // Store webview and window references globally
            if (webview) |wv| {
                setGlobalWebView(wv);
                if (style.hasWebMaterial() and style.web_chrome_controls and !style.frameless) {
                    addWebSidebarChromeControls(window, wv);
                }
                // Also set references for tray menu actions
                const tray_menu = @import("tray_menu.zig");
                tray_menu.setGlobalWebView(wv);
                if (window) |win| {
                    tray_menu.setGlobalWindow(win);
                    // No-op unless `--tray-popover`; see tray_popover.zig.
                    @import("tray_popover.zig").adopt(win);
                }
            }

            // Setup bridge handlers (need allocator and handles)
            const allocator = std.heap.c_allocator;
            setupBridgeHandlers(allocator, null, window) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[Bridge] Failed to setup bridge handlers: {}\n", .{err});
            };
        }

        // Apply dark mode if specified
        if (style.dark_mode) |is_dark| {
            setAppearance(window, is_dark);
        }

        // Center window if no custom position specified. Not when headless:
        // centring is positioning relative to a screen, and there is no screen
        // in play.
        if (!style.headless and (style.x == null or style.y == null)) {
            msgSendVoid0(window, "center");
        }

        if (style.frame_autosave) |name| applyFrameAutosave(window, name);

        // Enter fullscreen if requested
        if (style.fullscreen) {
            msgSendVoid1(window, "toggleFullScreen:", @as(objc.id, null));
        }
    }

    // Watch for anything that moves the window buttons relative to the page.
    // Benchmark windows inject no Craft JavaScript, so there is nobody to tell.
    if (style.corner_radius > 0) {
        makeWindowTranslucent(window);
        if (style.webMaterialSpan() == .window) {
            setWebMaterialCornerRadius(window, style.corner_radius);
        }
        setWebContentCornerRadius(window, style.corner_radius);
    }
    if (!style.benchmark) observeWindowChrome(window);

    // DON'T show window here - it will be shown in runApp() after system tray is created
    // This is critical: makeKeyAndOrderFront activates the app, which must happen AFTER
    // the system tray is created for the menubar item to appear
    // _ = msgSend1(window, "makeKeyAndOrderFront:", @as(?*anyopaque, null));

    return window;
}

// ============================================================================
// Native Sidebar Support (NSSplitViewController + NSVisualEffectView)
// ============================================================================

/// Sidebar item for native NSOutlineView
pub const SidebarItem = struct {
    id: []const u8,
    label: []const u8,
    icon: ?[]const u8 = null, // SF Symbol name
    badge: ?[]const u8 = null,
    tint_color: ?[]const u8 = null, // Hex color for tags
    children: ?[]const SidebarItem = null,
    is_section_header: bool = false,
};

// Global storage for sidebar data source class
var sidebarDataSourceClass: objc.Class = null;

/// Setup a simple data source for the sidebar outline view
/// Returns an Objective-C object that implements NSOutlineViewDataSource and NSOutlineViewDelegate
fn setupSidebarDataSource(state: *LegacySidebarState) !objc.id {
    const NSObject = getClass("NSObject");
    const className = "CraftSidebarDataSource";

    // Check if class already exists
    if (sidebarDataSourceClass == null) {
        sidebarDataSourceClass = objc.objc_getClass(className);
    }

    if (sidebarDataSourceClass == null) {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Creating data source class...\n", .{});

        // Create the class
        sidebarDataSourceClass = objc.objc_allocateClassPair(NSObject, className, 0);
        if (sidebarDataSourceClass == null) {
            return error.ClassCreationFailed;
        }

        // Add NSOutlineViewDataSource methods
        // outlineView:numberOfChildrenOfItem:
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:numberOfChildrenOfItem:"),
            @ptrCast(@constCast(&sidebarNumberOfChildren)),
            "l@:@@",
        );

        // outlineView:child:ofItem:
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:child:ofItem:"),
            @ptrCast(@constCast(&sidebarChildOfItem)),
            "@@:@l@",
        );

        // outlineView:isItemExpandable:
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:isItemExpandable:"),
            @ptrCast(@constCast(&sidebarIsItemExpandable)),
            "B@:@@",
        );

        // NSOutlineViewDelegate method for view-based outline
        // outlineView:viewForTableColumn:item:
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:viewForTableColumn:item:"),
            @ptrCast(@constCast(&sidebarViewForItem)),
            "@@:@@@",
        );

        // outlineView:isGroupItem:
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:isGroupItem:"),
            @ptrCast(@constCast(&sidebarIsGroupItem)),
            "B@:@@",
        );

        // outlineViewSelectionDidChange: - Handle selection events
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineViewSelectionDidChange:"),
            @ptrCast(@constCast(&sidebarSelectionDidChange)),
            "v@:@",
        );

        // outlineView:shouldSelectItem: - Prevent selection of section headers
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:shouldSelectItem:"),
            @ptrCast(@constCast(&sidebarShouldSelectItem)),
            "B@:@@",
        );

        // outlineView:rowViewForItem: - Return custom row view for Finder-style selection
        _ = objc.class_addMethod(
            sidebarDataSourceClass,
            sel("outlineView:rowViewForItem:"),
            @ptrCast(@constCast(&sidebarRowViewForItem)),
            "@@:@@",
        );

        objc.objc_registerClassPair(sidebarDataSourceClass);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Data source class registered\n", .{});
    }

    // Create instance
    const instance = msgSend0(msgSend0(sidebarDataSourceClass, "alloc"), "init");
    associateLegacySidebarState(instance, state);
    state.data_source = instance;
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Data source instance created\n", .{});

    return instance;
}

// Dynamic sidebar data structures
const DynamicSidebarItem = struct {
    id: []const u8,
    label: []const u8,
    icon: []const u8,
    badge: ?[]const u8 = null,
    tint_color: ?[]const u8 = null,
    url: ?[]const u8 = null, // URL to navigate to when item is selected
};

const DynamicSidebarSection = struct {
    id: []const u8,
    title: []const u8,
    items: []DynamicSidebarItem,
    collapsed: bool = false,
};

const LegacySidebarState = struct {
    window: objc.id = null,
    arena: ?std.heap.ArenaAllocator = null,
    sections: ?[]DynamicSidebarSection = null,
    data_source: objc.id = null,
    webview: objc.id = null,
    container: objc.id = null,
    content_webview: objc.id = null,
    toggle_button: objc.id = null,
    collapsed: bool = false,
    width: f64 = 240.0,
    uses_desktop_material: bool = false,
    uses_shimmer: bool = false,
    allows_vibrancy: bool = false,
    material_opacity: f64 = 0.90,
    material_scheme: SidebarMaterialScheme = .system,

    fn reset(self: *LegacySidebarState) void {
        if (self.data_source != null) {
            objc.objc_setAssociatedObject(
                self.data_source,
                &legacy_sidebar_state_association_key,
                null,
                objc.OBJC_ASSOCIATION_RETAIN,
            );
        }
        if (self.arena) |*arena| arena.deinit();
        self.* = .{};
    }
};

var legacy_sidebar_slots: [window_registry.capacity]LegacySidebarState = @splat(.{});
var legacy_sidebar_state_association_key: u8 = 0;

fn legacySidebarState(window: objc.id, create: bool) ?*LegacySidebarState {
    if (window == null) return null;
    for (&legacy_sidebar_slots) |*slot| {
        if (slot.window == window) return slot;
    }
    if (!create) return null;
    for (&legacy_sidebar_slots) |*slot| {
        if (slot.window == null) {
            slot.window = window;
            return slot;
        }
    }
    return null;
}

fn forgetLegacySidebar(window: objc.id) void {
    if (legacySidebarState(window, false)) |state| state.reset();
}

fn associateLegacySidebarState(object: objc.id, state: *LegacySidebarState) void {
    const NSValue = getClass("NSValue");
    const value = msgSend1(NSValue, "valueWithPointer:", @as(?*anyopaque, @ptrCast(state)));
    objc.objc_setAssociatedObject(object, &legacy_sidebar_state_association_key, value, objc.OBJC_ASSOCIATION_RETAIN);
}

fn associatedLegacySidebarState(object: objc.id) ?*LegacySidebarState {
    const value = objc.objc_getAssociatedObject(object, &legacy_sidebar_state_association_key);
    if (value == null) return null;
    const ptr = msgSend0(value, "pointerValue");
    if (ptr == null) return null;
    return @ptrCast(@alignCast(ptr));
}

test "a material window with its own titlebar keeps a background behind it" {
    try std.testing.expect((WindowStyle{ .web_sidebar_material = true }).titlebarNeedsBackground());
    try std.testing.expect((WindowStyle{ .web_window_material = true }).titlebarNeedsBackground());
    // Nothing shows through, or the page itself reaches the top.
    try std.testing.expect(!(WindowStyle{}).titlebarNeedsBackground());
    try std.testing.expect(!(WindowStyle{ .web_sidebar_material = true, .titlebar_hidden = true }).titlebarNeedsBackground());
    try std.testing.expect(!(WindowStyle{ .web_sidebar_material = true, .frameless = true }).titlebarNeedsBackground());
    // The app asked to be seen through.
    try std.testing.expect(!(WindowStyle{ .web_sidebar_material = true, .transparent = true }).titlebarNeedsBackground());
    try std.testing.expect(!(WindowStyle{ .web_window_material = true, .corner_radius = 12 }).titlebarNeedsBackground());
}

test "legacy native sidebar state is partitioned by window" {
    const first_window: objc.id = @ptrFromInt(0x1000);
    const second_window: objc.id = @ptrFromInt(0x2000);
    defer forgetLegacySidebar(first_window);
    defer forgetLegacySidebar(second_window);

    const first = legacySidebarState(first_window, true).?;
    const second = legacySidebarState(second_window, true).?;
    first.width = 210;
    second.width = 330;

    try std.testing.expect(first != second);
    try std.testing.expectEqual(@as(f64, 210), legacySidebarState(first_window, false).?.width);
    try std.testing.expectEqual(@as(f64, 330), legacySidebarState(second_window, false).?.width);

    forgetLegacySidebar(first_window);
    try std.testing.expect(legacySidebarState(first_window, false) == null);
    try std.testing.expect(legacySidebarState(second_window, false) != null);
}
var webChromeResponderClass: objc.Class = null;
/// The union of the chrome row Craft draws beside the window buttons on a
/// web-sidebar window, in theme-frame coordinates, or null when there is none.
///
/// Recorded from the buttons' own frames as they are created rather than
/// recomputed from the same constants in a second place: this module's whole
/// contract with the page is that the numbers are measured, and a duplicate of
/// the layout maths would be wrong the first time either copy moved.
///
/// Per window, because two windows can want different answers: a Settings
/// window that draws its own history row has no Craft chrome to leave room
/// for, and reading one window's row while measuring another reserved a strip
/// of the page for buttons that were not on it.
fn setWebChromeRow(window: objc.id, row: ?NSRect) void {
    if (chromeSlot(window)) |slot| slot.host_row = row;
}

fn webChromeRow(window: objc.id) ?NSRect {
    return if (chromeSlot(window)) |slot| slot.host_row else null;
}
fn updateWebSidebarToggleButton(window: objc.id, collapsed: bool) void {
    const slot = webMaterialSlot(window, false) orelse return;
    if (slot.toggle_button == null) return;

    const NSImage = getClass("NSImage");
    const symbolName = createNSString(if (collapsed) "sidebar.right" else "sidebar.left");
    const image = msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", symbolName, @as(?*anyopaque, null));
    if (image != null) {
        _ = msgSend1(slot.toggle_button, "setImage:", image);
    }
    _ = msgSend1(slot.toggle_button, "setToolTip:", createNSString(if (collapsed) "Expand Sidebar" else "Collapse Sidebar"));
}

const SidebarMaterialScheme = enum {
    system,
    light,
    dark,
};

// Default demo sections (used when no config provided)
const default_sections = [_]DynamicSidebarSection{
    .{
        .id = "favorites",
        .title = "Favorites",
        .items = @constCast(&[_]DynamicSidebarItem{
            .{ .id = "home", .label = "Home", .icon = "house.fill" },
            .{ .id = "documents", .label = "Documents", .icon = "folder.fill" },
            .{ .id = "downloads", .label = "Downloads", .icon = "arrow.down.circle.fill" },
        }),
    },
    .{
        .id = "icloud",
        .title = "iCloud",
        .items = @constCast(&[_]DynamicSidebarItem{
            .{ .id = "icloud-drive", .label = "iCloud Drive", .icon = "externaldrive.fill.badge.icloud" },
            .{ .id = "shared", .label = "Shared", .icon = "person.2.fill" },
        }),
    },
    .{
        .id = "tags",
        .title = "Tags",
        .items = @constCast(&[_]DynamicSidebarItem{
            .{ .id = "tag-red", .label = "Red", .icon = "circle.fill", .tint_color = "#ef4444" },
            .{ .id = "tag-blue", .label = "Blue", .icon = "circle.fill", .tint_color = "#3b82f6" },
            .{ .id = "tag-green", .label = "Green", .icon = "circle.fill", .tint_color = "#22c55e" },
        }),
    },
};

/// Get the current sidebar sections (dynamic or default)
fn getSidebarSections(state: ?*LegacySidebarState) []const DynamicSidebarSection {
    if (state) |sidebar_state| if (sidebar_state.sections) |sections| {
        return sections;
    };
    return &default_sections;
}

/// Parse JSON sidebar configuration
fn parseSidebarConfig(state: *LegacySidebarState, json: []const u8) !void {
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Parsing sidebar config ({d} bytes)\n", .{json.len});

    state.sections = null;
    if (state.arena) |*arena| arena.deinit();
    state.arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    const allocator = state.arena.?.allocator();

    // Parse JSON using std.json
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json, .{}) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] JSON parse error: {}\n", .{err});
        return err;
    };
    const root = parsed.value;
    if (root != .object) return error.InvalidSidebarConfig;
    if (root.object.get("variant")) |v| {
        state.uses_desktop_material = switch (v) {
            .string => |s| std.mem.eql(u8, s, "desktop"),
            else => false,
        };
    } else {
        state.uses_desktop_material = false;
    }
    if (root.object.get("backgroundEffect")) |v| {
        state.uses_shimmer = switch (v) {
            .string => |s| std.mem.eql(u8, s, "shimmer"),
            else => false,
        };
    } else {
        state.uses_shimmer = false;
    }
    if (root.object.get("allowsVibrancy")) |v| {
        state.allows_vibrancy = switch (v) {
            .bool => |b| b,
            else => false,
        };
    } else {
        state.allows_vibrancy = state.uses_desktop_material or (if (root.object.get("backgroundEffect")) |v| switch (v) {
            .string => |s| std.mem.eql(u8, s, "vibrancy"),
            else => false,
        } else false);
    }
    if (root.object.get("materialOpacity")) |v| {
        state.material_opacity = switch (v) {
            .float => |f| f,
            .integer => |i| @floatFromInt(i),
            else => 0.90,
        };
    } else {
        state.material_opacity = 0.90;
    }
    if (root.object.get("materialScheme")) |v| {
        state.material_scheme = switch (v) {
            .string => |s| if (std.mem.eql(u8, s, "light"))
                .light
            else if (std.mem.eql(u8, s, "dark"))
                .dark
            else
                .system,
            else => .system,
        };
    } else {
        state.material_scheme = .system;
    }

    // Extract sections array
    const sections_json = root.object.get("sections") orelse {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] No 'sections' field in config\n", .{});
        return;
    };

    if (sections_json != .array) return error.InvalidSidebarConfig;
    const sections_array = sections_json.array;
    var sections: std.ArrayList(DynamicSidebarSection) = .empty;

    for (sections_array.items) |section_val| {
        if (section_val != .object) continue;
        const section_obj = section_val.object;

        // Get section fields
        const id = if (section_obj.get("id")) |v| if (v == .string) v.string else "section" else "section";
        const title = if (section_obj.get("title")) |v| if (v == .string) v.string else "Section" else if (section_obj.get("label")) |v| if (v == .string) v.string else "Section" else "Section";
        const collapsed = if (section_obj.get("collapsed")) |v| if (v == .bool) v.bool else false else false;

        // Parse items
        const items_json = section_obj.get("items") orelse continue;
        if (items_json != .array) continue;
        const items_array = items_json.array;
        var items: std.ArrayList(DynamicSidebarItem) = .empty;

        for (items_array.items) |item_val| {
            if (item_val != .object) continue;
            const item_obj = item_val.object;

            try items.append(allocator, .{
                .id = if (item_obj.get("id")) |v| if (v == .string) v.string else "item" else "item",
                .label = if (item_obj.get("label")) |v| if (v == .string) v.string else "Item" else "Item",
                .icon = if (item_obj.get("icon")) |v| if (v == .string) v.string else "doc" else "doc",
                .badge = if (item_obj.get("badge")) |v| switch (v) {
                    .string => |s| s,
                    .integer => |n| std.fmt.allocPrint(allocator, "{d}", .{n}) catch null,
                    else => null,
                } else null,
                .tint_color = if (item_obj.get("tintColor")) |v| if (v == .string) v.string else null else null,
                .url = if (item_obj.get("url")) |v| if (v == .string) v.string else null else if (item_obj.get("href")) |v| if (v == .string) v.string else null else null,
            });
        }

        try sections.append(allocator, .{
            .id = id,
            .title = title,
            .items = try items.toOwnedSlice(allocator),
            .collapsed = collapsed,
        });
    }

    state.sections = try sections.toOwnedSlice(allocator);
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Parsed {d} sections from config\n", .{state.sections.?.len});
}

// NSOutlineViewDataSource: numberOfChildrenOfItem
fn sidebarNumberOfChildren(
    data_source: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    item: objc.id,
) callconv(.c) c_long {
    const sections = getSidebarSections(associatedLegacySidebarState(data_source));

    // If item is nil, return number of sections
    if (item == null) {
        return @intCast(sections.len);
    }

    // Check if it's a section (NSNumber with section index)
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    if (@intFromPtr(isSection) != 0) {
        // It's a section wrapper, get the children count
        const idx: usize = @intCast(msgSendULong(item, "sectionIndex"));
        if (idx < sections.len) {
            return @intCast(sections[idx].items.len);
        }
    }

    // Regular items have no children
    return 0;
}

// NSOutlineViewDataSource: child:ofItem
fn sidebarChildOfItem(
    data_source: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    index: c_long,
    item: objc.id,
) callconv(.c) objc.id {
    const sections = getSidebarSections(associatedLegacySidebarState(data_source));
    const idx: usize = @intCast(index);

    // If item is nil, return section wrapper
    if (item == null) {
        if (idx >= sections.len) return null;
        return createSectionWrapper(idx);
    }

    // Check if it's a section
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    if (@intFromPtr(isSection) != 0) {
        const section_idx: usize = @intCast(msgSendULong(item, "sectionIndex"));
        if (section_idx < sections.len) {
            const section = &sections[section_idx];
            if (idx < section.items.len) {
                return createItemWrapper(section_idx, idx);
            }
        }
    }

    return null;
}

// NSOutlineViewDataSource: isItemExpandable
fn sidebarIsItemExpandable(
    _: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    item: objc.id,
) callconv(.c) bool {
    if (item == null) return false;

    // Sections are expandable
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    return @intFromPtr(isSection) != 0;
}

// NSOutlineViewDelegate: isGroupItem (for section headers)
// Returns true for sections to get the right-side disclosure chevron
fn sidebarIsGroupItem(
    _: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    item: objc.id,
) callconv(.c) bool {
    if (item == null) return false;

    // Sections are group items - this gives us the right-side chevron
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    return @intFromPtr(isSection) != 0;
}

// NSOutlineViewDelegate: selectionDidChange - Handle selection events
fn sidebarSelectionDidChange(
    data_source: objc.id,
    _: objc.SEL,
    notification: objc.id,
) callconv(.c) void {
    // Get the outline view from the notification
    const outlineView = msgSend0(notification, "object");
    if (outlineView == null) return;

    // Get selected row (returns NSInteger, can be -1 if no selection)
    const rowIndex = msgSendNSInteger(outlineView, "selectedRow");

    // -1 means no selection (NSNotFound or deselected)
    if (rowIndex < 0) return;

    // Get the item at the selected row
    const item = msgSend1(outlineView, "itemAtRow:", rowIndex);
    if (item == null) return;

    // Check if it's a section (we don't send events for sections)
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    if (@intFromPtr(isSection) != 0) return;

    // Get item indices
    const isItem = msgSend1(item, "respondsToSelector:", sel("itemIndex"));
    if (@intFromPtr(isItem) == 0) return;

    const section_idx: usize = @intCast(msgSendULong(item, "sectionIndex"));
    const item_idx: usize = @intCast(msgSendULong(item, "itemIndex"));

    const state = associatedLegacySidebarState(data_source);
    const sections = getSidebarSections(state);
    if (section_idx >= sections.len) return;

    const section = &sections[section_idx];
    if (item_idx >= section.items.len) return;

    const child = &section.items[item_idx];

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Selection changed: section={s}, item={s}\n", .{ section.id, child.id });

    // Navigate via window.navigate() for SPA routing, or fall back to location.href.
    // If the item has a URL, use it directly. Otherwise construct from section/item IDs.
    if (state) |sidebar_state| if (sidebar_state.webview != null) {
        const allocator = std.heap.c_allocator;
        const generated_url = if (child.url == null)
            std.fmt.allocPrint(allocator, "/{s}/{s}", .{ section.id, child.id }) catch return
        else
            null;
        defer if (generated_url) |url| allocator.free(url);

        const url = child.url orelse generated_url.?;
        const js = javascript.buildNavigationScript(allocator, url) catch return;
        defer allocator.free(js);

        const js_str = createNSString(js);
        _ = msgSend2(sidebar_state.webview, "evaluateJavaScript:completionHandler:", js_str, @as(?*anyopaque, null));

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Navigate: section={s}, item={s}\n", .{ section.id, child.id });
    };
}

// NSOutlineViewDelegate: shouldSelectItem - Prevent section headers from being selected
fn sidebarShouldSelectItem(
    _: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    item: objc.id,
) callconv(.c) bool {
    if (item == null) return false;

    // Section headers (group items) should not be selectable
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    if (@intFromPtr(isSection) != 0) {
        return false; // Don't allow selection of section headers
    }

    return true; // Allow selection of regular items
}

// NSOutlineViewDelegate: viewForTableColumn:item
fn sidebarViewForItem(
    data_source: objc.id,
    _: objc.SEL,
    outlineView: objc.id,
    _: objc.id, // tableColumn
    item: objc.id,
) callconv(.c) objc.id {
    const NSTableCellView = getClass("NSTableCellView");
    const NSTextField = getClass("NSTextField");
    const NSImageView = getClass("NSImageView");
    const NSImage = getClass("NSImage");

    // Determine if this is a section or item
    const isSection = msgSend1(item, "respondsToSelector:", sel("isSection"));
    const isSectionItem = @intFromPtr(isSection) != 0;

    // Get the appropriate identifier
    const identifier = if (isSectionItem) createNSString("HeaderCell") else createNSString("DataCell");

    // Try to reuse a cell
    var cellView = msgSend2(outlineView, "makeViewWithIdentifier:owner:", identifier, @as(?*anyopaque, null));

    if (cellView == null) {
        // Create new cell view
        const cellFrame = NSRect{
            .origin = .{ .x = 0, .y = 0 },
            .size = .{ .width = 200, .height = 24 },
        };

        const cellAlloc = msgSend0(NSTableCellView, "alloc");
        cellView = msgSend1Rect(cellAlloc, "initWithFrame:", cellFrame);
        _ = msgSend1(cellView, "setIdentifier:", identifier);

        // Create text field with proper frame
        const textX: f64 = if (isSectionItem) 4.0 else 28.0; // Offset for icon
        const textFrame = NSRect{
            .origin = .{ .x = textX, .y = 2 },
            .size = .{ .width = 200 - textX - 4, .height = 20 },
        };

        const textField = msgSend1Rect(msgSend0(NSTextField, "alloc"), "initWithFrame:", textFrame);
        _ = msgSend1(textField, "setBezeled:", @as(c_int, 0));
        _ = msgSend1(textField, "setDrawsBackground:", @as(c_int, 0));
        _ = msgSend1(textField, "setEditable:", @as(c_int, 0));
        _ = msgSend1(textField, "setSelectable:", @as(c_int, 0));
        _ = msgSend1(textField, "setLineBreakMode:", @as(c_long, 4)); // NSLineBreakByTruncatingTail

        if (isSectionItem) {
            // Section header style - uppercase, smaller, muted light color
            const font = msgSend1(getClass("NSFont"), "boldSystemFontOfSize:", @as(f64, 11.0));
            _ = msgSend1(textField, "setFont:", font);
            // Light gray for section headers on dark background
            const sectionColor = msgSend4(getClass("NSColor"), "colorWithRed:green:blue:alpha:", @as(f64, 0.6), @as(f64, 0.6), @as(f64, 0.7), @as(f64, 1.0));
            _ = msgSend1(textField, "setTextColor:", sectionColor);
        } else {
            // Regular item style - WHITE text on dark background
            const font = msgSend1(getClass("NSFont"), "systemFontOfSize:", @as(f64, 13.0));
            _ = msgSend1(textField, "setFont:", font);
            const whiteColor = msgSend0(getClass("NSColor"), "whiteColor");
            _ = msgSend1(textField, "setTextColor:", whiteColor);
        }

        _ = msgSend1(cellView, "setTextField:", textField);
        _ = msgSend1(cellView, "addSubview:", textField);

        // Create image view for icons (only for non-section items)
        if (!isSectionItem) {
            const imageFrame = NSRect{
                .origin = .{ .x = 4, .y = 2 },
                .size = .{ .width = 20, .height = 20 },
            };
            const imageView = msgSend1Rect(msgSend0(NSImageView, "alloc"), "initWithFrame:", imageFrame);
            _ = msgSend1(cellView, "setImageView:", imageView);
            _ = msgSend1(cellView, "addSubview:", imageView);
        }

        // Set autoresizing
        msgSendVoid1(textField, "setAutoresizingMask:", @as(c_ulong, 2)); // Width flexible
    }

    // Get the text field and set the text
    const textField = msgSend0(cellView, "textField");
    const sections = getSidebarSections(associatedLegacySidebarState(data_source));

    // Always set text color (in case cell is reused from different type)
    if (isSectionItem) {
        // Section header - light gray text
        const sectionColor = msgSend4(getClass("NSColor"), "colorWithRed:green:blue:alpha:", @as(f64, 0.6), @as(f64, 0.6), @as(f64, 0.7), @as(f64, 1.0));
        const font = msgSend1(getClass("NSFont"), "boldSystemFontOfSize:", @as(f64, 11.0));

        const section_idx: usize = @intCast(msgSendULong(item, "sectionIndex"));
        if (section_idx < sections.len) {
            const section = &sections[section_idx];

            // Set font first
            _ = msgSend1(textField, "setFont:", font);

            // Set string value
            _ = msgSend1(textField, "setStringValue:", createNSString(section.title));

            // Force text color using multiple methods to ensure it sticks
            _ = msgSend1(textField, "setTextColor:", sectionColor);

            // Also try KVC which might bypass system overrides
            _ = msgSend2(textField, "setValue:forKey:", sectionColor, createNSString("textColor"));
        }
    } else {
        // Regular item - white text
        const whiteColor = msgSend0(getClass("NSColor"), "whiteColor");
        _ = msgSend1(textField, "setTextColor:", whiteColor);
        const font = msgSend1(getClass("NSFont"), "systemFontOfSize:", @as(f64, 13.0));
        _ = msgSend1(textField, "setFont:", font);
        const isItem = msgSend1(item, "respondsToSelector:", sel("itemIndex"));
        if (@intFromPtr(isItem) != 0) {
            const section_idx: usize = @intCast(msgSendULong(item, "sectionIndex"));
            const item_idx: usize = @intCast(msgSendULong(item, "itemIndex"));

            if (section_idx < sections.len) {
                const section = &sections[section_idx];
                if (item_idx < section.items.len) {
                    const child = &section.items[item_idx];
                    _ = msgSend1(textField, "setStringValue:", createNSString(child.label));

                    // Set the icon using SF Symbols
                    const imageView = msgSend0(cellView, "imageView");
                    if (imageView != null) {
                        const symbolName = createNSString(child.icon);
                        const image = msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", symbolName, @as(?*anyopaque, null));
                        if (image != null) {
                            _ = msgSend1(imageView, "setImage:", image);

                            // Apply tint color - use custom color or default to white
                            if (child.tint_color) |tint_hex| {
                                if (createColorFromHex(tint_hex)) |tintColor| {
                                    _ = msgSend1(imageView, "setContentTintColor:", tintColor);
                                }
                            } else {
                                // Default to white/light color for icons on dark background
                                const defaultIconColor = msgSend4(getClass("NSColor"), "colorWithRed:green:blue:alpha:", @as(f64, 0.85), @as(f64, 0.85), @as(f64, 0.9), @as(f64, 1.0));
                                _ = msgSend1(imageView, "setContentTintColor:", defaultIconColor);
                            }
                        }
                    }
                }
            }
        }
    }

    return cellView;
}

// Custom row view class for Finder-style selection
var sidebarRowViewClass: objc.Class = null;

fn getSidebarRowViewClass() objc.Class {
    if (sidebarRowViewClass != null) return sidebarRowViewClass;

    const NSTableRowView = getClass("NSTableRowView");
    sidebarRowViewClass = objc.objc_allocateClassPair(NSTableRowView, "CraftSidebarRowView", 0);

    if (sidebarRowViewClass == null) {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Failed to create CraftSidebarRowView class\n", .{});
        return NSTableRowView;
    }

    // Override drawSelectionInRect: to draw custom selection
    _ = objc.class_addMethod(
        sidebarRowViewClass,
        sel("drawSelectionInRect:"),
        @ptrCast(@constCast(&rowViewDrawSelection)),
        "v@:{CGRect=dddd}",
    );

    // Override isEmphasized to return NO for subtle selection
    _ = objc.class_addMethod(
        sidebarRowViewClass,
        sel("isEmphasized"),
        @ptrCast(@constCast(&rowViewIsEmphasized)),
        "B@:",
    );

    // Override drawBackgroundInRect: to make row backgrounds transparent
    _ = objc.class_addMethod(
        sidebarRowViewClass,
        sel("drawBackgroundInRect:"),
        @ptrCast(@constCast(&rowViewDrawBackground)),
        "v@:{CGRect=dddd}",
    );

    objc.objc_registerClassPair(sidebarRowViewClass);
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Custom row view class registered\n", .{});

    return sidebarRowViewClass;
}

// Custom drawing for selection - Finder-style subtle gray pill
fn rowViewDrawSelection(
    self: objc.id,
    _: objc.SEL,
    dirtyRect: NSRect,
) callconv(.c) void {
    _ = dirtyRect;

    // Only draw if selected
    const isSelected = msgSendBool(self, "isSelected");
    if (!isSelected) return;

    // Get the bounds
    const bounds = msgSendRect(self, "bounds");

    // Create an inset rounded rect for the selection - macOS Tahoe style
    // More horizontal padding for narrower pill appearance
    const horizontal_inset: f64 = 8.0; // Left/right padding
    const vertical_inset: f64 = 2.0; // Top/bottom padding
    const selectionRect = NSRect{
        .origin = .{ .x = horizontal_inset, .y = vertical_inset },
        .size = .{ .width = bounds.size.width - (horizontal_inset * 2), .height = bounds.size.height - (vertical_inset * 2) },
    };

    // Create NSBezierPath for rounded rect
    const NSBezierPath = getClass("NSBezierPath");
    const cornerRadius: f64 = 6.0;
    const path = msgSendRect2Double(NSBezierPath, "bezierPathWithRoundedRect:xRadius:yRadius:", selectionRect, cornerRadius, cornerRadius);

    // Set the fill color - subtle gray like Finder
    // Light mode: rgba(0, 0, 0, 0.06), Dark mode: rgba(255, 255, 255, 0.10)
    const NSColor = getClass("NSColor");

    // Use a color that works for both light and dark mode
    // This creates a subtle selection similar to Finder
    const fillColor = msgSend2(NSColor, "colorWithWhite:alpha:", @as(f64, 0.5), @as(f64, 0.12));

    _ = msgSend0(fillColor, "setFill");
    _ = msgSend0(path, "fill");
}

// Return NO for isEmphasized to get the subtle (non-key window) selection style
fn rowViewIsEmphasized(
    _: objc.id,
    _: objc.SEL,
) callconv(.c) bool {
    return false;
}

// Draw transparent background for row views
fn rowViewDrawBackground(
    _: objc.id,
    _: objc.SEL,
    _: NSRect,
) callconv(.c) void {
    // Do nothing - let the container background show through
}

// NSOutlineViewDelegate: rowViewForItem - Return custom row view
fn sidebarRowViewForItem(
    _: objc.id,
    _: objc.SEL,
    _: objc.id, // outlineView
    _: objc.id, // item
) callconv(.c) objc.id {
    const rowViewClass = getSidebarRowViewClass();
    const rowView = msgSend0(msgSend0(rowViewClass, "alloc"), "init");
    return rowView;
}

// Global class for section wrappers
var sidebarSectionWrapperClass: objc.Class = null;
var sidebarItemWrapperClass: objc.Class = null;

// Create a wrapper object for a section
fn createSectionWrapper(section_idx: usize) objc.id {
    if (sidebarSectionWrapperClass == null) {
        const NSObject = getClass("NSObject");
        sidebarSectionWrapperClass = objc.objc_allocateClassPair(NSObject, "CraftSidebarSectionWrapper", 0);

        // Add isSection method that returns YES
        _ = objc.class_addMethod(
            sidebarSectionWrapperClass,
            sel("isSection"),
            @ptrCast(@constCast(&wrapperIsSection)),
            "B@:",
        );

        // Add sectionIndex method
        _ = objc.class_addMethod(
            sidebarSectionWrapperClass,
            sel("sectionIndex"),
            @ptrCast(@constCast(&wrapperSectionIndex)),
            "L@:",
        );

        // Add ivar to store section index
        _ = objc.class_addIvar(sidebarSectionWrapperClass, "_sectionIdx", @sizeOf(usize), @alignOf(usize), "L");

        objc.objc_registerClassPair(sidebarSectionWrapperClass);
    }

    const instance = msgSend0(msgSend0(sidebarSectionWrapperClass, "alloc"), "init");

    // Store the section index using associated objects (simpler than ivar)
    const key = @as(*const anyopaque, @ptrCast(&sidebarSectionWrapperClass));
    const NSNumber = getClass("NSNumber");
    const idx_num = msgSend1(NSNumber, "numberWithUnsignedLong:", @as(c_ulong, section_idx));
    objc.objc_setAssociatedObject(instance, key, idx_num, objc.OBJC_ASSOCIATION_RETAIN);

    return instance;
}

// Create a wrapper object for an item
fn createItemWrapper(section_idx: usize, item_idx: usize) objc.id {
    if (sidebarItemWrapperClass == null) {
        const NSObject = getClass("NSObject");
        sidebarItemWrapperClass = objc.objc_allocateClassPair(NSObject, "CraftSidebarItemWrapper", 0);

        // Add itemIndex method
        _ = objc.class_addMethod(
            sidebarItemWrapperClass,
            sel("itemIndex"),
            @ptrCast(@constCast(&wrapperItemIndex)),
            "L@:",
        );

        // Add sectionIndex method
        _ = objc.class_addMethod(
            sidebarItemWrapperClass,
            sel("sectionIndex"),
            @ptrCast(@constCast(&wrapperItemSectionIndex)),
            "L@:",
        );

        objc.objc_registerClassPair(sidebarItemWrapperClass);
    }

    const instance = msgSend0(msgSend0(sidebarItemWrapperClass, "alloc"), "init");

    // Store indices using associated objects
    const section_key = @as(*const anyopaque, @ptrCast(&sidebarItemWrapperClass));
    const item_key = @as(*const anyopaque, @ptrFromInt(@intFromPtr(section_key) + 1));

    const NSNumber = getClass("NSNumber");
    const section_num = msgSend1(NSNumber, "numberWithUnsignedLong:", @as(c_ulong, section_idx));
    const item_num = msgSend1(NSNumber, "numberWithUnsignedLong:", @as(c_ulong, item_idx));

    objc.objc_setAssociatedObject(instance, section_key, section_num, objc.OBJC_ASSOCIATION_RETAIN);
    objc.objc_setAssociatedObject(instance, item_key, item_num, objc.OBJC_ASSOCIATION_RETAIN);

    return instance;
}

// Wrapper methods
fn wrapperIsSection(_: objc.id, _: objc.SEL) callconv(.c) bool {
    return true;
}

fn wrapperSectionIndex(self: objc.id, _: objc.SEL) callconv(.c) c_ulong {
    const key = @as(*const anyopaque, @ptrCast(&sidebarSectionWrapperClass));
    const num = objc.objc_getAssociatedObject(self, key);
    if (num == null) return 0;
    return msgSendULong(num, "unsignedLongValue");
}

fn wrapperItemIndex(self: objc.id, _: objc.SEL) callconv(.c) c_ulong {
    const section_key = @as(*const anyopaque, @ptrCast(&sidebarItemWrapperClass));
    const item_key = @as(*const anyopaque, @ptrFromInt(@intFromPtr(section_key) + 1));
    const num = objc.objc_getAssociatedObject(self, item_key);
    if (num == null) return 0;
    return msgSendULong(num, "unsignedLongValue");
}

fn wrapperItemSectionIndex(self: objc.id, _: objc.SEL) callconv(.c) c_ulong {
    const section_key = @as(*const anyopaque, @ptrCast(&sidebarItemWrapperClass));
    const num = objc.objc_getAssociatedObject(self, section_key);
    if (num == null) return 0;
    return msgSendULong(num, "unsignedLongValue");
}

/// Create a window with a native macOS sidebar (Finder-style)
/// This uses NSSplitViewController, NSVisualEffectView, and NSOutlineView
pub fn createWindowWithSidebar(
    title: []const u8,
    width: u32,
    height: u32,
    html: []const u8,
    sidebar_width: u32,
    sidebar_config_json: ?[]const u8,
    style: WindowStyle,
) !objc.id {
    try validateWebContentStyle(style);
    const NSApplication = getClass("NSApplication");
    const NSWindow = getClass("NSWindow");
    const NSString = getClass("NSString");
    const NSSplitViewController = getClass("NSSplitViewController");
    const NSSplitViewItem = getClass("NSSplitViewItem");
    const NSViewController = getClass("NSViewController");
    const NSScrollView = getClass("NSScrollView");
    const NSOutlineView = getClass("NSOutlineView");
    const NSTableColumn = getClass("NSTableColumn");
    const WKWebView = getClass("WKWebView");
    const WKWebViewConfiguration = getClass("WKWebViewConfiguration");
    const WKPreferences = getClass("WKPreferences");
    const WKUserContentController = getClass("WKUserContentController");

    _ = NSApplication;
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Creating window with native macOS sidebar...\n", .{});

    // Create window frame
    const frame = NSRect{
        .origin = .{
            .x = if (style.x) |x| @as(f64, @floatFromInt(x)) else 200,
            .y = if (style.y) |y| @as(f64, @floatFromInt(y)) else 200,
        },
        .size = .{ .width = @as(f64, @floatFromInt(width)), .height = @as(f64, @floatFromInt(height)) },
    };

    // Style mask with full-size content view for proper toolbar integration
    var styleMask: c_ulong = 1 | 2 | 4 | 8; // Titled, Closable, Miniaturizable, Resizable
    styleMask |= 32768; // NSWindowStyleMaskFullSizeContentView

    const backing: c_ulong = 2;
    const defer_flag: bool = false;

    // Create window
    const window_alloc = msgSend0(NSWindow, "alloc");
    const window = msgSend4(window_alloc, "initWithContentRect:styleMask:backing:defer:", frame, styleMask, backing, defer_flag);
    if (window == null) return error.WindowCreationFailed;
    errdefer destroyWindow(window);
    try keepWindowAfterClose(window);
    const sidebar_state = legacySidebarState(window, true) orelse return error.TooManyWindows;
    if (sidebar_config_json) |json| {
        parseSidebarConfig(sidebar_state, json) catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeSidebar] Failed to parse sidebar config: {}\n", .{err});
        };
    }

    // Set window title
    const title_cstr = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, title);
    defer std.heap.c_allocator.free(title_cstr);
    const title_str = msgSend1(msgSend0(NSString, "alloc"), "initWithUTF8String:", title_cstr.ptr);
    defer msgSendVoid0(title_str, "release");
    _ = msgSend1(window, "setTitle:", title_str);

    // Configure for native sidebar appearance
    _ = msgSend1(window, "setTitlebarAppearsTransparent:", @as(c_int, 1));
    _ = msgSend1(window, "setTitleVisibility:", @as(c_int, 1)); // NSWindowTitleHidden = 1

    // Configure window for native sidebar appearance
    _ = msgSend1(window, "setHasShadow:", @as(c_int, 1));
    // Set titlebar separator style to none so sidebar extends into titlebar
    _ = msgSend1(window, "setTitlebarSeparatorStyle:", @as(c_long, 0)); // NSTitlebarSeparatorStyleNone = 0

    // Apply dark mode appearance FIRST so sidebar inherits it
    // Use vibrant appearance for proper sidebar vibrancy
    const NSAppearance = getClass("NSAppearance");
    const is_dark = switch (sidebar_state.material_scheme) {
        .light => false,
        .dark => true,
        .system => if (style.dark_mode) |dm| dm else false,
    };
    const appearanceName = if (is_dark)
        createNSString("NSAppearanceNameVibrantDark")
    else
        createNSString("NSAppearanceNameVibrantLight");
    const appearance = msgSend1(NSAppearance, "appearanceNamed:", appearanceName);
    if (appearance != null) {
        _ = msgSend1(window, "setAppearance:", appearance);
    }

    // Create NSToolbar - this is REQUIRED for traffic lights to appear in sidebar
    const NSToolbar = getClass("NSToolbar");
    const toolbar_id = createNSString("MainToolbar");
    const toolbar_alloc = msgSend0(NSToolbar, "alloc");
    const toolbar = msgSend1(toolbar_alloc, "initWithIdentifier:", toolbar_id);
    _ = msgSend1(toolbar, "setShowsBaselineSeparator:", @as(c_int, 0));
    _ = msgSend1(window, "setToolbar:", toolbar);
    _ = msgSend1(window, "setToolbarStyle:", @as(c_long, 3)); // NSWindowToolbarStyleUnifiedCompact = 3

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Window created with toolbar for traffic lights\n", .{});

    // ========================================
    // Create NSSplitViewController
    // ========================================
    const splitVC_alloc = msgSend0(NSSplitViewController, "alloc");
    const splitVC = msgSend0(splitVC_alloc, "init");

    // ========================================
    // Create Sidebar View Controller
    // ========================================

    const sidebarFrame = NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = @as(f64, @floatFromInt(sidebar_width)), .height = @as(f64, @floatFromInt(height)) },
    };

    // Create NSScrollView for the outline view
    // Let the source list style handle the sidebar appearance
    const scrollView_alloc = msgSend0(NSScrollView, "alloc");
    const scrollView = msgSend1Rect(scrollView_alloc, "initWithFrame:", sidebarFrame);
    _ = msgSend1(scrollView, "setHasVerticalScroller:", @as(c_int, 1));
    _ = msgSend1(scrollView, "setHasHorizontalScroller:", @as(c_int, 0));
    _ = msgSend1(scrollView, "setAutohidesScrollers:", @as(c_int, 1));
    _ = msgSend1(scrollView, "setBorderType:", @as(c_long, 0)); // NSNoBorder = 0
    // Let the native material view draw the sidebar background.
    _ = msgSend1(scrollView, "setDrawsBackground:", @as(c_int, 0));
    _ = msgSend1(scrollView, "setBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));
    msgSendVoid1(scrollView, "setAutoresizingMask:", @as(c_ulong, 2 | 16)); // Width + Height

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Created NSScrollView for sidebar\n", .{});

    // Create NSOutlineView with source list style
    const outlineView_alloc = msgSend0(NSOutlineView, "alloc");
    const outlineView = msgSend1Rect(outlineView_alloc, "initWithFrame:", sidebarFrame);

    // Configure source list style (NSTableViewStyleSourceList)
    // This style automatically participates in sidebar vibrancy
    _ = msgSend1(outlineView, "setStyle:", @as(c_long, 1)); // NSTableViewStyleSourceList = 1
    _ = msgSend1(outlineView, "setSelectionHighlightStyle:", @as(c_long, 1)); // NSTableViewSelectionHighlightStyleSourceList = 1
    _ = msgSend1(outlineView, "setRowSizeStyle:", @as(c_long, 2)); // NSTableViewRowSizeStyleDefault = 2
    _ = msgSend1(outlineView, "setFloatsGroupRows:", @as(c_int, 0)); // Disable floating to prevent first row special treatment
    _ = msgSend1(outlineView, "setIndentationPerLevel:", @as(f64, 13.0));
    _ = msgSend1(outlineView, "setHeaderView:", @as(?*anyopaque, null)); // No header

    // Let the source list style handle the background color naturally
    // The system will provide the appropriate sidebar appearance
    _ = msgSend1(outlineView, "setUsesAlternatingRowBackgroundColors:", @as(c_int, 0));
    _ = msgSend1(outlineView, "setBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));

    // Create table column
    const columnId = createNSString("SidebarColumn");
    const column_alloc = msgSend0(NSTableColumn, "alloc");
    const column = msgSend1(column_alloc, "initWithIdentifier:", columnId);
    _ = msgSend1(column, "setWidth:", @as(f64, @floatFromInt(sidebar_width - 20)));
    _ = msgSend1(outlineView, "addTableColumn:", column);
    _ = msgSend1(outlineView, "setOutlineTableColumn:", column);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Created NSOutlineView with source list style\n", .{});

    // Setup data source and delegate for the outline view
    const dataSource = try setupSidebarDataSource(sidebar_state);
    _ = msgSend1(outlineView, "setDataSource:", dataSource);
    _ = msgSend1(outlineView, "setDelegate:", dataSource);

    // Reload data and expand all sections
    _ = msgSend0(outlineView, "reloadData");

    // Expand all root items (sections)
    const numRows = msgSendNSInteger(outlineView, "numberOfRows");
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Number of rows after reload: {d}\n", .{numRows});

    // Expand root items
    var i: c_long = 0;
    while (i < numRows) : (i += 1) {
        const item = msgSend1(outlineView, "itemAtRow:", i);
        if (item != null) {
            _ = msgSend1(outlineView, "expandItem:", item);
        }
    }

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Data source configured with demo items\n", .{});

    // Set outline view as document view of scroll view
    _ = msgSend1(scrollView, "setDocumentView:", outlineView);

    // Create sidebar view controller with a real native material behind the outline view.
    const sidebarVC_alloc = msgSend0(NSViewController, "alloc");
    const sidebarVC = msgSend0(sidebarVC_alloc, "init");
    const sidebarMaterialView = createSidebarVisualEffectView(sidebarFrame, 0.0);
    if (sidebarMaterialView != null) {
        _ = msgSend1(sidebarMaterialView, "addSubview:", scrollView);
        _ = msgSend1(sidebarVC, "setView:", sidebarMaterialView);
    } else {
        _ = msgSend1(sidebarVC, "setView:", scrollView);
    }

    // Create sidebar split view item
    const sidebarItem = msgSend1(NSSplitViewItem, "sidebarWithViewController:", sidebarVC);
    _ = msgSend1(sidebarItem, "setCanCollapse:", @as(c_int, 0)); // Don't allow collapse initially
    _ = msgSend1(sidebarItem, "setMinimumThickness:", @as(f64, @floatFromInt(sidebar_width)));
    _ = msgSend1(sidebarItem, "setMaximumThickness:", @as(f64, 320.0));
    // Set holding priority to ensure sidebar doesn't shrink
    _ = msgSend1(sidebarItem, "setHoldingPriority:", @as(f32, 250.0));
    // Ensure sidebar is not collapsed
    _ = msgSend1(sidebarItem, "setCollapsed:", @as(c_int, 0));

    // Add sidebar to split view controller
    _ = msgSend1(splitVC, "addSplitViewItem:", sidebarItem);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
        std.debug.print("[NativeSidebar] Sidebar item added to split view controller\n", .{});
        std.debug.print("[NativeSidebar] Sidebar view controller configured\n", .{});
    }

    // ========================================
    // Create Content (WebView) View Controller
    // ========================================

    const contentFrame = NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = @as(f64, @floatFromInt(width - sidebar_width)), .height = @as(f64, @floatFromInt(height)) },
    };

    // Create WebView configuration
    const config_alloc = msgSend0(WKWebViewConfiguration, "alloc");
    const config = msgSend0(config_alloc, "init");
    defer msgSendVoid0(config, "release");

    const prefs_alloc = msgSend0(WKPreferences, "alloc");
    const prefs = msgSend0(prefs_alloc, "init");
    defer msgSendVoid0(prefs, "release");
    msgSendVoid1(prefs, "setJavaScriptEnabled:", true);
    enableElementFullscreen(prefs);

    _ = msgSend1(config, "setPreferences:", prefs);

    // Set up user content controller
    const userContentController = msgSend0(msgSend0(WKUserContentController, "alloc"), "init");
    defer msgSendVoid0(userContentController, "release");
    setupScriptMessageHandler(userContentController) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Failed to setup message handler: {}\n", .{err});
    };
    // A sidebar window always takes the full bridge, the bootstrap and the
    // native UI surface — it has a native sidebar to drive by definition.
    injectCraftScripts(userContentController, .{
        .full_bridge = true,
        .sidebar_bootstrap = true,
        .native_ui = true,
        .window_controls = measureWindowChrome(window, null, false),
    });
    _ = msgSend1(config, "setUserContentController:", userContentController);

    // Create WKWebView
    const webview_alloc = msgSend0(WKWebView, "alloc");
    const webview = msgSend2(webview_alloc, "initWithFrame:configuration:", contentFrame, config);
    defer msgSendVoid0(webview, "release");
    if (style.dev_tools) setWebViewInspectable(webview);
    if (supportsTransparentWebContent()) {
        makeWindowTranslucent(window);
        try makeWebViewTransparent(webview);
    }

    // Setup UI delegate
    setupUIDelegate(webview) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Media] Failed to setup UI delegate: {}\n", .{err});
    };

    // The HTML below is loaded against a localhost base URL, and anything it
    // fetches over HTTPS gets the same treatment as a directly loaded URL.
    setupNavigationDelegate(webview) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Nav] Failed to setup navigation delegate: {}\n", .{err});
    };

    // HTML loads unmodified — the scripts are user scripts on the controller.
    const html_cstr = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, html);
    defer std.heap.c_allocator.free(html_cstr);
    const html_str = msgSend1(msgSend0(NSString, "alloc"), "initWithUTF8String:", html_cstr.ptr);
    defer msgSendVoid0(html_str, "release");
    const base_url_string = createNSString("http://localhost/");
    const base_url = msgSend1(getClass("NSURL"), "URLWithString:", base_url_string);
    rememberContent(webview, .{ .html = .{ .string = html_str, .base_url = base_url } });
    _ = msgSend2(webview, "loadHTMLString:baseURL:", html_str, base_url);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] WebView created and HTML loaded\n", .{});

    // Store WebView reference for sidebar events
    sidebar_state.webview = webview;

    // Create content view controller with WebView
    const contentVC_alloc = msgSend0(NSViewController, "alloc");
    const contentVC = msgSend0(contentVC_alloc, "init");
    defer msgSendVoid0(contentVC, "release");
    _ = msgSend1(contentVC, "setView:", webview);

    // Create content split view item
    const contentItem = msgSend1(NSSplitViewItem, "contentListWithViewController:", contentVC);
    _ = msgSend1(splitVC, "addSplitViewItem:", contentItem);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Content view controller configured\n", .{});

    // ========================================
    // Set split view controller as window's content
    // ========================================

    _ = msgSend1(window, "setContentViewController:", splitVC);

    // Configure the NSSplitView divider style
    const splitView = msgSend0(splitVC, "splitView");
    if (splitView != null) {
        _ = msgSend1(splitView, "setDividerStyle:", @as(c_long, 1)); // NSSplitViewDividerStyleThin = 1
    }

    // Dark mode already applied at the start with vibrant appearance

    // Center window
    if (style.x == null or style.y == null) {
        msgSendVoid0(window, "center");
    }

    if (style.frame_autosave) |name| applyFrameAutosave(window, name);

    // Store references
    if (webview) |wv| {
        setGlobalWebView(wv);
        const tray_menu = @import("tray_menu.zig");
        tray_menu.setGlobalWebView(wv);
        if (window) |win| {
            tray_menu.setGlobalWindow(win);
        }
    }

    // Setup bridge handlers
    setupBridgeHandlers(std.heap.c_allocator, null, window) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Failed to setup bridge handlers: {}\n", .{err});
    };

    observeWindowChrome(window);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] ✓ Window with native sidebar created successfully\n", .{});

    return window;
}

/// Default fallback sidebar HTML (used when no config is provided or on parse error)
const default_sidebar_html =
    \\<!DOCTYPE html>
    \\<html>
    \\<head>
    \\<meta charset="UTF-8">
    \\<style>
    \\* { margin: 0; padding: 0; box-sizing: border-box; }
    \\body {
    \\  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif;
    \\  background: linear-gradient(135deg, #1a1a2e 0%, #16213e 50%, #0f0f23 100%);
    \\  color: #fff;
    \\  height: 100vh;
    \\  overflow-y: auto;
    \\  padding: 60px 12px 12px 12px;
    \\  -webkit-user-select: none;
    \\  user-select: none;
    \\}
    \\.section { margin-bottom: 24px; }
    \\.section-title {
    \\  font-size: 11px;
    \\  font-weight: 600;
    \\  color: rgba(255,255,255,0.5);
    \\  text-transform: uppercase;
    \\  letter-spacing: 0.5px;
    \\  padding: 0 8px 8px 8px;
    \\}
    \\.item {
    \\  display: flex;
    \\  align-items: center;
    \\  gap: 10px;
    \\  padding: 8px 12px;
    \\  border-radius: 8px;
    \\  cursor: pointer;
    \\  font-size: 13px;
    \\  color: rgba(255,255,255,0.85);
    \\}
    \\.item:hover { background: rgba(255,255,255,0.08); }
    \\.item.selected { background: rgba(139, 92, 246, 0.25); }
    \\.item-icon {
    \\  width: 20px;
    \\  height: 20px;
    \\  display: flex;
    \\  align-items: center;
    \\  justify-content: center;
    \\  font-size: 14px;
    \\}
    \\.badge {
    \\  margin-left: auto;
    \\  background: rgba(139, 92, 246, 0.6);
    \\  padding: 2px 8px;
    \\  border-radius: 10px;
    \\  font-size: 11px;
    \\  font-weight: 500;
    \\}
    \\</style>
    \\</head>
    \\<body>
    \\<div class="section">
    \\  <div class="section-title">Inbox</div>
    \\  <div class="item selected"><span class="item-icon">📥</span>All Messages<span class="badge">68</span></div>
    \\  <div class="item"><span class="item-icon">📧</span>Unread<span class="badge">21</span></div>
    \\  <div class="item"><span class="item-icon">@</span>Mentions<span class="badge">3</span></div>
    \\  <div class="item"><span class="item-icon">📌</span>Pinned</div>
    \\</div>
    \\<div class="section">
    \\  <div class="section-title">Platforms</div>
    \\  <div class="item"><span class="item-icon">💬</span>iMessage<span class="badge">4</span></div>
    \\  <div class="item"><span class="item-icon">📱</span>WhatsApp</div>
    \\  <div class="item"><span class="item-icon">#</span>Slack<span class="badge">12</span></div>
    \\  <div class="item"><span class="item-icon">🎮</span>Discord<span class="badge">5</span></div>
    \\  <div class="item"><span class="item-icon">✈️</span>Telegram<span class="badge">47</span></div>
    \\  <div class="item"><span class="item-icon">🛡️</span>Signal</div>
    \\</div>
    \\<div class="section">
    \\  <div class="section-title">Channels</div>
    \\  <div class="item"><span class="item-icon">#</span>Design Team</div>
    \\  <div class="item"><span class="item-icon">#</span>General</div>
    \\  <div class="item"><span class="item-icon">#</span>Gaming Squad</div>
    \\</div>
    \\</body>
    \\</html>
;

/// Escape a string for safe inclusion in HTML content.
/// Replaces &, <, >, ", and ' with their HTML entity equivalents.
fn appendHtmlEscaped(list: *std.ArrayList(u8), allocator: std.mem.Allocator, input: []const u8) !void {
    for (input) |c| {
        switch (c) {
            '&' => try list.appendSlice(allocator, "&amp;"),
            '<' => try list.appendSlice(allocator, "&lt;"),
            '>' => try list.appendSlice(allocator, "&gt;"),
            '"' => try list.appendSlice(allocator, "&quot;"),
            '\'' => try list.appendSlice(allocator, "&#39;"),
            else => try list.append(allocator, c),
        }
    }
}

/// Map well-known SF Symbol names to emoji fallbacks for web rendering.
/// Returns null if no known mapping exists (caller should use a generic fallback).
fn sfSymbolToEmoji(icon: []const u8) ?[]const u8 {
    const mappings = [_]struct { name: []const u8, emoji: []const u8 }{
        .{ .name = "house", .emoji = "\xF0\x9F\x8F\xA0" },
        .{ .name = "house.fill", .emoji = "\xF0\x9F\x8F\xA0" },
        .{ .name = "folder", .emoji = "\xF0\x9F\x93\x81" },
        .{ .name = "folder.fill", .emoji = "\xF0\x9F\x93\x81" },
        .{ .name = "doc", .emoji = "\xF0\x9F\x93\x84" },
        .{ .name = "doc.fill", .emoji = "\xF0\x9F\x93\x84" },
        .{ .name = "star", .emoji = "\xE2\xAD\x90" },
        .{ .name = "star.fill", .emoji = "\xE2\xAD\x90" },
        .{ .name = "heart", .emoji = "\xE2\x9D\xA4\xEF\xB8\x8F" },
        .{ .name = "heart.fill", .emoji = "\xE2\x9D\xA4\xEF\xB8\x8F" },
        .{ .name = "gear", .emoji = "\xE2\x9A\x99\xEF\xB8\x8F" },
        .{ .name = "gearshape", .emoji = "\xE2\x9A\x99\xEF\xB8\x8F" },
        .{ .name = "gearshape.fill", .emoji = "\xE2\x9A\x99\xEF\xB8\x8F" },
        .{ .name = "magnifyingglass", .emoji = "\xF0\x9F\x94\x8D" },
        .{ .name = "bell", .emoji = "\xF0\x9F\x94\x94" },
        .{ .name = "bell.fill", .emoji = "\xF0\x9F\x94\x94" },
        .{ .name = "envelope", .emoji = "\xE2\x9C\x89\xEF\xB8\x8F" },
        .{ .name = "envelope.fill", .emoji = "\xE2\x9C\x89\xEF\xB8\x8F" },
        .{ .name = "paperplane", .emoji = "\xF0\x9F\x93\xA8" },
        .{ .name = "paperplane.fill", .emoji = "\xF0\x9F\x93\xA8" },
        .{ .name = "trash", .emoji = "\xF0\x9F\x97\x91\xEF\xB8\x8F" },
        .{ .name = "trash.fill", .emoji = "\xF0\x9F\x97\x91\xEF\xB8\x8F" },
        .{ .name = "tray", .emoji = "\xF0\x9F\x93\xA5" },
        .{ .name = "tray.fill", .emoji = "\xF0\x9F\x93\xA5" },
        .{ .name = "person", .emoji = "\xF0\x9F\x91\xA4" },
        .{ .name = "person.fill", .emoji = "\xF0\x9F\x91\xA4" },
        .{ .name = "person.2", .emoji = "\xF0\x9F\x91\xA5" },
        .{ .name = "person.2.fill", .emoji = "\xF0\x9F\x91\xA5" },
        .{ .name = "message", .emoji = "\xF0\x9F\x92\xAC" },
        .{ .name = "message.fill", .emoji = "\xF0\x9F\x92\xAC" },
        .{ .name = "bubble.left", .emoji = "\xF0\x9F\x92\xAC" },
        .{ .name = "bubble.left.fill", .emoji = "\xF0\x9F\x92\xAC" },
        .{ .name = "photo", .emoji = "\xF0\x9F\x96\xBC\xEF\xB8\x8F" },
        .{ .name = "photo.fill", .emoji = "\xF0\x9F\x96\xBC\xEF\xB8\x8F" },
        .{ .name = "music.note", .emoji = "\xF0\x9F\x8E\xB5" },
        .{ .name = "film", .emoji = "\xF0\x9F\x8E\xAC" },
        .{ .name = "book", .emoji = "\xF0\x9F\x93\x96" },
        .{ .name = "book.fill", .emoji = "\xF0\x9F\x93\x96" },
        .{ .name = "bookmark", .emoji = "\xF0\x9F\x94\x96" },
        .{ .name = "bookmark.fill", .emoji = "\xF0\x9F\x94\x96" },
        .{ .name = "tag", .emoji = "\xF0\x9F\x8F\xB7\xEF\xB8\x8F" },
        .{ .name = "tag.fill", .emoji = "\xF0\x9F\x8F\xB7\xEF\xB8\x8F" },
        .{ .name = "clock", .emoji = "\xF0\x9F\x95\x90" },
        .{ .name = "clock.fill", .emoji = "\xF0\x9F\x95\x90" },
        .{ .name = "calendar", .emoji = "\xF0\x9F\x93\x85" },
        .{ .name = "mappin", .emoji = "\xF0\x9F\x93\x8D" },
        .{ .name = "map", .emoji = "\xF0\x9F\x97\xBA\xEF\xB8\x8F" },
        .{ .name = "link", .emoji = "\xF0\x9F\x94\x97" },
        .{ .name = "pin", .emoji = "\xF0\x9F\x93\x8C" },
        .{ .name = "pin.fill", .emoji = "\xF0\x9F\x93\x8C" },
        .{ .name = "bolt", .emoji = "\xE2\x9A\xA1" },
        .{ .name = "bolt.fill", .emoji = "\xE2\x9A\xA1" },
        .{ .name = "circle.fill", .emoji = "\xE2\x97\x8F" },
        .{ .name = "arrow.down.circle", .emoji = "\xE2\xAC\x87\xEF\xB8\x8F" },
        .{ .name = "arrow.down.circle.fill", .emoji = "\xE2\xAC\x87\xEF\xB8\x8F" },
        .{ .name = "icloud", .emoji = "\xE2\x98\x81\xEF\xB8\x8F" },
        .{ .name = "externaldrive.fill.badge.icloud", .emoji = "\xE2\x98\x81\xEF\xB8\x8F" },
        .{ .name = "number", .emoji = "#" },
    };
    for (mappings) |entry| {
        if (std.mem.eql(u8, icon, entry.name)) return entry.emoji;
    }
    return null;
}

/// Generate HTML for the web-based sidebar.
/// If sidebar_config is provided (as a JSON string), parse it and generate dynamic HTML.
/// Falls back to default_sidebar_html on null config or parse errors.
fn generateSidebarHtml(allocator: std.mem.Allocator, sidebar_config: ?[]const u8) ![]const u8 {
    const config_json = sidebar_config orelse return default_sidebar_html;

    // Parse the JSON config
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, config_json, .{}) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[SidebarHTML] JSON parse error: {}, falling back to default\n", .{err});
        return default_sidebar_html;
    };
    defer parsed.deinit();
    const root = parsed.value;

    // Root must be an object with a "sections" array
    const root_obj = switch (root) {
        .object => |obj| obj,
        else => return default_sidebar_html,
    };

    const sections_val = root_obj.get("sections") orelse return default_sidebar_html;
    const sections_array = switch (sections_val) {
        .array => |arr| arr,
        else => return default_sidebar_html,
    };

    // Extract optional style configuration
    const style_obj = if (root_obj.get("style")) |s| switch (s) {
        .object => |obj| obj,
        else => null,
    } else null;

    const bg_color = if (style_obj) |s| if (s.get("backgroundColor")) |v| switch (v) {
        .string => |str| str,
        else => null,
    } else null else null;
    const text_color = if (style_obj) |s| if (s.get("textColor")) |v| switch (v) {
        .string => |str| str,
        else => null,
    } else null else null;
    const accent_color = if (style_obj) |s| if (s.get("accentColor")) |v| switch (v) {
        .string => |str| str,
        else => null,
    } else null else null;
    const hover_color = if (style_obj) |s| if (s.get("hoverColor")) |v| switch (v) {
        .string => |str| str,
        else => null,
    } else null else null;

    // Extract optional header
    const header_obj = if (root_obj.get("header")) |h| switch (h) {
        .object => |obj| obj,
        else => null,
    } else null;

    // Build the HTML dynamically using ArrayList
    var html = std.ArrayList(u8).init(allocator);
    errdefer html.deinit(allocator);

    // HTML preamble and CSS
    try html.appendSlice(allocator, "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"UTF-8\">\n<style>\n");
    try html.appendSlice(allocator, "* { margin: 0; padding: 0; box-sizing: border-box; }\n");

    // Body style - use config colors or sensible defaults
    try html.appendSlice(allocator, "body {\n");
    try html.appendSlice(allocator, "  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif;\n");
    try html.appendSlice(allocator, "  background: ");
    if (bg_color) |bg| {
        try appendHtmlEscaped(&html, allocator, bg);
    } else {
        try html.appendSlice(allocator, "linear-gradient(135deg, #1a1a2e 0%, #16213e 50%, #0f0f23 100%)");
    }
    try html.appendSlice(allocator, ";\n  color: ");
    if (text_color) |tc| {
        try appendHtmlEscaped(&html, allocator, tc);
    } else {
        try html.appendSlice(allocator, "#fff");
    }
    try html.appendSlice(allocator, ";\n  height: 100vh;\n  overflow-y: auto;\n  padding: 60px 12px 12px 12px;\n  -webkit-user-select: none;\n  user-select: none;\n}\n");

    // Section styles
    try html.appendSlice(allocator, ".section { margin-bottom: 24px; }\n");
    try html.appendSlice(allocator, ".section-title {\n  font-size: 11px;\n  font-weight: 600;\n  color: ");
    if (text_color) |tc| {
        try appendHtmlEscaped(&html, allocator, tc);
        // Approximate reduced opacity by appending hex alpha if it looks like a hex color
        if (tc.len > 0 and tc[0] == '#') {
            try html.appendSlice(allocator, "80");
        }
    } else {
        try html.appendSlice(allocator, "rgba(255,255,255,0.5)");
    }
    try html.appendSlice(allocator, ";\n  text-transform: uppercase;\n  letter-spacing: 0.5px;\n  padding: 0 8px 8px 8px;\n}\n");

    // Item styles
    try html.appendSlice(allocator, ".item {\n  display: flex;\n  align-items: center;\n  gap: 10px;\n  padding: 8px 12px;\n  border-radius: 8px;\n  cursor: pointer;\n  font-size: 13px;\n  color: ");
    if (text_color) |tc| {
        try appendHtmlEscaped(&html, allocator, tc);
    } else {
        try html.appendSlice(allocator, "rgba(255,255,255,0.85)");
    }
    try html.appendSlice(allocator, ";\n  transition: background 0.15s ease;\n}\n");

    // Hover style
    try html.appendSlice(allocator, ".item:hover { background: ");
    if (hover_color) |hc| {
        try appendHtmlEscaped(&html, allocator, hc);
    } else {
        try html.appendSlice(allocator, "rgba(255,255,255,0.08)");
    }
    try html.appendSlice(allocator, "; }\n");

    // Selected style
    try html.appendSlice(allocator, ".item.selected { background: ");
    if (accent_color) |ac| {
        try appendHtmlEscaped(&html, allocator, ac);
        if (ac.len > 0 and ac[0] == '#') {
            try html.appendSlice(allocator, "40");
        }
    } else {
        try html.appendSlice(allocator, "rgba(139, 92, 246, 0.25)");
    }
    try html.appendSlice(allocator, "; }\n");

    // Disabled style
    try html.appendSlice(allocator, ".item.disabled { opacity: 0.4; pointer-events: none; }\n");

    // Icon style
    try html.appendSlice(allocator, ".item-icon {\n  width: 20px;\n  height: 20px;\n  display: flex;\n  align-items: center;\n  justify-content: center;\n  font-size: 14px;\n}\n");

    // Badge style
    try html.appendSlice(allocator, ".badge {\n  margin-left: auto;\n  background: ");
    if (accent_color) |ac| {
        try appendHtmlEscaped(&html, allocator, ac);
        if (ac.len > 0 and ac[0] == '#') {
            try html.appendSlice(allocator, "99");
        }
    } else {
        try html.appendSlice(allocator, "rgba(139, 92, 246, 0.6)");
    }
    try html.appendSlice(allocator, ";\n  padding: 2px 8px;\n  border-radius: 10px;\n  font-size: 11px;\n  font-weight: 500;\n}\n");

    // Header styles
    try html.appendSlice(allocator, ".sidebar-header { padding: 0 8px 16px 8px; }\n");
    try html.appendSlice(allocator, ".sidebar-header-title { font-size: 15px; font-weight: 700; }\n");
    try html.appendSlice(allocator, ".sidebar-header-subtitle { font-size: 12px; opacity: 0.6; margin-top: 2px; }\n");

    try html.appendSlice(allocator, "</style>\n</head>\n<body>\n");

    // Render optional header
    if (header_obj) |hdr| {
        try html.appendSlice(allocator, "<div class=\"sidebar-header\">\n");
        if (hdr.get("title")) |t| {
            switch (t) {
                .string => |str| {
                    try html.appendSlice(allocator, "  <div class=\"sidebar-header-title\">");
                    try appendHtmlEscaped(&html, allocator, str);
                    try html.appendSlice(allocator, "</div>\n");
                },
                else => {},
            }
        }
        if (hdr.get("subtitle")) |t| {
            switch (t) {
                .string => |str| {
                    try html.appendSlice(allocator, "  <div class=\"sidebar-header-subtitle\">");
                    try appendHtmlEscaped(&html, allocator, str);
                    try html.appendSlice(allocator, "</div>\n");
                },
                else => {},
            }
        }
        try html.appendSlice(allocator, "</div>\n");
    }

    // Render each section
    for (sections_array.items) |section_val| {
        const section_obj = switch (section_val) {
            .object => |obj| obj,
            else => continue,
        };

        const section_title = if (section_obj.get("title")) |v| switch (v) {
            .string => |s| s,
            else => "Section",
        } else "Section";

        try html.appendSlice(allocator, "<div class=\"section\">\n");
        try html.appendSlice(allocator, "  <div class=\"section-title\">");
        try appendHtmlEscaped(&html, allocator, section_title);
        try html.appendSlice(allocator, "</div>\n");

        // Get items array
        const items_val = section_obj.get("items") orelse {
            try html.appendSlice(allocator, "</div>\n");
            continue;
        };
        const items_array = switch (items_val) {
            .array => |arr| arr,
            else => {
                try html.appendSlice(allocator, "</div>\n");
                continue;
            },
        };

        // Render each item
        for (items_array.items) |item_val| {
            const item_obj = switch (item_val) {
                .object => |obj| obj,
                else => continue,
            };

            const item_id = if (item_obj.get("id")) |v| switch (v) {
                .string => |s| s,
                else => "item",
            } else "item";

            const item_label = if (item_obj.get("label")) |v| switch (v) {
                .string => |s| s,
                else => "Item",
            } else "Item";

            const item_icon: ?[]const u8 = if (item_obj.get("icon")) |v| switch (v) {
                .string => |s| s,
                else => null,
            } else null;

            const item_badge: ?[]const u8 = if (item_obj.get("badge")) |v| switch (v) {
                .string => |s| s,
                .integer => |n| std.fmt.allocPrint(allocator, "{d}", .{n}) catch null,
                else => null,
            } else null;

            const item_selected: bool = if (item_obj.get("selected")) |v| switch (v) {
                .bool => |b| b,
                else => false,
            } else false;

            const item_disabled: bool = if (item_obj.get("disabled")) |v| switch (v) {
                .bool => |b| b,
                else => false,
            } else false;

            const item_tint: ?[]const u8 = if (item_obj.get("tintColor")) |v| switch (v) {
                .string => |s| s,
                else => null,
            } else null;

            // Build item element with CSS classes and data attribute
            try html.appendSlice(allocator, "  <div class=\"item");
            if (item_selected) try html.appendSlice(allocator, " selected");
            if (item_disabled) try html.appendSlice(allocator, " disabled");
            try html.appendSlice(allocator, "\" data-id=\"");
            try appendHtmlEscaped(&html, allocator, item_id);
            try html.appendSlice(allocator, "\" onclick=\"handleSidebarClick(this)\">");

            // Icon span - apply tint color if provided, map SF Symbol to emoji
            try html.appendSlice(allocator, "<span class=\"item-icon\"");
            if (item_tint) |tint| {
                try html.appendSlice(allocator, " style=\"color:");
                try appendHtmlEscaped(&html, allocator, tint);
                try html.appendSlice(allocator, "\"");
            }
            try html.appendSlice(allocator, ">");

            if (item_icon) |icon| {
                if (sfSymbolToEmoji(icon)) |emoji| {
                    try html.appendSlice(allocator, emoji);
                } else {
                    // Check if icon is already an emoji (contains non-ASCII bytes)
                    var has_non_ascii = false;
                    for (icon) |c| {
                        if (c > 127) {
                            has_non_ascii = true;
                            break;
                        }
                    }
                    if (has_non_ascii) {
                        // Likely an emoji, use directly
                        try appendHtmlEscaped(&html, allocator, icon);
                    } else if (icon.len <= 2) {
                        // Short text like "#" or "@", use as-is
                        try appendHtmlEscaped(&html, allocator, icon);
                    } else {
                        // Unknown SF Symbol name, use generic document icon
                        try html.appendSlice(allocator, "\xF0\x9F\x93\x84");
                    }
                }
            } else {
                // No icon specified, use generic document icon
                try html.appendSlice(allocator, "\xF0\x9F\x93\x84");
            }

            try html.appendSlice(allocator, "</span>");

            // Label text
            try appendHtmlEscaped(&html, allocator, item_label);

            // Badge (optional)
            if (item_badge) |badge| {
                try html.appendSlice(allocator, "<span class=\"badge\">");
                try appendHtmlEscaped(&html, allocator, badge);
                try html.appendSlice(allocator, "</span>");
            }

            try html.appendSlice(allocator, "</div>\n");
        }

        try html.appendSlice(allocator, "</div>\n");
    }

    // Click handler JavaScript - sends sidebar_select messages to the native bridge
    try html.appendSlice(allocator,
        \\<script>
        \\function handleSidebarClick(el) {
        \\  var id = el.getAttribute('data-id');
        \\  document.querySelectorAll('.item.selected').forEach(function(item) {
        \\    item.classList.remove('selected');
        \\  });
        \\  el.classList.add('selected');
        \\  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.craftBridge) {
        \\    window.webkit.messageHandlers.craftBridge.postMessage(JSON.stringify({
        \\      type: 'sidebar_select',
        \\      id: id,
        \\      label: el.textContent.trim()
        \\    }));
        \\  }
        \\}
        \\</script>
        \\
    );

    try html.appendSlice(allocator, "</body>\n</html>");

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[SidebarHTML] Generated dynamic sidebar HTML ({d} bytes) from config\n", .{html.items.len});

    return try html.toOwnedSlice(allocator);
}

// ============================================================================
// Sidebar Toggle via NSToolbarItem with toggleSidebar: responder
// ============================================================================

/// Toggle sidebar visibility with animation. Called via responder chain from toolbar button.
fn sidebarToggleCallback(_: objc.id, _: objc.SEL, sender: objc.id) callconv(.c) void {
    const window = msgSend0(sender, "window");
    const state = legacySidebarState(window, false) orelse return;
    if (state.container == null or state.content_webview == null) return;

    state.collapsed = !state.collapsed;

    // Animate
    const NSAnimationContext = getClass("NSAnimationContext");
    _ = msgSend0(NSAnimationContext, "beginGrouping");
    const ctx = msgSend0(NSAnimationContext, "currentContext");
    _ = msgSend1(ctx, "setDuration:", @as(f64, 0.2));
    _ = msgSend1(ctx, "setAllowsImplicitAnimation:", @as(c_int, 1));

    if (state.collapsed) {
        _ = msgSend1(state.container, "setHidden:", @as(c_int, 1));
        const f = msgSendRect(state.content_webview, "frame");
        msgSendVoid1Rect(state.content_webview, "setFrame:", .{
            .origin = .{ .x = 0, .y = f.origin.y },
            .size = .{ .width = f.size.width + f.origin.x, .height = f.size.height },
        });
    } else {
        _ = msgSend1(state.container, "setHidden:", @as(c_int, 0));
        const f = msgSendRect(state.content_webview, "frame");
        msgSendVoid1Rect(state.content_webview, "setFrame:", .{
            .origin = .{ .x = state.width, .y = f.origin.y },
            .size = .{ .width = f.size.width - state.width, .height = f.size.height },
        });
    }

    // Reposition toggle button: right-aligned when expanded, left (after traffic lights) when collapsed
    if (state.toggle_button != null) {
        const btnFrame = msgSendRect(state.toggle_button, "frame");
        const newX: f64 = if (state.collapsed) 88.0 else state.width - 28.0 - 12.0;
        msgSendVoid1Rect(state.toggle_button, "setFrame:", .{
            .origin = .{ .x = newX, .y = btnFrame.origin.y },
            .size = btnFrame.size,
        });
    }

    // Tell the webview about collapsed state so it can show/hide the home icon
    // Also inject CSS to add left padding so content clears the traffic lights + toggle button
    if (state.webview != null) {
        const js = if (state.collapsed)
            \\window.__craftSidebarCollapsed = true;
            \\document.documentElement.setAttribute('data-sidebar-collapsed', 'true');
            \\if (!document.getElementById('craft-collapsed-pad')) {
            \\  var s = document.createElement('style');
            \\  s.id = 'craft-collapsed-pad';
            \\  s.textContent = 'html[data-sidebar-collapsed] body { padding-left: 128px; }';
            \\  document.head.appendChild(s);
            \\}
        else
            \\window.__craftSidebarCollapsed = false;
            \\document.documentElement.removeAttribute('data-sidebar-collapsed');
            \\var ps = document.getElementById('craft-collapsed-pad');
            \\if (ps) ps.remove();
        ;
        const jsStr = createNSString(js);
        _ = msgSend2(state.webview, "evaluateJavaScript:completionHandler:", jsStr, @as(?*anyopaque, null));
    }

    _ = msgSend0(NSAnimationContext, "endGrouping");
}

var sidebarToggleResponderClass: objc.Class = null;

/// Register a custom responder class that handles toggleSidebar: from the toolbar button
fn ensureSidebarToggleResponder() void {
    if (sidebarToggleResponderClass != null) return;

    const NSView = getClass("NSView");
    sidebarToggleResponderClass = objc.objc_allocateClassPair(NSView, "CraftSidebarToggleView", 0);
    if (sidebarToggleResponderClass == null) return;

    _ = objc.class_addMethod(
        sidebarToggleResponderClass,
        sel("toggleSidebar:"),
        @ptrCast(@constCast(&sidebarToggleCallback)),
        "v@:@",
    );

    objc.objc_registerClassPair(sidebarToggleResponderClass);
}

// =============================================================================
// Titlebar geometry
//
// Anything craft draws into the window chrome — the web-sidebar chrome row, the
// spaces switcher — has to answer the same two questions: how far down the
// theme frame does the titlebar band reach, and which autoresizing bits keep a
// control up there when the window grows. Both used to be answered inline, and
// wrongly, wherever they came up.
//
// The native-sidebar toggle button in `createWindowWithSidebarURL` still has
// its own hand-rolled 52pt titlebar constant for y; it takes the mask from here
// but not the band. Migrating it moves a button in a feature this change has
// not otherwise touched, so it is left for its own commit.
// =============================================================================

/// Height of the titlebar band, in points.
///
/// `contentLayoutRect` is the part of the window AppKit leaves to content, so
/// the difference against the theme frame is the band — 32pt for a standard
/// window, and still 32pt when `fullSizeContentView` lets the webview draw
/// underneath it. A borderless window has no band at all and reports 0.
fn titlebarBandHeight(window: objc.id, themeFrame: objc.id) f64 {
    const themeHeight = msgSendRect(themeFrame, "bounds").size.height;
    const layoutHeight = msgSendRect(window, "contentLayoutRect").size.height;
    return themeHeight - layoutHeight;
}

/// Where to put a `height`-point control so it sits centred in the titlebar,
/// in theme-frame coordinates.
///
/// The obvious-looking alternative — read `standardWindowButton:`'s frame and
/// mirror it through the theme frame's height — is what the switcher and the
/// chrome row both used to do, and it is wrong twice over. Those frames are in
/// *NSTitlebarView* coordinates, not the theme frame's, and the arithmetic then
/// mirrors an already-top-relative y a second time. The two errors cancel
/// exactly while the buttons sit at their default position (the band is 32 and
/// the button is centred in it: 2*9 + 14 == 32), which is why it looked correct
/// for so long. Move the traffic lights — the native-UI bridge still tries to —
/// and the control lands at the far edge: measured at y = -6 on an 800pt window
/// against a correct 772.
///
/// `createWindowWithStyle` no longer tries: its `setFrameOrigin:` calls were
/// measured to have no effect at all, since AppKit re-lays out the standard
/// buttons after window configuration. Anchoring to the band rather than to the
/// buttons is what makes this function immune to either fact.
///
/// Anchoring to the band instead is immune to where the buttons are, agrees
/// with today's value to the point in every case where today's value was right,
/// and keeps the control on screen when `standardWindowButton:` returns nothing
/// at all.
pub fn titlebarControlY(window: objc.id, themeFrame: objc.id, height: f64) f64 {
    const themeHeight = msgSendRect(themeFrame, "bounds").size.height;
    const measured = titlebarBandHeight(window, themeFrame);
    // A window that reports no band has no titlebar to centre in — a borderless
    // one, most obviously. Fall back to a nominal titlebar's worth so the
    // control lands just inside the top of the content rather than off-window,
    // which is where the old arithmetic put it.
    const band: f64 = if (measured > 1.0) measured else 28.0;
    return themeHeight - band + ((band - height) / 2.0);
}

/// Autoresizing mask that keeps a titlebar control pinned to the window's
/// top-left corner as the window resizes.
///
/// NSViewMaxXMargin (4) holds the left edge by letting the right margin absorb
/// the extra width; NSViewMinYMargin (8) holds the top edge by letting the
/// *bottom* margin absorb the extra height — NSThemeFrame is not a flipped
/// view, so the bottom margin is the one below the control. 4 on its own, which
/// is what every one of these controls used to be given (under a comment
/// claiming it was the min-Y bit), has no vertical effect whatsoever: measured,
/// a control set that way stayed put while the window grew 100pt taller, ending
/// up 100pt further from the titlebar it belongs to.
pub const titlebar_control_autoresizing_mask: c_ulong = 4 | 8;

/// The page controlled by one of Craft's titlebar buttons.
///
/// The sender is the NSButton itself, and therefore already identifies its
/// window. Looking at `global_webview` made every button in an earlier window
/// drive the last window Craft happened to create.
fn webViewForChromeControl(sender: objc.id) ?objc.id {
    const window = msgSend0(sender, "window");
    if (window == null) return null;
    return webViewForWindow(window);
}

fn webChromeToggleSidebarCallback(_: objc.id, _: objc.SEL, sender: objc.id) callconv(.c) void {
    const webview = webViewForChromeControl(sender) orelse return;
    const js = createNSString("document.querySelector('[data-sidebar-collapse]')?.click()");
    _ = msgSend2(webview, "evaluateJavaScript:completionHandler:", js, @as(?*anyopaque, null));
}

fn webChromeBackCallback(_: objc.id, _: objc.SEL, sender: objc.id) callconv(.c) void {
    const webview = webViewForChromeControl(sender) orelse return;
    msgSendVoid0(webview, "goBack");
}

fn webChromeForwardCallback(_: objc.id, _: objc.SEL, sender: objc.id) callconv(.c) void {
    const webview = webViewForChromeControl(sender) orelse return;
    msgSendVoid0(webview, "goForward");
}

fn ensureWebChromeResponder() void {
    if (webChromeResponderClass != null) return;

    const NSView = getClass("NSView");
    webChromeResponderClass = objc.objc_allocateClassPair(NSView, "CraftWebChromeControlView", 0);
    if (webChromeResponderClass == null) return;

    _ = objc.class_addMethod(
        webChromeResponderClass,
        sel("toggleWebSidebar:"),
        @ptrCast(@constCast(&webChromeToggleSidebarCallback)),
        "v@:@",
    );
    _ = objc.class_addMethod(
        webChromeResponderClass,
        sel("goWebBack:"),
        @ptrCast(@constCast(&webChromeBackCallback)),
        "v@:@",
    );
    _ = objc.class_addMethod(
        webChromeResponderClass,
        sel("goWebForward:"),
        @ptrCast(@constCast(&webChromeForwardCallback)),
        "v@:@",
    );

    objc.objc_registerClassPair(webChromeResponderClass);
}

/// Marks Craft's web-sidebar title-bar buttons, so a native sidebar taking
/// over the window can find them again.
const web_chrome_button_tag: c_long = 0x0C4AF7;

/// Take the web-sidebar row (toggle, back, forward) off a window whose
/// sidebar has become a native one. The split view brings its own sidebar
/// behaviour, and the row was left floating over it: a toggle for a web
/// sidebar no longer there, and history arrows for a page that is an app.
pub fn removeWebSidebarChromeControls(window: objc.id) void {
    if (window == null) return;
    const contentView = msgSend0(window, "contentView");
    const themeFrame = if (contentView != null) msgSend0(contentView, "superview") else null;
    if (themeFrame != null) {
        // A copy: removing a view mutates the array being walked.
        const subviews = msgSend0(msgSend0(themeFrame, "subviews"), "copy");
        defer _ = msgSend0(subviews, "release");
        const count = msgSend0Ulong(subviews, "count");
        var index: c_ulong = 0;
        while (index < count) : (index += 1) {
            const view = msgSend1(subviews, "objectAtIndex:", index);
            if (msgSendBool1Sel(view, "respondsToSelector:", sel("tag")) and msgSendNSInteger(view, "tag") == web_chrome_button_tag)
                _ = msgSend0(view, "removeFromSuperview");
        }
    }
    if (webMaterialSlot(window, false)) |slot| slot.toggle_button = null;
    setWebChromeRow(window, null);
}

fn addWebSidebarChromeControls(window: objc.id, webview: objc.id) void {
    if (window == null or webview == null) return;

    ensureWebChromeResponder();
    if (webChromeResponderClass == null) return;

    const contentView = msgSend0(window, "contentView");
    const themeFrame = if (contentView != null) msgSend0(contentView, "superview") else null;
    if (themeFrame == null) return;

    const NSButton = getClass("NSButton");
    const NSImage = getClass("NSImage");
    const responder_alloc = msgSend0(webChromeResponderClass, "alloc");
    const responder = msgSend1Rect(responder_alloc, "initWithFrame:", .{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = 0, .height = 0 },
    });
    _ = msgSend1(themeFrame, "addSubview:", responder);

    // Only the button's x is read from its frame; see `titlebarControlY` for
    // why its y cannot be mixed with the theme frame's.
    const closeButton = msgSend1(window, "standardWindowButton:", @as(c_ulong, 0));
    const closeX: f64 = if (closeButton != null) msgSendRect(closeButton, "frame").origin.x else 20.0;
    const buttonSize = NSSize{ .width = 28.0, .height = 28.0 };
    const buttonY = titlebarControlY(window, themeFrame, buttonSize.height);
    const firstButtonX = closeX + 68.0;
    const buttonGap = 42.0;

    const buttons = [_]struct {
        symbol: []const u8,
        action: [*:0]const u8,
        tooltip: []const u8,
        x: f64,
    }{
        .{ .symbol = "sidebar.left", .action = "toggleWebSidebar:", .tooltip = "Toggle Sidebar", .x = firstButtonX },
        .{ .symbol = "chevron.left", .action = "goWebBack:", .tooltip = "Go Back", .x = firstButtonX + buttonGap },
        .{ .symbol = "chevron.right", .action = "goWebForward:", .tooltip = "Go Forward", .x = firstButtonX + (buttonGap * 2.0) },
    };

    var row: ?NSRect = null;

    for (buttons) |button| {
        const frame = NSRect{
            .origin = .{ .x = button.x, .y = buttonY },
            .size = buttonSize,
        };
        row = if (row) |sofar| NSRect{
            .origin = .{ .x = @min(sofar.origin.x, frame.origin.x), .y = @min(sofar.origin.y, frame.origin.y) },
            .size = .{
                .width = @max(sofar.origin.x + sofar.size.width, frame.origin.x + frame.size.width) -
                    @min(sofar.origin.x, frame.origin.x),
                .height = @max(sofar.origin.y + sofar.size.height, frame.origin.y + frame.size.height) -
                    @min(sofar.origin.y, frame.origin.y),
            },
        } else frame;

        const symbolName = createNSString(button.symbol);
        const image = msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", symbolName, @as(?*anyopaque, null));
        const btn_alloc = msgSend0(NSButton, "alloc");
        const btn = msgSend1Rect(btn_alloc, "initWithFrame:", frame);
        _ = msgSend1(btn, "setImage:", image);
        _ = msgSend1(btn, "setBezelStyle:", @as(c_long, 0));
        _ = msgSend1(btn, "setBordered:", @as(c_int, 0));
        _ = msgSend1(btn, "setTarget:", responder);
        _ = msgSend1(btn, "setAction:", sel(button.action));
        _ = msgSend1(btn, "setToolTip:", createNSString(button.tooltip));
        _ = msgSend1(btn, "setTag:", web_chrome_button_tag);
        msgSendVoid1(btn, "setAutoresizingMask:", titlebar_control_autoresizing_mask);
        _ = msgSend1(themeFrame, "addSubview:", btn);
        if (std.mem.eql(u8, button.symbol, "sidebar.left")) {
            if (webMaterialSlot(window, false)) |slot| slot.toggle_button = btn;
        }
    }

    // The page has to leave room for this row, not just for the window buttons.
    setWebChromeRow(window, row);
}

/// Create a window with native sidebar loading a URL instead of inline HTML
pub fn createWindowWithSidebarURL(
    title: []const u8,
    width: u32,
    height: u32,
    url: []const u8,
    sidebar_width: u32,
    sidebar_config: ?[]const u8,
    style: WindowStyle,
) !objc.id {
    try validateWebContentStyle(style);
    // Import the necessary classes
    const NSApplication = getClass("NSApplication");
    const NSWindow = getClass("NSWindow");
    const WKWebView = getClass("WKWebView");
    const WKWebViewConfiguration = getClass("WKWebViewConfiguration");
    const WKPreferences = getClass("WKPreferences");
    const WKUserContentController = getClass("WKUserContentController");
    const NSURL = getClass("NSURL");

    // Get shared application
    const app = msgSend0(NSApplication, "sharedApplication");
    _ = msgSend1(app, "setActivationPolicy:", @as(c_long, 0));

    // Create window frame
    const frame = NSRect{
        .origin = .{
            .x = if (style.x) |x| @floatFromInt(x) else 100,
            .y = if (style.y) |y| @floatFromInt(y) else 100,
        },
        .size = .{ .width = @floatFromInt(width), .height = @floatFromInt(height) },
    };

    var styleMask: c_ulong = 1 | 2 | 4 | 8; // Titled, Closable, Miniaturizable, Resizable
    styleMask |= 32768; // NSWindowStyleMaskFullSizeContentView

    const backing: c_ulong = 2;
    const defer_flag: bool = false;

    const window_alloc = msgSend0(NSWindow, "alloc");
    const window = msgSend4(window_alloc, "initWithContentRect:styleMask:backing:defer:", frame, styleMask, backing, defer_flag);
    if (window == null) return error.WindowCreationFailed;
    errdefer destroyWindow(window);
    try keepWindowAfterClose(window);
    const sidebar_state = legacySidebarState(window, true) orelse return error.TooManyWindows;
    if (sidebar_config) |config| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Parsing sidebar config ({d} bytes)\n", .{config.len});
        parseSidebarConfig(sidebar_state, config) catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeSidebar] Failed to parse config: {}\n", .{err});
        };
    }

    // Set window title
    const title_str = createNSString(title);
    _ = msgSend1(window, "setTitle:", title_str);

    // Simple window configuration - no transparent titlebar or toolbar
    _ = msgSend1(window, "setHasShadow:", @as(c_int, 1));

    // Apply dark mode appearance with VibrantDark for proper sidebar vibrancy
    const NSAppearance = getClass("NSAppearance");
    const is_dark = if (style.dark_mode) |dm| dm else false;
    const appearanceName = if (is_dark)
        createNSString("NSAppearanceNameVibrantDark")
    else
        createNSString("NSAppearanceNameVibrantLight");
    const dark_appearance = msgSend1(NSAppearance, "appearanceNamed:", appearanceName);
    if (dark_appearance != null) {
        _ = msgSend1(window, "setAppearance:", dark_appearance);
    }

    // Configure for native sidebar appearance
    _ = msgSend1(window, "setTitlebarAppearsTransparent:", @as(c_int, 1));
    _ = msgSend1(window, "setTitleVisibility:", @as(c_int, 1)); // NSWindowTitleHidden = 1
    _ = msgSend1(window, "setHasShadow:", @as(c_int, 1));
    _ = msgSend1(window, "setTitlebarSeparatorStyle:", @as(c_long, 0)); // NSTitlebarSeparatorStyleNone = 0

    // Create NSToolbar - REQUIRED for traffic lights to appear in sidebar
    const NSToolbar = getClass("NSToolbar");
    const toolbar_id = createNSString("MainToolbar");
    const toolbar_alloc = msgSend0(NSToolbar, "alloc");
    const toolbar = msgSend1(toolbar_alloc, "initWithIdentifier:", toolbar_id);
    _ = msgSend1(toolbar, "setShowsBaselineSeparator:", @as(c_int, 0));
    _ = msgSend1(window, "setToolbar:", toolbar);
    _ = msgSend1(window, "setToolbarStyle:", @as(c_long, 3)); // NSWindowToolbarStyleUnifiedCompact = 3

    // Store sidebar width for toggle animation
    sidebar_state.width = @floatFromInt(sidebar_width);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Window created with toolbar\n", .{});

    // ========================================
    // TAHOE-STYLE FLOATING SIDEBAR
    // Left side: purple background with floating sidebar
    // Right side: WebView content
    // ========================================

    const NSViewClass = getClass("NSView");
    const NSScrollView = getClass("NSScrollView");
    const NSOutlineView = getClass("NSOutlineView");
    const NSTableColumn = getClass("NSTableColumn");
    const NSColor = getClass("NSColor");

    // Set window background so translucent desktop sidebars can let the surface shimmer through.
    const bgRed: f64 = if (sidebar_state.uses_desktop_material) 244.0 / 255.0 else 15.0 / 255.0;
    const bgGreen: f64 = if (sidebar_state.uses_desktop_material) 244.0 / 255.0 else 15.0 / 255.0;
    const bgBlue: f64 = if (sidebar_state.uses_desktop_material) 243.0 / 255.0 else 35.0 / 255.0;
    const windowBgColor = msgSend4(
        NSColor,
        "colorWithRed:green:blue:alpha:",
        bgRed,
        bgGreen,
        bgBlue,
        @as(f64, 1.0),
    );
    _ = msgSend1(window, "setBackgroundColor:", windowBgColor);

    // Main container fills the window
    const containerFrame = NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = .{ .width = @floatFromInt(width), .height = @floatFromInt(height) },
    };
    const mainContainer_alloc = msgSend0(NSViewClass, "alloc");
    const mainContainer = msgSend1Rect(mainContainer_alloc, "initWithFrame:", containerFrame);
    msgSendVoid1(mainContainer, "setAutoresizingMask:", @as(c_ulong, 2 | 16)); // Width + Height

    // ========================================
    // Content WebView - positioned to the RIGHT of sidebar area
    // ========================================
    const contentFrame = NSRect{
        .origin = .{ .x = @floatFromInt(sidebar_width), .y = 0 },
        .size = .{ .width = @floatFromInt(width - sidebar_width), .height = @floatFromInt(height) },
    };

    const config_alloc = msgSend0(WKWebViewConfiguration, "alloc");
    const config = msgSend0(config_alloc, "init");
    defer msgSendVoid0(config, "release");

    const prefs_alloc = msgSend0(WKPreferences, "alloc");
    const prefs = msgSend0(prefs_alloc, "init");
    defer msgSendVoid0(prefs, "release");
    msgSendVoid1(prefs, "setJavaScriptEnabled:", true);
    enableElementFullscreen(prefs);

    _ = msgSend1(config, "setPreferences:", prefs);

    const userContentController = msgSend0(msgSend0(WKUserContentController, "alloc"), "init");
    defer msgSendVoid0(userContentController, "release");
    setupScriptMessageHandler(userContentController) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Failed to setup message handler: {}\n", .{err});
    };

    // Minimal bridge (no menubar/tray polling), plus the native UI surface and
    // the sidebar bootstrap this window type needs.
    injectCraftScripts(userContentController, .{
        .full_bridge = false,
        .sidebar_bootstrap = true,
        .native_ui = true,
        .window_controls = measureWindowChrome(window, null, false),
    });

    _ = msgSend1(config, "setUserContentController:", userContentController);

    const webview_alloc = msgSend0(WKWebView, "alloc");
    const webview = msgSend2(webview_alloc, "initWithFrame:configuration:", contentFrame, config);
    defer msgSendVoid0(webview, "release");
    if (style.dev_tools) setWebViewInspectable(webview);
    if (supportsTransparentWebContent()) {
        makeWindowTranslucent(window);
        try makeWebViewTransparent(webview);
    }
    makeViewLayerTransparent(mainContainer);

    setupUIDelegate(webview) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Media] Failed to setup UI delegate: {}\n", .{err});
    };

    // This is the path that loads a URL straight into a sidebar window — the
    // one a local dashboard actually goes through.
    setupNavigationDelegate(webview) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Nav] Failed to setup navigation delegate: {}\n", .{err});
    };

    msgSendVoid1(webview, "setAutoresizingMask:", @as(c_ulong, 2 | 16 | 4)); // Width + Height + Left margin flexible

    // Load URL
    const url_str = createNSString(url);
    const nsurl = msgSend1(NSURL, "URLWithString:", url_str);
    const request = msgSend1(getClass("NSURLRequest"), "requestWithURL:", nsurl);
    rememberContent(webview, .{ .request = request });
    _ = msgSend1(webview, "loadRequest:", request);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] WebView loading URL (full window): {s}\n", .{url});

    sidebar_state.webview = webview;

    // Add webview to main container FIRST (it goes behind)
    _ = msgSend1(mainContainer, "addSubview:", webview);

    // ========================================
    // FLOATING SIDEBAR - Tahoe style with rounded corners and shadow
    // Extends into titlebar area so traffic lights are inside
    // ========================================
    const sidebar_margin: f64 = 12.0; // Visible gap around sidebar (left, right, bottom)
    const sidebar_top_margin: f64 = 8.0; // Small top margin (traffic lights will be inside)
    const corner_radius: f64 = 14.0;

    const sidebarFrame = NSRect{
        .origin = .{ .x = sidebar_margin, .y = sidebar_margin },
        .size = .{
            .width = @as(f64, @floatFromInt(sidebar_width)) - (sidebar_margin * 2),
            .height = @as(f64, @floatFromInt(height)) - sidebar_top_margin - sidebar_margin,
        },
    };

    // Create sidebar container with rounded corners
    const sidebarContainer_alloc = msgSend0(NSViewClass, "alloc");
    const sidebarContainer = msgSend1Rect(sidebarContainer_alloc, "initWithFrame:", sidebarFrame);
    msgSendVoid1(sidebarContainer, "setAutoresizingMask:", @as(c_ulong, 16)); // Height sizable only

    // Enable layer backing for rounded corners, background, and SHADOW
    _ = msgSend1(sidebarContainer, "setWantsLayer:", @as(c_int, 1));
    const sidebarLayer = msgSend0(sidebarContainer, "layer");
    if (sidebarLayer != null) {
        // Set corner radius for Tahoe-style rounded corners
        _ = msgSend1(sidebarLayer, "setCornerRadius:", corner_radius);
        // Don't mask to bounds so shadow can show
        _ = msgSend1(sidebarLayer, "setMasksToBounds:", @as(c_int, 0));

        const sidebarRed: f64 = if (sidebar_state.allows_vibrancy) 1.0 else 26.0 / 255.0;
        const sidebarGreen: f64 = if (sidebar_state.allows_vibrancy) 1.0 else 26.0 / 255.0;
        const sidebarBlue: f64 = if (sidebar_state.allows_vibrancy) 1.0 else 46.0 / 255.0;
        const sidebarAlpha: f64 = if (sidebar_state.allows_vibrancy) 0.0 else 0.90;
        const customBgColor = msgSend4(
            NSColor,
            "colorWithRed:green:blue:alpha:",
            sidebarRed,
            sidebarGreen,
            sidebarBlue,
            sidebarAlpha,
        );
        const cgColor = msgSend0(customBgColor, "CGColor");
        if (cgColor != null) {
            _ = msgSend1(sidebarLayer, "setBackgroundColor:", cgColor);
        }

        // Add shadow for floating effect
        _ = msgSend1(sidebarLayer, "setShadowOpacity:", if (sidebar_state.uses_desktop_material) @as(f32, 0.16) else @as(f32, 0.4));
        _ = msgSend1(sidebarLayer, "setShadowRadius:", if (sidebar_state.uses_desktop_material) @as(f64, 20.0) else @as(f64, 8.0));
        const shadowOffset = NSSize{ .width = 0, .height = -2 };
        _ = msgSend1(sidebarLayer, "setShadowOffset:", shadowOffset);
        const shadowColor = msgSend4(NSColor, "colorWithRed:green:blue:alpha:", @as(f64, 0.0), @as(f64, 0.0), @as(f64, 0.0), @as(f64, 1.0));
        _ = msgSend1(sidebarLayer, "setShadowColor:", msgSend0(shadowColor, "CGColor"));

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeSidebar] Floating sidebar with shadow created\n", .{});
    }

    if (sidebar_state.allows_vibrancy) {
        const materialFrame = NSRect{
            .origin = .{ .x = 0, .y = 0 },
            .size = sidebarFrame.size,
        };
        const materialView = createSidebarVisualEffectView(materialFrame, corner_radius);
        if (materialView != null) {
            _ = msgSend1(sidebarContainer, "addSubview:", materialView);
        }
        const materialTint = createSidebarMaterialTint(materialFrame, sidebar_state.material_opacity, sidebar_state.material_scheme);
        if (materialTint != null) {
            _ = msgSend1(sidebarContainer, "addSubview:", materialTint);
        }
    }

    // Create scroll view for sidebar content
    const scrollViewFrame = NSRect{
        .origin = .{ .x = 0, .y = 0 },
        .size = sidebarFrame.size,
    };
    const scrollView_alloc = msgSend0(NSScrollView, "alloc");
    const scrollView = msgSend1Rect(scrollView_alloc, "initWithFrame:", scrollViewFrame);
    _ = msgSend1(scrollView, "setHasVerticalScroller:", @as(c_int, 1));
    _ = msgSend1(scrollView, "setHasHorizontalScroller:", @as(c_int, 0));
    _ = msgSend1(scrollView, "setAutohidesScrollers:", @as(c_int, 1));
    _ = msgSend1(scrollView, "setBorderType:", @as(c_long, 0));
    _ = msgSend1(scrollView, "setDrawsBackground:", @as(c_int, 0));
    _ = msgSend1(scrollView, "setBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));
    msgSendVoid1(scrollView, "setAutoresizingMask:", @as(c_ulong, 2 | 16));

    // Create outline view
    const outlineView_alloc = msgSend0(NSOutlineView, "alloc");
    const outlineView = msgSend1Rect(outlineView_alloc, "initWithFrame:", scrollViewFrame);
    _ = msgSend1(outlineView, "setStyle:", @as(c_long, 1)); // Source list style
    _ = msgSend1(outlineView, "setSelectionHighlightStyle:", @as(c_long, 1));
    _ = msgSend1(outlineView, "setRowSizeStyle:", @as(c_long, 2));
    _ = msgSend1(outlineView, "setFloatsGroupRows:", @as(c_int, 0)); // Disable floating to prevent first row special treatment
    _ = msgSend1(outlineView, "setIndentationPerLevel:", @as(f64, 13.0));
    _ = msgSend1(outlineView, "setHeaderView:", @as(?*anyopaque, null));
    _ = msgSend1(outlineView, "setUsesAlternatingRowBackgroundColors:", @as(c_int, 0));
    _ = msgSend1(outlineView, "setBackgroundColor:", msgSend0(getClass("NSColor"), "clearColor"));

    // Create table column
    const columnId = createNSString("SidebarColumn");
    const column_alloc = msgSend0(NSTableColumn, "alloc");
    const column = msgSend1(column_alloc, "initWithIdentifier:", columnId);
    _ = msgSend1(column, "setWidth:", sidebarFrame.size.width - 20);
    _ = msgSend1(outlineView, "addTableColumn:", column);
    _ = msgSend1(outlineView, "setOutlineTableColumn:", column);

    // Setup data source
    const dataSource = try setupSidebarDataSource(sidebar_state);
    _ = msgSend1(outlineView, "setDataSource:", dataSource);
    _ = msgSend1(outlineView, "setDelegate:", dataSource);
    _ = msgSend0(outlineView, "reloadData");

    // Expand sections
    const numRows = msgSendNSInteger(outlineView, "numberOfRows");
    var i: c_long = 0;
    while (i < numRows) : (i += 1) {
        const item = msgSend1(outlineView, "itemAtRow:", i);
        if (item != null) {
            _ = msgSend1(outlineView, "expandItem:", item);
        }
    }

    _ = msgSend1(scrollView, "setDocumentView:", outlineView);
    _ = msgSend1(sidebarContainer, "addSubview:", scrollView);

    // Add floating sidebar ON TOP of webview
    _ = msgSend1(mainContainer, "addSubview:", sidebarContainer);

    // Store references for sidebar toggle
    sidebar_state.container = sidebarContainer;
    sidebar_state.content_webview = webview;
    sidebar_state.collapsed = false;

    // Set main container as window content view
    _ = msgSend1(window, "setContentView:", mainContainer);

    // Add sidebar toggle button directly to the titlebar area
    ensureSidebarToggleResponder();
    if (sidebarToggleResponderClass != null) {
        const NSButton = getClass("NSButton");
        const NSImage = getClass("NSImage");

        // Create the responder that handles toggleSidebar:
        const responder_alloc = msgSend0(sidebarToggleResponderClass, "alloc");
        const responderFrame = NSRect{ .origin = .{ .x = 0, .y = 0 }, .size = .{ .width = 0, .height = 0 } };
        const responder = msgSend1Rect(responder_alloc, "initWithFrame:", responderFrame);
        _ = msgSend1(mainContainer, "addSubview:", responder);

        // Create toggle button with sidebar.left SF Symbol
        const symbolName = createNSString("sidebar.left");
        const image = msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", symbolName, @as(?*anyopaque, null));

        const btnFrame = NSRect{ .origin = .{ .x = 0, .y = 0 }, .size = .{ .width = 28, .height = 22 } };
        const toggleBtn_alloc = msgSend0(NSButton, "alloc");
        const toggleBtn = msgSend1Rect(toggleBtn_alloc, "initWithFrame:", btnFrame);
        _ = msgSend1(toggleBtn, "setImage:", image);
        _ = msgSend1(toggleBtn, "setBezelStyle:", @as(c_long, 0)); // NSBezelStyleAutomatic
        _ = msgSend1(toggleBtn, "setBordered:", @as(c_int, 0));
        _ = msgSend1(toggleBtn, "setTarget:", responder);
        _ = msgSend1(toggleBtn, "setAction:", sel("toggleSidebar:"));
        _ = msgSend1(toggleBtn, "setToolTip:", createNSString("Toggle Sidebar"));

        // Store reference for repositioning on toggle
        sidebar_state.toggle_button = toggleBtn;

        // Position it in the titlebar by adding to the window's contentView's superview (themeFrame)
        // Traffic lights are at roughly x=7..67, y centered in titlebar (38px high)
        const contentView = msgSend0(window, "contentView");
        const themeFrame = msgSend0(contentView, "superview");
        if (themeFrame != null) {
            // Position at the right edge of the sidebar area
            const btnX: f64 = @as(f64, @floatFromInt(sidebar_width)) - 28.0 - 12.0;
            const themeFrameHeight = msgSendRect(themeFrame, "frame").size.height;
            const titlebarHeight: f64 = 52.0;
            const btnH: f64 = 22.0;
            const btnY: f64 = themeFrameHeight - titlebarHeight + (titlebarHeight - btnH) / 2.0;
            msgSendVoid1Rect(toggleBtn, "setFrame:", .{
                .origin = .{ .x = btnX, .y = btnY },
                .size = .{ .width = 28, .height = 22 },
            });
            msgSendVoid1(toggleBtn, "setAutoresizingMask:", titlebar_control_autoresizing_mask);
            _ = msgSend1(themeFrame, "addSubview:", toggleBtn);
        }
    }

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] Tahoe-style floating sidebar configured\n", .{});

    // Center window
    if (style.x == null or style.y == null) {
        msgSendVoid0(window, "center");
    }

    if (style.frame_autosave) |name| applyFrameAutosave(window, name);

    // Store references
    if (webview) |wv| {
        setGlobalWebView(wv);
        const tray_menu = @import("tray_menu.zig");
        tray_menu.setGlobalWebView(wv);
        if (window) |win| {
            tray_menu.setGlobalWindow(win);
        }
    }

    setupBridgeHandlers(std.heap.c_allocator, null, window) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Failed to setup bridge handlers: {}\n", .{err});
    };

    observeWindowChrome(window);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[NativeSidebar] ✓ Window with native sidebar (URL mode) created\n", .{});

    // Make visible
    _ = msgSend1(window, "makeKeyAndOrderFront:", @as(?*anyopaque, null));
    _ = msgSend1(app, "activateIgnoringOtherApps:", @as(c_int, 1));

    return window;
}

// Helper to send message with NSRect parameter
pub fn msgSend1Rect(target: anytype, selector: [*:0]const u8, rect: NSRect) objc.id {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL, NSRect) callconv(.c) objc.id, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector), rect);
}

// Helper to create an autoreleased NSString directly from UTF-8 bytes without
// an intermediate NUL-terminated heap copy.
pub fn createNSString(str: []const u8) objc.id {
    const NSString = getClass("NSString");
    if (str.len == 0) {
        return msgSend1(NSString, "stringWithUTF8String:", @as([*:0]const u8, ""));
    }
    const NSUTF8StringEncoding: c_ulong = 4;
    const allocated = msgSend0(NSString, "alloc");
    const init_fn = @as(
        *const fn (objc.id, objc.SEL, [*]const u8, usize, c_ulong) callconv(.c) objc.id,
        @ptrCast(&objc.objc_msgSend),
    );
    const initialized = init_fn(allocated, sel("initWithBytes:length:encoding:"), str.ptr, str.len, NSUTF8StringEncoding);
    if (initialized == null) {
        return msgSend1(NSString, "stringWithUTF8String:", @as([*:0]const u8, ""));
    }
    return msgSend0(initialized, "autorelease");
}

// Clipboard functions
pub fn setClipboard(text: []const u8) !void {
    const NSPasteboard = getClass("NSPasteboard");
    const pasteboard = msgSend0(NSPasteboard, "generalPasteboard");
    msgSendVoid0(pasteboard, "clearContents");

    const text_str = createNSString(text);
    const pasteboard_type = createNSString("public.utf8-plain-text");
    _ = msgSend2(pasteboard, "setString:forType:", text_str, pasteboard_type);
}

pub fn getClipboard(allocator: std.mem.Allocator) ![]const u8 {
    const NSPasteboard = getClass("NSPasteboard");
    const pasteboard = msgSend0(NSPasteboard, "generalPasteboard");
    const pasteboard_type = createNSString("public.utf8-plain-text");
    const str = msgSend1(pasteboard, "stringForType:", pasteboard_type);

    if (str == null) return error.NoClipboardContent;

    const cstr: [*:0]const u8 = @ptrCast(msgSend0(str, "UTF8String"));
    return allocator.dupe(u8, std.mem.span(cstr));
}

// Native dialog support
pub fn showOpenDialog(title: []const u8, allow_multiple: bool) !?[]const u8 {
    const NSOpenPanel = getClass("NSOpenPanel");
    const panel = msgSend0(NSOpenPanel, "openPanel");

    // Set title
    _ = msgSend1(panel, "setTitle:", createNSString(title));

    // Set options
    _ = msgSend1(panel, "setCanChooseFiles:", true);
    _ = msgSend1(panel, "setCanChooseDirectories:", false);
    _ = msgSend1(panel, "setAllowsMultipleSelection:", allow_multiple);

    // Run modal
    const result = msgSend0(panel, "runModal");
    const NSModalResponseOK: c_long = 1;

    if (@as(c_long, @intCast(@intFromPtr(result))) != NSModalResponseOK) {
        return null;
    }

    // Get selected URL
    const urls = msgSend0(panel, "URLs");
    const count = @as(usize, @intCast(@intFromPtr(msgSend0(urls, "count"))));

    if (count == 0) return null;

    const url = msgSend1(urls, "objectAtIndex:", @as(c_ulong, 0));
    const path = msgSend0(url, "path");
    const cstr: [*:0]const u8 = @ptrCast(msgSend0(path, "UTF8String"));

    return std.heap.c_allocator.dupe(u8, std.mem.span(cstr));
}

pub fn showSaveDialog(title: []const u8, default_name: ?[]const u8) !?[]const u8 {
    const NSSavePanel = getClass("NSSavePanel");
    const panel = msgSend0(NSSavePanel, "savePanel");

    // Set title
    _ = msgSend1(panel, "setTitle:", createNSString(title));

    // Set default name if provided
    if (default_name) |name| {
        _ = msgSend1(panel, "setNameFieldStringValue:", createNSString(name));
    }

    // Run modal
    const result = msgSend0(panel, "runModal");
    const NSModalResponseOK: c_long = 1;

    if (@as(c_long, @intCast(@intFromPtr(result))) != NSModalResponseOK) {
        return null;
    }

    // Get selected URL
    const url = msgSend0(panel, "URL");
    const path = msgSend0(url, "path");
    const cstr: [*:0]const u8 = @ptrCast(msgSend0(path, "UTF8String"));

    return std.heap.c_allocator.dupe(u8, std.mem.span(cstr));
}

// Window control functions
pub fn minimizeWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    msgSendVoid1(window, "miniaturize:", @as(objc.id, null));
}

pub fn maximizeWindow(window: objc.id) void {
    msgSendVoid1(window, "zoom:", @as(objc.id, null));
}

/// Let pages enter element fullscreen (`Element.requestFullscreen`). WKWebView
/// leaves it off, so the standard API is undefined in every Craft window while
/// Safari exposes it: an engine's fullscreen button (three.js, Babylon, a Godot
/// web export) silently did nothing (measured by stacksjs/stacks#877). It is
/// still gated on a user gesture by WebKit, like in Safari. Public on macOS
/// 12.3+; older systems keep the previous behaviour.
fn enableElementFullscreen(prefs: objc.id) void {
    if (!msgSendBool1Sel(prefs, "respondsToSelector:", objc.sel_registerName("setElementFullscreenEnabled:"))) return;
    msgSendVoid1(prefs, "setElementFullscreenEnabled:", true);
}

pub fn toggleFullscreen(window: objc.id) void {
    msgSendVoid1(window, "toggleFullScreen:", @as(objc.id, null));
}

pub fn closeWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    msgSendVoid0(window, "close");
}

/// A native titlebar close does not pass through the bridge. The delegate
/// calls this before emitting the parent's close event so attached children
/// close in the same order whether the click or the SDK initiated the close.
pub fn closeAttachedChildren(window: objc.id) void {
    if (window == null) return;
    var children: [window_registry.capacity]window_registry.Handle = undefined;
    for (window_registry.childrenOf(@intFromPtr(window), &children)) |handle| {
        const child: objc.id = @ptrFromInt(handle);
        closeWindow(child);
    }
}

pub fn detachParentWindow(window: objc.id) void {
    if (window == null) return;
    const relationship = window_registry.relationshipOf(@intFromPtr(window)) orelse return;
    const parent_handle = relationship.parent orelse return;
    if (!window_registry.isKnown(parent_handle)) return;
    const parent: objc.id = @ptrFromInt(parent_handle);
    if (relationship.modal) {
        if (msgSend0(window, "sheetParent") != null)
            msgSendVoid1(parent, "endSheet:", window);
    } else if (msgSend0(window, "parentWindow") != null) {
        msgSendVoid1(parent, "removeChildWindow:", window);
    }
}

/// Permanently tear down a named runtime window. Ordinary `close` deliberately
/// retains its page for reopen; this path pairs that policy with every cache
/// and observer release before allowing AppKit to deallocate the window.
pub fn destroyWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    if (window == null) return;

    var children: [window_registry.capacity]window_registry.Handle = undefined;
    for (window_registry.childrenOf(@intFromPtr(window), &children)) |handle|
        destroyWindow(@as(objc.id, @ptrFromInt(handle)));
    detachParentWindow(window);

    const webview = webViewForWindow(window);
    @import("tray_menu.zig").forgetWindow(window.?, webview orelse null);
    if (global_native_ui_window == window) global_native_ui_window = null;
    if (global_native_ui_bridge) |bridge| bridge.forgetWindow(window);
    forgetLegacySidebar(window);
    forgetScrollGesture(window);
    forgetWindowChrome(window);
    @import("macos_toolbar.zig").forgetWindow(window);
    @import("macos_popover.zig").forgetWindow(window);
    forgetWebMaterial(window);
    if (webview) |view| {
        if (global_webview == view) global_webview = null;
        if (comptime bridgeCompiled(.fs)) {
            if (global_fs_bridge) |bridge| bridge.forgetWebView(@intFromPtr(view));
        }
        forgetContent(view);
        @import("webview_recovery.zig").forget(@intFromPtr(view));
        window_registry.forgetOwner(@intFromPtr(view));
        msgSendVoid0(view, "stopLoading");
        // AppKit can retain a closed window past this dispatch. Detach a
        // named view immediately so that retention does not keep its
        // WebKit profile in use after destroy.
        if (window_registry.dataStore(@intFromPtr(window)) != null) {
            if (msgSend0(window, "contentView") == view) {
                msgSendVoid1(window, "setContentView:", @as(objc.id, null));
            } else {
                msgSendVoid0(view, "removeFromSuperview");
            }
        }
    }
    if (window_registry.exchangeAttentionRequest(@intFromPtr(window), null)) |request| {
        const app = msgSend0(getClass("NSApplication"), "sharedApplication");
        msgSendVoid1(app, "cancelUserAttentionRequest:", request);
    }
    window_registry.forget(@intFromPtr(window));

    // `windowWillClose:` is an ordinary-close event. Destroy is explicitly
    // silent, matching the SDK contract, so detach the weak delegate first.
    msgSendVoid1(window, "setDelegate:", @as(objc.id, null));
    msgSendVoid1(window, "setReleasedWhenClosed:", true);
    msgSendVoid0(window, "close");
}

pub fn setWindowToolbar(window: objc.id, allocator: std.mem.Allocator, json_data: []const u8) !void {
    try @import("macos_toolbar.zig").applyToWindow(allocator, window, json_data);
}

pub fn applyWindowToolbarConfig(window: objc.id, allocator: std.mem.Allocator, config: @import("macos_toolbar.zig").ToolbarConfig) !void {
    try @import("macos_toolbar.zig").applyConfigToWindow(allocator, window, config);
}

pub fn setWindowToolbarSelectedItem(window: objc.id, item_id: ?[]const u8) bool {
    return @import("macos_toolbar.zig").setSelectedItem(window, item_id);
}

pub fn showWindowPopover(window: objc.id, allocator: std.mem.Allocator, json_data: []const u8) ![]u8 {
    return @import("macos_popover.zig").showForWindow(allocator, window, json_data);
}

pub fn closeWindowPopover(window: objc.id, popover_id: ?[]const u8) bool {
    return @import("macos_popover.zig").closeForWindow(window, popover_id);
}

pub fn showPopupMenu(allocator: std.mem.Allocator, json_data: []const u8) ![]u8 {
    return @import("macos_popup_menu.zig").show(allocator, json_data);
}

pub fn openNativeSettingsWindow(allocator: std.mem.Allocator, json_data: []const u8) ![]u8 {
    return @import("macos_native_settings.zig").open(allocator, json_data);
}

pub fn updateNativeSettingsWindow(allocator: std.mem.Allocator, json_data: []const u8) !bool {
    return @import("macos_native_settings.zig").update(allocator, json_data);
}

pub fn closeNativeSettingsWindow(name: ?[]const u8) bool {
    return @import("macos_native_settings.zig").close(name);
}

pub fn getKeyWindow() ?objc.id {
    const app = msgSend0(getClass("NSApplication"), "sharedApplication");
    if (app != null) {
        if (msgSend0(app, "keyWindow")) |win| return win;
        if (msgSend0(app, "mainWindow")) |win| return win;
    }
    if (global_webview) |wv| return msgSend0(wv, "window");
    return null;
}

pub fn hideWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    if (window_registry.relationshipOf(@intFromPtr(window))) |relationship| {
        if (relationship.modal) detachParentWindow(window);
    }
    msgSendVoid1(window, "orderOut:", @as(objc.id, null));
}

pub fn showWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    if (window_registry.relationshipOf(@intFromPtr(window))) |relationship| {
        if (relationship.parent) |parent_handle| {
            if (!window_registry.isKnown(parent_handle)) return;
            const parent: objc.id = @ptrFromInt(parent_handle);
            if (!msgSendBool(parent, "isVisible")) showWindow(parent);
            if (relationship.modal) {
                if (msgSend0(window, "sheetParent") == null)
                    msgSendVoid2(parent, "beginSheet:completionHandler:", window, @as(?*anyopaque, null));
                return;
            }
            if (msgSend0(window, "parentWindow") != parent)
                msgSendVoid2(parent, "addChildWindow:ordered:", window, @as(c_long, 1));
        }
    }
    _ = msgSend1(window, "makeKeyAndOrderFront:", @as(?*anyopaque, null));
}

/// Explicit keyboard focus activates an accessory app as well as raising its window.
pub fn focusWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    const app = msgSend0(getClass("NSApplication"), "sharedApplication");
    _ = msgSend1(app, "activateIgnoringOtherApps:", @as(c_int, 1));
    showWindow(window);
    if (webViewForWindow(window)) |webview|
        _ = msgSend1(window, "makeFirstResponder:", webview);
}

pub fn toggleWindow(window_handle: anytype) void {
    const window: objc.id = if (@TypeOf(window_handle) == objc.id) window_handle else @ptrFromInt(@intFromPtr(window_handle));
    const is_visible = msgSend0(window, "isVisible");
    const visible_int = @as(c_int, @intCast(@intFromPtr(is_visible)));

    if (visible_int != 0) {
        hideWindow(window);
    } else {
        showWindow(window);
    }
}

pub fn setWindowPosition(window: objc.id, x: i32, y: i32) void {
    const point = NSPoint{ .x = @as(f64, @floatFromInt(x)), .y = @as(f64, @floatFromInt(y)) };
    msgSendVoid1(window, "setFrameTopLeftPoint:", point);
}

pub fn moveWindowBy(window: objc.id, dx: f64, dy: f64) void {
    var frame = msgSendRect(window, "frame");
    frame.origin.x += dx;
    frame.origin.y -= dy;
    msgSendVoid1(window, "setFrameOrigin:", frame.origin);
}

pub fn startWindowDrag(window: objc.id) void {
    const app = msgSend0(getClass("NSApplication"), "sharedApplication");
    if (app == null) return;

    const event = msgSend0(app, "currentEvent");
    if (event == null) return;

    _ = msgSend1(window, "performWindowDragWithEvent:", event);
}

pub fn shouldReduceMotion() bool {
    const workspace = msgSend0(getClass("NSWorkspace"), "sharedWorkspace");
    if (workspace == null) return false;
    if (!msgSendBool1Sel(workspace, "respondsToSelector:", sel("accessibilityDisplayShouldReduceMotion"))) return false;
    return msgSendBool(workspace, "accessibilityDisplayShouldReduceMotion");
}

pub fn setWindowFrame(window: objc.id, frame: NSRect, animate: bool) void {
    const effective_animate = animate and !shouldReduceMotion();
    const msg = @as(
        *const fn (objc.id, objc.SEL, NSRect, bool, bool) callconv(.c) void,
        @ptrCast(&objc.objc_msgSend),
    );
    msg(window, sel("setFrame:display:animate:"), frame, true, effective_animate);
}

pub fn setWindowSize(window: objc.id, width: u32, height: u32) void {
    setWindowSizeAnchored(window, width, height, false, .top_left);
}

pub fn setWindowSizeAnchored(
    window: objc.id,
    width: u32,
    height: u32,
    animate: bool,
    anchor: @import("macos_popover.zig").WindowAnchor,
) void {
    const current = msgSendRect(window, "frame");
    const popover = @import("macos_popover.zig");
    const next = popover.computeAnchoredFrame(
        .{ .x = current.origin.x, .y = current.origin.y, .width = current.size.width, .height = current.size.height },
        @floatFromInt(width),
        @floatFromInt(height),
        anchor,
    );
    setWindowFrame(window, .{
        .origin = .{ .x = next.x, .y = next.y },
        .size = .{ .width = next.width, .height = next.height },
    }, animate);
}

// Notification support
pub fn showNotification(title: []const u8, message: []const u8) !void {
    const NSUserNotification = getClass("NSUserNotification");
    const NSUserNotificationCenter = getClass("NSUserNotificationCenter");

    const notification = msgSend0(msgSend0(NSUserNotification, "alloc"), "init");
    defer msgSendVoid0(notification, "release");

    // Set title and message
    _ = msgSend1(notification, "setTitle:", createNSString(title));
    _ = msgSend1(notification, "setInformativeText:", createNSString(message));

    // Deliver notification
    const center = msgSend0(NSUserNotificationCenter, "defaultUserNotificationCenter");
    msgSendVoid1(center, "deliverNotification:", notification);
}

// Hot reload - reload URL in webview
/// Reload, as `craft.window.reload()` and the Reload menu item mean it.
///
/// Not `-reload:`, which is wrong for half of craft's windows for the same
/// reason it was wrong as crash recovery: HTML loaded through
/// `loadHTMLString:baseURL:` has no request to repeat, so reloading navigates
/// to the synthetic base URL — `http://localhost/`, where nothing is
/// listening. An app started from `--html` reloaded itself into a connection
/// error. `restoreContent` re-applies what was actually loaded, and falls back
/// to `-reload` for a webview craft did not load.
///
/// Reloading also ends the crash burst. A person clicking Reload is not a
/// crash loop, and leaving the budget spent would mean the next renderer
/// crash went straight to the give-up page.
pub fn reloadWindow(webview: objc.id) void {
    webview_recovery.forget(@intFromPtr(webview));
    restoreContent(webview);
}

pub fn reloadWindowIgnoringCache(webview: objc.id) void {
    msgSendVoid1(webview, "reloadFromOrigin:", @as(objc.id, null));
}

// System tray integration
pub const SystemTray = struct {
    status_item: objc.id,

    pub fn create(title: []const u8) !SystemTray {
        const NSStatusBar = getClass("NSStatusBar");
        const status_bar = msgSend0(NSStatusBar, "systemStatusBar");

        const status_item = msgSend1(status_bar, "statusItemWithLength:", -1.0);

        const button = msgSend0(status_item, "button");
        _ = msgSend1(button, "setTitle:", createNSString(title));

        return .{ .status_item = status_item };
    }

    pub fn setTitle(self: SystemTray, title: []const u8) !void {
        const button = msgSend0(self.status_item, "button");
        _ = msgSend1(button, "setTitle:", createNSString(title));
    }

    pub fn remove(self: SystemTray) void {
        const NSStatusBar = getClass("NSStatusBar");
        const status_bar = msgSend0(NSStatusBar, "systemStatusBar");
        msgSendVoid1(status_bar, "removeStatusItem:", self.status_item);
    }
};

// Keyboard shortcuts/hotkeys
pub fn registerGlobalHotkey(key_code: u16, modifiers: u32) void {
    // This would require NSEvent monitoring
    // For now, we'll provide the structure
    _ = key_code;
    _ = modifiers;
}

// Multi-monitor awareness
pub const Monitor = struct {
    frame: NSRect,
    visible_frame: NSRect,
    name: []const u8,
};

pub fn getAllMonitors(allocator: std.mem.Allocator) ![]Monitor {
    const NSScreen = getClass("NSScreen");
    const screens = msgSend0(NSScreen, "screens");
    const count_obj = msgSend0(screens, "count");
    const count = @as(usize, @intCast(@as(i64, @bitCast(count_obj))));

    var monitors = try allocator.alloc(Monitor, count);

    for (0..count) |i| {
        const screen = msgSend1(screens, "objectAtIndex:", i);
        const frame = msgSend0(screen, "frame");
        const visible_frame = msgSend0(screen, "visibleFrame");

        monitors[i] = .{
            .frame = @as(NSRect, @bitCast(frame)),
            .visible_frame = @as(NSRect, @bitCast(visible_frame)),
            .name = "", // Would need to get from screen description
        };
    }

    return monitors;
}

pub fn getMainMonitor() Monitor {
    const NSScreen = getClass("NSScreen");
    const main_screen = msgSend0(NSScreen, "mainScreen");
    const frame = msgSend0(main_screen, "frame");
    const visible_frame = msgSend0(main_screen, "visibleFrame");

    return .{
        .frame = @as(NSRect, @bitCast(frame)),
        .visible_frame = @as(NSRect, @bitCast(visible_frame)),
        .name = "Main",
    };
}

// Screenshot/capture
pub fn captureWindow(window: objc.id, file_path: []const u8) !void {
    const window_id = msgSend0(window, "windowNumber");
    const CGWindowListCreateImage = @as(*const fn (NSRect, u32, u32, u32) callconv(.c) ?*anyopaque, @ptrFromInt(0)); // Placeholder
    _ = CGWindowListCreateImage;
    _ = window_id;
    _ = file_path;
    // Would need Core Graphics bindings for full implementation
}

pub fn captureScreen(file_path: []const u8) !void {
    _ = file_path;
    // Would need Core Graphics bindings
}

// Print support
pub fn printWindow(webview: objc.id) void {
    // Create print operation
    const print_op = msgSend0(webview, "printOperationWithPrintInfo:");
    msgSendVoid0(print_op, "runOperation");
}

pub fn showPrintDialog(webview: objc.id) void {
    const NSPrintInfo = getClass("NSPrintInfo");
    const print_info = msgSend0(NSPrintInfo, "sharedPrintInfo");

    const print_op_class = getClass("NSPrintOperation");
    const print_op = msgSend2(print_op_class, "printOperationWithView:printInfo:", webview, print_info);
    _ = msgSend1(print_op, "runOperationModalForWindow:delegate:didRunSelector:contextInfo:", @as(?*anyopaque, null));
}

// Download management
pub const Download = struct {
    url: []const u8,
    destination: []const u8,
    progress: f64 = 0.0,
};

pub fn startDownload(url: []const u8, destination: []const u8) !Download {
    return .{
        .url = url,
        .destination = destination,
        .progress = 0.0,
    };
}

// Theme support (dark/light mode)
/// Hand the window back to the system appearance.
///
/// `setAppearance:` with nil is how AppKit spells "inherit": the window
/// resolves against `NSApp.effectiveAppearance` again, and follows the Mac
/// through a sunset switch as it did before anything pinned it. Without this,
/// a page that offers light/dark/system could reach the first two and never
/// return to the third.
pub fn clearAppearance(window: objc.id) void {
    _ = msgSend1(window, "setAppearance:", @as(objc.id, null));
    updateWebMaterialAppearance(window, .system);
}

pub fn setAppearance(window: objc.id, dark_mode: bool) void {
    const NSAppearanceClass = getClass("NSAppearance");
    const appearance_name: []const u8 = if (dark_mode) "NSAppearanceNameDarkAqua" else "NSAppearanceNameAqua";

    // appearanceNamed: expects an NSString (autoreleased via createNSString).
    const name_str = createNSString(appearance_name);
    const appearance = msgSend1(NSAppearanceClass, "appearanceNamed:", name_str);

    if (appearance != null) {
        _ = msgSend1(window, "setAppearance:", appearance);
    }
    updateWebMaterialAppearance(window, if (dark_mode) .dark else .light);
}

pub fn getSystemAppearance() bool {
    const NSApp = getClass("NSApplication");
    const app = msgSend0(NSApp, "sharedApplication");
    const appearance = msgSend0(app, "effectiveAppearance");
    const name = msgSend0(appearance, "name");

    // Autoreleased NSString avoids leaking an alloc/init string on every check.
    const dark_str = createNSString("NSAppearanceNameDarkAqua");
    const is_equal = msgSend1(name, "isEqualToString:", dark_str);
    return @as(i64, @bitCast(is_equal)) != 0;
}

// Performance monitoring
pub const PerformanceMetrics = struct {
    memory_usage_mb: f64,
    cpu_usage_percent: f64,
    fps: f64,
};

pub fn getPerformanceMetrics() PerformanceMetrics {
    // Would need to integrate with task_info and mach APIs
    return .{
        .memory_usage_mb = 0.0,
        .cpu_usage_percent = 0.0,
        .fps = 60.0,
    };
}

// Window events
pub const WindowEventType = enum {
    close,
    resize,
    move,
    focus,
    blur,
    minimize,
    maximize,
};

pub const WindowEvent = struct {
    event_type: WindowEventType,
    window: objc.id,
    data: ?*anyopaque = null,
};

// Window event callback (simplified - would need delegate in real implementation)
pub const WindowEventCallback = *const fn (WindowEvent) void;

// Store the primary webview for app-wide callbacks that do not originate in a
// page. A second window must not replace this: notification, theme and menu
// callbacks have no sender context, and silently jumping to the newest window
// makes opening Settings steal every later app-level event from the main page.
var global_webview: ?objc.id = null;

pub fn setGlobalWebView(webview: objc.id) void {
    if (global_webview == null) global_webview = webview;
}

pub fn getGlobalWebView() ?objc.id {
    return global_webview;
}

/// The webview a synchronous page-driven operation belongs to.
///
/// `getGlobalWebView` is the original single-window fallback and remains the
/// right answer for app-wide native events. A bridge message, however, already
/// carries its sending webview in `window_context`; printing or starting a
/// drag from the main page must not act on the Settings webview merely because
/// Settings was created later.
pub fn getMessageWebView() objc.id {
    if (window_context.currentWebView()) |webview| return @ptrFromInt(webview);
    return @import("tray_menu.zig").getGlobalWebView();
}

test "a page-driven native operation uses the sending webview" {
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x2000, 0x2001);
    defer window_context.pop();
    try std.testing.expectEqual(@as(usize, 0x2001), @intFromPtr(getMessageWebView()));
}

// ============================================================================
// JavaScript Bridge Injection
// ============================================================================

/// Embedded JS bridge — minified at build time from `js/craft-bridge.js`.
/// Single `.rodata` copy shared across minimal and full modes; tray-flush mode
/// injects a 1-line preamble user script rather than duplicating the script in ROM.
fn getCraftBridgeScriptMinimal() []const u8 {
    return @embedFile("craft_bridge_js");
}

fn getCraftBridgeScriptFull() []const u8 {
    return @embedFile("craft_bridge_js");
}

fn getNativeUIScript() []const u8 {
    return @embedFile("craft_native_ui_js");
}

fn getGesturesScript() []const u8 {
    return @embedFile("craft_gestures_js");
}

fn getNativeSidebarBootstrapScript() []const u8 {
    return native_sidebar_bootstrap.script;
}

// ============================================================================
// Window controls — measuring what AppKit drew, and telling the page
// ============================================================================
//
// `window_chrome.zig` decides what the page is told; everything here is the
// measuring. The numbers are read from the live window on every change rather
// than written down once, because the buttons move: between window styles, when
// a native sidebar puts them over the sidebar instead of over the web content,
// when the window enters fullscreen and AppKit takes them into an auto-hiding
// titlebar, and between macOS releases that resize them.
//
// Three moments matter:
//
//   creation    the seed, baked into the document-start user script so the
//               first paint is already correct
//   change      a resize, a fullscreen transition — the window tells us
//   navigation  a new document has not seen any of the above, so it is told
//               again as it commits

/// `-[NSWindow standardWindowButton:]` indices.
const NSWindowCloseButton: c_ulong = 0;
const NSWindowMiniaturizeButton: c_ulong = 1;
const NSWindowZoomButton: c_ulong = 2;

const NSWindowStyleMaskFullScreen: c_ulong = 1 << 14;

/// One button's rect in the window's base coordinates, or null when the window
/// has no such button or is not showing it.
fn standardButtonRect(window: objc.id, index: c_ulong) ?NSRect {
    const button = msgSend1(window, "standardWindowButton:", index);
    if (button == null) return null;
    if (msgSendBool(button, "isHidden")) return null;

    return msgSendRect1RectId(button, "convertRect:toView:", msgSendRect(button, "bounds"), null);
}

/// The three buttons as one block, in the window's base coordinates.
///
/// Null when the window shows none — a frameless window, or a fullscreen one,
/// where the buttons live in a titlebar that is only on screen while the
/// pointer is at the top of the display. Reserving room for those would leave a
/// hole in the layout for as long as the app stayed fullscreen.
fn windowButtonBlock(window: objc.id) ?NSRect {
    if (window == null) return null;
    if (msgSend0Ulong(window, "styleMask") & NSWindowStyleMaskFullScreen != 0) return null;

    var block: ?NSRect = null;
    for ([_]c_ulong{ NSWindowCloseButton, NSWindowMiniaturizeButton, NSWindowZoomButton }) |index| {
        const rect = standardButtonRect(window, index) orelse continue;
        block = if (block) |current| unionRect(current, rect) else rect;
    }

    return block;
}

fn unionRect(a: NSRect, b: NSRect) NSRect {
    const min_x = @min(a.origin.x, b.origin.x);
    const min_y = @min(a.origin.y, b.origin.y);
    const max_x = @max(a.origin.x + a.size.width, b.origin.x + b.size.width);
    const max_y = @max(a.origin.y + a.size.height, b.origin.y + b.size.height);

    return .{
        .origin = .{ .x = min_x, .y = min_y },
        .size = .{ .width = max_x - min_x, .height = max_y - min_y },
    };
}

/// The webview inside a window, wherever it was put.
///
/// Craft's window styles nest it differently — straight into the content view,
/// inside a material backdrop, inside a split view controller's detail pane —
/// and a search finds it in all of them without any of them having to register
/// it. The alternative, a table of window-to-webview, is a second place for the
/// truth to live and to go stale when a webview is replaced after a content
/// process crash.
fn findWebView(view: objc.id) ?objc.id {
    if (view == null) return null;
    if (msgSendBool1Id(view, "isKindOfClass:", getClass("WKWebView"))) return view;

    const subviews = msgSend0(view, "subviews");
    if (subviews == null) return null;

    const count = msgSend0Ulong(subviews, "count");
    var index: c_ulong = 0;
    while (index < count) : (index += 1) {
        if (findWebView(msgSend1(subviews, "objectAtIndex:", index))) |found| return found;
    }

    return null;
}

/// The web viewport in the window's base coordinates.
///
/// Before the webview exists — the seed is built while the window's
/// configuration is still being assembled — the content view stands in for it.
/// It is the right size and in the right place; only a native sidebar window
/// insets the webview within it, and that window's webview is created moments
/// later, before anything is shown.
fn webViewportRect(window: objc.id, webview: objc.id) NSRect {
    const view = if (webview != null) webview else msgSend0(window, "contentView");
    if (view == null) return .{ .origin = .{ .x = 0, .y = 0 }, .size = .{ .width = 0, .height = 0 } };

    return msgSendRect1RectId(view, "convertRect:toView:", msgSendRect(view, "bounds"), null);
}

/// What this window's buttons look like to the page inside it.
///
/// AppKit's y runs up from the window's bottom-left; CSS runs down from the
/// viewport's top-left. The flip happens here, and it is what makes a plain
/// titlebar window report a negative `y` — the buttons really are above the
/// page — rather than a made-up zero.
pub fn measureWindowChrome(window: objc.id, webview: objc.id, frameless: bool) window_chrome.State {
    if (frameless) return window_chrome.classify(.page, null, null, .{});

    const viewport = webViewportRect(window, webview);
    const size = window_chrome.Size{ .width = viewport.size.width, .height = viewport.size.height };

    // Craft's own chrome, in the same flipped coordinates. On a web-sidebar
    // window this is the row of three beside the buttons — the sidebar toggle
    // and the two history arrows — which reach far enough past them that a page
    // reserving only the buttons put its own controls underneath. They are real
    // NSButtons on the theme frame, so anything under them is unreachable, not
    // merely overlapped.
    const host_chrome: ?window_chrome.Rect = if (webChromeRow(window)) |row| .{
        .x = row.origin.x - viewport.origin.x,
        .y = (viewport.origin.y + viewport.size.height) - (row.origin.y + row.size.height),
        .width = row.size.width,
        .height = row.size.height,
    } else null;

    const block = windowButtonBlock(window) orelse
        return window_chrome.classify(.platform, null, host_chrome, size);

    return window_chrome.classify(.platform, .{
        .x = block.origin.x - viewport.origin.x,
        .y = (viewport.origin.y + viewport.size.height) - (block.origin.y + block.size.height),
        .width = block.size.width,
        .height = block.size.height,
    }, host_chrome, size);
}

/// One window's chrome bookkeeping: the last state published to it, so an
/// update that says nothing new is not evaluated in the webview, and a flag so
/// a window is observed once however many times a constructor calls in.
const ChromeSlot = struct {
    window: usize = 0,
    published: ?window_chrome.State = null,
    observed: bool = false,
    /// Block observers are retained by NSNotificationCenter until their token
    /// is removed. Keep every token so close/destroy can give both the slot and
    /// the Objective-C observer objects back instead of leaking five per open.
    observer_tokens: [window_chrome_notifications.len]objc.id = @splat(null),
    /// Craft's own control row on this window, if it drew one.
    host_row: ?NSRect = null,
};

var chrome_slots: [window_registry.capacity]ChromeSlot = @splat(.{});

fn chromeSlot(window: objc.id) ?*ChromeSlot {
    const handle = @intFromPtr(window);
    if (handle == 0) return null;

    for (&chrome_slots) |*slot| {
        if (slot.window == handle) return slot;
        if (slot.window == 0) {
            slot.window = handle;
            return slot;
        }
    }

    // More windows than slots. The seed is still correct for every one of
    // them; only live updates are lost, so this is quiet rather than fatal.
    return null;
}

pub const ChromePublish = enum {
    /// Skip the evaluation when nothing has changed. The usual case: a live
    /// resize sends a notification per frame and the buttons do not move.
    if_changed,
    /// Say it regardless — a fresh document has not been told anything, and
    /// its seed may predate the last change.
    always,
};

/// Measure this window and tell the page inside it.
pub fn publishWindowChrome(window: objc.id, when: ChromePublish) void {
    if (window == null) return;

    const webview = findWebView(msgSend0(window, "contentView")) orelse return;

    // A frameless window is created with an empty style mask, which is also
    // the only way to have no titlebar and no buttons at all.
    // Not titled, rather than no bits at all: a tray popover is a borderless
    // panel whose mask carries NSWindowStyleMaskNonactivatingPanel.
    const frameless = (msgSend0Ulong(window, "styleMask") & 1) == 0;
    const state = measureWindowChrome(window, webview, frameless);

    const slot = chromeSlot(window);
    if (when == .if_changed) {
        if (slot) |s| {
            if (s.published) |last| {
                if (last.eql(state)) return;
            }
        }
    }

    var buffer: [window_chrome.update_script_size]u8 = undefined;
    const script = window_chrome.updateScript(state, &buffer) catch return;

    _ = msgSend2(webview, "evaluateJavaScript:completionHandler:", createNSString(script), @as(?*anyopaque, null));
    if (slot) |s| s.published = state;
}

/// Block ABI, as in `installScrollGestureMonitor` — a notification block takes
/// the notification and returns nothing.
const NotificationBlockLayout = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int,
    invoke: *const fn (*const anyopaque, objc.id) callconv(.c) void,
    descriptor: *const ScrollBlockDescriptor,
};

fn windowChromeChanged(_: *const anyopaque, note: objc.id) callconv(.c) void {
    const window = msgSend0(note, "object");

    // One block serves every notification this window is watched for, so it
    // asks which one arrived. A closing window gives its slot back: the table
    // is fixed-size, and an app that opens and closes windows all day would
    // otherwise fill it with the dead and stop updating the living.
    const name = msgSend0(note, "name");
    if (name != null and msgSendBool1Id(name, "isEqualToString:", createNSString(window_closed_notification))) {
        forgetWindowChrome(window);
        @import("macos_toolbar.zig").forgetWindow(window);
        @import("macos_popover.zig").forgetWindow(window);
        return;
    }

    publishWindowChrome(window, .if_changed);
}

/// Give a closed window's slot back.
fn forgetWindowChrome(window: objc.id) void {
    const handle = @intFromPtr(window);
    if (handle == 0) return;

    for (&chrome_slots) |*slot| {
        if (slot.window != handle) continue;
        const center = msgSend0(getClass("NSNotificationCenter"), "defaultCenter");
        if (center != null) {
            for (slot.observer_tokens) |token| {
                if (token != null) msgSendVoid1(center, "removeObserver:", token);
            }
        }
        slot.* = .{};
        return;
    }
}

const window_chrome_block_descriptor = ScrollBlockDescriptor{ .size = @sizeOf(NotificationBlockLayout) };
var window_chrome_block = NotificationBlockLayout{
    .isa = &_NSConcreteStackBlock,
    .flags = 0,
    .reserved = 0,
    .invoke = windowChromeChanged,
    .descriptor = &window_chrome_block_descriptor,
};

/// Everything that can move the buttons relative to the page.
///
/// `DidBecomeKey` is not a geometry change; it is the first moment a window is
/// certainly on screen and laid out, which is when the seed's measurement —
/// taken while the window was still being assembled — is worth checking.
const window_closed_notification = "NSWindowWillCloseNotification";

const window_chrome_notifications = [_][]const u8{
    "NSWindowDidResizeNotification",
    "NSWindowDidEnterFullScreenNotification",
    "NSWindowDidExitFullScreenNotification",
    "NSWindowDidBecomeKeyNotification",
    window_closed_notification,
};

/// Watch a window for anything that moves its buttons. Idempotent.
pub fn observeWindowChrome(window: objc.id) void {
    if (window == null) return;

    const slot = chromeSlot(window) orelse return;
    if (slot.observed) return;
    slot.observed = true;

    const center = msgSend0(getClass("NSNotificationCenter"), "defaultCenter");
    if (center == null) return;

    for (window_chrome_notifications, 0..) |name, index| {
        // Block observers are owned by the notification centre until this
        // token is passed to `removeObserver:`. A retained window is observed
        // again when reopened, so keeping the token is what makes repeated
        // close/open cycles bounded rather than leaking five objects each.
        slot.observer_tokens[index] = msgSend4(
            center,
            "addObserverForName:object:queue:usingBlock:",
            createNSString(name),
            window,
            @as(objc.id, null),
            @as(objc.id, @ptrCast(&window_chrome_block)),
        );
    }

    publishWindowChrome(window, .always);
}

// ============================================================================
// Trackpad swipe phases → window.craft.gestures
//
// A WKWebView's `wheel` stream has no phase information, so web code has to
// guess where a gesture starts and ends. The usual guess — end it after a short
// idle gap — cannot distinguish a finger still on the trackpad from the
// momentum macOS keeps delivering for over a second afterwards, so a web-side
// swipe settles at the end of momentum instead of at finger-up.
//
// We hold the real NSEvent, so we forward its phases instead. A local event
// monitor sees scroll wheels before they are dispatched; we read the phase and
// pass the event through untouched, so normal scrolling is unaffected.
// ============================================================================

const scroll_gesture = @import("scroll_gesture.zig");

/// Block ABI: { isa, flags, reserved, invoke, descriptor }. Same shape the
/// permissions and focus bridges already use; `_NSConcreteStackBlock` is what
/// Apple resolves a block's isa against, so we can hand AppKit a real block
/// without linking libBlocksRuntime.
const ScrollBlockLayout = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int,
    invoke: *const fn (*const anyopaque, objc.id) callconv(.c) objc.id,
    descriptor: *const ScrollBlockDescriptor,
};

const ScrollBlockDescriptor = extern struct {
    reserved: usize = 0,
    size: usize,
};

extern var _NSConcreteStackBlock: anyopaque;

const ScrollGestureSlot = struct {
    window: objc.id = null,
    state: scroll_gesture.State = .{},
};

var scroll_gesture_slots: [window_registry.capacity]ScrollGestureSlot = @splat(.{});
var scroll_monitor: ?objc.id = null;

fn scrollGestureState(window: objc.id, create: bool) ?*scroll_gesture.State {
    if (window == null) return null;
    for (&scroll_gesture_slots) |*slot| {
        if (slot.window == window) return &slot.state;
    }
    if (!create) return null;
    for (&scroll_gesture_slots) |*slot| {
        if (slot.window == null) {
            slot.window = window;
            return &slot.state;
        }
    }
    return null;
}

fn forgetScrollGesture(window: objc.id) void {
    for (&scroll_gesture_slots) |*slot| {
        if (slot.window == window) {
            slot.* = .{};
            return;
        }
    }
}

test "scroll gesture state is partitioned by window" {
    const first_window: objc.id = @ptrFromInt(0x3000);
    const second_window: objc.id = @ptrFromInt(0x4000);
    defer forgetScrollGesture(first_window);
    defer forgetScrollGesture(second_window);

    const first = scrollGestureState(first_window, true).?;
    const second = scrollGestureState(second_window, true).?;
    try std.testing.expect(first != second);
    try std.testing.expect(first == scrollGestureState(first_window, false).?);
    try std.testing.expect(second == scrollGestureState(second_window, false).?);

    forgetScrollGesture(first_window);
    try std.testing.expect(scrollGestureState(first_window, false) == null);
    try std.testing.expect(scrollGestureState(second_window, false) == second);
}

fn emitSwipe(webview: objc.id, emit: scroll_gesture.Emit) void {
    var buffer: [320]u8 = undefined;
    const js = std.fmt.bufPrint(
        &buffer,
        "window.craft&&window.craft.gestures&&window.craft.gestures._emit({{axis:'horizontal',phase:'{s}',deltaX:{d:.4},deltaY:{d:.4},velocityX:{d:.4},momentum:false}})",
        .{ @tagName(emit.phase), emit.delta_x, emit.delta_y, emit.velocity_x },
    ) catch return;

    // A disappearing webview during teardown is normal, not an error.
    tryEvalJSInWebView(webview, js) catch {};
}

fn scrollMonitorInvoke(_: *const anyopaque, event: objc.id) callconv(.c) objc.id {
    // Always return the event unmodified — we observe, we do not consume.
    // Swallowing it here would break vertical scrolling everywhere.
    if (event == null) return event;

    const window = msgSend0(event, "window");
    const state = scrollGestureState(window, true) orelse return event;
    const webview = webViewForWindow(window) orelse return event;

    const emits = scroll_gesture.step(
        state,
        msgSend0Ulong(event, "phase"),
        msgSend0Ulong(event, "momentumPhase"),
        msgSend0Double(event, "scrollingDeltaX"),
        msgSend0Double(event, "scrollingDeltaY"),
        msgSend0Double(event, "timestamp"),
    );

    for (emits.slice()) |emit| emitSwipe(webview, emit);

    return event;
}

const scroll_block_descriptor = ScrollBlockDescriptor{ .size = @sizeOf(ScrollBlockLayout) };
var scroll_block = ScrollBlockLayout{
    .isa = &_NSConcreteStackBlock,
    .flags = 0,
    .reserved = 0,
    .invoke = scrollMonitorInvoke,
    .descriptor = &scroll_block_descriptor,
};

/// Install the scroll-wheel monitor once per process. Safe to call repeatedly;
/// a second monitor would deliver every gesture twice.
pub fn installScrollGestureMonitor() void {
    if (scroll_monitor != null) return;

    const NSEvent = getClass("NSEvent");
    scroll_monitor = msgSend2(
        NSEvent,
        "addLocalMonitorForEventsMatchingMask:handler:",
        scroll_gesture.NSEventMaskScrollWheel,
        @as(objc.id, @ptrCast(&scroll_block)),
    );
}

// ============================================================================
// Drag regions (#587)
//
// A page marks `data-craft-drag` elements and the injected bridge reports
// where they are (`drag_regions.zig`). This monitor sees each left mouse-down
// before it is dispatched, and when it lands in a region it starts the drag
// from that event, which is what `performWindowDragWithEvent:` needs. The
// event is then consumed, as a titlebar consumes it. Anywhere else the event
// passes through untouched.
// ============================================================================

const drag_regions = @import("drag_regions.zig");
var drag_monitor: objc.id = null;
const NSEventMaskLeftMouseDown: c_ulong = 1 << 1;

fn msgSendPoint(target: anytype, selector: [*:0]const u8) NSPoint {
    const msg = @as(*const fn (@TypeOf(target), objc.SEL) callconv(.c) NSPoint, @ptrCast(&objc.objc_msgSend));
    return msg(target, sel(selector));
}

fn dragMonitorInvoke(_: *const anyopaque, event: objc.id) callconv(.c) objc.id {
    if (event == null) return event;
    const window = msgSend0(event, "window");
    if (window == null) return event;
    const webview = webViewForWindow(window) orelse return event;
    const at = msgSendPoint(event, "locationInWindow");
    const local = msgSendRect1RectId(webview, "convertRect:fromView:", NSRect{ .origin = at, .size = .{ .width = 0, .height = 0 } }, @as(objc.id, null));
    const height = msgSendRect(webview, "bounds").size.height;
    const y = if (msgSendBool(webview, "isFlipped")) local.origin.y else height - local.origin.y;
    if (!drag_regions.hits(@intFromPtr(webview), local.origin.x, y)) return event;

    if (msgSendNSInteger(event, "clickCount") >= 2) {
        // The titlebar's double-click, as System Settings configures it.
        const defaults = msgSend0(getClass("NSUserDefaults"), "standardUserDefaults");
        const value = msgSend1(defaults, "stringForKey:", createNSString("AppleActionOnDoubleClick"));
        const setting: ?[]const u8 = if (value != null) std.mem.span(@as([*:0]const u8, @ptrCast(msgSend0(value, "UTF8String")))) else null;
        switch (drag_regions.doubleClickAction(setting)) {
            .zoom => msgSendVoid1(window, "performZoom:", @as(objc.id, null)),
            .minimize => msgSendVoid1(window, "performMiniaturize:", @as(objc.id, null)),
            .none => {},
        }
        return null;
    }
    msgSendVoid1(window, "performWindowDragWithEvent:", event);
    return null;
}

var drag_block = ScrollBlockLayout{
    .isa = &_NSConcreteStackBlock,
    .flags = 0,
    .reserved = 0,
    .invoke = dragMonitorInvoke,
    .descriptor = &scroll_block_descriptor,
};

/// Install the drag-region monitor once per process. Inert until a page
/// reports a region: `hits` answers false for a webview with none.
pub fn installDragRegionMonitor() void {
    if (drag_monitor != null) return;
    drag_monitor = msgSend2(
        getClass("NSEvent"),
        "addLocalMonitorForEventsMatchingMask:handler:",
        NSEventMaskLeftMouseDown,
        @as(objc.id, @ptrCast(&drag_block)),
    );
}

/// Which of the injected scripts a given window wants.
///
/// `bridge` is always injected; the rest are opt-in because a plain window has
/// no sidebar to bootstrap and no native UI to talk to.
pub const CraftScripts = struct {
    /// Full bridge enables tray/menubar polling. Minimal otherwise.
    full_bridge: bool = false,
    sidebar_bootstrap: bool = false,
    /// How far a `--web-sidebar-material` / `--web-window-material` backdrop
    /// reaches, for the stylesheet that has to lay itself out over it.
    web_material: WebMaterialSpan = .none,
    native_ui: bool = false,
    /// Install `window.craft.gestures` and the NSEvent scroll monitor behind
    /// it. On by default: the registry is inert until the host emits, and a
    /// swipeable sidebar in any window should feel native.
    gestures: bool = true,
    /// What this window's close/minimise/zoom buttons look like to the page
    /// inside it, measured from the window itself — see `measureWindowChrome`.
    ///
    /// Carried here rather than looked up inside `injectCraftScripts` because
    /// it is the one script whose text depends on the window, and a caller that
    /// forgot to measure would otherwise silently seed a page with defaults.
    window_controls: window_chrome.State,
};

/// Cached immutable WKUserScript instances for static embedded bridge bundles so
/// secondary windows, popovers, and settings panes skip UTF-8 -> UTF-16 NSString
/// conversion and WKUserScript allocation on every window open.
var cached_tray_polling_user_script: objc.id = null;
var cached_bridge_user_script: objc.id = null;
var cached_native_ui_user_script: objc.id = null;
var cached_gestures_user_script: objc.id = null;
var cached_sidebar_bootstrap_user_script: objc.id = null;

fn createUserScript(source: []const u8) objc.id {
    const WKUserScript = getClass("WKUserScript");
    const source_str = createNSString(source);
    return msgSend3(
        msgSend0(WKUserScript, "alloc"),
        "initWithSource:injectionTime:forMainFrameOnly:",
        source_str,
        @as(c_long, 0), // WKUserScriptInjectionTimeAtDocumentStart
        @as(c_int, 1), // main frame only
    );
}

/// Add one source string to a content controller as an at-document-start,
/// main-frame-only user script.
fn addUserScriptSource(userContentController: objc.id, source: []const u8) void {
    if (source.len == 0) return;
    const script = createUserScript(source);
    _ = msgSend1(userContentController, "addUserScript:", script);
    // The content controller retains installed user scripts. Balance the
    // creator retain so its eventual teardown can reclaim each script.
    msgSendVoid0(script, "release");
}

/// Add a static embedded source string using a process-lifetime cached WKUserScript.
fn addCachedUserScriptSource(userContentController: objc.id, slot: *objc.id, source: []const u8) void {
    if (source.len == 0) return;
    if (slot.* == null) {
        slot.* = createUserScript(source);
    }
    _ = msgSend1(userContentController, "addUserScript:", slot.*);
}

/// Install Craft's JS into a content controller.
///
/// Every window path goes through here, whether it loads a URL or an HTML
/// string. It used to be split: URL loads used `addUserScript:` while HTML
/// loads spliced `<script>` tags into the markup, because `WKUserScript` does
/// not inject reliably into `loadHTMLString:` when the baseURL is null. That
/// caveat no longer applies — every non-benchmark HTML load passes a real
/// `http://localhost/` baseURL — so the workaround outlived its cause while
/// leaving four copies of the injection logic behind.
///
/// Using `addUserScript:` everywhere also fixes a real bug: spliced tags belong
/// to the one document they were spliced into, so any navigation or reload in
/// an HTML-loaded window dropped `window.craft` entirely. A user script at
/// document-start is re-injected on every navigation.
/// Order is load-bearing: the bootstrap ends by dispatching `craft:ready`, and
/// that event means "the whole surface is installed". So the bootstrap goes
/// **last**, after `window.craft.nativeUI` exists. Three of the four call sites
/// this replaced had it the other way round and fired `craft:ready` before the
/// native UI surface was defined, so anything reacting to the event saw a
/// half-built `window.craft`.
pub fn injectCraftScripts(userContentController: objc.id, scripts: CraftScripts) void {
    if (scripts.full_bridge) {
        addCachedUserScriptSource(userContentController, &cached_tray_polling_user_script, "window.__craftEnableTrayPolling = true;");
    }
    addCachedUserScriptSource(userContentController, &cached_bridge_user_script, getCraftBridgeScriptMinimal());

    // Before anything that might render: a page that knows the platform drew
    // the window buttons does not draw its own, and one that knows where they
    // are lays itself out around them on the first frame.
    var chrome_buffer: [window_chrome.seed_script_size]u8 = undefined;
    if (window_chrome.seedScript(scripts.window_controls, &chrome_buffer)) |seed| {
        addUserScriptSource(userContentController, seed);
    } else |_| {}

    if (scripts.native_ui)
        addCachedUserScriptSource(userContentController, &cached_native_ui_user_script, getNativeUIScript());

    if (scripts.gestures) {
        addCachedUserScriptSource(userContentController, &cached_gestures_user_script, getGesturesScript());
        installScrollGestureMonitor();
    }
    installDragRegionMonitor();

    if (scripts.sidebar_bootstrap)
        addCachedUserScriptSource(userContentController, &cached_sidebar_bootstrap_user_script, getNativeSidebarBootstrapScript());

    switch (scripts.web_material) {
        .none => {},
        .sidebar => addUserScriptSource(userContentController, native_sidebar_bootstrap.spanMarker(.sidebar)),
        .window => addUserScriptSource(userContentController, native_sidebar_bootstrap.spanMarker(.window)),
    }
}

fn optionalBridgeInit(comptime cap: desktop_capabilities.Capability) if (bridgeCompiled(cap)) @TypeOf(null) else void {
    return if (bridgeCompiled(cap)) null else {};
}

/// Storage for bridge handlers (global state).
/// Optional bridges are typed as `void` when pruned via `-Dbridges=...` so Zig
/// never `@import`s them or emits their `export fn` callbacks into `-Dbridges=core`.
var global_tray_bridge: ?*@import("bridge_tray.zig").TrayBridge = null;
var global_window_bridge: ?*@import("bridge_window.zig").WindowBridge = null;
var global_app_bridge: ?*@import("bridge_app.zig").AppBridge = null;
var global_dialog_bridge: if (bridgeCompiled(.dialog)) ?*@import("bridge_dialog.zig").DialogBridge else void = optionalBridgeInit(.dialog);
var global_native_ui_bridge: ?*@import("bridge_native_ui.zig").NativeUIBridge = null;
var global_native_ui_window: ?objc.id = null;
var global_notification_bridge: if (bridgeCompiled(.notification)) ?*@import("bridge_notification.zig").NotificationBridge else void = optionalBridgeInit(.notification);
var global_shortcuts_bridge: if (bridgeCompiled(.shortcuts)) ?*@import("bridge_shortcuts.zig").ShortcutsBridge else void = optionalBridgeInit(.shortcuts);
var global_keystroke_tap_bridge: if (bridgeCompiled(.keystroke_tap)) ?*@import("bridge_keystroke_tap.zig").KeystrokeTapBridge else void = optionalBridgeInit(.keystroke_tap);
var global_menu_bridge: ?*@import("bridge_menu.zig").MenuBridge = null;
var global_updater_bridge: if (bridgeCompiled(.updater)) ?*@import("bridge_updater.zig").UpdaterBridge else void = optionalBridgeInit(.updater);
var global_touchbar_bridge: ?*@import("bridge_touchbar.zig").TouchBarBridge = null;
var global_fs_bridge: if (bridgeCompiled(.fs)) ?*@import("bridge_fs.zig").FSBridge else void = optionalBridgeInit(.fs);
var global_shell_bridge: if (bridgeCompiled(.shell)) ?*@import("bridge_shell.zig").ShellBridge else void = optionalBridgeInit(.shell);
var global_system_bridge: if (bridgeCompiled(.system)) ?*@import("bridge_system.zig").SystemBridge else void = optionalBridgeInit(.system);
var global_power_bridge: if (bridgeCompiled(.power)) ?*@import("bridge_power.zig").PowerBridge else void = optionalBridgeInit(.power);
var global_network_bridge: if (bridgeCompiled(.network)) ?*@import("bridge_network.zig").NetworkBridge else void = optionalBridgeInit(.network);
var global_bluetooth_bridge: if (bridgeCompiled(.bluetooth)) ?*@import("bridge_bluetooth.zig").BluetoothBridge else void = optionalBridgeInit(.bluetooth);
var global_tray_handle_for_bridge: ?*anyopaque = null;
var global_clipboard_bridge: if (bridgeCompiled(.clipboard)) ?*@import("bridge_clipboard.zig").ClipboardBridge else void = optionalBridgeInit(.clipboard);
var global_menubar_collapse_bridge: ?*@import("bridge_menubar.zig").MenubarCollapseBridge = null;
var global_keychain_bridge: if (bridgeCompiled(.keychain)) ?*@import("bridge_keychain.zig").KeychainBridge else void = optionalBridgeInit(.keychain);
var global_screen_bridge: if (bridgeCompiled(.screen)) ?*@import("bridge_screen.zig").ScreenBridge else void = optionalBridgeInit(.screen);
var global_autolaunch_bridge: if (bridgeCompiled(.auto_launch)) ?*@import("bridge_autolaunch.zig").AutoLaunchBridge else void = optionalBridgeInit(.auto_launch);
var global_permissions_bridge: if (bridgeCompiled(.permissions)) ?*@import("bridge_permissions.zig").PermissionsBridge else void = optionalBridgeInit(.permissions);
var global_printing_bridge: if (bridgeCompiled(.printing)) ?*@import("bridge_printing.zig").PrintingBridge else void = optionalBridgeInit(.printing);
var global_speech_bridge: if (bridgeCompiled(.speech)) ?*@import("bridge_speech.zig").SpeechBridge else void = optionalBridgeInit(.speech);
var global_crash_reporter_bridge: if (bridgeCompiled(.crash_reporter)) ?*@import("bridge_crash_reporter.zig").CrashReporterBridge else void = optionalBridgeInit(.crash_reporter);
var global_iap_bridge: if (bridgeCompiled(.iap)) ?*@import("bridge_iap.zig").IAPBridge else void = optionalBridgeInit(.iap);
var global_handoff_bridge: if (bridgeCompiled(.handoff)) ?*@import("bridge_handoff.zig").HandoffBridge else void = optionalBridgeInit(.handoff);
var global_location_bridge: if (bridgeCompiled(.location)) ?*@import("bridge_location.zig").LocationBridge else void = optionalBridgeInit(.location);
var global_screen_capture_bridge: if (bridgeCompiled(.screen_capture)) ?*@import("bridge_screen_capture.zig").ScreenCaptureBridge else void = optionalBridgeInit(.screen_capture);
var global_local_server_bridge: if (bridgeCompiled(.local_server)) ?*@import("bridge_local_server.zig").LocalServerBridge else void = optionalBridgeInit(.local_server);
var global_biometric_bridge: if (bridgeCompiled(.biometric)) ?*@import("bridge_biometric.zig").BiometricBridge else void = optionalBridgeInit(.biometric);
var global_audio_bridge: if (bridgeCompiled(.audio)) ?*@import("bridge_audio.zig").AudioBridge else void = optionalBridgeInit(.audio);
var global_apple_script_bridge: if (bridgeCompiled(.apple_script)) ?*@import("bridge_apple_script.zig").AppleScriptBridge else void = optionalBridgeInit(.apple_script);
var global_file_associations_bridge: if (bridgeCompiled(.file_associations)) ?*@import("bridge_file_associations.zig").FileAssociationsBridge else void = optionalBridgeInit(.file_associations);
var global_tags_bridge: if (bridgeCompiled(.tags)) ?*@import("bridge_tags.zig").TagsBridge else void = optionalBridgeInit(.tags);
var global_pdf_bridge: if (bridgeCompiled(.pdf)) ?*@import("bridge_pdf.zig").PDFBridge else void = optionalBridgeInit(.pdf);
var global_log_bridge: ?*@import("bridge_log.zig").LogBridge = null;
var global_bonjour_bridge: if (bridgeCompiled(.bonjour)) ?*@import("bridge_bonjour.zig").BonjourBridge else void = optionalBridgeInit(.bonjour);
var global_spotlight_bridge: if (bridgeCompiled(.spotlight)) ?*@import("bridge_spotlight.zig").SpotlightBridge else void = optionalBridgeInit(.spotlight);
var global_speech_recognition_bridge: if (bridgeCompiled(.speech_recognition)) ?*@import("bridge_speech_recognition.zig").SpeechRecognitionBridge else void = optionalBridgeInit(.speech_recognition);
var global_vision_bridge: if (bridgeCompiled(.vision)) ?*@import("bridge_vision.zig").VisionBridge else void = optionalBridgeInit(.vision);
var global_midi_bridge: if (bridgeCompiled(.midi)) ?*@import("bridge_midi.zig").MIDIBridge else void = optionalBridgeInit(.midi);
var global_coreml_bridge: if (bridgeCompiled(.coreml)) ?*@import("bridge_coreml.zig").CoreMLBridge else void = optionalBridgeInit(.coreml);
var global_continuity_camera_bridge: if (bridgeCompiled(.continuity_camera)) ?*@import("bridge_continuity_camera.zig").ContinuityCameraBridge else void = optionalBridgeInit(.continuity_camera);
var global_service_menu_bridge: if (bridgeCompiled(.service_menu)) ?*@import("bridge_service_menu.zig").ServiceMenuBridge else void = optionalBridgeInit(.service_menu);
var global_serial_bridge: if (bridgeCompiled(.serial)) ?*@import("bridge_serial.zig").SerialBridge else void = optionalBridgeInit(.serial);
var global_focus_bridge: ?*@import("bridge_focus.zig").FocusBridge = null;
var global_screen_sharing_bridge: if (bridgeCompiled(.screen_sharing)) ?*@import("bridge_screen_sharing.zig").ScreenSharingBridge else void = optionalBridgeInit(.screen_sharing);
var global_prefs_bridge: ?*@import("bridge_prefs.zig").PrefsBridge = null;
var global_capabilities_bridge: ?*@import("bridge_capabilities.zig").CapabilitiesBridge = null;
var global_haptics_bridge: ?*@import("bridge_haptics.zig").HapticsBridge = null;

pub fn setGlobalTrayHandle(handle: *anyopaque) void {
    global_tray_handle_for_bridge = handle;

    // Update bridge if it exists
    if (global_tray_bridge) |bridge| {
        bridge.setTrayHandle(handle);
    }
}

pub fn getGlobalTrayHandle() ?*anyopaque {
    return global_tray_handle_for_bridge;
}

pub fn setupBridgeHandlers(allocator: std.mem.Allocator, tray_handle: ?*anyopaque, window_handle: ?*anyopaque) !void {
    const TrayBridge = @import("bridge_tray.zig").TrayBridge;
    const WindowBridge = @import("bridge_window.zig").WindowBridge;
    const AppBridge = @import("bridge_app.zig").AppBridge;

    // Initialize bridges
    if (global_tray_bridge == null) {
        global_tray_bridge = try allocator.create(TrayBridge);
        global_tray_bridge.?.* = TrayBridge.init(allocator);
    }

    if (global_window_bridge == null) {
        global_window_bridge = try allocator.create(WindowBridge);
        global_window_bridge.?.* = WindowBridge.init(allocator);
    }

    if (global_app_bridge == null) {
        global_app_bridge = try allocator.create(AppBridge);
        global_app_bridge.?.* = AppBridge.init(allocator);
    }

    // All remaining desktop bridges (including nativeUI) are lazily initialized
    // on first dispatch in `handleBridgeMessageJSON`, avoiding ~49 upfront heap
    // allocations on cold startup. Still advertise `.fs_change` when `fs` is
    // compiled in and permitted.
    if (comptime bridgeCompiled(.fs)) {
        if (desktop_capabilities.allowsNamespace("fs")) {
            _ = @import("capabilities.zig").registerEmitter(.fs_change);
        }
    }

    // theme + dragOut + deepLink: native modules with their own state, no
    // shared bridge struct — they install handlers directly via init().
    @import("macos_theme.zig").install();
    @import("macos_drag_out.zig").install();
    @import("macos_deep_link.zig").install();

    // Set handles - use parameter or global
    const tray_h = tray_handle orelse global_tray_handle_for_bridge;
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
        std.debug.print("[Bridge] setupBridgeHandlers: tray_handle param={*}, global={*}, resolved={*}\n", .{ @as(?*anyopaque, tray_handle), global_tray_handle_for_bridge, tray_h });
    }
    if (tray_h) |handle| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Setting tray handle on bridge: {*}\n", .{handle});
        global_tray_bridge.?.setTrayHandle(handle);

        // Menu-bar management is opt-in through craft.menubar.init().
        // An ordinary tray app must never insert a divider or displace other apps.
    } else {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] WARNING: No tray handle available!\n", .{});
    }

    if (window_handle) |handle| {
        global_window_bridge.?.setWindowHandle(handle);
        // Remember window handle so lazily-initialized nativeUI bridge receives it.
        const window_id: objc.id = @ptrCast(@alignCast(handle));
        global_native_ui_window = window_id;
        if (global_native_ui_bridge) |bridge| {
            bridge.setWindow(window_id);
        }

        // Install window-events delegate so JS receives focus/blur/move/
        // resize/close. Idempotent at the class level; per-window the
        // delegate gets attached on every call.
        @import("macos_window_events.zig").install(window_id);
    }
}

/// Try to evaluate JavaScript (may fail silently)
/// Evaluate script in the webview a reply belongs to.
///
/// The webview that posted the message being served, when there is one — the
/// dispatcher reads it off the `WKScriptMessage`. Otherwise the global one,
/// which is what everything not driven by a page still means: a tray item, a
/// menu action, a notification callback.
///
/// This is what makes two windows possible. `evaluateJavaScript` on the wrong
/// webview does not fail; it resolves a promise in a page that never made the
/// call, and leaves the page that did waiting for a reply that has already been
/// delivered somewhere else.
pub fn tryEvalJS(js_code: []const u8) !void {
    const webview = getMessageWebView() orelse return error.NoWebView;
    try tryEvalJSInWebView(webview, js_code);
}

/// Evaluate JavaScript in a specific page. Native controls use this after the
/// bridge dispatch that created them has returned, when `window_context` no
/// longer identifies the page that owns the control.
pub fn tryEvalJSInWebView(webview: objc.id, js_code: []const u8) !void {
    if (webview == null) return error.NoWebView;
    const js_str = createNSString(js_code);
    _ = msgSend2(webview, "evaluateJavaScript:completionHandler:", js_str, null);
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Bridge] Executed JS: {s}\n", .{js_code});
}

/// Evaluate JavaScript in the active WebView without writing debug logs.
/// Used for sensitive payloads (such as global keystroke tap events) that must
/// never be logged to stdout, stderr, or system logs even in debug builds.
pub fn tryEvalJSSilent(js_code: []const u8) !void {
    const webview = getMessageWebView() orelse return error.NoWebView;
    try tryEvalJSSilentInWebView(webview, js_code);
}

/// Evaluate JavaScript in a specific WebView without writing debug logs.
pub fn tryEvalJSSilentInWebView(webview: objc.id, js_code: []const u8) !void {
    if (webview == null) return error.NoWebView;
    const js_str = createNSString(js_code);
    _ = msgSend2(webview, "evaluateJavaScript:completionHandler:", js_str, null);
}

/// Completion block for `WKWebView.evaluateJavaScript`. The reply webview is
/// retained explicitly before the asynchronous call and released exactly once
/// when WebKit invokes the block; a plain C pointer capture would otherwise
/// become dangling if its window closed while the script was running.
const JavaScriptReplyBlock = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int,
    invoke: *const fn (*const anyopaque, objc.id, objc.id) callconv(.c) void,
    descriptor: *const ScrollBlockDescriptor,
    reply_webview: objc.id,
    request_id: i64,
};

const javascript_reply_block_descriptor = ScrollBlockDescriptor{ .size = @sizeOf(JavaScriptReplyBlock) };

fn evaluateReply(webview: objc.id, source: []const u8) void {
    if (webview == null) return;
    _ = msgSend2(
        webview,
        "evaluateJavaScript:completionHandler:",
        createNSString(source),
        @as(objc.id, null),
    );
}

fn sendJavaScriptEvaluationError(reply_webview: objc.id, request_id: ?u64, message: []const u8) void {
    const allocator = std.heap.c_allocator;
    var context = bridge_error.ErrorContext.init(
        bridge_error.BridgeError.NativeCallFailed,
        "executeJavaScript",
        message,
    );
    context.request_id = request_id;
    const json = context.toJSON(allocator) catch return;
    defer allocator.free(json);
    const js = std.fmt.allocPrint(
        allocator,
        "if(window.__craftBridgeError)window.__craftBridgeError({s});",
        .{json},
    ) catch return;
    defer allocator.free(js);
    evaluateReply(reply_webview, js);
}

fn javascriptDidFinish(raw_block: *const anyopaque, result: objc.id, error_object: objc.id) callconv(.c) void {
    const block: *const JavaScriptReplyBlock = @ptrCast(@alignCast(raw_block));
    const reply_webview = block.reply_webview;
    defer msgSendVoid0(reply_webview, "release");

    const allocator = std.heap.c_allocator;
    const request_id: ?u64 = if (block.request_id < 0) null else @intCast(block.request_id);

    if (error_object != null) {
        sendJavaScriptEvaluationError(reply_webview, request_id, "JavaScript evaluation failed");
        return;
    }

    var result_json: []const u8 = "null";
    var result_string: objc.id = null;
    defer if (result_string != null) msgSendVoid0(result_string, "release");

    if (result != null) {
        // `dataWithJSONObject:` raises an Objective-C exception for unsupported
        // graphs (for example a DOM node). Validate a one-element wrapper first
        // because `isValidJSONObject:` otherwise rejects valid scalar results.
        const serialization = getClass("NSJSONSerialization");
        const wrapper = msgSend1(getClass("NSArray"), "arrayWithObject:", result);
        if (wrapper == null or !msgSendBool1Id(serialization, "isValidJSONObject:", wrapper)) {
            sendJavaScriptEvaluationError(
                reply_webview,
                request_id,
                "JavaScript returned a value that cannot be encoded as JSON",
            );
            return;
        }

        // FragmentsAllowed admits the scalar values WebKit commonly returns
        // (`document.title`, booleans, numbers), not only arrays/dictionaries.
        const data = msgSend3(
            serialization,
            "dataWithJSONObject:options:error:",
            result,
            @as(c_ulong, 4), // NSJSONWritingFragmentsAllowed
            @as(objc.id, null),
        );
        if (data == null) {
            sendJavaScriptEvaluationError(
                reply_webview,
                request_id,
                "JavaScript returned a value that cannot be encoded as JSON",
            );
            return;
        }

        result_string = msgSend2(
            msgSend0(getClass("NSString"), "alloc"),
            "initWithData:encoding:",
            data,
            @as(c_ulong, 4), // NSUTF8StringEncoding
        );
        if (result_string == null) {
            sendJavaScriptEvaluationError(reply_webview, request_id, "Failed to encode the JavaScript result as UTF-8");
            return;
        }
        const c_string = msgSend0(result_string, "UTF8String");
        if (c_string == null) {
            sendJavaScriptEvaluationError(reply_webview, request_id, "Failed to read the JavaScript result as UTF-8");
            return;
        }
        result_json = std.mem.span(@as([*:0]const u8, @ptrCast(c_string)));
    }

    const js = @import("bridge_error.zig").formatResultJS(
        allocator,
        "executeJavaScript",
        result_json,
        request_id,
    ) catch return;
    defer allocator.free(js);
    evaluateReply(reply_webview, js);
}

/// Start an asynchronous evaluation in `target_webview` and settle the
/// correlated request in `reply_webview` when WebKit finishes.
pub fn evaluateJavaScriptWithReply(
    target_webview: objc.id,
    reply_webview: objc.id,
    code: []const u8,
    request_id: ?u64,
) void {
    if (target_webview == null or reply_webview == null) return;
    _ = msgSend0(reply_webview, "retain");

    var block = JavaScriptReplyBlock{
        .isa = &_NSConcreteStackBlock,
        .flags = 0,
        .reserved = 0,
        .invoke = javascriptDidFinish,
        .descriptor = &javascript_reply_block_descriptor,
        .reply_webview = reply_webview,
        .request_id = if (request_id) |id| @intCast(id) else -1,
    };
    _ = msgSend2(
        target_webview,
        "evaluateJavaScript:completionHandler:",
        createNSString(code),
        @as(objc.id, @ptrCast(&block)),
    );
}

/// `text` as a quoted JSON string.
///
/// Every control byte is escaped, not just `\n`, `\r` and `\t`: the bridges
/// that receive this parse it with `std.json`, which rejects a raw control
/// character inside a string, so a `\b` or `\u0001` the page sent would turn
/// the whole payload into `InvalidJSON`.
fn appendJsonString(allocator: std.mem.Allocator, buf: *std.ArrayListUnmanaged(u8), text: []const u8) !void {
    try buf.append(allocator, '"');
    for (text) |char| {
        switch (char) {
            '"' => try buf.appendSlice(allocator, "\\\""),
            '\\' => try buf.appendSlice(allocator, "\\\\"),
            '\n' => try buf.appendSlice(allocator, "\\n"),
            '\r' => try buf.appendSlice(allocator, "\\r"),
            '\t' => try buf.appendSlice(allocator, "\\t"),
            0...0x08, 0x0B, 0x0C, 0x0E...0x1F => {
                var esc_buf: [6]u8 = undefined;
                try buf.appendSlice(allocator, std.fmt.bufPrint(&esc_buf, "\\u{x:0>4}", .{char}) catch unreachable);
            },
            else => try buf.append(allocator, char),
        }
    }
    try buf.append(allocator, '"');
}

fn ensureBridge(comptime T: type, slot: *?*T, allocator: std.mem.Allocator) !*T {
    if (slot.*) |existing| return existing;
    const ptr = try allocator.create(T);
    ptr.* = T.init(allocator);
    slot.* = ptr;
    return ptr;
}

fn appendJsonValue(allocator: std.mem.Allocator, buf: *std.ArrayListUnmanaged(u8), value: std.json.Value) !void {
    switch (value) {
        .null => try buf.appendSlice(allocator, "null"),
        .bool => |b| try buf.appendSlice(allocator, if (b) "true" else "false"),
        .integer => |i| {
            var num_buf: [32]u8 = undefined;
            const num_str = std.fmt.bufPrint(&num_buf, "{d}", .{i}) catch return error.OutOfMemory;
            try buf.appendSlice(allocator, num_str);
        },
        .float => |f| {
            var num_buf: [64]u8 = undefined;
            const num_str = std.fmt.bufPrint(&num_buf, "{d}", .{f}) catch return error.OutOfMemory;
            try buf.appendSlice(allocator, num_str);
        },
        .number_string => |s| try buf.appendSlice(allocator, s),
        .string => |s| try appendJsonString(allocator, buf, s),
        .array => |arr| {
            try buf.append(allocator, '[');
            for (arr.items, 0..) |item, i| {
                if (i > 0) try buf.append(allocator, ',');
                try appendJsonValue(allocator, buf, item);
            }
            try buf.append(allocator, ']');
        },
        .object => |obj| {
            try buf.append(allocator, '{');
            var it = obj.iterator();
            var first = true;
            while (it.next()) |entry| {
                if (!first) try buf.append(allocator, ',');
                first = false;
                try appendJsonString(allocator, buf, entry.key_ptr.*);
                try buf.append(allocator, ':');
                try appendJsonValue(allocator, buf, entry.value_ptr.*);
            }
            try buf.append(allocator, '}');
        },
    }
}

/// Convert a JSON Value to string into one buffer (zero per-element allocations).
fn jsonValueToString(allocator: std.mem.Allocator, value: std.json.Value) ![]const u8 {
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buf.deinit(allocator);
    try appendJsonValue(allocator, &buf, value);
    return buf.toOwnedSlice(allocator);
}

test "a structured payload re-renders as JSON std.json reads back unchanged" {
    // The fs bridge parses what this produces with `std.json`, so anything it
    // renders that `std.json` rejects — a raw control byte, an unescaped quote
    // in a key — fails the call as `InvalidJSON` instead of reaching the file.
    const source =
        \\{"path":"/tmp/a\"b","data":"line\nnext\ttab \\ \b\f\u0001 caf\u00e9","k\"ey":[1,true,null]}
    ;
    const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, source, .{});
    defer parsed.deinit();

    const rendered = try jsonValueToString(std.testing.allocator, parsed.value);
    defer std.testing.allocator.free(rendered);
    const reparsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, rendered, .{});
    defer reparsed.deinit();

    const obj = reparsed.value.object;
    try std.testing.expectEqualStrings("/tmp/a\"b", obj.get("path").?.string);
    try std.testing.expectEqualStrings("line\nnext\ttab \\ \x08\x0c\x01 caf\u{e9}", obj.get("data").?.string);
    try std.testing.expectEqual(@as(usize, 3), obj.get("k\"ey").?.array.items.len);
}

const compiled_desktop_bridges_mask: desktop_capabilities.Mask = if (@hasDecl(@import("root"), "craft_desktop_bridges_mask"))
    @import("root").craft_desktop_bridges_mask
else
    desktop_capabilities.all_mask;

fn bridgeCompiled(comptime cap: desktop_capabilities.Capability) bool {
    return (compiled_desktop_bridges_mask & desktop_capabilities.bit(cap)) != 0;
}

/// Handle properly formatted JSON messages
pub fn handleBridgeMessageJSON(json_str: []const u8) !void {
    // Skip logging pollActions to reduce noise
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
        if (std.mem.indexOf(u8, json_str, "pollActions") == null) {
            std.debug.print("[Bridge] Received JSON message: {s}\n", .{json_str});
        }
    }

    // Parse JSON to extract type, action, and data
    const allocator = std.heap.c_allocator;
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, json_str, .{}) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] JSON parse error: {any}\n", .{err});
        return err;
    };
    defer parsed.deinit();

    const root = switch (parsed.value) {
        .object => |obj| obj,
        else => return error.InvalidBridgeMessage,
    };

    // Extract type and action (short keys: t, a, d)
    const msg_type_val = root.get("t") orelse {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Missing 't' field in JSON\n", .{});
        return error.MissingType;
    };
    const action_val = root.get("a") orelse {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Missing 'a' field in JSON\n", .{});
        return error.MissingAction;
    };

    const msg_type = switch (msg_type_val) {
        .string => |value| value,
        else => return error.InvalidBridgeMessage,
    };
    const action = switch (action_val) {
        .string => |value| value,
        else => return error.InvalidBridgeMessage,
    };

    // The call this message is, so the reply can name it instead of leaving
    // `craft-bridge.js` to guess by action name. Recorded here, once, rather
    // than passed down through 267 reply sites that would each have to
    // remember to forward it. See `request_context.zig`.
    //
    // Pushed unconditionally — a message with no `i` pushes null, so it
    // shadows an enclosing request instead of inheriting an id that is not
    // its own. The pop is deferred because dispatch below can fail anywhere.
    request_context.push(request_context.fromEnvelope(root));
    defer request_context.pop();

    // Extract data if present - could be string, object, array, or missing
    var data_json_str: []const u8 = "";
    var data_needs_free: bool = false;
    if (root.get("d")) |data_val| {
        switch (data_val) {
            // If data is already a string, use it directly (common case for JSON data)
            .string => |s| {
                data_json_str = s;
                data_needs_free = false;
            },
            // For other types, convert to JSON string
            else => {
                data_json_str = try jsonValueToString(allocator, data_val);
                data_needs_free = true;
            },
        }
    }
    defer if (data_needs_free and data_json_str.len > 0) allocator.free(data_json_str);

    // The window and app bridges take their payload as an optional, and `d` is
    // absent for the many actions that need none. An empty string would clear
    // the `orelse MissingData` guard and then fail JSON parsing instead, which
    // reports the wrong cause.
    const data_opt: ?[]const u8 = if (data_json_str.len > 0) data_json_str else null;

    // Enforce desktop capability policy centrally before dispatching any bridge.
    if (!desktop_capabilities.allowsNamespace(msg_type)) {
        bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
        return;
    }

    // Route to appropriate bridge (lazily initializing non-core bridges on first use;
    // optional bridges are pruned at comptime when excluded via `-Dbridges=...`).
    if (std.mem.eql(u8, msg_type, "tray")) {
        const bridge = try ensureBridge(@import("bridge_tray.zig").TrayBridge, &global_tray_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "window")) {
        const bridge = try ensureBridge(@import("bridge_window.zig").WindowBridge, &global_window_bridge, allocator);
        bridge.handleMessageWithDataReporting(action, data_opt);
    } else if (std.mem.eql(u8, msg_type, "app")) {
        const bridge = try ensureBridge(@import("bridge_app.zig").AppBridge, &global_app_bridge, allocator);
        try bridge.handleMessageWithData(action, data_opt);
    } else if (std.mem.eql(u8, msg_type, "nativeUI")) {
        const was_null = global_native_ui_bridge == null;
        const bridge = try ensureBridge(@import("bridge_native_ui.zig").NativeUIBridge, &global_native_ui_bridge, allocator);
        if (was_null) {
            if (global_native_ui_window) |win| bridge.setWindow(win);
        }
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "notification")) {
        if (comptime bridgeCompiled(.notification)) {
            const bridge = try ensureBridge(@import("bridge_notification.zig").NotificationBridge, &global_notification_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "shortcuts")) {
        if (comptime bridgeCompiled(.shortcuts)) {
            const bridge = try ensureBridge(@import("bridge_shortcuts.zig").ShortcutsBridge, &global_shortcuts_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "keystrokeTap")) {
        if (comptime bridgeCompiled(.keystroke_tap)) {
            const bridge = try ensureBridge(@import("bridge_keystroke_tap.zig").KeystrokeTapBridge, &global_keystroke_tap_bridge, allocator);
            bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "menu")) {
        const bridge = try ensureBridge(@import("bridge_menu.zig").MenuBridge, &global_menu_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "updater")) {
        if (comptime bridgeCompiled(.updater)) {
            const bridge = try ensureBridge(@import("bridge_updater.zig").UpdaterBridge, &global_updater_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "touchbar")) {
        const bridge = try ensureBridge(@import("bridge_touchbar.zig").TouchBarBridge, &global_touchbar_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "fs")) {
        if (comptime bridgeCompiled(.fs)) {
            const bridge = try ensureBridge(@import("bridge_fs.zig").FSBridge, &global_fs_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "shell")) {
        if (comptime bridgeCompiled(.shell)) {
            const bridge = try ensureBridge(@import("bridge_shell.zig").ShellBridge, &global_shell_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "dialog")) {
        if (comptime bridgeCompiled(.dialog)) {
            const bridge = try ensureBridge(@import("bridge_dialog.zig").DialogBridge, &global_dialog_bridge, allocator);
            try bridge.handleMessageWithData(action, data_opt);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "clipboard")) {
        if (comptime bridgeCompiled(.clipboard)) {
            const bridge = try ensureBridge(@import("bridge_clipboard.zig").ClipboardBridge, &global_clipboard_bridge, allocator);
            try bridge.handleMessageWithData(action, data_opt);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "menubarCollapse")) {
        const bridge = try ensureBridge(@import("bridge_menubar.zig").MenubarCollapseBridge, &global_menubar_collapse_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "power")) {
        if (comptime bridgeCompiled(.power)) {
            const bridge = try ensureBridge(@import("bridge_power.zig").PowerBridge, &global_power_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "network")) {
        if (comptime bridgeCompiled(.network)) {
            const bridge = try ensureBridge(@import("bridge_network.zig").NetworkBridge, &global_network_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "dragOut")) {
        try @import("macos_drag_out.zig").handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "system")) {
        if (comptime bridgeCompiled(.system)) {
            const bridge = try ensureBridge(@import("bridge_system.zig").SystemBridge, &global_system_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "bluetooth")) {
        if (comptime bridgeCompiled(.bluetooth)) {
            const bridge = try ensureBridge(@import("bridge_bluetooth.zig").BluetoothBridge, &global_bluetooth_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "keychain")) {
        if (comptime bridgeCompiled(.keychain)) {
            const bridge = try ensureBridge(@import("bridge_keychain.zig").KeychainBridge, &global_keychain_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "screen")) {
        if (comptime bridgeCompiled(.screen)) {
            const bridge = try ensureBridge(@import("bridge_screen.zig").ScreenBridge, &global_screen_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "autoLaunch")) {
        if (comptime bridgeCompiled(.auto_launch)) {
            const bridge = try ensureBridge(@import("bridge_autolaunch.zig").AutoLaunchBridge, &global_autolaunch_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "permissions")) {
        if (comptime bridgeCompiled(.permissions)) {
            const bridge = try ensureBridge(@import("bridge_permissions.zig").PermissionsBridge, &global_permissions_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "printing")) {
        if (comptime bridgeCompiled(.printing)) {
            const bridge = try ensureBridge(@import("bridge_printing.zig").PrintingBridge, &global_printing_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "speech")) {
        if (comptime bridgeCompiled(.speech)) {
            const bridge = try ensureBridge(@import("bridge_speech.zig").SpeechBridge, &global_speech_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "crashReporter")) {
        if (comptime bridgeCompiled(.crash_reporter)) {
            const bridge = try ensureBridge(@import("bridge_crash_reporter.zig").CrashReporterBridge, &global_crash_reporter_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "iap")) {
        if (comptime bridgeCompiled(.iap)) {
            const bridge = try ensureBridge(@import("bridge_iap.zig").IAPBridge, &global_iap_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "handoff")) {
        if (comptime bridgeCompiled(.handoff)) {
            const bridge = try ensureBridge(@import("bridge_handoff.zig").HandoffBridge, &global_handoff_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "location")) {
        if (comptime bridgeCompiled(.location)) {
            const bridge = try ensureBridge(@import("bridge_location.zig").LocationBridge, &global_location_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "screenCapture")) {
        if (comptime bridgeCompiled(.screen_capture)) {
            const bridge = try ensureBridge(@import("bridge_screen_capture.zig").ScreenCaptureBridge, &global_screen_capture_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "localServer")) {
        if (comptime bridgeCompiled(.local_server)) {
            const bridge = try ensureBridge(@import("bridge_local_server.zig").LocalServerBridge, &global_local_server_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "biometric")) {
        if (comptime bridgeCompiled(.biometric)) {
            const bridge = try ensureBridge(@import("bridge_biometric.zig").BiometricBridge, &global_biometric_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "audio")) {
        if (comptime bridgeCompiled(.audio)) {
            const bridge = try ensureBridge(@import("bridge_audio.zig").AudioBridge, &global_audio_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "appleScript")) {
        if (comptime bridgeCompiled(.apple_script)) {
            const bridge = try ensureBridge(@import("bridge_apple_script.zig").AppleScriptBridge, &global_apple_script_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "fileAssociations")) {
        if (comptime bridgeCompiled(.file_associations)) {
            const bridge = try ensureBridge(@import("bridge_file_associations.zig").FileAssociationsBridge, &global_file_associations_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "tags")) {
        if (comptime bridgeCompiled(.tags)) {
            const bridge = try ensureBridge(@import("bridge_tags.zig").TagsBridge, &global_tags_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "pdf")) {
        if (comptime bridgeCompiled(.pdf)) {
            const bridge = try ensureBridge(@import("bridge_pdf.zig").PDFBridge, &global_pdf_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "log")) {
        const bridge = try ensureBridge(@import("bridge_log.zig").LogBridge, &global_log_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "bonjour")) {
        if (comptime bridgeCompiled(.bonjour)) {
            const bridge = try ensureBridge(@import("bridge_bonjour.zig").BonjourBridge, &global_bonjour_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "spotlight")) {
        if (comptime bridgeCompiled(.spotlight)) {
            const bridge = try ensureBridge(@import("bridge_spotlight.zig").SpotlightBridge, &global_spotlight_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "speechRecognition")) {
        if (comptime bridgeCompiled(.speech_recognition)) {
            const bridge = try ensureBridge(@import("bridge_speech_recognition.zig").SpeechRecognitionBridge, &global_speech_recognition_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "vision")) {
        if (comptime bridgeCompiled(.vision)) {
            const bridge = try ensureBridge(@import("bridge_vision.zig").VisionBridge, &global_vision_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "midi")) {
        if (comptime bridgeCompiled(.midi)) {
            const bridge = try ensureBridge(@import("bridge_midi.zig").MIDIBridge, &global_midi_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "coreml")) {
        if (comptime bridgeCompiled(.coreml)) {
            const bridge = try ensureBridge(@import("bridge_coreml.zig").CoreMLBridge, &global_coreml_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "continuityCamera")) {
        if (comptime bridgeCompiled(.continuity_camera)) {
            const bridge = try ensureBridge(@import("bridge_continuity_camera.zig").ContinuityCameraBridge, &global_continuity_camera_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "serviceMenu")) {
        if (comptime bridgeCompiled(.service_menu)) {
            const bridge = try ensureBridge(@import("bridge_service_menu.zig").ServiceMenuBridge, &global_service_menu_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "serial")) {
        if (comptime bridgeCompiled(.serial)) {
            const bridge = try ensureBridge(@import("bridge_serial.zig").SerialBridge, &global_serial_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "focus")) {
        const bridge = try ensureBridge(@import("bridge_focus.zig").FocusBridge, &global_focus_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "screenSharing")) {
        if (comptime bridgeCompiled(.screen_sharing)) {
            const bridge = try ensureBridge(@import("bridge_screen_sharing.zig").ScreenSharingBridge, &global_screen_sharing_bridge, allocator);
            try bridge.handleMessage(action, data_json_str);
        } else bridge_error.sendErrorToJS(allocator, action, bridge_error.BridgeError.CapabilityDisabled);
    } else if (std.mem.eql(u8, msg_type, "timers")) {
        @import("bridge_timers.zig").handleMessage(std.heap.c_allocator, action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "prefs")) {
        const bridge = try ensureBridge(@import("bridge_prefs.zig").PrefsBridge, &global_prefs_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "capabilities")) {
        const bridge = try ensureBridge(@import("bridge_capabilities.zig").CapabilitiesBridge, &global_capabilities_bridge, allocator);
        try bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "haptics")) {
        // Reports its own failures, so there is nothing to `try`.
        const bridge = try ensureBridge(@import("bridge_haptics.zig").HapticsBridge, &global_haptics_bridge, allocator);
        bridge.handleMessage(action, data_json_str);
    } else if (std.mem.eql(u8, msg_type, "debug")) {
        // Handle debug messages
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
            if (root.get("message")) |msg_val| {
                if (msg_val == .string) std.debug.print("[JS Debug] {s}\n", .{msg_val.string});
            } else if (root.get("msg")) |msg_val| {
                if (msg_val == .string) std.debug.print("[JS Debug] {s}\n", .{msg_val.string});
            }
        }
    } else {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("Unknown message type: {s}\n", .{msg_type});
    }
}

/// Callback for WKScriptMessageHandler
export fn didReceiveScriptMessage(self: objc.id, _: objc.SEL, userContentController: objc.id, message: objc.id) void {
    _ = self;
    _ = userContentController;

    // Which window this came from, before anything is dispatched.
    //
    // A `WKScriptMessage` carries the webview that posted it, and a webview
    // knows its window, so the sender is already in the message — the page
    // neither has to say nor gets to choose. Every window action then acts on
    // the window that asked for it rather than on whichever handle the global
    // bridge was built with, which is the difference between a Settings window
    // closing itself and closing the main window.
    //
    // Pushed unconditionally, including the zero a detached webview gives, so
    // an unknown sender shadows an enclosing frame instead of inheriting it.
    const sender = sendingWebView(message);
    if (!bridgeFrameAllowed(msgSend0(message, "webView"), msgSend0(message, "frameInfo"))) {
        std.log.warn("refused native bridge message from an untrusted origin or child frame", .{});
        return;
    }
    window_context.push(sender.window, sender.webview);
    defer window_context.pop();

    // Get the message body (should be a JSON object/dictionary or UTF-8 JSON string from JavaScript)
    const body = msgSend0(message, "body");
    if (body == null) return;

    // Fast path: if JS already posted a JSON string, read its UTF-8 bytes directly
    // without allocating NSData or running NSJSONSerialization.
    const NSString = getClass("NSString");
    if (msgSendBool1Id(body, "isKindOfClass:", NSString)) {
        const raw_cstr = msgSend0(body, "UTF8String");
        if (raw_cstr == null) return;
        const json_str = std.mem.span(@as([*:0]const u8, @ptrCast(raw_cstr)));
        handleBridgeMessageJSON(json_str) catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[Bridge] Error handling JSON message: {}\n", .{err});
        };
        return;
    }

    // Validate before invoking NSJSONSerialization: passing a non-container or
    // NaN/Infinity payload to dataWithJSONObject:options:error: throws an
    // uncaught NSInvalidArgumentException in Foundation.
    const NSJSONSerialization = getClass("NSJSONSerialization");
    if (!msgSendBool1Id(NSJSONSerialization, "isValidJSONObject:", body)) {
        std.log.warn("refused invalid native bridge payload (not a valid JSON container)", .{});
        return;
    }

    const options: c_ulong = 0; // compact JSON
    const json_data = msgSend3(NSJSONSerialization, "dataWithJSONObject:options:error:", body, options, null);
    if (json_data == null) {
        std.log.warn("failed to serialize native bridge payload to JSON", .{});
        return;
    }

    // Read NSData bytes directly without creating an intermediate NSString copy.
    const raw_bytes = msgSend0(json_data, "bytes");
    const byte_len: usize = @intCast(msgSendULong(json_data, "length"));
    if (raw_bytes == null or byte_len == 0) return;
    const json_str: []const u8 = @as([*]const u8, @ptrCast(raw_bytes))[0..byte_len];

    handleBridgeMessageJSON(json_str) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Error handling JSON message: {}\n", .{err});
    };
}

/// The webview inside a window, or null if it holds none.
///
/// For everything that starts at a window — a delegate callback, an activation
/// change — and has to reach the page in *that* window rather than the last one
/// craft happened to build.
pub fn webViewForWindow(window: objc.id) ?objc.id {
    if (window == null) return null;
    return findWebView(msgSend0(window, "contentView"));
}

/// Who posted a `WKScriptMessage`: the webview, and the window it is in.
///
/// A webview that has been removed from its window — which happens during
/// teardown, and to the offscreen views AppKit keeps — answers nil for
/// `window`, and zero is the honest reading of that: unknown, not "the main
/// one".
const Sender = struct { window: window_context.Handle, webview: window_context.Handle };

fn sendingWebView(message: objc.id) Sender {
    const webview = msgSend0(message, "webView");
    if (webview == null) return .{ .window = 0, .webview = 0 };
    return .{
        .window = @intFromPtr(msgSend0(webview, "window")),
        .webview = @intFromPtr(webview),
    };
}

/// Create and register the script message handler with WKUserContentController
extern "c" fn craft_install_webview_capture(
    controller: objc.id,
    allowed: *const fn (objc.id, objc.id) callconv(.c) bool,
) void;
extern "c" fn craft_install_external_cookie_relay(
    controller: objc.id,
    socket: objc.id,
    cookie: objc.id,
    allowed: *const fn (objc.id, objc.id) callconv(.c) bool,
) void;

extern "c" fn craft_install_embedded_element(
    controller: objc.id,
    allowed: *const fn (objc.id, objc.id) callconv(.c) bool,
) void;

fn trustedMainFrameAllowed(webview: objc.id, frame: objc.id) callconv(.c) bool {
    return bridgeFrameAllowed(webview, frame);
}

pub fn setupScriptMessageHandler(userContentController: objc.id) !void {
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Bridge] Setting up WKScriptMessageHandler...\n", .{});

    // Create a custom class at runtime that implements WKScriptMessageHandler
    const superclass = getClass("NSObject");
    const className = "CraftScriptMessageHandler";

    // Try to get existing class first (in case we're called multiple times)
    var handlerClass = objc.objc_getClass(className);

    if (handlerClass == null) {
        // Allocate a new class pair
        handlerClass = objc.objc_allocateClassPair(@ptrCast(superclass), className, 0);

        if (handlerClass == null) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[Bridge] Failed to allocate class pair\n", .{});
            return error.ClassAllocationFailed;
        }

        // Add the method: userContentController:didReceiveScriptMessage:
        const method_sel = objc.sel_registerName("userContentController:didReceiveScriptMessage:");
        const method_imp: objc.IMP = @ptrCast(@constCast(&didReceiveScriptMessage));
        const method_types: [*c]const u8 = "v@:@@";
        const method_added = objc.class_addMethod(
            @ptrCast(@alignCast(handlerClass)),
            method_sel,
            method_imp,
            method_types,
        );

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
            if (!method_added) {
                std.debug.print("[Bridge] Failed to add method\n", .{});
            }
        }

        // Register the class
        objc.objc_registerClassPair(@ptrCast(handlerClass));
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Bridge] Registered CraftScriptMessageHandler class\n", .{});
    }

    // Create an instance of our handler
    const handler_class_id: objc.id = @ptrCast(@alignCast(handlerClass));
    const handler = msgSend0(msgSend0(handler_class_id, "alloc"), "init");

    // Add the handler to the user content controller
    const handler_name = createNSString("craft");
    msgSendVoid2(userContentController, "addScriptMessageHandler:name:", handler, handler_name);
    craft_install_webview_capture(userContentController, trustedMainFrameAllowed);
    craft_install_embedded_element(userContentController, trustedMainFrameAllowed);
    // WKUserContentController retains registered handlers. Balance alloc/init
    // here so removing the handler or deallocating the controller can actually
    // reclaim it instead of leaving one leaked object per window.
    msgSendVoid0(handler, "release");

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Bridge] Script message handler registered successfully\n", .{});
}

// ============================================================================
// WKUIDelegate for Camera/Microphone Permissions
// ============================================================================

/// Media capture permission callback - automatically grants camera/microphone access
/// This is called by WebKit when a webpage requests getUserMedia()
fn handleMediaCapturePermission(
    self: objc.id,
    _sel: objc.SEL,
    webView: objc.id,
    origin: objc.id,
    frame: objc.id,
    mediaType: c_long,
    decisionHandler: objc.id,
) callconv(.c) void {
    _ = self;
    _ = _sel;
    _ = origin;
    const permission: c_long = if (bridgeFrameAllowed(webView, frame)) 1 else 2;

    // WKMediaCaptureType:
    // 0 = WKMediaCaptureTypeCamera
    // 1 = WKMediaCaptureTypeMicrophone
    // 2 = WKMediaCaptureTypeCameraAndMicrophone
    const media_type_str = switch (mediaType) {
        0 => "camera",
        1 => "microphone",
        2 => "camera+microphone",
        else => "unknown",
    };
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Media] Permission requested for: {s}\n", .{media_type_str});

    // Grant permission by calling decisionHandler with WKPermissionDecisionGrant (1)
    // WKPermissionDecision:
    // 0 = WKPermissionDecisionPrompt
    // 1 = WKPermissionDecisionGrant
    // 2 = WKPermissionDecisionDeny
    const invoke_sel = sel("invokeWithTarget:");

    // The decisionHandler is a block that takes WKPermissionDecision
    // We need to call it with 1 (grant) to allow media access
    // Create an NSInvocation to call the block properly
    const NSNumber = getClass("NSNumber");
    const grant_decision = msgSend1(NSNumber, "numberWithInt:", @as(c_int, 1)); // WKPermissionDecisionGrant

    // Blocks in Objective-C can be invoked directly with objc_msgSend
    // The block signature is void(^)(WKPermissionDecision)
    const block_invoke = @as(
        *const fn (objc.id, c_long) callconv(.c) void,
        @ptrCast(@alignCast(decisionHandler)),
    );
    _ = block_invoke;
    _ = invoke_sel;
    _ = grant_decision;

    // Alternative: Use the block directly
    // Blocks have a specific layout: isa, flags, reserved, invoke, descriptor
    // The invoke function is at offset 16 (after isa, flags, reserved)
    if (decisionHandler) |handler| {
        const BlockLayout = extern struct {
            isa: ?*anyopaque,
            flags: c_int,
            reserved: c_int,
            invoke: *const fn (*anyopaque, c_long) callconv(.c) void,
        };
        const block: *BlockLayout = @ptrCast(@alignCast(handler));
        // Call the block with WKPermissionDecisionGrant (1)
        block.invoke(handler, permission);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Media] Permission granted for {s}\n", .{media_type_str});
    }
}

/// `webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:`
///
/// WKWebView asks for this whenever the page wants a second window —
/// `window.open()`, `target="_blank"`, `<form target>`. If the delegate does
/// not implement it, WebKit's answer is to do nothing at all: `window.open()`
/// returns null and the link dies with no error, no console message and no
/// log. Every link in a rendered transcript or feed simply did nothing.
///
/// Craft has no second window to give (that is #67), so the answer is the one
/// Electron settled on: hand the URL to the system browser and return nil, so
/// no child webview is created.
///
/// Which URLs get handed over is decided by `external_link.zig`, and it is
/// deliberately narrower than `shell.openExternal`: this is a *page* asking,
/// possibly on behalf of content nobody vetted, and `NSWorkspace openURL:`
/// means "ask LaunchServices to do whatever this URL means".
fn handleCreateWebView(
    _: objc.id,
    _: objc.SEL,
    _: objc.id,
    _: objc.id,
    navigationAction: objc.id,
    _: objc.id,
) callconv(.c) objc.id {
    // Returning nil is the point of the method, so every path out returns nil.
    const request = msgSend0(navigationAction, "request");
    if (request == null) return null;
    const nsurl = msgSend0(request, "URL");
    if (nsurl == null) return null;

    const absolute = msgSend0(nsurl, "absoluteString");
    if (absolute == null) return null;
    const raw = msgSend0(absolute, "UTF8String") orelse return null;
    const cstr: [*:0]const u8 = @ptrCast(@alignCast(raw));
    const url = std.mem.span(cstr);

    switch (external_link.decide(url)) {
        .open_externally => {
            const NSWorkspace = getClass("NSWorkspace");
            const workspace = msgSend0(NSWorkspace, "sharedWorkspace");
            _ = msgSend1(workspace, "openURL:", nsurl);
        },
        // Logged, never silent: a dropped link that says nothing is the bug
        // this method exists to fix, and refusing one quietly is the same
        // experience by a different route.
        .drop => std.log.warn(
            "refused to open a new window for a URL the page cannot send to the browser: {s}",
            .{url},
        ),
    }

    return null;
}

/// `webView:runOpenPanelWithParameters:initiatedByFrame:completionHandler:`
///
/// WKWebView does not present an `NSOpenPanel` for an HTML file input on its
/// own.  Without this delegate callback the input is inert, including the
/// hidden-input-and-click pattern used by upload controls.  Keep the panel
/// synchronous, like Craft's other AppKit file dialogs, so the completion
/// block remains valid until WebKit receives the selected URLs (or nil on
/// cancellation).
fn handleOpenPanel(
    _: objc.id,
    _: objc.SEL,
    webView: objc.id,
    parameters: objc.id,
    frame: objc.id,
    completionHandler: objc.id,
) callconv(.c) void {
    _ = webView;
    _ = frame;

    const handler = completionHandler orelse return;

    const panel = msgSend0(getClass("NSOpenPanel"), "openPanel");
    if (panel == null) {
        const BlockLayout = extern struct {
            isa: ?*anyopaque,
            flags: c_int,
            reserved: c_int,
            invoke: *const fn (*anyopaque, objc.id) callconv(.c) void,
        };
        const block: *BlockLayout = @ptrCast(@alignCast(handler));
        block.invoke(handler, null);
        return;
    }

    _ = msgSend1Bool(panel, "setCanChooseFiles:", true);
    _ = msgSend1Bool(panel, "setCanChooseDirectories:", parameters != null and msgSendBool(parameters, "allowsDirectories"));
    _ = msgSend1Bool(panel, "setAllowsMultipleSelection:", parameters != null and msgSendBool(parameters, "allowsMultipleSelection"));

    if (parameters != null and msgSendBool1Sel(parameters, "respondsToSelector:", sel("allowedFileExtensions"))) {
        const extensions = msgSend0(parameters, "allowedFileExtensions");
        if (extensions != null) _ = msgSend1(panel, "setAllowedFileTypes:", extensions);
    }

    const response = msgSend0(panel, "runModal");
    const urls: objc.id = if (@intFromPtr(response) == 1) msgSend0(panel, "URLs") else null;
    const BlockLayout = extern struct {
        isa: ?*anyopaque,
        flags: c_int,
        reserved: c_int,
        invoke: *const fn (*anyopaque, objc.id) callconv(.c) void,
    };
    const block: *BlockLayout = @ptrCast(@alignCast(handler));
    block.invoke(handler, urls);
}

/// Attach craft's `WKUIDelegate`.
///
/// Two callbacks, neither of which has anything to do with the other:
/// `getUserMedia()` permission, and the page asking for a second window.
/// The third callback supplies the AppKit panel behind HTML file inputs.
///
/// Installed in every non-benchmark window. It used to be installed only under
/// `--dev-tools`, which meant a packaged app was denied the camera outright
/// and had `window.open()` silently dropped — neither of which is a debugging
/// concern.
var ui_delegate_association_key: u8 = 0;

pub fn setupUIDelegate(webview: objc.id) !void {
    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Media] Setting up WKUIDelegate for media permissions...\n", .{});

    // Create a custom class at runtime that implements WKUIDelegate
    const superclass = getClass("NSObject");
    const className = "CraftUIDelegate";

    // Try to get existing class first (in case we're called multiple times)
    var delegateClass = objc.objc_getClass(className);

    if (delegateClass == null) {
        // Allocate a new class pair
        delegateClass = objc.objc_allocateClassPair(@ptrCast(superclass), className, 0);

        if (delegateClass == null) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[Media] Failed to allocate UI delegate class pair\n", .{});
            return error.ClassAllocationFailed;
        }

        // Add the method: webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:
        // This is the macOS 12+ API for handling getUserMedia() permission requests
        const method_sel = objc.sel_registerName("webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:");
        const method_imp: objc.IMP = @ptrCast(@constCast(&handleMediaCapturePermission));
        // Method signature: void return, self, _cmd, webView, origin, frame, type (long), decisionHandler (block)
        // v = void, @ = object, : = selector, @ = object, @ = object, @ = object, q = long long, @? = block
        const method_types: [*c]const u8 = "v@:@@@q@?";
        const method_added = objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            method_sel,
            method_imp,
            method_types,
        );

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
            if (!method_added) {
                std.debug.print("[Media] Failed to add media permission method\n", .{});
            } else {
                std.debug.print("[Media] Added webView:requestMediaCapturePermissionForOrigin:... method\n", .{});
            }
        }

        // HTML `<input type="file">`. The completion block receives an
        // NSArray<NSURL *> or nil when the person cancels the panel.
        if (!objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            objc.sel_registerName("webView:runOpenPanelWithParameters:initiatedByFrame:completionHandler:"),
            @as(objc.IMP, @ptrCast(@constCast(&handleOpenPanel))),
            "v@:@@@?",
        )) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[UI] Failed to add file open panel method\n", .{});
        }

        // `window.open()` / `target="_blank"`. Returns an object (the child
        // webview, or nil): @ = id return, self, _cmd, webView, configuration,
        // navigationAction, windowFeatures.
        if (!objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            objc.sel_registerName("webView:createWebViewWithConfiguration:forNavigationAction:windowFeatures:"),
            @as(objc.IMP, @ptrCast(@constCast(&handleCreateWebView))),
            "@@:@@@@",
        )) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[UI] Failed to add createWebView method\n", .{});
        }

        // Register the class
        objc.objc_registerClassPair(@ptrCast(delegateClass));
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Media] Registered CraftUIDelegate class\n", .{});
    }

    // Create an instance of our delegate
    const delegate_class_id: objc.id = @ptrCast(@alignCast(delegateClass));
    const delegate = msgSend0(msgSend0(delegate_class_id, "alloc"), "init");

    // Set the UI delegate on the webview
    msgSendVoid1(webview, "setUIDelegate:", delegate);
    // WKWebView's delegate property is weak. Associate the object with exactly
    // this webview, then balance alloc/init: it stays alive for the view's
    // lifetime and is released automatically when that view is destroyed.
    objc.objc_setAssociatedObject(webview, &ui_delegate_association_key, delegate, objc.OBJC_ASSOCIATION_RETAIN);
    msgSendVoid0(delegate, "release");

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Media] UI delegate set successfully - camera/microphone permissions enabled\n", .{});
}

// ============================================================================
// WKNavigationDelegate — local development TLS
// ============================================================================
//
// A development proxy such as rpx fronts local services over HTTPS with a
// certificate from a local CA (tlsx). That CA is not a public root, so
// WKWebView rejects the certificate, fails the provisional navigation, and
// leaves a blank window on something like `https://dashboard.stacks.localhost`
// with no visible explanation.
//
// The exception below is opt-in and narrow: nothing happens at all unless
// `CRAFT_ALLOW_LOCAL_TLS` is set, and even then only loopback and the
// `localhost` TLD skip validation. See `local_tls.zig` for both rules and the
// reasoning behind the environment variable; this file only wires them to
// AppKit.

/// Read once. A trust exception that could switch itself on part-way through a
/// process's life would be harder to reason about, not easier.
var local_tls_allowed: ?bool = null;

fn allowsLocalDevTLS() bool {
    if (local_tls_allowed) |cached| return cached;
    const raw = std.c.getenv(local_tls.env_var);
    const value: ?[]const u8 = if (raw) |v| std.mem.span(v) else null;
    const allowed = local_tls.allowedByEnv(value);
    local_tls_allowed = allowed;
    return allowed;
}

/// Enough of the Objective-C block ABI to reach `invoke`. The layout is fixed:
/// isa, flags, reserved, invoke, descriptor. Mirrors the block call in
/// `handleMediaCapturePermission`, which takes one argument where this takes
/// two.
const AuthChallengeBlock = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int,
    invoke: *const fn (*anyopaque, c_long, objc.id) callconv(.c) void,
};

/// `NSURLSessionAuthChallengeDisposition`.
const AuthDisposition = enum(c_long) {
    use_credential = 0,
    perform_default_handling = 1,
};

/// Answer the challenge. This must happen exactly once on every path out of
/// the delegate method: dropping the handler does not fail the load, it hangs
/// it, and WKWebView will sit on a blank window forever waiting for a reply.
fn finishAuthChallenge(handler: objc.id, disposition: AuthDisposition, credential: objc.id) void {
    const h = handler orelse return;
    const block: *AuthChallengeBlock = @ptrCast(@alignCast(h));
    block.invoke(h, @backingInt(disposition), credential);
}

fn hostIsLocalDev(host: objc.id) bool {
    const raw = msgSend0(host, "UTF8String") orelse return false;
    const cstr: [*:0]const u8 = @ptrCast(@alignCast(raw));
    return local_tls.isLocalHostName(std.mem.span(cstr));
}

/// `webView:didReceiveAuthenticationChallenge:completionHandler:`
///
/// Accepts the presented server trust for a local host, and takes default
/// handling for everything else — every host on the internet, and every
/// challenge that is not a TLS server trust (HTTP basic auth, client
/// certificates). Default handling is ordinary validation, so falling through
/// is always the safe answer.
fn handleAuthChallenge(
    _: objc.id,
    _: objc.SEL,
    _: objc.id,
    challenge: objc.id,
    completionHandler: objc.id,
) callconv(.c) void {
    // The opt-in used to be enforced by not installing the delegate at all.
    // The delegate is installed in every window now — it is what notices the
    // content process has died — so the check has to live here instead.
    // Without this line, ungating the delegate would silently start trusting
    // local development certificates in every craft app ever shipped.
    if (!allowsLocalDevTLS())
        return finishAuthChallenge(completionHandler, .perform_default_handling, null);

    const protectionSpace = msgSend0(challenge, "protectionSpace");
    if (protectionSpace == null)
        return finishAuthChallenge(completionHandler, .perform_default_handling, null);

    // Non-null only for server-trust challenges.
    const serverTrust = msgSend0(protectionSpace, "serverTrust");
    if (serverTrust == null)
        return finishAuthChallenge(completionHandler, .perform_default_handling, null);

    if (!hostIsLocalDev(msgSend0(protectionSpace, "host")))
        return finishAuthChallenge(completionHandler, .perform_default_handling, null);

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[Nav] Trusting local development certificate\n", .{});

    const NSURLCredential = getClass("NSURLCredential");
    const credential = msgSend1(NSURLCredential, "credentialForTrust:", serverTrust);
    finishAuthChallenge(completionHandler, .use_credential, credential);
}

// =============================================================================
// Recovering a window after the WebKit content process dies
// =============================================================================

/// What craft put in a webview, kept so it can be put back.
///
/// `-reload` is Apple's documented recovery and it is wrong for half of
/// craft's windows. HTML loaded through `loadHTMLString:baseURL:` has no
/// request to repeat: reloading navigates to the synthetic base URL,
/// `http://localhost/`, where there is usually nothing listening — so a window
/// started from `--html` would come back as a connection error instead of the
/// app it was showing. Re-applying what was loaded is right for both paths.
const LoadedContent = union(enum) {
    none,
    request: objc.id,
    html: struct { string: objc.id, base_url: objc.id },
};

const ContentSlot = struct {
    key: usize = 0,
    content: LoadedContent = .none,
    native_load_pending: bool = false,
};

/// One recovery source for every window the registry can retain. Evicting an
/// active window here would turn its next WebKit crash into a blank reload.
var content_slots: [window_registry.capacity]ContentSlot = @splat(.{});

fn retainContent(content: LoadedContent) void {
    switch (content) {
        .none => {},
        .request => |request| _ = msgSend0(request, "retain"),
        .html => |html| {
            _ = msgSend0(html.string, "retain");
            if (html.base_url != null) _ = msgSend0(html.base_url, "retain");
        },
    }
}

fn releaseContent(content: LoadedContent) void {
    switch (content) {
        .none => {},
        .request => |request| msgSendVoid0(request, "release"),
        .html => |html| {
            msgSendVoid0(html.string, "release");
            if (html.base_url != null) msgSendVoid0(html.base_url, "release");
        },
    }
}

fn forgetContent(webview: objc.id) void {
    const key = @intFromPtr(webview);
    @import("bridge_timers.zig").forgetWebView(key);
    @import("drag_regions.zig").forget(key);
    for (&content_slots) |*slot| {
        if (slot.key != key) continue;
        releaseContent(slot.content);
        slot.* = .{};
    }
}

/// Hold on to what a webview was given, retaining it for as long as the window
/// might need it back.
///
/// `requestWithURL:` and `URLWithString:` both hand back autoreleased objects,
/// so without the retain these are dangling by the time the run loop next
/// drains — which is long before any crash. Replacing a window's content
/// releases its previous recovery source; `destroyWindow` releases the last
/// one during permanent teardown.
fn rememberContent(webview: objc.id, content: LoadedContent) void {
    retainContent(content);

    const key = @intFromPtr(webview);
    // Existing entry first, then a free one. Taking whichever comes first would
    // leave a stale duplicate behind for a webview that loads twice.
    for (&content_slots) |*slot| {
        if (slot.key == key) {
            releaseContent(slot.content);
            slot.content = content;
            slot.native_load_pending = true;
            return;
        }
    }
    for (&content_slots) |*slot| {
        if (slot.key == 0) {
            slot.* = .{ .key = key, .content = content, .native_load_pending = true };
            return;
        }
    }
    // Full. Slot zero holds the earliest window registered, which is the one
    // least likely to still be around.
    releaseContent(content_slots[0].content);
    content_slots[0] = .{ .key = key, .content = content, .native_load_pending = true };
}

/// Navigate one concrete webview and make the new URL its reload/recovery
/// source. Keeping this beside `rememberContent` makes a typed child-window
/// handle behave like the initial window: Reload and renderer recovery repeat
/// the latest app-directed navigation, not the URL used at construction.
pub fn loadURLInWebView(webview: objc.id, url: []const u8) !void {
    if (webview == null or url.len == 0) return error.InvalidURL;
    const url_string = createNSString(url);
    const nsurl = msgSend1(getClass("NSURL"), "URLWithString:", url_string);
    if (nsurl == null) return error.InvalidURL;
    const request = msgSend1(getClass("NSURLRequest"), "requestWithURL:", nsurl);
    if (request == null) return error.InvalidURL;
    rememberContent(webview, .{ .request = request });
    _ = msgSend1(webview, "loadRequest:", request);
}

/// Replace one concrete webview's document and retain exactly that document
/// as the source for Reload and renderer recovery.
pub fn loadHTMLInWebView(webview: objc.id, html: []const u8) !void {
    if (webview == null) return error.InvalidWebView;
    const html_string = createNSString(html);

    // A real baseURL matters twice over: without one, body scripts may not
    // execute, `evaluateJavaScript` from native code is restricted, and
    // `WKUserScript` injection into `loadHTMLString:` is unreliable.
    const base_url_string = createNSString("http://localhost/");
    const base_url = msgSend1(getClass("NSURL"), "URLWithString:", base_url_string);
    if (base_url == null) return error.InvalidURL;

    rememberContent(webview, .{ .html = .{ .string = html_string, .base_url = base_url } });
    _ = msgSend2(webview, "loadHTMLString:baseURL:", html_string, base_url);
}

fn contentFor(webview: objc.id) LoadedContent {
    const key = @intFromPtr(webview);
    for (&content_slots) |slot| {
        if (slot.key == key) return slot.content;
    }
    return .none;
}

/// Put the window's content back after the content process was replaced.
fn restoreContent(webview: objc.id) void {
    const content = contentFor(webview);
    if (content != .none) rememberContent(webview, content);
    switch (content) {
        .request => |r| _ = msgSend1(webview, "loadRequest:", r),
        .html => |h| _ = msgSend2(webview, "loadHTMLString:baseURL:", h.string, h.base_url),
        // Nothing recorded — a webview craft did not load. `reload` is the
        // best available guess and does no harm if there is nothing to reload.
        .none => _ = msgSend0(webview, "reload"),
    }
}

/// `webView:didCommitNavigation:`
///
/// The window-controls seed is baked into a document-start user script, and a
/// user script's text is fixed when it is added. So a window that is resized,
/// or taken in and out of fullscreen, and then navigates would hand the new
/// document the measurement from before all that.
///
/// Commit is the moment the new document exists and before it has painted, so
/// telling it again here costs one evaluation per navigation and closes the
/// only window in which the page could hold a stale answer.
///
/// It is also the moment the previous document's `craft.fs.watch` streams lost
/// their callbacks, so they stop here rather than stream into a page that
/// cannot hear them — one more per reload, for as long as the window lived.
fn handleDidCommitNavigation(_: objc.id, _: objc.SEL, webview: objc.id, _: objc.id) callconv(.c) void {
    if (webview == null) return;
    @import("bridge_timers.zig").forgetWebView(@intFromPtr(webview));
    if (comptime bridgeCompiled(.fs)) {
        if (global_fs_bridge) |bridge| bridge.forgetWebView(@intFromPtr(webview));
    }
    publishWindowChrome(msgSend0(webview, "window"), .always);
}

/// `webViewWebContentProcessDidTerminate:`
///
/// WKWebView renders in a separate process, and when that process is killed
/// the view does not error or close — it goes white and stays white. This is
/// the only notification of it. Without this method craft had no route back
/// except the Reload menu item, which a user has to know to look for, and
/// which nothing on the blank screen suggests.
///
/// Logged at warning level rather than behind a debug check: an app that quietly
/// reloaded itself at 3am is something whoever reads the logs should be able to
/// find out about.
fn handleContentProcessTerminated(_: objc.id, _: objc.SEL, webview: objc.id) callconv(.c) void {
    const key = @intFromPtr(webview);
    const state = webview_recovery.stateFor(key);
    // `compat.nanoTimestamp` is CLOCK_MONOTONIC here, which is what a rate
    // budget wants: a clock the user can move is a clock that can hand out
    // extra reloads. It returns 0 if the clock cannot be read at all, which
    // reads as "no time passed" and keeps the burst intact — the conservative
    // direction.
    const now = @import("compat.zig").nanoTimestamp();
    const action = webview_recovery.onCrash(state, now, .{});

    switch (action) {
        .reload => {
            std.log.warn(
                "WebKit content process terminated; restoring the window (attempt {d})",
                .{state.attempts},
            );
            restoreContent(webview);
        },
        .give_up => {
            std.log.warn(
                "WebKit content process terminated {d} times in quick succession; " ++
                    "leaving the window alone so it stops looping",
                .{state.attempts},
            );
            const NSString = getClass("NSString");
            const html = msgSend1(
                NSString,
                "stringWithUTF8String:",
                @as([*:0]const u8, webview_recovery.give_up_page),
            );
            _ = msgSend2(webview, "loadHTMLString:baseURL:", html, @as(objc.id, null));
        },
    }
}

fn nsStringSlice(value: objc.id) []const u8 {
    const raw = msgSend0(value, "UTF8String") orelse return "";
    return std.mem.span(@as([*:0]const u8, @ptrCast(raw)));
}

fn urlParts(url: objc.id) bridge_origin.URL {
    const standardized = msgSend0(url, "URLByStandardizingPath");
    const actual = if (msgSendBool(url, "isFileURL")) msgSend0(standardized, "URLByResolvingSymlinksInPath") else url;
    const port = msgSend0(actual, "port");
    return .{
        .scheme = nsStringSlice(msgSend0(actual, "scheme")),
        .host = nsStringSlice(msgSend0(actual, "host")),
        .port = if (port != null) msgSend0Ulong(port, "unsignedIntegerValue") else 0,
        .path = nsStringSlice(msgSend0(actual, "path")),
    };
}

fn trustedDocument(webview: objc.id) ?struct { url: bridge_origin.URL, inline_html: bool } {
    return switch (contentFor(webview)) {
        .none => null,
        .request => |request| .{ .url = urlParts(msgSend0(request, "URL")), .inline_html = false },
        .html => |html| .{ .url = urlParts(html.base_url), .inline_html = true },
    };
}

/// Return true when `candidate_url` shares the same origin as `webview`'s
/// app-directed trusted document, preventing privileged `window.loadURL` /
/// `window.open` calls from promoting third-party origins into `trustedDocument`.
pub fn isTrustedOriginForWebView(webview: objc.id, candidate_url: []const u8) bool {
    if (webview == null) return false;
    const candidate = bridge_origin.parseURL(candidate_url) orelse return false;
    const is_http = (std.ascii.eqlIgnoreCase(candidate.scheme, "https") or
        std.ascii.eqlIgnoreCase(candidate.scheme, "http")) and candidate.host.len > 0;
    if (!is_http) return false;
    const trusted = trustedDocument(webview) orelse return false;
    return bridge_origin.sameOrigin(trusted.url, candidate);
}

fn bridgeFrameAllowed(webview: objc.id, frame: objc.id) bool {
    if (webview == null or frame == null) return false;
    const trusted = trustedDocument(webview) orelse return false;
    const origin = msgSend0(frame, "securityOrigin");
    const frame_url = msgSend0(msgSend0(frame, "request"), "URL");
    if (origin == null or frame_url == null) return false;
    return bridge_origin.allowsBridge(trusted.url, .{
        .scheme = nsStringSlice(msgSend0(origin, "protocol")),
        .host = nsStringSlice(msgSend0(origin, "host")),
        .port = msgSend0Ulong(origin, "port"),
    }, urlParts(frame_url), msgSendBool(frame, "isMainFrame"), trusted.inline_html);
}

const NavigationDecisionBlock = extern struct {
    isa: ?*anyopaque,
    flags: c_int,
    reserved: c_int,
    invoke: *const fn (*anyopaque, c_long) callconv(.c) void,
};

fn finishNavigation(handler: objc.id, allow: bool) void {
    const raw = handler orelse return;
    const block: *NavigationDecisionBlock = @ptrCast(@alignCast(raw));
    block.invoke(raw, if (allow) 1 else 0);
}

fn navigationAllowed(webview: objc.id, url: objc.id) bool {
    const trusted = trustedDocument(webview) orelse return false;
    if (url == null) return false;
    return bridge_origin.allowsNavigation(trusted.url, urlParts(url), trusted.inline_html);
}

fn consumeNativeLoad(webview: objc.id) bool {
    for (&content_slots) |*slot| {
        if (slot.key != @intFromPtr(webview)) continue;
        const pending = slot.native_load_pending;
        slot.native_load_pending = false;
        return pending;
    }
    return false;
}

fn decideNavigationAction(_: objc.id, _: objc.SEL, webview: objc.id, action: objc.id, handler: objc.id) callconv(.c) void {
    const target = msgSend0(action, "targetFrame");
    // New-window requests are handled by the existing external-link delegate.
    if (target == null or !msgSendBool(target, "isMainFrame")) {
        finishNavigation(handler, true);
        return;
    }
    const url = msgSend0(msgSend0(action, "request"), "URL");
    const trusted = trustedDocument(webview);
    const native_load = consumeNativeLoad(webview);
    const allow = if (native_load and trusted != null and
        bridge_origin.sameOrigin(trusted.?.url, urlParts(url)) and
        std.mem.eql(u8, trusted.?.url.path, urlParts(url).path)) true else if (trusted != null and trusted.?.inline_html)
        bridge_origin.sameOrigin(trusted.?.url, urlParts(url)) and
            std.mem.eql(u8, trusted.?.url.path, urlParts(url).path) and
            msgSend0(url, "fragment") != null and nsStringSlice(msgSend0(url, "query")).len == 0
    else
        navigationAllowed(webview, url);
    if (!allow and msgSend0Ulong(action, "navigationType") == 0 and url != null) {
        const absolute = nsStringSlice(msgSend0(url, "absoluteString"));
        if (external_link.decide(absolute) == .open_externally)
            _ = msgSend1(msgSend0(getClass("NSWorkspace"), "sharedWorkspace"), "openURL:", url);
    }
    finishNavigation(handler, allow);
}

fn decideNavigationResponse(_: objc.id, _: objc.SEL, webview: objc.id, response: objc.id, handler: objc.id) callconv(.c) void {
    // Also check the final response URL: server redirects can cross origins.
    const url = msgSend0(msgSend0(response, "response"), "URL");
    const trusted = trustedDocument(webview);
    const allow = !msgSendBool(response, "isForMainFrame") or
        (if (trusted != null and trusted.?.inline_html)
            bridge_origin.sameOrigin(trusted.?.url, urlParts(url)) and std.mem.eql(u8, trusted.?.url.path, urlParts(url).path)
        else
            navigationAllowed(webview, url));
    finishNavigation(handler, allow);
}

/// Attach craft's `WKNavigationDelegate`.
///
/// Navigation and response policy keep the native bridge on its trusted document.
/// Other delegate methods handle:
///
///   - `webViewWebContentProcessDidTerminate:` — the only notification that
///     WebKit's renderer died. Without it the window is white and stays white.
///     Every window needs this.
///   - `webView:didReceiveAuthenticationChallenge:completionHandler:` — trusts
///     a local development CA, and only when `CRAFT_ALLOW_LOCAL_TLS` says so.
///     That opt-in is enforced inside the handler, because the delegate itself
///     is no longer optional.
///
/// It used to install only under `CRAFT_ALLOW_LOCAL_TLS`, which meant every
/// shipped app ran without the crash notification. Everything not implemented
/// here, such as provisional failures, keeps its AppKit default.
var navigation_delegate_association_key: u8 = 0;
var benchmark_load_exit: bool = false;

pub fn setBenchmarkLoadExit(enabled: bool) void {
    benchmark_load_exit = enabled;
}

fn handleDidFinishNavigation(
    self: objc.id,
    _cmd: objc.SEL,
    webView: objc.id,
    navigation: objc.id,
) callconv(.c) void {
    _ = self;
    _ = _cmd;
    _ = webView;
    _ = navigation;
    if (!benchmark_load_exit) return;
    const msg = "ready\n";
    const write_fn = struct {
        extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;
    };
    _ = write_fn.write(1, msg, msg.len);
    std.process.exit(0);
}

pub fn setupNavigationDelegate(webview: objc.id) !void {
    const superclass = getClass("NSObject");
    const className = "CraftNavigationDelegate";

    // May already exist: one delegate class serves every window.
    var delegateClass = objc.objc_getClass(className);
    if (delegateClass == null) {
        delegateClass = objc.objc_allocateClassPair(@ptrCast(superclass), className, 0);
        if (delegateClass == null)
            return error.ClassAllocationFailed;

        const method_sel = objc.sel_registerName("webView:didReceiveAuthenticationChallenge:completionHandler:");
        const method_imp: objc.IMP = @ptrCast(@constCast(&handleAuthChallenge));
        // void; self, _cmd, webView, challenge, completionHandler (block)
        const method_types: [*c]const u8 = "v@:@@@?";
        if (!objc.class_addMethod(@ptrCast(@alignCast(delegateClass)), method_sel, method_imp, method_types))
            return error.MethodAdditionFailed;

        // void; self, _cmd, webView
        if (!objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            objc.sel_registerName("webViewWebContentProcessDidTerminate:"),
            @as(objc.IMP, @ptrCast(@constCast(&handleContentProcessTerminated))),
            "v@:@",
        ))
            return error.MethodAdditionFailed;

        // void; self, _cmd, webView, navigation
        if (!objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            objc.sel_registerName("webView:didCommitNavigation:"),
            @as(objc.IMP, @ptrCast(@constCast(&handleDidCommitNavigation))),
            "v@:@@",
        ))
            return error.MethodAdditionFailed;

        // void; self, _cmd, webView, navigation
        if (!objc.class_addMethod(
            @ptrCast(@alignCast(delegateClass)),
            objc.sel_registerName("webView:didFinishNavigation:"),
            @as(objc.IMP, @ptrCast(@constCast(&handleDidFinishNavigation))),
            "v@:@@",
        ))
            return error.MethodAdditionFailed;

        if (!objc.class_addMethod(@ptrCast(@alignCast(delegateClass)), objc.sel_registerName("webView:decidePolicyForNavigationAction:decisionHandler:"), @as(objc.IMP, @ptrCast(@constCast(&decideNavigationAction))), "v@:@@@?"))
            return error.MethodAdditionFailed;
        if (!objc.class_addMethod(@ptrCast(@alignCast(delegateClass)), objc.sel_registerName("webView:decidePolicyForNavigationResponse:decisionHandler:"), @as(objc.IMP, @ptrCast(@constCast(&decideNavigationResponse))), "v@:@@@?"))
            return error.MethodAdditionFailed;

        objc.objc_registerClassPair(@ptrCast(delegateClass));
    }

    // `navigationDelegate` is weak, so keep its owner on this webview rather
    // than leaking the +1 from alloc/init for the lifetime of the process.
    const delegate_class_id: objc.id = @ptrCast(@alignCast(delegateClass));
    const delegate = msgSend0(msgSend0(delegate_class_id, "alloc"), "init");
    msgSendVoid1(webview, "setNavigationDelegate:", delegate);
    objc.objc_setAssociatedObject(webview, &navigation_delegate_association_key, delegate, objc.OBJC_ASSOCIATION_RETAIN);
    msgSendVoid0(delegate, "release");

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
        if (allowsLocalDevTLS())
            std.debug.print("[Nav] Local development TLS enabled via {s}\n", .{local_tls.env_var});
    }
}

// ============================================================================
// v0.5.0 Features
// ============================================================================

// WebSocket support for real-time communication
pub const WebSocket = struct {
    url: []const u8,
    connected: bool = false,
    allocator: std.mem.Allocator,

    pub fn connect(allocator: std.mem.Allocator, url: []const u8) !WebSocket {
        return .{
            .url = try allocator.dupe(u8, url),
            .connected = false,
            .allocator = allocator,
        };
    }

    pub fn send(self: *WebSocket, message: []const u8) !void {
        _ = self;
        _ = message;
        // Would integrate with NSURLSession WebSocket task
    }

    pub fn receive(self: *WebSocket) ![]const u8 {
        _ = self;
        // Would receive from NSURLSession WebSocket task
        return "";
    }

    pub fn close(self: *WebSocket) void {
        if (self.connected) {
            self.connected = false;
        }
    }

    pub fn deinit(self: *WebSocket) void {
        self.allocator.free(self.url);
    }
};

// Custom protocol handler (craft://)
pub const ProtocolHandler = struct {
    scheme: []const u8,
    callback: *const fn ([]const u8) void,

    pub fn register(scheme: []const u8, callback: *const fn ([]const u8) void) !ProtocolHandler {
        // Would register with WKURLSchemeHandler
        return .{
            .scheme = scheme,
            .callback = callback,
        };
    }

    pub fn handle(self: ProtocolHandler, url: []const u8) void {
        self.callback(url);
    }
};

pub fn registerCustomProtocol(webview: objc.id, scheme: []const u8) !void {
    _ = webview;
    _ = scheme;
    // Would use WKWebViewConfiguration.setURLSchemeHandler
}

// Drag and drop file support
pub const DragDropEvent = struct {
    files: [][]const u8,
    x: f64,
    y: f64,
};

pub const DragDropCallback = *const fn (DragDropEvent) void;

pub fn enableDragDrop(window: objc.id, callback: DragDropCallback) void {
    _ = window;
    _ = callback;
    // Would register for NSDragOperation and implement NSDraggingDestination protocol
}

pub fn getDraggedFiles(drag_info: objc.id, allocator: std.mem.Allocator) ![][]const u8 {
    _ = drag_info;
    _ = allocator;
    // Would extract files from NSPasteboard
    return &[_][]const u8{};
}

// Context menu API
pub const MenuItem = struct {
    title: []const u8,
    action: *const fn () void,
    enabled: bool = true,
    separator: bool = false,
};

pub const ContextMenu = struct {
    items: []MenuItem,
    native_menu: objc.id,

    pub fn create(allocator: std.mem.Allocator, items: []const MenuItem) !ContextMenu {
        const NSMenu = getClass("NSMenu");
        const menu = msgSend0(msgSend0(NSMenu, "alloc"), "init");

        const items_copy = try allocator.alloc(MenuItem, items.len);
        @memcpy(items_copy, items);

        return .{
            .items = items_copy,
            .native_menu = menu,
        };
    }

    pub fn show(self: ContextMenu, window: objc.id, x: f64, y: f64) void {
        const point = NSPoint{ .x = x, .y = y };
        _ = msgSend2(self.native_menu, "popUpMenuPositioningItem:atLocation:inView:", @as(?*anyopaque, null), point, window);
    }

    pub fn deinit(self: ContextMenu, allocator: std.mem.Allocator) void {
        allocator.free(self.items);
    }
};

// Auto-updater
pub const UpdateInfo = struct {
    version: []const u8,
    download_url: []const u8,
    release_notes: []const u8,
    required: bool = false,
};

pub const Updater = struct {
    current_version: []const u8,
    update_url: []const u8,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, version: []const u8, update_url: []const u8) !Updater {
        return .{
            .current_version = try allocator.dupe(u8, version),
            .update_url = try allocator.dupe(u8, update_url),
            .allocator = allocator,
        };
    }

    pub fn checkForUpdates(self: *Updater) !?UpdateInfo {
        _ = self;
        // Would fetch update manifest from update_url
        return null;
    }

    pub fn downloadUpdate(self: *Updater, info: UpdateInfo) !void {
        _ = self;
        _ = info;
        // Would download update package
    }

    pub fn installUpdate(self: *Updater) !void {
        _ = self;
        // Would install downloaded update and restart app
    }

    pub fn deinit(self: *Updater) void {
        self.allocator.free(self.current_version);
        self.allocator.free(self.update_url);
    }
};

// Crash reporting
pub const CrashReport = struct {
    timestamp: i64,
    exception: []const u8,
    stack_trace: []const u8,
    app_version: []const u8,
};

pub const CrashReporter = struct {
    endpoint: []const u8,
    app_version: []const u8,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, endpoint: []const u8, app_version: []const u8) !CrashReporter {
        return .{
            .endpoint = try allocator.dupe(u8, endpoint),
            .app_version = try allocator.dupe(u8, app_version),
            .allocator = allocator,
        };
    }

    pub fn reportCrash(self: *CrashReporter, report: CrashReport) !void {
        _ = self;
        _ = report;
        // Would send crash report to endpoint
    }

    pub fn enableAutomaticReporting(self: *CrashReporter) void {
        _ = self;
        // Would set up NSException handler
    }

    pub fn deinit(self: *CrashReporter) void {
        self.allocator.free(self.endpoint);
        self.allocator.free(self.app_version);
    }
};

// Enhanced keyboard shortcut API
pub const KeyModifier = packed struct {
    command: bool = false,
    shift: bool = false,
    option: bool = false,
    control: bool = false,
};

pub const KeyCode = enum(u16) {
    a = 0,
    s = 1,
    d = 2,
    f = 3,
    h = 4,
    g = 5,
    z = 6,
    x = 7,
    c = 8,
    v = 9,
    b = 11,
    q = 12,
    w = 13,
    e = 14,
    r = 15,
    y = 16,
    t = 17,
    n = 45,
    m = 46,
    space = 49,
    return_key = 36,
    escape = 53,
    delete = 51,
    tab = 48,
    f1 = 122,
    f2 = 120,
    f3 = 99,
    f4 = 118,
    f5 = 96,
    f6 = 97,
    f7 = 98,
    f8 = 100,
    f9 = 101,
    f10 = 109,
    f11 = 103,
    f12 = 111,
    _,
};

pub const Shortcut = struct {
    key: KeyCode,
    modifiers: KeyModifier,
    action: *const fn () void,
    global: bool = false,
};

pub fn registerShortcut(shortcut: Shortcut) !void {
    _ = shortcut;
    // Would use NSEvent.addLocalMonitorForEventsMatchingMask or
    // Carbon/Cocoa global hotkey registration
}

pub fn unregisterShortcut(shortcut: Shortcut) void {
    _ = shortcut;
    // Would remove event monitor or unregister hotkey
}

// Window snapshots/thumbnails
pub const WindowSnapshot = struct {
    data: []u8,
    width: u32,
    height: u32,
    allocator: std.mem.Allocator,

    pub fn deinit(self: *WindowSnapshot) void {
        self.allocator.free(self.data);
    }
};

pub fn captureWindowSnapshot(window: objc.id, allocator: std.mem.Allocator, scale: f64) !WindowSnapshot {
    _ = window;
    _ = scale;
    // Would use CGWindowListCreateImage to capture window
    const data = try allocator.alloc(u8, 0);
    return .{
        .data = data,
        .width = 0,
        .height = 0,
        .allocator = allocator,
    };
}

pub fn captureWindowThumbnail(window: objc.id, allocator: std.mem.Allocator, max_width: u32, max_height: u32) !WindowSnapshot {
    _ = window;
    _ = max_width;
    _ = max_height;
    // Would capture and scale down
    const data = try allocator.alloc(u8, 0);
    return .{
        .data = data,
        .width = 0,
        .height = 0,
        .allocator = allocator,
    };
}

pub fn saveSnapshot(snapshot: WindowSnapshot, file_path: []const u8) !void {
    _ = snapshot;
    _ = file_path;
    // Would save to PNG/JPEG file
}

// Screen recording
pub const RecordingOptions = struct {
    fps: u32 = 30,
    audio: bool = false,
    cursor: bool = true,
};

pub const ScreenRecorder = struct {
    recording: bool = false,
    output_path: []const u8,
    options: RecordingOptions,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, output_path: []const u8, options: RecordingOptions) !ScreenRecorder {
        return .{
            .recording = false,
            .output_path = try allocator.dupe(u8, output_path),
            .options = options,
            .allocator = allocator,
        };
    }

    pub fn startRecording(self: *ScreenRecorder) !void {
        if (self.recording) return error.AlreadyRecording;
        self.recording = true;
        // Would use AVFoundation to start screen recording
    }

    pub fn stopRecording(self: *ScreenRecorder) !void {
        if (!self.recording) return error.NotRecording;
        self.recording = false;
        // Would stop AVFoundation recording and save file
    }

    pub fn pauseRecording(self: *ScreenRecorder) !void {
        if (!self.recording) return error.NotRecording;
        // Would pause recording
    }

    pub fn resumeRecording(self: *ScreenRecorder) !void {
        if (!self.recording) return error.NotRecording;
        // Would resume recording
    }

    pub fn deinit(self: *ScreenRecorder) void {
        if (self.recording) {
            _ = self.stopRecording() catch |err| {
                std.log.debug("screen recording stop during cleanup failed: {}", .{err});
            };
        }
        self.allocator.free(self.output_path);
    }
};

pub fn recordWindow(window: objc.id, output_path: []const u8, options: RecordingOptions) !ScreenRecorder {
    _ = window;
    const allocator = std.heap.c_allocator;
    return ScreenRecorder.init(allocator, output_path, options);
}

pub fn recordScreen(output_path: []const u8, options: RecordingOptions) !ScreenRecorder {
    const allocator = std.heap.c_allocator;
    return ScreenRecorder.init(allocator, output_path, options);
}

// ============================================================================
// v0.6.0 Features - Cross-Platform & Enterprise
// ============================================================================

// Plugin system
pub const Plugin = struct {
    name: []const u8,
    version: []const u8,
    path: []const u8,
    enabled: bool = true,
    handle: ?*anyopaque = null,
    allocator: std.mem.Allocator,

    pub fn load(allocator: std.mem.Allocator, path: []const u8) !Plugin {
        // Would use dlopen() to load dynamic library
        return .{
            .name = try allocator.dupe(u8, "plugin"),
            .version = try allocator.dupe(u8, "1.0.0"),
            .path = try allocator.dupe(u8, path),
            .enabled = true,
            .handle = null,
            .allocator = allocator,
        };
    }

    pub fn call(self: *Plugin, function_name: []const u8, args: []const u8) ![]const u8 {
        _ = self;
        _ = function_name;
        _ = args;
        // Would use dlsym() to get function and call it
        return "";
    }

    pub fn unload(self: *Plugin) void {
        if (self.handle) |_| {
            // Would use dlclose()
        }
        self.enabled = false;
    }

    pub fn deinit(self: *Plugin) void {
        self.unload();
        self.allocator.free(self.name);
        self.allocator.free(self.version);
        self.allocator.free(self.path);
    }
};

pub const PluginManager = struct {
    plugins: std.ArrayList(Plugin),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) PluginManager {
        return .{
            .plugins = std.ArrayList(Plugin).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn loadPlugin(self: *PluginManager, path: []const u8) !void {
        const plugin = try Plugin.load(self.allocator, path);
        try self.plugins.append(plugin);
    }

    pub fn getPlugin(self: *PluginManager, name: []const u8) ?*Plugin {
        for (self.plugins.items) |*plugin| {
            if (std.mem.eql(u8, plugin.name, name)) {
                return plugin;
            }
        }
        return null;
    }

    pub fn deinit(self: *PluginManager) void {
        for (self.plugins.items) |*plugin| {
            plugin.deinit();
        }
        self.plugins.deinit();
    }
};

// Native modules
pub const NativeModule = struct {
    name: []const u8,
    exports: std.StringHashMap(*const fn () void),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, name: []const u8) !NativeModule {
        return .{
            .name = try allocator.dupe(u8, name),
            .exports = std.StringHashMap(*const fn () void).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn registerFunction(self: *NativeModule, name: []const u8, func: *const fn () void) !void {
        try self.exports.put(name, func);
    }

    pub fn call(self: *NativeModule, name: []const u8) !void {
        if (self.exports.get(name)) |func| {
            func();
        } else {
            return error.FunctionNotFound;
        }
    }

    pub fn deinit(self: *NativeModule) void {
        self.allocator.free(self.name);
        self.exports.deinit();
    }
};

// Sandbox environment
pub const SandboxPermissions = struct {
    network: bool = false,
    file_system_read: bool = false,
    file_system_write: bool = false,
    clipboard: bool = false,
    notifications: bool = false,
    camera: bool = false,
    microphone: bool = false,
};

pub const Sandbox = struct {
    permissions: SandboxPermissions,
    enabled: bool = true,

    pub fn create(permissions: SandboxPermissions) Sandbox {
        return .{
            .permissions = permissions,
            .enabled = true,
        };
    }

    pub fn checkPermission(self: Sandbox, permission: []const u8) bool {
        if (!self.enabled) return true;

        if (std.mem.eql(u8, permission, "network")) return self.permissions.network;
        if (std.mem.eql(u8, permission, "file_read")) return self.permissions.file_system_read;
        if (std.mem.eql(u8, permission, "file_write")) return self.permissions.file_system_write;
        if (std.mem.eql(u8, permission, "clipboard")) return self.permissions.clipboard;
        if (std.mem.eql(u8, permission, "notifications")) return self.permissions.notifications;
        if (std.mem.eql(u8, permission, "camera")) return self.permissions.camera;
        if (std.mem.eql(u8, permission, "microphone")) return self.permissions.microphone;

        return false;
    }

    pub fn requestPermission(self: *Sandbox, permission: []const u8) !void {
        _ = self;
        _ = permission;
        // Would show native permission dialog
    }
};

// IPC (Inter-Process Communication) improvements
pub const IpcMessage = struct {
    channel: []const u8,
    data: []const u8,
    reply_channel: ?[]const u8 = null,
};

pub const IpcHandler = *const fn (IpcMessage) void;

pub const Ipc = struct {
    handlers: std.StringHashMap(IpcHandler),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) Ipc {
        return .{
            .handlers = std.StringHashMap(IpcHandler).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn on(self: *Ipc, channel: []const u8, handler: IpcHandler) !void {
        try self.handlers.put(channel, handler);
    }

    pub fn send(self: *Ipc, channel: []const u8, data: []const u8) !void {
        if (self.handlers.get(channel)) |handler| {
            const msg = IpcMessage{
                .channel = channel,
                .data = data,
            };
            handler(msg);
        }
    }

    pub fn invoke(self: *Ipc, channel: []const u8, data: []const u8) ![]const u8 {
        _ = self;
        _ = channel;
        _ = data;
        // Would send and wait for reply
        return "";
    }

    pub fn deinit(self: *Ipc) void {
        self.handlers.deinit();
    }
};

// Accessibility support
pub const AccessibilityRole = enum {
    button,
    link,
    heading,
    text,
    image,
    list,
    list_item,
    table,
    menu,
    dialog,
};

pub const AccessibilityElement = struct {
    role: AccessibilityRole,
    label: []const u8,
    value: []const u8,
    enabled: bool = true,
};

pub fn setAccessibilityLabel(element: objc.id, label: []const u8) !void {
    _ = element;
    _ = label;
    // Would use NSAccessibility protocol
}

pub fn enableVoiceOver(window: objc.id) void {
    _ = window;
    // Would enable VoiceOver support
}

pub fn setAccessibilityRole(element: objc.id, role: AccessibilityRole) !void {
    _ = element;
    _ = role;
    // Would use setAccessibilityRole:
}

// Internationalization (i18n)
pub const Locale = struct {
    language: []const u8,
    region: []const u8,
    direction: enum { ltr, rtl } = .ltr,
};

pub const I18n = struct {
    current_locale: Locale,
    translations: std.StringHashMap([]const u8),
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, locale: Locale) I18n {
        return .{
            .current_locale = locale,
            .translations = std.StringHashMap([]const u8).init(allocator),
            .allocator = allocator,
        };
    }

    pub fn translate(self: *I18n, key: []const u8) []const u8 {
        return self.translations.get(key) orelse key;
    }

    pub fn loadTranslations(self: *I18n, file_path: []const u8) !void {
        _ = self;
        _ = file_path;
        // Would load JSON/TOML translation file
    }

    pub fn setLocale(self: *I18n, locale: Locale) void {
        self.current_locale = locale;
    }

    pub fn deinit(self: *I18n) void {
        self.translations.deinit();
    }
};

pub fn getSystemLocale() Locale {
    // Would use NSLocale
    return .{
        .language = "en",
        .region = "US",
        .direction = .ltr,
    };
}

// Code signing
pub const CodeSignature = struct {
    certificate_path: []const u8,
    identity: []const u8,
    entitlements_path: ?[]const u8 = null,
};

pub fn signApplication(app_path: []const u8, signature: CodeSignature) !void {
    _ = app_path;
    _ = signature;
    // Would use codesign tool on macOS
    // codesign --sign "Developer ID" --entitlements entitlements.plist app.app
}

pub fn verifySignature(app_path: []const u8) !bool {
    _ = app_path;
    // Would use codesign --verify
    return false;
}

pub fn notarizeApplication(app_path: []const u8, apple_id: []const u8, password: []const u8) !void {
    _ = app_path;
    _ = apple_id;
    _ = password;
    // Would use xcrun notarytool
}

// Installer generation
pub const InstallerOptions = struct {
    app_name: []const u8,
    app_version: []const u8,
    app_icon: ?[]const u8 = null,
    license_file: ?[]const u8 = null,
    background_image: ?[]const u8 = null,
    install_location: []const u8 = "/Applications",
};

pub const Installer = struct {
    options: InstallerOptions,
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator, options: InstallerOptions) Installer {
        return .{
            .options = options,
            .allocator = allocator,
        };
    }

    pub fn generateDmg(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use hdiutil to create DMG on macOS
    }

    pub fn generatePkg(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use pkgbuild/productbuild on macOS
    }

    pub fn generateMsi(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use WiX Toolset on Windows
    }

    pub fn generateDeb(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use dpkg-deb on Linux
    }

    pub fn generateRpm(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use rpmbuild on Linux
    }

    pub fn generateAppImage(self: *Installer, app_path: []const u8, output_path: []const u8) !void {
        _ = self;
        _ = app_path;
        _ = output_path;
        // Would use appimagetool on Linux
    }
};

// =============================================================================
// NSApplicationDelegate — app-level lifecycle
// =============================================================================

/// Keep an `NSWindow` alive after it is closed.
///
/// `releasedWhenClosed` defaults to **YES** for a window created with
/// `initWithContentRect:`, and that default is what made "reopen the window"
/// impossible rather than merely unimplemented: closing the window
/// deallocated it, so there was nothing left to show and `[NSApp windows]` no
/// longer listed it. Reopening a released window is a use-after-free, not a
/// missing feature.
///
/// Measured with the flag off: the window, its `WKWebView`, the DOM and the
/// JavaScript context all survive a close — a value assigned to `window` before
/// closing was still there after reopening. So reopen restores the app as the
/// user left it rather than reloading it.
///
/// The cost is that an ordinary close does not free the window. Runtime
/// windows pair this retention with `destroyWindow`, which removes every
/// per-window registration before allowing AppKit to deallocate the object.
/// Registration is part of construction: a live but untracked window could
/// neither be restored nor safely addressed through its typed handle.
fn keepWindowAfterClose(window: objc.id) !void {
    _ = msgSend1(window, "setReleasedWhenClosed:", false);
    try rememberCraftWindow(window);
}

fn rememberCraftWindow(window: objc.id) !void {
    if (window_registry.remember(@intFromPtr(window))) return;
    return error.TooManyWindows;
}

/// What a second window is asked for.
///
/// `name` is the app's own identifier for it — "settings", "inspector" — and
/// is what makes opening one idempotent: a window already open under that name
/// is brought forward rather than joined by a twin. It is the whole reason
/// this takes a struct instead of the seven positional arguments
/// `createWindowWithStyle` takes.
pub const SecondaryWindow = struct {
    name: []const u8,
    title: []const u8,
    /// Exactly one of these. A URL for an app served over loopback, HTML for
    /// one that carries its own markup.
    url: ?[]const u8 = null,
    html: ?[]const u8 = null,
    width: u32 = 800,
    height: u32 = 600,
    style: WindowStyle = .{},
    /// Webview of the page holding the typed handle returned by `open`.
    /// Zero is for native callers with no page owner.
    owner_webview: window_registry.Handle = 0,
    relationship: window_registry.Relationship = .{},
    /// Create and load the window without showing it (#589). Its page runs;
    /// `show` reveals it later. Opening an existing name headless leaves that
    /// window where it is rather than bringing it forward.
    headless: bool = false,
};

/// The window open under this name, if one is.
pub fn findNamedWindow(name: []const u8) ?objc.id {
    const handle = window_registry.byName(name) orelse return null;
    return @as(objc.id, @ptrFromInt(handle));
}

/// Open a second window, or bring forward the one already open under this name.
///
/// Bringing the existing one forward is the behaviour, not a shortcut around
/// creating another: pressing Cmd+, twice opens one Settings window in every
/// Mac app there is, and an app that stacked a second identical window on the
/// first would be the odd one out. It is also the only thing the caller can do
/// with the answer — the name is how it finds the window again.
///
/// A closed window is *not* gone: `keepWindowAfterClose` leaves the object
/// alive, so closing Settings and pressing Cmd+, again shows the same window
/// with its page still loaded, which is both faster and where the user left it.
pub fn openNamedWindow(spec: SecondaryWindow) !objc.id {
    if (spec.name.len == 0 or spec.name.len > window_registry.max_name)
        return error.InvalidWindowName;

    if (spec.style.untrusted_content and (spec.url == null or spec.html != null or spec.style.data_store == null))
        return error.InvalidExternalWindow;
    const requested_store: ?window_registry.DataStore = if (spec.style.data_store) |name| .{
        .identifier = dataStoreIdentifier(name),
        .untrusted = spec.style.untrusted_content,
    } else null;

    if (findNamedWindow(spec.name)) |existing| {
        if (!std.meta.eql(window_registry.dataStore(@intFromPtr(existing)), requested_store))
            return error.InvalidExternalWindow;
        if (!window_registry.bindRelationship(@intFromPtr(existing), spec.relationship))
            return error.InvalidWindowRelationship;
        // A creator can be permanently destroyed while one of its children
        // remains retained. `forgetOwner` deliberately leaves that child
        // alive with no dangling webview; the next page to open its name then
        // becomes the typed handle's owner. An existing non-null owner is
        // never transferred by `rememberNamedOwned`.
        if (!window_registry.rememberNamedOwned(@intFromPtr(existing), spec.name, spec.owner_webview))
            return error.WindowRegistrationFailed;

        // Close tears down block-based chrome observers. The native window and
        // page are retained, so put those observers back before presenting it
        // again; otherwise button geometry stops updating after the first
        // close/reopen cycle.
        observeWindowChrome(existing);
        if (!spec.headless) showWindow(existing);
        @import("macos_window_events.zig").emitReopen(existing, spec.name, spec.url);
        return existing;
    }

    if (spec.url == null and spec.html == null) return error.NoContent;

    const window = if (spec.url) |url|
        try createWindowWithURL(spec.title, spec.width, spec.height, url, spec.style)
    else
        try createWindowWithHTML(spec.title, spec.width, spec.height, spec.html.?, spec.style);

    // `createWindowWithStyle` has already reserved the registry row through
    // `keepWindowAfterClose`; this only fills in its validated name and owner.
    // Treat a refusal as a construction failure rather than returning a handle
    // that cannot be found by name on its next `open` call.
    if (!window_registry.rememberNamedOwned(@intFromPtr(window), spec.name, spec.owner_webview)) {
        destroyWindow(window);
        return error.WindowRegistrationFailed;
    }
    if (requested_store) |store| {
        if (!window_registry.recordDataStore(@intFromPtr(window), store)) {
            destroyWindow(window);
            return error.WindowRegistrationFailed;
        }
    }
    if (!window_registry.bindRelationship(@intFromPtr(window), spec.relationship)) {
        destroyWindow(window);
        return error.InvalidWindowRelationship;
    }

    // Focus, blur, move, resize and close events, the same as the first window
    // gets when the bridges are set up. Without this the page in the new window
    // never hears `craft:window:close`.
    @import("macos_window_events.zig").install(window);

    if (!spec.headless) showWindow(window);
    return window;
}

/// Whether the app should quit when its last window closes.
///
/// Set from the parsed options before the run loop starts; read by the
/// delegate each time AppKit asks. A variable rather than a compile-time
/// answer because the delegate is installed before the options that decide it
/// have been applied — the delegate has to exist early enough for #65's
/// notification callbacks, which arrive before anything else runs.
var quit_on_last_window_closed: bool = true;

/// Tell the delegate what to answer. See `lifecycle_policy.zig` for the rule.
pub fn setQuitOnLastWindowClosed(value: bool) void {
    quit_on_last_window_closed = value;
}

/// `applicationShouldTerminateAfterLastWindowClosed:`
///
/// Without a delegate AppKit answers NO, which for a plain windowed app means
/// closing the window strands the process: no window, no Dock icon response,
/// and force-quit as the only way out.
fn appShouldTerminateAfterLastWindowClosed(_: objc.id, _: objc.SEL, _: objc.id) callconv(.c) bool {
    return quit_on_last_window_closed;
}

/// `applicationShouldHandleReopen:hasVisibleWindows:`
///
/// Sent when the Dock icon is clicked, or the app is reopened while already
/// running. Craft implemented nothing, so the click did nothing.
///
/// Only acts when there is nothing visible — with a window already up, AppKit's
/// own behaviour (bring it forward) is the right one and returning true lets it
/// happen.
fn appShouldHandleReopen(_: objc.id, _: objc.SEL, app: objc.id, has_visible: bool) callconv(.c) bool {
    if (has_visible) return true;

    const windows = msgSend0(app, "windows");
    if (@intFromPtr(windows) == 0) return true;

    const countFn = @as(
        *const fn (objc.id, objc.SEL) callconv(.c) c_ulong,
        @ptrCast(&objc.objc_msgSend),
    );
    const count = countFn(windows, sel("count"));

    var reopened_ordinary_window = false;
    var i: c_ulong = 0;
    while (i < count) : (i += 1) {
        const window = msgSend1(windows, "objectAtIndex:", i);
        // `[NSApp windows]` includes panels and the offscreen windows AppKit
        // keeps for menus and tooltips. Ordering one of those front puts an
        // empty frame on screen, so only windows craft made are reopened.
        if (!isCraftWindow(window)) continue;
        if (tray_popover.owns(window)) {
            tray_popover.show();
            continue;
        }
        _ = msgSend1(window, "makeKeyAndOrderFront:", @as(objc.id, null));
        reopened_ordinary_window = true;
    }

    // Reopening without activating leaves the window behind whatever the user
    // clicked away to, which is not what clicking a Dock icon means.
    if (reopened_ordinary_window) _ = msgSend1(app, "activateIgnoringOtherApps:", true);
    return true;
}

/// Whether this is a window craft opened, rather than one AppKit keeps for its
/// own purposes.
///
/// Answered from the list of windows craft actually created, not by inspecting
/// one. The first version of this asked whether the content view *was* a
/// `WKWebView`, which is true only of the plain window: `--web-sidebar-material`
/// installs a backdrop container (macos.zig:959), `createWindowWithSidebar` sets
/// a split view controller (:2214), and `createWindowWithSidebarURL` installs
/// its own container (:3363). All three still keep their closed window alive, so
/// the reopen loop found them and skipped them — a Dock click on a sidebar app
/// activated the process and restored no window, which is the exact dead end
/// this delegate exists to remove.
///
/// A test cannot see that. It needs a real reopen event against a sidebar
/// window, so the fix is to stop inferring the answer at all.
fn isCraftWindow(window: objc.id) bool {
    return window_registry.isKnown(@intFromPtr(window));
}

var app_delegate_installed = false;
var external_return_label: ?[]const u8 = null;
var external_return_requested = false;

pub fn setExternalReturnLabel(label: []const u8) void {
    external_return_label = label;
}

/// `applicationWillTerminate:` — stop every `craft.fs.watch` stream before the
/// process goes, rather than leave FSEvents to notice.
fn appWillTerminate(_: objc.id, _: objc.SEL, _: objc.id) callconv(.c) void {
    if (comptime bridgeCompiled(.fs)) {
        if (global_fs_bridge) |bridge| bridge.stopAllWatches();
    }
    if (comptime bridgeCompiled(.keystroke_tap)) {
        if (global_keystroke_tap_bridge) |bridge| bridge.stopTap();
    }
    if (external_return_requested) std.process.exit(42);
}

/// Install craft's `NSApplicationDelegate`.
///
/// Called from both startup paths, and before `finishLaunching` on the tray
/// path, because a delegate installed after launch has already missed the
/// callbacks that only fire during it.
pub fn installAppDelegate() void {
    if (app_delegate_installed) return;

    const className = "CraftAppDelegate";
    var cls = objc.objc_getClass(className);
    if (cls == null) {
        cls = objc.objc_allocateClassPair(getClass("NSObject"), className, 0);
        if (cls == null) return;

        // BOOL return, so "B" rather than "c": on arm64 a BOOL is a real
        // `bool` and the two are not interchangeable in a method signature.
        _ = objc.class_addMethod(
            cls,
            sel("applicationShouldTerminateAfterLastWindowClosed:"),
            @as(objc.IMP, @ptrCast(@constCast(&appShouldTerminateAfterLastWindowClosed))),
            "B@:@",
        );
        _ = objc.class_addMethod(
            cls,
            sel("applicationShouldHandleReopen:hasVisibleWindows:"),
            @as(objc.IMP, @ptrCast(@constCast(&appShouldHandleReopen))),
            "B@:@B",
        );
        _ = objc.class_addMethod(
            cls,
            sel("applicationWillTerminate:"),
            @as(objc.IMP, @ptrCast(@constCast(&appWillTerminate))),
            "v@:@",
        );

        objc.objc_registerClassPair(cls);
    }

    const app = msgSend0(getClass("NSApplication"), "sharedApplication");
    // `delegate` is a weak reference, so the +1 from alloc/init is what keeps
    // this alive. One object for the life of the process, deliberately never
    // released: freeing it would leave NSApp pointing at freed memory the next
    // time the Dock icon is clicked.
    const delegate = msgSend0(msgSend0(@as(objc.id, @ptrCast(@alignCast(cls))), "alloc"), "init");
    msgSendVoid1(app, "setDelegate:", delegate);
    app_delegate_installed = true;

    // The notification centre's delegate has the same deadline — Apple wants
    // it set before the app finishes launching, so a notification the user
    // clicked to launch the app is not delivered to nobody. This is the point
    // #63 created for it. It is a no-op for an unbundled process.
    if (comptime bridgeCompiled(.notification)) {
        @import("bridge_notification.zig").installResponseDelegate();
    }

    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
        std.debug.print("[App] Installed NSApplicationDelegate\n", .{});
}

/// Initialize the NSApplication for regular apps (with Dock icon)
pub fn initApp() void {
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");

    installAppDelegate();

    const NSApplicationActivationPolicyRegular: c_long = 0;
    _ = msgSend1(app, "setActivationPolicy:", NSApplicationActivationPolicyRegular);
}

/// Initialize without finishing launch - for apps that will set policy later
pub fn initAppWithoutLaunching() void {
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");
    _ = app; // Just ensure app exists
    installAppDelegate();
}

/// Set the dock icon for the running NSApplication. `path` may point to any
/// image format Cocoa can decode (PNG/JPG/ICNS). A non-existent or
/// undecodable file is logged and ignored — we never want a broken icon
/// argument to bring the app down.
pub fn setApplicationIcon(path: []const u8) void {
    const NSApplication = getClass("NSApplication");
    const NSImage = getClass("NSImage");

    const path_str = createNSString(path);
    const image = msgSend1(msgSend0(NSImage, "alloc"), "initWithContentsOfFile:", path_str);
    if (image == null) {
        std.log.warn("setApplicationIcon: could not load image at '{s}'", .{path});
        return;
    }
    defer msgSendVoid0(image, "release");

    const app = msgSend0(NSApplication, "sharedApplication");
    msgSendVoid1(app, "setApplicationIconImage:", image);
}

// NSEventModifierFlags. A key equivalent implies Command already, so these
// name only what gets added on top of it.
const modifier_shift: c_ulong = 1 << 17;
const modifier_control: c_ulong = 1 << 18;
const modifier_option: c_ulong = 1 << 19;
const modifier_command: c_ulong = 1 << 20;

/// The AppKit selector for a role, resolved where the menu is declared.
///
/// A role `menu_roles.zig` does not define produces an item with a nil action,
/// which AppKit renders permanently greyed out — a failure you find by
/// launching the app and looking at it. The tables below are comptime-known, so
/// a typo is a build error instead.
fn menuRole(comptime name: []const u8) [*:0]const u8 {
    return comptime menu_roles.selectorFor(name) orelse
        @compileError("menu role \"" ++ name ++ "\" has no AppKit selector in menu_roles.zig");
}

/// One entry in the default menu bar.
///
/// Declaring the bar as data rather than as ~40 lines of msgSend per menu is
/// what keeps it readable at this size — and it keeps the default bar and an
/// app-declared one resolving roles through the same table.
/// The action craft's own Settings… item performs.
///
/// Deliberately not a `menu_roles.zig` role. That table can only hold real
/// AppKit action selectors, and AppKit publishes none for the Settings item —
/// a nil-target item naming a selector nobody implements is auto-disabled by
/// AppKit, which is how craft once shipped a menu bar of grey text.
pub const settings_action_selector: [*:0]const u8 = "craftOpenSettings:";

const external_return_selector: [*:0]const u8 = "craftReturnFromExternalWebView:";

fn craftReturnFromExternalWebView(_: objc.id, _: objc.SEL, _: objc.id) callconv(.c) void {
    if (external_return_label == null) return;
    external_return_requested = true;
    const app = msgSend0(getClass("NSApplication"), "sharedApplication");
    msgSendVoid1(app, "terminate:", @as(objc.id, null));
}

var settingsTargetClass: objc.Class = null;
var settings_target: ?objc.id = null;

fn craftOpenSettingsCallback(_: objc.id, _: objc.SEL, _: objc.id) callconv(.c) void {
    // A compile-time constant with nothing interpolated into it, so no caller
    // bytes reach the page and there is nothing here to escape.
    @import("bridge.zig").evalJS(
        "if(window.__craftSettingsOpen)window.__craftSettingsOpen();",
    ) catch |err| {
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[Menu] Settings chosen but no webview to notify: {any}\n", .{err});
    };
}

/// One retained target for every Settings item in the process.
///
/// Cached, because `objc_allocateClassPair` returns nil for a name that is
/// already registered — a second unguarded call would hand back a null target
/// and AppKit would grey the item out. Retained, because NSMenuItem does not
/// retain its target: a local would be released and the item would message
/// freed memory on the first click.
pub fn ensureSettingsTarget() ?objc.id {
    if (comptime builtin.os.tag != .macos) return null;
    if (settings_target != null) return settings_target;

    if (settingsTargetClass == null) {
        const NSObject = getClass("NSObject");
        settingsTargetClass = objc.objc_allocateClassPair(NSObject, "CraftSettingsTarget", 0);
        if (settingsTargetClass == null) return null;
        _ = objc.class_addMethod(
            settingsTargetClass,
            sel(settings_action_selector),
            @ptrCast(@constCast(&craftOpenSettingsCallback)),
            "v@:@",
        );
        _ = objc.class_addMethod(
            settingsTargetClass,
            sel(external_return_selector),
            @ptrCast(@constCast(&craftReturnFromExternalWebView)),
            "v@:@",
        );
        objc.objc_registerClassPair(settingsTargetClass);
    }

    settings_target = msgSend0(msgSend0(settingsTargetClass, "alloc"), "init");
    return settings_target;
}

const DefaultItem = struct {
    title: []const u8 = "",
    /// What the item performs. Null is a separator.
    selector: ?[*:0]const u8 = null,
    /// Key equivalent, lowercase. Empty means no shortcut.
    key: []const u8 = "",
    /// Modifiers beyond the Command a key equivalent already implies.
    extra_modifiers: c_ulong = 0,
    /// Append the app name to the title, as the App menu does: "Quit Craft".
    with_app_name: bool = false,
    /// Point the item at craft's own target instead of leaving it nil for the
    /// responder chain. Only meaningful with `settings_action_selector`.
    craft_target: bool = false,
};

const DefaultMenu = struct {
    /// Fallback title, used when `use_app_name` is set but the name could not
    /// be read.
    title: []const u8,
    items: []const DefaultItem,
    /// Title this menu with the app's name. AppKit is documented to show the
    /// application name over the first menu whatever we title it, but setting
    /// it explicitly costs nothing and does not depend on that.
    use_app_name: bool = false,
    /// Hand this menu to `-[NSApplication setWindowsMenu:]`, which makes AppKit
    /// maintain the list of open windows underneath it.
    is_windows_menu: bool = false,
};

/// The App menu. AppKit renders the first menu in the bar under the app's own
/// name in bold, and everything here is what a Mac user expects to find there.
const app_menu_items = [_]DefaultItem{
    .{ .title = "About", .selector = menuRole("about"), .with_app_name = true },
    .{},
    // Every Mac app has this, at exactly this position, on exactly this key.
    // An app that calls `craft.menu.set()` replaces the whole bar and loses it,
    // which is correct — it can declare `role: "settings"` to get it back, and
    // the same target answers either way.
    .{ .title = "Settings\u{2026}", .selector = settings_action_selector, .key = ",", .craft_target = true },
    .{},
    .{ .title = "Hide", .selector = menuRole("hide"), .key = "h", .with_app_name = true },
    .{ .title = "Hide Others", .selector = menuRole("hideOthers"), .key = "h", .extra_modifiers = modifier_option },
    .{ .title = "Show All", .selector = menuRole("showAll") },
    .{},
    .{ .title = "Quit", .selector = menuRole("quit"), .key = "q", .with_app_name = true },
};

/// The Edit menu, and the reason this function grew.
///
/// On macOS a menu item's key equivalent is how Cmd+X/C/V/A reach the responder
/// chain at all. Without these items an app that never calls `craft.menu.set()`
/// has no menu-driven clipboard: text fields get only whatever the WKWebView
/// intercepts for itself, and Cmd+C over a native control does nothing.
const edit_menu_items = [_]DefaultItem{
    .{ .title = "Undo", .selector = menuRole("undo"), .key = "z" },
    .{ .title = "Redo", .selector = menuRole("redo"), .key = "z", .extra_modifiers = modifier_shift },
    .{},
    .{ .title = "Cut", .selector = menuRole("cut"), .key = "x" },
    .{ .title = "Copy", .selector = menuRole("copy"), .key = "c" },
    .{ .title = "Paste", .selector = menuRole("paste"), .key = "v" },
    .{ .title = "Delete", .selector = menuRole("delete") },
    .{ .title = "Select All", .selector = menuRole("selectAll"), .key = "a" },
};

/// Reload and Force Reload land on the focused WKWebView, which implements
/// `reload:` and `reloadFromOrigin:` as action selectors. Dev consoles stay
/// reachable through Safari's Develop menu when `dev_tools` enables the
/// view's public `isInspectable` property.
const view_menu_items = [_]DefaultItem{
    .{ .title = "Reload", .selector = menuRole("reload"), .key = "r" },
    .{ .title = "Force Reload", .selector = menuRole("forceReload"), .key = "r", .extra_modifiers = modifier_shift },
    .{},
    .{ .title = "Enter Full Screen", .selector = menuRole("fullscreen"), .key = "f", .extra_modifiers = modifier_control },
};

const window_menu_items = [_]DefaultItem{
    .{ .title = "Minimize", .selector = menuRole("minimize"), .key = "m" },
    .{ .title = "Zoom", .selector = menuRole("zoom") },
    .{},
    .{ .title = "Close Window", .selector = menuRole("close"), .key = "w" },
    .{},
    .{ .title = "Bring All to Front", .selector = menuRole("front") },
};

const default_menus = [_]DefaultMenu{
    .{ .title = "App", .items = &app_menu_items, .use_app_name = true },
    .{ .title = "Edit", .items = &edit_menu_items },
    .{ .title = "View", .items = &view_menu_items },
    .{ .title = "Window", .items = &window_menu_items, .is_windows_menu = true },
};

/// Set the name AppKit shows for this app.
///
/// `-[NSProcessInfo processName]` is what the App menu title and the
/// "About X" / "Hide X" / "Quit X" items are built from, and for a bare binary
/// it is the executable's name — so every app launched through the shared
/// `craft` binary called itself "craft" in the menu bar. Setting it is the
/// whole of `--app-name`, and it is what makes a dev-mode app look like itself
/// without a packaging step.
///
/// Not the *kernel's* idea of the process name: `ps` and Activity Monitor read
/// that from the executable, and nothing running inside the process can change
/// it. Renaming there needs either a real `.app` bundle or an exec under a
/// different name.
///
/// Must run before `createApplicationMenu`, which reads the name once.
pub fn setProcessName(name: []const u8) void {
    // An empty name would leave the menu bar with a blank App menu and no way
    // to tell it apart from a missing one.
    if (name.len == 0) return;

    const NSProcessInfo = getClass("NSProcessInfo");
    const info = msgSend0(NSProcessInfo, "processInfo");
    if (info == null) return;
    msgSendVoid1(info, "setProcessName:", createNSString(name));
}

/// The app's display name: `-[NSProcessInfo processName]`, which is the
/// executable name for a bare binary, CFBundleName inside a `.app`, and
/// whatever `--app-name` said if it was given.
///
/// Copied into `buf` because the titles built from it are formatted, and a
/// name too long to fit is reported as absent rather than truncated — a cut
/// mid-codepoint would make `stringWithUTF8String:` return nil and the menu
/// item lose its title entirely.
fn appDisplayName(buf: []u8) ?[]const u8 {
    const NSProcessInfo = getClass("NSProcessInfo");
    const info = msgSend0(NSProcessInfo, "processInfo");
    if (info == null) return null;
    const name = msgSend0(info, "processName");
    if (name == null) return null;
    const utf8 = msgSend0(name, "UTF8String");
    if (utf8 == null) return null;
    const span = std.mem.span(@as([*:0]const u8, @ptrCast(utf8)));
    if (span.len == 0 or span.len > buf.len) return null;
    @memcpy(buf[0..span.len], span);
    return buf[0..span.len];
}

/// Create the default application menu bar: App, Edit, View and Window.
///
/// Every item is a role with a **nil target**, so AppKit walks the responder
/// chain to perform it — exactly as a nib-built menu would. That is what makes
/// Cmd+C reach the focused field editor or the WKWebView rather than a handler
/// of ours, which can see neither.
///
/// Replaced wholesale the moment an app calls `craft.menu.set()`.
pub fn createApplicationMenu() void {
    const NSApplication = getClass("NSApplication");
    const NSMenu = getClass("NSMenu");
    const NSMenuItem = getClass("NSMenuItem");

    const app = msgSend0(NSApplication, "sharedApplication");
    const main_menu = msgSend0(msgSend0(NSMenu, "alloc"), "init");
    defer msgSendVoid0(main_menu, "release");

    var name_buf: [128]u8 = undefined;
    const app_name = appDisplayName(&name_buf);

    for (default_menus) |menu_def| {
        const menu_title = createNSString(if (menu_def.use_app_name) (app_name orelse menu_def.title) else menu_def.title);
        const menu_item = msgSend0(msgSend0(NSMenuItem, "alloc"), "init");
        defer msgSendVoid0(menu_item, "release");
        msgSendVoid1(menu_item, "setTitle:", menu_title);
        const menu = msgSend1(msgSend0(NSMenu, "alloc"), "initWithTitle:", menu_title);
        defer msgSendVoid0(menu, "release");

        for (menu_def.items) |item| {
            const selector = item.selector orelse {
                msgSendVoid1(menu, "addItem:", msgSend0(NSMenuItem, "separatorItem"));
                continue;
            };

            // "Quit" becomes "Quit Craft" when we could read a name, and stays
            // "Quit" when we could not — a bare verb is a worse label than the
            // full one, but it is still the right item.
            var title_buf: [160]u8 = undefined;
            const return_label = if (item.craft_target) external_return_label else null;
            const title = if (return_label) |label| label else if (item.with_app_name) blk: {
                const name = app_name orelse break :blk item.title;
                break :blk std.fmt.bufPrint(&title_buf, "{s} {s}", .{ item.title, name }) catch item.title;
            } else item.title;

            const native_item = msgSend3(
                msgSend0(NSMenuItem, "alloc"),
                "initWithTitle:action:keyEquivalent:",
                createNSString(title),
                sel(if (return_label != null) external_return_selector else selector),
                createNSString(if (return_label != null) "" else item.key),
            );
            defer msgSendVoid0(native_item, "release");
            if (item.craft_target) {
                const target = ensureSettingsTarget() orelse {
                    // Without a target AppKit auto-disables the item, and a
                    // permanently grey Cmd+, is a worse outcome than no Cmd+,
                    // at all — so it is omitted rather than added dead.
                    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                        std.debug.print("[Menu] Settings target unavailable; omitting the item\n", .{});
                    continue;
                };
                msgSendVoid1(native_item, "setTarget:", target);
            }
            if (item.extra_modifiers != 0) {
                msgSendVoid1Ulong(native_item, "setKeyEquivalentModifierMask:", modifier_command | item.extra_modifiers);
            }
            msgSendVoid1(menu, "addItem:", native_item);
        }

        msgSendVoid1(menu_item, "setSubmenu:", menu);
        msgSendVoid1(main_menu, "addItem:", menu_item);

        // Told about the Window menu, AppKit keeps the list of open windows in
        // it and adds the checkmark for the active one.
        if (menu_def.is_windows_menu) msgSendVoid1(app, "setWindowsMenu:", menu);
    }

    msgSendVoid1(app, "setMainMenu:", main_menu);
}

/// Initialize for menubar/system tray apps (NO Dock icon)
pub fn initAppForTray() void {
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");

    // Use Accessory policy for menubar-only apps
    const NSApplicationActivationPolicyAccessory: c_long = 1;
    _ = msgSend1(app, "setActivationPolicy:", NSApplicationActivationPolicyAccessory);

    // Before `finishLaunching`, not after: a delegate installed afterwards has
    // already missed every callback that only fires during launch.
    installAppDelegate();

    // MUST call finishLaunching BEFORE creating status bar items!
    // This is the key - the working test does it in this order
    msgSendVoid0(app, "finishLaunching");

    // Create application menu for standard shortcuts (CMD+H, CMD+Q, etc.)
    createApplicationMenu();
}

/// Show all windows (call this AFTER creating system tray, BEFORE runApp)
pub fn showAllWindows() void {
    // Get all windows
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");
    const windows = msgSend0(app, "windows");

    // Show each window WITHOUT making it key (don't activate yet)
    const count_obj = msgSend0(windows, "count");
    const count: c_ulong = @intCast(@intFromPtr(count_obj));
    var i: c_ulong = 0;
    while (i < count) : (i += 1) {
        const window = msgSend1(windows, "objectAtIndex:", i);
        // Use orderFront instead of makeKeyAndOrderFront - this shows the window
        // without activating the app
        _ = msgSend1(window, "orderFront:", @as(?*anyopaque, null));
    }
}

pub fn runApp() void {
    startup_timing.mark(.runloop_entered);
    // Reported before `run`, which never returns.
    startup_timing.report();

    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");

    // App.run has already applied the startup policy. Do not activate here:
    // headless and windowless menubar apps must remain in the background.

    // Run event loop
    msgSendVoid0(app, "run");
}

/// Run with no Dock icon and no app-switcher entry.
///
/// `NSApplicationActivationPolicyAccessory`, the same policy menubar apps use.
/// For a headless run this is the difference between invisible and "invisible
/// except for the icon bouncing in the Dock".
pub fn setAccessoryActivationPolicy() void {
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");
    _ = msgSend1(app, "setActivationPolicy:", @as(c_long, 1));
}

pub fn activateWindowedApp() void {
    activateWindowedAppWithDockIcon(true);
}

/// Activate a visible window, whether or not the app also owns a status item.
/// Accessory policy hides the Dock icon but still permits window interaction.
/// Headless and windowless menubar apps must not call this.
pub fn activateWindowedAppWithDockIcon(show_dock_icon: bool) void {
    const NSApplication = getClass("NSApplication");
    const app = msgSend0(NSApplication, "sharedApplication");

    // Regular = 0, Accessory = 1; both support becoming active.
    _ = msgSend1(app, "setActivationPolicy:", @as(c_long, if (show_dock_icon) 0 else 1));

    // Bring the key (or first) window to front and activate the app.
    const key_window = msgSend0(app, "keyWindow");
    if (key_window) |w| {
        _ = msgSend1(w, "makeKeyAndOrderFront:", @as(?*anyopaque, null));
    } else {
        const windows = msgSend0(app, "windows");
        const count_obj = msgSend0(windows, "count");
        const count: c_ulong = @intCast(@intFromPtr(count_obj));
        // NSApplication.windows also contains status-item and other AppKit
        // utility windows. The first object need not accept keyboard focus.
        for (0..count) |index| {
            const window = msgSend1(windows, "objectAtIndex:", @as(c_ulong, @intCast(index)));
            if (msgSendBool(window, "isVisible") and msgSendBool(window, "canBecomeKeyWindow")) {
                _ = msgSend1(window, "makeKeyAndOrderFront:", @as(?*anyopaque, null));
                break;
            }
        }
    }

    _ = msgSend1(app, "activateIgnoringOtherApps:", @as(c_int, 1));
    startup_timing.mark(.window_shown);
}
