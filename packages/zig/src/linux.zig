const std = @import("std");
const builtin = @import("builtin");
const bridge_autolaunch = @import("bridge_autolaunch.zig");
const bridge_capabilities = @import("bridge_capabilities.zig");
const bridge_error = @import("bridge_error.zig");
const bridge_log = @import("bridge_log.zig");
const bridge_origin = @import("bridge_origin.zig");
const bridge_prefs = @import("bridge_prefs.zig");
const bridge_timers = @import("bridge_timers.zig");
const bridge_tray = @import("bridge_tray.zig");
const desktop_capabilities = @import("desktop_capabilities.zig");
const desktop_bridge_envelope = @import("desktop_bridge_envelope.zig");
const desktop_window_controls = @import("desktop_window_controls.zig");
const desktop_window_evaluations = @import("desktop_window_evaluations.zig");
const desktop_window_registry = @import("desktop_window_registry.zig");
const desktop_window_events = @import("desktop_window_events.zig");
const desktop_window_reads = @import("desktop_window_reads.zig");
const drag_regions = @import("drag_regions.zig");
const json_utils = @import("json_utils.zig");
const io_context = @import("io_context.zig");
const desktop_deep_link = @import("desktop_deep_link.zig");
const desktop_instance = @import("desktop_instance.zig");
const lifecycle_policy = @import("lifecycle_policy.zig");
const linux_desktop = @import("linux_desktop.zig");
const linux_tray = @import("linux_tray.zig");
const request_context = @import("request_context.zig");
const tray_menu = @import("tray_menu.zig");
const window_context = @import("window_context.zig");
const window_registry = @import("window_registry.zig");
const window_reply_target = @import("window_reply_target.zig");

// Linux implementation using GTK3 and WebKit2GTK 4.1.
// Requires: libgtk-3-dev, libwebkit2gtk-4.1-dev

// GTK and WebKit C bindings
pub extern "c" fn gtk_init(argc: ?*c_int, argv: ?*anyopaque) void;
pub extern "c" fn gtk_application_new(application_id: [*:0]const u8, flags: c_int) ?*anyopaque;
pub extern "c" fn g_application_register(app: *anyopaque, cancellable: ?*anyopaque, err: ?*?*anyopaque) c_int;
pub extern "c" fn g_application_get_is_remote(app: *anyopaque) c_int;
pub extern "c" fn g_application_get_dbus_connection(app: *anyopaque) ?*anyopaque;
pub extern "c" fn g_dbus_connection_flush_sync(connection: *anyopaque, cancellable: ?*anyopaque, err: ?*?*anyopaque) c_int;
pub extern "c" fn g_application_open(app: *anyopaque, files: [*]*anyopaque, n_files: c_int, hint: [*:0]const u8) void;
pub extern "c" fn g_file_new_for_uri(uri: [*:0]const u8) ?*anyopaque;
pub extern "c" fn g_file_get_uri(file: *anyopaque) ?[*:0]u8;
pub extern "c" fn g_application_run(app: *anyopaque, argc: c_int, argv: [*c][*c]u8) c_int;
pub extern "c" fn g_object_unref(object: *anyopaque) void;
pub extern "c" fn gtk_application_window_new(app: *anyopaque) *anyopaque;
pub extern "c" fn gtk_window_set_title(window: *anyopaque, title: [*:0]const u8) void;
pub extern "c" fn gtk_window_set_default_size(window: *anyopaque, width: c_int, height: c_int) void;
pub extern "c" fn gtk_window_resize(window: *anyopaque, width: c_int, height: c_int) void;
pub extern "c" fn gtk_window_present(window: *anyopaque) void;
pub extern "c" fn gtk_window_close(window: *anyopaque) void;
pub extern "c" fn gtk_window_set_decorated(window: *anyopaque, decorated: c_int) void;
pub extern "c" fn gtk_window_set_resizable(window: *anyopaque, resizable: c_int) void;
pub extern "c" fn gtk_window_get_resizable(window: *anyopaque) c_int;
pub extern "c" fn gtk_window_set_keep_above(window: *anyopaque, setting: c_int) void;
pub extern "c" fn gtk_window_set_urgency_hint(window: *anyopaque, setting: c_int) void;
pub extern "c" fn gtk_window_set_transient_for(window: *anyopaque, parent: ?*anyopaque) void;
pub extern "c" fn gtk_window_set_destroy_with_parent(window: *anyopaque, setting: c_int) void;
pub extern "c" fn gtk_widget_set_sensitive(widget: *anyopaque, sensitive: c_int) void;
pub extern "c" fn gtk_widget_get_sensitive(widget: *anyopaque) c_int;
pub extern "c" fn gtk_window_set_geometry_hints(window: *anyopaque, geometry_widget: ?*anyopaque, geometry: ?*const GdkGeometry, geom_mask: c_int) void;
pub extern "c" fn gtk_window_fullscreen(window: *anyopaque) void;
pub extern "c" fn gtk_window_unfullscreen(window: *anyopaque) void;
pub extern "c" fn gtk_window_maximize(window: *anyopaque) void;
pub extern "c" fn gtk_window_unmaximize(window: *anyopaque) void;
pub extern "c" fn gtk_window_iconify(window: *anyopaque) void;
pub extern "c" fn gtk_widget_hide(widget: *anyopaque) void;
pub extern "c" fn gtk_widget_show(widget: *anyopaque) void;
pub extern "c" fn gtk_widget_destroy(widget: *anyopaque) void;
pub extern "c" fn gtk_widget_get_visible(widget: *anyopaque) c_int;
pub extern "c" fn gtk_window_move(window: *anyopaque, x: c_int, y: c_int) void;
pub extern "c" fn gtk_window_begin_move_drag(window: *anyopaque, button: c_int, root_x: c_int, root_y: c_int, timestamp: u32) void;
pub extern "c" fn gtk_window_get_position(window: *anyopaque, x: *c_int, y: *c_int) void;
pub extern "c" fn gtk_window_get_size(window: *anyopaque, width: *c_int, height: *c_int) void;
pub extern "c" fn gtk_window_get_title(window: *anyopaque) ?[*:0]const u8;
pub extern "c" fn gtk_window_is_active(window: *anyopaque) c_int;
pub extern "c" fn gtk_widget_get_window(widget: *anyopaque) ?*anyopaque;
pub extern "c" fn gdk_window_get_state(window: *anyopaque) c_uint;
pub extern "c" fn gdk_display_get_default_seat(display: *anyopaque) ?*anyopaque;
pub extern "c" fn gdk_seat_get_pointer(seat: *anyopaque) ?*anyopaque;
pub extern "c" fn gdk_device_get_position(device: *anyopaque, screen: ?*?*anyopaque, x: *c_int, y: *c_int) void;
pub extern "c" fn gdk_display_get_monitor_at_window(display: *anyopaque, window: *anyopaque) ?*anyopaque;
pub extern "c" fn gdk_monitor_get_workarea(monitor: *anyopaque, dest: *GdkRectangle) void;

const GDK_BUTTON_PRESS: c_int = 4;
const GDK_2BUTTON_PRESS: c_int = 5;
const GDK_WINDOW_STATE_MAXIMIZED: c_uint = 4;

const GdkEventButton = extern struct {
    type: c_int,
    window: ?*anyopaque,
    send_event: i8,
    time: u32,
    x: f64,
    y: f64,
    axes: ?*f64,
    state: c_uint,
    button: c_uint,
    device: ?*anyopaque,
    x_root: f64,
    y_root: f64,
};

const GdkRectangle = extern struct { x: c_int, y: c_int, width: c_int, height: c_int };
const GdkGeometry = extern struct {
    min_width: c_int = 0,
    min_height: c_int = 0,
    max_width: c_int = 0,
    max_height: c_int = 0,
    base_width: c_int = 0,
    base_height: c_int = 0,
    width_inc: c_int = 0,
    height_inc: c_int = 0,
    min_aspect: f64 = 0,
    max_aspect: f64 = 0,
    win_gravity: c_int = 0,
};

pub extern "c" fn webkit_web_view_new() *anyopaque;
pub extern "c" fn webkit_web_view_new_with_context(context: *anyopaque) *anyopaque;
pub extern "c" fn webkit_website_data_manager_new(first_property_name: [*:0]const u8, ...) ?*anyopaque;
pub extern "c" fn webkit_web_context_new_with_website_data_manager(manager: *anyopaque) ?*anyopaque;
pub extern "c" fn webkit_web_context_get_cookie_manager(context: *anyopaque) ?*anyopaque;
pub extern "c" fn webkit_cookie_manager_set_persistent_storage(cookie_manager: *anyopaque, filename: [*:0]const u8, storage: c_int) void;
pub extern "c" fn g_getenv(variable: [*:0]const u8) ?[*:0]const u8;
pub extern "c" fn webkit_web_view_load_uri(webview: *anyopaque, uri: [*:0]const u8) void;
pub extern "c" fn webkit_web_view_load_html(webview: *anyopaque, html: [*:0]const u8, base_uri: [*:0]const u8) void;
pub extern "c" fn webkit_web_view_reload(webview: *anyopaque) void;
pub extern "c" fn webkit_web_view_get_uri(webview: *anyopaque) ?[*:0]const u8;
pub extern "c" fn webkit_policy_decision_use(decision: *anyopaque) void;
pub extern "c" fn webkit_policy_decision_ignore(decision: *anyopaque) void;
pub extern "c" fn webkit_navigation_policy_decision_get_navigation_action(decision: *anyopaque) ?*anyopaque;
pub extern "c" fn webkit_navigation_action_get_request(action: *anyopaque) ?*anyopaque;
pub extern "c" fn webkit_uri_request_get_uri(request: *anyopaque) ?[*:0]const u8;
pub extern "c" fn webkit_user_script_unref(script: *anyopaque) void;
pub extern "c" fn webkit_web_view_get_settings(webview: *anyopaque) *anyopaque;
pub extern "c" fn webkit_settings_set_enable_developer_extras(settings: *anyopaque, enabled: c_int) void;
pub extern "c" fn webkit_settings_set_enable_webgl(settings: *anyopaque, enabled: c_int) void;
pub extern "c" fn webkit_settings_set_javascript_can_access_clipboard(settings: *anyopaque, enabled: c_int) void;
pub extern "c" fn webkit_settings_set_hardware_acceleration_policy(settings: *anyopaque, policy: c_int) void;
pub extern "c" fn webkit_settings_set_enable_javascript(settings: *anyopaque, enabled: c_int) void;
// Media stream (camera/microphone) support
pub extern "c" fn webkit_settings_set_enable_media_stream(settings: *anyopaque, enabled: c_int) void;
pub extern "c" fn webkit_settings_set_enable_mediasource(settings: *anyopaque, enabled: c_int) void;
pub extern "c" fn webkit_settings_set_enable_media_capabilities(settings: *anyopaque, enabled: c_int) void;
// Permission request handling
pub extern "c" fn webkit_permission_request_allow(request: *anyopaque) void;
pub extern "c" fn webkit_permission_request_deny(request: *anyopaque) void;

// Permission request type checking via GObject type system
pub extern "c" fn g_type_check_instance_is_a(instance: *anyopaque, iface_type: c_ulong) c_int;
pub extern "c" fn webkit_user_media_permission_is_for_audio_device(request: *anyopaque) c_int;
pub extern "c" fn webkit_user_media_permission_is_for_video_device(request: *anyopaque) c_int;

// GObject type getters for permission request types
pub extern "c" fn webkit_user_media_permission_request_get_type() c_ulong;
pub extern "c" fn webkit_geolocation_permission_request_get_type() c_ulong;
pub extern "c" fn webkit_notification_permission_request_get_type() c_ulong;
pub extern "c" fn webkit_clipboard_permission_request_get_type() c_ulong;

// JavaScript execution
pub extern "c" fn webkit_web_view_run_javascript(
    webview: *anyopaque,
    script: [*:0]const u8,
    cancellable: ?*anyopaque,
    callback: ?*const fn (*anyopaque, *anyopaque, ?*anyopaque) callconv(.c) void,
    user_data: ?*anyopaque,
) void;
pub extern "c" fn webkit_web_view_run_javascript_finish(
    webview: *anyopaque,
    result: *anyopaque,
    error_ptr: ?*?*GError,
) ?*anyopaque;
pub extern "c" fn webkit_javascript_result_unref(result: *anyopaque) void;
pub extern "c" fn jsc_value_get_context(value: *anyopaque) ?*anyopaque;
pub extern "c" fn jsc_context_get_exception(context: *anyopaque) ?*anyopaque;
pub extern "c" fn jsc_value_is_undefined(value: *anyopaque) c_int;
pub extern "c" fn g_error_free(err: *GError) void;
const GError = extern struct { domain: c_uint, code: c_int, message: [*:0]u8 };

// User content manager for injecting scripts
pub extern "c" fn webkit_web_view_get_user_content_manager(webview: *anyopaque) *anyopaque;
pub extern "c" fn webkit_user_script_new(
    source: [*:0]const u8,
    injected_frames: c_int,
    injection_time: c_int,
    allow_list: ?*anyopaque,
    block_list: ?*anyopaque,
) *anyopaque;
pub extern "c" fn webkit_user_content_manager_add_script(manager: *anyopaque, script: *anyopaque) void;
pub extern "c" fn webkit_user_content_manager_remove_all_scripts(manager: *anyopaque) void;
pub extern "c" fn webkit_user_content_manager_register_script_message_handler(manager: *anyopaque, name: [*:0]const u8) c_int;
pub extern "c" fn webkit_javascript_result_get_js_value(result: *anyopaque) *anyopaque;
pub extern "c" fn jsc_value_to_json(value: *anyopaque, indent: c_uint) ?[*:0]u8;

pub extern "c" fn gtk_container_add(container: *anyopaque, widget: *anyopaque) void;
extern "c" fn gtk_box_new(orientation: c_int, spacing: c_int) *anyopaque;
extern "c" fn gtk_box_pack_start(box: *anyopaque, child: *anyopaque, expand: c_int, fill: c_int, padding: c_uint) void;
extern "c" fn gtk_widget_grab_focus(widget: *anyopaque) void;
extern "c" fn g_application_activate(app: *anyopaque) void;
extern "c" fn g_application_hold(app: *anyopaque) void;
extern "c" fn g_application_release(app: *anyopaque) void;
extern "c" fn g_application_quit(app: *anyopaque) void;
extern "c" fn g_simple_action_new(name: [*:0]const u8, parameter_type: ?*const anyopaque) *anyopaque;
extern "c" fn g_action_map_add_action(map: *anyopaque, action: *anyopaque) void;
extern "c" fn g_action_group_activate_action(group: *anyopaque, name: [*:0]const u8, parameter: ?*anyopaque) void;
extern "c" fn g_variant_new_string(text: [*:0]const u8) *anyopaque;
extern "c" fn g_variant_get_string(variant: *anyopaque, length: ?*usize) [*:0]const u8;

pub extern "c" fn g_signal_connect_data(
    instance: *anyopaque,
    detailed_signal: [*:0]const u8,
    c_handler: *const anyopaque,
    data: ?*anyopaque,
    destroy_data: ?*anyopaque,
    connect_flags: c_int,
) c_ulong;

/// Permission policy configuration - secure by default (deny all sensitive permissions)
pub const PermissionPolicy = struct {
    allow_camera: bool = false,
    allow_microphone: bool = false,
    allow_geolocation: bool = false,
    allow_notifications: bool = true,
    allow_clipboard: bool = true,
};

var permission_policy: PermissionPolicy = .{};

pub fn setPermissionPolicy(policy: PermissionPolicy) void {
    permission_policy = policy;
}

/// Permission request signal handler - checks permission type and respects policy
fn onPermissionRequest(webview: *anyopaque, request: *anyopaque, user_data: ?*anyopaque) callconv(.c) c_int {
    _ = webview;
    _ = user_data;

    // Check if this is a user media (camera/microphone) permission request
    const user_media_type = webkit_user_media_permission_request_get_type();
    if (g_type_check_instance_is_a(request, user_media_type) != 0) {
        const is_audio = webkit_user_media_permission_is_for_audio_device(request) != 0;
        const is_video = webkit_user_media_permission_is_for_video_device(request) != 0;

        if (is_video and is_audio) {
            // Request for both camera and microphone
            if (permission_policy.allow_camera and permission_policy.allow_microphone) {
                std.debug.print("[Permission] Allowed: camera + microphone\n", .{});
                webkit_permission_request_allow(request);
            } else {
                std.debug.print("[Permission] Denied: camera + microphone (camera={}, mic={})\n", .{ permission_policy.allow_camera, permission_policy.allow_microphone });
                webkit_permission_request_deny(request);
            }
        } else if (is_video) {
            if (permission_policy.allow_camera) {
                std.debug.print("[Permission] Allowed: camera\n", .{});
                webkit_permission_request_allow(request);
            } else {
                std.debug.print("[Permission] Denied: camera\n", .{});
                webkit_permission_request_deny(request);
            }
        } else if (is_audio) {
            if (permission_policy.allow_microphone) {
                std.debug.print("[Permission] Allowed: microphone\n", .{});
                webkit_permission_request_allow(request);
            } else {
                std.debug.print("[Permission] Denied: microphone\n", .{});
                webkit_permission_request_deny(request);
            }
        } else {
            std.debug.print("[Permission] Denied: unknown media device\n", .{});
            webkit_permission_request_deny(request);
        }
        return 1;
    }

    // Check if this is a geolocation permission request
    const geolocation_type = webkit_geolocation_permission_request_get_type();
    if (g_type_check_instance_is_a(request, geolocation_type) != 0) {
        if (permission_policy.allow_geolocation) {
            std.debug.print("[Permission] Allowed: geolocation\n", .{});
            webkit_permission_request_allow(request);
        } else {
            std.debug.print("[Permission] Denied: geolocation\n", .{});
            webkit_permission_request_deny(request);
        }
        return 1;
    }

    // Check if this is a notification permission request
    const notification_type = webkit_notification_permission_request_get_type();
    if (g_type_check_instance_is_a(request, notification_type) != 0) {
        if (permission_policy.allow_notifications) {
            std.debug.print("[Permission] Allowed: notifications\n", .{});
            webkit_permission_request_allow(request);
        } else {
            std.debug.print("[Permission] Denied: notifications\n", .{});
            webkit_permission_request_deny(request);
        }
        return 1;
    }

    // Check if this is a clipboard permission request
    const clipboard_type = webkit_clipboard_permission_request_get_type();
    if (g_type_check_instance_is_a(request, clipboard_type) != 0) {
        if (permission_policy.allow_clipboard) {
            std.debug.print("[Permission] Allowed: clipboard\n", .{});
            webkit_permission_request_allow(request);
        } else {
            std.debug.print("[Permission] Denied: clipboard\n", .{});
            webkit_permission_request_deny(request);
        }
        return 1;
    }

    // Deny unknown permission types (secure by default)
    std.debug.print("[Permission] Denied: unknown permission type\n", .{});
    webkit_permission_request_deny(request);
    return 1;
}

// Multi-window registry
pub const WindowEntry = struct {
    id: u32,
    gtk_window: *anyopaque,
    webview: *anyopaque,
};

var desktop_windows: desktop_window_registry.Registry = .{};
var pending_evaluations: desktop_window_evaluations.Tracker = .{};

fn sendEvaluationResult(pending: desktop_window_evaluations.Pending, json: []const u8) void {
    const sender = desktop_windows.byId(pending.sender_id) orelse return;
    window_context.push(sender.window, sender.webview);
    defer window_context.pop();
    request_context.push(pending.request_id);
    defer request_context.pop();
    bridge_error.sendResultToJS(std.heap.c_allocator, "executeJavaScript", json);
}

fn sendEvaluationError(pending: desktop_window_evaluations.Pending, err: bridge_error.BridgeError) void {
    const sender = desktop_windows.byId(pending.sender_id) orelse return;
    window_context.push(sender.window, sender.webview);
    defer window_context.pop();
    request_context.push(pending.request_id);
    defer request_context.pop();
    bridge_error.sendErrorToJS(std.heap.c_allocator, "executeJavaScript", err);
}

fn invalidateEvaluations(window_id: u32) void {
    var cancelled: [desktop_window_evaluations.capacity]desktop_window_evaluations.Pending = undefined;
    for (pending_evaluations.invalidateWindow(window_id, &cancelled)) |pending| {
        if (pending.sender_id != window_id) sendEvaluationError(pending, error.Cancelled);
    }
}

const EvaluationCallback = struct { ticket: u64 };

fn onEvaluationFinished(webview: *anyopaque, async_result: *anyopaque, user_data: ?*anyopaque) callconv(.c) void {
    const callback: *EvaluationCallback = @ptrCast(@alignCast(user_data orelse return));
    defer std.heap.c_allocator.destroy(callback);
    var native_error: ?*GError = null;
    const native_result = webkit_web_view_run_javascript_finish(webview, async_result, &native_error);
    defer if (native_error) |err| g_error_free(err);
    defer if (native_result) |result| webkit_javascript_result_unref(result);
    const pending = pending_evaluations.take(callback.ticket) orelse return;
    if (desktop_windows.byId(pending.target_id) == null) return;
    if (native_error != null or native_result == null) return sendEvaluationError(pending, error.NativeCallFailed);
    const value = webkit_javascript_result_get_js_value(native_result.?);
    const context = jsc_value_get_context(value) orelse return sendEvaluationError(pending, error.NativeCallFailed);
    if (jsc_context_get_exception(context) != null) return sendEvaluationError(pending, error.NativeCallFailed);
    if (jsc_value_is_undefined(value) != 0) return sendEvaluationResult(pending, "null");
    const json_z = jsc_value_to_json(value, 0) orelse return sendEvaluationError(pending, error.NativeCallFailed);
    defer g_free(@ptrCast(json_z));
    const json = std.mem.span(json_z);
    if (!desktop_window_evaluations.validResultJson(json)) return sendEvaluationError(pending, error.NativeCallFailed);
    sendEvaluationResult(pending, json);
}

fn onWindowNavigation(webview: *anyopaque, load_event: c_int, _: ?*anyopaque) callconv(.c) void {
    if (load_event != 0) return; // WEBKIT_LOAD_STARTED
    const entry = desktop_windows.byWebview(@intFromPtr(webview)) orelse return;
    bridge_timers.forgetWebView(entry.webview);
    drag_regions.forget(entry.webview);
    invalidateEvaluations(entry.id);
}

pub fn getWindowById(id: u32) ?WindowEntry {
    const entry = desktop_windows.byId(id) orelse return null;
    return .{ .id = entry.id, .gtk_window = @ptrFromInt(entry.window), .webview = @ptrFromInt(entry.webview) };
}

pub fn getWindowCount() u32 {
    return @intCast(desktop_windows.count());
}

fn desktopTarget(id: u32) ?linux_desktop.Target {
    const entry = desktop_windows.byId(id) orelse return null;
    return .{ .window = entry.window, .webview = entry.webview };
}

fn registerWindow(gtk_window: *anyopaque, webview: *anyopaque) ?u32 {
    return desktop_windows.remember(@intFromPtr(gtk_window), @intFromPtr(webview));
}

/// GTK emits delete-event before destroying a window on titlebar close or
/// `gtk_window_close`. Tray and `keepRunning` apps hide their primary window
/// instead so its WebKitWebView, DOM, and tray handlers stay alive (#588).
fn onWindowDeleteEvent(widget: *anyopaque, _: *anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    const handle = @intFromPtr(widget);
    if (lifecycle_policy.shouldHideInsteadOfDestroy(
        quit_on_last_window_closed,
        window_registry.nameOf(handle) != null,
        app_quitting,
    )) {
        gtk_widget_hide(widget);
        if (desktop_windows.byWindow(handle)) |entry| {
            deliverWindowEvent(entry, "close", "");
        }
        return 1;
    }
    return 0;
}

/// GTK emits destroy for titlebar closes as well as programmatic closes.
/// Forget the handle at actual teardown, so neither path leaves a stale
/// webview eligible for bridge replies.
fn onWindowDestroyed(widget: *anyopaque, _: ?*anyopaque) callconv(.c) void {
    if (desktop_windows.byWindow(@intFromPtr(widget))) |entry| {
        invalidateEvaluations(entry.id);
        deliverWindowEvent(entry, "close", "");
    }
    const entry = desktop_windows.forgetWindow(@intFromPtr(widget)) orelse return;
    bridge_timers.forgetWebView(entry.webview);
    drag_regions.forget(entry.webview);
    forgetTrustedOrigin(entry.webview);
    linux_desktop.windowDestroyed(entry.id);
    const relationship: window_registry.Relationship = window_registry.relationshipOf(entry.window) orelse .{};
    window_registry.forgetOwner(entry.webview);
    window_registry.forget(entry.window);
    if (relationship.parent) |parent| updateModalParent(parent);
}

/// GTK's `set_modal` blocks every app window. Keep only the chosen parent
/// insensitive while at least one of its modal children is actually visible.
fn updateModalParent(parent: window_registry.Handle) void {
    const parent_entry = desktop_windows.byWindow(parent) orelse return;
    var children: [window_registry.capacity]window_registry.Handle = undefined;
    for (window_registry.childrenOf(parent, &children)) |handle| {
        const relationship = window_registry.relationshipOf(handle) orelse continue;
        if (relationship.modal and desktop_windows.byWindow(handle) != null and
            gtk_widget_get_visible(@ptrFromInt(handle)) != 0)
        {
            if (parent_entry.modal_parent_was_enabled == null and
                desktop_windows.rememberModalParentState(parent, gtk_widget_get_sensitive(@ptrFromInt(parent)) != 0))
                gtk_widget_set_sensitive(@ptrFromInt(parent), 0);
            return;
        }
    }
    if (desktop_windows.takeModalParentState(parent)) |was_sensitive|
        gtk_widget_set_sensitive(@ptrFromInt(parent), if (was_sensitive) 1 else 0);
}

fn deliverToWebview(webview: usize, name: []const u8, detail_json: []const u8, window_name: ?[]const u8) void {
    const script = desktop_window_events.format(std.heap.c_allocator, name, detail_json, window_name) catch return;
    defer std.heap.c_allocator.free(script);
    const script_z = @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script) catch return;
    defer std.heap.c_allocator.free(script_z);
    webkit_web_view_run_javascript(@ptrFromInt(webview), script_z, null, null, null);
}

fn deliverWindowEvent(entry: desktop_window_registry.Entry, name: []const u8, detail_json: []const u8) void {
    deliverToWebview(entry.webview, name, detail_json, null);
    const owner = window_registry.ownerWebViewOf(entry.window) orelse return;
    if (owner == entry.webview or desktop_windows.byWebview(owner) == null) return;
    const window_name = window_registry.nameOf(entry.window) orelse return;
    deliverToWebview(owner, name, detail_json, window_name);
}

fn onWindowFocusIn(widget: *anyopaque, _: *anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    if (desktop_windows.byWindow(@intFromPtr(widget))) |entry| deliverWindowEvent(entry, "focus", "");
    return 0;
}

fn onWindowFocusOut(widget: *anyopaque, _: *anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    if (desktop_windows.byWindow(@intFromPtr(widget))) |entry| deliverWindowEvent(entry, "blur", "");
    return 0;
}

fn toCIntCoord(value: f64) ?c_int {
    if (!std.math.isFinite(value)) return null;
    const rounded = @round(value);
    if (rounded < @as(f64, @floatFromInt(std.math.minInt(c_int))) or
        rounded > @as(f64, @floatFromInt(std.math.maxInt(c_int))))
        return null;
    return @intFromFloat(rounded);
}

/// Intercepts left mouse-down inside registered `data-craft-drag` regions
/// before WebKit dispatches it to the DOM (#587), starting a native window
/// move drag or toggling maximize on double-click.
fn onWebViewButtonPress(widget: *anyopaque, event: *const GdkEventButton, _: ?*anyopaque) callconv(.c) c_int {
    if (event.button != 1) return 0;
    if (!std.math.isFinite(event.x) or !std.math.isFinite(event.y)) return 0;
    const entry = desktop_windows.byWebview(@intFromPtr(widget)) orelse return 0;
    if (!drag_regions.hits(entry.webview, event.x, event.y)) return 0;
    const window: *anyopaque = @ptrFromInt(entry.window);
    if (event.type == GDK_2BUTTON_PRESS) {
        if (gtk_window_get_resizable(window) != 0) {
            const state = if (gtk_widget_get_window(window)) |gdk_window| gdk_window_get_state(gdk_window) else 0;
            if ((state & GDK_WINDOW_STATE_MAXIMIZED) != 0) {
                gtk_window_unmaximize(window);
            } else {
                gtk_window_maximize(window);
            }
        }
        return 1;
    }
    if (event.type == GDK_BUTTON_PRESS) {
        const root_x = toCIntCoord(event.x_root) orelse return 0;
        const root_y = toCIntCoord(event.y_root) orelse return 0;
        gtk_window_begin_move_drag(window, 1, root_x, root_y, event.time);
        return 1;
    }
    return 0;
}

fn startWindowMoveDrag(window: *anyopaque) !void {
    const display = gdk_display_get_default() orelse return error.NativeCallFailed;
    const seat = gdk_display_get_default_seat(display) orelse return error.NativeCallFailed;
    const pointer = gdk_seat_get_pointer(seat) orelse return error.NativeCallFailed;
    var root_x: c_int = 0;
    var root_y: c_int = 0;
    gdk_device_get_position(pointer, null, &root_x, &root_y);
    gtk_window_begin_move_drag(window, 1, root_x, root_y, 0);
}

fn onWindowConfigure(widget: *anyopaque, _: *anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    const entry = desktop_windows.byWindow(@intFromPtr(widget)) orelse return 0;
    var x: c_int = 0;
    var y: c_int = 0;
    var width: c_int = 0;
    var height: c_int = 0;
    gtk_window_get_position(widget, &x, &y);
    gtk_window_get_size(widget, &width, &height);
    if (width < 0 or height < 0) return 0;
    const change = desktop_windows.observeGeometry(entry.window, .{
        .x = x,
        .y = y,
        .width = @intCast(width),
        .height = @intCast(height),
    }) orelse return 0;
    var detail_buf: [96]u8 = undefined;
    if (change.moved) {
        const detail = std.fmt.bufPrint(&detail_buf, "{{\"x\":{d},\"y\":{d}}}", .{ x, y }) catch return 0;
        deliverWindowEvent(entry, "move", detail);
    }
    if (change.resized) {
        const detail = std.fmt.bufPrint(&detail_buf, "{{\"width\":{d},\"height\":{d}}}", .{ width, height }) catch return 0;
        deliverWindowEvent(entry, "resize", detail);
    }
    return 0;
}

fn onWindowState(widget: *anyopaque, _: *anyopaque, _: ?*anyopaque) callconv(.c) c_int {
    const entry = desktop_windows.byWindow(@intFromPtr(widget)) orelse return 0;
    const gdk_window = gtk_widget_get_window(widget) orelse return 0;
    const state = gdk_window_get_state(gdk_window);
    const change = desktop_windows.observeState(entry.window, (state & 2) != 0, (state & 16) != 0) orelse return 0;
    if (change.minimized) |minimized| deliverWindowEvent(entry, if (minimized) "minimize" else "restore", "");
    if (change.fullscreen) |fullscreen| deliverWindowEvent(entry, if (fullscreen) "enter-fullscreen" else "leave-fullscreen", "");
    return 0;
}

const TrustedOriginSlot = struct {
    webview: usize = 0,
    url: ?[]u8 = null,
    inline_html: bool = false,
};

var trusted_origin_slots: [64]TrustedOriginSlot = @splat(.{});

fn rememberTrustedOrigin(webview: *anyopaque, raw_url: []const u8, inline_html: bool) void {
    const key = @intFromPtr(webview);
    const duped = std.heap.c_allocator.dupe(u8, raw_url) catch return;
    for (&trusted_origin_slots) |*slot| {
        if (slot.webview == key) {
            if (slot.url) |old| std.heap.c_allocator.free(old);
            slot.url = duped;
            slot.inline_html = inline_html;
            return;
        }
    }
    for (&trusted_origin_slots) |*slot| {
        if (slot.webview == 0) {
            slot.* = .{ .webview = key, .url = duped, .inline_html = inline_html };
            return;
        }
    }
    // Fail-closed: never evict slot 0 (main window) or any active window's origin.
    std.heap.c_allocator.free(duped);
    std.log.warn("linux: trusted origin table full (64); refusing to register additional webview origin", .{});
}

fn forgetTrustedOrigin(webview: usize) void {
    for (&trusted_origin_slots) |*slot| {
        if (slot.webview == webview) {
            if (slot.url) |old| std.heap.c_allocator.free(old);
            slot.* = .{};
        }
    }
}

fn trustedOriginFor(webview: *anyopaque) ?struct { url: bridge_origin.URL, inline_html: bool } {
    const key = @intFromPtr(webview);
    for (&trusted_origin_slots) |slot| {
        if (slot.webview == key) {
            const raw = slot.url orelse return null;
            const parsed = bridge_origin.parseURL(raw) orelse return null;
            return .{ .url = parsed, .inline_html = slot.inline_html };
        }
    }
    return null;
}

const compiled_desktop_bridges_mask: desktop_capabilities.Mask = if (@hasDecl(@import("root"), "craft_desktop_bridges_mask"))
    @import("root").craft_desktop_bridges_mask
else
    desktop_capabilities.all_mask;

fn bridgeCompiled(comptime cap: desktop_capabilities.Capability) bool {
    return (compiled_desktop_bridges_mask & desktop_capabilities.bit(cap)) != 0;
}

fn validateJsNavigationUrl(sender_webview: *anyopaque, url: []const u8) !void {
    const candidate = bridge_origin.parseURL(url) orelse return error.UrlSchemeNotAllowed;
    const is_http = (std.ascii.eqlIgnoreCase(candidate.scheme, "https") or
        std.ascii.eqlIgnoreCase(candidate.scheme, "http")) and candidate.host.len > 0;
    if (!is_http) return error.UrlSchemeNotAllowed;
    const trusted = trustedOriginFor(sender_webview) orelse return error.PermissionDenied;
    const allow = if (trusted.inline_html)
        bridge_origin.sameOrigin(trusted.url, candidate)
    else
        bridge_origin.allowsNavigation(trusted.url, candidate, false);
    if (!allow) return error.PermissionDenied;
}

fn onDecidePolicy(webview: *anyopaque, decision: *anyopaque, decision_type: c_int, _: ?*anyopaque) callconv(.c) c_int {
    // WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION = 0, NEW_WINDOW_ACTION = 1
    // (RESPONSE = 2 is a WebKitResponsePolicyDecision, not a navigation decision.)
    if (decision_type != 0 and decision_type != 1) return 0;
    const trusted = trustedOriginFor(webview) orelse {
        webkit_policy_decision_ignore(decision);
        return 1;
    };
    const nav_action = webkit_navigation_policy_decision_get_navigation_action(decision) orelse {
        webkit_policy_decision_ignore(decision);
        return 1;
    };
    const req = webkit_navigation_action_get_request(nav_action) orelse {
        webkit_policy_decision_ignore(decision);
        return 1;
    };
    const uri_z = webkit_uri_request_get_uri(req) orelse {
        webkit_policy_decision_ignore(decision);
        return 1;
    };
    const uri = std.mem.span(uri_z);
    const candidate = bridge_origin.parseURL(uri) orelse {
        webkit_policy_decision_ignore(decision);
        return 1;
    };
    const allow = if (trusted.inline_html)
        (bridge_origin.sameOrigin(trusted.url, candidate) and std.mem.eql(u8, trusted.url.path, candidate.path)) or
            (std.ascii.eqlIgnoreCase(candidate.scheme, "about") and std.mem.eql(u8, candidate.path, "blank"))
    else
        bridge_origin.allowsNavigation(trusted.url, candidate, false);
    if (!allow) {
        webkit_policy_decision_ignore(decision);
        return 1;
    }
    return 0;
}

/// WebKit supplies the WebView via signal user data; a page-supplied window id
/// is only a name to resolve after the native sender has been authenticated.
fn onScriptMessage(_: *anyopaque, result: *anyopaque, user_data: ?*anyopaque) callconv(.c) void {
    const sender = user_data orelse return;
    const entry = desktop_windows.byWebview(@intFromPtr(sender)) orelse return;
    // Fail-closed: enforce trusted origin on Linux matching macOS `bridge_origin.allowsBridge`.
    const trusted = trustedOriginFor(sender) orelse return;
    const current_z = webkit_web_view_get_uri(sender) orelse return;
    const current = bridge_origin.parseURL(std.mem.span(current_z)) orelse return;
    const frame_origin = if (trusted.inline_html and std.ascii.eqlIgnoreCase(current.scheme, "about") and std.mem.eql(u8, current.path, "blank"))
        trusted.url
    else
        current;
    if (!bridge_origin.allowsBridge(trusted.url, frame_origin, current, true, trusted.inline_html)) {
        return;
    }
    const value = webkit_javascript_result_get_js_value(result);
    const json_z = jsc_value_to_json(value, 0) orelse return;
    defer g_free(@ptrCast(json_z));

    var envelope = desktop_bridge_envelope.parse(std.heap.c_allocator, std.mem.span(json_z)) catch return;
    defer envelope.deinit();
    window_context.push(entry.window, entry.webview);
    defer window_context.pop();
    request_context.push(envelope.request_id);
    defer request_context.pop();

    if (!desktop_capabilities.allowsNamespace(envelope.kind)) {
        bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
        return;
    }

    if (std.mem.eql(u8, envelope.kind, "clipboard")) {
        if (comptime bridgeCompiled(.clipboard)) {
            var clipboard = @import("bridge_clipboard.zig").ClipboardBridge.init(std.heap.c_allocator);
            clipboard.handleDesktopText(envelope.action, envelope.data) catch |err| {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
            };
        } else {
            bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
        }
        return;
    }
    if (std.mem.eql(u8, envelope.kind, "notification")) {
        if (comptime bridgeCompiled(.notification)) {
            var notification = @import("bridge_notification.zig").NotificationBridge.init(std.heap.c_allocator);
            defer notification.deinit();
            notification.handleLinuxDesktop(envelope.action, envelope.data orelse "") catch |err| {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
            };
        } else {
            bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
        }
        return;
    }
    if (!std.mem.eql(u8, envelope.kind, "window")) {
        handleDesktopAction(entry, envelope.kind, envelope.action, envelope.data) catch |err| {
            bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
        };
        return;
    }
    handleWindowAction(envelope.action, envelope.data) catch |err| {
        bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
    };
}

/// Namespaces beyond `window`, `clipboard` and `notification`. Anything not
/// named here is not implemented on Linux and says so to the caller.
fn handleDesktopAction(entry: desktop_window_registry.Entry, kind: []const u8, action: []const u8, data: ?[]const u8) !void {
    const eql = std.mem.eql;
    if (eql(u8, kind, "menu")) return linux_desktop.handleMenu(action, data, entry.id);
    if (eql(u8, kind, "dialog")) {
        if (comptime bridgeCompiled(.dialog)) return linux_desktop.queueDialog(action, data, entry.id);
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "nativeUI") and eql(u8, action, "showContextMenu"))
        return linux_desktop.showContextMenu(data, entry.id);
    if (eql(u8, kind, "timers")) {
        bridge_timers.handleMessage(std.heap.c_allocator, action, data orelse "{}");
        return;
    }
    if (eql(u8, kind, "tray")) {
        if (global_tray_bridge == null) {
            global_tray_bridge = bridge_tray.TrayBridge.init(std.heap.c_allocator);
        }
        global_tray_bridge.?.tray_handle = global_tray_handle;
        try global_tray_bridge.?.handleMessageInternal(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "log")) {
        var log_bridge = bridge_log.LogBridge.init(std.heap.c_allocator);
        try log_bridge.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "prefs")) {
        if (global_prefs_bridge == null) {
            global_prefs_bridge = bridge_prefs.PrefsBridge.init(std.heap.c_allocator);
        }
        try global_prefs_bridge.?.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "capabilities")) {
        var caps_bridge = bridge_capabilities.CapabilitiesBridge.init(std.heap.c_allocator);
        try caps_bridge.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "fs")) {
        if (comptime bridgeCompiled(.fs)) {
            if (eql(u8, action, "watch") or eql(u8, action, "unwatch")) {
                return error.PlatformNotSupported;
            }
            if (global_fs_bridge == null) {
                global_fs_bridge = @import("bridge_fs.zig").FSBridge.init(std.heap.c_allocator);
            }
            try global_fs_bridge.?.handleMessageInternal(action, data orelse "");
            return;
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "shell")) {
        if (comptime bridgeCompiled(.shell)) {
            if (global_shell_bridge == null) {
                global_shell_bridge = @import("bridge_shell.zig").ShellBridge.init(std.heap.c_allocator);
            }
            try global_shell_bridge.?.handleMessageInternal(action, data orelse "");
            return;
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "autoLaunch")) {
        if (comptime bridgeCompiled(.auto_launch)) {
            var autolaunch = bridge_autolaunch.AutoLaunchBridge.init(std.heap.c_allocator);
            return autolaunch.handleMessage(action, data orelse "");
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "app")) {
        if (eql(u8, action, "quit")) {
            App.quit();
            return;
        }
        if (eql(u8, action, "relaunch")) {
            try desktop_instance.spawnRelaunch(std.heap.c_allocator);
            App.quit();
            return;
        }
    }
    return error.PlatformNotSupported;
}

const DataStorePaths = struct {
    data_dir: []u8,
    cache_dir: []u8,
    cookies_file: []u8,

    fn deinit(self: *DataStorePaths, allocator: std.mem.Allocator) void {
        allocator.free(self.data_dir);
        allocator.free(self.cache_dir);
        allocator.free(self.cookies_file);
    }
};

fn formatLinuxDataStorePaths(
    allocator: std.mem.Allocator,
    override_dir: ?[]const u8,
    xdg_data_home: ?[]const u8,
    xdg_cache_home: ?[]const u8,
    home_dir: ?[]const u8,
    app_id: []const u8,
    name: []const u8,
) !DataStorePaths {
    const hex = window_registry.formatDataStoreHex(window_registry.dataStoreIdentifier(name));
    const data_dir = if (override_dir) |root|
        try std.fmt.allocPrint(allocator, "{s}/data/{s}/{s}", .{ root, app_id, hex })
    else if (xdg_data_home) |xdg|
        try std.fmt.allocPrint(allocator, "{s}/craft/data-stores/{s}/{s}", .{ xdg, app_id, hex })
    else if (home_dir) |home|
        try std.fmt.allocPrint(allocator, "{s}/.local/share/craft/data-stores/{s}/{s}", .{ home, app_id, hex })
    else
        try std.fmt.allocPrint(allocator, "/tmp/craft/data-stores/{s}/{s}", .{ app_id, hex });
    errdefer allocator.free(data_dir);

    const cache_dir = if (override_dir) |root|
        try std.fmt.allocPrint(allocator, "{s}/cache/{s}/{s}", .{ root, app_id, hex })
    else if (xdg_cache_home) |xdg|
        try std.fmt.allocPrint(allocator, "{s}/craft/data-stores/{s}/{s}", .{ xdg, app_id, hex })
    else if (home_dir) |home|
        try std.fmt.allocPrint(allocator, "{s}/.cache/craft/data-stores/{s}/{s}", .{ home, app_id, hex })
    else
        try std.fmt.allocPrint(allocator, "/tmp/craft/cache/data-stores/{s}/{s}", .{ app_id, hex });
    errdefer allocator.free(cache_dir);

    const cookies_file = try std.fmt.allocPrint(allocator, "{s}/cookies.sqlite", .{data_dir});
    return .{ .data_dir = data_dir, .cache_dir = cache_dir, .cookies_file = cookies_file };
}

fn envSlice(name: [*:0]const u8) ?[]const u8 {
    const raw = g_getenv(name) orelse return null;
    const slice = std.mem.span(raw);
    return if (slice.len == 0) null else slice;
}

fn resolveLinuxDataStorePaths(allocator: std.mem.Allocator, name: []const u8) !DataStorePaths {
    const exe = std.process.executablePathAlloc(io_context.get(), allocator) catch null;
    defer if (exe) |path| allocator.free(path);
    const app_id_z = if (exe) |path| desktop_deep_link.applicationId(allocator, path) catch null else null;
    defer if (app_id_z) |id| allocator.free(id);
    const app_id: []const u8 = if (app_id_z) |id| id else "craft";
    return formatLinuxDataStorePaths(
        allocator,
        envSlice("CRAFT_DATA_STORE_DIR"),
        envSlice("XDG_DATA_HOME"),
        envSlice("XDG_CACHE_HOME"),
        envSlice("HOME"),
        app_id,
        name,
    );
}

fn createWebViewForStore(data_store: ?[]const u8) !*anyopaque {
    const store_name = data_store orelse return webkit_web_view_new();
    if (!window_registry.validDataStoreName(store_name)) return error.InvalidParameter;
    const allocator = std.heap.c_allocator;
    var paths = try resolveLinuxDataStorePaths(allocator, store_name);
    defer paths.deinit(allocator);

    const io = io_context.get();
    const cwd = io_context.cwd();
    cwd.createDirPath(io, paths.data_dir) catch return error.NativeCallFailed;
    cwd.createDirPath(io, paths.cache_dir) catch return error.NativeCallFailed;

    const data_dir_z = try @import("memory.zig").dupeZ(allocator, u8, paths.data_dir);
    defer allocator.free(data_dir_z);
    const cache_dir_z = try @import("memory.zig").dupeZ(allocator, u8, paths.cache_dir);
    defer allocator.free(cache_dir_z);
    const cookies_z = try @import("memory.zig").dupeZ(allocator, u8, paths.cookies_file);
    defer allocator.free(cookies_z);

    const data_manager = webkit_website_data_manager_new(
        "base-data-directory",
        data_dir_z.ptr,
        "base-cache-directory",
        cache_dir_z.ptr,
        @as(?[*:0]const u8, null),
    ) orelse return error.NativeCallFailed;
    defer g_object_unref(data_manager);

    const web_context = webkit_web_context_new_with_website_data_manager(data_manager) orelse return error.NativeCallFailed;
    defer g_object_unref(web_context);

    if (webkit_web_context_get_cookie_manager(web_context)) |cookie_manager| {
        // WEBKIT_COOKIE_PERSISTENT_STORAGE_SQLITE = 1
        webkit_cookie_manager_set_persistent_storage(cookie_manager, cookies_z, 1);
    }
    return webkit_web_view_new_with_context(web_context);
}

fn removeNamedDataStore(data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const json = data orelse return error.MissingData;
    if (window_context.currentWebView() == null) return error.WebViewHandleNotSet;
    const name = (try json_utils.getStringDecoded(allocator, json, "dataStore")) orelse return error.InvalidParameter;
    defer allocator.free(name);
    if (!window_registry.validDataStoreName(name)) return error.InvalidParameter;

    const identifier = window_registry.dataStoreIdentifier(name);
    if (window_registry.usesDataStore(identifier)) return error.Busy;

    var paths = try resolveLinuxDataStorePaths(allocator, name);
    defer paths.deinit(allocator);
    const io = io_context.get();
    const cwd = io_context.cwd();
    cwd.deleteTree(io, paths.data_dir) catch |err| return switch (err) {
        error.AccessDenied => error.Busy,
        else => error.NativeCallFailed,
    };
    cwd.deleteTree(io, paths.cache_dir) catch |err| return switch (err) {
        error.AccessDenied => error.Busy,
        else => error.NativeCallFailed,
    };
    bridge_error.sendResultToJS(allocator, "removeDataStore", "null");
}

fn namedWindowResult(allocator: std.mem.Allocator, name: []const u8) ![]u8 {
    var json: std.ArrayListUnmanaged(u8) = .empty;
    errdefer json.deinit(allocator);
    try json.appendSlice(allocator, "{\"name\":\"");
    try bridge_error.appendJsonEscaped(allocator, &json, name);
    try json.appendSlice(allocator, "\"}");
    return json.toOwnedSlice(allocator);
}

fn openNamedWindow(action: []const u8, data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const json = data orelse return error.MissingData;
    const explicit_name = try json_utils.getStringDecoded(allocator, json, "name");
    defer if (explicit_name) |name| allocator.free(name);
    const fallback_id = if (explicit_name == null)
        try json_utils.getStringDecoded(allocator, json, "id")
    else
        null;
    defer if (fallback_id) |name| allocator.free(name);
    const name = explicit_name orelse fallback_id orelse return error.InvalidParameter;
    if (name.len == 0 or name.len > window_registry.max_name or
        std.mem.eql(u8, name, "main") or std.mem.indexOfScalar(u8, name, 0) != null)
        return error.InvalidParameter;

    const relationship = try @import("window_parent_options.zig").parse(
        allocator,
        json,
        window_context.current() orelse 0,
        window_context.currentWebView() orelse 0,
    );

    const url = try json_utils.getStringDecoded(allocator, json, "url");
    defer if (url) |text| allocator.free(text);
    const html = try json_utils.getStringDecoded(allocator, json, "html");
    defer if (html) |text| allocator.free(text);
    if (url == null and html == null) return error.InvalidParameter;
    const title = try json_utils.getStringDecoded(allocator, json, "title");
    defer if (title) |text| allocator.free(text);
    const data_store = try json_utils.getStringDecoded(allocator, json, "dataStore");
    defer if (data_store) |text| allocator.free(text);
    if (data_store) |store_name| {
        if (!window_registry.validDataStoreName(store_name)) return error.InvalidParameter;
    }
    const requested_store: ?window_registry.DataStore = if (data_store) |store_name| .{
        .identifier = window_registry.dataStoreIdentifier(store_name),
        .untrusted = false,
    } else null;
    const headless = json_utils.getBool(json, "headless") orelse false;
    for ([_]?[]const u8{ url, html, title }) |value| {
        if (value) |text| if (std.mem.indexOfScalar(u8, text, 0) != null)
            return error.InvalidParameter;
    }

    // Allocate the response before creating native state. A failed allocation
    // must not leave a live window behind a rejected creation Promise.
    const result = try namedWindowResult(allocator, name);
    defer allocator.free(result);
    const owner = window_context.currentWebView() orelse return error.WebViewHandleNotSet;
    if (url) |text| try validateJsNavigationUrl(@ptrFromInt(owner), text);
    if (window_registry.byName(name)) |existing| {
        if (desktop_windows.byWindow(existing) == null) return error.WindowHandleNotSet;
        if (!std.meta.eql(window_registry.dataStore(existing), requested_store))
            return error.InvalidParameter;
        if (!window_registry.bindRelationship(existing, relationship)) return error.InvalidParameter;
        if (!window_registry.rememberNamedOwned(existing, name, owner)) return error.InvalidParameter;
        if (!headless) gtk_window_present(@ptrFromInt(existing));
        if (relationship.parent) |parent| updateModalParent(parent);
        bridge_error.sendResultToJS(allocator, action, result);
        return;
    }

    const width = json_utils.getInt(u32, json, "width") orelse 800;
    const height = json_utils.getInt(u32, json, "height") orelse 600;
    const limits = try desktop_window_controls.parseCreateLimits(json);
    if (width == 0 or height == 0 or width > @as(u32, std.math.maxInt(c_int)) or height > @as(u32, std.math.maxInt(c_int)))
        return error.InvalidParameter;
    var created = try Window.create(.{
        .title = title orelse name,
        .width = width,
        .height = height,
        .x = json_utils.getInt(i32, json, "x"),
        .y = json_utils.getInt(i32, json, "y"),
        .resizable = json_utils.getBool(json, "resizable") orelse true,
        .always_on_top = json_utils.getBool(json, "alwaysOnTop") orelse false,
        .frameless = json_utils.getBool(json, "frameless") orelse false,
        .fullscreen = json_utils.getBool(json, "fullscreen") orelse false,
        .dev_tools = json_utils.getBool(json, "devTools") orelse false,
        .data_store = data_store,
        .headless = headless,
    });
    errdefer created.close();
    if (limits.minimum != null or limits.maximum != null)
        try setWindowLimits(desktop_windows.byWindow(@intFromPtr(created.gtk_window)) orelse return error.WindowHandleNotSet, limits);
    if (url) |text| try created.loadURL(text) else if (html) |text| try created.loadHTML(text);
    if (!window_registry.rememberNamedOwned(@intFromPtr(created.gtk_window), name, owner))
        return error.TooManyWindows;
    if (requested_store) |store| {
        if (!window_registry.recordDataStore(@intFromPtr(created.gtk_window), store))
            return error.WindowHandleNotSet;
    }
    if (!window_registry.bindRelationship(@intFromPtr(created.gtk_window), relationship))
        return error.InvalidParameter;
    if (relationship.parent) |parent| {
        gtk_window_set_transient_for(created.gtk_window, @ptrFromInt(parent));
        gtk_window_set_destroy_with_parent(created.gtk_window, 1);
    }
    if (!headless) created.show();
    if (relationship.parent) |parent| updateModalParent(parent);
    bridge_error.sendResultToJS(allocator, action, result);
}

fn targetWindow(data: ?[]const u8) !desktop_window_registry.Entry {
    if (data) |json| {
        const name = try json_utils.getStringDecoded(std.heap.c_allocator, json, "windowId");
        defer if (name) |text| std.heap.c_allocator.free(text);
        if (name) |text| {
            if (!std.mem.eql(u8, text, "main")) {
                const handle = window_registry.byName(text) orelse return error.NotFound;
                return desktop_windows.byWindow(handle) orelse error.NotFound;
            }
        }
    }
    return desktop_windows.byWindow(window_context.current() orelse return error.WindowHandleNotSet) orelse error.WindowHandleNotSet;
}

fn windowGeometry(window: *anyopaque) !desktop_window_registry.Geometry {
    var x: c_int = 0;
    var y: c_int = 0;
    var width: c_int = 0;
    var height: c_int = 0;
    gtk_window_get_position(window, &x, &y);
    gtk_window_get_size(window, &width, &height);
    if (width < 0 or height < 0) return error.NativeCallFailed;
    return .{ .x = x, .y = y, .width = @intCast(width), .height = @intCast(height) };
}

fn applyWindowLimits(window: *anyopaque, limits: desktop_window_controls.Limits) void {
    var geometry: GdkGeometry = .{};
    var mask: c_int = 0;
    if (limits.minimum) |min| {
        geometry.min_width = @intCast(min.width);
        geometry.min_height = @intCast(min.height);
        mask |= 2; // GDK_HINT_MIN_SIZE
    }
    if (limits.maximum) |max| {
        geometry.max_width = @intCast(max.width);
        geometry.max_height = @intCast(max.height);
        mask |= 4; // GDK_HINT_MAX_SIZE
    }
    gtk_window_set_geometry_hints(window, null, if (mask == 0) null else &geometry, mask);
}

fn setWindowLimits(entry: desktop_window_registry.Entry, limits: desktop_window_controls.Limits) !void {
    const window: *anyopaque = @ptrFromInt(entry.window);
    if (!desktop_windows.setLimits(entry.window, limits)) return error.WindowHandleNotSet;
    applyWindowLimits(window, limits);
    const current = try windowGeometry(window);
    const clamped = limits.clamp(.{ .width = current.width, .height = current.height });
    if (clamped.width != current.width or clamped.height != current.height)
        gtk_window_resize(window, @intCast(clamped.width), @intCast(clamped.height));
}

fn centerWindow(window: *anyopaque) !void {
    const gdk_window = gtk_widget_get_window(window) orelse return error.NativeCallFailed;
    const display = gdk_display_get_default() orelse return error.NativeCallFailed;
    const monitor = gdk_display_get_monitor_at_window(display, gdk_window) orelse return error.NativeCallFailed;
    var workarea: GdkRectangle = undefined;
    gdk_monitor_get_workarea(monitor, &workarea);
    const bounds = try windowGeometry(window);
    if (workarea.width <= 0 or workarea.height <= 0) return error.NativeCallFailed;
    const position = try desktop_window_controls.centerIn(
        .{ .x = workarea.x, .y = workarea.y, .width = @intCast(workarea.width), .height = @intCast(workarea.height) },
        .{ .width = bounds.width, .height = bounds.height },
    );
    gtk_window_move(window, position.x, position.y);
}

fn sendWindowRead(action: []const u8, data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const entry = try targetWindow(data);
    const window: *anyopaque = @ptrFromInt(entry.window);
    const json = if (std.mem.eql(u8, action, "getTitle")) blk: {
        const title = gtk_window_get_title(window);
        break :blk try desktop_window_reads.string(allocator, if (title) |text| std.mem.span(text) else "");
    } else if (std.mem.eql(u8, action, "getFocused")) blk: {
        var focused: usize = 0;
        for (desktop_windows.entries) |slot| {
            if (slot) |candidate| {
                if (gtk_window_is_active(@ptrFromInt(candidate.window)) != 0) {
                    focused = candidate.window;
                    break;
                }
            }
        }
        const name = desktop_window_reads.focusedName(&desktop_windows, entry.window, focused, window_registry.nameOf(focused));
        break :blk try desktop_window_reads.string(allocator, name);
    } else if (std.mem.eql(u8, action, "getState")) blk: {
        const flags = if (gtk_widget_get_window(window)) |gdk_window| gdk_window_get_state(gdk_window) else 0;
        break :blk try desktop_window_reads.state(allocator, .{
            .is_visible = gtk_widget_get_visible(window) != 0,
            .is_minimized = (flags & 2) != 0,
            .is_maximized = (flags & 4) != 0,
            .is_fullscreen = (flags & 16) != 0,
            .is_focused = gtk_window_is_active(window) != 0,
            .is_always_on_top = entry.always_on_top,
            .bounds = try windowGeometry(window),
        });
    } else try desktop_window_reads.geometry(allocator, action, try windowGeometry(window));
    defer allocator.free(json);
    bridge_error.sendResultToJS(allocator, action, json);
}

fn handleWindowAction(action: []const u8, data: ?[]const u8) !void {
    if (std.mem.eql(u8, action, "open") or std.mem.eql(u8, action, "create"))
        return openNamedWindow(action, data);
    if (std.mem.eql(u8, action, "removeDataStore"))
        return removeNamedDataStore(data);
    if (std.mem.eql(u8, action, "setDragRegions")) {
        const json = data orelse return error.MissingData;
        const webview = window_context.currentWebView() orelse return error.WindowHandleNotSet;
        drag_regions.setFromJson(std.heap.c_allocator, webview, json) catch |err| return switch (err) {
            error.InvalidJSON => error.InvalidJSON,
            error.InvalidParameter => error.InvalidParameter,
            else => error.NativeCallFailed,
        };
        return;
    }
    if (std.mem.eql(u8, action, "getTitle") or std.mem.eql(u8, action, "getSize") or
        std.mem.eql(u8, action, "getPosition") or std.mem.eql(u8, action, "getBounds") or
        std.mem.eql(u8, action, "getFocused") or std.mem.eql(u8, action, "getState"))
        return sendWindowRead(action, data);

    const entry = try targetWindow(data);
    const window: *anyopaque = @ptrFromInt(entry.window);
    const webview: *anyopaque = @ptrFromInt(entry.webview);
    if (std.mem.eql(u8, action, "show") or std.mem.eql(u8, action, "focus")) {
        gtk_window_present(window);
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "hide")) {
        gtk_widget_hide(window);
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "toggle")) {
        if (gtk_widget_get_visible(window) != 0) gtk_widget_hide(window) else gtk_window_present(window);
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "close")) {
        gtk_window_close(window);
    } else if (std.mem.eql(u8, action, "destroy")) {
        gtk_widget_destroy(window);
    } else if (std.mem.eql(u8, action, "minimize")) {
        gtk_window_iconify(window);
    } else if (std.mem.eql(u8, action, "maximize")) {
        gtk_window_maximize(window);
    } else if (std.mem.eql(u8, action, "unmaximize") or std.mem.eql(u8, action, "restore")) {
        gtk_window_unmaximize(window);
    } else if (std.mem.eql(u8, action, "reload")) {
        webkit_web_view_reload(webview);
    } else if (std.mem.eql(u8, action, "setTitle")) {
        const json = data orelse return error.MissingData;
        const title = (try json_utils.getStringDecoded(std.heap.c_allocator, json, "title")) orelse return error.InvalidParameter;
        defer std.heap.c_allocator.free(title);
        if (std.mem.indexOfScalar(u8, title, 0) != null) return error.InvalidParameter;
        const title_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, title);
        defer std.heap.c_allocator.free(title_z);
        gtk_window_set_title(window, title_z);
    } else if (std.mem.eql(u8, action, "setSize")) {
        const size = entry.limits.clamp(try desktop_window_controls.parseSize(data));
        gtk_window_resize(window, @intCast(size.width), @intCast(size.height));
    } else if (std.mem.eql(u8, action, "setPosition")) {
        const json = data orelse return error.MissingData;
        const x = json_utils.getInt(i32, json, "x") orelse return error.InvalidParameter;
        const y = json_utils.getInt(i32, json, "y") orelse return error.InvalidParameter;
        gtk_window_move(window, x, y);
    } else if (std.mem.eql(u8, action, "moveBy")) {
        const current = try windowGeometry(window);
        const next = try desktop_window_controls.moveBy(data, .{ .x = current.x, .y = current.y });
        gtk_window_move(window, next.x, next.y);
    } else if (std.mem.eql(u8, action, "setBounds")) {
        const update = try desktop_window_controls.parseBounds(data);
        const current = try windowGeometry(window);
        if (update.width != null or update.height != null) {
            const size = entry.limits.clamp(.{ .width = update.width orelse current.width, .height = update.height orelse current.height });
            gtk_window_resize(window, @intCast(size.width), @intCast(size.height));
        }
        if (update.x != null or update.y != null)
            gtk_window_move(window, update.x orelse current.x, update.y orelse current.y);
    } else if (std.mem.eql(u8, action, "center")) {
        try centerWindow(window);
    } else if (std.mem.eql(u8, action, "startDrag")) {
        const point = try drag_regions.parseStartDragPoint(std.heap.c_allocator, data);
        if (!drag_regions.allowsStartDrag(entry.webview, point)) return;
        try startWindowMoveDrag(window);
    } else if (std.mem.eql(u8, action, "setResizable")) {
        gtk_window_set_resizable(window, if (try desktop_window_controls.parseBool(data, "resizable")) 1 else 0);
    } else if (std.mem.eql(u8, action, "isResizable")) {
        bridge_error.sendResultToJS(std.heap.c_allocator, action, if (gtk_window_get_resizable(window) != 0) "true" else "false");
    } else if (std.mem.eql(u8, action, "setAlwaysOnTop")) {
        const enabled = try desktop_window_controls.parseBool(data, "alwaysOnTop");
        gtk_window_set_keep_above(window, if (enabled) 1 else 0);
        if (!desktop_windows.setAlwaysOnTop(entry.window, enabled)) return error.WindowHandleNotSet;
    } else if (std.mem.eql(u8, action, "flashFrame")) {
        const flash = if (data) |json| json_utils.getBool(json, "flash") orelse true else true;
        gtk_window_set_urgency_hint(window, if (flash) 1 else 0);
    } else if (std.mem.eql(u8, action, "isAlwaysOnTop")) {
        bridge_error.sendResultToJS(std.heap.c_allocator, action, if (entry.always_on_top) "true" else "false");
    } else if (std.mem.eql(u8, action, "setFullscreen") or std.mem.eql(u8, action, "toggleFullscreen")) {
        const fullscreen = if (std.mem.eql(u8, action, "toggleFullscreen")) !entry.fullscreen else try desktop_window_controls.parseBool(data, "fullscreen");
        if (fullscreen) gtk_window_fullscreen(window) else gtk_window_unfullscreen(window);
    } else if (std.mem.eql(u8, action, "setMinimumSize") or std.mem.eql(u8, action, "setMinSize") or
        std.mem.eql(u8, action, "setMaximumSize") or std.mem.eql(u8, action, "setMaxSize"))
    {
        const size = try desktop_window_controls.parseSize(data);
        const minimum = std.mem.eql(u8, action, "setMinimumSize") or std.mem.eql(u8, action, "setMinSize");
        const limits = if (minimum) try entry.limits.withMinimum(size) else try entry.limits.withMaximum(size);
        try setWindowLimits(entry, limits);
    } else if (std.mem.eql(u8, action, "executeJavaScript")) {
        const json = data orelse return error.MissingData;
        const decoded = (try json_utils.getStringDecoded(std.heap.c_allocator, json, "code")) orelse return error.InvalidParameter;
        defer std.heap.c_allocator.free(decoded);
        if (std.mem.indexOfScalar(u8, decoded, 0) != null) return error.InvalidParameter;
        const sender_webview = window_context.currentWebView() orelse return error.WindowHandleNotSet;
        const sender = desktop_windows.byWebview(sender_webview) orelse return error.WindowHandleNotSet;
        const ticket = try pending_evaluations.begin(sender.id, entry.id, request_context.current());
        errdefer _ = pending_evaluations.take(ticket);
        const callback = try std.heap.c_allocator.create(EvaluationCallback);
        errdefer std.heap.c_allocator.destroy(callback);
        callback.* = .{ .ticket = ticket };
        const code_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, decoded);
        defer std.heap.c_allocator.free(code_z);
        webkit_web_view_run_javascript(webview, code_z, null, onEvaluationFinished, callback);
    } else if (std.mem.eql(u8, action, "loadURL") or std.mem.eql(u8, action, "loadHTML")) {
        const json = data orelse return error.MissingData;
        const is_url = std.mem.eql(u8, action, "loadURL");
        const key: []const u8 = if (is_url) "url" else "html";
        const value = (try json_utils.getStringDecoded(std.heap.c_allocator, json, key)) orelse return error.InvalidParameter;
        defer std.heap.c_allocator.free(value);
        if (std.mem.indexOfScalar(u8, value, 0) != null) return error.InvalidParameter;
        if (is_url) {
            const sender_wv = window_context.currentWebView() orelse return error.WindowHandleNotSet;
            try validateJsNavigationUrl(@ptrFromInt(sender_wv), value);
        }
        const value_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, value);
        defer std.heap.c_allocator.free(value_z);
        if (is_url) webkit_web_view_load_uri(webview, value_z) else webkit_web_view_load_html(webview, value_z, "http://localhost/");
    } else {
        return error.PlatformNotSupported;
    }
}

test "Linux portable controls require an authenticated live sender" {
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("setBounds", "{}"));
}

test "Linux installed-app deep-link forwarding is in the build" {
    const forward = &forwardDeepLinkIfRunning;
    try std.testing.expect(@intFromPtr(forward) != 0);
}

test "Linux drag-region actions require a live sender and match GTK3 GdkEventButton ABI" {
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("setDragRegions", "{\"drag\":[[0,0,400,40]],\"noDrag\":[]}"));
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("startDrag", null));

    const fake_window: usize = 0x1010;
    const fake_webview: usize = 0x2020;
    defer drag_regions.forget(fake_webview);
    window_context.push(fake_window, fake_webview);
    defer window_context.pop();

    try handleWindowAction("setDragRegions", "{\"drag\":[[0,0,640,48]],\"noDrag\":[[560,8,64,32]]}");
    try std.testing.expect(drag_regions.hits(fake_webview, 40, 20));
    try std.testing.expect(!drag_regions.hits(fake_webview, 580, 20));
    try std.testing.expectError(error.InvalidParameter, handleWindowAction("setDragRegions", "{\"drag\":[[0,0,-4,48]]}"));
    try std.testing.expectError(error.InvalidJSON, handleWindowAction("setDragRegions", "{bad"));

    if (@sizeOf(usize) == 8) {
        try std.testing.expectEqual(@as(usize, 80), @sizeOf(GdkEventButton));
        try std.testing.expectEqual(@as(usize, 20), @offsetOf(GdkEventButton, "time"));
        try std.testing.expectEqual(@as(usize, 24), @offsetOf(GdkEventButton, "x"));
        try std.testing.expectEqual(@as(usize, 52), @offsetOf(GdkEventButton, "button"));
        try std.testing.expectEqual(@as(usize, 64), @offsetOf(GdkEventButton, "x_root"));
    }
    try std.testing.expectEqual(@as(?c_int, 42), toCIntCoord(41.6));
    try std.testing.expectEqual(@as(?c_int, null), toCIntCoord(std.math.nan(f64)));
}

test "Linux named data stores resolve isolated per-name paths and enforce live-window busy checks" {
    const alloc = std.testing.allocator;
    var a = try formatLinuxDataStorePaths(alloc, null, "/xdg/data", "/xdg/cache", "/home/u", "dev.craft.app", "x-session");
    defer a.deinit(alloc);
    var b = try formatLinuxDataStorePaths(alloc, null, "/xdg/data", "/xdg/cache", "/home/u", "dev.craft.app", "other");
    defer b.deinit(alloc);
    try std.testing.expect(!std.mem.eql(u8, a.data_dir, b.data_dir));
    try std.testing.expect(!std.mem.eql(u8, a.cache_dir, b.cache_dir));
    try std.testing.expect(std.mem.startsWith(u8, a.data_dir, "/xdg/data/craft/data-stores/dev.craft.app/"));
    try std.testing.expect(std.mem.endsWith(u8, a.cookies_file, "/cookies.sqlite"));

    try std.testing.expectError(error.WebViewHandleNotSet, handleWindowAction("removeDataStore", "{\"dataStore\":\"x-session\"}"));

    const fake_window: usize = 0x5151;
    const fake_webview: usize = 0x5252;
    window_context.push(fake_window, fake_webview);
    defer window_context.pop();
    try std.testing.expectError(error.InvalidParameter, handleWindowAction("removeDataStore", "{\"dataStore\":\"../escape\"}"));
    try std.testing.expectError(error.InvalidParameter, openNamedWindow("open", "{\"name\":\"x\",\"html\":\"<p>hi</p>\",\"dataStore\":\"../escape\"}"));

    window_registry.resetForTesting();
    defer window_registry.resetForTesting();
    try std.testing.expect(window_registry.rememberNamed(fake_window, "x"));
    try std.testing.expect(window_registry.recordDataStore(fake_window, .{
        .identifier = window_registry.dataStoreIdentifier("x-session"),
        .untrusted = false,
    }));
    try std.testing.expectError(error.Busy, handleWindowAction("removeDataStore", "{\"dataStore\":\"x-session\"}"));
}

test "Linux tray lifecycle policy and headless/data_store style wiring (#588, #589)" {
    setQuitOnLastWindowClosed(false);
    defer setQuitOnLastWindowClosed(true);
    try std.testing.expect(!quit_on_last_window_closed);
    try std.testing.expect(lifecycle_policy.shouldHideInsteadOfDestroy(quit_on_last_window_closed, false, false));
    try std.testing.expect(!lifecycle_policy.shouldHideInsteadOfDestroy(quit_on_last_window_closed, true, false));
    const style: WindowStyle = .{ .headless = true, .data_store = "x-session" };
    try std.testing.expect(style.headless);
    try std.testing.expectEqualStrings("x-session", style.data_store.?);
    _ = &initForTray;
    _ = &onWindowDeleteEvent;
    _ = &App.quit;
    _ = &bridge_timers.handleMessage;
    _ = &bridge_timers.forgetWebView;
    _ = &bridge_autolaunch.AutoLaunchBridge.handleMessage;
    _ = &setGlobalTrayHandle;
    _ = &dispatchTrayAction;

    // Tray dispatch without a live tray handle reports TrayHandleNotSet for
    // handle-requiring actions, while startup pollActions succeeds quietly.
    setGlobalTrayHandle(null);
    const dummy_entry: desktop_window_registry.Entry = .{ .id = 1, .window = 0x1, .webview = 0x2 };
    try std.testing.expectError(error.TrayHandleNotSet, handleDesktopAction(dummy_entry, "tray", "setTitle", "Postline"));
    try handleDesktopAction(dummy_entry, "tray", "pollActions", "");

    // Custom tray menu actions queue safely when no webview is live yet.
    dispatchTrayAction("pause-queue");
    try std.testing.expectEqualStrings("pause-queue", tray_menu.getPendingAction().?);

    // Log, fs, and shell desktop routing honor guards and avoid no-op fs.watch (#396, #397).
    try handleDesktopAction(dummy_entry, "log", "log", "{\"level\":\"info\",\"message\":\"linux probe\"}");
    try std.testing.expectError(error.UnknownAction, handleDesktopAction(dummy_entry, "log", "badAction", "{}"));
    try std.testing.expectError(error.PlatformNotSupported, handleDesktopAction(dummy_entry, "fs", "watch", "{\"id\":\"w1\",\"path\":\"/tmp\"}"));
    try std.testing.expectError(error.MissingData, handleDesktopAction(dummy_entry, "fs", "readFile", ""));
    try std.testing.expectError(error.UrlSchemeNotAllowed, handleDesktopAction(dummy_entry, "shell", "openUrl", "{\"url\":\"javascript:alert(1)\"}"));
    try std.testing.expectError(error.UnsafeCommand, handleDesktopAction(dummy_entry, "shell", "exec", "{\"command\":\"ls; rm -rf /\"}"));
    _ = &bridge_prefs.PrefsBridge.handleMessage;
    _ = &bridge_capabilities.CapabilitiesBridge.handleMessage;
    teardownOptionalBridges();
}

// Application state
var app_instance: ?*anyopaque = null;

fn onApplicationOpen(_: *anyopaque, files: [*]*anyopaque, count: c_int, _: [*:0]const u8, _: ?*anyopaque) callconv(.c) void {
    if (count <= 0) return;
    const entry = desktop_windows.latest() orelse return;
    for (files[0..@intCast(count)]) |file| {
        const uri_z = g_file_get_uri(file) orelse continue;
        defer g_free(@ptrCast(uri_z));
        const script = desktop_deep_link.deliveryScript(std.heap.c_allocator, std.mem.span(uri_z)) catch continue;
        defer std.heap.c_allocator.free(script);
        const script_z = @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script) catch continue;
        defer std.heap.c_allocator.free(script_z);
        webkit_web_view_run_javascript(@ptrFromInt(entry.webview), script_z, null, null, null);
    }
    gtk_window_present(@ptrFromInt(entry.window));
}

/// A second launch of a `--single-instance` app arrives here, in the process
/// that is already running: show its window and tell its page what the other
/// launch was asked to do.
fn onLaunchForwarded(_: *anyopaque, parameter: ?*anyopaque, _: ?*anyopaque) callconv(.c) void {
    const variant = parameter orelse return;
    const parsed = desktop_instance.decode(std.heap.c_allocator, std.mem.span(g_variant_get_string(variant, null))) catch return;
    defer parsed.deinit();
    const entry = desktop_windows.latest() orelse return;
    gtk_window_present(@ptrFromInt(entry.window));
    const allocator = std.heap.c_allocator;
    if (parsed.value.url) |url| {
        if (desktop_deep_link.deliveryScript(allocator, url)) |script| {
            defer allocator.free(script);
            runScript(entry.webview, script);
        } else |_| {}
    }
    const script = desktop_instance.secondInstanceScript(allocator, parsed.value) catch return;
    defer allocator.free(script);
    runScript(entry.webview, script);
}

fn runScript(webview: usize, script: []const u8) void {
    const script_z = @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script) catch return;
    defer std.heap.c_allocator.free(script_z);
    webkit_web_view_run_javascript(@ptrFromInt(webview), script_z, null, null, null);
}

const launch_action = "craft-launch";

fn registerApplication() !?*anyopaque {
    if (app_instance != null) return null;
    gtk_init(null, null);
    const exe = try std.process.executablePathAlloc(io_context.get(), std.heap.c_allocator);
    defer std.heap.c_allocator.free(exe);
    const app_id = try desktop_deep_link.applicationId(std.heap.c_allocator, exe);
    defer std.heap.c_allocator.free(app_id);
    const app = gtk_application_new(app_id, 4) orelse return error.ApplicationCreationFailed; // G_APPLICATION_HANDLES_OPEN
    errdefer g_object_unref(app);
    if (g_signal_connect_data(app, "activate", @ptrCast(&onApplicationActivated), null, null, 0) == 0 or
        g_signal_connect_data(app, "open", @ptrCast(&onApplicationOpen), null, null, 0) == 0)
        return error.SignalConnectionFailed;
    // Exported with the application, so a later launch can reach it by name.
    const action = g_simple_action_new(launch_action, "s"); // G_VARIANT_TYPE_STRING
    defer g_object_unref(action);
    if (g_signal_connect_data(action, "activate", @ptrCast(&onLaunchForwarded), null, null, 0) == 0)
        return error.SignalConnectionFailed;
    g_action_map_add_action(app, action);
    if (g_application_register(app, null, null) == 0) return error.ApplicationRegistrationFailed;
    if (g_application_get_is_remote(app) != 0) return app;
    app_instance = app;
    syncApplicationHold();
    return null;
}

var quit_on_last_window_closed: bool = true;
var app_quitting: bool = false;
var app_held: bool = false;
var global_tray_handle: ?*anyopaque = null;
var global_tray_bridge: ?bridge_tray.TrayBridge = null;
var global_prefs_bridge: ?bridge_prefs.PrefsBridge = null;
var global_fs_bridge: if (bridgeCompiled(.fs)) ?@import("bridge_fs.zig").FSBridge else void =
    if (bridgeCompiled(.fs)) null else {};
var global_shell_bridge: if (bridgeCompiled(.shell)) ?@import("bridge_shell.zig").ShellBridge else void =
    if (bridgeCompiled(.shell)) null else {};

fn teardownOptionalBridges() void {
    if (global_prefs_bridge) |*prefs_bridge| {
        prefs_bridge.deinit();
        global_prefs_bridge = null;
    }
    if (comptime bridgeCompiled(.fs)) {
        if (global_fs_bridge) |*fs_bridge| {
            fs_bridge.deinit();
            global_fs_bridge = null;
        }
    }
    if (comptime bridgeCompiled(.shell)) {
        if (global_shell_bridge) |*shell_bridge| {
            shell_bridge.deinit();
            global_shell_bridge = null;
        }
    }
}

pub fn setGlobalTrayHandle(handle: ?*anyopaque) void {
    global_tray_handle = handle;
    if (handle) |h| {
        linux_tray.setActionCallback(&dispatchTrayAction);
        if (global_tray_bridge) |*bridge| bridge.setTrayHandle(h);
    } else {
        linux_tray.setActionCallback(null);
        if (global_tray_bridge) |*bridge| bridge.tray_handle = null;
    }
}

fn primaryWindowEntry() ?desktop_window_registry.Entry {
    for (desktop_windows.entries) |slot| {
        const entry = slot orelse continue;
        if (window_registry.nameOf(entry.window) == null) return entry;
    }
    return desktop_windows.latest();
}

fn deliverTrayActionToJS(action: []const u8) void {
    var buf: [256]u8 = undefined;
    if (tray_menu.deliverActionScript(&buf, action)) |js| {
        evalJS(js) catch {
            tray_menu.enqueuePendingAction(action);
        };
        return;
    }
    tray_menu.enqueuePendingAction(action);
}

fn dispatchTrayAction(action: []const u8) void {
    if (std.mem.eql(u8, action, "quit")) {
        App.quit();
        return;
    }
    if (std.mem.eql(u8, action, "show")) {
        if (primaryWindowEntry()) |entry| gtk_window_present(@ptrFromInt(entry.window));
        return;
    }
    if (std.mem.eql(u8, action, "hide")) {
        if (primaryWindowEntry()) |entry| gtk_widget_hide(@ptrFromInt(entry.window));
        return;
    }
    if (std.mem.eql(u8, action, "toggle")) {
        if (primaryWindowEntry()) |entry| {
            const win: *anyopaque = @ptrFromInt(entry.window);
            if (gtk_widget_get_visible(win) != 0) gtk_widget_hide(win) else gtk_window_present(win);
        }
        return;
    }
    if (std.mem.eql(u8, action, "preferences") or std.mem.eql(u8, action, "about")) {
        if (primaryWindowEntry()) |entry| gtk_window_present(@ptrFromInt(entry.window));
        deliverTrayActionToJS(action);
        return;
    }
    deliverTrayActionToJS(action);
}

pub fn setQuitOnLastWindowClosed(value: bool) void {
    quit_on_last_window_closed = value;
    syncApplicationHold();
}

pub fn initForTray() void {
    if (app_instance != null) {
        syncApplicationHold();
        return;
    }
    if (registerApplication() catch null) |remote| {
        g_object_unref(remote);
    }
}

fn syncApplicationHold() void {
    const app = app_instance orelse return;
    const want_hold = !quit_on_last_window_closed and !app_quitting;
    if (want_hold and !app_held) {
        g_application_hold(app);
        app_held = true;
    } else if (!want_hold and app_held) {
        g_application_release(app);
        app_held = false;
    }
}

fn releaseApplicationHold() void {
    if (app_held) {
        if (app_instance) |app| g_application_release(app);
        app_held = false;
    }
}

pub fn forwardDeepLinkIfRunning(url: []const u8) !bool {
    const remote = try registerApplication() orelse return false;
    defer g_object_unref(remote);
    const url_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, url);
    defer std.heap.c_allocator.free(url_z);
    const file = g_file_new_for_uri(url_z) orelse return error.InvalidDeepLink;
    defer g_object_unref(file);
    var files = [_]*anyopaque{file};
    g_application_open(remote, &files, 1, "");
    // GApplication queues remote Open calls on D-Bus. This forwarding process
    // does not run g_application_run(), whose shutdown normally flushes them.
    // Flush before unref/exit so a warm link cannot die in the sender's queue.
    const connection = g_application_get_dbus_connection(remote) orelse return error.ApplicationBusUnavailable;
    if (g_dbus_connection_flush_sync(connection, null, null) == 0) return error.DeepLinkDispatchFailed;
    return true;
}

/// Hand this launch to the instance that is already running, if there is one.
///
/// With `--single-instance` the running page receives the launch's arguments
/// and deep link as `craft.app.onSecondInstance`. Without it, the running
/// window is only brought forward: the same executable showing the same page
/// is already open, and GApplication will not register it twice.
pub fn forwardLaunchIfRunning(args: []const []const u8, url: ?[]const u8) !bool {
    const remote = try registerApplication() orelse return false;
    defer g_object_unref(remote);
    if (desktop_instance.isSingleInstance()) {
        const allocator = std.heap.c_allocator;
        const payload = try desktop_instance.encode(allocator, args, url);
        defer allocator.free(payload);
        const payload_z = try @import("memory.zig").dupeZ(allocator, u8, payload);
        defer allocator.free(payload_z);
        g_action_group_activate_action(remote, launch_action, g_variant_new_string(payload_z));
    } else {
        g_application_activate(remote);
    }
    const connection = g_application_get_dbus_connection(remote) orelse return error.ApplicationBusUnavailable;
    if (g_dbus_connection_flush_sync(connection, null, null) == 0) return error.DeepLinkDispatchFailed;
    return true;
}

fn onApplicationActivated(_: *anyopaque, _: ?*anyopaque) callconv(.c) void {
    // Prefer an already-visible window so activating the app never reveals a
    // headless automation window (#589) unexpectedly.
    var i = desktop_windows.entries.len;
    while (i > 0) {
        i -= 1;
        const entry = desktop_windows.entries[i] orelse continue;
        if (gtk_widget_get_visible(@ptrFromInt(entry.window)) != 0) {
            gtk_window_present(@ptrFromInt(entry.window));
            return;
        }
    }
    if (desktop_windows.latest()) |entry| {
        if (window_registry.nameOf(entry.window) == null)
            gtk_window_present(@ptrFromInt(entry.window));
    }
}

pub const WindowStyle = struct {
    frameless: bool = false,
    transparent: bool = false,
    always_on_top: bool = false,
    resizable: bool = true,
    closable: bool = true,
    miniaturizable: bool = true,
    fullscreen: bool = false,
    x: ?i32 = null,
    y: ?i32 = null,
    dark_mode: ?bool = null,
    enable_hot_reload: bool = false,
    dev_tools: bool = (builtin.mode == .debug),
    headless: bool = false,
    data_store: ?[]const u8 = null,
    // Permission policy fields
    allow_camera: bool = false,
    allow_microphone: bool = false,
    allow_geolocation: bool = false,
    allow_notifications: bool = true,
    allow_clipboard: bool = true,
};

pub const Window = struct {
    id: u32,
    gtk_window: *anyopaque,
    webview: *anyopaque,
    title: []const u8,
    width: u32,
    height: u32,
    x: i32,
    y: i32,

    pub fn create(options: @import("api.zig").WindowOptions) !Window {
        // Initialize GTK if not already done
        if (app_instance == null) {
            // GtkApplicationWindow must not be added before startup. This
            // claims an app-specific session bus name before the first window.
            if (try registerApplication()) |remote| {
                g_object_unref(remote);
                return error.ApplicationAlreadyRunning;
            }
        }

        const window = gtk_application_window_new(app_instance.?);
        errdefer gtk_window_close(window);

        // Create WebView (with an isolated persistent WebKitWebsiteDataManager
        // when `options.data_store` is requested, #589).
        const webview = try createWebViewForStore(options.data_store);
        const manager = webkit_web_view_get_user_content_manager(webview);
        // Connect before registration: WebKit can emit a page message as soon
        // as the injected document-start API becomes available.
        if (g_signal_connect_data(manager, "script-message-received::craft", @ptrCast(&onScriptMessage), webview, null, 0) == 0 or
            webkit_user_content_manager_register_script_message_handler(manager, "craft") == 0)
            return error.SignalConnectionFailed;

        // Configure WebView settings
        const settings = webkit_web_view_get_settings(webview);
        webkit_settings_set_enable_developer_extras(settings, if (options.dev_tools) 1 else 0);
        webkit_settings_set_enable_webgl(settings, 1);
        webkit_settings_set_javascript_can_access_clipboard(settings, if (options.allow_clipboard) 1 else 0);

        // Enable camera and microphone access (getUserMedia)
        webkit_settings_set_enable_media_stream(settings, 1);
        webkit_settings_set_enable_mediasource(settings, 1);
        webkit_settings_set_enable_media_capabilities(settings, 1);

        // Configure permission policy from window options
        setPermissionPolicy(.{
            .allow_camera = options.allow_camera,
            .allow_microphone = options.allow_microphone,
            .allow_geolocation = options.allow_geolocation,
            .allow_notifications = options.allow_notifications,
            .allow_clipboard = options.allow_clipboard,
        });

        // Connect permission-request and navigation policy signals
        _ = g_signal_connect_data(
            webview,
            "permission-request",
            @ptrCast(&onPermissionRequest),
            null,
            null,
            0,
        );
        _ = g_signal_connect_data(
            webview,
            "decide-policy",
            @ptrCast(&onDecidePolicy),
            null,
            null,
            0,
        );
        if (comptime builtin.mode == .debug) {
            std.debug.print("[Permission] Linux WebView configured (camera={}, mic={}, geo={}, notify={}, clip={})\n", .{
                options.allow_camera,
                options.allow_microphone,
                options.allow_geolocation,
                options.allow_notifications,
                options.allow_clipboard,
            });
        }

        // Set window properties
        const title_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, options.title);
        defer std.heap.c_allocator.free(title_z);
        gtk_window_set_title(window, title_z);

        gtk_window_set_default_size(window, @intCast(options.width), @intCast(options.height));

        // Apply window style
        if (!options.frameless) {
            gtk_window_set_decorated(window, 1);
        } else {
            gtk_window_set_decorated(window, 0);
        }

        gtk_window_set_resizable(window, if (options.resizable) 1 else 0);
        gtk_window_set_keep_above(window, if (options.always_on_top) 1 else 0);

        if (options.fullscreen) {
            gtk_window_fullscreen(window);
        }

        // Position window if specified
        const x: i32 = options.x orelse 100;
        const y: i32 = options.y orelse 100;
        if (options.x != null and options.y != null) {
            gtk_window_move(window, @intCast(x), @intCast(y));
        }

        // The web view sits in a vertical box so an application menu bar can
        // be placed above it later (`linux_desktop.zig`).
        const box = gtk_box_new(1, 0); // GTK_ORIENTATION_VERTICAL
        gtk_box_pack_start(box, webview, 1, 1, 0);
        gtk_container_add(window, box);
        gtk_widget_show(box);
        gtk_widget_show(webview);
        if (!options.headless) gtk_widget_grab_focus(webview);
        linux_desktop.lookup = &desktopTarget;
        linux_desktop.attachFileDrop(webview);

        if (g_signal_connect_data(window, "focus-in-event", @ptrCast(&onWindowFocusIn), null, null, 0) == 0 or
            g_signal_connect_data(window, "focus-out-event", @ptrCast(&onWindowFocusOut), null, null, 0) == 0 or
            g_signal_connect_data(window, "configure-event", @ptrCast(&onWindowConfigure), null, null, 0) == 0 or
            g_signal_connect_data(window, "window-state-event", @ptrCast(&onWindowState), null, null, 0) == 0)
            return error.SignalConnectionFailed;

        // Register window in the multi-window registry
        const window_id = registerWindow(window, webview) orelse {
            return error.TooManyWindows;
        };
        if (!desktop_windows.setAlwaysOnTop(@intFromPtr(window), options.always_on_top))
            return error.WindowHandleNotSet;
        // GTK may not deliver the first configure notification until after
        // the document starts. Seed the requested geometry now, or a page's
        // first setSize becomes the registry's silent baseline instead of a
        // resize event delivered to the child and its creator.
        _ = desktop_windows.observeGeometry(@intFromPtr(window), .{
            .x = x,
            .y = y,
            .width = options.width,
            .height = options.height,
        });
        if (g_signal_connect_data(window, "delete-event", @ptrCast(&onWindowDeleteEvent), null, null, 0) == 0 or
            g_signal_connect_data(window, "destroy", @ptrCast(&onWindowDestroyed), null, null, 0) == 0 or
            g_signal_connect_data(webview, "load-changed", @ptrCast(&onWindowNavigation), null, null, 0) == 0 or
            g_signal_connect_data(webview, "button-press-event", @ptrCast(&onWebViewButtonPress), null, null, 0) == 0)
        {
            _ = desktop_windows.forgetWindow(@intFromPtr(window));
            return error.SignalConnectionFailed;
        }

        var created = Window{
            .id = window_id,
            .gtk_window = window,
            .webview = webview,
            .title = options.title,
            .width = options.width,
            .height = options.height,
            .x = x,
            .y = y,
        };
        linux_desktop.attachWindow(window, window_id);
        // Register the page API before any load. The user-content manager
        // reapplies this document-start script after navigation too.
        try created.injectScriptZ(@embedFile("craft_bridge_js"));
        try created.injectScriptZ(@embedFile("craft_desktop_js"));
        if (try @import("desktop_deep_link.zig").initialScript(std.heap.c_allocator)) |script| {
            defer std.heap.c_allocator.free(script);
            try created.injectScript(script);
        }
        return created;
    }

    pub fn show(self: *Window) void {
        gtk_widget_show(self.gtk_window);
        gtk_window_present(self.gtk_window);
    }

    pub fn hide(self: *Window) void {
        gtk_widget_hide(self.gtk_window);
    }

    pub fn close(self: *Window) void {
        // The destroy signal unregisters only after GTK actually closes it.
        const live = desktop_windows.byId(self.id) orelse return;
        if (live.window != @intFromPtr(self.gtk_window)) return;
        gtk_window_close(self.gtk_window);
    }

    pub fn setSize(self: *Window, width: u32, height: u32) void {
        if (width == 0 or height == 0 or width > @as(u32, std.math.maxInt(c_int)) or height > @as(u32, std.math.maxInt(c_int))) return;
        gtk_window_resize(self.gtk_window, @intCast(width), @intCast(height));
    }

    pub fn setPosition(self: *Window, x: i32, y: i32) void {
        gtk_window_move(self.gtk_window, x, y);
    }

    pub fn setTitle(self: *Window, title: []const u8) void {
        const title_z = @import("memory.zig").dupeZ(std.heap.c_allocator, u8, title) catch return;
        defer std.heap.c_allocator.free(title_z);
        gtk_window_set_title(self.gtk_window, title_z);
    }

    pub fn loadURL(self: *Window, url: []const u8) !void {
        const url_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, url);
        defer std.heap.c_allocator.free(url_z);
        rememberTrustedOrigin(self.webview, url, false);
        webkit_web_view_load_uri(self.webview, url_z);
    }

    pub fn loadHTML(self: *Window, html: []const u8) !void {
        const html_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, html);
        defer std.heap.c_allocator.free(html_z);
        rememberTrustedOrigin(self.webview, "http://localhost/", true);
        webkit_web_view_load_html(self.webview, html_z, "http://localhost/");
    }

    pub fn maximize(self: *Window) void {
        gtk_window_maximize(self.gtk_window);
    }

    pub fn minimize(self: *Window) void {
        gtk_window_iconify(self.gtk_window);
    }

    pub fn setFullscreen(self: *Window, fullscreen: bool) void {
        if (fullscreen) {
            gtk_window_fullscreen(self.gtk_window);
        } else {
            gtk_window_unfullscreen(self.gtk_window);
        }
    }

    pub fn executeJavaScript(self: *Window, script: []const u8) !void {
        const script_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script);
        defer std.heap.c_allocator.free(script_z);
        webkit_web_view_run_javascript(self.webview, script_z, null, null, null);
    }

    pub fn injectScriptZ(self: *Window, script_z: [:0]const u8) !void {
        if (std.mem.indexOfScalar(u8, script_z, 0) != null) return error.InvalidScript;
        const content_manager = webkit_web_view_get_user_content_manager(self.webview);
        // WEBKIT_USER_CONTENT_INJECT_TOP_FRAME = 1 (matches macOS forMainFrameOnly)
        // WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START = 0
        const user_script = webkit_user_script_new(script_z.ptr, 1, 0, null, null);
        defer webkit_user_script_unref(user_script);
        webkit_user_content_manager_add_script(content_manager, user_script);
    }

    pub fn injectScript(self: *Window, script: []const u8) !void {
        if (std.mem.indexOfScalar(u8, script, 0) != null) return error.InvalidScript;
        const script_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script);
        defer std.heap.c_allocator.free(script_z);
        try self.injectScriptZ(script_z);
    }

    pub fn clearInjectedScripts(self: *Window) void {
        const content_manager = webkit_web_view_get_user_content_manager(self.webview);
        webkit_user_content_manager_remove_all_scripts(content_manager);
    }

    pub fn enableGPUAcceleration(self: *Window, enable: bool) void {
        const settings = webkit_web_view_get_settings(self.webview);
        // WEBKIT_HARDWARE_ACCELERATION_POLICY_ALWAYS = 2
        // WEBKIT_HARDWARE_ACCELERATION_POLICY_NEVER = 1
        webkit_settings_set_hardware_acceleration_policy(settings, if (enable) 2 else 1);
    }
};

pub const App = struct {
    pub fn run() !void {
        app_quitting = false;
        if (app_instance == null) {
            if (try registerApplication()) |remote| {
                g_object_unref(remote);
                return;
            }
        }
        syncApplicationHold();
        defer releaseApplicationHold();
        if (app_instance) |app| {
            _ = g_application_run(app, 0, null);
        }
    }

    pub fn quit() void {
        app_quitting = true;
        teardownOptionalBridges();
        releaseApplicationHold();
        if (app_instance) |app| g_application_quit(app);
    }
};

/// Evaluate JavaScript in the page that sent the current bridge message.
/// Native callers without a sender continue to use the latest live window.
pub fn evalJS(script: []const u8) !void {
    var handles: [desktop_window_registry.capacity]usize = undefined;
    const live = desktop_windows.liveWebviews(&handles);
    const latest = desktop_windows.latest();
    const target = window_reply_target.select(live, window_context.currentWebView(), if (latest) |entry| entry.webview else null) orelse
        return error.NoWebView;
    const script_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, script);
    defer std.heap.c_allocator.free(script_z);
    webkit_web_view_run_javascript(@ptrFromInt(target), script_z, null, null, null);
}

// Legacy API compatibility
pub fn createWindow(title: []const u8, width: u32, height: u32, html: []const u8) !*anyopaque {
    var window = try Window.create(.{
        .title = title,
        .width = width,
        .height = height,
    });
    try window.loadHTML(html);
    window.show();
    return window.gtk_window;
}

pub fn createWindowWithURL(title: []const u8, width: u32, height: u32, url: []const u8, style: WindowStyle) !*anyopaque {
    return createStyledWindow(title, width, height, url, style, true);
}

pub fn createWindowWithHTML(title: []const u8, width: u32, height: u32, html: []const u8, style: WindowStyle) !*anyopaque {
    return createStyledWindow(title, width, height, html, style, false);
}

fn createStyledWindow(title: []const u8, width: u32, height: u32, content: []const u8, style: WindowStyle, comptime is_url: bool) !*anyopaque {
    var window = try Window.create(.{
        .title = title,
        .width = width,
        .height = height,
        .x = style.x,
        .y = style.y,
        .resizable = style.resizable,
        .always_on_top = style.always_on_top,
        .frameless = style.frameless,
        .transparent = style.transparent,
        .fullscreen = style.fullscreen,
        .dark_mode = style.dark_mode,
        .dev_tools = style.dev_tools,
        .headless = style.headless,
        .data_store = style.data_store,
        .allow_camera = style.allow_camera,
        .allow_microphone = style.allow_microphone,
        .allow_geolocation = style.allow_geolocation,
        .allow_notifications = style.allow_notifications,
        .allow_clipboard = style.allow_clipboard,
    });
    errdefer window.close();
    if (is_url) try window.loadURL(content) else try window.loadHTML(content);
    if (!style.headless) window.show();
    return window.gtk_window;
}

pub fn runApp() void {
    App.run() catch |err| {
        std.debug.print("Error running GTK app: {}\n", .{err});
    };
}

// Notifications using libnotify
pub extern "c" fn notify_init(app_name: [*:0]const u8) c_int;
pub extern "c" fn notify_notification_new(summary: [*c]const u8, body: [*c]const u8, icon: [*c]const u8) *anyopaque;
pub extern "c" fn notify_notification_show(notification: *anyopaque, err: ?*anyopaque) c_int;

pub fn showNotification(title: []const u8, message: []const u8) !void {
    const title_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, title);
    defer std.heap.c_allocator.free(title_z);
    const message_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, message);
    defer std.heap.c_allocator.free(message_z);

    _ = notify_init("Craft");
    const notification = notify_notification_new(title_z, message_z, "");
    _ = notify_notification_show(notification, null);
}

// GTK3 clipboard APIs work on both X11 and Wayland. GTK4's
// gdk_display_get_clipboard/gdk_clipboard_set_text are not linked here.
pub extern "c" fn gdk_display_get_default() ?*anyopaque;
pub extern "c" fn gdk_atom_intern_static_string(atom_name: [*:0]const u8) ?*anyopaque;
pub extern "c" fn gtk_clipboard_get_for_display(display: *anyopaque, selection: ?*anyopaque) ?*anyopaque;
pub extern "c" fn gtk_clipboard_set_text(clipboard: *anyopaque, text: [*:0]const u8, len: c_int) void;
pub extern "c" fn gtk_clipboard_wait_for_text(clipboard: *anyopaque) ?[*:0]u8;

pub fn systemClipboard() ?*anyopaque {
    const display = gdk_display_get_default() orelse return null;
    const selection = gdk_atom_intern_static_string("CLIPBOARD") orelse return null;
    return gtk_clipboard_get_for_display(display, selection);
}

pub fn setClipboard(text: []const u8) !void {
    const text_z = try @import("memory.zig").dupeZ(std.heap.c_allocator, u8, text);
    defer std.heap.c_allocator.free(text_z);

    const clipboard = systemClipboard() orelse return error.NoClipboard;
    gtk_clipboard_set_text(clipboard, text_z, -1);
}

pub extern "c" fn g_free(mem: ?*anyopaque) void;

// Standalone clipboard helper: tries xclip first, then xsel as fallback.
pub fn getClipboard(allocator: std.mem.Allocator) ![]u8 {
    // Try using xclip first (most common on Linux)
    {
        const argv = [_][]const u8{
            "xclip",
            "-selection",
            "clipboard",
            "-o",
        };
        var child = std.process.Child.init(&argv, allocator);
        child.stdout_behavior = .Pipe;
        child.stderr_behavior = .Ignore;

        child.spawn() catch |err| {
            std.debug.print("[Clipboard] xclip spawn failed: {}\n", .{err});
            // Continue to xsel fallback
        };

        if (child.stdout) |stdout| {
            const result = stdout.reader().readAllAlloc(allocator, 1024 * 1024) catch {
                _ = child.wait() catch |err| {
                    std.log.debug("xclip wait failed during clipboard read: {}", .{err});
                };
                return try allocator.dupe(u8, "");
            };
            _ = child.wait() catch |err| {
                std.log.debug("xclip wait failed after clipboard read: {}", .{err});
            };
            if (result.len > 0) {
                std.debug.print("[Clipboard] Read via xclip\n", .{});
                return result;
            }
            allocator.free(result);
        }
    }

    // Fallback to xsel
    {
        const argv = [_][]const u8{
            "xsel",
            "--clipboard",
            "--output",
        };
        var child = std.process.Child.init(&argv, allocator);
        child.stdout_behavior = .Pipe;
        child.stderr_behavior = .Ignore;

        child.spawn() catch |err| {
            std.debug.print("[Clipboard] xsel spawn failed: {}\n", .{err});
            return try allocator.dupe(u8, "");
        };

        if (child.stdout) |stdout| {
            const result = stdout.reader().readAllAlloc(allocator, 1024 * 1024) catch {
                _ = child.wait() catch |err| {
                    std.log.debug("xsel wait failed during clipboard read: {}", .{err});
                };
                return try allocator.dupe(u8, "");
            };
            _ = child.wait() catch |err| {
                std.log.debug("xsel wait failed after clipboard read: {}", .{err});
            };
            if (result.len > 0) {
                std.debug.print("[Clipboard] Read via xsel\n", .{});
                return result;
            }
            allocator.free(result);
        }
    }

    // If neither worked, return empty
    return try allocator.dupe(u8, "");
}
