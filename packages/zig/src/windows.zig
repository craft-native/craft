const std = @import("std");
const builtin = @import("builtin");
const bridge_autolaunch = @import("bridge_autolaunch.zig");
const bridge_capabilities = @import("bridge_capabilities.zig");
const bridge_error = @import("bridge_error.zig");
const bridge_log = @import("bridge_log.zig");
const bridge_origin = @import("bridge_origin.zig");
const bridge_prefs = @import("bridge_prefs.zig");
const bridge_timers = @import("bridge_timers.zig");
const bridge_tray = @import("bridge_tray.zig");
const desktop_capabilities = @import("desktop_capabilities.zig");
const desktop_bridge_envelope = @import("desktop_bridge_envelope.zig");
const desktop_bridge_text = @import("desktop_bridge_text.zig");
const desktop_window_controls = @import("desktop_window_controls.zig");
const desktop_window_evaluations = @import("desktop_window_evaluations.zig");
const desktop_script_encoding = @import("desktop_script_encoding.zig");
const desktop_window_events = @import("desktop_window_events.zig");
const desktop_window_reads = @import("desktop_window_reads.zig");
const desktop_window_registry = @import("desktop_window_registry.zig");
const drag_regions = @import("drag_regions.zig");
const json_utils = @import("json_utils.zig");
const io_context = @import("io_context.zig");
const desktop_deep_link = @import("desktop_deep_link.zig");
const desktop_instance = @import("desktop_instance.zig");
const lifecycle_policy = @import("lifecycle_policy.zig");
const windows_desktop = @import("windows_desktop.zig");
const windows_tray = @import("windows_tray.zig");
const request_context = @import("request_context.zig");
const tray_menu = @import("tray_menu.zig");
const window_context = @import("window_context.zig");
const window_registry = @import("window_registry.zig");
const window_reply_target = @import("window_reply_target.zig");

// Windows implementation using Win32 API and WebView2
// Requires: Microsoft.Web.WebView2 NuGet package

// Windows API types
pub const HWND = *anyopaque;
pub const HINSTANCE = *anyopaque;
pub const HMENU = *anyopaque;
pub const LPVOID = ?*anyopaque;
pub const LPCWSTR = [*:0]const u16;
pub const LPWSTR = [*:0]u16;
pub const UINT = c_uint;
pub const WPARAM = usize;
pub const LPARAM = isize;
pub const LRESULT = isize;
pub const DWORD = c_ulong;
pub const BOOL = c_int;
pub const HRESULT = c_long;

pub const WNDCLASSEXW = extern struct {
    cbSize: UINT,
    style: UINT,
    lpfnWndProc: *const fn (HWND, UINT, WPARAM, LPARAM) callconv(.c) LRESULT,
    cbClsExtra: c_int,
    cbWndExtra: c_int,
    hInstance: HINSTANCE,
    hIcon: ?*anyopaque,
    hCursor: ?*anyopaque,
    hbrBackground: ?*anyopaque,
    lpszMenuName: ?LPCWSTR,
    lpszClassName: LPCWSTR,
    hIconSm: ?*anyopaque,
};

pub const MSG = extern struct {
    hwnd: ?HWND,
    message: UINT,
    wParam: WPARAM,
    lParam: LPARAM,
    time: DWORD,
    pt: extern struct {
        x: c_long,
        y: c_long,
    },
};

pub const RECT = extern struct {
    left: c_long,
    top: c_long,
    right: c_long,
    bottom: c_long,
};

const COPYDATASTRUCT = extern struct {
    dwData: usize,
    cbData: DWORD,
    lpData: ?*const anyopaque,
};
pub const POINT = extern struct { x: c_long, y: c_long };
pub const MINMAXINFO = extern struct {
    ptReserved: POINT,
    ptMaxSize: POINT,
    ptMaxPosition: POINT,
    ptMinTrackSize: POINT,
    ptMaxTrackSize: POINT,
};
pub const MONITORINFO = extern struct {
    cbSize: DWORD,
    rcMonitor: RECT,
    rcWork: RECT,
    dwFlags: DWORD,
};
pub const FLASHWINFO = extern struct {
    cbSize: UINT,
    hwnd: HWND,
    dwFlags: DWORD,
    uCount: UINT,
    dwTimeout: DWORD,
};

// COM base type
pub const GUID = extern struct {
    Data1: c_ulong,
    Data2: c_ushort,
    Data3: c_ushort,
    Data4: [8]u8,
};

pub const EventRegistrationToken = extern struct {
    value: i64,
};

// Constants
pub const S_OK: HRESULT = 0;
pub const WS_OVERLAPPEDWINDOW: DWORD = 0x00CF0000;
pub const WS_VISIBLE: DWORD = 0x10000000;
pub const WS_POPUP: DWORD = 0x80000000;
pub const WS_THICKFRAME: DWORD = 0x00040000;
pub const WS_MAXIMIZEBOX: DWORD = 0x00010000;
pub const WS_EX_TOPMOST: DWORD = 0x00000008;
pub const WS_EX_LAYERED: DWORD = 0x00080000;
const FLASHW_ALL: DWORD = 0x00000003;
pub const CW_USEDEFAULT: c_int = @bitCast(@as(c_uint, 0x80000000));
pub const SW_SHOW: c_int = 5;
pub const SW_HIDE: c_int = 0;
pub const SW_MAXIMIZE: c_int = 3;
pub const SW_MINIMIZE: c_int = 6;
pub const WM_NULL: UINT = 0x0000;
pub const WM_DESTROY: UINT = 0x0002;
pub const WM_MOVE: UINT = 0x0003;
pub const WM_SIZE: UINT = 0x0005;
pub const WM_ACTIVATE: UINT = 0x0006;
pub const WM_CLOSE: UINT = 0x0010;
pub const WM_GETMINMAXINFO: UINT = 0x0024;
pub const WM_QUIT: UINT = 0x0012;
pub const WM_TIMER: UINT = 0x0113;
const WM_COPYDATA: UINT = 0x004A;
const WM_NCLBUTTONDOWN: UINT = 0x00A1;
const WM_COMMAND: UINT = 0x0111;
const HTCAPTION: WPARAM = 2;
const VK_LBUTTON: c_int = 0x01;
const VK_RBUTTON: c_int = 0x02;
const SM_SWAPBUTTON: c_int = 23;
const SMTO_ABORTIFHUNG: UINT = 0x0002;
const WM_CRAFT_OPEN_WINDOW: UINT = 0x8001; // WM_APP + 1
const WM_CRAFT_START_DRAG: UINT = 0x8003; // WM_APP + 3 (WM_APP + 2 is windows_desktop.WM_CRAFT_DESKTOP)
pub const PM_REMOVE: UINT = 0x0001;
const QS_ALLINPUT: DWORD = 0x04FF;
const FILE_APPEND_DATA: DWORD = 0x0004;
const FILE_SHARE_READ: DWORD = 0x00000001;
const FILE_SHARE_WRITE: DWORD = 0x00000002;
const FILE_SHARE_DELETE: DWORD = 0x00000004;
const OPEN_ALWAYS: DWORD = 4;
const FILE_ATTRIBUTE_NORMAL: DWORD = 0x00000080;
const INVALID_HANDLE_VALUE: *anyopaque = @ptrFromInt(std.math.maxInt(usize));
pub const GWLP_USERDATA: c_int = -21;
const GWL_STYLE: c_int = -16;
const GWL_EXSTYLE: c_int = -20;
const SWP_NOSIZE: UINT = 0x0001;
const SWP_NOMOVE: UINT = 0x0002;
const SWP_NOZORDER: UINT = 0x0004;
const SWP_FRAMECHANGED: UINT = 0x0020;
const SWP_NOACTIVATE: UINT = 0x0010;
const MONITOR_DEFAULTTONEAREST: DWORD = 2;

// Win32 API functions
pub extern "user32" fn RegisterClassExW(*const WNDCLASSEXW) callconv(.c) u16;
pub extern "user32" fn FindWindowExW(?HWND, ?HWND, ?LPCWSTR, ?LPCWSTR) callconv(.c) ?HWND;
pub extern "user32" fn SetPropW(HWND, LPCWSTR, *anyopaque) callconv(.c) BOOL;
pub extern "user32" fn GetPropW(HWND, LPCWSTR) callconv(.c) ?*anyopaque;
pub extern "user32" fn SendMessageTimeoutW(HWND, UINT, WPARAM, LPARAM, UINT, UINT, *usize) callconv(.c) LRESULT;
pub extern "user32" fn CreateWindowExW(
    dwExStyle: DWORD,
    lpClassName: LPCWSTR,
    lpWindowName: LPCWSTR,
    dwStyle: DWORD,
    x: c_int,
    y: c_int,
    nWidth: c_int,
    nHeight: c_int,
    hWndParent: ?HWND,
    hMenu: ?HMENU,
    hInstance: HINSTANCE,
    lpParam: LPVOID,
) callconv(.c) ?HWND;
pub extern "user32" fn ShowWindow(hWnd: HWND, nCmdShow: c_int) callconv(.c) BOOL;
pub extern "user32" fn FlashWindowEx(pfwi: *const FLASHWINFO) callconv(.c) BOOL;
pub extern "user32" fn UpdateWindow(hWnd: HWND) callconv(.c) BOOL;
pub extern "user32" fn GetMessageW(lpMsg: *MSG, hWnd: ?HWND, wMsgFilterMin: UINT, wMsgFilterMax: UINT) callconv(.c) BOOL;
pub extern "user32" fn PeekMessageW(lpMsg: *MSG, hWnd: ?HWND, wMsgFilterMin: UINT, wMsgFilterMax: UINT, wRemoveMsg: UINT) callconv(.c) BOOL;
pub extern "user32" fn TranslateMessage(lpMsg: *const MSG) callconv(.c) BOOL;
pub extern "user32" fn DispatchMessageW(lpMsg: *const MSG) callconv(.c) LRESULT;
pub extern "user32" fn DefWindowProcW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) LRESULT;
pub extern "user32" fn SendMessageW(hWnd: HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) LRESULT;
pub extern "user32" fn PostQuitMessage(nExitCode: c_int) callconv(.c) void;
pub extern "user32" fn PostMessageW(hWnd: ?HWND, Msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) BOOL;
pub extern "user32" fn ReleaseCapture() callconv(.c) BOOL;
pub extern "user32" fn GetAsyncKeyState(vKey: c_int) callconv(.c) i16;
pub extern "user32" fn GetSystemMetrics(nIndex: c_int) callconv(.c) c_int;
pub extern "user32" fn MsgWaitForMultipleObjects(nCount: DWORD, pHandles: ?[*]const *anyopaque, fWaitAll: BOOL, dwMilliseconds: DWORD, dwWakeMask: DWORD) callconv(.c) DWORD;
pub extern "user32" fn DestroyWindow(hWnd: HWND) callconv(.c) BOOL;
pub extern "user32" fn SetWindowTextW(hWnd: HWND, lpString: LPCWSTR) callconv(.c) BOOL;
pub extern "user32" fn GetWindowTextLengthW(hWnd: HWND) callconv(.c) c_int;
pub extern "user32" fn GetWindowTextW(hWnd: HWND, lpString: LPWSTR, nMaxCount: c_int) callconv(.c) c_int;
pub extern "user32" fn GetForegroundWindow() callconv(.c) ?HWND;
pub extern "user32" fn IsWindowVisible(HWND) callconv(.c) BOOL;
pub extern "user32" fn IsWindowEnabled(HWND) callconv(.c) BOOL;
pub extern "user32" fn EnableWindow(HWND, BOOL) callconv(.c) BOOL;
pub extern "user32" fn IsIconic(HWND) callconv(.c) BOOL;
pub extern "user32" fn IsZoomed(HWND) callconv(.c) BOOL;
pub extern "user32" fn SetWindowPos(hWnd: HWND, hWndInsertAfter: ?HWND, X: c_int, Y: c_int, cx: c_int, cy: c_int, uFlags: UINT) callconv(.c) BOOL;
pub extern "user32" fn LoadCursorW(hInstance: ?HINSTANCE, lpCursorName: LPCWSTR) callconv(.c) ?*anyopaque;
pub extern "user32" fn GetClientRect(hWnd: HWND, lpRect: *RECT) callconv(.c) BOOL;
pub extern "user32" fn GetWindowRect(hWnd: HWND, lpRect: *RECT) callconv(.c) BOOL;
pub extern "user32" fn SetWindowLongPtrW(hWnd: HWND, nIndex: c_int, dwNewLong: isize) callconv(.c) isize;
pub extern "user32" fn GetWindowLongPtrW(hWnd: HWND, nIndex: c_int) callconv(.c) isize;
pub extern "user32" fn MonitorFromWindow(hWnd: HWND, dwFlags: DWORD) callconv(.c) ?*anyopaque;
pub extern "user32" fn GetMonitorInfoW(hMonitor: *anyopaque, lpmi: *MONITORINFO) callconv(.c) BOOL;
pub extern "kernel32" fn GetModuleHandleW(lpModuleName: ?LPCWSTR) callconv(.c) ?HINSTANCE;
pub extern "kernel32" fn Sleep(dwMilliseconds: DWORD) callconv(.c) void;
pub extern "kernel32" fn GetCurrentProcessId() callconv(.c) DWORD;
pub extern "kernel32" fn GetTickCount64() callconv(.c) u64;
pub extern "kernel32" fn GetEnvironmentVariableW(lpName: LPCWSTR, lpBuffer: ?[*]u16, nSize: DWORD) callconv(.c) DWORD;
pub extern "kernel32" fn CreateDirectoryW(lpPathName: LPCWSTR, lpSecurityAttributes: ?*anyopaque) callconv(.c) BOOL;
pub extern "kernel32" fn CreateFileW(
    lpFileName: LPCWSTR,
    dwDesiredAccess: DWORD,
    dwShareMode: DWORD,
    lpSecurityAttributes: ?*anyopaque,
    dwCreationDisposition: DWORD,
    dwFlagsAndAttributes: DWORD,
    hTemplateFile: ?*anyopaque,
) callconv(.c) *anyopaque;
pub extern "kernel32" fn WriteFile(
    hFile: *anyopaque,
    lpBuffer: [*]const u8,
    nNumberOfBytesToWrite: DWORD,
    lpNumberOfBytesWritten: ?*DWORD,
    lpOverlapped: ?*anyopaque,
) callconv(.c) BOOL;
pub extern "kernel32" fn CloseHandle(hObject: *anyopaque) callconv(.c) BOOL;
pub extern "ole32" fn CoInitializeEx(pvReserved: ?*anyopaque, dwCoInit: DWORD) callconv(.c) HRESULT;
pub extern "ole32" fn CoUninitialize() callconv(.c) void;
pub extern "ole32" fn CoTaskMemFree(pv: ?*anyopaque) callconv(.c) void;

// ============================================================================
// WebView2 COM vtable interfaces
// ============================================================================
//
// WebView2 uses COM (Component Object Model). Each interface is accessed
// through a pointer to a vtable of function pointers. The layout matches
// the C ABI produced by the WebView2 SDK headers:
//   struct ICoreWebView2Foo {
//       ICoreWebView2FooVtbl* lpVtbl;
//   };
//
// In Zig we model this as a struct whose first (and only) field is a pointer
// to an extern struct full of function pointers.
// ============================================================================

// -- IUnknown base (shared by every COM interface) ---------------------------

pub const IUnknownVtbl = extern struct {
    QueryInterface: *const fn (*anyopaque, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*anyopaque) callconv(.c) c_ulong,
    Release: *const fn (*anyopaque) callconv(.c) c_ulong,
};

// -- ICoreWebView2Environment ------------------------------------------------

pub const ICoreWebView2EnvironmentVtbl = extern struct {
    // IUnknown
    QueryInterface: *const fn (*ICoreWebView2Environment, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2Environment) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2Environment) callconv(.c) c_ulong,
    // ICoreWebView2Environment
    CreateCoreWebView2Controller: *const fn (*ICoreWebView2Environment, HWND, *ICoreWebView2CreateCoreWebView2ControllerCompletedHandler) callconv(.c) HRESULT,
};

pub const ICoreWebView2Environment = extern struct {
    lpVtbl: *ICoreWebView2EnvironmentVtbl,
};

// -- ICoreWebView2Controller -------------------------------------------------

pub const ICoreWebView2ControllerVtbl = extern struct {
    // IUnknown
    QueryInterface: *const fn (*ICoreWebView2Controller, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2Controller) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2Controller) callconv(.c) c_ulong,
    // ICoreWebView2Controller
    get_IsVisible: *const fn (*ICoreWebView2Controller, *BOOL) callconv(.c) HRESULT,
    put_IsVisible: *const fn (*ICoreWebView2Controller, BOOL) callconv(.c) HRESULT,
    get_Bounds: *const fn (*ICoreWebView2Controller, *RECT) callconv(.c) HRESULT,
    put_Bounds: *const fn (*ICoreWebView2Controller, RECT) callconv(.c) HRESULT,
    get_ZoomFactor: *const fn (*ICoreWebView2Controller, *f64) callconv(.c) HRESULT,
    put_ZoomFactor: *const fn (*ICoreWebView2Controller, f64) callconv(.c) HRESULT,
    add_ZoomFactorChanged: *const fn (*ICoreWebView2Controller, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_ZoomFactorChanged: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.c) HRESULT,
    SetBoundsAndZoomFactor: *const fn (*ICoreWebView2Controller, RECT, f64) callconv(.c) HRESULT,
    MoveFocus: *const fn (*ICoreWebView2Controller, c_int) callconv(.c) HRESULT,
    add_MoveFocusRequested: *const fn (*ICoreWebView2Controller, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_MoveFocusRequested: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.c) HRESULT,
    add_GotFocus: *const fn (*ICoreWebView2Controller, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_GotFocus: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.c) HRESULT,
    add_LostFocus: *const fn (*ICoreWebView2Controller, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_LostFocus: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.c) HRESULT,
    add_AcceleratorKeyPressed: *const fn (*ICoreWebView2Controller, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_AcceleratorKeyPressed: *const fn (*ICoreWebView2Controller, EventRegistrationToken) callconv(.c) HRESULT,
    get_ParentWindow: *const fn (*ICoreWebView2Controller, *HWND) callconv(.c) HRESULT,
    put_ParentWindow: *const fn (*ICoreWebView2Controller, HWND) callconv(.c) HRESULT,
    NotifyParentWindowPositionChanged: *const fn (*ICoreWebView2Controller) callconv(.c) HRESULT,
    Close: *const fn (*ICoreWebView2Controller) callconv(.c) HRESULT,
    get_CoreWebView2: *const fn (*ICoreWebView2Controller, **ICoreWebView2) callconv(.c) HRESULT,
};

pub const ICoreWebView2Controller = extern struct {
    lpVtbl: *ICoreWebView2ControllerVtbl,
};

// -- ICoreWebView2 -----------------------------------------------------------

pub const ICoreWebView2Vtbl = extern struct {
    // IUnknown
    QueryInterface: *const fn (*ICoreWebView2, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2) callconv(.c) c_ulong,
    // ICoreWebView2 – only the methods we need, padded with placeholders for
    // the ones we skip so vtable offsets stay correct.
    get_Settings: *const fn (*ICoreWebView2, **ICoreWebView2Settings) callconv(.c) HRESULT,
    get_Source: *const fn (*ICoreWebView2, *LPWSTR) callconv(.c) HRESULT,
    Navigate: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    NavigateToString: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    add_NavigationStarting: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_NavigationStarting: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_ContentLoading: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_ContentLoading: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_SourceChanged: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_SourceChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_HistoryChanged: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_HistoryChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_NavigationCompleted: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_NavigationCompleted: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_FrameNavigationStarting: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_FrameNavigationStarting: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_FrameNavigationCompleted: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_FrameNavigationCompleted: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_ScriptDialogOpening: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_ScriptDialogOpening: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_PermissionRequested: *const fn (*ICoreWebView2, *ICoreWebView2PermissionRequestedEventHandler, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_PermissionRequested: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_ProcessFailed: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_ProcessFailed: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    AddScriptToExecuteOnDocumentCreated: *const fn (*ICoreWebView2, LPCWSTR, ?*anyopaque) callconv(.c) HRESULT,
    RemoveScriptToExecuteOnDocumentCreated: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    ExecuteScript: *const fn (*ICoreWebView2, LPCWSTR, ?*ICoreWebView2ExecuteScriptCompletedHandler) callconv(.c) HRESULT,
    CapturePreview: *const fn (*ICoreWebView2, c_int, *anyopaque, *anyopaque) callconv(.c) HRESULT,
    Reload: *const fn (*ICoreWebView2) callconv(.c) HRESULT,
    PostWebMessageAsJson: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    PostWebMessageAsString: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    add_WebMessageReceived: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_WebMessageReceived: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    CallDevToolsProtocolMethod: *const fn (*ICoreWebView2, LPCWSTR, LPCWSTR, *anyopaque) callconv(.c) HRESULT,
    get_BrowserProcessId: *const fn (*ICoreWebView2, *c_ulong) callconv(.c) HRESULT,
    get_CanGoBack: *const fn (*ICoreWebView2, *BOOL) callconv(.c) HRESULT,
    get_CanGoForward: *const fn (*ICoreWebView2, *BOOL) callconv(.c) HRESULT,
    GoBack: *const fn (*ICoreWebView2) callconv(.c) HRESULT,
    GoForward: *const fn (*ICoreWebView2) callconv(.c) HRESULT,
    GetDevToolsProtocolEventReceiver: *const fn (*ICoreWebView2, LPCWSTR, *?*anyopaque) callconv(.c) HRESULT,
    Stop: *const fn (*ICoreWebView2) callconv(.c) HRESULT,
    add_NewWindowRequested: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_NewWindowRequested: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    add_DocumentTitleChanged: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_DocumentTitleChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    get_DocumentTitle: *const fn (*ICoreWebView2, *LPWSTR) callconv(.c) HRESULT,
    AddHostObjectToScript: *const fn (*ICoreWebView2, LPCWSTR, *anyopaque) callconv(.c) HRESULT,
    RemoveHostObjectFromScript: *const fn (*ICoreWebView2, LPCWSTR) callconv(.c) HRESULT,
    OpenDevToolsWindow: *const fn (*ICoreWebView2) callconv(.c) HRESULT,
    add_ContainsFullScreenElementChanged: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_ContainsFullScreenElementChanged: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    get_ContainsFullScreenElement: *const fn (*ICoreWebView2, *BOOL) callconv(.c) HRESULT,
    add_WebResourceRequested: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_WebResourceRequested: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
    AddWebResourceRequestedFilter: *const fn (*ICoreWebView2, LPCWSTR, c_int) callconv(.c) HRESULT,
    RemoveWebResourceRequestedFilter: *const fn (*ICoreWebView2, LPCWSTR, c_int) callconv(.c) HRESULT,
    add_WindowCloseRequested: *const fn (*ICoreWebView2, *anyopaque, *EventRegistrationToken) callconv(.c) HRESULT,
    remove_WindowCloseRequested: *const fn (*ICoreWebView2, EventRegistrationToken) callconv(.c) HRESULT,
};

pub const ICoreWebView2 = extern struct {
    lpVtbl: *ICoreWebView2Vtbl,
};

// ICoreWebView2_21 adds resultful script execution. Its inherited methods
// occupy 122 vtable slots in the pinned WebView2 SDK header.
const ICoreWebView2_21Vtbl = extern struct {
    QueryInterface: *const fn (*ICoreWebView2_21, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2_21) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2_21) callconv(.c) c_ulong,
    inherited: [119]usize,
    ExecuteScriptWithResult: *const fn (*ICoreWebView2_21, LPCWSTR, *ScriptResultHandler) callconv(.c) HRESULT,
};

const ICoreWebView2_21 = extern struct {
    lpVtbl: *const ICoreWebView2_21Vtbl,
};

const iid_core_webview2_21 = GUID{
    .Data1 = 0xc4980dea,
    .Data2 = 0x587b,
    .Data3 = 0x43b9,
    .Data4 = .{ 0x81, 0x43, 0x3e, 0xf3, 0xbf, 0x55, 0x2d, 0x95 },
};

const ICoreWebView2ExecuteScriptResult = extern struct {
    lpVtbl: *const extern struct {
        QueryInterface: *const fn (*ICoreWebView2ExecuteScriptResult, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ICoreWebView2ExecuteScriptResult) callconv(.c) c_ulong,
        Release: *const fn (*ICoreWebView2ExecuteScriptResult) callconv(.c) c_ulong,
        get_Succeeded: *const fn (*ICoreWebView2ExecuteScriptResult, *BOOL) callconv(.c) HRESULT,
        get_ResultAsJson: *const fn (*ICoreWebView2ExecuteScriptResult, *?LPWSTR) callconv(.c) HRESULT,
    },
};

pub const ICoreWebView2WebMessageReceivedEventArgsVtbl = extern struct {
    QueryInterface: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2WebMessageReceivedEventArgs) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2WebMessageReceivedEventArgs) callconv(.c) c_ulong,
    get_Source: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?LPWSTR) callconv(.c) HRESULT,
    get_WebMessageAsJson: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?LPWSTR) callconv(.c) HRESULT,
    TryGetWebMessageAsString: *const fn (*ICoreWebView2WebMessageReceivedEventArgs, *?LPWSTR) callconv(.c) HRESULT,
};

pub const ICoreWebView2WebMessageReceivedEventArgs = extern struct {
    lpVtbl: *ICoreWebView2WebMessageReceivedEventArgsVtbl,
};

// -- ICoreWebView2Settings ---------------------------------------------------

pub const ICoreWebView2SettingsVtbl = extern struct {
    // IUnknown
    QueryInterface: *const fn (*ICoreWebView2Settings, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2Settings) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2Settings) callconv(.c) c_ulong,
    // ICoreWebView2Settings
    get_IsScriptEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_IsScriptEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_IsWebMessageEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_IsWebMessageEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_AreDefaultScriptDialogsEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_AreDefaultScriptDialogsEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_IsStatusBarEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_IsStatusBarEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_AreDevToolsEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_AreDevToolsEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_AreDefaultContextMenusEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_AreDefaultContextMenusEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_AreHostObjectsAllowed: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_AreHostObjectsAllowed: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_IsZoomControlEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_IsZoomControlEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
    get_IsBuiltInErrorPageEnabled: *const fn (*ICoreWebView2Settings, *BOOL) callconv(.c) HRESULT,
    put_IsBuiltInErrorPageEnabled: *const fn (*ICoreWebView2Settings, BOOL) callconv(.c) HRESULT,
};

pub const ICoreWebView2Settings = extern struct {
    lpVtbl: *ICoreWebView2SettingsVtbl,
};

// -- ICoreWebView2PermissionRequestedEventArgs -------------------------------

pub const ICoreWebView2PermissionRequestedEventArgsVtbl = extern struct {
    // IUnknown
    QueryInterface: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
    AddRef: *const fn (*ICoreWebView2PermissionRequestedEventArgs) callconv(.c) c_ulong,
    Release: *const fn (*ICoreWebView2PermissionRequestedEventArgs) callconv(.c) c_ulong,
    // ICoreWebView2PermissionRequestedEventArgs
    get_Uri: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *LPWSTR) callconv(.c) HRESULT,
    get_PermissionKind: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *COREWEBVIEW2_PERMISSION_KIND) callconv(.c) HRESULT,
    get_IsUserInitiated: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *BOOL) callconv(.c) HRESULT,
    get_State: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *COREWEBVIEW2_PERMISSION_STATE) callconv(.c) HRESULT,
    put_State: *const fn (*ICoreWebView2PermissionRequestedEventArgs, COREWEBVIEW2_PERMISSION_STATE) callconv(.c) HRESULT,
    GetDeferral: *const fn (*ICoreWebView2PermissionRequestedEventArgs, *?*anyopaque) callconv(.c) HRESULT,
};

pub const ICoreWebView2PermissionRequestedEventArgs = extern struct {
    lpVtbl: *ICoreWebView2PermissionRequestedEventArgsVtbl,
};

// Permission types for WebView2
pub const COREWEBVIEW2_PERMISSION_KIND = enum(c_int) {
    UNKNOWN_PERMISSION = 0,
    MICROPHONE = 1,
    CAMERA = 2,
    GEOLOCATION = 3,
    NOTIFICATIONS = 4,
    OTHER_SENSORS = 5,
    CLIPBOARD_READ = 6,
};

pub const COREWEBVIEW2_PERMISSION_STATE = enum(c_int) {
    DEFAULT = 0,
    ALLOW = 1,
    DENY = 2,
};

// ============================================================================
// COM callback handler implementations
// ============================================================================
//
// WebView2 initialization is asynchronous. We create small COM objects whose
// vtables point to our Zig functions so the runtime can call us back.
//
// Each handler struct has:
//   - A vtable pointer (first field, required by COM ABI)
//   - A reference count
//   - Pointers back to the shared WebView2InitContext so callbacks can store
//     results and signal completion
// ============================================================================

/// Permission policy for Windows WebView2 (secure by default: camera/mic/geo denied).
pub const PermissionPolicy = extern struct {
    allow_camera: bool = false,
    allow_microphone: bool = false,
    allow_geolocation: bool = false,
    allow_notifications: bool = true,
    allow_clipboard: bool = true,
};

const TrustedOriginSlot = struct {
    window_id: u32 = 0,
    url: ?[]u8 = null,
    inline_html: bool = false,
};

var trusted_origin_slots: [64]TrustedOriginSlot = @splat(.{});

fn rememberTrustedOrigin(window_id: u32, raw_url: []const u8, inline_html: bool) void {
    const duped = std.heap.c_allocator.dupe(u8, raw_url) catch return;
    for (&trusted_origin_slots) |*slot| {
        if (slot.window_id == window_id) {
            if (slot.url) |old| std.heap.c_allocator.free(old);
            slot.url = duped;
            slot.inline_html = inline_html;
            return;
        }
    }
    for (&trusted_origin_slots) |*slot| {
        if (slot.window_id == 0) {
            slot.* = .{ .window_id = window_id, .url = duped, .inline_html = inline_html };
            return;
        }
    }
    // Fail-closed: never evict slot 0 (main window) or any active window's origin.
    std.heap.c_allocator.free(duped);
    std.log.warn("windows: trusted origin table full (64); refusing to register additional window origin", .{});
}

fn forgetTrustedOrigin(window_id: u32) void {
    for (&trusted_origin_slots) |*slot| {
        if (slot.window_id == window_id) {
            if (slot.url) |old| std.heap.c_allocator.free(old);
            slot.* = .{};
        }
    }
}

fn trustedOriginFor(window_id: u32) ?struct { url: bridge_origin.URL, inline_html: bool } {
    for (&trusted_origin_slots) |slot| {
        if (slot.window_id == window_id) {
            const raw = slot.url orelse return null;
            const parsed = bridge_origin.parseURL(raw) orelse return null;
            return .{ .url = parsed, .inline_html = slot.inline_html };
        }
    }
    return null;
}

const ICoreWebView2NavigationStartingEventArgs = extern struct {
    lpVtbl: *const extern struct {
        QueryInterface: *const fn (*ICoreWebView2NavigationStartingEventArgs, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ICoreWebView2NavigationStartingEventArgs) callconv(.c) c_ulong,
        Release: *const fn (*ICoreWebView2NavigationStartingEventArgs) callconv(.c) c_ulong,
        get_Uri: *const fn (*ICoreWebView2NavigationStartingEventArgs, *?LPWSTR) callconv(.c) HRESULT,
        get_IsUserInitiated: *const fn (*ICoreWebView2NavigationStartingEventArgs, *BOOL) callconv(.c) HRESULT,
        get_IsRedirected: *const fn (*ICoreWebView2NavigationStartingEventArgs, *BOOL) callconv(.c) HRESULT,
        get_RequestHeaders: *const fn (*ICoreWebView2NavigationStartingEventArgs, *?*anyopaque) callconv(.c) HRESULT,
        get_Cancel: *const fn (*ICoreWebView2NavigationStartingEventArgs, *BOOL) callconv(.c) HRESULT,
        put_Cancel: *const fn (*ICoreWebView2NavigationStartingEventArgs, BOOL) callconv(.c) HRESULT,
    },
};

const ICoreWebView2NavigationCompletedEventArgs = extern struct {
    lpVtbl: *const extern struct {
        QueryInterface: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ICoreWebView2NavigationCompletedEventArgs) callconv(.c) c_ulong,
        Release: *const fn (*ICoreWebView2NavigationCompletedEventArgs) callconv(.c) c_ulong,
        get_IsSuccess: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *BOOL) callconv(.c) HRESULT,
        get_WebErrorStatus: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *c_int) callconv(.c) HRESULT,
        get_NavigationId: *const fn (*ICoreWebView2NavigationCompletedEventArgs, *u64) callconv(.c) HRESULT,
    },
};

const ICoreWebView2ProcessFailedEventArgs = extern struct {
    lpVtbl: *const extern struct {
        QueryInterface: *const fn (*ICoreWebView2ProcessFailedEventArgs, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ICoreWebView2ProcessFailedEventArgs) callconv(.c) c_ulong,
        Release: *const fn (*ICoreWebView2ProcessFailedEventArgs) callconv(.c) c_ulong,
        get_ProcessFailedKind: *const fn (*ICoreWebView2ProcessFailedEventArgs, *c_int) callconv(.c) HRESULT,
    },
};

var startup_trace_origin_ms: u64 = 0;

fn startupTraceEnabled() bool {
    var val_buf: [16]u16 = undefined;
    const trace_var = [_:0]u16{ 'C', 'R', 'A', 'F', 'T', '_', 'W', 'I', 'N', 'D', 'O', 'W', 'S', '_', 'S', 'T', 'A', 'R', 'T', 'U', 'P', '_', 'T', 'R', 'A', 'C', 'E' };
    const n = GetEnvironmentVariableW(&trace_var, &val_buf, val_buf.len);
    if (n == 1 and val_buf[0] == '1') return true;
    var path_buf: [4]u16 = undefined;
    const file_var = [_:0]u16{ 'C', 'R', 'A', 'F', 'T', '_', 'W', 'I', 'N', 'D', 'O', 'W', 'S', '_', 'S', 'T', 'A', 'R', 'T', 'U', 'P', '_', 'T', 'R', 'A', 'C', 'E', '_', 'F', 'I', 'L', 'E' };
    return GetEnvironmentVariableW(&file_var, &path_buf, path_buf.len) > 0;
}

fn startupTrace(comptime fmt: []const u8, args: anytype) void {
    if (!startupTraceEnabled()) return;
    const now = GetTickCount64();
    if (startup_trace_origin_ms == 0) startup_trace_origin_ms = now;
    const elapsed = now -| startup_trace_origin_ms;
    const pid = GetCurrentProcessId();
    var line_buf: [1024]u8 = undefined;
    const line = std.fmt.bufPrint(&line_buf, "[craft-win-trace pid={d} +{d}ms] " ++ fmt ++ "\n", .{ pid, elapsed } ++ args) catch return;
    std.debug.print("{s}", .{line});

    var path_buf: [1024]u16 = undefined;
    const file_var = [_:0]u16{ 'C', 'R', 'A', 'F', 'T', '_', 'W', 'I', 'N', 'D', 'O', 'W', 'S', '_', 'S', 'T', 'A', 'R', 'T', 'U', 'P', '_', 'T', 'R', 'A', 'C', 'E', '_', 'F', 'I', 'L', 'E' };
    const path_len = GetEnvironmentVariableW(&file_var, &path_buf, path_buf.len - 1);
    if (path_len == 0 or path_len >= path_buf.len - 1) return;
    path_buf[path_len] = 0;
    const handle = CreateFileW(
        @ptrCast(&path_buf),
        FILE_APPEND_DATA,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
        null,
        OPEN_ALWAYS,
        FILE_ATTRIBUTE_NORMAL,
        null,
    );
    if (handle == INVALID_HANDLE_VALUE) return;
    defer _ = CloseHandle(handle);
    var written: DWORD = 0;
    _ = WriteFile(handle, line.ptr, @intCast(line.len), &written, null);
}

/// Pump Win32 messages until `done` (or optional `failed`) becomes true.
/// Uses `PeekMessageW` + `MsgWaitForMultipleObjects(..., QS_ALLINPUT)` instead
/// of a bare blocking `GetMessageW` so COM callbacks delivered via non-queued
/// `SendMessage` never deadlock a hidden window before `ShowWindow` (#668).
fn pumpUntil(done: *const bool, failed: ?*const bool, stage: []const u8, hwnd: HWND) bool {
    _ = hwnd;
    var msg: MSG = undefined;
    var quit_requested = false;
    const started = GetTickCount64();
    var next_heartbeat: u64 = 5_000;
    while (!done.* and !(if (failed) |f| f.* else false)) {
        while (PeekMessageW(&msg, null, 0, 0, PM_REMOVE) != 0) {
            if (msg.message == WM_QUIT) {
                quit_requested = true;
                startupTrace("pump_quit stage={s}", .{stage});
                return quit_requested;
            }
            _ = TranslateMessage(&msg);
            _ = DispatchMessageW(&msg);
            if (done.* or (if (failed) |f| f.* else false)) return quit_requested;
        }
        if (done.* or (if (failed) |f| f.* else false)) break;
        const elapsed = GetTickCount64() -| started;
        if (elapsed >= next_heartbeat) {
            startupTrace("startup_wait stage={s} elapsed={d}ms", .{ stage, elapsed });
            next_heartbeat += 5_000;
        }
        _ = MsgWaitForMultipleObjects(0, null, 0, 250, QS_ALLINPUT);
    }
    return quit_requested;
}

/// Resolve a writable per-user WebView2 user data folder outside Program Files
/// (`CRAFT_WEBVIEW2_USER_DATA_FOLDER` or `%LOCALAPPDATA%\Craft\WebView2\<key>`)
/// so MSI-installed apps do not contend on `C:\Program Files\craft\craft.exe.WebView2` (#668).
fn formatUserDataFolderUtf8(
    allocator: std.mem.Allocator,
    override_dir: ?[]const u8,
    local_appdata: ?[]const u8,
    app_key: usize,
    data_store: ?[]const u8,
) ?[]u8 {
    if (data_store) |store_name| {
        const hex = window_registry.formatDataStoreHex(window_registry.dataStoreIdentifier(store_name));
        if (override_dir) |override| {
            return std.fmt.allocPrint(allocator, "{s}-stores\\{s}", .{ override, hex }) catch null;
        }
        const local = local_appdata orelse return null;
        return std.fmt.allocPrint(allocator, "{s}\\Craft\\WebView2\\{x}-stores\\{s}", .{ local, app_key, hex }) catch null;
    }
    if (override_dir) |override| {
        return allocator.dupe(u8, override) catch null;
    }
    const local = local_appdata orelse return null;
    return std.fmt.allocPrint(allocator, "{s}\\Craft\\WebView2\\{x}", .{ local, app_key }) catch null;
}

fn resolveWebView2UserDataFolderUtf8(allocator: std.mem.Allocator, data_store: ?[]const u8) ?[]u8 {
    var env_buf: [1024]u16 = undefined;
    const override_var = [_:0]u16{ 'C', 'R', 'A', 'F', 'T', '_', 'W', 'E', 'B', 'V', 'I', 'E', 'W', '2', '_', 'U', 'S', 'E', 'R', '_', 'D', 'A', 'T', 'A', '_', 'F', 'O', 'L', 'D', 'E', 'R' };
    const override_len = GetEnvironmentVariableW(&override_var, &env_buf, env_buf.len - 1);
    const override_utf8: ?[]u8 = if (override_len > 0 and override_len < env_buf.len - 1)
        desktop_bridge_text.fromUtf16(allocator, env_buf[0..override_len]) catch null
    else
        null;
    defer if (override_utf8) |s| allocator.free(s);

    const local_var = [_:0]u16{ 'L', 'O', 'C', 'A', 'L', 'A', 'P', 'P', 'D', 'A', 'T', 'A' };
    const local_len = if (override_utf8 == null) GetEnvironmentVariableW(&local_var, &env_buf, env_buf.len - 64) else 0;
    const local_utf8: ?[]u8 = if (local_len > 0 and local_len < env_buf.len - 64)
        desktop_bridge_text.fromUtf16(allocator, env_buf[0..local_len]) catch null
    else
        null;
    defer if (local_utf8) |s| allocator.free(s);

    const key = applicationKey() catch 1;
    return formatUserDataFolderUtf8(allocator, override_utf8, local_utf8, key, data_store);
}

fn resolveWebView2UserDataFolder(allocator: std.mem.Allocator, data_store: ?[]const u8) ?[:0]u16 {
    const full_utf8 = resolveWebView2UserDataFolderUtf8(allocator, data_store) orelse return null;
    defer allocator.free(full_utf8);
    io_context.cwd().createDirPath(io_context.get(), full_utf8) catch {};
    const wide_len = std.unicode.calcUtf16LeLen(full_utf8) catch return null;
    const out = allocator.allocSentinel(u16, wide_len, 0) catch return null;
    _ = std.unicode.utf8ToUtf16Le(out, full_utf8) catch {
        allocator.free(out);
        return null;
    };
    _ = CreateDirectoryW(out.ptr, null);
    return out;
}

/// Shared mutable state used during async WebView2 initialization.
const WebView2InitContext = struct {
    hwnd: HWND,
    controller: ?*ICoreWebView2Controller = null,
    webview: ?*ICoreWebView2 = null,
    init_done: bool = false,
    init_failed: bool = false,
    started_ms: u64 = 0,
    env_done_ms: u64 = 0,
    dev_tools: bool = (builtin.mode == .debug),
    permissions: PermissionPolicy = .{},
};

// -- Environment completed handler -------------------------------------------

const EnvironmentCompletedHandler = extern struct {
    lpVtbl: *const EnvironmentCompletedHandlerVtbl,
    ref_count: c_ulong,
    ctx: *WebView2InitContext,

    const EnvironmentCompletedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*EnvironmentCompletedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*EnvironmentCompletedHandler) callconv(.c) c_ulong,
        Release: *const fn (*EnvironmentCompletedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*EnvironmentCompletedHandler, HRESULT, ?*ICoreWebView2Environment) callconv(.c) HRESULT,
    };

    const vtbl_instance = EnvironmentCompletedHandlerVtbl{
        .QueryInterface = &envQueryInterface,
        .AddRef = &envAddRef,
        .Release = &envRelease,
        .Invoke = &envInvoke,
    };

    fn envQueryInterface(self: *EnvironmentCompletedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = envAddRef(self);
        return S_OK;
    }

    fn envAddRef(self: *EnvironmentCompletedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn envRelease(self: *EnvironmentCompletedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn envInvoke(self: *EnvironmentCompletedHandler, hr: HRESULT, env: ?*ICoreWebView2Environment) callconv(.c) HRESULT {
        const now = GetTickCount64();
        self.ctx.env_done_ms = now;
        startupTrace("env_create_done hr=0x{x} dt={d}ms", .{ @as(u32, @bitCast(hr)), now -| self.ctx.started_ms });
        if (hr != S_OK) {
            std.debug.print("[WebView2] Environment creation failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            self.ctx.init_failed = true;
            _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
            return hr;
        }
        const environment = env orelse {
            std.debug.print("[WebView2] Environment creation returned null\n", .{});
            self.ctx.init_failed = true;
            _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
            return -1; // E_FAIL
        };

        const ctrl_handler = std.heap.c_allocator.create(ControllerCompletedHandler) catch {
            self.ctx.init_failed = true;
            _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
            return -1;
        };
        ctrl_handler.* = .{
            .lpVtbl = &ControllerCompletedHandler.vtbl_instance,
            .ref_count = 1,
            .ctx = self.ctx,
        };

        startupTrace("controller_create_start", .{});
        const result = environment.lpVtbl.CreateCoreWebView2Controller(
            environment,
            self.ctx.hwnd,
            ctrl_handler,
        );
        _ = ControllerCompletedHandler.ctrlRelease(ctrl_handler);
        if (result != S_OK) {
            std.debug.print("[WebView2] CreateCoreWebView2Controller call failed: 0x{x}\n", .{@as(u32, @bitCast(result))});
            startupTrace("controller_create_call_failed hr=0x{x}", .{@as(u32, @bitCast(result))});
            self.ctx.init_failed = true;
            _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
        }
        return result;
    }
};

// ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler is used by the
// extern CreateCoreWebView2EnvironmentWithOptions. We redefine it here as
// a concrete type alias so the extern declaration is satisfied.
pub const ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler = EnvironmentCompletedHandler;

// -- Controller completed handler --------------------------------------------

const ControllerCompletedHandler = extern struct {
    lpVtbl: *const ControllerCompletedHandlerVtbl,
    ref_count: c_ulong,
    ctx: *WebView2InitContext,

    const ControllerCompletedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*ControllerCompletedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ControllerCompletedHandler) callconv(.c) c_ulong,
        Release: *const fn (*ControllerCompletedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*ControllerCompletedHandler, HRESULT, ?*ICoreWebView2Controller) callconv(.c) HRESULT,
    };

    const vtbl_instance = ControllerCompletedHandlerVtbl{
        .QueryInterface = &ctrlQueryInterface,
        .AddRef = &ctrlAddRef,
        .Release = &ctrlRelease,
        .Invoke = &ctrlInvoke,
    };

    fn ctrlQueryInterface(self: *ControllerCompletedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = ctrlAddRef(self);
        return S_OK;
    }

    fn ctrlAddRef(self: *ControllerCompletedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn ctrlRelease(self: *ControllerCompletedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn ctrlInvoke(self: *ControllerCompletedHandler, hr: HRESULT, ctrl: ?*ICoreWebView2Controller) callconv(.c) HRESULT {
        defer _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
        const now = GetTickCount64();
        startupTrace("controller_create_done hr=0x{x} dt={d}ms", .{ @as(u32, @bitCast(hr)), now -| self.ctx.env_done_ms });
        if (hr != S_OK) {
            std.debug.print("[WebView2] Controller creation failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            self.ctx.init_failed = true;
            return hr;
        }

        const controller = ctrl orelse {
            std.debug.print("[WebView2] Controller creation returned null\n", .{});
            self.ctx.init_failed = true;
            return -1;
        };

        // Get the ICoreWebView2 from the controller
        var webview: *ICoreWebView2 = undefined;
        var get_hr = controller.lpVtbl.get_CoreWebView2(controller, &webview);
        if (get_hr != S_OK) {
            std.debug.print("[WebView2] get_CoreWebView2 failed: 0x{x}\n", .{@as(u32, @bitCast(get_hr))});
            self.ctx.init_failed = true;
            return get_hr;
        }

        // Configure settings
        var settings: *ICoreWebView2Settings = undefined;
        get_hr = webview.lpVtbl.get_Settings(webview, &settings);
        if (get_hr == S_OK) {
            _ = settings.lpVtbl.put_IsScriptEnabled(settings, 1);
            _ = settings.lpVtbl.put_IsWebMessageEnabled(settings, 1);
            _ = settings.lpVtbl.put_AreDefaultContextMenusEnabled(settings, 1);
            _ = settings.lpVtbl.put_AreDevToolsEnabled(settings, if (self.ctx.dev_tools) @as(BOOL, 1) else @as(BOOL, 0));
            _ = settings.lpVtbl.put_IsStatusBarEnabled(settings, 0);
            _ = settings.lpVtbl.put_IsZoomControlEnabled(settings, 0);
        }

        // Size the webview to fill the client area
        var bounds: RECT = undefined;
        _ = GetClientRect(self.ctx.hwnd, &bounds);
        _ = controller.lpVtbl.put_Bounds(controller, bounds);
        _ = controller.lpVtbl.put_IsVisible(controller, 1);

        // Register permission handler enforcing per-window PermissionPolicy
        const perm_handler = std.heap.c_allocator.create(PermissionRequestedHandler) catch {
            self.ctx.init_failed = true;
            return -1;
        };
        perm_handler.* = .{
            .lpVtbl = &PermissionRequestedHandler.vtbl_instance,
            .ref_count = 1,
            .policy = self.ctx.permissions,
        };
        var perm_token: EventRegistrationToken = .{ .value = 0 };
        const perm_hr = webview.lpVtbl.add_PermissionRequested(webview, perm_handler, &perm_token);
        _ = PermissionRequestedHandler.permRelease(perm_handler);
        if (!succeeded(perm_hr)) {
            self.ctx.init_failed = true;
            return perm_hr;
        }

        // The callback only lends us the controller. Keep our own reference
        // past Invoke so WebView2 does not close before Window.create uses it.
        _ = controller.lpVtbl.AddRef(controller);

        // Store results
        var browser_pid: c_ulong = 0;
        _ = webview.lpVtbl.get_BrowserProcessId(webview, &browser_pid);
        self.ctx.controller = controller;
        self.ctx.webview = webview;
        self.ctx.init_done = true;

        startupTrace("webview2_ready browser_pid={d} total_dt={d}ms", .{ browser_pid, GetTickCount64() -| self.ctx.started_ms });
        std.debug.print("[WebView2] Initialization complete\n", .{});
        return S_OK;
    }
};

pub const ICoreWebView2CreateCoreWebView2ControllerCompletedHandler = ControllerCompletedHandler;

// -- Permission requested event handler --------------------------------------

const PermissionRequestedHandler = extern struct {
    lpVtbl: *const PermissionRequestedHandlerVtbl,
    ref_count: c_ulong,
    policy: PermissionPolicy,

    const PermissionRequestedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*PermissionRequestedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*PermissionRequestedHandler) callconv(.c) c_ulong,
        Release: *const fn (*PermissionRequestedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*PermissionRequestedHandler, *ICoreWebView2, *ICoreWebView2PermissionRequestedEventArgs) callconv(.c) HRESULT,
    };

    const vtbl_instance = PermissionRequestedHandlerVtbl{
        .QueryInterface = &permQueryInterface,
        .AddRef = &permAddRef,
        .Release = &permRelease,
        .Invoke = &permInvoke,
    };

    fn permQueryInterface(self: *PermissionRequestedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = permAddRef(self);
        return S_OK;
    }

    fn permAddRef(self: *PermissionRequestedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn permRelease(self: *PermissionRequestedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn permInvoke(self: *PermissionRequestedHandler, webview: *ICoreWebView2, args: *ICoreWebView2PermissionRequestedEventArgs) callconv(.c) HRESULT {
        var kind: COREWEBVIEW2_PERMISSION_KIND = .UNKNOWN_PERMISSION;
        _ = args.lpVtbl.get_PermissionKind(args, &kind);

        // Fail-closed: verify the requesting URI matches the window's trusted
        // origin before granting any sensitive permission.
        var origin_trusted = false;
        if (desktop_windows.byWebview(@intFromPtr(webview))) |entry| {
            if (trustedOriginFor(entry.id)) |trusted| {
                var uri_wide: LPWSTR = undefined;
                if (succeeded(args.lpVtbl.get_Uri(args, &uri_wide))) {
                    defer CoTaskMemFree(@ptrCast(uri_wide));
                    if (desktop_bridge_text.fromUtf16(std.heap.c_allocator, std.mem.span(uri_wide))) |uri_utf8| {
                        defer std.heap.c_allocator.free(uri_utf8);
                        if (bridge_origin.parseURL(uri_utf8)) |candidate| {
                            origin_trusted = bridge_origin.sameOrigin(trusted.url, candidate) or
                                (trusted.inline_html and std.ascii.eqlIgnoreCase(candidate.scheme, "about") and std.mem.eql(u8, candidate.path, "blank"));
                        }
                    } else |_| {}
                }
            }
        }

        const allowed = origin_trusted and switch (kind) {
            .CAMERA => self.policy.allow_camera,
            .MICROPHONE => self.policy.allow_microphone,
            .GEOLOCATION => self.policy.allow_geolocation,
            .NOTIFICATIONS => self.policy.allow_notifications,
            .CLIPBOARD_READ => self.policy.allow_clipboard,
            else => false,
        };
        _ = args.lpVtbl.put_State(args, if (allowed) .ALLOW else .DENY);
        return S_OK;
    }
};

pub const ICoreWebView2PermissionRequestedEventHandler = PermissionRequestedHandler;

// -- Page-to-host message handler --------------------------------------------

const WebMessageReceivedHandler = extern struct {
    lpVtbl: *const WebMessageReceivedHandlerVtbl,
    ref_count: c_ulong,
    window_id: u32,

    const WebMessageReceivedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*WebMessageReceivedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*WebMessageReceivedHandler) callconv(.c) c_ulong,
        Release: *const fn (*WebMessageReceivedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*WebMessageReceivedHandler, *ICoreWebView2, *ICoreWebView2WebMessageReceivedEventArgs) callconv(.c) HRESULT,
    };

    const vtbl_instance = WebMessageReceivedHandlerVtbl{
        .QueryInterface = &queryInterface,
        .AddRef = &addRef,
        .Release = &release,
        .Invoke = &invoke,
    };

    fn queryInterface(self: *WebMessageReceivedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *WebMessageReceivedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *WebMessageReceivedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *WebMessageReceivedHandler, _: *ICoreWebView2, args: *ICoreWebView2WebMessageReceivedEventArgs) callconv(.c) HRESULT {
        // The handler is registered on exactly one native WebView2 instance.
        // Bind its live registry id rather than comparing raw COM interface
        // pointers, which need not have the same address for one object.
        const entry = desktop_windows.byId(self.window_id) orelse return S_OK;
        // Fail-closed: verify sender source URI matches the window's trusted origin.
        const trusted = trustedOriginFor(self.window_id) orelse return S_OK;
        var source_wide: ?LPWSTR = null;
        if (!succeeded(args.lpVtbl.get_Source(args, &source_wide))) return S_OK;
        const sw = source_wide orelse return S_OK;
        defer CoTaskMemFree(@ptrCast(sw));
        const source_utf8 = desktop_bridge_text.fromUtf16(std.heap.c_allocator, std.mem.span(sw)) catch return S_OK;
        defer std.heap.c_allocator.free(source_utf8);
        const candidate = bridge_origin.parseURL(source_utf8) orelse return S_OK;
        const frame_origin = if (trusted.inline_html and std.ascii.eqlIgnoreCase(candidate.scheme, "about") and std.mem.eql(u8, candidate.path, "blank"))
            trusted.url
        else
            candidate;
        if (!bridge_origin.allowsBridge(trusted.url, frame_origin, candidate, true, trusted.inline_html)) {
            return S_OK;
        }
        var message_wide: ?LPWSTR = null;
        if (!succeeded(args.lpVtbl.get_WebMessageAsJson(args, &message_wide))) return S_OK;
        const wide = message_wide orelse return S_OK;
        defer CoTaskMemFree(@ptrCast(wide));
        const wide_text = std.mem.span(wide);
        const message = desktop_bridge_text.fromUtf16(std.heap.c_allocator, wide_text) catch return S_OK;
        defer std.heap.c_allocator.free(message);

        var envelope = desktop_bridge_envelope.parse(std.heap.c_allocator, message) catch return S_OK;
        defer envelope.deinit();
        window_context.push(entry.window, entry.webview);
        defer window_context.pop();
        request_context.push(envelope.request_id);
        defer request_context.pop();

        if (!desktop_capabilities.allowsNamespace(envelope.kind)) {
            bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
            return S_OK;
        }

        if (std.mem.eql(u8, envelope.kind, "clipboard")) {
            if (comptime bridgeCompiled(.clipboard)) {
                var clipboard = @import("bridge_clipboard.zig").ClipboardBridge.init(std.heap.c_allocator);
                clipboard.handleDesktopText(envelope.action, envelope.data) catch |err| {
                    bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
                };
            } else {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
            }
            return S_OK;
        }
        if (std.mem.eql(u8, envelope.kind, "notification")) {
            if (comptime bridgeCompiled(.notification)) {
                var notification = @import("bridge_notification.zig").NotificationBridge.init(std.heap.c_allocator);
                defer notification.deinit();
                notification.handleWindowsDesktop(envelope.action, envelope.data orelse "") catch |err| {
                    bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
                };
            } else {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.BridgeError.CapabilityDisabled);
            }
            return S_OK;
        }
        if (std.mem.eql(u8, envelope.kind, "fileDrop")) {
            // The dropped files ride on the message as additional objects.
            windows_desktop.deliverFileDrop(args, entry.webview);
            return S_OK;
        }
        if (!std.mem.eql(u8, envelope.kind, "window")) {
            handleDesktopAction(entry, envelope.kind, envelope.action, envelope.data) catch |err| {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
            };
            return S_OK;
        }
        if (std.mem.eql(u8, envelope.action, "open") or std.mem.eql(u8, envelope.action, "create")) {
            // WebView2 does not deliver async completion callbacks inside its
            // own event callback. Window.create pumps until such a callback,
            // so run it from a posted Win32 message after Invoke returns.
            queueWindowOpen(entry, envelope.action, envelope.data, envelope.request_id) catch |err| {
                bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
            };
            return S_OK;
        }
        handleWindowAction(envelope.action, envelope.data) catch |err| {
            bridge_error.sendErrorToJS(std.heap.c_allocator, envelope.action, bridge_error.fromHandlerError(err));
        };
        return S_OK;
    }
};

const compiled_desktop_bridges_mask: desktop_capabilities.Mask = if (@hasDecl(@import("root"), "craft_desktop_bridges_mask"))
    @import("root").craft_desktop_bridges_mask
else
    desktop_capabilities.all_mask;

fn bridgeCompiled(comptime cap: desktop_capabilities.Capability) bool {
    return (compiled_desktop_bridges_mask & desktop_capabilities.bit(cap)) != 0;
}

fn validateJsNavigationUrl(sender_id: usize, url: []const u8) !void {
    const candidate = bridge_origin.parseURL(url) orelse return error.UrlSchemeNotAllowed;
    const is_http = (std.ascii.eqlIgnoreCase(candidate.scheme, "https") or
        std.ascii.eqlIgnoreCase(candidate.scheme, "http")) and candidate.host.len > 0;
    if (!is_http) return error.UrlSchemeNotAllowed;
    const trusted = trustedOriginFor(@intCast(sender_id)) orelse return error.PermissionDenied;
    const allow = if (trusted.inline_html)
        bridge_origin.sameOrigin(trusted.url, candidate)
    else
        bridge_origin.allowsNavigation(trusted.url, candidate, false);
    if (!allow) return error.PermissionDenied;
}

/// Namespaces beyond `window`, `clipboard` and `notification`. Anything not
/// named here is not implemented on Windows and says so to the caller.
fn handleDesktopAction(entry: desktop_window_registry.Entry, kind: []const u8, action: []const u8, data: ?[]const u8) !void {
    const eql = std.mem.eql;
    if (eql(u8, kind, "menu")) return windows_desktop.handleMenu(action, data, entry.id);
    if (eql(u8, kind, "dialog")) {
        if (comptime bridgeCompiled(.dialog)) return windows_desktop.queueDialog(action, data, entry.id);
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "nativeUI") and eql(u8, action, "showContextMenu"))
        return windows_desktop.queueContextMenu(data, entry.id);
    if (eql(u8, kind, "timers")) {
        bridge_timers.handleMessage(std.heap.c_allocator, action, data orelse "{}");
        return;
    }
    if (eql(u8, kind, "tray")) {
        if (global_tray_bridge == null) {
            global_tray_bridge = bridge_tray.TrayBridge.init(std.heap.c_allocator);
        }
        global_tray_bridge.?.tray_handle = global_tray_handle;
        try global_tray_bridge.?.handleMessageInternal(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "log")) {
        var log_bridge = bridge_log.LogBridge.init(std.heap.c_allocator);
        try log_bridge.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "prefs")) {
        if (global_prefs_bridge == null) {
            global_prefs_bridge = bridge_prefs.PrefsBridge.init(std.heap.c_allocator);
        }
        try global_prefs_bridge.?.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "capabilities")) {
        var caps_bridge = bridge_capabilities.CapabilitiesBridge.init(std.heap.c_allocator);
        try caps_bridge.handleMessage(action, data orelse "");
        return;
    }
    if (eql(u8, kind, "fs")) {
        if (comptime bridgeCompiled(.fs)) {
            if (eql(u8, action, "watch") or eql(u8, action, "unwatch")) {
                return error.PlatformNotSupported;
            }
            if (global_fs_bridge == null) {
                global_fs_bridge = @import("bridge_fs.zig").FSBridge.init(std.heap.c_allocator);
            }
            try global_fs_bridge.?.handleMessageInternal(action, data orelse "");
            return;
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "shell")) {
        if (comptime bridgeCompiled(.shell)) {
            if (global_shell_bridge == null) {
                global_shell_bridge = @import("bridge_shell.zig").ShellBridge.init(std.heap.c_allocator);
            }
            try global_shell_bridge.?.handleMessageInternal(action, data orelse "");
            return;
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "autoLaunch")) {
        if (comptime bridgeCompiled(.auto_launch)) {
            var autolaunch = bridge_autolaunch.AutoLaunchBridge.init(std.heap.c_allocator);
            return autolaunch.handleMessage(action, data orelse "");
        }
        return error.CapabilityDisabled;
    }
    if (eql(u8, kind, "app")) {
        if (eql(u8, action, "quit")) return closeAllWindows();
        if (eql(u8, action, "relaunch")) {
            try desktop_instance.spawnRelaunch(std.heap.c_allocator);
            return closeAllWindows();
        }
    }
    return error.PlatformNotSupported;
}

/// Ask every window to close for explicit app shutdown/relaunch (#588).
fn closeAllWindows() void {
    app_quitting = true;
    var handles: [desktop_window_registry.capacity]usize = undefined;
    const live = desktop_windows.liveWebviews(&handles);
    if (live.len == 0) {
        App.quit();
        return;
    }
    for (live) |webview| {
        const entry = desktop_windows.byWebview(webview) orelse continue;
        _ = PostMessageW(@ptrFromInt(entry.window), WM_CLOSE, 0, 0);
    }
}

fn desktopTarget(id: u32) ?windows_desktop.Target {
    const entry = desktop_windows.byId(id) orelse return null;
    return .{ .window = entry.window, .webview = entry.webview, .controller = entry.context };
}

fn desktopToggleFullscreen(id: u32) void {
    const entry = desktop_windows.byId(id) orelse return;
    setWindowFullscreen(entry, !entry.fullscreen) catch {};
}

fn desktopWindowId(window: usize) ?u32 {
    const entry = desktop_windows.byWindow(window) orelse return null;
    return entry.id;
}

/// Evaluate a script in one specific live web view, whatever its length.
pub fn evalInWebview(webview_handle: usize, script: []const u8) void {
    if (desktop_windows.byWebview(webview_handle) == null) return;
    var wide = desktop_script_encoding.encode(std.heap.c_allocator, script) catch return;
    defer wide.deinit(std.heap.c_allocator);
    const webview: *ICoreWebView2 = @ptrFromInt(webview_handle);
    const handler = std.heap.c_allocator.create(ExecuteScriptCompletedHandler) catch return;
    handler.* = .{ .lpVtbl = &ExecuteScriptCompletedHandler.vtbl_instance, .ref_count = 1 };
    _ = webview.lpVtbl.ExecuteScript(webview, wide.ptr(), handler);
    _ = ExecuteScriptCompletedHandler.esRelease(handler);
}

// -- ExecuteScript completed handler (fire-and-forget) -----------------------

const ExecuteScriptCompletedHandler = extern struct {
    lpVtbl: *const ExecuteScriptCompletedHandlerVtbl,
    ref_count: c_ulong,

    const ExecuteScriptCompletedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*ExecuteScriptCompletedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ExecuteScriptCompletedHandler) callconv(.c) c_ulong,
        Release: *const fn (*ExecuteScriptCompletedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*ExecuteScriptCompletedHandler, HRESULT, LPCWSTR) callconv(.c) HRESULT,
    };

    const vtbl_instance = ExecuteScriptCompletedHandlerVtbl{
        .QueryInterface = &esQueryInterface,
        .AddRef = &esAddRef,
        .Release = &esRelease,
        .Invoke = &esInvoke,
    };

    fn esQueryInterface(self: *ExecuteScriptCompletedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = esAddRef(self);
        return S_OK;
    }

    fn esAddRef(self: *ExecuteScriptCompletedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn esRelease(self: *ExecuteScriptCompletedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn esInvoke(_: *ExecuteScriptCompletedHandler, hr: HRESULT, _: LPCWSTR) callconv(.c) HRESULT {
        if (hr != S_OK) {
            std.debug.print("[WebView2] ExecuteScript completed with error: 0x{x}\n", .{@as(u32, @bitCast(hr))});
        }
        return S_OK;
    }
};

pub const ICoreWebView2ExecuteScriptCompletedHandler = ExecuteScriptCompletedHandler;

// -- Resultful page evaluation -----------------------------------------------

var pending_evaluations: desktop_window_evaluations.Tracker = .{};

fn sendEvaluationResult(pending: desktop_window_evaluations.Pending, json: []const u8) void {
    const sender = desktop_windows.byId(pending.sender_id) orelse return;
    window_context.push(sender.window, sender.webview);
    defer window_context.pop();
    request_context.push(pending.request_id);
    defer request_context.pop();
    bridge_error.sendResultToJS(std.heap.c_allocator, "executeJavaScript", json);
}

fn sendEvaluationError(pending: desktop_window_evaluations.Pending, err: bridge_error.BridgeError) void {
    const sender = desktop_windows.byId(pending.sender_id) orelse return;
    window_context.push(sender.window, sender.webview);
    defer window_context.pop();
    request_context.push(pending.request_id);
    defer request_context.pop();
    bridge_error.sendErrorToJS(std.heap.c_allocator, "executeJavaScript", err);
}

fn invalidateEvaluations(window_id: u32) void {
    var cancelled: [desktop_window_evaluations.capacity]desktop_window_evaluations.Pending = undefined;
    for (pending_evaluations.invalidateWindow(window_id, &cancelled)) |pending| {
        if (pending.sender_id != window_id) sendEvaluationError(pending, error.Cancelled);
    }
}

const ScriptResultHandler = extern struct {
    lpVtbl: *const Vtbl,
    ref_count: c_ulong,
    ticket: u64,

    const Vtbl = extern struct {
        QueryInterface: *const fn (*ScriptResultHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ScriptResultHandler) callconv(.c) c_ulong,
        Release: *const fn (*ScriptResultHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*ScriptResultHandler, HRESULT, ?*ICoreWebView2ExecuteScriptResult) callconv(.c) HRESULT,
    };

    const vtbl_instance = Vtbl{ .QueryInterface = &queryInterface, .AddRef = &addRef, .Release = &release, .Invoke = &invoke };

    fn queryInterface(self: *ScriptResultHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *ScriptResultHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *ScriptResultHandler) callconv(.c) c_ulong {
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *ScriptResultHandler, hr: HRESULT, result: ?*ICoreWebView2ExecuteScriptResult) callconv(.c) HRESULT {
        const pending = pending_evaluations.take(self.ticket) orelse return S_OK;
        if (desktop_windows.byId(pending.target_id) == null) return S_OK;
        if (!succeeded(hr) or result == null) {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        }
        var script_succeeded: BOOL = 0;
        if (!succeeded(result.?.lpVtbl.get_Succeeded(result.?, &script_succeeded)) or script_succeeded == 0) {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        }
        var wide: ?LPWSTR = null;
        if (!succeeded(result.?.lpVtbl.get_ResultAsJson(result.?, &wide)) or wide == null) {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        }
        defer CoTaskMemFree(@ptrCast(wide.?));
        const wide_json = wide.?;
        var length: usize = 0;
        while (length <= desktop_bridge_envelope.max_message_bytes and wide_json[length] != 0) : (length += 1) {}
        if (length > desktop_bridge_envelope.max_message_bytes) {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        }
        const json = desktop_bridge_text.fromUtf16(std.heap.c_allocator, wide_json[0..length]) catch {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        };
        defer std.heap.c_allocator.free(json);
        if (!desktop_window_evaluations.validResultJson(json)) {
            sendEvaluationError(pending, error.NativeCallFailed);
            return S_OK;
        }
        sendEvaluationResult(pending, json);
        return S_OK;
    }
};

const NavigationStartingHandler = extern struct {
    lpVtbl: *const Vtbl,
    ref_count: c_ulong,
    window_id: u32,

    const Vtbl = extern struct {
        QueryInterface: *const fn (*NavigationStartingHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*NavigationStartingHandler) callconv(.c) c_ulong,
        Release: *const fn (*NavigationStartingHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*NavigationStartingHandler, *ICoreWebView2, *anyopaque) callconv(.c) HRESULT,
    };

    const vtbl_instance = Vtbl{ .QueryInterface = &queryInterface, .AddRef = &addRef, .Release = &release, .Invoke = &invoke };

    fn queryInterface(self: *NavigationStartingHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *NavigationStartingHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *NavigationStartingHandler) callconv(.c) c_ulong {
        self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *NavigationStartingHandler, _: *ICoreWebView2, raw_args: *anyopaque) callconv(.c) HRESULT {
        if (desktop_windows.byId(self.window_id) != null) invalidateEvaluations(self.window_id);
        const nav_args: *ICoreWebView2NavigationStartingEventArgs = @ptrCast(@alignCast(raw_args));
        const trusted = trustedOriginFor(self.window_id) orelse {
            _ = nav_args.lpVtbl.put_Cancel(nav_args, 1);
            return S_OK;
        };
        var uri_wide: ?LPWSTR = null;
        if (succeeded(nav_args.lpVtbl.get_Uri(nav_args, &uri_wide))) {
            if (uri_wide) |uw| {
                defer CoTaskMemFree(@ptrCast(uw));
                if (desktop_bridge_text.fromUtf16(std.heap.c_allocator, std.mem.span(uw))) |uri_utf8| {
                    defer std.heap.c_allocator.free(uri_utf8);
                    startupTrace("navigation_starting window={d} uri={s}", .{ self.window_id, uri_utf8 });
                    const allow = if (bridge_origin.parseURL(uri_utf8)) |candidate|
                        (if (trusted.inline_html)
                            (bridge_origin.sameOrigin(trusted.url, candidate) and std.mem.eql(u8, trusted.url.path, candidate.path)) or
                                (std.ascii.eqlIgnoreCase(candidate.scheme, "about") and std.mem.eql(u8, candidate.path, "blank"))
                        else
                            bridge_origin.allowsNavigation(trusted.url, candidate, false))
                    else
                        false;
                    if (!allow) {
                        _ = nav_args.lpVtbl.put_Cancel(nav_args, 1);
                    } else if (desktop_windows.byId(self.window_id)) |entry| {
                        bridge_timers.forgetWebView(entry.webview);
                        drag_regions.forget(entry.webview);
                    }
                } else |_| {
                    _ = nav_args.lpVtbl.put_Cancel(nav_args, 1);
                }
            } else {
                _ = nav_args.lpVtbl.put_Cancel(nav_args, 1);
            }
        } else {
            _ = nav_args.lpVtbl.put_Cancel(nav_args, 1);
        }
        return S_OK;
    }
};

const NavigationCompletedHandler = extern struct {
    lpVtbl: *const Vtbl,
    ref_count: c_ulong,
    window_id: u32,

    const Vtbl = extern struct {
        QueryInterface: *const fn (*NavigationCompletedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*NavigationCompletedHandler) callconv(.c) c_ulong,
        Release: *const fn (*NavigationCompletedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*NavigationCompletedHandler, *ICoreWebView2, *anyopaque) callconv(.c) HRESULT,
    };

    const vtbl_instance = Vtbl{ .QueryInterface = &queryInterface, .AddRef = &addRef, .Release = &release, .Invoke = &invoke };

    fn queryInterface(self: *NavigationCompletedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *NavigationCompletedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *NavigationCompletedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *NavigationCompletedHandler, _: *ICoreWebView2, raw_args: *anyopaque) callconv(.c) HRESULT {
        const nav_args: *ICoreWebView2NavigationCompletedEventArgs = @ptrCast(@alignCast(raw_args));
        var is_success: BOOL = 0;
        var error_status: c_int = 0;
        var nav_id: u64 = 0;
        _ = nav_args.lpVtbl.get_IsSuccess(nav_args, &is_success);
        _ = nav_args.lpVtbl.get_WebErrorStatus(nav_args, &error_status);
        _ = nav_args.lpVtbl.get_NavigationId(nav_args, &nav_id);
        startupTrace("navigation_completed window={d} success={} web_error={d} nav_id={d}", .{ self.window_id, is_success != 0, error_status, nav_id });
        return S_OK;
    }
};

const ProcessFailedHandler = extern struct {
    lpVtbl: *const Vtbl,
    ref_count: c_ulong,
    window_id: u32,

    const Vtbl = extern struct {
        QueryInterface: *const fn (*ProcessFailedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ProcessFailedHandler) callconv(.c) c_ulong,
        Release: *const fn (*ProcessFailedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*ProcessFailedHandler, *ICoreWebView2, *anyopaque) callconv(.c) HRESULT,
    };

    const vtbl_instance = Vtbl{ .QueryInterface = &queryInterface, .AddRef = &addRef, .Release = &release, .Invoke = &invoke };

    fn queryInterface(self: *ProcessFailedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *ProcessFailedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *ProcessFailedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *ProcessFailedHandler, _: *ICoreWebView2, raw_args: *anyopaque) callconv(.c) HRESULT {
        const fail_args: *ICoreWebView2ProcessFailedEventArgs = @ptrCast(@alignCast(raw_args));
        var kind: c_int = -1;
        _ = fail_args.lpVtbl.get_ProcessFailedKind(fail_args, &kind);
        std.debug.print("[WebView2] ProcessFailed window={d} kind={d}\n", .{ self.window_id, kind });
        startupTrace("process_failed window={d} kind={d}", .{ self.window_id, kind });
        return S_OK;
    }
};

// -- Document-start script completed handler ---------------------------------

const ScriptInstallContext = struct {
    hwnd: HWND,
    done: bool = false,
    result: HRESULT = -1,
};

const ScriptInstallCompletedHandler = extern struct {
    lpVtbl: *const ScriptInstallCompletedHandlerVtbl,
    ref_count: c_ulong,
    ctx: *ScriptInstallContext,

    const ScriptInstallCompletedHandlerVtbl = extern struct {
        QueryInterface: *const fn (*ScriptInstallCompletedHandler, *const GUID, *?*anyopaque) callconv(.c) HRESULT,
        AddRef: *const fn (*ScriptInstallCompletedHandler) callconv(.c) c_ulong,
        Release: *const fn (*ScriptInstallCompletedHandler) callconv(.c) c_ulong,
        Invoke: *const fn (*ScriptInstallCompletedHandler, HRESULT, LPCWSTR) callconv(.c) HRESULT,
    };

    const vtbl_instance = ScriptInstallCompletedHandlerVtbl{
        .QueryInterface = &queryInterface,
        .AddRef = &addRef,
        .Release = &release,
        .Invoke = &invoke,
    };

    fn queryInterface(self: *ScriptInstallCompletedHandler, _: *const GUID, ppv: *?*anyopaque) callconv(.c) HRESULT {
        ppv.* = @ptrCast(self);
        _ = addRef(self);
        return S_OK;
    }

    fn addRef(self: *ScriptInstallCompletedHandler) callconv(.c) c_ulong {
        self.ref_count += 1;
        return self.ref_count;
    }

    fn release(self: *ScriptInstallCompletedHandler) callconv(.c) c_ulong {
        if (self.ref_count > 0) self.ref_count -= 1;
        const remaining = self.ref_count;
        if (remaining == 0) std.heap.c_allocator.destroy(self);
        return remaining;
    }

    fn invoke(self: *ScriptInstallCompletedHandler, hr: HRESULT, _: LPCWSTR) callconv(.c) HRESULT {
        self.ctx.result = hr;
        self.ctx.done = true;
        _ = PostMessageW(self.ctx.hwnd, WM_NULL, 0, 0);
        return S_OK;
    }
};

// ============================================================================
// WebView2Loader — loaded dynamically at runtime to avoid link-time dependency
// ============================================================================

pub extern "kernel32" fn LoadLibraryW(lpLibFileName: LPCWSTR) callconv(.c) ?*anyopaque;
pub extern "kernel32" fn GetProcAddress(hModule: *anyopaque, lpProcName: [*:0]const u8) callconv(.c) ?*anyopaque;

const CreateCoreWebView2EnvironmentWithOptionsFn = *const fn (
    browserExecutableFolder: ?LPCWSTR,
    userDataFolder: ?LPCWSTR,
    options: ?*anyopaque,
    environmentCreatedHandler: *ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler,
) callconv(.c) HRESULT;

var webview2_create_fn: ?CreateCoreWebView2EnvironmentWithOptionsFn = null;

/// Dynamically load WebView2Loader.dll and resolve CreateCoreWebView2EnvironmentWithOptions.
/// Returns null if WebView2 runtime is not installed.
fn loadWebView2() ?CreateCoreWebView2EnvironmentWithOptionsFn {
    if (webview2_create_fn) |f| return f;
    const dll_name: [:0]const u16 = &[_:0]u16{ 'W', 'e', 'b', 'V', 'i', 'e', 'w', '2', 'L', 'o', 'a', 'd', 'e', 'r', '.', 'd', 'l', 'l' };
    const dll = LoadLibraryW(dll_name.ptr) orelse return null;
    const proc = GetProcAddress(dll, "CreateCoreWebView2EnvironmentWithOptions") orelse return null;
    webview2_create_fn = @ptrCast(proc);
    return webview2_create_fn;
}

// ============================================================================
// Helpers
// ============================================================================

/// Convert a UTF-8 slice to a stack-allocated null-terminated UTF-16 buffer.
fn utf8ToUtf16Z(comptime max_len: usize, input: []const u8) ![max_len]u16 {
    var buf: [max_len]u16 = undefined;
    const len = try std.unicode.utf8ToUtf16Le(&buf, input);
    if (len >= max_len) return error.StringTooLong;
    buf[len] = 0;
    return buf;
}

fn succeeded(hr: HRESULT) bool {
    return hr >= 0;
}

// ============================================================================
// Application state
// ============================================================================

var app_running = false;
var quit_on_last_window_closed: bool = true;
var app_quitting: bool = false;
var window_class_registered = false;
var global_tray_handle: ?*anyopaque = null;
var global_tray_bridge: ?bridge_tray.TrayBridge = null;
var global_prefs_bridge: ?bridge_prefs.PrefsBridge = null;
var global_fs_bridge: if (bridgeCompiled(.fs)) ?@import("bridge_fs.zig").FSBridge else void =
    if (bridgeCompiled(.fs)) null else {};
var global_shell_bridge: if (bridgeCompiled(.shell)) ?@import("bridge_shell.zig").ShellBridge else void =
    if (bridgeCompiled(.shell)) null else {};

fn teardownOptionalBridges() void {
    if (global_prefs_bridge) |*prefs_bridge| {
        prefs_bridge.deinit();
        global_prefs_bridge = null;
    }
    if (comptime bridgeCompiled(.fs)) {
        if (global_fs_bridge) |*fs_bridge| {
            fs_bridge.deinit();
            global_fs_bridge = null;
        }
    }
    if (comptime bridgeCompiled(.shell)) {
        if (global_shell_bridge) |*shell_bridge| {
            shell_bridge.deinit();
            global_shell_bridge = null;
        }
    }
}

pub fn setQuitOnLastWindowClosed(value: bool) void {
    quit_on_last_window_closed = value;
}

pub fn setGlobalTrayHandle(handle: ?*anyopaque) void {
    global_tray_handle = handle;
    if (handle) |h| {
        windows_tray.setActionCallback(&dispatchTrayAction);
        windows_tray.setClickCallback(&dispatchTrayClick);
        if (global_tray_bridge) |*bridge| bridge.setTrayHandle(h);
    } else {
        windows_tray.setActionCallback(null);
        windows_tray.setClickCallback(null);
        if (global_tray_bridge) |*bridge| bridge.tray_handle = null;
    }
}

fn primaryWindowEntry() ?desktop_window_registry.Entry {
    for (desktop_windows.entries) |slot| {
        const entry = slot orelse continue;
        if (window_registry.nameOf(entry.window) == null) return entry;
    }
    return desktop_windows.latest();
}

fn showWindowsEntry(entry: desktop_window_registry.Entry) void {
    const hwnd: HWND = @ptrFromInt(entry.window);
    if (IsIconic(hwnd) != 0) _ = ShowWindow(hwnd, 9); // SW_RESTORE
    _ = ShowWindow(hwnd, SW_SHOW);
    _ = UpdateWindow(hwnd);
    _ = SetForegroundWindow(hwnd);
}

fn deliverTrayActionToJS(action: []const u8) void {
    var buf: [256]u8 = undefined;
    if (tray_menu.deliverActionScript(&buf, action)) |js| {
        evalJS(js) catch {
            tray_menu.enqueuePendingAction(action);
        };
        return;
    }
    tray_menu.enqueuePendingAction(action);
}

fn dispatchTrayClick(_: []const u8) void {
    evalJS("if(window.__craftDeliverTrayClick)window.__craftDeliverTrayClick('left');") catch {
        tray_menu.markPendingClick();
    };
}

fn dispatchTrayAction(action: []const u8) void {
    if (std.mem.eql(u8, action, "quit")) {
        closeAllWindows();
        return;
    }
    if (std.mem.eql(u8, action, "show")) {
        if (primaryWindowEntry()) |entry| showWindowsEntry(entry);
        return;
    }
    if (std.mem.eql(u8, action, "hide")) {
        if (primaryWindowEntry()) |entry| _ = ShowWindow(@ptrFromInt(entry.window), SW_HIDE);
        return;
    }
    if (std.mem.eql(u8, action, "toggle")) {
        if (primaryWindowEntry()) |entry| {
            const hwnd: HWND = @ptrFromInt(entry.window);
            if (IsWindowVisible(hwnd) != 0) _ = ShowWindow(hwnd, SW_HIDE) else showWindowsEntry(entry);
        }
        return;
    }
    if (std.mem.eql(u8, action, "preferences") or std.mem.eql(u8, action, "about")) {
        if (primaryWindowEntry()) |entry| showWindowsEntry(entry);
        deliverTrayActionToJS(action);
        return;
    }
    deliverTrayActionToJS(action);
}
const CLASS_NAME: [:0]const u16 = &[_:0]u16{ 'Z', 'y', 't', 'e', 'W', 'i', 'n', 'd', 'o', 'w' };
const DEEP_LINK_PROP: [:0]const u16 = &[_:0]u16{ 'C', 'r', 'a', 'f', 't', 'D', 'e', 'e', 'p', 'L', 'i', 'n', 'k', 'I', 'd' };
const DEEP_LINK_COPY_TAG: usize = 0x43524C4B; // "CRLK"

fn applicationKey() !usize {
    const exe = try std.process.executablePathAlloc(io_context.get(), std.heap.c_allocator);
    defer std.heap.c_allocator.free(exe);
    const hash = desktop_deep_link.applicationHash(exe);
    const key: usize = if (@sizeOf(usize) == 8) @intCast(hash) else @truncate(hash);
    return if (key == 0) 1 else key;
}

/// A second protocol activation forwards to a window from the same installed
/// executable and page, then exits without creating another WebView.
pub fn forwardDeepLinkIfRunning(url: []const u8) !bool {
    if (url.len == 0 or url.len > 8192 or std.mem.indexOfScalar(u8, url, 0) != null) return error.InvalidDeepLink;
    const key = try applicationKey();
    var previous: ?HWND = null;
    while (FindWindowExW(null, previous, CLASS_NAME.ptr, null)) |hwnd| {
        previous = hwnd;
        const property = GetPropW(hwnd, DEEP_LINK_PROP.ptr) orelse continue;
        if (@intFromPtr(property) != key) continue;
        var packet = COPYDATASTRUCT{ .dwData = DEEP_LINK_COPY_TAG, .cbData = @intCast(url.len), .lpData = @ptrCast(url.ptr) };
        var received: usize = 0;
        const sent = SendMessageTimeoutW(hwnd, WM_COPYDATA, 0, @bitCast(@intFromPtr(&packet)), SMTO_ABORTIFHUNG, 5000, &received);
        startupTrace("deep_link_forward sent={d} received={d}", .{ sent, received });
        if (sent != 0 and received == 1) return true;
    }
    return false;
}

const LAUNCH_COPY_TAG: usize = 0x43525349; // "CRSI"
const ERROR_ALREADY_EXISTS: DWORD = 183;
extern "kernel32" fn CreateMutexW(attributes: ?*anyopaque, initial_owner: BOOL, name: LPCWSTR) callconv(.c) ?*anyopaque;
extern "kernel32" fn GetLastError() callconv(.c) DWORD;
extern "user32" fn GetWindowThreadProcessId(hwnd: HWND, process_id: ?*DWORD) callconv(.c) DWORD;
extern "user32" fn AllowSetForegroundWindow(process_id: DWORD) callconv(.c) BOOL;
extern "user32" fn SetForegroundWindow(hwnd: HWND) callconv(.c) BOOL;

/// Held for the life of the first `--single-instance` process. A second one
/// finds the name taken before the first has a window to forward to.
var instance_mutex: ?*anyopaque = null;

fn sendLaunch(hwnd: HWND, payload: []const u8) bool {
    var owner: DWORD = 0;
    _ = GetWindowThreadProcessId(hwnd, &owner);
    // Windows lets only the process the user just started bring a window
    // forward. Pass that right to the instance that owns the window.
    if (owner != 0) _ = AllowSetForegroundWindow(owner);
    var packet = COPYDATASTRUCT{ .dwData = LAUNCH_COPY_TAG, .cbData = @intCast(payload.len), .lpData = @ptrCast(payload.ptr) };
    var received: usize = 0;
    const sent = SendMessageTimeoutW(hwnd, WM_COPYDATA, 0, @bitCast(@intFromPtr(&packet)), SMTO_ABORTIFHUNG, 5000, &received);
    return sent != 0 and received == 1;
}

/// Hand this `--single-instance` launch to the instance already running, if
/// there is one: its window comes forward and its page receives this launch's
/// arguments and deep link as `craft.app.onSecondInstance`.
pub fn forwardLaunchIfRunning(args: []const []const u8, url: ?[]const u8) !bool {
    const allocator = std.heap.c_allocator;
    const key = try applicationKey();
    var name_buffer: [64]u8 = undefined;
    const name = try std.fmt.bufPrint(&name_buffer, "Local\\CraftInstance-{x}", .{key});
    const name_wide = try utf8ToUtf16Z(80, name);
    const mutex = CreateMutexW(null, 0, @ptrCast(&name_wide));
    const already_running = mutex != null and GetLastError() == ERROR_ALREADY_EXISTS;
    if (!already_running) {
        instance_mutex = mutex;
        return false;
    }
    const payload = try desktop_instance.encode(allocator, args, url);
    defer allocator.free(payload);
    // The first instance may still be creating its window.
    var attempt: usize = 0;
    while (attempt < 100) : (attempt += 1) {
        var previous: ?HWND = null;
        while (FindWindowExW(null, previous, CLASS_NAME.ptr, null)) |hwnd| {
            previous = hwnd;
            const property = GetPropW(hwnd, DEEP_LINK_PROP.ptr) orelse continue;
            if (@intFromPtr(property) != key) continue;
            if (sendLaunch(hwnd, payload)) return true;
        }
        Sleep(100);
    }
    return error.InstanceUnreachable;
}

fn receiveForwardedLaunch(hwnd: HWND, packet: *const COPYDATASTRUCT) LRESULT {
    const allocator = std.heap.c_allocator;
    if (packet.cbData == 0 or packet.cbData > desktop_instance.max_payload_bytes) return 0;
    const data = packet.lpData orelse return 0;
    const bytes = @as([*]const u8, @ptrCast(data))[0..packet.cbData];
    const parsed = desktop_instance.decode(allocator, bytes) catch return 0;
    defer parsed.deinit();
    const entry = desktop_windows.byWindow(@intFromPtr(hwnd)) orelse return 0;
    if (IsIconic(hwnd) != 0) _ = ShowWindow(hwnd, 9); // SW_RESTORE
    _ = ShowWindow(hwnd, SW_SHOW);
    _ = SetForegroundWindow(hwnd);
    if (parsed.value.url) |url| {
        if (desktop_deep_link.deliveryScript(allocator, url)) |script| {
            defer allocator.free(script);
            evalInWebview(entry.webview, script);
        } else |_| {}
    }
    const script = desktop_instance.secondInstanceScript(allocator, parsed.value) catch return 0;
    defer allocator.free(script);
    evalInWebview(entry.webview, script);
    return 1;
}

// Native callbacks arrive with an HWND, not the stack value returned by
// Window.create. Keep stable handles for every live window here.
var desktop_windows: desktop_window_registry.Registry = .{};

const PendingWindowOpen = struct {
    next: ?*PendingWindowOpen = null,
    owner_id: u32,
    request_id: ?u64,
    action: []const u8,
    data: ?[]u8,
};

var pending_open_head: ?*PendingWindowOpen = null;
var pending_open_tail: ?*PendingWindowOpen = null;
var pending_open_count: usize = 0;
var processing_open = false;

fn freePendingOpen(task: *PendingWindowOpen) void {
    if (task.data) |data| std.heap.c_allocator.free(data);
    std.heap.c_allocator.destroy(task);
}

fn queueWindowOpen(owner: desktop_window_registry.Entry, action: []const u8, data: ?[]const u8, request_id: ?u64) !void {
    if (pending_open_count >= desktop_window_registry.capacity) return error.TooManyWindows;
    const copied_data: ?[]u8 = if (data) |value| try std.heap.c_allocator.dupe(u8, value) else null;
    errdefer if (copied_data) |value| std.heap.c_allocator.free(value);
    const task = try std.heap.c_allocator.create(PendingWindowOpen);
    errdefer std.heap.c_allocator.destroy(task);
    task.* = .{
        .owner_id = owner.id,
        .request_id = request_id,
        .action = if (std.mem.eql(u8, action, "open")) "open" else "create",
        .data = copied_data,
    };
    const owner_hwnd: HWND = @ptrFromInt(owner.window);
    if (PostMessageW(owner_hwnd, WM_CRAFT_OPEN_WINDOW, 0, 0) == 0)
        return error.NativeCallFailed;
    if (pending_open_tail) |tail| tail.next = task else pending_open_head = task;
    pending_open_tail = task;
    pending_open_count += 1;
}

fn discardPendingOpens(owner_id: u32) void {
    var previous: ?*PendingWindowOpen = null;
    var current = pending_open_head;
    while (current) |task| {
        const next = task.next;
        if (task.owner_id == owner_id) {
            if (previous) |prior| prior.next = next else pending_open_head = next;
            if (pending_open_tail != null and pending_open_tail.? == task) pending_open_tail = previous;
            pending_open_count -= 1;
            freePendingOpen(task);
        } else {
            previous = task;
        }
        current = next;
    }
}

fn processPendingOpens() void {
    if (processing_open) return;
    processing_open = true;
    defer processing_open = false;

    while (pending_open_head) |task| {
        pending_open_head = task.next;
        if (pending_open_head == null) pending_open_tail = null;
        pending_open_count -= 1;
        if (desktop_windows.byId(task.owner_id)) |owner| {
            window_context.push(owner.window, owner.webview);
            request_context.push(task.request_id);
            const data: ?[]const u8 = if (task.data) |value| value else null;
            openNamedWindow(task.action, data) catch |err| {
                if (desktop_windows.byId(task.owner_id) != null)
                    bridge_error.sendErrorToJS(std.heap.c_allocator, task.action, bridge_error.fromHandlerError(err));
            };
            request_context.pop();
            window_context.pop();
        }
        freePendingOpen(task);
    }
}

fn deliverToWebview(webview_handle: usize, name: []const u8, detail_json: []const u8, window_name: ?[]const u8) void {
    const script = desktop_window_events.format(std.heap.c_allocator, name, detail_json, window_name) catch return;
    defer std.heap.c_allocator.free(script);
    var wide = desktop_script_encoding.encode(std.heap.c_allocator, script) catch return;
    defer wide.deinit(std.heap.c_allocator);
    const webview: *ICoreWebView2 = @ptrFromInt(webview_handle);
    const handler = std.heap.c_allocator.create(ExecuteScriptCompletedHandler) catch return;
    handler.* = .{ .lpVtbl = &ExecuteScriptCompletedHandler.vtbl_instance, .ref_count = 1 };
    _ = webview.lpVtbl.ExecuteScript(webview, wide.ptr(), handler);
    _ = ExecuteScriptCompletedHandler.esRelease(handler);
}

fn deliverWindowEvent(entry: desktop_window_registry.Entry, name: []const u8, detail_json: []const u8) void {
    deliverToWebview(entry.webview, name, detail_json, null);
    const owner = window_registry.ownerWebViewOf(entry.window) orelse return;
    if (owner == entry.webview or desktop_windows.byWebview(owner) == null) return;
    const window_name = window_registry.nameOf(entry.window) orelse return;
    deliverToWebview(owner, name, detail_json, window_name);
}

fn observeWindowGeometry(entry: desktop_window_registry.Entry) void {
    var rect: RECT = undefined;
    if (GetWindowRect(@ptrFromInt(entry.window), &rect) == 0) return;
    const width = @as(i64, rect.right) - @as(i64, rect.left);
    const height = @as(i64, rect.bottom) - @as(i64, rect.top);
    if (width < 0 or height < 0 or width > std.math.maxInt(u32) or height > std.math.maxInt(u32)) return;
    const change = desktop_windows.observeGeometry(entry.window, .{
        .x = @intCast(rect.left),
        .y = @intCast(rect.top),
        .width = @intCast(width),
        .height = @intCast(height),
    }) orelse return;
    var detail_buf: [96]u8 = undefined;
    if (change.moved) {
        const detail = std.fmt.bufPrint(&detail_buf, "{{\"x\":{d},\"y\":{d}}}", .{ rect.left, rect.top }) catch return;
        deliverWindowEvent(entry, "move", detail);
    }
    if (change.resized) {
        const detail = std.fmt.bufPrint(&detail_buf, "{{\"width\":{d},\"height\":{d}}}", .{ width, height }) catch return;
        deliverWindowEvent(entry, "resize", detail);
    }
}

fn namedWindowResult(allocator: std.mem.Allocator, name: []const u8) ![]u8 {
    var json: std.ArrayListUnmanaged(u8) = .empty;
    errdefer json.deinit(allocator);
    try json.appendSlice(allocator, "{\"name\":\"");
    try bridge_error.appendJsonEscaped(allocator, &json, name);
    try json.appendSlice(allocator, "\"}");
    return json.toOwnedSlice(allocator);
}

fn removeNamedDataStore(data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const json = data orelse return error.MissingData;
    if (window_context.currentWebView() == null) return error.WebViewHandleNotSet;
    const name = (try json_utils.getStringDecoded(allocator, json, "dataStore")) orelse return error.InvalidParameter;
    defer allocator.free(name);
    if (!window_registry.validDataStoreName(name)) return error.InvalidParameter;

    const identifier = window_registry.dataStoreIdentifier(name);
    if (window_registry.usesDataStore(identifier)) return error.Busy;

    const store_path = resolveWebView2UserDataFolderUtf8(allocator, name) orelse return error.NativeCallFailed;
    defer allocator.free(store_path);
    io_context.cwd().deleteTree(io_context.get(), store_path) catch |err| return switch (err) {
        error.AccessDenied => error.Busy,
        else => error.NativeCallFailed,
    };
    bridge_error.sendResultToJS(allocator, "removeDataStore", "null");
}

fn openNamedWindow(action: []const u8, data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const json = data orelse return error.MissingData;
    const explicit_name = try json_utils.getStringDecoded(allocator, json, "name");
    defer if (explicit_name) |name| allocator.free(name);
    const fallback_id = if (explicit_name == null)
        try json_utils.getStringDecoded(allocator, json, "id")
    else
        null;
    defer if (fallback_id) |name| allocator.free(name);
    const name = explicit_name orelse fallback_id orelse return error.InvalidParameter;
    if (name.len == 0 or name.len > window_registry.max_name or
        std.mem.eql(u8, name, "main") or std.mem.indexOfScalar(u8, name, 0) != null)
        return error.InvalidParameter;

    const relationship = try @import("window_parent_options.zig").parse(
        allocator,
        json,
        window_context.current() orelse 0,
        window_context.currentWebView() orelse 0,
    );

    const url = try json_utils.getStringDecoded(allocator, json, "url");
    defer if (url) |text| allocator.free(text);
    const html = try json_utils.getStringDecoded(allocator, json, "html");
    defer if (html) |text| allocator.free(text);
    if (url == null and html == null) return error.InvalidParameter;
    const title = try json_utils.getStringDecoded(allocator, json, "title");
    defer if (title) |text| allocator.free(text);
    const data_store = try json_utils.getStringDecoded(allocator, json, "dataStore");
    defer if (data_store) |text| allocator.free(text);
    if (data_store) |store_name| {
        if (!window_registry.validDataStoreName(store_name)) return error.InvalidParameter;
    }
    const requested_store: ?window_registry.DataStore = if (data_store) |store_name| .{
        .identifier = window_registry.dataStoreIdentifier(store_name),
        .untrusted = false,
    } else null;
    const headless = json_utils.getBool(json, "headless") orelse false;
    for ([_]?[]const u8{ url, html, title }) |value| {
        if (value) |text| if (std.mem.indexOfScalar(u8, text, 0) != null)
            return error.InvalidParameter;
    }

    const result = try namedWindowResult(allocator, name);
    defer allocator.free(result);
    const owner = window_context.currentWebView() orelse return error.WebViewHandleNotSet;
    if (url) |text| {
        const sender_entry = desktop_windows.byWebview(owner) orelse return error.WindowHandleNotSet;
        try validateJsNavigationUrl(sender_entry.id, text);
    }
    if (window_registry.byName(name)) |existing| {
        if (desktop_windows.byWindow(existing) == null) return error.WindowHandleNotSet;
        if (!std.meta.eql(window_registry.dataStore(existing), requested_store))
            return error.InvalidParameter;
        if (!window_registry.bindRelationship(existing, relationship)) return error.InvalidParameter;
        if (!window_registry.rememberNamedOwned(existing, name, owner)) return error.InvalidParameter;
        if (!headless) {
            _ = ShowWindow(@ptrFromInt(existing), SW_SHOW);
            _ = UpdateWindow(@ptrFromInt(existing));
        }
        if (relationship.parent) |parent| updateModalParent(parent);
        bridge_error.sendResultToJS(allocator, action, result);
        return;
    }

    const width = json_utils.getInt(u32, json, "width") orelse 800;
    const height = json_utils.getInt(u32, json, "height") orelse 600;
    const limits = try desktop_window_controls.parseCreateLimits(json);
    if (width == 0 or height == 0 or width > @as(u32, std.math.maxInt(c_int)) or height > @as(u32, std.math.maxInt(c_int)))
        return error.InvalidParameter;
    if (relationship.modal and !headless) blockModalParent(relationship.parent.?);
    errdefer if (relationship.parent) |parent| updateModalParent(parent);
    var created = try Window.create(.{
        .title = title orelse name,
        .width = width,
        .height = height,
        .x = json_utils.getInt(i32, json, "x"),
        .y = json_utils.getInt(i32, json, "y"),
        .resizable = json_utils.getBool(json, "resizable") orelse true,
        .frameless = json_utils.getBool(json, "frameless") orelse false,
        .always_on_top = json_utils.getBool(json, "alwaysOnTop") orelse false,
        .fullscreen = json_utils.getBool(json, "fullscreen") orelse false,
        .dev_tools = json_utils.getBool(json, "devTools") orelse false,
        .native_owner = if (relationship.parent) |parent| @ptrFromInt(parent) else null,
        .data_store = data_store,
        .headless = headless,
    });
    errdefer created.close();
    if (limits.minimum != null or limits.maximum != null)
        try setWindowLimits(desktop_windows.byWindow(@intFromPtr(created.hwnd)) orelse return error.WindowHandleNotSet, limits);
    if (url) |text| try created.loadURL(text) else if (html) |text| try created.loadHTML(text);
    if (desktop_windows.byWebview(owner) == null) return error.WindowHandleNotSet;
    if (!window_registry.rememberNamedOwned(@intFromPtr(created.hwnd), name, owner))
        return error.TooManyWindows;
    if (requested_store) |store| {
        if (!window_registry.recordDataStore(@intFromPtr(created.hwnd), store))
            return error.WindowHandleNotSet;
    }
    if (!window_registry.bindRelationship(@intFromPtr(created.hwnd), relationship))
        return error.InvalidParameter;
    if (!headless) created.show();
    if (relationship.parent) |parent| updateModalParent(parent);
    bridge_error.sendResultToJS(allocator, action, result);
}

fn blockModalParent(parent: window_registry.Handle) void {
    const entry = desktop_windows.byWindow(parent) orelse return;
    if (entry.modal_parent_was_enabled != null) return;
    const hwnd: HWND = @ptrFromInt(parent);
    if (desktop_windows.rememberModalParentState(parent, IsWindowEnabled(hwnd) != 0))
        _ = EnableWindow(hwnd, 0);
}

/// Owned windows follow/die with their owner. Only the chosen owner is
/// disabled for a modal child; siblings remain interactive.
fn updateModalParent(parent: window_registry.Handle) void {
    if (desktop_windows.byWindow(parent) == null) return;
    var children: [window_registry.capacity]window_registry.Handle = undefined;
    for (window_registry.childrenOf(parent, &children)) |handle| {
        const relationship = window_registry.relationshipOf(handle) orelse continue;
        if (relationship.modal and desktop_windows.byWindow(handle) != null and
            IsWindowVisible(@ptrFromInt(handle)) != 0)
        {
            blockModalParent(parent);
            return;
        }
    }
    if (desktop_windows.takeModalParentState(parent)) |was_enabled| {
        if (was_enabled) _ = EnableWindow(@ptrFromInt(parent), 1);
    }
}

fn targetWindow(data: ?[]const u8) !desktop_window_registry.Entry {
    if (data) |json| {
        const name = try json_utils.getStringDecoded(std.heap.c_allocator, json, "windowId");
        defer if (name) |text| std.heap.c_allocator.free(text);
        if (name) |text| {
            if (!std.mem.eql(u8, text, "main")) {
                const handle = window_registry.byName(text) orelse return error.NotFound;
                return desktop_windows.byWindow(handle) orelse error.NotFound;
            }
        }
    }
    return desktop_windows.byWindow(window_context.current() orelse return error.WindowHandleNotSet) orelse error.WindowHandleNotSet;
}

fn windowGeometry(hwnd: HWND) !desktop_window_registry.Geometry {
    var rect: RECT = undefined;
    if (GetWindowRect(hwnd, &rect) == 0) return error.NativeCallFailed;
    const width = @as(i64, rect.right) - @as(i64, rect.left);
    const height = @as(i64, rect.bottom) - @as(i64, rect.top);
    if (width < 0 or height < 0 or width > std.math.maxInt(u32) or height > std.math.maxInt(u32))
        return error.NativeCallFailed;
    return .{ .x = @intCast(rect.left), .y = @intCast(rect.top), .width = @intCast(width), .height = @intCast(height) };
}

fn windowStyle(hwnd: HWND) DWORD {
    return @truncate(@as(usize, @bitCast(GetWindowLongPtrW(hwnd, GWL_STYLE))));
}

fn windowExStyle(hwnd: HWND) DWORD {
    return @truncate(@as(usize, @bitCast(GetWindowLongPtrW(hwnd, GWL_EXSTYLE))));
}

fn setWindowAlwaysOnTop(hwnd: HWND, enabled: bool) !void {
    const insert_after_value: usize = if (enabled) std.math.maxInt(usize) else std.math.maxInt(usize) - 1;
    const insert_after: HWND = @ptrFromInt(insert_after_value);
    if (SetWindowPos(hwnd, insert_after, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE) == 0)
        return error.NativeCallFailed;
}

fn setWindowStyle(hwnd: HWND, style: DWORD) void {
    _ = SetWindowLongPtrW(hwnd, GWL_STYLE, @bitCast(@as(usize, style)));
}

fn monitorInfo(hwnd: HWND) !MONITORINFO {
    const monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST) orelse return error.NativeCallFailed;
    var info: MONITORINFO = .{ .cbSize = @sizeOf(MONITORINFO), .rcMonitor = undefined, .rcWork = undefined, .dwFlags = 0 };
    if (GetMonitorInfoW(monitor, &info) == 0) return error.NativeCallFailed;
    return info;
}

fn centerWindow(hwnd: HWND) !void {
    const info = try monitorInfo(hwnd);
    const bounds = try windowGeometry(hwnd);
    const work_width = @as(i64, info.rcWork.right) - @as(i64, info.rcWork.left);
    const work_height = @as(i64, info.rcWork.bottom) - @as(i64, info.rcWork.top);
    if (work_width <= 0 or work_height <= 0) return error.NativeCallFailed;
    const position = try desktop_window_controls.centerIn(
        .{ .x = @intCast(info.rcWork.left), .y = @intCast(info.rcWork.top), .width = @intCast(work_width), .height = @intCast(work_height) },
        .{ .width = bounds.width, .height = bounds.height },
    );
    if (SetWindowPos(hwnd, null, position.x, position.y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE) == 0)
        return error.NativeCallFailed;
}

fn setWindowLimits(entry: desktop_window_registry.Entry, limits: desktop_window_controls.Limits) !void {
    if (!desktop_windows.setLimits(entry.window, limits)) return error.WindowHandleNotSet;
    const hwnd: HWND = @ptrFromInt(entry.window);
    const current = try windowGeometry(hwnd);
    const clamped = limits.clamp(.{ .width = current.width, .height = current.height });
    if (clamped.width != current.width or clamped.height != current.height) {
        if (SetWindowPos(hwnd, null, 0, 0, @intCast(clamped.width), @intCast(clamped.height), SWP_NOMOVE | SWP_NOZORDER) == 0)
            return error.NativeCallFailed;
    }
}

fn setWindowResizable(entry: desktop_window_registry.Entry, resizable: bool) !void {
    const hwnd: HWND = @ptrFromInt(entry.window);
    const current = entry.windowed_style orelse @as(isize, @bitCast(@as(usize, windowStyle(hwnd))));
    const previous: DWORD = @truncate(@as(usize, @bitCast(current)));
    var style: DWORD = @truncate(@as(usize, @bitCast(current)));
    if (resizable) style |= WS_THICKFRAME | WS_MAXIMIZEBOX else style &= ~(WS_THICKFRAME | WS_MAXIMIZEBOX);
    if (entry.fullscreen) {
        if (!desktop_windows.setWindowedState(entry.window, entry.windowed_geometry, @bitCast(@as(usize, style)))) return error.WindowHandleNotSet;
        return;
    }
    setWindowStyle(hwnd, style);
    if (SetWindowPos(hwnd, null, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE) == 0) {
        setWindowStyle(hwnd, previous);
        _ = SetWindowPos(hwnd, null, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE);
        return error.NativeCallFailed;
    }
}

fn setWindowFullscreen(entry: desktop_window_registry.Entry, fullscreen: bool) !void {
    if (entry.fullscreen == fullscreen) return;
    const hwnd: HWND = @ptrFromInt(entry.window);
    if (fullscreen) {
        const bounds = try windowGeometry(hwnd);
        const info = try monitorInfo(hwnd);
        const style = windowStyle(hwnd);
        if (!desktop_windows.setWindowedState(entry.window, bounds, @bitCast(@as(usize, style)))) return error.WindowHandleNotSet;
        setWindowStyle(hwnd, (style & ~WS_OVERLAPPEDWINDOW) | WS_POPUP);
        const width = @as(i64, info.rcMonitor.right) - @as(i64, info.rcMonitor.left);
        const height = @as(i64, info.rcMonitor.bottom) - @as(i64, info.rcMonitor.top);
        // HWND_TOP (null) raises a child requested by another page. Keeping
        // its old Z-order can leave a borderless "fullscreen" behind that page.
        if (width <= 0 or height <= 0 or width > std.math.maxInt(c_int) or height > std.math.maxInt(c_int) or
            SetWindowPos(hwnd, null, @intCast(info.rcMonitor.left), @intCast(info.rcMonitor.top), @intCast(width), @intCast(height), SWP_FRAMECHANGED | SWP_NOACTIVATE) == 0)
        {
            setWindowStyle(hwnd, style);
            _ = SetWindowPos(hwnd, null, bounds.x, bounds.y, @intCast(bounds.width), @intCast(bounds.height), SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE);
            _ = desktop_windows.setWindowedState(entry.window, null, null);
            return error.NativeCallFailed;
        }
    } else {
        const style = entry.windowed_style orelse return error.NativeCallFailed;
        const bounds = entry.windowed_geometry orelse return error.NativeCallFailed;
        const fullscreen_style = windowStyle(hwnd);
        setWindowStyle(hwnd, @truncate(@as(usize, @bitCast(style))));
        const size = entry.limits.clamp(.{ .width = bounds.width, .height = bounds.height });
        if (SetWindowPos(hwnd, null, bounds.x, bounds.y, @intCast(size.width), @intCast(size.height), SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE) == 0) {
            setWindowStyle(hwnd, fullscreen_style);
            _ = SetWindowPos(hwnd, null, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED | SWP_NOACTIVATE);
            return error.NativeCallFailed;
        }
        _ = desktop_windows.setWindowedState(entry.window, null, null);
    }
    if (desktop_windows.observeState(entry.window, entry.minimized, fullscreen)) |change| {
        if (change.fullscreen) |now_fullscreen|
            deliverWindowEvent(entry, if (now_fullscreen) "enter-fullscreen" else "leave-fullscreen", "");
    }
}

fn applyTrackingLimits(info: *MINMAXINFO, limits: desktop_window_controls.Limits) void {
    if (limits.minimum) |min| {
        info.ptMinTrackSize.x = @max(info.ptMinTrackSize.x, @as(c_long, @intCast(min.width)));
        info.ptMinTrackSize.y = @max(info.ptMinTrackSize.y, @as(c_long, @intCast(min.height)));
    }
    if (limits.maximum) |max| {
        info.ptMaxTrackSize.x = @max(info.ptMinTrackSize.x, @min(info.ptMaxTrackSize.x, @as(c_long, @intCast(max.width))));
        info.ptMaxTrackSize.y = @max(info.ptMinTrackSize.y, @min(info.ptMaxTrackSize.y, @as(c_long, @intCast(max.height))));
    }
}

test "Windows tracking limits retain native defaults on an omitted axis" {
    var info: MINMAXINFO = .{
        .ptReserved = .{ .x = 0, .y = 0 },
        .ptMaxSize = .{ .x = 0, .y = 0 },
        .ptMaxPosition = .{ .x = 0, .y = 0 },
        .ptMinTrackSize = .{ .x = 120, .y = 80 },
        .ptMaxTrackSize = .{ .x = 2000, .y = 1300 },
    };
    applyTrackingLimits(&info, try desktop_window_controls.parseCreateLimits("{\"minWidth\":320,\"maxWidth\":1024}"));
    try std.testing.expectEqual(@as(c_long, 320), info.ptMinTrackSize.x);
    try std.testing.expectEqual(@as(c_long, 80), info.ptMinTrackSize.y);
    try std.testing.expectEqual(@as(c_long, 1024), info.ptMaxTrackSize.x);
    try std.testing.expectEqual(@as(c_long, 1300), info.ptMaxTrackSize.y);
}

fn windowTitle(allocator: std.mem.Allocator, hwnd: HWND) ![:0]u8 {
    const length = GetWindowTextLengthW(hwnd);
    if (length < 0) return error.NativeCallFailed;
    if (@as(usize, @intCast(length)) >= desktop_bridge_envelope.max_message_bytes)
        return error.MessageTooLarge;
    const wide = try allocator.alloc(u16, @as(usize, @intCast(length)) + 1);
    defer allocator.free(wide);
    const copied = GetWindowTextW(hwnd, @ptrCast(wide.ptr), @intCast(wide.len));
    if (copied < 0) return error.NativeCallFailed;
    const utf8 = try desktop_bridge_text.fromUtf16(allocator, wide[0..@intCast(copied)]);
    return utf8;
}

fn sendWindowRead(action: []const u8, data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const entry = try targetWindow(data);
    const hwnd: HWND = @ptrFromInt(entry.window);
    const json = if (std.mem.eql(u8, action, "getTitle")) blk: {
        const title = try windowTitle(allocator, hwnd);
        defer allocator.free(title);
        break :blk try desktop_window_reads.string(allocator, title);
    } else if (std.mem.eql(u8, action, "getFocused")) blk: {
        const focused = if (GetForegroundWindow()) |window| @intFromPtr(window) else 0;
        const name = desktop_window_reads.focusedName(&desktop_windows, entry.window, focused, window_registry.nameOf(focused));
        break :blk try desktop_window_reads.string(allocator, name);
    } else if (std.mem.eql(u8, action, "getState")) blk: {
        const focused = if (GetForegroundWindow()) |window| window == hwnd else false;
        break :blk try desktop_window_reads.state(allocator, .{
            .is_visible = IsWindowVisible(hwnd) != 0,
            .is_minimized = IsIconic(hwnd) != 0,
            .is_maximized = IsZoomed(hwnd) != 0,
            .is_fullscreen = entry.fullscreen,
            .is_focused = focused,
            .is_always_on_top = (windowExStyle(hwnd) & WS_EX_TOPMOST) != 0,
            .bounds = try windowGeometry(hwnd),
        });
    } else try desktop_window_reads.geometry(allocator, action, try windowGeometry(hwnd));
    defer allocator.free(json);
    bridge_error.sendResultToJS(allocator, action, json);
}

fn evaluateWindowScript(entry: desktop_window_registry.Entry, data: ?[]const u8) !void {
    const allocator = std.heap.c_allocator;
    const json = data orelse return error.MissingData;
    const code = (try json_utils.getStringDecoded(allocator, json, "code")) orelse return error.InvalidParameter;
    defer allocator.free(code);
    if (std.mem.indexOfScalar(u8, code, 0) != null) return error.InvalidParameter;
    const sender_webview = window_context.currentWebView() orelse return error.WindowHandleNotSet;
    const sender = desktop_windows.byWebview(sender_webview) orelse return error.WindowHandleNotSet;

    const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
    var interface: ?*anyopaque = null;
    if (!succeeded(webview.lpVtbl.QueryInterface(webview, &iid_core_webview2_21, &interface)) or interface == null)
        return error.PlatformNotSupported;
    const result_webview: *ICoreWebView2_21 = @ptrCast(@alignCast(interface.?));
    defer _ = result_webview.lpVtbl.Release(result_webview);

    var wide = try desktop_script_encoding.encode(allocator, code);
    defer wide.deinit(allocator);
    const ticket = try pending_evaluations.begin(sender.id, entry.id, request_context.current());
    errdefer _ = pending_evaluations.take(ticket);
    const handler = try allocator.create(ScriptResultHandler);
    handler.* = .{ .lpVtbl = &ScriptResultHandler.vtbl_instance, .ref_count = 1, .ticket = ticket };
    const hr = result_webview.lpVtbl.ExecuteScriptWithResult(result_webview, wide.ptr(), handler);
    _ = ScriptResultHandler.release(handler);
    if (!succeeded(hr)) return error.NativeCallFailed;
}

fn handleWindowAction(action: []const u8, data: ?[]const u8) !void {
    if (std.mem.eql(u8, action, "open") or std.mem.eql(u8, action, "create"))
        return openNamedWindow(action, data);
    if (std.mem.eql(u8, action, "removeDataStore"))
        return removeNamedDataStore(data);
    if (std.mem.eql(u8, action, "setDragRegions")) {
        const json = data orelse return error.MissingData;
        const webview = window_context.currentWebView() orelse return error.WindowHandleNotSet;
        drag_regions.setFromJson(std.heap.c_allocator, webview, json) catch |err| return switch (err) {
            error.InvalidJSON => error.InvalidJSON,
            error.InvalidParameter => error.InvalidParameter,
            else => error.NativeCallFailed,
        };
        return;
    }
    if (std.mem.eql(u8, action, "getTitle") or std.mem.eql(u8, action, "getSize") or
        std.mem.eql(u8, action, "getPosition") or std.mem.eql(u8, action, "getBounds") or
        std.mem.eql(u8, action, "getFocused") or std.mem.eql(u8, action, "getState"))
        return sendWindowRead(action, data);

    const entry = try targetWindow(data);
    if (std.mem.eql(u8, action, "executeJavaScript")) return evaluateWindowScript(entry, data);
    const hwnd: HWND = @ptrFromInt(entry.window);
    const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
    if (std.mem.eql(u8, action, "show") or std.mem.eql(u8, action, "focus")) {
        _ = ShowWindow(hwnd, SW_SHOW);
        _ = UpdateWindow(hwnd);
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "hide")) {
        _ = ShowWindow(hwnd, SW_HIDE);
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "toggle")) {
        if (IsWindowVisible(hwnd) != 0) {
            _ = ShowWindow(hwnd, SW_HIDE);
        } else {
            _ = ShowWindow(hwnd, SW_SHOW);
            _ = UpdateWindow(hwnd);
        }
        if (window_registry.relationshipOf(entry.window)) |relationship|
            if (relationship.parent) |parent| updateModalParent(parent);
    } else if (std.mem.eql(u8, action, "close")) {
        if (lifecycle_policy.shouldHideInsteadOfDestroy(
            quit_on_last_window_closed,
            window_registry.nameOf(entry.window) != null,
            app_quitting,
        )) {
            _ = ShowWindow(hwnd, SW_HIDE);
            deliverWindowEvent(entry, "close", "");
        } else if (DestroyWindow(hwnd) == 0) {
            return error.NativeCallFailed;
        }
    } else if (std.mem.eql(u8, action, "destroy")) {
        if (DestroyWindow(hwnd) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "minimize")) {
        _ = ShowWindow(hwnd, SW_MINIMIZE);
    } else if (std.mem.eql(u8, action, "maximize")) {
        _ = ShowWindow(hwnd, SW_MAXIMIZE);
    } else if (std.mem.eql(u8, action, "restore") or std.mem.eql(u8, action, "unmaximize")) {
        _ = ShowWindow(hwnd, 9); // SW_RESTORE
    } else if (std.mem.eql(u8, action, "reload")) {
        if (!succeeded(webview.lpVtbl.Reload(webview))) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "setTitle")) {
        const json = data orelse return error.MissingData;
        const title = (try json_utils.getStringDecoded(std.heap.c_allocator, json, "title")) orelse return error.InvalidParameter;
        defer std.heap.c_allocator.free(title);
        if (std.mem.indexOfScalar(u8, title, 0) != null) return error.InvalidParameter;
        const title_wide = utf8ToUtf16Z(256, title) catch return error.InvalidParameter;
        if (SetWindowTextW(hwnd, @ptrCast(&title_wide)) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "setSize")) {
        const size = entry.limits.clamp(try desktop_window_controls.parseSize(data));
        if (SetWindowPos(hwnd, null, 0, 0, @intCast(size.width), @intCast(size.height), SWP_NOMOVE | SWP_NOZORDER) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "setPosition")) {
        const json = data orelse return error.MissingData;
        const x = json_utils.getInt(i32, json, "x") orelse return error.InvalidParameter;
        const y = json_utils.getInt(i32, json, "y") orelse return error.InvalidParameter;
        if (SetWindowPos(hwnd, null, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "moveBy")) {
        const current = try windowGeometry(hwnd);
        const next = try desktop_window_controls.moveBy(data, .{ .x = current.x, .y = current.y });
        if (SetWindowPos(hwnd, null, next.x, next.y, 0, 0, SWP_NOSIZE | SWP_NOZORDER) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "setBounds")) {
        const update = try desktop_window_controls.parseBounds(data);
        const current = try windowGeometry(hwnd);
        const size = entry.limits.clamp(.{ .width = update.width orelse current.width, .height = update.height orelse current.height });
        const flags: UINT = SWP_NOZORDER | SWP_NOACTIVATE |
            (if (update.x == null and update.y == null) SWP_NOMOVE else @as(UINT, 0)) |
            (if (update.width == null and update.height == null) SWP_NOSIZE else @as(UINT, 0));
        if (SetWindowPos(hwnd, null, update.x orelse current.x, update.y orelse current.y, @intCast(size.width), @intCast(size.height), flags) == 0)
            return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "center")) {
        try centerWindow(hwnd);
    } else if (std.mem.eql(u8, action, "startDrag")) {
        const point = try drag_regions.parseStartDragPoint(std.heap.c_allocator, data);
        if (!drag_regions.allowsStartDrag(entry.webview, point)) return;
        // Post outside WebView2's COM message callback so Win32's modal move
        // loop never runs re-entrantly inside WebMessageReceived (#587).
        if (PostMessageW(hwnd, WM_CRAFT_START_DRAG, 0, 0) == 0) return error.NativeCallFailed;
    } else if (std.mem.eql(u8, action, "setResizable")) {
        try setWindowResizable(entry, try desktop_window_controls.parseBool(data, "resizable"));
    } else if (std.mem.eql(u8, action, "isResizable")) {
        const style: DWORD = if (entry.windowed_style) |saved| @truncate(@as(usize, @bitCast(saved))) else windowStyle(hwnd);
        bridge_error.sendResultToJS(std.heap.c_allocator, action, if ((style & WS_THICKFRAME) != 0) "true" else "false");
    } else if (std.mem.eql(u8, action, "setAlwaysOnTop")) {
        try setWindowAlwaysOnTop(hwnd, try desktop_window_controls.parseBool(data, "alwaysOnTop"));
    } else if (std.mem.eql(u8, action, "flashFrame")) {
        const flash = if (data) |json| json_utils.getBool(json, "flash") orelse true else true;
        const request = FLASHWINFO{
            .cbSize = @sizeOf(FLASHWINFO),
            .hwnd = hwnd,
            .dwFlags = if (flash) FLASHW_ALL else 0,
            .uCount = if (flash) 3 else 0,
            .dwTimeout = 0,
        };
        // The return value is the window's previous active state, not success.
        _ = FlashWindowEx(&request);
    } else if (std.mem.eql(u8, action, "isAlwaysOnTop")) {
        bridge_error.sendResultToJS(std.heap.c_allocator, action, if ((windowExStyle(hwnd) & WS_EX_TOPMOST) != 0) "true" else "false");
    } else if (std.mem.eql(u8, action, "setFullscreen") or std.mem.eql(u8, action, "toggleFullscreen")) {
        const fullscreen = if (std.mem.eql(u8, action, "toggleFullscreen")) !entry.fullscreen else try desktop_window_controls.parseBool(data, "fullscreen");
        try setWindowFullscreen(entry, fullscreen);
    } else if (std.mem.eql(u8, action, "setMinimumSize") or std.mem.eql(u8, action, "setMinSize") or
        std.mem.eql(u8, action, "setMaximumSize") or std.mem.eql(u8, action, "setMaxSize"))
    {
        const size = try desktop_window_controls.parseSize(data);
        const minimum = std.mem.eql(u8, action, "setMinimumSize") or std.mem.eql(u8, action, "setMinSize");
        const limits = if (minimum) try entry.limits.withMinimum(size) else try entry.limits.withMaximum(size);
        try setWindowLimits(entry, limits);
    } else if (std.mem.eql(u8, action, "loadURL") or std.mem.eql(u8, action, "loadHTML")) {
        const json = data orelse return error.MissingData;
        const is_url = std.mem.eql(u8, action, "loadURL");
        const key: []const u8 = if (is_url) "url" else "html";
        const value = (try json_utils.getStringDecoded(std.heap.c_allocator, json, key)) orelse return error.InvalidParameter;
        defer std.heap.c_allocator.free(value);
        if (std.mem.indexOfScalar(u8, value, 0) != null) return error.InvalidParameter;
        var native = Window{ .id = entry.id, .hwnd = hwnd, .controller = @ptrFromInt(entry.context), .webview = webview, .title = "", .width = 0, .height = 0, .x = 0, .y = 0 };
        if (is_url) {
            const sender_wv = window_context.currentWebView() orelse return error.WindowHandleNotSet;
            const sender_entry = desktop_windows.byWebview(sender_wv) orelse return error.WindowHandleNotSet;
            try validateJsNavigationUrl(sender_entry.id, value);
            try native.navigateWithoutRetrusting(value);
        } else {
            try native.loadHTML(value);
        }
    } else {
        return error.PlatformNotSupported;
    }
}

test "Windows portable controls require an authenticated live sender" {
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("setBounds", "{}"));
}

test "Windows installed-app deep-link forwarding is in the build" {
    const forward = &forwardDeepLinkIfRunning;
    try std.testing.expect(@intFromPtr(forward) != 0);
}

test "WebView2 resultful evaluation uses the pinned interface slot" {
    try std.testing.expectEqual(@as(usize, 122 * @sizeOf(usize)), @offsetOf(ICoreWebView2_21Vtbl, "ExecuteScriptWithResult"));
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("executeJavaScript", "{\"code\":\"42\"}"));
}

test "Windows drag-region actions require a live sender and reserve distinct WM_APP messages" {
    try std.testing.expect(WM_CRAFT_START_DRAG != WM_CRAFT_OPEN_WINDOW);
    try std.testing.expect(WM_CRAFT_START_DRAG != windows_desktop.WM_CRAFT_DESKTOP);
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("setDragRegions", "{\"drag\":[[0,0,400,40]],\"noDrag\":[]}"));
    try std.testing.expectError(error.WindowHandleNotSet, handleWindowAction("startDrag", null));

    const fake_window: usize = 0x3030;
    const fake_webview: usize = 0x4040;
    defer drag_regions.forget(fake_webview);
    window_context.push(fake_window, fake_webview);
    defer window_context.pop();

    try handleWindowAction("setDragRegions", "{\"drag\":[[0,0,720,44]],\"noDrag\":[[640,6,60,32]]}");
    try std.testing.expect(drag_regions.hits(fake_webview, 100, 20));
    try std.testing.expect(!drag_regions.hits(fake_webview, 660, 20));
    try std.testing.expectError(error.InvalidParameter, handleWindowAction("setDragRegions", "{\"drag\":[[0,0,10,-2]]}"));
    try std.testing.expectError(error.InvalidJSON, handleWindowAction("setDragRegions", "{"));
}

test "Windows named data stores isolate userDataFolder paths and enforce live-window busy checks" {
    const alloc = std.testing.allocator;
    const default_dir = formatUserDataFolderUtf8(alloc, null, "C:\\Users\\dev\\AppData\\Local", 0xabc, null).?;
    defer alloc.free(default_dir);
    try std.testing.expectEqualStrings("C:\\Users\\dev\\AppData\\Local\\Craft\\WebView2\\abc", default_dir);

    const store_a = formatUserDataFolderUtf8(alloc, null, "C:\\Users\\dev\\AppData\\Local", 0xabc, "x-session").?;
    defer alloc.free(store_a);
    const store_b = formatUserDataFolderUtf8(alloc, null, "C:\\Users\\dev\\AppData\\Local", 0xabc, "X-Session").?;
    defer alloc.free(store_b);
    try std.testing.expect(!std.mem.eql(u8, default_dir, store_a));
    try std.testing.expect(!std.mem.eql(u8, store_a, store_b));
    try std.testing.expect(std.mem.startsWith(u8, store_a, "C:\\Users\\dev\\AppData\\Local\\Craft\\WebView2\\abc-stores\\"));

    const override_store = formatUserDataFolderUtf8(alloc, "D:\\udf", null, 0xabc, "x-session").?;
    defer alloc.free(override_store);
    try std.testing.expect(std.mem.startsWith(u8, override_store, "D:\\udf-stores\\"));
    try std.testing.expect(formatUserDataFolderUtf8(alloc, null, null, 0xabc, "x-session") == null);

    try std.testing.expectError(error.WebViewHandleNotSet, handleWindowAction("removeDataStore", "{\"dataStore\":\"x-session\"}"));

    const fake_window: usize = 0x6161;
    const fake_webview: usize = 0x6262;
    window_context.push(fake_window, fake_webview);
    defer window_context.pop();
    try std.testing.expectError(error.InvalidParameter, handleWindowAction("removeDataStore", "{\"dataStore\":\"../escape\"}"));
    try std.testing.expectError(error.InvalidParameter, openNamedWindow("open", "{\"name\":\"x\",\"html\":\"<p>hi</p>\",\"dataStore\":\"../escape\"}"));

    window_registry.resetForTesting();
    defer window_registry.resetForTesting();
    try std.testing.expect(window_registry.rememberNamed(fake_window, "x"));
    try std.testing.expect(window_registry.recordDataStore(fake_window, .{
        .identifier = window_registry.dataStoreIdentifier("x-session"),
        .untrusted = false,
    }));
    try std.testing.expectError(error.Busy, handleWindowAction("removeDataStore", "{\"dataStore\":\"x-session\"}"));
}

test "Windows tray lifecycle policy and headless/data_store style wiring (#588, #589)" {
    setQuitOnLastWindowClosed(false);
    defer setQuitOnLastWindowClosed(true);
    try std.testing.expect(!quit_on_last_window_closed);
    try std.testing.expect(lifecycle_policy.shouldHideInsteadOfDestroy(quit_on_last_window_closed, false, false));
    try std.testing.expect(!lifecycle_policy.shouldHideInsteadOfDestroy(quit_on_last_window_closed, true, false));
    try std.testing.expect(!lifecycle_policy.shouldQuitWhenLastWindowDestroyed(quit_on_last_window_closed, 0, false));
    try std.testing.expect(lifecycle_policy.shouldQuitWhenLastWindowDestroyed(quit_on_last_window_closed, 0, true));
    const style: WindowStyle = .{ .headless = true, .data_store = "x-session" };
    try std.testing.expect(style.headless);
    try std.testing.expectEqualStrings("x-session", style.data_store.?);
    _ = &closeAllWindows;
    _ = &WindowProc;
    _ = &bridge_timers.handleMessage;
    _ = &bridge_timers.handleWindowsTimer;
    _ = &bridge_timers.forgetWebView;
    _ = &bridge_autolaunch.AutoLaunchBridge.handleMessage;
    _ = &setGlobalTrayHandle;
    _ = &dispatchTrayAction;
    _ = &dispatchTrayClick;

    // Tray dispatch without a live tray handle reports TrayHandleNotSet for
    // handle-requiring actions, while startup pollActions succeeds quietly.
    setGlobalTrayHandle(null);
    const dummy_entry: desktop_window_registry.Entry = .{ .id = 1, .window = 0x1, .webview = 0x2 };
    try std.testing.expectError(error.TrayHandleNotSet, handleDesktopAction(dummy_entry, "tray", "setTitle", "Postline"));
    try handleDesktopAction(dummy_entry, "tray", "pollActions", "");

    // Custom tray actions and left clicks queue safely when no webview is live yet.
    dispatchTrayAction("pause-queue");
    try std.testing.expectEqualStrings("pause-queue", tray_menu.getPendingAction().?);
    dispatchTrayClick("left");
    try std.testing.expect(tray_menu.takePendingClick());

    // Log, fs, and shell desktop routing honor guards and avoid no-op fs.watch (#396, #397).
    try handleDesktopAction(dummy_entry, "log", "log", "{\"level\":\"info\",\"message\":\"windows probe\"}");
    try std.testing.expectError(error.UnknownAction, handleDesktopAction(dummy_entry, "log", "badAction", "{}"));
    try std.testing.expectError(error.PlatformNotSupported, handleDesktopAction(dummy_entry, "fs", "watch", "{\"id\":\"w1\",\"path\":\"C:\\\\Temp\"}"));
    try std.testing.expectError(error.MissingData, handleDesktopAction(dummy_entry, "fs", "readFile", ""));
    try std.testing.expectError(error.UrlSchemeNotAllowed, handleDesktopAction(dummy_entry, "shell", "openUrl", "{\"url\":\"javascript:alert(1)\"}"));
    try std.testing.expectError(error.UnsafeCommand, handleDesktopAction(dummy_entry, "shell", "exec", "{\"command\":\"dir & del *.*\"}"));
    _ = &bridge_prefs.PrefsBridge.handleMessage;
    _ = &bridge_capabilities.CapabilitiesBridge.handleMessage;
    teardownOptionalBridges();
}

pub const WindowStyle = struct {
    frameless: bool = false,
    transparent: bool = false,
    always_on_top: bool = false,
    resizable: bool = true,
    closable: bool = true,
    miniaturizable: bool = true,
    fullscreen: bool = false,
    x: ?i32 = null,
    y: ?i32 = null,
    dark_mode: ?bool = null,
    enable_hot_reload: bool = false,
    dev_tools: bool = (builtin.mode == .debug),
    headless: bool = false,
    data_store: ?[]const u8 = null,
    native_owner: ?HWND = null,
};

pub const Window = struct {
    id: u32,
    hwnd: HWND,
    controller: ?*ICoreWebView2Controller,
    webview: ?*ICoreWebView2,
    title: []const u8,
    width: u32,
    height: u32,
    x: i32,
    y: i32,

    pub fn create(options: @import("api.zig").WindowOptions) !Window {
        const hInstance = GetModuleHandleW(null) orelse return error.WindowCreationFailed;

        // Register window class if not already done
        if (!window_class_registered) {
            const wc = WNDCLASSEXW{
                .cbSize = @sizeOf(WNDCLASSEXW),
                .style = 0,
                .lpfnWndProc = WindowProc,
                .cbClsExtra = 0,
                .cbWndExtra = 0,
                .hInstance = hInstance,
                .hIcon = null,
                .hCursor = LoadCursorW(null, @ptrFromInt(32512)), // IDC_ARROW
                .hbrBackground = null,
                .lpszMenuName = null,
                .lpszClassName = CLASS_NAME.ptr,
                .hIconSm = null,
            };

            if (RegisterClassExW(&wc) == 0) {
                return error.WindowCreationFailed;
            }
            window_class_registered = true;
        }

        // Determine window style (leave hidden until content loads / `show()`
        // to eliminate a blank white Win32 window flash on cold start).
        var style: DWORD = if (options.frameless) WS_POPUP | WS_THICKFRAME else WS_OVERLAPPEDWINDOW;
        if (!options.resizable) {
            style &= ~(WS_THICKFRAME | WS_MAXIMIZEBOX);
        }

        const ex_style: DWORD = if (options.always_on_top) WS_EX_TOPMOST else 0;

        // Convert title to wide string
        const title_wide = utf8ToUtf16Z(256, options.title) catch return error.WindowCreationFailed;
        const title_ptr: LPCWSTR = @ptrCast(&title_wide);

        // Calculate window position
        const x = options.x orelse CW_USEDEFAULT;
        const y = options.y orelse CW_USEDEFAULT;

        // Create window
        startupTrace("window_create_start title={s} size={d}x{d}", .{ options.title, options.width, options.height });
        const hwnd = CreateWindowExW(
            ex_style,
            CLASS_NAME.ptr,
            title_ptr,
            style,
            x,
            y,
            @intCast(options.width),
            @intCast(options.height),
            options.native_owner,
            null,
            hInstance,
            null,
        ) orelse return error.WindowCreationFailed;
        errdefer _ = DestroyWindow(hwnd);
        if (SetPropW(hwnd, DEEP_LINK_PROP.ptr, @ptrFromInt(try applicationKey())) == 0)
            return error.DeepLinkIdentityFailed;

        // WebView2 requires an STA COM apartment on the thread that creates
        // its environment. Keep this process-wide initialization paired with
        // App.run's shutdown so every window, including windows opened later,
        // is created on the same initialized UI thread.
        try initializeCom();

        // ----------------------------------------------------------------
        // Async WebView2 initialization
        // ----------------------------------------------------------------
        //
        // CreateCoreWebView2EnvironmentWithOptions is asynchronous: it
        // returns immediately and delivers the result via a COM callback
        // handler. The callback is dispatched through the Win32 message
        // pump, so we spin a local message loop until init_done or
        // init_failed is set by our handler chain.
        // ----------------------------------------------------------------

        var init_ctx = WebView2InitContext{
            .hwnd = hwnd,
            .started_ms = GetTickCount64(),
            .dev_tools = options.dev_tools,
            .permissions = .{
                .allow_camera = options.allow_camera,
                .allow_microphone = options.allow_microphone,
                .allow_geolocation = options.allow_geolocation,
                .allow_notifications = options.allow_notifications,
                .allow_clipboard = options.allow_clipboard,
            },
        };

        const env_handler = try std.heap.c_allocator.create(EnvironmentCompletedHandler);
        env_handler.* = .{
            .lpVtbl = &EnvironmentCompletedHandler.vtbl_instance,
            .ref_count = 1,
            .ctx = &init_ctx,
        };

        const createEnv = loadWebView2() orelse {
            startupTrace("webview2_loader_missing", .{});
            std.debug.print("[WebView2] WebView2Loader.dll not found — WebView2 runtime not installed\n", .{});
            return error.WebView2InitFailed;
        };
        startupTrace("webview2_loader_ok", .{});

        if (options.data_store) |store_name| {
            if (!window_registry.validDataStoreName(store_name)) return error.InvalidParameter;
        }
        const user_data_folder = resolveWebView2UserDataFolder(std.heap.c_allocator, options.data_store);
        defer if (user_data_folder) |udf| std.heap.c_allocator.free(udf);
        if (options.data_store != null and user_data_folder == null) {
            startupTrace("env_create_store_path_unavailable", .{});
            return error.WebView2InitFailed;
        }
        if (user_data_folder) |udf| {
            if (desktop_bridge_text.fromUtf16(std.heap.c_allocator, udf)) |udf_utf8| {
                defer std.heap.c_allocator.free(udf_utf8);
                startupTrace("env_create_start udf={s}", .{udf_utf8});
            } else |_| {
                startupTrace("env_create_start udf=<utf16>", .{});
            }
        } else {
            startupTrace("env_create_start udf=<default>", .{});
        }

        const create_hr = createEnv(
            null, // default browser executable
            if (user_data_folder) |udf| udf.ptr else null,
            null, // no special options
            env_handler,
        );
        _ = EnvironmentCompletedHandler.envRelease(env_handler);

        if (!succeeded(create_hr)) {
            startupTrace("env_create_call_failed hr=0x{x}", .{@as(u32, @bitCast(create_hr))});
            std.debug.print("[WebView2] CreateCoreWebView2EnvironmentWithOptions failed: 0x{x}\n", .{@as(u32, @bitCast(create_hr))});
            return error.WebView2InitFailed;
        }

        if (pumpUntil(&init_ctx.init_done, &init_ctx.init_failed, "webview2_init", hwnd)) {
            PostQuitMessage(0);
        }

        if (init_ctx.init_failed) {
            startupTrace("webview2_init_failed", .{});
            std.debug.print("[WebView2] Initialization failed\n", .{});
            return error.WebView2InitFailed;
        }

        if (comptime builtin.mode == .debug) {
            std.debug.print("[Permission] Windows WebView2 configured (camera={}, mic={}, geo={}, notify={}, clip={})\n", .{
                options.allow_camera,
                options.allow_microphone,
                options.allow_geolocation,
                options.allow_notifications,
                options.allow_clipboard,
            });
        }

        const controller = init_ctx.controller orelse return error.WebView2InitFailed;
        const webview = init_ctx.webview orelse return error.WebView2InitFailed;
        const window_id = desktop_windows.rememberWithContext(@intFromPtr(hwnd), @intFromPtr(webview), @intFromPtr(controller)) orelse {
            _ = controller.lpVtbl.Close(controller);
            _ = webview.lpVtbl.Release(webview);
            _ = controller.lpVtbl.Release(controller);
            return error.TooManyWindows;
        };

        const message_handler = try std.heap.c_allocator.create(WebMessageReceivedHandler);
        message_handler.* = .{ .lpVtbl = &WebMessageReceivedHandler.vtbl_instance, .ref_count = 1, .window_id = window_id };
        var message_token: EventRegistrationToken = .{ .value = 0 };
        const message_hr = webview.lpVtbl.add_WebMessageReceived(webview, @ptrCast(message_handler), &message_token);
        _ = WebMessageReceivedHandler.release(message_handler);
        if (!succeeded(message_hr)) {
            std.debug.print("[WebView2] Page message registration failed: 0x{x}\n", .{@as(u32, @bitCast(message_hr))});
            return error.WebMessageRegistrationFailed;
        }
        if (!desktop_windows.setMessageToken(@intFromPtr(hwnd), message_token.value)) {
            _ = webview.lpVtbl.remove_WebMessageReceived(webview, message_token);
            return error.WebMessageRegistrationFailed;
        }
        const navigation_handler = try std.heap.c_allocator.create(NavigationStartingHandler);
        navigation_handler.* = .{ .lpVtbl = &NavigationStartingHandler.vtbl_instance, .ref_count = 1, .window_id = window_id };
        var navigation_token: EventRegistrationToken = .{ .value = 0 };
        const navigation_hr = webview.lpVtbl.add_NavigationStarting(webview, @ptrCast(navigation_handler), &navigation_token);
        _ = NavigationStartingHandler.release(navigation_handler);
        if (!succeeded(navigation_hr)) return error.WebMessageRegistrationFailed;
        if (!desktop_windows.setNavigationToken(@intFromPtr(hwnd), navigation_token.value)) {
            _ = webview.lpVtbl.remove_NavigationStarting(webview, navigation_token);
            return error.WebMessageRegistrationFailed;
        }
        if (std.heap.c_allocator.create(ProcessFailedHandler)) |pf_handler| {
            pf_handler.* = .{ .lpVtbl = &ProcessFailedHandler.vtbl_instance, .ref_count = 1, .window_id = window_id };
            var pf_token: EventRegistrationToken = .{ .value = 0 };
            _ = webview.lpVtbl.add_ProcessFailed(webview, @ptrCast(pf_handler), &pf_token);
            _ = ProcessFailedHandler.release(pf_handler);
        } else |_| {}
        if (startupTraceEnabled()) {
            if (std.heap.c_allocator.create(NavigationCompletedHandler)) |nc_handler| {
                nc_handler.* = .{ .lpVtbl = &NavigationCompletedHandler.vtbl_instance, .ref_count = 1, .window_id = window_id };
                var nc_token: EventRegistrationToken = .{ .value = 0 };
                _ = webview.lpVtbl.add_NavigationCompleted(webview, @ptrCast(nc_handler), &nc_token);
                _ = NavigationCompletedHandler.release(nc_handler);
            } else |_| {}
        }
        windows_desktop.lookup = &desktopTarget;
        windows_desktop.toggle_fullscreen = &desktopToggleFullscreen;
        windows_desktop.quit = &closeAllWindows;
        // Menu accelerators pressed while the page has focus arrive here and
        // nowhere else. The controller holds the handler until it closes.
        const accelerator_handler = try windows_desktop.AcceleratorKeyHandler.create(window_id);
        var accelerator_token: EventRegistrationToken = .{ .value = 0 };
        _ = controller.lpVtbl.add_AcceleratorKeyPressed(controller, @ptrCast(accelerator_handler), &accelerator_token);
        _ = windows_desktop.AcceleratorKeyHandler.release(accelerator_handler);
        observeWindowGeometry(desktop_windows.byId(window_id).?);
        if (options.fullscreen) try setWindowFullscreen(desktop_windows.byId(window_id).?, true);

        var window = Window{
            .id = window_id,
            .hwnd = hwnd,
            .controller = controller,
            .webview = webview,
            .title = options.title,
            .width = options.width,
            .height = options.height,
            .x = x,
            .y = y,
        };

        // Batch document-start scripts into a single COM IPC round-trip instead
        // of serial AddScriptToExecuteOnDocumentCreated calls.
        {
            var combined: std.ArrayListUnmanaged(u8) = .empty;
            defer combined.deinit(std.heap.c_allocator);
            const bridge_js = @embedFile("craft_bridge_js");
            const desktop_js = @embedFile("craft_desktop_js");
            const deep_link_js = try @import("desktop_deep_link.zig").initialScript(std.heap.c_allocator);
            defer if (deep_link_js) |s| std.heap.c_allocator.free(s);

            try combined.ensureTotalCapacity(
                std.heap.c_allocator,
                bridge_js.len + desktop_js.len + (if (deep_link_js) |s| s.len else 0) + 8,
            );
            try combined.appendSlice(std.heap.c_allocator, bridge_js);
            try combined.appendSlice(std.heap.c_allocator, ";\n");
            try combined.appendSlice(std.heap.c_allocator, desktop_js);
            if (deep_link_js) |s| {
                try combined.appendSlice(std.heap.c_allocator, ";\n");
                try combined.appendSlice(std.heap.c_allocator, s);
            }
            try window.injectScript(combined.items);
        }
        return window;
    }

    fn liveEntry(self: *const Window) ?desktop_window_registry.Entry {
        const entry = desktop_windows.byId(self.id) orelse return null;
        return if (entry.window == @intFromPtr(self.hwnd)) entry else null;
    }

    pub fn show(self: *Window) void {
        if (self.liveEntry() == null) return;
        _ = ShowWindow(self.hwnd, SW_SHOW);
        _ = UpdateWindow(self.hwnd);
    }

    pub fn hide(self: *Window) void {
        if (self.liveEntry() == null) return;
        _ = ShowWindow(self.hwnd, SW_HIDE);
    }

    pub fn close(self: *Window) void {
        if (self.liveEntry() == null) {
            self.controller = null;
            self.webview = null;
            return;
        }
        if (DestroyWindow(self.hwnd) != 0) {
            self.controller = null;
            self.webview = null;
        }
    }

    pub fn setSize(self: *Window, width: u32, height: u32) void {
        if (self.liveEntry() == null) return;
        _ = SetWindowPos(self.hwnd, null, 0, 0, @intCast(width), @intCast(height), 0x0002); // SWP_NOMOVE
        self.width = width;
        self.height = height;
        self.resizeWebView();
    }

    pub fn setPosition(self: *Window, x_pos: i32, y_pos: i32) void {
        if (self.liveEntry() == null) return;
        _ = SetWindowPos(self.hwnd, null, @intCast(x_pos), @intCast(y_pos), 0, 0, 0x0001); // SWP_NOSIZE
        self.x = x_pos;
        self.y = y_pos;
    }

    pub fn setTitle(self: *Window, title: []const u8) void {
        if (self.liveEntry() == null) return;
        const title_wide_buf = utf8ToUtf16Z(256, title) catch return;
        _ = SetWindowTextW(self.hwnd, @ptrCast(&title_wide_buf));
        self.title = title;
    }

    pub fn loadURL(self: *Window, url: []const u8) !void {
        rememberTrustedOrigin(self.id, url, false);
        try self.navigateWithoutRetrusting(url);
    }

    fn navigateWithoutRetrusting(self: *Window, url: []const u8) !void {
        const entry = self.liveEntry() orelse return error.NoWebView;
        const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
        var url_wide = try utf8ToUtf16Z(4096, url);
        const url_ptr: LPCWSTR = @ptrCast(&url_wide);
        const hr = webview.lpVtbl.Navigate(webview, url_ptr);
        startupTrace("navigate_start window={d} hr=0x{x} url={s}", .{ self.id, @as(u32, @bitCast(hr)), url });
        if (!succeeded(hr)) {
            std.debug.print("[WebView2] Navigate failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            return error.NavigationFailed;
        }
    }

    pub fn loadHTML(self: *Window, html: []const u8) !void {
        const entry = self.liveEntry() orelse return error.NoWebView;
        const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
        // NavigateToString needs null-terminated UTF-16.
        const wide_len = html.len + 1;
        const buf = try std.heap.c_allocator.alloc(u16, wide_len);
        defer std.heap.c_allocator.free(buf);

        const encoded = std.unicode.utf8ToUtf16Le(buf, html) catch return error.EncodingFailed;
        buf[encoded] = 0;
        const html_ptr: LPCWSTR = @ptrCast(buf.ptr);

        rememberTrustedOrigin(self.id, "about:blank", true);
        const hr = webview.lpVtbl.NavigateToString(webview, html_ptr);
        if (!succeeded(hr)) {
            std.debug.print("[WebView2] NavigateToString failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            return error.NavigationFailed;
        }
    }

    pub fn maximize(self: *Window) void {
        if (self.liveEntry() == null) return;
        _ = ShowWindow(self.hwnd, SW_MAXIMIZE);
    }

    pub fn minimize(self: *Window) void {
        if (self.liveEntry() == null) return;
        _ = ShowWindow(self.hwnd, SW_MINIMIZE);
    }

    pub fn setFullscreen(self: *Window, fullscreen: bool) void {
        const entry = self.liveEntry() orelse return;
        setWindowFullscreen(entry, fullscreen) catch {};
    }

    pub fn executeJavaScript(self: *Window, script: []const u8) !void {
        const entry = self.liveEntry() orelse return error.NoWebView;
        const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
        var script_wide = try utf8ToUtf16Z(16384, script);
        const script_ptr: LPCWSTR = @ptrCast(&script_wide);

        // Use a fire-and-forget completed handler
        const handler = try std.heap.c_allocator.create(ExecuteScriptCompletedHandler);
        handler.* = .{
            .lpVtbl = &ExecuteScriptCompletedHandler.vtbl_instance,
            .ref_count = 1,
        };

        const hr = webview.lpVtbl.ExecuteScript(webview, script_ptr, handler);
        _ = ExecuteScriptCompletedHandler.esRelease(handler);
        if (!succeeded(hr)) {
            std.debug.print("[WebView2] ExecuteScript failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            return error.ScriptExecutionFailed;
        }
    }

    pub fn injectScript(self: *Window, script: []const u8) !void {
        const entry = self.liveEntry() orelse return error.NoWebView;
        const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
        var script_wide = try desktop_script_encoding.encode(std.heap.c_allocator, script);
        defer script_wide.deinit(std.heap.c_allocator);

        const inject_started = GetTickCount64();
        startupTrace("script_inject_start window={d} bytes={d}", .{ self.id, script.len });
        var install: ScriptInstallContext = .{ .hwnd = self.hwnd };
        const handler = try std.heap.c_allocator.create(ScriptInstallCompletedHandler);
        handler.* = .{ .lpVtbl = &ScriptInstallCompletedHandler.vtbl_instance, .ref_count = 1, .ctx = &install };
        const hr = webview.lpVtbl.AddScriptToExecuteOnDocumentCreated(webview, script_wide.ptr(), handler);
        _ = ScriptInstallCompletedHandler.release(handler);
        if (!succeeded(hr)) {
            startupTrace("script_inject_call_failed window={d} hr=0x{x}", .{ self.id, @as(u32, @bitCast(hr)) });
            std.debug.print("[WebView2] AddScriptToExecuteOnDocumentCreated failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
            return error.ScriptInjectionFailed;
        }

        const quit_requested = pumpUntil(&install.done, null, "script_inject", self.hwnd);
        if (quit_requested) PostQuitMessage(0);
        startupTrace("script_inject_done window={d} hr=0x{x} dt={d}ms", .{ self.id, @as(u32, @bitCast(install.result)), GetTickCount64() -| inject_started });
        if (!succeeded(install.result)) return error.ScriptInjectionFailed;
    }

    pub fn enableGPUAcceleration(self: *Window, enable: bool) !void {
        _ = self;
        _ = enable;
        // WebView2 has hardware acceleration enabled by default
        // Can be controlled through environment options
    }

    pub fn openDevTools(self: *Window) void {
        const entry = self.liveEntry() orelse return;
        const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
        _ = webview.lpVtbl.OpenDevToolsWindow(webview);
    }

    // Resize the WebView2 control to match the current client area
    fn resizeWebView(self: *Window) void {
        const entry = self.liveEntry() orelse return;
        const controller: *ICoreWebView2Controller = @ptrFromInt(entry.context);
        var bounds: RECT = undefined;
        _ = GetClientRect(self.hwnd, &bounds);
        _ = controller.lpVtbl.put_Bounds(controller, bounds);
    }
};

fn primaryMouseButtonDown() bool {
    const primary_vk: c_int = if (GetSystemMetrics(SM_SWAPBUTTON) != 0) VK_RBUTTON else VK_LBUTTON;
    return (@as(u16, @bitCast(GetAsyncKeyState(primary_vk))) & 0x8000) != 0;
}

fn WindowProc(hwnd: HWND, msg: UINT, wParam: WPARAM, lParam: LPARAM) callconv(.c) LRESULT {
    switch (msg) {
        WM_COPYDATA => {
            if (GetPropW(hwnd, DEEP_LINK_PROP.ptr) == null or lParam == 0) return 0;
            const packet: *const COPYDATASTRUCT = @ptrFromInt(@as(usize, @bitCast(lParam)));
            if (packet.dwData == LAUNCH_COPY_TAG) return receiveForwardedLaunch(hwnd, packet);
            if (packet.dwData != DEEP_LINK_COPY_TAG or packet.cbData == 0 or packet.cbData > 8192) return 0;
            const data = packet.lpData orelse return 0;
            const url = @as([*]const u8, @ptrCast(data))[0..packet.cbData];
            if (std.mem.indexOfScalar(u8, url, 0) != null or !std.unicode.utf8ValidateSlice(url)) return 0;
            const script = desktop_deep_link.deliveryScript(std.heap.c_allocator, url) catch return 0;
            defer std.heap.c_allocator.free(script);
            evalJS(script) catch return 0;
            _ = ShowWindow(hwnd, SW_SHOW);
            return 1;
        },
        WM_GETMINMAXINFO => {
            if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry| {
                const info: *MINMAXINFO = @ptrFromInt(@as(usize, @bitCast(lParam)));
                applyTrackingLimits(info, entry.limits);
                return 0;
            }
        },
        WM_CRAFT_OPEN_WINDOW => {
            processPendingOpens();
            return 0;
        },
        WM_CRAFT_START_DRAG => {
            if (desktop_windows.byWindow(@intFromPtr(hwnd)) != null and primaryMouseButtonDown()) {
                _ = ReleaseCapture();
                _ = SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
            }
            return 0;
        },
        WM_TIMER => {
            if (bridge_timers.handleWindowsTimer(@intFromPtr(hwnd), wParam)) return 0;
        },
        windows_desktop.WM_CRAFT_DESKTOP => {
            windows_desktop.processPending();
            return 0;
        },
        WM_COMMAND => {
            // High word 0 and no control handle: a menu item, or an
            // accelerator turned into one.
            if ((wParam >> 16) == 0 and lParam == 0) {
                if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry| {
                    if (windows_desktop.onCommand(entry.id, @truncate(wParam))) return 0;
                }
            }
        },
        WM_SIZE => {
            // A resize belongs to this HWND, not whichever window was created last.
            if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry| {
                const controller: *ICoreWebView2Controller = @ptrFromInt(entry.context);
                var bounds: RECT = undefined;
                _ = GetClientRect(hwnd, &bounds);
                _ = controller.lpVtbl.put_Bounds(controller, bounds);
                const minimized = wParam == 1; // SIZE_MINIMIZED
                if (desktop_windows.observeState(entry.window, minimized, entry.fullscreen)) |change| {
                    if (change.minimized) |now_minimized|
                        deliverWindowEvent(entry, if (now_minimized) "minimize" else "restore", "");
                }
                if (!minimized) observeWindowGeometry(entry);
            }
            return 0;
        },
        WM_MOVE => {
            if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry| {
                if (!entry.minimized) observeWindowGeometry(entry);
            }
            return 0;
        },
        WM_ACTIVATE => {
            if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry|
                deliverWindowEvent(entry, if ((wParam & 0xffff) == 0) "blur" else "focus", "");
        },
        WM_CLOSE => {
            const handle = @intFromPtr(hwnd);
            if (lifecycle_policy.shouldHideInsteadOfDestroy(
                quit_on_last_window_closed,
                window_registry.nameOf(handle) != null,
                app_quitting,
            )) {
                _ = ShowWindow(hwnd, SW_HIDE);
                if (desktop_windows.byWindow(handle)) |entry| {
                    deliverWindowEvent(entry, "close", "");
                }
                return 0;
            }
            _ = DestroyWindow(hwnd);
            return 0;
        },
        WM_DESTROY => {
            if (desktop_windows.byWindow(@intFromPtr(hwnd))) |entry| {
                invalidateEvaluations(entry.id);
                deliverWindowEvent(entry, "close", "");
            }
            if (desktop_windows.forgetWindow(@intFromPtr(hwnd))) |entry| {
                bridge_timers.forgetWebView(entry.webview);
                drag_regions.forget(entry.webview);
                forgetTrustedOrigin(entry.id);
                const relationship: window_registry.Relationship = window_registry.relationshipOf(entry.window) orelse .{};
                discardPendingOpens(entry.id);
                windows_desktop.windowDestroyed(entry.id);
                const controller: *ICoreWebView2Controller = @ptrFromInt(entry.context);
                const webview: *ICoreWebView2 = @ptrFromInt(entry.webview);
                window_registry.forgetOwner(entry.webview);
                window_registry.forget(entry.window);
                if (relationship.parent) |parent| updateModalParent(parent);
                if (entry.message_token) |token| {
                    _ = webview.lpVtbl.remove_WebMessageReceived(webview, .{ .value = token });
                }
                if (entry.navigation_token) |token| {
                    _ = webview.lpVtbl.remove_NavigationStarting(webview, .{ .value = token });
                }
                _ = controller.lpVtbl.Close(controller);
                _ = webview.lpVtbl.Release(webview);
                _ = controller.lpVtbl.Release(controller);
                // Closing a child window or keeping a tray app alive must not
                // end the message loop prematurely (#588).
                startupTrace("window_destroy window={d} remaining={d}", .{ entry.id, desktop_windows.count() });
                if (app_running and lifecycle_policy.shouldQuitWhenLastWindowDestroyed(
                    quit_on_last_window_closed,
                    desktop_windows.count(),
                    app_quitting,
                )) PostQuitMessage(0);
            }
            return 0;
        },
        else => {},
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

pub const App = struct {
    pub fn run() !void {
        app_quitting = false;
        app_running = true;
        defer app_running = false;
        startupTrace("app_run_start windows={d}", .{desktop_windows.count()});
        var msg: MSG = undefined;

        while (GetMessageW(&msg, null, 0, 0) != 0) {
            if (windows_desktop.translateKeyMessage(&desktopWindowId, &msg)) continue;
            _ = TranslateMessage(&msg);
            _ = DispatchMessageW(&msg);
        }
        startupTrace("app_run_exit", .{});
    }

    pub fn quit() void {
        app_quitting = true;
        teardownOptionalBridges();
        app_running = false;
        PostQuitMessage(0);
    }
};

pub const COINIT_APARTMENTTHREADED: DWORD = 0x2;
const RPC_E_CHANGED_MODE: HRESULT = -2147417850;
var com_initialized = false;

fn initializeCom() !void {
    if (com_initialized) return;
    const hr = CoInitializeEx(null, COINIT_APARTMENTTHREADED);
    startupTrace("com_init hr=0x{x}", .{@as(u32, @bitCast(hr))});
    if (hr == RPC_E_CHANGED_MODE) {
        std.debug.print("[WebView2] COM is already initialized with a non-STA apartment\n", .{});
        return error.ComInitializationFailed;
    }
    if (!succeeded(hr)) {
        std.debug.print("[WebView2] CoInitializeEx failed: 0x{x}\n", .{@as(u32, @bitCast(hr))});
        return error.ComInitializationFailed;
    }
    com_initialized = true;
}

pub fn deinitializeCom() void {
    if (!com_initialized) return;
    CoUninitialize();
    com_initialized = false;
}

/// Evaluate a reply in the authenticated sender, if that webview is still live.
/// Native callers without a sender use the most recently created live window.
pub fn evalJS(script: []const u8) !void {
    var handles: [desktop_window_registry.capacity]usize = undefined;
    const live = desktop_windows.liveWebviews(&handles);
    const latest = desktop_windows.latest();
    const target = window_reply_target.select(live, window_context.currentWebView(), if (latest) |entry| entry.webview else null) orelse
        return error.NoWebView;
    const webview: *ICoreWebView2 = @ptrFromInt(target);
    // Heap storage sized to the script: a reply listing many chosen files
    // does not fit the fixed buffer this used to copy into.
    var script_wide = try desktop_script_encoding.encode(std.heap.c_allocator, script);
    defer script_wide.deinit(std.heap.c_allocator);
    const handler = try std.heap.c_allocator.create(ExecuteScriptCompletedHandler);
    handler.* = .{ .lpVtbl = &ExecuteScriptCompletedHandler.vtbl_instance, .ref_count = 1 };
    const hr = webview.lpVtbl.ExecuteScript(webview, script_wide.ptr(), handler);
    _ = ExecuteScriptCompletedHandler.esRelease(handler);
    if (!succeeded(hr)) return error.ScriptExecutionFailed;
}

// Legacy API compatibility
pub fn createWindow(title: []const u8, width: u32, height: u32, html: []const u8) !*anyopaque {
    var window = try Window.create(.{
        .title = title,
        .width = width,
        .height = height,
    });
    try window.loadHTML(html);
    window.show();
    return window.hwnd;
}

pub fn createWindowWithURL(title: []const u8, width: u32, height: u32, url: []const u8, style: WindowStyle) !*anyopaque {
    return createStyledWindow(title, width, height, url, style, true);
}

pub fn createWindowWithHTML(title: []const u8, width: u32, height: u32, html: []const u8, style: WindowStyle) !*anyopaque {
    return createStyledWindow(title, width, height, html, style, false);
}

fn createStyledWindow(title: []const u8, width: u32, height: u32, content: []const u8, style: WindowStyle, comptime is_url: bool) !*anyopaque {
    var window = try Window.create(.{
        .title = title,
        .width = width,
        .height = height,
        .x = style.x,
        .y = style.y,
        .resizable = style.resizable,
        .frameless = style.frameless,
        .transparent = style.transparent,
        .always_on_top = style.always_on_top,
        .fullscreen = style.fullscreen,
        .dark_mode = style.dark_mode,
        .dev_tools = style.dev_tools,
        .headless = style.headless,
        .data_store = style.data_store,
        .native_owner = style.native_owner,
    });
    errdefer window.close();
    if (is_url) try window.loadURL(content) else try window.loadHTML(content);
    if (!style.headless) window.show();
    return window.hwnd;
}

pub fn runApp() void {
    App.run() catch |err| {
        std.debug.print("Error running Windows app: {}\n", .{err});
    };
    deinitializeCom();
}

// Notifications using Windows Toast
pub extern "shell32" fn Shell_NotifyIconW(dwMessage: DWORD, lpData: *anyopaque) callconv(.c) BOOL;

pub fn showNotification(title: []const u8, message: []const u8) !void {
    _ = title;
    _ = message;
    // Would use Windows Toast Notifications API
    // This requires COM initialization and WinRT APIs
}

// Clipboard using Windows API
pub extern "user32" fn OpenClipboard(hWndNewOwner: ?HWND) callconv(.c) BOOL;
pub extern "user32" fn CloseClipboard() callconv(.c) BOOL;
pub extern "user32" fn EmptyClipboard() callconv(.c) BOOL;
pub extern "user32" fn SetClipboardData(uFormat: UINT, hMem: ?*anyopaque) callconv(.c) ?*anyopaque;
pub extern "user32" fn GetClipboardData(uFormat: UINT) callconv(.c) ?*anyopaque;
pub extern "kernel32" fn GlobalAlloc(uFlags: UINT, dwBytes: usize) callconv(.c) ?*anyopaque;
pub extern "kernel32" fn GlobalLock(hMem: *anyopaque) callconv(.c) LPVOID;
pub extern "kernel32" fn GlobalUnlock(hMem: *anyopaque) callconv(.c) BOOL;
pub extern "kernel32" fn GlobalSize(hMem: *anyopaque) callconv(.c) usize;

const CF_UNICODETEXT: UINT = 13;
const GMEM_MOVEABLE: UINT = 0x0002;

pub fn setClipboard(text: []const u8) !void {
    // Convert UTF-8 to UTF-16
    var text_wide_buf: [4096]u16 = undefined;
    const text_len = try std.unicode.utf8ToUtf16Le(&text_wide_buf, text);

    const byte_size = (text_len + 1) * 2; // +1 for null terminator, *2 for u16

    const hMem = GlobalAlloc(GMEM_MOVEABLE, byte_size) orelse return error.ClipboardError;
    const pMem = GlobalLock(hMem) orelse return error.ClipboardError;

    // Copy text to global memory
    const dest: [*]u16 = @ptrCast(@alignCast(pMem));
    @memcpy(dest[0..text_len], text_wide_buf[0..text_len]);
    dest[text_len] = 0; // Null terminator

    _ = GlobalUnlock(hMem);

    if (OpenClipboard(null) == 0) return error.ClipboardError;
    defer _ = CloseClipboard();

    _ = EmptyClipboard();
    _ = SetClipboardData(CF_UNICODETEXT, hMem);
}

pub fn getClipboard(allocator: std.mem.Allocator) ![]u8 {
    if (OpenClipboard(null) == 0) return error.ClipboardError;
    defer _ = CloseClipboard();

    const hMem = GetClipboardData(CF_UNICODETEXT) orelse return "";
    const pMem = GlobalLock(hMem) orelse return "";
    defer _ = GlobalUnlock(hMem);

    const text_wide: [*:0]const u16 = @ptrCast(@alignCast(pMem));
    const text_len = std.mem.indexOfSentinel(u16, 0, text_wide);

    // Convert UTF-16 to UTF-8
    const utf8_len = std.unicode.utf16LeToUtf8AllocZ(allocator, text_wide[0..text_len]) catch return "";
    return utf8_len;
}
