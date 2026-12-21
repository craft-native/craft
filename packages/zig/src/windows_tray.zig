const std = @import("std");
const builtin = @import("builtin");
const io_context = @import("io_context.zig");
const tray_menu = @import("tray_menu.zig");

pub const ActionCallback = *const fn ([]const u8) void;
pub const ClickCallback = *const fn ([]const u8) void;

var global_action_callback: ?ActionCallback = null;
var global_click_callback: ?ClickCallback = null;

pub fn setActionCallback(cb: ?ActionCallback) void {
    global_action_callback = cb;
}

pub fn setClickCallback(cb: ?ClickCallback) void {
    global_click_callback = cb;
}

const menu_cmd_base: u32 = 1000;

fn commandIdForIndex(index: usize) ?u32 {
    if (index > 4095) return null;
    return menu_cmd_base + @as(u32, @intCast(index));
}

fn indexFromCommandId(cmd: u32) ?usize {
    if (cmd < menu_cmd_base) return null;
    const idx = cmd - menu_cmd_base;
    if (idx > 4095) return null;
    return @intCast(idx);
}

/// Copy UTF-8 into a fixed-size null-terminated UTF-16LE buffer without ever
/// overflowing or splitting a UTF-16 surrogate pair.
fn copyUtf8ToUtf16Z(dst: []u16, src: []const u8) void {
    if (dst.len == 0) return;
    var pos: usize = 0;
    const limit = dst.len - 1;
    var i: usize = 0;
    while (i < src.len and pos < limit) {
        const seq_len = std.unicode.utf8ByteSequenceLength(src[i]) catch {
            i += 1;
            continue;
        };
        if (i + seq_len > src.len) break;
        const cp = std.unicode.utf8Decode(src[i .. i + seq_len]) catch {
            i += 1;
            continue;
        };
        i += seq_len;

        if (cp < 0x10000) {
            dst[pos] = std.mem.nativeToLittle(u16, @intCast(cp));
            pos += 1;
        } else {
            if (pos + 2 > limit) break;
            const adjusted = cp - 0x10000;
            const high: u16 = @intCast(0xD800 + (adjusted >> 10));
            const low: u16 = @intCast(0xDC00 + (adjusted & 0x3FF));
            dst[pos] = std.mem.nativeToLittle(u16, high);
            dst[pos + 1] = std.mem.nativeToLittle(u16, low);
            pos += 2;
        }
    }
    dst[pos] = 0;
}

// Only compile on Windows
pub const WindowsTray = if (builtin.os.tag == .windows) WindowsTrayImpl else struct {
    pub fn init(_: std.mem.Allocator, _: ?*anyopaque, _: []const u8) !WindowsTray {
        return error.UnsupportedPlatform;
    }
    pub fn deinit(_: *WindowsTray) void {}
    pub fn setTooltip(_: *WindowsTray, _: []const u8) !void {}
    pub fn setTitle(_: *WindowsTray, _: []const u8) !void {}
    pub fn setIcon(_: *WindowsTray, _: []const u8) !void {}
    pub fn setIconData(_: *WindowsTray, _: tray_menu.TrayIconFormat, _: []const u8) !void {}
    pub fn setMenu(_: *WindowsTray, _: []const tray_menu.MenuItemConfig) !void {}
    pub fn hide(_: *WindowsTray) void {}
    pub fn show(_: *WindowsTray) void {}
    pub fn getState(_: *const WindowsTray) tray_menu.TrayState {
        return .{};
    }
};

var active_tray: if (builtin.os.tag == .windows) ?*WindowsTrayImpl else void =
    if (builtin.os.tag == .windows) null else {};

pub fn setActiveTray(tray: ?*WindowsTray) void {
    if (comptime builtin.os.tag == .windows) {
        active_tray = tray;
    }
}

const WindowsTrayImpl = if (builtin.os.tag == .windows) struct {
    const HWND = *anyopaque;
    const HINSTANCE = *anyopaque;
    const HICON = *anyopaque;
    const HMENU = *anyopaque;
    const LPVOID = ?*anyopaque;
    const LPCWSTR = [*:0]const u16;
    const UINT = c_uint;
    const WPARAM = usize;
    const LPARAM = isize;
    const LRESULT = isize;
    const DWORD = c_ulong;
    const BOOL = c_int;
    const POINT = extern struct { x: c_long, y: c_long };
    const GUID = extern struct {
        Data1: c_ulong,
        Data2: c_ushort,
        Data3: c_ushort,
        Data4: [8]u8,
    };

    // Windows API constants
    const WM_NULL: UINT = 0x0000;
    const WM_USER: UINT = 0x0400;
    pub const WM_TRAYICON: UINT = WM_USER + 1;
    const WM_LBUTTONUP: u32 = 0x0202;
    const WM_LBUTTONDBLCLK: u32 = 0x0203;
    const WM_RBUTTONUP: u32 = 0x0205;
    const WM_CONTEXTMENU: u32 = 0x007B;
    const NIM_ADD: DWORD = 0x00000000;
    const NIM_MODIFY: DWORD = 0x00000001;
    const NIM_DELETE: DWORD = 0x00000002;
    const NIF_MESSAGE: UINT = 0x00000001;
    const NIF_ICON: UINT = 0x00000002;
    const NIF_TIP: UINT = 0x00000004;
    const NIF_INFO: UINT = 0x00000010;
    const MF_STRING: UINT = 0x0000;
    const MF_GRAYED: UINT = 0x0001;
    const MF_CHECKED: UINT = 0x0008;
    const MF_POPUP: UINT = 0x0010;
    const MF_SEPARATOR: UINT = 0x0800;
    const TPM_RIGHTBUTTON: UINT = 0x0002;
    const TPM_NONOTIFY: UINT = 0x0080;
    const TPM_RETURNCMD: UINT = 0x0100;
    const IMAGE_ICON: UINT = 1;
    const LR_LOADFROMFILE: UINT = 0x0010;
    const LR_DEFAULTSIZE: UINT = 0x0040;
    const ICON_RESOURCE_VERSION: DWORD = 0x00030000;
    const HWND_MESSAGE: HWND = @ptrFromInt(@as(usize, @bitCast(@as(isize, -3))));
    const WS_OVERLAPPED: DWORD = 0x00000000;

    const NOTIFYICONDATA = extern struct {
        cbSize: DWORD,
        hWnd: HWND,
        uID: UINT,
        uFlags: UINT,
        uCallbackMessage: UINT,
        hIcon: ?HICON,
        szTip: [128]u16,
        dwState: DWORD,
        dwStateMask: DWORD,
        szInfo: [256]u16,
        uVersion: UINT,
        szInfoTitle: [64]u16,
        dwInfoFlags: DWORD,
        guidItem: GUID,
        hBalloonIcon: ?HICON,
    };

    extern "shell32" fn Shell_NotifyIconW(dwMessage: DWORD, lpData: *NOTIFYICONDATA) callconv(.c) BOOL;
    extern "user32" fn LoadIconW(hInstance: ?HINSTANCE, lpIconName: LPCWSTR) callconv(.c) ?HICON;
    extern "user32" fn LoadImageW(hInst: ?HINSTANCE, name: LPCWSTR, type_: UINT, cx: c_int, cy: c_int, fuLoad: UINT) callconv(.c) ?HICON;
    extern "user32" fn CreateIconFromResourceEx(
        presbits: [*]const u8,
        dwResSize: DWORD,
        fIcon: BOOL,
        dwVer: DWORD,
        cxDesired: c_int,
        cyDesired: c_int,
        Flags: UINT,
    ) callconv(.c) ?HICON;
    extern "user32" fn DestroyIcon(hIcon: HICON) callconv(.c) BOOL;
    extern "user32" fn DestroyWindow(hWnd: HWND) callconv(.c) BOOL;
    extern "user32" fn DefWindowProcW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) LRESULT;
    extern "user32" fn RegisterClassExW(lpwcx: *const WNDCLASSEXW) callconv(.c) u16;
    extern "user32" fn CreateWindowExW(
        dwExStyle: DWORD,
        lpClassName: LPCWSTR,
        lpWindowName: LPCWSTR,
        dwStyle: DWORD,
        X: c_int,
        Y: c_int,
        nWidth: c_int,
        nHeight: c_int,
        hWndParent: ?HWND,
        hMenu: ?HMENU,
        hInstance: ?HINSTANCE,
        lpParam: LPVOID,
    ) callconv(.c) ?HWND;
    extern "user32" fn CreatePopupMenu() callconv(.c) ?HMENU;
    extern "user32" fn DestroyMenu(hMenu: HMENU) callconv(.c) BOOL;
    extern "user32" fn AppendMenuW(hMenu: HMENU, uFlags: UINT, uIDNewItem: usize, lpNewItem: ?LPCWSTR) callconv(.c) BOOL;
    extern "user32" fn TrackPopupMenuEx(hMenu: HMENU, uFlags: UINT, x: c_int, y: c_int, hWnd: HWND, lptpm: ?*anyopaque) callconv(.c) BOOL;
    extern "user32" fn GetCursorPos(lpPoint: *POINT) callconv(.c) BOOL;
    extern "user32" fn SetForegroundWindow(hWnd: HWND) callconv(.c) BOOL;
    extern "user32" fn PostMessageW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) BOOL;
    extern "kernel32" fn GetModuleHandleW(lpModuleName: ?LPCWSTR) callconv(.c) ?HINSTANCE;

    const WNDCLASSEXW = extern struct {
        cbSize: UINT,
        style: UINT,
        lpfnWndProc: *const fn (HWND, UINT, WPARAM, LPARAM) callconv(.c) LRESULT,
        cbClsExtra: c_int,
        cbWndExtra: c_int,
        hInstance: ?HINSTANCE,
        hIcon: ?HICON,
        hCursor: ?*anyopaque,
        hbrBackground: ?*anyopaque,
        lpszMenuName: ?LPCWSTR,
        lpszClassName: LPCWSTR,
        hIconSm: ?HICON,
    };

    hwnd: HWND,
    icon_id: UINT,
    notify_data: NOTIFYICONDATA,
    allocator: std.mem.Allocator,
    owns_window: bool,
    owns_icon: bool = false,
    menu: ?HMENU = null,
    menu_actions: std.ArrayListUnmanaged([]u8) = .empty,
    title_copy: ?[]u8 = null,
    tooltip_copy: ?[]u8 = null,
    visible: bool = true,

    fn trayWindowProc(hwnd: HWND, msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) LRESULT {
        if (msg == WM_TRAYICON) {
            const event_code: u32 = @intCast(@as(usize, @bitCast(lParam)) & 0xFFFF);
            if (event_code == WM_LBUTTONUP or event_code == WM_LBUTTONDBLCLK) {
                if (global_click_callback) |cb| {
                    cb("left");
                } else {
                    tray_menu.markPendingClick();
                }
                return 0;
            }
            if (event_code == WM_RBUTTONUP or event_code == WM_CONTEXTMENU) {
                if (active_tray) |tray| {
                    tray.showPopupMenu();
                }
                return 0;
            }
        }
        return DefWindowProcW(hwnd, msg, wParam, lParam);
    }

    pub fn init(
        allocator: std.mem.Allocator,
        hwnd_ptr: ?*anyopaque,
        title: []const u8,
    ) !WindowsTrayImpl {
        const hwnd = if (hwnd_ptr) |ptr|
            @as(HWND, @ptrCast(ptr))
        else blk: {
            const hInstance = GetModuleHandleW(null);
            const class_name_buf = [_:0]u16{ 'Z', 'y', 't', 'e', 'T', 'r', 'a', 'y' };
            const class_name: [*:0]const u16 = &class_name_buf;

            var wc = std.mem.zeroes(WNDCLASSEXW);
            wc.cbSize = @sizeOf(WNDCLASSEXW);
            wc.lpfnWndProc = trayWindowProc;
            wc.hInstance = hInstance;
            wc.lpszClassName = class_name;
            _ = RegisterClassExW(&wc);

            const hwnd_result = CreateWindowExW(
                0,
                class_name,
                class_name,
                WS_OVERLAPPED,
                0,
                0,
                0,
                0,
                HWND_MESSAGE,
                null,
                hInstance,
                null,
            );
            break :blk hwnd_result orelse return error.FailedToCreateWindow;
        };
        errdefer if (hwnd_ptr == null) {
            _ = DestroyWindow(hwnd);
        };

        var tray = WindowsTrayImpl{
            .hwnd = hwnd,
            .icon_id = 1,
            .notify_data = std.mem.zeroes(NOTIFYICONDATA),
            .allocator = allocator,
            .owns_window = (hwnd_ptr == null),
        };
        errdefer tray.clearMenu();

        tray.notify_data.cbSize = @sizeOf(NOTIFYICONDATA);
        tray.notify_data.hWnd = hwnd;
        tray.notify_data.uID = 1;
        tray.notify_data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
        tray.notify_data.uCallbackMessage = WM_TRAYICON;

        const IDI_APPLICATION: LPCWSTR = @ptrFromInt(32512);
        tray.notify_data.hIcon = LoadIconW(null, IDI_APPLICATION) orelse return error.FailedToLoadIcon;

        try tray.setTooltip(title);
        tray.title_copy = try allocator.dupe(u8, title);

        const default_items = [_]tray_menu.MenuItemConfig{
            .{ .label = "Show Window", .action = "show" },
            .{ .type = "separator" },
            .{ .label = "Quit", .action = "quit" },
        };
        try tray.setMenu(&default_items);

        if (Shell_NotifyIconW(NIM_ADD, &tray.notify_data) == 0) {
            return error.FailedToCreateTray;
        }
        tray.visible = true;
        return tray;
    }

    fn clearMenu(self: *WindowsTrayImpl) void {
        if (self.menu) |hmenu| {
            _ = DestroyMenu(hmenu);
            self.menu = null;
        }
        for (self.menu_actions.items) |s| self.allocator.free(s);
        self.menu_actions.deinit(self.allocator);
        self.menu_actions = .empty;
    }

    fn buildPopupMenu(
        self: *WindowsTrayImpl,
        items: []const tray_menu.MenuItemConfig,
        actions: *std.ArrayListUnmanaged([]u8),
    ) !HMENU {
        const hmenu = CreatePopupMenu() orelse return error.FailedToCreateMenu;
        errdefer _ = DestroyMenu(hmenu);

        for (items) |item| {
            if (std.mem.eql(u8, item.type, "separator")) {
                _ = AppendMenuW(hmenu, MF_SEPARATOR, 0, null);
                continue;
            }
            const label_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, item.label orelse "");
            defer self.allocator.free(label_w);

            var flags: UINT = MF_STRING;
            if (!item.enabled) flags |= MF_GRAYED;
            if (item.checked) flags |= MF_CHECKED;

            if (item.submenu) |sub_items| {
                const sub_menu = try self.buildPopupMenu(sub_items, actions);
                _ = AppendMenuW(hmenu, flags | MF_POPUP, @intFromPtr(sub_menu), label_w.ptr);
            } else {
                const action = item.action orelse item.id orelse "";
                const cmd_id: usize = if (action.len > 0) blk: {
                    const id = commandIdForIndex(actions.items.len) orelse return error.TooManyMenuItems;
                    const copy = try self.allocator.dupe(u8, action);
                    errdefer self.allocator.free(copy);
                    try actions.append(self.allocator, copy);
                    break :blk id;
                } else 0;
                _ = AppendMenuW(hmenu, flags, cmd_id, label_w.ptr);
            }
        }
        return hmenu;
    }

    pub fn setMenu(self: *WindowsTrayImpl, items: []const tray_menu.MenuItemConfig) !void {
        var next_actions: std.ArrayListUnmanaged([]u8) = .empty;
        errdefer {
            for (next_actions.items) |s| self.allocator.free(s);
            next_actions.deinit(self.allocator);
        }
        const next_menu = try self.buildPopupMenu(items, &next_actions);
        self.clearMenu();
        self.menu = next_menu;
        self.menu_actions = next_actions;
    }

    fn showPopupMenu(self: *WindowsTrayImpl) void {
        const hmenu = self.menu orelse return;
        var pt: POINT = .{ .x = 0, .y = 0 };
        _ = GetCursorPos(&pt);
        _ = SetForegroundWindow(self.hwnd);
        const cmd = TrackPopupMenuEx(
            hmenu,
            TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
            @intCast(pt.x),
            @intCast(pt.y),
            self.hwnd,
            null,
        );
        // Required per Win32 TrackPopupMenu docs so the popup dismisses cleanly on outside clicks.
        _ = PostMessageW(self.hwnd, WM_NULL, 0, 0);
        if (cmd <= 0) return;
        const idx = indexFromCommandId(@intCast(cmd)) orelse return;
        if (idx >= self.menu_actions.items.len) return;
        const action = self.menu_actions.items[idx];
        if (global_action_callback) |cb| {
            cb(action);
        } else {
            tray_menu.enqueuePendingAction(action);
        }
    }

    pub fn deinit(self: *WindowsTrayImpl) void {
        if (active_tray == self) active_tray = null;
        if (self.visible) {
            _ = Shell_NotifyIconW(NIM_DELETE, &self.notify_data);
            self.visible = false;
        }
        self.clearMenu();
        if (self.title_copy) |s| self.allocator.free(s);
        if (self.tooltip_copy) |s| self.allocator.free(s);
        if (self.owns_icon) {
            if (self.notify_data.hIcon) |icon| {
                _ = DestroyIcon(icon);
            }
            self.owns_icon = false;
        }
        if (self.owns_window) {
            _ = DestroyWindow(self.hwnd);
        }
    }

    fn replaceIcon(self: *WindowsTrayImpl, new_icon: HICON) void {
        const old_icon = self.notify_data.hIcon;
        const was_owned = self.owns_icon;
        self.notify_data.hIcon = new_icon;
        self.notify_data.uFlags |= NIF_ICON;
        self.owns_icon = true;
        if (self.visible and @intFromPtr(self.notify_data.hWnd) != 0) {
            _ = Shell_NotifyIconW(NIM_MODIFY, &self.notify_data);
        }
        if (was_owned) {
            if (old_icon) |prev| _ = DestroyIcon(prev);
        }
    }

    pub fn setIcon(self: *WindowsTrayImpl, icon_path: []const u8) !void {
        if (icon_path.len == 0) return error.InvalidIconPath;
        if (std.ascii.endsWithIgnoreCase(icon_path, ".png")) {
            const bytes = try std.Io.Dir.cwd().readFileAlloc(
                io_context.get(),
                icon_path,
                self.allocator,
                .limited(tray_menu.max_icon_bytes),
            );
            defer self.allocator.free(bytes);
            if (!tray_menu.hasPngMagic(bytes)) return error.InvalidIconData;
            return self.setIconData(.png, bytes);
        }
        const path_w = try std.unicode.utf8ToUtf16LeAllocZ(self.allocator, icon_path);
        defer self.allocator.free(path_w);
        const hicon = LoadImageW(
            null,
            path_w.ptr,
            IMAGE_ICON,
            0,
            0,
            LR_LOADFROMFILE | LR_DEFAULTSIZE,
        ) orelse return error.InvalidIconPath;
        self.replaceIcon(hicon);
    }

    pub fn setIconData(self: *WindowsTrayImpl, format: tray_menu.TrayIconFormat, bytes: []const u8) !void {
        const payload: []const u8 = switch (format) {
            .png => bytes,
            .ico => tray_menu.selectBestIcoEntry(bytes) orelse return error.InvalidIconData,
            .svg => return error.UnsupportedIconFormat,
        };
        if (payload.len == 0 or payload.len > tray_menu.max_icon_bytes) return error.InvalidIconData;
        const hicon = CreateIconFromResourceEx(
            payload.ptr,
            @intCast(payload.len),
            1,
            ICON_RESOURCE_VERSION,
            0,
            0,
            LR_DEFAULTSIZE,
        ) orelse return error.FailedToLoadIcon;
        self.replaceIcon(hicon);
    }

    pub fn setTooltip(self: *WindowsTrayImpl, tooltip: []const u8) !void {
        const copy = try self.allocator.dupe(u8, tooltip);
        errdefer self.allocator.free(copy);

        copyUtf8ToUtf16Z(&self.notify_data.szTip, tooltip);

        if (self.tooltip_copy) |old| self.allocator.free(old);
        self.tooltip_copy = copy;

        if (self.visible and @intFromPtr(self.notify_data.hWnd) != 0) {
            _ = Shell_NotifyIconW(NIM_MODIFY, &self.notify_data);
        }
    }

    pub fn setTitle(self: *WindowsTrayImpl, title: []const u8) !void {
        const copy = try self.allocator.dupe(u8, title);
        if (self.title_copy) |old| self.allocator.free(old);
        self.title_copy = copy;
        // On Windows, title maps to the tray icon tooltip.
        try self.setTooltip(title);
    }

    pub fn hide(self: *WindowsTrayImpl) void {
        if (!self.visible) return;
        _ = Shell_NotifyIconW(NIM_DELETE, &self.notify_data);
        self.visible = false;
    }

    pub fn show(self: *WindowsTrayImpl) void {
        if (self.visible) return;
        if (Shell_NotifyIconW(NIM_ADD, &self.notify_data) != 0) {
            self.visible = true;
        }
    }

    pub fn getState(self: *const WindowsTrayImpl) tray_menu.TrayState {
        return .{
            .title = self.title_copy orelse "",
            .tooltip = self.tooltip_copy orelse "",
            .visible = self.visible,
            .has_icon = self.notify_data.hIcon != null,
        };
    }

    pub fn showBalloon(
        self: *WindowsTrayImpl,
        title: []const u8,
        message: []const u8,
    ) !void {
        copyUtf8ToUtf16Z(&self.notify_data.szInfoTitle, title);
        copyUtf8ToUtf16Z(&self.notify_data.szInfo, message);

        self.notify_data.uFlags |= NIF_INFO;
        self.notify_data.dwInfoFlags = 1; // NIIF_INFO
        _ = Shell_NotifyIconW(NIM_MODIFY, &self.notify_data);
    }
} else struct {};

pub const TrayEvent = enum {
    left_click,
    left_double_click,
    right_click,
    unknown,
};

pub fn handleTrayMessage(wparam: usize, lparam: usize) TrayEvent {
    if (builtin.os.tag != .windows) return .unknown;

    const WM_LBUTTONDOWN = 0x0201;
    const WM_RBUTTONDOWN = 0x0204;
    const WM_LBUTTONDBLCLK = 0x0203;

    _ = wparam; // icon_id
    const message = @as(u32, @intCast(lparam & 0xFFFF));

    return switch (message) {
        WM_LBUTTONDOWN => .left_click,
        WM_LBUTTONDBLCLK => .left_double_click,
        WM_RBUTTONDOWN => .right_click,
        else => .unknown,
    };
}

test "Windows tray command IDs round-trip within bounded range" {
    try std.testing.expectEqual(@as(?u32, 1000), commandIdForIndex(0));
    try std.testing.expectEqual(@as(?u32, 1042), commandIdForIndex(42));
    try std.testing.expectEqual(@as(?u32, null), commandIdForIndex(4096));
    try std.testing.expectEqual(@as(?usize, 0), indexFromCommandId(1000));
    try std.testing.expectEqual(@as(?usize, 42), indexFromCommandId(1042));
    try std.testing.expectEqual(@as(?usize, null), indexFromCommandId(0));
    try std.testing.expectEqual(@as(?usize, null), indexFromCommandId(999));
    try std.testing.expectEqual(@as(?usize, null), indexFromCommandId(6000));
}

test "copyUtf8ToUtf16Z truncates long tooltips cleanly without splitting surrogate pairs (#588)" {
    var small: [4]u16 = .{ 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF };
    copyUtf8ToUtf16Z(&small, "Postline status");
    try std.testing.expectEqual(@as(u16, 'P'), small[0]);
    try std.testing.expectEqual(@as(u16, 'o'), small[1]);
    try std.testing.expectEqual(@as(u16, 's'), small[2]);
    try std.testing.expectEqual(@as(u16, 0), small[3]);

    // 4-slot buffer has room for 3 UTF-16 code units: "ab" + 2-unit emoji must stop before emoji
    var emoji_tight: [4]u16 = .{ 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF };
    copyUtf8ToUtf16Z(&emoji_tight, "ab🍅");
    try std.testing.expectEqual(@as(u16, 'a'), emoji_tight[0]);
    try std.testing.expectEqual(@as(u16, 'b'), emoji_tight[1]);
    try std.testing.expectEqual(@as(u16, 0), emoji_tight[2]);

    // 5-slot buffer fits "ab" + high/low surrogate + null terminator
    var emoji_fit: [5]u16 = .{ 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF };
    copyUtf8ToUtf16Z(&emoji_fit, "ab🍅");
    try std.testing.expectEqual(@as(u16, 'a'), emoji_fit[0]);
    try std.testing.expectEqual(@as(u16, 'b'), emoji_fit[1]);
    try std.testing.expectEqual(@as(u16, 0xD83C), emoji_fit[2]);
    try std.testing.expectEqual(@as(u16, 0xDF45), emoji_fit[3]);
    try std.testing.expectEqual(@as(u16, 0), emoji_fit[4]);
}
