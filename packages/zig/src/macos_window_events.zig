const std = @import("std");
const builtin = @import("builtin");
const macos = @import("macos.zig");
const capabilities = @import("capabilities.zig");
const bridge_error = @import("bridge_error.zig");
const window_registry = @import("window_registry.zig");

const objc = macos.objc;

/// Install an NSWindowDelegate that translates AppKit window-state
/// transitions into `craft:window:*` events in JS. Today we cover:
///
///   `craft:window:focus` — windowDidBecomeKey
///   `craft:window:blur`  — windowDidResignKey
///   `craft:window:resize` — windowDidResize (size only — not the live drag)
///   `craft:window:move`  — windowDidMove
///   `craft:window:close` — windowWillClose
///   `craft:window:enter-fullscreen` — windowDidEnterFullScreen
///   `craft:window:leave-fullscreen` — windowDidExitFullScreen
///
/// "willClose" fires after AppKit has committed to closing the window —
/// i.e. you can't actually intercept it from here without subclassing
/// NSWindow's `-close`. That's out of scope for now; if an app needs
/// a close-confirmation dialog, install it on `beforeunload` from JS,
/// which fires before AppKit's close path runs.
///
/// macOS-only. Idempotent.
var installed: bool = false;
var delegate_instance: objc.id = null;

pub fn install(window: objc.id) void {
    if (builtin.target.os.tag != .macos) return;
    if (@intFromPtr(window) == 0) return;

    if (!installed) {
        const NSObject = macos.getClass("NSObject");
        const class_name = "CraftWindowDelegate";

        var cls = objc.objc_getClass(class_name);
        if (cls == null) {
            cls = objc.objc_allocateClassPair(NSObject, class_name, 0);
            if (cls == null) return;

            // Each delegate selector maps to a one-line emit fn below.
            addMethod(cls, "windowDidBecomeKey:", &windowDidBecomeKey);
            addMethod(cls, "windowDidResignKey:", &windowDidResignKey);
            addMethod(cls, "windowDidResize:", &windowDidResize);
            addMethod(cls, "windowDidMove:", &windowDidMove);
            addMethod(cls, "windowWillClose:", &windowWillClose);
            addMethod(cls, "windowDidMiniaturize:", &windowDidMiniaturize);
            addMethod(cls, "windowDidDeminiaturize:", &windowDidDeminiaturize);
            addMethod(cls, "windowDidEnterFullScreen:", &windowDidEnterFullScreen);
            addMethod(cls, "windowDidExitFullScreen:", &windowDidExitFullScreen);

            objc.objc_registerClassPair(cls);
        }

        delegate_instance = macos.msgSend0(macos.msgSend0(cls, "alloc"), "init");
        installed = true;
        // Ten channels, one delegate and reopen emitter. The names are composed in JS from
        // `__craftDeliverWindowEvent`, so no source scan could ever find them.
        inline for ([_]capabilities.Channel{
            .window_focus,
            .window_blur,
            .window_resize,
            .window_move,
            .window_close,
            .window_minimize,
            .window_restore,
            .window_enterfullscreen,
            .window_leavefullscreen,
            .window_reopen,
        }) |ch| {
            _ = capabilities.registerEmitter(ch);
        }

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
            std.debug.print("[WindowEvents] Installed NSWindowDelegate\n", .{});
        }
    }

    // The delegate is process-global but the window is per-instance;
    // each call attaches the same delegate to a new window. AppKit holds
    // the delegate weakly, so the global retain we did at init is what
    // keeps it alive across windows.
    _ = macos.msgSend1(window, "setDelegate:", delegate_instance);

    syncActivation(window);
}

/// State the window's activation to the page, without calling it a transition.
///
/// The delegate above only ever reports *changes*, which leaves the page with
/// no answer until the first one arrives. `craft-window-chrome.js` seeds itself
/// from `document.hasFocus()` to cover that, but a document-start script can
/// run before the window server has settled who is key, and on a window that
/// was ordered in behind another the local answer can be confidently wrong.
///
/// So the host restates it here, where `isKeyWindow` is authoritative. Sent as
/// a direct call rather than a focus/blur event because nothing has happened —
/// an app listening for `craft:window:focus` should hear about focus changes,
/// not about a window being attached to its delegate. `_applyWindowActive` is
/// idempotent and stays silent when the answer has not moved.
pub fn syncActivation(window: objc.id) void {
    if (builtin.target.os.tag != .macos) return;
    if (@intFromPtr(window) == 0) return;

    // This window's own webview, not the last one craft built: with two
    // windows open, the global answer told the Settings window whether the
    // *dashboard* was in front.
    const webview = macos.webViewForWindow(window) orelse return;
    const active = macos.msgSendBool(window, "isKeyWindow");

    const script = if (active)
        "if(window.craft&&window.craft._applyWindowActive)window.craft._applyWindowActive(true);"
    else
        "if(window.craft&&window.craft._applyWindowActive)window.craft._applyWindowActive(false);";

    const NSString = macos.getClass("NSString");
    const js_str = macos.msgSend1(NSString, "stringWithUTF8String:", @as([*:0]const u8, @ptrCast(script)));
    _ = macos.msgSend2(webview, "evaluateJavaScript:completionHandler:", js_str, @as(?*anyopaque, null));
}

fn addMethod(cls: objc.Class, sel_name: [*:0]const u8, imp: *const anyopaque) void {
    _ = objc.class_addMethod(cls, macos.sel(sel_name), @ptrCast(@constCast(imp)), "v@:@");
}

export fn windowDidBecomeKey(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    @import("tray_popover.zig").windowBecameKey(macos.msgSend0(notification, "object"));
    fire(notification, "focus", "");
}

export fn windowDidResignKey(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    fire(notification, "blur", "");
    // A tray popover closes when it loses the keyboard, like a real one.
    @import("tray_popover.zig").windowResignedKey(macos.msgSend0(notification, "object"));
}

export fn windowDidMiniaturize(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    fire(notification, "minimize", "");
}

export fn windowDidDeminiaturize(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    fire(notification, "restore", "");
}

export fn windowDidEnterFullScreen(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    fire(notification, "enter-fullscreen", "");
}

export fn windowDidExitFullScreen(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    fire(notification, "leave-fullscreen", "");
}

export fn windowDidResize(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    const window = macos.msgSend0(notification, "object");
    @import("tray_popover.zig").windowResized(window);
    if (@intFromPtr(window) == 0) return fire(notification, "resize", "");
    const frame = macos.msgSendRect(window, "frame");
    var buf: [192]u8 = undefined;
    // Include the window's ObjC pointer as a stable identifier so multi-
    // window apps can correlate which window resized. The pointer value
    // is opaque from JS but stable for the window's lifetime.
    const wid: usize = @intFromPtr(window);
    const detail = std.fmt.bufPrint(&buf, "{{\"id\":\"w{x}\",\"width\":{d},\"height\":{d}}}", .{
        wid, frame.size.width, frame.size.height,
    }) catch return fire(notification, "resize", "");
    fire(notification, "resize", detail);
}

export fn windowDidMove(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    const window = macos.msgSend0(notification, "object");
    if (@intFromPtr(window) == 0) return fire(notification, "move", "");
    const frame = macos.msgSendRect(window, "frame");
    var buf: [192]u8 = undefined;
    const wid: usize = @intFromPtr(window);
    const detail = std.fmt.bufPrint(&buf, "{{\"id\":\"w{x}\",\"x\":{d},\"y\":{d}}}", .{
        wid, frame.origin.x, frame.origin.y,
    }) catch return fire(notification, "move", "");
    fire(notification, "move", detail);
}

export fn windowWillClose(_: objc.id, _: objc.SEL, notification: objc.id) callconv(.c) void {
    const window = macos.msgSend0(notification, "object");
    macos.closeAttachedChildren(window);
    macos.detachParentWindow(window);
    fire(notification, "close", "");
}

/// Build `window.__craftDeliverWindowEvent('<name>', <detailJSON or {}>)`
/// and dispatch it into the page of the window the notification is about. JS
/// turns it into a `craft:window:<name>` CustomEvent.
///
/// The notification's `object` is that window, which matters as soon as an app
/// has two: delivering every window's focus, resize and close into whichever
/// webview craft built last told the Settings page that the *dashboard* had
/// been closed, and told the dashboard nothing at all.
fn fire(notification: objc.id, name: []const u8, detail_json: []const u8) void {
    const window = macos.msgSend0(notification, "object");
    // A notification whose window no longer owns a webview has nowhere valid
    // to go. Falling back to the process-global page leaks that close/focus
    // transition into an unrelated window, which is worse than dropping it.
    const webview = macos.webViewForWindow(window) orelse return;
    deliver(webview, name, detail_json, null);

    // A typed child handle lives in its creator page, while the child page
    // calls itself `main`. Send the same transition to both views with the id
    // each Window instance expects. This is an ownership route, not a process
    // broadcast: unrelated windows never see the event.
    const handle = @intFromPtr(window);
    const owner = window_registry.ownerWebViewOf(handle) orelse return;
    if (owner == @intFromPtr(webview)) return;
    const window_name = window_registry.nameOf(handle) orelse return;
    deliver(@ptrFromInt(owner), name, detail_json, window_name);
}

fn deliver(webview: objc.id, name: []const u8, detail_json: []const u8, window_name: ?[]const u8) void {
    if (webview == null) return;

    var script: std.ArrayListUnmanaged(u8) = .empty;
    defer script.deinit(std.heap.c_allocator);

    script.appendSlice(std.heap.c_allocator, "if (window.__craftDeliverWindowEvent) window.__craftDeliverWindowEvent(\"") catch return;
    bridge_error.appendJsonEscaped(std.heap.c_allocator, &script, name) catch return;
    script.appendSlice(std.heap.c_allocator, "\",") catch return;
    if (detail_json.len > 0) {
        script.appendSlice(std.heap.c_allocator, detail_json) catch return;
    } else {
        script.appendSlice(std.heap.c_allocator, "{}") catch return;
    }
    if (window_name) |id| {
        script.appendSlice(std.heap.c_allocator, ",\"") catch return;
        bridge_error.appendJsonEscaped(std.heap.c_allocator, &script, id) catch return;
        script.append(std.heap.c_allocator, '"') catch return;
    }
    script.appendSlice(std.heap.c_allocator, ");") catch return;
    script.append(std.heap.c_allocator, 0) catch return;

    const NSString = macos.getClass("NSString");
    const js_str = macos.msgSend1(NSString, "stringWithUTF8String:", @as([*:0]const u8, @ptrCast(script.items.ptr)));
    _ = macos.msgSend2(webview, "evaluateJavaScript:completionHandler:", js_str, @as(?*anyopaque, null));
}

/// Notify a retained named window that `window.open` raised it again, passing
/// the requested `name` and optional `url` via `craft:window:reopen`.
///
/// Reopening a retained window keeps its live page rather than reloading, so
/// callers that target a specific query/route (e.g. Settings opening directly
/// at `?pane=software-update`) can handle the navigation in-page without a
/// hand-wired BroadcastChannel sidecar.
pub fn emitReopen(window: objc.id, name: []const u8, url: ?[]const u8) void {
    if (builtin.target.os.tag != .macos) return;
    if (@intFromPtr(window) == 0) return;
    const webview = macos.webViewForWindow(window) orelse return;

    var detail: std.ArrayListUnmanaged(u8) = .empty;
    defer detail.deinit(std.heap.c_allocator);

    detail.appendSlice(std.heap.c_allocator, "{\"name\":\"") catch return;
    bridge_error.appendJsonEscaped(std.heap.c_allocator, &detail, name) catch return;
    detail.append(std.heap.c_allocator, '"') catch return;
    if (url) |u| {
        detail.appendSlice(std.heap.c_allocator, ",\"url\":\"") catch return;
        bridge_error.appendJsonEscaped(std.heap.c_allocator, &detail, u) catch return;
        detail.append(std.heap.c_allocator, '"') catch return;
    }
    detail.append(std.heap.c_allocator, '}') catch return;

    deliver(webview, "reopen", detail.items, null);
}
