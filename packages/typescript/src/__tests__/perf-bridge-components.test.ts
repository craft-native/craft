import { afterEach, describe, expect, it } from 'bun:test'
import { BridgeError, BridgeErrorCodes, getBridge, NativeBridge, resetGlobalBridge } from '../bridge/core'
import { webkitRequest } from '../bridge/webkit-pending'
import {
  FileBrowserInstance,
  OutlineViewInstance,
  SplitViewInstance,
  TableViewInstance,
} from '../components/native'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  resetGlobalBridge()
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('native component listener cleanup', () => {
  it('removes all window listeners on destroy() across SplitView, FileBrowser, OutlineView, and TableView', async () => {
    let added = 0
    let removed = 0
    const active = new Map<string, Set<EventListener>>()

    g.window = {
      addEventListener(type: string, fn: EventListener) {
        added++
        let set = active.get(type)
        if (!set) {
          set = new Set()
          active.set(type, set)
        }
        set.add(fn)
      },
      removeEventListener(type: string, fn: EventListener) {
        if (active.get(type)?.delete(fn))
          removed++
      },
      dispatchEvent() {
        return true
      },
    }

    // Mark the global bridge connected with no transport so component.destroy fails fast.
    getBridge({ retries: 0, timeout: 100 }).setConnected(true)
    const baselineAdded = added

    const instances = [
      new SplitViewInstance('sv-1', {}),
      new FileBrowserInstance('fb-1', {}),
      new OutlineViewInstance('ov-1', {}),
      new TableViewInstance('tv-1', {}),
    ]

    expect(added - baselineAdded).toBe(1 + 4 + 6 + 6)
    expect(removed).toBe(0)

    for (const instance of instances) {
      // Even when native bridge rejects because no host is attached, destroy() must still clean up DOM listeners.
      await instance.destroy().catch(() => {})
    }

    expect(removed).toBe(added - baselineAdded)
  })
})

describe('NativeBridge performance & AbortSignal', () => {
  it('fails fast with NO_TRANSPORT without burning retries when no host is present', async () => {
    delete g.window
    const bridge = new NativeBridge({ retries: 3, retryDelay: 500, timeout: 5000 })
    bridge.setConnected(true)

    const start = performance.now()
    let caught: unknown
    try {
      await bridge.request('test.ping')
    }
    catch (err) {
      caught = err
    }
    const elapsed = performance.now() - start
    bridge.destroy()

    expect(caught).toBeInstanceOf(BridgeError)
    expect((caught as BridgeError).code).toBe(BridgeErrorCodes.UNKNOWN)
    expect(((caught as BridgeError).data as { noTransport?: boolean })?.noTransport).toBe(true)
    expect(elapsed).toBeLessThan(150)
  })

  it('aborts queued offline requests immediately via AbortSignal', async () => {
    delete g.window
    const bridge = new NativeBridge({ retries: 2, retryDelay: 500, timeout: 10000, enableOfflineQueue: true })
    const controller = new AbortController()

    const pending = bridge.request('test.slow', {}, { signal: controller.signal })
    controller.abort()

    let caught: unknown
    try {
      await pending
    }
    catch (err) {
      caught = err
    }
    bridge.destroy()

    expect(caught).toBeInstanceOf(BridgeError)
    expect((caught as BridgeError).code).toBe(BridgeErrorCodes.ABORTED)
  })
})

describe('webkitRequest AbortSignal', () => {
  it('cleans up pending slot immediately when aborted', async () => {
    g.window = {
      webkit: {
        messageHandlers: {
          craft: {
            postMessage() {},
          },
        },
      },
    }

    const controller = new AbortController()
    const pending = webkitRequest('dialog.openFile', { type: 'dialog', action: 'openFile' }, {
      timeoutMs: 1000,
      signal: controller.signal,
    })

    expect(g.window.__craftBridgePending['dialog.openFile']).toHaveLength(1)
    controller.abort()

    await expect(pending).rejects.toThrow(/aborted/)
    expect(g.window.__craftBridgePending['dialog.openFile']).toHaveLength(0)
  }, 35000)
})
