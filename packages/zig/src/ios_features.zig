//! Compile-time non-permission feature surface of an iOS runtime archive.
//! Complements `ios_permissions.zig` so apps that do not use SQLite (`db`),
//! local notifications, background tasks, Apple Watch, file picker, Vision,
//! Siri, PDF, or Sign in with Apple can strip those bridges (and the 1.5 MB
//! vendored SQLite amalgamation) at compile time via `-Dios-features=...`.
const std = @import("std");

pub const Feature = enum(u4) {
    db,
    notifications,
    bgtasks,
    watch,
    filepicker,
    vision,
    siri,
    pdf,
    auth_apple,

    pub fn bit(self: Feature) u16 {
        return @as(u16, 1) << @backingInt(self);
    }
};

pub const all: u16 = (1 << std.meta.fieldNames(Feature).len) - 1;
pub const mask: u16 = if (@hasDecl(@import("root"), "craft_ios_feature_mask"))
    @import("root").craft_ios_feature_mask
else
    all; // Host tests and default builds retain the full surface.

pub fn includes(value: u16, feature: Feature) bool {
    return value & feature.bit() != 0;
}

pub fn enabled(comptime feature: Feature) bool {
    return includes(mask, feature);
}

pub fn parse(value: []const u8) error{InvalidFeature}!u16 {
    if (std.mem.eql(u8, value, "all")) return all;
    if (std.mem.eql(u8, value, "none") or std.mem.eql(u8, value, "core")) return 0;
    var result: u16 = 0;
    var parts = std.mem.splitScalar(u8, value, ',');
    while (parts.next()) |name| {
        const feature = std.meta.stringToEnum(Feature, name) orelse return error.InvalidFeature;
        if (includes(result, feature)) return error.InvalidFeature;
        result |= feature.bit();
    }
    return result;
}

test "iOS feature profiles are exact, fail closed on typos, and keep independent bits" {
    const expect = std.testing.expect;
    try std.testing.expectEqual(@as(u16, 0), try parse("none"));
    try std.testing.expectEqual(@as(u16, 0), try parse("core"));
    try std.testing.expectEqual(all, try parse("all"));
    const selected = try parse("db,pdf");
    try expect(includes(selected, .db));
    try expect(includes(selected, .pdf));
    try expect(!includes(selected, .vision));
    inline for (comptime std.meta.fieldNames(Feature)) |name| {
        const feature = @field(Feature, name);
        try std.testing.expectEqual(feature.bit(), try parse(name));
    }
    for ([_][]const u8{ "", "db,", "db,db", "DB", "db, pdf", "all,db", "none,db", "unknown" }) |invalid| {
        try std.testing.expectError(error.InvalidFeature, parse(invalid));
    }
}
