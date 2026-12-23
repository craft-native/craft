/**
 * Craft Window API
 * Comprehensive window management for desktop applications
 * @module @craft-native/api/window
 */

import { invokeBridge } from '../bridge/invoke.js'
import { isDesktopWebViewHost } from '../bridge/webkit-pending.js'

interface InjectedWindowBridge {
  _call<T>(action: string, data: Record<string, any> | undefined, windowId: string): Promise<T>
  open(options: WindowCreateOptions & { id: string }): Promise<{ name: string }>
  openExternal?(options: WindowCreateOptions & { id: string }): Promise<{ name: string }>
  removeDataStore?(name: string): Promise<void>
}

const CURRENT_WINDOW_ID = 'main'

function getInjectedWindowBridge(): InjectedWindowBridge | undefined {
  if (typeof globalThis.window === 'undefined') return undefined
  return (globalThis.window as unknown as { craft?: { window?: InjectedWindowBridge } })
    .craft?.window
}

// ============================================================================
// Types
// ============================================================================

/**
 * Window position on screen
 */
export interface WindowPosition {
  x: number
  y: number
}

/**
 * Window size dimensions
 */
export interface WindowSize {
  width: number
  height: number
}

/**
 * Window bounds (position + size)
 */
export interface WindowBounds {
  x: number
  y: number
  width: number
  height: number
}

/**
 * Window state information
 */
export interface WindowState {
  /** Whether window is visible */
  isVisible: boolean
  /** Whether window is minimized */
  isMinimized: boolean
  /** Whether window is maximized */
  isMaximized: boolean
  /** Whether window is fullscreen */
  isFullscreen: boolean
  /** Whether window is focused */
  isFocused: boolean
  /** Whether window is always on top */
  isAlwaysOnTop: boolean
  /** Current window bounds */
  bounds: WindowBounds
}

/**
 * Native macOS `NSWindow.toolbarStyle` values.
 */
export type WindowToolbarStyle =
  | 'automatic'
  | 'expanded'
  | 'preference'
  | 'unified'
  | 'unifiedCompact'

/**
 * Native macOS `NSToolbar.displayMode` values.
 */
export type WindowToolbarDisplayMode =
  | 'default'
  | 'iconAndLabel'
  | 'iconOnly'
  | 'labelOnly'

/**
 * Supported native macOS toolbar item kinds.
 */
export type WindowToolbarItemKind =
  | 'tab'
  | 'button'
  | 'segmented'
  | 'search'
  | 'flexibleSpace'
  | 'space'
  | 'sidebarTrackingSeparator'

export type WindowToolbarSegment =
  | string
  | { label: string, symbol?: string }

export interface WindowToolbarItem {
  id?: string
  kind?: WindowToolbarItemKind
  label?: string
  paletteLabel?: string
  tooltip?: string
  symbol?: string
  selectable?: boolean
  isNavigational?: boolean
  bordered?: boolean
  disabled?: boolean
  segments?: WindowToolbarSegment[]
  selectedSegment?: number
  placeholder?: string
  value?: string
}

export interface WindowToolbarConfig {
  identifier?: string
  style?: WindowToolbarStyle
  displayMode?: WindowToolbarDisplayMode
  selectedItem?: string
  allowsUserCustomization?: boolean
  showsBaselineSeparator?: boolean
  items?: WindowToolbarItem[]
}

export type WindowToolbarOptions =
  | WindowToolbarStyle
  | null
  | ({
    toolbarStyle?: WindowToolbarStyle
    toolbar?: WindowToolbarConfig | null
  } & Partial<WindowToolbarConfig>)

export interface WindowToolbarSelectEvent {
  window: string
  itemId: string
  kind: WindowToolbarItemKind | string
  segmentIndex?: number
  query?: string
}

/**
 * Anchor preserved during macOS window resizing (`#677`).
 */
export type WindowResizeAnchor =
  | 'top-left'
  | 'top-center'
  | 'center'
  | 'bottom-left'

export interface WindowSizeOptions {
  width: number
  height: number
  animate?: boolean
  anchor?: WindowResizeAnchor
}

export type WindowPopoverBehavior =
  | 'transient'
  | 'semitransient'
  | 'applicationDefined'

export type WindowPopoverEdge =
  | 'top'
  | 'bottom'
  | 'left'
  | 'right'
  | 'minX'
  | 'maxX'
  | 'minY'
  | 'maxY'

export interface WindowPopoverRect {
  x: number
  y: number
  width: number
  height: number
}

export interface WindowPopoverOptions {
  id?: string
  title?: string
  message?: string
  text?: string
  html?: string
  url?: string
  route?: string
  params?: Record<string, unknown>
  anchorId?: string
  width?: number
  height?: number
  behavior?: WindowPopoverBehavior
  preferredEdge?: WindowPopoverEdge
  animates?: boolean
  rect?: WindowPopoverRect
}

export interface WindowPopoverEvent {
  window: string
  id: string
}

/**
 * Window creation options
 */
export interface WindowCreateOptions {
  /**
   * A stable name for this window, so opening it twice reaches the same one.
   *
   * Without it every `create()` gets a fresh generated id and the host has no
   * way to tell "open Settings" from "open a second Settings" — which is what
   * Cmd+, pressed twice looks like from here. Name the window and the second
   * call brings the first forward instead.
   */
  id?: string
  /** Window title */
  title?: string
  /** Window width */
  width?: number
  /** Window height */
  height?: number
  /** X position (undefined = center) */
  x?: number
  /** Y position (undefined = center) */
  y?: number
  /** Minimum width */
  minWidth?: number
  /** Minimum height */
  minHeight?: number
  /** Maximum width */
  maxWidth?: number
  /** Maximum height */
  maxHeight?: number
  /** Whether window is resizable */
  resizable?: boolean
  /** Whether window is movable */
  movable?: boolean
  /** Whether window is minimizable */
  minimizable?: boolean
  /** Whether window is maximizable */
  maximizable?: boolean
  /** Whether window is closable */
  closable?: boolean
  /** Whether window is focusable */
  focusable?: boolean
  /** Whether window is always on top */
  alwaysOnTop?: boolean
  /** Whether window is fullscreen */
  fullscreen?: boolean
  /** Whether window is frameless */
  frameless?: boolean
  /** Whether window has transparency */
  transparent?: boolean
  /** Background color (for transparent windows) */
  backgroundColor?: string
  /** Whether to show in taskbar */
  skipTaskbar?: boolean
  /** Whether titlebar is hidden */
  titlebarHidden?: boolean
  /**
   * Whether the Web Inspector is available in this window.
   *
   * Defaults to off for a window opened from the page: an app built with
   * `--no-devtools` should not grow a right-click Inspect Element by opening
   * its own Settings.
   */
  devTools?: boolean
  /** Draw native macOS sidebar material behind a web-rendered sidebar */
  webSidebarMaterial?: boolean
  /** Width of the native material backdrop behind a web-rendered sidebar */
  webSidebarWidth?: number
  /** White/dark tint opacity over the native material backdrop (sidebar span only) */
  webSidebarMaterialOpacity?: number
  /** Draw that material behind the whole web view instead of a leading strip */
  webWindowMaterial?: boolean
  /**
   * Whether Craft draws its own controls beside the window buttons — the
   * sidebar toggle and two history arrows. Defaults to on for a window with a
   * web material behind it, which otherwise has nothing up there at all. Turn
   * it off in a page that draws its own history row.
   */
  chromeControls?: boolean
  /**
   * Whether the page's storage — `localStorage`, IndexedDB, cookies — survives
   * a quit and is shared with the app's other windows.
   *
   * Off by default: the ephemeral store costs no disk I/O at startup. Any app
   * that keeps a preference wants it on, and a *second* window that keeps one
   * must have it on, or it writes where the first window cannot read.
   */
  persistentStorage?: boolean
  /**
   * A persistent store of this window's own, under this name (macOS 14+, Linux,
   * and Windows).
   *
   * Like `persistentStorage` it survives a quit, but it is shared with nothing:
   * not the app's default store, not any other name. Uses
   * `WKWebsiteDataStore dataStoreForIdentifier:` on macOS 14+, an isolated
   * `WebKitWebsiteDataManager` + SQLite cookie store on Linux, and a dedicated
   * WebView2 `userDataFolder` on Windows. The same name opens the same store on
   * every launch. 1 to 64 letters, digits, `.`, `_` or `-`. Rejects with
   * PLATFORM_NOT_SUPPORTED before macOS 14 rather than falling back to a shared
   * store.
   */
  dataStore?: string
  /**
   * Disable the native bridge and native media permissions for external web
   * content. Requires a URL and a named `dataStore` on macOS 14 or later.
   * The creating window can still use its typed handle to control this window.
   */
  untrustedContent?: boolean
  /**
   * Create the window and load its page without showing it (macOS, Linux, and
   * Windows).
   *
   * The page runs; `show()` reveals the window later. Reopening an existing
   * named window with `headless: true` leaves its visibility unchanged. Hidden
   * pages are throttled and, after a few minutes, suspended: wait with
   * `craft.timers.sleep`, not `setTimeout`, for anything due later.
   */
  headless?: boolean
  /** Titlebar style (macOS) */
  titlebarStyle?: 'default' | 'hidden' | 'hiddenInset' | 'customButtonsOnHover'
  /** Native toolbar style (macOS `NSWindow.toolbarStyle`) */
  toolbarStyle?: WindowToolbarStyle
  /** Native toolbar definition (macOS `NSToolbar`) */
  toolbar?: WindowToolbarConfig
  /** Vibrancy effect (macOS) */
  vibrancy?: 'glass' | 'appearance-based' | 'light' | 'dark' | 'titlebar' | 'selection' | 'menu' | 'popover' | 'sidebar' | 'header' | 'sheet' | 'window' | 'hud' | 'fullscreen-ui' | 'tooltip' | 'content' | 'under-window' | 'under-page'
  /** Background material (Windows 11) */
  backgroundMaterial?: 'auto' | 'none' | 'mica' | 'acrylic' | 'tabbed'
  /** Native parent window: `main` means this page's own window, or use a named handle owned by this page. */
  parent?: string
  /** Requires `parent`; blocks only that parent while visible, not every app window. */
  modal?: boolean
  /** HTML content to load */
  html?: string
  /** URL to load */
  url?: string
}

/**
 * Window event types
 */
export type WindowEventType =
  | 'show'
  | 'hide'
  | 'focus'
  | 'blur'
  | 'minimize'
  | 'maximize'
  | 'unmaximize'
  | 'restore'
  | 'resize'
  | 'move'
  | 'close'
  | 'closed'
  | 'enter-fullscreen'
  | 'leave-fullscreen'
  | 'ready-to-show'

/**
 * Window event data map
 */
export interface WindowEventMap {
  'show': void
  'hide': void
  'focus': void
  'blur': void
  'minimize': void
  'maximize': void
  'unmaximize': void
  'restore': void
  'resize': WindowSize
  'move': WindowPosition
  /** Notification after native closing begins; this event cannot cancel it. */
  'close': void
  'closed': void
  'enter-fullscreen': void
  'leave-fullscreen': void
  'ready-to-show': void
}

/**
 * Window event handler
 */
export type WindowEventHandler<T extends WindowEventType> = (_data: WindowEventMap[T]) => void

// ============================================================================
// Window Class
// ============================================================================

/**
 * Window instance for managing a single window
 */
export class Window {
  private static readonly _LIFECYCLE_EVENTS: ReadonlySet<WindowEventType> = new Set(['close', 'closed', 'show', 'focus'])
  private _id: string
  private _listeners: Map<string, Set<Function>> = new Map()
  private _closed: boolean = false
  private _domListeners: Map<WindowEventType, EventListener> = new Map()
  private _toolbarListeners: Set<EventListener> = new Set()
  private _popoverListeners: Set<{ eventName: string, handler: EventListener }> = new Set()

  constructor(id: string) {
    this._id = id
    this._setupLifecycleListeners()
  }

  /**
   * Get window ID
   */
  get id(): string {
    return this._id
  }

  /**
   * Check if window is closed
   */
  get isClosed(): boolean {
    return this._closed
  }

  private _attachDomListener(type: WindowEventType): void {
    if (
      typeof globalThis.window === 'undefined'
      || typeof globalThis.window.addEventListener !== 'function'
      || this._domListeners.has(type)
    ) return
    const handler = ((event: CustomEvent) => {
      if (event.detail?.windowId === this._id || !event.detail?.windowId) {
        // AppKit close retains the native window so it can be shown again.
        // Keep the handle's state in step with native chrome actions too,
        // not only calls made through this object.
        if (type === 'close' || type === 'closed') {
          this._closed = true
        }
        else if (type === 'show' || type === 'focus') {
          const wasClosed = this._closed
          this._closed = false
          if (wasClosed) this._setupLifecycleListeners()
        }

        // The injected bridge emits native detail directly (`width`,
        // `height`, `x`, `y`, ...). Accept the older `{ data }` wrapper
        // too, but do not throw the direct payload away.
        this._emit(type, event.detail?.data ?? event.detail)
      }
    }) as EventListener
    globalThis.window.addEventListener(`craft:window:${type}`, handler)
    this._domListeners.set(type, handler)
  }

  private _setupLifecycleListeners(): void {
    for (const type of Window._LIFECYCLE_EVENTS) {
      this._attachDomListener(type)
    }
  }

  private _setupEventListeners(): void {
    this._setupLifecycleListeners()
    for (const type of this._listeners.keys()) {
      this._attachDomListener(type as WindowEventType)
    }
  }

  private _detachUnsubscribedListeners(): void {
    if (typeof globalThis.window === 'undefined') return
    for (const [type, handler] of this._domListeners) {
      if (!this._listeners.get(type)?.size) {
        globalThis.window.removeEventListener(`craft:window:${type}`, handler)
        this._domListeners.delete(type)
      }
    }
  }

  private _cleanupEventListeners(): void {
    if (typeof globalThis.window !== 'undefined') {
      for (const [type, handler] of this._domListeners) {
        globalThis.window.removeEventListener(`craft:window:${type}`, handler)
      }
      this._domListeners.clear()
      for (const handler of this._toolbarListeners) {
        globalThis.window.removeEventListener('craft:toolbar:select', handler)
      }
      this._toolbarListeners.clear()
      for (const entry of this._popoverListeners) {
        globalThis.window.removeEventListener(entry.eventName, entry.handler)
      }
      this._popoverListeners.clear()
    }
  }

  /** Restore a retained handle after native code has shown it again. */
  private _markOpen(): void {
    this._closed = false
    this._setupEventListeners()
  }

  private _emit(event: string, data?: any): void {
    const listeners = this._listeners.get(event)
    if (listeners) {
      listeners.forEach(fn => fn(data))
    }
  }

  /**
   * Register an event handler
   */
  on<T extends WindowEventType>(event: T, handler: WindowEventHandler<T>): () => void {
    this._attachDomListener(event)
    if (!this._listeners.has(event)) {
      this._listeners.set(event, new Set())
    }
    this._listeners.get(event)!.add(handler)

    return () => {
      this.off(event, handler)
    }
  }

  /**
   * Register a one-time event handler
   */
  once<T extends WindowEventType>(event: T, handler: WindowEventHandler<T>): () => void {
    const wrapper = (data: WindowEventMap[T]) => {
      this.off(event, wrapper as any)
      handler(data)
    }
    return this.on(event, wrapper as any)
  }

  /**
   * Remove an event handler
   */
  off<T extends WindowEventType>(event: T, handler: WindowEventHandler<T>): void {
    const set = this._listeners.get(event)
    if (!set) return
    set.delete(handler)
    if (set.size === 0) {
      this._listeners.delete(event)
      if (this._closed || !Window._LIFECYCLE_EVENTS.has(event)) {
        const domHandler = this._domListeners.get(event)
        if (domHandler && typeof globalThis.window !== 'undefined') {
          globalThis.window.removeEventListener(`craft:window:${event}`, domHandler)
        }
        this._domListeners.delete(event)
      }
    }
  }

  // ==========================================================================
  // Window Control Methods
  // ==========================================================================

  /**
   * Show the window
   */
  async show(): Promise<void> {
    await this._call('show')
    this._markOpen()
  }

  /**
   * Hide the window
   */
  async hide(): Promise<void> {
    await this._call('hide')
  }

  /**
   * Toggle window visibility
   */
  async toggle(): Promise<void> {
    await this._call('toggle')
    if (this._closed) this._markOpen()
  }

  /**
   * Focus the window
   */
  async focus(): Promise<void> {
    await this._call('focus')
    this._markOpen()
  }

  /**
   * Blur the window (remove focus)
   */
  async blur(): Promise<void> {
    await this._call('blur')
  }

  /**
   * Minimize the window
   */
  async minimize(): Promise<void> {
    await this._call('minimize')
  }

  /**
   * Maximize the window
   */
  async maximize(): Promise<void> {
    await this._call('maximize')
  }

  /**
   * Unmaximize the window
   */
  async unmaximize(): Promise<void> {
    await this._call('unmaximize')
  }

  /**
   * Restore the window from minimized/maximized state
   */
  async restore(): Promise<void> {
    await this._call('restore')
  }

  /**
   * Close the window
   */
  async close(): Promise<void> {
    try {
      await this._call('close')
    }
    finally {
      this._closed = true
      this._detachUnsubscribedListeners()
    }
  }

  /**
   * Destroy the window (force close without events)
   */
  async destroy(): Promise<void> {
    await this._call('destroy')
    this._closed = true
    this._cleanupEventListeners()
  }

  /**
   * Enter fullscreen mode
   */
  async setFullscreen(fullscreen: boolean = true): Promise<void> {
    await this._call('setFullscreen', { fullscreen })
  }

  /**
   * Toggle fullscreen mode
   */
  async toggleFullscreen(): Promise<void> {
    await this._call('toggleFullscreen')
  }

  // ==========================================================================
  // Window Properties
  // ==========================================================================

  /**
   * Set window title
   */
  async setTitle(title: string): Promise<void> {
    await this._call('setTitle', { title })
  }

  /**
   * Get window title
   */
  async getTitle(): Promise<string> {
    return this._call('getTitle')
  }

  /**
   * Set window size, optionally animating while pinning the top edge or center (`#677`).
   */
  async setSize(_options: WindowSizeOptions): Promise<void>
  async setSize(_width: number, _height: number, _animate?: boolean, _anchor?: WindowResizeAnchor): Promise<void>
  async setSize(
    widthOrOptions: number | WindowSizeOptions,
    height?: number,
    animate?: boolean,
    anchor?: WindowResizeAnchor,
  ): Promise<void> {
    if (typeof widthOrOptions === 'object' && widthOrOptions !== null) {
      await this._call('setSize', {
        width: widthOrOptions.width,
        height: widthOrOptions.height,
        animate: widthOrOptions.animate,
        anchor: widthOrOptions.anchor,
      })
      return
    }
    await this._call('setSize', { width: widthOrOptions, height, animate, anchor })
  }

  /**
   * Get window size
   */
  async getSize(): Promise<WindowSize> {
    return this._call('getSize')
  }

  /**
   * Set minimum window size
   */
  async setMinimumSize(width: number, height: number): Promise<void> {
    await this._call('setMinimumSize', { width, height })
  }

  /**
   * Set maximum window size
   */
  async setMaximumSize(width: number, height: number): Promise<void> {
    await this._call('setMaximumSize', { width, height })
  }

  /**
   * Set window position
   */
  async setPosition(x: number, y: number, animate?: boolean): Promise<void> {
    await this._call('setPosition', { x, y, animate })
  }

  /**
   * Move window by a relative screen delta.
   */
  async moveBy(dx: number, dy: number): Promise<void> {
    await this._call('moveBy', { dx, dy })
  }

  /**
   * Get window position
   */
  async getPosition(): Promise<WindowPosition> {
    return this._call('getPosition')
  }

  /**
   * Set window bounds (position and size)
   */
  async setBounds(bounds: Partial<WindowBounds>, animate?: boolean): Promise<void> {
    await this._call('setBounds', { ...bounds, animate })
  }

  /**
   * Get window bounds
   */
  async getBounds(): Promise<WindowBounds> {
    return this._call('getBounds')
  }

  /**
   * Center window on screen
   */
  async center(): Promise<void> {
    await this._call('center')
  }

  /**
   * Set always on top
   */
  async setAlwaysOnTop(alwaysOnTop: boolean, level?: 'normal' | 'floating' | 'modal-panel' | 'main-menu' | 'status' | 'pop-up-menu' | 'screen-saver'): Promise<void> {
    await this._call('setAlwaysOnTop', { alwaysOnTop, level })
  }

  /**
   * Set whether pointer events pass through this window (click-through overlay)
   */
  async setIgnoresMouseEvents(ignoresMouseEvents: boolean): Promise<void> {
    await this._call('setIgnoresMouseEvents', { value: ignoresMouseEvents, ignoresMouseEvents })
  }

  /**
   * Check if window is always on top
   */
  async isAlwaysOnTop(): Promise<boolean> {
    return this._call('isAlwaysOnTop')
  }

  /**
   * Set window resizable
   */
  async setResizable(resizable: boolean): Promise<void> {
    await this._call('setResizable', { resizable })
  }

  /**
   * Check if window is resizable
   */
  async isResizable(): Promise<boolean> {
    return this._call('isResizable')
  }

  /**
   * Set window movable
   */
  async setMovable(movable: boolean): Promise<void> {
    await this._call('setMovable', { movable })
  }

  /**
   * Start moving the native window from the current pointer event.
   *
   * Prefer marking the element `data-craft-drag` (macOS, Linux, and Windows):
   * native starts the drag cleanly, double-click zooms/maximizes as a titlebar
   * does, and buttons, links, inputs and `data-craft-no-drag` elements inside
   * it stay clickable. On macOS, a call from a mousedown handler reaches native
   * after that event, so it can miss it.
   */
  async startDrag(): Promise<void> {
    await this._call('startDrag')
  }

  /**
   * Check if window is movable
   */
  async isMovable(): Promise<boolean> {
    return this._call('isMovable')
  }

  /**
   * Set minimum window size
   */
  async setMinSize(width: number, height: number): Promise<void> {
    await this._call('setMinSize', { width, height })
  }

  /**
   * Set maximum window size
   */
  async setMaxSize(width: number, height: number): Promise<void> {
    await this._call('setMaxSize', { width, height })
  }

  /**
   * Lock the window to a specific width:height aspect ratio (e.g. 16, 9).
   */
  async setAspectRatio(width: number, height: number): Promise<void> {
    await this._call('setAspectRatio', { width, height })
  }

  /**
   * Collapse or expand the native vibrancy backdrop behind a web-rendered sidebar.
   */
  async setWebSidebarCollapsed(collapsed: boolean): Promise<void> {
    await this._call('setWebSidebarCollapsed', { collapsed: Boolean(collapsed) })
  }

  /**
   * Set window opacity
   */
  async setOpacity(opacity: number): Promise<void> {
    await this._call('setOpacity', { opacity: Math.max(0, Math.min(1, opacity)) })
  }

  /**
   * Get window opacity
   */
  async getOpacity(): Promise<number> {
    return this._call('getOpacity')
  }

  /**
   * Set background color
   */
  async setBackgroundColor(color: string): Promise<void> {
    await this._call('setBackgroundColor', { color })
  }

  /**
   * Get window state
   */
  async getState(): Promise<WindowState> {
    return this._call('getState')
  }

  // ==========================================================================
  // macOS Specific
  // ==========================================================================

  /**
   * Set vibrancy effect (macOS)
   */
  async setVibrancy(vibrancy: WindowCreateOptions['vibrancy'] | null): Promise<void> {
    await this._call('setVibrancy', { vibrancy })
  }

  /**
   * Pin the window to light or dark, or hand it back to the OS (macOS).
   *
   * Everything native around the page — a material backdrop, a vibrancy view,
   * the window buttons — resolves against the *window's* appearance. An app
   * with its own light/dark control is the only thing that knows which it
   * picked, so it has to say, or the page and its window disagree.
   */
  async setAppearance(appearance: 'light' | 'dark' | 'system'): Promise<void> {
    await this._call('setAppearance', { appearance })
  }

  /**
   * Where the platform's window buttons are — read, not written.
   *
   * There was a `setTrafficLightPosition` here, and a `trafficLightPosition`
   * window option beside it. Neither ever moved anything: the host has no
   * handler for the call, and AppKit re-lays out the standard window buttons
   * after any one-shot `setFrameOrigin:`, which is why `macos.zig` leaves them
   * where the window server puts them and says so at length.
   *
   * What a layout actually needs is the opposite direction — where they *are*,
   * which the host measures and publishes on every window:
   *
   *   window.craft.windowControls        { style, x, y, width, height, ... }
   *   --craft-window-controls-width      the room to leave, in CSS
   *
   * See `CraftWindowControls`, and `docs/features/window-management.md`.
   */
  get windowControls(): import('../types.js').CraftWindowControls | undefined {
    return (globalThis as { craft?: { windowControls?: import('../types.js').CraftWindowControls } })
      .craft?.windowControls
  }

  /**
   * Set window level (macOS)
   */
  async setWindowLevel(level: number): Promise<void> {
    await this._call('setWindowLevel', { level })
  }

  /**
   * Enable/disable window shadow (macOS)
   */
  async setHasShadow(hasShadow: boolean): Promise<void> {
    await this._call('setHasShadow', { hasShadow })
  }

  /**
   * Configure or remove the native `NSToolbar` and `NSWindow.toolbarStyle` (macOS).
   */
  async setToolbar(options: WindowToolbarOptions): Promise<void> {
    const payload = options === null
      ? { toolbar: null }
      : typeof options === 'string'
        ? { toolbarStyle: options }
        : options
    await this._call('setToolbar', payload as Record<string, unknown>)
  }

  /**
   * Programmatically select a selectable toolbar item by id, or clear selection with `null` (macOS).
   */
  async setToolbarSelectedItem(itemId: string | null): Promise<boolean> {
    const result = await this._call<{ selected?: boolean } | boolean>('setToolbarSelectedItem', { itemId })
    return typeof result === 'boolean' ? result : Boolean(result?.selected)
  }

  /**
   * Subscribe to native `NSToolbar` item selections for this window (macOS).
   */
  onToolbarSelect(handler: (_event: WindowToolbarSelectEvent) => void): () => void {
    if (
      typeof globalThis.window === 'undefined'
      || typeof globalThis.window.addEventListener !== 'function'
    ) {
      return () => {}
    }
    const domHandler = ((event: CustomEvent<WindowToolbarSelectEvent>) => {
      const detail = event.detail
      if (!detail) return
      if (!detail.window || detail.window === this._id) {
        handler(detail)
      }
    }) as EventListener
    this._toolbarListeners.add(domHandler)
    globalThis.window.addEventListener('craft:toolbar:select', domHandler)
    return () => {
      this._toolbarListeners.delete(domHandler)
      if (typeof globalThis.window !== 'undefined' && typeof globalThis.window.removeEventListener === 'function') {
        globalThis.window.removeEventListener('craft:toolbar:select', domHandler)
      }
    }
  }

  /**
   * Present a native macOS `NSPopover` anchored to a viewport rect or rendered control (`#677`).
   */
  async showPopover(options: WindowPopoverOptions): Promise<{ id: string, shown: boolean }> {
    const result = await this._call<{ id?: string, shown?: boolean }>('showPopover', options as Record<string, unknown>)
    return {
      id: result?.id ?? options.id ?? 'default',
      shown: result?.shown !== false,
    }
  }

  /**
   * Close a native `NSPopover` by id, or all popovers anchored to this window when omitted (`#677`).
   */
  async closePopover(id?: string | null): Promise<boolean> {
    const result = await this._call<{ closed?: boolean } | boolean>('closePopover', { id: id ?? null })
    return typeof result === 'boolean' ? result : Boolean(result?.closed)
  }

  private _subscribePopoverEvent(eventName: 'craft:popover:open' | 'craft:popover:close', handler: (_event: WindowPopoverEvent) => void): () => void {
    if (
      typeof globalThis.window === 'undefined'
      || typeof globalThis.window.addEventListener !== 'function'
    ) {
      return () => {}
    }
    const domHandler = ((event: CustomEvent<WindowPopoverEvent>) => {
      const detail = event.detail
      if (!detail) return
      if (!detail.window || detail.window === this._id) {
        handler(detail)
      }
    }) as EventListener
    const entry = { eventName, handler: domHandler }
    this._popoverListeners.add(entry)
    globalThis.window.addEventListener(eventName, domHandler)
    return () => {
      this._popoverListeners.delete(entry)
      if (typeof globalThis.window !== 'undefined' && typeof globalThis.window.removeEventListener === 'function') {
        globalThis.window.removeEventListener(eventName, domHandler)
      }
    }
  }

  /**
   * Subscribe to native `NSPopover` open events for this window (`#677`).
   */
  onPopoverOpen(handler: (_event: WindowPopoverEvent) => void): () => void {
    return this._subscribePopoverEvent('craft:popover:open', handler)
  }

  /**
   * Subscribe to native `NSPopover` close events for this window (`#677`).
   */
  onPopoverClose(handler: (_event: WindowPopoverEvent) => void): () => void {
    return this._subscribePopoverEvent('craft:popover:close', handler)
  }

  // ==========================================================================
  // Windows Specific
  // ==========================================================================

  /** Reserved for Windows 11 material support; current desktop hosts reject this action. */
  async setBackgroundMaterial(material: WindowCreateOptions['backgroundMaterial']): Promise<void> {
    await this._call('setBackgroundMaterial', { material })
  }

  /**
   * Flash window in taskbar (Windows)
   */
  async flashFrame(flash: boolean): Promise<void> {
    await this._call('flashFrame', { flash })
  }

  /** Reserved for Windows taskbar overlay support; current desktop hosts reject this action. */
  async setOverlayIcon(icon: string | null, description?: string): Promise<void> {
    await this._call('setOverlayIcon', { icon, description })
  }

  // ==========================================================================
  // Content
  // ==========================================================================

  /**
   * Load HTML content
   */
  async loadHTML(html: string): Promise<void> {
    await this._call('loadHTML', { html })
  }

  /**
   * Load URL
   */
  async loadURL(url: string): Promise<void> {
    await this._call('loadURL', { url })
  }

  /**
   * Reload content
   */
  async reload(): Promise<void> {
    await this._call('reload')
  }

  /**
   * Execute JavaScript in window
   */
  async executeJavaScript<T = unknown>(code: string): Promise<T> {
    return this._call('executeJavaScript', { code })
  }

  // ==========================================================================
  // Helper Methods
  // ==========================================================================

  private async _call<T = void>(action: string, data?: Record<string, any>): Promise<T> {
    if (isDesktopWebViewHost()) {
      const injected = getInjectedWindowBridge()
      if (!injected?._call) {
        throw new Error('Craft window bridge is unavailable')
      }
      return injected._call<T>(action, data, this._id)
    }

    // Fallback to unified bridge invoker.
    return invokeBridge<T>(`window.${action}`, { windowId: this._id, ...data })
  }
}

// ============================================================================
// Window Manager
// ============================================================================

/**
 * Window manager for creating and managing multiple windows
 */
class WindowManager {
  private _windows: Map<string, Window> = new Map()
  private _currentWindow: Window | null = null
  private _idCounter: number = 0

  /**
   * Get current window (the window this code is running in), initialized lazily
   * on first access so importing `api/window` attaches zero DOM listeners.
   */
  get current(): Window {
    if (!this._currentWindow) {
      this._currentWindow = new Window('main')
      this._windows.set('main', this._currentWindow)
    }
    return this._currentWindow
  }

  /**
   * Get all windows
   */
  get all(): Window[] {
    return Array.from(this._windows.values())
  }

  /**
   * Get window by ID
   */
  get(id: string): Window | undefined {
    return this._windows.get(id)
  }

  /**
   * Permanently remove a named persistent webview profile (macOS 14+, Linux,
   * and Windows). Destroy every window using it before calling, including
   * closed windows retained for reopening. The default app store is outside
   * this API.
   */
  async removeDataStore(name: string): Promise<void> {
    const injected = isDesktopWebViewHost() ? getInjectedWindowBridge() : undefined
    if (!injected?.removeDataStore)
      throw new Error('This Craft runtime does not support removing named webview data stores')
    await injected.removeDataStore(name)
  }

  /**
   * Create a new window
   */
  async create(options: WindowCreateOptions = {}): Promise<Window> {
    // A caller-supplied name wins, and asking for the same one twice returns
    // the same `Window` — the host brings the existing window forward rather
    // than opening a twin, so handing back a second wrapper for it would be a
    // lie about how many windows there are.
    const id = options.id || `window_${++this._idCounter}_${Date.now()}`
    if (id === CURRENT_WINDOW_ID) {
      throw new Error(`Window id "${CURRENT_WINDOW_ID}" is reserved for the current window`)
    }
    const existing = this._windows.get(id)

    if (isDesktopWebViewHost()) {
      const injected = getInjectedWindowBridge()
      if (options.untrustedContent) {
        if (!injected?.openExternal)
          throw new Error('This Craft runtime does not support external webview sessions')
        await injected.openExternal({ ...options, id })
      }
      else if (injected?.open) {
        await injected.open({ ...options, id })
      }
      else {
        throw new Error('Craft window bridge is unavailable')
      }
    }
    else {
      if (options.untrustedContent) throw new Error('External webview sessions require the Craft desktop runtime')
      await invokeBridge('window.create', { ...options, id })
    }

    if (existing) {
      // The host either brings a closed native window forward or creates a
      // fresh one after destroy. The stable ID still denotes one SDK handle,
      // so revive its state and DOM subscriptions in both cases.
      const retained = existing as unknown as { _markOpen(): void }
      retained._markOpen()
      return existing
    }

    const win = new Window(id)
    this._windows.set(id, win)

    return win
  }

  /**
   * Get focused window
   */
  async getFocused(): Promise<Window | null> {
    if (isDesktopWebViewHost()) {
      const injected = getInjectedWindowBridge()
      if (!injected?._call) {
        throw new Error('Craft window bridge is unavailable')
      }
      const id = await injected._call<string | null>('getFocused', undefined, 'main')
      return id ? this._windows.get(id) || null : null
    }

    const id = await invokeBridge<string | null>('window.getFocused')
    return id ? this._windows.get(id) || null : null
  }

  // ==========================================================================
  // Convenience methods for current window
  // ==========================================================================

  /** Show current window */
  show = (): Promise<void> => this.current.show()

  /** Hide current window */
  hide = (): Promise<void> => this.current.hide()

  /** Toggle current window visibility */
  toggle = (): Promise<void> => this.current.toggle()

  /** Minimize current window */
  minimize = (): Promise<void> => this.current.minimize()

  /** Maximize current window */
  maximize = (): Promise<void> => this.current.maximize()

  /** Close current window */
  close = (): Promise<void> => this.current.close()

  /** Focus current window */
  focus = (): Promise<void> => this.current.focus()

  /** Center current window */
  center = (): Promise<void> => this.current.center()

  /** Set current window fullscreen */
  setFullscreen = (fullscreen?: boolean): Promise<void> => this.current.setFullscreen(fullscreen)

  /** Toggle current window fullscreen */
  toggleFullscreen = (): Promise<void> => this.current.toggleFullscreen()

  /** Set current window title */
  setTitle = (title: string): Promise<void> => this.current.setTitle(title)

  /** Set current window size (supports animated top-anchored options object or positional args) */
  setSize: {
    (_options: WindowSizeOptions): Promise<void>
    (_width: number, _height: number, _animate?: boolean, _anchor?: WindowResizeAnchor): Promise<void>
  } = (
    widthOrOptions: number | WindowSizeOptions,
    height?: number,
    animate?: boolean,
    anchor?: WindowResizeAnchor,
  ): Promise<void> =>
    typeof widthOrOptions === 'object' && widthOrOptions !== null
      ? this.current.setSize(widthOrOptions)
      : this.current.setSize(widthOrOptions, height!, animate, anchor)

  /** Set current window position */
  setPosition = (x: number, y: number, animate?: boolean): Promise<void> => this.current.setPosition(x, y, animate)

  /** Move current window by a relative screen delta */
  moveBy = (dx: number, dy: number): Promise<void> => this.current.moveBy(dx, dy)

  /** Set current window bounds */
  setBounds = (bounds: Partial<WindowBounds>, animate?: boolean): Promise<void> => this.current.setBounds(bounds, animate)

  /** Set current window always on top */
  setAlwaysOnTop = (alwaysOnTop: boolean): Promise<void> => this.current.setAlwaysOnTop(alwaysOnTop)

  /** Set whether pointer events pass through the current window (click-through overlay) */
  setIgnoresMouseEvents = (ignoresMouseEvents: boolean): Promise<void> => this.current.setIgnoresMouseEvents(ignoresMouseEvents)

  /** Set current window opacity */
  setOpacity = (opacity: number): Promise<void> => this.current.setOpacity(opacity)

  /** Set current window background color */
  setBackgroundColor = (color: string): Promise<void> => this.current.setBackgroundColor(color)

  /** Set current window vibrancy (macOS) */
  setVibrancy = (vibrancy: WindowCreateOptions['vibrancy'] | null): Promise<void> => this.current.setVibrancy(vibrancy)

  /** Pin the current window to light or dark, or follow the OS (macOS) */
  setAppearance = (appearance: 'light' | 'dark' | 'system'): Promise<void> => this.current.setAppearance(appearance)

  /** Configure or remove the current window's native `NSToolbar` (macOS) */
  setToolbar = (options: WindowToolbarOptions): Promise<void> => this.current.setToolbar(options)

  /** Select a toolbar item on the current window (macOS) */
  setToolbarSelectedItem = (itemId: string | null): Promise<boolean> => this.current.setToolbarSelectedItem(itemId)

  /** Subscribe to native toolbar item selections on the current window (macOS) */
  onToolbarSelect = (handler: (_event: WindowToolbarSelectEvent) => void): (() => void) => this.current.onToolbarSelect(handler)

  /** Present a native `NSPopover` on the current window (macOS) */
  showPopover = (options: WindowPopoverOptions): Promise<{ id: string, shown: boolean }> => this.current.showPopover(options)

  /** Close a native `NSPopover` on the current window (macOS) */
  closePopover = (id?: string | null): Promise<boolean> => this.current.closePopover(id)

  /** Subscribe to native `NSPopover` open events on the current window (macOS) */
  onPopoverOpen = (handler: (_event: WindowPopoverEvent) => void): (() => void) => this.current.onPopoverOpen(handler)

  /** Subscribe to native `NSPopover` close events on the current window (macOS) */
  onPopoverClose = (handler: (_event: WindowPopoverEvent) => void): (() => void) => this.current.onPopoverClose(handler)

  /** Set current window resizable */
  setResizable = (resizable: boolean): Promise<void> => this.current.setResizable(resizable)

  /** Start moving current window from a native pointer event */
  startDrag = (): Promise<void> => this.current.startDrag()

  /** Get current window state */
  getState = (): Promise<WindowState> => this.current.getState()

  /** Register event handler on current window */
  on = <T extends WindowEventType>(event: T, handler: WindowEventHandler<T>): (() => void) => this.current.on(event, handler)

  /** Register one-time event handler on current window */
  once = <T extends WindowEventType>(event: T, handler: WindowEventHandler<T>): (() => void) => this.current.once(event, handler)
}

// ============================================================================
// Exports
// ============================================================================

/**
 * Global window manager instance
 */
export const windowManager: WindowManager = /*#__PURE__*/ new WindowManager()

/**
 * Alias for convenience - manage the current window and child windows.
 */
export const win: WindowManager = windowManager

/**
 * Documentation-friendly alias for the window manager.
 */
export const window: WindowManager = windowManager

/**
 * Create a new native window.
 */
export function createWindow(_options?: WindowCreateOptions): Promise<Window>
export function createWindow(_html: string, _options?: WindowCreateOptions): Promise<Window>
export function createWindow(
  htmlOrOptions: string | WindowCreateOptions = {},
  options: WindowCreateOptions = {},
): Promise<Window> {
  const windowOptions = typeof htmlOrOptions === 'string'
    ? { ...options, html: htmlOrOptions }
    : htmlOrOptions

  return windowManager.create(windowOptions)
}

export default windowManager
