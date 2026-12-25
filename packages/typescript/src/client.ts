/**
 * Browser-Safe Craft Native Client SDK (`craft-native/client`)
 *
 * The unified entrypoint for JS/TS frontend apps running inside a Craft native
 * webview (macOS, Linux, Windows, iOS, Android) or standard browser.
 *
 * Contains ZERO `node:*` imports so it bundles cleanly with Vite, Bun, esbuild,
 * Webpack, Rollup, Next.js, Nuxt, React, Vue, Svelte, and STX.
 *
 * @example
 * ```ts
 * import {
 *   runtime,
 *   window as win,
 *   dialog,
 *   clipboard,
 *   menu,
 *   shortcuts,
 *   theme,
 *   prefs,
 *   keychain,
 *   shell,
 *   deepLink,
 *   notifications,
 *   haptics,
 * } from 'craft-native/client'
 * ```
 *
 * @module craft-native/client
 */

// Runtime & capability introspection
export {
  runtime,
  isCraft,
  getHostPlatform,
  getCapabilities,
  getCapabilitiesSync,
  supports,
  onReady,
  waitForReady,
  invoke,
} from './api/runtime.js'
export type {
  RuntimeAPI,
  CapabilityStatus,
  CapabilityActionInfo,
  CapabilityNamespaceInfo,
  CapabilitiesManifest,
  CraftHostPlatform,
} from './api/runtime.js'

// Core bridge
export {
  NativeBridge,
  BridgeError,
  BridgeErrorCodes,
  BRIDGE_PROTOCOL_VERSION,
  getBridge,
  createBridge,
  resetGlobalBridge,
  createTypedBridge,
  getDialogs,
  getComponents,
  NativeDialogs,
  NativeComponentBridge,
} from './bridge/core.js'
export type {
  BridgeErrorCode,
  BridgeMessage,
  BridgeConfig,
  StreamController,
  BridgeMethod,
  InferParams,
  InferResult,
  NativeComponent,
} from './bridge/core.js'

// Window management
export {
  windowManager,
  win,
  window,
  createWindow,
  Window,
} from './api/window.js'
export type {
  WindowPosition,
  WindowSize,
  WindowBounds,
  WindowState,
  WindowCreateOptions,
  WindowEventType,
  WindowEventMap,
  WindowEventHandler,
} from './api/window.js'

// Tray & Menubar
export {
  trayManager,
  tray,
  SystemTray,
  MenubarApp,
  createMenubarApp,
  buildMenu,
  separator,
  menuItem,
  checkbox,
  submenu,
} from './api/tray.js'
export type {
  MenuItem,
  TrayClickEvent,
  TrayOptions,
  MenubarAppConfig,
  TrayEventType,
  TrayEventMap,
  TrayEventHandler,
} from './api/tray.js'

// App lifecycle
export {
  appManager,
  app,
  quit,
  hide,
  show,
  focus,
  hideDockIcon,
  showDockIcon,
  setBadge,
  getInfo,
  getVersion,
  getName,
  getPath,
  isDarkMode,
  getLocale,
  notify,
  registerShortcut,
  unregisterShortcut,
} from './api/app.js'
export type {
  AppInfo,
  SystemPreferences,
  DisplayInfo,
  BadgeOptions,
  NotificationOptions,
  AppEventType,
  AppEventMap,
  AppEventHandler,
  ShortcutHandler,
} from './api/app.js'

// Native menus, shortcuts, theme, prefs & settings, keychain
export {
  menu,
  setAppMenu,
  setDockMenu,
  addMenuItem,
  removeMenuItem,
  enableMenuItem,
  disableMenuItem,
  checkMenuItem,
  uncheckMenuItem,
  setMenuItemLabel,
  clearDockMenu,
  popupMenu,
  onMenuAction,
} from './api/menu.js'
export type {
  MenuAPI,
  AppMenuItem,
  AppMenu,
  AppMenuOptions,
  DockMenuOptions,
  PopupMenuItem,
  PopupMenuOptions,
  MenuActionEvent,
} from './api/menu.js'

export { shortcuts } from './api/shortcuts.js'
export type {
  ShortcutsAPI,
  ShortcutOptions,
  ShortcutInfo,
  ShortcutEvent,
  ShortcutErrorEvent,
} from './api/shortcuts.js'

export { keystrokeTap } from './api/keystroke-tap.js'
export type {
  KeystrokeModifiers,
  NativeKeystrokeEvent,
  KeystrokeTapStartResult,
  KeystrokeTapStatus,
  KeystrokeTapAPI,
} from './api/keystroke-tap.js'

export { theme, getTheme, isDark, onThemeChange } from './api/theme.js'
export type { ThemeAPI, ThemeAppearance, ThemeInfo } from './api/theme.js'

export {
  prefs,
  settings,
  getPref,
  setPref,
  deletePref,
  hasPref,
  listPrefKeys,
  clearPrefs,
  getPrefsInfo,
  getPrefJson,
  setPrefJson,
  onSettingsOpen,
  openSettings,
  openNativeSettings,
  updateNativeSettings,
  closeNativeSettings,
  onNativeSettingsChange,
  onNativeSettingsClose,
} from './api/prefs.js'
export type {
  PrefsAPI,
  SettingsAPI,
  PrefsValue,
  PrefsInfo,
  SettingsOpenEvent,
  NativeSettingsStyle,
  NativeSettingsControlKind,
  NativeSettingsOption,
  NativeSettingsField,
  NativeSettingsPane,
  NativeSettingsOptions,
  NativeSettingsOpenResult,
  NativeSettingsUpdateOptions,
  NativeSettingsUpdateResult,
  NativeSettingsCloseResult,
  NativeSettingsChangeEvent,
  NativeSettingsCloseEvent,
} from './api/prefs.js'

export {
  keychain,
  setSecret,
  getSecret,
  deleteSecret,
  hasSecret,
} from './api/keychain.js'
export type { KeychainAPI } from './api/keychain.js'

// Dialog & Clipboard
export {
  dialog,
  openFile,
  openFolder,
  saveFile,
  showAlert,
  showConfirm,
  showPrompt,
  requestFolderAccess,
  grantedFolders,
  revokeFolderAccess,
  showColorPicker,
} from './api/dialog.js'
export type {
  FileFilter,
  OpenDialogOptions,
  SaveDialogOptions,
  AlertStyle,
  AlertOptions,
  ConfirmOptions,
  OpenDialogResult,
  SaveDialogResult,
  FolderAccessOptions,
  FolderAccessResult,
  RevokeFolderAccessResult,
  ColorPickerResult,
} from './api/dialog.js'

export {
  clipboard,
  writeText,
  readText,
  writeHTML,
  readHTML,
  historySnapshot,
} from './api/clipboard.js'
export type {
  ClipboardFormat,
  ClipboardData,
  ClipboardHistorySnapshot,
} from './api/clipboard.js'

// Screen, Screen Capture, Screen Sharing & Power
export {
  screen,
  screenCapture,
  screenSharing,
  getDisplays,
  getPrimaryDisplay,
  onScreenChange,
  captureScreen,
  captureWindow,
  listCaptureWindows,
  captureWebView,
  pickEmbeddedElement,
  getScreenSharingState,
  watchScreenSharing,
  unwatchScreenSharing,
  onScreenSharingChange,
} from './api/screen.js'
export type {
  ScreenAPI,
  ScreenCaptureAPI,
  ScreenSharingAPI,
  CaptureWindowInfo,
  CaptureRect,
  CapturePoint,
  ScreenSharingState,
} from './api/screen.js'

export { power } from './api/power.js'
export type { PowerAPI, BatteryState, ThermalState } from './api/power.js'

// OS Integration (Shell, Drag-Drop, Deep Links, Auto-Launch, Local Server, System)
export {
  shell,
  dragDrop,
  deepLink,
  autoLaunch,
  localServer,
  system,
  openExternal,
  openPath,
  showInFinder,
  getEnv,
  setEnv,
  startDragOut,
  onFileDrop,
  getInitialDeepLink,
  onDeepLink,
  enableAutoLaunch,
  disableAutoLaunch,
  isAutoLaunchEnabled,
  startLocalServer,
  stopLocalServer,
  respondLocalServer,
  onLocalServerRequest,
} from './api/shell.js'
export type {
  ShellAPI,
  DragDropAPI,
  DragOutOptions,
  FileDropEvent,
  DeepLinkAPI,
  DeepLinkEvent,
  AutoLaunchAPI,
  LocalServerAPI,
  LocalServerStartResult,
  LocalServerRequestEvent,
  LocalServerResponseOptions,
  SystemAPI,
} from './api/shell.js'

// Printing, PDF, Payments & Kitchen Ticket Printer
export {
  printing,
  pdf,
  printPage,
  printToPDF,
  countPdfPages,
  extractPdfText,
} from './api/printing.js'
export type { PrintingAPI, PdfAPI } from './api/printing.js'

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

// Data, HTTP, Media, Sidebar, Spaces, Gestures
export { db, openDatabase, Database, KeyValueStore } from './api/db.js'
export type { ExecuteResult, TableColumn, BatchStatement, DatabaseMigration, MigrationResult } from './api/db.js'

export { http, HttpClient, WebSocketClient, createClient, HttpError } from './api/http.js'
export type {
  HttpClientOptions,
  RequestOptions,
  HttpResponse,
  HttpRequestContext,
  HttpRequestInterceptor,
  HttpResponseInterceptor,
  WebSocketOptions,
} from './api/http.js'

// Adaptive Viewport (Phone / Tablet / Desktop), Background Timers, Frame Scheduler & Audio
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

// Native Platform Integration APIs
export {
  focus as focusMode,
  bluetooth,
  bonjour,
  updater,
  iap,
  nativeLog,
  tags,
  fileAssociations,
} from './api/native-extras.js'
export type {
  FocusAPI,
  FocusStatusResult,
  FocusShortcutsListResult,
  BluetoothAPI,
  BluetoothDeviceInfo,
  BonjourAPI,
  BonjourServiceEvent,
  NativeUpdaterAPI,
  NativeUpdateEvent,
  IapAPI,
  IapProduct,
  IapTransactionEvent,
  NativeLogAPI,
  TagsAPI,
  FileAssociationsAPI,
} from './api/native-extras.js'

// Startup & Runtime Performance Utilities (100% browser-safe)
export { LazyLoader, ModuleRegistry } from './performance/startup.js'
export type { LazyModule, PrecompiledAsset, StartupMetrics } from './performance/startup.js'

export {
  GPUAccelerator,
  MemoryOptimizer,
  LRUCache,
  AnimationMonitor,
  FrameScheduler as PriorityFrameScheduler,
  GPUTransition,
  ReduceMotion,
  getGPUAccelerator,
  getMemoryOptimizer,
  getAnimationMonitor,
  getFrameScheduler,
} from './performance/runtime.js'
export type { GPUCapabilities, MemoryInfo, AnimationMetrics, ObjectPool } from './performance/runtime.js'

// 120fps Virtual List & Adaptive Grid Engine
export { createVirtualList } from './api/virtual-list.js'
export type {
  ScrollAlignment,
  VirtualListOptions,
  VirtualItem,
  VirtualRange,
  VirtualList,
} from './api/virtual-list.js'

// Offline-First Persistent Sync Queue
export { createOfflineQueue } from './api/offline-queue.js'
export type {
  OfflineQueueStorage,
  QueuedAction,
  OfflineQueueStatus,
  OfflineQueueOptions,
  OfflineQueue,
} from './api/offline-queue.js'

// Cross-Platform Native Navigation Stack
export { createNavigationStack } from './api/navigation.js'
export type {
  NavigationEntry,
  NavigationEvent,
  BeforePopGuard,
  NavigationStackOptions,
  NavigationStack,
} from './api/navigation.js'

// Reactive Persisted Native Store with Cross-Window Sync
export { createNativeStore } from './api/store.js'
export type {
  NativeStoreStorage,
  NativeStoreOptions,
  StoreListener,
  NativeStore,
} from './api/store.js'

// Native Hardware, On-Device AI, Continuity & Menubar APIs
export {
  vision,
  speechRecognition,
  coreml,
  midi,
  serial,
  handoff,
  continuityCamera,
  serviceMenu,
  menubar,
} from './api/native-hardware.js'
export type {
  VisionDetectionResult,
  VisionAPI,
  SpeechRecognitionOptions,
  SpeechRecognitionEvent,
  SpeechRecognitionAPI,
  CoreMLAPI,
  MidiEndpointInfo,
  MidiMessageEvent,
  MidiAPI,
  SerialPortInfo,
  SerialDataEvent,
  SerialAPI,
  HandoffActivityOptions,
  HandoffActivity,
  HandoffAPI,
  ContinuityCameraInfo,
  ContinuityCameraAPI,
  ServiceMenuAPI,
  MenubarAPI,
} from './api/native-hardware.js'

export { media } from './api/media.js'
export type {
  MediaDeviceInfo,
  CameraOptions as MediaCameraOptions,
  MicrophoneOptions,
  MediaStreamOptions,
} from './api/media.js'

export {
  Sidebar,
  createSidebar,
  createFileSidebar,
  createSettingsSidebar,
  sidebar,
} from './api/sidebar.js'
export type {
  SidebarItem,
  SidebarSection,
  SidebarConfig,
  MacOSSidebarConfig,
  WindowsSidebarConfig,
  LinuxSidebarConfig,
  SidebarSelectEvent,
  SidebarSearchEvent,
} from './api/sidebar.js'

export { spaces, createSpacesSidebar, hasNativeSpaces } from './api/spaces.js'
export type {
  SpaceDescriptor,
  SpacesSidebarOptions,
  SpacesSidebarHandle,
  NativeUIAPI,
} from './api/spaces.js'

export { gestures, onSwipe, hasNativeGestures } from './api/gestures.js'
export type {
  SwipeAxis,
  SwipePhase,
  SwipeEvent,
  SwipeListener,
  Unsubscribe,
} from './api/gestures.js'

// Cross-platform Mobile & Device Runtime APIs
export {
  device,
  haptics,
  permissions,
  camera,
  files,
  biometrics,
  secureStorage,
  storage,
  location,
  share,
  lifecycle,
  notifications,
  session,
  keepAwake,
  brightness,
  speech,
  crashReporter,
  music,
  heartRate,
  scheduledWorkouts,
  deepLinks,
  network,
  tabBar,
  splash,
  snapshots,
  hybrid,
  contextMenu,
  browser,
  symbols,
  statusBar,
  chrome,
  refresh,
  background,
  appearance,
  appReview,
  pushNotifications,
  health,
  liveActivities,
  watchConnectivity,
} from './api/mobile.js'

// Native routing helpers
export { matchNativePath, normalizeNativePath } from './native-routing.js'
export type { NativePathMatch, NativeParameterConstraint, NativeRouteConstraints } from './native-routing.js'

// Native Camera Payment Card Entry (#662)
export {
  cardScanner,
  isValidLuhn,
  expectedCvcLength,
  extractCardNumber,
  extractCardExpiry,
  extractBackSideCvc,
  redactCardScanResult,
  normalizeCardScanResult,
} from './api/card-scanner.js'
export type {
  CardScannerField,
  CardScannerErrorCode,
  CardScannerSupport,
  CardScanOptions,
  CardScanResult,
  CardScannerAPI,
} from './api/card-scanner.js'
