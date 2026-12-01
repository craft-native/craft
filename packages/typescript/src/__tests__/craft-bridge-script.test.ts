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
})
