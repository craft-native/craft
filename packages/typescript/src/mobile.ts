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

export {
  viewport,
  getViewportMetrics,
  onViewportChange,
  onKeyboardChange,
  selectByFormFactor,
  matchSizeClass,
  classifySizeClass,
  detectFormFactor,
} from './api/viewport.js'
export type {
  ViewportAPI,
  FormFactor,
  SizeClass,
  Orientation,
  SafeAreaInsets,
  KeyboardMetrics,
  WindowControlsMetrics,
  ViewportMetrics,
  FormFactorMap,
  SizeClassMap,
} from './api/viewport.js'

export {
  timers,
  sleep,
  createFrameScheduler,
  rafThrottle,
} from './api/timers.js'
export type {
  TimersAPI,
  SleepOptions,
  FrameScheduler,
  RafThrottledFunction,
} from './api/timers.js'

export {
  audio,
  playAudio,
  playSystemSound,
  stopAudio,
  isAudioPlaying,
  startRecordingAudio,
  stopRecordingAudio,
  isAudioRecording,
} from './api/audio.js'
export type {
  AudioAPI,
  AudioPlayOptions,
  AudioRecordOptions,
} from './api/audio.js'

export { matchNativePath, normalizeNativePath } from './native-routing.js'
export type { NativePathMatch, NativeParameterConstraint, NativeRouteConstraints } from './native-routing.js'
