import { afterEach, describe, expect, it } from 'bun:test'
import { createNavigationStack } from '../api/navigation'

const g = globalThis as Record<string, any>
const origWindow = g.window

afterEach(() => {
  if (origWindow === undefined)
    delete g.window
  else
    g.window = origWindow
})

describe('createNavigationStack', () => {
  it('supports push, pop, popToRoot, replace, reset, and route parameter matching', async () => {
    delete g.window
    const nav = createNavigationStack({ initialPath: '/', initialTitle: 'Home' })
    const actions: string[] = []
    const off = nav.onChange(evt => actions.push(`${evt.action}:${evt.current.path}`))

    expect(nav.canGoBack()).toBe(false)
    expect(nav.current().path).toBe('/')

    nav.push('/orders/42', { title: 'Order #42' })
    expect(nav.canGoBack()).toBe(true)
    expect(nav.matchRoute('/orders/:id')?.params).toEqual({ id: '42' })

    nav.push('/orders/42/receipt')
    expect(nav.stack()).toHaveLength(3)

    expect(await nav.pop()).toBe(true)
    expect(nav.current().path).toBe('/orders/42')

    nav.replace('/orders/99')
    expect(nav.current().path).toBe('/orders/99')
    expect(nav.stack()).toHaveLength(2)

    nav.push('/settings')
    expect(await nav.popToRoot()).toBe(true)
    expect(nav.current().path).toBe('/')
    expect(nav.stack()).toHaveLength(1)

    nav.reset('/login')
    expect(nav.current().path).toBe('/login')
    expect(actions).toEqual([
      'push:/orders/42',
      'push:/orders/42/receipt',
      'pop:/orders/42',
      'replace:/orders/99',
      'push:/settings',
      'popToRoot:/',
      'reset:/login',
    ])

    off()
    nav.destroy()
  })

  it('respects onBeforePop guards and handles Android hardware back button events', async () => {
    const events = new EventTarget()
    g.window = {
      addEventListener: events.addEventListener.bind(events),
      removeEventListener: events.removeEventListener.bind(events),
      dispatchEvent: events.dispatchEvent.bind(events),
    }

    const nav = createNavigationStack({ initialPath: '/inbox' })
    nav.push('/compose')

    let allowLeave = false
    const offGuard = nav.onBeforePop(() => allowLeave)

    // Blocked by unsaved-changes guard
    expect(await nav.pop()).toBe(false)
    expect(nav.current().path).toBe('/compose')

    // Allow pop, then simulate Android hardware back button
    allowLeave = true
    events.dispatchEvent(new CustomEvent('craft:backButton', { cancelable: true }))
    await new Promise(resolve => setTimeout(resolve, 10))

    expect(nav.current().path).toBe('/inbox')
    expect(nav.canGoBack()).toBe(false)

    offGuard()
    nav.destroy()
  })
})
