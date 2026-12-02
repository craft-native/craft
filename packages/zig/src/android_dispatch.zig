//! Where Kotlin hands an action to Zig.
//!
//! The counterpart to `ios_dispatch.zig`, and the two seams differ because the
//! two bridges do. iOS posts a message and settles a promise later, so its seam
//! is `craft_ios_handle_action` returning "claimed / not mine" with the reply
//! arriving separately. Android's `@JavascriptInterface` methods are ordinary
//! synchronous calls that return a `String`, so the seam is a synchronous
//! function returning a `jstring`.
//!
//! ## `null` means "not mine", exactly as `.not_ours` does on iOS
//!
//! Every native method here returns null for an action Zig does not serve, and
//! the Kotlin falls through to its own implementation. That is the same
//! hand-back `ios_dispatch.hostServesItself` performs, and it is what makes
//! this migratable one action at a time: an app running a build where Zig
//! serves three actions behaves identically to one where it serves none.
//!
//! ## The templated package, and why there is a second Kotlin class
//!
//! The usual way to bind a `native` method is to export a symbol the JVM finds
//! by mangling — `Java_com_example_CraftBridge_nativeGetDeviceInfo`. That name
//! embeds the package, and `CraftBridge.kt.template` opens with
//! `package {{PACKAGE_NAME}}`, defaulting to `com.craft.<appname>`. A mangled
//! export would resolve for exactly one app and raise `UnsatisfiedLinkError`
//! on first call for every other — at runtime, long after a build that looked
//! fine. `RegisterNatives` binds by name at load time instead and never sees
//! the package.
//!
//! That solves the method name and not the class name: `FindClass` needs one,
//! and a prebuilt library cannot know a name chosen when the app is generated.
//! So the natives are not bound to `CraftBridge` at all. They are bound to
//! `com.craft.runtime.CraftNative`, a small holder whose package is **fixed**
//! and not templated, and the generated `CraftBridge` delegates to it. One
//! extra class buys a library that is identical for every app.

const std = @import("std");
const builtin = @import("builtin");
const jni = @import("jni_runtime.zig");
const android_log = @import("android_log.zig");
const permissions = @import("android_permissions.zig");
const device = @import("bridge_android_device.zig");
const system = @import("bridge_android_system.zig");
const clipboard = @import("bridge_android_clipboard.zig");
const intents = @import("bridge_android_intents.zig");
const imagepicker = @import("bridge_android_imagepicker.zig");
const biometric = @import("bridge_android_biometric.zig");
const review = @import("bridge_android_review.zig");
const speech = @import("bridge_android_speech.zig");
const audio = @import("bridge_android_audio.zig");
const deeplink = @import("bridge_android_deeplink.zig");
const screenshot = @import("bridge_android_screenshot.zig");
const billing = @import("bridge_android_billing.zig");
const ml = @import("bridge_android_ml.zig");
const pdf = @import("bridge_android_pdf.zig");
const network = @import("bridge_android_network.zig");
const appstate = @import("bridge_android_appstate.zig");
const bluetooth = @import("bridge_android_bluetooth.zig");
const motion = @import("bridge_android_motion.zig");
const position = @import("bridge_android_position.zig");
const json_number = @import("android_json_number.zig");
const securestore = @import("bridge_android_securestore.zig");
const haptics = @import("bridge_android_haptics.zig");
const notifications = @import("bridge_android_notifications.zig");
const events = @import("android_events.zig");
const calendar = @import("bridge_android_calendar.zig");
const db = @import("bridge_android_db.zig");
const shareditem = @import("bridge_android_shareditem.zig");
const contacts = @import("bridge_android_contacts.zig");
const widgets = @import("bridge_android_widgets.zig");
const shortcuts = @import("bridge_android_shortcuts.zig");
const screen = @import("bridge_android_screen.zig");
const files = @import("bridge_android_files.zig");
const locationstore = @import("bridge_android_locationstore.zig");
const main_thread = @import("android_main_thread.zig");
// Keep the host-neutral flex ABI reachable from the Android shared library.
const native_layout = @import("native_layout.zig");
comptime {
    _ = native_layout;
}

const Jni = jni.Jni;

/// The allocator every reply is built with.
///
/// This used to carry a note explaining that `page_allocator` was chosen over
/// `c_allocator` to keep the library buildable with nothing but Zig, since
/// bionic would mean needing the NDK. That reasoning was sound and the
/// conclusion was wrong: standing free of libc does not make the references go
/// away, it only defers them. `page_allocator` needs `getauxval` for the page
/// size, any `threadlocal` needs `__tls_get_addr`, and so does `std.fmt` — so
/// the library linked clean, shipped, and then failed at `dlopen` with
///
///     cannot locate symbol "__tls_get_addr" referenced by ".../libcraft.so"
///
/// which `CraftNative` caught as an `UnsatisfiedLinkError` and turned into a
/// silent fallback to the Kotlin shim. Every generated Android app was in that
/// state; the mobile E2E suite is what finally said so out loud.
///
/// So the library links bionic now and `build-android` requires the NDK
/// (`build.zig`'s -Dandroid-ndk). Using `c_allocator` avoids an `mmap`/`munmap`
/// syscall pair on every short-lived JNI arena call while still letting the
/// arena bulk-free on exit.
const backing = std.heap.c_allocator;

// =============================================================================
// Declines, said out loud
// =============================================================================
//
// Every way a native can give up goes through one of these three, and each
// says something different because each *means* something different:
//
// - `fellThrough`: a native with a return value gave the action back to the
//   Kotlin shim. The page still gets an answer; Zig just did not produce it.
// - `failedWithoutFallback`: a callback into Zig gave up early. Zig owns the
//   operation by then, so nothing picks it up, and whatever the page is waiting
//   on will not arrive.
// - `undelivered`: Zig had an answer and could not get it to the page — the
//   settle, reject or event failed, and that promise will not settle.
//
// These used to be ~170 bare `catch return null` / `catch {}`. On a device
// they were indistinguishable from a native doing its job, which is how
// `getDeviceInfo` ran on its first emulator for a whole CI cycle throwing
// `NoSuchFieldError` and handing every call to Kotlin without the page, the
// suite or the logs noticing. `test/android_declines_test.zig` keeps them from
// coming back, and the mobile E2E runtime leg fails on any of these lines.

/// A native handing the action back to Kotlin because something it needed
/// failed. Returns `declined` — null or `JNI_FALSE` — so it reads as the value
/// the native was always going to return.
fn fellThrough(comptime action: []const u8, err: anyerror, declined: anytype) @TypeOf(declined) {
    std.log.warn("craft: " ++ action ++ " fell through to the shim ({s})", .{@errorName(err)});
    return declined;
}

/// A callback into Zig giving up with nothing to fall back to.
fn failedWithoutFallback(comptime action: []const u8, err: anyerror) void {
    std.log.err("craft: " ++ action ++ " failed with no fallback ({s})", .{@errorName(err)});
}

/// An answer that could not be delivered to the page.
fn undelivered(comptime action: []const u8, err: anyerror) void {
    std.log.err("craft: " ++ action ++ " could not reach the page ({s})", .{@errorName(err)});
}

/// `CraftBridge.REQUEST_CALENDAR`, the request code the shim passes.
///
/// It has to match, because it is the only thing that would tell an
/// `onRequestPermissionsResult` which request it is answering — and if the
/// shim ever grows one, a code Zig invented would arrive as a request nothing
/// asked for.
const request_calendar: i32 = 1005;

/// The shim's default event length: `System.currentTimeMillis() + 3600000`.
/// The log handler, installed here because this file is the root module of the
/// JNI library and `std_options` only takes effect from a root.
///
/// Without it every `std.log` line below goes to stderr, which ART discards —
/// including `JNI_OnLoad`'s report of a refused registration, which is the one
/// message worth having. `android_log.zig` says more about why it routes
/// through `android.util.Log` rather than liblog.
pub const std_options: std.Options = .{
    .logFn = android_log.logFn,
};

const one_hour_ms: i64 = 60 * 60 * 1000;

/// `CraftBridge.REQUEST_CONTACTS`.
const request_contacts: i32 = 1004;

/// The VM, captured at load so a later callback on a framework thread can ask
/// it for that thread's `JNIEnv`.
///
/// A `JNIEnv` is per-thread and must never be cached across threads; a
/// `JavaVM` is process-wide and is the one handle that may be. Storing the
/// wrong one of these is the crash that only shows up once something calls
/// back from a non-Java thread.
var java_vm: ?jni.JavaVM = null;

pub fn vm() ?jni.JavaVM {
    return java_vm;
}

/// The Java class the natives bind to. Fixed, unlike the bridge's own package.
pub const holder_class = "com/craft/runtime/CraftNative";

/// The JVM calls this when `System.loadLibrary` resolves the library.
///
/// Returning a version the runtime does not offer fails the load, so this
/// returns 1.6 — what ART provides and what Android documents as the floor.
///
/// `FindClass` is legal here and only here for a class of the app's own: this
/// runs on the thread that called `loadLibrary`, which carries the app's class
/// loader. The same call from a thread the JVM did not create resolves against
/// the *system* loader and would not find `CraftNative` at all — one of JNI's
/// sharper edges, and the reason registration happens at load rather than
/// lazily on first use.
///
/// A failed registration does not fail the load. Returning an error version
/// here would stop the library loading at all, and the Kotlin holder already
/// treats a missing native as "ask the shim" — so the honest outcome is a
/// logged warning and an app that behaves exactly as it did before Zig was
/// linked.
pub export fn JNI_OnLoad(vm_handle: jni.JavaVM, _: ?*anyopaque) callconv(.c) jni.jint {
    java_vm = vm_handle;
    // The log channel first, so the registration report below has somewhere to
    // go. It is the only diagnosis available for a library that loaded and
    // failed to bind.
    android_log.setVm(vm_handle);
    // The reply channel needs the same handle, and needs it before any action
    // runs: a callback that fires between load and the first native call has
    // nowhere to deliver otherwise.
    events.setVm(vm_handle);

    switch (bindNatives(vm_handle)) {
        // Said out loud on the happy path, not only on the failures below.
        // "The library is loaded and bound" and "the library was never
        // shipped" are otherwise both silent, and they are the two states
        // anyone debugging this needs to tell apart first. It is also the only
        // line that proves the log channel itself works: a diagnostic that
        // only speaks when something is wrong cannot be trusted when it says
        // nothing.
        .registered => std.log.info(
            "craft: registered {d} natives on {s}",
            .{ natives.len, holder_class },
        ),
        .no_env => std.log.err(
            "craft: no JNIEnv at load; every action stays on the Kotlin shim",
            .{},
        ),
        .class_not_found => std.log.err(
            "craft: {s} not on the class path; every action stays on the Kotlin shim",
            .{holder_class},
        ),
        .register_failed => std.log.err(
            "craft: RegisterNatives refused a method on {s}; check the descriptors " ++
                "against CraftNative.kt. Every action stays on the Kotlin shim",
            .{holder_class},
        ),
    }

    return jni.JNI_VERSION_1_6;
}

/// The native methods this library binds, by Java name and signature.
///
/// The signatures are checked by the JVM at registration rather than at call
/// time, which is the one piece of type safety this seam gets for free: a
/// wrong descriptor here fails `RegisterNatives` at load with a message naming
/// the method, rather than corrupting a stack on first use.
const natives = [_]jni.JNINativeMethod{
    .{
        .name = "nativeGetDeviceInfo",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeGetDeviceInfo),
    },
    // No Activity parameter: `Runtime` and `Log` are static, so neither of
    // these needs anything the app hands over. The signature says so, and a
    // signature that asked for one would fail registration rather than be
    // quietly ignored.
    .{
        .name = "nativeGetMemoryUsage",
        .signature = "()Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeGetMemoryUsage),
    },
    .{
        .name = "nativeLog",
        .signature = "(Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeLog),
    },
    .{
        .name = "nativeFlexRow",
        .signature = "(FFI[F[F[F[F[F[F)[F",
        .fnPtr = @ptrCast(&nativeFlexRow),
    },
    .{
        .name = "nativeLayoutTree",
        .signature = "(FF[F[F)[F",
        .fnPtr = @ptrCast(&nativeLayoutTree),
    },
    .{
        .name = "nativeLayoutTreeV2",
        .signature = "(FF[F[F)[F",
        .fnPtr = @ptrCast(&nativeLayoutTreeV2),
    },
    .{
        .name = "nativeLayoutTreeV3",
        .signature = "(FF[F[F)[F",
        .fnPtr = @ptrCast(&nativeLayoutTreeV3),
    },
    .{
        .name = "nativeLayoutTreeV4",
        .signature = "(FF[F[F)[F",
        .fnPtr = @ptrCast(&nativeLayoutTreeV4),
    },
    .{
        .name = "nativeLayoutTreeV5",
        .signature = "(FF[F[F)[F",
        .fnPtr = @ptrCast(&nativeLayoutTreeV5),
    },
    .{
        .name = "nativeFlexLineBreaks",
        .signature = "(FFI[F[F)[F",
        .fnPtr = @ptrCast(&nativeFlexLineBreaks),
    },
    .{
        .name = "nativeFlexLineDistribution",
        .signature = "(FFI[F)[F",
        .fnPtr = @ptrCast(&nativeFlexLineDistribution),
    },
    .{
        .name = "nativeCrossAxisPosition",
        .signature = "(FFFFI)F",
        .fnPtr = @ptrCast(&nativeCrossAxisPosition),
    },
    .{
        .name = "nativeGrid",
        .signature = "(FFIFF[F[F[F[F[F[F[F[F[F[F)[F",
        .fnPtr = @ptrCast(&nativeGrid),
    },
    .{
        .name = "nativeGridAutoRows",
        .signature = "(FFIFFF[F[F[F[F[F[F[F[F[F[F)[F",
        .fnPtr = @ptrCast(&nativeGridAutoRows),
    },
    .{
        .name = "nativeGridAligned",
        .signature = "(FFIFFI[F[F[F[F[F[F[F[F[F[F)[F",
        .fnPtr = @ptrCast(&nativeGridAligned),
    },
    .{
        .name = "nativeGridAutoRowsAligned",
        .signature = "(FFIFFIF[F[F[F[F[F[F[F[F[F[F)[F",
        .fnPtr = @ptrCast(&nativeGridAutoRowsAligned),
    },
    .{
        .name = "nativeClipboardRead",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeClipboardRead),
    },
    .{
        .name = "nativeClipboardWrite",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeClipboardWrite),
    },
    .{
        .name = "nativeOpenUrl",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeOpenUrl),
    },
    .{
        .name = "nativeShare",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Landroid/content/IntentSender;I)Z",
        .fnPtr = @ptrCast(&nativeShare),
    },
    .{
        .name = "nativeOpenCamera",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeOpenCamera),
    },
    .{
        .name = "nativePickImage",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativePickImage),
    },
    .{
        .name = "nativePickFile",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativePickFile),
    },
    .{
        .name = "nativeStartVideoRecording",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStartVideoRecording),
    },
    .{
        .name = "nativeReviewSucceeded",
        .signature = "()V",
        .fnPtr = @ptrCast(&nativeReviewSucceeded),
    },
    .{
        .name = "nativeReviewError",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeReviewError),
    },
    .{
        .name = "nativeRequestReview",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeRequestReview),
    },
    .{
        .name = "nativeSpeechReady",
        .signature = "(Landroid/app/Activity;)V",
        .fnPtr = @ptrCast(&nativeSpeechReady),
    },
    .{
        .name = "nativeSpeechError",
        .signature = "(Landroid/app/Activity;I)V",
        .fnPtr = @ptrCast(&nativeSpeechError),
    },
    .{
        .name = "nativeSpeechResult",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Z)V",
        .fnPtr = @ptrCast(&nativeSpeechResult),
    },
    .{
        .name = "nativeStartListening",
        .signature = "(Landroid/app/Activity;Z)Z",
        .fnPtr = @ptrCast(&nativeStartListening),
    },
    .{
        .name = "nativeStopListening",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopListening),
    },
    .{
        .name = "nativeAudioStarted",
        .signature = "()V",
        .fnPtr = @ptrCast(&nativeAudioStarted),
    },
    .{
        .name = "nativeAudioStartError",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeAudioStartError),
    },
    .{
        .name = "nativeAudioStopped",
        .signature = "([B)V",
        .fnPtr = @ptrCast(&nativeAudioStopped),
    },
    .{
        .name = "nativeAudioStopError",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeAudioStopError),
    },
    .{
        .name = "nativeStartAudioRecording",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStartAudioRecording),
    },
    .{
        .name = "nativeStopAudioRecording",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopAudioRecording),
    },
    .{ .name = "nativeResetDeepLinks", .signature = "()Z", .fnPtr = @ptrCast(&nativeResetDeepLinks) },
    .{ .name = "nativeSetInitialURL", .signature = "(Ljava/lang/String;)Z", .fnPtr = @ptrCast(&nativeSetInitialURL) },
    .{ .name = "nativeGetInitialURL", .signature = "()Z", .fnPtr = @ptrCast(&nativeGetInitialURL) },
    .{ .name = "nativeDispatchDeepLink", .signature = "(Ljava/lang/String;Z)Z", .fnPtr = @ptrCast(&nativeDispatchDeepLink) },
    .{ .name = "nativeScreenshotReady", .signature = "([B)V", .fnPtr = @ptrCast(&nativeScreenshotReady) },
    .{ .name = "nativeScreenshotError", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeScreenshotError) },
    .{ .name = "nativeTakeScreenshot", .signature = "(Landroid/app/Activity;Landroid/webkit/WebView;)Z", .fnPtr = @ptrCast(&nativeTakeScreenshot) },
    .{ .name = "nativeProductsReady", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeProductsReady) },
    .{ .name = "nativeProductsError", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeProductsError) },
    .{ .name = "nativeRestoreReady", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeRestoreReady) },
    .{ .name = "nativeRestoreError", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeRestoreError) },
    .{ .name = "nativeGetProducts", .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z", .fnPtr = @ptrCast(&nativeGetProducts) },
    .{ .name = "nativeRestorePurchases", .signature = "(Landroid/app/Activity;)Z", .fnPtr = @ptrCast(&nativeRestorePurchases) },
    .{ .name = "nativeMlReady", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeMlReady) },
    .{ .name = "nativeMlError", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativeMlError) },
    .{ .name = "nativeClassifyImage", .signature = "(Ljava/lang/String;)Z", .fnPtr = @ptrCast(&nativeClassifyImage) },
    .{ .name = "nativeDetectObjects", .signature = "(Ljava/lang/String;)Z", .fnPtr = @ptrCast(&nativeDetectObjects) },
    .{ .name = "nativeRecognizeText", .signature = "(Ljava/lang/String;)Z", .fnPtr = @ptrCast(&nativeRecognizeText) },
    .{ .name = "nativePdfOpened", .signature = "()V", .fnPtr = @ptrCast(&nativePdfOpened) },
    .{ .name = "nativePdfError", .signature = "(Ljava/lang/String;)V", .fnPtr = @ptrCast(&nativePdfError) },
    .{ .name = "nativeOpenPDF", .signature = "(Landroid/app/Activity;Ljava/lang/String;I)Z", .fnPtr = @ptrCast(&nativeOpenPDF) },
    // The callback object is Kotlin's; these two are its outcomes, and the
    // third starts the prompt or rejects an unsupported Activity.
    .{
        .name = "nativeBiometricSucceeded",
        .signature = "()V",
        .fnPtr = @ptrCast(&nativeBiometricSucceeded),
    },
    .{
        .name = "nativeBiometricError",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeBiometricError),
    },
    .{
        .name = "nativeAuthenticate",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Z)Z",
        .fnPtr = @ptrCast(&nativeAuthenticate),
    },
    .{
        .name = "nativeGetNetworkStatus",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeGetNetworkStatus),
    },
    // These four take the SharedPreferences rather than the Activity: the
    // store is EncryptedSharedPreferences over a MasterKey the Kotlin already
    // built, and rebuilding it here would be a second implementation of a
    // security-sensitive construction that has to agree exactly.
    .{
        .name = "nativeSecureSet",
        .signature = "(Landroid/content/SharedPreferences;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeSecureSet),
    },
    .{
        .name = "nativeSecureGet",
        .signature = "(Landroid/content/SharedPreferences;Ljava/lang/String;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeSecureGet),
    },
    .{
        .name = "nativeSecureRemove",
        .signature = "(Landroid/content/SharedPreferences;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeSecureRemove),
    },
    .{
        .name = "nativeSecureClear",
        .signature = "(Landroid/content/SharedPreferences;)Z",
        .fnPtr = @ptrCast(&nativeSecureClear),
    },
    .{
        .name = "nativeHaptic",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeHaptic),
    },
    .{
        .name = "nativeVibrate",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeVibrate),
    },
    .{
        .name = "nativeCancelNotification",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeCancelNotification),
    },
    .{
        .name = "nativeCancelAllNotifications",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeCancelAllNotifications),
    },
    // The first action that answers through the reply channel rather than by
    // returning. The boolean still means "Zig served it" — the *result* goes
    // to the page separately, which is exactly the shape iOS's seam has.
    .{
        .name = "nativeDeleteCalendarEvent",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeDeleteCalendarEvent),
    },
    .{
        .name = "nativeGetCalendarEvents",
        .signature = "(Landroid/app/Activity;JJ)Z",
        .fnPtr = @ptrCast(&nativeGetCalendarEvents),
    },
    .{
        .name = "nativeCreateCalendarEvent",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeCreateCalendarEvent),
    },
    // The database arrives as an argument rather than being opened here, so
    // one connection serves both languages — the same shape the secure store
    // uses for its SharedPreferences.
    .{
        .name = "nativeDbExecute",
        .signature = "(Landroid/database/sqlite/SQLiteDatabase;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeDbExecute),
    },
    .{
        .name = "nativeDbQuery",
        .signature = "(Landroid/database/sqlite/SQLiteDatabase;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeDbQuery),
    },
    .{
        .name = "nativeSetSharedItem",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeSetSharedItem),
    },
    .{
        .name = "nativeGetSharedItem",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeGetSharedItem),
    },
    .{
        .name = "nativeRemoveSharedItem",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeRemoveSharedItem),
    },
    .{
        .name = "nativeGetContacts",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeGetContacts),
    },
    .{
        .name = "nativeAddContact",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeAddContact),
    },
    .{
        .name = "nativePickContact",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativePickContact),
    },
    // The broadcast action is passed across rather than built here: it is a
    // compile-time constant in the generated app, and deriving it from the
    // runtime package name would silently stop matching under an
    // `applicationIdSuffix`.
    .{
        .name = "nativeUpdateWidget",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeUpdateWidget),
    },
    .{
        .name = "nativeReloadWidgets",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeReloadWidgets),
    },
    .{
        .name = "nativeSetShortcuts",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeSetShortcuts),
    },
    .{
        .name = "nativeClearShortcuts",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeClearShortcuts),
    },
    .{
        .name = "nativeScheduleNotification",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeScheduleNotification),
    },
    // Not an action: the other end of `CraftNative.runOnMain`, which is how
    // anything here reaches the main looper at all.
    .{
        .name = "nativeRunTask",
        .signature = "(Landroid/app/Activity;J)V",
        .fnPtr = @ptrCast(&nativeRunTask),
    },
    .{
        .name = "nativeCancelTask",
        .signature = "(J)V",
        .fnPtr = @ptrCast(&nativeCancelTask),
    },
    .{
        .name = "nativeLockOrientation",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeLockOrientation),
    },
    .{
        .name = "nativeUnlockOrientation",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeUnlockOrientation),
    },
    .{
        .name = "nativeSetKeepAwake",
        .signature = "(Landroid/app/Activity;Z)Z",
        .fnPtr = @ptrCast(&nativeSetKeepAwake),
    },
    .{
        .name = "nativeDownloadFile",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeDownloadFile),
    },
    .{
        .name = "nativeSaveFile",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z",
        .fnPtr = @ptrCast(&nativeSaveFile),
    },
    // Both answer by returning a String, like clipboardRead: null means "ask
    // the shim" rather than "there is nothing".
    .{
        .name = "nativeRecordingOwnershipVersion",
        .signature = "()I",
        .fnPtr = @ptrCast(&nativeRecordingOwnershipVersion),
    },
    .{
        .name = "nativeRecordingAction",
        .signature = "(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeRecordingAction),
    },
    .{
        .name = "nativeGetLocationRecordingState",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeGetLocationRecordingState),
    },
    .{
        .name = "nativeReadLocationRecording",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeReadLocationRecording),
    },
    .{
        .name = "nativeStartLocationRecording",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeStartLocationRecording),
    },
    .{
        .name = "nativeStopLocationRecording",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeStopLocationRecording),
    },
    .{
        .name = "nativePauseLocationRecording",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativePauseLocationRecording),
    },
    .{
        .name = "nativeResumeLocationRecording",
        .signature = "(Landroid/app/Activity;)Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeResumeLocationRecording),
    },
    // Not an action: the other end of the network callback the holder owns.
    .{
        .name = "nativeNetworkChanged",
        .signature = "(Landroid/app/Activity;)V",
        .fnPtr = @ptrCast(&nativeNetworkChanged),
    },
    .{
        .name = "nativeStartNetworkMonitoring",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStartNetworkMonitoring),
    },
    .{
        .name = "nativeStopNetworkMonitoring",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopNetworkMonitoring),
    },
    // Not an action: the other end of the lifecycle observer the holder owns.
    // It takes no Activity, because everything it does is state and the reply
    // channel — neither of which needs one.
    .{
        .name = "nativeAppStateEvent",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeAppStateEvent),
    },
    .{
        .name = "nativeStartAppStateMonitoring",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStartAppStateMonitoring),
    },
    .{
        .name = "nativeStopAppStateMonitoring",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopAppStateMonitoring),
    },
    .{
        .name = "nativeGetAppState",
        .signature = "()Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeGetAppState),
    },
    // Not an action: the other end of the ScanCallback the holder owns. The
    // name arrives nullable, so the "Unknown" default stays a Zig decision.
    .{
        .name = "nativeBluetoothDevice",
        .signature = "(Ljava/lang/String;Ljava/lang/String;I)V",
        .fnPtr = @ptrCast(&nativeBluetoothDevice),
    },
    .{
        .name = "nativeStartBluetoothScan",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStartBluetoothScan),
    },
    .{
        .name = "nativeStopBluetoothScan",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopBluetoothScan),
    },
    // Not an action: the other end of the SensorEventListener the holder owns.
    .{
        .name = "nativeMotionSample",
        .signature = "(ZFFF)V",
        .fnPtr = @ptrCast(&nativeMotionSample),
    },
    .{
        .name = "nativeStartMotionUpdates",
        .signature = "(Landroid/app/Activity;I)Z",
        .fnPtr = @ptrCast(&nativeStartMotionUpdates),
    },
    .{
        .name = "nativeStopMotionUpdates",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeStopMotionUpdates),
    },
    // Not actions: the two ends of the Play Services task listeners the
    // holder owns.
    .{
        .name = "nativeLocationResult",
        .signature = "(DDDDDDJ)V",
        .fnPtr = @ptrCast(&nativeLocationResult),
    },
    .{
        .name = "nativeLocationFailed",
        .signature = "(Ljava/lang/String;)V",
        .fnPtr = @ptrCast(&nativeLocationFailed),
    },
    .{
        .name = "nativeGetCurrentPosition",
        .signature = "(Landroid/app/Activity;)Z",
        .fnPtr = @ptrCast(&nativeGetCurrentPosition),
    },
    .{
        .name = "nativeRandomUUID",
        .signature = "()Ljava/lang/String;",
        .fnPtr = @ptrCast(&nativeRandomUUID),
    },
};

/// How binding went. A value rather than a log line, so every path is
/// assertable: the test runner treats an error-level log as a failed test, so
/// a function that reported by logging could only ever be tested on the path
/// that succeeds — which is the one path that does not need testing.
pub const LoadOutcome = enum {
    registered,
    /// The VM would not give this thread a `JNIEnv`.
    no_env,
    /// `CraftNative` was not on the class path.
    class_not_found,
    /// The class was found and `RegisterNatives` refused it — almost always a
    /// method name or descriptor that does not match what Kotlin declares.
    register_failed,
};

/// Find the holder and bind the natives to it. No logging; see `LoadOutcome`.
///
/// Idempotent by JNI's own rule: registering a method that is already
/// registered replaces it, so a second call after a hot reload is not an error.
pub fn bindNatives(vm_handle: jni.JavaVM) LoadOutcome {
    const env = jni.envForThisThread(vm_handle) orelse return .no_env;
    const j = Jni.init(env);
    const cls = j.findClass(holder_class) catch return .class_not_found;
    jni.registerNatives(env, cls, &natives) catch return .register_failed;
    events.cacheClass(env, cls);
    return .registered;
}

/// `nativeGetDeviceInfo(activity)` — the first action served from Zig.
///
/// Returns null on any failure rather than throwing. The Kotlin's own
/// `getDeviceInfo` is the fallback, so a null here is "ask the shim", which is
/// strictly better than propagating a Java exception the page would see as an
/// unexplained rejection from a method whose Kotlin version cannot fail.
fn nativeGetDeviceInfo(env: jni.JNIEnv, _: jni.jobject, activity: jni.jobject) callconv(.c) jni.jstring {
    const j = Jni.init(env);

    // One arena for the whole call. The reply is built out of a dozen small
    // strings that all die together the moment `NewStringUTF` has copied them
    // into the JVM's heap, which is exactly the lifetime an arena models.
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const info = device.read(allocator, j, activity) catch |err| {
        std.log.warn("craft: getDeviceInfo fell through to the shim ({s})", .{@errorName(err)});
        return null;
    };

    const json = device.render(allocator, info) catch |err| return fellThrough("getDeviceInfo", err, @as(jni.jstring, null));

    // Re-encoded rather than handed over: this JSON carries device text — a
    // model name, a carrier — and `NewStringUTF` reads modified UTF-8, where a
    // NUL is two bytes and an astral character is a surrogate pair.
    return j.newStringUtf8(allocator, json) catch |err| fellThrough("getDeviceInfo", err, @as(jni.jstring, null));
}

fn nativeRandomUUID(env: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jstring {
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const j = Jni.init(env);
    const id = @import("platform_uuid.zig").android(j, allocator) catch |err| return fellThrough("randomUUID", err, @as(jni.jstring, null));
    return j.newStringUtf8(allocator, id) catch |err| fellThrough("randomUUID", err, @as(jni.jstring, null));
}

/// `nativeGetMemoryUsage()` — the JVM heap, as JSON.
fn nativeGetMemoryUsage(env: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jstring {
    const j = Jni.init(env);

    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const usage = system.readMemory(j) catch |err| {
        std.log.warn("craft: getMemoryUsage fell through to the shim ({s})", .{@errorName(err)});
        return null;
    };

    const json = system.renderMemory(allocator, usage) catch |err| return fellThrough("getMemoryUsage", err, @as(jni.jstring, null));
    return j.newStringUtf8(allocator, json) catch |err| fellThrough("getMemoryUsage", err, @as(jni.jstring, null));
}

/// `nativeLog(message)` — returns whether Zig wrote the line.
///
/// A boolean rather than void, because "not mine" has to be expressible.
/// `void` would leave the Kotlin unable to tell a successful native log from a
/// runtime that declined, and it would log the message twice or not at all.
fn nativeLog(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, message) catch |err| return fellThrough("log", err, jni.JNI_FALSE);

    system.writeLog(j, allocator, text) catch |err| {
        std.log.warn("craft: log fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeFlexRow(...)` — the Android entry point for the shared Zig flex
/// rule. A null result deliberately means "use the Kotlin host fallback".
fn nativeFlexRow(
    env: jni.JNIEnv,
    _: jni.jobject,
    available: jni.jfloat,
    gap: jni.jfloat,
    justify: jni.jint,
    basis_array: jni.jobject,
    grow_array: jni.jobject,
    shrink_array: jni.jobject,
    min_array: jni.jobject,
    max_array: jni.jobject,
    margins_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const basis = j.floatArrayToOwned(allocator, basis_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const grow = j.floatArrayToOwned(allocator, grow_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const shrink = j.floatArrayToOwned(allocator, shrink_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const minimum = j.floatArrayToOwned(allocator, min_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const maximum = j.floatArrayToOwned(allocator, max_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const margins = j.floatArrayToOwned(allocator, margins_array) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const count = basis.len;
    if (grow.len != count or shrink.len != count or minimum.len != count or maximum.len != count or margins.len != count * 2) {
        return fellThrough("flexRow", error.InvalidArgument, @as(jni.jobject, null));
    }

    const items = allocator.alloc(native_layout.FlexItem, count) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    for (items, 0..) |*item, index| {
        item.* = .{
            .basis = basis[index],
            .grow = grow[index],
            .shrink = shrink[index],
            .min = minimum[index],
            .max = maximum[index],
            .margin_start = margins[index * 2],
            .margin_end = margins[index * 2 + 1],
        };
    }
    const widths = allocator.alloc(jni.jfloat, count) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    const positions = allocator.alloc(jni.jfloat, count) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    if (native_layout.craft_native_flex_row_justified(available, gap, @intCast(@max(justify, 0)), items.ptr, count, widths.ptr, positions.ptr) != 0) {
        return null;
    }
    const flattened = allocator.alloc(jni.jfloat, count * 2) catch |err| return fellThrough("flexRow", err, @as(jni.jobject, null));
    @memcpy(flattened[0..count], widths);
    @memcpy(flattened[count..], positions);
    return j.newFloatArray(flattened) catch |err| fellThrough("flexRow", err, @as(jni.jobject, null));
}

/// `nativeLayoutTree(...)` — the Android entry point for the guarded
/// host-neutral tree layout path. Kotlin keeps the platform measurements and
/// serializes each node's C-compatible style into a flat float array; a
/// malformed payload returns null so the existing Kotlin layout remains the
/// compatibility path.
fn nativeLayoutTree(
    env: jni.JNIEnv,
    _: jni.jobject,
    width: jni.jfloat,
    height: jni.jfloat,
    node_data_array: jni.jobject,
    tree_meta_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const node_data = j.floatArrayToOwned(allocator, node_data_array) catch |err| return fellThrough("layoutTree", err, @as(jni.jobject, null));
    const tree_meta = j.floatArrayToOwned(allocator, tree_meta_array) catch |err| return fellThrough("layoutTree", err, @as(jni.jobject, null));
    const style_float_count = @sizeOf(native_layout.LayoutStyleInput) / @sizeOf(jni.jfloat);
    if (style_float_count != 32 or tree_meta.len == 0 or tree_meta.len % 2 != 0 or node_data.len != (tree_meta.len / 2) * style_float_count) {
        return fellThrough("layoutTree", error.InvalidArgument, @as(jni.jobject, null));
    }
    const count = tree_meta.len / 2;
    const nodes = allocator.alloc(native_layout.LayoutNodeInput, count) catch |err| return fellThrough("layoutTree", err, @as(jni.jobject, null));
    for (nodes, 0..) |*node, index| {
        var style = std.mem.zeroes(native_layout.LayoutStyleInput);
        const style_bytes = std.mem.bytesAsSlice(jni.jfloat, std.mem.asBytes(&style));
        const start = index * style_float_count;
        @memcpy(style_bytes, node_data[start .. start + style_float_count]);
        const first = nativeLayoutIndex(tree_meta[index * 2], count) orelse return fellThrough("layoutTree", error.InvalidArgument, @as(jni.jobject, null));
        const children = nativeLayoutIndex(tree_meta[index * 2 + 1], count) orelse return fellThrough("layoutTree", error.InvalidArgument, @as(jni.jobject, null));
        node.* = .{ .style = style, .first_child = first, .child_count = children };
    }
    const frames = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("layoutTree", err, @as(jni.jobject, null));
    if (native_layout.craft_native_layout_tree(width, height, nodes.ptr, count, frames.ptr, count) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("layoutTree", err, @as(jni.jobject, null));
    for (frames, 0..) |frame, index| {
        const offset = index * 4;
        flattened[offset] = frame.x;
        flattened[offset + 1] = frame.y;
        flattened[offset + 2] = frame.width;
        flattened[offset + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("layoutTree", err, @as(jni.jobject, null));
}

/// `nativeLayoutTreeV2(...)` — reverse-aware counterpart to the original
/// tree entry point. The payload has one additional trailing style float;
/// malformed or unavailable v2 runtimes still return null to Kotlin.
fn nativeLayoutTreeV2(
    env: jni.JNIEnv,
    _: jni.jobject,
    width: jni.jfloat,
    height: jni.jfloat,
    node_data_array: jni.jobject,
    tree_meta_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const node_data = j.floatArrayToOwned(allocator, node_data_array) catch |err| return fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
    const tree_meta = j.floatArrayToOwned(allocator, tree_meta_array) catch |err| return fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
    const style_float_count = @sizeOf(native_layout.LayoutStyleInputV2) / @sizeOf(jni.jfloat);
    if (style_float_count != 33 or tree_meta.len == 0 or tree_meta.len % 2 != 0 or node_data.len != (tree_meta.len / 2) * style_float_count) {
        return fellThrough("layoutTreeV2", error.InvalidArgument, @as(jni.jobject, null));
    }
    const count = tree_meta.len / 2;
    const nodes = allocator.alloc(native_layout.LayoutNodeInputV2, count) catch |err| return fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
    for (nodes, 0..) |*node, index| {
        var style = std.mem.zeroes(native_layout.LayoutStyleInputV2);
        const style_bytes = std.mem.bytesAsSlice(jni.jfloat, std.mem.asBytes(&style));
        const start = index * style_float_count;
        @memcpy(style_bytes, node_data[start .. start + style_float_count]);
        const first = nativeLayoutIndex(tree_meta[index * 2], count) orelse return fellThrough("layoutTreeV2", error.InvalidArgument, @as(jni.jobject, null));
        const children = nativeLayoutIndex(tree_meta[index * 2 + 1], count) orelse return fellThrough("layoutTreeV2", error.InvalidArgument, @as(jni.jobject, null));
        node.* = .{ .style = style, .first_child = first, .child_count = children };
    }
    const frames = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
    if (native_layout.craft_native_layout_tree_v2(width, height, nodes.ptr, count, frames.ptr, count) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
    for (frames, 0..) |frame, index| {
        const offset = index * 4;
        flattened[offset] = frame.x;
        flattened[offset + 1] = frame.y;
        flattened[offset + 2] = frame.width;
        flattened[offset + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("layoutTreeV2", err, @as(jni.jobject, null));
}

/// `nativeLayoutTreeV3(...)` — wrap-reverse-aware counterpart to v2. It
/// shares the 33-float payload but uses the second reverse bit for cross-axis
/// line placement, leaving v2 behavior unchanged for older runtimes.
fn nativeLayoutTreeV3(
    env: jni.JNIEnv,
    _: jni.jobject,
    width: jni.jfloat,
    height: jni.jfloat,
    node_data_array: jni.jobject,
    tree_meta_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const node_data = j.floatArrayToOwned(allocator, node_data_array) catch |err| return fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
    const tree_meta = j.floatArrayToOwned(allocator, tree_meta_array) catch |err| return fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
    const style_float_count = @sizeOf(native_layout.LayoutStyleInputV2) / @sizeOf(jni.jfloat);
    if (style_float_count != 33 or tree_meta.len == 0 or tree_meta.len % 2 != 0 or node_data.len != (tree_meta.len / 2) * style_float_count) {
        return fellThrough("layoutTreeV3", error.InvalidArgument, @as(jni.jobject, null));
    }
    const count = tree_meta.len / 2;
    const nodes = allocator.alloc(native_layout.LayoutNodeInputV2, count) catch |err| return fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
    for (nodes, 0..) |*node, index| {
        var style = std.mem.zeroes(native_layout.LayoutStyleInputV2);
        const style_bytes = std.mem.bytesAsSlice(jni.jfloat, std.mem.asBytes(&style));
        const start = index * style_float_count;
        @memcpy(style_bytes, node_data[start .. start + style_float_count]);
        const first = nativeLayoutIndex(tree_meta[index * 2], count) orelse return fellThrough("layoutTreeV3", error.InvalidArgument, @as(jni.jobject, null));
        const children = nativeLayoutIndex(tree_meta[index * 2 + 1], count) orelse return fellThrough("layoutTreeV3", error.InvalidArgument, @as(jni.jobject, null));
        node.* = .{ .style = style, .first_child = first, .child_count = children };
    }
    const frames = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
    if (native_layout.craft_native_layout_tree_v3(width, height, nodes.ptr, count, frames.ptr, count) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
    for (frames, 0..) |frame, index| {
        const offset = index * 4;
        flattened[offset] = frame.x;
        flattened[offset + 1] = frame.y;
        flattened[offset + 2] = frame.width;
        flattened[offset + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("layoutTreeV3", err, @as(jni.jobject, null));
}

/// `nativeLayoutTreeV4(...)` — v3's reverse-aware tree payload plus the
/// resolved grid-auto-rows minimum used by the shared layout core.
fn nativeLayoutTreeV4(
    env: jni.JNIEnv,
    _: jni.jobject,
    width: jni.jfloat,
    height: jni.jfloat,
    node_data_array: jni.jobject,
    tree_meta_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const node_data = j.floatArrayToOwned(allocator, node_data_array) catch |err| return fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
    const tree_meta = j.floatArrayToOwned(allocator, tree_meta_array) catch |err| return fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
    const style_float_count = @sizeOf(native_layout.LayoutStyleInputV4) / @sizeOf(jni.jfloat);
    if (style_float_count != 34 or tree_meta.len == 0 or tree_meta.len % 2 != 0 or node_data.len != (tree_meta.len / 2) * style_float_count) {
        return fellThrough("layoutTreeV4", error.InvalidArgument, @as(jni.jobject, null));
    }
    const count = tree_meta.len / 2;
    const nodes = allocator.alloc(native_layout.LayoutNodeInputV4, count) catch |err| return fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
    for (nodes, 0..) |*node, index| {
        var style = std.mem.zeroes(native_layout.LayoutStyleInputV4);
        const style_bytes = std.mem.bytesAsSlice(jni.jfloat, std.mem.asBytes(&style));
        const start = index * style_float_count;
        @memcpy(style_bytes, node_data[start .. start + style_float_count]);
        const first = nativeLayoutIndex(tree_meta[index * 2], count) orelse return fellThrough("layoutTreeV4", error.InvalidArgument, @as(jni.jobject, null));
        const children = nativeLayoutIndex(tree_meta[index * 2 + 1], count) orelse return fellThrough("layoutTreeV4", error.InvalidArgument, @as(jni.jobject, null));
        node.* = .{ .style = style, .first_child = first, .child_count = children };
    }
    const frames = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
    if (native_layout.craft_native_layout_tree_v4(width, height, nodes.ptr, count, frames.ptr, count) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
    for (frames, 0..) |frame, index| {
        const offset = index * 4;
        flattened[offset] = frame.x;
        flattened[offset + 1] = frame.y;
        flattened[offset + 2] = frame.width;
        flattened[offset + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("layoutTreeV4", err, @as(jni.jobject, null));
}

/// `nativeLayoutTreeV5(...)` — v4's auto-row payload plus an explicit
/// grid-template-rows count used by the shared equal-track implementation.
fn nativeLayoutTreeV5(
    env: jni.JNIEnv,
    _: jni.jobject,
    width: jni.jfloat,
    height: jni.jfloat,
    node_data_array: jni.jobject,
    tree_meta_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const node_data = j.floatArrayToOwned(allocator, node_data_array) catch |err| return fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
    const tree_meta = j.floatArrayToOwned(allocator, tree_meta_array) catch |err| return fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
    const style_float_count = @sizeOf(native_layout.LayoutStyleInputV5) / @sizeOf(jni.jfloat);
    if (style_float_count != 35 or tree_meta.len == 0 or tree_meta.len % 2 != 0 or node_data.len != (tree_meta.len / 2) * style_float_count) {
        return fellThrough("layoutTreeV5", error.InvalidArgument, @as(jni.jobject, null));
    }
    const count = tree_meta.len / 2;
    const nodes = allocator.alloc(native_layout.LayoutNodeInputV5, count) catch |err| return fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
    for (nodes, 0..) |*node, index| {
        var style = std.mem.zeroes(native_layout.LayoutStyleInputV5);
        const style_bytes = std.mem.bytesAsSlice(jni.jfloat, std.mem.asBytes(&style));
        const start = index * style_float_count;
        @memcpy(style_bytes, node_data[start .. start + style_float_count]);
        const first = nativeLayoutIndex(tree_meta[index * 2], count) orelse return fellThrough("layoutTreeV5", error.InvalidArgument, @as(jni.jobject, null));
        const children = nativeLayoutIndex(tree_meta[index * 2 + 1], count) orelse return fellThrough("layoutTreeV5", error.InvalidArgument, @as(jni.jobject, null));
        node.* = .{ .style = style, .first_child = first, .child_count = children };
    }
    const frames = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
    if (native_layout.craft_native_layout_tree_v5(width, height, nodes.ptr, count, frames.ptr, count) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
    for (frames, 0..) |frame, index| {
        const offset = index * 4;
        flattened[offset] = frame.x;
        flattened[offset + 1] = frame.y;
        flattened[offset + 2] = frame.width;
        flattened[offset + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("layoutTreeV5", err, @as(jni.jobject, null));
}

fn nativeLayoutIndex(value: jni.jfloat, limit: usize) ?u32 {
    if (!std.math.isFinite(value) or value < 0 or value != @floor(value) or value > @as(jni.jfloat, @floatFromInt(limit))) return null;
    return @intFromFloat(value);
}

/// `nativeFlexLineBreaks(...)` — the Android entry point for shared wrapped
/// flex line formation. The float result keeps this seam on the existing JNI
/// array helpers; Kotlin converts the integral line ids back to Int values.
fn nativeFlexLineBreaks(
    env: jni.JNIEnv,
    _: jni.jobject,
    available: jni.jfloat,
    gap: jni.jfloat,
    wrap: jni.jint,
    basis_array: jni.jobject,
    margins_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const basis = j.floatArrayToOwned(allocator, basis_array) catch |err| return fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
    const margins = j.floatArrayToOwned(allocator, margins_array) catch |err| return fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
    const count = basis.len;
    if (count == 0 or margins.len != count * 2) return fellThrough("flexLineBreaks", error.InvalidArgument, @as(jni.jobject, null));
    const items = allocator.alloc(native_layout.FlexLineItem, count) catch |err| return fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
    for (items, 0..) |*item, index| {
        item.* = .{
            .basis = basis[index],
            .margin_start = margins[index * 2],
            .margin_end = margins[index * 2 + 1],
        };
    }
    const line_ids = allocator.alloc(jni.jfloat, count) catch |err| return fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
    const ids = allocator.alloc(i32, count) catch |err| return fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
    if (native_layout.craft_native_flex_line_breaks(available, gap, @intCast(@max(wrap, 0)), items.ptr, count, ids.ptr) <= 0) return null;
    for (ids, 0..) |id, index| line_ids[index] = @floatFromInt(id);
    return j.newFloatArray(line_ids) catch |err| fellThrough("flexLineBreaks", err, @as(jni.jobject, null));
}

/// `nativeFlexLineDistribution(...)` — shared wrapped-line cross-axis offsets
/// and sizes for Android. The flattened result stores offsets then sizes.
fn nativeFlexLineDistribution(
    env: jni.JNIEnv,
    _: jni.jobject,
    available: jni.jfloat,
    gap: jni.jfloat,
    alignment: jni.jint,
    line_crosses_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const line_crosses = j.floatArrayToOwned(allocator, line_crosses_array) catch |err| return fellThrough("flexLineDistribution", err, @as(jni.jobject, null));
    if (line_crosses.len == 0) return fellThrough("flexLineDistribution", error.InvalidArgument, @as(jni.jobject, null));
    const offsets = allocator.alloc(jni.jfloat, line_crosses.len) catch |err| return fellThrough("flexLineDistribution", err, @as(jni.jobject, null));
    const sizes = allocator.alloc(jni.jfloat, line_crosses.len) catch |err| return fellThrough("flexLineDistribution", err, @as(jni.jobject, null));
    if (native_layout.craft_native_flex_line_distribution(available, gap, @intCast(@max(alignment, 0)), line_crosses.ptr, line_crosses.len, offsets.ptr, sizes.ptr) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, line_crosses.len * 2) catch |err| return fellThrough("flexLineDistribution", err, @as(jni.jobject, null));
    @memcpy(flattened[0..line_crosses.len], offsets);
    @memcpy(flattened[line_crosses.len..], sizes);
    return j.newFloatArray(flattened) catch |err| fellThrough("flexLineDistribution", err, @as(jni.jobject, null));
}

/// `nativeCrossAxisPosition(...)` — the Android entry point for the shared
/// cross-axis flex alignment rule. Kotlin catches an absent symbol for older
/// runtimes and keeps its local calculation as the fallback.
fn nativeCrossAxisPosition(
    _: jni.JNIEnv,
    _: jni.jobject,
    available: jni.jfloat,
    size: jni.jfloat,
    leading: jni.jfloat,
    trailing: jni.jfloat,
    alignment: jni.jint,
) callconv(.c) jni.jfloat {
    return native_layout.craft_native_cross_axis_position(
        available,
        size,
        leading,
        trailing,
        @intCast(@max(alignment, 0)),
    );
}

/// `nativeGrid(...)` — equal-track grid frames shared with the iOS host.
fn nativeGrid(
    env: jni.JNIEnv,
    _: jni.jobject,
    available_width: jni.jfloat,
    available_height: jni.jfloat,
    columns: jni.jint,
    column_gap: jni.jfloat,
    row_gap: jni.jfloat,
    intrinsic_width_array: jni.jobject,
    intrinsic_height_array: jni.jobject,
    explicit_width_array: jni.jobject,
    explicit_height_array: jni.jobject,
    min_width_array: jni.jobject,
    max_width_array: jni.jobject,
    min_height_array: jni.jobject,
    max_height_array: jni.jobject,
    margins_array: jni.jobject,
    flags_array: jni.jobject,
) callconv(.c) jni.jobject {
    return nativeGridImpl(env, available_width, available_height, columns, column_gap, row_gap, 0, std.math.nan(jni.jfloat), intrinsic_width_array, intrinsic_height_array, explicit_width_array, explicit_height_array, min_width_array, max_width_array, min_height_array, max_height_array, margins_array, flags_array);
}

/// `nativeGridAutoRows(...)` — grid frames with a shared auto-row minimum.
fn nativeGridAutoRows(
    env: jni.JNIEnv,
    _: jni.jobject,
    available_width: jni.jfloat,
    available_height: jni.jfloat,
    columns: jni.jint,
    column_gap: jni.jfloat,
    row_gap: jni.jfloat,
    auto_row_height: jni.jfloat,
    intrinsic_width_array: jni.jobject,
    intrinsic_height_array: jni.jobject,
    explicit_width_array: jni.jobject,
    explicit_height_array: jni.jobject,
    min_width_array: jni.jobject,
    max_width_array: jni.jobject,
    min_height_array: jni.jobject,
    max_height_array: jni.jobject,
    margins_array: jni.jobject,
    flags_array: jni.jobject,
) callconv(.c) jni.jobject {
    return nativeGridImpl(env, available_width, available_height, columns, column_gap, row_gap, 0, auto_row_height, intrinsic_width_array, intrinsic_height_array, explicit_width_array, explicit_height_array, min_width_array, max_width_array, min_height_array, max_height_array, margins_array, flags_array);
}

/// `nativeGridAligned(...)` — equal-track grid frames with shared row alignment.
fn nativeGridAligned(
    env: jni.JNIEnv,
    _: jni.jobject,
    available_width: jni.jfloat,
    available_height: jni.jfloat,
    columns: jni.jint,
    column_gap: jni.jfloat,
    row_gap: jni.jfloat,
    align_content: jni.jint,
    intrinsic_width_array: jni.jobject,
    intrinsic_height_array: jni.jobject,
    explicit_width_array: jni.jobject,
    explicit_height_array: jni.jobject,
    min_width_array: jni.jobject,
    max_width_array: jni.jobject,
    min_height_array: jni.jobject,
    max_height_array: jni.jobject,
    margins_array: jni.jobject,
    flags_array: jni.jobject,
) callconv(.c) jni.jobject {
    return nativeGridImpl(env, available_width, available_height, columns, column_gap, row_gap, align_content, std.math.nan(jni.jfloat), intrinsic_width_array, intrinsic_height_array, explicit_width_array, explicit_height_array, min_width_array, max_width_array, min_height_array, max_height_array, margins_array, flags_array);
}

/// `nativeGridAutoRowsAligned(...)` — aligned grid frames with an auto-row minimum.
fn nativeGridAutoRowsAligned(
    env: jni.JNIEnv,
    _: jni.jobject,
    available_width: jni.jfloat,
    available_height: jni.jfloat,
    columns: jni.jint,
    column_gap: jni.jfloat,
    row_gap: jni.jfloat,
    align_content: jni.jint,
    auto_row_height: jni.jfloat,
    intrinsic_width_array: jni.jobject,
    intrinsic_height_array: jni.jobject,
    explicit_width_array: jni.jobject,
    explicit_height_array: jni.jobject,
    min_width_array: jni.jobject,
    max_width_array: jni.jobject,
    min_height_array: jni.jobject,
    max_height_array: jni.jobject,
    margins_array: jni.jobject,
    flags_array: jni.jobject,
) callconv(.c) jni.jobject {
    return nativeGridImpl(env, available_width, available_height, columns, column_gap, row_gap, align_content, auto_row_height, intrinsic_width_array, intrinsic_height_array, explicit_width_array, explicit_height_array, min_width_array, max_width_array, min_height_array, max_height_array, margins_array, flags_array);
}

fn nativeGridImpl(
    env: jni.JNIEnv,
    available_width: jni.jfloat,
    available_height: jni.jfloat,
    columns: jni.jint,
    column_gap: jni.jfloat,
    row_gap: jni.jfloat,
    align_content: jni.jint,
    auto_row_height: jni.jfloat,
    intrinsic_width_array: jni.jobject,
    intrinsic_height_array: jni.jobject,
    explicit_width_array: jni.jobject,
    explicit_height_array: jni.jobject,
    min_width_array: jni.jobject,
    max_width_array: jni.jobject,
    min_height_array: jni.jobject,
    max_height_array: jni.jobject,
    margins_array: jni.jobject,
    flags_array: jni.jobject,
) callconv(.c) jni.jobject {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const null_object = @as(jni.jobject, null);
    const intrinsic_width = j.floatArrayToOwned(allocator, intrinsic_width_array) catch |err| return fellThrough("grid", err, null_object);
    const intrinsic_height = j.floatArrayToOwned(allocator, intrinsic_height_array) catch |err| return fellThrough("grid", err, null_object);
    const explicit_width = j.floatArrayToOwned(allocator, explicit_width_array) catch |err| return fellThrough("grid", err, null_object);
    const explicit_height = j.floatArrayToOwned(allocator, explicit_height_array) catch |err| return fellThrough("grid", err, null_object);
    const min_width = j.floatArrayToOwned(allocator, min_width_array) catch |err| return fellThrough("grid", err, null_object);
    const max_width = j.floatArrayToOwned(allocator, max_width_array) catch |err| return fellThrough("grid", err, null_object);
    const min_height = j.floatArrayToOwned(allocator, min_height_array) catch |err| return fellThrough("grid", err, null_object);
    const max_height = j.floatArrayToOwned(allocator, max_height_array) catch |err| return fellThrough("grid", err, null_object);
    const margins = j.floatArrayToOwned(allocator, margins_array) catch |err| return fellThrough("grid", err, null_object);
    const flags = j.floatArrayToOwned(allocator, flags_array) catch |err| return fellThrough("grid", err, null_object);
    const count = intrinsic_width.len;
    if (intrinsic_height.len != count or explicit_width.len != count or explicit_height.len != count or min_width.len != count or max_width.len != count or min_height.len != count or max_height.len != count or margins.len != count * 4 or flags.len != count * 2) {
        return fellThrough("grid", error.InvalidArgument, null_object);
    }
    const items = allocator.alloc(native_layout.GridItem, count) catch |err| return fellThrough("grid", err, null_object);
    for (items, 0..) |*item, index| {
        const alignment = flags[index * 2 + 1];
        item.* = .{
            .intrinsic_width = intrinsic_width[index],
            .intrinsic_height = intrinsic_height[index],
            .explicit_width = explicit_width[index],
            .explicit_height = explicit_height[index],
            .min_width = min_width[index],
            .max_width = max_width[index],
            .min_height = min_height[index],
            .max_height = max_height[index],
            .margin_left = margins[index * 4],
            .margin_right = margins[index * 4 + 1],
            .margin_top = margins[index * 4 + 2],
            .margin_bottom = margins[index * 4 + 3],
            .stretch = if (flags[index * 2] >= 0.5) 1 else 0,
            .alignment = if (alignment >= 2) 2 else if (alignment >= 1) 1 else 0,
        };
    }
    const output = allocator.alloc(native_layout.Frame, count) catch |err| return fellThrough("grid", err, null_object);
    if (native_layout.craft_native_grid_auto_rows_aligned(available_width, available_height, @intCast(@max(columns, 1)), column_gap, row_gap, @intCast(@max(align_content, 0)), auto_row_height, items.ptr, count, output.ptr) != 0) return null;
    const flattened = allocator.alloc(jni.jfloat, count * 4) catch |err| return fellThrough("grid", err, null_object);
    for (output, 0..) |frame, index| {
        flattened[index * 4] = frame.x;
        flattened[index * 4 + 1] = frame.y;
        flattened[index * 4 + 2] = frame.width;
        flattened[index * 4 + 3] = frame.height;
    }
    return j.newFloatArray(flattened) catch |err| fellThrough("grid", err, null_object);
}

/// `nativeClipboardRead(activity)`.
///
/// Null here means "ask the shim", and an empty *string* means "the clipboard
/// is empty" — two different answers that a nullable String is exactly able to
/// carry, and that a plain String would collapse into one.
fn nativeClipboardRead(env: jni.JNIEnv, _: jni.jobject, activity: jni.jobject) callconv(.c) jni.jstring {
    const j = Jni.init(env);

    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = clipboard.read(allocator, j, activity) catch |err| {
        std.log.warn("craft: clipboardRead fell through to the shim ({s})", .{@errorName(err)});
        return null;
    };

    return j.newStringUtf8(allocator, text) catch |err| fellThrough("clipboardRead", err, @as(jni.jstring, null));
}

/// `nativeClipboardWrite(activity, text)`.
fn nativeClipboardWrite(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    text: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const value = j.stringToUtf8(allocator, text) catch |err| return fellThrough("clipboardWrite", err, jni.JNI_FALSE);

    clipboard.write(j, allocator, activity, value) catch |err| {
        std.log.warn("craft: clipboardWrite fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeOpenUrl(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    url: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();

    const allocator = arena.allocator();

    const value = j.stringToUtf8(allocator, url) catch |err| return fellThrough("openUrl", err, jni.JNI_FALSE);
    intents.openUrl(j, allocator, activity, value) catch |err| {
        // Not a warning. `openURL` answering false is the documented outcome
        // when nothing on the device handles the scheme, and the Kotlin
        // catches exactly this — logging it at warn would put a line in
        // logcat for a page doing something reasonable.
        std.log.debug("craft: openURL declined ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeShare(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    text: jni.jstring,
    title: jni.jstring,
    chosen: jni.jobject,
    request_code: jni.jint,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const body = j.stringToUtf8(allocator, text) catch |err| return fellThrough("share", err, jni.JNI_FALSE);
    const subject = j.stringToUtf8(allocator, title) catch |err| return fellThrough("share", err, jni.JNI_FALSE);

    intents.share(j, allocator, activity, body, subject, chosen, request_code) catch |err| {
        std.log.warn("craft: share fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeOpenCamera(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    imagepicker.openCamera(j, activity) catch |err| {
        std.log.warn("craft: openCamera fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativePickImage(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    imagepicker.pickImage(j, activity) catch |err| {
        std.log.warn("craft: pickImage fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativePickFile(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    imagepicker.pickFile(j, activity) catch |err| {
        std.log.warn("craft: pickFile fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeStartVideoRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    imagepicker.startVideoRecording(j, activity) catch |err| {
        std.log.warn("craft: startVideoRecording fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeReviewSucceeded(_: jni.JNIEnv, _: jni.jobject) callconv(.c) void {
    events.settle(backing, review.resolve_global, "true") catch |err| undelivered("reviewSucceeded", err);
}

fn nativeReviewError(
    env: jni.JNIEnv,
    _: jni.jobject,
    message: jni.jstring,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("reviewError", err);
    const payload = review.rejectionPayload(allocator, text) catch |err| return failedWithoutFallback("reviewError", err);
    events.settle(allocator, review.reject_global, payload) catch |err| undelivered("reviewError", err);
}

fn nativeRequestReview(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    review.request(Jni.init(env), activity) catch |err| {
        std.log.warn("craft: requestReview fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn speechHaptic(j: Jni, activity: jni.jobject) void {
    haptics.play(j, activity, haptics.effectForStyle("light")) catch |err|
        std.log.warn("craft: speech start haptic skipped ({s})", .{@errorName(err)});
}

fn nativeSpeechReady(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) void {
    events.emitEvent(backing, speech.start_event, "{}") catch |err| undelivered("speechReady", err);
    speechHaptic(Jni.init(env), activity);
}

fn nativeSpeechError(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    error_code: jni.jint,
) callconv(.c) void {
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const detail = speech.errorDetail(allocator, speech.errorMessage(error_code)) catch |err| return failedWithoutFallback("speechError", err);
    events.emitEvent(allocator, speech.error_event, detail) catch |err| undelivered("speechError", err);
    speechHaptic(Jni.init(env), activity);
}

fn nativeSpeechResult(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    transcript: jni.jstring,
    is_final: jni.jboolean,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, transcript) catch |err| return failedWithoutFallback("speechResult", err);
    const final = is_final == jni.JNI_TRUE;
    const detail = speech.resultDetail(allocator, text, final) catch |err| return failedWithoutFallback("speechResult", err);
    events.emitEvent(allocator, speech.result_event, detail) catch |err| undelivered("speechResult", err);
    if (final) {
        events.emitEvent(allocator, speech.end_event, "{}") catch |err| undelivered("speechResult", err);
        speechHaptic(j, activity);
    }
}

fn nativeStartListening(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    available: jni.jboolean,
) callconv(.c) jni.jboolean {
    if (available != jni.JNI_TRUE) {
        var arena = std.heap.ArenaAllocator.init(backing);
        defer arena.deinit();
        const allocator = arena.allocator();
        const detail = speech.errorDetail(allocator, speech.unavailable) catch |err| return fellThrough("startListening", err, jni.JNI_FALSE);
        events.emitEvent(allocator, speech.error_event, detail) catch |err| return fellThrough("startListening", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("startListening", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "beginSpeechRecognition", "(Landroid/app/Activity;)V") catch
            return jni.JNI_FALSE,
        &.{.{ .l = activity }},
    ) catch |err| return fellThrough("startListening", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeStopListening(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("stopListening", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "endSpeechRecognition", "(Landroid/app/Activity;)V") catch
            return jni.JNI_FALSE,
        &.{.{ .l = activity }},
    ) catch |err| return fellThrough("stopListening", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeAudioStarted(_: jni.JNIEnv, _: jni.jobject) callconv(.c) void {
    events.settle(backing, audio.start_resolve_global, "true") catch |err| undelivered("audioStarted", err);
}

fn settleAudioError(env: jni.JNIEnv, global: []const u8, message: jni.jstring) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("settleAudioError", err);
    const payload = audio.stringPayload(allocator, text) catch |err| return failedWithoutFallback("settleAudioError", err);
    events.settle(allocator, global, payload) catch |err| undelivered("settleAudioError", err);
}

fn nativeAudioStartError(
    env: jni.JNIEnv,
    _: jni.jobject,
    message: jni.jstring,
) callconv(.c) void {
    settleAudioError(env, audio.start_reject_global, message);
}

fn nativeAudioStopped(
    env: jni.JNIEnv,
    _: jni.jobject,
    bytes: jni.jobject,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const raw = j.byteArrayToOwned(allocator, bytes) catch |err| return failedWithoutFallback("audioStopped", err);
    const payload = audio.recordingPayload(allocator, raw) catch |err| return failedWithoutFallback("audioStopped", err);
    events.settle(allocator, audio.stop_resolve_global, payload) catch |err| undelivered("audioStopped", err);
}

fn nativeAudioStopError(
    env: jni.JNIEnv,
    _: jni.jobject,
    message: jni.jstring,
) callconv(.c) void {
    settleAudioError(env, audio.stop_reject_global, message);
}

fn nativeStartAudioRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.record_audio) catch
        return jni.JNI_FALSE;
    if (!granted) {
        permissions.request(j, activity, permissions.record_audio, audio.request_audio) catch
            return jni.JNI_FALSE;
        events.settle(allocator, audio.start_reject_global, "\"Permission denied\"") catch
            return jni.JNI_FALSE;
        return jni.JNI_TRUE;
    }

    const holder = j.findClass(holder_class) catch |err| return fellThrough("startAudioRecording", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "beginAudioRecording", "(Landroid/app/Activity;)V") catch
            return jni.JNI_FALSE,
        &.{.{ .l = activity }},
    ) catch |err| return fellThrough("startAudioRecording", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeStopAudioRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    _: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("stopAudioRecording", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "endAudioRecording", "()V") catch |err| return fellThrough("stopAudioRecording", err, jni.JNI_FALSE),
        &.{},
    ) catch |err| return fellThrough("stopAudioRecording", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeResetDeepLinks(_: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jboolean {
    deeplink.reset();
    return jni.JNI_TRUE;
}

fn nativeSetInitialURL(env: jni.JNIEnv, _: jni.jobject, url: jni.jstring) callconv(.c) jni.jboolean {
    if (url == null) {
        deeplink.set(null) catch |err| return fellThrough("setInitialURL", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const text = Jni.init(env).stringToUtf8(arena.allocator(), url) catch |err| return fellThrough("setInitialURL", err, jni.JNI_FALSE);
    deeplink.set(text) catch |err| return fellThrough("setInitialURL", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeGetInitialURL(env: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const url = deeplink.snapshot(allocator) catch |err| return fellThrough("getInitialURL", err, jni.JNI_FALSE);
    const result = if (url) |text| deeplink.payload(j, allocator, text, null) catch |err| return fellThrough("getInitialURL", err, jni.JNI_FALSE) else "null";
    events.settle(allocator, deeplink.resolve_global, result) catch |err| return fellThrough("getInitialURL", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeDispatchDeepLink(env: jni.JNIEnv, _: jni.jobject, url: jni.jstring, initial: jni.jboolean) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const text = j.stringToUtf8(allocator, url) catch |err| return fellThrough("dispatchDeepLink", err, jni.JNI_FALSE);
    const detail = deeplink.payload(j, allocator, text, initial == jni.JNI_TRUE) catch |err| return fellThrough("dispatchDeepLink", err, jni.JNI_FALSE);
    events.emitEvent(allocator, deeplink.event_name, detail) catch |err| return fellThrough("dispatchDeepLink", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeScreenshotReady(env: jni.JNIEnv, _: jni.jobject, bytes: jni.jobject) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const raw = j.byteArrayToOwned(allocator, bytes) catch |err| return failedWithoutFallback("screenshotReady", err);
    const payload = screenshot.imagePayload(allocator, raw) catch |err| return failedWithoutFallback("screenshotReady", err);
    events.settle(allocator, screenshot.resolve_global, payload) catch |err| undelivered("screenshotReady", err);
}

fn nativeScreenshotError(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("screenshotError", err);
    const payload = screenshot.errorPayload(allocator, text) catch |err| return failedWithoutFallback("screenshotError", err);
    events.settle(allocator, screenshot.reject_global, payload) catch |err| undelivered("screenshotError", err);
}

fn nativeTakeScreenshot(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    web_view: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("takeScreenshot", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "captureScreenshot", "(Landroid/app/Activity;Landroid/webkit/WebView;)V") catch
            return jni.JNI_FALSE,
        &.{ .{ .l = activity }, .{ .l = web_view } },
    ) catch |err| return fellThrough("takeScreenshot", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn settleRawString(env: jni.JNIEnv, global: []const u8, value: jni.jstring) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const text = j.stringToUtf8(arena.allocator(), value) catch |err| return failedWithoutFallback("settleRawString", err);
    events.settle(arena.allocator(), global, text) catch |err| undelivered("settleRawString", err);
}

fn settleBillingError(env: jni.JNIEnv, global: []const u8, value: jni.jstring) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const text = j.stringToUtf8(allocator, value) catch |err| return failedWithoutFallback("settleBillingError", err);
    const payload = billing.errorPayload(allocator, text) catch |err| return failedWithoutFallback("settleBillingError", err);
    events.settle(allocator, global, payload) catch |err| undelivered("settleBillingError", err);
}

fn nativeProductsReady(env: jni.JNIEnv, _: jni.jobject, json: jni.jstring) callconv(.c) void {
    settleRawString(env, billing.products_resolve_global, json);
}
fn nativeProductsError(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) void {
    settleBillingError(env, billing.products_reject_global, message);
}
fn nativeRestoreReady(env: jni.JNIEnv, _: jni.jobject, json: jni.jstring) callconv(.c) void {
    settleRawString(env, billing.restore_resolve_global, json);
}
fn nativeRestoreError(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) void {
    settleBillingError(env, billing.restore_reject_global, message);
}

fn nativeGetProducts(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    ids_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("getProducts", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "queryProducts", "(Landroid/app/Activity;Ljava/lang/String;)V") catch |err| return fellThrough("getProducts", err, jni.JNI_FALSE),
        &.{ .{ .l = activity }, .{ .l = ids_json } },
    ) catch |err| return fellThrough("getProducts", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeRestorePurchases(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("restorePurchases", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "queryRestoredPurchases", "(Landroid/app/Activity;)V") catch |err| return fellThrough("restorePurchases", err, jni.JNI_FALSE),
        &.{.{ .l = activity }},
    ) catch |err| return fellThrough("restorePurchases", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeMlReady(env: jni.JNIEnv, _: jni.jobject, json: jni.jstring) callconv(.c) void {
    settleRawString(env, ml.resolve_global, json);
}

fn nativeMlError(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("mlError", err);
    const payload = ml.errorPayload(allocator, text) catch |err| return failedWithoutFallback("mlError", err);
    events.settle(allocator, ml.reject_global, payload) catch |err| undelivered("mlError", err);
}

fn startMl(env: jni.JNIEnv, method: [*:0]const u8, image: jni.jstring) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("startMl", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, method, "(Ljava/lang/String;)V") catch |err| return fellThrough("startMl", err, jni.JNI_FALSE),
        &.{.{ .l = image }},
    ) catch |err| return fellThrough("startMl", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeClassifyImage(env: jni.JNIEnv, _: jni.jobject, image: jni.jstring) callconv(.c) jni.jboolean {
    return startMl(env, "runImageClassification", image);
}

fn nativeDetectObjects(env: jni.JNIEnv, _: jni.jobject, image: jni.jstring) callconv(.c) jni.jboolean {
    return startMl(env, "runObjectDetection", image);
}

fn nativeRecognizeText(env: jni.JNIEnv, _: jni.jobject, image: jni.jstring) callconv(.c) jni.jboolean {
    return startMl(env, "runTextRecognition", image);
}

fn nativePdfOpened(_: jni.JNIEnv, _: jni.jobject) callconv(.c) void {
    events.settle(backing, pdf.resolve_global, pdf.opened_payload) catch |err| undelivered("pdfOpened", err);
}

fn nativePdfError(env: jni.JNIEnv, _: jni.jobject, message: jni.jstring) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();
    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("pdfError", err);
    const payload = pdf.errorPayload(allocator, text) catch |err| return failedWithoutFallback("pdfError", err);
    events.settle(allocator, pdf.reject_global, payload) catch |err| undelivered("pdfError", err);
}

fn nativeOpenPDF(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    source: jni.jstring,
    _: jni.jint,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    const holder = j.findClass(holder_class) catch |err| return fellThrough("openPDF", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(holder, "openPdfExternal", "(Landroid/app/Activity;Ljava/lang/String;)V") catch |err| return fellThrough("openPDF", err, jni.JNI_FALSE),
        &.{ .{ .l = activity }, .{ .l = source } },
    ) catch |err| return fellThrough("openPDF", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn nativeBiometricSucceeded(
    _: jni.JNIEnv,
    _: jni.jobject,
) callconv(.c) void {
    events.settle(backing, biometric.resolve_global, "true") catch |err| undelivered("biometricSucceeded", err);
}

fn nativeBiometricError(
    env: jni.JNIEnv,
    _: jni.jobject,
    message: jni.jstring,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("biometricError", err);
    const payload = biometric.rejectionPayload(allocator, text) catch |err| return failedWithoutFallback("biometricError", err);
    events.settle(allocator, biometric.reject_global, payload) catch |err| undelivered("biometricError", err);
}

fn nativeAuthenticate(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    reason: jni.jstring,
    supported: jni.jboolean,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    if (supported == jni.JNI_FALSE) {
        var arena = std.heap.ArenaAllocator.init(backing);
        defer arena.deinit();
        const allocator = arena.allocator();
        const payload = biometric.rejectionPayload(allocator, biometric.unsupported_activity) catch
            return jni.JNI_FALSE;
        events.settle(allocator, biometric.reject_global, payload) catch |err| return fellThrough("authenticate", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const holder = j.findClass(holder_class) catch |err| return fellThrough("authenticate", err, jni.JNI_FALSE);
    j.callStaticVoidMethodA(
        holder,
        j.staticMethodId(
            holder,
            "showBiometricPrompt",
            "(Landroid/app/Activity;Ljava/lang/String;)V",
        ) catch |err| return fellThrough("authenticate", err, jni.JNI_FALSE),
        &.{ .{ .l = activity }, .{ .l = reason } },
    ) catch |err| {
        std.log.warn("craft: authenticate fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeGetNetworkStatus(env: jni.JNIEnv, _: jni.jobject, activity: jni.jobject) callconv(.c) jni.jstring {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const status = network.read(j, activity) catch |err| {
        std.log.warn("craft: getNetworkStatus fell through to the shim ({s})", .{@errorName(err)});
        return null;
    };

    const json = network.render(allocator, status) catch |err| return fellThrough("getNetworkStatus", err, @as(jni.jstring, null));
    return j.newStringUtf8(allocator, json) catch |err| fellThrough("getNetworkStatus", err, @as(jni.jstring, null));
}

fn nativeSecureSet(
    env: jni.JNIEnv,
    _: jni.jobject,
    prefs: jni.jobject,
    key: jni.jstring,
    value: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const k = j.stringToUtf8(allocator, key) catch |err| return fellThrough("secureSet", err, jni.JNI_FALSE);
    const v = j.stringToUtf8(allocator, value) catch |err| return fellThrough("secureSet", err, jni.JNI_FALSE);

    securestore.set(j, allocator, prefs, k, v) catch |err| {
        std.log.warn("craft: secureSet fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// Returns the `{"found":…}` envelope, or null when Zig did not serve the call.
///
/// Null cannot mean "no such key" here — the Kotlin already uses null for
/// that, and the seam needs a third answer. See the module comment on
/// `bridge_android_securestore.zig`.
fn nativeSecureGet(
    env: jni.JNIEnv,
    _: jni.jobject,
    prefs: jni.jobject,
    key: jni.jstring,
) callconv(.c) jni.jstring {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const k = j.stringToUtf8(allocator, key) catch |err| return fellThrough("secureGet", err, @as(jni.jstring, null));
    const value = securestore.get(allocator, j, prefs, k) catch |err| {
        std.log.warn("craft: secureGet fell through to the shim ({s})", .{@errorName(err)});
        return null;
    };

    const json = securestore.renderRead(allocator, value) catch |err| return fellThrough("secureGet", err, @as(jni.jstring, null));
    return j.newStringUtf8(allocator, json) catch |err| fellThrough("secureGet", err, @as(jni.jstring, null));
}

fn nativeSecureRemove(
    env: jni.JNIEnv,
    _: jni.jobject,
    prefs: jni.jobject,
    key: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();

    const allocator = arena.allocator();

    const k = j.stringToUtf8(allocator, key) catch |err| return fellThrough("secureRemove", err, jni.JNI_FALSE);
    securestore.remove(j, allocator, prefs, k) catch |err| {
        std.log.warn("craft: secureRemove fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeSecureClear(env: jni.JNIEnv, _: jni.jobject, prefs: jni.jobject) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    securestore.clear(j, prefs) catch |err| {
        std.log.warn("craft: secureClear fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeHaptic(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    style: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();

    const text = j.stringToUtf8(arena.allocator(), style) catch |err| return fellThrough("haptic", err, jni.JNI_FALSE);
    haptics.play(j, activity, haptics.effectForStyle(text)) catch |err| {
        std.log.warn("craft: haptic fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeVibrate(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    pattern_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const json = j.stringToUtf8(allocator, pattern_json) catch |err| return fellThrough("vibrate", err, jni.JNI_FALSE);

    // Null is a pattern the shim would throw on. Declining lets it throw, log
    // "Vibration error", and vibrate nothing — the same outcome with the log
    // kept. See bridge_android_haptics.parsePattern.
    const timings = haptics.parsePattern(allocator, json) catch |err| return fellThrough("vibrate", err, jni.JNI_FALSE);
    if (timings == null) return jni.JNI_FALSE;

    haptics.play(j, activity, .{ .waveform = timings.? }) catch |err| {
        std.log.warn("craft: vibrate fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// The jstring goes through untouched — the id is hashed by Java, and
/// converting to UTF-8 first would throw away the representation the hash is
/// defined over. See bridge_android_notifications.
fn nativeCancelNotification(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    id: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    notifications.cancel(j, activity, id) catch |err| {
        std.log.warn("craft: cancelNotification fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

fn nativeCancelAllNotifications(env: jni.JNIEnv, _: jni.jobject, activity: jni.jobject) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    notifications.cancelAll(j, activity) catch |err| {
        std.log.warn("craft: cancelAllNotifications fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeDeleteCalendarEvent(activity, eventId)`.
///
/// Returns whether Zig took the action, not whether the delete succeeded. The
/// outcome reaches the page through the reply channel, so a `true` here means
/// "do not also run the Kotlin" and nothing more — the same distinction
/// `ios_dispatch` draws between claiming an action and answering it.
fn nativeDeleteCalendarEvent(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    event_id: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, event_id) catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);

    const id = calendar.parseEventId(text) orelse {
        // What the shim's NumberFormatException produces, with the message it
        // produces — but escaped, so an id containing a quote rejects instead
        // of hanging the promise. See #154.
        var message: std.ArrayListUnmanaged(u8) = .empty;
        defer message.deinit(allocator);
        message.appendSlice(allocator, "For input string: \"") catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);
        message.appendSlice(allocator, text) catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);
        message.append(allocator, '"') catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);

        calendar.rejectWith(allocator, message.items) catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    };

    calendar.deleteEvent(j, activity, id) catch |err| {
        // A SecurityException for a missing WRITE_CALENDAR permission lands
        // here, as it lands in the shim's catch. The error name rather than
        // the Java message: the throwable was already described to logcat and
        // cleared by `Jni.check`, so its text is gone by now.
        calendar.rejectWith(allocator, @errorName(err)) catch |inner| undelivered("deleteCalendarEvent", inner);
        return jni.JNI_TRUE;
    };

    events.settle(allocator, calendar.resolve_global, "true") catch |err| return fellThrough("deleteCalendarEvent", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeGetCalendarEvents(activity, startDateMs, endDateMs)`.
///
/// Reads the calendar and settles `_craftCalendarResolve` with the array.
///
/// ## Where this returns false
///
/// Only before anything has been sent. A failure after the reply channel has
/// been used would settle the page's promise twice, since a false sends the
/// shim down the same path — so the JNI work runs to completion or reports
/// nothing at all, and the shim answers instead.
///
/// That includes the case where the query itself throws. The shim wraps none
/// of `getCalendarEvents` in a try/catch, so a `SecurityException` from a
/// permission revoked between the check and the query propagates out of the
/// `@JavascriptInterface` method and the promise hangs. Rejecting here would
/// be kinder and would also be a divergence nothing records, so this falls
/// through and lets the shim behave as it does. See #157.
fn nativeGetCalendarEvents(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    start_date_ms: jni.jlong,
    end_date_ms: jni.jlong,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.read_calendar) catch |err| {
        std.log.warn("craft: getCalendarEvents fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        // The shim asks and rejects in the same breath: the answer arrives at
        // `onRequestPermissionsResult`, which nothing here implements, so the
        // request is what makes a *later* call work rather than this one.
        permissions.request(j, activity, permissions.read_calendar, request_calendar) catch |err| {
            std.log.warn("craft: getCalendarEvents fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };
        events.settle(allocator, calendar.list_reject_global, "\"Permission denied\"") catch |err| return fellThrough("getCalendarEvents", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const now = calendar.currentTimeMillis(j) catch |err| {
        std.log.warn("craft: getCalendarEvents fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    const window = calendar.windowFor(start_date_ms, end_date_ms, now);

    var payload: std.ArrayListUnmanaged(u8) = .empty;
    defer payload.deinit(allocator);
    calendar.queryEvents(j, allocator, activity, window, &payload) catch |err| {
        std.log.warn("craft: getCalendarEvents fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    events.settle(allocator, calendar.list_resolve_global, payload.items) catch |err| return fellThrough("getCalendarEvents", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeCreateCalendarEvent(activity, eventJson)`.
///
/// Returns false — leaving the shim to serve it — for any payload outside the
/// shape `NewCalendarEvent` declares. `org.json` coerces a `startDate` sent as
/// a string and a `title` sent as a number, and the string forms it produces
/// for a `Double` are not something to reproduce from memory. Declining is
/// cheap here because nothing has been sent yet.
fn nativeCreateCalendarEvent(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    event_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.write_calendar) catch |err| {
        std.log.warn("craft: createCalendarEvent fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        permissions.request(j, activity, permissions.write_calendar, request_calendar) catch |err| {
            std.log.warn("craft: createCalendarEvent fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };
        events.settle(allocator, calendar.create_reject_global, "\"Permission denied\"") catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const text = j.stringToUtf8(allocator, event_json) catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);

    // `JSONTokener` is lenient where `std.json` is strict — unquoted keys,
    // single quotes, a trailing comma. Everything strict JSON accepts it
    // accepts too, so the difference only ever sends work back to the shim.
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch
        return jni.JNI_FALSE;
    defer parsed.deinit();

    const start_default = calendar.currentTimeMillis(j) catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);
    const end_default = calendar.currentTimeMillis(j) catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);
    const event = calendar.parseNewEvent(
        parsed.value,
        start_default,
        end_default +% one_hour_ms,
    ) orelse return jni.JNI_FALSE;

    const id = calendar.insertEvent(j, allocator, activity, event) catch |err| {
        // The shim catches here and rejects with the exception's message. The
        // throwable was described to logcat and cleared by `Jni.check` before
        // this point, so the error name is what is left to say.
        calendar.rejectOn(allocator, calendar.create_reject_global, @errorName(err)) catch |inner| undelivered("createCalendarEvent", inner);
        return jni.JNI_TRUE;
    };

    const payload = calendar.jsonString(allocator, id) catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);
    events.settle(allocator, calendar.create_resolve_global, payload) catch |err| return fellThrough("createCalendarEvent", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// The parameters and SQL both actions start from, or null to decline.
///
/// Declining costs nothing here because it happens before any JNI call that
/// could change the database — the shim then runs the whole method, including
/// its own parse.
fn dbCall(
    j: Jni,
    allocator: std.mem.Allocator,
    sql: jni.jstring,
    params_json: jni.jstring,
    parsed: *std.json.Parsed(std.json.Value),
) !?struct { sql: []const u8, args: [][]const u8 } {
    const sql_text = try j.stringToUtf8(allocator, sql);
    const params_text = try j.stringToUtf8(allocator, params_json);

    parsed.* = std.json.parseFromSlice(std.json.Value, allocator, params_text, .{}) catch
        return null;

    const args = (try db.bindArgs(allocator, parsed.value)) orelse return null;
    return .{ .sql = sql_text, .args = args };
}

/// `nativeDbExecute(database, sql, paramsJson)`.
fn nativeDbExecute(
    env: jni.JNIEnv,
    _: jni.jobject,
    database: jni.jobject,
    sql: jni.jstring,
    params_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    var parsed: std.json.Parsed(std.json.Value) = undefined;
    const call = (dbCall(j, allocator, sql, params_json, &parsed) catch |err| return fellThrough("dbExecute", err, jni.JNI_FALSE)) orelse
        return jni.JNI_FALSE;

    const rows_affected = db.execute(j, allocator, database, call.sql, call.args) catch |err| {
        // The shim catches and rejects with the exception's message; the
        // throwable was described to logcat and cleared by `Jni.check` before
        // this point, so the error name is what is left to say.
        calendar.rejectOn(allocator, db.exec_reject_global, @errorName(err)) catch |inner| undelivered("dbExecute", inner);
        return jni.JNI_TRUE;
    };

    const payload = db.renderExecResult(allocator, rows_affected) catch |err| return fellThrough("dbExecute", err, jni.JNI_FALSE);
    events.settle(allocator, db.exec_resolve_global, payload) catch |err| return fellThrough("dbExecute", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeDbQuery(database, sql, paramsJson)`.
fn nativeDbQuery(
    env: jni.JNIEnv,
    _: jni.jobject,
    database: jni.jobject,
    sql: jni.jstring,
    params_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    var parsed: std.json.Parsed(std.json.Value) = undefined;
    const call = (dbCall(j, allocator, sql, params_json, &parsed) catch |err| return fellThrough("dbQuery", err, jni.JNI_FALSE)) orelse
        return jni.JNI_FALSE;

    var payload: std.ArrayListUnmanaged(u8) = .empty;
    defer payload.deinit(allocator);
    db.query(j, allocator, database, call.sql, call.args, &payload) catch |err| {
        calendar.rejectOn(allocator, db.query_reject_global, @errorName(err)) catch |inner| undelivered("dbQuery", inner);
        return jni.JNI_TRUE;
    };

    events.settle(allocator, db.query_resolve_global, payload.items) catch |err| return fellThrough("dbQuery", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeSetSharedItem(activity, key, value, group)`.
fn nativeSetSharedItem(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    key: jni.jstring,
    value: jni.jstring,
    group: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const key_text = j.stringToUtf8(allocator, key) catch |err| return fellThrough("setSharedItem", err, jni.JNI_FALSE);
    const value_text = j.stringToUtf8(allocator, value) catch |err| return fellThrough("setSharedItem", err, jni.JNI_FALSE);
    const group_text = j.stringToUtf8(allocator, group) catch |err| return fellThrough("setSharedItem", err, jni.JNI_FALSE);

    shareditem.set(j, allocator, activity, group_text, key_text, value_text) catch |err| {
        calendar.rejectOn(allocator, shareditem.reject_global, @errorName(err)) catch |inner| undelivered("setSharedItem", inner);
        return jni.JNI_TRUE;
    };

    const payload = shareditem.mutationPayload(allocator, .set, key_text) catch |err| return fellThrough("setSharedItem", err, jni.JNI_FALSE);
    events.settle(allocator, shareditem.resolve_global, payload) catch |err| return fellThrough("setSharedItem", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeGetSharedItem(activity, key, group)`.
///
/// An absent key resolves with `{value: null}` rather than rejecting, which is
/// the shim's answer: a page reading a key it never wrote has done nothing
/// wrong.
fn nativeGetSharedItem(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    key: jni.jstring,
    group: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const key_text = j.stringToUtf8(allocator, key) catch |err| return fellThrough("getSharedItem", err, jni.JNI_FALSE);
    const group_text = j.stringToUtf8(allocator, group) catch |err| return fellThrough("getSharedItem", err, jni.JNI_FALSE);

    const value = shareditem.get(j, allocator, activity, group_text, key_text) catch |err| {
        calendar.rejectOn(allocator, shareditem.reject_global, @errorName(err)) catch |inner| undelivered("getSharedItem", inner);
        return jni.JNI_TRUE;
    };

    const payload = shareditem.valuePayload(allocator, key_text, value) catch |err| return fellThrough("getSharedItem", err, jni.JNI_FALSE);
    events.settle(allocator, shareditem.resolve_global, payload) catch |err| return fellThrough("getSharedItem", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeRemoveSharedItem(activity, key, group)`.
fn nativeRemoveSharedItem(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    key: jni.jstring,
    group: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const key_text = j.stringToUtf8(allocator, key) catch |err| return fellThrough("removeSharedItem", err, jni.JNI_FALSE);
    const group_text = j.stringToUtf8(allocator, group) catch |err| return fellThrough("removeSharedItem", err, jni.JNI_FALSE);

    shareditem.remove(j, allocator, activity, group_text, key_text) catch |err| {
        calendar.rejectOn(allocator, shareditem.reject_global, @errorName(err)) catch |inner| undelivered("removeSharedItem", inner);
        return jni.JNI_TRUE;
    };

    const payload = shareditem.mutationPayload(allocator, .remove, key_text) catch |err| return fellThrough("removeSharedItem", err, jni.JNI_FALSE);
    events.settle(allocator, shareditem.resolve_global, payload) catch |err| return fellThrough("removeSharedItem", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeGetContacts(activity)`.
///
/// Falls through when the query fails. Kotlin wraps its provider reads and
/// rejects the promise, so a permission revocation or provider failure after
/// this hand-back still produces a terminal answer.
fn nativeGetContacts(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.read_contacts) catch |err| {
        std.log.warn("craft: getContacts fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        permissions.request(j, activity, permissions.read_contacts, request_contacts) catch |err| {
            std.log.warn("craft: getContacts fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };
        events.settle(allocator, contacts.reject_global, "\"Permission denied\"") catch |err| return fellThrough("getContacts", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    var payload: std.ArrayListUnmanaged(u8) = .empty;
    defer payload.deinit(allocator);
    contacts.queryContacts(j, allocator, activity, &payload) catch |err| {
        std.log.warn("craft: getContacts fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    events.settle(allocator, contacts.resolve_global, payload.items) catch |err| return fellThrough("getContacts", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeAddContact(activity, contactJson)`.
///
/// Resolves with the new contact's id as a JSON *string*, because the shim
/// interpolated a `Long` into a quoted JavaScript string and the page has
/// always received text.
fn nativeAddContact(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    contact_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.write_contacts) catch |err| {
        std.log.warn("craft: addContact fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        permissions.request(j, activity, permissions.write_contacts, request_contacts) catch |err| {
            std.log.warn("craft: addContact fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };
        events.settle(allocator, contacts.add_reject_global, "\"Permission denied\"") catch |err| return fellThrough("addContact", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const text = j.stringToUtf8(allocator, contact_json) catch |err| return fellThrough("addContact", err, jni.JNI_FALSE);
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch
        return jni.JNI_FALSE;
    defer parsed.deinit();

    const contact = contacts.parseNewContact(parsed.value) orelse return jni.JNI_FALSE;

    const id = contacts.addContact(j, allocator, activity, contact) catch |err| {
        calendar.rejectOn(allocator, contacts.add_reject_global, @errorName(err)) catch |inner| undelivered("addContact", inner);
        return jni.JNI_TRUE;
    };

    var buf: [24]u8 = undefined;
    const digits = std.fmt.bufPrint(&buf, "{d}", .{id}) catch |err| return fellThrough("addContact", err, jni.JNI_FALSE);
    const payload = calendar.jsonString(allocator, digits) catch |err| return fellThrough("addContact", err, jni.JNI_FALSE);
    events.settle(allocator, contacts.add_resolve_global, payload) catch |err| return fellThrough("addContact", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativePickContact(activity)`.
///
/// True means the picker launch was queued. Kotlin checks permission before
/// calling this and routes the Activity result back to its promise decoder.
fn nativePickContact(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    contacts.pickContact(Jni.init(env), activity) catch |err| {
        std.log.warn("craft: pickContact fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeUpdateWidget(activity, action, dataJson)`.
fn nativeUpdateWidget(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    action: jni.jstring,
    data_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, data_json) catch |err| return fellThrough("updateWidget", err, jni.JNI_FALSE);
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch
        return jni.JNI_FALSE;
    defer parsed.deinit();

    const update = widgets.parseUpdate(parsed.value) orelse return jni.JNI_FALSE;
    const action_text = j.stringToUtf8(allocator, action) catch |err| return fellThrough("updateWidget", err, jni.JNI_FALSE);

    widgets.writeUpdate(j, allocator, activity, update) catch |err| {
        calendar.rejectOn(allocator, widgets.reject_global, @errorName(err)) catch |inner| undelivered("updateWidget", inner);
        return jni.JNI_TRUE;
    };
    widgets.broadcast(j, allocator, activity, action_text) catch |err| {
        calendar.rejectOn(allocator, widgets.reject_global, @errorName(err)) catch |inner| undelivered("updateWidget", inner);
        return jni.JNI_TRUE;
    };

    events.settle(allocator, widgets.resolve_global, widgets.updated_result) catch
        return jni.JNI_FALSE;
    return jni.JNI_TRUE;
}

/// `nativeReloadWidgets(activity, action)`.
///
/// A failed native broadcast rejects here. If JNI cannot dispatch the call,
/// Kotlin takes over and applies the same terminal rejection around its own
/// broadcast rather than leaving the widget promise pending.
fn nativeReloadWidgets(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    action: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const action_text = j.stringToUtf8(allocator, action) catch |err| return fellThrough("reloadWidgets", err, jni.JNI_FALSE);

    widgets.broadcast(j, allocator, activity, action_text) catch |err| {
        calendar.rejectOn(allocator, widgets.reject_global, @errorName(err)) catch |inner| undelivered("reloadWidgets", inner);
        return jni.JNI_TRUE;
    };

    events.settle(allocator, widgets.resolve_global, widgets.reloaded_result) catch
        return jni.JNI_FALSE;
    return jni.JNI_TRUE;
}

/// `nativeSetShortcuts(activity, shortcutsJson)`.
fn nativeSetShortcuts(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    shortcuts_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const sdk = shortcuts.sdkInt(j) catch |err| {
        std.log.warn("craft: setShortcuts fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (sdk < shortcuts.n_mr1) {
        const payload = shortcuts.jsonString(allocator, shortcuts.unsupported_message) catch
            return jni.JNI_FALSE;
        events.settle(allocator, shortcuts.reject_global, payload) catch |err| return fellThrough("setShortcuts", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    const text = j.stringToUtf8(allocator, shortcuts_json) catch |err| return fellThrough("setShortcuts", err, jni.JNI_FALSE);
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch
        return jni.JNI_FALSE;
    defer parsed.deinit();

    // `getString` raises where `optString` defaults, so a payload missing a
    // title is a rejection rather than a shape to hand back — and the shim
    // sets nothing at all, including the entries that parsed.
    const list = shortcuts.parseShortcuts(allocator, parsed.value) catch |err| {
        const payload = shortcuts.jsonString(allocator, @errorName(err)) catch
            return jni.JNI_FALSE;
        events.settle(allocator, shortcuts.reject_global, payload) catch |inner| return fellThrough("setShortcuts", inner, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    } orelse return jni.JNI_FALSE;

    shortcuts.set(j, allocator, activity, list) catch |err| {
        const payload = shortcuts.jsonString(allocator, @errorName(err)) catch
            return jni.JNI_FALSE;
        events.settle(allocator, shortcuts.reject_global, payload) catch |inner| return fellThrough("setShortcuts", inner, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    };

    const payload = shortcuts.setPayload(allocator, list.len) catch |err| return fellThrough("setShortcuts", err, jni.JNI_FALSE);
    events.settle(allocator, shortcuts.resolve_global, payload) catch |err| return fellThrough("setShortcuts", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeClearShortcuts(activity)`.
///
/// Resolves `true` below API 25 without touching anything, because that is
/// what the shim does: nothing to clear is the same as having cleared it.
fn nativeClearShortcuts(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const sdk = shortcuts.sdkInt(j) catch |err| {
        std.log.warn("craft: clearShortcuts fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (sdk >= shortcuts.n_mr1) {
        shortcuts.clear(j, activity) catch |err| {
            const payload = shortcuts.jsonString(allocator, @errorName(err)) catch
                return jni.JNI_FALSE;
            events.settle(allocator, shortcuts.reject_global, payload) catch |inner| return fellThrough("clearShortcuts", inner, jni.JNI_FALSE);
            return jni.JNI_TRUE;
        };
    }

    events.settle(allocator, shortcuts.resolve_global, shortcuts.cleared_result) catch |err| return fellThrough("clearShortcuts", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeScheduleNotification(activity, notificationJson)`.
///
/// Serves only the immediate half. A `delay` above zero needs
/// `Handler.postDelayed`, which needs a `Runnable`, which Zig cannot make —
/// so it is handed back *before* the channel is created or the notification
/// built, because the shim does both on that path too and doing them twice
/// would post nothing visible but would still be wrong.
fn nativeScheduleNotification(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    notification_json: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const text = j.stringToUtf8(allocator, notification_json) catch |err| return fellThrough("scheduleNotification", err, jni.JNI_FALSE);

    // `JSONObject(notificationJson)` throwing is the shim's first catch, so a
    // payload this cannot parse goes back rather than being rejected here.
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch
        return jni.JNI_FALSE;
    defer parsed.deinit();

    const default_id = notifications.defaultId(j, allocator) catch |err| return fellThrough("scheduleNotification", err, jni.JNI_FALSE);
    const notification = notifications.parseNotification(parsed.value, default_id) orelse
        return jni.JNI_FALSE;

    if (!notifications.servesImmediately(notification)) return jni.JNI_FALSE;

    notifications.ensureChannel(j, activity) catch |err| {
        calendar.rejectOn(allocator, notifications.schedule_reject_global, @errorName(err)) catch |inner| undelivered("scheduleNotification", inner);
        return jni.JNI_TRUE;
    };

    _ = notifications.post(j, allocator, activity, notification) catch |err| {
        calendar.rejectOn(allocator, notifications.schedule_reject_global, @errorName(err)) catch |inner| undelivered("scheduleNotification", inner);
        return jni.JNI_TRUE;
    };

    // The id, not the hash: the page sent a string and gets the same string
    // back, which is what it needs to cancel with later.
    const payload = calendar.jsonString(allocator, notification.id) catch |err| return fellThrough("scheduleNotification", err, jni.JNI_FALSE);
    events.settle(allocator, notifications.schedule_resolve_global, payload) catch
        return jni.JNI_FALSE;
    return jni.JNI_TRUE;
}

/// `nativeRunTask(activity, token)` — the main thread, arrived at.
///
/// The only native here that is not an action. `CraftNative.runOnMain` posted
/// a `Runnable` that calls this, so by the time it runs the looper is ours and
/// the Activity came back with it rather than being held across the hop.
///
/// Void and silent: there is nothing to answer to. A token that no longer
/// names a task is dropped by `main_thread.run`, which is the case a
/// `Runnable` outliving whatever queued it would otherwise crash on.
fn nativeRunTask(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    token: jni.jlong,
) callconv(.c) void {
    main_thread.run(Jni.init(env), activity, @bitCast(token));
}

/// Release a main-thread task that Kotlin invalidated during Activity teardown.
///
/// The matching Runnable still owns a live token. Taking the slot here keeps a
/// destroyed Activity from receiving work without slowly filling the fixed
/// task table with work that can never run.
fn nativeCancelTask(
    _: jni.JNIEnv,
    _: jni.jobject,
    token: jni.jlong,
) callconv(.c) void {
    main_thread.release(@bitCast(token));
}

/// `nativeLockOrientation(activity, orientation)`.
///
/// True means the work is queued, not that the device has turned — which is
/// what the shim's `return true` after `runOnUiThread` means too.
fn nativeLockOrientation(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    name: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();

    const text = j.stringToUtf8(arena.allocator(), name) catch |err| return fellThrough("lockOrientation", err, jni.JNI_FALSE);

    screen.apply(j, activity, screen.modeFor(text)) catch |err| {
        std.log.warn("craft: lockOrientation fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeUnlockOrientation(activity)`.
fn nativeUnlockOrientation(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    screen.apply(j, activity, .unspecified) catch |err| {
        std.log.warn("craft: unlockOrientation fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeSetKeepAwake(activity, enabled)`.
///
/// Safe to serve where the flashlight pair is not: the shim's block ends
/// `isKeepingAwake = enabled`, and nothing in `CraftBridge.kt` ever reads that
/// field — so the Kotlin body not running leaves nothing stale behind.
fn nativeSetKeepAwake(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    enabled: jni.jboolean,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    screen.keepAwake(j, activity, enabled != jni.JNI_FALSE) catch |err| {
        std.log.warn("craft: setKeepAwake fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeDownloadFile(activity, url, filename)`.
///
/// Resolves with the download id as a JSON *string*, because the shim
/// interpolated its `Long` into a quoted JavaScript string and the page has
/// always received text.
fn nativeDownloadFile(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    url: jni.jstring,
    filename: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const url_text = j.stringToUtf8(allocator, url) catch |err| return fellThrough("downloadFile", err, jni.JNI_FALSE);
    const name_text = j.stringToUtf8(allocator, filename) catch |err| return fellThrough("downloadFile", err, jni.JNI_FALSE);

    const id = files.download(j, allocator, activity, url_text, name_text) catch |err| {
        calendar.rejectOn(allocator, files.download_reject_global, @errorName(err)) catch |inner| undelivered("downloadFile", inner);
        return jni.JNI_TRUE;
    };

    var buf: [24]u8 = undefined;
    const digits = std.fmt.bufPrint(&buf, "{d}", .{id}) catch |err| return fellThrough("downloadFile", err, jni.JNI_FALSE);
    const payload = files.jsonString(allocator, digits) catch |err| return fellThrough("downloadFile", err, jni.JNI_FALSE);
    events.settle(allocator, files.download_resolve_global, payload) catch |err| return fellThrough("downloadFile", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeSaveFile(activity, data, filename)`.
fn nativeSaveFile(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    data: jni.jstring,
    filename: jni.jstring,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const data_text = j.stringToUtf8(allocator, data) catch |err| return fellThrough("saveFile", err, jni.JNI_FALSE);
    const name_text = j.stringToUtf8(allocator, filename) catch |err| return fellThrough("saveFile", err, jni.JNI_FALSE);

    const plan = files.planFor(data_text) catch {
        calendar.rejectOn(allocator, files.save_reject_global, files.malformed_data_url) catch |err| undelivered("saveFile", err);
        return jni.JNI_TRUE;
    };
    const path = files.save(j, allocator, activity, name_text, plan) catch |err| {
        calendar.rejectOn(allocator, files.save_reject_global, @errorName(err)) catch |inner| undelivered("saveFile", inner);
        return jni.JNI_TRUE;
    };

    const payload = files.jsonString(allocator, path) catch |err| return fellThrough("saveFile", err, jni.JNI_FALSE);
    events.settle(allocator, files.save_resolve_global, payload) catch |err| return fellThrough("saveFile", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

fn recordingStoreCall(j: Jni, activity: jni.jobject, method: jni.jstring, options: jni.jstring) !jni.jstring {
    const cls = try j.findClass("com/craft/runtime/CraftLocationRecordingStore");
    const perform = try j.staticMethodId(cls, "perform", "(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;");
    return try j.callStaticObjectMethodA(cls, perform, &.{ .{ .l = activity }, .{ .l = method }, .{ .l = options } });
}

fn nativeRecordingOwnershipVersion(_: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jint {
    return 2;
}

fn nativeRecordingAction(env: jni.JNIEnv, _: jni.jobject, activity: jni.jobject, method: jni.jstring, options: jni.jstring) callconv(.c) jni.jstring {
    return recordingStoreCall(Jni.init(env), activity, method, options) catch |err| return fellThrough("recordingAction", err, @as(jni.jstring, null));
}

fn legacyRecordingStore(j: Jni, activity: jni.jobject, comptime method: [:0]const u8) jni.jstring {
    return legacyRecordingStoreValue(j, activity, method) catch |err| return fellThrough(method, err, @as(jni.jstring, null));
}

fn legacyRecordingStoreValue(j: Jni, activity: jni.jobject, comptime method: [:0]const u8) !jni.jstring {
    const response = try recordingStoreCall(j, activity, try j.newStringUtf(method), try j.newStringUtf("{}"));
    const cls = try j.findClass("org/json/JSONObject");
    const object = try j.newObjectA(cls, try j.methodId(cls, "<init>", "(Ljava/lang/String;)V"), &.{.{ .l = response }});
    const ok = try j.callBooleanMethodA(object, try j.methodId(cls, "getBoolean", "(Ljava/lang/String;)Z"), &.{.{ .l = try j.newStringUtf("ok") }});
    if (!ok) return error.RecordingOperationFailed;
    const value = try j.callObjectMethodA(object, try j.methodId(cls, "get", "(Ljava/lang/String;)Ljava/lang/Object;"), &.{.{ .l = try j.newStringUtf("data") }});
    return try j.callObjectMethod(value, try j.methodId(try j.objectClass(value), "toString", "()Ljava/lang/String;"));
}

/// `nativeGetLocationRecordingState(activity)`.
///
/// Null means "ask the shim". A recording that never started is not null — it
/// is a state object saying so, which is a different answer.
fn nativeGetLocationRecordingState(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "getRecordingState");
}

/// `nativeReadLocationRecording(activity)`.
fn nativeReadLocationRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "readRecording");
}

/// The current state as a Java String, or null if any part of the read
/// declines. Shared by every control, since all four answer with one.
fn recordingStateString(
    j: Jni,
    allocator: std.mem.Allocator,
    activity: jni.jobject,
    include_locations: bool,
) jni.jstring {
    const contents = locationstore.readFile(j, allocator, activity) catch |err| return fellThrough("recordingStateString", err, @as(jni.jstring, null));
    const locations = (locationstore.renderLocations(allocator, contents) catch |err| return fellThrough("recordingStateString", err, @as(jni.jstring, null))) orelse
        return null;
    const state = locationstore.readState(j, allocator, activity, locations.count) catch |err| return fellThrough("recordingStateString", err, @as(jni.jstring, null));

    const json = locationstore.renderStateWith(
        allocator,
        state,
        if (include_locations) locations.json else null,
    ) catch |err| return fellThrough("recordingStateString", err, @as(jni.jstring, null));
    return j.newStringUtf8(allocator, json) catch |err| fellThrough("recordingStateString", err, @as(jni.jstring, null));
}

/// `nativeStartLocationRecording(activity)`.
fn nativeStartLocationRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "startRecording");
}

/// `nativeStopLocationRecording(activity)`.
///
/// The state is read *before* the service is stopped, as the shim reads it —
/// so the array it returns is the recording as it stood at the call.
fn nativeStopLocationRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "stopRecording");
}

/// `nativePauseLocationRecording(activity)`.
fn nativePauseLocationRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "pauseRecording");
}

/// `nativeResumeLocationRecording(activity)`.
///
/// Restarts the service only when a recording is active, as the shim does — a
/// page resuming something it never started should not raise a foreground
/// notification.
fn nativeResumeLocationRecording(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jstring {
    return legacyRecordingStore(Jni.init(env), activity, "resumeRecording");
}

fn startRecordingService(j: Jni, activity: jni.jobject) !void {
    return callHolderVoid(j, "startRecordingService", activity);
}

fn stopRecordingService(j: Jni, activity: jni.jobject) !void {
    return callHolderVoid(j, "stopRecordingService", activity);
}

/// `nativeNetworkChanged(activity)` — a network callback, arrived at.
///
/// Runs on a Binder thread. That is fine and is the reason the reply channel
/// exists in the shape it does: `events.settle` attaches whatever thread it is
/// called on and the Kotlin deliverer hops to the main looper.
///
/// Void and silent. There is no promise waiting on this — the page registered
/// a callback with `onNetworkChange` and every change calls it — so a failure
/// has nowhere to be reported and shows up in `droppedCount` instead.
fn nativeNetworkChanged(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const status = network.read(j, activity) catch |err| return failedWithoutFallback("networkChanged", err);
    const json = network.render(allocator, status) catch |err| return failedWithoutFallback("networkChanged", err);
    events.settle(allocator, network.change_global, json) catch |err| undelivered("networkChanged", err);
}

/// `nativeStartNetworkMonitoring(activity)`.
///
/// The callback object is the holder's, because
/// `ConnectivityManager.NetworkCallback` is an abstract Java class and JNI
/// cannot subclass one. What Zig owns is what happens when it fires.
fn nativeStartNetworkMonitoring(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "startNetworkWatch", activity) catch |err| {
        std.log.warn("craft: startNetworkMonitoring fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeStopNetworkMonitoring(activity)`.
///
/// A false here after a successful start would leave the callback registered:
/// the shim's own `networkCallback` field is null, so its stop finds nothing
/// to unregister. The holder's stop is the only thing that can undo the
/// holder's start, which is why this reports the JNI failure rather than
/// pretending the shim can finish the job.
fn nativeStopNetworkMonitoring(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "stopNetworkWatch", activity) catch |err| {
        std.log.warn("craft: stopNetworkMonitoring failed ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// Call a `(Activity) -> void` static on the holder.
fn callHolderVoid(j: Jni, comptime name: [:0]const u8, activity: jni.jobject) !void {
    try j.pushLocalFrame(8);
    defer _ = j.popLocalFrame(null);

    const holder = try j.findClass(holder_class);
    try j.callStaticVoidMethodA(
        holder,
        try j.staticMethodId(holder, name, "(Landroid/app/Activity;)V"),
        &.{.{ .l = activity }},
    );
}

/// `nativeAppStateEvent(eventName)` — a lifecycle event, arrived at.
///
/// Runs on the main looper, where `ProcessLifecycleOwner` dispatches. Silent:
/// there is no promise waiting, and a page that never registered a callback is
/// the ordinary case rather than an error.
fn nativeAppStateEvent(
    env: jni.JNIEnv,
    _: jni.jobject,
    event_name: jni.jstring,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const name = j.stringToUtf8(allocator, event_name) catch |err| return failedWithoutFallback("appStateEvent", err);

    // Null covers both "this event carries no state" and "it carries the one
    // already held", and the shim announces neither.
    const changed = appstate.apply(name) orelse return;
    appstate.announce(allocator, changed) catch |err| undelivered("appStateEvent", err);
}

/// `nativeStartAppStateMonitoring(activity)`.
///
/// The observer is the holder's — `LifecycleEventObserver` is a Java interface
/// — and adding it twice is a no-op, because `LifecycleRegistry` keys its
/// observers by identity. The shim has the same property for the same reason,
/// so unlike the network watch there is nothing to leak here.
fn nativeStartAppStateMonitoring(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "startAppStateWatch", activity) catch |err| {
        std.log.warn("craft: startAppStateMonitoring fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeStopAppStateMonitoring(activity)`.
fn nativeStopAppStateMonitoring(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "stopAppStateWatch", activity) catch |err| {
        std.log.warn("craft: stopAppStateMonitoring failed ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeGetAppState()`.
///
/// Reads the state Zig now owns. This is why the trio moves together: the
/// Kotlin's `currentAppState` is only written by the observer, so serving the
/// observer without serving this would leave the field frozen at "active"
/// while the real state moved on.
fn nativeGetAppState(env: jni.JNIEnv, _: jni.jobject) callconv(.c) jni.jstring {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();

    return j.newStringUtf8(arena.allocator(), appstate.state().name()) catch |err| fellThrough("getAppState", err, @as(jni.jstring, null));
}

/// `nativeBluetoothDevice(address, name, rssi)` — one scan result.
fn nativeBluetoothDevice(
    env: jni.JNIEnv,
    _: jni.jobject,
    address: jni.jstring,
    name: jni.jstring,
    rssi: jni.jint,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const address_text = j.stringToUtf8(allocator, address) catch |err| return failedWithoutFallback("bluetoothDevice", err);

    // Null is a device advertising no name, which is the common case rather
    // than the edge one — `bluetooth.announce` applies the shim's "Unknown".
    const name_text: ?[]const u8 = if (name == null)
        null
    else
        j.stringToUtf8(allocator, name) catch |err| return failedWithoutFallback("bluetoothDevice", err);

    bluetooth.announce(allocator, address_text, name_text, rssi) catch |err| undelivered("bluetoothDevice", err);
}

/// `nativeStartBluetoothScan(activity)`.
///
/// The holder owns the callback object and returns a status only after it has
/// either called `startScan` or identified why it cannot. Zig then settles the
/// page promise with the corresponding success or rejection. See #185.
fn nativeStartBluetoothScan(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.isGranted(j, activity, permissions.bluetooth_scan) catch |err| {
        std.log.warn("craft: startBluetoothScan fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        // The shim only asks on API 31+, where the permission exists at all;
        // the holder makes that check, because it is the one that knows how to
        // ask without throwing on older releases.
        callHolderVoid(j, "requestBluetoothScanPermission", activity) catch |err| {
            std.log.warn("craft: startBluetoothScan fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };
        calendar.rejectOn(allocator, bluetooth.reject_global, "Permission denied") catch |err| undelivered("startBluetoothScan", err);
        return jni.JNI_TRUE;
    }

    const start_status = callHolderStatus(j, "startBluetoothWatch", activity) catch |err| {
        std.log.warn("craft: startBluetoothScan fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (bluetooth.startError(start_status)) |message| {
        calendar.rejectOn(allocator, bluetooth.reject_global, message) catch |err| return fellThrough("startBluetoothScan", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    events.settle(allocator, bluetooth.resolve_global, "true") catch |err| return fellThrough("startBluetoothScan", err, jni.JNI_FALSE);
    return jni.JNI_TRUE;
}

/// `nativeStopBluetoothScan(activity)`.
///
/// Cannot decline after a successful start, for the reason the network watch
/// cannot: the shim's own `bleScanCallback` is null, so its stop finds nothing
/// to hand to `stopScan`.
fn nativeStopBluetoothScan(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "stopBluetoothWatch", activity) catch |err| {
        std.log.warn("craft: stopBluetoothScan failed ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeMotionSample(isAccelerometer, x, y, z)` — one sensor reading.
///
/// Every sample sends a complete event: the sensor that just reported and the
/// last value the other one gave, which is what the shim does and is why a
/// device with both sensors produces two events per cycle.
fn nativeMotionSample(
    env: jni.JNIEnv,
    _: jni.jobject,
    is_accelerometer: jni.jboolean,
    x: jni.jfloat,
    y: jni.jfloat,
    z: jni.jfloat,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    motion.record(is_accelerometer != jni.JNI_FALSE, .{ x, y, z });

    const acceleration = motion.lastAcceleration();
    const rotation = motion.lastRotation();

    // Formatted by org.json, because these are the numbers a page reads and
    // `Float.toString` is not a format string — see `android_json_number`.
    var printed: [6][]const u8 = undefined;
    inline for (0..3) |i| {
        printed[i] = json_number.fromFloat(j, allocator, acceleration[i]) catch |err| return failedWithoutFallback("motionSample", err);
        printed[i + 3] = json_number.fromFloat(j, allocator, rotation[i]) catch |err| return failedWithoutFallback("motionSample", err);
    }

    motion.announce(
        allocator,
        .{ printed[0], printed[1], printed[2] },
        .{ printed[3], printed[4], printed[5] },
    ) catch |err| undelivered("motionSample", err);
}

/// `nativeStartMotionUpdates(activity, intervalMs)`.
///
/// The delay constant is read here and handed across, so the shim's `when`
/// stays a Zig decision while the field it names stays the platform's number.
fn nativeStartMotionUpdates(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
    interval_ms: jni.jint,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    const delay = sensorDelay(j, motion.delayFor(interval_ms)) catch |err| {
        std.log.warn("craft: startMotionUpdates fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    // The shim builds a new listener object, whose lastAccel and lastGyro
    // start null — so a restart forgets what the last one saw.
    motion.reset();

    callHolderInt(j, "startMotionWatch", activity, delay) catch |err| {
        std.log.warn("craft: startMotionUpdates fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `nativeStopMotionUpdates(activity)`.
fn nativeStopMotionUpdates(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);

    callHolderVoid(j, "stopMotionWatch", activity) catch |err| {
        std.log.warn("craft: stopMotionUpdates failed ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

/// `SensorManager.<field>`.
fn sensorDelay(j: Jni, delay: motion.Delay) !jni.jint {
    try j.pushLocalFrame(4);
    defer _ = j.popLocalFrame(null);

    const manager_cls = try j.findClass("android/hardware/SensorManager");
    return j.staticIntField(manager_cls, try j.staticFieldId(manager_cls, delay.field(), "I"));
}

/// Call an `(Activity, int) -> void` static on the holder.
fn callHolderInt(j: Jni, comptime name: [:0]const u8, activity: jni.jobject, value: jni.jint) !void {
    try j.pushLocalFrame(8);
    defer _ = j.popLocalFrame(null);

    const holder = try j.findClass(holder_class);
    try j.callStaticVoidMethodA(
        holder,
        try j.staticMethodId(holder, name, "(Landroid/app/Activity;I)V"),
        &.{ .{ .l = activity }, .{ .i = value } },
    );
}

/// Call an `(Activity) -> int` static on the holder.
fn callHolderStatus(j: Jni, comptime name: [:0]const u8, activity: jni.jobject) !jni.jint {
    try j.pushLocalFrame(8);
    defer _ = j.popLocalFrame(null);

    const holder = try j.findClass(holder_class);
    return j.callStaticIntMethodA(
        holder,
        try j.staticMethodId(holder, name, "(Landroid/app/Activity;)I"),
        &.{.{ .l = activity }},
    );
}

/// `nativeLocationResult(...)` — a fix, from either the cached or fresh path.
///
/// Every value arrives as a `double`, including the three the framework types
/// as `float`: the shim writes them with `put(name, value)`, and the overload
/// Kotlin picks is `put(String, double)` because widening beats boxing. So
/// they print as doubles, and the holder widens them for the same reason.
fn nativeLocationResult(
    env: jni.JNIEnv,
    _: jni.jobject,
    latitude: jni.jdouble,
    longitude: jni.jdouble,
    accuracy: jni.jdouble,
    altitude: jni.jdouble,
    speed: jni.jdouble,
    bearing: jni.jdouble,
    time: jni.jlong,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    var timestamp: [24]u8 = undefined;
    const printed: position.Printed = .{
        .latitude = json_number.fromDouble(j, allocator, latitude) catch |err| return failedWithoutFallback("locationResult", err),
        .longitude = json_number.fromDouble(j, allocator, longitude) catch |err| return failedWithoutFallback("locationResult", err),
        .accuracy = json_number.fromDouble(j, allocator, accuracy) catch |err| return failedWithoutFallback("locationResult", err),
        .altitude = json_number.fromDouble(j, allocator, altitude) catch |err| return failedWithoutFallback("locationResult", err),
        .speed = json_number.fromDouble(j, allocator, speed) catch |err| return failedWithoutFallback("locationResult", err),
        .heading = json_number.fromDouble(j, allocator, bearing) catch |err| return failedWithoutFallback("locationResult", err),
        // A long, not a double: `put(String, long)` boxes a Long, and
        // `numberToString` prints one with `Long.toString` — which needs no
        // JNI call, because there is no float format to reproduce.
        .timestamp = std.fmt.bufPrint(&timestamp, "{d}", .{time}) catch |err| return failedWithoutFallback("locationResult", err),
    };

    const json = position.renderPosition(allocator, printed) catch |err| return failedWithoutFallback("locationResult", err);
    events.settle(allocator, position.resolve_global, json) catch |err| undelivered("locationResult", err);
}

/// `nativeLocationFailed(message)` — the failure listener.
fn nativeLocationFailed(
    env: jni.JNIEnv,
    _: jni.jobject,
    message: jni.jstring,
) callconv(.c) void {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    // `${jsQuote(e.message)}` — a null message reaches the page as the four
    // characters "null", which is what `Any?.toString()` produced there.
    const text: []const u8 = if (message == null)
        "null"
    else
        j.stringToUtf8(allocator, message) catch |err| return failedWithoutFallback("locationFailed", err);

    const json = position.renderRejection(allocator, position.code_client_failure, text) catch |err| return failedWithoutFallback("locationFailed", err);
    events.settle(allocator, position.reject_global, json) catch |err| undelivered("locationFailed", err);
}

/// `nativeGetCurrentPosition(activity)`.
fn nativeGetCurrentPosition(
    env: jni.JNIEnv,
    _: jni.jobject,
    activity: jni.jobject,
) callconv(.c) jni.jboolean {
    const j = Jni.init(env);
    var arena = std.heap.ArenaAllocator.init(backing);
    defer arena.deinit();
    const allocator = arena.allocator();

    const granted = permissions.hasForegroundLocation(j, activity) catch |err| {
        std.log.warn("craft: getCurrentPosition fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };

    if (!granted) {
        // The shim asks for both the fine and the coarse permission, so the
        // holder does too. Either grant is usable; this path means neither is
        // currently available.
        callHolderVoid(j, "requestLocationPermissions", activity) catch |err| {
            std.log.warn("craft: getCurrentPosition fell through to the shim ({s})", .{@errorName(err)});
            return jni.JNI_FALSE;
        };

        const json = position.renderRejection(
            allocator,
            position.code_permission_denied,
            position.permission_denied_message,
        ) catch |err| return fellThrough("getCurrentPosition", err, jni.JNI_FALSE);
        events.settle(allocator, position.reject_global, json) catch |err| return fellThrough("getCurrentPosition", err, jni.JNI_FALSE);
        return jni.JNI_TRUE;
    }

    callHolderVoid(j, "requestCurrentPosition", activity) catch |err| {
        std.log.warn("craft: getCurrentPosition fell through to the shim ({s})", .{@errorName(err)});
        return jni.JNI_FALSE;
    };
    return jni.JNI_TRUE;
}

// =============================================================================
// Tests
// =============================================================================

const testing = std.testing;

// --- A fake JVM, enough to drive the whole load path ----------------------
//
// `JNI_OnLoad` is handed a JavaVM and has to reach a JNIEnv, a class and
// RegisterNatives before it has bound anything. All three are table entries,
// so all three can be Zig functions.

var fake_env_table: jni.JNINativeInterface = undefined;
var fake_env_ptr: *const jni.JNINativeInterface = undefined;
var fake_class_storage: u8 = 0;
var fake_registered_count: jni.jint = -1;
var fake_register_result: jni.jint = jni.JNI_OK;
var fake_find_class_succeeds = true;
var fake_get_env_succeeds = true;

fn fakeGetEnv(_: jni.JavaVM, out: *?*anyopaque, _: jni.jint) callconv(.c) jni.jint {
    if (!fake_get_env_succeeds) return jni.JNI_EDETACHED;
    out.* = @ptrCast(@constCast(&fake_env_ptr));
    return jni.JNI_OK;
}

fn fakeFindClass(_: jni.JNIEnv, _: [*:0]const u8) callconv(.c) jni.jclass {
    if (!fake_find_class_succeeds) return null;
    return @ptrCast(&fake_class_storage);
}

fn fakeExceptionOccurred(_: jni.JNIEnv) callconv(.c) jni.jobject {
    return null;
}

fn fakeRegisterNatives(
    _: jni.JNIEnv,
    _: jni.jclass,
    _: [*]const jni.JNINativeMethod,
    count: jni.jint,
) callconv(.c) jni.jint {
    fake_registered_count = count;
    return fake_register_result;
}

fn fakeVm() jni.JNIInvokeInterface {
    var invoke = std.mem.zeroes(jni.JNIInvokeInterface);
    invoke.GetEnv = @ptrCast(&fakeGetEnv);

    fake_env_table = std.mem.zeroes(jni.JNINativeInterface);
    fake_env_table.FindClass = @ptrCast(&fakeFindClass);
    fake_env_table.ExceptionOccurred = @ptrCast(&fakeExceptionOccurred);
    fake_env_table.RegisterNatives = @ptrCast(&fakeRegisterNatives);
    fake_env_ptr = &fake_env_table;

    fake_registered_count = -1;
    fake_register_result = jni.JNI_OK;
    fake_find_class_succeeds = true;
    fake_get_env_succeeds = true;
    return invoke;
}

test "the load path finds the holder and binds every native to it" {
    var invoke = fakeVm();
    const ptr: *const jni.JNIInvokeInterface = &invoke;

    try testing.expectEqual(LoadOutcome.registered, bindNatives(&ptr));

    // Every declared method was handed to RegisterNatives in one call — a
    // partial registration would leave some actions bound and others throwing
    // UnsatisfiedLinkError at their first use.
    try testing.expectEqual(@as(jni.jint, @intCast(natives.len)), fake_registered_count);
}

test "each way the load can fail is reported as itself" {
    // These are the three states an app can actually be in, and telling them
    // apart is the difference between a one-line log and an afternoon: no
    // runtime linked, a stale Kotlin holder, a descriptor that stopped
    // matching.
    var invoke = fakeVm();
    const ptr: *const jni.JNIInvokeInterface = &invoke;

    fake_get_env_succeeds = false;
    try testing.expectEqual(LoadOutcome.no_env, bindNatives(&ptr));

    fake_get_env_succeeds = true;
    fake_find_class_succeeds = false;
    try testing.expectEqual(LoadOutcome.class_not_found, bindNatives(&ptr));

    fake_find_class_succeeds = true;
    fake_register_result = -1;
    try testing.expectEqual(LoadOutcome.register_failed, bindNatives(&ptr));
}

test "JNI_OnLoad asks for the version Android actually provides, and captures the VM" {
    // Returning a version ART does not offer fails the whole library load, and
    // surfaces as an UnsatisfiedLinkError with no useful cause.
    var invoke = fakeVm();
    const ptr: *const jni.JNIInvokeInterface = &invoke;
    try testing.expectEqual(jni.JNI_VERSION_1_6, JNI_OnLoad(&ptr, null));

    // The VM is the one handle that may be cached across threads, and a later
    // callback on a framework thread has nothing else to ask for its env.
    try testing.expect(vm() != null);
    java_vm = null;
}

test "registered natives have unique names and the fixed Kotlin holder" {
    // The host-neutral renderer contract compares every name and descriptor
    // against CraftNative.kt. Keep registration invariants here without a
    // count that becomes stale whenever a native capability is added.
    for (natives, 0..) |native, index| {
        const name = std.mem.span(native.name);
        try testing.expect(name.len > 0);
        for (natives[0..index]) |previous| {
            try testing.expect(!std.mem.eql(u8, name, std.mem.span(previous.name)));
        }
    }
    try testing.expectEqualStrings("nativeGetDeviceInfo", std.mem.span(natives[0].name));

    // And the class they bind to is the fixed one, not the templated bridge.
    // A `{{` here would mean the library had been made app-specific.
    try testing.expectEqualStrings("com/craft/runtime/CraftNative", holder_class);
    try testing.expect(std.mem.indexOf(u8, holder_class, "{") == null);
    try testing.expectEqualStrings(
        "(Landroid/app/Activity;)Ljava/lang/String;",
        std.mem.span(natives[0].signature),
    );

    const restore = for (natives) |native| {
        if (std.mem.eql(u8, std.mem.span(native.name), "nativeRestorePurchases")) break native;
    } else return error.TestExpectedEqual;
    try testing.expectEqualStrings(
        "(Landroid/app/Activity;)Z",
        std.mem.span(restore.signature),
    );

    // `CraftNative.nativeDispatchDeepLink(url: String, initial: Boolean)`. A
    // descriptor that disagrees fails RegisterNatives for all of them, which
    // only the emulator's runtime leg would show.
    const deep_link = for (natives) |native| {
        if (std.mem.eql(u8, std.mem.span(native.name), "nativeDispatchDeepLink")) break native;
    } else return error.TestExpectedEqual;
    try testing.expectEqualStrings(
        "(Ljava/lang/String;Z)Z",
        std.mem.span(deep_link.signature),
    );
}

test "the JavaVM table puts GetEnv where the header does" {
    try testing.expectEqual(@as(usize, 3), @offsetOf(jni.JNIInvokeInterface, "DestroyJavaVM") / @sizeOf(jni.JniFn));
    try testing.expectEqual(@as(usize, 4), @offsetOf(jni.JNIInvokeInterface, "AttachCurrentThread") / @sizeOf(jni.JniFn));
    try testing.expectEqual(@as(usize, 6), @offsetOf(jni.JNIInvokeInterface, "GetEnv") / @sizeOf(jni.JniFn));
    try testing.expectEqual(@as(usize, 8 * @sizeOf(jni.JniFn)), @sizeOf(jni.JNIInvokeInterface));
}

test "a JNINativeMethod is three pointers, in the header's order" {
    // RegisterNatives reads this array by offset like everything else in JNI.
    try testing.expectEqual(@as(usize, 0), @offsetOf(jni.JNINativeMethod, "name"));
    try testing.expectEqual(@as(usize, @sizeOf(usize)), @offsetOf(jni.JNINativeMethod, "signature"));
    try testing.expectEqual(@as(usize, 2 * @sizeOf(usize)), @offsetOf(jni.JNINativeMethod, "fnPtr"));
}
