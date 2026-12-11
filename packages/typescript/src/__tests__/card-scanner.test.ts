import { afterEach, describe, expect, it } from 'bun:test'
import {
  cardScanner,
  expectedCvcLength,
  extractBackSideCvc,
  extractCardExpiry,
  extractCardNumber,
  isValidLuhn,
  normalizeCardScanResult,
  redactCardScanResult,
} from '../api/card-scanner'

const originalCraft = (globalThis as { craft?: unknown }).craft

afterEach(() => {
  if (originalCraft === undefined) {
    delete (globalThis as { craft?: unknown }).craft
  }
  else {
    ;(globalThis as { craft?: unknown }).craft = originalCraft
  }
})

describe('card-scanner OCR parsing, validation, and redaction (#662)', () => {
  it('validates Luhn checksums and extracts formatted Visa and Amex card numbers', () => {
    expect(isValidLuhn('4242424242424242')).toBe(true)
    expect(isValidLuhn('378282246310005')).toBe(true)
    expect(isValidLuhn('4242424242424241')).toBe(false)
    expect(isValidLuhn('1234')).toBe(false)

    expect(extractCardNumber(['BANK CORP', '4242 4242 4242 4242', 'EXP 08/29'])).toBe('4242424242424242')
    expect(extractCardNumber(['AMERICAN EXPRESS', '3782 822463 10005', 'VALID THRU 11/28'])).toBe('378282246310005')
    expect(extractCardNumber(['4242', '4242', '4242', '4242'])).toBe('4242424242424242')
    expect(extractCardNumber(['4242 4242 4242 4241'])).toBeUndefined()
  })

  it('extracts expiry dates and prefers EXP/THRU over VALID FROM', () => {
    expect(extractCardExpiry(['VALID FROM 01/25', 'VALID THRU 08/29'], 2026)).toEqual({ month: 8, year: 2029 })
    expect(extractCardExpiry(['EXP 12/2030'], 2026)).toEqual({ month: 12, year: 2030 })
    expect(extractCardExpiry(['04-28'], 2026)).toEqual({ month: 4, year: 2028 })
    expect(extractCardExpiry(['13/29', '00/29'], 2026)).toBeUndefined()
  })

  it('extracts printed CVC strictly from deliberate back-side lines without guessing', () => {
    expect(expectedCvcLength('4242424242424242')).toBe(3)
    expect(expectedCvcLength('378282246310005')).toBe(4)

    expect(extractBackSideCvc(['AUTHORIZED SIGNATURE', 'CVC 734'], '4242424242424242')).toBe('734')
    expect(extractBackSideCvc(['4242 819'], '4242424242424242')).toBe('819')
    expect(extractBackSideCvc(['CID 1234'], '378282246310005')).toBe('1234')
    // Must not mistake customer-service phone numbers or expiry dates for CVC.
    expect(extractBackSideCvc(['CALL 800-555-0199', 'EXP 08/29'], '4242424242424242')).toBeUndefined()
    // Must not treat trailing digits of the PAN alone as a CVC.
    expect(extractBackSideCvc(['242'], '4242424242424242')).toBeUndefined()
  })

  it('normalizes partial results explicitly and strips unrequested CVC', () => {
    const partialFront = normalizeCardScanResult({
      cancelled: false,
      number: '4242 4242 4242 4242',
    }, false)
    expect(partialFront).toEqual({
      cancelled: false,
      number: '4242424242424242',
      capturedFields: ['number'],
      partial: true,
    })

    const frontOnlyWhenCvcRequested = normalizeCardScanResult({
      cancelled: false,
      number: '4242424242424242',
      expiryMonth: 8,
      expiryYear: 2029,
    }, true)
    expect(frontOnlyWhenCvcRequested).toEqual({
      cancelled: false,
      number: '4242424242424242',
      expiryMonth: 8,
      expiryYear: 2029,
      capturedFields: ['number', 'expiry'],
      partial: true,
    })

    // Unrequested CVC is never returned even if present in a raw payload.
    const cvcStripped = normalizeCardScanResult({
      cancelled: false,
      number: '4242424242424242',
      expiryMonth: 8,
      expiryYear: 2029,
      cvc: '734',
    }, false)
    expect(cvcStripped.cvc).toBeUndefined()
    expect(cvcStripped.capturedFields).toEqual(['number', 'expiry'])
    expect(cvcStripped.partial).toBe(false)

    // Redaction never leaks full PAN or CVC.
    const full = normalizeCardScanResult({
      cancelled: false,
      number: '4242424242424242',
      expiryMonth: 8,
      expiryYear: 2029,
      cvc: '734',
    }, true)
    const redacted = redactCardScanResult(full)
    expect(JSON.stringify(redacted)).not.toContain('4242424242424242')
    expect(JSON.stringify(redacted)).not.toContain('734')
    expect(redacted).toEqual({
      cancelled: false,
      capturedFields: ['number', 'expiry', 'cvc'],
      partial: false,
      manualFallback: false,
      last4: '4242',
      hasExpiry: true,
      hasCvc: true,
    })
  })

  it('reports unsupported platforms explicitly and handles cancellation via AbortSignal', async () => {
    delete (globalThis as { craft?: unknown }).craft
    const support = await cardScanner.isSupported()
    expect(support).toEqual({
      supported: false,
      fields: [],
      supportsBackSideCvc: false,
      reason: 'UNSUPPORTED_PLATFORM',
    })
    await expect(cardScanner.scan()).rejects.toMatchObject({ code: 'UNAVAILABLE' })

    let cancelCalls = 0
    ;(globalThis as { craft?: unknown }).craft = {
      cardScanner: {
        isSupported: async () => ({
          supported: true,
          fields: ['number', 'expiry', 'cvc'],
          supportsBackSideCvc: true,
        }),
        scan: () => new Promise(() => {}),
        cancel: () => { cancelCalls += 1 },
      },
    }
    expect(await cardScanner.isSupported()).toEqual({
      supported: true,
      fields: ['number', 'expiry', 'cvc'],
      supportsBackSideCvc: true,
    })

    const controller = new AbortController()
    const pending = cardScanner.scan({ captureCvc: true, signal: controller.signal })
    controller.abort()
    await expect(pending).rejects.toMatchObject({ code: 'CANCELLED' })
    expect(cancelCalls).toBe(1)
  })
})
