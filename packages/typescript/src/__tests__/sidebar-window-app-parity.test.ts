import { afterEach, describe, expect, it } from 'bun:test'
import { app } from '../api/app'
import { Sidebar } from '../api/sidebar'
import { Window } from '../api/window'

const g = globalThis as Record<string, any>
const origWindow = g.window
const origDocument = g.document

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
  if (origDocument === undefined)
    delete g.document
  else
    g.document = origDocument
})

describe('Sidebar style cleanup and browser-safe platform detection', () => {
  it('removes injected <style> element on destroy() and avoids leaks on remount', () => {
    delete g.window
    const appendedStyles: any[] = []
    const removedStyles: any[] = []
    let sidebarRemoved = 0

    const mockSidebarEl = {
      querySelectorAll: () => [],
      querySelector: () => null,
      remove: () => { sidebarRemoved++ },
    }
    const mockContainer = {
      insertAdjacentHTML: () => {},
      querySelector: () => mockSidebarEl,
    }
    g.document = {
      head: {
        appendChild: (el: any) => { appendedStyles.push(el) },
      },
      createElement: () => {
        const el: any = {
          textContent: '',
          remove: () => { removedStyles.push(el) },
        }
        return el
      },
      querySelector: () => mockContainer,
    }

    const sb = new Sidebar({ items: [{ id: 'home', label: 'Home' }] })
    sb.mount('#root')
    expect(appendedStyles).toHaveLength(1)
    expect(removedStyles).toHaveLength(0)

    sb.mount('#root')
    expect(appendedStyles).toHaveLength(2)
    expect(removedStyles).toHaveLength(1)

    sb.destroy()
    expect(removedStyles).toHaveLength(2)
    expect(sidebarRemoved).toBe(2)
  })
})

describe('Window and App desktop parity methods', () => {
  it('delegates setAspectRatio and setWebSidebarCollapsed through injected window bridge', async () => {
    const calls: Array<[string, any, string]> = []
    g.window = {
      addEventListener() {},
      removeEventListener() {},
      webkit: { messageHandlers: { craft: { postMessage() {} } } },
      craft: {
        window: {
          _call: async (action: string, data: any, windowId: string) => {
            calls.push([action, data, windowId])
          },
        },
      },
    }

    const w = new Window('main')
    await w.setAspectRatio(16, 9)
    await w.setWebSidebarCollapsed(true)

    expect(calls).toEqual([
      ['setAspectRatio', { width: 16, height: 9 }, 'main'],
      ['setWebSidebarCollapsed', { collapsed: true }, 'main'],
    ])
    await w.destroy()
  })

  it('supports app.getFileIcon and app.onSecondInstance', async () => {
    let secondCb: ((detail: any) => void) | null = null
    g.window = {
      craft: {
        app: {
          icon: async (path: string) => `data:image/png;base64,${path}`,
          onSecondInstance: (cb: (detail: any) => void) => {
            secondCb = cb
            return () => { secondCb = null }
          },
        },
      },
    }

    expect(await app.getFileIcon('/Applications/Craft.app')).toBe('data:image/png;base64,/Applications/Craft.app')

    const launches: Array<{ args: string[], url: string | null }> = []
    const off = app.onSecondInstance(launch => launches.push(launch))
    secondCb!({ args: ['--open', 'doc.md'], url: 'craft://doc.md' })
    off()

    expect(launches).toEqual([{ args: ['--open', 'doc.md'], url: 'craft://doc.md' }])
    expect(secondCb).toBeNull()
  })
})
