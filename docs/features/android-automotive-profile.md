# Android Automotive Head-Unit WebView Profile (`#680`)

Craft supports an Android 10 (API 29) zero-GMS WebView profile tailored for aftermarket automotive head units and embedded kiosks where Google Play Services is absent, system WebView may sit on the Chrome 74 floor, and a persistent vendor dock occupies the bottom system bar area.

## Quick Start (CLI)

Scaffold a zero-GMS automotive WebView project directly with `--profile automotive`:

```bash
craft android init CarOS \
  --package dev.caros.cockpit \
  --profile automotive \
  --output ./android
```

`--profile automotive` sets:

- `renderer: 'web'` (offline `WebViewAssetLoader` + `@JavascriptInterface` fallback for Chrome 74+)
- `locationProvider: 'aosp'` (uses `android.location.LocationManager` and omits `play-services-location`)
- `enableGeolocation: true`
- `edgeToEdge: false` and `respectSystemBars: true` (keeps the WebView above persistent head-unit dock buttons)

Individual flags can also be combined on any Android WebView project:

```bash
craft android init MyUnit \
  --package com.example.unit \
  --location-provider auto \
  --respect-system-bars
```

## Programmatic Configuration

Pass the automotive options directly to `@craft-native/android`'s `init()` (or type them via `AndroidConfig` from `craft-native`):

```ts
import { init } from '@craft-native/android'

await init({
  name: 'CarOS',
  packageName: 'dev.caros.cockpit',
  output: './android',
  config: {
    renderer: 'web',
    enableGeolocation: true,
    locationProvider: 'aosp', // 'gms' | 'aosp' | 'auto'
    edgeToEdge: false,
    respectSystemBars: true,
    bridgeExtensions: [
      {
        name: 'carTelemetry',
        className: 'CarTelemetryExtension',
        sourcePath: './native/CarTelemetryExtension.kt',
      },
    ],
  },
})
```

### Geolocation Provider Modes (`locationProvider`)

| Mode | Gradle Dependency | Runtime Backend |
|---|---|---|
| `'gms'` (default) | `play-services-location` | Google Play Services `FusedLocationProviderClient` |
| `'aosp'` | **None (zero GMS)** | Pure AOSP `android.location.LocationManager` (`GPS_PROVIDER` / `NETWORK_PROVIDER`) |
| `'auto'` | `play-services-location` | Prefers GMS when available, automatically falls back to AOSP `LocationManager` |

### Persistent Dock / System Bar Insets

When `edgeToEdge: false` or `respectSystemBars: true` is configured:

- `MainActivity.kt` calls `WindowCompat.setDecorFitsSystemWindows(window, true)` instead of drawing behind system bars.
- The generated viewport meta omits `viewport-fit=cover`.
- `window.craft.capabilities.edgeToEdge` reports `false` and `window.craft.capabilities.respectSystemBars` reports `true`.

## Custom Kotlin Bridge Extensions (`bridgeExtensions`)

To stream read-only vehicle telemetry, CAN/OBD adapters, or `MediaSessionManager` playback state into an offline STX cockpit bundle without patching generated templates, implement `CraftBridgeExtension`:

```kotlin
package dev.caros.cockpit

import org.json.JSONObject

class CarTelemetryExtension : CraftBridgeExtension {
    override val name: String = "carTelemetry"

    override fun onAttach(host: CraftBridgeExtensionHost) {
        host.emitEvent("car:telemetry", JSONObject().put("gear", "P").put("speedKmh", 0))
    }

    override fun handleAction(
        action: String,
        payload: JSONObject,
        host: CraftBridgeExtensionHost,
    ): String? = when (action) {
        "snapshot" -> JSONObject().put("gear", "P").put("speedKmh", 0).toString()
        else -> throw IllegalArgumentException("Unknown action: $action")
    }
}
```

### Consuming Extensions in TypeScript (`craft-native/window`)

Reference `craft-native/window` for full type safety on `window.craft.extensions` and `window.craft.capabilities`:

```ts
/// <reference types="craft-native/window" />

const caps = window.craft.capabilities
// caps.locationProvider -> 'aosp' | 'auto' | 'gms' | undefined
// caps.edgeToEdge -> false
// caps.respectSystemBars -> true
// caps.extensions -> ['carTelemetry']

const names = window.craft.extensions?.list() ?? []
const snapshot = await window.craft.extensions?.call<{ gear: string; speedKmh: number }>(
  'carTelemetry',
  'snapshot',
)
const unsubscribe = window.craft.extensions?.on<{ gear: string; speedKmh: number }>(
  'car:telemetry',
  (detail) => {
    console.log(detail.gear, detail.speedKmh)
  },
)
```

## Legacy WebView (Chrome 74 Floor) Notes

- `CraftBridge.kt` detects `WebViewFeature.WEB_MESSAGE_LISTENER` at runtime and automatically falls back to `@JavascriptInterface` (`window.CraftAndroid`) when running on Android 10 stock WebView without modern WebMessageListener support.
- Extension shims in `CraftBridge.kt` use ES5-compatible syntax so Chrome 74 executes bridge bootstrap without syntax errors.
- Local offline bundles are served through `WebViewAssetLoader` with explicit MIME types for `.js`, `.mjs`, `.css`, `.wasm`, `.svg`, and font assets.
