import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'bun:test'

const windowsSource = readFileSync(join(import.meta.dir, '..', 'packages', 'zig', 'src', 'windows.zig'), 'utf8')

describe('Windows WebView2 COM contract', () => {
  it('initializes an STA apartment before creating the WebView2 environment', () => {
    expect(windowsSource).toContain('pub extern "ole32" fn CoInitializeEx')
    expect(windowsSource).toContain('pub const COINIT_APARTMENTTHREADED: DWORD = 0x2')
    expect(windowsSource).toContain('if (hr == RPC_E_CHANGED_MODE)')

    const initialize = windowsSource.indexOf('try initializeCom();')
    const createEnvironment = windowsSource.indexOf('const createEnv = loadWebView2()')
    expect(initialize).toBeGreaterThanOrEqual(0)
    expect(createEnvironment).toBeGreaterThan(initialize)
  })

  it('keeps COM alive until WebView2 controllers have been released', () => {
    expect(windowsSource).toContain('pub fn deinitializeCom() void')
    expect(windowsSource).toContain('pub fn runApp() void')
    expect(windowsSource).toContain('deinitializeCom();')
  })

  it('wakes WebView2 init and script-install pumps via PostMessageW + MsgWaitForMultipleObjects (#668)', () => {
    expect(windowsSource).toContain('pub extern "user32" fn MsgWaitForMultipleObjects')
    expect(windowsSource).toContain('fn pumpUntil(done: *const bool, failed: ?*const bool, stage: []const u8, hwnd: HWND) bool')
    expect(windowsSource).toContain('_ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);')
    expect(windowsSource).toContain('if (pumpUntil(&init_ctx.init_done, &init_ctx.init_failed, "webview2_init", hwnd))')
    expect(windowsSource).toContain('const quit_requested = pumpUntil(&install.done, null, "script_inject", self.hwnd);')
    expect(windowsSource).not.toContain('while (!init_ctx.init_done and !init_ctx.init_failed)')
    expect(windowsSource).not.toContain('while (!install.done)')
  })

  it('resolves a writable per-user WebView2 user data folder outside Program Files (#668)', () => {
    expect(windowsSource).toContain('fn resolveWebView2UserDataFolder(allocator: std.mem.Allocator, data_store: ?[]const u8) ?[:0]u16')
    expect(windowsSource).toContain('if (user_data_folder) |udf| udf.ptr else null,')
    expect(windowsSource).toContain('{s}\\\\Craft\\\\WebView2\\\\{x}')
  })

  it('traces Windows startup lifecycle, WebView2 init, first navigation, and browser process failure (#668)', () => {
    expect(windowsSource).toContain('fn startupTrace(comptime fmt: []const u8, args: anytype) void')
    expect(windowsSource).toContain('startupTrace("env_create_done hr=0x{x} dt={d}ms"')
    expect(windowsSource).toContain('startupTrace("webview2_ready browser_pid={d} total_dt={d}ms"')
    expect(windowsSource).toContain('startupTrace("script_inject_done window={d} hr=0x{x} dt={d}ms"')
    expect(windowsSource).toContain('startupTrace("navigate_start window={d} hr=0x{x} url={s}"')
    expect(windowsSource).toContain('startupTrace("navigation_starting window={d} uri={s}"')
    expect(windowsSource).toContain('startupTrace("navigation_completed window={d} success={} web_error={d} nav_id={d}"')
    expect(windowsSource).toContain('startupTrace("process_failed window={d} kind={d}"')
  })
})
