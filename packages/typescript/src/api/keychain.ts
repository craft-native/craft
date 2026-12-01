/**
 * Craft Keychain & Secure Secret Storage API
 *
 * Store tokens, credentials, and API keys in the operating system's secure
 * vault: macOS Keychain, Windows Credential Manager, Linux Secret Service, or
 * mobile Keychain / Android Keystore (`craft.secureStorage`).
 *
 * @module craft-native/api/keychain
 */

import { getBridge } from '../bridge/core.js'

interface NativeKeychainBridge {
  set?: (service: string, account: string, password: string) => Promise<unknown>
  get?: (service: string, account: string) => Promise<string | null | undefined>
  delete?: (service: string, account: string) => Promise<unknown>
  has?: (service: string, account: string) => Promise<boolean>
}

interface MobileSecureStorageBridge {
  set?: (key: string, value: string) => Promise<void>
  get?: (key: string) => Promise<string | null | undefined>
  remove?: (key: string) => Promise<void>
  has?: (key: string) => Promise<boolean>
}

function getNativeKeychain(): NativeKeychainBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.keychain) {
    return (window as any).craft.keychain as NativeKeychainBridge
  }
  return null
}

function getMobileSecureStorage(): MobileSecureStorageBridge | null {
  if (typeof window !== 'undefined' && (window as any).craft?.secureStorage) {
    return (window as any).craft.secureStorage as MobileSecureStorageBridge
  }
  return null
}

function scopedKey(service: string, account: string): string {
  return `${service}:${account}`
}

/**
 * Store or update a secret for `(service, account)`.
 */
export async function setSecret(service: string, account: string, password: string): Promise<void> {
  const native = getNativeKeychain()
  if (native?.set) {
    await native.set(service, account, password)
    return
  }

  const mobile = getMobileSecureStorage()
  if (mobile?.set) {
    await mobile.set(scopedKey(service, account), password)
    return
  }

  await getBridge().request('keychain.set', { service, account, password })
}

/**
 * Retrieve a stored secret for `(service, account)`, or `null` if not found.
 */
export async function getSecret(service: string, account: string): Promise<string | null> {
  const native = getNativeKeychain()
  if (native?.get) {
    const value = await native.get(service, account)
    return typeof value === 'string' ? value : null
  }

  const mobile = getMobileSecureStorage()
  if (mobile?.get) {
    const value = await mobile.get(scopedKey(service, account))
    return typeof value === 'string' ? value : null
  }

  const res = await getBridge().request<{ service: string; account: string }, { value?: string | null } | string | null>(
    'keychain.get',
    { service, account },
  )
  if (typeof res === 'string') return res
  return typeof res?.value === 'string' ? res.value : null
}

/**
 * Delete a stored secret for `(service, account)`.
 */
export async function deleteSecret(service: string, account: string): Promise<void> {
  const native = getNativeKeychain()
  if (native?.delete) {
    await native.delete(service, account)
    return
  }

  const mobile = getMobileSecureStorage()
  if (mobile?.remove) {
    await mobile.remove(scopedKey(service, account))
    return
  }

  await getBridge().request('keychain.delete', { service, account })
}

/**
 * Return `true` if a secret exists for `(service, account)`.
 */
export async function hasSecret(service: string, account: string): Promise<boolean> {
  const native = getNativeKeychain()
  if (native?.has) {
    return Boolean(await native.has(service, account))
  }

  const mobile = getMobileSecureStorage()
  if (mobile?.has) {
    return Boolean(await mobile.has(scopedKey(service, account)))
  }
  if (mobile?.get) {
    const val = await mobile.get(scopedKey(service, account))
    return typeof val === 'string'
  }

  const res = await getBridge().request<{ service: string; account: string }, { value?: boolean } | boolean>(
    'keychain.has',
    { service, account },
  )
  return typeof res === 'boolean' ? res : Boolean(res?.value)
}

export interface KeychainAPI {
  set: typeof setSecret
  get: typeof getSecret
  delete: typeof deleteSecret
  has: typeof hasSecret
}

export const keychain: KeychainAPI = {
  set: setSecret,
  get: getSecret,
  delete: deleteSecret,
  has: hasSecret,
}

export default keychain
