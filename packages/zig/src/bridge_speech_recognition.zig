const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");

const BridgeError = bridge_error.BridgeError;

/// Every action `SpeechRecognitionBridge.handleMessage` dispatches on.
pub const A = struct {
    pub const is_available = "isAvailable";
    pub const start = "start";
    pub const stop = "stop";
};

/// Capability table for `speechRecognition` on macOS (`SpeechRecognitionBridge`).
/// `start` returns `started: false` while SFSpeechRecognizer wiring is pending,
/// so report it unavailable rather than overclaiming live dictation.
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.is_available, .reply = .result },
    .{
        .name = A.start,
        .reply = .result,
        .status = .unavailable,
        .reason = "SFSpeechRecognizer wiring pending",
    },
    .{ .name = A.stop, .reply = .result },
};

/// Speech-to-text via `SFSpeechRecognizer`.
///
/// The full flow needs `AVAudioEngine` to capture mic input,
/// `SFSpeechAudioBufferRecognitionRequest` to feed the audio into
/// the recognizer, and a delegate that emits partial + final
/// transcripts. The pieces aren't trivial; what's here is the
/// stable JS surface so apps can write against it now.
///
/// Apps that want speech today can hook the Web Speech API
/// (`webkitSpeechRecognition` in Safari / Chrome) — same shape, just
/// browser-only.
pub const SpeechRecognitionBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(a: std.mem.Allocator) Self {
        return .{ .allocator = a };
    }

    pub fn deinit(_: *Self) void {}

    pub fn handleMessage(self: *Self, action: []const u8, _: []const u8) !void {
        if (std.mem.eql(u8, action, A.is_available)) {
            bridge_error.sendResultToJS(self.allocator, "isAvailable", "{\"value\":false}");
        } else if (std.mem.eql(u8, action, A.start)) {
            bridge_error.sendResultToJS(self.allocator, "start", "{\"started\":false,\"reason\":\"SFSpeechRecognizer wiring pending\"}");
        } else if (std.mem.eql(u8, action, A.stop)) {
            bridge_error.sendResultToJS(self.allocator, "stop", "{\"ok\":true}");
        } else return BridgeError.UnknownAction;
    }
};
