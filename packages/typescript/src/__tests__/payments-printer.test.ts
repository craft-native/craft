import { describe, expect, test } from 'bun:test'
import {
  encodeKitchenTicketEscPos,
  getNativePaymentCapabilities,
  presentNativePaymentSheet,
  printKitchenTicket,
} from '../api/index.js'

describe('Craft native payments API', () => {
  test('reports unavailable cleanly when no native wallet bridge is mounted', async () => {
    const caps = await getNativePaymentCapabilities()
    expect(caps.available).toBe(false)
    const res = await presentNativePaymentSheet({
      merchantDisplayName: 'Tipami',
      countryCode: 'US',
      currencyCode: 'USD',
      totalCents: 2450,
    })
    expect(res.status).toBe('unavailable')
  })

  test('validates minor-unit totals and delegates to mounted native wallet bridge', async () => {
    const bad = await presentNativePaymentSheet({
      merchantDisplayName: 'Tipami',
      countryCode: 'US',
      currencyCode: 'USD',
      totalCents: 0,
    })
    expect(bad.status).toBe('failed')

    const g = globalThis as Record<string, any>
    g.__craftPayments = {
      canMakePayments: async () => ({ available: true, applePay: true, googlePay: false, paymentSheet: true }),
      presentPaymentSheet: async () => ({ status: 'completed', provider: 'apple_pay', paymentIntentId: 'pi_native_123' }),
    }
    try {
      const caps = await getNativePaymentCapabilities()
      expect(caps.applePay).toBe(true)
      const res = await presentNativePaymentSheet({
        merchantDisplayName: 'Tipami',
        countryCode: 'us',
        currencyCode: 'usd',
        totalCents: 1899,
      })
      expect(res.status).toBe('completed')
      expect(res.paymentIntentId).toBe('pi_native_123')
    }
    finally {
      delete g.__craftPayments
    }
  })
})

describe('Craft ESC/POS kitchen ticket printer API', () => {
  test('encodes valid ESC/POS thermal ticket bytes with header, items, modifiers, and cut', () => {
    const bytes = encodeKitchenTicketEscPos({
      businessName: 'Marisol Cocina',
      orderNumber: 1042,
      orderType: 'DELIVERY',
      placedAtLabel: '2026-11-30 14:10',
      priority: true,
      items: [
        { quantity: 2, name: 'Carnitas Taco', modifiers: ['Salsa: Verde', 'Extra Cilantro'], notes: 'No onions', person: 'Chris' },
      ],
      customerNote: 'Ring bell twice',
      totalLabel: '$18.50',
    })

    // Starts with ESC @ (printer reset)
    expect(bytes[0]).toBe(0x1B)
    expect(bytes[1]).toBe(0x40)
    const text = new TextDecoder().decode(bytes)
    expect(text).toContain('#1042 DELIVERY')
    expect(text).toContain('PRIORITY DELIVERY')
    expect(text).toContain('2x Carnitas Taco (Chris)')
    expect(text).toContain('+ Salsa: Verde')
    expect(text).toContain('Ring bell twice')
    // Ends with partial cut GS V 66 0
    expect(bytes[bytes.length - 4]).toBe(0x1D)
    expect(bytes[bytes.length - 3]).toBe(0x56)
  })

  test('routes printKitchenTicket to ESC/POS bridge when printerHost is configured', async () => {
    let seenHost = ''
    let seenBytes = 0
    const g = globalThis as Record<string, any>
    g.__craftPrinter = {
      printEscPos: async (bytes: Uint8Array, target: { host: string, port?: number }) => {
        seenHost = `${target.host}:${target.port}`
        seenBytes = bytes.byteLength
        return { ok: true }
      },
    }
    try {
      const res = await printKitchenTicket({
        businessName: 'Marisol Cocina',
        orderNumber: 1043,
        orderType: 'PICKUP',
        placedAtLabel: '14:15',
        items: [{ quantity: 1, name: 'Horchata' }],
      }, { printerHost: '192.168.1.50' })
      expect(res.ok).toBe(true)
      expect(res.transport).toBe('escpos_tcp')
      expect(seenHost).toBe('192.168.1.50:9100')
      expect(seenBytes).toBeGreaterThan(40)
    }
    finally {
      delete g.__craftPrinter
    }
  })
})
