const std = @import("std");
const builtin = @import("builtin");
const logging = @import("logging.zig");
const capabilities = @import("capabilities.zig");
const menubar_collapse = @import("menubar_collapse.zig");

const log = logging.menu;

/// Every action `MenubarCollapseBridge.handleMessage` dispatches on.
pub const A = struct {
    pub const init = "init";
    pub const destroy = "destroy";
    pub const collapse = "collapse";
    pub const expand = "expand";
    pub const toggle = "toggle";
    pub const get_state = "getState";
    pub const request_permission = "requestPermission";
    pub const set_auto_collapse = "setAutoCollapse";
    pub const set_separator_hidden = "setSeparatorHidden";
    pub const poll = "poll";
};

/// Capability table for `menubarCollapse` on macOS (`MenubarCollapseBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.init, .reply = .none },
    .{ .name = A.destroy, .reply = .none },
    .{ .name = A.collapse, .reply = .none },
    .{ .name = A.expand, .reply = .none },
    .{ .name = A.toggle, .reply = .none },
    .{ .name = A.get_state, .reply = .result },
    .{ .name = A.request_permission, .reply = .none },
    .{ .name = A.set_auto_collapse, .reply = .none },
    .{ .name = A.set_separator_hidden, .reply = .none },
    .{ .name = A.poll, .reply = .none },
};

/// Bridge for JavaScript ↔ native menu bar collapse management.
/// Receives messages from the webview and delegates to menubar_collapse.zig.
pub const MenubarCollapseBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.init)) {
            if (std.mem.eql(u8, data, "nativeVisibility")) {
                menubar_collapse.initNativeVisibility(true);
            } else if (data.len > 0 and data[0] == '{') {
                const Options = struct { backend: []const u8, preserveSystemItems: bool = true };
                const options = try std.json.parseFromSlice(Options, self.allocator, data, .{});
                defer options.deinit();
                if (!std.mem.eql(u8, options.value.backend, "nativeVisibility")) return error.InvalidBackend;
                menubar_collapse.initNativeVisibility(options.value.preserveSystemItems);
            } else {
                menubar_collapse.init();
            }
        } else if (std.mem.eql(u8, action, A.destroy)) {
            menubar_collapse.destroy();
        } else if (std.mem.eql(u8, action, A.collapse)) {
            menubar_collapse.collapse();
        } else if (std.mem.eql(u8, action, A.expand)) {
            menubar_collapse.expand();
        } else if (std.mem.eql(u8, action, A.toggle)) {
            menubar_collapse.toggle();
        } else if (std.mem.eql(u8, action, A.get_state)) {
            // Answered through `sendResultToJS` like every other request, so it
            // is stamped with the id of the call it answers. It used to hand
            // the page a bespoke reply key — `menubarCollapse:getState` — which
            // the JS side had to queue under by hand: its own pending entry,
            // its own failure path, and no timeout, so a call native never
            // answered held its resolver for the life of the page. The id makes
            // the key irrelevant, so the bespoke queue is gone and this is an
            // ordinary `_req`.
            if (menubar_collapse.nativeVisibilityState()) |state| {
                @import("bridge_error.zig").sendResultToJS(self.allocator, "getState", state);
                return;
            }
            var buf: [384]u8 = undefined;
            const json = std.fmt.bufPrint(
                &buf,
                "{{\"backend\":\"legacy\",\"collapsed\":{s},\"initialized\":{s},\"busy\":{s},\"separatorHidden\":{s},\"markerWidth\":{d},\"layoutPosition\":{d},\"layoutAuthorized\":{s}}}",
                .{
                    if (menubar_collapse.isCollapsed()) "true" else "false",
                    if (menubar_collapse.isInitialized()) "true" else "false",
                    if (menubar_collapse.isBusy()) "true" else "false",
                    if (menubar_collapse.isSeparatorHidden()) "true" else "false",
                    menubar_collapse.markerWidth(),
                    menubar_collapse.layoutPosition() orelse -1,
                    if (menubar_collapse.layoutAuthorized()) "true" else "false",
                },
            ) catch return;
            @import("bridge_error.zig").sendResultToJS(self.allocator, "getState", json);
        } else if (std.mem.eql(u8, action, A.request_permission)) {
            menubar_collapse.requestPermission();
        } else if (std.mem.eql(u8, action, A.set_auto_collapse)) {
            // Parse delay from data (seconds as string)
            if (data.len > 0) {
                const delay = std.fmt.parseInt(u32, data, 10) catch 0;
                menubar_collapse.setAutoCollapse(delay);
            }
        } else if (std.mem.eql(u8, action, A.set_separator_hidden)) {
            const hidden = data.len > 0 and std.mem.eql(u8, data, "true");
            menubar_collapse.setSeparatorHidden(hidden);
        } else if (std.mem.eql(u8, action, A.poll)) {
            // Periodic check for auto-collapse timer
            menubar_collapse.checkAutoCollapse();
        } else {
            log.debug("Unknown menubarCollapse action: {s}", .{action});
        }
    }
};
