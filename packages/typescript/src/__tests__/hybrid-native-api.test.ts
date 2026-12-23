import { afterEach, describe, expect, it } from 'bun:test'
import { menu, popupMenu } from '../api/menu.js'
import {
  closeNativeSettings,
  onNativeSettingsChange,
  onNativeSettingsClose,
  openNativeSettings,
  settings,
  updateNativeSettings,
  type NativeSettingsChangeEvent,
  type NativeSettingsCloseEvent,
  type NativeSettingsOptions,
} from '../api/prefs.js'

const origWindow = (globalThis as any).window
const origCustomEvent = (globalThis as any).CustomEvent

function installMockWindow(craft?: Record<string, unknown>) {
  const listeners = new Map<string, Set<(ev: Event) => void>>()
  const mockWin: Record<string, unknown> = {
    craft,
    addEventListener(type: string, cb: (ev: Event) => void) {
      let set = listeners.get(type)
      if (!set) {
        set = new Set()
        listeners.set(type, set)
      }
      set.add(cb)
    },
    removeEventListener(type: string, cb: (ev: Event) => void) {
      listeners.get(type)?.delete(cb)
    },
    dispatchEvent(event: Event) {
      for (const cb of listeners.get(event.type) ?? []) {
        cb(event)
      }
      return true
    },
  }
  ;(globalThis as any).window = mockWin
  return { mockWin, listeners }
}

afterEach(() => {
  if (origWindow === undefined) delete (globalThis as any).window
  else (globalThis as any).window = origWindow
  if (origCustomEvent === undefined) delete (globalThis as any).CustomEvent
  else (globalThis as any).CustomEvent = origCustomEvent
})

describe('hybrid native macOS Settings & Popup Menu SDK APIs (#679)', () => {
  it('delegates settings.openNative, updateNative, closeNative, onChange, and onClose to window.craft.settings', async () => {
    const calls: Array<{ fn: string; args: unknown[] }> = []
    const hooks: {
      changeCb: ((e: NativeSettingsChangeEvent) => void) | null
      closeCb: ((e: NativeSettingsCloseEvent) => void) | null
    } = { changeCb: null, closeCb: null }

    installMockWindow({
      settings: {
        openNative: async (opts: NativeSettingsOptions) => {
          calls.push({ fn: 'openNative', args: [opts] })
          return { name: opts.name ?? 'prefs', pane: opts.selectedPane ?? 'general', opened: true }
        },
        updateNative: async (opts: { name?: string; selectedPane?: string }) => {
          calls.push({ fn: 'updateNative', args: [opts] })
          return { updated: true }
        },
        closeNative: async (name?: string | null) => {
          calls.push({ fn: 'closeNative', args: [name] })
          return { closed: true }
        },
        onChange: (cb: (e: NativeSettingsChangeEvent) => void) => {
          hooks.changeCb = cb
          return () => { hooks.changeCb = null }
        },
        onClose: (cb: (e: NativeSettingsCloseEvent) => void) => {
          hooks.closeCb = cb
          return () => { hooks.closeCb = null }
        },
      },
    })

    const opened = await settings.openNative({
      name: 'preferences',
      title: 'Settings',
      style: 'preference',
      selectedPane: 'general',
      panes: [
        {
          id: 'general',
          title: 'General',
          symbol: 'gearshape',
          fields: [{ key: 'launchAtLogin', prefKey: 'launchAtLogin', kind: 'switch', label: 'Launch at Login', value: true }],
        },
      ],
    })
    expect(opened).toEqual({ name: 'preferences', pane: 'general', opened: true })

    const updated = await updateNativeSettings({ name: 'preferences', selectedPane: 'appearance' })
    expect(updated).toEqual({ updated: true })

    const closed = await closeNativeSettings('preferences')
    expect(closed).toEqual({ closed: true })

    const changes: NativeSettingsChangeEvent[] = []
    const closes: NativeSettingsCloseEvent[] = []
    const offChange = settings.onChange(ev => changes.push(ev))
    const offClose = onNativeSettingsClose(ev => closes.push(ev))

    hooks.changeCb?.({ window: 'preferences', pane: 'general', key: 'launchAtLogin', prefKey: 'launchAtLogin', value: false })
    hooks.closeCb?.({ window: 'preferences' })

    expect(changes).toEqual([{ window: 'preferences', pane: 'general', key: 'launchAtLogin', prefKey: 'launchAtLogin', value: false }])
    expect(closes).toEqual([{ window: 'preferences' }])

    offChange()
    offClose()
    expect(hooks.changeCb).toBeNull()
    expect(hooks.closeCb).toBeNull()
    expect(calls.map(c => c.fn)).toEqual(['openNative', 'updateNative', 'closeNative'])
    expect(settings.openNative).toBe(openNativeSettings)
    expect(settings.onChange).toBe(onNativeSettingsChange)
  })

  it('subscribes to DOM craft:settings:change and craft:settings:close events when native hooks are absent', () => {
    const { mockWin } = installMockWindow({})
    const changes: NativeSettingsChangeEvent[] = []
    const closes: NativeSettingsCloseEvent[] = []

    const offChange = onNativeSettingsChange(ev => changes.push(ev))
    const offClose = onNativeSettingsClose(ev => closes.push(ev))

    ;(mockWin.dispatchEvent as (e: Event) => boolean)(new CustomEvent('craft:settings:change', {
      detail: { window: 'prefs', pane: 'appearance', key: 'theme', value: 'dark' },
    }))
    ;(mockWin.dispatchEvent as (e: Event) => boolean)(new CustomEvent('craft:settings:close', {
      detail: { window: 'prefs' },
    }))

    expect(changes).toEqual([{ window: 'prefs', pane: 'appearance', key: 'theme', value: 'dark' }])
    expect(closes).toEqual([{ window: 'prefs' }])

    offChange()
    offClose()
  })

  it('short-circuits empty popupMenu items and forwards symbol, minWidth, and submenus to window.craft.menu.popup', async () => {
    const seen: unknown[] = []
    installMockWindow({
      menu: {
        popup: async (opts: unknown) => {
          seen.push(opts)
          return 'system'
        },
      },
    })

    expect(await popupMenu({ items: [] })).toBeNull()
    expect(seen).toHaveLength(0)

    const chosen = await menu.popup({
      positioning: 'popup',
      minWidth: 180,
      selectedId: 'dark',
      items: [
        { id: 'dark', label: 'Dark', symbol: 'moon' },
        { separator: true },
        {
          id: 'more',
          label: 'More',
          submenu: [{ id: 'system', label: 'Match System', symbol: 'laptopcomputer' }],
        },
      ],
    })
    expect(chosen).toBe('system')
    expect(seen).toHaveLength(1)
  })
})
