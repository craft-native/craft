/**
 * Craft API Modules
 * Native APIs available in Craft applications
 */

// Window API - Comprehensive window management
export {
  windowManager,
  win,
  window,
  createWindow,
  Window
} from './window.js'
export type {
  WindowPosition,
  WindowSize,
  WindowBounds,
  WindowState,
  WindowCreateOptions,
  WindowEventType,
  WindowEventMap,
  WindowEventHandler
} from './window.js'

// Tray/Menubar API - System tray and menubar apps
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
  submenu
} from './tray.js'
export type {
  MenuItem,
  TrayClickEvent,
  TrayOptions,
  MenubarAppConfig,
  TrayEventType,
  TrayEventMap,
  TrayEventHandler
} from './tray.js'

// App API - Application lifecycle and system integration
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
  unregisterShortcut
} from './app.js'
export type {
  AppInfo,
  SystemPreferences,
  DisplayInfo,
  BadgeOptions,
  NotificationOptions,
  AppEventType,
  AppEventMap,
  AppEventHandler,
  ShortcutHandler
} from './app.js'

// File System API
export {
  fs,
  readBinaryFile,
  writeBinaryFile,
  stat,
  copy,
  move,
  watch,
  readDirEntries,
  appendFile,
  rmdir,
  readJson,
  writeJson,
  homeDir as fsHomeDir,
  tempDir as fsTempDir,
  appDataDir,
  validatePath,
} from './fs.js'
export type { FileStats, DirEntry, WatchOptions } from './fs.js'

// Database API
export { db, openDatabase, Database, KeyValueStore } from './db.js'
export type { ExecuteResult, TableColumn, BatchStatement, DatabaseMigration, MigrationResult } from './db.js'

// HTTP Client API
export { http, HttpClient, WebSocketClient, createClient, HttpError } from './http.js'
export type {
  HttpClientOptions,
  RequestOptions,
  HttpResponse,
  HttpRequestContext,
  HttpRequestInterceptor,
  HttpResponseInterceptor,
  WebSocketOptions,
} from './http.js'

// Crypto API
export {
  crypto,
  uuid,
  randomString,
  hmac,
  timingSafeEqual,
  hashPassword,
  verifyPassword
} from './crypto.js'

// Process API
export {
  env,
  getPlatform,
  isDesktop,
  isMobile,
  isCraft,
  getSystemInfo,
  exec,
  spawn,
  ChildProcess,
  cwd,
  homeDir,
  tempDir,
  exit,
  argv,
  open
} from './process.js'
export type { Platform, SystemInfo, ExecOptions, ExecResult, SpawnOptions } from './process.js'

// Mobile API - Unified cross-platform mobile features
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
  notifications as notification,
  session,
  keepAwake,
  brightness,
  speech,
  crashReporter,
  music,
  heartRate,
  scheduledWorkouts,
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
  watchConnectivity,
} from './mobile.js'
export type {
  DeviceInfo,
  DeviceCapabilities,
  HapticStyle,
  HapticNotificationType,
  PermissionType,
  PermissionStatus,
  CameraOptions as MobileCameraOptions,
  PhotoResult,
  FileInfo,
  PickFileOptions,
  BiometricType,
  Location,
  LocationOptions,
  ShareOptions,
  AppState,
  NotificationOptions as MobileNotificationOptions
} from './mobile.js'

// iOS Advanced Features
export {
  carplay,
  appClips,
  liveActivities,
  sharePlay,
  storeKit,
  appIntents,
  tipKit,
  focusFilters
} from './ios-advanced.js'
export type {
  CarPlayTemplateType,
  CarPlayListItem,
  CarPlayGridItem,
  CarPlayTemplate,
  AppClipInvocation,
  LiveActivityContentState,
  LiveActivityAttributes,
  LiveActivityConfig,
  LiveActivityHandle,
  SharePlaySessionState,
  SharePlayParticipant,
  SharePlayActivity,
  ProductType,
  Product,
  Transaction,
  IntentParameterType,
  IntentParameter,
  AppIntent,
  TipDisplayFrequency,
  Tip,
  FocusStatus,
  FocusFilter
} from './ios-advanced.js'

// Android Advanced Features
export {
  materialYou,
  photoPicker,
  workManager,
  foregroundService,
  predictiveBack,
  appLanguage,
  widgets as androidWidgets,
  playBilling
} from './android-advanced.js'
export type {
  MaterialYouColors,
  PhotoPickerMediaType,
  PhotoPickerResult,
  WorkConstraints,
  WorkRequest,
  WorkInfo,
  ForegroundServiceType,
  ForegroundNotification,
  BackEvent,
  WidgetSizeClass,
  WidgetConfig,
  WidgetData,
  PlayProduct,
  PlayPurchase
} from './android-advanced.js'

// macOS Advanced Features
export {
  touchBar,
  desktopWidgets,
  stageManager,
  handoff,
  sidecar,
  spotlight,
  quickActions,
  shareExtension,
  windowManagement
} from './macos-advanced.js'
export type {
  TouchBarItemType,
  TouchBarButton,
  TouchBarLabel,
  TouchBarSlider,
  TouchBarColorPicker,
  TouchBarScrubber,
  TouchBarSegmentedControl,
  TouchBarPopover,
  TouchBarSpacer,
  TouchBarGroup,
  TouchBarItem,
  WidgetFamily,
  WidgetTimelineEntry,
  WidgetConfiguration,
  UserActivity,
  SidecarDevice,
  SpotlightItem,
  QuickAction,
  WindowTabGroup
} from './macos-advanced.js'

// Windows Advanced Features
export {
  jumpList,
  taskbarProgress,
  toastNotifications,
  windowsHello,
  windowsWidgets,
  msixUpdate,
  shareTarget,
  startupTask,
  secondaryTiles
} from './windows-advanced.js'
export type {
  JumpListTask,
  JumpListCategory,
  TaskbarProgressState,
  ToastAction,
  ToastInput,
  ToastContent,
  WindowsHelloAvailability,
  WidgetTemplateType,
  WindowsWidgetContent,
  PackageVersion,
  UpdateInfo,
  SharedDataItem,
  SecondaryTile
} from './windows-advanced.js'

// Dialog API - Native file pickers and alerts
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
} from './dialog.js'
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
} from './dialog.js'

// Clipboard API - System clipboard access
export {
  clipboard,
  writeText,
  readText,
  writeHTML,
  readHTML,
  historySnapshot,
} from './clipboard.js'
export type {
  ClipboardFormat,
  ClipboardData,
  ClipboardHistorySnapshot,
} from './clipboard.js'

// Media API - Camera and microphone access
export { media } from './media.js'
export type {
  MediaDeviceInfo,
  CameraOptions as MediaCameraOptions,
  MicrophoneOptions,
  MediaStreamOptions
} from './media.js'

// Cross-Platform Sidebar API (macOS, Windows, Linux)
export {
  Sidebar,
  createSidebar,
  createFileSidebar,
  createSettingsSidebar,
  sidebar
} from './sidebar.js'
export type {
  SidebarItem,
  SidebarSection,
  SidebarConfig,
  MacOSSidebarConfig,
  WindowsSidebarConfig,
  LinuxSidebarConfig,
  SidebarSelectEvent,
  SidebarSearchEvent
} from './sidebar.js'

// Spaces API - native switcher for Arc-style sidebar spaces
export {
  spaces,
  createSpacesSidebar,
  hasNativeSpaces
} from './spaces.js'
export type {
  SpaceDescriptor,
  SpacesSidebarOptions,
  SpacesSidebarHandle,
  NativeUIAPI
} from './spaces.js'

// Gestures API - real trackpad swipe phases from the host's NSEvent
export {
  gestures,
  onSwipe,
  hasNativeGestures
} from './gestures.js'
export type {
  SwipeAxis,
  SwipePhase,
  SwipeEvent,
  SwipeListener,
  Unsubscribe
} from './gestures.js'

// Native Payments API (Apple Pay / Google Pay / PaymentSheet)
export {
  payments,
  getNativePaymentCapabilities,
  presentNativePaymentSheet,
} from './payments.js'
export type {
  PaymentsAPI,
  NativePaymentProvider,
  NativePaymentLineItem,
  NativePaymentRequest,
  NativePaymentResult,
  NativePaymentCapabilities,
} from './payments.js'

// Native Receipt & Kitchen Ticket Printer API (ESC/POS + OS Print)
export {
  printer,
  encodeKitchenTicketEscPos,
  renderKitchenTicketHtml,
  printKitchenTicket,
} from './printer.js'
export type {
  PrinterAPI,
  KitchenTicketLine,
  KitchenTicket,
  EscPosEncodeOptions,
  PrintReceiptResult,
} from './printer.js'

// Runtime & Capability Introspection API
export {
  runtime,
  getHostPlatform,
  getCapabilities,
  getCapabilitiesSync,
  supports,
  onReady,
  waitForReady,
  invoke,
} from './runtime.js'
export type {
  RuntimeAPI,
  CapabilityStatus,
  CapabilityActionInfo,
  CapabilityNamespaceInfo,
  CapabilitiesManifest,
  CraftHostPlatform,
} from './runtime.js'

// Native Application & Dock Menu API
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
  onMenuAction,
} from './menu.js'
export type {
  MenuAPI,
  AppMenuItem,
  AppMenu,
  AppMenuOptions,
  DockMenuOptions,
  MenuActionEvent,
} from './menu.js'

// Global Shortcuts API
export { shortcuts } from './shortcuts.js'
export type {
  ShortcutsAPI,
  ShortcutOptions,
  ShortcutInfo,
  ShortcutEvent,
  ShortcutErrorEvent,
} from './shortcuts.js'

// Global Keystroke Tap API (macOS direct-download opt-in passive CGEventTap)
export { keystrokeTap } from './keystroke-tap.js'
export type {
  KeystrokeModifiers,
  NativeKeystrokeEvent,
  KeystrokeTapStartResult,
  KeystrokeTapStatus,
  KeystrokeTapAPI,
} from './keystroke-tap.js'

// System Theme & Appearance API
export { theme, getTheme, isDark, onThemeChange } from './theme.js'
export type { ThemeAPI, ThemeAppearance, ThemeInfo } from './theme.js'

// Native Preferences & Settings API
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
} from './prefs.js'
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
} from './prefs.js'

// OS Keychain & Secure Secret Storage API
export {
  keychain,
  setSecret,
  getSecret,
  deleteSecret,
  hasSecret,
} from './keychain.js'
export type { KeychainAPI } from './keychain.js'

// Screen, Screen Capture & Screen Sharing API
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
} from './screen.js'
export type {
  ScreenAPI,
  ScreenCaptureAPI,
  ScreenSharingAPI,
  CaptureWindowInfo,
  CaptureRect,
  CapturePoint,
  ScreenSharingState,
} from './screen.js'

// Power & Battery API
export { power } from './power.js'
export type { PowerAPI, BatteryState, ThermalState } from './power.js'

// OS Integration APIs (Shell, Drag-Drop, Deep Links, Auto-Launch, Local Server, System)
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
} from './shell.js'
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
} from './shell.js'

// Page Printing & Native PDF API
export {
  printing,
  pdf,
  printPage,
  printToPDF,
  countPdfPages,
  extractPdfText,
} from './printing.js'
export type { PrintingAPI, PdfAPI } from './printing.js'

// Adaptive Viewport, Safe-Area & Virtual Keyboard API (Phone / Tablet / Desktop)
export {
  viewport,
  getViewportMetrics,
  onViewportChange,
  onKeyboardChange,
  selectByFormFactor,
  matchSizeClass,
  classifySizeClass,
  detectFormFactor,
} from './viewport.js'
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
} from './viewport.js'

// Background-Safe Timers & 60Hz/120Hz Frame Scheduler
export {
  timers,
  sleep,
  createFrameScheduler,
  rafThrottle,
} from './timers.js'
export type {
  TimersAPI,
  SleepOptions,
  FrameScheduler,
  RafThrottledFunction,
} from './timers.js'

// Native Audio Playback & Recording API
export {
  audio,
  playAudio,
  playSystemSound,
  stopAudio,
  isAudioPlaying,
  startRecordingAudio,
  stopRecordingAudio,
  isAudioRecording,
} from './audio.js'
export type {
  AudioAPI,
  AudioPlayOptions,
  AudioRecordOptions,
} from './audio.js'

// Native Platform Integration APIs (Focus Mode, Bluetooth, Bonjour, Updater, IAP, OS Log, Tags, File Associations)
export {
  focus as focusMode,
  bluetooth,
  bonjour,
  updater,
  iap,
  nativeLog,
  tags,
  fileAssociations,
} from './native-extras.js'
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
} from './native-extras.js'

// 120fps Virtual List & Adaptive Multi-Column Grid Engine
export { createVirtualList } from './virtual-list.js'
export type {
  ScrollAlignment,
  VirtualListOptions,
  VirtualItem,
  VirtualRange,
  VirtualList,
} from './virtual-list.js'

// Offline-First Persistent Action Outbox / Sync Queue
export { createOfflineQueue } from './offline-queue.js'
export type {
  OfflineQueueStorage,
  QueuedAction,
  OfflineQueueStatus,
  OfflineQueueOptions,
  OfflineQueue,
} from './offline-queue.js'

// Cross-Platform Native Navigation Stack & Hardware Back-Button Controller
export { createNavigationStack } from './navigation.js'
export type {
  NavigationEntry,
  NavigationEvent,
  BeforePopGuard,
  NavigationStackOptions,
  NavigationStack,
} from './navigation.js'

// Reactive Persisted Native Store with Cross-Window Sync
export { createNativeStore } from './store.js'
export type {
  NativeStoreStorage,
  NativeStoreOptions,
  StoreListener,
  NativeStore,
} from './store.js'

// Native Hardware, On-Device AI, Continuity & Menubar APIs
export {
  vision,
  speechRecognition,
  coreml,
  midi,
  serial,
  handoff as nativeHandoff,
  continuityCamera,
  serviceMenu,
  menubar,
} from './native-hardware.js'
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
} from './native-hardware.js'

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
} from './card-scanner.js'
export type {
  CardScannerField,
  CardScannerErrorCode,
  CardScannerSupport,
  CardScanOptions,
  CardScanResult,
  CardScannerAPI,
} from './card-scanner.js'
