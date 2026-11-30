import { afterEach, describe, expect, it } from 'bun:test'
import {
  getNativePaymentCapabilities,
  payments,
  presentNativePaymentSheet,
} from '../api/payments'
import {
  encodeKitchenTicketEscPos,
  printer,
  printKitchenTicket,
  renderKitchenTicketHtml,
} from '../api/printer'

const g = globalThis as Record<string, any>
const origCraft = g.craft

afterEach(() => {
  if (origCraft === undefined)
    delete g.craft
  else
    g.craft = origCraft
  delete g.__craftPayments
  delete g.__craftPrinter
})

describe('payments API', () => {
  it('returns unavailable capabilities outside native host', async () => {
    delete g.craft
    expect(await getNativePaymentCapabilities()).toEqual({
      available: false,
      applePay: false,
      googlePay: false,
      paymentSheet: false,
    })
  })

  it('validates amount and currency before invoking native bridge', async () => {
    expect(await presentNativePaymentSheet({
      merchantDisplayName: 'Craft Cafe',
      countryCode: 'us',
      currencyCode: 'usd',
      totalCents: 0,
    })).toEqual({
      status: 'failed',
      error: 'totalCents must be a positive integer in minor units.',
    })

    expect(await presentNativePaymentSheet({
      merchantDisplayName: 'Craft Cafe',
      countryCode: 'us',
      currencyCode: 'US',
      totalCents: 500,
    })).toEqual({
      status: 'failed',
      error: 'currencyCode must be a 3-letter ISO-4217 code.',
    })
  })

  it('normalizes ISO codes and delegates through payments.presentSheet', async () => {
    let seen: any = null
    g.craft = {
      payments: {
        canMakePayments: async () => ({ available: true, applePay: true, googlePay: false, paymentSheet: true }),
        presentPaymentSheet: async (req: any) => {
          seen = req
          return { status: 'authorized', provider: 'apple_pay', token: 'tok_123' }
        },
      },
    }

    expect(await payments.getCapabilities()).toEqual({
      available: true,
      applePay: true,
      googlePay: false,
      paymentSheet: true,
    })

    const res = await payments.presentSheet({
      merchantDisplayName: 'Craft Cafe',
      countryCode: 'us',
      currencyCode: 'usd',
      totalCents: 1299,
    })
    expect(res).toEqual({ status: 'authorized', provider: 'apple_pay', token: 'tok_123' })
    expect(seen.countryCode).toBe('US')
    expect(seen.currencyCode).toBe('USD')
  })
})

describe('printer API', () => {
  it('escapes HTML and renders full ticket metadata in printHtml fallback', async () => {
    let printedHtml = ''
    let printedJob = ''
    g.craft = {
      printer: {
        printHtml: async (html: string, jobName?: string) => {
          printedHtml = html
          printedJob = jobName ?? ''
          return { ok: true }
        },
      },
    }

    const res = await printKitchenTicket({
      businessName: 'Cafe <script>alert(1)</script> & Co',
      orderNumber: '42',
      orderType: 'dine_in',
      placedAtLabel: '12:00 PM',
      tableLabel: 'Patio "A"',
      scheduledForLabel: '12:30 PM',
      priority: true,
      customerNote: 'No <peanuts>',
      giftMessage: 'Happy Birthday!',
      totalLabel: '$18.50',
      items: [
        {
          quantity: 2,
          name: 'Latte & <b>Croissant</b>',
          person: 'Alex <VIP>',
          modifiers: ['Oat milk', '<extra hot>'],
          notes: 'Allergy "tree nuts"',
        },
      ],
    })

    expect(res).toEqual({ ok: true, transport: 'native_print' })
    expect(printedJob).toBe('Order #42')
    expect(printedHtml).not.toContain('<script>')
    expect(printedHtml).not.toContain('<b>Croissant</b>')
    expect(printedHtml).toContain('&lt;script&gt;alert(1)&lt;/script&gt; &amp; Co')
    expect(printedHtml).toContain('*** PRIORITY DELIVERY ***')
    expect(printedHtml).toContain('TABLE: Patio &quot;A&quot;')
    expect(printedHtml).toContain('SCHEDULED: 12:30 PM')
    expect(printedHtml).toContain('(Alex &lt;VIP&gt;)')
    expect(printedHtml).toContain('&lt;extra hot&gt;')
    expect(printedHtml).toContain('ORDER NOTE:</strong> No &lt;peanuts&gt;')
    expect(printedHtml).toContain('GIFT:</strong> Happy Birthday!')
    expect(printedHtml).toContain('TOTAL: $18.50')
    expect(printer.renderKitchenTicketHtml).toBe(renderKitchenTicketHtml)
  })

  it('encodes ESC/POS bytes and sends via escpos_tcp when printerHost is configured', async () => {
    let sentBytes: Uint8Array | null = null
    let sentTarget: any = null
    g.craft = {
      printer: {
        printEscPos: async (bytes: Uint8Array, target: { host: string, port?: number }) => {
          sentBytes = bytes
          sentTarget = target
          return { ok: true }
        },
      },
    }

    const ticket = {
      businessName: 'Craft Kitchen',
      orderNumber: 7,
      orderType: 'PICKUP' as const,
      placedAtLabel: '1:15 PM',
      items: [{ quantity: 1, name: 'Espresso' }],
    }

    const encoded = encodeKitchenTicketEscPos(ticket, { columns: 32, cut: false, beep: false })
    expect(encoded.byteLength).toBeGreaterThan(20)

    const res = await printer.printKitchenTicket(ticket, { printerHost: '192.168.1.50' })
    expect(res.ok).toBe(true)
    expect(res.transport).toBe('escpos_tcp')
    expect(res.bytesWritten).toBe(sentBytes!.byteLength)
    expect(sentTarget).toEqual({ host: '192.168.1.50', port: 9100 })
  })
})
