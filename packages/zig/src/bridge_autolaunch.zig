const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const capabilities = @import("capabilities.zig");
const desktop_deep_link = @import("desktop_deep_link.zig");
const io_context = @import("io_context.zig");

const BridgeError = bridge_error.BridgeError;

pub const A = struct {
    pub const enable = "enable";
    pub const disable = "disable";
    pub const is_enabled = "isEnabled";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.enable, .reply = .result },
    .{ .name = A.disable, .reply = .result },
    .{ .name = A.is_enabled, .reply = .result },
};

// Desktop "open at login" support (#588):
// - macOS: SMAppService.mainAppService (Ventura 13+) via runtime objc lookup.
// - Linux: XDG Autostart desktop entry at $XDG_CONFIG_HOME/autostart/<appId>.desktop.
// - Windows: per-user Run key HKCU\Software\Microsoft\Windows\CurrentVersion\Run.

const LinuxPaths = struct {
    dir: []u8,
    file: []u8,

    fn deinit(self: *LinuxPaths, allocator: std.mem.Allocator) void {
        allocator.free(self.dir);
        allocator.free(self.file);
    }
};

fn hasControlChar(s: []const u8) bool {
    for (s) |ch| {
        if (ch < 0x20 or ch == 0x7f) return true;
    }
    return false;
}

fn formatLinuxAutostartPaths(
    allocator: std.mem.Allocator,
    xdg_config_home: ?[]const u8,
    home_dir: ?[]const u8,
    app_id: []const u8,
) !LinuxPaths {
    if (app_id.len == 0 or hasControlChar(app_id) or std.mem.indexOfAny(u8, app_id, "/\\") != null)
        return error.InvalidParameter;
    const base = if (xdg_config_home) |v|
        (if (v.len > 0) v else null)
    else
        null;
    const dir = if (base) |cfg|
        try std.fmt.allocPrint(allocator, "{s}/autostart", .{cfg})
    else if (home_dir) |home| blk: {
        if (home.len == 0) return error.NativeCallFailed;
        break :blk try std.fmt.allocPrint(allocator, "{s}/.config/autostart", .{home});
    } else return error.NativeCallFailed;
    errdefer allocator.free(dir);
    const file = try std.fmt.allocPrint(allocator, "{s}/{s}.desktop", .{ dir, app_id });
    return .{ .dir = dir, .file = file };
}

fn formatLinuxDesktopEntry(allocator: std.mem.Allocator, app_name: []const u8, exe_path: []const u8) ![]u8 {
    if (exe_path.len == 0 or hasControlChar(exe_path)) return error.InvalidParameter;
    const safe_name = if (app_name.len > 0 and !hasControlChar(app_name)) app_name else "Craft App";

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "[Desktop Entry]\nType=Application\nVersion=1.0\nName=");
    try out.appendSlice(allocator, safe_name);
    try out.appendSlice(allocator, "\nExec=\"");
    for (exe_path) |ch| {
        switch (ch) {
            '\\', '"', '`', '$' => {
                try out.append(allocator, '\\');
                try out.append(allocator, ch);
            },
            '%' => try out.appendSlice(allocator, "%%"),
            else => try out.append(allocator, ch),
        }
    }
    try out.appendSlice(allocator, "\"\nX-GNOME-Autostart-enabled=true\n");
    return out.toOwnedSlice(allocator);
}

fn isLinuxDesktopEntryEnabled(content: []const u8) bool {
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (std.mem.eql(u8, line, "Hidden=true")) return false;
        if (std.mem.eql(u8, line, "X-GNOME-Autostart-enabled=false")) return false;
    }
    return true;
}

fn formatWindowsRunValue(allocator: std.mem.Allocator, exe_path: []const u8) ![]u8 {
    if (exe_path.len == 0 or hasControlChar(exe_path) or std.mem.indexOfScalar(u8, exe_path, '"') != null)
        return error.InvalidParameter;
    return std.fmt.allocPrint(allocator, "\"{s}\"", .{exe_path});
}

const win_reg = if (builtin.os.tag == .windows) struct {
    const HKEY = *anyopaque;
    const DWORD = u32;
    const LONG = i32;
    const LPCWSTR = [*:0]const u16;
    const HKEY_CURRENT_USER: HKEY = @ptrFromInt(0x80000001);
    const KEY_QUERY_VALUE: DWORD = 0x0001;
    const KEY_SET_VALUE: DWORD = 0x0002;
    const REG_SZ: DWORD = 1;
    const REG_EXPAND_SZ: DWORD = 2;
    const ERROR_SUCCESS: LONG = 0;
    const ERROR_FILE_NOT_FOUND: LONG = 2;

    extern "advapi32" fn RegCreateKeyExW(
        hKey: HKEY,
        lpSubKey: LPCWSTR,
        Reserved: DWORD,
        lpClass: ?LPCWSTR,
        dwOptions: DWORD,
        samDesired: DWORD,
        lpSecurityAttributes: ?*anyopaque,
        phkResult: *?HKEY,
        lpdwDisposition: ?*DWORD,
    ) callconv(.c) LONG;
    extern "advapi32" fn RegOpenKeyExW(
        hKey: HKEY,
        lpSubKey: LPCWSTR,
        ulOptions: DWORD,
        samDesired: DWORD,
        phkResult: *?HKEY,
    ) callconv(.c) LONG;
    extern "advapi32" fn RegSetValueExW(
        hKey: HKEY,
        lpValueName: ?LPCWSTR,
        Reserved: DWORD,
        dwType: DWORD,
        lpData: [*]const u8,
        cbData: DWORD,
    ) callconv(.c) LONG;
    extern "advapi32" fn RegDeleteValueW(hKey: HKEY, lpValueName: ?LPCWSTR) callconv(.c) LONG;
    extern "advapi32" fn RegQueryValueExW(
        hKey: HKEY,
        lpValueName: ?LPCWSTR,
        lpReserved: ?*DWORD,
        lpType: ?*DWORD,
        lpData: ?[*]u8,
        lpcbData: ?*DWORD,
    ) callconv(.c) LONG;
    extern "advapi32" fn RegCloseKey(hKey: HKEY) callconv(.c) LONG;

    const run_subkey_utf8 = "Software\\Microsoft\\Windows\\CurrentVersion\\Run";
} else struct {};

fn linuxGetenvSlice(name: [*:0]const u8) ?[]const u8 {
    if (comptime builtin.os.tag != .linux) return null;
    const raw = std.c.getenv(name) orelse return null;
    return std.mem.span(raw);
}

/// Bridge that toggles whether the running app starts automatically
/// when the user logs in.
pub const AutoLaunchBridge = struct {
    allocator: std.mem.Allocator,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{ .allocator = allocator };
    }

    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.enable)) {
            try self.enable(data);
        } else if (std.mem.eql(u8, action, A.disable)) {
            try self.disable();
        } else if (std.mem.eql(u8, action, A.is_enabled)) {
            try self.isEnabled();
        } else {
            return BridgeError.UnknownAction;
        }
    }

    fn enable(self: *Self, _: []const u8) !void {
        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const SMAppService = macos.getClass("SMAppService");
            if (@intFromPtr(SMAppService) == 0) {
                bridge_error.sendResultToJS(self.allocator, "enable", "{\"ok\":false,\"reason\":\"SMAppService unavailable (macOS < 13)\"}");
                return;
            }
            const service = macos.msgSend0(SMAppService, "mainAppService");
            const Fn = *const fn (macos.objc.id, macos.objc.SEL, ?*anyopaque) callconv(.c) bool;
            const f: Fn = @ptrCast(&macos.objc.objc_msgSend);
            const ok = f(service, macos.sel("registerAndReturnError:"), null);
            bridge_error.sendResultToJS(self.allocator, "enable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        if (comptime builtin.os.tag == .linux) {
            const ok = self.enableLinux() catch false;
            bridge_error.sendResultToJS(self.allocator, "enable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        if (comptime builtin.os.tag == .windows) {
            const ok = self.enableWindows() catch false;
            bridge_error.sendResultToJS(self.allocator, "enable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        bridge_error.sendResultToJS(self.allocator, "enable", "{\"ok\":false,\"reason\":\"not supported on this OS\"}");
    }

    fn disable(self: *Self) !void {
        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const SMAppService = macos.getClass("SMAppService");
            if (@intFromPtr(SMAppService) == 0) {
                bridge_error.sendResultToJS(self.allocator, "disable", "{\"ok\":false}");
                return;
            }
            const service = macos.msgSend0(SMAppService, "mainAppService");
            const Fn = *const fn (macos.objc.id, macos.objc.SEL, ?*anyopaque) callconv(.c) bool;
            const f: Fn = @ptrCast(&macos.objc.objc_msgSend);
            const ok = f(service, macos.sel("unregisterAndReturnError:"), null);
            bridge_error.sendResultToJS(self.allocator, "disable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        if (comptime builtin.os.tag == .linux) {
            const ok = self.disableLinux() catch false;
            bridge_error.sendResultToJS(self.allocator, "disable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        if (comptime builtin.os.tag == .windows) {
            const ok = self.disableWindows() catch false;
            bridge_error.sendResultToJS(self.allocator, "disable", if (ok) "{\"ok\":true}" else "{\"ok\":false}");
            return;
        }
        bridge_error.sendResultToJS(self.allocator, "disable", "{\"ok\":false}");
    }

    fn isEnabled(self: *Self) !void {
        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const SMAppService = macos.getClass("SMAppService");
            if (@intFromPtr(SMAppService) == 0) {
                bridge_error.sendResultToJS(self.allocator, "isEnabled", "{\"value\":false}");
                return;
            }
            const service = macos.msgSend0(SMAppService, "mainAppService");
            const Fn = *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) c_long;
            const f: Fn = @ptrCast(&macos.objc.objc_msgSend);
            const status = f(service, macos.sel("status"));
            const enabled = status == 1;

            var buf: [64]u8 = undefined;
            const json = std.fmt.bufPrint(&buf, "{{\"value\":{s},\"status\":{d}}}", .{
                if (enabled) "true" else "false", status,
            }) catch return;
            bridge_error.sendResultToJS(self.allocator, "isEnabled", json);
            return;
        }
        if (comptime builtin.os.tag == .linux) {
            const enabled = self.isEnabledLinux() catch false;
            bridge_error.sendResultToJS(self.allocator, "isEnabled", if (enabled) "{\"value\":true}" else "{\"value\":false}");
            return;
        }
        if (comptime builtin.os.tag == .windows) {
            const enabled = self.isEnabledWindows() catch false;
            bridge_error.sendResultToJS(self.allocator, "isEnabled", if (enabled) "{\"value\":true}" else "{\"value\":false}");
            return;
        }
        bridge_error.sendResultToJS(self.allocator, "isEnabled", "{\"value\":false}");
    }

    fn enableLinux(self: *Self) !bool {
        if (comptime builtin.os.tag != .linux) return false;
        const io = io_context.get();
        const exe = try std.process.executablePathAlloc(io, self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);
        var paths = try formatLinuxAutostartPaths(
            self.allocator,
            linuxGetenvSlice("XDG_CONFIG_HOME"),
            linuxGetenvSlice("HOME"),
            app_id,
        );
        defer paths.deinit(self.allocator);
        const entry = try formatLinuxDesktopEntry(self.allocator, std.fs.path.basename(exe), exe);
        defer self.allocator.free(entry);

        const cwd = std.Io.Dir.cwd();
        try cwd.createDirPath(io, paths.dir);
        const tmp_path = try std.fmt.allocPrint(self.allocator, "{s}.tmp", .{paths.file});
        defer self.allocator.free(tmp_path);
        const file = try cwd.createFile(io, tmp_path, .{});
        errdefer cwd.deleteFile(io, tmp_path) catch {};
        {
            defer file.close(io);
            try file.writeStreamingAll(io, entry);
        }
        try std.Io.Dir.rename(cwd, tmp_path, cwd, paths.file, io);
        return true;
    }

    fn disableLinux(self: *Self) !bool {
        if (comptime builtin.os.tag != .linux) return false;
        const io = io_context.get();
        const exe = try std.process.executablePathAlloc(io, self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);
        var paths = try formatLinuxAutostartPaths(
            self.allocator,
            linuxGetenvSlice("XDG_CONFIG_HOME"),
            linuxGetenvSlice("HOME"),
            app_id,
        );
        defer paths.deinit(self.allocator);
        std.Io.Dir.cwd().deleteFile(io, paths.file) catch |err| switch (err) {
            error.FileNotFound => return true,
            else => return err,
        };
        return true;
    }

    fn isEnabledLinux(self: *Self) !bool {
        if (comptime builtin.os.tag != .linux) return false;
        const io = io_context.get();
        const exe = try std.process.executablePathAlloc(io, self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);
        var paths = try formatLinuxAutostartPaths(
            self.allocator,
            linuxGetenvSlice("XDG_CONFIG_HOME"),
            linuxGetenvSlice("HOME"),
            app_id,
        );
        defer paths.deinit(self.allocator);
        const content = std.Io.Dir.cwd().readFileAlloc(io, paths.file, self.allocator, .limited(16 * 1024)) catch |err| switch (err) {
            error.FileNotFound => return false,
            else => return err,
        };
        defer self.allocator.free(content);
        return isLinuxDesktopEntryEnabled(content);
    }

    fn enableWindows(self: *Self) !bool {
        if (comptime builtin.os.tag != .windows) return false;
        const exe = try std.process.executablePathAlloc(io_context.get(), self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);
        const run_value = try formatWindowsRunValue(self.allocator, exe);
        defer self.allocator.free(run_value);

        const subkey_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, win_reg.run_subkey_utf8);
        defer self.allocator.free(subkey_w);
        const name_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, app_id);
        defer self.allocator.free(name_w);
        const value_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, run_value);
        defer self.allocator.free(value_w);

        var hkey: ?win_reg.HKEY = null;
        if (win_reg.RegCreateKeyExW(
            win_reg.HKEY_CURRENT_USER,
            subkey_w.ptr,
            0,
            null,
            0,
            win_reg.KEY_SET_VALUE,
            null,
            &hkey,
            null,
        ) != win_reg.ERROR_SUCCESS or hkey == null) return false;
        defer _ = win_reg.RegCloseKey(hkey.?);

        const byte_len: win_reg.DWORD = @intCast((value_w.len + 1) * @sizeOf(u16));
        return win_reg.RegSetValueExW(
            hkey.?,
            name_w.ptr,
            0,
            win_reg.REG_SZ,
            @ptrCast(value_w.ptr),
            byte_len,
        ) == win_reg.ERROR_SUCCESS;
    }

    fn disableWindows(self: *Self) !bool {
        if (comptime builtin.os.tag != .windows) return false;
        const exe = try std.process.executablePathAlloc(io_context.get(), self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);

        const subkey_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, win_reg.run_subkey_utf8);
        defer self.allocator.free(subkey_w);
        const name_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, app_id);
        defer self.allocator.free(name_w);

        var hkey: ?win_reg.HKEY = null;
        const open_res = win_reg.RegOpenKeyExW(
            win_reg.HKEY_CURRENT_USER,
            subkey_w.ptr,
            0,
            win_reg.KEY_SET_VALUE,
            &hkey,
        );
        if (open_res == win_reg.ERROR_FILE_NOT_FOUND) return true;
        if (open_res != win_reg.ERROR_SUCCESS or hkey == null) return false;
        defer _ = win_reg.RegCloseKey(hkey.?);

        const del_res = win_reg.RegDeleteValueW(hkey.?, name_w.ptr);
        return del_res == win_reg.ERROR_SUCCESS or del_res == win_reg.ERROR_FILE_NOT_FOUND;
    }

    fn isEnabledWindows(self: *Self) !bool {
        if (comptime builtin.os.tag != .windows) return false;
        const exe = try std.process.executablePathAlloc(io_context.get(), self.allocator);
        defer self.allocator.free(exe);
        const app_id = try desktop_deep_link.applicationId(self.allocator, exe);
        defer self.allocator.free(app_id);

        const subkey_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, win_reg.run_subkey_utf8);
        defer self.allocator.free(subkey_w);
        const name_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, app_id);
        defer self.allocator.free(name_w);

        var hkey: ?win_reg.HKEY = null;
        if (win_reg.RegOpenKeyExW(
            win_reg.HKEY_CURRENT_USER,
            subkey_w.ptr,
            0,
            win_reg.KEY_QUERY_VALUE,
            &hkey,
        ) != win_reg.ERROR_SUCCESS or hkey == null) return false;
        defer _ = win_reg.RegCloseKey(hkey.?);

        var val_type: win_reg.DWORD = 0;
        var val_bytes: win_reg.DWORD = 0;
        if (win_reg.RegQueryValueExW(
            hkey.?,
            name_w.ptr,
            null,
            &val_type,
            null,
            &val_bytes,
        ) != win_reg.ERROR_SUCCESS) return false;
        return (val_type == win_reg.REG_SZ or val_type == win_reg.REG_EXPAND_SZ) and val_bytes >= 2;
    }
};

test "Linux XDG autostart paths and desktop entries escape safely" {
    const alloc = std.testing.allocator;
    var xdg = try formatLinuxAutostartPaths(alloc, "/tmp/cfg", "/home/u", "com.craft.app1234");
    defer xdg.deinit(alloc);
    try std.testing.expectEqualStrings("/tmp/cfg/autostart", xdg.dir);
    try std.testing.expectEqualStrings("/tmp/cfg/autostart/com.craft.app1234.desktop", xdg.file);

    var fallback = try formatLinuxAutostartPaths(alloc, "", "/home/u", "com.craft.app1234");
    defer fallback.deinit(alloc);
    try std.testing.expectEqualStrings("/home/u/.config/autostart/com.craft.app1234.desktop", fallback.file);

    try std.testing.expectError(error.InvalidParameter, formatLinuxAutostartPaths(alloc, "/tmp/cfg", "/home/u", "../bad"));

    const desktop = try formatLinuxDesktopEntry(alloc, "Postline", "/opt/post$line/app %u \"1\"");
    defer alloc.free(desktop);
    try std.testing.expect(std.mem.indexOf(u8, desktop, "Name=Postline\n") != null);
    try std.testing.expect(std.mem.indexOf(u8, desktop, "Exec=\"/opt/post\\$line/app %%u \\\"1\\\"\"\n") != null);
    try std.testing.expect(isLinuxDesktopEntryEnabled(desktop));
    try std.testing.expect(!isLinuxDesktopEntryEnabled("[Desktop Entry]\nHidden=true\n"));
    try std.testing.expect(!isLinuxDesktopEntryEnabled("[Desktop Entry]\nX-GNOME-Autostart-enabled=false\n"));
    try std.testing.expectError(error.InvalidParameter, formatLinuxDesktopEntry(alloc, "App", "/bad\npath"));
}

test "Windows Run registry value quotes path and rejects injection" {
    const alloc = std.testing.allocator;
    const quoted = try formatWindowsRunValue(alloc, "C:\\Program Files\\Postline\\craft.exe");
    defer alloc.free(quoted);
    try std.testing.expectEqualStrings("\"C:\\Program Files\\Postline\\craft.exe\"", quoted);
    try std.testing.expectError(error.InvalidParameter, formatWindowsRunValue(alloc, "C:\\bad\"path\\craft.exe"));
    try std.testing.expectError(error.InvalidParameter, formatWindowsRunValue(alloc, "C:\\bad\npath\\craft.exe"));
}
