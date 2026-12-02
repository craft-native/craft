//! The `clipboard` bridge's action names and capability table, alone.
//!
//! Split out of `bridge_clipboard.zig` so `capability_registry.zig` can list
//! clipboard capabilities without pulling the clipboard bridge implementation
//! (AppKit/GTK/Win32) into `-Dbridges=core` builds.

const capabilities = @import("capabilities.zig");

pub const A = struct {
    pub const write_text = "writeText";
    pub const read_text = "readText";
    pub const write_h_t_m_l = "writeHTML";
    pub const read_h_t_m_l = "readHTML";
    pub const clear = "clear";
    pub const has_text = "hasText";
    pub const has_h_t_m_l = "hasHTML";
    pub const has_image = "hasImage";
    pub const history_snapshot = "historySnapshot";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.write_text, .reply = .none },
    .{ .name = A.read_text, .reply = .result },
    .{ .name = A.write_h_t_m_l, .reply = .none },
    .{ .name = A.read_h_t_m_l, .reply = .result },
    .{ .name = A.clear, .reply = .none },
    .{ .name = A.has_text, .reply = .result },
    .{ .name = A.has_h_t_m_l, .reply = .result },
    .{ .name = A.has_image, .reply = .result },
    .{ .name = A.history_snapshot, .reply = .result },
};
