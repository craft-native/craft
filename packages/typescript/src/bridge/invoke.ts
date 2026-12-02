/**
 * Minimal zero-dependency bridge invoker.
 *
 * Calls `window.craft.invoke` directly so lightweight browser facades
 * (`clipboard`, `dialog`, `tray`, `window`, `runtime`) do not eagerly pull
 * in the full `NativeBridge` class. When `NativeBridge` is instantiated it
 * registers itself via {@link registerBridgeInvoker} so custom/legacy
 * transports continue to work transparently.
 */

// eslint-disable-next-line pickier/no-unused-vars
export type BridgeFallbackInvoker = <R = unknown>(method: string, params?: unknown) => Promise<R>

let fallbackInvoker: BridgeFallbackInvoker | null = null

export function registerBridgeInvoker(invoker: BridgeFallbackInvoker | null): void {
  fallbackInvoker = invoker
}

export function getCraftGlobal(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft && typeof (window as any).craft === 'object') {
    return (window as any).craft as Record<string, any>
  }
  const g = globalThis as Record<string, any>
  if (g.craft && typeof g.craft === 'object') {
    return g.craft as Record<string, any>
  }
  return null
}

export async function invokeBridge<R = unknown>(method: string, params?: unknown): Promise<R> {
  const craft = getCraftGlobal()
  if (typeof craft?.invoke === 'function') {
    return craft.invoke(method, params) as Promise<R>
  }
  if (fallbackInvoker) {
    return fallbackInvoker<R>(method, params)
  }
  throw new Error(`No Craft bridge transport available for "${method}"`)
}
