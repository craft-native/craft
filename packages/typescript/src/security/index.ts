/**
 * Craft Security Enhancements
 * CSP, CORS, certificate pinning, secure storage, and input validation
 */

import { createCipheriv, createDecipheriv, createHash, createHmac, pbkdf2Sync, randomBytes, type CipherGCMTypes } from 'node:crypto'
import {
  ContentSecurityPolicy,
  CORSHandler,
  RateLimiter,
  sanitizers,
  validators,
  type CORSConfig,
  type CSPDirectives,
} from './browser.js'

export {
  ContentSecurityPolicy,
  CORSHandler,
  RateLimiter,
  sanitizers,
  validators,
  type CORSConfig,
  type CSPDirectives,
}

export interface CertificatePinConfig {
  hostname: string
  pins: string[] // SHA256 hashes of public keys (Base64)
  includeSubdomains?: boolean
}

export interface CertificatePinnerOptions {
  /**
   * When `true`, `verify()` returns `false` for hostnames that do not have a
   * configured pin instead of failing open. Defaults to `false`.
   */
  failClosed?: boolean
}

export interface SecureStorageConfig {
  algorithm?: string
  keyLength?: number
  ivLength?: number
  saltLength?: number
  iterations?: number
}

// Certificate Pinning
export class CertificatePinner {
  private pins: Map<string, CertificatePinConfig> = new Map()
  private failClosed: boolean

  constructor(options: CertificatePinnerOptions = {}) {
    this.failClosed = options.failClosed === true
  }

  private normalizeHostname(hostname: string): string {
    return hostname.toLowerCase().replace(/\.+$/, '')
  }

  /**
   * Add certificate pin
   */
  addPin(config: CertificatePinConfig): void {
    const normalized = this.normalizeHostname(config.hostname)
    this.pins.set(normalized, {
      ...config,
      hostname: normalized,
    })
  }

  /**
   * Remove certificate pin
   */
  removePin(hostname: string): void {
    this.pins.delete(this.normalizeHostname(hostname))
  }

  private findPinConfig(hostname: string): CertificatePinConfig | undefined {
    const normalized = this.normalizeHostname(hostname)
    const direct = this.pins.get(normalized)
    if (direct) return direct

    // Check parent domains that opted into `includeSubdomains`.
    let dot = normalized.indexOf('.')
    while (dot !== -1) {
      const parent = normalized.slice(dot + 1)
      const parentConfig = this.pins.get(parent)
      if (parentConfig?.includeSubdomains) return parentConfig
      dot = normalized.indexOf('.', dot + 1)
    }
    return undefined
  }

  /**
   * Verify certificate public key against registered SHA-256 pins.
   * When constructed with `{ failClosed: true }`, unpinned hostnames are rejected.
   */
  verify(hostname: string, publicKey: Buffer): boolean {
    const config = this.findPinConfig(hostname)
    if (!config) return !this.failClosed

    const hash = createHash('sha256').update(publicKey).digest('base64')
    return config.pins.includes(hash)
  }

  /**
   * Calculate pin from public key
   */
  static calculatePin(publicKey: Buffer): string {
    return createHash('sha256').update(publicKey).digest('base64')
  }
}

// Secure Storage
export class SecureStorage {
  private config: Required<Omit<SecureStorageConfig, 'salt'>> & { salt: Buffer }
  private key: Buffer | null
  private destroyed = false

  constructor(masterPassword: string, config: SecureStorageConfig & { salt?: Buffer } = {}) {
    // Salt must be provided by the caller and stored persistently alongside the
    // ciphertext. Using a hardcoded salt defeats the purpose of PBKDF2.
    const salt = config.salt ?? randomBytes(32)
    this.config = {
      algorithm: 'aes-256-gcm',
      keyLength: 32,
      // AES-GCM is specified for 96-bit (12-byte) IVs. Larger IVs are
      // folded by GHASH and break interop with libsodium / WebCrypto;
      // smaller IVs reduce uniqueness guarantees. Default to 12.
      ivLength: 12,
      saltLength: salt.length,
      iterations: 600000,
      salt,
      ...config,
    }

    // Derive key from password using the provided (or freshly-generated) salt
    this.key = pbkdf2Sync(
      masterPassword,
      this.config.salt,
      this.config.iterations,
      this.config.keyLength,
      'sha512',
    )
  }

  private requireKey(): Buffer {
    if (this.destroyed || !this.key) {
      throw new Error('SecureStorage has been destroyed; create a new instance to continue')
    }
    return this.key
  }

  /**
   * Encrypt data
   */
  encrypt(data: string): string {
    const iv = randomBytes(this.config.ivLength)
    const cipher = createCipheriv(this.config.algorithm, this.requireKey(), iv)

    let encrypted = cipher.update(data, 'utf8', 'hex')
    encrypted += cipher.final('hex')

    const authTag = 'getAuthTag' in cipher ? (cipher as { getAuthTag(): Buffer }).getAuthTag() : Buffer.alloc(0)

    return JSON.stringify({
      iv: iv.toString('hex'),
      data: encrypted,
      tag: authTag.toString('hex'),
    })
  }

  /**
   * Decrypt data. Throws on malformed JSON, invalid field types, or truncated
   * authentication tags instead of bubbling an opaque error out of the crypto layer.
   */
  decrypt(encrypted: string): string {
    let parsed: unknown
    try {
      parsed = JSON.parse(encrypted)
    }
    catch (e) {
      throw new Error('SecureStorage.decrypt: ciphertext is not a valid JSON envelope', { cause: e })
    }
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw new Error('SecureStorage.decrypt: ciphertext envelope must be an object')
    }
    const { iv, data, tag } = parsed as Record<string, unknown>
    if (typeof iv !== 'string' || typeof data !== 'string' || typeof tag !== 'string') {
      throw new Error('SecureStorage.decrypt: envelope fields iv, data, and tag must be strings')
    }

    const isStrictHex = (value: string, allowEmpty: boolean): boolean => {
      if (value.length === 0) return allowEmpty
      return value.length % 2 === 0 && /^[0-9a-f]+$/i.test(value)
    }
    const isGcm = this.config.algorithm.toLowerCase().includes('gcm')
    if (!isStrictHex(iv, false)) {
      throw new Error('SecureStorage.decrypt: iv must be a non-empty even-length hex string')
    }
    if (!isStrictHex(data, true)) {
      throw new Error('SecureStorage.decrypt: data must be an even-length hex string')
    }
    if (!isStrictHex(tag, !isGcm)) {
      throw new Error('SecureStorage.decrypt: auth tag must be an even-length hex string')
    }

    const ivBuf = Buffer.from(iv, 'hex')
    if (ivBuf.length !== this.config.ivLength) {
      throw new Error(`SecureStorage.decrypt: invalid iv length (expected ${this.config.ivLength} bytes, got ${ivBuf.length})`)
    }
    const tagBuf = Buffer.from(tag, 'hex')
    if (isGcm && tagBuf.length !== 16) {
      throw new Error(`SecureStorage.decrypt: invalid auth tag length (expected 16 bytes, got ${tagBuf.length})`)
    }

    const decipher = isGcm
      ? createDecipheriv(this.config.algorithm as CipherGCMTypes, this.requireKey(), ivBuf, { authTagLength: 16 })
      : createDecipheriv(this.config.algorithm, this.requireKey(), ivBuf)

    if ('setAuthTag' in decipher) {
      if (tagBuf.length !== 16) {
        throw new Error(`SecureStorage.decrypt: invalid auth tag length (expected 16 bytes, got ${tagBuf.length})`)
      }
      (decipher as { setAuthTag(tag: Buffer): void }).setAuthTag(tagBuf)
    }

    let decrypted = decipher.update(data, 'hex', 'utf8')
    decrypted += decipher.final('utf8')

    return decrypted
  }

  /**
   * Compute a keyed HMAC-SHA256 digest (resistant to length-extension attacks).
   */
  hash(data: string): string {
    return createHmac('sha256', this.requireKey()).update(data).digest('hex')
  }

  /**
   * Get the salt used for key derivation.
   * Callers MUST persist this salt alongside ciphertext so that the same key
   * can be re-derived on the next run.
   */
  getSalt(): Buffer {
    return Buffer.from(this.config.salt)
  }

  /**
   * Zero-fill the derived key buffer and mark the instance as destroyed.
   * After `destroy()` further calls to `encrypt`/`decrypt`/`hash` throw.
   */
  destroy(): void {
    if (this.destroyed) return
    this.destroyed = true
    if (this.key) {
      this.key.fill(0)
      this.key = null
    }
  }

  /** Reports whether `destroy()` has been called. */
  isDestroyed(): boolean {
    return this.destroyed
  }
}

const securityExports: {
  ContentSecurityPolicy: typeof ContentSecurityPolicy
  CORSHandler: typeof CORSHandler
  CertificatePinner: typeof CertificatePinner
  SecureStorage: typeof SecureStorage
  validators: typeof validators
  sanitizers: typeof sanitizers
  RateLimiter: typeof RateLimiter
} = {
  ContentSecurityPolicy,
  CORSHandler,
  CertificatePinner,
  SecureStorage,
  validators,
  sanitizers,
  RateLimiter,
}

export default securityExports
