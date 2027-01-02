/**
 * Browser-Safe Craft Security Utilities
 * CSP, CORS, input validation, HTML sanitization, and rate limiting.
 * Zero Node.js imports — safe to bundle for webviews and browsers.
 */

import { uint8ToBase64 } from '../utils/base64.js'

// Types
export interface CSPDirectives {
  'default-src'?: string[]
  'script-src'?: string[]
  'style-src'?: string[]
  'img-src'?: string[]
  'font-src'?: string[]
  'connect-src'?: string[]
  'media-src'?: string[]
  'object-src'?: string[]
  'frame-src'?: string[]
  'worker-src'?: string[]
  'child-src'?: string[]
  'form-action'?: string[]
  'frame-ancestors'?: string[]
  'base-uri'?: string[]
  'report-uri'?: string[]
  'report-to'?: string[]
  'upgrade-insecure-requests'?: boolean
}

export interface CORSConfig {
  // eslint-disable-next-line pickier/no-unused-vars
  origin?: string | RegExp | Array<string | RegExp> | boolean | ((origin: string) => boolean)
  methods?: string[]
  allowedHeaders?: string[]
  exposedHeaders?: string[]
  credentials?: boolean
  maxAge?: number
  preflightContinue?: boolean
  optionsSuccessStatus?: number
}

// eslint-disable-next-line no-control-regex
const UNSAFE_HEADER_CHARS_RE = /[;\r\n\x00-\x1F\x7F]/

function assertSafeCspSource(source: string): void {
  if (typeof source !== 'string' || source.length === 0 || UNSAFE_HEADER_CHARS_RE.test(source)) {
    throw new Error(`Invalid CSP source: contains disallowed characters`)
  }
}

function assertSafeCspNonce(nonce: string): void {
  if (typeof nonce !== 'string' || nonce.length === 0 || UNSAFE_HEADER_CHARS_RE.test(nonce) || /[\s']/.test(nonce)) {
    throw new Error('Invalid CSP nonce: contains disallowed characters')
  }
}

function isSafeOriginHeader(origin: string): boolean {
  return origin.length > 0 && !UNSAFE_HEADER_CHARS_RE.test(origin)
}

// Content Security Policy
export class ContentSecurityPolicy {
  private directives: CSPDirectives

  constructor(directives: CSPDirectives = {}) {
    const merged: CSPDirectives = {
      'default-src': ['\'self\''],
      ...directives,
    }
    for (const value of Object.values(merged)) {
      if (Array.isArray(value)) {
        for (const source of value) assertSafeCspSource(source)
      }
    }
    this.directives = merged
  }

  /**
   * Add source to directive
   */
  addSource(directive: keyof CSPDirectives, source: string): this {
    assertSafeCspSource(source)
    const current = this.directives[directive] as string[] | undefined
    if (Array.isArray(current)) {
      if (!current.includes(source)) {
        current.push(source)
      }
    }
    else {
      (this.directives[directive] as string[]) = [source]
    }
    return this
  }

  /**
   * Remove source from directive
   */
  removeSource(directive: keyof CSPDirectives, source: string): this {
    const current = this.directives[directive] as string[] | undefined
    if (Array.isArray(current)) {
      const index = current.indexOf(source)
      if (index > -1) {
        current.splice(index, 1)
      }
    }
    return this
  }

  /**
   * Generate CSP header string
   */
  toString(): string {
    const parts: string[] = []

    for (const [directive, value] of Object.entries(this.directives)) {
      if (value === true) {
        parts.push(directive)
      }
      else if (Array.isArray(value) && value.length > 0) {
        parts.push(`${directive} ${value.join(' ')}`)
      }
    }

    return parts.join('; ')
  }

  /**
   * Generate a cryptographically secure 128-bit Base64 nonce for inline scripts/styles.
   */
  static generateNonce(): string {
    const bytes = new Uint8Array(16)
    if (typeof globalThis.crypto !== 'undefined' && typeof globalThis.crypto.getRandomValues === 'function') {
      globalThis.crypto.getRandomValues(bytes)
    }
    else {
      throw new Error('Cryptographically secure RNG (crypto.getRandomValues) is unavailable')
    }
    return uint8ToBase64(bytes)
  }

  /**
   * Create strict CSP for production.
   * Disallows `'unsafe-inline'` for both scripts and styles, and omits the
   * deprecated `block-all-mixed-content` directive (superseded by
   * `upgrade-insecure-requests`).
   */
  static strict(options: { nonce?: string } = {}): ContentSecurityPolicy {
    const scriptSrc = ['\'self\'']
    const styleSrc = ['\'self\'']
    if (options.nonce !== undefined) {
      assertSafeCspNonce(options.nonce)
      scriptSrc.push(`'nonce-${options.nonce}'`)
      styleSrc.push(`'nonce-${options.nonce}'`)
    }
    return new ContentSecurityPolicy({
      'default-src': ['\'self\''],
      'script-src': scriptSrc,
      'style-src': styleSrc,
      'img-src': ['\'self\'', 'data:', 'https:'],
      'font-src': ['\'self\''],
      'connect-src': ['\'self\''],
      'object-src': ['\'none\''],
      'frame-ancestors': ['\'none\''],
      'base-uri': ['\'self\''],
      'form-action': ['\'self\''],
      'upgrade-insecure-requests': true,
    })
  }

  /**
   * Create a relaxed CSP suitable for local development. Refuses to run when
   * NODE_ENV is set to "production" (or CRAFT_ENV/APP_ENV are) so the relaxed
   * preset cannot accidentally ship.
   *
   * `script-src` defaults to `'self' 'strict-dynamic'` (with the supplied
   * `nonce`, if any) — `'unsafe-inline'` is not included by default.
   * Pass `{ allowUnsafeInline: true }` if your dev workflow truly needs it.
   */
  static development(options: { nonce?: string; allowUnsafeInline?: boolean } = {}): ContentSecurityPolicy {
    if (typeof process !== 'undefined') {
      const env = process.env || {}
      const value = (env.NODE_ENV || env.CRAFT_ENV || env.APP_ENV || '').toLowerCase()
      if (value === 'production' || value === 'prod') {
        throw new Error(
          '[Craft] ContentSecurityPolicy.development() cannot be used in production. '
          + 'Call ContentSecurityPolicy.strict() instead.',
        )
      }
    }
    const scriptSrc: string[] = ['\'self\'', '\'strict-dynamic\'']
    if (options.nonce !== undefined) {
      assertSafeCspNonce(options.nonce)
      scriptSrc.push(`'nonce-${options.nonce}'`)
    }
    if (options.allowUnsafeInline) scriptSrc.push('\'unsafe-inline\'')
    return new ContentSecurityPolicy({
      'default-src': ['\'self\''],
      'script-src': scriptSrc,
      'style-src': ['\'self\'', '\'unsafe-inline\''],
      'img-src': ['\'self\'', 'data:', 'blob:'],
      'connect-src': ['\'self\'', 'ws:', 'wss:', 'http://localhost:*', 'http://127.0.0.1:*'],
    })
  }
}

// CORS Handler
export class CORSHandler {
  private config: CORSConfig

  constructor(config: CORSConfig = {}) {
    this.config = {
      origin: true,
      methods: ['GET', 'HEAD', 'PUT', 'PATCH', 'POST', 'DELETE'],
      allowedHeaders: ['Content-Type', 'Authorization'],
      credentials: false,
      maxAge: 86400,
      optionsSuccessStatus: 204,
      ...config,
    }
  }

  /**
   * Get CORS headers for a request
   */
  getHeaders(requestOrigin?: string): Record<string, string> {
    const headers: Record<string, string> = {
      Vary: 'Origin',
    }

    const origin = this.getAllowedOrigin(requestOrigin)
    if (origin) {
      headers['Access-Control-Allow-Origin'] = origin
      if (this.config.credentials) {
        headers['Access-Control-Allow-Credentials'] = 'true'
      }
    }

    if (this.config.exposedHeaders?.length) {
      headers['Access-Control-Expose-Headers'] = this.config.exposedHeaders.join(', ')
    }

    return headers
  }

  /**
   * Get preflight headers
   */
  getPreflightHeaders(requestOrigin?: string): Record<string, string> {
    const headers = this.getHeaders(requestOrigin)

    if (this.config.methods?.length) {
      headers['Access-Control-Allow-Methods'] = this.config.methods.join(', ')
    }

    if (this.config.allowedHeaders?.length) {
      headers['Access-Control-Allow-Headers'] = this.config.allowedHeaders.join(', ')
    }

    if (this.config.maxAge) {
      headers['Access-Control-Max-Age'] = String(this.config.maxAge)
    }

    return headers
  }

  private getAllowedOrigin(requestOrigin?: string): string | null {
    const { origin, credentials } = this.config
    const requireExplicitOrigin = credentials === true

    if (requestOrigin !== undefined && !isSafeOriginHeader(requestOrigin)) {
      return null
    }

    if (origin === true) {
      // Never echo an arbitrary untrusted request origin when credentials are enabled.
      if (requireExplicitOrigin) return null
      return requestOrigin || '*'
    }

    if (origin === false) {
      return null
    }

    if (typeof origin === 'string') {
      if (!isSafeOriginHeader(origin)) return null
      if (requireExplicitOrigin && origin === '*') return null
      if (requestOrigin && origin !== '*' && requestOrigin !== origin) return null
      return origin
    }

    if (origin instanceof RegExp) {
      if (requestOrigin) {
        origin.lastIndex = 0
        if (origin.test(requestOrigin)) {
          return requestOrigin
        }
      }
      return null
    }

    if (Array.isArray(origin)) {
      if (!requestOrigin) return null
      const matched = origin.some((entry) => {
        if (typeof entry === 'string') {
          return isSafeOriginHeader(entry) && entry === requestOrigin
        }
        entry.lastIndex = 0
        return entry.test(requestOrigin)
      })
      return matched ? requestOrigin : null
    }

    if (typeof origin === 'function') {
      const allowed = origin(requestOrigin || '')
      if (!allowed) return null
      if (requireExplicitOrigin) return requestOrigin || null
      return requestOrigin || '*'
    }

    return null
  }
}

/**
 * ASCII-only lowercasing preserving 1:1 UTF-16 index mapping so Unicode
 * characters whose `.toLowerCase()` expands (such as `\u0130`) cannot skew
 * character offsets during HTML scanning.
 */
function asciiLower(input: string): string {
  return input.replace(/[A-Z]/g, ch => String.fromCharCode(ch.charCodeAt(0) + 32))
}

function isRawTextCloseBoundary(code: number): boolean {
  return code === 62 // >
    || code === 47 // /
    || code === 32 // space
    || code === 9 // \t
    || code === 10 // \n
    || code === 13 // \r
    || code === 12 // \f
}

/**
 * Strip HTML tags and comments using an O(n) tokenizer state machine.
 * Handles quoted `>` inside attribute values, HTML comments (`<!-- ... -->`),
 * unclosed tags at EOF, nested `<` sequences, and `<script>` / `<style>` bodies.
 */
function stripHtmlStateMachine(input: string): string {
  const len = input.length
  let out = ''
  let i = 0
  let rawTextTag: 'script' | 'style' | null = null
  let lowerInput: string | null = null

  const isTagStartChar = (code: number): boolean =>
    (code >= 65 && code <= 90) // A-Z
    || (code >= 97 && code <= 122) // a-z
    || code === 47 // /
    || code === 33 // !
    || code === 63 // ?

  while (i < len) {
    if (rawTextTag !== null) {
      if (lowerInput === null) lowerInput = asciiLower(input)
      const closeNeedle = `</${rawTextTag}`
      let searchFrom = i
      let matchedEnd = -1
      while (searchFrom < len) {
        const closeIdx = lowerInput.indexOf(closeNeedle, searchFrom)
        if (closeIdx === -1) break
        const afterNameIdx = closeIdx + closeNeedle.length
        if (afterNameIdx === len || isRawTextCloseBoundary(input.charCodeAt(afterNameIdx))) {
          matchedEnd = afterNameIdx
          break
        }
        searchFrom = afterNameIdx
      }
      if (matchedEnd === -1) {
        // Unclosed <script>/<style> — discard everything through EOF.
        break
      }
      i = matchedEnd
      while (i < len && input[i] !== '>') i++
      if (i < len) i++
      rawTextTag = null
      continue
    }

    if (input[i] !== '<') {
      out += input[i]
      i++
      continue
    }

    // HTML comment: <!-- ... --> (or unclosed to EOF)
    if (input.startsWith('<!--', i)) {
      const end = input.indexOf('-->', i + 4)
      if (end === -1) break
      i = end + 3
      continue
    }

    const nextCode = i + 1 < len ? input.charCodeAt(i + 1) : -1
    if (nextCode === 60) {
      // Nested '<' (e.g. `<<script>`) — drop the stray '<' so it can never form a new tag.
      i++
      continue
    }
    if (!isTagStartChar(nextCode)) {
      out += '<'
      i++
      continue
    }

    // Parse tag name to detect `<script>` / `<style>` raw-text elements.
    const tagStart = i + 1
    let tagNameEnd = tagStart
    while (tagNameEnd < len) {
      const c = input.charCodeAt(tagNameEnd)
      if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57)) {
        tagNameEnd++
      }
      else {
        break
      }
    }
    const tagName = input.slice(tagStart, tagNameEnd).toLowerCase()

    // Advance through tag body respecting quoted attribute values.
    i++
    let quote: '"' | '\'' | null = null
    let selfClosing = false
    while (i < len) {
      const ch = input[i]
      if (quote !== null) {
        if (ch === quote) quote = null
      }
      else if (ch === '"' || ch === '\'') {
        quote = ch
      }
      else if (ch === '>') {
        selfClosing = i > 0 && input[i - 1] === '/'
        i++
        break
      }
      i++
    }

    // HTML5 never treats <script/> or <style/> as self-closing raw-text elements.
    if (tagName === 'script' || tagName === 'style') {
      rawTextTag = tagName
    }
  }

  return out
}

// Input Validation
export const validators = {
  /**
   * Validate email. Best-effort regex aligned with HTML5's `<input type=email>` validator.
   */
  email: (value: string): boolean => {
    if (typeof value !== 'string' || value.length === 0 || value.length > 254) return false
    const emailRegex = /^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$/
    if (!emailRegex.test(value)) return false
    if (value.includes('..')) return false
    const local = value.slice(0, value.lastIndexOf('@'))
    if (local.startsWith('.') || local.endsWith('.')) return false
    return true
  },

  /**
   * Validate URL. Restricts allowed protocols to `http:` and `https:` by default.
   */
  url: (value: string, allowedProtocols: readonly string[] = ['http:', 'https:']): boolean => {
    try {
      const parsed = new URL(value)
      return allowedProtocols.includes(parsed.protocol)
    }
    catch {
      return false
    }
  },

  /**
   * Validate UUID (versions 1–8 per RFC 9562).
   */
  uuid: (value: string): boolean => {
    const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
    return uuidRegex.test(value)
  },

  /**
   * Validate integer
   */
  integer: (value: string | number): boolean => {
    if (typeof value === 'string') {
      if (value.trim() === '') return false
      return Number.isInteger(Number(value))
    }
    if (typeof value === 'number') {
      return Number.isInteger(value)
    }
    return false
  },

  /**
   * Validate range
   */
  range:
    (min: number, max: number) =>
    (value: number): boolean => {
      return value >= min && value <= max
    },

  /**
   * Validate length
   */
  length:
    (min: number, max?: number) =>
    (value: string): boolean => {
      return value.length >= min && (max === undefined || value.length <= max)
    },

  /**
   * Validate alphanumeric
   */
  alphanumeric: (value: string): boolean => {
    return /^[a-zA-Z0-9]+$/.test(value)
  },

  /**
   * Validate no script tags (basic XSS prevention).
   */
  noScript: (value: string): boolean => {
    const decoded = value
      .replace(/&#x([0-9a-f]+);?/gi, (_, hex) => {
        const cp = Number.parseInt(hex, 16)
        return Number.isInteger(cp) && cp >= 0 && cp <= 0x10FFFF ? String.fromCodePoint(cp) : ''
      })
      .replace(/&#([0-9]+);?/g, (_, dec) => {
        const cp = Number.parseInt(dec, 10)
        return Number.isInteger(cp) && cp >= 0 && cp <= 0x10FFFF ? String.fromCodePoint(cp) : ''
      })
    for (const candidate of [value, decoded]) {
      if (/<\s*script\b/i.test(candidate)) return false
      if (/(?:^|[\s"'`=:(])(?:javascript|vbscript|data)\s*:/i.test(candidate.replace(/[\u0000-\u0020]+/g, ' '))) return false
      if (/(?:[\s/"'`])on[a-z]+\s*=/i.test(candidate)) return false
    }
    return true
  },

  /**
   * Validate no SQL injection patterns
   */
  noSqlInjection: (value: string): boolean => {
    const patterns = [
      /(%27)|(')|(--)|(%23)|(#)/i,
      /((%3D)|(=))[^\n]*((%27)|(')|(--)|(%3B)|(;))/i,
      /\w*((%27)|('))((%6F)|o|(%4F))((%72)|r|(%52))/i,
    ]
    return !patterns.some(p => p.test(value))
  },
}

// Sanitizers
export const sanitizers = {
  /**
   * Escape HTML
   */
  escapeHtml: (value: string): string => {
    return value
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#x27;')
  },

  /**
   * Strip HTML tags, comments, and script/style elements using a linear-time state machine.
   */
  stripHtml: (value: string): string => {
    return stripHtmlStateMachine(value)
  },

  /**
   * Normalize whitespace
   */
  normalizeWhitespace: (value: string): string => {
    return value.replace(/\s+/g, ' ').trim()
  },

  /**
   * Remove non-printable control characters while preserving Unicode text and emoji.
   */
  removeNonPrintable: (value: string): string => {
    return value.replace(/\p{C}/gu, '')
  },

  /**
   * Escape SQL (basic - prefer parameterized queries)
   */
  escapeSql: (value: string): string => {
    return value.replace(/'/g, '\'\'').replace(/\\/g, '\\\\')
  },
}

// Rate Limiter
export class RateLimiter {
  private requests: Map<string, number[]> = new Map()

  constructor(
    private windowMs: number = 60000,
    private maxRequests: number = 100,
    private maxKeys: number = 4096,
  ) {}

  /**
   * Check if request is allowed
   */
  isAllowed(key: string): boolean {
    const now = Date.now()
    const windowStart = now - this.windowMs

    let timestamps = this.requests.get(key) || []
    timestamps = timestamps.filter(t => t > windowStart)

    if (timestamps.length >= this.maxRequests) {
      this.requests.delete(key)
      this.requests.set(key, timestamps)
      return false
    }

    timestamps.push(now)
    this.requests.delete(key)
    this.requests.set(key, timestamps)

    if (this.requests.size > this.maxKeys) {
      for (const [k, ts] of this.requests) {
        const pruned = ts.filter(t => t > windowStart)
        if (pruned.length === 0) this.requests.delete(k)
        else if (pruned.length !== ts.length) this.requests.set(k, pruned)
      }
      while (this.requests.size > this.maxKeys) {
        const oldest = this.requests.keys().next().value
        if (oldest === undefined) break
        this.requests.delete(oldest)
      }
    }

    return true
  }

  /**
   * Get remaining requests
   */
  getRemaining(key: string): number {
    const now = Date.now()
    const windowStart = now - this.windowMs
    const timestamps = (this.requests.get(key) || []).filter(t => t > windowStart)
    return Math.max(0, this.maxRequests - timestamps.length)
  }

  /**
   * Reset limit for key
   */
  reset(key: string): void {
    this.requests.delete(key)
  }
}

const browserSecurityExports: {
  ContentSecurityPolicy: typeof ContentSecurityPolicy
  CORSHandler: typeof CORSHandler
  validators: typeof validators
  sanitizers: typeof sanitizers
  RateLimiter: typeof RateLimiter
} = {
  ContentSecurityPolicy,
  CORSHandler,
  validators,
  sanitizers,
  RateLimiter,
}

export default browserSecurityExports
