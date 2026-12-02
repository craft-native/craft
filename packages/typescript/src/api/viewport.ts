/**
 * Craft Adaptive Viewport, Safe-Area & Virtual Keyboard API
 *
 * Build one JS/TS app that feels truly native on phones, tablets (iPadOS /
 * Android tablets / foldables), and desktop windows (macOS / Windows / Linux).
 *
 * Tracks live dimensions, Apple/Material-aligned size classes (`compact`,
 * `regular`, `expanded`), device form factor (`phone`, `tablet`, `desktop`),
 * CSS safe-area & Craft native chrome insets (`--craft-tab-bar-height`,
 * `--craft-floating-actions-height`, `window.craft.windowControls`), and
 * virtual keyboard height — coalesced via `requestAnimationFrame` so resize
 * and keyboard animations never cause layout thrashing.
 *
 * @module craft-native/api/viewport
 */

import { getHostPlatform } from './runtime.js'

/**
 * Adaptive device form factor.
 */
export type FormFactor = 'phone' | 'tablet' | 'desktop'

/**
 * Horizontal window size class (aligned with iPadOS & Material 3 WindowSizeClass):
 * - `compact`: `< 600px` (phones in portrait, narrow split-screen panes)
 * - `regular`: `600px – 1023px` (tablets, foldables unfolded, small desktop windows)
 * - `expanded`: `>= 1024px` (large tablets in landscape, desktop windows)
 */
export type SizeClass = 'compact' | 'regular' | 'expanded'

/**
 * Viewport orientation.
 */
export type Orientation = 'portrait' | 'landscape'

/**
 * Safe-area edge insets in CSS pixels.
 */
export interface SafeAreaInsets {
  top: number
  right: number
  bottom: number
  left: number
}

/**
 * Virtual keyboard visibility and height in CSS pixels.
 */
export interface KeyboardMetrics {
  visible: boolean
  height: number
}

/**
 * Desktop traffic-light / window-button geometry reported by `window.craft.windowControls`.
 */
export interface WindowControlsMetrics {
  side: 'left' | 'right' | 'none'
  width: number
  height: number
}

/**
 * Complete adaptive viewport snapshot.
 */
export interface ViewportMetrics {
  width: number
  height: number
  scale: number
  formFactor: FormFactor
  sizeClass: SizeClass
  orientation: Orientation
  isTouch: boolean
  safeArea: SafeAreaInsets
  tabBarHeight: number
  floatingActionsHeight: number
  keyboardHeight: number
  isKeyboardVisible: boolean
  windowControls: WindowControlsMetrics | null
}

/**
 * Map of form-factor specific values for {@link selectByFormFactor}.
 */
export interface FormFactorMap<T> {
  phone?: T
  tablet?: T
  desktop?: T
  default?: T
}

/**
 * Map of size-class specific values for {@link matchSizeClass}.
 */
export interface SizeClassMap<T> {
  compact?: T
  regular?: T
  expanded?: T
  default?: T
}

function getRootComputedStyle(): CSSStyleDeclaration | null {
  if (typeof window === 'undefined' || typeof document === 'undefined' || typeof window.getComputedStyle !== 'function') {
    return null
  }
  try {
    return window.getComputedStyle(document.documentElement)
  }
  catch {
    return null
  }
}

function readCssPx(varName: string, style: CSSStyleDeclaration | null): number {
  if (!style) return 0
  try {
    const raw = style.getPropertyValue(varName).trim()
    const parsed = Number.parseFloat(raw)
    return Number.isFinite(parsed) && parsed > 0 ? parsed : 0
  }
  catch {
    return 0
  }
}

function detectTouch(): boolean {
  if (typeof window === 'undefined') return false
  if (typeof window.matchMedia === 'function') {
    try {
      if (window.matchMedia('(pointer: coarse)').matches) return true
    }
    catch {
      // Ignore matchMedia errors in synthetic test environments
    }
  }
  if (typeof navigator !== 'undefined' && typeof navigator.maxTouchPoints === 'number') {
    return navigator.maxTouchPoints > 0
  }
  return false
}

/**
 * Compute horizontal size class from logical width in CSS pixels.
 */
export function classifySizeClass(width: number): SizeClass {
  if (width < 600) return 'compact'
  if (width < 1024) return 'regular'
  return 'expanded'
}

/**
 * Compute adaptive form factor from host platform, viewport width, and touch capability.
 */
export function detectFormFactor(width: number, height: number, isTouch: boolean): FormFactor {
  const host = getHostPlatform()
  if (host === 'macos' || host === 'windows' || host === 'linux') {
    return 'desktop'
  }
  const minEdge = Math.min(width, height)
  if (host === 'ios' || host === 'android') {
    return minEdge >= 600 ? 'tablet' : 'phone'
  }
  if (isTouch) {
    return minEdge >= 600 ? 'tablet' : 'phone'
  }
  if (width < 600) return 'phone'
  if (width < 1024) return 'tablet'
  return 'desktop'
}

function readWindowControls(): WindowControlsMetrics | null {
  if (typeof window === 'undefined') return null
  const controls = (window as any).craft?.windowControls
  if (!controls || typeof controls !== 'object') return null
  const side = controls.side === 'left' || controls.side === 'right' || controls.side === 'none'
    ? controls.side
    : 'none'
  return {
    side,
    width: typeof controls.width === 'number' ? controls.width : 0,
    height: typeof controls.height === 'number' ? controls.height : 0,
  }
}

function readKeyboardHeight(layoutHeight: number, style: CSSStyleDeclaration | null): number {
  if (typeof window === 'undefined') return 0
  const vv = (window as unknown as { visualViewport?: { height?: number; offsetTop?: number } }).visualViewport
  if (vv && typeof vv.height === 'number' && layoutHeight > 0) {
    const delta = Math.round(layoutHeight - vv.height - (vv.offsetTop ?? 0))
    // Ignore sub-100px browser chrome bars; virtual keyboards are >= 100px tall.
    if (delta >= 100) return delta
  }
  const cssHeight = readCssPx('--craft-keyboard-height', style)
  return cssHeight > 0 ? cssHeight : 0
}

/**
 * Read a live snapshot of viewport dimensions, adaptive form factor, size
 * class, safe areas, native tab-bar height, and virtual keyboard height.
 */
export function getViewportMetrics(): ViewportMetrics {
  const width = typeof window !== 'undefined' && typeof window.innerWidth === 'number' ? window.innerWidth : 1024
  const height = typeof window !== 'undefined' && typeof window.innerHeight === 'number' ? window.innerHeight : 768
  const scale = typeof window !== 'undefined' && typeof window.devicePixelRatio === 'number' ? window.devicePixelRatio : 1
  const isTouch = detectTouch()
  const style = getRootComputedStyle()
  const keyboardHeight = readKeyboardHeight(height, style)

  return {
    width,
    height,
    scale,
    formFactor: detectFormFactor(width, height, isTouch),
    sizeClass: classifySizeClass(width),
    orientation: width >= height ? 'landscape' : 'portrait',
    isTouch,
    safeArea: {
      top: readCssPx('--craft-safe-area-top', style),
      right: readCssPx('--craft-safe-area-right', style),
      bottom: readCssPx('--craft-safe-area-bottom', style),
      left: readCssPx('--craft-safe-area-left', style),
    },
    tabBarHeight: readCssPx('--craft-tab-bar-height', style),
    floatingActionsHeight: readCssPx('--craft-floating-actions-height', style),
    keyboardHeight,
    isKeyboardVisible: keyboardHeight > 0,
    windowControls: readWindowControls(),
  }
}

/**
 * Subscribe to viewport, orientation, safe-area, and keyboard changes.
 * Rapid bursts are coalesced to at most one callback per animation frame.
 * Returns an unsubscribe function.
 */
export function onViewportChange(callback: (metrics: ViewportMetrics) => void): () => void {
  if (typeof window === 'undefined') return () => {}

  let scheduled = false
  let rafId: number | null = null
  let timeoutId: ReturnType<typeof setTimeout> | null = null
  let active = true

  const notify = (): void => {
    scheduled = false
    rafId = null
    timeoutId = null
    if (!active) return
    callback(getViewportMetrics())
  }

  const schedule = (): void => {
    if (scheduled || !active) return
    scheduled = true
    if (typeof requestAnimationFrame === 'function') {
      rafId = requestAnimationFrame(notify)
    }
    else {
      timeoutId = setTimeout(notify, 16)
    }
  }

  window.addEventListener('resize', schedule)
  window.addEventListener('orientationchange', schedule)
  window.addEventListener('craft:window:resize', schedule)
  window.addEventListener('craft:keyboard:change', schedule)

  const vv = (window as unknown as { visualViewport?: EventTarget }).visualViewport
  vv?.addEventListener('resize', schedule)
  vv?.addEventListener('scroll', schedule)

  return () => {
    active = false
    if (rafId !== null && typeof cancelAnimationFrame === 'function') cancelAnimationFrame(rafId)
    if (timeoutId !== null) clearTimeout(timeoutId)
    window.removeEventListener('resize', schedule)
    window.removeEventListener('orientationchange', schedule)
    window.removeEventListener('craft:window:resize', schedule)
    window.removeEventListener('craft:keyboard:change', schedule)
    vv?.removeEventListener('resize', schedule)
    vv?.removeEventListener('scroll', schedule)
  }
}

/**
 * Subscribe specifically to virtual keyboard visibility and height transitions
 * on phones and tablets. Deduplicates unchanged keyboard states.
 */
export function onKeyboardChange(callback: (keyboard: KeyboardMetrics) => void): () => void {
  const initial = getViewportMetrics()
  let lastVisible = initial.isKeyboardVisible
  let lastHeight = initial.keyboardHeight

  return onViewportChange((metrics) => {
    if (metrics.isKeyboardVisible !== lastVisible || metrics.keyboardHeight !== lastHeight) {
      lastVisible = metrics.isKeyboardVisible
      lastHeight = metrics.keyboardHeight
      callback({ visible: metrics.isKeyboardVisible, height: metrics.keyboardHeight })
    }
  })
}

/**
 * Pick a value based on the current device form factor (`phone`, `tablet`,
 * or `desktop`), falling back cleanly to `default`.
 */
export function selectByFormFactor<T>(map: FormFactorMap<T>, metrics: ViewportMetrics = getViewportMetrics()): T | undefined {
  if (map[metrics.formFactor] !== undefined) return map[metrics.formFactor]
  if (metrics.formFactor === 'tablet' && map.desktop !== undefined) return map.desktop
  return map.default
}

/**
 * Pick a value based on the current horizontal size class (`compact`,
 * `regular`, or `expanded`), falling back cleanly to `default`.
 */
export function matchSizeClass<T>(map: SizeClassMap<T>, metrics: ViewportMetrics = getViewportMetrics()): T | undefined {
  if (map[metrics.sizeClass] !== undefined) return map[metrics.sizeClass]
  return map.default
}

export interface ViewportAPI {
  getMetrics: typeof getViewportMetrics
  onChange: typeof onViewportChange
  onKeyboard: typeof onKeyboardChange
  select: typeof selectByFormFactor
  matchSizeClass: typeof matchSizeClass
  classifySizeClass: typeof classifySizeClass
  detectFormFactor: typeof detectFormFactor
}

export const viewport: ViewportAPI = {
  getMetrics: getViewportMetrics,
  onChange: onViewportChange,
  onKeyboard: onKeyboardChange,
  select: selectByFormFactor,
  matchSizeClass,
  classifySizeClass,
  detectFormFactor,
}

export default viewport
