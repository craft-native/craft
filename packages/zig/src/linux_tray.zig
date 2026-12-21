const std = @import("std");
const builtin = @import("builtin");
const io_context = @import("io_context.zig");
const tray_menu = @import("tray_menu.zig");

// dlopen/dlsym/dlclose wrappers. Gated to Linux because (a) this file's
// callers are all behind `if (builtin.os.tag == .linux)` so they never run
// on macOS, and (b) Zig 0.17 removed @cImport from the build-exe path, so
// the bare `@cImport(@cInclude("dlfcn.h"))` form would fail at parse time
// even though it's never referenced from a macOS build. Direct extern decls
// avoid both issues.
const dl = if (builtin.os.tag == .linux) struct {
    const RTLD_LAZY: c_int = 0x00001;

    extern "c" fn dlopen(path: [*:0]const u8, mode: c_int) ?*anyopaque;
    extern "c" fn dlsym(handle: ?*anyopaque, symbol: [*:0]const u8) ?*anyopaque;
    extern "c" fn dlclose(handle: ?*anyopaque) c_int;

    fn open(path: [*:0]const u8) ?*anyopaque {
        return dlopen(path, RTLD_LAZY);
    }

    fn sym(handle: ?*anyopaque, symbol: [*:0]const u8) ?*anyopaque {
        return dlsym(handle, symbol);
    }

    fn close(handle: ?*anyopaque) void {
        _ = dlclose(handle);
    }
} else struct {};

pub const ActionCallback = *const fn ([]const u8) void;

var global_action_callback: ?ActionCallback = null;

pub fn setActionCallback(cb: ?ActionCallback) void {
    global_action_callback = cb;
}

fn formatTempIconPath(
    allocator: std.mem.Allocator,
    runtime_dir: ?[]const u8,
    pid: u32,
    seq: u64,
    ext: []const u8,
) ![]u8 {
    const base: []const u8 = if (runtime_dir) |dir| blk: {
        if (dir.len == 0) break :blk "/tmp";
        for (dir) |ch| {
            if (ch < 0x20 or ch == 0x7f) break :blk "/tmp";
        }
        break :blk std.mem.trimEnd(u8, dir, "/");
    } else "/tmp";
    const safe_base = if (base.len > 0) base else "/tmp";
    return std.fmt.allocPrint(allocator, "{s}/craft-tray-{d}-{d}.{s}", .{ safe_base, pid, seq, ext });
}

var temp_icon_seq: std.atomic.Value(u64) = .init(0);

// Only compile on Linux
pub const LinuxTray = if (builtin.os.tag == .linux) LinuxTrayImpl else struct {
    pub fn init(_: std.mem.Allocator, _: []const u8) !LinuxTray {
        return error.UnsupportedPlatform;
    }
    pub fn deinit(_: *LinuxTray) void {}
    pub fn setLabel(_: *LinuxTray, _: []const u8) !void {}
    pub fn setTooltip(_: *LinuxTray, _: []const u8) !void {}
    pub fn setIcon(_: *LinuxTray, _: []const u8) !void {}
    pub fn setIconData(_: *LinuxTray, _: tray_menu.TrayIconFormat, _: []const u8) !void {}
    pub fn setMenu(_: *LinuxTray, _: []const tray_menu.MenuItemConfig) !void {}
    pub fn hide(_: *LinuxTray) void {}
    pub fn show(_: *LinuxTray) void {}
    pub fn getState(_: *const LinuxTray) tray_menu.TrayState {
        return .{};
    }
};

const LinuxTrayImpl = if (builtin.os.tag == .linux) struct {
    // libappindicator3 / libayatana-appindicator3 types
    const AppIndicator = opaque {};
    const GtkMenu = opaque {};
    const GtkMenuItem = opaque {};
    const GtkWidget = opaque {};

    const AppIndicatorCategory = enum(c_int) {
        application = 0,
        communications = 1,
        system = 2,
        hardware = 3,
        other = 4,
    };

    const AppIndicatorStatus = enum(c_int) {
        passive = 0,
        active = 1,
        attention = 2,
    };

    // Function pointers (dynamically loaded)
    var libappindicator: ?*anyopaque = null;
    var libgtk: ?*anyopaque = null;
    var libgobject: ?*anyopaque = null;
    var initialized = false;

    // AppIndicator function pointers
    var app_indicator_new: ?*const fn (
        id: [*:0]const u8,
        icon_name: [*:0]const u8,
        category: AppIndicatorCategory,
    ) callconv(.c) ?*AppIndicator = null;

    var app_indicator_set_status: ?*const fn (
        indicator: *AppIndicator,
        status: AppIndicatorStatus,
    ) callconv(.c) void = null;

    var app_indicator_set_menu: ?*const fn (
        indicator: *AppIndicator,
        menu: *GtkMenu,
    ) callconv(.c) void = null;

    var app_indicator_set_label: ?*const fn (
        indicator: *AppIndicator,
        label: [*:0]const u8,
        guide: [*:0]const u8,
    ) callconv(.c) void = null;

    var app_indicator_set_icon: ?*const fn (
        indicator: *AppIndicator,
        icon_name: [*:0]const u8,
    ) callconv(.c) void = null;

    // GTK & GObject function pointers
    var gtk_init: ?*const fn (argc: ?*c_int, argv: ?*[*][*:0]u8) callconv(.c) void = null;
    var gtk_menu_new: ?*const fn () callconv(.c) ?*GtkMenu = null;
    var gtk_menu_item_new_with_label: ?*const fn (label: [*:0]const u8) callconv(.c) ?*GtkMenuItem = null;
    var gtk_check_menu_item_new_with_label: ?*const fn (label: [*:0]const u8) callconv(.c) ?*GtkMenuItem = null;
    var gtk_check_menu_item_set_active: ?*const fn (item: *GtkMenuItem, is_active: c_int) callconv(.c) void = null;
    var gtk_separator_menu_item_new: ?*const fn () callconv(.c) ?*GtkMenuItem = null;
    var gtk_menu_item_set_submenu: ?*const fn (item: *GtkMenuItem, submenu: *GtkMenu) callconv(.c) void = null;
    var gtk_menu_shell_append: ?*const fn (shell: *GtkMenu, child: *GtkWidget) callconv(.c) void = null;
    var gtk_widget_set_sensitive: ?*const fn (widget: *GtkWidget, sensitive: c_int) callconv(.c) void = null;
    var gtk_widget_show_all: ?*const fn (widget: *GtkWidget) callconv(.c) void = null;
    var gtk_widget_destroy: ?*const fn (widget: *GtkWidget) callconv(.c) void = null;
    var g_signal_connect_data: ?*const fn (
        instance: *anyopaque,
        detailed_signal: [*:0]const u8,
        c_handler: *const anyopaque,
        data: ?*anyopaque,
        destroy_data: ?*anyopaque,
        connect_flags: c_int,
    ) callconv(.c) c_ulong = null;

    indicator: *AppIndicator,
    menu: *GtkMenu,
    allocator: std.mem.Allocator,
    action_strings: std.ArrayListUnmanaged([:0]u8) = .empty,
    title_copy: ?[]u8 = null,
    tooltip_copy: ?[]u8 = null,
    temp_icon_path: ?[]u8 = null,
    visible: bool = true,
    has_icon: bool = true,

    fn onMenuItemActivated(_: *anyopaque, data: ?*anyopaque) callconv(.c) void {
        const ptr = data orelse return;
        const action = std.mem.span(@as([*:0]const u8, @ptrCast(ptr)));
        if (global_action_callback) |cb| {
            cb(action);
        } else {
            tray_menu.enqueuePendingAction(action);
        }
    }

    fn loadLibraries() !void {
        if (initialized) return;

        // Support both Ayatana AppIndicator (Debian/Ubuntu 22.04+) and legacy libappindicator3.
        libappindicator = dl.open("libayatana-appindicator3.so.1") orelse
            dl.open("libappindicator3.so.1") orelse
            dl.open("libappindicator3.so") orelse
            return error.AppIndicatorNotFound;

        libgtk = dl.open("libgtk-3.so.0") orelse
            dl.open("libgtk-3.so") orelse
            return error.GtkNotFound;

        app_indicator_new = @ptrCast(@alignCast(dl.sym(libappindicator, "app_indicator_new") orelse return error.SymbolNotFound));
        app_indicator_set_status = @ptrCast(@alignCast(dl.sym(libappindicator, "app_indicator_set_status") orelse return error.SymbolNotFound));
        app_indicator_set_menu = @ptrCast(@alignCast(dl.sym(libappindicator, "app_indicator_set_menu") orelse return error.SymbolNotFound));
        app_indicator_set_label = @ptrCast(@alignCast(dl.sym(libappindicator, "app_indicator_set_label") orelse return error.SymbolNotFound));
        app_indicator_set_icon = @ptrCast(@alignCast(dl.sym(libappindicator, "app_indicator_set_icon") orelse return error.SymbolNotFound));

        gtk_init = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_init") orelse return error.SymbolNotFound));
        gtk_menu_new = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_menu_new") orelse return error.SymbolNotFound));
        gtk_menu_item_new_with_label = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_menu_item_new_with_label") orelse return error.SymbolNotFound));
        gtk_check_menu_item_new_with_label = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_check_menu_item_new_with_label") orelse return error.SymbolNotFound));
        gtk_check_menu_item_set_active = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_check_menu_item_set_active") orelse return error.SymbolNotFound));
        gtk_separator_menu_item_new = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_separator_menu_item_new") orelse return error.SymbolNotFound));
        gtk_menu_item_set_submenu = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_menu_item_set_submenu") orelse return error.SymbolNotFound));
        gtk_menu_shell_append = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_menu_shell_append") orelse return error.SymbolNotFound));
        gtk_widget_set_sensitive = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_widget_set_sensitive") orelse return error.SymbolNotFound));
        gtk_widget_show_all = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_widget_show_all") orelse return error.SymbolNotFound));
        gtk_widget_destroy = @ptrCast(@alignCast(dl.sym(libgtk, "gtk_widget_destroy") orelse return error.SymbolNotFound));

        const connect_sym = dl.sym(libgtk, "g_signal_connect_data") orelse blk: {
            libgobject = dl.open("libgobject-2.0.so.0") orelse dl.open("libgobject-2.0.so");
            break :blk if (libgobject) |gobj| dl.sym(gobj, "g_signal_connect_data") else null;
        };
        g_signal_connect_data = @ptrCast(@alignCast(connect_sym orelse return error.SymbolNotFound));

        gtk_init.?(null, null);
        initialized = true;
    }

    pub fn init(allocator: std.mem.Allocator, title: []const u8) !LinuxTrayImpl {
        try loadLibraries();

        const id = try @import("memory.zig").dupeZ(allocator, u8, "craft-app");
        defer allocator.free(id);

        const icon_name = try @import("memory.zig").dupeZ(allocator, u8, "application-default-icon");
        defer allocator.free(icon_name);

        const indicator = app_indicator_new.?(
            id.ptr,
            icon_name.ptr,
            .application,
        ) orelse return error.FailedToCreateIndicator;

        var tray = LinuxTrayImpl{
            .indicator = indicator,
            .menu = undefined,
            .allocator = allocator,
        };
        errdefer tray.clearActionStrings();

        const default_items = [_]tray_menu.MenuItemConfig{
            .{ .label = "Show Window", .action = "show" },
            .{ .type = "separator" },
            .{ .label = "Quit", .action = "quit" },
        };
        tray.menu = try tray.buildGtkMenu(&default_items, &tray.action_strings);
        app_indicator_set_menu.?(indicator, tray.menu);

        try tray.setLabel(title);
        app_indicator_set_status.?(indicator, .active);
        return tray;
    }

    fn clearActionStrings(self: *LinuxTrayImpl) void {
        for (self.action_strings.items) |s| self.allocator.free(s);
        self.action_strings.deinit(self.allocator);
        self.action_strings = .empty;
    }

    fn buildGtkMenu(
        self: *LinuxTrayImpl,
        items: []const tray_menu.MenuItemConfig,
        owned_actions: *std.ArrayListUnmanaged([:0]u8),
    ) !*GtkMenu {
        const menu = gtk_menu_new.?() orelse return error.FailedToCreateMenu;
        errdefer gtk_widget_destroy.?(@ptrCast(menu));

        for (items) |item| {
            if (std.mem.eql(u8, item.type, "separator")) {
                const sep = gtk_separator_menu_item_new.?() orelse return error.FailedToCreateMenuItem;
                gtk_menu_shell_append.?(menu, @ptrCast(sep));
                continue;
            }
            const label = item.label orelse "";
            const label_z = try @import("memory.zig").dupeZ(self.allocator, u8, label);
            defer self.allocator.free(label_z);

            const is_check = std.mem.eql(u8, item.type, "checkbox") or std.mem.eql(u8, item.type, "radio");
            const menu_item = (if (is_check)
                gtk_check_menu_item_new_with_label.?(label_z.ptr)
            else
                gtk_menu_item_new_with_label.?(label_z.ptr)) orelse return error.FailedToCreateMenuItem;

            if (is_check) {
                gtk_check_menu_item_set_active.?(menu_item, if (item.checked) 1 else 0);
            }
            if (!item.enabled) {
                gtk_widget_set_sensitive.?(@ptrCast(menu_item), 0);
            }
            if (item.submenu) |sub_items| {
                const sub_menu = try self.buildGtkMenu(sub_items, owned_actions);
                gtk_menu_item_set_submenu.?(menu_item, sub_menu);
            } else if (item.action orelse item.id) |action| {
                if (action.len > 0) {
                    const action_z = try @import("memory.zig").dupeZ(self.allocator, u8, action);
                    errdefer self.allocator.free(action_z);
                    try owned_actions.append(self.allocator, action_z);
                    _ = g_signal_connect_data.?(
                        @ptrCast(menu_item),
                        "activate",
                        @ptrCast(&onMenuItemActivated),
                        @ptrCast(action_z.ptr),
                        null,
                        0,
                    );
                }
            }
            gtk_menu_shell_append.?(menu, @ptrCast(menu_item));
        }
        gtk_widget_show_all.?(@ptrCast(menu));
        return menu;
    }

    pub fn setMenu(self: *LinuxTrayImpl, items: []const tray_menu.MenuItemConfig) !void {
        var next_actions: std.ArrayListUnmanaged([:0]u8) = .empty;
        errdefer {
            for (next_actions.items) |s| self.allocator.free(s);
            next_actions.deinit(self.allocator);
        }
        const next_menu = try self.buildGtkMenu(items, &next_actions);
        const old_menu = self.menu;
        app_indicator_set_menu.?(self.indicator, next_menu);
        self.menu = next_menu;
        gtk_widget_destroy.?(@ptrCast(old_menu));
        self.clearActionStrings();
        self.action_strings = next_actions;
    }

    fn removeTempIcon(self: *LinuxTrayImpl) void {
        if (self.temp_icon_path) |path| {
            std.Io.Dir.cwd().deleteFile(io_context.get(), path) catch {};
            self.allocator.free(path);
            self.temp_icon_path = null;
        }
    }

    pub fn deinit(self: *LinuxTrayImpl) void {
        app_indicator_set_status.?(self.indicator, .passive);
        gtk_widget_destroy.?(@ptrCast(self.menu));
        self.clearActionStrings();
        self.removeTempIcon();
        if (self.title_copy) |s| self.allocator.free(s);
        if (self.tooltip_copy) |s| self.allocator.free(s);
    }

    pub fn setLabel(self: *LinuxTrayImpl, label: []const u8) !void {
        const copy = try self.allocator.dupe(u8, label);
        errdefer self.allocator.free(copy);
        const label_z = try @import("memory.zig").dupeZ(self.allocator, u8, label);
        defer self.allocator.free(label_z);

        app_indicator_set_label.?(self.indicator, label_z.ptr, label_z.ptr);
        if (self.title_copy) |old| self.allocator.free(old);
        self.title_copy = copy;
    }

    pub fn setTooltip(self: *LinuxTrayImpl, tooltip: []const u8) !void {
        const copy = try self.allocator.dupe(u8, tooltip);
        if (self.tooltip_copy) |old| self.allocator.free(old);
        self.tooltip_copy = copy;
        // AppIndicator exposes label text rather than a separate hover tooltip;
        // update the label only if no explicit title was set yet.
        if (self.title_copy == null or self.title_copy.?.len == 0) {
            try self.setLabel(tooltip);
        }
    }

    pub fn setIcon(self: *LinuxTrayImpl, icon_path: []const u8) !void {
        const icon_z = try @import("memory.zig").dupeZ(self.allocator, u8, icon_path);
        defer self.allocator.free(icon_z);

        app_indicator_set_icon.?(self.indicator, icon_z.ptr);
        self.removeTempIcon();
        self.has_icon = icon_path.len > 0;
    }

    pub fn setIconData(self: *LinuxTrayImpl, format: tray_menu.TrayIconFormat, bytes: []const u8) !void {
        if (bytes.len == 0 or bytes.len > tray_menu.max_icon_bytes) return error.InvalidIconData;
        const runtime_dir: ?[]const u8 = if (std.c.getenv("XDG_RUNTIME_DIR")) |raw| std.mem.span(raw) else null;
        const pid: u32 = @intCast(std.os.linux.getpid());
        const io = io_context.get();
        const cwd = std.Io.Dir.cwd();

        var attempt: usize = 0;
        const path = while (attempt < 8) : (attempt += 1) {
            const seq = temp_icon_seq.fetchAdd(1, .monotonic);
            const candidate = try formatTempIconPath(self.allocator, runtime_dir, pid, seq, format.extension());
            errdefer self.allocator.free(candidate);

            const file = cwd.createFile(io, candidate, .{
                .exclusive = true,
                .permissions = .fromMode(0o600),
            }) catch |err| switch (err) {
                error.PathAlreadyExists => {
                    self.allocator.free(candidate);
                    continue;
                },
                else => return err,
            };
            errdefer cwd.deleteFile(io, candidate) catch {};
            {
                defer file.close(io);
                try file.writeStreamingAll(io, bytes);
            }
            break candidate;
        } else return error.PathAlreadyExists;
        errdefer {
            cwd.deleteFile(io, path) catch {};
            self.allocator.free(path);
        }

        const path_z = try @import("memory.zig").dupeZ(self.allocator, u8, path);
        defer self.allocator.free(path_z);

        app_indicator_set_icon.?(self.indicator, path_z.ptr);
        self.removeTempIcon();
        self.temp_icon_path = path;
        self.has_icon = true;
    }

    pub fn hide(self: *LinuxTrayImpl) void {
        app_indicator_set_status.?(self.indicator, .passive);
        self.visible = false;
    }

    pub fn show(self: *LinuxTrayImpl) void {
        app_indicator_set_status.?(self.indicator, .active);
        self.visible = true;
    }

    pub fn getState(self: *const LinuxTrayImpl) tray_menu.TrayState {
        return .{
            .title = self.title_copy orelse "",
            .tooltip = self.tooltip_copy orelse "",
            .visible = self.visible,
            .has_icon = self.has_icon,
        };
    }

    pub fn unloadLibraries() void {
        if (libappindicator) |lib| {
            dl.close(lib);
            libappindicator = null;
        }
        if (libgobject) |lib| {
            dl.close(lib);
            libgobject = null;
        }
        if (libgtk) |lib| {
            dl.close(lib);
            libgtk = null;
        }
        initialized = false;
    }
} else struct {};

test "formatTempIconPath prefers XDG_RUNTIME_DIR and sanitizes fallback (#588)" {
    const allocator = std.testing.allocator;
    const with_xdg = try formatTempIconPath(allocator, "/run/user/1000/", 42, 7, "png");
    defer allocator.free(with_xdg);
    try std.testing.expectEqualStrings("/run/user/1000/craft-tray-42-7.png", with_xdg);

    const fallback = try formatTempIconPath(allocator, null, 42, 8, "svg");
    defer allocator.free(fallback);
    try std.testing.expectEqualStrings("/tmp/craft-tray-42-8.svg", fallback);

    const control = try formatTempIconPath(allocator, "/run/bad\ndir", 42, 9, "ico");
    defer allocator.free(control);
    try std.testing.expectEqualStrings("/tmp/craft-tray-42-9.ico", control);
}
