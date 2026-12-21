//! File-backed preference store for Linux and Windows (`window.craft.prefs`).
//!
//! Stores typed scalar entries (`string`, `int`, `float`, `boolean`) as an
//! atomic JSON file under the platform's per-user config directory:
//!   - Linux: `$XDG_CONFIG_HOME/<appId>/prefs.json` (fallback `$HOME/.config/<appId>/prefs.json`)
//!   - Windows: `%APPDATA%\<appId>\prefs.json` (fallback `%LOCALAPPDATA%\<appId>\prefs.json`)
//!
//! Explicit type tags (`"s"`, `"i"`, `"n"`, `"b"`) preserve exact scalar types
//! across disk round-trips (for example distinguishing `1`, `1.0`, `true`, and
//! `"1"`), and externally edited non-scalar or oversized values are reported as
//! `prefs.Read.foreign` instead of being silently coerced or dropped.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const desktop_deep_link = @import("desktop_deep_link.zig");
const prefs = @import("prefs.zig");

fn currentIo() std.Io {
    if (comptime builtin.is_test) return std.testing.io;
    return @import("io_context.zig").get();
}

const max_store_bytes: usize = 4 * 1024 * 1024;
const max_foreign_type_len: usize = 32;

const StoredValue = union(enum) {
    string: []u8,
    int: i64,
    float: f64,
    boolean: bool,
    foreign: prefs.Foreign,

    fn deinit(self: StoredValue, allocator: std.mem.Allocator) void {
        switch (self) {
            .string => |s| allocator.free(s),
            else => {},
        }
    }
};

pub const StoragePaths = struct {
    dir: []u8,
    file: []u8,

    pub fn deinit(self: *StoragePaths, allocator: std.mem.Allocator) void {
        allocator.free(self.dir);
        allocator.free(self.file);
    }
};

fn isSafePathComponent(s: []const u8) bool {
    if (s.len == 0) return false;
    for (s) |ch| {
        if (ch < 0x20 or ch == 0x7f or ch == '/' or ch == '\\') return false;
    }
    return true;
}

fn nonEmptyNoCtrl(opt: ?[]const u8) ?[]const u8 {
    const value = opt orelse return null;
    if (value.len == 0) return null;
    for (value) |ch| {
        if (ch < 0x20 or ch == 0x7f) return null;
    }
    return value;
}

pub fn formatLinuxPaths(
    allocator: std.mem.Allocator,
    xdg_config_home: ?[]const u8,
    home_dir: ?[]const u8,
    app_id: []const u8,
) !StoragePaths {
    if (!isSafePathComponent(app_id)) return error.InvalidAppId;
    const dir = if (nonEmptyNoCtrl(xdg_config_home)) |cfg| blk: {
        const clean = std.mem.trimEnd(u8, cfg, "/");
        if (clean.len == 0) return error.MissingConfigDir;
        break :blk try std.fmt.allocPrint(allocator, "{s}/{s}", .{ clean, app_id });
    } else if (nonEmptyNoCtrl(home_dir)) |home| blk: {
        const clean = std.mem.trimEnd(u8, home, "/");
        if (clean.len == 0) return error.MissingConfigDir;
        break :blk try std.fmt.allocPrint(allocator, "{s}/.config/{s}", .{ clean, app_id });
    } else return error.MissingConfigDir;
    errdefer allocator.free(dir);
    const file = try std.fmt.allocPrint(allocator, "{s}/prefs.json", .{dir});
    return .{ .dir = dir, .file = file };
}

pub fn formatWindowsPaths(
    allocator: std.mem.Allocator,
    appdata: ?[]const u8,
    local_appdata: ?[]const u8,
    userprofile: ?[]const u8,
    app_id: []const u8,
) !StoragePaths {
    if (!isSafePathComponent(app_id)) return error.InvalidAppId;
    const dir = if (nonEmptyNoCtrl(appdata)) |roaming| blk: {
        const clean = std.mem.trimEnd(u8, roaming, "\\/");
        if (clean.len == 0) return error.MissingConfigDir;
        break :blk try std.fmt.allocPrint(allocator, "{s}\\{s}", .{ clean, app_id });
    } else if (nonEmptyNoCtrl(local_appdata)) |local| blk: {
        const clean = std.mem.trimEnd(u8, local, "\\/");
        if (clean.len == 0) return error.MissingConfigDir;
        break :blk try std.fmt.allocPrint(allocator, "{s}\\{s}", .{ clean, app_id });
    } else if (nonEmptyNoCtrl(userprofile)) |profile| blk: {
        const clean = std.mem.trimEnd(u8, profile, "\\/");
        if (clean.len == 0) return error.MissingConfigDir;
        break :blk try std.fmt.allocPrint(allocator, "{s}\\AppData\\Roaming\\{s}", .{ clean, app_id });
    } else return error.MissingConfigDir;
    errdefer allocator.free(dir);
    const file = try std.fmt.allocPrint(allocator, "{s}\\prefs.json", .{dir});
    return .{ .dir = dir, .file = file };
}

fn envSlice(name: [*:0]const u8) ?[]const u8 {
    const raw = std.c.getenv(name) orelse return null;
    const slice = std.mem.span(raw);
    return if (slice.len > 0) slice else null;
}

fn resolveDefaultPaths(allocator: std.mem.Allocator) !StoragePaths {
    const io = currentIo();
    const exe = try std.process.executablePathAlloc(io, allocator);
    defer allocator.free(exe);
    const app_id = try desktop_deep_link.applicationId(allocator, exe);
    defer allocator.free(app_id);

    return switch (comptime builtin.os.tag) {
        .windows => formatWindowsPaths(
            allocator,
            envSlice("APPDATA"),
            envSlice("LOCALAPPDATA"),
            envSlice("USERPROFILE"),
            app_id,
        ),
        else => formatLinuxPaths(
            allocator,
            envSlice("XDG_CONFIG_HOME"),
            envSlice("HOME"),
            app_id,
        ),
    };
}

var tmp_seq: std.atomic.Value(u64) = .init(0);

pub const Backend = struct {
    allocator: std.mem.Allocator,
    dir_path: ?[]u8 = null,
    file_path: ?[]u8 = null,
    explicit_paths: bool = false,
    loaded: bool = false,
    entries: std.StringHashMapUnmanaged(StoredValue) = .empty,

    pub fn init(allocator: std.mem.Allocator) Backend {
        return .{ .allocator = allocator };
    }

    pub fn initPath(allocator: std.mem.Allocator, dir: []const u8, file: []const u8) !Backend {
        const dir_copy = try allocator.dupe(u8, dir);
        errdefer allocator.free(dir_copy);
        const file_copy = try allocator.dupe(u8, file);
        return .{
            .allocator = allocator,
            .dir_path = dir_copy,
            .file_path = file_copy,
            .explicit_paths = true,
        };
    }

    pub fn deinit(self: *Backend) void {
        self.clearEntries();
        if (self.dir_path) |d| self.allocator.free(d);
        if (self.file_path) |f| self.allocator.free(f);
        self.dir_path = null;
        self.file_path = null;
        self.loaded = false;
    }

    fn clearEntries(self: *Backend) void {
        var it = self.entries.iterator();
        while (it.next()) |kv| {
            self.allocator.free(kv.key_ptr.*);
            kv.value_ptr.deinit(self.allocator);
        }
        self.entries.deinit(self.allocator);
        self.entries = .empty;
    }

    pub fn backend(self: *Backend) prefs.Backend {
        return .{ .ctx = self, .vtable = &vtable };
    }

    /// Return the resolved file path used as the domain identifier for `prefs:info`.
    pub fn domainName(self: *Backend, allocator: std.mem.Allocator) ![]u8 {
        try self.ensurePaths();
        return allocator.dupe(u8, self.file_path.?);
    }

    fn ensurePaths(self: *Backend) prefs.Error!void {
        if (self.file_path != null and self.dir_path != null) return;
        var resolved = resolveDefaultPaths(self.allocator) catch |err| return switch (err) {
            error.OutOfMemory => prefs.Error.OutOfMemory,
            else => prefs.Error.BackendFailure,
        };
        errdefer resolved.deinit(self.allocator);
        self.dir_path = resolved.dir;
        self.file_path = resolved.file;
    }

    fn ensureLoaded(self: *Backend) prefs.Error!void {
        try self.ensurePaths();
        if (self.loaded) return;

        const io = currentIo();
        const bytes = std.Io.Dir.cwd().readFileAlloc(
            io,
            self.file_path.?,
            self.allocator,
            .limited(max_store_bytes),
        ) catch |err| switch (err) {
            error.FileNotFound => {
                self.loaded = true;
                return;
            },
            error.OutOfMemory => return prefs.Error.OutOfMemory,
            else => return prefs.Error.BackendFailure,
        };
        defer self.allocator.free(bytes);

        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, bytes, .{}) catch {
            return prefs.Error.BackendFailure;
        };
        defer parsed.deinit();

        if (parsed.value != .object) return prefs.Error.BackendFailure;
        const entries_val = parsed.value.object.get("entries") orelse {
            self.loaded = true;
            return;
        };
        if (entries_val != .object) return prefs.Error.BackendFailure;

        var it = entries_val.object.iterator();
        while (it.next()) |kv| {
            const stored = try decodeJsonEntry(self.allocator, kv.value_ptr.*);
            errdefer stored.deinit(self.allocator);
            try self.putOwned(kv.key_ptr.*, stored);
        }
        self.loaded = true;
    }

    fn putOwned(self: *Backend, key: []const u8, value: StoredValue) prefs.Error!void {
        if (self.entries.getPtr(key)) |slot| {
            slot.deinit(self.allocator);
            slot.* = value;
            return;
        }
        const key_copy = self.allocator.dupe(u8, key) catch return prefs.Error.OutOfMemory;
        errdefer self.allocator.free(key_copy);
        self.entries.put(self.allocator, key_copy, value) catch return prefs.Error.OutOfMemory;
    }

    const vtable = prefs.Backend.VTable{
        .get = getImpl,
        .set = setImpl,
        .remove = removeImpl,
        .keys = keysImpl,
        .sync = syncImpl,
    };

    fn self_(ctx: *anyopaque) *Backend {
        return @ptrCast(@alignCast(ctx));
    }

    fn getImpl(ctx: *anyopaque, gpa: std.mem.Allocator, full_key: []const u8) prefs.Error!prefs.Read {
        const me = self_(ctx);
        try me.ensureLoaded();
        const stored = me.entries.get(full_key) orelse return .absent;
        return switch (stored) {
            .string => |s| .{ .value = .{ .string = gpa.dupe(u8, s) catch return prefs.Error.OutOfMemory } },
            .int => |i| .{ .value = .{ .int = i } },
            .float => |f| .{ .value = .{ .float = f } },
            .boolean => |b| .{ .value = .{ .boolean = b } },
            .foreign => |f| .{ .foreign = f },
        };
    }

    fn setImpl(ctx: *anyopaque, full_key: []const u8, value: prefs.Value) prefs.Error!void {
        const me = self_(ctx);
        try me.ensureLoaded();
        const stored: StoredValue = switch (value) {
            .string => |s| .{ .string = me.allocator.dupe(u8, s) catch return prefs.Error.OutOfMemory },
            .int => |i| .{ .int = i },
            .float => |f| .{ .float = f },
            .boolean => |b| .{ .boolean = b },
        };
        errdefer stored.deinit(me.allocator);
        try me.putOwned(full_key, stored);
    }

    fn removeImpl(ctx: *anyopaque, full_key: []const u8) prefs.Error!bool {
        const me = self_(ctx);
        try me.ensureLoaded();
        const kv = me.entries.fetchRemove(full_key) orelse return false;
        me.allocator.free(kv.key);
        kv.value.deinit(me.allocator);
        return true;
    }

    fn keysImpl(ctx: *anyopaque, gpa: std.mem.Allocator) prefs.Error![][]u8 {
        const me = self_(ctx);
        try me.ensureLoaded();

        var out: std.ArrayListUnmanaged([]u8) = .empty;
        errdefer {
            for (out.items) |k| gpa.free(k);
            out.deinit(gpa);
        }
        var it = me.entries.keyIterator();
        while (it.next()) |key_ptr| {
            const copy = gpa.dupe(u8, key_ptr.*) catch return prefs.Error.OutOfMemory;
            out.append(gpa, copy) catch {
                gpa.free(copy);
                return prefs.Error.OutOfMemory;
            };
        }
        return out.toOwnedSlice(gpa) catch prefs.Error.OutOfMemory;
    }

    fn syncImpl(ctx: *anyopaque) prefs.Error!void {
        const me = self_(ctx);
        try me.ensurePaths();

        const encoded = try me.serializeJson();
        defer me.allocator.free(encoded);

        const io = currentIo();
        const cwd = std.Io.Dir.cwd();
        cwd.createDirPath(io, me.dir_path.?) catch return prefs.Error.BackendFailure;

        const seq = tmp_seq.fetchAdd(1, .monotonic);
        const tmp_path = std.fmt.allocPrint(me.allocator, "{s}.tmp.{d}", .{ me.file_path.?, seq }) catch
            return prefs.Error.OutOfMemory;
        defer me.allocator.free(tmp_path);

        const create_flags: std.Io.Dir.CreateFileOptions = if (comptime builtin.os.tag == .windows)
            .{ .exclusive = true }
        else
            .{ .exclusive = true, .permissions = .fromMode(0o600) };

        const file = cwd.createFile(io, tmp_path, create_flags) catch return prefs.Error.BackendFailure;
        errdefer cwd.deleteFile(io, tmp_path) catch {};
        {
            defer file.close(io);
            file.writeStreamingAll(io, encoded) catch return prefs.Error.BackendFailure;
        }
        std.Io.Dir.rename(cwd, tmp_path, cwd, me.file_path.?, io) catch return prefs.Error.BackendFailure;
    }

    fn serializeJson(self: *const Backend) prefs.Error![]u8 {
        var keys_list: std.ArrayListUnmanaged([]const u8) = .empty;
        defer keys_list.deinit(self.allocator);

        var key_it = self.entries.keyIterator();
        while (key_it.next()) |k| {
            keys_list.append(self.allocator, k.*) catch return prefs.Error.OutOfMemory;
        }
        std.mem.sort([]const u8, keys_list.items, {}, struct {
            fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                return std.mem.order(u8, a, b) == .lt;
            }
        }.lessThan);

        var out: std.ArrayListUnmanaged(u8) = .empty;
        errdefer out.deinit(self.allocator);

        out.appendSlice(self.allocator, "{\"version\":1,\"entries\":{") catch return prefs.Error.OutOfMemory;
        var first = true;
        for (keys_list.items) |key| {
            const val = self.entries.get(key) orelse continue;
            // Never overwrite externally written foreign placeholders with fake scalar types.
            if (val == .foreign) continue;
            if (!first) out.append(self.allocator, ',') catch return prefs.Error.OutOfMemory;
            first = false;
            out.append(self.allocator, '"') catch return prefs.Error.OutOfMemory;
            bridge_error.appendJsonEscaped(self.allocator, &out, key) catch return prefs.Error.OutOfMemory;
            out.appendSlice(self.allocator, "\":") catch return prefs.Error.OutOfMemory;
            switch (val) {
                .string => |s| {
                    out.appendSlice(self.allocator, "{\"t\":\"s\",\"v\":\"") catch return prefs.Error.OutOfMemory;
                    bridge_error.appendJsonEscaped(self.allocator, &out, s) catch return prefs.Error.OutOfMemory;
                    out.appendSlice(self.allocator, "\"}") catch return prefs.Error.OutOfMemory;
                },
                .int => |i| {
                    out.print(self.allocator, "{{\"t\":\"i\",\"v\":{d}}}", .{i}) catch return prefs.Error.OutOfMemory;
                },
                .float => |f| {
                    out.print(self.allocator, "{{\"t\":\"n\",\"v\":{d}}}", .{f}) catch return prefs.Error.OutOfMemory;
                },
                .boolean => |b| {
                    out.appendSlice(self.allocator, if (b) "{\"t\":\"b\",\"v\":true}" else "{\"t\":\"b\",\"v\":false}") catch
                        return prefs.Error.OutOfMemory;
                },
                .foreign => unreachable,
            }
        }
        out.appendSlice(self.allocator, "}}\n") catch return prefs.Error.OutOfMemory;
        return out.toOwnedSlice(self.allocator) catch prefs.Error.OutOfMemory;
    }
};

fn decodeJsonEntry(allocator: std.mem.Allocator, value: std.json.Value) prefs.Error!StoredValue {
    if (value != .object) {
        return .{ .foreign = .{ .cf_type = jsonTypeName(value) } };
    }
    const tag_val = value.object.get("t") orelse return .{ .foreign = .{ .cf_type = "JSONObject" } };
    const payload = value.object.get("v") orelse return .{ .foreign = .{ .cf_type = "JSONObject" } };
    if (tag_val != .string) return .{ .foreign = .{ .cf_type = "JSONObject" } };
    const tag = tag_val.string;

    if (std.mem.eql(u8, tag, "s")) {
        if (payload != .string) return .{ .foreign = .{ .cf_type = jsonTypeName(payload) } };
        if (payload.string.len > prefs.max_value_bytes) {
            return .{ .foreign = .{ .cf_type = "JSONString", .bytes = payload.string.len } };
        }
        return .{ .string = allocator.dupe(u8, payload.string) catch return prefs.Error.OutOfMemory };
    }
    if (std.mem.eql(u8, tag, "i")) {
        if (payload != .integer) return .{ .foreign = .{ .cf_type = jsonTypeName(payload) } };
        return .{ .int = payload.integer };
    }
    if (std.mem.eql(u8, tag, "n")) {
        return switch (payload) {
            .float => |f| if (std.math.isFinite(f)) .{ .float = f } else .{ .foreign = .{ .cf_type = "JSONNumber" } },
            .integer => |i| .{ .float = @floatFromInt(i) },
            else => .{ .foreign = .{ .cf_type = jsonTypeName(payload) } },
        };
    }
    if (std.mem.eql(u8, tag, "b")) {
        if (payload != .bool) return .{ .foreign = .{ .cf_type = jsonTypeName(payload) } };
        return .{ .boolean = payload.bool };
    }
    return .{ .foreign = .{ .cf_type = "JSONObject" } };
}

fn jsonTypeName(value: std.json.Value) []const u8 {
    return switch (value) {
        .null => "JSONNull",
        .bool => "JSONBoolean",
        .integer, .float, .number_string => "JSONNumber",
        .string => "JSONString",
        .array => "JSONArray",
        .object => "JSONObject",
    };
}

// =============================================================================
// Tests
// =============================================================================

const testing = std.testing;

const TestScratch = struct {
    tmp: testing.TmpDir,
    dir_path: []u8,
    file_path: []u8,

    fn init() !TestScratch {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        const dir_path = try std.fmt.allocPrint(testing.allocator, ".zig-cache/tmp/{s}/app", .{tmp.sub_path});
        errdefer testing.allocator.free(dir_path);
        const file_path = try std.fmt.allocPrint(testing.allocator, "{s}/prefs.json", .{dir_path});
        return .{ .tmp = tmp, .dir_path = dir_path, .file_path = file_path };
    }

    fn deinit(self: *TestScratch) void {
        testing.allocator.free(self.file_path);
        testing.allocator.free(self.dir_path);
        self.tmp.cleanup();
    }
};

test "formatLinuxPaths and formatWindowsPaths resolve XDG and AppData fallbacks (#396)" {
    var linux_xdg = try formatLinuxPaths(testing.allocator, "/home/u/.cfg/", "/home/u", "postline");
    defer linux_xdg.deinit(testing.allocator);
    try testing.expectEqualStrings("/home/u/.cfg/postline", linux_xdg.dir);
    try testing.expectEqualStrings("/home/u/.cfg/postline/prefs.json", linux_xdg.file);

    var linux_home = try formatLinuxPaths(testing.allocator, null, "/home/u/", "postline");
    defer linux_home.deinit(testing.allocator);
    try testing.expectEqualStrings("/home/u/.config/postline/prefs.json", linux_home.file);

    var win_roaming = try formatWindowsPaths(testing.allocator, "C:\\Users\\u\\AppData\\Roaming\\", null, null, "postline");
    defer win_roaming.deinit(testing.allocator);
    try testing.expectEqualStrings("C:\\Users\\u\\AppData\\Roaming\\postline\\prefs.json", win_roaming.file);

    var win_local = try formatWindowsPaths(testing.allocator, null, "C:\\Users\\u\\AppData\\Local", null, "postline");
    defer win_local.deinit(testing.allocator);
    try testing.expectEqualStrings("C:\\Users\\u\\AppData\\Local\\postline\\prefs.json", win_local.file);

    try testing.expectError(error.InvalidAppId, formatLinuxPaths(testing.allocator, "/tmp", null, "../escape"));
}

test "file backend persists faithful scalar types across reload and isolates craft prefix (#396)" {
    var scratch = try TestScratch.init();
    defer scratch.deinit();

    {
        var file_backend = try Backend.initPath(testing.allocator, scratch.dir_path, scratch.file_path);
        defer file_backend.deinit();
        const store = prefs.Store{ .backend = file_backend.backend() };

        try store.set("theme", .{ .string = "dark \"quote\"\nline2" });
        try store.set("count", .{ .int = 1 });
        try store.set("ratio", .{ .float = 1.0 });
        try store.set("enabled", .{ .boolean = true });

        // Overwriting across types frees old string cleanly.
        try store.set("mixed", .{ .string = "first" });
        try store.set("mixed", .{ .int = -42 });

        // External unprefixed entry stored directly in the backend must survive clear().
        try file_backend.backend().vtable.set(file_backend.backend().ctx, "other.app.flag", .{ .boolean = true });
        try file_backend.backend().vtable.sync(file_backend.backend().ctx);
    }

    // Reopen from disk with a brand-new backend instance.
    var reopened = try Backend.initPath(testing.allocator, scratch.dir_path, scratch.file_path);
    defer reopened.deinit();
    const store = prefs.Store{ .backend = reopened.backend() };

    const r_theme = try store.get(testing.allocator, "theme");
    defer testing.allocator.free(r_theme.value.string);
    try testing.expectEqualStrings("dark \"quote\"\nline2", r_theme.value.string);

    try testing.expectEqual(prefs.Read{ .value = .{ .int = 1 } }, try store.get(testing.allocator, "count"));
    try testing.expectEqual(prefs.Read{ .value = .{ .float = 1.0 } }, try store.get(testing.allocator, "ratio"));
    try testing.expectEqual(prefs.Read{ .value = .{ .boolean = true } }, try store.get(testing.allocator, "enabled"));
    try testing.expectEqual(prefs.Read{ .value = .{ .int = -42 } }, try store.get(testing.allocator, "mixed"));
    try testing.expectEqual(prefs.Read.absent, try store.get(testing.allocator, "missing"));

    const keys = try store.keys(testing.allocator);
    defer {
        for (keys) |k| testing.allocator.free(k);
        testing.allocator.free(keys);
    }
    try testing.expectEqual(@as(usize, 5), keys.len);
    try testing.expectEqualStrings("count", keys[0]);
    try testing.expectEqualStrings("enabled", keys[1]);
    try testing.expectEqualStrings("mixed", keys[2]);
    try testing.expectEqualStrings("ratio", keys[3]);
    try testing.expectEqualStrings("theme", keys[4]);

    try testing.expect(try store.remove("mixed"));
    try testing.expect(!(try store.remove("mixed")));
    try testing.expectEqual(@as(usize, 4), try store.clear(testing.allocator));

    // Unprefixed foreign entry survived clear().
    const other = try reopened.backend().vtable.get(reopened.backend().ctx, testing.allocator, "other.app.flag");
    try testing.expectEqual(prefs.Read{ .value = .{ .boolean = true } }, other);
}

test "file backend surfaces externally written non-scalars as foreign and refuses corrupt JSON (#396)" {
    var scratch = try TestScratch.init();
    defer scratch.deinit();

    try scratch.tmp.dir.createDirPath(testing.io, "app");
    try scratch.tmp.dir.writeFile(testing.io, .{
        .sub_path = "app/prefs.json",
        .data = "{\"version\":1,\"entries\":{\"craft.prefs.list\":[1,2,3]}}",
    });

    {
        var backend_inst = try Backend.initPath(testing.allocator, scratch.dir_path, scratch.file_path);
        defer backend_inst.deinit();
        const store = prefs.Store{ .backend = backend_inst.backend() };
        const read = try store.get(testing.allocator, "list");
        try testing.expect(read == .foreign);
        try testing.expectEqualStrings("JSONArray", read.foreign.cf_type);
    }

    try scratch.tmp.dir.writeFile(testing.io, .{
        .sub_path = "app/prefs.json",
        .data = "{not valid json",
    });

    var corrupt = try Backend.initPath(testing.allocator, scratch.dir_path, scratch.file_path);
    defer corrupt.deinit();
    const store = prefs.Store{ .backend = corrupt.backend() };
    try testing.expectError(prefs.Error.BackendFailure, store.get(testing.allocator, "list"));
}
