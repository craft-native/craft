const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const logging = @import("logging.zig");

const BridgeError = bridge_error.BridgeError;
const log = logging.power;

/// Every action `PowerBridge.handleMessageInternal` dispatches on.
pub const A = struct {
    pub const get_battery_level = "getBatteryLevel";
    pub const is_charging = "isCharging";
    pub const is_plugged_in = "isPluggedIn";
    pub const get_battery_state = "getBatteryState";
    pub const get_time_remaining = "getTimeRemaining";
    pub const prevent_sleep = "preventSleep";
    pub const allow_sleep = "allowSleep";
    pub const is_low_power_mode = "isLowPowerMode";
    pub const get_thermal_state = "getThermalState";
    pub const get_uptime_seconds = "getUptimeSeconds";
};

/// Capability table for `power` on macOS (`PowerBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.get_battery_level, .reply = .result },
    .{ .name = A.is_charging, .reply = .result },
    .{ .name = A.is_plugged_in, .reply = .result },
    .{ .name = A.get_battery_state, .reply = .result },
    .{ .name = A.get_time_remaining, .reply = .result },
    .{ .name = A.prevent_sleep, .reply = .none },
    .{ .name = A.allow_sleep, .reply = .none },
    .{ .name = A.is_low_power_mode, .reply = .result },
    .{ .name = A.get_thermal_state, .reply = .result },
    .{ .name = A.get_uptime_seconds, .reply = .result },
};

const BatterySnapshot = struct {
    has_battery: bool = false,
    level: i32 = -1,
    charging: bool = false,
    plugged_in: bool = true,
    time_remaining: i32 = -1,
    state: []const u8 = "noBattery",
};

const IOKitPower = if (builtin.os.tag == .macos) struct {
    const CopyInfoFn = *const fn () callconv(.c) ?*anyopaque;
    const CopyListFn = *const fn (?*anyopaque) callconv(.c) ?*anyopaque;
    const GetDescFn = *const fn (?*anyopaque, ?*anyopaque) callconv(.c) ?*anyopaque;
    const CFReleaseFn = *const fn (?*anyopaque) callconv(.c) void;

    var loaded: bool = false;
    var copy_info: ?CopyInfoFn = null;
    var copy_list: ?CopyListFn = null;
    var get_desc: ?GetDescFn = null;
    var cf_release: ?CFReleaseFn = null;

    fn ensureLoaded() bool {
        if (!loaded) {
            loaded = true;
            const iokit = std.c.dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", .{ .LAZY = true });
            const cf = std.c.dlopen("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation", .{ .LAZY = true });
            if (iokit != null and cf != null) {
                if (std.c.dlsym(iokit, "IOPSCopyPowerSourcesInfo")) |sym| copy_info = @ptrCast(@alignCast(sym));
                if (std.c.dlsym(iokit, "IOPSCopyPowerSourcesList")) |sym| copy_list = @ptrCast(@alignCast(sym));
                if (std.c.dlsym(iokit, "IOPSGetPowerSourceDescription")) |sym| get_desc = @ptrCast(@alignCast(sym));
                if (std.c.dlsym(cf, "CFRelease")) |sym| cf_release = @ptrCast(@alignCast(sym));
            }
        }
        return copy_info != null and copy_list != null and get_desc != null and cf_release != null;
    }

    fn dictInt(dict: ?*anyopaque, key: []const u8) ?i32 {
        const macos = @import("macos.zig");
        const val = macos.msgSend1(dict, "objectForKey:", macos.createNSString(key));
        if (val == null) return null;
        const msg = @as(*const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_int, @ptrCast(&macos.objc.objc_msgSend));
        return @intCast(msg(val, macos.sel("intValue")));
    }

    fn dictBool(dict: ?*anyopaque, key: []const u8) ?bool {
        const macos = @import("macos.zig");
        const val = macos.msgSend1(dict, "objectForKey:", macos.createNSString(key));
        if (val == null) return null;
        return macos.msgSendBool(val, "boolValue");
    }

    fn dictString(dict: ?*anyopaque, key: []const u8) ?[]const u8 {
        const macos = @import("macos.zig");
        const val = macos.msgSend1(dict, "objectForKey:", macos.createNSString(key));
        if (val == null) return null;
        const utf8 = macos.msgSend0(val, "UTF8String") orelse return null;
        return std.mem.span(@as([*:0]const u8, @ptrCast(utf8)));
    }

    pub fn query() BatterySnapshot {
        var snap = BatterySnapshot{};
        if (!ensureLoaded()) return snap;

        const macos = @import("macos.zig");
        const info = copy_info.?() orelse return snap;
        defer cf_release.?(info);

        const list = copy_list.?(info) orelse return snap;
        defer cf_release.?(list);

        const count = macos.msgSend0Ulong(list, "count");
        var i: c_ulong = 0;
        while (i < count) : (i += 1) {
            const ps = macos.msgSend1(list, "objectAtIndex:", i);
            if (ps == null) continue;
            const desc = get_desc.?(info, ps) orelse continue;

            const current = dictInt(desc, "Current Capacity") orelse continue;
            const max_cap = dictInt(desc, "Max Capacity") orelse 100;
            if (max_cap <= 0) continue;

            const pct = @min(@as(i32, 100), @max(@as(i32, 0), @divTrunc(current * 100, max_cap)));
            const is_charging = dictBool(desc, "Is Charging") orelse false;
            const is_charged = dictBool(desc, "Is Charged") orelse false;
            const power_state = dictString(desc, "Power Source State") orelse "";
            const on_ac = std.mem.eql(u8, power_state, "AC Power");

            const time_rem = if (is_charging)
                (dictInt(desc, "Time to Full Charge") orelse -1)
            else if (!on_ac)
                (dictInt(desc, "Time to Empty") orelse -1)
            else
                -1;

            snap.has_battery = true;
            snap.level = pct;
            snap.charging = is_charging;
            snap.plugged_in = on_ac;
            snap.time_remaining = if (time_rem >= 0) time_rem else -1;
            snap.state = if (is_charging)
                "charging"
            else if (on_ac and (is_charged or pct >= 99))
                "charged"
            else if (on_ac)
                "charging"
            else
                "unplugged";
            return snap;
        }

        return snap;
    }
} else struct {
    pub fn query() BatterySnapshot {
        return .{};
    }
};

/// Power management bridge for sleep/wake events, battery status
pub const PowerBridge = struct {
    allocator: std.mem.Allocator,
    sleep_disabled: bool = false,
    assertion_id: u32 = 0,
    activity_token: ?*anyopaque = null,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
        };
    }

    /// Handle power-related messages from JavaScript
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        self.handleMessageInternal(action, data) catch |err| {
            self.reportError(action, err);
        };
    }

    fn handleMessageInternal(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.get_battery_level)) {
            try self.getBatteryLevel(data);
        } else if (std.mem.eql(u8, action, A.is_charging)) {
            try self.isCharging(data);
        } else if (std.mem.eql(u8, action, A.is_plugged_in)) {
            try self.isPluggedIn(data);
        } else if (std.mem.eql(u8, action, A.get_battery_state)) {
            try self.getBatteryState(data);
        } else if (std.mem.eql(u8, action, A.get_time_remaining)) {
            try self.getTimeRemaining(data);
        } else if (std.mem.eql(u8, action, A.prevent_sleep)) {
            try self.preventSleep(data);
        } else if (std.mem.eql(u8, action, A.allow_sleep)) {
            try self.allowSleep(data);
        } else if (std.mem.eql(u8, action, A.is_low_power_mode)) {
            try self.isLowPowerMode(data);
        } else if (std.mem.eql(u8, action, A.get_thermal_state)) {
            try self.getThermalState(data);
        } else if (std.mem.eql(u8, action, A.get_uptime_seconds)) {
            try self.getUptimeSeconds(data);
        } else {
            return BridgeError.UnknownAction;
        }
    }

    fn reportError(self: *Self, action: []const u8, err: anyerror) void {
        const bridge_err: BridgeError = switch (err) {
            BridgeError.MissingData => BridgeError.MissingData,
            BridgeError.InvalidJSON => BridgeError.InvalidJSON,
            else => BridgeError.NativeCallFailed,
        };
        bridge_error.sendErrorToJS(self.allocator, action, bridge_err);
    }

    /// Get battery level (0-100)
    /// JSON: {"callbackId": "cb1"}
    fn sendPowerCallback(self: *Self, callback_id: []const u8, action: []const u8, raw_js: []const u8) void {
        var js: std.ArrayListUnmanaged(u8) = .empty;
        defer js.deinit(self.allocator);
        js.appendSlice(self.allocator, "if(window.__craftPowerCallback)window.__craftPowerCallback('") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, callback_id) catch return;
        js.appendSlice(self.allocator, "','") catch return;
        bridge_error.appendJsSingleQuoted(self.allocator, &js, action) catch return;
        js.appendSlice(self.allocator, "',") catch return;
        js.appendSlice(self.allocator, raw_js) catch return;
        js.appendSlice(self.allocator, ");") catch return;

        const cross_bridge = @import("bridge.zig");
        cross_bridge.evalJS(js.items) catch |err| {
            std.log.debug("JS eval failed for {s} callback: {}", .{ action, err });
        };
    }

    fn getBatteryLevel(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getBatteryLevel", .{});

        if (builtin.os.tag == .macos) {
            const snap = IOKitPower.query();
            var val_buf: [32]u8 = undefined;
            const val = std.fmt.bufPrint(&val_buf, "{d}", .{snap.level}) catch return;
            self.sendPowerCallback(callback_id, "getBatteryLevel", val);
        }
    }

    /// Check if device is charging
    /// JSON: {"callbackId": "cb1"}
    fn isCharging(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isCharging", .{});

        if (builtin.os.tag == .macos) {
            const snap = IOKitPower.query();
            self.sendPowerCallback(callback_id, "isCharging", if (snap.charging) "true" else "false");
        }
    }

    /// Check if device is plugged in (on AC power)
    /// JSON: {"callbackId": "cb1"}
    fn isPluggedIn(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isPluggedIn", .{});

        if (builtin.os.tag == .macos) {
            const snap = IOKitPower.query();
            self.sendPowerCallback(callback_id, "isPluggedIn", if (snap.plugged_in) "true" else "false");
        }
    }

    /// Get battery state (unknown, unplugged, charging, charged, noBattery)
    /// JSON: {"callbackId": "cb1"}
    fn getBatteryState(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getBatteryState", .{});

        if (builtin.os.tag == .macos) {
            const snap = IOKitPower.query();
            var state_buf: [32]u8 = undefined;
            const quoted = std.fmt.bufPrint(&state_buf, "'{s}'", .{snap.state}) catch "'unknown'";
            self.sendPowerCallback(callback_id, "getBatteryState", quoted);
        }
    }

    /// Get time remaining on battery (minutes, -1 if calculating or N/A)
    /// JSON: {"callbackId": "cb1"}
    fn getTimeRemaining(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getTimeRemaining", .{});

        if (builtin.os.tag == .macos) {
            const snap = IOKitPower.query();
            var val_buf: [32]u8 = undefined;
            const val = std.fmt.bufPrint(&val_buf, "{d}", .{snap.time_remaining}) catch "-1";
            self.sendPowerCallback(callback_id, "getTimeRemaining", val);
        }
    }

    /// Prevent system from sleeping
    /// JSON: {"reason": "Downloading file"}
    fn preventSleep(self: *Self, data: []const u8) !void {
        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, data, .{}) catch return BridgeError.InvalidJSON;
        defer parsed.deinit();
        if (parsed.value != .object) return BridgeError.InvalidJSON;
        const reason = if (parsed.value.object.get("reason")) |value| blk: {
            if (value != .string) return BridgeError.InvalidJSON;
            break :blk value.string;
        } else "Application request";

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const process_info = macos.msgSend0(macos.getClass("NSProcessInfo"), "processInfo");
            const reason_z = try @import("memory.zig").dupeZ(self.allocator, u8, reason);
            defer self.allocator.free(reason_z);
            const reason_str = macos.msgSend1(macos.getClass("NSString"), "stringWithUTF8String:", reason_z.ptr);
            // NSActivityIdleDisplaySleepDisabled | NSActivityUserInitiated.
            // UserInitiated includes IdleSystemSleepDisabled; display sleep is separate.
            const activity_options: u64 = (1 << 40) | 0x00FFFFFF;
            const token = macos.msgSend2(process_info, "beginActivityWithOptions:reason:", activity_options, reason_str);
            if (token == null) return BridgeError.NativeCallFailed;
            _ = macos.msgSend0(token, "retain");
            // Acquire before releasing: replacement must not leave a gap or leak.
            try self.allowSleep("{}");
            self.activity_token = token;
            self.sleep_disabled = true;
        }
    }

    /// Release the exact activity acquired by preventSleep. Safe to repeat.
    fn allowSleep(self: *Self, data: []const u8) !void {
        _ = data;
        if (builtin.os.tag == .macos) {
            if (self.activity_token) |token| {
                const macos = @import("macos.zig");
                const process_info = macos.msgSend0(macos.getClass("NSProcessInfo"), "processInfo");
                _ = macos.msgSend1(process_info, "endActivity:", token);
                _ = macos.msgSend0(token, "release");
                self.activity_token = null;
            }
        }
        self.sleep_disabled = false;
    }

    /// Check if Low Power Mode is enabled
    /// JSON: {"callbackId": "cb1"}
    fn isLowPowerMode(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isLowPowerMode", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSProcessInfo = macos.getClass("NSProcessInfo");
            const process_info = macos.msgSend0(NSProcessInfo, "processInfo");
            const low_power = macos.msgSendBool(process_info, "isLowPowerModeEnabled");
            self.sendPowerCallback(callback_id, "isLowPowerMode", if (low_power) "true" else "false");
        }
    }

    /// Get thermal state (nominal, fair, serious, critical)
    /// JSON: {"callbackId": "cb1"}
    fn getThermalState(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getThermalState", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSProcessInfo = macos.getClass("NSProcessInfo");
            const process_info = macos.msgSend0(NSProcessInfo, "processInfo");

            // thermalState returns NSProcessInfoThermalState enum (0-3)
            const thermal_state: i64 = @intCast(@intFromPtr(macos.msgSend0(process_info, "thermalState")));

            const state_js = switch (thermal_state) {
                0 => "'nominal'",
                1 => "'fair'",
                2 => "'serious'",
                3 => "'critical'",
                else => "'unknown'",
            };
            self.sendPowerCallback(callback_id, "getThermalState", state_js);
        }
    }

    /// Get system uptime in seconds
    /// JSON: {"callbackId": "cb1"}
    fn getUptimeSeconds(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getUptimeSeconds", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSProcessInfo = macos.getClass("NSProcessInfo");
            const process_info = macos.msgSend0(NSProcessInfo, "processInfo");

            // systemUptime returns NSTimeInterval (double)
            const uptime: f64 = macos.msgSend0Double(process_info, "systemUptime");
            const uptime_int: i64 = @intFromFloat(uptime);
            var val_buf: [32]u8 = undefined;
            const val = std.fmt.bufPrint(&val_buf, "{d}", .{uptime_int}) catch return;
            self.sendPowerCallback(callback_id, "getUptimeSeconds", val);
        }
    }

    pub fn deinit(self: *Self) void {
        self.allowSleep("{}") catch {};
    }
};

/// Global power bridge instance
var global_power_bridge: ?*PowerBridge = null;

pub fn getGlobalPowerBridge() ?*PowerBridge {
    return global_power_bridge;
}

pub fn setGlobalPowerBridge(bridge: *PowerBridge) void {
    global_power_bridge = bridge;
}

test "native power activity is replaced and released" {
    if (builtin.os.tag != .macos) return;
    var power = PowerBridge.init(std.testing.allocator);
    defer power.deinit();
    try power.preventSleep("{\"reason\":\"Native lifecycle test\"}");
    try std.testing.expect(power.activity_token != null);
    const first = power.activity_token;
    try power.preventSleep("{}");
    try std.testing.expect(power.activity_token != null);
    try std.testing.expect(power.activity_token != first);
    try power.allowSleep("{}");
    try std.testing.expect(power.activity_token == null);
    try std.testing.expect(!power.sleep_disabled);
    try power.allowSleep("{}");
}

test "native power deinit ends its activity" {
    if (builtin.os.tag != .macos) return;
    var power = PowerBridge.init(std.testing.allocator);
    try power.preventSleep("{}");
    power.deinit();
    try std.testing.expect(power.activity_token == null);
    try std.testing.expect(!power.sleep_disabled);
}

test "native IOKit battery query returns valid bounds" {
    if (builtin.os.tag != .macos) return;
    const snap = IOKitPower.query();
    if (snap.has_battery) {
        try std.testing.expect(snap.level >= 0 and snap.level <= 100);
    } else {
        try std.testing.expectEqual(@as(i32, -1), snap.level);
        try std.testing.expectEqualStrings("noBattery", snap.state);
    }
}
