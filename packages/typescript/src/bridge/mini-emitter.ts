/**
 * Tiny zero-dependency EventEmitter replacement for browser-safe modules.
 * Eliminates the ~15 KB `node:events` polyfill from `craft-native/client`.
 */

// eslint-disable-next-line pickier/no-unused-vars
type EventListener = (...args: any[]) => void

interface ListenerEntry {
  fn: EventListener
  once: boolean
}

export class MiniEmitter {
  private _events = new Map<string | symbol, ListenerEntry[]>()
  private _maxListeners = 10

  setMaxListeners(n: number): this {
    this._maxListeners = n
    return this
  }

  getMaxListeners(): number {
    return this._maxListeners
  }

  on(event: string | symbol, listener: EventListener): this {
    const list = this._events.get(event)
    if (list) list.push({ fn: listener, once: false })
    else this._events.set(event, [{ fn: listener, once: false }])
    return this
  }

  addListener(event: string | symbol, listener: EventListener): this {
    return this.on(event, listener)
  }

  once(event: string | symbol, listener: EventListener): this {
    const list = this._events.get(event)
    if (list) list.push({ fn: listener, once: true })
    else this._events.set(event, [{ fn: listener, once: true }])
    return this
  }

  off(event: string | symbol, listener: EventListener): this {
    const list = this._events.get(event)
    if (!list) return this
    const idx = list.findIndex(entry => entry.fn === listener)
    if (idx >= 0) {
      list.splice(idx, 1)
      if (list.length === 0) this._events.delete(event)
    }
    return this
  }

  removeListener(event: string | symbol, listener: EventListener): this {
    return this.off(event, listener)
  }

  emit(event: string | symbol, ...args: unknown[]): boolean {
    const list = this._events.get(event)
    if (!list || list.length === 0) return false
    const snapshot = list.slice()
    for (const entry of snapshot) {
      if (entry.once) this.off(event, entry.fn)
      entry.fn(...args)
    }
    return true
  }

  removeAllListeners(event?: string | symbol): this {
    if (event === undefined) this._events.clear()
    else this._events.delete(event)
    return this
  }

  listenerCount(event: string | symbol): number {
    return this._events.get(event)?.length ?? 0
  }
}
