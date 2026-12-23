const std = @import("std");
const builtin = @import("builtin");
const A = @import("bridge_native_ui_actions.zig").A;
const macos = @import("macos.zig");
const window_context = @import("window_context.zig");
const NativeSidebar = @import("components/native_sidebar.zig").NativeSidebar;
const NativeFileBrowser = @import("components/native_file_browser.zig").NativeFileBrowser;
const NativeSplitView = @import("components/native_split_view.zig").NativeSplitView;
const NativeSplitViewController = @import("components/native_split_view_controller.zig").NativeSplitViewController;
const space_switcher = @import("components/native_space_switcher.zig");
const context_menu = @import("components/context_menu.zig");
const bridge_error = @import("bridge_error.zig");
const quick_look = @import("components/quick_look.zig");

const WindowState = struct {
    allocator: std.mem.Allocator,
    window: macos.objc.id,
    sidebars: std.StringHashMap(*NativeSidebar),
    file_browsers: std.StringHashMap(*NativeFileBrowser),
    split_views: std.StringHashMap(*NativeSplitView),
    split_view_controller: ?*NativeSplitViewController = null,
    original_webview: macos.objc.id = null,
    active_context_menu_delegate: ?*context_menu.ContextMenuDelegate = null,
    space_switcher: ?*space_switcher.SpaceSwitcher = null,

    fn init(allocator: std.mem.Allocator, window: macos.objc.id) WindowState {
        return .{
            .allocator = allocator,
            .window = window,
            .sidebars = std.StringHashMap(*NativeSidebar).init(allocator),
            .file_browsers = std.StringHashMap(*NativeFileBrowser).init(allocator),
            .split_views = std.StringHashMap(*NativeSplitView).init(allocator),
        };
    }

    fn deinit(self: *WindowState) void {
        if (self.space_switcher) |switcher| switcher.deinit();
        if (self.active_context_menu_delegate) |delegate| delegate.deinit();
        self.restoreOriginalContent();

        var split_iter = self.split_views.iterator();
        while (split_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            entry.value_ptr.*.deinit();
        }
        self.split_views.deinit();

        var sidebar_iter = self.sidebars.iterator();
        while (sidebar_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            entry.value_ptr.*.deinit();
        }
        self.sidebars.deinit();

        var browser_iter = self.file_browsers.iterator();
        while (browser_iter.next()) |entry| {
            self.allocator.free(entry.key_ptr.*);
            entry.value_ptr.*.deinit();
        }
        self.file_browsers.deinit();
    }

    fn restoreOriginalContent(self: *WindowState) void {
        const controller = self.split_view_controller orelse return;
        const original_webview = self.original_webview;
        // The content view controller is what keeps the displaced WKWebView
        // alive after it leaves NSWindow. Hold a temporary +1 across removing
        // and destroying that controller, then transfer it back to the window.
        // Without this handoff the pointer can be deallocated one statement
        // before `setContentView:` tries to reuse it.
        if (original_webview != null) _ = macos.msgSend0(original_webview, "retain");
        _ = macos.msgSend1(self.window, "setContentViewController:", @as(?*anyopaque, null));
        controller.deinit();
        self.split_view_controller = null;

        if (original_webview != null) {
            _ = macos.msgSend1(self.window, "setContentView:", original_webview);
            _ = macos.msgSend0(original_webview, "release");
        }
        self.original_webview = null;
    }

    fn destroySplitView(self: *WindowState, id: []const u8) bool {
        const entry = self.split_views.fetchRemove(id) orelse return false;
        self.allocator.free(entry.key);
        entry.value.deinit();
        return true;
    }

    fn destroySplitViewsUsingSidebar(self: *WindowState, sidebar: *NativeSidebar) void {
        while (true) {
            var matching_id: ?[]const u8 = null;
            var iter = self.split_views.iterator();
            while (iter.next()) |entry| {
                if (entry.value_ptr.*.usesSidebar(sidebar)) {
                    matching_id = entry.key_ptr.*;
                    break;
                }
            }
            if (matching_id) |id| {
                _ = self.destroySplitView(id);
            } else return;
        }
    }

    fn destroySplitViewsUsingFileBrowser(self: *WindowState, browser: *NativeFileBrowser) void {
        while (true) {
            var matching_id: ?[]const u8 = null;
            var iter = self.split_views.iterator();
            while (iter.next()) |entry| {
                if (entry.value_ptr.*.usesFileBrowser(browser)) {
                    matching_id = entry.key_ptr.*;
                    break;
                }
            }
            if (matching_id) |id| {
                _ = self.destroySplitView(id);
            } else return;
        }
    }
};

/// Bridge handler for native UI components
/// Routes messages from JavaScript to native AppKit components
pub const NativeUIBridge = struct {
    allocator: std.mem.Allocator,
    primary_window: macos.objc.id,
    window_states: std.AutoHashMap(usize, *WindowState),
    is_destroyed: bool,
    // QLPreviewPanel is process-global by AppKit design, so its controller is
    // deliberately app-scoped rather than pretending each window owns a panel.
    quick_look_controller: ?*quick_look.QuickLookController,

    const Self = @This();

    pub fn init(allocator: std.mem.Allocator) NativeUIBridge {
        return .{
            .allocator = allocator,
            .primary_window = null,
            .window_states = std.AutoHashMap(usize, *WindowState).init(allocator),
            .is_destroyed = false,
            .quick_look_controller = null,
        };
    }

    pub fn deinit(self: *Self) void {
        self.is_destroyed = true;

        // Clean up Quick Look controller
        if (self.quick_look_controller) |controller| {
            controller.deinit();
            self.quick_look_controller = null;
        }

        var state_iter = self.window_states.valueIterator();
        while (state_iter.next()) |state| {
            state.*.deinit();
            self.allocator.destroy(state.*);
        }
        self.window_states.deinit();
        self.primary_window = null;

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Bridge destroyed and all components cleaned up\n", .{});
    }

    pub fn setWindow(self: *Self, window: macos.objc.id) void {
        if (self.primary_window == null) self.primary_window = window;
    }

    fn currentWindow(self: *Self) macos.objc.id {
        if (window_context.current()) |handle| return @ptrFromInt(handle);
        return self.primary_window;
    }

    fn currentState(self: *Self) !*WindowState {
        const window = self.currentWindow() orelse return error.NoWindow;
        const key = @intFromPtr(window);
        if (self.window_states.get(key)) |state| return state;

        const state = try self.allocator.create(WindowState);
        errdefer self.allocator.destroy(state);
        state.* = WindowState.init(self.allocator, window);
        errdefer state.deinit();
        try self.window_states.put(key, state);
        return state;
    }

    /// Forget only the UI owned by a permanently destroyed window. Ordinary
    /// close/reopen intentionally keeps this state alive with the retained page.
    pub fn forgetWindow(self: *Self, window: macos.objc.id) void {
        if (window == null) return;
        if (self.window_states.fetchRemove(@intFromPtr(window))) |entry| {
            entry.value.deinit();
            self.allocator.destroy(entry.value);
        }
    }

    /// Handle incoming messages from JavaScript
    pub fn handleMessage(self: *Self, action: []const u8, data: []const u8) !void {
        // Edge case: Bridge is destroyed
        if (self.is_destroyed) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] WARNING: Message received after bridge destroyed. Ignoring.\n", .{});
            return;
        }

        // Edge case: Empty action
        if (action.len == 0) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] WARNING: Empty action received. Ignoring.\n", .{});
            return;
        }

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Action: {s}, Data length: {d}\n", .{ action, data.len });

        if (std.mem.eql(u8, action, A.create_sidebar)) {
            self.createSidebar(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR creating sidebar: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.create_spaces_sidebar)) {
            self.createSpacesSidebar(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR creating spaces switcher: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.set_spaces)) {
            self.setSpaces(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR setting spaces: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.set_active_space)) {
            self.setActiveSpace(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR setting active space: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.add_sidebar_section)) {
            self.addSidebarSection(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR adding sidebar section: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.set_sidebar_sections)) {
            self.setSidebarSections(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR setting sidebar sections: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.update_sidebar_item)) {
            self.updateSidebarItem(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR updating sidebar item: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.set_selected_item)) {
            self.setSelectedItem(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR setting selected item: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.create_file_browser)) {
            self.createFileBrowser(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR creating file browser: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.add_file)) {
            self.addFile(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR adding file: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.add_files)) {
            self.addFiles(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR adding files: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.clear_files)) {
            self.clearFiles(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR clearing files: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.create_split_view)) {
            self.createSplitView(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR creating split view: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.destroy_component)) {
            self.destroyComponent(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR destroying component: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.show_context_menu)) {
            self.showContextMenu(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR showing context menu: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.show_quick_look)) {
            self.showQuickLook(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR showing Quick Look: {any}\n", .{err});
            };
        } else if (std.mem.eql(u8, action, A.close_quick_look)) {
            self.closeQuickLook();
        } else if (std.mem.eql(u8, action, A.toggle_quick_look)) {
            self.toggleQuickLook(data) catch |err| {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] ERROR toggling Quick Look: {any}\n", .{err});
            };
        } else {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] Unknown action: {s}\n", .{action});
        }
    }

    /// Parse a `spaces` array into the switcher's own shape.
    ///
    /// The returned slice borrows every string from `parsed`, so it must be
    /// consumed before the parse arena is freed — `SpaceList.append` copies.
    fn objectValue(value: std.json.Value) !std.json.ObjectMap {
        return switch (value) {
            .object => |object| object,
            else => error.InvalidFieldType,
        };
    }

    fn requiredString(object: std.json.ObjectMap, name: []const u8) ![]const u8 {
        const value = object.get(name) orelse return error.MissingRequiredField;
        return switch (value) {
            .string => |string| string,
            else => error.InvalidFieldType,
        };
    }

    fn optionalString(object: std.json.ObjectMap, name: []const u8) !?[]const u8 {
        const value = object.get(name) orelse return null;
        return switch (value) {
            .string => |string| string,
            .null => null,
            else => error.InvalidFieldType,
        };
    }

    fn arrayValue(value: std.json.Value) ![]std.json.Value {
        return switch (value) {
            .array => |array| array.items,
            else => error.InvalidFieldType,
        };
    }

    fn requiredObject(object: std.json.ObjectMap, name: []const u8) !std.json.ObjectMap {
        return objectValue(object.get(name) orelse return error.MissingRequiredField);
    }

    fn requiredArray(object: std.json.ObjectMap, name: []const u8) ![]std.json.Value {
        return arrayValue(object.get(name) orelse return error.MissingRequiredField);
    }

    fn optionalBool(object: std.json.ObjectMap, name: []const u8) !?bool {
        const value = object.get(name) orelse return null;
        return switch (value) {
            .bool => |boolean| boolean,
            .null => null,
            else => error.InvalidFieldType,
        };
    }

    fn requiredNumber(object: std.json.ObjectMap, name: []const u8) !f64 {
        const value = object.get(name) orelse return error.MissingRequiredField;
        return switch (value) {
            .integer => |integer| @floatFromInt(integer),
            .float => |float| float,
            else => error.InvalidFieldType,
        };
    }

    fn optionalNumber(object: std.json.ObjectMap, name: []const u8) !?f64 {
        const value = object.get(name) orelse return null;
        return switch (value) {
            .integer => |integer| @floatFromInt(integer),
            .float => |float| float,
            .null => null,
            else => error.InvalidFieldType,
        };
    }

    fn fileItem(object: std.json.ObjectMap) !NativeFileBrowser.FileItem {
        return .{
            .id = try requiredString(object, "id"),
            .name = try requiredString(object, "name"),
            .icon = try optionalString(object, "icon"),
            .date_modified = try optionalString(object, "dateModified"),
            .size = try optionalString(object, "size"),
            .kind = try optionalString(object, "kind"),
        };
    }

    fn previewItem(object: std.json.ObjectMap) !quick_look.PreviewItem {
        return .{
            .id = try requiredString(object, "id"),
            .path = try requiredString(object, "path"),
            .title = try optionalString(object, "title"),
        };
    }

    fn optionalIndex(object: std.json.ObjectMap, name: []const u8) !usize {
        const value = object.get(name) orelse return 0;
        return switch (value) {
            .integer => |integer| if (integer >= 0) @intCast(integer) else error.InvalidFieldValue,
            .null => 0,
            else => error.InvalidFieldType,
        };
    }

    fn parseSpaces(allocator: std.mem.Allocator, value: std.json.Value) !std.ArrayList(space_switcher.Space) {
        var spaces: std.ArrayList(space_switcher.Space) = .empty;
        errdefer spaces.deinit(allocator);

        const values = switch (value) {
            .array => |array| array.items,
            else => return error.InvalidFieldType,
        };
        for (values) |entry| {
            const obj = try objectValue(entry);
            const space_id = try requiredString(obj, "id");
            try spaces.append(allocator, .{
                .id = space_id,
                .label = try optionalString(obj, "label") orelse space_id,
                .icon = try optionalString(obj, "icon"),
                .tint = try optionalString(obj, "tint"),
            });
        }

        return spaces;
    }

    /// Create the native switcher for Arc-style sidebar spaces.
    ///
    /// Deliberately *not* a second `NativeSidebar`: the spaces and their rows
    /// stay in the webview, and this only puts a real control in the window
    /// chrome. That keeps it clear of the one-sidebar-per-window restriction in
    /// `createSidebar`, so a window can have both.
    fn createSpacesSidebar(self: *Self, data: []const u8) !void {
        if (data.len == 0) return error.EmptyData;
        const state = try self.currentState();

        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, data, .{}) catch
            return error.MalformedJSON;
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const id_str = try requiredString(root, "id");

        var spaces = if (root.get("spaces")) |v|
            try parseSpaces(self.allocator, v)
        else
            std.ArrayList(space_switcher.Space).empty;
        defer spaces.deinit(self.allocator);

        const active = try optionalString(root, "activeSpace");

        // Build and attach the replacement before retiring the live control.
        // Allocation failure must leave the window's current switcher usable,
        // just like the registry-backed component creation paths below.
        const replacement = try space_switcher.create(
            self.allocator,
            state.window,
            if (window_context.currentWebView()) |webview| @ptrFromInt(webview) else macos.webViewForWindow(state.window) orelse null,
            id_str,
            spaces.items,
            active,
        );
        if (state.space_switcher) |previous| previous.deinit();
        state.space_switcher = replacement;

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Spaces switcher '{s}' with {d} space(s)\n", .{ id_str, spaces.items.len });
    }

    fn setSpaces(self: *Self, data: []const u8) !void {
        if (data.len == 0) return error.EmptyData;
        const state = try self.currentState();

        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, data, .{}) catch
            return error.MalformedJSON;
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const spaces_value = root.get("spaces") orelse return error.MissingRequiredField;
        var spaces = try parseSpaces(self.allocator, spaces_value);
        defer spaces.deinit(self.allocator);

        const switcher = state.space_switcher orelse return error.SpacesSidebarNotFound;
        try space_switcher.setSpaces(switcher, spaces.items);
    }

    fn setActiveSpace(self: *Self, data: []const u8) !void {
        if (data.len == 0) return error.EmptyData;
        const state = try self.currentState();

        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, data, .{}) catch
            return error.MalformedJSON;
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const space_id = try requiredString(root, "spaceId");
        const switcher = state.space_switcher orelse return error.SpacesSidebarNotFound;
        space_switcher.setActiveSpace(switcher, space_id);
    }

    /// Create a new sidebar component using NSSplitViewController with native Liquid Glass
    fn createSidebar(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        // Edge case: Empty data
        if (data.len == 0) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] ERROR: Empty data for createSidebar\n", .{});
            return error.EmptyData;
        }

        // Edge case: Missing window reference
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Parsing JSON: {s}\n", .{data});

        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, data, .{}) catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] JSON parse error: {any}\n", .{err});
            return error.MalformedJSON;
        };
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const id_str = requiredString(root, "id") catch |err| {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] ERROR: Missing 'id' field in createSidebar data\n", .{});
            return err;
        };

        // Check if a sidebar already exists
        if (state.sidebars.count() > 0) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] WARNING: Sidebar already exists. Only one sidebar is supported. Ignoring request for: {s}\n", .{id_str});
            return;
        }

        // Reserve the registry slot before creating AppKit state. From this
        // point on, every allocation is covered by an errdefer and the final
        // insertion cannot fail, so callers never inherit a half-created
        // sidebar or a dangling registry entry after an allocation failure.
        try state.sidebars.ensureUnusedCapacity(1);
        const id_copy = try self.allocator.dupe(u8, id_str);
        errdefer self.allocator.free(id_copy);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[LiquidGlass] Creating sidebar with NSSplitViewController: {s}\n", .{id_str});

        // Create sidebar
        const sidebar = try NativeSidebar.init(self.allocator);
        errdefer sidebar.deinit();

        if (root.get("sections")) |sections_value| {
            for (try arrayValue(sections_value)) |section_value| {
                const section_obj = try objectValue(section_value);
                const section_id = try optionalString(section_obj, "id") orelse "section";
                // The heading, under any of the names the API has used. A
                // section without one has no heading, not its id as one: an
                // id is code, and showed in the sidebar as "mailboxes".
                const section_label = try optionalString(section_obj, "header") orelse
                    try optionalString(section_obj, "label") orelse
                    try optionalString(section_obj, "title");
                const items_value = section_obj.get("items") orelse continue;

                var items: std.ArrayList(NativeSidebar.SidebarItem) = .empty;
                defer items.deinit(self.allocator);

                for (try arrayValue(items_value)) |item_value| {
                    const item_obj = try objectValue(item_value);
                    const item_id = try optionalString(item_obj, "id") orelse "item";
                    const item_label = try optionalString(item_obj, "label") orelse item_id;
                    try items.append(self.allocator, .{
                        .id = item_id,
                        .label = item_label,
                        .icon = try optionalString(item_obj, "icon"),
                        .badge = try optionalString(item_obj, "badge"),
                    });
                }

                try sidebar.addSection(.{
                    .id = section_id,
                    .header = section_label,
                    .items = items.items,
                });
            }
        }

        // Add to the window that sent this bridge message.
        const window = state.window;
        {
            // Save the original webview (current content view)
            const original_webview = macos.msgSend0(window, "contentView");
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[LiquidGlass] Saved original webview: {*}\n", .{original_webview});

            // Create NSSplitViewController
            const split_vc = try NativeSplitViewController.init(self.allocator);
            errdefer split_vc.deinit();

            // CRITICAL: Add sidebar FIRST (AppKit applies Liquid Glass automatically)
            try split_vc.setSidebar(sidebar.getView());
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[LiquidGlass] Sidebar added with native Liquid Glass material\n", .{});

            // CRITICAL: Add content SECOND (extends full-width under sidebar)
            try split_vc.setContent(original_webview);
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[LiquidGlass] Content extends under floating sidebar\n", .{});

            // The native sidebar replaces a web sidebar's title-bar row.
            macos.removeWebSidebarChromeControls(window);

            // Set split view controller as window's content view controller
            _ = macos.msgSend1(window, "setContentViewController:", split_vc.getSplitViewController());
            // The page now sits right of the sidebar with no buttons over it;
            // tell it, so it stops leaving room for them.
            macos.publishWindowChrome(window, .always);
            state.original_webview = original_webview;
            state.split_view_controller = split_vc;
            state.sidebars.putAssumeCapacityNoClobber(id_copy, sidebar);
            // Selections go back to the page that made the sidebar.
            sidebar.reportSelectionsTo(id_str, if (window_context.currentWebView()) |webview| @ptrFromInt(webview) else macos.webViewForWindow(state.window) orelse null) catch {};
            if (root.get("selected")) |selected| switch (selected) {
                .string => |item_id| sidebar.setSelectedItem(item_id),
                else => {},
            };
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[LiquidGlass] Set NSSplitViewController as window content view controller\n", .{});

            // Reposition the traffic lights to float over the sidebar.
            //
            // The height is read from the window rather than assumed. It used
            // to be written `const traffic_light_y: f64 = 787.0; // 800
            // (window height) - 13`, which is only right for a window that
            // happens to be 800pt tall; every other size put the buttons off
            // the intended row, and the further from 800 the worse.
            //
            // Whether any of this takes effect is a separate question, and the
            // answer on the titlebar-hidden path is no: rebuilding that one
            // with deliberately different constants produced pixel-identical
            // output, because AppKit re-lays out the standard buttons after
            // window configuration and overwrites a one-shot origin. That code
            // has been removed from `macos.zig`. This path is the native-sidebar
            // bridge and is not exercised by a plain titlebar-hidden window, so
            // it is corrected rather than deleted — if it is dead too, it is at
            // least no longer dead AND wrong.
            const window_frame = macos.msgSendRect(window, "frame");
            const traffic_light_y: f64 = window_frame.size.height - 13.0;

            const closeButton = macos.msgSend1(window, "standardWindowButton:", @as(c_ulong, 0));
            if (closeButton != null) {
                _ = macos.msgSend2(closeButton, "setFrameOrigin:", @as(f64, 13.0), traffic_light_y);
            }

            const miniButton = macos.msgSend1(window, "standardWindowButton:", @as(c_ulong, 1));
            if (miniButton != null) {
                _ = macos.msgSend2(miniButton, "setFrameOrigin:", @as(f64, 33.0), traffic_light_y);
            }

            const zoomButton = macos.msgSend1(window, "standardWindowButton:", @as(c_ulong, 2));
            if (zoomButton != null) {
                _ = macos.msgSend2(zoomButton, "setFrameOrigin:", @as(f64, 53.0), traffic_light_y);
            }

            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug")) {
                std.debug.print("[LiquidGlass] Repositioned traffic lights over sidebar at y={d}\n", .{traffic_light_y});
                std.debug.print("[LiquidGlass] Native Liquid Glass sidebar created successfully\n", .{});
            }
        }
    }

    /// Add a section to an existing sidebar
    fn addSidebarSection(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const sidebar_id = try requiredString(root, "sidebarId");
        const section_data = try requiredObject(root, "section");

        // Get sidebar from registry
        const sidebar = state.sidebars.get(sidebar_id) orelse return error.SidebarNotFound;

        const section_id = try requiredString(section_data, "id");
        const header = try optionalString(section_data, "header");
        const items_json = try requiredArray(section_data, "items");

        // Build items array
        var items: std.ArrayList(NativeSidebar.SidebarItem) = .empty;
        defer items.deinit(self.allocator);

        for (items_json) |item_json| {
            const item_obj = try objectValue(item_json);
            try items.append(self.allocator, .{
                .id = try requiredString(item_obj, "id"),
                .label = try requiredString(item_obj, "label"),
                .icon = try optionalString(item_obj, "icon"),
                .badge = try optionalString(item_obj, "badge"),
            });
        }

        // Add section to sidebar
        try sidebar.addSection(.{
            .id = section_id,
            .header = header,
            .items = items.items,
        });

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Added section '{s}' to sidebar '{s}'\n", .{ section_id, sidebar_id });
    }

    /// Replace every section of a live sidebar (counts, sources, rows that
    /// come and go). The selection is kept by id when it still exists.
    fn setSidebarSections(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();
        const root = try objectValue(parsed.value);
        const sidebar = state.sidebars.get(try requiredString(root, "sidebarId")) orelse return error.SidebarNotFound;

        // Item slices borrow from `parsed`; NativeSidebar copies what it keeps.
        var sections: std.ArrayList(NativeSidebar.SidebarSection) = .empty;
        defer sections.deinit(self.allocator);
        var item_lists: std.ArrayList(std.ArrayList(NativeSidebar.SidebarItem)) = .empty;
        defer {
            for (item_lists.items) |*list| list.deinit(self.allocator);
            item_lists.deinit(self.allocator);
        }
        for (try requiredArray(root, "sections")) |section_value| {
            const section_obj = try objectValue(section_value);
            var items: std.ArrayList(NativeSidebar.SidebarItem) = .empty;
            errdefer items.deinit(self.allocator);
            if (section_obj.get("items")) |items_value| {
                for (try arrayValue(items_value)) |item_value| {
                    const item_obj = try objectValue(item_value);
                    try items.append(self.allocator, .{
                        .id = try requiredString(item_obj, "id"),
                        .label = try optionalString(item_obj, "label") orelse try requiredString(item_obj, "id"),
                        .icon = try optionalString(item_obj, "icon"),
                        .badge = try optionalString(item_obj, "badge"),
                    });
                }
            }
            try item_lists.append(self.allocator, items);
            const section_id = try optionalString(section_obj, "id") orelse "section";
            try sections.append(self.allocator, .{
                .id = section_id,
                .header = try optionalString(section_obj, "header") orelse try optionalString(section_obj, "label") orelse try optionalString(section_obj, "title"),
                .items = item_lists.items[item_lists.items.len - 1].items,
            });
        }
        try sidebar.setSections(sections.items);
    }

    /// Change one item's label, icon or badge without rebuilding the sidebar.
    fn updateSidebarItem(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();
        const root = try objectValue(parsed.value);
        const sidebar = state.sidebars.get(try requiredString(root, "sidebarId")) orelse return error.SidebarNotFound;
        try sidebar.updateItem(
            try requiredString(root, "itemId"),
            try optionalString(root, "label"),
            try optionalString(root, "icon"),
            try optionalString(root, "badge"),
        );
    }

    /// Set selected item in sidebar
    fn setSelectedItem(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const sidebar_id = try requiredString(root, "sidebarId");
        const item_id = try requiredString(root, "itemId");

        const sidebar = state.sidebars.get(sidebar_id) orelse return error.SidebarNotFound;
        sidebar.setSelectedItem(item_id);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Selected item '{s}' in sidebar '{s}'\n", .{ item_id, sidebar_id });
    }

    /// Create a new file browser component
    fn createFileBrowser(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const id = try requiredString(root, "id");
        if (state.file_browsers.contains(id)) return error.ComponentAlreadyExists;
        try state.file_browsers.ensureUnusedCapacity(1);

        const id_copy = try self.allocator.dupe(u8, id);
        errdefer self.allocator.free(id_copy);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Creating file browser: {s}\n", .{id});

        // Create file browser
        const browser = try NativeFileBrowser.init(self.allocator);
        errdefer browser.deinit();

        // Add to the window that sent this bridge message.
        const window = state.window;
        {
            const content_view = macos.msgSend0(window, "contentView");
            const browser_view = browser.getView();

            // Get window frame using typed NSRect ABI (avoiding stack OOB read)
            const frame = macos.msgSendRect(window, "frame");
            const window_width = frame.size.width;
            const window_height = frame.size.height;

            browser.setFrame(240, 0, window_width - 240, window_height);
            browser.setAutoresizingMask(18); // Width + Height resizable

            _ = macos.msgSend1(content_view, "addSubview:", browser_view);
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] File browser added to window\n", .{});
        }

        state.file_browsers.putAssumeCapacityNoClobber(id_copy, browser);
    }

    /// Add a single file to file browser
    fn addFile(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const browser_id = try requiredString(root, "browserId");
        const file_data = try requiredObject(root, "file");

        const browser = state.file_browsers.get(browser_id) orelse return error.BrowserNotFound;

        const file = try fileItem(file_data);

        try browser.addFile(file);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Added file '{s}' to browser '{s}'\n", .{ file.name, browser_id });
    }

    /// Add multiple files to file browser
    fn addFiles(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const browser_id = try requiredString(root, "browserId");
        const files_json = try requiredArray(root, "files");

        const browser = state.file_browsers.get(browser_id) orelse return error.BrowserNotFound;

        var files: std.ArrayList(NativeFileBrowser.FileItem) = .empty;
        defer files.deinit(self.allocator);

        for (files_json) |file_json| {
            try files.append(self.allocator, try fileItem(try objectValue(file_json)));
        }

        try browser.addFiles(files.items);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Added {d} files to browser '{s}'\n", .{ files.items.len, browser_id });
    }

    /// Clear all files from file browser
    fn clearFiles(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const browser_id = try requiredString(root, "browserId");

        const browser = state.file_browsers.get(browser_id) orelse return error.BrowserNotFound;
        browser.clearFiles();

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Cleared files from browser '{s}'\n", .{browser_id});
    }

    /// Create a split view combining sidebar and file browser
    fn createSplitView(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const id = try requiredString(root, "id");
        const sidebar_id = try requiredString(root, "sidebarId");
        const browser_id = try requiredString(root, "browserId");
        if (state.split_views.contains(id)) return error.ComponentAlreadyExists;
        try state.split_views.ensureUnusedCapacity(1);

        const id_copy = try self.allocator.dupe(u8, id);
        errdefer self.allocator.free(id_copy);

        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Creating split view: {s}\n", .{id});

        // Get sidebar and browser
        const sidebar = state.sidebars.get(sidebar_id) orelse return error.SidebarNotFound;
        const browser = state.file_browsers.get(browser_id) orelse return error.BrowserNotFound;

        // Create split view
        const split_view = try NativeSplitView.init(self.allocator, .{});
        errdefer split_view.deinit();

        // Add components to split view
        split_view.setSidebar(sidebar);
        split_view.setFileBrowser(browser);

        // Add to the window that sent this bridge message.
        const window = state.window;
        {
            const content_view = macos.msgSend0(window, "contentView");
            const split_view_obj = split_view.getView();

            // Get window frame using typed NSRect ABI (avoiding stack OOB read)
            const frame = macos.msgSendRect(window, "frame");
            const window_width = frame.size.width;
            const window_height = frame.size.height;

            split_view.setFrame(0, 0, window_width, window_height);
            split_view.setAutoresizingMask(18); // Width + Height resizable

            _ = macos.msgSend1(content_view, "addSubview:", split_view_obj);
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] Split view added to window\n", .{});
        }

        state.split_views.putAssumeCapacityNoClobber(id_copy, split_view);
    }

    /// Destroy a component
    fn destroyComponent(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const id = try requiredString(root, "id");
        const component_type = try requiredString(root, "type");

        if (std.mem.eql(u8, component_type, "sidebar")) {
            if (state.sidebars.get(id)) |sidebar| {
                state.destroySplitViewsUsingSidebar(sidebar);
                state.restoreOriginalContent();
            }
            if (state.sidebars.fetchRemove(id)) |entry| {
                self.allocator.free(entry.key);
                entry.value.deinit();
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] Destroyed sidebar '{s}'\n", .{id});
            }
        } else if (std.mem.eql(u8, component_type, "fileBrowser")) {
            if (state.file_browsers.get(id)) |browser| {
                state.destroySplitViewsUsingFileBrowser(browser);
            }
            if (state.file_browsers.fetchRemove(id)) |entry| {
                self.allocator.free(entry.key);
                entry.value.deinit();
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] Destroyed file browser '{s}'\n", .{id});
            }
        } else if (std.mem.eql(u8, component_type, "splitView")) {
            if (state.destroySplitView(id)) {
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] Destroyed split view '{s}'\n", .{id});
            }
        } else if (std.mem.eql(u8, component_type, "spacesSidebar")) {
            // Guarded by id: a second consumer tearing down its own switcher
            // must not remove the one that is currently installed.
            if (state.space_switcher) |switcher| {
                if (!space_switcher.isActive(switcher, id)) return;
                switcher.deinit();
                state.space_switcher = null;
                if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                    std.debug.print("[NativeUI] Destroyed spaces switcher '{s}'\n", .{id});
            }
        }
    }

    /// Show a context menu at a specific position
    /// Expected JSON format:
    /// {
    ///   "targetId": "item-id",
    ///   "targetType": "sidebar" | "file",
    ///   "x": 100,
    ///   "y": 200,
    ///   "items": [
    ///     { "id": "open", "title": "Open", "icon": "arrow.up.forward.square", "shortcut": "cmd+o" },
    ///     { "id": "separator", "title": "", "type": "separator" },
    ///     { "id": "delete", "title": "Move to Trash", "icon": "trash" }
    ///   ]
    /// }
    fn showContextMenu(self: *Self, data: []const u8) !void {
        const state = try self.currentState();
        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const target_id = try optionalString(root, "targetId") orelse "";
        const target_type = try optionalString(root, "targetType") orelse "general";
        const selected_id = try optionalString(root, "selectedId");
        const positioning = try optionalString(root, "positioning") orelse "context";
        const is_popup_positioning = std.mem.eql(u8, positioning, "popup");
        const min_width = try optionalNumber(root, "minWidth");

        // Get position (useCursorPosition anchors at the live mouse pointer; otherwise x/y are required)
        const use_cursor_position = try optionalBool(root, "useCursorPosition") orelse false;
        const x = if (use_cursor_position) (try optionalNumber(root, "x") orelse 0) else try requiredNumber(root, "x");
        const y = if (use_cursor_position) (try optionalNumber(root, "y") orelse 0) else try requiredNumber(root, "y");

        // Parse menu items
        const items_json = try requiredArray(root, "items");
        var items: std.ArrayList(context_menu.MenuItem) = .empty;
        defer items.deinit(self.allocator);
        var owned_submenus: std.ArrayList([]const context_menu.MenuItem) = .empty;
        defer {
            for (owned_submenus.items) |submenu| self.allocator.free(submenu);
            owned_submenus.deinit(self.allocator);
        }

        for (items_json) |item_json| {
            const item_obj = try objectValue(item_json);
            const item_type_str = try optionalString(item_obj, "type") orelse "standard";
            const is_separator = (try optionalBool(item_obj, "separator") orelse false) or std.mem.eql(u8, item_type_str, "separator");

            const item_type: context_menu.MenuItemType = if (is_separator)
                .separator
            else if (std.mem.eql(u8, item_type_str, "submenu") or item_obj.get("submenu") != null)
                .submenu
            else
                .standard;

            // Parse nested submenu items if present
            var submenu_items: ?[]const context_menu.MenuItem = null;
            if (item_type == .submenu) {
                if (item_obj.get("submenu")) |submenu_json| {
                    var submenu_list: std.ArrayList(context_menu.MenuItem) = .empty;
                    defer submenu_list.deinit(self.allocator);
                    for (try arrayValue(submenu_json)) |sub_item_json| {
                        const sub_obj = try objectValue(sub_item_json);
                        const sub_type_str = try optionalString(sub_obj, "type") orelse "standard";
                        const sub_is_separator = (try optionalBool(sub_obj, "separator") orelse false) or std.mem.eql(u8, sub_type_str, "separator");
                        const sub_type: context_menu.MenuItemType = if (sub_is_separator)
                            .separator
                        else
                            .standard;

                        const sub_id = try optionalString(sub_obj, "id") orelse "";
                        const sub_title = try optionalString(sub_obj, "title") orelse try optionalString(sub_obj, "label") orelse "";
                        const sub_enabled = try optionalBool(sub_obj, "enabled") orelse if (try optionalBool(sub_obj, "disabled")) |d| !d else true;
                        try submenu_list.append(self.allocator, .{
                            .id = sub_id,
                            .title = sub_title,
                            .icon = try optionalString(sub_obj, "icon") orelse try optionalString(sub_obj, "symbol"),
                            .shortcut = try optionalString(sub_obj, "shortcut"),
                            .enabled = sub_enabled,
                            .checked = try optionalBool(sub_obj, "checked") orelse false,
                            .item_type = sub_type,
                            .submenu_items = null, // Only one level deep
                        });
                    }
                    if (submenu_list.items.len > 0) {
                        const owned = try submenu_list.toOwnedSlice(self.allocator);
                        errdefer self.allocator.free(owned);
                        try owned_submenus.append(self.allocator, owned);
                        submenu_items = owned;
                    }
                }
            }

            const item_id = if (item_type == .separator)
                (try optionalString(item_obj, "id") orelse "")
            else
                try requiredString(item_obj, "id");
            const item_title = if (item_type == .separator)
                (try optionalString(item_obj, "title") orelse try optionalString(item_obj, "label") orelse "")
            else
                (try optionalString(item_obj, "title") orelse try optionalString(item_obj, "label") orelse return error.MissingRequiredField);
            const item_enabled = try optionalBool(item_obj, "enabled") orelse if (try optionalBool(item_obj, "disabled")) |d| !d else true;
            const explicit_checked = try optionalBool(item_obj, "checked");
            const item_checked = explicit_checked orelse (is_popup_positioning and selected_id != null and std.mem.eql(u8, item_id, selected_id.?));

            try items.append(self.allocator, .{
                .id = item_id,
                .title = item_title,
                .icon = try optionalString(item_obj, "icon") orelse try optionalString(item_obj, "symbol"),
                .shortcut = try optionalString(item_obj, "shortcut"),
                .enabled = item_enabled,
                .checked = item_checked,
                .item_type = item_type,
                .submenu_items = submenu_items,
            });
        }

        // Get the view to show the menu in
        var view: macos.objc.id = null;
        if (std.mem.eql(u8, target_type, "sidebar")) {
            // Use the sidebar's view
            var sidebar_iter = state.sidebars.valueIterator();
            if (sidebar_iter.next()) |sidebar| {
                view = sidebar.*.getView();
            }
        } else if (std.mem.eql(u8, target_type, "file")) {
            // Use the file browser's view
            var browser_iter = state.file_browsers.valueIterator();
            if (browser_iter.next()) |browser| {
                view = browser.*.getView();
            }
        }

        // A menu the page opens for itself is anchored to the page: the
        // coordinates it sends are the event's clientX/clientY, which only
        // mean something in its own webview.
        const from_page = view == null;
        if (from_page) {
            view = macos.getMessageWebView();
        }

        // Fallback to window's content view
        if (view == null) {
            view = macos.msgSend0(state.window, "contentView");
        }

        if (view == null) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] ERROR: No view available for context menu\n", .{});
            return error.NoViewAvailable;
        }

        // Do not disturb the previous valid delegate until every fallible part
        // of the replacement is ready. The popup call below is synchronous, so
        // releasing the menu afterwards is safe while the delegate stays owned
        // by this window until its next menu or permanent teardown.
        const delegate = try context_menu.ContextMenuDelegate.init(self.allocator, target_id, target_type);
        errdefer delegate.deinit();
        const menu = try context_menu.createMenu(self.allocator, "", items.items, delegate);
        defer _ = macos.msgSend0(menu, "release");
        if (min_width) |mw| context_menu.setMinimumWidth(menu, mw);

        if (state.active_context_menu_delegate) |prev_delegate| prev_delegate.deinit();
        state.active_context_menu_delegate = delegate;

        // Page coordinates run down from the top. AppKit's run up from the
        // bottom unless the view is flipped, so an unflipped view would open
        // the menu mirrored about the middle of the window.
        const point = if (use_cursor_position)
            cursorPointInView(view)
        else
            pagePointInView(view, from_page, x, y);

        // Show the menu. For popup positioning (NSPopUpButton behavior), align
        // the currently selected item directly over the anchor point.
        const positioning_item: macos.objc.id = if (is_popup_positioning)
            if (selected_id) |sid| context_menu.findMenuItemById(menu, delegate, sid) else @as(macos.objc.id, null)
        else
            @as(macos.objc.id, null);
        context_menu.showPopupMenu(menu, view, point, positioning_item);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Showed context menu for {s} '{s}' at ({d}, {d})\n", .{ target_type, target_id, x, y });

        // Tell the page. Clicking an item used to end at a native callback
        // nothing ever registered, so a context menu could be shown but never
        // acted on. The reply resolves `craft.nativeUI.showContextMenu()`, and
        // the event reaches `onContextMenuAction` listeners - including the
        // menus a dismissal closes, as `id: null`.
        const json = try contextMenuResultJson(self.allocator, delegate.callback_data.selectedItemId(), target_id, target_type);
        defer self.allocator.free(json);
        bridge_error.sendResultToJS(self.allocator, "showContextMenu", json);
        const script = try std.fmt.allocPrint(
            self.allocator,
            "window.dispatchEvent(new CustomEvent('craft:contextmenu:action',{{detail:{s}}}))",
            .{json},
        );
        defer self.allocator.free(script);
        macos.tryEvalJSInWebView(macos.getMessageWebView(), script) catch {};
    }

    /// Show Quick Look panel for files
    /// Expected JSON format:
    /// {
    ///   "files": [
    ///     { "id": "file-1", "path": "/path/to/file.pdf", "title": "Document.pdf" },
    ///     { "id": "file-2", "path": "/path/to/image.png" }
    ///   ],
    ///   "currentIndex": 0  // Optional, defaults to 0
    /// }
    fn showQuickLook(self: *Self, data: []const u8) !void {
        // Check if Quick Look is available
        if (!quick_look.isQuickLookAvailable()) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] ERROR: Quick Look is not available on this system\n", .{});
            return error.QuickLookNotAvailable;
        }

        const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, data, .{});
        defer parsed.deinit();

        const root = try objectValue(parsed.value);
        const files_json = try requiredArray(root, "files");
        const current_index = try optionalIndex(root, "currentIndex");

        var items: std.ArrayList(quick_look.PreviewItem) = .empty;
        defer items.deinit(self.allocator);
        try items.ensureTotalCapacity(self.allocator, files_json.len);
        for (files_json) |file_json| {
            items.appendAssumeCapacity(try previewItem(try objectValue(file_json)));
        }

        // Create or reuse Quick Look controller
        if (self.quick_look_controller == null) {
            self.quick_look_controller = try quick_look.QuickLookController.init(self.allocator);
        }

        const controller = self.quick_look_controller.?;

        try controller.setPreviewItems(items.items);
        controller.setCurrentPreviewIndex(current_index);

        // Show the panel
        controller.showPanel();
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Showed Quick Look with {d} files\n", .{files_json.len});
    }

    /// Close Quick Look panel
    fn closeQuickLook(self: *Self) void {
        if (self.quick_look_controller) |controller| {
            controller.closePanel();
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] Closed Quick Look panel\n", .{});
        }
    }

    /// Toggle Quick Look panel (show/hide)
    /// Expected JSON format: same as showQuickLook
    fn toggleQuickLook(self: *Self, data: []const u8) !void {
        // Check if Quick Look is available
        if (!quick_look.isQuickLookAvailable()) {
            if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                std.debug.print("[NativeUI] ERROR: Quick Look is not available on this system\n", .{});
            return error.QuickLookNotAvailable;
        }

        // If controller exists and panel is visible, close it
        if (self.quick_look_controller) |controller| {
            const QLPreviewPanel = macos.getClass("QLPreviewPanel");
            if (QLPreviewPanel != null) {
                const panel = macos.msgSend0(QLPreviewPanel, "sharedPreviewPanel");
                const isVisible = @as(
                    *const fn (macos.objc.id, macos.objc.SEL) callconv(.c) bool,
                    @ptrCast(&macos.objc.objc_msgSend),
                );

                if (isVisible(panel, macos.sel("isVisible"))) {
                    controller.closePanel();
                    if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
                        std.debug.print("[NativeUI] Toggled Quick Look OFF\n", .{});
                    return;
                }
            }
        }

        // Otherwise, show the panel with provided data
        try self.showQuickLook(data);
        if (comptime std.ascii.eqlIgnoreCase(@tagName(builtin.mode), "debug"))
            std.debug.print("[NativeUI] Toggled Quick Look ON\n", .{});
    }
};

/// Convert a point the page measured (CSS pixels from the top left of its
/// viewport) into `view`'s coordinate space. Only a page-anchored point needs
/// it; sidebar and file-browser menus are already in their view's space.
fn pagePointInView(view: macos.objc.id, from_page: bool, x: f64, y: f64) macos.NSPoint {
    if (!from_page or macos.msgSendBool(view, "isFlipped")) return .{ .x = x, .y = y };
    const height = macos.msgSendRect(view, "bounds").size.height;
    return .{ .x = x, .y = height - y };
}

fn cursorPointInView(view: macos.objc.id) macos.NSPoint {
    const NSEvent = macos.getClass("NSEvent");
    const get_mouse = @as(
        *const fn (macos.objc.Class, macos.objc.SEL) callconv(.c) macos.NSPoint,
        @ptrCast(&macos.objc.objc_msgSend),
    );
    const screen_pt = get_mouse(NSEvent, macos.sel("mouseLocation"));
    const win = macos.msgSend0(view, "window");
    if (win == @as(macos.objc.id, null)) return screen_pt;
    const from_screen = @as(
        *const fn (macos.objc.id, macos.objc.SEL, macos.NSPoint) callconv(.c) macos.NSPoint,
        @ptrCast(&macos.objc.objc_msgSend),
    );
    const win_pt = from_screen(win, macos.sel("convertPointFromScreen:"), screen_pt);
    const to_view = @as(
        *const fn (macos.objc.id, macos.objc.SEL, macos.NSPoint, macos.objc.id) callconv(.c) macos.NSPoint,
        @ptrCast(&macos.objc.objc_msgSend),
    );
    return to_view(view, macos.sel("convertPoint:fromView:"), win_pt, @as(macos.objc.id, null));
}

/// `{"id":…,"targetId":…,"targetType":…}`, with `id` null when the menu was
/// dismissed. Ids come from the page, so they are escaped like any other
/// string headed back into JavaScript.
fn contextMenuResultJson(allocator: std.mem.Allocator, chosen: ?[]const u8, target_id: []const u8, target_type: []const u8) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.appendSlice(allocator, "{\"id\":");
    if (chosen) |id| {
        try out.append(allocator, '"');
        try bridge_error.appendJsonEscaped(allocator, &out, id);
        try out.append(allocator, '"');
    } else try out.appendSlice(allocator, "null");
    try out.appendSlice(allocator, ",\"targetId\":\"");
    try bridge_error.appendJsonEscaped(allocator, &out, target_id);
    try out.appendSlice(allocator, "\",\"targetType\":\"");
    try bridge_error.appendJsonEscaped(allocator, &out, target_type);
    try out.appendSlice(allocator, "\"}");
    return out.toOwnedSlice(allocator);
}

test "a context menu result names the chosen item and escapes page-supplied ids" {
    const allocator = std.testing.allocator;
    const chosen = try contextMenuResultJson(allocator, "archive", "chat \"1\"", "general");
    defer allocator.free(chosen);
    try std.testing.expectEqualStrings("{\"id\":\"archive\",\"targetId\":\"chat \\\"1\\\"\",\"targetType\":\"general\"}", chosen);

    const dismissed = try contextMenuResultJson(allocator, null, "line\nbreak", "general");
    defer allocator.free(dismissed);
    try std.testing.expectEqualStrings("{\"id\":null,\"targetId\":\"line\\nbreak\",\"targetType\":\"general\"}", dismissed);
}

test "native UI component registries are isolated by sending window" {
    var bridge = NativeUIBridge.init(std.testing.allocator);
    defer bridge.deinit();
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x1000, 0x1001);
    const first = try bridge.currentState();
    window_context.pop();

    window_context.push(0x2000, 0x2001);
    const second = try bridge.currentState();
    window_context.pop();

    window_context.push(0x1000, 0x1001);
    defer window_context.pop();
    try std.testing.expectEqual(first, try bridge.currentState());
    try std.testing.expect(first != second);
    try std.testing.expectEqual(@as(usize, 2), bridge.window_states.count());
}

test "forgetting a window preserves other native UI state" {
    var bridge = NativeUIBridge.init(std.testing.allocator);
    defer bridge.deinit();
    window_context.resetForTesting();
    defer window_context.resetForTesting();

    window_context.push(0x1000, 0x1001);
    _ = try bridge.currentState();
    window_context.pop();
    window_context.push(0x2000, 0x2001);
    const survivor = try bridge.currentState();
    window_context.pop();

    bridge.forgetWindow(@ptrFromInt(0x1000));
    try std.testing.expectEqual(@as(usize, 1), bridge.window_states.count());
    try std.testing.expectEqual(survivor, bridge.window_states.get(0x2000).?);
}

test "spaces parser rejects malformed shapes without unchecked union access" {
    const cases = [_][]const u8{
        "{}",
        "[1]",
        "[{\"id\":1}]",
        "[{\"id\":\"work\",\"label\":false}]",
        "[{\"id\":\"work\",\"icon\":[]}]",
    };

    for (cases) |source| {
        const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, source, .{});
        defer parsed.deinit();
        try std.testing.expectError(
            error.InvalidFieldType,
            NativeUIBridge.parseSpaces(std.testing.allocator, parsed.value),
        );
    }
}

test "spaces parser preserves valid optional strings and nulls" {
    const parsed = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "[{\"id\":\"work\",\"label\":\"Work\",\"icon\":null,\"tint\":\"#4488ff\"}]",
        .{},
    );
    defer parsed.deinit();

    var spaces = try NativeUIBridge.parseSpaces(std.testing.allocator, parsed.value);
    defer spaces.deinit(std.testing.allocator);
    try std.testing.expectEqual(@as(usize, 1), spaces.items.len);
    try std.testing.expectEqualStrings("work", spaces.items[0].id);
    try std.testing.expectEqualStrings("Work", spaces.items[0].label);
    try std.testing.expect(spaces.items[0].icon == null);
    try std.testing.expectEqualStrings("#4488ff", spaces.items[0].tint.?);
}

test "native file parser rejects missing and malformed fields" {
    const cases = [_]struct {
        source: []const u8,
        expected: anyerror,
    }{
        .{ .source = "{}", .expected = error.MissingRequiredField },
        .{ .source = "{\"id\":1,\"name\":\"Report\"}", .expected = error.InvalidFieldType },
        .{ .source = "{\"id\":\"report\",\"name\":false}", .expected = error.InvalidFieldType },
        .{ .source = "{\"id\":\"report\",\"name\":\"Report\",\"icon\":[]}", .expected = error.InvalidFieldType },
    };

    for (cases) |case| {
        const parsed = try std.json.parseFromSlice(std.json.Value, std.testing.allocator, case.source, .{});
        defer parsed.deinit();
        try std.testing.expectError(
            case.expected,
            NativeUIBridge.fileItem(try NativeUIBridge.objectValue(parsed.value)),
        );
    }
}

test "native file parser preserves valid optional strings and nulls" {
    const parsed = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"id\":\"report\",\"name\":\"Report\",\"icon\":null,\"dateModified\":\"today\",\"size\":\"1 KB\"}",
        .{},
    );
    defer parsed.deinit();

    const file = try NativeUIBridge.fileItem(try NativeUIBridge.objectValue(parsed.value));
    try std.testing.expectEqualStrings("report", file.id);
    try std.testing.expectEqualStrings("Report", file.name);
    try std.testing.expect(file.icon == null);
    try std.testing.expectEqualStrings("today", file.date_modified.?);
    try std.testing.expectEqualStrings("1 KB", file.size.?);
    try std.testing.expect(file.kind == null);
}

test "context menu scalar parsers reject malformed values" {
    const parsed = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"x\":12,\"y\":3.5,\"enabled\":true,\"badNumber\":false,\"badBool\":\"yes\"}",
        .{},
    );
    defer parsed.deinit();
    const root = try NativeUIBridge.objectValue(parsed.value);

    try std.testing.expectEqual(@as(f64, 12), try NativeUIBridge.requiredNumber(root, "x"));
    try std.testing.expectEqual(@as(f64, 3.5), try NativeUIBridge.requiredNumber(root, "y"));
    try std.testing.expectEqual(true, (try NativeUIBridge.optionalBool(root, "enabled")).?);
    try std.testing.expect((try NativeUIBridge.optionalBool(root, "missing")) == null);
    try std.testing.expectError(error.MissingRequiredField, NativeUIBridge.requiredNumber(root, "missing"));
    try std.testing.expectError(error.InvalidFieldType, NativeUIBridge.requiredNumber(root, "badNumber"));
    try std.testing.expectError(error.InvalidFieldType, NativeUIBridge.optionalBool(root, "badBool"));
}

test "Quick Look parser rejects malformed items and indices" {
    const malformed_item = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"id\":\"report\",\"path\":false}",
        .{},
    );
    defer malformed_item.deinit();
    try std.testing.expectError(
        error.InvalidFieldType,
        NativeUIBridge.previewItem(try NativeUIBridge.objectValue(malformed_item.value)),
    );

    const indices = try std.json.parseFromSlice(
        std.json.Value,
        std.testing.allocator,
        "{\"valid\":2,\"negative\":-1,\"wrong\":1.5}",
        .{},
    );
    defer indices.deinit();
    const root = try NativeUIBridge.objectValue(indices.value);
    try std.testing.expectEqual(@as(usize, 2), try NativeUIBridge.optionalIndex(root, "valid"));
    try std.testing.expectEqual(@as(usize, 0), try NativeUIBridge.optionalIndex(root, "missing"));
    try std.testing.expectError(error.InvalidFieldValue, NativeUIBridge.optionalIndex(root, "negative"));
    try std.testing.expectError(error.InvalidFieldType, NativeUIBridge.optionalIndex(root, "wrong"));
}
