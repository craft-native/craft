const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");

const BridgeError = bridge_error.BridgeError;

/// Every action `VisionBridge.handleMessage` dispatches on.
pub const A = struct {
    pub const recognize_text = "recognizeText";
    pub const detect_faces = "detectFaces";
    pub const detect_barcodes = "detectBarcodes";
};

/// Capability table for `vision` on macOS (`VisionBridge`).
/// Every action currently returns an empty results array while VNRequest
/// execution is pending, so report each action unavailable rather than live.
pub const capability_actions = [_]capabilities.ActionDecl{
    .{
        .name = A.recognize_text,
        .reply = .result,
        .status = .unavailable,
        .reason = "Vision wiring pending",
    },
    .{
        .name = A.detect_faces,
        .reply = .result,
        .status = .unavailable,
        .reason = "Vision wiring pending",
    },
    .{
        .name = A.detect_barcodes,
        .reply = .result,
        .status = .unavailable,
        .reason = "Vision wiring pending",
    },
};

/// Vision framework bridge — OCR, face detection, barcode scanning.
///
/// The full flow per request type:
///   - load image from disk via `CGImageSourceCreateWithURL`
///   - build the appropriate `VNRequest` (`VNRecognizeTextRequest`,
///     `VNDetectFaceRectanglesRequest`, `VNDetectBarcodesRequest`)
///   - run via `VNImageRequestHandler.performRequests:`
///   - serialize each result's `boundingBox` + payload into JSON
///
/// The JS surface is in place; the request execution is the next
/// implementation step. Today every action returns an empty result
/// array so callers can write feature-detection branching.
pub const VisionBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(a: std.mem.Allocator) Self {
        return .{ .allocator = a };
    }

    pub fn deinit(_: *Self) void {}

    pub fn handleMessage(self: *Self, action: []const u8, _: []const u8) !void {
        if (std.mem.eql(u8, action, A.recognize_text) or
            std.mem.eql(u8, action, A.detect_faces) or
            std.mem.eql(u8, action, A.detect_barcodes))
        {
            bridge_error.sendResultToJS(self.allocator, action, "{\"results\":[],\"reason\":\"Vision wiring pending\"}");
        } else return BridgeError.UnknownAction;
    }
};
