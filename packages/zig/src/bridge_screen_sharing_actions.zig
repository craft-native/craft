//! The `screenSharing` bridge's action names and capability table, alone.
//!
//! Split out of `bridge_screen_sharing.zig` so `capability_registry.zig` can
//! list screen-sharing capabilities without exporting ObjC watcher callbacks
//! or pulling CoreGraphics/AppKit symbols into non-macOS and `-Dbridges=core`
//! builds.

const capabilities = @import("capabilities.zig");

pub const A = struct {
    pub const get_state = "getState";
    pub const watch = "watch";
    pub const unwatch = "unwatch";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.get_state, .reply = .result },
    .{ .name = A.watch, .reply = .result },
    .{ .name = A.unwatch, .reply = .result },
};
