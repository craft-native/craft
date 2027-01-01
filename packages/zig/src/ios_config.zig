//! What the app was configured to allow, read from the file Swift reads.
//!
//! Every capability in `CraftApp.swift`'s dispatcher is gated on a
//! `config.enable*` flag, and until now Zig had none of them. That gap was
//! recorded twice as it was hit — `bridge_mobile_system.zig` for `enableShare`,
//! `bridge_mobile_location.zig` for `enableGeolocation` — and worked around
//! once, by reading an Info.plist key the generator writes from the same flag.
//! This file closes it properly: 32 actions Zig already serves are gated in the
//! spec and were being served unconditionally, and 33 of the 48 still on the
//! shim are behind a flag rather than behind any Objective-C difficulty.
//!
//! ## One file, two readers, so the parse has to match
//!
//! `craft.config.json` is written by `packages/ios/src/index.ts:366` and
//! bundled as an optional resource by `project.yml.template`. Swift decodes it
//! out of the bundle at `CraftApp.swift:172-178`. Zig now decodes the same
//! bytes — and it has to reach the *same verdict*, because the hand-off table
//! means both runtimes serve actions in one process from one file. Two
//! opinions about whether clipboard is enabled is one app that both allows and
//! refuses the same capability depending on which arm answered.
//!
//! Swift overlays the bundled object on `CraftConfig()` defaults before
//! decoding. A missing or null field therefore keeps its default; every
//! capability defaults off. A present field of the wrong type still makes the
//! decode fail and all capabilities fall back to off. Zig mirrors both rules.
//!
//! Each of these was verified against a real `swiftc` decode rather than
//! assumed, because "faithful" is a claim about another language's behaviour:
//!
//!  - a missing or null key keeps its default
//!  - `1` for a `Bool` throws                -> all false  (not coerced)
//!  - `"true"` for a `Bool` throws           -> all false
//!  - a non-string in `trustedOrigins` throws-> all false
//!  - an unknown extra key is ignored
//!
//! ## What a disabled capability answers, and why it is not what Swift answers
//!
//! `CAPABILITY_DISABLED`, through the ordinary error path.
//!
//! Swift replies that on 5 of its 65 gated cases — `share`, `secureClear`,
//! `getCurrentPosition`, `watchPosition`, `startLocationRecording`. The other
//! **60** have no `else` at all: the guard fails, the case falls out of the
//! switch, and the callback is never settled. The page's promise stays pending
//! until `craft-bridge.js`'s timeout fires, thirty seconds later, with no
//! indication that a configuration flag is why.
//!
//! Those 60 are not a contract to port. They are the same defect as the five
//! `ota*` actions the conformance test already catches, at twelve times the
//! scale, and the 5 correct sites say plainly what the intended answer was. So
//! this diverges from the spec deliberately and in one direction: an action
//! that Swift would hang, Zig refuses with a code naming the reason.
//!
//! ## Absent means off
//!
//! No bundled config file is every flag false, matching Swift's fallback. It is
//! also the safe direction for what is really a permissions surface: a
//! capability nobody configured is one nobody asked for. The cost is that a
//! host app which never generated a config serves nothing, which is why the
//! read logs once at warn rather than failing silently.

const std = @import("std");
const builtin = @import("builtin");
const objc_runtime = @import("objc_runtime.zig");
const compat_mutex = @import("compat_mutex.zig");
const io_context = @import("io_context.zig");

const objc = objc_runtime.objc;
const is_darwin = builtin.target.os.tag.isDarwin();

/// A capability flag in `craft.config.json`.
///
/// One member per `Bool` in Swift's `CraftConfig` that gates an action.
/// `darkMode` is a `Bool` too but gates nothing, so it is absent here and
/// present in `required_keys` — the decode needs it, the gate does not.
pub const Feature = enum {
    apple_music,
    ar,
    audio_recording,
    background_location,
    background_tasks,
    biometric,
    bluetooth,
    calendar,
    camera,
    card_scanner,
    clipboard,
    contacts,
    deep_links,
    file_download,
    file_picker,
    geolocation,
    haptics,
    health_kit,
    heart_rate,
    in_app_purchase,
    keep_awake,
    live_activities,
    local_database,
    local_notifications,
    ml_kit,
    motion_sensors,
    nfc,
    orientation_lock,
    passkeys,
    pdf_viewer,
    push_notifications,
    qr_scanner,
    scheduled_workouts,
    screen_capture,
    secure_storage,
    share,
    social_auth,
    speech_recognition,
    video_recording,
    wallet,
    watch_app,

    /// The exact key in `craft.config.json`.
    ///
    /// Spelled out rather than derived from the member name: `enableNFC`,
    /// `enableAR`, `enablePDFViewer` and `enableMLKit` are not the
    /// camel-casing of `nfc`, `ar`, `pdf_viewer` or `ml_kit`, and a derivation
    /// that got them wrong would look up a key that is not there — which, under
    /// the type check below, disables the entire app rather than failing
    /// visibly.
    pub fn jsonKey(self: Feature) []const u8 {
        return switch (self) {
            .apple_music => "enableAppleMusic",
            .ar => "enableAR",
            .audio_recording => "enableAudioRecording",
            .background_location => "enableBackgroundLocation",
            .background_tasks => "enableBackgroundTasks",
            .biometric => "enableBiometric",
            .bluetooth => "enableBluetooth",
            .calendar => "enableCalendar",
            .camera => "enableCamera",
            .card_scanner => "enableCardScanner",
            .clipboard => "enableClipboard",
            .contacts => "enableContacts",
            .deep_links => "enableDeepLinks",
            .file_download => "enableFileDownload",
            .file_picker => "enableFilePicker",
            .geolocation => "enableGeolocation",
            .haptics => "enableHaptics",
            .health_kit => "enableHealthKit",
            .heart_rate => "enableHeartRate",
            .in_app_purchase => "enableInAppPurchase",
            .keep_awake => "enableKeepAwake",
            .live_activities => "enableLiveActivities",
            .local_database => "enableLocalDatabase",
            .local_notifications => "enableLocalNotifications",
            .ml_kit => "enableMLKit",
            .motion_sensors => "enableMotionSensors",
            .nfc => "enableNFC",
            .orientation_lock => "enableOrientationLock",
            .passkeys => "enablePasskeys",
            .pdf_viewer => "enablePDFViewer",
            .push_notifications => "enablePushNotifications",
            .qr_scanner => "enableQRScanner",
            .scheduled_workouts => "enableScheduledWorkouts",
            .screen_capture => "enableScreenCapture",
            .secure_storage => "enableSecureStorage",
            .share => "enableShare",
            .social_auth => "enableSocialAuth",
            .speech_recognition => "enableSpeechRecognition",
            .video_recording => "enableVideoRecording",
            .wallet => "enableWallet",
            .watch_app => "enableWatchApp",
        };
    }
};

/// Which flags are on.
pub const Flags = std.EnumSet(Feature);

/// Stored config keys whose present values Swift validates after overlaying
/// the bundled object on its defaults. Missing and null values keep defaults.
const string_keys = [_][]const u8{ "appName", "bundleId", "renderer", "backgroundColor", "healthKitBackgroundFrequency" };
const extra_bool_keys = [_][]const u8{ "darkMode", "enableShakeGesture", "enableBarometer", "enablePedometer", "enableHealthKitBackground", "splashWaitsForReady" };
const array_of_string_keys = [_][]const u8{ "associatedDomains", "trustedOrigins", "healthKitBackgroundTypes", "urlSchemes" };
const optional_string_keys = [_][]const u8{ "appearance", "backgroundColorDark", "tintColor", "tintColorDark", "fontFamily", "headingFontFamily", "devServerURL", "nativeApp", "nativeScriptThread", "sessionTokenKey" };
const optional_bool_keys = [_][]const u8{ "swipeNavigation", "limitNavigationsToAppBoundDomains", "allowsLinkPreview", "keyboardAccessory", "disableZoom" };
/// Swift `Double`s with a default. Any JSON number decodes; a string or a
/// boolean throws.
const number_keys = [_][]const u8{ "splashMaxSeconds", "requestTimeoutSeconds" };
/// Swift `[String: String]?`: an object whose every value is a string. A null
/// value inside it throws; only a null at the top level is dropped.
const optional_string_map_keys = [_][]const u8{ "nativeScreens", "shareStorage" };
/// Swift route → parameter → strict `ParameterConstraint` objects.
const optional_route_constraint_map_keys = [_][]const u8{"nativeScreenConstraints"};
/// Swift `Codable` structs, whose fields are checked by `checkObject`.
const optional_object_keys = [_]Nested{ .{ .key = "backgroundRefresh", .fields = &background_refresh_fields }, .{ .key = "crashReporting", .fields = &crash_reporting_fields }, .{ .key = "nativeGate", .fields = &native_gate_fields }, .{ .key = "tabBar", .fields = &tab_bar_fields }, .{ .key = "remoteSiteChooser", .fields = &remote_site_chooser_fields }, .{ .key = "splashLockup", .fields = &splash_lockup_fields } };
/// Swift arrays of `Codable` structs. Every element is checked.
const optional_array_of_object_keys = [_]Nested{ .{ .key = "tabs", .fields = &tab_fields }, .{ .key = "appShortcuts", .fields = &app_shortcut_fields }, .{ .key = "notificationCategories", .fields = &notification_category_fields } };

/// A stored key whose value is one of `CraftConfig`'s nested types.
const Nested = struct { key: []const u8, fields: []const Field };

/// One field of a nested type, as Swift's synthesized `Decodable` reads it.
///
/// `required` is not the same as "has no default". The defaults overlay in
/// `CraftConfig.load` reaches only the top level, and synthesized decoding
/// ignores a property's initial value, so `BackgroundRefresh.enabled`, which
/// defaults to false, still throws when it is missing or null. An optional
/// field may be missing or null. Both checked against `swiftc`.
const Field = struct { name: []const u8, kind: Kind, required: bool, object_fields: []const Field = &.{} };
const Kind = enum { string, bool, number, string_array, json_scalar_map, object, object_array };

const notification_text_input_fields = [_]Field{
    .{ .name = "buttonTitle", .kind = .string, .required = true },
    .{ .name = "placeholder", .kind = .string, .required = false },
};
const notification_action_fields = [_]Field{
    .{ .name = "id", .kind = .string, .required = true },
    .{ .name = "title", .kind = .string, .required = true },
    .{ .name = "destructive", .kind = .bool, .required = false },
    .{ .name = "foreground", .kind = .bool, .required = false },
    .{ .name = "authenticationRequired", .kind = .bool, .required = false },
    .{ .name = "textInput", .kind = .object, .required = false, .object_fields = &notification_text_input_fields },
};
const notification_category_fields = [_]Field{
    .{ .name = "id", .kind = .string, .required = true },
    .{ .name = "actions", .kind = .object_array, .required = true, .object_fields = &notification_action_fields },
};

/// `CraftConfig.BackgroundRefresh`.
const background_refresh_fields = [_]Field{
    .{ .name = "enabled", .kind = .bool, .required = true },
    .{ .name = "identifier", .kind = .string, .required = false },
    .{ .name = "minimumIntervalMinutes", .kind = .number, .required = false },
};

/// `CraftConfig.CrashReporting` (CraftCrashReporter.swift). `key` has no
/// default, so a `crashReporting` object without one fails the decode.
const crash_reporting_fields = [_]Field{
    .{ .name = "key", .kind = .string, .required = true },
    .{ .name = "host", .kind = .string, .required = false },
    .{ .name = "environment", .kind = .string, .required = false },
    .{ .name = "release", .kind = .string, .required = false },
    .{ .name = "sessions", .kind = .bool, .required = false },
};

/// `CraftConfig.NativeGate`: where a signed-out launch or protected link may
/// open, resolved by the shell before building the destination screen.
const native_gate_fields = [_]Field{
    .{ .name = "publicPaths", .kind = .string_array, .required = false },
    .{ .name = "redirect", .kind = .string, .required = false },
    .{ .name = "token", .kind = .string, .required = false },
    .{ .name = "protectedLinks", .kind = .string_array, .required = false },
    .{ .name = "linkRedirect", .kind = .string, .required = false },
};

/// `CraftConfig.TabBar` and its optional selected-indicator styling.
const tab_selection_fields = [_]Field{
    .{ .name = "cornerRadius", .kind = .number, .required = false },
    .{ .name = "color", .kind = .string, .required = false },
};
const tab_bar_fields = [_]Field{
    .{ .name = "selection", .kind = .object, .required = false, .object_fields = &tab_selection_fields },
};

/// `CraftConfig.RemoteSiteChooser` (#601).
const remote_site_chooser_fields = [_]Field{
    .{ .name = "verifyPath", .kind = .string, .required = true },
    .{ .name = "expectedJson", .kind = .json_scalar_map, .required = false },
    .{ .name = "startPath", .kind = .string, .required = false },
    .{ .name = "title", .kind = .string, .required = false },
    .{ .name = "subtitle", .kind = .string, .required = false },
    .{ .name = "placeholder", .kind = .string, .required = false },
    .{ .name = "submitLabel", .kind = .string, .required = false },
    .{ .name = "switchLabel", .kind = .string, .required = false },
};

/// `CraftSplashLockup`: where a folding launch's mark and name sit in its full logo.
const splash_lockup_fields = [_]Field{
    .{ .name = "markX", .kind = .number, .required = false },
    .{ .name = "markY", .kind = .number, .required = false },
    .{ .name = "nameStart", .kind = .number, .required = false },
};

/// `CraftConfig.Tab`.
const tab_fields = [_]Field{
    .{ .name = "id", .kind = .string, .required = true },
    .{ .name = "title", .kind = .string, .required = true },
    .{ .name = "symbol", .kind = .string, .required = false },
    .{ .name = "selectedSymbol", .kind = .string, .required = false },
    .{ .name = "selectedIconTint", .kind = .string, .required = false },
    .{ .name = "selectedIconPulse", .kind = .bool, .required = false },
};

/// `CraftConfiguredShortcut`, decoded by Swift before enabling capabilities.
const app_shortcut_fields = [_]Field{
    .{ .name = "id", .kind = .string, .required = true },
    .{ .name = "title", .kind = .string, .required = true },
    .{ .name = "subtitle", .kind = .string, .required = false },
    .{ .name = "symbol", .kind = .string, .required = true },
    .{ .name = "url", .kind = .string, .required = true },
    .{ .name = "phrases", .kind = .string_array, .required = true },
};

fn isStringArray(v: std.json.Value) bool {
    if (v != .array) return false;
    for (v.array.items) |item| {
        if (item != .string) return false;
    }
    return true;
}

fn isNumber(v: std.json.Value) bool {
    return switch (v) {
        .integer, .float, .number_string => true,
        else => false,
    };
}

fn isJsonScalarMap(v: std.json.Value) bool {
    if (v != .object) return false;
    for (v.object.values()) |item| {
        if (item != .string and item != .bool and !isNumber(item)) return false;
    }
    return true;
}

fn isKind(v: std.json.Value, kind: Kind) bool {
    return switch (kind) {
        .string => v == .string,
        .bool => v == .bool,
        .number => isNumber(v),
        .string_array => isStringArray(v),
        .json_scalar_map => isJsonScalarMap(v),
        .object => v == .object,
        .object_array => v == .array,
    };
}

/// Whether `v` decodes as the nested type `fields` describes. Unknown keys are
/// ignored, as at the top level.
fn checkObject(v: std.json.Value, fields: []const Field) bool {
    if (v != .object) return false;
    for (fields) |field| {
        const present = v.object.get(field.name) orelse {
            if (field.required) return false;
            continue;
        };
        if (present == .null) {
            if (field.required) return false;
            continue;
        }
        if (!isKind(present, field.kind)) return false;
        if (field.kind == .object and !checkObject(present, field.object_fields)) return false;
        if (field.kind == .object_array) {
            for (present.array.items) |item| if (!checkObject(item, field.object_fields)) return false;
        }
    }
    return true;
}

/// Match ParameterConstraint's custom decoder, including unknown/null rejection.
fn checkRouteConstraints(value: std.json.Value) bool {
    if (value != .object) return false;
    for (value.object.values()) |parameters| {
        if (parameters != .object) return false;
        for (parameters.object.values()) |rule| {
            if (rule != .object) return false;
            var fields = rule.object.iterator();
            while (fields.next()) |field| {
                const name = field.key_ptr.*;
                const item = field.value_ptr.*;
                if (std.mem.eql(u8, name, "pattern")) {
                    if (item != .string) return false;
                } else if (std.mem.eql(u8, name, "exclude")) {
                    if (!isStringArray(item)) return false;
                } else if (std.mem.eql(u8, name, "normalize")) {
                    if (item != .string or !std.mem.eql(u8, item.string, "lowercase")) return false;
                } else return false;
            }
        }
    }
    return true;
}

/// Decode `json` the way Swift decodes it.
///
/// Missing or null keys retain the Swift defaults; invalid present values
/// return the empty set, matching `CraftConfig.load`'s decode fallback.
pub fn parse(allocator: std.mem.Allocator, json: []const u8) Flags {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, json, .{
        // Swift keeps the *first* of a duplicated key and does not throw —
        // verified, because Zig's default here is `.error`, which would have
        // made a duplicate disable the whole app where Swift shrugs and reads
        // the first value. A hand-edited config that pastes a flag twice is
        // exactly the case this covers.
        .duplicate_field_behavior = .use_first,
    }) catch {
        return Flags.empty;
    };
    defer parsed.deinit();

    const root = switch (parsed.value) {
        .object => |o| o,
        // A top-level array or scalar is not a `CraftConfig`.
        else => return Flags.empty,
    };

    inline for (string_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .string and v != .null) return Flags.empty;
        }
    }

    inline for (extra_bool_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .bool and v != .null) return Flags.empty;
        }
    }

    inline for (array_of_string_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .null) {
                if (v != .array) return Flags.empty;
                for (v.array.items) |item| {
                    if (item != .string) return Flags.empty;
                }
            }
        }
    }

    inline for (optional_string_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .string and v != .null) return Flags.empty;
        }
    }

    inline for (optional_bool_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .bool and v != .null) return Flags.empty;
        }
    }

    inline for (number_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .null and !isNumber(v)) return Flags.empty;
        }
    }

    inline for (optional_string_map_keys) |key| {
        if (root.get(key)) |v| {
            if (v != .null) {
                if (v != .object) return Flags.empty;
                for (v.object.values()) |item| {
                    if (item != .string) return Flags.empty;
                }
            }
        }
    }

    inline for (optional_route_constraint_map_keys) |key| {
        if (root.get(key)) |value| {
            if (value != .null and !checkRouteConstraints(value)) return Flags.empty;
        }
    }

    inline for (optional_object_keys) |nested| {
        if (root.get(nested.key)) |v| {
            if (v != .null and !checkObject(v, nested.fields)) return Flags.empty;
        }
    }

    inline for (optional_array_of_object_keys) |nested| {
        if (root.get(nested.key)) |v| {
            if (v != .null) {
                if (v != .array) return Flags.empty;
                for (v.array.items) |item| {
                    if (!checkObject(item, nested.fields)) return Flags.empty;
                }
            }
        }
    }

    var flags_out = Flags.empty;
    inline for (comptime std.enums.values(Feature)) |feature| {
        if (root.get(feature.jsonKey())) |v| {
            // Swift's overlay drops null, but rejects a present non-boolean.
            if (v != .null) {
                if (v != .bool) return Flags.empty;
                if (v.bool) flags_out.insert(feature);
            }
        }
    }
    return flags_out;
}

var cache_mutex: compat_mutex.Mutex = .{};
var cached: ?Flags = null;

/// The bundled configuration, read once.
///
/// Swift reads it once in `Coordinator.init` and holds it for the life of the
/// process; a file that changed underneath would give the two runtimes
/// different answers, which is exactly what this file exists to prevent.
pub fn flags() Flags {
    cache_mutex.lock();
    defer cache_mutex.unlock();
    if (cached) |f| return f;
    const f = readFromBundle();
    cached = f;
    return f;
}

/// Whether `feature` was enabled for this app.
pub fn isEnabled(feature: Feature) bool {
    return flags().contains(feature);
}

/// A config larger than this is not one we wrote.
///
/// The generator's output is about 1.5 KiB. The cap exists so a resource that
/// happens to be named `craft.config.json` and is actually a video cannot be
/// read into memory before being rejected as unparseable.
const max_config_bytes = 1 << 20;

fn readFromBundle() Flags {
    if (!is_darwin) return Flags.empty;

    const path = bundleResourcePath() orelse {
        std.log.warn(
            "ios config: no craft.config.json in the main bundle; " ++
                "every capability is disabled, matching Swift's fallback",
            .{},
        );
        return Flags.empty;
    };

    const allocator = std.heap.c_allocator;
    const bytes = readConfigFile(allocator, std.mem.span(path)) catch {
        // Bundled but unreadable. Swift's `try?` flattens this into the same
        // all-false as "no file", and so does this — but it says which one
        // happened, because they call for different fixes.
        return Flags.empty;
    } orelse return Flags.empty;
    defer allocator.free(bytes);

    const f = parse(allocator, bytes);
    if (f.count() == 0) {
        // Not necessarily an error — a config with every flag off is legal and
        // is the generator's default. Said once, at info, because the
        // alternative reading (a malformed file disabling everything) is
        // otherwise indistinguishable from it in the field.
        std.log.info(
            "ios config: craft.config.json enables no capabilities; " ++
                "if that is unexpected, check capability flags and value types",
            .{},
        );
    }
    return f;
}

/// The config file's bytes, or null if there is no file there.
///
/// Takes the path rather than finding it, so the host tests can drive the read
/// against a real file on any platform instead of only against an app bundle
/// that exists on exactly one.
fn readConfigFile(allocator: std.mem.Allocator, path: []const u8) !?[]u8 {
    const io = io_context.get();

    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch |err| switch (err) {
        error.FileNotFound => return null,
        else => {
            std.log.warn("ios config: could not open '{s}': {}", .{ path, err });
            return error.ConfigUnreadable;
        },
    };
    defer file.close(io);

    const info = file.stat(io) catch |err| {
        std.log.warn("ios config: could not stat '{s}': {}", .{ path, err });
        return error.ConfigUnreadable;
    };

    if (info.size > max_config_bytes) {
        std.log.warn(
            "ios config: craft.config.json is {d} bytes, over the {d}-byte ceiling; " ++
                "refusing to read it",
            .{ info.size, max_config_bytes },
        );
        return error.ConfigUnreadable;
    }

    const buf = try allocator.alloc(u8, @intCast(info.size));
    errdefer allocator.free(buf);

    var read: usize = 0;
    while (read < buf.len) {
        const n = file.readStreaming(io, &.{buf[read..]}) catch |err| switch (err) {
            error.EndOfStream => break,
            else => {
                std.log.warn("ios config: could not read '{s}': {}", .{ path, err });
                return error.ConfigUnreadable;
            },
        };
        if (n == 0) break;
        read += n;
    }

    // A short read is not a truncated config to parse leniently: JSON that
    // stops early is either invalid (all-false, correctly) or — worse —
    // valid-looking with the tail of the flags missing. Refusing here says why.
    if (read != buf.len) {
        std.log.warn(
            "ios config: read {d} of {d} bytes from '{s}'",
            .{ read, buf.len, path },
        );
        allocator.free(buf);
        return error.ConfigUnreadable;
    }

    return buf;
}

/// `[[NSBundle mainBundle] pathForResource:@"craft.config" ofType:@"json"]`.
fn bundleResourcePath() ?[*:0]const u8 {
    const NSBundle = objc.objc_getClass("NSBundle") orelse return null;
    const sel_main = objc.sel_registerName("mainBundle") orelse return null;
    const bundle = objc.msgSendId(NSBundle, sel_main) orelse return null;

    const NSString = objc.objc_getClass("NSString") orelse return null;
    const sel_string = objc.sel_registerName("stringWithUTF8String:") orelse return null;
    const name = objc.msgSendId1(NSString, sel_string, @as([*:0]const u8, "craft.config")) orelse
        return null;
    const ext = objc.msgSendId1(NSString, sel_string, @as([*:0]const u8, "json")) orelse
        return null;

    const sel_path = objc.sel_registerName("pathForResource:ofType:") orelse return null;
    const path = objc.msgSendId2(bundle, sel_path, name, ext) orelse return null;

    return objc.getNSStringUTF8(path);
}

/// The feature an action is gated on, or null if Zig serving it is ungated.
///
/// Null means one of two different things, and the conformance test in
/// `test/ios_config_gate_test.zig` is what keeps them from being confused:
/// either the spec gates the action on nothing, or Zig does not serve it and
/// the shim applies its own gate. A Zig-served action that the spec gates and
/// this table omits fails that test rather than shipping ungated, which is the
/// state all 32 entries below were in before this file existed.
pub fn gateFor(action: []const u8) ?Feature {
    const table = comptime [_]struct { []const u8, Feature }{
        .{ "addContact", .contacts },
        .{ "authenticate", .biometric },
        .{ "cancelAllBackgroundTasks", .background_tasks },
        .{ "cancelAllNotifications", .local_notifications },
        .{ "cancelBackgroundTask", .background_tasks },
        .{ "cancelNotification", .local_notifications },
        .{ "classifyImage", .ml_kit },
        .{ "clipboardRead", .clipboard },
        .{ "clipboardWrite", .clipboard },
        .{ "clipboardWriteImage", .clipboard },
        .{ "createCalendarEvent", .calendar },
        .{ "dbExecute", .local_database },
        .{ "dbQuery", .local_database },
        .{ "deleteCalendarEvent", .calendar },
        .{ "detectObjects", .ml_kit },
        .{ "downloadFile", .file_download },
        .{ "getCalendarEvents", .calendar },
        .{ "getContacts", .contacts },
        .{ "getCurrentPosition", .geolocation },
        .{ "getHealthData", .health_kit },
        .{ "getPendingNotifications", .local_notifications },
        .{ "scanNFC", .nfc },
        .{ "signInWithApple", .social_auth },
        .{ "scheduleNotification", .local_notifications },
        .{ "haptic", .haptics },
        .{ "lockOrientation", .orientation_lock },
        .{ "openCamera", .camera },
        .{ "openPDF", .pdf_viewer },
        .{ "pickContact", .contacts },
        .{ "pickFile", .file_picker },
        .{ "pickImage", .camera },
        .{ "requestHealthAuthorization", .health_kit },
        .{ "recognizeText", .ml_kit },
        .{ "registerDeepLinkHandler", .deep_links },
        .{ "saveFile", .file_download },
        .{ "saveHealthWorkout", .health_kit },
        .{ "scheduleBackgroundTask", .background_tasks },
        .{ "secureClear", .secure_storage },
        .{ "startAudioRecording", .audio_recording },
        .{ "startBluetoothScan", .bluetooth },
        .{ "startListening", .speech_recognition },
        .{ "secureGet", .secure_storage },
        .{ "secureRemove", .secure_storage },
        .{ "secureSet", .secure_storage },
        .{ "getSharedItem", .secure_storage },
        .{ "removeSharedItem", .secure_storage },
        .{ "setSharedItem", .secure_storage },
        .{ "setKeepAwake", .keep_awake },
        .{ "share", .share },
        .{ "startMotionUpdates", .motion_sensors },
        .{ "stopAudioRecording", .audio_recording },
        .{ "takeScreenshot", .screen_capture },
        .{ "unlockOrientation", .orientation_lock },
        .{ "watchPosition", .geolocation },
        // Only `startLocationRecording` of the six recording actions is gated
        // in the spec (`CraftApp.swift:694-699`). Pausing, resuming, stopping
        // and reading a route the app already recorded carry no guard there,
        // and adding one here would strand a track on disk with no action able
        // to reach it.
        .{ "startLocationRecording", .geolocation },
        // All five AR actions carry the same `config.enableAR` guard in the
        // spec (`CraftApp.swift:1210-1249`), unlike the recorder where only
        // the start is gated.
        .{ "startAR", .ar },
        .{ "stopAR", .ar },
        .{ "placeARObject", .ar },
        .{ "removeARObject", .ar },
        .{ "getARPlanes", .ar },
    };
    inline for (table) |entry| {
        if (std.mem.eql(u8, action, entry[0])) return entry[1];
    }
    return null;
}

const testing = std.testing;

/// A config with every required key present, so a test can remove exactly one
/// thing and see the effect of removing that one thing.
fn completeConfig(allocator: std.mem.Allocator, comptime overrides: []const u8) ![]u8 {
    @setEvalBranchQuota(200_000);
    var buf: std.ArrayListUnmanaged(u8) = .empty;
    errdefer buf.deinit(allocator);

    try buf.append(allocator, '{');
    if (overrides.len != 0) {
        try buf.appendSlice(allocator, overrides);
        try buf.append(allocator, ',');
    }

    // Every required key, except one the caller already spelled. Emitting it
    // twice and relying on which duplicate wins would make each test depend on
    // `duplicate_field_behavior`, so a change to that option would quietly
    // rewrite what these tests assert instead of failing one of them.
    inline for (comptime string_keys ++ extra_bool_keys ++ array_of_string_keys) |key| {
        if (comptime !mentions(overrides, key)) {
            try buf.appendSlice(allocator, "\"" ++ key ++ "\":" ++ comptime placeholderFor(key) ++ ",");
        }
    }
    inline for (comptime std.enums.values(Feature)) |feature| {
        if (comptime !mentions(overrides, feature.jsonKey())) {
            try buf.appendSlice(allocator, "\"");
            try buf.appendSlice(allocator, feature.jsonKey());
            try buf.appendSlice(allocator, "\":true,");
        }
    }
    if (buf.items[buf.items.len - 1] == ',') _ = buf.pop();
    try buf.append(allocator, '}');
    return buf.toOwnedSlice(allocator);
}

/// Whether `overrides` already spells `"key":`.
fn mentions(comptime overrides: []const u8, comptime key: []const u8) bool {
    return std.mem.indexOf(u8, overrides, "\"" ++ key ++ "\":") != null;
}

fn placeholderFor(comptime key: []const u8) []const u8 {
    inline for (array_of_string_keys) |array_key| {
        if (std.mem.eql(u8, key, array_key)) return "[]";
    }
    inline for (extra_bool_keys) |boolean_key| {
        if (std.mem.eql(u8, key, boolean_key)) return "true";
    }
    return "\"T\"";
}

test "a complete config enables exactly the flags it sets" {
    const json = try completeConfig(testing.allocator, "\"enableShare\":false,\"enableNFC\":false");
    defer testing.allocator.free(json);

    const f = parse(testing.allocator, json);

    // The two overrides land last, and `std.json` keeps the last value for a
    // duplicated key, so these are the false ones.
    try testing.expect(!f.contains(.share));
    try testing.expect(!f.contains(.nfc));
    try testing.expect(f.contains(.clipboard));
    try testing.expect(f.contains(.ml_kit));
    try testing.expectEqual(std.enums.values(Feature).len - 2, f.count());
}

test "missing capability keys keep their disabled defaults" {
    const complete = try completeConfig(testing.allocator, "");
    defer testing.allocator.free(complete);
    try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, complete).count());

    // Swift overlays this partial file on CraftConfig() before decoding.
    const needle = ",\"enableHaptics\":true";
    const at = std.mem.indexOf(u8, complete, needle).?;
    const without = try std.mem.concat(testing.allocator, u8, &.{
        complete[0..at], complete[at + needle.len ..],
    });
    defer testing.allocator.free(without);

    const flags_out = parse(testing.allocator, without);
    try testing.expectEqual(std.enums.values(Feature).len - 1, flags_out.count());
    try testing.expect(!flags_out.contains(.haptics));
}

test "missing non-capability keys keep Swift defaults" {
    inline for (.{ "\"darkMode\":true,", "\"appName\":\"T\",", "\"renderer\":\"T\",", "\"trustedOrigins\":[]," }) |needle| {
        const complete = try completeConfig(testing.allocator, "");
        defer testing.allocator.free(complete);
        const at = std.mem.indexOf(u8, complete, needle).?;
        const without = try std.mem.concat(testing.allocator, u8, &.{
            complete[0..at], complete[at + needle.len ..],
        });
        defer testing.allocator.free(without);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, without).count());
    }
}

test "a partial config enables only explicitly true capabilities" {
    const flags_out = parse(testing.allocator, "{\"renderer\":\"native\",\"enableClipboard\":true,\"enableHaptics\":null}");
    try testing.expectEqual(@as(usize, 1), flags_out.count());
    try testing.expect(flags_out.contains(.clipboard));
    try testing.expect(!flags_out.contains(.haptics));
}

test "shake gesture configuration follows Swift boolean decoding" {
    inline for (.{ "true", "false", "null" }) |value| {
        const flags_out = parse(testing.allocator, "{\"enableClipboard\":true,\"enableShakeGesture\":" ++ value ++ "}");
        try testing.expect(flags_out.contains(.clipboard));
        try testing.expectEqual(@as(usize, 1), flags_out.count());
    }
    inline for (.{ "1", "\"true\"", "[]", "{}" }) |value| {
        const flags_out = parse(testing.allocator, "{\"enableClipboard\":true,\"enableShakeGesture\":" ++ value ++ "}");
        try testing.expectEqual(@as(usize, 0), flags_out.count());
    }
}

test "a wrongly typed flag is a throw, not a coercion" {
    // Each of these was run through `swiftc` before being pinned. `1` is the
    // one worth stating: JSON has no bool/number distinction in many writers,
    // Foundation bridges both to `NSNumber`, and coercing would be the
    // reasonable-looking choice — but Swift throws, so an app whose config was
    // hand-edited to `"enableCamera": 1` has *no* capabilities, not camera.
    inline for (.{ "1", "0", "\"true\"", "[]" }) |bad| {
        const json = try completeConfig(testing.allocator, "\"enableCamera\":" ++ bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
    const with_null = try completeConfig(testing.allocator, "\"enableCamera\":null");
    defer testing.allocator.free(with_null);
    try testing.expectEqual(std.enums.values(Feature).len - 1, parse(testing.allocator, with_null).count());
}

test "an unknown key is ignored, and devServerURL may be absent or null" {
    const with_extra = try completeConfig(testing.allocator, "\"somethingNewer\":42");
    defer testing.allocator.free(with_extra);
    try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, with_extra).count());

    // Optional values and explicit null are overlaid on the defaults.
    const with_null = try completeConfig(testing.allocator, "\"devServerURL\":null");
    defer testing.allocator.free(with_null);
    try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, with_null).count());

    const with_bad = try completeConfig(testing.allocator, "\"devServerURL\":7");
    defer testing.allocator.free(with_bad);
    try testing.expectEqual(@as(usize, 0), parse(testing.allocator, with_bad).count());
}

test "sessionTokenKey is an optional string, as Swift's String? decodes it" {
    inline for (.{ "\"sessionTokenKey\":\"hq.token\"", "\"sessionTokenKey\":null" }) |good| {
        const config = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(config);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, config).count());
    }
    const bad = try completeConfig(testing.allocator, "\"sessionTokenKey\":7");
    defer testing.allocator.free(bad);
    try testing.expectEqual(@as(usize, 0), parse(testing.allocator, bad).count());
}

test "string arrays are checked element by element" {
    // `[String]` throws on the first non-string element, so an array that is
    // mostly strings still disables the app.
    const bad = try completeConfig(testing.allocator, "\"trustedOrigins\":[\"https://a\",3]");
    defer testing.allocator.free(bad);
    try testing.expectEqual(@as(usize, 0), parse(testing.allocator, bad).count());

    const good = try completeConfig(testing.allocator, "\"trustedOrigins\":[\"https://a\"]");
    defer testing.allocator.free(good);
    try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, good).count());

    const bad_domains = try completeConfig(testing.allocator, "\"associatedDomains\":[\"webcredentials:a\",3]");
    defer testing.allocator.free(bad_domains);
    try testing.expectEqual(@as(usize, 0), parse(testing.allocator, bad_domains).count());

    const good_domains = try completeConfig(testing.allocator, "\"associatedDomains\":[\"webcredentials:a\"]");
    defer testing.allocator.free(good_domains);
    try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, good_domains).count());
}

test "optional fields are type-checked when present" {
    inline for (.{ "\"nativeScriptThread\":\"main\"", "\"nativeScriptThread\":\"background\"", "\"nativeScriptThread\":null" }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    inline for (.{ "\"appearance\":7", "\"backgroundColorDark\":false", "\"tintColor\":7", "\"tintColorDark\":7", "\"swipeNavigation\":\"true\"", "\"renderer\":true", "\"disableZoom\":1", "\"allowsLinkPreview\":\"yes\"", "\"nativeScriptThread\":7" }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "the native script thread matches Swift optional string decoding" {
    inline for (.{ "\"nativeScriptThread\":\"main\"", "\"nativeScriptThread\":\"background\"", "\"nativeScriptThread\":null" }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    inline for (.{ "\"nativeScriptThread\":true", "\"nativeScriptThread\":1", "\"nativeScriptThread\":[]" }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "number fields take any JSON number and nothing else" {
    // `Double` decodes an integer as readily as a fraction; a quoted number
    // or a boolean throws. Checked against `swiftc`.
    inline for (.{ "\"splashMaxSeconds\":5", "\"splashMaxSeconds\":2.5", "\"requestTimeoutSeconds\":-1", "\"requestTimeoutSeconds\":null" }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    inline for (.{ "\"splashMaxSeconds\":\"5\"", "\"splashMaxSeconds\":true", "\"requestTimeoutSeconds\":[]" }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "the hybrid maps are objects of strings, value by value" {
    inline for (.{ "\"nativeScreens\":{\"/m\":\"today\"}", "\"nativeScreens\":{}", "\"shareStorage\":{\"auth_token\":\"auth.token\"}", "\"shareStorage\":null" }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    // A null value inside the map throws: only a top-level null is dropped.
    inline for (.{ "\"nativeScreens\":{\"/m\":1}", "\"nativeScreens\":{\"/m\":null}", "\"nativeScreens\":[]", "\"shareStorage\":[\"a\"]" }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "nested types decode field by field, defaults or not" {
    inline for (.{
        "\"backgroundRefresh\":{\"enabled\":true}",
        "\"backgroundRefresh\":{\"enabled\":false,\"identifier\":null,\"minimumIntervalMinutes\":30,\"newer\":1}",
        "\"tabs\":[]",
        "\"tabs\":[{\"id\":\"a\",\"title\":\"A\"},{\"id\":\"b\",\"title\":\"B\",\"symbol\":null}]",
        "\"tabs\":[{\"id\":\"health\",\"title\":\"Health\",\"selectedSymbol\":\"heart.fill\",\"selectedIconTint\":\"#ef4444\",\"selectedIconPulse\":false}]",
        "\"tabs\":[{\"id\":\"health\",\"title\":\"Health\",\"selectedSymbol\":null,\"selectedIconTint\":null,\"selectedIconPulse\":null}]",
        "\"crashReporting\":{\"key\":\"bughq_k\"}",
        "\"crashReporting\":{\"key\":\"bughq_k\",\"host\":\"https://bughq.org\",\"environment\":null,\"sessions\":false}",
        "\"tabBar\":{}",
        "\"tabBar\":{\"selection\":{\"cornerRadius\":8,\"color\":\"#123456\"}}",
        "\"tabBar\":{\"selection\":null}",
    }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    // `enabled` defaults to false and is still required: the overlay of
    // defaults stops at the top level.
    inline for (.{
        "\"backgroundRefresh\":{}",
        "\"backgroundRefresh\":{\"enabled\":null}",
        "\"backgroundRefresh\":{\"enabled\":true,\"identifier\":3}",
        "\"backgroundRefresh\":{\"enabled\":true,\"minimumIntervalMinutes\":\"3\"}",
        "\"backgroundRefresh\":true",
        "\"crashReporting\":{}",
        "\"crashReporting\":{\"key\":\"bughq_k\",\"sessions\":\"yes\"}",
        "\"tabs\":[{\"id\":\"a\"}]",
        "\"tabs\":[{\"id\":\"a\",\"title\":\"A\",\"symbol\":1}]",
        "\"tabs\":[{\"id\":\"a\",\"title\":\"A\",\"selectedSymbol\":true}]",
        "\"tabs\":[{\"id\":\"a\",\"title\":\"A\",\"selectedIconTint\":1}]",
        "\"tabs\":[{\"id\":\"a\",\"title\":\"A\",\"selectedIconPulse\":\"false\"}]",
        "\"tabs\":[null]",
        "\"tabs\":{}",
        "\"tabBar\":[]",
        "\"tabBar\":{\"selection\":{\"cornerRadius\":\"8\"}}",
        "\"tabBar\":{\"selection\":{\"color\":42}}",
    }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "app shortcuts follow Swift Codable field and phrase types" {
    inline for (.{
        "\"appShortcuts\":[]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":[\"Open training in HQ\"]}]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":[\"Open training in HQ\"],\"subtitle\":null,\"unknown\":\"ignored\"}]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":[],\"subtitle\":\"Training\"}]",
    }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    inline for (.{
        "\"appShortcuts\":{}",
        "\"appShortcuts\":[null]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"phrases\":[\"Open training in HQ\"]}]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":null}]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":[\"Open\",3]}]",
        "\"appShortcuts\":[{\"id\":\"open-training\",\"title\":\"Open training\",\"symbol\":\"figure.run\",\"url\":\"/m/training\",\"phrases\":[\"Open training in HQ\"],\"subtitle\":42}]",
    }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "malformed or non-object JSON is all-false rather than a crash" {
    inline for (.{ "", "{", "[]", "null", "\"a string\"", "{\"appName\":}" }) |bad| {
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, bad).count());
    }
}

test "every capability key is spelled the way Swift spells it" {
    // A typo leaves a capability on its disabled default. The four irregular ones are the risk:
    // camel-casing the enum member would produce `enableNfc`, `enableAr`,
    // `enablePdfViewer` and `enableMlKit`, none of which are in the file.
    try testing.expectEqualStrings("enableNFC", Feature.nfc.jsonKey());
    try testing.expectEqualStrings("enableAR", Feature.ar.jsonKey());
    try testing.expectEqualStrings("enablePasskeys", Feature.passkeys.jsonKey());
    try testing.expectEqualStrings("enablePDFViewer", Feature.pdf_viewer.jsonKey());
    try testing.expectEqualStrings("enableMLKit", Feature.ml_kit.jsonKey());
    try testing.expectEqualStrings("enableWallet", Feature.wallet.jsonKey());

    @setEvalBranchQuota(10_000);
    inline for (comptime std.enums.values(Feature)) |feature| {
        const key = feature.jsonKey();
        try testing.expect(std.mem.startsWith(u8, key, "enable"));
        // Distinctness: two members sharing a key would silently make one of
        // them read the other's flag.
        inline for (comptime std.enums.values(Feature)) |other| {
            if (feature != other) try testing.expect(!std.mem.eql(u8, key, other.jsonKey()));
        }
    }
}

test "gateFor answers for a served action and stays quiet for the rest" {
    try testing.expectEqual(Feature.clipboard, gateFor("clipboardRead").?);
    try testing.expectEqual(Feature.camera, gateFor("pickImage").?);
    try testing.expectEqual(Feature.secure_storage, gateFor("secureSet").?);

    // `openURL` is served and ungated in the spec, so this must not answer for
    // it. `startAR` used to be here for the opposite reason — gated but still on
    // the shim — and now that Zig serves it, the gate has to come from here.
    try testing.expect(gateFor("openURL") == null);
    try testing.expectEqual(Feature.ar, gateFor("startAR").?);
    try testing.expectEqual(Feature.ar, gateFor("getARPlanes").?);
    try testing.expect(gateFor("") == null);
}

test "a duplicated key keeps the first value, as Swift does" {
    // Zig's default for a repeated field is `error.DuplicateField`, which would
    // have disabled every capability over a config that pastes one flag twice.
    // Swift reads the first and carries on — verified with swiftc — so the
    // parse opts into `.use_first`. Without that option this test fails, which
    // is the point of having it.
    const json = try completeConfig(testing.allocator, "\"enableShare\":false");
    defer testing.allocator.free(json);

    const at = std.mem.indexOf(u8, json, "\"enableShare\":false").?;
    const with_dup = try std.mem.concat(testing.allocator, u8, &.{
        json[0 .. at + "\"enableShare\":false".len],
        ",\"enableShare\":true",
        json[at + "\"enableShare\":false".len ..],
    });
    defer testing.allocator.free(with_dup);

    const f = parse(testing.allocator, with_dup);
    try testing.expect(!f.contains(.share)); // first wins, not last
    try testing.expectEqual(std.enums.values(Feature).len - 1, f.count());
}

test "the config file read distinguishes absent from unreadable" {
    // Swift's `try?` flattens both into the same all-false. This does too, at
    // the gate — but the read itself keeps them apart, because "no config was
    // generated" and "the config is there and I could not open it" call for
    // different fixes and only one of them is normal.
    const io = io_context.get();
    const missing = try readConfigFile(testing.allocator, "craft-config-does-not-exist.json");
    try testing.expect(missing == null);

    const name = "craft-config-read-probe.json";
    const file = try std.Io.Dir.cwd().createFile(io, name, .{});
    defer std.Io.Dir.cwd().deleteFile(io, name) catch {};
    {
        defer file.close(io);
        try file.writeStreamingAll(io, "{\"appName\":\"T\"}");
    }

    const bytes = (try readConfigFile(testing.allocator, name)).?;
    defer testing.allocator.free(bytes);
    try testing.expectEqualStrings("{\"appName\":\"T\"}", bytes);

    // And a real file that is not a config is all-false rather than a crash.
    try testing.expectEqual(@as(usize, 0), parse(testing.allocator, bytes).count());
}

// Native-only sensor settings still participate in the shared Codable validation.
test "native sensor settings retain unrelated flags only when their types decode" {
    const valid = parse(testing.allocator,
        \\{"enableShare":true,"enableBarometer":true,"enablePedometer":false,"enableHealthKitBackground":true,"healthKitBackgroundTypes":["steps"],"healthKitBackgroundFrequency":"hourly"}
    );
    try testing.expect(valid.contains(.share));
    inline for (.{ "enableBarometer", "enablePedometer", "enableHealthKitBackground" }) |key| {
        const parsed_flags = parse(testing.allocator, "{\"enableShare\":true,\"" ++ key ++ "\":\"true\"}");
        try testing.expect(parsed_flags.eql(Flags.empty));
    }
    try testing.expect(parse(testing.allocator, "{\"enableShare\":true,\"healthKitBackgroundTypes\":[1]}").eql(Flags.empty));
    try testing.expect(parse(testing.allocator, "{\"enableShare\":true,\"healthKitBackgroundFrequency\":1}").eql(Flags.empty));
}

test "native route constraints mirror Swift's strict dictionary decoder" {
    inline for (.{
        "\"nativeScreenConstraints\":null",
        "\"nativeScreenConstraints\":{}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"pattern\":\"[a-z]+\",\"exclude\":[\"terms\"],\"normalize\":\"lowercase\"}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{}}}",
    }) |good| {
        const json = try completeConfig(testing.allocator, good);
        defer testing.allocator.free(json);
        try testing.expectEqual(std.enums.values(Feature).len, parse(testing.allocator, json).count());
    }
    inline for (.{
        "\"nativeScreenConstraints\":[]",
        "\"nativeScreenConstraints\":{\"/:username\":null}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":null}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"pattern\":null}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"pattern\":1}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"exclude\":[null]}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"normalize\":\"uppercase\"}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"normalize\":true}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"normalize\":null}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"ignoreCase\":true}}}",
        "\"nativeScreenConstraints\":{\"/:username\":{\"username\":{\"unknown\":true}}}",
    }) |bad| {
        const json = try completeConfig(testing.allocator, bad);
        defer testing.allocator.free(json);
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, json).count());
    }
}

test "notification category decoder checks nested action and reply fields" {
    inline for (.{
        "{\"id\":\"message\",\"actions\":[{\"id\":\"reply\",\"title\":\"Reply\",\"textInput\":{\"buttonTitle\":\"Send\"}}]}",
        "{\"id\":\"message\",\"actions\":[{\"id\":\"open\",\"title\":\"Open\",\"foreground\":true}]}",
    }) |json| {
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
        defer parsed.deinit();
        try testing.expect(checkObject(parsed.value, &notification_category_fields));
    }
    inline for (.{
        "{\"id\":\"message\"}",
        "{\"id\":\"message\",\"actions\":[null]}",
        "{\"id\":\"message\",\"actions\":[{\"id\":\"reply\",\"title\":\"Reply\",\"foreground\":1}]}",
        "{\"id\":\"message\",\"actions\":[{\"id\":\"reply\",\"title\":\"Reply\",\"textInput\":{}}]}",
    }) |json| {
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
        defer parsed.deinit();
        try testing.expect(!checkObject(parsed.value, &notification_category_fields));
    }
}

test "enableCardScanner and remoteSiteChooser mirror Swift decoding rules" {
    const enabled = parse(testing.allocator, "{\"enableCardScanner\":true,\"remoteSiteChooser\":{\"verifyPath\":\"/api/health\",\"expectedJson\":{\"product\":\"postline\",\"protocol\":1,\"ready\":true},\"startPath\":\"/app\"}}");
    try testing.expect(enabled.contains(.card_scanner));

    inline for (.{
        "{\"enableCardScanner\":1}",
        "{\"remoteSiteChooser\":{}}",
        "{\"remoteSiteChooser\":{\"verifyPath\":\"/api/health\",\"expectedJson\":{\"bad\":null}}}",
        "{\"remoteSiteChooser\":{\"verifyPath\":\"/api/health\",\"expectedJson\":{\"bad\":[]}}}",
        "{\"remoteSiteChooser\":{\"verifyPath\":\"/api/health\",\"expectedJson\":{\"bad\":{}}}}",
    }) |invalid| {
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, invalid).count());
    }
}

test "splashLockup and splashWaitsForReady mirror Swift decoding rules" {
    inline for (.{
        "{\"enableShare\":true,\"splashWaitsForReady\":true,\"splashLockup\":{\"markX\":12,\"markY\":8.5,\"nameStart\":48}}",
        "{\"enableShare\":true,\"splashWaitsForReady\":false,\"splashLockup\":{}}",
        "{\"enableShare\":true,\"splashWaitsForReady\":null,\"splashLockup\":null}",
        "{\"enableShare\":true,\"splashLockup\":{\"markX\":null,\"markY\":0,\"nameStart\":null}}",
    }) |valid| {
        try testing.expect(parse(testing.allocator, valid).contains(.share));
    }

    inline for (.{
        "{\"enableShare\":true,\"splashWaitsForReady\":\"true\"}",
        "{\"enableShare\":true,\"splashWaitsForReady\":1}",
        "{\"enableShare\":true,\"splashLockup\":[]}",
        "{\"enableShare\":true,\"splashLockup\":\"logo.png\"}",
        "{\"enableShare\":true,\"splashLockup\":{\"markX\":\"12\"}}",
        "{\"enableShare\":true,\"splashLockup\":{\"markY\":true}}",
        "{\"enableShare\":true,\"splashLockup\":{\"nameStart\":{}}}",
    }) |invalid| {
        try testing.expectEqual(@as(usize, 0), parse(testing.allocator, invalid).count());
    }
}
