//! The `location` bridge's action names and capability table, alone.
//!
//! Split out of `bridge_location.zig` so `capability_registry.zig` can list
//! CoreLocation capabilities without exporting ObjC delegate callbacks into
//! non-macOS and `-Dbridges=core` builds.

const capabilities = @import("capabilities.zig");

pub const A = struct {
    pub const request_permission = "requestPermission";
    pub const get_authorization = "getAuthorization";
    pub const get_current_location = "getCurrentLocation";
    pub const start_watching = "startWatching";
    pub const stop_watching = "stopWatching";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.request_permission, .reply = .result },
    .{ .name = A.get_authorization, .reply = .result },
    .{ .name = A.get_current_location, .reply = .result },
    .{ .name = A.start_watching, .reply = .result },
    .{ .name = A.stop_watching, .reply = .result },
};
