//! Unified desktop capability gating and filesystem scope enforcement.
//!
//! Packaged apps (`craft.json`) and explicit `--capabilities` invocations run
//! fail-closed: only safe core UI namespaces are enabled unless a privileged
//! capability (`fs`, `shell`, `appleScript`, `keychain`, `serial`,
//! `localServer`, `updater`, etc.) is explicitly declared.
const std = @import("std");
const builtin = @import("builtin");

pub const Capability = enum(u6) {
    fs,
    shell,
    apple_script,
    keychain,
    serial,
    local_server,
    updater,
    screen_capture,
    screen_sharing,
    clipboard,
    dialog,
    notification,
    shortcuts,
    bluetooth,
    location,
    biometric,
    audio,
    printing,
    speech,
    speech_recognition,
    vision,
    midi,
    coreml,
    continuity_camera,
    spotlight,
    bonjour,
    auto_launch,
    file_associations,
    tags,
    pdf,
    iap,
    handoff,
    crash_reporter,
    network,
    power,
    system,
    screen,
    permissions,
    service_menu,
    keystroke_tap,
};

pub const Mask = u64;
pub const all_mask: Mask = std.math.maxInt(Mask);
pub const core_only_mask: Mask = 0;

pub fn bit(cap: Capability) Mask {
    return @as(Mask, 1) << @backingInt(cap);
}

/// Safe core UI/runtime namespaces always available to trusted main-frame app code.
pub fn isCoreNamespace(ns: []const u8) bool {
    const core = std.StaticStringMap(void).initComptime(.{
        .{ "window", {} },
        .{ "app", {} },
        .{ "tray", {} },
        .{ "menu", {} },
        .{ "capabilities", {} },
        .{ "haptics", {} },
        .{ "timers", {} },
        .{ "log", {} },
        .{ "prefs", {} },
        .{ "nativeUI", {} },
        .{ "menubarCollapse", {} },
        .{ "touchbar", {} },
        .{ "dragOut", {} },
        .{ "focus", {} },
        .{ "fileDrop", {} },
        .{ "debug", {} },
    });
    return core.has(ns);
}

pub fn fromNamespace(ns: []const u8) ?Capability {
    const map = std.StaticStringMap(Capability).initComptime(.{
        .{ "fs", .fs },
        .{ "shell", .shell },
        .{ "appleScript", .apple_script },
        .{ "apple_script", .apple_script },
        .{ "keychain", .keychain },
        .{ "serial", .serial },
        .{ "localServer", .local_server },
        .{ "local_server", .local_server },
        .{ "updater", .updater },
        .{ "screenCapture", .screen_capture },
        .{ "screen_capture", .screen_capture },
        .{ "screenSharing", .screen_sharing },
        .{ "screen_sharing", .screen_sharing },
        .{ "clipboard", .clipboard },
        .{ "dialog", .dialog },
        .{ "notification", .notification },
        .{ "notifications", .notification },
        .{ "shortcuts", .shortcuts },
        .{ "bluetooth", .bluetooth },
        .{ "location", .location },
        .{ "biometric", .biometric },
        .{ "biometrics", .biometric },
        .{ "audio", .audio },
        .{ "printing", .printing },
        .{ "speech", .speech },
        .{ "speechRecognition", .speech_recognition },
        .{ "speech_recognition", .speech_recognition },
        .{ "vision", .vision },
        .{ "midi", .midi },
        .{ "coreml", .coreml },
        .{ "continuityCamera", .continuity_camera },
        .{ "continuity_camera", .continuity_camera },
        .{ "spotlight", .spotlight },
        .{ "bonjour", .bonjour },
        .{ "autoLaunch", .auto_launch },
        .{ "auto_launch", .auto_launch },
        .{ "fileAssociations", .file_associations },
        .{ "file_associations", .file_associations },
        .{ "tags", .tags },
        .{ "pdf", .pdf },
        .{ "iap", .iap },
        .{ "handoff", .handoff },
        .{ "crashReporter", .crash_reporter },
        .{ "crash_reporter", .crash_reporter },
        .{ "network", .network },
        .{ "power", .power },
        .{ "system", .system },
        .{ "screen", .screen },
        .{ "permissions", .permissions },
        .{ "serviceMenu", .service_menu },
        .{ "service_menu", .service_menu },
        .{ "keystrokeTap", .keystroke_tap },
        .{ "keystroke_tap", .keystroke_tap },
    });
    return map.get(ns);
}

pub const Policy = struct {
    /// When true, privileged namespaces are denied unless present in `allowed`.
    /// Automatically true for packaged `craft.json` apps and `--capabilities`.
    enforced: bool = false,
    allowed: Mask = all_mask,

    pub fn allowsNamespace(self: Policy, ns: []const u8) bool {
        if (isCoreNamespace(ns)) return true;
        if (!self.enforced) return true;
        const cap = fromNamespace(ns) orelse return false;
        return (self.allowed & bit(cap)) != 0;
    }

    pub fn parseCsv(csv: []const u8) !Policy {
        var policy = Policy{ .enforced = true, .allowed = core_only_mask };
        var it = std.mem.splitScalar(u8, csv, ',');
        while (it.next()) |raw| {
            const token = std.mem.trim(u8, raw, " \t\r\n");
            if (token.len == 0) continue;
            if (std.ascii.eqlIgnoreCase(token, "none") or std.ascii.eqlIgnoreCase(token, "core")) {
                continue;
            }
            if (std.ascii.eqlIgnoreCase(token, "all")) {
                policy.allowed = all_mask;
                continue;
            }
            const cap = fromNamespace(token) orelse return error.UnknownCapability;
            policy.allowed |= bit(cap);
        }
        return policy;
    }
};

const max_fs_roots = 16;

var global_policy: Policy = .{};
var global_fs_roots: [max_fs_roots][]const u8 = undefined;
var global_fs_root_count: usize = 0;

pub fn setPolicy(policy: Policy) void {
    global_policy = policy;
}

pub fn getPolicy() Policy {
    return global_policy;
}

pub fn allowsNamespace(ns: []const u8) bool {
    return global_policy.allowsNamespace(ns);
}

pub fn clearFsRoots() void {
    global_fs_root_count = 0;
}

pub fn addFsRoot(root: []const u8) !void {
    if (root.len == 0 or std.mem.indexOfScalar(u8, root, 0) != null) return error.InvalidPath;
    if (global_fs_root_count >= max_fs_roots) return error.TooManyRoots;
    global_fs_roots[global_fs_root_count] = root;
    global_fs_root_count += 1;
}

pub fn getFsRoots() []const []const u8 {
    return global_fs_roots[0..global_fs_root_count];
}

/// Lexical path normalization (resolves `.` and `..` without touching the disk).
pub fn normalizeLexicalPath(allocator: std.mem.Allocator, raw_path: []const u8) ![]u8 {
    if (raw_path.len == 0 or std.mem.indexOfScalar(u8, raw_path, 0) != null) {
        return error.InvalidPath;
    }
    const is_unc = builtin.os.tag == .windows and raw_path.len >= 2 and
        ((raw_path[0] == '\\' and raw_path[1] == '\\') or (raw_path[0] == '/' and raw_path[1] == '/'));
    const is_abs = is_unc or raw_path[0] == '/' or (builtin.os.tag == .windows and raw_path.len >= 3 and raw_path[1] == ':' and (raw_path[2] == '\\' or raw_path[2] == '/'));
    var parts: std.ArrayListUnmanaged([]const u8) = .empty;
    defer parts.deinit(allocator);

    var it = std.mem.tokenizeAny(u8, raw_path, "/\\");
    while (it.next()) |seg| {
        if (std.mem.eql(u8, seg, ".")) continue;
        if (std.mem.eql(u8, seg, "..")) {
            if (parts.items.len > 0 and !std.mem.eql(u8, parts.items[parts.items.len - 1], "..")) {
                _ = parts.pop();
            } else if (!is_abs) {
                try parts.append(allocator, "..");
            }
            continue;
        }
        try parts.append(allocator, seg);
    }

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    if (is_unc) {
        try out.appendSlice(allocator, "//");
    } else if (is_abs and raw_path[0] == '/') {
        try out.append(allocator, '/');
    }
    for (parts.items, 0..) |seg, i| {
        if (i > 0) try out.append(allocator, '/');
        try out.appendSlice(allocator, seg);
    }
    if (out.items.len == 0) {
        try out.append(allocator, if (is_abs) '/' else '.');
    }
    return out.toOwnedSlice(allocator);
}

/// Return true if `candidate` is strictly equal to or inside `root`.
pub fn isPathWithinRoot(root: []const u8, candidate: []const u8) bool {
    const trimmed_root = std.mem.trimEnd(u8, root, "/\\");
    if (trimmed_root.len == 0) {
        // Root "/" contains any absolute POSIX path.
        return root.len > 0 and candidate.len > 0 and (candidate[0] == '/' or candidate[0] == '\\');
    }
    if (candidate.len < trimmed_root.len) return false;
    const prefix_matches = if (builtin.os.tag == .windows)
        std.ascii.eqlIgnoreCase(candidate[0..trimmed_root.len], trimmed_root)
    else
        std.mem.eql(u8, candidate[0..trimmed_root.len], trimmed_root);
    if (!prefix_matches) return false;
    if (candidate.len == trimmed_root.len) return true;
    const next = candidate[trimmed_root.len];
    return next == '/' or next == '\\';
}

/// Resolve a filesystem path via libc `realpath` when available, falling back
/// to resolving the nearest existing ancestor + remaining normalized suffix
/// while still chasing symlinks (including dangling symlinks) so creating a new
/// file inside an allowed directory works safely without escaping `fs_roots`.
pub fn resolveCanonicalPath(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    return resolveCanonicalPathDepth(allocator, path, 0);
}

fn resolveCanonicalPathDepth(allocator: std.mem.Allocator, path: []const u8, depth: u8) anyerror![]u8 {
    if (depth > 40) return error.InvalidPath;
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) return error.InvalidPath;

    if (builtin.os.tag == .macos or builtin.os.tag == .linux) {
        if (realpathAlloc(allocator, path)) |resolved| {
            return resolved;
        }
        // Target (or a symlink target) may not exist yet. First normalize lexically
        // and anchor relative paths against realpath(".").
        const norm_rel = try normalizeLexicalPath(allocator, path);
        defer allocator.free(norm_rel);

        const abs_norm = if (norm_rel.len > 0 and norm_rel[0] == '/')
            try allocator.dupe(u8, norm_rel)
        else blk: {
            const cwd_real = realpathAlloc(allocator, ".") orelse return error.InvalidPath;
            defer allocator.free(cwd_real);
            const joined = try std.fmt.allocPrint(allocator, "{s}/{s}", .{ std.mem.trimEnd(u8, cwd_real, "/"), norm_rel });
            defer allocator.free(joined);
            break :blk try normalizeLexicalPath(allocator, joined);
        };
        defer allocator.free(abs_norm);

        // Walk prefixes from root so any symlink component (including a dangling
        // symlink whose target does not yet exist) is expanded and re-resolved.
        var cursor: usize = 1;
        while (cursor <= abs_norm.len) {
            const next_slash = std.mem.indexOfScalarPos(u8, abs_norm, cursor, '/') orelse abs_norm.len;
            const prefix = abs_norm[0..next_slash];
            if (readlinkAlloc(allocator, prefix)) |link_target| {
                defer allocator.free(link_target);
                const rest = if (next_slash < abs_norm.len) abs_norm[next_slash + 1 ..] else "";
                const parent_slash = std.mem.lastIndexOfScalar(u8, prefix, '/') orelse 0;
                const parent_dir = if (parent_slash == 0) "/" else prefix[0..parent_slash];
                const expanded = if (link_target.len > 0 and link_target[0] == '/')
                    (if (rest.len > 0)
                        try std.fmt.allocPrint(allocator, "{s}/{s}", .{ std.mem.trimEnd(u8, link_target, "/"), rest })
                    else
                        try allocator.dupe(u8, link_target))
                else
                    (if (rest.len > 0)
                        try std.fmt.allocPrint(allocator, "{s}/{s}/{s}", .{ std.mem.trimEnd(u8, parent_dir, "/"), link_target, rest })
                    else
                        try std.fmt.allocPrint(allocator, "{s}/{s}", .{ std.mem.trimEnd(u8, parent_dir, "/"), link_target }));
                defer allocator.free(expanded);
                return resolveCanonicalPathDepth(allocator, expanded, depth + 1);
            }
            if (next_slash == abs_norm.len) break;
            cursor = next_slash + 1;
        }

        // No dangling symlink found; resolve nearest existing parent via realpath.
        var split_idx = abs_norm.len;
        while (split_idx > 0) {
            if (std.mem.lastIndexOfScalar(u8, abs_norm[0..split_idx], '/')) |slash| {
                const parent = if (slash == 0) "/" else abs_norm[0..slash];
                const suffix = abs_norm[slash + 1 ..];
                if (realpathAlloc(allocator, parent)) |resolved_parent| {
                    defer allocator.free(resolved_parent);
                    if (suffix.len == 0) return allocator.dupe(u8, resolved_parent);
                    const trimmed = std.mem.trimEnd(u8, resolved_parent, "/");
                    return std.fmt.allocPrint(allocator, "{s}/{s}", .{ trimmed, suffix });
                }
                split_idx = slash;
            } else {
                break;
            }
        }
        return allocator.dupe(u8, abs_norm);
    } else if (builtin.os.tag == .windows) {
        if (windowsFullPathAlloc(allocator, path)) |full| {
            defer allocator.free(full);
            const trimmed = if (std.mem.startsWith(u8, full, "\\\\?\\")) full[4..] else full;
            return normalizeLexicalPath(allocator, trimmed);
        }
    }

    return normalizeLexicalPath(allocator, path);
}

extern "c" fn realpath(path: [*:0]const u8, resolved_path: ?[*]u8) ?[*:0]u8;
extern "c" fn readlink(path: [*:0]const u8, buf: [*]u8, bufsiz: usize) isize;
extern "c" fn free(ptr: ?*anyopaque) void;

fn readlinkAlloc(allocator: std.mem.Allocator, path: []const u8) ?[]u8 {
    const path_z = @import("memory.zig").dupeZ(allocator, u8, path) catch return null;
    defer allocator.free(path_z);
    var buf: [4096]u8 = undefined;
    const n = readlink(path_z.ptr, &buf, buf.len);
    if (n < 0) return null;
    const len: usize = @intCast(n);
    return allocator.dupe(u8, buf[0..len]) catch null;
}

extern "kernel32" fn GetFullPathNameW(
    lpFileName: [*:0]const u16,
    nBufferLength: u32,
    lpBuffer: ?[*]u16,
    lpFilePart: ?*?[*]u16,
) callconv(.winapi) u32;

fn windowsFullPathAlloc(allocator: std.mem.Allocator, path: []const u8) ?[]u8 {
    if (comptime builtin.os.tag != .windows) return null;
    const wide = std.unicode.utf8ToUtf16LeAllocZ(allocator, path) catch return null;
    defer allocator.free(wide);
    const needed = GetFullPathNameW(wide.ptr, 0, null, null);
    if (needed == 0) return null;
    const buf = allocator.alloc(u16, needed) catch return null;
    defer allocator.free(buf);
    const written = GetFullPathNameW(wide.ptr, needed, buf.ptr, null);
    if (written == 0 or written >= needed) return null;
    return std.unicode.utf16LeToUtf8Alloc(allocator, buf[0..written]) catch null;
}

fn realpathAlloc(allocator: std.mem.Allocator, path: []const u8) ?[]u8 {
    const path_z = @import("memory.zig").dupeZ(allocator, u8, path) catch return null;
    defer allocator.free(path_z);
    const raw = realpath(path_z.ptr, null) orelse return null;
    defer free(@ptrCast(raw));
    return allocator.dupe(u8, std.mem.span(raw)) catch null;
}

/// Enforce configured filesystem roots against `path`.
/// If no `fs_roots` are configured, still rejects NUL bytes.
/// If `fs_roots` ARE configured, the canonicalized path must reside inside at
/// least one canonicalized allowed root.
pub fn checkFsPathAllowed(allocator: std.mem.Allocator, path: []const u8) !void {
    if (path.len == 0 or std.mem.indexOfScalar(u8, path, 0) != null) {
        return error.InvalidPath;
    }
    const roots = getFsRoots();
    if (roots.len == 0) return;

    const canonical_target = try resolveCanonicalPath(allocator, path);
    defer allocator.free(canonical_target);

    for (roots) |root| {
        const canonical_root = resolveCanonicalPath(allocator, root) catch continue;
        defer allocator.free(canonical_root);
        if (isPathWithinRoot(canonical_root, canonical_target)) return;
    }
    return error.PermissionDenied;
}

test "policy enforces fail-closed capabilities when active" {
    const minimal = try Policy.parseCsv("core");
    try std.testing.expect(minimal.allowsNamespace("window"));
    try std.testing.expect(minimal.allowsNamespace("app"));
    try std.testing.expect(minimal.allowsNamespace("tray"));
    try std.testing.expect(!minimal.allowsNamespace("shell"));
    try std.testing.expect(!minimal.allowsNamespace("fs"));
    try std.testing.expect(!minimal.allowsNamespace("appleScript"));
    try std.testing.expect(!minimal.allowsNamespace("keychain"));
    try std.testing.expect(!minimal.allowsNamespace("keystrokeTap"));

    const scoped = try Policy.parseCsv("fs,clipboard,notification,keystrokeTap");
    try std.testing.expect(scoped.allowsNamespace("fs"));
    try std.testing.expect(scoped.allowsNamespace("clipboard"));
    try std.testing.expect(scoped.allowsNamespace("notification"));
    try std.testing.expect(scoped.allowsNamespace("keystrokeTap"));
    try std.testing.expect(!scoped.allowsNamespace("shell"));
    try std.testing.expect(!scoped.allowsNamespace("appleScript"));

    try std.testing.expectError(error.UnknownCapability, Policy.parseCsv("fs,nonexistent"));
}

test "path root scoping blocks sibling prefix and traversal attacks" {
    try std.testing.expect(isPathWithinRoot("/app/data", "/app/data"));
    try std.testing.expect(isPathWithinRoot("/app/data", "/app/data/sub/file.txt"));
    try std.testing.expect(!isPathWithinRoot("/app/data", "/app/data2/file.txt"));
    try std.testing.expect(!isPathWithinRoot("/app/data", "/etc/passwd"));

    const norm = try normalizeLexicalPath(std.testing.allocator, "/app/data/../../etc/passwd");
    defer std.testing.allocator.free(norm);
    try std.testing.expectEqualStrings("/etc/passwd", norm);
    try std.testing.expect(!isPathWithinRoot("/app/data", norm));
}
