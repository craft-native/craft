const std = @import("std");
pub const bundle_backend = @import("bundle_backend.zig");
pub const security_scope = @import("security_scope.zig");
const builtin = @import("builtin");
// Re-exported so callers in the `root` module (minimal.zig, demo.zig) can
// reach Cocoa wrappers like `setApplicationIcon` without doing their own
// `@import("macos.zig")` — Zig 0.17 forbids a single source file from being
// the root of more than one module.
pub const macos = if (builtin.os.tag == .macos) @import("macos.zig") else struct {};
const BridgeAPI = @import("bridge_api.zig").BridgeAPI;

// Re-export io_context so root modules can access it without dual-module conflicts
/// The host-side logger, and the sink `--log-file` configures.
///
/// Exported here because `minimal.zig` — the executable's root — cannot
/// `@import("log.zig")` directly: a file may belong to only one module per
/// compilation and this one belongs to `craft`. `src/craft.zig` appears to
/// export it as `craft.app.Log`, but that file is not a module root and
/// nothing imports it, so it was never a reachable surface.
pub const Log = @import("log.zig");
pub const Logging = @import("logging.zig");
pub const io_context = @import("io_context.zig");
pub const startup_timing = @import("startup_timing.zig");
pub const desktop_capabilities = @import("desktop_capabilities.zig");
pub const desktop_deep_link = @import("desktop_deep_link.zig");
pub const desktop_instance = @import("desktop_instance.zig");
pub const lifecycle_policy = @import("lifecycle_policy.zig");
pub const desktop_linux = if (builtin.os.tag == .linux) @import("linux.zig") else struct {};
pub const desktop_windows = if (builtin.os.tag == .windows) @import("windows.zig") else struct {};
pub const js_runtime = @import("js_runtime.zig");
pub const metal_surface = @import("metal_surface.zig");
pub const vulkan_surface = @import("vulkan_surface.zig");
pub const graphics = @import("graphics.zig");
pub const renderer = @import("renderer.zig");
pub const gpu = @import("gpu.zig");

/// Host-neutral native layout spike. Platform hosts may consume these frames
/// without importing UIKit, Android, or text-measurement implementation types.
pub const native_layout = @import("native_layout.zig");

// Re-export iOS module (available on all platforms for cross-compilation)
pub const ios = @import("ios.zig");
pub const mobile = @import("mobile.zig");

// Re-export Android module (available on all platforms for cross-compilation)
pub const android = @import("android.zig");
pub const CraftActivity = android.CraftActivity;
pub const AndroidJSBridge = android.JSBridge;
// `AndroidFeatures` was re-exported here. It was ten functions — `showToast`,
// `vibrate`, `requestPermission`, `openURL`, `share`, `setClipboard`,
// `getClipboard`, `hasPermission`, `isNetworkConnected`, `getDeviceInfo` — and
// every one had a body of `_ = param;` and a comment naming the JNI call it
// would have made. `isNetworkConnected` returned true unconditionally and
// `getDeviceInfo` returned a hardcoded "Android Device" on SDK 34, so a caller
// asking about the device got a plausible answer that was never true.

// Re-export API module
pub const api = @import("api.zig");

// Re-export dialogs module
pub const dialogs = @import("dialogs.zig");
pub const Dialog = dialogs.Dialog;
pub const FileDialogOptions = dialogs.FileDialogOptions;
pub const DirectoryDialogOptions = dialogs.DirectoryDialogOptions;
pub const MessageDialogOptions = dialogs.MessageDialogOptions;
pub const ConfirmDialogOptions = dialogs.ConfirmDialogOptions;
pub const DialogResult = dialogs.DialogResult;
pub const CommonDialogs = dialogs.CommonDialogs;
pub const FileFilter = dialogs.FileFilter;

// Re-export notifications module
pub const notifications_module = @import("notifications.zig");
pub const Notifications = notifications_module.Notifications;
pub const NotificationOptions = notifications_module.NotificationOptions;
pub const NotificationAction = notifications_module.NotificationAction;

// Re-export system tray module
pub const tray_module = @import("tray.zig");
pub const SystemTray = tray_module.SystemTray;

// Re-export clipboard module
pub const clipboard_module = @import("bridge_clipboard.zig");
pub const ClipboardBridge = clipboard_module.ClipboardBridge;

// Re-export hot reload module
pub const hotreload_module = @import("hotreload.zig");
pub const HotReload = hotreload_module.HotReload;
pub const HotReloadConfig = hotreload_module.HotReloadConfig;
pub const FileWatcher = hotreload_module.FileWatcher;
pub const ReloadServer = hotreload_module.ReloadServer;
pub const MobileReloadConfig = hotreload_module.MobileReloadConfig;

// Re-export components
pub const components = @import("components.zig");
pub const Component = components.Component;
pub const ComponentProps = components.ComponentProps;
pub const Button = components.Button;
pub const TextInput = components.TextInput;
pub const Chart = components.Chart;
pub const MediaPlayer = components.MediaPlayer;
pub const CodeEditor = components.CodeEditor;
pub const Tabs = components.Tabs;
pub const Modal = components.Modal;
pub const ProgressBar = components.ProgressBar;
pub const Dropdown = components.Dropdown;
pub const Toast = components.Toast;
pub const ToastManager = components.ToastManager;
pub const TreeView = components.TreeView;
pub const DatePicker = components.DatePicker;
pub const DataGrid = components.DataGrid;
pub const Tooltip = components.Tooltip;
pub const Slider = components.Slider;
pub const Autocomplete = components.Autocomplete;
pub const ColorPicker = components.ColorPicker;

/// The window options every platform understands.
///
/// `minimal.zig` builds one `WindowStyle` from the parsed CLI options and
/// passes it on every platform, so this has to carry a field for everything
/// `macos.WindowStyle` carries — including the macOS-only ones, which are
/// accepted and ignored here. A field added to one and not the other is a
/// compile error on the *other* platform only, which on a Mac means a green
/// local build and a broken Linux release. `windowStyleFieldsMatch` below is
/// the check that makes it fail where it can be seen.
///
/// Named rather than anonymous so `minimal.zig` can name it on macOS, where
/// this branch of the `if` is not the one taken, and check the two agree.
pub const WindowVibrancy = @import("window_vibrancy.zig").WindowVibrancy;

pub const PortableWindowStyle = struct {
    frameless: bool = false,
    transparent: bool = false,
    corner_radius: f64 = 0,
    always_on_top: bool = false,
    ignores_mouse_events: bool = false,
    resizable: bool = true,
    closable: bool = true,
    miniaturizable: bool = true,
    fullscreen: bool = false,
    x: ?i32 = null,
    y: ?i32 = null,
    dark_mode: ?bool = null,
    enable_hot_reload: bool = false,
    hide_dock_icon: bool = false,
    titlebar_hidden: bool = false,
    system_tray: bool = false,
    system_tray_title: ?[]const u8 = null,
    dev_tools: bool = (builtin.mode == .debug),
    native_sidebar: bool = false,
    web_sidebar_material: bool = false,
    web_window_material: bool = false,
    vibrancy: ?@import("window_vibrancy.zig").WindowVibrancy = null,
    web_sidebar_width: u32 = 286,
    web_sidebar_material_opacity: f64 = 0.78,
    benchmark: bool = false,
    /// Accepted so `minimal.zig` can pass one `WindowStyle` on every platform,
    /// and ignored: the row of controls it turns off is drawn on the AppKit
    /// theme frame, which GTK and Win32 have no counterpart for.
    web_chrome_controls: bool = true,
    /// Same: choosing a `WKWebsiteDataStore` is a WebKit-on-macOS decision.
    /// WebKit2GTK and WebView2 each have their own way of saying where a page's
    /// storage lives, and neither is wired up here yet.
    persistent_storage: bool = false,
    /// Named persistent storage profile (#589): WKWebsiteDataStore on macOS,
    /// WebKitWebsiteDataManager on Linux, and isolated WebView2 userDataFolder
    /// on Windows.
    data_store: ?[]const u8 = null,
    /// The secondary-window bridge for named WebKit profiles is macOS-only.
    untrusted_content: bool = false,
    external_cookie_socket: ?[]const u8 = null,
    external_cookie_name: ?[]const u8 = null,
    /// Accepted so `minimal.zig` can pass one `WindowStyle` on every platform,
    /// and ignored: remembering a window frame is `setFrameAutosaveName:`, an
    /// AppKit facility with no counterpart wired up on GTK or Win32 yet.
    frame_autosave: ?[]const u8 = null,
    /// Create the window hidden and keep it off-screen until explicitly shown (#589).
    headless: bool = false,
};

// Re-export platform types
pub const WindowStyle = if (builtin.os.tag == .macos) macos.WindowStyle else PortableWindowStyle;

pub const Window = struct {
    title: []const u8,
    width: u32,
    height: u32,
    html: []const u8,
    native_handle: ?*anyopaque = null,

    const Self = @This();

    pub fn init(title: []const u8, width: u32, height: u32, html: []const u8) Self {
        return .{
            .title = title,
            .width = width,
            .height = height,
            .html = html,
        };
    }

    pub fn show(self: *Self) !void {
        // Styled URL/HTML constructors already created and showed their native
        // window. Creating it again here would duplicate the first page.
        if (self.native_handle != null) return;
        switch (builtin.os.tag) {
            .macos => try self.showMacOS(),
            .linux => try self.showLinux(),
            .windows => try self.showWindows(),
            else => return error.UnsupportedPlatform,
        }
    }

    fn showMacOS(self: *Self) !void {
        if (builtin.os.tag == .macos) {
            const window = try macos.createWindow(self.title, self.width, self.height, self.html);
            self.native_handle = @ptrCast(window);
        } else {
            return error.UnsupportedPlatform;
        }
    }

    fn showLinux(self: *Self) !void {
        const linux = @import("linux.zig");
        const window = try linux.createWindow(self.title, self.width, self.height, self.html);
        self.native_handle = window;
    }

    fn showWindows(self: *Self) !void {
        const windows = @import("windows.zig");
        const window = try windows.createWindow(self.title, self.width, self.height, self.html);
        self.native_handle = window;
    }

    pub fn setHtml(self: *Self, html: []const u8) void {
        self.html = html;
    }

    pub fn eval(self: *Self, js: []const u8) !void {
        if (self.native_handle == null) return error.WindowNotShown;
        try @import("bridge.zig").evalJS(js);
    }

    pub fn deinit(self: *Self) void {
        if (self.native_handle) |handle| {
            // Platform-specific cleanup
            _ = handle;
        }
    }
};

pub const App = struct {
    allocator: std.mem.Allocator,
    windows: std.ArrayList(*Window),
    system_tray: ?*SystemTray = null,
    system_trays: std.ArrayList(*SystemTray),
    bridge: ?*BridgeAPI = null,
    notifications: ?*Notifications = null,
    /// Run without putting anything on screen. See `runMacOS`.
    headless: bool = false,
    /// Keep a visible window interactive without adding a Dock icon on macOS.
    hide_dock_icon: bool = false,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
            .windows = .empty,
            .system_trays = .empty,
            .bridge = null,
            .notifications = null,
        };
    }

    /// Initialize platform-specific features (must be called before creating system tray on macOS)
    pub fn initPlatform(self: *Self) void {
        _ = self;
        switch (builtin.os.tag) {
            .macos => {
                if (builtin.os.tag == .macos) {
                    macos.initAppWithoutLaunching();
                    // Create application menu with standard shortcuts (Cmd+Q, Cmd+H)
                    macos.createApplicationMenu();
                }
            },
            else => {},
        }
    }

    /// Initialize platform for system tray apps
    pub fn initPlatformForTray(self: *Self) void {
        _ = self;
        switch (builtin.os.tag) {
            .macos => {
                if (builtin.os.tag == .macos) {
                    macos.initAppForTray();
                }
            },
            .linux => {
                if (builtin.os.tag == .linux) {
                    desktop_linux.initForTray();
                }
            },
            else => {},
        }
    }

    // All `create*` helpers below used to leak the newly-allocated struct
    // if the subsequent `show()`/`append()` failed. Each now uses errdefer
    // to destroy the allocation on the error path.

    pub fn createSystemTray(self: *Self, title: []const u8) !*SystemTray {
        const sys_tray = try self.allocator.create(SystemTray);
        errdefer self.allocator.destroy(sys_tray);
        sys_tray.* = SystemTray.init(self.allocator, title);
        try sys_tray.show();
        self.system_tray = sys_tray;

        // Also add to trays list for multi-tray support
        try self.system_trays.append(self.allocator, sys_tray);

        return sys_tray;
    }

    /// Create an additional system tray (for multiple tray icons)
    pub fn createAdditionalTray(self: *Self, title: []const u8) !*SystemTray {
        const sys_tray = try self.allocator.create(SystemTray);
        errdefer self.allocator.destroy(sys_tray);
        sys_tray.* = SystemTray.init(self.allocator, title);
        try sys_tray.show();

        // Add to trays list (not the primary one)
        try self.system_trays.append(self.allocator, sys_tray);

        return sys_tray;
    }

    pub fn createWindow(self: *Self, title: []const u8, width: u32, height: u32, html: []const u8) !*Window {
        const window = try self.allocator.create(Window);
        errdefer self.allocator.destroy(window);
        window.* = Window.init(title, width, height, html);
        try self.windows.append(self.allocator, window);
        return window;
    }

    pub fn createWindowWithHTML(self: *Self, title: []const u8, width: u32, height: u32, html: []const u8, style: WindowStyle) !*Window {
        if (builtin.os.tag == .macos) {
            const native_window = try macos.createWindowWithHTML(title, width, height, html, style);
            const window = try self.allocator.create(Window);
            errdefer self.allocator.destroy(window);
            window.* = Window.init(title, width, height, html);
            window.native_handle = @ptrCast(native_window);
            try self.windows.append(self.allocator, window);
            return window;
        } else {
            return self.createPortableWindow(title, width, height, html, style, false);
        }
    }

    pub fn createWindowWithURL(self: *Self, title: []const u8, width: u32, height: u32, url: []const u8, style: WindowStyle) !*Window {
        if (builtin.os.tag == .macos) {
            const native_window = try macos.createWindowWithURL(title, width, height, url, style);
            const window = try self.allocator.create(Window);
            errdefer self.allocator.destroy(window);
            window.* = Window.init(title, width, height, "");
            window.native_handle = @ptrCast(native_window);
            try self.windows.append(self.allocator, window);
            return window;
        } else {
            return self.createPortableWindow(title, width, height, url, style, true);
        }
    }

    fn createPortableWindow(self: *Self, title: []const u8, width: u32, height: u32, content: []const u8, style: WindowStyle, comptime is_url: bool) !*Window {
        if (builtin.os.tag == .linux) {
            const linux = @import("linux.zig");
            const native_style: linux.WindowStyle = .{
                .frameless = style.frameless,
                .transparent = style.transparent,
                .always_on_top = style.always_on_top,
                .resizable = style.resizable,
                .fullscreen = style.fullscreen,
                .x = style.x,
                .y = style.y,
                .dark_mode = style.dark_mode,
                .dev_tools = style.dev_tools,
                .headless = style.headless,
                .data_store = style.data_store,
            };
            const native = if (is_url)
                try linux.createWindowWithURL(title, width, height, content, native_style)
            else
                try linux.createWindowWithHTML(title, width, height, content, native_style);
            errdefer linux.gtk_window_close(native);
            return self.rememberPortableWindow(title, width, height, if (is_url) "" else content, native);
        } else if (builtin.os.tag == .windows) {
            const windows = @import("windows.zig");
            const native_style: windows.WindowStyle = .{
                .frameless = style.frameless,
                .transparent = style.transparent,
                .always_on_top = style.always_on_top,
                .resizable = style.resizable,
                .fullscreen = style.fullscreen,
                .x = style.x,
                .y = style.y,
                .dark_mode = style.dark_mode,
                .dev_tools = style.dev_tools,
                .headless = style.headless,
                .data_store = style.data_store,
            };
            const native = if (is_url)
                try windows.createWindowWithURL(title, width, height, content, native_style)
            else
                try windows.createWindowWithHTML(title, width, height, content, native_style);
            errdefer _ = windows.DestroyWindow(native);
            return self.rememberPortableWindow(title, width, height, if (is_url) "" else content, native);
        }
        return error.UnsupportedPlatform;
    }

    fn rememberPortableWindow(self: *Self, title: []const u8, width: u32, height: u32, html: []const u8, native: *anyopaque) !*Window {
        const window = try self.allocator.create(Window);
        errdefer self.allocator.destroy(window);
        window.* = Window.init(title, width, height, html);
        window.native_handle = native;
        try self.windows.append(self.allocator, window);
        return window;
    }

    /// Create a window with a native macOS sidebar (Finder-style with vibrancy) - HTML mode
    pub fn createWindowWithNativeSidebar(self: *Self, title: []const u8, width: u32, height: u32, html: []const u8, sidebar_width: u32, sidebar_config: ?[]const u8, style: WindowStyle) !*Window {
        if (builtin.os.tag == .macos) {
            const native_window = try macos.createWindowWithSidebar(title, width, height, html, sidebar_width, sidebar_config, style);
            const window = try self.allocator.create(Window);
            errdefer self.allocator.destroy(window);
            window.* = Window.init(title, width, height, html);
            window.native_handle = @ptrCast(native_window);
            try self.windows.append(self.allocator, window);
            return window;
        } else {
            return error.UnsupportedPlatform;
        }
    }

    /// Create a window with a native macOS sidebar (Finder-style with vibrancy) - URL mode
    pub fn createWindowWithNativeSidebarURL(self: *Self, title: []const u8, width: u32, height: u32, url: []const u8, sidebar_width: u32, sidebar_config: ?[]const u8, style: WindowStyle) !*Window {
        if (builtin.os.tag == .macos) {
            const native_window = try macos.createWindowWithSidebarURL(title, width, height, url, sidebar_width, sidebar_config, style);
            const window = try self.allocator.create(Window);
            errdefer self.allocator.destroy(window);
            window.* = Window.init(title, width, height, url);
            window.native_handle = @ptrCast(native_window);
            try self.windows.append(self.allocator, window);
            return window;
        } else {
            return error.UnsupportedPlatform;
        }
    }

    /// Show all windows without activating the app (for menubar apps)
    pub fn showWindows(self: *Self) void {
        switch (builtin.os.tag) {
            .macos => {
                if (builtin.os.tag == .macos) {
                    macos.showAllWindows();
                }
            },
            else => {
                for (self.windows.items) |window| {
                    window.show() catch |err| {
                        std.log.warn("failed to show window: {}", .{err});
                    };
                }
            },
        }
    }

    pub fn run(self: *Self) !void {
        // Allow no windows if we have a system tray (menubar-only mode)
        if (self.windows.items.len == 0 and self.system_tray == null) {
            return error.NoWindows;
        }

        // DON'T show windows yet on macOS - they'll be shown after tray is created
        // On other platforms, show them now
        switch (builtin.os.tag) {
            .macos => {
                // Windows will be shown in runMacOS() after platform is ready
            },
            else => {
                if (!self.headless) {
                    for (self.windows.items) |window| {
                        try window.show();
                    }
                }
            },
        }

        // Platform-specific event loop
        switch (builtin.os.tag) {
            .macos => try self.runMacOS(),
            .linux => try self.runLinux(),
            .windows => try self.runWindows(),
            else => return error.UnsupportedPlatform,
        }
    }

    fn runMacOS(self: *Self) !void {
        if (builtin.os.tag == .macos) {
            // Headless is these two calls not happening, and almost nothing
            // else: `createWindowWithStyle` has never ordered its window on
            // screen — that is `showAllWindows`'s job, and activation is what
            // gives the process a Dock icon. Skip both and the window exists,
            // loads, runs JavaScript and can be captured, without ever being
            // drawn anywhere. Measured, including that a snapshot taken after
            // JavaScript mutates the DOM reflects the mutation.
            //
            // What it costs is in `--help` and the docs, because it is not
            // obvious and it is not recoverable: an unoccluded window is what
            // drives the compositor, so `requestAnimationFrame` never fires a
            // second time and page timers fall to about 1Hz. Anything that
            // advances itself — animations, canvas loops, "wait for the
            // spinner to stop" — sees frame one forever. Driving the page with
            // explicit calls works; waiting for it to drive itself does not.
            if (!self.headless and self.windows.items.len > 0) {
                macos.showAllWindows();
                // A status item does not replace window activation. Accessory
                // apps can also become active and take keyboard/mouse input.
                macos.activateWindowedAppWithDockIcon(!self.hide_dock_icon);
            } else {
                // No Dock icon and no app-switcher entry either; the point is
                // to be invisible, and a bouncing Dock icon is not that.
                macos.setAccessoryActivationPolicy();
            }

            // Now run the event loop
            macos.runApp();
        }
    }

    fn runLinux(self: *Self) !void {
        _ = self;
        const linux = @import("linux.zig");
        try linux.App.run();
    }

    fn runWindows(self: *Self) !void {
        _ = self;
        const windows = @import("windows.zig");
        try windows.App.run();
    }

    /// Initialize bridge API for JavaScript communication
    pub fn initBridge(self: *Self) !void {
        if (self.bridge == null) {
            const bridge = try self.allocator.create(BridgeAPI);
            bridge.* = BridgeAPI.init(self.allocator);
            self.bridge = bridge;
        }
    }

    /// Initialize notifications system
    pub fn initNotifications(self: *Self) !void {
        if (self.notifications == null) {
            const notif = try self.allocator.create(Notifications);
            notif.* = Notifications.init(self.allocator);
            self.notifications = notif;
        }
    }

    /// Send a notification
    pub fn notify(self: *Self, options: Notifications.NotificationOptions) !void {
        if (self.notifications == null) {
            try self.initNotifications();
        }
        if (self.notifications) |notif| {
            try notif.send(options);
        }
    }

    pub fn deinit(self: *Self) void {
        // Cleanup bridge
        if (self.bridge) |bridge| {
            bridge.deinit();
            self.allocator.destroy(bridge);
        }

        // Cleanup notifications
        if (self.notifications) |notif| {
            notif.deinit();
            self.allocator.destroy(notif);
        }

        // Cleanup all system trays
        for (self.system_trays.items) |sys_tray| {
            sys_tray.deinit();
            self.allocator.destroy(sys_tray);
        }
        self.system_trays.deinit(self.allocator);

        // Cleanup windows
        for (self.windows.items) |window| {
            window.deinit();
            self.allocator.destroy(window);
        }
        self.windows.deinit(self.allocator);

        // Release COM only after every WebView2 controller and webview has
        // been destroyed. App.run may return while a window is still live
        // (for example after an explicit quit request).
        if (comptime builtin.os.tag == .windows) {
            @import("windows.zig").deinitializeCom();
        }
    }
};

test "create window" {
    const allocator = std.testing.allocator;
    var app = App.init(allocator);
    defer app.deinit();

    const window = try app.createWindow("Test Window", 800, 600, "<h1>Hello, World!</h1>");
    try std.testing.expectEqualStrings("Test Window", window.title);
    try std.testing.expect(window.width == 800);
    try std.testing.expect(window.height == 600);
}

test "set html" {
    const allocator = std.testing.allocator;
    var app = App.init(allocator);
    defer app.deinit();

    const window = try app.createWindow("Test", 800, 600, "<h1>Initial</h1>");
    window.setHtml("<h1>Updated</h1>");
    try std.testing.expectEqualStrings("<h1>Updated</h1>", window.html);
}
