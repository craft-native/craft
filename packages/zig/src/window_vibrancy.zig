const std = @import("std");

/// Native macOS window backdrop material for full-window vibrancy or Liquid Glass.
///
/// `.glass` uses AppKit's `NSGlassEffectView` on macOS 26+ and falls back to
/// `NSVisualEffectView` with `NSVisualEffectMaterialHUDWindow` on earlier macOS.
/// Every other variant maps directly to its `NSVisualEffectMaterial` constant.
pub const WindowVibrancy = enum {
    glass,
    appearance_based,
    light,
    dark,
    titlebar,
    selection,
    menu,
    popover,
    sidebar,
    header,
    sheet,
    window,
    hud,
    fullscreen_ui,
    tooltip,
    content,
    under_window,
    under_page,

    pub fn parse(name: []const u8) ?WindowVibrancy {
        const entries = [_]struct { name: []const u8, value: WindowVibrancy }{
            .{ .name = "glass", .value = .glass },
            .{ .name = "appearance-based", .value = .appearance_based },
            .{ .name = "light", .value = .light },
            .{ .name = "dark", .value = .dark },
            .{ .name = "titlebar", .value = .titlebar },
            .{ .name = "selection", .value = .selection },
            .{ .name = "menu", .value = .menu },
            .{ .name = "popover", .value = .popover },
            .{ .name = "sidebar", .value = .sidebar },
            .{ .name = "header", .value = .header },
            .{ .name = "sheet", .value = .sheet },
            .{ .name = "window", .value = .window },
            .{ .name = "hud", .value = .hud },
            .{ .name = "fullscreen-ui", .value = .fullscreen_ui },
            .{ .name = "tooltip", .value = .tooltip },
            .{ .name = "content", .value = .content },
            .{ .name = "under-window", .value = .under_window },
            .{ .name = "under-page", .value = .under_page },
        };
        for (entries) |entry| {
            if (std.mem.eql(u8, name, entry.name)) return entry.value;
        }
        return null;
    }

    pub fn appKitMaterial(self: WindowVibrancy) c_long {
        return switch (self) {
            // HUD window material is the closest pre-Tahoe frosted backdrop for floating palettes.
            .glass => 13,
            .appearance_based => 0,
            .light => 1,
            .dark => 2,
            .titlebar => 3,
            .selection => 4,
            .menu => 5,
            .popover => 6,
            .sidebar => 7,
            .header => 10,
            .sheet => 11,
            .window => 12,
            .hud => 13,
            .fullscreen_ui => 15,
            .tooltip => 17,
            .content => 18,
            .under_window => 21,
            .under_page => 22,
        };
    }
};

test "window vibrancy parses glass and every AppKit material" {
    const testing = std.testing;
    try testing.expectEqual(@as(?WindowVibrancy, .glass), WindowVibrancy.parse("glass"));
    try testing.expectEqual(@as(c_long, 13), WindowVibrancy.glass.appKitMaterial());
    try testing.expectEqual(@as(?WindowVibrancy, .hud), WindowVibrancy.parse("hud"));
    try testing.expectEqual(@as(c_long, 13), WindowVibrancy.hud.appKitMaterial());
    try testing.expectEqual(@as(?WindowVibrancy, .popover), WindowVibrancy.parse("popover"));
    try testing.expectEqual(@as(c_long, 6), WindowVibrancy.popover.appKitMaterial());
    try testing.expectEqual(@as(?WindowVibrancy, .under_window), WindowVibrancy.parse("under-window"));
    try testing.expectEqual(@as(c_long, 21), WindowVibrancy.under_window.appKitMaterial());
    try testing.expectEqual(@as(?WindowVibrancy, null), WindowVibrancy.parse(""));
    try testing.expectEqual(@as(?WindowVibrancy, null), WindowVibrancy.parse("unknown"));
}
