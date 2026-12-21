//! Native deadlines for hidden desktop pages (macOS, Linux, Windows).
//! All state belongs to the main loop. Timers own their reply routes rather
//! than occupying the shared async pool (#588).
const std = @import("std");
const builtin = @import("builtin");
const errors = @import("bridge_error.zig");
const request = @import("request_context.zig");
const page = @import("window_context.zig");

/// The dispatcher and capability manifest share these action names.
pub const A = struct {
    pub const sleep = "sleep";
    pub const cancel = "cancel";
    pub const cancel_all = "cancelAll";
};

pub const capability_actions = [_]@import("capabilities.zig").ActionDecl{
    .{ .name = A.sleep, .reply = .result },
    .{ .name = A.cancel, .reply = .result },
    .{ .name = A.cancel_all, .reply = .result },
};

const max_timer_id: u64 = 9007199254740991;
const max_delay_ms: u32 = 86_400_000;
const capacity = 256;

const win_timer_tag_mask: usize = 0xF000_0000;
const win_timer_tag: usize = 0x5000_0000;

const Handle = switch (builtin.os.tag) {
    .macos => struct {
        timer: @import("objc_runtime.zig").objc.id,
        activity: @import("objc_runtime.zig").objc.id,
    },
    .linux => struct {
        source_id: c_uint,
    },
    .windows => struct {
        timer_id: usize,
    },
    else => void,
};

const Entry = struct {
    handle: Handle,
    window: usize,
    webview: usize,
    request_id: u64,
    client_id: u64,
};

const Params = struct {
    timerId: u64,
    delayMs: u32 = 0,
};

var entries: [capacity]?Entry = @splat(null);
var generations: [capacity]u32 = @splat(0);
var macos_target: if (builtin.os.tag == .macos) @import("objc_runtime.zig").objc.id else void =
    if (builtin.os.tag == .macos) null else {};

const glib = if (builtin.os.tag == .linux) struct {
    extern "c" fn g_timeout_add(
        interval: c_uint,
        function: *const fn (?*anyopaque) callconv(.c) c_int,
        data: ?*anyopaque,
    ) c_uint;
    extern "c" fn g_source_remove(tag: c_uint) c_int;
} else struct {};

const win32 = if (builtin.os.tag == .windows) struct {
    extern "user32" fn SetTimer(
        hWnd: ?*anyopaque,
        nIDEvent: usize,
        uElapse: u32,
        lpTimerFunc: ?*const anyopaque,
    ) callconv(.c) usize;
    extern "user32" fn KillTimer(hWnd: ?*anyopaque, uIDEvent: usize) callconv(.c) c_int;
} else struct {};

fn parseParams(allocator: std.mem.Allocator, data: []const u8) !Params {
    const parsed = std.json.parseFromSlice(Params, allocator, data, .{}) catch return error.InvalidJSON;
    defer parsed.deinit();
    const params = parsed.value;
    if (params.timerId == 0 or params.timerId > max_timer_id or params.delayMs > max_delay_ms)
        return error.InvalidParameter;
    return params;
}

fn nextGeneration(index: usize) u32 {
    var gen = generations[index] +% 1;
    // Keep non-zero low generation bits for both Linux (24-bit) and Windows (20-bit) timer IDs.
    if ((gen & 0x000F_FFFF) == 0) gen +%= 1;
    generations[index] = gen;
    return gen;
}

const DecodedKey = struct {
    index: usize,
    gen: u32,
};

fn encodeLinuxKey(index: usize, generation: u32) usize {
    const gen24: usize = @intCast(generation & 0x00FF_FFFF);
    return (gen24 << 8) | (index & 0xFF);
}

fn decodeLinuxKey(key: usize) ?DecodedKey {
    const gen: u32 = @intCast((key >> 8) & 0x00FF_FFFF);
    if (gen == 0) return null;
    return .{ .index = key & 0xFF, .gen = gen };
}

fn encodeWindowsTimerId(index: usize, generation: u32) usize {
    const gen20: usize = @intCast(generation & 0x000F_FFFF);
    return win_timer_tag | (gen20 << 8) | (index & 0xFF);
}

fn decodeWindowsTimerId(timer_id: usize) ?DecodedKey {
    if ((timer_id & win_timer_tag_mask) != win_timer_tag) return null;
    if (timer_id > 0x5FFF_FFFF) return null;
    const gen: u32 = @intCast((timer_id >> 8) & 0x000F_FFFF);
    if (gen == 0) return null;
    return .{ .index = timer_id & 0xFF, .gen = gen };
}

pub fn handleMessage(allocator: std.mem.Allocator, action: []const u8, data: []const u8) void {
    dispatch(allocator, action, data) catch |err| {
        const code: errors.BridgeError = switch (@as(anyerror, err)) {
            error.InvalidJSON => error.InvalidJSON,
            error.InvalidParameter => error.InvalidParameter,
            error.Busy => error.Busy,
            error.PlatformNotSupported => error.PlatformNotSupported,
            else => error.NativeCallFailed,
        };
        errors.sendErrorToJS(allocator, action, code);
    };
}

fn dispatch(allocator: std.mem.Allocator, action: []const u8, data: []const u8) !void {
    if (comptime builtin.os.tag != .macos and builtin.os.tag != .linux and builtin.os.tag != .windows)
        return error.PlatformNotSupported;

    const owner = page.currentWebView() orelse return error.InvalidParameter;
    if (std.mem.eql(u8, action, A.cancel_all)) {
        forgetWebView(owner);
        errors.sendResultToJS(allocator, action, "{\"ok\":true}");
        return;
    }

    const params = try parseParams(allocator, data);

    if (std.mem.eql(u8, action, A.cancel)) {
        var cancelled = false;
        for (entries, 0..) |entry, index| {
            if (entry) |value| {
                if (value.webview == owner and value.client_id == params.timerId) {
                    finish(index, false, true);
                    cancelled = true;
                    break;
                }
            }
        }
        errors.sendResultToJS(allocator, action, if (cancelled) "{\"cancelled\":true}" else "{\"cancelled\":false}");
        return;
    }

    if (!std.mem.eql(u8, action, A.sleep)) return error.InvalidParameter;
    const request_id = request.current() orelse return error.InvalidParameter;
    var available: ?usize = null;
    for (entries, 0..) |entry, index| {
        if (entry) |value| {
            if (value.webview == owner and value.client_id == params.timerId) return error.InvalidParameter;
        } else if (available == null) available = index;
    }
    const index = available orelse return error.Busy;
    const window_handle = page.current() orelse 0;

    if (comptime builtin.os.tag == .macos) {
        const objc = @import("objc_runtime.zig").objc;
        const activity = @import("background_activity.zig");
        const macos = @import("macos.zig");
        if (macos_target == null) {
            var cls = objc.objc_getClass("CraftBackgroundTimer");
            if (cls == null) {
                cls = objc.objc_allocateClassPair(macos.getClass("NSObject"), "CraftBackgroundTimer", 0);
                if (cls == null) return error.NativeCallFailed;
                _ = objc.class_addMethod(cls, macos.sel("onTimer:"), @ptrCast(@constCast(&onMacOSTimer)), "v@:@");
                objc.objc_registerClassPair(cls);
            }
            macos_target = macos.msgSend0(macos.msgSend0(cls, "alloc"), "init");
            if (macos_target == null) return error.NativeCallFailed;
        }
        const gen = nextGeneration(index);
        const key = (@as(u64, gen) << 8) | index;
        const info = macos.msgSend1(macos.getClass("NSNumber"), "numberWithUnsignedLongLong:", key);
        const Create = *const fn (objc.id, objc.SEL, f64, objc.id, objc.SEL, objc.id, bool) callconv(.c) objc.id;
        const create: Create = @ptrCast(&objc.objc_msgSend);
        const timer = create(
            macos.getClass("NSTimer"),
            macos.sel("timerWithTimeInterval:target:selector:userInfo:repeats:"),
            @max(0.000001, @as(f64, @floatFromInt(params.delayMs)) / 1000.0),
            macos_target,
            macos.sel("onTimer:"),
            info,
            false,
        );
        if (timer == null) return error.NativeCallFailed;
        _ = macos.msgSend0(timer, "retain");
        _ = macos.msgSend0(@as(objc.id, @ptrFromInt(owner)), "retain");
        entries[index] = .{
            .handle = .{
                .timer = timer,
                .activity = activity.begin("Complete a background deadline requested by the application"),
            },
            .window = window_handle,
            .webview = owner,
            .request_id = request_id,
            .client_id = params.timerId,
        };
        const run_loop = macos.msgSend0(macos.getClass("NSRunLoop"), "mainRunLoop");
        _ = macos.msgSend2(run_loop, "addTimer:forMode:", timer, macos.createNSString("kCFRunLoopCommonModes"));
    } else if (comptime builtin.os.tag == .linux) {
        const gen = nextGeneration(index);
        const key = encodeLinuxKey(index, gen);
        const source_id = glib.g_timeout_add(params.delayMs, &onLinuxTimer, @ptrFromInt(key));
        if (source_id == 0) return error.NativeCallFailed;
        entries[index] = .{
            .handle = .{ .source_id = source_id },
            .window = window_handle,
            .webview = owner,
            .request_id = request_id,
            .client_id = params.timerId,
        };
    } else if (comptime builtin.os.tag == .windows) {
        if (window_handle == 0) return error.InvalidParameter;
        const gen = nextGeneration(index);
        const timer_id = encodeWindowsTimerId(index, gen);
        if (win32.SetTimer(@ptrFromInt(window_handle), timer_id, params.delayMs, null) == 0)
            return error.NativeCallFailed;
        entries[index] = .{
            .handle = .{ .timer_id = timer_id },
            .window = window_handle,
            .webview = owner,
            .request_id = request_id,
            .client_id = params.timerId,
        };
    }
}

fn onMacOSTimer(
    _: if (builtin.os.tag == .macos) @import("objc_runtime.zig").objc.id else ?*anyopaque,
    _: if (builtin.os.tag == .macos) @import("objc_runtime.zig").objc.SEL else ?*anyopaque,
    timer: if (builtin.os.tag == .macos) @import("objc_runtime.zig").objc.id else ?*anyopaque,
) callconv(.c) void {
    if (comptime builtin.os.tag != .macos) return;
    const objc = @import("objc_runtime.zig").objc;
    const macos = @import("macos.zig");
    const info = macos.msgSend0(timer, "userInfo");
    const Read = *const fn (objc.id, objc.SEL) callconv(.c) u64;
    const read: Read = @ptrCast(&objc.objc_msgSend);
    const key = read(info, macos.sel("unsignedLongLongValue"));
    const index: usize = @intCast(key & 255);
    if (entries[index] == null or generations[index] != key >> 8) return;
    finish(index, true, true);
}

fn onLinuxTimer(data: ?*anyopaque) callconv(.c) c_int {
    if (comptime builtin.os.tag != .linux) return 0;
    const raw = @intFromPtr(data orelse return 0);
    const decoded = decodeLinuxKey(raw) orelse return 0;
    if (entries[decoded.index] == null or (generations[decoded.index] & 0x00FF_FFFF) != decoded.gen)
        return 0;
    // Returning 0 (G_SOURCE_REMOVE) detaches the source; clear source_id so
    // `finish` does not double-remove it.
    entries[decoded.index].?.handle.source_id = 0;
    finish(decoded.index, true, true);
    return 0;
}

/// Dispatch a `WM_TIMER` message received by a Win32 window. Returns true when
/// the timer belonged to `bridge_timers` and was consumed.
pub fn handleWindowsTimer(hwnd: usize, timer_id: usize) bool {
    if (comptime builtin.os.tag != .windows) return false;
    const decoded = decodeWindowsTimerId(timer_id) orelse return false;
    const entry = entries[decoded.index] orelse return false;
    if (entry.window != hwnd or entry.handle.timer_id != timer_id or
        (generations[decoded.index] & 0x000F_FFFF) != decoded.gen)
        return false;
    finish(decoded.index, true, true);
    return true;
}

fn finish(index: usize, fired: bool, deliver: bool) void {
    const entry = entries[index] orelse return;
    entries[index] = null;

    if (comptime builtin.os.tag == .macos) {
        const objc = @import("objc_runtime.zig").objc;
        const activity = @import("background_activity.zig");
        const macos = @import("macos.zig");
        defer _ = macos.msgSend0(entry.handle.timer, "release");
        defer _ = macos.msgSend0(@as(objc.id, @ptrFromInt(entry.webview)), "release");
        defer activity.end(entry.handle.activity);
        _ = macos.msgSend0(entry.handle.timer, "invalidate");
        if (deliver) deliverResult(entry, fired);
    } else if (comptime builtin.os.tag == .linux) {
        if (entry.handle.source_id != 0) _ = glib.g_source_remove(entry.handle.source_id);
        if (deliver) deliverResult(entry, fired);
    } else if (comptime builtin.os.tag == .windows) {
        if (entry.window != 0 and entry.handle.timer_id != 0)
            _ = win32.KillTimer(@ptrFromInt(entry.window), entry.handle.timer_id);
        if (deliver) deliverResult(entry, fired);
    }
}

fn deliverResult(entry: Entry, fired: bool) void {
    request.push(entry.request_id);
    defer request.pop();
    page.push(entry.window, entry.webview);
    defer page.pop();
    errors.sendResultToJS(std.heap.c_allocator, A.sleep, if (fired) "{\"fired\":true}" else "{\"fired\":false}");
}

/// Navigation/destruction discards callbacks belonging to the previous page.
pub fn forgetWebView(webview: usize) void {
    if (comptime builtin.os.tag != .macos and builtin.os.tag != .linux and builtin.os.tag != .windows) return;
    for (entries, 0..) |entry, index| {
        if (entry) |value| if (value.webview == webview) finish(index, false, false);
    }
}

test "parseParams validates timer bounds across platforms" {
    const alloc = std.testing.allocator;
    const valid = try parseParams(alloc, "{\"timerId\":42,\"delayMs\":60000}");
    try std.testing.expectEqual(@as(u64, 42), valid.timerId);
    try std.testing.expectEqual(@as(u32, 60000), valid.delayMs);

    const zero_delay = try parseParams(alloc, "{\"timerId\":1}");
    try std.testing.expectEqual(@as(u32, 0), zero_delay.delayMs);

    try std.testing.expectError(error.InvalidJSON, parseParams(alloc, "{bad"));
    try std.testing.expectError(error.InvalidParameter, parseParams(alloc, "{\"timerId\":0,\"delayMs\":10}"));
    try std.testing.expectError(error.InvalidParameter, parseParams(alloc, "{\"timerId\":9007199254740992,\"delayMs\":10}"));
    try std.testing.expectError(error.InvalidParameter, parseParams(alloc, "{\"timerId\":1,\"delayMs\":86400001}"));
}

test "Linux and Windows timer keys round-trip slot and non-zero generation" {
    const linux_key = encodeLinuxKey(17, 0x123456);
    try std.testing.expect(linux_key != 0);
    const decoded_linux = decodeLinuxKey(linux_key).?;
    try std.testing.expectEqual(@as(usize, 17), decoded_linux.index);
    try std.testing.expectEqual(@as(u32, 0x123456), decoded_linux.gen);
    try std.testing.expect(decodeLinuxKey(0) == null);

    const win_id = encodeWindowsTimerId(205, 0x54321);
    try std.testing.expect((win_id & win_timer_tag_mask) == win_timer_tag);
    const decoded_win = decodeWindowsTimerId(win_id).?;
    try std.testing.expectEqual(@as(usize, 205), decoded_win.index);
    try std.testing.expectEqual(@as(u32, 0x54321), decoded_win.gen);
    // Unrelated low Win32 timer IDs must never match.
    try std.testing.expect(decodeWindowsTimerId(1) == null);
    try std.testing.expect(decodeWindowsTimerId(win_timer_tag) == null);
}
