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

describe('Craft iOS native streaming, tap coordinates, and QR scanner', () => {
  it('emits flicker-free data:image decoding, press tap coordinates, and native QRScanner when enabled', async () => {
    const dir = createTempDir('craft-ios-streaming-qr-')
    tempDirs.push(dir)

    await init({
      name: 'StreamApp',
      bundleId: 'dev.craft.streamapp',
      output: dir,
      config: {
        renderer: 'native',
        enableQRScanner: true,
      },
    })

    const screenSwift = readFileSync(join(dir, 'Sources/CraftNativeScreen.swift'), 'utf8')
    const actionsSwift = readFileSync(join(dir, 'Sources/CraftNativeActions.swift'), 'utf8')
    const servicesSwift = readFileSync(join(dir, 'Sources/CraftNativeServices.swift'), 'utf8')

    // Flicker-free data:image/ streaming & compact base64 fingerprinting
    expect(screenSwift).toContain('private static func imageRequestKey(uri: String, headers: [String: String]) -> String')
    expect(screenSwift).toContain('if view.image == nil, let placeholder = immediateImage(defaultSource)')
    expect(screenSwift).toContain('DispatchQueue.global(qos: .userInitiated).async')

    // Tap coordinates included in viewPressed / viewLongPressed nativeEvent
    expect(screenSwift).toContain('private static func pressEventPayload(for recognizer: UIGestureRecognizer, in view: UIView)')
    expect(screenSwift).toContain('payload["normalizedX"]')
    expect(screenSwift).toContain('payload["normalizedY"]')

    // Native QRScanner capability & controller wired
    expect(actionsSwift).toContain('if config.enableQRScanner { values.append("qrScanner") }')
    expect(actionsSwift).toContain('case ("QRScanner", "scan"):')
    expect(actionsSwift).toContain('CraftNativeQRScannerViewController')
    expect(screenSwift).toContain("Object.defineProperty(craft, 'qrScanner'")

    // Native WebSocket capability & JSContext WebSocket polyfill wired
    expect(actionsSwift).toContain('"webSocket"')
    expect(servicesSwift).toContain('final class CraftNativeWebSockets')
    expect(screenSwift).toContain('private let webSockets = CraftNativeWebSockets()')
    expect(screenSwift).toContain('globalThis.WebSocket = CraftWebSocket;')
    expect(screenSwift).toContain('WEBSOCKET_EVENT')

    // Native pan & pinch gesture recognizers for trackpad / zoom surfaces
    expect(screenSwift).toContain('updatePanHandler(')
    expect(screenSwift).toContain('updatePinchHandler(')
    expect(screenSwift).toContain('UIPanGestureRecognizer')
    expect(screenSwift).toContain('UIPinchGestureRecognizer')
    expect(screenSwift).toContain('final class CraftNativePanGesture: UIPanGestureRecognizer, UIGestureRecognizerDelegate')
    expect(screenSwift).toContain('@objc private func handlePan(_ sender: UIPanGestureRecognizer)')
    expect(screenSwift).toContain('@objc private func viewPinched(')
  })
})
