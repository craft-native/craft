const std = @import("std");
const builtin = @import("builtin");

pub fn parseVibrancyName(name: []const u8) ?[]const u8 {
    const names = [_][]const u8{
        "glass",
        "appearance-based",
        "light",
        "dark",
        "titlebar",
        "selection",
        "menu",
        "popover",
        "sidebar",
        "header",
        "sheet",
        "window",
        "hud",
        "fullscreen-ui",
        "tooltip",
        "content",
        "under-window",
        "under-page",
    };
    for (names) |entry| {
        if (std.mem.eql(u8, name, entry)) return entry;
    }
    return null;
}

pub const WindowOptions = struct {
    backend_executable: ?[]const u8 = null,
    url: ?[]const u8 = null,
    /// Use a named persistent store and expose no native bridge.
    external_webview: ?[]const u8 = null,
    external_return_label: ?[]const u8 = null,
    external_cookie_socket: ?[]const u8 = null,
    external_cookie_name: ?[]const u8 = null,
    /// URL handed to this installed app by its registered protocol handler.
    /// It is page data, not the document Craft should navigate to.
    deep_link: ?[]const u8 = null,
    /// Windows and Linux: the name all launches of this app share. A launch
    /// that finds one already running hands it `instance_args` and
    /// `deep_link`, brings its window forward, and exits.
    single_instance: ?[]const u8 = null,
    /// `--instance-arg` values, in order. Owned; freed by `freeOptionStrings`.
    instance_args: []const []const u8 = &.{},
    /// Set by a relaunch: the process to wait for before starting.
    relaunch_wait_pid: ?u32 = null,
    html: ?[]const u8 = null,
    title: []const u8 = "Craft App",
    width: u32 = 1200,
    height: u32 = 800,
    x: ?i32 = null,
    y: ?i32 = null,
    frameless: bool = false,
    transparent: bool = false,
    corner_radius: f64 = 0,
    always_on_top: bool = false,
    resizable: bool = true,
    fullscreen: bool = false,
    dev_tools: bool = false,
    dark_mode: ?bool = null,
    hot_reload: bool = false,
    system_tray: bool = false,
    hide_dock_icon: bool = false,
    menubar_only: bool = false,
    /// The tray's window behaves as the status item's popover. See
    /// tray_popover.zig.
    tray_popover: bool = false,
    titlebar_hidden: bool = false,
    native_sidebar: bool = false,
    sidebar_width: u32 = 220,
    web_sidebar_material: bool = false,
    // The same material behind the whole web view rather than a leading strip,
    // and with no opaque surface beside it. Wins over web_sidebar_material when
    // both are given.
    web_window_material: bool = false,
    /// Native macOS window backdrop material (`glass` for Liquid Glass on
    /// macOS 26+ with HUD fallback, or an AppKit `NSVisualEffectMaterial` name).
    /// Setting this implies `web_window_material`. Always a static literal.
    vibrancy: ?[]const u8 = null,
    web_sidebar_width: u32 = 286,
    web_sidebar_material_opacity: f64 = 0.78,
    /// Whether Craft draws the sidebar toggle and history arrows itself. Off
    /// for a page that draws its own.
    web_chrome_controls: bool = true,
    /// Whether the page's storage survives a quit and is shared between the
    /// app's windows. Off by default; see `WindowStyle.persistent_storage`.
    persistent_storage: bool = false,
    sidebar_config: ?[]const u8 = null,
    quiet: bool = false,
    benchmark: bool = false,
    benchmark_load: bool = false,
    // Print where startup time went. Unlike --benchmark, which exits at window
    // creation, this keeps running and reports the phases a real launch pays.
    timing: bool = false,
    // Evaluate JavaScript on craft's own runtime and exit — no window, no
    // WebKit. The source itself, or a path to read it from.
    eval_source: ?[]const u8 = null,
    eval_file: ?[]const u8 = null,
    // Path to a PNG/JPG/ICNS file used as the dock icon for the running
    // process. NSImage decodes everything Cocoa can render, so any common
    // raster format works; .icns is preferred for crispness across sizes.
    icon: ?[]const u8 = null,
    // Build the window and never put it on screen. The page still loads, still
    // runs JavaScript, and can still be captured — what it loses is anything
    // that advances itself; see `--help`.
    headless: bool = false,
    // The name AppKit shows for the app: the App menu title and the
    // "About X" / "Hide X" / "Quit X" items. Without it those read
    // `NSProcessInfo.processName`, which for a bare binary is the executable
    // — so every app launched through the shared `craft` binary called itself
    // "craft". macOS only.
    app_name: ?[]const u8 = null,
    // Write craft's own log to this file, in addition to stderr. Null leaves
    // logging where it has always been: stderr only.
    log_file: ?[]const u8 = null,
    // Emit each record as a JSON object rather than a human-readable line.
    log_json: bool = false,
    // Lowest level that gets recorded: debug, info, warn, error, fatal.
    log_level: ?[]const u8 = null,
    // Send records only to the log file, leaving the terminal quiet.
    log_quiet: bool = false,
    // Keep the process alive after the last window closes, instead of quitting.
    // Null means craft decides from the shape of the app: a tray or
    // menubar-only app stays, an ordinary windowed app goes. See
    // `lifecycle_policy.zig`.
    keep_running: ?bool = null,
    // Name AppKit remembers this window's size and position under, so the app
    // opens where the user last left it. Null means it forgets every launch.
    frame_autosave: ?[]const u8 = null,
    // Fail-closed desktop capability allowlist (comma-separated namespaces or
    // "core"/"all"). Automatically enforced when loaded from `craft.json` or
    // passed via `--capabilities`.
    capabilities: ?[]const u8 = null,
    capabilities_enforced: bool = false,
    // Canonical filesystem root directories allowed for `bridge_fs`.
    fs_roots: []const []const u8 = &.{},
    // Tracks whether `title` was heap-allocated so passing `--title "Craft App"`
    // still frees cleanly without relying on string comparison.
    title_owned: bool = false,
};

/// The same bound `desktop_instance.zig` puts on a forwarded launch.
const max_instance_args = 32;

pub const CliError = error{
    InvalidArgument,
    MissingValue,
    InvalidNumber,
};

/// Enable debug logging via --debug flag
var debug_mode: bool = false;

/// Debug print helper - only prints when debug mode is enabled
fn debugPrint(comptime fmt: []const u8, args: anytype) void {
    if (debug_mode) {
        std.debug.print(fmt, args);
    }
}

/// Release every string inside `options` that was allocated by `parseArgs`.
/// `title` defaults to a string literal, so only free it if it was replaced.
pub fn freeOptionStrings(allocator: std.mem.Allocator, options: *WindowOptions) void {
    if (options.backend_executable) |s| allocator.free(s);
    if (options.url) |s| allocator.free(s);
    if (options.external_webview) |s| allocator.free(s);
    if (options.external_return_label) |s| allocator.free(s);
    if (options.external_cookie_socket) |s| allocator.free(s);
    if (options.external_cookie_name) |s| allocator.free(s);
    if (options.deep_link) |s| allocator.free(s);
    if (options.single_instance) |s| allocator.free(s);
    for (options.instance_args) |s| allocator.free(s);
    if (options.instance_args.len > 0) allocator.free(options.instance_args);
    if (options.html) |s| allocator.free(s);
    if (options.title_owned) allocator.free(options.title);
    if (options.sidebar_config) |s| allocator.free(s);
    if (options.icon) |s| allocator.free(s);
    if (options.app_name) |s| allocator.free(s);
    if (options.frame_autosave) |s| allocator.free(s);
    if (options.capabilities) |s| allocator.free(s);
    for (options.fs_roots) |s| allocator.free(s);
    if (options.fs_roots.len > 0) allocator.free(options.fs_roots);
    if (options.log_file) |s| allocator.free(s);
    if (options.log_level) |s| allocator.free(s);
    if (options.eval_source) |s| allocator.free(s);
    if (options.eval_file) |s| allocator.free(s);
    options.* = WindowOptions{};
}

fn replaceOwned(allocator: std.mem.Allocator, slot: *?[]const u8, value: []const u8) !void {
    const duped = try allocator.dupe(u8, value);
    if (slot.*) |prev| allocator.free(prev);
    slot.* = duped;
}

/// Largest document `--html-file` will load. Generous for a bundled app shell
/// while still refusing to read an arbitrarily large file into memory because
/// a path was mistyped.
const max_html_file_bytes: usize = 32 * 1024 * 1024;

fn readHtmlFile(allocator: std.mem.Allocator, path: []const u8) ![]const u8 {
    // A local Io rather than the global one: `cli.zig` is compiled into both
    // the `craft` module and the `root` module, so it cannot import anything
    // that belongs to only one of them. Argument parsing also runs before the
    // global Io is installed.
    var threaded: std.Io.Threaded = .init(allocator, .{ .environ = .empty });
    defer threaded.deinit();
    const io = threaded.io();

    var file = try std.Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);

    const stat = try file.stat(io);
    if (stat.size > max_html_file_bytes) return error.FileTooBig;

    const buf = try allocator.alloc(u8, @intCast(stat.size));
    errdefer allocator.free(buf);

    var read: usize = 0;
    while (read < buf.len) {
        const n = file.readStreaming(io, &.{buf[read..]}) catch |err| switch (err) {
            error.EndOfStream => break,
            else => return err,
        };
        if (n == 0) break;
        read += n;
    }
    if (read < buf.len) return error.UnexpectedEndOfFile;
    return buf;
}

/// Read a whole file, subject to the same size ceiling as `--html-file`.
pub fn readFileAlloc(allocator: std.mem.Allocator, path: []const u8) ![]const u8 {
    return readHtmlFile(allocator, path);
}

// =============================================================================
// Bundle configuration
// =============================================================================

/// `Contents/Resources/craft.json` — the manifest a packaged app describes
/// itself with.
///
/// A packaged app has nowhere to put command-line arguments: `LaunchServices`
/// starts `CFBundleExecutable` with none. The workaround has been to make the
/// bundle's executable a shell script that re-execs the real binary with flags,
/// but that costs a process, breaks on any path with a space, and — decisively
/// — is not something the Mac App Store accepts, because `CFBundleExecutable`
/// has to be a Mach-O image.
///
/// With this, craft *is* the executable. It reads the manifest sitting beside
/// it and configures itself, so the bundle contains exactly one program.
const BundleConfig = struct {
    backend: ?struct { executable: []const u8 } = null,
    /// Document to load, relative to `Resources/` (or absolute).
    html: ?[]const u8 = null,
    url: ?[]const u8 = null,
    title: ?[]const u8 = null,
    appName: ?[]const u8 = null,
    frameAutosave: ?[]const u8 = null,
    width: ?u32 = null,
    height: ?u32 = null,
    icon: ?[]const u8 = null,
    frameless: ?bool = null,
    transparent: ?bool = null,
    cornerRadius: ?f64 = null,
    alwaysOnTop: ?bool = null,
    resizable: ?bool = null,
    fullscreen: ?bool = null,
    devTools: ?bool = null,
    darkMode: ?bool = null,
    systemTray: ?bool = null,
    hideDockIcon: ?bool = null,
    menubarOnly: ?bool = null,
    trayPopover: ?bool = null,
    titlebarHidden: ?bool = null,
    persistentStorage: ?bool = null,
    webSidebarMaterial: ?bool = null,
    webWindowMaterial: ?bool = null,
    vibrancy: ?[]const u8 = null,
    webSidebarWidth: ?u32 = null,
    webChromeControls: ?bool = null,
    headless: ?bool = null,
    keepRunning: ?bool = null,
    logFile: ?[]const u8 = null,
    logJson: ?bool = null,
    logLevel: ?[]const u8 = null,
    capabilities: ?[]const []const u8 = null,
    fsRoots: ?[]const []const u8 = null,
};

/// Absolute path of the running executable's directory.
///
/// `std` has no self-exe helper in this Zig version, so this goes straight to
/// the platform call. macOS-only for now: it is the only platform with a bundle
/// layout to resolve against.
pub fn selfExeDir(allocator: std.mem.Allocator) ?[]const u8 {
    if (comptime builtin.os.tag != .macos) return null;

    var size: u32 = 0;
    _ = _NSGetExecutablePath(undefined, &size); // returns -1, sets required size
    if (size == 0 or size > 8192) return null;

    const buf = allocator.alloc(u8, size) catch return null;
    defer allocator.free(buf);
    if (_NSGetExecutablePath(buf.ptr, &size) != 0) return null;

    const exe_path = std.mem.sliceTo(buf, 0);
    const dir = std.fs.path.dirname(exe_path) orelse return null;
    return allocator.dupe(u8, dir) catch null;
}

extern "c" fn _NSGetExecutablePath(buf: [*]u8, bufsize: *u32) c_int;

/// Load `../Resources/craft.json` relative to the executable, if it is there.
///
/// Returns options with only the manifest's fields set; `parseArgs` layers the
/// command line on top, so an argument always wins over the manifest.
fn loadBundleConfig(allocator: std.mem.Allocator) ?WindowOptions {
    if (comptime builtin.os.tag != .macos) return null;

    const exe_dir = selfExeDir(allocator) orelse return null;
    defer allocator.free(exe_dir);

    // Avoid initializing Io / probing the filesystem on non-bundled CLI runs.
    if (!std.mem.endsWith(u8, exe_dir, "/Contents/MacOS")) return null;

    const resources = std.fs.path.join(allocator, &.{ exe_dir, "..", "Resources" }) catch return null;
    defer allocator.free(resources);

    const config_path = std.fs.path.join(allocator, &.{ resources, "craft.json" }) catch return null;
    defer allocator.free(config_path);

    const source = readFileAlloc(allocator, config_path) catch return null;
    defer allocator.free(source);

    const parsed = std.json.parseFromSlice(BundleConfig, allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    }) catch |err| {
        // A manifest that is present but malformed is a packaging mistake, and
        // silently opening a default window would hide it.
        std.debug.print("craft: ignoring malformed {s}: {t}\n", .{ config_path, err });
        return null;
    };
    defer parsed.deinit();
    const cfg = parsed.value;

    var options = WindowOptions{};

    if (cfg.html) |rel| {
        const doc_path = if (std.fs.path.isAbsolute(rel))
            allocator.dupe(u8, rel) catch return null
        else
            std.fs.path.join(allocator, &.{ resources, rel }) catch return null;
        defer allocator.free(doc_path);

        options.html = readFileAlloc(allocator, doc_path) catch |err| blk: {
            std.debug.print("craft: could not read {s}: {t}\n", .{ doc_path, err });
            break :blk null;
        };
    }
    if (cfg.backend) |backend| options.backend_executable = allocator.dupe(u8, backend.executable) catch return null;
    if (cfg.url) |v| options.url = allocator.dupe(u8, v) catch null;
    if (cfg.title) |v| {
        if (allocator.dupe(u8, v)) |duped| {
            options.title = duped;
            options.title_owned = true;
        } else |_| {}
    }
    if (cfg.appName) |v| options.app_name = allocator.dupe(u8, v) catch null;
    if (cfg.frameAutosave) |v| options.frame_autosave = allocator.dupe(u8, v) catch null;
    if (cfg.logFile) |v| options.log_file = allocator.dupe(u8, v) catch null;
    if (cfg.logLevel) |v| options.log_level = allocator.dupe(u8, v) catch null;
    if (cfg.icon) |v| options.icon = allocator.dupe(u8, v) catch null;
    // Packaged bundles (`craft.json`) enforce fail-closed capabilities by default.
    options.capabilities_enforced = true;
    if (cfg.capabilities) |caps| {
        var joined: std.ArrayListUnmanaged(u8) = .empty;
        for (caps, 0..) |cap, idx| {
            if (idx > 0) joined.append(allocator, ',') catch break;
            joined.appendSlice(allocator, cap) catch break;
        }
        options.capabilities = joined.toOwnedSlice(allocator) catch null;
    }
    if (cfg.fsRoots) |roots| {
        if (roots.len > 0) {
            if (allocator.alloc([]const u8, roots.len)) |owned_roots| {
                var count: usize = 0;
                for (roots) |r| {
                    owned_roots[count] = allocator.dupe(u8, r) catch break;
                    count += 1;
                }
                if (count == roots.len) {
                    options.fs_roots = owned_roots;
                } else {
                    for (owned_roots[0..count]) |s| allocator.free(s);
                    allocator.free(owned_roots);
                }
            } else |_| {}
        }
    }
    applyScalarConfig(cfg, &options);

    return options;
}

/// Copy the manifest's non-allocating fields onto `options`.
///
/// Split out from `loadBundleConfig` so the mapping — including the way
/// `menubarOnly` implies the tray and a hidden dock icon — is testable without
/// a bundle on disk.
fn applyScalarConfig(cfg: BundleConfig, options: *WindowOptions) void {
    if (cfg.width) |v| options.width = v;
    if (cfg.height) |v| options.height = v;
    if (cfg.frameless) |v| options.frameless = v;
    if (cfg.transparent) |v| options.transparent = v;
    if (cfg.cornerRadius) |v| options.corner_radius = if (std.math.isFinite(v)) std.math.clamp(v, 0, 128) else 0;
    if (cfg.alwaysOnTop) |v| options.always_on_top = v;
    if (cfg.resizable) |v| options.resizable = v;
    if (cfg.fullscreen) |v| options.fullscreen = v;
    if (cfg.devTools) |v| options.dev_tools = v;
    if (cfg.darkMode) |v| options.dark_mode = v;
    if (cfg.systemTray) |v| options.system_tray = v;
    if (cfg.hideDockIcon) |v| options.hide_dock_icon = v;
    if (cfg.titlebarHidden) |v| options.titlebar_hidden = v;
    if (cfg.persistentStorage) |v| options.persistent_storage = v;
    if (cfg.webSidebarMaterial) |v| options.web_sidebar_material = v;
    if (cfg.webWindowMaterial) |v| options.web_window_material = v;
    if (cfg.vibrancy) |v| {
        if (parseVibrancyName(v)) |material| {
            options.vibrancy = material;
            options.web_window_material = true;
        }
    }
    if (cfg.webSidebarWidth) |v| options.web_sidebar_width = v;
    if (cfg.webChromeControls) |v| options.web_chrome_controls = v;
    if (cfg.headless) |v| options.headless = v;
    if (cfg.keepRunning) |v| options.keep_running = v;
    if (cfg.logJson) |v| options.log_json = v;
    // A menubar app with a dock icon and no tray is not a menubar app, so the
    // one flag sets all three rather than making every manifest repeat them.
    if (cfg.menubarOnly) |v| {
        if (v) {
            options.menubar_only = true;
            options.system_tray = true;
            options.hide_dock_icon = true;
        }
    }
    if (cfg.trayPopover == true) applyTrayPopover(options);
}

fn applyTrayPopover(options: *WindowOptions) void {
    options.tray_popover = true;
    options.menubar_only = false;
    options.system_tray = true;
    options.hide_dock_icon = true;
    options.frameless = true;
    options.resizable = false;
    options.web_window_material = true;
    options.web_chrome_controls = false;
    options.headless = true;
}

test "trayPopover manifest retains a live page behind a hidden status-item window" {
    var options = WindowOptions{};
    applyScalarConfig(.{ .trayPopover = true, .menubarOnly = true }, &options);
    try std.testing.expect(options.tray_popover);
    try std.testing.expect(options.system_tray and options.hide_dock_icon);
    try std.testing.expect(options.headless and options.frameless);
    try std.testing.expect(!options.menubar_only and !options.resizable);
    try std.testing.expect(options.web_window_material and !options.web_chrome_controls);
}

test "applyScalarConfig leaves untouched fields at their defaults" {
    var options = WindowOptions{};
    applyScalarConfig(.{ .width = 400 }, &options);
    try std.testing.expectEqual(@as(u32, 400), options.width);
    try std.testing.expectEqual(@as(u32, 800), options.height);
    try std.testing.expect(options.resizable);
    try std.testing.expect(!options.system_tray);
}

test "menubarOnly implies the tray and a hidden dock icon" {
    var options = WindowOptions{};
    applyScalarConfig(.{ .menubarOnly = true }, &options);
    try std.testing.expect(options.menubar_only);
    try std.testing.expect(options.system_tray);
    try std.testing.expect(options.hide_dock_icon);
}

test "menubarOnly false does not force the tray off" {
    // `systemTray: true, menubarOnly: false` is a real combination — a tray app
    // that also keeps its dock icon.
    var options = WindowOptions{};
    applyScalarConfig(.{ .menubarOnly = false, .systemTray = true }, &options);
    try std.testing.expect(!options.menubar_only);
    try std.testing.expect(options.system_tray);
    try std.testing.expect(!options.hide_dock_icon);
}

test "a manifest parses into the fields it names and no others" {
    const source =
        \\{"html":"index.html","title":"Hush","width":340,"height":560,"menubarOnly":true}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    try std.testing.expectEqualStrings("index.html", parsed.value.html.?);
    try std.testing.expectEqual(@as(u32, 340), parsed.value.width.?);
    try std.testing.expect(parsed.value.menubarOnly.?);
    // Absent stays null so `parseArgs` keeps craft's default rather than a zero.
    try std.testing.expect(parsed.value.url == null);
    try std.testing.expect(parsed.value.devTools == null);
}

test "a manifest can name the app without naming the window" {
    // Two different strings: `title` is the window's, `appName` is the one in
    // the menu bar. A packaged app usually gets the latter from CFBundleName,
    // but a manifest may override it.
    const source =
        \\{"title":"Untitled — Hush","appName":"Hush"}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    try std.testing.expectEqualStrings("Untitled — Hush", parsed.value.title.?);
    try std.testing.expectEqualStrings("Hush", parsed.value.appName.?);
}

test "a manifest can ask for its window frame to be remembered" {
    const source =
        \\{"title":"Hush","frameAutosave":"main"}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    try std.testing.expectEqualStrings("main", parsed.value.frameAutosave.?);
}

test "a manifest can ask to run headless" {
    const source =
        \\{"title":"Probe","headless":true}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();
    try std.testing.expect(parsed.value.headless.?);

    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expect(options.headless);
}

test "a manifest can preserve browser storage and configure web sidebar material" {
    const source =
        \\{"persistentStorage":true,"webSidebarMaterial":true,"webSidebarWidth":218,"webChromeControls":false}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expect(options.persistent_storage);
    try std.testing.expect(options.web_sidebar_material);
    try std.testing.expectEqual(@as(u32, 218), options.web_sidebar_width);
    try std.testing.expect(!options.web_chrome_controls);
}

test "unknown manifest keys are ignored rather than failing the launch" {
    const source =
        \\{"title":"Hush","somethingNewer":true}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();
    try std.testing.expectEqualStrings("Hush", parsed.value.title.?);
}

pub fn parseArgs(allocator: std.mem.Allocator, args: []const [:0]const u8) !WindowOptions {
    // A standalone flag probes the runtime. With a value it is the
    // allowlist for a launch, handled by the normal argument parser below.
    if (args.len == 2 and std.mem.eql(u8, args[1], "--capabilities")) {
        std.debug.print("{{\"bundleBackend\":{s}}}\n", .{if (builtin.os.tag == .macos) "true" else "false"});
        std.process.exit(0);
    }
    // First pass: check for --debug flag
    for (args) |arg| {
        if (std.mem.eql(u8, arg, "--debug")) {
            debug_mode = true;
            break;
        }
    }

    debugPrint("\n[CLI DEBUG] Total arguments received: {d}\n", .{args.len});
    for (args, 0..) |arg, idx| {
        debugPrint("[CLI DEBUG] arg[{d}] = '{s}'\n", .{ idx, arg });
    }
    debugPrint("\n", .{});

    // Handle fast-exit informational flags before touching bundle config or
    // spawning any IO runtime.
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            printHelp();
            std.process.exit(0);
        } else if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v")) {
            printVersion();
            std.process.exit(0);
        } else if (std.mem.eql(u8, arg, "--runtime-profile")) {
            const opts = @import("build_options");
            const enabled = if (@hasDecl(opts, "js_runtime")) opts.js_runtime else true;
            writeStdout("{s}\n", .{if (enabled) "full" else "webview"});
            std.process.exit(0);
        } else if (std.mem.eql(u8, arg, "--distribution")) {
            const opts = @import("build_options");
            const private_apis = if (@hasDecl(opts, "private_apis")) opts.private_apis else true;
            writeStdout("{s}\n", .{if (private_apis) "direct" else "app-store"});
            std.process.exit(0);
        }
    }

    // The bundle manifest is the base; every argument below layers on top, so
    // a command line always wins over what the packaged app declares.
    var options = loadBundleConfig(allocator) orelse WindowOptions{};
    // If we return an error partway through parsing, free any strings we've
    // already duped. Previously these allocations leaked on the error path
    // (e.g. `--width abc` triggers InvalidNumber with a duped `--title` value
    // still held by `options`).
    errdefer freeOptionStrings(allocator, &options);

    var i: usize = 1; // Skip program name

    while (i < args.len) : (i += 1) {
        const arg = args[i];

        if (std.mem.eql(u8, arg, "--url") or std.mem.eql(u8, arg, "-u")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            try replaceOwned(allocator, &options.url, args[i]);
        } else if (std.mem.eql(u8, arg, "--deep-link")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            if (args[i].len == 0) return CliError.InvalidArgument;
            try replaceOwned(allocator, &options.deep_link, args[i]);
        } else if (std.mem.eql(u8, arg, "--single-instance")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            if (args[i].len == 0 or args[i].len > 200) return CliError.InvalidArgument;
            try replaceOwned(allocator, &options.single_instance, args[i]);
        } else if (std.mem.eql(u8, arg, "--instance-arg")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            if (options.instance_args.len >= max_instance_args) return CliError.InvalidArgument;
            const grown = try allocator.alloc([]const u8, options.instance_args.len + 1);
            errdefer allocator.free(grown);
            @memcpy(grown[0..options.instance_args.len], options.instance_args);
            grown[options.instance_args.len] = try allocator.dupe(u8, args[i]);
            if (options.instance_args.len > 0) allocator.free(options.instance_args);
            options.instance_args = grown;
        } else if (std.mem.eql(u8, arg, "--relaunch-wait-pid")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.relaunch_wait_pid = std.fmt.parseInt(u32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--html")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            try replaceOwned(allocator, &options.html, args[i]);
        } else if (std.mem.eql(u8, arg, "--html-file")) {
            // Packaged apps ship their document as a file inside the bundle.
            // Passing it through `--html` means the whole document travels as
            // a single argv entry: it has to survive the launcher's shell
            // quoting intact, and anything past ARG_MAX fails outright. Read
            // it here instead.
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const loaded_html = readHtmlFile(allocator, args[i]) catch |err| {
                std.debug.print("Error: could not read --html-file '{s}': {t}\n", .{ args[i], err });
                return CliError.InvalidArgument;
            };
            if (options.html) |prev| allocator.free(prev);
            options.html = loaded_html;
        } else if (std.mem.eql(u8, arg, "--title") or std.mem.eql(u8, arg, "-t")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const duped = try allocator.dupe(u8, args[i]);
            if (options.title_owned) allocator.free(options.title);
            options.title = duped;
            options.title_owned = true;
        } else if (std.mem.eql(u8, arg, "--width") or std.mem.eql(u8, arg, "-w")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.width = std.fmt.parseInt(u32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--height")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.height = std.fmt.parseInt(u32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--x") or std.mem.eql(u8, arg, "-x")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.x = std.fmt.parseInt(i32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--y") or std.mem.eql(u8, arg, "-y")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.y = std.fmt.parseInt(i32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--frameless")) {
            options.frameless = true;
        } else if (std.mem.eql(u8, arg, "--corner-radius")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const radius = std.fmt.parseFloat(f64, args[i]) catch return CliError.InvalidNumber;
            if (!std.math.isFinite(radius) or radius < 0 or radius > 128) return CliError.InvalidNumber;
            options.corner_radius = radius;
        } else if (std.mem.eql(u8, arg, "--transparent")) {
            options.transparent = true;
        } else if (std.mem.eql(u8, arg, "--always-on-top")) {
            options.always_on_top = true;
        } else if (std.mem.eql(u8, arg, "--fullscreen") or std.mem.eql(u8, arg, "-f")) {
            options.fullscreen = true;
        } else if (std.mem.eql(u8, arg, "--no-resize")) {
            options.resizable = false;
        } else if (std.mem.eql(u8, arg, "--titlebar-hidden")) {
            debugPrint("[CLI DEBUG] Found --titlebar-hidden flag, setting to true\n", .{});
            options.titlebar_hidden = true;
        } else if (std.mem.eql(u8, arg, "--debug")) {
            // Already handled in first pass
        } else if (std.mem.eql(u8, arg, "--dev-tools") or std.mem.eql(u8, arg, "--devtools")) {
            // Until this existed there was no way to turn DevTools *on*: the
            // field defaults to false here, `--no-devtools` only sets it false
            // again, and the only other writer was the bundle manifest. So the
            // inspector was unreachable from the command line and from the SDK,
            // which pushes `--no-devtools` when it wants them off and nothing
            // when it wants them on.
            options.dev_tools = true;
        } else if (std.mem.eql(u8, arg, "--no-devtools")) {
            options.dev_tools = false;
        } else if (std.mem.eql(u8, arg, "--dark")) {
            options.dark_mode = true;
        } else if (std.mem.eql(u8, arg, "--light")) {
            options.dark_mode = false;
        } else if (std.mem.eql(u8, arg, "--hot-reload")) {
            options.hot_reload = true;
        } else if (std.mem.eql(u8, arg, "--system-tray")) {
            options.system_tray = true;
        } else if (std.mem.eql(u8, arg, "--hide-dock-icon")) {
            options.hide_dock_icon = true;
        } else if (std.mem.eql(u8, arg, "--headless")) {
            options.headless = true;
        } else if (std.mem.eql(u8, arg, "--log-file")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.log_file = try allocator.dupe(u8, args[i]);
        } else if (std.mem.eql(u8, arg, "--log-json")) {
            options.log_json = true;
        } else if (std.mem.eql(u8, arg, "--log-quiet")) {
            options.log_quiet = true;
        } else if (std.mem.eql(u8, arg, "--log-level")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.log_level = try allocator.dupe(u8, args[i]);
        } else if (std.mem.eql(u8, arg, "--keep-running")) {
            options.keep_running = true;
        } else if (std.mem.eql(u8, arg, "--quit-on-close")) {
            // The other direction, for a tray app that does want to go away
            // with its window. Without it, `--keep-running` would be a flag
            // whose default cannot be restored from the command line.
            options.keep_running = false;
        } else if (std.mem.eql(u8, arg, "--menubar-only")) {
            options.menubar_only = true;
            options.system_tray = true; // Menubar-only implies system tray
            options.hide_dock_icon = true; // And hiding dock icon
        } else if (std.mem.eql(u8, arg, "--tray-popover")) {
            // Everything a popover is, so one flag asks for it: a status item,
            // no titlebar or Dock icon, a fixed size, the material behind the
            // page, and hidden until the item is clicked.
            applyTrayPopover(&options);
        } else if (std.mem.eql(u8, arg, "--native-sidebar")) {
            options.native_sidebar = true;
        } else if (std.mem.eql(u8, arg, "--web-sidebar-material")) {
            options.web_sidebar_material = true;
        } else if (std.mem.eql(u8, arg, "--web-window-material")) {
            options.web_window_material = true;
        } else if (std.mem.eql(u8, arg, "--vibrancy")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const material = parseVibrancyName(args[i]) orelse return CliError.InvalidArgument;
            options.vibrancy = material;
            options.web_window_material = true;
        } else if (std.mem.eql(u8, arg, "--web-sidebar-width")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.web_sidebar_width = std.fmt.parseInt(u32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--persistent-storage")) {
            options.persistent_storage = true;
        } else if (std.mem.eql(u8, arg, "--no-web-chrome-controls")) {
            options.web_chrome_controls = false;
        } else if (std.mem.eql(u8, arg, "--web-sidebar-material-opacity")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.web_sidebar_material_opacity = std.fmt.parseFloat(f64, args[i]) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--sidebar-width")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.sidebar_width = std.fmt.parseInt(u32, args[i], 10) catch return CliError.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "--quiet") or std.mem.eql(u8, arg, "-q")) {
            options.quiet = true;
        } else if (std.mem.eql(u8, arg, "--eval")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.eval_source = try allocator.dupe(u8, args[i]);
        } else if (std.mem.eql(u8, arg, "--eval-file")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.eval_file = try allocator.dupe(u8, args[i]);
        } else if (std.mem.eql(u8, arg, "--timing")) {
            options.timing = true;
        } else if (std.mem.eql(u8, arg, "--benchmark")) {
            options.benchmark = true;
        } else if (std.mem.eql(u8, arg, "--benchmark-load")) {
            options.benchmark_load = true;
        } else if (std.mem.eql(u8, arg, "--sidebar-config")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.sidebar_config = try allocator.dupe(u8, args[i]);
        } else if (std.mem.eql(u8, arg, "--external-webview")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const name = args[i];
            if (name.len == 0 or name.len > 64 or options.external_webview != null) return CliError.InvalidArgument;
            for (name) |c| {
                if (!(std.ascii.isAlphanumeric(c) or c == '.' or c == '_' or c == '-')) return CliError.InvalidArgument;
            }
            options.external_webview = try allocator.dupe(u8, name);
        } else if (std.mem.eql(u8, arg, "--external-cookie-relay")) {
            if (i + 2 >= args.len) return CliError.MissingValue;
            if (options.external_cookie_socket != null) return CliError.InvalidArgument;
            const socket = args[i + 1];
            const name = args[i + 2];
            if (socket.len < 2 or socket.len > 103 or socket[0] != '/' or
                std.mem.indexOfAny(u8, socket, "\r\n\t") != null or !std.unicode.utf8ValidateSlice(socket) or
                name.len == 0 or name.len > 128) return CliError.InvalidArgument;
            for (name) |c| {
                if (!(std.ascii.isAlphanumeric(c) or c == '_' or c == '-')) return CliError.InvalidArgument;
            }
            options.external_cookie_socket = try allocator.dupe(u8, socket);
            options.external_cookie_name = try allocator.dupe(u8, name);
            i += 2;
        } else if (std.mem.eql(u8, arg, "--external-return-label")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            const label = args[i];
            if (label.len == 0 or label.len > 160 or options.external_return_label != null or
                std.mem.indexOfAny(u8, label, "\r\n\t") != null or !std.unicode.utf8ValidateSlice(label))
                return CliError.InvalidArgument;
            options.external_return_label = try allocator.dupe(u8, label);
        } else if (std.mem.eql(u8, arg, "--icon")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            try replaceOwned(allocator, &options.icon, args[i]);
        } else if (std.mem.eql(u8, arg, "--app-name")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            try replaceOwned(allocator, &options.app_name, args[i]);
        } else if (std.mem.eql(u8, arg, "--frame-autosave")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            try replaceOwned(allocator, &options.frame_autosave, args[i]);
        } else if (std.mem.eql(u8, arg, "--capabilities")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            options.capabilities_enforced = true;
            try replaceOwned(allocator, &options.capabilities, args[i]);
        } else if (std.mem.eql(u8, arg, "--fs-root")) {
            i += 1;
            if (i >= args.len) return CliError.MissingValue;
            if (args[i].len == 0 or options.fs_roots.len >= 16) return CliError.InvalidArgument;
            const grown = try allocator.alloc([]const u8, options.fs_roots.len + 1);
            errdefer allocator.free(grown);
            @memcpy(grown[0..options.fs_roots.len], options.fs_roots);
            grown[options.fs_roots.len] = try allocator.dupe(u8, args[i]);
            if (options.fs_roots.len > 0) allocator.free(options.fs_roots);
            options.fs_roots = grown;
        } else if (!std.mem.startsWith(u8, arg, "--")) {
            // Treat as positional URL argument
            if (options.url == null) {
                options.url = try allocator.dupe(u8, arg);
            }
        }
    }

    if (options.external_return_label != null and options.external_webview == null)
        return CliError.InvalidArgument;
    if (options.external_cookie_socket != null and options.external_webview == null)
        return CliError.InvalidArgument;
    if (options.external_webview != null) {
        const url = options.url orelse return CliError.InvalidArgument;
        const uri = std.Uri.parse(url) catch return CliError.InvalidArgument;
        const is_web = std.ascii.eqlIgnoreCase(uri.scheme, "https") or std.ascii.eqlIgnoreCase(uri.scheme, "http");
        if (options.external_cookie_socket != null and !std.ascii.eqlIgnoreCase(uri.scheme, "https"))
            return CliError.InvalidArgument;
        if (!is_web or uri.host == null or uri.user != null or uri.password != null or
            options.html != null or options.backend_executable != null or options.native_sidebar or
            options.system_tray or options.hot_reload or options.benchmark or options.benchmark_load or
            options.eval_source != null or options.eval_file != null)
            return CliError.InvalidArgument;
    }

    debugPrint("[CLI DEBUG] Final options: titlebar_hidden={}, frameless={}, transparent={}\n", .{
        options.titlebar_hidden,
        options.frameless,
        options.transparent,
    });

    return options;
}

fn printHelp() void {
    writeStdout(
        \\
        \\⚡ Craft - Build desktop apps with web languages
        \\
        \\Usage: craft [OPTIONS] [URL]
        \\
        \\Window Content:
        \\  -u, --url <URL>          Load URL in the window
        \\      --external-webview <NAME>   Load a web URL with a separate persistent store and no native bridge (macOS 14+)
        \\      --external-return-label <LABEL>  Replace Settings with a native return action (exit 42). Requires --external-webview.
        \\      --external-cookie-relay <SOCKET> <COOKIE>  Relay requests and one secure HttpOnly cookie to a private Unix socket from the HTTPS main frame (macOS).
        \\      --deep-link <URL>    Deliver a protocol URL to the page without navigating to it
        \\      --single-instance <ID>  Windows and Linux: keep one running instance per ID; a
        \\                           later launch brings it forward and hands it its arguments
        \\      --instance-arg <VALUE>  An argument for the running instance (repeatable)
        \\      --html <HTML>        Load HTML content directly
        \\      --html-file <PATH>   Load HTML content from a file
        \\
        \\Window Appearance:
        \\  -t, --title <TITLE>      Window title (default: "Craft App")
        \\  -w, --width <WIDTH>      Window width (default: 1200)
        \\      --height <HEIGHT>    Window height (default: 800)
        \\  -x, --x <X>              Window x position (default: centered)
        \\  -y, --y <Y>              Window y position (default: centered)
        \\
        \\Window Style:
        \\      --frameless          Create frameless window
        \\      --transparent        Make window transparent
        \\      --always-on-top      Keep window always on top
        \\  -f, --fullscreen         Start in fullscreen mode
        \\      --no-resize          Disable window resizing
        \\
        \\Theme:
        \\      --dark               Force dark mode
        \\      --light              Force light mode
        \\
        \\Features:
        \\      --hot-reload         Enable hot reload support
        \\      --system-tray        Show system tray icon
        \\      --hide-dock-icon     Hide dock icon (menubar-only mode, macOS)
        \\      --menubar-only       Menubar-only mode (no window, system tray only)
        \\      --tray-popover       The window is the status item's popover (macOS):
        \\                           clicking the item opens it underneath, on the
        \\                           popover material with rounded corners, and
        \\                           clicking anywhere else closes it. Implies
        \\                           --system-tray --frameless --headless
        \\                           --no-resize --web-window-material
        \\                           --hide-dock-icon. The page gets no
        \\                           craft:tray:click; craft.window.show() and
        \\                           hide() open and close it in place.
        \\      --log-file <PATH>    Append craft's own log to this file as well as
        \\                           stderr. Captures everything craft logs through
        \\                           std.log; debug-mode std.debug.print tracing is
        \\                           not included.
        \\      --log-json           One JSON object per record instead of a line.
        \\      --log-level <LEVEL>  debug, info, warn, error, fatal or off
        \\                           (default info).
        \\      --log-quiet          Write only to --log-file, leaving stderr alone.
        \\      --keep-running       Stay running after the last window closes.
        \\                           The default for tray and menubar-only apps;
        \\                           an ordinary windowed app quits.
        \\      --quit-on-close      Quit when the last window closes, even for
        \\                           a tray app.
        \\      --dev-tools          Enable WebKit DevTools and make the webview
        \\                           inspectable from Safari's Develop menu
        \\      --no-devtools        Disable WebKit DevTools
        \\      --titlebar-hidden    Hide window titlebar
        \\      --native-sidebar     Use native macOS sidebar (Finder-style)
        \\      --web-sidebar-material
        \\                          Draw native macOS sidebar material behind the
        \\                          leading strip of the web view, and paint the
        \\                          rest opaque. Finder's arrangement.
        \\      --web-window-material
        \\                          Draw that same material behind the whole web
        \\                          view, with nothing opaque and no tint: the page
        \\                          washes it with its own background, which is the
        \\                          only wash that knows the page's colour scheme.
        \\      --web-sidebar-width <W>
        \\                          Web sidebar material width in pixels (default: 286)
        \\      --persistent-storage
        \\                          Keep localStorage, IndexedDB and cookies across
        \\                          launches, and share them between windows.
        \\      --no-web-chrome-controls
        \\                          Do not draw Craft's sidebar toggle and history
        \\                          arrows beside the window buttons.
        \\      --web-sidebar-material-opacity <N>
        \\                          White/dark tint over web sidebar material, 0..1 (default: 0.78).
        \\                          --web-sidebar-material only.
        \\      --sidebar-config <J> Sidebar JSON configuration
        \\      --sidebar-width <W>  Sidebar width in pixels (default: 220)
        \\      --icon <PATH>        Path to dock icon image (PNG/JPG/ICNS)
        \\      --headless           Build the window without showing it (macOS).
        \\                           The page loads and runs JavaScript as normal.
        \\                           It does NOT animate: an unshown window does
        \\                           not drive the compositor, so requestAnimation-
        \\                           Frame stops after one frame and page timers
        \\                           fall to roughly 1Hz. Drive the page with
        \\                           explicit calls; do not wait for it to settle.
        \\      --app-name <NAME>    Name in the menu bar and in About/Hide/Quit
        \\                           (macOS; defaults to the executable name)
        \\      --frame-autosave <NAME>
        \\                           Remember window size and position across
        \\                           launches under NAME (macOS). --width/--height/
        \\                           --x/--y become first-launch defaults.
        \\
        \\Debugging:
        \\      --debug              Enable debug output
        \\      --benchmark          Benchmark mode: create window, print "ready", exit
        \\      --benchmark-load     Full load benchmark: install bridge, wait for didFinishNavigation, print "ready", exit
        \\
        \\Information:
        \\      --eval <SOURCE>      Run JavaScript on craft's own runtime and exit (no window)
        \\      --eval-file <FILE>   Same, reading the script from a file
        \\      --timing             Print startup phase timings (process, window, webview, load)
        \\  -h, --help               Show this help message
        \\  -v, --version            Show version information
        \\      --runtime-profile    Show full or webview runtime profile
        \\      --distribution       Show direct or app-store runtime distribution
        \\
        \\Examples:
        \\  craft http://localhost:3000
        \\  craft --url http://example.com --width 800 --height 600
        \\  craft --url http://localhost:3000 --title "My App" --frameless
        \\  craft --html "<h1>Hello, World!</h1>" --width 400 --height 300
        \\  craft --html-file ./dist/index.html --menubar-only
        \\  craft http://localhost:3000 --x 100 --y 100 --fullscreen
        \\  craft http://localhost:3000 --transparent --always-on-top
        \\  craft http://localhost:3000 --dark --hot-reload
        \\  craft http://localhost:3000 --system-tray --light
        \\  craft http://localhost:3000 --native-sidebar --sidebar-width 250
        \\  craft http://localhost:3000 --app-name "My App"
        \\  craft http://localhost:3000 --frame-autosave main
        \\
        \\For more information, visit: https://github.com/home-lang/craft
        \\
        \\
    , .{});
}

fn printVersion() void {
    const target = @import("builtin").target;
    const platform_name = switch (target.os.tag) {
        .macos => "macOS",
        .linux => "Linux",
        .windows => "Windows",
        else => "Unknown",
    };

    const build_opts = @import("build_options");
    const version = if (@hasDecl(build_opts, "version")) build_opts.version else "0.0.0";
    var buffer: [128]u8 = undefined;
    const output = formatVersion(&buffer, version, platform_name) catch {
        std.debug.print("craft: could not format version output\n", .{});
        return;
    };
    writeStdout("{s}", .{output});
}

fn writeStdout(comptime format: []const u8, args: anytype) void {
    var buffer: [8192]u8 = undefined;
    const output = std.fmt.bufPrint(&buffer, format, args) catch {
        std.debug.print("craft: output exceeded the CLI buffer\n", .{});
        return;
    };

    if (comptime builtin.os.tag != .windows) {
        var written: usize = 0;
        while (written < output.len) {
            const n = std.c.write(1, output[written..].ptr, output.len - written);
            if (n <= 0) break;
            written += @intCast(n);
        }
        return;
    }

    var threaded: std.Io.Threaded = .init(std.heap.page_allocator, .{ .environ = .empty });
    defer threaded.deinit();
    std.Io.File.stdout().writeStreamingAll(threaded.io(), output) catch |err| {
        std.debug.print("craft: stdout write failed: {}\n", .{err});
    };
}

pub fn formatVersion(buffer: []u8, version: []const u8, platform_name: []const u8) ![]const u8 {
    return std.fmt.bufPrint(
        buffer,
        "craft version {s}\nBuilt with Zig {s}\nPlatform: {s}\n\n",
        .{ version, builtin.zig_version_string, platform_name },
    );
}

test "a manifest can ask the app to outlive its window" {
    const source =
        \\{"title":"Tray thing","keepRunning":true}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    var options = WindowOptions{};
    // Null before, so the shape decides. That distinction is the whole point
    // of the optional: `false` is "quit", not "nobody said".
    try std.testing.expectEqual(@as(?bool, null), options.keep_running);
    applyScalarConfig(parsed.value, &options);
    try std.testing.expectEqual(@as(?bool, true), options.keep_running);
}

test "a manifest that says nothing about it leaves the decision to the shape" {
    const source =
        \\{"title":"Plain"}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expectEqual(@as(?bool, null), options.keep_running);
}

test "--keep-running and --quit-on-close both say so explicitly" {
    {
        var args = [_][:0]const u8{ "craft", "--keep-running" };
        const options = try parseArgs(std.testing.allocator, &args);
        try std.testing.expectEqual(@as(?bool, true), options.keep_running);
    }
    {
        var args = [_][:0]const u8{ "craft", "--quit-on-close" };
        const options = try parseArgs(std.testing.allocator, &args);
        // Not null: a tray app passing this has said something, and the shape
        // must not overrule it.
        try std.testing.expectEqual(@as(?bool, false), options.keep_running);
    }
    {
        var args = [_][:0]const u8{"craft"};
        const options = try parseArgs(std.testing.allocator, &args);
        try std.testing.expectEqual(@as(?bool, null), options.keep_running);
    }
}

test "the last of the two flags wins" {
    var args = [_][:0]const u8{ "craft", "--keep-running", "--quit-on-close" };
    const options = try parseArgs(std.testing.allocator, &args);
    try std.testing.expectEqual(@as(?bool, false), options.keep_running);
}

test "the logging flags are parsed" {
    var args = [_][:0]const u8{ "craft", "--log-file", "/tmp/craft.log", "--log-json", "--log-level", "debug", "--log-quiet" };
    const options = try parseArgs(std.testing.allocator, &args);
    defer {
        var o = options;
        freeOptionStrings(std.testing.allocator, &o);
    }
    try std.testing.expectEqualStrings("/tmp/craft.log", options.log_file.?);
    try std.testing.expect(options.log_json);
    try std.testing.expectEqualStrings("debug", options.log_level.?);
    try std.testing.expect(options.log_quiet);
}

test "logging is off unless asked for" {
    var args = [_][:0]const u8{"craft"};
    const options = try parseArgs(std.testing.allocator, &args);
    try std.testing.expectEqual(@as(?[]const u8, null), options.log_file);
    try std.testing.expectEqual(@as(?[]const u8, null), options.log_level);
    try std.testing.expect(!options.log_json);
    try std.testing.expect(!options.log_quiet);
}

test "--log-file without a value is an error, not a silent default" {
    var args = [_][:0]const u8{ "craft", "--log-file" };
    try std.testing.expectError(CliError.MissingValue, parseArgs(std.testing.allocator, &args));
}

test "--capabilities with a value configures the launch" {
    const args = [_][:0]const u8{ "craft", "--capabilities", "none" };
    var options = try parseArgs(std.testing.allocator, &args);
    defer freeOptionStrings(std.testing.allocator, &options);
    try std.testing.expect(options.capabilities_enforced);
    try std.testing.expectEqualStrings("none", options.capabilities.?);
}

test "--single-instance collects the id and every instance argument" {
    var args = [_][:0]const u8{ "craft", "--single-instance", "org.example.app", "--instance-arg", "/tmp/a b", "--instance-arg", "--flag", "--relaunch-wait-pid", "4242" };
    var options = try parseArgs(std.testing.allocator, &args);
    defer freeOptionStrings(std.testing.allocator, &options);
    try std.testing.expectEqualStrings("org.example.app", options.single_instance.?);
    try std.testing.expectEqual(@as(usize, 2), options.instance_args.len);
    try std.testing.expectEqualStrings("/tmp/a b", options.instance_args[0]);
    try std.testing.expectEqualStrings("--flag", options.instance_args[1]);
    try std.testing.expectEqual(@as(?u32, 4242), options.relaunch_wait_pid);
    var missing = [_][:0]const u8{ "craft", "--single-instance" };
    try std.testing.expectError(CliError.MissingValue, parseArgs(std.testing.allocator, &missing));
    var empty = [_][:0]const u8{ "craft", "--single-instance", "" };
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(std.testing.allocator, &empty));
}

test "--deep-link preserves the page URL and rejects a missing link" {
    var args = [_][:0]const u8{ "craft", "--url", "https://app.example", "--deep-link", "myapp://open/42" };
    const options = try parseArgs(std.testing.allocator, &args);
    defer {
        var owned = options;
        freeOptionStrings(std.testing.allocator, &owned);
    }
    try std.testing.expectEqualStrings("https://app.example", options.url.?);
    try std.testing.expectEqualStrings("myapp://open/42", options.deep_link.?);
    var missing = [_][:0]const u8{ "craft", "--deep-link" };
    try std.testing.expectError(CliError.MissingValue, parseArgs(std.testing.allocator, &missing));
}

test "a manifest can ask for a log file" {
    const source =
        \\{"title":"Probe","logFile":"/var/log/app.log","logLevel":"warn","logJson":true}
    ;
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, source, .{
        .ignore_unknown_fields = true,
        .allocate = .alloc_always,
    });
    defer parsed.deinit();

    // The path and level are applied inside `loadBundleConfig`, which reads the
    // filesystem; what is checkable here is that the manifest keys decode and
    // that the scalar reaches the options.
    try std.testing.expectEqualStrings("/var/log/app.log", parsed.value.logFile.?);
    try std.testing.expectEqualStrings("warn", parsed.value.logLevel.?);

    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expect(options.log_json);
}

test "bundle corner radius is independent of private WebKit transparency" {
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, "{\"cornerRadius\":12,\"transparent\":false,\"frameless\":true}", .{});
    defer parsed.deinit();
    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expectEqual(@as(f64, 12), options.corner_radius);
    try std.testing.expect(!options.transparent and options.frameless);
}

test "bundle vibrancy enables full-window material and parses glass" {
    const parsed = try std.json.parseFromSlice(BundleConfig, std.testing.allocator, "{\"vibrancy\":\"glass\",\"cornerRadius\":12,\"frameless\":true,\"transparent\":true}", .{});
    defer parsed.deinit();
    var options = WindowOptions{};
    applyScalarConfig(parsed.value, &options);
    try std.testing.expectEqualStrings("glass", options.vibrancy.?);
    try std.testing.expect(options.web_window_material and options.transparent and options.frameless);
    try std.testing.expectEqual(@as(f64, 12), options.corner_radius);
}

test "--vibrancy sets window vibrancy and rejects unknown materials" {
    const a = std.testing.allocator;
    var args = [_][:0]const u8{ "craft", "--vibrancy", "glass" };
    var options = try parseArgs(a, &args);
    defer freeOptionStrings(a, &options);
    try std.testing.expectEqualStrings("glass", options.vibrancy.?);
    try std.testing.expect(options.web_window_material);

    var bad = [_][:0]const u8{ "craft", "--vibrancy", "not-a-material" };
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, &bad));
}

test "external webviews require a web URL and a valid store name" {
    const allocator = std.testing.allocator;
    var args = [_][:0]const u8{ "craft", "--external-webview", "my-session", "--url", "https://example.com/pair" };
    var options = try parseArgs(allocator, &args);
    defer freeOptionStrings(allocator, &options);
    try std.testing.expectEqualStrings("my-session", options.external_webview.?);

    args[2] = "../invalid";
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(allocator, &args));
    args[2] = "my-session";
    for ([_][:0]const u8{ "file:///example", "https://user:pass@example.com", "https:relative" }) |url| {
        args[4] = url;
        try std.testing.expectError(CliError.InvalidArgument, parseArgs(allocator, &args));
    }
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(allocator, args[0..3]));
    var tray = [_][:0]const u8{ "craft", "--external-webview", "my-session", "--url", "https://example.com", "--system-tray" };
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(allocator, &tray));
}

test "the native return action is restricted to isolated external webviews" {
    const a = std.testing.allocator;
    var args = [_][:0]const u8{ "craft", "--external-return-label", "Open Local Environment", "--url", "https://example.com", "--external-webview", "remote" };
    var options = try parseArgs(a, &args);
    defer freeOptionStrings(a, &options);
    try std.testing.expectEqualStrings("Open Local Environment", options.external_return_label.?);
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, args[0..5]));
    args[2] = "invalid\nlabel";
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, &args));
}

test "the external cookie relay requires an isolated HTTPS window and a local socket path" {
    const a = std.testing.allocator;
    var args = [_][:0]const u8{ "craft", "--external-cookie-relay", "/tmp/private/relay.sock", "session_token", "--url", "https://example.com", "--external-webview", "remote" };
    var options = try parseArgs(a, &args);
    defer freeOptionStrings(a, &options);
    try std.testing.expectEqualStrings("/tmp/private/relay.sock", options.external_cookie_socket.?);
    try std.testing.expectEqualStrings("session_token", options.external_cookie_name.?);
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, args[0..6]));
    args[5] = "http://example.com";
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, &args));
    args[5] = "https://example.com";
    args[2] = "relative.sock";
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, &args));
    args[2] = "/tmp/private/relay.sock";
    args[3] = "a=b";
    try std.testing.expectError(CliError.InvalidArgument, parseArgs(a, &args));
}
