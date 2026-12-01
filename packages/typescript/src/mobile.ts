/**
 * Browser-safe Craft mobile runtime.
 *
 * Import this entrypoint from code that is bundled into an STX, web, or mobile
 * application. The root SDK also contains desktop packaging and process APIs,
 * which intentionally target Bun and must not enter a browser bundle.
 */
export * from './api/mobile.js'

export {
  payments,
  getNativePaymentCapabilities,
  presentNativePaymentSheet,
} from './api/payments.js'
export type {
  PaymentsAPI,
  NativePaymentProvider,
  NativePaymentLineItem,
  NativePaymentRequest,
  NativePaymentResult,
  NativePaymentCapabilities,
} from './api/payments.js'

export {
  printer,
  encodeKitchenTicketEscPos,
  renderKitchenTicketHtml,
  printKitchenTicket,
} from './api/printer.js'
export type {
  PrinterAPI,
  KitchenTicketLine,
  KitchenTicket,
  EscPosEncodeOptions,
  PrintReceiptResult,
} from './api/printer.js'

export { matchNativePath, normalizeNativePath } from './native-routing.js'
export type { NativePathMatch, NativeParameterConstraint, NativeRouteConstraints } from './native-routing.js'
