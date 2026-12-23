import { describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const bridgePath = resolve(import.meta.dir, '../../../zig/src/js/craft-bridge.js')
const bridgeSource = readFileSync(bridgePath, 'utf8')

function loadBridgeInSandbox() {
  const listeners = new Map<string, Set<(...args: any[]) => void>>()
  const posted: any[] = []

  const win: Record<string, any> = {
    webkit: {
      messageHandlers: {
        craft: {
          postMessage(msg: any) {
            posted.push(msg)
          },
        },
      },
    },
    addEventListener(type: string, fn: (...args: any[]) => void) {
      let set = listeners.get(type)
      if (!set) {
        set = new Set()
        listeners.set(type, set)
      }
      set.add(fn)
    },
    removeEventListener(type: string, fn: (...args: any[]) => void) {
      listeners.get(type)?.delete(fn)
    },
    dispatchEvent(evt: { type: string, detail?: any }) {
      const set = listeners.get(evt.type)
      if (!set)
        return true
      for (const fn of [...set])
        fn(evt)
      return true
    },
    CustomEvent: class MockCustomEvent {
      type: string
      detail: any
      constructor(type: string, init?: { detail?: any }) {
        this.type = type
        this.detail = init?.detail
      }
    },
  }

  const doc = {
    readyState: 'complete',
    addEventListener() {},
  }

  // eslint-disable-next-line no-new-func
  const run = new Function('window', 'document', 'CustomEvent', bridgeSource)
  run(win, doc, win.CustomEvent)

  return { window: win, posted, listeners }
}

describe('craft-bridge.js', () => {
  it('does not attach stray menubarCollapse destroy methods to notifications or location', () => {
    const { window, posted } = loadBridgeInSandbox()

    expect(window.craft.notifications.destroy).toBeUndefined()
    expect(window.craft.location.destroy).toBeUndefined()
    expect(typeof window.craft.menubar.destroy).toBe('function')

    window.craft.menubar.destroy()
    expect(posted.some(m => m.t === 'menubarCollapse' && m.a === 'destroy')).toBe(true)
  })

  it('detaches the exact error and unhandledrejection listeners in crashReporter.attachGlobalHandlers', () => {
    const { window, posted, listeners } = loadBridgeInSandbox()

    const detach = window.craft.crashReporter.attachGlobalHandlers()
    expect(listeners.get('error')?.size).toBe(1)
    expect(listeners.get('unhandledrejection')?.size).toBe(1)

    window.dispatchEvent({
      type: 'error',
      message: 'boom',
      filename: 'app.js',
      lineno: 10,
      colno: 2,
      error: new Error('boom'),
    })
    const reportsBeforeDetach = posted.filter(m => m.t === 'crashReporter' && m.a === 'report')
    expect(reportsBeforeDetach.length).toBe(1)
    window.__craftBridgeResult('report', {}, reportsBeforeDetach[0].i)

    detach()
    expect(listeners.get('error')?.size).toBe(0)
    expect(listeners.get('unhandledrejection')?.size).toBe(0)

    window.dispatchEvent({
      type: 'error',
      message: 'after detach',
      filename: 'app.js',
      lineno: 20,
      colno: 1,
      error: new Error('after detach'),
    })
    const reportsAfterDetach = posted.filter(m => m.t === 'crashReporter' && m.a === 'report')
    expect(reportsAfterDetach.length).toBe(1)
  })

  it('contains automatic reporting failures while surfacing failures to explicit report callers', async () => {
    const { window, posted, listeners } = loadBridgeInSandbox()
    window.__craftBridgeRequestTimeoutMs = 5
    const detach = window.craft.crashReporter.attachGlobalHandlers()
    try {
      const onRejection = [...listeners.get('unhandledrejection')!][0]!
      await expect(onRejection({ reason: new Error('application rejection') })).resolves.toBeUndefined()
      const onError = [...listeners.get('error')!][0]!
      await expect(onError({ message: 'application error', filename: 'app.js', lineno: 1, colno: 1 })).resolves.toBeUndefined()
      await expect(window.craft.crashReporter.report(new Error('manual report'))).rejects.toThrow('craft bridge timed out')
      const reports = posted.filter(m => m.t === 'crashReporter' && m.a === 'report')
      expect(reports.map(m => JSON.parse(m.d).message)).toEqual(['application rejection', 'application error', 'manual report'])
    }
    finally { detach() }
  })

  it('does not reap interactive biometric, printing, share, or context-menu prompts after the default timeout', async () => {
    const { window, posted } = loadBridgeInSandbox()
    window.__craftBridgeRequestTimeoutMs = 10

    let biometricTimedOut = false
    const bioPromise = window.craft.biometric.evaluate('Confirm delete').catch(() => { biometricTimedOut = true })

    let printTimedOut = false
    const printPromise = window.craft.printing.print().catch(() => { printTimedOut = true })

    await new Promise(resolve => setTimeout(resolve, 35))
    expect(biometricTimedOut).toBe(false)
    expect(printTimedOut).toBe(false)

    // Resolve both manually to clean up pending entries
    const bioMsg = posted.find(m => m.t === 'biometric')
    const printMsg = posted.find(m => m.t === 'printing')
    expect(bioMsg).toBeDefined()
    expect(printMsg).toBeDefined()
    window.__craftBridgeResult(bioMsg.a, { success: true }, bioMsg.i)
    window.__craftBridgeResult(printMsg.a, { ok: true }, printMsg.i)
    await Promise.all([bioPromise, printPromise])
  })

  it('exposes craft.window.onReopen and delivers craft:window:reopen events', () => {
    const { window } = loadBridgeInSandbox()
    const received: any[] = []
    const off = window.craft.window.onReopen((detail: any) => received.push(detail))

    window.__craftDeliverWindowEvent('reopen', { name: 'settings', url: 'http://127.0.0.1:4000/app/settings?pane=software-update' })
    expect(received).toEqual([
      { name: 'settings', url: 'http://127.0.0.1:4000/app/settings?pane=software-update', windowId: 'main' },
    ])
    off()
  })

  it('zooms the window on double-click of a drag region unless marked data-craft-no-zoom or targeting an interactive hole', () => {
    const docListeners = new Map<string, Set<(...args: any[]) => void>>()
    const posted: any[] = []
    const win: Record<string, any> = {
      webkit: { messageHandlers: { craft: { postMessage: (m: any) => posted.push(m) } } },
      addEventListener() {},
      removeEventListener() {},
      dispatchEvent: () => true,
      CustomEvent: class { constructor(public type: string, public init?: any) {} },
    }
    const doc = {
      readyState: 'complete',
      addEventListener(type: string, fn: (...args: any[]) => void) {
        if (!docListeners.has(type)) docListeners.set(type, new Set())
        docListeners.get(type)!.add(fn)
      },
    }
    // eslint-disable-next-line no-new-func
    new Function('window', 'document', 'CustomEvent', bridgeSource)(win, doc, win.CustomEvent)

    const dbl = [...(docListeners.get('dblclick') || [])][0]!
    expect(typeof dbl).toBe('function')

    // Double-click on a titlebar drag region zooms the window
    const header = {
      hasAttribute: (name: string) => name === 'data-craft-drag-region',
      closest: (sel: string) => (sel.includes('data-craft-drag') ? header : null),
    }
    dbl({ defaultPrevented: false, target: header })
    expect(posted.filter(m => m.t === 'window' && m.a === 'maximize')).toHaveLength(1)

    // Double-click on a drag region with data-craft-no-zoom does NOT zoom
    const rail = {
      hasAttribute: (name: string) => name === 'data-craft-no-zoom',
      closest: (sel: string) => (sel.includes('data-craft-drag') ? rail : null),
    }
    dbl({ defaultPrevented: false, target: rail })
    expect(posted.filter(m => m.t === 'window' && m.a === 'maximize')).toHaveLength(1)

    // Double-click on a button inside a drag region does NOT zoom
    const btn = {
      hasAttribute: () => false,
      closest: (sel: string) => (sel.includes('button') ? btn : sel.includes('data-craft-drag') ? header : null),
    }
    dbl({ defaultPrevented: false, target: btn })
    expect(posted.filter(m => m.t === 'window' && m.a === 'maximize')).toHaveLength(1)
  })

  it('starts declarative data-craft-drag moves on WebView2 primary mousedown while keeping interactive holes clickable and leaving WebKit native monitors untouched (#587)', () => {
    const setup = (host: 'webview2' | 'webkit') => {
      const docListeners = new Map<string, Set<(...args: any[]) => void>>()
      const posted: any[] = []
      const header: Record<string, any> = {
        getBoundingClientRect: () => ({ left: 0, top: 0, width: 800, height: 48 }),
        querySelectorAll: () => [],
        closest: (sel: string) => (sel.includes('data-craft-drag') ? header : null),
      }
      const btn: Record<string, any> = {
        getBoundingClientRect: () => ({ left: 720, top: 8, width: 64, height: 32 }),
        closest: (sel: string) => (sel.includes('button') ? btn : sel.includes('data-craft-drag') ? header : null),
      }
      const noDrag: Record<string, any> = {
        closest: (sel: string) => (sel.includes('data-craft-no-drag') ? noDrag : sel.includes('data-craft-drag') ? header : null),
      }
      header.querySelectorAll = () => [btn]

      const win: Record<string, any> = {
        ...(host === 'webview2'
          ? { chrome: { webview: { postMessage: (m: any) => posted.push(m) } } }
          : { webkit: { messageHandlers: { craft: { postMessage: (m: any) => posted.push(m) } } } }),
        addEventListener() {},
        removeEventListener() {},
        dispatchEvent: () => true,
        CustomEvent: class { constructor(public type: string, public init?: any) {} },
      }
      const doc = {
        readyState: 'complete',
        documentElement: {},
        querySelectorAll: (sel: string) => (sel.includes('data-craft-drag') ? [header] : []),
        addEventListener(type: string, fn: (...args: any[]) => void) {
          if (!docListeners.has(type)) docListeners.set(type, new Set())
          docListeners.get(type)!.add(fn)
        },
      }
      // eslint-disable-next-line no-new-func
      new Function('window', 'document', 'CustomEvent', bridgeSource)(win, doc, win.CustomEvent)
      const onMouseDown = [...(docListeners.get('mousedown') || [])][0]!
      return { posted, onMouseDown, header, btn, noDrag }
    }

    // WebView2 (Windows): flushes setDragRegions before posting startDrag with viewport coords
    const winHost = setup('webview2')
    let prevented = false
    winHost.onMouseDown({
      defaultPrevented: false,
      button: 0,
      detail: 1,
      clientX: 120,
      clientY: 20,
      target: winHost.header,
      preventDefault() { prevented = true },
    })
    expect(prevented).toBe(true)
    expect(winHost.posted.map(m => m.a)).toEqual(['setDragRegions', 'startDrag'])
    expect(winHost.posted[1]).toMatchObject({ t: 'window', a: 'startDrag', d: '{"x":120,"y":20}' })

    // Interactive holes, data-craft-no-drag, non-primary buttons, double-click, and defaultPrevented do not drag
    winHost.onMouseDown({ defaultPrevented: false, button: 0, detail: 1, clientX: 740, clientY: 20, target: winHost.btn })
    winHost.onMouseDown({ defaultPrevented: false, button: 0, detail: 1, clientX: 200, clientY: 20, target: winHost.noDrag })
    winHost.onMouseDown({ defaultPrevented: false, button: 2, detail: 1, clientX: 120, clientY: 20, target: winHost.header })
    winHost.onMouseDown({ defaultPrevented: false, button: 0, detail: 2, clientX: 120, clientY: 20, target: winHost.header })
    winHost.onMouseDown({ defaultPrevented: true, button: 0, detail: 1, clientX: 120, clientY: 20, target: winHost.header })
    expect(winHost.posted.filter(m => m.a === 'startDrag')).toHaveLength(1)

    // WebKit (macOS & Linux): native mouse-down hooks own the drag, so DOM mousedown posts nothing
    const wkHost = setup('webkit')
    wkHost.onMouseDown({ defaultPrevented: false, button: 0, detail: 1, clientX: 120, clientY: 20, target: wkHost.header })
    expect(wkHost.posted.filter(m => m.a === 'startDrag')).toHaveLength(0)
  })

  it('exposes craft.menu.popup with popup positioning, selectedId checkmark, and resolves the chosen id', async () => {
    const { window, posted } = loadBridgeInSandbox()

    expect(typeof window.craft.menu.popup).toBe('function')
    const promise = window.craft.menu.popup({
      positioning: 'popup',
      x: 84,
      y: 32,
      selectedId: 'oxblood-library',
      items: [
        { id: 'merino-dark', label: 'Merino Dark' },
        { separator: true },
        { id: 'oxblood-library', label: 'Oxblood Library', icon: 'paintpalette' },
      ],
    })

    const sent = posted.filter(m => m.t === 'nativeUI' && m.a === 'showContextMenu')
    expect(sent).toHaveLength(1)
    const payload = JSON.parse(sent[0].d)
    expect(payload.positioning).toBe('popup')
    expect(payload.selectedId).toBe('oxblood-library')
    expect(payload.x).toBe(84)
    expect(payload.y).toBe(32)
    expect(payload.items).toHaveLength(3)
    expect(payload.items[0]).toMatchObject({ id: 'merino-dark', title: 'Merino Dark', checked: false, enabled: true })
    expect(payload.items[1]).toMatchObject({ type: 'separator' })
    expect(payload.items[2]).toMatchObject({ id: 'oxblood-library', title: 'Oxblood Library', checked: true, icon: 'paintpalette' })

    window.__craftBridgeResult('showContextMenu', { id: 'merino-dark', targetId: '', targetType: 'popup' }, sent[0].i)
    await expect(promise).resolves.toBe('merino-dark')

    // Dismissed menu resolves to null
    const dismissed = window.craft.menu.popup({
      positioning: 'context',
      x: 10,
      y: 20,
      items: [{ id: 'copy', label: 'Copy' }],
    })
    const sent2 = posted.filter(m => m.t === 'nativeUI' && m.a === 'showContextMenu')
    expect(sent2).toHaveLength(2)
    window.__craftBridgeResult('showContextMenu', { id: null, targetId: '', targetType: 'context' }, sent2[1].i)
    await expect(dismissed).resolves.toBeNull()

    // Supports symbol alias, minWidth, nested submenus, and omitted x/y cursor anchoring (#679)
    const cursorMenu = window.craft.menu.popup({
      positioning: 'context',
      minWidth: 220,
      items: [
        { id: 'light', label: 'Light', symbol: 'sun.max', shortcut: 'cmd+1' },
        {
          id: 'more',
          label: 'More',
          submenu: [
            { id: 'system', label: 'Match System', symbol: 'laptopcomputer', disabled: true },
          ],
        },
      ],
    })
    const sent3 = posted.filter(m => m.t === 'nativeUI' && m.a === 'showContextMenu')
    expect(sent3).toHaveLength(3)
    const payload3 = JSON.parse(sent3[2].d)
    expect(payload3.minWidth).toBe(220)
    expect(payload3.useCursorPosition).toBe(true)
    expect(payload3.items[0]).toMatchObject({ id: 'light', title: 'Light', icon: 'sun.max', shortcut: 'cmd+1' })
    expect(payload3.items[1]).toMatchObject({ id: 'more', type: 'submenu' })
    expect(payload3.items[1].submenu[0]).toMatchObject({
      id: 'system',
      title: 'Match System',
      icon: 'laptopcomputer',
      enabled: false,
    })
    window.__craftBridgeResult('showContextMenu', { id: 'light', targetId: '', targetType: 'context' }, sent3[2].i)
    await expect(cursorMenu).resolves.toBe('light')
  })
})
