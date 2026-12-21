const std = @import("std");
const builtin = @import("builtin");
const tray_menu = @import("tray_menu.zig");
const bridge_error = @import("bridge_error.zig");
const logging = @import("logging.zig");
const icons = @import("icons.zig");
const capabilities = @import("capabilities.zig");

/// The action names this bridge dispatches on.
///
/// Declared once, here, and referenced by both the dispatch chain below and the
/// capability table beside it — so the two cannot disagree. That is enforced:
/// `test/capabilities_test.zig` fails if a declared bridge compares `action`
/// against a bare string literal anywhere, which makes it impossible to add an
/// action without also declaring it.
pub const A = struct {
    pub const set_title = "setTitle";
    pub const get_state = "getState";
    pub const set_tooltip = "setTooltip";
    pub const set_menu = "setMenu";
    pub const poll_actions = "pollActions";
    pub const hide = "hide";
    pub const show = "show";
    pub const set_icon = "setIcon";
    pub const set_badge = "setBadge";
};

/// What craft serves on the `tray` namespace.
pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.set_title, .reply = .none },
    .{ .name = A.get_state, .reply = .result },
    .{ .name = A.set_tooltip, .reply = .none },
    .{ .name = A.set_menu, .reply = .none },
    .{ .name = A.poll_actions, .reply = .none },
    .{ .name = A.hide, .reply = .none },
    .{ .name = A.show, .reply = .none },
    .{ .name = A.set_icon, .reply = .none },
    .{ .name = A.set_badge, .reply = .none },
    // Reachable from JS, dispatched nowhere. `_send` resolves the moment the
    // message is posted, so an app calling this gets a resolved promise and a
    // tray icon that is still there. Declared rather than quietly fixed:
    // whether "destroy" should remove the status item or is just `hide` under
    // another name is an API question, not an introspection one.
    .{
        .name = "destroy",
        .reply = .none,
        .status = .unavailable,
        .reason = "not implemented; call craft.tray.hide() instead",
    },
};

const log = logging.tray;

const BridgeError = bridge_error.BridgeError;

/// Decode Unicode escape sequences like \Ud83c\Udf45 to actual UTF-8
/// Unicode emoji are represented as surrogate pairs in UTF-16:
/// 🍅 (U+1F345) = \Ud83c\Udf45 (high surrogate d83c + low surrogate df45)
fn decodeUnicodeEscapes(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var result = try std.ArrayList(u8).initCapacity(allocator, input.len);
    errdefer result.deinit(allocator);

    var i: usize = 0;
    while (i < input.len) {
        // Check for \Uxxxx pattern (6 chars total)
        if (i + 6 <= input.len and input[i] == '\\' and (input[i + 1] == 'U' or input[i + 1] == 'u')) {
            const hex_str = input[i + 2 .. i + 6];
            const codepoint = std.fmt.parseInt(u16, hex_str, 16) catch {
                // If parsing fails, just copy the backslash and continue
                try result.append(allocator, input[i]);
                i += 1;
                continue;
            };

            // Check if this is a high surrogate (start of surrogate pair)
            if (codepoint >= 0xD800 and codepoint <= 0xDBFF) {
                // This is a high surrogate, check for low surrogate
                if (i + 12 <= input.len and
                    input[i + 6] == '\\' and
                    (input[i + 7] == 'U' or input[i + 7] == 'u'))
                {
                    const low_hex = input[i + 8 .. i + 12];
                    const low_surrogate = std.fmt.parseInt(u16, low_hex, 16) catch {
                        // Failed to parse low surrogate, copy high as-is
                        try result.append(allocator, input[i]);
                        i += 1;
                        continue;
                    };

                    if (low_surrogate >= 0xDC00 and low_surrogate <= 0xDFFF) {
                        // Valid surrogate pair! Convert to UTF-32 codepoint
                        const high: u32 = codepoint;
                        const low: u32 = low_surrogate;
                        const utf32: u21 = @intCast(0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00));

                        // Encode as UTF-8
                        var utf8_buf: [4]u8 = undefined;
                        const len = std.unicode.utf8Encode(utf32, &utf8_buf) catch {
                            // Encoding failed, skip both surrogates
                            i += 12;
                            continue;
                        };
                        try result.appendSlice(allocator, utf8_buf[0..len]);
                        i += 12; // Skip both \Uxxxx\Uxxxx
                        continue;
                    }
                }
            }

            // Not a surrogate pair, treat as single codepoint
            var utf8_buf: [4]u8 = undefined;
            const len = std.unicode.utf8Encode(@intCast(codepoint), &utf8_buf) catch {
                // Encoding failed, skip this escape
                i += 6;
                continue;
            };
            try result.appendSlice(allocator, utf8_buf[0..len]);
            i += 6;
            continue;
        }

        try result.append(allocator, input[i]);
        i += 1;
    }

    return result.toOwnedSlice(allocator);
}

/// Point size for status item icons.
///
/// Matches the menu bar's own font metrics rather than the status item's full
/// height: a glyph sized to the item fills it edge to edge and reads as
/// oversized next to the system's icons, which carry padding.
const MENU_BAR_ICON_POINT_SIZE: f64 = 16.0;

/// Bridge handler for system tray messages from JavaScript
pub const TrayBridge = struct {
    allocator: std.mem.Allocator,
    tray_handle: ?*anyopaque = null,
    current_menu: ?*anyopaque = null,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
        };
    }

    pub fn setTrayHandle(self: *Self, handle: *anyopaque) void {
        self.tray_handle = handle;
    }

    /// Handle tray-related messages from JavaScript
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        self.handleMessageInternal(action, data) catch |err| {
            self.reportError(action, err);
        };
    }

    pub fn handleMessageInternal(self: *Self, action: []const u8, data: []const u8) !void {
        if (std.mem.eql(u8, action, A.set_title)) {
            try self.setTitle(data);
        } else if (std.mem.eql(u8, action, A.get_state)) {
            try self.getState();
        } else if (std.mem.eql(u8, action, A.set_tooltip)) {
            try self.setTooltip(data);
        } else if (std.mem.eql(u8, action, A.set_menu)) {
            try self.setMenu(data);
        } else if (std.mem.eql(u8, action, A.poll_actions)) {
            try self.pollActions();
        } else if (std.mem.eql(u8, action, A.hide)) {
            try self.hide();
        } else if (std.mem.eql(u8, action, A.show)) {
            try self.showTray();
        } else if (std.mem.eql(u8, action, A.set_icon)) {
            try self.setIcon(data);
        } else if (std.mem.eql(u8, action, A.set_badge)) {
            try self.setBadge(data);
        } else {
            return BridgeError.UnknownAction;
        }
    }

    /// Report error to JavaScript and log
    fn reportError(self: *Self, action: []const u8, err: anyerror) void {
        bridge_error.sendErrorToJS(self.allocator, action, bridge_error.fromHandlerError(err));
    }

    /// Get tray handle or return error
    fn requireTrayHandle(self: *Self) BridgeError!*anyopaque {
        return self.tray_handle orelse BridgeError.TrayHandleNotSet;
    }

    fn pollActions(self: *Self) !void {
        _ = self;

        // A left click on the status item, which JavaScript turns into a
        // craft:tray:click event. Right clicks open the menu natively and never
        // reach here.
        const had_click = if (comptime builtin.os.tag == .macos)
            @import("tray_click.zig").takePendingClick()
        else
            tray_menu.takePendingClick();
        if (had_click) {
            const bridge = @import("bridge.zig");
            bridge.evalJS("if(window.__craftDeliverTrayClick)window.__craftDeliverTrayClick('left');") catch |err| {
                log.debug("Failed to deliver tray click: {}", .{err});
            };
        }

        // Pop the next action from the queue
        if (tray_menu.getPendingAction()) |action| {
            log.debug("Polling found action: {s}", .{action});

            const bridge = @import("bridge.zig");
            var buf: [256]u8 = undefined;
            const js = tray_menu.deliverActionScript(&buf, action) orelse return;

            bridge.evalJS(js) catch |err| {
                log.debug("Failed to deliver action: {}", .{err});
            };
        }
    }

    fn setTitle(self: *Self, title: []const u8) !void {
        log.debug("setTitle called with: {s}", .{title});
        log.debug("setTitle: tray_handle = {*}", .{self.tray_handle});

        const handle = try self.requireTrayHandle();
        log.debug("setTitle: got handle = {*}", .{handle});

        // Decode Unicode escapes like \Ud83c\Udf45 to actual UTF-8
        const decoded_title = try decodeUnicodeEscapes(self.allocator, title);
        defer self.allocator.free(decoded_title);

        log.debug("setTitle: decoded = {s}", .{decoded_title});

        const tray = @import("tray.zig");
        if (comptime builtin.os.tag == .macos) {
            try tray.macosSetTitle(handle, decoded_title);
            log.debug("setTitle: macosSetTitle completed", .{});

            // Clearing the title on an icon-only item, or adding one back beside
            // an icon, both change where the image belongs.
            syncImagePosition(@import("macos.zig").msgSend0(handle, "button"));
        } else if (comptime builtin.os.tag == .linux) {
            try tray.linuxSetTitle(handle, decoded_title);
        } else if (comptime builtin.os.tag == .windows) {
            try tray.windowsSetTitle(handle, decoded_title);
        }
    }

    /// Read the native status button, rather than echoing requested values.
    /// This catches rejected image data and accidental object stringification.
    fn getState(self: *Self) !void {
        const handle = try self.requireTrayHandle();
        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");
            const button = macos.msgSend0(handle, "button");
            if (button == null) return BridgeError.TrayHandleNotSet;
            const image = macos.msgSend0(button, "image");
            const get_size: *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) macos.NSSize = @ptrCast(&macos.objc.objc_msgSend);
            const size = if (image != null) get_size(image, macos.sel("size")) else macos.NSSize{ .width = 0, .height = 0 };
            const json = try std.json.Stringify.valueAlloc(self.allocator, .{
                .title = nativeText(macos.msgSend0(button, "title")),
                .tooltip = nativeText(macos.msgSend0(button, "toolTip")),
                .visible = macos.msgSendBool(handle, "isVisible"),
                .hasIcon = image != null,
                .template = image != null and macos.msgSendBool(image, "isTemplate"),
                .imageWidth = size.width,
                .imageHeight = size.height,
                .imagePosition = macos.msgSend0Ulong(button, "imagePosition"),
            }, .{});
            defer self.allocator.free(json);
            bridge_error.sendResultToJS(self.allocator, A.get_state, json);
            return;
        }
        if (comptime builtin.os.tag == .linux or builtin.os.tag == .windows) {
            const tray = @import("tray.zig");
            const state = if (comptime builtin.os.tag == .linux)
                tray.linuxGetState(handle)
            else
                tray.windowsGetState(handle);
            const json = try std.json.Stringify.valueAlloc(self.allocator, .{
                .title = state.title,
                .tooltip = state.tooltip,
                .visible = state.visible,
                .hasIcon = state.has_icon,
                .template = false,
                .imageWidth = @as(f64, 0),
                .imageHeight = @as(f64, 0),
                .imagePosition = @as(usize, 0),
            }, .{});
            defer self.allocator.free(json);
            bridge_error.sendResultToJS(self.allocator, A.get_state, json);
            return;
        }
        return BridgeError.PlatformNotSupported;
    }

    fn nativeText(value: ?*anyopaque) []const u8 {
        if (comptime builtin.os.tag != .macos) return "";
        if (value == null) return "";
        const utf8 = @import("macos.zig").msgSend0(value, "UTF8String") orelse return "";
        return std.mem.span(@as([*:0]const u8, @ptrCast(utf8)));
    }

    fn setTooltip(self: *Self, tooltip: []const u8) !void {
        const handle = try self.requireTrayHandle();
        const tray = @import("tray.zig");

        if (comptime builtin.os.tag == .macos) {
            try tray.macosSetTooltip(handle, tooltip);
        } else if (comptime builtin.os.tag == .linux) {
            try tray.linuxSetTooltip(handle, tooltip);
        } else if (comptime builtin.os.tag == .windows) {
            try tray.windowsSetTooltip(handle, tooltip);
        }
    }

    fn setMenu(self: *Self, menu_json: []const u8) !void {
        log.debug("setMenu called with json: {s}", .{menu_json});

        const handle = try self.requireTrayHandle();
        log.debug("setMenu: got handle", .{});

        // Parse the menu JSON directly - the outer JSON parsing already unescaped it
        log.debug("setMenu: parsing JSON...", .{});
        const menu_items = try tray_menu.parseMenuJSON(self.allocator, menu_json);
        defer tray_menu.freeMenuItems(self.allocator, menu_items);
        log.debug("setMenu: parsed {} items", .{menu_items.len});

        const tray = @import("tray.zig");
        if (comptime builtin.os.tag == .macos) {
            // Clean up previous menu if exists
            if (self.current_menu) |old_menu| {
                log.debug("setMenu: destroying old menu", .{});
                tray_menu.destroyNSMenu(old_menu);
            }

            // Create new menu
            log.debug("setMenu: creating NSMenu...", .{});
            const menu = try tray_menu.createNSMenu(self.allocator, menu_items);
            self.current_menu = menu;
            log.debug("setMenu: NSMenu created", .{});

            // Attach to tray
            log.debug("setMenu: attaching to tray...", .{});
            try tray.macosSetMenu(handle, menu);
            log.debug("setMenu: completed successfully", .{});
        } else if (comptime builtin.os.tag == .linux) {
            try tray.linuxSetMenu(handle, menu_items);
        } else if (comptime builtin.os.tag == .windows) {
            try tray.windowsSetMenu(handle, menu_items);
        }
    }

    fn hide(self: *Self) !void {
        const handle = try self.requireTrayHandle();

        log.debug("hide", .{});

        const tray = @import("tray.zig");
        if (comptime builtin.os.tag == .macos) {
            tray.macosHide(handle);
        } else if (comptime builtin.os.tag == .linux) {
            tray.linuxHide(handle);
        } else if (comptime builtin.os.tag == .windows) {
            tray.windowsHide(handle);
        }
    }

    fn showTray(self: *Self) !void {
        const handle = try self.requireTrayHandle();

        log.debug("show", .{});

        const tray = @import("tray.zig");
        if (comptime builtin.os.tag == .macos) {
            tray.macosShow(handle);
        } else if (comptime builtin.os.tag == .linux) {
            tray.linuxShow(handle);
        } else if (comptime builtin.os.tag == .windows) {
            tray.windowsShow(handle);
        }
    }

    /// Reconcile a status item button's imagePosition with what it actually has.
    ///
    /// AppKit defaults the position to NSNoImage, which silently discards any
    /// image the app sets, and leaving it on NSImageOnly would hide a title the
    /// app sets later. Deriving it from the button's current contents keeps both
    /// setIcon and setTitle correct regardless of the order they are called in.
    fn syncImagePosition(button: ?*anyopaque) void {
        if (comptime builtin.os.tag != .macos) return;

        const macos = @import("macos.zig");
        if (macos.msgSend0(button, "image") == null) return;

        var has_title = false;
        const title = macos.msgSend0(button, "title");
        if (title != null) {
            const utf8 = macos.msgSend0(title, "UTF8String");
            if (utf8 != null) {
                const cstr: [*:0]const u8 = @ptrCast(utf8);
                has_title = cstr[0] != 0;
            }
        }

        const NSImageOnly: c_long = 1;
        const NSImageLeading: c_long = 7;
        _ = macos.msgSend1(button, "setImagePosition:", if (has_title) NSImageLeading else NSImageOnly);
    }

    /// Extract the icon name from the bridge payload.
    ///
    /// The JS side sends `{"icon":"name"}`, and this handler used to hand that
    /// whole JSON string to AppKit as the symbol name — so every lookup missed
    /// and no icon was ever drawn. A bare string is still accepted, since the
    /// CLI and older callers pass one.
    fn parseIconName(allocator: std.mem.Allocator, data: []const u8) ?[]const u8 {
        const trimmed = std.mem.trim(u8, data, " \t\r\n");
        if (trimmed.len == 0) return null;
        if (trimmed[0] != '{') return trimmed;

        const parsed = std.json.parseFromSlice(std.json.Value, allocator, trimmed, .{}) catch |err| {
            log.debug("setIcon: could not parse payload: {}", .{err});
            return null;
        };
        defer parsed.deinit();

        const icon = parsed.value.object.get("icon") orelse return null;
        if (icon != .string or icon.string.len == 0) return null;

        // The parsed tree is freed above, so hand back a copy the caller owns.
        return allocator.dupe(u8, icon.string) catch null;
    }

    fn setIcon(self: *Self, data: []const u8) !void {
        const handle = try self.requireTrayHandle();

        log.debug("setIcon: {s}", .{data});

        const owns_name = data.len > 0 and std.mem.trim(u8, data, " \t\r\n")[0] == '{';
        const icon_name = parseIconName(self.allocator, data) orelse {
            log.debug("setIcon: no icon name in payload", .{});
            return;
        };
        defer if (owns_name) self.allocator.free(icon_name);

        // First try to resolve icon through cross-platform icons module
        const resolved_name = if (icons.getIconByName(icon_name)) |icon| blk: {
            const platform_icon = icons.getPlatformIcon(icon);
            if ((platform_icon.kind == .sf_symbol or platform_icon.kind == .freedesktop) and platform_icon.value.len > 0) {
                break :blk platform_icon.value;
            }
            break :blk icon_name;
        } else icon_name;

        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Get NSStatusItem button
            const button = macos.msgSend0(handle, "button");
            if (button == null) return;

            // Try to load SF Symbol
            const NSImage = macos.getClass("NSImage");
            const NSString = macos.getClass("NSString");
            const ns_name = macos.createNSString(resolved_name);

            // A path loads that file as the icon; anything else is an SF Symbol
            // name. Apps whose mark is not in the system set — a particular cup,
            // a logo — ship a PDF or PNG and point at it, and still get the
            // template tinting the symbols get.
            const from_data = std.mem.startsWith(u8, resolved_name, "data:");
            const from_file = !from_data and std.mem.indexOfScalar(u8, resolved_name, '/') != null;
            if (from_file) {
                const desktop_capabilities = @import("desktop_capabilities.zig");
                desktop_capabilities.checkFsPathAllowed(self.allocator, resolved_name) catch {
                    return BridgeError.PermissionDenied;
                };
            }
            const image = if (from_data) blk: {
                const marker = std.mem.indexOf(u8, resolved_name, ";base64,") orelse return BridgeError.InvalidJSON;
                const encoded = try @import("memory.zig").dupeZ(self.allocator, u8, resolved_name[marker + 8 ..]);
                defer self.allocator.free(encoded);
                const encoded_string = macos.msgSend1(NSString, "stringWithUTF8String:", encoded.ptr);
                const bytes = macos.msgSend2(macos.msgSend0(macos.getClass("NSData"), "alloc"), "initWithBase64EncodedString:options:", encoded_string, @as(usize, 0));
                if (bytes == null) return BridgeError.InvalidJSON;
                defer _ = macos.msgSend0(bytes, "release");
                break :blk macos.msgSend1(macos.msgSend0(NSImage, "alloc"), "initWithData:", bytes);
            } else if (from_file)
                macos.msgSend1(macos.msgSend0(NSImage, "alloc"), "initWithContentsOfFile:", ns_name)
            else
                macos.msgSend2(NSImage, "imageWithSystemSymbolName:accessibilityDescription:", ns_name, @as(?*anyopaque, null));

            defer if ((from_file or from_data) and image != null) {
                _ = macos.msgSend0(image, "release");
            };

            if (image != null and (from_file or from_data)) {
                // A file-backed image carries its own artwork, so it only needs
                // sizing and template tinting.
                _ = macos.msgSend1(image, "setTemplate:", @as(c_int, 1));
                macos.msgSendVoid1Size(image, "setSize:", .{
                    .width = MENU_BAR_ICON_POINT_SIZE,
                    .height = MENU_BAR_ICON_POINT_SIZE,
                });
                _ = macos.msgSend1(button, "setImage:", image);
                syncImagePosition(button);
                log.debug("Set template icon from image data or file", .{});
            } else if (image != null) {
                // An SF Symbol with no configuration inherits a point size from
                // the control's font, which in a status item button renders as a
                // few-pixel speck. Ask for the menu bar's own metrics — 16pt at
                // the large scale — so the glyph matches what AppKit and other
                // menu bar apps draw.
                const NSImageSymbolConfiguration = macos.getClass("NSImageSymbolConfiguration");
                const NSImageSymbolScaleMedium: c_long = 2;
                const NSFontWeightRegular: f64 = 0.0;
                const configuration = macos.msgSendSymbolConfiguration(
                    NSImageSymbolConfiguration,
                    "configurationWithPointSize:weight:scale:",
                    MENU_BAR_ICON_POINT_SIZE,
                    NSFontWeightRegular,
                    NSImageSymbolScaleMedium,
                );

                const configured = if (configuration != null)
                    macos.msgSend1(image, "imageWithSymbolConfiguration:", configuration)
                else
                    image;
                const final_image = if (configured != null) configured else image;

                // Template rendering lets macOS tint the glyph for light mode,
                // dark mode and the highlighted menu bar.
                _ = macos.msgSend1(final_image, "setTemplate:", @as(c_int, 1));
                _ = macos.msgSend1(button, "setImage:", final_image);

                // An NSButton whose imagePosition is NSNoImage — the default for
                // a status item button created with a title — draws no image at
                // all, so the assignment above was invisible.
                syncImagePosition(button);

                log.debug("Set SF Symbol icon: {s}", .{resolved_name});
            } else {
                log.debug("SF Symbol not found: {s}", .{resolved_name});
            }
        } else if (comptime builtin.os.tag == .linux) {
            const tray = @import("tray.zig");
            if (std.mem.startsWith(u8, resolved_name, "data:")) {
                var decoded = tray_menu.decodeIconDataUri(self.allocator, resolved_name) catch {
                    return BridgeError.InvalidJSON;
                };
                defer decoded.deinit(self.allocator);
                try tray.linuxSetIconData(handle, decoded.format, decoded.bytes);
                return;
            }
            if (std.mem.indexOfScalar(u8, resolved_name, '/') != null) {
                const desktop_capabilities = @import("desktop_capabilities.zig");
                desktop_capabilities.checkFsPathAllowed(self.allocator, resolved_name) catch {
                    return BridgeError.PermissionDenied;
                };
            }
            try tray.linuxSetIcon(handle, resolved_name);
        } else if (comptime builtin.os.tag == .windows) {
            const tray = @import("tray.zig");
            if (std.mem.startsWith(u8, resolved_name, "data:")) {
                var decoded = tray_menu.decodeIconDataUri(self.allocator, resolved_name) catch {
                    return BridgeError.InvalidJSON;
                };
                defer decoded.deinit(self.allocator);
                try tray.windowsSetIconData(handle, decoded.format, decoded.bytes);
                return;
            }
            const desktop_capabilities = @import("desktop_capabilities.zig");
            desktop_capabilities.checkFsPathAllowed(self.allocator, resolved_name) catch {
                return BridgeError.PermissionDenied;
            };
            try tray.windowsSetIcon(handle, resolved_name);
        }
    }

    /// Set dock badge (macOS only)
    /// JSON: {"badge": "42"} or {"badge": ""} to clear
    fn setBadge(self: *Self, badge_text: []const u8) !void {
        _ = try self.requireTrayHandle();

        log.debug("setBadge: {s}", .{badge_text});

        if (comptime builtin.os.tag == .macos) {
            const macos = @import("macos.zig");

            // Get NSApplication dock tile
            const NSApplication = macos.getClass("NSApplication");
            const app = macos.msgSend0(NSApplication, "sharedApplication");
            const dock_tile = macos.msgSend0(app, "dockTile");

            // Use autoreleased NSString to avoid leaking manual alloc/init on every badge update.
            const ns_badge = macos.createNSString(badge_text);
            _ = macos.msgSend1(dock_tile, "setBadgeLabel:", ns_badge);

            log.debug("Badge set to: {s}", .{badge_text});
        }
    }

    pub fn deinit(self: *Self) void {
        if (comptime builtin.os.tag == .macos) {
            if (self.current_menu) |menu| {
                tray_menu.destroyNSMenu(menu);
            }
        }
    }
};
