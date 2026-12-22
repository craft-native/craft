//! What Android owes the page, and who currently owes it.
//!
//! The counterpart to `ios_conformance_test.zig`, and it starts where that one
//! started: `CraftBridge.kt` is the specification, its `@JavascriptInterface`
//! methods are the list of actions a craft Android app answers today, and Zig
//! has to end up answering all of them. This is what stops one being dropped
//! on the way across.
//!
//! iOS reached this file's job with 105 actions unmigrated and is at 13.
//! Android is at 71 of 99. The ratchet exists now rather than later for the
//! reason the iOS one earned: the second migration is where a name quietly
//! stops matching, and by then nothing remembers what the first one agreed to.
//!
//! ## Two seams, not one
//!
//! iOS has a single contract to check — an action string that must appear on
//! both sides. Android has two, because the call arrives through JNI:
//!
//!   1. **the action**, `@JavascriptInterface fun getDeviceInfo()` against the
//!      `A` block of whichever Zig module serves it;
//!   2. **the binding**, the `name` *and the JNI descriptor* in
//!      `android_dispatch.natives` against the `external fun` that
//!      `CraftNative.kt` declares.
//!
//! The second has no compiler behind it at all. `RegisterNatives` matches by
//! string at load, so renaming one side and not the other fails at
//! `System.loadLibrary` — in the app, on a device, with a message that names
//! the method and nothing about where the other half went. A descriptor that
//! disagrees is quieter still: the batch is refused, every action falls back
//! to Kotlin, and only the runtime E2E leg notices, as a missing
//! `registered N natives` line after a full emulator run (#230).

const std = @import("std");
const testing = std.testing;

/// Embedded rather than read from disk, so the test is hermetic and reads
/// exactly the bytes the build saw.
const android_spec = @embedFile("CraftBridge.kt");
const native_holder = @embedFile("CraftNative.kt");
const dispatch_source = @embedFile("src/android_dispatch.zig");
const events_source = @embedFile("src/android_events.zig");

/// Every Zig module serving part of the Android bridge. A module migrating
/// actions adds itself here — and the ratchet is what forces that, because
/// migrated actions the scan cannot see read as "still owed".
const zig_sources = [_][]const u8{
    @embedFile("src/bridge_android_device.zig"),
    @embedFile("src/bridge_android_system.zig"),
    @embedFile("src/bridge_android_clipboard.zig"),
    @embedFile("src/bridge_android_intents.zig"),
    @embedFile("src/bridge_android_imagepicker.zig"),
    @embedFile("src/bridge_android_biometric.zig"),
    @embedFile("src/bridge_android_review.zig"),
    @embedFile("src/bridge_android_speech.zig"),
    @embedFile("src/bridge_android_audio.zig"),
    @embedFile("src/bridge_android_deeplink.zig"),
    @embedFile("src/bridge_android_screenshot.zig"),
    @embedFile("src/bridge_android_billing.zig"),
    @embedFile("src/bridge_android_ml.zig"),
    @embedFile("src/bridge_android_pdf.zig"),
    @embedFile("src/bridge_android_network.zig"),
    @embedFile("src/bridge_android_securestore.zig"),
    @embedFile("src/bridge_android_haptics.zig"),
    @embedFile("src/bridge_android_notifications.zig"),
    @embedFile("src/bridge_android_calendar.zig"),
    @embedFile("src/bridge_android_db.zig"),
    @embedFile("src/bridge_android_shareditem.zig"),
    @embedFile("src/bridge_android_contacts.zig"),
    @embedFile("src/bridge_android_widgets.zig"),
    @embedFile("src/bridge_android_shortcuts.zig"),
    @embedFile("src/bridge_android_screen.zig"),
    @embedFile("src/bridge_android_files.zig"),
    @embedFile("src/bridge_android_locationstore.zig"),
    @embedFile("src/bridge_android_appstate.zig"),
    @embedFile("src/bridge_android_bluetooth.zig"),
    @embedFile("src/bridge_android_motion.zig"),
    @embedFile("src/bridge_android_position.zig"),
};

/// How many spec actions Zig does not serve yet.
///
/// A ratchet: the number may only go down, and lowering it is what a migration
/// costs. If it ever needs raising, something has left Zig without leaving the
/// Kotlin, and that is the conversation this constant exists to force.
///
/// History: 103 at the seam; 102 with getDeviceInfo; 100 with getMemoryUsage
/// and log — the first two that need no Activity at all; 98 with the
/// clipboard pair, the first that do; 96 with openURL and share; 95 with
/// getNetworkStatus, which iOS declares unavailable and Android can answer;
/// 91 with the secure-storage quartet, the first to take a Kotlin-held object
/// rather than the Activity; 89 with haptic and vibrate; 87 with the
/// notification cancels; 86 with deleteCalendarEvent, the first to answer
/// through the reply channel rather than by returning; 85 with
/// getCalendarEvents, the first to send the page a payload it built rather
/// than a constant; 84 with createCalendarEvent, the first to read one; 82
/// with the database pair, the first to borrow a connection the Kotlin owns;
/// 79 with the shared-item trio; 77 with the contacts pair; 75 with the
/// widget pair, the first to take a constant across from the Kotlin because
/// deriving it here would be silently wrong under an applicationIdSuffix; 73
/// with the shortcut pair, whose two halves disagree about what to do below
/// API 25 and are ported disagreeing; 72 with the immediate half of
/// scheduleNotification, whose delayed half needs a Runnable; 70 with the
/// orientation pair, the first to run on the main looper — through a Runnable
/// the Kotlin holder owns and a token that says what to do; 69 with
/// setKeepAwake, whose Kotlin field turns out to be written and never read;
/// 67 with downloadFile and saveFile, neither of which needed the main thread
/// at all; 65 with the recording store's two reads, whose writers stay with
/// the service that owns them; 61 with the four controls, once Kotlin agreed
/// to name its own service class; 59 with the network monitoring pair, the
/// first listener shim — the callback object is the holder's, the work is
/// Zig's; 56 with the app-state trio, the first migration where the state
/// itself moved rather than being worked around; 54 with the Bluetooth scan
/// pair; 52 with the motion pair, once org.json agreed to print the floats;
/// 51 with getCurrentPosition, which needed the same and two Java interfaces;
/// 49 with the camera and gallery launch pair, whose existing result handler
/// remains the one place that decodes Activity results; 48 with authenticate,
/// whose abstract callback and main-thread presentation stay in the holder;
/// 46 with the file and video launch pair, whose results the template already
/// drops after the external Activity returns; 45 with the single-contact
/// picker, whose existing result decoder is likewise never reached; 44 with
/// requestReview, whose Play Core Task listeners remain Java objects while
/// Zig owns both promise outcomes; 42 with the speech-recognition pair, whose
/// Java listener and main-thread recognizer remain in the fixed holder while
/// Zig owns errors, results, lifecycle events and haptic acknowledgements; 40
/// with the audio-recording pair, whose long-lived Java objects stay in the
/// holder while permission policy, errors and the encoded result move to Zig;
/// 39 with getInitialURL and its setter/dispatch state moving as one unit; 38
/// with takeScreenshot, whose main-thread capture returns PNG bytes for Zig to
/// encode and settle; 36 with the billing pair and its shared client moving
/// together, including restore's pending-without-a-client quirk; 33 with the
/// three ML Kit actions, whose Java models/listeners keep producing the exact
/// Android JSON while Zig owns the action and promise settlement; 32 with
/// openPDF, whose external-viewer mechanics stay in the holder while Zig owns
/// its success object and rejection; 30 after removing the two unreachable
/// dynamic voice-action methods tracked in #169; 28 after removing the two
/// app-badge no-ops tracked in #148; 31 when #190 added the three runtime
/// permission methods whose Activity callback state belongs to CraftBridge;
/// 33 when speak and stopSpeaking arrived in the Kotlin first, as iOS's did;
/// 36 when getBrightness, setBrightness and resetBrightness did, for a page
/// that dims the screen while it shows little (a workout's big timer);
/// 41 when the five crashReporter* methods arrived in the Kotlin first, as
/// iOS's did: they queue the page's error events in CraftCrashReporter.kt's
/// on-disk outbox, which the uncaught-exception handler also writes to;
/// 42 when heartRate did, as iOS's did (CraftHeartRate.swift): one GATT
/// session, its reconnects and a recording kept on disk, owned by
/// CraftHeartRate.kt and the foreground service that keeps it reading;
/// 43 with biometricCredential, whose AndroidKeyStore and BiometricPrompt
/// state is shared by the Kotlin page bridge and native screens;
/// 45 with listExtensions and invokeExtension (#680), which dispatch into
/// app-registered Kotlin CraftBridgeExtension modules owned by CraftBridge.
const max_not_yet_migrated: usize = 45;

/// Every `@JavascriptInterface fun <name>(` in the Kotlin bridge.
///
/// Anchored on the annotation, not on `fun`, because `CraftBridge.kt` has
/// plenty of private helpers that are not page-callable — `sendEvent`,
/// `taskReply`, the permission plumbing. Only an annotated method is part of
/// the contract, which is the same reason the iOS scan is bounded to the
/// dispatcher rather than the whole file.
fn collectSpecActions(allocator: std.mem.Allocator) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(allocator);
    errdefer set.deinit();

    const marker = "@JavascriptInterface";
    var search: usize = 0;
    while (std.mem.indexOfPos(u8, android_spec, search, marker)) |at| {
        search = at + marker.len;

        const fun_at = std.mem.indexOfPos(u8, android_spec, search, "fun ") orelse break;
        // Only the declaration that immediately follows: an annotation whose
        // next `fun` is fifty lines away means the scan has lost its place.
        if (fun_at - search > 200) continue;

        const name_start = fun_at + "fun ".len;
        var name_end = name_start;
        while (name_end < android_spec.len and
            (std.ascii.isAlphanumeric(android_spec[name_end]) or android_spec[name_end] == '_')) : (name_end += 1)
        {}
        if (name_end == name_start) continue;
        try set.put(android_spec[name_start..name_end], {});
        search = name_end;
    }
    return set;
}

/// Every action name declared in the `A` blocks of the Android modules.
fn collectZigActions(allocator: std.mem.Allocator) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(allocator);
    errdefer set.deinit();

    for (zig_sources) |source| {
        const block_start = std.mem.indexOf(u8, source, "pub const A = struct {") orelse continue;
        var it = std.mem.splitScalar(u8, source[block_start..], '\n');
        _ = it.next();
        while (it.next()) |line| {
            const trimmed = std.mem.trim(u8, line, " \t\r");
            if (std.mem.eql(u8, trimmed, "};")) break;
            const open = std.mem.indexOfScalar(u8, trimmed, '"') orelse continue;
            const close = std.mem.indexOfScalarPos(u8, trimmed, open + 1, '"') orelse continue;

            const name = trimmed[open + 1 .. close];
            if (set.contains(name)) {
                std.debug.print(
                    "action '{s}' is declared by more than one Android module.\n" ++
                        "  Dispatch order would silently pick one.\n",
                    .{name},
                );
                return error.ActionDeclaredTwice;
            }
            if (std.mem.eql(u8, name, "randomUUID") and !directCryptoRoute(android_spec, native_holder, dispatch_source)) continue;
            try set.put(name, {});
        }
    }
    // This entry returns its structured reply synchronously through JNI rather
    // than the older A-block/page callback dispatcher. Require the complete
    // page -> holder -> registered native -> canonical store chain; merely
    // naming a Kotlin method cannot lower the migration ratchet.
    if (directRecordingRoute(android_spec, native_holder, dispatch_source))
        try set.put("recordingAction", {});
    return set;
}

fn scopedContains(source: []const u8, marker: []const u8, ending: []const u8, needle: []const u8) bool {
    const start = std.mem.indexOf(u8, source, marker) orelse return false;
    const end = std.mem.indexOfPos(u8, source, start + marker.len, ending) orelse return false;
    return std.mem.indexOf(u8, source[start..end], needle) != null;
}

fn directCryptoRoute(page: []const u8, holder: []const u8, native: []const u8) bool {
    return scopedContains(page, "fun randomUUID(", "\n", "CraftNative.randomUUID()") and
        scopedContains(holder, "fun randomUUID(", "\n    }", "nativeRandomUUID()") and
        scopedContains(native, ".name = \"nativeRandomUUID\"", "\n    },", ".fnPtr = @ptrCast(&nativeRandomUUID)") and
        scopedContains(native, "fn nativeRandomUUID(", "\n}", "@import(\"platform_uuid.zig\").android(j, allocator)");
}

test "secure UUID migration requires every independently intact JNI link" {
    try testing.expect(directCryptoRoute(android_spec, native_holder, dispatch_source));
    const a = testing.allocator;
    const page = try std.mem.replaceOwned(u8, a, android_spec, "CraftNative.randomUUID()", "otherUUID()");
    defer a.free(page);
    try testing.expect(!directCryptoRoute(page, native_holder, dispatch_source));
    const holder = try std.mem.replaceOwned(u8, a, native_holder, "return try { nativeRandomUUID() }", "return try { otherUUID() }");
    defer a.free(holder);
    try testing.expect(!directCryptoRoute(android_spec, holder, dispatch_source));
    const binding = try std.mem.replaceOwned(u8, a, dispatch_source, ".fnPtr = @ptrCast(&nativeRandomUUID)", ".fnPtr = @ptrCast(&otherUUID)");
    defer a.free(binding);
    try testing.expect(!directCryptoRoute(android_spec, native_holder, binding));
    const implementation = try std.mem.replaceOwned(u8, a, dispatch_source, "@import(\"platform_uuid.zig\").android(j, allocator)", "otherUUID(j, allocator)");
    defer a.free(implementation);
    try testing.expect(!directCryptoRoute(android_spec, native_holder, implementation));
}

fn directRecordingRoute(page: []const u8, holder: []const u8, native: []const u8) bool {
    return scopedContains(page, "fun recordingAction(", "\n    }", "CraftNative.recordingAction(activity, method, optionsJson)") and
        scopedContains(holder, "fun recordingAction(", "\n    }", "nativeRecordingAction(activity, method, options)") and
        scopedContains(native, ".name = \"nativeRecordingAction\"", "\n    },", ".fnPtr = @ptrCast(&nativeRecordingAction)") and
        scopedContains(native, "fn nativeRecordingAction(", "\n}", "return recordingStoreCall(Jni.init(env), activity, method, options)") and
        scopedContains(native, "fn recordingStoreCall(", "\n}", "j.findClass(\"com/craft/runtime/CraftLocationRecordingStore\")") and
        scopedContains(native, "fn recordingStoreCall(", "\n}", "j.staticMethodId(cls, \"perform\"");
}

test "a direct recording JNI route requires every independently intact link" {
    try testing.expect(directRecordingRoute(android_spec, native_holder, dispatch_source));
    const page = try std.mem.replaceOwned(u8, testing.allocator, android_spec, "CraftNative.recordingAction(activity, method, optionsJson)", "otherAction(activity, method, optionsJson)");
    defer testing.allocator.free(page);
    try testing.expect(!directRecordingRoute(page, native_holder, dispatch_source));
    const holder = try std.mem.replaceOwned(u8, testing.allocator, native_holder, "nativeRecordingAction(activity, method, options)", "otherNativeAction(activity, method, options)");
    defer testing.allocator.free(holder);
    try testing.expect(!directRecordingRoute(android_spec, holder, dispatch_source));
    inline for (.{
        .{ ".fnPtr = @ptrCast(&nativeRecordingAction)", ".fnPtr = @ptrCast(&otherAction)" },
        .{ "return recordingStoreCall(Jni.init(env), activity, method, options)", "return null" },
        .{ "com/craft/runtime/CraftLocationRecordingStore", "com/craft/runtime/OtherStore" },
        .{ "j.staticMethodId(cls, \"perform\"", "j.staticMethodId(cls, \"other\"" },
    }) |mutation| {
        const changed = try std.mem.replaceOwned(u8, testing.allocator, dispatch_source, mutation[0], mutation[1]);
        defer testing.allocator.free(changed);
        try testing.expect(!directRecordingRoute(android_spec, native_holder, changed));
    }
}

const Deferral = struct {
    action: []const u8,
    reason: []const u8,
};

/// Actions deliberately left on the Kotlin, with the reason each is left.
///
/// The iOS table this mirrors exists because three of its reasons had expired
/// and nothing re-checked them — a migration is where prose goes stale fastest,
/// since the thing a reason describes is exactly what the next commit changes.
/// So the table arrives here with the first row that needs it rather than after
/// the tenth, and the two guards below are the whole point: a row Zig starts
/// serving fails, and so does a row naming an action the Kotlin no longer has.
///
/// This was deliberately non-exhaustive while the migration was active: an
/// unreached action needed no invented reason. It is exhaustive now. The
/// equality guard below is the completion condition—every action left in
/// Kotlin must have one evidence-backed reason, and no reason may outlive its
/// action.
const deliberate_deferrals = [_]Deferral{
    // Runtime permission requests are identified by an Activity request code
    // and completed by MainActivity.onRequestPermissionsResult. Both the
    // pending-code map and the callback live on this CraftBridge instance;
    // CraftNative is a process singleton with no reference back to it. Keep
    // the trio together: moving only the synchronous check would split the
    // permission-name/status policy between languages, and a JNI bounce for
    // the other two would move no implementation.
    .{ .action = "checkPermission", .reason = "shares Android permission-name and status policy with the Activity-owned request flow" },
    .{ .action = "requestPermission", .reason = "owns request-code state completed by MainActivity.onRequestPermissionsResult" },
    .{ .action = "openPermissionSettings", .reason = "part of the same Kotlin permission contract; a JNI bounce would move no behaviour" },

    // Kotlin-held state, not a missing API. `setFlashlight` writes
    // `isFlashlightOn` (`CraftBridge.kt:2011`) and `toggleFlashlight` reads it
    // to decide what to flip to (`:2026`). Serving `setFlashlight` from Zig
    // means the Kotlin's body never runs, so the field stops tracking the
    // torch — and the next `toggleFlashlight` inverts a stale value and turns
    // the light on when it is already on.
    //
    // Zig cannot update the field either: the natives are registered on
    // `CraftNative`, which has no reference to the `CraftBridge` instance that
    // owns it. Migrating the pair together would need the state to move too,
    // and that is a change to the shim rather than a migration away from it.
    .{ .action = "setFlashlight", .reason = "writes isFlashlightOn, which toggleFlashlight reads; Zig cannot reach the field" },
    .{ .action = "toggleFlashlight", .reason = "reads isFlashlightOn, which only the Kotlin setFlashlight maintains" },

    // ---- Actions whose whole implementation is a refusal --------------
    //
    // These eight reject with a message and do nothing else. They are the
    // easiest actions in the file to "migrate" — the body is one string — and
    // migrating one would be a way of making this ratchet lie.
    //
    // The number counts actions Zig *serves*, meaning actions a page gets an
    // answer from Zig for. Moving a refusal across changes which language
    // holds the string and nothing a page can observe, so it would lower the
    // count without serving anything. That is worth recording explicitly,
    // because the incentive runs the other way. Seventeen rows in this table
    // are a refusal or a fabricated success — every one of them an easy
    // decrement, and every one of them a way of making this number lie.
    //
    // Each is also honest as it stands, which is the other half of the reason.
    // Unlike `setBadge`, a page calling these is told plainly that the feature
    // is not there.
    .{ .action = "purchase", .reason = "the Kotlin rejects with 'Purchase flow not fully implemented'; porting a refusal serves nothing" },
    .{ .action = "scanQRCode", .reason = "the Kotlin rejects; ML Kit scanning was never wired up" },
    .{ .action = "signInWithGoogle", .reason = "the Kotlin rejects; Google Sign In needs build.gradle configuration" },
    .{ .action = "startAR", .reason = "the Kotlin rejects; ARCore needs Activity integration that does not exist" },
    .{ .action = "placeARObject", .reason = "the Kotlin rejects, for the same missing ARCore integration" },
    .{ .action = "removeARObject", .reason = "the Kotlin rejects, for the same missing ARCore integration" },
    .{ .action = "sendToWatch", .reason = "the Kotlin rejects; Wear OS needs a companion app" },
    .{ .action = "updateWatchContext", .reason = "the Kotlin rejects, for the same missing companion app" },

    // ---- And three that answer successfully instead ------------------
    //
    // Same shape, opposite honesty. `startAR` refuses to begin a session, and
    // then these two report success for operations on the session it refused
    // to create: `stopAR` resolves `{stopped: true}` and `getARPlanes`
    // resolves `[]`.
    //
    // The empty array is the one that costs something. A page cannot tell it
    // from "AR is running and has found no planes yet", so the honest failure
    // `startAR` already gave is undone by the next call. Recorded rather than
    // migrated for the same reason as `setBadge`: there is no working
    // behaviour to carry across, and porting the fabrication would spread it.
    .{ .action = "stopAR", .reason = "resolves {stopped:true} for a session startAR always refuses to open" },
    .{ .action = "getARPlanes", .reason = "resolves [], which a page cannot tell from AR running with no planes found" },
    .{ .action = "closePDF", .reason = "resolves true and does nothing; the Kotlin says PDFs open in an external viewer" },

    // ---- The background-task quartet, which schedules nothing ---------
    //
    // All four resolve success and do no work. `registerBackgroundTask`'s
    // comment says "just track them" and nothing is tracked — no field, no
    // map. `scheduleBackgroundTask` says outright that it "is a placeholder
    // that shows the API structure", and the WorkManager dependency it names
    // is not in the generated build.gradle.kts. The cancels then report
    // success for work that was never enqueued.
    //
    // The same reason as `setBadge`: porting a fabricated success spreads the
    // fabrication into a second language. Tracked in #178.
    .{ .action = "registerBackgroundTask", .reason = "resolves {registered:true} and tracks nothing; the comment says otherwise" },
    .{ .action = "scheduleBackgroundTask", .reason = "resolves {scheduled:true} and enqueues nothing; the Kotlin calls itself a placeholder" },
    .{ .action = "cancelBackgroundTask", .reason = "resolves {cancelled:true} for work that was never scheduled" },
    .{ .action = "cancelAllBackgroundTasks", .reason = "the same, for all of it" },

    // ---- Two more refusals, one of which does look first --------------
    //
    // `scanNFC` reads the adapter before deciding *which* refusal to send —
    // "NFC not available" when there is no adapter or it is off, and "NFC
    // requires activity integration" otherwise. Both outcomes are refusals, so
    // migrating it would move two strings and a null check.
    //
    // `isWatchReachable` returns false unconditionally, with a comment saying
    // a CapabilityClient is what would answer it.
    .{ .action = "scanNFC", .reason = "both branches reject; foreground dispatch was never wired up" },
    .{ .action = "isWatchReachable", .reason = "returns false unconditionally; no CapabilityClient is consulted" },

    // ---- State the natives cannot reach -------------------------------
    //
    // `watchPosition` and `clearWatch` share `locationCallback`,
    // `fusedLocationClient` and `watchId`, all instance fields of the
    // `CraftBridge` that `CraftNative` has no reference to — the wall the
    // flashlight pair sits behind. They also have a bug of their own: a second
    // watch overwrites the first's callback and orphans it, and `clearWatch`
    // never reads its argument. Tracked in #179.
    .{ .action = "watchPosition", .reason = "stores its callback in a CraftBridge field the natives cannot reach" },
    .{ .action = "clearWatch", .reason = "reads the same field; migrating one half leaves the other stale" },

    // ---- Speech synthesis, which arrived in the Kotlin first ---------
    //
    // `speak` binds a TextToSpeech engine on first use and parks each call
    // until its utterance ends, which the engine reports through an
    // UtteranceProgressListener: an abstract class, not an interface, so it
    // needs a Java subclass in the holder the way the recognition listener
    // has one. The engine, the requests queued while it binds and the audio
    // focus request are CraftBridge fields that `stopSpeaking` and `close`
    // also touch, so the pair moves together or not at all.
    .{ .action = "speak", .reason = "parks each call on a TextToSpeech engine and UtteranceProgressListener held in CraftBridge fields" },
    .{ .action = "stopSpeaking", .reason = "cancels the same engine, queue and audio focus that speak holds; the pair moves together" },

    // ---- Screen brightness, which arrived in the Kotlin first --------
    //
    // The three share `brightnessOverride`, a CraftBridge field that
    // getBrightness answers from while the page holds an override; the
    // natives cannot reach it, so the trio moves together or not at all.
    .{ .action = "getBrightness", .reason = "answers from the brightnessOverride field the natives cannot reach" },
    .{ .action = "setBrightness", .reason = "writes that same field before queueing the window change; the trio moves together" },
    .{ .action = "resetBrightness", .reason = "clears the same field; migrating one leaves the others answering a stale override" },

    // ---- Crash reporting, which arrived in the Kotlin first ----------
    //
    // The five share CraftCrashReporter.kt's outbox, session and breadcrumb
    // trail with the process's uncaught-exception handler, which must run
    // without the natives (a crash in libcraft.so is one of the things it
    // reports). They stay with the object that owns that state.
    .{ .action = "crashReporterCapture", .reason = "queues into the outbox the uncaught-exception handler writes to; the reporter owns it" },
    .{ .action = "crashReporterSetUser", .reason = "sets the user id the crash handler stamps on a crash; one owner for it" },
    .{ .action = "crashReporterAddBreadcrumb", .reason = "appends to the trail a crash report carries, held by the reporter" },
    .{ .action = "crashReporterFlush", .reason = "drives the reporter's own delivery thread and backoff" },
    .{ .action = "crashReporterContext", .reason = "answers the reporter's session and release, which only it holds" },

    // ---- Heart rate, which arrived in the Kotlin first ---------------
    //
    // One Bluetooth GATT session for the whole app, its reconnects, and a
    // recording kept on disk while a foreground service keeps the strap
    // reading with the screen locked. The native screens reach the same
    // object through CraftNativeServices, so the page's door stays with it.
    .{ .action = "heartRate", .reason = "drives the app-wide GATT session and recording CraftHeartRate.kt and its service own" },

    .{ .action = "biometricCredential", .reason = "delegates to the shared Kotlin vault, which owns AndroidKeyStore keys and the BiometricPrompt lifecycle" },

    // The auth-persistence trio shares one timestamp in Kotlin-configured
    // EncryptedSharedPreferences. It now survives process death, but migrating
    // any one action would split ownership of the same key; the trio must move
    // together with the configured store passed across the JNI seam.
    .{ .action = "setAuthPersistence", .reason = "writes the encrypted auth-session preference; the trio must migrate together" },
    .{ .action = "checkAuthPersistence", .reason = "reads the encrypted auth-session preference configured by Kotlin" },
    .{ .action = "clearAuthPersistence", .reason = "removes the same encrypted auth-session preference" },

    // ---- Generated implementations, not one Kotlin contract ----------
    //
    // `registerPush` is a template hole, not a stable method body. The
    // generator replaces it with either an unconditional "disabled"
    // rejection or a FirebaseMessaging token Task, and only the enabled app
    // gets the Firebase dependency and import. CraftNative is deliberately
    // untemplated and compiled in both kinds of app, so it cannot name that
    // optional class. A native that merely called the generated body again
    // would add a JNI lap without moving any behaviour.
    .{ .action = "registerPush", .reason = "generation selects a Firebase Task implementation or a disabled rejection; the fixed holder cannot depend on the optional Firebase class" },

    // These three are already adapters, not implementations: their entire
    // bodies delegate to CraftHealthConnect. Generation installs either the
    // real coroutine/Health Connect implementation or a same-named stub that
    // rejects, and only the enabled app gets the androidx.health dependency.
    // The helper also owns pending permission state and the only Activity
    // result MainActivity routes. Passing the helper through JNI just to call
    // the same method would make the ratchet claim work Zig does not do;
    // moving the implementation would require a stable cross-language Health
    // Connect boundary first.
    .{ .action = "requestFitnessAuthorization", .reason = "delegates to the generated real-or-stub CraftHealthConnect, which owns permission state and its Activity result" },
    .{ .action = "getFitnessData", .reason = "delegates to the optional coroutine-based CraftHealthConnect implementation; a JNI bounce would move no behaviour" },
    .{ .action = "saveHealthWorkout", .reason = "delegates to the optional coroutine-based CraftHealthConnect implementation; a JNI bounce would move no behaviour" },

    // Custom Kotlin bridge extensions (#680): apps register CraftBridgeExtension
    // implementations in Kotlin via `bridgeExtensions` or `CraftBridgeExtensionRegistry`,
    // attached to each CraftBridge instance and its WebView event queue.
    .{ .action = "listExtensions", .reason = "lists app-registered Kotlin CraftBridgeExtension modules owned by the CraftBridge instance (#680)" },
    .{ .action = "invokeExtension", .reason = "dispatches into app-registered Kotlin CraftBridgeExtension modules owned by the CraftBridge instance (#680)" },
};

test "every recorded deferral is real, and still a deferral" {
    // The anti-rot property. A deferral that has been migrated must fail here
    // rather than sit in a list telling the next reader not to bother.
    var spec = try collectSpecActions(testing.allocator);
    defer spec.deinit();

    var zig = try collectZigActions(testing.allocator);
    defer zig.deinit();

    for (deliberate_deferrals) |d| {
        if (!spec.contains(d.action)) {
            std.debug.print(
                "the deferral table names `{s}`, which CraftBridge.kt does not expose — " ++
                    "typo, or the method was renamed.\n",
                .{d.action},
            );
            return error.DeferralNamesNoSuchAction;
        }
        if (zig.contains(d.action)) {
            std.debug.print(
                "the deferral table still lists `{s}`, but Zig serves it now — " ++
                    "delete the row, its reason is spent.\n",
                .{d.action},
            );
            return error.DeferralAlreadyMigrated;
        }
        // A reason is the entire point of the row.
        try testing.expect(d.reason.len > 0);
    }

    // Non-vacuity: the loop above is satisfied by an empty table.
    try testing.expect(deliberate_deferrals.len >= 15);

    // Completion means every action still in Kotlin is classified, not merely
    // that the table does not over-claim. Keep this equality as the permanent
    // guard against reintroducing an ambiguous action.
    try testing.expectEqual(max_not_yet_migrated, deliberate_deferrals.len);
}

test "the spec scan finds the bridge, and finds methods in it" {
    // Non-vacuity, first. Every assertion below is a membership check, and a
    // scan that silently matched nothing would satisfy all of them.
    var spec = try collectSpecActions(testing.allocator);
    defer spec.deinit();
    try testing.expect(spec.count() >= 98);

    // And it found real ones rather than fragments.
    try testing.expect(spec.contains("getDeviceInfo"));
    try testing.expect(spec.contains("clipboardRead"));
    try testing.expect(spec.contains("vibrate"));
}

test "every action Zig declares is one the Kotlin bridge actually has" {
    // The typo guard. `getDeviceinfo` for `getDeviceInfo` compiles on both
    // sides and is simply never called — the page keeps reaching the Kotlin,
    // and the Zig implementation sits there looking migrated.
    var spec = try collectSpecActions(testing.allocator);
    defer spec.deinit();

    var zig = try collectZigActions(testing.allocator);
    defer zig.deinit();
    try testing.expect(zig.count() >= 1);

    var it = zig.keyIterator();
    while (it.next()) |name| {
        if (!spec.contains(name.*)) {
            std.debug.print(
                "an Android module declares '{s}', which CraftBridge.kt does not expose.\n" ++
                    "  Either it is misspelled, or it is a surface no page can reach.\n",
                .{name.*},
            );
            return error.ZigServesAnActionTheSpecDoesNotHave;
        }
    }
}

test "nothing has been dropped on the way from Kotlin to Zig" {
    // The migration guard. Without it, moving an action across is
    // indistinguishable from losing it: both leave a page calling something
    // nothing answers.
    var spec = try collectSpecActions(testing.allocator);
    defer spec.deinit();

    var zig = try collectZigActions(testing.allocator);
    defer zig.deinit();

    var not_yet: usize = 0;
    var it = spec.keyIterator();
    while (it.next()) |name| {
        if (!zig.contains(name.*)) not_yet += 1;
    }

    if (not_yet > max_not_yet_migrated) {
        std.debug.print(
            "{d} spec actions are not served by Zig, but the ratchet allows {d}.\n" ++
                "  An action has left Zig without leaving the Kotlin.\n",
            .{ not_yet, max_not_yet_migrated },
        );
        return error.MigrationWentBackwards;
    }

    if (not_yet < max_not_yet_migrated) {
        std.debug.print(
            "note: {d} spec actions remain unmigrated; max_not_yet_migrated is {d} and can be lowered.\n",
            .{ not_yet, max_not_yet_migrated },
        );
    }
}

// ---------------------------------------------------------------------------
// The binding
//
// `RegisterNatives` matches by string at load time. Nothing checks that the
// name Zig registers is the name Kotlin declared — not the Zig compiler, which
// sees a string literal, and not the Kotlin compiler, which sees an `external
// fun` it assumes someone will bind. The two agree until one is renamed, and
// then `System.loadLibrary` fails on a device with a message that names the
// method and says nothing about where its other half went.
//
// So the two lists are read out of the two files and compared here, on a host,
// at build time.
// ---------------------------------------------------------------------------

/// The `name` field of every entry in `android_dispatch.natives`.
fn collectRegisteredNatives(allocator: std.mem.Allocator) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(allocator);
    errdefer set.deinit();

    const table_start = std.mem.indexOf(u8, dispatch_source, "const natives = [_]jni.JNINativeMethod{") orelse
        return error.NativesTableNotFound;
    const table_end = std.mem.indexOfPos(u8, dispatch_source, table_start, "\n};") orelse
        return error.NativesTableNotFound;
    const table = dispatch_source[table_start..table_end];

    const needle = ".name = \"";
    var search: usize = 0;
    while (std.mem.indexOfPos(u8, table, search, needle)) |at| {
        const start = at + needle.len;
        const end = std.mem.indexOfScalarPos(u8, table, start, '"') orelse break;
        try set.put(table[start..end], {});
        search = end;
    }
    return set;
}

/// Every `external fun <name>(` in the Kotlin holder.
fn collectDeclaredNatives(allocator: std.mem.Allocator) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(allocator);
    errdefer set.deinit();

    const needle = "external fun ";
    var search: usize = 0;
    while (std.mem.indexOfPos(u8, native_holder, search, needle)) |at| {
        const start = at + needle.len;
        var end = start;
        while (end < native_holder.len and
            (std.ascii.isAlphanumeric(native_holder[end]) or native_holder[end] == '_')) : (end += 1)
        {}
        search = end;
        if (end > start) try set.put(native_holder[start..end], {});
    }
    return set;
}

test "every native Zig registers is one the Kotlin holder declares" {
    // This direction fails the library load: RegisterNatives is given a name
    // the class does not have, refuses the whole batch, and JNI_OnLoad logs
    // that every action stayed on the shim.
    var registered = try collectRegisteredNatives(testing.allocator);
    defer registered.deinit();
    var declared = try collectDeclaredNatives(testing.allocator);
    defer declared.deinit();

    // Non-vacuity: two scans, either of which could stop matching and leave
    // this comparing empty sets.
    try testing.expect(registered.count() >= 1);
    try testing.expect(declared.count() >= 1);

    var it = registered.keyIterator();
    while (it.next()) |name| {
        if (!declared.contains(name.*)) {
            std.debug.print(
                "android_dispatch registers '{s}', which CraftNative.kt does not declare.\n" ++
                    "  RegisterNatives refuses the batch, and every action stays on the shim.\n",
                .{name.*},
            );
            return error.RegisteredNativeNotDeclared;
        }
    }
}

test "every native the Kotlin holder declares is one Zig registers" {
    // The quieter direction, and the worse one. An `external fun` nobody binds
    // loads fine and throws UnsatisfiedLinkError at the call — so it survives
    // the app starting, and surfaces when a page first reaches the feature.
    var registered = try collectRegisteredNatives(testing.allocator);
    defer registered.deinit();
    var declared = try collectDeclaredNatives(testing.allocator);
    defer declared.deinit();

    var it = declared.keyIterator();
    while (it.next()) |name| {
        if (!registered.contains(name.*)) {
            std.debug.print(
                "CraftNative.kt declares '{s}', which android_dispatch never registers.\n" ++
                    "  It loads, and throws UnsatisfiedLinkError the first time a page calls it.\n",
                .{name.*},
            );
            return error.DeclaredNativeNotRegistered;
        }
    }
}

/// The `signature` of every entry in `android_dispatch.natives`, by name.
fn collectRegisteredDescriptors(allocator: std.mem.Allocator) !std.StringHashMap([]const u8) {
    var map = std.StringHashMap([]const u8).init(allocator);
    errdefer map.deinit();

    const table_start = std.mem.indexOf(u8, dispatch_source, "const natives = [_]jni.JNINativeMethod{") orelse
        return error.NativesTableNotFound;
    const table_end = std.mem.indexOfPos(u8, dispatch_source, table_start, "\n};") orelse
        return error.NativesTableNotFound;
    const table = dispatch_source[table_start..table_end];

    const name_needle = ".name = \"";
    const signature_needle = ".signature = \"";
    var search: usize = 0;
    while (std.mem.indexOfPos(u8, table, search, name_needle)) |at| {
        const name_start = at + name_needle.len;
        const name_end = std.mem.indexOfScalarPos(u8, table, name_start, '"') orelse break;
        // The signature of this entry, which is the next one after its name.
        const signature_at = std.mem.indexOfPos(u8, table, name_end, signature_needle) orelse
            return error.EntryWithoutSignature;
        const signature_start = signature_at + signature_needle.len;
        const signature_end = std.mem.indexOfScalarPos(u8, table, signature_start, '"') orelse
            return error.EntryWithoutSignature;
        try map.put(table[name_start..name_end], table[signature_start..signature_end]);
        search = signature_end;
    }
    return map;
}

/// The descriptor for a Kotlin type the holder writes without importing it.
fn builtinDescriptor(kotlin_type: []const u8) ?[]const u8 {
    const table = .{
        .{ "Boolean", "Z" },
        .{ "Int", "I" },
        .{ "Long", "J" },
        .{ "Float", "F" },
        .{ "Double", "D" },
        .{ "ByteArray", "[B" },
        .{ "FloatArray", "[F" },
        .{ "String", "Ljava/lang/String;" },
        .{ "Unit", "V" },
    };
    inline for (table) |row| {
        if (std.mem.eql(u8, kotlin_type, row[0])) return row[1];
    }
    return null;
}

/// `Landroid/app/Activity;` for `Activity`, read from the holder's own
/// imports, so a class this file starts using needs no table here.
fn importedDescriptor(allocator: std.mem.Allocator, simple: []const u8) !?[]u8 {
    var lines = std.mem.splitScalar(u8, native_holder, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (!std.mem.startsWith(u8, trimmed, "import ")) continue;
        const path = std.mem.trim(u8, trimmed["import ".len..], " \t\r");
        // `import com.android.billingclient.api.*` names no class.
        const dot = std.mem.lastIndexOfScalar(u8, path, '.') orelse continue;
        if (!std.mem.eql(u8, path[dot + 1 ..], simple)) continue;

        const descriptor = try allocator.alloc(u8, path.len + 2);
        descriptor[0] = 'L';
        @memcpy(descriptor[1 .. path.len + 1], path);
        descriptor[path.len + 1] = ';';
        for (descriptor) |*character| {
            if (character.* == '.') character.* = '/';
        }
        return descriptor;
    }
    return null;
}

/// One `external fun`'s descriptor, or an error naming the type that stopped it.
fn descriptorFor(allocator: std.mem.Allocator, kotlin_type: []const u8) ![]u8 {
    // `String?` and `String` are one descriptor: nullability is Kotlin's, not
    // the JVM's.
    const bare = if (std.mem.endsWith(u8, kotlin_type, "?"))
        kotlin_type[0 .. kotlin_type.len - 1]
    else
        kotlin_type;
    if (builtinDescriptor(bare)) |descriptor| return allocator.dupe(u8, descriptor);
    if (try importedDescriptor(allocator, bare)) |descriptor| return descriptor;
    std.debug.print(
        "CraftNative.kt uses the type '{s}', which this test cannot turn into a\n" ++
            "  JNI descriptor: it is neither a Kotlin builtin nor a class the file imports.\n" ++
            "  Add it to builtinDescriptor, or import it in CraftNative.kt.\n",
        .{bare},
    );
    return error.UnknownKotlinType;
}

/// Every `external fun` in the holder, as the descriptor JNI expects for it.
fn collectDeclaredDescriptors(allocator: std.mem.Allocator) !std.StringHashMap([]u8) {
    var map = std.StringHashMap([]u8).init(allocator);
    errdefer {
        var stale = map.valueIterator();
        while (stale.next()) |descriptor| allocator.free(descriptor.*);
        map.deinit();
    }

    const needle = "external fun ";
    var search: usize = 0;
    while (std.mem.indexOfPos(u8, native_holder, search, needle)) |at| {
        const name_start = at + needle.len;
        var name_end = name_start;
        while (name_end < native_holder.len and
            (std.ascii.isAlphanumeric(native_holder[name_end]) or native_holder[name_end] == '_')) : (name_end += 1)
        {}
        if (name_end == name_start or name_end >= native_holder.len or native_holder[name_end] != '(') {
            search = name_end;
            continue;
        }
        const params_end = std.mem.indexOfScalarPos(u8, native_holder, name_end, ')') orelse
            return error.DeclarationNotClosed;
        search = params_end;

        var descriptor: std.ArrayListUnmanaged(u8) = .empty;
        errdefer descriptor.deinit(allocator);
        try descriptor.append(allocator, '(');

        // `name: Type` pairs, across lines for the declarations that wrap.
        var params = std.mem.splitScalar(u8, native_holder[name_end + 1 .. params_end], ',');
        while (params.next()) |param| {
            const colon = std.mem.indexOfScalar(u8, param, ':') orelse continue;
            const written = try descriptorFor(allocator, std.mem.trim(u8, param[colon + 1 ..], " \t\r\n"));
            defer allocator.free(written);
            try descriptor.appendSlice(allocator, written);
        }
        try descriptor.append(allocator, ')');

        // `): Type`, or nothing at all, which is Unit.
        var after = params_end + 1;
        while (after < native_holder.len and (native_holder[after] == ' ' or native_holder[after] == '\t')) : (after += 1) {}
        var returns: []const u8 = "Unit";
        if (after < native_holder.len and native_holder[after] == ':') {
            var type_start = after + 1;
            while (type_start < native_holder.len and native_holder[type_start] == ' ') : (type_start += 1) {}
            var type_end = type_start;
            while (type_end < native_holder.len and
                (std.ascii.isAlphanumeric(native_holder[type_end]) or native_holder[type_end] == '?')) : (type_end += 1)
            {}
            returns = native_holder[type_start..type_end];
        }
        const written = try descriptorFor(allocator, returns);
        defer allocator.free(written);
        try descriptor.appendSlice(allocator, written);

        try map.put(native_holder[name_start..name_end], try descriptor.toOwnedSlice(allocator));
    }
    return map;
}

test "every registered descriptor is the one its external fun declares" {
    // The quietest of the three. A descriptor that disagrees with its Kotlin
    // makes RegisterNatives refuse the whole table, so the library loads, no
    // native binds, and every action falls back to the Kotlin shim: the shim
    // leg of the E2E suite still passes, and only the runtime leg notices.
    // #215 changed one descriptor and could only pin the string itself.
    var registered = try collectRegisteredDescriptors(testing.allocator);
    defer registered.deinit();
    var declared = try collectDeclaredDescriptors(testing.allocator);
    defer {
        var descriptors = declared.valueIterator();
        while (descriptors.next()) |descriptor| testing.allocator.free(descriptor.*);
        declared.deinit();
    }

    // Non-vacuity: both scans read a file that could stop matching.
    try testing.expect(registered.count() >= 100);
    try testing.expect(declared.count() >= 100);

    var it = registered.iterator();
    while (it.next()) |entry| {
        const expected = declared.get(entry.key_ptr.*) orelse continue; // the name tests own this
        if (!std.mem.eql(u8, expected, entry.value_ptr.*)) {
            std.debug.print(
                "android_dispatch registers '{s}' as\n    {s}\n" ++
                    "  but CraftNative.kt declares it as\n    {s}\n" ++
                    "  RegisterNatives refuses the whole table, and every action stays on the shim.\n",
                .{ entry.key_ptr.*, entry.value_ptr.*, expected },
            );
            return error.DescriptorDoesNotMatchKotlin;
        }
    }
}

test "the one Kotlin method Zig calls back is declared the way Zig calls it" {
    // The descriptor tests above cover Zig's natives — the calls that go
    // Kotlin to Zig. `deliver` goes the other way, and nothing checks it: a
    // mismatch here is a NoSuchMethodError on the first reply, long after
    // load, on whichever device thread a callback arrived on.
    //
    // It returns Z rather than V since #231, because a script handed over
    // before the WebView exists was dropped by Kotlin and reported as
    // delivered to Zig.
    const call = std.mem.indexOf(u8, events_source, "\"deliver\", \"") orelse
        return error.DeliverCallNotFound;
    const descriptor_start = call + "\"deliver\", \"".len;
    const descriptor_end = std.mem.indexOfScalarPos(u8, events_source, descriptor_start, '"') orelse
        return error.DeliverCallNotFound;
    const descriptor = events_source[descriptor_start..descriptor_end];

    const declared = std.mem.indexOf(u8, native_holder, "fun deliver(script: String): Boolean") != null;
    if (!std.mem.eql(u8, descriptor, "(Ljava/lang/String;)Z") or !declared) {
        std.debug.print(
            "android_events calls CraftNative.deliver as '{s}', and CraftNative.kt declares it\n" ++
                "  as {s}. They have to agree: a mismatch is a NoSuchMethodError on the first\n" ++
                "  reply, and a V return is a drop the caller cannot see (#231).\n",
            .{ descriptor, if (declared) "(Ljava/lang/String;)Z" else "something else" },
        );
        return error.DeliverDescriptorDoesNotMatchKotlin;
    }
}

test "the holder's package is the one JNI_OnLoad looks for" {
    // The third string with no compiler behind it. `FindClass` takes a binary
    // name with slashes; the Kotlin declares a package with dots. They are
    // written in two files, in two languages, and a prebuilt library that
    // cannot find its holder binds nothing at all.
    const decl = "package ";
    const at = std.mem.indexOf(u8, native_holder, decl) orelse return error.NoPackageDeclaration;
    const start = at + decl.len;
    var end = start;
    while (end < native_holder.len and native_holder[end] != '\n' and native_holder[end] != '\r') : (end += 1) {}
    const package = std.mem.trim(u8, native_holder[start..end], " \t\r");

    const holder_at = std.mem.indexOf(u8, dispatch_source, "pub const holder_class = \"") orelse
        return error.NoHolderClassConstant;
    const h_start = holder_at + "pub const holder_class = \"".len;
    const h_end = std.mem.indexOfScalarPos(u8, dispatch_source, h_start, '"') orelse
        return error.NoHolderClassConstant;
    const holder = dispatch_source[h_start..h_end];

    // `com.craft.runtime` + `CraftNative` must spell `com/craft/runtime/CraftNative`.
    var buf: [128]u8 = undefined;
    var written: usize = 0;
    for (package) |c| {
        buf[written] = if (c == '.') '/' else c;
        written += 1;
    }
    const expected = try std.fmt.bufPrint(buf[written..], "/CraftNative", .{});
    const full = buf[0 .. written + expected.len];

    if (!std.mem.eql(u8, full, holder)) {
        std.debug.print(
            "CraftNative.kt is in package '{s}', so JNI_OnLoad must look for '{s}'.\n" ++
                "  android_dispatch.holder_class says '{s}'.\n",
            .{ package, full, holder },
        );
        return error.HolderClassDoesNotMatchPackage;
    }

    // And it stays untemplated: a substitution marker here would make the
    // prebuilt library app-specific, which is the whole reason this class is
    // separate from CraftBridge.
    try testing.expect(std.mem.indexOf(u8, package, "{") == null);
}

// ---------------------------------------------------------------------------
// Page event channels
//
// Android used to have four listeners with no possible sender: shortcut taps,
// two OTA streams, and AR planes. Unlike an unresolved promise, each failed
// silently forever. Keep both halves of every remaining channel tied together.
// ---------------------------------------------------------------------------

fn collectAndroidEvents(
    allocator: std.mem.Allocator,
    needle: []const u8,
    quote: u8,
) !std.StringHashMap(void) {
    var set = std.StringHashMap(void).init(allocator);
    errdefer set.deinit();

    var search: usize = 0;
    while (std.mem.indexOfPos(u8, android_spec, search, needle)) |at| {
        const start = at + needle.len;
        const end = std.mem.indexOfScalarPos(u8, android_spec, start, quote) orelse break;
        search = end;

        const name = android_spec[start..end];
        if (!std.mem.startsWith(u8, name, "craft")) continue;
        var valid = true;
        for (name) |c| {
            if (!std.ascii.isAlphanumeric(c)) valid = false;
        }
        if (valid) try set.put(name, {});
    }
    return set;
}

fn collectAndroidDispatchedEvents(allocator: std.mem.Allocator) !std.StringHashMap(void) {
    var set = try collectAndroidEvents(allocator, "sendEvent(\"", '"');
    errdefer set.deinit();

    var literal = try collectAndroidEvents(allocator, "CustomEvent('", '\'');
    defer literal.deinit();
    var it = literal.keyIterator();
    while (it.next()) |name| try set.put(name.*, {});
    return set;
}

test "every Android event subscription has a native emitter" {
    var subscribed = try collectAndroidEvents(testing.allocator, "addEventListener('", '\'');
    defer subscribed.deinit();
    var dispatched = try collectAndroidDispatchedEvents(testing.allocator);
    defer dispatched.deinit();

    // Non-vacuity for both textual scans.
    try testing.expect(subscribed.count() >= 4);
    try testing.expect(dispatched.count() >= 12);

    var it = subscribed.keyIterator();
    while (it.next()) |name| {
        if (dispatched.contains(name.*)) continue;
        std.debug.print(
            "the Android bridge subscribes to '{s}', which it never dispatches.\n" ++
                "  Refuse the subscription or implement its native emitter.\n",
            .{name.*},
        );
        return error.AndroidSubscriptionHasNoEmitter;
    }
}
