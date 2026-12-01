/**
 * Craft Native Platform Integration APIs
 *
 * Clean, typed JS/TS wrappers for Craft's native OS bridges:
 * - `focus` — Do Not Disturb / Focus status & Apple Shortcuts execution
 * - `bluetooth` — Bluetooth discovery, pairing, and device connections
 * - `bonjour` — Zero-config local network service discovery (mDNS / DNS-SD)
 * - `updater` — Native app auto-updates (Sparkle / WinSparkle / feed)
 * - `iap` — In-App Purchases (StoreKit / native billing)
 * - `nativeLog` — OS unified system log forwarding with console fallback
 * - `tags` — macOS Finder color tags (xattr)
 * - `fileAssociations` — Default OS file-type handlers (LaunchServices)
 *
 * @module craft-native/api/native-extras
 */

import { getBridge } from '../bridge/core.js'

function getCraft(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft) {
    return (window as any).craft as Record<string, any>
  }
  return null
}

function subscribeWindowEvent<T>(eventName: string, callback: (detail: T) => void): () => void {
  if (typeof window === 'undefined') return () => {}
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as T)
  }
  window.addEventListener(eventName, handler)
  return () => window.removeEventListener(eventName, handler)
}

// ============================================================================
// Focus / Do Not Disturb
// ============================================================================

export interface FocusStatusResult {
  focused?: boolean
  authorization?: string
  [key: string]: unknown
}

export interface FocusShortcutsListResult {
  shortcuts: string[]
  canList?: boolean
}

export interface FocusAPI {
  getStatus: () => Promise<FocusStatusResult>
  requestAuthorization: () => Promise<string>
  setEnabled: (enabled: boolean, options?: { shortcutName?: string; [key: string]: unknown }) => Promise<unknown>
  runShortcut: (name: string) => Promise<unknown>
  listShortcuts: () => Promise<string[]>
  listShortcutsResult: () => Promise<FocusShortcutsListResult>
}

export const focus: FocusAPI = {
  async getStatus(): Promise<FocusStatusResult> {
    const native = getCraft()?.focus
    if (native?.getStatus) return (await native.getStatus()) ?? {}
    return (await getBridge().request<undefined, FocusStatusResult>('focus.getStatus')) ?? {}
  },
  async requestAuthorization(): Promise<string> {
    const native = getCraft()?.focus
    if (native?.requestAuthorization) return (await native.requestAuthorization()) || 'notDetermined'
    const res = await getBridge().request<undefined, { authorization?: string }>('focus.requestAuthorization')
    return res?.authorization || 'notDetermined'
  },
  async setEnabled(enabled: boolean, options?: { shortcutName?: string; [key: string]: unknown }): Promise<unknown> {
    const native = getCraft()?.focus
    if (native?.setEnabled) return native.setEnabled(enabled, options)
    return getBridge().request('focus.setEnabled', { enabled, ...(options ?? {}) })
  },
  async runShortcut(name: string): Promise<unknown> {
    const native = getCraft()?.focus
    if (native?.runShortcut) return native.runShortcut(name)
    return getBridge().request('focus.runShortcut', { name })
  },
  async listShortcuts(): Promise<string[]> {
    const native = getCraft()?.focus
    if (native?.listShortcuts) {
      const list = await native.listShortcuts()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { shortcuts?: string[] }>('focus.listShortcuts')
    return Array.isArray(res?.shortcuts) ? res.shortcuts : []
  },
  async listShortcutsResult(): Promise<FocusShortcutsListResult> {
    const native = getCraft()?.focus
    if (native?.listShortcutsResult) {
      const res = await native.listShortcutsResult()
      return {
        shortcuts: Array.isArray(res?.shortcuts) ? res.shortcuts : [],
        canList: typeof res?.canList === 'boolean' ? res.canList : undefined,
      }
    }
    const res = await getBridge().request<undefined, Partial<FocusShortcutsListResult>>('focus.listShortcuts')
    return {
      shortcuts: Array.isArray(res?.shortcuts) ? res.shortcuts : [],
      canList: typeof res?.canList === 'boolean' ? res.canList : undefined,
    }
  },
}

// ============================================================================
// Bluetooth
// ============================================================================

export interface BluetoothDeviceInfo {
  id: string
  name?: string
  address?: string
  rssi?: number
  connected?: boolean
  paired?: boolean
  [key: string]: unknown
}

export interface BluetoothAPI {
  isEnabled: () => Promise<boolean>
  powerState: () => Promise<string>
  connectedDevices: () => Promise<BluetoothDeviceInfo[]>
  pairedDevices: () => Promise<BluetoothDeviceInfo[]>
  startDiscovery: () => Promise<void>
  stopDiscovery: () => Promise<void>
  isDiscovering: () => Promise<boolean>
  connect: (deviceId: string) => Promise<void>
  disconnect: (deviceId: string) => Promise<void>
  openPreferences: () => Promise<void>
  onDeviceFound: (callback: (device: BluetoothDeviceInfo) => void) => () => void
  onDeviceConnected: (callback: (device: BluetoothDeviceInfo) => void) => () => void
  onDeviceDisconnected: (callback: (device: BluetoothDeviceInfo) => void) => () => void
}

export const bluetooth: BluetoothAPI = {
  async isEnabled(): Promise<boolean> {
    const native = getCraft()?.bluetooth
    if (native?.isEnabled) return Boolean(await native.isEnabled())
    const res = await getBridge().request<undefined, { value?: boolean }>('bluetooth.isEnabled')
    return Boolean(res?.value)
  },
  async powerState(): Promise<string> {
    const native = getCraft()?.bluetooth
    if (native?.powerState) return (await native.powerState()) || 'unknown'
    const res = await getBridge().request<undefined, { state?: string }>('bluetooth.getPowerState')
    return res?.state || 'unknown'
  },
  async connectedDevices(): Promise<BluetoothDeviceInfo[]> {
    const native = getCraft()?.bluetooth
    if (native?.connectedDevices) {
      const list = await native.connectedDevices()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { devices?: BluetoothDeviceInfo[] }>('bluetooth.getConnectedDevices')
    return Array.isArray(res?.devices) ? res.devices : []
  },
  async pairedDevices(): Promise<BluetoothDeviceInfo[]> {
    const native = getCraft()?.bluetooth
    if (native?.pairedDevices) {
      const list = await native.pairedDevices()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { devices?: BluetoothDeviceInfo[] }>('bluetooth.getPairedDevices')
    return Array.isArray(res?.devices) ? res.devices : []
  },
  async startDiscovery(): Promise<void> {
    const native = getCraft()?.bluetooth
    if (native?.startDiscovery) {
      await native.startDiscovery()
      return
    }
    await getBridge().request('bluetooth.startDiscovery')
  },
  async stopDiscovery(): Promise<void> {
    const native = getCraft()?.bluetooth
    if (native?.stopDiscovery) {
      await native.stopDiscovery()
      return
    }
    await getBridge().request('bluetooth.stopDiscovery')
  },
  async isDiscovering(): Promise<boolean> {
    const native = getCraft()?.bluetooth
    if (native?.isDiscovering) return Boolean(await native.isDiscovering())
    const res = await getBridge().request<undefined, { value?: boolean }>('bluetooth.isDiscovering')
    return Boolean(res?.value)
  },
  async connect(deviceId: string): Promise<void> {
    const native = getCraft()?.bluetooth
    if (native?.connect) {
      await native.connect(deviceId)
      return
    }
    await getBridge().request('bluetooth.connectDevice', { id: deviceId })
  },
  async disconnect(deviceId: string): Promise<void> {
    const native = getCraft()?.bluetooth
    if (native?.disconnect) {
      await native.disconnect(deviceId)
      return
    }
    await getBridge().request('bluetooth.disconnectDevice', { id: deviceId })
  },
  async openPreferences(): Promise<void> {
    const native = getCraft()?.bluetooth
    if (native?.openPreferences) {
      await native.openPreferences()
      return
    }
    await getBridge().request('bluetooth.openBluetoothPreferences')
  },
  onDeviceFound(callback: (device: BluetoothDeviceInfo) => void): () => void {
    const native = getCraft()?.bluetooth
    if (native?.onDeviceFound) return native.onDeviceFound(callback)
    return subscribeWindowEvent('craft:bluetooth:deviceFound', callback)
  },
  onDeviceConnected(callback: (device: BluetoothDeviceInfo) => void): () => void {
    const native = getCraft()?.bluetooth
    if (native?.onDeviceConnected) return native.onDeviceConnected(callback)
    return subscribeWindowEvent('craft:bluetooth:deviceConnected', callback)
  },
  onDeviceDisconnected(callback: (device: BluetoothDeviceInfo) => void): () => void {
    const native = getCraft()?.bluetooth
    if (native?.onDeviceDisconnected) return native.onDeviceDisconnected(callback)
    return subscribeWindowEvent('craft:bluetooth:deviceDisconnected', callback)
  },
}

// ============================================================================
// Bonjour / mDNS Local Network Discovery
// ============================================================================

export interface BonjourServiceEvent {
  name?: string
  type?: string
  domain?: string
  host?: string
  port?: number
  [key: string]: unknown
}

export interface BonjourAPI {
  browse: (serviceType: string) => Promise<unknown>
  stop: () => Promise<void>
  onFound: (callback: (service: BonjourServiceEvent) => void) => () => void
  onLost: (callback: (service: BonjourServiceEvent) => void) => () => void
}

export const bonjour: BonjourAPI = {
  async browse(serviceType: string): Promise<unknown> {
    const native = getCraft()?.bonjour
    if (native?.browse) return native.browse(serviceType)
    return getBridge().request('bonjour.browse', { type: serviceType })
  },
  async stop(): Promise<void> {
    const native = getCraft()?.bonjour
    if (native?.stop) {
      await native.stop()
      return
    }
    await getBridge().request('bonjour.stop')
  },
  onFound(callback: (service: BonjourServiceEvent) => void): () => void {
    const native = getCraft()?.bonjour
    if (native?.onFound) return native.onFound(callback)
    return subscribeWindowEvent('craft:bonjour:found', callback)
  },
  onLost(callback: (service: BonjourServiceEvent) => void): () => void {
    const native = getCraft()?.bonjour
    if (native?.onLost) return native.onLost(callback)
    return subscribeWindowEvent('craft:bonjour:lost', callback)
  },
}

// ============================================================================
// Native App Auto-Updater
// ============================================================================

export interface NativeUpdateEvent {
  version?: string
  releaseNotes?: string
  url?: string
  [key: string]: unknown
}

export interface NativeUpdaterAPI {
  checkForUpdates: () => Promise<void>
  checkInBackground: () => Promise<void>
  setAutomaticChecks: (enabled: boolean) => Promise<void>
  setCheckInterval: (seconds: number) => Promise<void>
  setFeedURL: (url: string) => Promise<void>
  getLastUpdateCheckDate: () => Promise<string | null>
  getUpdateInfo: () => Promise<NativeUpdateEvent>
  onAvailable: (callback: (info: NativeUpdateEvent) => void) => () => void
  onDownloaded: (callback: (info: NativeUpdateEvent) => void) => () => void
}

export const updater: NativeUpdaterAPI = {
  async checkForUpdates(): Promise<void> {
    const native = getCraft()?.updater
    if (native?.checkForUpdates) {
      await native.checkForUpdates()
      return
    }
    await getBridge().request('updater.checkForUpdates')
  },
  async checkInBackground(): Promise<void> {
    const native = getCraft()?.updater
    if (native?.checkInBackground) {
      await native.checkInBackground()
      return
    }
    await getBridge().request('updater.checkForUpdatesInBackground')
  },
  async setAutomaticChecks(enabled: boolean): Promise<void> {
    const native = getCraft()?.updater
    if (native?.setAutomaticChecks) {
      await native.setAutomaticChecks(enabled)
      return
    }
    await getBridge().request('updater.setAutomaticChecks', { value: enabled })
  },
  async setCheckInterval(seconds: number): Promise<void> {
    const native = getCraft()?.updater
    if (native?.setCheckInterval) {
      await native.setCheckInterval(seconds)
      return
    }
    await getBridge().request('updater.setCheckInterval', { seconds })
  },
  async setFeedURL(url: string): Promise<void> {
    const native = getCraft()?.updater
    if (native?.setFeedURL) {
      await native.setFeedURL(url)
      return
    }
    await getBridge().request('updater.setFeedURL', { url })
  },
  async getLastUpdateCheckDate(): Promise<string | null> {
    const native = getCraft()?.updater
    if (native?.getLastUpdateCheckDate) {
      const date = await native.getLastUpdateCheckDate()
      return typeof date === 'string' ? date : null
    }
    const res = await getBridge().request<undefined, { date?: string }>('updater.getLastUpdateCheckDate')
    return typeof res?.date === 'string' ? res.date : null
  },
  async getUpdateInfo(): Promise<NativeUpdateEvent> {
    const native = getCraft()?.updater
    if (native?.getUpdateInfo) return (await native.getUpdateInfo()) ?? {}
    return (await getBridge().request<undefined, NativeUpdateEvent>('updater.getUpdateInfo')) ?? {}
  },
  onAvailable(callback: (info: NativeUpdateEvent) => void): () => void {
    const native = getCraft()?.updater
    if (native?.onAvailable) return native.onAvailable(callback)
    return subscribeWindowEvent('craft:updateAvailable', callback)
  },
  onDownloaded(callback: (info: NativeUpdateEvent) => void): () => void {
    const native = getCraft()?.updater
    if (native?.onDownloaded) return native.onDownloaded(callback)
    return subscribeWindowEvent('craft:updateDownloaded', callback)
  },
}

// ============================================================================
// In-App Purchases (StoreKit / Native Billing)
// ============================================================================

export interface IapProduct {
  id: string
  title?: string
  description?: string
  price?: string
  currencyCode?: string
  [key: string]: unknown
}

export interface IapTransactionEvent {
  productId?: string
  transactionId?: string
  error?: string
  [key: string]: unknown
}

export interface IapAPI {
  isAvailable: () => Promise<boolean>
  getProducts: (productIds: string[]) => Promise<IapProduct[]>
  purchase: (productId: string) => Promise<IapTransactionEvent>
  restorePurchases: () => Promise<unknown>
  finishTransaction: (transactionId: string) => Promise<void>
  getReceiptData: () => Promise<string | null>
  onPurchased: (callback: (event: IapTransactionEvent) => void) => () => void
  onFailed: (callback: (event: IapTransactionEvent) => void) => () => void
  onRestored: (callback: (event: IapTransactionEvent) => void) => () => void
  onProductsLoaded: (callback: (detail: { products?: IapProduct[] }) => void) => () => void
}

export const iap: IapAPI = {
  async isAvailable(): Promise<boolean> {
    const native = getCraft()?.iap
    if (native?.isAvailable) return Boolean(await native.isAvailable())
    return false
  },
  async getProducts(productIds: string[]): Promise<IapProduct[]> {
    const native = getCraft()?.iap
    if (native?.getProducts) {
      const list = await native.getProducts(productIds)
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<{ ids: string[] }, { products?: IapProduct[] }>('iap.getProducts', { ids: productIds })
    return Array.isArray(res?.products) ? res.products : []
  },
  async purchase(productId: string): Promise<IapTransactionEvent> {
    const native = getCraft()?.iap
    if (native?.purchase) return (await native.purchase(productId)) ?? {}
    return (await getBridge().request<{ productId: string }, IapTransactionEvent>('iap.purchase', { productId })) ?? {}
  },
  async restorePurchases(): Promise<unknown> {
    const native = getCraft()?.iap
    if (native?.restorePurchases) return native.restorePurchases()
    return getBridge().request('iap.restorePurchases')
  },
  async finishTransaction(transactionId: string): Promise<void> {
    const native = getCraft()?.iap
    if (native?.finishTransaction) {
      await native.finishTransaction(transactionId)
      return
    }
    await getBridge().request('iap.finishTransaction', { transactionId })
  },
  async getReceiptData(): Promise<string | null> {
    const native = getCraft()?.iap
    if (native?.getReceiptData) {
      const receipt = await native.getReceiptData()
      return typeof receipt === 'string' ? receipt : null
    }
    const res = await getBridge().request<undefined, { receipt?: string }>('iap.getReceiptData')
    return typeof res?.receipt === 'string' ? res.receipt : null
  },
  onPurchased(callback: (event: IapTransactionEvent) => void): () => void {
    const native = getCraft()?.iap
    if (native?.onPurchased) return native.onPurchased(callback)
    return subscribeWindowEvent('craft:iap:purchased', callback)
  },
  onFailed(callback: (event: IapTransactionEvent) => void): () => void {
    const native = getCraft()?.iap
    if (native?.onFailed) return native.onFailed(callback)
    return subscribeWindowEvent('craft:iap:failed', callback)
  },
  onRestored(callback: (event: IapTransactionEvent) => void): () => void {
    const native = getCraft()?.iap
    if (native?.onRestored) return native.onRestored(callback)
    return subscribeWindowEvent('craft:iap:restored', callback)
  },
  onProductsLoaded(callback: (detail: { products?: IapProduct[] }) => void): () => void {
    const native = getCraft()?.iap
    if (native?.onProductsLoaded) return native.onProductsLoaded(callback)
    return subscribeWindowEvent('craft:iap:productsLoaded', callback)
  },
}

// ============================================================================
// Unified OS System Log
// ============================================================================

export interface NativeLogAPI {
  debug: (message: string) => Promise<void>
  info: (message: string) => Promise<void>
  warn: (message: string) => Promise<void>
  error: (message: string) => Promise<void>
}

async function emitNativeLog(level: 'debug' | 'info' | 'warn' | 'error', message: string): Promise<void> {
  const native = getCraft()?.log
  if (native && typeof native[level] === 'function') {
    await native[level](message)
    return
  }
  if (typeof console !== 'undefined' && typeof console[level] === 'function') {
    console[level](message)
  }
}

export const nativeLog: NativeLogAPI = {
  debug: (message: string) => emitNativeLog('debug', message),
  info: (message: string) => emitNativeLog('info', message),
  warn: (message: string) => emitNativeLog('warn', message),
  error: (message: string) => emitNativeLog('error', message),
}

// ============================================================================
// Finder Tags & File Associations
// ============================================================================

export interface TagsAPI {
  get: (path: string) => Promise<string[]>
  set: (path: string, tags: string | string[]) => Promise<boolean>
  clear: (path: string) => Promise<boolean>
}

export const tags: TagsAPI = {
  async get(path: string): Promise<string[]> {
    const native = getCraft()?.tags
    if (native?.get) {
      const list = await native.get(path)
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<{ path: string }, { tags?: string[] }>('tags.get', { path })
    return Array.isArray(res?.tags) ? res.tags : []
  },
  async set(path: string, tagList: string | string[]): Promise<boolean> {
    const normalized = Array.isArray(tagList) ? tagList : [tagList]
    const native = getCraft()?.tags
    if (native?.set) return Boolean(await native.set(path, normalized))
    const res = await getBridge().request<{ path: string; tags: string[] }, { ok?: boolean }>('tags.set', { path, tags: normalized })
    return Boolean(res?.ok)
  },
  async clear(path: string): Promise<boolean> {
    const native = getCraft()?.tags
    if (native?.clear) return Boolean(await native.clear(path))
    const res = await getBridge().request<{ path: string }, { ok?: boolean }>('tags.clear', { path })
    return Boolean(res?.ok)
  },
}

export interface FileAssociationsAPI {
  getDefault: (uti: string) => Promise<string | null>
  setDefault: (uti: string, bundleId: string) => Promise<boolean>
}

export const fileAssociations: FileAssociationsAPI = {
  async getDefault(uti: string): Promise<string | null> {
    const native = getCraft()?.fileAssociations
    if (native?.getDefault) {
      const id = await native.getDefault(uti)
      return typeof id === 'string' ? id : null
    }
    const res = await getBridge().request<{ uti: string }, { bundleId?: string }>('fileAssociations.getDefault', { uti })
    return typeof res?.bundleId === 'string' ? res.bundleId : null
  },
  async setDefault(uti: string, bundleId: string): Promise<boolean> {
    const native = getCraft()?.fileAssociations
    if (native?.setDefault) return Boolean(await native.setDefault(uti, bundleId))
    const res = await getBridge().request<{ uti: string; bundleId: string }, { ok?: boolean }>('fileAssociations.setDefault', { uti, bundleId })
    return Boolean(res?.ok)
  },
}
