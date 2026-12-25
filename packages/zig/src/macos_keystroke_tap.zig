//! Passive, opt-in macOS global keystroke tap via CoreGraphics `CGEventTapCreate`.
//!
//! Designed strictly for direct-download macOS builds (never App Sandbox) to
//! power low-latency inline text expansion without polling or storing input.
//!
//! Security and privacy invariants:
//!   - Opt-in only: never installs a tap on startup; only on explicit `start()`.
//!   - Direct-download only: refuses to start when `APP_SANDBOX_CONTAINER_ID` is set.
//!   - Passive listener: uses `kCGEventTapOptionListenOnly` and always returns the
//!     original event unmodified.
//!   - Secure Event Input guard: checks Carbon `IsSecureEventInputEnabled()` before
//!     reading any keycode, modifier, or Unicode character. While Secure Input is
//!     active, emits only `{ key: "", synthetic: false, secureInput: true, timestamp }`.
//!   - Strictly in-memory, zero logging: keystrokes are never logged or persisted.

const std = @import("std");
const builtin = @import("builtin");
const bridge_error = @import("bridge_error.zig");
const key_codes = @import("key_codes.zig");

const is_macos = builtin.os.tag == .macos;

// CoreGraphics / IOKit constants verified against macOS SDK headers.
pub const kCGSessionEventTap: u32 = 1;
pub const kCGHeadInsertEventTap: u32 = 0;
pub const kCGEventTapOptionListenOnly: u32 = 0x00000001;
pub const kCGEventKeyDown: u32 = 10;
pub const kCGEventTapDisabledByTimeout: u32 = 0xFFFFFFFE;
pub const kCGEventTapDisabledByUserInput: u32 = 0xFFFFFFFF;
pub const kCGEventMaskKeyDown: u64 = @as(u64, 1) << kCGEventKeyDown;

pub const kCGKeyboardEventKeycode: u32 = 9;
pub const kCGEventSourceUnixProcessID: u32 = 41;
pub const kCGEventSourceUserData: u32 = 42;
pub const kCGEventSourceStateID: u32 = 45;

pub const kCGEventSourceStatePrivate: i64 = -1;
pub const kCGEventSourceStateCombinedSessionState: i64 = 0;
pub const kCGEventSourceStateHIDSystemState: i64 = 1;

pub const kCGEventFlagMaskShift: u64 = 0x00020000;
pub const kCGEventFlagMaskControl: u64 = 0x00040000;
pub const kCGEventFlagMaskAlternate: u64 = 0x00080000;
pub const kCGEventFlagMaskCommand: u64 = 0x00100000;

pub const Modifiers = struct {
    cmd: bool = false,
    ctrl: bool = false,
    alt: bool = false,
    shift: bool = false,
};

pub const KeystrokeEvent = struct {
    key: []const u8,
    key_code: ?u16 = null,
    modifiers: ?Modifiers = null,
    synthetic: bool = false,
    secure_input: bool = false,
    timestamp_ms: i64 = 0,
};

pub const StartResult = struct {
    ok: bool,
    active: bool,
    reason: ?[]const u8 = null,
};

pub const Status = struct {
    active: bool = false,
    available: bool = false,
    sandboxed: bool = false,
    accessibility_granted: bool = false,
    input_monitoring_granted: bool = false,
    secure_input: bool = false,
};

pub const EmitFn = *const fn (event: KeystrokeEvent) void;

// Direct extern "c" declarations (zero @cImport) so audit-cimports passes and
// cross-platform builds only link these symbols on macOS.
extern "c" fn CGEventTapCreate(
    tap: u32,
    place: u32,
    options: u32,
    events_of_interest: u64,
    callback: ?*const anyopaque,
    user_info: ?*anyopaque,
) ?*anyopaque;
extern "c" fn CGEventTapEnable(tap: ?*anyopaque, enable: bool) void;
extern "c" fn CGEventGetFlags(event: ?*anyopaque) u64;
extern "c" fn CGEventGetIntegerValueField(event: ?*anyopaque, field: u32) i64;
extern "c" fn CGEventKeyboardGetUnicodeString(
    event: ?*anyopaque,
    max_string_length: c_ulong,
    actual_string_length: ?*c_ulong,
    unicode_string: ?[*]u16,
) void;
extern "c" fn CGPreflightListenEventAccess() bool;
extern "c" fn AXIsProcessTrusted() bool;
extern "c" fn IsSecureEventInputEnabled() u8;
extern "c" fn CFMachPortCreateRunLoopSource(
    allocator: ?*anyopaque,
    port: ?*anyopaque,
    order: isize,
) ?*anyopaque;
extern "c" fn CFMachPortInvalidate(port: ?*anyopaque) void;
extern "c" fn CFRunLoopGetMain() ?*anyopaque;
extern "c" fn CFRunLoopAddSource(rl: ?*anyopaque, source: ?*anyopaque, mode: ?*anyopaque) void;
extern "c" fn CFRunLoopRemoveSource(rl: ?*anyopaque, source: ?*anyopaque, mode: ?*anyopaque) void;
extern "c" fn CFRelease(cf: ?*anyopaque) void;
extern const kCFRunLoopCommonModes: ?*anyopaque;
extern "c" fn getenv(name: [*:0]const u8) ?[*:0]const u8;
extern "c" fn getpid() i32;

const TapState = struct {
    active: bool = false,
    tap_port: ?*anyopaque = null,
    run_loop_source: ?*anyopaque = null,
    emit: ?EmitFn = null,
    own_pid: i64 = 0,
};

var state: TapState = .{};

/// Determine whether an `APP_SANDBOX_CONTAINER_ID` environment value indicates
/// an App Store / App Sandbox process.
pub fn isSandboxedEnv(env_value: ?[]const u8) bool {
    const val = env_value orelse return false;
    return val.len > 0;
}

/// True when the current process runs inside macOS App Sandbox.
pub fn isSandboxed() bool {
    if (comptime !is_macos) return false;
    const raw = getenv("APP_SANDBOX_CONTAINER_ID") orelse return false;
    return isSandboxedEnv(std.mem.span(raw));
}

/// True when macOS Carbon Secure Event Input is currently enabled (e.g. a
/// password field or terminal Secure Keyboard Entry has focus).
pub fn isSecureEventInputEnabled() bool {
    if (comptime !is_macos) return false;
    return IsSecureEventInputEnabled() != 0;
}

/// Extract normalized modifier flags from a CoreGraphics `CGEventFlags` mask.
pub fn extractModifiers(flags: u64) Modifiers {
    return .{
        .cmd = (flags & kCGEventFlagMaskCommand) != 0,
        .ctrl = (flags & kCGEventFlagMaskControl) != 0,
        .alt = (flags & kCGEventFlagMaskAlternate) != 0,
        .shift = (flags & kCGEventFlagMaskShift) != 0,
    };
}

/// Map macOS virtual keycodes for special navigation/editing keys to standard
/// DOM `KeyboardEvent.key` names expected by consumers.
pub fn mapSpecialKeyCode(key_code: u16) ?[]const u8 {
    return switch (key_code) {
        0x33 => "Backspace",
        0x24, 0x4C => "Enter",
        0x30 => "Tab",
        0x35 => "Escape",
        0x7B => "ArrowLeft",
        0x7C => "ArrowRight",
        0x7D => "ArrowDown",
        0x7E => "ArrowUp",
        else => null,
    };
}

/// Heuristic to detect synthetic/injected keystrokes (own process, userspace
/// CGEventPost / AppleScript / System Events injection, private event source,
/// or tagged userData) so consumers do not recursively expand synthetic input.
pub fn isSyntheticEvent(source_pid: i64, own_pid: i64, source_state_id: i64, user_data: i64) bool {
    if (own_pid > 0 and source_pid == own_pid) return true;
    if (source_pid > 0) return true;
    if (source_state_id == kCGEventSourceStatePrivate) return true;
    if (user_data != 0) return true;
    return false;
}

/// Decode UTF-16 code units returned by `CGEventKeyboardGetUnicodeString` into
/// UTF-8, filtering out empty strings and ASCII control bytes.
pub fn decodeUnicodeKey(utf16_units: []const u16, utf8_out: []u8) ?[]const u8 {
    if (utf16_units.len == 0) return null;
    const len = std.unicode.utf16LeToUtf8(utf8_out, utf16_units) catch return null;
    if (len == 0) return null;
    const slice = utf8_out[0..len];
    if (len == 1 and (slice[0] < 0x20 or slice[0] == 0x7F)) return null;
    return slice;
}

/// Resolve the event `key` label from keycode, UTF-16 Unicode output, and
/// modifier state. Special keys take precedence over raw control characters.
pub fn resolveKeyLabel(
    key_code: u16,
    utf16_units: []const u16,
    modifiers: Modifiers,
    utf8_out: []u8,
) ?[]const u8 {
    if (mapSpecialKeyCode(key_code)) |special| return special;
    if (decodeUnicodeKey(utf16_units, utf8_out)) |decoded| return decoded;
    if (key_code == 0x31) return " ";
    // When a commanding modifier (Cmd/Ctrl/Alt) suppresses printable Unicode
    // (for example Ctrl+C producing 0x03), fall back to the physical key name
    // so consumers can still observe the shortcut and reset transient buffers.
    if (modifiers.cmd or modifiers.ctrl or modifiers.alt) {
        if (key_codes.nameFor(key_code)) |name| {
            if (name.len == 1 and std.ascii.isAlphabetic(name[0])) {
                if (utf8_out.len >= 1) {
                    utf8_out[0] = std.ascii.toLower(name[0]);
                    return utf8_out[0..1];
                }
            }
            return name;
        }
    }
    return null;
}

fn currentTimestampMs() i64 {
    if (comptime is_macos or builtin.os.tag == .linux) {
        var ts: std.c.timespec = undefined;
        if (std.c.clock_gettime(.REALTIME, &ts) == 0) {
            return @as(i64, ts.sec) * 1000 + @divTrunc(ts.nsec, 1_000_000);
        }
    }
    return 0;
}

fn eventTapCallback(
    _: ?*anyopaque,
    event_type: u32,
    event: ?*anyopaque,
    _: ?*anyopaque,
) callconv(.c) ?*anyopaque {
    // Re-enable automatically if macOS disabled the tap due to transient timeout.
    if (event_type == kCGEventTapDisabledByTimeout or event_type == kCGEventTapDisabledByUserInput) {
        if (state.active) {
            if (state.tap_port) |port| {
                CGEventTapEnable(port, true);
            }
        }
        return event;
    }

    if (event_type != kCGEventKeyDown or event == null or !state.active) {
        return event;
    }

    const emit = state.emit orelse return event;

    // Privacy gate: check Secure Event Input BEFORE touching keycode or text.
    if (isSecureEventInputEnabled()) {
        emit(.{
            .key = "",
            .key_code = null,
            .modifiers = null,
            .synthetic = false,
            .secure_input = true,
            .timestamp_ms = currentTimestampMs(),
        });
        return event;
    }

    const raw_key_code = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    const key_code: u16 = if (raw_key_code >= 0 and raw_key_code <= 0xFFFF)
        @intCast(raw_key_code)
    else
        0;
    const flags = CGEventGetFlags(event);
    const modifiers = extractModifiers(flags);

    const source_pid = CGEventGetIntegerValueField(event, kCGEventSourceUnixProcessID);
    const source_state_id = CGEventGetIntegerValueField(event, kCGEventSourceStateID);
    const user_data = CGEventGetIntegerValueField(event, kCGEventSourceUserData);
    const synthetic = isSyntheticEvent(source_pid, state.own_pid, source_state_id, user_data);

    var utf16_buf: [8]u16 = undefined;
    var actual_len: c_ulong = 0;
    if (mapSpecialKeyCode(key_code) == null) {
        CGEventKeyboardGetUnicodeString(event, utf16_buf.len, &actual_len, &utf16_buf);
    }
    const clamped_len: usize = @min(@as(usize, @intCast(actual_len)), utf16_buf.len);

    var utf8_buf: [32]u8 = undefined;
    const key_label = resolveKeyLabel(key_code, utf16_buf[0..clamped_len], modifiers, &utf8_buf) orelse
        return event;

    emit(.{
        .key = key_label,
        .key_code = key_code,
        .modifiers = modifiers,
        .synthetic = synthetic,
        .secure_input = false,
        .timestamp_ms = currentTimestampMs(),
    });

    return event;
}

/// Start the passive macOS `CGEventTap` if permitted and not sandboxed.
pub fn start(emit_fn: EmitFn) StartResult {
    if (comptime !is_macos) {
        return .{
            .ok = false,
            .active = false,
            .reason = "Global keystroke tap is only supported on macOS direct-download builds.",
        };
    }

    if (isSandboxed()) {
        return .{
            .ok = false,
            .active = false,
            .reason = "Global keystroke tap is unavailable in App Sandbox builds.",
        };
    }

    if (state.active and state.tap_port != null) {
        state.emit = emit_fn;
        return .{ .ok = true, .active = true };
    }

    const ax = AXIsProcessTrusted();
    const listen = CGPreflightListenEventAccess();
    if (!ax and !listen) {
        return .{
            .ok = false,
            .active = false,
            .reason = "Input Monitoring or Accessibility permission is required to enable the global keystroke tap.",
        };
    }

    const port = CGEventTapCreate(
        kCGSessionEventTap,
        kCGHeadInsertEventTap,
        kCGEventTapOptionListenOnly,
        kCGEventMaskKeyDown,
        @ptrCast(&eventTapCallback),
        null,
    ) orelse {
        return .{
            .ok = false,
            .active = false,
            .reason = "macOS denied CGEventTap creation. Grant Input Monitoring and Accessibility access in System Settings.",
        };
    };

    const source = CFMachPortCreateRunLoopSource(null, port, 0) orelse {
        CFMachPortInvalidate(port);
        CFRelease(port);
        return .{
            .ok = false,
            .active = false,
            .reason = "Failed to create CFRunLoopSource for keystroke tap.",
        };
    };

    const main_rl = CFRunLoopGetMain() orelse {
        CFRelease(source);
        CFMachPortInvalidate(port);
        CFRelease(port);
        return .{
            .ok = false,
            .active = false,
            .reason = "Main CFRunLoop is unavailable.",
        };
    };

    state.own_pid = @as(i64, getpid());
    state.emit = emit_fn;
    state.tap_port = port;
    state.run_loop_source = source;
    state.active = true;

    CFRunLoopAddSource(main_rl, source, kCFRunLoopCommonModes);
    CGEventTapEnable(port, true);

    return .{ .ok = true, .active = true };
}

/// Stop the active keystroke tap and release its CoreFoundation resources.
/// Safe to call repeatedly or when already stopped.
pub fn stop() void {
    state.active = false;
    state.emit = null;

    if (comptime !is_macos) return;

    if (state.tap_port) |port| {
        CGEventTapEnable(port, false);
    }

    if (state.run_loop_source) |source| {
        if (CFRunLoopGetMain()) |main_rl| {
            CFRunLoopRemoveSource(main_rl, source, kCFRunLoopCommonModes);
        }
        CFRelease(source);
        state.run_loop_source = null;
    }

    if (state.tap_port) |port| {
        CFMachPortInvalidate(port);
        CFRelease(port);
        state.tap_port = null;
    }
}

/// Query current tap state, sandbox status, permission preflights, and Secure
/// Event Input status without installing or mutating any event tap.
pub fn status() Status {
    if (comptime !is_macos) {
        return .{};
    }

    const sandboxed = isSandboxed();
    return .{
        .active = state.active and state.tap_port != null,
        .available = !sandboxed,
        .sandboxed = sandboxed,
        .accessibility_granted = AXIsProcessTrusted(),
        .input_monitoring_granted = CGPreflightListenEventAccess(),
        .secure_input = isSecureEventInputEnabled(),
    };
}

/// Append a JSON-escaped string that is also safe when embedded directly inside
/// an inline `<script>` / `evaluateJavaScript` object literal (`<` and Unicode
/// line separators U+2028/U+2029 escaped).
fn appendScriptSafeJsonString(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    s: []const u8,
) !void {
    var i: usize = 0;
    while (i < s.len) {
        if (i + 2 < s.len and s[i] == 0xE2 and s[i + 1] == 0x80 and (s[i + 2] == 0xA8 or s[i + 2] == 0xA9)) {
            try out.appendSlice(allocator, if (s[i + 2] == 0xA8) "\\u2028" else "\\u2029");
            i += 3;
            continue;
        }
        const c = s[i];
        i += 1;
        switch (c) {
            '"' => try out.appendSlice(allocator, "\\\""),
            '\\' => try out.appendSlice(allocator, "\\\\"),
            '\n' => try out.appendSlice(allocator, "\\n"),
            '\r' => try out.appendSlice(allocator, "\\r"),
            '\t' => try out.appendSlice(allocator, "\\t"),
            0x08 => try out.appendSlice(allocator, "\\b"),
            0x0C => try out.appendSlice(allocator, "\\f"),
            '<' => try out.appendSlice(allocator, "\\u003c"),
            0x00...0x07, 0x0B, 0x0E...0x1F => {
                var hex: [6]u8 = undefined;
                const slice = try std.fmt.bufPrint(&hex, "\\u{x:0>4}", .{c});
                try out.appendSlice(allocator, slice);
            },
            else => try out.append(allocator, c),
        }
    }
}

/// Serialize `StartResult` as JSON for the `keystrokeTap.start` bridge reply.
pub fn formatStartResultJson(allocator: std.mem.Allocator, result: StartResult) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    try out.appendSlice(allocator, "{\"ok\":");
    try out.appendSlice(allocator, if (result.ok) "true" else "false");
    try out.appendSlice(allocator, ",\"active\":");
    try out.appendSlice(allocator, if (result.active) "true" else "false");
    if (result.reason) |reason| {
        try out.appendSlice(allocator, ",\"reason\":\"");
        try bridge_error.appendJsonEscaped(allocator, &out, reason);
        try out.append(allocator, '"');
    }
    try out.append(allocator, '}');
    return out.toOwnedSlice(allocator);
}

/// Serialize `Status` as JSON for the `keystrokeTap.status` bridge reply.
pub fn formatStatusJson(allocator: std.mem.Allocator, st: Status) ![]u8 {
    return std.fmt.allocPrint(
        allocator,
        "{{\"active\":{},\"available\":{},\"sandboxed\":{},\"accessibilityGranted\":{},\"inputMonitoringGranted\":{},\"secureInput\":{}}}",
        .{
            st.active,
            st.available,
            st.sandboxed,
            st.accessibility_granted,
            st.input_monitoring_granted,
            st.secure_input,
        },
    );
}

/// Serialize a `KeystrokeEvent` as JSON for the `craft:keystroke` event detail.
/// When `secure_input` is true, key text, keyCode, and modifiers are strictly
/// redacted regardless of any other field values.
pub fn formatKeystrokeEventJson(allocator: std.mem.Allocator, ev: KeystrokeEvent) ![]u8 {
    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);

    if (ev.secure_input) {
        try out.print(
            allocator,
            "{{\"key\":\"\",\"synthetic\":false,\"secureInput\":true,\"timestamp\":{d}}}",
            .{ev.timestamp_ms},
        );
        return out.toOwnedSlice(allocator);
    }

    try out.appendSlice(allocator, "{\"key\":\"");
    try appendScriptSafeJsonString(allocator, &out, ev.key);
    try out.append(allocator, '"');
    if (ev.key_code) |code| {
        try out.print(allocator, ",\"keyCode\":{d}", .{code});
    }
    if (ev.modifiers) |mods| {
        try out.print(
            allocator,
            ",\"modifiers\":{{\"cmd\":{},\"ctrl\":{},\"alt\":{},\"shift\":{}}}",
            .{ mods.cmd, mods.ctrl, mods.alt, mods.shift },
        );
    }
    try out.print(
        allocator,
        ",\"synthetic\":{},\"secureInput\":false,\"timestamp\":{d}}}",
        .{ ev.synthetic, ev.timestamp_ms },
    );
    return out.toOwnedSlice(allocator);
}

/// Wrap a serialized event JSON payload in a DOM `CustomEvent('craft:keystroke')`
/// dispatch script.
pub fn formatDispatchScript(allocator: std.mem.Allocator, detail_json: []const u8) ![]u8 {
    return std.fmt.allocPrint(
        allocator,
        "if(window.dispatchEvent)window.dispatchEvent(new CustomEvent('craft:keystroke',{{detail:{s}}}));",
        .{detail_json},
    );
}

// =============================================================================
// Unit Tests
// =============================================================================

const testing = std.testing;

test "CoreGraphics and IOKit constants match macOS SDK definitions" {
    try testing.expectEqual(@as(u32, 1), kCGSessionEventTap);
    try testing.expectEqual(@as(u32, 0), kCGHeadInsertEventTap);
    try testing.expectEqual(@as(u32, 1), kCGEventTapOptionListenOnly);
    try testing.expectEqual(@as(u32, 10), kCGEventKeyDown);
    try testing.expectEqual(@as(u64, 1024), kCGEventMaskKeyDown);
    try testing.expectEqual(@as(u32, 9), kCGKeyboardEventKeycode);
    try testing.expectEqual(@as(u32, 41), kCGEventSourceUnixProcessID);
    try testing.expectEqual(@as(u32, 42), kCGEventSourceUserData);
    try testing.expectEqual(@as(u32, 45), kCGEventSourceStateID);
}

test "special macOS virtual keycodes map to DOM key names" {
    try testing.expectEqualStrings("Backspace", mapSpecialKeyCode(0x33).?);
    try testing.expectEqualStrings("Enter", mapSpecialKeyCode(0x24).?);
    try testing.expectEqualStrings("Enter", mapSpecialKeyCode(0x4C).?);
    try testing.expectEqualStrings("Tab", mapSpecialKeyCode(0x30).?);
    try testing.expectEqualStrings("Escape", mapSpecialKeyCode(0x35).?);
    try testing.expectEqualStrings("ArrowLeft", mapSpecialKeyCode(0x7B).?);
    try testing.expectEqualStrings("ArrowRight", mapSpecialKeyCode(0x7C).?);
    try testing.expectEqualStrings("ArrowDown", mapSpecialKeyCode(0x7D).?);
    try testing.expectEqualStrings("ArrowUp", mapSpecialKeyCode(0x7E).?);
    try testing.expect(mapSpecialKeyCode(0x00) == null);
}

test "modifier flags decode Command, Control, Option, and Shift bits" {
    const mods = extractModifiers(kCGEventFlagMaskCommand | kCGEventFlagMaskShift);
    try testing.expect(mods.cmd);
    try testing.expect(!mods.ctrl);
    try testing.expect(!mods.alt);
    try testing.expect(mods.shift);

    const none = extractModifiers(0);
    try testing.expect(!none.cmd and !none.ctrl and !none.alt and !none.shift);

    const all = extractModifiers(
        kCGEventFlagMaskCommand | kCGEventFlagMaskControl | kCGEventFlagMaskAlternate | kCGEventFlagMaskShift,
    );
    try testing.expect(all.cmd and all.ctrl and all.alt and all.shift);
}

test "synthetic event detection distinguishes hardware HID input from injected events" {
    // Hardware keystroke: pid 0, HID system state, userData 0.
    try testing.expect(!isSyntheticEvent(0, 1234, kCGEventSourceStateHIDSystemState, 0));
    try testing.expect(!isSyntheticEvent(0, 1234, kCGEventSourceStateCombinedSessionState, 0));

    // Own process CGEventPost.
    try testing.expect(isSyntheticEvent(1234, 1234, kCGEventSourceStateHIDSystemState, 0));
    // External userspace injection (e.g. osascript / System Events).
    try testing.expect(isSyntheticEvent(5678, 1234, kCGEventSourceStateCombinedSessionState, 0));
    // Private event source.
    try testing.expect(isSyntheticEvent(0, 1234, kCGEventSourceStatePrivate, 0));
    // Tagged userData.
    try testing.expect(isSyntheticEvent(0, 1234, kCGEventSourceStateHIDSystemState, 0x53434F55));
}

test "sandbox detection checks APP_SANDBOX_CONTAINER_ID cleanly" {
    try testing.expect(!isSandboxedEnv(null));
    try testing.expect(!isSandboxedEnv(""));
    try testing.expect(isSandboxedEnv("com.example.sandboxed"));
}

test "resolveKeyLabel handles printable ASCII, UTF-16 surrogates, special keys, and Ctrl combos" {
    var buf: [32]u8 = undefined;

    // Printable character ';'
    const semi = [_]u16{';'};
    try testing.expectEqualStrings(";", resolveKeyLabel(0x29, &semi, .{}, &buf).?);

    // Special key overrides raw control char (0x7F on macOS Backspace)
    const del = [_]u16{0x7F};
    try testing.expectEqualStrings("Backspace", resolveKeyLabel(0x33, &del, .{}, &buf).?);

    // Space fallback when Unicode slice is empty
    try testing.expectEqualStrings(" ", resolveKeyLabel(0x31, &.{}, .{}, &buf).?);

    // Ctrl+C returns control char 0x03 from CGEventKeyboardGetUnicodeString; falls back to 'c'
    const ctrl_c = [_]u16{0x03};
    try testing.expectEqualStrings("c", resolveKeyLabel(0x08, &ctrl_c, .{ .ctrl = true }, &buf).?);

    // Non-printable dead key without modifiers is ignored
    const ctrl_only = [_]u16{0x01};
    try testing.expect(resolveKeyLabel(0xFF, &ctrl_only, .{}, &buf) == null);

    // Surrogate pair (U+1F600 grinning face: 0xD83D 0xDE00)
    const emoji = [_]u16{ 0xD83D, 0xDE00 };
    try testing.expectEqualStrings("\xF0\x9F\x98\x80", resolveKeyLabel(0x00, &emoji, .{}, &buf).?);
}

test "formatKeystrokeEventJson redacts everything when secure_input is true" {
    const json = try formatKeystrokeEventJson(testing.allocator, .{
        .key = "s",
        .key_code = 1,
        .modifiers = .{ .shift = true },
        .synthetic = true,
        .secure_input = true,
        .timestamp_ms = 1730000000000,
    });
    defer testing.allocator.free(json);

    try testing.expectEqualStrings(
        "{\"key\":\"\",\"synthetic\":false,\"secureInput\":true,\"timestamp\":1730000000000}",
        json,
    );
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
    defer parsed.deinit();
    const obj = parsed.value.object;
    try testing.expectEqualStrings("", obj.get("key").?.string);
    try testing.expectEqual(true, obj.get("secureInput").?.bool);
    try testing.expect(obj.get("keyCode") == null);
    try testing.expect(obj.get("modifiers") == null);
}

test "formatKeystrokeEventJson escapes quotes, backslashes, and script-breaking chars" {
    const json = try formatKeystrokeEventJson(testing.allocator, .{
        .key = "\"\\<",
        .key_code = 0x27,
        .modifiers = .{ .cmd = false, .ctrl = false, .alt = false, .shift = true },
        .synthetic = false,
        .secure_input = false,
        .timestamp_ms = 1730000000123,
    });
    defer testing.allocator.free(json);

    try testing.expect(std.mem.indexOf(u8, json, "<") == null);
    const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
    defer parsed.deinit();
    const obj = parsed.value.object;
    try testing.expectEqualStrings("\"\\<", obj.get("key").?.string);
    try testing.expectEqual(@as(i64, 0x27), obj.get("keyCode").?.integer);
    try testing.expectEqual(true, obj.get("modifiers").?.object.get("shift").?.bool);
    try testing.expectEqual(false, obj.get("synthetic").?.bool);
    try testing.expectEqual(false, obj.get("secureInput").?.bool);
    try testing.expectEqual(@as(i64, 1730000000123), obj.get("timestamp").?.integer);
}

test "formatStartResultJson and formatStatusJson produce valid bridge JSON" {
    const ok_json = try formatStartResultJson(testing.allocator, .{ .ok = true, .active = true });
    defer testing.allocator.free(ok_json);
    try testing.expectEqualStrings("{\"ok\":true,\"active\":true}", ok_json);

    const err_json = try formatStartResultJson(testing.allocator, .{
        .ok = false,
        .active = false,
        .reason = "Global keystroke tap is unavailable in App Sandbox builds.",
    });
    defer testing.allocator.free(err_json);
    const parsed_err = try std.json.parseFromSlice(std.json.Value, testing.allocator, err_json, .{});
    defer parsed_err.deinit();
    try testing.expectEqual(false, parsed_err.value.object.get("ok").?.bool);
    try testing.expectEqual(false, parsed_err.value.object.get("active").?.bool);
    try testing.expectEqualStrings(
        "Global keystroke tap is unavailable in App Sandbox builds.",
        parsed_err.value.object.get("reason").?.string,
    );

    const st_json = try formatStatusJson(testing.allocator, .{
        .active = false,
        .available = true,
        .sandboxed = false,
        .accessibility_granted = true,
        .input_monitoring_granted = false,
        .secure_input = false,
    });
    defer testing.allocator.free(st_json);
    try testing.expectEqualStrings(
        "{\"active\":false,\"available\":true,\"sandboxed\":false,\"accessibilityGranted\":true,\"inputMonitoringGranted\":false,\"secureInput\":false}",
        st_json,
    );
}

test "stop is idempotent when no tap is active" {
    stop();
    stop();
    const st = status();
    try testing.expect(!st.active);
}
