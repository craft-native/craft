/**
 * Native Payment Sheet API (Apple Pay / Google Pay / Stripe PaymentSheet)
 *
 * Bridges directly to Craft's iOS PassKit (`PKPaymentAuthorizationController`)
 * and Android Google Pay / PaymentSheet handlers, with automatic capability
 * detection so apps can fall back gracefully to web checkout when native
 * wallets are unavailable.
 */

export type NativePaymentProvider = 'apple_pay' | 'google_pay' | 'payment_sheet'

export interface NativePaymentLineItem {
  label: string
  /** Integer minor units (cents). */
  amountCents: number
  pending?: boolean
}

export interface NativePaymentRequest {
  merchantDisplayName: string
  countryCode: string
  currencyCode: string
  /** Total charge in integer minor units (cents). */
  totalCents: number
  /** Stripe PaymentIntent client secret when using Stripe PaymentSheet / token exchange. */
  clientSecret?: string
  /** Apple Pay merchant identifier (e.g. `merchant.org.tipami.app`). */
  appleMerchantId?: string
  /** Itemized summary lines shown inside the native sheet. */
  lineItems?: NativePaymentLineItem[]
  /** Preferred native wallet provider; defaults to the platform wallet. */
  provider?: NativePaymentProvider
  /** Require shipping/billing contact fields inside the sheet. */
  collectEmail?: boolean
  collectPhone?: boolean
}

export interface NativePaymentResult {
  status: 'authorized' | 'completed' | 'cancelled' | 'unavailable' | 'failed'
  provider?: NativePaymentProvider
  /** Payment token or Stripe PaymentMethod/PaymentIntent ID returned by native sheet. */
  token?: string
  paymentIntentId?: string
  error?: string
}

export interface NativePaymentCapabilities {
  available: boolean
  applePay: boolean
  googlePay: boolean
  paymentSheet: boolean
}

interface CraftPaymentsBridge {
  canMakePayments?: () => Promise<NativePaymentCapabilities> | NativePaymentCapabilities
  presentPaymentSheet?: (request: NativePaymentRequest) => Promise<NativePaymentResult>
}

function getPaymentsBridge(): CraftPaymentsBridge | null {
  const g = globalThis as Record<string, any>
  const bridge = g.craft?.payments ?? g.window?.craft?.payments ?? g.__craftPayments
  return bridge && typeof bridge === 'object' ? (bridge as CraftPaymentsBridge) : null
}

/**
 * Inspect whether native Apple Pay, Google Pay, or PaymentSheet is available
 * on the current device.
 */
export async function getNativePaymentCapabilities(): Promise<NativePaymentCapabilities> {
  const bridge = getPaymentsBridge()
  if (bridge?.canMakePayments) {
    try {
      return await bridge.canMakePayments()
    }
    catch {
      return { available: false, applePay: false, googlePay: false, paymentSheet: false }
    }
  }
  return { available: false, applePay: false, googlePay: false, paymentSheet: false }
}

/**
 * Present a 1-tap native Apple Pay / Google Pay / Stripe PaymentSheet.
 * Returns `{ status: 'unavailable' }` when running in a browser or on a device
 * without a native wallet configured, allowing callers to fall back cleanly.
 */
export async function presentNativePaymentSheet(request: NativePaymentRequest): Promise<NativePaymentResult> {
  if (!Number.isSafeInteger(request.totalCents) || request.totalCents < 1)
    return { status: 'failed', error: 'totalCents must be a positive integer in minor units.' }
  if (!request.currencyCode || request.currencyCode.length !== 3)
    return { status: 'failed', error: 'currencyCode must be a 3-letter ISO-4217 code.' }

  const bridge = getPaymentsBridge()
  if (!bridge?.presentPaymentSheet)
    return { status: 'unavailable' }

  try {
    return await bridge.presentPaymentSheet({
      ...request,
      countryCode: request.countryCode.toUpperCase(),
      currencyCode: request.currencyCode.toUpperCase(),
    })
  }
  catch (err) {
    return {
      status: 'failed',
      error: err instanceof Error ? err.message : String(err),
    }
  }
}

export interface PaymentsAPI {
  getCapabilities: typeof getNativePaymentCapabilities
  presentSheet: typeof presentNativePaymentSheet
}

export const payments: PaymentsAPI = {
  getCapabilities: getNativePaymentCapabilities,
  presentSheet: presentNativePaymentSheet,
}
