//! The `screen` bridge's action names and capability table, alone.
//!
//! Split out of `bridge_screen.zig` so `capability_registry.zig` can list
//! screen capabilities without pulling NSScreen/ObjC symbols into
//! `-Dbridges=core` builds.

const capabilities = @import("capabilities.zig");

pub const A = struct {
    pub const get_displays = "getDisplays";
    pub const get_primary = "getPrimary";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.get_displays, .reply = .result },
    .{ .name = A.get_primary, .reply = .result },
};
