/**
 * Native Receipt & Kitchen Ticket Printer API (ESC/POS + OS Print Bridge)
 *
 * Zero-dependency ESC/POS byte encoder for 58mm/80mm Star and Epson thermal
 * kitchen printers (TCP port 9100 or native Bluetooth/USB bridge) plus AirPrint
 * and Android Print fallback via Craft's native printer bridge.
 */

export interface KitchenTicketLine {
  quantity: number
  name: string
  modifiers?: string[]
  notes?: string
  person?: string
}

export interface KitchenTicket {
  businessName: string
  orderNumber: string | number
  orderType: 'DELIVERY' | 'PICKUP' | 'DINE_IN' | string
  placedAtLabel: string
  scheduledForLabel?: string | null
  tableLabel?: string | null
  priority?: boolean
  customerNote?: string
  giftMessage?: string
  items: KitchenTicketLine[]
  totalLabel?: string
}

export interface EscPosEncodeOptions {
  /** Characters per line: 32 for 58mm paper, 42 or 48 for 80mm paper. Default 42. */
  columns?: number
  /** Append partial-cut ESC/POS command at the end. Default true. */
  cut?: boolean
  /** Ring printer buzzer / cash drawer pulse for new kitchen tickets. Default true. */
  beep?: boolean
}

export interface PrintReceiptResult {
  ok: boolean
  transport: 'escpos_tcp' | 'native_print' | 'unavailable'
  bytesWritten?: number
  error?: string
}

const ESC = 0x1B
const GS = 0x1D

function pushAscii(out: number[], text: string): void {
  const normalized = text
    .normalize('NFKD')
    .replace(/[\u0300-\u036F]/g, '')
    .replace(/[^\x20-\x7E\n]/g, '?')
  for (let i = 0; i < normalized.length; i++)
    out.push(normalized.charCodeAt(i))
}

function pushLine(out: number[], text: string): void {
  pushAscii(out, text)
  out.push(0x0A)
}

function wrapText(text: string, width: number): string[] {
  const words = text.trim().split(/\s+/).filter(Boolean)
  if (words.length === 0)
    return []
  const lines: string[] = []
  let current = ''
  for (const word of words) {
    if (!current) {
      current = word
    }
    else if (current.length + 1 + word.length <= width) {
      current += ` ${word}`
    }
    else {
      lines.push(current)
      current = word
    }
  }
  if (current)
    lines.push(current)
  return lines
}

/**
 * Encode a kitchen order ticket into raw ESC/POS bytes ready for any Star or
 * Epson compatible thermal receipt printer.
 */
export function encodeKitchenTicketEscPos(ticket: KitchenTicket, opts: EscPosEncodeOptions = {}): Uint8Array {
  const cols = Math.max(24, Math.min(64, Math.trunc(opts.columns ?? 42)))
  const divider = '-'.repeat(cols)
  const out: number[] = []

  // Initialize printer
  out.push(ESC, 0x40)

  // Center + double-height header
  out.push(ESC, 0x61, 0x01)
  out.push(ESC, 0x45, 0x01)
  out.push(GS, 0x21, 0x11)
  pushLine(out, `#${ticket.orderNumber} ${ticket.orderType.toUpperCase()}`)
  out.push(GS, 0x21, 0x00)
  pushLine(out, ticket.businessName)
  out.push(ESC, 0x45, 0x00)

  if (ticket.priority)
    pushLine(out, '*** PRIORITY DELIVERY ***')
  if (ticket.tableLabel)
    pushLine(out, `TABLE: ${ticket.tableLabel}`)
  if (ticket.scheduledForLabel)
    pushLine(out, `SCHEDULED: ${ticket.scheduledForLabel}`)

  // Left-align body
  out.push(ESC, 0x61, 0x00)
  pushLine(out, ticket.placedAtLabel)
  pushLine(out, divider)

  for (const item of ticket.items) {
    out.push(ESC, 0x45, 0x01)
    const header = `${item.quantity}x ${item.name}${item.person ? ` (${item.person})` : ''}`
    for (const line of wrapText(header, cols))
      pushLine(out, line)
    out.push(ESC, 0x45, 0x00)

    for (const mod of item.modifiers ?? []) {
      for (const line of wrapText(`  + ${mod}`, cols))
        pushLine(out, line)
    }
    if (item.notes) {
      for (const line of wrapText(`  NOTE: ${item.notes}`, cols))
        pushLine(out, line)
    }
  }

  if (ticket.customerNote) {
    pushLine(out, divider)
    out.push(ESC, 0x45, 0x01)
    for (const line of wrapText(`ORDER NOTE: ${ticket.customerNote}`, cols))
      pushLine(out, line)
    out.push(ESC, 0x45, 0x00)
  }

  if (ticket.giftMessage) {
    pushLine(out, divider)
    for (const line of wrapText(`GIFT: ${ticket.giftMessage}`, cols))
      pushLine(out, line)
  }

  if (ticket.totalLabel) {
    pushLine(out, divider)
    out.push(ESC, 0x45, 0x01)
    pushLine(out, `TOTAL: ${ticket.totalLabel}`)
    out.push(ESC, 0x45, 0x00)
  }

  pushLine(out, '')
  pushLine(out, '')
  pushLine(out, '')

  // Optional kitchen chime (ESC B n t)
  if (opts.beep !== false)
    out.push(ESC, 0x42, 0x02, 0x02)

  // Partial paper cut (GS V 66 0)
  if (opts.cut !== false)
    out.push(GS, 0x56, 0x42, 0x00)

  return new Uint8Array(out)
}

interface CraftPrinterBridge {
  printEscPos?: (bytes: Uint8Array, target: { host: string, port?: number }) => Promise<{ ok: boolean, error?: string }>
  printHtml?: (html: string, jobName?: string) => Promise<{ ok: boolean, error?: string }>
}

function getPrinterBridge(): CraftPrinterBridge | null {
  const g = globalThis as Record<string, any>
  const bridge = g.craft?.printer ?? g.window?.craft?.printer ?? g.__craftPrinter
  return bridge && typeof bridge === 'object' ? (bridge as CraftPrinterBridge) : null
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;')
}

/**
 * Render a kitchen ticket as self-contained, HTML-escaped markup suitable for
 * AirPrint / Android Print or print-preview webviews.
 */
export function renderKitchenTicketHtml(ticket: KitchenTicket): string {
  const orderNumber = escapeHtml(String(ticket.orderNumber))
  const orderType = escapeHtml(String(ticket.orderType).toUpperCase())
  const businessName = escapeHtml(ticket.businessName)
  const placedAt = escapeHtml(ticket.placedAtLabel)

  const meta: string[] = []
  if (ticket.priority)
    meta.push('<p><strong>*** PRIORITY DELIVERY ***</strong></p>')
  if (ticket.tableLabel)
    meta.push(`<p>TABLE: ${escapeHtml(ticket.tableLabel)}</p>`)
  if (ticket.scheduledForLabel)
    meta.push(`<p>SCHEDULED: ${escapeHtml(ticket.scheduledForLabel)}</p>`)

  const linesHtml = ticket.items.map((item) => {
    const person = item.person ? ` (${escapeHtml(item.person)})` : ''
    const modifiers = item.modifiers?.length
      ? `<div>${item.modifiers.map(mod => `+ ${escapeHtml(mod)}`).join('<br />')}</div>`
      : ''
    const notes = item.notes ? `<div><em>NOTE: ${escapeHtml(item.notes)}</em></div>` : ''
    return `<li><strong>${escapeHtml(String(item.quantity))}x ${escapeHtml(item.name)}${person}</strong>${modifiers}${notes}</li>`
  }).join('')

  const footer: string[] = []
  if (ticket.customerNote)
    footer.push(`<p><strong>ORDER NOTE:</strong> ${escapeHtml(ticket.customerNote)}</p>`)
  if (ticket.giftMessage)
    footer.push(`<p><strong>GIFT:</strong> ${escapeHtml(ticket.giftMessage)}</p>`)
  if (ticket.totalLabel)
    footer.push(`<p><strong>TOTAL: ${escapeHtml(ticket.totalLabel)}</strong></p>`)

  return `<html><body style="font-family:monospace"><h2>#${orderNumber} ${orderType}</h2><p>${businessName} - ${placedAt}</p>${meta.join('')}<ul>${linesHtml}</ul>${footer.join('')}</body></html>`
}

/**
 * Send raw ESC/POS bytes to a network thermal printer (port 9100 default) via
 * Craft's native socket bridge, or render via OS AirPrint/Android Print when
 * no thermal printer host is configured.
 */
export async function printKitchenTicket(
  ticket: KitchenTicket,
  opts: EscPosEncodeOptions & { printerHost?: string, printerPort?: number } = {},
): Promise<PrintReceiptResult> {
  const bytes = encodeKitchenTicketEscPos(ticket, opts)
  const bridge = getPrinterBridge()

  if (opts.printerHost && bridge?.printEscPos) {
    const res = await bridge.printEscPos(bytes, { host: opts.printerHost, port: opts.printerPort ?? 9100 })
    return {
      ok: res.ok,
      transport: 'escpos_tcp',
      bytesWritten: res.ok ? bytes.byteLength : 0,
      ...(res.error ? { error: res.error } : {}),
    }
  }

  if (bridge?.printHtml) {
    const html = renderKitchenTicketHtml(ticket)
    const res = await bridge.printHtml(html, `Order #${ticket.orderNumber}`)
    return {
      ok: res.ok,
      transport: 'native_print',
      ...(res.error ? { error: res.error } : {}),
    }
  }

  return { ok: false, transport: 'unavailable', error: 'No native printer bridge available.' }
}

export interface PrinterAPI {
  encodeKitchenTicketEscPos: typeof encodeKitchenTicketEscPos
  renderKitchenTicketHtml: typeof renderKitchenTicketHtml
  printKitchenTicket: typeof printKitchenTicket
}

export const printer: PrinterAPI = {
  encodeKitchenTicketEscPos,
  renderKitchenTicketHtml,
  printKitchenTicket,
}
