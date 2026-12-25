const std = @import("std");
const desktop_capabilities = @import("src/desktop_capabilities.zig");
const js_minify = @import("src/js_minify.zig");

// One distribution choice applies to every executable and host-test module.
var private_apis_enabled: bool = true;
// Vendored SQLite amalgamation is opt-in for desktop binaries (iOS & DB tests
// always compile it explicitly), saving ~1-1.5 MB and avoiding 8.9 MB C builds
// on desktop CLI targets that never call SQLite.
var sqlite_enabled: bool = false;
var desktop_bridges_mask: u64 = desktop_capabilities.all_mask;
const MinifiedJsFiles = struct {
    bridge: std.Build.LazyPath,
    window_chrome: std.Build.LazyPath,
    native_ui: std.Build.LazyPath,
    gestures: std.Build.LazyPath,
    desktop: std.Build.LazyPath,
};
var minified_js_files: ?MinifiedJsFiles = null;

fn addMinifiedJsImports(module: *std.Build.Module) void {
    const files = minified_js_files orelse return;
    module.addAnonymousImport("craft_bridge_js", .{ .root_source_file = files.bridge });
    module.addAnonymousImport("craft_window_chrome_js", .{ .root_source_file = files.window_chrome });
    module.addAnonymousImport("craft_native_ui_js", .{ .root_source_file = files.native_ui });
    module.addAnonymousImport("craft_gestures_js", .{ .root_source_file = files.gestures });
    module.addAnonymousImport("craft_desktop_js", .{ .root_source_file = files.desktop });
}

const sqlite_c_flags: []const []const u8 = &.{
    "-ffunction-sections",
    "-fdata-sections",
    "-fvisibility=hidden",
    "-DSQLITE_THREADSAFE=1",
    "-DSQLITE_ENABLE_FTS5",
    "-DSQLITE_ENABLE_JSON1",
    "-DSQLITE_DQS=0",
    "-DSQLITE_DEFAULT_MEMSTATUS=0",
    "-DSQLITE_OMIT_DEPRECATED",
    "-DSQLITE_OMIT_LOAD_EXTENSION",
};

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const desktop_host = b.option(bool, "desktop-host", "Link Craft desktop window/WebView hosting; disable for caller-owned native surfaces") orelse true;
    // Zig renamed these tags during the 0.17 development cycle. Craft's
    // pinned CI compiler uses `.debug` / `.small`, while newer snapshots use
    // `.Debug` / `.ReleaseSmall`; tag-name comparisons keep both buildable.
    const optimize_name = @tagName(optimize);
    const debug_build = std.ascii.eqlIgnoreCase(optimize_name, "debug");
    const small_build = std.ascii.eqlIgnoreCase(optimize_name, "small") or
        std.ascii.eqlIgnoreCase(optimize_name, "releasesmall");

    // macOS SDK path for cross-compilation — use -Dmacos-sdk instead of --sysroot
    // to avoid Zig bug where --sysroot breaks @cImport (ziglang/zig#22704, #25010)
    const macos_sdk = b.option([]const u8, "macos-sdk", "macOS SDK path for cross-compilation");

    // The Android NDK, needed by the JNI library and nothing else. An explicit
    // path rather than a read of ANDROID_NDK_HOME, matching -Dmacos-sdk: the
    // caller passes "$ANDROID_NDK_HOME" when that is what they mean, and a
    // build that depends on an environment variable is a build that behaves
    // differently in two shells for reasons neither of them shows.
    //
    // It stopped being optional because without bionic the library builds,
    // ships, and then fails to load — std references getauxval and
    // __tls_get_addr, both of which live there, and Zig answers "unable to
    // provide libc" for an android target. The failure was a silent fallback
    // to the Kotlin shim, which is the quietest of the three outcomes.
    const android_ndk = b.option([]const u8, "android-ndk", "Android NDK root, required by build-android");

    // SDK headers are needed only for this independent ABI check. Runtime
    // Native surface calls can use these private declarations without SDK
    // headers being installed in the consuming application.
    const vulkan_abi_step = b.step("test:vulkan-abi", "Check the private Vulkan ABI against Khronos SDK headers");
    if (b.option([]const u8, "vulkan-headers", "Vulkan-Headers include directory, required by test:vulkan-abi")) |headers| {
        const abi_tests = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path("test/vulkan_api_abi_test.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "vulkan_api", .module = b.createModule(.{ .root_source_file = b.path("src/vulkan_api.zig"), .target = target, .optimize = optimize }) },
            },
        }) });
        abi_tests.root_module.addIncludePath(.{ .cwd_relative = headers });
        abi_tests.root_module.addCSourceFile(.{ .file = b.path("test/vulkan_api_probe.cpp"), .flags = &.{ "-std=c++17", "-fno-exceptions", "-fno-rtti" } });
        const run_abi_tests = b.addRunArtifact(abi_tests);
        vulkan_abi_step.dependOn(&run_abi_tests.step);
        const compile_abi_step = b.step("check:vulkan-abi", "Compile Vulkan ABI checks for a target without executing it");
        compile_abi_step.dependOn(&abi_tests.step);
    } else {
        vulkan_abi_step.dependOn(&b.addFail("test:vulkan-abi requires -Dvulkan-headers=/absolute/path/to/Vulkan-Headers/include").step);
    }

    // Set when the opt-in JavaScript tests are wired up, so `test` can include
    // them without the declaration being scoped inside the `if`.
    var js_test_run: ?*std.Build.Step.Run = null;

    // Version from -Dversion= flag or default
    const version_option = b.option([]const u8, "version", "Version string (from package.json)") orelse "0.0.0";

    // Create build options module for version
    const build_options = b.addOptions();
    build_options.addOption([]const u8, "version", version_option);
    private_apis_enabled = b.option(bool, "private-apis", "Include private platform APIs (disable for App Store distribution)") orelse true;
    build_options.addOption(bool, "private_apis", private_apis_enabled);
    sqlite_enabled = b.option(bool, "sqlite", "Compile vendored SQLite amalgamation into desktop targets (default false)") orelse false;
    const debug_logs = b.option(bool, "debug-logs", "Retain std.log.debug calls in release builds (default false for ReleaseSmall)") orelse !small_build;
    build_options.addOption(bool, "debug_logs", debug_logs);
    const bridges_option = b.option([]const u8, "bridges", "Desktop bridges compiled into binary: all (default), core, or comma-separated namespaces") orelse "all";
    desktop_bridges_mask = if (std.ascii.eqlIgnoreCase(bridges_option, "all"))
        desktop_capabilities.all_mask
    else if (std.ascii.eqlIgnoreCase(bridges_option, "core") or std.ascii.eqlIgnoreCase(bridges_option, "none"))
        desktop_capabilities.core_only_mask
    else
        (desktop_capabilities.Policy.parseCsv(bridges_option) catch
            @panic("Invalid -Dbridges: use all, core, or comma-separated desktop capability names")).allowed;
    build_options.addOption(u64, "desktop_bridges_mask", desktop_bridges_mask);
    const minified_bridge_js = js_minify.minify(b.allocator, @embedFile("src/js/craft-bridge.js")) catch
        @panic("Failed to minify src/js/craft-bridge.js");
    const minified_window_chrome_js = js_minify.minify(b.allocator, @embedFile("src/js/craft-window-chrome.js")) catch
        @panic("Failed to minify src/js/craft-window-chrome.js");
    const minified_native_ui_js = js_minify.minify(b.allocator, @embedFile("src/js/craft-native-ui.js")) catch
        @panic("Failed to minify src/js/craft-native-ui.js");
    const minified_gestures_js = js_minify.minify(b.allocator, @embedFile("src/js/craft-gestures.js")) catch
        @panic("Failed to minify src/js/craft-gestures.js");
    const minified_desktop_js = js_minify.minify(b.allocator, @embedFile("src/js/craft-desktop.js")) catch
        @panic("Failed to minify src/js/craft-desktop.js");
    const bridge_js_wf = b.addWriteFiles();
    minified_js_files = .{
        .bridge = bridge_js_wf.add("craft-bridge.min.js", minified_bridge_js),
        .window_chrome = bridge_js_wf.add("craft-window-chrome.min.js", minified_window_chrome_js),
        .native_ui = bridge_js_wf.add("craft-native-ui.min.js", minified_native_ui_js),
        .gestures = bridge_js_wf.add("craft-gestures.min.js", minified_gestures_js),
        .desktop = bridge_js_wf.add("craft-desktop.min.js", minified_desktop_js),
    };
    const lto_option = b.option(bool, "lto", "Enable LTO for release builds (default true for non-macOS ReleaseSmall)") orelse (small_build and target.result.os.tag != .macos);

    // Craft's own JavaScript runtime, distinct from the page's: the page runs
    // on WebKit's JSC inside the WebContent process, which craft does not own.
    // This is for everything else — a tray handler, a scheduled task, a script
    // handed to the CLI — which previously had to create a whole WKWebView to
    // run, and in a menubar-only app could not run at all.
    //
    // On by default: zig-js is first-party, so craft's own JavaScript runs on
    // an engine we own rather than on whatever the platform ships.
    //
    // `-Djs-runtime=false` opts out, and is not decoration — it costs 6.5MB of
    // binary (1.15MB to 7.66MB, ReleaseFast), which matters for a menubar
    // utility that never evaluates anything. The null backend then reports its
    // own absence rather than pretending.
    const js_runtime_enabled = b.option(
        bool,
        "js-runtime",
        "Craft's first-party JavaScript runtime on zig-js (default true; false saves ~6.5MB)",
    ) orelse true;

    build_options.addOption(bool, "js_runtime", js_runtime_enabled);

    const js_backend_module = blk: {
        if (js_runtime_enabled) {
            const js_dep = b.dependency("zig_js", .{ .target = target, .optimize = optimize });
            break :blk b.createModule(.{
                .root_source_file = b.path("src/js_backend_zigjs.zig"),
                .target = target,
                .optimize = optimize,
                .imports = &.{.{ .name = "js", .module = js_dep.module("js") }},
            });
        }
        break :blk b.createModule(.{
            .root_source_file = b.path("src/js_backend_null.zig"),
            .target = target,
            .optimize = optimize,
        });
    };

    const host_fixture = b.addExecutable(.{
        .name = "craft-js-hosting-test",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/js_host_test.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{.{ .name = "js_backend", .module = js_backend_module }},
        }),
    });
    const run_host_fixture = b.addRunArtifact(host_fixture);
    const host_fixture_step = b.step("test-js-hosting", "Exercise persistent typed JavaScript hosting through Craft's public API");
    host_fixture_step.dependOn(&run_host_fixture.step);

    // Create the craft module. Each executable supplies build_options directly
    // so there is no duplicate module ownership.
    const craft_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .imports = &.{
            .{ .name = "js_backend", .module = js_backend_module },
        },
    });
    // Add vendored SQLite include path for any C compilation units.
    craft_module.addIncludePath(b.path("vendor/sqlite"));
    addMinifiedJsImports(craft_module);
    // Metal/QuartzCore live on `public_craft_module` and native graphics tests
    // only, so the standalone desktop WebView CLI (`craft_exe`) does not link
    // unused graphics frameworks at dyld launch time.

    // The exported module has the consumer's selected target and owns its
    // native dependencies. Internal fixtures below reuse a target-inheriting
    // module across distinct artifacts, including cross-platform slices.
    const public_craft_module = b.addModule("craft", .{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "js_backend", .module = js_backend_module }},
    });
    linkPlatformLibrariesMode(b, public_craft_module, target.result.os.tag, macos_sdk, desktop_host);
    if (target.result.os.tag == .macos or target.result.os.tag == .ios) {
        public_craft_module.linkFramework("Metal", .{});
        public_craft_module.linkFramework("QuartzCore", .{});
    }

    // Demo executable - simple hardcoded example
    const exe = b.addExecutable(.{
        .name = "craft-demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/demo.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });

    // Add system libraries based on platform
    const target_os = target.result.os.tag;
    linkPlatformLibraries(b, exe.root_module, target_os, macos_sdk);

    // Deliberately not installed. `zig-out/bin` is what the release packager
    // zips, whole and unfiltered, so anything installed here ships to users —
    // and the demo was riding along in every archive, unsigned on macOS next
    // to a notarized `craft`, because the signing loop names only `craft`.
    // `zig build run-demo` still builds and runs it; it just does not end up
    // in the install prefix.
    const run_cmd = b.addRunArtifact(exe);

    const run_step = b.step("run-demo", "Run the demo app");
    run_step.dependOn(&run_cmd.step);

    // Main CLI executable - full-featured command-line interface
    const craft_exe = b.addExecutable(.{
        .name = "craft",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/minimal.zig"),
            .target = target,
            .optimize = optimize,
            // WebKit-only apps still use background native operations and
            // permission callbacks. Removing the separate JS interpreter
            // does not make the application single-threaded.
            .single_threaded = false,
            .strip = if (!debug_build) true else null,
            // Never `.none` on Windows. The x64 ABI requires unwind data for
            // non-leaf functions, and zig passes this module option down into
            // the mingw-w64 CRT it builds for the target — where crtexe.c's
            // inline `.seh_handler` has no active `.seh_proc` frame to attach
            // to and the cross-compile dies on ".seh_ directive must appear
            // within an active frame". The release workflow cross-compiles
            // x86_64-windows from Linux, so this is the difference between a
            // release happening and not.
            .unwind_tables = if (!debug_build and target_os != .windows) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });
    if (!debug_build) {
        craft_exe.link_gc_sections = true;
        if (lto_option) {
            craft_exe.use_lld = true;
            craft_exe.lto = .full;
        }
    }

    linkPlatformLibraries(b, craft_exe.root_module, target_os, macos_sdk);
    // Version 6 common controls, for the task dialog behind craft.dialog.
    if (target_os == .windows) craft_exe.win32_manifest = b.path("src/windows/craft.manifest");
    b.installArtifact(craft_exe);

    const run_craft_cmd = b.addRunArtifact(craft_exe);
    run_craft_cmd.step.dependOn(b.getInstallStep());

    const run_craft_step = b.step("run", "Run the craft CLI");
    run_craft_step.dependOn(&run_craft_cmd.step);

    // Tests
    const lib_unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });

    // Link platform libraries for tests (needed for ObjC symbols etc.)
    linkPlatformLibraries(b, lib_unit_tests.root_module, target_os, macos_sdk);

    const run_lib_unit_tests = b.addRunArtifact(lib_unit_tests);

    const public_webkit_step = b.step("test:webkit-public", "Verify native WebKit rendering and distribution API boundaries");
    if (target_os == .macos) {
        const public_webkit_test = b.addExecutable(.{
            .name = "craft-public-webkit-test",
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/webkit_preferences_test.zig"),
                .target = target,
                .optimize = optimize,
                .imports = &.{
                    .{ .name = "js_backend", .module = js_backend_module },
                    .{ .name = "build_options", .module = build_options.createModule() },
                },
            }),
        });
        public_webkit_test.root_module.addCSourceFile(.{
            .file = b.path("src/webkit_preferences_test.m"),
            .flags = &.{ "-fobjc-arc", "-fblocks" },
        });
        linkPlatformLibraries(b, public_webkit_test.root_module, target_os, macos_sdk);
        const run_webkit = b.addRunArtifact(public_webkit_test);
        const run_capture = b.addRunArtifact(public_webkit_test);
        run_capture.addArg("--capture");
        b.step("test:webview-capture", "Verify macOS webview region capture").dependOn(&run_capture.step);
        const run_http_tray = b.addRunArtifact(public_webkit_test);
        run_http_tray.addArg("--tray-http");
        // AppKit caches menu-tracking windows and process-wide focus state.
        // Use a fresh process for HTTP/menu tracking, serialized with the
        // activation suite so the two GUI tests cannot steal each other's focus.
        run_http_tray.step.dependOn(&run_webkit.step);
        public_webkit_step.dependOn(&run_http_tray.step);
    } else {
        public_webkit_step.dependOn(&b.addFail("test:webkit-public requires macOS").step);
    }

    // Individual test files with proper imports
    // Create module for each source file
    const api_module = b.createModule(.{
        .root_source_file = b.path("src/api.zig"),
    });

    const mobile_module = b.createModule(.{
        .root_source_file = b.path("src/mobile.zig"),
    });

    const native_layout_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/native_layout.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_native_layout_tests = b.addRunArtifact(native_layout_tests);
    const native_layout_step = b.step("test-native-layout", "Run the host-neutral native layout tests, including input sanitization");
    native_layout_step.dependOn(&run_native_layout_tests.step);

    // Rooted at `src/ios.zig`, which reaches `src/mobile.zig` through its own
    // relative import — so this module owns both files and must not be mixed
    // with `mobile_module` in one compilation.
    const ios_module = b.createModule(.{
        .root_source_file = b.path("src/ios.zig"),
    });
    addMinifiedJsImports(ios_module);

    const menubar_module = b.createModule(.{
        .root_source_file = b.path("src/menubar.zig"),
    });

    const components_module = b.createModule(.{
        .root_source_file = b.path("src/components.zig"),
    });

    const gpu_module = b.createModule(.{
        .root_source_file = b.path("src/gpu.zig"),
    });

    const system_module = b.createModule(.{
        .root_source_file = b.path("src/system.zig"),
    });

    const profiler_module = b.createModule(.{
        .root_source_file = b.path("src/profiler.zig"),
    });

    const memory_module = b.createModule(.{
        .root_source_file = b.path("src/memory.zig"),
    });

    const lifecycle_module = b.createModule(.{
        .root_source_file = b.path("src/lifecycle.zig"),
    });

    const shortcuts_module = b.createModule(.{
        .root_source_file = b.path("src/shortcuts.zig"),
    });

    const hotreload_module = b.createModule(.{
        .root_source_file = b.path("src/hotreload.zig"),
    });

    const async_module = b.createModule(.{
        .root_source_file = b.path("src/async.zig"),
    });

    const events_module = b.createModule(.{
        .root_source_file = b.path("src/events.zig"),
    });

    const bridge_module = b.createModule(.{
        .root_source_file = b.path("src/bridge.zig"),
    });

    const devmode_module = b.createModule(.{
        .root_source_file = b.path("src/devmode.zig"),
    });

    const renderer_module = b.createModule(.{
        .root_source_file = b.path("src/renderer.zig"),
    });
    const graphics_module = b.createModule(.{
        .root_source_file = b.path("src/graphics.zig"),
    });

    const log_module = b.createModule(.{
        .root_source_file = b.path("src/log.zig"),
    });

    const theme_module = b.createModule(.{
        .root_source_file = b.path("src/theme.zig"),
    });

    const animation_module = b.createModule(.{
        .root_source_file = b.path("src/animation.zig"),
    });

    const cli_module = b.createModule(.{
        .root_source_file = b.path("src/cli.zig"),
        .imports = &.{
            .{ .name = "build_options", .module = build_options.createModule() },
        },
    });

    const native_sidebar_bootstrap_module = b.createModule(.{
        .root_source_file = b.path("src/native_sidebar_bootstrap.zig"),
    });

    const javascript_module = b.createModule(.{
        .root_source_file = b.path("src/javascript.zig"),
    });

    const config_module = b.createModule(.{
        .root_source_file = b.path("src/config.zig"),
    });

    const ipc_module = b.createModule(.{
        .root_source_file = b.path("src/ipc.zig"),
    });

    const benchmark_module = b.createModule(.{
        .root_source_file = b.path("src/benchmark.zig"),
    });

    const tray_module = b.createModule(.{
        .root_source_file = b.path("src/tray.zig"),
    });
    addMinifiedJsImports(tray_module);

    // Note: database_module available for imports that need SQLite access
    _ = b.createModule(.{
        .root_source_file = b.path("src/database.zig"),
    });

    const api_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/api_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/api.zig", .module = api_module },
            },
        }),
    });

    const mobile_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/mobile_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/mobile.zig", .module = mobile_module },
            },
        }),
    });

    // The iOS surface gate. Rooted at `src/ios.zig` rather than sharing
    // `mobile_module`, because a file may belong to only one module per
    // compilation and `ios.zig` reaches `mobile.zig` through a relative
    // import of its own. The `mobile.iOS` half of the gate therefore lives in
    // `test/mobile_test.zig`, which already owns that module.
    //
    // This builds for the host, so it costs seconds and runs in `zig build
    // test` — which is the point. Cross-compiling to iOS is the truth, but it
    // is not a loop anyone iterates in locally.
    const ios_surface_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/ios_surface_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/ios.zig", .module = ios_module },
            },
        }),
    });
    // Forcing analysis of every declaration means the linker now sees every
    // `objc_msgSend`/`sel_registerName` reference too, so the ObjC runtime has
    // to be present. No frameworks are needed: nothing here calls UIKit or
    // AppKit, it only resolves classes by name at runtime — which is exactly
    // why `[UIScreen mainScreen]` returns null on the host rather than failing
    // to link.
    if (target.result.os.tag.isDarwin()) {
        ios_surface_tests.root_module.link_libc = true;
        ios_surface_tests.root_module.linkSystemLibrary("objc", .{});
        // `ios_dispatch` replies through `bridge_error`, which reaches
        // `bridge.evalJS`, which on a macOS *host* build resolves to the
        // desktop arm and drags in the AppKit/CoreFoundation surface behind it.
        // That is the price of the gate analysing the real reply path rather
        // than a stub of one, and it is the right trade: the alternative is a
        // test that compiles iOS code which never reaches the code it replies
        // through.
        ios_surface_tests.root_module.linkFramework("Cocoa", .{});
        ios_surface_tests.root_module.linkFramework("WebKit", .{});
        ios_surface_tests.root_module.linkFramework("CoreFoundation", .{});
        ios_surface_tests.root_module.linkFramework("CoreGraphics", .{});
        ios_surface_tests.root_module.linkFramework("CoreMIDI", .{});
        // The storage module is Keychain: SecItemAdd and the kSec* constants
        // live in Security.framework.
        ios_surface_tests.root_module.linkFramework("Security", .{});
        // And Carbon, for the same reason as the paragraph above rather than a
        // new one: the desktop arm this drags in reaches `bridge_shortcuts.zig`,
        // which imports `macos_hotkey.zig` and its `RegisterEventHotKey`
        // externs. Nothing in the iOS surface names a hotkey — the dependency
        // arrives through the reply path, which is precisely the code this gate
        // exists to compile.
        ios_surface_tests.root_module.linkFramework("Carbon", .{});
        if (target_os == .macos) linkMenuBarVisibility(b, ios_surface_tests.root_module);
        ios_surface_tests.root_module.addCSourceFile(.{
            .file = b.path("vendor/sqlite/sqlite3.c"),
            .flags = &.{ "-DSQLITE_THREADSAFE=1", "-DSQLITE_ENABLE_FTS5", "-DSQLITE_ENABLE_JSON1" },
        });
        ios_surface_tests.root_module.addIncludePath(b.path("vendor/sqlite"));
    }

    // Tests are collected from the ROOT module only — a named-module import is
    // a different module, so `test { _ = ios; }` in the surface gate enrolls
    // nothing. This artifact makes src/ios.zig itself the root, which is the
    // only arrangement that runs the tests inside ios_dispatch.zig and the
    // mobile modules. Proven with a canary: a deliberately failing module test
    // stayed green under every other wiring.
    // A fresh module object rather than reusing `ios_module`: an artifact root
    // needs a resolved target, and the one-module-per-file rule only applies
    // within a single compilation — this artifact is its own.
    const ios_module_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/ios.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    addMinifiedJsImports(ios_module_tests.root_module);
    if (target.result.os.tag.isDarwin()) {
        ios_module_tests.root_module.link_libc = true;
        ios_module_tests.root_module.linkSystemLibrary("objc", .{});
        ios_module_tests.root_module.linkFramework("Cocoa", .{});
        ios_module_tests.root_module.linkFramework("WebKit", .{});
        ios_module_tests.root_module.linkFramework("CoreFoundation", .{});
        ios_module_tests.root_module.linkFramework("CoreGraphics", .{});
        ios_module_tests.root_module.linkFramework("CoreMIDI", .{});
        ios_module_tests.root_module.linkFramework("Security", .{});
        // SceneKit is on macOS as well as iOS, which is the only reason
        // `bridge_mobile_ar.zig`'s three struct-ABI tests can run on a host:
        // ARKit is device-only, SCNNode and SCNBox are not.
        ios_module_tests.root_module.linkFramework("SceneKit", .{});
        ios_module_tests.root_module.addCSourceFile(.{
            .file = b.path("vendor/sqlite/sqlite3.c"),
            .flags = &.{ "-DSQLITE_THREADSAFE=1", "-DSQLITE_ENABLE_FTS5", "-DSQLITE_ENABLE_JSON1" },
        });
        ios_module_tests.root_module.addIncludePath(b.path("vendor/sqlite"));
        // Rooting at ios.zig compiles its exports, whose reply path reaches the
        // desktop bridge — including the Carbon hotkey machinery. Same linkage
        // macos_hotkey_tests already carries.
        ios_module_tests.root_module.linkFramework("Carbon", .{});
        if (target_os == .macos) linkMenuBarVisibility(b, ios_module_tests.root_module);
    }

    // The iOS conformance gate. It embeds the Swift template as the migration
    // spec and `bridge_mobile.zig` as what Zig currently serves, so an action
    // cannot be dropped on the way across without the build saying so.
    const ios_conformance_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/ios_conformance_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    // The JNI layer, on its own artifact because nothing on the iOS side
    // reaches it. It has no target gate: `JNIEnv` is a pointer to a table of
    // pointers, so the tests build one out of Zig functions and run anywhere —
    // no JVM, no emulator, no NDK. That is the whole reason the layer is shaped
    // the way it is.
    // The Android action ratchet, and the JNI binding contract. Separate from
    // the iOS gate for the obvious reason and from the surface gate for a
    // subtler one: this is about what Zig owes Kotlin, not about what either
    // owes the page.
    const android_conformance_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/android_conformance_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    android_conformance_tests.root_module.addAnonymousImport("CraftBridge.kt", .{
        .root_source_file = b.path("../android/templates/CraftBridge.kt.template"),
    });
    android_conformance_tests.root_module.addAnonymousImport("CraftNative.kt", .{
        .root_source_file = b.path("../android/templates/CraftNative.kt.template"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/android_dispatch.zig", .{
        .root_source_file = b.path("src/android_dispatch.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/android_events.zig", .{
        .root_source_file = b.path("src/android_events.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_device.zig", .{
        .root_source_file = b.path("src/bridge_android_device.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_system.zig", .{
        .root_source_file = b.path("src/bridge_android_system.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_clipboard.zig", .{
        .root_source_file = b.path("src/bridge_android_clipboard.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_intents.zig", .{
        .root_source_file = b.path("src/bridge_android_intents.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_imagepicker.zig", .{
        .root_source_file = b.path("src/bridge_android_imagepicker.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_biometric.zig", .{
        .root_source_file = b.path("src/bridge_android_biometric.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_review.zig", .{
        .root_source_file = b.path("src/bridge_android_review.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_speech.zig", .{
        .root_source_file = b.path("src/bridge_android_speech.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_audio.zig", .{
        .root_source_file = b.path("src/bridge_android_audio.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_deeplink.zig", .{
        .root_source_file = b.path("src/bridge_android_deeplink.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_screenshot.zig", .{
        .root_source_file = b.path("src/bridge_android_screenshot.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_billing.zig", .{
        .root_source_file = b.path("src/bridge_android_billing.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_ml.zig", .{
        .root_source_file = b.path("src/bridge_android_ml.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_pdf.zig", .{
        .root_source_file = b.path("src/bridge_android_pdf.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_network.zig", .{
        .root_source_file = b.path("src/bridge_android_network.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_securestore.zig", .{
        .root_source_file = b.path("src/bridge_android_securestore.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_haptics.zig", .{
        .root_source_file = b.path("src/bridge_android_haptics.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_notifications.zig", .{
        .root_source_file = b.path("src/bridge_android_notifications.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_calendar.zig", .{
        .root_source_file = b.path("src/bridge_android_calendar.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_db.zig", .{
        .root_source_file = b.path("src/bridge_android_db.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_shareditem.zig", .{
        .root_source_file = b.path("src/bridge_android_shareditem.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_contacts.zig", .{
        .root_source_file = b.path("src/bridge_android_contacts.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_widgets.zig", .{
        .root_source_file = b.path("src/bridge_android_widgets.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_shortcuts.zig", .{
        .root_source_file = b.path("src/bridge_android_shortcuts.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_screen.zig", .{
        .root_source_file = b.path("src/bridge_android_screen.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_files.zig", .{
        .root_source_file = b.path("src/bridge_android_files.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_locationstore.zig", .{
        .root_source_file = b.path("src/bridge_android_locationstore.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_appstate.zig", .{
        .root_source_file = b.path("src/bridge_android_appstate.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_bluetooth.zig", .{
        .root_source_file = b.path("src/bridge_android_bluetooth.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_motion.zig", .{
        .root_source_file = b.path("src/bridge_android_motion.zig"),
    });
    android_conformance_tests.root_module.addAnonymousImport("src/bridge_android_position.zig", .{
        .root_source_file = b.path("src/bridge_android_position.zig"),
    });
    const run_android_conformance_tests = b.addRunArtifact(android_conformance_tests);

    // The page surface, across both bridges. Not folded into the iOS
    // conformance gate: it embeds three files and is about what `window.craft`
    // offers rather than about iOS, and the iOS gate is already the largest
    // test in the tree.
    const power_tests = b.addTest(.{
        .filters = &.{"native power"},
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_power.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "js_backend", .module = js_backend_module }},
        }),
    });
    linkPlatformLibraries(b, power_tests.root_module, target_os, macos_sdk);
    const run_power_tests = b.addRunArtifact(power_tests);
    const power_step = b.step("test:power", "Run native power activity lifecycle tests");
    power_step.dependOn(&run_power_tests.step);

    const bridge_surface_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/bridge_surface_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    bridge_surface_tests.root_module.addAnonymousImport("CraftApp.swift", .{
        .root_source_file = b.path("../ios/templates/CraftApp.swift"),
    });
    bridge_surface_tests.root_module.addAnonymousImport("CraftBridge.kt", .{
        .root_source_file = b.path("../android/templates/CraftBridge.kt.template"),
    });
    bridge_surface_tests.root_module.addAnonymousImport("craft.d.ts", .{
        .root_source_file = b.path("../typescript/types/craft.d.ts"),
    });
    const run_bridge_surface_tests = b.addRunArtifact(bridge_surface_tests);

    const jni_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/jni_runtime.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_jni_tests = b.addRunArtifact(jni_tests);

    // The Android bridge modules. Rooted at the dispatch seam, which imports
    // every module it can route to — so a module joins these tests by being
    // reachable from the thing that serves it, the way `ios.zig` gathers the
    // iOS ones. A module nothing dispatches to is untested here, which is the
    // right signal.
    const android_bridge_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/android_dispatch.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    // The shared UUID primitive's Darwin test calls Foundation's real NSUUID
    // on a Mac host, even when reached through the Android JNI test root.
    if (target.result.os.tag.isDarwin()) {
        android_bridge_tests.root_module.linkSystemLibrary("objc", .{});
        android_bridge_tests.root_module.linkFramework("Foundation", .{});
    }
    const run_android_bridge_tests = b.addRunArtifact(android_bridge_tests);

    // The reply channel's escaping, across every Kotlin template.
    //
    // Every template is imported, not just the four that talk to the WebView
    // today, so a file starting to emit JavaScript is already covered.
    //
    // The list is hand-written. Generating it by reading the directory here was
    // tried and removed: `zig build` caches this script's evaluation against its
    // own contents, so the generated list did not change when a template was
    // added — the completeness check passed by reading a stale list, which is
    // the exact failure it existed to prevent.
    const android_escaping_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/android_reply_escaping_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    android_escaping_tests.root_module.addAnonymousImport("CraftBridge.kt.template", .{
        .root_source_file = b.path("../android/templates/CraftBridge.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("CraftBridgeExtension.kt.template", .{
        .root_source_file = b.path("../android/templates/CraftBridgeExtension.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("CraftHealthConnect.kt.template", .{
        .root_source_file = b.path("../android/templates/CraftHealthConnect.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("CraftHealthConnectStub.kt.template", .{
        .root_source_file = b.path("../android/templates/CraftHealthConnectStub.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("CraftNative.kt.template", .{
        .root_source_file = b.path("../android/templates/CraftNative.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("LocationRecordingService.kt.template", .{
        .root_source_file = b.path("../android/templates/LocationRecordingService.kt.template"),
    });
    android_escaping_tests.root_module.addAnonymousImport("MainActivity.kt.template", .{
        .root_source_file = b.path("../android/templates/MainActivity.kt.template"),
    });
    const run_android_escaping_tests = b.addRunArtifact(android_escaping_tests);

    // Every way a native gives up has to say so. See the file for why: a
    // decline to the Kotlin shim is invisible to the page, which made
    // ~170 silent `catch return null` paths invisible to everyone.
    const android_declines_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/android_declines_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    android_declines_tests.root_module.addAnonymousImport("android_dispatch.zig", .{
        .root_source_file = b.path("src/android_dispatch.zig"),
    });
    const run_android_declines_tests = b.addRunArtifact(android_declines_tests);

    ios_conformance_tests.root_module.addAnonymousImport("CraftApp.swift", .{
        .root_source_file = b.path("../ios/templates/CraftApp.swift"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("CraftNativeActions.swift", .{
        .root_source_file = b.path("../ios/templates/CraftNativeActions.swift"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/ios_config.zig", .{
        .root_source_file = b.path("src/ios_config.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/ios_events.zig", .{
        .root_source_file = b.path("src/ios_events.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("craft.d.ts", .{
        .root_source_file = b.path("../typescript/types/craft.d.ts"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("CraftBridge.kt", .{
        .root_source_file = b.path("../android/templates/CraftBridge.kt.template"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_vision.zig", .{
        .root_source_file = b.path("src/bridge_mobile_vision.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_nfc.zig", .{
        .root_source_file = b.path("src/bridge_mobile_nfc.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_auth_apple.zig", .{
        .root_source_file = b.path("src/bridge_mobile_auth_apple.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_auth.zig", .{
        .root_source_file = b.path("src/bridge_mobile_auth.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_siri.zig", .{
        .root_source_file = b.path("src/bridge_mobile_siri.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_pdf.zig", .{
        .root_source_file = b.path("src/bridge_mobile_pdf.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_bluetooth.zig", .{
        .root_source_file = b.path("src/bridge_mobile_bluetooth.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_audiorec.zig", .{
        .root_source_file = b.path("src/bridge_mobile_audiorec.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_health.zig", .{
        .root_source_file = b.path("src/bridge_mobile_health.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile.zig", .{
        .root_source_file = b.path("src/bridge_mobile.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_clipboard.zig", .{
        .root_source_file = b.path("src/bridge_mobile_clipboard.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_haptics.zig", .{
        .root_source_file = b.path("src/bridge_mobile_haptics.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_device.zig", .{
        .root_source_file = b.path("src/bridge_mobile_device.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_system.zig", .{
        .root_source_file = b.path("src/bridge_mobile_system.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_display.zig", .{
        .root_source_file = b.path("src/bridge_mobile_display.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_storage.zig", .{
        .root_source_file = b.path("src/bridge_mobile_storage.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_misc.zig", .{
        .root_source_file = b.path("src/bridge_mobile_misc.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_shortcuts.zig", .{
        .root_source_file = b.path("src/bridge_mobile_shortcuts.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_securestore.zig", .{
        .root_source_file = b.path("src/bridge_mobile_securestore.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_biometric.zig", .{
        .root_source_file = b.path("src/bridge_mobile_biometric.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_permissions.zig", .{
        .root_source_file = b.path("src/bridge_mobile_permissions.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_db.zig", .{
        .root_source_file = b.path("src/bridge_mobile_db.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_notifcancel.zig", .{
        .root_source_file = b.path("src/bridge_mobile_notifcancel.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_notifications.zig", .{
        .root_source_file = b.path("src/bridge_mobile_notifications.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_bgtasks.zig", .{
        .root_source_file = b.path("src/bridge_mobile_bgtasks.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_watch.zig", .{
        .root_source_file = b.path("src/bridge_mobile_watch.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_location.zig", .{
        .root_source_file = b.path("src/bridge_mobile_location.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_locrecording.zig", .{
        .root_source_file = b.path("src/bridge_mobile_locrecording.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_ar.zig", .{
        .root_source_file = b.path("src/bridge_mobile_ar.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_motion.zig", .{
        .root_source_file = b.path("src/bridge_mobile_motion.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_imagepicker.zig", .{
        .root_source_file = b.path("src/bridge_mobile_imagepicker.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_filepicker.zig", .{
        .root_source_file = b.path("src/bridge_mobile_filepicker.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_contactpicker.zig", .{
        .root_source_file = b.path("src/bridge_mobile_contactpicker.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_calendar.zig", .{
        .root_source_file = b.path("src/bridge_mobile_calendar.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_contacts.zig", .{
        .root_source_file = b.path("src/bridge_mobile_contacts.zig"),
    });
    ios_conformance_tests.root_module.addAnonymousImport("src/bridge_mobile_speech.zig", .{
        .root_source_file = b.path("src/bridge_mobile_speech.zig"),
    });

    const menubar_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/menubar_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/menubar.zig", .module = menubar_module },
            },
        }),
    });

    const components_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/components.zig", .module = components_module },
            },
        }),
    });

    const gpu_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/gpu_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/gpu.zig", .module = gpu_module },
            },
        }),
    });
    // GPU module needs ObjC runtime + Metal framework on macOS
    linkPlatformLibraries(b, gpu_tests.root_module, target_os, macos_sdk);

    const system_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/system_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/system.zig", .module = system_module },
            },
        }),
    });

    // system.zig uses ObjC on macOS (Clipboard, etc.)
    switch (target_os) {
        .macos => {
            system_tests.root_module.linkFramework("Cocoa", .{});
            system_tests.root_module.linkFramework("WebKit", .{});
            applySdkPaths(b, system_tests.root_module, macos_sdk);
        },
        .linux => {
            system_tests.root_module.linkSystemLibrary("gtk+-3.0", .{});
        },
        else => {},
    }
    system_tests.root_module.link_libc = true;

    const profiler_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/profiler_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/profiler.zig", .module = profiler_module },
            },
        }),
    });
    profiler_tests.root_module.link_libc = true;

    const memory_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/memory_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/memory.zig", .module = memory_module },
            },
        }),
    });

    const lifecycle_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/lifecycle_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/lifecycle.zig", .module = lifecycle_module },
            },
        }),
    });

    const shortcuts_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/shortcuts_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/shortcuts.zig", .module = shortcuts_module },
            },
        }),
    });

    const hotreload_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/hotreload_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/hotreload.zig", .module = hotreload_module },
            },
        }),
    });
    hotreload_tests.root_module.link_libc = true;

    const async_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/async_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/async.zig", .module = async_module },
            },
        }),
    });

    const events_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/events_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/events.zig", .module = events_module },
            },
        }),
    });

    const bridge_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/bridge_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/bridge.zig", .module = bridge_module },
            },
        }),
    });

    const devmode_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/devmode_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/devmode.zig", .module = devmode_module },
            },
        }),
    });
    devmode_tests.root_module.link_libc = true;

    const renderer_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/renderer_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/renderer.zig", .module = renderer_module },
            },
        }),
    });
    const graphics_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/graphics_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/graphics.zig", .module = graphics_module },
            },
        }),
    });

    const log_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/log_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/log.zig", .module = log_module },
            },
        }),
    });
    log_tests.root_module.link_libc = true;

    const theme_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/theme_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/theme.zig", .module = theme_module },
            },
        }),
    });

    const animation_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/animation_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/animation.zig", .module = animation_module },
            },
        }),
    });

    const cli_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/cli_test.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "../src/cli.zig", .module = cli_module },
            },
        }),
    });

    const native_sidebar_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/native_sidebar_test.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "../src/cli.zig", .module = cli_module },
                .{ .name = "javascript", .module = javascript_module },
                .{ .name = "native_sidebar_bootstrap", .module = native_sidebar_bootstrap_module },
            },
        }),
    });

    // The space list is the AppKit-free half of the spaces switcher, so its
    // tests are the ones that can run anywhere. They root at the source file
    // itself: nothing else in the build reaches it, and Zig's lazy analysis
    // means tests in an unreferenced file are silently never compiled.
    const space_list_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/components/space_list.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The host-matching and opt-in rules behind the local development TLS
    // exception. Security-relevant and AppKit-free, so they are tested here
    // rather than only exercised through a window.
    const keychain_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/apple_keychain.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    keychain_tests.root_module.link_libc = true;
    if (target_os == .macos) {
        keychain_tests.root_module.linkFramework("Security", .{});
        keychain_tests.root_module.linkFramework("CoreFoundation", .{});
        applySdkPaths(b, keychain_tests.root_module, macos_sdk);
    }
    const run_keychain_tests = b.addRunArtifact(keychain_tests);
    run_keychain_tests.has_side_effects = true;
    const keychain_bridge_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_keychain.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    keychain_bridge_tests.root_module.link_libc = true;
    linkPlatformLibraries(b, keychain_bridge_tests.root_module, target_os, macos_sdk);
    const run_keychain_bridge_tests = b.addRunArtifact(keychain_bridge_tests);
    const keychain_step = b.step("test:keychain", "Run keychain contract tests (CRAFT_TEST_KEYCHAIN=1 opts into native storage)");
    keychain_step.dependOn(&run_keychain_tests.step);
    keychain_step.dependOn(&run_keychain_bridge_tests.step);

    const local_tls_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/local_tls.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The role -> AppKit selector table, shared by the bridge and by the
    // default menu bar. Pure data and pure lookups, so it is tested here
    // instead of by launching an app and reading the menus.
    const menu_roles_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/menu_roles.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Key names in menu shortcuts ("cmd+delete", "cmd+up") and the AppKit
    // key equivalents they stand for. Pure data, like the role table.
    const menu_keys_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/menu_keys.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Accelerator strings ("Cmd+Shift+H") and the Carbon hotkey binding they
    // are registered through. Both are pure enough to test without a window.
    const accelerator_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/accelerator.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const macos_hotkey_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/macos_hotkey.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    if (target_os == .macos) {
        // These tests put a real `EventRef` through Carbon's own dispatcher —
        // the only way to find out whether the handler signature and the
        // `EventHotKeyID` layout are what Carbon expects, short of pressing
        // the key on a Mac.
        macos_hotkey_tests.root_module.linkFramework("Carbon", .{});
        macos_hotkey_tests.root_module.link_libc = true;
    }

    const macos_keystroke_tap_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/macos_keystroke_tap.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    if (target_os == .macos) {
        macos_keystroke_tap_tests.root_module.linkFramework("Carbon", .{});
        macos_keystroke_tap_tests.root_module.linkFramework("CoreGraphics", .{});
        macos_keystroke_tap_tests.root_module.linkFramework("ApplicationServices", .{});
        macos_keystroke_tap_tests.root_module.linkFramework("CoreFoundation", .{});
        macos_keystroke_tap_tests.root_module.link_libc = true;
    }

    // The global-shortcut registry: register / replace / disable / unregister,
    // driven against a fake platform so the whole lifecycle is covered without
    // an app, a window or a key press.
    const shortcut_registry_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/shortcut_registry.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The name <-> macOS virtual key code table that global shortcuts are
    // registered from. Pure data, so it is tested here rather than by pressing
    // keys at a running app.
    const key_codes_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/key_codes.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The preference store's pure core: key rules, the value model, the wire
    // codec and the read/write bookkeeping, driven against an in-memory backend
    // so all of it is provable on a host with no preferences daemon.
    const prefs_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/prefs.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The CoreFoundation backend. These touch the real preferences daemon, so
    // they run against a throwaway domain and remove every key they create.
    const prefs_macos_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/prefs_macos.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    if (target_os == .macos) {
        prefs_macos_tests.root_module.linkFramework("CoreFoundation", .{});
        prefs_macos_tests.root_module.link_libc = true;
    }

    // The atomic JSON-file backend used by Linux and Windows. Runs against
    // isolated temp directories on every host.
    const prefs_file_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/prefs_file.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    prefs_file_tests.root_module.link_libc = true;

    // The capability registry: what native declares it serves, and which event
    // channels have a live emitter. Pure data plus a JSON renderer.
    const capabilities_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/capabilities.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const bridge_origin_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_origin.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_bridge_origin_tests = b.addRunArtifact(bridge_origin_tests);

    const desktop_capabilities_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_capabilities.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    const run_desktop_capabilities_tests = b.addRunArtifact(desktop_capabilities_tests);

    const window_vibrancy_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/window_vibrancy.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_window_vibrancy_tests = b.addRunArtifact(window_vibrancy_tests);

    // Where a link that asks for a new window is allowed to go. Pure policy,
    // so the whole drop list is provable without a browser.
    const external_link_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/external_link.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Which URLs `shell.openExternal` hands to the system. The app-facing
    // counterpart of the list above, and just as provable without a window.
    const shell_url_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/shell_url.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Whether closing the last window quits the app. Pure rule, exhaustively
    // tested, so the default and its opt-out are stated once.
    const lifecycle_policy_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/lifecycle_policy.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Where a `--tray-popover` window goes under its status item. Pure, so the
    // placement rule is tested without a menu bar.
    const popover_geometry_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/popover_geometry.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const menubar_layout_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/menubar_layout.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The reload budget that brings a window back after WebKit's content
    // process dies. Pure, and takes its clock as an argument, so a crash loop
    // is testable without crashing anything.
    const webview_recovery_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/webview_recovery.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Which bridge call a reply belongs to. A thread-local stack, so nesting
    // (a modal run loop re-entering dispatch) is part of what gets tested.
    const request_context_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/request_context.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    // The CLI's own tests. `src/cli.zig` was only ever built as a *module*, so
    // the tests inside it — flag parsing, and the manifest keys those flags
    // mirror — had no artifact to run in and never ran at all.
    const cli_unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/cli.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });
    cli_unit_tests.root_module.link_libc = true;

    // Notification action buttons: which category a set of buttons forms, and
    // what a response means. Pure, so the whole thing is provable without
    // posting a banner or clicking one.
    const notification_actions_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/notification_actions.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Whether every window craft opens can be reopened. A source conformance
    // test: constructing a window needs a live NSApplication and a WebContent
    // process, but the two properties worth defending — every constructor
    // registers, and nothing infers craft-ness from a window again — are
    // properties of the source.
    const window_lifecycle_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/window_lifecycle_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/macos.zig", .{
        .root_source_file = b.path("src/macos.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/macos_window_events.zig", .{
        .root_source_file = b.path("src/macos_window_events.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/bridge_window.zig", .{
        .root_source_file = b.path("src/bridge_window.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/bridge_native_ui.zig", .{
        .root_source_file = b.path("src/bridge_native_ui.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/components/native_space_switcher.zig", .{
        .root_source_file = b.path("src/components/native_space_switcher.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/components/keyboard_handler.zig", .{
        .root_source_file = b.path("src/components/keyboard_handler.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/components/native_sidebar.zig", .{
        .root_source_file = b.path("src/components/native_sidebar.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/components/native_file_browser.zig", .{
        .root_source_file = b.path("src/components/native_file_browser.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/components/native_split_view.zig", .{
        .root_source_file = b.path("src/components/native_split_view.zig"),
    });
    window_lifecycle_tests.root_module.addAnonymousImport("src/tray_menu.zig", .{
        .root_source_file = b.path("src/tray_menu.zig"),
    });

    // The window registry itself, free of Objective-C so the whole lifecycle
    // is provable without AppKit.
    const window_registry_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/window_registry.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Which window a bridge message came from — pure, and testable without a
    // second window to send one.
    const window_context_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/window_context.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const window_reply_target_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/window_reply_target.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_window_registry_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_window_registry.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_window_controls_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_window_controls.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_window_evaluations_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_window_evaluations.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_bridge_envelope_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_bridge_envelope.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The Windows and Linux bridge contracts: menus, dialogs, single-instance
    // activation and relaunch. Pure, so they run on every host, including the
    // macOS one that never ships this code.
    const desktop_menu_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_menu.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const desktop_dialog_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_dialog.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const desktop_instance_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_instance.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    const desktop_deep_link_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_deep_link.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_bridge_text_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_bridge_text.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_window_events_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_window_events.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_window_reads_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_window_reads.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const desktop_script_encoding_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/desktop_script_encoding.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The shell bridge's argv construction: what a `spawn` actually runs.
    // Untested until now, which is how it shipped parsing an `args` array and
    // throwing it away.
    const bridge_shell_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_shell.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    bridge_shell_tests.root_module.link_libc = true;

    // The trackpad haptics bridge: payload parsing, the fold from the phone
    // styles onto AppKit's three patterns, and the dispatch chain. On a Mac its
    // tests also ride along in every binary that reaches `macos.zig`; this is
    // the artifact that runs them on Linux and Windows, where nothing else
    // imports the file and the off-macOS refusal is the thing to prove. Linked
    // like the binary because on a Mac the dispatch test really calls
    // NSHapticFeedbackManager, and an unlinked AppKit answers its class lookup
    // with nil.
    const bridge_haptics_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_haptics.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    linkPlatformLibraries(b, bridge_haptics_tests.root_module, target_os, macos_sdk);

    const bridge_keystroke_tap_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_keystroke_tap.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    linkPlatformLibraries(b, bridge_keystroke_tap_tests.root_module, target_os, macos_sdk);

    // `audio.zig`'s haptic engine, which plays through `bridge_haptics.zig`'s
    // pattern table. Nothing else compiles the file — `craft.zig` re-exports it
    // but is not a module root — which is how its own table went on numbering
    // AppKit's patterns from 1 with no test to notice.
    const audio_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/audio.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    linkPlatformLibraries(b, audio_tests.root_module, target_os, macos_sdk);

    // The desktop fs bridge, end to end against a scratch directory: payloads
    // decoded by `std.json`, files written, read back. A root of its own — see
    // the file for why the tests cannot live in `bridge_fs.zig` — and linked
    // like the binary because each handler replies through `bridge.evalJS`,
    // which reaches the platform's webview code and finds no webview.
    const bridge_fs_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_fs_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    linkPlatformLibraries(b, bridge_fs_tests.root_module, target_os, macos_sdk);

    // The JSON the AppleScript bridge replies with. Standard library only, so it
    // needs no platform libraries: every control byte a script can return must
    // still produce a reply the page can parse.
    const apple_script_json_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/apple_script_json.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // The AppleScript bridge against the real scripting runtime. A root of its own
    // for the reason `bridge_fs_test.zig` gives, and linked like the binary because
    // the bridge reaches the platform layer even though these tests never open a window.
    const bridge_apple_script_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_apple_script_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    linkPlatformLibraries(b, bridge_apple_script_tests.root_module, target_os, macos_sdk);

    // The host logger's own internals. `test/log_test.zig` already exercises it
    // through the module boundary, which cannot reach the config storage or the
    // formatter — the three places it was wrong. Rooted at the source file so
    // those are reachable.
    const log_unit_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/log.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    log_unit_tests.root_module.link_libc = true;

    // The page-facing log bridge. It answered `{"ok":true}` and wrote nothing
    // at all on Linux and Windows, which no test noticed because it had none.
    const bridge_log_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bridge_log.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    bridge_log_tests.root_module.link_libc = true;

    // Both logger roots reach global_state through io_context. The native
    // power bridge it retains now owns AppKit activities, so imported tests
    // reach the same macOS dispatch graph as other native bridge roots.
    // Name those libraries instead of depending on another test's linkage.
    if (target_os == .macos) {
        linkPlatformLibraries(b, log_unit_tests.root_module, target_os, macos_sdk);
        linkPlatformLibraries(b, bridge_log_tests.root_module, target_os, macos_sdk);
    }

    // The blocking primitives every other lock in craft is built on. They
    // spun without yielding until now, so this is the first time they have
    // been exercised at all.
    const compat_mutex_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/compat_mutex.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    compat_mutex_tests.root_module.link_libc = true;

    // The conformance test: what craft declares, against what it dispatches.
    const capability_registry_module = b.createModule(.{
        .root_source_file = b.path("src/capability_registry.zig"),
    });
    addMinifiedJsImports(capability_registry_module);
    const capability_conformance_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/capabilities_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "capability_registry", .module = capability_registry_module },
            },
        }),
    });
    // The registry imports the declared bridges, which reach the rest of the
    // native graph, so this needs the same libraries the binary links.
    linkPlatformLibraries(b, capability_conformance_tests.root_module, target_os, macos_sdk);
    // The sources it reads, embedded rather than opened at run time: the test
    // is then hermetic and looking at the same bytes the compiler saw.
    for ([_][]const u8{
        "src/macos.zig",
        "src/linux.zig",
        "src/windows.zig",
        "src/bridge_clipboard.zig",
        "src/bridge_clipboard_actions.zig",
        "src/bridge_tray.zig",
        "src/bridge_app.zig",
        "src/bridge_apple_script.zig",
        "src/bridge_audio.zig",
        "src/bridge_screen.zig",
        "src/bridge_screen_actions.zig",
        "src/bridge_screen_capture.zig",
        "src/bridge_screen_sharing.zig",
        "src/bridge_screen_sharing_actions.zig",
        "src/bridge_handoff.zig",
        "src/bridge_haptics.zig",
        "src/bridge_iap.zig",
        "src/bridge_iap_actions.zig",
        "src/bridge_keychain.zig",
        "src/bridge_keystroke_tap.zig",
        "src/bridge_location.zig",
        "src/bridge_location_actions.zig",
        "src/bridge_log.zig",
        "src/bridge_autolaunch.zig",
        "src/bridge_biometric.zig",
        "src/bridge_bonjour.zig",
        "src/bridge_continuity_camera.zig",
        "src/bridge_coreml.zig",
        "src/bridge_crash_reporter.zig",
        "src/bridge_dialog.zig",
        "src/macos_drag_out.zig",
        "src/bridge_file_associations.zig",
        "src/bridge_focus.zig",
        "src/bridge_menu.zig",
        "src/bridge_menubar.zig",
        "src/bridge_midi.zig",
        "src/bridge_native_ui.zig",
        "src/bridge_native_ui_actions.zig",
        "src/bridge_network.zig",
        "src/bridge_notification.zig",
        "src/bridge_pdf.zig",
        "src/bridge_permissions.zig",
        "src/bridge_power.zig",
        "src/bridge_printing.zig",
        "src/bridge_service_menu.zig",
        "src/bridge_shortcuts.zig",
        "src/bridge_speech.zig",
        "src/bridge_speech_recognition.zig",
        "src/bridge_spotlight.zig",
        "src/bridge_system.zig",
        "src/bridge_tags.zig",
        "src/bridge_timers.zig",
        "src/bridge_touchbar.zig",
        "src/bridge_vision.zig",
        "src/bridge_prefs.zig",
        "src/bridge_prefs_actions.zig",
        "src/bridge_capabilities.zig",
        "src/bridge_capabilities_actions.zig",
        "src/js/craft-bridge.js",
        // The bridges whose payload field names are checked against the page's
        // — see `field_checked` in the test.
        "src/bridge_fs.zig",
        "src/bridge_shell.zig",
        "src/bridge_window.zig",
        "src/bridge_updater.zig",
        "src/bridge_bluetooth.zig",
        "src/bridge_serial.zig",
        "src/bridge_local_server.zig",
    }) |source_path| {
        capability_conformance_tests.root_module.addAnonymousImport(source_path, .{
            .root_source_file = b.path(source_path),
        });
    }
    const run_capability_conformance = b.addRunArtifact(capability_conformance_tests);

    const config_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/config_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/config.zig", .module = config_module },
            },
        }),
    });
    config_tests.root_module.link_libc = true;

    const ipc_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/ipc_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/ipc.zig", .module = ipc_module },
            },
        }),
    });

    const performance_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/performance_test.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    performance_tests.root_module.link_libc = true;

    const button_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/button_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const text_input_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/text_input_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const chart_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/chart_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const media_player_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/media_player_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const code_editor_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/code_editor_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const tabs_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/tabs_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const modal_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/modal_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const progress_bar_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/progress_bar_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const dropdown_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/dropdown_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const toast_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/toast_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });
    toast_tests.root_module.link_libc = true;

    const tree_view_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/tree_view_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const date_picker_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/date_picker_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const data_grid_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/data_grid_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const tooltip_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/tooltip_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });
    tooltip_tests.root_module.link_libc = true;

    const slider_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/slider_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const autocomplete_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/autocomplete_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const color_picker_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/components/color_picker_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "components", .module = craft_module },
            },
        }),
    });

    const error_context_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/error_context_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/error_context.zig", .module = b.createModule(.{
                    .root_source_file = b.path("src/error_context.zig"),
                }) },
            },
        }),
    });
    error_context_tests.root_module.link_libc = true;

    const benchmark_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/benchmark_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "benchmark", .module = benchmark_module },
            },
        }),
    });
    benchmark_tests.root_module.link_libc = true;

    const system_tray_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/system_tray_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/tray.zig", .module = tray_module },
            },
        }),
    });

    // Link platform libraries for tray tests (tray.zig uses ObjC on macOS)
    switch (target_os) {
        .macos => {
            system_tray_tests.root_module.linkFramework("Cocoa", .{});
            system_tray_tests.root_module.linkFramework("WebKit", .{});
            system_tray_tests.root_module.linkFramework("CoreMIDI", .{});
            // Carbon, because `tray.zig` reaches it: tray.zig imports
            // macos.zig, which imports bridge_shortcuts.zig, which imports
            // macos_hotkey.zig and its `RegisterEventHotKey` externs. Nothing
            // in tray.zig names a hotkey, so the dependency is four files away
            // and invisible from here — which is how both of these artifacts
            // came to list Cocoa, WebKit and CoreMIDI by hand and miss the one
            // framework they actually could not link without.
            system_tray_tests.root_module.linkFramework("Carbon", .{});
            linkMenuBarVisibility(b, system_tray_tests.root_module);
            applySdkPaths(b, system_tray_tests.root_module, macos_sdk);
        },
        .linux => {
            system_tray_tests.root_module.linkSystemLibrary("gtk+-3.0", .{});
            system_tray_tests.root_module.linkSystemLibrary("webkit2gtk-4.1", .{});
            system_tray_tests.root_module.linkSystemLibrary("javascriptcoregtk-4.1", .{});
        },
        else => {},
    }
    system_tray_tests.root_module.link_libc = true;

    const system_tray_benchmark = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/system_tray_benchmark.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "../src/tray.zig", .module = tray_module },
            },
        }),
    });

    switch (target_os) {
        .macos => {
            system_tray_benchmark.root_module.linkFramework("Cocoa", .{});
            system_tray_benchmark.root_module.linkFramework("WebKit", .{});
            system_tray_benchmark.root_module.linkFramework("CoreMIDI", .{});
            // Carbon, because `tray.zig` reaches it: tray.zig imports
            // macos.zig, which imports bridge_shortcuts.zig, which imports
            // macos_hotkey.zig and its `RegisterEventHotKey` externs. Nothing
            // in tray.zig names a hotkey, so the dependency is four files away
            // and invisible from here — which is how both of these artifacts
            // came to list Cocoa, WebKit and CoreMIDI by hand and miss the one
            // framework they actually could not link without.
            system_tray_benchmark.root_module.linkFramework("Carbon", .{});
            linkMenuBarVisibility(b, system_tray_benchmark.root_module);
            applySdkPaths(b, system_tray_benchmark.root_module, macos_sdk);
        },
        .linux => {
            system_tray_benchmark.root_module.linkSystemLibrary("gtk+-3.0", .{});
            system_tray_benchmark.root_module.linkSystemLibrary("webkit2gtk-4.1", .{});
            system_tray_benchmark.root_module.linkSystemLibrary("javascriptcoregtk-4.1", .{});
        },
        else => {},
    }
    system_tray_benchmark.root_module.link_libc = true;

    const database_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/database.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    database_tests.root_module.addCSourceFile(.{
        .file = b.path("vendor/sqlite/sqlite3.c"),
        .flags = &.{ "-DSQLITE_THREADSAFE=1", "-DSQLITE_ENABLE_FTS5", "-DSQLITE_ENABLE_JSON1" },
    });
    database_tests.root_module.addIncludePath(b.path("vendor/sqlite"));
    database_tests.root_module.link_libc = true;

    const run_api_tests = b.addRunArtifact(api_tests);
    const run_mobile_tests = b.addRunArtifact(mobile_tests);
    const run_ios_surface_tests = b.addRunArtifact(ios_surface_tests);
    const run_ios_conformance_tests = b.addRunArtifact(ios_conformance_tests);
    const run_ios_module_tests = b.addRunArtifact(ios_module_tests);
    const run_menubar_tests = b.addRunArtifact(menubar_tests);
    const run_components_tests = b.addRunArtifact(components_tests);
    const run_gpu_tests = b.addRunArtifact(gpu_tests);
    const run_system_tests = b.addRunArtifact(system_tests);
    const run_profiler_tests = b.addRunArtifact(profiler_tests);
    const run_memory_tests = b.addRunArtifact(memory_tests);
    const run_lifecycle_tests = b.addRunArtifact(lifecycle_tests);
    const run_shortcuts_tests = b.addRunArtifact(shortcuts_tests);
    const run_hotreload_tests = b.addRunArtifact(hotreload_tests);
    const run_async_tests = b.addRunArtifact(async_tests);
    const run_events_tests = b.addRunArtifact(events_tests);
    const run_bridge_tests = b.addRunArtifact(bridge_tests);
    const run_devmode_tests = b.addRunArtifact(devmode_tests);
    const run_renderer_tests = b.addRunArtifact(renderer_tests);
    const run_graphics_tests = b.addRunArtifact(graphics_tests);
    const run_log_tests = b.addRunArtifact(log_tests);
    const run_theme_tests = b.addRunArtifact(theme_tests);
    const run_animation_tests = b.addRunArtifact(animation_tests);
    const run_cli_tests = b.addRunArtifact(cli_tests);
    const run_native_sidebar_tests = b.addRunArtifact(native_sidebar_tests);
    const run_space_list_tests = b.addRunArtifact(space_list_tests);
    const run_local_tls_tests = b.addRunArtifact(local_tls_tests);
    const run_menu_roles_tests = b.addRunArtifact(menu_roles_tests);
    const run_menu_keys_tests = b.addRunArtifact(menu_keys_tests);
    const run_capabilities_tests = b.addRunArtifact(capabilities_tests);
    const run_compat_mutex_tests = b.addRunArtifact(compat_mutex_tests);
    const run_bridge_log_tests = b.addRunArtifact(bridge_log_tests);
    const run_log_unit_tests = b.addRunArtifact(log_unit_tests);
    const run_bridge_shell_tests = b.addRunArtifact(bridge_shell_tests);
    const run_bridge_haptics_tests = b.addRunArtifact(bridge_haptics_tests);
    const run_audio_tests = b.addRunArtifact(audio_tests);
    const run_bridge_fs_tests = b.addRunArtifact(bridge_fs_tests);
    const run_apple_script_json_tests = b.addRunArtifact(apple_script_json_tests);
    const run_bridge_apple_script_tests = b.addRunArtifact(bridge_apple_script_tests);
    const run_window_lifecycle_tests = b.addRunArtifact(window_lifecycle_tests);
    const run_window_registry_tests = b.addRunArtifact(window_registry_tests);
    const run_window_context_tests = b.addRunArtifact(window_context_tests);
    const run_window_reply_target_tests = b.addRunArtifact(window_reply_target_tests);
    const run_desktop_window_registry_tests = b.addRunArtifact(desktop_window_registry_tests);
    const run_desktop_window_controls_tests = b.addRunArtifact(desktop_window_controls_tests);
    const run_desktop_window_evaluations_tests = b.addRunArtifact(desktop_window_evaluations_tests);
    const run_desktop_bridge_envelope_tests = b.addRunArtifact(desktop_bridge_envelope_tests);
    const run_desktop_bridge_text_tests = b.addRunArtifact(desktop_bridge_text_tests);
    const run_desktop_menu_tests = b.addRunArtifact(desktop_menu_tests);
    const run_desktop_dialog_tests = b.addRunArtifact(desktop_dialog_tests);
    const run_desktop_instance_tests = b.addRunArtifact(desktop_instance_tests);
    const run_desktop_deep_link_tests = b.addRunArtifact(desktop_deep_link_tests);
    const run_desktop_window_events_tests = b.addRunArtifact(desktop_window_events_tests);
    const run_desktop_window_reads_tests = b.addRunArtifact(desktop_window_reads_tests);
    const run_desktop_script_encoding_tests = b.addRunArtifact(desktop_script_encoding_tests);
    const run_external_link_tests = b.addRunArtifact(external_link_tests);
    const run_shell_url_tests = b.addRunArtifact(shell_url_tests);
    const run_webview_recovery_tests = b.addRunArtifact(webview_recovery_tests);
    const run_request_context_tests = b.addRunArtifact(request_context_tests);
    const run_notification_actions_tests = b.addRunArtifact(notification_actions_tests);
    const run_cli_unit_tests = b.addRunArtifact(cli_unit_tests);
    const run_lifecycle_policy_tests = b.addRunArtifact(lifecycle_policy_tests);
    const run_popover_geometry_tests = b.addRunArtifact(popover_geometry_tests);
    const run_menubar_layout_tests = b.addRunArtifact(menubar_layout_tests);
    const run_prefs_tests = b.addRunArtifact(prefs_tests);
    const run_prefs_macos_tests = b.addRunArtifact(prefs_macos_tests);
    const run_prefs_file_tests = b.addRunArtifact(prefs_file_tests);
    const run_key_codes_tests = b.addRunArtifact(key_codes_tests);
    const run_accelerator_tests = b.addRunArtifact(accelerator_tests);
    const run_macos_hotkey_tests = b.addRunArtifact(macos_hotkey_tests);
    const run_macos_keystroke_tap_tests = b.addRunArtifact(macos_keystroke_tap_tests);
    const run_bridge_keystroke_tap_tests = b.addRunArtifact(bridge_keystroke_tap_tests);
    const run_shortcut_registry_tests = b.addRunArtifact(shortcut_registry_tests);
    const run_config_tests = b.addRunArtifact(config_tests);
    const run_ipc_tests = b.addRunArtifact(ipc_tests);
    const run_performance_tests = b.addRunArtifact(performance_tests);
    const run_button_tests = b.addRunArtifact(button_tests);
    const run_text_input_tests = b.addRunArtifact(text_input_tests);
    const run_chart_tests = b.addRunArtifact(chart_tests);
    const run_media_player_tests = b.addRunArtifact(media_player_tests);
    const run_code_editor_tests = b.addRunArtifact(code_editor_tests);
    const run_tabs_tests = b.addRunArtifact(tabs_tests);
    const run_modal_tests = b.addRunArtifact(modal_tests);
    const run_progress_bar_tests = b.addRunArtifact(progress_bar_tests);
    const run_dropdown_tests = b.addRunArtifact(dropdown_tests);
    const run_toast_tests = b.addRunArtifact(toast_tests);
    const run_tree_view_tests = b.addRunArtifact(tree_view_tests);
    const run_date_picker_tests = b.addRunArtifact(date_picker_tests);
    const run_data_grid_tests = b.addRunArtifact(data_grid_tests);
    const run_tooltip_tests = b.addRunArtifact(tooltip_tests);
    const run_slider_tests = b.addRunArtifact(slider_tests);
    const run_autocomplete_tests = b.addRunArtifact(autocomplete_tests);
    const run_color_picker_tests = b.addRunArtifact(color_picker_tests);
    const run_error_context_tests = b.addRunArtifact(error_context_tests);
    const run_benchmark_tests = b.addRunArtifact(benchmark_tests);
    const run_system_tray_tests = b.addRunArtifact(system_tray_tests);
    const run_system_tray_benchmark = b.addRunArtifact(system_tray_benchmark);
    const run_database_tests = b.addRunArtifact(database_tests);

    // craft injects six JavaScript files into every webview and none of them
    // had a test: the only way to exercise `window.craft.gestures` was to
    // launch an app and swipe a trackpad. zig-js runs them headlessly.
    //
    // On whenever the runtime is: the engine is already a dependency, so there
    // is no reason for craft's own injected scripts to go untested.
    const js_tests_enabled = b.option(
        bool,
        "js-tests",
        "Test craft's injected JavaScript against zig-js (defaults to whether the JS runtime is built)",
    ) orelse js_runtime_enabled;

    if (js_tests_enabled) {
        {
            const js_dep = b.dependency("zig_js", .{ .target = target, .optimize = optimize });
            const bridge_contracts_module = b.createModule(.{
                .root_source_file = b.path("src/bridge_contracts.zig"),
            });
            addMinifiedJsImports(bridge_contracts_module);
            const injected_js_tests = b.addTest(.{
                .root_module = b.createModule(.{
                    .root_source_file = b.path("test/injected_js_test.zig"),
                    .target = target,
                    .optimize = optimize,
                    .imports = &.{
                        .{ .name = "js", .module = js_dep.module("js") },
                        // The native halves of the contracts under test. The
                        // test drives the real craft-bridge.js and then decodes
                        // what it posted with the very code the bridge
                        // dispatches to, so a rename on either side fails the
                        // build rather than silently producing a menu nobody
                        // can click (#27, #31) or a hotkey that never fires
                        // (#47). One module, because both reach
                        // `bridge_error.zig` — see the file's own comment.
                        .{ .name = "bridge_contracts", .module = bridge_contracts_module },
                    },
                }),
            });
            // Passed in by name rather than reached with a relative
            // `@embedFile`: a test module cannot embed files outside its own
            // package path, and these are the exact minified bytes the binary injects.
            injected_js_tests.root_module.addAnonymousImport("craft-gestures.js", .{
                .root_source_file = minified_js_files.?.gestures,
            });
            injected_js_tests.root_module.addAnonymousImport("craft-bridge.js", .{
                .root_source_file = minified_js_files.?.bridge,
            });
            injected_js_tests.root_module.addAnonymousImport("craft-window-chrome.js", .{
                .root_source_file = minified_js_files.?.window_chrome,
            });

            const run_injected_js_tests = b.addRunArtifact(injected_js_tests);
            b.step("test-js", "Run craft's injected JavaScript against zig-js")
                .dependOn(&run_injected_js_tests.step);
            js_test_run = run_injected_js_tests;
        }
    }

    const test_step = b.step("test", "Run all unit tests");
    const js_minify_tests = b.addTest(.{ .name = "js-minify-tests", .root_module = b.createModule(.{
        .root_source_file = b.path("src/js_minify.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    test_step.dependOn(&b.addRunArtifact(js_minify_tests).step);
    const ios_features_tests = b.addTest(.{ .name = "ios-features-tests", .root_module = b.createModule(.{
        .root_source_file = b.path("src/ios_features.zig"),
        .target = target,
        .optimize = optimize,
    }) });
    test_step.dependOn(&b.addRunArtifact(ios_features_tests).step);
    const backend_lifecycle_tests = b.addTest(.{ .name = "backend-lifecycle-tests", .root_module = b.createModule(.{
        .root_source_file = b.path("src/backend_lifecycle.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    }) });
    const run_backend_lifecycle_tests = b.addRunArtifact(backend_lifecycle_tests);
    test_step.dependOn(&run_backend_lifecycle_tests.step);
    b.step("test:backend-lifecycle", "Verify graceful backend exit and forced termination bounds").dependOn(&run_backend_lifecycle_tests.step);
    // main.zig's public import alone does not make Zig discover these tests.
    // Exercise the same backend as the shipped CLI, including disabled builds.
    const runtime_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/js_runtime.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{.{ .name = "js_backend", .module = js_backend_module }},
        }),
    });
    const run_runtime_tests = b.addRunArtifact(runtime_tests);
    test_step.dependOn(&run_runtime_tests.step);
    b.step("test-js-runtime", "Verify one-shot JavaScript results and safe exception diagnostics")
        .dependOn(&run_runtime_tests.step);
    // A quick host gate for artifacts that link the desktop reply path by hand.
    // The complete test step below also runs all four.
    const menubar_native_step = b.step("test-menubar-native", "Verify native menu bar linkage and host bridge consumers");
    if (target_os == .macos) {
        menubar_native_step.dependOn(&run_ios_surface_tests.step);
        menubar_native_step.dependOn(&run_ios_module_tests.step);
        menubar_native_step.dependOn(&run_system_tray_tests.step);
        menubar_native_step.dependOn(&run_system_tray_benchmark.step);
    }
    const metal_surface_step = b.step("test-metal-surface", "Verify bounded native Metal presentation and drawable pixels");
    const metal_layout_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/metal_surface.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    const run_metal_layout = b.addRunArtifact(metal_layout_tests);
    metal_surface_step.dependOn(&run_metal_layout.step);
    test_step.dependOn(&run_metal_layout.step);
    test_step.dependOn(&run_host_fixture.step);
    const vulkan_surface_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/vulkan_surface.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    }) });
    const run_vulkan_surface_tests = b.addRunArtifact(vulkan_surface_tests);
    b.step("test:vulkan-surface", "Verify native Vulkan ownership and frame validation").dependOn(&run_vulkan_surface_tests.step);
    test_step.dependOn(&run_vulkan_surface_tests.step);
    const screen_sharing_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/sharing_accessibility.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    const run_screen_sharing_tests = b.addRunArtifact(screen_sharing_tests);
    b.step("test:screen-sharing", "Test native sharing indicator matching").dependOn(&run_screen_sharing_tests.step);
    test_step.dependOn(&run_screen_sharing_tests.step);
    test_step.dependOn(&run_lib_unit_tests.step);
    if (js_test_run) |run| test_step.dependOn(&run.step);
    test_step.dependOn(&run_api_tests.step);
    test_step.dependOn(&run_mobile_tests.step);
    // Darwin only. `objc_runtime.zig` resolves `objc` to an empty struct off
    // Apple platforms, so `ios.zig` cannot compile on Linux at all — `objc.id`
    // is not a member of `struct {}`. Forcing analysis of every iOS
    // declaration there asks the compiler to check code that has no meaning on
    // the target, and CI is right to refuse.
    //
    // The conformance gate is not gated the same way: it scans source text and
    // touches no platform types, so it runs everywhere.
    if (target.result.os.tag.isDarwin()) {
        test_step.dependOn(&run_ios_surface_tests.step);
        test_step.dependOn(&run_ios_module_tests.step);
        const objc_return_tests = b.addTest(.{
            .root_module = b.createModule(.{
                .root_source_file = b.path("test/objc_struct_return_test.zig"),
                .target = target,
                .optimize = optimize,
                .link_libc = true,
            }),
        });
        objc_return_tests.root_module.addAnonymousImport("objc_runtime", .{ .root_source_file = b.path("src/objc_runtime.zig") });
        objc_return_tests.root_module.addCSourceFile(.{ .file = b.path("test/fixtures/objc_struct_return.m"), .flags = &.{"-fno-objc-arc"} });
        objc_return_tests.root_module.linkFramework("Foundation", .{});
        objc_return_tests.root_module.linkFramework("CoreGraphics", .{});
        applySdkPaths(b, objc_return_tests.root_module, macos_sdk);
        const run_objc_returns = b.addRunArtifact(objc_return_tests);
        b.step("test-objc-runtime", "Test native Objective-C structure returns").dependOn(&run_objc_returns.step);
        test_step.dependOn(&run_objc_returns.step);
        if (target.result.os.tag == .macos) {
            const metal_surface_fixture = b.addExecutable(.{
                .name = "craft-metal-surface-test",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("test/metal_surface_test.zig"),
                    .target = target,
                    .optimize = optimize,
                    .link_libc = true,
                    .imports = &.{.{ .name = "craft", .module = craft_module }},
                }),
            });
            metal_surface_fixture.root_module.linkFramework("Cocoa", .{});
            metal_surface_fixture.root_module.linkFramework("Metal", .{});
            metal_surface_fixture.root_module.linkFramework("QuartzCore", .{});
            applySdkPaths(b, metal_surface_fixture.root_module, macos_sdk);
            const run_metal_surface = b.addRunArtifact(metal_surface_fixture);
            metal_surface_step.dependOn(&run_metal_surface.step);
            test_step.dependOn(&run_metal_surface.step);
        }
    }
    test_step.dependOn(&run_ios_conformance_tests.step);
    test_step.dependOn(&run_jni_tests.step);
    test_step.dependOn(&run_bridge_surface_tests.step);
    test_step.dependOn(&run_power_tests.step);
    test_step.dependOn(&run_android_conformance_tests.step);
    test_step.dependOn(&run_android_bridge_tests.step);
    test_step.dependOn(&run_android_escaping_tests.step);
    test_step.dependOn(&run_android_declines_tests.step);
    test_step.dependOn(&run_menubar_tests.step);
    test_step.dependOn(&run_components_tests.step);
    test_step.dependOn(&run_gpu_tests.step);
    test_step.dependOn(&run_system_tests.step);
    test_step.dependOn(&run_profiler_tests.step);
    test_step.dependOn(&run_memory_tests.step);
    test_step.dependOn(&run_lifecycle_tests.step);
    test_step.dependOn(&run_shortcuts_tests.step);
    test_step.dependOn(&run_hotreload_tests.step);
    test_step.dependOn(&run_async_tests.step);
    test_step.dependOn(&run_events_tests.step);
    test_step.dependOn(&run_bridge_tests.step);
    test_step.dependOn(&run_devmode_tests.step);
    test_step.dependOn(&run_renderer_tests.step);
    test_step.dependOn(&run_graphics_tests.step);
    test_step.dependOn(&run_log_tests.step);
    test_step.dependOn(&run_theme_tests.step);
    test_step.dependOn(&run_animation_tests.step);
    test_step.dependOn(&run_cli_tests.step);
    test_step.dependOn(&run_native_sidebar_tests.step);
    test_step.dependOn(&run_space_list_tests.step);
    test_step.dependOn(&run_local_tls_tests.step);
    test_step.dependOn(&run_keychain_tests.step);
    test_step.dependOn(&run_keychain_bridge_tests.step);
    test_step.dependOn(&run_menu_roles_tests.step);
    test_step.dependOn(&run_menu_keys_tests.step);
    test_step.dependOn(&run_capabilities_tests.step);
    test_step.dependOn(&run_compat_mutex_tests.step);
    test_step.dependOn(&run_bridge_log_tests.step);
    test_step.dependOn(&run_log_unit_tests.step);
    test_step.dependOn(&run_bridge_shell_tests.step);
    test_step.dependOn(&run_bridge_haptics_tests.step);
    test_step.dependOn(&run_audio_tests.step);
    test_step.dependOn(&run_bridge_fs_tests.step);
    test_step.dependOn(&run_apple_script_json_tests.step);
    test_step.dependOn(&run_bridge_apple_script_tests.step);
    test_step.dependOn(&run_window_lifecycle_tests.step);
    test_step.dependOn(&run_window_registry_tests.step);
    test_step.dependOn(&run_window_context_tests.step);
    test_step.dependOn(&run_window_reply_target_tests.step);
    test_step.dependOn(&run_desktop_window_registry_tests.step);
    test_step.dependOn(&run_desktop_window_controls_tests.step);
    test_step.dependOn(&run_desktop_window_evaluations_tests.step);
    test_step.dependOn(&run_desktop_bridge_envelope_tests.step);
    test_step.dependOn(&run_desktop_bridge_text_tests.step);
    test_step.dependOn(&run_desktop_menu_tests.step);
    test_step.dependOn(&run_desktop_dialog_tests.step);
    test_step.dependOn(&run_desktop_instance_tests.step);
    test_step.dependOn(&run_desktop_deep_link_tests.step);
    test_step.dependOn(&run_desktop_window_events_tests.step);
    test_step.dependOn(&run_desktop_window_reads_tests.step);
    test_step.dependOn(&run_desktop_script_encoding_tests.step);
    test_step.dependOn(&run_external_link_tests.step);
    test_step.dependOn(&run_shell_url_tests.step);
    test_step.dependOn(&run_bridge_origin_tests.step);
    test_step.dependOn(&run_desktop_capabilities_tests.step);
    test_step.dependOn(&run_window_vibrancy_tests.step);
    test_step.dependOn(&run_webview_recovery_tests.step);
    test_step.dependOn(&run_request_context_tests.step);
    test_step.dependOn(&run_notification_actions_tests.step);
    test_step.dependOn(&run_cli_unit_tests.step);
    test_step.dependOn(&run_lifecycle_policy_tests.step);
    test_step.dependOn(&run_popover_geometry_tests.step);
    test_step.dependOn(&run_menubar_layout_tests.step);
    // macOS only: the registry describes the dispatch chain in macos.zig, and
    // compiling it elsewhere drags the whole native graph into a test binary
    // for a platform it does not describe.
    if (target_os == .macos) test_step.dependOn(&run_capability_conformance.step);
    test_step.dependOn(&run_prefs_tests.step);
    test_step.dependOn(&run_prefs_macos_tests.step);
    test_step.dependOn(&run_prefs_file_tests.step);
    test_step.dependOn(&run_key_codes_tests.step);
    test_step.dependOn(&run_accelerator_tests.step);
    test_step.dependOn(&run_macos_hotkey_tests.step);
    test_step.dependOn(&run_macos_keystroke_tap_tests.step);
    test_step.dependOn(&run_bridge_keystroke_tap_tests.step);
    test_step.dependOn(&run_shortcut_registry_tests.step);
    test_step.dependOn(&run_config_tests.step);
    test_step.dependOn(&run_ipc_tests.step);
    test_step.dependOn(&run_performance_tests.step);
    test_step.dependOn(&run_button_tests.step);
    test_step.dependOn(&run_text_input_tests.step);
    test_step.dependOn(&run_chart_tests.step);
    test_step.dependOn(&run_media_player_tests.step);
    test_step.dependOn(&run_code_editor_tests.step);
    test_step.dependOn(&run_tabs_tests.step);
    test_step.dependOn(&run_modal_tests.step);
    test_step.dependOn(&run_progress_bar_tests.step);
    test_step.dependOn(&run_dropdown_tests.step);
    test_step.dependOn(&run_toast_tests.step);
    test_step.dependOn(&run_tree_view_tests.step);
    test_step.dependOn(&run_date_picker_tests.step);
    test_step.dependOn(&run_data_grid_tests.step);
    test_step.dependOn(&run_tooltip_tests.step);
    test_step.dependOn(&run_slider_tests.step);
    test_step.dependOn(&run_autocomplete_tests.step);
    test_step.dependOn(&run_color_picker_tests.step);
    test_step.dependOn(&run_error_context_tests.step);
    test_step.dependOn(&run_benchmark_tests.step);
    test_step.dependOn(&run_system_tray_tests.step);
    test_step.dependOn(&run_system_tray_benchmark.step);
    test_step.dependOn(&run_database_tests.step);

    // Individual test steps
    const test_api_step = b.step("test:api", "Run API tests");
    test_api_step.dependOn(&run_api_tests.step);

    const test_mobile_step = b.step("test:mobile", "Run Mobile tests");
    test_mobile_step.dependOn(&run_mobile_tests.step);

    const test_ios_step = b.step("test:ios", "Run the iOS surface gate");
    if (target.result.os.tag.isDarwin()) {
        test_ios_step.dependOn(&run_ios_surface_tests.step);
        test_ios_step.dependOn(&run_ios_module_tests.step);
    }
    test_ios_step.dependOn(&run_ios_conformance_tests.step);
    test_ios_step.dependOn(&run_bridge_surface_tests.step);

    const test_menubar_step = b.step("test:menubar", "Run Menubar tests");
    test_menubar_step.dependOn(&run_menubar_tests.step);

    const test_components_step = b.step("test:components", "Run Components tests");
    test_components_step.dependOn(&run_components_tests.step);

    const test_gpu_step = b.step("test:gpu", "Run GPU tests");
    test_gpu_step.dependOn(&run_gpu_tests.step);

    const test_system_step = b.step("test:system", "Run System tests");
    test_system_step.dependOn(&run_system_tests.step);

    const test_profiler_step = b.step("test:profiler", "Run Profiler tests");
    test_profiler_step.dependOn(&run_profiler_tests.step);

    const test_memory_step = b.step("test:memory", "Run Memory tests");
    test_memory_step.dependOn(&run_memory_tests.step);

    const test_lifecycle_step = b.step("test:lifecycle", "Run Lifecycle tests");
    test_lifecycle_step.dependOn(&run_lifecycle_tests.step);

    const test_shortcuts_step = b.step("test:shortcuts", "Run Shortcuts tests");
    test_shortcuts_step.dependOn(&run_shortcuts_tests.step);

    const test_hotreload_step = b.step("test:hotreload", "Run Hot Reload tests");
    test_hotreload_step.dependOn(&run_hotreload_tests.step);

    const test_async_step = b.step("test:async", "Run Async tests");
    test_async_step.dependOn(&run_async_tests.step);

    const test_events_step = b.step("test:events", "Run Events tests");
    test_events_step.dependOn(&run_events_tests.step);

    const test_bridge_step = b.step("test:bridge", "Run Bridge tests");
    test_bridge_step.dependOn(&run_bridge_tests.step);

    const test_devmode_step = b.step("test:devmode", "Run Dev Mode tests");
    test_devmode_step.dependOn(&run_devmode_tests.step);

    const test_renderer_step = b.step("test:renderer", "Run Renderer tests");
    test_renderer_step.dependOn(&run_renderer_tests.step);
    const test_graphics_step = b.step("test:graphics", "Run standalone raster core tests");
    test_graphics_step.dependOn(&run_graphics_tests.step);

    const test_log_step = b.step("test:log", "Run Log tests");
    test_log_step.dependOn(&run_log_tests.step);

    const test_theme_step = b.step("test:theme", "Run Theme tests");
    test_theme_step.dependOn(&run_theme_tests.step);

    const test_animation_step = b.step("test:animation", "Run Animation tests");
    test_animation_step.dependOn(&run_animation_tests.step);

    const test_cli_step = b.step("test:cli", "Run CLI tests");
    test_cli_step.dependOn(&run_cli_tests.step);

    const test_native_sidebar_step = b.step("test:native-sidebar", "Run Native Sidebar tests");
    test_native_sidebar_step.dependOn(&run_native_sidebar_tests.step);

    const test_space_list_step = b.step("test:space-list", "Run Space List tests");
    test_space_list_step.dependOn(&run_space_list_tests.step);

    const test_local_tls_step = b.step("test:local-tls", "Run local development TLS tests");
    test_local_tls_step.dependOn(&run_local_tls_tests.step);

    const test_menu_roles_step = b.step("test:menu-roles", "Run menu role table tests");
    test_menu_roles_step.dependOn(&run_menu_roles_tests.step);

    const test_capabilities_step = b.step("test:capabilities", "Run capability registry tests");
    test_capabilities_step.dependOn(&run_capabilities_tests.step);
    test_capabilities_step.dependOn(&run_capability_conformance.step);

    const test_prefs_step = b.step("test:prefs", "Run preference store tests");
    test_prefs_step.dependOn(&run_prefs_tests.step);
    test_prefs_step.dependOn(&run_prefs_macos_tests.step);
    test_prefs_step.dependOn(&run_prefs_file_tests.step);

    const test_key_codes_step = b.step("test:key-codes", "Run key code table tests");
    test_key_codes_step.dependOn(&run_key_codes_tests.step);

    const test_accelerator_step = b.step("test:accelerator", "Run accelerator parsing tests");
    test_accelerator_step.dependOn(&run_accelerator_tests.step);
    test_accelerator_step.dependOn(&run_macos_hotkey_tests.step);

    const test_shortcut_registry_step = b.step("test:shortcut-registry", "Run global shortcut registry tests");
    test_shortcut_registry_step.dependOn(&run_shortcut_registry_tests.step);

    const test_keystroke_tap_step = b.step("test:keystroke-tap", "Run macOS global keystroke tap tests");
    test_keystroke_tap_step.dependOn(&run_macos_keystroke_tap_tests.step);
    test_keystroke_tap_step.dependOn(&run_bridge_keystroke_tap_tests.step);

    const test_config_step = b.step("test:config", "Run Config tests");
    test_config_step.dependOn(&run_config_tests.step);

    const test_ipc_step = b.step("test:ipc", "Run IPC tests");
    test_ipc_step.dependOn(&run_ipc_tests.step);

    const test_performance_step = b.step("test:performance", "Run Performance tests");
    test_performance_step.dependOn(&run_performance_tests.step);

    const test_button_step = b.step("test:button", "Run Button component tests");
    test_button_step.dependOn(&run_button_tests.step);

    const test_text_input_step = b.step("test:text_input", "Run TextInput component tests");
    test_text_input_step.dependOn(&run_text_input_tests.step);

    const test_chart_step = b.step("test:chart", "Run Chart component tests");
    test_chart_step.dependOn(&run_chart_tests.step);

    const test_media_player_step = b.step("test:media_player", "Run MediaPlayer component tests");
    test_media_player_step.dependOn(&run_media_player_tests.step);

    const test_code_editor_step = b.step("test:code_editor", "Run CodeEditor component tests");
    test_code_editor_step.dependOn(&run_code_editor_tests.step);

    const test_tabs_step = b.step("test:tabs", "Run Tabs component tests");
    test_tabs_step.dependOn(&run_tabs_tests.step);

    const test_modal_step = b.step("test:modal", "Run Modal component tests");
    test_modal_step.dependOn(&run_modal_tests.step);

    const test_progress_bar_step = b.step("test:progress_bar", "Run ProgressBar component tests");
    test_progress_bar_step.dependOn(&run_progress_bar_tests.step);

    const test_dropdown_step = b.step("test:dropdown", "Run Dropdown component tests");
    test_dropdown_step.dependOn(&run_dropdown_tests.step);

    const test_toast_step = b.step("test:toast", "Run Toast component tests");
    test_toast_step.dependOn(&run_toast_tests.step);

    const test_tree_view_step = b.step("test:tree_view", "Run TreeView component tests");
    test_tree_view_step.dependOn(&run_tree_view_tests.step);

    const test_date_picker_step = b.step("test:date_picker", "Run DatePicker component tests");
    test_date_picker_step.dependOn(&run_date_picker_tests.step);

    const test_data_grid_step = b.step("test:data_grid", "Run DataGrid component tests");
    test_data_grid_step.dependOn(&run_data_grid_tests.step);

    const test_tooltip_step = b.step("test:tooltip", "Run Tooltip component tests");
    test_tooltip_step.dependOn(&run_tooltip_tests.step);

    const test_slider_step = b.step("test:slider", "Run Slider component tests");
    test_slider_step.dependOn(&run_slider_tests.step);

    const test_autocomplete_step = b.step("test:autocomplete", "Run Autocomplete component tests");
    test_autocomplete_step.dependOn(&run_autocomplete_tests.step);

    const test_color_picker_step = b.step("test:color_picker", "Run ColorPicker component tests");
    test_color_picker_step.dependOn(&run_color_picker_tests.step);

    const test_error_context_step = b.step("test:error_context", "Run ErrorContext tests");
    test_error_context_step.dependOn(&run_error_context_tests.step);

    const test_benchmark_step = b.step("test:benchmark", "Run Benchmark tests");
    test_benchmark_step.dependOn(&run_benchmark_tests.step);

    const test_database_step = b.step("test:database", "Run Database tests");
    test_database_step.dependOn(&run_database_tests.step);

    // Cross-compilation helpers
    const build_linux = b.step("build-linux", "Build for Linux");
    const build_windows = b.step("build-windows", "Build for Windows");
    const build_macos = b.step("build-macos", "Build for macOS");
    const build_all = b.step("build-all", "Build for all platforms");

    // Linux target
    const linux_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .linux,
        .abi = .gnu,
    });

    const linux_exe = b.addExecutable(.{
        .name = "craft-linux",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/minimal.zig"),
            .target = linux_target,
            .optimize = optimize,
            .strip = if (!debug_build) true else null,
            .unwind_tables = if (!debug_build) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });
    if (!debug_build) {
        linux_exe.link_gc_sections = true;
        if (lto_option) {
            linux_exe.use_lld = true;
            linux_exe.lto = .full;
        }
    }
    linkPlatformLibraries(b, linux_exe.root_module, .linux, null);

    const linux_install = b.addInstallArtifact(linux_exe, .{});
    build_linux.dependOn(&linux_install.step);
    build_all.dependOn(&linux_install.step);

    // Windows target
    const windows_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .windows,
        .abi = .gnu,
    });

    const windows_exe = b.addExecutable(.{
        .name = "craft-windows",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/minimal.zig"),
            .target = windows_target,
            .optimize = optimize,
            .strip = if (!debug_build) true else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });
    if (!debug_build) {
        windows_exe.link_gc_sections = true;
        if (lto_option) {
            windows_exe.use_lld = true;
            windows_exe.lto = .full;
        }
    }
    windows_exe.win32_manifest = b.path("src/windows/craft.manifest");
    linkPlatformLibraries(b, windows_exe.root_module, .windows, null);

    const windows_install = b.addInstallArtifact(windows_exe, .{});
    build_windows.dependOn(&windows_install.step);
    build_all.dependOn(&windows_install.step);

    // macOS target
    const macos_target = b.resolveTargetQuery(.{
        .cpu_arch = .aarch64,
        .os_tag = .macos,
    });

    const macos_exe = b.addExecutable(.{
        .name = "craft-macos",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/minimal.zig"),
            .target = macos_target,
            .optimize = optimize,
            .strip = if (!debug_build) true else null,
            .unwind_tables = if (!debug_build) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
                .{ .name = "build_options", .module = build_options.createModule() },
            },
        }),
    });
    if (!debug_build) {
        macos_exe.link_gc_sections = true;
        if (lto_option) {
            macos_exe.use_lld = true;
            macos_exe.lto = .full;
        }
    }
    linkPlatformLibraries(b, macos_exe.root_module, .macos, macos_sdk);

    const macos_install = b.addInstallArtifact(macos_exe, .{});
    build_macos.dependOn(&macos_install.step);
    build_all.dependOn(&macos_install.step);

    // ========================================================================
    // iOS Build Targets
    // ========================================================================

    const build_ios = b.step("build-ios", "Build for iOS (device)");
    const build_ios_simulator = b.step("build-ios-simulator", "Build for iOS Simulator");
    const build_ios_all = b.step("build-ios-all", "Build for iOS (device + simulator)");
    const ios_permissions = @import("src/ios_permissions.zig");
    const ios_features = @import("src/ios_features.zig");
    const ios_permission_mask = ios_permissions.parse(b.option([]const u8, "ios-permissions", "iOS API profile: all, none, or comma-separated permission names") orelse "all") catch
        @panic("Invalid -Dios-permissions: use all, none, or unique lowercase permission names");
    const ios_feature_mask = ios_features.parse(b.option([]const u8, "ios-features", "iOS non-permission feature profile: all, core/none, or comma-separated feature names") orelse "all") catch
        @panic("Invalid -Dios-features: use all, core, none, or unique lowercase feature names");
    const ios_db_enabled = ios_features.includes(ios_feature_mask, .db);
    const ios_permission_options = b.addOptions();
    ios_permission_options.addOption(u16, "mask", ios_permission_mask);
    ios_permission_options.addOption(u16, "feature_mask", ios_feature_mask);
    const ios_profile = b.addWriteFiles().add("ios-permissions.json", b.fmt("{{\"version\":1,\"mask\":{d}}}\n", .{ios_permission_mask}));
    const install_ios_profile = b.addInstallFileWithDir(ios_profile, .lib, "ios-permissions.json");
    build_ios.dependOn(&install_ios_profile.step);
    build_ios_simulator.dependOn(&install_ios_profile.step);
    build_ios_all.dependOn(&install_ios_profile.step);

    // iOS Device (arm64)
    const ios_device_target = b.resolveTargetQuery(.{
        .cpu_arch = .aarch64,
        .os_tag = .ios,
    });

    const ios_device_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "craft-ios",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/ios_main.zig"),
            .target = ios_device_target,
            .optimize = optimize,
            .unwind_tables = if (!debug_build) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    // Linked by clang/swiftc, not by Zig, so the compiler-rt intrinsics Zig
    // code needs (f128 soft-float from std.json's number parsing, among
    // others) must travel inside the archive — no later link step provides
    // them, and the failure is undefined symbols in whoever consumes the lib.
    ios_device_lib.bundle_compiler_rt = true;
    ios_device_lib.root_module.addOptions("ios-permission-options", ios_permission_options);
    addMinifiedJsImports(ios_device_lib.root_module);
    // The db actions run on the vendored SQLite, same flags as every other
    // target — an iOS archive without it would push the whole amalgamation
    // onto the consuming app's build instead.
    if (ios_db_enabled) {
        if (iosSdkPath(b, "iphoneos")) |sdk_path| {
            ios_device_lib.root_module.addCSourceFile(.{
                .file = b.path("vendor/sqlite/sqlite3.c"),
                .flags = sqlite_c_flags,
            });
            ios_device_lib.root_module.addIncludePath(b.path("vendor/sqlite"));
            applySdkPaths(b, ios_device_lib.root_module, sdk_path);
        } else {
            // No xcrun: the archive ships without sqlite and the db actions
            // resolve as undefined symbols at app link — loud, not silent.
        }
    } else if (iosSdkPath(b, "iphoneos")) |sdk_path| {
        applySdkPaths(b, ios_device_lib.root_module, sdk_path);
    }
    ios_device_lib.step.dependOn(&bridge_js_wf.step);
    ios_device_lib.root_module.link_libc = true;
    // Frameworks are linked at the app level in Xcode, not in the static library
    const ios_device_install = b.addInstallArtifact(ios_device_lib, .{});
    build_ios.dependOn(&ios_device_install.step);
    build_ios_all.dependOn(&ios_device_install.step);

    // iOS Simulator (arm64 for Apple Silicon Macs)
    const ios_sim_arm64_target = b.resolveTargetQuery(.{
        .cpu_arch = .aarch64,
        .os_tag = .ios,
        .abi = .simulator,
    });

    const ios_sim_arm64_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "craft-ios-simulator-arm64",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/ios_main.zig"),
            .target = ios_sim_arm64_target,
            .optimize = optimize,
            .unwind_tables = if (!debug_build) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    // Linked by clang/swiftc, not by Zig, so the compiler-rt intrinsics Zig
    // code needs (f128 soft-float from std.json's number parsing, among
    // others) must travel inside the archive — no later link step provides
    // them, and the failure is undefined symbols in whoever consumes the lib.
    ios_sim_arm64_lib.bundle_compiler_rt = true;
    ios_sim_arm64_lib.root_module.addOptions("ios-permission-options", ios_permission_options);
    addMinifiedJsImports(ios_sim_arm64_lib.root_module);
    // The db actions run on the vendored SQLite, same flags as every other
    // target — an iOS archive without it would push the whole amalgamation
    // onto the consuming app's build instead.
    if (ios_db_enabled) {
        if (iosSdkPath(b, "iphonesimulator")) |sdk_path| {
            ios_sim_arm64_lib.root_module.addCSourceFile(.{
                .file = b.path("vendor/sqlite/sqlite3.c"),
                .flags = sqlite_c_flags,
            });
            ios_sim_arm64_lib.root_module.addIncludePath(b.path("vendor/sqlite"));
            applySdkPaths(b, ios_sim_arm64_lib.root_module, sdk_path);
        } else {
            // No xcrun: the archive ships without sqlite and the db actions
            // resolve as undefined symbols at app link — loud, not silent.
        }
    } else if (iosSdkPath(b, "iphonesimulator")) |sdk_path| {
        applySdkPaths(b, ios_sim_arm64_lib.root_module, sdk_path);
    }
    ios_sim_arm64_lib.step.dependOn(&bridge_js_wf.step);
    ios_sim_arm64_lib.root_module.link_libc = true;
    const ios_sim_arm64_install = b.addInstallArtifact(ios_sim_arm64_lib, .{});
    build_ios_simulator.dependOn(&ios_sim_arm64_install.step);
    build_ios_all.dependOn(&ios_sim_arm64_install.step);

    // iOS Simulator (x86_64 for Intel Macs)
    const ios_sim_x64_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .ios,
        .abi = .simulator,
    });

    const ios_sim_x64_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "craft-ios-simulator-x64",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/ios_main.zig"),
            .target = ios_sim_x64_target,
            .optimize = optimize,
            .unwind_tables = if (!debug_build) .none else null,
            .omit_frame_pointer = if (small_build) true else null,
            .error_tracing = if (!debug_build) false else null,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    // Linked by clang/swiftc, not by Zig, so the compiler-rt intrinsics Zig
    // code needs (f128 soft-float from std.json's number parsing, among
    // others) must travel inside the archive — no later link step provides
    // them, and the failure is undefined symbols in whoever consumes the lib.
    ios_sim_x64_lib.bundle_compiler_rt = true;
    ios_sim_x64_lib.root_module.addOptions("ios-permission-options", ios_permission_options);
    addMinifiedJsImports(ios_sim_x64_lib.root_module);
    // The db actions run on the vendored SQLite, same flags as every other
    // target — an iOS archive without it would push the whole amalgamation
    // onto the consuming app's build instead.
    if (ios_db_enabled) {
        if (iosSdkPath(b, "iphonesimulator")) |sdk_path| {
            ios_sim_x64_lib.root_module.addCSourceFile(.{
                .file = b.path("vendor/sqlite/sqlite3.c"),
                .flags = sqlite_c_flags,
            });
            ios_sim_x64_lib.root_module.addIncludePath(b.path("vendor/sqlite"));
            applySdkPaths(b, ios_sim_x64_lib.root_module, sdk_path);
        } else {
            // No xcrun: the archive ships without sqlite and the db actions
            // resolve as undefined symbols at app link — loud, not silent.
        }
    } else if (iosSdkPath(b, "iphonesimulator")) |sdk_path| {
        applySdkPaths(b, ios_sim_x64_lib.root_module, sdk_path);
    }
    ios_sim_x64_lib.step.dependOn(&bridge_js_wf.step);
    ios_sim_x64_lib.root_module.link_libc = true;
    const ios_sim_x64_install = b.addInstallArtifact(ios_sim_x64_lib, .{});
    build_ios_simulator.dependOn(&ios_sim_x64_install.step);
    build_ios_all.dependOn(&ios_sim_x64_install.step);

    // Web-to-native example for iOS
    const build_web_to_native_ios = b.step("build-web-to-native-ios", "Build web-to-native example for iOS");

    const web_to_native_ios_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "web-to-native-ios",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/web_to_native/main.zig"),
            .target = ios_device_target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    const web_to_native_ios_install = b.addInstallArtifact(web_to_native_ios_lib, .{});
    build_web_to_native_ios.dependOn(&web_to_native_ios_install.step);

    // ========================================================================
    // File Dialogs Example
    // ========================================================================

    const run_dialogs = b.step("run-dialogs", "Run the file dialogs example");

    const dialogs_exe = b.addExecutable(.{
        .name = "file-dialogs-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/file_dialogs/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    dialogs_exe.root_module.linkFramework("Cocoa", .{});
    dialogs_exe.root_module.linkFramework("WebKit", .{});
    dialogs_exe.root_module.link_libc = true;

    const run_dialogs_cmd = b.addRunArtifact(dialogs_exe);
    run_dialogs.dependOn(&run_dialogs_cmd.step);

    // ========================================================================
    // Notifications Example
    // ========================================================================

    const run_notifications = b.step("run-notifications", "Run the notifications example");

    const notifications_exe = b.addExecutable(.{
        .name = "notifications-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/notifications/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    notifications_exe.root_module.linkFramework("Cocoa", .{});
    notifications_exe.root_module.linkFramework("WebKit", .{});
    notifications_exe.root_module.link_libc = true;

    const run_notifications_cmd = b.addRunArtifact(notifications_exe);
    run_notifications.dependOn(&run_notifications_cmd.step);

    // ========================================================================
    // System Tray Example
    // ========================================================================

    const run_tray = b.step("run-tray", "Run the system tray example");

    const tray_exe = b.addExecutable(.{
        .name = "tray-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/system_tray/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    tray_exe.root_module.linkFramework("Cocoa", .{});
    tray_exe.root_module.linkFramework("WebKit", .{});
    tray_exe.root_module.link_libc = true;

    const run_tray_cmd = b.addRunArtifact(tray_exe);
    run_tray.dependOn(&run_tray_cmd.step);

    // ========================================================================
    // Clipboard Example
    // ========================================================================

    const run_clipboard = b.step("run-clipboard", "Run the clipboard example");

    const clipboard_exe = b.addExecutable(.{
        .name = "clipboard-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/clipboard/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    clipboard_exe.root_module.linkFramework("Cocoa", .{});
    clipboard_exe.root_module.linkFramework("WebKit", .{});
    clipboard_exe.root_module.link_libc = true;

    const run_clipboard_cmd = b.addRunArtifact(clipboard_exe);
    run_clipboard.dependOn(&run_clipboard_cmd.step);

    // ========================================================================
    // Hot Reload Example
    // ========================================================================

    const run_hotreload = b.step("run-hotreload", "Run the hot reload example");

    const hotreload_exe = b.addExecutable(.{
        .name = "hotreload-example",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/hot_reload/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    hotreload_exe.root_module.linkFramework("Cocoa", .{});
    hotreload_exe.root_module.linkFramework("WebKit", .{});
    hotreload_exe.root_module.link_libc = true;

    const run_hotreload_cmd = b.addRunArtifact(hotreload_exe);
    run_hotreload.dependOn(&run_hotreload_cmd.step);

    // ========================================================================
    // Android Build Targets
    // ========================================================================

    const build_android = b.step("build-android", "Build for Android (arm64)");
    const build_android_x86 = b.step("build-android-x86", "Build for Android (x86_64)");
    const build_android_all = b.step("build-android-all", "Build for Android (all architectures)");

    // Android Device (arm64)
    const android_arm64_target = b.resolveTargetQuery(.{
        .cpu_arch = .aarch64,
        .os_tag = .linux,
        .abi = .android,
        // Named explicitly, because Zig's default is 29 and the stubs this
        // links against come from the API-26 directory. A target and a sysroot
        // that disagree is how a library binds a symbol the device does not
        // have.
        .android_api_level = android_api_level,
    });

    const android_arm64_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "craft-android-arm64",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/android.zig"),
            .target = android_arm64_target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    android_arm64_lib.root_module.link_libc = true;

    const android_arm64_install = b.addInstallArtifact(android_arm64_lib, .{});
    build_android.dependOn(&android_arm64_install.step);
    build_android_all.dependOn(&android_arm64_install.step);

    // The JNI library, and it has to be shared where the one above is static.
    // `System.loadLibrary("craft")` resolves `libcraft.so` through the dynamic
    // loader; a `.a` is not loadable at runtime at all, so a static build of
    // this would produce an artifact no Kotlin could ever call into.
    //
    // Rooted at `android_dispatch.zig` rather than `android.zig`: the seam is
    // the library's entry point — it owns `JNI_OnLoad` and reaches every
    // module it can route to — while `android.zig` is the CraftActivity API,
    // a different thing that happens to target the same OS.
    //
    // The name is what Kotlin passes to loadLibrary, so it is `craft` and not
    // the arch-suffixed name beside it: the loader picks the ABI directory,
    // and a per-arch name would make the Kotlin need to know its own
    // architecture.
    if (android_ndk) |ndk| {
        const android_arm64_jni = b.addLibrary(.{
            .linkage = .dynamic,
            .name = "craft",
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/android_dispatch.zig"),
                .target = android_arm64_target,
                .optimize = optimize,
                .unwind_tables = if (!debug_build) .none else null,
                .omit_frame_pointer = if (small_build) true else null,
                .error_tracing = if (!debug_build) false else null,
            }),
        });
        if (!debug_build) android_arm64_jni.link_gc_sections = true;
        linkAndroidLibc(b, android_arm64_jni, ndk, "aarch64-linux-android");

        const android_arm64_jni_install = installAndroidJni(b, android_arm64_jni, ndk, "arm64-v8a", debug_build);
        build_android.dependOn(android_arm64_jni_install);
        build_android_all.dependOn(android_arm64_jni_install);
    } else {
        // Not built at all rather than built without bionic. The library would
        // compile, install, ship in the APK and then fail at `dlopen` with two
        // unresolved symbols, at which point `CraftNative` catches the
        // `UnsatisfiedLinkError` and every action quietly uses the Kotlin shim.
        // A step that refuses, naming the flag, is the same information
        // delivered where someone can act on it.
        //
        // A `Fail` step rather than a panic, so this is only reached by
        // *asking* for an Android build: `zig build test` on a machine with no
        // NDK must still work, and it did not while this was a configure-time
        // panic.
        const missing = b.addFail(
            "build-android needs the NDK: pass -Dandroid-ndk=\"$ANDROID_NDK_HOME\" " ++
                "(sdkmanager --install \"ndk;26.1.10909125\"). Without bionic the JNI library " ++
                "builds and then loads nowhere — std references getauxval and __tls_get_addr, " ++
                "both of which live there, and Zig cannot supply libc for an android target.",
        );
        build_android.dependOn(&missing.step);
        build_android_x86.dependOn(&missing.step);
        build_android_all.dependOn(&missing.step);
    }

    // Android Emulator (x86_64)
    const android_x86_target = b.resolveTargetQuery(.{
        .cpu_arch = .x86_64,
        .os_tag = .linux,
        .abi = .android,
        .android_api_level = android_api_level,
    });

    if (android_ndk) |ndk| {
        const android_x86_jni = b.addLibrary(.{
            .linkage = .dynamic,
            .name = "craft",
            .root_module = b.createModule(.{
                .root_source_file = b.path("src/android_dispatch.zig"),
                .target = android_x86_target,
                .optimize = optimize,
                .unwind_tables = if (!debug_build) .none else null,
                .omit_frame_pointer = if (small_build) true else null,
                .error_tracing = if (!debug_build) false else null,
            }),
        });
        if (!debug_build) android_x86_jni.link_gc_sections = true;
        linkAndroidLibc(b, android_x86_jni, ndk, "x86_64-linux-android");

        // `x86_64`, matching the jniLibs directory the loader looks in — not
        // `x86`, which is the 32-bit ABI and would be silently ignored.
        const android_x86_jni_install = installAndroidJni(b, android_x86_jni, ndk, "x86_64", debug_build);
        build_android_x86.dependOn(android_x86_jni_install);
        build_android_all.dependOn(android_x86_jni_install);
    }

    const android_x86_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "craft-android-x86_64",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/android.zig"),
            .target = android_x86_target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "craft", .module = craft_module },
            },
        }),
    });
    android_x86_lib.root_module.link_libc = true;

    const android_x86_install = b.addInstallArtifact(android_x86_lib, .{});
    build_android_x86.dependOn(&android_x86_install.step);
    build_android_all.dependOn(&android_x86_install.step);

    // The `run-android` step and its `android-example` executable used to sit
    // here. It was not an Android artifact: it built for the *host* and linked
    // Cocoa/WebKit on macOS and GTK on Linux, so "running the Android example"
    // meant running a desktop printf demo. Its source called
    // `AndroidFeatures.getDeviceInfo()`, which returned a hardcoded
    // "Android Device" / SDK 34 no matter what, and printed the result as if
    // it had queried something.

    // ========================================================================
    // Android Tests
    // ========================================================================

    const android_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/android.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    const run_android_tests = b.addRunArtifact(android_tests);

    const test_android_step = b.step("test:android", "Run Android tests");
    test_android_step.dependOn(&run_android_tests.step);
    // The JNI layer rides the existing Android step rather than adding a
    // second one: `jni_runtime.zig` is the only way anything here reaches Java,
    // so a run that skipped it would not be an Android test run.
    test_android_step.dependOn(&run_jni_tests.step);
    test_android_step.dependOn(&run_bridge_surface_tests.step);
    test_android_step.dependOn(&run_android_conformance_tests.step);
    test_android_step.dependOn(&run_android_bridge_tests.step);
    test_android_step.dependOn(&run_android_escaping_tests.step);
    test_android_step.dependOn(&run_android_declines_tests.step);

    // Add Android tests to the main test step
    test_step.dependOn(&run_android_tests.step);
}

/// Link platform-specific system libraries for a build module.
/// Centralizes the per-OS library linking that is shared across exe, craft_exe,
/// lib_unit_tests, and cross-compilation targets.
/// The Android API level the JNI library targets.
///
/// Must not exceed the generator's default `minSdk`, because one prebuilt
/// library serves every generated app: building against a newer API would let
/// the linker bind symbols that are simply absent on an older device, and the
/// failure is `dlopen` refusing the library at startup on exactly the phones
/// the app claims to support. `packages/android/src/index.test.ts` asserts the
/// two numbers agree, since nothing else connects a Zig constant to a
/// TypeScript one.
const android_api_level: u32 = 26;

/// The NDK's sysroot, or null when `ndk` does not contain one.
///
/// The prebuilt directory is named for the *host* and the NDK ships exactly
/// one, so the candidates are tried in turn rather than guessed from
/// `builtin.os`. An Apple-silicon Mac still gets `darwin-x86_64` from most NDK
/// releases, which is the guess that would have been wrong.
///
/// Null rather than a panic: this runs at configure time, so a panic here
/// would break `zig build test` for anyone who passed a wrong -Dandroid-ndk,
/// not just the Android steps.
fn androidSysroot(b: *std.Build, ndk: []const u8) ?[]const u8 {
    const io = b.graph.io;
    for ([_][]const u8{ "darwin-x86_64", "darwin-arm64", "linux-x86_64", "windows-x86_64" }) |host| {
        const candidate = b.pathJoin(&.{ ndk, "toolchains/llvm/prebuilt", host, "sysroot" });
        std.Io.Dir.cwd().access(io, candidate, .{}) catch continue;
        return candidate;
    }
    return null;
}

/// A tool from the NDK's LLVM toolchain, or null when this NDK has none for
/// this host. Found the way `androidSysroot` finds the sysroot, and for the
/// same reason.
fn androidTool(b: *std.Build, ndk: []const u8, name: []const u8) ?[]const u8 {
    const io = b.graph.io;
    for ([_][]const u8{ "darwin-x86_64", "darwin-arm64", "linux-x86_64", "windows-x86_64" }) |host| {
        const exe = if (std.mem.startsWith(u8, host, "windows")) b.fmt("{s}.exe", .{name}) else name;
        const candidate = b.pathJoin(&.{ ndk, "toolchains/llvm/prebuilt", host, "bin", exe });
        std.Io.Dir.cwd().access(io, candidate, .{}) catch continue;
        return candidate;
    }
    return null;
}

/// Install a JNI library where the Android generator looks for it, without its
/// DWARF, and install the DWARF beside it for symbolication (#204).
///
/// Every generated app's APK carries this library, and at `ReleaseSafe` each
/// one was about 5.5 MB, most of it debug info nothing read: AGP strips native
/// libraries by running the NDK's strip, and a generated project configures no
/// NDK, so it never did. So it happens here, with the same tool AGP would use.
///
/// `--strip-debug` and not `--strip-all`. The symbol table stays, which is what
/// turns a native crash tombstone's addresses into function names, and it is a
/// small fraction of what the DWARF was. The DWARF goes to
/// `android-symbols/<abi>/libcraft.so.debug`, linked from the stripped library
/// by `.gnu_debuglink`, which is the shape `ndk-stack` and Play Console's
/// native debug symbols both take.
///
/// `llvm-objcopy` rather than Zig's own ObjCopy step, because ELF to ELF
/// copying is `fatal("unimplemented")` in `zig objcopy` at 0.17.0-dev.1963;
/// every strip mode fails. The NDK is already required to build these at all.
///
/// A Debug build installs the library as built: whoever asked for Debug wants
/// the debug info in place.
fn installAndroidJni(
    b: *std.Build,
    lib: *std.Build.Step.Compile,
    ndk: []const u8,
    abi: []const u8,
    keep_debug_info: bool,
) *std.Build.Step {
    const dest = b.fmt("android/{s}", .{abi});
    if (keep_debug_info) {
        const install = b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = .{ .custom = dest } } });
        return &install.step;
    }

    const objcopy = androidTool(b, ndk, "llvm-objcopy") orelse {
        return &b.addFail(b.fmt(
            "-Dandroid-ndk={s} has no toolchains/llvm/prebuilt/<host>/bin/llvm-objcopy, " ++
                "which strips libcraft.so's debug info for release builds. " ++
                "Point it at an NDK root, or build with -Doptimize=Debug to keep it.",
            .{ndk},
        )).step;
    };

    const keep = b.addSystemCommand(&.{ objcopy, "--only-keep-debug" });
    keep.addFileArg(lib.getEmittedBin());
    const debug_info = keep.addOutputFileArg("libcraft.so.debug");

    const strip = b.addSystemCommand(&.{ objcopy, "--strip-debug" });
    strip.addPrefixedFileArg("--add-gnu-debuglink=", debug_info);
    strip.addFileArg(lib.getEmittedBin());
    const stripped = strip.addOutputFileArg("libcraft.so");

    const install = b.addInstallFileWithDir(stripped, .{ .custom = dest }, "libcraft.so");
    const symbols = b.addInstallFileWithDir(
        debug_info,
        .{ .custom = b.fmt("android-symbols/{s}", .{abi}) },
        "libcraft.so.debug",
    );
    install.step.dependOn(&symbols.step);
    return &install.step;
}

/// Link one Android artifact against the NDK's bionic.
///
/// A `--libc` file, not include and library paths. Paths alone are what
/// `applySdkPaths` does for Apple SDKs and they are not enough here: with
/// `link_libc` set and no libc file, Zig looks the target up in its own table
/// of libcs it can build, does not find android, and stops with
///
///     error: unable to provide libc for target "x86_64-linux...-android.29"
///
/// before it ever consults a search path. The libc file is how Zig is told the
/// libc already exists.
///
/// `gcc_dir` is not optional, and its absence is reported under the wrong
/// name. For any `.linux` target — Android is one — Zig takes crtbegin and
/// crtend from `gcc_dir`, not `crt_dir`, and returns
/// `LibCInstallationMissingCrtDir` when `gcc_dir` is empty
/// (std/zig/LibCInstallation.zig, `resolveCrtPaths`). So a file with a correct
/// `crt_dir` and a blank `gcc_dir` fails with "libc installation is missing crt
/// directory", which sends you checking a directory that is fine. Bionic keeps
/// crtbegin_so.o and crtend_so.o beside its stubs, so both fields point at the
/// same API-level directory. Zig 0.17.0-dev.1441 read them from `crt_dir`,
/// which is why this passed locally and failed on CI's 1963.
///
/// Still not `--sysroot`, which breaks `@cImport` (ziglang/zig#22704, #25010)
/// and is why the Apple side takes the path route too.
fn linkAndroidLibc(b: *std.Build, compile: *std.Build.Step.Compile, ndk: []const u8, triple: []const u8) void {
    const io = b.graph.io;

    const sysroot = androidSysroot(b, ndk) orelse {
        compile.step.dependOn(&b.addFail(b.fmt(
            "-Dandroid-ndk={s} has no toolchains/llvm/prebuilt/<host>/sysroot. " ++
                "Point it at an NDK root, not at the SDK.",
            .{ndk},
        )).step);
        return;
    };

    const api = b.fmt("{d}", .{android_api_level});
    const lib_dir = b.pathJoin(&.{ sysroot, "usr/lib", triple, api });

    // Checked here so a missing API level fails with the path and the fix,
    // rather than as a linker error about crtbegin_so.o. Lazy, like the NDK
    // check: only a build that asks for this artifact is refused.
    std.Io.Dir.cwd().access(io, b.pathJoin(&.{ lib_dir, "crtbegin_so.o" }), .{}) catch {
        compile.step.dependOn(&b.addFail(b.fmt(
            "no crtbegin_so.o in {s}: this NDK does not carry API {s} for {s}. " ++
                "Install one that does, or lower android_api_level.",
            .{ lib_dir, api, triple },
        )).step);
        return;
    };

    const libc_file = b.addWriteFile("android-libc.conf", b.fmt(
        \\include_dir={s}
        \\sys_include_dir={s}
        \\crt_dir={s}
        \\msvc_lib_dir=
        \\kernel32_lib_dir=
        \\darwin_sdk_dir=
        \\gcc_dir={s}
        \\
    , .{
        b.pathJoin(&.{ sysroot, "usr/include" }),
        // The triple-specific headers: bionic keeps its architecture-dependent
        // definitions there and the generic ones include them by relative path.
        b.pathJoin(&.{ sysroot, "usr/include", triple }),
        lib_dir,
        lib_dir,
    }));

    compile.setLibCFile(libc_file.getDirectory().path(b, "android-libc.conf"));
    compile.step.dependOn(&libc_file.step);
    compile.root_module.link_libc = true;
    compile.root_module.addLibraryPath(.{ .cwd_relative = lib_dir });
}

/// The iOS SDK sysroot, resolved through xcrun at configure time.
///
/// Needed because the iOS archives compile the vendored sqlite3.c, and C
/// compilation for an Apple target wants the SDK's libc headers — Zig's
/// bundled headers cover Zig code, not a C translation unit's <stdio.h>.
/// Absent xcrun (a non-mac host), returns null and the C source is skipped;
/// the cross-compile of *Zig* code still works, and CI's mac runners have
/// xcrun.
fn iosSdkPath(b: *std.Build, sdk_name: []const u8) ?[]const u8 {
    var exit_code: u8 = 0;
    const out = b.runAllowFail(
        &.{ "xcrun", "--sdk", sdk_name, "--show-sdk-path" },
        &exit_code,
        .ignore,
    ) catch return null;
    if (exit_code != 0) return null;
    const trimmed = std.mem.trim(u8, out, " \n\r\t");
    if (trimmed.len == 0) return null;
    return trimmed;
}

/// Shared by the CLI and by host test artifacts that reach the tray indirectly.
fn linkMenuBarVisibility(b: *std.Build, module: *std.Build.Module) void {
    module.linkFramework("ApplicationServices", .{});
    module.linkFramework("Security", .{});
    // Objective-C owns blocks and exception boundaries. The private framework
    // itself is resolved at runtime and is never a linked dependency.
    const flags: []const []const u8 = if (private_apis_enabled)
        &.{ "-fobjc-arc", "-fblocks", "-ffunction-sections", "-fdata-sections", "-fvisibility=hidden" }
    else
        &.{ "-fobjc-arc", "-fblocks", "-ffunction-sections", "-fdata-sections", "-fvisibility=hidden", "-DCRAFT_PUBLIC_APIS_ONLY=1" };
    module.addCSourceFile(.{
        .file = b.path("src/menubar_visibility.m"),
        .flags = flags,
    });
    module.addCSourceFile(.{
        .file = b.path("src/menubar_preferences.m"),
        .flags = flags,
    });
    module.addCSourceFile(.{
        .file = b.path("src/webkit_preferences.m"),
        .flags = flags,
    });
    module.addCSourceFile(.{
        .file = b.path("src/webview_capture.m"),
        .flags = flags,
    });
    module.addCSourceFile(.{
        .file = b.path("src/external_cookie_relay.m"),
        .flags = flags,
    });
}

fn linkPlatformLibraries(b: *std.Build, module: *std.Build.Module, target_os: std.Target.Os.Tag, sdk_path: ?[]const u8) void {
    linkPlatformLibrariesMode(b, module, target_os, sdk_path, true);
}
fn linkPlatformLibrariesMode(b: *std.Build, module: *std.Build.Module, target_os: std.Target.Os.Tag, sdk_path: ?[]const u8, desktop_host: bool) void {
    // Raw graphics and caller-owned native surfaces do not create Craft's
    // desktop Window/WebView host. Preserve one public module and its type
    // ownership without imposing a browser or GTK on those consumers.
    if (!desktop_host) {
        if (target_os == .macos or target_os == .ios) {
            module.linkSystemLibrary("objc", .{});
            applySdkPaths(b, module, sdk_path);
        }
    } else switch (target_os) {
        .macos => {
            module.linkFramework("Cocoa", .{});
            module.linkFramework("WebKit", .{});
            // CoreMIDI for `bridge_midi.zig` — symbols are macOS-only
            // and don't auto-resolve via Cocoa. CoreML and Vision
            // resolve through their own frameworks; not bundled here
            // because the bridges call them via objc msgSend rather
            // than direct C symbols, so the runtime resolves them
            // when the app dynamically loads them.
            if ((desktop_bridges_mask & desktop_capabilities.bit(.midi)) != 0) {
                module.linkFramework("CoreMIDI", .{});
            }
            if ((desktop_bridges_mask & desktop_capabilities.bit(.spotlight)) != 0) {
                module.linkFramework("CoreSpotlight", .{});
            }
            // CoreFoundation for `prefs_macos.zig`, which calls the
            // CFPreferences quad directly. The shipped binary resolves these
            // through Cocoa, but a test artifact that reaches the same code
            // does not always, so name it.
            module.linkFramework("CoreFoundation", .{});
            // CoreServices for `fs_watch.zig`, which calls FSEvents directly.
            // Pruned when `-Dbridges` omits `fs`.
            if ((desktop_bridges_mask & desktop_capabilities.bit(.fs)) != 0) {
                module.linkFramework("CoreServices", .{});
            }
            linkMenuBarVisibility(b, module);
            // Carbon for `macos_hotkey.zig`: `RegisterEventHotKey` is the only
            // route to a global hotkey that neither needs an Objective-C block
            // (which Zig cannot write) nor Accessibility permission (which a
            // CGEventTap would).
            if ((desktop_bridges_mask & (desktop_capabilities.bit(.shortcuts) | desktop_capabilities.bit(.keystroke_tap))) != 0) {
                module.linkFramework("Carbon", .{});
            }
            applySdkPaths(b, module, sdk_path);
        },
        .linux => {
            module.linkSystemLibrary("gtk+-3.0", .{});
            module.linkSystemLibrary("webkit2gtk-4.1", .{});
            module.linkSystemLibrary("javascriptcoregtk-4.1", .{});
        },
        .windows => {
            module.linkSystemLibrary("ole32", .{});
            module.linkSystemLibrary("user32", .{});
            module.linkSystemLibrary("gdi32", .{});
            module.linkSystemLibrary("shell32", .{});
        },
        else => {},
    }
    // Compile vendored SQLite amalgamation only when opted in (`-Dsqlite=true`);
    // iOS archives and database tests add it explicitly so desktop binaries
    // that never call SQLite skip 8.9 MB of C compilation and dead code.
    if (sqlite_enabled) {
        module.addCSourceFile(.{
            .file = b.path("vendor/sqlite/sqlite3.c"),
            .flags = sqlite_c_flags,
        });
    }
    addMinifiedJsImports(module);
    module.addIncludePath(b.path("vendor/sqlite"));
    module.link_libc = true;
}

/// Add macOS SDK search paths for cross-compilation.
/// Uses -Dmacos-sdk instead of --sysroot to avoid Zig bugs where --sysroot
/// breaks @cImport and auto-prepends inconsistently (ziglang/zig#22704, #25010).
fn applySdkPaths(builder: *std.Build, module: *std.Build.Module, sdk_path: ?[]const u8) void {
    const sdk = sdk_path orelse return;
    module.addSystemFrameworkPath(.{
        .cwd_relative = builder.pathJoin(&.{ sdk, "System/Library/Frameworks" }),
    });
    module.addSystemIncludePath(.{
        .cwd_relative = builder.pathJoin(&.{ sdk, "usr/include" }),
    });
    module.addLibraryPath(.{
        .cwd_relative = builder.pathJoin(&.{ sdk, "usr/lib" }),
    });
}
