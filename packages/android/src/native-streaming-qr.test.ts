import { afterEach, describe, expect, it } from 'bun:test'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { init } from './index'
import { createTempDir, removeTempDir } from '../../typescript/src/temp-dir'

const tempDirs: string[] = []

afterEach(() => {
  while (tempDirs.length > 0) {
    removeTempDir(tempDirs.pop()!)
  }
})

describe('Craft Android native streaming, tap coordinates, and QR scanner', () => {
  it('emits flicker-free data:image decoding, tap coordinates, and gates play-services-code-scanner on enableQRScanner', async () => {
    const withQr = createTempDir('craft-android-qr-on-')
    const withoutQr = createTempDir('craft-android-qr-off-')
    tempDirs.push(withQr, withoutQr)

    await init({
      name: 'StreamOn',
      packageName: 'dev.craft.streamon',
      output: withQr,
      runtimeDir: null,
      config: {
        renderer: 'native',
        enableQRScanner: true,
      },
    })
    await init({
      name: 'StreamOff',
      packageName: 'dev.craft.streamoff',
      output: withoutQr,
      runtimeDir: null,
      config: {
        renderer: 'native',
        enableQRScanner: false,
      },
    })

    const mainKt = readFileSync(join(withQr, 'app/src/main/java/dev/craft/streamon/MainActivity.kt'), 'utf8')
    const shellKt = readFileSync(join(withQr, 'app/src/main/java/dev/craft/streamon/CraftNativeShell.kt'), 'utf8')
    const capsOn = readFileSync(join(withQr, 'app/src/main/java/dev/craft/streamon/CraftNativeCapabilities.kt'), 'utf8')
    const gradleOn = readFileSync(join(withQr, 'app/build.gradle.kts'), 'utf8')
    const capsOff = readFileSync(join(withoutQr, 'app/src/main/java/dev/craft/streamoff/CraftNativeCapabilities.kt'), 'utf8')
    const gradleOff = readFileSync(join(withoutQr, 'app/build.gradle.kts'), 'utf8')

    // Flicker-free data:image/ streaming & compact base64 fingerprinting
    expect(mainKt).toContain('if (view.drawable == null)')
    expect(mainKt).toContain('data:${uri.length}:')
    expect(mainKt).toContain('CraftNativePointers.lastTouch(view)')
    expect(mainKt).toContain('nativeEvent.put("normalizedX"')
    expect(mainKt).toContain('nativeEvent.put("normalizedY"')

    // QR scanner enabled: includes GMS Code Scanner dependency and implementation
    expect(gradleOn).toContain('com.google.android.gms:play-services-code-scanner:16.1.0')
    expect(capsOn).toContain('GmsBarcodeScanning.getClient')
    expect(capsOn).toContain('if (config.optBoolean("enableQRScanner")) put("qrScanner")')

    // QR scanner disabled: zero dependency and stubbed out cleanly
    expect(gradleOff).not.toContain('play-services-code-scanner')
    expect(capsOff).not.toContain('GmsBarcodeScanning')
    expect(capsOff).toContain('QR scanner is disabled')

    // Native WebSocket capability & V8 WebSocket polyfill wired
    expect(capsOn).toContain('put("webSocket")')
    expect(capsOn).toContain('class CraftNativeWebSockets')
    expect(mainKt).toContain('val webSockets = CraftNativeWebSockets()')
    expect(mainKt).toContain('WEBSOCKET_EVENT')
    expect(shellKt).toContain('globalThis.WebSocket = CraftWebSocket;')

    // Native pan & pinch gestures for trackpad / zoom surfaces
    expect(mainKt).toContain('craftNativeEventName(events, "onPan")')
    expect(mainKt).toContain('craftNativeEventName(events, "onPinch")')
    expect(mainKt).toContain('ScaleGestureDetector')
    expect(mainKt).toContain('screen.panHandlers')
    expect(mainKt).toContain('screen.pinchHandlers')
  })
})
