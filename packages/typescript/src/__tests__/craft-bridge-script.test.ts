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
})
