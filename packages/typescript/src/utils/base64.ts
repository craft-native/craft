/**
 * Unified fast Base64 encoding/decoding helpers shared across the SDK.
 *
 * Uses native `Uint8Array.prototype.toBase64` / `Uint8Array.fromBase64` when
 * available, falls back to `Buffer` in Node/Bun, and finally to chunked
 * `btoa` / `atob` in older browsers.
 */

type Uint8WithBase64 = Uint8Array & { toBase64?: () => string }
type Uint8ConstructorWithBase64 = typeof Uint8Array & { fromBase64?: (input: string) => Uint8Array }

const CHUNK_SIZE = 0x8000
const STRICT_BASE64_RE = /^[A-Za-z0-9+/]*={0,2}$/

/**
 * Encode a `Uint8Array` as a standard Base64 string.
 */
export function uint8ToBase64(bytes: Uint8Array): string {
  const native = bytes as Uint8WithBase64
  if (typeof native.toBase64 === 'function') {
    return native.toBase64()
  }
  if (typeof Buffer !== 'undefined') {
    return Buffer.from(bytes.buffer, bytes.byteOffset, bytes.byteLength).toString('base64')
  }
  const chunks: string[] = []
  for (let i = 0; i < bytes.byteLength; i += CHUNK_SIZE) {
    chunks.push(String.fromCharCode(...bytes.subarray(i, i + CHUNK_SIZE)))
  }
  return btoa(chunks.join(''))
}

/**
 * Decode a standard Base64 string into a `Uint8Array`.
 * Throws `SyntaxError` (or `DOMException` on older browsers) on malformed input.
 */
export function base64ToUint8(base64: string): Uint8Array {
  const ctor = Uint8Array as Uint8ConstructorWithBase64
  if (typeof ctor.fromBase64 === 'function') {
    return ctor.fromBase64(base64)
  }
  if (typeof Buffer !== 'undefined') {
    const cleaned = base64.replace(/[\t\n\f\r ]+/g, '')
    if (cleaned.length % 4 === 1 || !STRICT_BASE64_RE.test(cleaned)) {
      throw new SyntaxError('Invalid base64 input')
    }
    const buf = Buffer.from(cleaned, 'base64')
    return new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength)
  }
  const binary = atob(base64)
  const bytes = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i)
  }
  return bytes
}

/**
 * Encode an `ArrayBuffer` or `Uint8Array` as a standard Base64 string.
 */
export function arrayBufferToBase64(data: ArrayBuffer | Uint8Array): string {
  return uint8ToBase64(data instanceof Uint8Array ? data : new Uint8Array(data))
}

/**
 * Decode a standard Base64 string into an owned `ArrayBuffer`.
 */
export function base64ToArrayBuffer(base64: string): ArrayBuffer {
  const bytes = base64ToUint8(base64)
  if (bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength) {
    return bytes.buffer as ArrayBuffer
  }
  return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer
}
