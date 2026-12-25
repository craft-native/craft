//! `t: "keystrokeTap"` - opt-in macOS direct-download global keystroke tap bridge.
//!
//! Exposes three request/response actions (`start`, `stop`, `status`) and
//! dispatches `craft:keystroke` DOM `CustomEvent` payloads silently to the
//! active WebView without ever logging keystroke contents.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const tap = @import("macos_keystroke_tap.zig");

const BridgeError = bridge_error.BridgeError;

/// Every action `KeystrokeTapBridge.dispatch` handles.
pub const A = struct {
    pub const start = "start";
    pub const stop = "stop";
    pub const status = "status";
};

/// Capability table for `keystrokeTap` on macOS (`KeystrokeTapBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.start, .reply = .result },
    .{ .name = A.stop, .reply = .result },
    .{ .name = A.status, .reply = .result },
};

const stop_reply = "{\"ok\":true,\"active\":false}";

pub const KeystrokeTapBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *Self) void {
        self.stopTap();
    }

    pub fn stopTap(_: *Self) void {
        tap.stop();
    }

    /// Dispatcher entry point. Sends any bridge error back to JS under the
    /// active request id so awaited promises always settle cleanly.
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) void {
        self.dispatch(action, data) catch |err| {
            bridge_error.sendErrorToJS(self.allocator, action, bridge_error.fromHandlerError(err));
        };
    }

    /// Action dispatch returning errors for direct unit testing.
    pub fn dispatch(self: *Self, action: []const u8, data: []const u8) !void {
        _ = data;
        if (std.mem.eql(u8, action, A.start)) {
            return self.start();
        } else if (std.mem.eql(u8, action, A.stop)) {
            return self.stop();
        } else if (std.mem.eql(u8, action, A.status)) {
            return self.status();
        }
        return BridgeError.UnknownAction;
    }

    fn start(self: *Self) !void {
        const result = tap.start(deliverKeystroke);
        if (result.ok and result.active) {
            _ = capabilities.registerEmitter(.keystroke);
        }
        const json = try tap.formatStartResultJson(self.allocator, result);
        defer self.allocator.free(json);
        bridge_error.sendResultToJS(self.allocator, A.start, json);
    }

    fn stop(self: *Self) !void {
        tap.stop();
        bridge_error.sendResultToJS(self.allocator, A.stop, stop_reply);
    }

    fn status(self: *Self) !void {
        const st = tap.status();
        const json = try tap.formatStatusJson(self.allocator, st);
        defer self.allocator.free(json);
        bridge_error.sendResultToJS(self.allocator, A.status, json);
    }
};

/// Emit a `craft:keystroke` DOM `CustomEvent` into the active WebView without
/// logging any keystroke data, even in debug builds.
fn deliverKeystroke(event: tap.KeystrokeEvent) void {
    const allocator = std.heap.c_allocator;
    const detail_json = tap.formatKeystrokeEventJson(allocator, event) catch return;
    defer allocator.free(detail_json);

    const js = tap.formatDispatchScript(allocator, detail_json) catch return;
    defer allocator.free(js);

    if (comptime builtin.os.tag == .macos) {
        @import("macos.zig").tryEvalJSSilent(js) catch {};
    }
}

// =============================================================================
// Unit Tests
// =============================================================================

const testing = std.testing;

test "capability_actions declares exactly start, stop, and status with result replies" {
    try testing.expectEqual(@as(usize, 3), capability_actions.len);
    try testing.expectEqualStrings(A.start, capability_actions[0].name);
    try testing.expectEqualStrings(A.stop, capability_actions[1].name);
    try testing.expectEqualStrings(A.status, capability_actions[2].name);
    for (capability_actions) |decl| {
        try testing.expectEqual(capabilities.Reply.result, decl.reply);
        try testing.expectEqual(capabilities.ActionStatus.live, decl.status);
    }
}

test "unknown actions are rejected with UnknownAction" {
    var bridge = KeystrokeTapBridge.init(testing.allocator);
    defer bridge.deinit();
    try testing.expectError(BridgeError.UnknownAction, bridge.dispatch("invalid", "{}"));
    try testing.expectError(BridgeError.UnknownAction, bridge.dispatch("onKeystroke", "{}"));
}

test "status and stop dispatch cleanly and return valid JSON payloads" {
    const Capture = struct {
        var last_is_error: bool = true;
        var last_buf: [512]u8 = undefined;
        var last_len: usize = 0;

        fn cb(_: ?*anyopaque, is_err: bool, ptr: [*]const u8, len: usize) callconv(.c) void {
            last_is_error = is_err;
            const n = @min(len, last_buf.len);
            @memcpy(last_buf[0..n], ptr[0..n]);
            last_len = n;
        }
    };

    var bridge = KeystrokeTapBridge.init(testing.allocator);
    defer bridge.deinit();
    defer bridge_error.native_reply = null;

    bridge_error.native_reply = .{ .context = null, .callback = Capture.cb };
    try bridge.dispatch(A.status, "");
    try testing.expect(!Capture.last_is_error);
    const status_parsed = try std.json.parseFromSlice(
        std.json.Value,
        testing.allocator,
        Capture.last_buf[0..Capture.last_len],
        .{},
    );
    defer status_parsed.deinit();
    try testing.expectEqual(false, status_parsed.value.object.get("active").?.bool);
    try testing.expect(status_parsed.value.object.get("available") != null);
    try testing.expect(status_parsed.value.object.get("sandboxed") != null);
    try testing.expect(status_parsed.value.object.get("accessibilityGranted") != null);
    try testing.expect(status_parsed.value.object.get("inputMonitoringGranted") != null);
    try testing.expect(status_parsed.value.object.get("secureInput") != null);

    bridge_error.native_reply = .{ .context = null, .callback = Capture.cb };
    try bridge.dispatch(A.stop, "");
    try testing.expect(!Capture.last_is_error);
    try testing.expectEqualStrings(stop_reply, Capture.last_buf[0..Capture.last_len]);
}
