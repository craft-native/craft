/**
 * Craft Native Hardware, On-Device AI, Continuity & Menubar APIs
 *
 * Clean, typed JS/TS wrappers for Craft's native OS bridges:
 * - `vision` — On-device OCR (`recognizeText`), face detection, and barcode scanning
 * - `speechRecognition` — On-device live speech-to-text (`SFSpeechRecognizer`)
 * - `coreml` — Load and run CoreML models on Apple Neural Engine / GPU
 * - `midi` — CoreMIDI endpoint enumeration and bidirectional MIDI I/O
 * - `serial` — Serial port I/O for POS scales, scanners, IoT, and Arduino
 * - `handoff` — Apple Handoff (`NSUserActivity`) continuity across iPhone, iPad, and Mac
 * - `continuityCamera` — Enumerate paired iPhone Continuity Cameras
 * - `serviceMenu` — macOS Services submenu integration
 * - `menubar` — Native macOS menu bar item collapse/expand manager
 *
 * @module craft-native/api/native-hardware
 */

import { getBridge } from '../bridge/core.js'
import type { MenubarInitOptions, MenubarState } from '../types.js'

function getCraft(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft) {
    return (window as any).craft as Record<string, any>
  }
  return null
}

function subscribeWindowEvent<T>(eventName: string, callback: (detail: T) => void): () => void {
  if (typeof window === 'undefined') return () => {}
  const handler = (event: Event): void => {
    callback(((event as CustomEvent).detail ?? {}) as T)
  }
  window.addEventListener(eventName, handler)
  return () => window.removeEventListener(eventName, handler)
}

// ============================================================================
// Vision (OCR, Faces, Barcodes)
// ============================================================================

export interface VisionDetectionResult {
  text?: string
  payload?: string
  symbology?: string
  confidence?: number
  bounds?: { x: number; y: number; width: number; height: number }
  [key: string]: unknown
}

export interface VisionAPI {
  recognizeText: (imagePath: string) => Promise<VisionDetectionResult[]>
  detectFaces: (imagePath: string) => Promise<VisionDetectionResult[]>
  detectBarcodes: (imagePath: string) => Promise<VisionDetectionResult[]>
}

export const vision: VisionAPI = {
  async recognizeText(imagePath: string): Promise<VisionDetectionResult[]> {
    const native = getCraft()?.vision
    if (native?.recognizeText) {
      const list = await native.recognizeText(imagePath)
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<{ path: string }, { results?: VisionDetectionResult[] }>('vision.recognizeText', { path: imagePath })
    return Array.isArray(res?.results) ? res.results : []
  },
  async detectFaces(imagePath: string): Promise<VisionDetectionResult[]> {
    const native = getCraft()?.vision
    if (native?.detectFaces) {
      const list = await native.detectFaces(imagePath)
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<{ path: string }, { results?: VisionDetectionResult[] }>('vision.detectFaces', { path: imagePath })
    return Array.isArray(res?.results) ? res.results : []
  },
  async detectBarcodes(imagePath: string): Promise<VisionDetectionResult[]> {
    const native = getCraft()?.vision
    if (native?.detectBarcodes) {
      const list = await native.detectBarcodes(imagePath)
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<{ path: string }, { results?: VisionDetectionResult[] }>('vision.detectBarcodes', { path: imagePath })
    return Array.isArray(res?.results) ? res.results : []
  },
}

// ============================================================================
// Speech Recognition (On-Device Voice-to-Text)
// ============================================================================

export interface SpeechRecognitionOptions {
  locale?: string
  onDevice?: boolean
  partialResults?: boolean
  [key: string]: unknown
}

export interface SpeechRecognitionEvent {
  text?: string
  transcript?: string
  isFinal?: boolean
  confidence?: number
  [key: string]: unknown
}

export interface SpeechRecognitionAPI {
  isAvailable: () => Promise<boolean>
  start: (options?: SpeechRecognitionOptions) => Promise<unknown>
  stop: () => Promise<void>
  onPartial: (callback: (event: SpeechRecognitionEvent) => void) => () => void
  onFinal: (callback: (event: SpeechRecognitionEvent) => void) => () => void
}

export const speechRecognition: SpeechRecognitionAPI = {
  async isAvailable(): Promise<boolean> {
    const native = getCraft()?.speechRecognition
    if (native?.isAvailable) return Boolean(await native.isAvailable())
    return false
  },
  async start(options?: SpeechRecognitionOptions): Promise<unknown> {
    const native = getCraft()?.speechRecognition
    if (native?.start) return native.start(options)
    return getBridge().request('speechRecognition.start', options ?? {})
  },
  async stop(): Promise<void> {
    const native = getCraft()?.speechRecognition
    if (native?.stop) {
      await native.stop()
      return
    }
    await getBridge().request('speechRecognition.stop')
  },
  onPartial(callback: (event: SpeechRecognitionEvent) => void): () => void {
    const native = getCraft()?.speechRecognition
    if (native?.onPartial) return native.onPartial(callback)
    return subscribeWindowEvent('craft:speechRecognition:partial', callback)
  },
  onFinal(callback: (event: SpeechRecognitionEvent) => void): () => void {
    const native = getCraft()?.speechRecognition
    if (native?.onFinal) return native.onFinal(callback)
    return subscribeWindowEvent('craft:speechRecognition:final', callback)
  },
}

// ============================================================================
// CoreML (On-Device Machine Learning Inference)
// ============================================================================

export interface CoreMLAPI {
  loadModel: (id: string, modelPath: string) => Promise<boolean>
  unloadModel: (id: string) => Promise<void>
  predict: <TOutput = Record<string, unknown>>(id: string, input: Record<string, unknown>) => Promise<TOutput>
}

export const coreml: CoreMLAPI = {
  async loadModel(id: string, modelPath: string): Promise<boolean> {
    const native = getCraft()?.coreml
    if (native?.loadModel) return Boolean(await native.loadModel(id, modelPath))
    const res = await getBridge().request<{ id: string; path: string }, { loaded?: boolean }>('coreml.loadModel', { id, path: modelPath })
    return Boolean(res?.loaded)
  },
  async unloadModel(id: string): Promise<void> {
    const native = getCraft()?.coreml
    if (native?.unloadModel) {
      await native.unloadModel(id)
      return
    }
    await getBridge().request('coreml.unloadModel', { id })
  },
  async predict<TOutput = Record<string, unknown>>(id: string, input: Record<string, unknown>): Promise<TOutput> {
    const native = getCraft()?.coreml
    if (native?.predict) return (await native.predict(id, input)) as TOutput
    return getBridge().request<{ id: string; input: Record<string, unknown> }, TOutput>('coreml.predict', { id, input })
  },
}

// ============================================================================
// CoreMIDI
// ============================================================================

export interface MidiEndpointInfo {
  index: number
  name: string
  manufacturer?: string
  [key: string]: unknown
}

export interface MidiMessageEvent {
  sourceIndex?: number
  data: number[]
  timestamp?: number
}

export interface MidiAPI {
  listSources: () => Promise<MidiEndpointInfo[]>
  listDestinations: () => Promise<MidiEndpointInfo[]>
  send: (destinationIndex: number, data: number[] | Uint8Array) => Promise<unknown>
  subscribe: (sourceIndex: number) => Promise<unknown>
  unsubscribe: (sourceIndex: number) => Promise<unknown>
  onMessage: (callback: (event: MidiMessageEvent) => void) => () => void
}

export const midi: MidiAPI = {
  async listSources(): Promise<MidiEndpointInfo[]> {
    const native = getCraft()?.midi
    if (native?.listSources) {
      const list = await native.listSources()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { endpoints?: MidiEndpointInfo[] }>('midi.listSources')
    return Array.isArray(res?.endpoints) ? res.endpoints : []
  },
  async listDestinations(): Promise<MidiEndpointInfo[]> {
    const native = getCraft()?.midi
    if (native?.listDestinations) {
      const list = await native.listDestinations()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { endpoints?: MidiEndpointInfo[] }>('midi.listDestinations')
    return Array.isArray(res?.endpoints) ? res.endpoints : []
  },
  async send(destinationIndex: number, data: number[] | Uint8Array): Promise<unknown> {
    const bytes = Array.from(data)
    const native = getCraft()?.midi
    if (native?.send) return native.send(destinationIndex, bytes)
    return getBridge().request('midi.send', { index: destinationIndex, data: bytes })
  },
  async subscribe(sourceIndex: number): Promise<unknown> {
    const native = getCraft()?.midi
    if (native?.subscribe) return native.subscribe(sourceIndex)
    return getBridge().request('midi.subscribe', { index: sourceIndex })
  },
  async unsubscribe(sourceIndex: number): Promise<unknown> {
    const native = getCraft()?.midi
    if (native?.unsubscribe) return native.unsubscribe(sourceIndex)
    return getBridge().request('midi.unsubscribe', { index: sourceIndex })
  },
  onMessage(callback: (event: MidiMessageEvent) => void): () => void {
    const native = getCraft()?.midi
    if (native?.onMessage) return native.onMessage(callback)
    return subscribeWindowEvent('craft:midi:message', callback)
  },
}

// ============================================================================
// Serial Port I/O (POS Hardware, IoT, Arduino)
// ============================================================================

export interface SerialPortInfo {
  path: string
  name?: string
  vendorId?: string
  productId?: string
  [key: string]: unknown
}

export interface SerialDataEvent {
  id?: string
  data?: string
}

export interface SerialAPI {
  list: () => Promise<SerialPortInfo[]>
  open: (path: string, baudRate?: number) => Promise<{ id?: string; ok?: boolean; [key: string]: unknown }>
  write: (id: string, data: string) => Promise<unknown>
  read: (id: string, maxBytes?: number) => Promise<{ data?: string; [key: string]: unknown }>
  close: (id: string) => Promise<void>
  onData: (callback: (event: SerialDataEvent) => void) => () => void
}

export const serial: SerialAPI = {
  async list(): Promise<SerialPortInfo[]> {
    const native = getCraft()?.serial
    if (native?.list) {
      const list = await native.list()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { ports?: SerialPortInfo[] }>('serial.list')
    return Array.isArray(res?.ports) ? res.ports : []
  },
  async open(path: string, baudRate: number = 9600): Promise<{ id?: string; ok?: boolean; [key: string]: unknown }> {
    const native = getCraft()?.serial
    if (native?.open) return (await native.open(path, baudRate)) ?? {}
    return (await getBridge().request('serial.open', { path, baud: baudRate })) ?? {}
  },
  async write(id: string, data: string): Promise<unknown> {
    const native = getCraft()?.serial
    if (native?.write) return native.write(id, data)
    return getBridge().request('serial.write', { id, data })
  },
  async read(id: string, maxBytes: number = 4096): Promise<{ data?: string; [key: string]: unknown }> {
    const native = getCraft()?.serial
    if (native?.read) return (await native.read(id, maxBytes)) ?? {}
    return (await getBridge().request('serial.read', { id, maxBytes })) ?? {}
  },
  async close(id: string): Promise<void> {
    const native = getCraft()?.serial
    if (native?.close) {
      await native.close(id)
      return
    }
    await getBridge().request('serial.close', { id })
  },
  onData(callback: (event: SerialDataEvent) => void): () => void {
    const native = getCraft()?.serial
    if (native?.onData) return native.onData(callback)
    return subscribeWindowEvent('craft:serial:data', callback)
  },
}

// ============================================================================
// Handoff (Apple Continuity across iPhone / iPad / Mac)
// ============================================================================

export interface HandoffActivityOptions {
  title?: string
  webpageURL?: string
  userInfo?: Record<string, unknown>
}

export interface HandoffActivity {
  type?: string
  title?: string
  webpageURL?: string
  userInfo?: Record<string, unknown>
}

export interface HandoffAPI {
  startActivity: (activityType: string, options?: HandoffActivityOptions) => Promise<boolean>
  updateActivity: (options: HandoffActivityOptions) => Promise<boolean>
  stopActivity: () => Promise<void>
  getCurrentActivity: () => Promise<HandoffActivity | null>
  onIncoming: (callback: (activity: HandoffActivity) => void) => () => void
}

export const handoff: HandoffAPI = {
  async startActivity(activityType: string, options?: HandoffActivityOptions): Promise<boolean> {
    const native = getCraft()?.handoff
    if (native?.startActivity) return Boolean(await native.startActivity(activityType, options))
    const res = await getBridge().request<Record<string, unknown>, { ok?: boolean }>('handoff.startActivity', { type: activityType, ...(options ?? {}) })
    return Boolean(res?.ok)
  },
  async updateActivity(options: HandoffActivityOptions): Promise<boolean> {
    const native = getCraft()?.handoff
    if (native?.updateActivity) return Boolean(await native.updateActivity(options))
    const res = await getBridge().request<Record<string, unknown>, { ok?: boolean }>('handoff.updateActivity', options as Record<string, unknown>)
    return Boolean(res?.ok)
  },
  async stopActivity(): Promise<void> {
    const native = getCraft()?.handoff
    if (native?.stopActivity) {
      await native.stopActivity()
      return
    }
    await getBridge().request('handoff.stopActivity')
  },
  async getCurrentActivity(): Promise<HandoffActivity | null> {
    const native = getCraft()?.handoff
    if (native?.getCurrentActivity) return (await native.getCurrentActivity()) ?? null
    const res = await getBridge().request<undefined, { activity?: HandoffActivity | null }>('handoff.getCurrentActivity')
    return res?.activity ?? null
  },
  onIncoming(callback: (activity: HandoffActivity) => void): () => void {
    const native = getCraft()?.handoff
    if (native?.onIncoming) return native.onIncoming(callback)
    return subscribeWindowEvent('craft:handoff:incoming', callback)
  },
}

// ============================================================================
// Continuity Camera & macOS Services Menu
// ============================================================================

export interface ContinuityCameraInfo {
  id: string
  name?: string
  model?: string
  [key: string]: unknown
}

export interface ContinuityCameraAPI {
  listCameras: () => Promise<ContinuityCameraInfo[]>
}

export const continuityCamera: ContinuityCameraAPI = {
  async listCameras(): Promise<ContinuityCameraInfo[]> {
    const native = getCraft()?.continuityCamera
    if (native?.listCameras) {
      const list = await native.listCameras()
      return Array.isArray(list) ? list : []
    }
    const res = await getBridge().request<undefined, { cameras?: ContinuityCameraInfo[] }>('continuityCamera.listCameras')
    return Array.isArray(res?.cameras) ? res.cameras : []
  },
}

export interface ServiceMenuAPI {
  register: (name: string) => Promise<unknown>
  unregister: (name: string) => Promise<void>
  onInvoked: (callback: (detail: { name?: string; text?: string; [key: string]: unknown }) => void) => () => void
}

export const serviceMenu: ServiceMenuAPI = {
  async register(name: string): Promise<unknown> {
    const native = getCraft()?.serviceMenu
    if (native?.register) return native.register(name)
    return getBridge().request('serviceMenu.register', { name })
  },
  async unregister(name: string): Promise<void> {
    const native = getCraft()?.serviceMenu
    if (native?.unregister) {
      await native.unregister(name)
      return
    }
    await getBridge().request('serviceMenu.unregister', { name })
  },
  onInvoked(callback: (detail: { name?: string; text?: string; [key: string]: unknown }) => void): () => void {
    const native = getCraft()?.serviceMenu
    if (native?.onInvoked) return native.onInvoked(callback)
    return subscribeWindowEvent('craft:serviceMenu:invoked', callback)
  },
}

// ============================================================================
// macOS Native Menubar Collapse/Expand Manager
// ============================================================================

export interface MenubarAPI {
  init: (options?: MenubarInitOptions) => Promise<void>
  destroy: () => Promise<void>
  requestPermission: () => Promise<void>
  collapse: () => Promise<void>
  expand: () => Promise<void>
  toggle: () => Promise<void>
  getState: () => Promise<MenubarState>
  setAutoCollapse: (seconds: number) => Promise<void>
  setSeparatorHidden: (hidden: boolean) => Promise<void>
  onStateChange: (callback: (state: MenubarState) => void) => () => void
}

export const menubar: MenubarAPI = {
  async init(options?: MenubarInitOptions): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.init) {
      await native.init(options)
      return
    }
    await getBridge().request('menubarCollapse.init', options ?? {})
  },
  async destroy(): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.destroy) {
      await native.destroy()
      return
    }
    await getBridge().request('menubarCollapse.destroy')
  },
  async requestPermission(): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.requestPermission) {
      await native.requestPermission()
      return
    }
    await getBridge().request('menubarCollapse.requestPermission')
  },
  async collapse(): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.collapse) {
      await native.collapse()
      return
    }
    await getBridge().request('menubarCollapse.collapse')
  },
  async expand(): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.expand) {
      await native.expand()
      return
    }
    await getBridge().request('menubarCollapse.expand')
  },
  async toggle(): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.toggle) {
      await native.toggle()
      return
    }
    await getBridge().request('menubarCollapse.toggle')
  },
  async getState(): Promise<MenubarState> {
    const native = getCraft()?.menubar
    if (native?.getState) return native.getState()
    return getBridge().request<undefined, MenubarState>('menubarCollapse.getState')
  },
  async setAutoCollapse(seconds: number): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.setAutoCollapse) {
      await native.setAutoCollapse(seconds)
      return
    }
    await getBridge().request('menubarCollapse.setAutoCollapse', { seconds })
  },
  async setSeparatorHidden(hidden: boolean): Promise<void> {
    const native = getCraft()?.menubar
    if (native?.setSeparatorHidden) {
      await native.setSeparatorHidden(hidden)
      return
    }
    await getBridge().request('menubarCollapse.setSeparatorHidden', { hidden })
  },
  onStateChange(callback: (state: MenubarState) => void): () => void {
    const native = getCraft()?.menubar
    if (native?.onStateChange) return native.onStateChange(callback)
    return subscribeWindowEvent('craft:menubar:stateChange', callback)
  },
}
