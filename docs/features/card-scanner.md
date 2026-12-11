# Native Camera Card Scanner

Craft provides a reusable on-device camera payment-card scanner (`craft.cardScanner`) for native iOS and Android apps. It extracts payment card numbers, expiration dates, and—when explicitly requested and supported via a deliberate second-side capture step—printed CVC/CVV codes, returning them to your checkout or add-card form for user review before tokenization.

## Security & Privacy Model

- **On-device OCR only**: iOS runs `AVFoundation` + `Vision` (`VNRecognizeTextRequest`); Android runs `CameraX` + on-device ML Kit Latin text recognition. No camera frames or OCR text are uploaded to any server.
- **No persistence or charging**: Scanning never stores cards, submits payments, or touches your payment provider. Your app stays in control of validation, user review/editing, and tokenization (for example, via Stripe or Adyen SDKs).
- **Zero secret logging or snapshots**: Transient PANs, expiry dates, and CVCs are never logged, cached, written to disk, or attached to analytics. On Android, the scanner dialog sets `WindowManager.LayoutParams.FLAG_SECURE` to block OS screenshots and recents thumbnails.
- **Immediate cleanup**: All transient OCR buffers and captured strings are cleared as soon as the scan completes, cancels, falls back to manual entry, or is interrupted by app backgrounding.
- **Explicit second-side CVC**: Hosts never guess a CVC from front-side card text. A CVC is only captured when `captureCvc: true` is passed and the user explicitly proceeds to the back-side scan step.

## Enabling the Capability

The card scanner is disabled by default so apps that do not scan payment cards do not request camera permissions or link extra frameworks.

### iOS

Enable `enableCardScanner` in your iOS project config:

```typescript
await init({
  name: 'MyApp',
  bundleId: 'com.example.myapp',
  output: './ios',
  config: {
    renderer: 'native',
    enableCardScanner: true,
  },
})
```

This automatically adds `NSCameraUsageDescription` to `Info.plist` and includes the `camera` permission and `ml` (`Vision`) feature flags in the generated iOS runtime profile.

### Android

Enable `enableCardScanner` in your Android project config:

```typescript
await init({
  name: 'MyApp',
  packageName: 'com.example.myapp',
  output: './android',
  config: {
    renderer: 'native',
    enableCardScanner: true,
  },
})
```

This adds `android.permission.CAMERA`, optional camera hardware `uses-feature` entries, and the CameraX + ML Kit text-recognition dependencies to `app/build.gradle.kts`. When `enableCardScanner` is `false`, all CameraX and ML Kit text-recognition code and dependencies are stripped from the build.

## API Reference

Import the typed SDK helper from `ts-craft` (or call `globalThis.craft.cardScanner` directly inside native screens):

```typescript
import { cardScanner, redactCardScanResult } from 'ts-craft'
```

### `cardScanner.isSupported()`

Checks whether the current host and device support on-device camera card scanning:

```typescript
const support = await cardScanner.isSupported()
// {
//   supported: true,
//   fields: ['number', 'expiry', 'cvc'],
//   supportsBackSideCvc: true,
// }
```

When disabled or unavailable (for example, on desktop/web hosts or devices without a camera), `isSupported()` resolves with `supported: false` and a machine-readable `reason` (`CAPABILITY_DISABLED`, `CAMERA_UNAVAILABLE`, or `UNSUPPORTED_HOST`).

### `cardScanner.scan(options?)`

Presents the native full-screen card scanner and returns a `CardScanResult`:

```typescript
const controller = new AbortController()

const result = await cardScanner.scan({
  captureCvc: true,
  allowManualFallback: true,
  title: 'Scan Payment Card',
  backSidePrompt: 'Flip card to scan printed CVC, or skip to enter manually',
  signal: controller.signal,
})
```

#### Options (`CardScanOptions`)

- `captureCvc?: boolean` (default `false`): Offer a deliberate back-side capture step after reading the front of the card.
- `allowManualFallback?: boolean` (default `true`): Show an **Enter Manually** action that dismisses the scanner and resolves with `{ cancelled: true, manualFallback: true, capturedFields: [], partial: false }`.
- `title?: string`: Custom scanner header title.
- `backSidePrompt?: string`: Custom prompt shown before flipping the card for CVC capture.
- `signal?: AbortSignal`: Cancel an in-flight scan programmatically.

#### Result (`CardScanResult`)

- `cancelled: boolean`: `true` if cancelled, interrupted by backgrounding, or switched to manual entry.
- `manualFallback?: boolean`: `true` when the user tapped **Enter Manually**.
- `number?: string`: Digits-only, Luhn-validated primary account number (13–19 digits).
- `expiryMonth?: number`: Calendar month (`1`–`12`).
- `expiryYear?: number`: Four-digit year (for example, `2029`).
- `cvc?: string`: Printed 3-digit (or 4-digit for Amex) security code, only populated when `captureCvc: true` and captured on the back-side step.
- `capturedFields: ('number' | 'expiry' | 'cvc')[]`: Exact subset of fields read on device.
- `partial: boolean`: `true` when the scan completed with fewer fields than requested (for example, card number without expiry, or front-only when `captureCvc: true`).

#### Error Codes

`scan()` rejects with a typed error (`error.code`) for non-user-cancel failures:

- `CAPABILITY_DISABLED`: `enableCardScanner` is not enabled in app config.
- `PERMISSION_DENIED`: User denied camera access (fall back to manual entry and optionally link to Settings).
- `UNAVAILABLE`: Camera or on-device OCR is unavailable on the current device/host.
- `PRESENTATION_FAILED`: Scanner could not be presented from the active screen.
- `CANCELLED`: Cancelled via `AbortSignal`.

## Example: Review-Before-Tokenization Payment Form

```typescript
import { cardScanner, redactCardScanResult } from 'ts-craft'

async function handleScanCard(form: {
  number: string
  expiry: string
  cvc: string
  focusField: (field: 'number' | 'expiry' | 'cvc') => void
  showNotice: (message: string) => void
}) {
  const support = await cardScanner.isSupported()
  if (!support.supported) {
    form.focusField('number')
    return
  }

  try {
    const result = await cardScanner.scan({
      captureCvc: support.supportsBackSideCvc,
      allowManualFallback: true,
    })

    // Safe to log only after redaction (never log raw `result`)
    console.debug('Card scan summary:', redactCardScanResult(result))

    if (result.cancelled) {
      if (result.manualFallback) form.focusField('number')
      return
    }

    if (result.number) form.number = result.number
    if (result.expiryMonth && result.expiryYear) {
      const mm = String(result.expiryMonth).padStart(2, '0')
      const yy = String(result.expiryYear).slice(-2)
      form.expiry = `${mm}/${yy}`
    }
    if (result.cvc) form.cvc = result.cvc

    if (result.partial) {
      if (!result.expiryMonth) form.focusField('expiry')
      else if (!result.cvc) form.focusField('cvc')
      form.showNotice('Review the scanned details and fill in any remaining fields.')
    }
  }
  catch (err) {
    const code = (err as { code?: string }).code
    if (code === 'PERMISSION_DENIED') {
      form.showNotice('Camera permission was denied. You can enter your card manually.')
    }
    form.focusField('number')
  }
}
```

## Physical-Device Verification Checklist

Because simulators and emulators lack live optical focus and varied card print styles, validate the following on real iOS and Android hardware before shipping:

- Embossed, flat-printed, vertical-layout, and low-contrast / metal cards.
- 3-digit (Visa/Mastercard/Discover) and 4-digit (American Express) back-side CVC capture.
- Partial scan recovery (for example, number read without expiry, or skipping back-side CVC).
- Camera permission denial, manual fallback, and mid-scan app backgrounding / lock-screen interruption.
