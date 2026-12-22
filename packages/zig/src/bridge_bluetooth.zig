const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const logging = @import("logging.zig");

const BridgeError = bridge_error.BridgeError;
const log = logging.scoped("Bluetooth");

/// Every action `BluetoothBridge.handleMessageInternal` dispatches on.
pub const A = struct {
    pub const is_available = "isAvailable";
    pub const is_enabled = "isEnabled";
    pub const get_power_state = "getPowerState";
    pub const get_connected_devices = "getConnectedDevices";
    pub const get_paired_devices = "getPairedDevices";
    pub const start_discovery = "startDiscovery";
    pub const stop_discovery = "stopDiscovery";
    pub const is_discovering = "isDiscovering";
    pub const connect_device = "connectDevice";
    pub const disconnect_device = "disconnectDevice";
    pub const open_bluetooth_preferences = "openBluetoothPreferences";
};

/// Capability table for `bluetooth` on macOS (`BluetoothBridge`).
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.is_available, .reply = .result },
    .{ .name = A.is_enabled, .reply = .result },
    .{ .name = A.get_power_state, .reply = .result },
    .{ .name = A.get_connected_devices, .reply = .result },
    .{ .name = A.get_paired_devices, .reply = .result },
    .{ .name = A.start_discovery, .reply = .none },
    .{ .name = A.stop_discovery, .reply = .none },
    .{ .name = A.is_discovering, .reply = .result },
    .{ .name = A.connect_device, .reply = .none },
    .{ .name = A.disconnect_device, .reply = .none },
    .{ .name = A.open_bluetooth_preferences, .reply = .none },
};

/// Bluetooth bridge for device discovery and connection
pub const BluetoothBridge = struct {
    allocator: std.mem.Allocator,
    is_scanning: bool = false,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
        };
    }

    /// Handle bluetooth-related messages from JavaScript
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        self.handleMessageInternal(action, data) catch |err| {
            self.reportError(action, err);
        };
    }

    fn handleMessageInternal(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.is_available)) {
            try self.isAvailable(data);
        } else if (std.mem.eql(u8, action, A.is_enabled)) {
            try self.isEnabled(data);
        } else if (std.mem.eql(u8, action, A.get_power_state)) {
            try self.getPowerState(data);
        } else if (std.mem.eql(u8, action, A.get_connected_devices)) {
            try self.getConnectedDevices(data);
        } else if (std.mem.eql(u8, action, A.get_paired_devices)) {
            try self.getPairedDevices(data);
        } else if (std.mem.eql(u8, action, A.start_discovery)) {
            try self.startDiscovery(data);
        } else if (std.mem.eql(u8, action, A.stop_discovery)) {
            try self.stopDiscovery(data);
        } else if (std.mem.eql(u8, action, A.is_discovering)) {
            try self.isDiscovering(data);
        } else if (std.mem.eql(u8, action, A.connect_device)) {
            try self.connectDevice(data);
        } else if (std.mem.eql(u8, action, A.disconnect_device)) {
            try self.disconnectDevice(data);
        } else if (std.mem.eql(u8, action, A.open_bluetooth_preferences)) {
            try self.openBluetoothPreferences(data);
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

    /// Check if Bluetooth is available on this device
    /// JSON: {"callbackId": "cb1"}
    fn isAvailable(self: *Self, data: []const u8) !void {
        _ = self;
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isAvailable", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Check if IOBluetooth framework is available
            const IOBluetoothHostController = macos.getClass("IOBluetoothHostController");
            const available = IOBluetoothHostController != null;

            // Escape callback_id before embedding — a crafted id with `'`
            // or `\` would otherwise close the JS string literal and allow
            // injection into the webview. Every other bridge module escapes
            // callback ids the same way.
            var cb_buf: [128]u8 = undefined;
            const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;

            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('{s}','isAvailable',{});", .{ cb_esc, available }) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth isAvailable callback: {}", .{err});
            };
        }
    }

    /// Check if Bluetooth is enabled (powered on)
    /// JSON: {"callbackId": "cb1"}
    fn isEnabled(self: *Self, data: []const u8) !void {
        _ = self;
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isEnabled", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            var enabled = false;

            const IOBluetoothHostController = macos.getClass("IOBluetoothHostController");
            if (IOBluetoothHostController != null) {
                const default_controller = macos.msgSend0(IOBluetoothHostController, "defaultController");
                if (default_controller != null) {
                    // powerState: 0 = off, 1 = on, 2 = initializing.
                    // The ObjC method returns NSInteger (signed 64-bit on
                    // 64-bit macOS); cast through isize to avoid @intCast
                    // safety panics on unexpected values.
                    const power_state: isize = @bitCast(@intFromPtr(macos.msgSend0(default_controller, "powerState")));
                    enabled = power_state == 1;
                }
            }

            var cb_buf: [128]u8 = undefined;
            const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;

            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('{s}','isEnabled',{});", .{ cb_esc, enabled }) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth isEnabled callback: {}", .{err});
            };
        }
    }

    /// Get Bluetooth power state (off, on, initializing, unknown)
    /// JSON: {"callbackId": "cb1"}
    fn getPowerState(self: *Self, data: []const u8) !void {
        _ = self;
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getPowerState", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            var state: []const u8 = "unknown";

            const IOBluetoothHostController = macos.getClass("IOBluetoothHostController");
            if (IOBluetoothHostController != null) {
                const default_controller = macos.msgSend0(IOBluetoothHostController, "defaultController");
                if (default_controller != null) {
                    const power_state: isize = @bitCast(@intFromPtr(macos.msgSend0(default_controller, "powerState")));
                    state = switch (power_state) {
                        0 => "off",
                        1 => "on",
                        2 => "initializing",
                        else => "unknown",
                    };
                }
            }

            var cb_buf: [128]u8 = undefined;
            const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;

            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('{s}','getPowerState','{s}');", .{ cb_esc, state }) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth getPowerState callback: {}", .{err});
            };
        }
    }

    /// Get list of connected Bluetooth devices
    /// JSON: {"callbackId": "cb1"}
    fn getConnectedDevices(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getConnectedDevices", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Get connected devices from IOBluetoothDevice into a dynamic buffer
            // (eliminates fixed-buffer OOB panic and trailing-comma invalid JSON).
            const IOBluetoothDevice = macos.getClass("IOBluetoothDevice");
            var js: std.ArrayListUnmanaged(u8) = .empty;
            defer js.deinit(self.allocator);

            try js.appendSlice(self.allocator, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('");
            try bridge_error.appendJsSingleQuoted(self.allocator, &js, callback_id);
            try js.appendSlice(self.allocator, "','getConnectedDevices',[");

            if (IOBluetoothDevice != null) {
                const paired_devices = macos.msgSend0(IOBluetoothDevice, "pairedDevices");
                if (paired_devices != null) {
                    const count: usize = @intFromPtr(macos.msgSend0(paired_devices, "count"));
                    var first = true;

                    var i: usize = 0;
                    while (i < count) : (i += 1) {
                        const device = macos.msgSend1(paired_devices, "objectAtIndex:", i);
                        if (device != null) {
                            const is_connected = macos.msgSendBool(device, "isConnected");
                            if (is_connected) {
                                if (!first) try js.append(self.allocator, ',');
                                first = false;

                                const name_obj = macos.msgSend0(device, "name");
                                var name: []const u8 = "Unknown";
                                if (name_obj != null) {
                                    const name_cstr: [*c]const u8 = @ptrCast(macos.msgSend0(name_obj, "UTF8String"));
                                    if (name_cstr != null) name = std.mem.span(name_cstr);
                                }

                                const addr_obj = macos.msgSend0(device, "addressString");
                                var addr: []const u8 = "";
                                if (addr_obj != null) {
                                    const addr_cstr: [*c]const u8 = @ptrCast(macos.msgSend0(addr_obj, "UTF8String"));
                                    if (addr_cstr != null) addr = std.mem.span(addr_cstr);
                                }

                                try js.appendSlice(self.allocator, "{\"name\":\"");
                                try bridge_error.appendJsonEscaped(self.allocator, &js, name);
                                try js.appendSlice(self.allocator, "\",\"address\":\"");
                                try bridge_error.appendJsonEscaped(self.allocator, &js, addr);
                                try js.appendSlice(self.allocator, "\",\"connected\":true}");
                            }
                        }
                    }
                }
            }

            try js.appendSlice(self.allocator, "]);");

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js.items) catch |err| {
                std.log.debug("JS eval failed for bluetooth getConnectedDevices callback: {}", .{err});
            };
        }
    }

    /// Get list of paired Bluetooth devices
    /// JSON: {"callbackId": "cb1"}
    fn getPairedDevices(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("getPairedDevices", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const IOBluetoothDevice = macos.getClass("IOBluetoothDevice");
            var js: std.ArrayListUnmanaged(u8) = .empty;
            defer js.deinit(self.allocator);

            try js.appendSlice(self.allocator, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('");
            try bridge_error.appendJsSingleQuoted(self.allocator, &js, callback_id);
            try js.appendSlice(self.allocator, "','getPairedDevices',[");

            if (IOBluetoothDevice != null) {
                const paired_devices = macos.msgSend0(IOBluetoothDevice, "pairedDevices");
                if (paired_devices != null) {
                    const count: usize = @intFromPtr(macos.msgSend0(paired_devices, "count"));
                    var first = true;

                    var i: usize = 0;
                    while (i < count and i < 20) : (i += 1) {
                        const device = macos.msgSend1(paired_devices, "objectAtIndex:", i);
                        if (device != null) {
                            if (!first) try js.append(self.allocator, ',');
                            first = false;

                            const name_obj = macos.msgSend0(device, "name");
                            var name: []const u8 = "Unknown";
                            if (name_obj != null) {
                                const name_cstr: [*c]const u8 = @ptrCast(macos.msgSend0(name_obj, "UTF8String"));
                                if (name_cstr != null) name = std.mem.span(name_cstr);
                            }

                            const addr_obj = macos.msgSend0(device, "addressString");
                            var addr: []const u8 = "";
                            if (addr_obj != null) {
                                const addr_cstr: [*c]const u8 = @ptrCast(macos.msgSend0(addr_obj, "UTF8String"));
                                if (addr_cstr != null) addr = std.mem.span(addr_cstr);
                            }

                            const is_connected = macos.msgSendBool(device, "isConnected");

                            try js.appendSlice(self.allocator, "{\"name\":\"");
                            try bridge_error.appendJsonEscaped(self.allocator, &js, name);
                            try js.appendSlice(self.allocator, "\",\"address\":\"");
                            try bridge_error.appendJsonEscaped(self.allocator, &js, addr);
                            try js.appendSlice(self.allocator, if (is_connected) "\",\"connected\":true}" else "\",\"connected\":false}");
                        }
                    }
                }
            }

            try js.appendSlice(self.allocator, "]);");
            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js.items) catch |err| {
                std.log.debug("JS eval failed for bluetooth getPairedDevices callback: {}", .{err});
            };
        }
    }

    /// Start Bluetooth device discovery
    /// JSON: {}
    fn startDiscovery(self: *Self, data: []const u8) !void {
        _ = data;

        log.debug("startDiscovery", .{});

        if (builtin.os.tag == .macos) {
            // Note: Full implementation would use IOBluetoothDeviceInquiry
            // This requires setting up a delegate for callbacks
            self.is_scanning = true;

            // Send acknowledgment
            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('','startDiscovery',{{started:true}});", .{}) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth startDiscovery callback: {}", .{err});
            };
        }
    }

    /// Stop Bluetooth device discovery
    /// JSON: {}
    fn stopDiscovery(self: *Self, data: []const u8) !void {
        _ = data;

        log.debug("stopDiscovery", .{});

        if (builtin.os.tag == .macos) {
            self.is_scanning = false;

            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('','stopDiscovery',{{stopped:true}});", .{}) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth stopDiscovery callback: {}", .{err});
            };
        }
    }

    /// Check if currently discovering devices
    /// JSON: {"callbackId": "cb1"}
    fn isDiscovering(self: *Self, data: []const u8) !void {
        var callback_id: []const u8 = "";

        if (std.mem.indexOf(u8, data, "\"callbackId\":\"")) |idx| {
            const start = idx + 14;
            if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                callback_id = data[start..end];
            }
        }

        log.debug("isDiscovering", .{});

        if (builtin.os.tag == .macos) {
            var cb_buf: [128]u8 = undefined;
            const cb_esc = bridge_error.escapeJsSingleQuoted(&cb_buf, callback_id) catch return;

            var buf: [256]u8 = undefined;
            const js = std.fmt.bufPrint(&buf, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('{s}','isDiscovering',{});", .{ cb_esc, self.is_scanning }) catch return;

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js) catch |err| {
                std.log.debug("JS eval failed for bluetooth isDiscovering callback: {}", .{err});
            };
        }
    }

    /// Connect to a Bluetooth device
    /// JSON: {"address": "XX:XX:XX:XX:XX:XX"}
    /// The device a connect/disconnect names.
    ///
    /// `craft.bluetooth.connectDevice(id)` sends `{"id":"…"}`, and both
    /// handlers scanned only for `"address":"`. The needle never matched, the
    /// address stayed empty, and the call failed its own `MissingData` check —
    /// so connecting to a device found by `craft.bluetooth.onDeviceFound` was
    /// impossible. `address` stays accepted for anything posting raw messages.
    fn deviceAddress(data: []const u8) []const u8 {
        for ([_][]const u8{ "\"id\":\"", "\"address\":\"" }) |key| {
            if (std.mem.indexOf(u8, data, key)) |idx| {
                const start = idx + key.len;
                if (std.mem.indexOfPos(u8, data, start, "\"")) |end| {
                    return data[start..end];
                }
            }
        }
        return "";
    }

    fn connectDevice(self: *Self, data: []const u8) !void {
        const address = deviceAddress(data);

        if (address.len == 0) return BridgeError.MissingData;

        log.debug("connectDevice: {s}", .{address});

        if (builtin.os.tag == .macos) {
            var js: std.ArrayListUnmanaged(u8) = .empty;
            defer js.deinit(self.allocator);
            try js.appendSlice(self.allocator, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('','connectDevice',{address:'");
            try bridge_error.appendJsSingleQuoted(self.allocator, &js, address);
            try js.appendSlice(self.allocator, "',status:'pending'});");

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js.items) catch |err| {
                std.log.debug("JS eval failed for bluetooth connectDevice callback: {}", .{err});
            };
        }
    }

    /// Disconnect from a Bluetooth device
    /// JSON: {"address": "XX:XX:XX:XX:XX:XX"}
    fn disconnectDevice(self: *Self, data: []const u8) !void {
        const address = deviceAddress(data);

        if (address.len == 0) return BridgeError.MissingData;

        log.debug("disconnectDevice: {s}", .{address});

        if (builtin.os.tag == .macos) {
            var js: std.ArrayListUnmanaged(u8) = .empty;
            defer js.deinit(self.allocator);
            try js.appendSlice(self.allocator, "if(window.__craftBluetoothCallback)window.__craftBluetoothCallback('','disconnectDevice',{address:'");
            try bridge_error.appendJsSingleQuoted(self.allocator, &js, address);
            try js.appendSlice(self.allocator, "',status:'disconnected'});");

            const cross_bridge = @import("bridge.zig");
            cross_bridge.evalJS(js.items) catch |err| {
                std.log.debug("JS eval failed for bluetooth disconnectDevice callback: {}", .{err});
            };
        }
    }

    /// Open Bluetooth Preferences pane
    /// JSON: {}
    fn openBluetoothPreferences(self: *Self, data: []const u8) !void {
        _ = self;
        _ = data;

        log.debug("openBluetoothPreferences", .{});

        if (builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            const NSWorkspace = macos.getClass("NSWorkspace");
            const workspace = macos.msgSend0(NSWorkspace, "sharedWorkspace");

            const NSString = macos.getClass("NSString");
            const url_str = macos.msgSend1(NSString, "stringWithUTF8String:", @as([*c]const u8, "x-apple.systempreferences:com.apple.preference.Bluetooth"));

            const NSURL = macos.getClass("NSURL");
            const nsurl = macos.msgSend1(NSURL, "URLWithString:", url_str);

            _ = macos.msgSend1(workspace, "openURL:", nsurl);
        }
    }

    pub fn deinit(self: *Self) void {
        if (self.is_scanning) {
            self.is_scanning = false;
        }
    }
};

/// Global bluetooth bridge instance
var global_bluetooth_bridge: ?*BluetoothBridge = null;

pub fn getGlobalBluetoothBridge() ?*BluetoothBridge {
    return global_bluetooth_bridge;
}

pub fn setGlobalBluetoothBridge(bridge: *BluetoothBridge) void {
    global_bluetooth_bridge = bridge;
}
