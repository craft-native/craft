/**
 * Craft Power & Battery API
 *
 * Read battery level, charging/thermal state, and uptime, prevent system sleep
 * during long-running operations, and listen for sleep/wake transitions.
 *
 * @module craft-native/api/power
 */

import { getBridge } from '../bridge/core.js'

/**
 * Battery charge state reported by the OS.
 */
export type BatteryState = 'charging' | 'discharging' | 'charged' | 'unplugged' | 'unknown' | string

/**
 * Device thermal state reported by the OS.
 */
export type ThermalState = 'nominal' | 'fair' | 'serious' | 'critical' | string

interface NativePowerBridge {
  isCharging?: () => Promise<boolean>
  isPluggedIn?: () => Promise<boolean>
  isLowPowerMode?: () => Promise<boolean>
  batteryLevel?: () => Promise<number | null>
  batteryState?: () => Promise<BatteryState>
  timeRemaining?: () => Promise<number | null>
  thermalState?: () => Promise<ThermalState>
  uptimeSeconds?: () => Promise<number>
  preventSleep?: (reason?: string) => Promise<void>
  allowSleep?: () => Promise<void>
  onSleep?: (cb: (detail: Record<string, unknown>) => void) => () => void
  onWake?: (cb: (detail: Record<string, unknown>) => void) => () => void
}

function getNativePower(): NativePowerBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.power) {
    return (window as any).craft.power as NativePowerBridge
  }
  return null
}

/**
 * Return `true` when the battery is actively charging.
 */
export async function isCharging(): Promise<boolean> {
  const native = getNativePower()
  if (native?.isCharging) return Boolean(await native.isCharging())
  const res = await getBridge().request<undefined, { value?: boolean } | boolean>('power.isCharging')
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

/**
 * Return `true` when connected to AC power.
 */
export async function isPluggedIn(): Promise<boolean> {
  const native = getNativePower()
  if (native?.isPluggedIn) return Boolean(await native.isPluggedIn())
  const res = await getBridge().request<undefined, { value?: boolean } | boolean>('power.isPluggedIn')
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

/**
 * Return `true` when OS Low Power Mode is enabled.
 */
export async function isLowPowerMode(): Promise<boolean> {
  const native = getNativePower()
  if (native?.isLowPowerMode) return Boolean(await native.isLowPowerMode())
  const res = await getBridge().request<undefined, { value?: boolean } | boolean>('power.isLowPowerMode')
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

/**
 * Return battery charge level in `[0, 1]`, or `null` on desktops without a battery.
 */
export async function batteryLevel(): Promise<number | null> {
  const native = getNativePower()
  if (native?.batteryLevel) {
    const level = await native.batteryLevel()
    return typeof level === 'number' ? level : null
  }
  const res = await getBridge().request<undefined, { level?: number | null } | number | null>('power.getBatteryLevel')
  if (typeof res === 'number') return res
  return typeof res?.level === 'number' ? res.level : null
}

/**
 * Return the OS battery state (e.g. `'charging'`, `'charged'`, `'unplugged'`).
 */
export async function batteryState(): Promise<BatteryState> {
  const native = getNativePower()
  if (native?.batteryState) return (await native.batteryState()) || 'unknown'
  const res = await getBridge().request<undefined, { state?: string } | string>('power.getBatteryState')
  return typeof res === 'string' ? res : (res?.state || 'unknown')
}

/**
 * Return estimated battery time remaining in minutes, or `null` if unknown.
 */
export async function timeRemaining(): Promise<number | null> {
  const native = getNativePower()
  if (native?.timeRemaining) {
    const minutes = await native.timeRemaining()
    return typeof minutes === 'number' ? minutes : null
  }
  const res = await getBridge().request<undefined, { minutes?: number | null } | number | null>('power.getTimeRemaining')
  if (typeof res === 'number') return res
  return typeof res?.minutes === 'number' ? res.minutes : null
}

/**
 * Return the current OS thermal state (`'nominal' | 'fair' | 'serious' | 'critical'`).
 */
export async function thermalState(): Promise<ThermalState> {
  const native = getNativePower()
  if (native?.thermalState) return (await native.thermalState()) || 'nominal'
  const res = await getBridge().request<undefined, { state?: string } | string>('power.getThermalState')
  return typeof res === 'string' ? res : (res?.state || 'nominal')
}

/**
 * Return system uptime in seconds.
 */
export async function uptimeSeconds(): Promise<number> {
  const native = getNativePower()
  if (native?.uptimeSeconds) return Number(await native.uptimeSeconds()) || 0
  const res = await getBridge().request<undefined, { seconds?: number } | number>('power.getUptimeSeconds')
  return typeof res === 'number' ? res : (Number(res?.seconds) || 0)
}

/**
 * Prevent the system from sleeping until {@link allowSleep} is called.
 */
export async function preventSleep(reason: string = ''): Promise<void> {
  const native = getNativePower()
  if (native?.preventSleep) {
    await native.preventSleep(reason)
    return
  }
  await getBridge().request('power.preventSleep', { reason })
}

/**
 * Release the active sleep assertion previously requested with {@link preventSleep}.
 */
export async function allowSleep(): Promise<void> {
  const native = getNativePower()
  if (native?.allowSleep) {
    await native.allowSleep()
    return
  }
  await getBridge().request('power.allowSleep')
}

/**
 * Subscribe to system sleep events.
 */
export function onSleep(callback: (detail: Record<string, unknown>) => void): () => void {
  const native = getNativePower()
  if (native?.onSleep) return native.onSleep(callback)
  if (typeof window === 'undefined') return () => {}
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as Record<string, unknown>)
  }
  window.addEventListener('craft:powerSleep', handler)
  return () => window.removeEventListener('craft:powerSleep', handler)
}

/**
 * Subscribe to system wake events.
 */
export function onWake(callback: (detail: Record<string, unknown>) => void): () => void {
  const native = getNativePower()
  if (native?.onWake) return native.onWake(callback)
  if (typeof window === 'undefined') return () => {}
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as Record<string, unknown>)
  }
  window.addEventListener('craft:powerWake', handler)
  return () => window.removeEventListener('craft:powerWake', handler)
}

export interface PowerAPI {
  isCharging: typeof isCharging
  isPluggedIn: typeof isPluggedIn
  isLowPowerMode: typeof isLowPowerMode
  batteryLevel: typeof batteryLevel
  batteryState: typeof batteryState
  timeRemaining: typeof timeRemaining
  thermalState: typeof thermalState
  uptimeSeconds: typeof uptimeSeconds
  preventSleep: typeof preventSleep
  allowSleep: typeof allowSleep
  onSleep: typeof onSleep
  onWake: typeof onWake
}

export const power: PowerAPI = {
  isCharging,
  isPluggedIn,
  isLowPowerMode,
  batteryLevel,
  batteryState,
  timeRemaining,
  thermalState,
  uptimeSeconds,
  preventSleep,
  allowSleep,
  onSleep,
  onWake,
}

export default power
