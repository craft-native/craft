/**
 * Native camera payment-card entry capability (#662).
 *
 * Recognizes card number, expiration date, and (when explicitly requested and
 * supported via a deliberate second-side capture) printed CVC on device.
 * Scanning never saves or charges a card; apps must let the user review and
 * edit fields before handing them to their payment provider's tokenizer.
 */

export type CardScannerField = 'number' | 'expiry' | 'cvc'

export type CardScannerErrorCode =
  | 'CAPABILITY_DISABLED'
  | 'PERMISSION_DENIED'
  | 'UNAVAILABLE'
  | 'CANCELLED'
  | 'PRESENTATION_FAILED'
  | 'INVALID_ARGUMENT'

export interface CardScannerSupport {
  /** Whether this host and device can run on-device camera card scanning. */
  supported: boolean
  /** Fields the host can attempt to read on device. */
  fields: CardScannerField[]
  /** Whether the host supports a deliberate second-side capture step for printed CVC. */
  supportsBackSideCvc: boolean
  /** Machine-readable explanation when `supported` is `false`. */
  reason?: string
}

export interface CardScanOptions {
  /**
   * When `true` and supported by the host, offer a deliberate second-side
   * capture step for a printed CVC after reading the front of the card.
   * Hosts never infer a security code from front-side text alone.
   */
  captureCvc?: boolean
  /**
   * When `true` (default), expose a manual-entry button inside the native
   * scanner UI that resolves with `{ cancelled: true, manualFallback: true }`.
   */
  allowManualFallback?: boolean
  /** Optional navigation title for the scanner sheet. */
  title?: string
  /** Optional prompt shown during the deliberate back-side CVC capture step. */
  backSidePrompt?: string
  /** Optional abort signal to cancel an active scan request. */
  signal?: AbortSignal
}

export interface CardScanResult {
  /** `true` when the user cancelled or switched to manual entry before accepting a scan. */
  cancelled: boolean
  /** Digits-only primary account number when confidently read and Luhn-valid. */
  number?: string
  /** Two-digit calendar month (1-12) when confidently read. */
  expiryMonth?: number
  /** Four-digit calendar year (e.g. 2029) when confidently read. */
  expiryYear?: number
  /** Printed security code when deliberately captured on the supported back-side step. */
  cvc?: string
  /** Exact subset of fields confidently captured on device. */
  capturedFields: CardScannerField[]
  /**
   * `true` when the scan completed without cancelling, yet did not capture all
   * requested fields (e.g. number without expiry, or front-only when `captureCvc`
   * was requested).
   */
  partial: boolean
  /** `true` when the user chose manual entry from the scanner UI. */
  manualFallback?: boolean
}

export interface CardScannerAPI {
  isSupported(): Promise<CardScannerSupport>
  scan(options?: CardScanOptions): Promise<CardScanResult>
}

interface NativeCardScannerBridge {
  isSupported?: () => Promise<Partial<CardScannerSupport>>
  scan?: (options?: CardScanOptions) => Promise<Partial<CardScanResult>>
  cancel?: () => Promise<void> | void
}

function createScannerError(code: CardScannerErrorCode, message: string): Error & { code: CardScannerErrorCode } {
  const error = new Error(message) as Error & { code: CardScannerErrorCode }
  error.code = code
  return error
}

function getNativeCardScanner(): NativeCardScannerBridge | undefined {
  const root = globalThis as { craft?: { cardScanner?: NativeCardScannerBridge } }
  return root.craft?.cardScanner
}

/** Standard Mod-10 Luhn checksum validation for 13-19 digit PANs. */
export function isValidLuhn(digits: string): boolean {
  if (!/^\d{13,19}$/.test(digits)) return false
  let sum = 0
  let doubleDigit = false
  for (let i = digits.length - 1; i >= 0; i -= 1) {
    let digit = digits.charCodeAt(i) - 48
    if (doubleDigit) {
      digit *= 2
      if (digit > 9) digit -= 9
    }
    sum += digit
    doubleDigit = !doubleDigit
  }
  return sum % 10 === 0
}

/** Expected security-code digit count (4 for American Express 34/37, 3 otherwise). */
export function expectedCvcLength(cardNumber?: string): 3 | 4 {
  if (!cardNumber) return 3
  const digits = cardNumber.replace(/\D/g, '')
  return /^3[47]/.test(digits) ? 4 : 3
}

/**
 * Extracts a Luhn-valid payment card number from OCR text lines.
 * Only inspects digit-grouped sequences (13-19 digits, allowing spaces/hyphens).
 */
export function extractCardNumber(lines: readonly string[]): string | undefined {
  const candidates: string[] = []
  for (const raw of lines) {
    const line = raw.trim()
    if (!line) continue
    const matches = line.match(/(?:\d[\s-]?){13,19}/g)
    if (matches) {
      for (const match of matches) {
        const digits = match.replace(/\D/g, '')
        if (digits.length >= 13 && digits.length <= 19) candidates.push(digits)
      }
    }
  }
  // Also allow vertical/split 4-digit rows when OCR breaks a 16-digit PAN across adjacent lines.
  const fourDigitGroups = lines.map(l => l.trim()).filter(l => /^\d{4}$/.test(l))
  if (fourDigitGroups.length === 4) {
    candidates.push(fourDigitGroups.join(''))
  }
  for (const digits of candidates) {
    if (isValidLuhn(digits)) return digits
  }
  return undefined
}

/**
 * Extracts an expiration month/year from OCR text lines.
 * Prefers dates marked with EXP / THRU / EXPIRES over VALID FROM / SINCE.
 */
export function extractCardExpiry(
  lines: readonly string[],
  referenceYear: number = new Date().getFullYear(),
): { month: number, year: number } | undefined {
  const minYear = referenceYear - 1
  const maxYear = referenceYear + 25
  const pattern = /\b(0?[1-9]|1[0-2])\s*[/\-]\s*(\d{2}|\d{4})\b/g

  interface Candidate { month: number, year: number, priority: number }
  const found: Candidate[] = []

  for (const raw of lines) {
    const upper = raw.toUpperCase()
    const isValidFrom = /\b(?:VALID\s+FROM|MEMBER\s+SINCE|SINCE|ISSUED)\b/.test(upper)
      && !/\b(?:EXP|EXPIRES|THRU|UNTIL|END)\b/.test(upper)
    const isExplicitExpiry = /\b(?:EXP|EXPIRES|GOOD\s+THRU|VALID\s+THRU|THRU|UNTIL)\b/.test(upper)

    pattern.lastIndex = 0
    for (let match = pattern.exec(raw); match !== null; match = pattern.exec(raw)) {
      const month = Number(match[1])
      const rawYear = match[2]!
      const year = rawYear.length === 2 ? 2000 + Number(rawYear) : Number(rawYear)
      if (!Number.isInteger(month) || month < 1 || month > 12) continue
      if (!Number.isInteger(year) || year < minYear || year > maxYear) continue
      const priority = isExplicitExpiry ? 3 : isValidFrom ? 1 : 2
      found.push({ month, year, priority })
    }
  }

  if (found.length === 0) return undefined
  // Prefer explicit expiry markers; among equal priority pick the latest date
  // (when a card shows both Valid From and Valid Thru on one line).
  found.sort((a, b) => (b.priority - a.priority) || (b.year - a.year) || (b.month - a.month))
  return { month: found[0]!.month, year: found[0]!.year }
}

/**
 * Extracts a printed security code strictly from deliberate back-side OCR lines.
 * Never infers a CVC from front-side text and rejects numbers that appear inside
 * the card number or expiry date.
 */
export function extractBackSideCvc(
  backSideLines: readonly string[],
  cardNumber?: string,
): string | undefined {
  const wantLength = expectedCvcLength(cardNumber)
  const cleanPan = cardNumber?.replace(/\D/g, '') ?? ''
  const labelledPattern = new RegExp(`\\b(?:CVC|CVV|CID|CSC|SECURITY\\s*CODE)\\b[^\\d]{0,8}(\\d{${wantLength}})\\b`, 'i')
  const trailingCodePattern = new RegExp(`(?:^|\\s)(\\d{${wantLength}})$`)

  for (const raw of backSideLines) {
    const line = raw.trim()
    if (!line) continue
    const labelled = labelledPattern.exec(line)
    if (labelled?.[1]) {
      return labelled[1]
    }
  }

  // Signature-strip printed code (e.g. last 4 PAN digits followed by a space and the 3-digit CVC,
  // or an isolated standalone 3/4-digit number on its own line).
  for (const raw of backSideLines) {
    const line = raw.trim()
    if (!line) continue
    // Skip lines that look like phone numbers, dates, or full card numbers.
    if (/[/-]\d{2,4}/.test(line) || /\d{3}[.-]\d{3}[.-]\d{4}/.test(line)) continue
    if (new RegExp(`^\\d{${wantLength}}$`).test(line)) {
      if (!cleanPan || !cleanPan.endsWith(line)) return line
    }
    if (cleanPan.length >= 4 && line.startsWith(cleanPan.slice(-4))) {
      const trailing = trailingCodePattern.exec(line)
      if (trailing?.[1]) return trailing[1]
    }
  }
  return undefined
}

/**
 * Produces a log-safe diagnostic summary with full PAN and CVC stripped.
 * Never logs or retains full card numbers, security codes, or camera frames.
 */
export function redactCardScanResult(result: CardScanResult): {
  cancelled: boolean
  capturedFields: CardScannerField[]
  partial: boolean
  manualFallback: boolean
  last4?: string
  hasExpiry: boolean
  hasCvc: boolean
} {
  const digits = result.number?.replace(/\D/g, '')
  return {
    cancelled: result.cancelled,
    capturedFields: [...result.capturedFields],
    partial: result.partial,
    manualFallback: Boolean(result.manualFallback),
    ...(digits && digits.length >= 4 ? { last4: digits.slice(-4) } : {}),
    hasExpiry: typeof result.expiryMonth === 'number' && typeof result.expiryYear === 'number',
    hasCvc: typeof result.cvc === 'string' && result.cvc.length > 0,
  }
}

/** Normalizes and validates a raw host scan payload into a canonical `CardScanResult`. */
export function normalizeCardScanResult(raw: unknown, captureCvc: boolean = false): CardScanResult {
  const record = (raw && typeof raw === 'object' ? raw : {}) as Partial<CardScanResult>
  if (record.cancelled) {
    return {
      cancelled: true,
      capturedFields: [],
      partial: false,
      ...(record.manualFallback ? { manualFallback: true } : {}),
    }
  }
  const cleanNumber = typeof record.number === 'string' ? record.number.replace(/\D/g, '') : undefined
  const number = cleanNumber && isValidLuhn(cleanNumber) ? cleanNumber : undefined
  const month = typeof record.expiryMonth === 'number' && Number.isInteger(record.expiryMonth)
    && record.expiryMonth >= 1 && record.expiryMonth <= 12
    ? record.expiryMonth
    : undefined
  const year = typeof record.expiryYear === 'number' && Number.isInteger(record.expiryYear)
    && record.expiryYear >= 2000 && record.expiryYear <= 2100
    ? record.expiryYear
    : undefined
  const hasExpiry = month !== undefined && year !== undefined
  const expectedCvc = expectedCvcLength(number)
  const cleanCvc = typeof record.cvc === 'string' ? record.cvc.replace(/\D/g, '') : undefined
  const cvc = captureCvc && cleanCvc && cleanCvc.length === expectedCvc ? cleanCvc : undefined

  const capturedFields: CardScannerField[] = []
  if (number) capturedFields.push('number')
  if (hasExpiry) capturedFields.push('expiry')
  if (cvc) capturedFields.push('cvc')

  const requiredCount = captureCvc ? 3 : 2
  const partial = capturedFields.length < requiredCount

  return {
    cancelled: false,
    ...(number ? { number } : {}),
    ...(hasExpiry ? { expiryMonth: month, expiryYear: year } : {}),
    ...(cvc ? { cvc } : {}),
    capturedFields,
    partial,
  }
}

/** Cross-platform native camera card scanner capability (`craft.cardScanner`). */
export const cardScanner: CardScannerAPI = {
  async isSupported(): Promise<CardScannerSupport> {
    const native = getNativeCardScanner()
    if (!native?.isSupported) {
      return {
        supported: false,
        fields: [],
        supportsBackSideCvc: false,
        reason: 'UNSUPPORTED_PLATFORM',
      }
    }
    const raw = await native.isSupported()
    const validFields = Array.isArray(raw?.fields)
      ? raw.fields.filter((f): f is CardScannerField => f === 'number' || f === 'expiry' || f === 'cvc')
      : []
    return {
      supported: Boolean(raw?.supported),
      fields: validFields,
      supportsBackSideCvc: Boolean(raw?.supportsBackSideCvc),
      ...(typeof raw?.reason === 'string' && raw.reason.length > 0 ? { reason: raw.reason } : {}),
    }
  },

  async scan(options: CardScanOptions = {}): Promise<CardScanResult> {
    if (options.captureCvc !== undefined && typeof options.captureCvc !== 'boolean') {
      throw createScannerError('INVALID_ARGUMENT', 'captureCvc must be a boolean')
    }
    if (options.allowManualFallback !== undefined && typeof options.allowManualFallback !== 'boolean') {
      throw createScannerError('INVALID_ARGUMENT', 'allowManualFallback must be a boolean')
    }
    if (options.signal?.aborted) {
      throw createScannerError('CANCELLED', 'Card scan cancelled')
    }
    const native = getNativeCardScanner()
    if (!native?.scan) {
      throw createScannerError('UNAVAILABLE', 'Native camera card scanning is not supported on this platform')
    }

    const { signal, ...wireOptions } = options
    const captureCvc = Boolean(wireOptions.captureCvc)
    const bridgeCall = native.scan(signal ? { ...wireOptions, signal } : wireOptions)

    if (!signal) {
      return normalizeCardScanResult(await bridgeCall, captureCvc)
    }

    return await new Promise<CardScanResult>((resolve, reject) => {
      let settled = false
      const onAbort = () => {
        if (settled) return
        settled = true
        void Promise.resolve(native.cancel?.()).catch(() => {})
        reject(createScannerError('CANCELLED', 'Card scan cancelled'))
      }
      signal.addEventListener('abort', onAbort, { once: true })
      bridgeCall.then(
        (raw) => {
          if (settled) return
          settled = true
          signal.removeEventListener('abort', onAbort)
          resolve(normalizeCardScanResult(raw, captureCvc))
        },
        (err) => {
          if (settled) return
          settled = true
          signal.removeEventListener('abort', onAbort)
          reject(err)
        },
      )
    })
  },
}
